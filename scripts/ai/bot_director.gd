extends Node
## bot_director.gd – DIRECTOR der Computergegner (Knoten „Bots“ unter main). VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad
## e3/VERTRAG.md 2 (Anlage, Takte, Zufall, Pause), 7.1 (Schnittstelle), 7.6 (BOT REPORT), 1.13 (keine Lesewege über Team- und
## Platzgrenzen). KONZEPT mp_ki 2.1/2.2/5.3. Kein class_name; nur per load() (main._make_bots_now, Vorladen main._run_map_reader über
## die statische warm()). Angelegt NUR dort, wo die Regeln gerechnet werden (main._make_bots prüft das vor dem Anlegen, 2.2) und nur mit
## Computerplatz in START bzw. bei der Übernahme eines verlassenen Platzes.
##
## ANLAGE (setup bei GO): START aus main.net_start – Computerplätze = Einträge mit "bot" (diese Datei ist der EINZIGE neue Leser, 1.2)
## → {player, team, level, agents, base}; Zeile MpTuning.bot_level(level) (mp_tuning per load()); je Platz und je Team ein EIGENER
## RandomNumberGenerator (2.4, nur hier angelegt): seed = hash([session_seed, series.game (sonst 1), match_id, Platz, Team, "e3"]) bzw.
## hash([session_seed, game, match_id, Team, "plan"]) für den Kommandanten (MP-PRÜFUNG 2026-11-30: + match_id, je START frisch). Je Team mit Computerplatz: sense (bot_sense.gd, NUR mit den eigenen
## Computerplätzen, Stadtstufe aus START – fehlt sie: Kartenvorgabe mp.defaults.city, sonst "full" – und open_city), board
## (team_board.gd), Kommandant „BotTeam_<Buchstabe>“ (skirmish_commander.gd), je Platz Truppführer „Bot_P<n>“ (squad_lead.gd) mit
## der HIER angelegten Hand (bot_hand.gd, set_base(Agenten bei GO)). Graph = main.tac_graph (null → Rückfall 0). Jedes Team bekommt NUR
## seine Plätze, seine Objekte und seinen RNG; öffentliches Kartenwissen (Starts, Basen, Mitte = Stammspieler-Wissen) über world_of().
## MatchVersus nur über Signale: computer_takes_over → take_over, game_event "decided"/"end" (Ende), "sd" (an die Kommandanten).
## TAKTE (2.3): Bot-Uhr now_ms = Summe der _process-delta (steht in der Pause). Reigen je Bild: Sinne höchstens EIN Team (alle
## sense_ms je Team) → höchstens thinks_per_frame Truppführer (Takt lead_hz, Phasenversatz, Warteliste) → höchstens EIN Plan → höchstens
## EIN Einflussaufbau (nicht das Team, dessen Sinne in diesem Bild liefen) → Hände (jedes Bild, je Platz lead.frame → hand.frame).
## Ist frame_us für Sinne/Plan/think/Einfluss verbraucht, wird in diesem Bild nichts weiter eingeplant (frames_over_budget); ein fälliger
## Takt wartet aufs nächste Bild, nie zwei Takte nachgeholt. Pfänder für alle Computerplätze: claim_search (≤ searches_per_frame je
## Bild), claim_move (≤ moves_per_frame je Physikbild).
## ENDE: "decided" (oder score().ended der Sinne) → alle Hände release_all, danach keine Befehle; report() (7.6) für MatchVersus.
## Commands nur fog_rejects() (Statistik). Kein print je Bild: Zeilen [BOT] nur bei Anlage, Übernahme, Ende.

signal plan_changed(d: Dictionary)

const Commands = preload("res://scripts/net/commands.gd")
const Squads = preload("res://scripts/net/squads.gd")

const TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const BOT_SENSE_PATH := "res://scripts/ai/bot_sense.gd"
const BOT_SELF_PATH := "res://scripts/ai/bot_self.gd"
const BOT_HAND_PATH := "res://scripts/ai/bot_hand.gd"
const BOT_AIM_PATH := "res://scripts/ai/bot_aim.gd"
const SQUAD_LEAD_PATH := "res://scripts/ai/squad_lead.gd"
const SQUAD_DRILLS_PATH := "res://scripts/ai/squad_drills.gd"
const COMMANDER_PATH := "res://scripts/ai/skirmish_commander.gd"
const TEAM_BOARD_PATH := "res://scripts/ai/team_board.gd"
const INFLUENCE_PATH := "res://scripts/ai/influence.gd"
const MODE_PLANS_PATH := "res://scripts/ai/mode_plans.gd"
const TAC_GRAPH_PATH := "res://scripts/ai/tac_graph.gd"
const WARM_PATHS := [BOT_SENSE_PATH, BOT_SELF_PATH, BOT_HAND_PATH, BOT_AIM_PATH, SQUAD_LEAD_PATH, SQUAD_DRILLS_PATH, COMMANDER_PATH,
		TEAM_BOARD_PATH, INFLUENCE_PATH, MODE_PLANS_PATH, TAC_GRAPH_PATH]
const MATCH_NODE := "MatchVersus"
const LEVELS := ["easy", "medium", "hard", "impossible"]
const LEVEL_WORDS := {"easy": "EASY", "medium": "MEDIUM", "hard": "HARD", "impossible": "IMPOSSIBLE"}
## Rückfall, falls mp_tuning.BOT_PERF fehlt (= Vertrag 3)
const PERF_DEFAULT := {"sense_ms": 200, "infl_ms": 1000, "thinks_per_frame": 2, "plans_per_frame": 1, "infl_per_frame": 1,
		"searches_per_frame": 1, "moves_per_frame": 1, "frame_us": 1500, "slice_us": 4000, "sight_cap_ms": 600,
		"reader_cap_ms": 1000, "reader_wall_ms": 4000, "tt_nodes_max": 400}
const ENDED_POLL_MS := 1000          # Rückfall ohne Signal: so oft score().ended der Sinne prüfen
const REPORT_PER_SEAT := 5           # BOT REPORT: höchstens so viele Zeilen je Computerplatz (7.6) …
const REPORT_MAX := 14               # … und gesamt
const REPORT_MERGE_S := 15.0         # gleiche Ereignisse eines Platzes so dicht hintereinander = eine Zeile
const MISTAKES_MAX := 3              # Fehlerzeile: höchstens so viele verschiedene Fehler

var _main: Node = null
var _net_ref: WeakRef = null
var _tun: Script = null
var _tc := {}                        # Konstanten von mp_tuning.gd
var _perf := {}
var _start := {}                     # START (Kopie)
var _graph: Object = null
var _ai_map := 0
var _city := "full"
var _open_city := false
var _seed := 0
var _game := 1
var _match := 0                      # MP-PRÜFUNG (2026-11-30): match_id aus START – je START frisch (Host: unix_ms ^ life_seed), Teil jeder Saat
var _seats := {}                     # Spieler -> {player, team, level, row, agents, base, rng, hand, lead, next_think_ms, think_ms, …}
var _teams := {}                     # Team -> {team, letter, sense, board, cmd, rng, seats: [Spieler], next_sense_ms}
var _seat_order: Array = []          # Computerplätze aufsteigend
var _team_order: Array = []          # Teams mit Computerplatz aufsteigend
var _world := {}                     # Team -> öffentliches Kartenwissen (world_of)
var _clock_s := 0.0
var _now_ms := 0
var _frames := 0
var _budget_t0 := 0
var _over := false
var _decided := false
var _ended := false
var _report_cache := {}              # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: BOT REPORT ab _decided (einmal gerechnet)
var _out_s := {}                     # PAKET BTS (2026-11-24), 2.5: Spieler -> Bot-Uhr (s), seit der Platz keine lebenden Agenten hat
# E4a (2026-11-23), Vertrag E4 2 (1e)/3.5/5.5
var _faction_of := {}                # CPU-Platz -> eigene Fraktion aus START (nur unter FACTIONS: ALIGNED gelesen, nur eigene Plätze)
var _aligned := false                # START options.factions == "aligned"
var _end_line := ""                  # … „[BOT] Ende“-Zeile: gedruckt im nächsten _process, nicht im Abrechnungsbild
var _solo := false
var _next_end_poll := 0
var _mv: Object = null
var _mv_connected := false
var _ready_ok := false
# Reigen
var _think_wait: Array = []          # Spieler, deren think fällig ist
var _plan_wait: Array = []           # [Team, Gruppe]
var _infl_wait: Array = []           # [Team, Gruppe]
# Pfänder
var _search_frame := -1
var _search_n := 0
var _move_frame := -1
var _move_n := 0
var _move_reserve := -1              # Vorrang, für den der Platz dieses Physikbilds freigehalten wird (−1 = keiner)
var _move_refused := -1              # bester abgelehnter Vorrang des laufenden Physikbilds
# Messung (us_total/us_max/frames je Teil)
var _parts := {}
var _st := {"us_total": 0, "us_max": 0, "frames": 0, "searches": 0, "search_denied": 0, "us_search_max": 0, "moves": 0,
		"move_denied": 0, "frames_over_budget": 0, "takeovers": 0, "plans_changed": 0, "attached": 0, "detached": 0}


