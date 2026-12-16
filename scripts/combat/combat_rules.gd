extends Node
## combat_rules.gd – REGELN IM GEFECHT FÜR DAS GANZE SPIEL (EIN REGELWERK (E-R) (2026-11-23), VERTRAG 2, 4.3).
## Aus scripts/net/versus_combat.gd (Versus 0.9 (E1) (2026-11-22), „VersusCombat“) – EIN REGELWERK (E-R) (2026-11-23): dieselben
## Regeln in JEDEM Modus (Kampagne, Free Roam, Koop, Versus). Kind von main, Name „CombatRules“, auf dem Rechner, der die Regeln
## rechnet (Einzelspieler und Host; beim Mitspieler entsteht der Knoten nicht). main legt ihn in _build_world an und ruft
## setup(main, net). Werte aus scripts/data/game_rules.gd (preload), Zugang je Modus aus scripts/data/modes.gd (preload).
## setup hängt sich als Feld `combat_rules` an combat, weapon_drops, sentries, followers und remote_bombs (Gegenprobe: fehlt das Feld,
## warnt setup einmal je System und zählt stats().wiring_missing) und als Agent.rules_hook an jeden Schaden an combat vorbei.
## Paarregeln (pair) gelten nur für Treffer eines Agenten oder Gefolgsmanns einer Seite auf einen Agenten einer FEINDLICHEN Seite und
## nur, solange es mindestens zwei Seiten gibt (multi_side, aus squads_changed). Für alle Seiten gelten: Eigenbeschuss auf Direktwegen
## × FRIENDLY_FACTOR (own_side), Insassen-Deckel (A21, mit Besitzer nur im Paar), Raketenwarnung auch vor NPC-Raketen (missile_warn),
## Medikit UNDER FIRE (nur mit fremder Seite), Zugang je Modus (denied/is_denied_id) und die Todesmeldung agent_down (Rückblick).
## Aufgezeichnet wird JEDER Treffer auf einen Spieler-Agenten (rec 3.2) für KILL FEED, Rückblick, UNDER FIRE und Protokoll.
## Kosten: nur bei Treffern, LOCK-Abfragen (Strahl nur mit zwei Seiten) und im tick (Uhrvergleich, 4-Hz-Todesabfrage über die
## Agenten). Kein print je Bild, keine Zufallszahl, keine neue ID (nur NetIds.of/find).

signal hit_recorded(rec: Dictionary)     # jeder Treffer auf einen Spieler-Agenten (3.2)
signal lock_changed(shooter, target, on: bool, muzzle: Vector3)
signal warned(agent, kind: String, on: bool, seconds: float, from: Vector3)   # kind "missile"; "lock" läuft über lock_changed
## EIN REGELWERK (E-R) (2026-11-23): ein Spieler-Agent ist gefallen (genau einmal je Tod, aus tick mit höchstens 4 Hz).
## d = {"victim": NetId, "vp", "killer": NetId|0, "kp": Spieler|0, "kid": Hex|"", "cause": "agent"|"follower"|"npc"|"city", "role",
##      "w", "dist", "hits", "span", "head", "anon"}
signal agent_down(d: Dictionary)

