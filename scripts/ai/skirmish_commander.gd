extends Node
## skirmish_commander.gd – KOMMANDANT je Team mit Computerplätzen (Knoten „BotTeam_<Buchstabe>“ unter „Bots“).
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 7.2/7.3, KONZEPT mp_ki 2.1, 3.3, 4.1, 4.2, 5.2. Kein class_name, nur per load()
## (Director); liest keine Eltern- oder Geschwisterknoten (Wächter B9), nie MatchVersus, nie Feindknoten.
##
## Plangruppen (Stufentreue, 7.2): Plätze GLEICHER Stufe eines Teams planen zusammen; EASY-Plätze (board_delay_s < 0) und im
## Prüfstand debug_solo jeder für sich. Takt, Planwahl, Gedächtnis und Einfluss einer Gruppe = ihre Stufe. Gruppenblick =
## sense.foes_for(MAIN) (MAIN = Platz mit den meisten Agenten, dann kleinste Nummer) – Feinde gibt es NUR daraus und aus
## sense.heard/pings/possible (Verzug und Gedächtnis des MAIN-Platzes, Vertrag 1.6). Je Gruppe ein Einfluss (influence.gd).
## Ereignisse (kommen nach dem Verzug, weil sie aus foes_for stammen): Kontakt neu, eigener Verlust, Ping (fremd oder eigene Lage),
## Methode gescheitert; IMPOSSIBLE zusätzlich jede neue Sichtung. Ein Ereignis zieht den Plan-Takt vor; Ereignisse, die nicht aus
## foes_for kommen (eigener Verlust, Ping, SUDDEN DEATH), erst nach der Reaktionszeit der Stufe (react_s, „jede Entscheidung“).
## Planwahl (Z. 11): Methoden aus mode_plans.gd mit min_level ≤ Gruppe und erfüllter Vorbedingung (_pre_<id>), Nutzwert
## (_score_<id>) + plan_inertia für die laufende; top3 gewichtet (Quadrat), top2 zufällig gewichtet, best, counter (+ Gegenzug 0,1).
## Wechsel frühestens nach plan_min_s (außer fertig/gescheitert), spätestens max_s; M23: > 4 Wechsel je Minute je Platz → Trägheit × 2.
## Rollen je Platz → board.post(Platz, "ROLE", {seat, method, role, goal, goal_pos, route, rally, rally_pos, sync_ms, stance, partner,
## target_pos, info, why}) – nur Ids, Knoten und Lagen. H1 Ortsbündel (alle Stufen): Ziel jedes Platzes ≤ bundle_m 45 m von den
## Zielen der übrigen Computerplätze des Teams; einzig PINCER bis pincer_m 90 m und nur IMPOSSIBLE ohne Passanten (city "off").
## Kein Ziel auf Dach oder Aufzugs-Etage (Vertrag 0): Ziele nur Orte draußen, Decks und Erdgeschosse.
## Wege nur nach director.claim_search() (≤ 1 Suche je Bild für alle); abgelehnt → Rolle ohne Weg, nächster Versuch im nächsten Takt.
## Zufall NUR aus dem Team-RNG des Directors (Vertrag 2.4), ein einziger Zugriff (_roll).
## PAKET BTS (2026-11-24), scratchpad paket_bts/VERTRAG.md 2.3: (a) Haltezeit des METHODENwechsels plan_hold_s 8 s (Ping-Jagd ≥ 15 s,
## M23 × 2) und harte Kappe ≥ 4 Wechsel eines Platzes im 60-s-Fenster (_cap_until) – dringend (kein Plan, eigener Verlust, Truppführer-
## FAIL) geht immer durch. (b) Sweep ist kein Anlass: im öffentlichen Sweep-Fenster kein Sicht-/Kontaktteil, fremde Sweeps nur als
## Information. (c) QUIET-HUNT nach quiet_hunt_s ohne Sichtung (Ping bzw. Kartenmitte). (d) Plätze ohne lebende Agenten ruhen.

const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const GameRules = preload("res://scripts/data/game_rules.gd")

const MODE_PLANS_PATH := "res://scripts/ai/mode_plans.gd"
const INFLUENCE_PATH := "res://scripts/ai/influence.gd"
const TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const MODE := "elimination"

# Spiegel der Konstanten von tac_graph.gd (per load() geladen – seine Konstanten gibt es beim Parsen hier nicht)
const N_PLACE := 0
const N_LEVEL := 1
const N_DECK := 2
const TP_ENCOUNTER := 0
const TP_REGROUP := 1
const TP_FALLBACK := 2
const TP_HIDE := 3
const TP_OVERWATCH := 4

const RUN_SPEED := 6.0               # gerannt (Config.AGENT_SPEED)
const ROLE_TTL_S := 3600.0           # ROLE gilt bis zur nächsten (Tafel räumt überholte)
const ARRIVE_M := 8.0                # Ziel erreicht
const CAND_MAX := 12                 # Kandidaten je Stellungswahl (KONZEPT 3.3: ≤ 6 mit Strahlen – hier ohne Strahlen, nur Daten)
const COVER_R := 6.0                 # Deckungsplätze um einen Ort so weit zählen
const LP_REF := 100.0                # LP eines Agenten, wenn nichts bekannt ist (gleiche LP für alle, Z. 29)
const D_REF := 15.0                  # Abstand unbekannter Feinde für die Vorhersage (*Startwert*)
const CHANGES_WINDOW_MS := 60000     # M23: Wechsel je Minute …
const CHANGES_MAX := 4               # … höchstens so viele, sonst Trägheit × 2
const RETRY_MS := 60                 # Weg abgelehnt (claim_search) → so bald erneut planen
const FORECAST_CACHE_MS := 250
const CONFIRM_M := 30.0              # Gehörtes gilt ohne Würfel, wenn Sichtung/Ping so nah …
const CONFIRM_S := 10.0              # … und so frisch ist (Z. 9 fooled_p)
const LANE_STEP := 0.9               # Ziel außerhalb der Bahn → auf diesen Anteil des Radius zur Mitte ziehen
const FORECAST_CAP := 3.0
const STICKY := ["HOLD", "REGROUP", "RETREAT", "SCOUT"]   # Ziel bleibt, solange es taugt (kein Zappeln von Takt zu Takt)
const STICKY_DANGER := 0.6           # … außer die Gefahr am alten Ziel ist so hoch
# JAGD+LEBEN (2026-11-24), F3: Anlässe, die einen reinen Rollenwechsel trotz Rollen-Haltezeit sofort durchlassen (plan_tick → _role_held)
const ROLE_URGENT_WHY := ["CONTACT", "LOSS", "FAIL", "SUDDEN DEATH", "FORCED", "RESET", "LANE"]
# JAGD+LEBEN (2026-11-24), K3: erinnerte Polizei (sense.police_known – nur selbst Gesehenes und Schützen, die uns trafen)
const COPS_MAX := 6                  # höchstens so viele je Einflussaufbau bzw. Lage
const COPS_NEAR_M := 25.0            # Polizist so nah an Ziel bzw. Gefecht = „dort ist Polizei“

var _dir: Object = null
var _main: Node = null
var _team := 0
var _sense: Object = null
var _board: Object = null
var _graph: Object = null
var _rng: RandomNumberGenerator = null
var _plans: Script = null
var _pc := {}                        # Konstanten von mode_plans.gd (einmal gelesen)
var _methods: Array = []
var _fixed := {}
var _perf := {}
var _seats := {}                     # Spieler -> Platzdaten (siehe _new_seat)
var _groups := {}                    # Gruppen-Id -> Gruppendaten (siehe _new_group)
var _solo := false
var _stopped := false
var _forced := {}                    # Spieler -> Methode ("" = aus)
var _lanes := {}                     # Spieler -> {"c": Vector3, "r": float}
var _world := {}                     # öffentliches Kartenwissen des Teams (Director.world_of)
var _ocoka_cache := {}               # Basis -> Eröffnungen
# Graph (nur Daten, 9.1)
var _g_ok := false
var _pos := PackedVector3Array()
var _kind := PackedByteArray()
var _gf := {}                        # Knoten -> true: Erdgeschoss eines Hauses (als Ziel erlaubt)
var _expo := PackedFloat32Array()
var _has := {}                       # Name der Abfrage -> bool (has_method einmal je Partie)
var _bases: Array = []
var _fronts := {}
var _intercepts := {}
var _center_place := -1
var _st := {"plans": 0, "us_total": 0, "us_max": 0, "frames": 0, "switches": 0, "posts": 0, "routes": 0, "route_denied": 0,
		"route_reused": 0, "ocoka_us": 0, "events": 0, "bundled": 0, "infl_builds": 0, "us_infl_max": 0, "lane_clamped": 0,
		"targets": 0, "us_target_max": 0, "thirds": 0,
		# JAGD+LEBEN (2026-11-24): F3 gehaltene Rollenwechsel · F1 verlängerte Jagden · F1 ausgelassene Verlegungen im 1v1
		"roles_held": 0, "hunt_renewed": 0, "duel_no_relocate": 0}
# E4a (2026-11-23), Vertrag E4 3.5: JEDER GEGEN JEDEN – nur aus dem eigenen Lagespeicher (foes_for des Gruppen-MAIN, Pings, Todes-
# meldungen, sense.fights); Regel nach SEITENZAHL (≥ 3 Seiten bei GO), für jede CPU-Seite gleich, nie nach Platzart
var _ffa := false
var _big := -1                       # JAGD+LEBEN (2026-11-24), F1: große Karte (−1 ungerechnet, 0 nein, 1 ja; _big_map)
var _target := {"team": 0, "u": 0.0, "ms": -100000, "engaged": 0, "lock_team": 0, "lock_until": 0}   # Zielseite DIESER Seite (1 Hz), 0 = niemand angreifen
# MP-PRÜFUNG (2026-11-30): THIRD-Schlag-Haltezeit (lock_team bis lock_until, Bot-Uhr ms) – _pick_target behält diese Seite
var _attack := {}                    # Feind-Id -> {Spieler: [Agenten, Bot-Uhr]} – Max Attackers je CPU-Seite (FFA)


# ==============================================================================
#  SCHNITTSTELLE (Vertrag 7.2)
# ==============================================================================

## Director bei GO bzw. bei der Übernahme. seats = [{player, level, row, base, agents, …}] – NUR die Computerplätze DIESES Teams.
func setup(director: Node, main: Node, team: int, seats: Array, sense, board, graph, rng) -> void:
	_dir = director
	_main = main
	_team = team
	_sense = sense
	_board = board
	_graph = graph if graph is Object and is_instance_valid(graph) else null
	_rng = rng if rng is RandomNumberGenerator else null
	if ResourceLoader.exists(MODE_PLANS_PATH):
		var mp: Variant = load(MODE_PLANS_PATH)
		if mp is Script:
			_plans = mp
			_pc = _plans.get_script_constant_map()
			_methods = _plans.call("for_mode", MODE)
	if ResourceLoader.exists(TUNING_PATH):
		var tun: Variant = load(TUNING_PATH)
		if tun is Script:
			var cm: Dictionary = (tun as Script).get_script_constant_map()
			_fixed = cm.get("BOT_FIXED", {}) if cm.get("BOT_FIXED") is Dictionary else {}
			_perf = cm.get("BOT_PERF", {}) if cm.get("BOT_PERF") is Dictionary else {}
	if _dir != null and _dir.has_method("world_of"):
		var w: Variant = _dir.call("world_of", team)
		_world = w if w is Dictionary else {}
	_scan_graph()
	# E4a (2026-11-23), Vertrag E4 3.5: FFA-Methoden (mode_plans "ffa") nur mit ≥ 3 Seiten bei GO
	_ffa = bool(_world.get("ffa", false))
	var keep: Array = []
	for m in _methods:
		if _ffa or not bool((m as Dictionary).get("ffa", false)):
			keep.append(m)
	_methods = keep
	var now := _now()
	for s in seats:
		if s is Dictionary:
			_put_seat(s, now)
	_rebuild_groups(now)
	var t0 := Time.get_ticks_usec()
	for p in _seats.keys():
		ocoka(int((_seats[p] as Dictionary)["base"]))
	_st["ocoka_total_us"] = Time.get_ticks_usec() - t0


## Platz dazu oder Stufe neu (Übernahme, debug_set_level); Gruppen werden neu gebildet
func add_seat(seat) -> void:
	if not (seat is Dictionary):
		return
	var now := _now()
	_put_seat(seat, now)
	_rebuild_groups(now)
	var base := int((seat as Dictionary).get("base", -1))
	ocoka(base)


## Prüfstand (debug_detach): Platz entfernen
func remove_seat(player: int) -> void:
	if _seats.has(player):
		_seats.erase(player)
		_forced.erase(player)
		_lanes.erase(player)
		_rebuild_groups(_now())


## Ein Plan-Takt der Gruppe (Director-Reigen, höchstens einer je Bild für alle Teams)
func plan_tick(group: int, now_ms) -> void:
	if not _groups.has(group):
		return
	var now := int(now_ms)
	var g: Dictionary = _groups[group]
	var t0 := Time.get_ticks_usec()
	g["next_plan_ms"] = now + int(float(g["row"].get("plan_s", 2.0)) * 1000.0)
	if _stopped or (g["seats"] as Array).is_empty():
		return
	# PAKET BTS (2026-11-24), Vertrag 2.3 (d) (Befund B4: Züge eines toten Platzes im BOT REPORT): ohne lebende Agenten ruht die Gruppe
	if not _group_alive(g):
		return
	_refresh_main(g)   # MP-PRÜFUNG (2026-11-30): MAIN auf einen lebenden Platz (auch zwischen zwei Sinnestakten)
	var L := _situation(g, now)
	var cur := str(g["method"])
	var forced := _forced_of(g)
	var new_m := cur
	var why := str(g.get("due_why", ""))
	g["due_why"] = ""
	# JAGD+LEBEN (2026-11-24), F3: Rollen-Haltezeit wie beim Methodenwechsel – dringend (Ereignis mit Vorrang, kein Plan, FAIL, Verlust)
	# geht durch (_role_held)
	var role_urgent := forced != "" or ROLE_URGENT_WHY.has(why)
	if forced != "":
		new_m = forced
		if forced != cur:
			why = "FORCED"
	else:
		var elapsed := float(now - int(g["method_since_ms"])) / 1000.0
		var running := cur != ""
		var lead_fail := bool(g.get("failed", false))      # VOR _fail lesen – _fail verbraucht das Merkmal
		var done := running and _done(cur, g, L)
		var failed := running and _fail(cur, g, L)
		var timeout := running and elapsed >= _max_s(cur)
		var min_s := float(g["row"].get("plan_min_s", 4.0))
		# PAKET BTS (2026-11-24), Vertrag 2.3 (a) (Befund B3: Planflattern 6,9–8,0/min): der METHODENwechsel hält plan_hold_s (Ping-Jagd
		# ping_hunt_min_s, M23-Bremse × 2) und die harte Kappe (≤ 4 Wechsel je Platz in jedem 60-s-Fenster); dringend geht immer durch.
		# _assign mit neuem Ziel läuft weiter jeden Takt.
		var urgent := not running or lead_fail or bool(g.get("urgent", false))
		g["urgent"] = false
		role_urgent = role_urgent or urgent
		var hold_ms := int(maxf(float(_fixed.get("plan_hold_s", 8.0)), min_s) * 1000.0)
		if cur == "HUNT" and bool(g.get("hunt_ping", false)):
			hold_ms = maxi(hold_ms, int(float(_fixed.get("ping_hunt_min_s", 15.0)) * 1000.0))
		if _inertia_mul(g, now) > 1.0:
			hold_ms *= 2                                   # M23-Bremse: ≥ 4 Wechsel/min an einem Platz → 16 s
		var held := now - int(g["method_since_ms"]) < hold_ms or now < _cap_until(g, now)
		if urgent or (not held and (done or failed or timeout or elapsed >= min_s)):
			var exclude := cur if (timeout or failed) else ""
			# JAGD+LEBEN (2026-11-24), F1 (SANCTUM: HUNT → TIME → HOLD-Lücke 78–91 s): die stille Jagd bzw. die Jagd im 1v1 läuft nach
			# max_s mit frischem Ziel weiter, statt ausgeschlossen zu werden (ohne andere Vorbedingung bliebe nur HOLD)
			var renew := timeout and not failed and cur == "HUNT" and (bool(L.get("quiet", false)) or bool(L.get("duel", false)))
			if renew:
				exclude = ""
			new_m = _choose(g, L, exclude)
			if renew and new_m == cur:
				g["method_since_ms"] = now
				_st["hunt_renewed"] = int(_st.get("hunt_renewed", 0)) + 1
			if new_m != cur:
				if why == "":
					why = "FAIL" if failed else ("DONE" if done else ("TIME" if timeout else _why_of(new_m, L)))
	if new_m != cur:
		g["method"] = new_m
		g["method_since_ms"] = now
		_st["switches"] += 1
		if new_m == "PINCER":
			g["pincer"] = {}
		# MP-PRÜFUNG (2026-11-30): THIRD-Merker (Ort, Seiten, arrived_ms, struck) beim Verlassen bzw. neuen Betreten leeren – sonst
		# zählte ein alter arrived_ms beim nächsten THIRD am selben Ort sofort als „gewartet“
		if cur == "THIRD" or new_m == "THIRD":
			g["third"] = {}
	g["role_urgent"] = role_urgent
	_assign(g, L, now, why if why != "" else _why_of(new_m, L))
	var us := Time.get_ticks_usec() - t0
	_st["plans"] += 1
	_st["frames"] += 1
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)


## Ereignis von außen (Director): "sd" (SUDDEN DEATH, öffentlich), "decided"/"end" (Partie entschieden), "fail" (Truppführer meldet
## eine gescheiterte Rolle, d.player). Kein "contact" aus MatchVersus – Kontakt erkennt der Kommandant selbst aus foes_for (Verzug).
func on_event(kind: String, d: Dictionary) -> void:
	var now := _now()
	_st["events"] += 1
	match kind:
		"decided", "end":
			_stopped = true
		"sd":
			for gid in _groups.keys():
				_due(_groups[gid], now + _react_ms(_groups[gid]), "SUDDEN DEATH")
		"fail":
			var gid := group_of(int(d.get("player", 0)))
			if gid >= 0:
				(_groups[gid] as Dictionary)["failed"] = true
				_due(_groups[gid], now, "FAIL")


## Gefechtsvorhersage des Platzes (Vertrag 7.2): Gruppe des Platzes gegen die Feinde ihres Gruppenblicks, V = S_eigen / S_fremd,
## S = (Σ DPS) · (Σ LP). Eigene LP echt (sense.own), übrige eigene Teamagenten aus den öffentlichen Lebenden mit sense.hp_of(eigenes
## Team); Feind-LP NUR hp_est bekannter Feinde, nicht gesehene Feinde = öffentliche Lebende minus bekannte mit voller LP × Uzi-DPS.
## Keine fremde LP-Summe. IMPOSSIBLE: eigene Deckung × 1,3, Höhe × 1,1. 1,0 = ausgeglichen; ohne Gruppe 1,0.
func forecast(player: int) -> float:
	var gid := group_of(player)
	if gid < 0:
		return 1.0
	var g: Dictionary = _groups[gid]
	var now := _now()
	if now - int(g.get("fc_ms", -100000)) < FORECAST_CACHE_MS:
		return float(g.get("fc", 1.0))
	var L := _situation(g, now)
	return float(L["forecast"])