func _init() -> void:
	name = "Bots"
	for k in ["sense", "infl", "plan", "think", "hand", "search", "exec"]:
		_parts[k] = {"us_total": 0, "us_max": 0, "frames": 0}


## Vorladen im Ladebild (main._run_map_reader, 2.2): alle Unterskripte per load() – gegen den Ruck bei GO
## VS PC 1.0 (E3) (2026-11-23), Integration: gibt die geladenen Skripte zurück – main hält sie bis zum Szenenende (ohne Verweis gibt
## Godot ein Skript sofort wieder frei, dann kompilierte GO alles neu)
static func warm() -> Array:
	var out: Array = []
	for p in WARM_PATHS:
		if ResourceLoader.exists(p):
			out.append(load(p))
	return out


# ==============================================================================
#  ANLAGE (7.1)
# ==============================================================================

## main bei GO (bzw. bei der ersten Übernahme): Computerplätze aus START, je Team Sinne, Tafel, Kommandant, Truppführer und Hände
func setup(main: Node, net) -> void:
	_main = main
	_net_ref = weakref(net) if net is Object and is_instance_valid(net) else null
	_load_tuning()
	var s: Variant = main.get("net_start")
	_start = (s as Dictionary).duplicate(true) if s is Dictionary else {}
	_seed = int(_start.get("session_seed", 0))
	var se: Variant = _start.get("series")
	_game = maxi(1, int((se as Dictionary).get("game", 1))) if se is Dictionary else 1
	# MP-PRÜFUNG (2026-11-30): session_seed bleibt die ganze Sitzung, series.game fängt bei REMATCH/neuer Serie wieder bei 1 an –
	# die Bots spielten dann Zug um Zug dasselbe. match_id baut build_start (net_session, lokal VS PC derselbe Weg) je START neu.
	_match = int(_start.get("match_id", 0)) if _start.get("match_id") is int or _start.get("match_id") is float else 0
	var opts: Variant = _start.get("options")
	if opts is Dictionary and (opts as Dictionary).has("open_city"):
		_open_city = (opts as Dictionary).get("open_city") == true
	else:
		_open_city = str(main.get("net_kind")) == "free"
	_city = _city_level(main)
	var g: Variant = main.get("tac_graph")
	_graph = g as Object if g is Object and is_instance_valid(g) else null
	var ms: Variant = main.get("map_reader_stats")
	_ai_map = int((ms as Dictionary).get("level", 0)) if ms is Dictionary and _graph != null else 0
	# Computerplätze aus START (einziger neuer Leser von "bot", Vertrag 1.2)
	var by_team := {}
	# E4a (2026-11-23), Vertrag E4 5.3/5.5: unter FACTIONS: ALIGNED die EIGENE Platz-Fraktion je CPU-Platz (B11: nur hier, nur CPU-Plätze)
	_aligned = opts is Dictionary and str((opts as Dictionary).get("factions", "")) == "aligned"
	var list: Variant = _start.get("players")
	if list is Array:
		for e in (list as Array):
			if not (e is Dictionary) or not (e as Dictionary).has("bot"):
				continue
			var ed: Dictionary = e
			var p := int(ed.get("player", 0))
			if p <= 0 or _seats.has(p):
				continue
			var b: Variant = ed.get("bot")
			var level := _norm_level(str((b as Dictionary).get("level", "medium")) if b is Dictionary else "medium")
			if _aligned:
				_faction_of[p] = str(ed.get("faction", ""))
			var t := int(ed.get("team", 0))
			if t <= 0:
				t = Squads.team_of_player(p)
			if t <= 0:
				continue
			if not by_team.has(t):
				by_team[t] = []
			(by_team[t] as Array).append(_seat_entry(p, t, level, false))
	_sync_clock()
	_build_world()
	var teams: Array = by_team.keys()
	teams.sort()
	for t in teams:
		_make_team(int(t), by_team[t])
	_connect_match()
	_ready_ok = true
	var levels: Array = []
	for p in _seat_order:
		levels.append("P%d %s" % [int(p), str(LEVEL_WORDS.get(str((_seats[p] as Dictionary)["level"]), "?"))])
	print("[BOT] %d CPU · Teams %s · ai_map %d · %s · city %s%s" % [_seat_order.size(), str(_team_order), _ai_map,
			", ".join(levels), _city, " · OPEN CITY" if _open_city else ""])


func _exit_tree() -> void:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: lief kein _process mehr nach dem Ende (Szenenwechsel im selben Bild), jetzt drucken
	_flush_end_line()
	if _mv_connected and _mv != null and is_instance_valid(_mv):
		if _mv.has_signal("computer_takes_over") and _mv.is_connected("computer_takes_over", take_over):
			_mv.disconnect("computer_takes_over", take_over)
		if _mv.has_signal("game_event") and _mv.is_connected("game_event", _on_game_event):
			_mv.disconnect("game_event", _on_game_event)
	_mv_connected = false
	for t in _teams.keys():
		var sense: Variant = (_teams[t] as Dictionary).get("sense")
		if sense is Object and is_instance_valid(sense) and (sense as Object).has_method("detach"):
			(sense as Object).call("detach")


## Übernahme (KONZEPT 6.6): der verlassene Platz spielt als TAKEOVER_LEVEL weiter; Budget-Basis = lebende Agenten jetzt
func take_over(player: int) -> void:
	var level := _norm_level(str(_tc.get("TAKEOVER_LEVEL", "medium")))
	if _seats.has(player):
		var s: Dictionary = _seats[player]
		s["takeover"] = true
		if str(s["level"]) != level:
			debug_set_level(player, level)
		_set_base_now(player)
		return
	if _decided:
		return
	if _attach(player, level, true):
		# VS PC 1.0 (E3) (2026-11-23), Integration: Erinnerung und Verzugswürfel des neuen Platzes ab jetzt (reagiert wie ein frischer
		# Spieler, nicht sofort auf schon lange sichtbare Feinde)
		debug_reset(player)
		_st["takeovers"] += 1
		print("[BOT] Übernahme P%d · %s · %d Agenten" % [player, str(LEVEL_WORDS.get(level, "?")), _agents_now(player)])


# ==============================================================================
#  TAKTE (2.3)
# ==============================================================================

func _process(delta: float) -> void:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: Schlusszeile ein Bild nach dem Ende, vor jeder Rückkehr (nicht im Abrechnungsbild)
	_flush_end_line()
	_clock_s += delta
	_now_ms = int(_clock_s * 1000.0)
	if not _ready_ok or _ended or _seat_order.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	_budget_t0 = t0
	_over = false
	_frames += 1
	if not _decided:
		if _now_ms >= _next_end_poll:
			_next_end_poll = _now_ms + ENDED_POLL_MS
			_poll_ended()
	if not _decided:
		var sense_team := _sense_step()
		_think_step()
		_plan_step()
		_infl_step(sense_team)
		if _over:
			_st["frames_over_budget"] += 1
		_hand_step(delta)
	var us := Time.get_ticks_usec() - t0
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)
	_st["frames"] += 1


## Bot-Uhr (ms seit GO, ohne Pause)
func now_ms() -> int:
	return _now_ms


## VS PC 1.0 (E3) (2026-11-23), Integration: entsteht der Director erst bei einer Übernahme (kein Computerplatz in START), beginnt die
## Bot-Uhr bei der öffentlichen Spieluhr (Zeitlimit − time_left, dieselbe Zahl, die das HUD jedem zeigt) statt bei 0. Ohne Zeitlimit
## bleibt sie bei 0 (dann gibt es keine öffentliche Uhr).
func _sync_clock() -> void:
	var mv: Node = _main.get_node_or_null(MATCH_NODE) if _main != null and is_instance_valid(_main) else null
	if mv == null or not mv.has_method("score"):
		return
	var opts: Variant = _start.get("options")
	var lim := int((opts as Dictionary).get("time_limit", 0)) if opts is Dictionary else 0
	var sc: Variant = mv.call("score")
	var tl := int((sc as Dictionary).get("time_left", -1)) if sc is Dictionary else -1
	if lim > 0 and tl >= 0 and lim - tl > 0:
		_clock_s = float(lim - tl)
		_now_ms = int(_clock_s * 1000.0)


