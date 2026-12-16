extends Node
## match_onslaught.gd – ONSLAUGHT: ENDLOSE WELLEN, SOLO UND KOOP 1–4. ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md
## 2–7, 10 und S4 (Trupp PARTIE). Knoten „MatchOnslaught“ unter main, BEIDE Rollen: main legt ihn bei GO per load() an (nie preload,
## kein class_name) und ruft setup(main, net). Wörterfrei (kein Netz-/Rollenwort, kein Mensch/CPU): GERECHNET wird dort, wo
## main.combat_rules steht (Host bzw. lokale Sitzung) – dort entstehen der WaveDirector (Kind, per load()) und der Plan (per load()),
## dort wird gezählt, entschieden und gebucht. Beim Mitspieler ist der Knoten SPIEGEL: er hört match_message (o_state/o_ev/o_inv) und
## schickt nur die END-RUN-Stimme hoch (o_end). Regeln nur nach MODUS und SPIELERZAHL der Partie (W7), solo wie online.
##
## ABLAUF (Uhr = aufsummiertes delta, steht in der Pause – nie die Wanduhr als Spieluhr): prep (PREP_S) → wave (Director setzt ein,
## Mittwellen-Kiste nach CRATE_MID_S) → break (BREAK_S bzw. BOSS_BREAK_S vor einer Bosswelle: Kiste bestellt, KEIN Nachfüllen) →
## wave … → over (OVERRUN = kein Agent lebt, oder END RUN = alle nicht gegangenen Menschen wollen es; END_DELAY_S, dann Bild 1:
## Wertung, Buchung je nicht gegangenem Spieler über net_wallets.book VOR over, Director.stop(); Bild 2: mission_runner.net_finish(over)).
## KISTEN: Ort 15–45 m vom Mittel der lebenden Agenten (nicht der letzte, sonst nächstliegender außer dem letzten), Inhalt aus
## OnslaughtPlan.crate_items, Lieferung über main.dropships.deliver mit Auftrags-ID und Fristen (abgelehnt → alle SHUTTLE_RETRY_S neu,
## nach SHUTTLE_FALLBACK_S Rückfall; angenommen ohne Rückruf bis SHUTTLE_DEADLINE_S → Rückfall: Ablage AM Punkt mit Beam der Bake);
## späte/fremde Rückrufe verwirft die ID, nach dem Ende jeder. Ablage = gewöhnliche Fundstücke (weapon_drops.place, Ring 1,2 m),
## Bake (supply_beacon.gd) in beiden Rollen aus o_ev "crate".
## PAKET BTS (2026-11-24), ONS M1: Ablagepunkt nie verdeckt (_crate_spot) – steht ein Haus zwischen Kamera und Beampunkt, liegt die
## Kiste am sichtbarsten Ringpunkt (nächster zum Beampunkt), sonst am Anflugzentrum der Karte; verlegt beamt die Bake selbst.
## MUNITION NUR AUS BEUTE UND KISTEN (Nutzer 2026-11-25: „warum wird nach jeder welle meine waffe nachgeladen, ich muss sammeln was
## meine gegner fallen lassen oder kisten mir geben“): Das Wellenende füllt nichts mehr auf (früher _restock + Toast AMMO RESTOCKED).
## Nachschub gibt es nur aus den Waffen gefallener Gegner (Strg+Klick = nur die Munition) und aus den Kisten (volle Rifle als
## Munitionsquelle, OnslaughtPlan.CRATE_RIFLE). Gilt solo und online gleich (W7).
## WERTUNG aus WaveDirector.unit_died (player 0 = TEAM): Team-Abschüsse, je Spieler, je Art; Mehrfach (MULTI_WINDOW_MS) → Toast nur beim
## Besitzer, ab drei Stimme ons_triple. Rangliste: Abschüsse ↓, Verluste ↑, Spielernummer ↑. NEW BEST: jeder Rechner vergleicht mit
## dem Bestwert, den er bei GO aus dem EIGENEN Profil gelesen hat (Profiles.ons_record).
## PARTIE-KANAL: o_state (bei Änderung + alle STATE_RESYNC_S, ≤ STATE_HZ), o_ev (zuverlässig, je Anlass einmal), o_inv NUR an den
## Besitzer (Inventar seiner Agenten samt Feldern und Zweitstücken, bei Änderung, ≤ 1 Hz) – der Mitspieler gleicht über
## add_to_loadout/remove_from_loadout/move_item/add_spare an. Hoch: o_end.
## SIGNALE für Anzeige/Ansager (beide Rollen; Empfänger, die erst nach GO zuhören, bekommen Ansagen der ersten LISTEN_WAIT_S nach).
## Bewusst KEINE Methoden score, fog_hidden, net_on_event, cheat_end (sonst griffen Versus-Wege in net_hud/Replikation/Konsole).
## Kein print je Bild ([ONS]-Zeilen nur bei GO, Welle, Ende), kein globaler Zufall (eigener RandomNumberGenerator aus START.ons.seed),
## Dictionaries nur mit int-/String-Schlüsseln, `for k in d.keys()`.

signal banner(text: String)                                 # beide Rollen, je Anlass einmal
signal voice(key: String)                                   # beide Rollen, Schlüssel aus Vertrag 7 (match_voice spielt)
signal splash(title: String, sub: String)                   # beide: Wellenbeginn („WAVE 5“, Ansage)
signal toast(text: String)                                  # nur beim Besitzer: DOUBLE/TRIPLE KILL
signal marks(kind: String, points: Array, seconds: float)   # "crate_area" (Ring r CRATE_AREA_M) | "crate" | "straggler"

const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const SupplyBeacon = preload("res://scripts/effects/supply_beacon.gd")
const Config = preload("res://scripts/config.gd")        # PAKET BTS (2026-11-24), ONS M1: Ringe/Kamera/Ebenen der Sichtprobe
const Terrain = preload("res://scripts/world/terrain.gd")  # PAKET BTS (2026-11-24), ONS M1: Bodenhöhe der Ringpunkte

const NODE_NAME := "MatchOnslaught"
const PLAN_PATH := "res://scripts/data/onslaught_plan.gd"         # Trupp WELLEN – nur per load()
const DIRECTOR_PATH := "res://scripts/mission/wave_director.gd"   # Trupp WELLEN – nur per load()
const DIRECTOR_NAME := "WaveDirector"
const SESSION_NAME := "NetSession"                                # Spiegel von net_session.NODE_NAME
const KIND := "onslaught"
const RIFLE := "long_range_rifle"
const SD_TRACK := "res://audio/music/swars_audio_track_04_mq.mp3"  # Spiegel von match_voice.SD_TRACK (Bosswelle)
const WHY_OVERRUN := "OVERRUN"
const WHY_ENDED := "ENDED"
const TXT_OVERRUN := "OVERRUN"
const TXT_ENDED := "RUN ENDED"
const TXT_PAYOUT_WHY := "ONSLAUGHT PAYOUT"
const TXT_PREP := "ONSLAUGHT – WAVE 1 IN %d S"
const TXT_WAVE := "WAVE %d"
const TXT_CLEARED := "WAVE %d CLEARED"
const TXT_SUPPLY := "SUPPLY DROP INBOUND – %s"
const TXT_SUPPLY_BARE := "SUPPLY DROP INBOUND"
const TXT_MARKED := "LAST HOSTILES MARKED"
const TXT_LAST := "LAST AGENT STANDING"
const TXT_DOUBLE := "DOUBLE KILL"
const TXT_TRIPLE := "TRIPLE KILL"
const TXT_VOTE := "P%d WANTS TO END THE RUN (%d/%d)"
const TXT_LEFT := "PLAYER %d LEFT"
const TXT_NODATA := "NO ONSLAUGHT DATA ON THIS MAP"
const PH_PREP := 0
const PH_WAVE := 1
const PH_BREAK := 2
const PH_OVER := 3
const PHASES := ["prep", "wave", "break", "over"]
const KINDS := ["punk", "police", "soldier", "zealot", "priest", "rival_agent", "spider"]
## Regelkarte (Vertrag 1) – Rückfall, falls OnslaughtPlan.rule_lines fehlt
const RULES_FALLBACK := ["HOLD OUT AGAINST ENDLESS WAVES – EVERY KILL COUNTS.",
	"EVERY AGENT STARTS WITH A LONG RANGE RIFLE AND A MEDIKIT.",
	"NO AMMO REFILLS – LOOT FALLEN ENEMIES AND SUPPLY DROPS.",
	"EVERY FIFTH WAVE IS A BOSS WAVE.",
	"IT ENDS WHEN YOUR LAST AGENT FALLS – OR WHEN YOU END THE RUN."]
## Startwerte (Spiegel des Vertrags 2–5): gelesen wird die gleichnamige Konstante von OnslaughtPlan, fehlt sie, gilt dieser Wert
const DEFAULTS := {"PREP_S": 15.0, "BREAK_S": 20.0, "BOSS_BREAK_S": 25.0, "END_DELAY_S": 3.0, "CRATE_MID_S": 90.0,
	"CRATE_MIN_M": 15.0, "CRATE_MAX_M": 45.0, "CRATE_AREA_M": 17.0, "CRATE_LIFE_S": 75.0, "SHUTTLE_RETRY_S": 2.0,
	"SHUTTLE_FALLBACK_S": 10.0, "SHUTTLE_DEADLINE_S": 50.0, "MULTI_WINDOW_MS": 150.0, "STRAGGLER_MARK_S": 5.0,
	"PAY_KILL": 15.0, "PAY_WAVE": 60.0, "PAY_CAP": 2500.0}
