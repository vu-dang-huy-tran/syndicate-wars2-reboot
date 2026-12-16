extends Node
## wave_director.gd – ONSLAUGHT (2026-11-24): WELLEN-REGIE (Vertrag scratchpad onslaught/VERTRAG.md 3, Schnittstelle S3).
## Knoten „WaveDirector“, Kind von MatchOnslaught, NUR auf dem rechnenden Rechner (Host bzw. lokal) – per load(), nie preload.
## Kennt KEINE Wertung, keine Kisten, keinen Modus: Er bekommt Wellen (OnslaughtPlan.wave oder ein anderer Plan mit denselben
## Feldern), Orte (OnslaughtPlan.sites_of) und eine Zielliste (targets-Callable) und meldet Beginn, Ende, Tode und Nachzügler.
## Damit ist er wiederverwendbar (LOCKDOWN, CPU-Methode WELLE: anderer Plan, andere targets).
##
## EINSATZ (wie mission_runner._spawn_now): crowd.spawn_unit(Rolle, Punkt, Waffe, LP) mit neuer Spiel-ID (net_id 0 → NetIds),
##   Metas mission_unit (vierstellige Hex-Kennung aus der Netz-ID wie jede Figur – Weltregel „nur Hex“, Info-Kasten und
##   Abschussmeldung zeigen sie), mission_team team ("hostile": EINE Missionsseite mit der Spinne), ons_wave, mission_hostile
##   alert_m, faction_hq "MISSION", Polizei garrison; Blick zum rally; interiors.watch_extra (Haus/Etage für die Erreichbarkeit,
##   Missionsfiguren schneiden kein Haus auf). Spinne über spiders.spawn (team, alert 80, health als Faktor, patrol [Boss-Tor,
##   rally], mode once) und sofort wake_spider(SPIDER_WAKE_S), alle SPIDER_REWAKE_S erneuert.
## TAKT: global höchstens eine Figur je SPAWN_GAP_S und nie zwei im selben Bild; Gruppen ≤ GROUP_MAX aus EINEM Tor (Ring 1,5 m),
##   GROUP_GAP_S zwischen zwei Gruppen, aufeinanderfolgende Gruppen aus verschiedenen Toren; Deckel cap (Spinne = SPIDER_SLOTS
##   Plätze, höchstens SPIDERS_MAX zugleich); der Rest wartet in der Warteschlange. Plan-Gruppen werden in gleich große Stücke
##   ≤ GROUP_MAX geteilt und im Rundlauf gemischt (Spinnen zuerst).
## TORWAHL (eigener RandomNumberGenerator aus rng_seed, Stadtwürfel nie): nur Tore mit from_wave ≤ n, davon nur die ≥ GATE_MIN_M von
##   jedem lebenden Ziel, nicht dasselbe wie zuletzt, gewichtet zufällig (Gewicht 1 / (1 + Einsätze dieser Welle) – verteilt die
##   Gruppen auf alle Richtungen); gibt es keins, das entfernteste freigeschaltete.
## SHUTTLE (dropships.deliver(pad, cb)): je Shuttle-Stück ein Auftrag mit fortlaufender ID, Plätze im Deckel reserviert; nur wenn
##   shuttle_free() (nicht busy, keine Kiste wartet). Abgelehnt → alle SHUTTLE_RETRY_S neu, nach SHUTTLE_FALLBACK_S aus einem Tor;
##   angenommen ohne Rückruf bis SHUTTLE_DEADLINE_S (Partieuhr) → ebenso; späte/fremde Rückrufe über die ID verworfen, nach stop()
##   jeder. cb(spot) → die Figuren am Beampunkt (erste genau dort, weitere im Ring), im normalen Takt.
## JAGD (JAGD+LEBEN 2026-11-24, Nutzer: „die welle soll mich jagen, sie weiß wo ich bin. nicht ich gehe zu den gegner sie kommen zu
##   mir“ – Regel nach FIGURENART ons_wave, solo und online gleich): je Figur alle HUNT_REPATH_S (gestaffelt, ≤ HUNT_PER_FRAME je Bild).
##   Nicht bei Fahrt/Boden/Panik/Psycho (mission_runner._busy OHNE Gefecht, static per load()). Im Gefecht führt npc_combat, solange
##   sein Ziel erreichbar ist (gleiches Haus und gleiche Etage oder beide draußen; Lehre „horde“ in npc_tactics: keine Leine, kein
##   Rückzug, Nachrücken im Feuer); sonst und ohne Gefecht führt der Director: Ziel = lebendes Ziel mit den geringsten Kosten
##   (waagerecht + STORM_COST_M, wenn unerreichbar), allwissend ohne Sichttest, immer im Lauf (RUN_FACTOR), npc_combat.provoke alle
##   PROVOKE_S, sobald es erreichbar ist. Wege nur move_to und interiors.ride (keine eigene Wegsuche).
## STURM statt Belagerung: Ziel in einem Haus → hinter die nächste offene Tür (_door_in, wie police_response RAID_DOOR_DEPTH), im Haus
##   auf der falschen Etage → Aufzug (interiors.ride mit COMPANION_REACH, sonst zum lift_spot), oben in einem fremden Haus erst hinunter,
##   im Haus mit dem Ziel draußen hinaus (den Ausgang baut building_interiors._ground_map). Rückfall BELAGERUNG (direkt vor der Tür:
##   door_list, sealed false, point + normal × SIEGE_DOOR_M; kein Haus → Posten am rally) nur ohne offene Tür, ohne Aufzug oder nach
##   STORM_FAILS festgefahrenen Anläufen. Kein lebendes Ziel → Posten am rally.
## NACHZÜGLER: Warteschlange leer und ≤ STRAGGLER_N am Leben seit STRAGGLER_S → stragglers(points) alle STRAGGLER_MARK_S, sie rennen.
## FESTGEFAHREN (in jedem Laufzweig des Directors, nicht _busy, nicht im Gefecht unter npc_combat, nicht am Ziel einer Belagerung
##   oder am rally): < STUCK_M in STUCK_S → in KEINER Sicht (activity.in_view_i, fragt auch die Mitspieler-Sichten) still entfernen
##   (crowd.remove_person) und neu in die Warteschlange (ohne Obergrenze), Einsatz aus dem Tor nächst ihrem Laufziel (ab REQUEUE_SWITCH
##   Wiederholungen ein anderes als zuletzt); sichtbar → 6 m daneben ausweichen. Im Sturm zählt jedes Festfahren u.storm_fails.
##   Entfernte zählen nie als Abschuss und nie als „Welle leer“.
## PASSANTEN (JAGD+LEBEN 2026-11-24, Auftrag „mehr Leben“, DROP YARD: Hafenarbeiter): Bei Wellenbeginn fliehen alle Passanten der Karte
##   (Kennung Plan.CIV_META oder ohne mission_team/ons_wave) weg von den Toren der Welle (pedestrian.panic), in der Welle bleiben sie,
##   wo die Flucht endete (hold_for), und rennen erneut, sobald eine Wellenfigur näher als CIV_NEAR_M kommt; in der Pause gehen sie
##   zurück an ihren Platz. Die Welle beachtet sie nicht (Ziele sind nur die targets, Missionsseiten führen keine Stadtfehden), sie
##   zählen nie als Abschuss (unit_died nur für eigene Figuren), Fahndung gibt es im Wellenmodus nicht. Schalter civilians_flee.
## TODE: died jeder Figur verbunden, Schütze aus combat.person_killed (im selben Bild NACH died) gemerkt, Auswertung per call_deferred
##   → unit_died {wave, role, kind, shooter, player (Squads.player_of, sonst 0 = TEAM), pos}. Spinne im 2-Hz-Takt (alive / DYING /
##   DEAD), Täter s.culprit. Bekehrte (Persuadertron) verlassen die Welle ohne Abschuss (Metas weg, Zähler converted).
## Welle LEER = Warteschlange, Aufträge und Ankünfte leer und keine eingesetzte Figur lebt → wave_cleared.
## Uhr = aufsummiertes delta (steht in der Pause). Kein print je Bild ([ONS]-Zeilen nur bei Bereit/Welle/Ende), kein globaler Zufall,
## Dictionaries nur mit int/String-Schlüsseln, for … in d.keys(). Kosten: stats() (us_dir ohne die Einsatz-Aufrufe, die stehen in
## us_spawn).

const Config = preload("res://scripts/config.gd")
const Squads = preload("res://scripts/net/squads.gd")
const Names = preload("res://scripts/data/names.gd")
const SpidersScript = preload("res://scripts/characters/spiders.gd")   # Zustände DYING/DEAD
const Plan = preload("res://scripts/data/onslaught_plan.gd")           # Zahlen (eigene Datei des Trupps WELLEN)

