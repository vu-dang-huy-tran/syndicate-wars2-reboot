extends Node
## commands.gd – DER BEFEHLSWEG (Multiplayer Stufe 0, 2026-11-17). Knoten "Commands" unter main. Jede Spielerhandlung kommt
## als Befehlsobjekt (command.gd) hierher und geht an den Handler ihres Verbs (verbs_world, verbs_agent, combat …).
## Stufe 0 führt jeden Befehl SOFORT an der Aufrufstelle aus (kein Warteschlangen-Bild) – Drücken und Loslassen im selben Bild
## und „Halten = alle“ bleiben damit wie bisher. Später (Stufe 1/2) hängt sich hier das Senden an den Host ein.
##
## Ablauf von execute (VERTRAG 2.5, in dieser Reihenfolge):
## 1. cmd.player braucht einen registrierten Trupp (Squads).
## 2. agents: nur gültige Agenten mit owner_player == cmd.player, Reihenfolge erhalten; Gruppen-Verben zusätzlich lebend und
##    nicht im OP (= Filter von squad.selected_agents(), also idempotent); leere Gruppe → abgelehnt ("no agents").
##    AUSNAHME FIRE_PRESS/AIM: aim.group nur nach Besitzer gefiltert (Psycho/OP unangetastet), leer erlaubt.
## 3. target: freigegebenes Objekt → null; target_id = NetIds.ensure_id(target).
## 4. FIRE_PRESS/AIM: KOOP-Regel – zeigt aim.walker auf einen Agenten DESSELBEN Teams, wird das Ziel gelöscht (Punkt bleibt).
##    VS PC 1.0 (E3) (2026-11-23): direkt danach die NEBEL-SPERRE L2 – steht aim.walker für das Team von cmd.player gerade im
##    Nebel (angemeldete Partie: gate.fog_hidden), wird das Ziel ebenso gelöscht (Punkt bleibt) und je Spieler gezählt
##    (fog_rejects). Gilt für JEDEN Spieler; ohne angemeldete Partie (Einzelspieler) aus.
## 5. serial vergeben, Ringpuffer (64), Handler rufen, Ergebnis zurück (mindestens {"ok": true}).
##    VS PC 1.0 (E3) (2026-11-23): vorher zählt jeder bestandene Befehl in die BEFEHLSRATEN seines Spielers (rates(), ein Zähler
##    für alle; nur Statistik, keine Regel).
## Ausführer-Regel: Ein Handler liest nichts Lokales (Kamera, Hover, Auswahl, Input, Wanduhr für Eingabe-Logik). Lokale
## Rückmeldung (Ton, Marker, Tafel) macht die Eingabestelle anhand des Ergebnisses, nur für Squads.LOCAL_PLAYER.
## Keine Knotenverweise in statischen Feldern: das Register nur als WeakRef, die Handler (Callables) am Knoten. Kein print.

const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Command = preload("res://scripts/net/command.gd")
const Agent = preload("res://scripts/characters/agent.gd")

const RING_SIZE := 64

static var _reg: WeakRef = null
## Multiplayer Stufe 1 (2026-11-17): ABGRIFF – die Netz-Sitzung des Mitspielers hört jeden lokal gültigen Befehl mit
## (on_local_command) und schickt ihn an den Host. Nur als WeakRef (kein Knoten in static var); null = aus (Einzelspieler).
static var _tap: WeakRef = null
## Multiplayer Stufe 1: SPERRLISTE (Verb -> true, keine Knoten) – im Mehrspieler abgelehnte Verben (SELL, UPGRADE).
## Leer im Einzelspieler; je Befehl kostet sie dann eine Leerprüfung.
static var denied := {}
## Versus 0.9 (E1) (2026-11-22): Grund, den _check für ein gesperrtes Verb liefert (set_denied; Versus: „VERSUS USES MATCH CREDITS“)
static var denied_why := "not in multiplayer"
## Multiplayer Stufe 2 (2026-11-18): VORWÄRTS-MODUS des Mitspielers (VERTRAG 3.5). Ab GO ist die Welt beim Mitspieler Puppe des
## Hosts: Ein Befehl wird geprüft, in den Ringpuffer gelegt und über den Abgriff an den Host geschickt – der echte Handler läuft
## NICHT (sonst entstünde beim Mitspieler ein eigenes Gefecht, ein eigener Laufweg …). Statt seines Ergebnisses liefert eine
## VORSCHAU (register_preview, liest nur) den Zweig für die lokale Rückmeldung (Ton, Zielmarke, Etagentafel). Ausnahme ECHO_VERBS:
## reine Agenten-Zustände ohne Weltwirkung (Waffe ziehen/wählen, Haltung, Inventar umräumen) laufen lokal UND gehen zum Host –
## weicht das ab, überschreibt der AGENT-STATE des Hosts. Die Sitzung schaltet um (net_session: GO an, _untap aus); Einzelspieler
## und Host: forward bleibt false, je Befehl eine bool-Prüfung mehr.
const ECHO_VERBS := [20, 22, 40, 43, 44, 46, 47, 48]   # TOGGLE_DRAW, QUICK_WEAPON, AGENT_DRAW, STANCE, TAKE_IN_HAND, LOAD_SPARE, MOVE_ITEM, CARGO_TO_HAND
static var forward := false