## OCOKA bei GO (Vertrag 7.2, nur Auswahl aus den Leserdaten, ≤ 2 ms je Basis): drei Eröffnungen je Basis – MID (Hauptweg zur Mitte bis
## zum ersten Front-Ort mit hoher Deckung), FLANK (Flanken 1..map_flanks zur feindlichen Basis), LURK (Abfangort an der eigenen Front
## mit Deckung). {"base", "mid": {key, goal, goal_pos, route, via, side, value}, "flank": [..], "lurk": {..}, "us"}; leer ohne Graph.
func ocoka(base: int) -> Dictionary:
	if _ocoka_cache.has(base):
		return _ocoka_cache[base]
	var t0 := Time.get_ticks_usec()
	var out := {"base": base, "mid": {}, "flank": [], "lurk": {}, "us": 0}
	if _g_ok and base >= 0 and base < _bases.size() and _bases[base] is Dictionary:
		var b: Dictionary = _bases[base]
		var routes: Dictionary = b.get("routes", {}) if b.get("routes") is Dictionary else {}
		var front := _front_set(base)
		var foe_key := _first_foe_key(base, routes)
		var mid_path := _route_of(routes, "center", 0)
		if mid_path.size() < 2:
			mid_path = _route_of(routes, foe_key, 0)
		out["mid"] = _opening_on(mid_path, front, "MID")
		var flanks: Array = []
		for k in [1, 2]:
			var fp := _route_of(routes, foe_key, k)
			if fp.size() < 2:
				fp = _route_of(routes, "center", k)
			if fp.size() >= 2:
				var o := _opening_on(fp, front, "FLANK")
				o["side"] = _side_word(fp, mid_path)
				flanks.append(o)
		# E4a (2026-11-23), Vertrag E4 3.5: Eröffnung auf 4 Basen – OCOKA gegen ALLE Nachbarbasen (S6-Wege zu jeder Basis); die
		# Flanke mit dem höchsten Wert zuerst. Zwei Basen: unverändert (nur die eine Feindbasis).
		if (_world.get("foe_bases", []) as Array).size() >= 2:
			for fb in (_world.get("foe_bases", []) as Array):
				var key2 := "base:%d" % int(fb)
				if key2 == foe_key or not routes.has(key2):
					continue
				var fp2 := _route_of(routes, key2, 1)
				if fp2.size() < 2:
					fp2 = _route_of(routes, key2, 0)
				if fp2.size() >= 2:
					var o2 := _opening_on(fp2, front, "FLANK")
					o2["side"] = _side_word(fp2, mid_path)
					flanks.append(o2)
			flanks.sort_custom(func(x, y): return float((x as Dictionary).get("value", 0.0)) > float((y as Dictionary).get("value", 0.0)))
		out["flank"] = flanks
		out["lurk"] = _lurk_of(base, front)
	var us := Time.get_ticks_usec() - t0
	out["us"] = us
	_st["ocoka_us"] = maxi(int(_st["ocoka_us"]), us)
	_ocoka_cache[base] = out
	return out


## Plangruppe des Platzes (−1 = keiner)
func group_of(player: int) -> int:
	if not _seats.has(player):
		return -1
	return int((_seats[player] as Dictionary).get("group", -1))


func stats() -> Dictionary:
	var out := _st.duplicate()
	out["groups"] = _groups.size()
	out["seats"] = _seats.size()
	var infl_us := 0
	var infl_max := 0
	var infl_n := 0
	for gid in _groups.keys():
		var inf: Variant = (_groups[gid] as Dictionary).get("infl")
		if inf is Object and (inf as Object).has_method("stats"):
			var s: Dictionary = (inf as Object).call("stats")
			infl_us += int(s.get("us_total", 0))
			infl_max = maxi(infl_max, int(s.get("us_max", 0)))
			infl_n += int(s.get("frames", 0))
	out["infl"] = {"us_total": infl_us, "us_max": infl_max, "frames": infl_n}
	return out


# ==============================================================================
#  DIRECTOR-SEITE (nur bot_director.gd ruft das)
# ==============================================================================

## Gruppen-Ids aufsteigend
func groups() -> Array:
	var out: Array = _groups.keys()
	out.sort()
	return out


func plan_due(group: int, now_ms: int) -> bool:
	return not _stopped and _groups.has(group) and now_ms >= int((_groups[group] as Dictionary)["next_plan_ms"])


func infl_due(group: int, now_ms: int) -> bool:
	return not _stopped and _g_ok and _groups.has(group) and now_ms >= int((_groups[group] as Dictionary)["next_infl_ms"])


## Einfluss der Gruppe aufbauen (1 Hz, Director-Reigen): Gruppenblick + eigene Agenten der Gruppe + Teamkameraden
func infl_tick(group: int, now_ms: int) -> void:
	if not _groups.has(group):
		return
	var g: Dictionary = _groups[group]
	g["next_infl_ms"] = now_ms + int(_perf.get("infl_ms", 1000))
	var inf: Variant = g.get("infl")
	if not (inf is Object) or _sense == null:
		return
	var view: Array = _sense.call("foes_for", int(g["main"]), now_ms)
	var own: Array = []
	for p in (g["seats"] as Array):
		own.append_array(_own_of(int(p)))
	if _sense.has_method("mates"):
		var m: Variant = _sense.call("mates")
		if m is Array:
			own.append_array(m)
	var t0 := Time.get_ticks_usec()
	# JAGD+LEBEN (2026-11-24), K3: erinnerte Polizei als eigene Schicht (Wege und Zielwahl meiden sie; das Gefahrenfeld der Truppführer
	# bleibt ohne, sonst gingen sie bei Polizei in Sprüngen statt zu rennen)
	(inf as Object).call("build", view, own, now_ms, _cop_layer(g, now_ms))
	_st["infl_builds"] += 1
	_st["us_infl_max"] = maxi(int(_st["us_infl_max"]), Time.get_ticks_usec() - t0)


## Nach jedem Sinnestakt des Teams (5 Hz): Ereignisse aus dem Gruppenblick (Kontakt neu, IMPOSSIBLE neue Sichtung), eigener Verlust,
## Pings. Zieht den Plan-Takt vor; Ereignisse ohne Verzug in foes_for erst nach react_s.
func sense_ticked(now_ms: int) -> void:
	if _stopped or _sense == null:
		return
	# PAKET BTS (2026-11-24), Vertrag 2.3 (b) (Befund B3: HOLD↔RETREAT im Takt der SD-Ortung): solange ein Sweep öffentlich angezeigt
	# wird, deckt er alle auf – das ist kein Kontakt. Der ganze Sicht-/Kontaktteil ruht (vis_ids, contact, last_vis_ms, quiet_ms bleiben)
	var sweep_on: bool = _sense.has_method("sweep_window") and bool(_sense.call("sweep_window", now_ms))
	for gid in _groups.keys():
		var g: Dictionary = _groups[gid]
		_refresh_main(g)   # MP-PRÜFUNG (2026-11-30): MAIN-Platz ausgelöscht → Gruppenblick vom lebenden Platz
		if not sweep_on:
			var view: Array = _sense.call("foes_for", int(g["main"]), now_ms)
			var vis := {}
			for e in view:
				var ed: Dictionary = e
				if bool(ed.get("visible", false)) and not bool(ed.get("dead", false)):
					vis[int(ed.get("id", 0))] = true
			var had: Dictionary = g["vis_ids"]
			if not vis.is_empty():
				g["last_vis_ms"] = now_ms
				g["quiet_ms"] = now_ms   # PAKET BTS (2026-11-24), 2.3 (c): echte Sichtung beendet die Stille
				if not bool(g["contact"]):
					g["contact"] = true
					g["contact_ms"] = now_ms
					_due(g, now_ms, "CONTACT")
				elif had.is_empty():
					_due(g, now_ms, "CONTACT")
				elif str(g["level"]) == "impossible":
					for id in vis.keys():
						if not had.has(id):
							_due(g, now_ms, "SEEN")
							break
			g["vis_ids"] = vis
		var alive := 0
		for p in (g["seats"] as Array):
			alive += _own_of(int(p)).size()
		if alive < int(g["own_alive"]):
			_due(g, now_ms + _react_ms(g), "LOSS")
			g["urgent"] = true   # PAKET BTS (2026-11-24), 2.3 (a): eigener Verlust ist dringend (durch Haltezeit und Kappe)
		g["own_alive"] = alive
		# Pings (öffentlich, ohne Id): neuer fremder Ping → Plan; eigene Lage gepingt → HARD/IMPOSSIBLE verlegen
		# PAKET BTS (2026-11-24), 2.3 (b): nur UPLINK PING (kind "ping") ist ein Anlass – Sweeps zählen nur als Information in _info
		var newest := int(g["ping_seen_ms"])
		for pg in _foe_pings(int(g["main"])):
			if str((pg as Dictionary).get("kind", "ping")) != "ping":
				continue
			newest = maxi(newest, int((pg as Dictionary).get("t_ms", 0)))
		if newest > int(g["ping_seen_ms"]):
			g["ping_seen_ms"] = newest
			var use_p := float(g["row"].get("public_use", 1.0))
			if use_p < 1.0 and _roll() >= use_p:
				(g["ping_ignored"] as Dictionary)[newest] = true   # EASY nutzt einen Ping nur mit 50 % (Z. 7)
			else:
				_due(g, now_ms + _react_ms(g), "PING")
		var own_p := int(_sense.call("own_pinged_ms")) if _sense.has_method("own_pinged_ms") else 0
		if own_p > int(g["pinged_seen_ms"]):
			g["pinged_seen_ms"] = own_p
			# eigene Pingmitte = eigene Lage beim Ping (öffentlich angezeigt); HOLD weicht ihr aus
			var c := _group_center(g)
			g["own_ping_pos"] = c
			g["own_ping_ms"] = now_ms
			var rule: Variant = _plan_const("PING_MOVE", {}).get(str(g["level"]))
			# JAGD+LEBEN (2026-11-24), F1 (SANCTUM: Verlegung per HOLD hielt HARD an der Basis): im 1v1 keine Verlegung über HOLD – der
			# Gegner kennt die Lage ohnehin, die Jagd auf seinen Ping (_score_HUNT) bringt den Trupp weg vom gepingten Ort
			if rule is Dictionary and bool(g.get("duel", false)):
				rule = null
				_st["duel_no_relocate"] += 1
			if rule is Dictionary:
				# PAKET BTS (2026-11-24), 2.3 (b): Verlegefenster um die Haltezeit länger, damit die Verlegung sie überlebt
				var hold_ms := int(maxf(float(_fixed.get("plan_hold_s", 8.0)), float(g["row"].get("plan_min_s", 4.0))) * 1000.0)
				g["relocate"] = {"from": c, "min_m": float((rule as Dictionary).get("min_m", 40.0)),
						"until_ms": now_ms + int(float((rule as Dictionary).get("within_s", 5.0)) * 1000.0) + 8000 + hold_ms}
				_due(g, now_ms + _react_ms(g), "PINGED")


## Prüfstand (debug_solo): jeder Platz eine eigene Gruppe, keine Bündelung über die Tafel
func set_solo(on: bool) -> void:
	_solo = on
	_rebuild_groups(_now())


## Prüfstand (debug_force): Methode erzwingen ("" = aus)
func force(player: int, method: String) -> void:
	if method == "":
		_forced.erase(player)
	else:
		_forced[player] = method
	var gid := group_of(player)
	if gid >= 0:
		_due(_groups[gid], _now(), "FORCED")


## Prüfstand (debug_lane): Ziele nur im Kreis (radius ≤ 0 = aus)
func set_lane(player: int, center: Vector3, radius: float) -> void:
	if radius <= 0.0 or not center.is_finite():
		_lanes.erase(player)
	else:
		_lanes[player] = {"c": center, "r": radius}
	var gid := group_of(player)
	if gid >= 0:
		_due(_groups[gid], _now(), "LANE")


## Prüfstand (debug_reset): Pläne des Platzes und seiner Gruppe vergessen
func reset_seat(player: int) -> void:
	if not _seats.has(player):
		return
	var s: Dictionary = _seats[player]
	s["method"] = ""
	s["role"] = ""
	s["goal"] = -1
	s["goal_pos"] = Vector3.INF
	s["route"] = PackedInt32Array()
	s["opening"] = ""
	s["changes"] = []
	var gid := group_of(player)
	if gid >= 0:
		var g: Dictionary = _groups[gid]
		g["method"] = ""
		g["method_since_ms"] = _now()
		g["contact"] = false
		g["vis_ids"] = {}
		g["relocate"] = {}
		g["pincer"] = {}
		g["heard_roll"] = {}
		g["third"] = {}   # MP-PRÜFUNG (2026-11-30): THIRD-Merker samt arrived_ms/struck vergessen
		_target["lock_team"] = 0   # MP-PRÜFUNG (2026-11-30): gehaltene THIRD-Zielseite vergessen
		_target["lock_until"] = 0
		# PAKET BTS (2026-11-24), 2.3 (a)/(c): Stille-Uhr (QUIET-HUNT), Ping-Jagd und dringender Wechsel wie bei einer neuen Gruppe
		g["quiet_ms"] = _now()
		g["hunt_ping"] = false
		g["urgent"] = false
		_due(g, _now(), "RESET")


## Platzdaten für Protokoll und Prüfstand (Director): Methode, Rolle, Ziel, Gruppe, Wechsel
func seat_info(player: int) -> Dictionary:
	if not _seats.has(player):
		return {}
	var s: Dictionary = _seats[player]
	return {"method": str(s["method"]), "role": str(s["role"]), "goal": int(s["goal"]), "group": int(s["group"]),
			"plan_changes": int(s["plan_changes"]), "opening": str(s["opening"]), "level": str(s["level"])}


## Hilfen für Truppführer (freiwillig, nur Daten der eigenen Gruppe): Kantengewichte und Gefahr am Knoten
func edge_mul_for(player: int, alpha: float, gamma: float) -> PackedFloat32Array:
	var inf := _infl_of(player)
	if inf == null:
		return PackedFloat32Array()
	return inf.call("edge_mul", alpha, gamma)


func danger_at(player: int, node: int) -> float:
	var inf := _infl_of(player)
	if inf == null:
		return 0.0
	return float(inf.call("danger_at", node))


# ==============================================================================
#  PLÄTZE UND GRUPPEN
# ==============================================================================

func _put_seat(seat: Dictionary, now: int) -> void:
	var p := int(seat.get("player", 0))
	if p <= 0:
		return
	var row: Dictionary = seat.get("row", {}) if seat.get("row") is Dictionary else {}
	if _seats.has(p):
		var s: Dictionary = _seats[p]
		s["level"] = str(seat.get("level", s["level"]))
		s["row"] = row
		s["li"] = _level_index(str(s["level"]))
		return
	_seats[p] = {"player": p, "level": str(seat.get("level", "medium")), "li": _level_index(str(seat.get("level", "medium"))),
			"row": row, "base": int(seat.get("base", -1)), "agents": int(seat.get("agents", 4)), "group": -1, "method": "",
			"role": "", "goal": -1, "goal_pos": Vector3.INF, "route": PackedInt32Array(), "opening": "", "changes": [],
			"plan_changes": 0, "since_ms": now}


func _rebuild_groups(now: int) -> void:
	var members := {}
	var players: Array = _seats.keys()
	players.sort()
	for p in players:
		var s: Dictionary = _seats[p]
		var gid := _group_key(s)
		if not members.has(gid):
			members[gid] = []
		(members[gid] as Array).append(int(p))
		s["group"] = gid
	for gid in _groups.keys():
		if not members.has(gid):
			_groups.erase(gid)
	var k := 0
	var keys: Array = members.keys()
	keys.sort()
	for gid in keys:
		var list: Array = members[gid]
		var first: Dictionary = _seats[int(list[0])]
		if not _groups.has(gid):
			_groups[gid] = _new_group(int(gid), str(first["level"]), first["row"], now, k)
		var g: Dictionary = _groups[gid]
		g["seats"] = list
		g["level"] = str(first["level"])
		g["li"] = int(first["li"])
		g["row"] = first["row"]
		g["main"] = _main_seat(list)
		k += 1


func _new_group(gid: int, level: String, row: Dictionary, now: int, k: int) -> Dictionary:
	var inf: Object = null
	if ResourceLoader.exists(INFLUENCE_PATH):
		var scr: Variant = load(INFLUENCE_PATH)
		if scr is Script and (scr as Script).can_instantiate():
			inf = (scr as Script).new()
			inf.call("setup", _graph, _team)
			# E4a (2026-11-23), Vertrag E4 5.5: Stadtfaktor und eigene Platz-Fraktion (nur ALIGNED; vom Director, world_of)
			if inf.has_method("set_city"):
				inf.call("set_city", float(_world.get("city_factor", 1.0)), str(_world.get("own_faction", "")),
						float(_fixed.get("aligned_halo", 1.5)))
	var plan_ms := int(float(row.get("plan_s", 2.0)) * 1000.0)
	return {"id": gid, "level": level, "li": _level_index(level), "row": row, "seats": [], "main": 0, "infl": inf,
			"method": "", "method_since_ms": now, "next_plan_ms": now + (k * 137) % maxi(plan_ms, 1),
			"next_infl_ms": now + 250 + k * 211, "due_why": "", "contact": false, "contact_ms": -1, "vis_ids": {},
			"last_vis_ms": -100000, "own_alive": 0, "ping_seen_ms": 0, "ping_ignored": {}, "pinged_seen_ms": 0, "relocate": {},
			"pincer": {}, "heard_roll": {}, "fc": 1.0, "fc_ms": -100000, "failed": false, "sync_key": "", "sync_ms": 0,
			# PAKET BTS (2026-11-24), 2.3: letzte echte Sichtung (QUIET-HUNT), dringender Wechsel (LOSS), HUNT nach Ping bzw. Stille
			"quiet_ms": now, "urgent": false, "hunt_ping": false}


## Gruppenschlüssel: gleiche Stufe = eine Gruppe (100 + Stufenzahl); EASY (board_delay_s < 0) und debug_solo: der Platz allein
func _group_key(s: Dictionary) -> int:
	var row: Dictionary = s["row"]
	if _solo or float(row.get("board_delay_s", 0.0)) < 0.0:
		return int(s["player"])
	return 100 + int(s["li"])


## MAIN = Platz mit den meisten lebenden Agenten, dann kleinste Nummer
func _main_seat(list: Array) -> int:
	var best := int(list[0])
	var best_n := -1
	for p in list:
		var n := _own_of(int(p)).size()
		if n == 0 and _seats.has(int(p)):
			n = 0
		if n > best_n or (n == best_n and int(p) < best):
			best = int(p)
			best_n = n
	return best


func _due(g: Dictionary, at_ms: int, why: String) -> void:
	if at_ms < int(g["next_plan_ms"]):
		g["next_plan_ms"] = at_ms
	if why != "" and str(g.get("due_why", "")) == "":
		g["due_why"] = why


func _forced_of(g: Dictionary) -> String:
	for p in (g["seats"] as Array):
		if _forced.has(int(p)):
			return str(_forced[int(p)])
	return ""


# ==============================================================================
#  LAGE (je Plan-Takt; Feinde NUR aus foes_for/heard/pings/possible)
# ==============================================================================

