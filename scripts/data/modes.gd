extends RefCounted
## modes.gd – SPIELMODI: ZUGANG UND ABLAUF (EIN REGELWERK (E-R) (2026-11-23), VERTRAG 2.5 und 4.2).
## EIN REGELWERK (E-R) (2026-11-23): Die Regeln (scripts/data/game_rules.gd) gelten in jedem Modus gleich. Was sich zwischen den
## Modi unterscheidet, steht NUR hier: Zugang (gesperrte Geräte, Verben, Kit, Tragegrenzen, Lager der Zentralen) und Ablauf
## (HQ, Aufträge, Labor, Pfandhaus, Etagenfunde, Polizei, Strafgeld, Niederlage/Ziele, Missionsende, Kartenregeln, Seiten-Nebel).
## Der Modus kommt aus Mission und START (of), main.game_mode trägt ihn; nie aus Mensch/Computer oder Netz/lokal.
## Herkunft der ELIMINATION-Werte: scripts/data/versus_rules.gd (Versus 0.9 (E1) (2026-11-22): BLOCKED, STANDARD_KIT,
## MEDIKIT_MAX, LAUNCHER_AMMO, CACHE_SKIP, CACHE_MAX) – wörtlich übernommen, nur jetzt je Modus.
## Laden: per preload erlaubt und gewollt (VERTRAG 1). Nur statisch: Konstanten und statische Funktionen, kein Zustand.

const Weapons = preload("res://scripts/data/weapons.gd")
const Command = preload("res://scripts/net/command.gd")          # Verben für deny_verbs (main/combat laden es im Einzelspieler ohnehin)
const MissionData = preload("res://scripts/mission/mission_data.gd")
const CAMPAIGN := "campaign"
const FREE_ROAM := "free_roam"
const ELIMINATION := "elimination"
## ONSLAUGHT (2026-11-24): Wellenmodus (endlose Wellen, solo und Koop 1–4) – Vertrag scratchpad onslaught/VERTRAG.md 9
const ONSLAUGHT := "onslaught"
const POLICE_RANDOM := "RANDOM"
const POLICE_ON_CAUSE := "ON_CAUSE"
## PAKET BTS (2026-11-24), S1: Modusvorgabe ELIMINATION – ein Spieler-Agent wird nur nach EIGENER Tat vor Zeugen (eigener Schuss/eigene
## Explosion gehört, eigener Treffer/Toter gesehen, letzte 60 s) kontrolliert und steigt nur dann über VERDÄCHTIG (notoriety.scan_ok,
## _set_level). Nur Vorgabe des Modus, keine Lobby-/Menüwahl (police_checks() lässt als Wahl weiter nur RANDOM/ON_CAUSE zu).
const POLICE_ON_SHOT := "ON_SHOT"
## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: Werte der Spalte "notoriety" – "off" = keine Fahndung (Stufen, Meldungen, Kontrollen)
const NOTORIETY_ON := "on"
const NOTORIETY_OFF := "off"
const TXT_CREDITS := "THIS MODE USES MATCH CREDITS"
const TXT_DENIED := "%s – NOT IN THIS MODE'S ARMOURY"
## Wert von START "mode", der das kurze Versus (ELIMINATION) meint (net_session schreibt ihn) – nur of() liest ihn
const START_MODE_ELIMINATION := "versus"
## ONSLAUGHT (2026-11-24): Wert von START "rule", der den Wellenmodus meint (Karte mit rule "onslaught") – nur of() liest ihn
const START_RULE_ONSLAUGHT := "onslaught"
## Marke "charges:<id>:<n>" in Ausrüstungslisten (wie GameRules.CHARGES_PREFIX)
const CHARGES_PREFIX := "charges:"

