extends Node
## squad_lead.gd – TRUPPFÜHRER je Computerplatz (Knoten unter dem Team-Kommandanten; den Namen gibt der Director).
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 8 (Schnittstelle 8.1, Ablauf 8.2, Wege und Festhänger 8.5),
## KONZEPT mp_ki 2.4/4.1/4.2. Angelegt vom Director (bot_director.gd) per load(); kein class_name, nur load(). Der Gefechtsteil
## steckt in squad_drills.gd (RefCounted, hier per load() angelegt, drills.setup(self)).
##
## LESEWEGE (abschließend, Vertrag 8.1): Feinde NUR sense.foes_for(player, now) (Verzug und Gedächtnis DIESES Platzes), heard, pings,
## warnings, under_fire, possible/possible_best – nie ein Feindknoten (den holt erst die Hand beim Ausführen). Eigener Zustand NUR
## sense.own(player). Vom Kommandanten NUR board.role_of und commander.forecast(player). Vom Graphen die Abfragen aus 9.1 und seine
## Kartendaten (Lagen, Arten, Kanten, Laufraster: Stammspieler-Wissen, keine Figur). Deckung über sense.cover_near/footprints_near
## und S8 covers_near (squad_drills).
## HAND: jeder Befehl geht als Aktion an hand.request (Vorrang 0 ÜBERLEBEN · 1 FEUER · 2 STELLUNG · 3 AUFTRAG); die Hand prüft
## Verzug, Rhythmus und Aufmerksamkeit und führt über die Befehlsschicht aus. Hier wird nichts direkt bewegt, gesetzt oder
## beschädigt. Zufall NUR aus dem übergebenen RandomNumberGenerator des Platzes (Vertrag 2.4). Kein Ausdruck je Bild.
##
## Ablauf je think (Vorrang von oben, Vertrag 8.2): 1 Warnungen ausweichen · Medikit · 2 Kontakt neu (G13) und Salven · 3 alle 2 s
## Gefechtsvorhersage (ADVANCE / halten / FALL BACK) · 4 Werkzeug (MD-9 von hinten) · Stadtregeln · 5 Auftrag (Rolle der Tafel,
## Weg über den Graphen) · 6 Suchen (Möglichkeitsmenge, Gehörtes mit fooled_p).
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), scratchpad e3n/NACHARBEIT.md K4/K18: move_point und Festhänger nur bei Befehlen an die
## ganze Gruppe (req), dazu forced_method() und pushing() für Drills, Director und Treiber.
## PAKET BTS (2026-11-24), scratchpad paket_bts/VERTRAG.md 2.1: (a) Untertauchen bei GESUCHT mit Frist hide_max_s, Abbruch (TIME, PINGED,
## HIT, SEEN; SD/LAST TWO für immer), Versteck nur im Haus oder ohne Zeugen, danach hide_again_s Sperre und zurück zur Rolle (set_hide).
## (b) Festhänger JE AGENT (_track_agents) mit dreistufiger Leiter neuer Zwischenziele; Befreiungsbefehle tragen "unstuck" und sind nie
## Gruppenziel (req) – deckt einer alle Lebenden, ruhen Rollenwege (Vorrang 3) bis zum Zwischenziel bzw. detour_s (_unstuck_over).
## (c) Protokoll bot_cmd/bot_idle im Ring (take_log, der Director hängt es an log_rows).

const Walker = preload("res://scripts/characters/walker.gd")
const Squads = preload("res://scripts/net/squads.gd")
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const SQUAD_DRILLS_PATH := "res://scripts/ai/squad_drills.gd"

# Arten aus tac_graph.gd (Kopien – tac_graph nur per load(), Vertrag 1.3)
const N_PLACE := 0
const N_LEVEL := 1
const N_DECK := 2
const K_WALK := 0
const K_DOOR := 1
const K_LIFT := 2
const K_KIOSK := 3
const K_TUNNEL := 4
const TP_ENCOUNTER := 0
const TP_REGROUP := 1
const TP_FALLBACK := 2
const TP_HIDE := 3
const PICK_DY := 2.5                 # Laufraster: Schicht höchstens so weit über/unter der Abfragehöhe (wie tac_graph)

# Feste Ausführungswerte, falls MpTuning.BOT_FIXED fehlt (= Vertrag 3)
const FIXED_DEFAULT := {"burst_s": 1.0, "burst_gap_s": 0.35, "draw_ahead_m": 25.0, "bound_m": [12.0, 25.0], "regroup_m": 25.0,
		"bundle_m": 45.0, "pincer_m": 90.0, "stuck_s": 5.0, "detour_s": 8.0, "move_gap_s": 0.5, "move_same_m": 3.0,
		"civil_line_m": 1.2, "civil_area_m": 2.0, "police_m": 30.0, "warn_slack_s": 0.2, "stop_speed": 0.5, "stop_wait_s": 0.8,
		"grenade_late_s": 0.5, "public_floor_calm": 0.4, "public_floor_full": 0.7,
		# E4a (2026-11-23), Vertrag E4 2/3.5/5.5: Rückfall der neuen BOT_FIXED-Schlüssel (mp_tuning.gd 381 ff.)
		"peak_floor": 2, "kit_cover_wait_s": 1.5, "kit_emergency_hp": 20, "step_walk_m": [6.0, 10.0], "step_run_m": [10.0, 16.0],
		"friend_step_gap_s": 1.5, "range_seek_m": 15.0, "team_draw_m": 40.0, "public_hide": 0.3, "public_busy": 0.6,
		"fight_window_s": 10.0, "third_wait_s": 15.0, "third_radius_m": 40.0,
		# PAKET BTS (2026-11-24), Vertrag 2.1/3.1: Rückfall der neuen BOT_FIXED-Schlüssel (Versteck-Frist, Sperre, Stillstandszeile)
		"hide_max_s": 25.0, "hide_again_s": 40.0, "idle_log_s": 15.0}

const WP_REACH := 8.0                # nächster Wegpunkt, sobald die Mitte so nah am aktuellen ist (8.2 Punkt 5)
const GOAL_REACH := 3.0              # Ziel erreicht
const TURN_DEG := 30.0               # Wegpunkt bei Richtungswechsel über diesem Winkel
const CONTACT_AHEAD_M := 60.0        # ab hier vor dem erwarteten Kontakt gehen und springen
const DANGER_WALK := 0.3             # Gefahr, ab der gegangen wird
const FORECAST_MS := 2000            # Gefechtsvorhersage alle 2 s
const FLOOR_GAP_MS := 10000          # höchstens eine neue Etage oder ein Durchgang je 10 s
const LIFT_LEAD_M := 2.5             # Aufzug: Führer so nah an der Tür
const LIFT_RIDE_M := 6.0             # … Mitfahrer so nah
const LIFT_WAIT_MS := 40000          # Aufzugsfahrt aufgeben (anderer Weg)
const PORTAL_WAIT_MS := 20000        # Kiosk/Tunnel aufgeben
const LEVEL_DY := 2.0                # „auf der Zielebene“: Höhenunterschied höchstens
const STUCK_MOVE_M := 0.5            # Festhänger: weniger bewegt als das
const DETOUR_HOP_M := 10.0           # Festhänger: Zwischenziel so weit auf dem erreichbaren Weg
const AVOID_MUL := 1000.0            # Kantenpreis gemiedener Portale (sperrt nicht, macht nur teuer)
const HOUSE_P := 0.6                 # Suchen: Häuser nur ab dieser Wahrscheinlichkeit (8.2 Punkt 6)
const SAFE_MS := 6000                # Rückzug: sicher, wenn so lange kein Kontakt
const RETREAT_MS := 20000            # Rückzug höchstens so lange (mode_plans RETREAT max_s)
const GATHER_MAX_MS := 8000          # Sammeln: höchstens so lange warten
const HOLD_ROLES := ["HOLD", "LURK", "OVERWATCH", "RESERVE", "REGROUP", "RETREAT", "FALLBACK"]
const PUSH_ROLES := ["HUNTER", "FLANK", "MID", "MAIN", "SCOUT", "OPENING"]
const MD9 := "molecular_dissolver"
const MD9_REACH := 2.0               # MD-9 nur an einen Feind so nah (8.2 Punkt 4)
const AG_SLOT_M := 4.0               # PAKET BTS (2026-11-24): Agent am Gruppenziel = ≤ GOAL_REACH + so viel (Platz in der Formation)
const LOG_MAX := 64                  # PAKET BTS (2026-11-24): Protokollring (bot_cmd/bot_idle) höchstens so lang, älteste fallen raus

# --- Anlage (Vertrag 8.1) ---
var director = null
var main = null
var player := 0
var level := "medium"
var row: Dictionary = {}
var rng = null
var sense = null
var board = null
var commander = null
var graph = null
var hand = null
var drills = null
var fixed: Dictionary = {}
var team := 0

# --- Lage je think (die Drills lesen sie, Ändern nur hier) ---
var now := 0
var dt_s := 0.0
var own_list: Array = []             # sense.own(player) – nur lebende Agenten mit gültigem Knoten
var nodes_list: Array = []           # deren Knoten (EIGENE Agenten, für die Aktionen)
var foe_list: Array = []             # sense.foes_for(player, now)
var heard_list: Array = []           # sense.heard(player) (ohne Id)
var center := Vector3.INF            # Mitte der lebenden eigenen Agenten
var role: Dictionary = {}            # jüngste ROLE der Tafel (mit Leseverzug der Stufe)
var forecast_v := 1.0
var walk_only := false               # Stadtregel: Polizei in Sicht → gehen (JAGD+LEBEN (2026-11-24): nur, solange nicht GESUCHT)
var public_now := 0.0                # Öffentlichkeit am Platz (sense.city, mit Untergrenze)
var wanted := false                  # JAGD+LEBEN (2026-11-24), K3: eigene Fahndungsanzeige GESUCHT (sense.city, Stufe ≥ 2)
var police_pts: Array = []           # … Polizei, die eigene Agenten gerade sehen (sense.city.police, Lagen ≤ police_m)
var last_move_ms := -100000
var move_point := Vector3.INF
var moved_now := false               # in diesem think schon ein MOVE-artiger Befehl
var fight_end_ms := -100000
var graph_ok := false
var _cf := -1.0                       # E4a (2026-11-23): Stadtfaktor der Partie (sense.city_factor, einmal gelesen)
var team_draws := 0                   # E4a (2026-11-23), 2 (1c): frühes Ziehen auf Teamsicht

# --- Graph (Kartendaten, nur lesen) ---
var _npos := PackedVector3Array()
var _nkind := PackedByteArray()
var _nhouse := PackedInt32Array()
var _ekind := PackedByteArray()
var _ea := PackedInt32Array()
var _eb := PackedInt32Array()
var _adj_s := PackedInt32Array()
var _adj_e := PackedInt32Array()
var _my_base := -1
var _front := {}                     # Knoten → true (Front-Orte der eigenen Basis)
var _encounter := {}                 # Knoten → true (ENCOUNTER-Punkte der eigenen Basis)
var _start_pos := Vector3.INF        # eigene Lage beim ersten think (Basis, Rückfall 0)

# --- Weg ---
var _route := PackedInt32Array()
var _wps: Array = []                 # {node, point, edge, kind}
var _wp_i := 0
var _route_goal := -1
var _need_route := false
var _route_sig := ""
var _avoid := {}                     # Kante → Faktor (Umweg nach Festhänger, gescheiterte Portale)
var _contact_pos := Vector3.INF      # erwarteter Kontakt auf dem Weg (ENCOUNTER, sonst Front-Ort)
var _portal_ms := -1                 # laufende Aufzugs-/Tunnelaktion seit
var _portal_y := 0.0
var _floor_ms := -100000
var _bound_halt := 0                 # Sprünge: Halt bis
var _gather_from := -1
var _gather_done := false
var _rallied := false
var _goto := -1                      # Prüfstand-Ziel (debug_goto)
var _goal_pos := Vector3.INF         # Ziel ohne Graph (Rückfall 0) bzw. Suchziel
var _arrived_ms := -1                # am Ziel seit
var _idle_ref := Vector3.INF
var _idle_ms := 0

# --- Festhänger ---
var _stuck_ref := Vector3.INF
var _stuck_s := 0.0
var _stuck_phase := 0
var _stuck_target := Vector3.INF     # Ziel des letzten angenommenen move (bleibt, auch wenn move_point zum Neuschicken frei wird)
var _reissued := false               # nach halber stuck_s einmal neu geschickt (die Hand kann einen wartenden move verwerfen)
var _reissue_pending := false
var _detour_at := 0
var stuck := 0
# PAKET BTS (2026-11-24), Vertrag 2.1 (b): Festhänger je Agent (Agenten-Id → {"ref", "ms", "tries", "next", "idle", "last", "hang"}) und
# das laufende Befreiungsziel, wenn ein Befreiungsbefehl alle Lebenden deckt (−1 = ganze Gruppe bzw. _detour)
var _ag := {}
var _unstuck_until := 0
var _unstuck_pt := Vector3.INF
var _unstuck_id := -1
var _nav_busy := false               # _unstuck_target: Physikbild vergeben (claim_nav_query) → nichts zählen, nächstes think
var _unstuck_stage := 0              # … benutzte Stufe der Leiter (Protokoll „unstuck<n>“)