## Graphsuche erlaubt? ≤ searches_per_frame je Bild für alle Computerplätze (sonst nächstes Bild)
func claim_search() -> bool:
	var f := Engine.get_process_frames()
	if f != _search_frame:
		_search_frame = f
		_search_n = 0
	if _search_n >= int(_perf.get("searches_per_frame", 1)):
		_st["search_denied"] += 1
		return false
	_search_n += 1
	_st["searches"] += 1
	return true


## Dauer einer erlaubten Suche melden (Kommandant, freiwillig Truppführer) – Teil „search“, us_search_max
func note_search(us: int) -> void:
	_part("search", us)
	_st["us_search_max"] = maxi(int(_st["us_search_max"]), us)


## MOVE-artiger Befehl erlaubt? ≤ moves_per_frame je Physikbild für alle. prio (0 ÜBERLEBEN … 3 AUFTRAG, frei): wurde im vorigen
## Physikbild ein höherer Vorrang abgelehnt, bleibt der Platz für ihn frei (Vorrang 0 zuerst).
func claim_move(prio := 3) -> bool:
	var f := Engine.get_physics_frames()
	if f != _move_frame:
		_move_frame = f
		_move_n = 0
		_move_reserve = _move_refused
		_move_refused = -1
	if _move_n >= int(_perf.get("moves_per_frame", 1)) or (_move_reserve >= 0 and prio > _move_reserve):
		if _move_refused < 0 or prio < _move_refused:
			_move_refused = prio
		_st["move_denied"] += 1
		return false
	_move_n += 1
	_st["moves"] += 1
	if _move_reserve >= 0 and prio <= _move_reserve:
		_move_reserve = -1
	return true


## Rest des Bildbudgets (µs) für Sinne/Plan/think/Einfluss in diesem Bild
func budget_left_us() -> int:
	return int(_perf.get("frame_us", 1500)) - (Time.get_ticks_usec() - _budget_t0)


func _budget_spent() -> bool:
	if budget_left_us() <= 0:
		_over = true
		return true
	return false


## Sinne: höchstens EIN Team je Bild (das am längsten fällige), je Team alle sense_ms; davor Blickpunkte aus den Händen
func _sense_step() -> int:
	var best := -1
	var best_late := -1
	for t in _team_order:
		var late := _now_ms - int((_teams[t] as Dictionary)["next_sense_ms"])
		if late >= 0 and late > best_late:
			best_late = late
			best = int(t)
	if best < 0 or _budget_spent():
		return -1
	var td: Dictionary = _teams[best]
	td["next_sense_ms"] = _now_ms + int(_perf.get("sense_ms", 200))
	var sense: Object = td["sense"]
	var t0 := Time.get_ticks_usec()
	for p in (td["seats"] as Array):
		var hand: Variant = (_seats[int(p)] as Dictionary).get("hand")
		if hand is Object and (hand as Object).has_method("view_center"):
			var vc: Variant = (hand as Object).call("view_center")
			if vc is Vector3:
				sense.call("set_view", int(p), vc)
	sense.call("tick", _now_ms)
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("sense_ticked", _now_ms)
	_part("sense", Time.get_ticks_usec() - t0)
	return best


## Truppführer: fällige Plätze in die Warteliste, höchstens thinks_per_frame je Bild
func _think_step() -> void:
	for p in _seat_order:
		var s: Dictionary = _seats[p]
		if _now_ms >= int(s["next_think_ms"]) and not _think_wait.has(int(p)):
			_think_wait.append(int(p))
	var n := 0
	var max_n := int(_perf.get("thinks_per_frame", 2))
	while n < max_n and not _think_wait.is_empty():
		if _budget_spent():
			return
		var p2 := int(_think_wait.pop_front())
		if not _seats.has(p2):
			continue
		var s2: Dictionary = _seats[p2]
		s2["next_think_ms"] = _now_ms + int(s2["think_ms"])
		var lead: Variant = s2.get("lead")
		if not (lead is Object) or not is_instance_valid(lead):
			continue
		# PAKET BTS (2026-11-24), Vertrag 2.5 (Befund B4): Aus-Zeitpunkt des Platzes einmal merken (BOT REPORT filtert danach); kommen
		# Agenten zurück (Prüfstand: Bahn, Übernahme), gilt er nicht mehr
		if _agents_now(p2) == 0:
			if not _out_s.has(p2):
				_out_s[p2] = float(_now_ms) / 1000.0
		elif _out_s.has(p2):
			_out_s.erase(p2)
		var t0 := Time.get_ticks_usec()
		(lead as Object).call("think", _now_ms)
		_part("think", Time.get_ticks_usec() - t0)
		n += 1


## Kommandant: höchstens EIN Plan je Bild (fällig nach plan_s oder Ereignis)
func _plan_step() -> void:
	for t in _team_order:
		var cmd: Object = (_teams[t] as Dictionary)["cmd"]
		if cmd == null or not is_instance_valid(cmd):
			continue
		for gid in (cmd.call("groups") as Array):
			if bool(cmd.call("plan_due", int(gid), _now_ms)) and not _has_pair(_plan_wait, int(t), int(gid)):
				_plan_wait.append([int(t), int(gid)])
	if _plan_wait.is_empty() or _budget_spent():
		return
	var pr: Array = _plan_wait.pop_front()
	var td: Variant = _teams.get(int(pr[0]))
	if not (td is Dictionary):
		return
	var cmd2: Object = (td as Dictionary)["cmd"]
	if cmd2 == null or not is_instance_valid(cmd2):
		return
	var t0 := Time.get_ticks_usec()
	cmd2.call("plan_tick", int(pr[1]), _now_ms)
	_part("plan", Time.get_ticks_usec() - t0)


## Einfluss: höchstens EIN Aufbau je Bild, nicht für das Team, dessen Sinne in diesem Bild liefen
func _infl_step(sense_team: int) -> void:
	for t in _team_order:
		var cmd: Object = (_teams[t] as Dictionary)["cmd"]
		if cmd == null or not is_instance_valid(cmd):
			continue
		for gid in (cmd.call("groups") as Array):
			if bool(cmd.call("infl_due", int(gid), _now_ms)) and not _has_pair(_infl_wait, int(t), int(gid)):
				_infl_wait.append([int(t), int(gid)])
	if _infl_wait.is_empty() or _budget_spent():
		return
	var pick := -1
	for i in _infl_wait.size():
		if int((_infl_wait[i] as Array)[0]) != sense_team:
			pick = i
			break
	if pick < 0:
		return
	var pr: Array = _infl_wait[pick]
	_infl_wait.remove_at(pick)
	var td: Variant = _teams.get(int(pr[0]))
	if not (td is Dictionary):
		return
	var cmd2: Object = (td as Dictionary)["cmd"]
	if cmd2 == null or not is_instance_valid(cmd2):
		return
	var t0 := Time.get_ticks_usec()
	cmd2.call("infl_tick", int(pr[1]), _now_ms)
	_part("infl", Time.get_ticks_usec() - t0)


## Hände jedes Bild (über lead.frame, der hand.frame ruft); Reihenfolge rotiert (kein Platz hat dauerhaft den ersten MOVE)
func _hand_step(delta: float) -> void:
	var n := _seat_order.size()
	if n == 0:
		return
	var t0 := Time.get_ticks_usec()
	var start := _frames % n
	for i in n:
		var p := int(_seat_order[(start + i) % n])
		var s: Dictionary = _seats[p]
		var lead: Variant = s.get("lead")
		if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("frame"):
			(lead as Object).call("frame", delta, _now_ms)
		else:
			var hand: Variant = s.get("hand")
			if hand is Object and (hand as Object).has_method("frame"):
				(hand as Object).call("frame", delta, _now_ms)
	_part("hand", Time.get_ticks_usec() - t0)


func _has_pair(list: Array, a: int, b: int) -> bool:
	for e in list:
		if int((e as Array)[0]) == a and int((e as Array)[1]) == b:
			return true
	return false


func _part(key: String, us: int) -> void:
	var d: Dictionary = _parts[key]
	d["us_total"] = int(d["us_total"]) + us
	d["us_max"] = maxi(int(d["us_max"]), us)
	d["frames"] = int(d["frames"]) + 1


# ==============================================================================
#  ENDE (2.5)
# ==============================================================================

func _connect_match() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var mv := _main.get_node_or_null(MATCH_NODE)
	if mv == null:
		return
	_mv = mv
	if mv.has_signal("computer_takes_over") and not mv.is_connected("computer_takes_over", take_over):
		mv.connect("computer_takes_over", take_over)
	if mv.has_signal("game_event") and not mv.is_connected("game_event", _on_game_event):
		mv.connect("game_event", _on_game_event)
	_mv_connected = true