## VS PC 1.0 (E3) (2026-11-23): NEBEL-SPERRE L2 (Vertrag scratchpad e3/VERTRAG.md 6). Die Partie meldet sich dort an, wo die
## Regeln gerechnet werden (MatchVersus.setup), und in _exit_tree wieder ab. Nur als WeakRef (kein Knoten in static var);
## null = aus (Einzelspieler, Koop). Die Sperre fragt NUR gate.fog_hidden(player, id) – den Teamnebel, den jeder Spieler sieht.
static var _fog_gate: WeakRef = null
static var _fog_rej := {}            # Spieler (int) -> gelöschte Ziele seit der Anmeldung dieser Partie
## VS PC 1.0 (E3) (2026-11-23): BEFEHLSRATEN (Eichung Z. 14, EIN Zähler für alle Spieler – Mensch und Computer gleich).
## Gezählt wird jedes bestandene Verb außer AIM, FIRE_RELEASE, CANCEL_TRIGGER (Zielen und Loslassen kosten keine Aufmerksamkeit);
## STANCE höchstens einmal je RATE_STANCE_S (Reglerziehen schickt Dutzende); FIRE_PRESS auf dasselbe Ziel wie der letzte
## FIRE_PRESS dieses Spielers binnen RATE_FIRE_SAME_S zählt nicht (Nachdrücken auf dasselbe Ziel). Fenster je RATE_WIN_S auf
## der REGISTER-UHR (_clock_s = Summe der _process-delta des registrierten Knotens, steht in der Pause); leere Fenster trägt der
## nächste Befehl bzw. rates() bis „jetzt“ nach; ein geschlossenes Fenster geht mit seiner Zahl ins Histogramm 0..15.
## Kein Knoten, keine Zufallszahl; je Befehl eine Wörterbuch-Abfrage.
const RATE_WIN_S := 2.0
const RATE_HIST := 16                # Fächer 0..15 (das letzte = 15 und mehr)
const RATE_STANCE_S := 0.5
const RATE_FIRE_SAME_S := 2.0
static var _clock_s := 0.0           # Register-Uhr (s)
static var _rate_from := 0           # erstes Fenster seit reset_rates (alle Spieler zählen ab demselben Fenster)
## Spieler -> {"w": offenes Fenster, "n": Zahl darin, "hist": PackedInt32Array(RATE_HIST), "windows", "sum", "peak",
## "stance_s": letzter gezählter STANCE, "fire_id"/"fire_s": Ziel und Zeit des letzten FIRE_PRESS}
static var _rates := {}
## E4a (2026-11-23), Vertrag e4 2 (6): hat _count_rate den LETZTEN ausgeführten Befehl gezählt? (gesetzt in _execute nach der
## Ratenzählung; ein abgelehnter Befehl = false). Nur Zählen, keine Regel – die Hand der Computer spiegelt damit den Zähler.
static var _last_counted := false

var _handlers := {}          # Verb (int) -> Callable(cmd) -> Dictionary
var _previews := {}          # Multiplayer Stufe 2: Verb (int) -> Callable(cmd) -> Dictionary (Vorschau im Vorwärts-Modus)
var _ring: Array = []        # die letzten RING_SIZE Befehle (Tests)
var _ring_at := 0            # nächster Schreibplatz
var _serial := 0


