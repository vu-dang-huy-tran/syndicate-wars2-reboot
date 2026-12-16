extends Node
## replication_client.gd – ABGLEICH, SEITE DES MITSPIELERS (Multiplayer Stufe 2, 2026-11-18). Knoten „ReplicationClient“
## unter main, nur im Mehrspieler beim Mitspieler (main lädt das Skript mit load(), nie preload). Vertrag: scratchpad
## mp2/VERTRAG.md (3.3 Glättung, 4 Abläufe, 6.3).
## Ab GO rechnet der Mitspieler nichts Bewegliches mehr selbst: Figuren und Wagen sind PUPPEN (walker.set_puppet,
## traffic.set_puppet_mode – CLIENT-WELT schaltet sie um), dieser Knoten setzt sie je Bild nach den Schnappschüssen des Hosts.
## - Uhr: Jeder Schnappschuss trägt host_ms. Versatz = kleinster (lokal − host) der letzten 2 s; dargestellt wird die Host-Zeit
##   rt = jetzt − Versatz − INTERP_MS (100 ms Puffer), zwischen zwei Proben interpoliert (keine Vorhersage). Jenseits der
##   neuesten Probe höchstens EXTRAP_MAX_MS mit dem letzten Tempo weiter, dann halten.
## - Spur je ID: die letzten 3 Proben. Lücke > 110 ms (Ruhe-Takt): vorher eine Halte-Probe (alter Zustand bei host_ms − 50),
##   sonst schliche der Start einer Bewegung über die ganze Lücke. Sprung > 4 m (Figur) / 15 m (Wagen): keine Interpolation.
## - Veraltet (STALE_MS ohne Probe): Figur steht still (settle_pose einmal), Wagen über traffic.puppet_step.
## - Zuverlässiges: SPAWN → crowd.spawn_puppet / traffic.spawn_puppet_car, DESPAWN → crowd.remove_person /
##   traffic.remove_puppet_car, AGENT-STATE → agent.puppet_agent_state + traffic.puppet_occupants, MANIFEST → eigene
##   Aufbau-ID-Figuren/-Wagen, die der Host nicht hat, weg; fehlende anfordern (NEED).
## - Unbekannte IDs im Schnappschuss: zählen, nach 1 s NEED (dieselbe ID frühestens nach 3 s wieder).
## - Sicht: VIEW (Pivot, Zoom, Gier, Bodenecken) an den Host, 5 Hz bei Änderung, sonst 1 Hz.
## - Wächter (2 Hz): Figuren/Wagen mit lokaler Spiel-ID (NetIds.CLIENT_LOCAL_BIT) oder ID 0 sind nach GO entstanden (eine
##   vergessene Quelle) → weg, gezählt, EINE [NET]-Zeile je Knotenname.
## Fremde Funktionen (puppet_*, spawn_puppet, set_puppet …) nur dynamisch; Flags sind undurchsichtige Zahlen außer NET_F_DEAD
## (Spiegel, MANIFEST "dead"). Kein print je Bild, keine Zufallszahl, Dictionaries nur mit int-Schlüsseln.
## Multiplayer Stufe 3 (2026-11-18), Vertrag scratchpad mp3/VERTRAG.md 7/9.1: Kind „NetEventsClient“ (event_client.gd, per load)
## spielt die Gefechts-Ereignisse des Hosts (on_events); setup stellt combat/gore/destruction/props auf net_puppet (keine
## Schadenslogik mehr hier). HAUS: Fußfigur-Puppen mit NET_F_INSIDE meldet die Flanke bei interiors.watch_extra an (Flanke aus,
## DESPAWN, Spur vergessen → unwatch) – der eigene Etagenschnitt zeigt/versteckt sie dann wie beim Host. Geisterregel: Spur mit
## INSIDE veraltet → sofort aus, sobald sie im eigenen Ausschnitt steht. MANIFEST "bld"/"str" gegen destruction.net_counts.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.5, 4, 6.1: OBJ-Spuren (Drohne, Spinne, Turm, Shuttle,
## Loch, loser Körper, mitgerissener Wagen/Wrack) wie Figuren geglättet (Lage lerp, Drehung slerp, Nutzlast der neueren Probe ab
## f ≥ 0,5) → module.puppet_pose bzw. props.puppet_loose bzw. Knoten selbst (BODY). Danach je Bild puppet_step der Sondersysteme
## (interiors.net_step). Wrack-Knoten aus DESPAWN w:true (id → Knoten) für BODY. MANIFEST pdst/bdmg/sdst/wrk/pwr/obj QUIET.
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 4.3/6/9.1: VERSUS-Nebel – Agenten mit Meta net_fog sind
## weder STALE noch bekommen sie eine Pose (der Host schickt sie nicht); jede Probe im Nebel und die erste danach setzt hart
## (Teleportregel). net_fog(id, on) (match_versus): verdecken sofort, aufdecken erst mit einer frischen Probe (sonst stünde der
## Agent einen Augenblick an der alten Stelle) bzw. nach FOG_REVEAL_WAIT_MS; ein Toter wird sofort aufgedeckt. setup schaltet
## weapon_drops.set_puppet_mode(true) (liegende Stücke nur noch vom Host).
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 5: Gefolge steht jetzt auch im Nebel (v_fog trägt seine IDs) –
## PED-Spuren mit Meta net_fog wie K_AGENT: kein STALE, keine Statue in der letzten Pose, Aufdecken erst mit frischer Probe. Erst ab dem
## ersten net_fog auf eine Figur (_fog_peds); Koop: ein Feld-Test je PED-Spur und Bild.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 7.3: G2 – EIGENE Agenten (Besitzer = net.local_player) mit dem
## kürzeren Puffer INTERP_OWN_MS (70 ms *Startwert*: ein Host-Takt 50 ms + 20 ms Zittern), Extrapolation und alles andere gleich; Stats
## own_frames (Spur-Bilder eigener Agenten) und own_extrap (davon hinter der neuesten Probe mit Tempo extrapoliert). G1 – nudge(agents,
## goal, run) aus main._click_feedback: Blick zum Ziel und Lauf-/Renntempo an puppet_pose, bis NUDGE_MS oder bis eine frische Probe
## ≥ 0,3 m Bewegung zeigt; die LAGE bleibt die Host-Lage (Interpolation). Stats nudges, nudge_first_ms (Klick → erste Drehung),
## move_03_ms (Klick → 0,3 m sichtbare Bewegung). G9 – last_packet_ms (ticks ms des letzten Schnappschusses) für net_hud.

const NetIds = preload("res://scripts/net/net_ids.gd")
const NetSnapshot = preload("res://scripts/net/net_snapshot.gd")
const Views = preload("res://scripts/net/views.gd")
const Squads = preload("res://scripts/net/squads.gd")   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Besitzer einer Agenten-Spur

const INTERP_MS := 100
# --- PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 7.3 ---
const INTERP_OWN_MS := 70           # G2: Puffer eigener Agenten (*Startwert*; 50 nur bei < 20 % own_extrap im Test)
const NUDGE_MS := 300               # G1: so lange Blick + Gangbild nach dem Klick (oder bis der Host sichtbar bewegt)
const NUDGE_MOVE := 0.3             # ... frische Probe bzw. dargestellte Lage so weit vom Klickpunkt-Stand = Bewegung (m)
const NUDGE_NEAR := 0.3             # näher am Ziel: kein Anstoß
const NUDGE_WATCH_MS := 3000        # Messung move_03_ms höchstens so lange offen
const NUDGE_RUN := 6.0              # Rückfall-Tempi (Spiegel von Config.AGENT_SPEED und agent.WALK_SPEED)
const NUDGE_WALK := 3.0
const OFFSET_WINDOW_MS := 2000      # Versatz = Minimum über so lange
const HOLD_GAP_MS := 110            # Lücke, ab der eine Halte-Probe eingefügt wird
const HOLD_BACK_MS := 50            # ... so lange vor der neuen Probe
const TELEPORT_WALKER := 4.0
const TELEPORT_CAR := 15.0
const EXTRAP_MAX_MS := 150
const STALE_MS := 1500
const NEED_AFTER_MS := 1000
const NEED_REPEAT_MS := 3000
const NEED_EVERY_MS := 500
const NEED_MAX := 64
const UNKNOWN_FORGET_MS := 5000     # unbekannte ID so lange nicht mehr gesehen → vergessen
const VIEW_FAST_MS := 200           # VIEW höchstens 5 Hz ...
const VIEW_SLOW_MS := 1000          # ... und ohne Änderung 1 Hz
const VIEW_MOVE := 1.0              # Änderung: Pivot > 1 m, Zoom > 5 %, Gier > 2°
const VIEW_ZOOM := 0.05
const VIEW_TURN := 0.0349066
const HOUSE_MS := 500               # Wachliste, Animationstakt, Wächter, NEED (2 Hz)
const TRACK_FORGET_MS := 10000      # Spuren ohne Probe so lange → weg
const ANIM_NEAR := 4.0              # Animationstakt 1 im lokalen Ausschnitt + so viel, sonst ANIM_FAR_STRIDE
const ANIM_FAR_STRIDE := 4
## GEISTER (2026-11-18, Abnahme Stufe 2: Passant blieb beim Mitspieler stehen, der beim Host längst ins Haus gegangen war):
## Eine Fußfigur, die so lange keine Probe bekam, obwohl sie tief im EIGENEN Ausschnitt steht (dort schickt der Host jede
## wache Figur mindestens mit dem Ruhe-Takt), gibt es beim Host dort nicht mehr – ausblenden, bei der nächsten Probe zurück.
const GHOST_MS := 3000
const GHOST_INSIDE := 4.0           # so weit innerhalb des Ausschnitts (m)
const NET_F_DEAD := 1               # Spiegel von walker.NET_F_DEAD (VERTRAG 3.1)
const NET_F_DOWN := 2               # Spiegel von walker.NET_F_DOWN
const K_AGENT := 0
const K_PED := 1
const K_CAR := 2
const ACTIVITY_PATH := "res://scripts/world/activity_manager.gd"
# --- Multiplayer Stufe 3 (2026-11-18) ---
const EVENT_CLIENT_PATH := "res://scripts/net/event_client.gd"
const NET_F_INSIDE := 2048          # Spiegel von replication_host.NET_F_INSIDE (Fußfigur im Haus)
const NET_F_SCOPE := 4096           # ZIELFERNROHR (2026-11-25): Spiegel von replication_host.NET_F_SCOPE (Agent schaut durchs Fernrohr)
# --- Multiplayer Stufe 3b (2026-11-18) ---
const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
const TELEPORT_OBJ := 15.0          # Sprung ab hier: keine Interpolation
const OBJ_FIND_MS := 250            # Objekt zur OBJ-Spur höchstens so oft suchen
const LOOSE_SLEEP := 1              # O_LOOSE Nutzlast Byte 0: Bit schläft (VERTRAG 3.3)
const FOG_REVEAL_WAIT_MS := 400     # Multiplayer Stufe 4: Aufdecken wartet höchstens so lange auf die erste frische Probe