const DROP_RING_M := 1.2            # Kisteninhalt auf einem Ring um den Beampunkt
const STATE_HZ := 4.0               # o_state höchstens so oft
const STATE_RESYNC_S := 5.0         # o_state auch ohne Änderung so oft
const TICK_S := 0.5                 # 2-Hz-Prüfung (OVERRUN, LAST AGENT, Verluste, o_inv)
const INV_MIN_S := 1.0              # o_inv je Spieler höchstens so oft
const LISTEN_WAIT_S := 4.0          # so lange warten Ansagen auf ihren ersten Empfänger
const DEFENSIVE := -0.6             # Haltung des Trupps eines gegangenen Spielers (Vertrag 6)
const DEBUG_BREAK_S := 0.5          # debug_set_wave: so kurze Pause
## PAKET BTS (2026-11-24), ONS M1 (PRUEFUNG M1: Kiste 1,4 m hinter der Kantine bzw. am Frachtbüro, von der Kamera aus verdeckt,
## der Aufheb-Klick traf das Dach) – Sichtprobe des Ablagepunkts, siehe _crate_spot
const VIEW_EYE_Y := 0.5             # Sichtstrahlen beginnen so hoch über dem Punkt (Kistenmitte)
const VIEW_SIDE_M := 1.0            # zwei weitere Strahlen so weit quer zur Blickrichtung (Ring der Fundstücke 1,2 m)
const VIEW_RAY_M := 40.0            # Strahllänge ohne Kamera (Startzoom 36 m); sonst der Zoom der Kamera
const VIEW_SAME_DOT := 0.94         # cos 20°: liegen laufende Kamera und Startkamera so nah beieinander, zählt eine Richtung
const CRATE_SNAP_M := 2.5           # Spiegel von dropship.PAD_SNAP: weiter darf closest_point einen Ringpunkt nicht schieben

var _main: Node = null
var _net_ref: WeakRef = null
var _calc := false                  # hier wird gerechnet (main.combat_rules steht)
var _start: Dictionary = {}
var _map_key := ""
var _title := ""
var _players: Array = []            # Spielernummern aus START, aufsteigend (fest für die Partie)
var _pn := 1                        # Spielerzahl p (1–4) – Regel nach SPIELERZAHL
var _local := 1
var _plan: Script = null
var _consts: Dictionary = {}
var _dir: Node = null
var _sites: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _seed := 0
var _has_data := true
var _clock := 0.0                   # Partieuhr (s), aufsummiertes delta
var _phase := PH_PREP
var _phase_end := 0.0
var _wave := 0                      # laufende bzw. zuletzt begonnene Welle (0 = noch keine)
var _next_wave := 1
var _cleared := 0
var _boss := false
var _wave_t0 := 0.0
var _mid_done := false
var _straggle_said := false
var _last_said := false
var _seen_alive := false
var _debug_fast := false
var _tk := 0                        # Team-Abschüsse (jeder Abschuss, auch TEAM)
var _kills := {}                    # Spieler -> eigene Abschüsse
var _losses := {}                   # Spieler -> verlorene Agenten
var _alive_of := {}                 # Spieler -> lebende Agenten
var _start_n := {}                  # Spieler -> Agenten beim ersten Takt
var _left := {}                     # Spieler -> true: gegangen
var _by_kind := {}
var _multi := {}                    # Instanz-ID des Schützen -> {"n", "t" (ms Partieuhr), "p"}
var _votes := {}                    # Spieler -> true: END RUN gewählt
var _voted := false                 # der lokale Spieler hat END RUN gewählt
var _ev_have := 0
var _ev_need := 1
var _why := ""
var _over_at := 0.0
var _end_time := 0.0
var _cheats := false
var _new_best := false
var _fin_step := 0
var _over: Dictionary = {}
var _best: Dictionary = {}          # Bestwert dieser Karte und Spielerzahl aus dem EIGENEN Profil bei GO
# Kisten
var _crate_seq := 0
var _crate_open: Dictionary = {}    # offener Auftrag {"id", "point", "site", "items", "label", "t0", "acc", "acc_t", "try_t"}
var _crate_owed: Array = []         # fällige Aufträge (boss), solange einer offen ist
var _crate_last_site := ""
var _crate_until := {}              # Kisten-ID -> Partieuhr, bis zu der die Bake steht (gerechnet)
var _cr: Dictionary = {}            # angezeigte Kiste {"id", "x", "y", "z", "a" (1 Bereich, 0 Beampunkt), "label", "s", "at"}
var _beacons := {}                  # Kisten-ID -> Bake
# Takte und Abgleich
var _next_tick := 0.0
var _next_state := 0.0
var _state_hash := 0
var _state_sent := -100.0
var _inv_hash := {}                 # Spieler -> Hash des zuletzt geschickten o_inv
var _inv_sent := {}                 # Spieler -> Partieuhr
var _rx_nx := 0.0                   # Mitspieler: Restzeit der Phase laut o_state
var _rx_at := 0.0
var _rx_lf := 0
var _rx_al := 0
var _tgt_frame := -1
var _tgt: Array = []
var _outbox: Array = []             # [Signalname, Argumente] – wartet auf den ersten Empfänger
var _up_connected := false
var _left_connected := false
var _msg_connected := false
var _st := {"frames": 0, "us_total": 0, "us_max": 0, "ev_sent": 0, "ev_applied": 0, "state_sent": 0, "state_rx": 0,
	"inv_sent": 0, "inv_rx": 0, "inv_direct": 0, "crates": 0, "crate_retries": 0, "crate_fallbacks": 0, "crate_late": 0,
	"multi": 0, "outbox_dropped": 0, "votes": 0,
	"crate_moved": 0}   # PAKET BTS (2026-11-24), ONS M1: Kisten, die nicht am verdeckten Beampunkt liegen blieben


func _init() -> void:
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_PAUSABLE   # Pause (lokale Sitzung) hält Uhr und Ablauf an


## main bei GO (beide Rollen): START lesen, Bestwert aus dem eigenen Profil; wo gerechnet wird Plan, Orte, Director, Zufall aus
## START.ons.seed und die Hörer der Sitzung (match_up, player_left); beim Mitspieler nur match_message.
func setup(main: Node, net) -> void:
	_main = main
	_net_ref = weakref(net) if net != null and is_instance_valid(net) else null
	_calc = main.get("combat_rules") != null
	var sv: Variant = main.get("net_start")
	_start = (sv as Dictionary).duplicate(true) if sv is Dictionary else {}
	_map_key = str(_start.get("mission_key", "")).strip_edges()
	var mv: Variant = main.get("mission")
	var mission: Dictionary = mv if mv is Dictionary else {}
	_title = str(mission.get("title", "")).strip_edges().to_upper()
	if _title == "":
		_title = _map_key.to_upper()
	_read_players()
	_local = _local_of(net)
	_best = Profiles.ons_record(Profiles.active(), _map_key, _pn)
	_plan = _plan_script()
	_consts = _plan.get_script_constant_map() if _plan != null else {}
	for k: String in KINDS:
		_by_kind[k] = 0
	for p in _players:
		_kills[p] = 0
		_losses[p] = 0
		_alive_of[p] = 0
	_ev_need = _players.size()
	_phase = PH_PREP
	_phase_end = _c("PREP_S")
	if _calc:
		_setup_calc(main, net, mission)
	elif net != null and is_instance_valid(net) and (net as Object).has_signal("match_message"):
		(net as Object).connect("match_message", _on_match_message)
		_msg_connected = true
	print("[ONS] GO %s: Karte %s (%s), %d Spieler %s, lokal P%d, Saat %d%s, Bestwert %s" % ["rechnet" if _calc else "Spiegel",
		_map_key, _title, _pn, str(_players), _local, _seed, "" if _has_data else " – OHNE ONSLAUGHT-DATEN",
		str(_best) if not _best.is_empty() else "keiner"])


func _setup_calc(main: Node, net, mission: Dictionary) -> void:
	_seed = _seed_of()
	_rng.seed = _seed
	if _plan != null and _script_has(_plan, "sites_of"):
		var s: Variant = _plan.call("sites_of", mission)
		_sites = s if s is Dictionary else {}
	_has_data = not _sites.is_empty() and _plan != null and _script_has(_plan, "wave")
	if _has_data:
		var ds: Variant = load(DIRECTOR_PATH) if ResourceLoader.exists(DIRECTOR_PATH) else null
		if ds is Script and (ds as Script).can_instantiate():
			_dir = (ds as Script).new()
			_dir.name = DIRECTOR_NAME
			add_child(_dir)
			if _dir.has_method("setup"):
				_dir.call("setup", main, _sites, _seed, _targets)
			for pair: Array in [["wave_cleared", _on_wave_cleared], ["unit_died", _on_unit_died], ["stragglers", _on_stragglers]]:
				if _dir.has_signal(pair[0]) and not _dir.is_connected(pair[0], pair[1]):
					_dir.connect(pair[0], pair[1])
		else:
			push_warning("ONSLAUGHT: %s fehlt oder lädt nicht – keine Wellen" % DIRECTOR_PATH)
			_has_data = false
	if net != null and is_instance_valid(net):
		if (net as Object).has_signal("match_up") and not (net as Object).is_connected("match_up", _on_match_up):
			(net as Object).connect("match_up", _on_match_up)
			_up_connected = true
		if (net as Object).has_signal("player_left") and not (net as Object).is_connected("player_left", _on_player_left):
			(net as Object).connect("player_left", _on_player_left)
			_left_connected = true
	_tick2()
	if _has_data:
		_ev({"e": "go", "s": _c("PREP_S")})
	else:
		_ev({"e": "nodata"})
		print("[ONS] %s – Karte %s: %s" % [TXT_NODATA, _map_key, "OnslaughtPlan fehlt" if _plan == null else
			"mp.onslaught fehlt/kaputt oder WaveDirector fehlt"])
	_send_state(true)


func _exit_tree() -> void:
	var net = _session()
	if net == null:
		return
	if _msg_connected and (net as Object).is_connected("match_message", _on_match_message):
		(net as Object).disconnect("match_message", _on_match_message)
	if _up_connected and (net as Object).is_connected("match_up", _on_match_up):
		(net as Object).disconnect("match_up", _on_match_up)
	if _left_connected and (net as Object).is_connected("player_left", _on_player_left):
		(net as Object).disconnect("player_left", _on_player_left)


