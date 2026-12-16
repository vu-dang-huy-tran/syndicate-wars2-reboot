extends Node
## replication_host.gd – ABGLEICH, SEITE DES HOSTS (Multiplayer Stufe 2, 2026-11-18). Knoten „ReplicationHost“ unter main,
## nur im Mehrspieler beim Host (main lädt das Skript mit load(), nie preload; ohne Sitzung gibt es weder Knoten noch Skript).
## Vertrag: scratchpad mp2/VERTRAG.md (2 Datenformat, 4 Abläufe, 6.3).
## - SICHT: VIEW des Mitspielers (NetSession._rpc_view → on_view) → View.from_poly → Views.set_extra_views: Die Stadt wacht
##   beim Host auch dort, wo der Mitspieler hinschaut (activity & Co. lesen die Zusatzsichten seit Stufe 0).
## - SCHNAPPSCHUSS 20 Hz je Mitspieler (net_snapshot.gd): Agenten ALLER Trupps jeden Takt; Fußfiguren (crowd.awake ∪ corpses
##   ∪ gerade „weg“ – drinnen/versteckt) und Wagen (wach oder Flugwagen) nur im Interessenbereich (Sicht + 16 bzw. 24 m, höchstens
##   VIEW_MAX + Rand um den Pivot). Unverändert (gleiche quantisierte Signatur) nur jeden 10. Takt (Ruhe-Takt, über die ID
##   gestreut). Rangfolge ohne Sortieren in vier Eimern (ausgehungert, geändert im Bild, geändert im Rand, Ruhe fällig) bis
##   BUDGET_BYTES; Pakete ≤ 1150 B, jedes für sich lesbar.
## - SPAWN/DESPAWN zuverlässig: crowd.spawned (nur hier verbunden) + 2-Hz-Durchgang über crowd.pedestrians/corpses und
##   traffic.cars. Figuren verschwinden für den Mitspieler erst, wenn das Objekt freigegeben ist – city_life, breaks,
##   police_crews und floor_life nehmen Lebende vorübergehend aus crowd.pedestrians (drinnen, versteckt); die laufen als „weg“
##   noch bis zu 10 s im Schnappschuss mit (ihre Flags tragen dann HIDDEN), damit sie beim Mitspieler nicht an der Tür stehen
##   bleiben. Wagen verschwinden, sobald sie nicht mehr in traffic.cars stehen (w = der Knoten lebt als Wrack weiter).
## - Bei GO je Mitspieler: MANIFEST (lebende Aufbau-IDs), SPAWN aller Spiel-ID-Figuren/-Wagen, AGENT-STATE aller Agenten;
##   danach AGENT-STATE bei Änderung (4 Hz geprüft). NEED → SPAWN bzw. DESPAWN.
## Flags und Bauparameter liefern FIGUREN (walker.net_flags/net_speed/net_aim, pedestrian.net_spawn_params,
## agent.net_agent_state) und WAGEN (traffic.net_car_flags/net_spawn_params) – hier nur dynamisch gerufen und als
## undurchsichtige Zahlen bzw. Dictionaries durchgereicht. Dictionaries nie mit Knoten als Schlüssel (int-IDs). Kein print je
## Bild, keine Zufallszahl.
## Multiplayer Stufe 3 (2026-11-18), Vertrag scratchpad mp3/VERTRAG.md 7/9.1: Kind „NetEventsHost“ (event_host.gd, per load) =
## EREIGNISBUS – setup setzt combat/destruction/props/notoriety_banner.net_bus und den Tod-Abgriff von walker, _do_tick ruft
## flush je Mitspieler. Fußfiguren im Haus (interiors.building_of) tragen NET_F_INSIDE; Vorschau-Bewohner (Meta "peek", Haus unter
## der Host-Maus) gehen nie hinaus. MANIFEST trägt "bld"/"str" (destruction.net_counts) für den Vergleich beim Mitspieler.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.3–3.4, 4, 6.1: net_bus auch an police_drones, spiders,
## dropships, garbage_trucks, combat.sentries/holes/domes/bubbles/razor/remote_bombs, interiors, PowerGrid.instance(). Je Takt
## EINMAL net_rows aller OBJ-Module + props.net_loose_rows + holes.net_bodies (BODY-ID über _node_ids: Knoten → Wagen-ID) →
## OBJ-Abschnitt je Mitspieler (Interesse je Art, Ruhe-Takt, eigenes Budget OBJ_BUDGET). Ein Wagen, der als BODY geht, fehlt im
## CAR-Abschnitt dieses Takts. MANIFEST zusätzlich pdst/bdmg/sdst/wrk/pwr/obj, danach Startpaket über net_snapshot_start der
## Module (Haken). NEED für OBJ-Spiel-IDs (Drohne/Spinne) → DRONE_SPAWN/SPIDER_SPAWN.
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 4.2/6/9.1: VERSUS-Nebel – fog = MatchVersus (set_fog; sonst
## höchstens 1 Hz aus main.net_match): _tick_peer packt Agenten, die fog_hidden(Mitspieler, id) meldet, NICHT (Zähler fog_dropped;
## _collect_agents bleibt für alle gleich, AGENT-STATE geht weiter), der Ereignisbus bekommt dasselbe Objekt. Koop: fog bleibt null,
## alles wörtlich wie 3b. weapon_drops hängt am Bus (net_bus) und liefert sein Startpaket (net_snapshot_start).
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 5 (nur mit fog, Koop wörtlich wie Stufe 4): Gefolge, das für den
## Empfänger verborgen ist (fog.hidden_ids – dieselbe Menge wie fog_hidden), wird nicht als PED gepackt (Signatur vergessen: beim Aufdecken
## gilt es als geändert und geht sofort hinaus); AGENT-STATE geht je Mitspieler, verborgene Agenten mit veh = 0 (_check_states_fog,
## Startpaket ebenso).

const NetIds = preload("res://scripts/net/net_ids.gd")
const Views = preload("res://scripts/net/views.gd")
const View = preload("res://scripts/net/view.gd")
const NetSnapshot = preload("res://scripts/net/net_snapshot.gd")
const Squads = preload("res://scripts/net/squads.gd")

const TICK_MS := 50                 # 20 Hz
const INTEREST_WALKER := 16.0       # Rand um den Ausschnitt des Mitspielers (m) für Fußfiguren
const INTEREST_CAR := 24.0          # ... für Wagen
const VIEW_MAX := 86.0              # wie activity_manager.VIEW_MAX: Ausschnitt höchstens so weit um den Pivot
const REST_EVERY := 10              # Unverändertes nur jeden so vielten Takt (2 Hz)
const BUDGET_BYTES := 2900          # je Mitspieler und Takt (≈ 58 KB/s)
const STATE_MS := 250               # AGENT-STATE prüfen (4 Hz)
const SWEEP_MS := 500               # Spawn-/Despawn-Durchgang (2 Hz)
const SWEEP_PHASE_MS := 25          # ... versetzt zum Takt (nicht im selben Bild wie das Packen)
const FORGET_TICKS := 200           # Merklisten-Einträge älter als 10 s weg
const AWAY_KEEP_MS := 10000         # „weg“ (drinnen/versteckt) so lange weiter senden
const SPAWN_CHUNK := 32             # SPAWN-Dicts je RPC
const NEED_MAX := 64
const A_Q := 11                     # Schrittweite _aq: id, qx, qy, qz, yaw16, spd, flags, hp, st, aim_y, aim_p
const P_Q := 9                      # Schrittweite _pq: id, qx, qy, qz, yaw8, spd, flags, aim_y, aim_p
const C_Q := 10                     # Schrittweite _cq: id, qx, qy, qz, yaw16, pitch, roll, spd, lift, flags
const INV_XZ := 1.0 / NetSnapshot.XZ_STEP   # Quantisierung im heißen Pfad ausgeschrieben (wie NetSnapshot.q_*)
const INV_Y := 1.0 / NetSnapshot.Y_STEP
const YAW8 := 256.0 / TAU
const YAW16 := 65536.0 / TAU
# --- Multiplayer Stufe 3 (2026-11-18): Ereignisbus ---
const EVENT_HOST_PATH := "res://scripts/net/event_host.gd"
const WALKER_PATH := "res://scripts/characters/walker.gd"
const NET_F_INSIDE := 2048          # Flag-Bit der Fußfiguren: steht im Haus (BUS reserviert, walker ignoriert es)
## ZIELFERNROHR (2026-11-25), Vertrag S/zielfernrohr/VERTRAG.md §6: Agent schaut durchs Fernrohr (Meta sw2_scope). Der Vertrag nennt
## 256 – das ist aber walker.NET_F_PSYCHO (256), 512 PANIC, 1024 STAB, 2048 INSIDE: darum das erste freie Bit der 16-Bit-Agentenflags.
## walker._puppet_apply_flags prüft nur seine eigenen Bits und übergeht dieses. Spiegel in replication_client.NET_F_SCOPE.
const NET_F_SCOPE := 4096
const PEEK_META := "peek"           # floor_life.peek: Vorschau-Bewohner unter der Host-Maus – nie senden
# --- Multiplayer Stufe 3b (2026-11-18): OBJ-Abschnitt ---
const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
const OBJ_BUDGET := 900             # Bytes OBJ je Takt und Mitspieler (≈ 18 KB/s), eigenes Budget neben BUDGET_BYTES
const O_Q := 9                      # Schrittweite _oq: kind, id, qx, qy, qz, rx, ry, rz, sig
## Rand je OBJ-Art (Index = NetSnapshot.O_*): Drohne/Spinne 40, Turm 30, Shuttle/Loch 40, LOOSE/BODY 24 m
const OBJ_MARGIN := [0.0, 40.0, 40.0, 30.0, 40.0, 40.0, 24.0, 24.0]
const SPIDER_TEAMS := ["", "hostile", "neutral"]   # wie NetEvents.TEAMS (SPIDER_SPAWN)

## Je Mitspieler (Schlüssel in _peers: Spielernummer)
class PeerState:
	var player := 0
	var view = null                 # View oder null
	var ready := false              # Startpaket (MANIFEST, SPAWNs, STATE) geschickt
	var sig := {}                   # int-ID -> zuletzt GESENDETE Signatur
	var sent := {}                  # int-ID -> Takt des letzten Sendens
	var starved := {}               # int-ID -> true (im letzten Takt wegen Budget ausgelassen)
	var last_ids: Array = []        # IDs des letzten Takts (Test: sent_ids)
	var bytes := 0
	var packets := 0
	# Multiplayer Stufe 3b (2026-11-18): OBJ, Schlüssel id | (Art << 32) (BODY trägt die Wagen-ID)
	var osig := {}
	var osent := {}
	var ostarved := {}
	var obj_sent := 0
	var obj_bytes := 0

## TEST: true = Host ohne Zusatzsicht des Mitspielers (Phase C des Testtreibers); Schnappschüsse laufen weiter
var debug_views_off := false:
	set(value):
		if debug_views_off == value:
			return
		debug_views_off = value
		_apply_views()

var _main: Node = null
var _net: Node = null
var _crowd: Node = null
var _traffic: Node = null
var _peers := {}                    # Spielernummer -> PeerState
var _w: NetSnapshot = NetSnapshot.new()   # Schreiber (wiederverwendeter Puffer)
var _tick := 0
var _seq := 0
var _next_tick := 0
var _next_state := 0
var _next_sweep := 0
var _sweep_half := 0
# Takt-Puffer (wiederverwendet; Schrittweiten A_Q/P_Q/C_Q)
var _aq := PackedInt64Array()
var _an := 0
var _pq := PackedInt64Array()
var _pn := 0
var _cq := PackedInt64Array()
var _cn := 0
var _psig := PackedInt64Array()     # Signatur je Fußfigur-Kandidat (Index wie _pq / P_Q)
var _csig := PackedInt64Array()     # ... je Wagen-Kandidat
var _bkt_p: Array = [[], [], [], []]
var _bkt_c: Array = [[], [], [], []]
var _sel_p: Array = []
var _sel_c: Array = []
var _agent_ids := {}
var _seen := {}
# Spawn-Melder
var _spawn_queue: Array = []        # WeakRefs aus crowd.spawned (im nächsten _process gemeldet: Metas stehen dann)
var _known_peds := {}               # int-ID -> true: alle Figuren-IDs, die der Mitspieler kennt bzw. kennen soll
var _known_cars := {}               # int-ID -> WeakRef des Wagenknotens
var _reported := {}                 # Spiel-IDs mit verschicktem SPAWN (oder nicht nachbaubar)
var _away := {}                     # int-ID -> [WeakRef, ms seit]: lebt, steht aber in keiner Liste (drinnen, versteckt)
var _away_done := {}                # MP-PRÜFUNG (2026-11-30): int-ID -> true: „weg“-Frist abgelaufen, erst wieder nach Rückkehr in eine Liste
var _state_last := {}               # int-ID (Agent) -> zuletzt geschicktes AGENT-STATE-Dict
# Multiplayer Stufe 3 (2026-11-18)
var _ev: Node = null                # NetEventsHost (event_host.gd)
var _interiors: Object = null       # building_interiors (building_of → NET_F_INSIDE)
var _bus_targets: Array = []        # Objekte, deren net_bus gesetzt wurde (in _exit_tree zurück auf null)
var _tap_set := false
# Multiplayer Stufe 3b (2026-11-18): OBJ-Abschnitt
var _obj_mods: Array = []           # Module mit net_rows (police_drones, spiders, sentries, dropships, holes)
var _loose_src: Object = null       # props (net_loose_rows)
var _body_src: Object = null        # combat.holes (net_bodies)
var _start_mods: Array = []         # Module für das Startpaket (net_snapshot_start)
var _rows: Array = []               # Zeilen dieses Takts [kind, id, xform, payload]
var _oq := PackedInt64Array()
var _oxz := PackedFloat32Array()    # x, z je OBJ-Kandidat
var _osz := PackedInt32Array()      # Eintragsgröße je OBJ-Kandidat
var _opl: Array = []                # Nutzlast je OBJ-Kandidat
var _on := 0
var _bkt_o: Array = [[], [], [], []]
var _sel_o: Array = []
var _sel_osz := PackedInt32Array()
var _obj_kind := {}                 # Spiel-ID (Drohne/Spinne) -> O_* (für NEED)
var _node_ids := {}                 # instance_id eines Wagenknotens -> Wagen-ID (BODY; Wracks bleiben drin)
var _body_set := {}                 # Wagen-IDs, die in diesem Takt als BODY gehen
var _empty_pl := PackedByteArray()
## Multiplayer Stufe 4 (2026-11-18): VERSUS-Nebel (MatchVersus, fog_hidden(player, id) in O(1)); null = Koop/kein Filter
var fog = null
var _asel := PackedInt32Array()     # Indizes in _aq, die für den Mitspieler dieses Takts gepackt werden (nur mit fog)
var _fog_next_find := 0             # Takt, ab dem main.net_match wieder nachgesehen wird (ohne fog, 1 Hz)
var _state_fog := {}                # Versus 0.9 (E1): Spieler -> {Agent-ID: zuletzt an IHN geschicktes AGENT-STATE (veh maskiert)}
const _NO_IDS := {}                 # Versus 0.9 (E1): leere Menge (ohne fog)
# Zähler (stats)
var _st := {"ticks": 0, "frames": 0, "us_total": 0, "us_tick_max": 0, "us_start": 0, "bytes_sent": 0, "packets_sent": 0,
		"spawns_sent": 0, "despawns_sent": 0, "states_sent": 0, "manifests_sent": 0, "needs_rx": 0, "car_unsupported": 0,
		"ped_unsupported": 0, "starved_last": 0, "agents_last": 0, "peds_last": 0, "cars_last": 0, "views_rx": 0,
		"sweeps": 0, "us_sweep_max": 0, "spawn_stripped": 0,
		"obj_sent": 0, "obj_bytes": 0, "obj_starved": 0, "us_obj_max": 0, "us_obj_total": 0, "obj_rows_last": 0,
		"obj_bad_rows": 0, "obj_body_unknown": 0, "obj_needs": 0, "start_mods": 0, "wrk_sent": 0,
		"fog_dropped": 0, "fog_dropped_last": 0, "fog_peds_dropped": 0, "fog_veh_masked": 0}
var _win_us := 0                    # gleitende Sekunde (stats us_avg_1s / us_max_1s)
var _win_frames := 0
var _win_max := 0
var _win_start := 0
var _win_avg_out := 0.0
var _win_max_out := 0


func _init() -> void:
	name = "ReplicationHost"
	process_priority = 100


## main ruft es direkt nach add_child (VERTRAG 4.1)
func setup(main: Node, net: Node) -> void:
	_main = main
	_net = net
	_crowd = main.get("crowd") as Node
	_traffic = main.get("traffic") as Node
	if _crowd != null and _crowd.has_signal("spawned") and not _crowd.is_connected("spawned", _on_spawned):
		_crowd.connect("spawned", _on_spawned)
	var now := Time.get_ticks_msec()
	_next_tick = now
	_next_state = now + STATE_MS
	_next_sweep = now + SWEEP_PHASE_MS + SWEEP_MS
	_win_start = now
	_interiors = main.get("interiors") as Object
	_setup_events(main)


## Multiplayer Stufe 3 (2026-11-18): Ereignisbus anlegen und an die Module hängen (VERTRAG 9.1 „Wer setzt die Felder“).
## Fehlt ein Feld (Trupp noch nicht fertig), bleibt das Modul stumm – genannt in der einen [NET]-Zeile.
func _setup_events(main: Node) -> void:
	var script: Variant = load(EVENT_HOST_PATH) if ResourceLoader.exists(EVENT_HOST_PATH) else null
	if not (script is Script) or not (script as Script).can_instantiate():
		push_warning("Mehrspieler: %s fehlt oder lädt nicht – keine Gefechts-Ereignisse" % EVENT_HOST_PATH)
		return
	_ev = (script as Script).new()
	add_child(_ev)
	var combat: Object = main.get("combat") as Object
	var destruction: Object = combat.get("destruction") as Object if combat != null else null
	var props: Object = destruction.get("props") as Object if destruction != null else null
	var hud: Variant = main.get("hud")
	var banner: Object = (hud as Object).get("notoriety_banner") as Object if hud is Object else null
	_ev.call("setup", _net, destruction)
	var missing: Array = []
	var targets: Array = [["combat", combat], ["destruction", destruction], ["props", props], ["banner", banner]]
	# Multiplayer Stufe 3b (2026-11-18): Sondersysteme (VERTRAG mp3b 6.1)
	var mods := _modules_3b(main)
	for key in ["police_drones", "spiders", "dropships", "garbage_trucks", "sentries", "holes", "domes", "bubbles", "razor",
			"remote_bombs", "interiors", "power_grid", "weapon_drops"]:   # Multiplayer Stufe 4: weapon_drops (drop_place/drop_gone)
		targets.append([key, mods.get(key)])
	for pair in targets:
		var o: Object = pair[1]
		if o != null and is_instance_valid(o) and "net_bus" in o:
			o.set("net_bus", _ev)
			_bus_targets.append(o)
		else:
			missing.append(pair[0])
	_setup_objs(mods, props)
	var walker_script: Variant = load(WALKER_PATH)
	if walker_script is Script and _has_static(walker_script as Script, "set_net_death_tap"):
		(walker_script as Script).call("set_net_death_tap", _ev)
		_tap_set = true
	else:
		missing.append("walker.set_net_death_tap")
	print("[NET] Ereignisbus Host: %s" % ("alle Module angeschlossen" if missing.is_empty() else "ohne " + ", ".join(missing)))


## Multiplayer Stufe 3b (2026-11-18): Module der Sondersysteme nach Namen (fehlende: null)
func _modules_3b(main: Node) -> Dictionary:
	var out := {}
	for key in ["police_drones", "spiders", "dropships", "garbage_trucks", "interiors", "weapon_drops"]:   # Stufe 4: weapon_drops
		out[key] = main.get(key) as Object
	var combat: Object = main.get("combat") as Object
	for key in ["sentries", "holes", "domes", "bubbles", "razor", "remote_bombs"]:
		out[key] = combat.get(key) as Object if combat != null else null
	out["combat"] = combat
	out["power_grid"] = _power_grid()
	return out


static func _power_grid() -> Object:
	if not ResourceLoader.exists(POWER_GRID_PATH):
		return null
	var sc := load(POWER_GRID_PATH) as Script
	if sc == null or not _has_static(sc, "instance"):
		return null
	var g: Variant = sc.call("instance")
	return g as Object if g is Object and is_instance_valid(g) else null


## Multiplayer Stufe 3b (2026-11-18): Quellen des OBJ-Abschnitts und des Startpakets (nur was die Methode hat)
func _setup_objs(mods: Dictionary, props: Object) -> void:
	for key in ["police_drones", "spiders", "sentries", "dropships", "holes"]:
		var o: Object = mods.get(key)
		if o != null and is_instance_valid(o) and o.has_method("net_rows"):
			_obj_mods.append(o)
	if props != null and is_instance_valid(props) and props.has_method("net_loose_rows"):
		_loose_src = props
	var holes: Object = mods.get("holes")
	if holes != null and is_instance_valid(holes) and holes.has_method("net_bodies"):
		_body_src = holes
	for key in ["police_drones", "spiders", "sentries", "combat", "remote_bombs", "razor", "holes", "domes", "bubbles",
			"dropships", "garbage_trucks", "interiors", "power_grid", "weapon_drops"]:   # Stufe 4: liegende Stücke im Startpaket
		var o: Object = mods.get(key)
		if o != null and is_instance_valid(o) and o.has_method("net_snapshot_start"):
			_start_mods.append(o)
	_st["start_mods"] = _start_mods.size()


static func _has_static(sc: Script, method: String) -> bool:
	for m in sc.get_script_method_list():
		if str((m as Dictionary).get("name", "")) == method:
			return true
	return false


## Test/Treiber: der Ereignis-Knoten (oder null)
func event_host() -> Node:
	return _ev


func _exit_tree() -> void:
	if _crowd != null and is_instance_valid(_crowd) and _crowd.is_connected("spawned", _on_spawned):
		_crowd.disconnect("spawned", _on_spawned)
	Views.clear_extra()
	# Multiplayer Stufe 3 (2026-11-18): Bus abhängen
	for o in _bus_targets:
		if o != null and is_instance_valid(o):
			(o as Object).set("net_bus", null)
	_bus_targets.clear()
	if _tap_set:
		_tap_set = false
		var walker_script: Variant = load(WALKER_PATH)
		if walker_script is Script:
			(walker_script as Script).call("set_net_death_tap", null)


# ==============================================================================
#  SCHNITTSTELLE (NetSession, Test)
# ==============================================================================

## NetSession._rpc_view (geprüft: Absender = player, Typen und Größen)
func on_view(player: int, d: Dictionary) -> void:
	var pp := _peer(player)
	var poly: Variant = d.get("poly", PackedVector2Array())
	pp.view = View.from_poly(player, d["pv"], float(d["z"]), float(d["yw"]),
			poly if poly is PackedVector2Array else PackedVector2Array())
	_st["views_rx"] += 1
	_apply_views()


## NetSession._rpc_need (geprüft: Absender, ≤ NEED_MAX ganze Zahlen)
func on_need(player: int, ids: Array) -> void:
	var spawns: Array = []
	var despawns: Array = []
	for raw in ids:
		var id := int(raw)
		_st["needs_rx"] += 1
		if id == 0 or NetIds.kind_of(id) == NetIds.KIND_AGENT:
			continue
		if fog != null and bool(fog.fog_hidden(player, id)):
			continue   # MP-PRÜFUNG (2026-11-30): kein SPAWN (mit genauer Lage) für Figuren im Nebel des Fragenden
		if _obj_kind.has(id):
			# Multiplayer Stufe 3b (2026-11-18): Drohne/Spinne mit Spiel-ID – passendes *_SPAWN-Ereignis (zuverlässig)
			_need_spawn_obj(id, int(_obj_kind[id]))
			continue
		var obj := NetIds.find(id)
		if obj != null and not (obj is Node) and not ("flyer" in obj):
			continue   # Multiplayer Stufe 3b: kein Wagen (z. B. Turm) – nicht über SPAWN nachbaubar
		if obj == null or (obj is Node and ((obj as Node).is_queued_for_deletion() or (obj as Node).has_meta(PEEK_META))):
			despawns.append({"id": id, "w": false})
			continue
		if obj is Node:
			var d := _ped_params(obj, id)
			if not d.is_empty():
				spawns.append(d)
				_known_peds[id] = true
		else:
			var c := _car_params(obj, id)
			if not c.is_empty():
				spawns.append(c)
				_know_car(obj, id)
	_send_spawns(player, spawns)
	if not despawns.is_empty():
		_net.call("send_despawn", player, despawns)
		_st["despawns_sent"] += despawns.size()


## NetSession: Mitspieler weg (IN_GAME) – Sicht und Merklisten weg
func on_player_left(player: int) -> void:
	_peers.erase(player)
	_apply_views()
	if _ev != null and is_instance_valid(_ev):
		_ev.call("on_player_left", player)


## Test: IDs des letzten Takts an diesen Mitspieler (Agenten, Fußfiguren, Wagen)
func sent_ids(player: int) -> Array:
	var pp: PeerState = _peers.get(player)
	return pp.last_ids.duplicate() if pp != null else []


func stats() -> Dictionary:
	var out := _st.duplicate()
	var frames := maxi(int(_st["frames"]), 1)
	out["us_frame_avg"] = float(_st["us_total"]) / float(frames)
	out["us_obj_avg_tick"] = float(_st["us_obj_total"]) / float(maxi(int(_st["ticks"]), 1))   # Multiplayer Stufe 3b
	out["obj_mods"] = _obj_mods.size()
	out["us_avg_1s"] = _win_avg_out
	out["us_max_1s"] = _win_max_out
	var by := {}
	for p in _peers.keys():
		var pp: PeerState = _peers[p]
		by[str(p)] = {"bytes": pp.bytes, "packets": pp.packets, "view": pp.view != null, "tracked": pp.sig.size(),
				"obj_sent": pp.obj_sent, "obj_bytes": pp.obj_bytes, "obj_tracked": pp.osig.size()}
	out["players"] = by
	out["known_peds"] = _known_peds.size()
	out["known_cars"] = _known_cars.size()
	out["away"] = _away.size()
	out["extra_views"] = Views.extra_count()
	out["debug_views_off"] = debug_views_off
	out["fog_on"] = fog != null   # Multiplayer Stufe 4
	if _ev != null and is_instance_valid(_ev):
		out["ev"] = _ev.call("stats")   # Multiplayer Stufe 3: Ereignisbus (Test)
	return out


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	var ticked := false
	var started := false
	if not _spawn_queue.is_empty():
		_flush_spawn_queue()
	if now >= _next_tick:
		_next_tick = maxi(_next_tick + TICK_MS, now - TICK_MS)   # nach einem Hänger nicht nachholen
		started = _ensure_peers()
		_do_tick(now)
		ticked = true
	elif now >= _next_state:
		_next_state = now + STATE_MS
		_check_states()
	elif now >= _next_sweep:
		var half := _sweep_half
		_sweep_half = 1 - half
		_next_sweep = now + (SWEEP_MS if half == 1 else 1)   # zweite Hälfte im nächsten freien Bild
		var s0 := Time.get_ticks_usec()
		_sweep(now, half)
		if half == 1:
			_st["sweeps"] += 1
		_st["us_sweep_max"] = maxi(int(_st["us_sweep_max"]), Time.get_ticks_usec() - s0)
	var us := Time.get_ticks_usec() - t0
	_st["frames"] += 1
	_st["us_total"] += us
	if started:
		_st["us_start"] = maxi(int(_st["us_start"]), us)   # Startpaket: einmalig, nicht in der Takt-Spitze
	elif ticked:
		_st["us_tick_max"] = maxi(int(_st["us_tick_max"]), us)
	_win_us += us
	_win_frames += 1
	_win_max = maxi(_win_max, us)
	if now - _win_start >= 1000:
		_win_avg_out = float(_win_us) / float(maxi(_win_frames, 1))
		_win_max_out = _win_max
		_win_us = 0
		_win_frames = 0
		_win_max = 0
		_win_start = now


## Mitspieler aus der Sitzung übernehmen; neue bekommen das Startpaket. true = es ging ein Startpaket hinaus.
func _ensure_peers() -> bool:
	if _net == null or not is_instance_valid(_net) or not _net.has_method("remote_players"):
		return false
	var started := false
	for raw in _net.call("remote_players"):
		var p := int(raw)
		var pp := _peer(p)
		if not pp.ready:
			pp.ready = true
			_send_start(p)
			started = true
	return started


func _peer(player: int) -> PeerState:
	var pp: PeerState = _peers.get(player)
	if pp == null:
		pp = PeerState.new()
		pp.player = player
		_peers[player] = pp
	return pp


func _apply_views() -> void:
	var list: Array = []
	if not debug_views_off:
		for p in _peers.keys():
			var pp: PeerState = _peers[p]
			if pp.view != null:
				list.append(pp.view)
	Views.set_extra_views(list)


# ==============================================================================
#  TAKT
# ==============================================================================

func _do_tick(now: int) -> void:
	_tick += 1
	_seq = (_seq + 1) & 0xFFFF
	_st["ticks"] = _tick
	var ev := _ev
	if _peers.is_empty():
		if ev != null:
			ev.set("active", false)
			ev.call("end_tick", now)
		return
	_collect_agents()
	# Multiplayer Stufe 4 (2026-11-18): Nebel-Quelle pflegen (Koop: ein if je Takt, main.net_match höchstens 1 Hz)
	if fog != null and not is_instance_valid(fog):
		set_fog(null)
	if fog == null and _tick >= _fog_next_find:
		_fog_next_find = _tick + 20
		_find_fog()
	var objs_done := false
	var any := false
	for p in _peers.keys():
		var pp: PeerState = _peers[p]
		if pp.ready:
			if not objs_done:
				objs_done = true
				_collect_objs()   # Multiplayer Stufe 3b: einmal je Takt für alle Mitspieler
			any = true
			_tick_peer(pp, now)
			if ev != null:
				ev.call("flush", pp.player, pp.view, now)   # Multiplayer Stufe 3: Ereignisse nach dem Schnappschuss
	if ev != null:
		ev.call("end_tick", now)
		ev.set("active", any)


## Agenten aller Trupps einmal je Takt quantisieren (für alle Mitspieler gleich)
func _collect_agents() -> void:
	_an = 0
	_agent_ids.clear()
	var agents := Squads.all_agents()
	if _aq.size() < agents.size() * A_Q:
		_aq.resize(agents.size() * A_Q + A_Q * 4)
	var api := false
	var checked := false
	for a in agents:
		if a == null or not is_instance_valid(a):
			continue
		var id: int = a.net_id
		if id == 0:
			continue
		if not checked:
			checked = true
			api = a.has_method("net_flags")
		_agent_ids[id] = true
		var pos: Vector3 = a.global_position
		var aim := Vector2.ZERO
		var spd := 0.0
		var flags := 0
		if api:
			spd = float(a.call("net_speed"))
			flags = int(a.call("net_flags"))
			aim = a.call("net_aim")
		if a.has_meta(&"sw2_scope") and bool(a.get_meta(&"sw2_scope")):
			flags |= NET_F_SCOPE   # ZIELFERNROHR (2026-11-25): schaut durchs Fernrohr (combat pflegt die Meta) – Glanz beim Mitspieler
		var mh := float(a.max_health)
		var k := _an * A_Q
		_aq[k] = id
		_aq[k + 1] = NetSnapshot.q_xz(pos.x)
		_aq[k + 2] = NetSnapshot.q_y(pos.y)
		_aq[k + 3] = NetSnapshot.q_xz(pos.z)
		_aq[k + 4] = NetSnapshot.q_yaw16(a.rotation.y)
		_aq[k + 5] = NetSnapshot.q_u8(spd, NetSnapshot.SPEED_WALKER)
		_aq[k + 6] = flags & 0xFFFF
		_aq[k + 7] = NetSnapshot.q_u8(float(a.health) / mh if mh > 0.0 else 0.0, 255.0)
		_aq[k + 8] = NetSnapshot.q_u8(float(a.stamina), 255.0)
		_aq[k + 9] = NetSnapshot.q_yaw8(aim.x)
		_aq[k + 10] = NetSnapshot.q_s8(aim.y, NetSnapshot.AIM_PITCH)
		_an += 1


func _tick_peer(pp: PeerState, now: int) -> void:
	for b in 4:
		(_bkt_p[b] as Array).clear()
		(_bkt_c[b] as Array).clear()
	_pn = 0
	_cn = 0
	var v = pp.view
	if v != null:
		_collect_walkers(pp, v)
		_collect_cars(pp, v)
	# Auswahl bis zum Budget: Agenten vorab, dann die Eimer in Rangfolge (je Eimer Fußfiguren vor Wagen)
	_sel_p.clear()
	_sel_c.clear()
	# Multiplayer Stufe 4 (2026-11-18): VERSUS-Nebel – verborgene feindliche Agenten für diesen Mitspieler nicht packen
	var na := _an
	var fg = fog
	if fg != null:
		na = _fog_select(fg, pp.player)
	var avail := BUDGET_BYTES - 3 * NetSnapshot.HEAD - na * NetSnapshot.AGENT_SIZE
	var starved := {}
	for b in 4:
		for idx in _bkt_p[b]:
			if avail >= NetSnapshot.PED_SIZE:
				avail -= NetSnapshot.PED_SIZE
				_sel_p.append(idx)
			else:
				starved[_pq[int(idx) * P_Q]] = true
		for idx in _bkt_c[b]:
			if avail >= NetSnapshot.CAR_SIZE:
				avail -= NetSnapshot.CAR_SIZE
				_sel_c.append(idx)
			else:
				starved[_cq[int(idx) * C_Q]] = true
	pp.starved = starved
	_st["starved_last"] = starved.size()
	_st["agents_last"] = na
	_st["peds_last"] = _sel_p.size()
	_st["cars_last"] = _sel_c.size()
	_select_objs(pp, v)   # Multiplayer Stufe 3b
	# Packen und senden
	var ids: Array = pp.last_ids
	ids.clear()
	var parts := NetSnapshot.parts_for(na, _sel_p.size(), _sel_c.size(), _sel_osz)
	var part := 0
	var host_ms := now & 0xFFFFFFFF
	var w := _w
	w.begin(_seq, host_ms, part, parts)
	var aq := _aq
	var asel := _asel
	for j in na:
		var i: int = asel[j] if fg != null else j
		if not w.room(NetSnapshot.AGENT_SIZE):
			_send(pp, w.finish())
			part += 1
			w.begin(_seq, host_ms, part, parts)
		var k := i * A_Q
		w.put_agent(aq[k], aq[k + 1], aq[k + 2], aq[k + 3], aq[k + 4], aq[k + 5], aq[k + 6], aq[k + 7], aq[k + 8], aq[k + 9],
				aq[k + 10])
		ids.append(aq[k])
	var sigs: Dictionary = pp.sig
	var sent: Dictionary = pp.sent
	var tick := _tick
	var pq := _pq
	var psig := _psig
	for idx in _sel_p:
		if not w.room(NetSnapshot.PED_SIZE):
			_send(pp, w.finish())
			part += 1
			w.begin(_seq, host_ms, part, parts)
		var k: int = idx * P_Q
		var id := pq[k]
		w.put_ped(id, pq[k + 1], pq[k + 2], pq[k + 3], pq[k + 4], pq[k + 5], pq[k + 6], pq[k + 7], pq[k + 8])
		sigs[id] = psig[idx]
		sent[id] = tick
		ids.append(id)
	var cq := _cq
	var csig := _csig
	for idx in _sel_c:
		if not w.room(NetSnapshot.CAR_SIZE):
			_send(pp, w.finish())
			part += 1
			w.begin(_seq, host_ms, part, parts)
		var k: int = idx * C_Q
		var id := cq[k]
		w.put_car(id, cq[k + 1], cq[k + 2], cq[k + 3], cq[k + 4], cq[k + 5], cq[k + 6], cq[k + 7], cq[k + 8], cq[k + 9])
		sigs[id] = csig[idx]
		sent[id] = tick
		ids.append(id)
	# Multiplayer Stufe 3b (2026-11-18): OBJ nach den Wagen (nie über zwei Pakete geteilt)
	if not _sel_o.is_empty():
		var oq := _oq
		var osig: Dictionary = pp.osig
		var osent: Dictionary = pp.osent
		for idx in _sel_o:
			var size: int = _osz[idx]
			if not w.room(size):
				_send(pp, w.finish())
				part += 1
				w.begin(_seq, host_ms, part, parts)
			var k: int = idx * O_Q
			w.put_obj(oq[k], oq[k + 1], oq[k + 2], oq[k + 3], oq[k + 4], oq[k + 5], oq[k + 6], oq[k + 7], _opl[idx])
			var key: int = oq[k + 1] | (oq[k] << 32)
			osig[key] = oq[k + 8]
			osent[key] = tick
			pp.obj_sent += 1
			pp.obj_bytes += size
			_st["obj_sent"] += 1
			_st["obj_bytes"] += size
	_send(pp, w.finish())


func _send(pp: PeerState, bytes: PackedByteArray) -> void:
	if _net == null or not is_instance_valid(_net):
		return   # Multiplayer Stufe 4 (2026-11-18, Test-Trupp): Host verlässt am Endschirm (MAIN MENU) – die Sitzung ist schon weg, die Welt blendet noch ab
	_net.call("send_snapshot", pp.player, bytes)
	pp.bytes += bytes.size()
	pp.packets += 1
	_st["bytes_sent"] += bytes.size()
	_st["packets_sent"] += 1


## Fußfiguren im Interessenbereich quantisieren (Formeln wie NetSnapshot.q_*, hier ausgeschrieben – der heiße Pfad) und in
## die Eimer legen: 0 ausgehungert, 1 geändert im Ausschnitt, 2 geändert im Rand, 3 Ruhe-Takt fällig; sonst nicht senden.
## Die Signatur (Lage + Gier + Tempo exakt in 64 Bit, Flags/Ziel darübergemischt) merkt _psig für das Packen.
func _collect_walkers(pp: PeerState, v) -> void:
	_seen.clear()
	var e: PackedFloat32Array = v.edges
	if e.size() < 12 or _crowd == null or not is_instance_valid(_crowd):
		return
	var e0 := e[0]
	var e1 := e[1]
	var e2 := e[2]
	var e3 := e[3]
	var e4 := e[4]
	var e5 := e[5]
	var e6 := e[6]
	var e7 := e[7]
	var e8 := e[8]
	var e9 := e[9]
	var e10 := e[10]
	var e11 := e[11]
	var pv: Vector3 = v.pivot
	var maxr := VIEW_MAX + INTEREST_WALKER
	var maxr2 := maxr * maxr
	var api := -1
	var starved: Dictionary = pp.starved
	var sigs: Dictionary = pp.sig
	var b0: Array = _bkt_p[0]
	var b1: Array = _bkt_p[1]
	var b2: Array = _bkt_p[2]
	var b3: Array = _bkt_p[3]
	var tick := _tick
	var itr: Object = _interiors if _interiors != null and is_instance_valid(_interiors) else null
	var fog_ids: Dictionary = _fog_ids_of(pp.player) if fog != null else _NO_IDS   # Versus 0.9 (E1): Gefolge im Nebel
	var fog_on := not fog_ids.is_empty()
	var lists: Array = [_crowd.get("awake"), _crowd.get("corpses"), null]
	if not _away.is_empty():
		var away: Array = []
		for id in _away.keys():
			var wa: Variant = (_away[id][0] as WeakRef).get_ref()
			if wa != null:
				away.append(wa)
		lists[2] = away
	for list in lists:
		if not (list is Array):
			continue
		for w in list:
			if w == null or not is_instance_valid(w):
				continue
			var pos: Vector3 = w.global_position
			var dx := pos.x - pv.x
			var dz := pos.z - pv.z
			if dx * dx + dz * dz > maxr2:
				continue
			var d := maxf(maxf(e0 * pos.x + e1 * pos.z - e2, e3 * pos.x + e4 * pos.z - e5),
				maxf(e6 * pos.x + e7 * pos.z - e8, e9 * pos.x + e10 * pos.z - e11))
			if d > INTEREST_WALKER:
				continue
			var id: int = w.net_id
			if id == 0 or _seen.has(id) or _agent_ids.has(id):
				continue
			_seen[id] = true
			if w.has_meta(PEEK_META):
				continue   # Multiplayer Stufe 3: Vorschau-Bewohner nie senden
			if fog_on and fog_ids.has(id) and not bool(w.is_dead):
				sigs.erase(id)   # Versus 0.9 (E1): verborgenes Gefolge nicht packen; beim Aufdecken gilt es als geändert
				_st["fog_peds_dropped"] += 1
				continue
			if api < 0:
				api = 1 if w.has_method("net_flags") else 0
			var spd := 0.0
			var flags := 0
			var aim := Vector2.ZERO
			if api == 1:
				spd = w.call("net_speed")
				flags = w.call("net_flags")
				aim = w.call("net_aim")
			if itr != null and itr.call("building_of", w) != null:
				flags |= NET_F_INSIDE   # Multiplayer Stufe 3: im Haus – der Mitspieler ordnet Etage/Sichtbarkeit selbst ein
			var qx := clampi(roundi(pos.x * INV_XZ), -32768, 32767)
			var qy := clampi(roundi(pos.y * INV_Y), -32768, 32767)
			var qz := clampi(roundi(pos.z * INV_XZ), -32768, 32767)
			var yw := roundi(fposmod(float(w.rotation.y), TAU) * YAW8) & 0xFF
			var sp := clampi(roundi(spd * NetSnapshot.SPEED_WALKER), 0, 255)
			var ay := roundi(fposmod(aim.x, TAU) * YAW8) & 0xFF
			var ap := clampi(roundi(aim.y * NetSnapshot.AIM_PITCH), -128, 127)
			flags &= 0xFFFF
			var sig := ((qx & 0xFFFF) | ((qz & 0xFFFF) << 16) | ((qy & 0xFFFF) << 32) | (yw << 48) | (sp << 56)) \
					^ ((flags | (ay << 16) | ((ap & 0xFF) << 24)) << 7)
			if _psig.size() <= _pn:
				_psig.resize(_pn * 2 + 32)
				_pq.resize(_psig.size() * P_Q)
			var k := _pn * P_Q
			_pq[k] = id
			_pq[k + 1] = qx
			_pq[k + 2] = qy
			_pq[k + 3] = qz
			_pq[k + 4] = yw
			_pq[k + 5] = sp
			_pq[k + 6] = flags
			_pq[k + 7] = ay
			_pq[k + 8] = ap
			_psig[_pn] = sig
			if starved.has(id):
				b0.append(_pn)
			elif sigs.get(id, null) != sig:
				if d <= 0.0:
					b1.append(_pn)
				else:
					b2.append(_pn)
			elif (id + tick) % REST_EVERY == 0:
				b3.append(_pn)
			_pn += 1


## Wagen im Interessenbereich (wach oder Flugwagen) quantisieren und einordnen (wie _collect_walkers)
func _collect_cars(pp: PeerState, v) -> void:
	if _traffic == null or not is_instance_valid(_traffic):
		return
	var e: PackedFloat32Array = v.edges
	if e.size() < 12:
		return
	var pv: Vector3 = v.pivot
	var maxr := VIEW_MAX + INTEREST_CAR
	var maxr2 := maxr * maxr
	var api := _traffic.has_method("net_car_flags")
	var starved: Dictionary = pp.starved
	var sigs: Dictionary = pp.sig
	var b0: Array = _bkt_c[0]
	var b1: Array = _bkt_c[1]
	var b2: Array = _bkt_c[2]
	var b3: Array = _bkt_c[3]
	var tick := _tick
	for car in _traffic.get("cars"):
		if car == null or (car.asleep and not car.flyer):
			continue
		var node: Node3D = car.node
		if node == null or not is_instance_valid(node):
			continue
		var pos := node.global_position
		var dx := pos.x - pv.x
		var dz := pos.z - pv.z
		if dx * dx + dz * dz > maxr2:
			continue
		var d := maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
			maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))
		if d > INTEREST_CAR:
			continue
		var id: int = car.net_id
		if id == 0:
			continue   # Wagen der freien Karte (ohne ID): Stufe 2 unabgeglichen (VERTRAG 8)
		if not _body_set.is_empty() and _body_set.has(id):
			continue   # Multiplayer Stufe 3b: geht in diesem Takt als BODY (volle Drehung)
		var eu := node.global_transform.basis.orthonormalized().get_euler()
		var flags: int = (int(_traffic.call("net_car_flags", car)) if api else 0) & 0xFF
		var qx := clampi(roundi(pos.x * INV_XZ), -32768, 32767)
		var qy := clampi(roundi(pos.y * INV_Y), -32768, 32767)
		var qz := clampi(roundi(pos.z * INV_XZ), -32768, 32767)
		var yw := roundi(fposmod(eu.y, TAU) * YAW16) & 0xFFFF
		var pitch := clampi(roundi(eu.x * NetSnapshot.CAR_TILT), -128, 127)
		var roll := clampi(roundi(eu.z * NetSnapshot.CAR_TILT), -128, 127)
		var sp := clampi(roundi(absf(float(car.speed)) * NetSnapshot.SPEED_CAR), 0, 255)
		var lf := clampi(roundi(float(car.lift) * 255.0), 0, 255)
		var sig := ((qx & 0xFFFF) | ((qz & 0xFFFF) << 16) | ((qy & 0xFFFF) << 32) | (yw << 48)) \
				^ (((pitch & 0xFF) | ((roll & 0xFF) << 8) | (sp << 16) | (lf << 24) | (flags << 32)) << 5)
		if _csig.size() <= _cn:
			_csig.resize(_cn * 2 + 16)
			_cq.resize(_csig.size() * C_Q)
		var k := _cn * C_Q
		_cq[k] = id
		_cq[k + 1] = qx
		_cq[k + 2] = qy
		_cq[k + 3] = qz
		_cq[k + 4] = yw
		_cq[k + 5] = pitch
		_cq[k + 6] = roll
		_cq[k + 7] = sp
		_cq[k + 8] = lf
		_cq[k + 9] = flags
		_csig[_cn] = sig
		if starved.has(id):
			b0.append(_cn)
		elif sigs.get(id, null) != sig:
			if d <= 0.0:
				b1.append(_cn)
			else:
				b2.append(_cn)
		elif (id + tick) % REST_EVERY == 0:
			b3.append(_cn)
		_cn += 1


