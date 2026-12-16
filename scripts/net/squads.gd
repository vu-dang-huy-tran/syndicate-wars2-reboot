extends Node
## squads.gd – SPIELER- UND TRUPP-REGISTER (Multiplayer Stufe 0, 2026-11-17). Knoten "Squads" unter main. Bis Stufe 0 gab es
## genau einen Trupp (main.squad). Jetzt kann es MEHRERE geben, je mit Besitzer (squad.player, Spieler-Nummer), Team
## (squad.team: Koop = gleiches Team, Versus = verschiedene) und Fraktion (squad.faction). Der lokale Spieler ist
## LOCAL_PLAYER (Einzelspieler 1; Multiplayer Stufe 1: im Mehrspieler die eigene Nummer), main.squad bleibt SEIN Trupp (UI/HUD). Jeder Trupp meldet sich am Ende von squad.spawn hier an (register_squad).
##
## Statische Zugriffe, alle null-sicher: Ohne Register (Editor-Vorschau, Testszene) gibt es leere Ergebnisse, und Agenten
## zählen als Spieler 1 / Team 1. Mit EINEM Trupp liefert jede Frage genau das Bisherige: all_agents() hat dieselben Elemente
## in derselben Reihenfolge wie squad.agents, faction_of(…) für Spieler 1 ist wörtlich PlayerFaction.current,
## hostile_agents(…) ist leer.
## „Spielerseite“: ein registrierter Agent oder ein Gefolgsmann (persuaded_by != null). Ein Gefolgsmann, dessen Anführer keinem
## registrierten Trupp gehört, zählt zu Spieler 1 / Team 1 (wie bisher: jedes Gefolge ist Spielerseite).
## Keine Knotenverweise in statischen Feldern (Exit-139-Falle): das Register nur als WeakRef, in _exit_tree geleert.

const Agent = preload("res://scripts/characters/agent.gd")
const PlayerAim = preload("res://scripts/net/player_aim.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")

## Der lokale Spieler (Multiplayer Stufe 1, 2026-11-17: static var statt const). Einzelspieler 1; im Mehrspieler die
## eigene, auf allen Rechnern gleiche Spieler-Nummer (Host 1, Mitspieler 2..4). Nur set_local_player schreibt ihn (main._ready).
static var LOCAL_PLAYER := 1
## Abstand der Agenten eines neuen Trupps um den Startpunkt (spawn_squad), wie squad.FORMATION · 1,2
const SPAWN_SPACING := 0.62 * 1.2

signal squads_changed

static var _reg: WeakRef = null
static var _none: Array[Agent] = []   # Ergebnis ohne Register (NUR LESEN – nie befüllen)
static var _none_any: Array = []

var _squads: Array = []             # alle Trupps, nach player aufsteigend
var _all: Array[Agent] = []         # PERSISTENT: wird nie ersetzt, nur in place neu gefüllt (Trupp 1 Agent 1..4, Trupp 2 …)
var _hostile := {}                  # Team -> Array[Agent] der Agenten aller ANDEREN Teams (persistent je Team)
var _teams := 0                     # Zahl verschiedener Teams
# PARTEIEN + GEFUEHL (E2) (2026-11-23): Team-Hilfen (Teamnebel, Bodenring, Taste 6, Wertung je Team)
var _team_agents := {}              # Team -> Array[Agent] der Agenten aller Trupps DIESES Teams (persistent je Team, wie _hostile)
var _team_ids: Array = []           # vorhandene Teams (≥ 1) aufsteigend, in _rebuild in place neu gefüllt


func _init() -> void:
	name = "Squads"


func _exit_tree() -> void:
	if _reg != null and _reg.get_ref() == self:
		_reg = null
	_squads.clear()
	_all.clear()
	for t in _hostile.keys():
		(_hostile[t] as Array).clear()
	_hostile.clear()
	for t in _team_agents.keys():
		(_team_agents[t] as Array).clear()
	_team_agents.clear()
	_team_ids.clear()


# ==============================================================================
#  REGISTER
# ==============================================================================

## Legt das Register unter main an (idempotent) und liefert es
static func ensure(main: Node) -> Node:
	var found := get_register()
	if found != null:
		return found
	if main == null or not is_instance_valid(main):
		return null
	var node: Node = new()
	main.add_child(node)
	_reg = weakref(node)
	return node


static func get_register() -> Node:
	if _reg == null:
		return null
	var reg: Variant = _reg.get_ref()
	if reg == null or not is_instance_valid(reg):
		return null
	return reg


