extends RefCounted
## bot_sense.gd – DIE SINNE EINES COMPUTER-TEAMS (VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 4, KONZEPT 2.5).
## Die EINZIGE Entscheider-Datei, die Feindknoten, MatchVersus und Kampfsignale anfasst. Alles, was Kommandant, Truppführer und
## Hand über Feinde wissen, kommt von hier – und zwar JE LESENDEM PLATZ:
##   - Augen = Teamnebel (MatchVersus.fog_hidden/visible_since des eigenen Teams) – genau, was ein Mensch dieses Teams sieht.
##   - foes_for(player, now): ein Feind erscheint erst als sichtbar, wenn er seit dem Verzug des Platzes ununterbrochen sichtbar ist
##     (delay_ms = 1000 × max(react_floor_s, react_s × (1 + u)) + lag_ms, u je (Platz, Id) einmal aus dem Würfel des Platzes);
##     davor zeigt foes_for den alten Stand (Erinnerung) oder nichts. Verdecken wirkt sofort. Gedächtnis nach memory_s/memory_kind
##     des Platzes; Waffe/gezogen/Hinken nur, solange der Feind im Blick (view_m um den Blickpunkt) des Platzes steht.
##   - Von Feindknoten nur Lage, Tempo, gezogene Waffe samt Art, Hinken, tot/lebt – keine Lebens-, Ausdauer-, Munitions- oder
##     Inventarfelder (Wächter B1b; die stehen nur in bot_self.gd für EIGENE Agenten).
##   - foe_node(id): der Knoten NUR, wenn er JETZT nicht im Nebel steht (live, nicht der 5-Hz-Stand).
##   - heard/pings anonym (ohne Id, Spieler oder Team des Agenten), sie frischen keinen Feindeintrag auf. VS PC 1.0 (E3) Nacharbeit
##     (2026-11-23), K16: Pings auf TEAMEBENE wie die Pingkreise der Oberfläche – je Kreis das Team, nie der Platz ("player" 0).
##   - warnings: LOCK mit Mündung, MISSILE ohne Herkunft außer der Schütze ist sichtbar, Granate/Ladung nur mit Sicht (4).
##   - Wertung (score/hp_of) ohne Lebenspunkte fremder Spieler und Teams.
##   - PAKET BTS (2026-11-24), Vertrag 2.4: own_pinged_ms = nur UPLINK PING (kind "ping") der eigenen Lage; own_swept_ms = eigene Lage
##     in einem Sweep (SD, LAST TWO, LAST AGENT); sweep_window(now) = ein Sweep wird gerade angezeigt. Alles öffentlich – Banner und
##     Minikarte zeigen jeden Ping/Sweep allen Menschen – also ehrlich.
##   - JAGD+LEBEN (2026-11-24), K3: police_known(now) = Polizei bzw. Stadt-Schützen, die eigene Agenten in den letzten 20 s gesehen haben
##     (Sichtstrahl ≤ police_m in city) oder die einen eigenen Agenten sichtbar getroffen haben – nur Lagen und Alter.
## Kein Knoten (RefCounted, gehalten vom Kommandanten bzw. Director), keine globale Zufallszahl, kein print, keine Wegsuche.

const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Config = preload("res://scripts/config.gd")
const SELF_PATH := "res://scripts/ai/bot_self.gd"
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"

const HEARD_KEEP_MS := 10000          # Gehörtes der letzten 10 s
const HEARD_MAX := 48
const HEARD_MERGE_MS := 400           # Schüsse derselben gerundeten Lage so dicht hintereinander = ein Eintrag (Salve)
const PING_KEEP_MS := 120000          # Pings so lange (Laufrichtung aus zwei Pings)
const PING_MAX := 48
const SWEEP_R := 2.0                  # SUDDEN-DEATH-Sweep: Lage genau (Kreis 2 m)
const KILLS_MAX := 20
const RUN_SPEED := 3.3                # rennend = ungedeckt (exposed)
const MOVE_SPEED := 0.5               # darunter steht eine Figur (Hinken sieht man nur im Gehen)
const LIMP_CAP := 0.3                 # Hinken = höchstens 30 % LP (Config.INJURED_FRACTION)
const LAG_REFRESH_MS := 2000
const POSSIBLE_MS := 1000             # Möglichkeitsmenge je Feindteam höchstens 1 Hz
const FLOOD_SPEED := 6.0              # m/s ohne Zeittafel (Luftlinie)
const FLOOD_SEEDS := 8
const GRENADE_SEE_M := 32.0           # Landepunkt einer verdeckten Granate: frei sichtbar von einem eigenen Agenten so nah
const WARN_NEAR_M := 3.0              # Flächenwarnung gilt für eigene Agenten im Radius + so viel
const WARN_RECHECK_MS := 500          # nicht gesehene Ladung: Sicht so oft neu prüfen
const LOCK_KEEP_MS := 8000            # LOCK ohne Ende-Meldung höchstens so lange
const MISSILE_R := 6.5                # Launcher: Radius 4,5 + MISSILE_WARN_PAD 2 (game_rules)
const MISSILE_SHOOTER_M := 2.5        # Mündung so nah an einem sichtbaren Feind = dieser Schütze ist sichtbar
const THROW_MIN_M := 2.0              # weiter vom Werfer = Wurf (Granate im Flug), sonst gelegte Ladung
const CHARGE_MIN_FUSE := 3.0          # Wurf-Meldung mit so langem Zünder = Ladung im Flug (meldet sich beim Aufsetzen neu)
const CHARGE_FUSE_MIN := 1.0          # Ladungen erst ab diesem Zünder (Vertrag 4)
const SALVO_GAP_MS := 350             # eigener Schuss nach so langer Pause = neue Salve (burst_gap_s)
const SETTLE_MS := 300                # Gangart so lange unverändert = „nach Stillstand“ bzw. eingeschwungen
const STAND_SPEED := 0.5
const OWN_CACHE_MS := 100
const CITY_CACHE_MS := 500
const PLACE_MOVE_M := 2.0
const PUBLIC_R := 12.0                # Leute so nah um die Platzmitte = Öffentlichkeit
const PUBLIC_FULL := 6.0              # … so viele = 1,0
const CIVIL_FAR_M := 10.0             # view_m + so viel: weiter weg = unbekannt (-1)
const POLICE_RAYS := 6
# JAGD+LEBEN (2026-11-24), K3: Gedächtnis für Polizei – nur, was eigene Agenten gesehen haben (city) bzw. wer sie getroffen hat (_on_hit)
const POLICE_KEEP_MS := 20000         # so lange bleibt ein gesehener Polizist bzw. Stadt-Schütze in police_known
const POLICE_MEM_MAX := 16
const COVER_REACH := 1.5              # exposed: hohe Deckung so nah am Feind
const COVER_HEIGHT := 1.25
const LP_REF := 100.0                 # Bezug der Schätzung hp_est ohne eigene Agenten
const LANE_OWN_PAD_M := 10.0          # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K17: eigene Agenten zählen bis Bahnradius + so viel
# E4a (2026-11-23), Vertrag E4 3.5 (B12): fights() – Gefechte anderer Seiten nur aus Gehörtem und nicht-anonymen Todesmeldungen
const FIGHT_JOIN_M := 45.0            # Schussorte so nah beieinander gehören zu EINEM Gefecht
const FIGHT_SPLIT_M := 10.0           # … und zählen erst ab so viel Abstand als zweite Richtung (ein laufender Schütze ist keine)

var _main: Node = null
var _team := 0
var _graph: Object = null
var _city_level := "full"
var _open_city := false
var _seats := {}                      # Spieler -> {"player", "level", "row", "rng"} – nur CPU-Plätze DIESES Teams
var _order: Array = []                # Spieler der Plätze aufsteigend
var _fog_p := 0                       # ein Spieler des Teams (der Nebel gilt je Team)
var _raw := {}                        # Feind-Id -> Zustand des Teams (_new_raw)
var _u := {}                          # Spieler -> {Id: u} (Verzugswürfel je Platz und Feind)
var _detail := {}                     # Spieler -> {Id: [weapon, drawn, limp]} (zuletzt im Blick gesehen)
var _view := {}                       # Spieler -> Blickpunkt (Vector3)
var _lane := {}                       # Spieler -> [Mitte, Radius] (Prüfstand)
var _reset := {}                      # Spieler -> Bot-Uhr des letzten reset (davor Erinnertes zählt nicht)
var _heard: Array = []                # [{"pos", "t_ms"}] – ohne Id, Spieler, Team
var _pings: Array = []                # [{"player", "team", "pos", "r", "t_ms", "kind"}] – ohne Agenten-Id; "player" bleibt intern
var _own_ping_ms := -1
var _own_swept_ms := -1               # PAKET BTS (2026-11-24), 2.4: eigene Lage zuletzt in einem Sweep (Bot-Uhr, −1 = nie)
var _sweep_ms := -100000              # … letzter Sweep (öffentliche Anzeige) seit
var _sweep_show_ms := 1500            # … so lange angezeigt (v_ping "s")
var _warn: Array = []                 # Warnungen (siehe warnings)
var _fire := {}                       # eigene Agenten-Id -> {"t_ms", "from"}
var _kills: Array = []
var _hits := {}                       # Feind-Id -> Schaden aus Treffern des eigenen Teams
var _gait := {}                       # Spieler -> {"all": [s, g, r], "settled": [s, g, r]}
var _shot_last := {}                  # eigene Agenten-Id -> Bot-Uhr des letzten Schusses
var _gait_state := {}                 # eigene Agenten-Id -> [Klasse, seit]
var _remote := {}                     # Spieler -> true: entfernter Mensch (Netzausgleich)
var _remote_ms := -100000
var _possible := {}                   # Feindteam -> PackedFloat32Array je Knoten
var _possible_ms := {}
var _cache := {}                      # Spieler -> [now, tick, Liste] (foes_for)
var _own_cache := {}                  # Spieler -> [ms, Liste]
var _city_cache := {}                 # Spieler -> [ms, Dictionary]
var _police_mem := {}                 # JAGD+LEBEN (2026-11-24), K3: Polizist/Stadt-Schütze (NetId) -> {"pos", "t_ms"} (Bot-Uhr)
var _last_now := 0
var _last_wall := 0
var _prev_now := 0                    # MP-PRÜFUNG (2026-11-30): Bot-Uhr des VORIGEN Takts (Untergrenze für den Sichtbeginn, _see)
var _prev_wall := 0                   # ... Wanduhr des vorigen Takts (0 = noch keiner)
var _tick_n := 0
var _cons: Array = []                 # [[WeakRef Sender, Signal, Callable]]
var _self_script: Variant = null
var _ping_circle_m := 42.0
var _hit_by := {}                     # E4a (2026-11-23): eigener Spieler -> Bot-Uhr seines letzten Treffers auf eine fremde Seite
var _tmp: Array = []
var _st := {"us_total": 0, "us_max": 0, "frames": 0, "kills": 0, "masked_kills": 0, "possible_us_max": 0, "flood": 0}
static var _fixed: Variant = null     # MpTuning.BOT_FIXED (load, einmal)


