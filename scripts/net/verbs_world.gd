extends Node
## verbs_world.gd – AUSFÜHRER DER WELT-VERBEN (Multiplayer Stufe 0, 2026-11-17). Knoten "VerbsWorld" unter main.
## Bis Stufe 0 lief der Linksklick als ein Stück in main._handle_move_click: Kamerastrahl, Hover, Auswahl, Doppelklick-Uhr –
## und mittendrin die Wirkung (Aufträge abbrechen, einsteigen, aufheben, laufen …), alles über squad.selected_agents().
## Jetzt löst main die EINGABE lokal auf (Strahl, click_target, click_fix, Hover, Doppelklick, Strg) und legt sie in einen
## Befehl (command.gd) mit ausdrücklich genannten Agenten; hier läuft die WIRKUNG – für jeden Spieler gleich.
##
## Verben (VERTRAG 2.4): CLICK, MOVE, FOLLOW, BOARD, EXIT, DRIVE, PICKUP, CORPSE, ENTRANCE, COLLECT_BOMB, RIDE_LIFT,
## TOGGLE_DRAW, DROP_WEAPONS, QUICK_WEAPON.
## CLICK = Präambel (_preamble, wie main 2372–2394 bis Stufe 0) und die Vorrangkette wie main 2395–2468 bis Stufe 0:
##   Bombe einsammeln → Leiche → Kellereingang → Aufzug (nur Daten, die Tafel öffnet main) → Aufheben → Wagen (Etagensperre
##   hier) → Verfolgen → Gehen/Rennen (Doppelklick-Umstellung). Ergebnis "branch" sagt der Eingabestelle, welche lokale
##   Rückmeldung (Ton, Zielmarke, Etagentafel) sie gibt.
## Die Einzelverben (MOVE, FOLLOW, BOARD …) sind die Zweige derselben Kette für Testtreiber und später das Netz – mit derselben
## Präambel wie ein Klick auf dieses Ziel (RIDE_LIFT, TOGGLE_DRAW, DROP_WEAPONS, QUICK_WEAPON ohne: auch bisher ohne).
## AUSFÜHRER-REGEL: Hier wird NICHTS Lokales gelesen – keine Kamera, kein Hover (target_info), keine Auswahl (.selected,
## selected_agents()), kein Input, keine Wanduhr. Alles davon steht im Befehl. Der Trupp ist Squads.squad_of_player(cmd.player).
## ÜBERGANG: Haben die anderen Bautrupps die neue Form einer Funktion (cancel_for(agents), handle_click(…, agents)) noch
## nicht, geht der Befehl des LOKALEN Spielers über die alte Hülle (liest dessen Auswahl = cmd.agents, also dasselbe); andere
## Spieler bekommen den Zweig dann nicht.

const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
const Squads = preload("res://scripts/net/squads.gd")

var _main: Node = null


func _init() -> void:
	name = "VerbsWorld"


## main ruft es einmal nach dem Aufbau der Bedienungen (follow_orders, vehicle_control, elevator_control, passages …)
func setup(main: Node) -> void:
	_main = main
	Commands.register(Command.CLICK, _on_click)
	Commands.register(Command.MOVE, _on_move)
	Commands.register(Command.FOLLOW, _on_follow)
	Commands.register(Command.BOARD, _on_board)
	Commands.register(Command.EXIT, _on_exit)
	Commands.register(Command.DRIVE, _on_drive)
	Commands.register(Command.PICKUP, _on_pickup)
	Commands.register(Command.CORPSE, _on_corpse)
	Commands.register(Command.ENTRANCE, _on_entrance)
	Commands.register(Command.COLLECT_BOMB, _on_collect_bomb)
	Commands.register(Command.RIDE_LIFT, _on_ride_lift)
	Commands.register(Command.TOGGLE_DRAW, _on_toggle_draw)
	Commands.register(Command.DROP_WEAPONS, _on_drop_weapons)
	Commands.register(Command.QUICK_WEAPON, _on_quick_weapon)
	# Multiplayer Stufe 2 (2026-11-18): VORSCHAUEN für den Vorwärts-Modus des Mitspielers (commands.gd, VERTRAG 3.5) – nur lesen,
	# nichts ändern; sie sagen der Eingabestelle, welche lokale Rückmeldung sie gibt. Gerufen werden sie nur bei forward.
	Commands.register_preview(Command.CLICK, preview_click)
	Commands.register_preview(Command.MOVE, preview_click)
	Commands.register_preview(Command.FOLLOW, _preview_follow)
	Commands.register_preview(Command.BOARD, _preview_vehicle)
	Commands.register_preview(Command.EXIT, _preview_vehicle)
	Commands.register_preview(Command.DRIVE, _preview_vehicle)
	Commands.register_preview(Command.PICKUP, _preview_pickup)
	Commands.register_preview(Command.CORPSE, _preview_corpse)
	Commands.register_preview(Command.ENTRANCE, _preview_entrance)
	Commands.register_preview(Command.COLLECT_BOMB, _preview_bomb)