## Multiplayer Stufe 3b (2026-11-18): Spur eines OBJ-Eintrags (bis zu drei Proben, aufsteigend nach host_ms)
class OTrack:
	var id := 0
	var kind := 0
	var n := 0
	var t: Array = [0, 0, 0]
	var p: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var r: Array = [Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY]
	var pl: Array = [PackedByteArray(), PackedByteArray(), PackedByteArray()]
	var hold: Array = [false, false, false]
	var rx_ms := 0
	var live := false
	var settled := false
	var wr: WeakRef = null
	var next_find := 0
	var unknown := false

	func push(tt: int, pos: Vector3, rot: Quaternion, payload: PackedByteArray, is_hold: bool) -> void:
		if n == 3:
			for i in 2:
				t[i] = t[i + 1]
				p[i] = p[i + 1]
				r[i] = r[i + 1]
				pl[i] = pl[i + 1]
				hold[i] = hold[i + 1]
			n = 2
		t[n] = tt
		p[n] = pos
		r[n] = rot
		pl[n] = payload
		hold[n] = is_hold
		n += 1

## Spur einer ID: bis zu drei Proben (aufsteigend nach host_ms)
class Track:
	var id := 0
	var kind := 0
	var wr: WeakRef = null
	var n := 0
	var t: Array = [0, 0, 0]
	var p: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var yaw: Array = [0.0, 0.0, 0.0]
	var spd: Array = [0.0, 0.0, 0.0]
	var flags: Array = [0, 0, 0]
	var aim: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var eu: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]   # Wagen: Nicken, Gier, Rollen
	var lift: Array = [0.0, 0.0, 0.0]
	var hold: Array = [false, false, false]
	var rx_ms := 0                  # lokale Zeit der letzten Probe
	var live := false               # in _live (wird dargestellt)
	var settled := false            # Endpose nach der Extrapolation gesetzt – bis zur nächsten Probe keine Pose mehr
	var shown := Vector3.INF        # zuletzt dargestellte Lage (track_pos)
	var hp := -1.0                  # Agent: Lebens-/Ausdaueranteil der neuesten Probe und zuletzt gesetzt
	var st := -1.0
	var hp_set := -2.0
	var st_set := -2.0
	var next_find := 0
	var ghost := false              # von der Geisterregel ausgeblendet (siehe GHOST_MS)
	var inside := false             # Multiplayer Stufe 3: bei interiors.watch_extra angemeldet (NET_F_INSIDE)
	var fog := false                # Multiplayer Stufe 4: Agent im VERSUS-Nebel (Meta net_fog) – kein STALE, Probe hart
	var fog_fresh := false          # ... seit dem Verdecken kam eine Probe (Aufdecken sofort möglich)
	var own := -1                   # PARTEIEN + GEFUEHL (E2): eigener Agent? −1 = noch nicht geprüft (je Bindung neu)

	func push(tt: int, pos: Vector3, yw: float, sp: float, fl: int, am: Vector2, e: Vector3, lf: float, is_hold: bool) -> void:
		if n == 3:
			for i in 2:
				t[i] = t[i + 1]
				p[i] = p[i + 1]
				yaw[i] = yaw[i + 1]
				spd[i] = spd[i + 1]
				flags[i] = flags[i + 1]
				aim[i] = aim[i + 1]
				eu[i] = eu[i + 1]
				lift[i] = lift[i + 1]
				hold[i] = hold[i + 1]
			n = 2
		t[n] = tt
		p[n] = pos
		yaw[n] = yw
		spd[n] = sp
		flags[n] = fl
		aim[n] = am
		eu[n] = e
		lift[n] = lf
		hold[n] = is_hold
		n += 1

var _main: Node = null
var _net: Node = null
var _crowd: Node = null
var _traffic: Node = null
var _activity: Node = null
var _activity_script: Script = null
var _tracks := {}                   # int-ID -> Track
var _live: Array = []               # dargestellte Spuren
var _have_seq := false
var _last_seq := 0
var _offset := 0
var _offset_ok := false
var _off_t: Array = []              # lokale ms der Versatz-Proben
var _off_d: Array = []              # Versatz-Proben (lokal − host)
var _unknown := {}                  # int-ID -> lokale ms des ersten Auftauchens
var _unknown_seen := {}             # int-ID -> lokale ms des letzten Auftauchens
var _need_at := {}                  # int-ID -> lokale ms der letzten Anforderung
var _agent_veh := {}                # Agent-ID -> Wagen-ID (AGENT-STATE "veh")
var _guard_logged := {}             # Knotenname (ohne Ziffern) -> true
var _next_house := 0
var _next_need := 0
var _next_forget := 0
var _ghost_from := 0               # Multiplayer Stufe 3 (2026-11-18): ab hier Geister ohne Spur ausblenden (setup + GHOST_MS)
var _view_next := 0
var _view_last_ms := 0
var _view_pv := Vector3.INF
var _view_z := 0.0
var _view_yw := 0.0
# Multiplayer Stufe 3 (2026-11-18)
var _ev: Node = null                # NetEventsClient (event_client.gd)
var _interiors: Object = null
var _destruction: Object = null
# Multiplayer Stufe 3b (2026-11-18)
var _otracks := {}                  # id | (Art << 32) -> OTrack
var _olive: Array = []
var _omods: Array = []              # Index = NetSnapshot.O_*: Modul (BODY: null)
var _pose_argc := {}                # Art -> Parameterzahl von puppet_pose
var _step_mods: Array = []          # [Objekt, Methode] je Bild nach Figuren/Wagen
var _wreck_nodes := {}              # Wagen-ID -> WeakRef des Wrack-Knotens (DESPAWN w:true, MANIFEST wrk)
var _argc := {}                     # "Ziel:Methode" -> Parameterzahl
var _o_rot := Quaternion.IDENTITY
var _o_pl := PackedByteArray()
var _ps_us := 0
var _ps_frames := 0
# Ergebnis von _sample (wiederverwendet)
var _o_pos := Vector3.ZERO
var _o_yaw := 0.0
var _o_spd := 0.0
var _o_flags := 0
var _o_aim := Vector2.ZERO
var _o_eu := Vector3.ZERO
var _o_lift := 0.0
var _o_vel := Vector3.ZERO
var _st := {"packets_rx": 0, "bytes_rx": 0, "ticks_rx": 0, "bad_packets": 0, "dropped_old": 0, "unknown_ids": 0,
		"needs_sent": 0, "teleports": 0, "extrapolated": 0, "local_spawns_purged": 0, "spawns_rx": 0, "spawn_failed": 0,
		"despawns_rx": 0, "states_rx": 0, "manifest_rx": 0, "manifest_removed": 0, "kind_mismatch": 0, "clashes_logged": 0,
		"views_sent": 0, "frames": 0, "us_total": 0, "us_max": 0, "us_rx_total": 0,
		"obj_rx": 0, "obj_unknown": 0, "obj_teleports": 0, "obj_posed": 0, "us_puppet_step_max": 0, "wrecks_known": 0,
		"wrk_applied": 0, "wrk_missing": 0, "obj_gone_manifest": 0, "pwr_applied": 0, "manifest_3b": 0,
		"fog_frames": 0, "fog_hard_sets": 0, "fog_hides": 0, "fog_reveals": 0, "fog_reveal_waits": 0, "fog_reveal_timeouts": 0,
		"own_frames": 0, "own_extrap": 0, "nudges": 0, "nudge_agents": 0, "nudge_first_ms": -1, "nudge_first_max_ms": -1,
		"move_03_ms": -1, "move_03_max_ms": -1, "move_03_n": 0, "nudge_timeouts": 0}
var _fog_wait := {}                 # Multiplayer Stufe 4: Agent-ID -> ms, Aufdecken wartet auf die erste frische Probe
var _fog_peds := false              # Versus 0.9 (E1): eine Figur (Gefolge) stand schon im Nebel – ab dann PED-Spuren prüfen
## PARTEIEN + GEFUEHL (E2) (2026-11-23): ticks ms des letzten Schnappschusses (0 = noch keiner) – net_hud zeigt ab 1,5 s „CONNECTION UNSTABLE“
var last_packet_ms := 0
var _o_extrap := false              # PARTEIEN + GEFUEHL (E2): _sample hat gerade hinter der neuesten Probe mit Tempo extrapoliert
var _nudge := {}                    # PARTEIEN + GEFUEHL (E2): Agent-ID -> {"t0", "until", "goal", "spd", "p0", "first", "active", "moved"}


func _init() -> void:
	name = "ReplicationClient"
	process_priority = 100


## main ruft es direkt nach add_child, vor net.attach_replicator (VERTRAG 4.1 Schritt 5)
func setup(main: Node, net: Node) -> void:
	_main = main
	_net = net
	_crowd = main.get("crowd") as Node
	_traffic = main.get("traffic") as Node
	_activity = main.get("activity") as Node
	_activity_script = load(ACTIVITY_PATH) as Script
	var now := Time.get_ticks_msec()
	_next_house = now + HOUSE_MS
	_next_need = now + NEED_EVERY_MS
	_next_forget = now + TRACK_FORGET_MS
	_ghost_from = now + GHOST_MS
	_setup_events(main)


## Multiplayer Stufe 3 (2026-11-18): Ereignis-Knoten anlegen, Module auf Darstellung umstellen (net_puppet = true: combat
## führt _explode/_blast/_damage_* nicht mehr aus, destruction/props/gore keine Tötungen, Ketten, Signale – VERTRAG 4)
func _setup_events(main: Node) -> void:
	_interiors = main.get("interiors") as Object
	var combat: Object = main.get("combat") as Object
	_destruction = combat.get("destruction") as Object if combat != null else null
	var gore: Object = combat.get("gore") as Object if combat != null else null
	var props: Object = _destruction.get("props") as Object if _destruction != null else null
	var missing: Array = []
	var targets: Array = [["combat", combat], ["gore", gore], ["destruction", _destruction], ["props", props]]
	var mods := _modules_3b(main, combat)   # Multiplayer Stufe 3b (2026-11-18)
	for key in ["police_drones", "spiders", "dropships", "garbage_trucks", "sentries", "holes", "domes", "bubbles", "razor",
			"remote_bombs", "interiors", "power_grid"]:
		targets.append([key, mods.get(key)])
	for pair in targets:
		var o: Object = pair[1]
		if o != null and is_instance_valid(o) and "net_puppet" in o:
			o.set("net_puppet", true)
		else:
			missing.append(pair[0])
	_setup_objs(mods, props)
	# Multiplayer Stufe 4 (2026-11-18), VERTRAG mp4 6/9.1: liegende Waffen/Koffer nur noch vom Host (DROP_PLACE/DROP_GONE) –
	# set_puppet_mode(true) entfernt die lokalen Fundstücke selbst
	var drops: Object = main.get("weapon_drops") as Object
	if drops != null and is_instance_valid(drops) and drops.has_method("set_puppet_mode"):
		drops.call("set_puppet_mode", true)
	else:
		missing.append("weapon_drops.set_puppet_mode")
	var script: Variant = load(EVENT_CLIENT_PATH) if ResourceLoader.exists(EVENT_CLIENT_PATH) else null
	if script is Script and (script as Script).can_instantiate():
		_ev = (script as Script).new()
		add_child(_ev)
		_ev.call("setup", main, self)
	else:
		missing.append("event_client")
	print("[NET] Ereignisbus Mitspieler: %s" % ("net_puppet überall gesetzt" if missing.is_empty() else "ohne " + ", ".join(missing)))