func _situation(g: Dictionary, now: int) -> Dictionary:
	var main := int(g["main"])
	var row: Dictionary = g["row"]
	var view: Array = _sense.call("foes_for", main, now) if _sense != null else []
	var vis: Array = []
	var mem: Array = []
	for e in view:
		var ed: Dictionary = e
		if bool(ed.get("dead", false)):
			continue
		if bool(ed.get("visible", false)):
			vis.append(ed)
		else:
			mem.append(ed)
	var own: Array = []
	var centers := {}
	for p in (g["seats"] as Array):
		var st := _own_of(int(p))
		own.append_array(st)
		centers[int(p)] = _center_of(st)
	var c := _center_of(own)
	var spread := 0.0
	for o in own:
		var op: Vector3 = _v3(o, "pos")
		if op.is_finite() and c.is_finite():
			spread = maxf(spread, op.distance_to(c) * 2.0)
	var lp := 0.0
	var lp_max := 0.0
	var low := 0
	for o in own:
		var od: Dictionary = o
		var a := float(od.get("lp", 0.0))
		var m := maxf(float(od.get("lp_max", LP_REF)), 1.0)
		lp += a
		lp_max += m
		if a / m <= float(_plan_const("RETREAT_LP", 0.35)):
			low += 1
	var sc: Dictionary = _sense.call("score") if _sense != null and _sense.has_method("score") else {}
	var teams: Dictionary = sc.get("teams", {}) if sc.get("teams") is Dictionary else {}
	var foe_alive := 0
	var foe_teams: Array = []
	var team_of := {}
	for t in teams.keys():
		var td: Dictionary = teams[t]
		for q in (td.get("players", []) as Array):
			team_of[int(q)] = int(t)
		if int(t) == _team:
			continue
		if not bool(td.get("out", false)):
			foe_alive += int(td.get("alive", 0))
			foe_teams.append(int(t))
	var own_team_alive := int((teams.get(_team, {}) as Dictionary).get("alive", own.size())) if teams.has(_team) else own.size()
	var L := {"now": now, "t_s": float(now) / 1000.0, "main": main, "vis": vis, "mem": mem, "own": own, "centers": centers,
			"center": c, "spread": spread, "lp": lp, "lp_max": lp_max, "low": low, "foe_alive": foe_alive, "foe_teams": foe_teams,
			"team_of": team_of, "own_team_alive": own_team_alive, "time_left": int(sc.get("time_left", -1)),
			"sd": bool(sc.get("sd", false)), "contact": not vis.is_empty()}
	# PAKET BTS (2026-11-24), Vertrag 2.3 (b): im öffentlichen Sweep-Fenster gilt die Sicht VOR dem Sweep als Kontakt (vis bleibt
	# Information); (c) QUIET-HUNT: quiet_hunt_s ohne echte Sichtung und kein Kontakt
	if _sense != null and _sense.has_method("sweep_window") and bool(_sense.call("sweep_window", now)):
		L["contact"] = not (g["vis_ids"] as Dictionary).is_empty()
	L["quiet_s"] = float(now - int(g.get("quiet_ms", now))) / 1000.0
	# JAGD+LEBEN (2026-11-24), F1 (SANCTUM 1v1: erster Kontakt 104,6 s): 1v1 = zwei Seiten mit je EINEM Spieler (öffentlich: Lobby und
	# Wertungszeile); große Karte = öffentliche Startplätze ≥ BIG_MAP_M auseinander → stille Jagd schon nach QUIET_BIG_S
	var own_pl := ((teams.get(_team, {}) as Dictionary).get("players", []) as Array).size() if teams.has(_team) else 0
	var foe_pl := 0
	for ft in foe_teams:
		foe_pl += ((teams.get(ft, {}) as Dictionary).get("players", []) as Array).size()
	L["duel"] = not _ffa and foe_teams.size() == 1 and own_pl == 1 and foe_pl == 1
	g["duel"] = L["duel"]
	var quiet_lim := float(_fixed.get("quiet_hunt_s", 45.0))
	if _big_map():
		quiet_lim = minf(quiet_lim, float(_plan_const("QUIET_BIG_S", 25.0)))
	L["quiet"] = not bool(L["contact"]) and float(L["quiet_s"]) >= quiet_lim
	# JAGD+LEBEN (2026-11-24), K3: eigene Fahndung (die Anzeige, die ein Mensch für seine Agenten sieht) und erinnerte Polizei – vor
	# der Zielwahl, die Ziele bei der Polizei meidet
	L["wanted"] = _group_wanted(g)
	L["cops"] = _cops(now)
	# E4a (2026-11-23), Vertrag E4 3.5: Gefechte anderer Seiten und Zielseite (1 Hz) vor der Information
	L["fights"] = _sense.fights(main) if _ffa and _sense != null and _sense.has_method("fights") else []
	L["target_team"] = 0
	if _ffa:
		_pick_target(g, L, now)
		L["target_team"] = int(_target["team"])
	L["info"] = _info(g, L, now)
	L["forecast"] = _forecast_of(g, L)
	L["forecast_t"] = _forecast_vs(g, L, int(L["target_team"])) if int(L["target_team"]) > 0 else float(L["forecast"])
	g["fc"] = L["forecast"]
	g["fc_ms"] = now
	L["ahead"] = _ahead(L)
	L["press"] = int(L["time_left"]) >= 0 and int(L["time_left"]) <= int(_plan_const("HOLD_REST_S", 90.0)) \
			and int(g["li"]) >= 1
	L["courage"] = float(row.get("courage_mode", 0.9)) if (bool(L["sd"]) or bool(L["press"])) else float(row.get("courage", 0.9))
	return L


## Frischeste Information: Sichtung (jetzt bzw. Erinnerung), fremder Ping, Gehörtes (Z. 9: nur mit fooled_p oder bestätigt)
func _info(g: Dictionary, L: Dictionary, now: int) -> Dictionary:
	var best := {"age_s": INF, "pos": Vector3.INF, "kind": "", "player": 0}
	var c: Vector3 = L["center"]
	var best_d := INF
	var tt := int(L.get("target_team", 0))   # E4a (2026-11-23), 3.5: im FFA nur Information über die Zielseite
	for e in (L["vis"] as Array):
		if _ffa and int((e as Dictionary).get("team", 0)) != tt:
			continue
		var p: Vector3 = _v3(e, "pos")
		var d := p.distance_to(c) if c.is_finite() and p.is_finite() else 0.0
		if p.is_finite() and d < best_d:
			best_d = d
			best = {"age_s": 0.0, "pos": p, "kind": "SEEN", "player": int((e as Dictionary).get("player", 0))}
	if best["kind"] == "":
		for e in (L["mem"] as Array):
			var ed: Dictionary = e
			if _ffa and int(ed.get("team", 0)) != tt:
				continue
			var age := maxf(0.0, float(now - int(ed.get("seen_ms", now))) / 1000.0)
			var p2: Vector3 = _v3(ed, "pos")
			if p2.is_finite() and age < float(best["age_s"]):
				best = {"age_s": age, "pos": p2, "kind": "SEEN", "player": int(ed.get("player", 0))}
	var ignored: Dictionary = g["ping_ignored"]
	for pg in _foe_pings(int(L["main"])):
		var pd: Dictionary = pg
		var t := int(pd.get("t_ms", 0))
		if ignored.has(t) or (_ffa and int(pd.get("team", 0)) != tt):
			continue
		var age2 := maxf(0.0, float(now - t) / 1000.0)
		var pp: Vector3 = _v3(pd, "pos")
		if pp.is_finite() and age2 < float(best["age_s"]):
			best = {"age_s": age2, "pos": pp, "kind": "UPLINK PING", "player": int(pd.get("player", 0))}
	# E4a (2026-11-23), Vertrag E4 3.5: im FFA ist Gehörtes die Lärmregel EASY/MEDIUM (direkt auf den Lärm, nur ohne Zielseite);
	# HARD+ wertet Lärm über sense.fights als Drittpartei (THIRD)
	if _sense != null and _sense.has_method("heard") and (not _ffa or (tt == 0 and int(g["li"]) < 2)):
		var rolls: Dictionary = g["heard_roll"]
		for h in (_sense.call("heard", int(L["main"])) as Array):
			var hd: Dictionary = h
			var th := int(hd.get("t_ms", 0))
			var age3 := maxf(0.0, float(now - th) / 1000.0)
			var hp: Vector3 = _v3(hd, "pos")
			if not hp.is_finite() or age3 >= float(best["age_s"]):
				continue
			var ok := false
			var bp: Vector3 = best["pos"]
			if bp.is_finite() and bp.distance_to(hp) <= CONFIRM_M and float(best["age_s"]) <= CONFIRM_S:
				ok = true   # bestätigt durch Sichtung/Ping
			else:
				if not rolls.has(th):
					rolls[th] = _roll() < float(g["row"].get("fooled_p", 0.7))
				ok = bool(rolls[th])
			if ok:
				best = {"age_s": age3, "pos": hp, "kind": "SHOTS HEARD", "player": 0}
		if rolls.size() > 64:
			rolls.clear()
	return best


## Fremde öffentliche Pings (ohne Agenten-Id)
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K16: Pings tragen das Team (Teamebene, "player" 0) → Filter „Team ≠ eigenes“. Fehlt "team",
## gilt der alte Weg: Spieler des Pings in einem fremden Team (Teams aus der öffentlichen Wertung)
func _foe_pings(main: int) -> Array:
	var out: Array = []
	if _sense == null or not _sense.has_method("pings"):
		return out
	var mine := {}
	var mine_read := false
	for pg in (_sense.call("pings", main) as Array):
		if not (pg is Dictionary):
			continue
		var pd: Dictionary = pg
		if pd.has("team"):
			if int(pd["team"]) != _team:
				out.append(pd)
			continue
		if not mine_read:
			mine_read = true
			var sc: Dictionary = _sense.call("score") if _sense.has_method("score") else {}
			var teams: Dictionary = sc.get("teams", {}) if sc.get("teams") is Dictionary else {}
			if teams.has(_team):
				for q in ((teams[_team] as Dictionary).get("players", []) as Array):
					mine[int(q)] = true
		if not mine.has(int(pd.get("player", 0))):
			out.append(pd)
	return out


## Eigener Ping-Ort (letzter Ping eines Spielers des eigenen Teams) – HOLD weicht ihm aus
func _own_ping_pos(main: int) -> Vector3:
	if _sense == null or not _sense.has_method("pings"):
		return Vector3.INF
	var sc: Dictionary = _sense.call("score") if _sense.has_method("score") else {}
	var teams: Dictionary = sc.get("teams", {}) if sc.get("teams") is Dictionary else {}
	if not teams.has(_team):
		return Vector3.INF
	var mine: Array = (teams[_team] as Dictionary).get("players", [])
	var best_t := -1
	var out := Vector3.INF
	for pg in (_sense.call("pings", main) as Array):
		var pd: Dictionary = pg
		if mine.has(int(pd.get("player", 0))) and int(pd.get("t_ms", 0)) > best_t:
			best_t = int(pd.get("t_ms", 0))
			out = _v3(pd, "pos")
	return out


func _forecast_of(g: Dictionary, L: Dictionary) -> float:
	var c: Vector3 = L["center"]
	var known: Array = []
	known.append_array(L["vis"])
	known.append_array(L["mem"])
	var near_d := D_REF
	for e in known:
		var p: Vector3 = _v3(e, "pos")
		if p.is_finite() and c.is_finite():
			near_d = minf(near_d, p.distance_to(c))
	# eigene Seite: Gruppe echt, übrige eigene Teamagenten aus den öffentlichen Lebenden und hp_of(eigenes Team)
	var own_dps := 0.0
	var own_lp := 0.0
	for o in (L["own"] as Array):
		var od: Dictionary = o
		own_dps += _dps(str(od.get("weapon", "uzi")), near_d)
		own_lp += float(od.get("lp", 0.0))
	var rest := maxi(0, int(L["own_team_alive"]) - (L["own"] as Array).size())
	if rest > 0:
		var team_lp := float(_sense.call("hp_of", _team)) if _sense != null and _sense.has_method("hp_of") else -1.0
		var rest_lp := (team_lp - own_lp) if team_lp >= 0.0 else LP_REF * rest
		own_lp += maxf(rest_lp, LP_REF * 0.25 * rest)
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K6: übrige eigene Teamagenten beim selben Abstand wie die Gruppe (near_d statt D_REF)
		own_dps += _dps("uzi", near_d) * rest
	# fremde Seite: bekannte mit hp_est, übrige öffentliche Lebende voll
	var foe_dps := 0.0
	var foe_lp := 0.0
	var known_n := 0
	for e in known:
		var ed: Dictionary = e
		var p2: Vector3 = _v3(ed, "pos")
		var d := p2.distance_to(c) if p2.is_finite() and c.is_finite() else D_REF
		foe_dps += _dps(str(ed.get("weapon", "uzi")) if str(ed.get("weapon", "")) != "" else "uzi", d)
		foe_lp += clampf(float(ed.get("hp_est", 1.0)), 0.05, 1.0) * LP_REF
		known_n += 1
	var unseen := maxi(0, int(L["foe_alive"]) - known_n)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K6: Ungesehene beim selben Abstand wie die eigene Seite (near_d statt D_REF) – bei gleichen
	# Kräften ≈ 1,0, ohne neue Information zu lesen (vorher war die Vorhersage zum Feind hin verzerrt)
	foe_dps += _dps("uzi", near_d) * unseen
	foe_lp += LP_REF * unseen
	var s_own := own_dps * own_lp
	var s_foe := foe_dps * foe_lp
	if str(g["level"]) == "impossible":
		if _in_cover(L["own"] as Array):
			s_own *= 1.3
		if _higher(L["own"] as Array, known):
			s_own *= 1.1
	if s_foe <= 0.0001:
		return FORECAST_CAP if s_own > 0.0 else 1.0
	return clampf(s_own / s_foe, 0.0, FORECAST_CAP)


## Zeit im Rücken (A12): mehr Lebende, bei Gleichstand die eigene LP gegen die geschätzte fremde (nur hp_est + volle LP der übrigen)
func _ahead(L: Dictionary) -> int:
	var own_n := int(L["own_team_alive"])
	var foe_n := int(L["foe_alive"])
	if own_n != foe_n:
		return 1 if own_n > foe_n else -1
	var team_lp := float(_sense.call("hp_of", _team)) if _sense != null and _sense.has_method("hp_of") else float(L["lp"])
	var foe_lp := 0.0
	var known_n := 0
	for e in (L["vis"] as Array) + (L["mem"] as Array):
		foe_lp += clampf(float((e as Dictionary).get("hp_est", 1.0)), 0.05, 1.0) * LP_REF
		known_n += 1
	foe_lp += LP_REF * maxi(0, foe_n - known_n)
	if absf(team_lp - foe_lp) < LP_REF * 0.1:
		return 0
	return 1 if team_lp > foe_lp else -1


# ==============================================================================
#  PLANWAHL (Z. 11) UND METHODENLOGIK (_pre_/_score_/_done_/_fail_<id>, Vertrag 7.3)
# ==============================================================================

func _choose(g: Dictionary, L: Dictionary, exclude: String) -> String:
	var li := int(g["li"])
	var row: Dictionary = g["row"]
	var cur := str(g["method"])
	var pick := str(row.get("plan_pick", "top2"))
	var inertia := float(row.get("plan_inertia", 0.15)) * _inertia_mul(g, int(L["now"]))
	var fb: Array = _plan_const("FALLBACK_METHODS", ["REGROUP", "HUNT", "HOLD", "RETREAT"])
	var cands: Array = []
	for m in _methods:
		var md: Dictionary = m
		var id := str(md.get("id", ""))
		if id == "" or id == exclude or int(md.get("min_level", 99)) > li:
			continue
		if not _g_ok and not fb.has(id):
			continue
		if not _pre(id, g, L):
			continue
		var sc := _score(id, g, L)
		if id == cur:
			sc += inertia
		if pick == "counter":
			sc += _counter_bonus(id, g, L)
		cands.append([id, sc])
	if cands.is_empty():
		return cur if cur != "" and cur != exclude else "HOLD"
	cands.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	match pick:
		"top3":
			return _weighted(cands, 3, true)
		"top2":
			return _weighted(cands, 2, false)
	return str(cands[0][0])


func _weighted(cands: Array, k: int, squared: bool) -> String:
	var n := mini(k, cands.size())
	var total := 0.0
	var w: Array = []
	for i in n:
		var v := maxf(float(cands[i][1]), 0.0)
		v = v * v if squared else v
		w.append(v)
		total += v
	if total <= 0.0:
		return str(cands[0][0])
	var r := _roll() * total
	for i in n:
		r -= float(w[i])
		if r <= 0.0:
			return str(cands[i][0])
	return str(cands[n - 1][0])


## PAKET BTS (2026-11-24), Vertrag 2.3 (a), Prüfbefund 2: harte Kappe – die Haltezeit allein erlaubte Wechsel bei 0/8/16/24 s (nach M23
## 40/56 s, also 6/min). Je Platz der Gruppe MIT lebenden Agenten: ≥ CHANGES_MAX Wechsel im Fenster → kein nicht dringender Methoden-
## wechsel bis der älteste der letzten CHANGES_MAX aus dem Fenster fällt. Rückgabe die späteste solche Marke (Bot-Uhr), sonst 0.
func _cap_until(g: Dictionary, now: int) -> int:
	var out := 0
	for p in (g["seats"] as Array):
		if not _seats.has(int(p)) or _own_of(int(p)).is_empty():
			continue
		var ch: Array = (_seats[int(p)] as Dictionary)["changes"]
		var n := 0
		for t in ch:
			if now - int(t) <= CHANGES_WINDOW_MS:
				n += 1
		if n >= CHANGES_MAX and ch.size() >= CHANGES_MAX:
			out = maxi(out, int(ch[ch.size() - CHANGES_MAX]) + CHANGES_WINDOW_MS + 1)
	return out


## PAKET BTS (2026-11-24), Vertrag 2.3 (d): hat mindestens ein Platz der Gruppe lebende Agenten?
func _group_alive(g: Dictionary) -> bool:
	for p in (g["seats"] as Array):
		if not _own_of(int(p)).is_empty():
			return true
	return false


## M23: mehr als CHANGES_MAX Wechsel in der letzten Minute an einem Platz der Gruppe → Trägheit verdoppeln
func _inertia_mul(g: Dictionary, now: int) -> float:
	for p in (g["seats"] as Array):
		var ch: Array = (_seats[int(p)] as Dictionary)["changes"]
		var n := 0
		for t in ch:
			if now - int(t) <= CHANGES_WINDOW_MS:
				n += 1
		if n >= CHANGES_MAX:
			return 2.0
	return 1.0


## IMPOSSIBLE „counter“: +0,1 für die Methode, die die vorhergesagte Feindbewegung aus der Möglichkeitsmenge schneidet
func _counter_bonus(id: String, g: Dictionary, L: Dictionary) -> float:
	if not _g_ok or not ["HUNT", "HOLD", "PINCER"].has(id) or _sense == null or not _sense.has_method("possible_best"):
		return 0.0
	var nodes: Array = []
	for ft in (L["foe_teams"] as Array):
		var pb: Variant = _sense.call("possible_best", int(L["main"]), int(ft), 3)
		if pb is Array:
			for x in (pb as Array):
				var n := int((x as Dictionary).get("node", -1)) if x is Dictionary else int(x)
				if n >= 0 and n < _pos.size():
					nodes.append(n)
	if nodes.is_empty():
		return 0.0
	var bonus := float(_plan_const("COUNTER_BONUS", 0.1))
	if id == "HOLD":
		var here := _node_at(L["center"])
		if here >= 0 and bool(_has.get("sees", false)):
			for n in nodes:
				if bool(_graph.call("sees", here, int(n))):
					return bonus
		return 0.0
	var ip: Vector3 = (L["info"] as Dictionary)["pos"]
	if not ip.is_finite():
		return 0.0
	for n in nodes:
		if _pos[int(n)].distance_to(ip) <= 25.0:
			return bonus
	return 0.0


func _pre(id: String, g: Dictionary, L: Dictionary) -> bool:
	match id:
		"OPENING":
			return _pre_OPENING(g, L)
		"REGROUP":
			return _pre_REGROUP(g, L)
		"SCOUT":
			return _pre_SCOUT(g, L)
		"HOLD":
			return _pre_HOLD(g, L)
		"HUNT":
			return _pre_HUNT(g, L)
		"PINCER":
			return _pre_PINCER(g, L)
		"RETREAT":
			return _pre_RETREAT(g, L)
		"AMBUSH":
			return _pre_AMBUSH(g, L)
		"THIRD":
			return _pre_THIRD(g, L)
	return false