# ==============================================================================
#  SCHNITTSTELLE (Vertrag S4)
# ==============================================================================

## Wertung für Anzeige und Ansager (beide Rollen; beim Mitspieler aus o_state). players-Schlüssel sind Text ("<p>").
func ons_score() -> Dictionary:
	var players := {}
	for p in _players:
		players[str(p)] = {"kills": int(_kills.get(p, 0)), "losses": int(_losses.get(p, 0)), "alive": int(_alive_of.get(p, 0)),
			"left": _left.has(p)}
	var best := {}
	if not _best.is_empty():
		best = {"kills": int(_best.get("kills", 0)), "wave": int(_best.get("wave", 0))}
	return {"mode": KIND, "wave": _wave, "phase": PHASES[clampi(_phase, 0, PHASES.size() - 1)], "boss": _boss,
		"next_in": snappedf(_next_in(), 0.1), "left": _enemies_left(), "alive": _enemies_alive(), "kills": _tk,
		"players": players, "crate": _crate_view(), "best": best, "solo": _players.size() <= 1,
		"end_votes": {"have": _have_votes(), "need": _need_votes()}, "voted": _voted, "new_best": _new_best,
		"cleared": _cleared, "data": _has_data, "local": _local}


## END RUN des lokalen Spielers (Pausenmenü, beide Rollen): wo gerechnet wird, zählt die Stimme sofort; der Mitspieler schickt o_end
## hoch. Regel (solo wie online): der Lauf endet, sobald ALLE nicht gegangenen Menschen END RUN gewählt haben.
func request_end() -> void:
	if _phase == PH_OVER:
		return
	if _calc:
		_vote(_local)
		return
	if _voted:
		return
	_voted = true
	var net = _session()
	if net != null and (net as Object).has_method("send_match_up"):
		(net as Object).call("send_match_up", {"k": "o_end"})


## Regelkarte (Ladebild, Lobby): die fünf Sätze aus OnslaughtPlan.rule_lines(), sonst der Rückfall – statisch, per load()
static func rule_lines(_start_d: Dictionary) -> Array:
	var plan := _plan_script()
	if plan != null and _script_has(plan, "rule_lines"):
		var rl: Variant = plan.call("rule_lines")
		if rl is Array and not (rl as Array).is_empty():
			return (rl as Array).duplicate()
	return RULES_FALLBACK.duplicate()


## Kosten und Zähler (Prüfstand): us_total/us_max/frames, Kisten, Abgleich, dazu der Director unter "dir"
func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_mean"] = snappedf(float(_st["us_total"]) / maxf(1.0, float(_st["frames"])), 0.1)
	out["phase"] = PHASES[clampi(_phase, 0, PHASES.size() - 1)]
	out["wave"] = _wave
	out["cleared"] = _cleared
	out["team_kills"] = _tk
	out["clock"] = snappedf(_clock, 0.1)
	out["beacons"] = SupplyBeacon.totals()
	if _dir_has("stats"):
		var ds: Variant = _dir.call("stats")
		if ds is Dictionary:
			out["dir"] = (ds as Dictionary).duplicate(true)
	return out


## Prüfstand: Partieuhr vorstellen (prep/break enden früher, Kisten-Fristen laufen ab) – nur wo gerechnet wird
func debug_skip(seconds: float) -> void:
	if not _calc or seconds <= 0.0:
		return
	_clock += seconds
	_next_tick = minf(_next_tick, _clock)
	_next_state = minf(_next_state, _clock)


## Prüfstand: die nächste Welle ist n (läuft eine, wird sie geleert; die Pause davor ist kurz)
func debug_set_wave(n: int) -> void:
	if not _calc or not _has_data or _phase == PH_OVER:
		return
	_next_wave = maxi(1, n)
	_debug_fast = true
	if _phase == PH_WAVE:
		debug_kill_wave()
	else:
		_phase_end = _clock


## Prüfstand: alle lebenden Wellenfiguren sterben (WaveDirector.debug_kill_all, ohne Schützen = TEAM); Rückgabe Zahl
func debug_kill_wave() -> int:
	if not _calc or not _dir_has("debug_kill_all"):
		return 0
	return int(_dir.call("debug_kill_all", null))


## Prüfstand: sofort OVERRUN entscheiden
func debug_overrun() -> void:
	if _calc:
		_decide(WHY_OVERRUN)


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_clock += delta
	if not _outbox.is_empty():
		_flush_outbox()
	if _calc:
		_calc_step()
	var us := Time.get_ticks_usec() - t0
	_st["frames"] += 1
	_st["us_total"] += us
	if us > int(_st["us_max"]):
		_st["us_max"] = us


func _calc_step() -> void:
	match _phase:
		PH_PREP, PH_BREAK:
			if _has_data and _clock >= _phase_end:
				_start_wave(_next_wave)
		PH_WAVE:
			if not _mid_done and _clock - _wave_t0 >= _c("CRATE_MID_S"):
				_mid_done = true
				_order_crate(false)
		PH_OVER:
			if _fin_step == 0 and _clock - _over_at >= _c("END_DELAY_S"):
				_settle()
			elif _fin_step == 1:
				_fin_step = 2
				_hand_over()
			return
	_crate_step()
	if not _multi.is_empty():
		_multi_step()
	if _clock >= _next_tick:
		_next_tick = _clock + TICK_S
		_tick2()
		if _phase != PH_OVER:
			_inv_step()
	if _clock >= _next_state:
		_next_state = _clock + 1.0 / STATE_HZ
		_send_state(false)


# ==============================================================================
#  WELLEN (gerechnet)
# ==============================================================================

func _start_wave(n: int) -> void:
	var info := _plan_wave(n)
	if info.is_empty() or _dir == null or not is_instance_valid(_dir):
		_has_data = false
		push_warning("ONSLAUGHT: Welle %d ohne Plan oder Director – keine Wellen mehr" % n)
		return
	if _dir.has_method("start_wave"):
		_dir.call("start_wave", info)
	# Director ohne Einsatzmöglichkeit (kein crowd, keine Tore): die Welle liefe nie leer – dann wie „keine Daten“ (Banner einmal)
	if _dir_has("active") and not bool(_dir.call("active")):
		_has_data = false
		_ev({"e": "nodata"})
		print("[ONS] %s – WaveDirector setzt nichts ein (Welle %d)" % [TXT_NODATA, n])
		return
	_wave = n
	_next_wave = n + 1
	_boss = info.get("boss") == true
	_phase = PH_WAVE
	_wave_t0 = _clock
	_mid_done = false
	_straggle_said = false
	_debug_fast = false
	var label := str(info.get("label", ""))
	var key := str(info.get("voice", ""))
	if key == "":
		key = _voice_of(info)
	_ev({"e": "wave", "n": n, "boss": _boss, "label": label, "v": key})
	# Gruppen druckt der Director (eine Zeile je Welle); hier nur Stufe, Ansage und Partiestand
	print("[ONS] Welle %d%s · Stufe %d · Ansage %s · %.1f s · %d Abschüsse" % [n, " BOSS" if _boss else "", int(info.get("tier", 0)),
		key, _clock, _tk])


func _on_wave_cleared(n: int, _info: Dictionary) -> void:
	if _phase != PH_WAVE:
		return
	_cleared += 1
	var nxt := maxi(_next_wave, 1)
	var ninfo := _plan_wave(nxt)
	var brk := _c("BOSS_BREAK_S") if ninfo.get("boss") == true else _c("BREAK_S")
	if _debug_fast:
		brk = DEBUG_BREAK_S
	var was_boss := _boss
	_phase = PH_BREAK
	_phase_end = _clock + brk
	_boss = false
	_ev({"e": "clear", "n": n, "nb": ninfo.get("boss") == true})
	_order_crate(was_boss)
	print("[ONS] Welle %d geschafft (%d) nach %.1f s · %d Abschüsse · Pause %.1f s bis Welle %d" % [n, _cleared,
		_clock - _wave_t0, _tk, brk, nxt])


## Abschuss einer Wellenfigur (Director, call_deferred): Team-Abschüsse, je Spieler, je Art, Mehrfach – nach der Entscheidung nichts mehr
func _on_unit_died(d: Dictionary) -> void:
	if _phase == PH_OVER:
		return
	var p := int(d.get("player", 0))
	var kind := str(d.get("kind", d.get("role", "")))
	_tk += 1
	if p >= 1:
		_kills[p] = int(_kills.get(p, 0)) + 1
	if kind != "":
		_by_kind[kind] = int(_by_kind.get(kind, 0)) + 1
	var sh: Variant = d.get("shooter")
	if p >= 1 and sh is Object and is_instance_valid(sh):
		var key := (sh as Object).get_instance_id()
		var now_ms := int(_clock * 1000.0)
		var m: Dictionary = _multi.get(key, {})
		if not m.is_empty() and now_ms - int(m.get("t", 0)) <= int(_c("MULTI_WINDOW_MS")):
			m["n"] = int(m.get("n", 1)) + 1
		else:
			m = {"n": 1, "p": p}
		m["t"] = now_ms
		_multi[key] = m


## Nachzügler (Director alle STRAGGLER_MARK_S): Marken an alle, beim ersten Mal je Welle Banner + Stimme
func _on_stragglers(points: Array) -> void:
	if _phase != PH_WAVE:
		return
	var pts: Array = []
	for v: Variant in points:
		if v is Vector3:
			pts.append([snappedf((v as Vector3).x, 0.1), snappedf((v as Vector3).y, 0.1), snappedf((v as Vector3).z, 0.1)])
	if pts.is_empty():
		return
	var first := not _straggle_said
	_straggle_said = true
	_ev({"e": "marks", "kind": "straggler", "pts": pts, "s": _c("STRAGGLER_MARK_S"), "first": first})


