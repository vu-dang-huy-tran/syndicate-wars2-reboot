extends RefCounted
## influence.gd – EINFLUSSKARTEN je PLANGRUPPE. VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 7.5, KONZEPT mp_ki 2.2/3.1.
## RefCounted, angelegt vom Kommandanten (skirmish_commander.gd) per load() je Plangruppe, aufgebaut 1 Hz im Reigen des Directors
## (höchstens ein Aufbau je Bild für alle Teams). Kein Knoten, kein class_name, keine Zufallszahl, KEINE Wegsuche, kein Zugriff auf
## Figuren: Feinde kommen NUR als Einträge aus sense.foes_for(Gruppen-MAIN) herein (Verzug und Gedächtnis dieses Platzes), eigene
## Agenten als Einträge aus sense.own / sense.mates (nur Lagen). Ohne Graph bleibt alles leer.
##
## Felder je Graphknoten (PackedFloat32Array, Länge = Knotenzahl):
##   danger   Gefahr: Σ über bekannte und vermutete Feinde  w · DPS-Anteil · Abfall(Wegzeit) – Wegzeit aus der Zeittafel tt
##            (tac_graph.time_between; ohne tt Luftlinie / 6 m/s). Ein sichtbarer Feind mit Uzi am eigenen Knoten ≈ 1,0; die
##            Truppführer lesen ≥ 0,3 als „Gefahr“. Erinnerungen zählen halb und verblassen.
##   control  eigene minus fremde Nähe (−n … +n)
##   sight    Einsehbarkeit (S7 expo) × Gefahr (auf 1 gekappt)
##   unknown  Zeit seit eigener Sicht auf den Knoten, 0..1 (60 s = 1); Sicht aus S7 visible_from, ohne S7 ≤ 32 m
##   public   Öffentlichkeit: Graph public_of × Stadtfaktor der Partie (E4a (2026-11-23), Vertrag E4 5.5; vorher 0)
##   danger   … dazu die STATISCHE Gefahr des Kartenlesers (danger_of: Wasser, Schützengassen, Zentralen); unter FACTIONS: ALIGNED die
##            Zentralen nach der eigenen Platz-Fraktion (vom Director): eigene/ALLIES 0, ENEMIES 1,0 mit Auslauf × aligned_halo
## edge_mul(α, γ): je Kante 1 + α·sight + γ·danger (Mittel der beiden Enden) für tac_graph.route.

const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const GameRules = preload("res://scripts/data/game_rules.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")   # E4a (2026-11-23): nur ALLIES/ENEMIES (B14)

const RUN_SPEED := 6.0               # Luftlinie / 6 m/s ohne Zeittafel (= gerannt, Config.AGENT_SPEED)
const FALL_S := 8.0                  # Abfall der Gefahr/Nähe über die Wegzeit: 0 s → 1, ≥ FALL_S → 0 (*Startwert*, ≈ 48 m)
const MEMORY_W := 0.5                # Erinnerung zählt so viel wie eine Sichtung …
const MEMORY_FADE_S := 20.0          # … und verblasst über so viele Sekunden
const MEMORY_MOVE_S := 5.0           # eine Erinnerung darf so viele Sekunden näher gekommen sein (Wegzeit − Alter)
const FOES_MAX := 8                  # höchstens so viele Feindeinträge je Aufbau (sichtbare zuerst, dann jüngste Erinnerung)
const OWN_MAX := 12
const UNKNOWN_FULL_S := 60.0
const SIGHT_NEAR_M := 32.0           # ohne S7: eigene Sicht so weit (= Nebelkreis)
const DPS_MIN := 0.5                 # DPS-Anteil gegenüber der Uzi, gekappt
const DPS_MAX := 2.0
const DANGER_CAP := 3.0              # edge_mul: Gefahr je Kante höchstens so viel
# E4a (2026-11-23), Vertrag E4 5.1/5.5: Zentralen wie der Kartenleser (Kreis r = 1,0, Auslauf HQ_HALO_M = 0,5)
const HQ_HALO_M := 12.0
const COPS_MAX := 6                  # JAGD+LEBEN (2026-11-24), K3: höchstens so viele Polizei-Einträge je Aufbau