func _exit_tree() -> void:
	_main = null


# ==============================================================================
#  LINKSKLICK
# ==============================================================================

## CLICK: Präambel, dann der erste Zweig, der den Klick nimmt – Reihenfolge wie bisher in main._handle_move_click.
## cmd.point = eingerastetes Klickziel, cmd.hit = Bodentreffer, cmd.ray_from/ray_dir = Klickstrahl (normiert),
## cmd.point2 = Flugziel am Haus (main._sky_aim), cmd.target = Objekt unter der Maus, cmd.arg = {"corpse", "entrance", "eye"}.
func _on_click(cmd) -> Dictionary:
	if _main == null or not cmd.point.is_finite():
		return {"ok": false, "why": "no point", "branch": "none"}
	var agents: Array = cmd.agents
	var player: int = cmd.player
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	var target: Vector3 = cmd.point
	var hovered: Variant = cmd.target
	_preamble(cmd)
	# REMOTE EXPLOSIVE oder scharfe Zeitbombe unter der Maus: der nächste der Gruppe sammelt sie ein (combat/remote_bombs.gd)
	if cmd.has_flag(Command.F_HOVER_BOMB) and _collect_bomb(cmd):
		return {"branch": "bomb", "point": target}
	# Leiche: der nächste Freie packt sie (oder lässt die eigene los) – VOR dem Aufzug, wie der Zeiger
	if _corpse(arg.get("corpse"), agents, player):
		return {"branch": "corpse", "point": target}
	# KELLEREINGANG – VOR dem Aufzug; ein Auto oder eine liegende Waffe unter der Maus geht vor
	var passages: Variant = _main.get("passages")
	if passages != null and is_instance_valid(passages) and (hovered == null or hovered is Node3D):
		var door: Vector3 = arg.get("entrance", Vector3.INF)
		if passages.handle_click(door if door.is_finite() else target, agents, arg.get("eye", Vector3.INF)):
			return {"branch": "entrance", "point": target}
	# Aufzug: nur die Daten – die Etagentafel ist Bedienung des lokalen Spielers (main öffnet sie)
	var lift: Dictionary = _main.elevator_control.lift_click(hovered, target, agents)
	if not lift.is_empty():
		return {"branch": "lift", "point": target, "lift": lift}
	# Liegende Waffe: der passendste der Gruppe hebt sie auf (F_AMMO_ONLY = Strg: nur die Munition)
	var drops: Variant = _main.weapon_drops
	if drops.handle_click(hovered, target, cmd.has_flag(Command.F_AMMO_ONLY), agents):
		return {"branch": "pickup", "point": target, "walking_to": drops.walking_to(hovered)}
	# Wagen: Wer in einem Obergeschoss steht, kann kein Auto auf der Straße besteigen – Ausnahme ein Flugwagen auf DEMSELBEN Dach
	var car: Variant = hovered
	for agent in agents:
		if _main.interiors.floor_of(agent) > 0 and not _main._on_roof_of(agent, car):
			car = null
			break
	if _main.vehicle_control.handle_click(car, target, cmd.point2, agents):
		return {"branch": "vehicle", "point": target}
	# Person: Verfolgen – nie einem Gefolgsmann hinterher (er läuft seinerseits hinter dem Trupp)
	var person: Variant = hovered
	if is_instance_valid(person) and person is Node3D and person.get("persuaded_by") != null:
		person = null
	if _main.follow_orders.follow(person, agents):
		return {"branch": "follow", "point": target, "person": person}
	return _walk(cmd, target)