## Mehrfach-Abschüsse: ist das Fenster eines Schützen zu, EIN Toast beim Besitzer (2 = DOUBLE, ab 3 = TRIPLE + Stimme)
func _multi_step() -> void:
	var now_ms := int(_clock * 1000.0)
	var win := int(_c("MULTI_WINDOW_MS"))
	for key in _multi.keys():
		var m: Dictionary = _multi[key]
		if now_ms - int(m.get("t", 0)) <= win:
			continue
		_multi.erase(key)
		var n := int(m.get("n", 1))
		if n < 2:
			continue
		_st["multi"] += 1
		var p := int(m.get("p", 0))
		var d := {"k": "o_ev", "e": "multi", "p": p, "n": mini(n, 3)}
		if p == _local:
			_apply_ev(d)
		elif _send(p, d):
			_st["ev_sent"] += 1


## Lebende Ziele für den Director (alle Agenten aller Trupps) – je Bild einmal gebaut
func _targets() -> Array:
	var frame := Engine.get_process_frames()
	if frame == _tgt_frame:
		return _tgt
	_tgt_frame = frame
	_tgt = []
	for a in Squads.all_agents():
		if _alive_agent(a):
			_tgt.append(a)
	return _tgt


# ==============================================================================
#  2-HZ-PRÜFUNG, ENDE, END RUN, ABGANG (gerechnet)
# ==============================================================================

func _tick2() -> void:
	var total := 0
	var alive_of := {}
	for sq in Squads.squads():
		if sq == null or not is_instance_valid(sq):
			continue
		var p := int(sq.get("player"))
		var list: Variant = sq.get("agents")
		var n := 0
		if list is Array:
			for a in (list as Array):
				if _alive_agent(a):
					n += 1
			if not _start_n.has(p):
				_start_n[p] = (list as Array).size()
		alive_of[p] = int(alive_of.get(p, 0)) + n
		total += n
	for p in _players:
		var al := int(alive_of.get(p, 0))
		_alive_of[p] = al
		_losses[p] = maxi(int(_losses.get(p, 0)), int(_start_n.get(p, al)) - al)
	if total > 0:
		_seen_alive = true
	if _phase == PH_OVER or not _seen_alive:
		return
	if total == 0:
		_decide(WHY_OVERRUN)
	elif total == 1 and not _last_said and _start_total() > 1:
		_last_said = true
		_ev({"e": "last"})


func _start_total() -> int:
	var n := 0
	for p in _start_n.keys():
		n += int(_start_n[p])
	return n


## Eine Stimme für END RUN (gerechnet): alle nicht gegangenen Menschen → Ende „ENDED“; sonst Banner an alle
func _vote(p: int) -> void:
	if _phase == PH_OVER or not _players.has(p) or _left.has(p):
		return
	if p == _local:
		_voted = true
	if _votes.has(p):
		return
	_votes[p] = true
	_st["votes"] += 1
	if _have_votes() >= _need_votes():
		_decide(WHY_ENDED)
		return
	_ev({"e": "end_vote", "p": p, "have": _have_votes(), "need": _need_votes()})


func _need_votes() -> int:
	if not _calc:
		return _ev_need
	var n := 0
	for p in _players:
		if not _left.has(p):
			n += 1
	return maxi(n, 1)


func _have_votes() -> int:
	if not _calc:
		return _ev_have
	var n := 0
	for p in _votes.keys():
		if not _left.has(int(p)):
			n += 1
	return n


## Gerechnet: END RUN des Mitspielers (o_end)
func _on_match_up(player: int, d: Dictionary) -> void:
	if str(d.get("k", "")) == "o_end":
		_vote(player)


## Gerechnet: ein Spieler ging – sein Trupp bleibt und wehrt sich nur noch (DEFENSIVE), zählt weiter mit, Zeile LEFT, keine
## Auszahlung; seine END-RUN-Stimme wird nicht mehr gebraucht (die übrigen können dann schon genügen). Banner zeigt main beim Host,
## die Mitspieler bekommen o_ev "left".
func _on_player_left(player: int, _reason: String) -> void:
	if not _players.has(player) or _left.has(player):
		return
	_left[player] = true
	_votes.erase(player)
	var sq = Squads.squad_of_player(player)
	if sq != null and is_instance_valid(sq):
		var list: Variant = sq.get("agents")
		if list is Array:
			for a in (list as Array):
				if a != null and is_instance_valid(a):
					a.set("stance", DEFENSIVE)
	if _send(0, {"k": "o_ev", "e": "left", "p": player}):
		_st["ev_sent"] += 1
	if _phase != PH_OVER and not _votes.is_empty() and _have_votes() >= _need_votes():
		_decide(WHY_ENDED)


## Entscheidung (OVERRUN / ENDED): Wertung eingefroren, Director aus, offene Kistenaufträge verfallen, Ansage an alle; nach
## END_DELAY_S folgt _settle (Bild 1) und _hand_over (Bild 2)
func _decide(why: String) -> void:
	if _phase == PH_OVER:
		return
	_phase = PH_OVER
	_why = why
	_over_at = _clock
	_end_time = _clock
	_cheats = _main != null and is_instance_valid(_main) and _main.get("cheats_used") == true
	if _dir_has("stop"):
		_dir.call("stop")
	if not _crate_open.is_empty():
		_crate_open = {}
		if _dir_has("set_crate_hold"):
			_dir.call("set_crate_hold", false)
	_crate_owed.clear()
	_multi.clear()
	_ev({"e": "over", "why": why, "ch": _cheats, "tk": _tk, "w": _wave})
	_send_state(true)


## Bild 1 der Abrechnung: Rangliste, Auszahlung (OnslaughtPlan.payout; Gegangene und Cheats 0), EINE Buchung "onslaught" je nicht
## gegangenem Spieler mit Kasse (net_wallets.book, VOR over), over nach S4, Director.stop()
func _settle() -> void:
	_fin_step = 1
	var order := _ranking()
	var rows: Array = []
	var pays := {}
	for i in order.size():
		var p := int(order[i])
		var gone := _left.has(p)
		var pay := 0 if gone or _cheats else _payout(int(_kills.get(p, 0)), _cleared)
		pays[p] = pay
		rows.append([p, "P%d" % p, int(_kills.get(p, 0)), int(_losses.get(p, 0)), pay, i + 1, gone])
	var wallets: Variant = _main.get("net_wallets") if _main != null and is_instance_valid(_main) else null
	var booked := 0
	if not _cheats and wallets != null and is_instance_valid(wallets) and (wallets as Object).has_method("book"):
		for p in _players:
			if _left.has(p) or not _has_wallet(int(p)):
				continue
			var b := {"k": KIND, "map": _map_key, "players": _pn, "team_kills": _tk, "kills": int(_kills.get(p, 0)),
				"losses": int(_losses.get(p, 0)), "wave": _wave, "cleared": _cleared, "earn": int(pays.get(p, 0)),
				"earn_why": TXT_PAYOUT_WHY, "cheats": false}
			(wallets as Object).call("book", int(p), b)
			booked += 1
	var by_kind := {}
	for k: String in KINDS:
		by_kind[k] = int(_by_kind.get(k, 0))
	_over = {"kind": KIND, "won": false, "why": _why, "text": TXT_OVERRUN if _why == WHY_OVERRUN else TXT_ENDED,
		"time": snappedf(_end_time, 0.1), "map": _map_key, "title": _title, "players": _pn, "wave": _wave, "cleared": _cleared,
		"team_kills": _tk, "by_kind": by_kind, "rows": rows, "cheats": _cheats}
	if _dir_has("stop"):
		_dir.call("stop")
	print("[ONS] Ende %s: Welle %d (%d geschafft), %d Abschüsse, %.1f s, Rangliste %s, %d Buchungen%s" % [_why, _wave, _cleared,
		_tk, _end_time, str(rows), booked, " (CHEATS – keine Wertung)" if _cheats else ""])


## Bild 2: over über den Runner (Endschirm, an alle, RESULTS), sonst selbst an alle + match_over
func _hand_over() -> void:
	var runner: Variant = _main.get("mission_runner") if _main != null and is_instance_valid(_main) else null
	if runner != null and is_instance_valid(runner) and (runner as Object).has_method("net_finish"):
		(runner as Object).call("net_finish", _over.duplicate(true))
		return
	var o := _over.duplicate(true)
	o["k"] = "over"
	_send(0, o)
	var net = _session()
	if net != null and (net as Object).has_method("match_over"):
		(net as Object).call("match_over")


## Rangliste: Abschüsse ↓, verlorene Agenten ↑, Spielernummer ↑
func _ranking() -> Array:
	var keys: Array = []
	for p in _players:
		keys.append([-int(_kills.get(p, 0)), int(_losses.get(p, 0)), int(p)])
	keys.sort_custom(func(x: Array, y: Array) -> bool:
		for i in 3:
			if int(x[i]) != int(y[i]):
				return int(x[i]) < int(y[i])
		return false)
	var out: Array = []
	for k: Variant in keys:
		out.append(int((k as Array)[2]))
	return out


## Hat Spieler p eine Kasse? Lokaler Spieler immer, sonst ein Eintrag in net.wallets (wie MatchVersus)
func _has_wallet(p: int) -> bool:
	if p == _local:
		return true
	var net = _session()
	if net == null:
		return false
	var w: Variant = (net as Object).get("wallets")
	return w is Dictionary and ((w as Dictionary).has(p) or (w as Dictionary).has(str(p)))


func _payout(own: int, cleared: int) -> int:
	if _plan != null and _script_has(_plan, "payout"):
		return maxi(0, int(_plan.call("payout", own, cleared)))
	return mini(int(_c("PAY_CAP")), int(_c("PAY_KILL")) * own + int(_c("PAY_WAVE")) * cleared)


# ==============================================================================
#  NACHSCHUB-KISTEN (gerechnet; Bake in beiden Rollen aus o_ev)
# ==============================================================================

