extends RefCounted
## squad_drills.gd – GEFECHTSTEIL des Truppführers (je Computerplatz). VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad
## e3/VERTRAG.md 8.2–8.4 (Gefechtsregeln, Stadtregeln), KONZEPT mp_ki 4.1/4.6/5.2/5.4. Der Truppführer (squad_lead.gd) legt es per
## load() an und ruft setup(lead); kein class_name, nur load().
##
## Liest NUR, was der Truppführer gelesen hat (lead.own_list = sense.own, lead.foe_list = sense.foes_for des Platzes) und die
## Sinne des Platzes (warnings, under_fire, city, civilians_near*, cover_near, footprints_near) – nie einen Feindknoten, nie fremde
## LP. Befehle nur über lead.req (→ hand.request). Zufall nur lead.roll() (RandomNumberGenerator des Platzes).
##
## Inhalt: Ausweichen (Z. 6) · sichtbare Reaktion G13 (drehen, bremsen, ziehen) · FOCUS (Z. 16) · Stand-Disziplin
## je Salve (Z. 15) · Kopfhöhe (Z. 21) · Deckung (Z. 20) · ADVANCE-Sprung · Medikit (Z. 24) · Stadtregeln (Z. 27, 8.4) ·
## Fehlerkatalog 5.4 mit Budget und Lernen (Z. 28). Kein künstliches Danebenschießen – die Streuung macht das Spiel.
##
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), scratchpad e3n/NACHARBEIT.md K1/K2/K4/K5/K11/K18: Feuertor je Agent (Waffenreichweite und
## eigene Linie wie der Versus-Nebel statt S7-Ortstafel), Linie suchen für Agenten ohne Linie bzw. Reichweite, ein Ausweichziel,
## Stand-Disziplin nach dem echten Tempo, Überwachen im Wechsel beim ADVANCE, GET TO COVER erst bei einem neuen Treffer, Messfelder.

const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Config = preload("res://scripts/config.gd")
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K1: dieselbe Sehregel wie der Versus-Nebel (Auge 1,6 m → Ziel + 1,0 m gegen LAYER_BUILDINGS)
const Vision = preload("res://scripts/characters/vision.gd")
const BOT_AIM_PATH := "res://scripts/ai/bot_aim.gd"

const GAIT_STAND := 0
const GAIT_WALK := 1
const GAIT_RUN := 2
const SIGHT_M := 40.0                # Obergrenze der Feuerprüfung (min mit Waffenreichweite) – Nacharbeit (2026-11-23), K1/K2
const COVER_AT_M := 1.2              # in hoher Deckung: so nah an einem Deckungsplatz bzw. Objekt
const COVER_SEEK_M := 16.0           # GET TO COVER: Suchradius
const LOCAL_REACH := 8.0             # örtliche Deckung (Objekte, Hausecken) wie die NPCs (npc_tactics COVER_REACH)
const HIDE_GAP := 0.55               # hinter der Kante (npc_tactics COVER_HIDE_GAP)
const VALUE_CANDIDATES := 6          # Stellungswert: höchstens so viele Kandidaten (KONZEPT 3.3)
const VALUE_RAYS := 4                # … höchstens so viele Bestätigungsstrahlen gegen LAYER_BUILDINGS
const EYE_Y := 1.6
const CHEST_Y := 1.2
const DODGE_SIDE_MIN := 4.0          # Ausweichen quer zur Linie (Vertrag 8.2 Punkt 1)
const DODGE_SIDE_MAX := 6.0
const DODGE_OUT_M := 2.0             # … bzw. aus dem Radius + 2 m
const LOST_MS := 3000                # Gefecht vorbei: so lange kein sichtbarer, reagierter Feind
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K5: GET TO COVER nur bei einem NEUEN Treffer; die Springer feuern höchstens so lange nicht
# (Ende früher bei Ankunft), alle anderen feuern weiter bis max_attackers
const COVER_PHASE_MS := 1500         # war 3000 (sperrte bei jeder Sichtung alle bis auf einen Schützen)
const COVER_AGAIN_MS := 6000         # GET TO COVER frühestens wieder nach so langer Zeit
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K2/K4: Stand-Disziplin nach dem echten Tempo, Linie suchen
const RUN_SPEED := 3.3               # schneller = rennt: kein Stehschuss im Lauf
const SEEK_KEEP := 0.7               # außer Reichweite: heran bis auf diesen Anteil der Reichweite
const SEEK_MIN_HOP := 4.0            # … mindestens so weit
const SEEK_COVER_M := 6.0            # … Deckung statt Sprungpunkt, wenn so nah am Sprungpunkt
const SEEK_SIDE_M := 5.0             # in Reichweite ohne Linie: so weit seitlich
const SEEK_GAP_MS := 1500            # Abstand der Suchsprünge (gemeinsam mit ADVANCE über _adv_ms)
const SEEK_RAYS := 4                 # Linie suchen: höchstens so viele Strahlen je Suche
const KIT_STAGGER_MS := 3000         # medikit_stagger: nie zwei Agenten binnen 3 s
const KIT_CALM_MS := 2000            # medikit_cover: sonst ohne Beschuss seit 2 s
const KIT_AGAIN_MS := 3500           # derselbe Agent frühestens wieder
const KIT_GAIN := 40.0               # ein Medikit heilt 40 LP (nach dem Gefecht: wer so viel fehlt)
const AFTER_FIGHT_MS := 10000        # „nach jedem Gefecht“ (HARD+): Deckung + Medikit
const UNDER_FIRE_MS := 1000          # cover_share: unter Beschuss, wenn der letzte Treffer so jung ist
const OVERCONFIDENT_MS := 10000      # Übermut: so lange allein nach
const CITY_EPISODE_MS := 10000       # Stadtregel: Würfel je Entscheid, neu nach Lagewechsel bzw. so lange
const PUBLIC_MIN := 0.3              # belebt (sense.city.public)
# E4a (2026-11-23), Vertrag E4 2 (1b)/(2a)/(3)/3.5/5.5
const WALK_SPEED := 3.0              # gehender langer Schritt: Ankunftsschätzung (walk-run-click 3,0 m/s)
const RUN_SPEED_STEP := 6.0          # rennender langer Schritt (6,0 m/s)
const STEP_REACT_MS := 300           # … plus so viel bis zum Loslaufen
const STEP_WAIT_MS := 800            # ab der 2. Salve eines Kontakts wartet sie höchstens so lange auf den Schritt-Token
const NEAR_FOE_M := 12.0             # Feind so nah: wird bekämpft, auch wenn er nicht zur Zielseite gehört (3.5)
const SELFDEF_MS := 10000            # Notwehr: Seite traf meinen Trupp in so langer Zeit
# JAGD+LEBEN (2026-11-24), K3 (STAR PLAZA FFA4: 7 von 9 Agententoden durch Polizei/Stadt) – ehrlich: nur die eigene Fahndungsanzeige,
# selbst gesehene Polizei (sense.city.police) und Treffer, deren Schütze zu sehen war (sense.under_fire, Team 0 = Stadt)
const COP_WITNESS_M := 20.0          # Polizei so nah an einem eigenen Agenten bzw. am Ziel = Zeuge des ersten Schusses (Zeugen 16 m + Rand)
const COP_HOLD_MS := 8000            # … so lange je Gefecht höchstens nicht zuerst schießen (ohne Not)
const COP_AWAY_M := 10.0             # … dabei so weit von der Polizei weg (Deckung zum Feind bevorzugt)
const COP_AWAY_GAP_MS := 2500        # … höchstens ein solcher Schritt je so viel
const CITY_FIRE_MS := 4000           # Notwehr gegen Stadt: so lange nach dem letzten sichtbaren Stadt-Treffer
const CITY_STAND_MS := 12000         # … höchstens so lange am Stück stehen und zurückschießen, danach weg (Polizeisicht meiden)
const EVADE_NEAR_M := 25.0           # GESUCHT: Polizei so nah in Sicht → aus der Sicht gehen
const EVADE_M := 14.0                # … so weit weg (Deckung gegen die Polizei bevorzugt)
const EVADE_GAP_MS := 3000           # … ein Ausweichzug läuft so lange (Auftrag ruht), dann neu prüfen
const ERR_TEXT := {"impatience": "RUSHED IN ALONE", "tunnel": "TUNNEL VISION", "open": "STOOD IN THE OPEN",
		"pingchase": "CHASED THE PING", "overconfident": "CHASED ALONE AFTER A KILL", "city": "IGNORED THE CITY"}

var lead = null
var _aim_s = null

# --- Gefecht ---
var in_fight := false
var fight_start := 0
var last_seen_ms := -100000
var focus_id := 0
var focus_pos := Vector3.INF
var _contact := {}                   # Feind-Id → true (sichtbar und reagiert im vorigen think)
var _first_id := 0
var _tunnel := false
var _retarget_ms := 0
var _ttk_from := {}                  # Feind-Id → Bot-Uhr der ersten Salve
var _group: Array = []               # eigene Agenten am Abzug
var _no_line: Array = []             # Nacharbeit (2026-11-23), K1/K2: eigene Knoten ohne Reichweite bzw. Linie (je _fire_group neu)
var _cover_until := 0
var _cover_queue: Array = []         # [Knoten, Lage] – ab HARD einzeln, je 1 Token
var _cover_movers: Array = []        # Nacharbeit (2026-11-23), K5: Springer der Deckungsphase (feuern bis _cover_until nicht)
var _cover_plan_ms := -100000        # … letzte GET-TO-COVER-Planung (COVER_AGAIN_MS)
var _cover_hit_ms := -100000         # … jüngster schon bewerteter Treffer
var _cover_sent_ms := -100000        # … letzter angenommener Deckungssprung
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), Integration (Gegenleser 1/3): Reaktionsverzug auf eigene Treffer, Loslaufen beobachtet
var _cover_pend_ms := -100000        # … erster noch offener Treffer (geplant wird erst react_ms danach)
var _cover_moved := false            # … nach dem letzten angenommenen Sprung lief ein Springer los (erst dann Phasenende bei Ankunft)
var _spot_prot := false              # cover_spot: der gewählte Platz schützt gegen die Bedrohung
var _fight_fired := false            # K18: in diesem Gefecht schon ein angenommener fire-Befehl
var _phase := 0                      # 0 bereit · 1 wartet auf Stillstand · 2 Salve · 3 Pause
var _phase_ms := 0
var _burst_end := 0
var _settle_until := 0
var _adv_ms := -100000
var _hold_first_until := 0
var _civil_ms := -100000
var _civil_ok := true
var _alive_n := -1
# --- Fehlerkatalog ---
var _fight_err := ""
var _err_budget := 1.0
var _err_avoid := {}                 # Fehlerart → bis Bot-Uhr (−1 = Partieende)
var _mistakes: Array = []
var _over_until := 0
# --- Ausweichen ---
var _warn_seen := {}
var _warn_due: Array = []
var dodges := 0
var warns := 0
# --- Medikit ---
var _kit_ms := -100000
var _kit_agent := {}                 # Agenten-Id → Bot-Uhr
var _hit_ms := {}                    # Agenten-Id → letzter Treffer (Bot-Uhr)
# --- Stadt ---
var _city_key := ""
var _city_ms := -100000
var _city_obey := true
var _hide_roll := false
# JAGD+LEBEN (2026-11-24), K3: Polizei/Stadt
var _cop_hold_until := 0             # nicht zuerst schießen bei Polizei-Zeugen bis (je Gefecht, 0 = noch nicht gesetzt)
var _cop_away_ms := -100000          # letzter Schritt weg von der Polizei
var _cop_held := false               # in diesem Gefecht schon gehalten (Zähler je Gefecht)
var _cityfire_since := -1            # Notwehr gegen Stadt läuft seit (Bot-Uhr, −1 = keine)
var _cityfire_block := 0             # … nach CITY_STAND_MS am Stück bis dahin keine neue (weg aus der Polizeisicht)
var _evade_until := 0                # Ausweichzug (Polizeisicht meiden) läuft bis
var cop_holds := 0                   # Messung: Gefechte mit „nicht zuerst schießen“ wegen Polizei-Zeugen
var cop_away := 0                    # … angenommene Schritte weg von der Polizei
var city_defends := 0                # … Notwehr-Episoden gegen Polizei/Stadt
var city_breaks := 0                 # … davon nach CITY_STAND_MS abgebrochen
var evades := 0                      # … angenommene Ausweichzüge als GESUCHT
# --- Messung ---
var shooters := PackedInt32Array()   # Agenten am Abzug je neuem Ziel (shooters_on_target)
var ttk := PackedFloat32Array()      # Fokus: erste Salve → Abschuss (s)
var kit_lp := PackedFloat32Array()   # LP beim Medikit
var fire_s := 0.0                    # Zeit unter Beschuss (Agent-Sekunden)
var cover_s := 0.0                   # … davon in hoher Deckung
var bursts := 0
var gaits := PackedInt32Array([0, 0, 0])
# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: Diagnose des Feuertors
var empty_groups := 0                # Prüfungen ohne Gruppe am Abzug (auch nach dem Ausweichziel)
var no_range := 0                    # Agenten außer Waffenreichweite (je Prüfung)
var no_sight := 0                    # Agenten in Reichweite ohne eigene Linie (je Prüfung)
var seek_moves := 0                  # angenommene Suchsprünge (Linie bzw. Reichweite suchen)
var cover_plans := 0                 # GET-TO-COVER-Aufträge (nur bei neuem Treffer)
var first_fire_s := PackedFloat32Array()   # je Gefecht: Sekunden vom Gefechtsbeginn bis zum ersten angenommenen fire-Befehl
# E4a (2026-11-23), Vertrag E4 2 (1b)/(2a)/(3)
var _friend_ms := -100000            # letzter Seitenschritt aus der Linie eines Teamagenten (friend_step_gap_s)
var friend_steps := 0
var _step_until := 0                 # langer Schritt läuft bis (Ankunftsschätzung): Salven zählen gehend ohne neuen Token
var _step_due := 0                   # Salve wartet seit … auf den Schritt-Token (≤ STEP_WAIT_MS)
var long_steps := 0
var _pend_gait := GAIT_STAND         # gezogene Gangart der wartenden Salve
var step_waits := 0
var _kit_wait := {}                  # Agenten-Id -> Bot-Uhr: wartet an der Schwelle auf Deckung (≤ kit_cover_wait_s)
var kit_now := 0                     # Medikits sofort (Notfall bzw. keine hohe Deckung ≤ 8 m)
var off_target := 0                  # sichtbare Feinde außerhalb der Zielseite übergangen (FFA)
var _buf: Array = []
var _buf2: Array = []