## Eine Zeile je Modus, Schlüssel in jeder Zeile gleich (VERTRAG 2.5, M1–M15):
##   title, hq, jobs, lab, pawnshop, floor_finds, deny_devices, deny_verbs, kit, ammo_caps, cache_skip, cache_max, police,
##   police_pick, penalties, fail_goals, mission_end, free_roam_rules, fog
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.3/5.4/5.8 – sechs Spalten mehr (nur der Modus entscheidet, nie Mensch/CPU/Netz):
##   lookouts (Posten der Viertel; ELIMINATION aus – keine ungleichen Posten), city_factions ("real" = echte Fraktionen wirken auf die
##   Stadt; "neutral" = die Stadt sieht jede Spielerseite als EUROCORP, außer START options.factions "aligned"), factions_pick (Lobby
##   bietet FACTIONS an), city_pick (Lobby bietet CITY an), shadow_wake (Weckradius in m für Agenten außerhalb jeder Sicht; 0.0 = aus,
##   H2), coat_park (Agentenmäntel außerhalb jeder Sicht parken, H3). CAMPAIGN/FREE ROAM: true/"real"/false/false/0.0/false = wie bisher.
## PAKET BTS (2026-11-24) – zwei Spalten mehr (nur der Modus entscheidet, beide Rollen gleich):
##   start_calm_m (S2: Ruhekreis in m um die Mitte jeder Basis der Karte, mission.mp.bases[].start – dort wird kein Polizist geboren und
##   freie Beamte gehen hinaus, main._police_free_zones → crowd.police_free; 0.0 = aus: CAMPAIGN, FREE ROAM, ONSLAUGHT; ELIMINATION 60.0),
##   notoriety (M2: "on" = Fahndung wie bisher; "off" = keine Fahndungsstufen, keine Fahndungs-/Beschussmeldungen, keine Kontrollen –
##   ONSLAUGHT, wo jeder Gegner ohnehin feindlich ist und die Stadt fehlt; main setzt notoriety.heat_off).
const ROWS := {
	CAMPAIGN: {
		"title": "CAMPAIGN",
		"hq": true,
		"jobs": false,
		"lab": true,
		"pawnshop": true,
		"armoury": true,
		"floor_finds": true,
		"deny_devices": [],
		"deny_verbs": [],
		"kit": [],
		"ammo_caps": {},
		"cache_skip": [],
		"cache_max": -1,
		"police": POLICE_RANDOM,
		"police_pick": false,
		"penalties": true,
		"fail_goals": true,
		"mission_end": true,
		"free_roam_rules": true,
		"fog": true,
		# E4a (2026-11-23): Posten, Stadtfraktionen, Wahl FACTIONS/CITY, Schattenwache (m), Mäntel parken
		"lookouts": true,
		"city_factions": "real",
		"factions_pick": false,
		"city_pick": false,
		"shadow_wake": 0.0,
		"coat_park": false,
		# PAKET BTS (2026-11-24): Ruhekreis an den Startplätzen (m, aus), Fahndung an
		"start_calm_m": 0.0,
		"notoriety": NOTORIETY_ON,
	},
	FREE_ROAM: {
		"title": "FREE ROAM",
		"hq": true,
		"jobs": true,
		"lab": true,
		"pawnshop": true,
		"armoury": true,
		"floor_finds": true,
		"deny_devices": [],
		"deny_verbs": [],
		"kit": [],
		"ammo_caps": {},
		"cache_skip": [],
		"cache_max": -1,
		"police": POLICE_RANDOM,
		"police_pick": true,
		"penalties": true,
		"fail_goals": true,
		"mission_end": true,
		"free_roam_rules": true,
		"fog": true,
		# E4a (2026-11-23): Posten, Stadtfraktionen, Wahl FACTIONS/CITY, Schattenwache (m), Mäntel parken
		"lookouts": true,
		"city_factions": "real",
		"factions_pick": false,
		"city_pick": false,
		"shadow_wake": 0.0,
		"coat_park": false,
		# PAKET BTS (2026-11-24): Ruhekreis an den Startplätzen (m, aus), Fahndung an
		"start_calm_m": 0.0,
		"notoriety": NOTORIETY_ON,
	},
	ELIMINATION: {
		"title": "ELIMINATION",
		"hq": false,
		"jobs": false,
		"lab": false,
		"pawnshop": false,
		"armoury": false,
		"floor_finds": false,
		# A4 (E1): Aufheben, Feuern, Mitnehmen verweigert
		"deny_devices": ["psycho_gas", "nuclear_grenade", "trigger_wire", "persuadertron_2", "auto_medikit", "satelite_rain",
				"graviton_gun", "chromotap", "stasis_field", "displacertron", "clone_shield"],
		"deny_verbs": [Command.BUY, Command.SELL, Command.UPGRADE, Command.HQ, Command.JOB],
		"kit": ["uzi", "molecular_dissolver", "medikit"],   # EQUAL GEAR
		"ammo_caps": {"medikit": 2, "launcher": 4},          # Ladungen/Raketen je Agent (Start und Aufheben, DESIGN 7.3 Zeile 10)
		"cache_skip": ["church", "unguided"],                # A4: keine Lager in Tempel und Versteck
		"cache_max": 3,                                      # A4: höchstens so viele Stücke je Zentrale (nach dem Sperrfilter)
		"police": POLICE_ON_SHOT,                            # PAKET BTS (2026-11-24), S1: Kontrolle/GESUCHT erst nach eigener Tat
		"police_pick": false,
		"penalties": false,
		"fail_goals": false,
		"mission_end": false,
		"free_roam_rules": false,
		"fog": true,
		# E4a (2026-11-23): Posten, Stadtfraktionen, Wahl FACTIONS/CITY, Schattenwache (m), Mäntel parken
		"lookouts": false,
		"city_factions": "neutral",
		"factions_pick": true,
		"city_pick": true,
		"shadow_wake": 32.0,
		"coat_park": true,
		# PAKET BTS (2026-11-24), S2: 60 m um jede Basis kein Polizist (Geburt, freie Beamte gehen hinaus); Fahndung an
		"start_calm_m": 60.0,
		"notoriety": NOTORIETY_ON,
	},
	# ONSLAUGHT (2026-11-24): Wellenmodus (VERTRAG 9) – Kit Long Range Rifle + Medikit (EQUAL), Medikit höchstens 2 Ladungen,
	# kein HQ/Auftrag/Labor/Pfandhaus/Etagenfund, keine Strafen/Missionsziele/Nebel/Posten; Stadt sieht jede Spielerseite neutral.
	ONSLAUGHT: {
		"title": "ONSLAUGHT",
		"hq": false,
		"jobs": false,
		"lab": false,
		"pawnshop": false,
		"armoury": false,
		"floor_finds": false,
		"deny_devices": [],
		"deny_verbs": [Command.BUY, Command.SELL, Command.UPGRADE, Command.HQ, Command.JOB],
		"kit": ["long_range_rifle", "medikit"],
		"ammo_caps": {"medikit": 2},
		"cache_skip": [],
		"cache_max": -1,
		"police": POLICE_ON_CAUSE,
		"police_pick": false,
		"penalties": false,
		"fail_goals": false,
		"mission_end": false,
		"free_roam_rules": false,
		"fog": false,
		# Posten, Stadtfraktionen, Wahl FACTIONS/CITY, Schattenwache (m), Mäntel parken
		"lookouts": false,
		"city_factions": "neutral",
		"factions_pick": false,
		"city_pick": false,
		"shadow_wake": 0.0,
		"coat_park": false,
		# PAKET BTS (2026-11-24): kein Ruhekreis (keine Stadtpolizei); M2: keine Fahndung – alle Wellengegner sind feindlich, NOTICED/
		# MANHUNT/MOST WANTED/„… OPENS FIRE ON AGENT“ waren nur Lärm über Wellenzeile und Splash (PRUEFUNG ONSLAUGHT M2)
		"start_calm_m": 0.0,
		"notoriety": NOTORIETY_OFF,
	},
}