func _init() -> void:
	name = "Commands"


func _exit_tree() -> void:
	if _reg != null and _reg.get_ref() == self:
		_reg = null
		forward = false   # Multiplayer Stufe 2: mit dem Befehlsweg der Partie endet auch ihr Vorwärts-Modus (statisch)
		# VS PC 1.0 (E3) (2026-11-23): mit dem Register enden Nebel-Sperre und Befehlsraten (statisch)
		_fog_gate = null
		_fog_rej.clear()
		_rates.clear()
		_clock_s = 0.0
		_rate_from = 0
		_last_counted = false   # E4a (2026-11-23)
	_handlers.clear()
	_previews.clear()
	_ring.clear()


## VS PC 1.0 (E3) (2026-11-23): Register-Uhr der Befehlsraten – nur der registrierte Knoten zählt (steht in der Pause still)
func _process(delta: float) -> void:
	if _reg != null and _reg.get_ref() == self:
		_clock_s += delta


## Legt den Befehlsweg unter main an (idempotent) und liefert ihn
static func ensure(main: Node) -> Node:
	var found := _register()
	if found != null:
		return found
	if main == null or not is_instance_valid(main):
		return null
	var node: Node = new()
	main.add_child(node)
	_reg = weakref(node)
	return node


static func _register() -> Node:
	if _reg == null:
		return null
	var reg: Variant = _reg.get_ref()
	if reg == null or not is_instance_valid(reg):
		return null
	return reg


## Handler eines Verbs: handler(cmd) -> Dictionary. Fehlt der Befehlsweg, entsteht er unter der laufenden Szene (main).
static func register(verb: int, handler: Callable) -> void:
	var reg = _register()
	if reg == null:
		var tree := Engine.get_main_loop() as SceneTree
		reg = ensure(tree.current_scene if tree != null else null)
	if reg == null:
		return
	reg._handlers[verb] = handler


## Befehl ausführen (synchron). {"ok": false, "why": …} bei Ablehnung, sonst das Ergebnis des Handlers.
static func execute(cmd) -> Dictionary:
	var reg = _register()
	if reg == null:
		return {"ok": false, "why": "no commands"}
	return reg._execute(cmd)


## "" = gültig (ohne Ausführung, für Tests), sonst der Ablehnungsgrund
static func validate(cmd) -> String:
	var reg = _register()
	if reg == null:
		return "no commands"
	return str(reg._check(cmd, false))


## Abgriff setzen (Multiplayer Stufe 1): node.on_local_command(cmd, result) nach jedem gültig ausgeführten Befehl; null = aus
static func set_tap(node: Node) -> void:
	_tap = weakref(node) if node != null and is_instance_valid(node) else null


## Sperrliste setzen (Multiplayer Stufe 1): diese Verben lehnt _check mit why ab (Vorgabe "not in multiplayer"); [] = keine
## Sperre. Versus 0.9 (E1) (2026-11-22): why neu – net_session sperrt im Versus SELL/UPGRADE/HQ/JOB mit „VERSUS USES MATCH CREDITS“.
static func set_denied(verbs: Array, why := "not in multiplayer") -> void:
	denied.clear()
	denied_why = why
	for v in verbs:
		denied[int(v)] = true


## Vorwärts-Modus an/aus (Multiplayer Stufe 2, VERTRAG 3.5) – net_session beim Mitspieler: GO an, _untap aus
static func set_forward(on: bool) -> void:
	forward = on


## Vorschau eines Verbs für den Vorwärts-Modus (Multiplayer Stufe 2): handler(cmd) -> Dictionary wie der echte Handler ("branch"
## und die Daten der lokalen Rückmeldung), darf NICHTS ändern. Am Register-Knoten wie register; fehlt er, entsteht er.
static func register_preview(verb: int, handler: Callable) -> void:
	var reg = _register()
	if reg == null:
		var tree := Engine.get_main_loop() as SceneTree
		reg = ensure(tree.current_scene if tree != null else null)
	if reg == null:
		return
	reg._previews[verb] = handler