func setup(p_lead) -> void:
	lead = p_lead
	_aim_s = load(BOT_AIM_PATH)


func on_level() -> void:
	_err_budget = minf(_err_budget, 1.0)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K11: der Stufenwechsel leert die Fehlerliste (BOT REPORT nur mit der gespielten Stufe)
	_mistakes.clear()


## Prüfstand (debug_reset): Gefecht, Ziel, Ausweichliste, Fehlerbudget. Messwerte und Fehlerliste bleiben.
func reset() -> void:
	stop_fire()
	in_fight = false
	_contact.clear()
	focus_id = 0
	focus_pos = Vector3.INF
	_first_id = 0
	_tunnel = false
	_fight_err = ""
	_err_budget = 1.0
	_err_avoid.clear()
	_warn_seen.clear()
	_warn_due.clear()
	_cover_queue.clear()
	_cover_until = 0
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K1/K5: Feuertor- und Deckungsphase zurück
	_cover_movers.clear()
	_no_line.clear()
	_cover_plan_ms = -100000
	_cover_hit_ms = -100000
	_cover_sent_ms = -100000
	_cover_pend_ms = -100000   # Nacharbeit (2026-11-23), Integration
	_cover_moved = false
	_over_until = 0
	last_seen_ms = -100000
	# JAGD+LEBEN (2026-11-24), K3: Polizei/Stadt zurück (Prüfstand)
	_cop_hold_until = 0
	_cop_away_ms = -100000
	_cop_held = false
	_cityfire_since = -1
	_cityfire_block = 0
	_evade_until = 0


func stop_fire() -> void:
	if _phase == 2 and lead != null:
		lead.req({"kind": "release", "agents": _group, "prio": 1, "why": "stop"})
	_phase = 0


## Jedes Bild (über lead.frame): Salve nach burst_s beenden (release ist frei)
func frame(now_ms: int) -> void:
	if _phase == 2 and now_ms >= _burst_end:
		lead.req({"kind": "release", "agents": _group, "prio": 1, "why": "burst"})
		_phase = 3
		_phase_ms = now_ms


# ==============================================================================
#  1. AUSWEICHEN (Z. 6): neue Warnung → einmal je Warnung mit dodge_p → nach Verzug quer zur Linie bzw. aus dem Radius, rennend
# ==============================================================================

func dodge(now_ms: int) -> bool:
	var row: Dictionary = lead.row
	for a in lead.own_list:
		var ws: Array = _arr(lead.sense, "warnings", [a.get("node")])
		for w in ws:
			if not (w is Dictionary):
				continue
			var wd: Dictionary = w
			var key := "%s:%d:%d" % [str(wd.get("kind", "")), int(wd.get("since_ms", 0)), int(a.get("id", 0))]
			if _warn_seen.has(key):
				continue
			_warn_seen[key] = int(wd.get("until_ms", now_ms + 5000))
			warns += 1
			if lead.roll() >= float(row.get("dodge_p", 0.6)):
				continue
			# Verzug wie jede Entscheidung: max(react_floor_s, react_s × (1 + u)), u in ±react_jitter
			var j := float(row.get("react_jitter", 0.2))
			var u: float = (float(lead.roll()) * 2.0 - 1.0) * j
			var delay := 1000.0 * maxf(float(row.get("react_floor_s", 0.35)), float(row.get("react_s", 0.6)) * (1.0 + u))
			_warn_due.append({"due": int(wd.get("since_ms", now_ms)) + int(delay), "until": int(wd.get("until_ms", now_ms + 5000)),
				"id": int(a.get("id", 0)), "w": wd})
	if _warn_seen.size() > 48:
		for k in _warn_seen.keys():
			if int(_warn_seen[k]) < now_ms - 5000:
				_warn_seen.erase(k)
	var i := 0
	while i < _warn_due.size():
		var due: Dictionary = _warn_due[i]
		if now_ms >= int(due["until"]):
			_warn_due.remove_at(i)
			continue
		if now_ms < int(due["due"]) or not lead.can_move():
			i += 1
			continue
		_warn_due.remove_at(i)
		if _dodge_now(due):
			dodges += 1
			return true
	return false


func _dodge_now(due: Dictionary) -> bool:
	var w: Dictionary = due["w"]
	var me: Dictionary = _own_by_id(int(due["id"]))
	if me.is_empty():
		return false
	var ap: Vector3 = me.get("pos", Vector3.INF)
	var kind := str(w.get("kind", ""))
	var at: Vector3 = w.get("at", Vector3.INF)
	var from: Vector3 = w.get("from", Vector3.INF)
	var agents: Array = [me.get("node")]
	var p := Vector3.INF
	if (kind == "grenade" or kind == "charge") and at.is_finite():
		var r := float(w.get("radius", 4.0))
		var away := Vector3(ap.x - at.x, 0.0, ap.z - at.z)
		if away.length() < 0.3:
			away = Vector3(lead.roll() - 0.5, 0.0, lead.roll() - 0.5)
		p = at + away.normalized() * (r + DODGE_OUT_M + 0.5)
		# alle bedrohten Agenten des Platzes zugleich (ein MOVE)
		agents = []
		for a in lead.own_list:
			if _flat(a.get("pos", Vector3.INF), at) <= r + 1.0:
				agents.append(a.get("node"))
		if agents.is_empty():
			return false
	else:
		var src := from if from.is_finite() else at
		var line := Vector3(ap.x - src.x, 0.0, ap.z - src.z) if src.is_finite() else Vector3.ZERO
		if line.length() < 0.3:
			line = Vector3(1.0, 0.0, 0.0)
		line = line.normalized()
		var side := Vector3(-line.z, 0.0, line.x) * (1.0 if lead.roll() < 0.5 else -1.0)
		p = ap + side * lerpf(DODGE_SIDE_MIN, DODGE_SIDE_MAX, lead.roll())
	p = lead.clamp_lane(p)
	return lead.req({"kind": "move", "agents": agents, "point": p, "run": true, "prio": 0, "at": p, "why": "dodge"})


# ==============================================================================
#  2. KONTAKT (G13) UND FOCUS
# ==============================================================================

## foes = lead.foe_list. true = Gefecht läuft (Auftrag ruht). Kontakt neu NUR mit visible in foes_for UND hand.reacted.
func contact(now_ms: int, foes: Array) -> bool:
	var vis: Array = []
	for f in foes:
		if bool(f.get("visible", false)) and not bool(f.get("dead", false)) and bool(lead.hand.reacted(f, now_ms)):
			vis.append(f)
	vis = _relevant(vis, now_ms)   # E4a (2026-11-23), Vertrag E4 3.5: Fokus nur auf die Zielseite, außer Notwehr und Feind ≤ 12 m
	_check_kill(now_ms, foes)
	_check_losses(now_ms)
	if vis.is_empty():
		_contact.clear()
		if in_fight and now_ms - last_seen_ms >= LOST_MS:
			_end_fight(now_ms)
		return in_fight and now_ms - last_seen_ms < LOST_MS
	var fresh := false
	var seen := {}
	for f in vis:
		var id := int(f.get("id", 0))
		seen[id] = true
		if not _contact.has(id):
			fresh = true
	_contact = seen
	if not in_fight:
		_begin_fight(now_ms)
	else:
		_accrue(now_ms)
	last_seen_ms = now_ms
	if fresh:
		_react(now_ms, vis)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K5: Deckung erst unter Feuer (neuer Treffer), dann Phasenende bei Ankunft
	_cover_check(now_ms)
	# Nacharbeit (2026-11-23), Integration (Gegenleser 3): die Hand reiht den Sprung nur ein (bis 800 ms hinter Feuer/Token) – früher
	# endet die Phase erst nach BEOBACHTETEM Loslaufen und erneutem Stillstand, sonst gilt _cover_until
	var cover_v: float = lead.fx("stop_speed")
	if now_ms < _cover_until and not lead.all_slow(_cover_movers, cover_v):
		_cover_moved = true
	if now_ms < _cover_until and _cover_queue.is_empty() and _cover_moved and now_ms - _cover_sent_ms >= 300 \
			and lead.all_slow(_cover_movers, cover_v):
		_cover_until = now_ms
	_cover_step(now_ms)
	_fire_step(now_ms, vis)
	return true