const NODE_NAME := "WaveDirector"
const MISSION_RUNNER_PATH := "res://scripts/mission/mission_runner.gd"   # statisches _busy (per load())
const SEED_SALT := 0x0A5E7          # eigener Zufallsstrom neben anderen RNGs aus derselben Partiesaat
const SPIDER_ID_SEED := 0x51D3      # Kennung der Spinne (nur intern, spiders.gd druckt sie im Wachhund)
const RING_M := 1.5                 # Ring um den Torpunkt
const SHUTTLE_RING_M := 1.2         # Ring um den Beampunkt (weitere Figuren desselben Shuttles)
const SNAP_M := 2.5                 # NavMesh-Einrasten höchstens so weit
const SLOW_TICK_S := 0.5            # 2-Hz-Takt: Spinnen, Bekehrte, Nachzügler, Zähler
const REPATH_MOVE_M := 2.0          # Laufbefehl neu, wenn das Ziel so weit weitergezogen ist
const SIDESTEP_HOLD_S := 3.0        # so lange nach dem Ausweichen keinen neuen Laufbefehl
const SPAWN_SAMPLES := 256          # Stichprobe für us_spawn_p95
const US_RING := 600                # JAGD+LEBEN (2026-11-24): Stichprobe für us_dir_p95 (~10 s bei 60 FPS)
const ORDER_WAIT := 0
const ORDER_FLYING := 1
const META_KEYS_RELEASE := ["mission_hostile", "mission_team", "faction_hq", "garrison", "ons_wave"]
## JAGD+LEBEN (2026-11-24): Was der Director mit einer Figur gerade tut (Unit.how – für Messung und Prüfstand)
const HOW_HUNT := "hunt"            # zum Ziel (gleicher Ort)
const HOW_COMBAT := "combat"        # npc_combat führt (Ziel erreichbar)
const HOW_STORM := "storm"          # hinter die Tür des Hauses mit dem Ziel
const HOW_LIFT := "lift"            # zum Aufzug der eigenen Etage
const HOW_RIDE := "ride"            # Aufzugsfahrt begonnen
const HOW_SIEGE := "siege"          # Rückfall: vor der Tür
const HOW_RALLY := "rally"          # kein lebendes Ziel
const HOW_BUSY := "busy"            # Fahrt, Boden, Panik, Psycho …
const DOOR_IN_M := 1.6              # Sturmpunkt so weit hinter der Wand (Spiegel von police_response.RAID_DOOR_DEPTH)
const LIFT_SOON_M := 3.0            # so nah am Aufzug (über COMPANION_REACH hinaus): gleich noch einmal bewerten ...
const LIFT_SOON_S := 0.4            # ... nach so vielen Sekunden (einsteigen statt 1,5 s warten)
const ARRIVE_M := 3.0               # an Belagerungspunkt / rally angekommen: kein Festfahren
const QUEUE_M := 6.0                # so nah an Sturmpunkt bzw. Aufzug: Gedränge, kein Festfahren
const LIFE_AWAY_META := "life_away" # Spiegel von pedestrian.LIFE_AWAY_META (city_life: „drinnen“ versteckt)

signal wave_started(n: int, info: Dictionary)   # info = OnslaughtPlan.wave(...) samt "shuttle": int (Figuren per Shuttle)
signal wave_cleared(n: int, info: Dictionary)
signal unit_died(d: Dictionary)                  # {"wave", "role", "kind": role|"spider", "shooter": Node|null, "player": int (0 = TEAM), "pos": Vector3}
signal stragglers(points: Array)                 # [Vector3 …] alle STRAGGLER_MARK_S, solange Nachzügler gelten


## Eine eingesetzte Figur (Fußfigur oder Spinne)
class Unit:
	var node: Node3D = null
	var spider = null                # Spider (spiders.gd) oder null
	var iid := 0                     # instance_id der Fußfigur (Schlüssel in _by_iid)
	var role := ""
	var wave := 0
	var entry: Dictionary = {}       # Warteschlangeneintrag (für das Neu-Einreihen)
	var gate := ""                   # Tor des Einsatzes ("" = Shuttle)
	var pos := Vector3.ZERO          # zuletzt bekannte Lage
	var hunt_at := 0.0
	var last_hunt := 0.0
	var provoke_at := 0.0
	var hold_until := 0.0            # nach dem Ausweichen: so lange kein neuer Laufbefehl
	var goal := Vector3.INF
	var interrupted := true
	var siege := false
	var stuck_from := Vector3.INF
	var stuck_t := 0.0
	var rewake_at := 0.0
	var dead := false
	var gone := false
	var shooter = null
	# JAGD+LEBEN (2026-11-24), K9/K10 – auch für die 1-Hz-Stichprobe des Prüfstands
	var born := 0.0                  # Partieuhr beim Einsatz
	var how := ""                    # HOW_*
	var target = null                # Ziel der letzten Bewertung (Agent; kann inzwischen frei sein: is_instance_valid)
	var storm_entry = null           # Haus (interiors.Entry) des laufenden Sturms
	var storm_fails := 0             # ... so oft dabei festgefahren
	var lift_entry = null            # zwischengespeicherter Aufzugspunkt: Haus ...
	var lift_floor := -99            # ... Etage ...
	var lift_at := Vector3.INF       # ... Punkt
	var fought := false              # JAGD+LEBEN (2026-11-24), Integration: bei der letzten Bewertung im Gefecht (in_combat)


## Einstellbar für andere Pläne (LOCKDOWN, CPU-Methode WELLE) – Vorgaben aus OnslaughtPlan
var team := Plan.ONS_TEAM
var alert_m := Plan.ALERT_M
var spider_alert_m := Plan.SPIDER_ALERT_M
var gate_min_m := Plan.GATE_MIN_M
var civilians_flee := true          # JAGD+LEBEN (2026-11-24): Passanten fliehen vor der Welle (siehe Kopf PASSANTEN)

var _main: Node = null
var _crowd = null
var _spiders = null
var _dropships = null
var _combat = null
var _npc_combat = null
var _interiors = null
var _navigation = null
var _activity = null
var _mr = null                      # mission_runner.gd (Skript) für den statischen _busy
var _targets: Callable
var _rng := RandomNumberGenerator.new()
var _setup_ok := false
var _stopped := false

var _rally := Vector3.ZERO
var _gates: Array = []              # [{"id", "pos", "from_wave"}]
var _boss_gates: Array = []         # [{"id", "pos"}]
var _pads: Array = []               # [Vector3]

var _clock := 0.0                   # Partieuhr (aufsummiertes delta)
var _slow_at := 0.0
var _wave_n := 0
var _wave_info: Dictionary = {}
var _wave_active := false
var _cap := 12

var _queue: Array = []              # Stücke {"via", "entries": [Eintrag], "requeue": bool}
var _batch: Dictionary = {}         # laufende Torgruppe {"gate", "pos", "k", "base", "entries"}
var _ready_list: Array = []         # Shuttle-Ankünfte {"entry", "spot", "k", "base"}
var _orders: Array = []             # Shuttle-Aufträge {"id", "entries", "state", "since", "next_try", "deadline", "base"}
var _order_seq := 0
var _reserved := 0                  # Plätze im Deckel für Aufträge und Ankünfte
var _units: Array = []              # Unit: eingesetzt, noch nicht ausgewertet
var _by_iid := {}                   # instance_id -> Unit (Fußfiguren; person_killed)
var _alive_foot := 0
var _alive_spiders := 0
var _crate_hold := false
var _next_spawn := 0.0
var _next_group := 0.0
var _spawn_frame := -1
var _last_gate := ""
var _last_pad := Vector3.INF
var _gate_uses := {}                # Tor-ID / "pad<i>" -> Einsätze in dieser Welle
var _hunt_i := 0
var _seq := 0
var _strag_since := -1.0
var _strag_on := false
var _strag_next := 0.0
var _tg_cache: Array = []
var _tg_frame := -1
var _spawn_us_acc := 0              # Einsatzzeit in diesem Bild (aus us_dir herausgerechnet)
# JAGD+LEBEN (2026-11-24), Passanten (Auftrag „mehr Leben“)
var _civ := {}                      # instance_id -> {"node", "home": Vector3, "fled": bool, "hold_until": float}
var _civ_scan_at := 0.0
var _civ_alarm := false             # eine Welle läuft: fliehen statt zurückkehren
var _civ_threats: Array = []        # Orte der Welle, vor denen geflohen wird (offene Tore, Boss-Tore, Pads)

## sieges zählt seit JAGD+LEBEN (2026-11-24) nur noch den Rückfall Belagerung; storms = begonnene Stürme (je Figur und Haus),
## rides = Aufzugsfahrten, combat_released = Gefecht ohne Ziel gelöst (Rückfall rearm, sollte mit K5 0 bleiben); workers* = Passanten
var _st := {
	"spawned": 0, "requeued": 0, "sieges": 0, "shuttle_fallbacks": 0, "alive_max": 0, "queue_max": 0,
	"converted": 0, "lost": 0, "shuttle_orders": 0, "shuttle_delivered": 0, "deaths": 0, "waves": 0,
	"storms": 0, "rides": 0, "combat_released": 0,
	"workers_max": 0, "workers_fled": 0, "workers_repanic": 0, "workers_home": 0, "workers_dead": 0,
}
var _us_frames := 0
var _us_total := 0
var _us_max := 0
var _us_ring := PackedInt32Array()   # JAGD+LEBEN (2026-11-24): die letzten US_RING Bildkosten (us_dir_p95, Abnahme ±0,1 ms)
var _us_ring_i := 0
var _spawn_us: Array = []
var _spawn_us_max := 0
var _spawn_us_i := 0


func _init() -> void:
	name = NODE_NAME


# ==============================================================================
#  SCHNITTSTELLE (S3)
# ==============================================================================

## main: der Spielknoten (crowd, spiders, dropships, combat, npc_combat, interiors, navigation, activity), sites: OnslaughtPlan.sites_of,
## rng_seed: Partiesaat (START.ons.seed), targets: () -> Array lebender Ziele (Agenten).
func setup(main: Node, sites: Dictionary, rng_seed: int, targets: Callable) -> void:
	_main = main
	_crowd = main.get("crowd") if main != null else null
	_spiders = main.get("spiders") if main != null else null
	_dropships = main.get("dropships") if main != null else null
	_combat = main.get("combat") if main != null else null
	_npc_combat = main.get("npc_combat") if main != null else null
	_interiors = main.get("interiors") if main != null else null
	_navigation = main.get("navigation") if main != null else null
	_activity = main.get("activity") if main != null else null
	_mr = load(MISSION_RUNNER_PATH)
	_targets = targets
	_rng.seed = hash([rng_seed, SEED_SALT])
	var rally: Variant = sites.get("rally")
	_rally = rally if rally is Vector3 else Vector3.ZERO
	for key: String in ["gates", "boss_gates", "pads"]:
		var list: Variant = sites.get(key)
		var copy: Array = (list as Array).duplicate() if list is Array else []
		match key:
			"gates":
				_gates = copy
			"boss_gates":
				_boss_gates = copy
			"pads":
				_pads = copy
	if _combat != null and is_instance_valid(_combat) and _combat.has_signal("person_killed") \
			and not _combat.is_connected("person_killed", _on_person_killed):
		_combat.connect("person_killed", _on_person_killed)
	_setup_ok = _crowd != null and not _gates.is_empty()
	if _crowd == null:
		push_warning("WaveDirector: kein crowd (main.crowd) – keine Einsätze")
	if _gates.is_empty():
		push_warning("WaveDirector: keine Tore (sites.gates) – keine Einsätze")
	print("[ONS] WaveDirector bereit: Tore %d, Boss-Tore %d, Pads %d, rally %s" % [_gates.size(), _boss_gates.size(), _pads.size(),
		str(_rally)])


