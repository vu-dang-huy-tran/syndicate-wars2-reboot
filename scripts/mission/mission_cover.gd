extends Node
## mission_cover.gd – DECKUNG DER AGENTEN für die Bedingung COVER BLOWN (MissionData.COND_COVER_BLOWN, Nutzerwunsch
## 2026-10-06: „Sobald ein Agent auffällt, geht die Mission verloren – oder ein Tor fährt runter und Truppen kommen“).
## Kind des mission_runner wie mission_penalties.gd; entsteht NUR, wenn die Mission die Bedingung irgendwo benutzt
## (MissionData.uses_condition) – freies Spiel und alle anderen Missionen haben weder Verbindungen noch Abfragen.
##
## AUFGEFLOGEN heißt: Der Agent ist UNGETARNT und eine andere Seite JAGT ihn. Ein Agent mit Clone Shield fliegt nie auf –
## sein Schutz fällt erst mit einem feindlichen Treffer (combat.break_disguise), danach zählt die Jagd wie bei jedem.
## Gejagt (gelesen, nichts geschrieben, kein Würfel):
##   - Fußkämpfer und Streifenwagen mit dem Agenten als Ziel oder im Groll (npc_combat.hunters_of_squad – ohne Gefolge;
##     Figuren der Mission tragen zusätzlich "mission")
##   - Polizeidrohnen: hunt oder provoked (NICHT target – das ist auch das Scan-Ziel) -> "police"
##   - Spinnen: hunt, targets oder provoked -> "militia" (+ "mission" bei einer Missionsspinne)
##   - Jagdtrupps der Zentralen (faction_squads.hunting_factions)
##   - notoriety-Stufe 2+ (GESUCHT) -> "police" – nur, wenn die Mission Polizei hat (world.police)
## ZUSTAND je Platz: bleibt gesetzt (auch für einen toten Agenten), bis der Agent sich neu tarnt; weitere Fraktionen kommen
## still dazu, damit "by police" auch später noch wahr werden kann. Neu getarnt = Zustand weg (EVERY TIME feuert erneut).
## TAKT: update() im Regeltakt des Runners (nach _update_alarm), erst nach begin(). SOFORT (ohne auf den Takt zu warten):
## combat.disguise_broken und person_hurt/person_killed mit einem Agenten als Opfer – auch der tödliche Treffer eines
## Jägers zählt (any_agent).

signal cover_blown(agent, by: Dictionary)

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")

## Ab dieser notoriety-Stufe jagt die Polizei (GESUCHT)
const WANTED_STAGE := 2
const BANNER_COLOR := Color(1.0, 0.3, 0.2)

var _runner                       # mission_runner.gd
var _main
var _agents: Array = []           # Agenten nach Platz (untypisiert: nie Array[Agent].has() mit fremden Knoten)
var _slot_of := {}                # Instanz-ID -> Platz 0..3
var _blown: Array[bool] = []
var _by: Array[Dictionary] = []   # je Platz: Fraktionsschlüssel -> true (seit dem Auffliegen)
var _found := {}                  # Sammelbecken je Prüfung (wiederverwendet)
var _police := true               # world.police der Mission: ohne Polizei jagt GESUCHT niemanden


func _init() -> void:
	name = "MissionCover"


func setup(p_runner, p_main) -> void:
	_runner = p_runner
	_main = p_main
	var data: Variant = _runner.get("data") if _runner != null else null
	if data is Dictionary:
		var world: Variant = (data as Dictionary).get("world", {})
		if world is Dictionary:
			_police = bool((world as Dictionary).get("police", true))
	var squad = _main.get("squad") if _main != null else null
	if squad != null:
		# Multiplayer Stufe 4 (2026-11-18), Regel A9: im Koop ALLE Agenten aller Koop-Trupps (runner._team_agents, Trupp 1 zuerst –
		# agent_N bleibt Platz N des Trupps 1 = Host); im Einzelspieler und VERSUS genau main.squad.agents
		var list: Array = squad.agents
		if _runner != null and _runner.has_method("_team_agents"):
			list = _runner.call("_team_agents")
		for agent in list:
			_slot_of[agent.get_instance_id()] = _agents.size()
			_agents.append(agent)
			_blown.append(false)
			_by.append({})
	var combat = _main.get("combat") if _main != null else null
	if combat != null:
		_link(combat, "disguise_broken", _on_disguise_broken)
		_link(combat, "person_hurt", _on_hit)
		_link(combat, "person_killed", _on_hit)