# --- Zustand ---
var _held := false
var _forced := ""
var _hold_spot := Vector3.INF
var _lane_c := Vector3.INF
var _lane_r := 0.0
var _lane_foe := Vector3.INF         # gespiegelter Startplatz in der Bahn („Feindbasis“)
var _role_sig := ""
var plan_changes := 0
var _t_first := -1
var _fc_ms := -100000
var _retreat_until := -1
var _retreat_goal := Vector3.INF
var _hide_goal := Vector3.INF
var _hide_stage := 99
var _hide_since := -1                # PAKET BTS (2026-11-24), 2.1 (a): Bot-Uhr des laufenden Verstecks (−1 = keins)
var _hide_block_until := 0           # … nach einem Abbruch kein neues Versteck bis (1 << 30 = bis Partieende)
var hides := 0                       # … Verstecke dieser Partie (Protokoll, stats)
var hide_why := ""                   # … Grund des letzten Abbruchs (TIME, PINGED, HIT, SEEN, NO SPOT, SD, LAST TWO)
var _log: Array = []                 # PAKET BTS (2026-11-24), 2.1 (c): Protokollzeilen bot_cmd/bot_idle (take_log)
var log_dropped := 0
var _wait_until := 0                 # gewolltes Warten (Aufzug, Sammeln, Halt) – kein Festhänger
var _hop_on := false                 # Sprung läuft (Halt erst nach der Ankunft)
var _ready_sent := false             # PINCER B: INTENT „READY“ gemeldet
var _ready_ms := -1                  # PINCER A: „READY“ des Partners gelesen (Bot-Uhr), −1 = noch nicht
var _ready_check_ms := -100000
var _stance_now := 99.0
var _push := false
var _ping_t := -1
var _ping_chase := Vector3.INF
var _ping_chase_until := 0
var _heard_seen := {}
var _investigate := Vector3.INF
var _investigate_until := 0
var _md9_id := 0
var _md9_back_ms := 0
var _md9_slot := -1
var _cmds := 0

# --- Messung ---
var _us_total := 0
var _us_max := 0
var _thinks := 0
var _frames := 0


# ==============================================================================
#  SCHNITTSTELLE (Vertrag 8.1)
# ==============================================================================

func setup(p_director: Node, p_main: Node, p_player: int, p_level: String, p_row: Dictionary, p_rng, p_sense, p_board,
		p_commander, p_graph, p_hand) -> void:
	director = p_director
	main = p_main
	player = p_player
	level = p_level.to_lower()
	row = p_row
	rng = p_rng
	sense = p_sense
	board = p_board
	commander = p_commander
	graph = p_graph
	hand = p_hand
	fixed = _fixed_table()
	team = Squads.team_of_player(player)
	_read_graph()
	var ds = load(SQUAD_DRILLS_PATH)
	if ds != null:
		drills = ds.new()
		drills.setup(self)


## Ein think im Takt lead_hz (der Director verteilt, ≤ 2 je Bild für alle CPU)
func think(now_ms: int) -> void:
	var t0 := Time.get_ticks_usec()
	dt_s = clampf(float(now_ms - now) / 1000.0, 0.0, 1.0) if now > 0 else 0.0
	now = now_ms
	if _t_first < 0:
		_t_first = now_ms
	if not _held:
		_think()
	var us := Time.get_ticks_usec() - t0
	_us_total += us
	_us_max = maxi(_us_max, us)
	_thinks += 1


## Jedes Bild (Director): Hand, Abzug-Pflege (Salvenende), Festhänger-Uhr
func frame(delta: float, now_ms: int) -> void:
	_frames += 1
	if hand != null:
		hand.frame(delta, now_ms)
	if _held:
		return
	if drills != null:
		drills.frame(now_ms)
	if _stuck_target.is_finite():
		_stuck_s += delta


func set_level(p_level: String, p_row: Dictionary) -> void:
	level = p_level.to_lower()
	row = p_row
	_stance_now = 99.0
	if drills != null:
		drills.on_level()


func hold(on: bool) -> void:
	_held = on
	if hand != null:
		hand.hold(on)
	if on and drills != null:
		drills.stop_fire()


## Prüfstand (debug_reset): Pläne, Wege, Gefecht, Fehlerbudget. Erzwungene Methode, Bahn und Halt bleiben.
func reset() -> void:
	_clear_route()
	_goto = -1
	_goal_pos = Vector3.INF
	_retreat_until = -1
	_hide_goal = Vector3.INF
	_ping_chase = Vector3.INF
	_investigate = Vector3.INF
	_heard_seen.clear()
	_role_sig = ""
	role = {}
	_stuck_s = 0.0
	_stuck_phase = 0
	_stuck_target = Vector3.INF
	_reissued = false
	_reissue_pending = false
	move_point = Vector3.INF
	# PAKET BTS (2026-11-24): Befreiung, Festhänger je Agent und Versteck-Uhr mit zurücksetzen (sonst sperrte ein altes Fenster die Rolle)
	_unstuck_until = 0
	_unstuck_pt = Vector3.INF
	_unstuck_id = -1
	_ag.clear()
	_hide_stage = 99
	_hide_since = -1
	_hide_block_until = 0
	_avoid.clear()
	_fc_ms = -100000
	_stance_now = 99.0
	if drills != null:
		drills.reset()


## Prüfstand: Ziele und Wegpunkte nur im Kreis; „Mitte“ = Bahnmitte, „Feindbasis“ = gespiegelter Startplatz der Bahn
func set_lane(p_center: Vector3, radius: float) -> void:
	if radius <= 0.0 or not p_center.is_finite():
		_lane_c = Vector3.INF
		_lane_r = 0.0
		_lane_foe = Vector3.INF
		return
	_lane_c = p_center
	_lane_r = radius
	var me := center if center.is_finite() else _own_center_now()
	if me.is_finite():
		_lane_foe = Vector3(2.0 * p_center.x - me.x, p_center.y, 2.0 * p_center.z - me.z)
	else:
		_lane_foe = p_center
	_clear_route()


## Prüfstand (debug_goto): Weg über den Graphen samt Portalen zu einem Knoten (auch Dach/Aufzugs-Etage – nur hier)
func goto_node(node: int) -> bool:
	if not graph_ok or node < 0 or node >= _npos.size():
		return false
	_goto = node
	_clear_route()
	_need_route = true
	_route_goal = node
	_arrived_ms = -1
	return true


## Prüfstand (debug_force): Methode erzwingen ("" = aus). HOLD hält an einer Deckung der Bahn, HUNT sucht den Feind.
func force(method: String) -> void:
	_forced = method.to_upper()
	_hold_spot = Vector3.INF
	_arrived_ms = -1


## Messwerte (Vertrag 7.1/16.3) – nur Director und Treiber lesen sie
func probe() -> Dictionary:
	var hs: Dictionary = _dict(hand, "stats", [])
	var out := {"level": level, "react": hs.get("react", PackedFloat32Array()), "react_busy": hs.get("react_busy", 0),
		"react_violations": hs.get("react_violations", 0), "fog_rej": hs.get("fog_rej", 0), "fog_drop": hs.get("fog_drop", 0),
		"apm": {"mean": hs.get("apm_mean", 0.0), "peak2": hs.get("apm_peak2", 0.0)}, "points": hs.get("points", []),
		"gait": _dict(sense, "gait_counts", [player]), "stuck": stuck, "plan_changes": plan_changes,
		"plan_minutes": float(maxi(0, now - _t_first)) / 60000.0 if _t_first >= 0 else 0.0, "mistakes": mistakes()}
	if drills != null:
		var dp: Dictionary = drills.measures()
		for k in dp.keys():
			out[k] = dp[k]
	return out


func mistakes() -> Array:
	return drills.mistake_list() if drills != null else []


func stats() -> Dictionary:
	var out := {"us_total": _us_total, "us_max": _us_max, "frames": _thinks, "thinks": _thinks, "ticks": _frames, "cmds": _cmds,
		"stuck": stuck, "plan_changes": plan_changes, "route": _wps.size(), "graph": graph_ok, "team_draws": team_draws,
		# PAKET BTS (2026-11-24), Vertrag 2.1 (b)/(c): Befreiung läuft, Verstecke, Alter des laufenden Verstecks, verlorene Protokollzeilen
		"unstuck_on": now < _unstuck_until, "hides": hides, "hide_s": hide_age_s(), "log_dropped": log_dropped}
	return out


## PAKET BTS (2026-11-24), Vertrag 2.1 (c): Protokollzeilen bot_cmd/bot_idle seit dem letzten Abholen (der Director hängt sie an
## log_rows); danach beginnt eine neue Liste
func take_log() -> Array:
	var out := _log
	_log = []
	return out


# ==============================================================================
#  HILFEN FÜR DIE DRILLS (Lage, Aktionen, Würfel)
# ==============================================================================

## Aktion an die Hand (Vorrang, Feind nur als Id + letzte Lage). true = eingereiht.
func req(a: Dictionary) -> bool:
	if hand == null or _held or nodes_list.is_empty():
		return false
	var kind := str(a.get("kind", ""))
	if not a.has("agents"):
		a["agents"] = nodes_list.duplicate()
	# nur gültige EIGENE Knoten (Salvenende im Bild nach einem Verlust)
	var ags: Array = []
	var given = a["agents"]
	if given is Array:
		for nd in (given as Array):
			if nd != null and is_instance_valid(nd):
				ags.append(nd)
	if ags.is_empty():
		return false
	a["agents"] = ags
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K4: Bewegungsziel und Festhänger-Uhr nur für Befehle an die GANZE Gruppe. Ein Teil
	# (Linie suchen, Überwachen im Wechsel, Deckung einzeln, Stopp der Feuergruppe) setzt kein move_point – sonst gälte der ganze
	# Trupp als laufend (advance gesperrt) und die Festhänger-Uhr liefe für einen Teilsprung
	var whole: bool = ags.size() >= nodes_list.size()
	if not a.has("at"):
		a["at"] = a.get("point", center) if kind == "move" else center
	if kind == "move":
		var p: Vector3 = a.get("point", Vector3.INF)
		if not p.is_finite():
			return false
		a["point"] = clamp_lane(p)
		if not a.has("node"):
			a["node"] = -1
		if walk_only and bool(a.get("run", false)) and int(a.get("prio", 3)) > 0:
			a["run"] = false
	# PAKET BTS (2026-11-24), Vertrag 2.1 (b), Prüfbefund 3: Befreiungsbefehle ("unstuck") sind NIE Gruppenziel – sie setzen weder
	# move_point noch die Festhänger-Uhr (sonst schickten _route_move/_walk_to nach 0,5 s den Rollenweg neu und jedes Zwischenziel des
	# LETZTEN Agenten verpuffte). Sperre an EINER Stelle: solange ein Befreiungsziel alle Lebenden führt, ruhen Aufträge mit Vorrang 3
	# (Rollenweg, Sammeln, Suchen, Versteck); Gefechtsdrills (0–2), draw, stop und weitere Befreiungen bleiben frei
	var unstuck := bool(a.get("unstuck", false))
	if kind == "move" and not unstuck and int(a.get("prio", 3)) >= 3 and now < _unstuck_until:
		return false
	var ok := bool(hand.request(a))
	if kind == "move" and whole and _reissue_pending and not unstuck:
		_reissue_pending = false
		if not ok:
			move_point = _stuck_target   # schon ausgeführt (die Hand lehnt denselben Punkt ab) → weiter auf Festhänger achten
	if ok:
		_cmds += 1
		if kind == "move" or kind == "stop":
			# Rhythmus (move_gap_s, einer je think) gilt weiter für JEDEN move bzw. stop
			last_move_ms = now
			moved_now = true
			if kind == "move" and unstuck:
				if whole:
					# deckt alle Lebenden (der letzte Agent bzw. _detour): Rollenwege ruhen bis zum Zwischenziel, höchstens detour_s
					_unstuck_until = now + int(fx("detour_s") * 1000.0)
					_unstuck_pt = a["point"]
					var uid := _id_of_node(ags[0]) if ags.size() == 1 else 0
					_unstuck_id = uid if uid > 0 else -1
			elif kind == "move" and whole:
				move_point = a["point"]
				_stuck_target = move_point
				_stuck_ref = center
				_stuck_s = 0.0
				_reissued = false
			elif kind == "stop" and whole:
				move_point = Vector3.INF
				_stuck_target = Vector3.INF
			_log_cmd(a, kind, ags)
	return ok


## Darf jetzt ein MOVE-artiger Befehl hinaus (Rhythmus move_gap_s, einer je think)?
func can_move() -> bool:
	return not moved_now and now - last_move_ms >= int(float(fixed.get("move_gap_s", 0.5)) * 1000.0)


## Würfel des Platzes (0..1) – die EINE Zufallsquelle (Vertrag 2.4)
func roll() -> float:
	if rng == null:
		return 0.5
	return rng.randf()


func is_level(at_least: String) -> bool:
	var order := ["easy", "medium", "hard", "impossible"]
	return order.find(level) >= order.find(at_least)


func fx(key: String) -> float:
	return float(fixed.get(key, FIXED_DEFAULT.get(key, 0.0)))


func lane_on() -> bool:
	return _lane_c.is_finite() and _lane_r > 0.0