# ==============================================================================
#  ANLAGE
# ==============================================================================

## seats: [{player, level, row}] – nur CPU-Plätze DIESES Teams (der Director gibt nichts anderes). Optional je Platz "rng" (Würfel des
## Platzes); sonst bindet ihn die Hand (bind_rng). city_level "off" | "calm" | "full", open_city = Karte ohne mp-Ebene.
func setup(main: Node, team: int, seats: Array, graph: Object, city_level: String, open_city: bool) -> void:
	_main = main
	_team = team
	_graph = graph
	_city_level = city_level if city_level != "" else "full"
	_open_city = open_city
	_self_script = load(SELF_PATH)
	var mt: Variant = load(MP_TUNING_PATH)
	if mt is Script:
		var c: Variant = (mt as Script).get_script_constant_map().get("PING_CIRCLE_M")
		if c != null:
			_ping_circle_m = float(c)
	for s in seats:
		if s is Dictionary:
			add_seat(s)
	if main == null or not is_instance_valid(main):
		return
	var mv: Variant = main.get_node_or_null("MatchVersus")
	_connect(mv, "ping_shown", "_on_ping", 1)
	_connect(mv, "kill_feed_seat", "_on_kill_seat", 2)
	var combat: Variant = main.get("combat")
	_connect(combat, "shots_fired", "_on_shots", 2)
	_connect(combat, "grenade_thrown", "_on_grenade", 4)
	var rules: Variant = main.get("combat_rules")
	_connect(rules, "hit_recorded", "_on_hit", 1)
	_connect(rules, "lock_changed", "_on_lock", 4)
	_connect(rules, "warned", "_on_warn", 5)


## Signale lösen (Director in _exit_tree)
func detach() -> void:
	for c in _cons:
		var src: Variant = (c[0] as WeakRef).get_ref()
		if src != null and is_instance_valid(src) and (src as Object).is_connected(str(c[1]), c[2]):
			(src as Object).disconnect(str(c[1]), c[2])
	_cons.clear()


## Platz neu oder Zeile neu (Übernahme, Stufenwechsel). Erinnerung und Würfel des Platzes bleiben.
func add_seat(seat: Dictionary) -> void:
	var p := int(seat.get("player", 0))
	if p <= 0:
		return
	var row: Variant = seat.get("row")
	var old: Variant = _seats.get(p)
	var rng: Variant = seat.get("rng")
	if not (rng is RandomNumberGenerator):
		rng = (old as Dictionary).get("rng") if old is Dictionary else null
	_seats[p] = {"player": p, "level": str(seat.get("level", "medium")), "row": row if row is Dictionary else {}, "rng": rng}
	if not _order.has(p):
		_order.append(p)
		_order.sort()
	_fog_p = int(_order[0])
	for tab in [_u, _detail]:
		if not (tab as Dictionary).has(p):
			(tab as Dictionary)[p] = {}
	if not _gait.has(p):
		_gait[p] = {"all": [0, 0, 0], "settled": [0, 0, 0]}
	_cache.erase(p)


## Würfel eines Platzes nachreichen (die Hand bekommt ihn vom Director; nur, wenn der Platz noch keinen hat)
func bind_rng(player: int, rng: RandomNumberGenerator) -> void:
	var s: Variant = _seats.get(player)
	if s is Dictionary and (s as Dictionary).get("rng") == null and rng != null:
		(s as Dictionary)["rng"] = rng


# ==============================================================================
#  TAKT (5 Hz, Director)
# ==============================================================================

func tick(now_ms: int) -> void:
	var t0 := Time.get_ticks_usec()
	_prev_now = _last_now   # MP-PRÜFUNG (2026-11-30)
	_prev_wall = _last_wall
	_last_now = now_ms
	_last_wall = Time.get_ticks_msec()
	_tick_n += 1
	_cache.clear()
	if _fog_p <= 0:
		return
	var mv: Variant = _mv()
	if now_ms - _remote_ms >= LAG_REFRESH_MS:
		_refresh_remote(now_ms)
	var own_pts := _team_points()
	for a in Squads.hostile_agents(_fog_p):
		_see(a, false, mv, now_ms, own_pts)
	for f in _followers():
		if f == null or not is_instance_valid(f) or not (f is Node3D):
			continue
		var t := Squads.team_of(f)
		if t != 0 and t != _team:
			_see(f, true, mv, now_ms, own_pts)
	var keep := _max_memory_ms()
	for id in _raw.keys():
		var e: Dictionary = _raw[id]
		if int(e["tick"]) != _tick_n:
			e["vis"] = false   # nicht mehr in den Listen (freigegeben): wird Erinnerung
		if not bool(e["vis"]) and now_ms - int(e["l_seen"]) > keep:
			_raw.erase(id)
	_own_gait_tick(now_ms)
	_prune(now_ms)
	if _graph != null and _any_possible():
		_possible_step(now_ms)
	var us := Time.get_ticks_usec() - t0
	_st["us_total"] = int(_st["us_total"]) + us
	_st["us_max"] = maxi(int(_st["us_max"]), us)
	_st["frames"] = int(_st["frames"]) + 1


## Ein Feind (Agent oder Gefolgsmann) im Takt: verborgen → bleibt Erinnerung; sichtbar → Lage, Tempo, Einzelheiten
func _see(node, follower: bool, mv: Variant, now: int, own_pts: PackedVector3Array) -> void:
	if node == null or not is_instance_valid(node) or not (node is Node3D):
		return
	var id := NetIds.of(node)
	if id == 0:
		return
	var got: Variant = _raw.get(id)
	var dead := bool(node.get("is_dead"))
	var hidden := not dead and mv != null and bool(mv.call("fog_hidden", _fog_p, id))
	if got == null and hidden:
		return   # nie gesehen: das Team weiß von ihm nichts (kein Eintrag)
	var e: Dictionary
	if got == null:
		e = _new_raw(id, node, follower)
		_raw[id] = e
	else:
		e = got
	e["tick"] = _tick_n
	if hidden:
		e["vis"] = false
		return
	var pos: Vector3 = (node as Node3D).global_position
	var since := now
	if mv != null:
		var vs := int(mv.call("visible_since", _fog_p, id))
		if vs > 0:
			since = clampi(now - (_last_wall - vs), 0, now)
			# MP-PRÜFUNG (2026-11-30): visible_since ist Wanduhr, now die Bot-Uhr (steht in der Pause). Lag eine Pause dazwischen, rechnete
			# since um die Pausenlänge zu früh – der Reaktionsverzug war danach sofort abgelaufen. Begann die Sicht nach dem vorigen Takt
			# (oder sah das Team ihn da nicht), kann sie in Bot-Zeit nicht vor dem vorigen Takt begonnen haben → nach unten kappen.
			if _prev_wall > 0 and (vs >= _prev_wall or not bool(e["vis"])):
				since = maxi(since, mini(_prev_now, now))
	# neuer Abschnitt ununterbrochener Sicht (auch, wenn er zwischen zwei Takten kurz verdeckt war): der vorige wird alter Stand
	if not bool(e["vis"]) or since > int(e["l_since"]) + 150:
		if int(e["l_seen"]) >= 0:
			e["p_since"] = e["l_since"]
			e["p_seen"] = mini(int(e["l_seen"]), since)
			e["p_pos"] = e["l_pos"]
			e["p_vel"] = e["l_vel"]
			e["p_place"] = e["l_place"]
		e["l_since"] = since
		e["vis"] = true
	var vel_v: Variant = node.get("velocity")
	var vel: Vector3 = vel_v if vel_v is Vector3 else Vector3.ZERO
	e["l_seen"] = now
	e["l_pos"] = pos
	e["l_vel"] = vel
	e["dead"] = dead
	var at: Vector3 = e["place_at"]
	if int(e["l_place"]) < 0 or not at.is_finite() or at.distance_to(pos) > PLACE_MOVE_M:
		e["l_place"] = _place_of(pos)
		e["place_at"] = pos
	var speed := Vector2(vel.x, vel.z).length()
	e["limp"] = not dead and speed > MOVE_SPEED and node.has_method("can_run") and not bool(node.call("can_run"))
	var drawn := bool(node.get("weapon_drawn"))
	var wn: Variant = node.get("weapon_name")
	e["drawn"] = drawn
	e["weapon"] = str(wn) if drawn and wn != null else ""
	e["exposed"] = not dead and (speed > RUN_SPEED or not _covered(pos, own_pts))
	# Einzelheiten je lesendem Platz: erst, wenn er diesen Abschnitt registriert hat, und nur im Blick
	for q in _order:
		if now - maxi(int(e["l_since"]), int(_reset.get(q, -1))) < _delay(q, e):
			continue
		var vp: Vector3 = _view_of(q)
		if not vp.is_finite() or Vector2(vp.x - pos.x, vp.z - pos.z).length() > _row_f(q, "view_m", 45.0):
			continue
		(_detail[q] as Dictionary)[id] = [str(e["weapon"]), bool(e["drawn"]), bool(e["limp"])]


func _new_raw(id: int, node, follower: bool) -> Dictionary:
	return {"id": id, "player": Squads.player_of(node), "team": Squads.team_of(node), "follower": follower, "vis": false,
			"tick": 0, "dead": false, "l_since": -1, "l_seen": -1, "l_pos": Vector3.ZERO, "l_vel": Vector3.ZERO, "l_place": -1,
			"place_at": Vector3.INF, "p_since": -1, "p_seen": -1, "p_pos": Vector3.ZERO, "p_vel": Vector3.ZERO, "p_place": -1,
			"weapon": "", "drawn": false, "limp": false, "exposed": false}


# ==============================================================================
#  FEINDSICHT JE PLATZ
# ==============================================================================