func _begin_fight(now_ms: int) -> void:
	in_fight = true
	fight_start = now_ms
	last_seen_ms = now_ms
	_fight_err = ""
	_tunnel = false
	_first_id = 0
	_hold_first_until = 0
	_cop_hold_until = 0    # JAGD+LEBEN (2026-11-24), K3: Polizei-Zeugen je Gefecht neu
	_cop_held = false
	_civil_ms = -100000
	_fight_fired = false   # Nacharbeit (2026-11-23), K18: first_fire_s je Gefecht
	_step_due = 0          # E4a (2026-11-23), 2 (3): erste Salve des Kontakts ohne Warten
	# Entscheidungspunkt Kontaktbeginn: Tunnelblick (bleibt aufs erste Ziel)
	_tunnel = try_error("tunnel", now_ms)


func _end_fight(now_ms: int) -> void:
	_accrue(now_ms)
	in_fight = false
	focus_id = 0
	_cover_queue.clear()
	_cover_until = 0
	_cover_movers.clear()   # Nacharbeit (2026-11-23), K5
	if _phase == 2:
		stop_fire()
	# HARD+: nach jedem Gefecht sofort Deckung (Medikit siehe medikit)
	if lead.is_level("hard") and not in_cover(lead.center) and lead.can_move():
		var spot := cover_spot(lead.center, focus_pos if focus_pos.is_finite() else lead.threat_guess(), "nearest", [])
		if spot.is_finite() and _flat(spot, lead.center) <= COVER_SEEK_M:
			lead.req({"kind": "move", "point": spot, "run": true, "prio": 2, "why": "after fight"})


## Fehlerbudget: 1 je error_every_s Kontaktzeit (Z. 28)
func _accrue(now_ms: int) -> void:
	var every := float(lead.row.get("error_every_s", 60.0))
	if every <= 0.0:
		return
	_err_budget = minf(1.0, _err_budget + float(now_ms - last_seen_ms) / 1000.0 / every)


## E4a (2026-11-23), Vertrag E4 3.5: im FFA trägt die Rolle die Zielseite (target_team, Kommandant). Bekämpft werden nur Feinde dieser
## Seite – AUSSER Notwehr (die Seite traf meinen Trupp in den letzten 10 s, Schütze war zu sehen: sense.under_fire.team) und Feinde
## ≤ 12 m. Ohne Zielseite (2 Seiten, oder die Seite will gerade niemanden angreifen) gelten alle wie bisher bzw. nur die Ausnahmen.
func _relevant(vis: Array, now_ms: int) -> Array:
	var tt := int(lead.role.get("target_team", -1)) if lead.role.get("target_team", -1) is int else -1
	if tt < 0 or vis.is_empty():
		return vis
	var mine: Array = lead.selfdef_teams(now_ms, SELFDEF_MS)
	var out: Array = []
	for f in vis:
		var t := int(f.get("team", 0))
		if t == tt or mine.has(t) or _near_own(f.get("pos", Vector3.INF), NEAR_FOE_M):
			out.append(f)
		else:
			off_target += 1
	return out


func _near_own(p: Vector3, r: float) -> bool:
	for a in lead.own_list:
		if _flat(a.get("pos", Vector3.INF), p) <= r:
			return true
	return false


## Sichtbare Reaktion G13 nach dem ehrlichen Verzug: drehen (aim, frei), Kolonne bremst (stop), Waffen ziehen.
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K5: GET TO COVER hängt nicht mehr an der Sichtung, sondern an einem neuen Treffer
## (_cover_check) – Grundsatz der Nutzer „Sicht und Reichweite → zuerst schießen, Deckung bei Treffer“.
func _react(now_ms: int, vis: Array) -> void:
	var tgt := _focus(now_ms, vis)
	if tgt.is_empty():
		return
	var fp: Vector3 = tgt.get("pos", Vector3.INF)
	var fid := int(tgt.get("id", 0))
	lead.req({"kind": "aim", "foe": fid, "last_pos": fp, "head": 1.2, "prio": 1, "at": fp, "why": "react"})
	# Nacharbeit (2026-11-23), K5: die Springer einer laufenden Deckungsphase bremsen nicht mit (ohne Phase = ganze Gruppe wie bisher)
	var brake: Array = []
	for nd in lead.nodes_list:
		if not _busy(nd):
			brake.append(nd)
	if not brake.is_empty() and lead.mean_speed(brake) >= lead.fx("stop_speed") and lead.can_move() and not lead.retreating():
		lead.req({"kind": "stop", "agents": brake, "prio": 1, "why": "react"})
	# E4a (2026-11-23), Vertrag E4 5.5: die Stadtregel geht vor – in der Öffentlichkeit erst ziehen, wenn der Feind ≤ draw_ahead_m ist
	if not lead.all_drawn() and (lead.public_now < lead.fx("public_hide") or _flat(lead.center, fp) <= lead.fx("draw_ahead_m")):
		lead.req({"kind": "draw", "prio": 1, "why": "react"})


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K5: GET TO COVER nur bei einem NEUEN Treffer (jünger als UNDER_FIRE_MS) und frühestens
## COVER_AGAIN_MS nach der letzten Planung; nie während einer laufenden Phase und nie im Rückzug. Entscheidungspunkt für den Fehler
## „Stehen im Freien“ (EASY/MEDIUM): dieser Treffer ohne GET TO COVER.
func _cover_check(now_ms: int) -> void:
	if now_ms < _cover_until or lead.retreating():
		return
	var newest := -100000
	for a in lead.own_list:
		newest = maxi(newest, _last_hit(a, now_ms))
	if newest < 0 or newest <= _cover_hit_ms:
		return
	# Nacharbeit (2026-11-23), Integration (Gegenleser 1): Reaktionsverzug wie jede Entscheidung (foes_for, dodge) – geplant wird erst
	# react_ms nach dem ersten noch offenen Treffer (_cover_pend_ms); das Treffer-Fenster wächst um react_ms. Zu alte Treffer (nach
	# Phase oder Rückzug) gelten als verbraucht.
	var react_ms := _hit_react_ms()
	if now_ms - newest > UNDER_FIRE_MS + react_ms:
		_cover_hit_ms = newest
		return
	if _cover_pend_ms <= _cover_hit_ms or now_ms - _cover_pend_ms > UNDER_FIRE_MS + react_ms:
		_cover_pend_ms = newest
	if now_ms - _cover_pend_ms < react_ms:
		return
	_cover_hit_ms = newest
	if now_ms - _cover_plan_ms < COVER_AGAIN_MS:
		return
	if try_error("open", now_ms):
		return
	_plan_cover(now_ms, focus_pos if focus_pos.is_finite() else lead.threat_guess())


## GET TO COVER (Nacharbeit 2026-11-23, K5): es springen nur die Agenten, die in den letzten UNDER_FIRE_MS getroffen wurden und
## nicht in Deckung stehen; alle anderen feuern weiter bis max_attackers. EASY/MEDIUM als Gruppe zu EINER Deckung (> 1,5 m), ab HARD
## jeder Springer einzeln (je 1 Token, einer je think) – nur Plätze mit Schutz zur Bedrohung und höchstens LOCAL_REACH entfernt.
func _plan_cover(now_ms: int, threat: Vector3) -> void:
	var movers: Array = []
	var window := UNDER_FIRE_MS + _hit_react_ms()   # Nacharbeit (2026-11-23), Integration (Gegenleser 1): Fenster + Reaktionsverzug
	for a in lead.own_list:
		var t := _last_hit(a, now_ms)
		if t >= 0 and now_ms - t <= window and not in_cover(a.get("pos", Vector3.INF)):
			movers.append(a)
	if movers.is_empty():
		return
	var mode := str(lead.row.get("cover_pick", "sector"))
	var nodes: Array = []
	_cover_queue.clear()
	if lead.is_level("hard"):
		var used: Array = []
		for a in movers:
			var ap: Vector3 = a.get("pos", Vector3.INF)
			var spot := cover_spot(ap, threat, mode, used)
			if spot.is_finite() and _spot_prot and _flat(spot, ap) <= LOCAL_REACH:
				used.append(spot)
				_cover_queue.append([a.get("node"), spot])
				nodes.append(a.get("node"))
	else:
		var c := Vector3.ZERO
		var grp: Array = []
		for a in movers:
			c += a.get("pos", Vector3.ZERO)
			grp.append(a.get("node"))
		c /= float(maxi(movers.size(), 1))
		var spot := cover_spot(c, threat, mode, [])
		var d := _flat(spot, c)
		if spot.is_finite() and d > 1.5 and _spot_prot and d <= LOCAL_REACH:
			_cover_queue.append([grp, spot])
			nodes = grp
	if _cover_queue.is_empty():
		return
	_cover_movers = nodes
	_cover_plan_ms = now_ms
	cover_plans += 1
	_cover_until = now_ms + COVER_PHASE_MS
	_cover_step(now_ms)


func _cover_step(now_ms: int) -> void:
	if _cover_queue.is_empty() or not lead.can_move():
		return
	var job: Array = _cover_queue.pop_front()
	var agents: Array = job[0] if job[0] is Array else [job[0]]
	var spot: Vector3 = job[1]
	# Nacharbeit (2026-11-23), K5: die Nicht-Springer feuern weiter (_fire_group nimmt nur die Springer aus); die Phase endet
	# spätestens COVER_PHASE_MS nach dem letzten angenommenen Sprung, früher bei Ankunft (contact)
	if lead.req({"kind": "move", "agents": agents, "point": spot, "run": true, "prio": 2, "at": spot, "why": "cover"}):
		_cover_sent_ms = now_ms
		_cover_moved = false   # Nacharbeit (2026-11-23), Integration (Gegenleser 3): eingereiht ≠ losgelaufen
		_cover_until = maxi(_cover_until, now_ms + COVER_PHASE_MS)


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), Integration (Gegenleser 1): Verzug auf einen eigenen Treffer = max(react_floor_s, react_s)
## der Stufe (ohne Würfel, also ohne neuen Zufallsaufruf; Untergrenze wie foes_for und dodge, B7 hält beide ≥ 0,35 s)
func _hit_react_ms() -> int:
	var row: Dictionary = lead.row
	return int(1000.0 * maxf(float(row.get("react_floor_s", 0.35)), float(row.get("react_s", 0.6))))


