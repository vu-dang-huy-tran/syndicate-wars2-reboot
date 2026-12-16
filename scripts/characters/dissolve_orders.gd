extends "res://scripts/characters/persuade_orders.gd"
## dissolve_orders.gd – MOLECULAR DISSOLVER (MD-9) im Nahkampf (Wunsch 2026-09-26: „eine Nahkampfwaffe, das Opfer löst
## sich in Staub auf“).
##
## ABLAUF: Rechtsklick auf eine Person mit einem MD-9 in der Auswahl (combat.set_trigger -> _request_dissolve) schickt
## EINEN Agenten hin, jeder weitere Klick auf dasselbe Ziel einen mehr (siehe request) – derselbe Laufauftrag wie beim
## Persuadertron (persuade_orders.gd: Nachführen, Etagen, Zeitlimit, Abbruch per Linksklick), nur näher heran
## (STRIKE_REACH statt 1,9 m). Dort holt er aus und stößt mit kleinem Ausfallschritt zu (walker.stab). Im Augenblick des
## Treffers (HIT_AT) übernimmt combat.dissolve_now.
##
## VORN SCHWACH, HINTEN TÖDLICH (Nutzerwunsch 2026-10-11: „beim molecular dissolver wenn eine person von vorn damit
## attackiert wird, ist der schaden stark reduziert, von hinten ist diese waffe sehr stark“): Beim AUSHOLEN wird
## festgehalten, wo der Agent vom Körper des Opfers aus steht (Strike.front = Vision.front_dot). Später ginge das nicht:
## Wer die Klinge sieht, dreht sich im Ausholen (0,17 s) schon zur Flucht – jeder Stich von vorn zählte sonst als Stich in
## den Rücken. Von hinten: Tod ohne Umfallen, Zerfall zu Staub (effects/dissolve_fx.gd). Von vorn/seitlich: nur eine
## Wunde (weapon_stats "front_damage"/"flank_damage"), und der Agent STICHT NACH (siehe unten).
##
## TAKT: Zwischen zwei Stichen liegen mindestens weapon_stats "interval" Sekunden (0,6), je Agent – vorher wartet er
## neben dem Opfer (_wait). Ein weiterer Klick auf dasselbe Ziel lässt seinen Stoß in Ruhe (schickt nur einen mehr).
## NACHSETZEN: Überlebt das Opfer, geht der Agent nach dem Stoß von selbst wieder ran (_follow_up) – wer flieht, zeigt
## den Rücken, und der nächste Stich tötet. Höchstens MAX_STABS Stöße je Befehl, dann lässt er ab; Linksklick oder ein
## anderer Befehl bricht ab wie jeder Laufauftrag.
##
## Wer inzwischen zu weit weg ist (weggerannt, weggestoßen), wird verfehlt – dann läuft der Agent hinterher und setzt
## neu an. Abgebrochen wird wie beim Laufauftrag; ein Stoß, der schon läuft, wird nur noch zu Ende animiert.
## ZEUGEN: Mit dem Ausholen meldet combat.attack_started den Angriff (notoriety prüft, wer ihn im Sichtkegel hat).

const Vision = preload("res://scripts/characters/vision.gd")

const STRIKE_REACH := 1.25      # so nah geht er heran (Arm + Klinge + Ausfallschritt reichen ~1,1 m)
const STRIKE_STUCK := 1.8       # steckt die Navigation fest, reicht das
const STRIKE_MISS := 2.1        # beim Treffer weiter weg: verfehlt
const HIT_AT := 0.17            # Sekunden nach dem Ausholen trifft die Klinge (walker.STAB_THRUST)
const STRIKE_TIME := 0.42       # so lange dauert der ganze Stoß (walker.STAB_TIME)
const STAB_INTERVAL := 0.6      # Pause zwischen zwei Stichen, falls weapon_stats keine "interval" nennt
## So viele Stöße (Treffer und Fehlstöße) setzt ein Agent für EINEN Befehl an, dann lässt er ab. Von vorn braucht ein
## Passant (40 Lebenspunkte, "front_damage" 8) fünf – wer sich wehrt (Miliz 80), ist mit der Klinge von vorn nicht zu holen.
const MAX_STABS := 6
const MD_COLOR := Color(0.3, 0.85, 1.0)


