extends RefCounted
## profiles.gd – SPIELERPROFILE ("USER" im Menü). Nutzerwünsche 2026-10-05: „Das Spiel merkt sich je Nutzer meinen
## Missionsfortschritt, meine erworbenen Waffen und die Modifikationen meiner Agenten“, „Mit Geld kauft man Waffen und
## Ausrüstung“, „Strafgeld für Schaden an Zivilisten wird vom Lohn abgezogen“, „Kampagnen sind linear“.
##
## Statisch, kein Autoload, keine Oberfläche: Menü (Profilwahl, Waffenkammer, Cyber-Labor, Kampagnen), Trupp
## (agent_mods) und Missionsende (record_result) fragen alle hier. Eine Datei je Profil:
##   user://profiles/<id>.json  { format "sw2-profile", version 1, id, display, created, last_played (Unix-Zeit),
##     credits, owned [Waffen-/Ausrüstungs-Kennungen], agents [4 x {slot, mods {chest, arms, head, legs: 0..3},
##     loadout [Kennungen], carry (nur wenn vorhanden) {weapons [Kennungen, Hand zuerst], belt {Gürtel-Kennung: Ladungen},
##     from (Missionstitel), from_key}}], missions {Missionsschlüssel: {wins, attempts, best_time (s, -1 = keine),
##     first_win (Unix-Zeit, 0 = nie), paid}}, stats {missions_won, credits_earned, penalties, civilians_killed} }
## MITGENOMMENE AUSRÜSTUNG (carry, Nutzer 2026-10-12: „Wenn eine Mission erfolgreich war, werden die Körpermodifikationen und
## die Waffen, die man erbeutet hat, ins Menü übernommen, so dass man mit diesen das nächste Level der Kampagne beginnt“):
## Was ein Agent am Ende einer GEWONNENEN Kampagnenmission bei sich trug (mission_runner._record_result -> record_result). Ein
## Kampagnensieg überschreibt sie, ein toter Agent verliert sie, eine Niederlage oder Einzelmission lässt sie stehen. Das Briefing einer Kampagnenmission
## wählt sie vor (Profiles.carry), mission_runner._place_squad setzt die Gürtel-Ladungen. Waffen darin müssen NICHT im
## Besitz stehen – sie wurden erspielt (die erbeuteten bucht record_result über "kept" ohnehin in den Besitz).
## Die Mods selbst kauft man in einer Mission nur VORLÄUFIG (cyber_labs.gd, Kassenbuch) – commit_mods bucht sie beim Sieg.
## Ebenso die WAFFENVERKÄUFE im Pfandhaus (Nutzer 2026-10-13, pawnshops.gd): in einer Mission vorläufig im selben Kassenbuch, der
## Sieg zahlt den Erlös EINMAL aus (commit_mods); im freien Spiel sofort (sell_weapon).
## Bis 2026-10-12 hatten die Mods sechs Teile (legs, arms, chest, heart, eyes, brain) – normalize stellt alte Dateien
## beim Laden um (Shop.migrate_mods: head = max(eyes, brain), chest = max(chest, heart)); gespeichert wird nur noch neu.
## Missionsschlüssel = Dateiname ohne Endung ("dead_end"), siehe mission_key – der Titel ist editierbar und nicht
## eindeutig, der volle Pfad hängt an res:// oder user://.
##
## ATOMAR GESCHRIEBEN: erst <id>.json.tmp schreiben und zurücklesen, dann die alte (lesbare) Fassung zu <id>.json.bak,
## dann .tmp -> .json. Ein Absturz oder voller Datenträger mitten im Schreiben lässt so immer eine lesbare Fassung zurück;
## load() versucht der Reihe nach .json, .tmp, .bak und stürzt nie ab ({} = nichts Lesbares). Gelöscht wird nie still:
## delete() benennt die neueste Fassung in <id>.json.<Zeit>.deleted um.
##
## AKTIVES PROFIL: Engine-Meta "sw2_profile" (überlebt jeden Szenenwechsel, wie session.gd) und user://profiles.cfg
## [profiles] last – beim ersten Start eines Prozesses gilt der zuletzt gewählte Nutzer weiter. set_active("") = bewusst
## keiner (SWITCH USER: main.gd zeigt dann die Profilwahl), last bleibt für die Vorauswahl stehen.
##
## suppressed: Editor-Testläufe (main.gd setzt es bei request.from_editor). Dann gibt es keine Mods, keine Buchung, kein
## Ergebnis – der Autor testet seine Mission so, wie sie geschrieben ist, und kann keine Credits erspielen.
## Session.reset() setzt es zurück.

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Config = preload("res://scripts/config.gd")
const Inventory = preload("res://scripts/data/inventory.gd")   # Packprobe der Starterausrüstung (starter_persuader_slot)

const FORMAT := "sw2-profile"
const VERSION := 1
const DIR_NAME := "profiles"
const CFG_NAME := "profiles.cfg"
const CFG_SECTION := "profiles"
## Abschnitt für kleine Menü-Einstellungen, die an keinem Profil hängen (z. B. die Fraktion für FREE ROAM)
const GAME_SECTION := "game"
## MENUE-MIX (2026-11-24), Bauplan scratchpad menue_bau/PLAN.md 4: PLAY AGAIN – letzte Partie je Profil in profiles.cfg [last_match]
## <Profil-ID> (last_match/remember_match). Arten: VS PC, Mehrspieler-Host, Kampagne/Einzelmission, FREE ROAM.
const LAST_SECTION := "last_match"
const LAST_VERSION := 1
const LAST_KINDS := ["vspc", "mp", "campaign", "free"]
const LAST_MAX_BYTES := 16384
const LAST_DEPTH := 8
const META := "sw2_profile"
const EXT := ".json"
const TMP := ".tmp"
const BAK := ".bak"
## Eine .json, die sich nicht mehr lesen ließ, wird beim nächsten Speichern hierhin gerettet statt die gute .bak zu verdrängen
const BROKEN := ".broken"
const DELETED := ".deleted"
## Anzeigename: Großbuchstaben, höchstens 16 Zeichen (passt in jede Kachel des Menüs)
const DISPLAY_MAX := 16
const NAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ0123456789 -_."
## Kennung (= Dateiname): nur a-z, 0-9 und _ – nie ein Pfadzeichen, sonst schriebe ein Name wie "../x" daneben
const ID_MAX := 32
const SLOTS: int = Config.SQUAD_SIZE
## Obergrenze des Guthabens (passt in jede Anzeige; JSON speichert Zahlen als float – bis hierhin bleibt jede Zahl exakt)
const CREDITS_MAX := 999999999
## Größte ganze Zahl, die ein float (JSON) noch exakt hält: 2^53
const INT_EXACT := 9007199254740992.0
## Starterausstattung zusätzlich zu den vier Waffen von heute (Config.AGENT_WEAPONS): ein Agent trägt den Persuadertron
## (seit der Menü-Prüfung 2026-11-16 der erste, bei dem er ins Raster passt – starter_persuader_slot), jeder ein Medikit –
## so fühlt sich das erste Spiel mit Profil wie das bisherige an.
const STARTER_EXTRA := ["persuadertron", "medikit"]

## Gründe, warum ein Kauf nicht geht (Anzeige im Menü, Englisch)
const ERR_NO_USER := "NO USER"
const ERR_UNKNOWN := "UNKNOWN ITEM"
const ERR_OWNED := "ALREADY OWNED"
const ERR_CREDITS := "NOT ENOUGH CREDITS"
const ERR_AGENT := "UNKNOWN AGENT"
const ERR_PART := "UNKNOWN PART"
const ERR_MAX := "MAXIMUM LEVEL"
## Nutzer 2026-10-12: „Die Brust ist immer Pflicht, sonst kann man nichts anbringen“ – ARMS/HEAD/LEGS nur mit CHEST >= 1
const ERR_CHEST_FIRST := "INSTALL A CHEST FIRST"
const ERR_SAVE := "SAVE FAILED"
## commit_mods: der Kauf gehört zu einem anderen Profil als dem, das gerade verbucht wird (Nutzer hat gewechselt)
const ERR_PROFILE_CHANGED := "PROFILE CHANGED"
## commit_mods: die gekaufte Stufe ist nicht mehr die nächste (das Profil hat sich inzwischen anders entwickelt)
const ERR_LEVEL := "LEVEL CHANGED"
## Kassenbuch-Eintrag eines WAFFENVERKAUFS im Pfandhaus (cyber_labs.gd KIND_SALE / SALE_PART_PREFIX lesen diese Werte): "kind" bzw.
## der Anfang von "part" ("sale:<Waffen-ID>"). Hier und nicht dort, weil das Profil cyber_labs.gd nicht laden darf (es lädt uns).
const SALE_KIND := "sale"
const SALE_PART_PREFIX := "sale:"
## EIGENES HQ (player_hq.gd, Nutzer 2026-10-25): Kassenbuch-Einträge mit "part" "hq:<was>" (Kosten) bzw. "hq:state" (Zustand der
## Karte "mission", Schnappschuss); im Profil unter "hqs" {Missionsschlüssel: Zustand}
const HQ_KIND := "hq"
const HQ_PART_PREFIX := "hq:"
const HQ_STATE_PART := "hq:state"