## Test/Treiber: der Ereignis-Knoten (oder null)
func event_client() -> Node:
	return _ev


# ==============================================================================
#  SCHNITTSTELLE (NetSession, Test)
# ==============================================================================

func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_frame_avg"] = float(_st["us_total"]) / float(maxi(int(_st["frames"]), 1))
	out["tracks"] = _tracks.size()
	out["live"] = _live.size()
	out["offset_ms"] = _offset
	out["unknown_open"] = _unknown.size()
	out["clashes"] = NetIds.clashes()
	# Multiplayer Stufe 3b (2026-11-18)
	out["obj_tracks"] = _otracks.size()
	out["obj_live"] = _olive.size()
	out["us_puppet_step"] = float(_ps_us) / float(maxi(_ps_frames, 1))
	out["step_mods"] = _step_mods.size()
	out["wrecks_known"] = _wreck_nodes.size()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Anteil der extrapolierten Spur-Bilder eigener Agenten (G2: 50 ms nur unter 20 %)
	out["own_extrap_share"] = float(_st["own_extrap"]) / float(maxi(int(_st["own_frames"]), 1))
	out["last_packet_ms"] = last_packet_ms
	out["nudge_open"] = _nudge.size()
	if _ev != null and is_instance_valid(_ev):
		out["ev"] = _ev.call("stats")   # Multiplayer Stufe 3: Ereignisbus (Test)
	return out


## Dargestellte Host-Zeit (host_ms-Skala) dieses Bilds; 0 vor dem ersten Schnappschuss
func render_host_ms() -> int:
	if not _offset_ok:
		return 0
	return Time.get_ticks_msec() - _offset - INTERP_MS


## Multiplayer Stufe 3 (2026-11-18): Ereignis-Bündel (NetSession: Kennbyte 0x45 auf Kanal 2 bzw. RPC _rpc_ev)
func on_events(bytes: PackedByteArray, reliable: bool) -> void:
	if _ev != null and is_instance_valid(_ev):
		_ev.call("on_events", bytes, reliable)


## Zuletzt dargestellte Lage einer ID (INF = keine)
func track_pos(id: int) -> Vector3:
	var tr: Track = _tracks.get(id)
	return tr.shown if tr != null else Vector3.INF


## Schnappschuss-Paket (NetSession: peer_packet vom Host, IN_GAME)
func on_snapshot(bytes: PackedByteArray) -> void:
	var t0 := Time.get_ticks_usec()
	_st["packets_rx"] += 1
	_st["bytes_rx"] += bytes.size()
	var s := NetSnapshot.decode(bytes)
	if s.is_empty():
		_st["bad_packets"] += 1
		return
	var seq: int = s["seq"]
	var host_ms: int = s["host_ms"]
	var now := Time.get_ticks_msec()
	last_packet_ms = now   # PARTEIEN + GEFUEHL (E2) (2026-11-23): G9 – auch ein überholtes Paket zeigt, dass die Verbindung lebt
	if _have_seq:
		var diff := (seq - _last_seq) & 0xFFFF
		if diff >= 0x8000:
			_st["dropped_old"] += 1
			return
		if diff != 0:
			_last_seq = seq
			_st["ticks_rx"] += 1
			_note_offset(now, host_ms)
	else:
		_have_seq = true
		_last_seq = seq
		_st["ticks_rx"] += 1
		_note_offset(now, host_ms)
	var a: PackedFloat64Array = s["agents"]
	var i := 0
	while i < a.size():
		var tr := _ingest(K_AGENT, int(a[i]), host_ms, now, Vector3(a[i + 1], a[i + 2], a[i + 3]), a[i + 4], a[i + 5],
				int(a[i + 6]), Vector2(a[i + 9], a[i + 10]), Vector3.ZERO, 0.0)
		if tr != null:
			tr.hp = a[i + 7]
			tr.st = a[i + 8]
			_scope_meta(tr, int(a[i + 6]))   # ZIELFERNROHR (2026-11-25): Visier-Bit -> Meta sw2_scope (Glanz, combat.is_scoping)
		i += NetSnapshot.A_STRIDE
	var pd: PackedFloat64Array = s["peds"]
	i = 0
	while i < pd.size():
		_ingest(K_PED, int(pd[i]), host_ms, now, Vector3(pd[i + 1], pd[i + 2], pd[i + 3]), pd[i + 4], pd[i + 5], int(pd[i + 6]),
				Vector2(pd[i + 7], pd[i + 8]), Vector3.ZERO, 0.0)
		i += NetSnapshot.P_STRIDE
	var c: PackedFloat64Array = s["cars"]
	i = 0
	while i < c.size():
		_ingest(K_CAR, int(c[i]), host_ms, now, Vector3(c[i + 1], c[i + 2], c[i + 3]), c[i + 4], c[i + 7], int(c[i + 9]),
				Vector2.ZERO, Vector3(c[i + 5], c[i + 4], c[i + 6]), c[i + 8])
		i += NetSnapshot.C_STRIDE
	var objs: Variant = s.get("objs")   # Multiplayer Stufe 3b
	if objs is Array:
		for o in objs:
			_ingest_obj(int(o[0]), int(o[1]), host_ms, now, o[2], o[3], o[4])
	_st["us_rx_total"] += Time.get_ticks_usec() - t0


## SPAWN (Figur oder Wagen)
func on_spawn(list: Array) -> void:
	for raw in list:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var id := int(d.get("id", 0)) if typeof(d.get("id")) == TYPE_INT else 0
		if id == 0 or NetIds.is_client_local(id) or NetIds.kind_of(id) == NetIds.KIND_AGENT:
			continue
		_st["spawns_rx"] += 1
		var is_car := str(d.get("k", "")) == "car"
		var have := NetIds.find(id)
		if have != null and is_instance_valid(have):
			if is_car != (not (have is Node)):
				# Dieselbe ID trägt hier etwas anderes: zählen, die Puppe gewinnt das Register (NetIds.assign zählt clashes)
				_st["clashes_logged"] += 1
				print("[NET] clash id %d (%s)" % [id, str(d.get("k", ""))])
			else:
				# Gleiche ID schon da: nur die Lage übernehmen
				if not is_car and have.has_method("puppet_pose"):
					_ensure_puppet(have, id)
					var p: Vector3 = d["p"] if d.get("p") is Vector3 else (have as Node3D).global_position
					var y := float(d.get("y", (have as Node3D).rotation.y))
					have.call("puppet_pose", p, y, Vector3.ZERO, 0.0, NET_F_DEAD if bool(d.get("dead", false)) else 0,
							Vector2.ZERO)
				_unknown.erase(id)
				continue
		var made: Variant = null
		if is_car:
			if _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("spawn_puppet_car"):
				made = _traffic.call("spawn_puppet_car", d)
		elif _crowd != null and is_instance_valid(_crowd) and _crowd.has_method("spawn_puppet"):
			made = _crowd.call("spawn_puppet", d)
		if made == null:
			_st["spawn_failed"] += 1
		_unknown.erase(id)
		var tr: Track = _tracks.get(id)
		if tr != null:
			tr.wr = null   # neu binden
			tr.next_find = 0


## DESPAWN [{"id", "w"}]
func on_despawn(list: Array) -> void:
	for raw in list:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var id := int(d.get("id", 0)) if typeof(d.get("id")) == TYPE_INT else 0
		if id == 0 or NetIds.kind_of(id) == NetIds.KIND_AGENT:
			continue
		_st["despawns_rx"] += 1
		var tr: Track = _tracks.get(id)
		var obj := NetIds.find(id)
		if tr != null:
			tr.live = false   # fällt beim nächsten Darstellen aus _live
			if tr.inside:
				_set_inside(tr, obj, false)
			_tracks.erase(id)
		_unknown.erase(id)
		if obj == null:
			continue
		NetIds.release(id)
		if obj is Node:
			_remove_figure(obj as Node)
		elif _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("remove_puppet_car"):
			var wreck := bool(d.get("w", false))
			if wreck:
				var wn: Variant = obj.get("node")
				if wn is Node3D and is_instance_valid(wn):
					_wreck_nodes[id] = weakref(wn)   # Multiplayer Stufe 3b: BODY eines Wracks
			_traffic.call("remove_puppet_car", obj, wreck)


## AGENT-STATE [{"id", "w", "d", "st", "veh", "mh"}]
func on_state(list: Array) -> void:
	var touched := {}
	for raw in list:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var id := int(d.get("id", 0)) if typeof(d.get("id")) == TYPE_INT else 0
		var agent: Object = NetIds.find(id) if id != 0 else null
		if agent == null or not agent.has_method("puppet_agent_state"):
			continue
		_st["states_rx"] += 1
		agent.call("puppet_agent_state", d)
		var veh := int(d.get("veh", 0)) if typeof(d.get("veh")) == TYPE_INT else 0
		var old := int(_agent_veh.get(id, 0))
		if veh != old:
			touched[old] = true
			touched[veh] = true
			_agent_veh[id] = veh
	if touched.is_empty() or _traffic == null or not is_instance_valid(_traffic) or not _traffic.has_method("puppet_occupants"):
		return
	for cid in touched.keys():
		if int(cid) == 0:
			continue
		var car := NetIds.find(int(cid))
		if car == null:
			continue
		var agents: Array = []
		for aid in _agent_veh.keys():
			if int(_agent_veh[aid]) == int(cid):
				var a := NetIds.find(int(aid))
				if a != null:
					agents.append(a)
		_traffic.call("puppet_occupants", car, agents)