## Die letzten n Befehle, älteste zuerst (Tests; Ringpuffer der letzten 64)
static func last(n := 16) -> Array:
	var reg = _register()
	if reg == null:
		return []
	return reg._last(n)


## VS PC 1.0 (E3) (2026-11-23): Nebel-Sperre an (node mit fog_hidden(player, id), die Partie) bzw. aus (null). Eine NEUE Partie
## beginnt ihre Zählung (fog_rejects) bei 0; abmelden lässt die Zahlen stehen (Endschirm, Protokoll lesen sie danach).
static func set_fog_gate(node: Object) -> void:
	if node == null or not is_instance_valid(node) or not node.has_method("fog_hidden"):
		_fog_gate = null
		return
	var cur: Variant = _fog_gate.get_ref() if _fog_gate != null else null
	if cur != node:
		_fog_rej.clear()
	_fog_gate = weakref(node)


## VS PC 1.0 (E3) (2026-11-23): gelöschte Ziele je Spieler (Kopie {player: n}) – Soll für Computerplätze 0
static func fog_rejects() -> Dictionary:
	return _fog_rej.duplicate()


## VS PC 1.0 (E3) (2026-11-23): Befehlsraten je Spieler {player: {"windows": geschlossene 2-s-Fenster, "mean_s": Befehle/s,
## "p50_2s"/"p90_2s": Befehle je 2-s-Fenster (Median, 90. Perzentil), "peak_2s": höchste Zahl in einem Fenster (auch im
## offenen)}}. Trägt leere Fenster bis „jetzt“ nach (wie der nächste Befehl es täte).
static func rates() -> Dictionary:
	var out := {}
	var w_now := _rate_window()
	for p in _rates.keys():
		var r: Dictionary = _rates[p]
		_rate_roll(r, w_now)
		var windows := int(r["windows"])
		var hist: PackedInt32Array = r["hist"]
		var mean := float(r["sum"]) / (float(windows) * RATE_WIN_S) if windows > 0 else 0.0
		out[p] = {"windows": windows, "mean_s": mean, "p50_2s": _hist_at(hist, windows, 0.5),
				"p90_2s": _hist_at(hist, windows, 0.9), "peak_2s": maxi(int(r["peak"]), int(r["n"]))}
	return out


## E4a (2026-11-23), Vertrag e4 2 (6): wurde der zuletzt ausgeführte Befehl in die Befehlsraten gezählt? (AIM, FIRE_RELEASE,
## CANCEL_TRIGGER, ein STANCE binnen RATE_STANCE_S, ein Nachdrücken auf dasselbe Ziel und jeder abgelehnte Befehl: false). Gilt für
## jeden Spieler gleich; die Hand der Computer gleicht damit ihren Spitzenzähler an den Zähler hier an (nur Zählen, keine Regel).
static func last_counted() -> bool:
	return _last_counted


## VS PC 1.0 (E3) (2026-11-23): Raten neu beginnen (MatchVersus bei GO): Register-Uhr 0, alle Spieler ab demselben Fenster
static func reset_rates() -> void:
	_rates.clear()
	_clock_s = 0.0
	_rate_from = 0


## VS PC 1.0 (E3) (2026-11-23): Nummer des laufenden 2-s-Fensters der Register-Uhr
static func _rate_window() -> int:
	return int(floor(_clock_s / RATE_WIN_S))


## VS PC 1.0 (E3) (2026-11-23): einen bestandenen Befehl zählen (Regeln oben bei _rates)
static func _count_rate(cmd) -> void:
	var verb := int(cmd.verb)
	if verb == Command.AIM or verb == Command.FIRE_RELEASE or verb == Command.CANCEL_TRIGGER:
		return
	var player := int(cmd.player)
	var got: Variant = _rates.get(player)
	var r: Dictionary
	if got == null:
		r = {"w": _rate_from, "n": 0, "hist": PackedInt32Array(), "windows": 0, "sum": 0, "peak": 0,
				"stance_s": -INF, "fire_id": -1, "fire_s": -INF}
		var hist: PackedInt32Array = r["hist"]
		hist.resize(RATE_HIST)
		hist.fill(0)
		r["hist"] = hist
		_rates[player] = r
	else:
		r = got
	if verb == Command.STANCE:
		if _clock_s - float(r["stance_s"]) < RATE_STANCE_S:
			return
		r["stance_s"] = _clock_s
	elif verb == Command.FIRE_PRESS:
		var tid := _fire_target(cmd)
		var same := tid == int(r["fire_id"]) and _clock_s - float(r["fire_s"]) < RATE_FIRE_SAME_S
		r["fire_id"] = tid
		r["fire_s"] = _clock_s
		if same:
			return
	_rate_roll(r, _rate_window())
	r["n"] = int(r["n"]) + 1
	_last_counted = true   # E4a (2026-11-23), 2 (6): dieser Befehl ist gezählt


