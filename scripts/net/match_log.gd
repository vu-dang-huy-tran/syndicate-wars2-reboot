extends Node
## match_log.gd – PARTIEPROTOKOLL (Versus 0.9 (E1) (2026-11-22); VERTRAG e1 9.1, DESIGN 15.1). Knoten „MatchLog“ unter main,
## NUR beim Host und NUR im Versus: main legt ihn bei GO in _net_make_match_nodes als letzten Partie-Knoten über _net_make_node an
## (A1: nach VersusCombat, MatchVersus, VersusMarks; load, nie preload – A22: ohne Versus wird diese Datei nie geladen) und ruft
## setup(main, net). Außerhalb des Versus bleibt main.match_log null.
## DATEI: Profiles.root/mp_logs/<match_id>_g<Spiel>.jsonl – im Spiel der Nutzer user://mp_logs, in Testläufen der umgebogene Ordner
##   (nie user:// fest). Eine JSON-Zeile je Eintrag: "e" = Art, "t" = ms seit GO (eigene Uhr ab setup = GO; der Treiberhaken
##   MatchVersus.debug_skip verschiebt sie NICHT – wo MatchVersus selbst ein "t" mitliefert, steht es als "mt" daneben).
##   Gepuffert im Speicher; geschrieben in setup (Kopf), alle FLUSH_MS, am Ende ("end") und in _exit_tree – jedes Mal öffnen, ans
##   Ende, schließen. Auswertung: tools/mp_report.py <Ordner>.
## EINTRÄGE:
##   start, kit, spawn – selbst in setup aus main.net_start und den Trupps (MatchVersus sendet kein "start", A1)
##   hit      – VersusCombat.hit_recorded (rec 3.2) + seen1 (Sichtbeginn MatchVersus.visible_since(vp, Schütze) ≥ 1 s vor dem
##              Treffer) + cover null. Ticks je
##              Bild (Brand, Plasma Lance: derselbe Schütze, dieselbe Waffe, dasselbe ctx im Abstand ≤ MERGE_GAP_MS) werden zu EINER
##              Zeile mit "n" (Zahl), "t_end" und summiertem dmg/raw – Kugeln (Minigun-Takt 60 ms) bleiben eigene Zeilen.
##   death    – MatchVersus.kill_feed (je Opfer genau einmal, auch wenn das Signal je Empfänger käme). Das ist die Sicht des
##              Host-Spielers: einen ihm verborgenen Täter meldet es als killer 0 – dann steht killer_log (letzter Schütze von kp) dabei
##   heat     – notoriety.stage_changed, nur Spieler-Agenten (owner_player ≥ 1)
##   pos      – 1 Hz [[id, p, x, z, hp], …] je lebendem Spieler-Agenten (im Wagen: der Wagen)
##   perf     – alle PERF_MS: host_ms_p50/p95/max (echte Abstände der Bilder, Time.get_ticks_usec), rtt_ms (net.ping_ms(2)),
##              kb_s (Host-Nutzlast der Netz-Zähler: Schnappschüsse des Replikators + Ereignisse + Partie-Kanal, /1024), kb_s_snap
##   contact, sd, decided, forfeit, end – MatchVersus.game_event; "end" ergänzt kills/losses/payout je Spieler (aus over.rows)
##   PARTEIEN + GEFUEHL (E2) (2026-11-23): dazu "left" (Spieler ging, Team spielt weiter); start mit cpu/level/style/agents/base je
##   Spieler und split/team_size/sides, end mit winner_team/places (aus game_event "end" bzw. score())
##   lock, warn – VersusCombat.lock_changed/warned, nur Zustandswechsel (M6: Gewehr ab LOCK-Beginn, Launcher ab dem Abschuss)
##   quit     – Knoten ging ohne "end" (Host verlassen, Abbruch)
##   Nach "end" kommt nichts mehr (Endschirm gehört nicht zur Partie) – AUSNAHME VS PC 1.0 (E3): "bot_felt" (note_felt, Endschirm-Knopf
##   BOT FELT) ist die EINZIGE Zeile, die nach "end" geschrieben werden darf.
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 9.4 und 11 (a) (Trupp KARTE):
##   bot      – alle PERF_MS je Computerplatz aus Bots.log_rows() ({"p", "lvl", "m", "role", "cmds", "apm", "react_p10", "react_p50",
##              "fog_rej", "fog_drop", "dropped", "err"}; dessen "t" steht als "mt" daneben)
##   bot_plan – Bots.plan_changed(d) {"p", "m", "role", "why", "sec"} (verbunden, sobald der Knoten „Bots“ steht)
##   bot_end  – bei "end" je Computerplatz Bots.probe(p) (+ react_p10/p50/p90/n, gait in % alle/nach Stillstand + n, plan_changes_min)
##   cmd_rates – bei "end" Commands.rates() ALLER Spieler (ein Zähler für alle), je Spieler "cpu" aus START (bzw. übernommen)
##   start.ai_map = main.map_reader_stats.level (null ohne Kartenleser); hit.cover = Opfer ≤ 1,2 m an hoher Deckung zwischen sich und
##              dem Schützen (props.cover_near(Opfer, 1,5, 1,25) bzw. Hauswand-Grundriss, Richtung ±60°), je Opfer 250 ms gemerkt
##   bot_felt – note_felt(v) {"v": "too_easy"|"right"|"too_hard", "lvl" (stärkste Gegnerstufe des lokalen Spielers), "lvls"} + flush
##   "end" schreibt NICHT im Abrechnungsbild: _flush_frame = nächstes Bild; der nächste _process schreibt, BEVOR er wegen _ended
##   set_process(false) setzt (kein call_deferred – das liefe noch im selben Bild).
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 7.6 (Trupp PARTIE) – Felder genau so:
##   start.players[i].handicap {health, agents} (aus START, ohne HANDICAP {100, 0}) · start.options {city, factions, agents} (aus START
##   options; fehlt ein Wert: null) · hit.sp (Spieler des Schützen, aus hit_recorded; fehlt er: 0) neben vp · end.places {Team: Platz}
##   (game_event "end") · Zeile {"e": "last_two", "left_s": int} (game_event "last_two", dessen "t" als "mt") · end.pay {"<p>": {base,
##   place_bonus, kills, factor, hcp}} (aus game_event "end" pay_parts; dazu end.handicap und end.last_two wie geliefert).
## PAKET BTS (2026-11-24), Vertrag scratchpad paket_bts/VERTRAG.md 3.3 (Trupp PARTIE) – Pendeln, Stillstand und Fahndung belegbar:
##   bot_cmd    – angenommener Befehl (move/stop) eines Computerplatzes, aus Bots.log_rows() (squad_lead.take_log über den Director):
##                {"p", "k", "x", "z", "n", "id", "why", "prio", "run", "m", "role"}; "mt" = Bot-Uhr in s, "t" = ms seit GO wie "bot"
##   bot_idle   – ein CPU-Agent steht (eine Zeile je idle_log_s = 15 s Stillstand): {"p", "id", "x", "z", "s", "why"
##                fight|hide|stuck|wait|hold|none, "m", "role"}; "mt" = Bot-Uhr in s. _write_bots: Art = row.e, wenn es mit "bot_"
##                beginnt, sonst "bot" (Zähler bot_events bzw. bot_rows)
##   heat.why   – Grund der letzten Erhöhung (Notoriety.why_of: shot, blast, attack, scan, report, warning, drawn, pickup, together, fled,
##                haul, bomb, other …; "" ohne why_of)
##   last_agent – game_event {"team"} (dessen "t" als "mt"): eine Seite hat nur noch einen Agenten und wird geortet (MatchVersus)
## Fremde Knoten nur untypisiert (has_signal/has_method; Signale nur mit passender Argumentzahl verbunden). Kein print, keine
## Zufallszahl, keine ID-Vergabe, Dictionaries nur mit int-/String-Schlüsseln, `for k in d.keys()`. Budget ≤ 0,05 ms/Bild im Mittel
## (stats: us_total/us_max/frames, Schreiben eigens als us_flush_*).