## Modus aus Mission und START: START "rule" = "onslaught" → ONSLAUGHT (ONSLAUGHT (2026-11-24), vor allen anderen Fällen);
## START "mode" = "versus" → ELIMINATION; freie Karte (MissionData.is_free_roam) oder leere
## Mission → FREE_ROAM; sonst CAMPAIGN (jede Mission, Einzelmission, Editor-Test, mp-Karte offline).
static func of(mission: Dictionary, start: Dictionary) -> String:
	if str(start.get("rule", "")) == START_RULE_ONSLAUGHT:
		return ONSLAUGHT
	if str(start.get("mode", "")) == START_MODE_ELIMINATION:
		return ELIMINATION
	if mission.is_empty() or MissionData.is_free_roam(mission):
		return FREE_ROAM
	return CAMPAIGN


## Zeile eines Modus (NUR LESEN); unbekannt/leer → CAMPAIGN.
static func row(mode: String) -> Dictionary:
	if ROWS.has(mode):
		return ROWS[mode]
	return ROWS[CAMPAIGN]


## Ja/Nein-Spalten (hq, jobs, lab, pawnshop, floor_finds, police_pick, penalties, fail_goals, mission_end, free_roam_rules,
## fog; E4a (2026-11-23): lookouts, factions_pick, city_pick, coat_park); jede andere Spalte und jeder unbekannte Schlüssel → false.
## Zahl- und Textspalten (shadow_wake, city_factions) liest man über row(mode).get(…).
static func allows(mode: String, key: String) -> bool:
	var v: Variant = row(mode).get(key, false)
	return v is bool and v