# ==============================================================================
#  AGENT-STATE (4 Hz)
# ==============================================================================

func _check_states() -> void:
	if _peers.is_empty():
		return
	if fog != null:
		_check_states_fog()   # Versus 0.9 (E1): je Mitspieler, verborgene Agenten mit veh = 0
		return
	var changed: Array = []
	for a in Squads.all_agents():
		if a == null or not is_instance_valid(a) or not a.has_method("net_agent_state"):
			continue
		var id: int = a.net_id
		if id == 0:
			continue
		var d: Dictionary = a.call("net_agent_state")
		d["id"] = id
		if _state_last.get(id, null) != d:
			_state_last[id] = d
			changed.append(d)
	if not changed.is_empty():
		for p in _peers.keys():
			var pp: PeerState = _peers[p]
			if pp.ready:
				_net.call("send_state", pp.player, changed)
				_st["states_sent"] += changed.size()


# ==============================================================================
#  SPAWN / DESPAWN / START
# ==============================================================================

func _on_spawned(person) -> void:
	if person != null and is_instance_valid(person):
		_spawn_queue.append(weakref(person))


## Neu entstandene Figuren melden (ein Bild nach crowd.spawned: Metas wie mission_unit/no_respawn stehen dann)
func _flush_spawn_queue() -> void:
	var spawns: Array = []
	for wr in _spawn_queue:
		var p: Variant = (wr as WeakRef).get_ref()
		if p == null or not is_instance_valid(p) or (p as Node).is_queued_for_deletion() or (p as Node).has_meta(PEEK_META):
			continue   # Vorschau-Bewohner (peek): erst wenn sie echte Bewohner werden, über den Durchgang (Stufe 3)
		var id := NetIds.ensure_id(p)
		if id == 0 or NetIds.kind_of(id) == NetIds.KIND_AGENT:
			continue
		_known_peds[id] = true
		if NetIds.is_runtime(id) and not _reported.has(id):
			_reported[id] = true
			var d := _ped_params(p, id)
			if not d.is_empty():
				spawns.append(d)
	_spawn_queue.clear()
	_send_spawns(0, spawns)