## Fokusziel nach Z. 16 (nearest / common / weakest / exposed); Zielwechsel nach Abschuss frühestens retarget_s; Tunnelblick hält
## das erste Ziel. Heilen/Nachladen fremder Agenten wird in E3 nicht gelesen (Vertrag 17 (15)).
func _focus(now_ms: int, vis: Array) -> Dictionary:
	var mode := str(lead.row.get("focus", "common"))
	var cur := {}
	for f in vis:
		if int(f.get("id", 0)) == focus_id:
			cur = f
	if focus_id == 0 and now_ms < _retarget_ms:
		return {}
	var best := _best(vis, mode)
	if not cur.is_empty():
		var keep := _tunnel or mode == "nearest" or mode == "common" or best.is_empty() \
				or int(best.get("id", 0)) == focus_id or not _better(best, cur, mode)
		if keep:
			focus_pos = cur.get("pos", focus_pos)
			return cur
	if best.is_empty():
		return {}
	if _tunnel and _first_id != 0 and focus_id == _first_id and not cur.is_empty():
		return cur
	focus_id = int(best.get("id", 0))
	focus_pos = best.get("pos", Vector3.INF)
	if _first_id == 0:
		_first_id = focus_id
	return best


func _best(vis: Array, mode: String) -> Dictionary:
	var c: Vector3 = lead.center
	var best := {}
	var best_s := INF
	for f in vis:
		var fp: Vector3 = f.get("pos", Vector3.INF)
		var d := _flat(c, fp)
		var s := d
		if mode == "weakest" or mode == "exposed":
			# kleinste LP-Schätzung (nur aus eigenen Treffern/Hinken), gefährlichste gezogene Waffe zuerst
			s = float(f.get("hp_est", 1.0)) * 100.0 - _danger_of(f) * 0.5 + d * 0.05
			if mode == "exposed" and bool(f.get("exposed", false)):
				s -= 1000.0
		if s < best_s:
			best_s = s
			best = f
	return best


## Lohnt der Wechsel? (deutlich schwächer oder neu entblößt)
func _better(cand: Dictionary, cur: Dictionary, mode: String) -> bool:
	if mode == "exposed" and bool(cand.get("exposed", false)) and not bool(cur.get("exposed", false)):
		return true
	return float(cand.get("hp_est", 1.0)) + 0.2 < float(cur.get("hp_est", 1.0))


## Gefahr einer gesehenen Waffe (Schaden je Sekunde aus WeaponStats; nur gezogen und im Blick gesehen)
func _danger_of(f: Dictionary) -> float:
	if not bool(f.get("drawn", false)):
		return 0.0
	var st: Dictionary = WeaponStats.of(str(f.get("weapon", "uzi")))
	return float(st.get("damage", 0.0)) / maxf(float(st.get("interval", 0.5)), 0.05)


## Salven (VS PC 1.0 (E3) Nacharbeit (2026-11-23), K2/K4): Gruppe am Abzug je Agent mit Waffenreichweite und eigener Linie
## (_fire_group); bleibt sie leer, gilt die Salve EINEM anderen sichtbaren Ziel (ohne Tunnelblick, focus_id bleibt), sonst suchen die
## Agenten eine Linie. Gangart je Salve aus gait_mix (E1) nach dem ECHTEN Tempo (kein Flag „moving“ mehr): stehen → stop und erst
## feuern, wenn alle < stop_speed (≤ stop_wait_s; im Rennen nie ein Stehschuss), gehen → gehender move (Deckung bzw. seitlich),
## rennen → rennender move; im Rückzug ohne Gangartwahl. Kopfhöhe je Salve. Danach suchen die Agenten ohne Linie eine (can_move).
func _fire_step(now_ms: int, vis: Array) -> void:
	if _phase == 2:
		return
	if _phase == 3:
		if now_ms - _phase_ms < int(lead.fx("burst_gap_s") * 1000.0):
			return
		_phase = 0
	var tgt := _focus(now_ms, vis)
	if tgt.is_empty():
		return
	var fp: Vector3 = tgt.get("pos", Vector3.INF)
	lead.send_ready()
	if _hold_first(now_ms, fp) or bool(lead.hold_fire()):
		return
	# JAGD+LEBEN (2026-11-24), K3: nicht zuerst schießen, solange Polizei Zeuge wäre (ohne Not) – dabei weg von der Polizei
	if _police_hold(now_ms, fp):
		return
	if _civil_block(now_ms, fp):
		_side_step(fp, false)
		return
	var stop_v: float = lead.fx("stop_speed")
	if _phase == 1:
		if lead.all_slow(_group, stop_v):
			_press(now_ms, tgt)
		elif now_ms >= _settle_until:
			if lead.mean_speed(_group) > RUN_SPEED:
				_phase = 0   # kein Stehschuss im Lauf – der nächste think entscheidet neu
			else:
				_press(now_ms, tgt)
		return
	_group = _fire_group(fp)
	var seekers: Array = _no_line.duplicate()
	if _group.is_empty() and not _tunnel:
		# Ausweichziel: EIN anderes sichtbares Ziel mit Linie; dann suchen nur die Agenten ohne Linie zu DIESEM Ziel
		var alt := _alt_target(vis, int(tgt.get("id", 0)))
		if not alt.is_empty():
			var afp: Vector3 = alt.get("pos", Vector3.INF)
			var agrp := _fire_group(afp)
			if not agrp.is_empty():
				_group = agrp
				tgt = alt
				fp = afp
				seekers = _no_line.duplicate()
	if _group.is_empty():
		empty_groups += 1
		if seekers.is_empty():
			for nd in lead.nodes_list:
				if not _busy(nd):
					seekers.append(nd)   # Rückfall: alle eigenen Knoten außer den Springern der Deckungsphase
		_seek_line(now_ms, fp, seekers)
		return
	lead.hand.note_line()   # E4a (2026-11-23), Vertrag E4 2 (1): Probe first_line_ms
	# E4a (2026-11-23), Vertrag E4 3.5: Max Attackers je CPU-Seite (FFA) – die übrigen Plätze des Teams auf demselben Feind zählen mit
	_group = _cap_attackers(_group, int(tgt.get("id", 0)))
	if _group.is_empty():
		return
	# E4a (2026-11-23), Vertrag E4 2 (1b): wer einen Teamagenten in SEINER Linie hat, tritt im selben think seitlich heraus (Vorrang 1)
	_friend_step(now_ms, fp)
	# E4a (2026-11-23), 2 (3): wartet die Salve auf den Schritt-Token, bleibt die gezogene Gangart (kein neuer Wurf → kein Stehschuss
	# als Ersatz durch ein neues „stehen“)
	var gait := _pend_gait if _step_due > 0 else _draw_gait()
	_pend_gait = gait
	var sp: float = lead.mean_speed(_group)
	if not lead.retreating():
		if gait == GAIT_STAND:
			if sp >= stop_v:
				if lead.can_move() and lead.req({"kind": "stop", "agents": _group, "prio": 1, "why": "stand"}):
					gaits[gait] += 1
					_phase = 1
					_settle_until = now_ms + int(lead.fx("stop_wait_s") * 1000.0)
					return
				if sp > RUN_SPEED:
					return   # kein Stehschuss im Rennen – der nächste think entscheidet neu
				# ohne Token bzw. Takt gehende Salve (die Sinne zählen die Gangart ehrlich an den Schüssen)
		elif not _gait_step(now_ms, fp, gait == GAIT_RUN):
			return   # E4a (2026-11-23), 2 (3): die Salve wartet (≤ STEP_WAIT_MS) auf den Schritt-Token – kein Stehschuss als Ersatz
	gaits[gait] += 1
	_step_due = 0
	_press(now_ms, tgt)
	_seek_line(now_ms, fp, seekers)


## E4a (2026-11-23), Vertrag E4 3.5: Feuergruppe auf die Zahl kürzen, die der Kommandant für diesen Feind noch zulässt (FFA: Max
## Attackers je CPU-Seite; sonst unverändert)
func _cap_attackers(group: Array, foe_id: int) -> Array:
	var cmd = lead.commander
	if cmd == null or not is_instance_valid(cmd) or not cmd.has_method("attack_room") or group.is_empty():
		return group
	var room := int(cmd.attack_room(lead.player, foe_id, group.size(), int(lead.row.get("max_attackers", 3))))
	return group.slice(0, room) if room < group.size() else group


## E4a (2026-11-23), Vertrag E4 2 (3) Z5: Gangart „gehen/rennen“ aus dem Stand = EIN langer Schritt (gehen step_walk_m, rennen
## step_run_m); solange er läuft (_step_until), gehen die folgenden Salven ohne neuen Token hinaus. Die ERSTE Salve eines Kontakts geht
## mit der gezogenen Gangart sofort hinaus, der Schritt folgt (Z2 geht vor); ab der zweiten wartet sie ≤ STEP_WAIT_MS auf den Token.
## true = die Salve darf jetzt hinaus.
func _gait_step(now_ms: int, fp: Vector3, run: bool) -> bool:
	if now_ms < _step_until:
		return true
	var first := not _fight_fired
	if lead.can_move() and bool(lead.hand.can_pay(1, 2)):
		if _long_step(now_ms, fp, run):
			return true
	if first:
		return true
	if _step_due == 0:
		_step_due = now_ms
		step_waits += 1
	return now_ms - _step_due >= STEP_WAIT_MS


## Langer Schritt der Feuergruppe: seitlich zur Linie (bzw. zur nächsten Deckung in dieser Weite), Weite aus step_walk_m/step_run_m
func _long_step(now_ms: int, fp: Vector3, run: bool) -> bool:
	if _group.is_empty():
		return false
	var c := Vector3.ZERO
	var n := 0
	for a in lead.own_list:
		if _group.has(a.get("node")):
			c += a.get("pos", Vector3.ZERO)
			n += 1
	if n == 0:
		return false
	c /= float(n)
	var line := Vector3(c.x - fp.x, 0.0, c.z - fp.z)
	if line.length() < 0.3:
		return false
	line = line.normalized()
	var rng_m: Array = lead.fixed.get("step_run_m" if run else "step_walk_m", [10.0, 16.0] if run else [6.0, 10.0])
	var dist := lerpf(float(rng_m[0]), float(rng_m[1]), lead.roll())
	var side := Vector3(-line.z, 0.0, line.x) * (1.0 if lead.roll() < 0.5 else -1.0)
	var spot: Vector3 = lead.clamp_lane(c + side * dist)
	var cs := cover_spot(spot, fp, "nearest", [])
	if cs.is_finite() and _flat(cs, spot) <= 4.0 and not lead.upper_level(cs):
		spot = cs
	if not lead.req({"kind": "move", "agents": _group, "point": spot, "run": run, "prio": 2, "at": spot, "why": "gait"}):
		return false
	var speed := RUN_SPEED_STEP if run else WALK_SPEED
	_step_until = now_ms + STEP_REACT_MS + int(_flat(c, spot) / speed * 1000.0)
	long_steps += 1
	return true