## Welle beginnen (Tore mit from_wave > n bleiben zu). Läuft noch eine, kommen die neuen Gruppen hinten an – es geht nichts verloren.
func start_wave(wave: Dictionary) -> void:
	if not _setup_ok or _stopped:
		return
	_wave_n = maxi(int(wave.get("n", _wave_n + 1)), 1)
	_cap = maxi(int(wave.get("cap", Plan.CAP[0])), 1)
	_wave_info = wave.duplicate(true)
	_gate_uses.clear()
	_strag_since = -1.0
	_strag_on = false
	var bosses: Array = []
	var lists: Array = []          # je Plan-Gruppe ihre Stücke
	var shuttle := 0
	var summary := PackedStringArray()
	var groups_v: Variant = wave.get("groups", [])
	var groups: Array = groups_v if groups_v is Array else []
	for g_v: Variant in groups:
		if not (g_v is Dictionary):
			continue
		var g: Dictionary = g_v
		var via := str(g.get("via", Plan.VIA_GATE))
		var count := maxi(int(g.get("count", 0)), 0)
		if count == 0:
			continue
		summary.append("%s/%s×%d%s" % [str(g.get("role", "")), str(g.get("weapon", "")), count,
			"" if via == Plan.VIA_GATE else " (%s)" % via])
		if via == Plan.VIA_BOSS:
			for i in count:
				bosses.append({"via": Plan.VIA_BOSS, "entries": [_entry(g, via)], "requeue": false})
			continue
		if via == Plan.VIA_SHUTTLE:
			shuttle += count
		var parts := ceili(float(count) / float(Plan.GROUP_MAX))
		var base := floori(float(count) / float(parts))
		var extra := count - base * parts
		var list: Array = []
		for c in parts:
			var size := base + (1 if c < extra else 0)
			var entries: Array = []
			for i in size:
				entries.append(_entry(g, via))
			list.append({"via": via, "entries": entries, "requeue": false})
		lists.append(list)
	var order: Array = bosses
	var r := 0
	var more := true
	while more:
		more = false
		for list: Variant in lists:
			if r < (list as Array).size():
				order.append((list as Array)[r])
				more = true
		r += 1
	_queue.append_array(order)
	_wave_active = true
	_wave_info["shuttle"] = shuttle
	_next_group = minf(_next_group, _clock)
	_st["waves"] = int(_st["waves"]) + 1
	_st["queue_max"] = maxi(int(_st["queue_max"]), queued_count())
	print("[ONS] Welle %d (%s): %d Figuren, Deckel %d – %s" % [_wave_n, str(_wave_info.get("label", "")),
		int(_wave_info.get("total", 0)), _cap, " · ".join(summary)])
	_civ_wave_start(groups)   # JAGD+LEBEN (2026-11-24): Passanten fliehen vor den Toren dieser Welle
	wave_started.emit(_wave_n, _wave_info.duplicate())


## true: dropships nicht busy und keine Kiste wartet
func shuttle_free() -> bool:
	if _crate_hold or _dropships == null or not is_instance_valid(_dropships):
		return false
	return not bool(_dropships.busy())


## Kisten haben Vorrang: solange on, bestellt der Director kein Shuttle (wartende Aufträge laufen in den Rückfall)
func set_crate_hold(on: bool) -> void:
	_crate_hold = on


func alive_count() -> int:
	return _alive_foot + _alive_spiders


## Noch nicht eingesetzt: Warteschlange, laufende Gruppe, Shuttle-Aufträge, Ankünfte
func queued_count() -> int:
	var n := 0
	for b: Variant in _queue:
		n += ((b as Dictionary)["entries"] as Array).size()
	if not _batch.is_empty():
		n += (_batch["entries"] as Array).size()
	for o: Variant in _orders:
		n += ((o as Dictionary)["entries"] as Array).size()
	return n + _ready_list.size()


func active() -> bool:
	return _wave_active and not _stopped


## Ende: keine Einsätze, Jagd aus, alle offenen Shuttle-Rückrufe ungültig
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	_wave_active = false
	_civ_alarm = false
	_queue.clear()
	_batch = {}
	_orders.clear()
	_ready_list.clear()
	_reserved = 0
	_strag_on = false
	var s := stats()
	print("[ONS] WaveDirector stop: spawned %d requeued %d sieges %d shuttle_fallbacks %d alive_max %d queue_max %d us_dir %.0f/%d us_spawn p95 %d max %d" % [
		int(s["spawned"]), int(s["requeued"]), int(s["sieges"]), int(s["shuttle_fallbacks"]), int(s["alive_max"]), int(s["queue_max"]),
		float(s["us_dir_mean"]), int(s["us_dir_max"]), int(s["us_spawn_p95"]), int(s["us_spawn_max"])])
	print("[ONS] Jagd: storms %d rides %d combat_released %d · Passanten %d, geflohen %d, erneut %d, zurück %d, tot %d" % [
		int(s["storms"]), int(s["rides"]), int(s["combat_released"]), int(s["workers"]), int(s["workers_fled"]),
		int(s["workers_repanic"]), int(s["workers_home"]), int(s["workers_dead"])])


func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_dir_mean"] = float(_us_total) / float(maxi(_us_frames, 1))
	out["us_dir_max"] = _us_max
	var ring: Array = Array(_us_ring)
	ring.sort()
	out["us_dir_p95"] = int(ring[mini(int(floor(0.95 * float(ring.size()))), ring.size() - 1)]) if not ring.is_empty() else 0
	out["frames"] = _us_frames
	var sorted: Array = _spawn_us.duplicate()
	sorted.sort()
	out["us_spawn_p95"] = int(sorted[mini(int(floor(0.95 * float(sorted.size()))), sorted.size() - 1)]) if not sorted.is_empty() else 0
	out["us_spawn_max"] = _spawn_us_max
	out["alive"] = alive_count()
	out["queued"] = queued_count()
	out["wave"] = _wave_n
	out["workers"] = _civ.size()        # JAGD+LEBEN (2026-11-24): bekannte Passanten jetzt
	out["civ_alarm"] = _civ_alarm
	return out


## Nur Prüfstand („Rest der Welle“, MatchOnslaught.debug_kill_wave/debug_set_wave): alle lebenden Wellenfiguren sterben durch combat
## (Täter = shooter; Spinnen über spiders.damage), noch nicht Eingesetzte (Warteschlange, Gruppe, Shuttle-Aufträge, Ankünfte) fallen
## weg – sonst liefe die Welle weiter, bis der Rest erschienen ist. Liefert die Zahl der Getöteten.
func debug_kill_all(shooter: Node) -> int:
	_queue.clear()
	_batch = {}
	_orders.clear()
	_ready_list.clear()
	_reserved = 0
	var n := 0
	var who = shooter if shooter != null and is_instance_valid(shooter) else null
	for u_v: Variant in _units.duplicate():
		var u: Unit = u_v
		if u.dead or u.gone:
			continue
		if u.spider != null:
			if _spiders != null and bool(_spiders.alive(u.spider)):
				_spiders.damage(u.spider, 1.0e9, u.spider.pos, Vector3.DOWN, who, "body")
				n += 1
			continue
		if not is_instance_valid(u.node) or bool(u.node.get("is_dead")):
			continue
		var amount := float(u.node.get("max_health")) + 1000.0
		if _combat != null and is_instance_valid(_combat) and _combat.has_method("_damage_walker"):
			_combat.call("_damage_walker", u.node, amount, Vector3.FORWARD, true, who)
		elif u.node.has_method("apply_damage"):
			u.node.call("apply_damage", amount, Vector3.FORWARD, true)
		n += 1
	return n


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if not _setup_ok or _stopped:
		return
	var t0 := Time.get_ticks_usec()
	_spawn_us_acc = 0
	_clock += delta
	_order_step()
	_spawn_step()
	_hunt_step()
	if _clock >= _slow_at:
		_slow_at = _clock + SLOW_TICK_S
		_slow_tick()
	_check_clear()
	var us := maxi(Time.get_ticks_usec() - t0 - _spawn_us_acc, 0)
	_us_frames += 1
	_us_total += us
	_us_max = maxi(_us_max, us)
	if _us_ring.size() < US_RING:
		_us_ring.append(us)
	else:
		_us_ring[_us_ring_i] = us
		_us_ring_i = (_us_ring_i + 1) % US_RING


func _exit_tree() -> void:
	if _combat != null and is_instance_valid(_combat) and _combat.is_connected("person_killed", _on_person_killed):
		_combat.disconnect("person_killed", _on_person_killed)


## Warteschlangeneintrag einer Figur aus einer Plan-Gruppe
func _entry(g: Dictionary, via: String) -> Dictionary:
	return {"role": str(g.get("role", "")), "weapon": str(g.get("weapon", "")), "health": float(g.get("health", 50.0)), "via": via,
		"wave": _wave_n, "requeues": 0, "last_gate": "", "near": Vector3.INF}


## Belegte Plätze im Deckel: lebende Fußfiguren, Spinnen × SPIDER_SLOTS, Reservierungen der Shuttles
func _slots_used() -> int:
	return _alive_foot + _alive_spiders * Plan.SPIDER_SLOTS + _reserved


func _queue_empty() -> bool:
	return _queue.is_empty() and _batch.is_empty() and _orders.is_empty() and _ready_list.is_empty()


func _check_clear() -> void:
	if not _wave_active or not _units.is_empty() or not _queue_empty():
		return
	_wave_active = false
	_civ_alarm = false   # JAGD+LEBEN (2026-11-24): Pause – die Passanten beruhigen sich und gehen zurück (_civ_tick)
	_strag_on = false
	_strag_since = -1.0
	print("[ONS] Welle %d leer (eingesetzt %d, neu eingereiht %d, Belagerungen %d, Rückfälle %d, Stürme %d, Fahrten %d)" % [_wave_n,
		int(_st["spawned"]), int(_st["requeued"]), int(_st["sieges"]), int(_st["shuttle_fallbacks"]), int(_st["storms"]),
		int(_st["rides"])])
	wave_cleared.emit(_wave_n, _wave_info.duplicate())