## Ein Agent stößt gerade zu.
class Strike:
	var agent
	var target: Node3D
	var time := 0.0
	var hit := false
	var start_distance := 0.0   # Abstand beim Ausholen: wer im Ausholen noch losrennt, wird trotzdem erwischt
	var front := -1.0           # Vision.front_dot beim Ausholen: +1 Agent vor dem Opfer, -1 dahinter (combat.dissolve_now)
	var seen := false           # tödlicher Stich, beim Ausholen schon von jemandem gesehen (combat.stab_witnessed)
	var wounded := false        # getroffen und überlebt: nach dem Stoß nachsetzen (_follow_up)
	var count := 1              # der wievielte Stoß dieses Befehls (MAX_STABS)


var _strikes: Array[Strike] = []
var _last_stab := {}   # Agent -> Time.get_ticks_msec() des letzten Ausholens (Takt "interval")
var _combo := {}       # Agent -> {"target": Instanz-ID, "count": Stöße}: Stöße je Befehl (MAX_STABS); cancel löscht


func _init() -> void:
	name = "DissolveOrders"


## Trägt dieser Agent einen Molecular Dissolver? (Leere Hand abfangen: WeaponStats.of("") wäre die Uzi.)
static func is_dissolver(agent) -> bool:
	if agent == null or not is_instance_valid(agent):
		return false
	var weapon: String = agent.weapon_name
	return weapon != "" and String(WeaponStats.of(weapon).get("kind", "")) == "dissolve"


# ==============================================================================
#  HAKEN (siehe persuade_orders.gd)
# ==============================================================================

func _carries(agent) -> bool:
	return is_dissolver(agent)


func _check(agent, target) -> String:
	return _combat.dissolve_check(agent, target)


func _reach() -> float:
	return STRIKE_REACH


func _reach_stuck() -> float:
	return STRIKE_STUCK


func _mark_color() -> Color:
	return MD_COLOR


## Klinge erst beim Ankommen ziehen (_arrive), nicht schon auf 3,5 m: Eine gezogene Klinge sieht jeder
## (bystanders.looks_like_weapon), und ein Unbewaffneter rennt dann mit 5,7 m/s davon – der Agent (6 m/s) holte ihn
## nie mehr ein (Prüfbefund 2026-09-26). So bleibt nur das Ausholen (0,17 s) zum Weglaufen.
func _draw_at() -> float:
	return 0.0


## Nichts zu erklären: Wen man nicht auflösen kann (tot, im Wagen), dessen Klick läuft als
## gewöhnlicher Klick weiter.
func _refuse(_reason: String, _agents = null) -> bool:
	return false


func _explain(_reason: String, _who = null) -> void:
	pass


## Ein eigener Gefolgsmann ist kein „verlorenes“ Ziel (anders als beim Persuadertron): Die Klinge darf auch ihn.
func _target_gone(order: Order, agent) -> bool:
	var target = order.target   # untypisiert: kann schon freigegeben sein
	if target == null or not is_instance_valid(target):
		return true
	if target.is_dead or target.is_down or target.displaced or target.in_vehicle != null:
		return true
	return target.global_position.distance_to(agent.global_position) > LOST