func _on_game_event(kind: String, d: Dictionary) -> void:
	match kind:
		"decided":
			_on_decided()
		"end":
			_on_decided()
			_on_end()
		"sd":
			for t in _team_order:
				var cmd: Variant = (_teams[t] as Dictionary).get("cmd")
				if cmd is Object and is_instance_valid(cmd):
					(cmd as Object).call("on_event", "sd", d.duplicate())


## Rückfall ohne Signal: score().ended der Sinne (gefilterte Kopie)
func _poll_ended() -> void:
	for t in _team_order:
		var sense: Variant = (_teams[t] as Dictionary).get("sense")
		if sense is Object and (sense as Object).has_method("score"):
			var sc: Variant = (sense as Object).call("score")
			if sc is Dictionary and bool((sc as Dictionary).get("ended", false)):
				_on_decided()
			return


## Entschieden: alle Abzüge lösen, danach keine Befehle mehr
func _on_decided() -> void:
	if _decided:
		return
	_decided = true
	for p in _seat_order:
		var hand: Variant = (_seats[p] as Dictionary).get("hand")
		if hand is Object and (hand as Object).has_method("release_all"):
			(hand as Object).call("release_all")
	for t in _team_order:
		var cmd: Variant = (_teams[t] as Dictionary).get("cmd")
		if cmd is Object and is_instance_valid(cmd):
			(cmd as Object).call("on_event", "decided", {})


func _on_end() -> void:
	if _ended:
		return
	_ended = true
	var cmds := 0
	var plans := 0
	for p in _seat_order:
		cmds += int(_hand_stats(int(p)).get("cmds", 0))
	for t in _team_order:
		var cmd: Variant = (_teams[t] as Dictionary).get("cmd")
		if cmd is Object and is_instance_valid(cmd):
			plans += int(((cmd as Object).call("stats") as Dictionary).get("switches", 0))
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: nicht im emit drucken (Abrechnungsbild us_fin_1), sondern merken – _process druckt
	# sie im nächsten Bild einmal
	_end_line = "[BOT] Ende · %d Plätze · %d Befehle · %d Planwechsel · Hirn max %d µs · Suchen %d · über Budget %d Bilder" % [
			_seat_order.size(), cmds, plans, int(_st["us_max"]), int(_st["searches"]), int(_st["frames_over_budget"])]


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: gemerkte Schlusszeile genau einmal drucken
func _flush_end_line() -> void:
	if _end_line == "":
		return
	print(_end_line)
	_end_line = ""


# ==============================================================================
#  BERICHT, PROTOKOLL, MESSUNG (7.1, 7.6)
# ==============================================================================

## BOT REPORT (7.6): je Computerplatz 3–5 Zeilen (Eröffnung, Methodenwechsel – gleiche zusammengefasst –, Rückzug/Zange/Sammeln,
## Fehlerzeile), gesamt ≤ 14; englisch GROSS, mm:ss ab GO, Sektoren aus dem Graphen, Ziele als P<n>. Bei ai_map < 2 zusätzlich
## „AI MAP DATA: PARTIAL“. Nur MatchVersus (Abrechnung), match_log und der Prüfstand rufen das (1.13).
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: ab der Entscheidung (_decided) einmal gerechnet und zwischengespeichert – MatchVersus
## (Abrechnung Schritt 1) und MatchLog (bot_end, ein Bild später) bekommen denselben Bericht; Rückgabe immer als tiefe Kopie
func report() -> Dictionary:
	if not _decided:
		return _report_now()
	if _report_cache.is_empty():
		_report_cache = _report_now()
	return _report_cache.duplicate(true)


func _report_now() -> Dictionary:
	var timed: Array = []            # [t, Text, Platz, Gewicht]
	var tail: Array = []             # Fehlerzeilen
	var seats := {}
	for p in _seat_order:
		var s: Dictionary = _seats[p]
		var td: Dictionary = _teams.get(int(s["team"]), {})
		var evs: Array = []
		var board: Variant = td.get("board")
		# PAKET BTS (2026-11-24), Vertrag 2.5 (Befund B4): keine Ereignisse eines Platzes nach seinem Aus (+ 0,5 s)
		var out_t := float(_out_s.get(int(p), INF))
		if board is Object and (board as Object).has_method("event_log"):
			for e in ((board as Object).call("event_log") as Array):
				if int((e as Dictionary).get("p", 0)) == int(p) and float((e as Dictionary).get("t", 0.0)) <= out_t + 0.5:
					evs.append(e)
		evs.sort_custom(func(a, b): return float((a as Dictionary).get("t", 0.0)) < float((b as Dictionary).get("t", 0.0)))
		var picked: Array = []
		var last_key := ""
		var last_t := -1000.0
		for e in evs:
			var ed: Dictionary = e
			var key := str(ed.get("key", ""))
			if key == "MISTAKE" or key == "":
				continue
			var t := float(ed.get("t", 0.0))
			if key == last_key and t - last_t < REPORT_MERGE_S:
				continue
			if key == "OPENED" and _has_key(picked, "OPENED"):
				continue
			var txt := _event_text(int(p), key, ed.get("data", {}) as Dictionary, t)
			if txt == "":
				continue
			last_key = key
			last_t = t
			picked.append([t, txt, int(p), _weight(key), key])
		# höchstens REPORT_PER_SEAT − 1 Ereigniszeilen (Platz für die Fehlerzeile), die wichtigsten behalten, Eröffnung immer
		while picked.size() > REPORT_PER_SEAT - 1:
			var drop := -1
			var low := INF
			for i in picked.size():
				var w := float((picked[i] as Array)[3])
				if str((picked[i] as Array)[4]) != "OPENED" and w < low:
					low = w
					drop = i
			if drop < 0:
				break
			picked.remove_at(drop)
		timed.append_array(picked)
		var texts: Array = []
		for m in _mistakes_of(int(p)):
			var mt := ""
			if m is Dictionary:
				mt = str((m as Dictionary).get("text", (m as Dictionary).get("kind", ""))).to_upper()
			else:
				mt = str(m).to_upper()
			if mt != "" and not texts.has(mt):
				texts.append(mt)
		if not texts.is_empty():
			var shown := texts.slice(0, MISTAKES_MAX)
			tail.append("P%d · %s · MISTAKES: %s" % [int(p), str(LEVEL_WORDS.get(str(s["level"]), "?")), ", ".join(shown)])
		seats["%d" % int(p)] = {"level": str(s["level"]), "mistakes": texts, "ai_map": _ai_map}
	# gesamt ≤ REPORT_MAX: zuerst die unwichtigsten Ereigniszeilen (nie Eröffnungen), dann die ältesten Fehlerzeilen
	var room := REPORT_MAX - (1 if _ai_map < 2 else 0)
	while timed.size() + tail.size() > room:
		var drop2 := -1
		var low2 := INF
		for i in timed.size():
			var w2 := float((timed[i] as Array)[3])
			if str((timed[i] as Array)[4]) != "OPENED" and w2 < low2:
				low2 = w2
				drop2 = i
		if drop2 >= 0:
			timed.remove_at(drop2)
		elif not tail.is_empty():
			tail.remove_at(tail.size() - 1)
		elif not timed.is_empty():
			timed.remove_at(timed.size() - 1)
		else:
			break
	timed.sort_custom(func(a, b): return float((a as Array)[0]) < float((b as Array)[0]))
	var lines: Array = []
	for e in timed:
		lines.append(str((e as Array)[1]))
	lines.append_array(tail)
	if _ai_map < 2:
		lines.append("AI MAP DATA: PARTIAL")
	return {"lines": lines, "seats": seats, "partial": _ai_map < 2}