## Von squad.spawn am Ende gerufen: Trupp aufnehmen (liest squad.player/team/faction). Fehlt das Register, entsteht es unter
## dem Elternknoten des Trupps (main).
static func register_squad(squad: Node) -> void:
	if squad == null or not is_instance_valid(squad):
		return
	var reg = get_register()
	if reg == null:
		reg = ensure(squad.get_parent())
	if reg == null:
		return
	reg._add(squad)


func _add(squad: Node) -> void:
	if not _squads.has(squad):
		_squads.append(squad)
		_squads.sort_custom(func(a, b): return int(a.player) < int(b.player))
		squad.tree_exiting.connect(_remove.bind(squad), CONNECT_ONE_SHOT)
	_rebuild()
	squads_changed.emit()


func _remove(squad: Node) -> void:
	if not _squads.has(squad):
		return
	_squads.erase(squad)
	_rebuild()
	squads_changed.emit()


## Sammel-Arrays in place neu füllen (all_agents, hostile_agents je Team)
func _rebuild() -> void:
	_all.clear()
	var teams := {}
	for sq in _squads:
		teams[int(sq.team)] = true
		for a in sq.agents:
			_all.append(a)
	_teams = teams.size()
	_rebuild_teams(teams)
	for t in _hostile.keys():
		(_hostile[t] as Array).clear()
	if _teams < 2:
		return
	for t in teams.keys():
		if not _hostile.has(t):
			var list: Array[Agent] = []
			_hostile[t] = list
		var arr: Array = _hostile[t]
		for sq in _squads:
			if int(sq.team) != int(t):
				for a in sq.agents:
					arr.append(a)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Teamliste und Agenten je Team in place neu füllen (auch mit nur einem Team –
## team_agents gilt immer). Arrays bleiben je Team bestehen (wie _hostile), verschwundene Teams werden nur geleert.
func _rebuild_teams(teams: Dictionary) -> void:
	_team_ids.clear()
	for t in teams.keys():
		if int(t) >= 1:
			_team_ids.append(int(t))
	_team_ids.sort()
	for t in _team_agents.keys():
		(_team_agents[t] as Array).clear()
	for t in _team_ids:
		if not _team_agents.has(t):
			var list: Array[Agent] = []
			_team_agents[t] = list
		var arr: Array = _team_agents[t]
		for sq in _squads:
			if int(sq.team) == int(t):
				for a in sq.agents:
					arr.append(a)


## Lokalen Spieler setzen (Multiplayer Stufe 1, 2026-11-17): nur main._ready ruft es – Einzelspieler 1, Mehrspieler die
## eigene Nummer aus der Netz-Sitzung. Agent.local_owner zieht mit (Banner nur für den lokalen Spieler).
static func set_local_player(p: int) -> void:
	LOCAL_PLAYER = maxi(p, 1)
	Agent.local_owner = LOCAL_PLAYER


# ==============================================================================
#  WEITERE TRUPPS (Testtreiber / Netz)
# ==============================================================================

## Neuer Trupp eines ANDEREN Spielers: Knoten unter main, spawn(main.build_ctx, main.humanoids, main.navigation, opts),
## Agenten um opts.origin gestellt, registriert. opts: player:int (Pflicht, ≥ 1 und ≠ LOCAL_PLAYER – Multiplayer Stufe 1:
## beim Mitspieler ist auch Spieler 1 ein fremder Trupp), team:int (Vorgabe = player), faction:String (Vorgabe
## PlayerFaction.current), origin:Vector3 (Pflicht), snap:bool (Vorgabe true = aufs NavMesh einrasten; false = nur um origin
## stellen – im Aufbau ist die Navigationskarte noch nicht abgeglichen, closest_point wäre leer). Körper: squad._spawn_other
## (Spieler 1 als EuroCorp würfelt dieselben Zahlen aus ctx.rng wie beim Host, sonst build_body ohne Wurf).
static func spawn_squad(main: Node, opts: Dictionary) -> Node:
	if main == null or not is_instance_valid(main):
		push_error("Squads.spawn_squad: kein main")
		return null
	var player := int(opts.get("player", 0))
	if player < 1 or player == LOCAL_PLAYER:
		push_error("Squads.spawn_squad: player muss >= 1 und != LOCAL_PLAYER (%d) sein – der lokale Trupp ist main.squad" 				% LOCAL_PLAYER)
		return null
	if squad_of_player(player) != null:
		push_error("Squads.spawn_squad: Spieler %d hat schon einen Trupp" % player)
		return null
	var origin: Variant = opts.get("origin")
	if not (origin is Vector3):
		push_error("Squads.spawn_squad: origin (Vector3) fehlt")
		return null
	var ctx: Variant = main.get("build_ctx")
	if ctx == null:
		push_error("Squads.spawn_squad: main.build_ctx fehlt")
		return null
	ensure(main)
	var squad_script: Script = load("res://scripts/characters/squad.gd")
	var sq = squad_script.new()
	sq.name = "Squad_P%d" % player
	sq.set("player", player)
	sq.set("team", int(opts.get("team", player)))
	main.add_child(sq)
	var navigation: Variant = main.get("navigation")
	sq.spawn(ctx, main.get("humanoids"), navigation, opts)
	var at: Vector3 = origin
	var snap := bool(opts.get("snap", true))
	var i := 0
	for a in sq.agents:
		var off := Vector3((-1.0 if i % 2 == 0 else 1.0) * SPAWN_SPACING, 0.0, (-1.0 if i < 2 else 1.0) * SPAWN_SPACING)
		var want := at + off
		var spot: Vector3 = navigation.closest_point(want) if snap and navigation != null else want
		a.global_position = spot
		a.velocity = Vector3.ZERO
		i += 1
	return sq


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Alle Trupps, nach player aufsteigend (NUR LESEN)
static func squads() -> Array:
	var reg = get_register()
	return reg._squads if reg != null else _none_any


static func count() -> int:
	var reg = get_register()
	return reg._squads.size() if reg != null else 0


static func is_multi() -> bool:
	return count() > 1


## EIN REGELWERK (E-R) (2026-11-23): Zahl der Seiten = verschiedene Teams unter den registrierten Trupps (≥ 1; ohne Register 1).
## Grundlage der Deckel je Seite (GameRules.side_cap) und der Paarregeln (CombatRules.multi_side); squads_changed meldet jede Änderung.
static func side_count() -> int:
	var reg = get_register()
	if reg == null:
		return 1
	return maxi(1, int(reg._teams))


## Trupp eines Spielers (null, wenn keiner)
static func squad_of_player(player: int) -> Node:
	var reg = get_register()
	if reg == null:
		return null
	for sq in reg._squads:
		if int(sq.player) == player:
			return sq
	return null


## Trupp des lokalen Spielers (= main.squad)
static func local_squad() -> Node:
	return squad_of_player(LOCAL_PLAYER)


## Alle Spieler-Agenten: PERSISTENTES Sammel-Array (nie ersetzt, nur bei register_squad in place erweitert). NUR LESEN.
## Mit einem Trupp: dieselben Elemente in derselben Reihenfolge wie squad.agents. Ohne Register: leeres Array.
static func all_agents() -> Array[Agent]:
	var reg = get_register()
	return reg._all if reg != null else _none


## Trupp eines Agenten (sein Elternknoten, falls registriert) bzw. eines Gefolgsmanns (Trupp seines persuaded_by); sonst null
static func squad_of(node) -> Node:
	if not is_instance_valid(node):
		return null
	var reg = get_register()
	if reg == null:
		return null
	if node is Agent:
		var parent: Node = (node as Node).get_parent()
		return parent if parent != null and reg._squads.has(parent) else null
	var lead: Variant = (node as Object).get("persuaded_by")
	if lead != null and is_instance_valid(lead) and lead is Agent:
		var parent: Node = (lead as Node).get_parent()
		return parent if parent != null and reg._squads.has(parent) else null
	return null


## Spieler einer Figur; 0 = keine Spielerseite
static func player_of(node) -> int:
	if not is_instance_valid(node):
		return 0
	if node is Agent:
		var sq = squad_of(node)
		if sq != null:
			return int(sq.player)
		var owner: Variant = (node as Object).get("owner_player")
		return int(owner) if owner != null else LOCAL_PLAYER
	if (node as Object).get("persuaded_by") != null:
		var sq = squad_of(node)
		return int(sq.player) if sq != null else LOCAL_PLAYER
	return 0


## Team einer Figur; 0 = keine Spielerseite. Gefolge = Team seines Agenten.
static func team_of(node) -> int:
	if not is_instance_valid(node):
		return 0
	if node is Agent or (node as Object).get("persuaded_by") != null:
		var sq = squad_of(node)
		return int(sq.team) if sq != null else 1
	return 0


## Fraktion einer Figur der Spielerseite; "" = keine Spielerseite. Spieler 1: wörtlich PlayerFaction.current.
## E4a (2026-11-23), Vertrag e4 5.3: ist PlayerFaction.city_override gesetzt (FACTIONS: NEUTRAL), ist er die Fraktion JEDER
## Spielerseite für die Stadtlogik; die echte Trupp-Fraktion für Anzeigen liefert look_faction_of. Einzelspieler: override "" → wie bisher.
static func faction_of(node) -> String:
	var player := player_of(node)
	if player == 0:
		return ""
	if PlayerFaction.city_override != "":
		return PlayerFaction.city_override
	if player == LOCAL_PLAYER:
		return PlayerFaction.current
	var sq = squad_of(node)
	if sq != null:
		return str(sq.faction)
	return faction_of_player(player)


## Fraktion eines Spielers; Spieler 1: PlayerFaction.current, unbekannter Spieler: ""
## E4a (2026-11-23), 5.3: mit PlayerFaction.city_override (NEUTRAL) für jeden bekannten Spieler der override (city_key)
static func faction_of_player(player: int) -> String:
	if player == LOCAL_PLAYER:
		return PlayerFaction.city_key()
	var sq = squad_of_player(player)
	if sq == null:
		return ""
	return PlayerFaction.city_override if PlayerFaction.city_override != "" else str(sq.faction)


## E4a (2026-11-23), Vertrag e4 5.3: die ECHTE Fraktion einer Figur der Spielerseite (Aussehen, Absender, Turmfarbe, Info-Tafel) –
## wie faction_of ohne PlayerFaction.city_override; "" = keine Spielerseite. Nur für Anzeigen, nie für Stadtregeln.
## (Der override wird für den einen Aufruf ausgesetzt – dieselbe Logik wie faction_of, ohne eine zweite Kopie der Spielerfrage.)
static func look_faction_of(node) -> String:
	var keep: String = PlayerFaction.city_override
	if keep == "":
		return faction_of(node)
	PlayerFaction.city_override = ""
	var real := faction_of(node)
	PlayerFaction.city_override = keep
	return real


## Beide Spielerseite und gleiches Team?
static func same_side(a, b) -> bool:
	var ta := team_of(a)
	return ta != 0 and ta == team_of(b)


## Beide Spielerseite und verschiedene Teams?
static func hostile(a, b) -> bool:
	var ta := team_of(a)
	if ta == 0:
		return false
	var tb := team_of(b)
	return tb != 0 and tb != ta


## Agenten aller Teams außer dem von player (persistent je Team; mit einem Team immer leer, ohne Aufbau). NUR LESEN.
static func hostile_agents(player: int) -> Array:
	var reg = get_register()
	if reg == null or reg._teams < 2:
		return _none
	var sq = squad_of_player(player)
	if sq == null:
		return _none
	var list: Variant = reg._hostile.get(int(sq.team))
	return list if list != null else _none


# ------------------------------------------------------------------------------
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): Team-Hilfen (VERTRAG E2 2.9) – statisch, null-sicher, keine Zufallszahl.
#  Seitenfragen der Spielregeln bleiben hostile/same_side/team_of/side_count; diese Hilfen sammeln nur je Team.
# ------------------------------------------------------------------------------