## Gehen oder Rennen (bis Stufe 0 das Ende von main._handle_move_click). Ziel deutlich über/unter dem Bodentreffer = Etage
## oder Keller: nicht auf die Stadt-Karte einrasten (snap = false). F_RUN = Doppelklick: Lief derselbe Geh-Befehl schon, nur das
## Tempo umstellen (run_upgrade_group, Ergebnis "run_kept"), sonst als Rennen neu.
func _walk(cmd, target: Vector3) -> Dictionary:
	var squad = Squads.squad_of_player(cmd.player)
	if squad == null:
		return {"ok": false, "why": "unknown player", "branch": "none"}
	var hit: Vector3 = cmd.hit if cmd.hit.is_finite() else target
	var upstairs := absf(target.y - hit.y) > 1.0
	var run: bool = cmd.has_flag(Command.F_RUN)
	if run:
		var kept: Vector3 = squad.run_upgrade_group(cmd.agents, target, not upstairs)
		if kept.is_finite():
			return {"branch": "run_kept", "point": kept, "upstairs": upstairs}
	squad.move_group(cmd.agents, target, not upstairs, not run)
	return {"branch": "move", "point": target, "upstairs": upstairs}


## PRÄAMBEL jedes Klickbefehls (bis Stufe 0 main 2372–2394, Reihenfolge unverändert): Er zählt als neuer Befehl (order_serial –
## wer kontrolliert wird, verweigert damit und geht weiter), und er hebt Verfolgen, die Gänge zum Bekehren/Klonen/Zustoßen/Radar/
## Stromkasten, den Gang zum Ablegen einer Ladung und den Gang zu einer Leiche auf. NICHT darin (wie bisher): Aufheb-Gänge,
## Einsteigen (vehicle_control), Kiosk-Gänge (über order_serial), Pfeilerstich.
func _preamble(cmd) -> void:
	var agents: Array = cmd.agents
	var player: int = cmd.player
	for agent in agents:
		agent.order_serial += 1
	_cancel(_main.follow_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.persuade_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.clone_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.dissolve_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.hack_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.power_orders, "cancel_for", "cancel_for_selection", agents, player)
	_cancel(_main.combat, "cancel_lay_for", "cancel_lay_for_selection", agents, player)
	_cancel(_main.corpse_haul, "cancel_grab_for", "cancel_grab_for_selection", agents, player)


## obj.method(agents); fehlt die neue Form noch (Übergang, siehe Kopf), für den lokalen Spieler die alte Hülle obj.old().
func _cancel(obj: Variant, method: String, old: String, agents: Array, player: int) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	if obj.has_method(method):
		obj.call(method, agents)
	elif player == Squads.LOCAL_PLAYER and obj.has_method(old):
		obj.call(old)


## obj.method mit der neuen Argumentliste args (letztes Argument die Agenten), wenn die Funktion sie schon annimmt; sonst
## (Übergang) für den lokalen Spieler mit old_args. Liefert das Ergebnis oder null.
func _call_new(obj: Variant, method: String, args: Array, old_args: Array, player: int) -> Variant:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method):
		return null
	if obj.get_method_argument_count(method) >= args.size():
		return obj.callv(method, args)
	if player == Squads.LOCAL_PLAYER:
		return obj.callv(method, old_args)
	return null


func _collect_bomb(cmd) -> bool:
	var bombs: Variant = _main.combat.get("remote_bombs") if _main.combat != null else null
	if bombs == null:
		return false
	return _call_new(bombs, "handle_click", [cmd.ray_from, cmd.ray_dir, cmd.agents], [cmd.ray_from, cmd.ray_dir],
		cmd.player) == true


func _corpse(corpse: Variant, agents: Array, player: int) -> bool:
	var haul: Variant = _main.corpse_haul
	if haul == null:
		return false
	return _call_new(haul, "handle_click", [corpse, agents], [corpse], player) == true


# ==============================================================================
#  EINZELVERBEN (Zweige der Klickkette – Treiber, später Netz)
# ==============================================================================

## MOVE = Klick ohne Ziel unter der Maus: Präambel, Fahrbefehl für die Wagen der Gruppe (bricht Einsteigen ab), Gehen/Rennen.
func _on_move(cmd) -> Dictionary:
	if _main == null or not cmd.point.is_finite():
		return {"ok": false, "why": "no point", "branch": "none"}
	_preamble(cmd)
	_main.vehicle_control.handle_click(null, cmd.point, cmd.point2, cmd.agents)
	return _walk(cmd, cmd.point)