## Ablage aller Profildateien und der profiles.cfg. Nur Prüfskripte biegen das auf einen eigenen Ordner um – nie die
## echten Profile des Spielers überschreiben.
static var root := "user://"
## Editor-Testlauf: kein Einfluss des Profils (siehe Kopf)
static var suppressed := false
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 2 (5): Zahl der Schreibversuche von save() seit Programmstart (Probe: EINE
## Speicherung je Abrechnung und Spieler). Nur Zählen – rechnende Aufrufe während einer Buchung (_net_dry) und Wallet-Kopien zählen nicht.
static var saves := 0
## Das aktive Profil, einmal geladen. active() gibt GENAU dieses Dictionary heraus: Käufe darauf ändern es, save()
## schreibt es – Menü und Speicher sehen immer denselben Stand.
static var _cache: Dictionary = {}
static var _cache_id := ""


# ==============================================================================
#  PROFILE: AUFLISTEN, ANLEGEN, LÖSCHEN, LADEN, SPEICHERN
# ==============================================================================

## Alle Profile, zuletzt gespielte zuerst: [{id, display, credits, wins (gewonnene Missionen, jede einmal), missions_won
## (alle Siege), last_played, created}]. Auch ein Profil, von dem nur noch die .bak lesbar ist, steht hier.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir := DirAccess.open(profile_dir())
	if dir == null:
		return out
	var ids := {}
	for file_name: String in dir.get_files():
		for suffix: String in [EXT, EXT + TMP, EXT + BAK]:
			if file_name.ends_with(suffix):
				ids[file_name.trim_suffix(suffix)] = true
				break
	for id: String in ids:
		if not is_valid_id(id):
			continue
		var profile := load_profile(id)
		if profile.is_empty():
			continue
		out.append({"id": id, "display": str(profile["display"]), "credits": int(profile["credits"]),
			"wins": won_count(profile), "missions_won": int(profile["stats"]["missions_won"]),
			"last_played": int(profile["last_played"]), "created": int(profile["created"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["last_played"]) != int(b["last_played"]):
			return int(a["last_played"]) > int(b["last_played"])
		if int(a["created"]) != int(b["created"]):
			return int(a["created"]) > int(b["created"])
		return str(a["display"]) < str(b["display"]))
	return out


## Neues Profil mit Startgeld und Starterausrüstung. Gibt die neue Kennung zurück (aus dem Namen, eindeutig: "huy",
## "huy_2" …), "" wenn der Name nach dem Säubern leer ist oder nicht gespeichert werden konnte. Prüft NICHT, ob der Name
## schon vergeben ist – das sagt name_problem vorher auf dem Bildschirm.
static func create(display: String) -> String:
	var name := clean_display(display)
	if name == "":
		return ""
	var base := slug(name)
	var id := base
	var n := 2
	while exists(id):
		id = "%s_%d" % [base, n]
		n += 1
	return id if save(new_profile(id, name)) else ""


## Profil löschen: die neueste lesbare Fassung wird zu <id>.json.<Zeit>.deleted (von Hand wiederherstellbar), .tmp/.bak/
## .broken verschwinden. War es das aktive Profil, ist danach keins aktiv. false = es gab keins.
static func delete(id: String) -> bool:
	if not is_valid_id(id):
		return false
	var path := file_path(id)
	var copies: Array[String] = [path, path + TMP, path + BAK, path + BROKEN]
	var keep := ""
	for candidate: String in copies:
		if not _read(candidate).is_empty():
			keep = candidate
			break
	if keep == "":
		# Nichts Lesbares – trotzdem nichts still vernichten: die erste vorhandene Datei wandert mit
		for candidate: String in copies:
			if FileAccess.file_exists(candidate):
				keep = candidate
				break
	if keep == "":
		return false
	# Eindeutiger Name – ein zweites Löschen derselben Kennung in derselben Sekunde ersetzte sonst die erste Sicherung
	var target := "%s.%d%s" % [path, _now(), DELETED]
	var n := 2
	while FileAccess.file_exists(target):
		target = "%s.%d_%d%s" % [path, _now(), n, DELETED]
		n += 1
	_replace(keep, target)
	for candidate: String in copies:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
	if _cache_id == id:
		_cache = {}
		_cache_id = ""
	if Engine.has_meta(META) and str(Engine.get_meta(META)) == id:
		Engine.set_meta(META, "")
	var cfg := _cfg()
	var dirty := false
	if str(cfg.get_value(CFG_SECTION, "last", "")) == id:
		cfg.set_value(CFG_SECTION, "last", "")
		dirty = true
	# MENUE-MIX (2026-11-24): die letzte Partie gehört zum Profil – ein neues Profil mit derselben Kennung beginnt ohne PLAY AGAIN
	if cfg.has_section_key(LAST_SECTION, id):
		cfg.erase_section_key(LAST_SECTION, id)
		dirty = true
	if dirty:
		cfg.save(cfg_path())
	return true


## Profil laden, normalisiert; {} wenn es keins gibt oder keine Fassung lesbar ist. Rückfall .json -> .tmp -> .bak (mit
## Warnung in der Konsole). Gibt eine NEUE Kopie von der Platte – für das aktive Profil active() benutzen.
## Von außen Profiles.load(id); IN dieser Datei heißt es load_profile – ein nacktes load(…) wäre hier das eingebaute
## load() für Ressourcen.
static func load(id: String) -> Dictionary:
	return load_profile(id)


static func load_profile(id: String) -> Dictionary:
	if not is_valid_id(id):
		return {}
	var path := file_path(id)
	for candidate: String in [path, path + TMP, path + BAK]:
		var raw := _read(candidate)
		if raw.is_empty():
			continue
		if candidate != path:
			push_warning("Profil %s: %s ist nicht lesbar – geladen aus %s" % [id, path.get_file(), candidate.get_file()])
		var profile := normalize(raw)
		profile["id"] = id   # der Dateiname gewinnt: save() schreibt sonst in eine andere Datei
		return profile
	return {}


## Profil speichern (atomar, siehe Kopf). Normalisiert es dabei an Ort und Stelle. false = nicht geschrieben (ungültige
## Kennung, Datenträger) – die alte Fassung bleibt dann unverändert.
static func save(profile: Dictionary) -> bool:
	# Multiplayer Stufe 4 (2026-11-18): eine Wallet-Kopie (net_copy) wird nie geschrieben; während einer Buchung (apply_booking)
	# rechnet save nur (normalisiert, schreibt nicht) – gespeichert wird danach EINMAL samt bid. Einzelspieler: beides nie.
	if _net_dry or profile.has(NET_COPY):
		return _net_save_refused(profile)
	var id := _str(profile.get("id", ""))
	if not is_valid_id(id):
		push_warning("Profil ohne gültige Kennung – nicht gespeichert")
		return false
	saves += 1   # E4a (2026-11-23), 2 (5): ein echter Schreibversuch
	normalize(profile)
	profile["id"] = id
	if not DirAccess.dir_exists_absolute(profile_dir()):
		if DirAccess.make_dir_recursive_absolute(profile_dir()) != OK:
			push_warning("Profilordner %s lässt sich nicht anlegen" % profile_dir())
			return false
	var path := file_path(id)
	var tmp := path + TMP
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("Profil %s: %s lässt sich nicht schreiben (%s)" % [id, tmp.get_file(),
			error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(profile, "\t", false))
	file.close()
	# Zurücklesen: ein voller Datenträger hinterließe eine abgeschnittene Datei – dann bleibt die alte Fassung stehen
	if _read(tmp).is_empty():
		push_warning("Profil %s: geschriebene Datei ist nicht lesbar – alte Fassung bleibt" % id)
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		# Nur eine LESBARE alte Fassung wird zur Sicherung – eine kaputte würde sonst die gute .bak verdrängen
		_replace(path, path + (BAK if not _read(path).is_empty() else BROKEN))
	if not _replace(tmp, path):
		push_warning("Profil %s: %s lässt sich nicht an seinen Platz bringen" % [id, tmp.get_file()])
		return false
	if _cache_id == id:
		_cache = profile
	return true


## Ein neues Profil (noch nicht gespeichert): Startgeld, die vier Waffen von heute + Persuadertron + Medikit, je Agent
## seine Waffe von heute und ein Medikit (einer zusätzlich den Persuadertron, starter_persuader_slot), keine Mods.
static func new_profile(id: String, display: String) -> Dictionary:
	var now := _now()
	var agents: Array = []
	for i in SLOTS:
		agents.append({"slot": i, "mods": _zero_mods(), "loadout": starter_loadout(i)})
	return {"format": FORMAT, "version": VERSION, "id": id, "display": clean_display(display), "created": now,
		"last_played": now, "credits": Shop.START_CREDITS, "owned": starter_owned(), "agents": agents, "missions": {},
		"stats": {"missions_won": 0, "credits_earned": 0, "penalties": 0, "civilians_killed": 0}}


## Was ein neues Profil besitzt: Config.AGENT_WEAPONS + STARTER_EXTRA
static func starter_owned() -> Array:
	var out: Array = []
	for value: Variant in Config.AGENT_WEAPONS + STARTER_EXTRA:
		var weapon_id := str(value)
		if Weapons.has(weapon_id) and not out.has(weapon_id):
			out.append(weapon_id)
	return out


## Starterausrüstung eines Agenten: seine Waffe von heute (in der Hand), jeder ein Medikit, der Persuadertron bei
## starter_persuader_slot
static func starter_loadout(slot: int) -> Array:
	var out: Array = []
	var hands: Array = Config.AGENT_WEAPONS
	if not hands.is_empty():
		out.append(str(hands[slot % hands.size()]))
	if slot == starter_persuader_slot():
		out.append("persuadertron")
	out.append("medikit")
	return out


## Wer im neuen Profil den Persuadertron trägt (Menü-Prüfung 2026-11-16): der erste Agent, bei dem er neben seiner Waffe
## von heute ins Startraster passt (Packprobe, Inventory.grid_for(0) = 8 x 4). Fest Agent 1 ging nicht – Minigun 7 x 3 und
## Persuadertron 2 x 2 passen dort nicht zusammen, das Briefing ließ ihn in OWN LOADOUT still liegen. Passt er nirgends: Agent 1.
static func starter_persuader_slot() -> int:
	var hands: Array = Config.AGENT_WEAPONS
	var grid := Inventory.grid_for(0)
	for i in SLOTS:
		var kit: Array = [str(hands[i % hands.size()])] if not hands.is_empty() else []
		if Inventory.fits_all(kit + ["persuadertron"], grid):
			return i
	return 0


## Profil auffüllen und zurechtrücken (alte/von Hand bearbeitete Dateien): fehlende Felder mit Vorgaben, Zahlen als int,
## Guthaben 0..CREDITS_MAX, unbekannte Waffen fallen weg, genau vier Agenten, Mods 0..3, Ausrüstung nur aus Besitz.
## value ein Dictionary -> wird AN ORT UND STELLE aufgefüllt und zurückgegeben; sonst ein leeres, aufgefülltes.
static func normalize(value: Variant) -> Dictionary:
	var profile: Dictionary = value if value is Dictionary else {}
	profile["format"] = FORMAT
	profile["version"] = VERSION
	profile["id"] = _str(profile.get("id", ""))
	var display := clean_display(_str(profile.get("display", "")))
	if display == "":
		display = clean_display(str(profile["id"]))
	profile["display"] = display if display != "" else "AGENT"
	profile["created"] = maxi(_int(profile.get("created"), 0), 0)
	profile["last_played"] = maxi(_int(profile.get("last_played"), int(profile["created"])), 0)
	profile["credits"] = clampi(_int(profile.get("credits"), Shop.START_CREDITS), 0, CREDITS_MAX)
	var owned: Array = []
	var raw_owned: Variant = profile.get("owned")
	if raw_owned is Array:
		for entry: Variant in raw_owned:
			var weapon_id := _str(entry).strip_edges()
			if Weapons.has(weapon_id) and not owned.has(weapon_id):
				owned.append(weapon_id)
	else:
		owned = starter_owned()
	profile["owned"] = owned
	var raw_agents: Array = profile.get("agents") if profile.get("agents") is Array else []
	var agents: Array = []
	for i in SLOTS:
		var agent: Dictionary = raw_agents[i] if i < raw_agents.size() and raw_agents[i] is Dictionary else {}
		var raw_mods: Dictionary = agent.get("mods") if agent.get("mods") is Dictionary else {}
		# Alte Spielstände (sechs Teile) umstellen; alte Schlüssel fallen dabei weg. Was ein Agent ohne Brust schon an
		# Armen/Kopf/Beinen hat, BEHÄLT er – die Brust-Pflicht gilt nur für neue Käufe (mod_problem).
		var mods := Shop.migrate_mods(raw_mods)
		var source: Array = agent.get("loadout") if agent.get("loadout") is Array else starter_loadout(i)
		var loadout: Array = []
		for entry: Variant in source:
			var weapon_id := _str(entry).strip_edges()
			if owned.has(weapon_id) and not loadout.has(weapon_id):
				loadout.append(weapon_id)
		agent["slot"] = i
		agent["mods"] = mods
		agent["loadout"] = loadout
		# AGGRESSIONS-REGLER: gemerkte Stellung -1..+1 (Mitte = kein Schlüssel)
		var stance := clampf(_float(agent.get("stance"), 0.0), -1.0, 1.0)
		if absf(stance) < 0.001:
			agent.erase("stance")
		else:
			agent["stance"] = stance
		# Mitgenommene Ausrüstung (Kopf): nur gültige Waffen und volle Gürtel-Ladungen; leer = Schlüssel weg (alte Dateien
		# bleiben, wie sie waren)
		var carry := _clean_carry(agent.get("carry"))
		if carry.is_empty():
			agent.erase("carry")
		else:
			agent["carry"] = carry
		agents.append(agent)
	profile["agents"] = agents
	var missions := {}
	var raw_missions: Variant = profile.get("missions")
	if raw_missions is Dictionary:
		for key: Variant in raw_missions:
			var mission := _str(key).strip_edges()
			if mission != "":
				missions[mission] = _clean_mission((raw_missions as Dictionary)[key])
	profile["missions"] = missions
	# Eigene HQs je Karte (player_hq.gd säubert die Einträge beim Lesen): nur Wörterbücher mit Kennung
	var hqs := {}
	var raw_hqs: Variant = profile.get("hqs")
	if raw_hqs is Dictionary:
		for key: Variant in raw_hqs:
			var hq: Variant = (raw_hqs as Dictionary)[key]
			if _str(key).strip_edges() != "" and hq is Dictionary and _str((hq as Dictionary).get("code", "")) != "":
				hqs[_str(key).strip_edges()] = hq
	profile["hqs"] = hqs
	var stats: Dictionary = profile.get("stats") if profile.get("stats") is Dictionary else {}
	for key: String in ["missions_won", "credits_earned", "penalties", "civilians_killed"]:
		stats[key] = maxi(_int(stats.get(key), 0), 0)
	profile["stats"] = stats
	# Multiplayer Stufe 4 (2026-11-18): net_booked und stats.mp_* säubern – fehlen sie (Einzelspieler-Profil), bleibt alles wie bisher
	_net_normalize(profile)
	return profile


static func _clean_mission(value: Variant) -> Dictionary:
	var entry: Dictionary = value if value is Dictionary else {}
	var wins := maxi(_int(entry.get("wins"), 0), 0)
	var best := _float(entry.get("best_time"), -1.0)
	return {"wins": wins, "attempts": maxi(_int(entry.get("attempts"), 0), wins), "best_time": best if best >= 0.0 else -1.0,
		"first_win": maxi(_int(entry.get("first_win"), 0), 0), "paid": maxi(_int(entry.get("paid"), 0), 0)}


static func _zero_mods() -> Dictionary:
	var mods := {}
	for part: String in Shop.PARTS:
		mods[part] = 0
	return mods


## Mitgenommene Ausrüstung säubern (Kopf, carry): weapons = bekannte Waffen ohne Gürtelstücke, ohne Doppelte, Reihenfolge
## bleibt (die erste kommt in die Hand); belt = Gürtelstücke mit 1..Config.MEDIKIT_CARRY_MAX Ladungen (leere fallen weg);
## from/from_key = Text. Immer eine NEUE Kopie; {} = nichts mitgenommen (auch ohne Waffen und ohne Gürtel).
static func _clean_carry(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var raw: Dictionary = value
	var weapons: Array = []
	var raw_weapons: Variant = raw.get("weapons")
	if raw_weapons is Array:
		for entry: Variant in raw_weapons:
			var weapon_id := _str(entry).strip_edges()
			if Weapons.has(weapon_id) and not Weapons.is_item(weapon_id) and not weapons.has(weapon_id):
				weapons.append(weapon_id)
	var belt := {}
	var raw_belt: Variant = raw.get("belt")
	if raw_belt is Dictionary:
		for key: Variant in raw_belt:
			var item_id := _str(key).strip_edges()
			var charges := clampi(_int((raw_belt as Dictionary)[key], 0), 0, Config.MEDIKIT_CARRY_MAX)
			if charges > 0 and Weapons.has(item_id) and Weapons.is_item(item_id):
				belt[item_id] = charges
	if weapons.is_empty() and belt.is_empty():
		return {}
	return {"weapons": weapons, "belt": belt, "from": _str(raw.get("from", "")).strip_edges(),
		"from_key": _str(raw.get("from_key", "")).strip_edges()}


# ==============================================================================
#  NAMEN UND KENNUNGEN
# ==============================================================================

## Anzeigename aus einer Eingabe: Großbuchstaben, nur NAME_CHARS, Leerraum zusammengezogen, höchstens DISPLAY_MAX Zeichen
static func clean_display(text: String) -> String:
	var out := ""
	for raw: String in text.to_upper():
		var c := " " if raw == "\t" or raw == "\n" or raw == "\r" else raw
		if not NAME_CHARS.contains(c):
			continue
		if c == " " and (out == "" or out.ends_with(" ")):
			continue
		out += c
	return out.strip_edges().left(DISPLAY_MAX).strip_edges()


## Was am eingetippten Namen nicht stimmt (Anzeige unter dem Eingabefeld), "" = in Ordnung. ignore_id: das eigene Profil
## (Umbenennen) zählt nicht als vergeben.
static func name_problem(text: String, ignore_id := "") -> String:
	var name := clean_display(text)
	if name == "":
		return "ENTER A NAME"
	var typed := " ".join(text.strip_edges().to_upper().split(" ", false))
	if typed.length() > DISPLAY_MAX:
		return "MAX %d CHARACTERS" % DISPLAY_MAX
	if typed != name:
		return "LETTERS, DIGITS, SPACE AND - _ . ONLY"
	for entry: Dictionary in list():
		if str(entry["id"]) != ignore_id and str(entry["display"]) == name:
			return "NAME ALREADY TAKEN"
	return ""


## Dateiname aus dem Anzeigenamen: "HUY TRAN" -> "huy_tran", Umlaute ausgeschrieben; leer -> "user"
static func slug(display: String) -> String:
	var text := display.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
	var out := ""
	for c: String in text:
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif out != "" and not out.ends_with("_"):
			out += "_"
	# Platz für einen Zähler ("_12") lassen, damit auch die eindeutige Kennung unter ID_MAX bleibt
	out = out.left(ID_MAX - 4).trim_suffix("_")
	# Windows-Gerätenamen (CON, NUL, AUX, PRN, COM0-9, LPT0-9) lassen sich auch mit Endung nicht als Datei anlegen –
	# "CON" bekommt die Kennung "con_user", der Anzeigename bleibt "CON"
	if out in ["con", "prn", "aux", "nul"] or (out.length() == 4 and (out.begins_with("com") or out.begins_with("lpt"))
			and out[3] >= "0" and out[3] <= "9"):
		out += "_user"
	return out if out != "" else "user"


## Nur a-z, 0-9 und _, nicht leer, höchstens ID_MAX Zeichen
static func is_valid_id(id: String) -> bool:
	if id == "" or id.length() > ID_MAX:
		return false
	for c: String in id:
		if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_"):
			return false
	return true


## Gibt es dieses Profil auf der Platte (irgendeine Fassung)?
static func exists(id: String) -> bool:
	if not is_valid_id(id):
		return false
	var path := file_path(id)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + TMP) or FileAccess.file_exists(path + BAK)


static func profile_dir() -> String:
	return root.path_join(DIR_NAME)


static func file_path(id: String) -> String:
	return profile_dir().path_join(id + EXT)


static func cfg_path() -> String:
	return root.path_join(CFG_NAME)


# ==============================================================================
#  AKTIVES PROFIL
# ==============================================================================

## Kennung des aktiven Profils, "" = keins (oder das gewählte gibt es nicht mehr). Erster Aufruf im Prozess: der zuletzt
## gewählte Nutzer aus profiles.cfg. Ob es sich auch LESEN lässt, sagt active().is_empty().
static func active_id() -> String:
	if not Engine.has_meta(META):
		Engine.set_meta(META, last_id())
	var id := str(Engine.get_meta(META))
	if id == "":
		return ""
	if id == _cache_id or exists(id):
		return id
	return ""


## Aktives Profil wählen ("" = keins). Merkt es in profiles.cfg (Vorauswahl beim nächsten Start) und setzt last_played.
## false = es gibt kein Profil mit dieser Kennung (dann bleibt alles, wie es war).
static func set_active(id: String) -> bool:
	id = id.strip_edges()
	if id != "" and not exists(id):
		return false
	Engine.set_meta(META, id)
	_cache = {}
	_cache_id = ""
	if id == "":
		return true
	var cfg := _cfg()
	cfg.set_value(CFG_SECTION, "last", id)
	cfg.save(cfg_path())
	var profile := active()
	if not profile.is_empty():
		profile["last_played"] = _now()
		save(profile)
	return true


## Das aktive Profil (zwischengespeichert, bei set_active neu geladen); {} = keins. Das zurückgegebene Dictionary IST der
## Zwischenspeicher – ändern nur über die Funktionen hier (buy_*, set_loadouts, record_result), die auch speichern.
static func active() -> Dictionary:
	var id := active_id()
	if id == "":
		return {}
	if _cache_id == id and not _cache.is_empty():
		return _cache
	var profile := load_profile(id)
	_cache = profile
	_cache_id = id if not profile.is_empty() else ""
	return profile


## Zuletzt gewählter Nutzer aus profiles.cfg, wenn es ihn noch gibt – sonst "" (Vorauswahl der Profilwahl)
static func last_id() -> String:
	var id := str(_cfg().get_value(CFG_SECTION, "last", ""))
	return id if exists(id) else ""


## Wirkt ein Profil auf dieses Spiel? (aktiv UND kein Editor-Testlauf) – für Anzeigen von Geld und Strafen
static func enabled() -> bool:
	return not suppressed and not active().is_empty()


## Kleine Menü-Einstellung aus profiles.cfg [game] (z. B. "faction" für FREE ROAM)
static func get_setting(key: String, fallback: Variant = null) -> Variant:
	return _cfg().get_value(GAME_SECTION, key, fallback)


static func set_setting(key: String, value: Variant) -> void:
	var cfg := _cfg()
	cfg.set_value(GAME_SECTION, key, value)
	cfg.save(cfg_path())


# ==============================================================================
#  MENUE-MIX (2026-11-24): PLAY AGAIN – LETZTE PARTIE JE PROFIL (Bauplan scratchpad menue_bau/PLAN.md 4)
# ==============================================================================

## Letzte Partie des AKTIVEN Profils (profiles.cfg [last_match] <Profil-ID>): {"v": 1, "kind": "vspc" | "mp" | "campaign" | "free",
## "<Art>": {…, "at": Unix-Zeit}, …} – je Art die zuletzt gemerkte, kind = die zuletzt gespielte. Immer eine gesäuberte NEUE Kopie: v
## muss 1 sein, nur bekannte Arten, jeder Teil ein Dictionary; fehlt der Teil von kind, gilt die jüngste vorhandene Art (nach "at").
## {} = nichts (kein Profil, noch nie gespielt, unlesbar). Liest nur – auch im Editor-Testlauf.
static func last_match() -> Dictionary:
	var id := active_id()
	if id == "" or not is_valid_id(id):
		return {}
	return _clean_last(_cfg().get_value(LAST_SECTION, id, {}))


## Partie merken – Host-Sitzung bei jedem erfolgreichen START ("vspc"/"mp", NetSession.setup_snapshot), Menü beim Start von FREE ROAM
## ("free") und bei ACCEPT MISSION ("campaign"): d[kind] = Kopie von data + "at" (Unix-Zeit), d.kind = kind, die anderen Arten bleiben.
## Nur mit aktivem Profil und nie im Editor-Testlauf (suppressed); nur einfache Werte (Objekte → nicht gemerkt), größer als
## LAST_MAX_BYTES → nicht gemerkt. Schreibt profiles.cfg unter root (Prüfläufe biegen root um). Einmal je Start, nie je Bild.
static func remember_match(kind: String, data: Dictionary) -> void:
	if suppressed or not LAST_KINDS.has(kind):
		return
	var id := active_id()
	if id == "" or not is_valid_id(id):
		return
	if not _last_plain(data, LAST_DEPTH):
		push_warning("Profiles.remember_match: %s enthält keine einfachen Werte – nicht gemerkt" % kind)
		return
	var cfg := _cfg()
	var d := _clean_last(cfg.get_value(LAST_SECTION, id, {}))
	var part := data.duplicate(true)
	part["at"] = _now()
	d[kind] = part
	d["v"] = LAST_VERSION
	d["kind"] = kind
	if var_to_str(d).to_utf8_buffer().size() > LAST_MAX_BYTES:
		push_warning("Profiles.remember_match: %s zu groß – nicht gemerkt" % kind)
		return
	cfg.set_value(LAST_SECTION, id, d)
	cfg.save(cfg_path())


## Eintrag [last_match] säubern (siehe last_match) – {} wenn nicht lesbar oder ohne einen einzigen Teil
static func _clean_last(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var raw: Dictionary = value
	if _int(raw.get("v"), 0) != LAST_VERSION:
		return {}
	var out := {}
	var newest := ""
	var newest_at := -1
	for k: String in LAST_KINDS:
		var part: Variant = raw.get(k)
		if not (part is Dictionary):
			continue
		out[k] = (part as Dictionary).duplicate(true)
		var at := _int((part as Dictionary).get("at"), 0)
		if at > newest_at:
			newest_at = at
			newest = k
	if newest == "":
		return {}
	var kind := str(raw.get("kind", ""))
	out["v"] = LAST_VERSION
	out["kind"] = kind if out.has(kind) and LAST_KINDS.has(kind) else newest
	return out


## Nur einfache Werte (Zahl, Text, Wahrheitswert, null, Vektoren/Farben, Listen und Dictionaries davon) bis zur Tiefe depth
static func _last_plain(v: Variant, depth: int) -> bool:
	if depth < 0:
		return false
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_ARRAY:
			for x: Variant in (v as Array):
				if not _last_plain(x, depth - 1):
					return false
		TYPE_DICTIONARY:
			for k: Variant in (v as Dictionary).keys():
				if not _last_plain(k, depth - 1) or not _last_plain((v as Dictionary)[k], depth - 1):
					return false
	return true


## AGGRESSIONS-REGLER (Nutzer 2026-11-10: „Merken je Agent im Profil“): zuletzt gewählte Stellung eines Agentenplatzes (0..3) im AKTIVEN
## Profil, -1..+1; 0 ohne Profil und im Editor-Testlauf. squad.spawn setzt sie, agent_stance schreibt sie nach dem Ziehen zurück.
static func agent_stance(slot: int) -> float:
	if suppressed:
		return 0.0
	var profile := active()
	if profile.is_empty():
		return 0.0
	return clampf(_float(_agent(profile, slot).get("stance"), 0.0), -1.0, 1.0)


static func set_agent_stance(slot: int, value: float) -> bool:
	if suppressed:
		return false
	var profile := active()
	var agent := _agent(profile, slot)
	if agent.is_empty():
		return false
	var v := clampf(value, -1.0, 1.0)
	if absf(v) < 0.001:
		agent.erase("stance")
	else:
		agent["stance"] = v
	return save(profile)


## Mods eines Agenten (Platz 0..3) des AKTIVEN Profils für squad.spawn; {} = keine (kein Profil, Editor-Testlauf oder
## alles auf Stufe 0 – dann bleibt der Agent genau wie ohne Profil).
static func agent_mods(slot: int) -> Dictionary:
	if suppressed:
		return {}
	var profile := active()
	if profile.is_empty():
		return {}
	var any := false
	var out := {}
	for part: String in Shop.PARTS:
		var level := mod_level(profile, slot, part)
		out[part] = level
		any = any or level > 0
	return out if any else {}


# ==============================================================================
#  BESITZ, KÄUFE, AUSRÜSTUNG
# ==============================================================================

static func mission_key(path: String) -> String:
	return path.get_file().get_basename()


static func owns(profile: Dictionary, weapon_id: String) -> bool:
	var owned: Variant = profile.get("owned")
	return owned is Array and (owned as Array).has(weapon_id)


## Stufe 0..3 eines Körperteils eines Agenten (0 bei allem Unbekannten). Auch ein noch nicht normalisiertes Profil mit
## alten Teilen liefert die richtige Stufe (Shop.migrate_mods).
static func mod_level(profile: Dictionary, slot: int, part: String) -> int:
	var agent := _agent(profile, slot)
	var mods: Variant = agent.get("mods")
	if not (mods is Dictionary):
		return 0
	return int(Shop.migrate_mods(mods as Dictionary).get(part, 0))


## Warum diese Waffe nicht kaufbar ist ("" = kaufbar): NO USER, UNKNOWN ITEM, ALREADY OWNED, NOT ENOUGH CREDITS
static func weapon_problem(profile: Dictionary, weapon_id: String) -> String:
	if profile.is_empty():
		return ERR_NO_USER
	if not Weapons.has(weapon_id) or Shop.price(weapon_id) < 0:
		return ERR_UNKNOWN
	if owns(profile, weapon_id):
		return ERR_OWNED
	if _int(profile.get("credits"), 0) < Shop.price(weapon_id):
		return ERR_CREDITS
	return ""


## Waffe/Ausrüstung kaufen: "" = gekauft und gespeichert, sonst der Grund (weapon_problem, SAVE FAILED – dann ist nichts
## gebucht).
static func buy_weapon(profile: Dictionary, weapon_id: String) -> String:
	var why := weapon_problem(profile, weapon_id)
	if why != "":
		return why
	normalize(profile)
	var credits := int(profile["credits"])
	profile["credits"] = credits - Shop.price(weapon_id)
	(profile["owned"] as Array).append(weapon_id)
	if not save(profile):
		# save() normalisiert VOR dem Schreiben und legt dabei eine NEUE owned-Liste ins Profil – zurückgenommen wird
		# darum an der Liste, die jetzt drinsteckt (eine vorher gemerkte wäre schon abgehängt: Ware gratis im Cache)
		profile["credits"] = credits
		(profile["owned"] as Array).erase(weapon_id)
		return ERR_SAVE
	return ""


## Warum die nächste Stufe nicht kaufbar ist ("" = kaufbar): NO USER, UNKNOWN AGENT, UNKNOWN PART, MAXIMUM LEVEL,
## INSTALL A CHEST FIRST (jedes Teil außer der Brust, solange die Brust auf Stufe 0 steht), NOT ENOUGH CREDITS
static func mod_problem(profile: Dictionary, slot: int, part: String) -> String:
	if profile.is_empty():
		return ERR_NO_USER
	if slot < 0 or slot >= SLOTS:
		return ERR_AGENT
	if not Shop.PARTS.has(part):
		return ERR_PART
	var level := mod_level(profile, slot, part)
	if level >= Shop.MOD_MAX:
		return ERR_MAX
	if part != Shop.PART_REQUIRED and mod_level(profile, slot, Shop.PART_REQUIRED) < 1:
		return ERR_CHEST_FIRST
	if _int(profile.get("credits"), 0) < Shop.mod_cost(level + 1):
		return ERR_CREDITS
	return ""


## Nächste Stufe eines Körperteils kaufen (Kosten Shop.MOD_COST): "" = gekauft und gespeichert, sonst der Grund
static func buy_mod(profile: Dictionary, slot: int, part: String) -> String:
	var why := mod_problem(profile, slot, part)
	if why != "":
		return why
	normalize(profile)
	var level := mod_level(profile, slot, part)
	var credits := int(profile["credits"])
	profile["credits"] = credits - Shop.mod_cost(level + 1)
	(profile["agents"][slot]["mods"] as Dictionary)[part] = level + 1
	if not save(profile):
		# Wie bei buy_weapon: save() hat dem Agenten schon ein NEUES mods-Dictionary gegeben – dort zurücknehmen
		profile["credits"] = credits
		(profile["agents"][slot]["mods"] as Dictionary)[part] = level
		return ERR_SAVE
	return ""


## WAFFENVERKAUF IM PFANDHAUS SOFORT BUCHEN (freies Spiel – pawnshops.sell; in einer Mission steht er vorläufig im Kassenbuch und
## commit_mods bucht ihn beim Sieg): credit aufs Guthaben (gedeckelt auf CREDITS_MAX) und speichern. "" = gebucht, sonst der
## Grund (NO USER, UNKNOWN ITEM, SAVE FAILED – dann ist nichts gebucht). Die Waffe selbst steht nicht im Profil: Verkauft wird
## das Stück aus dem Inventar des Agenten, nicht der Besitz der Waffenkammer.
static func sell_weapon(profile: Dictionary, weapon_id: String, credit: int) -> String:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return ERR_NO_USER
	if not Weapons.has(weapon_id) or credit <= 0:
		return ERR_UNKNOWN
	normalize(profile)
	var before := int(profile["credits"])
	profile["credits"] = clampi(before + credit, 0, CREDITS_MAX)
	if not save(profile):
		profile["credits"] = before
		return ERR_SAVE
	return ""


## EIGENES HQ (player_hq.gd): Zustand des HQ einer Karte (Kopie, {} = keins)
static func hq_record(profile: Dictionary, key: String) -> Dictionary:
	var hqs: Variant = profile.get("hqs")
	if not (hqs is Dictionary):
		return {}
	var value: Variant = (hqs as Dictionary).get(key)
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


## HQ-Kauf SOFORT buchen (freies Spiel): cost abziehen, Zustand der Karte setzen, speichern. "" = gebucht, sonst der Grund (NO USER,
## NOT ENOUGH CREDITS, SAVE FAILED – dann ist nichts gebucht).
static func buy_hq(profile: Dictionary, key: String, record: Dictionary, cost: int) -> String:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return ERR_NO_USER
	normalize(profile)
	var before := int(profile["credits"])
	if before < cost:
		return ERR_CREDITS
	var old: Variant = (profile["hqs"] as Dictionary).get(key)
	profile["credits"] = before - maxi(cost, 0)
	(profile["hqs"] as Dictionary)[key] = record.duplicate(true)
	if not save(profile):
		profile["credits"] = before
		if old is Dictionary:
			(profile["hqs"] as Dictionary)[key] = old
		else:
			(profile["hqs"] as Dictionary).erase(key)
		return ERR_SAVE
	return ""


## HQ-Zustand ohne Kosten speichern (freies Spiel: Wache gefallen, Radar zerstört). "" = gespeichert.
static func save_hq(profile: Dictionary, key: String, record: Dictionary) -> String:
	return buy_hq(profile, key, record, 0)


## Ist dieser Kassenbuch-Eintrag (bzw. diese Zeile des Endschirms) ein HQ-Posten ("part" mit HQ_PART_PREFIX)?
static func is_hq_entry(entry: Dictionary) -> bool:
	return _str(entry.get("kind", "")) == HQ_KIND or _str(entry.get("part", "")).begins_with(HQ_PART_PREFIX)


## LOHN EINES AUFTRAGS IM FREIEN SPIEL (mission/free_jobs.gd, Nutzer 2026-10-25: „dafür bekomme ich in der Map Geld“): credit aufs
## Guthaben (gedeckelt) und speichern, in stats.credits_earned mitgezählt. "" = gebucht, sonst der Grund (NO USER, SAVE FAILED).
static func earn(profile: Dictionary, credit: int) -> String:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return ERR_NO_USER
	if credit <= 0:
		return ""
	normalize(profile)
	var before := int(profile["credits"])
	var earned := int((profile["stats"] as Dictionary).get("credits_earned", 0))
	profile["credits"] = clampi(before + credit, 0, CREDITS_MAX)
	(profile["stats"] as Dictionary)["credits_earned"] = earned + credit
	if not save(profile):
		profile["credits"] = before
		(profile["stats"] as Dictionary)["credits_earned"] = earned
		return ERR_SAVE
	return ""


## STRAFE FÜR EINEN GESCHEITERTEN AUFTRAG (mission/free_jobs.gd, Nutzer 2026-10-25: „wenn ich sie nicht lösen kann, kostet mich das
## Geld“): amount vom Guthaben (nie unter 0), in stats.penalties mitgezählt, speichern. Rückgabe: wirklich abgezogen (0 ohne Profil
## oder wenn das Speichern scheitert – dann ist nichts abgezogen).
static func charge(profile: Dictionary, amount: int) -> int:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))) or amount <= 0:
		return 0
	normalize(profile)
	var before := int(profile["credits"])
	var taken := mini(amount, before)
	var penalties := int((profile["stats"] as Dictionary).get("penalties", 0))
	profile["credits"] = before - taken
	(profile["stats"] as Dictionary)["penalties"] = penalties + taken
	if not save(profile):
		profile["credits"] = before
		(profile["stats"] as Dictionary)["penalties"] = penalties
		return 0
	return taken


## Ist dieser Kassenbuch-Eintrag ein Waffenverkauf (SALE_KIND bzw. "part" mit SALE_PART_PREFIX)?
static func is_sale_entry(entry: Dictionary) -> bool:
	return _str(entry.get("kind", "")) == SALE_KIND or _str(entry.get("part", "")).begins_with(SALE_PART_PREFIX)


## VORLÄUFIGE KÄUFE EINER MISSION VERBUCHEN (cyber_labs.gd, Kassenbuch – Nutzer 2026-10-12: „Wenn eine Mission erfolgreich war,
## werden die Körpermodifikationen … ins Menü übernommen“). mission_runner._record_result ruft das nur bei einem SIEG.
## VERKÄUFE IM PFANDHAUS (Nutzer 2026-10-13) stehen im selben Kassenbuch ({kind "sale", slot, part "sale:<Waffe>", weapon,
## credit, cost = −credit, profile}) und werden hier in derselben Reihenfolge gebucht: Erlös EINMAL aufs Guthaben (gedeckelt),
## ein Verkauf vor einem Kauf bezahlt ihn also auch beim Buchen. Zeilen: {kind "sale", slot, part, weapon, level 0, cost, credit}
## in "saved" bzw. mit why (NO USER, PROFILE CHANGED, UNKNOWN ITEM) in "failed" – mission_hud trennt sie von den Implantaten.
## purchases = das Kassenbuch in Kaufreihenfolge, je {slot, part, level, cost, profile (Kennung)}. Jeder Eintrag muss genau
## die nächste Stufe sein (sonst LEVEL CHANGED) und wird geprüft wie buy_mod (mod_problem) – mit den Einträgen davor schon
## gebucht: Eine Brust aus derselben Mission erfüllt die Brust-Pflicht der Arme danach. Bezahlt wird Shop.mod_cost(level),
## genau einmal (gebucht war im Einsatz ja noch nichts). Was nicht mehr passt (anderes Profil, Stufe inzwischen anders, Geld
## fehlt), fällt MIT GRUND heraus, der Rest wird gebucht. EINMAL gespeichert; klappt das nicht, ist nichts gebucht (Credits
## und Stufen zurück, Grund SAVE FAILED). Nichts bei suppressed (Editor-Test) oder ohne Profil (alles mit NO USER zurück).
## Rückgabe {"saved": [{slot, part, level, cost}], "failed": [{slot, part, level, cost, why}]}.
static func commit_mods(profile: Dictionary, purchases: Array) -> Dictionary:
	var saved: Array = []
	var failed: Array = []
	var id := _str(profile.get("id", ""))
	var usable := not suppressed and not profile.is_empty() and is_valid_id(id)
	var credits_before := 0
	var mods_before: Array = []
	var hqs_before := {}
	if usable:
		normalize(profile)
		credits_before = int(profile["credits"])
		hqs_before = (profile["hqs"] as Dictionary).duplicate(true)
		for agent: Variant in profile["agents"]:
			mods_before.append(((agent as Dictionary)["mods"] as Dictionary).duplicate())
	for value: Variant in purchases:
		if not (value is Dictionary):
			continue
		var entry: Dictionary = value
		var slot := _int(entry.get("slot"), -1)
		var part := _str(entry.get("part", ""))
		if is_hq_entry(entry):
			# EIGENES HQ (player_hq.gd): Kosten einmal abbuchen bzw. den Zustand der Karte übernehmen (der letzte Schnappschuss gilt)
			var cost := maxi(_int(entry.get("cost"), 0), 0)
			var hq_line := {"kind": HQ_KIND, "slot": slot, "part": part, "level": 0, "cost": cost}
			var hq_why := ""
			if not usable:
				hq_why = ERR_NO_USER
			elif _str(entry.get("profile", "")) != "" and _str(entry.get("profile", "")) != id:
				hq_why = ERR_PROFILE_CHANGED
			elif int(profile["credits"]) < cost:
				hq_why = ERR_CREDITS
			if hq_why != "":
				hq_line["why"] = hq_why
				failed.append(hq_line)
				continue
			if part == HQ_STATE_PART and entry.get("record") is Dictionary:
				(profile["hqs"] as Dictionary)[_str(entry.get("mission", ""))] = (entry["record"] as Dictionary).duplicate(true)
			else:
				profile["credits"] = int(profile["credits"]) - cost
			saved.append(hq_line)
			continue
		if is_sale_entry(entry):
			# VERKAUF (Kopf dieser Funktion): nur Profil prüfen, Erlös gutschreiben – kein Körperteil, keine Stufe
			var credit := maxi(_int(entry.get("credit"), -_int(entry.get("cost"), 0)), 0)
			var weapon := _str(entry.get("weapon", ""))
			if weapon == "":
				weapon = part.trim_prefix(SALE_PART_PREFIX)
			var sale := {"kind": SALE_KIND, "slot": slot, "part": SALE_PART_PREFIX + weapon, "weapon": weapon, "level": 0,
				"cost": -credit, "credit": credit}
			var seller := _str(entry.get("profile", ""))
			var refused := ""
			if not usable:
				refused = ERR_NO_USER
			elif seller != "" and seller != id:
				refused = ERR_PROFILE_CHANGED
			elif credit <= 0:
				refused = ERR_UNKNOWN
			if refused != "":
				sale["why"] = refused
				failed.append(sale)
				continue
			profile["credits"] = clampi(int(profile["credits"]) + credit, 0, CREDITS_MAX)
			saved.append(sale)
			continue
		var level := _int(entry.get("level"), 0)
		var line := {"slot": slot, "part": part, "level": level,
			"cost": Shop.mod_cost(level) if level > 0 and level <= Shop.MOD_MAX else 0}
		var why := ""
		var owner := _str(entry.get("profile", ""))
		if not usable:
			why = ERR_NO_USER
		elif owner != "" and owner != id:
			why = ERR_PROFILE_CHANGED
		elif level != mod_level(profile, slot, part) + 1:
			why = ERR_LEVEL
		else:
			why = mod_problem(profile, slot, part)
		if why != "":
			line["why"] = why
			failed.append(line)
			continue
		profile["credits"] = int(profile["credits"]) - int(line["cost"])
		(profile["agents"][slot]["mods"] as Dictionary)[part] = level
		saved.append(line)
	if saved.is_empty():
		return {"saved": saved, "failed": failed}
	if not save(profile):
		# Wie bei buy_mod: save() hat den Agenten NEUE mods-Dictionaries gegeben – ganz zurück auf die gemerkten Stände
		profile["credits"] = credits_before
		profile["hqs"] = hqs_before
		var agents: Array = profile["agents"]
		for i in mini(mods_before.size(), agents.size()):
			(agents[i] as Dictionary)["mods"] = mods_before[i]
		for done: Dictionary in saved:
			done["why"] = ERR_SAVE
			failed.append(done)
		saved = []
	return {"saved": saved, "failed": failed}


## Eigene Ausrüstung eines Agenten (Briefing OWN LOADOUT, Startwert)
static func loadout(profile: Dictionary, slot: int) -> Array:
	var value: Variant = _agent(profile, slot).get("loadout")
	return (value as Array).duplicate() if value is Array else []


## MITGENOMMENE AUSRÜSTUNG eines Agenten (Kopf, carry): {"weapons": [Kennungen, die erste in die Hand], "belt": {Gürtel-Kennung:
## Ladungen 1..MEDIKIT_CARRY_MAX}, "from": Titel der Mission, in der er sie trug, "from_key": ihr Schlüssel} – eine Kopie;
## {} = keine (nie gewonnen, im letzten Sieg gefallen, nichts dabei gehabt). Das Briefing einer Kampagnenmission wählt sie
## vor, mission_runner._place_squad setzt damit die Gürtel-Ladungen.
static func carry(profile: Dictionary, slot: int) -> Dictionary:
	return _clean_carry(_agent(profile, slot).get("carry"))


## Eigene Ausrüstungen der vier Agenten setzen (Briefing: ACCEPT mit OWN LOADOUT) und speichern. loadouts = bis zu vier
## Listen von Kennungen; nicht Besessenes und Doppeltes fällt weg, fehlende Plätze bleiben, wie sie waren.
static func set_loadouts(profile: Dictionary, loadouts: Array) -> bool:
	if profile.is_empty():
		return false
	normalize(profile)
	var agents: Array = profile["agents"]
	for i in mini(loadouts.size(), SLOTS):
		if loadouts[i] is Array:
			agents[i]["loadout"] = (loadouts[i] as Array).duplicate()
	return save(profile)   # save normalisiert: filtert auf Besitz


# ==============================================================================
#  MISSIONEN UND ERGEBNISSE
# ==============================================================================

## Stand einer Mission im Profil (Kopie mit Vorgaben – auch für nie gespielte): {wins, attempts, best_time, first_win, paid}
static func mission_stats(profile: Dictionary, key: String) -> Dictionary:
	var missions: Variant = profile.get("missions")
	var entry: Variant = (missions as Dictionary).get(key) if missions is Dictionary else null
	return _clean_mission(entry)


## Diese Mission schon einmal gewonnen?
static func has_won(profile: Dictionary, key: String) -> bool:
	return int(mission_stats(profile, key)["wins"]) > 0


## Anzahl verschiedener gewonnener Missionen
static func won_count(profile: Dictionary) -> int:
	var count := 0
	var missions: Variant = profile.get("missions")
	if missions is Dictionary:
		for key: Variant in missions:
			if _int(_clean_mission((missions as Dictionary)[key])["wins"], 0) > 0:
				count += 1
	return count


## Ergebnis einer Mission verbuchen und speichern (mission_runner._end, genau einmal). result wie im Vertrag: {won, time,
## key, first_win, base, penalty, penalties {civilian_killed, …}, payout, kept [ids], reward_weapons [ids], mods_lost}.
## Immer: attempts + 1, getötete Zivilisten in die Statistik. Nur bei einem Sieg: wins, best_time, first_win, paid, das
## Geld (payout, nie negativ), die behaltenen und die Belohnungswaffen in den Besitz, stats.penalties += tatsächlich
## abgezogene Credits (base - payout). Nichts bei suppressed (Editor-Test) oder ohne Profil. mods_lost wird (noch) nicht
## ausgewertet: kein Agent verliert seine Mods.
## MITNEHMEN (Nutzer 2026-10-12, Kopf carry): carry_kits = je Platz 0..3 ein Dictionary (die neue Ausrüstung; {} = löschen,
## der Agent ist gefallen) oder null (unverändert) – nur bei einem Sieg ausgewertet, eine Niederlage lässt carry stehen.
## Die vorläufig gekauften Mods bucht NICHT diese Funktion, sondern commit_mods (eigener Rückgabewert für den Endschirm).
static func record_result(profile: Dictionary, result: Dictionary) -> bool:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return false
	var key := _str(result.get("key", "")).strip_edges()
	if key == "":
		push_warning("Profil: Missionsergebnis ohne Schlüssel – nicht verbucht")
		return false
	var before := profile.duplicate(true) if not _net_dry else {}
	normalize(profile)
	var now := _now()
	var missions: Dictionary = profile["missions"]
	var entry := _clean_mission(missions.get(key))
	missions[key] = entry
	entry["attempts"] = int(entry["attempts"]) + 1
	var stats: Dictionary = profile["stats"]
	var counts: Variant = result.get("penalties", {})
	if counts is Dictionary:
		stats["civilians_killed"] = int(stats["civilians_killed"]) + maxi(_int((counts as Dictionary).get("civilian_killed"), 0), 0)
	if bool(result.get("won", false)):
		var payout := clampi(_int(result.get("payout"), 0), 0, CREDITS_MAX)
		var base := maxi(_int(result.get("base"), payout), payout)
		entry["wins"] = int(entry["wins"]) + 1
		var time := _float(result.get("time"), -1.0)
		if time >= 0.0 and (float(entry["best_time"]) < 0.0 or time < float(entry["best_time"])):
			entry["best_time"] = snappedf(time, 0.01)
		if int(entry["first_win"]) <= 0:
			entry["first_win"] = now
		entry["paid"] = int(entry["paid"]) + payout
		profile["credits"] = clampi(int(profile["credits"]) + payout, 0, CREDITS_MAX)
		stats["missions_won"] = int(stats["missions_won"]) + 1
		stats["credits_earned"] = int(stats["credits_earned"]) + payout
		stats["penalties"] = int(stats["penalties"]) + base - payout
		var owned: Array = profile["owned"]
		for list_key: String in ["kept", "reward_weapons"]:
			var ids: Variant = result.get(list_key, [])
			if not (ids is Array):
				continue
			for value: Variant in ids:
				var weapon_id := _str(value)
				if Weapons.has(weapon_id) and not owned.has(weapon_id):
					owned.append(weapon_id)
		var kits: Variant = result.get("carry_kits")
		if kits is Array:
			var agents: Array = profile["agents"]
			for i in mini((kits as Array).size(), agents.size()):
				var kit: Variant = (kits as Array)[i]
				if not (kit is Dictionary):
					continue   # null: dieser Platz bleibt, wie er war
				var clean := _clean_carry(kit)
				if clean.is_empty():
					(agents[i] as Dictionary).erase("carry")
				else:
					(agents[i] as Dictionary)["carry"] = clean
	profile["last_played"] = now
	if save(profile):
		return true
	_net_restore(profile, before)
	return false


# ==============================================================================
#  KAMPAGNEN (linear: Mission n ist frei, wenn Mission n-1 gewonnen ist)
# ==============================================================================

## Missionen einer Kampagne in Spielreihenfolge (MissionData.list_missions: {path, file, key, title, campaign,
## campaign_order, player_faction, …}), sortiert nach campaign_order, dann Titel, dann Schlüssel. Kaputte Dateien fehlen.
static func campaign_missions(campaign: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if campaign == "":
		return out
	for entry: Dictionary in MissionData.list_missions():
		if not entry.has("error") and str(entry.get("campaign", "")) == campaign:
			out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("campaign_order", 1)) != int(b.get("campaign_order", 1)):
			return int(a.get("campaign_order", 1)) < int(b.get("campaign_order", 1))
		if str(a.get("title", "")) != str(b.get("title", "")):
			return str(a.get("title", "")) < str(b.get("title", ""))
		return str(a.get("key", "")) < str(b.get("key", "")))
	return out


## Einzelne Missionen (keine Kampagne), nach Titel – das Menü SINGLE MISSIONS. Kaputte Dateien fehlen.
static func single_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in MissionData.list_missions():
		if not entry.has("error") and str(entry.get("campaign", "")) == "":
			out.append(entry)
	return out


## Fortschritt: {done (gewonnene Missionen der Kampagne), total, next_index (erste nicht gewonnene, -1 = alle gewonnen
## oder leer), complete (alle gewonnen, mindestens eine), next (deren Eintrag oder {})}. missions: campaign_missions, wenn
## der Aufrufer sie schon hat (sonst wird neu gelistet).
static func campaign_progress(profile: Dictionary, campaign: String, missions: Array = []) -> Dictionary:
	var chain: Array = missions if not missions.is_empty() else campaign_missions(campaign)
	var done := 0
	var next_index := -1
	for i in chain.size():
		if has_won(profile, str((chain[i] as Dictionary).get("key", ""))):
			done += 1
		elif next_index < 0:
			next_index = i
	return {"done": done, "total": chain.size(), "next_index": next_index,
		"complete": not chain.is_empty() and next_index < 0,
		"next": chain[next_index] if next_index >= 0 else {}}


## Darf die Mission an Stelle index gestartet werden? Stelle 0 immer; sonst, wenn die davor gewonnen ist – oder sie selbst
## schon (eine später davor eingefügte Mission sperrt nie, was der Spieler schon geschafft hat). Außerhalb der Kette: nein.
static func is_unlocked(profile: Dictionary, campaign: String, index: int, missions: Array = []) -> bool:
	var chain: Array = missions if not missions.is_empty() else campaign_missions(campaign)
	if index < 0 or index >= chain.size():
		return false
	if _net_bool(profile.get(CHEAT_UNLOCKED, false)):
		return true   # Chat + Cheats (2026-11-22): Cheat „unlock all“ (cheat_unlock_all) – jede Stelle der Kette frei, ohne Siege
	if index == 0:
		return true
	return has_won(profile, str((chain[index - 1] as Dictionary).get("key", ""))) \
		or has_won(profile, str((chain[index] as Dictionary).get("key", "")))


## Die Mission nach der mit diesem Schlüssel in ihrer Kampagne; {} = es war die letzte (oder sie gehört nicht dazu)
static func next_mission(campaign: String, key: String, missions: Array = []) -> Dictionary:
	var chain: Array = missions if not missions.is_empty() else campaign_missions(campaign)
	for i in chain.size():
		if str((chain[i] as Dictionary).get("key", "")) == key:
			return chain[i + 1] if i + 1 < chain.size() else {}
	return {}


# ==============================================================================
#  HILFEN
# ==============================================================================

## Datei als Profil lesen: {} wenn sie fehlt, kein JSON-Objekt ist oder kein Profilformat trägt (nie ein Absturz,
## keine Fehlermeldung des JSON-Parsers in der Konsole)
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var data: Dictionary = json.data
	return data if str(data.get("format", "")) == FORMAT else {}


## from -> to, ein vorhandenes to wird ersetzt. Klappt das Umbenennen nicht (Virenscanner hält die Datei kurz fest),
## wird kopiert und die Quelle entfernt.
static func _replace(from: String, to: String) -> bool:
	if FileAccess.file_exists(to):
		DirAccess.remove_absolute(to)
	if DirAccess.rename_absolute(from, to) == OK:
		return true
	if DirAccess.copy_absolute(from, to) != OK:
		return false
	DirAccess.remove_absolute(from)
	return true


static func _cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(cfg_path())   # fehlt die Datei (erster Start), bleibt cfg leer – kein Fehler
	return cfg


static func _agent(profile: Dictionary, slot: int) -> Dictionary:
	var agents: Variant = profile.get("agents")
	if not (agents is Array) or slot < 0 or slot >= (agents as Array).size():
		return {}
	var agent: Variant = (agents as Array)[slot]
	return agent if agent is Dictionary else {}


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


static func _str(value: Variant) -> String:
	return "" if value == null else str(value)


## Ganze Zahl eines Felds (JSON liefert float; von Hand vielleicht Text) – sonst fallback. Begrenzt auf ±2^53 (bis dahin
## ist ein float exakt) – NICHT auf CREDITS_MAX: Unix-Zeiten liegen darüber.
static func _int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return int(clampf(value, -INT_EXACT, INT_EXACT)) if is_finite(value) else fallback
	if value is String and (value as String).strip_edges().is_valid_int():
		return (value as String).strip_edges().to_int()
	return fallback


static func _float(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value) if is_finite(float(value)) else fallback
	if value is String and (value as String).strip_edges().is_valid_float():
		return (value as String).strip_edges().to_float()
	return fallback


# ==============================================================================
#  MEHRSPIELER: WALLET UND BUCHUNG JE SPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 5)
# ==============================================================================
## Der Host rechnet die WELT, gebucht wird beim BESITZER auf dessen Rechner in SEIN Profil (scripts/net/net_wallets.gd). Der Host
## hält je Mitspieler nur eine PROFIL-KOPIE aus dessen WALLET (wallet_profile, Merkmal NET_COPY) zum Prüfen („genug Geld?“,
## „Stufe frei?“, „besessen?“) – save() schreibt sie nie. Jede Buchung trägt eine bid "<match_id>-<seq>"; jedes Profil merkt die
## letzten NET_BOOKED_MAX in "net_booked" (gespeichert), eine bekannte bid bucht nie wieder (apply_booking). Der Host bucht auch
## SEINE eigenen Buchungen über apply_booking. EINZELSPIELER: nichts hier wird gerufen; save/normalize tragen je eine Wache, die
## ohne Mehrspieler-Felder nichts ändert (ein Einzelspieler-Profil wird Byte für Byte wie bisher geschrieben).

## Merkmal einer Profil-Kopie aus einer Wallet (nie speicherbar)
const NET_COPY := "net_copy"
## Ring der zuletzt gebuchten bids (gespeichert), höchstens so viele, jede höchstens NET_BID_MAX Zeichen
const NET_BOOKED := "net_booked"
const NET_BOOKED_MAX := 128
const NET_BID_MAX := 40
## Mehrspieler-Statistik in stats (int ≥ 0). Nur vorhandene Schlüssel werden gesäubert – fehlen sie, kommen sie nicht dazu.
const NET_STATS := ["mp_coop_played", "mp_coop_won", "mp_versus_played", "mp_versus_won", "mp_versus_kills", "mp_versus_losses",
	# ONSLAUGHT (2026-11-24): Zahl der Läufe und eigene Abschüsse (Summe) – wie die mp-Zähler nur gesäubert, wenn vorhanden
	"ons_played", "ons_kills"]
## Wallet: höchstens so viele HQ-Zustände (free_roam zuerst) und gewonnene Missionen – eine Quittung bleibt so weit unter 16 KB
const NET_HQS_MAX := 24
const NET_WON_MAX := 96
const NET_FREE_ROAM_KEY := "free_roam"
## Buchungsarten (b.k, VERTRAG mp4 5.4)
const BOOK_EARN := "earn"
const BOOK_CHARGE := "charge"
const BOOK_SALE := "sale"
const BOOK_BUY := "armoury_buy"
const BOOK_MOD := "mod"
const BOOK_HQ := "hq"
const BOOK_RESULT := "result"
const BOOK_COOP := "coop"
const BOOK_VERSUS := "versus"
## ONSLAUGHT (2026-11-24), VERTRAG S4/S6: ein Wellenlauf {map, players, team_kills, kills, losses, wave, cleared, earn, earn_why, cheats}
const BOOK_ONSLAUGHT := "onslaught"
const ERR_BOOKING := "UNKNOWN BOOKING"
const ERR_DUPLICATE := "ALREADY BOOKED"
## Lohn-Regeln liest result_from_facts aus briefing_data.gd – erst beim Aufruf geladen (nur im Mehrspieler, kein Zyklus)
const BRIEFING_DATA_PATH := "res://scripts/mission/briefing_data.gd"
## Kampagnenkette kurz merken: Am Missionsende rechnet der Host sein Ergebnis UND die Kopie des Mitspielers – list_missions liest
## alle Missionsdateien, das soll nur einmal geschehen
const NET_CHAIN_MS := 15000

## Während apply_booking: save() normalisiert nur und meldet Erfolg (nichts auf die Platte) – gespeichert wird danach einmal
static var _net_dry := false
## {"campaign", "at" (ticks ms), "chain"} – siehe NET_CHAIN_MS
static var _net_chain := {}


## WALLET eines Profils (VERTRAG mp4 5.2): {"id", "credits", "owned" [...], "agents" [4 × {"mods" {…}, "loadout" [...],
## "carry" {…}, "stance" f}], "hqs" {Karte: Zustand}, "won" [Missionsschlüssel mit wins > 0]}. keys: nur die HQ-Zustände dieser
## Karten (dazu immer free_roam); leer = alle (höchstens NET_HQS_MAX, free_roam zuerst). {} ohne Profil. Arbeitet auf einer
## Kopie – das Profil selbst bleibt unberührt.
static func wallet_of(profile: Dictionary, keys: Array = []) -> Dictionary:
	if profile.is_empty():
		return {}
	var p := normalize(profile.duplicate(true))
	var agents: Array = []
	for value: Variant in p["agents"]:
		var agent: Dictionary = value
		agents.append({"mods": (agent["mods"] as Dictionary).duplicate(), "loadout": (agent["loadout"] as Array).duplicate(),
			"carry": _clean_carry(agent.get("carry")), "stance": clampf(_float(agent.get("stance"), 0.0), -1.0, 1.0)})
	var all_hqs: Dictionary = p["hqs"]
	var order: Array = [NET_FREE_ROAM_KEY]
	for key: Variant in (keys if not keys.is_empty() else all_hqs.keys()):
		if not order.has(str(key)):
			order.append(str(key))
	var hqs := {}
	for key: String in order:
		if hqs.size() >= NET_HQS_MAX:
			break
		if all_hqs.get(key) is Dictionary:
			hqs[key] = (all_hqs[key] as Dictionary).duplicate(true)
	var won: Array = []
	var missions: Dictionary = p["missions"]
	for key: Variant in missions.keys():
		if won.size() >= NET_WON_MAX:
			break
		if int((missions[key] as Dictionary).get("wins", 0)) > 0:
			won.append(str(key))
	won.sort()
	return {"id": str(p["id"]), "credits": int(p["credits"]), "owned": (p["owned"] as Array).duplicate(), "agents": agents,
		"hqs": hqs, "won": won}


## PROFIL-KOPIE aus einer Wallet (Host, net_wallets.profile_of): normalisiert, gewonnene Missionen als wins 1, Merkmal NET_COPY –
## save() lehnt sie ab. Nur zum Prüfen und für die optimistische Rechnung (apply_booking persist=false).
static func wallet_profile(w: Dictionary) -> Dictionary:
	var missions := {}
	var won: Variant = w.get("won")
	if won is Array:
		for key: Variant in won:
			var mission := _str(key).strip_edges()
			if mission != "":
				missions[mission] = {"wins": 1, "attempts": 1, "best_time": -1.0, "first_win": 0, "paid": 0}
	var agents: Array = []
	var raw_agents: Variant = w.get("agents")
	if raw_agents is Array:
		for value: Variant in raw_agents:
			agents.append((value as Dictionary).duplicate(true) if value is Dictionary else {})
	var owned: Array = (w.get("owned") as Array).duplicate() if w.get("owned") is Array else []
	var hqs: Dictionary = (w.get("hqs") as Dictionary).duplicate(true) if w.get("hqs") is Dictionary else {}
	var profile := {"id": _str(w.get("id", "")).strip_edges(), "credits": _int(w.get("credits"), 0), "owned": owned,
		"agents": agents, "missions": missions, "hqs": hqs, "stats": {}}
	normalize(profile)
	profile[NET_COPY] = true
	return profile


## EINE BUCHUNG (VERTRAG mp4 5.4, b.k): earn {amount} · charge {amount} · sale {weapon, credit} · mod {slot, part} ·
## hq {key, record, cost; cost 0 = save_hq} · result {facts} · coop {key, won} · versus {won, draw, kills, losses, time}; jede mit bid.
## E4a (2026-11-23), Vertrag e4 2 (5)/3.3/4: versus trägt dazu earn (Auszahlung, im SELBEN Schritt wie earn gebucht → EINE Speicherung),
## earn_why (Text der Auszahlung), place/sides (Platz, Seitenzahl), handicap (bool: Partie mit HANDICAP) und vs_plus (bool: Gegner
## IMPOSSIBLE+).
## Gerechnet wird mit GENAU den Funktionen des Einzelspielers (earn, charge, sell_weapon, buy_mod, buy_hq, result_from_facts) –
## deren eigenes save() rechnet dabei nur (_net_dry). persist: bid in net_booked prüfen (bekannt → {"ok": true, "dup": true},
## nichts gebucht), nach Erfolg eintragen und EINMAL speichern; scheitert das Speichern, steht das Profil wieder wie vorher
## (SAVE FAILED). persist false = nur rechnen (Host-Kopie, nichts gespeichert, keine bid). Eine abgelehnte Buchung (NOT ENOUGH
## CREDITS …) ändert nichts und trägt keine bid ein. Rückgabe {"ok", "why", "dup", "result" (nur k=result), "taken" (nur charge)}.
## Profiles.suppressed gilt während der Buchung nicht – sie kommt vom Host einer Netzpartie (Editor-Testläufe gibt es dort nicht).
static func apply_booking(profile: Dictionary, b: Dictionary, persist := true) -> Dictionary:
	var out := {"ok": false, "why": "", "dup": false, "result": {}}
	if profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		out["why"] = ERR_NO_USER
		return out
	var bid := _str(b.get("bid", "")).strip_edges().left(NET_BID_MAX)
	if persist and bid != "" and _net_booked_of(profile).has(bid):
		out["ok"] = true
		out["dup"] = true
		out["why"] = ERR_DUPLICATE
		return out
	var before: Dictionary = profile.duplicate(true) if persist else {}
	var was_dry := _net_dry
	var was_suppressed := suppressed
	_net_dry = true
	suppressed = false
	_net_apply(profile, b, out)
	_net_dry = was_dry
	suppressed = was_suppressed
	if not persist:
		return out
	if not bool(out["ok"]):
		_net_restore(profile, before)
		return out
	if bid != "":
		var ring := _net_booked_of(profile)
		ring.append(bid)
		while ring.size() > NET_BOOKED_MAX:
			ring.pop_front()
		profile[NET_BOOKED] = ring
	if not save(profile):
		_net_restore(profile, before)
		var failure := {"save_failed": true} if b.get("k") == BOOK_RESULT else {}
		return {"ok": false, "why": ERR_SAVE, "dup": false, "result": failure}
	return out


## ERGEBNIS EINER KOOP-MISSION aus den Fakten des Hosts (VERTRAG mp4 5.4 facts), gebucht ins EIGENE Profil – GENAU die Regeln von
## mission_runner._record_result: first_win = noch nicht gewonnen; base = credits bzw. replay_credits (BriefingData.reward der
## Missionsdatei facts.path); payout = max(base − Strafe, 0) nur bei Sieg; kept = Waffen überlebender begrenzter Nicht-Katalog-Agenten,
## die das Profil nicht besitzt; reward_weapons beim ersten Sieg; carry_kits nur bei Sieg in einer Kampagne; dann record_result und
## bei Sieg commit_mods(purchases); credits und next_path/next_title/campaign_complete für den Endschirm. Zusatz "counted_unlocked":
## false, wenn die Mission bei diesem Profil (noch) nicht freigeschaltet war – der Koop-Sieg zählt trotzdem (A5) und schaltet damit
## die Folgemission frei. Die Kassenbuch-Einträge (purchases) gehören laut Host diesem Spieler: ihr "profile" wird die eigene
## Kennung. {} = nichts gebucht (kein Profil, kein Schlüssel, freies Spiel).
static func result_from_facts(profile: Dictionary, facts: Dictionary) -> Dictionary:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return {}
	var mission_path := _str(facts.get("path", "")).strip_edges()
	var key := _str(facts.get("key", "")).strip_edges()
	if key == "":
		key = mission_key(mission_path)
	if key == "":
		push_warning("Profil: Mehrspieler-Ergebnis ohne Missionsschlüssel – nicht verbucht")
		return {}
	var data: Dictionary = MissionData.load_file(mission_path) if mission_path != "" else {}
	if not data.is_empty() and MissionData.is_free_roam(data):
		return {}   # freies Spiel: kein Ergebnis (wie mission_runner._profile_on)
	var briefing := ResourceLoader.load(BRIEFING_DATA_PATH) as Script
	var reward_v: Variant = briefing.call("reward", data) if briefing != null else {}
	var reward: Dictionary = reward_v if reward_v is Dictionary else {}
	var p_won := _net_bool(facts.get("won", false))
	var first_win := not has_won(profile, key)
	var base := int(reward.get("credits", 0)) if first_win else int(reward.get("replay_credits", 0))
	var counts := {}
	var raw_counts: Variant = facts.get("penalties")
	for kind: String in MissionData.PENALTY_KINDS:
		counts[kind] = maxi(_int((raw_counts as Dictionary).get(kind), 0), 0) if raw_counts is Dictionary else 0
	var penalty := maxi(_int(facts.get("penalty"), 0), 0)
	var slots := _net_fact_slots(facts.get("agents"))
	var kept: Array = []
	for value: Variant in slots:
		if not (value is Dictionary):
			continue
		var agent: Dictionary = value
		if not _net_bool(agent.get("alive")) or not _net_bool(agent.get("limited")) or _net_bool(agent.get("catalog_kit")):
			continue
		var list: Variant = agent.get("loadout")
		for entry: Variant in (list if list is Array else []):
			var weapon_id := _str(entry)
			if Weapons.has(weapon_id) and not kept.has(weapon_id) and not owns(profile, weapon_id):
				kept.append(weapon_id)
	var gifts: Array = []
	if p_won and first_win:
		for value: Variant in reward.get("weapon_ids", []):
			var weapon_id := str(value)
			if not gifts.has(weapon_id) and not owns(profile, weapon_id):
				gifts.append(weapon_id)
	var campaign := _str(facts["campaign"]) if facts.has("campaign") \
		else _str(data.get("campaign", MissionData.CAMPAIGN_NONE))
	var carry_kits: Array = []
	var carried: Array = []
	var carry_lost: Array = []
	var chain: Array = []
	var counted_unlocked := true
	if p_won and campaign != MissionData.CAMPAIGN_NONE:
		chain = _net_campaign_chain(campaign)
		for i in chain.size():
			if str((chain[i] as Dictionary).get("key", "")) == key:
				counted_unlocked = is_unlocked(profile, campaign, i, chain)
				break
		for i in SLOTS:
			if not (slots[i] is Dictionary):
				carry_kits.append(null)   # kein Agent auf diesem Platz: unverändert
				continue
			var agent: Dictionary = slots[i]
			var kit: Dictionary = {}
			if _net_bool(agent.get("alive")) and _net_bool(agent.get("limited")) and not _net_bool(agent.get("catalog_kit")):
				kit = _clean_carry(agent.get("kit"))
			carry_kits.append(kit)
			if not kit.is_empty():
				carried.append({"slot": i, "weapons": (kit["weapons"] as Array).duplicate(),
					"belt": (kit["belt"] as Dictionary).duplicate(), "from": str(kit.get("from", ""))})
			elif not carry(profile, i).is_empty():
				carry_lost.append(i)
	var rates := {}
	var raw_rates: Variant = facts.get("rates")
	var pen_rates: Variant = raw_rates if raw_rates is Dictionary else reward.get("penalties", {})
	for kind: String in MissionData.PENALTY_KINDS:
		rates[kind] = maxi(_int((pen_rates as Dictionary).get(kind), 0), 0) if pen_rates is Dictionary else 0
	var result := {
		"won": p_won, "time": maxf(_float(facts.get("time"), 0.0), 0.0), "key": key, "first_win": first_win, "base": base,
		"penalty": penalty, "penalties": counts, "payout": maxi(base - penalty, 0) if p_won else 0, "kept": kept,
		"reward_weapons": gifts, "mods_lost": false, "rates": rates,
		"replay_percent": int(reward.get("replay_percent", MissionData.REWARD_REPLAY_PERCENT)),
		"campaign": campaign, "next_path": "", "next_title": "", "campaign_complete": false,
		"carry_kits": carry_kits, "carried": carried, "carry_lost": carry_lost,
		"implants_saved": [], "implants_dropped": [], "counted_unlocked": counted_unlocked,
	}
	record_result(profile, result)
	var own_id := _str(profile.get("id", ""))
	var purchases: Array = []
	var raw_purchases: Variant = facts.get("purchases")
	for value: Variant in (raw_purchases if raw_purchases is Array else []):
		if value is Dictionary:
			var entry: Dictionary = (value as Dictionary).duplicate(true)
			entry["profile"] = own_id
			purchases.append(entry)
	if p_won and not purchases.is_empty():
		var booked: Dictionary = commit_mods(profile, purchases)
		result["implants_saved"] = booked.get("saved", [])
		result["implants_dropped"] = booked.get("failed", [])
		for failed: Variant in result["implants_dropped"]:
			push_warning("Mission %s: Implantat nicht gebucht – %s" % [key, str(failed)])
	elif not purchases.is_empty():
		var dropped: Array = []
		for entry: Dictionary in purchases:
			dropped.append({"slot": _int(entry.get("slot"), -1), "part": _str(entry.get("part", "")),
				"level": _int(entry.get("level"), 0), "cost": _int(entry.get("cost"), 0)})
		result["implants_dropped"] = dropped
	result["credits"] = int(profile.get("credits", 0))
	if p_won and campaign != MissionData.CAMPAIGN_NONE:
		var inside := false
		for entry: Variant in chain:
			if entry is Dictionary and str((entry as Dictionary).get("key", "")) == key:
				inside = true
				break
		if inside:
			var next: Dictionary = next_mission(campaign, key, chain)
			if next.is_empty():
				result["campaign_complete"] = campaign_progress(profile, campaign, chain)["complete"]
			else:
				result["next_path"] = str(next.get("path", ""))
				result["next_title"] = str(next.get("title", ""))
	return result


## Rechnet EINE Buchung in out ein (apply_booking; save() rechnet währenddessen nur)
static func _net_apply(profile: Dictionary, b: Dictionary, out: Dictionary) -> void:
	var why := ""
	match _str(b.get("k", "")):
		BOOK_EARN:
			why = earn(profile, maxi(_int(b.get("amount"), 0), 0))
		BOOK_CHARGE:
			out["taken"] = charge(profile, maxi(_int(b.get("amount"), 0), 0))
		BOOK_SALE:
			why = sell_weapon(profile, _str(b.get("weapon", "")).strip_edges(), _int(b.get("credit"), 0))
		BOOK_BUY:
			why = buy_weapon(profile, _str(b.get("weapon", "")))
		BOOK_MOD:
			why = buy_mod(profile, _int(b.get("slot"), -1), _str(b.get("part", "")))
		BOOK_HQ:
			var record: Variant = b.get("record")
			var key := _str(b.get("key", "")).strip_edges()
			if key == "" or not (record is Dictionary):
				why = ERR_UNKNOWN
			else:
				why = buy_hq(profile, key, record, maxi(_int(b.get("cost"), 0), 0))
		BOOK_RESULT:
			var facts: Variant = b.get("facts")
			var res: Dictionary = result_from_facts(profile, facts) if facts is Dictionary else {}
			out["result"] = res
			if res.is_empty():
				why = ERR_UNKNOWN
			else:
				# Koop-Statistik zählt auch die Missionen (die Partie im FREE ROAM bucht "coop"); Zähler entstehen mit 0
				_net_count(profile, "mp_coop_played", 1)
				_net_count(profile, "mp_coop_won", 1 if bool(res.get("won", false)) else 0)
		BOOK_COOP:
			_net_count(profile, "mp_coop_played", 1)
			_net_count(profile, "mp_coop_won", 1 if _net_bool(b.get("won", false)) else 0)
		BOOK_VERSUS:
			var victory := _net_bool(b.get("won", false)) and not _net_bool(b.get("draw", false))
			# VS PC 1.0 (E3) (2026-11-23): Partie, in der ALLE Gegner Computer waren (b.vs_cpu = deren höchste Stufe) → VS-PC-Akte
			# statt mp_versus_* (Vertrag e3 10.8, Abweichung 17 (8): Statistik, keine Regel)
			var vs_level := _vspc_level(b.get("vs_cpu", ""))
			# E4a (2026-11-23), Vertrag e4 4: Gegner „IMPOSSIBLE+“ (Stufe "impossible" + vs_plus) zählt unter dem eigenen Schlüssel
			# impossible_plus (_vspc_level verwirft das „+“). HANDICAP oder IMPOSSIBLE+ = UNRANKED → keine Elo-Änderung; FFA (sides ≥ 3)
			# bekommt seine Elo erst mit E4b (8.9) – bis dahin nur die Zähler. place/sides werden gelesen, nicht gespeichert.
			var vs_plus := _net_bool(b.get("vs_plus", false))
			if vs_plus and vs_level == VSPC_LEVELS[VSPC_LEVELS.size() - 1]:
				vs_level = VSPC_PLUS_KEY
			var sides := maxi(_int(b.get("sides"), 2), 2)
			var place := maxi(_int(b.get("place"), 0), 0)
			if sides >= 3 and place >= 1 and not _net_bool(b.get("draw", false)):
				victory = place == 1
			# MP-PRÜFUNG (2026-11-30): gewertet nur, wenn alle Seiten gleich viele Grundagenten hatten (b.even aus MatchVersus.settle –
			# sonst zählte z. B. ein 12-gegen-4 mit Mitspielerplätzen voll in die Elo); fehlt das Feld: nicht gewertet
			var rated := not vs_plus and not _net_bool(b.get("handicap", false)) and sides <= 2 and _net_bool(b.get("even", false))
			if vs_level != "":
				_vspc_book(profile, b, vs_level, victory, rated)
			else:
				_net_count(profile, "mp_versus_played", 1)
				_net_count(profile, "mp_versus_won", 1 if victory else 0)
				_net_count(profile, "mp_versus_kills", maxi(_int(b.get("kills"), 0), 0))
				_net_count(profile, "mp_versus_losses", maxi(_int(b.get("losses"), 0), 0))
			# E4a (2026-11-23), 2 (5): die Auszahlung im selben Schritt – Guthaben + credits_earned wie die Buchung „earn“; apply_booking
			# speichert danach EINMAL (vorher zwei Buchungen = zwei Speicherungen). earn_why ist nur der Text der Zeile.
			var pay := maxi(_int(b.get("earn"), 0), 0)
			if pay > 0:
				why = earn(profile, pay)
		BOOK_ONSLAUGHT:
			# ONSLAUGHT (2026-11-24), VERTRAG 5/S6: Bestwert und Zähler (ohne cheats), dann die Auszahlung im SELBEN Schritt wie
			# die Versus-Buchung (apply_booking speichert danach EINMAL). earn_why ist nur der Text der Zeile.
			out["result"] = _ons_book(profile, b)
			var ons_pay := maxi(_int(b.get("earn"), 0), 0)
			if ons_pay > 0 and not _net_bool(b.get("cheats", false)):
				why = earn(profile, ons_pay)
		_:
			why = ERR_BOOKING
	out["why"] = why
	out["ok"] = why == ""


## Mehrspieler-Zähler in stats erhöhen (legt ihn an) und last_played setzen – gespeichert wird von apply_booking
static func _net_count(profile: Dictionary, key: String, n: int) -> void:
	normalize(profile)
	var stats: Dictionary = profile["stats"]
	stats[key] = maxi(_int(stats.get(key), 0), 0) + maxi(n, 0)
	profile["last_played"] = _now()


## Das Profil wieder auf den Stand vor der Buchung (dasselbe Dictionary – active() und der Zwischenspeicher sehen es so)
static func _net_restore(profile: Dictionary, before: Dictionary) -> void:
	if before.is_empty():
		return
	profile.clear()
	profile.merge(before)


static func _net_booked_of(profile: Dictionary) -> Array:
	var ring: Variant = profile.get(NET_BOOKED)
	return ring if ring is Array else []


## Wache in save() (siehe dort): während einer Buchung nur rechnen, eine Wallet-Kopie nie schreiben
static func _net_save_refused(profile: Dictionary) -> bool:
	if _net_dry:
		normalize(profile)
		return true
	push_warning("Profil %s: Wallet-Kopie (net_copy) – wird nie gespeichert" % _str(profile.get("id", "")))
	return false


## Wache in normalize() (siehe dort): net_booked = bis zu NET_BOOKED_MAX Texte ohne Doppelte (die jüngsten bleiben), vorhandene
## stats.mp_* als int ≥ 0. Fehlt beides, ändert sich nichts.
static func _net_normalize(profile: Dictionary) -> void:
	if profile.has(NET_BOOKED):
		var ring: Array = []
		var raw: Variant = profile[NET_BOOKED]
		for entry: Variant in (raw if raw is Array else []):
			var bid := _str(entry).strip_edges()
			if bid != "" and bid.length() <= NET_BID_MAX and not ring.has(bid):
				ring.append(bid)
		while ring.size() > NET_BOOKED_MAX:
			ring.pop_front()
		profile[NET_BOOKED] = ring
	var stats: Variant = profile.get("stats")
	if stats is Dictionary:
		for key: String in NET_STATS:
			if (stats as Dictionary).has(key):
				(stats as Dictionary)[key] = maxi(_int((stats as Dictionary)[key], 0), 0)
		# VS PC 1.0 (E3) (2026-11-23): vorhandene VS-PC-Zähler (vspc_played_<stufe> …, vspc_elo) als int ≥ 0 – fehlen sie, bleibt alles
		for key in (stats as Dictionary).keys():
			if str(key).begins_with(VSPC_PREFIX):
				(stats as Dictionary)[key] = maxi(_int((stats as Dictionary)[key], 0), 0)


## facts.agents → genau SLOTS Einträge je Platz (Dictionary oder null = kein Agent), Platz aus "slot" (sonst die Stelle)
static func _net_fact_slots(raw: Variant) -> Array:
	var out: Array = []
	out.resize(SLOTS)
	if not (raw is Array):
		return out
	var list: Array = raw
	for i in list.size():
		if not (list[i] is Dictionary):
			continue
		var slot := _int((list[i] as Dictionary).get("slot"), i)
		if slot >= 0 and slot < SLOTS and out[slot] == null:
			out[slot] = list[i]
	return out


## Kampagnenkette (campaign_missions), NET_CHAIN_MS lang gemerkt
static func _net_campaign_chain(campaign: String) -> Array:
	var now := Time.get_ticks_msec()
	if str(_net_chain.get("campaign", "")) == campaign and now - int(_net_chain.get("at", 0)) < NET_CHAIN_MS \
			and _net_chain.get("chain") is Array:
		return _net_chain["chain"]
	var chain: Array = campaign_missions(campaign)
	_net_chain = {"campaign": campaign, "at": now, "chain": chain}
	return chain


## Wahrheitswert aus dem Netz/JSON (bool, Zahl ≠ 0) – alles andere false
static func _net_bool(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return float(value) != 0.0
	return false


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23): VS-PC-AKTE (Vertrag scratchpad e3/VERTRAG.md 10.8, 10.9)
# ==============================================================================
## Eine Versus-Buchung mit "vs_cpu" = Stufe (MatchVersus.settle: höchste Stufe der Gegner, nur wenn ALLE Gegnerplätze Computer
## sind) zählt in stats vspc_played_<stufe>, vspc_won_/vspc_lost_/vspc_draw_<stufe> und führt vspc_elo (Start VSPC_ELO_START,
## Gegner "cpu_elo" = MpTuning.LEVEL_ELO der Stufe, Faktor K aus der Buchung "elo_k" – sonst VSPC_ELO_K wie MpTuning.BOT_ELO_K).
## mp_versus_* zählt sie NICHT (Abweichung 17 (8)). Einzelspieler: nichts hier läuft (nur Versus-Buchungen). Keine Zufallszahl.
const VSPC_PREFIX := "vspc_"
const VSPC_ELO_KEY := "vspc_elo"
const VSPC_ELO_START := 1000
const VSPC_ELO_K := 16.0
const VSPC_ELO_MAX := 9999
## Reihenfolge der Stufen für „höchste Stufe mit Sieg“ (Spiegel von MpTuning.LEVELS – profiles lädt mp_tuning nie)
const VSPC_LEVELS := ["easy", "medium", "hard", "impossible"]
## E4a (2026-11-23), Vertrag e4 4: Zähler-Schlüssel für Partien gegen „IMPOSSIBLE+“ (vspc_played_impossible_plus …); in vspc_record
## über IMPOSSIBLE gereiht, als „best“ das Anzeigewort-Kürzel VSPC_PLUS_BEST (= MpTuning.LEVEL_PLUS; profiles lädt mp_tuning nie)
const VSPC_PLUS_KEY := "impossible_plus"
const VSPC_PLUS_BEST := "impossible+"
const VSPC_K_KEYS := ["elo_k", "bot_elo_k", "k_elo"]


## Stufe aus der Buchung: Kleinbuchstaben/Ziffern/_ (≤ 16 Zeichen), sonst "" (= gewöhnliche Versus-Partie)
static func _vspc_level(value: Variant) -> String:
	if not (value is String or value is StringName):
		return ""
	var level := str(value).strip_edges().to_lower()
	if level == "" or level.length() > 16:
		return ""
	for i in level.length():
		var c := level.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95):
			return ""
	return level