## Regeltakt (mission_runner._evaluate): jeden lebenden Agenten prüfen.
func update() -> void:
	if not _active():
		return
	var hunters := _hunters()
	for i in _agents.size():
		_scan(i, hunters)


## COVER BLOWN wahr? who: any_agent (irgendein Platz, auch ein toter Agent) | all_agents (alle LEBENDEN, mindestens
## einer) | agent_N (dieser Platz). by: "any"/"" = egal wer, sonst eine der gesammelten Seiten.
func blown(who: String, by: String) -> bool:
	var slot := MissionData.agent_slot(who)
	if slot >= 0:
		return _matches(slot, by)
	if who == MissionData.WHO_ANY_AGENT:
		for i in _agents.size():
			if _matches(i, by):
				return true
		return false
	if who == MissionData.WHO_ALL_AGENTS:
		var living := 0
		for i in _agents.size():
			var agent = _agents[i]
			if agent == null or not is_instance_valid(agent) or agent.is_dead:
				continue
			living += 1
			if not _matches(i, by):
				return false
		return living > 0
	return false


## Ist der Agent auf Platz i gerade aufgeflogen (egal durch wen)? Für Anzeigen.
func is_blown(i: int) -> bool:
	return i >= 0 and i < _blown.size() and _blown[i]


func _matches(i: int, by: String) -> bool:
	if i < 0 or i >= _blown.size() or not _blown[i]:
		return false
	return by == "" or by == "any" or _by[i].has(by)


func _active() -> bool:
	return _runner != null and bool(_runner.started) and not bool(_runner.ended)


## Wer jagt wen (npc_combat, ein Durchlauf): {agent: {fraktion: true}}. Ohne den Helfer: niemand (Fußkämpfer zählen dann
## nur über den Sofortpfad).
func _hunters() -> Dictionary:
	var npc = _main.get("npc_combat") if _main != null else null
	if npc != null and npc.has_method("hunters_of_squad"):
		var out: Dictionary = npc.hunters_of_squad()
		return out
	return {}


## Platz i prüfen: getarnt -> Zustand weg; sonst alle Jäger sammeln und ggf. auffliegen lassen.
func _scan(i: int, hunters: Dictionary) -> void:
	var agent = _agents[i]
	if agent == null or not is_instance_valid(agent) or agent.is_dead:
		return   # ein toter Agent behält seinen Zustand (any_agent zählt ihn)
	if float(agent.disguise_time) > 0.0:
		if _blown[i]:
			_blown[i] = false
			_by[i] = {}
		return
	_found.clear()
	var keys: Variant = hunters.get(agent)
	if keys is Dictionary:
		for key: Variant in keys:
			_found[str(key)] = true
	var notoriety = _main.get("notoriety")
	if _police and notoriety != null and int(notoriety.stage(agent)) >= WANTED_STAGE:
		_found["police"] = true
	var drones = _main.get("police_drones")
	if drones != null:
		for d in drones.drones:
			if (d.hunt == agent or d.provoked.has(agent)) and drones.alive(d):
				_found["police"] = true
				break
	var spiders = _main.get("spiders")
	if spiders != null:
		for s in spiders.spiders:
			if (s.hunt == agent or s.targets.has(agent) or s.provoked.has(agent)) and spiders.alive(s):
				_found["militia"] = true
				if is_instance_valid(s.node) and s.node.has_meta("mission_unit"):
					_found["mission"] = true
	var squads = _main.get("faction_squads")
	if squads != null and squads.has_method("hunting_factions"):
		for key: Variant in squads.hunting_factions(agent):
			_found[str(key)] = true
	if not _found.is_empty():
		_blow(i, _found)