## DIE Feindsicht eines Platzes (Einträge NUR LESEN; je Bild und Takt zwischengespeichert)
func foes_for(player: int, now_ms: int) -> Array:
	var seat: Variant = _seats.get(player)
	if seat == null:
		return []
	var c: Variant = _cache.get(player)
	if c != null and int(c[0]) == now_ms and int(c[1]) == _tick_n:
		return c[2]
	var mem_ms := int(_row_f(player, "memory_s", 15.0) * 1000.0)
	var kind := _row_s(player, "memory_kind", "neighbor")
	var reset_ms := int(_reset.get(player, -1))
	var lane: Variant = _lane.get(player)
	var det: Dictionary = _detail.get(player, {})
	var lp_ref := _lp_ref(player)
	var out: Array = []
	for id in _raw.keys():
		var e: Dictionary = _raw[id]
		if int(e["l_seen"]) < 0:
			continue
		var d := _delay(player, e)
		var since_l := maxi(int(e["l_since"]), reset_ms)
		var visible := false
		var since := 0
		var seen := 0
		var pos := Vector3.ZERO
		var vel := Vector3.ZERO
		var place := -1
		if int(e["l_seen"]) >= reset_ms and now_ms - since_l >= d:
			visible = bool(e["vis"])
			since = since_l
			seen = int(e["l_seen"])
			pos = e["l_pos"]
			vel = e["l_vel"]
			place = int(e["l_place"])
		elif int(e["p_seen"]) >= 0 and int(e["p_seen"]) >= reset_ms:
			since = maxi(int(e["p_since"]), reset_ms)
			seen = int(e["p_seen"])
			pos = e["p_pos"]
			vel = e["p_vel"]
			place = int(e["p_place"])
		else:
			continue
		if not visible and now_ms - seen > mem_ms:
			continue
		if lane != null and not _in_lane(lane, pos):
			continue
		var dt: Variant = det.get(id)
		var limp := bool(dt[2]) if dt != null else false
		var hp := clampf(1.0 - float(_hits.get(id, 0.0)) / lp_ref, 0.0, 1.0)
		if limp:
			hp = minf(hp, LIMP_CAP)
		var entry := {"id": int(id), "player": int(e["player"]), "team": int(e["team"]), "pos": pos, "vel": vel,
				"visible": visible, "since_ms": since, "seen_ms": seen, "delay_ms": d, "src": "SIGHT" if visible else "MEMORY",
				"weapon": str(dt[0]) if dt != null else "", "drawn": bool(dt[1]) if dt != null else false, "limp": limp,
				"hp_est": hp, "dead": bool(e["dead"]) and visible, "place": place,   # E4a (2026-11-23): kein lag_ms (Merkmal „entfernter Mensch“; der Ausgleich steckt in delay_ms)
				"exposed": visible and bool(e["exposed"]), "follower": bool(e["follower"])}
		# Gedächtnis „neighbor“ und mehr: der Nachbarort in Laufrichtung (die Möglichkeitsmenge kommt erst ab „possible“)
		if not visible and kind != "point":
			var nx := _next_place(place, vel)
			entry["next_place"] = nx
			entry["next_pos"] = _node_pos(nx) if nx >= 0 else pos
		out.append(entry)
	_cache[player] = [now_ms, _tick_n, out]
	return out


## Der Knoten eines Feindes NUR, wenn er JETZT (Aufrufzeitpunkt) für das Team nicht im Nebel steht; sonst null. Nur Feinde.
func foe_node(id: int) -> Object:
	if id == 0:
		return null
	var node: Object = NetIds.find(id)
	if node == null or not is_instance_valid(node) or not (node is Node3D):
		return null
	var t := Squads.team_of(node)
	if t == 0 or t == _team:
		return null
	var mv: Variant = _mv()
	if mv != null and bool(mv.call("fog_hidden", _fog_p, id)):
		return null
	return node


## Schüsse NICHT des eigenen Teams der letzten 10 s im Umkreis hear_m um den Blickpunkt des Platzes – ohne Id, Spieler, Team
func heard(player: int) -> Array:
	var out: Array = []
	if not _seats.has(player):
		return out
	var vp := _view_of(player)
	var r := _row_f(player, "hear_m", 75.0)
	var reset_ms := int(_reset.get(player, -1))
	var lane: Variant = _lane.get(player)
	# VS PC 1.0 (E3) (2026-11-23), Integration: Reaktionsverzug auch für Gehörtes (Vertrag 1.12 „jede Entscheidung“)
	var rmin := _react_min_ms(player)
	var now_e := _now_est()
	for h in _heard:
		var pos: Vector3 = h["pos"]
		if int(h["t_ms"]) < reset_ms or now_e - int(h["t_ms"]) < rmin:
			continue
		if vp.is_finite() and Vector2(pos.x - vp.x, pos.z - vp.z).length() > r:
			continue
		if lane != null and not _in_lane(lane, pos):
			continue
		out.append({"pos": pos, "t_ms": int(h["t_ms"])})
	return out


## Öffentliche Pings/Sweeps fremder Teams: {pos (Rasterpunkt), r (Kreis), t_ms, kind, team, player 0} – ohne Agenten-Id
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K16 (Entscheidung der Nutzer): die Oberfläche zeigt Pingkreise nur als „Feind“ ohne Platz –
## darum trägt die Kopie das Team, der Besitzer (Platz) der Meldung geht nicht hinaus ("player" 0)
func pings(player: int) -> Array:
	var out: Array = []
	if not _seats.has(player):
		return out
	var reset_ms := int(_reset.get(player, -1))
	var lane: Variant = _lane.get(player)
	# VS PC 1.0 (E3) (2026-11-23), Integration: Reaktionsverzug auch für Pings (Vertrag 1.12)
	var rmin := _react_min_ms(player)
	var now_e := _now_est()
	for g in _pings:
		if int(g["t_ms"]) < reset_ms or now_e - int(g["t_ms"]) < rmin:
			continue
		if lane != null and not _in_lane(lane, g["pos"]):
			continue
		var gd: Dictionary = g
		out.append({"pos": gd["pos"], "r": float(gd["r"]), "t_ms": int(gd["t_ms"]), "kind": str(gd["kind"]),
				"team": int(gd.get("team", 0)), "player": 0})
	return out


## Bot-Uhr, als das eigene Team zuletzt per UPLINK PING geortet wurde (-1 = nie). PAKET BTS (2026-11-24): Sweeps zählen hier nicht mehr
## (own_swept_ms), sonst verlegte HARD/IMPOSSIBLE im 15-s-Takt der SD-Ortung (Befund B3)
func own_pinged_ms() -> int:
	return _own_ping_ms


## PAKET BTS (2026-11-24), Vertrag 2.4: Bot-Uhr, als die eigene Lage zuletzt in einem Sweep stand (SD, LAST TWO, LAST AGENT; -1 = nie)
func own_swept_ms() -> int:
	return _own_swept_ms


## PAKET BTS (2026-11-24), Vertrag 2.4: wird gerade ein Sweep angezeigt (Anzeigedauer + 0,6 s)? Dann deckt die Anzeige alle auf – das
## ist für die Entscheider kein Kontakt (skirmish_commander.sense_ticked). Öffentlich wie Banner und Minikarte.
func sweep_window(now_ms: int) -> bool:
	return now_ms - _sweep_ms <= _sweep_show_ms + 600


## Warnungen für EINEN eigenen Agenten: [{kind "lock"|"missile"|"grenade"|"charge", from, at, radius, since_ms, until_ms}]
func warnings(agent) -> Array:
	var out: Array = []
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D) or Squads.team_of(agent) != _team:
		return out
	var now := _now_est()
	var aid := NetIds.of(agent)
	var pos: Vector3 = (agent as Node3D).global_position
	var owner := int(agent.get("owner_player")) if agent.get("owner_player") != null else _fog_p
	var dev := _row_f(owner if _seats.has(owner) else _fog_p, "throw_dev_m", 2.5)
	var late := int(_fixed_f("grenade_late_s", 0.5) * 1000.0)
	for w in _warn:
		var kind := str(w["kind"])
		var until := int(w["until_ms"])
		if now > until:
			continue
		if kind == "lock" or kind == "missile":
			if int(w["agent"]) == aid:
				out.append({"kind": kind, "from": w["from"], "at": pos, "radius": float(w["radius"]),
						"since_ms": int(w["since_ms"]), "until_ms": until})
			continue
		var base: Vector3 = w["at"]
		if Vector2(base.x - pos.x, base.z - pos.z).length() > float(w["radius"]) + WARN_NEAR_M:
			continue
		var since := int(w["since_ms"])
		if not bool(w["known"]):
			if kind == "grenade" and now < until - late:
				continue
			if not _warn_seen(w, now):
				continue
			if kind == "grenade":
				since = maxi(since, until - late)
		var at := base
		if kind == "grenade":
			var fl := maxi(int(w["flight_ms"]), 1)
			var frac := clampf(float(until - now) / float(fl), 0.0, 1.0)
			at = base + (w["dir"] as Vector3) * dev * frac
		out.append({"kind": kind, "from": w["from"], "at": at, "radius": float(w["radius"]), "since_ms": since,
				"until_ms": until})
	return out


## Letzter Treffer einer fremden Seite auf diesen eigenen Agenten: {t_ms (-1 = nie), from (INF bei anonym oder verborgenem Schützen)}
func under_fire(agent) -> Dictionary:
	var id := NetIds.of(agent)
	var f: Variant = _fire.get(id)
	if f == null:
		return {"t_ms": -1, "from": Vector3.INF, "team": 0}
	return (f as Dictionary).duplicate()


## Letzte Todesmeldungen, maskiert wie für einen Menschen dieses Teams (Täter 0, kx/kz 0 bei anonym oder verborgen)
func kills() -> Array:
	return _kills.duplicate(true)