## VS PC 1.0 (E3) (2026-11-23): Ziel eines FIRE_PRESS für die Rate – die Figur bzw. das Fahrzeug im Schnappschuss (nach Koop-Regel
## und Nebel-Sperre), sonst target_id; 0 = Punktschuss
static func _fire_target(cmd) -> int:
	var aim = cmd.aim
	if aim != null and aim is Object and aim.has_method("target_node"):
		var t = aim.target_node()
		if t != null:
			var id := NetIds.of(t)
			if id != 0:
				return id
	return int(cmd.target_id)


## VS PC 1.0 (E3) (2026-11-23): Fenster bis w_now schließen – das offene mit seiner Zahl, dazwischen leere mit 0
static func _rate_roll(r: Dictionary, w_now: int) -> void:
	var w := int(r["w"])
	if w_now <= w:
		return
	var n := int(r["n"])
	var empty := w_now - w - 1
	var hist: PackedInt32Array = r["hist"]
	hist[mini(n, RATE_HIST - 1)] += 1
	if empty > 0:
		hist[0] += empty
	r["hist"] = hist
	r["windows"] = int(r["windows"]) + 1 + empty
	r["sum"] = int(r["sum"]) + n
	r["peak"] = maxi(int(r["peak"]), n)
	r["w"] = w_now
	r["n"] = 0


## VS PC 1.0 (E3) (2026-11-23): Wert des Histogramms beim Anteil q (kleinste Zahl k mit Summe(0..k) ≥ q × windows); 0 ohne Fenster
static func _hist_at(hist: PackedInt32Array, windows: int, q: float) -> int:
	if windows <= 0:
		return 0
	var need := q * float(windows)
	var acc := 0
	for k in hist.size():
		acc += hist[k]
		if float(acc) >= need:
			return k
	return hist.size() - 1


func _execute(cmd) -> Dictionary:
	_last_counted = false   # E4a (2026-11-23), 2 (6): abgelehnt oder nicht gezählt = false; _count_rate setzt es beim Zählen
	var why := _check(cmd, true)
	if why != "":
		return {"ok": false, "why": why}
	_count_rate(cmd)   # VS PC 1.0 (E3) (2026-11-23): Befehlsraten (nur Statistik)
	_serial += 1
	cmd.serial = _serial
	if _ring.size() < RING_SIZE:
		_ring.append(cmd)
	else:
		_ring[_ring_at] = cmd
	_ring_at = (_ring_at + 1) % RING_SIZE
	var result: Variant
	if forward and not ECHO_VERBS.has(int(cmd.verb)):
		result = _preview(cmd)   # Multiplayer Stufe 2: Mitspieler – Wirkung beim Host, hier nur die Vorschau (Abgriff unten wie bisher)
	else:
		var handler: Callable = _handlers[int(cmd.verb)]
		result = handler.call(cmd)
	if not (result is Dictionary):
		result = {"ok": true}   # Multiplayer Stufe 1: auch ohne Ergebnis des Handlers durch den Abgriff (unten)
	var out: Dictionary = result
	if not out.has("ok"):
		out["ok"] = true
	if _tap != null:
		var t: Variant = _tap.get_ref()
		if t != null:
			t.on_local_command(cmd, out)
	return out