## E4a (2026-11-23), Vertrag E4 2 (1b): Agenten der Feuergruppe mit einem Teamagenten in IHRER Linie (wie die Hand: hand.friends_block)
## treten im selben think zur Seite (_line_spot, Vorrang 1), höchstens einmal je friend_step_gap_s
func _friend_step(now_ms: int, fp: Vector3) -> void:
	if now_ms - _friend_ms < int(lead.fx("friend_step_gap_s") * 1000.0) or not lead.can_move():
		return
	var blocked: Array = lead.hand.friends_block(_group, fp)
	if blocked.is_empty():
		return
	var c := Vector3.ZERO
	var n := 0
	for a in lead.own_list:
		if blocked.has(a.get("node")):
			c += a.get("pos", Vector3.ZERO)
			n += 1
	if n == 0:
		return
	var spot := _line_spot(c / float(n), fp)
	if spot.is_finite() and lead.req({"kind": "move", "agents": blocked, "point": spot, "run": true, "prio": 1, "at": spot,
			"why": "friend in line"}):
		_friend_ms = now_ms
		friend_steps += 1


func _press(now_ms: int, tgt: Dictionary) -> void:
	var fp: Vector3 = tgt.get("pos", Vector3.INF)
	var fid := int(tgt.get("id", 0))
	var w: String = lead.weapon_of(_group)
	var head := 1.2
	if _aim_s != null:
		head = float(_aim_s.call("head_height", lead.rng, lead.row, w))
	if lead.req({"kind": "fire", "agents": _group, "foe": fid, "last_pos": fp, "head": head, "prio": 1, "at": fp, "why": "focus"}):
		_phase = 2
		_burst_end = now_ms + int(lead.fx("burst_s") * 1000.0)
		bursts += 1
		# Nacharbeit (2026-11-23), K18: Gefechtsbeginn → erster angenommener fire-Befehl
		if in_fight and not _fight_fired:
			first_fire_s.append(float(now_ms - fight_start) / 1000.0)
			_fight_fired = true
		if not _ttk_from.has(fid):
			_ttk_from[fid] = now_ms
			shooters.append(_group.size())
	else:
		_phase = 0


## Gruppe am Abzug (VS PC 1.0 (E3) Nacharbeit (2026-11-23), K1/K2): die max_attackers nächsten eigenen Agenten, die das Ziel mit
## ihrer Waffe erreichen (Reichweite mit Höhe, höchstens SIGHT_M) und es selbst sehen (Vision.sees_from wie der Versus-Nebel – nicht
## mehr die S7-Ortstafel). Wer nicht reicht oder keine Linie hat, kommt in _no_line. Die Springer der Deckungsphase feuern bis
## _cover_until nicht. Rückzug: nur der Letzte. Ehrlich: fp stammt aus vis (sichtbar und reagiert), der Strahl geht vom eigenen Agenten.
## Nacharbeit (2026-11-23), Integration (Gegenleser 6): count = false (ADVANCE fragt nur die Feuergruppe ab) zählt no_range/no_sight
## nicht mit – die Z17-Diagnose bleibt „je Feuerprüfung“.
func _fire_group(fp: Vector3, count := true) -> Array:
	_no_line.clear()
	var maxn := int(lead.row.get("max_attackers", 3))
	var cand: Array = []
	var space := _space()
	for a in lead.own_list:
		var nd = a.get("node")
		if _busy(nd):
			continue
		var ap: Vector3 = a.get("pos", Vector3.INF)
		var reach: float = minf(SIGHT_M, WeaponStats.range_with_height(WeaponStats.of(str(a.get("weapon", ""))), ap, fp))
		var d := _flat(ap, fp)
		if d > reach:
			_no_line.append(nd)
			if count:
				no_range += 1
			continue
		if not Vision.sees_from(nd, fp, SIGHT_M, space):
			_no_line.append(nd)
			if count:
				no_sight += 1
			continue
		cand.append([d, nd])
	cand.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var out: Array = []
	for c in cand:
		if lead.retreating() and not out.is_empty():
			break   # Rückzug: nur der Letzte feuert
		out.append(c[1])
		if out.size() >= maxn:
			break
	return out


## Nacharbeit (2026-11-23), K5: Springer der laufenden Deckungsphase (feuern nicht, springen nicht anderswohin)
func _busy(nd) -> bool:
	return lead.now < _cover_until and _cover_movers.has(nd)


## Nacharbeit (2026-11-23), K2: Ausweichziel – das nächste andere sichtbare, nicht tote Ziel aus vis (Abstand zur eigenen Mitte)
func _alt_target(vis: Array, skip_id: int) -> Dictionary:
	var c: Vector3 = lead.center
	var best := {}
	var best_d := INF
	for f in vis:
		if int(f.get("id", 0)) == skip_id or bool(f.get("dead", false)) or not bool(f.get("visible", false)):
			continue
		var fpos: Vector3 = f.get("pos", Vector3.INF)
		var d := _flat(c, fpos)
		if d < best_d:
			best_d = d
			best = f
	return best


## Nacharbeit (2026-11-23), K2: Linie suchen – unabhängig von Mut und bound_turn, Abstand SEEK_GAP_MS gemeinsam mit ADVANCE (_adv_ms).
## Außer Reichweite: heran bis SEEK_KEEP × Reichweite (Deckung ≤ SEEK_COVER_M vom Sprungpunkt statt des Punkts); in Reichweite ohne
## Linie: seitlich bzw. um die Ecke (_line_spot). Nie im Rückzug und nie unter erzwungenem HOLD (Prüfstand: HOLD hält).
func _seek_line(now_ms: int, fp: Vector3, movers: Array) -> void:
	if movers.is_empty() or not fp.is_finite() or now_ms - _adv_ms < SEEK_GAP_MS:
		return
	if not lead.can_move() or lead.retreating() or str(lead.forced_method()) == "HOLD":
		return
	var c := Vector3.ZERO
	var n := 0
	for a in lead.own_list:
		if not movers.has(a.get("node")):
			continue
		var ap: Vector3 = a.get("pos", Vector3.INF)
		if ap.is_finite():
			c += ap
			n += 1
	if n == 0:
		return
	c /= float(n)
	var w: String = lead.weapon_of(movers)
	var reach: float = minf(SIGHT_M, WeaponStats.range_with_height(WeaponStats.of(w), c, fp))
	var dist := _flat(c, fp)
	var spot := Vector3.INF
	var why := "seek line"
	if dist > reach:
		var b: Array = lead.fixed.get("bound_m", [12.0, 25.0])
		var hop := clampf(dist - SEEK_KEEP * reach, SEEK_MIN_HOP, float(b[1]))
		# E4a (2026-11-23), Vertrag E4 2 (1c): knapp außer Reichweite (≤ Reichweite + range_seek_m) sofort ein voller Sprung 12–25 m
		# (nie näher als 6 m an das Ziel)
		if dist <= reach + lead.fx("range_seek_m"):
			hop = minf(maxf(hop, float(b[0])), maxf(dist - 6.0, SEEK_MIN_HOP))
		var aim := c + Vector3(fp.x - c.x, 0.0, fp.z - c.z).normalized() * hop
		spot = aim
		var cs := cover_spot(aim, fp, str(lead.row.get("cover_pick", "sector")), [])
		if cs.is_finite() and _flat(cs, aim) <= SEEK_COVER_M and not lead.upper_level(cs):
			spot = cs
		why = "seek range"
	else:
		spot = _line_spot(c, fp)
	if not spot.is_finite():
		return
	if lead.req({"kind": "move", "agents": movers, "point": spot, "run": true, "prio": 2, "at": spot, "why": why}):
		_adv_ms = now_ms
		seek_moves += 1


## Nacharbeit (2026-11-23), K2: Stehplatz mit Linie zum Ziel nahe der Mitte c – Kandidaten c ± quer·SEEK_SIDE_M und c + vor·4 ± quer·3
## (Seite zuerst per lead.roll()), nur in der Bahn und nicht oben; höchstens SEEK_RAYS Strahlen Kandidat + Auge → Ziel + Brust gegen
## LAYER_BUILDINGS, der erste freie gewinnt; sonst c + vor·6 (um die Ecke heran)
func _line_spot(c: Vector3, fp: Vector3) -> Vector3:
	var fwd := Vector3(fp.x - c.x, 0.0, fp.z - c.z)
	if fwd.length() < 0.3:
		return Vector3.INF
	fwd = fwd.normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	if lead.roll() < 0.5:
		side = -side
	var cands: Array = [c + side * SEEK_SIDE_M, c - side * SEEK_SIDE_M, c + fwd * 4.0 + side * 3.0, c + fwd * 4.0 - side * 3.0]
	var space := _space()
	var rays := 0
	for cand in cands:
		if space == null or rays >= SEEK_RAYS:
			break
		var p: Vector3 = cand
		if not lead.in_lane(p) or lead.upper_level(p):
			continue
		rays += 1
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * EYE_Y, fp + Vector3.UP * CHEST_Y, Config.LAYER_BUILDINGS)
		q.hit_from_inside = true   # Nacharbeit (2026-11-23), Integration (Gegenleser 5): ein Kandidat IM Hauskörper gilt als verdeckt
		if space.intersect_ray(q).is_empty():
			return p
	return c + fwd * 6.0


func _draw_gait() -> int:
	var mix = lead.row.get("gait_mix", [0.6, 0.32, 0.08])
	var r: float = lead.roll()
	if mix is Array and (mix as Array).size() >= 3:
		if r < float(mix[0]):
			return GAIT_STAND
		if r < float(mix[0]) + float(mix[1]):
			return GAIT_WALK
		return GAIT_RUN
	return GAIT_STAND


## Gehender/rennender move zur nächsten Deckung oder seitlich (4–6 m quer zur Linie)
func _side_step(fp: Vector3, run: bool) -> void:
	if not lead.can_move() or _group.is_empty():
		return
	var c: Vector3 = lead.center
	var spot := cover_spot(c, fp, "nearest", [])
	if not spot.is_finite() or _flat(spot, c) > 10.0 or _flat(spot, c) < 2.0:
		var line := Vector3(c.x - fp.x, 0.0, c.z - fp.z)
		if line.length() < 0.3:
			return
		line = line.normalized()
		var side := Vector3(-line.z, 0.0, line.x) * (1.0 if lead.roll() < 0.5 else -1.0)
		spot = c + side * lerpf(DODGE_SIDE_MIN, DODGE_SIDE_MAX, lead.roll())
	lead.req({"kind": "move", "agents": _group, "point": spot, "run": run, "prio": 2, "at": spot, "why": "gait"})