func _on_follow(cmd) -> Dictionary:
	var person: Variant = cmd.target
	if _main == null or not is_instance_valid(person) or not (person is Node3D) or person.get("persuaded_by") != null:
		return {"ok": false, "why": "no person", "branch": "none"}
	_preamble(cmd)
	if _main.follow_orders.follow(person, cmd.agents):
		return {"branch": "follow", "person": person}
	return {"ok": false, "why": "nobody follows", "branch": "none"}


func _on_board(cmd) -> Dictionary:
	if _main == null or cmd.target == null or cmd.target is Node3D:
		return {"ok": false, "why": "no car", "branch": "none"}
	_preamble(cmd)
	if _main.vehicle_control.board_car(cmd.target, cmd.agents):
		return {"branch": "vehicle"}
	return {"ok": false, "why": "cannot board", "branch": "none"}


func _on_exit(cmd) -> Dictionary:
	if _main == null:
		return {"ok": false, "why": "no world", "branch": "none"}
	_preamble(cmd)
	if _main.vehicle_control.exit_group(cmd.agents):
		return {"branch": "vehicle"}
	return {"ok": false, "why": "nobody inside", "branch": "none"}


func _on_drive(cmd) -> Dictionary:
	if _main == null or not cmd.point.is_finite():
		return {"ok": false, "why": "no point", "branch": "none"}
	_preamble(cmd)
	_main.vehicle_control.cancel_boarding_of(cmd.agents)
	if _main.vehicle_control.drive_group(cmd.agents, cmd.point, cmd.point2):
		return {"branch": "vehicle", "point": cmd.point}
	return {"ok": false, "why": "nobody drives", "branch": "none"}


func _on_pickup(cmd) -> Dictionary:
	if _main == null or cmd.target == null:
		return {"ok": false, "why": "no drop", "branch": "none"}
	_preamble(cmd)
	var drops: Variant = _main.weapon_drops
	var at: Vector3 = cmd.point if cmd.point.is_finite() else Vector3.ZERO
	if drops.handle_click(cmd.target, at, cmd.has_flag(Command.F_AMMO_ONLY), cmd.agents):
		return {"branch": "pickup", "walking_to": drops.walking_to(cmd.target)}
	return {"ok": false, "why": "cannot pick up", "branch": "none"}


func _on_corpse(cmd) -> Dictionary:
	if _main == null or cmd.target == null:
		return {"ok": false, "why": "no corpse", "branch": "none"}
	_preamble(cmd)
	if _corpse(cmd.target, cmd.agents, cmd.player):
		return {"branch": "corpse"}
	return {"ok": false, "why": "cannot grab", "branch": "none"}


## ENTRANCE: cmd.point = Türpunkt des Kiosks (bzw. EXIT unten); arg {"eye"} optional (Kamera-Auge für den Gehäusetest, ohne
## nur der Radius um die Tür).
func _on_entrance(cmd) -> Dictionary:
	var passages: Variant = _main.get("passages") if _main != null else null
	if passages == null or not is_instance_valid(passages) or not cmd.point.is_finite():
		return {"ok": false, "why": "no entrance", "branch": "none"}
	var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
	_preamble(cmd)
	if passages.handle_click(cmd.point, cmd.agents, arg.get("eye", Vector3.INF)):
		return {"branch": "entrance", "point": cmd.point}
	return {"ok": false, "why": "no entrance", "branch": "none"}


func _on_collect_bomb(cmd) -> Dictionary:
	if _main == null or cmd.ray_dir == Vector3.ZERO:
		return {"ok": false, "why": "no ray", "branch": "none"}
	_preamble(cmd)
	if _collect_bomb(cmd):
		return {"branch": "bomb"}
	return {"ok": false, "why": "no bomb", "branch": "none"}


## RIDE_LIFT: agents = Führer zuerst, dann die Mitfahrer (zum Zeitpunkt der Wahl); arg {"entry", "floor"} – optional "lead"
## (die Etagentafel nennt ihn ausdrücklich: Fiel er aus der Gruppe, weil er inzwischen tot ist, fährt der Rest wie bisher ohne ihn).
## Keine Präambel – die Etagenwahl war nie ein Klickbefehl.
func _on_ride_lift(cmd) -> Dictionary:
	if _main == null or not (cmd.arg is Dictionary):
		return {"ok": false, "why": "no lift"}
	var arg: Dictionary = cmd.arg
	var lead: Variant = arg.get("lead", null)
	var owner: Variant = lead.get("owner_player") if lead is Object and is_instance_valid(lead) else null
	if owner == null or int(owner) != int(cmd.player):
		lead = cmd.agents[0]
	var companions: Array = []
	for agent in cmd.agents:
		if agent != lead:
			companions.append(agent)
	var ok: bool = _main.elevator_control.ride_group(lead, companions, arg.get("entry"), int(arg.get("floor", 0)), cmd.player)
	return {"ok": ok, "why": "" if ok else "elevator blocked"}