## MANIFEST {"ped", "dead", "car"}: lebende Aufbau-IDs beim Host
func on_manifest(d: Dictionary) -> void:
	_st["manifest_rx"] += 1
	var now := Time.get_ticks_msec()
	_compare_counts(d)
	var peds := _id_set(d.get("ped", []))
	var cars := _id_set(d.get("car", []))
	var deads := _id_set(d.get("dead", []))
	# Eigene Aufbau-ID-Figuren/-Wagen, die der Host nicht (mehr) hat → weg
	if _crowd != null and is_instance_valid(_crowd):
		var mine: Array = []
		for list in [_crowd.get("pedestrians"), _crowd.get("corpses")]:
			if list is Array:
				mine.append_array(list)
		for p in mine:
			if p == null or not is_instance_valid(p) or (p as Node).is_queued_for_deletion():
				continue
			var id: int = p.net_id
			if id == 0 or NetIds.is_runtime(id) or NetIds.kind_of(id) == NetIds.KIND_AGENT:
				continue
			if peds.has(id):
				# Multiplayer Stufe 3 (2026-11-18), Nacharbeit: hier VOR GO gestorben (die Welt lief bis GO lokal – Spinnen-Laser, Wagen,
				# Sturz), beim Host lebt die Figur → Leiche weg und neu anfordern (NEED → SPAWN lebend an der Host-Lage). Sonst folgte die
				# Leiche als Puppe der lebenden Host-Figur (_net_dead_pose) und blieb liegen, wo der Host sie nicht mehr meldet.
				if bool(p.is_dead) and not deads.has(id):
					NetIds.release(id)
					_remove_figure(p)
					_unknown[id] = now - NEED_AFTER_MS
					_unknown_seen[id] = now
					_st["manifest_revived"] = int(_st.get("manifest_revived", 0)) + 1
				continue
			NetIds.release(id)
			_remove_figure(p)
			_st["manifest_removed"] += 1
	# Test-Trupp Multiplayer Stufe 3b (2026-11-18): Wagen, die beim Host schon Wrack sind (MANIFEST wrk "Name#ID"), hier NICHT
	# entfernen und freigeben – _manifest_3b macht sie gleich zum Wrack (Läufe A/A2/B: erst entfernt, danach wrk_missing)
	var wrk_ids := {}
	var wl: Variant = d.get("wrk", [])
	if wl is Array:
		var wk := 0
		while wk + 4 < (wl as Array).size():
			var wnm := str(wl[wk])
			var wcut := wnm.rfind("#")
			if wcut >= 0:
				wrk_ids[int(wnm.substr(wcut + 1))] = true
			wk += 5
	if _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("remove_puppet_car"):
		var list: Variant = _traffic.get("cars")
		if list is Array:
			for car in (list as Array).duplicate():
				if car == null:
					continue
				var id: int = car.net_id
				if id == 0 or NetIds.is_runtime(id) or cars.has(id) or wrk_ids.has(id):
					continue
				NetIds.release(id)
				_traffic.call("remove_puppet_car", car, false)
				_st["manifest_removed"] += 1
	# Fehlende anfordern (gleich beim nächsten NEED-Durchgang)
	for idset in [peds, cars]:
		for id in (idset as Dictionary).keys():
			if NetIds.find(int(id)) == null and not _unknown.has(id):
				_unknown[id] = now - NEED_AFTER_MS
				_unknown_seen[id] = now
	# Tote
	var dead: Variant = d.get("dead", [])
	if dead is Array:
		for raw in dead:
			if typeof(raw) != TYPE_INT:
				continue
			var w := NetIds.find(int(raw))
			if w is Node3D and w.has_method("puppet_pose"):
				_ensure_puppet(w, int(raw))
				w.call("puppet_pose", (w as Node3D).global_position, (w as Node3D).rotation.y, Vector3.ZERO, 0.0, NET_F_DEAD,
						Vector2.ZERO)
	_manifest_3b(d)   # Multiplayer Stufe 3b (2026-11-18)


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	if _activity != null and is_instance_valid(_activity) and _activity.has_method("puppet_view_step"):
		_activity.call("puppet_view_step")
	if _offset_ok:
		_render(delta, now)
		if not _olive.is_empty():
			_render_objs(now)   # Multiplayer Stufe 3b: nach Figuren/Wagen (Träger stehen dann schon)
	if not _step_mods.is_empty():
		_puppet_steps(delta)
	if now >= _next_house:
		_next_house = now + HOUSE_MS
		_housekeeping(now)
	elif now >= _next_need:
		_next_need = now + NEED_EVERY_MS
		_send_needs(now)
	elif now >= _next_forget:
		_next_forget = now + TRACK_FORGET_MS / 2
		_forget_tracks(now)
	_view_tick(now)
	var us := Time.get_ticks_usec() - t0
	_st["frames"] += 1
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)


func _render(delta: float, now: int) -> void:
	var rt := now - _offset - INTERP_MS
	var rt_own := now - _offset - INTERP_OWN_MS   # PARTEIEN + GEFUEHL (E2) (2026-11-23): G2 – eigene Agenten mit kürzerem Puffer
	var traffic_ok := _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("puppet_pose")
	if not _fog_wait.is_empty():
		_fog_wait_tick(now)   # Multiplayer Stufe 4: Aufdecken ohne frische Probe nach FOG_REVEAL_WAIT_MS
	var i := _live.size() - 1
	while i >= 0:
		var tr: Track = _live[i]
		i -= 1
		if not tr.live:
			_live.remove_at(i + 1)
			continue
		if tr.kind == K_AGENT and tr.wr != null:
			# Multiplayer Stufe 4 (2026-11-18): im VERSUS-Nebel weder STALE noch Pose – der Host schickt ihn nicht, er ist unsichtbar
			var fo: Variant = tr.wr.get_ref()
			if fo != null and is_instance_valid(fo) and (fo as Node).has_meta(&"net_fog"):
				if not tr.fog:
					tr.fog = true
					tr.fog_fresh = false
				_st["fog_frames"] += 1
				continue
		elif _fog_peds and tr.kind == K_PED and tr.wr != null and _ped_in_fog(tr):
			continue   # Versus 0.9 (E1): Gefolge im Nebel wie ein Agent – weder STALE noch Pose
		if now - tr.rx_ms > STALE_MS:
			_go_stale(tr)
			_live.remove_at(i + 1)
			continue
		var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
		if obj == null or not is_instance_valid(obj):
			obj = _bind(tr, now)
			if obj == null:
				continue
		if tr.kind == K_CAR:
			if tr.settled or not traffic_ok:
				continue
			_sample(tr, rt)
			_traffic.call("puppet_pose", obj, _o_pos, _o_eu, _o_spd, _o_lift, _o_flags)
			tr.shown = _o_pos
			continue
		if not tr.settled:
			# PARTEIEN + GEFUEHL (E2) (2026-11-23): eigene Agenten zur Zeit rt_own (G2), Anstoß nach dem Klick (G1, Lage bleibt)
			var own := tr.kind == K_AGENT and _own_of(tr, obj)
			_sample(tr, rt_own if own else rt)
			if own:
				_st["own_frames"] += 1
				if _o_extrap:
					_st["own_extrap"] += 1
				if not _nudge.is_empty() and _nudge.has(tr.id):
					_nudge_pose(tr, now)
			obj.call("puppet_pose", _o_pos, _o_yaw, _o_vel, _o_spd, _o_flags, _o_aim)
			tr.shown = _o_pos
		elif not _nudge.is_empty() and tr.kind == K_AGENT and tr.n > 0 and _nudge.has(tr.id):
			# PARTEIEN + GEFUEHL (E2): Spur ruht (stehender Agent) – der Anstoß braucht trotzdem seine Pose, Lage = zuletzt dargestellt
			_take(tr, tr.n - 1)
			if tr.shown.is_finite():
				_o_pos = tr.shown
			if _nudge_pose(tr, now):
				obj.call("puppet_pose", _o_pos, _o_yaw, _o_vel, _o_spd, _o_flags, _o_aim)
		if tr.kind == K_AGENT and tr.hp >= 0.0 and (absf(tr.hp - tr.hp_set) > 0.002 or absf(tr.st - tr.st_set) > 0.002):
			tr.hp_set = tr.hp
			tr.st_set = tr.st
			if obj.has_method("puppet_vitals"):
				var mh: Variant = obj.get("max_health")
				obj.call("puppet_vitals", tr.hp * (float(mh) if mh != null else 100.0), tr.st)
		obj.call("puppet_step", delta)
	if traffic_ok and _traffic.has_method("puppet_step"):
		_traffic.call("puppet_step", delta)
	if not _nudge.is_empty():
		_nudge_tidy(now)   # PARTEIEN + GEFUEHL (E2) (2026-11-23)


## Darstellung einer Spur zur Host-Zeit rt → _o_* (Lage, Gier, Tempo, Flags, Ziel, Euler, Schweben, vel)
func _sample(tr: Track, rt: int) -> void:
	var n := tr.n
	var last := n - 1
	_o_extrap = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23): own_extrap
	if n == 1 or rt <= int(tr.t[0]):
		var k := 0 if rt <= int(tr.t[0]) else last
		_take(tr, k)
		_o_vel = Vector3.ZERO
		if n == 1 or k == last:
			tr.settled = rt > int(tr.t[last]) + EXTRAP_MAX_MS
		return
	if rt >= int(tr.t[last]):
		# Jenseits der neuesten Probe: mit dem letzten Tempo höchstens EXTRAP_MAX_MS weiter, dann halten
		_take(tr, last)
		var prev := last - 1
		var dt_ms := int(tr.t[last]) - int(tr.t[prev])
		var ahead := mini(rt - int(tr.t[last]), EXTRAP_MAX_MS)
		if dt_ms > 0 and not bool(tr.hold[prev]) and ahead > 0:
			var vel: Vector3 = (tr.p[last] - tr.p[prev]) / (dt_ms / 1000.0)
			if vel.length_squared() > 0.0001:
				_o_pos += vel * (ahead / 1000.0)
				_o_vel = vel
				_st["extrapolated"] += 1
				_o_extrap = true
		tr.settled = rt > int(tr.t[last]) + EXTRAP_MAX_MS
		return
	var b := 1
	while b < last and rt >= int(tr.t[b]):
		b += 1
	var a := b - 1
	var ta := int(tr.t[a])
	var tb := int(tr.t[b])
	var f := clampf(float(rt - ta) / float(maxi(tb - ta, 1)), 0.0, 1.0)
	var pa: Vector3 = tr.p[a]
	var pb: Vector3 = tr.p[b]
	_o_pos = pa.lerp(pb, f)
	_o_yaw = lerp_angle(float(tr.yaw[a]), float(tr.yaw[b]), f)
	_o_spd = lerpf(float(tr.spd[a]), float(tr.spd[b]), f)
	var k := b if f >= 0.5 else a
	_o_flags = int(tr.flags[k])
	_o_aim = tr.aim[k]
	var ea: Vector3 = tr.eu[a]
	var eb: Vector3 = tr.eu[b]
	_o_eu = Vector3(lerp_angle(ea.x, eb.x, f), lerp_angle(ea.y, eb.y, f), lerp_angle(ea.z, eb.z, f))
	_o_lift = lerpf(float(tr.lift[a]), float(tr.lift[b]), f)
	_o_vel = (pb - pa) / (maxi(tb - ta, 1) / 1000.0)
	tr.settled = false


func _take(tr: Track, k: int) -> void:
	_o_pos = tr.p[k]
	_o_yaw = tr.yaw[k]
	_o_spd = tr.spd[k]
	_o_flags = tr.flags[k]
	_o_aim = tr.aim[k]
	_o_eu = tr.eu[k]
	_o_lift = tr.lift[k]
	_o_vel = Vector3.ZERO