## E4a (2026-11-23), Vertrag E4 3.5/7.6 (B12): Gefechte ANDERER Seiten, so ehrlich wie beim Menschen – Lage NUR aus dem Gehörten dieses
## Platzes (heard: Hörkreis um den Blickpunkt, gerundet, mit Verzug; ein Gefecht = Schussorte aus ≥ 2 Richtungen) und aus kx/kz
## NICHT-anonymer Todesmeldungen zweier fremder Seiten (KILL FEED, ≤ fight_window_s) – nie aus Knoten oder Lage des Opfers, nie aus
## der Entfernung fremder Abschüsse. Seiten nur aus Meldungen. [{"pos", "t_ms", "sides": [Team…], "dirs": int}]
func fights(player: int) -> Array:
	var out: Array = []
	if not _seats.has(player):
		return out
	var now := _now_est()
	var win := int(_fixed_f("fight_window_s", 10.0) * 1000.0)
	var hs := heard(player)
	var used := {}
	for i in hs.size():
		if used.has(i) or now - int(hs[i]["t_ms"]) > win:
			continue
		used[i] = true
		var p0: Vector3 = hs[i]["pos"]
		var spots: Array = [p0]
		var t_new := int(hs[i]["t_ms"])
		for j in range(i + 1, hs.size()):
			if used.has(j) or now - int(hs[j]["t_ms"]) > win:
				continue
			var pj: Vector3 = hs[j]["pos"]
			if Vector2(pj.x - p0.x, pj.z - p0.z).length() > FIGHT_JOIN_M:
				continue
			used[j] = true
			t_new = maxi(t_new, int(hs[j]["t_ms"]))
			var apart := true
			for q in spots:
				if Vector2(pj.x - (q as Vector3).x, pj.z - (q as Vector3).z).length() < FIGHT_SPLIT_M:
					apart = false
					break
			if apart:
				spots.append(pj)
		if spots.size() >= 2:
			var c := Vector3.ZERO
			for q in spots:
				c += q
			out.append({"pos": c / float(spots.size()), "t_ms": t_new, "sides": [], "dirs": spots.size()})
	for k in _kills:
		var kd: Dictionary = k
		var kt_ms := int(kd.get("t_ms", -100000))
		if bool(kd.get("anon", false)) or now - kt_ms > win:
			continue
		var kt := Squads.team_of_player(int(kd.get("kp", 0)))
		var vt := Squads.team_of_player(int(kd.get("vp", 0)))
		if kt == 0 or vt == 0 or kt == vt or kt == _team or vt == _team:
			continue
		var kx := float(kd.get("kx", 0.0))
		var kz := float(kd.get("kz", 0.0))
		if kx == 0.0 and kz == 0.0:
			continue
		var hit := false
		for f in out:
			var fd: Dictionary = f
			var fp: Vector3 = fd["pos"]
			if Vector2(fp.x - kx, fp.z - kz).length() <= FIGHT_JOIN_M:
				for t in [kt, vt]:
					if not (fd["sides"] as Array).has(t):
						(fd["sides"] as Array).append(t)
				fd["t_ms"] = maxi(int(fd["t_ms"]), kt_ms)
				hit = true
				break
		if not hit:
			out.append({"pos": Vector3(kx, 0.0, kz), "t_ms": kt_ms, "sides": [kt, vt], "dirs": 1})
	return out


## E4a (2026-11-23): Bot-Uhr des letzten Treffers eines eigenen Spielers auf eine fremde Seite (−1 = nie) – Trefferbestätigung wie beim
## Menschen (G4), nur für die Probe first_hit_ms der Hand
func last_hit_by(player: int) -> int:
	return int(_hit_by.get(player, -1))


# ==============================================================================
#  WERTUNG (öffentlich, ohne fremde LP)
# ==============================================================================

## Lebende Agenten eines Teams (öffentliche Wertungszeile)
func alive_of(team: int) -> int:
	var s := _score_raw()
	var ts: Variant = s.get("teams")
	if ts is Dictionary:
		var t: Variant = (ts as Dictionary).get(team)
		if t is Dictionary:
			return int((t as Dictionary).get("alive", 0))
	return 0


## LP-Summe eines Teams – NUR das eigene, sonst -1
func hp_of(team: int) -> int:
	if team != _team:
		return -1
	var s := _score_raw()
	var ts: Variant = s.get("teams")
	if ts is Dictionary:
		var t: Variant = (ts as Dictionary).get(team)
		if t is Dictionary:
			return int((t as Dictionary).get("hp", 0))
	return 0


## Wertung als Kopie OHNE "hp" fremder Spieler und Teams (alive/out/kills/losses/place/Uhr/next_ping/sd/series bleiben)
func score() -> Dictionary:
	var s := _score_raw().duplicate(true)
	var ps: Variant = s.get("players")
	if ps is Dictionary:
		for p in (ps as Dictionary).keys():
			var row: Variant = (ps as Dictionary)[p]
			if row is Dictionary and Squads.team_of_player(int(p)) != _team:
				(row as Dictionary).erase("hp")
	var ts: Variant = s.get("teams")
	if ts is Dictionary:
		for t in (ts as Dictionary).keys():
			var row: Variant = (ts as Dictionary)[t]
			if row is Dictionary and int(t) != _team:
				(row as Dictionary).erase("hp")
	return s


# ==============================================================================
#  MÖGLICHKEITSMENGE (memory_kind ≥ "possible")
# ==============================================================================

## Wo die Feinde eines Teams sein könnten (je Graphknoten, Summe ≈ Zahl der verfolgten Feinde); leer ohne Graph oder für Plätze
## mit Gedächtnis unter „possible“. Flutung ab letzter Sichtung über die Zeittafel (tac_graph.time_between, ohne Luftlinie / 6 m/s),
## minus gerade frei gesehene Orte, ab ping_circle mit den Ping-Kreisen geschnitten, ab ping_heading mit der Laufrichtung.
func possible(player: int, foe_team: int) -> PackedFloat32Array:
	if _graph == null or not _seats.has(player):
		return PackedFloat32Array()
	var kind := _row_s(player, "memory_kind", "neighbor")
	if kind != "possible" and kind != "intercept":
		return PackedFloat32Array()
	var f: Variant = _possible.get(foe_team)
	return f if f is PackedFloat32Array else PackedFloat32Array()


## Die k Orte (Graphknoten) mit dem größten Wert, absteigend
func possible_best(player: int, foe_team: int, k: int) -> Array:
	var f := possible(player, foe_team)
	var out: Array = []
	if f.is_empty() or k <= 0:
		return out
	var idx: Array = []
	for i in f.size():
		if f[i] > 0.0001:
			idx.append(i)
	idx.sort_custom(func(a, b): return f[a] > f[b])
	for i in mini(k, idx.size()):
		out.append(int(idx[i]))
	return out


# ==============================================================================
#  EIGENER ZUSTAND (bot_self.gd) UND TEAM
# ==============================================================================

## Je lebendem eigenem Agenten dieses Platzes bot_self.state(agent) (+ "floor" aus building_interiors.floor_of)
func own(player: int) -> Array:
	var now := _now_est()
	var c: Variant = _own_cache.get(player)
	if c != null and now - int(c[0]) < OWN_CACHE_MS and int(c[0]) <= now:
		return c[1]
	var out: Array = []
	var interiors: Variant = _main.get("interiors") if _main != null and is_instance_valid(_main) else null
	for a in own_agents(player):
		var st: Dictionary = _self_script.state(a) if _self_script != null else {}
		if st.is_empty():
			continue
		if interiors != null and is_instance_valid(interiors) and (interiors as Object).has_method("floor_of"):
			st["floor"] = int(interiors.floor_of(a))
		out.append(st)
	_own_cache[player] = [now, out]
	return out


## Lebende Agenten-Knoten eines Platzes (nur Plätze des eigenen Teams)
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K17: mit Prüfstand-Bahn (_lane, nur über debug_lane) zählen nur Agenten ≤ Bahnradius + 10 m
## (waagerecht) von der Bahnmitte – geparkte „virtuelle Abschüsse“ verschieben weder lead.center noch den Blickpunkt der Hand. own()
## folgt automatisch. Ohne Bahn (echtes Spiel) unverändert.
func own_agents(player: int) -> Array:
	var out: Array = []
	if Squads.team_of_player(player) != _team:
		return out
	var sq: Variant = Squads.squad_of_player(player)
	if sq == null:
		return out
	var lane: Variant = _lane.get(player)
	for a in sq.agents:
		if is_instance_valid(a) and not bool(a.get("is_dead")):
			if lane != null and not _in_lane_pad(lane, (a as Node3D).global_position, LANE_OWN_PAD_M):
				continue
			out.append(a)
	return out


## Lebende Agenten des eigenen Teams (Mensch und CPU) – Eigenbeschuss, Gruppenmitte
func team_all() -> Array:
	var out: Array = []
	for a in Squads.team_agents(_team):
		if is_instance_valid(a) and not bool(a.get("is_dead")):
			out.append(a)
	return out


## Eigene Teamagenten, die keinem CPU-Platz dieses Teams gehören: [{"pos", "owner", "id"}]
func mates() -> Array:
	var out: Array = []
	for a in team_all():
		var owner := int(a.get("owner_player")) if a.get("owner_player") != null else 0
		if _seats.has(owner):
			continue
		out.append({"pos": (a as Node3D).global_position, "owner": owner, "id": NetIds.of(a)})
	return out


# ==============================================================================
#  STADT (KONZEPT 4.6) – Polizei, Fahndung, Öffentlichkeit mit Untergrenze ohne Kamera
# ==============================================================================

func city(player: int) -> Dictionary:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K10: Stadt „off“ → keine Stadtregel (squad_drills.city kehrt bei leerem Ergebnis zurück):
	# kein „IGNORED THE CITY“, kein Untertauchen, wenn niemand fahndet. calm/full unverändert.
	if _city_level == "off":
		return {}
	var now := _now_est()
	var c: Variant = _city_cache.get(player)
	if c != null and now - int(c[0]) < CITY_CACHE_MS and int(c[0]) <= now:
		return c[1]
	var agents := own_agents(player)
	var stage := 0
	var noto: Variant = _main.get("notoriety") if _main != null else null
	if noto != null and is_instance_valid(noto) and (noto as Object).has_method("stage"):
		for a in agents:
			stage = maxi(stage, int(noto.stage(a)))
	var police: Array = []
	var people := 0
	var center := _center_of(agents)
	var indoors := false
	var interiors: Variant = _main.get("interiors") if _main != null else null
	if interiors != null and is_instance_valid(interiors) and (interiors as Object).has_method("floor_of"):
		for a in agents:
			if int(interiors.floor_of(a)) >= 0:
				indoors = true
				break
	var police_m := _fixed_f("police_m", 30.0)
	var space := _space()
	var rays := 0
	for q in _awake():
		if q == null or not is_instance_valid(q) or not (q is Node3D) or bool(q.get("is_dead")):
			continue
		var qp: Vector3 = (q as Node3D).global_position
		if center.is_finite() and Vector2(qp.x - center.x, qp.z - center.z).length() <= PUBLIC_R:
			people += 1
		if str(q.get("role")) != Config.ROLE_POLICE or rays >= POLICE_RAYS:
			continue
		for a in agents:
			var ap: Vector3 = (a as Node3D).global_position
			if Vector2(ap.x - qp.x, ap.z - qp.z).length() > police_m:
				continue
			rays += 1
			if Vision.sees_from(a, qp, police_m, space):
				police.append(qp)
				_note_police(NetIds.of(q), qp, now)   # JAGD+LEBEN (2026-11-24), K3: gesehen → Gedächtnis
				break
			if rays >= POLICE_RAYS:
				break
	var public := clampf(float(people) / PUBLIC_FULL, 0.0, 1.0)
	# E4a (2026-11-23), Vertrag E4 5.5: Öffentlichkeit ohne Kamera-Falle = max(Graph public_of(Ort der Platzmitte) × Stadtfaktor
	# (off 0 · calm 0,6 · full 1,0), Zählung der Leute in 12 m). Die E3-Untergrenze bleibt, wo kein Graph ist (OPEN CITY).
	var g_pub := _graph_public(center)
	if g_pub >= 0.0:
		public = maxf(public, g_pub * city_factor())
	# Untergrenze ohne Kamera (Fairness-Falle KONZEPT 4.6, bis S11): OPEN CITY draußen; drinnen, ohne Passanten und auf Handkarten 0.
	# Die Zählung darf den Wert nur erhöhen.
	if _open_city and not indoors and _city_level != "off" and g_pub < 0.0:
		var floor_v := _fixed_f("public_floor_full", 0.7) if _city_level == "full" else _fixed_f("public_floor_calm", 0.4)
		public = maxf(public, floor_v)
	var out := {"wanted": stage >= 2, "stage": stage, "police": police, "public": public}
	_city_cache[player] = [now, out]
	return out