## ADVANCE (Vorhersage ≥ Mut): Sprung 12–25 m von Deckung zu Deckung auf das Ziel zu. Zwischen Plätzen eines Teams im Wechsel
## (lead.bound_turn). VS PC 1.0 (E3) Nacharbeit (2026-11-23), K4 – Überwachen im Wechsel (KONZEPT 4.1): Es springen nur die eigenen
## Agenten AUSSERHALB der Feuergruppe (Phase 1/2: _group, sonst _fire_group), die Feuergruppe sichert; ohne Springer kein Sprung.
## Mitte und Abstand aus den Springern; Springer der laufenden Deckungsphase springen nicht. value_fire: Feuerstoß der Gruppe davor.
func advance(now_ms: int) -> void:
	if not in_fight or not focus_pos.is_finite() or now_ms - _adv_ms < SEEK_GAP_MS or not lead.can_move():
		return
	if not lead.bound_turn() or lead.move_point.is_finite():
		return
	var grp: Array = _group if (_phase == 1 or _phase == 2) else _fire_group(focus_pos, false)   # Integration: ohne Zählen
	var movers: Array = []
	var c := Vector3.ZERO
	for a in lead.own_list:
		var nd = a.get("node")
		if grp.has(nd) or _busy(nd):
			continue
		var ap: Vector3 = a.get("pos", Vector3.INF)
		if not ap.is_finite():
			continue
		movers.append(nd)
		c += ap
	if movers.is_empty():
		return
	c /= float(movers.size())
	var dist := _flat(c, focus_pos)
	if dist < 12.0:
		return
	var b: Array = lead.fixed.get("bound_m", [12.0, 25.0])
	var hop := minf(lerpf(float(b[0]), float(b[1]), lead.roll()), dist - 8.0)
	var dir := Vector3(focus_pos.x - c.x, 0.0, focus_pos.z - c.z).normalized()
	var aim := c + dir * hop
	var spot := cover_spot(aim, focus_pos, str(lead.row.get("cover_pick", "sector")), [])
	if not spot.is_finite() or _flat(spot, aim) > 8.0 or lead.upper_level(spot):
		spot = aim
	if str(lead.row.get("cover_pick", "")) == "value_fire" and _phase == 0 and focus_id != 0 and not grp.is_empty():
		_group = grp
		_press(now_ms, {"id": focus_id, "pos": focus_pos})
	if lead.req({"kind": "move", "agents": movers, "point": spot, "run": true, "prio": 2, "at": spot, "why": "advance"}):
		_adv_ms = now_ms


## FALL BACK: die Letzten feuern (der Agent, der der Bedrohung am nächsten ist)
func rear_fire(now_ms: int) -> void:
	if focus_id == 0 or not focus_pos.is_finite() or _phase == 2:
		return
	var best = null
	var best_d := INF
	for a in lead.own_list:
		var d := _flat(a.get("pos", Vector3.INF), focus_pos)
		if d < best_d:
			best_d = d
			best = a.get("node")
	if best == null:
		return
	_group = [best]
	_press(now_ms, {"id": focus_id, "pos": focus_pos})


## Abschuss des Fokusziels (in foes_for als tot) → focus_ttk, Zielwechsel frühestens retarget_s; Entscheidungspunkt „nach Abschuss“
func _check_kill(now_ms: int, foes: Array) -> void:
	if focus_id == 0:
		return
	var entry := {}
	for f in foes:
		if int(f.get("id", 0)) == focus_id:
			entry = f
			break
	if entry.is_empty():
		focus_id = 0
		return
	if not bool(entry.get("dead", false)):
		return
	if _ttk_from.has(focus_id):
		ttk.append(float(now_ms - int(_ttk_from[focus_id])) / 1000.0)
		_ttk_from.erase(focus_id)
	focus_id = 0
	_retarget_ms = now_ms + int(float(lead.row.get("retarget_s", 0.8)) * 1000.0)
	if _phase == 2:
		stop_fire()
	# Übermut: nach Abschuss allein nach bis chase_m
	if try_error("overconfident", now_ms):
		_over_until = now_ms + OVERCONFIDENT_MS


func chase_alone(now_ms: int) -> bool:
	return now_ms < _over_until


## Lernen (Z. 28): Verlust eines eigenen Agenten in einem Gefecht mit Fehler → diesen Fehler meiden (error_learn_s; −1 Partieende)
func _check_losses(now_ms: int) -> void:
	var n: int = lead.own_list.size()
	if _alive_n >= 0 and n < _alive_n and in_fight and _fight_err != "":
		var learn := float(lead.row.get("error_learn_s", 0.0))
		if learn < 0.0:
			_err_avoid[_fight_err] = -1
		elif learn > 0.0:
			_err_avoid[_fight_err] = now_ms + int(learn * 1000.0)
	_alive_n = n


# ==============================================================================
#  FEHLERKATALOG (KONZEPT 5.4): nur an Entscheidungspunkten, Budget 1 je error_every_s Kontaktzeit, nie zwei im selben Gefecht
# ==============================================================================

## true = der Fehler wird jetzt begangen (und gemeldet)
func try_error(kind: String, now_ms: int) -> bool:
	var row: Dictionary = lead.row
	if float(row.get("error_every_s", 0.0)) <= 0.0:
		return false
	var p := float(row.get("err_" + kind, 0.0))
	if p <= 0.0 or _err_budget < 1.0:
		return false
	if in_fight and _fight_err != "":
		return false
	if _err_avoid.has(kind):
		var until := int(_err_avoid[kind])
		if until < 0 or now_ms < until:
			return false
		_err_avoid.erase(kind)
	if lead.roll() >= p:
		return false
	_err_budget -= 1.0
	if in_fight:
		_fight_err = kind
	_mistake(kind, now_ms)
	return true


func _mistake(kind: String, now_ms: int) -> void:
	var text := str(ERR_TEXT.get(kind, kind.to_upper()))
	var t := float(now_ms) / 1000.0
	_mistakes.append({"t_ms": now_ms, "kind": kind, "text": text})
	if _mistakes.size() > 40:
		_mistakes.remove_at(0)
	lead.note("MISTAKE", {"kind": kind, "text": text, "t": t})


func mistake_list() -> Array:
	return _mistakes.duplicate(true)


# ==============================================================================
#  MEDIKIT (Z. 24)
# ==============================================================================

func medikit(now_ms: int) -> bool:
	var row: Dictionary = lead.row
	var thr := float(row.get("medikit_hp", 35))
	var need_cover := bool(row.get("medikit_cover", false))
	if bool(row.get("medikit_stagger", false)) and now_ms - _kit_ms < KIT_STAGGER_MS:
		return false
	var after: bool = lead.is_level("hard") and not in_fight and now_ms - lead.fight_end_ms < AFTER_FIGHT_MS
	for a in lead.own_list:
		if int(a.get("kits", 0)) <= 0:
			continue
		var id := int(a.get("id", 0))
		if _kit_agent.has(id) and now_ms - int(_kit_agent[id]) < KIT_AGAIN_MS:
			continue
		var lp := float(a.get("lp", 100.0))
		var lpm := float(a.get("lp_max", 100.0))
		if not (lp <= thr or (after and lp <= lpm - KIT_GAIN)):
			_kit_wait.erase(id)
			continue
		# E4a (2026-11-23), Vertrag E4 2 (2a) Z4: medikit_cover = BEVORZUGT in Deckung – an der Schwelle höchstens kit_cover_wait_s warten,
		# sofort, wenn keine hohe Deckung ≤ 8 m erreichbar ist (cover_spot leer) oder seit 2 s kein Treffer; Notfall LP ≤ kit_emergency_hp
		# sofort (alle Stufen). Vorher wartete HARD auf deckungslosen Bahnen bis zum Tod (16 gegen 35 Medikits).
		var ap: Vector3 = a.get("pos", Vector3.INF)
		var urgent: bool = lp <= lead.fx("kit_emergency_hp")
		if need_cover and not urgent and not in_cover(ap) and now_ms - _last_hit(a, now_ms) < KIT_CALM_MS:
			if not _kit_wait.has(id):
				var cs := cover_spot(ap, focus_pos if focus_pos.is_finite() else lead.threat_guess(), "nearest", [])
				_kit_wait[id] = now_ms if cs.is_finite() and _flat(cs, ap) <= LOCAL_REACH else -1
			var since := int(_kit_wait[id])
			if since >= 0 and now_ms - since < int(lead.fx("kit_cover_wait_s") * 1000.0):
				continue
		if lead.req({"kind": "medikit", "agents": [a.get("node")], "item": "medikit", "prio": 0, "why": "medikit"}):
			kit_lp.append(lp)
			_kit_ms = now_ms
			_kit_agent[id] = now_ms
			_kit_wait.erase(id)
			if urgent or not in_cover(ap):
				kit_now += 1
			return true
		return false
	return false


func _last_hit(a: Dictionary, now_ms: int) -> int:
	var uf: Dictionary = _dict(lead.sense, "under_fire", [a.get("node")])
	var t := int(uf.get("t_ms", -100000))
	var id := int(a.get("id", 0))
	_hit_ms[id] = t
	return mini(t, now_ms)


# ==============================================================================
#  DECKUNG (Z. 20): S8-Plätze, sonst örtlich (Objekte, Hausecken) wie die NPCs; nie auf Dächern/Aufzugs-Etagen
# ==============================================================================

## Stehplatz in Deckung bei from_pos gegen threat. mode: nearest | sector | value | value_fire. used: schon vergebene Plätze.
## Nacharbeit (2026-11-23), K5: _spot_prot sagt, ob der gewählte Platz gegen threat schützt (auch im Rückfall scored[0]).
func cover_spot(from_pos: Vector3, threat: Vector3, mode: String, used: Array) -> Vector3:
	_spot_prot = false
	if not from_pos.is_finite():
		return Vector3.INF
	var cands: Array = []            # [Lage, geschützt]
	var g = lead.graph
	if lead.graph_ok and g.has_method("covers_near"):
		_buf.clear()
		var thr := threat if (mode != "nearest" and threat.is_finite()) else Vector3.INF
		g.covers_near(from_pos, COVER_SEEK_M, thr, _buf)
		var cp = g.get("cover_pos")
		for idx in _buf:
			if cands.size() >= VALUE_CANDIDATES + 2:
				break
			var i := int(idx)
			if not (cp is PackedVector3Array) or i < 0 or i >= (cp as PackedVector3Array).size():
				continue
			var p: Vector3 = (cp as PackedVector3Array)[i]   # S8-Platz = Stehplatz neben dem Schutz (cover_dir zeigt zum Schutz)
			var prot := thr.is_finite() or not threat.is_finite()
			if threat.is_finite() and not thr.is_finite() and g.has_method("cover_protects"):
				prot = bool(g.cover_protects(i, threat))
			cands.append([p, prot])
	if cands.is_empty():
		_local_covers(from_pos, threat, cands)
	var best := Vector3.INF
	var rays := 0
	var scored: Array = []
	for c in cands:
		var p: Vector3 = c[0]
		if not lead.in_lane(p) or lead.upper_level(p) or _near_used(p, used):
			continue
		var d := _flat(p, from_pos)
		if d > COVER_SEEK_M + 2.0:
			continue
		var s := -d
		if mode == "sector" and not bool(c[1]):
			s -= 50.0
		elif mode == "value" or mode == "value_fire":
			s = _position_value(p, from_pos, threat, bool(c[1]))
		scored.append([s, p, bool(c[1])])
	scored.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
	for sp in scored:
		var p: Vector3 = sp[1]
		var ray_ok := false
		if (mode == "value" or mode == "value_fire") and threat.is_finite() and rays < VALUE_RAYS:
			rays += 1
			if not _ray_blocked(threat, p):
				continue
			ray_ok = true
		best = p
		_spot_prot = bool(sp[2]) or ray_ok   # ein bestätigender Strahl (Haus/Objekt verdeckt die Brust) zählt als Schutz
		break
	if not best.is_finite() and not scored.is_empty():
		best = (scored[0] as Array)[1]
		_spot_prot = bool((scored[0] as Array)[2])
	return best