# ==============================================================================
#  TASTEN (bis Stufe 0 main._toggle_selected_weapons / _drop_selected_weapons / _quick_weapon)
# ==============================================================================

## TAB: Hat auch nur einer der Gruppe die Waffe gezogen, stecken alle weg, sonst ziehen alle. Ergebnis "draw" (für den Ton der
## Eingabestelle); ohne Bewaffnete kein "draw" (kein Ton, wie bisher).
func _on_toggle_draw(cmd) -> Dictionary:
	var armed: Array = []
	for agent in cmd.agents:
		if agent.is_alive() and agent.weapon_name != "":
			armed.append(agent)   # unbewaffnet (Waffe abgelegt) gibt es nichts zu ziehen
	if armed.is_empty():
		return {"armed": 0}
	var draw := true
	for agent in armed:
		if agent.weapon_drawn:
			draw = false
			break
	for agent in armed:
		agent.weapon_drawn = draw
	return {"armed": armed.size(), "draw": draw}


## STRG+TAB: Jeder der Gruppe legt seine Waffe vor sich ab (weapon_drops.drop_from). Wer im Wagen sitzt, liegt, schon mit leerer
## Hand dasteht oder gerade hockt, bleibt, wie er ist.
func _on_drop_weapons(cmd) -> Dictionary:
	var count := 0
	for agent in cmd.agents:
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.weapon_name == "" \
				or agent.place_down > 0.0:
			continue
		_main.weapon_drops.drop_from(agent)
		count += 1
	return {"dropped": count}


## STRG+1 … STRG+0: arg = Index in den getragenen Waffen jedes Agenten (agent.carried_weapons); gezogen. Ergebnis "announced"
## Multiplayer Stufe 2: QUICK_WEAPON ist ein ECHO-Verb – läuft auch beim Mitspieler lokal (siehe commands.ECHO_VERBS).
## = die erste Waffe, die jemand neu in die Hand nahm ("" = keiner – dann keine Ansage).
func _on_quick_weapon(cmd) -> Dictionary:
	var index := int(cmd.arg) if cmd.arg != null else -1
	var announced := ""
	for agent in cmd.agents:
		if not agent.is_alive():
			continue
		var ids: Array[String] = agent.carried_weapons()
		if index < 0 or index >= ids.size():
			continue
		var weapon_id: String = ids[index]
		if agent.weapon_name != weapon_id:
			agent.weapon_name = weapon_id
			if announced == "":
				announced = weapon_id
		agent.weapon_drawn = true
	return {"announced": announced}


# ==============================================================================
#  VORSCHAU (Multiplayer Stufe 2, 2026-11-18): Vorwärts-Modus des Mitspielers
# ==============================================================================
## Beim Mitspieler läuft ab GO kein Welt-Verb mehr selbst (commands.forward, VERTRAG 3.5) – die Wirkung rechnet der Host, die
## Agenten sind Puppen seiner Schnappschüsse. Für die SOFORTIGE lokale Rückmeldung (Lauf-Ton, Zielmarke, Etagentafel, Laufweg)
## sagt die Vorschau, welchen Zweig die Kette nehmen würde. Sie LIEST NUR: keine Präambel, kein Gang, kein move_to, kein Abbruch.
## Weicht der Host ab (Inventar voll, Wagen gesperrt, Ziel inzwischen tot), stimmt nur die Rückmeldung nicht – die Wirkung nicht.