var danger := PackedFloat32Array()
var control := PackedFloat32Array()
var sight := PackedFloat32Array()
var unknown := PackedFloat32Array()
var public := PackedFloat32Array()
## JAGD+LEBEN (2026-11-24), K3: Polizei-Schicht (erinnerte, selbst gesehene Polizei vom Kommandanten, Gewicht je Eintrag). Zählt in
## edge_mul (Wege) und danger_at (Zielwahl des Kommandanten), NICHT im Feld danger, das die Truppführer lesen (sonst Sprünge statt Rennen)
var police := PackedFloat32Array()

var _graph: Object = null
var _team := 0
var _n := 0
var _pos := PackedVector3Array()
var _ea := PackedInt32Array()
var _eb := PackedInt32Array()
var _expo := PackedFloat32Array()
var _tt := PackedFloat32Array()
var _use_tt := false
var _has_tb := false
var _has_vis := false
var _has_near := false
var _seen_ms := PackedInt32Array()   # je Knoten: Bot-Uhr der letzten eigenen Sicht (−1 = nie)
var _built := false
var _built_ms := -1
var _mul_key := Vector2(-1.0, -1.0)
var _mul := PackedFloat32Array()
var _dps_uzi := 1.0
var _dps_cache := {}                 # Waffen-Id -> DPS-Anteil
# E4a (2026-11-23), Vertrag E4 5.5
var _city_f := 1.0                   # Stadtfaktor der Partie (off 0 · calm 0,6 · full 1,0)
var _faction := ""                   # eigene Platz-Fraktion (nur unter ALIGNED gesetzt, vom Director über den Kommandanten)
var _halo := 1.5                     # aligned_halo
var _static := PackedFloat32Array()  # statische Gefahr je Knoten (gewichtet)
var _zones_n := -1                   # Zahl der Zentralen beim letzten Aufbau der statischen Schicht (add_hq_zones kommt bei GO)
var _st := {"builds": 0, "us_total": 0, "us_max": 0, "frames": 0, "foes_used": 0, "nodes": 0, "tt": false,
		"cops_used": 0}   # JAGD+LEBEN (2026-11-24), K3: Polizei-Einträge des letzten Aufbaus


func setup(graph: Object, team: int) -> void:
	_team = team
	_graph = graph if graph != null and is_instance_valid(graph) else null
	_n = 0
	if _graph != null:
		var np: Variant = _graph.get("node_pos")
		if np is PackedVector3Array:
			_pos = np
			_n = _pos.size()
		var a: Variant = _graph.get("edge_a")
		var b: Variant = _graph.get("edge_b")
		if a is PackedInt32Array and b is PackedInt32Array and (a as PackedInt32Array).size() == (b as PackedInt32Array).size():
			_ea = a
			_eb = b
		var ex: Variant = _graph.get("expo")
		if ex is PackedFloat32Array and (ex as PackedFloat32Array).size() == _n:
			_expo = ex
		var tt: Variant = _graph.get("tt")
		if tt is PackedFloat32Array and _n > 0 and (tt as PackedFloat32Array).size() == _n * _n:
			_tt = tt
			_use_tt = true
		# VS PC 1.0 (E3) (2026-11-23), Integration: ohne Zeittafel liefert time_between immer INF – dann gleich die Luftlinie
		_has_tb = _use_tt and _graph.has_method("time_between")
		_has_vis = _graph.has_method("visible_from")
		_has_near = _graph.has_method("nearest_place")
	_st["nodes"] = _n
	_st["tt"] = _use_tt
	# Felder einzeln (Packed-Arrays wären in einer Liste Kopien)
	danger.resize(_n)
	danger.fill(0.0)
	control.resize(_n)
	control.fill(0.0)
	sight.resize(_n)
	sight.fill(0.0)
	unknown.resize(_n)
	unknown.fill(1.0)
	public.resize(_n)
	public.fill(0.0)
	police.resize(_n)
	police.fill(0.0)
	_seen_ms.resize(_n)
	_seen_ms.fill(-1)
	_dps_uzi = maxf(_dps_raw("uzi"), 0.001)
	_static.resize(_n)
	_static.fill(0.0)


## E4a (2026-11-23), Vertrag E4 5.5: Stadt der Partie und eigene Platz-Fraktion (faction "" = NEUTRAL: alle Zentralen wie der Leser).
## Rechnet public und die statische Gefahr neu (einmal; Zentralen nach add_hq_zones erneut beim nächsten Aufbau).
func set_city(factor: float, faction: String, halo: float) -> void:
	_city_f = clampf(factor, 0.0, 1.0)
	_faction = faction
	_halo = maxf(halo, 1.0)
	_zones_n = -1
	_static_layer()