const Profiles = preload("res://scripts/mission/profiles.gd")
const Squads = preload("res://scripts/net/squads.gd")
const Commands = preload("res://scripts/net/commands.gd")   # VS PC 1.0 (E3) (2026-11-23): Befehlsraten (cmd_rates)
const NetIds = preload("res://scripts/net/net_ids.gd")      # VS PC 1.0 (E3) (2026-11-23): Opfer zur Netz-ID (hit.cover)

const DIR_NAME := "mp_logs"
const FORMAT := 1                   # Fassung des Zeilenformats (start.v)
const FLUSH_MS := 5000
const POS_MS := 1000
const PERF_MS := 5000
const SEEN_MS := 1000               # seen1: Schütze für den Besitzer des Opfers schon so lange ununterbrochen sichtbar
const MERGE_GAP_MS := 40            # Ticks je Bild zusammenfassen (Brand, Lanze); Kugeln liegen ≥ 50 ms auseinander
const MERGE_SPAN_MS := 1000         # eine zusammengefasste Zeile umfasst höchstens so viel
const FRAMES_MAX := 2400            # Bildzeiten je perf-Fenster höchstens (5 s bei 480 Hz)
const BUF_MAX := 50000              # Zeilen im Speicher, falls das Schreiben dauerhaft scheitert (danach verworfen, gezählt)
const POS_PHASE_MS := 500           # Raster ohne Drift: pos bei 0,5 + k s, perf bei 5 + 5k s, Schreiben bei 7,75 + 5k s –
const FLUSH_PHASE_MS := 7750        # so fallen sie (außer nach einem Hänger) nie ins selbe Bild
# VS PC 1.0 (E3) (2026-11-23), 9.4
const COVER_REACH := 1.5            # hit.cover: props.cover_near(Opfer, COVER_REACH, COVER_MIN_H)
const COVER_MIN_H := 1.25
const COVER_GAP_M := 1.2            # ... Opfer höchstens so weit von der Deckung (Rand) bzw. der Hauswand
const COVER_COS := 0.5              # ... Richtung zur Deckung höchstens 60° neben der Richtung zum Schützen
const COVER_MEMO_MS := 250          # ... Ergebnis je Opfer so lange gemerkt
const FELT_WORDS := ["too_easy", "right", "too_hard"]
const LEVEL_ORDER := ["easy", "medium", "hard", "impossible"]

var _main: Node = null
var _net_ref: WeakRef = null
var _match: Object = null           # MatchVersus (main.net_match)
var _vc: Object = null              # VersusCombat (main.versus_combat)
var _noto: Object = null            # Notoriety (main.notoriety)
var _vis_ok := false                # MatchVersus.visible_since vorhanden
var _game_linked := false           # MatchVersus.game_event verbunden (sonst Rückfall: Ende aus score())
var _on := false                    # Host im Versus, setup gelaufen
var _ended := false                 # "end" geschrieben: danach keine Einträge mehr
var _t0 := 0                        # ms: GO (setup)
var _dir := ""
var _path := ""
var _buf := PackedStringArray()
var _next_flush := 0
var _next_pos := 0
var _next_perf := 0
var _perf_from := 0                 # ms: Beginn des laufenden perf-Fensters
var _frame_ms := PackedFloat32Array()
var _last_us := 0
var _bytes_mark := -1               # Netz-Zähler (gesamt) beim letzten perf, -1 = unbekannt
var _snap_mark := -1
var _chains := {}                   # Opfer-ID -> [Eintrag, letzter Tick ms, erster Tick ms, Schütze, Waffe, ctx]
var _dead := {}                     # Opfer-ID -> true: death schon geschrieben
var _last_hit := {}                 # Opfer-ID -> [Schütze, Spieler des Schützen] des letzten Treffers (killer_log)
var _locks := {}                    # (Schütze << 32) | Ziel -> true: LOCK an
var _links: Array = []              # [Objekt, Signal, Callable] – in _exit_tree gelöst
var _write_warned := false
# --- VS PC 1.0 (E3) (2026-11-23), 9.4 ---
var _bots: Object = null            # Knoten „Bots“ (main.bots), sobald er steht
var _bots_linked := false           # plan_changed verbunden
var _flush_frame := -1              # "end": in diesem Bild (Engine.get_process_frames) schreiben, −1 = nichts offen
var _cpu_start := {}                # Spieler -> Stufe der Computerplätze laut START
var _props: Object = null           # Deckungsobjekte der Stadt (hit.cover)
var _interiors: Object = null
var _cover_memo := {}               # Opfer-ID -> [ms, Ergebnis]
var _tmp_cover: Array = []
var _tmp_fp: Array = []
var _st := {"lines": 0, "bytes": 0, "us_total": 0, "us_max": 0, "frames": 0, "flushes": 0, "us_flush_total": 0,
		"us_flush_max": 0, "write_errors": 0, "dropped": 0, "hits": 0, "hit_lines": 0, "merged": 0, "deaths": 0,
		"death_dups": 0, "heat": 0, "pos": 0, "perf": 0, "events": 0, "locks": 0, "warns": 0,
		"links": [], "links_missing": [], "links_bad": [],
		"bot_rows": 0, "bot_plans": 0, "bot_ends": 0, "cmd_rates": 0, "felt": 0, "cover_hits": 0, "cover_true": 0,
		"bot_events": 0}   # PAKET BTS (2026-11-24), 3.3: Zeilen bot_cmd/bot_idle


func _init() -> void:
	name = "MatchLog"