func _order_crate(boss: bool) -> void:
	if _phase == PH_OVER or not _has_data:
		return
	if not _crate_open.is_empty():
		_crate_owed.append(boss)
		return
	var site := _pick_crate_site()
	if site.is_empty():
		return
	var point := _v3(site.get("pos"))
	var items := _crate_items(boss)
	var label := _crate_label(items)
	_crate_seq += 1
	_st["crates"] += 1
	_crate_open = {"id": _crate_seq, "point": point, "site": str(site.get("id", "")), "items": items, "label": label,
		"t0": _clock, "acc": false, "acc_t": 0.0, "try_t": _clock}
	_crate_last_site = str(site.get("id", ""))
	if _dir_has("set_crate_hold"):
		_dir.call("set_crate_hold", true)
	_ev({"e": "crate", "a": 1, "id": _crate_seq, "x": point.x, "y": point.y, "z": point.z, "label": label,
		"s": _c("SHUTTLE_DEADLINE_S")})
	_try_deliver()


## Ort: Kistenpunkte CRATE_MIN_M–CRATE_MAX_M vom Mittel der lebenden Agenten, nicht der letzte, Zufall aus dem Partie-RNG; passt keiner:
## der nächstliegende außer dem letzten (nur ein Punkt: dieser)
func _pick_crate_site() -> Dictionary:
	var raw: Variant = _sites.get("crates")
	var list: Array = raw if raw is Array else []
	if list.is_empty():
		return {}
	var center := _agents_center()
	var lo := _c("CRATE_MIN_M")
	var hi := _c("CRATE_MAX_M")
	var ok: Array = []
	var best: Dictionary = {}
	var best_d := INF
	for s: Variant in list:
		if not (s is Dictionary):
			continue
		var sd: Dictionary = s
		if list.size() > 1 and str(sd.get("id", "")) == _crate_last_site:
			continue
		var pos := _v3(sd.get("pos"))
		var dist := Vector2(pos.x - center.x, pos.z - center.z).length()
		if dist >= lo and dist <= hi:
			ok.append(sd)
		if dist < best_d:
			best_d = dist
			best = sd
	if not ok.is_empty():
		return ok[_rng.randi_range(0, ok.size() - 1)]
	return best


func _agents_center() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for a in _targets():
		sum += (a as Node3D).global_position
		n += 1
	if n > 0:
		return sum / float(n)
	return _v3(_sites.get("rally"))


func _crate_items(boss: bool) -> Array:
	var out: Array = []
	if _plan != null and _script_has(_plan, "crate_items"):
		var got: Variant = _plan.call("crate_items", _cleared, _pn, boss, _rng)
		if got is Array:
			for e: Variant in (got as Array):
				if e is Array and (e as Array).size() >= 2 and str((e as Array)[0]) != "":
					out.append([str((e as Array)[0]), int((e as Array)[1])])
	if out.is_empty():
		for i in 1 + _pn:
			out.append(["medikit", 1])
		out.append([RIFLE, -1])
	return out


func _crate_label(items: Array) -> String:
	if _plan != null and _script_has(_plan, "crate_label"):
		return str(_plan.call("crate_label", items))
	return "SUPPLIES"


func _try_deliver() -> void:
	if _crate_open.is_empty():
		return
	_crate_open["try_t"] = _clock
	var ds: Variant = _main.get("dropships") if _main != null and is_instance_valid(_main) else null
	if ds == null or not is_instance_valid(ds) or not (ds as Object).has_method("deliver"):
		return
	var id := int(_crate_open.get("id", 0))
	var ok := bool((ds as Object).call("deliver", _crate_open.get("point", Vector3.ZERO), _on_crate_arrival.bind(id)))
	if ok:
		_crate_open["acc"] = true
		_crate_open["acc_t"] = _clock
	else:
		_st["crate_retries"] += 1


## Fristen des offenen Auftrags und abgelaufene Baken
func _crate_step() -> void:
	if not _crate_open.is_empty():
		if _crate_open.get("acc") == true:
			if _clock - float(_crate_open.get("acc_t", 0.0)) >= _c("SHUTTLE_DEADLINE_S"):
				_crate_fallback()
		elif _clock - float(_crate_open.get("t0", 0.0)) >= _c("SHUTTLE_FALLBACK_S"):
			_crate_fallback()
		elif _clock - float(_crate_open.get("try_t", 0.0)) >= _c("SHUTTLE_RETRY_S"):
			_try_deliver()
	if not _crate_until.is_empty():
		for id in _crate_until.keys():
			if _clock >= float(_crate_until[id]):
				_crate_until.erase(id)
				_ev({"e": "crate_gone", "id": int(id)})


## Rückruf des Shuttles (Beampunkt): nur der offene Auftrag mit DIESER ID und nur vor dem Ende
func _on_crate_arrival(spot: Vector3, id: int) -> void:
	if _phase == PH_OVER or _crate_open.is_empty() or int(_crate_open.get("id", -1)) != id:
		_st["crate_late"] += 1
		return
	# PAKET BTS (2026-11-24), ONS M1: liegt der Beampunkt hinter einem Haus, kommt die Kiste an einen sichtbaren Ringpunkt bzw. ans
	# Anflugzentrum – dort beamt die Bake selbst (wie der Rückfall), damit sie nicht einfach auftaucht
	var at := _crate_spot(spot, _v3(_crate_open.get("point")))
	if at != spot:
		_st["crate_moved"] += 1
	_crate_land(at, at != spot)


func _crate_fallback() -> void:
	_st["crate_fallbacks"] += 1
	var center := _v3(_crate_open.get("point"))
	var at := _crate_spot(center, center)   # PAKET BTS (2026-11-24), ONS M1: auch ohne Shuttle nie hinter ein Haus
	if at != center:
		_st["crate_moved"] += 1
	_crate_land(at, true)


## Kiste steht: Inhalt als gewöhnliche Fundstücke auf einem Ring um spot, Bake/Marke an alle (o_ev), nächster fälliger Auftrag
func _crate_land(spot: Vector3, beamed: bool) -> void:
	var o := _crate_open
	_crate_open = {}
	if _dir_has("set_crate_hold"):
		_dir.call("set_crate_hold", false)
	var items: Array = o.get("items", [])
	var wd: Variant = _main.get("weapon_drops") if _main != null and is_instance_valid(_main) else null
	if wd != null and is_instance_valid(wd) and (wd as Object).has_method("place"):
		var n := items.size()
		for i in n:
			var it: Array = items[i]
			var ang := TAU * float(i) / float(maxi(n, 1)) + 0.4
			(wd as Object).call("place", str(it[0]), spot + Vector3(cos(ang) * DROP_RING_M, 0.0, sin(ang) * DROP_RING_M), int(it[1]))
	var life := _c("CRATE_LIFE_S")
	var id := int(o.get("id", 0))
	_crate_until[id] = _clock + life
	_ev({"e": "crate", "a": 0, "id": id, "x": spot.x, "y": spot.y, "z": spot.z, "label": str(o.get("label", "")), "beam": beamed,
		"s": life})
	if not _crate_owed.is_empty():
		_order_crate(bool(_crate_owed.pop_front()))


## PAKET BTS (2026-11-24), ONS M1 – SICHTBARE ABLAGE. Den Beampunkt wählt der Shuttle selbst (dropship._find_spot: erster freier Punkt
## auf den Ringen SHUTTLE_PAD_RADII um das Anflugzentrum, ab Zufallswinkel); ob ein Haus zwischen Kamera und Punkt steht, prüft er
## nicht. Hier wird nachgeprüft (gerechnet, einmal je Kiste; das Ergebnis geht wie bisher mit o_ev "crate" an alle):
##   Wertung eines Punkts = Summe der Gewichte der Blickrichtungen, aus denen er frei ist (_view_dirs: laufende Kamera 2,
##   Startkamera 1; liegen beide gleich oder fehlt die Kamera, eine Richtung mit 3).
##   1. Voll frei → der Beampunkt bleibt (Normalfall, nichts ändert sich).
##   2. Sonst die Ringpunkte des Shuttles (dieselben Ringe, 12 Richtungen ab 0°), nach Abstand zum Beampunkt – eingerastet wie beim
##      Shuttle (closest_point ≤ CRATE_SNAP_M, Gehweg/Zebra). Der erste, der besser ist, gilt; voll frei beendet die Suche.
##   3. Ist keiner voll frei, das geprüfte Anflugzentrum (Kistenpunkt der Karte), wenn es besser ist.
##   4. Ist nichts besser als der Beampunkt, bleibt er.
## Kosten: Normalfall 2–6 Strahlen; sonst je Ringpunkt erst die Strahlen am Wunschpunkt (im Haus: sofort verworfen), Einrasten nur
## für Punkte, die besser wären – höchstens 36 Ringpunkte. Kein Zufall, kein Netzwort.
func _crate_spot(beam_spot: Vector3, center: Vector3) -> Vector3:
	var space := _space_state()
	if space == null:
		return beam_spot
	var dirs := _view_dirs()
	var full := 0
	for d: Array in dirs:
		full += int(d[1])
	var length := _view_len()
	var best := beam_spot
	var best_s := _view_score(space, beam_spot, dirs, length)
	if best_s >= full:
		return beam_spot
	var nav: Variant = _main.get("navigation") if _main != null and is_instance_valid(_main) else null
	if nav != null and is_instance_valid(nav) and (nav as Object).has_method("closest_point"):
		var ring: Array = []
		for r: float in Config.SHUTTLE_PAD_RADII:
			for k in Config.SHUTTLE_PAD_ANGLES:
				var ang := TAU * float(k) / float(Config.SHUTTLE_PAD_ANGLES)
				var w := Vector3(center.x + cos(ang) * r, 0.3, center.z + sin(ang) * r)
				if Terrain.active:
					w.y = Terrain.ground_at(w.x, w.z) + 0.3   # wie dropship._find_spot: knapp über dem Boden dort
				ring.append(w)
		ring.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _flat_d(a, beam_spot) < _flat_d(b, beam_spot))
		var walk := (nav as Object).has_method("is_walkway")
		for w: Vector3 in ring:
			if _view_score(space, w, dirs, length) <= best_s:
				continue   # schon der Wunschpunkt ist nicht besser (oder liegt im Haus) – kein Einrasten
			var p: Vector3 = (nav as Object).call("closest_point", w)
			if p == Vector3.ZERO or _flat_d(p, w) > CRATE_SNAP_M:
				continue   # Karte nicht synchron bzw. der Wunschpunkt liegt in einem Gebäude
			if walk and not bool((nav as Object).call("is_walkway", p)):
				continue   # Fahrbahn oder Türdurchgang
			var s := _view_score(space, p, dirs, length)
			if s > best_s:
				best = p
				best_s = s
				if s >= full:
					break
	if best_s < full and _view_score(space, center, dirs, length) > best_s:
		best = center
	return best