func _score(id: String, g: Dictionary, L: Dictionary) -> float:
	match id:
		"OPENING":
			return _score_OPENING(g, L)
		"REGROUP":
			return _score_REGROUP(g, L)
		"SCOUT":
			return _score_SCOUT(g, L)
		"HOLD":
			return _score_HOLD(g, L)
		"HUNT":
			return _score_HUNT(g, L)
		"PINCER":
			return _score_PINCER(g, L)
		"RETREAT":
			return _score_RETREAT(g, L)
		"AMBUSH":
			return _score_AMBUSH(g, L)
		"THIRD":
			return _base("THIRD")
	return 0.0


func _done(id: String, g: Dictionary, L: Dictionary) -> bool:
	match id:
		"OPENING":
			return _done_OPENING(g, L)
		"REGROUP":
			return _done_REGROUP(g, L)
		"SCOUT":
			return _done_SCOUT(g, L)
		"HOLD":
			return _done_HOLD(g, L)
		"HUNT":
			return _done_HUNT(g, L)
		"PINCER":
			return _done_PINCER(g, L)
		"RETREAT":
			return _done_RETREAT(g, L)
		"AMBUSH":
			return _done_AMBUSH(g, L)
		"THIRD":
			return _done_THIRD(g, L)
	return false


func _fail(id: String, g: Dictionary, L: Dictionary) -> bool:
	if bool(g.get("failed", false)):
		g["failed"] = false
		return true
	# eigene Lage gepingt (HARD/IMPOSSIBLE, Vertrag 7.3): wer steht, verlegt – stehende Methoden gelten als gescheitert, HOLD verlegt
	if _relocating(g, L) and ["OPENING", "REGROUP", "SCOUT"].has(id) and _all_arrived(g, L):
		return true
	match id:
		"OPENING":
			return _fail_OPENING(g, L)
		"REGROUP":
			return _fail_REGROUP(g, L)
		"SCOUT":
			return _fail_SCOUT(g, L)
		"HOLD":
			return _fail_HOLD(g, L)
		"HUNT":
			return _fail_HUNT(g, L)
		"PINCER":
			return _fail_PINCER(g, L)
		"RETREAT":
			return _fail_RETREAT(g, L)
		"AMBUSH":
			return _fail_AMBUSH(g, L)
		"THIRD":
			return _fail_THIRD(g, L)
	return false


# --- OPENING: bis erster Kontakt oder 40 s ---
func _pre_OPENING(g: Dictionary, L: Dictionary) -> bool:
	# JAGD+LEBEN (2026-11-24), F1 (SANCTUM: LURK → HOLD (PINGED) → wieder LURK an der Basis): die Eröffnung gibt es nur bis zur ersten
	# anderen Methode – nie zurück
	var cur := str(g["method"])
	if cur != "" and cur != "OPENING":
		return false
	return not bool(g["contact"]) and float(L["t_s"]) <= float(_plan_const("OPENING_UNTIL_S", 40.0))


func _score_OPENING(_g: Dictionary, _L: Dictionary) -> float:
	return _base("OPENING")


func _done_OPENING(g: Dictionary, L: Dictionary) -> bool:
	return bool(L["contact"]) or _all_arrived(g, L)


func _fail_OPENING(_g: Dictionary, _L: Dictionary) -> bool:
	return false


# --- REGROUP: Plätze bzw. Agenten > regroup_m auseinander oder LP-Summe < 50 % ---
func _pre_REGROUP(_g: Dictionary, L: Dictionary) -> bool:
	if bool(L["contact"]):
		return false
	var split := float(_fixed.get("regroup_m", _plan_const("REGROUP_SPLIT_M", 25.0)))
	return float(L["spread"]) > split or (float(L["lp_max"]) > 0.0 and float(L["lp"]) / float(L["lp_max"]) \
			< float(_plan_const("REGROUP_LP_SHARE", 0.5)))


func _score_REGROUP(_g: Dictionary, _L: Dictionary) -> float:
	return _base("REGROUP")


func _done_REGROUP(_g: Dictionary, L: Dictionary) -> bool:
	return float(L["spread"]) <= float(_plan_const("REGROUP_DONE_M", 15.0))


func _fail_REGROUP(_g: Dictionary, L: Dictionary) -> bool:
	return bool(L["contact"])


# --- SCOUT: keine Information jünger als memory_s ---
func _pre_SCOUT(g: Dictionary, L: Dictionary) -> bool:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K9: SCOUT erst nach der Eröffnung (Kontakt oder OPENING_UNTIL_S) – sonst pendelte MEDIUM
	# alle 4 s OPENING ↔ SCOUT (5,83 Wechsel/min) samt Rücklauf zum Basis-Wegpunkt
	return _g_ok and float((L["info"] as Dictionary)["age_s"]) > float(g["row"].get("memory_s", 15.0)) and not bool(L["contact"]) \
			and not _pre_OPENING(g, L)


func _score_SCOUT(_g: Dictionary, _L: Dictionary) -> float:
	return _base("SCOUT")


func _done_SCOUT(_g: Dictionary, L: Dictionary) -> bool:
	return bool(L["contact"]) or float((L["info"] as Dictionary)["age_s"]) <= float(_plan_const("FRESH_S", 10.0))


func _fail_SCOUT(_g: Dictionary, _L: Dictionary) -> bool:
	return false


# --- HOLD: mehr Lebende und ≤ 90 s Rest, oder SUDDEN DEATH mit Vorsprung (Zeit im Rücken: vorn HOLD) ---
func _pre_HOLD(g: Dictionary, L: Dictionary) -> bool:
	if _forced_hold(L) or _relocating(g, L):
		return true
	var tl := int(L["time_left"])
	var ahead := int(L["ahead"]) > 0
	return ahead and ((tl >= 0 and tl <= int(_plan_const("HOLD_REST_S", 90.0))) or bool(L["sd"]))


func _score_HOLD(g: Dictionary, L: Dictionary) -> float:
	var own_n := float(L["own_team_alive"])
	var foe_n := float(L["foe_alive"])
	var lead := clampf((own_n - foe_n) / maxf(maxf(own_n, foe_n), 1.0), 0.0, 1.0)
	return 0.4 + 0.4 * lead + (0.6 if _relocating(g, L) else 0.0)


## Verlegen nach eigenem Ping läuft (HARD binnen 5 s ≥ 40 m, IMPOSSIBLE sofort ≥ 20 m)
func _relocating(g: Dictionary, L: Dictionary) -> bool:
	var r: Dictionary = g["relocate"]
	return not r.is_empty() and int(L["now"]) <= int(r.get("until_ms", 0))


func _done_HOLD(_g: Dictionary, L: Dictionary) -> bool:
	return int(L["ahead"]) < 0


func _fail_HOLD(_g: Dictionary, _L: Dictionary) -> bool:
	return false


# --- HUNT: Information frisch und Vorhersage ≥ Mut (Zeit im Rücken: hinten HUNT, MEDIUM+) ---
func _pre_HUNT(_g: Dictionary, L: Dictionary) -> bool:
	# PAKET BTS (2026-11-24), Vertrag 2.3 (c) (Befund T3: ohne Information blieb die CPU passiv): nach quiet_hunt_s Stille jagen (auch FFA)
	if bool(L.get("quiet", false)):
		return true
	var info: Dictionary = L["info"]
	var age := float(info["age_s"])
	var fresh := float(_plan_const("FRESH_S", 10.0))
	# E4a (2026-11-23), Vertrag E4 3.5: im FFA nur mit Zielseite (U ≥ u_attack) und Vorhersage GEGEN sie ≥ Mut – oder die Lärmregel
	# EASY/MEDIUM (Information „SHOTS HEARD“ ohne Zielseite)
	if _ffa:
		if int(L["target_team"]) > 0:
			return age <= fresh and float(L["forecast_t"]) >= float(L["courage"])
		return str(info.get("kind", "")) == "SHOTS HEARD" and age <= fresh
	if bool(L["press"]) and int(L["ahead"]) < 0:
		return age <= fresh * 3.0 or not _foe_start_pos().is_empty()
	# JAGD+LEBEN (2026-11-24), F1: im 1v1 zählt der fremde UPLINK PING eine Ping-Spanne lang (DUEL_PING_FRESH_S) und der Mut höchstens
	# DUEL_COURAGE – ein ausgeglichenes 1v1 (Vorhersage ≈ 1,0) wartet sonst bis zur Stille
	if _duel_ping(L):
		return age <= _fresh_s(L) and float(L["forecast"]) >= minf(float(L["courage"]), float(_plan_const("DUEL_COURAGE", 0.9)))
	return age <= fresh and float(L["forecast"]) >= float(L["courage"])


func _score_HUNT(_g: Dictionary, L: Dictionary) -> float:
	var fresh := _fresh_s(L)
	var age := float((L["info"] as Dictionary)["age_s"])
	var v := 0.6 + 0.3 * clampf(1.0 - age / fresh, 0.0, 1.0)
	if bool(L["press"]) and int(L["ahead"]) < 0:
		v += float(_plan_const("TIME_PRESS_BONUS", 0.2))
	if bool(L.get("quiet", false)):
		v = maxf(v, float(_plan_const("QUIET_SCORE", 1.1)))   # PAKET BTS (2026-11-24), 2.3 (c): Stille schlägt OPENING/RETREAT/REGROUP
	# JAGD+LEBEN (2026-11-24), F1: im 1v1 schlägt die Jagd auf den frischen Ping die Eröffnung (1,0 + Trägheit) und das Halten
	if _duel_ping(L) and age <= fresh:
		v += float(_plan_const("DUEL_PING_BONUS", 0.5))
	return v


func _done_HUNT(_g: Dictionary, L: Dictionary) -> bool:
	return bool(L["contact"])


func _fail_HUNT(_g: Dictionary, L: Dictionary) -> bool:
	if bool(L.get("quiet", false)):
		return false   # PAKET BTS (2026-11-24), 2.3 (c): die stille Jagd scheitert nicht an alter Information
	return float((L["info"] as Dictionary)["age_s"]) > _fresh_s(L) * 2.0 and not bool(L["press"])


## JAGD+LEBEN (2026-11-24), F1: 1v1 und die frischeste Information ist ein fremder UPLINK PING (öffentlich, für jeden gleich)
func _duel_ping(L: Dictionary) -> bool:
	return bool(L.get("duel", false)) and str((L["info"] as Dictionary).get("kind", "")) == "UPLINK PING"


## JAGD+LEBEN (2026-11-24), F1: wie lange eine Information als frisch gilt – FRESH_S, im 1v1 für den UPLINK PING DUEL_PING_FRESH_S
func _fresh_s(L: Dictionary) -> float:
	var fresh := float(_plan_const("FRESH_S", 10.0))
	if _duel_ping(L):
		fresh = maxf(fresh, float(_plan_const("DUEL_PING_FRESH_S", 30.0)))
	return fresh


# --- PINCER (HARD+): ≥ 2 Plätze ab HARD, Information frisch, Vorhersage ≥ 1,2, Flanke mit Ankunft ± 3 s ---
func _pre_PINCER(g: Dictionary, L: Dictionary) -> bool:
	# MP-PRÜFUNG (2026-11-30): ≥ 2 Plätze mit LEBENDEN Agenten (ein ausgelöschter Platz zählte mit)
	if _solo or not _g_ok or _live_seats(g).size() < 2 or int(g["li"]) < 2:
		return false
	if _ffa and int(L["target_team"]) <= 0:
		return false   # E4a (2026-11-23), 3.5: Zange nur auf die Zielseite
	var info: Dictionary = L["info"]
	if float(info["age_s"]) > float(_plan_const("FRESH_S", 10.0)) or not (info["pos"] as Vector3).is_finite():
		return false
	if float(L["forecast"]) < float(_plan_const("PINCER_FORECAST", 1.2)):
		return false
	var times := _arrivals(g, L, _node_at(info["pos"]))
	if times.size() < 2:
		return false
	times.sort()
	return float(times[times.size() - 1]) - float(times[0]) <= float(_plan_const("PINCER_SYNC_S", 3.0)) + 20.0


func _score_PINCER(_g: Dictionary, _L: Dictionary) -> float:
	return _base("PINCER")


func _done_PINCER(g: Dictionary, L: Dictionary) -> bool:
	var both := 0
	for p in _live_seats(g):   # MP-PRÜFUNG (2026-11-30): der eingefrorene Blick eines toten Platzes zählt nicht
		if _sees_any(int(p), int(L["now"])):
			both += 1
	return both >= 2


func _fail_PINCER(g: Dictionary, L: Dictionary) -> bool:
	var pc: Dictionary = g["pincer"]
	if not pc.has("sync_ms"):
		return false
	return int(L["now"]) > int(pc["sync_ms"]) + int(float(_plan_const("PINCER_MISS_S", 6.0)) * 1000.0) and not _done_PINCER(g, L)


# --- RETREAT: Vorhersage < 0,7 oder ≥ 2 eigene Agenten ≤ 35 % LP (retreat ≠ "never") ---
func _pre_RETREAT(g: Dictionary, L: Dictionary) -> bool:
	var mode := str(g["row"].get("retreat", "hp"))
	if mode == "never":
		return false
	if mode == "forecast":
		return float(L["forecast"]) < float(g["row"].get("retreat_forecast", 0.8)) and (bool(L["contact"]) or int(L["low"]) >= 2)
	var share := float(L["lp"]) / maxf(float(L["lp_max"]), 1.0)
	# E4a (2026-11-23), Vertrag E4 2 (2b) Eichhebel E4: "hp_losing" (HARD) – die LP-Regel nur, wenn die Vorhersage unter dem Mut liegt
	# (bei Führung kein Rückzug; HARD zog sich vorher 5× zurück, auch in Führung)
	if mode == "hp_losing":
		var low_lp := int(L["low"]) >= 2 or share <= float(g["row"].get("retreat_hp", 0.25))
		return (float(L["forecast"]) < float(_plan_const("RETREAT_FORECAST", 0.7)) and bool(L["contact"])) \
				or (low_lp and float(L["forecast"]) < float(L["courage"]))
	return float(L["forecast"]) < float(_plan_const("RETREAT_FORECAST", 0.7)) and bool(L["contact"]) \
			or int(L["low"]) >= 2 or share <= float(g["row"].get("retreat_hp", 0.25))


func _score_RETREAT(_g: Dictionary, _L: Dictionary) -> float:
	return _base("RETREAT")


func _done_RETREAT(g: Dictionary, L: Dictionary) -> bool:
	var safe_ms := int(float(_plan_const("RETREAT_SAFE_S", 6.0)) * 1000.0)
	return int(L["now"]) - int(g["last_vis_ms"]) >= safe_ms and int(L["now"]) - int(g["method_since_ms"]) >= safe_ms


func _fail_RETREAT(g: Dictionary, L: Dictionary) -> bool:
	return bool(L["contact"]) and int(L["now"]) - int(g["method_since_ms"]) > 10000


# --- AMBUSH: erst E4 (S10), min_level 99 ---
func _pre_AMBUSH(_g: Dictionary, _L: Dictionary) -> bool:
	return false


func _score_AMBUSH(_g: Dictionary, _L: Dictionary) -> float:
	return 0.0


func _done_AMBUSH(_g: Dictionary, _L: Dictionary) -> bool:
	return true


func _fail_AMBUSH(_g: Dictionary, _L: Dictionary) -> bool:
	return false


# --- THIRD (E4a (2026-11-23), Vertrag E4 3.5; nur FFA, HARD+): Gefecht zweier ANDERER Seiten gehört/gemeldet (sense.fights) → zu
# einem THIRD-Ort ≤ third_radius_m um das Gefecht, dort ≤ third_wait_s warten, dann die Seite mit der kleineren Vorhersage angreifen
func _pre_THIRD(g: Dictionary, L: Dictionary) -> bool:
	if not _ffa or int(g["li"]) < 2 or bool(L["contact"]) or int(L["target_team"]) > 0:
		return false
	return not _fight_of(L).is_empty()


func _done_THIRD(g: Dictionary, L: Dictionary) -> bool:
	if bool(L["contact"]):
		return true
	var th: Dictionary = g.get("third", {})
	if int(th.get("arrived_ms", -1)) < 0 and _all_arrived(g, L):
		th["arrived_ms"] = int(L["now"])
		g["third"] = th
	var arr := int(th.get("arrived_ms", -1))
	if arr >= 0 and int(L["now"]) - arr >= int(float(_fixed.get("third_wait_s", 15.0)) * 1000.0):
		# MP-PRÜFUNG (2026-11-30): _done läuft jeden Plantakt (auch während der Haltezeit) – der Schlag nur EINMAL je THIRD-Ausführung
		if not bool(th.get("struck", false)):
			th["struck"] = true
			g["third"] = th
			_third_strike(g, L, th)
		return true
	return false


func _fail_THIRD(_g: Dictionary, L: Dictionary) -> bool:
	return _fight_of(L, 2.0).is_empty()


## Jüngstes Gefecht zweier anderer Seiten (≤ fight_window_s × mul): Seiten ohne das eigene Team, ≥ 2 Richtungen oder 2 Seiten gemeldet
func _fight_of(L: Dictionary, mul := 1.0) -> Dictionary:
	var win := int(float(_fixed.get("fight_window_s", 10.0)) * 1000.0 * mul)
	var best := {}
	for f in (L.get("fights", []) as Array):
		var fd: Dictionary = f
		var sides: Array = fd.get("sides", [])
		if sides.has(_team) or int(L["now"]) - int(fd.get("t_ms", -100000)) > win:
			continue
		if sides.size() < 2 and int(fd.get("dirs", 0)) < 2:
			continue
		# JAGD+LEBEN (2026-11-24), K3: kein Drittpartei-Zug zu einer Schießerei bei erinnerter Polizei, wenn nur eine Seite gemeldet ist
		# (vermutlich Polizei gegen Agenten) oder die eigene Seite GESUCHT ist
		if (sides.size() < 2 or bool(L.get("wanted", false))) and _cops_near(L.get("cops", []), _v3(fd, "pos"), COPS_NEAR_M) > 0:
			continue
		if best.is_empty() or int(fd.get("t_ms", 0)) > int(best.get("t_ms", 0)):
			best = fd
	return best


## Nach dem Warten: die gemeldete Seite mit der kleineren Vorhersage (= meine Vorhersage gegen sie am größten) wird Zielseite
func _third_strike(g: Dictionary, L: Dictionary, th: Dictionary) -> void:
	var best_t := 0
	var best_v := -INF
	for t in (th.get("sides", []) as Array):
		var v := _forecast_vs(g, L, int(t))
		if v > best_v:
			best_v = v
			best_t = int(t)
	if best_t > 0:
		_target["team"] = best_t
		_target["u"] = float(_fixed.get("u_attack", 0.6))
		_target["ms"] = int(L["now"])
		# MP-PRÜFUNG (2026-11-30): Haltezeit – _pick_target behält diese Seite bis lock_until (third_lock_s), solange sie im Spiel ist
		_target["lock_team"] = best_t
		_target["lock_until"] = int(L["now"]) + int(float(_fixed.get("third_lock_s", 8.0)) * 1000.0)
		for t2 in (th.get("sides", []) as Array):
			if int(t2) != best_t:
				_target["engaged"] = int(t2)