## main bei GO (A1): nur Host und nur Versus, sonst still aus. Liest main.net_match, main.versus_combat, main.net_start und
## main.notoriety, verbindet deren Signale und schreibt start, kit und spawn sofort (Kopf der Datei, gleich auf die Platte).
func setup(main: Node, net) -> void:
	_main = main
	_net_ref = weakref(net) if net != null and is_instance_valid(net) else null
	_t0 = Time.get_ticks_msec()
	_last_us = Time.get_ticks_usec()
	if main == null or not is_instance_valid(main) or main.get("net_client") == true or str(main.get("net_mode")) != "versus":
		set_process(false)
		return
	_on = true
	_match = _obj(main.get("net_match"))
	_vc = _obj(main.get("versus_combat"))
	_noto = _obj(main.get("notoriety"))
	_interiors = _obj(main.get("interiors"))   # VS PC 1.0 (E3) (2026-11-23): hit.cover
	_props = _props_of(main)
	_vis_ok = _match != null and _match.has_method("visible_since")
	_link(_vc, "hit_recorded", _on_hit, 1)
	_link(_vc, "lock_changed", _on_lock, 4)
	_link(_vc, "warned", _on_warned, 5)
	_link(_match, "kill_feed", _on_kill_feed, 1)
	_game_linked = _link(_match, "game_event", _on_game_event, 2)
	_link(_noto, "stage_changed", _on_stage, 2)
	var sv: Variant = main.get("net_start")
	var start: Dictionary = sv if sv is Dictionary else {}
	var series: Dictionary = start.get("series") if start.get("series") is Dictionary else {}
	# VS PC 1.0 (E3) (2026-11-23): Computerplätze laut START (cmd_rates.cpu, bot_end.lvl, bot_felt.lvl)
	var plist_v: Variant = start.get("players")
	if plist_v is Array:
		for pe in (plist_v as Array):
			if pe is Dictionary and (pe as Dictionary).get("bot") != null:
				var bd: Variant = (pe as Dictionary).get("bot")
				_cpu_start[_i((pe as Dictionary).get("player"), 0)] = str((bd as Dictionary).get("level", "")) if bd is Dictionary else ""
	var game := maxi(1, _i(series.get("game"), 1))
	var mid := _i(start.get("match_id"), 0)
	if mid == 0:
		mid = int(Time.get_unix_time_from_system() * 1000.0) & 0x7FFFFFFF
	_dir = Profiles.root.path_join(DIR_NAME)
	_path = _dir.path_join("%d_g%d.jsonl" % [mid, game])
	if not DirAccess.dir_exists_absolute(_dir) and DirAccess.make_dir_recursive_absolute(_dir) != OK:
		_st["write_errors"] += 1
	_write_head(start, series, game, mid)
	var net_now = _session()
	var b := _net_bytes(net_now)
	_bytes_mark = int(b[0])
	_snap_mark = int(b[1])
	_perf_from = _t0
	_next_pos = _t0 + POS_PHASE_MS
	_next_perf = _t0 + PERF_MS
	_next_flush = _t0 + FLUSH_PHASE_MS
	flush()


func _exit_tree() -> void:
	if _on and not _ended:
		_close_chains(0, true)
		_add({"e": "quit", "t": Time.get_ticks_msec() - _t0})
		_ended = true
	flush()
	for l in _links:
		var o: Variant = l[0]
		if o != null and is_instance_valid(o) and (o as Object).is_connected(String(l[1]), l[2]):
			(o as Object).disconnect(String(l[1]), l[2])
	_links.clear()


# ==============================================================================
#  SCHNITTSTELLE (VERTRAG e1 9.1)
# ==============================================================================