## Gewichtete Gefahr der Zentralen an einem Knoten für eine Platz-Fraktion (Probe 13 C; "" = NEUTRAL wie der Leser)
func hq_weight_at(node: int, faction: String) -> float:
	if node < 0 or node >= _n or _graph == null or not _graph.has_method("hq_zones"):
		return 0.0
	var zs: Variant = _graph.call("hq_zones")
	return _hq_at(_pos[node], zs if zs is Array else [], faction)


## Aufbau (1 Hz, Director-Reigen): view = sense.foes_for(Gruppen-MAIN, now) (NUR LESEN), own = Einträge mit "pos" (eigene Agenten
## der Gruppe und Teamkameraden), now_ms = Bot-Uhr. O(Knoten × Feinde), keine Suche.
func build(view: Array, own: Array, now_ms: int, cops: Array = []) -> void:
	if _n <= 0:
		return
	var t0 := Time.get_ticks_usec()
	_static_layer()   # E4a (2026-11-23): nur neu, wenn sich die Zahl der Zentralen geändert hat
	danger.fill(0.0)
	control.fill(0.0)
	# JAGD+LEBEN (2026-11-24), K3: Polizei-Schicht aus den Einträgen des Kommandanten [{"pos", "w"}] (nur Lagen, keine Knoten)
	police.fill(0.0)
	var n_cops := 0
	for c in cops:
		if n_cops >= COPS_MAX:
			break
		if not (c is Dictionary):
			continue
		var cp: Variant = (c as Dictionary).get("pos")
		var cw := float((c as Dictionary).get("w", 0.0))
		if not (cp is Vector3) or not (cp as Vector3).is_finite() or cw <= 0.0:
			continue
		n_cops += 1
		_spread_cop(cp, cw)
	_st["cops_used"] = n_cops
	# Feinde: sichtbare zuerst, dann die jüngsten Erinnerungen (höchstens FOES_MAX)
	var picked: Array = []
	for pass_visible in [true, false]:
		for e in view:
			if picked.size() >= FOES_MAX:
				break
			var ed: Dictionary = e
			if bool(ed.get("dead", false)) or bool(ed.get("visible", false)) != pass_visible:
				continue
			picked.append(ed)
	_st["foes_used"] = picked.size()
	for ed in picked:
		var pos: Vector3 = ed.get("pos", Vector3.INF)
		if not pos.is_finite():
			continue
		var w := 1.0
		var slack := 0.0
		if not bool(ed.get("visible", false)):
			var age_s := maxf(0.0, float(now_ms - int(ed.get("seen_ms", now_ms))) / 1000.0)
			w = MEMORY_W * clampf(1.0 - age_s / MEMORY_FADE_S, 0.0, 1.0)
			slack = minf(age_s, MEMORY_MOVE_S)
		if w <= 0.0:
			continue
		w *= _dps_share(str(ed.get("weapon", "")), bool(ed.get("drawn", true)))
		_spread(pos, w, slack, true, 1.0)
		_spread(pos, 1.0 if bool(ed.get("visible", false)) else 0.5, slack, false, -1.0)
	# eigene Nähe und eigene Sicht
	var n_own := 0
	for o in own:
		if n_own >= OWN_MAX:
			break
		var od: Dictionary = o
		var p: Vector3 = od.get("pos", Vector3.INF)
		if not p.is_finite() or od.get("alive", true) == false:
			continue
		n_own += 1
		_spread(p, 1.0, 0.0, false, 1.0)
		_mark_seen(p, now_ms)
	for i in _n:
		danger[i] += _static[i]   # E4a (2026-11-23), Vertrag E4 5.5: statische Gefahr (Wasser, Gassen, Zentralen gewichtet)
		var ex := _expo[i] if _expo.size() == _n else 0.5
		sight[i] = ex * minf(danger[i], 1.0)
		var s := _seen_ms[i]
		unknown[i] = 1.0 if s < 0 else clampf(float(now_ms - s) / (UNKNOWN_FULL_S * 1000.0), 0.0, 1.0)
	_built = true
	_built_ms = now_ms
	_mul_key = Vector2(-1.0, -1.0)
	var us := Time.get_ticks_usec() - t0
	_st["builds"] += 1
	_st["frames"] += 1
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)


