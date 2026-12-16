extends Node
## verbs_agent.gd – AUSFÜHRER DER AGENTEN-VERBEN (Multiplayer Stufe 0, 2026-11-17). Kachel (agent_panel.gd) und Inventar
## (weapon_picker.gd) schreiben nicht mehr selbst in einen Agenten: Sie bauen einen Befehl (command.gd) mit GENAU dem Agenten der
## Kachel bzw. des Fensters (Haltung mit Shift: alle Ausgewählten, F_ALL) und schicken ihn über Commands.execute hierher. Dazu
## POWER_BOX: Rechtsklick auf einen Stromkasten (Gruppe) → power_orders.request_box(prop, agents).
##
## Die Rümpfe sind die der bisherigen UI-Stellen, unverändert (agent_panel 343/357/364/772–781, weapon_picker 943–1123 und 1502).
## Die UI behält ihre Prüfungen samt Rückmeldung (Ton, Meldung, Neuzeichnen) und liest dafür das Ergebnis des Befehls. Was hier
## zusätzlich geprüft wird (OP-Tisch, „nichts zu laden“), prüft die UI vorher schon – im Einzelspieler greift es nie, es schützt nur
## Befehle von außen (Treiber, später Netz).
## AUSFÜHRER-REGEL (VERTRAG 2.5): nichts Lokales lesen – keine Auswahl, keine Kamera, kein Input, keine Fensterfelder; alles steht im
## Befehl. Profil-Speichern der Haltung macht agent_stance.gd (nur Spieler 1). Geld je Spieler (SELL/UPGRADE/HQ/JOB: K11–K14) prüft und
## bucht beim BESITZER (Multiplayer Stufe 4, 2026-11-18).
##
## main.gd legt den Knoten per load() an und ruft setup(main). Fehlt er (ein main-Stand ohne diese Zeile), legt run() ihn beim
## ersten Befehl aus Kachel oder Inventar an (ensure) – sonst täten Kachel und Inventar stumm nichts.