## Zähler der Stufe und Elo-Zahl (E = 1 / (1 + 10^((Gegner − eigene) / 400)), S = 1 / 0,5 / 0)
## E4a (2026-11-23): rated false (HANDICAP, IMPOSSIBLE+, FFA bis E4b; MP-PRÜFUNG (2026-11-30): ungleiche Seiten) → nur die Zähler,
## vspc_elo bleibt
static func _vspc_book(profile: Dictionary, b: Dictionary, level: String, victory: bool, rated := true) -> void:
	var draw := _net_bool(b.get("draw", false))
	_net_count(profile, VSPC_PREFIX + "played_" + level, 1)
	if draw:
		_net_count(profile, VSPC_PREFIX + "draw_" + level, 1)
	elif victory:
		_net_count(profile, VSPC_PREFIX + "won_" + level, 1)
	else:
		_net_count(profile, VSPC_PREFIX + "lost_" + level, 1)
	if not rated:
		return
	var stats: Dictionary = profile["stats"]
	var mine := clampi(_int(stats.get(VSPC_ELO_KEY), VSPC_ELO_START), 0, VSPC_ELO_MAX)
	var other := clampi(_int(b.get("cpu_elo"), VSPC_ELO_START), 0, VSPC_ELO_MAX)
	var k := VSPC_ELO_K
	for key: String in VSPC_K_KEYS:
		if b.has(key):
			k = clampf(_float(b.get(key), VSPC_ELO_K), 0.0, 64.0)
			break
	var expect := 1.0 / (1.0 + pow(10.0, float(other - mine) / 400.0))
	var score := 0.5 if draw else (1.0 if victory else 0.0)
	stats[VSPC_ELO_KEY] = clampi(roundi(float(mine) + k * (score - expect)), 0, VSPC_ELO_MAX)