## THIRD-Rolle: Ort ≤ third_radius_m um das Gefecht mit Deckung (Leser-Punkte THIRD, wenn beide Basen bekannt, sonst Stellungswahl),
## nicht ins Gefecht hinein (≥ 15 m Abstand)
func _roles_third(g: Dictionary, L: Dictionary, seats: Array) -> Dictionary:
	var out := {}
	var f := _fight_of(L)
	var fp: Vector3 = f.get("pos", Vector3.INF) if not f.is_empty() else Vector3.INF
	# JAGD+LEBEN (2026-11-24), F3 (Befund: THIRD ↔ HOLD 5× binnen 1 s): fällt das Gefecht kurz aus dem Fenster fight_window_s, bleibt
	# die Rolle auf dem gemerkten Gefechtsort, bis _fail_THIRD (2 × Fenster) die Methode beendet – HOLD nur ohne gemerkten Ort
	if not fp.is_finite():
		var kept: Vector3 = (g.get("third", {}) as Dictionary).get("pos", Vector3.INF)
		if not kept.is_finite():
			return _roles_hold(g, L, seats)
		fp = kept
		f = {"pos": kept, "sides": ((g.get("third", {}) as Dictionary).get("sides", []) as Array).duplicate()}
	var th: Dictionary = g.get("third", {})
	var old: Vector3 = th.get("pos", Vector3.INF)
	if not old.is_finite() or old.distance_to(fp) > 20.0:
		th = {"pos": fp, "sides": (f.get("sides", []) as Array).duplicate(), "arrived_ms": -1}
		g["third"] = th
		_st["thirds"] += 1
	var goal: Array = [-1, fp]
	var tp := _third_point(f, L)
	if tp >= 0:
		goal = [tp, _pos[tp]]
	else:
		var picks := _best_positions(g, L, fp, float(_fixed.get("third_radius_m", 40.0)), fp, fp, 15.0, 1)
		if not picks.is_empty():
			goal = picks[0]
	for p in seats:
		out[int(p)] = {"role": "THIRD", "goal": int(goal[0]), "goal_pos": goal[1], "rally": -1, "rally_pos": Vector3.INF,
				"sync_ms": 0, "partner": 0, "target_pos": fp, "info": "SHOTS HEARD"}
	return out


## THIRD-Punkt des Lesers (tac_graph.third_points(a, b), 5.1) für die gemeldeten Seiten, wenn beide Basen öffentlich bekannt sind
func _third_point(f: Dictionary, L: Dictionary) -> int:
	var sides: Array = f.get("sides", [])
	var bases: Dictionary = _world.get("base_of", {}) if _world.get("base_of") is Dictionary else {}
	if sides.size() < 2 or not _g_ok or not _graph.has_method("third_points"):
		return -1
	var a := int(bases.get(int(sides[0]), -1))
	var b := int(bases.get(int(sides[1]), -1))
	if a < 0 or b < 0:
		return -1
	var pts: Variant = _graph.call("third_points", mini(a, b), maxi(a, b))
	if not (pts is PackedInt32Array) or (pts as PackedInt32Array).is_empty():
		return -1
	var c: Vector3 = L["center"]
	var best := -1
	var best_d := INF
	for i in (pts as PackedInt32Array):
		var n := _point_node(int(i))
		if n < 0 or n >= _pos.size() or not _goal_ok(n):
			continue
		var d := _pos[n].distance_to(c) if c.is_finite() else 0.0
		if d < best_d:
			best_d = d
			best = n
	return best


## E4a (2026-11-23), Vertrag E4 3.5: Zielwahl der Seite, 1 Hz (target_hz), für jede feindliche Seite s mit bekannter Information
## (foes_for des Gruppen-MAIN, Pings, Gefechte aus sense.fights, Notwehr aus sense.under_fire):
## U(s) = u_selfdef 1,0 · NOTWEHR (s traf meinen Trupp ≤ 10 s, Schütze war zu sehen) + u_opp 0,2 je GELEGENHEIT (nur HARD+, nur gesehen/
## gehört: verletzt hp_est ≤ 0,4 · allein: kein bekannter Kamerad von s ≤ 12 m · im Kampf mit einem Dritten) − u_per_50m 0,1 je 50 m Weg
## (Zeittafel × 6 m/s, sonst Luftlinie × 1,3) − u_weak 0,5, wenn die Vorhersage gegen s unter dem Mut liegt + u_loyal 0,15 für das
## laufende Ziel. Ziel ab U ≥ u_attack. Verboten: jedes Glied „ist Mensch“, Stufe/Sitzart fremder Seiten, Bündnisse (B11).
## MP-PRÜFUNG (2026-11-30): + u_seen 0,7 für jede selbst GESEHENE Seite (alle Stufen); THIRD-Schlag hält sein Ziel bis lock_until.
func _pick_target(g: Dictionary, L: Dictionary, now: int) -> void:
	if now - int(_target["ms"]) < int(1000.0 / maxf(float(_fixed.get("target_hz", 1.0)), 0.1)):
		return
	var t0 := Time.get_ticks_usec()
	_target["ms"] = now
	var li := int(g["li"])
	var c: Vector3 = L["center"]
	var know := {}   # Team -> {"pos", "pts": Array, "weak", "seen"}
	for e in (L["vis"] as Array) + (L["mem"] as Array):
		var ed: Dictionary = e
		var t := int(ed.get("team", 0))
		var p: Vector3 = _v3(ed, "pos")
		if t <= 0 or t == _team or not p.is_finite():
			continue
		if not know.has(t):
			# MP-PRÜFUNG (2026-11-30): "eye" = wirklich gesehen bzw. erinnert (foes_for), nicht nur gehört/gemeldet (Grundwert u_seen)
			know[t] = {"pos": p, "pts": [], "weak": false, "seen": true, "eye": true}
		var kd: Dictionary = know[t]
		(kd["pts"] as Array).append(p)
		if c.is_finite() and c.distance_to(p) < c.distance_to(kd["pos"]):
			kd["pos"] = p
		if float(ed.get("hp_est", 1.0)) <= 0.4:
			kd["weak"] = true
	for pg in _foe_pings(int(L["main"])):
		var pt := int((pg as Dictionary).get("team", 0))
		if pt > 0 and pt != _team and not know.has(pt):
			know[pt] = {"pos": _v3(pg, "pos"), "pts": [], "weak": false, "seen": false}
	var fighting := {}
	for f in (L.get("fights", []) as Array):
		for st in ((f as Dictionary).get("sides", []) as Array):
			fighting[int(st)] = true
			if int(st) != _team and not know.has(int(st)):
				know[int(st)] = {"pos": _v3(f, "pos"), "pts": [], "weak": false, "seen": true}
	var selfdef := {}
	for sp in (g["seats"] as Array):
		for o in _own_of(int(sp)):
			var uf: Variant = _sense.call("under_fire", (o as Dictionary).get("node"))
			if not (uf is Dictionary):
				continue
			var ut := int((uf as Dictionary).get("team", 0))
			if ut > 0 and now - int((uf as Dictionary).get("t_ms", -100000)) <= 10000:
				selfdef[ut] = true
				if not know.has(ut):
					know[ut] = {"pos": _v3(uf, "from"), "pts": [], "weak": false, "seen": true}
	var best_t := 0
	var best_u := -INF
	var u_of := {}   # MP-PRÜFUNG (2026-11-30): U je Seite (für die gehaltene THIRD-Zielseite)
	# Mut wie in _situation (dort erst NACH der Zielwahl gesetzt): SUDDEN DEATH bzw. Zeitdruck → courage_mode
	var row: Dictionary = g["row"]
	var press := int(L["time_left"]) >= 0 and int(L["time_left"]) <= int(_plan_const("HOLD_REST_S", 90.0)) and li >= 1
	var courage := float(row.get("courage_mode", 0.9)) if (bool(L["sd"]) or press) else float(row.get("courage", 0.9))
	for t in know.keys():
		var kd: Dictionary = know[t]
		var u := float(_fixed.get("u_selfdef", 1.0)) if selfdef.has(t) else 0.0
		# MP-PRÜFUNG (2026-11-30) (Befund: EASY/MEDIUM griffen im FFA nie zuerst an – ohne Notwehr kam eine gesehene Seite höchstens auf
		# u_loyal 0,15, Rolle target_team 0, die Drills schossen nur ≤ 12 m): Grundwert u_seen 0,7 für eine GESEHENE Seite, alle Stufen;
		# Weg (≈ bis 50 m über der Schwelle), Polizei, schwache Vorhersage dämpfen weiter. Nur Sichtung, nicht Gehörtes – sonst würde
		# HARD+ jede gemeldete Schießerei direkt angreifen statt THIRD (Vorbedingung target_team 0)
		if bool(kd.get("eye", false)):
			u += float(_fixed.get("u_seen", 0.7))
		if li >= 2 and bool(kd["seen"]):
			var opp := float(_fixed.get("u_opp", 0.2))
			if bool(kd["weak"]):
				u += opp
			if not (kd["pts"] as Array).is_empty() and _alone(kd):
				u += opp
			if fighting.has(int(t)):
				u += opp
		var tp: Vector3 = kd["pos"]
		if c.is_finite() and tp.is_finite():
			var m := c.distance_to(tp) * 1.3
			var src := _node_at(c)
			var dst := _node_at(tp)
			if src >= 0 and dst >= 0 and bool(_has.get("time_between", false)):
				var tb := float(_graph.call("time_between", src, dst))
				if is_finite(tb):
					m = tb * RUN_SPEED
			u -= float(_fixed.get("u_per_50m", 0.1)) * m / 50.0
		# JAGD+LEBEN (2026-11-24), K3 (STAR PLAZA: 7 von 9 Agententoden durch Polizei/Stadt): Gefechte abseits der Polizei – eine Seite
		# bei erinnerter Polizei kostet u je Polizist (höchstens 2); Notwehr bleibt ungeschmälert (MEDIUM+)
		if li >= 1 and not selfdef.has(t):
			u -= float(_plan_const("U_COP", 0.25)) * float(mini(_cops_near(L.get("cops", []), tp, COPS_NEAR_M), 2))
		if _forecast_vs(g, L, int(t)) < courage:
			u -= float(_fixed.get("u_weak", 0.5))
		if int(t) == int(_target["team"]):
			u += float(_fixed.get("u_loyal", 0.15))
		u_of[int(t)] = u
		if u > best_u:
			best_u = u
			best_t = int(t)
	var pick := best_t if best_u >= float(_fixed.get("u_attack", 0.6)) else 0
	# MP-PRÜFUNG (2026-11-30) (Befund: der THIRD-Schlag setzte _target einmal, die nächste Zielwahl 1 s später verwarf ihn): bis
	# lock_until bleibt die geschlagene Seite Ziel, solange sie öffentlich noch im Spiel (Wertung) bzw. – ohne Wertung – bekannt ist
	var lock_t := int(_target.get("lock_team", 0))
	if lock_t > 0:
		var ft: Array = L.get("foe_teams", [])
		var lives := ft.has(lock_t) if not ft.is_empty() else know.has(lock_t)
		if now < int(_target.get("lock_until", 0)) and lives:
			pick = lock_t
			best_u = maxf(float(u_of.get(lock_t, -INF)), float(_fixed.get("u_attack", 0.6)))
		else:
			_target["lock_team"] = 0
			_target["lock_until"] = 0
	if pick != int(_target["team"]):
		_st["targets"] += 1
	_target["team"] = pick
	_target["u"] = best_u if best_u > -INF else 0.0
	_target["engaged"] = 0
	if pick > 0:
		for f2 in (L.get("fights", []) as Array):
			var sd: Array = (f2 as Dictionary).get("sides", [])
			if sd.has(pick):
				for o2 in sd:
					if int(o2) != pick and int(o2) != _team:
						_target["engaged"] = int(o2)
	_st["us_target_max"] = maxi(int(_st["us_target_max"]), Time.get_ticks_usec() - t0)


## Allein: kein weiterer bekannter Agent derselben Seite ≤ 12 m um den nächsten
func _alone(kd: Dictionary) -> bool:
	var p0: Vector3 = kd["pos"]
	for q in (kd["pts"] as Array):
		var qp: Vector3 = q
		if qp.distance_to(p0) > 0.5 and qp.distance_to(p0) <= 12.0:
			return false
	return true


## Gefechtsvorhersage der Gruppe NUR gegen die Seite s (bekannte Feinde von s, ungesehene = öffentliche Lebende von s)
func _forecast_vs(g: Dictionary, L: Dictionary, s: int) -> float:
	if s <= 0:
		return float(L.get("forecast", 1.0))
	var L2 := L.duplicate()
	var vis: Array = []
	var mem: Array = []
	for e in (L["vis"] as Array):
		if int((e as Dictionary).get("team", 0)) == s:
			vis.append(e)
	for e in (L["mem"] as Array):
		if int((e as Dictionary).get("team", 0)) == s:
			mem.append(e)
	L2["vis"] = vis
	L2["mem"] = mem
	L2["foe_alive"] = int(_sense.call("alive_of", s)) if _sense != null and _sense.has_method("alive_of") else vis.size() + mem.size()
	return _forecast_of(g, L2)


## E4a (2026-11-23), Vertrag E4 3.5: Max Attackers je CPU-Seite (FFA; eine Seite = ein Team, das 1v1v2-Duo zählt als eine Seite):
## Platz player will want Agenten auf foe_id setzen → erlaubte Zahl (maxn = max_attackers der Stufe minus die übrigen Plätze dieses
## Teams, die in den letzten 1,5 s auf denselben Feind feuerten). Außerhalb des FFA unverändert want.
func attack_room(player: int, foe_id: int, want: int, maxn: int) -> int:
	if not _ffa or foe_id == 0:
		return want
	var now := _now()
	var d: Dictionary = _attack.get(foe_id, {})
	var others := 0
	for q in d.keys():
		var e: Array = d[q]
		if int(q) != player and now - int(e[1]) <= 1500:
			others += int(e[0])
	var room := clampi(maxn - others, 0, want)
	if room > 0:
		d[player] = [room, now]
		_attack[foe_id] = d
	if _attack.size() > 32:
		for k in _attack.keys():
			var dd: Dictionary = _attack[k]
			var fresh := false
			for q2 in dd.keys():
				if now - int((dd[q2] as Array)[1]) <= 1500:
					fresh = true
			if not fresh:
				_attack.erase(k)
	return room


## Grund für Protokoll und Bericht, wenn kein Ereignis den Wechsel ausgelöst hat
func _why_of(method: String, L: Dictionary) -> String:
	match method:
		"HUNT", "PINCER":
			var k := str((L["info"] as Dictionary).get("kind", ""))
			if method == "HUNT" and _quiet_target(L):
				return "QUIET"   # PAKET BTS (2026-11-24), 2.3 (c): Stille, Information alt oder leer
			return k if k != "" else "TIME"
		"RETREAT":
			return "OUTNUMBERED"
		"HOLD":
			return "AHEAD"
		"REGROUP":
			return "SPLIT"
		"OPENING":
			return "START"
	return "PLAN"


# ==============================================================================
#  ROLLEN (board.post "ROLE")
# ==============================================================================

func _assign(g: Dictionary, L: Dictionary, now: int, why: String) -> void:
	var m := str(g["method"])
	# MP-PRÜFUNG (2026-11-30): Rollen nur für Plätze mit lebenden Agenten (ein toter Platz war Zangenpartner/SCOUT/Sammelmarke);
	# plan_tick ruft _assign nur für lebende Gruppen, die Liste ist also nicht leer
	var seats: Array = _live_seats(g)
	if seats.is_empty():
		return
	var roles := {}
	match m:
		"OPENING":
			roles = _roles_opening(g, L, seats)
		"REGROUP":
			roles = _roles_same(g, L, seats, "REGROUP", _regroup_goal(g, L))
		"SCOUT":
			roles = _roles_scout(g, L, seats)
		"HOLD":
			roles = _roles_hold(g, L, seats)
		"HUNT":
			roles = _roles_hunt(g, L, seats)
		"PINCER":
			roles = _roles_pincer(g, L, seats, now)
		"RETREAT":
			roles = _roles_same(g, L, seats, "RETREAT", _retreat_goal(g, L))
		"THIRD":
			roles = _roles_third(g, L, seats)
		_:
			roles = _roles_hold(g, L, seats)
	# PAKET BTS (2026-11-24), 2.3 (a)/(c): HUNT auf UPLINK PING oder aus der Stille hält länger (ping_hunt_min_s, plan_tick)
	g["hunt_ping"] = m == "HUNT" and (str((L["info"] as Dictionary).get("kind", "")) == "UPLINK PING" or bool(L.get("quiet", false)))
	# Sammeln (Z. 17): gemeinsame Ankunft der Gruppe beim Angriff – einmal je Angriff festgelegt (sonst wanderte die Marke mit jedem
	# Takt nach hinten und die Truppführer hielten sich dauernd für „zu früh“); ein Platz allein braucht keine Marke (0)
	if (m == "HUNT" or m == "PINCER") and seats.size() >= 2:
		var key := "%s|%d" % [m, int(roles.values()[0].get("goal", -1)) if not roles.is_empty() else -1]
		if str(g.get("sync_key", "")) != key or m == "PINCER" and not (g["pincer"] as Dictionary).has("sync_ms"):
			var latest := 0.0
			for p in roles.keys():
				latest = maxf(latest, float((roles[p] as Dictionary).get("eta_s", 0.0)))
			g["sync_key"] = key
			g["sync_ms"] = now + int(latest * 1000.0)
			if m == "PINCER":
				(g["pincer"] as Dictionary)["sync_ms"] = int(g["sync_ms"])
		var sync := int((g["pincer"] as Dictionary).get("sync_ms", g["sync_ms"])) if m == "PINCER" else int(g["sync_ms"])
		for p in roles.keys():
			(roles[p] as Dictionary)["sync_ms"] = sync
	else:
		g["sync_key"] = ""
	var routed := false
	for p in seats:
		var r: Dictionary = roles.get(int(p), {})
		if r.is_empty():
			continue
		if _own_of(int(p)).is_empty():
			continue   # PAKET BTS (2026-11-24), 2.3 (d): Platz ohne lebende Agenten – kein ROLE-Anschlag, kein note_plan, kein Ereignis
		# JAGD+LEBEN (2026-11-24), F3: reiner Rollenwechsel in derselben Methode erst nach der Rollen-Haltezeit – bis dahin bleibt die
		# angeschlagene Rolle samt Ziel stehen (kein neuer Anschlag); dringend geht durch
		if _role_held(int(p), m, str(r.get("role", "")), g, now):
			continue
		r["method"] = m
		r["seat"] = int(p)
		r["why"] = why
		# E4a (2026-11-23), Vertrag E4 3.5: im FFA trägt jede Rolle die Zielseite (0 = niemanden angreifen; Drills: nur Notwehr/≤ 12 m)
		if _ffa:
			r["target_team"] = int(L["target_team"])
		if not r.has("stance"):
			r["stance"] = _stance(str(r.get("role", "HOLD")), g["row"])
		_sticky(int(p), r, g, L)
		_lane_clamp(int(p), r)
		_bundle(int(p), r, g)
		r["ahead"] = int(L["ahead"]) > 0
		# Weg: höchstens eine neue Suche je Plan-Takt (claim_search); sonst Rolle ohne Weg, erneut im nächsten Takt
		if not r.has("route") or (r["route"] as PackedInt32Array).is_empty():
			var path := _reuse_route(int(p), int(r.get("goal", -1)))
			if path.is_empty() and not routed and int(r.get("goal", -1)) >= 0:
				var res := _route(int(p), int(r["goal"]), _mul_for(g, str(r.get("role", ""))))
				routed = true
				if not bool(res[0]):
					g["next_plan_ms"] = mini(int(g["next_plan_ms"]), now + RETRY_MS)
				path = res[1]
			elif path.is_empty() and routed and int(r.get("goal", -1)) >= 0:
				g["next_plan_ms"] = mini(int(g["next_plan_ms"]), now + RETRY_MS)
			r["route"] = path
		# Daten für den Truppführer (squad_lead liest "pos"/"at", "mul", "danger"): nur Lagen und Zahlenfelder der eigenen Gruppe
		r["pos"] = r.get("goal_pos", Vector3.INF)
		r["at"] = r["pos"]
		var inf := _infl_of_group(g)
		if inf != null:
			r["danger"] = inf.get("danger")
			if (r["route"] as PackedInt32Array).is_empty() and int(g["li"]) >= 1:
				r["mul"] = _mul_for(g, str(r.get("role", "")))
		_post_role(int(p), r, g, now, L)
	if bool(g.get("relocated", false)):
		g["relocated"] = false
		g["relocate"] = {}