## Kantengewichte für tac_graph.route: je Kante 1 + α·sight + γ·danger (Mittel der beiden Enden, Gefahr gekappt). Leer ohne Graph
## oder vor dem ersten Aufbau (route rechnet dann ohne Gewichte). Zwischengespeichert je (α, γ) bis zum nächsten Aufbau.
func edge_mul(alpha: float, gamma: float) -> PackedFloat32Array:
	if _n <= 0 or not _built or _ea.is_empty():
		return PackedFloat32Array()
	var key := Vector2(alpha, gamma)
	if key == _mul_key and _mul.size() == _ea.size():
		return _mul
	var m := PackedFloat32Array()
	m.resize(_ea.size())
	for e in _ea.size():
		var a := _ea[e]
		var b := _eb[e]
		var sg := 0.0
		var dg := 0.0
		if a >= 0 and a < _n and b >= 0 and b < _n:
			sg = (sight[a] + sight[b]) * 0.5
			# JAGD+LEBEN (2026-11-24), K3: Wege meiden auch die Polizei-Schicht
			dg = minf((danger[a] + danger[b] + police[a] + police[b]) * 0.5, DANGER_CAP)
		m[e] = 1.0 + alpha * sg + gamma * dg
	_mul = m
	_mul_key = key
	return _mul


## Gefahr an einem Knoten (0 ohne Graph oder vor dem ersten Aufbau) – für die Zielwahl des Kommandanten mit der Polizei-Schicht
## (JAGD+LEBEN (2026-11-24), K3)
func danger_at(node: int) -> float:
	if node < 0 or node >= danger.size():
		return 0.0
	return danger[node] + (police[node] if node < police.size() else 0.0)


func is_built() -> bool:
	return _built


func stats() -> Dictionary:
	var out := _st.duplicate()
	out["built_ms"] = _built_ms
	return out


# ==============================================================================
#  INTERN
# ==============================================================================

## E4a (2026-11-23), Vertrag E4 5.5: public = Graph public_of × Stadtfaktor; statische Gefahr = danger_of (Leser, Zentralen ungewichtet)
## − Zentralen ungewichtet + Zentralen gewichtet nach der eigenen Platz-Fraktion. Ohne Abfragen bleibt alles 0. O(Knoten × Zentralen).
func _static_layer() -> void:
	if _graph == null or _n <= 0:
		return
	var zs: Array = []
	if _graph.has_method("hq_zones"):
		var z: Variant = _graph.call("hq_zones")
		if z is Array:
			zs = z
	if zs.size() == _zones_n:
		return
	_zones_n = zs.size()
	var has_pub := _graph.has_method("public_of")
	var has_st := _graph.has_method("danger_static_of")   # statisch OHNE Zentralen (KARTE 5.1); sonst danger_of − Zentralen neutral
	var has_dg := _graph.has_method("danger_of")
	for i in _n:
		public[i] = float(_graph.call("public_of", i)) * _city_f if has_pub else 0.0
		var d := 0.0
		if has_st:
			d = float(_graph.call("danger_static_of", i)) + _hq_at(_pos[i], zs, _faction)
		elif has_dg:
			d = float(_graph.call("danger_of", i))
			if _faction != "" and not zs.is_empty():
				d = maxf(d - _hq_at(_pos[i], zs, ""), 0.0) + _hq_at(_pos[i], zs, _faction)
		_static[i] = clampf(d, 0.0, 1.0)


## Gefahr der Zentralen an p: NEUTRAL (faction "") Kreis r = 1,0, Auslauf HQ_HALO_M = 0,5; ALIGNED: Zone der eigenen Fraktion oder
## ihrer ALLIES = 0, Zone einer Fraktion in ENEMIES = 1,0 im Kreis und 0,5 im Auslauf × aligned_halo, sonst wie NEUTRAL. Größter Wert.
func _hq_at(p: Vector3, zs: Array, faction: String) -> float:
	var best := 0.0
	var ally := str(PlayerFaction.ALLIES.get(faction, "")) if faction != "" else ""
	var foes: Array = PlayerFaction.ENEMIES.get(faction, []) if faction != "" else []
	for z in zs:
		if not (z is Dictionary):
			continue
		var zd: Dictionary = z
		var zp: Variant = zd.get("pos")
		if not (zp is Vector3):
			continue
		var key := str(zd.get("faction", ""))
		var r := float(zd.get("r", 24.0))
		var halo := float(zd.get("halo", HQ_HALO_M))
		if faction != "":
			if key == faction or (ally != "" and key == ally):
				continue
			if foes.has(key):
				halo *= _halo
		var d := Vector2(p.x - (zp as Vector3).x, p.z - (zp as Vector3).z).length()
		if d <= r:
			best = maxf(best, 1.0)
		elif d <= r + halo:
			best = maxf(best, 0.5)
	return best