## Ziel in die Bahn ziehen (Prüfstand); ohne Bahn unverändert
func clamp_lane(p: Vector3) -> Vector3:
	if not lane_on() or not p.is_finite():
		return p
	var d := Vector2(p.x - _lane_c.x, p.z - _lane_c.z)
	var lim := maxf(_lane_r - 2.0, 1.0)
	if d.length() <= lim:
		return p
	d = d.normalized() * lim
	return Vector3(_lane_c.x + d.x, p.y, _lane_c.z + d.y)


func in_lane(p: Vector3) -> bool:
	return not lane_on() or Vector2(p.x - _lane_c.x, p.z - _lane_c.z).length() <= _lane_r


## Mittleres Tempo (m/s) der Agenten (Knotenliste) bzw. aller
func mean_speed(agents: Array = []) -> float:
	var s := 0.0
	var n := 0
	for a in own_list:
		if agents.is_empty() or agents.has(a.get("node")):
			s += float(a.get("speed", 0.0))
			n += 1
	return s / float(n) if n > 0 else 0.0


func all_slow(agents: Array, limit: float) -> bool:
	for a in own_list:
		if agents.has(a.get("node")) and float(a.get("speed", 0.0)) >= limit:
			return false
	return true


func any_drawn() -> bool:
	for a in own_list:
		if bool(a.get("drawn", false)):
			return true
	return false


func all_drawn() -> bool:
	for a in own_list:
		if not bool(a.get("drawn", false)):
			return false
	return not own_list.is_empty()


## Waffe des ersten Agenten der Liste (bzw. des Platzes)
func weapon_of(agents: Array) -> String:
	for a in own_list:
		if agents.is_empty() or agents.has(a.get("node")):
			return str(a.get("weapon", ""))
	return ""


## Gefahr an einer Lage (0..1) aus der EIGENEN Sicht: bekannte Feinde (foes_for), Gehörtes, eigener Beschuss; ein Gefahrenfeld der
## Rolle (danger je Knoten, falls der Kommandant es mitgibt) zählt dazu. Keine Abfrage über Teamgrenzen.
func danger_at(p: Vector3) -> float:
	if not p.is_finite():
		return 0.0
	var d := 0.0
	for f in foe_list:
		if bool(f.get("dead", false)):
			continue
		var fp: Vector3 = f.get("pos", Vector3.INF)
		if fp.is_finite() and _flat(fp, p) <= 30.0:
			d += 0.5 if bool(f.get("visible", false)) else 0.3
	for h in heard_list:
		var hp: Vector3 = h.get("pos", Vector3.INF)
		if hp.is_finite() and now - int(h.get("t_ms", 0)) <= 5000 and _flat(hp, p) <= 30.0:
			d += 0.3
			break
	var field = role.get("danger")
	if field is PackedFloat32Array and graph_ok:
		var n := place_of(p)
		if n >= 0 and n < (field as PackedFloat32Array).size():
			d += (field as PackedFloat32Array)[n]
	return minf(d, 1.0)


## Knoten an einer Lage (nearest_place, sonst place_at); −1 ohne Graph
func place_of(p: Vector3) -> int:
	if not graph_ok or not p.is_finite():
		return -1
	if graph.has_method("nearest_place"):
		return int(graph.nearest_place(p))
	return int(graph.place_at(p))


## Sieht Ort a Ort b (S7)? Ohne Sichttafel bzw. gleicher Ort: true
func sees_pos(a: Vector3, b: Vector3) -> bool:
	if not graph_ok or not graph.has_method("sees"):
		return true
	var na := place_of(a)
	var nb := place_of(b)
	if na < 0 or nb < 0 or na == nb:
		return true
	return bool(graph.sees(na, nb))


## Haus-Ebene über dem Erdgeschoss (UP/ROOF) oder Aufzugs-Etage? Dort keine Deckung und kein Ziel (Vertrag 0)
func upper_level(p: Vector3) -> bool:
	if not graph_ok:
		return false
	var n := place_of(p)
	if n < 0 or n >= _nkind.size() or int(_nkind[n]) != N_LEVEL:
		return false
	return _level_word(n) != "GF" and not _level_word(n).begins_with("B")


## Erwarteter Kontaktpunkt voraus nah (≤ Abstand)? Für Waffe ziehen und Stadtregeln
func contact_ahead(dist: float) -> bool:
	return _contact_pos.is_finite() and center.is_finite() and _flat(center, _contact_pos) <= dist


## Bedrohungsrichtung ohne sichtbaren Feind: Bahn-Feindbasis, Ziel der Rolle (target_pos), erwarteter Kontakt, sonst Mitte der Karte
func threat_guess() -> Vector3:
	if lane_on():
		return _lane_foe
	var tp = role.get("target_pos")
	if tp is Vector3 and (tp as Vector3).is_finite():
		return tp
	if _contact_pos.is_finite():
		return _contact_pos
	var g = role.get("goal", -1)
	if graph_ok and g is int and int(g) >= 0 and int(g) < _npos.size():
		return _npos[int(g)]
	if graph_ok and graph.get("center") is Vector3:
		return graph.get("center")
	return _mirror_start()


## Zeitwechsel zwischen Plätzen eines Teams beim Springen (A sichert, B springt): ungerade Plätze in geraden 3-s-Fenstern
func bound_turn() -> bool:
	return (int(float(now) / 3000.0) + player) % 2 == 0


## Ereignis für den BOT REPORT an die Tafel (REGROUPED, RETREATED, MISTAKE …; nur Ids, Lagen, Texte)
func note(key: String, data: Dictionary) -> void:
	if board != null and board.has_method("note_event"):
		# VS PC 1.0 (E3) (2026-11-23), Integration: Zeit = Bot-Uhr ab GO (wie der Kommandant), nicht ab dem ersten think
		board.note_event(float(maxi(0, now)) / 1000.0, player, key, data)


func retreating() -> bool:
	return _retreat_until > now


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: erzwungene Methode des Prüfstands (debug_force; "" = keine) – die Drills fragen sie
## statt des privaten Felds (Linie suchen ruht unter HOLD), der Treiber liest sie mit
func forced_method() -> String:
	return _forced


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: rückt der Platz gerade vor (Gefechtsvorhersage ≥ Mut)? Für log_rows („push“)
func pushing() -> bool:
	return _push


## E4a (2026-11-23), Vertrag E4 2 (1c): sieht das TEAM (foes_for dieses Platzes, nach seinem Verzug) einen Feind ≤ team_draw_m von einem
## eigenen Agenten, zieht der Platz die Waffe (1 Token, Vorrang 2) noch vor der eigenen Linie – nur, wenn danach ≥ 1 Token bleibt, und
## NICHT bei public ≥ public_hide: dort gilt die Stadtregel (5.5), gezogen wird erst ≤ draw_ahead_m.
func _team_draw() -> void:
	if all_drawn() or hand == null or own_list.is_empty():
		return
	if float(hand.tokens_left()) < 2.0 - 0.0001:
		return
	var lim := fx("team_draw_m")
	if public_now >= fx("public_hide"):
		lim = minf(lim, fx("draw_ahead_m"))
	for f in foe_list:
		if not bool(f.get("visible", false)) or bool(f.get("dead", false)):
			continue
		var fp: Vector3 = f.get("pos", Vector3.INF)
		for a in own_list:
			if _flat(a.get("pos", Vector3.INF), fp) <= lim:
				if req({"kind": "draw", "prio": 2, "why": "team draw"}):
					team_draws += 1
				return


## E4a (2026-11-23), Vertrag E4 3.5: Seiten, die meinen Trupp in den letzten window_ms trafen und dabei zu sehen waren (Notwehr –
## sense.under_fire.team; anonym/verborgen zählt nicht)
func selfdef_teams(now_ms: int, window_ms: int) -> Array:
	var out: Array = []
	for a in own_list:
		var uf: Dictionary = _dict(sense, "under_fire", [a.get("node")])
		var t := int(uf.get("team", 0))
		if t > 0 and now_ms - int(uf.get("t_ms", -100000)) <= window_ms and not out.has(t):
			out.append(t)
	return out


## E4a (2026-11-23), Vertrag E4 5.5: statische Öffentlichkeit am Ort p (Graph public_of × Stadtfaktor der Partie); 0 ohne Graph
func public_at(p: Vector3) -> float:
	if not graph_ok or not graph.has_method("public_of"):
		return 0.0
	var n := place_of(p)
	if n < 0:
		return 0.0
	if _cf < 0.0:
		_cf = float(sense.city_factor()) if sense != null and sense.has_method("city_factor") else 1.0
	return float(graph.public_of(n)) * _cf


## PINCER A (Rolle mit wait_ready): erst eröffnen, wenn der Partner „READY“ meldet (Teamtafel mit dem Leseverzug der Stufe), die
## gemeinsame Ankunft sync_ms + 6 s verstrichen ist, Beschuss kommt oder ein Feind ≤ 12 m steht
func hold_fire() -> bool:
	if _forced != "" or not bool(role.get("wait_ready", false)) or _ready_ms >= 0:
		return false
	var sync := int(role.get("sync_ms", 0)) if role.get("sync_ms", 0) is int else 0
	if sync > 0 and now > sync + 6000:
		return false
	for a in own_list:
		var uf: Dictionary = _dict(sense, "under_fire", [a.get("node")])
		if now - int(uf.get("t_ms", -100000)) < 3000:
			return false
	for f in foe_list:
		if bool(f.get("visible", false)) and _flat(f.get("pos", Vector3.INF), center) <= 12.0:
			return false
	if now - _ready_check_ms >= 500 and board != null and board.has_method("read"):
		_ready_check_ms = now
		var partner := int(role.get("partner", 0)) if role.get("partner", 0) is int else 0
		for e in board.read(player, now, float(row.get("board_delay_s", 2.0))):
			var ed: Dictionary = e
			var dd = ed.get("data", {})
			if str(ed.get("kind", "")) == "INTENT" and int(ed.get("from", 0)) == partner and dd is Dictionary \
					and str((dd as Dictionary).get("intent", "")) == "READY" and now - int(ed.get("t_ms", 0)) <= 30000:
				_ready_ms = now
				return false
	return true


## PINCER B (Rolle mit flank_of): in Stellung bzw. im Kontakt → INTENT „READY“ an die Tafel (einmal je Rolle)
func send_ready() -> void:
	if _ready_sent or not role.has("flank_of") or board == null or not board.has_method("post"):
		return
	_ready_sent = true
	board.post(player, "INTENT", {"intent": "READY", "seat": player, "at": center}, 10.0, now)


## Stadtregel GESUCHT (8.4): untertauchen am nächsten HIDE-Punkt (9.1; drinnen nur öffentliche Häuser), bis die Stufe fällt.
## PAKET BTS (2026-11-24), Vertrag 2.1 (a) (Befund B1: HARD/IMPOSSIBLE standen 191–226 s im Versteck – am belebten Ort sinkt die Stufe
## nie): Frist hide_max_s; Abbruch der Reihe nach TIME · PINGED (eigene Lage öffentlich: UPLINK PING oder Sweep) · HIT (Treffer, auch
## von Stadtfiguren) · SEEN (am Versteck Zeugen und nicht im Haus); SUDDEN DEATH bzw. LAST TWO beenden das Untertauchen für die Partie.
## Versteck nur im Haus oder dort, wo die Öffentlichkeit unter public_hide liegt. Nach einem Abbruch hide_again_s kein neues Versteck.
## Einziger Aufrufer: squad_drills.city (Name bleibt).
func set_hide(stage: int) -> void:
	if now < _hide_block_until:
		return
	var sc: Dictionary = _dict(sense, "score", [])
	if bool(sc.get("sd", false)) or bool(sc.get("last_two", false)):
		end_hide("SD" if bool(sc.get("sd", false)) else "LAST TWO", true)
		return
	if _hide_goal.is_finite():
		if stage < _hide_stage:
			clear_hide()
			return
		var why := _hide_abort()
		if why != "":
			end_hide(why, false)
		return
	var spot := _hide_spot()
	if not spot.is_finite():
		end_hide("NO SPOT", false)
		return
	_hide_goal = spot
	_hide_stage = stage
	_hide_since = now
	hides += 1


func clear_hide() -> void:
	_hide_goal = Vector3.INF
	_hide_stage = 99
	_hide_since = -1   # PAKET BTS (2026-11-24): Stufe gefallen bzw. Stadtregel ruht – keine Sperre


## PAKET BTS (2026-11-24), Vertrag 2.1 (a): Untertauchen beenden; forever = bis Partieende (SD, LAST TWO), sonst hide_again_s Sperre.
## Zurück zur Rolle: _route_sig leer → der nächste _poll_role übernimmt den Weg der Rolle neu (beim nächsten Wegpunkt, _skip_passed).
## Nur wenn wirklich ein Versteck lief – ohne Versteck (NO SPOT, SD vor dem ersten Versteck) läuft die Rolle ohnehin.
func end_hide(why: String, forever: bool) -> void:
	var was := _hide_goal.is_finite()
	_hide_goal = Vector3.INF
	_hide_stage = 99
	_hide_since = -1
	hide_why = why
	_hide_block_until = (1 << 30) if forever else now + int(fx("hide_again_s") * 1000.0)
	if was:
		_route_sig = ""