## Protokoll (match_log alle 5 s): je Computerplatz eine Zeile „bot“
## PAKET BTS (2026-11-24), Vertrag 2.5: danach je Platz die Zeilen des Truppführers seit dem letzten Abholen (take_log: "e" bot_cmd bzw.
## bot_idle, Uhr "t" = Bot-Uhr in s) – nur dieser eine Abholer, sonst gingen Zeilen verloren
func log_rows() -> Array:
	var out: Array = []
	for p in _seat_order:
		var s: Dictionary = _seats[p]
		var hs := _hand_stats(int(p))
		var info := _seat_info(int(p))
		var react := _react_of(hs)
		var row := {"e": "bot", "t": snappedf(float(_now_ms) / 1000.0, 0.1), "p": int(p), "lvl": str(s["level"]),
				"m": str(info.get("method", "")), "role": str(info.get("role", "")), "cmds": int(hs.get("cmds", 0)),
				"apm": snappedf(float(hs.get("apm_mean", 0.0)), 0.01), "react_p10": _pct(react, 0.1), "react_p50": _pct(react, 0.5),
				"fog_rej": int(hs.get("fog_rej", 0)), "fog_drop": int(hs.get("fog_drop", 0)), "dropped": int(hs.get("dropped", 0)),
				"err": _mistakes_of(int(p)).size()}
		_lead_fields(s.get("lead"), row)
		out.append(row)
		var lead: Variant = s.get("lead")
		if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("take_log"):
			var lg: Variant = (lead as Object).call("take_log")
			if lg is Array:
				out.append_array(lg)
	return out


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: Felder des Truppführers für die Zeile „bot“ – fc (forecast_v, 0,01; fehlt: −1),
## push (pushing(), sonst false), pub (public_now, 0,01), bursts/empty/seek (drills.bursts/empty_groups/seek_moves, fehlt: 0).
## Nur über get/has_method/call (der Truppführer baut neue Felder parallel)
## PAKET BTS (2026-11-24), Vertrag 2.5: dazu stuck (Befreiungsversuche, lead.stuck), hide (Alter des laufenden Verstecks in s, 0,1;
## −1 = keins) und hides (Verstecke der Partie)
func _lead_fields(lead: Variant, row: Dictionary) -> void:
	var fc := -1.0
	var push := false
	var pub := 0.0
	var bursts := 0
	var empty := 0
	var seek := 0
	var stuck_n := 0
	var hide := -1.0
	var hides := 0
	# JAGD+LEBEN (2026-11-24), K3: wanted (Fahndungsanzeige des Platzes), cops (Polizei gerade in Sicht), cop_hold/cop_away/cdef/cbrk/
	# evade (Zähler der Drills: nicht zuerst geschossen, Schritte weg, Notwehr gegen Stadt, davon abgebrochen, Ausweichzüge)
	var wanted := false
	var cops := 0
	var k3 := [0, 0, 0, 0, 0]
	if lead is Object and is_instance_valid(lead):
		var lo: Object = lead
		var fv: Variant = lo.get("forecast_v")
		if fv is float or fv is int:
			fc = snappedf(float(fv), 0.01)
		if lo.has_method("pushing"):
			push = bool(lo.call("pushing"))
		var pv: Variant = lo.get("public_now")
		if pv is float or pv is int:
			pub = snappedf(float(pv), 0.01)
		var dr: Variant = lo.get("drills")
		if dr is Object and is_instance_valid(dr):
			bursts = _int_or_0((dr as Object).get("bursts"))
			empty = _int_or_0((dr as Object).get("empty_groups"))
			seek = _int_or_0((dr as Object).get("seek_moves"))
			var ki := 0
			for key in ["cop_holds", "cop_away", "city_defends", "city_breaks", "evades"]:
				k3[ki] = _int_or_0((dr as Object).get(key))
				ki += 1
		stuck_n = _int_or_0(lo.get("stuck"))
		if lo.has_method("hide_age_s"):
			hide = snappedf(float(lo.call("hide_age_s")), 0.1)
		hides = _int_or_0(lo.get("hides"))
		var wv: Variant = lo.get("wanted")
		wanted = wv is bool and bool(wv)
		var pp: Variant = lo.get("police_pts")
		cops = (pp as Array).size() if pp is Array else 0
	row["wanted"] = wanted
	row["cops"] = cops
	row["cop_hold"] = k3[0]
	row["cop_away"] = k3[1]
	row["cdef"] = k3[2]
	row["cbrk"] = k3[3]
	row["evade"] = k3[4]
	row["fc"] = fc
	row["push"] = push
	row["pub"] = pub
	row["bursts"] = bursts
	row["empty"] = empty
	row["seek"] = seek
	row["stuck"] = stuck_n
	row["hide"] = hide
	row["hides"] = hides


static func _int_or_0(v: Variant) -> int:
	return int(v) if v is int or v is float else 0


## Kosten und Zähler (7.1, 12)
func stats() -> Dictionary:
	var out := _st.duplicate()
	for k in _parts.keys():
		out[k] = (_parts[k] as Dictionary).duplicate()
	var ex_total := 0
	var ex_max := 0
	var ex_n := 0
	var rej := 0
	var fr: Dictionary = Commands.fog_rejects()
	var levels := {}
	for p in _seat_order:
		var hs := _hand_stats(int(p))
		ex_total += _sum_us(hs.get("us_exec_total", 0))
		ex_max = maxi(ex_max, _max_us(hs.get("us_exec_max", 0)))
		ex_n += int(hs.get("cmds", 0))
		rej += int(fr.get(int(p), 0))
		levels["%d" % int(p)] = str((_seats[p] as Dictionary)["level"])
	out["exec"] = {"us_total": ex_total, "us_max": ex_max, "frames": ex_n}
	out["bot_fog_reject"] = rej
	out["seats"] = _seat_order.size()
	out["levels"] = levels
	out["teams"] = _team_order.size()
	var oc := 0
	var infl_max := 0
	for t in _team_order:
		var cmd: Variant = (_teams[t] as Dictionary).get("cmd")
		if cmd is Object and is_instance_valid(cmd):
			var cs: Dictionary = (cmd as Object).call("stats")
			oc = maxi(oc, int(cs.get("ocoka_us", 0)))
			infl_max = maxi(infl_max, int((cs.get("infl", {}) as Dictionary).get("us_max", 0)) if cs.get("infl") is Dictionary else 0)
	out["ocoka_us"] = oc
	out["infl_build_us_max"] = infl_max
	out["now_ms"] = _now_ms
	out["decided"] = _decided
	out["ai_map"] = _ai_map
	out["solo"] = _solo
	return out


## Wechsel einer Methode oder Rolle (Kommandant): Signal plan_changed {t, p, m, role, why, sec} (match_log „bot_plan“)
func note_plan(d: Dictionary) -> void:
	_st["plans_changed"] += 1
	plan_changed.emit(d)


## Öffentliches Kartenwissen eines Teams (Stammspieler-Wissen, KONZEPT 2.3): eigene/fremde Basen und Startplätze, Mitte, Stadtstufe.
## Keine Sitzart, keine Lage einer Figur.
func world_of(team: int) -> Dictionary:
	return (_world.get(team, {}) as Dictionary).duplicate(true) if _world.has(team) else {"team": team, "own_base": -1,
			"foe_bases": [], "own_starts": [], "foe_starts": [], "center": Vector3.ZERO, "city": _city, "open_city": _open_city}


# ==============================================================================
#  PRÜFSTAND (nur Treiber; Namen GENAU wie Vertrag 7.1)
# ==============================================================================

## Einen registrierten Trupp zum Computerplatz machen. Den lokalen Platz des Rechners prüft der Treiber (dieser Ordner kennt ihn nicht).
func debug_attach(player: int, level: String) -> bool:
	var lv := _norm_level(level)
	if _seats.has(player):
		debug_set_level(player, lv)
		return true
	var ok := _attach(player, lv, false)
	if ok:
		_st["attached"] += 1
	return ok


func debug_detach(player: int) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	var hand: Variant = s.get("hand")
	if hand is Object and (hand as Object).has_method("release_all"):
		(hand as Object).call("release_all")
	var td: Dictionary = _teams.get(int(s["team"]), {})
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("remove_seat", player)
	var lead: Variant = s.get("lead")
	if lead is Node and is_instance_valid(lead):
		(lead as Node).queue_free()
	if td.has("seats"):
		(td["seats"] as Array).erase(player)
	_seats.erase(player)
	_seat_order.erase(player)
	_think_wait.erase(player)
	_report_cache.clear()   # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: Platz weg → Bericht neu rechnen
	_st["detached"] += 1


func debug_set_level(player: int, level: String) -> void:
	if not _seats.has(player):
		return
	var lv := _norm_level(level)
	var s: Dictionary = _seats[player]
	var row := _row(lv)
	s["level"] = lv
	s["row"] = row
	s["think_ms"] = _think_ms(row)
	_report_cache.clear()   # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: Stufe geändert → Bericht neu rechnen
	var hand: Variant = s.get("hand")
	if hand is Object and (hand as Object).has_method("set_row"):
		(hand as Object).call("set_row", row)
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("set_level"):
		(lead as Object).call("set_level", lv, row)
	var td: Dictionary = _teams.get(int(s["team"]), {})
	var sense: Variant = td.get("sense")
	if sense is Object and (sense as Object).has_method("add_seat"):
		(sense as Object).call("add_seat", _sense_seat(s))
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("add_seat", _cmd_seat(s))