## Angekommen: stehen bleiben, Klinge in die Hand, ausholen. Getroffen wird in _update_strike.
func _arrive(agent, target: Node3D) -> void:
	agent.move_to(agent.global_position)
	# In der Hocke (Waffe aufheben/ablegen) läuft keine Stoß-Animation – der Treffer käme ohne Stoß. Warten und neu
	# ansetzen: Der Laufauftrag ruft _arrive wieder, sobald er steht. Wartend, nicht hinterher (move_to schöbe ihn ins
	# Opfer), und mit der Hand, wie sie IST – vorher hieß drawn = true mit weggesteckter Klinge für _update „weggesteckt =
	# lass es“, und der Auftrag fiel im nächsten Takt still weg (Review 2026-10-19).
	if agent.place_down > 0.0:
		_wait(agent, target, agent.weapon_drawn)
		return
	_combat.draw_weapon(agent)
	if _check(agent, target) != "":
		return
	# Der letzte Stich ist noch keine "interval" Sekunden her: daneben stehen bleiben, der nächste Takt setzt neu an
	if _cooling(agent):
		_wait(agent, target)
		return
	var strike := Strike.new()
	strike.agent = agent
	strike.target = target
	var gap: Vector3 = target.global_position - agent.global_position
	strike.start_distance = Vector2(gap.x, gap.z).length()
	# Vorn oder hinten JETZT, vor dem Ausholen – nicht erst beim Treffer (siehe oben)
	strike.front = Vision.front_dot(target, agent.global_position)
	# Zeugen ebenfalls JETZT (nur wenn der Stich tödlich wird): Wer das Ausholen sieht, flieht und dreht sich bis zum
	# Treffer weg – gesehen hat er den Mord trotzdem (combat.dissolve_now, unseen_kill). Mehrere Agenten an einem Opfer:
	# Stöße anderer, die vor diesem treffen, zählen schon mit – sonst wird erst der zweite Stich tödlich und gälte als
	# ungesehen, obwohl jeder beide Ausholbewegungen sah (Review 2026-10-19).
	var pending := 0.0
	for other in _strikes:
		if other.target == target and not other.hit and is_instance_valid(other.agent):
			pending += _combat.stab_damage(WeaponStats.of(other.agent.weapon_name), other.front)
	strike.seen = _combat.stab_witnessed(agent, target, strike.front, pending)
	strike.count = _count_stab(agent, target)
	_strikes.append(strike)
	_last_stab[agent] = Time.get_ticks_msec()
	agent.stab(target.global_position - agent.global_position)
	_combat.attack_started.emit(agent, target)


# ==============================================================================
#  AUFTRÄGE UND STÖSSE
# ==============================================================================

## JEDER KLICK EIN AGENT MEHR (Nutzer 2026-10-19: „wenn ich einen Agenten losschicke, der gerade diesen Stichbefehl
## ausführt, und nochmal draufklicke mit Rechtsklick, dann soll noch ein Agent losgeschickt werden“): Der erste Rechtsklick
## schickt wie bisher EINEN Agenten – den nächsten freien MD-9-Träger der Auswahl (persuade_orders.request). Jeder weitere
## Klick auf dasselbe Ziel schickt den nächsten dazu, bis alle Ausgewählten dran sind. Vorher endete hier jeder weitere
## Klick, sobald irgendjemand auf das Ziel angesetzt war.
## Wer schon dran ist (unterwegs, wartend, mitten im Stoß), bleibt unberührt: Sein Stoß beginnt nicht neu (sonst ein
## Stich alle 0,17 s bei schnellem Klicken), Takt und Stoßzahl (MAX_STABS) laufen weiter.
## Wer kommt: der nächste FREIE Agent (ohne Auftrag); sind alle anderen beschäftigt, der nächste, der gerade ein ANDERES
## Ziel hat – er lässt es fallen (wie beim ersten Klick in persuade_orders.request).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls (combat: Abzug-Gruppe); null = Auswahl des lokalen Trupps.
func request(target: Node3D, agents = null) -> bool:
	if target == null or not is_instance_valid(target) or _squad == null or _combat == null:
		return false
	var pick := _pick(target, [], agents)
	if not pick["taken"]:
		return _refuse(String(pick["reason"]), agents)
	var agent = pick["agent"]
	if agent != null:
		_send(agent, target)
	_mark(target)   # auch wenn alle Ausgewählten schon dran sind: der Klick bleibt kein Schuss
	return true


## HALTEN (combat._hold_all, Nutzer 2026-10-19: „Sobald ich die rechte Maustaste gedrückt halte, sollen alle Agents
## schießen“): JEDER ausgewählte MD-9-Träger auf dieses Ziel, nicht nur der nächste. Wer schon dran ist, bleibt, wie er ist.
## Jeder Agent höchstens einmal (sent): _update(order, 0.0) in _send kann einen Auftrag sofort wieder verwerfen – ohne die
## Liste nähme _pick ihn gleich wieder. agents wie bei request (Multiplayer Stufe 0, 2026-11-17).
func request_all(target: Node3D, agents = null) -> void:
	if target == null or not is_instance_valid(target) or _squad == null or _combat == null:
		return
	var sent: Array = []
	for _i in _candidates(agents).size():
		var agent = _pick(target, sent, agents)["agent"]
		if agent == null:
			break
		sent.append(agent)
		_send(agent, target, sent.size() == 1)
	if not sent.is_empty():
		_mark(target)