## JAGD+LEBEN (2026-11-24), K3: Polizei, die dieses Team in den letzten POLICE_KEEP_MS gesehen hat (city: Sichtstrahl eines eigenen
## Agenten ≤ police_m) oder die einen eigenen Agenten getroffen hat (Stadt-Schütze, _on_hit) – jüngste zuerst:
## [{"pos", "t_ms", "age_s"}]. Keine Knoten, keine Ids; nie Polizei, die kein eigener Agent gesehen hat.
func police_known(now_ms: int) -> Array:
	var out: Array = []
	for id in _police_mem.keys():
		var e: Dictionary = _police_mem[id]
		var age := now_ms - int(e["t_ms"])
		if age > POLICE_KEEP_MS:
			_police_mem.erase(id)
			continue
		out.append({"pos": e["pos"], "t_ms": int(e["t_ms"]), "age_s": maxf(float(age), 0.0) / 1000.0})
	out.sort_custom(func(a, b): return int(a["t_ms"]) > int(b["t_ms"]))
	return out


## JAGD+LEBEN (2026-11-24), K3: Polizist bzw. Stadt-Schütze ins Gedächtnis (höchstens POLICE_MEM_MAX, der älteste fällt heraus)
func _note_police(id: int, pos: Vector3, now: int) -> void:
	if id == 0 or not pos.is_finite():
		return
	_police_mem[id] = {"pos": pos, "t_ms": now}
	if _police_mem.size() <= POLICE_MEM_MAX:
		return
	var old_id := 0
	var old_t := 1 << 30
	for k in _police_mem.keys():
		var t := int((_police_mem[k] as Dictionary)["t_ms"])
		if t < old_t:
			old_t = t
			old_id = int(k)
	_police_mem.erase(old_id)


## E4a (2026-11-23), Vertrag E4 5.5: Stadtfaktor der Partie (BOT_FIXED.city_factor nach Stadtstufe; off 0 · calm 0,6 · full 1,0)
func city_factor() -> float:
	_fixed_f("public_hide", 0.3)   # lädt BOT_FIXED einmal
	var cf: Variant = (_fixed as Dictionary).get("city_factor") if _fixed is Dictionary else null
	if cf is Dictionary:
		return float((cf as Dictionary).get(_city_level, 1.0))
	return 0.0 if _city_level == "off" else (0.6 if _city_level == "calm" else 1.0)


## Statische Öffentlichkeit des Graph-Orts an p (tac_graph.public_of, KARTE 5.1); −1 ohne Graph bzw. ohne Abfrage
func _graph_public(p: Vector3) -> float:
	if _graph == null or not is_instance_valid(_graph) or not p.is_finite() or not _graph.has_method("public_of"):
		return -1.0
	var n := int(_graph.call("nearest_place", p)) if _graph.has_method("nearest_place") else int(_graph.call("place_at", p))
	if n < 0:
		return -1.0
	return float(_graph.call("public_of", n))