## Jeder Platz plant allein, keine Bündelung über die Tafel
func debug_solo(on: bool) -> void:
	_solo = on
	for t in _team_order:
		var cmd: Variant = (_teams[t] as Dictionary).get("cmd")
		if cmd is Object and is_instance_valid(cmd):
			(cmd as Object).call("set_solo", on)


func debug_lane(player: int, center: Vector3, radius: float) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	var td: Dictionary = _teams.get(int(s["team"]), {})
	var sense: Variant = td.get("sense")
	if sense is Object and (sense as Object).has_method("set_lane"):
		(sense as Object).call("set_lane", player, center, radius)
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("set_lane"):
		(lead as Object).call("set_lane", center, radius)
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("set_lane", player, center, radius)


func debug_hold(player: int, on: bool) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("hold"):
		(lead as Object).call("hold", on)
	var hand: Variant = s.get("hand")
	if hand is Object and (hand as Object).has_method("hold"):
		(hand as Object).call("hold", on)


## Erinnerung und Verzugswürfel des Platzes, Fehlerbudget, Pläne
func debug_reset(player: int) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	var td: Dictionary = _teams.get(int(s["team"]), {})
	var sense: Variant = td.get("sense")
	if sense is Object and (sense as Object).has_method("reset"):
		(sense as Object).call("reset", player)
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("reset"):
		(lead as Object).call("reset")
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("reset_seat", player)
	var board: Variant = td.get("board")
	if board is Object and (board as Object).has_method("reset_seat"):
		(board as Object).call("reset_seat", player)


## Weg über den Graphen samt Portalen zu einem Knoten (Truppführer)
func debug_goto(player: int, node: int) -> bool:
	if not _seats.has(player):
		return false
	var lead: Variant = (_seats[player] as Dictionary).get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("goto_node"):
		return bool((lead as Object).call("goto_node", node))
	return false


## Methode erzwingen ("" = aus) – im Kommandanten (Plan der Gruppe) und im Truppführer
func debug_force(player: int, method: String) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	var td: Dictionary = _teams.get(int(s["team"]), {})
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		(cmd as Object).call("force", player, method)
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("force"):
		(lead as Object).call("force", method)


## Messwerte eines Platzes (16.3): Truppführer-Probe (Reaktion, Gangart, Fokus, Medikit, Ausweichen, Festhänger, Deckung, Fehler,
## Aktionspunkte) + Plan des Kommandanten
func probe(player: int) -> Dictionary:
	if not _seats.has(player):
		return {}
	var s: Dictionary = _seats[player]
	var out := {}
	var hs := _hand_stats(player)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: dazu rejects, starved und friendly_cut der Hand (Diagnose Z17)
	for k in ["react", "react_busy", "react_violations", "fog_rej", "fog_drop", "points", "dropped", "cmds", "view_switches",
			"rejects", "starved", "friendly_cut",
			# E4a (2026-11-23), Vertrag E4 7.6: Spitze erlaubt, Zählerspiegel, Seiteneimer, Kontaktproben
			"apm_peak_allowed", "rate_debt", "rate_over", "debt_why", "side_starved", "first_seen_ms", "first_team_ms",
			"first_line_ms", "first_hit_ms", "first_public"]:
		if hs.has(k):
			out[k] = hs[k]
	out["side_rates"] = _side_rates()
	out["apm"] = {"mean": hs.get("apm_mean", 0.0), "peak2": hs.get("apm_peak2", 0.0)}
	var lead: Variant = s.get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("probe"):
		var lp: Variant = (lead as Object).call("probe")
		if lp is Dictionary:
			for k in (lp as Dictionary).keys():
				out[k] = (lp as Dictionary)[k]
	var info := _seat_info(player)
	out["method"] = str(info.get("method", ""))
	out["role"] = str(info.get("role", ""))
	out["group"] = int(info.get("group", -1))
	out["cmd_plan_changes"] = int(info.get("plan_changes", 0))
	if not out.has("plan_changes"):
		out["plan_changes"] = out["cmd_plan_changes"]
	if not out.has("mistakes"):
		out["mistakes"] = _mistakes_of(player)
	out["level"] = str(s["level"])
	out["takeover"] = bool(s.get("takeover", false))
	return out


# ==============================================================================
#  INTERN: Teams und Plätze anlegen
# ==============================================================================

func _seat_entry(p: int, t: int, level: String, takeover: bool) -> Dictionary:
	var se := _start_entry(p)
	var row := _row(level)
	return {"player": p, "team": t, "level": level, "row": row, "agents": int(se.get("agents", 4)), "base": int(se.get("base", -1)),
			"rng": null, "hand": null, "lead": null, "next_think_ms": 0, "think_ms": _think_ms(row), "takeover": takeover,
			"since_ms": _now_ms}


## Team mit seinen Computerplätzen anlegen (Sinne, Tafel, Kommandant, je Platz Hand und Truppführer)
func _make_team(t: int, seat_list: Array) -> void:
	var sense := _new_obj(BOT_SENSE_PATH)
	if sense == null:
		push_warning("Bots: %s fehlt oder lädt nicht – Team %d ohne Computer" % [BOT_SENSE_PATH, t])
		return
	var board := _new_obj(TEAM_BOARD_PATH)
	var team_rng := RandomNumberGenerator.new()
	team_rng.seed = hash([_seed, _game, _match, t, "plan"])   # MP-PRÜFUNG (2026-11-30): + _match
	for s in seat_list:
		var sd: Dictionary = s
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([_seed, _game, _match, int(sd["player"]), t, "e3"])   # MP-PRÜFUNG (2026-11-30): + _match
		sd["rng"] = rng
	var sense_seats: Array = []
	var cmd_seats: Array = []
	for s in seat_list:
		sense_seats.append(_sense_seat(s))
		cmd_seats.append(_cmd_seat(s))
	sense.call("setup", _main, t, sense_seats, _graph, _city, _open_city)
	var cmd: Node = null
	var cmd_obj := _new_obj(COMMANDER_PATH)
	if cmd_obj is Node:
		cmd = cmd_obj
		cmd.name = "BotTeam_" + _team_letter(t)
		add_child(cmd)
		cmd.call("setup", self, _main, t, cmd_seats, sense, board, _graph, team_rng)
	else:
		push_warning("Bots: %s fehlt oder lädt nicht – Team %d ohne Kommandant" % [COMMANDER_PATH, t])
	_teams[t] = {"team": t, "letter": _team_letter(t), "sense": sense, "board": board, "cmd": cmd, "rng": team_rng, "seats": [],
			"next_sense_ms": _now_ms + 40 * _team_order.size(), "bucket": _side_bucket()}
	_team_order.append(t)
	_team_order.sort()
	for s in seat_list:
		_make_seat(s, _teams[t])


## Platz anlegen: Hand (hier angelegt, Vertrag 15.3) mit Budget-Basis, Truppführer „Bot_P<n>“ unter dem Kommandanten
func _make_seat(s: Dictionary, td: Dictionary) -> void:
	var p := int(s["player"])
	var hand := _new_obj(BOT_HAND_PATH)
	if hand != null:
		hand.call("setup", _main, self, p, s["row"], s["rng"], td["sense"])
		# E4a (2026-11-23), Vertrag E4 2 (1e): EIN Seiteneimer je CPU-Team (geteiltes Dictionary) für jede Hand dieses Teams
		if hand.has_method("set_side_bucket") and td.get("bucket") is Dictionary:
			hand.call("set_side_bucket", td["bucket"])
	s["hand"] = hand
	_seats[p] = s
	(td["seats"] as Array).append(p)
	_seat_order.append(p)
	_seat_order.sort()
	_report_cache.clear()   # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: neuer Platz → Bericht neu rechnen
	_set_base_now(p)
	var cmd: Variant = td.get("cmd")
	var lead_obj := _new_obj(SQUAD_LEAD_PATH)
	if lead_obj is Node:
		var lead: Node = lead_obj
		lead.name = "Bot_P%d" % p
		if cmd is Node and is_instance_valid(cmd):
			(cmd as Node).add_child(lead)
		else:
			add_child(lead)
		lead.call("setup", self, _main, p, str(s["level"]), s["row"], s["rng"], td["sense"], td["board"], cmd, _graph, hand)
		s["lead"] = lead
	else:
		push_warning("Bots: %s fehlt oder lädt nicht – P%d ohne Truppführer" % [SQUAD_LEAD_PATH, p])
	# Phasenversatz der Truppführer-Takte
	var k := _seat_order.find(p)
	s["next_think_ms"] = _now_ms + int(float(s["think_ms"]) * float(k + 1) / float(maxi(_seat_order.size(), 1)))