## Blickrichtungen [Einheitsvektor vom Boden zur Kamera, Gewicht]: die laufende Kamera (2) und die Startkamera (1, Config
## CAMERA_YAW_DEG/CAMERA_PITCH_DEG, schaut von +X/+Z). Fast gleich (VIEW_SAME_DOT), keine Kamera oder eine Kamera, die nicht
## schräg hinabschaut (Zwischensequenz, Atompilz-Blick flach): eine Richtung mit Gewicht 3.
func _view_dirs() -> Array:
	var yaw := deg_to_rad(Config.CAMERA_YAW_DEG)
	var pitch := deg_to_rad(Config.CAMERA_PITCH_DEG)
	var start := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null and is_instance_valid(cam):
		var z := cam.global_transform.basis.z.normalized()
		if z.y > 0.2 and z.y < 0.98:
			if Vector2(z.x, z.z).normalized().dot(Vector2(start.x, start.z).normalized()) >= VIEW_SAME_DOT:
				return [[z, 3]]
			return [[z, 2], [start, 1]]
	return [[start, 3]]


## Strahllänge: der Zoom der Spielkamera (Abstand Pivot–Kamera), sonst VIEW_RAY_M – weiter hinten verdeckt nichts mehr
func _view_len() -> float:
	var rig: Variant = _main.get("camera_rig") if _main != null and is_instance_valid(_main) else null
	if rig != null and is_instance_valid(rig):
		var dist: Variant = (rig as Object).get("distance")
		if dist is float or dist is int:
			return clampf(float(dist), 20.0, 90.0)
	return VIEW_RAY_M


static func _view_score(space: PhysicsDirectSpaceState3D, p: Vector3, dirs: Array, length: float) -> int:
	var s := 0
	for d: Array in dirs:
		if _view_clear(space, p, d[0], length):
			s += int(d[1])
	return s


## Frei aus Richtung dir? Drei Strahlen (Mitte und je VIEW_SIDE_M quer) gegen Gebäude/Pfeiler/feste Requisiten (mit Gelände auch den
## Boden), hit_from_inside – ein Punkt im Haus ist nie frei. Höchstens EIN Strahl darf hängen bleiben (ein Mast verdeckt keine Kiste,
## ein Haus schon).
static func _view_clear(space: PhysicsDirectSpaceState3D, p: Vector3, dir: Vector3, length: float) -> bool:
	var side := Vector3(-dir.z, 0.0, dir.x)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var mask := Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if Terrain.active else 0)
	var blocked := 0
	for off: float in [0.0, -VIEW_SIDE_M, VIEW_SIDE_M]:
		var from := p + Vector3.UP * VIEW_EYE_Y + side * off
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, mask)
		q.hit_from_inside = true
		if not space.intersect_ray(q).is_empty():
			blocked += 1
			if blocked >= 2:
				return false
	return true


func _space_state() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree() or get_viewport() == null:
		return null
	var world: World3D = get_viewport().find_world_3d()
	return world.direct_space_state if world != null else null


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ==============================================================================
#  ANSAGEN UND SPIEGEL (beide Rollen)
# ==============================================================================

## Ereignis an alle: hier anwenden (Signale) und an jeden Mitspieler schicken – EINE Darstellung in beiden Rollen
func _ev(d: Dictionary) -> void:
	d["k"] = "o_ev"
	_apply_ev(d)
	if _send(0, d):
		_st["ev_sent"] += 1


## o_ev anwenden: Banner, Stimme, Splash, Toast, Marken, Bake, Zustand – beim Rechnenden aus _ev, beim Mitspieler aus match_message
func _apply_ev(d: Dictionary) -> void:
	_st["ev_applied"] += 1
	match str(d.get("e", "")):
		"go":
			_out("banner", [TXT_PREP % int(ceilf(_f(d.get("s"), _c("PREP_S"))))])
			_out("voice", ["ons_hold"])
		"nodata":
			_has_data = false
			_out("banner", [TXT_NODATA])
		"wave":
			var n := _i(d.get("n"), 0)
			if not _calc:
				_wave = n
				_boss = d.get("boss") == true
				_phase = PH_WAVE
			_out("splash", [TXT_WAVE % n, str(d.get("label", ""))])
			_out("voice", [str(d.get("v", "ons_wave"))])
			if d.get("boss") == true:
				_music(true)
		"clear":
			if not _calc:
				_cleared = maxi(_cleared, _i(d.get("n"), 0))
				_phase = PH_BREAK
				_boss = false
			_out("banner", [TXT_CLEARED % _i(d.get("n"), 0)])
			_out("voice", ["ons_cleared"])
			_music(false)
		"crate":
			var pos := Vector3(_f(d.get("x"), 0.0), _f(d.get("y"), 0.0), _f(d.get("z"), 0.0))
			var area := _i(d.get("a"), 0) == 1
			var label := str(d.get("label", ""))
			var secs := _f(d.get("s"), 0.0)
			_cr = {"id": _i(d.get("id"), 0), "x": pos.x, "y": pos.y, "z": pos.z, "a": 1 if area else 0, "label": label, "s": secs,
				"at": _clock}
			if area:
				_out("banner", [TXT_SUPPLY % label if label != "" else TXT_SUPPLY_BARE])
				_out("voice", ["ons_supply"])
				_out("marks", ["crate_area", [pos], secs])
			else:
				_make_beacon(_i(d.get("id"), 0), pos, secs, d.get("beam") == true)
				_out("marks", ["crate", [pos], secs])
		"crate_gone":
			var gid := _i(d.get("id"), 0)
			if _beacons.has(gid):
				var b: Variant = _beacons[gid]
				_beacons.erase(gid)
				if is_instance_valid(b):
					(b as Node).call("expire")
			if not _cr.is_empty() and _i(_cr.get("id"), -1) == gid:
				_cr = {}
		"marks":
			var pts: Array = []
			var raw: Variant = d.get("pts")
			if raw is Array:
				for v: Variant in (raw as Array):
					if v is Array and (v as Array).size() >= 3:
						pts.append(Vector3(_f((v as Array)[0], 0.0), _f((v as Array)[1], 0.0), _f((v as Array)[2], 0.0)))
			if d.get("first") == true:
				_out("banner", [TXT_MARKED])
				_out("voice", ["ons_marked"])
			if not pts.is_empty():
				_out("marks", [str(d.get("kind", "straggler")), pts, _f(d.get("s"), _c("STRAGGLER_MARK_S"))])
		"last":
			_out("banner", [TXT_LAST])
			_out("voice", ["ons_last_agent"])
		"multi":
			var mn := _i(d.get("n"), 2)
			_out("toast", [TXT_TRIPLE if mn >= 3 else TXT_DOUBLE])
			if mn >= 3:
				_out("voice", ["ons_triple"])
		"end_vote":
			_ev_have = _i(d.get("have"), _ev_have)
			_ev_need = maxi(1, _i(d.get("need"), _ev_need))
			_out("banner", [TXT_VOTE % [_i(d.get("p"), 0), _ev_have, _ev_need]])
		"left":
			var gone := _i(d.get("p"), 0)
			if gone >= 1 and not _left.has(gone):
				_left[gone] = true
				_out("banner", [TXT_LEFT % gone])
		"over":
			var why := str(d.get("why", WHY_OVERRUN))
			if not _calc:
				_phase = PH_OVER
				_why = why
				_tk = maxi(_tk, _i(d.get("tk"), _tk))
			_new_best = d.get("ch") != true and _is_new_best(_i(d.get("tk"), _tk), _i(d.get("w"), _wave))
			_out("banner", [TXT_OVERRUN if why == WHY_OVERRUN else TXT_ENDED])
			_out("voice", ["ons_overrun" if why == WHY_OVERRUN else "ons_ended"])
			if _new_best:
				_out("voice", ["ons_record"])
			_music(false)
			if not _calc:
				print("[ONS] Ende (Spiegel) %s: Welle %d, %d Abschüsse%s" % [why, _wave, _tk, " – NEW BEST" if _new_best else ""])


## Mitspieler: Partie-Kanal des Hosts
func _on_match_message(d: Dictionary) -> void:
	match str(d.get("k", "")):
		"o_state":
			_rx_state(d)
		"o_ev":
			_apply_ev(d)
		"o_inv":
			_apply_inv(d.get("a"))