# ==============================================================================
#  SHUTTLES
# ==============================================================================

## Neue Aufträge aus der Warteschlange (Shuttle-Stücke, sobald Platz im Deckel), dann je Bild höchstens EIN deliver-Versuch;
## Rückfall nach SHUTTLE_FALLBACK_S (abgelehnt/gehalten) bzw. SHUTTLE_DEADLINE_S (angenommen, kein Rückruf).
func _order_step() -> void:
	for i in _queue.size():
		var b: Dictionary = _queue[i]
		if str(b["via"]) != Plan.VIA_SHUTTLE:
			continue
		var entries: Array = b["entries"]
		if _slots_used() + entries.size() > _cap:
			break
		_queue.remove_at(i)
		if _pads.is_empty() or _dropships == null or not is_instance_valid(_dropships):
			_queue.push_front({"via": Plan.VIA_GATE, "entries": entries, "requeue": false})   # kein Landeplatz: gleich aus einem Tor
			_st["shuttle_fallbacks"] = int(_st["shuttle_fallbacks"]) + 1
			break
		_order_seq += 1
		_orders.append({"id": _order_seq, "entries": entries, "state": ORDER_WAIT, "since": _clock, "next_try": _clock,
			"deadline": INF, "base": _rng.randf() * TAU})
		_reserved += entries.size()
		break
	var tried := false
	for o_v: Variant in _orders.duplicate():
		var o: Dictionary = o_v
		if int(o["state"]) == ORDER_FLYING:
			if _clock >= float(o["deadline"]):
				_order_fallback(o)
			continue
		if _clock - float(o["since"]) >= Plan.SHUTTLE_FALLBACK_S:
			_order_fallback(o)
			continue
		if tried or _clock < float(o["next_try"]):
			continue
		tried = true
		o["next_try"] = _clock + Plan.SHUTTLE_RETRY_S
		if not shuttle_free():
			continue
		var pad := _pick_pad()
		if not pad.is_finite():
			continue
		if bool(_dropships.deliver(pad, _on_shuttle.bind(int(o["id"])))):
			o["state"] = ORDER_FLYING
			o["deadline"] = _clock + Plan.SHUTTLE_DEADLINE_S
			_last_pad = pad
			_st["shuttle_orders"] = int(_st["shuttle_orders"]) + 1


## Rückfall: die Figuren des Auftrags kommen als Torgruppe zuerst dran; die ID ist danach ungültig (später Rückruf verworfen)
func _order_fallback(o: Dictionary) -> void:
	_orders.erase(o)
	var entries: Array = o["entries"]
	_reserved = maxi(_reserved - entries.size(), 0)
	_queue.push_front({"via": Plan.VIA_GATE, "entries": entries, "requeue": false})
	_st["shuttle_fallbacks"] = int(_st["shuttle_fallbacks"]) + 1


## dropship-Rückruf (GENAU einmal je angenommenem Flug, mit dem Beampunkt): nur ein laufender Auftrag mit dieser ID zählt
func _on_shuttle(spot: Vector3, order_id: int) -> void:
	if _stopped:
		return
	for o_v: Variant in _orders:
		var o: Dictionary = o_v
		if int(o["id"]) != order_id or int(o["state"]) != ORDER_FLYING:
			continue
		_orders.erase(o)
		var entries: Array = o["entries"]
		for k in entries.size():
			_ready_list.append({"entry": entries[k], "spot": spot, "k": k, "base": float(o["base"])})
		_st["shuttle_delivered"] = int(_st["shuttle_delivered"]) + 1
		return


## Landeplatz wie die Torwahl: ≥ gate_min_m von jedem lebenden Ziel, nicht derselbe wie zuletzt, gewichtet zufällig; sonst der entfernteste
func _pick_pad() -> Vector3:
	var tg := _target_positions()
	var cands: Array = []
	var keys: Array = []
	for i in _pads.size():
		var p: Vector3 = _pads[i]
		if _pads.size() > 1 and p == _last_pad:
			continue
		if _min_dist(p, tg) < gate_min_m:
			continue
		cands.append(p)
		keys.append("pad%d" % i)
	if not cands.is_empty():
		var k := _weighted(keys)
		_gate_uses[str(keys[k])] = int(_gate_uses.get(str(keys[k]), 0)) + 1
		return cands[k]
	var best := Vector3.INF
	var best_d := -1.0
	for p_v: Variant in _pads:
		var p: Vector3 = p_v
		var d := _min_dist(p, tg)
		if d > best_d:
			best_d = d
			best = p
	return best


# ==============================================================================
#  EINSATZ
# ==============================================================================

## Höchstens EINE Figur je Bild und je SPAWN_GAP_S: zuerst Shuttle-Ankünfte, dann die laufende Torgruppe, dann (nach GROUP_GAP_S) die
## nächste Gruppe – eine Spinne, die gerade nicht darf (SPIDERS_MAX, Deckel), wird übersprungen, nicht die ganze Schlange.
func _spawn_step() -> void:
	if _clock < _next_spawn or Engine.get_process_frames() == _spawn_frame:
		return
	if not _ready_list.is_empty():
		var r: Dictionary = _ready_list.pop_front()
		_reserved = maxi(_reserved - 1, 0)
		_spawn_foot(r["entry"], r["spot"], int(r["k"]), float(r["base"]), SHUTTLE_RING_M, true, "")
		return
	if not _batch.is_empty():
		_spawn_from_batch()
		return
	if _clock < _next_group:
		return
	for i in _queue.size():
		var b: Dictionary = _queue[i]
		var via := str(b["via"])
		if via == Plan.VIA_SHUTTLE:
			continue
		if via == Plan.VIA_BOSS:
			if _alive_spiders >= Plan.SPIDERS_MAX or _slots_used() + Plan.SPIDER_SLOTS > _cap:
				continue
			_queue.remove_at(i)
			_spawn_spider(b)
			_next_group = _clock + Plan.GROUP_GAP_S
			return
		if _slots_used() + 1 > _cap:
			return
		_queue.remove_at(i)
		var gate := _pick_gate(b)
		if gate.is_empty():
			_queue.push_front(b)
			return
		_last_gate = str(gate["id"])
		_gate_uses[_last_gate] = int(_gate_uses.get(_last_gate, 0)) + 1
		_batch = {"gate": _last_gate, "pos": gate["pos"], "k": 0, "base": _rng.randf() * TAU, "entries": b["entries"]}
		_spawn_from_batch()
		return


func _spawn_from_batch() -> void:
	if _slots_used() + 1 > _cap:
		return
	var entries: Array = _batch["entries"]
	if entries.is_empty():
		_batch = {}
		return
	var e: Dictionary = entries.pop_front()
	var k := int(_batch["k"])
	_batch["k"] = k + 1
	_spawn_foot(e, _batch["pos"], k, float(_batch["base"]), RING_M, false, str(_batch["gate"]))
	if entries.is_empty():
		_batch = {}
		_next_group = _clock + Plan.GROUP_GAP_S


## Punkt im Ring um center (k-te Figur), aufs NavMesh eingerastet (höchstens SNAP_M), sonst der Wunschpunkt
func _ring_spot(center: Vector3, k: int, base: float, radius: float, exact_first: bool) -> Vector3:
	var want := center
	if not (exact_first and k == 0):
		var ang := base + float(k) * TAU / float(Plan.GROUP_MAX)
		want = center + Vector3(cos(ang), 0.0, sin(ang)) * radius
	if _navigation != null and is_instance_valid(_navigation):
		var snapped: Vector3 = _navigation.closest_point(want + Vector3.UP * 0.3)
		if snapped != Vector3.ZERO and Vector2(snapped.x - want.x, snapped.z - want.z).length() <= SNAP_M:
			return snapped
	return want


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if d.length_squared() < 0.0001:
		return 0.0
	return atan2(-d.x, -d.z)


## Fußfigur einsetzen (wie mission_runner._spawn_now) – Metas, Blick zum rally, Haus-Beobachtung, Tod verbinden
func _spawn_foot(e: Dictionary, center: Vector3, k: int, base: float, radius: float, exact_first: bool, gate_id: String) -> void:
	var role := str(e.get("role", Config.ROLE_PUNK))
	var weapon := str(e.get("weapon", ""))
	var health := maxf(float(e.get("health", 50.0)), 1.0)
	var spot := _ring_spot(center, k, base, radius, exact_first)
	var t0 := Time.get_ticks_usec()
	var person: Node3D = null
	if _crowd != null and is_instance_valid(_crowd):
		person = _crowd.spawn_unit(role, spot, weapon, health)
	_spawn_frame = Engine.get_process_frames()
	_next_spawn = _clock + Plan.SPAWN_GAP_S
	if person == null:
		_spawn_sample(Time.get_ticks_usec() - t0)
		_st["lost"] = int(_st["lost"]) + 1
		push_warning("WaveDirector: crowd.spawn_unit lieferte keine Figur (%s/%s)" % [role, weapon])
		return
	person.rotation.y = _yaw_to(spot, _rally)
	person.set_meta("mission_unit", Names.person_id(Names.seed_of(person)))
	person.set_meta("mission_team", team)
	person.set_meta("ons_wave", true)
	person.set_meta("mission_hostile", alert_m)
	# JAGD+LEBEN (2026-11-24), Integration – PLAN ons_jagd §5, Stellschraube „Kontakt > 30 s“ (NAV_LAYER_ROAD dazu; ONSLAUGHT hat keinen
	# Verkehr): Wellenfiguren laufen wie Agenten und Gefolge auf Config.NAV_LAYERS_FREE (Fahrbahn + Innenräume; die Gehweg-Region trägt
	# das Fahrbahn-Bit mit, nur die Zebra-Polygone nicht – nie WALKWAY | ROAD, Kopf city_navigation.gd). Die Deck-Bits zieht walker.move_to
	# nach. Grund (Fensterlauf TEST): Tor E von DROP YARD führt durch die Frachttor-Durchfahrt (Fahrbahn) – mit WALKWAY | INTERIOR blieben
	# alle 6 Figuren aus E 6 m hinter dem Tor stehen und wurden je zweimal neu eingereiht (+15–20 s bis zum Trupp).
	var nav_agent_v: Variant = person.get("nav_agent")
	if nav_agent_v is NavigationAgent3D:
		(nav_agent_v as NavigationAgent3D).navigation_layers = Config.NAV_LAYERS_FREE
	person.set_meta("faction_hq", "MISSION")
	if role == Config.ROLE_POLICE:
		person.set_meta("garrison", true)
	if _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("watch_extra"):
		_interiors.watch_extra(person)
	var u := Unit.new()
	u.node = person
	u.iid = person.get_instance_id()
	u.role = role
	u.wave = int(e.get("wave", _wave_n))
	u.entry = e
	u.gate = gate_id
	u.pos = spot
	u.born = _clock
	u.hunt_at = _clock + _rng.randf_range(0.05, 0.4)
	u.last_hunt = _clock
	u.provoke_at = _clock
	if person.has_signal("died"):
		person.connect("died", _on_died.bind(u))
	_units.append(u)
	_by_iid[u.iid] = u
	_alive_foot += 1
	_seq += 1
	_st["spawned"] = int(_st["spawned"]) + 1
	_st["alive_max"] = maxi(int(_st["alive_max"]), alive_count())
	_spawn_sample(Time.get_ticks_usec() - t0)