## JAGD+LEBEN (2026-11-24), F3 (STAR PLAZA: THIRD ↔ HOLD 5× binnen 1 s, 11 reine Rollenwechsel): ein Rollenwechsel bei GLEICHER Methode
## wartet, bis die angeschlagene Rolle role_hold_s alt ist (= plan_hold_s, mindestens plan_min_s – dieselbe Haltezeit wie beim
## Methodenwechsel). Dringend (plan_tick: ROLE_URGENT_WHY, kein Plan, Truppführer-FAIL, eigener Verlust) und erster Anschlag gehen durch.
## true = Rolle bleibt stehen (dieser Platz bekommt in diesem Takt keinen Anschlag)
func _role_held(p: int, m: String, new_role: String, g: Dictionary, now: int) -> bool:
	var s: Dictionary = _seats[p]
	if bool(g.get("role_urgent", true)) or str(s["method"]) != m or str(s["role"]) == "" or str(s["role"]) == new_role:
		return false
	var hold_ms := int(maxf(float(_fixed.get("plan_hold_s", 8.0)), float(g["row"].get("plan_min_s", 4.0))) * 1000.0)
	if now - int(s.get("role_ms", -100000)) >= hold_ms:
		return false
	_st["roles_held"] = int(_st.get("roles_held", 0)) + 1
	return true


## Ziel bleibt (HOLD, REGROUP, RETREAT, SCOUT), solange Methode und Rolle gleich sind, das alte Ziel erlaubt ist, nicht verlegt wird und
## dort keine hohe Gefahr liegt – der Weg wird dann weiterverwendet (_reuse_route), keine neue Suche
func _sticky(p: int, r: Dictionary, g: Dictionary, L: Dictionary) -> void:
	var s: Dictionary = _seats[p]
	var old := int(s["goal"])
	if not STICKY.has(str(r["method"])) or str(s["method"]) != str(r["method"]) or str(s["role"]) != str(r.get("role", "")):
		return
	if old < 0 or old == int(r.get("goal", -1)) or not _goal_ok(old) or _relocating(g, L) or not _lane_ok(p, _pos[old]):
		return
	if _danger(g, old) >= STICKY_DANGER:
		return
	r["goal"] = old
	r["goal_pos"] = _pos[old]
	r["route"] = PackedInt32Array()


## OPENING: Eröffnung je Platz einmal gewählt (Stufe: EASY MID, MEDIUM MID 0,6 / FLANK 0,4, HARD MID 0,4 / FLANK 0,35 / LURK 0,25,
## IMPOSSIBLE beste nach OCOKA + Gegenzug); 2+ Plätze: größter Platz MAIN (MID bzw. beste), ab HARD einer FLANK
func _roles_opening(g: Dictionary, L: Dictionary, seats: Array) -> Dictionary:
	var out := {}
	seats.sort_custom(func(a, b): return _agents_of(int(a)) > _agents_of(int(b)) or (_agents_of(int(a)) == _agents_of(int(b)) \
			and int(a) < int(b)))
	var li := int(g["li"])
	for i in seats.size():
		var p := int(seats[i])
		var s: Dictionary = _seats[p]
		var oc := ocoka(int(s["base"]))
		if str(s["opening"]) == "":
			var pick := "MID"
			# JAGD+LEBEN (2026-11-24), F1 (SANCTUM: HARD eröffnete mit LURK und stand 28 s an der Basis): im 1v1 kein Lauern an der
			# eigenen Front – es gibt nur EINEN Gegner, der ebenso wartet; vorgerückt wird über MID bzw. FLANK
			var duel := bool(L.get("duel", false))
			if i == 1 and li >= 2:
				pick = "FLANK"   # 2+ Plätze ab HARD: einer flankiert
			elif li >= 3:
				pick = _best_opening(oc, int(s["base"]), duel)
			elif i == 0 and seats.size() >= 2:
				pick = "MID"     # größter Platz = MAIN über die Mitte
			else:
				pick = _mix_pick(str(g["level"]))
			if pick == "LURK" and duel:
				pick = "MID"
			if pick == "FLANK" and (oc.get("flank", []) as Array).is_empty():
				pick = "MID"
			if pick == "LURK" and (oc.get("lurk", {}) as Dictionary).is_empty():
				pick = "MID"
			s["opening"] = pick
		var o := _opening_option(oc, str(s["opening"]), int(s["li"]), int(g["row"].get("map_flanks", 1)))
		var r := {"role": str(s["opening"]), "goal": int(o.get("goal", -1)), "goal_pos": o.get("goal_pos", Vector3.INF),
				"route": o.get("route", PackedInt32Array()), "rally": -1, "rally_pos": Vector3.INF, "sync_ms": 0,
				"via": str(o.get("via", "")), "side": str(o.get("side", "")), "partner": 0, "target_pos": Vector3.INF, "info": ""}
		if int(r["goal"]) < 0:
			r = _fallback_role("MID", L, p)
		out[p] = r
	return out


func _mix_pick(level: String) -> String:
	var mix: Dictionary = (_plan_const("OPENING_MIX", {}) as Dictionary).get(level, {"MID": 1.0})
	if mix.is_empty():
		return "MID"
	var total := 0.0
	for k in mix.keys():
		total += float(mix[k])
	var r := _roll() * total
	for k in ["MID", "FLANK", "LURK"]:
		if mix.has(k):
			r -= float(mix[k])
			if r <= 0.0:
				return k
	return "MID"


## IMPOSSIBLE: Eröffnung mit dem höchsten Wert (Deckung, Einsehbarkeit, Zeitvorsprung) + Gegenzug (liegt auf dem feindlichen Hauptweg)
func _best_opening(oc: Dictionary, _base_i: int, no_lurk := false) -> String:
	var best := "MID"
	var best_v := -INF
	var opts := {"MID": oc.get("mid", {})}
	if not no_lurk:
		opts["LURK"] = oc.get("lurk", {})   # JAGD+LEBEN (2026-11-24), F1: im 1v1 ohne LURK
	var fl: Array = oc.get("flank", [])
	if not fl.is_empty():
		opts["FLANK"] = fl[0]
	for k in ["MID", "FLANK", "LURK"]:
		if not opts.has(k) or (opts[k] as Dictionary).is_empty():
			continue
		var v := float((opts[k] as Dictionary).get("value", 0.0)) + (float(_plan_const("COUNTER_BONUS", 0.1)) \
				if bool((opts[k] as Dictionary).get("counter", false)) else 0.0)
		if v > best_v:
			best_v = v
			best = k
	return best


func _opening_option(oc: Dictionary, key: String, li: int, flanks: int) -> Dictionary:
	match key:
		"FLANK":
			var fl: Array = oc.get("flank", [])
			if fl.is_empty() or flanks <= 0 and li < 1:
				return oc.get("mid", {})
			if fl.size() >= 2 and flanks >= 2:
				# zwei Flanken bekannt (HARD+): die mit dem höheren Wert
				return fl[0] if float((fl[0] as Dictionary).get("value", 0.0)) >= float((fl[1] as Dictionary).get("value", 0.0)) else fl[1]
			return fl[0]
		"LURK":
			var lk: Dictionary = oc.get("lurk", {})
			return lk if not lk.is_empty() else oc.get("mid", {})
	return oc.get("mid", {})


## Alle Plätze dasselbe Ziel (REGROUP, RETREAT); goal = [Knoten, Lage]
func _roles_same(_g: Dictionary, L: Dictionary, seats: Array, role: String, goal: Array) -> Dictionary:
	var out := {}
	for p in seats:
		var r := {"role": role, "goal": int(goal[0]), "goal_pos": goal[1], "rally": int(goal[0]), "rally_pos": goal[1],
				"sync_ms": 0, "partner": 0, "target_pos": Vector3.INF, "info": ""}
		if int(goal[0]) < 0 and not (goal[1] as Vector3).is_finite():
			r = _fallback_role(role, L, int(p))
		out[int(p)] = r
	return out


## SCOUT: kleinster Platz zum nächsten Front-Ort (Sprünge macht der Truppführer), übrige HOLD ≤ 45 m dahinter
func _roles_scout(g: Dictionary, L: Dictionary, seats: Array) -> Dictionary:
	var out := {}
	seats.sort_custom(func(a, b): return _agents_of(int(a)) < _agents_of(int(b)) or (_agents_of(int(a)) == _agents_of(int(b)) \
			and int(a) > int(b)))
	var scout := int(seats[0])
	var goal := _scout_goal(g, L, scout)
	out[scout] = {"role": "SCOUT", "goal": int(goal[0]), "goal_pos": goal[1], "rally": -1, "rally_pos": Vector3.INF,
			"sync_ms": 0, "partner": 0, "target_pos": Vector3.INF, "info": ""}
	var behind := _behind_goal(L, goal[1] as Vector3, float(_plan_const("SCOUT_BEHIND_M", 45.0)))
	for i in range(1, seats.size()):
		out[int(seats[i])] = {"role": "HOLD", "goal": int(behind[0]), "goal_pos": behind[1], "rally": -1,
				"rally_pos": Vector3.INF, "sync_ms": 0, "partner": scout, "target_pos": Vector3.INF, "info": ""}
	return out


## HOLD: Ort mit bestem Stellungswert ≤ 60 m (abseits der eigenen Pingmitte; nach eigenem Ping HARD/IMPOSSIBLE ≥ min_m verlegen)
func _roles_hold(g: Dictionary, L: Dictionary, seats: Array) -> Dictionary:
	var out := {}
	var avoid := _own_ping_pos(int(L["main"]))
	var opp: Variant = g.get("own_ping_pos")
	if opp is Vector3 and (opp as Vector3).is_finite() and int(L["now"]) - int(g.get("own_ping_ms", -100000)) <= 60000:
		avoid = opp
	var avoid_m := 40.0
	var reloc: Dictionary = g["relocate"]
	if not reloc.is_empty() and int(L["now"]) <= int(reloc.get("until_ms", 0)):
		avoid = reloc.get("from", avoid)
		avoid_m = float(reloc.get("min_m", 40.0))
	var threat: Vector3 = (L["info"] as Dictionary)["pos"]
	var picks := _best_positions(g, L, L["center"], float(_plan_const("REGROUP_REACH_M", 60.0)) + (avoid_m if not reloc.is_empty() \
			else 0.0), threat, avoid, avoid_m, seats.size())
	if not reloc.is_empty() and not picks.is_empty():
		g["relocated"] = true   # erst nach dem Anschlag löschen (_assign), damit _sticky das alte Ziel nicht zurückholt
	for i in seats.size():
		var p := int(seats[i])
		var pk: Array = picks[mini(i, picks.size() - 1)] if not picks.is_empty() else [-1, L["center"]]
		var r := {"role": "HOLD", "goal": int(pk[0]), "goal_pos": pk[1], "rally": -1, "rally_pos": Vector3.INF, "sync_ms": 0,
				"partner": 0, "target_pos": threat, "info": ""}
		if int(pk[0]) < 0 and not (pk[1] as Vector3).is_finite():
			r = _fallback_role("HOLD", L, p)
		out[p] = r
	return out


## HUNT: HUNTER auf der Achse kleinster Einsehbarkeit (Weg mit edge_mul α groß) zur frischen Information; ohne Information (Zeit im
## Rücken) zum nächsten feindlichen Startplatz (Stammspieler-Wissen)
## PAKET BTS (2026-11-24), Vertrag 2.3 (c): mit Stille (L.quiet) zählt die Information nur bis quiet_info_s – älter bzw. leer → Kartenmitte
func _roles_hunt(_g: Dictionary, L: Dictionary, seats: Array) -> Dictionary:
	var out := {}
	var info: Dictionary = L["info"]
	var tp: Vector3 = info["pos"]
	var kind := str(info.get("kind", ""))
	var target_p := int(info.get("player", 0))
	if _quiet_target(L):
		tp = _quiet_center()
		kind = "QUIET"
		target_p = 0
	if not tp.is_finite():
		tp = _nearest_of(_foe_start_pos(), L["center"])
	var goal := _node_at(tp) if tp.is_finite() else -1
	if goal >= 0 and not _goal_ok(goal):
		goal = _near_ok(goal, tp)
	for p in seats:
		var src := _node_at((L["centers"] as Dictionary).get(int(p), L["center"]))
		var eta := _eta(src, goal, (L["centers"] as Dictionary).get(int(p), L["center"]), tp)
		out[int(p)] = {"role": "HUNTER", "goal": goal, "goal_pos": _pos[goal] if goal >= 0 else tp, "rally": -1,
				"rally_pos": Vector3.INF, "sync_ms": 0, "partner": 0, "target_pos": tp, "info": kind,
				"target_player": target_p, "eta_s": eta}
	return out


## PAKET BTS (2026-11-24), Vertrag 2.3 (c): Stille und Information alt (> quiet_info_s) oder leer → QUIET-Ziel statt Information
func _quiet_target(L: Dictionary) -> bool:
	if not bool(L.get("quiet", false)):
		return false
	var info: Dictionary = L["info"]
	return not (info["pos"] as Vector3).is_finite() or float(info["age_s"]) > float(_fixed.get("quiet_info_s", 35.0))


## PAKET BTS (2026-11-24), Vertrag 2.3 (c): Kartenmitte (Mittelort des Graphen, sonst world_of.center; INF = unbekannt)
func _quiet_center() -> Vector3:
	if _g_ok and _center_place >= 0 and _center_place < _pos.size():
		return _pos[_center_place]
	var wc: Variant = _world.get("center")
	return wc if wc is Vector3 and (wc as Vector3).is_finite() else Vector3.INF


## PINCER: A (größter Platz) HOLD mit Sicht aufs Ziel, B FLANK mit gemeinsamer Ankunft sync_ms; B meldet INTENT „READY“ (Tafel),
## dann eröffnet A (Truppführer)
func _roles_pincer(g: Dictionary, L: Dictionary, seats: Array, _t: int) -> Dictionary:
	# MP-PRÜFUNG (2026-11-30): nur noch ein lebender Platz (Partner gefallen, bzw. erzwungen) → keine Zange mit sich selbst als Partner
	# (wait_ready hielte das Feuer), sondern Jagd auf dieselbe Information bis zum nächsten Plan
	if seats.size() < 2:
		return _roles_hunt(g, L, seats)
	var out := {}
	seats.sort_custom(func(a, b): return _agents_of(int(a)) > _agents_of(int(b)) or (_agents_of(int(a)) == _agents_of(int(b)) \
			and int(a) < int(b)))
	var info: Dictionary = L["info"]
	var tp: Vector3 = info["pos"]
	var tgt := _node_at(tp) if tp.is_finite() else -1
	var a := int(seats[0])
	var b := int(seats[1]) if seats.size() >= 2 else a
	var a_c: Vector3 = (L["centers"] as Dictionary).get(a, L["center"])
	var hold := _sight_spot(a_c, tgt, tp)
	out[a] = {"role": "HOLD", "goal": int(hold[0]), "goal_pos": hold[1], "rally": -1, "rally_pos": Vector3.INF, "sync_ms": 0,
			"partner": b, "target_pos": tp, "info": str(info.get("kind", "")), "wait_ready": true,
			"eta_s": _eta(_node_at(a_c), int(hold[0]), a_c, hold[1])}
	var b_c: Vector3 = (L["centers"] as Dictionary).get(b, L["center"])
	var goal := tgt if tgt >= 0 and _goal_ok(tgt) else _near_ok(tgt, tp)
	out[b] = {"role": "FLANK", "goal": goal, "goal_pos": _pos[goal] if goal >= 0 else tp, "rally": -1, "rally_pos": Vector3.INF,
			"sync_ms": 0, "partner": a, "target_pos": tp, "info": str(info.get("kind", "")),
			"eta_s": _eta(_node_at(b_c), goal, b_c, tp), "flank_of": a}
	for i in range(2, seats.size()):
		out[int(seats[i])] = (out[a] as Dictionary).duplicate()
	g["pincer"]["a"] = a
	g["pincer"]["b"] = b
	return out


## Ersatzrolle ohne Graph (Rückfall 0, Vertrag 8.5): Ziele = Gruppenmitte, Information, feindliche Startplätze, eigene Startplätze
func _fallback_role(role: String, L: Dictionary, p: int) -> Dictionary:
	var c: Vector3 = (L["centers"] as Dictionary).get(p, L["center"])
	var tgt := c
	match role:
		"HUNTER", "MID", "FLANK", "LURK", "SCOUT":
			var ip: Vector3 = (L["info"] as Dictionary)["pos"]
			tgt = ip if ip.is_finite() else _nearest_of(_foe_start_pos(), c)
			if not tgt.is_finite():
				tgt = _world.get("center", c)
		"RETREAT":
			tgt = _nearest_of(_own_start_pos(), c)
		"REGROUP", "HOLD":
			tgt = L["center"]
	return {"role": role, "goal": _node_at(tgt) if _g_ok and tgt.is_finite() else -1, "goal_pos": tgt, "rally": -1,
			"rally_pos": Vector3.INF, "sync_ms": 0, "partner": 0, "target_pos": Vector3.INF, "info": ""}


## Rolle anschlagen, wenn sie sich geändert hat; Methoden-/Rollenwechsel → Protokoll, plan_changed, Ereignis für den Bericht
func _post_role(p: int, r: Dictionary, g: Dictionary, now: int, L: Dictionary) -> void:
	var s: Dictionary = _seats[p]
	var gp: Vector3 = r.get("goal_pos", Vector3.INF) if r.get("goal_pos") is Vector3 else Vector3.INF
	r["goal_pos"] = gp
	var old_gp: Vector3 = s["goal_pos"]
	var route: PackedInt32Array = r.get("route", PackedInt32Array())
	var moved := gp.is_finite() and (not old_gp.is_finite() or gp.distance_to(old_gp) > 3.0)
	var changed := str(s["role"]) != str(r["role"]) or str(s["method"]) != str(r["method"]) or int(s["goal"]) != int(r["goal"]) \
			or moved or (not route.is_empty() and route != (s["route"] as PackedInt32Array))
	var inf := _infl_of_group(g)
	var built := int((inf.call("stats") as Dictionary).get("built_ms", -1)) if inf != null else -1
	var refresh := built > int(s.get("posted_infl", -1)) and now - int(s.get("posted_ms", -100000)) >= 1000
	if not changed and not refresh:
		return
	s["posted_ms"] = now
	s["posted_infl"] = built
	var switched := str(s["role"]) != str(r["role"]) or str(s["method"]) != str(r["method"])
	if str(s["role"]) != str(r["role"]):
		s["role_ms"] = now   # JAGD+LEBEN (2026-11-24), F3: Beginn der angeschlagenen Rolle (_role_held)
	r.erase("eta_s")
	_board.call("post", p, "ROLE", r, ROLE_TTL_S, now)
	_st["posts"] += 1
	s["role"] = str(r["role"])
	s["method"] = str(r["method"])
	s["goal"] = int(r["goal"])
	s["goal_pos"] = gp
	s["route"] = route
	if not switched:
		return
	s["plan_changes"] = int(s["plan_changes"]) + 1
	var ch: Array = s["changes"]
	ch.append(now)
	while ch.size() > 8:
		ch.remove_at(0)
	var t_s := float(now) / 1000.0
	var sec := _sector(gp)
	_board.call("log_plan", t_s, p, str(r["method"]), str(r["role"]), str(r.get("why", "")), sec)
	if _dir != null and _dir.has_method("note_plan"):
		_dir.call("note_plan", {"t": snappedf(t_s, 0.1), "p": p, "m": str(r["method"]), "role": str(r["role"]),
				"why": str(r.get("why", "")), "sec": sec})
	_tell_event(p, r, g, L, t_s, sec)