## Startpaket für einen Mitspieler: MANIFEST, SPAWN aller Spiel-ID-Figuren/-Wagen, AGENT-STATE aller Agenten
func _send_start(player: int) -> void:
	var man_ped: Array = []
	var man_dead: Array = []
	var man_car: Array = []
	var spawns: Array = []
	var seen := {}
	if _crowd != null and is_instance_valid(_crowd):
		for list in [_crowd.get("pedestrians"), _crowd.get("corpses")]:
			if not (list is Array):
				continue
			for p in list:
				if p == null or not is_instance_valid(p) or (p as Node).has_meta(PEEK_META):
					continue
				var id := NetIds.ensure_id(p)
				if id == 0 or seen.has(id):
					continue
				seen[id] = true
				_known_peds[id] = true
				if NetIds.is_runtime(id):
					_reported[id] = true
					var d := _ped_params(p, id)
					if not d.is_empty():
						spawns.append(d)
				else:
					man_ped.append(id)
					if bool(p.is_dead):
						man_dead.append(id)
	if _traffic != null and is_instance_valid(_traffic):
		for car in _traffic.get("cars"):
			if car == null:
				continue
			var id: int = car.net_id
			if id == 0:
				continue
			_know_car(car, id)
			if NetIds.is_runtime(id):
				var c := _car_params(car, id)
				_reported[id] = true
				if not c.is_empty():
					spawns.append(c)
			else:
				man_car.append(id)
	var man := {"ped": man_ped, "dead": man_dead, "car": man_car}
	# Multiplayer Stufe 3 (2026-11-18): Zahl der Häuser/Strukturen mit Aufbau-Index (ZERSTÖRUNG) – der Mitspieler vergleicht
	var combat: Object = _main.get("combat") as Object if _main != null else null
	var destruction: Object = combat.get("destruction") as Object if combat != null else null
	if destruction != null and destruction.has_method("net_counts"):
		var nc: Variant = destruction.call("net_counts")
		if nc is Dictionary:
			man["bld"] = int((nc as Dictionary).get("bld", -1))
			man["str"] = int((nc as Dictionary).get("str", -1))
	_manifest_3b(man)   # Multiplayer Stufe 3b (2026-11-18): Zustand vor GO
	_net.call("send_manifest", player, man)
	_st["manifests_sent"] += 1
	_send_spawns(player, spawns)
	_start_package(player)    # Multiplayer Stufe 3b: Laufendes als Ereignisse (gehen im selben Takt nach dem MANIFEST hinaus)
	var states: Array = []
	for a in Squads.all_agents():
		if a == null or not is_instance_valid(a) or not a.has_method("net_agent_state"):
			continue
		var id: int = a.net_id
		if id == 0:
			continue
		var d: Dictionary = a.call("net_agent_state")
		d["id"] = id
		_state_last[id] = d
		states.append(d)
	if fog != null:
		states = _fog_states_start(player, states)   # Versus 0.9 (E1): veh = 0 für ihm verborgene Agenten
	if not states.is_empty():
		_net.call("send_state", player, states)
		_st["states_sent"] += states.size()