## Spinne aus einem Boss-Tor: spawn + sofort wake_spider (sie geht auf den nächsten lebenden Agenten zu)
func _spawn_spider(b: Dictionary) -> void:
	var entries: Array = b["entries"]
	var e: Dictionary = entries[0] if not entries.is_empty() else {}
	var gate := _pick_boss_gate()
	_spawn_frame = Engine.get_process_frames()
	_next_spawn = _clock + Plan.SPAWN_GAP_S
	if gate.is_empty() or _spiders == null or not is_instance_valid(_spiders):
		_st["lost"] = int(_st["lost"]) + 1
		push_warning("WaveDirector: keine Spinne möglich (Boss-Tor oder main.spiders fehlt)")
		return
	var pos: Vector3 = gate["pos"]
	var factor := maxf(float(e.get("health", Config.SPIDER_HEALTH)) / Config.SPIDER_HEALTH, 0.05)
	var opts := {
		"id": Names.person_id(SPIDER_ID_SEED + _seq),
		"health": factor,
		"team": team,
		"alert": spider_alert_m,
		"patrol": [pos, _rally],
		"mode": "once",
	}
	var t0 := Time.get_ticks_usec()
	var s = _spiders.spawn(pos, _yaw_to(pos, _rally), opts)
	_spawn_sample(Time.get_ticks_usec() - t0)
	if s == null or not is_instance_valid(s.node):
		_st["lost"] = int(_st["lost"]) + 1
		push_warning("WaveDirector: spiders.spawn lieferte keine Spinne")
		return
	_spiders.wake_spider(s, Plan.SPIDER_WAKE_S)
	var u := Unit.new()
	u.node = s.node
	u.spider = s
	u.role = Plan.ROLE_SPIDER
	u.wave = int(e.get("wave", _wave_n))
	u.entry = e
	u.gate = str(gate["id"])
	u.pos = pos
	u.born = _clock
	u.rewake_at = _clock + Plan.SPIDER_REWAKE_S
	_units.append(u)
	_alive_spiders += 1
	_seq += 1
	_st["spawned"] = int(_st["spawned"]) + 1
	_st["alive_max"] = maxi(int(_st["alive_max"]), alive_count())


func _spawn_sample(us: int) -> void:
	_spawn_us_acc += us
	_spawn_us_max = maxi(_spawn_us_max, us)
	if _spawn_us.size() < SPAWN_SAMPLES:
		_spawn_us.append(us)
	else:
		_spawn_us[_spawn_us_i] = us
		_spawn_us_i = (_spawn_us_i + 1) % SPAWN_SAMPLES


# ==============================================================================
#  TORE
# ==============================================================================

## Freigeschaltete Tore (from_wave ≤ n); ist keins frei (Karte ohne Tor ab Welle 1), die mit dem kleinsten from_wave
func _open_gates() -> Array:
	var out: Array = []
	var low := 1 << 30
	for g_v: Variant in _gates:
		var fw := int((g_v as Dictionary).get("from_wave", 1))
		low = mini(low, fw)
		if fw <= _wave_n:
			out.append(g_v)
	if out.is_empty():
		for g_v: Variant in _gates:
			if int((g_v as Dictionary).get("from_wave", 1)) == low:
				out.append(g_v)
	return out


## Torwahl für ein Stück: neu Eingereihte aus dem Tor nächst ihrem Ziel (ab REQUEUE_SWITCH Wiederholungen ein anderes als zuletzt),
## sonst gewichtet zufällig unter den freien (≥ gate_min_m, nicht wie zuletzt); gibt es keins, das entfernteste freigeschaltete.
func _pick_gate(b: Dictionary) -> Dictionary:
	var open := _open_gates()
	if open.is_empty():
		return {}
	var tg := _target_positions()
	var entries: Array = b.get("entries", [])
	var first: Dictionary = entries[0] if not entries.is_empty() else {}
	var requeues := int(first.get("requeues", 0))
	var avoid := ""
	if requeues > 0:
		var near: Vector3 = first.get("near", Vector3.INF)
		if requeues >= Plan.REQUEUE_SWITCH:
			avoid = str(first.get("last_gate", ""))
		var best: Dictionary = {}
		var best_d := INF
		for g_v: Variant in open:
			var g: Dictionary = g_v
			if open.size() > 1 and str(g["id"]) == avoid:
				continue
			var gp: Vector3 = g["pos"]
			if _min_dist(gp, tg) < gate_min_m:
				continue
			var d := _flat(gp, near) if near.is_finite() else 0.0
			if d < best_d:
				best_d = d
				best = g
		if not best.is_empty():
			return best
	var cands: Array = []
	var keys: Array = []
	for g_v: Variant in open:
		var g: Dictionary = g_v
		var id := str(g["id"])
		if id == _last_gate or (avoid != "" and id == avoid):
			continue
		if _min_dist(g["pos"], tg) < gate_min_m:
			continue
		cands.append(g)
		keys.append(id)
	if not cands.is_empty():
		return cands[_weighted(keys)]
	return _farthest(open, tg, avoid)


## Boss-Tor (≥ gate_min_m von jedem Ziel, zufällig; sonst das entfernteste); ohne Boss-Tore die freigeschalteten Tore
func _pick_boss_gate() -> Dictionary:
	var list: Array = _boss_gates if not _boss_gates.is_empty() else _open_gates()
	if list.is_empty():
		return {}
	var tg := _target_positions()
	var cands: Array = []
	for g_v: Variant in list:
		if _min_dist((g_v as Dictionary)["pos"], tg) >= gate_min_m:
			cands.append(g_v)
	if not cands.is_empty():
		return cands[_rng.randi_range(0, cands.size() - 1)]
	return _farthest(list, tg, "")


## Index nach Gewicht 1 / (1 + Einsätze dieser Welle) – Schlüssel in _gate_uses
func _weighted(keys: Array) -> int:
	var sum := 0.0
	var weights: Array = []
	for key: Variant in keys:
		var w := 1.0 / (1.0 + float(_gate_uses.get(str(key), 0)))
		weights.append(w)
		sum += w
	var roll := _rng.randf() * sum
	for i in weights.size():
		roll -= float(weights[i])
		if roll <= 0.0:
			return i
	return weights.size() - 1


func _farthest(list: Array, tg: Array, avoid: String) -> Dictionary:
	var best: Dictionary = {}
	var best_d := -1.0
	for g_v: Variant in list:
		var g: Dictionary = g_v
		if list.size() > 1 and avoid != "" and str(g["id"]) == avoid:
			continue
		var d := _min_dist(g["pos"], tg)
		if d > best_d:
			best_d = d
			best = g
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Kleinster waagerechter Abstand zu den Zielen (INF ohne Ziel)
static func _min_dist(p: Vector3, tg: Array) -> float:
	var best := INF
	for t_v: Variant in tg:
		var t: Vector3 = t_v
		best = minf(best, _flat(p, t))
	return best


## Lebende Ziele dieses Bildes (targets-Callable, einmal je Bild gefragt)
func _targets_now() -> Array:
	var f := Engine.get_process_frames()
	if f == _tg_frame:
		return _tg_cache
	_tg_frame = f
	_tg_cache = []
	if not _targets.is_valid():
		return _tg_cache
	var got: Variant = _targets.call()
	if not (got is Array):
		return _tg_cache
	for t: Variant in got:
		# is_instance_valid VOR „is“: ein freigegebener Agent wäre sonst ein Skriptfehler („previously freed instance“)
		if is_instance_valid(t) and t is Node3D and not bool((t as Node3D).get("is_dead")):
			_tg_cache.append(t)
	return _tg_cache


func _target_positions() -> Array:
	var out: Array = []
	for t: Variant in _targets_now():
		out.append((t as Node3D).global_position)
	return out


# ==============================================================================
#  JAGD, BELAGERUNG, FESTGEFAHREN
# ==============================================================================

## Rundlauf: je Figur alle HUNT_REPATH_S, höchstens HUNT_PER_FRAME Neubewertungen je Bild
func _hunt_step() -> void:
	var n := _units.size()
	if n == 0:
		return
	var budget := Plan.HUNT_PER_FRAME
	var scanned := 0
	while scanned < n and budget > 0:
		# JAGD+LEBEN (2026-11-24), Integration: _hunt kann die Figur über _stuck_check → _requeue aus _units nehmen (seit STUCK_S 6 s
		# oft) – die Liste ist dann kürzer als n. Ohne diese Prüfung „Out of bounds get index“ (Fensterlauf TEST: 5 × in W1/W3).
		if _units.is_empty():
			return
		if _hunt_i >= _units.size():
			_hunt_i = 0
		var u: Unit = _units[_hunt_i]
		_hunt_i += 1
		scanned += 1
		if u.spider != null or u.dead or u.gone or _clock < u.hunt_at:
			continue
		budget -= 1
		var dt := _clock - u.last_hunt
		u.last_hunt = _clock
		u.hunt_at = _clock + Plan.HUNT_REPATH_S
		_hunt(u, dt)