## E4a (2026-11-23): kleinster Spieler einer Seite aus der öffentlichen Wertung (KILL FEED/Wertungszeile zeigen P<n>)
func _first_player(L: Dictionary, team: int) -> int:
	var best := 0
	var tof: Dictionary = L.get("team_of", {})
	for q in tof.keys():
		if int(tof[q]) == team and (best == 0 or int(q) < best):
			best = int(q)
	return best


## Ereignis für den BOT REPORT (Formulierung im Director)
func _tell_event(p: int, r: Dictionary, _g: Dictionary, L: Dictionary, t_s: float, sec: String) -> void:
	var m := str(r["method"])
	var data := {"sec": sec, "role": str(r["role"])}
	var key := ""
	match m:
		"OPENING":
			key = "OPENED"
			data["via"] = str(r.get("via", ""))
			data["side"] = str(r.get("side", ""))
		"REGROUP":
			key = "REGROUPED"
		"SCOUT":
			key = "SCOUTED" if str(r["role"]) == "SCOUT" else ""
		"HOLD":
			key = "HELD"
			data["own"] = int(L["own_team_alive"])
			data["foe"] = int(L["foe_alive"])
		"HUNT":
			key = "HUNTED"
			data["target"] = int(r.get("target_player", 0))
			data["why"] = str(r.get("info", ""))
		"PINCER":
			key = "FLANKED" if str(r["role"]) == "FLANK" else ""
			data["partner"] = int(r.get("partner", 0))
			data["via"] = _route_sector(r.get("route", PackedInt32Array()))
		"RETREAT":
			key = "RETREATED"
			data["own"] = int(L["own_team_alive"])
			data["foe"] = int(L["foe_alive"])
		"THIRD":
			key = "THIRD"   # E4a (2026-11-23): „WAITED AS THIRD PARTY AT C3“
	# E4a (2026-11-23), Vertrag E4 7.5: Angriff im FFA auf eine Seite im Gefecht mit einer dritten – „ATTACKED P4 (ENGAGED WITH P2)“
	if _ffa and (m == "HUNT" or m == "PINCER") and int(_target["engaged"]) > 0:
		key = "ATTACKED"
		data["target"] = _first_player(L, int(_target["team"]))
		data["engaged"] = _first_player(L, int(_target["engaged"]))
	if key != "":
		_board.call("note_event", t_s, p, key, data)


# ==============================================================================
#  ZIELE UND STELLUNGEN (nur Graphdaten 9.1; keine Dächer, keine Aufzugs-Etagen)
# ==============================================================================

## REGROUP: bester REGROUP-Punkt ≤ 60 m von der Gruppenmitte (Deckung − Einsehbarkeit − Gefahr), sonst sicherster Ort ≤ 60 m
func _regroup_goal(g: Dictionary, L: Dictionary) -> Array:
	var c: Vector3 = L["center"]
	if not _g_ok or not c.is_finite():
		return [-1, c]
	var reach := float(_plan_const("REGROUP_REACH_M", 60.0))
	var best := -1
	var best_v := -INF
	for i in _points(TP_REGROUP, -1):
		var n := _point_node(i)
		if n < 0 or not _goal_ok(n) or _pos[n].distance_to(c) > reach:
			continue
		var v := _cover_count(_pos[n]) * 0.5 - _expo_of(n) - _danger(g, n)
		if v > best_v:
			best_v = v
			best = n
	if best < 0:
		var picks := _best_positions(g, L, c, reach, (L["info"] as Dictionary)["pos"], Vector3.INF, 0.0, 1)
		if not picks.is_empty():
			return picks[0]
		return [_node_at(c), c]
	return [best, _pos[best]]


## RETREAT: FALLBACK-Punkt der eigenen Basis (nächste Front) ≤ 80 m, weiter weg von der Bedrohung; sonst Ort Richtung eigene Basis
## mit Deckung zur Bedrohung und außer Sicht (S7)
func _retreat_goal(g: Dictionary, L: Dictionary) -> Array:
	var c: Vector3 = L["center"]
	if not _g_ok or not c.is_finite():
		return [-1, _nearest_of(_own_start_pos(), c)]
	var threat: Vector3 = (L["info"] as Dictionary)["pos"]
	var base := int(_world.get("own_base", -1))
	var best := -1
	var best_v := -INF
	for i in _points(TP_FALLBACK, base):
		var n := _point_node(i)
		if n < 0 or not _goal_ok(n) or _pos[n].distance_to(c) > 80.0:
			continue
		var v := -_pos[n].distance_to(c) / 40.0 - _danger(g, n)
		if threat.is_finite():
			v += clampf((_pos[n].distance_to(threat) - c.distance_to(threat)) / 20.0, -1.0, 1.0)
		if v > best_v:
			best_v = v
			best = n
	if best >= 0:
		return [best, _pos[best]]
	var home := _nearest_of(_own_start_pos(), c)
	var cand := _nodes_near(c, 45.0, CAND_MAX * 2)
	var tn := _node_at(threat) if threat.is_finite() else -1
	for n in cand:
		if not _goal_ok(int(n)):
			continue
		var p: Vector3 = _pos[int(n)]
		var v2 := _cover_count(p) * 0.4 - _danger(g, int(n)) - _expo_of(int(n)) * 0.5
		if home.is_finite():
			v2 += clampf((c.distance_to(home) - p.distance_to(home)) / 30.0, -1.0, 1.0)
		if threat.is_finite():
			v2 += clampf((p.distance_to(threat) - c.distance_to(threat)) / 20.0, -1.0, 1.0)
		if tn >= 0 and bool(_has.get("sees", false)) and bool(_graph.call("sees", tn, int(n))):
			v2 -= 0.8
		if v2 > best_v:
			best_v = v2
			best = int(n)
	if best >= 0:
		return [best, _pos[best]]
	return [-1, home if home.is_finite() else c]


## SCOUT: nächster Front-Ort, der lange nicht gesehen wurde (unknown hoch), in Richtung Feind
func _scout_goal(g: Dictionary, L: Dictionary, p: int) -> Array:
	var c: Vector3 = (L["centers"] as Dictionary).get(p, L["center"])
	var base := int((_seats[p] as Dictionary)["base"])
	var front := _front_set(base)
	var best := -1
	var best_v := -INF
	var inf := _infl_of_group(g)
	for n in front.keys():
		var ni := int(n)
		if not _goal_ok(ni) or not _lane_ok(p, _pos[ni]):
			continue
		var d := _pos[ni].distance_to(c) if c.is_finite() else 0.0
		var unk := 1.0
		if inf != null:
			var u: Variant = inf.get("unknown")
			if u is PackedFloat32Array and ni < (u as PackedFloat32Array).size():
				unk = (u as PackedFloat32Array)[ni]
		var v := unk - d / 120.0
		if v > best_v:
			best_v = v
			best = ni
	if best < 0:
		var fs := _nearest_of(_foe_start_pos(), c)
		var mid: Vector3 = (c + fs) * 0.5 if fs.is_finite() and c.is_finite() else _world.get("center", c)
		return [_node_at(mid), mid]
	return [best, _pos[best]]


## Ort ≤ max_m hinter dem Ziel goal_pos auf der Seite der Gruppe (HOLD hinter dem Späher)
func _behind_goal(L: Dictionary, goal_pos: Vector3, max_m: float) -> Array:
	var c: Vector3 = L["center"]
	if not goal_pos.is_finite() or not c.is_finite():
		return [_node_at(c), c]
	var d := c.distance_to(goal_pos)
	if d <= max_m:
		return [_node_at(c), c]
	var p := goal_pos + (c - goal_pos).normalized() * max_m * 0.8
	var n := _node_at(p)
	if n >= 0 and _goal_ok(n):
		return [n, _pos[n]]
	return [n, p]


## Stellungswert (KONZEPT 3.3, ohne Strahlen): 1,0·Schutz + 0,8·Schussfeld + 0,6·Auftrag + 0,4·Ausweg + 0,3·Abstand − 0,7·Exposition
## − 0,5·Gefahr. Kandidaten: die CAND_MAX nächsten erlaubten Orte ≤ reach; Rückgabe [[Knoten, Lage] …] absteigend (k Stück,
## die weiteren ≥ 8 m vom ersten)
func _best_positions(g: Dictionary, L: Dictionary, around: Vector3, reach: float, threat: Vector3, avoid: Vector3, avoid_m: float,
		k: int) -> Array:
	if not _g_ok or not around.is_finite():
		return []
	var front := {}
	for p in (g["seats"] as Array):
		front.merge(_front_set(int((_seats[int(p)] as Dictionary)["base"])))
	var lane_p := int((g["seats"] as Array)[0])
	var scored: Array = []
	for n in _nodes_near(around, reach, CAND_MAX * 3):
		var ni := int(n)
		if not _goal_ok(ni) or not _lane_ok(lane_p, _pos[ni]):
			continue
		var p: Vector3 = _pos[ni]
		if avoid.is_finite() and p.distance_to(avoid) < avoid_m:
			continue
		var prot := clampf(float(_cover_count(p)) / 3.0, 0.0, 1.0)
		var field := 0.5
		if threat.is_finite() and bool(_has.get("fan_dist", false)):
			var dir := threat - p
			dir.y = 0.0
			if dir.length() > 0.5:
				# VS PC 1.0 (E3) (2026-11-23), Integration: fan_dist nimmt den KNOTEN (tac_graph.fan_dist(p: int, dir)), nicht die Lage
				field = clampf(float(_graph.call("fan_dist", ni, dir.normalized())) / 40.0, 0.0, 1.0)
		var task := 1.0 if front.has(ni) else 0.4
		var exit := 0.5
		if bool(_has.get("neighbors", false)):
			var nb: Variant = _graph.call("neighbors", ni)
			if nb is PackedInt32Array:
				exit = clampf(float((nb as PackedInt32Array).size() - 1) / 2.0, 0.0, 1.0)
		var dist := 1.0
		if avoid.is_finite() and avoid_m > 0.0:
			dist = clampf(p.distance_to(avoid) / (avoid_m * 2.0), 0.0, 1.0)
		var v := 1.0 * prot + 0.8 * field + 0.6 * task + 0.4 * exit + 0.3 * dist - 0.7 * _expo_of(ni) - 0.5 * _danger(g, ni)
		scored.append([v, ni])
		if scored.size() >= CAND_MAX:
			break
	scored.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var out: Array = []
	for e in scored:
		var ni2 := int(e[1])
		if not out.is_empty() and _pos[ni2].distance_to(_pos[int(out[0][0])]) < 8.0 and out.size() < k:
			continue
		out.append([ni2, _pos[ni2]])
		if out.size() >= maxi(k, 1):
			break
	if out.is_empty() and not scored.is_empty():
		out.append([int(scored[0][1]), _pos[int(scored[0][1])]])
	return out


## PINCER A: Ort mit Sicht auf das Ziel (S7 sees), dem eigenen Platz am nächsten, nicht näher als 12 m am Ziel
func _sight_spot(from: Vector3, tgt: int, tp: Vector3) -> Array:
	if tgt < 0 or not _g_ok:
		return [_node_at(from), from]
	var best := -1
	var best_d := INF
	for n in _nodes_near(tp, 45.0, CAND_MAX * 2):
		var ni := int(n)
		if not _goal_ok(ni) or _pos[ni].distance_to(tp) < 12.0:
			continue
		if bool(_has.get("sees", false)) and not bool(_graph.call("sees", ni, tgt)):
			continue
		var d := _pos[ni].distance_to(from) if from.is_finite() else 0.0
		if d < best_d:
			best_d = d
			best = ni
	if best < 0:
		return [_node_at(from), from]
	return [best, _pos[best]]


## Erwartete Ankunft (s) eines Platzes am Ziel: Zeittafel, sonst Luftlinie / 6 m/s
func _eta(src: int, goal: int, from: Vector3, to: Vector3) -> float:
	if src >= 0 and goal >= 0 and bool(_has.get("time_between", false)):
		var t := float(_graph.call("time_between", src, goal))
		if is_finite(t):
			return t
	if from.is_finite() and to.is_finite():
		return from.distance_to(to) / RUN_SPEED
	return 0.0


func _arrivals(g: Dictionary, L: Dictionary, goal: int) -> Array:
	var out: Array = []
	var gp: Vector3 = _pos[goal] if goal >= 0 and goal < _pos.size() else (L["info"] as Dictionary)["pos"]
	for p in _live_seats(g):   # MP-PRÜFUNG (2026-11-30): toter Platz bekam ETA 0 (Mitte INF) und machte eine Zange mit totem Partner
		if int((_seats[int(p)] as Dictionary)["li"]) < 2:
			continue
		var c: Vector3 = (L["centers"] as Dictionary).get(int(p), L["center"])
		out.append(_eta(_node_at(c), goal, c, gp))
	return out


# ==============================================================================
#  H1, BAHN, WEGE
# ==============================================================================

## H1 Ortsbündel (Vertrag 7.2): Ziel ≤ bundle_m von den letzten Zielen der übrigen Computerplätze des Teams; PINCER bis pincer_m nur
## IMPOSSIBLE ohne Passanten. Sonst Ziel = letzter Wegknoten innerhalb der Grenze bzw. der Ort an der Mitte der übrigen Ziele.
func _bundle(p: int, r: Dictionary, g: Dictionary) -> void:
	if _solo or _lanes.has(p):
		return
	var sum := Vector3.ZERO
	var n := 0
	for q in _seats.keys():
		if int(q) == p:
			continue
		if _own_of(int(q)).is_empty():
			continue   # MP-PRÜFUNG (2026-11-30): das eingefrorene letzte Ziel eines ausgelöschten Platzes zieht niemanden mehr an
		var gp: Vector3 = (_seats[q] as Dictionary)["goal_pos"]
		if gp.is_finite():
			sum += gp
			n += 1
	if n == 0:
		return
	var c := sum / float(n)
	var limit := float(_fixed.get("bundle_m", 45.0))
	if str(r.get("method", "")) == "PINCER" and str(g["level"]) == "impossible" and str(_world.get("city", "full")) == "off":
		limit = float(_fixed.get("pincer_m", 90.0))
	var gp2: Vector3 = r.get("goal_pos", Vector3.INF) if r.get("goal_pos") is Vector3 else Vector3.INF
	if not gp2.is_finite() or gp2.distance_to(c) <= limit:
		return
	_st["bundled"] += 1
	var route: PackedInt32Array = r.get("route", PackedInt32Array())
	for i in range(route.size() - 1, -1, -1):
		var ni := route[i]
		if ni >= 0 and ni < _pos.size() and _pos[ni].distance_to(c) <= limit and _goal_ok(ni):
			r["goal"] = ni
			r["goal_pos"] = _pos[ni]
			r["route"] = route.slice(0, i + 1)
			r["bundled"] = true
			return
	var pos := c + (gp2 - c).normalized() * limit * 0.8
	var nn := _node_at(pos) if _g_ok else -1
	if nn >= 0 and not _goal_ok(nn):
		nn = _near_ok(nn, pos)
	r["goal"] = nn
	r["goal_pos"] = _pos[nn] if nn >= 0 else pos
	r["route"] = PackedInt32Array()
	r["bundled"] = true


## Prüfstand-Bahn: Ziel außerhalb des Kreises → zur Mitte gezogen, Knoten im Kreis
func _lane_clamp(p: int, r: Dictionary) -> void:
	if not _lanes.has(p):
		return
	var ln: Dictionary = _lanes[p]
	var c: Vector3 = ln["c"]
	var rad := float(ln["r"])
	var gp: Vector3 = r.get("goal_pos", Vector3.INF) if r.get("goal_pos") is Vector3 else Vector3.INF
	if gp.is_finite() and Vector2(gp.x - c.x, gp.z - c.z).length() <= rad:
		return
	_st["lane_clamped"] += 1
	var to := c
	if gp.is_finite():
		var off := Vector3(gp.x - c.x, 0.0, gp.z - c.z)
		to = c + off.normalized() * rad * LANE_STEP if off.length() > 0.1 else c
	var n := _node_at(to) if _g_ok else -1
	if n >= 0 and (not _goal_ok(n) or not _lane_ok(p, _pos[n])):
		n = -1
	r["goal"] = n
	r["goal_pos"] = _pos[n] if n >= 0 else to
	r["route"] = PackedInt32Array()


func _lane_ok(p: int, pos: Vector3) -> bool:
	if not _lanes.has(p):
		return true
	var ln: Dictionary = _lanes[p]
	var c: Vector3 = ln["c"]
	return Vector2(pos.x - c.x, pos.z - c.z).length() <= float(ln["r"])


## Laufender Weg passt noch (gleiches Ziel, eigener Ort liegt darauf) → Rest des Wegs ohne neue Suche
func _reuse_route(p: int, goal: int) -> PackedInt32Array:
	var s: Dictionary = _seats[p]
	var route: PackedInt32Array = s["route"]
	if goal < 0 or int(s["goal"]) != goal or route.is_empty() or route[route.size() - 1] != goal:
		return PackedInt32Array()
	var here := _node_at(_center_of(_own_of(p)))
	var i := route.find(here)
	if i < 0:
		return PackedInt32Array()
	_st["route_reused"] += 1
	return route.slice(i)


## Weg vom Ort des Platzes zum Ziel über tac_graph.route mit Kantengewichten der Gruppe – NUR nach director.claim_search().
## Rückgabe [Suche erlaubt?, Knotenfolge] (leer = kein Weg bzw. abgelehnt → der Truppführer sucht selbst)
func _route(p: int, goal: int, mul: PackedFloat32Array) -> Array:
	if not bool(_has.get("route", false)) or goal < 0:
		return [true, PackedInt32Array()]
	var src := _node_at(_center_of(_own_of(p)))
	if src < 0:
		return [true, PackedInt32Array()]
	if src == goal:
		return [true, PackedInt32Array([src])]
	if _dir == null or not bool(_dir.call("claim_search")):
		_st["route_denied"] += 1
		return [false, PackedInt32Array()]
	var t0 := Time.get_ticks_usec()
	var path: Variant = _graph.call("route", src, goal, mul)
	var us := Time.get_ticks_usec() - t0
	_st["routes"] += 1
	if _dir.has_method("note_search"):
		_dir.call("note_search", us)
	return [true, path if path is PackedInt32Array else PackedInt32Array()]


## Kantengewichte je Rolle (EASY: kürzester Weg ohne Gewichte, Z. 13)
func _mul_for(g: Dictionary, role: String) -> PackedFloat32Array:
	if int(g["li"]) <= 0:
		return PackedFloat32Array()
	var inf := _infl_of_group(g)
	if inf == null:
		return PackedFloat32Array()
	var a := 0.5
	var c := 1.0
	match role:
		"HUNTER", "FLANK", "SCOUT":
			a = 2.0
		"RETREAT":
			a = 2.0
			c = 2.0
	return inf.call("edge_mul", a, c)


# ==============================================================================
#  OCOKA-HILFEN
# ==============================================================================

## Eröffnung auf einem Weg: erster Front-Ort mit hoher Deckung, sonst erster Front-Ort, sonst Ort bei 60 % des Wegs
func _opening_on(path: PackedInt32Array, front: Dictionary, key: String) -> Dictionary:
	if path.size() < 2:
		return {}
	var goal_i := -1
	var first_front := -1
	var checks := 0
	for i in range(1, path.size()):
		var n := path[i]
		if not front.has(n) or not _goal_ok(n):
			continue
		if first_front < 0:
			first_front = i
		if checks < 8:
			checks += 1
			if _cover_count(_pos[n]) > 0:
				goal_i = i
				break
	if goal_i < 0:
		goal_i = first_front
	if goal_i < 0:
		goal_i = clampi(int(round(float(path.size() - 1) * 0.6)), 1, path.size() - 1)
		while goal_i > 1 and not _goal_ok(path[goal_i]):
			goal_i -= 1
	var goal := path[goal_i]
	var route := path.slice(0, goal_i + 1)
	return {"key": key, "goal": goal, "goal_pos": _pos[goal], "route": route, "via": _route_sector(route), "side": "",
			"value": _opening_value(goal), "counter": false}