## 2 Hz in zwei Hälften auf zwei Bildern (Spitzen klein halten): Hälfte 0 = Figuren (ungemeldete Spiel-IDs melden,
## Verschwundenes abmelden, „weg“ pflegen), Hälfte 1 = Wagen + Merklisten aufräumen.
func _sweep(now: int, half: int) -> void:
	if _peers.is_empty():
		return
	var spawns: Array = []
	var despawns: Array = []
	if half == 0:
		_sweep_figures(now, spawns, despawns)
	else:
		_sweep_cars(spawns, despawns)
		# Merklisten: Einträge älter als 10 s weg (beim nächsten Mal gilt die ID wieder als geändert)
		for p in _peers.keys():
			var pp: PeerState = _peers[p]
			for id in pp.sent.keys():
				if _tick - int(pp.sent[id]) > FORGET_TICKS:
					pp.sent.erase(id)
					pp.sig.erase(id)
			for key in pp.osent.keys():   # Multiplayer Stufe 3b
				if _tick - int(pp.osent[key]) > FORGET_TICKS:
					pp.osent.erase(key)
					pp.osig.erase(key)
	_send_spawns(0, spawns)
	if not despawns.is_empty():
		for p in _peers.keys():
			var pp: PeerState = _peers[p]
			if pp.ready:
				_net.call("send_despawn", pp.player, despawns)
				_st["despawns_sent"] += despawns.size()