## VS-PC-AKTE eines Profils (Hauptmenü RECORD): {"won": Siege aller Stufen, "best": höchste Stufe mit Sieg (VSPC_LEVELS) oder "",
## "elo": vspc_elo (ohne Partie VSPC_ELO_START), "played": Partien aller Stufen}. Liest nur, ändert nichts.
static func vspc_record(profile: Dictionary) -> Dictionary:
	var stats: Dictionary = profile.get("stats") if profile.get("stats") is Dictionary else {}
	var won := 0
	var played := 0
	var best := ""
	var best_rank := -1
	for key in stats.keys():
		var name := str(key)
		if not name.begins_with(VSPC_PREFIX):
			continue
		var n := maxi(_int(stats[key], 0), 0)
		if name.begins_with(VSPC_PREFIX + "played_"):
			played += n
		elif name.begins_with(VSPC_PREFIX + "won_"):
			won += n
			var lvl := name.substr((VSPC_PREFIX + "won_").length())
			var rank := VSPC_LEVELS.find(lvl)
			if lvl == VSPC_PLUS_KEY:
				rank = VSPC_LEVELS.size()   # E4a (2026-11-23): IMPOSSIBLE+ über IMPOSSIBLE
			if n > 0 and rank > best_rank:
				best_rank = rank
				best = VSPC_PLUS_BEST if lvl == VSPC_PLUS_KEY else str(VSPC_LEVELS[rank])
	return {"won": won, "best": best, "elo": clampi(_int(stats.get(VSPC_ELO_KEY), VSPC_ELO_START), 0, VSPC_ELO_MAX),
		"played": played}