## Vorwärts-Modus (Multiplayer Stufe 2): Ergebnis der Vorschau des Verbs, ohne Vorschau {"ok": true, "branch": "forwarded"} –
## ok, damit Eingabestellen mit Ersatzweg (combat._fire, elevator_control) nicht selbst ausführen.
func _preview(cmd) -> Dictionary:
	var preview: Variant = _previews.get(int(cmd.verb))
	if preview is Callable and (preview as Callable).is_valid():
		var out: Variant = (preview as Callable).call(cmd)
		if out is Dictionary:
			return out
	return {"ok": true, "branch": "forwarded"}


## Prüft (und bei apply: bereinigt) einen Befehl nach den Schritten 1–4. "" = gültig.
func _check(cmd, apply: bool) -> String:
	if cmd == null or cmd.get("verb") == null:
		return "no command"
	var verb := int(cmd.verb)
	if not _handlers.has(verb):
		return "no handler"
	var handler: Callable = _handlers[verb]
	if not handler.is_valid():
		return "no handler"
	if not denied.is_empty() and denied.has(verb):
		return denied_why   # Versus 0.9 (E1) (2026-11-22): Grund aus set_denied
	var player := int(cmd.player)
	var squad = Squads.squad_of_player(player)
	if squad == null:
		return "unknown player"
	# 2. Agenten
	var group := Command.is_group_verb(verb)
	var agents := _filter(cmd.agents, player, group)
	if apply and not is_same(agents, cmd.agents):
		cmd.agents = agents
	if group and agents.is_empty():
		return "no agents"
	if Command.is_agent_verb(verb):
		if agents.is_empty():
			return "no agent"
		if agents.size() > 1 and verb != Command.STANCE:
			return "one agent expected"
	var aim = cmd.aim
	if Command.is_aim_verb(verb) and aim != null:
		var aim_group := _filter(aim.group, player, false)
		if apply and not is_same(aim_group, aim.group):
			aim.group = aim_group
	# 3. Ziel
	var target = cmd.target
	if target is Object and not is_instance_valid(target):
		if apply:
			cmd.target = null
			cmd.target_id = 0
	elif target is Object and apply:
		cmd.target_id = NetIds.ensure_id(target)
	# 4. KOOP-Regel: kein Ziel auf Agenten des eigenen Teams (der Punkt bleibt – Punktschuss)
	if apply and Command.is_aim_verb(verb) and aim != null:
		var w = aim.walker
		if w != null and is_instance_valid(w) and w is Agent and Squads.team_of(w) == int(squad.team):
			aim.walker = null
	# VS PC 1.0 (E3) (2026-11-23): NEBEL-SPERRE L2 – kein Ziel auf eine Figur (Agent oder Gefolgsmann), die für das Team des
	# Befehlsgebers gerade im Nebel steht; der Punkt bleibt (Punktschuss). Für ALLE Spieler, auch Mitspieler-Befehle beim Host.
	if apply and Command.is_aim_verb(verb) and aim != null and _fog_gate != null:
		var fw = aim.walker
		if fw != null and is_instance_valid(fw):
			var gate: Variant = _fog_gate.get_ref()
			if gate != null and bool(gate.call("fog_hidden", player, NetIds.of(fw))):
				aim.walker = null
				_fog_rej[player] = int(_fog_rej.get(player, 0)) + 1
	return ""


## Gefilterte Agentenliste (Reihenfolge erhalten). Liefert DIESELBE Liste, wenn niemand herausfällt (keine Allokation im
## Normalfall), sonst eine neue – die Liste des Aufrufers wird nie verändert.
func _filter(list: Array, player: int, alive_only: bool) -> Array:
	var keep := true
	for a in list:
		if not _usable(a, player, alive_only):
			keep = false
			break
	if keep:
		return list
	var out: Array = []
	for a in list:
		if _usable(a, player, alive_only):
			out.append(a)
	return out


func _usable(a, player: int, alive_only: bool) -> bool:
	if not is_instance_valid(a) or not (a is Agent):
		return false
	if int(a.owner_player) != player:
		return false
	if alive_only and (not a.is_alive() or a.in_surgery()):
		return false
	return true


func _last(n: int) -> Array:
	var out: Array = []
	var size := _ring.size()
	var take := mini(maxi(n, 0), size)
	# älteste zuerst: ab (Schreibplatz − take)
	var start := (_ring_at - take + size) % size if size == RING_SIZE else size - take
	for i in take:
		out.append(_ring[(start + i) % size])
	return out
