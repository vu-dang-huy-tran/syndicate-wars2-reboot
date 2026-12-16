extends Node
## agent_stance.gd – AGGRESSIONS-REGLER je Agent (Nutzer 2026-11-10: „einen Aggressions-Regler für jeden Agenten über seiner Waffenauswahl.
## Mitte = neutral, ganz rechts greift er alles an, ganz links schießt er nur zurück, wenn er selbst angegriffen wird“; danach
## „stufenloses ziehen“, „agressiver agent verlässt sein position“, „deffsiver agent verteidigt sich und kehrt zum platz zurrück“,
## „gefolge übernimmt die agressivität“, zur Mitte „Nein, nie selbst“ und zu allem Übrigen „Ja, Empfehlungen“).
## Plan samt Belegen: docs/PLAN_AGGRESSIONS_REGLER.md.
##
## WERT agent.stance -1..+1 (agent_panel.gd: Streifen über der Waffenkachel). Kind von combat.gd wie sentries.gd. combat ruft je Bild
## und Agent drive() – nach dem Psycho-Zweig, vor dem Mauszielen – und macht wie bisher weiter, wenn drive() false liefert.
##   |Wert| < STANCE_NEUTRAL: NEUTRAL – genau wie vor dem Regler: kein Selbstfeuer, keine eigene Bewegung. Kostet nichts.
##   links  DEFENSIVE:  nur wer den TRUPP angreift (Nutzer 2026-11-11: „wenn ganz defensiv soll die agents alle attackieren was sie
##                      angreift“): wer einen Agenten getroffen hat oder gerade auf ihn feuert (_hits, npc_combat.shooters_at),
##                      wer einen von uns angreift (npc_combat.attacks_squad), jagende Drohnen/Spinnen. Getarnt nur seine eigenen.
##                      Je weiter links, desto schneller, und desto eher geht er hinter hohe Deckung (props.cover_near) bzw. tritt
##                      für freie Bahn zur Seite – innerhalb seiner Leine um den PLATZ. Ist es ruhig (Rückkehr-Uhr), geht er im
##                      Gehtempo zurück auf den Platz. Niemandem hinterher.
##   rechts ASSERTIVE:  + wer den Trupp angreift oder jagt und erkannte bewaffnete Feinde (npc_combat.squad_enemies: Regeln a-d des
##                      Gefolges), Drohnen und Spinnen, die den Trupp jagen. VERLÄSST DEN PLATZ: geht auf Schussweite (Band je
##                      Waffenart), verfolgt kurz; nach dem Gefecht ist, wo er steht, der neue Platz.
##   ab STANCE_ALL_ARMED AGGRESSIVE: + JEDER in Reichweite (Nutzer 2026-11-11: „bei aggression alle in reichweite angreifen“) –
##                      bewaffnet oder nicht, Polizei und Zivilisten eingeschlossen (STANCE_ALL_EVERYONE; false = nur Bewaffnete
##                      ohne Zivilisten), dazu alle Drohnen, Spinnen, Streifenwagen; sucht in der Leine aktiv das nächste Ziel.
##   Nie: eigene Agenten, Gefolge, HQ-Wachen, Liegende, Bekehrte im Verwandeln, Zerfallende, Insassen (nur ihr Wagen, nur ganz rechts),
##   Missionsziele zum Bekehren/Begleiten (mission_runner.protected_people), Verbündete der Spielerfraktion, solange sie nicht angreifen.
## PLATZ: wo er nach dem letzten Laufklick (order_serial) zum Stehen kam – bzw. wo er stand, als der Regler die Mitte verließ.
## DER SPIELER GEHT VOR: Abzug, wartender Schuss oder Ladung des Spielers (combat übergibt player_busy) -> drive() gibt ab, das
## Selbstfeuer ruht STANCE_PLAYER_OVERRIDE s. Ein Laufbefehl läuft ungestört: schießen im Gehen ja (im Rennen nicht), eigene Wege erst
## nach der Ankunft, jeder neue Klick bricht einen eigenen Weg sofort ab. Fremde Aufträge (Bekehren, Klonen, Hacken, Ladung, Draht,
## Aufzug, Wagen, Kontrolle, Leiche …) haben Vorrang (_busy).
## EINGESTECKT (Nutzer 2026-11-11: „bei angriff nicht vergessen die waffe zu ziehen wenn sie eingesteckt ist“, „mit jeder waffe“):
## Rechts zieht er JEDE eingesteckte Waffe selbst, sobald er angreift, und steckt sie nach dem Gefecht wieder weg (st.drew). Links
## zieht er nur, wenn er GETROFFEN wird (Notwehr). Die MD-9 zieht der Stich-Auftrag erst am Opfer: ganz rechts nur von hinten an ein
## Opfer, das ihn nicht im Kegel hat und nicht kämpft (dissolve_orders.send_auto).
## GETARNT (disguise_time > 0): wie links, bis die Tarnung bricht – auch die Klinge sticht dann nicht von selbst.
## Schüsse sind Schüsse des Agenten (shots_fired, Panik). combat._report_attack meldet das Selbstziel (combat.auto_victim) als Opfer:
## links ist das immer Notwehr (notoriety._self_defence), rechts ein Angriff wie mit der Maus.
## Der Wert wird je Agentenplatz im Profil gemerkt (Profiles.set_agent_stance, STANCE_SAVE_DELAY nach dem letzten Ziehen).

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const NpcTactics = preload("res://scripts/combat/npc_tactics.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps. Kameraden und „den Trupp jagen“ heißen bei mehreren Trupps: dasselbe
## Team wie der Agent (Squads.same_side); Verbündete nach der Fraktion SEINES Trupps (Squads.faction_of). Mit einem Trupp bleibt
## jede Rechnung die alte. Der Regler zielt weiter nur auf NPC (fremde Agenten als Ziel = Stufe 0b). Ins Profil schreibt nur Spieler 1.
const Squads = preload("res://scripts/net/squads.gd")

enum Zone { LEFT = -1, NEUTRAL = 0, RIGHT = 1, ALL = 2 }

const NAMES := {Zone.LEFT: "DEFENSIVE", Zone.NEUTRAL: "NEUTRAL", Zone.RIGHT: "ASSERTIVE", Zone.ALL: "AGGRESSIVE"}
const ACTIVE_MS := 450          # so lange nach eigenem Schuss oder Schritt glimmt der Knauf (agent_panel)
const CANDIDATES := 3           # so viele Nächste bekommen je Überlegung Sicht- und Schussprobe
const STICKY := 0.6             # das laufende Ziel zählt so viel näher (kein Zielspringen)
const LOSE_TIME := 4.0          # so lange ohne Sicht, dann ist das Ziel weg (rechts: danach Verfolgen)
const ARRIVE := 0.7             # so nah am eigenen Laufziel gilt er als angekommen
const SETTLE := 0.4             # so lange still nach einem Klickweg, dann ist das sein Platz
const REGOAL := 1.0             # ein neues eigenes Laufziel erst ab so viel Abstand zum alten
const LEVEL_DY := 2.0           # höher/tiefer als das: kein eigener Weg dorthin (andere Etage, Dach)
const COVER_MIN_HEIGHT := 1.25  # nur hohe Deckung (wie npc_tactics)
const COVER_ENEMY_MIN := 2.5    # steht der Gegner fast an der Deckung, taugt sie nicht
const COVER_HIDE_GAP := 0.55
const COVER_PEEK_GAP := 0.45
const SIDE_STEPS := [1.2, -1.2, 2.2, -2.2]
const MUZZLE_Y := 1.3
const DRAW_WAIT := 0.35         # so lange nach dem Ziehen, bis der erste Schuss fällt
const HOLSTER_CALM := 3.0       # so lange ruhig, dann steckt er eine selbst gezogene Waffe wieder weg
const PROTECT_CACHE_MS := 500
const MD9_SELF_REACH := 2.0     # links: so nah muss ein Angreifer stehen, damit er mit der Klinge zusticht
const MD9_GIVE_UP := 2.6        # ab diesem Abstand bricht er einen eigenen Stich ab, wenn sich das Opfer umdreht
const TURN_OK := 0.9            # cos 25°: so weit muss er zum Ziel gedreht sein (wie combat.PSYCHO_TURN_OK)
## Multiplayer Stufe 3 (2026-11-18, Versus V4): Warnung „AGENT n UNDER FIRE“ beim Spieler des Opfers höchstens so oft je Agent;
## Farbe = notoriety_banner.COL_ATTACK (gespiegelt, kein preload des Banners)
const FOE_WARN_MS := 3000
const FOE_COLOR := Color(1.0, 0.35, 0.25)

class State:
	var agent
	var serial := -1                 # order_serial beim letzten Abgleich
	var awaiting := false            # ein Klickweg läuft noch – der Platz kommt mit der Ankunft
	var settle := 0.0
	var home := Vector3.INF          # der PLATZ
	var prev_zone := 0
	var target = null                # Walker oder Maschine (Drohne, Spinne, Wagen-Eintrag des Verkehrs)
	var kind := ""                   # "walker", "drone", "spider", "car"
	var line_clear := false          # freie Schussbahn aus der letzten Überlegung
	var in_reach := false
	var react := 0.0
	var think := 0.0
	var unseen := 0.0
	var last_seen := Vector3.INF
	var chase := 0.0
	var burst := 0.0
	var pause := 0.0
	var charge_goal := -1.0
	var calm := 0.0
	var fought := false
	var moving := false              # ein EIGENER Laufbefehl ist unterwegs
	var move_goal := Vector3.INF
	var repath := 0.0
	var cover_wait := 0.0
	var side_wait := 0.0
	var in_cover := false
	var override := 0.0
	var drew := false
	var draw_wait := 0.0
	var stab := false                # ein EIGENER MD-9-Auftrag läuft
	var stab_target = null
	var active_ms := -100000

var _combat
var _states := {}            # Agent -> State
var _hits := {}              # Agent -> {Angreifer-Knoten: Time.get_ticks_msec() des letzten Treffers/Wurfs}
var _cands: Array = []       # [Abstand, Ziel, Art] aufsteigend (wiederverwendet)
var _cover_buf: Array = []
var _shooters: Array = []
var _cars: Array = []
var _protected: Array = []
var _protected_ms := -100000
var _connected := {}         # Agent -> true: stance_changed hängt (Profil)
var _save_due := {}          # Agent -> Zeitpunkt, ab dem gespeichert wird
var _prune_t := 0.0
var _foe_warn_ms := {}       # instance_id des Agenten -> letzte „UNDER FIRE“-Warnung (Multiplayer Stufe 3, Versus V4)


func setup(combat) -> void:
	_combat = combat
	combat.person_hurt.connect(_on_hurt)
	combat.person_killed.connect(_on_hurt.bind(true))   # Multiplayer Stufe 3: killed = true (Versus-Warnung beim Tod)
	combat.grenade_thrown.connect(_on_grenade)


func _exit_tree() -> void:
	_states.clear()   # States halten Figuren und Wagen-Einträge – nichts über das Ende hinaus festhalten
	_hits.clear()
	_foe_warn_ms.clear()
	_cands.clear()
	_cover_buf.clear()
	_protected.clear()


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

static func zone_of(value: float) -> int:
	if value <= -Config.STANCE_NEUTRAL:
		return Zone.LEFT
	if value < Config.STANCE_NEUTRAL:
		return Zone.NEUTRAL
	return Zone.ALL if value >= Config.STANCE_ALL_ARMED else Zone.RIGHT


static func name_of(value: float) -> String:
	return String(NAMES[zone_of(value)])


## 0 am Rand der Mitte .. 1 ganz außen (links wie rechts)
static func intensity(value: float) -> float:
	return clampf(inverse_lerp(Config.STANCE_NEUTRAL, 1.0, absf(value)), 0.0, 1.0)


## Handelt dieser Agent gerade von selbst (Schuss, eigener Weg, eigener Stich)? Für den glimmenden Knauf der Kachel.
func active(agent) -> bool:
	var st: State = _states.get(agent)
	return st != null and Time.get_ticks_msec() - st.active_ms <= ACTIVE_MS


## Ein Bild für diesen Agenten (combat._process). true = der Regler führt ihn in diesem Bild (Blick, Feuer) – combat überspringt
## dann Mauszielen und Spielerfeuer für ihn. player_busy: Der Spieler hat ihn gerade am Abzug (siehe combat).
func drive(agent, gun, delta: float, player_busy: bool) -> bool:
	var st: State = _states.get(agent)
	var raw := float(agent.stance)
	if st == null:
		if absf(raw) < Config.STANCE_NEUTRAL:
			return false   # Mitte und nie verstellt: nichts anlegen, nichts kosten
		st = State.new()
		st.agent = agent
		st.serial = int(agent.order_serial)
		st.home = agent.global_position
		_states[agent] = st
	_track_orders(st, delta)
	var s := effective(agent)
	var zone := zone_of(s)
	if zone != st.prev_zone:
		if st.prev_zone == Zone.NEUTRAL and not st.awaiting:
			st.home = agent.global_position   # Regler verlässt die Mitte: hier ist der Platz
		st.prev_zone = zone
	if zone == Zone.NEUTRAL or not agent.is_alive():
		_stand_down(st, gun)
		return false
	st.override -= delta
	st.repath -= delta
	st.cover_wait -= delta
	st.side_wait -= delta
	if player_busy:
		st.override = Config.STANCE_PLAYER_OVERRIDE
		_stop_gun(st, gun)
		return false
	st.think -= delta
	if st.think <= 0.0:
		st.think = Config.STANCE_THINK * randf_range(0.85, 1.15)   # die vier Agenten überlegen versetzt
		_think(st, s, zone)
	if st.override > 0.0:
		return false
	return _fire(st, gun, s, zone, delta)


## Wert, nach dem er gerade handelt: getarnt gilt rechts wie links (gleich weit außen), bis die Tarnung bricht. Eine eingesteckte
## Waffe ändert nichts mehr (Nutzer 2026-11-11): Rechts zieht er sie zum Angriff selbst (_fire).
func effective(agent) -> float:
	var s := float(agent.stance)
	if s <= 0.0:
		return s
	if float(agent.disguise_time) > 0.0:
		return -s
	return s


# ==============================================================================
#  LAUFBEFEHLE DES SPIELERS UND DER PLATZ
# ==============================================================================

func _track_orders(st: State, delta: float) -> void:
	var agent = st.agent
	if int(agent.order_serial) != st.serial:
		st.serial = int(agent.order_serial)
		st.awaiting = true
		st.settle = 0.0
		st.moving = false      # der Klick hat das Laufziel schon neu gesetzt
		st.in_cover = false
		st.chase = 0.0
		if st.stab:
			_cancel_stab(st)
	if not st.awaiting:
		return
	if agent.nav_agent.is_navigation_finished() and agent.velocity.length() < 0.5:
		st.settle += delta
		if st.settle >= SETTLE:
			st.awaiting = false
			st.home = agent.global_position
	else:
		st.settle = 0.0


## Hat ein anderes System den Agenten gerade? Dann kein eigener Weg (Schießen bleibt erlaubt, siehe _fire).
func _busy(st: State) -> bool:
	var agent = st.agent
	if agent.in_vehicle != null or agent.boarding != null or agent.displaced or agent.hold_still or agent.place_down > 0.0:
		return true
	if agent.is_psycho() or (agent.has_method("in_surgery") and bool(agent.in_surgery())):
		return true
	if agent.has_method("is_on_script_path") and bool(agent.is_on_script_path()):
		return true
	var c = _combat
	for orders in [c.persuade_orders, c.clone_orders, c.hack_orders]:
		if orders != null and is_instance_valid(orders) and orders.has_method("has_order") and bool(orders.has_order(agent)):
			return true
	if c.dissolve_orders != null and bool(c.dissolve_orders.has_order(agent)):
		return true   # auch ein eigener Stich: der Auftrag führt ihn
	if c._lay_orders.has(agent):
		return true
	if c.razor != null and bool(c.razor.has_order(agent)):
		return true
	if c.corpse_haul != null and is_instance_valid(c.corpse_haul) and bool(c.corpse_haul.is_hauling(agent)):
		return true
	if c.interiors != null and c.interiors.has_method("is_riding") and bool(c.interiors.is_riding(agent)):
		return true
	# Fremder Laufweg (Aufheben, Einsteigen, Folgen, Regie …): Wer läuft und nicht von uns geschickt ist, gehört jemand anderem
	return not st.moving and not agent.nav_agent.is_navigation_finished()


# ==============================================================================
#  ÜBERLEGEN: ZIEL UND WEG
# ==============================================================================

func _think(st: State, s: float, zone: int) -> void:
	var agent = st.agent
	var t := intensity(s)
	if st.moving and _flat(agent.global_position, st.move_goal) <= ARRIVE:
		st.moving = false
	if _dissolver(agent):
		_think_blade(st, zone, t)
		return
	_choose(st, zone, t)
	if st.target != null:
		st.calm = 0.0
		st.fought = true
	else:
		st.calm += Config.STANCE_THINK
	if st.awaiting or _busy(st):
		return
	if zone == Zone.LEFT:
		_move_left(st, t)
	else:
		_move_right(st, t)


## Ziel wählen: Kandidaten nach Zone, die CANDIDATES Nächsten bekommen Sicht- und Schussprobe. Das laufende Ziel bleibt, solange
## es gültig ist und noch zu sehen war (LOSE_TIME), auch ohne freie Bahn – dann tritt er zur Seite bzw. geht näher.
func _choose(st: State, zone: int, t: float) -> void:
	var agent = st.agent
	var reach := _reach(agent) * _side_lerp(Config.STANCE_REACH_LEFT, Config.STANCE_REACH_RIGHT, zone, t)
	var search := reach
	if zone == Zone.ALL:
		search = reach + _leash(zone, t)   # ganz rechts: sucht in der Leine aktiv das nächste Ziel
	_cands.clear()
	_collect(st, zone, search)
	var tested := 0
	var keep_seen := false
	var fallback: Array = []   # [Ziel, Art, Punkt, in Reichweite]: das erste sichtbare ohne freie Bahn (Seitschritt, näher gehen)
	var factor := _side_lerp(Config.STANCE_REACH_LEFT, Config.STANCE_REACH_RIGHT, zone, t)
	for entry: Array in _cands:
		if tested >= CANDIDATES:
			break
		tested += 1
		var target = entry[1]
		var kind := String(entry[2])
		var at := _aim_point(target, kind)
		if not _sees(agent, target, kind, at):
			continue
		if target == st.target:
			keep_seen = true
		var dist: float = agent.global_position.distance_to(at)
		var in_reach := dist <= WeaponStats.range_with_height(WeaponStats.of(agent.weapon_name), agent.global_position, at) * factor
		if in_reach and _line_clear(agent, target, kind, at):
			_take(st, target, kind, true, true, zone, t)
			st.last_seen = at
			st.unseen = 0.0
			return
		if fallback.is_empty() or target == st.target:
			fallback = [target, kind, at, in_reach]
	if not fallback.is_empty():
		_take(st, fallback[0], String(fallback[1]), false, bool(fallback[3]), zone, t)
		st.last_seen = fallback[2]
		st.unseen = 0.0
		return
	# Keiner mit Sicht: am laufenden Ziel eine Weile festhalten (es tritt gleich hinter dem Wagen hervor)
	if st.target != null and _target_valid(st.target, st.kind, st.agent) and not keep_seen:
		st.unseen += Config.STANCE_THINK
		st.line_clear = false
		if st.unseen < LOSE_TIME:
			return
	if st.target != null and zone != Zone.LEFT:
		st.chase = _side_lerp(Vector2.ZERO, Config.STANCE_CHASE_RIGHT, zone, t)   # rechts: zum letzten gesehenen Ort
	_drop(st)


func _take(st: State, target, kind: String, clear: bool, in_reach: bool, zone: int, t: float) -> void:
	if target != st.target:
		st.target = target
		st.kind = kind
		st.react = _side_lerp(Config.STANCE_REACT_LEFT, Config.STANCE_REACT_RIGHT, zone, t)
		st.burst = 0.0
		st.pause = 0.0
		st.charge_goal = -1.0
		st.in_cover = false
	st.line_clear = clear
	st.in_reach = in_reach
	st.chase = 0.0


func _drop(st: State) -> void:
	st.target = null
	st.kind = ""
	st.line_clear = false
	st.in_reach = false
	st.unseen = 0.0


## Kandidaten nach Zone in _cands sammeln (aufsteigend nach Abstand, das laufende Ziel STICKY näher).
func _collect(st: State, zone: int, search: float) -> void:
	var agent = st.agent
	var npc = _combat.npc_combat
	var now := Time.get_ticks_msec()
	# 1. Wer IHN getroffen hat (alle Zonen)
	var hits: Dictionary = _hits.get(agent, {})
	for k in hits.keys():   # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if now - int(hits[k]) <= Config.STANCE_HIT_MEMORY_MS:
			_offer_node(st, k, search)
	# 2. Wer gerade auf ihn feuert: Fußkämpfer, Streifenwagen, jagende Drohnen und Spinnen
	if npc != null and is_instance_valid(npc) and npc.has_method("shooters_at"):
		npc.shooters_at(agent, _shooters)
		for w in _shooters:
			_offer_node(st, w, search)
	_offer_machines(st, search, agent)
	if zone == Zone.LEFT:
		if float(agent.disguise_time) > 0.0:
			return   # getarnt: nur Notwehr für sich selbst, sonst flöge die Tarnung für einen Kameraden auf
		# Links verteidigt er den ganzen Trupp (Nutzer 2026-11-11: „wenn ganz defensiv soll die agents alle attackieren was sie
		# angreift“): wer einen Kameraden getroffen hat, gerade auf ihn feuert oder den Trupp angreift (Regel a), Maschinen auf Jagd
		var multi := Squads.is_multi()
		for other in Squads.all_agents():
			if other == agent or not other.is_alive():
				continue
			if multi and not Squads.same_side(other, agent):
				continue   # Multiplayer Stufe 0: nur Kameraden desselben Teams
			var other_hits: Dictionary = _hits.get(other, {})
			for k in other_hits.keys():
				if now - int(other_hits[k]) <= Config.STANCE_HIT_MEMORY_MS:
					_offer_node(st, k, search)
			if npc != null and is_instance_valid(npc) and npc.has_method("shooters_at"):
				npc.shooters_at(other, _shooters)
				for w in _shooters:
					_offer_node(st, w, search)
		if npc != null and is_instance_valid(npc) and npc.has_method("squad_enemies"):
			for w in npc.squad_enemies():
				if bool(npc.attacks_squad(w)):
					_offer(st, w, "walker", search)
		_offer_machines(st, search, null, false, agent)
		return
	# 3. Rechts: Gegner des Trupps (Regeln a-d des Gefolges) und Maschinen, die den Trupp jagen
	if npc != null and is_instance_valid(npc) and npc.has_method("squad_enemies"):
		for w in npc.squad_enemies():
			_offer(st, w, "walker", search)
	_offer_machines(st, search, null, false, agent)
	if zone != Zone.ALL:
		return
	# 4. Ganz rechts: jeder in Reichweite (STANCE_ALL_EVERYONE), alle wachen Maschinen. _offer prüft Abstand und Gültigkeit
	# (keine Agenten, kein Gefolge, keine Liegenden, keine Schutzbefohlenen der Mission).
	var crowd = _combat._crowd
	if crowd != null:
		var side := Squads.faction_of(agent)   # Multiplayer Stufe 0: Verbündete der Fraktion SEINES Trupps (Spieler 1 = current)
		for w in crowd.awake:
			if not Config.STANCE_ALL_EVERYONE and (String(w.weapon_name) == "" or Config.CIVIL_ROLES.has(String(w.role))):
				continue
			if _side_ally(w, side):
				continue
			_offer(st, w, "walker", search)
	_offer_machines(st, search, null, true)
	if npc != null and is_instance_valid(npc) and npc.has_method("armed_cars"):
		npc.armed_cars(_cars)
		for car in _cars:
			_offer(st, car, "car", search)


## Treffer-Schütze (Figur oder Maschinen-Knoten) als Kandidat
## Multiplayer Stufe 3 (2026-11-18, Versus V3): Ein Agent oder Gefolgsmann eines FEINDLICHEN Teams, der getroffen hat (_hits), wird
## Kandidat – NUR über diesen Weg (zurückschießen); die übrigen Listen (squad_enemies, crowd.awake) nehmen ihn nie (foe = false).
## Mit einem Trupp oder im Koop: is_multi()/hostile falsch → wie bisher übersprungen.
func _offer_node(st: State, node, search: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var foe := false
	if node.has_method("set_disguised") or node.get("persuaded_by") != null:
		if not (Squads.is_multi() and Squads.hostile(node, st.agent)):
			return
		foe = true
	if node.has_method("take_hit"):
		_offer(st, node, "walker", search, foe)
		return
	var npc = _combat.npc_combat
	if npc == null or not npc.has_method("machine_ref"):
		return
	var ref: Array = npc.machine_ref(node)
	if ref.size() == 2:
		_offer(st, ref[1], String(ref[0]), search)


## Drohnen und Spinnen: only_agent = nur die, die DIESEN Agenten jagen; null = die den Trupp jagen; all = jede wache.
## Multiplayer Stufe 0 (2026-11-17): mate = Agent, dessen Team „der Trupp“ ist (nur bei mehreren Trupps gefragt).
func _offer_machines(st: State, search: float, only_agent, all := false, mate = null) -> void:
	var drones = _combat.drones
	if drones != null and is_instance_valid(drones):
		for d in drones.drones:
			if bool(d.asleep) or not drones.alive(d):
				continue
			if all or _hunts(d.hunt, d.provoked, [], only_agent, mate):
				_offer(st, d, "drone", search)
	var spiders = _combat.spiders
	if spiders != null and is_instance_valid(spiders):
		for sp in spiders.spiders:
			if bool(sp.asleep) or not spiders.alive(sp):
				continue
			if all or _hunts(sp.hunt, sp.provoked, sp.targets, only_agent, mate):
				_offer(st, sp, "spider", search)


func _hunts(hunt, provoked: Dictionary, targets: Array, only_agent, mate = null) -> bool:
	if only_agent != null:
		return hunt == only_agent or provoked.has(only_agent) or targets.has(only_agent)
	if hunt != null and _mate_side(hunt, mate):
		return true
	for k in provoked.keys():
		if _mate_side(k, mate):
			return true
	for k in targets:
		if _mate_side(k, mate):
			return true
	return false


## Multiplayer Stufe 0 (2026-11-17): Gehört node zur Spielerseite von mate (gleiches Team)? Mit einem Trupp (oder ohne mate) genau
## combat.is_squad_side(node) wie bisher.
func _mate_side(node, mate) -> bool:
	if not _combat.is_squad_side(node):
		return false
	return mate == null or not Squads.is_multi() or Squads.same_side(node, mate)


## foe (Multiplayer Stufe 3, Versus V3): nur aus _offer_node – ein feindlicher Agent/Gefolgsmann darf dann Ziel sein.
func _offer(st: State, target, kind: String, search: float, foe := false) -> void:
	if not _target_valid(target, kind, st.agent if foe else null):
		return
	var agent = st.agent
	var d: float = agent.global_position.distance_to(_aim_point(target, kind))
	if target != st.target and d > search:
		return
	if target == st.target:
		d *= STICKY
	for entry: Array in _cands:
		if entry[1] == target:
			return
	var i := 0
	while i < _cands.size() and float(_cands[i][0]) <= d:
		i += 1
	if i >= CANDIDATES * 2:
		return
	_cands.insert(i, [d, target, kind])
	if _cands.size() > CANDIDATES * 2:
		_cands.resize(CANDIDATES * 2)


## foe_of (Multiplayer Stufe 3, 2026-11-18, Versus V3): Agent, für den ein Agent/Gefolgsmann eines FEINDLICHEN Teams als Ziel
## gilt (Squads.hostile); null = wie bisher nie ein Agent oder Gefolgsmann.
func _target_valid(target, kind: String, foe_of = null) -> bool:
	match kind:
		"walker":
			if target == null or not is_instance_valid(target):
				return false
			if target.is_dead or target.is_down or target.displaced or target.in_vehicle != null:
				return false
			if target.has_method("set_disguised") or target.get("persuaded_by") != null:
				return foe_of != null and Squads.is_multi() and Squads.hostile(target, foe_of)
			if float(target.get("convert_time")) > 0.0 or target.has_meta("dissolving"):
				return false
			return not _protected_person(target)
		"drone":
			var drones = _combat.drones
			return drones != null and is_instance_valid(drones) and drones.alive(target) and not bool(target.asleep)
		"spider":
			var spiders = _combat.spiders
			return spiders != null and is_instance_valid(spiders) and spiders.alive(target) and not bool(target.asleep)
		"car":
			return target != null and is_instance_valid(target.node) and float(target.health) > 0.0
	return false


func _aim_point(target, kind: String) -> Vector3:
	match kind:
		"walker":
			var tall = target.get("body_height")
			var height := 1.8 if tall == null else float(tall)
			return (target as Node3D).global_position + Vector3.UP * minf(1.15, height * 0.62)
		"drone":
			return _combat.drones.aim_point(target)
		"spider":
			return _combat.spiders.aim_point(target)
		"car":
			return (target.node as Node3D).global_position + Vector3.UP * 0.6
	return Vector3.ZERO


## Sieht er das Ziel (Gebäude, Innenräume)? Figuren über npc_combat.has_line_of_sight (Treppen, Innenraum-Regeln), sonst ein Strahl.
func _sees(agent, target, kind: String, at: Vector3) -> bool:
	var npc = _combat.npc_combat
	if kind == "walker" and npc != null and is_instance_valid(npc):
		return bool(npc.has_line_of_sight(agent, target))
	var eye: Vector3 = agent.global_position + Vector3.UP * 1.5
	var from: Vector3 = _combat.lean_out(agent, eye, at)
	var query := PhysicsRayQueryParameters3D.create(from, at, Config.LAYER_BUILDINGS)
	return get_viewport().world_3d.direct_space_state.intersect_ray(query).is_empty()


## Freie Schussbahn: kein Kamerad in der Linie (combat._blocking_agent) und combat._trace trifft das Ziel – derselbe Strahl wie der
## Schuss. Ein Passant, Gefolgsmann, Wagen oder eine Wand davor sperrt.
func _line_clear(agent, target, kind: String, at: Vector3) -> bool:
	if _combat._blocking_agent(agent.global_position, at, agent) != null:
		return false
	var muzzle: Vector3 = agent.global_position + Vector3.UP * MUZZLE_Y
	var dir := at - muzzle
	var dist := dir.length()
	if dist < 0.5:
		return true
	dir /= dist
	var hit: Dictionary = _combat._trace(muzzle, dir, dist + 0.8, agent)
	match kind:
		"walker":
			var w = hit.get("walker")
			if w != null:
				return w == target
			return float(hit.get("distance", 0.0)) >= dist - 0.4
		"drone":
			return hit.get("drone") == target
		"spider":
			return hit.get("spider") == target
		"car":
			return hit.get("car") == target
	return false


## Missionsziele zum Bekehren und Begleiten (mission_runner.protected_people) – höchstens alle PROTECT_CACHE_MS neu gefragt.
func _protected_person(w) -> bool:
	var now := Time.get_ticks_msec()
	if now - _protected_ms > PROTECT_CACHE_MS:
		_protected_ms = now
		_protected.clear()
		var main = _combat.get_parent()
		var runner = main.get("mission_runner") if main != null else null
		if runner != null and is_instance_valid(runner) and runner.has_method("protected_people"):
			_protected.append_array(runner.protected_people())
	return _protected.has(w)


## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion des Trupps des Agenten (Squads.faction_of); "" = PlayerFaction.current.
## E4a (2026-11-23), Vertrag e4 5.3: Rückfall "" = PlayerFaction.city_key() (FACTIONS: NEUTRAL; Einzelspieler = current)
static func _side_ally(w, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.city_key()
	if side == PlayerFaction.EUROCORP:
		return false
	var role = w.get("role")
	if role == null:
		return false
	var faction := String(Config.FACTION_OF_ROLE.get(String(role), ""))
	return faction != "" and faction == PlayerFaction.ally(side)


# ==============================================================================
#  BEWEGUNG
# ==============================================================================

## LINKS: Deckung oder Seitschritt innerhalb der Leine, danach zurück auf den Platz.
func _move_left(st: State, t: float) -> void:
	var agent = st.agent
	var leash := lerpf(Config.STANCE_LEASH_LEFT.x, Config.STANCE_LEASH_LEFT.y, t)
	if st.target != null:
		var cover_reach := lerpf(Config.STANCE_COVER_LEFT.x, Config.STANCE_COVER_LEFT.y, t)
		if not st.in_cover and cover_reach > 0.5 and st.cover_wait <= 0.0:
			st.cover_wait = 2.0
			var spot := _cover_spot(st, cover_reach, leash)
			if spot.is_finite():
				st.in_cover = _go(st, spot, true)
				return
		if not st.line_clear and not st.moving and st.side_wait <= 0.0:
			st.side_wait = 1.5
			var side := _side_spot(st, leash)
			if side.is_finite():
				_go(st, side, true)
		return
	_come_home(st, lerpf(Config.STANCE_RETURN_LEFT.x, Config.STANCE_RETURN_LEFT.y, t))


## RECHTS: auf Schussweite gehen, kurz verfolgen; nach dem Gefecht ist hier der Platz.
func _move_right(st: State, t: float) -> void:
	var agent = st.agent
	var zone := zone_of(effective(agent))
	var leash := _leash(zone, t)
	if st.target != null:
		var at := _aim_point(st.target, st.kind)
		if absf(at.y - agent.global_position.y) > LEVEL_DY + 1.2:
			return   # andere Etage, Dach, Drohne hoch oben: von hier schießen, nicht hinlaufen
		if st.line_clear and st.in_reach:
			return
		var stats := WeaponStats.of(agent.weapon_name)
		var band: Vector2 = Config.STANCE_BAND_BY_KIND.get(String(stats.get("kind", "")), Vector2(0.4, 0.7))
		var reach := _reach(agent)
		var stand_off := reach * (band.x + band.y) * 0.5
		var spot := _firing_spot(agent.global_position, at, stand_off)
		_go(st, _on_leash(st, spot, leash), false)
		return
	if st.chase > 0.0 and st.last_seen.is_finite():
		st.chase -= Config.STANCE_THINK
		if _flat(agent.global_position, st.last_seen) > 1.5:
			_go(st, _on_leash(st, st.last_seen, leash), _flat(agent.global_position, st.last_seen) < 8.0)
		return
	if st.fought and not st.moving:
		st.fought = false
		st.home = agent.global_position   # rechts: Er bleibt, wo das Gefecht endete
	_holster_if_calm(st)


func _come_home(st: State, delay: float) -> void:
	var agent = st.agent
	if st.calm < delay or not st.home.is_finite():
		return
	st.in_cover = false
	if _flat(agent.global_position, st.home) > ARRIVE:
		_go(st, st.home, true)
		return
	_holster_if_calm(st)


func _holster_if_calm(st: State) -> void:
	var agent = st.agent
	if st.drew and st.calm >= HOLSTER_CALM and not st.moving:
		st.drew = false
		if bool(agent.weapon_drawn):
			agent.weapon_drawn = false


## Eigener Laufbefehl, mit Takt (STANCE_REPATH) und dem gemeinsamen Wegsuche-Budget (walker.claim_nav_query). walk: Gehtempo.
func _go(st: State, point: Vector3, walk: bool) -> bool:
	var agent = st.agent
	if not point.is_finite():
		return false
	if st.moving and st.move_goal.is_finite() and _flat(point, st.move_goal) < REGOAL:
		return true
	if st.repath > 0.0:
		return false
	if agent.has_method("claim_nav_query") and not bool(agent.claim_nav_query()):
		return false
	var goal := _walk_point(agent, point)
	if not goal.is_finite():
		return false
	agent.move_to(goal)
	agent.set_walking(walk)
	st.moving = true
	st.move_goal = goal
	st.repath = Config.STANCE_REPATH
	st.active_ms = Time.get_ticks_msec()
	return true


## Laufziel wie npc_combat._walk_point (das liest persuaded_by und taugt nur für NPCs): oben im Haus nicht einrasten,
## auf dem Gehweg auch nicht (der Wegsucher rastet selbst ein), sonst auf das NavMesh der Stadt.
func _walk_point(agent, point: Vector3) -> Vector3:
	var interiors = _combat.interiors
	if interiors != null and is_instance_valid(interiors) and int(interiors.floor_of(agent)) > 0:
		return point
	if NpcTactics.on_walkway(point):
		return point
	if _combat._navigation != null:
		var q: Vector3 = _combat._navigation.closest_point(point)
		return q
	return point


func _on_leash(st: State, point: Vector3, leash: float) -> Vector3:
	if not st.home.is_finite():
		return point
	var off := Vector3(point.x - st.home.x, 0.0, point.z - st.home.z)
	if off.length() <= leash:
		return point
	off = off.normalized() * leash
	return Vector3(st.home.x + off.x, point.y, st.home.z + off.z)


## Hohe Deckung gegen den Angreifer (wie npc_tactics._cover_props): Ausguck neben dem Objekt auf der abgewandten Seite.
func _cover_spot(st: State, reach: float, leash: float) -> Vector3:
	var props = _combat.destruction.props if _combat.destruction != null else null
	if props == null or not props.has_method("cover_near") or _combat._navigation == null:
		return Vector3.INF
	var agent = st.agent
	var me: Vector3 = agent.global_position
	var threat := _aim_point(st.target, st.kind)
	props.cover_near(me, reach, COVER_MIN_HEIGHT, _cover_buf)
	var best := Vector3.INF
	var best_d := INF
	for prop in _cover_buf:
		var c: Vector3 = prop.position
		var r: float = prop.radius
		if String(prop.kind) == "furniture":
			var rect: Rect2 = prop.rect
			var middle := rect.get_center()
			c = Vector3(middle.x, c.y, middle.y)
			r = maxf(rect.size.x, rect.size.y) * 0.5
		var away := Vector3(c.x - threat.x, 0.0, c.z - threat.z)
		var gap := away.length()
		if gap < r + COVER_ENEMY_MIN:
			continue
		away /= gap
		var perp := Vector3(-away.z, 0.0, away.x)
		if perp.dot(me - c) < 0.0:
			perp = -perp
		var peek := c + away * (r + COVER_HIDE_GAP) + perp * (r + COVER_PEEK_GAP)
		var snap: Vector3 = _combat._navigation.closest_point(peek)
		if _flat(snap, peek) > 0.5:
			continue
		if st.home.is_finite() and _flat(snap, st.home) > leash:
			continue
		var d := _flat(me, snap)
		if d < best_d:
			best_d = d
			best = snap
	_cover_buf.clear()
	return best


## Seitschritt für freie Bahn: quer zur Linie zum Ziel, höchstens SIDE_STEPS weit, in der Leine, mit Schussprobe vom neuen Platz.
func _side_spot(st: State, leash: float) -> Vector3:
	if _combat._navigation == null:
		return Vector3.INF
	var agent = st.agent
	var me: Vector3 = agent.global_position
	var at := _aim_point(st.target, st.kind)
	var dir := Vector3(at.x - me.x, 0.0, at.z - me.z)
	if dir.length() < 0.5:
		return Vector3.INF
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	for step: float in SIDE_STEPS:
		var want := me + side * step
		var spot: Vector3 = _combat._navigation.closest_point(want)
		if _flat(spot, want) > 0.5:
			continue
		if st.home.is_finite() and _flat(spot, st.home) > leash:
			continue
		var muzzle := spot + Vector3.UP * MUZZLE_Y
		var to := at - muzzle
		var hit: Dictionary = _combat._trace(muzzle, to.normalized(), to.length() + 0.8, agent)
		var w = hit.get("walker")
		if (w != null and w == st.target) or (w == null and float(hit.get("distance", 0.0)) >= to.length() - 0.4):
			return spot
	return Vector3.INF


## Schussplatz in stand_off vor dem Ziel auf der eigenen Seite (wie npc_combat._firing_spot)
static func _firing_spot(from: Vector3, goal: Vector3, stand_off: float) -> Vector3:
	var away := Vector3(from.x - goal.x, 0.0, from.z - goal.z)
	away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
	return Vector3(goal.x, from.y, goal.z) + away * stand_off


# ==============================================================================
#  FEUERN
# ==============================================================================

func _fire(st: State, gun, s: float, zone: int, delta: float) -> bool:
	var agent = st.agent
	var target = st.target
	if target == null or not _target_valid(target, st.kind, agent):
		_stop_gun(st, gun)
		return false
	var stats := WeaponStats.of(agent.weapon_name)
	var kind := String(stats.get("kind", ""))
	if not _can_shoot(agent, gun, stats, kind):
		_stop_gun(st, gun)
		return false
	if not bool(agent.weapon_drawn):
		# Eingesteckt: Zum Angriff zieht er jede Waffe selbst (Nutzer 2026-11-11: „bei angriff nicht vergessen die waffe zu ziehen“,
		# „mit jeder waffe“). Links sind alle Ziele Angreifer des Trupps, getarnt nur seine eigenen (_collect).
		_combat.draw_weapon(agent)
		st.drew = true
		st.draw_wait = DRAW_WAIT
	var aim := _aim_point(target, st.kind)
	agent.facing_override = true
	agent.face_point = aim
	agent.aim_pitch = _combat._aim_pitch(agent, aim)
	if st.draw_wait > 0.0:
		st.draw_wait -= delta
		return true
	if st.react > 0.0:
		st.react -= delta
		_stop_gun(st, gun)
		return true
	if not st.line_clear or not st.in_reach:
		_stop_gun(st, gun)
		return true
	# Erst schießen, wenn er ungefähr zum Ziel schaut
	var to_aim: Vector3 = aim - agent.global_position
	to_aim.y = 0.0
	var forward: Vector3 = -agent.global_transform.basis.z
	forward.y = 0.0
	if to_aim.length_squared() > 0.01 and forward.normalized().dot(to_aim.normalized()) < TURN_OK:
		_stop_gun(st, gun)
		return true
	# Feuerstoß und Pause
	if st.pause > 0.0:
		st.pause -= delta
		_stop_gun(st, gun)
		return true
	if st.burst <= 0.0:
		st.burst = _side_lerp(Config.STANCE_BURST_LEFT, Config.STANCE_BURST_RIGHT, zone, intensity(s)) * randf_range(0.8, 1.2)
	st.burst -= delta
	if st.burst <= 0.0:
		st.pause = _side_lerp(Config.STANCE_PAUSE_LEFT, Config.STANCE_PAUSE_RIGHT, zone, intensity(s)) * randf_range(0.8, 1.2)
	# Kamerad in der Bahn (je Bild, billig) und Flächenwaffen nahe den Eigenen
	if _combat._blocking_agent(agent.global_position, aim, agent) != null:
		_stop_gun(st, gun)
		return true
	if kind in ["rocket", "graviton"]:
		var npc = _combat.npc_combat
		if zone == Zone.LEFT or (npc != null and npc.has_method("endangers_squad_at") \
				and bool(npc.endangers_squad_at(kind, stats, agent.global_position + Vector3.UP * MUZZLE_Y, aim, agent))):
			_stop_gun(st, gun)
			return true
	_combat.auto_victim = target if st.kind == "walker" else null
	if stats.has("charge"):
		if st.charge_goal < 0.0:
			st.charge_goal = _combat.choose_charge(stats, agent.global_position.distance_to(aim), _reach(agent), false, 0.5)
		if gun.charging and gun.charge >= st.charge_goal:
			_combat.npc_charge(gun, stats, aim, delta, false)
			st.charge_goal = -1.0
		else:
			_combat.npc_charge(gun, stats, aim, delta, true)
	else:
		gun.fired_this_press = false
		gun.shot_pending = 0.0
		_combat._update_firing(gun, stats, aim, delta)
	_combat.auto_victim = null
	st.active_ms = Time.get_ticks_msec()
	return true


func _can_shoot(agent, gun, stats: Dictionary, kind: String) -> bool:
	if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.displaced or agent.place_down > 0.0:
		return false
	if not Config.AUTO_FIRE_KINDS.has(kind) or String(agent.weapon_name) == "":
		return false
	if agent.has_method("in_surgery") and bool(agent.in_surgery()):
		return false
	var haul = _combat.corpse_haul
	if haul != null and is_instance_valid(haul) and bool(haul.is_hauling(agent)):
		return false
	if not bool(agent.is_walking()) and agent.velocity.length() > Config.STANCE_RUN_SPEED:
		return false   # rennt (Doppelklick = weg hier): kein Feuer
	return not (_combat._ammo_left(gun, stats) <= 0 and gun.mag_left <= 0)


func _stop_gun(st: State, gun) -> void:
	if gun != null and (gun.firing or gun.charging) and Time.get_ticks_msec() - st.active_ms <= ACTIVE_MS:
		_combat._charge_cancel(gun)
		if gun.firing:
			_combat._stop_firing(gun, WeaponStats.of(gun.weapon_id))


## Regler in der Mitte (oder Agent tot): alles Eigene abräumen – Feuer, eigener Weg, eigener Stich, selbst gezogene Waffe.
func _stand_down(st: State, gun) -> void:
	_stop_gun(st, gun)
	var agent = st.agent
	if st.moving and is_instance_valid(agent) and agent.is_alive():
		agent.move_to(agent.global_position)
	st.moving = false
	if st.stab:
		_cancel_stab(st)
	if st.drew and is_instance_valid(agent) and agent.is_alive() and bool(agent.weapon_drawn):
		agent.weapon_drawn = false
	st.drew = false
	_drop(st)


# ==============================================================================
#  MD-9 (KLINGE)
# ==============================================================================

## Ganz rechts: ein Opfer von hinten, das ihn nicht sieht und nicht kämpft (über den Stich-Auftrag). Links: nur ein Angreifer direkt
## neben ihm. Dazwischen nichts. Getarnt gilt effective() < 0 (links).
func _think_blade(st: State, zone: int, t: float) -> void:
	var agent = st.agent
	var orders = _combat.dissolve_orders
	if orders == null or not orders.has_method("send_auto"):
		return
	if st.stab:
		var victim = st.stab_target
		if not bool(orders.has_order(agent)) and orders.strike_target(agent) == null:
			st.stab = false   # fertig, abgebrochen oder vom Spieler übernommen
			st.stab_target = null
		elif victim != null and is_instance_valid(victim) and zone == Zone.ALL \
				and agent.global_position.distance_to(victim.global_position) > MD9_GIVE_UP \
				and Vision.front_dot(victim, agent.global_position) > _back_cos(agent):
			_cancel_stab(st)   # das Opfer hat sich zu ihm umgedreht: kein Stich von vorn
		return
	if st.awaiting or _busy(st):
		return
	_cands.clear()
	if zone == Zone.LEFT:
		# Links: wer den Trupp angreift (getarnt nur seine eigenen Angreifer, siehe _collect) und ihm auf MD9_SELF_REACH nahekommt
		_collect(st, zone, MD9_SELF_REACH)
		for entry: Array in _cands:
			var k = entry[1]
			if String(entry[2]) != "walker" or agent.global_position.distance_to(k.global_position) > MD9_SELF_REACH:
				continue
			if bool(orders.send_auto(agent, k)):
				st.stab = true
				st.stab_target = k
				st.active_ms = Time.get_ticks_msec()
			return
		return
	if zone != Zone.ALL:
		return
	var leash := _leash(zone, t)
	_collect(st, zone, leash)
	var npc = _combat.npc_combat
	for entry: Array in _cands:
		if String(entry[2]) != "walker":
			continue
		var victim = entry[1]
		if bool(victim.get("in_combat")):
			continue
		if Vision.front_dot(victim, agent.global_position) > _back_cos(agent):
			continue   # nur von hinten
		if Vision.in_cone(victim, agent.global_position):
			continue   # er sähe ihn kommen
		if st.home.is_finite() and _flat(victim.global_position, st.home) > leash:
			continue
		if npc != null and is_instance_valid(npc) and not bool(npc.has_line_of_sight(agent, victim)):
			continue
		if bool(orders.send_auto(agent, victim)):
			st.stab = true
			st.stab_target = victim
			st.active_ms = Time.get_ticks_msec()
		return


func _cancel_stab(st: State) -> void:
	var orders = _combat.dissolve_orders
	if orders != null and is_instance_valid(st.agent) and bool(orders.has_order(st.agent)):
		orders.cancel(st.agent)
	st.stab = false
	st.stab_target = null


func _back_cos(agent) -> float:
	return float(WeaponStats.of(agent.weapon_name).get("back_cos", -0.34))


static func _dissolver(agent) -> bool:
	var weapon := String(agent.weapon_name)
	return weapon != "" and String(WeaponStats.of(weapon).get("kind", "")) == "dissolve"


# ==============================================================================
#  ANGREIFER MERKEN, PROFIL
# ==============================================================================

## Treffer an einem Agenten (combat.person_hurt/person_killed – nur fremde Schützen kommen hier an): der Schütze ist sein Angreifer.
## Multiplayer Stufe 3 (2026-11-18, Versus V3/V4): Ein Agent/Gefolgsmann eines FEINDLICHEN Teams (Squads.hostile) zählt jetzt
## ebenso als Angreifer (_hits → nur zurückschießen, _offer_node), und der Spieler des Opfers wird gewarnt (_warn_foe).
## killed: true über person_killed (bind in setup). Einzelspieler/Koop: is_multi()/hostile falsch → wie bisher.
func _on_hurt(shooter, victim, killed := false) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.has_method("set_disguised"):
		return
	if shooter == null or not is_instance_valid(shooter):
		return
	if _combat.is_squad_side(shooter):
		if not (Squads.is_multi() and Squads.hostile(shooter, victim)):
			return
		_warn_foe(shooter, victim, killed)
	if not _hits.has(victim):
		_hits[victim] = {}
	(_hits[victim] as Dictionary)[shooter] = Time.get_ticks_msec()


## Geworfene Granate oder gelegte Ladung eines Fremden, die bei einem Agenten landet: auch das ist ein Angriff auf ihn.
## Multiplayer Stufe 3 (2026-11-18, Versus V3): auch die eines Agenten/Gefolgsmanns eines feindlichen Teams – dann nur bei dessen
## Gegnern (Squads.hostile). Mit einem Trupp: Spielerseite → zurück wie bisher.
func _on_grenade(pos: Vector3, radius: float, _fuse: float, thrower) -> void:
	if thrower == null or not is_instance_valid(thrower):
		return
	var foe_only: bool = _combat.is_squad_side(thrower)
	if (foe_only and not Squads.is_multi()) or _combat._squad == null:
		return
	for agent in Squads.all_agents():
		if foe_only and not Squads.hostile(thrower, agent):
			continue
		if agent.is_alive() and agent.global_position.distance_to(pos) <= radius + 1.0:
			_on_hurt(thrower, agent)


## Versus V4 (Multiplayer Stufe 3, 2026-11-18): Warnung beim Spieler des getroffenen Agenten (notoriety_banner.post_for – beim Host
## als TOAST zum Mitspieler, eigener Agent lokal). „UNDER FIRE“ höchstens alle FOE_WARN_MS je Agent, der Tod immer.
func _warn_foe(shooter, victim, killed: bool) -> void:
	var banner = _combat.get("banner")
	if banner == null or not is_instance_valid(banner) or not banner.has_method("post_for"):
		return
	var number := int(victim.get("number"))
	if killed:
		var by := "AGENT" if shooter.has_method("set_disguised") else "FOLLOWER"
		banner.post_for(victim, "AGENT %d KILLED BY ENEMY %s" % [number, by], FOE_COLOR)
		return
	var id: int = victim.get_instance_id()
	var now := Time.get_ticks_msec()
	if now - int(_foe_warn_ms.get(id, -100000)) < FOE_WARN_MS:
		return
	_foe_warn_ms[id] = now
	banner.post_for(victim, "AGENT %d UNDER FIRE" % number, FOE_COLOR)


func _hit_recently(agent, target) -> bool:
	var hits: Dictionary = _hits.get(agent, {})
	var now := Time.get_ticks_msec()
	for k in hits.keys():
		if now - int(hits[k]) > Config.STANCE_HIT_MEMORY_MS or not is_instance_valid(k):
			continue
		if k == target:
			return true
		if not k.has_method("take_hit"):
			var npc = _combat.npc_combat
			var ref: Array = npc.machine_ref(k) if npc != null and npc.has_method("machine_ref") else []
			if ref.size() == 2 and ref[1] == target:
				return true
	return false


func _process(delta: float) -> void:
	if _combat == null or _combat._squad == null:
		return
	var now := Time.get_ticks_msec()
	for agent in Squads.all_agents():
		if not _connected.has(agent) and agent.has_signal("stance_changed"):
			_connected[agent] = true
			agent.stance_changed.connect(_on_stance_changed.bind(agent))
	for agent in _save_due.keys():
		if now >= int(_save_due[agent]):
			_save_due.erase(agent)
			if is_instance_valid(agent):
				var slot: int = int(agent.number) - 1
				if not is_equal_approx(Profiles.agent_stance(slot), float(agent.stance)):
					Profiles.set_agent_stance(slot, float(agent.stance))
	_prune_t -= delta
	if _prune_t > 0.0:
		return
	_prune_t = 2.0
	for agent in _hits.keys():
		if not is_instance_valid(agent):
			_hits.erase(agent)
			continue
		var hits: Dictionary = _hits[agent]
		for k in hits.keys():
			if not is_instance_valid(k) or now - int(hits[k]) > Config.STANCE_HIT_MEMORY_MS:
				hits.erase(k)
	for agent in _states.keys():
		if not is_instance_valid(agent):
			_states.erase(agent)


func _on_stance_changed(agent) -> void:
	if Profiles.suppressed:
		return
	# Multiplayer Stufe 0 (2026-11-17): Das Profil gehört dem lokalen Spieler – die Haltung eines fremden Agenten wird nicht gemerkt
	var owner_player = agent.get("owner_player") if is_instance_valid(agent) else null
	if owner_player != null and int(owner_player) != Squads.LOCAL_PLAYER:
		return
	_save_due[agent] = Time.get_ticks_msec() + int(Config.STANCE_SAVE_DELAY * 1000.0)


# ==============================================================================
#  KLEINKRAM
# ==============================================================================

func _reach(agent) -> float:
	return float(WeaponStats.of(agent.weapon_name).get("range", 20.0))


func _leash(zone: int, t: float) -> float:
	if zone == Zone.LEFT:
		return lerpf(Config.STANCE_LEASH_LEFT.x, Config.STANCE_LEASH_LEFT.y, t)
	return lerpf(Config.STANCE_LEASH_RIGHT.x, Config.STANCE_LEASH_RIGHT.y, t)


## Vector2 (innen, außen) je Seite, nach t gemischt
static func _side_lerp(left: Vector2, right: Vector2, zone: int, t: float) -> float:
	var v := left if zone == Zone.LEFT else right
	return lerpf(v.x, v.y, t)



static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