# ==============================================================================
#  ONSLAUGHT (2026-11-24): BESTWERT JE KARTE UND SPIELERZAHL (Vertrag scratchpad onslaught/VERTRAG.md 5, S4, S6)
# ==============================================================================
## stats.ons_best {"<karte>": {"<spielerzahl>": {"kills" (Team-Abschüsse), "wave" (erreichte Welle), "own" (eigene), "t" (Unix)}}},
## stats.ons_played (Läufe), stats.ons_kills (eigene Abschüsse, Summe). Gespeicherte Schlüssel sind NUR Text (JSON macht int-Schlüssel
## zu Text), Zahlen werden beim Lesen über _int gelesen. Besser = mehr Team-Abschüsse, bei Gleichstand höhere Welle. Ein Lauf mit
## Cheats zählt nirgends (kein Bestwert, kein Zähler, keine Auszahlung). Einzelspieler-Profile ohne Lauf bleiben unberührt.
const ONS_BEST := "ons_best"
const ONS_PLAYED := "ons_played"
const ONS_KILLS := "ons_kills"
const ONS_PLAYERS_MAX := 4


## Buchung "onslaught" (aus _net_apply): Bestwert/Zähler, Rückgabe {"new_best": bool, "best": {kills, wave, own, t} | {}} – best
## ist der danach geltende Bestwert dieser Karte und Spielerzahl. Gespeichert wird von apply_booking (EINMAL).
static func _ons_book(profile: Dictionary, b: Dictionary) -> Dictionary:
	normalize(profile)
	var stats: Dictionary = profile["stats"]
	var map_key := _str(b.get("map", "")).strip_edges()
	var p_key := str(clampi(_int(b.get("players"), 1), 1, ONS_PLAYERS_MAX))
	var all_best: Dictionary = stats.get(ONS_BEST) if stats.get(ONS_BEST) is Dictionary else {}
	var per_map: Dictionary = all_best.get(map_key) if all_best.get(map_key) is Dictionary else {}
	var old := _ons_clean(per_map.get(p_key))
	if _net_bool(b.get("cheats", false)) or map_key == "":
		return {"new_best": false, "best": old}
	var own := maxi(_int(b.get("kills"), 0), 0)
	_net_count(profile, ONS_PLAYED, 1)
	_net_count(profile, ONS_KILLS, own)
	var run := {"kills": maxi(_int(b.get("team_kills"), 0), 0), "wave": maxi(_int(b.get("wave"), 0), 0), "own": own, "t": _now()}
	if not old.is_empty() and not _ons_better(run, old):
		return {"new_best": false, "best": old}
	per_map[p_key] = run
	all_best[map_key] = per_map
	stats[ONS_BEST] = all_best
	return {"new_best": true, "best": run.duplicate()}