## Puffer ans Dateiende schreiben (öffnen, anhängen, schließen). Auch aus _exit_tree und vom Test.
func flush() -> void:
	if _buf.is_empty() or _path == "":
		return
	var us0 := Time.get_ticks_usec()
	var f: FileAccess = null
	if FileAccess.file_exists(_path):
		f = FileAccess.open(_path, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(_path, FileAccess.WRITE)
	if f == null:
		_st["write_errors"] += 1
		if not _write_warned:
			_write_warned = true
			push_warning("MatchLog: %s nicht beschreibbar (%s) – Protokoll bleibt im Speicher" % [_path,
					error_string(FileAccess.get_open_error())])
		if _buf.size() > BUF_MAX:
			_st["dropped"] += _buf.size()
			_buf.clear()
		return
	f.store_string("\n".join(_buf) + "\n")
	_st["bytes"] = f.get_length()
	f.close()
	_buf.clear()
	_st["flushes"] += 1
	var us := Time.get_ticks_usec() - us0
	_st["us_flush_total"] += us
	_st["us_flush_max"] = maxi(int(_st["us_flush_max"]), us)


## lines (Einträge gesamt), bytes (Dateigröße beim letzten Schreiben), us_total/us_max/frames (Kosten: Bild + Signale), path …
func stats() -> Dictionary:
	var out := _st.duplicate(true)
	out["path"] = _path
	out["on"] = _on
	out["ended"] = _ended
	out["buffered"] = _buf.size()
	out["chains_open"] = _chains.size()
	out["us_frame_avg"] = float(_st["us_total"]) / float(maxi(int(_st["frames"]), 1))
	return out


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(_delta: float) -> void:
	var us0 := Time.get_ticks_usec()
	if _last_us > 0 and _frame_ms.size() < FRAMES_MAX:
		_frame_ms.append(float(us0 - _last_us) / 1000.0)
	_last_us = us0
	if _ended:
		# VS PC 1.0 (E3) (2026-11-23), 9.4/11 (a): "end" im Bild NACH der Abrechnung schreiben – vor set_process(false)
		if _flush_frame >= 0:
			if Engine.get_process_frames() < _flush_frame:
				return
			_flush_frame = -1
			flush()
			_cost(us0)
		set_process(false)
		return
	var now := Time.get_ticks_msec()
	if not _bots_linked:
		_link_bots()   # VS PC 1.0 (E3) (2026-11-23): plan_changed, sobald „Bots“ steht (bei GO bzw. bei einer Übernahme)
	if not _chains.is_empty():
		_close_chains(now, false)
	if now >= _next_pos:
		_next_pos = _step(_next_pos, POS_MS, now)
		_write_pos(now)
		if not _game_linked:
			_poll_end(now)
			if _ended:
				_st["frames"] += 1
				_cost(us0)
				return
	if now >= _next_perf:
		_next_perf = _step(_next_perf, PERF_MS, now)
		_write_perf(now)
		_write_bots(now)   # VS PC 1.0 (E3) (2026-11-23): je Computerplatz eine Zeile "bot"
	if now >= _next_flush:
		_next_flush = _step(_next_flush, FLUSH_MS, now)
		flush()
	_st["frames"] += 1
	_cost(us0)


func _write_pos(now: int) -> void:
	var rows: Array = []
	for sq in Squads.squads():
		var p := _i(sq.get("player"), 0)
		for a in sq.agents:
			if not is_instance_valid(a) or a.is_dead:
				continue
			var at := _pos_of(a)
			rows.append([int(a.net_id), p, snappedf(at.x, 0.1), snappedf(at.z, 0.1), roundi(float(a.health))])
	_add({"e": "pos", "t": now - _t0, "a": rows})
	_st["pos"] += 1


## Bildzeiten des Fensters (Median, p95 nach Rangplatz, Spitze), RTT zum Mitspieler 2, Bandbreite aus den Netz-Zählern
func _write_perf(now: int) -> void:
	var n := _frame_ms.size()
	var p50: Variant = null
	var p95: Variant = null
	var top: Variant = null
	if n > 0:
		_frame_ms.sort()
		p50 = snappedf(_frame_ms[maxi(0, int(ceil(0.5 * n)) - 1)], 0.01)
		p95 = snappedf(_frame_ms[clampi(int(ceil(0.95 * n)) - 1, 0, n - 1)], 0.01)
		top = snappedf(_frame_ms[n - 1], 0.01)
	_frame_ms.clear()
	var span_s := float(now - _perf_from) / 1000.0
	_perf_from = now
	var net = _session()
	var rtt := -1
	if net != null and (net as Object).has_method("ping_ms"):
		rtt = _i((net as Object).call("ping_ms", 2), -1)
	var b := _net_bytes(net)
	var kb: Variant = null
	var kb_snap: Variant = null
	if int(b[0]) >= 0 and _bytes_mark >= 0 and span_s > 0.0 and int(b[0]) >= _bytes_mark:
		kb = snappedf(float(int(b[0]) - _bytes_mark) / 1024.0 / span_s, 0.01)
	if int(b[1]) >= 0 and _snap_mark >= 0 and span_s > 0.0 and int(b[1]) >= _snap_mark:
		kb_snap = snappedf(float(int(b[1]) - _snap_mark) / 1024.0 / span_s, 0.01)
	_bytes_mark = int(b[0])
	_snap_mark = int(b[1])
	_add({"e": "perf", "t": now - _t0, "host_ms_p50": p50, "host_ms_p95": p95, "host_ms_max": top, "frames": n,
			"span_s": snappedf(span_s, 0.01), "rtt_ms": rtt, "kb_s": kb, "kb_s_snap": kb_snap})
	_st["perf"] += 1


## Host-Nutzlast der Netz-Zähler [gesamt, Schnappschüsse]: net_session.snap_bytes_sent (Replikator) + ev_bytes_sent + match_bytes_sent;
## ohne diese Felder der Zähler des Replikators (stats().bytes_sent); sonst [-1, -1]
func _net_bytes(net) -> Array:
	if net != null and is_instance_valid(net):
		var snap: Variant = (net as Object).get("snap_bytes_sent")
		if typeof(snap) == TYPE_INT:
			var ev: Variant = (net as Object).get("ev_bytes_sent")
			var mt: Variant = (net as Object).get("match_bytes_sent")
			var total: int = int(snap) + (int(ev) if typeof(ev) == TYPE_INT else 0) + (int(mt) if typeof(mt) == TYPE_INT else 0)
			return [total, int(snap)]
	var rep: Variant = _main.get("net_replicator") if _main != null and is_instance_valid(_main) else null
	if rep != null and is_instance_valid(rep) and (rep as Object).has_method("stats"):
		var st: Variant = (rep as Object).call("stats")
		if st is Dictionary and typeof((st as Dictionary).get("bytes_sent")) == TYPE_INT:
			var v := int((st as Dictionary)["bytes_sent"])
			return [v, v]
	return [-1, -1]


## Rückfall ohne game_event (1 Hz): score().ended → "end" aus der Wertung (Sieger = einziger nicht ausgeschiedener Spieler)
func _poll_end(now: int) -> void:
	var sc := _score()
	if not _b(sc.get("ended", false)):
		return
	var e := {"e": "end", "t": now - _t0, "src": "score", "why": "", "time": snappedf(float(now - _t0) / 1000.0, 0.1)}
	var standing: Array = []
	var ps: Variant = sc.get("players")
	if ps is Dictionary:
		for p in (ps as Dictionary).keys():
			var row: Variant = (ps as Dictionary)[p]
			if row is Dictionary and not _b((row as Dictionary).get("out", false)):
				standing.append(_i(p, 0))
	e["winner"] = int(standing[0]) if standing.size() == 1 else 0
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Siegerteam und Plätze aus score() (MatchVersus E2), sonst null
	if sc.has("winner_team"):
		e["winner_team"] = _i(sc.get("winner_team"), 0)
	var ts: Variant = sc.get("teams")
	if ts is Dictionary and not (ts as Dictionary).is_empty():
		var pl := {}
		for t in (ts as Dictionary).keys():
			var row: Variant = (ts as Dictionary)[t]
			if row is Dictionary:
				pl[str(t)] = _i((row as Dictionary).get("place"), 0)
		e["places"] = pl
	_end(e, {})


# ==============================================================================
#  SIGNALE
# ==============================================================================

## VersusCombat.hit_recorded(rec): jeder Treffer auf einen Spieler-Agenten (VERTRAG 3.2)
func _on_hit(rec) -> void:
	if _ended or not (rec is Dictionary):
		return
	var us0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	var r: Dictionary = rec
	var victim := _i(r.get("victim"), 0)
	var shooter := _i(r.get("shooter"), 0)
	var w := str(r.get("w", ""))
	var ctx := _i(r.get("ctx"), -1)
	var lethal := _b(r.get("lethal", false))
	_st["hits"] += 1
	if shooter != 0:
		_last_hit[victim] = [shooter, _i(r.get("sp"), 0)]
	var c: Variant = _chains.get(victim)
	if c != null:
		var ch: Array = c
		if int(ch[3]) == shooter and str(ch[4]) == w and int(ch[5]) == ctx and now - int(ch[1]) <= MERGE_GAP_MS \
				and now - int(ch[2]) <= MERGE_SPAN_MS:
			_merge(ch, r, now)
			if lethal:
				_close_chain(victim)
			_cost(us0)
			return
		_close_chain(victim)
	_chains[victim] = [_hit_entry(r, now), now, now, shooter, w, ctx]
	if lethal:
		_close_chain(victim)
	_cost(us0)


## MatchVersus.kill_feed(d): d wie v_kill (8.2) – je Opfer genau ein death
func _on_kill_feed(d) -> void:
	if _ended or not (d is Dictionary):
		return
	var us0 := Time.get_ticks_usec()
	var victim := _i((d as Dictionary).get("victim"), 0)
	if victim != 0 and _dead.has(victim):
		_st["death_dups"] += 1
		_cost(us0)
		return
	if victim != 0:
		_dead[victim] = true
	if _chains.has(victim):
		_close_chain(victim)
	var e := _entry("death", d)
	# kill_feed ist die SICHT des Host-Spielers: ein ihm verborgener Täter kommt als killer 0 (anon). Fürs Protokoll steht der
	# letzte Schütze desselben Spielers (kp) aus den eigenen Treffer-Einträgen daneben.
	var kp := _i((d as Dictionary).get("kp"), 0)
	var last: Variant = _last_hit.get(victim)
	if _i((d as Dictionary).get("killer"), 0) == 0 and kp >= 1 and last != null and int((last as Array)[1]) == kp:
		e["killer_log"] = int((last as Array)[0])
	_add(e)
	_st["deaths"] += 1
	_cost(us0)


## MatchVersus.game_event(kind, d): "contact", "sd", "decided", "forfeit", "end"
func _on_game_event(kind, d) -> void:
	if _ended:
		return
	var us0 := Time.get_ticks_usec()
	var k := str(kind)
	_st["events"] += 1
	if k == "end":
		_end(_entry(k, d), d)
	else:
		_add(_entry(k, d))
	_cost(us0)


## notoriety.stage_changed(agent, stage): nur Spieler-Agenten
func _on_stage(agent, stage) -> void:
	if _ended or agent == null or not is_instance_valid(agent) or not (agent as Object).has_method("set_disguised"):
		return
	var player: Variant = (agent as Object).get("owner_player")
	if player == null or _i(player, 0) < 1:
		return
	var us0 := Time.get_ticks_usec()
	# PAKET BTS (2026-11-24), 3.3: Grund der letzten Erhöhung (Notoriety.why_of, Trupp STADT) – fehlt die Funktion: ""
	var why := ""
	if _noto != null and is_instance_valid(_noto) and _noto.has_method("why_of"):
		why = str(_noto.call("why_of", agent))
	_add({"e": "heat", "t": Time.get_ticks_msec() - _t0, "agent": _nid(agent), "p": Squads.player_of(agent), "stage": _i(stage, 0),
			"why": why})
	_st["heat"] += 1
	_cost(us0)


## VersusCombat.lock_changed(shooter, target, on, muzzle): nur Wechsel an/aus je Paar
func _on_lock(shooter, target, on, _muzzle) -> void:
	if _ended:
		return
	var us0 := Time.get_ticks_usec()
	var sid := _nid(shooter)
	var tid := _nid(target)
	var key := (sid << 32) | (tid & 0xFFFFFFFF)
	var now_on := _b(on)
	if _locks.has(key) == now_on:
		_cost(us0)
		return
	if now_on:
		_locks[key] = true
	else:
		_locks.erase(key)
	_add({"e": "lock", "t": Time.get_ticks_msec() - _t0, "shooter": sid, "sp": Squads.player_of(shooter), "target": tid,
			"tp": Squads.player_of(target), "on": now_on})
	_st["locks"] += 1
	_cost(us0)


## VersusCombat.warned(agent, kind, on, seconds, from): MISSILE INBOUND an/aus (Launcher-Abschuss für M6)
func _on_warned(agent, kind, on, seconds, origin) -> void:
	if _ended:
		return
	var us0 := Time.get_ticks_usec()
	var at: Variant = _plain(origin, 0)
	_add({"e": "warn", "t": Time.get_ticks_msec() - _t0, "agent": _nid(agent), "p": Squads.player_of(agent), "kind": str(kind),
			"on": _b(on), "s": _plain(seconds, 0), "from": at})
	_st["warns"] += 1
	_cost(us0)


# ==============================================================================
#  EINTRÄGE
# ==============================================================================

## Kopf: start (map, mode, open_city, gear, ranked, series, players[p, team, side, host, kit]), kit und spawn je Agent
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 5.7: je Spieler zusätzlich "cpu" (Eintrag mit "bot"), "level", "style", "agents",
## "base" ("side" = base, wenn START sie trägt – E1-Leser); oben "split", "team_size", "sides". ranked aus START (Vier-Werte-Fassung).
func _write_head(start: Dictionary, series: Dictionary, game: int, mid: int) -> void:
	var opts: Dictionary = start.get("options") if start.get("options") is Dictionary else {}
	var swap := _b(series.get("swap", false))
	var plist: Array = start.get("players") if start.get("players") is Array else []
	var loadouts := {}   # Spieler -> [[Waffen-IDs] × 4] aus START
	var players: Array = []
	var teams := {}
	for e in plist:
		if not (e is Dictionary):
			continue
		var p := _i((e as Dictionary).get("player"), 0)
		var side := p - 1
		if swap and plist.size() == 2 and (side == 0 or side == 1):
			side = 1 - side   # Seitentausch (A9): Platz = Spieler − 1, getauscht
		var base := _i((e as Dictionary).get("base"), -1)
		if base >= 0:
			side = base   # PARTEIEN + GEFUEHL (E2): Basis aus START (Basendrehung der Sitzung)
		var kit: Variant = _plain((e as Dictionary).get("loadout", []), 0)
		loadouts[p] = kit
		var bot: Variant = (e as Dictionary).get("bot")
		var bd: Dictionary = bot if bot is Dictionary else {}
		var team := _i((e as Dictionary).get("team"), p)
		teams[team] = true
		# E4a (2026-11-23), 7.6: HANDICAP des Platzes {health, agents} (ohne: {100, 0})
		var hv: Variant = (e as Dictionary).get("handicap")
		var hd: Dictionary = hv if hv is Dictionary else {}
		players.append({"p": p, "team": team, "side": side, "host": p == 1, "kit": kit,
				"cpu": bot != null, "level": str(bd.get("level", "")), "style": str(bd.get("style", "")),
				"agents": _i((e as Dictionary).get("agents"), 4), "base": base,
				"handicap": {"health": _i(hd.get("health"), 100), "agents": _i(hd.get("agents"), 0)}})
	var rule := str(start.get("mode_rule", ""))
	var open_city: Variant = opts.get("open_city")
	if typeof(open_city) != TYPE_BOOL:
		open_city = str(start.get("kind", "")) == "free"
	var ranked: Variant = start.get("ranked")
	var ser := {"game": game, "swap": swap}
	if series.get("wins") is Dictionary:
		ser["wins"] = _plain(series["wins"], 0)
	_add({"e": "start", "t": 0, "v": FORMAT, "match_id": mid, "game": game, "map": str(start.get("mission_key", "")),
			"path": str(start.get("mission_path", "")), "kind": str(start.get("kind", "")),
			"mode": rule if rule != "" else str(start.get("mode", "")), "open_city": _b(open_city),
			"gear": str(opts.get("gear", "")), "ranked": ranked if typeof(ranked) == TYPE_BOOL else null,
			"time_limit": _i(opts.get("time_limit"), 0), "series": ser, "players": players,
			"split": str(start.get("split", "")), "team_size": str(start.get("team_size", opts.get("team_size", ""))),
			"sides": _i(start.get("sides"), teams.size()),
			"unix_ms": int(Time.get_unix_time_from_system() * 1000.0), "ai_map": _ai_map(),
			# E4a (2026-11-23), 7.6: CITY (wirksam), FACTIONS, AGENTS je Team (ab 3 Teams) aus START options – fehlt ein Wert: null
			"options": {"city": _plain(opts.get("city"), 0), "factions": _plain(opts.get("factions"), 0),
					"agents": _plain(opts.get("agents"), 0)}})
	var kits: Array = []
	var spawns: Array = []
	for sq in Squads.squads():
		var p := _i(sq.get("player"), 0)
		var lo: Variant = loadouts.get(p, [])
		var i := 0
		for a in sq.agents:
			if not is_instance_valid(a):
				i += 1
				continue
			var have: Array = []
			for wid in a.loadout:
				have.append(str(wid))
			var ammo := {}
			var ad: Variant = a.get("ammo")
			if ad is Dictionary:
				for k in (ad as Dictionary).keys():
					var v: Variant = (ad as Dictionary)[k]
					if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
						ammo[str(k)] = _plain(v, 0)
			var from_start: Variant = (lo as Array)[i] if lo is Array and i < (lo as Array).size() else null
			kits.append({"id": int(a.net_id), "p": p, "n": i + 1, "start": from_start, "have": have, "ammo": ammo,
					"hp": roundi(float(a.health)), "max_hp": roundi(float(a.max_health))})
			var at := _pos_of(a)
			spawns.append([int(a.net_id), p, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01),
					snappedf(rad_to_deg((a as Node3D).global_rotation.y), 0.1)])
			i += 1
	_add({"e": "kit", "t": 0, "agents": kits})
	_add({"e": "spawn", "t": 0, "agents": spawns})


