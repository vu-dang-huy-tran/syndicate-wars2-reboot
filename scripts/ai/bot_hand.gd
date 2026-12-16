extends RefCounted
## bot_hand.gd – DIE HAND EINES COMPUTERPLATZES (VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 5, KONZEPT 2.4).
## Alles, was ein Computerplatz tut, geht hier als Befehl über Commands.execute hinaus – derselbe Weg, dieselbe Prüfung, derselbe
## Zähler wie beim Menschen. Die Hand macht aus den Wünschen des Truppführers Klicks mit menschlichen Grenzen:
##   - Reaktionsverzug: eine Aktion auf einen Feind geht erst, wenn reacted() (now − since_ms ≥ delay_ms aus sense.foes_for).
##   - Blickpunkt (virtuelle Kamera, view_m): Aktionen weiter weg kosten einen Blickwechsel (view_switch_s ohne neue Aktion).
##   - Aufmerksamkeit: Token-Eimer (Rate apm_mean × s, Fassung apm_peak2 × s, s fest ab GO) und höchstens apm_peak2 × s
##     gezählte Befehle in jedem 2-s-Fenster – gezählt wird wie in Commands.rates() (ein Zähler für alle).
##   - Eine Maus: EIN Schnappschuss (PlayerAim), höchstens ein Ziel; das Ziel wird erst bei der Ausführung frisch aus
##     sense.foe_node geholt, die Warteschlange trägt nur Ids und Lagen. Verschwindet das Abzugsziel im Nebel, zielt die Hand
##     sofort auf die letzte Lage (walker null) und lässt nach der Salve los.
##   - Rhythmus: ≤ 1 move je move_gap_s, kein move < move_same_m neben dem letzten, MOVE-artige nur nach director.claim_move().
## Kein Knoten, keine globale Zufallszahl (nur der Würfel des Platzes vom Director), kein print. Liest eigene Agenten nur über
## sense.own/own_agents/team_all, Feinde nur über sense.foes_for/foe_node.