## BESTWERT eines Profils (Hauptmenü, Lobby, MatchOnslaught bei GO): {"kills", "wave", "own", "t", "runs" (stats.ons_played),
## "total_kills" (stats.ons_kills)}. map_key "" = bester Lauf über alle Karten, players 0 = über alle Spielerzahlen; {} ohne passenden
## Lauf. Liest nur, ändert nichts.
static func ons_record(profile: Dictionary, map_key := "", players := 0) -> Dictionary:
	var stats: Dictionary = profile.get("stats") if profile.get("stats") is Dictionary else {}
	var all_best: Dictionary = stats.get(ONS_BEST) if stats.get(ONS_BEST) is Dictionary else {}
	var want_map := map_key.strip_edges()
	var best := {}
	for mk in all_best.keys():
		if want_map != "" and str(mk) != want_map:
			continue
		var per_map: Variant = all_best[mk]
		if not (per_map is Dictionary):
			continue
		for pk in (per_map as Dictionary).keys():
			if players > 0 and _int(pk, 0) != players:
				continue
			var run := _ons_clean((per_map as Dictionary)[pk])
			if run.is_empty():
				continue
			if best.is_empty() or _ons_better(run, best):
				best = run
	if best.is_empty():
		return {}
	best["runs"] = maxi(_int(stats.get(ONS_PLAYED), 0), 0)
	best["total_kills"] = maxi(_int(stats.get(ONS_KILLS), 0), 0)
	return best