## Neue Probe einer ID
func _ingest(kind: int, id: int, host_ms: int, now: int, pos: Vector3, yaw: float, spd: float, flags: int, aim: Vector2,
		eu: Vector3, lift: float) -> Track:
	if id == 0:
		return null
	var tr: Track = _tracks.get(id)
	if tr == null:
		tr = Track.new()
		tr.id = id
		tr.kind = kind
		_tracks[id] = tr
	if tr.fog:
		# Multiplayer Stufe 4 (2026-11-18): Probe im VERSUS-Nebel bzw. die erste danach – hart setzen (Teleportregel)
		tr.n = 0
		tr.fog_fresh = true
		_st["fog_hard_sets"] += 1
	if tr.n > 0:
		var last := tr.n - 1
		var t_last := int(tr.t[last])
		if host_ms <= t_last:
			return tr   # älter oder doppelt
		var jump := TELEPORT_CAR if kind == K_CAR else TELEPORT_WALKER
		if (tr.p[last] as Vector3).distance_to(pos) > jump:
			tr.n = 0
			_st["teleports"] += 1
		elif host_ms - t_last > HOLD_GAP_MS:
			tr.push(host_ms - HOLD_BACK_MS, tr.p[last], tr.yaw[last], tr.spd[last], tr.flags[last], tr.aim[last], tr.eu[last],
					tr.lift[last], true)
	tr.push(host_ms, pos, yaw, spd, flags, aim, eu, lift, false)
	tr.rx_ms = now
	tr.settled = false
	if tr.ghost:
		_unghost(tr)
	if not tr.live:
		tr.live = true
		_live.append(tr)
	if tr.wr == null or tr.wr.get_ref() == null:
		_bind(tr, now)
	if kind != K_CAR and ((tr.fog and (flags & NET_F_DEAD) != 0) or (not _fog_wait.is_empty() and _fog_wait.has(id))):
		_fog_reveal(id, tr)   # Multiplayer Stufe 4: Aufdecken wartete auf diese Probe (bzw. Tote sind immer sichtbar); E1: auch PED
	if kind == K_PED and ((flags & NET_F_INSIDE) != 0) != tr.inside:
		var o: Variant = tr.wr.get_ref() if tr.wr != null else null
		if o != null:
			_set_inside(tr, o, not tr.inside)
	return tr


## Multiplayer Stufe 3 (2026-11-18): Haus-Flanke einer Fußfigur-Puppe → beim eigenen interiors an-/abmelden
func _set_inside(tr: Track, obj, on: bool) -> void:
	tr.inside = on
	if _interiors == null or not is_instance_valid(_interiors) or obj == null or not is_instance_valid(obj) or not (obj is Node3D):
		return
	if on:
		_interiors.call("watch_extra", obj)
		_st["inside_on"] = int(_st.get("inside_on", 0)) + 1
	else:
		_interiors.call("unwatch", obj)
		_st["inside_off"] = int(_st.get("inside_off", 0)) + 1


## ZIELFERNROHR (2026-11-25), Vertrag S/zielfernrohr/VERTRAG.md §6: Visier-Bit der AGENT-Zeile auf den Agenten (Meta sw2_scope), nur bei
## Änderung. Beim Mitspieler pflegt combat die Meta nicht (net_puppet) – so gilt dieselbe Meta auf beiden Rechnern. Die Puppe selbst
## übergeht das Bit (walker._puppet_apply_flags prüft nur seine eigenen). Noch ungebundene Spur: die nächste Zeile setzt es.
func _scope_meta(tr: Track, flags: int) -> void:
	var o: Variant = tr.wr.get_ref() if tr.wr != null else null
	if o == null or not is_instance_valid(o) or not (o is Node):
		return
	var node := o as Node
	var on := (flags & NET_F_SCOPE) != 0
	var was: bool = node.has_meta(&"sw2_scope") and bool(node.get_meta(&"sw2_scope"))
	if was != on:
		node.set_meta(&"sw2_scope", on)


## Objekt zur Spur suchen (höchstens alle 250 ms); unbekannt → für NEED vormerken
func _bind(tr: Track, now: int) -> Variant:
	if now < tr.next_find:
		return null
	tr.next_find = now + 250
	var obj := NetIds.find(tr.id)
	if obj == null or not is_instance_valid(obj) or (obj is Node and (obj as Node).is_queued_for_deletion()):
		if not _unknown.has(tr.id):
			_unknown[tr.id] = now
			_st["unknown_ids"] += 1
		_unknown_seen[tr.id] = now
		return null
	var is_node := obj is Node
	if (tr.kind == K_CAR) == is_node or (is_node and not obj.has_method("puppet_pose")):
		_st["kind_mismatch"] += 1
		return null
	if is_node:
		_ensure_puppet(obj, tr.id)
		if (obj as Node).has_meta("net_ghost") and not tr.ghost:
			(obj as Node).remove_meta("net_ghost")   # Multiplayer Stufe 3 (2026-11-18): Geist ohne Spur (_hide_untracked) – erste Probe
			(obj as Node3D).visible = true
	tr.wr = weakref(obj)
	tr.settled = false
	tr.own = -1   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Besitzer mit der neuen Bindung neu prüfen
	_unknown.erase(tr.id)
	return obj


## Figur, die noch keine Puppe ist (z. B. bei GO „drinnen“ und deshalb in keiner Liste): zur Puppe machen, als Passant
## wieder in crowd.pedestrians (Agenten nie)
func _ensure_puppet(w, id: int) -> void:
	if w.get("puppet") == true:
		return
	if w.has_method("set_puppet"):
		w.call("set_puppet", true)
	if NetIds.kind_of(id) == NetIds.KIND_AGENT or _crowd == null or not is_instance_valid(_crowd):
		return
	var peds: Variant = _crowd.get("pedestrians")
	if peds is Array and not (peds as Array).has(w):
		var ts: Variant = (peds as Array).get_typed_script()
		if ts == null or is_instance_of(w, ts):
			(peds as Array).append(w)


## Veraltet: Figur bleibt in der letzten Pose stehen (ohne Laufbewegung); Wagen regelt traffic.puppet_step
func _go_stale(tr: Track) -> void:
	tr.live = false
	if tr.kind == K_CAR:
		return
	var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
	if obj == null or not is_instance_valid(obj):
		return
	var fl := int(tr.flags[tr.n - 1]) if tr.n > 0 else 0
	if (fl & (NET_F_DEAD | NET_F_DOWN)) == 0 and obj.has_method("puppet_pose"):
		obj.call("puppet_pose", (obj as Node3D).global_position, (obj as Node3D).rotation.y, Vector3.ZERO, 0.0, fl,
				tr.aim[tr.n - 1] if tr.n > 0 else Vector2.ZERO)
		if obj.has_method("settle_pose"):
			obj.call("settle_pose")


# ==============================================================================
#  2 HZ: Wachliste, Animationstakt, Wächter
# ==============================================================================

func _housekeeping(_now: int) -> void:
	var awake: Variant = _crowd.get("awake") if _crowd != null and is_instance_valid(_crowd) else null
	if awake is Array:
		(awake as Array).clear()
	var e := Views.local_edges
	for tr in _live:
		if tr.kind == K_CAR or not tr.live:
			continue
		var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
		if obj == null or not is_instance_valid(obj):
			continue
		if tr.kind == K_PED and awake is Array:
			(awake as Array).append(obj)
		var stride := 1
		if e.size() >= 12:
			var pos: Vector3 = (obj as Node3D).global_position
			var d := maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
				maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))
			if d > ANIM_NEAR:
				stride = ANIM_FAR_STRIDE
		obj.set("anim_stride_self", stride)
	_hide_ghosts(_now, e)
	_guard()


## Geisterregel (siehe GHOST_MS): veraltete Fußfiguren tief im eigenen Ausschnitt ausblenden. Tote/Liegende nie.
func _hide_ghosts(now: int, e: PackedFloat32Array) -> void:
	if e.size() < 12:
		return
	for id in _tracks.keys():
		var tr: Track = _tracks[id]
		if tr.live or tr.ghost or tr.kind != K_PED or tr.n == 0:
			continue
		var fl := int(tr.flags[tr.n - 1])
		# Multiplayer Stufe 3: zuletzt im Haus → schon mit dem Veralten (STALE_MS, tr.live aus) und überall im Ausschnitt
		var was_inside := (fl & NET_F_INSIDE) != 0
		if not was_inside and now - tr.rx_ms < GHOST_MS:
			continue
		if (fl & (NET_F_DEAD | NET_F_DOWN)) != 0:
			continue
		var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
		if obj == null or not is_instance_valid(obj) or not (obj as Node3D).visible:
			continue
		var pos: Vector3 = (obj as Node3D).global_position
		var d := maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
			maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))
		if d > (0.0 if was_inside else -GHOST_INSIDE):
			continue
		(obj as Node3D).visible = false
		(obj as Node).set_meta("net_ghost", true)
		tr.ghost = true
		_st["ghosts_hidden"] = int(_st.get("ghosts_hidden", 0)) + 1
	_hide_untracked(now, e)


## Multiplayer Stufe 3 (2026-11-18), Nacharbeit: Geister OHNE Spur. Bis GO lief die Welt des Mitspielers lokal (Stadtleben, Passanten
## um den EIGENEN Startplatz); bei GO standen dieselben IDs beim Host ganz woanders (gemessen 150–270 m), außerhalb des
## Interessenbereichs. Der Host meldet sie also nie, und die Regel oben (nur veraltete Spuren) griff nie. Hier: Fußfigur ohne eine einzige Probe, GHOST_MS nach Beginn noch tief im eigenen Ausschnitt → ausblenden (Meta
## net_ghost). Ein echter Nachbar des Hosts im Ausschnitt bekommt spätestens im Ruhe-Takt (2 Hz) eine Probe; die erste holt ihn
## zurück (_bind). Tote/Liegende nie.
func _hide_untracked(now: int, e: PackedFloat32Array) -> void:
	if now < _ghost_from or _crowd == null or not is_instance_valid(_crowd):
		return
	var peds: Variant = _crowd.get("pedestrians")
	if not (peds is Array):
		return
	for w in peds:
		if w == null or not is_instance_valid(w) or not (w as Node3D).visible or bool(w.is_dead) or bool(w.is_down):
			continue
		var id: int = w.net_id
		if id == 0 or _tracks.has(id) or (w as Node).has_meta("net_ghost"):
			continue
		var pos: Vector3 = (w as Node3D).global_position
		var d := maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
			maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))
		if d > -GHOST_INSIDE:
			continue
		(w as Node3D).visible = false
		(w as Node).set_meta("net_ghost", true)
		_st["ghosts_untracked"] = int(_st.get("ghosts_untracked", 0)) + 1


func _unghost(tr: Track) -> void:
	tr.ghost = false
	var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
	if obj == null or not is_instance_valid(obj):
		return
	if (obj as Node).has_meta("net_ghost"):
		(obj as Node).remove_meta("net_ghost")
		(obj as Node3D).visible = true