## Vorhandene Teams (≥ 1) aufsteigend (Kopie; ohne Register leer)
static func teams() -> Array:
	var reg = get_register()
	if reg == null:
		return []
	return (reg._team_ids as Array).duplicate()


## Trupps eines Teams, nach player aufsteigend (neues Array; ohne Register/Team leer)
static func squads_of_team(team: int) -> Array:
	var out: Array = []
	var reg = get_register()
	if reg == null:
		return out
	for sq in reg._squads:
		if int(sq.team) == team:
			out.append(sq)
	return out


## Agenten aller Trupps eines Teams (PERSISTENT je Team, in _rebuild in place neu gefüllt wie hostile_agents). NUR LESEN.
static func team_agents(team: int) -> Array:
	var reg = get_register()
	if reg == null:
		return _none
	var list: Variant = reg._team_agents.get(team)
	return list if list != null else _none


## Team eines Spielers; 0 = Spieler ohne Trupp
static func team_of_player(player: int) -> int:
	var sq = squad_of_player(player)
	return int(sq.team) if sq != null else 0


## Teamkameraden eines Spielers: die ANDEREN Trupps desselben Teams, nach player aufsteigend (ohne Trupp leer)
static func mates_of(player: int) -> Array:
	var out: Array = []
	var sq = squad_of_player(player)
	if sq == null:
		return out
	var team := int(sq.team)
	for other in squads_of_team(team):
		if other != sq:
			out.append(other)
	return out


## Zielzustand eines Spielers (squad.aim); null, wenn er keinen Trupp hat
static func aim_of(player: int) -> PlayerAim:
	var sq = squad_of_player(player)
	if sq == null:
		return null
	return sq.get("aim") as PlayerAim


## Team eines Spielers umstellen (Treiber/Lobby): erneuert die Sammel-Arrays, meldet squads_changed
static func set_team(player: int, team: int) -> void:
	var sq = squad_of_player(player)
	if sq == null:
		return
	sq.set("team", team)
	var reg = get_register()
	if reg != null:
		reg._rebuild()
		reg.squads_changed.emit()