func _sweep_figures(now: int, spawns: Array, despawns: Array) -> void:
	var present := {}
	if _crowd != null and is_instance_valid(_crowd):
		for list in [_crowd.get("pedestrians"), _crowd.get("corpses")]:
			if not (list is Array):
				continue
			for p in list:
				if p == null or not is_instance_valid(p) or (p as Node).has_meta(PEEK_META):
					continue
				var id: int = p.net_id
				if id == 0:
					id = NetIds.ensure_id(p)
					if id == 0:
						continue
				present[id] = true
				if not _known_peds.has(id):
					_known_peds[id] = true
					if NetIds.is_runtime(id) and not _reported.has(id):
						_reported[id] = true
						var d := _ped_params(p, id)
						if not d.is_empty():
							spawns.append(d)
	var away_any := not _away.is_empty()
	var done_any := not _away_done.is_empty()
	for id in _known_peds.keys():
		if present.has(id):
			if away_any:
				_away.erase(id)
			if done_any:
				_away_done.erase(id)
			continue
		var obj := NetIds.find(int(id))
		if obj == null or not (obj is Node) or (obj as Node).is_queued_for_deletion() or (obj as Node).has_meta(PEEK_META):
			despawns.append({"id": int(id), "w": false})
			_known_peds.erase(id)
			_reported.erase(id)
			_away.erase(id)
			_away_done.erase(id)
		elif not _away.has(id) and not _away_done.has(id):   # MP-PRÜFUNG: abgelaufene nicht sofort neu eintragen (Frist liefe nie ab)
			_away[id] = [weakref(obj), now]
	for id in _away.keys():
		if now - int(_away[id][1]) > AWAY_KEEP_MS:
			_away.erase(id)
			_away_done[id] = true