## Der nächste Agent für dieses Ziel: {"taken": irgendein Ausgewählter könnte (oder ist schon dran), "reason": warum keiner
## kann, "agent": wer jetzt geht – null, wenn alle Ausgewählten schon dran sind}. skip: diese nicht nehmen.
## agents: die Agenten des Befehls (null = Auswahl des lokalen Trupps; Multiplayer Stufe 0, 2026-11-17).
func _pick(target: Node3D, skip: Array, agents = null) -> Dictionary:
	var reason := ""
	var taken := false
	var best = null
	var best_free = null
	var best_d := INF
	var best_free_d := INF
	for agent in _candidates(agents):
		var why: String = _check(agent, target)
		if why != "":
			if reason == "" or reason == "hard":
				reason = why
			continue
		taken = true
		if _on_target(agent, target) or skip.has(agent):
			continue
		var d: float = agent.global_position.distance_to(target.global_position)
		if d < best_d:
			best_d = d
			best = agent
		if not has_order(agent) and d < best_free_d:
			best_free_d = d
			best_free = agent
	return {"taken": taken, "reason": reason, "agent": best_free if best_free != null else best}


## Diesen Agenten auf das Ziel ansetzen – sein bisheriges Ziel lässt er fallen.
func _send(agent, target: Node3D, sound := true) -> void:
	cancel(agent)
	_free_agent(agent)
	var order := Order.new()
	order.agent = agent
	order.target = target
	order.mark = MARK_EVERY
	order.drawn = agent.weapon_drawn
	_orders.append(order)
	agent.move_to(target.global_position)
	order.repath = REPATH
	if sound and sfx != null:
		_go_there(agent)   # Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten (persuade_orders._go_there)
	_update(order, 0.0)    # steht er schon daneben: gleich ausholen


## AGGRESSIONS-REGLER (agent_stance.gd, ganz rechts mit MD-9): diesen Agenten ohne Klick auf ein Opfer ansetzen – derselbe Gang wie nach
## einem Rechtsklick, nur ohne „Go there“-Ton und ohne Zielmarke. Lehnt _check ab, passiert nichts (false).
func send_auto(agent, target: Node3D) -> bool:
	if agent == null or not is_instance_valid(agent) or target == null or not is_instance_valid(target):
		return false
	if _check(agent, target) != "":
		return false
	if _on_target(agent, target):
		return true
	_send(agent, target, false)
	return true


## Ist dieser Agent schon auf genau dieses Ziel angesetzt (Laufauftrag oder laufender Stoß)?
func _on_target(agent, target: Node3D) -> bool:
	for order in _orders:
		if order.agent == agent and order.target == target:
			return true
	for strike in _strikes:
		if strike.agent == agent and strike.target == target:
			return true
	return false


func cancel(agent) -> void:
	super(agent)
	for strike in _strikes.duplicate():
		if strike.agent == agent:
			_strikes.erase(strike)
	_combo.erase(agent)   # ein neuer Befehl zählt seine Stöße von vorn


func has_order(agent) -> bool:
	if super(agent):
		return true
	for strike in _strikes:
		if strike.agent == agent:
			return true
	return false


## Während des Stoßes schaut der Agent auf sein Ziel (combat._persuade_focus).
func target_of(agent):
	for strike in _strikes:
		if strike.agent == agent:
			return strike.target if is_instance_valid(strike.target) else null
	return super(agent)


## Opfer des laufenden Stoßes dieses Agenten (oder null). Für notoriety (SEEN_DRAWN_FLOOR): Während des Stoßes ist die
## gezogene Klinge ein Angriff (attack_started), keine „gezeigte Waffe“ – und das Opfer direkt am Agenten kein Zeuge dafür.
func strike_target(agent):
	for strike in _strikes:
		if strike.agent == agent and is_instance_valid(strike.target):
			return strike.target
	return null


func _process(delta: float) -> void:
	super(delta)
	if _strikes.is_empty():
		return
	for strike in _strikes.duplicate():
		_update_strike(strike, delta)