const GameRules = preload("res://scripts/data/game_rules.gd")
const Modes = preload("res://scripts/data/modes.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Agent = preload("res://scripts/characters/agent.gd")   # Agent.rules_hook (Schaden an combat vorbei)
const Names = preload("res://scripts/data/names.gd")         # Hex-Kennung eines NPC-Täters (wie target_info)

const RING_MS := 10000                  # Trefferring je Opfer: ältere Einträge fallen weg (3.2)
const BANNER_GAP_MS := 2000             # Zugangs-Banner höchstens so oft je Spieler (M5)
const BANNER_COLOR := Color(1.0, 0.45, 0.2)
const LOCK_MUZZLE_MOVE := 1.0           # R8: Mündung so weit gewandert -> lock_changed(on) erneut ...
const LOCK_MUZZLE_GAP_MS := 200         # ... höchstens 5 Hz
const WARN_SLACK_MS := 1500             # rec "warned": so lange nach Ablauf einer Warnung zählt sie noch (Flugzeit, Takt)
const DOWN_SCAN_MS := 250               # Todesabfrage (agent_down) höchstens 4 Hz
## G4: Direktwege des Eigenbeschusses (Kugel, Laser, Lanze, Flamme, Brand, Blitz/Wasser der Keule, Draht, Stich) – nie BLAST/CORE
const DIRECT_CTX := [GameRules.CTX_HIT, GameRules.CTX_BURN, GameRules.CTX_STAB]

var rules = GameRules                   # Verträglichkeit (MatchVersus, Treiber lesen combat_rules.rules.X); hier überall GameRules.X
var mode := ""                          # main.game_mode beim setup (Modes.CAMPAIGN / FREE_ROAM / ELIMINATION)
var multi_side := false                 # mindestens zwei Seiten (Squads.side_count() >= 2) – sonst wirkt keine Paarregel
var _main = null
var _combat = null
var _reg_w: WeakRef = null              # Squads-Register, an dessen squads_changed dieser Knoten hängt
var _hits := {}                         # Opfer-NetId -> Array[rec] (Ring RING_MS)
var _locks := {}                        # instance_id des Gun -> {"agent", "target", "lock_t", "shot", "seen", "muzzle", "sent"}
var _warned_by := {}                    # Opfer-instance_id -> {Schützen-instance_id: bis ms} (rec "warned")
var _stun := {}                         # Opfer-instance_id -> Beginn seines Betäubungsfensters (ms, R4)
var _banner_ms := {}                    # Spieler -> letztes Zugangs-Banner (ms)
var _fogged := {}                       # Objekt-NetId -> true (set_object_fogged, A5)
var _alive := {}                        # instance_id lebender Spieler-Agenten (agent_down: lebend -> tot genau einmal)
var _down_ms := 0                       # letzte Todesabfrage (ms)
var _head = null                        # rifle_hit: Kopftreffer dieses Bilds auf diese Figur (rec "head")
var _head_frame := -1
var _frame_us := 0
var _via = null                         # Opfer, dessen Schaden gerade über combat._damage_walker läuft (on_damage -> on_apply)
var _st := {"us_total": 0, "us_max": 0, "frames": 0, "hits": 0, "locks": 0, "blocked": 0, "capped_r1": 0, "fall_marks": 0,
	"riders": 0, "rider_capped": 0, "warns": 0, "stab": 0, "stun_denied": 0, "us_lock": 0, "us_hit": 0,
	"external": 0, "ext_capped": 0, "wiring_missing": 0, "friendly": 0, "downs": 0}


func _init() -> void:
	name = "CombatRules"


## main = Spielwurzel (main.gd), _net = Sitzung (optional; Einzelspieler und Prüfstand ohne). Setzt das Feld combat_rules der fünf
## Systeme (mit Gegenprobe), Agent.rules_hook und hängt sich an squads_changed (multi_side).
func setup(main: Node, _net = null) -> void:
	_main = main
	var gm: Variant = main.get("game_mode") if main != null else null
	mode = str(gm) if gm != null else ""
	_combat = main.get("combat") if main != null else null
	if _combat == null:
		push_warning("CombatRules: Feld combat_rules fehlt in %s" % "combat")
		_st["wiring_missing"] += 1
		return
	# Schaden an combat vorbei (agent.apply_damage/take_hit) -> on_apply. Kein vs_keep_field_wall mehr (Spielfeldmauer:
	# destruction._scan_structure_parent, G8); gore.vs_fog setzt main._apply_sides_fog (Seiten-Nebel, M15).
	Agent.rules_hook = self
	var systems := _systems()
	for k in systems.keys():
		var sys = systems[k]
		if sys != null and is_instance_valid(sys):
			sys.set("combat_rules", self)
	# Gegenprobe (Logistik 9): ein fehlendes Feld schluckt set() still – je System einmal warnen und zählen
	for k in systems.keys():
		var sys = systems[k]
		if sys == null or not is_instance_valid(sys) or sys.get("combat_rules") != self:
			push_warning("CombatRules: Feld combat_rules fehlt in %s" % str(k))
			_st["wiring_missing"] += 1
	_connect_squads()
	_on_squads_changed()


func _exit_tree() -> void:
	if Agent.rules_hook == self:
		Agent.rules_hook = null   # ohne CombatRules wieder der alte Weg (agent.apply_damage)
	var reg = _reg_w.get_ref() if _reg_w != null else null
	if reg != null and is_instance_valid(reg) and reg.squads_changed.is_connected(_on_squads_changed):
		reg.squads_changed.disconnect(_on_squads_changed)
	_reg_w = null
	# Felder lösen, damit nichts mehr auf diesen Knoten zeigt (main räumt beim Szenenwechsel ab)
	if _combat != null and is_instance_valid(_combat):
		var systems := _systems()
		for k in systems.keys():
			var sys = systems[k]
			if sys != null and is_instance_valid(sys) and sys.get("combat_rules") == self:
				sys.set("combat_rules", null)


## Die fünf Systeme mit Feld combat_rules (Name -> Knoten oder null)
func _systems() -> Dictionary:
	var drops = _combat.get("weapon_drops")
	if drops == null and _main != null and is_instance_valid(_main):
		drops = _main.get("weapon_drops")
	return {"combat": _combat, "weapon_drops": drops, "sentries": _combat.get("sentries"), "followers": _combat.get("followers"),
		"remote_bombs": _combat.get("remote_bombs")}


## An squads_changed des Registers hängen (einmal; fehlt das Register noch, versucht es tick erneut)
func _connect_squads() -> void:
	if _reg_w != null and _reg_w.get_ref() != null:
		return
	_reg_w = null
	var reg = Squads.get_register()
	if reg == null:
		return
	if not reg.squads_changed.is_connected(_on_squads_changed):
		reg.squads_changed.connect(_on_squads_changed)
	_reg_w = weakref(reg)
	_on_squads_changed()


## Seitenzahl neu (squads_changed): multi_side; neue lebende Agenten für agent_down vormerken
func _on_squads_changed() -> void:
	multi_side = Squads.side_count() >= 2
	for a in Squads.all_agents():
		if a != null and is_instance_valid(a) and not a.is_dead and is_player_agent(a):
			_alive[a.get_instance_id()] = true


# ==============================================================================
#  SCHRANKEN
# ==============================================================================

## Agent (set_disguised) mit owner_player ≥ 1.
func is_player_agent(w) -> bool:
	if w == null or not (w is Object) or not is_instance_valid(w) or not (w as Object).has_method("set_disguised"):
		return false
	var p: Variant = (w as Object).get("owner_player")
	return p != null and int(p) >= 1


## Feindliches Paar: cause = Agent oder Gefolgsmann eines Spielers, victim = Spieler-Agent, verschiedene Teams (Squads.hostile).
## cause null, während eine ANONYME Explosion läuft (combat._anon_depth > 0): der Bombenbesitzer (combat._anon_owner).
## EIN REGELWERK (E-R) (2026-11-23): ohne zweite Seite sofort false (Kosten).
func pair(cause, victim) -> bool:
	if not multi_side:
		return false
	if (cause == null or (cause is Object and not is_instance_valid(cause))) and _combat != null and int(_combat._anon_depth) > 0:
		cause = _combat._anon_owner
	if cause == null or not (cause is Object) or not is_instance_valid(cause) or not is_player_agent(victim):
		return false
	if not ((cause as Object).has_method("set_disguised") or (cause as Object).get("persuaded_by") != null):
		return false
	return Squads.hostile(cause, victim)


## EIN REGELWERK (E-R) (2026-11-23), G4: Eigene Seite – cause (bei anonymer Explosion combat._anon_owner) ist Agent oder Gefolgsmann
## einer Seite, victim ein Spieler-Agent derselben Seite (Squads.same_side; auch cause == victim). Gilt mit jeder Seitenzahl.
func own_side(cause, victim) -> bool:
	if (cause == null or (cause is Object and not is_instance_valid(cause))) and _combat != null and int(_combat._anon_depth) > 0:
		cause = _combat._anon_owner
	if cause == null or not (cause is Object) or not is_instance_valid(cause) or not is_player_agent(victim):
		return false
	if not ((cause as Object).has_method("set_disguised") or (cause as Object).get("persuaded_by") != null):
		return false
	return Squads.same_side(cause, victim)


# ==============================================================================
#  SCHADEN (combat._damage_walker, direkt vor walker.apply_damage)
# ==============================================================================

## Rückgabe = abzuziehen. ctx = GameRules.CTX_* (combat übergibt 1 Explosion, 2 Kern, 3 Brand, 4 Stich, sonst 0).
func on_damage(walker, amount: float, shooter, weapon: String, ctx: int, knock := false) -> float:
	var t0 := Time.get_ticks_usec()
	if walker == null or not is_instance_valid(walker) or bool(walker.get("is_dead")):
		return amount
	var raw := amount
	var now := Time.get_ticks_msec()
	var cause = shooter if shooter != null and shooter is Object and is_instance_valid(shooter) else null
	var anon := false
	if cause == null and int(_combat._anon_depth) > 0:
		var owner = _combat._anon_owner
		if owner != null and owner is Object and is_instance_valid(owner):
			cause = owner
			anon = true
	var hostile := pair(cause, walker)
	var max_hp := float(walker.get("max_health"))
	if hostile:
		# Waffenfaktor nur für Schützen, die Spieler-Agenten sind, und nur mit genannter Waffe (Gefolge: keiner, A3)
		if weapon != "" and is_player_agent(cause):
			amount *= GameRules.factor(weapon)
		# R1: höchstens 95 % von max_health je Treffer – der tödliche Kern (CTX_CORE) ausgenommen
		if ctx != GameRules.CTX_CORE:
			var cap := GameRules.R1_MAX_SHARE * max_hp
			if amount > cap:
				amount = cap
				_st["capped_r1"] += 1
		# R5: Sturzmarke bei jedem feindlichen Treffer mit Wurf – mit Schaden nur KNOCK_FALL_CAP Rest (Folgeschaden ersetzt
		# keinen zweiten Treffer), ohne Schaden FALL_CAP; Waffe für den Eintrag des Folgeschadens (on_apply)
		if knock:
			_mark_fall(walker, cause, now, minf(GameRules.FALL_CAP, GameRules.KNOCK_FALL_CAP) if amount > 0.0 else -1.0,
				_weapon_name(weapon, cause))
	elif ctx in DIRECT_CTX and amount < max_hp and own_side(cause, walker) and not _combat.is_psycho(cause):
		# EIN REGELWERK (E-R) (2026-11-23), G4 Eigenbeschuss: Direktfeuer eines Agenten/Gefolgsmanns auf einen Agenten DERSELBEN
		# Seite (auch auf sich selbst) × FRIENDLY_FACTOR – ersetzt den Keulen-Zweig (MACE_OWN_FACTOR). Sicherer Tod (≥ max_health)
		# bleibt, Explosionen (ctx 1/2: combat.AGENT_BLAST_FACTOR) und Psycho (combat.PSYCHO_AGENT_DAMAGE) bleiben wie bisher.
		amount *= GameRules.FRIENDLY_FACTOR
		_st["friendly"] += 1
	# A21: markierter Insasse einer Autobombe – Wrack, Bombe und Brand zusammen höchstens RIDER_CAP (auch ohne Täter)
	if walker.has_meta(&"vs_rider"):
		var m: Variant = walker.get_meta(&"vs_rider")
		if m is Array and (m as Array).size() >= 2 and now < int((m as Array)[0]):
			var mark: Array = m
			var rest := float(mark[1])
			if amount > rest:
				amount = rest
				_st["rider_capped"] += 1
			mark[1] = rest - amount
			walker.set_meta(&"vs_rider", mark)
	var head: bool = _head == walker and _head_frame == Engine.get_process_frames()
	_head = null
	_record(walker, amount, raw, cause, _weapon_name(weapon, cause), ctx, anon, false, head)
	_via = walker   # der folgende walker.apply_damage kommt über combat – on_apply lässt ihn durch
	_spend(t0, "us_hit")
	return amount


## JEDER Schaden an einem Spieler-Agenten (agent.apply_damage, direkter agent.take_hit – über Agent.rules_hook). Kam er über
## combat._damage_walker (on_damage hat das Opfer in _via gemerkt), bleibt er unverändert. Sonst lief er an combat vorbei:
## Einsturz und Trümmer (destruction._crush_area/_blast_at/_fall_impact/_library_blast/_entomb), Sturz (walker._fall_land/
## _die_falling), Wagen, Brücke, Kiosk, Missions-KILL … Täter: Stoßer der frischen Marke vs_fall_cap, sonst blame_of (letzter
## feindlicher Eintrag ≤ BLAME_WINDOW_MS). Feindlich: R1 (≤ 95 % max_health) und R5 – solange die Marke frisch ist, zieht ALLER
## Folgeschaden zusammen höchstens ihren Rest ab (nach Rakete/Granate KNOCK_FALL_CAP, nach dem Repulsor FALL_CAP) und verbraucht
## ihn. Ohne feindlichen Täter bleibt der Schaden, wie er ist. Eingetragen wird immer (KILL FEED, Rückblick, Protokoll):
## ctx CTX_OTHER, Waffe der Marke bzw. des Eintrags, "via" = Trefferart (fall, collapse, blast, car …). Rückgabe = abzuziehen.
func on_apply(walker, amount: float, _knock := false) -> float:
	if _via == walker:
		_via = null
		return amount
	if amount <= 0.0 or not is_player_agent(walker) or bool(walker.get("is_dead")):
		return amount
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	var raw := amount
	var via := ""
	if walker.has_method("has_pending_hit") and bool(walker.has_pending_hit()):
		var lh: Variant = walker.get("_last_hit")
		if lh is Dictionary:
			via = String((lh as Dictionary).get("kind", ""))
	var cause = null
	var weapon := ""
	var mark: Array = []
	if walker.has_meta(&"vs_fall_cap"):
		var m: Variant = walker.get_meta(&"vs_fall_cap")
		if m is Array and (m as Array).size() >= 3 and now < int((m as Array)[0]):
			mark = m
			cause = NetIds.find(int(mark[2]))
			if mark.size() >= 4:
				weapon = String(mark[3])
	if cause == null or not is_instance_valid(cause):
		cause = null
		var b := blame_of(walker)
		if not b.is_empty():
			var found = NetIds.find(int(b["shooter"]))
			if found != null and is_instance_valid(found):
				cause = found
				weapon = String(b["w"])
	var hostile := pair(cause, walker)
	if hostile:
		var cap := GameRules.R1_MAX_SHARE * float(walker.get("max_health"))
		if amount > cap:
			amount = cap
			_st["capped_r1"] += 1
		if not mark.is_empty():
			var rest := float(mark[1])
			if amount > rest:
				amount = rest
				_st["ext_capped"] += 1
			mark[1] = rest - amount
			walker.set_meta(&"vs_fall_cap", mark)
	_st["external"] += 1
	_record(walker, amount, raw, cause if hostile else null, weapon if hostile else "", GameRules.CTX_OTHER, false, false, false, via)
	_spend(t0, "us_hit")
	return amount


## Repulsor (combat._shove_walker): R5-Marke (nur im Paar) und Eintrag mit dmg 0 (A20).
func on_shove(walker, shooter) -> void:
	var t0 := Time.get_ticks_usec()
	if is_player_agent(walker):
		if pair(shooter, walker):
			_mark_fall(walker, shooter, Time.get_ticks_msec(), -1.0, "repulsor_rifle")
		_record(walker, 0.0, 0.0, shooter, "repulsor_rifle", GameRules.CTX_OTHER, false, false, false)
	_spend(t0)


## A20: Treffer auf einen Wagen – Eintrag dmg 0 je feindlichem Spieler-Agenten unter seinen Insassen.
func on_car_hit(car, shooter) -> void:
	if car == null or shooter == null or not (shooter is Object) or not is_instance_valid(shooter):
		return
	var occupants: Variant = car.get("occupants")
	if not (occupants is Array) or (occupants as Array).is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for occ in occupants:
		if pair(shooter, occ):
			_record(occ, 0.0, 0.0, shooter, _weapon_name("", shooter), GameRules.CTX_OTHER, false, true, false)
	_spend(t0)


## A21 (remote_bombs.blow, direkt VOR traffic.destroy_car): Meta vs_rider = [bis_ms, Rest RIDER_CAP, Besitzer-NetId] an den
## feindlichen Spieler-Agenten unter den Insassen. owner null (anonym ohne Besitzer): jeder Spieler-Agent wird markiert.
## EIN REGELWERK (E-R) (2026-11-23): beides nur mit zwei Seiten (mit Besitzer prüft pair es ohnehin).
func mark_riders(victims: Array, owner) -> void:
	if not multi_side:
		return
	var now := Time.get_ticks_msec()
	for v in victims:
		if not is_player_agent(v):
			continue
		if owner != null and not pair(owner, v):
			continue
		v.set_meta(&"vs_rider", [now + GameRules.RIDER_MARK_MS, GameRules.RIDER_CAP, NetIds.of(owner)])
		_st["riders"] += 1


## Tödlicher Kern je Opfer (combat._blast): markierter Insasse -> 0; feindliches Paar -> minf(base, CHARGE_CORE_M); sonst base.
## base 0 bleibt 0 (Rakete, Granate, Wrack, Drohnenwrack, Draht-Auslöser töten nie über den Kern).
func core_radius(cause, victim, base: float) -> float:
	if base <= 0.0:
		return base
	if victim != null and is_instance_valid(victim) and victim.has_meta(&"vs_rider"):
		var m: Variant = victim.get_meta(&"vs_rider")
		if m is Array and (m as Array).size() >= 1 and Time.get_ticks_msec() < int((m as Array)[0]):
			return 0.0
	if pair(cause, victim):
		return minf(base, GameRules.CHARGE_CORE_M)
	return base


## R4 (combat._gas_contact): Betäubung durch Gas eines feindlichen Spieler-Agenten – je Opfer ein Fenster ab der ersten Berührung,
## darin höchstens bis STUN_MAX_S (Restzeit gekappt), danach STUN_IMMUNE_S immun. Rückgabe = Sekunden, 0 = nicht betäuben.
func stun_allowed(walker, cause, seconds: float) -> float:
	if not pair(cause, walker):
		return seconds
	var key: int = walker.get_instance_id()
	var now := Time.get_ticks_msec()
	var max_ms := int(GameRules.STUN_MAX_S * 1000.0)
	var start := int(_stun.get(key, -1))
	if start < 0 or now - start >= max_ms + int(GameRules.STUN_IMMUNE_S * 1000.0):
		start = now
		_stun[key] = now
	var left := float(start + max_ms - now) / 1000.0
	if left <= 0.0:
		_st["stun_denied"] += 1
		return 0.0
	return minf(seconds, left)


# ==============================================================================
#  ZIELEN (R2, R3, R8)
# ==============================================================================

## R3 (combat._bullet/_laser): Ziel wie combat._report_attack. Feindlicher Spieler-Agent: Grad = aim_spread(Grundstreuung) +
## move_spread(Tempo des Ziels) × aim_mult, genau EIN combat._spread. Sonst – und immer ohne zweite Seite – GENAU combat._aimed_dir.
func aimed_dir(agent, stats: Dictionary, dir: Vector3) -> Vector3:
	if not multi_side:
		return _combat._aimed_dir(agent, stats, dir)
	if not is_player_agent(agent):
		return _combat._aimed_dir(agent, stats, dir)
	var victim = _combat.auto_victim if _combat.auto_victim != null else _combat.aim_body(_combat._aim_of(agent))
	if victim == null or not is_instance_valid(victim) or not pair(agent, victim):
		return _combat._aimed_dir(agent, stats, dir)
	var base := GameRules.MINIGUN_SPREAD if String(agent.get("weapon_name")) == "minigun" else float(stats.get("spread", 0.0))
	var speed := 0.0
	if victim.has_method("aim_speed"):
		speed = float(victim.aim_speed())
	else:
		var v: Vector3 = victim.get("velocity") if victim.get("velocity") is Vector3 else Vector3.ZERO
		speed = Vector2(v.x, v.z).length()
	var mult: Variant = agent.get("aim_mult")
	var degrees := float(agent.aim_spread(base)) + GameRules.move_spread(speed) * (float(mult) if mult != null else 1.0)
	return _combat._spread(dir, degrees)


## R2 (combat._aim_for): Präzisionsziel auf einem feindlichen Spieler-Agenten oben bei PRECISION_TOP kappen. pa = Zielzustand
## des Spielers (PlayerAim), top = combat._aim_top(body). Ohne zweite Seite: top.
func precision_top(pa, body, top: float) -> float:
	if not multi_side:
		return top
	if pa == null or not is_player_agent(body):
		return top
	var sq = Squads.squad_of_player(int(pa.get("player")))
	if sq == null or (sq.agents as Array).is_empty() or not Squads.hostile(sq.agents[0], body):
		return top
	return minf(top, GameRules.PRECISION_TOP)


## R2 (combat._bullet): Gewehrschaden eines Agenten auf einen feindlichen Spieler-Agenten – Zone absolut × PIERCE[k] (k = Platz
## der Figur unter den durchschlagenen Treffern). Merkt einen Kopftreffer für rec "head".
func rifle_hit(zone: String, hits: Array, walker) -> float:
	var k := 0
	for h in hits:
		if h["walker"] == walker:
			break
		if h["walker"] != null:
			k += 1
	var pierce: Array = GameRules.PIERCE
	if zone == "kopf":
		_head = walker
		_head_frame = Engine.get_process_frames()
	return GameRules.rifle_zone(zone) * float(pierce[mini(k, pierce.size() - 1)])


## R8 (combat._process, jedes Bild je bereitem Agenten mit gezogener Präzisionswaffe): Linienziel = erster feindlicher Spieler-Agent
## auf der tatsächlichen Schusslinie (combat._pierce_trace, UNGEFILTERT – auch Figuren mit net_fog). Kein Linienziel -> true.
## Sonst false, bis lock_t ≥ LOCK_S vor dem ersten Schuss auf dieses Ziel; Wechsel des Linienziels = neuer LOCK.
## EIN REGELWERK (E-R) (2026-11-23): ohne zweite Seite sofort true, ohne Strahl (Kosten).
func rifle_ready(gun, agent, ziel: Vector3, delta: float, firing: bool) -> bool:
	if not multi_side:
		return true
	var t0 := Time.get_ticks_usec()
	var key: int = gun.get_instance_id()
	var now := Time.get_ticks_msec()
	var stats := WeaponStats.of(String(agent.weapon_name))
	var muzzle: Vector3
	if agent.in_vehicle != null:
		muzzle = _combat._vehicle_muzzle(agent, ziel)
	else:
		muzzle = _combat.lean_out(agent, agent.muzzle_position(float(stats.get("muzzle", 0.3))), ziel)
	var to := ziel - muzzle
	var target = null
	if to.length_squared() > 0.0001:
		var hits: Array = _combat._pierce_trace(muzzle, to.normalized(), WeaponStats.range_with_height(stats, muzzle, ziel), agent,
			int(stats.get("pierce", 1)))
		for h in hits:
			var w = h["walker"]
			if w != null and pair(agent, w):
				target = w
				break
	var st: Dictionary = _locks.get(key, {})
	if target == null:
		if not st.is_empty():
			_end_lock(key)
		_spend(t0, "us_lock")
		return true
	var fresh := false   # Versus 0.9 (E1) (2026-11-22, Test-Trupp): das Bild des LOCK-Beginns zählt nicht mit (sonst Schuss 1 Bild vor LOCK_S)
	if st.is_empty() or st["target"] != target:
		if not st.is_empty():
			_end_lock(key)
		fresh = true
		st = {"agent": agent, "target": target, "lock_t": 0.0, "shot": false, "seen": now, "muzzle": muzzle, "sent": now}
		_locks[key] = st
		_st["locks"] += 1
		lock_changed.emit(agent, target, true, muzzle)
	elif muzzle.distance_to(st["muzzle"]) > LOCK_MUZZLE_MOVE and now - int(st["sent"]) >= LOCK_MUZZLE_GAP_MS:
		st["muzzle"] = muzzle
		st["sent"] = now
		lock_changed.emit(agent, target, true, muzzle)
	st["seen"] = now
	if not fresh:
		st["lock_t"] = float(st["lock_t"]) + delta
	_note_warned(target, agent, now + int(GameRules.LOCK_IDLE_S * 1000.0) + WARN_SLACK_MS)
	var ok := bool(st["shot"]) or float(st["lock_t"]) >= GameRules.LOCK_S
	if ok and firing:
		st["shot"] = true
	_spend(t0, "us_lock")
	return ok


## Erste Zeile der Agentenschleife von combat._process: LOCKs ohne Abfrage seit LOCK_IDLE_S (Wegstecken, Tod, nicht mehr bereit)
## oder mit totem Ziel beenden; Bildzähler für stats(); höchstens 4 Hz die Todesabfrage (agent_down).
func tick(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_st["us_max"] = maxi(int(_st["us_max"]), _frame_us)
	_frame_us = 0
	_via = null   # höchstens bis zum nächsten Bild (ein Opfer mit GOD kehrt in apply_damage vor dem Haken zurück)
	_st["frames"] += 1
	var now := Time.get_ticks_msec()
	if not _locks.is_empty():
		var idle := int(GameRules.LOCK_IDLE_S * 1000.0)
		for key in _locks.keys():
			var st: Dictionary = _locks[key]
			var target = st["target"]
			var agent = st["agent"]
			if now - int(st["seen"]) > idle or target == null or not is_instance_valid(target) or bool(target.get("is_dead")) \
					or agent == null or not is_instance_valid(agent) or bool(agent.get("is_dead")):
				_end_lock(key)
	if now - _down_ms >= DOWN_SCAN_MS:
		_down_ms = now
		if _reg_w == null or _reg_w.get_ref() == null:
			_connect_squads()
		_scan_downs()
	_spend(t0)


func _end_lock(key: int) -> void:
	var st: Dictionary = _locks.get(key, {})
	_locks.erase(key)
	if st.is_empty():
		return
	var agent = st["agent"] if is_instance_valid(st["agent"]) else null
	var target = st["target"] if is_instance_valid(st["target"]) else null
	lock_changed.emit(agent, target, false, st["muzzle"])


# ==============================================================================
#  WARNUNGEN
# ==============================================================================

## Launcher (combat._rocket, JEDER Schütze): jeder lebende Agent in radius + MISSILE_WARN_PAD um den Zielpunkt, der NICHT derselben
## Seite angehört wie der Schütze (NPC-Schütze, Team 0: alle Agenten), dazu das Befehlsziel eines Agenten-Schützen (auto_victim bzw.
## Körper unter dem Zeiger), falls Spieler-Agent einer anderen Seite. Dauer max(Strecke / speed, MISSILE_WARN_MIN_S). Die Warnung
## kommt IMMER (Signal warned), ohne weitere Bedingung.
func missile_warn(shooter, aim: Vector3, stats: Dictionary, muzzle: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	var radius := float(stats.get("radius", 4.5)) + GameRules.MISSILE_WARN_PAD
	var way := minf(muzzle.distance_to(aim), WeaponStats.range_with_height(stats, muzzle, aim))
	var seconds := maxf(way / maxf(float(stats.get("speed", 28.0)), 0.1), GameRules.MISSILE_WARN_MIN_S)
	var targets: Array = []
	for v in Squads.all_agents():
		if not is_instance_valid(v) or v.is_dead or not v.is_alive() or Squads.same_side(shooter, v):
			continue
		if v.global_position.distance_to(aim) <= radius:
			targets.append(v)
	var order = null
	if is_player_agent(shooter):
		order = _combat.auto_victim if _combat.auto_victim != null else _combat.aim_body(_combat._aim_of(shooter))
	if order != null and is_instance_valid(order) and not targets.has(order) and is_player_agent(order) \
			and not Squads.same_side(shooter, order) and order.is_alive():
		targets.append(order)
	for v in targets:
		_note_warned(v, shooter, Time.get_ticks_msec() + int(seconds * 1000.0) + WARN_SLACK_MS)
		warn(v, "missile", seconds, muzzle)
	_spend(t0)


func warn(agent, kind: String, seconds: float, from: Vector3) -> void:
	_st["warns"] += 1
	warned.emit(agent, kind, true, seconds, from)


func _note_warned(victim, shooter, until_ms: int) -> void:
	if victim == null or shooter == null or not is_instance_valid(victim) or not is_instance_valid(shooter):
		return
	var vk: int = victim.get_instance_id()
	var by: Dictionary = _warned_by.get(vk, {})
	by[shooter.get_instance_id()] = until_ms
	_warned_by[vk] = by


func _was_warned(victim, shooter, now: int) -> bool:
	if victim == null or shooter == null:
		return false
	var by: Dictionary = _warned_by.get(victim.get_instance_id(), {})
	return now <= int(by.get(shooter.get_instance_id(), -1))


# ==============================================================================
#  MEDIKIT, ZUGANG
# ==============================================================================

## EIN REGELWERK (E-R) (2026-11-23), G5: steht dieser Agent UNTER FEUER? Im Ring ein Eintrag mit Schaden (raw > 0) in den letzten
## UNDER_FIRE_MS von einem Schützen einer FREMDEN Seite (Agent, Gefolgsmann oder Bombenbesitzer; nie NPC).
func under_fire(agent) -> bool:
	if agent == null or not (agent is Object) or not is_instance_valid(agent):
		return false
	var ring: Array = _hits.get(NetIds.of(agent), [])
	if ring.is_empty():
		return false
	var from := Time.get_ticks_msec() - GameRules.UNDER_FIRE_MS
	for i in range(ring.size() - 1, -1, -1):
		var rec: Dictionary = ring[i]
		if int(rec["t"]) < from:
			break
		if float(rec["raw"]) > 0.0 and _players_hostile(int(rec["sp"]), int(rec["vp"])):
			return true
	return false


## G5: {} = Tabellenwerte (weapon_stats: 60 LP, 1,5 s); Spieler-Agent UNTER FEUER → {"heal": 40, "pause": 3.0}.
func medikit_values(agent) -> Dictionary:
	if not is_player_agent(agent) or not under_fire(agent):
		return {}
	return {"heal": GameRules.MEDIKIT_UNDER_FIRE_HEAL, "pause": GameRules.MEDIKIT_UNDER_FIRE_PAUSE_S}


## M5: Hat der Modus dieses Gerät nicht im Zugang? Dann Banner "<NAME> – NOT IN THIS MODE'S ARMOURY" beim Besitzer (post_for),
## höchstens alle 2 s je Spieler. (Ersetzt VersusCombat.locked.)
func denied(agent, weapon_id: String) -> bool:
	if not Modes.denied_device(mode, weapon_id):
		return false
	_st["blocked"] += 1
	var now := Time.get_ticks_msec()
	var p := Squads.player_of(agent) if agent != null and is_instance_valid(agent) else 0
	if now - int(_banner_ms.get(p, -100000)) >= BANNER_GAP_MS:
		_banner_ms[p] = now
		var banner = _combat.get("banner") if _combat != null else null
		if banner != null and is_instance_valid(banner):
			var text := Modes.denied_text(weapon_id)
			if banner.has_method("post_for") and agent != null and is_instance_valid(agent):
				banner.call("post_for", agent, text, BANNER_COLOR)
			else:
				banner.post(text, BANNER_COLOR)
	return true


## M5 ohne Banner (Gefolge, Annahme, Auswahl).
func is_denied_id(weapon_id: String) -> bool:
	return Modes.denied_device(mode, weapon_id)


# ==============================================================================
#  AUSKUNFT (NEBEL, PROTOKOLL, RÜCKBLICK)
# ==============================================================================

## Einträge der letzten window_ms für dieses Opfer (Rückblick, KILL FEED), älteste zuerst.
func last_hits(victim_id: int, window_ms: int) -> Array:
	var out: Array = []
	var ring: Array = _hits.get(victim_id, [])
	var from := Time.get_ticks_msec() - window_ms
	for rec in ring:
		if int(rec["t"]) >= from:
			out.append(rec)
	return out


## A20: letzter Eintrag eines feindlichen Schützen in den letzten BLAME_WINDOW_MS – {} oder {"shooter", "sp", "w", "follower",
## "anon", "t"}. victim = Figur oder NetId.
func blame_of(victim) -> Dictionary:
	var vid := int(victim) if victim is int else NetIds.of(victim)
	var ring: Array = _hits.get(vid, [])
	var from := Time.get_ticks_msec() - GameRules.BLAME_WINDOW_MS
	for i in range(ring.size() - 1, -1, -1):
		var rec: Dictionary = ring[i]
		if int(rec["t"]) < from:
			break
		if _players_hostile(int(rec["sp"]), int(rec["vp"])):
			return {"shooter": int(rec["shooter"]), "sp": int(rec["sp"]), "w": String(rec["w"]), "follower": bool(rec["follower"]),
				"anon": bool(rec["anon"]), "t": int(rec["t"])}
	return {}


## Gelegte HE/Ion (combat._charges), Draht (combat._wires, razor) und Remote (remote_bombs) mit Netz-ID:
## {"id", "pos", "player", "kind": "he"|"ion"|"wire"|"remote"}.
func fog_objects(out: Array) -> void:
	if _combat == null:
		return
	var bombs = _combat.get("remote_bombs")
	for c: Dictionary in _combat._charges:
		if c.get("node") == null or bool(c.get("nuke", false)) or c.has("body"):
			continue
		var id := NetIds.of(c)
		if id == 0:
			continue
		var remote := c.has("remote")
		var pos: Vector3 = c["pos"]
		if remote and bombs != null and bombs.has_method("_center"):
			pos = bombs._center(c)
		out.append({"id": id, "pos": pos, "player": _player_of(c.get("agent")),
			"kind": "remote" if remote else ("ion" if bool(c.get("ion", false)) else "he")})
	for w: Dictionary in _combat._wires:
		var id := NetIds.of(w)
		if id != 0:
			out.append({"id": id, "pos": ((w["a"] as Vector3) + (w["b"] as Vector3)) * 0.5, "player": _player_of(w.get("agent")),
				"kind": "wire"})
	var razor = _combat.get("razor")
	if razor != null and "_wires" in razor:
		for w: Dictionary in razor._wires:
			var id := NetIds.of(w)
			if id == 0:
				continue
			var lo: Vector2 = w.get("lo", Vector2.ZERO)
			var hi: Vector2 = w.get("hi", Vector2.ZERO)
			var pos := Vector3((lo.x + hi.x) * 0.5, 0.0, (lo.y + hi.y) * 0.5) if lo.x <= hi.x else Vector3.ZERO
			var segs: Array = w.get("segs", [])
			if not segs.is_empty():
				pos.y = (segs[0]["a"] as Vector3).y
			elif lo.x > hi.x:
				var agent = w.get("agent")
				pos = (agent as Node3D).global_position if agent != null and is_instance_valid(agent) else Vector3.ZERO
			out.append({"id": id, "pos": pos, "player": _player_of(w.get("agent")), "kind": "wire"})


## Host-Bild dieses Objekts aus (on = verborgen) bzw. an – nur Bildknoten, nie Logik.
func set_object_fogged(id: int, on: bool) -> void:
	if on:
		_fogged[id] = true
	else:
		_fogged.erase(id)
	var node = _object_node(id)
	if node != null and is_instance_valid(node) and node is Node3D:
		(node as Node3D).visible = not on


func is_object_fogged(id: int) -> bool:
	return _fogged.has(id)


func _object_node(id: int):
	if _combat == null or id == 0:
		return null
	for c: Dictionary in _combat._charges:
		if NetIds.of(c) == id:
			return c.get("node")
	for w: Dictionary in _combat._wires:
		if NetIds.of(w) == id:
			return w.get("node")
	var razor = _combat.get("razor")
	if razor != null and "_wires" in razor:
		for w: Dictionary in razor._wires:
			if NetIds.of(w) == id:
				return w.get("holder")
	return null


## us_total, us_max, frames (tick-Aufrufe) und Zähler; dazu mode, multi_side.
func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_max"] = maxi(int(out["us_max"]), _frame_us)
	out["lock_active"] = _locks.size()
	out["ring_victims"] = _hits.size()
	out["mode"] = mode
	out["multi_side"] = multi_side
	return out


# ==============================================================================
#  TODESMELDUNG (agent_down, Rückblick) – EIN REGELWERK (E-R) (2026-11-23)
# ==============================================================================

## 4 Hz aus tick: jeder Spieler-Agent, der lebte und jetzt tot ist, genau einmal → agent_down. Wer wieder lebt, wird neu vorgemerkt.
func _scan_downs() -> void:
	for a in Squads.all_agents():
		if a == null or not is_instance_valid(a):
			continue
		var key: int = a.get_instance_id()
		if not a.is_dead:
			if not _alive.has(key) and is_player_agent(a):
				_alive[key] = true
		elif _alive.has(key):
			_alive.erase(key)
			_report_down(a)


## Täter und Rückblick-Felder eines gefallenen Agenten. Täter: feindlicher Schütze wie blame_of zuerst (derselbe Ring, dasselbe
## Fenster BLAME_WINDOW_MS – hier über dieselbe Eintragsliste, damit Täter und Zählung zusammenpassen), sonst der letzte Eintrag mit
## Schützen (Agent, Gefolgsmann oder NPC mit Rolle) im Fenster; hits/span = Einträge DIESES Schützen im Fenster, Waffe = letzte
## genannte, Kopf/Abstand aus seinem letzten. kid: NPC = Meta mission_unit (has_meta zuerst) sonst Names.person_id(Names.seed_of(node))
## wie target_info, Agent "" (CombatMarks.recap_text nimmt Names.agent_id). Ohne Täter cause "city" (THE CITY).
func _report_down(a) -> void:
	var vid := NetIds.of(a)
	var recs: Array = last_hits(vid, GameRules.BLAME_WINDOW_MS) if vid != 0 else []
	var pick := -1   # Index des Täter-Eintrags (sein letzter) in recs
	for i in range(recs.size() - 1, -1, -1):
		var r: Dictionary = recs[i]
		if _players_hostile(int(r["sp"]), int(r["vp"])):
			pick = i
			break
	if pick < 0:
		for i in range(recs.size() - 1, -1, -1):
			var r: Dictionary = recs[i]
			if int(r["shooter"]) != 0 or int(r["sp"]) > 0 or String(r["role"]) != "":
				pick = i
				break
	var d := {"victim": vid, "vp": Squads.player_of(a), "killer": 0, "kp": 0, "kid": "", "cause": "city", "role": "", "w": "",
		"dist": 0.0, "hits": 0, "span": 0.0, "head": false, "anon": false}
	if pick >= 0:
		var last: Dictionary = recs[pick]
		var killer := int(last["shooter"])
		var role := String(last["role"])
		var kp := int(last["sp"])
		var anon := bool(last["anon"])
		var w := String(last["w"])
		var hits := 0
		var first_t := -1
		var last_t := 0
		for r: Dictionary in recs:
			# derselbe Schütze: über seine Netz-ID; ohne ID (selten) über Rolle und Spieler des Eintrags
			var same: bool = int(r["shooter"]) == killer if killer != 0 \
					else (int(r["shooter"]) == 0 and String(r["role"]) == role and int(r["sp"]) == kp)
			if not same:
				continue
			hits += 1
			if first_t < 0:
				first_t = int(r["t"])
			last_t = int(r["t"])
			if String(r["w"]) != "":
				w = String(r["w"])
		var cause := "npc"
		if bool(last["follower"]):
			cause = "follower"
		elif kp > 0:
			cause = "agent"
		var kid := ""
		if cause == "npc" and killer != 0:
			var node = NetIds.find(killer)
			if node != null and is_instance_valid(node):
				kid = str(node.get_meta("mission_unit")) if node.has_meta("mission_unit") else Names.person_id(Names.seed_of(node))
		d["killer"] = killer
		d["kp"] = kp
		d["kid"] = kid
		d["cause"] = cause
		d["role"] = role.to_upper()
		d["w"] = w
		d["dist"] = float(last["dist"])
		d["hits"] = hits
		d["span"] = snappedf(float(last_t - first_t) / 1000.0, 0.1) if hits > 0 else 0.0
		d["head"] = bool(last["head"])
		d["anon"] = anon
	_st["downs"] += 1
	agent_down.emit(d)


# ==============================================================================
#  INTERN
# ==============================================================================

## R5: Marke vs_fall_cap = [bis_ms, Rest, Stoßer-NetId, Waffe] (on_apply deckelt jeden Folgeschaden, walker._fall_plunge ruht; ohne
## CombatRules deckelt agent.apply_damage nur "fall"). rest < 0 = FALL_CAP (Repulsor), sonst rest (KNOCK_FALL_CAP).
func _mark_fall(walker, cause, now: int, rest := -1.0, weapon := "") -> void:
	walker.set_meta(&"vs_fall_cap", [now + int(GameRules.FALL_MARK_S * 1000.0), GameRules.FALL_CAP if rest < 0.0 else rest,
		NetIds.of(cause), weapon])
	_st["fall_marks"] += 1


## Treffer auf einen Spieler-Agenten aufzeichnen (rec 3.2, Ring RING_MS je Opfer) und hit_recorded senden.
## via: Trefferart eines Schadens an combat vorbei (on_apply) – nur dann im Eintrag.
func _record(walker, dmg: float, raw: float, cause, weapon: String, ctx: int, anon: bool, car: bool, head: bool, via := "") -> void:
	if not is_player_agent(walker):
		return
	var now := Time.get_ticks_msec()
	var valid_cause: bool = cause != null and cause is Object and is_instance_valid(cause)
	var follower := false
	var role := ""
	var at := Vector3.ZERO
	var dist := 0.0
	if valid_cause:
		follower = not (cause as Object).has_method("set_disguised") and (cause as Object).get("persuaded_by") != null
		if not (cause as Object).has_method("set_disguised") and not follower:
			var r: Variant = (cause as Object).get("role")
			role = String(r) if r is String else ""
		if cause is Node3D:
			at = (cause as Node3D).global_position
			dist = at.distance_to((walker as Node3D).global_position)
	var health := float(walker.get("health"))
	var mult: Variant = walker.get("damage_taken_mult")
	var eff := dmg * (float(mult) if mult != null and dmg < float(walker.get("max_health")) else 1.0)
	var rec := {"t": now, "victim": NetIds.of(walker), "vp": int(walker.get("owner_player")),
		"shooter": NetIds.of(cause) if valid_cause else 0, "sp": Squads.player_of(cause) if valid_cause else 0,
		"follower": follower, "role": role, "w": weapon, "dmg": dmg, "raw": raw, "dist": snappedf(dist, 0.1), "head": head,
		"ctx": ctx, "lethal": dmg > 0.0 and eff >= health and not walker.has_meta(&"cheat_god"),
		"warned": valid_cause and _was_warned(walker, cause, now), "anon": anon, "car": car,
		"sx": snappedf(at.x, 0.01), "sy": snappedf(at.y, 0.01), "sz": snappedf(at.z, 0.01)}
	if via != "":
		rec["via"] = via
	var vid := int(rec["victim"])
	var ring: Array = _hits.get(vid, [])
	while not ring.is_empty() and now - int(ring[0]["t"]) > RING_MS:
		ring.pop_front()
	ring.append(rec)
	_hits[vid] = ring
	_st["hits"] += 1
	if ctx == GameRules.CTX_STAB:
		_st["stab"] += 1
	hit_recorded.emit(rec)


## Waffen-ID des Eintrags: die genannte, sonst die in der Hand des Schützen ("" ohne).
func _weapon_name(weapon: String, cause) -> String:
	if weapon != "":
		return weapon
	if cause == null or not (cause is Object) or not is_instance_valid(cause):
		return ""
	var w: Variant = (cause as Object).get("weapon_name")
	return String(w) if w is String else ""


func _player_of(node) -> int:
	return Squads.player_of(node) if node != null and node is Object and is_instance_valid(node) else 0


## Sind diese beiden Spieler verfeindet (verschiedene Teams)? 0 = keine Spielerseite.
static func _players_hostile(a: int, b: int) -> bool:
	if a <= 0 or b <= 0 or a == b:
		return false
	var sa = Squads.squad_of_player(a)
	var sb = Squads.squad_of_player(b)
	if sa == null or sb == null:
		return true
	return int(sa.team) != int(sb.team)


## MP-PRÜFUNG (2026-11-30): PAUSE – alle gespeicherten ms-Marken um d später (MatchVersus._shift_clock ruft das nach dem Fortsetzen
## mit der Pausendauer). Sonst liefen Sturzmarke (vs_fall_cap, FALL_MARK_S), Autobomben-Insasse (vs_rider, RIDER_MARK_MS),
## Täterfenster/UNDER FIRE (Ring _hits), Warnungen, LOCK-Leerlauf, Betäubungsfenster und Banner-Abstand während der Pause ab.
## Gilt für jede Pause gleich (Modus/Seite egal) – nur Zeitbuchhaltung, keine Regel.
func shift_clock(d: int) -> void:
	if d <= 0:
		return
	for vid in _hits.keys():
		for rec in (_hits[vid] as Array):
			if rec is Dictionary:
				(rec as Dictionary)["t"] = int((rec as Dictionary).get("t", 0)) + d
	for key in _locks.keys():
		var st: Dictionary = _locks[key]
		st["seen"] = int(st.get("seen", 0)) + d
		st["sent"] = int(st.get("sent", 0)) + d
	for vk in _warned_by.keys():
		var by: Dictionary = _warned_by[vk]
		for sk in by.keys():
			by[sk] = int(by[sk]) + d
	for k in _stun.keys():
		_stun[k] = int(_stun[k]) + d
	for p in _banner_ms.keys():
		_banner_ms[p] = int(_banner_ms[p]) + d
	_down_ms += d
	# Marken an den Figuren selbst: [bis_ms, …] – nur noch laufende verschieben (abgelaufene bleiben abgelaufen)
	var now := Time.get_ticks_msec()
	for a in Squads.all_agents():
		if a == null or not is_instance_valid(a):
			continue
		for meta: StringName in [&"vs_fall_cap", &"vs_rider"]:
			if not a.has_meta(meta):
				continue
			var m: Variant = a.get_meta(meta)
			if m is Array and (m as Array).size() >= 1 and int((m as Array)[0]) + d > now:
				var mark: Array = m
				mark[0] = int(mark[0]) + d
				a.set_meta(meta, mark)
	_st["clock_shifts"] = int(_st.get("clock_shifts", 0)) + 1


## Zeit seit t0 auf us_total und das laufende Bild; key = Teilsumme ("us_lock" LOCK-Strahlen, "us_hit" Treffer).
func _spend(t0: int, key := "") -> void:
	var us := Time.get_ticks_usec() - t0
	_st["us_total"] += us
	_frame_us += us
	if key != "":
		_st[key] += us