## Mitspieler: Zustand aus o_state (Zähler, Phase, Kiste, Stimmen; Restzeiten zählen bis zur nächsten Meldung selbst herunter)
func _rx_state(d: Dictionary) -> void:
	_st["state_rx"] += 1
	_wave = _i(d.get("w"), _wave)
	_phase = clampi(_i(d.get("ph"), _phase), PH_PREP, PH_OVER)
	_boss = d.get("b") == true
	_rx_lf = _i(d.get("lf"), _rx_lf)
	_rx_al = _i(d.get("al"), _rx_al)
	_tk = maxi(_tk, _i(d.get("tk"), _tk))
	_cleared = _i(d.get("cl"), _cleared)
	_has_data = d.get("dt") != false
	for pair: Array in [["pk", _kills], ["pl", _losses], ["pa", _alive_of]]:
		var src: Variant = d.get(pair[0])
		if src is Dictionary:
			for k in (src as Dictionary).keys():
				var p := _i(k, 0)
				if p >= 1:
					(pair[1] as Dictionary)[p] = _i((src as Dictionary)[k], 0)
	var lp: Variant = d.get("lp")
	if lp is Array:
		for v: Variant in (lp as Array):
			if _i(v, 0) >= 1:
				_left[_i(v, 0)] = true
	var ev: Variant = d.get("ev")
	if ev is Dictionary:
		_ev_have = _i((ev as Dictionary).get("have"), _ev_have)
		_ev_need = maxi(1, _i((ev as Dictionary).get("need"), _ev_need))
	var cr: Variant = d.get("cr")
	if cr is Dictionary:
		if (cr as Dictionary).is_empty():
			_cr = {}
		else:
			var c: Dictionary = cr
			_cr = {"id": _i(c.get("id"), 0), "x": _f(c.get("x"), 0.0), "y": _f(c.get("y"), 0.0), "z": _f(c.get("z"), 0.0),
				"a": _i(c.get("a"), 0), "label": str(c.get("l", _cr.get("label", ""))), "s": _f(c.get("s"), 0.0), "at": _clock}
	_rx_nx = _f(d.get("nx"), 0.0)
	_rx_at = _clock


## Gerechnet: o_state an alle (≤ STATE_HZ; nur bei Änderung, sonst alle STATE_RESYNC_S). Restzeiten (nx, cr.s) zählen nicht als Änderung.
func _send_state(force: bool) -> void:
	var d := _state_dict()
	var h := hash(d)
	if not force and h == _state_hash and _clock - _state_sent < STATE_RESYNC_S:
		return
	_state_hash = h
	_state_sent = _clock
	d["nx"] = snappedf(_next_in(), 0.1)
	var cr: Dictionary = d["cr"]
	if not cr.is_empty():
		cr["s"] = snappedf(_cr_left(), 0.1)
	d["k"] = "o_state"
	if _send(0, d):
		_st["state_sent"] += 1


func _state_dict() -> Dictionary:
	var pk := {}
	var pl := {}
	var pa := {}
	for p in _players:
		pk[str(p)] = int(_kills.get(p, 0))
		pl[str(p)] = int(_losses.get(p, 0))
		pa[str(p)] = int(_alive_of.get(p, 0))
	var lp: Array = []
	for p in _left.keys():
		lp.append(int(p))
	lp.sort()
	var cr := {}
	if not _cr.is_empty():
		cr = {"id": _i(_cr.get("id"), 0), "x": snappedf(_f(_cr.get("x"), 0.0), 0.01), "y": snappedf(_f(_cr.get("y"), 0.0), 0.01),
			"z": snappedf(_f(_cr.get("z"), 0.0), 0.01), "a": _i(_cr.get("a"), 0), "l": str(_cr.get("label", ""))}
	return {"w": _wave, "ph": _phase, "b": _boss, "lf": _enemies_left(), "al": _enemies_alive(), "tk": _tk, "cl": _cleared,
		"pk": pk, "pl": pl, "pa": pa, "lp": lp, "cr": cr, "ev": {"have": _have_votes(), "need": _need_votes()}, "dt": _has_data}


# ==============================================================================
#  INVENTAR-ABGLEICH (o_inv: gerechnet → Besitzer)
# ==============================================================================

## Gerechnet, 2 Hz: je Mitspieler (nicht gegangen) das Inventar seiner lebenden Agenten – bei Änderung (Hash), höchstens INV_MIN_S
func _inv_step() -> void:
	for p in _players:
		var pi := int(p)
		if pi == _local or _left.has(pi):
			continue
		var sq = Squads.squad_of_player(pi)
		if sq == null or not is_instance_valid(sq):
			continue
		var rows: Array = []
		var list: Variant = sq.get("agents")
		if list is Array:
			for a in (list as Array):
				if _alive_agent(a):
					rows.append(_inv_row(a))
		var h := hash(rows)
		if h == int(_inv_hash.get(pi, 0)) or _clock - float(_inv_sent.get(pi, -100.0)) < INV_MIN_S:
			continue
		_inv_hash[pi] = h
		_inv_sent[pi] = _clock
		if _send(pi, {"k": "o_inv", "a": rows}):
			_st["inv_sent"] += 1


## [nid, weapon_name, loadout ids, ammo {id: n}, inv_at {id: [x, y]}, spares [{id, ammo, at: [x, y]}]]
static func _inv_row(a) -> Array:
	var ids: Array = []
	var lo: Variant = a.get("loadout")
	if lo is Array:
		for v: Variant in (lo as Array):
			ids.append(str(v))
	var am := {}
	var ammo: Variant = a.get("ammo")
	for id: String in ids:
		am[id] = int((ammo as Dictionary).get(id, WeaponStats.full_ammo(id))) if ammo is Dictionary else WeaponStats.full_ammo(id)
	var at := {}
	var inv: Variant = a.get("inv_at")
	if inv is Dictionary:
		for k in (inv as Dictionary).keys():
			var v: Variant = (inv as Dictionary)[k]
			if v is Vector2i:
				at[str(k)] = [(v as Vector2i).x, (v as Vector2i).y]
	var sp: Array = []
	var spares: Variant = a.get("spares")
	if spares is Array:
		for e: Variant in (spares as Array):
			if not (e is Dictionary):
				continue
			var ed: Dictionary = e
			var ev: Variant = ed.get("at")
			var xy: Array = [(ev as Vector2i).x, (ev as Vector2i).y] if ev is Vector2i else [-1, -1]
			sp.append({"id": str(ed.get("id", "")), "ammo": int(ed.get("ammo", 0)), "at": xy})
	return [int(a.get("net_id")), str(a.get("weapon_name")), ids, am, at, sp]


## Mitspieler: o_inv auf die eigenen Agenten (Spiel-ID) – Ausrüstung, Felder DIREKT (move_item auf das Zielfeld, nie find_spot als
## Ziel), Zweitstücke (add_spare + move_item "spare:<i>"), Munition, Hand
func _apply_inv(raw: Variant) -> void:
	if not (raw is Array):
		return
	for e: Variant in (raw as Array):
		if not (e is Array) or (e as Array).size() < 6:
			continue
		var row: Array = e
		var a: Object = NetIds.find(_i(row[0], 0))
		if a == null or not is_instance_valid(a) or not a.has_method("add_to_loadout") or a.get("is_dead") == true:
			continue
		_inv_one(a, row)
		_st["inv_rx"] += 1


func _inv_one(a: Object, row: Array) -> void:
	# Schon gleich? Dann nichts. Nur Munition/Hand anders (der häufigste Fall im Gefecht)? Dann nur die – kein Umräumen, kein
	# inventory_changed (das Inventarfenster flackert sonst bei jedem Schuss).
	var mine := _inv_row(a)
	if mine == row:
		return
	if mine[2] == row[2] and mine[4] == row[4] and mine[5] == row[5]:
		_inv_ammo_hand(a, row)
		return
	var want_ids: Array = []
	if row[2] is Array:
		for v: Variant in (row[2] as Array):
			want_ids.append(str(v))
	var want_at: Dictionary = row[4] if row[4] is Dictionary else {}
	var want_sp: Array = row[5] if row[5] is Array else []
	var direct := false
	# 1. Zweitstücke leeren (sonst rückt beim Herausnehmen eines nach) – sie kommen in 6. genau wieder
	var spares: Variant = a.get("spares")
	if spares is Array:
		for i in range((spares as Array).size() - 1, -1, -1):
			a.call("remove_spare_at", i)
	# 2. heraus, was der Host nicht mehr führt
	var have: Array = (a.get("loadout") as Array).duplicate() if a.get("loadout") is Array else []
	for id: Variant in have:
		if not want_ids.has(str(id)):
			a.call("remove_from_loadout", str(id))
	# 3. vorhandene Stücke auf ihr Zielfeld (macht Platz für die neuen)
	_inv_place(a, want_at, false)
	# 4. fehlende dazu (erst irgendwo, dann aufs Zielfeld); passt nichts: direkt eintragen (der Host hat sie dort)
	for id: String in want_ids:
		var lo: Variant = a.get("loadout")
		if not (lo is Array) or (lo as Array).has(id):
			continue
		if not bool(a.call("add_to_loadout", id)):
			(lo as Array).append(id)
			if want_at.has(id) and a.get("inv_at") is Dictionary:
				(a.get("inv_at") as Dictionary)[id] = _xy(want_at[id])
			direct = true
	# 5. alle aufs Zielfeld; was nach den Durchgängen noch abweicht (Tausch zweier Stücke), direkt
	if _inv_place(a, want_at, true):
		direct = true
	# 6. Zweitstücke in Reihenfolge, je aufs Zielfeld
	for s: Variant in want_sp:
		if not (s is Dictionary):
			continue
		var sd: Dictionary = s
		var sid := str(sd.get("id", ""))
		var to := _xy(sd.get("at"))
		var rounds := _i(sd.get("ammo"), 0)
		var list: Variant = a.get("spares")
		if not (list is Array):
			break
		if bool(a.call("add_spare", sid, rounds, "")):
			var idx := (list as Array).size() - 1
			if not bool(a.call("move_item", "spare:%d" % idx, to)):
				((list as Array)[idx] as Dictionary)["at"] = to
				direct = true
		else:
			(list as Array).append({"id": sid, "at": to, "ammo": rounds, "tag": ""})
			direct = true
	if direct:
		_st["inv_direct"] += 1
		if a.has_signal("inventory_changed"):
			a.emit_signal("inventory_changed")
	# 7./8. Munition und Hand
	_inv_ammo_hand(a, row)