## M5: ist dieses Gerät in diesem Modus nicht im Zugang? Auch Marken "charges:<id>:<n>" (geprüft wird <id>).
static func denied_device(mode: String, weapon_id: String) -> bool:
	var deny: Array = row(mode).get("deny_devices", [])
	if deny.is_empty():
		return false
	var id := weapon_id
	if id.begins_with(CHARGES_PREFIX):
		var parts := id.split(":")
		if parts.size() < 2:
			return false
		id = parts[1]
	return deny.has(id)


## "<NAME> – NOT IN THIS MODE'S ARMOURY" (Weapons.display_name, groß; bei einer Marke der Name des Geräts).
static func denied_text(weapon_id: String) -> String:
	var id := weapon_id
	if id.begins_with(CHARGES_PREFIX):
		var parts := id.split(":")
		if parts.size() >= 2:
			id = parts[1]
	return TXT_DENIED % Weapons.display_name(id).to_upper()


## Ausrüstungsliste ohne die Geräte, die der Modus nicht im Zugang hat, und ohne Marken "charges:<id>:<n>" dieser Geräte
## (Reihenfolge bleibt; immer ein neues Array).
static func filter_loadout(mode: String, list: Array) -> Array:
	var out: Array = []
	for entry in list:
		if denied_device(mode, String(entry)):
			continue
		out.append(entry)
	return out


## M8: Tragegrenze eines Vorrats (Start und Aufheben); -1 = kein Deckel.
static func ammo_cap(mode: String, weapon_id: String) -> int:
	var caps: Dictionary = row(mode).get("ammo_caps", {})
	return int(caps.get(weapon_id, -1))


## M9 + M5: Lager einer Zentrale (key = hq.key). Ohne Regel (keine Sperrliste, kein Ausschluss, kein Deckel) DIESELBE
## Array-Instanz zurück; sonst cache_skip → [], gesperrte IDs raus, höchstens cache_max Stücke (die vorderen).
static func cache_list(mode: String, key: String, weapons: Array) -> Array:
	var r := row(mode)
	var skip: Array = r.get("cache_skip", [])
	var cap := int(r.get("cache_max", -1))
	var deny: Array = r.get("deny_devices", [])
	if skip.is_empty() and cap < 0 and deny.is_empty():
		return weapons
	if skip.has(key):
		return []
	var out: Array = []
	for w in weapons:
		if cap >= 0 and out.size() >= cap:
			break
		if not denied_device(mode, String(w)):
			out.append(w)
	return out


## M10: Polizeikontrollen ("RANDOM" / "ON_CAUSE"). pick (Menü/Lobby) gilt nur, wo der Modus die Wahl erlaubt (police_pick)
## und der Wert gültig ist; sonst die Vorgabe des Modus. PAKET BTS (2026-11-24): "ON_SHOT" kommt nur als Vorgabe (ELIMINATION).
static func police_checks(mode: String, pick := "") -> String:
	var r := row(mode)
	if bool(r.get("police_pick", false)) and (pick == POLICE_RANDOM or pick == POLICE_ON_CAUSE):
		return pick
	return str(r.get("police", POLICE_RANDOM))


## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: läuft in diesem Modus die Fahndung (Spalte notoriety)? Fehlt der Wert → an.
static func notoriety_on(mode: String) -> bool:
	return str(row(mode).get("notoriety", NOTORIETY_ON)) != NOTORIETY_OFF


## M6: Verben, die der Modus abweist (int, Command.SELL …) – neues Array.
static func deny_verbs(mode: String) -> Array:
	var verbs: Array = row(mode).get("deny_verbs", [])
	return verbs.duplicate()


## M7: Kit des Modus ([] = Missionsliste/Profil) – neues Array.
static func kit(mode: String) -> Array:
	var list: Array = row(mode).get("kit", [])
	return list.duplicate()


## Modus des laufenden Spiels: tree.current_scene.get("game_mode"); ohne Szene/Feld oder leer → CAMPAIGN.
static func current(tree: SceneTree) -> String:
	if tree == null:
		return CAMPAIGN
	var scene: Variant = tree.current_scene
	if scene == null or not is_instance_valid(scene):
		return CAMPAIGN
	var m: Variant = (scene as Object).get("game_mode")
	if m == null or str(m) == "":
		return CAMPAIGN
	return str(m)