const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Pawnshops = preload("res://scripts/world/pawnshops.gd")
const Armouries = preload("res://scripts/world/armouries.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
## Multiplayer Stufe 4 (2026-11-18): HQ-Käufe als Befehl (hq_window im Mehrspieler)
const PlayerHq = preload("res://scripts/world/player_hq.gd")

const NODE_NAME := "VerbsAgent"
const SELF_PATH := "res://scripts/net/verbs_agent.gd"

var _main: Node = null


func _init() -> void:
	name = NODE_NAME


## Handler anmelden (main.gd nach dem Aufbau von combat, weapon_drops und power_orders).
func setup(main: Node) -> void:
	_main = main
	Commands.register(Command.AGENT_DRAW, _agent_draw)
	Commands.register(Command.MEDIKIT, _medikit)
	Commands.register(Command.DROP_CARGO, _drop_cargo)
	Commands.register(Command.STANCE, _stance)
	Commands.register(Command.TAKE_IN_HAND, _take_in_hand)
	Commands.register(Command.TAKE_SPARE, _take_spare)
	Commands.register(Command.LOAD_SPARE, _load_spare)
	Commands.register(Command.MOVE_ITEM, _move_item)
	Commands.register(Command.CARGO_TO_HAND, _cargo_to_hand)
	Commands.register(Command.DROP_ITEM, _drop_item)
	Commands.register(Command.SELL, _sell)
	Commands.register(Command.BUY, _buy)
	Commands.register(Command.UPGRADE, _upgrade)
	Commands.register(Command.POWER_BOX, _power_box)
	# Multiplayer Stufe 4 (2026-11-18): Wirtschaft je Spieler – Besitzer = owner_player des Agenten (VERTRAG mp4 Abschnitt 6)
	Commands.register(Command.HQ, _hq)
	Commands.register(Command.JOB, _job)


## Den Ausführer unter main sicherstellen (idempotent). null ohne main.
static func ensure(main: Node) -> Node:
	if main == null or not is_instance_valid(main):
		return null
	var found := main.get_node_or_null(NODE_NAME)
	if found != null:
		return found
	var script: Variant = load(SELF_PATH)
	if script == null:
		return null
	var node: Node = script.new()
	main.add_child(node)
	node.call("setup", main)
	return node


## Befehl aus Kachel oder Inventar ausführen (Commands.execute). Fehlt der Ausführer noch („no handler“/„no commands“), wird er
## unter der laufenden Szene (main) angelegt und der Befehl EINMAL wiederholt – sonst ist das Ergebnis das von Commands.
static func run(cmd) -> Dictionary:
	var result := Commands.execute(cmd)
	var why := String(result.get("why", ""))
	if bool(result.get("ok", false)) or (why != "no handler" and why != "no commands"):
		return result
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or ensure(tree.current_scene) == null:
		return result
	return Commands.execute(cmd)


# ==============================================================================
#  VERBEN
# ==============================================================================

## K1 Waffe ziehen/wegstecken (Kachel-Rechtsklick, Fenster „HAND“): arg = neuer Zustand. Auf dem OP-Tisch nicht.
func _agent_draw(cmd) -> Dictionary:
	var agent = cmd.agents[0]
	if agent.in_surgery():
		return {"ok": false, "why": "surgery"}
	agent.weapon_drawn = bool(cmd.arg)
	return {"ok": true, "drawn": bool(agent.weapon_drawn)}


## K2 Medikit benutzen: arg = Geräte-ID (combat.use_medikit prüft selbst, ob es geht).
func _medikit(cmd) -> Dictionary:
	var combat = _field("combat")
	if combat == null:
		return {"ok": false, "why": "no combat"}
	return {"ok": true, "used": bool(combat.use_medikit(cmd.agents[0], String(cmd.arg)))}


## K3 Missionsgegenstand ablegen: arg = Index in agent.cargo (weapon_drops.drop_cargo, läuft als Coroutine weiter).
func _drop_cargo(cmd) -> Dictionary:
	var drops = _field("weapon_drops")
	if drops == null:
		return {"ok": false, "why": "no weapon_drops"}
	drops.drop_cargo(cmd.agents[0], int(cmd.arg))
	return {"ok": true}


## K4 Haltung (Aggressions-Regler): arg = Wert, für jeden Agenten des Befehls (F_ALL: Shift, alle Ausgewählten). Speichern ins Profil
## macht agent_stance über stance_changed – nur für Spieler 1.
func _stance(cmd) -> Dictionary:
	var value := float(cmd.arg)
	for agent in cmd.agents:
		agent.stance = value
	return {"ok": true}


## K5 Waffe in die Hand: arg = Waffen-ID. Ergebnis "sound": "select" (gewechselt – Ansage der Waffe), "draw" (nur gezogen) oder "".
func _take_in_hand(cmd) -> Dictionary:
	return _hand(cmd.agents[0], String(cmd.arg))


## K6 Zweitstück in die Hand: arg = Index in agent.spares. Es tauscht mit der ersten Waffe seiner Art Feld, Munition und Tag
## (weapon_drops.swap_in_spare), dann wie K5.
func _take_spare(cmd) -> Dictionary:
	var agent = cmd.agents[0]
	if agent.in_surgery():
		return {"ok": false, "why": "surgery", "sound": ""}
	var index := int(cmd.arg)
	var weapon_id := _spare_id(agent, index)
	var drops = _field("weapon_drops")
	if drops != null and drops.has_method("swap_in_spare"):
		drops.swap_in_spare(agent, index)
	return _hand(agent, weapon_id)


## K7 Munition eines Zweitstücks laden (Strg+Klick): arg = Index. Ergebnis "rounds" (agent.merge_spare: < 0 = Missionswaffe).
func _load_spare(cmd) -> Dictionary:
	var agent = cmd.agents[0]
	if not agent.has_method("merge_spare"):
		return {"ok": false, "why": "no spares", "rounds": -1}
	var index := int(cmd.arg)
	if WeaponStats.full_ammo(_spare_id(agent, index)) <= 0:
		return {"ok": false, "why": "nothing to load", "rounds": 0}   # die UI meldet das vorher selbst
	return {"ok": true, "rounds": int(agent.merge_spare(index))}


## K8 Im Raster verschieben: arg = {"key", "cell": Vector2i, "loadout": bool}. loadout = die Waffe in der Hand hat noch kein Feld
## (Sicherheitsnetz im Setter von agent.weapon_name): Schlägt move_item fehl, erst einräumen, dann an die gezeigte Stelle.
func _move_item(cmd) -> Dictionary:
	var agent = cmd.agents[0]
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	var key := String(arg.get("key", ""))
	var cell: Vector2i = arg.get("cell", Vector2i.ZERO)
	var moved := bool(agent.move_item(key, cell))
	# MP-PRÜFUNG (2026-11-30): einräumen nur, was der Agent schon besitzt (die Waffe in der Hand ohne Feld bzw. ein Stück seiner
	# Ausrüstung) – sonst legte ein Netzbefehl jede beliebige Waffen-ID neu ins Raster. Der Einzelspieler-Weg (weapon_picker
	# _finish_drag) schickt loadout nur für die Hand-Waffe ohne Feld, ändert sich also nicht.
	if not moved and bool(arg.get("loadout", false)) and _owns(agent, key):
		if agent.add_to_loadout(key):
			moved = bool(agent.move_item(key, cell))
	return {"ok": true, "moved": moved}


## K9 Koffer in die linke Hand: arg = Index in agent.cargo.
func _cargo_to_hand(cmd) -> Dictionary:
	cmd.agents[0].cargo_to_hand(int(cmd.arg))
	return {"ok": true}


## K10 Ablegen: arg = {"what": "hand" | "weapon" | "spare" | "cargo", "key" (weapon) bzw. "index" (spare, cargo)}.
func _drop_item(cmd) -> Dictionary:
	var drops = _field("weapon_drops")
	if drops == null:
		return {"ok": false, "why": "no weapon_drops"}
	var agent = cmd.agents[0]
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	match String(arg.get("what", "")):
		"hand":
			drops.drop_from(agent)
		"weapon":
			drops.drop_weapon(agent, String(arg.get("key", "")))
		"spare":
			drops.drop_spare(agent, int(arg.get("index", -1)))
		"cargo":
			drops.drop_cargo(agent, int(arg.get("index", 0)))
		_:
			return {"ok": false, "why": "what"}
	return {"ok": true}


## K11 Verkaufen (Pfandhaus): arg = Rasterschlüssel. "why" = Grund der Ablehnung ("" = verkauft).
func _sell(cmd) -> Dictionary:
	var why := String(Pawnshops.sell(cmd.agents[0], String(cmd.arg)))
	return {"ok": why == "", "why": why}


func _buy(cmd) -> Dictionary:
	return Armouries.buy(cmd.agents[0], String(cmd.arg))


## K12 Labor-Upgrade: arg = Körperteil. CyberLabs.upgrade kauft und legt den Agenten auf den Tisch. "why" wie bei SELL.
func _upgrade(cmd) -> Dictionary:
	var why := String(CyberLabs.upgrade(cmd.agents[0], String(cmd.arg)))
	return {"ok": why == "", "why": why}


## K13 HQ (Multiplayer Stufe 4, 2026-11-18): arg = {"what": "establish"|"upgrade"|"agent"|"replicate"|"repair"|"mark", "arg"}.
## PlayerHq.net_command prüft gegen das Profil des BESITZERS (owner_player des Agenten) und bucht bei ihm. {"ok", "why"}.
func _hq(cmd) -> Dictionary:
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	return PlayerHq.net_command(cmd.agents[0], String(arg.get("what", "")), String(arg.get("arg", "")))


## K14 AUFTRAG (Multiplayer Stufe 4, 2026-11-18): arg = {"what": "accept"|"decline"|"abandon", "job": int} – free_jobs.net_job_command
## mit dem Besitzer des Agenten (nur dessen Aufträge). {"ok", "why"}.
func _job(cmd) -> Dictionary:
	var jobs = _field("free_jobs")
	if jobs == null or not is_instance_valid(jobs) or not jobs.has_method("net_job_command"):
		return {"ok": false, "why": "no jobs"}
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	var owner: Variant = cmd.agents[0].get("owner_player")
	var res: Variant = jobs.call("net_job_command", int(owner) if owner != null else int(cmd.player), String(arg.get("what", "")),
		int(arg.get("job", 0)))
	return res if res is Dictionary else {"ok": false, "why": "no jobs"}


## R1 Stromkasten abschalten/reparieren (Gruppe, target = Prop). "ok"/"done" = der Rechtsklick ist erledigt (kein Schuss).
func _power_box(cmd) -> Dictionary:
	var power = _field("power_orders")
	if power == null or not is_instance_valid(power) or not power.has_method("request_box"):
		return {"ok": false, "why": "no power_orders", "done": false}
	var done := bool(power.request_box(cmd.target, cmd.agents))
	return {"ok": done, "why": "" if done else "not taken", "done": done}


# ==============================================================================
#  HILFEN
# ==============================================================================

## Rumpf von weapon_picker._take_in_hand: Waffe in die Hand und ziehen. Nicht für Geräte (Gürtel) und nicht auf dem OP-Tisch.
func _hand(agent, weapon_id: String) -> Dictionary:
	if not Weapons.has(weapon_id) or Weapons.is_item(weapon_id):
		return {"ok": false, "why": "no weapon", "sound": ""}
	# MP-PRÜFUNG (2026-11-30): nur eine Waffe, die er trägt (wie weapon_picker: das Fenster zeigt nur das eigene Raster) – ein
	# Netzbefehl mit fremder ID setzte sonst jede Katalogwaffe in die Hand (der Setter räumt sie sogar ins Raster ein)
	if not _owns(agent, weapon_id):
		return {"ok": false, "why": "not carried", "sound": ""}
	if agent.in_surgery():
		return {"ok": false, "why": "surgery", "sound": ""}
	if String(agent.weapon_name) != weapon_id:
		agent.weapon_name = weapon_id
		agent.weapon_drawn = true
		return {"ok": true, "sound": "select", "weapon": weapon_id}
	if not bool(agent.weapon_drawn):
		agent.weapon_drawn = true
		return {"ok": true, "sound": "draw", "weapon": weapon_id}
	return {"ok": true, "sound": "", "weapon": weapon_id}


## MP-PRÜFUNG (2026-11-30): Besitzt der Agent dieses Stück? Waffe in der Hand, Eintrag der Ausrüstung (loadout, auch Gürtel/ohne Feld)
## oder in carried_weapons (Raster-Lesereihenfolge). Zweitstücke ("spare:<i>") laufen über swap_in_spare und sind danach die Waffe der Art.
static func _owns(agent, weapon_id: String) -> bool:
	if weapon_id == "" or agent == null:
		return false
	if String(agent.weapon_name) == weapon_id:
		return true
	var lo: Variant = agent.get("loadout")
	if lo is Array and (lo as Array).has(weapon_id):
		return true
	if agent.has_method("carried_weapons"):
		return (agent.carried_weapons() as Array).has(weapon_id)
	return false


## Waffenart des Zweitstücks index (agent.spares) – "" ohne.
static func _spare_id(agent, index: int) -> String:
	var list: Variant = agent.get("spares")
	if not (list is Array) or index < 0 or index >= (list as Array).size():
		return ""
	return String(((list as Array)[index] as Dictionary).get("id", ""))


## Feld von main (combat, weapon_drops, power_orders) oder null.
func _field(field: String):
	if _main == null or not is_instance_valid(_main):
		return null
	return _main.get(field)