## Platz nachträglich (Übernahme, Prüfstand): Team ggf. neu, sonst Sinne/Kommandant erweitern
func _attach(player: int, level: String, takeover: bool) -> bool:
	if player <= 0:
		return false
	var se := _start_entry(player)
	var t := int(se.get("team", 0))
	if t <= 0:
		t = Squads.team_of_player(player)
	if t <= 0:
		return false
	var seat := _seat_entry(player, t, level, takeover)
	if not _teams.has(t):
		_make_team(t, [seat])
		if not _seats.has(player):
			return false
	else:
		var td: Dictionary = _teams[t]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([_seed, _game, _match, player, t, "e3"])   # MP-PRÜFUNG (2026-11-30): + _match
		seat["rng"] = rng
		var sense: Variant = td.get("sense")
		if sense is Object and (sense as Object).has_method("add_seat"):
			(sense as Object).call("add_seat", _sense_seat(seat))
		var cmd: Variant = td.get("cmd")
		if cmd is Object and is_instance_valid(cmd):
			(cmd as Object).call("add_seat", _cmd_seat(seat))
		_make_seat(seat, td)
	if _agents_now(player) <= 0 and not takeover:
		debug_detach(player)
		return false
	return true


## Budget-Basis der Hand (5.2): Agenten des Platzes jetzt (bei GO bzw. Übernahme), sonst START agents
func _set_base_now(p: int) -> void:
	var s: Dictionary = _seats[p]
	var n := _agents_now(p)
	if n <= 0:
		n = int(s.get("agents", 4))
	var hand: Variant = s.get("hand")
	if hand is Object and (hand as Object).has_method("set_base"):
		(hand as Object).call("set_base", n)


func _agents_now(p: int) -> int:
	if not _seats.has(p):
		return 0
	var td: Dictionary = _teams.get(int((_seats[p] as Dictionary)["team"]), {})
	var sense: Variant = td.get("sense")
	if not (sense is Object):
		return 0
	if (sense as Object).has_method("own_agents"):
		var a: Variant = (sense as Object).call("own_agents", p)
		return (a as Array).size() if a is Array else 0
	if (sense as Object).has_method("own"):
		var o: Variant = (sense as Object).call("own", p)
		return (o as Array).size() if o is Array else 0
	return 0


## Platz für die Sinne: {player, level, row, rng} (RNG des Platzes für den Verzugswürfel, Vertrag 2.4)
func _sense_seat(s: Dictionary) -> Dictionary:
	return {"player": int(s["player"]), "level": str(s["level"]), "row": s["row"], "rng": s.get("rng")}


## Platz für den Kommandanten: {player, level, row, base, agents}
func _cmd_seat(s: Dictionary) -> Dictionary:
	return {"player": int(s["player"]), "level": str(s["level"]), "row": s["row"], "base": int(s.get("base", -1)),
			"agents": int(s.get("agents", 4))}


## Öffentliches Kartenwissen je Team aus START (Basen, Startplätze) und dem Graphen (Mitte); ohne Startplätze (OPEN CITY) die festen
## Startplätze aus MpTuning.versus_starts (Stammspieler-Wissen, Vertrag 8.5)
func _build_world() -> void:
	_world.clear()
	var base_of := {}
	var starts_of := {}
	var teams: Array = []
	var list: Variant = _start.get("players")
	if list is Array:
		for e in (list as Array):
			if not (e is Dictionary):
				continue
			var ed: Dictionary = e
			var t := int(ed.get("team", 0))
			if t <= 0:
				continue
			if not teams.has(t):
				teams.append(t)
			if ed.has("base") and not base_of.has(t):
				base_of[t] = int(ed["base"])
			if not starts_of.has(t):
				starts_of[t] = []
			var st: Variant = ed.get("starts")
			if st is Array:
				for pt in (st as Array):
					var v := _vec_of(pt)
					if v.is_finite():
						(starts_of[t] as Array).append(v)
	teams.sort()
	var sides := int(_start.get("sides", teams.size())) if _start.get("sides") is int else teams.size()   # E4a (2026-11-23)
	var fixed: Array = []
	if _tun != null:
		var fs: Variant = _tun.call("versus_starts", 11 if _open_city else 5)
		fixed = fs if fs is Array else []
	for i in teams.size():
		var t2 := int(teams[i])
		if (starts_of.get(t2, []) as Array).is_empty() and not fixed.is_empty():
			starts_of[t2] = [fixed[i % fixed.size()]]
	var center := Vector3.ZERO
	if _graph != null and _graph.get("center") is Vector3:
		center = _graph.get("center")
	for t3 in teams:
		var foe_bases: Array = []
		var foe_starts: Array = []
		for o in teams:
			if int(o) == int(t3):
				continue
			if base_of.has(o) and not foe_bases.has(base_of[o]):
				foe_bases.append(base_of[o])
			foe_starts.append_array(starts_of.get(o, []))
		_world[int(t3)] = {"team": int(t3), "own_base": int(base_of.get(t3, -1)), "foe_bases": foe_bases,
				"own_starts": (starts_of.get(t3, []) as Array).duplicate(), "foe_starts": foe_starts, "center": center, "city": _city,
				"open_city": _open_city,
				# E4a (2026-11-23), Vertrag E4 3.5/5.5: Seitenzahl bei GO (öffentlich, Lobby/Wertungszeile), Basen je Team (öffentliches
				# Kartenwissen aus START), Stadtfaktor, eigene Platz-Fraktion (nur ALIGNED, nur CPU-Plätze dieses Teams)
				# E4a (2026-11-23), Integration (Gegenleser ehrlichkeit 2): KEINE Zuordnung Team → Basis mehr ("base_of") – im FFA zeigt
				# kein Bildschirm, welche Seite an welcher Basis sitzt; THIRD fällt auf Punkte um den Gefechtsort zurück (_roles_third)
				"sides": sides, "ffa": sides >= 3, "city_factor": _city_factor(),
				"own_faction": _team_faction(int(t3))}


## E4a (2026-11-23), Vertrag E4 2 (1e): Seiteneimer eines CPU-Teams – Summe der Raten ≤ side_apm_cap, Summe der Spitzen ≤ side_peak_cap
## je 2 s (KONZEPT 2.4/5.3, Deckel am 90. Perzentil der Menschen); jede Hand des Teams prüft und zahlt dort zusätzlich
func _side_bucket() -> Dictionary:
	var bf: Dictionary = _tc.get("BOT_FIXED", {}) if _tc.get("BOT_FIXED") is Dictionary else {}
	var cap := float(bf.get("side_peak_cap", 5))
	return {"rate": float(bf.get("side_apm_cap", 2.5)), "cap": cap, "tok": cap, "t_ms": _now_ms, "spent": [], "counted": 0,
			"peak": 0, "t0": _now_ms}


## E4a (2026-11-23), Vertrag E4 5.5: Stadtfaktor der Partie (BOT_FIXED.city_factor nach Stadtstufe)
func _city_factor() -> float:
	var bf: Dictionary = _tc.get("BOT_FIXED", {}) if _tc.get("BOT_FIXED") is Dictionary else {}
	var cf: Variant = bf.get("city_factor")
	if cf is Dictionary:
		return float((cf as Dictionary).get(_city, 1.0))
	return 0.0 if _city == "off" else (0.6 if _city == "calm" else 1.0)


## E4a (2026-11-23), Vertrag E4 5.5: eigene Platz-Fraktion eines Teams (kleinster CPU-Platz; "" = NEUTRAL bzw. kein CPU-Platz)
func _team_faction(t: int) -> String:
	if not _aligned:
		return ""
	var keys: Array = _faction_of.keys()
	keys.sort()
	for p in keys:
		var se := _start_entry(int(p))
		if int(se.get("team", 0)) == t:
			return str(_faction_of[p])
	return ""


## E4a (2026-11-23), Vertrag E4 7.6: gemessene Summe der gezählten Befehle je CPU-Team (Seiteneimer): {Team: {mean, peak2}}
func _side_rates() -> Dictionary:
	var out := {}
	for t in _teams.keys():
		var b: Variant = (_teams[t] as Dictionary).get("bucket")
		if not (b is Dictionary):
			continue
		var bd: Dictionary = b
		var el := maxf(float(_now_ms - int(bd.get("t0", 0))) / 1000.0, 1.0)
		out[int(t)] = {"mean": float(bd.get("counted", 0)) / el, "peak2": int(bd.get("peak", 0))}
	return out


# ==============================================================================
#  KLEINE HILFEN
# ==============================================================================