## Gespeicherter Lauf → {"kills", "wave", "own", "t"} als int ≥ 0; kein Wörterbuch → {}
static func _ons_clean(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var d: Dictionary = value
	return {"kills": maxi(_int(d.get("kills"), 0), 0), "wave": maxi(_int(d.get("wave"), 0), 0),
		"own": maxi(_int(d.get("own"), 0), 0), "t": maxi(_int(d.get("t"), 0), 0)}


## a besser als b: mehr Team-Abschüsse, bei Gleichstand höhere Welle (Gleichstand in beidem = nicht besser)
static func _ons_better(a: Dictionary, b: Dictionary) -> bool:
	var ka := _int(a.get("kills"), 0)
	var kb := _int(b.get("kills"), 0)
	if ka != kb:
		return ka > kb
	return _int(a.get("wave"), 0) > _int(b.get("wave"), 0)


# ==============================================================================
#  CHAT + CHEATS (2026-11-22): Profil-Cheats der Konsole (scripts/ui/cheat_console.gd)
# ==============================================================================
## Nutzerwunsch 2026-11-18: „im single player kann ich das chat eingabe benutzen um cheats einzugeben“. Entscheidung 2026-11-22:
## credits / unlock all / mods max schreiben DAUERHAFT ins aktive Profil. Nur im Einzelspieler (die Konsole sperrt sich im
## Mehrspieler selbst); die Regeln wie bei earn: kein Profil oder Editor-Testlauf (suppressed) -> ERR_NO_USER, scheitert das
## Speichern -> ERR_SAVE und das Profil steht wieder wie vorher.

## Merkmal „alle Missionen frei“ im Profil (bool). Fehlt es, ist alles wie bisher; is_unlocked liest es über _net_bool (ein von
## Hand eingetragener Text oder eine Zahl stürzt nie ab). normalize lässt den Schlüssel stehen, wie er ist (Rundlauf
## normalize -> save -> load geprüft beim Bau: bleibt true).
const CHEAT_UNLOCKED := "cheat_unlocked"


## Cheat „unlock all“: jede Mission beider Kampagnen spielbar (is_unlocked -> true für jede Stelle der Kette). Es werden KEINE
## Siege eingetragen – Erstsieg-Lohn, Belohnungswaffen und der Kampagnenfortschritt (campaign_progress) bleiben, wie sie sind.
## "" = gesetzt und gespeichert, sonst der Grund (ERR_NO_USER, ERR_SAVE).
static func cheat_unlock_all(profile: Dictionary) -> String:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return ERR_NO_USER
	normalize(profile)
	var had := profile.has(CHEAT_UNLOCKED)
	var before: Variant = profile.get(CHEAT_UNLOCKED)
	profile[CHEAT_UNLOCKED] = true
	if not save(profile):
		if had:
			profile[CHEAT_UNLOCKED] = before
		else:
			profile.erase(CHEAT_UNLOCKED)
		return ERR_SAVE
	return ""


## Cheat „mods max“: alle vier Agenten (Platz 0..SLOTS-1), jedes Körperteil (Shop.PARTS) auf Shop.MOD_MAX – ohne Kosten, ohne
## Operation. Die Agenten einer laufenden Welt stellt die Konsole selbst um (agent.install_mod); neu gebaute bekommen die Stufen
## wie immer über squad.spawn (agent_mods). "" = gespeichert, sonst der Grund; scheitert das Speichern, gelten die alten Stufen
## wieder (save hat den Agenten dabei neue mods-Wörterbücher gegeben – zurückgesetzt wird darum über _agent, wie in buy_mod).
static func cheat_max_mods(profile: Dictionary) -> String:
	if suppressed or profile.is_empty() or not is_valid_id(_str(profile.get("id", ""))):
		return ERR_NO_USER
	normalize(profile)
	var before: Array = []
	for i in SLOTS:
		var agent := _agent(profile, i)
		var mods: Variant = agent.get("mods")
		before.append((mods as Dictionary).duplicate() if mods is Dictionary else _zero_mods())
		var maxed := {}
		for part: String in Shop.PARTS:
			maxed[part] = Shop.MOD_MAX
		agent["mods"] = maxed
	if not save(profile):
		for i in SLOTS:
			var agent := _agent(profile, i)
			if not agent.is_empty():
				agent["mods"] = before[i]
		return ERR_SAVE
	return ""