func _update_strike(strike: Strike, delta: float) -> void:
	if not _strikes.has(strike):
		return
	strike.time += delta
	var agent = strike.agent
	if not strike.hit:
		if _agent_unable(agent) or not _carries(agent) or not agent.weapon_drawn:
			_strikes.erase(strike)   # umgeworfen, gewechselt, weggesteckt: kein Treffer
			return
		if strike.time >= HIT_AT:
			strike.hit = true
			var target = strike.target   # untypisiert: kann schon freigegeben sein
			if target != null and is_instance_valid(target) and _check(agent, target) == "":
				var to: Vector3 = target.global_position - agent.global_position
				var reach := maxf(STRIKE_MISS, strike.start_distance + 1.0)   # losgerannt im Ausholen: noch dran
				if Vector2(to.x, to.z).length() <= reach and absf(to.y) < REACH_HEIGHT:
					var landed: bool = _combat.dissolve_now(agent, target, strike.front, strike.seen)
					strike.wounded = landed and is_instance_valid(target) and not target.is_dead
				elif strike.count < MAX_STABS:
					_chase(agent, target)   # verfehlt: hinterher und neu ansetzen
	if strike.time >= STRIKE_TIME:
		_strikes.erase(strike)
		if strike.wounded:
			_follow_up(strike)


## Getroffen, aber nicht tot: nach dem Stoß gleich wieder ran – stehen bleiben sähe aus, als hätte der Agent aufgegeben,
## und ein Opfer, das flieht, dreht ihm den Rücken zu. Nur solange der Agent noch kann und das Ziel noch taugt.
func _follow_up(strike: Strike) -> void:
	var agent = strike.agent
	var target = strike.target   # untypisiert: kann schon freigegeben sein
	if strike.count >= MAX_STABS or _agent_unable(agent) or not _carries(agent) or not agent.weapon_drawn:
		return
	if target == null or not is_instance_valid(target) or target.is_dead or target.has_meta("dissolving"):
		return
	if _check(agent, target) != "":
		return
	for order in _orders:
		if order.agent == agent:
			return   # schon unterwegs (neuer Befehl)
	# Steht das Opfer noch in Reichweite (wehrt sich, steht starr), bleibt er stehen und sticht im nächsten Takt nach;
	# sonst hinterher
	var to: Vector3 = target.global_position - agent.global_position
	if Vector2(to.x, to.z).length() <= STRIKE_REACH:
		_wait(agent, target)
	else:
		_chase(agent, target)


## Hinterher: ein frischer Laufauftrag mit schon gezogener Klinge.
func _chase(agent, target: Node3D) -> void:
	var order := Order.new()
	order.agent = agent
	order.target = target
	order.drawn = true
	order.mark = MARK_EVERY
	order.repath = REPATH
	_orders.append(order)
	agent.move_to(target.global_position)


## Warten, bis der Takt den nächsten Stich erlaubt: derselbe Laufauftrag, aber OHNE loszulaufen – er steht ja schon
## daneben (ein move_to aufs Opfer schöbe ihn in es hinein). repath 0: Läuft das Opfer im nächsten Takt weg, geht er
## sofort hinterher statt erst nach REPATH. drawn: die Klinge ist schon in der Hand (sonst: Warten in der Hocke, _arrive).
func _wait(agent, target: Node3D, drawn := true) -> void:
	var order := Order.new()
	order.agent = agent
	order.target = target
	order.drawn = drawn
	order.mark = MARK_EVERY
	order.repath = 0.0
	_orders.append(order)


## Ist der letzte Stich dieses Agenten noch keine weapon_stats "interval" Sekunden her?
func _cooling(agent) -> bool:
	if not _last_stab.has(agent):
		return false
	var interval := float(WeaponStats.of(agent.weapon_name).get("interval", STAB_INTERVAL))
	return Time.get_ticks_msec() - int(_last_stab[agent]) < int(interval * 1000.0)


## Der wievielte Stoß auf dieses Ziel in diesem Befehl (zählt mit, cancel setzt zurück).
func _count_stab(agent, target: Node3D) -> int:
	var id := target.get_instance_id()
	var count := 1
	if _combo.has(agent):
		var combo: Dictionary = _combo[agent]
		if int(combo["target"]) == id:
			count = int(combo["count"]) + 1
	_combo[agent] = {"target": id, "count": count}
	return count