## JAGD+LEBEN (2026-11-24), K9 a): ignore_combat = das Gefecht (in_combat) zählt nicht – der Director entscheidet selbst, wann
## npc_combat führt. Rückfall ohne mission_runner: dieselben Grundfelder.
func _busy(p: Node, ignore_combat := false) -> bool:
	if _mr != null:
		return bool(_mr._busy(p, ignore_combat))
	return (bool(p.get("in_combat")) and not ignore_combat) or float(p.get("panic_time")) > 0.0 or bool(p.get("is_down")) \
		or bool(p.get("displaced"))


## Gleiches Haus und gleiche Etage (draußen: beide null/-1) – wie mission_runner._hunt
func _reachable(p: Node3D, t: Node3D) -> bool:
	if _interiors == null or not is_instance_valid(_interiors):
		return true
	return _interiors.building_of(p) == _interiors.building_of(t) and _interiors.floor_of(p) == _interiors.floor_of(t)


## JAGD+LEBEN (2026-11-24), K9 – siehe Kopf JAGD. Je Figur alle HUNT_REPATH_S:
##   a) Fahrt, Boden, Panik, Psycho … (mission_runner._busy OHNE Gefecht): nichts befehlen, danach sofort neu (interrupted).
##   b) Im Gefecht: Ziel erreichbar → npc_combat führt (Band, Feuer, Nachrücken – Lehre „horde“). Sonst führt der Director zu DIESEM
##      Ziel, ohne provoke und ohne facing_override (npc_combat zielt weiter). Gefecht ohne Ziel → rearm (Rückfall, combat_released).
##   c) Ohne Gefecht: lebendes Ziel mit den geringsten Kosten (_cheapest_target) – allwissend, kein Sichttest.
##   d) Ort → Befehl (_route), immer im Lauf (RUN_FACTOR); move_to nur bei Zielwechsel > REPATH_MOVE_M oder nach einer Unterbrechung.
##   e) Festgefahren in jedem Laufzweig mit dem aktuellen Laufziel (_stuck_check); im Sturm und auf dem Weg zum Aufzug zählt es
##      u.storm_fails (nach STORM_FAILS: Rückfall Belagerung).
func _hunt(u: Unit, dt: float) -> void:
	var p := u.node
	if not is_instance_valid(p) or bool(p.get("is_dead")):
		return
	if p.get("persuaded_by") != null:
		_release_converted(u)
		return
	var pos := p.global_position
	u.pos = pos
	if _busy(p, true):
		u.interrupted = true
		u.how = HOW_BUSY
		_stuck_reset(u, pos)
		return
	if _clock < u.hold_until:
		return   # weicht gerade aus (festgefahren, aber in Sicht)
	var npc_ok: bool = _npc_combat != null and is_instance_valid(_npc_combat)
	var fight := bool(p.get("in_combat"))
	# JAGD+LEBEN (2026-11-24), Integration: Gefecht eben vorbei (Sichtverlust, K5) – npc_combat._disengage hat die Figur mit move_to
	# an die eigene Stelle angehalten, u.goal weiß davon nichts. Ohne neuen Laufbefehl stand sie bis zum Festfahren (Fensterlauf TEST,
	# Welle 3: Sturm auf den Turm, 5–6 s Stillstand 24 m vor der Tür, dann Ausweichen bzw. Neueinreihen).
	if u.fought and not fight:
		u.interrupted = true
	u.fought = fight
	var target: Node3D = null
	if fight:
		var foe = _npc_combat.target_of(p) if npc_ok else null
		if foe == null or not is_instance_valid(foe) or not (foe is Node3D) or bool(foe.get("is_dead")):
			# Rückfall (K5 fehlt oder Zwischenstand): Ein Gefecht ohne Ziel hielte die Figur für immer fest
			if npc_ok:
				_npc_combat.rearm(p)
			_st["combat_released"] = int(_st["combat_released"]) + 1
			fight = false
			u.interrupted = true
		elif _reachable(p, foe):
			# npc_combat führt – ein Laufbefehl von hier machte daraus ein Zittern; endet das Gefecht, sofort neu (interrupted)
			u.interrupted = true
			u.siege = false
			u.target = foe
			u.how = HOW_COMBAT
			_storm_reset(u)
			_stuck_reset(u, pos)
			return
		else:
			target = foe as Node3D
	if target == null:
		target = _cheapest_target(p, pos)
	u.target = target
	var goal := _rally
	if target == null:
		u.how = HOW_RALLY   # kein lebendes Ziel: Posten am rally (die Partie endet ohnehin – OVERRUN)
	else:
		goal = _route(u, p, pos, target)
		if not goal.is_finite():
			_stuck_reset(u, pos)
			return   # Aufzugsfahrt beginnt: danach (busy → interrupted) sofort neu
	if u.how != HOW_SIEGE:
		u.siege = false
	p.set("controlled", true)
	if not fight:
		p.set("facing_override", false)
	p.set("speed_factor", Plan.RUN_FACTOR)
	if u.interrupted or not u.goal.is_finite() or u.goal.distance_to(goal) > REPATH_MOVE_M:
		p.call("move_to", goal)
		u.goal = goal
		u.interrupted = false
	if u.how == HOW_HUNT and not fight and _clock >= u.provoke_at and str(p.get("weapon_name")) != "" and npc_ok:
		u.provoke_at = _clock + Plan.PROVOKE_S
		_npc_combat.provoke(p, target)
	if (u.how == HOW_SIEGE or u.how == HOW_RALLY) and _flat(pos, goal) < ARRIVE_M:
		_stuck_reset(u, pos)   # dort stehen ist das Ziel
		return
	if (u.how == HOW_STORM or u.how == HOW_LIFT) and _flat(pos, goal) < QUEUE_M:
		_stuck_reset(u, pos)   # Gedränge an Tür oder Aufzug ist kein Festfahren (die Horde geht einzeln hindurch)
		return
	if _stuck_check(u, pos, dt, goal) and (u.how == HOW_STORM or u.how == HOW_LIFT):
		u.storm_fails += 1


## K9 c): lebendes Ziel mit den geringsten Kosten – waagerechter Abstand, plus STORM_COST_M, wenn es in einem anderen Haus oder auf einer
## anderen Etage steht. Allwissend: kein Sichttest, keine Tarnung (die Welle weiß, wo die Agenten sind).
func _cheapest_target(p: Node3D, pos: Vector3) -> Node3D:
	var best: Node3D = null
	var best_cost := INF
	for t_v: Variant in _targets_now():
		var t: Node3D = t_v
		var cost := _flat(pos, t.global_position)
		if not _reachable(p, t):
			cost += Plan.STORM_COST_M
		if cost < best_cost:
			best_cost = cost
			best = t
	return best


## K9 d) Ort → Laufziel; setzt u.how. INF = nichts zu laufen (Aufzugsfahrt beginnt gerade).
##   gleiches Haus und gleiche Etage, oder beide draußen → zum Ziel (HUNT)
##   oben in einem Haus, in dem das Ziel nicht steht → erst hinunter (Aufzug); im Erdgeschoss mit dem Ziel draußen → zum Ziel (den
##     Ausgang baut building_interiors._ground_map)
##   Ziel in Haus X, Figur nicht in X → hinter die nächste offene Tür von X (STORM)
##   in X auf der falschen Etage → Aufzug (ride, sonst zum Aufzug der eigenen Etage: LIFT)
##   Rückfall Belagerung (SIEGE, direkt vor der Tür): keine offene Tür, kein Aufzug, oder der Sturm STORM_FAILS-mal festgefahren
func _route(u: Unit, p: Node3D, pos: Vector3, target: Node3D) -> Vector3:
	var at := target.global_position
	if _interiors == null or not is_instance_valid(_interiors):
		u.how = HOW_HUNT
		return at
	var mine = _interiors.building_of(p)
	var theirs = _interiors.building_of(target)
	var my_floor := int(_interiors.floor_of(p))
	if mine == theirs and (mine == null or my_floor == int(_interiors.floor_of(target))):
		u.how = HOW_HUNT
		_storm_reset(u)
		return at
	if mine != null and mine != theirs:
		if my_floor != 0:
			return _ride_or_lift(u, p, pos, mine, my_floor, 0, target)   # oben in einem fremden Haus: erst ins Erdgeschoss
		if theirs == null:
			u.how = HOW_HUNT
			_storm_reset(u)
			return at
	if mine == null or mine != theirs:
		return _storm(u, p, pos, theirs, target)
	return _ride_or_lift(u, p, pos, mine, my_floor, int(_interiors.floor_of(target)), target)


## Sturm (K9/K10): hinter die nächste offene Tür des Hauses, in dem das Ziel steht. Rückfall Belagerung ohne offene Tür oder nach
## STORM_FAILS festgefahrenen Anläufen auf dieses Haus (Zähler je Figur und Haus; ein neues Haus fängt bei 0 an).
func _storm(u: Unit, p: Node3D, pos: Vector3, entry, target: Node3D) -> Vector3:
	if u.storm_entry != entry:
		u.storm_entry = entry
		u.storm_fails = 0
		_st["storms"] = int(_st["storms"]) + 1
	if u.storm_fails >= Plan.STORM_FAILS:
		return _siege(u, p, target)
	var door := _door_in(entry, pos)
	if not door.is_finite():
		return _siege(u, p, target)
	u.how = HOW_STORM
	return door