## Auffliegen (bzw. weitere Seiten still dazunehmen). Beim ersten Mal: Banner, Signal, Regeln gleich prüfen.
func _blow(i: int, by: Dictionary) -> void:
	for key: Variant in by:
		_by[i][str(key)] = true
	if _blown[i]:
		return
	_blown[i] = true
	var hud = _main.get("hud")
	if hud != null and hud.get("notoriety_banner") != null:
		# Multiplayer Stufe 3 (2026-11-18): nur der Besitzer dieses Agenten sieht es (notoriety_banner.post_for)
		var number := i + 1
		if i >= Config.SQUAD_SIZE and is_instance_valid(_agents[i]):
			number = int(_agents[i].number)   # Multiplayer Stufe 4 (2026-11-18): Koop-Trupp 2 – Platz in SEINEM Trupp
		hud.notoriety_banner.post_for(_agents[i], "AGENT %d: COVER BLOWN" % number, BANNER_COLOR)
	cover_blown.emit(_agents[i], (_by[i] as Dictionary).duplicate())
	if _runner.has_method("_evaluate_soon"):
		_runner._evaluate_soon()


## SOFORT: Tarnung durch einen Treffer gebrochen – jetzt prüfen, nicht erst im nächsten Takt.
func _on_disguise_broken(agent, _shooter) -> void:
	if not _active() or agent == null or not is_instance_valid(agent):
		return
	var i := int(_slot_of.get(agent.get_instance_id(), -1))
	if i >= 0:
		_scan(i, _hunters())


## SOFORT: Agent getroffen oder getötet (combat bricht die Tarnung VOR diesem Signal). Zählt, wenn der Agent jetzt
## ungetarnt (oder tot) ist und der Schütze ihn JAGT (combat.shooter_hunts: Figuren, Streifenwagen, Drohnen, Spinnen) –
## ein Querschläger auf einen anderen zählt nicht. Eigene Leute (Agenten, Gefolge) nie. Schon aufgeflogen: nur die Seite
## still dazunehmen, kein neuer Rundumblick (Brand- und Lanzentreffer kämen sonst jedes Bild).
func _on_hit(shooter, victim) -> void:
	if victim == null or not is_instance_valid(victim) or not _active():
		return
	var i := int(_slot_of.get(victim.get_instance_id(), -1))
	if i < 0 or shooter == null or not is_instance_valid(shooter) or shooter == victim:
		return
	if shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null:
		return
	if float(victim.disguise_time) > 0.0 and not victim.is_dead:
		return   # Querschläger eines Helfers: die Tarnung hält (combat), also auch die Deckung
	var hunt := -1
	var combat = _main.get("combat")
	if combat != null and combat.has_method("shooter_hunts"):
		hunt = int(combat.shooter_hunts(shooter, victim))
	if hunt == 0:
		return
	var by := {}
	if shooter.get("spider") != null:
		by["militia"] = true   # Spinne (ihr Körper trägt auch role = Soldat, daher zuerst)
		if shooter.has_meta("mission_unit"):
			by["mission"] = true
	elif shooter.get("role") != null:
		if hunt < 0:
			return   # Figur, die kein Kämpfer ist: nicht als Jäger werten
		var faction := str(Config.FACTION_OF_ROLE.get(str(shooter.get("role")), ""))
		by[faction if faction != "" else "civilian"] = true
		if shooter.has_meta("mission_unit"):
			by["mission"] = true
	else:
		by["police"] = true   # Streifenwagen, Drohne
	var was: bool = _blown[i]
	_blow(i, by)
	if not was and not victim.is_dead:
		_scan(i, _hunters())


static func _link(source: Object, signal_name: String, target: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, target):
		source.connect(signal_name, target)