func _load_tuning() -> void:
	if ResourceLoader.exists(TUNING_PATH):
		var t: Variant = load(TUNING_PATH)
		if t is Script:
			_tun = t
			_tc = (t as Script).get_script_constant_map()
	_perf = PERF_DEFAULT.duplicate()
	var bp: Variant = _tc.get("BOT_PERF")
	if bp is Dictionary:
		for k in (bp as Dictionary).keys():
			_perf[k] = (bp as Dictionary)[k]


func _row(level: String) -> Dictionary:
	if _tun != null:
		var r: Variant = _tun.call("bot_level", level)
		if r is Dictionary:
			return r
	return {}


func _think_ms(row: Dictionary) -> int:
	return int(1000.0 / maxf(float(row.get("lead_hz", 4)), 0.5))


func _norm_level(level: String) -> String:
	var l := level.to_lower()
	return l if LEVELS.has(l) else "medium"


func _team_letter(t: int) -> String:
	if _tun != null:
		return str(_tun.call("team_letter", t))
	return str(t)


## Stadtstufe aus START ("city" bzw. options.city), sonst die Vorgabe der Karte (mp.defaults.city), sonst "full"
func _city_level(main: Node) -> String:
	var c: Variant = _start.get("city")
	if c is String and str(c) != "":
		return str(c)
	var o: Variant = _start.get("options")
	if o is Dictionary and (o as Dictionary).get("city") is String and str((o as Dictionary)["city"]) != "":
		return str((o as Dictionary)["city"])
	var m: Variant = main.get("mission")
	if m is Dictionary:
		var mp: Variant = (m as Dictionary).get("mp")
		if mp is Dictionary and (mp as Dictionary).get("defaults") is Dictionary:
			var dc: Variant = ((mp as Dictionary)["defaults"] as Dictionary).get("city")
			if dc is String and str(dc) != "":
				return str(dc)
	return "full"


func _start_entry(p: int) -> Dictionary:
	var list: Variant = _start.get("players")
	if list is Array:
		for e in (list as Array):
			if e is Dictionary and int((e as Dictionary).get("player", 0)) == p:
				return e
	return {}


func _new_obj(path: String) -> Object:
	if not ResourceLoader.exists(path):
		return null
	var scr: Variant = load(path)
	if not (scr is Script) or not (scr as Script).can_instantiate():
		return null
	return (scr as Script).new()


func _seat_info(p: int) -> Dictionary:
	if not _seats.has(p):
		return {}
	var td: Dictionary = _teams.get(int((_seats[p] as Dictionary)["team"]), {})
	var cmd: Variant = td.get("cmd")
	if cmd is Object and is_instance_valid(cmd):
		var v: Variant = (cmd as Object).call("seat_info", p)
		return v if v is Dictionary else {}
	return {}


func _hand_stats(p: int) -> Dictionary:
	if not _seats.has(p):
		return {}
	var hand: Variant = (_seats[p] as Dictionary).get("hand")
	if hand is Object and (hand as Object).has_method("stats"):
		var v: Variant = (hand as Object).call("stats")
		return v if v is Dictionary else {}
	return {}


func _mistakes_of(p: int) -> Array:
	if not _seats.has(p):
		return []
	var lead: Variant = (_seats[p] as Dictionary).get("lead")
	if lead is Object and is_instance_valid(lead) and (lead as Object).has_method("mistakes"):
		var v: Variant = (lead as Object).call("mistakes")
		return v if v is Array else []
	return []


func _react_of(hs: Dictionary) -> PackedFloat32Array:
	var r: Variant = hs.get("react")
	if r is PackedFloat32Array:
		return r
	var out := PackedFloat32Array()
	if r is Array:
		for x in (r as Array):
			out.append(float(x))
	return out


## Perzentil q (0..1) einer Stichprobe (s), −1 ohne Werte
static func _pct(v: PackedFloat32Array, q: float) -> float:
	if v.is_empty():
		return -1.0
	var s := v.duplicate()
	s.sort()
	var i := clampi(int(round(q * float(s.size() - 1))), 0, s.size() - 1)
	return snappedf(s[i], 0.01)


static func _sum_us(v) -> int:
	if v is Dictionary:
		var n := 0
		for k in (v as Dictionary).keys():
			n += int((v as Dictionary)[k])
		return n
	return int(v) if v is int or v is float else 0


static func _max_us(v) -> int:
	if v is Dictionary:
		var n := 0
		for k in (v as Dictionary).keys():
			n = maxi(n, int((v as Dictionary)[k]))
		return n
	return int(v) if v is int or v is float else 0


static func _vec_of(pt) -> Vector3:
	if pt is Vector3:
		return pt
	if pt is Dictionary:
		return _vec_of((pt as Dictionary).get("pos"))
	if pt is Array and (pt as Array).size() >= 3:
		return Vector3(float(pt[0]), float(pt[1]), float(pt[2]))
	return Vector3.INF


# ==============================================================================
#  BERICHT: Formulierung (7.6, englisch GROSS)
# ==============================================================================

func _event_text(p: int, key: String, d: Dictionary, t: float) -> String:
	var ts := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	var sec := str(d.get("sec", ""))
	if sec == "" and d.get("at") is Vector3:
		sec = _sector_of(d["at"])
	match key:
		"OPENED":
			var via := str(d.get("via", ""))
			var via_txt := " VIA %s" % via if via != "" else ""
			match str(d.get("role", "MID")):
				"FLANK":
					var side := str(d.get("side", ""))
					return "%s P%d OPENED ON THE %sFLANK%s" % [ts, p, side + " " if side != "" else "", via_txt]
				"LURK":
					return "%s P%d OPENED LURKING AT %s" % [ts, p, sec if sec != "" else via]
			return "%s P%d OPENED THROUGH THE MIDDLE%s" % [ts, p, via_txt]
		"REGROUPED":
			return "%s P%d REGROUPED%s" % [ts, p, " AT %s" % sec if sec != "" else ""]
		"SCOUTED":
			return "%s P%d SCOUTED%s" % [ts, p, " TOWARD %s" % sec if sec != "" else ""]
		"HUNTED":
			var target := int(d.get("target", 0))
			var why := str(d.get("why", ""))
			return "%s P%d HUNTED%s%s%s" % [ts, p, " P%d" % target if target > 0 else "", " AT %s" % sec if sec != "" else "",
					" (%s)" % why if why != "" else ""]
		"FLANKED":
			var via2 := str(d.get("via", sec))
			var partner := int(d.get("partner", 0))
			return "%s P%d FLANKED%s%s" % [ts, p, " VIA %s" % via2 if via2 != "" else "",
					" WHILE P%d HELD" % partner if partner > 0 else ""]
		"HELD":
			var own := int(d.get("own", 0))
			var foe := int(d.get("foe", 0))
			return "%s P%d HELD%s%s" % [ts, p, " %s" % sec if sec != "" else "", " – AHEAD %d–%d" % [own, foe] if own > foe else ""]
		"RETREATED":
			var own2 := int(d.get("own", 0))
			var foe2 := int(d.get("foe", 0))
			return "%s P%d RETREATED%s" % [ts, p, " – OUTNUMBERED %d VS %d" % [own2, foe2] if foe2 > own2 else ""]
		# E4a (2026-11-23), Vertrag E4 7.5: FFA-Zeilen
		"THIRD":
			return "%s P%d WAITED AS THIRD PARTY%s" % [ts, p, " AT %s" % sec if sec != "" else ""]
		"ATTACKED":
			var tgt := int(d.get("target", 0))
			var eng := int(d.get("engaged", 0))
			if tgt <= 0:
				return ""
			return "%s P%d ATTACKED P%d%s" % [ts, p, tgt, " (ENGAGED WITH P%d)" % eng if eng > 0 else ""]
	return ""


func _weight(key: String) -> float:
	match key:
		"OPENED":
			return 9.0
		"RETREATED":
			return 6.0
		"ATTACKED", "THIRD":
			return 5.5   # E4a (2026-11-23)
		"FLANKED":
			return 5.0
		"REGROUPED":
			return 4.0
		"HUNTED":
			return 3.0
		"HELD":
			return 2.0
		"SCOUTED":
			return 1.0
	return 0.5


func _has_key(picked: Array, key: String) -> bool:
	for e in picked:
		if str((e as Array)[4]) == key:
			return true
	return false


func _sector_of(pos: Vector3) -> String:
	if _graph == null or not pos.is_finite() or not _graph.has_method("sector_name"):
		return ""
	var n := -1
	if _graph.has_method("nearest_place"):
		n = int(_graph.call("nearest_place", pos))
	elif _graph.has_method("place_at"):
		n = int(_graph.call("place_at", pos))
	return str(_graph.call("sector_name", n)) if n >= 0 else ""