## Wert w · Abfall(Wegzeit − slack) vom Ort pos auf jeden Knoten addieren (sign ±1) – in danger (to_danger) bzw. control. Die
## Felder werden direkt geschrieben: als Parameter kämen Packed-Arrays als Kopie an (wie tac_graph.search).
func _spread(pos: Vector3, w: float, slack: float, to_danger: bool, sign_v: float) -> void:
	var src := _node_of(pos)
	var k := sign_v * w
	var inv := 1.0 / FALL_S
	for i in _n:
		var t := 0.0
		if src >= 0 and _use_tt:
			t = _tt[src * _n + i]
		elif src >= 0 and _has_tb:
			# grober Vorfilter über die Luftlinie, dann die Abfrage der Zeittafel
			if pos.distance_to(_pos[i]) / RUN_SPEED - slack >= FALL_S * 1.5:
				continue
			t = float(_graph.call("time_between", src, i))
			if not is_finite(t):
				t = pos.distance_to(_pos[i]) / RUN_SPEED
		else:
			t = pos.distance_to(_pos[i]) / RUN_SPEED
		t -= slack
		if t >= FALL_S:
			continue
		var v := k * (1.0 - maxf(t, 0.0) * inv)
		if to_danger:
			danger[i] += v
		else:
			control[i] += v


## JAGD+LEBEN (2026-11-24), K3: ein Polizei-Eintrag in die Schicht police – Abfall über die Wegzeit wie _spread (ohne Spielraum)
func _spread_cop(pos: Vector3, w: float) -> void:
	var src := _node_of(pos)
	var inv := 1.0 / FALL_S
	for i in _n:
		var t := 0.0
		if src >= 0 and _use_tt:
			t = _tt[src * _n + i]
		elif src >= 0 and _has_tb:
			if pos.distance_to(_pos[i]) / RUN_SPEED >= FALL_S * 1.5:
				continue
			t = float(_graph.call("time_between", src, i))
			if not is_finite(t):
				t = pos.distance_to(_pos[i]) / RUN_SPEED
		else:
			t = pos.distance_to(_pos[i]) / RUN_SPEED
		if t >= FALL_S:
			continue
		police[i] += w * (1.0 - maxf(t, 0.0) * inv)


## Eigene Sicht: Knoten, die vom Knoten der Lage aus sichtbar sind (S7), sonst alle ≤ SIGHT_NEAR_M
func _mark_seen(pos: Vector3, now_ms: int) -> void:
	var src := _node_of(pos)
	if src >= 0:
		_seen_ms[src] = now_ms
	if src >= 0 and _has_vis:
		var vis: Variant = _graph.call("visible_from", src)
		if vis is PackedInt32Array and not (vis as PackedInt32Array).is_empty():
			for j in (vis as PackedInt32Array):
				if j >= 0 and j < _n:
					_seen_ms[j] = now_ms
			return
	var r2 := SIGHT_NEAR_M * SIGHT_NEAR_M
	for i in _n:
		if pos.distance_squared_to(_pos[i]) <= r2:
			_seen_ms[i] = now_ms


func _node_of(pos: Vector3) -> int:
	if _graph == null:
		return -1
	if _has_near:
		return int(_graph.call("nearest_place", pos))
	return int(_graph.call("place_at", pos))


## DPS-Anteil einer gesehenen Waffe gegenüber der Uzi (DPS = Schaden / Takt × game_rules-FACTOR), gekappt; weggesteckt × 0,7
func _dps_share(weapon: String, drawn: bool) -> float:
	var share := 1.0
	if weapon != "":
		if _dps_cache.has(weapon):
			share = float(_dps_cache[weapon])
		else:
			share = clampf(_dps_raw(weapon) / _dps_uzi, DPS_MIN, DPS_MAX)
			_dps_cache[weapon] = share
	return share if drawn else share * 0.7


static func _dps_raw(weapon: String) -> float:
	var s: Dictionary = WeaponStats.of(weapon)
	var iv := maxf(float(s.get("interval", 0.5)), 0.05)
	return float(s.get("damage", 10.0)) / iv * GameRules.factor(weapon)