## Örtliche Deckung wie npc_tactics: hohe Objekte (sense.cover_near) – Versteck hinter dem Objekt auf der Linie vom Feind –
## und Hausecken (sense.footprints_near) – Platz 0,55 m außen an der Ecke, geschützt, wenn das Haus zwischen Feind und Platz liegt
func _local_covers(from_pos: Vector3, threat: Vector3, cands: Array) -> void:
	var sense = lead.sense
	if sense == null:
		return
	_buf.clear()
	if sense.has_method("cover_near"):
		sense.cover_near(from_pos, LOCAL_REACH, 1.25, _buf)
	for prop in _buf:
		if not is_instance_valid(prop):
			continue
		var c: Vector3 = prop.get("position")
		var r := float(prop.get("radius"))
		var away := Vector3(c.x - threat.x, 0.0, c.z - threat.z) if threat.is_finite() else Vector3(c.x - from_pos.x, 0.0, c.z - from_pos.z)
		if away.length() < r + 1.0:
			continue
		cands.append([c + away.normalized() * (r + HIDE_GAP), threat.is_finite()])
		if cands.size() >= VALUE_CANDIDATES:
			return
	_buf2.clear()
	if sense.has_method("footprints_near"):
		sense.footprints_near(from_pos, LOCAL_REACH, _buf2)
	for fpr in _buf2:
		if not (fpr is Array) or (fpr as Array).size() < 3:
			continue
		var hc: Vector3 = fpr[0]
		var half: Vector2 = fpr[1]
		var yaw := float(fpr[2])
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var local := Vector3(sx * (half.x + HIDE_GAP), 0.0, sz * (half.y + HIDE_GAP))
				var p := hc + local.rotated(Vector3.UP, yaw)
				p.y = from_pos.y
				var prot := threat.is_finite() and _house_between(threat, p, hc, half, yaw)
				if _flat(p, from_pos) <= LOCAL_REACH + 4.0:
					cands.append([p, prot])
		if cands.size() >= VALUE_CANDIDATES * 2:
			return


## Liegt der Grundriss (Mitte, halbe Maße, Gier) auf der Linie a → b? (2D-Strahl gegen Rechteck im Hausraum)
static func _house_between(a: Vector3, b: Vector3, hc: Vector3, half: Vector2, yaw: float) -> bool:
	var la := (a - hc).rotated(Vector3.UP, -yaw)
	var lb := (b - hc).rotated(Vector3.UP, -yaw)
	var d := Vector2(lb.x - la.x, lb.z - la.z)
	var o := Vector2(la.x, la.z)
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		var dv := d.x if axis == 0 else d.y
		var ov := o.x if axis == 0 else o.y
		var h := half.x if axis == 0 else half.y
		if absf(dv) < 0.0001:
			if absf(ov) > h:
				return false
			continue
		var ta := (-h - ov) / dv
		var tb := (h - ov) / dv
		if ta > tb:
			var tmp := ta
			ta = tb
			tb = tmp
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return false
	return t1 > 0.0 and t0 < 0.97


## Stellungswert (KONZEPT 3.3, verkürzt): 1,0 Schutz + 0,8 Schussfeld + 0,6 Auftrag + 0,3 Abstand − 0,7 Exposition − 0,5 Gefahr;
## E4a (2026-11-23), Vertrag E4 5.5: city_weapon (IMPOSSIBLE) + 0,3 × Öffentlichkeit des feindlichen Anmarschorts im Schussfeld
func _position_value(p: Vector3, from_pos: Vector3, threat: Vector3, prot: bool) -> float:
	var g = lead.graph
	var s := 1.0 if prot else 0.0
	if threat.is_finite():
		var dir := Vector3(threat.x - p.x, 0.0, threat.z - p.z)
		var d := dir.length()
		var pn: int = lead.place_of(p) if lead.graph_ok else -1
		if pn >= 0 and g.has_method("fan_dist") and d > 0.5:
			s += 0.8 * clampf(float(g.fan_dist(pn, dir / d)) / 30.0, 0.0, 1.0)
		else:
			s += 0.4
		s += 0.3 * clampf(1.0 - absf(d - 18.0) / 18.0, 0.0, 1.0)
	var goal: Vector3 = lead.threat_guess()
	if goal.is_finite():
		s += 0.6 * clampf(1.0 - _flat(p, goal) / 80.0, 0.0, 1.0)
	if lead.graph_ok and g.has_method("exposure"):
		var n: int = lead.place_of(p)
		if n >= 0:
			s -= 0.7 * float(g.exposure(n))
	s -= 0.5 * float(lead.danger_at(p))
	s -= 0.03 * _flat(p, from_pos)
	if bool(lead.row.get("city_weapon", false)) and threat.is_finite():
		s += 0.3 * float(lead.public_at(threat))
	return s


## Bestätigungsstrahl gegen LAYER_BUILDINGS: verdeckt Haus oder festes Objekt die Brust am Platz vom Auge des Feindes aus?
func _ray_blocked(threat: Vector3, p: Vector3) -> bool:
	var space := _space()
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(threat + Vector3.UP * EYE_Y, p + Vector3.UP * CHEST_Y, Config.LAYER_BUILDINGS)
	var hit: Dictionary = space.intersect_ray(q)
	return not hit.is_empty()


## Nacharbeit (2026-11-23), K1: Raum für Strahlen (lead.main → Welt → direct_space_state), sonst null
func _space() -> PhysicsDirectSpaceState3D:
	var m = lead.main
	if m == null or not is_instance_valid(m) or not m.has_method("get_world_3d"):
		return null
	var w = m.get_world_3d()
	if w == null:
		return null
	return w.direct_space_state


static func _near_used(p: Vector3, used: Array) -> bool:
	for u in used:
		if _flat(p, u) < 2.0:
			return true
	return false


## In hoher Deckung? (S8-Platz ≤ 1,2 m, sonst hohes Objekt bzw. Hauswand daneben)
func in_cover(p: Vector3) -> bool:
	if not p.is_finite():
		return false
	var g = lead.graph
	if lead.graph_ok and g.has_method("covers_near"):
		_buf.clear()
		g.covers_near(p, COVER_AT_M, Vector3.INF, _buf)
		if not _buf.is_empty():
			return true
	var sense = lead.sense
	if sense == null:
		return false
	_buf.clear()
	if sense.has_method("cover_near"):
		sense.cover_near(p, 1.5, 1.25, _buf)
		if not _buf.is_empty():
			return true
	_buf2.clear()
	if sense.has_method("footprints_near"):
		sense.footprints_near(p, COVER_AT_M, _buf2)
		return not _buf2.is_empty()
	return false


# ==============================================================================
#  STADTREGELN (8.4, je Regel mit city_p je Entscheid; auf TYCHO ohne Wirkung, auf OPEN CITY aktiv)
# ==============================================================================

## PAKET BTS (2026-11-24), Vertrag 2.2: GESUCHT → untertauchen (lead.set_hide), sonst lead.clear_hide. Frist, Abbruch und Zeugenregel
## (hide_max_s, PINGED/HIT/SEEN, SD/LAST TWO, Versteck nur im Haus oder ohne Zeugen, Sperre hide_again_s) stehen in squad_lead.set_hide.
func city(now_ms: int) -> void:
	var c: Dictionary = _dict(lead.sense, "city", [lead.player])
	if c.is_empty():
		return
	var public := float(c.get("public", 0.0))
	lead.public_now = public
	var police_near := false
	var police = c.get("police", [])
	if police is Array:
		for pp in (police as Array):
			if pp is Vector3 and _flat(pp, lead.center) <= lead.fx("police_m"):
				police_near = true
				break
	var wanted := bool(c.get("wanted", false))
	# JAGD+LEBEN (2026-11-24), K3: Fahndungsanzeige und gesehene Polizei für Notwehr, Ausweichen und den Versteckweg
	lead.wanted = wanted
	lead.police_pts = police if police is Array else []
	var hide_v: float = lead.fx("public_hide")   # E4a (2026-11-23), Vertrag E4 5.5: public_hide 0,3 aus BOT_FIXED
	var key := "%d|%d|%d" % [int(public >= hide_v), int(police_near), int(wanted)]
	if key != _city_key or now_ms - _city_ms > CITY_EPISODE_MS:
		var applies := public >= hide_v or police_near or wanted
		_city_key = key
		_city_ms = now_ms
		_city_obey = lead.roll() < float(lead.row.get("city_p", 0.8))
		_hide_roll = lead.is_level("hard") or (lead.level == "medium" and lead.roll() < 0.5)
		if applies and not _city_obey:
			_mistake("city", now_ms)   # Stadtblindheit = 1 − city_p (Z. 27/28)
	if not _city_obey:
		lead.walk_only = false
		lead.clear_hide()
		return
	# Polizei ≤ police_m in Sicht → gehen bzw. Waffe weg
	# JAGD+LEBEN (2026-11-24), K3: nur, solange nicht GESUCHT – GESUCHT schießt die Polizei auf Sicht: rennen, Waffe in der Hand
	# (die Haltung schießt zurück; Gehen und Wegstecken senken die Fahndung ab Stufe 2 nicht mehr)
	lead.walk_only = police_near and not wanted
	# Waffe weg in der Öffentlichkeit (≥ 0,3, mit Untergrenze ohne Kamera), ziehen erst ≤ 25 m vor Kontakt
	if not wanted and (public >= hide_v or police_near) and lead.any_drawn() and not in_fight \
			and not lead.contact_ahead(lead.fx("draw_ahead_m")):
		lead.req({"kind": "holster", "prio": 3, "why": "city"})
	# GESUCHT → untertauchen an einem HIDE-Punkt (HARD+, MEDIUM 50 %), bis die Stufe fällt
	if wanted and _hide_roll and not in_fight:
		lead.set_hide(int(c.get("stage", 0)))
	else:
		lead.clear_hide()


## Kein Feuer, wenn ein Zivilist ≤ civil_line_m neben der Linie oder ≥ 2 im Radius + 2 m um den Zielpunkt (EASY 50 %, MEDIUM+
## immer; −1 = unbekannt zählt wie 0). Würfel je Ziel und 2 s.
func _civil_block(now_ms: int, fp: Vector3) -> bool:
	if lead.public_now <= 0.0:
		return false
	if now_ms - _civil_ms > 2000:
		_civil_ms = now_ms
		_civil_ok = lead.level != "easy" or lead.roll() < 0.5
	if not _civil_ok:
		return false
	var s = lead.sense
	var n1 := int(s.civilians_near_line(lead.player, lead.center, fp, lead.fx("civil_line_m"))) \
			if s.has_method("civilians_near_line") else 0
	if n1 > 0:
		return true
	var n2 := int(s.civilians_near(lead.player, fp, lead.fx("civil_area_m"))) if s.has_method("civilians_near") else 0
	return n2 >= 2