## Zivilisten höchstens width neben der Strecke a–b (ohne Figuren im Nebel, ohne Gefolge); -1 = zu weit vom Blickpunkt (unbekannt)
func civilians_near_line(player: int, a: Vector3, b: Vector3, width: float) -> int:
	if not _known_spot(player, a) or not _known_spot(player, b):
		return -1
	var n := 0
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len2 := ab.length_squared()
	for q in _awake():
		if not _civilian(q):
			continue
		var qp: Vector3 = (q as Node3D).global_position
		var aq := Vector2(qp.x - a.x, qp.z - a.z)
		var t := clampf(aq.dot(ab) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
		if (aq - ab * t).length() <= width:
			n += 1
	return n


## Zivilisten in r um p (wie civilians_near_line); -1 = zu weit vom Blickpunkt (unbekannt)
func civilians_near(player: int, p: Vector3, r: float) -> int:
	if not _known_spot(player, p):
		return -1
	var n := 0
	for q in _awake():
		if not _civilian(q):
			continue
		var qp: Vector3 = (q as Node3D).global_position
		if Vector2(qp.x - p.x, qp.z - p.z).length() <= r:
			n += 1
	return n


## Hohe Deckung (props.cover_near) – reine Weltabfrage, durchgereicht
func cover_near(pos: Vector3, reach: float, min_height: float, out: Array) -> void:
	var props: Variant = _props()
	if props == null:
		out.clear()
		return
	props.cover_near(pos, reach, min_height, out)


## Hausgrundrisse (building_interiors.footprints_near) – reine Weltabfrage, durchgereicht (out wird NICHT geleert)
func footprints_near(pos: Vector3, reach: float, out: Array) -> void:
	var interiors: Variant = _main.get("interiors") if _main != null and is_instance_valid(_main) else null
	if interiors != null and is_instance_valid(interiors) and (interiors as Object).has_method("footprints_near"):
		interiors.footprints_near(pos, out, reach)


# ==============================================================================
#  EIGENE GANGART BEIM SCHIESSEN, BLICK, BAHN, RESET, STATISTIK
# ==============================================================================

## Salven der eigenen Agenten dieses Platzes nach Gangart: {"all": [stehen, gehen, rennen], "settled": [...]} („settled“ = die
## Gangart lag schon SETTLE_MS unverändert an – nach Stillstand bzw. eingeschwungen)
func gait_counts(player: int) -> Dictionary:
	var g: Variant = _gait.get(player)
	if not (g is Dictionary):
		return {"all": [0, 0, 0], "settled": [0, 0, 0]}
	return (g as Dictionary).duplicate(true)


## Blickpunkt eines Platzes (Director je Takt aus hand.view_center())
func set_view(player: int, pos: Vector3) -> void:
	_view[player] = pos


## Prüfstand: foes_for, heard und pings dieses Platzes nur im Kreis, eigene Agenten nur im Kreis + 10 m (K17); radius ≤ 0 = aus
func set_lane(player: int, center: Vector3, radius: float) -> void:
	if radius <= 0.0:
		_lane.erase(player)
	else:
		_lane[player] = [center, radius]
	_cache.erase(player)
	_own_cache.erase(player)   # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K17: own() sofort mit der neuen Bahn


## Erinnerung, Verzugswürfel und Lauschliste des Platzes neu (Erinnertes und Gehörtes vor jetzt zählt für ihn nicht mehr)
func reset(player: int) -> void:
	_reset[player] = _now_est()
	_u[player] = {}
	_detail[player] = {}
	_cache.erase(player)


func stats() -> Dictionary:
	var lag := 0
	for id in _raw.keys():
		if _remote.has(int((_raw[id] as Dictionary)["player"])):
			lag += 1
	var out := _st.duplicate()
	out["foes"] = _raw.size()
	out["heard"] = _heard.size()
	out["warnings"] = _warn.size()
	out["lag_foes"] = lag
	out["pings"] = _pings.size()
	out["seats"] = _order.size()
	out["police_mem"] = _police_mem.size()   # JAGD+LEBEN (2026-11-24), K3
	return out


# ==============================================================================
#  SIGNALE
# ==============================================================================

func _connect(obj: Variant, sig: String, method: String, argc: int) -> void:
	if obj == null or not (obj is Object) or not is_instance_valid(obj) or not (obj as Object).has_signal(sig):
		return
	var ok := false
	for s in (obj as Object).get_signal_list():
		if str(s.get("name", "")) == sig:
			ok = (s.get("args", []) as Array).size() == argc
			break
	if not ok:
		return
	var cb := Callable(self, method)
	if not (obj as Object).is_connected(sig, cb):
		(obj as Object).connect(sig, cb)
		_cons.append([weakref(obj), sig, cb])


## Schuss irgendwo: eigenes Team → Gangart der eigenen Salve; sonst Gehörtes (gerundet, ohne Täter)
func _on_shots(shooter, position: Vector3) -> void:
	var now := _now_est()
	if shooter != null and is_instance_valid(shooter) and Squads.team_of(shooter) == _team:
		_note_own_shot(shooter, now)
		return
	var r := maxf(_row_f(_fog_p, "hear_round_m", 5.0), 0.5)
	var q := Vector3(snappedf(position.x, r), snappedf(position.y, 1.0), snappedf(position.z, r))
	for i in range(_heard.size() - 1, maxi(_heard.size() - 6, -1), -1):
		var h: Dictionary = _heard[i]
		if (h["pos"] as Vector3).is_equal_approx(q) and now - int(h["t_ms"]) < HEARD_MERGE_MS:
			h["t_ms"] = now
			return
	_heard.append({"pos": q, "t_ms": now})
	while _heard.size() > HEARD_MAX:
		_heard.pop_front()


## Ping/Sweep (öffentlich): je Spieler der Meldung ein Kreis; das eigene Team setzt nur own_pinged_ms (UPLINK PING) bzw. own_swept_ms
## (Sweep) – PAKET BTS (2026-11-24)
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K16: je Kreis zusätzlich das Team; "player" bleibt nur intern (geht nie hinaus, wird nicht
## ausgewertet – pings() und _flood arbeiten auf Teamebene)
func _on_ping(d: Dictionary) -> void:
	var now := _now_est()
	var kind := str(d.get("kind", "ping"))
	var r := _ping_circle_m if kind == "ping" else SWEEP_R
	var pts: Variant = d.get("pts")
	if not (pts is Array):
		return
	# PAKET BTS (2026-11-24), Vertrag 2.4: Sweep-Fenster (die öffentliche Anzeige deckt alle auf; „s“ = Anzeigedauer)
	if kind == "sweep":
		_sweep_ms = now
		_sweep_show_ms = int(float(d.get("s", 1.5)) * 1000.0)
	for pt in pts:
		if not (pt is Array) or (pt as Array).size() < 3:
			continue
		var pl := int(pt[0])
		if Squads.team_of_player(pl) == _team:
			# PAKET BTS (2026-11-24), 2.4: eigene Lage – UPLINK PING bzw. Sweep (SD, LAST TWO, LAST AGENT) getrennt
			if kind == "ping":
				_own_ping_ms = now
			else:
				_own_swept_ms = now
			continue
		_pings.append({"player": pl, "team": Squads.team_of_player(pl), "pos": Vector3(float(pt[1]), 0.0, float(pt[2])), "r": r,
				"t_ms": now, "kind": kind})
	while _pings.size() > PING_MAX:
		_pings.pop_front()


## Todesmeldung je Spieler (MatchVersus.kill_feed_seat): die Kopie für EINEN Spieler dieses Teams, maskiert wie beim Menschen
func _on_kill_seat(player: int, d: Dictionary) -> void:
	if player != _fog_p:
		return
	var kd := d.duplicate()
	kd["t_ms"] = _now_est()   # E4a (2026-11-23), Vertrag E4 3.5: Alter der Meldung für fights() (Bot-Uhr beim Empfang)
	_kills.append(kd)
	_st["kills"] = int(_st["kills"]) + 1
	if bool(d.get("anon", false)):
		_st["masked_kills"] = int(_st["masked_kills"]) + 1
	while _kills.size() > KILLS_MAX:
		_kills.pop_front()


## Treffer auf einen Spieler-Agenten: eigenes Opfer einer fremden Seite → unter Beschuss; Treffer des eigenen Teams → Schätzung
func _on_hit(rec: Dictionary) -> void:
	var now := _now_est()
	var vid := int(rec.get("victim", 0))
	var sid := int(rec.get("shooter", 0))
	var sp := int(rec.get("sp", 0))
	var vp := int(rec.get("vp", 0))
	var st := Squads.team_of_player(sp) if sp > 0 else 0
	if Squads.team_of_player(vp) == _team:
		if st == _team:
			return   # Eigenbeschuss ist kein Feindfeuer
		var from := Vector3.INF
		if not bool(rec.get("anon", false)) and sid != 0 and _shooter_visible(sid):
			from = Vector3(float(rec.get("sx", 0.0)), float(rec.get("sy", 0.0)), float(rec.get("sz", 0.0)))
		# E4a (2026-11-23), Vertrag E4 3.5: Seite des Schützen nur, wenn er zu sehen war (Notwehr der Zielwahl U(s); anonym/verborgen 0)
		_fire[vid] = {"t_ms": now, "from": from, "team": st if from.is_finite() else 0}
		# JAGD+LEBEN (2026-11-24), K3: Schütze ohne Spielerseite (Polizei, Streife, Drohne), der sichtbar getroffen hat → Gedächtnis
		if st == 0 and sp <= 0 and from.is_finite():
			_note_police(sid, from, now)
	elif st == _team and sp > 0:
		_hits[vid] = float(_hits.get(vid, 0.0)) + maxf(float(rec.get("dmg", 0.0)), 0.0)
		_hit_by[sp] = now   # E4a (2026-11-23): Trefferbestätigung des eigenen Spielers (Probe first_hit_ms)


## Ist der Schütze dieses Treffers für das Team gerade zu sehen? Feind (Agent/Gefolge): Nebel; Figur ohne Spielerseite: ja
func _shooter_visible(sid: int) -> bool:
	var node: Object = NetIds.find(sid)
	if node == null or not is_instance_valid(node):
		return false
	var t := Squads.team_of(node)
	if t == 0:
		return true
	return foe_node(sid) != null


## LOCK (combat_rules.lock_changed): Ziel ein eigener Agent → Warnung mit Mündung (die LOCK-Linie sehen Menschen auch)
func _on_lock(shooter, target, on: bool, muzzle: Vector3) -> void:
	var now := _now_est()
	var sid := NetIds.of(shooter)
	if not on:
		for i in range(_warn.size() - 1, -1, -1):
			var w: Dictionary = _warn[i]
			if str(w["kind"]) == "lock" and (int(w["shooter"]) == sid or (sid == 0 and int(w["agent"]) == NetIds.of(target))):
				_warn.remove_at(i)
		return
	if target == null or not is_instance_valid(target) or Squads.team_of(target) != _team:
		return
	var tid := NetIds.of(target)
	for w in _warn:
		if str(w["kind"]) == "lock" and int(w["shooter"]) == sid and int(w["agent"]) == tid:
			w["from"] = muzzle
			w["until_ms"] = now + LOCK_KEEP_MS
			return
	_warn.append({"kind": "lock", "agent": tid, "shooter": sid, "from": muzzle, "at": Vector3.ZERO, "radius": 0.0,
			"since_ms": now, "until_ms": now + LOCK_KEEP_MS, "known": true})


## Rakete (combat_rules.warned, kind "missile"): Herkunft INF, außer ein sichtbarer Feind steht an der Mündung
func _on_warn(agent, kind: String, on: bool, seconds: float, from: Vector3) -> void:
	if kind != "missile" or not on or agent == null or not is_instance_valid(agent) or Squads.team_of(agent) != _team:
		return
	var now := _now_est()
	var src := Vector3.INF
	for a in Squads.hostile_agents(_fog_p):
		if not is_instance_valid(a) or bool(a.get("is_dead")):
			continue
		var ap: Vector3 = (a as Node3D).global_position
		if ap.distance_to(from) <= MISSILE_SHOOTER_M and foe_node(NetIds.of(a)) != null:
			src = from
			break
	_warn.append({"kind": "missile", "agent": NetIds.of(agent), "shooter": 0, "from": src, "at": Vector3.ZERO,
			"radius": MISSILE_R, "since_ms": now, "until_ms": now + int(maxf(seconds, 0.1) * 1000.0), "known": true})


## Granate geworfen / Ladung gelegt (combat.grenade_thrown): Granate mit sichtbarem bzw. eigenem Werfer ab dem Wurf, sonst nur die
## letzten grenade_late_s mit freier Sicht auf den Landepunkt; Ladung (Zünder ≥ 1 s) nur, wenn ihr Liegeplatz sichtbar ist
func _on_grenade(pos: Vector3, radius: float, fuse: float, thrower) -> void:
	var now := _now_est()
	var tpos := Vector3.INF
	if thrower != null and is_instance_valid(thrower) and thrower is Node3D:
		tpos = (thrower as Node3D).global_position
	var thrown := tpos.is_finite() and Vector2(tpos.x - pos.x, tpos.z - pos.z).length() > THROW_MIN_M and fuse < CHARGE_MIN_FUSE
	if not thrown and fuse < CHARGE_FUSE_MIN:
		return
	# gleiche Stelle schon gemeldet (Ladung meldet sich beim Aufsetzen noch einmal): auffrischen
	for w in _warn:
		var k := str(w["kind"])
		if (k == "grenade" or k == "charge") and (w["at"] as Vector3).distance_to(pos) < 1.0:
			w["until_ms"] = now + int(fuse * 1000.0)
			w["radius"] = radius
			return
	var known := false
	if thrower != null and is_instance_valid(thrower):
		var tt := Squads.team_of(thrower)
		if tt == _team:
			known = true
		elif tt != 0:
			known = foe_node(NetIds.of(thrower)) != null
		elif tpos.is_finite():
			known = _sees_point(tpos)   # Figur ohne Spielerseite (kein Nebel): sichtbar, wenn ein eigener Agent sie sieht
	var dir := Vector3.FORWARD
	var rng: Variant = _rng_of(_fog_p)
	if rng != null:
		var ang := TAU * float(rng.randf())
		dir = Vector3(cos(ang), 0.0, sin(ang))
	var w := {"kind": "grenade" if thrown else "charge", "agent": 0, "shooter": 0,
			"from": tpos if (known and tpos.is_finite()) else Vector3.INF, "at": pos, "radius": maxf(radius, 0.5),
			"since_ms": now, "until_ms": now + int(fuse * 1000.0), "flight_ms": int(fuse * 1000.0), "known": known,
			"dir": dir, "seen": 0, "check_ms": -100000}
	if not thrown and not known:
		w["known"] = _sees_point(pos)
		w["seen"] = 1 if bool(w["known"]) else 0
		w["check_ms"] = now
	_warn.append(w)


## Sicht einer nicht gesehenen Fläche (Landepunkt, Liegeplatz) lazy prüfen: einmal je WARN_RECHECK_MS
func _warn_seen(w: Dictionary, now: int) -> bool:
	if int(w.get("seen", 0)) == 1:
		return true
	if now - int(w.get("check_ms", -100000)) < WARN_RECHECK_MS:
		return false
	w["check_ms"] = now
	if _sees_point(w["at"]):
		w["seen"] = 1
		return true
	return false


## Sieht ein lebender eigener Agent den Punkt frei (≤ GRENADE_SEE_M, Sichtstrahl gegen Häuser, ohne Kegel)?
func _sees_point(p: Vector3) -> bool:
	var space := _space()
	for a in team_all():
		var ap: Vector3 = (a as Node3D).global_position
		if Vector2(ap.x - p.x, ap.z - p.z).length() > GRENADE_SEE_M:
			continue
		if Vision.sees_from(a, p, GRENADE_SEE_M, space):
			return true
	return false


## Eigener Schuss eines CPU-Platzes: Salvenbeginn nach Gangart zählen (aim_speed: < 0,5 stehen, < 3,3 gehen, sonst rennen)
func _note_own_shot(agent, now: int) -> void:
	var owner := int(agent.get("owner_player")) if agent.get("owner_player") != null else 0
	if not _seats.has(owner):
		return
	var id := NetIds.of(agent)
	var last := int(_shot_last.get(id, -100000))
	_shot_last[id] = now
	if now - last < SALVO_GAP_MS:
		return
	var sp := float(agent.aim_speed()) if agent.has_method("aim_speed") else 0.0
	var cls := _gait_class(sp)
	var g: Dictionary = _gait[owner]
	(g["all"] as Array)[cls] = int((g["all"] as Array)[cls]) + 1
	var gs: Variant = _gait_state.get(id)
	if gs != null and int(gs[0]) == cls and now - int(gs[1]) >= SETTLE_MS:
		(g["settled"] as Array)[cls] = int((g["settled"] as Array)[cls]) + 1
	if gs == null or int(gs[0]) != cls:
		_gait_state[id] = [cls, now]


static func _gait_class(speed: float) -> int:
	if speed < STAND_SPEED:
		return 0
	if speed < RUN_SPEED:
		return 1
	return 2


## Gangart der eigenen CPU-Agenten im Takt fortschreiben (für „settled“)
func _own_gait_tick(now: int) -> void:
	for p in _order:
		for a in own_agents(int(p)):
			var id := NetIds.of(a)
			var cls := _gait_class(float(a.aim_speed()) if a.has_method("aim_speed") else 0.0)
			var gs: Variant = _gait_state.get(id)
			if gs == null or int(gs[0]) != cls:
				_gait_state[id] = [cls, now]


# ==============================================================================
#  HILFEN
# ==============================================================================

func _mv() -> Variant:
	if _main == null or not is_instance_valid(_main):
		return null
	var mv: Variant = _main.get_node_or_null("MatchVersus")
	if mv == null or not (mv as Object).has_method("fog_hidden"):
		return null
	return mv


func _score_raw() -> Dictionary:
	var mv: Variant = _mv()
	if mv == null or not (mv as Object).has_method("score"):
		return {}
	var s: Variant = mv.call("score")
	return s if s is Dictionary else {}


## Geschätzte Bot-Uhr für Signale zwischen zwei Takten (Wanduhr seit dem letzten Takt, gedeckelt – in der Pause kommen keine Signale)
func _now_est() -> int:
	return _last_now + mini(maxi(Time.get_ticks_msec() - _last_wall, 0), 250)


func _row_of(player: int) -> Dictionary:
	var s: Variant = _seats.get(player)
	if s is Dictionary:
		var r: Variant = (s as Dictionary).get("row")
		if r is Dictionary:
			return r
	return {}


func _row_f(player: int, key: String, dflt: float) -> float:
	var v: Variant = _row_of(player).get(key)
	return float(v) if v != null else dflt


## VS PC 1.0 (E3) (2026-11-23), Integration: kleinste Reaktionszeit des Platzes (ms) für Gehörtes und Pings – max(react_floor_s, react_s)
func _react_min_ms(player: int) -> int:
	return int(1000.0 * maxf(_row_f(player, "react_floor_s", 0.35), _row_f(player, "react_s", 0.6)))


func _row_s(player: int, key: String, dflt: String) -> String:
	var v: Variant = _row_of(player).get(key)
	return str(v) if v != null else dflt


## Feste Ausführungswerte (MpTuning.BOT_FIXED) – einmal per load() gelesen (static var _fixed oben)
static func _fixed_f(key: String, dflt: float) -> float:
	if _fixed == null:
		_fixed = {}
		var mt: Variant = load(MP_TUNING_PATH)
		if mt is Script:
			var c: Variant = (mt as Script).get_script_constant_map().get("BOT_FIXED")
			if c is Dictionary:
				_fixed = c
	var v: Variant = (_fixed as Dictionary).get(key)
	return float(v) if v != null else dflt


func _rng_of(player: int) -> Variant:
	var s: Variant = _seats.get(player)
	if s is Dictionary:
		return (s as Dictionary).get("rng")
	return null


## Verzug eines Platzes für einen Feind (ms): 1000 × max(react_floor_s, react_s × (1 + u)) + lag_ms
func _delay(player: int, e: Dictionary) -> int:
	var rs := _row_f(player, "react_s", 0.6)
	var fl := _row_f(player, "react_floor_s", 0.35)
	var d := 1000.0 * maxf(fl, rs * (1.0 + _u_of(player, int(e["id"]))))
	return int(ceil(d)) + _lag_of(player, int(e["player"]))


## Verzugswürfel u je (Platz, Feind): einmal aus dem Würfel des Platzes, gleichverteilt in ±react_jitter (neu nach reset)
func _u_of(player: int, id: int) -> float:
	var tab: Variant = _u.get(player)
	if not (tab is Dictionary):
		tab = {}
		_u[player] = tab
	if (tab as Dictionary).has(id):
		return float((tab as Dictionary)[id])
	var j := _row_f(player, "react_jitter", 0.2)
	var rng: Variant = _rng_of(player)
	var x := 0.5
	if rng != null:
		x = float(rng.randf())
	else:
		# Ohne Würfel des Platzes (sollte nicht vorkommen): fest aus Platz und Id, nie eine globale Zufallszahl
		x = float(absi(hash([player, id, _team, "e3"])) % 100003) / 100002.0
	var u := (x * 2.0 - 1.0) * j
	(tab as Dictionary)[id] = u
	return u


## Netzausgleich: Agenten eines entfernten Menschen kommen net_comp_s später an (VS PC: nie)
func _lag_of(player: int, foe_player: int) -> int:
	if not _remote.has(foe_player):
		return 0
	return int(_row_f(player, "net_comp_s", 0.14) * 1000.0)


func _refresh_remote(now: int) -> void:
	_remote_ms = now
	_remote.clear()
	if _main == null or not is_instance_valid(_main) or not _main.has_method("net_session"):
		return
	var net: Variant = _main.call("net_session")
	if net == null or not is_instance_valid(net) or not (net as Object).has_method("remote_players"):
		return
	var got: Variant = net.call("remote_players")
	if got is Array:
		for p in got:
			_remote[int(p)] = true


func _max_memory_ms() -> int:
	var m := 5000
	for p in _order:
		m = maxi(m, int(_row_f(int(p), "memory_s", 15.0) * 1000.0))
	return m


func _any_possible() -> bool:
	for p in _order:
		var k := _row_s(int(p), "memory_kind", "neighbor")
		if k == "possible" or k == "intercept":
			return true
	return false


func _view_of(player: int) -> Vector3:
	var v: Variant = _view.get(player)
	if v is Vector3 and (v as Vector3).is_finite():
		return v
	return _center_of(own_agents(player))


func _center_of(agents: Array) -> Vector3:
	if agents.is_empty():
		return Vector3.INF
	var s := Vector3.ZERO
	for a in agents:
		s += (a as Node3D).global_position
	return s / float(agents.size())


func _in_lane(lane: Variant, pos: Vector3) -> bool:
	var c: Vector3 = lane[0]
	return Vector2(pos.x - c.x, pos.z - c.z).length() <= float(lane[1])


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K17: wie _in_lane, Radius um pad erweitert (waagerechter Abstand)
func _in_lane_pad(lane: Variant, pos: Vector3, pad: float) -> bool:
	var c: Vector3 = lane[0]
	return Vector2(pos.x - c.x, pos.z - c.z).length() <= float(lane[1]) + pad


## Punkt im Blick des Platzes (view_m + CIVIL_FAR_M um den Blickpunkt)? Sonst ist dort nichts bekannt.
func _known_spot(player: int, p: Vector3) -> bool:
	var vp := _view_of(player)
	if not vp.is_finite():
		return false
	return Vector2(p.x - vp.x, p.z - vp.z).length() <= _row_f(player, "view_m", 45.0) + CIVIL_FAR_M


func _civilian(q) -> bool:
	if q == null or not is_instance_valid(q) or not (q is Node3D) or bool(q.get("is_dead")):
		return false
	if q.get("persuaded_by") != null:
		return false   # Gefolge (eigenes wie fremdes) ist kein Zivilist; fremdes im Nebel zählt ohnehin nie
	return Config.CIVIL_ROLES.has(str(q.get("role")))


func _awake() -> Array:
	var crowd: Variant = _main.get("crowd") if _main != null and is_instance_valid(_main) else null
	if crowd == null or not is_instance_valid(crowd):
		return []
	var aw: Variant = crowd.get("awake")
	return aw if aw is Array else []


func _followers() -> Array:
	var fl: Variant = _main.get("followers") if _main != null and is_instance_valid(_main) else null
	if fl == null or not is_instance_valid(fl) or not (fl as Object).has_method("list"):
		return []
	var got: Variant = fl.call("list")
	return got if got is Array else []


func _props() -> Variant:
	var combat: Variant = _main.get("combat") if _main != null and is_instance_valid(_main) else null
	if combat == null or not is_instance_valid(combat):
		return null
	var destr: Variant = combat.get("destruction")
	if destr == null or not (destr is Object) or not is_instance_valid(destr):
		return null
	var props: Variant = destr.get("props")
	if props == null or not is_instance_valid(props) or not (props as Object).has_method("cover_near"):
		return null
	return props


func _space() -> PhysicsDirectSpaceState3D:
	if _main is Node3D and (_main as Node3D).get_world_3d() != null:
		return (_main as Node3D).get_world_3d().direct_space_state
	return null


## Lagen der lebenden Agenten des eigenen Teams (für exposed)
func _team_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for a in team_all():
		out.append((a as Node3D).global_position)
	return out


## Hat der Feind hohe Deckung zum nächsten eigenen Agenten? (S8 cover_protects; ohne Graph: Props ≤ 1,5 m)
func _covered(pos: Vector3, own_pts: PackedVector3Array) -> bool:
	if own_pts.is_empty():
		return true
	var q := own_pts[0]
	var best := INF
	for p in own_pts:
		var d := Vector2(p.x - pos.x, p.z - pos.z).length_squared()
		if d < best:
			best = d
			q = p
	if _graph != null and _graph.has_method("covers_near") and _graph.has_method("cover_protects"):
		_tmp.clear()
		_graph.call("covers_near", pos, COVER_REACH, q, _tmp)
		for c in _tmp:
			if bool(_graph.call("cover_protects", int(c), q)):
				return true
		return false
	var props: Variant = _props()
	if props == null:
		return false
	props.cover_near(pos, COVER_REACH, COVER_HEIGHT, _tmp)
	return not _tmp.is_empty()


func _place_of(pos: Vector3) -> int:
	if _graph == null:
		return -1
	if _graph.has_method("nearest_place"):
		return int(_graph.call("nearest_place", pos))
	if _graph.has_method("place_at"):
		return int(_graph.call("place_at", pos))
	return -1


func _node_pos(n: int) -> Vector3:
	if _graph == null or n < 0:
		return Vector3.INF
	var np: Variant = _graph.get("node_pos")
	if np is PackedVector3Array and n < (np as PackedVector3Array).size():
		return (np as PackedVector3Array)[n]
	return Vector3.INF


## Nachbarknoten eines Knotens (tac_graph.neighbors, sonst aus den Kantenlisten)
func _neighbors(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if _graph == null or n < 0:
		return out
	if _graph.has_method("neighbors"):
		var got: Variant = _graph.call("neighbors", n)
		if got is PackedInt32Array:
			return got
	var st: Variant = _graph.get("adj_start")
	var ae: Variant = _graph.get("adj_edge")
	var ea: Variant = _graph.get("edge_a")
	var eb: Variant = _graph.get("edge_b")
	if not (st is PackedInt32Array and ae is PackedInt32Array and ea is PackedInt32Array and eb is PackedInt32Array):
		return out
	var s: PackedInt32Array = st
	if n + 1 >= s.size():
		return out
	for k in range(s[n], s[n + 1]):
		var e := (ae as PackedInt32Array)[k]
		var a := (ea as PackedInt32Array)[e]
		out.append((eb as PackedInt32Array)[e] if a == n else a)
	return out


## Gedächtnis „neighbor“: der Nachbarort in Laufrichtung (steht der Feind, bleibt es der Ort)
func _next_place(place: int, vel: Vector3) -> int:
	if place < 0 or Vector2(vel.x, vel.z).length() < 1.0:
		return place
	var from := _node_pos(place)
	if not from.is_finite():
		return place
	var dir := Vector2(vel.x, vel.z).normalized()
	var best := place
	var best_dot := 0.3
	for nb in _neighbors(place):
		var p := _node_pos(nb)
		if not p.is_finite():
			continue
		var d := Vector2(p.x - from.x, p.z - from.z)
		if d.length_squared() < 0.01:
			continue
		var dot := d.normalized().dot(dir)
		if dot > best_dot:
			best_dot = dot
			best = nb
	return best


## LP-Bezug der Schätzung: Grundwert LP_REF – keine fremden Felder.
## E4a (2026-11-23), Integration (Gegenleser ehrlichkeit 5): nicht mehr die eigenen Höchst-LP – die trügen das EIGENE HANDICAP in die
## Schätzung fremder Agenten (ein Mensch schätzt fremde LP nicht nach seiner Gesundheit); fremde Mods kennt die CPU ohnehin nicht.
func _lp_ref(_player: int) -> float:
	return LP_REF


func _prune(now: int) -> void:
	while not _heard.is_empty() and now - int((_heard[0] as Dictionary)["t_ms"]) > HEARD_KEEP_MS:
		_heard.pop_front()
	while not _pings.is_empty() and now - int((_pings[0] as Dictionary)["t_ms"]) > PING_KEEP_MS:
		_pings.pop_front()
	for i in range(_warn.size() - 1, -1, -1):
		if now > int((_warn[i] as Dictionary)["until_ms"]):
			_warn.remove_at(i)


# ------------------------------------------------------------------------------
#  Möglichkeitsmenge: je Takt höchstens EIN Feindteam neu (jedes höchstens 1 Hz)
# ------------------------------------------------------------------------------

func _possible_step(now: int) -> void:
	var pick := 0
	var oldest := now
	for t in Squads.teams():
		var tt := int(t)
		if tt == _team:
			continue
		var at := int(_possible_ms.get(tt, -100000))
		if now - at >= POSSIBLE_MS and at < oldest:
			oldest = at
			pick = tt
	if pick == 0:
		return
	var t0 := Time.get_ticks_usec()
	_possible[pick] = _flood(pick, now)
	_possible_ms[pick] = now
	_st["flood"] = int(_st["flood"]) + 1
	_st["possible_us_max"] = maxi(int(_st["possible_us_max"]), Time.get_ticks_usec() - t0)


func _flood(foe_team: int, now: int) -> PackedFloat32Array:
	var field := PackedFloat32Array()
	var np: Variant = _graph.get("node_pos")
	if not (np is PackedVector3Array):
		return field
	var npos: PackedVector3Array = np
	var n := npos.size()
	if n == 0:
		return field
	field.resize(n)
	field.fill(0.0)
	# Zeittafel tac_graph.tt (tt_n × tt_n, dieselben Werte wie time_between – direkt gelesen, eine Suche je Paar wäre zu teuer)
	var tt: Variant = _graph.get("tt")
	var ttn_v: Variant = _graph.get("tt_n")
	var ttn := int(ttn_v) if ttn_v != null else n
	var has_tt := ttn > 0 and tt is PackedFloat32Array and (tt as PackedFloat32Array).size() == ttn * ttn
	var ttab: PackedFloat32Array = tt if has_tt else PackedFloat32Array()
	var seen := _seen_nodes(n)
	# Nur registrierte Information: Sichtungen erst nach dem Verzug des langsamsten lesenden Platzes mit Möglichkeitsmenge
	var reg := 0
	var circle := false
	var heading := false
	# VS PC 1.0 (E3) (2026-11-23), Integration: je lesendem Platz vorsichtig gefiltert (K7) – kürzestes Gedächtnis und letzter reset
	# der Plätze mit Möglichkeitsmenge
	var mem_ms := -1
	var reset_max := -1
	for p in _order:
		var k := _row_s(int(p), "memory_kind", "neighbor")
		if k != "possible" and k != "intercept":
			continue
		var mm := int(1000.0 * _row_f(int(p), "memory_s", 30.0))
		mem_ms = mm if mem_ms < 0 else mini(mem_ms, mm)
		reset_max = maxi(reset_max, int(_reset.get(int(p), -1)))
		reg = maxi(reg, int(ceil(1000.0 * _row_f(int(p), "react_s", 0.6) * (1.0 + _row_f(int(p), "react_jitter", 0.2)))) + 140)
		circle = circle or bool(_row_of(int(p)).get("ping_circle", false))
		heading = heading or bool(_row_of(int(p)).get("ping_heading", false))
	var seeds: Array = []          # {"pos", "t", "slack" (s Vorsprung: Kreisradius / Tempo), "dir" (Vector2)}
	for id in _raw.keys():
		var e: Dictionary = _raw[id]
		if int(e["team"]) != foe_team or bool(e["dead"]):
			continue
		var pos := Vector3.INF
		var t := -1
		if int(e["l_seen"]) >= 0 and now - int(e["l_since"]) >= reg:
			pos = e["l_pos"]
			t = int(e["l_seen"])
		elif int(e["p_seen"]) >= 0:
			pos = e["p_pos"]
			t = int(e["p_seen"])
		if t < 0 or t < reset_max or (mem_ms >= 0 and now - t > mem_ms):
			continue
		seeds.append({"pos": pos, "t": t, "slack": 0.5, "dir": Vector2.ZERO})
	if circle:
		_ping_seeds(seeds, foe_team, reset_max, heading)
	var used := 0
	var w := PackedFloat32Array()
	w.resize(n)
	for s in seeds:
		if used >= FLOOD_SEEDS:
			break
		var src_pos: Vector3 = s["pos"]
		var src := _place_of(src_pos)
		var reach_s := maxf(float(now - int(s["t"])) / 1000.0, 0.0) + float(s["slack"])
		var dir: Vector2 = s["dir"]
		if dir.length() > 1.0:
			dir = dir.normalized()
		else:
			dir = Vector2.ZERO
		var sum := 0.0
		for j in n:
			var tj := INF
			if has_tt and src >= 0 and src < ttn and j < ttn:
				tj = ttab[src * ttn + j]
			else:
				var q := npos[j]
				tj = Vector2(q.x - src_pos.x, q.z - src_pos.z).length() / FLOOD_SPEED
			if tj > reach_s or seen[j] != 0:
				w[j] = 0.0
				continue
			var wj := 1.0
			if dir != Vector2.ZERO:
				var q2 := npos[j]
				wj = 1.5 if Vector2(q2.x - src_pos.x, q2.z - src_pos.z).dot(dir) > 0.0 else 0.75
			w[j] = wj
			sum += wj
		if sum <= 0.0:
			continue
		for j in n:
			if w[j] > 0.0:
				field[j] += w[j] / sum
		used += 1
	return field


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K16: Ping-Kreise auf TEAMEBENE in die Saat der Möglichkeitsmenge (ersetzt per_player und die
## Kopplung über den Besitzer der Pings – die Oberfläche zeigt Pingkreise ohne Platz). Ein Ping-Ereignis des Feindteams = alle seine
## Kreise mit gleicher t_ms (eine Meldung); ev_last = jüngstes Ereignis, ev_prev = voriges.
##   - Jede Sichtung, die älter als ev_last ist, geht auf den nächsten Kreis von ev_last, wenn sie ihn bis zum Ping erreichen konnte
##     (waagerechter Abstand ≤ r + FLOOD_SPEED · Δt): Lage, Zeit, Vorsprung r / FLOOD_SPEED und Laufrichtung dieses Kreises.
##   - Fehlende = öffentliche Lebende des Teams (Wertung je TEAM, alive_of) − Saat des Teams; reihum auf die Kreise von ev_last.
##   - Laufrichtung (ping_heading) je Kreis: vom nächsten Kreis in ev_prev her.
## Bei einem Platz je Team (1v1, FFA) wie bisher.
func _ping_seeds(seeds: Array, foe_team: int, reset_max: int, heading: bool) -> void:
	var ev_last: Array = []
	var ev_prev: Array = []
	var ev_t := -1
	for g in _pings:
		var gd: Dictionary = g
		var gt := int(gd["t_ms"])
		if int(gd.get("team", 0)) != foe_team or gt < reset_max:
			continue
		if gt != ev_t:
			ev_prev = ev_last
			ev_last = []
			ev_t = gt
		ev_last.append(gd)
	if ev_last.is_empty():
		return
	var dirs: Array = []
	for c in ev_last:
		var dir := Vector2.ZERO
		if heading and not ev_prev.is_empty():
			var b: Vector3 = (c as Dictionary)["pos"]
			var a: Vector3 = (ev_prev[_nearest_circle(ev_prev, b)] as Dictionary)["pos"]
			dir = Vector2(b.x - a.x, b.z - a.z)
		dirs.append(dir)
	for s in seeds:
		var st := int(s["t"])
		if st >= ev_t:
			continue
		var sp: Vector3 = s["pos"]
		var k := _nearest_circle(ev_last, sp)
		var cd: Dictionary = ev_last[k]
		var cp: Vector3 = cd["pos"]
		var r := float(cd["r"])
		if Vector2(cp.x - sp.x, cp.z - sp.z).length() > r + FLOOD_SPEED * float(ev_t - st) / 1000.0:
			continue
		s["pos"] = cp
		s["t"] = ev_t
		s["slack"] = r / FLOOD_SPEED
		s["dir"] = dirs[k]
	var missing := maxi(alive_of(foe_team) - seeds.size(), 0)
	for i in missing:
		var k2 := i % ev_last.size()
		var cd2: Dictionary = ev_last[k2]
		seeds.append({"pos": cd2["pos"], "t": ev_t, "slack": float(cd2["r"]) / FLOOD_SPEED, "dir": dirs[k2]})


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K16: Index des Kreises mit der kleinsten waagerechten Entfernung zu p (circles nicht leer)
func _nearest_circle(circles: Array, p: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in circles.size():
		var q: Vector3 = (circles[i] as Dictionary)["pos"]
		var d := Vector2(q.x - p.x, q.z - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


## Knoten, die die eigenen Agenten gerade frei sehen (S7 visible_from ihrer Orte) – dort ist niemand, sonst sähe ihn das Team
func _seen_nodes(n: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	out.fill(0)
	if _graph == null or not _graph.has_method("visible_from"):
		return out
	var done := {}
	for a in team_all():
		var pl := _place_of((a as Node3D).global_position)
		if pl < 0 or pl >= n or done.has(pl):
			continue
		done[pl] = true
		out[pl] = 1
		var vis: Variant = _graph.call("visible_from", pl)
		if vis is PackedInt32Array:
			for j in (vis as PackedInt32Array):
				if j >= 0 and j < n:
					out[j] = 1
	return out