func _sweep_cars(spawns: Array, despawns: Array) -> void:
	if _traffic == null or not is_instance_valid(_traffic):
		return
	var cars_now := {}
	for car in _traffic.get("cars"):
		if car == null:
			continue
		var id: int = car.net_id
		if id == 0:
			continue
		cars_now[id] = true
		if not _known_cars.has(id):
			_know_car(car, id)
			if NetIds.is_runtime(id) and not _reported.has(id):
				_reported[id] = true
				var c := _car_params(car, id)
				if not c.is_empty():
					spawns.append(c)
	for id in _known_cars.keys():
		if cars_now.has(id):
			continue
		var node: Variant = (_known_cars[id] as WeakRef).get_ref()
		var wreck: bool = node != null and is_instance_valid(node) and not (node as Node).is_queued_for_deletion()
		despawns.append({"id": int(id), "w": wreck})
		if not wreck:
			for nk in _node_ids.keys():   # Multiplayer Stufe 3b: nur Wracks bleiben als BODY-Quelle
				if int(_node_ids[nk]) == int(id):
					_node_ids.erase(nk)
					break
		_known_cars.erase(id)
		_reported.erase(id)


func _know_car(car, id: int) -> void:
	var node: Variant = car.get("node") if car is Object else null
	_known_cars[id] = weakref(node) if node is Object and is_instance_valid(node) else weakref(null)
	if node is Object and is_instance_valid(node):
		_node_ids[(node as Object).get_instance_id()] = id   # Multiplayer Stufe 3b: BODY (Knoten → Wagen-ID)