## Auf belebten Plätzen nicht zuerst schießen (HARD+), höchstens selfdef_wait_s warten; unter Beschuss sofort.
## E4a (2026-11-23), Vertrag E4 5.5: belebt = public ≥ public_busy 0,6; city_weapon (IMPOSSIBLE) schießt auch nicht zuerst, solange der
## Feind in der Öffentlichkeit (≥ public_hide) steht – er soll zuerst schießen (GESUCHT)
func _hold_first(now_ms: int, fp: Vector3) -> bool:
	if not lead.is_level("hard") or not _city_obey:
		return false
	var busy: bool = lead.public_now >= lead.fx("public_busy")
	if not busy and bool(lead.row.get("city_weapon", false)) and fp.is_finite():
		busy = float(lead.public_at(fp)) >= lead.fx("public_hide")
	if not busy:
		return false
	for a in lead.own_list:
		if now_ms - _last_hit(a, now_ms) < 4000:
			return false
	if _hold_first_until == 0:
		_hold_first_until = fight_start + int(float(lead.row.get("selfdef_wait_s", 15.0)) * 1000.0)
	return now_ms < _hold_first_until


# ==============================================================================
#  POLIZEI UND STADT (JAGD+LEBEN (2026-11-24), K3 – STAR PLAZA FFA4: 7 von 9 Agententoden durch Polizei/Stadt, Ziel ≤ 35 %)
#  Ehrlich: die eigene Fahndungsanzeige (sense.city.wanted), Polizei, die eigene Agenten gerade sehen (sense.city.police), und
#  Treffer, deren Schütze zu sehen war (sense.under_fire: Team 0 = Stadt). Zurückgeschossen wird über die Haltung der Agenten
#  (agent_stance: wer trifft oder auf sie feuert) – dafür bleibt der Trupp stehen bzw. geht in Deckung, statt weiterzurennen.
# ==============================================================================

## Kein erster Schuss, solange Polizei Zeuge wäre (≤ COP_WITNESS_M an einem eigenen Agenten oder am Ziel) und der Platz noch nicht
## GESUCHT ist – „ohne Not“: kein eigener Treffer in 4 s, Feind nicht ≤ NEAR_FOE_M, keine SUDDEN DEATH, höchstens COP_HOLD_MS je Gefecht.
## Währenddessen ein Schritt weg von der Polizei (Deckung zum Feind bevorzugt). Stadtblindheit (city_p) wie jede Stadtregel.
func _police_hold(now_ms: int, fp: Vector3) -> bool:
	if lead.wanted or not _city_obey:
		return false
	var c: Dictionary = _dict(lead.sense, "city", [lead.player])
	if c.is_empty() or bool(c.get("wanted", false)):
		return false
	var cop := Vector3.INF
	var police = c.get("police", [])
	if police is Array:
		for pp in (police as Array):
			if not (pp is Vector3):
				continue
			if _near_own(pp, COP_WITNESS_M) or (fp.is_finite() and _flat(pp, fp) <= COP_WITNESS_M):
				cop = pp
				break
	if not cop.is_finite():
		return false
	if fp.is_finite() and _near_own(fp, NEAR_FOE_M):
		return false
	for a in lead.own_list:
		if now_ms - _last_hit(a, now_ms) < 4000:
			return false
	if bool(_dict(lead.sense, "score", []).get("sd", false)):
		return false
	if _cop_hold_until == 0:
		_cop_hold_until = fight_start + COP_HOLD_MS
	if now_ms >= _cop_hold_until:
		return false
	if not _cop_held:
		_cop_held = true
		cop_holds += 1
	_cop_step_away(now_ms, cop, fp)
	return true


## Ein Schritt COP_AWAY_M weg von der Polizei (höchstens alle COP_AWAY_GAP_MS): Deckung gegen den Feind nahe dem Punkt, sonst der Punkt
func _cop_step_away(now_ms: int, cop: Vector3, fp: Vector3) -> void:
	if now_ms - _cop_away_ms < COP_AWAY_GAP_MS or not lead.can_move() or not lead.center.is_finite():
		return
	var away := Vector3(lead.center.x - cop.x, 0.0, lead.center.z - cop.z)
	if away.length() < 0.5:
		return
	var pt: Vector3 = lead.center + away.normalized() * COP_AWAY_M
	var spot := cover_spot(pt, fp, "sector", [])
	if spot.is_finite() and _flat(spot, pt) <= SEEK_COVER_M and _flat(spot, cop) > _flat(lead.center, cop):
		pt = spot
	if not lead.in_lane(pt) or lead.upper_level(pt):
		return
	_cop_away_ms = now_ms
	if lead.req({"kind": "move", "point": pt, "run": true, "prio": 2, "why": "police away"}):
		cop_away += 1


## Notwehr gegen Polizei/Stadt (squad_lead._think, nur ohne Agentengefecht): ein eigener Agent wurde in den letzten CITY_FIRE_MS von
## einem sichtbaren Schützen ohne Spielerseite getroffen (nach dem Reaktionsverzug wie jeder eigene Treffer) → Waffe ziehen, Getroffene
## in Deckung zum Schützen, wer rennt, bleibt stehen (die Haltung schießt nur im Stehen/Gehen zurück); der Auftrag ruht. Nach
## CITY_STAND_MS am Stück: abbrechen und weg (Polizeisicht meiden, evade_police), bis die Treffer CITY_FIRE_MS ruhen.
## true = Notwehr läuft (der Auftrag ruht in diesem think)
func defend_city(now_ms: int) -> bool:
	var newest := -100000
	var from := Vector3.INF
	for a in lead.own_list:
		var uf: Dictionary = _dict(lead.sense, "under_fire", [a.get("node")])
		var t := mini(int(uf.get("t_ms", -100000)), now_ms)   # Signaluhr kann dem think bis 250 ms voraus sein (wie _last_hit)
		var fr: Variant = uf.get("from", Vector3.INF)
		if int(uf.get("team", 0)) != 0 or not (fr is Vector3) or not (fr as Vector3).is_finite():
			continue
		if t > newest:
			newest = t
			from = fr
	var react := _hit_react_ms()
	if newest < 0 or now_ms - newest > CITY_FIRE_MS + react:
		_cityfire_since = -1
		return false
	if now_ms - newest < react:
		return _cityfire_since >= 0   # Reaktionsverzug: eine laufende Notwehr bleibt, eine neue beginnt erst danach
	if now_ms < _cityfire_block:
		return false
	if _cityfire_since < 0:
		_cityfire_since = now_ms
		city_defends += 1
	if now_ms - _cityfire_since > CITY_STAND_MS:
		_cityfire_since = -1
		_cityfire_block = now_ms + CITY_FIRE_MS
		city_breaks += 1
		return false
	if not lead.all_drawn():
		lead.req({"kind": "draw", "prio": 1, "why": "city fire"})
	if now_ms >= _cover_until and now_ms - _cover_plan_ms >= COVER_AGAIN_MS:
		_plan_cover(now_ms, from)
	_cover_step(now_ms)
	if now_ms >= _cover_until and lead.mean_speed() > RUN_SPEED and lead.can_move():
		var still: Array = []
		for nd in lead.nodes_list:
			if not _busy(nd):
				still.append(nd)
		if not still.is_empty():
			lead.req({"kind": "stop", "agents": still, "prio": 1, "why": "city fire"})
	return true


## GESUCHT und Polizei ≤ EVADE_NEAR_M in Sicht, ohne Gefecht und ohne Stadt-Treffer: aus der Polizeisicht gehen – EVADE_M weg von der
## Polizei, Deckung gegen sie bevorzugt; der Auftrag ruht EVADE_GAP_MS, dann neu prüfen. Stadtregel mit city_p (EASY oft blind).
## true = Ausweichzug läuft
func evade_police(now_ms: int) -> bool:
	if now_ms < _evade_until:
		return true
	if not lead.wanted or not _city_obey or in_fight or not lead.center.is_finite():
		return false
	var cops: Vector3 = Vector3.ZERO
	var n := 0
	for pp in lead.police_pts:
		if pp is Vector3 and _flat(pp, lead.center) <= EVADE_NEAR_M:
			cops += pp
			n += 1
	if n == 0 or not lead.can_move():
		return false
	cops /= float(n)
	var away := Vector3(lead.center.x - cops.x, 0.0, lead.center.z - cops.z)
	if away.length() < 0.5:
		away = Vector3(1.0, 0.0, 0.0)
	var pt: Vector3 = lead.center + away.normalized() * EVADE_M
	var spot := cover_spot(pt, cops, "sector", [])
	if spot.is_finite() and _spot_prot and _flat(spot, cops) > _flat(lead.center, cops):
		pt = spot
	pt = lead.clamp_lane(pt)
	if lead.upper_level(pt):
		return false
	if lead.req({"kind": "move", "point": pt, "run": true, "prio": 2, "why": "evade police"}):
		_evade_until = now_ms + EVADE_GAP_MS
		evades += 1
		return true
	return false


## Notwehr gegen Stadt oder Ausweichzug läuft (squad_lead._idle_why: Grund „city“)
func city_busy(now_ms: int) -> bool:
	return _cityfire_since >= 0 or now_ms < _evade_until


# ==============================================================================
#  MESSUNG
# ==============================================================================

## cover_share: Zeit unter Beschuss in hoher Deckung / Zeit unter Beschuss (je Agent, think-genau)
func measure(now_ms: int, dt: float) -> void:
	if dt <= 0.0:
		return
	for a in lead.own_list:
		var t := _last_hit(a, now_ms)
		if now_ms - t <= UNDER_FIRE_MS:
			fire_s += dt
			if in_cover(a.get("pos", Vector3.INF)):
				cover_s += dt


func cover_share() -> float:
	return cover_s / fire_s if fire_s > 0.0 else -1.0


## Messwerte des Gefechtsteils für lead.probe()
func measures() -> Dictionary:
	return {"focus": str(lead.row.get("focus", "")), "focus_ttk": ttk, "shooters_on_target": shooters, "medikit_hp": kit_lp,
		"dodges": dodges, "warnings": warns, "cover_share": cover_share(), "cover_s": cover_s, "fire_s": fire_s,
		"bursts": bursts, "burst_gaits": gaits, "err_budget": _err_budget,
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K18: Diagnose Feuertor, Linie suchen, Deckung, erste Salve je Gefecht
		"empty_groups": empty_groups, "no_range": no_range, "no_sight": no_sight, "seek_moves": seek_moves,
		"cover_plans": cover_plans, "first_fire_s": first_fire_s,
		# E4a (2026-11-23), Vertrag E4 2 (1b)/(2a)/(3)/3.5
		"friend_steps": friend_steps, "long_steps": long_steps, "step_waits": step_waits, "kit_now": kit_now,
		"off_target": off_target,
		# JAGD+LEBEN (2026-11-24), K3: Polizei-Zeugen gehalten, Schritte weg, Notwehr gegen Stadt (abgebrochen), Ausweichzüge als GESUCHT
		"cop_holds": cop_holds, "cop_away": cop_away, "city_defends": city_defends, "city_breaks": city_breaks,
		"evades": evades}


# ==============================================================================
#  INTERN
# ==============================================================================

func _own_by_id(id: int) -> Dictionary:
	for a in lead.own_list:
		if int(a.get("id", 0)) == id:
			return a
	return {}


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