## Aufzug: fahren, wenn die Figur nah genug an der Kabine steht (COMPANION_REACH wie die Stürmer der Polizei), sonst zum Aufzug dieser
## Etage (lift_spot, je Figur zwischengespeichert); ohne Aufzug – oder im gestürmten Haus STORM_FAILS-mal auf dem Weg zum Aufzug
## festgefahren (Etage ohne Haltestelle, verstellt) – Rückfall Belagerung. INF = Fahrt begonnen.
func _ride_or_lift(u: Unit, p: Node3D, pos: Vector3, entry, from_floor: int, to_floor: int, target: Node3D) -> Vector3:
	if entry == u.storm_entry and u.storm_fails >= Plan.STORM_FAILS:
		return _siege(u, p, target)
	if bool(_interiors.ride(p, to_floor, Config.COMPANION_REACH)):
		u.how = HOW_RIDE
		u.interrupted = true
		u.goal = Vector3.INF
		u.lift_entry = null
		_st["rides"] = int(_st["rides"]) + 1
		return Vector3.INF
	if u.lift_entry != entry or u.lift_floor != from_floor:
		u.lift_entry = entry
		u.lift_floor = from_floor
		u.lift_at = _interiors.lift_spot(entry, from_floor)
	if not u.lift_at.is_finite():
		return _siege(u, p, target)
	u.how = HOW_LIFT
	if _flat(pos, u.lift_at) < Config.COMPANION_REACH + LIFT_SOON_M:
		u.hunt_at = minf(u.hunt_at, _clock + LIFT_SOON_S)   # gleich noch einmal: einsteigen, sobald er nah genug steht
	return u.lift_at


## Rückfall Belagerung: direkt vor der Tür (_siege_point). Erst hier zählen u.siege und sieges.
func _siege(u: Unit, p: Node3D, target: Node3D) -> Vector3:
	if not u.siege:
		u.siege = true
		_st["sieges"] = int(_st["sieges"]) + 1
	u.how = HOW_SIEGE
	return _siege_point(p, target)


func _storm_reset(u: Unit) -> void:
	u.storm_entry = null
	u.storm_fails = 0


## K10: Punkt HINTER der nächsten offenen Tür des Hauses (wie police_response._door_points mit RAID_DOOR_DEPTH): Fassadenpunkt aus
## door_list minus Normale × (Wanddicke + DOOR_IN_M), auf der Bodenhöhe des Hauses. Den Weg von der Straße bis hinter die Schwelle
## kennt die Stadtkarte (Türdurchgang), drinnen übernimmt die Etagenkarte. INF ohne offene Tür (→ Rückfall Belagerung).
func _door_in(entry, from: Vector3) -> Vector3:
	if entry == null or _interiors == null or not is_instance_valid(_interiors):
		return Vector3.INF
	var best := Vector3.INF
	var best_d := INF
	for d_v: Variant in _interiors.door_list(entry):
		if not (d_v is Dictionary):
			continue
		var d: Dictionary = d_v
		if bool(d.get("sealed", false)):
			continue
		var point: Vector3 = d.get("point", Vector3.INF)
		var normal: Vector3 = d.get("normal", Vector3.ZERO)
		if not point.is_finite() or normal == Vector3.ZERO:
			continue
		var dd := _flat(from, point)
		if dd < best_d:
			best_d = dd
			best = point - normal * (Config.WALL_THICKNESS + DOOR_IN_M)
	return best


## Tür des Hauses, in dem das Ziel steht (sonst des Hauses, in dem die Figur selbst steht): nächste offene, SIEGE_DOOR_M davor; sonst rally
func _siege_point(p: Node3D, target: Node3D) -> Vector3:
	if target == null or _interiors == null or not is_instance_valid(_interiors):
		return _rally
	var entry = _interiors.building_of(target)
	if entry == null:
		entry = _interiors.building_of(p)
	if entry == null:
		return _rally
	var best := Vector3.INF
	var best_d := INF
	var from := p.global_position
	for d_v: Variant in _interiors.door_list(entry):
		if not (d_v is Dictionary):
			continue
		var d: Dictionary = d_v
		if bool(d.get("sealed", false)):
			continue
		var point: Vector3 = d.get("point", Vector3.INF)
		var normal: Vector3 = d.get("normal", Vector3.ZERO)
		if not point.is_finite():
			continue
		var at := point + normal * Plan.SIEGE_DOOR_M
		var dd := from.distance_squared_to(at)
		if dd < best_d:
			best_d = dd
			best = at
	return best if best.is_finite() else _rally


func _stuck_reset(u: Unit, pos: Vector3) -> void:
	u.stuck_from = pos
	u.stuck_t = 0.0


## Festgefahren (in jedem Laufzweig des Directors, nicht _busy, nicht unter npc_combat): < STUCK_M in STUCK_S. true = es hat gegriffen
## (neu eingereiht oder ausgewichen).
func _stuck_check(u: Unit, pos: Vector3, dt: float, at: Vector3) -> bool:
	if not u.stuck_from.is_finite() or _flat(pos, u.stuck_from) >= Plan.STUCK_M:
		_stuck_reset(u, pos)
		return false
	u.stuck_t += dt
	if u.stuck_t < Plan.STUCK_S:
		return false
	var seen := true   # ohne Sichtprüfung nie entfernen (lieber ausweichen)
	if _activity != null and is_instance_valid(_activity) and _activity.has_method("in_view_i"):
		seen = bool(_activity.in_view_i(pos, Plan.STUCK_VIEW_MARGIN))
	if not seen:
		_requeue(u, at)
		return true
	var along := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	if along.length_squared() < 0.01:
		along = Vector3.FORWARD
	var side := along.normalized().cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var point := pos + side * Plan.STUCK_SIDESTEP_M
	u.node.call("move_to", point)
	u.goal = point
	u.hold_until = _clock + SIDESTEP_HOLD_S
	u.interrupted = true   # nach dem Ausweichen gleich wieder aufs Ziel
	_stuck_reset(u, pos)
	return true


## Still entfernen und neu einreihen (ohne Obergrenze) – zählt nie als Abschuss, nie als „Welle leer“
func _requeue(u: Unit, near: Vector3) -> void:
	if u.gone or u.dead:
		return
	u.gone = true
	_units.erase(u)
	_by_iid.erase(u.iid)
	var via := Plan.VIA_GATE
	if u.spider != null:
		_alive_spiders = maxi(_alive_spiders - 1, 0)
		via = Plan.VIA_BOSS
	else:
		_alive_foot = maxi(_alive_foot - 1, 0)
		if is_instance_valid(u.node) and _crowd != null and is_instance_valid(_crowd):
			_crowd.remove_person(u.node)   # gone ist schon gesetzt: ein später died-Aufruf (_on_died) tut nichts mehr
	var e: Dictionary = u.entry.duplicate()
	e["requeues"] = int(e.get("requeues", 0)) + 1
	e["near"] = near if near.is_finite() else u.pos
	e["last_gate"] = u.gate
	_queue.append({"via": via, "entries": [e], "requeue": true})
	_st["requeued"] = int(_st["requeued"]) + 1
	_st["queue_max"] = maxi(int(_st["queue_max"]), queued_count())


## Bekehrt (Persuadertron): verlässt die Welle ohne Abschuss; die Missionsseite fällt weg (wie mission_runner._release)
func _release_converted(u: Unit) -> void:
	if u.gone or u.dead:
		return
	u.gone = true
	_units.erase(u)
	_by_iid.erase(u.iid)
	_alive_foot = maxi(_alive_foot - 1, 0)
	if is_instance_valid(u.node):
		for key: String in META_KEYS_RELEASE:
			if u.node.has_meta(key):
				u.node.remove_meta(key)
	_st["converted"] = int(_st["converted"]) + 1


# ==============================================================================
#  2-HZ-TAKT: SPINNEN, VERSCHWUNDENE, NACHZÜGLER
# ==============================================================================

func _slow_tick() -> void:
	for u_v: Variant in _units.duplicate():
		var u: Unit = u_v
		if u.dead or u.gone:
			continue
		if u.spider != null:
			_spider_tick(u)
			continue
		if not is_instance_valid(u.node):
			_requeue(u, u.pos)   # ohne died verschwunden: zurück in die Schlange
			continue
		u.pos = u.node.global_position
		if bool(u.node.get("is_dead")):
			_on_died(u)          # Sicherheitsnetz (died verpasst): ohne Schützen
			continue
		if u.node.get("persuaded_by") != null:
			_release_converted(u)
	_straggler_tick()
	_civ_tick()   # JAGD+LEBEN (2026-11-24): Passanten fliehen / beruhigen sich (nach den frischen u.pos oben)
	_st["alive_max"] = maxi(int(_st["alive_max"]), alive_count())
	_st["queue_max"] = maxi(int(_st["queue_max"]), queued_count())


func _spider_tick(u: Unit) -> void:
	var s = u.spider
	if _spiders == null or not is_instance_valid(_spiders):
		return
	if bool(_spiders.alive(s)):
		u.pos = s.pos
		if _clock >= u.rewake_at:
			u.rewake_at = _clock + Plan.SPIDER_REWAKE_S
			_spiders.wake_spider(s, Plan.SPIDER_WAKE_S)
		return
	var state := int(s.state)
	if state == SpidersScript.State.DYING or state == SpidersScript.State.DEAD:
		u.dead = true
		_units.erase(u)
		_alive_spiders = maxi(_alive_spiders - 1, 0)
		var culprit = s.culprit
		if culprit != null and not is_instance_valid(culprit):
			culprit = null
		_emit_death(u, culprit, s.pos)
		return
	_requeue(u, u.pos)   # ohne Sterben aus der Liste gefallen: neu einreihen (nie eine Gratis-Welle)


## Nachzügler: Warteschlange leer und 1..STRAGGLER_N am Leben seit STRAGGLER_S → alle STRAGGLER_MARK_S Marken, sie rennen
func _straggler_tick() -> void:
	var alive := alive_count()
	if not _wave_active or not _queue_empty() or alive == 0 or alive > Plan.STRAGGLER_N:
		_strag_since = -1.0
		_strag_on = false
		return
	if _strag_since < 0.0:
		_strag_since = _clock
	if not _strag_on:
		if _clock - _strag_since < Plan.STRAGGLER_S:
			return
		_strag_on = true
		_strag_next = _clock
		for u_v: Variant in _units:
			(u_v as Unit).hunt_at = _clock   # gleich neu bewerten: ab jetzt rennen
			(u_v as Unit).interrupted = true
	if _clock < _strag_next:
		return
	_strag_next = _clock + Plan.STRAGGLER_MARK_S
	var points: Array = []
	for u_v: Variant in _units:
		var u: Unit = u_v
		if not u.dead and not u.gone:
			points.append(u.pos)
	stragglers.emit(points)


