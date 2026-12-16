extends RefCounted
## briefing_data.gd – WAS DAS BRIEFING ZEIGT, als reine Daten (Nutzerwunsch 2026-10-05: „Bevor eine Mission startet, ist
## ein Briefing nötig … Ansonsten nimmt das Briefing, was die Mission schon vorgibt“).
##
## summary(data) baut aus einer Mission alles, was der Briefing-Bildschirm (scripts/ui/briefing_screen.gd), seine
## Lagekarte (briefing_map.gd), das Hauptmenü (rechte Spalte) und die Vorschau im Editor (AUTO SUMMARY) zeigen: Kopf
## (Deckname, Absender, Ort, Zeit, Bedrohung), Ziele, Niederlagen, Zeitlimit, Feindlage, Trupp, Waffenkammer, INTEL-Seiten,
## Dossiers und die Lagekarte. Was der Autor in brief{} selbst geschrieben hat, gewinnt; alles andere wird aus der Mission
## abgeleitet (Feinde, Ziele, Regeln). EINE Stelle für diese Ableitung – so sieht der Autor im Editor genau das, was der
## Spieler sieht.
##
## Keine Oberfläche, kein Szenenzugriff, keine Änderung an data (brief wird als normalisierte KOPIE gelesen). Erwartet
## eine normalisierte Mission (MissionData.load_file / die Daten des Editors). Positionen der Karte als Vector2 (x, z) –
## das Ergebnis ist zum Zeichnen da und wird nie gespeichert.
##
## Waffenkammer (Nutzerwunsch: „Kann ich auch die Waffen wählen, die ich für jeden Agenten will?“ und „Ich kann die
## Vorgaben der Mission übernehmen oder sie mit meinen eigenen Waffen überschreiben“): summary.armoury sagt, was angeboten
## wird und was jeder Agent ohne Eingriff trägt (defaults – genau so, wie mission_runner._place_squad die Ausrüstung
## setzt); clean_loadout stutzt eine eigene Wahl auf das, was diese Mission erlaubt – und seit dem Inventar-Raster
## (Nutzer 2026-10-12) auch auf das, was ins Raster des Agenten passt. kit_info rechnet Belegung und Gewicht einer
## Ausrüstung (Briefing-Karten, Editor).
## RASTER JE AGENT (Nutzer 2026-10-12: „weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“): 8 x 4 ohne Brust-Mod
## bis 10 x 8 auf Stufe 3 (Inventory.grid_for). Diese Datei kennt kein Profil – wer rechnet, gibt das Raster mit (grid, letzter
## Parameter; ohne Angabe das größte, Inventory.FULL): das Briefing die Brust-Stufe des Platzes aus dem Profil, der Editor
## beide Grenzen (ohne Brust und mit Stufe 3).
## MITGEBRACHTES KIT (Nutzer 2026-10-12: „Wenn eine Mission erfolgreich abgeschlossen wurde, werden … die erbeuteten Waffen ins
## Menü übernommen, so dass man das nächste Level der Kampagne damit startet“): carry_kit rechnet aus dem, was ein Agent nach
## einem Sieg heimtrug (Profil agents[slot].carry), seine Startausrüstung; die Ladungen am Gürtel reisen als Marke
## "charges:<id>:<n>" in derselben Ausrüstungsliste ins Spiel (charges_token / belt_charges).

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
## Inventar-Raster der Agenten (8 x 4 bis 10 x 8 Felder je Brust-Stufe, Nutzer 2026-10-12: „wie Diablo 2“): reine Daten, lädt nur weapons.gd und
## cargo.gd – kein Zyklus
const Inventory = preload("res://scripts/data/inventory.gd")
const Names = preload("res://scripts/data/names.gd")
const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")   # Ebenen-Namen (Keller BASEMENT n)
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const DistrictMap = preload("res://scripts/world/freeform/district_map.gd")
const Districts = preload("res://scripts/data/districts.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## Stadt auf der Weltkugel (Feld "world_city"): dieselbe Wahl wie die Ladekugel, damit Briefing und Kugel denselben Ort
## nennen – reine Daten
const WorldCities = preload("res://scripts/data/world_cities.gd")

## Bedrohung: Stufe 0..4 (Balken mit 4 Feldern – 0 = keins leuchtet). Von Hand gesetzt gilt MissionData.THREATS
## ("low" = 1 … "extreme" = 4).
const THREAT_WORDS := ["MINIMAL", "LOW", "MEDIUM", "HIGH", "EXTREME"]
## Punkte je feindlicher Figur nach Rolle (Rest: OTHER_THREAT). Gewählt nach dem, was sie im Spiel aushalten und
## austeilen: ein fremder Agent ist ein Gegner auf Augenhöhe, eine Miliz-Wache mit 100 Lebenspunkten mehr als ein Punk.
const ROLE_THREAT := {"rival_agent": 3.0, "soldier": 1.5, "police": 1.2, "zealot": 1.0, "punk": 0.8, "priest": 0.6}
const OTHER_THREAT := 0.5
## Die Spinne: 4 Pulslaser, läuft über Dächer, nur von oben verwundbar – so viel wie ein kleiner Trupp
const SPIDER_THREAT := 6.0
## POLIZEIFAHRZEUG der Mission (Editor POLICE, units kind "police_vehicle"): ein FAHRZEUG mit Besatzung, keine Figur
## (Review 2026-10-21: das Dossier zeigte „POLICE … WEAPON: UNARMED“, das Holo eine Figur). Bedrohung: der Wagen selbst
## (Fenstergewehre, Panzerung; die Flugstreife mit Pulslaser) plus je Beamtem an Bord die Polizei-Punkte.
const VEHICLE_THREAT := {"car": 1.0, "van": 1.5, "flyer": 2.0}
const VEHICLE_ARMS := {"car": "WINDOW GUNS", "van": "WINDOW GUNS", "flyer": "PULSE LASER"}
## Aufschlag für schwere Waffen in Feindeshand (eine Wache mit Raketenwerfer ist eine andere Lage als eine mit Uzi)
const HEAVY_WEAPONS := {"minigun": 0.5, "pulse_laser": 0.4, "flamer": 0.4, "long_range_rifle": 0.6, "launcher": 0.8,
	"plasma_lance": 0.8, "graviton_gun": 1.0, "nuclear_grenade": 1.0, "satelite_rain": 1.0}
## Stufengrenzen der Punkte: unter 1 MINIMAL, unter 5 LOW, unter 11 MEDIUM, unter 20 HIGH, sonst EXTREME. Gemessen an
## den mitgelieferten Missionen: eine Handvoll Wachen ist LOW, ein bewachtes Gelände mit Verstärkung MEDIUM bis HIGH.
const THREAT_STEPS := [1.0, 5.0, 11.0, 20.0]
## Zeitdruck in Punkten: knappes Limit (bis 2 min) wiegt wie drei Wachen
const TIME_TIGHT := 120.0
const TIME_TIGHT_THREAT := 4.0
const TIME_SHORT := 300.0
const TIME_SHORT_THREAT := 2.0
const TIME_ANY_THREAT := 1.0

## Lagekarte, automatischer Rahmen: Trupp, Ziele, Zonen und Marker plus Rand; nie enger als 120 m (sonst zeigt die
## Karte nur eine Kreuzung), nie weiter als 900 m (sonst werden Straßen zu Haarlinien)
const MAP_MARGIN := 30.0
const MAP_MIN := 120.0
const MAP_MAX := 900.0
## Grundfläche eines Objekts, dessen Katalogeintrag fehlt (Größe 0)
const OBJECT_FALLBACK := 3.0
## Farben der Marker (MissionData.MARKER_COLORS)
const COLOR_SQUAD := "cyan"
const COLOR_TARGET := "red"
const COLOR_ZONE := "yellow"
const COLOR_ENEMY := "red"
## Anzeige eines Agenten, dessen Liste in der Mission leer ist: Er trägt alles wie im freien Spiel
const FULL_ARSENAL := "FULL ARSENAL"
## Präfix der Kennung automatischer Dossiers (eigene Dossiers tragen Hex-Kennungen – keine Verwechslung möglich)
const AUTO_DOSSIER_PREFIX := "auto_"
## Automatischer Lohn (reward.credits -1) je Bedrohungsstufe 0..4 (MINIMAL, LOW, MEDIUM, HIGH, EXTREME) – der Vertrag
## nennt LOW 1.500 bis EXTREME 8.000; MINIMAL (keine bekannten Feinde) zahlt am wenigsten
const REWARD_BY_THREAT := [1000, 1500, 3000, 5000, 8000]
## ... plus je Ziel über das erste hinaus: mehr Arbeit, mehr Geld
const REWARD_PER_EXTRA_OBJECTIVE := 1000
## Missionsgerät (mission_gear, Menü-Prüfung 2026-11-16): Bekehren braucht den Persuadertron, eine harte Rolle den Persuadertron 2
const GEAR_PERSUADE := "persuadertron"
const GEAR_HARD := "persuadertron_2"

## LADUNGEN AM GÜRTEL auf dem Weg ins Spiel (Nutzer 2026-10-12, mitgebrachtes Kit): Die Ausrüstung aus dem Briefing reist als
## vier Listen von Kennungen (accepted → main._apply_loadout → squad[i].weapons → mission_runner._place_squad →
## agent.set_loadout). Für Ladungen gibt es dort kein Feld – sie stehen als zusätzlicher Eintrag "charges:medikit:2" in
## derselben Liste. Rückwärtsverträglich: main kopiert jeden Eintrag als Text, agent.set_loadout und _slot_ids lassen
## Unbekanntes fallen, RETRY (mission_hud._retry) kopiert die Liste samt Marke weiter. Gelesen von belt_charges.
const CHARGES_TAG := "charges:"

## free_kit je Handwaffe und Raster ("<Kennung>@<Spalten>x<Zeilen>" -> [ids]) – siehe dort
static var _free_kits := {}


# ==============================================================================
#  ZUSAMMENFASSUNG
# ==============================================================================

## Alles, was das Briefing zeigt (siehe Kopf). Felder: title, codename, sender, location, time, text, map_type
## ("CITY" | "FREE MAP"), threat {level, word, auto, reason, auto_level, auto_word}, objectives [{num, id, text, things}],
## defeat [Text], time_limit (Sekunden, -1 = keins), enemies {start, reinforcements, by_role, spiders, police, civilians},
## squad [{id, slot, weapons (Anzeigenamen), ids, hand, free, pos, level}], armoury (siehe armoury()), pages [Kopien],
## dossiers [{id, thing, kind, title, text, image, auto, facts, num, pos, has_pos}], map (siehe _map), show, music,
## music_volume, voice, voice_volume, faction (Spielerfraktion, MissionData.player_faction_of), faction_name
## (PlayerFaction.display), faction_full (voller Name), faction_color, campaign ("" = einzelne Mission), campaign_order,
## campaign_title, reward (siehe reward()), world_city {key, name, region, lat, lon, auto} (WorldCities.for_mission – auf
## diese Stadt zoomt die Ladekugel). Der Absender ohne eigenen Eintrag ist der der Fraktion (PlayerFaction.sender); der
## Ort ohne eigenen Eintrag ist "<STADT> · <VIERTEL>" ("TOKYO · DOWNTOWN").
static func summary(data: Dictionary) -> Dictionary:
	var brief := _brief(data)
	var city := _dict(data.get("city"))
	var freeform := CityModel.is_freeform(city)
	var goals := objectives(data)
	var timers := _start_timers(data)
	var limit := _time_limit(data, timers)
	var auto := auto_threat(data, limit)
	var threat := {"auto": true, "level": int(auto["level"]), "word": str(auto["word"]), "reason": str(auto["reason"]),
		"auto_level": int(auto["level"]), "auto_word": str(auto["word"])}
	var chosen := MissionData.THREATS.find(str(brief.get("threat", MissionData.THREAT_AUTO)))
	if chosen > 0:
		threat["auto"] = false
		threat["level"] = chosen
		threat["word"] = threat_word(chosen)
	var sender := str(brief.get("sender", "")).strip_edges()
	var location := str(brief.get("location", "")).strip_edges()
	var world_city := WorldCities.for_mission(data)
	if location == "":
		# Stadt vorne, Viertel dahinter: Die Ladekugel fliegt in diese Stadt, das Briefing sagt dasselbe. Was der Autor
		# selbst schreibt, bleibt unangetastet (er kann einen ganz anderen Ort erzählen wollen).
		var district := _auto_location(data, city, freeform, goals)
		location = str(world_city["name"]) + (" · " + district if district != "" else "")
	var show := _dict(brief.get("show")).duplicate(true)
	var faction := MissionData.player_faction_of(data)
	var campaign := PlayerFaction.sanitize_campaign(data.get("campaign", MissionData.CAMPAIGN_NONE))
	return {
		"title": str(data.get("title", "")),
		"codename": str(brief.get("codename", "")).strip_edges(),
		"sender": sender if sender != "" else PlayerFaction.sender(faction),
		"faction": faction,
		"faction_name": PlayerFaction.display(faction),
		"faction_full": PlayerFaction.full_name(faction),
		"faction_color": PlayerFaction.color(faction),
		"campaign": campaign,
		"campaign_order": _campaign_order(data),
		"campaign_title": PlayerFaction.campaign_title(campaign),
		"reward": reward(data, int(threat["level"])),
		"location": location,
		"world_city": world_city,
		"time": str(brief.get("time", "")).strip_edges(),
		"text": str(data.get("briefing", "")),
		"map_type": "FREE MAP" if freeform else "CITY",
		"threat": threat,
		"objectives": goals,
		"defeat": _defeat(data, timers),
		"time_limit": limit,
		"enemies": enemies(data),
		"squad": _squad(data),
		"armoury": armoury(data),
		"pages": _pages(brief),
		"dossiers": _dossiers(data, brief, goals),
		"map": _map(data, brief, city, freeform, goals, bool(show.get("enemies", true))),
		"show": show,
		"music": str(brief.get("music", "")),
		"music_volume": float(brief.get("music_volume", 0.0)),
		"voice": str(brief.get("voice", "")),
		"voice_volume": float(brief.get("voice_volume", 0.0)),
	}


## brief als normalisierte KOPIE – summary soll die Daten des Editors nie verändern (ein Auffüllen hier wäre eine
## Änderung ohne Rückgängig-Schritt)
static func _brief(data: Dictionary) -> Dictionary:
	var raw: Variant = data.get("brief")
	return MissionData.normalize_brief((raw as Dictionary).duplicate(true) if raw is Dictionary else null)


static func threat_word(level: int) -> String:
	return THREAT_WORDS[clampi(level, 0, THREAT_WORDS.size() - 1)]


## Stelle in der Kampagne (1..), auch aus ungespeicherten Daten des Editors (dort kann noch Text oder null stehen)
static func _campaign_order(data: Dictionary) -> int:
	var value: Variant = data.get("campaign_order", 1)
	var order := int(value) if value is int or value is float else 1
	return clampi(order, 1, MissionData.CAMPAIGN_ORDER_MAX)


# ==============================================================================
#  LOHN UND STRAFEN
# ==============================================================================

## Lohn der Mission (reward, Nutzerwunsch „Geld … Strafgeld wird vom Lohn abgezogen“): {credits (voller Lohn beim ersten
## Sieg, AUTO schon aufgelöst), auto (aus der Bedrohung berechnet), replay_percent, replay_credits (Lohn jedes weiteren
## Siegs), weapons [Anzeigenamen der Belohnungswaffen], weapon_ids [ihre Kennungen, nur bekannte], penalties {Art: Credits
## je Fall}, objectives (Anzahl, für die Erklärung des AUTO-Werts)}. AUTO = REWARD_BY_THREAT der Bedrohungsstufe, die das
## Briefing zeigt (vom Autor gesetzt oder berechnet), plus REWARD_PER_EXTRA_OBJECTIVE je Ziel über das erste hinaus.
## level: diese Stufe statt selbst zu rechnen (summary kennt sie schon); < 0 = selbst bestimmen.
static func reward(data: Dictionary, level := -1) -> Dictionary:
	var raw: Variant = data.get("reward")
	var info := MissionData.normalize_reward((raw as Dictionary).duplicate(true) if raw is Dictionary else null)
	var goals := 0
	for goal: Variant in _arr(data.get("objectives")):
		if goal is Dictionary:
			goals += 1
	var auto := int(info["credits"]) < 0
	var credits := int(info["credits"])
	if auto:
		if level < 0:
			var chosen := MissionData.THREATS.find(str(_brief(data).get("threat", MissionData.THREAT_AUTO)))
			level = chosen if chosen > 0 else int(auto_threat(data)["level"])
		credits = int(REWARD_BY_THREAT[clampi(level, 0, REWARD_BY_THREAT.size() - 1)]) \
			+ REWARD_PER_EXTRA_OBJECTIVE * maxi(goals - 1, 0)
	var names: Array[String] = []
	var ids: Array[String] = []
	for value: Variant in info["weapons"]:
		var weapon_id := str(value)
		if Weapons.WEAPONS.has(weapon_id):
			ids.append(weapon_id)
			names.append(Weapons.display_name(weapon_id))
	var percent := int(info["replay_percent"])
	return {"credits": credits, "auto": auto, "replay_percent": percent,
		"replay_credits": _replay_share(credits, percent), "weapons": names, "weapon_ids": ids,
		"penalties": (info["penalties"] as Dictionary).duplicate(), "objectives": goals}


## Grundlohn eines Siegs vor den Strafen: der volle Lohn beim ersten Sieg, sonst replay_percent davon (mission_runner)
static func payment(data: Dictionary, first_win: bool) -> int:
	var info := reward(data)
	return int(info["credits"]) if first_win else int(info["replay_credits"])


static func _replay_share(credits: int, percent: int) -> int:
	return int(roundf(float(credits) * float(percent) / 100.0))


# ==============================================================================
#  ZIELE, NIEDERLAGEN, ZEITLIMIT
# ==============================================================================

## Die Ziele, wie das HUD sie zeigt: [{num, id, text (MissionData.objective_text), things}]. things = Kennungen der
## Figuren, Objekte, Props, Zonen und Waffen, die das Ziel nennt (nur, was es gibt), in der Reihenfolge der Bedingungen.
static func objectives(data: Dictionary) -> Array:
	var out: Array = []
	var goals := _arr(data.get("objectives"))
	for i in goals.size():
		if not (goals[i] is Dictionary):
			continue
		var goal: Dictionary = goals[i]
		var things: Array[String] = []
		for cond: Variant in _arr(goal.get("when")):
			if cond is Dictionary:
				_cond_things(data, cond, things)
		out.append({"num": i + 1, "id": str(goal.get("id", "")), "text": MissionData.objective_text(goal, data),
			"things": things})
	return out


## Alle Dinge, die irgendein Ziel nennt – jedes einmal, in Zielreihenfolge (Editor: "+ DOSSIER ▾" bietet die an, die
## noch kein eigenes Dossier haben)
static func objective_things(data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for goal: Dictionary in objectives(data):
		for id: String in goal["things"]:
			if not out.has(id):
				out.append(id)
	return out


## Dinge einer Bedingung. "who" zählt nur, wenn es eine Figur ist (nicht any_agent / all_agents).
static func _cond_things(data: Dictionary, cond: Dictionary, into: Array[String]) -> void:
	var ids: Array[String] = []
	match str(cond.get("if", "")):
		MissionData.COND_DEAD, MissionData.COND_PERSUADED:
			ids.append(str(cond.get("unit", "")))
		MissionData.COND_IN_ZONE:
			ids.append(str(cond.get("zone", "")))
			ids.append(str(cond.get("who", "")))
		MissionData.COND_TAKEN:
			ids.append(str(cond.get("item", "")))
		MissionData.COND_DELIVERED:
			# erst der Gegenstand, dann der Ort, an den er soll (Karte: beide markiert, Akten: Koffer und Zielzone)
			ids.append(str(cond.get("item", "")))
			ids.append(str(cond.get("zone", "")))
		MissionData.COND_TOUCHED:
			ids.append(str(cond.get("object", "")))
			ids.append(str(cond.get("who", "")))
		MissionData.COND_DESTROYED, MissionData.COND_DAMAGED:
			ids.append(str(cond.get("object", "")))
		MissionData.COND_HEALTH:
			ids.append(str(cond.get("who", "")))
	for id: String in ids:
		if id == "" or id == MissionData.WHO_ANY_AGENT or id == MissionData.WHO_ALL_AGENTS or into.has(id):
			continue
		if MissionData.thing_kind(data, id) != "":
			into.append(id)


## Niederlagen als Warnungen ("ALL AGENTS DEAD", "TIMER 'EXTRACT' RUNS OUT (2:00)"): die Liste fail[] und jede Regel mit
## einer FAIL-Aktion (deren Bedingungen mit AND/OR verbunden). Jede Zeile einmal.
static func _defeat(data: Dictionary, timers: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for cond: Variant in _arr(data.get("fail")):
		if cond is Dictionary:
			var text := _defeat_text(data, cond, timers)
			if not out.has(text):
				out.append(text)
	for rule: Variant in _arr(data.get("rules")):
		if not (rule is Dictionary) or not _fails(rule):
			continue
		var parts := PackedStringArray()
		for cond: Variant in _arr((rule as Dictionary).get("when")):
			if cond is Dictionary:
				parts.append(_defeat_text(data, cond, timers))
		if parts.is_empty():
			continue
		var joiner := " OR " if str((rule as Dictionary).get("mode", MissionData.MODE_ALL)) == MissionData.MODE_ANY else " AND "
		var text := joiner.join(parts)
		if not out.has(text):
			out.append(text)
	return out


static func _defeat_text(data: Dictionary, cond: Dictionary, timers: Dictionary) -> String:
	if bool(cond.get("not", false)):
		return MissionData.condition_text(cond, data).to_upper()
	match str(cond.get("if", "")):
		MissionData.COND_AGENTS_DEAD:
			return "ALL AGENTS DEAD"
		MissionData.COND_TIMER:
			# Die Frist gehört dazu: läuft der Countdown ab Missionsbeginn, ist es eine Uhrzeit; startet ihn erst ein
			# Ereignis (Tank zerstört -> 60 s bis zur Abholung), sagt der Zusatz das
			var timer := str(cond.get("timer", ""))
			var text := "TIMER '%s' RUNS OUT" % timer.to_upper()
			var started: Dictionary = timers.get("start", {})
			var later: Dictionary = timers.get("any", {})
			if started.has(timer):
				text += " (%s)" % clock(float(started[timer]))
			elif later.has(timer):
				text += " (%s ONCE STARTED)" % clock(float(later[timer]))
			return text
		MissionData.COND_TIME:
			return "TIME LIMIT %s" % clock(float(cond.get("seconds", 0.0)))
	return MissionData.condition_text(cond, data).to_upper()


## Hat die Regel eine FAIL-Aktion? Ausgeschaltete zählen mit – eine Regel kann im Lauf scharf geschaltet werden, und
## der Spieler soll vorher wissen, was ihn den Einsatz kosten kann.
static func _fails(rule: Dictionary) -> bool:
	for action: Variant in _arr(rule.get("do")):
		if action is Dictionary and str((action as Dictionary).get("do", "")) == MissionData.ACT_FAIL:
			return true
	return false


## Countdowns: {"start": Name -> Sekunden bis zum Ablauf für die, die beim Missionsstart laufen (eingeschaltete Regel mit
## MISSION STARTS als einziger bzw. ODER-Bedingung, Aktion START TIMER; vorausgehende WAIT-Aktionen derselben Regel
## zählen dazu), "any": dasselbe für JEDE Regel, die ihn startet (Laufzeit ab dem Start des Countdowns)}.
static func _start_timers(data: Dictionary) -> Dictionary:
	var start := {}
	var any := {}
	for rule: Variant in _arr(data.get("rules")):
		if not (rule is Dictionary):
			continue
		var at_start := bool((rule as Dictionary).get("enabled", true)) and _single_or_any(rule, MissionData.COND_START)
		var waited := 0.0
		for action: Variant in _arr((rule as Dictionary).get("do")):
			if not (action is Dictionary):
				continue
			var act: Dictionary = action
			match str(act.get("do", "")):
				MissionData.ACT_WAIT:
					waited += maxf(float(act.get("seconds", 0.0)), 0.0)
				MissionData.ACT_TIMER:
					if str(act.get("op", MissionData.OP_START)) != MissionData.OP_START:
						continue
					var name := str(act.get("timer", "")).strip_edges()
					if name == "":
						continue
					var run := maxf(float(act.get("seconds", 0.0)), 0.0)
					if not any.has(name) or run < float(any[name]):
						any[name] = run
					if at_start and (not start.has(name) or waited + run < float(start[name])):
						start[name] = waited + run
	return {"start": start, "any": any}


## Trägt die Regel die Bedingung art so, dass sie allein reicht (einzige Bedingung oder ODER-Verknüpfung, nicht verneint)?
static func _single_or_any(rule: Dictionary, kind: String) -> bool:
	var when := _arr(rule.get("when"))
	var any := str(rule.get("mode", MissionData.MODE_ALL)) == MissionData.MODE_ANY
	if when.size() != 1 and not any:
		return false
	for cond: Variant in when:
		if cond is Dictionary and str((cond as Dictionary).get("if", "")) == kind and not bool((cond as Dictionary).get("not", false)):
			return true
	return false


## Zeitlimit in Sekunden (-1 = keins): eine Niederlage TIME, oder TIMER RUNS OUT für einen Countdown, der beim Start
## läuft – in fail[] oder als einzige/ODER-Bedingung einer Regel mit FAIL. Das kürzeste gilt. timers = _start_timers.
static func _time_limit(data: Dictionary, timers: Dictionary) -> float:
	var started: Dictionary = timers.get("start", {})
	var best := INF
	var conds: Array = []
	for cond: Variant in _arr(data.get("fail")):
		conds.append(cond)
	for rule: Variant in _arr(data.get("rules")):
		if not (rule is Dictionary) or not _fails(rule) or not bool((rule as Dictionary).get("enabled", true)):
			continue
		var when := _arr((rule as Dictionary).get("when"))
		if when.size() == 1 or str((rule as Dictionary).get("mode", "")) == MissionData.MODE_ANY:
			conds.append_array(when)
	for cond: Variant in conds:
		if not (cond is Dictionary) or bool((cond as Dictionary).get("not", false)):
			continue
		match str((cond as Dictionary).get("if", "")):
			MissionData.COND_TIME:
				best = minf(best, maxf(float((cond as Dictionary).get("seconds", 0.0)), 0.0))
			MissionData.COND_TIMER:
				var name := str((cond as Dictionary).get("timer", ""))
				if started.has(name):
					best = minf(best, float(started[name]))
	return -1.0 if best == INF else best


## Sekunden als Uhr: 125 -> "2:05"
static func clock(seconds: float) -> String:
	var total := maxi(int(roundf(seconds)), 0)
	return "%d:%02d" % [total / 60, total % 60]


# ==============================================================================
#  FEINDLAGE UND BEDROHUNG
# ==============================================================================

## Feindlage: start = feindliche Figuren von Anfang an, reinforcements = feindliche Figuren BY SCRIPT (Verstärkung,
## Hinterhalt), by_role = alle feindlichen Figuren nach Rolle ("MILITIA": 3 …), spiders = Miliz-Spinnen (in start und
## reinforcements NICHT mitgezählt), police = Stadtpolizei unterwegs, civilians = Anteil Passanten 0..1.
static func enemies(data: Dictionary) -> Dictionary:
	var start := 0
	var later := 0
	var spiders := 0
	var vehicles := 0
	var by_role := {}
	for value: Variant in _arr(data.get("units")):
		if not (value is Dictionary):
			continue
		var unit: Dictionary = value
		if str(unit.get("team", "")) != MissionData.TEAM_HOSTILE:
			continue
		if MissionData.is_spider(unit):
			spiders += 1
			continue
		if MissionData.is_police_vehicle(unit):
			# Fahrzeug: zählt als Fahrzeug (by_role „PATROL CAR · CREW 2“), seine Besatzung als feindliche Beamte
			vehicles += 1
			var crew := MissionData.crew_of(unit)
			if MissionData.is_scripted(unit):
				later += crew
			else:
				start += crew
			var label := vehicle_label(unit)
			by_role[label] = int(by_role.get(label, 0)) + 1
			continue
		if MissionData.is_scripted(unit):
			later += 1
		else:
			start += 1
		var word := _role_word(str(unit.get("role", "")))
		by_role[word] = int(by_role.get(word, 0)) + 1
	var world := _dict(data.get("world"))
	return {"start": start, "reinforcements": later, "by_role": by_role, "spiders": spiders, "vehicles": vehicles,
		"police": bool(world.get("police", true)), "civilians": clampf(float(world.get("civilians", 1.0)), 0.0, 1.0)}


## Ein Polizeifahrzeug der Mission in Worten, wie in der Objektliste des Editors: "PATROL CAR · CREW 2"
static func vehicle_label(unit: Dictionary) -> String:
	return "%s · CREW %d" % [MissionData.vehicle_name(unit), MissionData.crew_of(unit)]


## Berechnete Bedrohung: {level 0..4, word, reason, score}. reason nennt, woraus sie kommt ("6 HOSTILES, 1 SPIDER,
## 3 REINFORCEMENTS, TIME LIMIT 2:00"). time_limit < -0.5 = selbst ausrechnen (der Editor fragt ohne summary).
static func auto_threat(data: Dictionary, time_limit := -2.0) -> Dictionary:
	if time_limit < -1.5:
		time_limit = _time_limit(data, _start_timers(data))
	var score := 0.0
	for value: Variant in _arr(data.get("units")):
		if not (value is Dictionary):
			continue
		var unit: Dictionary = value
		if str(unit.get("team", "")) != MissionData.TEAM_HOSTILE:
			continue
		var toughness := clampf(float(unit.get("health", 1.0)), 0.25, 4.0)
		if MissionData.is_spider(unit):
			score += SPIDER_THREAT * toughness
			continue
		if MissionData.is_police_vehicle(unit):
			# Panzerung zählt für den Wagen, die Beamten an Bord zählen wie Polizei zu Fuß
			score += float(VEHICLE_THREAT.get(MissionData.vehicle_of(unit), 1.0)) * toughness
			score += float(ROLE_THREAT.get(Config.ROLE_POLICE, OTHER_THREAT)) * float(MissionData.crew_of(unit))
			continue
		var role := str(unit.get("role", ""))
		score += float(ROLE_THREAT.get(role, OTHER_THREAT)) * toughness
		score += float(HEAVY_WEAPONS.get(str(unit.get("weapon", "")), 0.0))
	if time_limit >= 0.0:
		score += TIME_TIGHT_THREAT if time_limit <= TIME_TIGHT else (TIME_SHORT_THREAT if time_limit <= TIME_SHORT else TIME_ANY_THREAT)
	var level := 0
	for step: float in THREAT_STEPS:
		if score >= step:
			level += 1
	var foes := enemies(data)
	var parts := PackedStringArray()
	if int(foes["start"]) > 0:
		parts.append(_count(int(foes["start"]), "HOSTILE", "HOSTILES"))
	if int(foes["spiders"]) > 0:
		parts.append(_count(int(foes["spiders"]), "SPIDER", "SPIDERS"))
	if int(foes.get("vehicles", 0)) > 0:
		parts.append(_count(int(foes["vehicles"]), "POLICE VEHICLE", "POLICE VEHICLES"))
	if int(foes["reinforcements"]) > 0:
		parts.append(_count(int(foes["reinforcements"]), "REINFORCEMENT", "REINFORCEMENTS"))
	if int(foes["by_role"].get(_role_word("rival_agent"), 0)) > 0:
		parts.append(_count(int(foes["by_role"][_role_word("rival_agent")]), "RIVAL AGENT", "RIVAL AGENTS"))
	if time_limit >= 0.0:
		parts.append("TIME LIMIT " + clock(time_limit))
	return {"level": level, "word": threat_word(level), "score": snappedf(score, 0.1),
		"reason": ", ".join(parts) if not parts.is_empty() else "NO KNOWN HOSTILES"}


static func _count(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


## Rolle als Wort in Großbuchstaben ("soldier" -> "MILITIA") – dieselben Wörter wie die Regelsätze (MissionData.ROLE_WORDS)
static func _role_word(role: String) -> String:
	return str(MissionData.ROLE_WORDS.get(role, role.replace("_", " "))).to_upper()


# ==============================================================================
#  TRUPP UND WAFFENKAMMER
# ==============================================================================

## Die vier Agenten: Kennung (names.gd, wie im Spiel), Ausrüstung wie beim Start ohne Eingriff im Briefing.
## free = die Liste der Mission ist leer: alles wie im freien Spiel (weapons zeigt dann die Waffe in der Hand und
## FULL ARSENAL), ids = die aufgelöste Liste (default_loadouts), hand = Waffe in der Hand ("" = leere Hand).
static func _squad(data: Dictionary) -> Array:
	var out: Array = []
	var defaults := default_loadouts(data)
	var slots := _arr(data.get("squad"))
	for i in 4:
		var slot: Dictionary = slots[i] if i < slots.size() and slots[i] is Dictionary else {}
		var free := _slot_ids(slot).is_empty()
		var ids: Array = defaults[i]
		var hand := _hand_of(ids, i, free)
		var names: Array[String] = []
		if free:
			names.append(Weapons.display_name(hand))
			names.append(FULL_ARSENAL)
		else:
			for id: String in ids:
				names.append(Weapons.display_name(id))
		var pos := MissionData.v3(slot.get("pos"))
		# START ALS KLON: dieselbe Auflösung wie der Runner (Rolle der kopierten Person gewinnt; "" = eigener Körper)
		var look := MissionData.disguise_of(data, slot, i)
		out.append({"id": Names.agent_id(i + 1), "slot": i, "weapons": names, "ids": ids, "hand": hand, "free": free,
			"pos": Vector2(pos.x, pos.z), "level": int(slot.get("level", 0)), "disguise": str(look.get("role", "")),
			"disguise_unit": str(look.get("unit", ""))})
	return out


## Was jeder der vier Agenten ohne Eingriff trägt – GENAU wie mission_runner._place_squad es setzt: die Liste der
## Mission (unbekannte und doppelte Kennungen fallen weg, wie agent.set_loadout), weapons[0] in der Hand (die erste, die
## keine Gürtelausrüstung ist). Eine LEERE Liste heißt dort "alles wie im freien Spiel": in der Hand Config.AGENT_WEAPONS
## dieses Platzes, dazu – seit dem Inventar-Raster – nur, was davon hineinpasst (agent.ensure_inventory, Inventory.
## catalog_fill; was der Agent wirklich trägt, zeigt free_kit). Hier steht weiter der ganze Katalog (diese Waffe zuerst, dann
## leicht nach schwer, dann der Gürtel): Daraus liest die Waffenkammer nur die Handwaffe (_own_default), und armoury.free sagt,
## welche Plätze das waren – zurückgeschrieben wird für sie die leere Liste (briefing_screen._result_loadout).
static func default_loadouts(data: Dictionary) -> Array:
	var out: Array = []
	var slots := _arr(data.get("squad"))
	for i in 4:
		var slot: Dictionary = slots[i] if i < slots.size() and slots[i] is Dictionary else {}
		var ids := _slot_ids(slot)
		if ids.is_empty():
			var hand := _free_hand(i)
			ids.append(hand)
			for id: String in Weapons.wieldable():
				if id != hand:
					ids.append(id)
			for id: String in Weapons.items():
				ids.append(id)
		out.append(ids)
	return out


## Gültige Kennungen eines Trupp-Platzes in seiner Reihenfolge, jede einmal (wie agent.set_loadout)
static func _slot_ids(slot: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for value: Variant in _arr(slot.get("weapons")):
		var id := str(value)
		if Weapons.WEAPONS.has(id) and not out.has(id):
			out.append(id)
	return out


## Waffe in der Hand im freien Spiel (squad.gd: Config.AGENT_WEAPONS[i % Anzahl])
static func _free_hand(slot: int) -> String:
	var list: Array = Config.AGENT_WEAPONS
	return str(list[slot % list.size()]) if not list.is_empty() else ""


static func _hand_of(ids: Array, slot: int, free: bool) -> String:
	if free:
		return _free_hand(slot)
	for value: Variant in ids:
		if not Weapons.is_item(str(value)):
			return str(value)
	return ""


## Waffenkammer des Briefings: {choose, max, all, belt_max, weapons [{id, name, short, item, stats, weight, icon, text}],
## defaults [[ids] x 4] (default_loadouts), free [bool x 4]}. weapons = was angeboten wird: brief.armoury.weapons (leer =
## der ganze Katalog, auch Gürtelausrüstung), dazu IMMER die Vorgaben der Agenten (sonst könnte der Spieler eine
## Vorgabe nicht zurückholen) – bei einem free-Platz nur dessen Waffe in der Hand, nicht der ganze Katalog, sonst hebelte
## eine leere Liste jede Auswahl des Autors aus. Reihenfolge: Waffen von leicht nach schwer, dann Gürtelausrüstung.
## max = Waffen je Agent (Gürtelausrüstung zählt nicht mit, davon höchstens belt_max = Config.MEDIKIT_CARRY_MAX).
## grid = [Spalten, Zeilen] des GRÖSSTEN Inventars (Inventory.COLS/ROWS, Brust-Stufe 3) – die zweite Grenze neben max: Was
## nicht hineinpasst, nimmt die Waffenkammer gar nicht erst an (briefing_screen._toggle_weapon, clean_loadout). Das Raster
## des einzelnen Agenten hängt an seiner Brust-Stufe im Profil und steht deshalb nicht hier – das Briefing rechnet es je Platz.
static func armoury(data: Dictionary) -> Dictionary:
	var brief := _brief(data)
	var arm := _dict(brief.get("armoury"))
	var listed: Array = _arr(arm.get("weapons"))
	# Nur eine LEERE Liste heißt "alles"; unbekannte Kennungen werden übersprungen, die Liste bleibt aber eine
	# Beschränkung (lauter unbekannte = nur die Vorgaben der Agenten, nicht der ganze Katalog).
	var all := listed.is_empty()
	var offered := {}
	for value: Variant in listed:
		if Weapons.WEAPONS.has(str(value)):
			offered[str(value)] = true
	if all:
		for id: String in Weapons.ordered():
			offered[id] = true
	var defaults := default_loadouts(data)
	var free: Array[bool] = []
	var slots := _arr(data.get("squad"))
	for i in 4:
		var slot: Dictionary = slots[i] if i < slots.size() and slots[i] is Dictionary else {}
		var is_free := _slot_ids(slot).is_empty()
		free.append(is_free)
		if is_free:
			offered[_free_hand(i)] = true
		else:
			for id: Variant in defaults[i]:
				offered[str(id)] = true
	var weapons: Array = []
	for id: String in Weapons.wieldable() + Weapons.items():
		if not offered.has(id):
			continue
		weapons.append({"id": id, "name": Weapons.display_name(id), "short": Weapons.short_name(id),
			"item": Weapons.is_item(id), "stats": stat_line(id), "weight": float(Weapons.WEAPONS[id].get("weight", 0.0)),
			"icon": Weapons.icon_path(id), "text": Weapons.description(id)})
	return {"choose": bool(arm.get("choose", true)), "max": clampi(int(arm.get("max", MissionData.ARMOURY_MAX)), 1,
		MissionData.ARMOURY_MAX_LIMIT), "all": all, "belt_max": Config.MEDIKIT_CARRY_MAX, "weapons": weapons,
		"defaults": defaults, "free": free, "grid": [Inventory.COLS, Inventory.ROWS]}


## Eine Ausrüstung auf das stutzen, was die Waffenkammer (armoury() / summary.armoury) erlaubt: nur angebotene Kennungen,
## jede einmal, Reihenfolge bleibt (die erste Waffe ist die in der Hand); höchstens max Waffen, Gürtelausrüstung
## extra bis belt_max. Für EIGENE Ausrüstungen (gemerkte aus user://loadout.cfg, "SAME FOR ALL") – die Vorgaben der
## Mission (defaults) gehen unverändert durch, auch ein free-Platz mit dem ganzen Katalog.
## Zuletzt das INVENTAR (fit_to_grid): Eine gemerkte Ausrüstung aus der Zeit vor dem Raster (max bis 10 Waffen) kann mehr
## Felder brauchen als das Raster des Agenten (grid, nach seiner Brust-Stufe) – die hinteren Stücke bleiben dann im Lager, die
## Waffe in der Hand bleibt immer.
static func clean_loadout(ids: Array, armoury_info: Dictionary, grid := Inventory.FULL) -> Array:
	var offered := {}
	for entry: Variant in _arr(armoury_info.get("weapons")):
		if entry is Dictionary:
			offered[str((entry as Dictionary).get("id", ""))] = true
	var cap := clampi(int(armoury_info.get("max", MissionData.ARMOURY_MAX)), 1, MissionData.ARMOURY_MAX_LIMIT)
	var belt_cap := int(armoury_info.get("belt_max", Config.MEDIKIT_CARRY_MAX))
	var out: Array = []
	var weapons := 0
	var belt := 0
	for value: Variant in ids:
		var id := str(value)
		if not offered.has(id) or out.has(id):
			continue
		if Weapons.is_item(id):
			if belt >= belt_cap:
				continue
			belt += 1
		else:
			if weapons >= cap:
				continue
			weapons += 1
		out.append(id)
	return fit_to_grid(out, grid)


## Eine Ausrüstung auf das Inventar-Raster stutzen (Nutzer 2026-10-12: „Waffen haben eine gewisse Größe“): Stück für Stück
## in IHRER Reihenfolge – was sich mit den schon behaltenen nicht mehr einräumen lässt, bleibt draußen. So fällt immer ein
## HINTERES Stück weg, nie die Waffe in der Hand (die erste). Die Rechnung selbst steht EINMAL in Inventory.fit_in_order –
## agent.set_loadout stutzt genauso, die Prüfung im Editor (mission_data) meldet dieselben Stücke. Gürtelausrüstung liegt
## nicht im Raster und bleibt; doppelte Kennungen fallen weg. grid = Raster des Agenten (Brust-Stufe, Inventory.grid_for).
static func fit_to_grid(ids: Array, grid := Inventory.FULL) -> Array:
	var kept: Array = Inventory.fit_in_order(ids, grid)["kept"]
	return kept.duplicate()


## INVENTAR einer Ausrüstung (Nutzer 2026-10-12: „statt Geld unten wie im Bild zeige das Gewicht an“) – für die Zeile
## „GRID 18/32 · 9.5 KG“ der Briefing-Karten und „INVENTORY …“ im Editor, eingeräumt in grid (Raster des Agenten nach seiner
## Brust-Stufe, Inventory.grid_for – ohne Angabe das größte):
##   {"used": belegte Felder, "cells": Spalten x Zeilen, "weight": kg, "fits": alles passt, "overflow": [ids ohne Platz],
##    "grid": das Raster}
## Eingeräumt wie agent.set_loadout (erst Inventory.fit_in_order in der Reihenfolge der Liste, dann Inventory.pack) – overflow
## sind genau die Stücke, die im Spiel liegen blieben. Gewicht wie agent.carried_weight: Rasterstücke einzeln (was nicht passt,
## trägt er nicht), am Gürtel jede Ladung – eine Kennung in der Liste heißt volle Ladungen (WeaponStats.full_ammo, so startet
## der Agent, gedeckelt bei Config.MEDIKIT_CARRY_MAX). charges: Ladungen je Gürtelstück, wo sie nicht voll sind (mitgebrachtes
## Kit, carry_kit.belt) – sonst volle.
static func kit_info(ids: Array, grid := Inventory.FULL, charges: Dictionary = {}) -> Dictionary:
	var fit := Inventory.fit_in_order(ids, grid)
	var placed: Dictionary = Inventory.pack(fit["kept"], grid)["placed"]
	var overflow: Array = fit["dropped"]
	var cells := {}
	var weight := 0.0
	for id: String in placed:
		cells[id] = {"at": placed[id], "size": Inventory.size_of(id)}
		weight += Inventory.weight_of(id)
	var belt := {}
	for value: Variant in ids:
		var id := str(value)
		if Weapons.is_item(id) and not belt.has(id):
			belt[id] = true
			var count := int(charges[id]) if charges.has(id) else WeaponStats.full_ammo(id)
			weight += Inventory.weight_of(id) * float(clampi(count, 0, Config.MEDIKIT_CARRY_MAX))
	return {"used": Inventory.used_cells(cells), "cells": grid.x * grid.y, "weight": weight,
		"fits": overflow.is_empty(), "overflow": overflow, "grid": grid}


## Zahlen der Inventar-Zeile: "18/32 · 9.5 KG" (Vorsatz wie "GRID " setzt der Aufrufer)
static func kit_numbers(info: Dictionary) -> String:
	return "%d/%d · %.1f KG" % [int(info.get("used", 0)), int(info.get("cells", Inventory.COLS * Inventory.ROWS)),
		float(info.get("weight", 0.0))]


## Was ein Platz mit LEERER Missionsliste ("alles wie im freien Spiel") im Spiel wirklich trägt, seit es das Raster gibt
## (agent.ensure_inventory): die Waffe in der Hand, dann die übrigen von leicht nach schwer, solange sie passen, dazu die
## Gürtelausrüstung. Nur für die Anzeige (Inventar-Zeile der FULL-ARSENAL-Karte) – die Mission bleibt eine leere Liste.
## Eingeräumt mit DERSELBEN Rechnung wie im Spiel (Inventory.catalog_fill), nicht mit fit_to_grid: Das packt die großen
## zuerst und behielt am Minigun-Platz die Repulsor Rifle, die der Agent im Einsatz gar nicht hat (76 statt 71 Felder).
## Gemerkt je Handwaffe und Raster (_free_kits): Die Karten werden bei jedem Klick der Waffenkammer neu gebaut, der Katalog
## ändert sich zur Laufzeit nicht. grid = Raster des Agenten (Brust-Stufe) – im Spiel füllt squad.spawn das Kit nach den Mods
## genau so (agent.refit_inventory).
static func free_kit(slot: int, grid := Inventory.FULL) -> Array:
	var hand := _free_hand(slot)
	var key := "%s@%dx%d" % [hand, grid.x, grid.y]
	if not _free_kits.has(key):
		var placed := Inventory.catalog_fill(hand, {}, grid)
		var ids: Array = [hand] if placed.has(hand) else []
		for id: String in Weapons.wieldable():
			if id != hand and placed.has(id):
				ids.append(id)
		for id: String in Weapons.items():
			ids.append(id)
		_free_kits[key] = ids
	return (_free_kits[key] as Array).duplicate()


# ==============================================================================
#  MITGEBRACHTES KIT (Kampagne)
# ==============================================================================

## Startausrüstung aus dem, was ein Agent nach einem Sieg heimtrug (Nutzer 2026-10-12: „… die erbeuteten Waffen ins Menü
## übernommen, so dass man das nächste Level der Kampagne damit startet“). carry = Profil agents[slot].carry
## ({"weapons": [ids, die in der Hand zuerst], "belt": {id: Ladungen}, "from": Missionstitel} – mission_runner schreibt es
## beim Sieg, Profiles.carry liest es). Ergebnis:
##   {"ids": [Waffen, dann Gürtelstücke – so wie das Briefing Ausrüstungen führt], "belt": {id: Ladungen 1..MEDIKIT_CARRY_MAX},
##    "from": Text, "dropped": [Waffen ohne Platz im Raster]}
## NICHT gestutzt auf Angebot oder max der Waffenkammer – verdient ist verdient –, nur auf das Raster des Agenten (grid,
## Brust-Stufe) mit derselben Rechnung wie agent.set_loadout (Inventory.fit_in_order: hintere Stücke fallen weg, nie die Hand).
## Unbekannte und doppelte Kennungen fallen weg, Gürtelstücke ohne Ladung auch. Ein Kit OHNE Waffe gilt als keins ("ids"
## leer): Wer nur ein leeres Medikit heimbrachte, soll nicht mit leeren Händen starten – dann gilt die übliche Ausrüstung.
static func carry_kit(carry: Variant, grid := Inventory.FULL) -> Dictionary:
	var out := {"ids": [], "belt": {}, "from": "", "dropped": []}
	if not (carry is Dictionary):
		return out
	var raw: Dictionary = carry
	var weapons: Array = []
	for value: Variant in _arr(raw.get("weapons")):
		var id := str(value)
		if Weapons.WEAPONS.has(id) and not Weapons.is_item(id) and not weapons.has(id):
			weapons.append(id)
	if weapons.is_empty():
		return out
	var fit := Inventory.fit_in_order(weapons, grid)
	var ids: Array = []
	for value: Variant in (fit["kept"] as Array):
		ids.append(str(value))
	var belt := {}
	var belt_raw := _dict(raw.get("belt"))
	# Reihenfolge des Katalogs (Medikit vor Auto Medikit), nicht die der Datei
	for id: String in Weapons.items():
		if belt_raw.has(id):
			var count := _charges(belt_raw[id])
			if count > 0:
				belt[id] = count
				ids.append(id)
	var dropped: Array = []
	for value: Variant in (fit["dropped"] as Array):
		dropped.append(str(value))
	out["ids"] = ids
	out["belt"] = belt
	out["from"] = str(raw.get("from", "")).strip_edges()
	out["dropped"] = dropped
	return out


## Marke für die Ausrüstungsliste: "charges:medikit:2" (siehe CHARGES_TAG)
static func charges_token(id: String, charges: int) -> String:
	return "%s%s:%d" % [CHARGES_TAG, id, clampi(charges, 0, Config.MEDIKIT_CARRY_MAX)]


## Ladungen aus einer Ausrüstungsliste lesen: {id: Ladungen 0..MEDIKIT_CARRY_MAX}, {} = keine Marke (alles wie bisher: volle
## Ladungen). Nur Gürtelstücke; alles andere in der Liste wird übergangen. mission_runner._place_squad setzt damit nach
## agent.set_loadout agent.ammo[id] – nur für Stücke, die der Agent dann auch trägt.
static func belt_charges(ids: Variant) -> Dictionary:
	var out := {}
	for value: Variant in _arr(ids):
		var text := str(value)
		if not text.begins_with(CHARGES_TAG):
			continue
		var parts := text.trim_prefix(CHARGES_TAG).rsplit(":", true, 1)
		if parts.size() != 2 or not parts[1].is_valid_int():
			continue
		var id := parts[0]
		if Weapons.WEAPONS.has(id) and Weapons.is_item(id):
			out[id] = clampi(parts[1].to_int(), 0, Config.MEDIKIT_CARRY_MAX)
	return out


## Ganze Ladungszahl aus einem Profilfeld (JSON liefert float, von Hand vielleicht Text), 0..MEDIKIT_CARRY_MAX
static func _charges(value: Variant) -> int:
	var count := 0
	if value is int or value is float:
		count = int(value) if is_finite(float(value)) else 0
	elif value is String and (value as String).strip_edges().is_valid_int():
		count = (value as String).strip_edges().to_int()
	return clampi(count, 0, Config.MEDIKIT_CARRY_MAX)


# ==============================================================================
#  MISSIONSGERÄT (Menü-Prüfung 2026-11-16)
# ==============================================================================

## Was die Mission an Gerät VERLANGT (Menü-Prüfung 2026-11-16: ab der zweiten Kampagnenmission startete das Briefing mit dem
## mitgebrachten Kit – ohne Persuadertron war ein Bekehr-Ziel nicht zu gewinnen, und nichts wies darauf hin):
## "" = nichts, GEAR_PERSUADE = ein Ziel oder eine Regel wartet auf „persuaded“, GEAR_HARD = die Figur dazu hat eine harte
## Rolle (Config.HARD_ROLES: Polizei, Miliz, fremde Agenten, Zeloten, Priester – nur der Persuadertron 2 bekehrt sie,
## combat.gd). Bedingungen mit "not" zählen nicht (dort soll gerade NICHT bekehrt werden), Niederlagen (fail) auch nicht.
static func mission_gear(data: Dictionary) -> String:
	var roles := {}
	for unit: Variant in _arr(data.get("units")):
		if unit is Dictionary:
			roles[str((unit as Dictionary).get("id", ""))] = str((unit as Dictionary).get("role", ""))
	# Begleitungen verlangen oft nur die Ankunft der Figur, ohne PERSUADED-Ziel.
	var escort := str(data.get("brief", {}).get("armoury", {}).get("escort_gear", ""))
	var need := escort if escort in [GEAR_PERSUADE, GEAR_HARD] else ""
	if need == GEAR_HARD:
		return need
	for list_key: String in ["objectives", "rules"]:
		for entry: Variant in _arr(data.get(list_key)):
			if not (entry is Dictionary):
				continue
			for cond: Variant in _arr((entry as Dictionary).get("when")):
				if not (cond is Dictionary):
					continue
				var c: Dictionary = cond
				if str(c.get("if", "")) != MissionData.COND_PERSUADED or bool(c.get("not", false)):
					continue
				if str(roles.get(str(c.get("unit", "")), "")) in Config.HARD_ROLES:
					return GEAR_HARD
				need = GEAR_PERSUADE
	return need


## Trägt diese Liste das verlangte Gerät? Der Persuadertron 2 kann alles, was der einfache kann.
static func carries_gear(gear: String, ids: Array) -> bool:
	if gear == "":
		return true
	for value: Variant in ids:
		var id := str(value)
		if id == gear or (gear == GEAR_PERSUADE and id == GEAR_HARD):
			return true
	return false


## Kurze Wertezeile einer Waffe aus weapon_stats.gd ("DMG 7 · RANGE 22 M · AMMO 180"). Nur, was die Tabelle hergibt –
## Geräte für den Nahkontakt sagen das statt einer Reichweite, Medikits ihre Heilung und Ladungen.
static func stat_line(weapon_id: String) -> String:
	var s: Dictionary = WeaponStats.STATS.get(weapon_id, {})
	if s.is_empty():
		return ""
	var parts := PackedStringArray()
	var kind := str(s.get("kind", ""))
	var damage := float(s.get("damage", 0.0))
	var reach := float(s.get("range", 0.0))
	var radius := float(s.get("radius", 0.0))
	var ammo := int(s.get("ammo", 0))
	match kind:
		"heal":
			parts.append("HEALS %d" % int(damage))
			parts.append("%d CHARGES" % ammo)
			if bool(s.get("passive", false)):
				parts.append("AUTOMATIC")
			return " · ".join(parts)
		"shove":
			parts.append("NO DAMAGE")
		"persuade", "disguise", "dissolve":
			parts.append("CLOSE CONTACT")
			if bool(s.get("concealed", false)):
				parts.append("UNDETECTABLE")
		"timebubble":
			# Chromotap (time_bubbles.gd, 2026-10-19): kein Sprengradius, sondern eine Blase aus Zeitlupe
			parts.append("TIME BUBBLE %s M · %s S" % [_num(radius), _num(float(s.get("duration", 0.0)))])
			radius = 0.0
		_:
			if damage > 0.0:
				parts.append("DMG %s%s" % [_num(damage), "/S" if kind in ["lance", "flame"] else ""])
	if radius > 0.0:
		parts.append("BLAST %s M" % _num(radius))
	if reach > 0.0 and not (kind in ["persuade", "disguise", "dissolve"]):
		parts.append("RANGE %s M" % _num(reach))
	if bool(s.get("silent", false)):
		parts.append("SILENT")
	if kind == "remote":
		parts.append("REMOTE FUSE")   # Remote Explosive (2026-10-19, remote_bombs.gd): anheften, Rechtsklick zündet
	if ammo > 0:
		parts.append("AMMO %d" % ammo)
	return " · ".join(parts)


static func _num(value: float) -> String:
	return str(int(roundf(value))) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.1))


# ==============================================================================
#  INTEL-SEITEN UND DOSSIERS
# ==============================================================================

## INTEL-Seiten mit Inhalt (Text, Bild oder Ton – oder wenigstens einer eigenen Überschrift), als Kopien
static func _pages(brief: Dictionary) -> Array:
	var out: Array = []
	for value: Variant in _arr(brief.get("pages")):
		if not (value is Dictionary):
			continue
		var page: Dictionary = value
		var title := str(page.get("title", "")).strip_edges()
		var filled := false
		for key: String in ["text", "image", "audio"]:
			if str(page.get(key, "")).strip_edges() != "":
				filled = true
		if filled or (title != "" and title != MissionData.BRIEF_PAGE_TITLE):
			out.append(page.duplicate(true))
	return out


## Dossiers: die des Autors (Titel leer = automatisch), dann AUTOMATISCHE für jedes Ding eines Ziels, das noch keins
## hat (auto = true, Text = die Ziele, die es nennen). Jedes mit kind, facts (thing_facts), num (erstes Ziel, das das
## Ding nennt, 0 = keins) und pos/has_pos (Lage auf der Karte).
static func _dossiers(data: Dictionary, brief: Dictionary, goals: Array) -> Array:
	var out: Array = []
	var covered := {}
	var nums := _goal_numbers(goals)
	for value: Variant in _arr(brief.get("dossiers")):
		if not (value is Dictionary):
			continue
		var dossier: Dictionary = value
		var thing := str(dossier.get("thing", ""))
		var title := str(dossier.get("title", "")).strip_edges()
		if title == "":
			title = thing_title(data, thing) if thing != "" else "DOSSIER"
		var entry := {"id": str(dossier.get("id", "")), "thing": thing, "kind": MissionData.thing_kind(data, thing),
			"title": title, "text": str(dossier.get("text", "")), "image": str(dossier.get("image", "")), "auto": false,
			"facts": thing_facts(data, thing), "num": int((nums.get(thing, [0]) as Array)[0])}
		_put_pos(data, thing, entry)
		out.append(entry)
		if thing != "":
			covered[thing] = true
	for goal: Dictionary in goals:
		for thing: String in goal["things"]:
			if covered.has(thing):
				continue
			covered[thing] = true
			var lines := PackedStringArray()
			for other: Dictionary in goals:
				if (other["things"] as Array).has(thing):
					lines.append("Objective #%d: %s" % [int(other["num"]), str(other["text"])])
			var entry := {"id": AUTO_DOSSIER_PREFIX + thing, "thing": thing, "kind": MissionData.thing_kind(data, thing),
				"title": thing_title(data, thing), "text": "\n".join(lines), "image": "", "auto": true,
				"facts": thing_facts(data, thing), "num": int(goal["num"])}
			_put_pos(data, thing, entry)
			out.append(entry)
	return out


## Ding -> Nummern der Ziele, die es nennen (aufsteigend)
static func _goal_numbers(goals: Array) -> Dictionary:
	var out := {}
	for goal: Dictionary in goals:
		for thing: String in goal["things"]:
			if not out.has(thing):
				out[thing] = []
			(out[thing] as Array).append(int(goal["num"]))
	return out


static func _put_pos(data: Dictionary, thing: String, entry: Dictionary) -> void:
	var found := MissionData.find_thing(data, thing)
	entry["has_pos"] = not found.is_empty()
	var pos := MissionData.v3(found.get("pos"))
	entry["pos"] = Vector2(pos.x, pos.z)


## Überschrift eines Dossiers über ein Ding: "MILITIA C3D8", "MILITIA SPIDER 3F9A", Zonenname, "LONG RANGE RIFLE 8C2F",
## Katalogname des Objekts, Sorte des Props. Unbekannt (gelöscht) = "TARGET <Kennung>".
static func thing_title(data: Dictionary, thing_id: String) -> String:
	var kind := MissionData.thing_kind(data, thing_id)
	var entry := MissionData.find_thing(data, thing_id)
	match kind:
		"unit":
			if MissionData.is_spider(entry):
				return "MILITIA SPIDER " + thing_id
			if MissionData.is_police_vehicle(entry):
				return "%s %s" % [MissionData.vehicle_name(entry), thing_id]
			return "%s %s" % [_role_word(str(entry.get("role", ""))), thing_id]
		"zone":
			return str(entry.get("name", thing_id)).to_upper()
		"item":
			return "%s %s" % [MissionData.item_name(str(entry.get("weapon", ""))).to_upper(), thing_id]
		"object":
			var name := _object_name(str(entry.get("asset", "")))
			return "%s %s" % [name if name != "" else "OBJECT", thing_id]
		"prop":
			var sort := str(entry.get("kind", "")).replace("_", " ").strip_edges()
			return "%s %s" % [sort.to_upper() if sort != "" else "PROP", thing_id]
	return "TARGET " + thing_id


## Katalogname eines Original-Objekts in Großbuchstaben, ohne das Maß in Klammern ("Radioactive storage tank (5x5x3 m)"
## -> "RADIOACTIVE STORAGE TANK") – die Größe steht als eigener Fakt da. "" ohne Katalogeintrag.
static func _object_name(asset: String) -> String:
	var name := str(SwarsObjects.entry(asset).get("name_en", "")).strip_edges()
	var cut := name.find(" (")
	if cut > 0:
		name = name.left(cut)
	return name.strip_edges().to_upper()


## Die Fakten, die das Spiel jedem Dossier selbst anfügt ("ROLE: MILITIA", "WEAPON: UZI", "HEALTH: 100%" …) – auch der
## Editor zeigt sie als Hinweis unter einem eigenen Dossier. Leer für ein unbekanntes Ding.
static func thing_facts(data: Dictionary, thing_id: String) -> Array[String]:
	var facts: Array[String] = []
	var kind := MissionData.thing_kind(data, thing_id)
	if kind == "":
		return facts
	var entry := MissionData.find_thing(data, thing_id)
	facts.append("ID: " + thing_id)
	match kind:
		"unit":
			var vehicle := MissionData.is_police_vehicle(entry)
			if MissionData.is_spider(entry):
				facts.append("TYPE: MILITIA SPIDER")
				facts.append("WEAPON: 4 × PULSE LASER")
				facts.append("WEAK POINT: TOP")
			elif vehicle:
				# Fahrzeug mit Besatzung, keine Figur (Review 2026-10-21): Art und Besatzung wie in der Objektliste, Bordwaffen
				facts.append("TYPE: " + vehicle_label(entry))
				facts.append("ARMAMENT: " + str(VEHICLE_ARMS.get(MissionData.vehicle_of(entry), "WINDOW GUNS")))
			else:
				facts.append("ROLE: " + _role_word(str(entry.get("role", ""))))
				var weapon := str(entry.get("weapon", ""))
				var armed := Weapons.WEAPONS.has(weapon) and str(entry.get("team", "")) != MissionData.TEAM_CIVILIAN
				facts.append("WEAPON: " + (Weapons.display_name(weapon).to_upper() if armed else "UNARMED"))
			facts.append("%s: %d%%" % ["ARMOUR" if vehicle else "HEALTH", roundi(float(entry.get("health", 1.0)) * 100.0)])
			facts.append("STANCE: " + str(entry.get("team", MissionData.TEAM_HOSTILE)).to_upper())
			var behavior_default: String = MissionData.VEHICLE_PARKED if vehicle else MissionData.BEHAVIOR_GUARD
			facts.append("BEHAVIOUR: " + str(entry.get("behavior", behavior_default)).to_upper())
		"zone":
			facts.append("NAME: " + str(entry.get("name", thing_id)).to_upper())
			facts.append("RADIUS: %s M" % _num(float(entry.get("radius", 6.0))))
		"item":
			var weapon := str(entry.get("weapon", ""))
			if MissionData.is_cargo_item(entry):
				# Missionsgegenstand (cargo.gd): keine Werte – was er ist und dass er zum Auftrag gehört
				facts.append("TYPE: " + MissionData.item_name(weapon).to_upper())
				facts.append("MISSION ITEM")
			else:
				facts.append("WEAPON: " + Weapons.display_name(weapon).to_upper())
				var stats := stat_line(weapon)
				if stats != "":
					facts.append(stats)
		"object":
			var name := _object_name(str(entry.get("asset", "")))
			if name != "":
				facts.append("TYPE: " + name)
			var size := SwarsObjects.size_of(str(entry.get("asset", ""))) * clampf(float(entry.get("scale", 1.0)), 0.05, 20.0)
			if size.length() > 0.0:
				facts.append("SIZE: %s × %s × %s M" % [_num(size.x), _num(size.y), _num(size.z)])
			facts.append("INDESTRUCTIBLE" if bool(entry.get("indestructible", false)) else "DESTRUCTIBLE")
		"prop":
			facts.append("TYPE: " + str(entry.get("kind", "prop")).replace("_", " ").to_upper())
	# Keller heißen BASEMENT n (Levels.label); from_public, falls die Zahl noch die von der Platte ist (-1/-2) – auf internen
	# Werten (normalisierte Mission: Keller 28/29) ändert es nichts. Eine Zone im Keller nennt ihren Ort wie eine im Haus.
	var level := Levels.from_public(int(entry.get("level", 0)))
	if kind != "zone" or level > 0:
		facts.append("LOCATION: " + ("STREET LEVEL" if level == 0 else Levels.label(level)))
	if MissionData.is_scripted(entry):
		facts.append("APPEARS: LATER")
	return facts


# ==============================================================================
#  ORT
# ==============================================================================

## Ort, wenn der Autor keinen schreibt: das Viertel am ersten Ziel (sonst an der Trupp-Mitte) – auf der Rasterstadt
## nach Blockvorgabe der Mission oder dem nächsten Saatpunkt (districts.gd), auf freien Karten aus der gemalten
## Viertelkarte. Bewusst ohne Districts.of_block: das liest die statischen Übermalungen der GERADE gebauten Stadt, die
## im Menü fehlen oder zu einer anderen Mission gehören.
static func _auto_location(data: Dictionary, city: Dictionary, freeform: bool, goals: Array) -> String:
	var spot := Vector2.INF
	for goal: Dictionary in goals:
		for thing: String in goal["things"]:
			var found := MissionData.find_thing(data, thing)
			if not found.is_empty():
				var p := MissionData.v3(found.get("pos"))
				spot = Vector2(p.x, p.z)
				break
		if spot != Vector2.INF:
			break
	if spot == Vector2.INF:
		var sum := Vector2.ZERO
		var n := 0
		for slot: Variant in _arr(data.get("squad")):
			if slot is Dictionary:
				var p := MissionData.v3((slot as Dictionary).get("pos"))
				sum += Vector2(p.x, p.z)
				n += 1
		spot = sum / float(n) if n > 0 else Vector2.ZERO
	var key := ""
	if freeform:
		var layout := _dict(city.get("layout"))
		var dmap = DistrictMap.decode(_dict(layout.get("districts")))
		var cells: PackedByteArray = dmap.cells
		var keys: PackedStringArray = dmap.keys
		var idx := DistrictMap._index(spot.x, spot.y)
		if idx < cells.size() and int(cells[idx]) < keys.size():
			key = keys[int(cells[idx])]
	else:
		var cell := "%d,%d" % [roundi(spot.x / Config.BLOCK_SPACING), roundi(spot.y / Config.BLOCK_SPACING)]
		key = str(_dict(_dict(city.get("blocks")).get(cell)).get("district", ""))
	if not Districts.DISTRICTS.has(key):
		key = _nearest_district(spot, MissionData.CitySize.layout_half_of(data))
	return str(Districts.info(key).get("name", "")).to_upper()


## Viertel mit dem nächsten Saatpunkt (dieselbe Formel wie Districts.of_block ohne Übermalung). half = Rasterhälfte der
## Mission (city_size.gd): In einer kleineren Stadt liegen die Saatpunkte weiter innen.
static func _nearest_district(spot: Vector2, half: int) -> String:
	var gx := roundi(spot.x / Config.BLOCK_SPACING)
	var gz := roundi(spot.y / Config.BLOCK_SPACING)
	var best := "zentrum"
	var best_distance := INF
	var seeds := Districts.seeds_for(half)
	for key: String in Districts.DISTRICTS:
		var seed_block: Vector2i = seeds[key]
		var d := Vector2(gx - seed_block.x, gz - seed_block.y).length_squared()
		if d < best_distance:
			best_distance = d
			best = key
	return best


# ==============================================================================
#  LAGEKARTE
# ==============================================================================

## Lagekarte: {center: Vector2, size (Kantenlänge m), frame: Rect2, grid, spacing, extent, roads [PackedVector2Array],
## road_widths [float], houses [PackedVector2Array], objects [{id, pos, size, yaw, scripted}], zones [{id, pos, radius,
## label, num}], markers [{pos, label, color, kind, num, thing, level, slot}]}.
##   grid = Rasterstadt: Straßen alle spacing (Config.BLOCK_SPACING) Meter bis ±extent zeichnet der Bildschirm selbst
##          (Blockvorgaben bleiben außen vor); freie Karte: roads (Mittellinie Knoten a -> Stützpunkte -> Knoten b) und
##          houses (Grundrisse wie im Spiel, CityModel.house_box).
##   markers: Trupp (kind "squad"), Dinge der Ziele ("target", Zonen "zone", num = Ziel), bekannte Feinde ("enemy" –
##          feindliche Figuren, die von Anfang an da sind, nur bei show.enemies) und die Marker des Autors ("marker").
##   Rahmen: brief.map.auto = Trupp, Ziele, Zonen und Autor-Marker plus MAP_MARGIN, MAP_MIN..MAP_MAX; sonst center/size
##          des Autors.
static func _map(data: Dictionary, brief: Dictionary, city: Dictionary, freeform: bool, goals: Array,
		show_enemies: bool) -> Dictionary:
	var nums := _goal_numbers(goals)
	var markers: Array = []
	var marked := {}
	var focus: Array = []   # [Vector2, Radius] – was der automatische Rahmen fassen muss
	var slots := _arr(data.get("squad"))
	for i in mini(slots.size(), 4):
		if not (slots[i] is Dictionary):
			continue
		var p := MissionData.v3((slots[i] as Dictionary).get("pos"))
		var at := Vector2(p.x, p.z)
		markers.append({"pos": at, "label": Names.agent_id(i + 1), "color": COLOR_SQUAD, "kind": "squad", "num": 0,
			"thing": "", "level": int((slots[i] as Dictionary).get("level", 0)), "slot": i})
		focus.append([at, 0.0])
	for goal: Dictionary in goals:
		for thing: String in goal["things"]:
			if marked.has(thing):
				continue
			var found := MissionData.find_thing(data, thing)
			if found.is_empty():
				continue
			marked[thing] = true
			var kind := MissionData.thing_kind(data, thing)
			var p := MissionData.v3(found.get("pos"))
			var at := Vector2(p.x, p.z)
			var zone := kind == "zone"
			markers.append({"pos": at, "label": str(found.get("name", thing)) if zone else thing,
				"color": COLOR_ZONE if zone else COLOR_TARGET, "kind": "zone" if zone else "target", "num": int(goal["num"]),
				"thing": thing, "level": int(found.get("level", 0)), "slot": -1})
			focus.append([at, float(found.get("radius", 0.0)) if zone else 0.0])
	if show_enemies:
		for value: Variant in _arr(data.get("units")):
			if not (value is Dictionary):
				continue
			var unit: Dictionary = value
			var id := str(unit.get("id", ""))
			if marked.has(id) or str(unit.get("team", "")) != MissionData.TEAM_HOSTILE or MissionData.is_scripted(unit):
				continue
			var p := MissionData.v3(unit.get("pos"))
			markers.append({"pos": Vector2(p.x, p.z), "label": id, "color": COLOR_ENEMY, "kind": "enemy", "num": 0,
				"thing": id, "level": int(unit.get("level", 0)), "slot": -1})
	for value: Variant in _arr(brief.get("markers")):
		if not (value is Dictionary):
			continue
		var marker: Dictionary = value
		var thing := str(marker.get("thing", ""))
		var found := MissionData.find_thing(data, thing) if thing != "" else {}
		var p := MissionData.v3(found.get("pos")) if not found.is_empty() else MissionData.v3(marker.get("pos"))
		var at := Vector2(p.x, p.z)
		var label := str(marker.get("label", "")).strip_edges()
		markers.append({"pos": at, "label": label if label != "" else thing, "color": str(marker.get("color",
			MissionData.MARKER_COLORS[0])), "kind": "marker", "num": int((nums.get(thing, [0]) as Array)[0]),
			"thing": thing, "level": int(found.get("level", 0)), "slot": -1, "id": str(marker.get("id", ""))})
		focus.append([at, 0.0])
	var zones: Array = []
	for value: Variant in _arr(data.get("zones")):
		if not (value is Dictionary):
			continue
		var zone: Dictionary = value
		var p := MissionData.v3(zone.get("pos"))
		var id := str(zone.get("id", ""))
		var radius := float(zone.get("radius", 6.0))
		zones.append({"id": id, "pos": Vector2(p.x, p.z), "radius": radius, "label": str(zone.get("name", id)),
			"num": int((nums.get(id, [0]) as Array)[0])})
		focus.append([Vector2(p.x, p.z), radius])
	var map_cfg := _dict(brief.get("map"))
	var center := Vector2.ZERO
	var size := MissionData.BRIEF_MAP_SIZE
	if bool(map_cfg.get("auto", true)):
		var box := Rect2()
		var has := false
		for pair: Array in focus:
			var at: Vector2 = pair[0]
			var r := maxf(float(pair[1]), 0.0)
			var rect := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
			box = box.merge(rect) if has else rect
			has = true
		if has:
			box = box.grow(MAP_MARGIN)
			# auf 10 cm gerundet: der Editor zeigt die Werte an (CENTER FROM VIEW / SIZE übernehmen den Rahmen)
			center = box.get_center().snapped(Vector2(0.1, 0.1))
			size = snappedf(clampf(maxf(box.size.x, box.size.y), MAP_MIN, MAP_MAX), 0.1)
	else:
		var c: Array = _arr(map_cfg.get("center"))
		center = Vector2(float(c[0]), float(c[1])) if c.size() >= 2 else Vector2.ZERO
		size = clampf(float(map_cfg.get("size", MissionData.BRIEF_MAP_SIZE)), MissionData.BRIEF_MAP_MIN,
			MissionData.BRIEF_MAP_MAX)
	var out := {"center": center, "size": size, "frame": Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)),
		# extent: die Stadt der MISSION (city.size_blocks) – das Menü zeichnet die Karte, bevor eine Stadt steht
		"grid": not freeform, "spacing": Config.BLOCK_SPACING,
		"extent": minf(Config.city_size(), MissionData.CitySize.edge_of(data)) * 0.5,
		"roads": [], "road_widths": [], "houses": [], "objects": _objects(city), "zones": zones, "markers": markers}
	if freeform:
		_layout_lines(_dict(city.get("layout")), out)
	return out


## Straßen und Häuser der freien Karte in die Karte schreiben (roads, road_widths, houses, extent)
static func _layout_lines(layout: Dictionary, out: Dictionary) -> void:
	var nodes := {}
	for value: Variant in _arr(layout.get("nodes")):
		if value is Dictionary:
			nodes[str((value as Dictionary).get("id", ""))] = _v2((value as Dictionary).get("p"))
	var roads: Array = out["roads"]
	var widths: Array = out["road_widths"]
	for value: Variant in _arr(layout.get("roads")):
		if not (value is Dictionary):
			continue
		var road: Dictionary = value
		var a := str(road.get("a", ""))
		var b := str(road.get("b", ""))
		if not nodes.has(a) or not nodes.has(b):
			continue   # wie CityModel._load: eine Straße ohne ihre Knoten gibt es im Spiel nicht
		var line := PackedVector2Array([nodes[a]])
		for pt: Variant in _arr(road.get("pts")):
			line.append(_v2(pt))
		line.append(nodes[b])
		roads.append(line)
		widths.append(float(road.get("w", 6.0)))
	var houses: Array = out["houses"]
	for value: Variant in _arr(layout.get("houses")):
		if not (value is Dictionary):
			continue
		var rect := CityModel.house_box(value)
		houses.append(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]))
	var map_info := _dict(layout.get("map"))
	out["extent"] = float(map_info.get("size", CityModel.MAP_SIZE)) * 0.5


## Original-Objekte der Mission als Grundflächen (Katalogmaß x Maßstab, gedreht um yaw Grad)
static func _objects(city: Dictionary) -> Array:
	var out: Array = []
	for value: Variant in _arr(city.get("objects")):
		if not (value is Dictionary):
			continue
		var obj: Dictionary = value
		var p := MissionData.v3(obj.get("pos"))
		var scale := clampf(float(obj.get("scale", 1.0)), 0.05, 20.0)
		var size := SwarsObjects.size_of(str(obj.get("asset", "")))
		var foot := Vector2(size.x, size.z) * scale
		if foot.x <= 0.0 or foot.y <= 0.0:
			foot = Vector2(OBJECT_FALLBACK, OBJECT_FALLBACK)
		out.append({"id": str(obj.get("id", "")), "pos": Vector2(p.x, p.z), "size": foot,
			"yaw": float(obj.get("yaw", 0.0)), "scripted": MissionData.is_scripted(obj)})
	return out


# ==============================================================================
#  HILFEN
# ==============================================================================

static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _arr(value: Variant) -> Array:
	return value if value is Array else []


static func _v2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