## Treffer-Eintrag: alles aus rec (ohne dessen Uhr "t") + seen1 + cover null
func _hit_entry(r: Dictionary, now: int) -> Dictionary:
	var e := {"e": "hit", "t": now - _t0}
	for k in r.keys():
		var key := str(k)
		if key == "t" or key == "e":
			continue
		var v: Variant = r[k]
		var vt := typeof(v)
		if vt == TYPE_INT or vt == TYPE_BOOL or vt == TYPE_STRING:
			e[key] = v   # der häufige Fall ohne Umweg (Treffer sind der heiße Pfad)
		else:
			e[key] = _plain(v, 0)
	if not e.has("sp"):
		e["sp"] = 0   # E4a (2026-11-23), 7.6: Spieler des Schützen steht immer neben vp
	e["seen1"] = _seen1(_i(r.get("vp"), 0), _i(r.get("shooter"), 0))
	e["cover"] = _cover_of(r)   # VS PC 1.0 (E3) (2026-11-23), 9.4 (vorher immer null)
	return e


func _merge(ch: Array, r: Dictionary, now: int) -> void:
	var e: Dictionary = ch[0]
	e["n"] = int(e.get("n", 1)) + 1
	e["dmg"] = _f(e.get("dmg")) + _f(r.get("dmg"))
	e["raw"] = _f(e.get("raw")) + _f(r.get("raw"))
	e["t_end"] = now - _t0
	for flag in ["lethal", "warned", "head"]:
		if _b(r.get(flag, false)):
			e[flag] = true
	ch[1] = now
	_st["merged"] += 1