## Munition (je Kennung) und Waffe in der Hand aus einer o_inv-Zeile; Kachel neu (weapon_changed)
func _inv_ammo_hand(a: Object, row: Array) -> void:
	var want_ammo: Dictionary = row[3] if row[3] is Dictionary else {}
	var ammo: Variant = a.get("ammo")
	if ammo is Dictionary:
		for k in want_ammo.keys():
			(ammo as Dictionary)[str(k)] = _i(want_ammo[k], 0)
	var hand := str(row[1])
	if str(a.get("weapon_name")) != hand:
		a.set("weapon_name", hand)
	if a.has_signal("weapon_changed"):
		a.emit_signal("weapon_changed")


## Felder setzen: bis zu drei Durchgänge move_item (Ketten lösen sich so auf); final: was dann noch abweicht, direkt in inv_at.
## true = direkt geschrieben
func _inv_place(a: Object, want_at: Dictionary, final: bool) -> bool:
	var inv: Variant = a.get("inv_at")
	if not (inv is Dictionary):
		return false
	for _pass in 3:
		var moved := false
		var open := false
		for k in want_at.keys():
			var id := str(k)
			if not (inv as Dictionary).has(id):
				continue
			var to := _xy(want_at[k])
			if (inv as Dictionary)[id] == to:
				continue
			if bool(a.call("move_item", id, to)):
				moved = true
			else:
				open = true
		if not open or not moved:
			break
	if not final:
		return false
	var direct := false
	for k in want_at.keys():
		var id := str(k)
		var to := _xy(want_at[k])
		if (inv as Dictionary).has(id) and (inv as Dictionary)[id] != to:
			(inv as Dictionary)[id] = to
			direct = true
	return direct


# ==============================================================================
#  ANZEIGE-HILFEN
# ==============================================================================

## Signal senden; hört noch niemand zu (erste LISTEN_WAIT_S nach GO), wartet es in der Ausgangsschale
func _out(sig: String, args: Array) -> void:
	if not get_signal_connection_list(sig).is_empty():
		_emit(sig, args)
	elif _clock < LISTEN_WAIT_S:
		_outbox.append([sig, args])
	else:
		_st["outbox_dropped"] += 1


func _flush_outbox() -> void:
	var keep: Array = []
	for e: Variant in _outbox:
		var sig := str((e as Array)[0])
		if not get_signal_connection_list(sig).is_empty():
			_emit(sig, (e as Array)[1])
		elif _clock < LISTEN_WAIT_S:
			keep.append(e)
		else:
			_st["outbox_dropped"] += 1
	_outbox = keep


func _emit(sig: String, args: Array) -> void:
	match sig:
		"banner":
			banner.emit(str(args[0]))
		"voice":
			voice.emit(str(args[0]))
		"splash":
			splash.emit(str(args[0]), str(args[1]))
		"toast":
			toast.emit(str(args[0]))
		"marks":
			marks.emit(str(args[0]), args[1] as Array, float(args[2]))


## Bake der Kiste (beide Rollen; ersetzt eine ältere mit derselben ID)
func _make_beacon(id: int, pos: Vector3, life: float, beamed: bool) -> void:
	if _beacons.has(id):
		var old: Variant = _beacons[id]
		if is_instance_valid(old):
			(old as Node).call("expire")
	for k in _beacons.keys():
		if not is_instance_valid(_beacons[k]):
			_beacons.erase(k)
	var b := SupplyBeacon.new()
	b.setup(pos, life, _main.get("sfx") if _main != null and is_instance_valid(_main) else null, id)
	add_child(b)
	if beamed:
		b.beam()
	_beacons[id] = b


## Musik der Bosswelle (SD_TRACK) an/aus – nur, wenn nötig (die Spur läuft sonst weiter, eine andere wird nicht verdrängt)
func _music(on: bool) -> void:
	var runner: Variant = _main.get("mission_runner") if _main != null and is_instance_valid(_main) else null
	if runner == null or not is_instance_valid(runner):
		return
	var audio: Variant = (runner as Object).get("audio")
	if audio == null or not is_instance_valid(audio) or not (audio as Object).has_method("set_music"):
		return
	var cur := str((audio as Object).call("current_music")) if (audio as Object).has_method("current_music") else ""
	if on:
		if cur != SD_TRACK and ResourceLoader.exists(SD_TRACK):
			(audio as Object).call("set_music", SD_TRACK)
	elif cur == SD_TRACK:
		(audio as Object).call("set_music", "")


func _is_new_best(tk: int, w: int) -> bool:
	if tk <= 0:
		return false
	if _best.is_empty():
		return true
	var bk := int(_best.get("kills", 0))
	return tk > bk or (tk == bk and w > int(_best.get("wave", 0)))


func _next_in() -> float:
	if _phase != PH_PREP and _phase != PH_BREAK:
		return 0.0
	if _calc:
		return maxf(0.0, _phase_end - _clock) if _has_data else 0.0
	return maxf(0.0, _rx_nx - (_clock - _rx_at))


func _enemies_left() -> int:
	if not _calc:
		return _rx_lf
	return _dir_int("queued_count") + _dir_int("alive_count")


func _enemies_alive() -> int:
	return _dir_int("alive_count") if _calc else _rx_al


func _cr_left() -> float:
	if _cr.is_empty():
		return 0.0
	return maxf(0.0, _f(_cr.get("s"), 0.0) - (_clock - _f(_cr.get("at"), _clock)))


func _crate_view() -> Dictionary:
	if _cr.is_empty():
		return {}
	return {"pos": Vector3(_f(_cr.get("x"), 0.0), _f(_cr.get("y"), 0.0), _f(_cr.get("z"), 0.0)), "left_s": snappedf(_cr_left(), 0.1),
		"label": str(_cr.get("label", "")), "area": _i(_cr.get("a"), 0) == 1}


# ==============================================================================
#  HILFEN
# ==============================================================================

func _read_players() -> void:
	_players.clear()
	var list: Variant = _start.get("players")
	if list is Array:
		for e: Variant in (list as Array):
			if e is Dictionary:
				var p := _i((e as Dictionary).get("player"), 0)
				if p >= 1 and not _players.has(p):
					_players.append(p)
	if _players.is_empty():
		for sq in Squads.squads():
			if sq != null and is_instance_valid(sq):
				var p := int(sq.get("player"))
				if p >= 1 and not _players.has(p):
					_players.append(p)
	if _players.is_empty():
		_players.append(1)
	_players.sort()
	_pn = clampi(_players.size(), 1, 4)


func _local_of(net) -> int:
	if net != null and is_instance_valid(net):
		var lp: Variant = (net as Object).get("local_player")
		if lp != null and int(lp) >= 1:
			return int(lp)
	var sq = Squads.local_squad()
	if sq != null and is_instance_valid(sq):
		return int(sq.get("player"))
	return 1


## Saat aus START.ons.seed (≠ 0); fehlt sie: aus match_id und Kartenschlüssel (fest, kein globaler Zufall)
func _seed_of() -> int:
	var ons: Variant = _start.get("ons")
	if ons is Dictionary:
		var s := _i((ons as Dictionary).get("seed"), 0)
		if s != 0:
			return s
	var s2 := ("%s|%d" % [_map_key, _i(_start.get("match_id"), 0)]).hash()
	return s2 if s2 != 0 else 1


func _plan_wave(n: int) -> Dictionary:
	if _plan == null or not _script_has(_plan, "wave"):
		return {}
	var w: Variant = _plan.call("wave", n, _pn)
	return w if w is Dictionary else {}


static func _voice_of(info: Dictionary) -> String:
	if info.get("boss") == true:
		return "ons_boss"
	var groups: Variant = info.get("groups")
	if groups is Array:
		for g: Variant in (groups as Array):
			if g is Dictionary and str((g as Dictionary).get("via", "")) == "shuttle":
				return "ons_rivals"
	return "ons_wave"


## Konstante des Plans (Name wie Vertrag S2), sonst der Startwert aus DEFAULTS
func _c(key: String) -> float:
	var v: Variant = _consts.get(key, DEFAULTS.get(key, 0.0))
	if v is int or v is float:
		return float(v)
	return float(DEFAULTS.get(key, 0.0))


func _dir_has(m: String) -> bool:
	return _dir != null and is_instance_valid(_dir) and _dir.has_method(m)


func _dir_int(m: String) -> int:
	return int(_dir.call(m)) if _dir_has(m) else 0


static func _plan_script() -> Script:
	if not ResourceLoader.exists(PLAN_PATH):
		return null
	var s: Variant = load(PLAN_PATH)
	return s if s is Script else null


static func _script_has(script: Script, fname: String) -> bool:
	if script == null:
		return false
	for m: Dictionary in script.get_script_method_list():
		if str(m.get("name", "")) == fname:
			return true
	return false


static func _alive_agent(a) -> bool:
	if not is_instance_valid(a):
		return false
	if (a as Object).get("is_dead") == true:
		return false
	return not (a as Object).has_method("is_alive") or bool((a as Object).call("is_alive"))


static func _v3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Vector3(_f((v as Array)[0], 0.0), _f((v as Array)[1], 0.0), _f((v as Array)[2], 0.0))
	return Vector3.ZERO


static func _xy(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(_i((v as Array)[0], -1), _i((v as Array)[1], -1))
	return Vector2i(-1, -1)


static func _i(v: Variant, fallback: int) -> int:
	if v is int:
		return v
	if v is float:
		return int(v) if is_finite(v) else fallback
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


static func _f(v: Variant, fallback: float) -> float:
	if v is int or v is float:
		return float(v)
	if v is String and (v as String).is_valid_float():
		return (v as String).to_float()
	return fallback


func _session():
	if _net_ref == null:
		return null
	var net: Variant = _net_ref.get_ref()
	if net == null or not is_instance_valid(net) or (net as Node).is_queued_for_deletion():
		return null
	if String((net as Node).name) != SESSION_NAME:
		return null   # verlassene Sitzung benennt sich sofort um (net_session.leave)
	return net


## Partie-Kanal (Host → Mitspieler, 0 = alle); false ohne Sitzung
func _send(player: int, d: Dictionary) -> bool:
	var net = _session()
	if net == null or not (net as Object).has_method("send_match"):
		return false
	(net as Object).call("send_match", player, d)
	return true