## PAKET BTS (2026-11-24): Alter des laufenden Verstecks in s (−1.0 ohne Versteck) – Protokoll und stats
func hide_age_s() -> float:
	if not _hide_goal.is_finite() or _hide_since < 0:
		return -1.0
	return float(now - _hide_since) / 1000.0


## PAKET BTS (2026-11-24), Vertrag 2.1 (a): Abbruchgrund des laufenden Verstecks ("" = bleiben), Reihenfolge TIME, PINGED, HIT, SEEN
func _hide_abort() -> String:
	if _hide_since >= 0 and float(now - _hide_since) >= fx("hide_max_s") * 1000.0:
		return "TIME"
	var own_p := -1
	var own_s := -1
	if sense != null:
		if sense.has_method("own_pinged_ms"):
			own_p = int(sense.call("own_pinged_ms"))
		if sense.has_method("own_swept_ms"):
			own_s = int(sense.call("own_swept_ms"))
	if own_p > _hide_since or own_s > _hide_since:
		return "PINGED"
	for a in own_list:
		var uf: Dictionary = _dict(sense, "under_fire", [a.get("node")])
		if int(uf.get("t_ms", -1)) > _hide_since:
			return "HIT"
	if _flat(center, _hide_goal) <= GOAL_REACH + 2.0 and public_now >= fx("public_hide") and not _indoor(center):
		return "SEEN"
	return ""


## PAKET BTS (2026-11-24), Vertrag 2.1 (a): nächster HIDE-Punkt wie bisher (öffentliche Häuser, Bahn) mit Zeugenfilter – im Haus oder
## public_at < public_hide; Rückfall die nächste Deckung nur mit demselben Filter, sonst INF
func _hide_spot() -> Vector3:
	var lim := fx("public_hide")
	var best := Vector3.INF
	var best_d := INF
	if graph_ok and graph.has_method("points") and graph.has_method("point_pos"):
		var pts = graph.points(TP_HIDE, -1)
		var pub_q: bool = graph.has_method("point_public")   # E4a (2026-11-23), Vertrag E4 5.5: nur öffentliche HIDE-Punkte
		var node_q: bool = graph.has_method("point_node")
		if pts is PackedInt32Array:
			for i in (pts as PackedInt32Array):
				if pub_q and not bool(graph.point_public(i)):
					continue
				var p: Vector3 = graph.point_pos(i)
				if not p.is_finite() or not in_lane(p):
					continue
				var d := _flat(p, center)
				if d >= best_d:
					continue
				var inside: bool = node_q and _indoor_node(int(graph.point_node(i)))
				if not inside and public_at(p) >= lim:
					continue
				best_d = d
				best = p
	if best.is_finite():
		return best
	var spot: Vector3 = drills.cover_spot(center, threat_guess(), "nearest", []) if drills != null else Vector3.INF
	if spot.is_finite() and (_indoor(spot) or public_at(spot) < lim):
		return spot
	return Vector3.INF


## PAKET BTS (2026-11-24): Graphknoten in einem Haus (Ebene mit Hausnummer)? _indoor(p) = Ort an der Lage p
func _indoor_node(n: int) -> bool:
	return n >= 0 and n < _nhouse.size() and int(_nhouse[n]) >= 0


func _indoor(p: Vector3) -> bool:
	return _indoor_node(place_of(p))


# ==============================================================================
#  THINK
# ==============================================================================

func _think() -> void:
	moved_now = false
	_read()
	if nodes_list.is_empty() or drills == null or hand == null:
		return
	if not _start_pos.is_finite():
		_start_pos = center
		_find_base()
	_unstuck_over()   # PAKET BTS (2026-11-24), 2.1 (b): Befreiungsziel erreicht/abgelaufen → Rollenweg im selben think neu
	_poll_role()
	_track_stuck()
	_track_agents()   # PAKET BTS (2026-11-24), 2.1 (b): Festhänger je Agent (Truppmitte oben nur noch als Gruppen-Umweg)
	drills.measure(now, dt_s)
	_apply_stance()
	# 1. Warnungen ausweichen (Vorrang 0)
	var dodged: bool = drills.dodge(now)
	drills.medikit(now)
	# E4a (2026-11-23), Vertrag E4 2 (1c): früh ziehen auf Teamsicht (vor der eigenen Linie)
	_team_draw()
	# 2. Kontakt neu (sichtbar UND reagiert) + Salven
	var fighting: bool = drills.contact(now, foe_list)
	if fighting:
		_idle_ms = now
		# 3. Gefechtsvorhersage alle 2 s
		_forecast_step()
		# 4. Werkzeug
		_tool()
		return
	if not drills.in_fight:
		fight_end_ms = maxi(fight_end_ms, drills.last_seen_ms)
	_md9_restore()
	drills.city(now)
	if dodged:
		return
	# Takt halten: Ort ohne sichtbares Ziel zählt ab Ankunft bzw. ab dem letzten Ortswechsel (> 10 m)
	if not _idle_ref.is_finite() or _flat(center, _idle_ref) > 10.0:
		_idle_ref = center
		_idle_ms = now
	# Übermut (Fehler): nach Abschuss allein nach
	if drills.chase_alone(now) and _forced != "HOLD":
		_hunt()
		return
	# Rückzug läuft
	if _retreat_until > now:
		_retreat_step()
		return
	# JAGD+LEBEN (2026-11-24), K3 (STAR PLAZA: 7 von 9 Agententoden durch Polizei/Stadt): Notwehr gegen Polizei/Stadt – Deckung zum
	# Schützen, die Haltung schießt zurück – und als GESUCHT Polizeisicht meiden; beides vor Auftrag und Suchen (Rückzug und
	# Prüfstand-Ziel bzw. erzwungene Methode gehen vor)
	if _goto < 0 and _forced == "" and (drills.defend_city(now) or drills.evade_police(now)):
		_idle_ms = now
		return
	# 5. Auftrag / 6. Suchen
	_order()


## Lage dieses think: eigene Agenten, Mitte, Feindsicht des Platzes, Gehörtes
func _read() -> void:
	own_list = []
	nodes_list = []
	var raw: Array = _arr(sense, "own", [player])
	var sum := Vector3.ZERO
	for a in raw:
		if not (a is Dictionary):
			continue
		var ad: Dictionary = a
		if not bool(ad.get("alive", true)):
			continue
		var nd = ad.get("node")
		if nd == null or not is_instance_valid(nd):
			continue
		own_list.append(ad)
		nodes_list.append(nd)
		sum += ad.get("pos", Vector3.ZERO)
	center = sum / float(own_list.size()) if not own_list.is_empty() else Vector3.INF
	foe_list = _arr(sense, "foes_for", [player, now])
	heard_list = _arr(sense, "heard", [player])


func _own_center_now() -> Vector3:
	var raw: Array = _arr(sense, "own", [player])
	var sum := Vector3.ZERO
	var n := 0
	for a in raw:
		if a is Dictionary and bool((a as Dictionary).get("alive", true)):
			sum += (a as Dictionary).get("pos", Vector3.ZERO)
			n += 1
	return sum / float(n) if n > 0 else Vector3.INF


## Rolle der Tafel mit dem Leseverzug der Stufe (EASY < 0 = nur die eigene, ohne Verzug)
func _poll_role() -> void:
	if board == null or not board.has_method("role_of"):
		return
	var r = board.role_of(player, now, float(row.get("board_delay_s", 2.0)))
	if not (r is Dictionary) or (r as Dictionary).is_empty():
		return
	var rd: Dictionary = r
	var sig := "%s|%s" % [str(rd.get("method", "")), str(rd.get("role", ""))]
	if sig != _role_sig:
		if _role_sig != "":
			plan_changes += 1
		_role_sig = sig
		_ready_ms = -1
		_ready_sent = false
	# Weg neu nur bei anderem Ziel oder anderem Weg (nicht bei jedem neuen Anschlag derselben Rolle)
	var rt = rd.get("route")
	var rsig := ""
	if rt is PackedInt32Array and not (rt as PackedInt32Array).is_empty():
		rsig = "%d>%d#%d" % [(rt as PackedInt32Array)[0], (rt as PackedInt32Array)[(rt as PackedInt32Array).size() - 1],
			(rt as PackedInt32Array).size()]
	var gsig := "%s|%s|%s|%s" % [sig, str(rd.get("goal", -1)), str(rd.get("rally", -1)), rsig]
	role = rd
	if gsig != _route_sig:
		var same_goal := _route_sig.get_slice("|", 2) == str(rd.get("goal", -1)) and _route_sig != ""
		_route_sig = gsig
		if _forced == "" and _goto < 0:
			_take_role_route(rd, same_goal)


## Weg der Rolle übernehmen (route der Tafel, sonst selbst rechnen). same_goal: nur der Weg ist neu – Fortschritt behalten.
func _take_role_route(rd: Dictionary, same_goal := false) -> void:
	if not same_goal:
		_rallied = false
		_gather_done = false
		_gather_from = -1
		_arrived_ms = -1
		_hold_spot = Vector3.INF
		_ready_sent = false
	var goal := int(rd.get("goal", -1)) if (rd.get("goal", -1) is int) else -1
	var r = rd.get("route")
	if same_goal and not _wps.is_empty() and goal == _route_goal and not (r is PackedInt32Array and (r as PackedInt32Array).size() >= 2):
		pass   # Auffrischung ohne Weg: den eigenen Weg behalten
	elif graph_ok and r is PackedInt32Array and (r as PackedInt32Array).size() >= 2 and _route_usable(r):
		_set_route(r)
		_skip_passed()
		_route_goal = goal
		_need_route = false
	elif graph_ok and goal >= 0 and goal < _npos.size():
		_clear_route()
		_route_goal = goal
		_need_route = true
	else:
		_clear_route()
		_route_goal = -1
	var gp = rd.get("pos", rd.get("at", Vector3.INF))
	_goal_pos = gp if gp is Vector3 else Vector3.INF


## Nach einem neuen Weg: beim Wegpunkt weitermachen, der uns am nächsten liegt (nie zurück zum Anfang laufen)
func _skip_passed() -> void:
	if not center.is_finite() or _wps.size() < 2:
		return
	var best := 0
	var best_d := INF
	for i in _wps.size():
		var d := _flat(center, (_wps[i] as Dictionary)["point"])
		if d < best_d:
			best_d = d
			best = i
	if best_d <= WP_REACH and best < _wps.size() - 1 and int((_wps[best] as Dictionary)["kind"]) == K_WALK:
		best += 1
	_wp_i = best


## Weg der Tafel brauchbar: beginnt nah bei uns und meidet, was die Stufe nicht nutzt (Aufzug, Untergrund)
func _route_usable(r: PackedInt32Array) -> bool:
	if not center.is_finite() or r[0] < 0 or r[0] >= _npos.size():
		return false
	if _flat(_npos[r[0]], center) > 40.0:
		return false
	for i in range(1, r.size()):
		var e := _edge_between(r[i - 1], r[i])
		if e >= 0 and _edge_mul(e) >= AVOID_MUL:
			return false
	return true


# ==============================================================================
#  3. GEFECHTSVORHERSAGE, RÜCKZUG
# ==============================================================================

func _forecast_step() -> void:
	if now - _fc_ms < FORECAST_MS:
		return
	_fc_ms = now
	if commander != null and commander.has_method("forecast"):
		forecast_v = float(commander.forecast(player))
	if _forced == "HOLD":
		return
	var courage := float(row.get("courage", 0.9))
	if _mode_pressure():
		courage = float(row.get("courage_mode", courage))
	if _should_retreat(courage):
		_fall_back()
		return
	if forecast_v >= courage:
		_push = true
		drills.advance(now)
	else:
		_push = false


## Modusdruck: Rolle jagt (HUNT) – dann gilt courage_mode (Z. 18)
func _mode_pressure() -> bool:
	return _forced == "HUNT" or str(role.get("method", "")) == "HUNT" or str(role.get("role", "")) == "HUNTER"


func _should_retreat(courage: float) -> bool:
	var mode := str(row.get("retreat", "hp"))
	if mode == "never":
		return false
	if forecast_v < 0.8 * courage:
		return true
	if mode == "hp":
		var lp := 0.0
		var lpm := 0.0
		for a in own_list:
			lp += float(a.get("lp", 0.0))
			lpm += float(a.get("lp_max", 100.0))
		return lpm > 0.0 and lp / lpm <= float(row.get("retreat_hp", 0.25))
	if mode == "forecast":
		return forecast_v < float(row.get("retreat_forecast", 0.8))
	# E4a (2026-11-23), Vertrag E4 2 (2b): "hp_losing" (HARD) – die LP-Regel nur, wenn die Vorhersage unter dem Mut liegt (nie bei Führung)
	if mode == "hp_losing" and forecast_v < courage:
		var lp2 := 0.0
		var lpm2 := 0.0
		for a in own_list:
			lp2 += float(a.get("lp", 0.0))
			lpm2 += float(a.get("lp_max", 100.0))
		return lpm2 > 0.0 and lp2 / lpm2 <= float(row.get("retreat_hp", 0.25))
	return false