## Wächter: was nach GO lokal entstanden ist (lokale Spiel-ID oder ID 0), fliegt raus
func _guard() -> void:
	if _crowd != null and is_instance_valid(_crowd):
		for list in [_crowd.get("pedestrians"), _crowd.get("corpses")]:
			if not (list is Array):
				continue
			var found: Array = []
			for p in list:
				if p == null or not is_instance_valid(p) or (p as Node).is_queued_for_deletion():
					continue
				var id: int = p.net_id
				if id == 0 or NetIds.is_client_local(id):
					found.append(p)
			for p in found:
				_guard_log(p as Node)
				_remove_figure(p as Node)
				_st["local_spawns_purged"] += 1
	if _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("remove_puppet_car"):
		var cars: Variant = _traffic.get("cars")
		if cars is Array:
			var found: Array = []
			for car in cars:
				if car == null:
					continue
				var id: int = car.net_id
				if NetIds.is_client_local(id):
					found.append(car)
			for car in found:
				var node: Variant = car.get("node")
				if node is Node:
					_guard_log(node as Node)
				_traffic.call("remove_puppet_car", car, false)
				_st["local_spawns_purged"] += 1


func _guard_log(n: Node) -> void:
	var key := String(n.name).lstrip("@").rstrip("0123456789@_")
	if _guard_logged.has(key):
		return
	_guard_logged[key] = true
	print("[NET] local spawn purged: %s (%s)" % [key, n.get_parent().name if n.get_parent() != null else "-"])


## Figur entfernen wie crowd.remove_person (Leichenliste zuerst – remove_person räumt nur pedestrians/awake)
func _remove_figure(n: Node) -> void:
	if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
		return
	if _crowd != null and is_instance_valid(_crowd):
		var corpses: Variant = _crowd.get("corpses")
		if corpses is Array:
			(corpses as Array).erase(n)
		var peds: Variant = _crowd.get("pedestrians")
		var ts: Variant = (peds as Array).get_typed_script() if peds is Array else null
		if _crowd.has_method("remove_person") and (ts == null or is_instance_of(n, ts)):
			_crowd.call("remove_person", n)
		if not n.is_queued_for_deletion():
			# remove_person lässt Gefolgsleute stehen – eine Puppe gehört aber dem Host
			if peds is Array:
				(peds as Array).erase(n)
			var awake: Variant = _crowd.get("awake")
			if awake is Array:
				(awake as Array).erase(n)
			n.queue_free()
	else:
		n.queue_free()


# ==============================================================================
#  NEED, VIEW, Aufräumen
# ==============================================================================

func _send_needs(now: int) -> void:
	if _unknown.is_empty() or _net == null or not is_instance_valid(_net):
		return
	var ids: Array = []
	for id in _unknown.keys():
		if NetIds.find(int(id)) != null:
			_unknown.erase(id)
			_unknown_seen.erase(id)
			continue
		if now - int(_unknown_seen.get(id, now)) > UNKNOWN_FORGET_MS:
			_unknown.erase(id)
			_unknown_seen.erase(id)
			continue
		if now - int(_unknown[id]) < NEED_AFTER_MS or now - int(_need_at.get(id, -100000)) < NEED_REPEAT_MS:
			continue
		if ids.size() >= NEED_MAX:
			break
		ids.append(int(id))
		_need_at[id] = now
	if not ids.is_empty():
		_net.call("send_need", ids)
		_st["needs_sent"] += ids.size()


func _forget_tracks(now: int) -> void:
	for id in _tracks.keys():
		var tr: Track = _tracks[id]
		if not tr.live and now - tr.rx_ms > TRACK_FORGET_MS:
			if tr.inside:
				_set_inside(tr, tr.wr.get_ref() if tr.wr != null else null, false)
			_tracks.erase(id)
	for id in _need_at.keys():
		if now - int(_need_at[id]) > TRACK_FORGET_MS:
			_need_at.erase(id)
	# MP-PRÜFUNG (2026-11-30): _unknown_seen wuchs ohne Ende – _ingest_obj/_bind_obj schreiben dort auch IDs, die nie (mehr) in
	# _unknown stehen (Objekt-Spuren unbekannter Nicht-Laufzeit-Objekte), gelöscht wurde nur in _send_needs für _unknown-IDs.
	# Einträge ohne _unknown-Eintrag, die länger als UNKNOWN_FORGET_MS nicht mehr aufgetaucht sind, hier vergessen.
	for id in _unknown_seen.keys():
		if not _unknown.has(id) and now - int(_unknown_seen[id]) > UNKNOWN_FORGET_MS:
			_unknown_seen.erase(id)
	for key in _otracks.keys():   # Multiplayer Stufe 3b
		var ot: OTrack = _otracks[key]
		if not ot.live and now - ot.rx_ms > TRACK_FORGET_MS:
			_otracks.erase(key)
	for id in _wreck_nodes.keys():
		if (_wreck_nodes[id] as WeakRef).get_ref() == null:
			_wreck_nodes.erase(id)


func _view_tick(now: int) -> void:
	if now < _view_next or _main == null or not is_instance_valid(_main) or _net == null or not is_instance_valid(_net):
		return
	_view_next = now + VIEW_FAST_MS
	var rig := _main.get("camera_rig") as Node3D
	if rig == null or not is_instance_valid(rig):
		return
	var pv := rig.position
	var zv: Variant = rig.get("distance")
	var z := float(zv) if zv != null else 0.0
	var yw := rig.rotation.y
	var changed := _view_last_ms == 0 or pv.distance_to(_view_pv) > VIEW_MOVE \
			or absf(z - _view_z) > VIEW_ZOOM * maxf(absf(_view_z), 1.0) or absf(angle_difference(_view_yw, yw)) > VIEW_TURN
	if not changed and now - _view_last_ms < VIEW_SLOW_MS:
		return
	_view_last_ms = now
	_view_pv = pv
	_view_z = z
	_view_yw = yw
	var poly := PackedVector2Array()
	if _activity_script != null:
		var vp: Variant = _activity_script.get("view_poly")
		if vp is PackedVector2Array:
			poly = vp
	var lp: Variant = _net.get("local_player")
	_net.call("send_view", {"p": int(lp) if lp != null else 0, "pv": pv, "z": z, "yw": yw, "poly": poly})
	_st["views_sent"] += 1


# ==============================================================================
#  HILFEN
# ==============================================================================

## Versatz lokal − host: Minimum der letzten OFFSET_WINDOW_MS (eine Probe je Takt)
func _note_offset(now: int, host_ms: int) -> void:
	_off_t.append(now)
	_off_d.append(now - host_ms)
	while not _off_t.is_empty() and now - int(_off_t[0]) > OFFSET_WINDOW_MS:
		_off_t.pop_front()
		_off_d.pop_front()
	var best := int(_off_d[0])
	for d in _off_d:
		best = mini(best, int(d))
	_offset = best
	_offset_ok = true


## Multiplayer Stufe 3 (2026-11-18): MANIFEST "bld"/"str" gegen die eigene Zählung – weicht sie ab, ignoriert event_client
## Haus-/Struktur-Ereignisse (gezählt) und es gibt EINE [NET]-Zeile
func _compare_counts(d: Dictionary) -> void:
	if not d.has("bld") or _destruction == null or not is_instance_valid(_destruction) or not _destruction.has_method("net_counts"):
		return
	var nc: Variant = _destruction.call("net_counts")
	if not (nc is Dictionary):
		return
	var hb := int(d.get("bld", -1)) if typeof(d.get("bld")) == TYPE_INT else -1
	var hs := int(d.get("str", -1)) if typeof(d.get("str")) == TYPE_INT else -1
	var mb := int((nc as Dictionary).get("bld", -2))
	var ms := int((nc as Dictionary).get("str", -2))
	var ok := hb == mb and hs == ms
	if _ev != null and is_instance_valid(_ev):
		_ev.set("bld_ok", ok)
	_st["bld_ok"] = ok
	if not ok:
		print("[NET] Häuser/Strukturen weichen ab: Host %d/%d, hier %d/%d – Haus-Ereignisse aus" % [hb, hs, mb, ms])


func _id_set(raw) -> Dictionary:
	var out := {}
	if raw is Array:
		for v in raw:
			if typeof(v) == TYPE_INT:
				out[int(v)] = true
	return out


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): OBJ-Spuren, puppet_step der Sondersysteme, MANIFEST (VERTRAG mp3b 3.5, 4, 6.1)
# ==============================================================================

## Module nach Namen (fehlende: null)
func _modules_3b(main: Node, combat: Object) -> Dictionary:
	var out := {}
	for key in ["police_drones", "spiders", "dropships", "garbage_trucks", "interiors"]:
		out[key] = main.get(key) as Object
	for key in ["sentries", "holes", "domes", "bubbles", "razor", "remote_bombs"]:
		out[key] = combat.get(key) as Object if combat != null else null
	out["power_grid"] = _power_grid()
	return out


func _power_grid() -> Object:
	if not ResourceLoader.exists(POWER_GRID_PATH):
		return null
	var sc := load(POWER_GRID_PATH) as Script
	if sc == null:
		return null
	for m in sc.get_script_method_list():
		if str((m as Dictionary).get("name", "")) == "instance":
			var g: Variant = sc.call("instance")
			return g as Object if g is Object and is_instance_valid(g) else null
	return null


## OBJ-Ziele je Art und die puppet_step-Liste (nur was die Methode hat)
func _setup_objs(mods: Dictionary, props: Object) -> void:
	_omods.resize(NetSnapshot.O_BODY + 1)
	_omods.fill(null)
	_omods[NetSnapshot.O_DRONE] = mods.get("police_drones")
	_omods[NetSnapshot.O_SPIDER] = mods.get("spiders")
	_omods[NetSnapshot.O_SENTRY] = mods.get("sentries")
	_omods[NetSnapshot.O_SHUTTLE] = mods.get("dropships")
	_omods[NetSnapshot.O_HOLE] = mods.get("holes")
	_omods[NetSnapshot.O_LOOSE] = props
	for key in ["police_drones", "spiders", "dropships", "garbage_trucks", "sentries", "holes", "razor", "remote_bombs"]:
		var o: Object = mods.get(key)
		if o != null and is_instance_valid(o) and o.has_method("puppet_step"):
			_step_mods.append([o, "puppet_step"])
	var itr: Object = mods.get("interiors")
	if itr != null and is_instance_valid(itr) and itr.has_method("net_step"):
		_step_mods.append([itr, "net_step"])