func _close_chain(victim: int) -> void:
	var c: Variant = _chains.get(victim)
	_chains.erase(victim)
	if c == null:
		return
	var e: Dictionary = (c as Array)[0]
	if e.has("n"):
		e["dmg"] = snappedf(_f(e.get("dmg")), 0.001)
		e["raw"] = snappedf(_f(e.get("raw")), 0.001)
	_add(e)
	_st["hit_lines"] += 1


## Offene Treffer-Zeilen schreiben: alle (all) oder die, deren letzter Tick länger als MERGE_GAP_MS her ist
func _close_chains(now: int, all: bool) -> void:
	for v in _chains.keys():
		if all or now - int((_chains[v] as Array)[1]) > MERGE_GAP_MS:
			_close_chain(int(v))


## "end": offene Treffer, letztes (Teil-)Fenster perf, dann end mit kills/losses/payout je Spieler (aus over.rows, sonst score()),
## alive/hp je Spieler (eigene Zählung), sofort schreiben, danach nichts mehr
func _end(e: Dictionary, d) -> void:
	var now := Time.get_ticks_msec()
	_close_chains(now, true)
	if now - _perf_from >= 1000:
		_write_perf(now)   # letztes Teilfenster (sonst stünde ein leeres perf direkt hinter dem vorigen)
	var kills := {}
	var losses := {}
	var pay := {}
	var rows: Variant = (d as Dictionary).get("rows") if d is Dictionary else null
	if rows is Array:
		for r in rows:
			if r is Array and (r as Array).size() >= 3:
				var p := str(_i(r[0], 0))
				kills[p] = _i(r[1], 0)
				losses[p] = _i(r[2], 0)
				if (r as Array).size() >= 4:
					pay[p] = _i(r[3], 0)
	if kills.is_empty():
		var ps: Variant = _score().get("players")
		if ps is Dictionary:
			for p in (ps as Dictionary).keys():
				var row: Variant = (ps as Dictionary)[p]
				if row is Dictionary:
					kills[str(p)] = _i((row as Dictionary).get("kills"), 0)
					losses[str(p)] = _i((row as Dictionary).get("losses"), 0)
	for key in ["winner", "why", "time", "winner_team", "places"]:   # PARTEIEN + GEFUEHL (E2): + Siegerteam und Plätze (5.7)
		if not e.has(key):
			e[key] = null
	if not e.has("kills"):
		e["kills"] = kills
	if not e.has("losses"):
		e["losses"] = losses
	if not e.has("payout"):
		e["payout"] = pay
	# E4a (2026-11-23), 7.6: end.pay {"<p>": {base, place_bonus, kills, factor, hcp}} aus pay_parts (MatchVersus.settle)
	var parts: Variant = e.get("pay_parts")
	e.erase("pay_parts")
	e["pay"] = parts if parts is Dictionary else {}
	var alive := {}
	var hp := {}
	for sq in Squads.squads():
		var p := str(_i(sq.get("player"), 0))
		var n := 0
		var sum := 0.0
		for a in sq.agents:
			if is_instance_valid(a) and not a.is_dead:
				n += 1
				sum += maxf(0.0, float(a.health))
		alive[p] = n
		hp[p] = roundi(sum)
	e["alive"] = alive
	e["hp"] = hp
	# VS PC 1.0 (E3) (2026-11-23), 9.4: Computerplätze und Befehlsraten VOR "end" (danach nur noch bot_felt)
	_write_bot_end(now, d)
	_write_cmd_rates(now, d)
	_add(e)
	_ended = true
	# VS PC 1.0 (E3) (2026-11-23), 11 (a): nicht im Abrechnungsbild schreiben – der nächste _process schreibt (dann set_process(false))
	_flush_frame = Engine.get_process_frames() + 1


## Eintrag einer Art aus einem fremden Dictionary: "e"/"t" vorn, dessen "t" als "mt", "k" (Partie-Kanal) fällt weg
func _entry(kind: String, d) -> Dictionary:
	var e := {"e": kind, "t": Time.get_ticks_msec() - _t0}
	if d is Dictionary:
		for k in (d as Dictionary).keys():
			var key := str(k)
			if key == "e" or key == "k":
				continue
			if key == "t":
				e["mt"] = _plain((d as Dictionary)[k], 0)
				continue
			e[key] = _plain((d as Dictionary)[k], 0)
	return e


func _add(d: Dictionary) -> void:
	_buf.append(JSON.stringify(d, "", false))
	_st["lines"] += 1


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23), Vertrag e3 9.4 – COMPUTERPLÄTZE, BEFEHLSRATEN, DECKUNG, BOT FELT
# ==============================================================================

## Endschirm BOT FELT (mission_hud, nur VS PC): v "too_easy" | "right" | "too_hard" → Zeile bot_felt + sofort schreiben. Die EINZIGE
## Zeile, die nach "end" erlaubt ist (Kopf). lvl = stärkste Computerstufe der Gegner des lokalen Spielers laut START, lvls = alle.
func note_felt(v: String) -> void:
	if not _on or not FELT_WORDS.has(v):
		return
	var lv := _felt_levels()
	var top := ""
	for l in lv:
		if top == "" or LEVEL_ORDER.find(str(l)) > LEVEL_ORDER.find(top):
			top = str(l)
	_add({"e": "bot_felt", "t": Time.get_ticks_msec() - _t0, "v": v, "lvl": top, "lvls": lv})
	_st["felt"] += 1
	flush()


## Stufen der Computerplätze in gegnerischen Teams des lokalen Spielers (START)
func _felt_levels() -> Array:
	var out: Array = []
	var sv: Variant = _main.get("net_start") if _main != null and is_instance_valid(_main) else null
	if not (sv is Dictionary) or not ((sv as Dictionary).get("players") is Array):
		return out
	var me := Squads.LOCAL_PLAYER
	var my_team := me
	for pe in ((sv as Dictionary)["players"] as Array):
		if pe is Dictionary and _i((pe as Dictionary).get("player"), 0) == me:
			my_team = _i((pe as Dictionary).get("team"), me)
	for pe in ((sv as Dictionary)["players"] as Array):
		if not (pe is Dictionary):
			continue
		var p := _i((pe as Dictionary).get("player"), 0)
		if _i((pe as Dictionary).get("team"), p) == my_team or not _cpu_start.has(p):
			continue
		out.append(str(_cpu_start[p]))
	return out


## Knoten „Bots“ (main.bots bzw. Kind „Bots“), null ohne
func _bots_node() -> Object:
	if _bots != null and is_instance_valid(_bots):
		return _bots
	_bots = null
	if _main == null or not is_instance_valid(_main):
		return null
	var b: Variant = _main.get("bots")
	if b is Object and is_instance_valid(b):
		_bots = b
	else:
		_bots = _main.get_node_or_null("Bots")
	return _bots


## plan_changed verbinden, sobald „Bots“ mit dem Signal steht (je Bild geprüft, bis es geklappt hat)
func _link_bots() -> void:
	var b := _bots_node()
	if b == null or not b.has_signal("plan_changed"):
		return
	_bots_linked = true
	_link(b, "plan_changed", _on_bot_plan, 1)


## Bots.plan_changed(d): {"t", "p", "m", "role", "why", "sec"} → bot_plan (dessen "t" als "mt")
func _on_bot_plan(d) -> void:
	if _ended or not (d is Dictionary):
		return
	var us0 := Time.get_ticks_usec()
	_add(_entry("bot_plan", d))
	_st["bot_plans"] += 1
	_cost(us0)