## FALL BACK zum FALLBACK-Punkt der eigenen Basis (sonst Richtung Startplatz mit Deckung), die Letzten feuern
func _fall_back() -> void:
	if retreating():
		_retreat_step()
		return
	var threat: Vector3 = drills.focus_pos if drills.focus_pos.is_finite() else threat_guess()
	var goal := _fallback_point(threat)
	if not goal.is_finite():
		return
	_retreat_goal = goal
	_retreat_until = now + RETREAT_MS
	_push = false
	drills.rear_fire(now)
	req({"kind": "move", "point": goal, "run": true, "node": place_of(goal), "prio": 2, "why": "fall back"})
	note("RETREATED", {"at": goal})


func _retreat_step() -> void:
	if not center.is_finite():
		return
	var safe: bool = now - int(drills.last_seen_ms) >= SAFE_MS
	if _flat(center, _retreat_goal) <= GOAL_REACH + 1.0:
		if safe:
			_retreat_until = -1
		return
	if move_point.is_finite() and _flat(move_point, _retreat_goal) < 3.0:
		return
	if can_move():
		req({"kind": "move", "point": _retreat_goal, "run": true, "node": place_of(_retreat_goal), "prio": 2, "why": "fall back"})


func _fallback_point(threat: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_s := INF
	if graph_ok and graph.has_method("points") and graph.has_method("point_pos"):
		var pts = graph.points(TP_FALLBACK, _my_base)
		if pts is PackedInt32Array:
			for i in (pts as PackedInt32Array):
				var p: Vector3 = graph.point_pos(i)
				if not p.is_finite() or not in_lane(p):
					continue
				var d := _flat(p, center)
				# hinter uns: weiter vom Feind als wir
				if threat.is_finite() and _flat(p, threat) < _flat(center, threat):
					continue
				if d < best_s:
					best_s = d
					best = p
	if best.is_finite():
		return best
	# ohne Punkt: 20 m vom Feind weg (Richtung Startplatz), dort die nächste Deckung
	var away := Vector3.ZERO
	if threat.is_finite():
		away = Vector3(center.x - threat.x, 0.0, center.z - threat.z)
	if away.length() < 0.5 and _start_pos.is_finite():
		away = Vector3(_start_pos.x - center.x, 0.0, _start_pos.z - center.z)
	if away.length() < 0.5:
		return Vector3.INF
	var p0 := clamp_lane(center + away.normalized() * 20.0)
	var spot: Vector3 = drills.cover_spot(p0, threat, "nearest", [])
	return spot if spot.is_finite() else p0


# ==============================================================================
#  4. WERKZEUG: MD-9 von hinten (ab MEDIUM, devices „md9_back“)
# ==============================================================================

func _tool() -> void:
	if _md9_id != 0 or not (row.get("devices", []) as Array).has("md9_back"):
		return
	for f in foe_list:
		if not bool(f.get("visible", false)) or bool(f.get("dead", false)) or not bool(hand.reacted(f, now)):
			continue
		var fp: Vector3 = f.get("pos", Vector3.INF)
		var fv: Vector3 = f.get("vel", Vector3.ZERO)
		var flat_v := Vector3(fv.x, 0.0, fv.z)
		if not fp.is_finite() or flat_v.length() < 0.5:
			continue   # Blickrichtung unbekannt (steht) → kein Stich
		for a in own_list:
			var ap: Vector3 = a.get("pos", Vector3.INF)
			if _flat(ap, fp) > MD9_REACH:
				continue
			var to_me := Vector3(ap.x - fp.x, 0.0, ap.z - fp.z).normalized()
			if flat_v.normalized().dot(to_me) > -0.5:
				continue   # nicht hinter ihm (er hat den Agenten im Kegel)
			var slots = a.get("slots", [])
			var idx := (slots as Array).find(MD9) if slots is Array else -1
			if idx < 0:
				continue
			var nd = a.get("node")
			_md9_slot = (slots as Array).find(str(a.get("weapon", "")))
			if str(a.get("weapon", "")) != MD9:
				req({"kind": "weapon", "agents": [nd], "arg": idx, "prio": 1, "why": "md9"})
			req({"kind": "fire", "agents": [nd], "foe": int(f.get("id", 0)), "last_pos": fp, "head": 1.2, "prio": 1, "at": fp,
				"why": "md9"})
			_md9_id = int(a.get("id", 0))
			_md9_back_ms = now + 2500
			return


## Nach dem Stich die vorige Waffe zurück
func _md9_restore() -> void:
	if _md9_id == 0 or now < _md9_back_ms:
		return
	for a in own_list:
		if int(a.get("id", 0)) == _md9_id and _md9_slot >= 0 and str(a.get("weapon", "")) == MD9:
			req({"kind": "weapon", "agents": [a.get("node")], "arg": _md9_slot, "prio": 3, "why": "md9 back"})
	_md9_id = 0


# ==============================================================================
#  5. AUFTRAG, 6. SUCHEN
# ==============================================================================

func _order() -> void:
	# Stadtregel GESUCHT: untertauchen
	if _hide_goal.is_finite():
		_walk_to(_hide_goal, wanted, "hide")   # JAGD+LEBEN (2026-11-24), K3: GESUCHT schießt die Polizei auf Sicht – rennen
		return
	# Prüfstand-Ziel
	if _goto >= 0:
		if _follow_route():
			_goto = -1
		return
	if _forced == "HOLD":
		_hold_here()
		return
	if _forced == "HUNT":
		_hunt()
		return
	# Pingjäger (Fehler): direkt zur Pingmitte
	_ping_decision()
	if _ping_chase.is_finite() and now < _ping_chase_until:
		if _flat(center, _ping_chase) > GOAL_REACH:
			_walk_to(_ping_chase, true, "ping chase")
			return
		_ping_chase = Vector3.INF
	if role.is_empty():
		_hunt()
		return
	_follow_role()


func _follow_role() -> void:
	var rname := str(role.get("role", ""))
	var method := str(role.get("method", ""))
	# Sammelpunkt zuerst
	var rally = role.get("rally", -1)
	if not _rallied and graph_ok and rally is int and int(rally) >= 0 and int(rally) < _npos.size():
		var rp: Vector3 = _npos[int(rally)]
		if _flat(center, rp) > WP_REACH:
			_walk_to(rp, true, "rally", int(rally))
			return
		_rallied = true
	if _need_route:
		_plan_route()
	var arrived := false
	if not _wps.is_empty():
		if not _gather_ok():
			return
		arrived = _follow_route()
	elif _goal_pos.is_finite():
		arrived = _flat(center, _goal_pos) <= GOAL_REACH + 1.0
		if not arrived:
			_walk_to(_goal_pos, true, "role")
	else:
		arrived = true
	if not arrived:
		return
	if _arrived_ms < 0:
		_arrived_ms = now
		_idle_ref = center
		_idle_ms = now
	# am Ziel
	if role.has("flank_of"):
		send_ready()
		_hold_at(role.get("target_pos", threat_guess()) if role.get("target_pos") is Vector3 else threat_guess())
		return
	if method == "SCOUT" or rname == "SCOUT" or method == "HUNT" or rname == "HUNTER":
		_hunt()
		return
	if HOLD_ROLES.has(rname) or HOLD_ROLES.has(method) or method == "OPENING":
		# Takt halten (Z. 19): Lauern höchstens lurk_max_s, an einem Ort ohne Ziel höchstens idle_place_max_s (außer HOLD mit Vorsprung)
		var lurk_ms := int(float(row.get("lurk_max_s", 30.0)) * 1000.0)
		var idle_ms := int(float(row.get("idle_place_max_s", 60.0)) * 1000.0)
		var ahead := method == "HOLD" and bool(role.get("ahead", false))
		if (rname == "LURK" and now - _arrived_ms > lurk_ms) or (not ahead and now - _idle_ms > idle_ms):
			_hunt()
			return
		_hold_at(threat_guess())
		return
	_hunt()


## Weg zum Rollenziel selbst rechnen (nur nach claim_search; Kantenpreise der Stufe, ROLE.mul falls mitgegeben)
func _plan_route() -> void:
	if not graph_ok or _route_goal < 0 or not center.is_finite():
		_need_route = false
		return
	if director == null or not director.has_method("claim_search") or not bool(director.claim_search()):
		return   # nächstes think
	_need_route = false
	var src := place_of(center)
	if src < 0:
		return
	var mul := _route_mul(_goto >= 0)
	var r := PackedInt32Array()
	if graph.has_method("route"):
		r = graph.route(src, _route_goal, mul)
	else:
		var res: Array = graph.search(PackedInt32Array([src]), _route_goal, mul)
		r = graph.path_from(res[1], _route_goal)
	_set_route(r)
	_skip_passed()


## Kantenpreise: Aufzug/Untergrund nach Z. 13, gemiedene Kanten (Festhänger, gescheiterte Portale), ROLE.mul
func _route_mul(free: bool) -> PackedFloat32Array:
	var m := _ekind.size()
	var mul := PackedFloat32Array()
	var base = role.get("mul")
	if base is PackedFloat32Array and (base as PackedFloat32Array).size() == m:
		mul = (base as PackedFloat32Array).duplicate()
	else:
		mul.resize(m)
		mul.fill(1.0)
	for e in m:
		if not free:
			mul[e] *= _edge_mul(e)
		if _avoid.has(e):
			mul[e] *= float(_avoid[e])
	return mul


## Preis einer Kante nach der Stufe (EASY kein Aufzug/Untergrund, MEDIUM Untergrund nur wenn ≥ 20 % kürzer)
func _edge_mul(e: int) -> float:
	var k := int(_ekind[e]) if e >= 0 and e < _ekind.size() else K_WALK
	if k == K_LIFT and not bool(row.get("use_lift", true)):
		return AVOID_MUL
	if k == K_KIOSK or k == K_TUNNEL:
		var gain := float(row.get("under_gain", 0.2))
		if gain < 0.0:
			return AVOID_MUL
		return 1.0 / maxf(1.0 - gain, 0.05)
	return 1.0


func _clear_route() -> void:
	_route = PackedInt32Array()
	_wps = []
	_wp_i = 0
	_portal_ms = -1
	_contact_pos = Vector3.INF
	_bound_halt = 0


## Wegpunkte aus der Knotenfolge: Richtungswechsel > 30°, Portale (Einstieg und Ausstieg), Ziel; nur in der Bahn
func _set_route(r: PackedInt32Array) -> void:
	_clear_route()
	_route = r
	if r.size() < 2:
		return
	var n := r.size()
	for i in range(1, n):
		var u := r[i - 1]
		var v := r[i]
		var e_in := _edge_between(u, v)
		var e_out := _edge_between(v, r[i + 1]) if i + 1 < n else -1
		var k_in := int(_ekind[e_in]) if e_in >= 0 else K_WALK
		var k_out := int(_ekind[e_out]) if e_out >= 0 else K_WALK
		var keep := i == n - 1 or k_out != K_WALK or k_in != K_WALK
		if not keep and i + 1 < n:
			var d1 := _npos[v] - _npos[u]
			var d2 := _npos[r[i + 1]] - _npos[v]
			var a1 := Vector2(d1.x, d1.z)
			var a2 := Vector2(d2.x, d2.z)
			if a1.length() > 0.5 and a2.length() > 0.5 and rad_to_deg(absf(a1.angle_to(a2))) > TURN_DEG:
				keep = true
		if not keep:
			continue
		var pt: Vector3 = _npos[v]
		if k_out == K_LIFT or k_out == K_KIOSK or k_out == K_TUNNEL:
			var pp := _portal_pos(e_out)
			if pp.is_finite():
				pt = Vector3(pp.x, _npos[v].y, pp.z)
		if _goto < 0 and lane_on() and not in_lane(pt) and i < n - 1:
			continue
		_wps.append({"node": v, "point": pt, "edge": e_out, "kind": k_out})
	_find_contact()


## Erwarteter Kontakt = erster ENCOUNTER-Knoten der eigenen Basis auf dem Weg, sonst erster Front-Ort (Vertrag 8.2 Punkt 5)
func _find_contact() -> void:
	_contact_pos = Vector3.INF
	for v in _route:
		if _encounter.has(v):
			_contact_pos = _npos[v]
			return
	for v in _route:
		if _front.has(v):
			_contact_pos = _npos[v]
			return


## Dem Weg folgen; true = Ziel erreicht. Portale: Aufzug (Führer ≤ 2,5 m, Mitfahrer ≤ 6 m, nie unter Beschuss, ab HARD Gefahr am
## Ausstieg), Kiosk/Tunnel (entrance), Tür (move hinein); ≤ 1 neue Etage je 10 s.
func _follow_route() -> bool:
	if _need_route:
		_plan_route()
	if _wps.is_empty():
		return not _need_route
	if _wp_i >= _wps.size():
		return true
	var wp: Dictionary = _wps[_wp_i]
	var pt: Vector3 = wp["point"]
	var last := _wp_i == _wps.size() - 1
	var kind := int(wp["kind"])
	var portal := kind == K_LIFT or kind == K_KIOSK or kind == K_TUNNEL
	# Portal läuft: warten, bis die Agenten auf der Zielebene sind (Höhe gewechselt)
	if _portal_ms >= 0:
		_wait_until = now + 1000
		var nxt := _route_next(int(wp["node"]))
		var target_y: float = _npos[nxt].y if nxt >= 0 else _portal_y
		if absf(center.y - target_y) <= LEVEL_DY and absf(center.y - _portal_y) > 1.0:
			_portal_ms = -1
			_wp_i += 1
			return _wp_i >= _wps.size()
		var limit := LIFT_WAIT_MS if kind == K_LIFT else PORTAL_WAIT_MS
		if now - _portal_ms > limit:
			_avoid[int(wp["edge"])] = AVOID_MUL
			_portal_ms = -1
			_replan()
		return false
	# Abstand: am Portal der Führer (nächster Agent), sonst die Mitte
	var d := _flat(center, pt)
	if portal:
		for a in own_list:
			d = minf(d, _flat(a.get("pos", Vector3.INF), pt))
	var reach := GOAL_REACH if last else WP_REACH
	if portal:
		reach = LIFT_LEAD_M if kind == K_LIFT else GOAL_REACH
	if d <= reach and absf(center.y - pt.y) <= LEVEL_DY * 2.0:
		if portal:
			_wait_until = now + 1000
			_use_portal(wp)
			return false
		_wp_i += 1
		_hop_on = false
		if _wp_i >= _wps.size():
			return true
		wp = _wps[_wp_i]
		pt = wp["point"]
	# Etage oder Durchgang voraus: höchstens einer je 10 s
	var nd := int(wp["node"])
	if nd >= 0 and nd < _nkind.size() and int(_nkind[nd]) == N_LEVEL and _wp_i > 0:
		var prev := int((_wps[_wp_i - 1] as Dictionary)["node"])
		if prev >= 0 and _nhouse[prev] != _nhouse[nd] or (prev >= 0 and int(_nkind[prev]) != N_LEVEL):
			if now - _floor_ms < FLOOR_GAP_MS and not (move_point.is_finite() and _flat(move_point, pt) < 3.0):
				return false
	_route_move(pt, nd)
	return false


## Bewegung zum Wegpunkt: gerannt ohne Kontakt, gehend bei Gefahr ≥ 0,3 bzw. ≤ 60 m vor dem erwarteten Kontakt (dann Sprünge
## 12–25 m mit Halt); Waffe erst ≤ draw_ahead_m vor dem Kontaktpunkt oder bei Gefahr
func _route_move(pt: Vector3, nd: int) -> void:
	var near := contact_ahead(CONTACT_AHEAD_M)
	var danger := danger_at(pt) >= DANGER_WALK or danger_at(center) >= DANGER_WALK
	var careful := (near or danger) and _goto < 0
	# E4a (2026-11-23), Vertrag E4 5.5: in der Öffentlichkeit (≥ public_hide) nur ≤ draw_ahead_m vor dem Kontakt, nie auf bloße Gefahr
	if not any_drawn() and (contact_ahead(fx("draw_ahead_m")) or (danger and public_now < fx("public_hide"))):
		req({"kind": "draw", "prio": 3, "why": "contact ahead"})
	if careful:
		if _hop_on:
			if move_point.is_finite() and _flat(move_point, center) > GOAL_REACH:
				return   # Sprung läuft noch
			# angekommen: sichern (Halt 1,5–2,5 s), dann der nächste Sprung
			_hop_on = false
			_bound_halt = now + 1500 + int(1000.0 * roll())
		if now < _bound_halt:
			_wait_until = now + 600
			return
		var dist := _flat(center, pt)
		var bm: Array = fixed.get("bound_m", [12.0, 25.0])
		var hop := lerpf(float(bm[0]), float(bm[1]), roll())
		var tgt := pt
		if dist > hop + 4.0:
			var dir := Vector3(pt.x - center.x, 0.0, pt.z - center.z).normalized()
			tgt = center + dir * hop
			var spot: Vector3 = drills.cover_spot(tgt, threat_guess(), "nearest", [])
			if spot.is_finite() and _flat(spot, tgt) <= 6.0:
				tgt = spot
			nd = -1
		if can_move() and req({"kind": "move", "point": tgt, "run": true, "node": nd, "prio": 3, "why": "bound"}):
			_hop_on = true
		return
	_hop_on = false
	if move_point.is_finite() and _flat(move_point, pt) < fx("move_same_m"):
		return
	if can_move():
		if req({"kind": "move", "point": pt, "run": true, "node": nd, "prio": 3, "why": "route"}):
			if nd >= 0 and nd < _nkind.size() and int(_nkind[nd]) == N_LEVEL:
				_floor_ms = now


## Aufzug / Kiosk / Tunnel benutzen (Prüfungen 8.5)
func _use_portal(wp: Dictionary) -> void:
	var kind := int(wp["kind"])
	var e := int(wp["edge"])
	var nxt := _route_next(int(wp["node"]))
	if nxt < 0:
		_wp_i += 1
		return
	if now - _floor_ms < FLOOR_GAP_MS:
		return
	# nie unter Beschuss einsteigen
	for a in own_list:
		var uf: Dictionary = _dict(sense, "under_fire", [a.get("node")])
		if now - int(uf.get("t_ms", -100000)) < 2000:
			return
	var pt: Vector3 = wp["point"]
	if kind == K_LIFT:
		# Führer ≤ 2,5 m, Mitfahrer ≤ 6 m
		var lead_d := INF
		for a in own_list:
			lead_d = minf(lead_d, _flat(a.get("pos", Vector3.INF), pt))
		if lead_d > LIFT_LEAD_M:
			_walk_to(pt, false, "lift", int(wp["node"]))
			return
		for a in own_list:
			if _flat(a.get("pos", Vector3.INF), pt) > LIFT_RIDE_M:
				return   # Mitfahrer schließen auf (sie folgen der Kolonne)
		# ab HARD: Gefahr am Ausstiegsknoten → anderer Weg
		if is_level("hard") and _goto < 0 and danger_at(_npos[nxt]) >= DANGER_WALK:
			_avoid[e] = AVOID_MUL
			_replan()
			return
	var house := int(_nhouse[nxt]) if nxt < _nhouse.size() else -1
	var action := "lift" if kind == K_LIFT else "entrance"
	var ok := req({"kind": action, "point": pt, "node": nxt, "arg": house, "item": _level_word(nxt), "prio": 3, "at": pt,
		"why": "portal"})
	if ok:
		_portal_ms = now
		_portal_y = center.y
		_floor_ms = now


func _replan() -> void:
	var goal := _route_goal
	_clear_route()
	_route_goal = goal
	_need_route = goal >= 0


## Knoten nach node auf dem aktuellen Weg (−1 = keiner)
func _route_next(node: int) -> int:
	for i in _route.size() - 1:
		if _route[i] == node:
			return _route[i + 1]
	return -1


## Ziel ohne Weg (Rückfall 0, Sammelpunkt, Suchziel): move, wenn es neu ist
func _walk_to(p: Vector3, run: bool, why: String, nd := -1) -> void:
	if not p.is_finite() or not center.is_finite():
		return
	p = clamp_lane(p)
	if _flat(center, p) <= GOAL_REACH:
		return
	if move_point.is_finite() and _flat(move_point, p) < fx("move_same_m"):
		return
	if can_move():
		req({"kind": "move", "point": p, "run": run, "node": nd if nd >= 0 else place_of(p) if graph_ok else -1, "prio": 3,
			"why": why})


## Halten: Deckung mit Schutz zur Bedrohung nahe dem Ort suchen, dort stehen (Haltung stance_hold)
func _hold_at(threat: Vector3) -> void:
	if not _hold_spot.is_finite():
		if drills.in_cover(center):
			_hold_spot = center
		else:
			var spot: Vector3 = drills.cover_spot(center, threat, str(row.get("cover_pick", "sector")), [])
			_hold_spot = spot if spot.is_finite() and _flat(spot, center) <= 15.0 else center
	if _flat(center, _hold_spot) > GOAL_REACH + 1.0:
		_walk_to(_hold_spot, false, "hold")
	else:
		_wait_until = now + 600


## Prüfstand HOLD: an einer Deckung der Bahn halten (nach Ausweichen zurück)
func _hold_here() -> void:
	_hold_at(threat_guess())


## Jagen/Suchen (HUNT, SCOUT am Ziel, Rückfall 0): Erinnerung → Möglichkeitsmenge → Gehörtes (fooled_p) → Pings → Bahn/Feindbasis
func _hunt() -> void:
	var chase := float(row.get("chase_m", 25.0))
	# zuletzt gesehener Feind (Erinnerung des Platzes)
	var best := Vector3.INF
	var best_d := INF
	for f in foe_list:
		if bool(f.get("dead", false)) or bool(f.get("visible", false)):
			continue
		var fp: Vector3 = f.get("pos", Vector3.INF)
		if not fp.is_finite() or not in_lane(fp):
			continue
		var d := _flat(center, fp)
		if chase >= 0.0 and d > chase + 10.0 and not drills.chase_alone(now):
			continue
		if chase <= -2.0:
			continue   # IMPOSSIBLE: nur über die Möglichkeitsmenge
		if d < best_d:
			best_d = d
			best = fp
	if best.is_finite():
		_go_search(best, "chase")
		return
	var pos := _possible_target()
	if pos.is_finite():
		_go_search(pos, "possible")
		return
	var hp := _heard_target()
	if hp.is_finite():
		_investigate = hp
		_investigate_until = now + 15000
	if _investigate.is_finite() and now < _investigate_until:
		if _flat(center, _investigate) > GOAL_REACH + 2.0:
			_go_search(_investigate, "heard")
			return
		_investigate = Vector3.INF
	var pg := _ping_target()
	if pg.is_finite():
		_go_search(pg, "ping")
		return
	# nichts bekannt (pirschen): Rollenziel, erwarteter Kontakt, Ziel der Rolle, Kartenmitte, gespiegelter Startplatz – das erste,
	# das weiter als 15 m weg ist; mit Bahn die Bahn-Feindbasis bzw. die Bahnmitte
	var tgt := Vector3.INF
	if lane_on():
		tgt = _lane_foe if _flat(center, _lane_foe) > 15.0 else _lane_c
	else:
		var mid = graph.get("center") if graph_ok else null
		var cands: Array = [_goal_pos, _contact_pos, role.get("target_pos", Vector3.INF), mid if mid is Vector3 else Vector3.INF,
			_mirror_start()]
		for cand in cands:
			if cand is Vector3 and (cand as Vector3).is_finite() and _flat(center, cand) > 15.0:
				tgt = cand
				break
	if not tgt.is_finite():
		_hold_at(threat_guess())
		return
	_go_search(tgt, "search")


func _go_search(p: Vector3, why: String) -> void:
	if not p.is_finite():
		return
	if _flat(center, p) <= GOAL_REACH + 2.0:
		_hold_at(threat_guess())
		return
	_hold_spot = Vector3.INF
	var careful := danger_at(p) >= DANGER_WALK or _flat(center, p) <= fx("draw_ahead_m")
	if careful and not any_drawn() and (public_now < fx("public_hide") or _flat(center, p) <= fx("draw_ahead_m")):
		req({"kind": "draw", "prio": 3, "why": why})   # E4a (2026-11-23), 5.5: Stadtregel wie unterwegs
	if graph_ok and _goto < 0 and _flat(center, p) > 30.0:
		var g := place_of(p)
		if g >= 0 and g != _route_goal:
			_clear_route()
			_route_goal = g
			_need_route = true
		if _route_goal >= 0:
			_follow_route()
			return
	_walk_to(p, not careful, why)


## Bester Ort der Möglichkeitsmenge (nur mit Graph und memory_kind ≥ possible); Häuser nur ab 60 %
func _possible_target() -> Vector3:
	if not graph_ok or not sense.has_method("possible_best"):
		return Vector3.INF
	for t in _foe_teams():
		var arr: Array = _arr(sense, "possible_best", [player, t, 3])
		var probs = sense.possible(player, t) if sense.has_method("possible") else PackedFloat32Array()
		for e in arr:
			var nd := int(e.get("node", -1)) if e is Dictionary else int(e)
			if nd < 0 or nd >= _npos.size():
				continue
			var p := 1.0
			if e is Dictionary:
				p = float(e.get("p", 1.0))
			elif probs is PackedFloat32Array and nd < (probs as PackedFloat32Array).size():
				p = (probs as PackedFloat32Array)[nd]
			if int(_nkind[nd]) == N_LEVEL and p < HOUSE_P:
				continue
			if upper_level(_npos[nd]) or not in_lane(_npos[nd]):
				continue
			return _npos[nd]
	return Vector3.INF


## Gehörtes: folgt Lärm mit fooled_p, sonst nur mit Bestätigung (Erinnerung bzw. Ping in der Nähe) – Z. 9
func _heard_target() -> Vector3:
	for h in heard_list:
		var hp: Vector3 = h.get("pos", Vector3.INF)
		if not hp.is_finite() or not in_lane(hp):
			continue
		var key := "%d:%d:%d" % [int(h.get("t_ms", 0)), int(hp.x), int(hp.z)]
		if _heard_seen.has(key):
			continue
		_heard_seen[key] = now
		var sure := false
		for f in foe_list:
			var fp: Vector3 = f.get("pos", Vector3.INF)
			if fp.is_finite() and _flat(fp, hp) <= 15.0:
				sure = true
				break
		if sure or roll() < float(row.get("fooled_p", 0.7)):
			return hp
	if _heard_seen.size() > 64:
		for k in _heard_seen.keys():
			if now - int(_heard_seen[k]) > 20000:
				_heard_seen.erase(k)
	return Vector3.INF


## Jüngster öffentlicher Ping eines fremden Teams (≤ 10 s; EASY nutzt ihn mit public_use)
func _ping_target() -> Vector3:
	var best := Vector3.INF
	var best_t := -1
	for pg in _arr(sense, "pings", [player]):
		if not (pg is Dictionary):
			continue
		var pp: Vector3 = (pg as Dictionary).get("pos", Vector3.INF)
		var pt := int((pg as Dictionary).get("t_ms", -1))
		var who := int((pg as Dictionary).get("player", 0))
		if not pp.is_finite() or now - pt > 10000 or who == player or Squads.team_of_player(who) == team:
			continue
		if pt > best_t and in_lane(pp):
			best_t = pt
			best = pp
	return best


## Pingjäger (Fehlerkatalog, Entscheidungspunkt „Ping“): neuer fremder Ping mit err_pingchase → HUNT direkt zur Mitte
func _ping_decision() -> void:
	for pg in _arr(sense, "pings", [player]):
		if not (pg is Dictionary):
			continue
		var pt := int((pg as Dictionary).get("t_ms", -1))
		var who := int((pg as Dictionary).get("player", 0))
		if pt <= _ping_t or who == player or Squads.team_of_player(who) == team:
			continue
		_ping_t = pt
		if roll() >= float(row.get("public_use", 1.0)):
			continue
		if drills.try_error("pingchase", now):
			_ping_chase = (pg as Dictionary).get("pos", Vector3.INF)
			_ping_chase_until = now + 15000


## Sammeln (E3, Z. 17): Angriff erst, wenn die Ankunftsstreuung ≤ arrive_spread_s; zu frühe warten in Deckung (Ungeduld = Fehler)
func _gather_ok() -> bool:
	if _gather_done or not contact_ahead(CONTACT_AHEAD_M):
		return true
	if _gather_from < 0:
		_gather_from = now
		if drills.try_error("impatience", now):
			_gather_done = true
			return true
	var spread := float(row.get("arrive_spread_s", 2.5))
	var far := 0.0
	for a in own_list:
		far = maxf(far, _flat(a.get("pos", Vector3.INF), center))
	var sync := int(role.get("sync_ms", 0)) if role.get("sync_ms", 0) is int else 0
	var early := sync > 0 and now < sync - int(spread * 1000.0)
	var ok := maxf(far - 6.0, 0.0) / 6.0 <= spread and not early
	if ok or now - _gather_from > GATHER_MAX_MS:
		_gather_done = true
		if ok and now - _gather_from >= 1000:
			note("REGROUPED", {"at": center})
		return true
	_hold_at(threat_guess())
	return false


# ==============================================================================
#  HALTUNG, FESTHÄNGER
# ==============================================================================

## Haltung (Z. 25): stance_hold beim Halten/Marsch, stance_push bei ADVANCE/HUNT, je Rolle (IMPOSSIBLE); nie ≥ 0,6 (die Hand klemmt 0,5)
func _apply_stance() -> void:
	var want := float(row.get("stance_hold", -0.7))
	var push := _push or _forced == "HUNT"
	if bool(row.get("stance_by_role", false)):
		push = push or PUSH_ROLES.has(str(role.get("role", "")))
	elif str(role.get("method", "")) == "HUNT":
		push = true
	if push and not _forced == "HOLD":
		want = float(row.get("stance_push", 0.3))
	want = minf(want, 0.5)
	if absf(want - _stance_now) < 0.05:
		return
	if req({"kind": "stance", "value": want, "arg": want, "prio": 3, "why": "stance"}):
		_stance_now = want


## Festhänger (M24): stuck_s < 0,5 m bei laufendem Befehl → Zwischenziel auf dem erreichbaren Weg (jam_path, eine Abfrage je
## Physikbild für alle über claim_nav_query, Ziel nur in der bekannten Komponente); nach detour_s Umweg über ein anderes
## Portal bzw. eine Flanke. Nie Versetzen.
func _track_stuck() -> void:
	if not _stuck_target.is_finite() or not center.is_finite():
		_stuck_s = 0.0
		_stuck_phase = 0
		return
	# PAKET BTS (2026-11-24), 2.1 (b): auch während eines Befreiungsziels für alle Lebenden steht die Uhr (wie beim gewollten Warten)
	if now < _wait_until or now < _unstuck_until or _portal_ms >= 0:
		_stuck_s = 0.0
		_stuck_ref = center
		return
	if _flat(center, _stuck_target) <= GOAL_REACH:
		move_point = Vector3.INF
		_stuck_target = Vector3.INF
		_stuck_s = 0.0
		_stuck_phase = 0
		return
	if not _stuck_ref.is_finite() or _flat(center, _stuck_ref) >= STUCK_MOVE_M:
		_stuck_ref = center
		_stuck_s = 0.0
		if _stuck_phase > 0 and now >= _detour_at:
			_stuck_phase = 0
		return
	# halbe Frist ohne Fortschritt: den move einmal neu schicken (die Hand verwirft wartende Aktionen ohne Token nach ≤ 0,8 s)
	if not _reissued and _stuck_s >= fx("stuck_s") * 0.5:
		_reissued = true
		_reissue_pending = true
		move_point = Vector3.INF
		return
	if _stuck_s < fx("stuck_s"):
		return
	if _stuck_phase == 0:
		if _detour():
			stuck += 1
			_stuck_phase = 1
			_detour_at = now + int(fx("detour_s") * 1000.0)
	elif now >= _detour_at:
		# Umweg: die nächste Kante des Wegs teuer machen und neu planen
		if _wp_i < _wps.size():
			var e := int((_wps[_wp_i] as Dictionary)["edge"])
			var nd := int((_wps[_wp_i] as Dictionary)["node"])
			if e < 0 and _route.size() > 1:
				for i in _route.size() - 1:
					if _route[i + 1] == nd:
						e = _edge_between(_route[i], nd)
			if e >= 0:
				_avoid[e] = 10.0
		_replan()
		move_point = Vector3.INF
		_stuck_target = Vector3.INF
		_stuck_phase = 0
		_stuck_s = 0.0
		stuck += 1


func _detour() -> bool:
	var agent = null
	var apos := Vector3.INF
	var best := INF
	for a in own_list:
		var p: Vector3 = a.get("pos", Vector3.INF)
		var d := _flat(p, move_point)
		if d < best:
			best = d
			agent = a.get("node")
			apos = p
	if agent == null or not is_instance_valid(agent):
		return false
	var na = agent.get("nav_agent")
	if na == null:
		return false
	var to := move_point
	if graph_ok and _comp_at(to) != _comp_at(apos):
		to = _same_comp_point(apos)
		if not to.is_finite():
			return false
	if not Walker.claim_nav_query():
		return false   # dieses Physikbild ist vergeben – nächstes think
	var path: PackedVector3Array = Walker.jam_path(na.get_navigation_map(), apos, to, int(na.navigation_layers))
	if path.size() < 2:
		return false
	var hop := path[path.size() - 1]
	var run := 0.0
	for i in range(1, path.size()):
		run += path[i - 1].distance_to(path[i])
		if run >= DETOUR_HOP_M:
			hop = path[i]
			break
	if _flat(hop, apos) < 2.0:
		return false
	# Zwischenziel: erreicht (bzw. detour_s um) → _unstuck_over gibt den Weg frei, der den nächsten move zum Wegpunkt schickt.
	# PAKET BTS (2026-11-24), Prüfbefund 3: als Befreiungsbefehl markiert – nie Gruppenziel (req)
	return req({"kind": "move", "point": hop, "run": false, "node": -1, "prio": 2, "why": "unstuck", "unstuck": true})


## PAKET BTS (2026-11-24), Vertrag 2.1 (b): Befreiungsziel für alle Lebenden vorbei? Agent (_unstuck_id) ≤ GOAL_REACH bzw. Truppmitte
## ≤ GOAL_REACH + AG_SLOT_M am Zwischenziel, Zeit um oder der Agent tot → Felder leeren, move_point frei (Rollenweg im selben think neu)
func _unstuck_over() -> void:
	if _unstuck_until <= 0:
		return
	var over := now >= _unstuck_until
	if not over and _unstuck_id > 0:
		over = true   # tot, bis er gefunden ist
		for a in own_list:
			if int(a.get("id", 0)) == _unstuck_id:
				over = _flat(a.get("pos", Vector3.INF), _unstuck_pt) <= GOAL_REACH
				break
	elif not over:
		over = _flat(center, _unstuck_pt) <= GOAL_REACH + AG_SLOT_M
	if over:
		_unstuck_until = 0
		_unstuck_pt = Vector3.INF
		_unstuck_id = -1
		move_point = Vector3.INF


## PAKET BTS (2026-11-24), Vertrag 2.1 (b) (Befund B2: ein Agent 121 s am Tank – die Truppmitte allein sah ihn nicht): Festhänger JE
## AGENT. Im Gefecht oder am Portal läuft keine Uhr. Ein Agent hängt, wenn er < STUCK_MOVE_M bewegt hat und entweder ein offenes
## Gruppenziel (_stuck_target, > GOAL_REACH + AG_SLOT_M entfernt, kein gewolltes Warten) oder als Nachzügler > regroup_m von den übrigen
## steht; nach stuck_s bekommt er ein neues Zwischenziel (Leiter _unstuck_target, höchstens ein Befreiungsbefehl je think, dann detour_s
## Pause je Agent). Je idle_log_s Stillstand eine Zeile bot_idle. Nie Versetzen.
func _track_agents() -> void:
	var alive := {}
	var sum := Vector3.ZERO
	var n := 0
	for a in own_list:
		alive[int(a.get("id", 0))] = true
		var p: Vector3 = a.get("pos", Vector3.INF)
		if p.is_finite():
			sum += p
			n += 1
	for k in _ag.keys():
		if not alive.has(int(k)):
			_ag.erase(k)
	var pause: bool = drills.in_fight or _portal_ms >= 0
	var goal := _stuck_target
	var idle_ms := int(fx("idle_log_s") * 1000.0)
	var stuck_ms := int(fx("stuck_s") * 1000.0)
	var sent := false
	for a in own_list:
		var id := int(a.get("id", 0))
		var pos: Vector3 = a.get("pos", Vector3.INF)
		if not pos.is_finite():
			continue
		if not _ag.has(id):
			_ag[id] = {"ref": pos, "ms": now, "tries": 0, "next": 0, "idle": 0, "last": Vector3.INF, "hang": -1}
		var st: Dictionary = _ag[id]
		if pause:
			st["ref"] = pos
			st["ms"] = now
			st["idle"] = 0
			st["hang"] = -1
			continue
		if _flat(pos, st["ref"]) >= STUCK_MOVE_M:
			st["ref"] = pos
			st["ms"] = now
			st["tries"] = 0
			st["idle"] = 0
			st["hang"] = -1
			continue
		var still := now - int(st["ms"])
		var others := (sum - pos) / float(n - 1) if n >= 2 else Vector3.INF
		var open := goal.is_finite() and _flat(pos, goal) > GOAL_REACH + AG_SLOT_M and now >= _wait_until
		var lag := others.is_finite() and _flat(pos, others) > fx("regroup_m")
		# „hängt“ muss stuck_s AM STÜCK gelten (hang): sonst träfe ein Befreiungsbefehl schon 0,5 s nach einem neuen Rollenbefehl jeden
		# Agenten, der vorher stand (Halten), und die Hand ersetzte den noch wartenden Gruppenbefehl; ein einzelnes verspätetes think
		# (_wait_until abgelaufen) zählt so auch nicht
		var hanging := open or lag
		if not hanging:
			st["hang"] = -1
		elif int(st["hang"]) < 0:
			st["hang"] = now
		if idle_ms > 0 and still >= idle_ms and still - int(st["idle"]) >= idle_ms:
			_log_idle(a, still, _idle_why(hanging))
			st["idle"] = still
		if sent or not hanging or still < stuck_ms or now - int(st["hang"]) < stuck_ms or now < int(st["next"]) \
				or now < _unstuck_until or not can_move():
			continue
		var tries := int(st["tries"])
		var tgt := _unstuck_target(a, goal if open else others, tries)
		if _nav_busy:
			continue   # Physikbild vergeben – nichts zählen, nächstes think
		if not tgt.is_finite():
			st["tries"] = tries + 1
			st["next"] = now + 1000
			continue
		sent = true
		if req({"kind": "move", "agents": [a.get("node")], "point": tgt, "run": false, "node": -1, "prio": 2,
				"why": "unstuck%d" % _unstuck_stage, "unstuck": true}):
			stuck += 1
			st["tries"] = tries + 1
			st["next"] = now + int(fx("detour_s") * 1000.0)
			st["last"] = tgt
		else:
			st["tries"] = tries + 1   # abgelehnt (Hand, Bahn): nächste Stufe, nicht in jedem think neu
			st["next"] = now + 1000


## PAKET BTS (2026-11-24), Vertrag 2.1 (b): neues Zwischenziel für einen festhängenden Agenten, Stufe tries % 3 (jedes Ziel ≥ move_same_m
## vom letzten, sonst die nächste Stufe): 0 = Walker.jam_path ab SEINER Lage Richtung toward (Komponente wie _detour) nach DETOUR_HOP_M ·
## 1 = Nachbarort in seiner Komponente · 2 = eigener Ortsknoten (≥ 2 m entfernt), sonst 6 m Richtung toward. Jedes NEUE Ziel gibt der
## Walker-Befreiung (gibt je Ziel auf, _jam_given_up) eine neue Chance. INF = keins; _nav_busy = Physikbild vergeben. _unstuck_stage =
## die benutzte Stufe (Protokoll „unstuck<n>“).
func _unstuck_target(a: Dictionary, toward: Vector3, tries: int) -> Vector3:
	_nav_busy = false
	var apos: Vector3 = a.get("pos", Vector3.INF)
	if not apos.is_finite():
		return Vector3.INF
	var st: Dictionary = _ag.get(int(a.get("id", 0)), {})
	var last: Vector3 = st.get("last", Vector3.INF)
	var same := fx("move_same_m")
	for k in 3:
		var stage := (tries + k) % 3
		var p := Vector3.INF
		if stage == 0:
			p = _jam_hop(a.get("node"), apos, toward)
			if _nav_busy:
				return Vector3.INF
		elif stage == 1:
			p = _same_comp_point(apos)
		else:
			var nd := place_of(apos)
			if nd >= 0 and nd < _npos.size() and _flat(_npos[nd], apos) >= 2.0:
				p = _npos[nd]
			elif toward.is_finite():
				var dir := Vector3(toward.x - apos.x, 0.0, toward.z - apos.z)
				if dir.length() > 0.5:
					p = apos + dir.normalized() * 6.0
		if p.is_finite():
			p = clamp_lane(p)
			if not last.is_finite() or _flat(p, last) >= same:
				_unstuck_stage = stage
				return p
	return Vector3.INF


## PAKET BTS (2026-11-24): Punkt nach DETOUR_HOP_M auf dem erreichbaren Weg (Walker.jam_path) ab apos Richtung toward – eine Abfrage je
## Physikbild für alle (claim_nav_query; vergeben → _nav_busy), Ziel in fremder Komponente → Nachbarort der eigenen (wie _detour)
func _jam_hop(node, apos: Vector3, toward: Vector3) -> Vector3:
	if node == null or not is_instance_valid(node) or not toward.is_finite():
		return Vector3.INF
	var na = node.get("nav_agent")
	if na == null:
		return Vector3.INF
	var to := toward
	if graph_ok and _comp_at(to) != _comp_at(apos):
		to = _same_comp_point(apos)
		if not to.is_finite():
			return Vector3.INF
	if not Walker.claim_nav_query():
		_nav_busy = true
		return Vector3.INF
	var path: PackedVector3Array = Walker.jam_path(na.get_navigation_map(), apos, to, int(na.navigation_layers))
	if path.size() < 2:
		return Vector3.INF
	var hop := path[path.size() - 1]
	var run := 0.0
	for i in range(1, path.size()):
		run += path[i - 1].distance_to(path[i])
		if run >= DETOUR_HOP_M:
			hop = path[i]
			break
	if _flat(hop, apos) < 2.0:
		return Vector3.INF
	return hop


## PAKET BTS (2026-11-24), Vertrag 2.1 (c): Grund eines Stillstands (Vorrang fight · hide · stuck · wait · hold · none)
func _idle_why(hanging: bool) -> String:
	if drills.in_fight or now - int(drills.last_seen_ms) < 3000:
		return "fight"
	if _hide_goal.is_finite():
		return "hide"
	if drills.city_busy(now):
		return "city"   # JAGD+LEBEN (2026-11-24), K3: Notwehr gegen Polizei/Stadt bzw. Polizeisicht meiden
	if hanging:
		return "stuck"
	if now < _wait_until or _portal_ms >= 0 or (_gather_from >= 0 and not _gather_done):
		return "wait"
	if HOLD_ROLES.has(str(role.get("role", ""))) or HOLD_ROLES.has(str(role.get("method", ""))) or _forced == "HOLD":
		return "hold"
	return "none"


## PAKET BTS (2026-11-24), Vertrag 2.1 (c): Zeile bot_cmd nach einem angenommenen move/stop (Uhr = Bot-Uhr in s)
func _log_cmd(a: Dictionary, kind: String, ags: Array) -> void:
	var pt: Vector3 = a.get("point", Vector3.INF) if kind == "move" else center
	if not pt.is_finite():
		pt = Vector3.ZERO
	var id := _id_of_node(ags[0]) if ags.size() == 1 else 0
	_push_log({"e": "bot_cmd", "t": snappedf(float(now) / 1000.0, 0.01), "p": player, "k": kind, "x": snappedf(pt.x, 0.1),
		"z": snappedf(pt.z, 0.1), "n": ags.size(), "id": id, "why": str(a.get("why", "")), "prio": int(a.get("prio", 3)),
		"run": bool(a.get("run", false)), "m": str(role.get("method", "")), "role": str(role.get("role", ""))})


## PAKET BTS (2026-11-24), Vertrag 2.1 (c): Zeile bot_idle (je idle_log_s Stillstand eines Agenten eine)
func _log_idle(a: Dictionary, still_ms: int, why: String) -> void:
	var pos: Vector3 = a.get("pos", Vector3.ZERO)
	_push_log({"e": "bot_idle", "t": snappedf(float(now) / 1000.0, 0.01), "p": player, "id": int(a.get("id", 0)),
		"x": snappedf(pos.x, 0.1), "z": snappedf(pos.z, 0.1), "s": snappedf(float(still_ms) / 1000.0, 0.1), "why": why,
		"m": str(role.get("method", "")), "role": str(role.get("role", ""))})


func _push_log(row: Dictionary) -> void:
	_log.append(row)
	while _log.size() > LOG_MAX:
		_log.pop_front()
		log_dropped += 1


## Agenten-Id eines eigenen Knotens (aus own_list; 0 = unbekannt)
func _id_of_node(nd) -> int:
	for a in own_list:
		if a.get("node") == nd:
			return int(a.get("id", 0))
	return 0


## Komponente des Laufrasters an einer Lage (Schicht mit der nächsten Höhe ≤ PICK_DY); −1 = unbekannt
func _comp_at(p: Vector3) -> int:
	if not graph_ok or not p.is_finite():
		return -1
	var cell := float(graph.get("cell"))
	var org: Vector2 = graph.get("origin")
	var gw := int(graph.get("gw"))
	var gh := int(graph.get("gh"))
	var ci := int(floorf((p.x - org.x) / cell))
	var cj := int(floorf((p.z - org.y) / cell))
	if ci < 0 or cj < 0 or ci >= gw or cj >= gh:
		return -1
	var first: PackedInt32Array = graph.get("cell_first")
	var ly: PackedFloat32Array = graph.get("lay_y")
	var nxt: PackedInt32Array = graph.get("lay_next")
	var comp: PackedInt32Array = graph.get("lay_comp")
	var l := first[cj * gw + ci]
	var best := -1
	var best_d := PICK_DY
	while l >= 0:
		var d := absf(ly[l] - p.y)
		if d < best_d:
			best_d = d
			best = comp[l]
		l = nxt[l]
	return best


## Nachbarknoten des eigenen Orts in derselben Komponente (Ersatzziel für die Wegprobe)
func _same_comp_point(apos: Vector3) -> Vector3:
	var here := place_of(apos)
	if here < 0:
		return Vector3.INF
	var c0 := _comp_at(apos)
	var cand := PackedInt32Array()
	if graph.has_method("neighbors"):
		cand = graph.neighbors(here)
	for v in cand:
		if v >= 0 and v < _npos.size() and _comp_at(_npos[v]) == c0 and _flat(_npos[v], apos) > 4.0:
			return _npos[v]
	return Vector3.INF


# ==============================================================================
#  GRAPH-DATEN, BASIS
# ==============================================================================

func _read_graph() -> void:
	graph_ok = false
	if graph == null or not graph.has_method("place_at"):
		return
	var np = graph.get("node_pos")
	if not (np is PackedVector3Array) or (np as PackedVector3Array).is_empty():
		return
	_npos = np
	_nkind = graph.get("node_kind")
	_nhouse = graph.get("node_house")
	_ekind = graph.get("edge_kind")
	_ea = graph.get("edge_a")
	_eb = graph.get("edge_b")
	var adj = graph.get("adj_start")
	if not (adj is PackedInt32Array) or (adj as PackedInt32Array).size() != _npos.size() + 1:
		if graph.has_method("build_adjacency"):
			graph.build_adjacency()
		adj = graph.get("adj_start")
	_adj_s = adj
	_adj_e = graph.get("adj_edge")
	graph_ok = _nkind.size() == _npos.size() and _adj_s.size() == _npos.size() + 1


## Eigene Basis = die mit dem Startplatz am nächsten (eigene Lage bei GO); dazu Front-Orte und ENCOUNTER-Punkte dieser Basis
func _find_base() -> void:
	if not graph_ok or not center.is_finite():
		return
	var bases = graph.get("bases")
	if not (bases is Array):
		return
	var best := INF
	for b in (bases as Array).size():
		var starts = ((bases as Array)[b] as Dictionary).get("starts", PackedVector3Array())
		if not (starts is PackedVector3Array):
			continue
		for s in (starts as PackedVector3Array):
			var d := _flat(s, center)
			if d < best:
				best = d
				_my_base = b
	if _my_base < 0:
		return
	var fronts = graph.get("fronts")
	if fronts is Dictionary:
		for k in (fronts as Dictionary).keys():
			var parts := str(k).split(":")
			if parts.size() == 2 and (int(parts[0]) == _my_base or int(parts[1]) == _my_base):
				var lst = (fronts as Dictionary)[k]
				if lst is PackedInt32Array:
					for v in (lst as PackedInt32Array):
						_front[v] = true
	if graph.has_method("points") and graph.has_method("point_node"):
		var pts = graph.points(TP_ENCOUNTER, _my_base)
		if pts is PackedInt32Array:
			for i in (pts as PackedInt32Array):
				var v := int(graph.point_node(i))
				if v >= 0:
					_encounter[v] = true


## Kante zwischen zwei Nachbarknoten (−1 = keine)
func _edge_between(u: int, v: int) -> int:
	if u < 0 or v < 0 or u + 1 >= _adj_s.size():
		return -1
	for k in range(_adj_s[u], _adj_s[u + 1]):
		var e := _adj_e[k]
		if (_ea[e] == u and _eb[e] == v) or (_ea[e] == v and _eb[e] == u):
			return e
	return -1


## Lage des Portals einer Kante (Aufzugstür, Kiosk) – INF ohne Eintrag
func _portal_pos(e: int) -> Vector3:
	if e < 0 or not graph.has_method("portal_of_edge"):
		return Vector3.INF
	var pd = graph.portal_of_edge(e)
	if pd is Dictionary and (pd as Dictionary).get("pos") is Vector3:
		return (pd as Dictionary)["pos"]
	return Vector3.INF


## Ebenenwort eines Haus-Knotens (GF/UP/ROOF/B1/B2), "" sonst
func _level_word(n: int) -> String:
	if n < 0 or n >= _nhouse.size():
		return ""
	var h := int(_nhouse[n])
	var houses = graph.get("houses")
	if h < 0 or not (houses is Array) or h >= (houses as Array).size():
		return ""
	var nodes = ((houses as Array)[h] as Dictionary).get("nodes", {})
	if nodes is Dictionary:
		for w in (nodes as Dictionary).keys():
			if int((nodes as Dictionary)[w]) == n:
				return str(w)
	return ""


## Gespiegelter eigener Startplatz durch die Kartenmitte (Rückfall 0: „feindliche Startplätze“ als Stammspieler-Wissen)
func _mirror_start() -> Vector3:
	var mid := Vector3.ZERO
	if graph_ok and graph.get("center") is Vector3:
		mid = graph.get("center")
	var s := _start_pos if _start_pos.is_finite() else center
	if not s.is_finite():
		return mid
	return Vector3(2.0 * mid.x - s.x, s.y, 2.0 * mid.z - s.z)


## Teams der Gegner (aus der eigenen Feindsicht, sonst alle anderen Teams 1..4)
func _foe_teams() -> Array:
	var out: Array = []
	for f in foe_list:
		var t := int(f.get("team", 0))
		if t > 0 and t != team and not out.has(t):
			out.append(t)
	if out.is_empty():
		for t in range(1, 5):
			if t != team:
				out.append(t)
	return out


func _fixed_table() -> Dictionary:
	var out: Dictionary = FIXED_DEFAULT.duplicate(true)
	var mt = load(MP_TUNING_PATH)
	if mt != null:
		var bf = mt.get("BOT_FIXED")
		if bf is Dictionary:
			for k in (bf as Dictionary).keys():
				out[k] = (bf as Dictionary)[k]
	return out


static func _flat(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _arr(obj, m: String, args: Array) -> Array:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(m):
		return []
	var v = obj.callv(m, args)
	return v if v is Array else []


static func _dict(obj, m: String, args: Array) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(m):
		return {}
	var v = obj.callv(m, args)
	return v if v is Dictionary else {}