## Neue OBJ-Probe
func _ingest_obj(kind: int, id: int, host_ms: int, now: int, pos: Vector3, rot: Quaternion, payload: PackedByteArray) -> void:
	if id == 0 or kind <= 0 or kind > NetSnapshot.O_BODY:
		return
	_st["obj_rx"] += 1
	var key := id | (kind << 32)
	var tr: OTrack = _otracks.get(key)
	if tr == null:
		tr = OTrack.new()
		tr.id = id
		tr.kind = kind
		_otracks[key] = tr
	if tr.n > 0:
		var last := tr.n - 1
		var t_last := int(tr.t[last])
		if host_ms <= t_last:
			return
		if (tr.p[last] as Vector3).distance_to(pos) > TELEPORT_OBJ:
			tr.n = 0
			_st["obj_teleports"] += 1
		elif host_ms - t_last > HOLD_GAP_MS:
			tr.push(host_ms - HOLD_BACK_MS, tr.p[last], tr.r[last], tr.pl[last], true)
	tr.push(host_ms, pos, rot, payload, false)
	tr.rx_ms = now
	tr.settled = false
	if tr.unknown:
		_unknown_seen[id] = now
	if not tr.live:
		tr.live = true
		_olive.append(tr)


## OBJ-Spuren zur Host-Zeit darstellen (STALE: halten still, das Modul entscheidet das Bild)
func _render_objs(now: int) -> void:
	var rt := now - _offset - INTERP_MS
	var i := _olive.size() - 1
	while i >= 0:
		var tr: OTrack = _olive[i]
		i -= 1
		if not tr.live or now - tr.rx_ms > STALE_MS:
			tr.live = false
			_olive.remove_at(i + 1)
			continue
		if tr.settled:
			continue
		var obj: Variant = tr.wr.get_ref() if tr.wr != null else null
		if obj == null or not is_instance_valid(obj):
			obj = _bind_obj(tr, now)
			if obj == null:
				continue
		_sample_obj(tr, rt)
		var kind := tr.kind
		if kind == NetSnapshot.O_BODY:
			(obj as Node3D).global_transform = Transform3D(Basis(_o_rot), _o_pos)
		elif kind == NetSnapshot.O_LOOSE:
			var mod: Object = _omods[kind]
			if mod != null and is_instance_valid(mod):
				mod.call("puppet_loose", obj, _o_pos, _o_rot, _o_pl.size() > 0 and (_o_pl[0] & LOOSE_SLEEP) != 0)
		else:
			var mod: Object = _omods[kind]
			if mod == null or not is_instance_valid(mod):
				continue
			var argc: int = _pose_argc.get(kind, -2)
			if argc == -2:
				argc = mod.get_method_argument_count("puppet_pose")
				_pose_argc[kind] = argc
			if argc == 2:
				mod.call("puppet_pose", obj, _o_pl)
			elif argc == 3:
				mod.call("puppet_pose", obj, _o_pos, _o_pl)
			else:
				mod.call("puppet_pose", obj, _o_pos, _o_rot, _o_pl)
		_st["obj_posed"] += 1


## Lage lerp, Drehung slerp, Nutzlast der neueren Probe ab f ≥ 0,5; jenseits der neuesten ≤ EXTRAP_MAX_MS weiter, dann halten
func _sample_obj(tr: OTrack, rt: int) -> void:
	var n := tr.n
	var last := n - 1
	if n == 1 or rt <= int(tr.t[0]):
		var k := 0 if rt <= int(tr.t[0]) else last
		_o_pos = tr.p[k]
		_o_rot = tr.r[k]
		_o_pl = tr.pl[k]
		if n == 1 or k == last:
			tr.settled = rt > int(tr.t[last]) + EXTRAP_MAX_MS
		return
	if rt >= int(tr.t[last]):
		_o_pos = tr.p[last]
		_o_rot = tr.r[last]
		_o_pl = tr.pl[last]
		var prev := last - 1
		var dt_ms := int(tr.t[last]) - int(tr.t[prev])
		var ahead := mini(rt - int(tr.t[last]), EXTRAP_MAX_MS)
		if dt_ms > 0 and not bool(tr.hold[prev]) and ahead > 0:
			var vel: Vector3 = (tr.p[last] - tr.p[prev]) / (dt_ms / 1000.0)
			if vel.length_squared() > 0.0001:
				_o_pos += vel * (ahead / 1000.0)
		tr.settled = rt > int(tr.t[last]) + EXTRAP_MAX_MS
		return
	var b := 1
	while b < last and rt >= int(tr.t[b]):
		b += 1
	var a := b - 1
	var ta := int(tr.t[a])
	var tb := int(tr.t[b])
	var f := clampf(float(rt - ta) / float(maxi(tb - ta, 1)), 0.0, 1.0)
	_o_pos = (tr.p[a] as Vector3).lerp(tr.p[b], f)
	_o_rot = (tr.r[a] as Quaternion).slerp(tr.r[b], f)
	_o_pl = tr.pl[b] if f >= 0.5 else tr.pl[a]
	tr.settled = false


## Objekt zur OBJ-Spur (höchstens alle OBJ_FIND_MS): Drohne/Spinne/Turm/Prop über NetIds, Shuttle/Loch über net_find des Moduls,
## BODY = Wagenknoten bzw. Wrack-Knoten. Unbekannt → gezählt; Drohne/Spinne mit Spiel-ID → NEED wie Figuren.
func _bind_obj(tr: OTrack, now: int) -> Variant:
	if now < tr.next_find:
		return null
	tr.next_find = now + OBJ_FIND_MS
	var kind := tr.kind
	var id := tr.id
	var obj: Variant = null
	if kind == NetSnapshot.O_BODY:
		obj = _body_node(id)
	elif kind == NetSnapshot.O_SHUTTLE or kind == NetSnapshot.O_HOLE:
		var mod: Object = _omods[kind]
		if mod != null and is_instance_valid(mod) and mod.has_method("net_find"):
			obj = mod.call("net_find", id)
		if obj == null:
			obj = NetIds.find(id)
	else:
		obj = NetIds.find(id)
	if obj == null or not is_instance_valid(obj) or (obj is Node and (obj as Node).is_queued_for_deletion()):
		if not tr.unknown:
			tr.unknown = true
			_st["obj_unknown"] += 1
			if NetIds.is_runtime(id) and (kind == NetSnapshot.O_DRONE or kind == NetSnapshot.O_SPIDER) and not _unknown.has(id):
				_unknown[id] = now
		_unknown_seen[id] = now
		return null
	tr.unknown = false
	tr.wr = weakref(obj)
	tr.settled = false
	return obj


## BODY-Knoten: lebender Wagen (car.node), sonst Wrack aus der Liste, sonst traffic.wrecks mit Meta net_id (Wrack aus CAR_STATE)
func _body_node(id: int) -> Variant:
	var car := NetIds.find(id)
	if car != null:
		var node: Variant = car.get("node") if not (car is Node3D) else car
		if node is Node3D and is_instance_valid(node):
			return node
	var wr: Variant = _wreck_nodes.get(id)
	if wr is WeakRef:
		var n: Variant = (wr as WeakRef).get_ref()
		if n is Node3D and is_instance_valid(n):
			return n
	if _traffic != null and is_instance_valid(_traffic):
		var list: Variant = _traffic.get("wrecks")
		if list is Array:
			for w in list:
				if w is Node3D and is_instance_valid(w) and (w as Node).has_meta("net_id") and int((w as Node).get_meta("net_id")) == id:
					_wreck_nodes[id] = weakref(w)
					return w
	return null