## LURK: Abfangort (S6 intercepts der eigenen Basis gegen eine feindliche) an der eigenen Front mit Deckung; sonst ENCOUNTER-Punkt
func _lurk_of(base: int, front: Dictionary) -> Dictionary:
	var best := -1
	var best_v := -INF
	var checks := 0
	var foe_main := {}
	for fb in (_world.get("foe_bases", []) as Array):
		var fbd: Variant = _bases[int(fb)] if int(fb) >= 0 and int(fb) < _bases.size() else null
		if fbd is Dictionary and (fbd as Dictionary).get("routes") is Dictionary:
			for tk in ((fbd as Dictionary)["routes"] as Dictionary).keys():
				for n in _route_of((fbd as Dictionary)["routes"], str(tk), 0):
					foe_main[int(n)] = true
		var key := "%d:%d" % [base, int(fb)]
		var list: Variant = _intercepts.get(key)
		if not (list is PackedInt32Array):
			continue
		for n in (list as PackedInt32Array):
			if not _goal_ok(n) or checks >= 10:
				continue
			checks += 1
			var v := float(_cover_count(_pos[n])) * 0.4 + (0.5 if front.has(n) else 0.0) - _expo_of(n)
			if v > best_v:
				best_v = v
				best = n
	if best < 0:
		for i in _points(TP_ENCOUNTER, base):
			var n2 := _point_node(i)
			if n2 >= 0 and _goal_ok(n2):
				best = n2
				break
	if best < 0:
		return {}
	return {"key": "LURK", "goal": best, "goal_pos": _pos[best], "route": PackedInt32Array(), "via": _sector(_pos[best]),
			"side": "", "value": _opening_value(best) + 0.1, "counter": foe_main.has(best)}


func _opening_value(n: int) -> float:
	return 0.4 * clampf(float(_cover_count(_pos[n])) / 3.0, 0.0, 1.0) + 0.3 * (1.0 - _expo_of(n))


func _front_set(base: int) -> Dictionary:
	var out := {}
	for fb in (_world.get("foe_bases", []) as Array):
		var a := mini(base, int(fb))
		var b := maxi(base, int(fb))
		var f: Variant = _fronts.get("%d:%d" % [a, b])
		if f is PackedInt32Array:
			for n in (f as PackedInt32Array):
				out[n] = true
	return out


func _first_foe_key(base: int, routes: Dictionary) -> String:
	for fb in (_world.get("foe_bases", []) as Array):
		if int(fb) != base and routes.has("base:%d" % int(fb)):
			return "base:%d" % int(fb)
	for k in routes.keys():
		if str(k).begins_with("base:"):
			return str(k)
	return "center"


func _route_of(routes: Dictionary, key: String, k: int) -> PackedInt32Array:
	var list: Variant = routes.get(key)
	if list is Array and k < (list as Array).size() and (list as Array)[k] is PackedInt32Array:
		return (list as Array)[k]
	return PackedInt32Array()


## Himmelsrichtung der Flanke gegenüber dem Hauptweg (−Z = Norden)
func _side_word(flank: PackedInt32Array, mid: PackedInt32Array) -> String:
	if flank.size() < 2 or mid.size() < 2:
		return ""
	var a := _pos[flank[flank.size() / 2]]
	var b := _pos[mid[mid.size() / 2]]
	var d := a - b
	if absf(d.x) < 4.0 and absf(d.z) < 4.0:
		return ""
	if absf(d.x) >= absf(d.z):
		return "EAST" if d.x > 0.0 else "WEST"
	return "SOUTH" if d.z > 0.0 else "NORTH"


func _route_sector(route) -> String:
	if not (route is PackedInt32Array) or (route as PackedInt32Array).is_empty():
		return ""
	var r: PackedInt32Array = route
	return _sector(_pos[r[r.size() / 2]]) if r[r.size() / 2] < _pos.size() else ""


# ==============================================================================
#  GRAPH-ZUGRIFFE (nur Daten und Abfragen 9.1, has_method einmal je Partie)
# ==============================================================================

func _scan_graph() -> void:
	_g_ok = false
	if _graph == null:
		return
	var np: Variant = _graph.get("node_pos")
	var nk: Variant = _graph.get("node_kind")
	if not (np is PackedVector3Array) or (np as PackedVector3Array).is_empty():
		return
	_pos = np
	_kind = nk if nk is PackedByteArray and (nk as PackedByteArray).size() == _pos.size() else PackedByteArray()
	var ex: Variant = _graph.get("expo")
	_expo = ex if ex is PackedFloat32Array and (ex as PackedFloat32Array).size() == _pos.size() else PackedFloat32Array()
	for nm in ["route", "time_between", "sees", "visible_from", "exposure", "fan_dist", "covers_near", "cover_protects",
			"neighbors", "nearest_place", "points", "point_pos", "point_node", "sector_name", "place_at", "level_floor"]:
		_has[nm] = _graph.has_method(nm)
	var hs: Variant = _graph.get("houses")
	if hs is Array:
		for h in (hs as Array):
			if h is Dictionary and (h as Dictionary).get("nodes") is Dictionary:
				var gf: Variant = ((h as Dictionary)["nodes"] as Dictionary).get("GF")
				if gf != null:
					_gf[int(gf)] = true
	var bs: Variant = _graph.get("bases")
	_bases = bs if bs is Array else []
	var fr: Variant = _graph.get("fronts")
	_fronts = fr if fr is Dictionary else {}
	var ic: Variant = _graph.get("intercepts")
	_intercepts = ic if ic is Dictionary else {}
	_center_place = int(_graph.get("center_place")) if _graph.get("center_place") != null else -1
	_g_ok = true


## Erlaubtes Ziel: Ort draußen, Deck oder Erdgeschoss – nie Dach, nie UP-Etage (Aufzug), nie Keller (Vertrag 0)
func _goal_ok(n: int) -> bool:
	if n < 0 or n >= _pos.size():
		return false
	if _kind.is_empty():
		return true
	var k := _kind[n]
	return k == N_PLACE or k == N_DECK or (k == N_LEVEL and _gf.has(n))


## Nächstes erlaubtes Ziel um einen Knoten bzw. eine Lage
func _near_ok(n: int, pos: Vector3) -> int:
	if n >= 0 and _goal_ok(n):
		return n
	var at := pos if pos.is_finite() else (_pos[n] if n >= 0 and n < _pos.size() else Vector3.INF)
	if not at.is_finite():
		return -1
	for c in _nodes_near(at, 40.0, 8):
		if _goal_ok(int(c)):
			return int(c)
	return -1


func _node_at(pos) -> int:
	if not _g_ok or not (pos is Vector3) or not (pos as Vector3).is_finite():
		return -1
	if bool(_has.get("nearest_place", false)):
		return int(_graph.call("nearest_place", pos))
	return int(_graph.call("place_at", pos))


## Die k nächsten Knoten ≤ r (waagerecht), aufsteigend nach Abstand
func _nodes_near(pos: Vector3, r: float, k: int) -> Array:
	var cand: Array = []
	if not _g_ok or not pos.is_finite():
		return cand
	var r2 := r * r
	for i in _pos.size():
		var d := Vector2(_pos[i].x - pos.x, _pos[i].z - pos.z).length_squared()
		if d <= r2:
			cand.append([d, i])
	cand.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var out: Array = []
	for e in cand:
		out.append(int(e[1]))
		if out.size() >= k:
			break
	return out


func _cover_count(pos: Vector3) -> int:
	if not bool(_has.get("covers_near", false)) or not pos.is_finite():
		return 0
	var out: Array = []
	_graph.call("covers_near", pos, COVER_R, Vector3.INF, out)
	return out.size()


func _expo_of(n: int) -> float:
	if n < 0:
		return 0.5
	if _expo.size() == _pos.size() and n < _expo.size():
		return _expo[n]
	if bool(_has.get("exposure", false)):
		return float(_graph.call("exposure", n))
	return 0.5


func _points(kind: int, base: int) -> PackedInt32Array:
	if not bool(_has.get("points", false)):
		return PackedInt32Array()
	var v: Variant = _graph.call("points", kind, base)
	return v if v is PackedInt32Array else PackedInt32Array()


func _point_node(i: int) -> int:
	if not bool(_has.get("point_node", false)):
		return -1
	return int(_graph.call("point_node", i))


func _sector(pos: Vector3) -> String:
	if not _g_ok or not pos.is_finite() or not bool(_has.get("sector_name", false)):
		return ""
	var n := _node_at(pos)
	var s := str(_graph.call("sector_name", n)) if n >= 0 else ""
	if s == "" and bool(_has.get("place_at", false)):
		var n2 := int(_graph.call("place_at", pos))
		s = str(_graph.call("sector_name", n2)) if n2 >= 0 else ""
	return s


func _danger(g: Dictionary, n: int) -> float:
	var inf := _infl_of_group(g)
	return float(inf.call("danger_at", n)) if inf != null else 0.0


func _infl_of_group(g: Dictionary) -> Object:
	var inf: Variant = g.get("infl")
	if inf is Object and is_instance_valid(inf) and bool((inf as Object).call("is_built")):
		return inf
	return null


func _infl_of(player: int) -> Object:
	var gid := group_of(player)
	return _infl_of_group(_groups[gid]) if gid >= 0 else null


# ==============================================================================
#  EIGENE LAGE (nur sense.own, Vertrag 1.6)
# ==============================================================================

func _own_of(p: int) -> Array:
	if _sense == null or not _sense.has_method("own"):
		return []
	var v: Variant = _sense.call("own", p)
	return v if v is Array else []


## MP-PRÜFUNG (2026-11-30) (Befund: ein ausgelöschter Platz fiel auf seine START-Agentenzahl zurück und galt in der Rollen-Sortierung
## als großer Platz): START-Zahl nur, solange der Platz noch nie lebende Agenten hatte (vor dem Erscheinen); danach 0
func _agents_of(p: int) -> int:
	var n := _own_of(p).size()
	if not _seats.has(p):
		return n
	var s: Dictionary = _seats[p]
	if n > 0:
		s["lived"] = true
		return n
	return 0 if bool(s.get("lived", false)) else int(s.get("agents", 0))


## MP-PRÜFUNG (2026-11-30): Plätze der Gruppe mit lebenden Agenten (Reihenfolge wie g.seats); tote Plätze bekommen keine Rolle
func _live_seats(g: Dictionary) -> Array:
	var out: Array = []
	for p in (g["seats"] as Array):
		if not _own_of(int(p)).is_empty():
			out.append(int(p))
	return out


## MP-PRÜFUNG (2026-11-30) (Befund: MAIN wurde nur bei setup/add_seat/remove_seat/set_solo bestimmt – nach dem Tod des MAIN-Platzes
## liefen foes_for/heard/fights/pings um seinen eingefrorenen Blickpunkt): MAIN ohne lebende Agenten → lebender Platz mit den meisten
## Agenten (_main_seat). Ganz ausgelöschte Gruppe: MAIN bleibt (die Gruppe ruht ohnehin, plan_tick)
func _refresh_main(g: Dictionary) -> void:
	var list: Array = g["seats"]
	if list.size() < 2 or not _own_of(int(g["main"])).is_empty():
		return
	var m := _main_seat(list)
	if m != int(g["main"]) and not _own_of(m).is_empty():
		g["main"] = m


func _center_of(list: Array) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for o in list:
		var p: Vector3 = _v3(o, "pos")
		if p.is_finite():
			sum += p
			n += 1
	return sum / float(n) if n > 0 else Vector3.INF


func _group_center(g: Dictionary) -> Vector3:
	var all: Array = []
	for p in (g["seats"] as Array):
		all.append_array(_own_of(int(p)))
	return _center_of(all)


func _all_arrived(g: Dictionary, L: Dictionary) -> bool:
	# MP-PRÜFUNG (2026-11-30): nur Plätze mit lebenden Agenten – ein toter Platz (Mitte INF) hielt OPENING/THIRD/Verlegung für immer an
	for p in _live_seats(g):
		var s: Dictionary = _seats[int(p)]
		var gp: Vector3 = s["goal_pos"]
		var c: Vector3 = (L["centers"] as Dictionary).get(int(p), Vector3.INF)
		if not gp.is_finite() or not c.is_finite() or c.distance_to(gp) > ARRIVE_M:
			return false
	return true


func _sees_any(p: int, now: int) -> bool:
	if _sense == null:
		return false
	for e in (_sense.call("foes_for", p, now) as Array):
		if bool((e as Dictionary).get("visible", false)) and not bool((e as Dictionary).get("dead", false)):
			return true
	return false


## IMPOSSIBLE: eigene Agenten an hoher Deckung (S8 ≤ 2 m) – Hälfte reicht
func _in_cover(own: Array) -> bool:
	if not bool(_has.get("covers_near", false)) or own.is_empty():
		return false
	var n := 0
	for o in own:
		var p: Vector3 = _v3(o, "pos")
		if not p.is_finite():
			continue
		var out: Array = []
		_graph.call("covers_near", p, 2.0, Vector3.INF, out)
		if not out.is_empty():
			n += 1
	return n * 2 >= own.size()


func _higher(own: Array, known: Array) -> bool:
	var a := _center_of(own)
	var b := _center_of(known)
	return a.is_finite() and b.is_finite() and a.y > b.y + 2.0


func _forced_hold(L: Dictionary) -> bool:
	for p in (L["centers"] as Dictionary).keys():
		if str(_forced.get(int(p), "")) == "HOLD":
			return true
	return false


# ==============================================================================
#  ÖFFENTLICHES KARTENWISSEN (Director.world_of: Starts und Basen = Stammspieler-Wissen, keine Sitzart)
# ==============================================================================

func _foe_start_pos() -> Array:
	var v: Variant = _world.get("foe_starts")
	return v if v is Array else []


func _own_start_pos() -> Array:
	var v: Variant = _world.get("own_starts")
	return v if v is Array else []


func _nearest_of(list: Array, to: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for x in list:
		if not (x is Vector3) or not (x as Vector3).is_finite():
			continue
		var d := (x as Vector3).distance_to(to) if to.is_finite() else 0.0
		if d < best_d:
			best_d = d
			best = x
	return best


## JAGD+LEBEN (2026-11-24), F1: große Karte = ein eigener öffentlicher Startplatz und der nächste fremde liegen ≥ BIG_MAP_M auseinander
## (Stammspieler-Wissen aus world_of, einmal je Partie gerechnet)
func _big_map() -> bool:
	if _big < 0:
		var best := INF
		for o in _own_start_pos():
			if not (o is Vector3):
				continue
			var op: Vector3 = o
			if not op.is_finite():
				continue
			var f := _nearest_of(_foe_start_pos(), op)
			if f.is_finite():
				best = minf(best, Vector2(f.x - op.x, f.z - op.z).length())
		_big = 1 if is_finite(best) and best >= float(_plan_const("BIG_MAP_M", 180.0)) else 0
	return _big == 1


# ==============================================================================
#  POLIZEI (JAGD+LEBEN (2026-11-24), K3) – nur die eigene Fahndungsanzeige und selbst gesehene Polizei (sense.city/police_known)
# ==============================================================================

## Ist ein Platz der Gruppe GESUCHT? sense.city zeigt genau, was die Fahndungsanzeige eines Menschen für seine Agenten zeigt; ohne
## Stadt (city "off") leer = nein
func _group_wanted(g: Dictionary) -> bool:
	if _sense == null or not _sense.has_method("city"):
		return false
	for p in (g["seats"] as Array):
		var c: Variant = _sense.call("city", int(p))
		if c is Dictionary and bool((c as Dictionary).get("wanted", false)):
			return true
	return false


## Erinnerte Polizei des Teams (sense.police_known: von eigenen Agenten gesehen bzw. Schütze eines Treffers auf sie), jüngste zuerst,
## höchstens COPS_MAX: [{"pos", "age_s"}]
func _cops(now: int) -> Array:
	var out: Array = []
	if _sense == null or not _sense.has_method("police_known"):
		return out
	var v: Variant = _sense.call("police_known", now)
	if not (v is Array):
		return out
	for e in (v as Array):
		if out.size() >= COPS_MAX:
			break
		if _v3(e, "pos").is_finite():
			out.append(e)
	return out


## Erinnerte Polizisten höchstens r (waagerecht) um p
func _cops_near(cops: Variant, p: Vector3, r: float) -> int:
	if not (cops is Array) or not p.is_finite():
		return 0
	var n := 0
	for e in (cops as Array):
		var cp := _v3(e, "pos")
		if cp.is_finite() and Vector2(cp.x - p.x, cp.z - p.z).length() <= r:
			n += 1
	return n


## Polizei-Schicht für den Einfluss der Gruppe: GESUCHT volles Gewicht (Polizei schießt auf Sicht), sonst wenig (ein Gefecht dort
## machte GESUCHT); verblasst über COP_KEEP_S. [{"pos", "w"}]
func _cop_layer(g: Dictionary, now: int) -> Array:
	var out: Array = []
	var cops := _cops(now)
	if cops.is_empty():
		return out
	var w := float(_plan_const("COP_W_WANTED", 1.0)) if _group_wanted(g) else float(_plan_const("COP_W_CALM", 0.35))
	var keep := maxf(float(_plan_const("COP_KEEP_S", 20.0)), 1.0)
	for e in cops:
		var age := float((e as Dictionary).get("age_s", 0.0))
		var wf := w * clampf(1.0 - age / keep, 0.0, 1.0)
		if wf > 0.0:
			out.append({"pos": _v3(e, "pos"), "w": wf})
	return out


# ==============================================================================
#  KLEINES
# ==============================================================================

## DER Würfel des Kommandanten (Team-RNG des Directors, Vertrag 2.4); ohne RNG 0,5 (nie eine globale Zufallszahl)
func _roll() -> float:
	return _rng.randf() if _rng != null else 0.5


func _now() -> int:
	if _dir != null and _dir.has_method("now_ms"):
		return int(_dir.call("now_ms"))
	return 0


func _react_ms(g: Dictionary) -> int:
	var row: Dictionary = g["row"]
	return int(1000.0 * maxf(float(row.get("react_floor_s", 0.35)), float(row.get("react_s", 0.6))))


func _base(id: String) -> float:
	for m in _methods:
		if str((m as Dictionary).get("id", "")) == id:
			return float((m as Dictionary).get("base", 0.5))
	return 0.5


func _max_s(id: String) -> float:
	for m in _methods:
		if str((m as Dictionary).get("id", "")) == id:
			return float((m as Dictionary).get("max_s", 30.0))
	return 30.0


func _stance(role: String, row: Dictionary) -> float:
	if _plans != null:
		return float(_plans.call("stance_for", role, row))
	return minf(float(row.get("stance_hold", -0.7)), 0.5)


func _level_index(level: String) -> int:
	if _plans != null:
		return int(_plans.call("level_index", level))
	return 1


func _plan_const(key: String, fallback) -> Variant:
	return _pc.get(key, fallback)


func _dps(weapon: String, dist: float) -> float:
	var s: Dictionary = WeaponStats.of(weapon)
	var iv := maxf(float(s.get("interval", 0.5)), 0.05)
	var reach := maxf(float(s.get("range", 20.0)), 1.0)
	var p_hit := clampf(1.0 - dist / reach, 0.2, 0.9)
	return float(s.get("damage", 10.0)) / iv * GameRules.factor(weapon) * p_hit


static func _v3(d, key: String) -> Vector3:
	if not (d is Dictionary):
		return Vector3.INF
	var v: Variant = (d as Dictionary).get(key)
	return v if v is Vector3 else Vector3.INF