## Alle PERF_MS: Bots.log_rows() → je Computerplatz eine Zeile bot
## PAKET BTS (2026-11-24), 3.3: Zeilen, deren "e" mit "bot_" beginnt (bot_cmd, bot_idle), behalten ihre Art; alles andere bleibt "bot"
## (auch Unbekanntes). Deren "t" (Bot-Uhr in s) steht als "mt", "t" = ms seit GO.
func _write_bots(now: int) -> void:
	var b := _bots_node()
	if b == null or not b.has_method("log_rows"):
		return
	var rows: Variant = b.call("log_rows")
	if not (rows is Array):
		return
	for row in (rows as Array):
		if row is Dictionary:
			var kind := str((row as Dictionary).get("e", ""))
			var art := kind if kind.begins_with("bot_") else "bot"
			var e := _entry(art, row)
			e["t"] = now - _t0
			_add(e)
			if art == "bot":
				_st["bot_rows"] += 1
			else:
				_st["bot_events"] += 1


## Bei "end": je Computerplatz bot_end aus Bots.probe(p) – Plätze aus Bots.report().seats (auch übernommene), sonst aus START
func _write_bot_end(now: int, d) -> void:
	var b := _bots_node()
	if b == null or not b.has_method("probe"):
		return
	var seats := {}
	if b.has_method("report"):
		var rep: Variant = b.call("report")
		if rep is Dictionary and (rep as Dictionary).get("seats") is Dictionary:
			var sd: Dictionary = (rep as Dictionary)["seats"]
			for k in sd.keys():
				var lvl := ""
				if sd[k] is Dictionary:
					lvl = str((sd[k] as Dictionary).get("level", ""))
				seats[_i(k, 0)] = lvl
	if seats.is_empty():
		for p in _cpu_start.keys():
			seats[int(p)] = str(_cpu_start[p])
	var minutes := maxf(float(now - _t0) / 60000.0, 1.0 / 60.0)
	var list: Array = seats.keys()
	list.sort()
	for p in list:
		var pr: Variant = b.call("probe", int(p))
		if not (pr is Dictionary):
			continue
		var e := {"e": "bot_end", "t": now - _t0, "p": int(p), "lvl": str(seats[p]),
				"takeover": d is Dictionary and (d as Dictionary).get("takeover") is Dictionary
						and ((d as Dictionary)["takeover"] as Dictionary).has(str(p))}
		for k in (pr as Dictionary).keys():
			e[str(k)] = _plain((pr as Dictionary)[k], 0)
		_derive_probe(e, pr as Dictionary, minutes)
		_add(e)
		_st["bot_ends"] += 1


## Abgeleitete Werte für mp_report: Reaktion p10/p50/p90 + n (aus einer Liste in s oder ms), Gangart in % (alle / nach Stillstand) + n,
## Planwechsel je Minute
static func _derive_probe(e: Dictionary, pr: Dictionary, minutes: float) -> void:
	var rv: Variant = pr.get("react")
	if rv is Array or rv is PackedFloat32Array or rv is PackedInt32Array:
		var xs: Array = []
		for x in rv:
			if typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT:
				xs.append(float(x))
		xs.sort()
		e["react_n"] = xs.size()
		if not xs.is_empty():
			for q in [[10, "react_p10"], [50, "react_p50"], [90, "react_p90"]]:
				var idx := clampi(int(ceil(float(q[0]) / 100.0 * xs.size())) - 1, 0, xs.size() - 1)
				e[str(q[1])] = snappedf(float(xs[idx]), 0.001)
	var gv: Variant = pr.get("gait")
	if gv is Dictionary:
		for part in ["all", "settled"]:
			var arr: Variant = (gv as Dictionary).get(part)
			if arr is Array and (arr as Array).size() >= 3:
				var s := 0.0
				for x in (arr as Array):
					s += float(x) if typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT else 0.0
				e["gait_%s_n" % part] = int(s)
				if s > 0.0:
					e["gait_%s_pct" % part] = [snappedf(100.0 * float((arr as Array)[0]) / s, 0.1),
							snappedf(100.0 * float((arr as Array)[1]) / s, 0.1), snappedf(100.0 * float((arr as Array)[2]) / s, 0.1)]
	var pc: Variant = pr.get("plan_changes")
	if typeof(pc) == TYPE_INT or typeof(pc) == TYPE_FLOAT:
		e["plan_changes_min"] = snappedf(float(pc) / minutes, 0.01)


## Bei "end": Commands.rates() aller Spieler (ein Zähler für Mensch und CPU), je Spieler "cpu" (START oder übernommen)
func _write_cmd_rates(now: int, d) -> void:
	var rates := Commands.rates()
	var taken: Dictionary = {}
	if d is Dictionary and (d as Dictionary).get("takeover") is Dictionary:
		taken = (d as Dictionary)["takeover"]
	var players := {}
	for p in rates.keys():
		var row: Variant = rates[p]
		if not (row is Dictionary):
			continue
		var r: Dictionary = (row as Dictionary).duplicate()
		r["cpu"] = _cpu_start.has(_i(p, 0)) or taken.has(str(p))
		players[str(p)] = _plain(r, 0)
	_add({"e": "cmd_rates", "t": now - _t0, "players": players})
	_st["cmd_rates"] += 1


## hit.cover (9.4): stand das Opfer ≤ COVER_GAP_M an hoher Deckung, die zwischen ihm und dem Schützen liegt (Richtung ±60°)? Hohe Objekte
## über props.cover_near(Opfer, COVER_REACH, COVER_MIN_H), sonst Hauswand (building_interiors.footprints_near). Je Opfer COVER_MEMO_MS
## gemerkt. null = nicht bestimmbar (Opfer unbekannt, Schütze ohne Lage, keine Stadtobjekte).
func _cover_of(r: Dictionary) -> Variant:
	var vid := _i(r.get("victim"), 0)
	if vid == 0:
		return null
	var now := Time.get_ticks_msec()
	var memo: Variant = _cover_memo.get(vid)
	if memo != null and now - int((memo as Array)[0]) < COVER_MEMO_MS:
		return (memo as Array)[1]
	var val: Variant = _cover_eval(r, vid)
	_cover_memo[vid] = [now, val]
	_st["cover_hits"] += 1
	if val == true:
		_st["cover_true"] += 1
	return val