## SPAWN-Dict einer Figur (FIGUREN: pedestrian.net_spawn_params); {} = nicht nachbaubar (gezählt)
func _ped_params(p, id: int) -> Dictionary:
	if p == null or not is_instance_valid(p) or not p.has_method("net_spawn_params"):
		_st["ped_unsupported"] += 1
		return {}
	var d: Variant = p.call("net_spawn_params")
	if not (d is Dictionary) or (d as Dictionary).is_empty():
		_st["ped_unsupported"] += 1
		return {}
	var out: Dictionary = _plain(d)
	out["id"] = id
	if not out.has("dead"):
		out["dead"] = bool(p.is_dead)
	return out


## SPAWN-Dict eines Wagens (WAGEN: traffic.net_spawn_params); {} = nicht nachbaubar (car_unsupported)
func _car_params(car, id: int) -> Dictionary:
	if _traffic == null or not is_instance_valid(_traffic) or not _traffic.has_method("net_spawn_params"):
		_st["car_unsupported"] += 1
		return {}
	var d: Variant = _traffic.call("net_spawn_params", car)
	if not (d is Dictionary) or (d as Dictionary).is_empty():
		_st["car_unsupported"] += 1
		return {}
	var out: Dictionary = _plain(d)
	out["id"] = id
	out["k"] = "car"
	return out


## Nur einfache Werte für die RPCs (allow_object_decoding bleibt aus): Objekte, Callables, Signale und RIDs werden null
## (gezählt: spawn_stripped), Arrays/Dictionaries kopiert (Tiefe ≤ 6)
func _plain(v, depth := 0) -> Variant:
	var t := typeof(v)
	if t == TYPE_OBJECT or t == TYPE_CALLABLE or t == TYPE_SIGNAL or t == TYPE_RID or depth > 6:
		_st["spawn_stripped"] += 1
		return null
	if t == TYPE_DICTIONARY:
		var out := {}
		for k in (v as Dictionary).keys():
			out[k] = _plain(v[k], depth + 1)
		return out
	if t == TYPE_ARRAY:
		var arr: Array = []
		for item in v:
			arr.append(_plain(item, depth + 1))
		return arr
	return v


## SPAWN-Dicts in Häppchen ≤ SPAWN_CHUNK; player 0 = alle Mitspieler mit Startpaket
func _send_spawns(player: int, spawns: Array) -> void:
	if spawns.is_empty() or _net == null or not is_instance_valid(_net):
		return
	var targets: Array = []
	if player != 0:
		targets.append(player)
	else:
		for p in _peers.keys():
			if (_peers[p] as PeerState).ready:
				targets.append(int(p))
	for t in targets:
		var i := 0
		while i < spawns.size():
			_net.call("send_spawn", t, spawns.slice(i, i + SPAWN_CHUNK))
			i += SPAWN_CHUNK
		_st["spawns_sent"] += spawns.size()


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): OBJ-Abschnitt, MANIFEST-Erweiterung, Startpaket, NEED (VERTRAG mp3b 3.3–3.4, 4)
# ==============================================================================

## Einmal je Takt: Zeilen aller OBJ-Module sammeln und quantisieren (für alle Mitspieler gleich). Ungültige Zeilen gezählt.
func _collect_objs() -> void:
	var t0 := Time.get_ticks_usec()
	_on = 0
	_body_set.clear()
	var rows := _rows
	rows.clear()
	for m in _obj_mods:
		if m != null and is_instance_valid(m):
			m.call("net_rows", rows)
	if _loose_src != null and is_instance_valid(_loose_src):
		_loose_src.call("net_loose_rows", rows)
	if _body_src != null and is_instance_valid(_body_src):
		var bodies: Variant = _body_src.call("net_bodies")
		if bodies is Array:
			for b in bodies:
				if not (b is Node3D) or not is_instance_valid(b):
					continue
				var bid := int(_node_ids.get((b as Object).get_instance_id(), 0))
				if bid == 0 and (b as Node).has_meta("net_id"):
					bid = int((b as Node).get_meta("net_id"))
				if bid == 0:
					_st["obj_body_unknown"] += 1
					continue
				_body_set[bid] = true
				rows.append([NetSnapshot.O_BODY, bid, (b as Node3D).global_transform, _empty_pl])
	var n := rows.size()
	_st["obj_rows_last"] = n
	if n == 0:
		_note_obj_us(t0)
		return
	if _osz.size() < n:
		_osz.resize(n + 16)
		_oxz.resize((n + 16) * 2)
		_oq.resize((n + 16) * O_Q)
		_opl.resize(n + 16)
	for row in rows:
		if not (row is Array) or (row as Array).size() < 4 or typeof(row[0]) != TYPE_INT or typeof(row[1]) != TYPE_INT \
				or typeof(row[2]) != TYPE_TRANSFORM3D:
			_st["obj_bad_rows"] += 1
			continue
		var kind := int(row[0])
		var id := int(row[1])
		if kind <= 0 or kind >= OBJ_MARGIN.size() or id == 0:
			_st["obj_bad_rows"] += 1
			continue
		var xf: Transform3D = row[2]
		var pl: PackedByteArray = row[3] if typeof(row[3]) == TYPE_PACKED_BYTE_ARRAY else _empty_pl
		if pl.size() > NetSnapshot.OBJ_PAYLOAD_MAX:
			pl = pl.slice(0, NetSnapshot.OBJ_PAYLOAD_MAX)
		var o := xf.origin
		var qx := clampi(roundi(o.x * INV_XZ), -32768, 32767)
		var qy := clampi(roundi(o.y * INV_Y), -32768, 32767)
		var qz := clampi(roundi(o.z * INV_XZ), -32768, 32767)
		var r := NetSnapshot.q_quat(xf.basis.get_rotation_quaternion())
		var sig := ((qx & 0xFFFF) | ((qz & 0xFFFF) << 16) | ((qy & 0xFFFF) << 32) | ((r.x & 0xFFFF) << 48)) \
				^ (((r.y & 0xFFFF) | ((r.z & 0xFFFF) << 16)) << 7) ^ (hash(pl) << 23)
		var k := _on * O_Q
		_oq[k] = kind
		_oq[k + 1] = id
		_oq[k + 2] = qx
		_oq[k + 3] = qy
		_oq[k + 4] = qz
		_oq[k + 5] = r.x
		_oq[k + 6] = r.y
		_oq[k + 7] = r.z
		_oq[k + 8] = sig
		_oxz[_on * 2] = o.x
		_oxz[_on * 2 + 1] = o.z
		_osz[_on] = NetSnapshot.OBJ_HEAD + pl.size()
		_opl[_on] = pl
		if NetIds.is_runtime(id) and (kind == NetSnapshot.O_DRONE or kind == NetSnapshot.O_SPIDER) and not _obj_kind.has(id):
			_obj_kind[id] = kind
		_on += 1
	_note_obj_us(t0)