# ==============================================================================
#  PASSANTEN / HAFENARBEITER (JAGD+LEBEN 2026-11-24, Auftrag „mehr Leben“ – siehe Kopf PASSANTEN)
# ==============================================================================

## Passant im Sinn der Welle: Kennung des Trupps LEBEN (Plan.CIV_META) oder jeder lebende, unbewaffnete Passant ohne Missionsseite
## und ohne Wellen-Meta, der niemandem folgt (Gefolge) und nicht „drinnen“ versteckt ist (city_life).
func _is_civilian(p) -> bool:
	if not is_instance_valid(p) or not (p is Node3D) or bool(p.get("is_dead")):
		return false
	if p.has_meta("ons_wave") or p.get("persuaded_by") != null or p.has_meta(LIFE_AWAY_META):
		return false
	if p.has_meta(Plan.CIV_META):
		return true
	return not p.has_meta("mission_team") and str(p.get("weapon_name")) == ""


## Steht die Figur unter keiner fremden Führung (Missionslauf, Pause, Kontrolle, Stadtleben, Gefecht)? Nur dann schickt der Director
## sie selbst (hold_for, move_to) – sonst genügt die Panik, und ihr eigenes System bringt sie zurück.
static func _civ_free(p) -> bool:
	return not bool(p.get("controlled")) and not bool(p.get("in_combat")) and not bool(p.get("life_hold")) \
		and p.has_method("hold_for")


## Neue Passanten aus crowd.pedestrians aufnehmen (alle CIV_SCAN_S); Platz = wo sie gerade stehen
func _civ_scan() -> void:
	_civ_scan_at = _clock + Plan.CIV_SCAN_S
	if _crowd == null or not is_instance_valid(_crowd):
		return
	var list: Variant = _crowd.get("pedestrians")
	if not (list is Array):
		return
	for q: Variant in list:
		if not is_instance_valid(q) or not _is_civilian(q):
			continue
		var p: Node3D = q
		var id := p.get_instance_id()
		if _civ.has(id):
			continue
		var c := {"node": p, "home": p.global_position, "fled": false, "hold_until": 0.0}
		_civ[id] = c
		if _civ_alarm:
			_civ_flee(c, p, _civ_from(p.global_position), Plan.CIV_FLEE_S)   # mitten in der Welle aufgetaucht
			_st["workers_fled"] = int(_st["workers_fled"]) + 1
	_st["workers_max"] = maxi(int(_st["workers_max"]), _civ.size())


## Wellenbeginn: Fluchtorte = die offenen Tore dieser Welle (from_wave ≤ n), dazu Boss-Tore (Spinne) und Landeplätze (Shuttle), wenn die
## Welle sie nutzt (groups = Plan-Gruppen der Welle). Jeder Passant merkt sich seinen Platz (ist er schon auf der Flucht, bleibt der
## alte) und rennt weg.
func _civ_wave_start(groups: Array) -> void:
	if not civilians_flee:
		return
	var boss := false
	var shuttle := false
	for g_v: Variant in groups:
		if g_v is Dictionary:
			var via := str((g_v as Dictionary).get("via", Plan.VIA_GATE))
			boss = boss or via == Plan.VIA_BOSS
			shuttle = shuttle or via == Plan.VIA_SHUTTLE
	_civ_alarm = false
	_civ_scan()
	_civ_threats = []
	for g_v: Variant in _open_gates():
		_civ_threats.append((g_v as Dictionary)["pos"])
	if boss:
		for g_v: Variant in _boss_gates:
			_civ_threats.append((g_v as Dictionary)["pos"])
	if shuttle:
		_civ_threats.append_array(_pads)
	_civ_alarm = true
	for key: Variant in _civ.keys():
		var c: Dictionary = _civ[key]
		var p = c["node"]
		if not _is_civilian(p):
			continue   # räumt _civ_tick ab
		var at: Vector3 = (p as Node3D).global_position
		if not bool(c["fled"]):
			c["home"] = at
		_civ_flee(c, p, _civ_from(at), Plan.CIV_FLEE_S)
		_st["workers_fled"] = int(_st["workers_fled"]) + 1


## Panik (pedestrian.panic, forced: auch ruhige Figuren mit panic_filter): rennt geradeaus von from weg, schreit (panicked)
func _civ_flee(c: Dictionary, p: Node3D, from: Vector3, seconds: float) -> void:
	c["fled"] = true
	c["hold_until"] = 0.0
	if p.has_method("panic") and not bool(p.get("displaced")):
		p.call("panic", from, seconds, true)


## Fluchtpunkt (die Panik rennt von ihm weg): Abstoßung aller Tore der Welle, je Tor ~ 1/max(Abstand, CIV_PUSH_MIN_M) – das nächste
## Tor zählt am meisten. Ohne Tore der Ort selbst (dann würfelt panic eine Richtung).
func _civ_from(at: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for g_v: Variant in _civ_threats:
		var g: Vector3 = g_v
		var off := Vector3(at.x - g.x, 0.0, at.z - g.z)
		var d := off.length()
		if d < 0.01:
			continue
		push += off / (d * maxf(d, Plan.CIV_PUSH_MIN_M))
	if push.length_squared() < 0.0000001:
		return at
	return at - push.normalized() * 5.0


## Erste lebende Wellenfigur näher als die Grenze (danger: ihre Lagen waagerecht, einmal je Takt aus u.pos) – INF, wenn keine
static func _civ_danger(at: Vector3, danger: PackedVector2Array, near_sq: float) -> Vector3:
	var here := Vector2(at.x, at.z)
	for q: Vector2 in danger:
		if here.distance_squared_to(q) < near_sq:
			return Vector3(q.x, at.y, q.y)
	return Vector3.INF


## 2-Hz-Takt: in der Welle – wer nicht mehr rennt, rennt erneut, sobald eine Wellenfigur nah ist, sonst bleibt er stehen, wo die Flucht
## endete (hold_for; nicht zurück ins Feuer). In der Pause – beruhigt: zurück an den Platz (move_to, nur ohne fremde Führung; mission_runner
## und Stadtleben bringen ihre Leute selbst zurück). Tote zählen als workers_dead (nie als Abschuss: unit_died gibt es nur für Wellenfiguren).
func _civ_tick() -> void:
	if not civilians_flee:
		return
	if _clock >= _civ_scan_at:
		_civ_scan()
	var danger := PackedVector2Array()   # Lagen der lebenden Wellenfiguren (u.pos – eben im 2-Hz-Takt erneuert)
	if _civ_alarm:
		for u_v: Variant in _units:
			var u: Unit = u_v
			if not u.dead and not u.gone:
				danger.append(Vector2(u.pos.x, u.pos.z))
	var near_sq := Plan.CIV_NEAR_M * Plan.CIV_NEAR_M
	for key: Variant in _civ.keys():
		var c: Dictionary = _civ[key]
		var p = c["node"]
		if not is_instance_valid(p) or bool(p.get("is_dead")):
			if is_instance_valid(p):
				_st["workers_dead"] = int(_st["workers_dead"]) + 1
			_civ.erase(key)
			continue
		if not _is_civilian(p):
			_civ.erase(key)   # bekehrt, versteckt, Missionsseite bekommen: nicht mehr unser Passant
			continue
		var at: Vector3 = (p as Node3D).global_position
		var scared: bool = float(p.get("panic_time")) > 0.0 or p.get("run_dir") != Vector3.ZERO
		if _civ_alarm:
			if scared:
				continue
			var near := _civ_danger(at, danger, near_sq)
			if near.is_finite():
				_civ_flee(c, p, near, Plan.CIV_REFLEE_S)
				_st["workers_repanic"] = int(_st["workers_repanic"]) + 1
			elif bool(c["fled"]) and _clock >= float(c["hold_until"]) and _civ_free(p):
				c["hold_until"] = _clock + Plan.CIV_HIDE_S
				p.call("hold_for", Plan.CIV_HIDE_S)
			continue
		if bool(c["fled"]) and not scared:
			c["fled"] = false
			c["hold_until"] = 0.0
			var home: Vector3 = c["home"]
			if _civ_free(p) and _flat(at, home) > Plan.CIV_HOME_M:
				p.call("move_to", home)   # danach führt ihn sein Alltag weiter (Bummel, Stammplatz)
				_st["workers_home"] = int(_st["workers_home"]) + 1


# ==============================================================================
#  TODE
# ==============================================================================

func _on_died(u: Unit) -> void:
	if u.dead or u.gone:
		return
	u.dead = true
	_alive_foot = maxi(_alive_foot - 1, 0)
	if is_instance_valid(u.node):
		u.pos = u.node.global_position
	call_deferred("_settle_death", u)


## combat.person_killed kommt im selben Bild NACH died – der Schütze wird nur gemerkt, ausgewertet wird in _settle_death
func _on_person_killed(shooter, victim) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	var u_v: Variant = _by_iid.get((victim as Object).get_instance_id())
	if u_v == null:
		return
	var u: Unit = u_v
	if u.shooter == null and shooter != null and is_instance_valid(shooter):
		u.shooter = shooter


func _settle_death(u: Unit) -> void:
	_units.erase(u)
	_by_iid.erase(u.iid)
	var shooter = u.shooter if u.shooter != null and is_instance_valid(u.shooter) else null
	_emit_death(u, shooter, u.pos)


func _emit_death(u: Unit, shooter, pos: Vector3) -> void:
	if _stopped:
		return
	_st["deaths"] = int(_st["deaths"]) + 1
	var player := Squads.player_of(shooter) if shooter != null else 0
	unit_died.emit({"wave": u.wave, "role": u.role, "kind": u.role, "shooter": shooter, "player": player, "pos": pos})