const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
const PlayerAim = preload("res://scripts/net/player_aim.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const AIM_PATH := "res://scripts/ai/bot_aim.gd"
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"

const KINDS := ["move", "stop", "fire", "aim", "release", "stance", "draw", "holster", "medikit", "lift", "entrance", "weapon",
		"pickup"]
const WAIT_MS := [1500, 1500, 800, 500]   # Vorrang 0 ÜBERLEBEN, 1 FEUER, 2 STELLUNG, 3 AUFTRAG: so lange wartet eine Aktion
const FIRE_SAME_MS := 2000                # wie der Zähler: FIRE_PRESS auf dasselbe Ziel binnen 2 s zählt nicht
const STANCE_SAME_MS := 500               # wie der Zähler: STANCE höchstens einmal je 0,5 s
const WINDOW_MS := 2000                   # 2-s-Fenster der Spitze (apm_peak2)
const FOG_DROP_M := 30.0                  # Punktschuss auf die letzte Lage nur so nah, sonst verworfen (fog_drop)
const REVEAL_POLL_MS := 100               # neue Aufdeckungen für die Reaktionsprobe so oft nachsehen
const BUSY_MS := 2000                     # lief in den 2 s vor dem Aufdecken ein Befehl, zählt die Probe nicht (busy)
const MERGE_MS := 300                     # gleichzeitige Aufdeckungen = eine Probe
const ACTS_MAX := 32
const POINTS_MAX := 32
const VIEW_SMOOTH := 4.0                  # 1/s: der Blickpunkt folgt der Mitte der eigenen Agenten
const VIEW_AWAY_MS := 1000                # nach einem Blickwechsel bleibt der Blick so lange dort (plus view_switch_s)
const UPSTAIRS_M := 1.0                   # so weit über/unter dem Boden = Etage/Keller (cmd.hit, wie der Bodentreffer des Klicks)
const STANCE_MAX := 0.5                   # nie ≥ 0,6 (STANCE_ALL_ARMED greift sonst Zivilisten an)
const HEAD_BODY := 1.2
const N_LEVEL_DEFAULT := 1                # tac_graph.N_LEVEL / N_DECK (falls die Konstanten fehlen)
const N_DECK_DEFAULT := 2
# E4a (2026-11-23), Vertrag E4 2 (1d)/(1)/(6): Token-Reserve, Kontaktproben, Zählerspiegel
const RESERVE_TOK := 1.0                  # Vorrang 3 nur, wenn danach so viele Token bleiben (Vorrang 0/1/2 dürfen sie nehmen)
const CONTACT_GAP_MS := 3000              # Kontaktprobe: neuer Kontakt nach so langer Zeit ohne sichtbaren (reagierten) Feind
const PROBE_MAX := 64                     # höchstens so viele Kontakte je Probe-Liste

var _main: Node = null
var _director: Object = null
var _player := 0
var _row := {}
var _rng: RandomNumberGenerator = null
var _sense: Object = null
var _aim_lib: Variant = null              # bot_aim.gd (statisch)
var _aim: PlayerAim = null                # DIE EINE Maus dieses Platzes
var _fixed := {}                          # MpTuning.BOT_FIXED
# Aufmerksamkeit
var _s := 1.0                             # Budget-Basis max(0,5; Agenten bei GO / 4) – für die Partie fest (K8 Nacharbeit)
var _rate := 1.2
var _cap := 3.0
var _peak := 3
var _tok := 3.0
var _spent: Array = []                    # Bot-Uhr bezahlter Token (gleitendes 2-s-Fenster)
var _queue: Array = []
var _hold := false
var _now := 0
var _frame_n := 0
var _moved_frame := -1
var _last_move_ms := -100000
var _last_move_pt := Vector3.INF
var _last_move_ids: Array = []
var _press_id := -1                       # Ziel-Id des letzten FIRE_PRESS (wie der Zähler es sieht; 0 = Punkt)
var _press_ms := -100000
var _stance_ms := -100000
var _paid_foe := -1                       # Ziel, für das zuletzt ein Ziel-Token bezahlt wurde (aim)
var _paid_ms := -100000
var _paid_open := false                   # bezahltes aim, dessen gezählter FIRE_PRESS noch aussteht
# Abzug (laufende Salve)
var _firing := false
var _trig_foe := 0
var _trig_last := Vector3.INF
var _trig_group: Array = []
var _trig_head := HEAD_BODY
var _trig_until := 0
var _trig_lost := false
# Zielen ohne Abzug (wird ebenso nachgeführt)
var _aim_foe := 0
var _aim_last := Vector3.INF
var _aim_group: Array = []
var _aim_head := HEAD_BODY
var _next_track := 0
# Wache: Feind, dessen Knoten zuletzt im Schnappschuss stand (squad.aim folgt nie einem verborgenen Knoten)
var _snap_foe := 0
var _snap_last := Vector3.INF
# Blick
var _view := Vector3.INF
var _view_away_until := 0
var _view_block_until := 0
# Reaktionsprobe
var _reveal_seen := {}                    # Feind-Id -> since_ms des zuletzt bemerkten Abschnitts
var _open: Array = []                     # offene Proben [{"since", "delay"}]
var _acts: Array = []                     # Bot-Uhr der letzten ausgeführten Aktionen
var _next_poll := 0
# Messung
var _t_base := 0
var _based := false
var _counted_n := 0                       # gezählte Befehle (Spiegel von Commands.rates) seit set_base
var _counted_win: Array = []
var _peak_meas := 0
var _react := PackedFloat32Array()
var _by_verb := {}
var _rejects := {}
var _us_max := {}
var _us_total := {}
var _points: Array = []
var _n_level := N_LEVEL_DEFAULT
var _n_deck := N_DECK_DEFAULT
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K3: friendly_cut = Agenten, die wegen eines Teamagenten in IHRER Linie nicht mitfeuerten
var _st := {"cmds": 0, "dropped": 0, "starved": 0, "react_busy": 0, "react_violations": 0, "fog_rej": 0, "fog_drop": 0,
		"view_switches": 0, "us_total": 0, "us_max": 0, "frames": 0, "friendly_cut": 0,
		# E4a (2026-11-23), Vertrag E4 2 (6)/(1e): Zähler zählte, Hand nicht (rate_debt) · Hand zählte, Zähler nicht · Seiteneimer leer
		"rate_debt": 0, "rate_over": 0, "side_starved": 0}
# E4a (2026-11-23), Vertrag E4 2 (1)/(1e)/(6)
var _cur_prio := 3                        # Vorrang der Aktion, die gerade geprüft wird (Token-Reserve 2 (1d))
var _side: Dictionary = {}                # Seiteneimer des Teams {rate, cap, tok, t_ms, spent, counted, peak, t0} (Director, geteilt)
var _debt_why := {}                       # rate_debt je Verb (Ursache für die NOTIZ)
var _c_last_ms := -100000                 # Kontaktprobe: zuletzt ein sichtbarer Feind in foes_for
var _first_seen: Array = []               # je Kontakt: Bot-Uhr „sichtbar nach Reaktionsverzug“ (since + delay)
var _first_team: Array = []               # … Teamsicht (since, vor dem Verzug)
var _first_line: Array = []               # … erste Feuergruppe mit Linie in Reichweite (Drills: note_line), −1 = keine
var _first_hit: Array = []                # … erster eigener Treffer (sense.last_hit_by), −1 = keiner
var _first_pub: Array = []                # … Öffentlichkeit am Platz beim Kontaktbeginn (sense.city.public)
var _has_hit_by := false


# ==============================================================================
#  ANLAGE
# ==============================================================================

func setup(main: Node, director: Object, player: int, row: Dictionary, rng: RandomNumberGenerator, sense: Object) -> void:
	_main = main
	_director = director
	# VS PC 1.0 (E3) (2026-11-23), Integration: Hand-Uhr ab der Bot-Uhr (Anlage bei einer Übernahme mitten in der Partie → apm ab dort)
	if director != null and director.has_method("now_ms"):
		_now = int(director.call("now_ms"))
	_player = player
	_rng = rng
	_sense = sense
	_aim_lib = load(AIM_PATH)
	_aim = PlayerAim.new()
	_aim.player = player
	var mt: Variant = load(MP_TUNING_PATH)
	if mt is Script:
		var f: Variant = (mt as Script).get_script_constant_map().get("BOT_FIXED")
		if f is Dictionary:
			_fixed = (f as Dictionary).duplicate(true)
	set_row(row)
	_tok = _cap
	if sense != null and sense.has_method("bind_rng"):
		sense.call("bind_rng", player, rng)
	_has_hit_by = sense != null and sense.has_method("last_hit_by")   # E4a (2026-11-23): Kontaktprobe first_hit_ms
	var g: Variant = _graph()
	if g != null and (g as Object).get_script() is Script:
		var cm: Dictionary = ((g as Object).get_script() as Script).get_script_constant_map()
		_n_level = int(cm.get("N_LEVEL", N_LEVEL_DEFAULT))
		_n_deck = int(cm.get("N_DECK", N_DECK_DEFAULT))


## Stufenwechsel: neue Zeile, gleiches Budget s
func set_row(row: Dictionary) -> void:
	_row = row.duplicate(true) if row != null else {}
	_budget()


## Budget-Basis (Director bei GO bzw. Übernahme): s = max(0,5; Agenten / 4), danach für die Partie fest (Verluste ändern es nicht)
func set_base(agents_at_start: int) -> void:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K8: Untergrenze 0,5 statt 0,25 – 1-Agent-Plätze warteten nach dem Kontakt 3–6 s auf
	# einen Token (sie geben dieselben Gruppenbefehle wie ein 4-Agent-Platz). Abweichung von KONZEPT 5.2 Z14, begründet in NACHARBEIT
	# K8; Mittel und Spitze je Stufe bleiben (B7), Plätze mit ≥ 2 Agenten unverändert.
	# Nacharbeit (2026-11-23), Integration (Gegenleser 2): zugleich Abweichung von KONZEPT 2.4 – im 1v3 mit 2 + 1 + 1 Agenten hat die
	# CPU-Seite zusammen 1,5 statt 1,0 Menschen-Budget; die Spitze bleibt bei EASY-1/MEDIUM-1 ein Befehl je 2 s (floor(2·0,5) =
	# floor(3·0,5) = 1). Wirkung in Z2/Z3 gemessen, Entscheidung offen (E4).
	_s = maxf(0.5, float(agents_at_start) / 4.0)
	_based = true
	_t_base = _now
	_counted_n = 0
	_counted_win.clear()
	_peak_meas = 0
	_budget()
	_tok = _cap


func _budget() -> void:
	var mean := float(_row.get("apm_mean", 1.2))
	var peak2 := float(_row.get("apm_peak2", 3.0))
	_rate = mean * _s
	# E4a (2026-11-23), Vertrag E4 2 (1a): Spitzen-Boden je Platz (peak_floor 2) und Fassung ≥ 2 Token – ein 1-Agent-Platz (s = 0,5)
	# gab sonst nur EINEN Befehl je 2 s (Z2: Sicht → Treffer 6,7–8,1 s). Die Rate bleibt apm_mean × s; nach oben deckelt der
	# Seiteneimer des Teams (2 (1e)).
	_cap = maxf(2.0, peak2 * _s)
	_peak = maxi(int(_fixed_f("peak_floor", 2.0)), int(floor(peak2 * _s + 0.0001)))
	_tok = minf(_tok, _cap)


## E4a (2026-11-23), Vertrag E4 2 (1e): Seiteneimer des Teams – EIN Dictionary je CPU-Team vom Director (geteilt, Verweis):
## {"rate": side_apm_cap, "cap": side_peak_cap, "tok", "t_ms", "spent": Array (Bot-Uhr gezählter Befehle aller Plätze)}. Jede Aktion
## prüft und zahlt dort zusätzlich; darunter gilt der Spitzen-Boden je Platz. Leer = aus.
func set_side_bucket(d: Dictionary) -> void:
	_side = d
	if not _side.is_empty() and not (_side.get("spent") is Array):
		_side["spent"] = []


# ==============================================================================
#  SCHNITTSTELLE
# ==============================================================================

## Aktion einreihen. false = verworfen (Rhythmus, Doppel, ungültig). Kein Feindknoten in a – nur foe (Id) und last_pos.
func request(a: Dictionary) -> bool:
	if _hold:
		return false
	var kind := str(a.get("kind", ""))
	if not KINDS.has(kind):
		_reject("bad kind")
		return false
	if kind == "release":
		_release_now(true)
		return true
	var act := a.duplicate()
	var ag: Variant = a.get("agents")
	act["agents"] = (ag as Array).duplicate() if ag is Array else []
	act["prio"] = clampi(int(a.get("prio", 3)), 0, 3)
	act["t0"] = _now
	act["extra_ms"] = 0
	act["waited"] = false
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K4: verworfen, wenn KEIN Agent der Gruppe läuft (bisher Mitteltempo der Gruppe)
	if kind == "stop" and _moving_agents(act["agents"]).is_empty():
		_reject("not moving")
		return false
	if kind == "move":
		var pt: Variant = a.get("point")
		if not (pt is Vector3) or not (pt as Vector3).is_finite():
			_reject("no point")
			return false
		if _last_move_pt.is_finite() and _overlap(act["agents"], _last_move_ids) \
				and (pt as Vector3).distance_to(_last_move_pt) < _fixed_f("move_same_m", 3.0):
			_reject("same point")
			return false
	# Doppel: dieselbe Art (MOVE-artige nur bei gemeinsamen Agenten) ersetzt den wartenden Eintrag
	for i in range(_queue.size() - 1, -1, -1):
		var q: Dictionary = _queue[i]
		if str(q["kind"]) != kind:
			continue
		if (kind == "move" or kind == "stop") and not _overlap(q["agents"], act["agents"]):
			continue
		_queue.remove_at(i)
	_queue.append(act)
	return true


## Jedes Bild (Director): Token, Blick, Abzugsziel, Proben, Warteschlange
func frame(delta: float, now_ms: int) -> void:
	var t0 := Time.get_ticks_usec()
	_now = now_ms
	_frame_n += 1
	if _hold:
		return
	_tok = minf(_cap, _tok + _rate * maxf(delta, 0.0))
	while not _spent.is_empty() and _now - int(_spent[0]) >= WINDOW_MS:
		_spent.pop_front()
	while not _counted_win.is_empty() and _now - int(_counted_win[0]) >= WINDOW_MS:
		_counted_win.pop_front()
	# E4a (2026-11-23), Vertrag E4 2 (6a): bezahltes AIM ohne gezählten FIRE_PRESS verfällt → Stempel zur AIM-Zeit nachtragen
	if _paid_open and _now - _paid_ms >= FIRE_SAME_MS:
		_paid_open = false
		_stamp(_paid_ms)
	_follow_view(delta)
	_check_trigger()
	if _now >= _next_poll:
		_next_poll = _now + REVEAL_POLL_MS
		_poll_reveals()
	_run_queue()
	var us := Time.get_ticks_usec() - t0
	_st["us_total"] = int(_st["us_total"]) + us
	_st["us_max"] = maxi(int(_st["us_max"]), us)
	_st["frames"] = int(_st["frames"]) + 1


## Zweite Schranke des Verzugs: now − since_ms ≥ delay_ms (Eintrag aus sense.foes_for)
func reacted(foe: Dictionary, now_ms: int) -> bool:
	if foe.is_empty():
		return false
	return now_ms - int(foe.get("since_ms", now_ms)) >= int(foe.get("delay_ms", 0))


func firing() -> bool:
	return _firing


func trigger_foe() -> int:
	return _trig_foe if _firing else 0


## Alle Abzüge lösen (Entschieden, Prüfstand, Abmelden): FIRE_RELEASE und die ganze Warteschlange weg (danach geht nichts
## Wartendes mehr hinaus); die Wache des Schnappschusses bleibt (sie löscht nur verborgene Ziele)
func release_all() -> void:
	_release_now(false)
	_queue.clear()
	_aim_foe = 0


func view_center() -> Vector3:
	if _view.is_finite():
		return _view
	return _own_center()


## Prüfstand: nichts geht hinaus (an: Abzug lösen, Warteschlange leeren)
func hold(on: bool) -> void:
	if on and not _hold:
		release_all()
		_queue.clear()
		if _snap_foe != 0 and _aim != null:
			_aim_lib.at_point(_aim, _group_of({}), view_center(), _snap_last)
			_send_aim("AIM", "lost")
	_hold = on


func stats() -> Dictionary:
	var el := maxf(float(_now - _t_base) / 1000.0, 1.0)
	var out := _st.duplicate()
	out["by_verb"] = _by_verb.duplicate()
	out["rejects"] = _rejects.duplicate()
	out["us_exec_max"] = _us_max.duplicate()
	out["us_exec_total"] = _us_total.duplicate()
	out["react"] = _react.duplicate()
	out["points"] = _points.duplicate(true)
	out["apm_mean"] = float(_counted_n) / el
	out["apm_peak2"] = _peak_meas
	out["counted"] = _counted_n
	out["budget_s"] = _s
	out["tokens"] = _tok
	out["queue"] = _queue.size()
	out["firing"] = _firing
	# E4a (2026-11-23), Vertrag E4 2 (1)/(6)/7.6: erlaubte Spitze, Ursachen der rate_debt-Fälle, Kontaktproben (Kopien)
	out["apm_peak_allowed"] = _peak
	out["debt_why"] = _debt_why.duplicate()
	out["first_seen_ms"] = _first_seen.duplicate()
	out["first_team_ms"] = _first_team.duplicate()
	out["first_line_ms"] = _first_line.duplicate()
	out["first_hit_ms"] = _first_hit.duplicate()
	out["first_public"] = _first_pub.duplicate()
	return out


# ==============================================================================
#  WARTESCHLANGE
# ==============================================================================

func _run_queue() -> void:
	if _queue.is_empty():
		return
	_queue.sort_custom(_queue_before)
	var i := 0
	while i < _queue.size():
		var a: Dictionary = _queue[i]
		var res := _try(a)
		if res == 1:
			var limit := int(a["t0"]) + int(WAIT_MS[int(a["prio"])]) + int(a["extra_ms"])
			if _now > limit:
				_queue.remove_at(i)
				_st["dropped"] = int(_st["dropped"]) + 1
				_reject("timeout " + str(a.get("wait_why", "")))
				continue
			i += 1
		else:
			_queue.remove_at(i)


## Reihenfolge der Warteschlange: Vorrang, dann Eingang
func _queue_before(x: Dictionary, y: Dictionary) -> bool:
	if int(x["prio"]) != int(y["prio"]):
		return int(x["prio"]) < int(y["prio"])
	return int(x["t0"]) < int(y["t0"])


## 0 = ausgeführt, 1 = warten, 2 = verworfen, 3 = erledigt ohne Befehl
func _try(a: Dictionary) -> int:
	var kind := str(a["kind"])
	var foe := int(a.get("foe", 0))
	_cur_prio = int(a.get("prio", 3))   # E4a (2026-11-23), Vertrag E4 2 (1d): Token-Reserve nach Vorrang
	var entry := {}
	if foe != 0:
		entry = _entry_of(foe)
		if entry.is_empty() or not reacted(entry, _now):
			a["wait_why"] = "react"
			return 1
	if _now < _view_block_until:
		a["wait_why"] = "view"
		return 1
	var at := _at_of(a, entry)
	if at.is_finite() and _view.is_finite() and _flat(at, _view) > _row_f("view_m", 45.0):
		var sw := int(_row_f("view_switch_s", 0.8) * 1000.0)
		_view = at
		_view_away_until = _now + sw + VIEW_AWAY_MS
		_view_block_until = _now + sw
		a["extra_ms"] = int(a["extra_ms"]) + sw
		_st["view_switches"] = int(_st["view_switches"]) + 1
		a["wait_why"] = "view"
		return 1
	var res := 2
	match kind:
		"move", "stop":
			res = _try_move(a)
		"fire":
			res = _try_fire(a, entry, foe)
		"aim":
			res = _try_aim(a, entry, foe)
		"stance":
			res = _try_stance(a)
		"draw", "holster":
			res = _try_draw(a, kind == "draw")
		"medikit":
			res = _try_simple(a, Command.MEDIKIT)
		"lift":
			res = _try_lift(a)
		"entrance":
			res = _try_simple(a, Command.ENTRANCE)
		"weapon":
			res = _try_simple(a, Command.QUICK_WEAPON)
		"pickup":
			res = _try_simple(a, Command.PICKUP)
	if res == 0:
		_note_act(kind, at, a)
		if foe != 0 and not entry.is_empty() and _now - int(entry.get("since_ms", 0)) < int(entry.get("delay_ms", 0)):
			_st["react_violations"] = int(_st["react_violations"]) + 1
	return res


func _try_move(a: Dictionary) -> int:
	var kind := str(a["kind"])
	if _moved_frame == _frame_n or _now - _last_move_ms < int(_fixed_f("move_gap_s", 0.5) * 1000.0):
		a["wait_why"] = "rhythm"
		return 1
	var agents := _group_of(a)
	if agents.is_empty():
		_reject("no agents")
		return 2
	var pt := Vector3.INF
	if kind == "stop":
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K4: Stopp nur für die Laufenden. Genau ein Läufer: Ziel = seine eigene Lage (ein MOVE
		# mit einem Agenten hat in squad.gd keinen Rasterversatz → sofortiger Halt). Mehrere: ein Stopp wie der Menschenklick (Raster
		# um den Agenten nahe ihrer Mitte), nur die Laufenden.
		agents = _moving_agents(agents)
		if agents.is_empty():
			_reject("not moving")
			return 2
		if agents.size() == 1:
			pt = (agents[0] as Node3D).global_position
		else:
			pt = _nearest_to_center(agents)
	else:
		pt = _vec(a, "point")
	if not pt.is_finite():
		_reject("no point")
		return 2
	if not _has_tokens(1):
		_starve(a)
		return 1
	if not _claim_move(int(a.get("prio", 3))):
		a["wait_why"] = "claim"
		return 1
	var cmd = Command.make(_player, Command.MOVE, agents)
	cmd.point = pt
	if kind == "move" and bool(a.get("run", false)):
		cmd.flags |= Command.F_RUN
	var hit := _hit_for(pt, int(a.get("node", -1)))
	if hit.is_finite():
		cmd.hit = hit
	_pay(1)
	_exec(cmd, "MOVE", kind, true)
	_count(1)
	_moved_frame = _frame_n
	_last_move_ms = _now
	_last_move_pt = pt
	_last_move_ids = _ids(agents)
	return 0


## FEUER: Ziel frisch holen, Eigenbeschuss prüfen, AIM + FIRE_PRESS, Salve halten (value s, sonst burst_s)
func _try_fire(a: Dictionary, entry: Dictionary, foe: int) -> int:
	var group := _group_of(a)
	if group.is_empty():
		_reject("no agents")
		return 2
	# VS PC 1.0 (E3) (2026-11-23), Integration: Knoten nur, wenn DIESER Platz den laufenden Sichtabschnitt registriert hat
	# (foes_for visible) – sonst Punktschuss auf last_pos wie beim Menschen (Reaktionsverzug auch beim Wiederauftauchen, 1.12)
	var node: Variant = _sense.foe_node(foe) if foe != 0 and bool(entry.get("visible", false)) else null
	if node != null and bool((node as Object).get("is_dead")):
		_reject("target down")
		return 2
	var lp := _vec(a, "last_pos")
	if not lp.is_finite():
		lp = _vec(entry, "pos")
	if not lp.is_finite():
		lp = _vec(a, "point")
	var tp := lp
	if node != null:
		tp = (node as Node3D).global_position
	elif not lp.is_finite():
		_reject("no point")
		return 2
	elif foe != 0 and _flat(lp, _center(group)) > FOG_DROP_M:
		_st["fog_drop"] = int(_st["fog_drop"]) + 1   # Feind verborgen, letzte Lage zu weit: verworfen
		return 2
	# Läuft schon die Salve auf genau dieses sichtbare Ziel: nur länger halten (wie die Maustaste länger drücken), kein Befehl
	var hold_s := float(a.get("value", 0.0))
	if hold_s <= 0.0:
		hold_s = _fixed_f("burst_s", 1.0)
	if _firing and node != null and _trig_foe == foe and not _trig_lost:
		_trig_until = maxi(_trig_until, _now + int(hold_s * 1000.0))
		return 3   # erledigt ohne neuen Befehl (keine Aktion für Probe und Punkte)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K3: Eigenbeschuss je Agent statt Veto für die ganze Salve – nur wer einen Teamagenten
	# in SEINER Linie hat, feuert nicht mit; die übrigen gehen als Gruppe an Zielen, Abzug und Ziehen
	var clear := _clear_of_friends(group, tp)
	if clear.is_empty():
		_reject("friendly in line")
		return 2
	if clear.size() < group.size():
		_st["friendly_cut"] = int(_st["friendly_cut"]) + group.size() - clear.size()
		group = clear
	var tid := foe if node != null else 0
	var counted := not (tid == _press_id and _now - _press_ms < FIRE_SAME_MS)
	var cost := 0
	# E4a (2026-11-23), Vertrag E4 2 (6a): ein gezählter FIRE_PRESS nach einem bezahlten AIM auf dasselbe Ziel kostet keinen Token
	# (keine Doppelkosten) und belegt keinen neuen Fensterplatz – er VERSCHIEBT den Platz des AIM auf jetzt (der Zähler zählt erst ihn)
	var converts := counted and _paid_open and _paid_foe == foe and _now - _paid_ms < FIRE_SAME_MS
	var stamps := 1 if counted and not converts else 0
	if counted:
		cost = 0 if converts else 1
	if (cost > 0 or stamps > 0) and not _has_tokens(cost, stamps):
		_starve(a)
		return 1
	if _firing:
		_release_now(false)   # neues Ziel: erst loslassen (eine Maus)
	var head := float(a.get("head", -1.0))
	if head <= 0.0:
		head = _head_for(group)
	var drawn_any := _any_drawn(group)
	if node != null:
		_aim_lib.at_walker(_aim, group, view_center(), node, head)
	else:
		_aim_lib.at_point(_aim, group, view_center(), lp)
	_send_aim("AIM", "fire")
	var had := _aim.walker != null
	var cmd = Command.make(_player, Command.FIRE_PRESS)
	cmd.aim = _aim
	_exec(cmd, "FIRE_PRESS", "fire" if drawn_any else "draw", counted)
	if had and _aim.walker == null:
		_st["fog_rej"] = int(_st["fog_rej"]) + 1
	_watch_snap()
	_press_id = tid
	_press_ms = _now
	if cost > 0:
		_pay(cost)
	# E4a (2026-11-23), Vertrag E4 2 (6a): offenes AIM, das NICHT in diesen FIRE übergeht → Stempel zur AIM-Zeit nachtragen
	if _paid_open and not converts:
		_stamp(_paid_ms)
	if counted:
		_count(1)
	_paid_open = false
	_paid_foe = foe if node != null else 0   # aim auf dasselbe Ziel ist danach frei
	_paid_ms = _now
	_firing = true
	_trig_foe = foe
	_trig_last = tp
	_trig_group = group
	_trig_head = head
	_trig_until = _now + int(hold_s * 1000.0)
	_trig_lost = node == null
	_next_track = _now + _track_ms()
	_aim_foe = 0
	return 0


## ZIELEN ohne Abzug (Agenten drehen sich mit gezogener Waffe hin): neues Ziel 1 Token, dasselbe frei
func _try_aim(a: Dictionary, entry: Dictionary, foe: int) -> int:
	var group := _group_of(a)
	if group.is_empty():
		_reject("no agents")
		return 2
	# VS PC 1.0 (E3) (2026-11-23), Integration: Knoten nur mit registriertem Sichtabschnitt dieses Platzes (wie _try_fire)
	var node: Variant = _sense.foe_node(foe) if foe != 0 and bool(entry.get("visible", false)) else null
	if node != null and bool((node as Object).get("is_dead")):
		node = null
	var lp := _vec(a, "last_pos")
	if not lp.is_finite():
		lp = _vec(a, "point")
	if not lp.is_finite():
		lp = _vec(entry, "pos")
	if node == null:
		if not lp.is_finite():
			_reject("no point")
			return 2
		if foe != 0 and _flat(lp, _center(group)) > FOG_DROP_M:
			_st["fog_drop"] = int(_st["fog_drop"]) + 1   # Feind verborgen, letzte Lage zu weit: verworfen
			return 2
	var key := foe if node != null else 0
	# dasselbe Ziel ist frei: es wird schon nachgeführt (Abzug oder Zielen) bzw. wurde eben bezahlt
	var same := key != 0 and (_aim_foe == key or (_firing and _trig_foe == key))
	var cost := 0 if (same or (key == _paid_foe and _now - _paid_ms < FIRE_SAME_MS)) else 1
	if cost > 0 and not _has_tokens(cost):
		_starve(a)
		return 1
	if _firing and _trig_foe != key:
		_release_now(false)   # eine Maus: wer woanders hinzielt, lässt den Abzug los
	var head := float(a.get("head", -1.0))
	if head <= 0.0:
		head = _head_for(group)
	if node != null:
		_aim_lib.at_walker(_aim, group, view_center(), node, head)
	else:
		_aim_lib.at_point(_aim, group, view_center(), lp)
	_send_aim("AIM", "aim")
	if cost > 0:
		# E4a (2026-11-23), Vertrag E4 2 (6a): AIM bezahlt den Token und hält einen Fensterplatz offen (_window_n); den Stempel setzt erst
		# der gezählte FIRE_PRESS. Ein älteres offenes AIM ohne FIRE bekommt seinen Stempel zur AIM-Zeit.
		if _paid_open:
			_stamp(_paid_ms)
		_pay(cost)
		_paid_foe = key
		_paid_ms = _now
		_paid_open = true
	if not _firing:
		_aim_foe = foe if node != null else 0
		_aim_last = (node as Node3D).global_position if node != null else lp
		_aim_group = group
		_aim_head = head
		_next_track = _now + _track_ms()
	return 0


func _try_stance(a: Dictionary) -> int:
	var agents := _group_of(a)
	if agents.is_empty():
		_reject("no agents")
		return 2
	var st_counted := _now - _stance_ms >= STANCE_SAME_MS   # E4a (2026-11-23), 2 (6): wie der Zähler (einmal je 0,5 s)
	if not _has_tokens(1, 1 if st_counted else 0):
		_starve(a)
		return 1
	var cmd = Command.make(_player, Command.STANCE, agents)
	cmd.arg = clampf(float(a.get("value", 0.0)), -1.0, STANCE_MAX)
	cmd.flags |= Command.F_ALL
	_pay(1)
	_exec(cmd, "STANCE", "stance", st_counted)
	if st_counted:
		_stance_ms = _now
		_count(1)
	return 0


## Waffe ziehen/wegstecken: TOGGLE_DRAW nur, wenn ALLE Bewaffneten im selben Zustand sind (es kippt sonst alle,
## verbs_world._on_toggle_draw), sonst AGENT_DRAW je Agent. Kosten = Zahl der Befehle.
func _try_draw(a: Dictionary, want: bool) -> int:
	var group := _group_of(a)
	var rows := _rows_of(group)
	var armed: Array = []
	var flip: Array = []
	for r in rows:
		if str(r.get("weapon", "")) == "":
			continue
		armed.append(r["node"])
		if bool(r.get("drawn", false)) != want:
			flip.append(r["node"])
	if armed.is_empty():
		_reject("unarmed")
		return 2
	if flip.is_empty():
		return 2   # schon so – nichts zu tun, kein Token, keine Aktion
	var toggle := flip.size() == armed.size()
	# VS PC 1.0 (E3) (2026-11-23), Integration: nie mehr Einzelbefehle als die Spitze erlaubt (sonst wartet die Aktion ewig) –
	# die übrigen Agenten folgen mit der nächsten Anfrage
	if not toggle and flip.size() > _peak:
		flip = flip.slice(0, _peak)
	var cost := 1 if toggle else flip.size()
	if not _has_tokens(cost):
		_starve(a)
		return 1
	_pay(cost)
	if toggle:
		var cmd = Command.make(_player, Command.TOGGLE_DRAW, armed)
		_exec(cmd, "TOGGLE_DRAW", "draw" if want else "holster", true)
		_count(1)
	else:
		for ag in flip:
			var cmd = Command.make(_player, Command.AGENT_DRAW, [ag])
			cmd.arg = want
			_exec(cmd, "AGENT_DRAW", "draw" if want else "holster", true)
			_count(1)
	return 0


## MEDIKIT (arg item), ENTRANCE (point), QUICK_WEAPON (arg Index bzw. item → Index), PICKUP (arg = Fundstück): je 1 Token
func _try_simple(a: Dictionary, verb: int) -> int:
	var agents := _group_of(a)
	if agents.is_empty():
		_reject("no agents")
		return 2
	if not _has_tokens(1):
		_starve(a)
		return 1
	var cmd = null
	var verb_name := ""
	if verb == Command.MEDIKIT:
		cmd = Command.make(_player, verb, [agents[0]])
		cmd.arg = str(a.get("item", "medikit")) if str(a.get("item", "")) != "" else "medikit"
		verb_name = "MEDIKIT"
	elif verb == Command.ENTRANCE:
		var pt := _vec(a, "point")
		if not pt.is_finite():
			_reject("no point")
			return 2
		cmd = Command.make(_player, verb, agents)
		cmd.point = pt
		verb_name = "ENTRANCE"
	elif verb == Command.QUICK_WEAPON:
		var idx := _slot_index(agents, a)
		if idx < 0:
			_reject("no slot")
			return 2
		cmd = Command.make(_player, verb, agents)
		cmd.arg = idx
		verb_name = "QUICK_WEAPON"
	elif verb == Command.PICKUP:
		var drop: Variant = a.get("arg")
		if drop == null or not (drop is Object) or not is_instance_valid(drop):
			_reject("no drop")
			return 2
		cmd = Command.make(_player, verb, agents, drop)
		var pt2 := _vec(a, "point")
		if pt2.is_finite():
			cmd.point = pt2
		verb_name = "PICKUP"
	if cmd == null:
		return 2
	_pay(1)
	_exec(cmd, verb_name, str(a["kind"]), true)
	_count(1)
	return 0


## AUFZUG: dieselbe Abfrage wie beim Klick des Menschen (elevator_control.lift_click), Etage aus tac_graph.level_floor
func _try_lift(a: Dictionary) -> int:
	var agents := _group_of(a)
	var pt: Variant = a.get("point")
	if agents.is_empty() or not (pt is Vector3) or not (pt as Vector3).is_finite():
		_reject("no lift")
		return 2
	var ec: Variant = _main.get("elevator_control") if _main != null and is_instance_valid(_main) else null
	if ec == null or not is_instance_valid(ec) or not (ec as Object).has_method("lift_click"):
		_reject("no lift")
		return 2
	var hit: Variant = ec.call("lift_click", null, pt, agents)
	if not (hit is Dictionary) or (hit as Dictionary).is_empty():
		_reject("no lift")
		return 2
	var floor_n := _lift_floor(a)
	if floor_n < 0:
		_reject("no floor")
		return 2
	if not _has_tokens(1):
		_starve(a)
		return 1
	var lead: Variant = (hit as Dictionary).get("lead")
	var ordered: Array = [lead]
	for ag in agents:
		if ag != lead:
			ordered.append(ag)
	var cmd = Command.make(_player, Command.RIDE_LIFT, ordered)
	cmd.arg = {"entry": (hit as Dictionary).get("entry"), "floor": floor_n, "lead": lead}
	_pay(1)
	_exec(cmd, "RIDE_LIFT", "lift", true)
	_count(1)
	return 0


# ==============================================================================
#  ABZUG, ZIELNACHFÜHREN, BLICK, PROBEN
# ==============================================================================

## Jedes Bild: Abzugsziel live prüfen (foe_node). Im Nebel → sofort AIM auf die letzte Lage (walker null, kostenlos), die Salve
## läuft aus; liegt es → loslassen. Sichtbar → mit aim_hz nachführen (frischer Knoten). Gleiches für ein Ziel ohne Abzug. Davor die
## Wache: steht im Schnappschuss (und damit in squad.aim) ein Feind, der jetzt im Nebel ist, wird er sofort gelöscht – auch nach
## dem Loslassen (gezogene Waffen drehen die Agenten sonst weiter zu ihm hin).
func _check_trigger() -> void:
	if _snap_foe != 0:
		var n0: Variant = _sense.foe_node(_snap_foe)
		if n0 == null:
			_snap_foe = 0
			if _firing and _trig_foe != 0:
				_trig_lost = true
			_aim_foe = 0
			var grp := _trig_group if _firing else _aim_group
			if grp.is_empty():
				grp = _group_of({})
			_aim_lib.at_point(_aim, grp, view_center(), _snap_last)
			_send_aim("AIM", "lost")
		else:
			_snap_last = (n0 as Node3D).global_position
	if _firing:
		if _trig_foe != 0 and not _trig_lost:
			var node: Variant = _sense.foe_node(_trig_foe)
			if node == null:
				_trig_lost = true
				_aim_lib.at_point(_aim, _trig_group, view_center(), _trig_last)
				_send_aim("AIM", "lost")
			elif bool((node as Object).get("is_dead")):
				_release_now(false)
				return
			else:
				_trig_last = (node as Node3D).global_position
				if _now >= _next_track:
					_next_track = _now + _track_ms()
					_aim_lib.at_walker(_aim, _trig_group, view_center(), node, _trig_head)
					_send_aim("AIM", "track")
		if _now >= _trig_until:
			_release_now(false)
		return
	if _aim_foe != 0:
		var node2: Variant = _sense.foe_node(_aim_foe)
		if node2 == null or bool((node2 as Object).get("is_dead")):
			_aim_foe = 0
			_aim_lib.at_point(_aim, _aim_group, view_center(), _aim_last)
			_send_aim("AIM", "lost")
		elif _now >= _next_track:
			_next_track = _now + _track_ms()
			_aim_last = (node2 as Node3D).global_position
			_aim_lib.at_walker(_aim, _aim_group, view_center(), node2, _aim_head)
			_send_aim("AIM", "track")


## FIRE_RELEASE (kostenlos). by_request: vom Truppführer verlangt (zählt als Aktion für die Probe)
func _release_now(by_request: bool) -> void:
	if not _firing:
		return
	var cmd = Command.make(_player, Command.FIRE_RELEASE)
	_exec(cmd, "FIRE_RELEASE", "release")
	_firing = false
	_trig_foe = 0
	_trig_lost = false
	if by_request:
		_note_act("release", Vector3.INF, {})


## Kostenloses AIM mit dem Schnappschuss; Nebelprobe: war walker gesetzt und ist danach null → fog_rej
func _send_aim(verb_name: String, kind: String) -> void:
	var had := _aim.walker != null
	var cmd = Command.make(_player, Command.AIM)
	cmd.aim = _aim
	_exec(cmd, verb_name, kind)
	if had and _aim.walker == null:
		_st["fog_rej"] = int(_st["fog_rej"]) + 1
	_watch_snap()


## Wache nachführen: welcher Feindknoten steht jetzt im Schnappschuss (und damit in squad.aim)?
func _watch_snap() -> void:
	var w: Variant = _aim.walker
	if w != null and is_instance_valid(w):
		_snap_foe = NetIds.of(w)
		_snap_last = (w as Node3D).global_position
	else:
		_snap_foe = 0


## Blickpunkt: folgt geglättet der Mitte der eigenen Agenten, außer kurz nach einem Blickwechsel
func _follow_view(delta: float) -> void:
	var c := _own_center()
	if not c.is_finite():
		return
	if not _view.is_finite():
		_view = c
		return
	if _now < _view_away_until:
		return
	_view = _view.lerp(c, clampf(VIEW_SMOOTH * maxf(delta, 0.0), 0.0, 1.0))


## Reaktionsprobe: neue sichtbare Abschnitte (since_ms) aus foes_for; die erste ausgeführte Aktion danach misst die Reaktion
func _poll_reveals() -> void:
	if _sense == null:
		return
	var list: Variant = _sense.foes_for(_player, _now)
	if not (list is Array):
		return
	var seen_at := -1   # E4a (2026-11-23), Kontaktprobe: frühester sichtbarer Feind (since + delay) bzw. Teamsicht (since)
	var team_at := -1
	for e in list:
		if not bool(e.get("visible", false)) or bool(e.get("dead", false)):
			continue
		var id := int(e.get("id", 0))
		var since := int(e.get("since_ms", 0))
		var at := since + int(e.get("delay_ms", 0))
		if seen_at < 0 or at < seen_at:
			seen_at = at
		if team_at < 0 or since < team_at:
			team_at = since
		if int(_reveal_seen.get(id, -1)) == since:
			continue
		_reveal_seen[id] = since
		_new_reveal(since, int(e.get("delay_ms", 0)))
	_note_contact(seen_at, team_at)


## E4a (2026-11-23), Vertrag E4 2 (1) Hauptwert Z2: je Kontakt (sichtbarer Feind nach CONTACT_GAP_MS ohne) die Bot-Uhr „sichtbar nach
## dem Reaktionsverzug“ (first_seen_ms), Teamsicht (first_team_ms), erste Feuergruppe mit Linie (first_line_ms, note_line) und erster
## eigener Treffer (first_hit_ms, sense.last_hit_by – Trefferbestätigung wie beim Menschen); beidseitige Sicht wertet der Treiber.
func _note_contact(seen_at: int, team_at: int) -> void:
	if seen_at >= 0:
		if _now - _c_last_ms >= CONTACT_GAP_MS:
			_first_seen.append(seen_at)
			_first_team.append(team_at)
			_first_line.append(-1)
			_first_hit.append(-1)
			var pub := 0.0
			if _sense.has_method("city"):
				var c: Variant = _sense.call("city", _player)
				pub = float((c as Dictionary).get("public", 0.0)) if c is Dictionary else 0.0
			_first_pub.append(pub)
			if _first_seen.size() > PROBE_MAX:
				for arr in [_first_seen, _first_team, _first_line, _first_hit, _first_pub]:
					(arr as Array).pop_front()
		_c_last_ms = _now
	if _has_hit_by and not _first_hit.is_empty() and int(_first_hit[-1]) < 0:
		var t := int(_sense.call("last_hit_by", _player))
		if t >= int(_first_team[-1]):
			_first_hit[-1] = t


## E4a (2026-11-23), Vertrag E4 2 (1): die Drills melden die erste Feuergruppe mit Linie in Reichweite des laufenden Kontakts
func note_line() -> void:
	if not _first_line.is_empty() and int(_first_line[-1]) < 0 and _now - _c_last_ms < CONTACT_GAP_MS:
		_first_line[-1] = _now


func _new_reveal(since: int, delay: int) -> void:
	for p in _open:
		if absi(int(p["since"]) - since) < MERGE_MS:
			return
	for t in _acts:
		var at := int(t)
		if at >= since - BUSY_MS and at < since:
			_st["react_busy"] = int(_st["react_busy"]) + 1
			return
	var first := -1
	for t in _acts:
		var at2 := int(t)
		if at2 >= since and (first < 0 or at2 < first):
			first = at2
	if first >= 0:
		if first < since + delay:
			_st["react_busy"] = int(_st["react_busy"]) + 1   # vor dem Registrieren: keine Reaktion darauf
		else:
			_react.append(float(first - since) / 1000.0)
		return
	_open.append({"since": since, "delay": delay})


## Ausgeführte Aktion merken (Probe, Punkte-Ringpuffer); offene Proben schließen
func _note_act(kind: String, at: Vector3, a: Dictionary) -> void:
	_acts.append(_now)
	while _acts.size() > ACTS_MAX:
		_acts.pop_front()
	for p in _open:
		if _now >= int(p["since"]) + int(p["delay"]):
			_react.append(float(_now - int(p["since"])) / 1000.0)
		else:
			_st["react_busy"] = int(_st["react_busy"]) + 1
	_open.clear()
	var pt := at
	if not pt.is_finite():
		var v: Variant = a.get("point")
		if v is Vector3:
			pt = v
	# E4a (2026-11-23), Vertrag E4 2 (12): Punkte tragen Grund und Feind-Id (Blindtest: Stellungszüge mit why berichten)
	_points.append({"verb": kind, "p": pt, "t": _now, "why": str(a.get("why", "")), "foe": int(a.get("foe", 0))})
	while _points.size() > POINTS_MAX:
		_points.pop_front()


# ==============================================================================
#  HILFEN
# ==============================================================================

func _exec(cmd, verb_name: String, kind: String, hand_counts := false) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var res: Dictionary = Commands.execute(cmd)
	var us := Time.get_ticks_usec() - t0
	_us_max[verb_name] = maxi(int(_us_max.get(verb_name, 0)), us)
	_us_total[verb_name] = int(_us_total.get(verb_name, 0)) + us
	_by_verb[kind] = int(_by_verb.get(kind, 0)) + 1
	_st["cmds"] = int(_st["cmds"]) + 1
	if not bool(res.get("ok", false)):
		_reject(str(res.get("why", "rejected")))
	else:
		# E4a (2026-11-23), Vertrag E4 2 (6b): Spiegel des Ratenzählers – zählte Commands den Befehl, die Hand aber nicht, wird Stempel und
		# Zählung nachgetragen (rate_debt, Ursache je Verb); Token bleiben (keine Schuld). Nur bei ok (ein abgelehnter Befehl zählt nie).
		var lc := Commands.last_counted()
		if lc and not hand_counts:
			_count(1)
			_st["rate_debt"] = int(_st["rate_debt"]) + 1
			_debt_why[verb_name] = int(_debt_why.get(verb_name, 0)) + 1
		elif hand_counts and not lc:
			_st["rate_over"] = int(_st["rate_over"]) + 1
	return res


func _reject(why: String) -> void:
	_rejects[why] = int(_rejects.get(why, 0)) + 1


func _starve(a: Dictionary) -> void:
	a["wait_why"] = "tokens"
	if not bool(a.get("waited", false)):
		a["waited"] = true
		_st["starved"] = int(_st["starved"]) + 1


## Token und Fensterplätze: cost Token (Vorrang 3 nur mit Reserve RESERVE_TOK danach, 2 (1d)), stamps gezählte Befehle im 2-s-Fenster
## (Spiegel des Zählers, 2 (6); −1 = wie cost) und dasselbe im Seiteneimer des Teams (2 (1e))
func _has_tokens(cost: int, stamps := -1) -> bool:
	if stamps < 0:
		stamps = cost
	var need := float(cost) + (RESERVE_TOK if _cur_prio >= 3 and cost > 0 else 0.0)
	if _tok + 0.0001 < need or _window_n() + stamps > _peak:
		return false
	if not _side_ok(cost, stamps):
		_st["side_starved"] = int(_st["side_starved"]) + 1
		return false
	return true


## E4a (2026-11-23), Vertrag E4 2 (6a): belegte Plätze im 2-s-Fenster = Stempel gezählter Befehle + ein offenes bezahltes AIM
func _window_n() -> int:
	return _spent.size() + (1 if _paid_open and _now - _paid_ms < WINDOW_MS else 0)


func _pay(cost: int) -> void:
	_tok = maxf(_tok - float(cost), 0.0)
	if cost > 0 and not _side.is_empty():   # E4a (2026-11-23), 2 (1e): auch den Seiteneimer
		_side_fill()
		_side["tok"] = maxf(float(_side.get("tok", 0.0)) - float(cost), 0.0)


## Spiegel des Zählers in Commands.rates() (gemessene apm_mean / apm_peak2 dieser Hand). E4a (2026-11-23), Vertrag E4 2 (6): den
## Fensterstempel setzt jetzt die ZÄHLUNG (nicht mehr die Zahlung) – _spent = gezählte Befehle wie im Zähler, auch im Seiteneimer.
func _count(n: int) -> void:
	for _i in n:
		_counted_n += 1
		_counted_win.append(_now)
		_stamp(_now)
		if not _side.is_empty():
			_side["counted"] = int(_side.get("counted", 0)) + 1
	_peak_meas = maxi(_peak_meas, _counted_win.size())
	if not _side.is_empty():
		_side["peak"] = maxi(int(_side.get("peak", 0)), (_side["spent"] as Array).size())


## E4a (2026-11-23), Vertrag E4 2 (6): Fensterstempel einsortieren (nachgetragene AIM-Stempel liegen in der Vergangenheit)
func _stamp(t: int) -> void:
	_spent.insert(_spent.bsearch(t, false), t)
	if not _side.is_empty():
		var sp: Array = _side["spent"]
		sp.insert(sp.bsearch(t, false), t)


## E4a (2026-11-23), Vertrag E4 2 (1e): Seiteneimer nachfüllen (rate je s bis cap) und alte Stempel räumen – alle Hände des Teams
## laufen auf derselben Bot-Uhr des Directors
func _side_fill() -> void:
	var t := int(_side.get("t_ms", _now))
	if _now > t:
		_side["tok"] = minf(float(_side.get("cap", 5.0)), float(_side.get("tok", 0.0)) + float(_side.get("rate", 2.5)) \
				* float(_now - t) / 1000.0)
		_side["t_ms"] = _now
	var sp: Array = _side["spent"]
	while not sp.is_empty() and _now - int(sp[0]) >= WINDOW_MS:
		sp.pop_front()


func _side_ok(cost: int, stamps: int) -> bool:
	if _side.is_empty():
		return true
	_side_fill()
	var open := 1 if _paid_open and _now - _paid_ms < WINDOW_MS else 0
	return float(_side.get("tok", 0.0)) + 0.0001 >= float(cost) \
			and (_side["spent"] as Array).size() + open + stamps <= int(_side.get("cap", 5.0))


## E4a (2026-11-23), Vertrag E4 2 (1c)/(3): Abfragen der Drills und des Truppführers (nur eigene Aufmerksamkeit, keine Feindinfo)
func tokens_left() -> float:
	return _tok


## Würde eine Aktion mit cost Token und Vorrang prio JETZT bezahlt (Token, Fenster, Seiteneimer)? Ändert nichts.
func can_pay(cost: int, prio: int) -> bool:
	var need := float(cost) + (RESERVE_TOK if prio >= 3 and cost > 0 else 0.0)
	return _tok + 0.0001 >= need and _window_n() + cost <= _peak and _side_ok(cost, cost)


## E4a (2026-11-23), Vertrag E4 2 (1b): Agenten der Gruppe, die ein Teamagent in IHRER Linie zum Ziel blockiert (wie _try_fire)
func friends_block(group: Array, target: Vector3) -> Array:
	var clear := _clear_of_friends(group, target)
	var out: Array = []
	for g in group:
		if not clear.has(g):
			out.append(g)
	return out


## VS PC 1.0 (E3) (2026-11-23), Integration: Vorrang der Aktion mitgeben (Director hält den MOVE-Platz für Vorrang 0 frei, 2.3)
func _claim_move(prio := 3) -> bool:
	if _director == null or not is_instance_valid(_director) or not _director.has_method("claim_move"):
		return true
	return bool(_director.call("claim_move", prio))


func _graph() -> Variant:
	if _main == null or not is_instance_valid(_main):
		return null
	return _main.get("tac_graph")


func _row_f(key: String, dflt: float) -> float:
	var v: Variant = _row.get(key)
	return float(v) if v != null else dflt


func _fixed_f(key: String, dflt: float) -> float:
	var v: Variant = _fixed.get(key)
	return float(v) if v != null else dflt


func _track_ms() -> int:
	return int(1000.0 / maxf(_row_f("aim_hz", 10.0), 1.0))


func _entry_of(foe: int) -> Dictionary:
	if _sense == null:
		return {}
	var list: Variant = _sense.foes_for(_player, _now)
	if list is Array:
		for e in list:
			if int(e.get("id", 0)) == foe:
				return e
	return {}


## Punkt, auf den die Aktion den Blick braucht: at, sonst point, sonst die Lage des Feindes (Waffen-/Haltungsknöpfe: keiner)
func _at_of(a: Dictionary, entry: Dictionary) -> Vector3:
	var kind := str(a["kind"])
	if kind == "stance" or kind == "draw" or kind == "holster" or kind == "medikit" or kind == "weapon" or kind == "stop":
		return Vector3.INF
	var v: Variant = a.get("at")
	if v is Vector3 and (v as Vector3).is_finite():
		return v
	v = a.get("point")
	if v is Vector3 and (v as Vector3).is_finite():
		return v
	v = a.get("last_pos")
	if v is Vector3 and (v as Vector3).is_finite():
		return v
	if not entry.is_empty():
		var p: Variant = entry.get("pos")
		if p is Vector3:
			return p
	return Vector3.INF


## Vector3 aus einem Dictionary (INF, wenn er fehlt oder kein Vector3 ist)
static func _vec(d: Dictionary, key: String) -> Vector3:
	var v: Variant = d.get(key)
	return v if v is Vector3 else Vector3.INF


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Gruppe der Aktion: angegebene eigene Agenten, sonst alle lebenden des Platzes
func _group_of(a: Dictionary) -> Array:
	var ag: Variant = a.get("agents")
	var out: Array = []
	if ag is Array:
		for x in ag:
			if x != null and is_instance_valid(x) and not bool(x.get("is_dead")):
				out.append(x)
	if out.is_empty() and _sense != null:
		var own: Variant = _sense.own_agents(_player)
		if own is Array:
			out = (own as Array).duplicate()
	return out


func _rows_of(group: Array) -> Array:
	var out: Array = []
	if _sense == null:
		return out
	var rows: Variant = _sense.own(_player)
	if not (rows is Array):
		return out
	for r in rows:
		if group.is_empty() or group.has(r.get("node")):
			out.append(r)
	return out


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K4: die laufenden Agenten (Tempo ≥ stop_speed) der Gruppe bzw. – leer – des Platzes;
## nur sie bekommen einen Stopp (ersetzt das Mitteltempo der Gruppe)
func _moving_agents(agents: Array) -> Array:
	var out: Array = []
	var stop_v := _fixed_f("stop_speed", 0.5)
	for r in _rows_of(_group_of({"agents": agents})):
		if float(r.get("speed", 0.0)) < stop_v:
			continue
		var n: Variant = r.get("node")
		if n != null and is_instance_valid(n):
			out.append(n)
	return out


func _any_drawn(group: Array) -> bool:
	for r in _rows_of(group):
		if bool(r.get("drawn", false)) and str(r.get("weapon", "")) != "":
			return true
	return false


## Kopfhöhe der Salve, falls der Truppführer keine mitgibt: Waffe des ersten Agenten (nur Präzisionswaffen über 1,2 m)
func _head_for(group: Array) -> float:
	var rows := _rows_of(group)
	var w := str((rows[0] as Dictionary).get("weapon", "")) if not rows.is_empty() else ""
	if _aim_lib == null:
		return HEAD_BODY
	return float(_aim_lib.head_height(_rng, _row, w))


func _center(group: Array) -> Vector3:
	if group.is_empty():
		return Vector3.INF
	var s := Vector3.ZERO
	for a in group:
		s += (a as Node3D).global_position
	return s / float(group.size())


func _own_center() -> Vector3:
	if _sense == null:
		return Vector3.INF
	var own: Variant = _sense.own_agents(_player)
	if own is Array:
		return _center(own)
	return Vector3.INF


func _nearest_to_center(group: Array) -> Vector3:
	var c := _center(group)
	var best := Vector3.INF
	var bd := INF
	for a in group:
		var p: Vector3 = (a as Node3D).global_position
		var d := p.distance_squared_to(c)
		if d < bd:
			bd = d
			best = p
	return best


func _ids(group: Array) -> Array:
	var out: Array = []
	for a in group:
		out.append(NetIds.of(a))
	return out


func _overlap(a_list: Variant, ids: Array) -> bool:
	if ids.is_empty():
		return true
	var list: Array = a_list if a_list is Array else []
	if list.is_empty():
		return true
	for a in list:
		if is_instance_valid(a) and ids.has(NetIds.of(a)):
			return true
	return false


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K3: Eigenbeschuss JE AGENT (ersetzt _friendly_in_line mit der Linie ab Gruppenmitte).
## Agent g ist blockiert, wenn ein Teamagent (Mensch oder CPU, aus sense.team_all, nicht aus der Gruppe) mit 0,05 < t < 1,0 höchstens
## civil_line_m neben der Linie g → Ziel steht. Gruppenmitglieder blockieren einander nicht – das Spiel lässt jeden Agenten selbst
## zur Seite treten (combat._has_clear_line, für Mensch und CPU gleich). Rückgabe: die freien Agenten (Reihenfolge wie group).
## Kosten: höchstens Gruppe × Team Abstandsrechnungen, kein Strahl.
func _clear_of_friends(group: Array, target: Vector3) -> Array:
	if _sense == null or not target.is_finite():
		return group.duplicate()
	var mates: Variant = _sense.team_all()
	var others: Array = []
	if mates is Array:
		for m in mates:
			if not group.has(m):
				others.append((m as Node3D).global_position)
	if others.is_empty():
		return group.duplicate()
	var w := _fixed_f("civil_line_m", 1.2)
	var out: Array = []
	for g in group:
		var c: Vector3 = (g as Node3D).global_position
		var ab := Vector2(target.x - c.x, target.z - c.z)
		var len2 := ab.length_squared()
		var blocked := false
		if len2 >= 0.01:
			for o in others:
				var p: Vector3 = o
				var ap := Vector2(p.x - c.x, p.z - c.z)
				var t := ap.dot(ab) / len2
				if t <= 0.05 or t >= 1.0:
					continue
				if (ap - ab * t).length() <= w:
					blocked = true
					break
		if not blocked:
			out.append(g)
	return out


## cmd.hit wie der Bodentreffer des Menschenklicks: Ziel auf einer Etage/einem Deck oder > 1 m über/unter dem Boden
func _hit_for(pt: Vector3, node: int) -> Vector3:
	var ground := Terrain.ground_at(pt.x, pt.z)
	var flat := Vector3(pt.x, ground, pt.z)
	var g: Variant = _graph()
	if g != null and node >= 0:
		var nk: Variant = (g as Object).get("node_kind")
		if nk is PackedByteArray and node < (nk as PackedByteArray).size():
			var k := int((nk as PackedByteArray)[node])
			if k == _n_deck:
				return flat
			if k == _n_level and _level_word(g, node) != "GF":
				return flat
	if absf(pt.y - ground) > UPSTAIRS_M:
		return flat
	return Vector3.INF


## Ebene (GF/UP/ROOF/B1/B2) eines Haus-Knotens aus tac_graph.houses[h]["nodes"]
func _level_word(g: Variant, node: int) -> String:
	var nh: Variant = (g as Object).get("node_house")
	var hs: Variant = (g as Object).get("houses")
	if not (nh is PackedInt32Array) or not (hs is Array) or node >= (nh as PackedInt32Array).size():
		return ""
	var h := int((nh as PackedInt32Array)[node])
	if h < 0 or h >= (hs as Array).size():
		return ""
	var nodes: Variant = ((hs as Array)[h] as Dictionary).get("nodes")
	if nodes is Dictionary:
		for word in (nodes as Dictionary).keys():
			if int((nodes as Dictionary)[word]) == node:
				return str(word)
	return ""


## Zieletage einer Aufzugsfahrt: arg.floor, sonst arg {house, word} bzw. node über tac_graph.level_floor
func _lift_floor(a: Dictionary) -> int:
	var arg: Variant = a.get("arg")
	if arg is Dictionary and (arg as Dictionary).has("floor"):
		return int((arg as Dictionary)["floor"])
	var g: Variant = _graph()
	if g == null or not (g as Object).has_method("level_floor"):
		return -1
	if arg is Dictionary and (arg as Dictionary).has("house") and (arg as Dictionary).has("word"):
		return int((g as Object).call("level_floor", int(arg["house"]), str(arg["word"])))
	if arg is int and int(arg) >= 0 and str(a.get("item", "")) != "":
		return int((g as Object).call("level_floor", int(arg), str(a.get("item", ""))))   # Truppführer: arg Haus, item Ebene
	var node := int(a.get("node", -1))
	if node < 0:
		return -1
	var nh: Variant = (g as Object).get("node_house")
	if not (nh is PackedInt32Array) or node >= (nh as PackedInt32Array).size():
		return -1
	var word := _level_word(g, node)
	if word == "":
		return -1
	return int((g as Object).call("level_floor", int((nh as PackedInt32Array)[node]), word))


## QUICK_WEAPON-Index: arg (int) oder item (Waffen-Id) in den Waffenplätzen des ersten Agenten
func _slot_index(agents: Array, a: Dictionary) -> int:
	var arg: Variant = a.get("arg")
	if arg is int:
		return int(arg)
	var item := str(a.get("item", ""))
	if item == "":
		return -1
	for r in _rows_of([agents[0]]):
		var slots: Variant = r.get("slots")
		if slots is Array:
			return (slots as Array).find(item)
	return -1