## CLICK/MOVE: Zweig in der Reihenfolge von _on_click – Bombe → Leiche → Kellereingang → Aufzug (mit den Daten für die Tafel) →
## liegende Waffe → Wagen (Etagensperre wie dort) → Verfolgen → Gehen/Rennen. MOVE hat kein Ziel unter der Maus: gleich Gehen.
func preview_click(cmd) -> Dictionary:
	if _main == null or not cmd.point.is_finite():
		return {"ok": false, "why": "no point", "branch": "none"}
	var target: Vector3 = cmd.point
	if int(cmd.verb) == Command.CLICK:
		var arg: Dictionary = cmd.arg if cmd.arg is Dictionary else {}
		var hovered: Variant = cmd.target
		if cmd.has_flag(Command.F_HOVER_BOMB):
			return {"branch": "bomb", "point": target}
		var corpse: Variant = arg.get("corpse")
		if corpse is Object and is_instance_valid(corpse):
			return {"branch": "corpse", "point": target}
		var door: Variant = arg.get("entrance", Vector3.INF)
		if door is Vector3 and (door as Vector3).is_finite():
			return {"branch": "entrance", "point": target}
		# Aufzug: lift_click ist eine reine Abfrage (Stufe 0) – die Tafel öffnet main wie bisher, die Fahrt geht als RIDE_LIFT zum Host
		var lift: Dictionary = _main.elevator_control.lift_click(hovered, target, cmd.agents)
		if not lift.is_empty():
			return {"branch": "lift", "point": target, "lift": lift}
		if _is_drop(hovered):
			return {"branch": "pickup", "point": target, "walking_to": true}
		if _is_car(hovered):
			var car_ok := true
			for agent in cmd.agents:
				if _main.interiors.floor_of(agent) > 0 and not _main._on_roof_of(agent, hovered):
					car_ok = false
					break
			if car_ok:
				return {"branch": "vehicle", "point": target}
		if _followable(hovered, cmd.agents):
			return {"branch": "follow", "point": target, "person": hovered}
	var hit: Vector3 = cmd.hit if cmd.hit.is_finite() else target
	return {"branch": "move", "point": target, "upstairs": absf(target.y - hit.y) > 1.0}


func _preview_follow(cmd) -> Dictionary:
	if _main == null or not _followable(cmd.target, cmd.agents):
		return {"ok": false, "why": "no person", "branch": "none"}
	return {"branch": "follow", "person": cmd.target}


## BOARD/EXIT/DRIVE: Rückmeldung wie ein Klick auf einen Wagen (Lauf-Ton)
func _preview_vehicle(cmd) -> Dictionary:
	return {"branch": "vehicle", "point": cmd.point}


func _preview_pickup(cmd) -> Dictionary:
	if not _is_drop(cmd.target):
		return {"ok": false, "why": "no drop", "branch": "none"}
	return {"branch": "pickup", "walking_to": true}


func _preview_corpse(cmd) -> Dictionary:
	if not (cmd.target is Object) or not is_instance_valid(cmd.target):
		return {"ok": false, "why": "no corpse", "branch": "none"}
	return {"branch": "corpse"}


func _preview_entrance(cmd) -> Dictionary:
	if not cmd.point.is_finite():
		return {"ok": false, "why": "no entrance", "branch": "none"}
	return {"branch": "entrance", "point": cmd.point}


func _preview_bomb(cmd) -> Dictionary:
	if cmd.ray_dir == Vector3.ZERO:
		return {"ok": false, "why": "no ray", "branch": "none"}
	return {"branch": "bomb"}


## Liegende Waffe bzw. Koffer (weapon_drops.Drop) – am Feld erkannt, ohne weapon_drops.gd zu laden; schon aufgehobene zählen nicht
static func _is_drop(obj: Variant) -> bool:
	if not (obj is Object) or obj is Node or not is_instance_valid(obj):
		return false
	return obj.get("weapon_id") != null and obj.get("taken") == false


## Wagen (traffic.Car) – am Feld erkannt (type_name + node), ohne traffic.gd zu laden
static func _is_car(obj: Variant) -> bool:
	if not (obj is Object) or obj is Node or not is_instance_valid(obj):
		return false
	return obj.get("type_name") != null and obj.get("node") != null


## Bedingungen von follow_orders.follow (lebender Walker, mindestens ein freier Lebender der Gruppe außer ihm selbst, nicht im Wagen)
## und von _on_click (nie einem Gefolgsmann hinterher)
static func _followable(person: Variant, agents: Array) -> bool:
	if not (person is Node3D) or not is_instance_valid(person):
		return false
	if person.get("is_dead") == null or bool(person.get("is_dead")) or person.get("persuaded_by") != null:
		return false
	for agent in agents:
		if agent != person and agent.is_alive() and agent.in_vehicle == null:
			return true
	return false