func _cover_eval(r: Dictionary, vid: int) -> Variant:
	if _i(r.get("shooter"), 0) == 0 and _f(r.get("dist")) <= 0.0:
		return null
	var victim: Object = NetIds.find(vid)
	if victim == null or not is_instance_valid(victim) or not (victim is Node3D):
		return null
	var props_ok := _props != null and is_instance_valid(_props) and _props.has_method("cover_near")
	var fp_ok := _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("footprints_near")
	if not props_ok and not fp_ok:
		return null
	var vp: Vector3 = (victim as Node3D).global_position
	var to_s := Vector2(_f(r.get("sx")) - vp.x, _f(r.get("sz")) - vp.z)
	if to_s.length() < 0.5:
		return false
	var dir_s := to_s.normalized()
	if props_ok:
		_props.call("cover_near", vp, COVER_REACH, COVER_MIN_H, _tmp_cover)
		for pr in _tmp_cover:
			if pr == null or not (pr is Object):
				continue
			var pp: Variant = (pr as Object).get("position")
			if not (pp is Vector3):
				continue
			var to_c := Vector2((pp as Vector3).x - vp.x, (pp as Vector3).z - vp.z)
			var dist := to_c.length()
			if dist - float((pr as Object).get("radius")) > COVER_GAP_M:
				continue
			if dist < 0.01 or to_c.normalized().dot(dir_s) >= COVER_COS:
				_tmp_cover.clear()
				return true
		_tmp_cover.clear()
	if fp_ok:
		_tmp_fp.clear()
		_interiors.call("footprints_near", vp, _tmp_fp, COVER_GAP_M)
		for f in _tmp_fp:
			if not (f is Array) or (f as Array).size() < 3 or not ((f as Array)[0] is Vector3) or not ((f as Array)[1] is Vector2):
				continue
			var c: Vector3 = (f as Array)[0]
			var half: Vector2 = (f as Array)[1]
			var yaw := float((f as Array)[2])
			var rel := (vp - c).rotated(Vector3.UP, -yaw)
			var dl := Vector3(clampf(rel.x, -half.x, half.x) - rel.x, 0.0, clampf(rel.z, -half.y, half.y) - rel.z)
			var gap := dl.length()
			if gap < 0.01 or gap > COVER_GAP_M:
				continue
			var dw := dl.rotated(Vector3.UP, yaw)
			if Vector2(dw.x, dw.z).normalized().dot(dir_s) >= COVER_COS:
				_tmp_fp.clear()
				return true
		_tmp_fp.clear()
	return false


## start.ai_map = main.map_reader_stats.level (null ohne Kartenleser)
func _ai_map() -> Variant:
	var m: Variant = _main.get("map_reader_stats") if _main != null and is_instance_valid(_main) else null
	if m is Dictionary and (m as Dictionary).has("level"):
		return _i((m as Dictionary)["level"], 0)
	return null


## Deckungsobjekte der Stadt (interiors.props, sonst combat.destruction.props); null ohne
static func _props_of(main: Node) -> Object:
	var it: Variant = main.get("interiors")
	if it is Object and is_instance_valid(it):
		var pv: Variant = (it as Object).get("props")
		if pv is Object and is_instance_valid(pv):
			return pv
	var cb: Variant = main.get("combat")
	if cb is Object and is_instance_valid(cb):
		var dv: Variant = (cb as Object).get("destruction")
		if dv is Object and is_instance_valid(dv):
			var pv2: Variant = (dv as Object).get("props")
			if pv2 is Object and is_instance_valid(pv2):
				return pv2
	return null


# ==============================================================================
#  HILFEN
# ==============================================================================

## Signal verbinden, wenn es da ist und die Argumentzahl passt (VERTRAG 13.1); true = verbunden
func _link(obj: Object, sig: String, cb: Callable, argc: int) -> bool:
	if obj == null or not is_instance_valid(obj) or not obj.has_signal(sig):
		(_st["links_missing"] as Array).append(sig)
		return false
	var n := -1
	for s in obj.get_signal_list():
		if str(s.get("name", "")) == sig:
			n = (s.get("args", []) as Array).size()
			break
	if n >= 0 and n != argc:
		(_st["links_bad"] as Array).append("%s/%d" % [sig, n])
		return false
	if not obj.is_connected(sig, cb):
		obj.connect(sig, cb)
	_links.append([obj, sig, cb])
	(_st["links"] as Array).append(sig)
	return true


## seen1: MatchVersus.visible_since(vp, Schütze) ist der ZEITPUNKT (Time.get_ticks_msec), seit dem der Schütze für den Besitzer des
## Opfers ununterbrochen sichtbar ist (0 = gerade verdeckt) – „angekündigt“, wenn er ≥ SEEN_MS vor diesem Treffer liegt
func _seen1(vp: int, shooter: int) -> Variant:
	if shooter == 0 or vp == 0:
		return false
	if not _vis_ok or _match == null or not is_instance_valid(_match):
		return null
	var since := _i(_match.call("visible_since", vp, shooter), 0)
	if since <= 0:
		return false
	return Time.get_ticks_msec() - since >= SEEN_MS


func _score() -> Dictionary:
	if _match == null or not is_instance_valid(_match) or not _match.has_method("score"):
		return {}
	var sc: Variant = _match.call("score")
	return sc if sc is Dictionary else {}


func _session():
	if _net_ref == null:
		return null
	var net: Variant = _net_ref.get_ref()
	if net == null or not is_instance_valid(net):
		return null
	return net


## Kosten eines Aufrufs (Bild oder Signal) in us_total/us_max; Bilder zählt nur _process
func _cost(us0: int) -> void:
	var us := Time.get_ticks_usec() - us0
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)


## nächster Termin im festen Raster; nach einem Hänger (Termin schon vorbei) neu ab jetzt statt mehrfach nachzuholen
static func _step(at: int, every: int, now: int) -> int:
	var nxt := at + every
	return nxt if nxt > now else now + every


static func _obj(v: Variant) -> Object:
	if v == null or not (v is Object) or not is_instance_valid(v):
		return null
	return v as Object


## Netz-ID einer Figur (oder schon eine Zahl), sonst 0
static func _nid(x: Variant) -> int:
	if typeof(x) == TYPE_INT:
		return int(x)
	if x is Object and is_instance_valid(x):
		var id: Variant = (x as Object).get("net_id")
		if typeof(id) == TYPE_INT:
			return int(id)
	return 0


static func _i(v: Variant, fallback: int) -> int:
	if typeof(v) == TYPE_INT:
		return int(v)
	if typeof(v) == TYPE_FLOAT:
		return int(v)
	if typeof(v) == TYPE_STRING and String(v).is_valid_int():
		return String(v).to_int()
	return fallback


## Wahrheitswert fremder Daten ohne Laufzeitfehler (null, Text → false; Zahl ≠ 0 → true)
static func _b(v: Variant) -> bool:
	if typeof(v) == TYPE_BOOL:
		return v
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return v != 0
	return false


static func _f(v: Variant) -> float:
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		return float(v)
	return 0.0


## JSON-tauglich: Zahlen gerundet (NaN/INF → null), Vektoren als Listen, Figuren als Netz-ID, Rest als Text
static func _plain(v: Variant, depth: int) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return v
		TYPE_STRING_NAME:
			return str(v)
		TYPE_FLOAT:
			var f: float = v
			if is_nan(f) or is_inf(f):
				return null
			return snappedf(f, 0.001)
		TYPE_VECTOR3:
			var p: Vector3 = v
			return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
		TYPE_VECTOR2:
			var q: Vector2 = v
			return [snappedf(q.x, 0.01), snappedf(q.y, 0.01)]
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY:
			return _plain_list(v, depth)
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			return _plain_list(v, depth)
		TYPE_DICTIONARY:
			if depth >= 6:
				return null
			var o := {}
			for k in (v as Dictionary).keys():
				o[str(k)] = _plain((v as Dictionary)[k], depth + 1)
			return o
		TYPE_OBJECT:
			var id := _nid(v)
			return id if id != 0 else null
	return str(v)


static func _plain_list(v: Variant, depth: int) -> Variant:
	if depth >= 6:
		return null
	var out: Array = []
	for x in v:
		out.append(_plain(x, depth + 1))
	return out


## Lage für pos/spawn: im Wagen der Wagen (presence_point), sonst die Füße
static func _pos_of(a) -> Vector3:
	if a.in_vehicle != null and a.has_method("presence_point"):
		return a.presence_point()
	return (a as Node3D).global_position