## Je Bild: puppet_step der Sondersysteme (interiors.net_step), gemessen
func _puppet_steps(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	for pair in _step_mods:
		var o: Variant = pair[0]
		if o != null and is_instance_valid(o):
			(o as Object).call(str(pair[1]), delta)
	var us := Time.get_ticks_usec() - t0
	_ps_us += us
	_ps_frames += 1
	_st["us_puppet_step_max"] = maxi(int(_st["us_puppet_step_max"]), us)


## Aufruf mit so vielen Argumenten, wie die fremde Funktion Parameter hat (hintere fallen weg)
func _callf(target: Object, method: String, args: Array) -> Variant:
	var key := str(target.get_instance_id()) + ":" + method
	var n: Variant = _argc.get(key)
	if n == null:
		n = target.get_method_argument_count(method)
		_argc[key] = n
	if int(n) >= 0 and int(n) < args.size():
		return target.callv(method, args.slice(0, int(n)))
	return target.callv(method, args)


## MANIFEST-Erweiterung QUIET (VERTRAG mp3b 4), vor den ersten Ereignissen: props pdst, destruction bdmg/sdst (nur bei gleicher
## Häuserzahl), Strom pwr, Wracks wrk, Drohnen/Spinnen obj
func _manifest_3b(d: Dictionary) -> void:
	_st["manifest_3b"] += 1
	var combat: Object = _main.get("combat") as Object if _main != null and is_instance_valid(_main) else null
	var props: Object = _destruction.get("props") as Object if _destruction != null and is_instance_valid(_destruction) else null
	if props != null and is_instance_valid(props) and props.has_method("net_apply_manifest"):
		props.call("net_apply_manifest", d)
	if bool(_st.get("bld_ok", true)) and _destruction != null and is_instance_valid(_destruction) \
			and _destruction.has_method("net_apply_manifest"):
		_destruction.call("net_apply_manifest", d)
	# Strom
	var grid := _power_grid()
	var pwr: Variant = d.get("pwr")
	if grid != null and pwr is Array and not (pwr as Array).is_empty():
		if grid.has_method("net_apply_manifest"):
			grid.call("net_apply_manifest", d)
		elif grid.has_method("net_set_state"):
			var arr: Array = pwr
			var k := 0
			while k + 1 < arr.size():
				if typeof(arr[k]) == TYPE_INT and typeof(arr[k + 1]) == TYPE_INT:
					_callf(grid, "net_set_state", [int(arr[k]), int(arr[k + 1]), true])
					_st["pwr_applied"] += 1
				k += 2
	# Wracks (Knotenname, Lage, Gier)
	var wrk: Variant = d.get("wrk")
	if wrk is Array and not (wrk as Array).is_empty() and _traffic != null and is_instance_valid(_traffic):
		_apply_wrecks(wrk, combat)
	# Drohnen/Spinnen des Aufbaus, die der Host nicht mehr hat
	var obj: Variant = d.get("obj")
	if obj is Dictionary:
		for pair in [["drone", _omods[NetSnapshot.O_DRONE]], ["spider", _omods[NetSnapshot.O_SPIDER]]]:
			var mod: Object = pair[1]
			var host_ids: Variant = (obj as Dictionary).get(pair[0])
			if mod == null or not is_instance_valid(mod) or not (host_ids is Array) or not mod.has_method("net_alive_ids") \
					or not mod.has_method("net_gone"):
				continue
			var have := _id_set(host_ids)
			var mine: Variant = mod.call("net_alive_ids")
			if not (mine is Array):
				continue
			for v in (mine as Array).duplicate():
				if typeof(v) != TYPE_INT or NetIds.is_runtime(int(v)) or have.has(int(v)):
					continue
				_callf(mod, "net_gone", [int(v), 0, true])
				_st["obj_gone_manifest"] += 1


func _apply_wrecks(wrk: Array, _combat_unused: Object) -> void:
	var cars: Variant = _traffic.get("cars")
	var by_name := {}
	if cars is Array:
		for car in cars:
			if car == null:
				continue
			var node: Variant = car.get("node")
			if node is Node3D and is_instance_valid(node):
				by_name[str((node as Node).name)] = car
	var k := 0
	while k + 4 < wrk.size():
		var nm := str(wrk[k])
		var at := Vector3(float(wrk[k + 1]), float(wrk[k + 2]), float(wrk[k + 3]))
		var yaw := float(wrk[k + 4])
		k += 5
		# Test-Trupp Multiplayer Stufe 3b (2026-11-18): "Name#ID" – zuerst über die Wagen-ID (Namen sind "Car_" + Modell, nicht
		# eindeutig; Lauf A fand "Car_police_4" nicht), sonst wie bisher über den Namen
		var car: Variant = null
		var cut := nm.rfind("#")
		if cut >= 0:
			var wid := int(nm.substr(cut + 1))
			nm = nm.substr(0, cut)
			var found: Variant = NetIds.find(wid) if wid != 0 else null
			if found != null and found is Object and is_instance_valid(found) and found.get("node") is Node3D:
				car = found
		if car == null:
			car = by_name.get(nm)
		if car == null:
			_st["wrk_missing"] += 1
			continue
		var node: Node3D = car.get("node")
		var id: int = int(car.get("net_id")) if car.get("net_id") != null else 0
		if _traffic.has_method("remove_puppet_car"):
			_traffic.call("remove_puppet_car", car, true)
		node.global_position = at
		node.global_rotation = Vector3(0.0, yaw, 0.0)
		if _destruction != null and is_instance_valid(_destruction) and _destruction.has_method("net_car_state"):
			_destruction.call("net_car_state", car, 3, true)
		if id != 0:
			_wreck_nodes[id] = weakref(node)
		_st["wrk_applied"] += 1


# ==============================================================================
#  Multiplayer Stufe 4 (2026-11-18): VERSUS-NEBEL (VERTRAG mp4 4.3)
# ==============================================================================

## match_versus (Mitspieler): feindlichen Agenten id verdecken (sofort: walker.set_fog_hidden) bzw. aufdecken – sofort, wenn seit dem
## Verdecken eine Probe kam (vorher an diese Lage gestellt), sonst mit der nächsten Probe (_ingest) bzw. nach FOG_REVEAL_WAIT_MS.
func net_fog(id: int, on: bool) -> void:
	var tr: Track = _tracks.get(id)
	if on:
		if not _fog_peds and NetIds.kind_of(id) != NetIds.KIND_AGENT:
			_fog_peds = true   # Versus 0.9 (E1): ab jetzt PED-Spuren im Nebel wie Agenten behandeln (_render)
		_fog_wait.erase(id)
		if tr != null:
			tr.fog = true
			tr.fog_fresh = false
		var o: Object = NetIds.find(id)
		if o != null and is_instance_valid(o) and o.has_method("set_fog_hidden"):
			o.call("set_fog_hidden", true)
			_st["fog_hides"] += 1
		return
	if tr != null and tr.fog and tr.fog_fresh:
		_fog_reveal(id, tr)
	elif tr != null and not tr.fog:
		_fog_reveal(id, tr)   # Spur ohne Nebel (z. B. vor dem ersten Bild verdeckt): nichts Altes zu fürchten
	else:
		_fog_wait[id] = Time.get_ticks_msec()
		_st["fog_reveal_waits"] += 1


## Aufdecken: erst auf die neueste Probe stellen, dann die Kinder wieder ein (walker.set_fog_hidden(false))
func _fog_reveal(id: int, tr: Track) -> void:
	_fog_wait.erase(id)
	var o: Object = NetIds.find(id)
	if tr != null:
		tr.fog = false
		tr.fog_fresh = false
		if tr.n > 0 and o != null and is_instance_valid(o) and o.has_method("puppet_pose"):
			_take(tr, tr.n - 1)
			o.call("puppet_pose", _o_pos, _o_yaw, Vector3.ZERO, _o_spd, _o_flags, _o_aim)
			tr.shown = _o_pos
			tr.settled = false
	if o != null and is_instance_valid(o) and o.has_method("set_fog_hidden"):
		o.call("set_fog_hidden", false)
	_st["fog_reveals"] += 1


## Versus 0.9 (E1) (2026-11-22): PED-Spur einer Figur mit Meta net_fog (Gefolge im Nebel)? Dann wie K_AGENT im Nebel: Spur merkt sich
## den Nebel (nächste Probe setzt hart), kein STALE, keine Pose.
func _ped_in_fog(tr: Track) -> bool:
	var fo: Variant = tr.wr.get_ref()
	if fo == null or not is_instance_valid(fo) or not (fo as Node).has_meta(&"net_fog"):
		return false
	if not tr.fog:
		tr.fog = true
		tr.fog_fresh = false
	_st["fog_frames"] += 1
	return true


## Aufdecken ohne frische Probe nach FOG_REVEAL_WAIT_MS (der Host schickt ihn sonst gleich; eine Lücke soll ihn nicht unsichtbar lassen)
func _fog_wait_tick(now: int) -> void:
	for id in _fog_wait.keys():
		if now - int(_fog_wait[id]) >= FOG_REVEAL_WAIT_MS:
			_st["fog_reveal_timeouts"] += 1
			_fog_reveal(int(id), _tracks.get(id))


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): G1 SOFORT-QUITTUNG, G2 EIGENER PUFFER (Vertrag scratchpad e2/VERTRAG.md 7.3)
# ==============================================================================

## main._click_feedback (Mitspieler, Zweig move/run_kept): agents = Agent-Knoten aus cmd.agents, goal = Laufziel, run = Renntempo.
## Für jeden eigenen lebenden Agenten zu Fuß bis NUDGE_MS (oder bis eine frische Probe ≥ NUDGE_MOVE Bewegung zeigt): Blick zum Ziel
## (Gier wie walker: atan2(−dir.x, −dir.z)) und Lauf-/Renntempo als speed/vel an puppet_pose – das Gangbild startet sofort. Die LAGE
## bleibt die Host-Lage (Interpolation in _render). Ein neuer Klick ersetzt den alten Anstoß; keine Zufallszahl, nichts gesendet.
func nudge(agents: Array, goal: Vector3, run: bool) -> void:
	if not goal.is_finite():
		return
	var now := Time.get_ticks_msec()
	var count := 0
	for a in agents:
		if a == null or not is_instance_valid(a) or not (a is Node3D):
			continue
		var o := a as Node3D
		if o.get("is_dead") == true or o.get("is_down") == true or o.get("in_vehicle") != null:
			continue
		var idv: Variant = o.get("net_id")
		var id := int(idv) if idv != null else 0
		if id == 0 or NetIds.kind_of(id) != NetIds.KIND_AGENT:
			continue
		var tr: Track = _tracks.get(id)
		if not (_own_of(tr, o) if tr != null else _is_own(o)):
			continue
		var p0: Vector3 = tr.shown if tr != null and tr.shown.is_finite() else o.global_position
		if Vector2(goal.x - p0.x, goal.z - p0.z).length() < NUDGE_NEAR:
			continue
		var top_v: Variant = o.get("speed")
		var top := float(top_v) if top_v != null and float(top_v) > 0.1 else NUDGE_RUN
		var walk := NUDGE_WALK
		if o.has_method("walk_gait"):
			walk = top * float(o.call("walk_gait"))
		var spd := walk
		if run and (not o.has_method("can_run") or o.call("can_run") == true):
			spd = top
		_nudge[id] = {"t0": now, "until": now + NUDGE_MS, "goal": goal, "spd": spd, "p0": p0, "first": false, "active": true,
			"moved": false}
		if tr != null:
			tr.settled = false
		count += 1
	if count > 0:
		_st["nudges"] += 1
		_st["nudge_agents"] += count


## Anstoß auf die gerade gerechnete Pose (_o_*) einer eigenen Spur legen; false = (nicht mehr) aktiv. Misst nebenbei Klick → 0,3 m
## sichtbare Bewegung (dargestellte Lage) und Klick → erste Drehung.
func _nudge_pose(tr: Track, now: int) -> bool:
	var nd: Dictionary = _nudge[tr.id]
	var p0: Vector3 = nd["p0"]
	if not bool(nd["moved"]) and Vector2(_o_pos.x - p0.x, _o_pos.z - p0.z).length() >= NUDGE_MOVE:
		nd["moved"] = true
		var ms := now - int(nd["t0"])
		_st["move_03_ms"] = ms
		_st["move_03_max_ms"] = maxi(int(_st["move_03_max_ms"]), ms)
		_st["move_03_n"] += 1
	if not bool(nd["active"]):
		return false
	var newest: Vector3 = tr.p[tr.n - 1] if tr.n > 0 else _o_pos
	if now >= int(nd["until"]) or (_o_flags & (NET_F_DEAD | NET_F_DOWN)) != 0 \
			or Vector2(newest.x - p0.x, newest.z - p0.z).length() >= NUDGE_MOVE:
		nd["active"] = false
		tr.settled = false   # nächstes Bild wieder Blick und Tempo des Hosts
		return false
	var goal: Vector3 = nd["goal"]
	var dir := Vector3(goal.x - _o_pos.x, 0.0, goal.z - _o_pos.z)
	if dir.length_squared() < NUDGE_NEAR * NUDGE_NEAR:
		nd["active"] = false
		tr.settled = false
		return false
	dir = dir.normalized()
	var spd := float(nd["spd"])
	_o_yaw = atan2(-dir.x, -dir.z)
	_o_spd = spd
	_o_vel = dir * spd
	if not bool(nd["first"]):
		nd["first"] = true
		var fms := now - int(nd["t0"])
		_st["nudge_first_ms"] = fms
		_st["nudge_first_max_ms"] = maxi(int(_st["nudge_first_max_ms"]), fms)
	return true


## Fertige Anstöße vergessen: Bewegung gemessen und nicht mehr aktiv, oder älter als NUDGE_WATCH_MS
func _nudge_tidy(now: int) -> void:
	for id in _nudge.keys():
		var nd: Dictionary = _nudge[id]
		var old := now - int(nd["t0"]) > NUDGE_WATCH_MS
		if (bool(nd["moved"]) and not bool(nd["active"])) or old:
			if old and not bool(nd["moved"]):
				_st["nudge_timeouts"] += 1
			var tr: Track = _tracks.get(id)
			if tr != null and bool(nd["active"]):
				tr.settled = false
			_nudge.erase(id)


## Eigener Agent (Besitzer = net.local_player)? Je Spur einmal je Bindung geprüft (Track.own).
func _own_of(tr: Track, obj) -> bool:
	if tr.own < 0:
		tr.own = 1 if _is_own(obj) else 0
	return tr.own == 1


func _is_own(obj) -> bool:
	if obj == null or not is_instance_valid(obj) or _net == null or not is_instance_valid(_net):
		return false
	var lp: Variant = _net.get("local_player")
	return lp != null and int(lp) > 0 and Squads.player_of(obj) == int(lp)