func _note_obj_us(t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	_st["us_obj_total"] += us
	_st["us_obj_max"] = maxi(int(_st["us_obj_max"]), us)


## OBJ für einen Mitspieler: Interesse je Art (Rand OBJ_MARGIN, waagerecht ≤ VIEW_MAX + Rand), Eimer wie Stufe 2 (ausgehungert,
## geändert im Ausschnitt, geändert im Rand, Ruhe fällig), Budget OBJ_BUDGET → _sel_o/_sel_osz
func _select_objs(pp: PeerState, v) -> void:
	_sel_o.clear()
	_sel_osz.clear()
	if _on == 0 or v == null:
		return
	var e: PackedFloat32Array = v.edges
	if e.size() < 12:
		return
	for b in 4:
		(_bkt_o[b] as Array).clear()
	var pv: Vector3 = v.pivot
	var tick := _tick
	var osig: Dictionary = pp.osig
	var ost: Dictionary = pp.ostarved
	for i in _on:
		var k := i * O_Q
		var kind := _oq[k]
		var id := _oq[k + 1]
		var margin: float = OBJ_MARGIN[kind]
		var x := _oxz[i * 2]
		var z := _oxz[i * 2 + 1]
		var dx := x - pv.x
		var dz := z - pv.z
		var maxr := VIEW_MAX + margin
		if dx * dx + dz * dz > maxr * maxr:
			continue
		var d := maxf(maxf(e[0] * x + e[1] * z - e[2], e[3] * x + e[4] * z - e[5]),
			maxf(e[6] * x + e[7] * z - e[8], e[9] * x + e[10] * z - e[11]))
		if d > margin:
			continue
		var key := id | (kind << 32)
		if ost.has(key):
			(_bkt_o[0] as Array).append(i)
		elif osig.get(key, null) != _oq[k + 8]:
			(_bkt_o[1 if d <= 0.0 else 2] as Array).append(i)
		elif (id + tick) % REST_EVERY == 0:
			(_bkt_o[3] as Array).append(i)
	var avail := OBJ_BUDGET
	var starved := {}
	for b in 4:
		for idx in _bkt_o[b]:
			var size: int = _osz[idx]
			if avail >= size:
				avail -= size
				_sel_o.append(idx)
				_sel_osz.append(size)
			else:
				var k2: int = idx * O_Q
				starved[_oq[k2 + 1] | (_oq[k2] << 32)] = true
	pp.ostarved = starved
	_st["obj_starved"] += starved.size()


## MANIFEST-Erweiterung (VERTRAG mp3b 4): Schlüssel der Module (props pdst, destruction bdmg/sdst, power_grid pwr), wrk selbst,
## obj = lebende Drohnen/Spinnen. Vorhandene Schlüssel (ped/dead/car/bld/str) bleiben unangetastet. Nur einfache Typen.
func _manifest_3b(man: Dictionary) -> void:
	var mods := _modules_3b(_main) if _main != null and is_instance_valid(_main) else {}
	var combat: Object = mods.get("combat")
	var destruction: Object = combat.get("destruction") as Object if combat != null else null
	var props: Object = destruction.get("props") as Object if destruction != null else null
	for src in [props, destruction, mods.get("power_grid")]:
		var o: Object = src
		if o == null or not is_instance_valid(o) or not o.has_method("net_manifest"):
			continue
		var part: Variant = o.call("net_manifest")
		if not (part is Dictionary):
			continue
		for k in (part as Dictionary).keys():
			if not man.has(k):
				man[k] = _plain((part as Dictionary)[k])
	# Wracks: Knotenname + Lage + Gier (Aufbau-Namen sind auf beiden Rechnern gleich)
	var wrk: Array = []
	if _traffic != null and is_instance_valid(_traffic):
		var list: Variant = _traffic.get("wrecks")
		if list is Array:
			for node in list:
				if node is Node3D and is_instance_valid(node) and not (node as Node).is_queued_for_deletion():
					var n3 := node as Node3D
					var gp := n3.global_position
					# Test-Trupp Multiplayer Stufe 3b (2026-11-18): Name + "#" + Wagen-ID (Meta net_id des Wracks) – Wagennamen sind nur
					# "Car_" + Modell und nicht eindeutig, der Mitspieler sucht zuerst über die ID
					var wid: int = int(n3.get_meta(&"net_id")) if n3.has_meta(&"net_id") else 0
					wrk.append_array([str(n3.name) + "#" + str(wid), gp.x, gp.y, gp.z, n3.global_rotation.y])
	man["wrk"] = wrk
	_st["wrk_sent"] = wrk.size() / 5
	var obj := {}
	for pair in [["drone", mods.get("police_drones")], ["spider", mods.get("spiders")]]:
		var o: Object = pair[1]
		if o != null and is_instance_valid(o) and o.has_method("net_alive_ids"):
			var ids: Variant = o.call("net_alive_ids")
			if ids is Array:
				var clean: Array = []
				for v in ids:
					if typeof(v) == TYPE_INT:
						clean.append(int(v))
				obj[pair[0]] = clean
	man["obj"] = obj


## Startpaket (VERTRAG mp3b 4): Module mit net_snapshot_start rufen ihre Haken für alles Laufende. Ohne diese Funktion schickt
## FORMAT für Drohnen/Spinnen mit Spiel-ID selbst *_SPAWN. Der Bus ist ab hier aktiv (sonst kehrten die Haken im ersten Takt
## zurück); gesendet wird im selben Takt nach dem MANIFEST (Kanal 0, Reihenfolge bleibt).
## MP-PRÜFUNG (2026-11-30): alles, was die Haken hier aufnehmen, geht NUR an den neuen Spieler (event_host.only_player) – vorher
## bekamen alle bereiten Mitspieler die M_STATE-Ereignisse (mehrere Beitretende: N-fach; später Beitritt: die schon Spielenden
## hörten Ablege-Töne erneut, Draht wurde neu gebaut).
func _start_package(player: int) -> void:
	if _ev == null or not is_instance_valid(_ev):
		return
	_ev.set("active", true)
	_ev.set("only_player", player)
	_start_package_hooks()
	_ev.set("only_player", 0)


func _start_package_hooks() -> void:
	for m in _start_mods:
		if m != null and is_instance_valid(m):
			m.call("net_snapshot_start")
	var mods := _modules_3b(_main) if _main != null and is_instance_valid(_main) else {}
	for pair in [["police_drones", NetSnapshot.O_DRONE], ["spiders", NetSnapshot.O_SPIDER]]:
		var o: Object = mods.get(pair[0])
		if o == null or not is_instance_valid(o) or o.has_method("net_snapshot_start") or not o.has_method("net_alive_ids"):
			continue
		var ids: Variant = o.call("net_alive_ids")
		if not (ids is Array):
			continue
		for v in ids:
			if typeof(v) == TYPE_INT and NetIds.is_runtime(int(v)):
				_obj_kind[int(v)] = pair[1]
				_need_spawn_obj(int(v), int(pair[1]))


## *_SPAWN für eine Drohne/Spinne mit Spiel-ID (NEED bzw. Startpaket ohne net_snapshot_start) über die Haken
func _need_spawn_obj(id: int, kind: int) -> void:
	if _ev == null or not is_instance_valid(_ev):
		return
	var o := NetIds.find(id)
	if o == null:
		return
	_st["obj_needs"] += 1
	if kind == NetSnapshot.O_DRONE:
		var node: Variant = o.get("node")
		if not (node is Node3D) or not is_instance_valid(node):
			return
		var yw: Variant = o.get("yaw")
		var crew: Variant = o.get("crew")
		_ev.call("drone_spawn", o, (node as Node3D).global_position, float(yw) if yw != null else 0.0,
				int(crew) if crew != null else 0, 0)
	elif kind == NetSnapshot.O_SPIDER:
		var p: Variant = o.get("pos")
		var yw: Variant = o.get("yaw")
		var team := SPIDER_TEAMS.find(str(o.get("team")))
		_ev.call("spider_spawn", o, p if p is Vector3 else Vector3.ZERO, float(yw) if yw != null else 0.0, maxi(team, 0))


# ==============================================================================
#  Multiplayer Stufe 4 (2026-11-18): VERSUS-NEBEL (VERTRAG mp4 4.2)
# ==============================================================================

## Nebel-Quelle setzen (match_versus.setup; null = kein Filter). Der Ereignisbus bekommt dasselbe Objekt.
func set_fog(src) -> void:
	fog = src if is_instance_valid(src) else null
	if _ev != null and is_instance_valid(_ev):
		_ev.set("fog", fog)


## Nebel-Quelle aus main.net_match (MatchVersus, nur VERSUS) – falls setup sie nicht selbst gesetzt hat
func _find_fog() -> void:
	var m: Variant = _main.get("net_match") if _main != null and is_instance_valid(_main) else null
	if is_instance_valid(m) and (m as Object).has_method("fog_hidden"):
		set_fog(m)


## Indizes der Agenten in _aq, die player sehen darf → _asel; Rückgabe = Anzahl. Verborgene zählt fog_dropped.
func _fog_select(fg, player: int) -> int:
	if _asel.size() < _an:
		_asel.resize(_an + 8)
	var n := 0
	var dropped := 0
	for i in _an:
		if bool(fg.fog_hidden(player, _aq[i * A_Q])):
			dropped += 1
			continue
		_asel[n] = i
		n += 1
	_st["fog_dropped"] += dropped
	_st["fog_dropped_last"] = dropped
	return n


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): Gefolge im Nebel, veh verborgener Agenten (VERTRAG e1 5)
# ==============================================================================

## Verborgene IDs (Agenten UND Gefolge) des Spielers aus MatchVersus.hidden_ids – NUR LESEN; ohne die Funktion leer
func _fog_ids_of(player: int) -> Dictionary:
	if fog == null or not is_instance_valid(fog) or not (fog as Object).has_method("hidden_ids"):
		return _NO_IDS
	var h: Variant = (fog as Object).call("hidden_ids", player)
	return h if h is Dictionary else _NO_IDS


## AGENT-STATE für player: ist ihm der Agent verborgen und sitzt er in einem Wagen, geht veh = 0 (Kopie; sonst das Dict selbst)
## MP-PRÜFUNG (2026-11-30): ein Verborgener friert auch Waffe/Ziehen/Haltung (w/d/st) auf dem zuletzt an player geschickten Stand ein –
## sonst sah der Gegner Waffenwechsel unsichtbarer Agenten (beim Aufdecken geht der echte Stand als Änderung hinaus)
func _fog_state(d: Dictionary, player: int) -> Dictionary:
	var id := int(d.get("id", 0))
	if not bool(fog.fog_hidden(player, id)):
		return d
	var m := d.duplicate()
	if int(d.get("veh", 0)) != 0:
		m["veh"] = 0
		_st["fog_veh_masked"] += 1
	var seen: Variant = (_state_fog.get(player, {}) as Dictionary).get(id)
	if seen is Dictionary:
		for key in ["w", "d", "st"]:
			if (seen as Dictionary).has(key):
				m[key] = (seen as Dictionary)[key]
	return m


## 4 Hz mit fog: AGENT-STATE einmal berechnen, je Mitspieler maskiert vergleichen (_state_fog) und nur sein Geändertes senden
func _check_states_fog() -> void:
	var states: Array = []
	for a in Squads.all_agents():
		if a == null or not is_instance_valid(a) or not a.has_method("net_agent_state"):
			continue
		var id: int = a.net_id
		if id == 0:
			continue
		var d: Dictionary = a.call("net_agent_state")
		d["id"] = id
		_state_last[id] = d
		states.append(d)
	for p in _peers.keys():
		var pp: PeerState = _peers[p]
		if not pp.ready:
			continue
		var last: Dictionary = _state_fog.get(pp.player, {})
		_state_fog[pp.player] = last
		var changed: Array = []
		for d in states:
			var m := _fog_state(d, pp.player)
			var id := int(m["id"])
			if last.get(id, null) != m:
				last[id] = m
				changed.append(m)
		if not changed.is_empty():
			_net.call("send_state", pp.player, changed)
			_st["states_sent"] += changed.size()


## Startpaket mit fog: dieselbe Maske, gemerkt als „an ihn geschickt“
func _fog_states_start(player: int, states: Array) -> Array:
	var last: Dictionary = {}
	_state_fog[player] = last
	var out: Array = []
	for d in states:
		var m := _fog_state(d, player)
		last[int(m["id"])] = m
		out.append(m)
	return out
