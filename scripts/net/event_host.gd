extends Node
## event_host.gd – EREIGNISBUS, SEITE DES HOSTS (Multiplayer Stufe 3 (2026-11-18)). Knoten „NetEventsHost“, Kind von
## ReplicationHost, nur im Mehrspieler beim Host (replication_host lädt das Skript mit load(), nie preload).
## Vertrag: scratchpad mp3/VERTRAG.md 1.2, 2, 9.1.
## - HAKEN (shot … toast, Signaturen 9.1): Die Module (combat, destruction, props, notoriety_banner, walker-Abgriff) rufen sie
##   über ihr Feld net_bus. Jeder Haken schreibt EINEN Eintrag in den Ring (wiederverwendeter NetEvents-Schreiber, keine
##   Dictionaries je Schuss) und dazu Takt-Daten in zwei gepackte Arrays: Typ, Host-ms, Lage im Ring, Filterart, Besitzer
##   des Schützen, Kanal, Zusatz (nid/Zielspieler) bzw. Rand + bis zu drei Prüfpunkte (x, z).
## - flush(player, view, now) je Mitspieler im Replikator-Takt (20 Hz): Interessen-Filter 2.3 (Rand um SEINEN Ausschnitt,
##   eigener Schütze immer, Zerstörung immer – außerhalb Sicht + 60 m mit Bit QUIET, TOAST nur an den Zielspieler, Lenkung/
##   Ende eines Projektils nur an den, der den Start bekam), Budget EV_BUDGET für Unzuverlässiges in der Rangfolge eigener
##   Schütze > im Ausschnitt > Rand (Rest fällt weg, ev_dropped), Bündel ≤ 1150 B je Paket bzw. ≤ REL_MAX je RPC.
##   end_tick() leert danach den Ring.
## - Ohne Mitspieler mit Startpaket (active = false) oder mit debug_off kehrt jeder Haken sofort zurück.
## Kein print je Bild, keine Zufallszahl, Dictionaries nur mit int-Schlüsseln.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.6: Haken drone_spawn … power für die Sondersysteme
## (Signaturen fest). Zustand (Z-immer) = zuverlässig an alle, außerhalb Sicht + 60 m mit QUIET; Kosmetik (U-Rand) =
## unzuverlässig im Rand; Müllstrahl zuverlässig im Rand 60 m. Objekte dürfen null sein (ID 0); at = Prüfpunkt.
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 4.2/6/9.1: VERSUS-Nebel – fog (MatchVersus, setzt
## replication_host.set_fog) gesetzt: SHOT/BEAM/CHARGE/PROJ/HOLE_FIRE merken sich ihren Schützen und seine Stelle im Eintrag; _write
## schreibt für einen Mitspieler, dem dieser Agent gerade verborgen ist, dort die ID 0 (Mündung und Ziel bleiben, kein Körper).
## Ohne fog (Koop) wörtlich wie in 3b. Neu: Haken drop_place(d)/drop_gone(id, why) für weapon_drops (Zustand, zuverlässig).
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 5/8.1 – alles nur mit fog (Koop: fog null, Haken wörtlich wie Stufe 4):
## - NEU vs_lock(shooter, target, on, muzzle) / vs_warn(agent, kind, on, seconds, at): zuverlässig an den Besitzer des Ziels (M_TARGET);
##   der Schütze von VS_LOCK ist Akteur (für Verborgene 0, die Linie bleibt). Aufrufer: MatchVersus.
## - BEAM/CHARGE eines für den Empfänger verborgenen Schützen gehen als BEAM_ANON/CHARGE_ANON (Lage aus der Mündung, ERSATZSCHLÜSSEL
##   _anon_key: je Schütze ein fortlaufender Zähler ab 1 für die Partie, nie die NetId). Die ANON-Fassung steht im Ring gleich hinter
##   dem Eintrag (_anon_alt: Eintrag → Stelle/Länge), _write nimmt sie je Empfänger.
## - Akteure sind Agenten UND Figuren (Gefolge steht jetzt im Nebel; NPCs meldet fog_hidden nie verborgen).
## - OBJEKTE IM NEBEL (N4): CHARGE_PLACE, BOMB_PLACE, WIRE_BEGIN, WIRE_SEG, WIRE_DONE, WIRE_LAY eines für den Empfänger
##   fog.obj_hidden Objekts warten in seiner Liste (PeerEv.held, je Objekt in Reihenfolge) und gehen hinaus, sobald es sichtbar ist
##   (Prüfung RELEASE_MS = 5 Hz, zuverlässig, QUIET, Restzeit der Ladung nachgeführt). CHARGE_GONE/WIRE_END/WIRE_CUT gehen nur hinaus,
##   wenn der Platz schon hinaus war (PeerEv.obj_out), sonst still verworfen (mit allem Wartenden) – ABWEICHUNG: ein WIRE_CUT
##   eines noch wartenden Drahts wartet mit (sonst zeigte der Draht bei Sicht ein schon zerschnittenes Stück). Cerberus nie.
## Versus 0.9 (E1) Nacharbeit (2026-11-22), Trupp NEBEL2 – nur mit fog (Koop wörtlich): HIT an einer für den Empfänger verborgenen Figur
## geht nicht an ihn; LIFT_RIDE eines für ihn verborgenen Fahrgasts ebenso nicht, LIFT_END nur, wenn die Fahrt hinausging (dann still)
## oder der Fahrgast sichtbar ist (_fog_gate, Spalte arg = Opfer/Fahrgast). Neue Ladung/Fernbombe/Draht ordnet MatchVersus schon im Haken
## ein (_obj_birth) – beim Host-Spieler kein Bild lang sichtbar.

const NetEvents = preload("res://scripts/net/net_events.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Squads = preload("res://scripts/net/squads.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")   # Versus 0.9 (E1): Mündung der ANON-Strahlen

const EV_BUDGET := 1400             # Bytes Unzuverlässiges je Takt und Mitspieler (inkl. Köpfe)
const QUIET_RANGE := 60.0           # Zerstörung außerhalb Ausschnitt + so viel: nur Endzustand
const RING_MAX := 4096              # Einträge je Takt (darüber: gezählt verworfen)
const REL_MAX := 15000              # zuverlässiges Bündel je RPC (NetSession._rpc_ev prüft ≤ 16 KB)
const PROJ_FORGET_MS := 30000       # Projektil-Merkliste: so alte Einträge weg (Raketen/Granaten leben < 10 s)
const THROTTLE_MS := 150            # BEAM „an“ / CHARGE höchstens ~6 Hz je Schütze (Vertrag: 5 Hz beim Schützen)
const STEER_MS := 90                # PROJ_STEER höchstens ~11 Hz je Projektil (Vertrag: 10 Hz bei KAMPF)
const CLEAN_MS := 10000
# Filterarten
const M_NEAR := 0                   # Prüfpunkte im Rand ODER eigener Schütze
const M_STATE := 1                  # immer; QUIET außerhalb QUIET_RANGE (ohne Lage: QUIET)
const M_TARGET := 2                 # nur an Spieler arg (0 = alle)
const M_PROJ := 3                   # nur an Mitspieler, die PROJ nid = arg bekamen
const MI := 12                      # Ints je Eintrag: type, ms, off, len, mode, owner, rel, arg, np, Akteur-ID, Akteur-Stelle (Stufe 4),
                                    # nur-an-Spieler (MP-PRÜFUNG 2026-11-30, 0 = alle)
const MF := 7                       # Floats je Eintrag: Rand, x0, z0, x1, z1, x2, z2
# Ränder (2.3)
const R_SHOT := 30.0
const R_PROJ := 60.0
const R_HIT := 16.0
const R_DEATH := 24.0
const R_FX := 40.0
const R_PROP_HIT := 16.0
# Multiplayer Stufe 3b (2026-11-18): Ränder der Kosmetik-Typen (Tabelle 3.6)
const R_SPIDER_STRIKE := 40.0
const R_SENTRY_SHOT := 30.0
const R_DOME_RIPPLE := 40.0
const R_TRUCK := 60.0
# Versus 0.9 (E1) (2026-11-22): Wartelisten der Objekte im Nebel
const RELEASE_MS := 200             # Prüfung der Wartelisten (5 Hz)
const HELD_MAX_OBJ := 512           # Einträge je wartendem Objekt (ein lang gezogener Draht), darüber gezählt verworfen
const HELD_MAX_PEER := 2048         # Einträge je Mitspieler insgesamt

## Je Mitspieler
class PeerEv:
	var seq := 0                    # MP-PRÜFUNG (2026-11-30): Folgenummer NUR der unzuverlässigen Bündel (event_client zählt Lücken daran)
	var seq_r := 0                  # ... eigene Folgenummer der zuverlässigen Bündel (vorher teilten beide ps.seq → falsche seq_gaps)
	var proj := {}                  # nid -> ms, PROJ an ihn geschickt
	var bytes_u := 0
	var bytes_r := 0
	var packets_u := 0
	var packets_r := 0
	var dropped := 0
	var sent := PackedInt32Array()
	var quiet := 0
	var held := {}                  # Versus 0.9 (E1): Objekt-ID -> [[Eintrag (PackedByteArray), ms], …] wartend (Nebel)
	var held_n := 0                 # ... Zahl der wartenden Einträge
	var obj_out := {}               # ... Objekt-ID -> true: sein Platz ist hinaus (danach gehen *_GONE/WIRE_* durch)
	var next_release := 0           # ... ms der nächsten Prüfung
	var lift_out := {}              # Versus 0.9 (E1) Nacharbeit: Fahrgast-ID -> true: LIFT_RIDE ging an ihn (LIFT_END folgt immer)

	func _init() -> void:
		sent.resize(NetEvents.TYPE_MAX)

## TEST: true = Haken schreiben nichts (Kostenvergleich)
var debug_off := false
## replication_host setzt es je Takt: mindestens ein Mitspieler mit Startpaket
var active := false
## Multiplayer Stufe 4 (2026-11-18): VERSUS-Nebel (MatchVersus mit fog_hidden(player, id)); null = Koop, kein Filter
var fog = null
## MP-PRÜFUNG (2026-11-30): ≠ 0 = alles, was jetzt aufgenommen wird, geht NUR an diesen Spieler (zusätzlich zum Filter der Art).
## replication_host setzt es um sein Startpaket: vorher gingen die Start-Ereignisse (M_STATE) an alle bereiten Mitspieler –
## bei mehreren Beitretenden N-fach, bei spätem Beitritt auch an die schon Spielenden (Ablege-Ton der Ladungen, Draht neu + Ton).
var only_player := 0

var _net: Node = null
var _destruction: Object = null
var _ring: NetEvents = NetEvents.new(16384)    # Einträge dieses Takts (dt noch 0)
var _out: NetEvents = NetEvents.new(2048)     # Bündel-Schreiber (je Mitspieler wiederverwendet)
var _mi := PackedInt64Array()
var _mf := PackedFloat32Array()
var _n := 0
var _peers := {}                    # Spielernummer -> PeerEv
var _sel_r := PackedInt32Array()
var _u0 := PackedInt32Array()      # Unzuverlässiges je Rang (Mitglieder: Packed-Arrays sind beim Zuweisen Kopien)
var _u1 := PackedInt32Array()
var _u2 := PackedInt32Array()
var _quiet := PackedByteArray()
var _thr := {}                      # Drossel-Schlüssel -> ms
var _thr_on := {}                   # BEAM: Schlüssel -> zuletzt gemeldet an?
var _bld_pos := {}                  # nid -> Grundflächen-Mitte (lazy aus destruction._buildings)
var _str_pos := {}
var _pos_built := false
var _next_clean := 0
# Zähler
var _rec := PackedInt32Array()      # aufgenommen je Typ
var _us_hooks := 0
var _us_flush := 0
var _us_tick := 0
var _us_tick_max := 0
var _ticks := 0
var _ring_max := 0
var _ring_dropped := 0
var _frame0 := 0
var _throttled := 0
var _act_id := 0                    # Multiplayer Stufe 4: Akteur (Agent) des nächsten _push, nur mit fog
var _act_off := 0                   # ... Stelle seiner u32-ID im Eintrag
var _fog_anon := 0                  # Einträge mit Akteur 0 an einen Mitspieler (Test)
var _drop_pos := {}                 # Multiplayer Stufe 4: Stück-ID -> Lage (Prüfpunkt von DROP_GONE)
# Versus 0.9 (E1) (2026-11-22)
var _anon_alt := {}                 # Index des Ring-Eintrags (BEAM/CHARGE) -> Vector2i(Stelle, Länge) seiner ANON-Fassung (je Takt)
var _anon_keys := {}                # NetId des Schützen -> Ersatzschlüssel (Zähler ab 1, je Partie = Lebensdauer dieses Knotens)
var _anon_next := 1
var _anon_sent := 0                 # BEAM_ANON/CHARGE_ANON an Mitspieler geschrieben
var _vs_rec := 0                    # vs_lock/vs_warn aufgenommen
var _held_n := 0                    # wartende Einträge über alle Mitspieler (0 = Prüfung übersprungen)
var _held_total := 0
var _held_released := 0
var _held_dropped := 0              # wartend verworfen (Objekt weg, bevor es sichtbar wurde; Deckel)
var _gone_dropped := 0              # *_GONE/WIRE_END/WIRE_CUT ohne hinausgegangenen Platz still verworfen
var _us_hold := 0                   # Zeit in den Wartelisten (Entscheiden + Hinauslassen)
var _us_hold_max := 0
var _obj_fog_src = null             # fog, für den _obj_fog_has gilt
var _obj_fog_has := false           # fog.obj_hidden vorhanden?


func _init() -> void:
	name = "NetEventsHost"
	_rec.resize(NetEvents.TYPE_MAX)
	_frame0 = Engine.get_process_frames()


## replication_host.setup
func setup(net: Node, destruction) -> void:
	_net = net
	_destruction = destruction as Object
	NetEvents.weapon_ids()
	_next_clean = Time.get_ticks_msec() + CLEAN_MS


func stats() -> Dictionary:
	var frames := maxi(Engine.get_process_frames() - _frame0, 1)
	var rec := {}
	for t in NetEvents.TYPE_MAX:
		if _rec[t] > 0:
			rec[str(t)] = _rec[t]
	var by := {}
	var dropped := 0
	for p in _peers.keys():
		var ps: PeerEv = _peers[p]
		var sent := {}
		for t in NetEvents.TYPE_MAX:
			if ps.sent[t] > 0:
				sent[str(t)] = ps.sent[t]
		by[str(p)] = {"bytes_u": ps.bytes_u, "bytes_r": ps.bytes_r, "packets_u": ps.packets_u, "packets_r": ps.packets_r,
				"dropped": ps.dropped, "quiet": ps.quiet, "sent": sent, "proj_open": ps.proj.size(),
				"held_now": ps.held_n, "held_objs": ps.held.size(), "obj_out": ps.obj_out.size()}   # Versus 0.9 (E1)
		dropped += ps.dropped
	return {"us_frame_avg": float(_us_hooks + _us_flush) / float(frames), "us_hooks_avg": float(_us_hooks) / float(frames),
			"us_tick_max": _us_tick_max, "us_hooks_total": _us_hooks, "us_flush_total": _us_flush, "frames": frames,
			"ticks": _ticks, "recorded": rec, "players": by, "ev_dropped": dropped, "ring_max": _ring_max,
			"ring_dropped": _ring_dropped, "throttled": _throttled, "debug_off": debug_off, "active": active,
			"fog_anon": _fog_anon, "fog_on": fog != null, "drops_known": _drop_pos.size(),
			# Versus 0.9 (E1) (2026-11-22): ANON-Strahlen, Warnungen, Wartelisten (Budget us_hold_avg ≤ 20 µs/Bild)
			"anon_sent": _anon_sent, "anon_keys": _anon_keys.size(), "vs_recorded": _vs_rec, "held_now": _held_n,
			"held_total": _held_total, "held_released": _held_released, "held_dropped": _held_dropped,
			"gone_dropped": _gone_dropped, "us_hold_total": _us_hold, "us_hold_max": _us_hold_max,
			"us_hold_avg": float(_us_hold) / float(frames), "us_total": _us_hooks + _us_flush, "us_max": _us_tick_max}


## Mitspieler weg
func on_player_left(player: int) -> void:
	var ps: PeerEv = _peers.get(player)
	if ps != null:
		_held_n = maxi(0, _held_n - ps.held_n)   # Versus 0.9 (E1): seine Warteliste fällt mit weg
	_peers.erase(player)


# ==============================================================================
#  HAKEN (VERTRAG 9.1)
# ==============================================================================

func shot(shooter, weapon: String, muzzle: Vector3, end: Vector3, flags: int, surface: int, normal: Vector3, victim) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_shot(shooter, weapon, muzzle, end, flags, surface, normal, victim)
	if fog != null:
		_actor(shooter, 2)   # Multiplayer Stufe 4: Schütze gleich nach dem Eintragskopf
	_push(NetEvents.SHOT, off, M_NEAR, _owner(shooter), false, 0, R_SHOT, muzzle, end, (muzzle + end) * 0.5, 3)
	_us_hooks += Time.get_ticks_usec() - t0


func beam(shooter, weapon: String, on: bool, to: Vector3) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var sid := _id_of(shooter)
	var key := sid * 4 + 1
	var now := Time.get_ticks_msec()
	var was_on := bool(_thr_on.get(key, false))
	if on and was_on and now - int(_thr.get(key, -100000)) < THROTTLE_MS:
		_throttled += 1
		return
	if not on and not was_on and _thr.has(key):
		return   # aus nach aus
	_thr[key] = now
	_thr_on[key] = on
	var off: int = _ring.pos
	_ring.put_beam(sid, weapon, on, to)
	if fog != null:
		_actor(sid, 2)
	var n0 := _n
	_push(NetEvents.BEAM, off, M_NEAR, _owner(shooter), false, 0, R_SHOT, _pos_of(shooter), to, to, 2)
	if fog != null and _n > n0:
		_anon_beam(n0, shooter, weapon, on, to)   # Versus 0.9 (E1): BEAM_ANON-Fassung für Empfänger, denen er verborgen ist
	_us_hooks += Time.get_ticks_usec() - t0


func charge(shooter, level: float) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var sid := _id_of(shooter)
	var key := sid * 4 + 2
	var now := Time.get_ticks_msec()
	if level > 0.0 and now - int(_thr.get(key, -100000)) < THROTTLE_MS:
		_throttled += 1
		return
	_thr[key] = now
	var off: int = _ring.pos
	_ring.put_charge(sid, level)
	var p := _pos_of(shooter)
	if fog != null:
		_actor(sid, 2)
	var n0 := _n
	_push(NetEvents.CHARGE, off, M_NEAR, _owner(shooter), false, 0, R_SHOT, p, p, p, 1)
	if fog != null and _n > n0:
		_anon_charge(n0, shooter, level)   # Versus 0.9 (E1): CHARGE_ANON-Fassung
	_us_hooks += Time.get_ticks_usec() - t0


func proj_start(kind: int, weapon: String, shooter, from: Vector3, to: Vector3, speed_or_time: float, nid: int) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_proj(nid & 0xFFFF, kind, weapon, shooter, from, to, speed_or_time)
	if fog != null:
		_actor(shooter, 6)   # Multiplayer Stufe 4: nach Kopf, nid u16, Art, Waffe
	_push(NetEvents.PROJ, off, M_NEAR, _owner(shooter), true, nid & 0xFFFF, R_PROJ, from, to, (from + to) * 0.5, 3)
	_us_hooks += Time.get_ticks_usec() - t0


func proj_steer(nid: int, pos: Vector3, dir: Vector3) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var key := -((nid & 0xFFFF) + 1)
	var now := Time.get_ticks_msec()
	if now - int(_thr.get(key, -100000)) < STEER_MS:
		_throttled += 1
		return
	_thr[key] = now
	var off: int = _ring.pos
	_ring.put_proj_steer(nid & 0xFFFF, pos, dir)
	_push(NetEvents.PROJ_STEER, off, M_PROJ, 0, false, nid & 0xFFFF, R_PROJ, pos, pos, pos, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func proj_end(nid: int, pos: Vector3, flags: int) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	_thr.erase(-((nid & 0xFFFF) + 1))
	var off: int = _ring.pos
	_ring.put_proj_end(nid & 0xFFFF, pos, flags)
	_push(NetEvents.PROJ_END, off, M_PROJ, 0, true, nid & 0xFFFF, R_PROJ, pos, pos, pos, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func explode(pos: Vector3, radius: float, quality: int, flags: int) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_explode(pos, radius, quality, flags)
	_push(NetEvents.EXPLODE, off, M_NEAR, 0, true, 0, radius + R_PROJ, pos, pos, pos, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func hit(victim, point: Vector3, dir: Vector3, damage: float, kind: String) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_hit(victim, point, dir, damage, kind)
	var p := _pos_of(victim)
	var n0 := _n
	_push(NetEvents.HIT, off, M_NEAR, 0, false, 0, R_HIT, p, p, p, 1 if p.is_finite() else 0)
	if fog != null and _n > n0:
		_mi[n0 * MI + 7] = _id_of(victim)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): Opfer – flush lässt Blut am Verborgenen weg
	_us_hooks += Time.get_ticks_usec() - t0


## walker-Abgriff (walker.knock_down, tot-Zweig, gleich nach _take_last_hit) – je Tod mit Bild genau einmal
func death(victim, hit_info: Dictionary) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var flags := 0
	if typeof(victim) == TYPE_OBJECT and is_instance_valid(victim):
		if (victim as Object).get("freeze_on_death") == true:
			flags |= NetEvents.DF_FREEZE
		if (victim as Object).get("_script_on") == true or bool(hit_info.get("stairs", false)):
			flags |= NetEvents.DF_STAIRS
	if str(hit_info.get("kind", "")) == "dissolve":
		flags |= NetEvents.DF_FREEZE
	var shooter: Variant = hit_info.get("shooter", 0)
	var off: int = _ring.pos
	_ring.put_death(victim, hit_info, flags, shooter if typeof(shooter) == TYPE_INT or typeof(shooter) == TYPE_OBJECT else 0)
	var p := _pos_of(victim)
	_push(NetEvents.DEATH, off, M_NEAR, 0, true, 0, R_DEATH, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


func burn(victim, seconds: float) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_burn(victim, seconds)
	var p := _pos_of(victim)
	var n0 := _n
	_push(NetEvents.BURN, off, M_NEAR, 0, true, 0, R_DEATH, p, p, p, 1 if p.is_finite() else 0)
	if fog != null and _n > n0:
		_mi[n0 * MI + 7] = _id_of(victim)   # MP-PRÜFUNG (2026-11-30): Brennender im Nebel – flush lässt BURN weg (_fog_gate)
	_us_hooks += Time.get_ticks_usec() - t0


func fx(code: int, pos: Vector3, a: float, b: float, obj) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_fx(code, pos, a, b, obj)
	var n0 := _n
	_push(NetEvents.FX, off, M_NEAR, 0, code >= NetEvents.FX_RELIABLE, 0, R_FX, pos, pos, pos, 1)
	if fog != null and obj != null and _n > n0:
		_mi[n0 * MI + 7] = _id_of(obj)   # MP-PRÜFUNG (2026-11-30): FX an einer Figur (Medikit-Heilen …) im Nebel – flush lässt es weg
	_us_hooks += Time.get_ticks_usec() - t0


func bld_hit(bidx: int, health: float, soot: float, at: Vector3, radius: float) -> void:
	if not active or debug_off or bidx < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_bld_hit(bidx, health, soot, at, radius)
	_push(NetEvents.BLD_HIT, off, M_STATE, 0, true, 0, 0.0, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func fire(owner_kind: int, owner_index: int, pos: Vector3, size: float, life: float) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_fire(owner_kind, owner_index, pos, size, life)
	_push(NetEvents.FIRE, off, M_STATE, 0, true, 0, 0.0, pos, pos, pos, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func collapse(bidx: int, mode: int, dir: Vector3) -> void:
	if not active or debug_off or bidx < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_collapse(bidx, mode, dir)
	var p := _base_of(true, bidx)
	_push(NetEvents.COLLAPSE, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


func str_hit(sidx: int, health: float, at: Vector3, normal: Vector3, flags: int) -> void:
	if not active or debug_off or sidx < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_str_hit(sidx, health, at, normal, flags)
	_push(NetEvents.STR_HIT, off, M_STATE, 0, true, 0, 0.0, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func str_destroy(sidx: int, mode: int) -> void:
	if not active or debug_off or sidx < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_str_destroy(sidx, mode)
	var p := _base_of(false, sidx)
	_push(NetEvents.STR_DESTROY, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


func glass(bidx: int, at: Vector3, normal: Vector3, shards: int) -> void:
	if not active or debug_off or bidx < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_glass(bidx, at, normal, shards)
	_push(NetEvents.GLASS, off, M_STATE, 0, true, 0, 0.0, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func prop_hit(prop_id: int, at: Vector3) -> void:
	if not active or debug_off or prop_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_prop_hit(prop_id, at)
	_push(NetEvents.PROP_HIT, off, M_NEAR, 0, false, 0, R_PROP_HIT, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func prop_destroy(prop_id: int, dir: Vector3, flags: int) -> void:
	if not active or debug_off or prop_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_prop_destroy(prop_id, dir, flags)
	var p := _obj_pos(prop_id)
	_push(NetEvents.PROP_DESTROY, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


func prop_ignite(prop_id: int) -> void:
	if not active or debug_off or prop_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_prop_ignite(prop_id)
	var p := _obj_pos(prop_id)
	_push(NetEvents.PROP_IGNITE, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


func car_state(car_id: int, stage: int) -> void:
	if not active or debug_off or car_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_car_state(car_id, stage)
	var p := _obj_pos(car_id)
	_push(NetEvents.CAR_STATE, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1 if p.is_finite() else 0)
	_us_hooks += Time.get_ticks_usec() - t0


## notoriety_banner.post_for: Meldung für Spieler player (0 = alle Mitspieler); der Host selbst kommt hier nie an
func toast(player: int, text: String, color: Color, seconds: float, sound: String) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_toast(player, text, color, seconds, sound)
	_push(NetEvents.TOAST, off, M_TARGET, 0, true, player, 0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0)
	_us_hooks += Time.get_ticks_usec() - t0


# ==============================================================================
#  HAKEN – Multiplayer Stufe 3b (2026-11-18), VERTRAG mp3b 3.6 (Signaturen fest)
# ==============================================================================

func drone_spawn(drone, pos: Vector3, yaw: float, crew: int, flags: int) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_drone_spawn(drone, pos, yaw, crew, flags)
	_state(NetEvents.DRONE_SPAWN, off, pos, pos)
	_us_hooks += Time.get_ticks_usec() - t0


func drone_gone(id: int, why: int) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_u8(NetEvents.DRONE_GONE, id, why)
	var p := _obj_pos(id)
	_state(NetEvents.DRONE_GONE, off, p, p)
	_us_hooks += Time.get_ticks_usec() - t0


func spider_spawn(spider, pos: Vector3, yaw: float, team: int) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_spider_spawn(spider, pos, yaw, team)
	_state(NetEvents.SPIDER_SPAWN, off, pos, pos)
	_us_hooks += Time.get_ticks_usec() - t0


func spider_strike(spider, leg: int, tip: Vector3) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_spider_strike(spider, leg, tip)
	var p := _any_pos(spider)
	_push(NetEvents.SPIDER_STRIKE, off, M_NEAR, 0, false, 0, R_SPIDER_STRIKE, tip, p if p.is_finite() else tip, tip, 2)
	_us_hooks += Time.get_ticks_usec() - t0


func spider_die(spider) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.SPIDER_DIE, spider)
	var p := _any_pos(spider)
	_state(NetEvents.SPIDER_DIE, off, p, p)
	_us_hooks += Time.get_ticks_usec() - t0


func spider_gone(id: int) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.SPIDER_GONE, id)
	var p := _any_pos(NetIds.find(id))
	_state(NetEvents.SPIDER_GONE, off, p, p)
	_us_hooks += Time.get_ticks_usec() - t0


func sentry_spawn(sentry, owner, weapon: String, start: Vector3, ground: Vector3, facing: float, faction: String) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_sentry_spawn(sentry, owner, weapon, start, ground, facing, faction)
	_state(NetEvents.SENTRY_SPAWN, off, ground, start)
	_us_hooks += Time.get_ticks_usec() - t0


func sentry_state(id: int, state: int, t: float, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_sentry_state(id, state, t)
	_state(NetEvents.SENTRY_STATE, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func sentry_shot(id: int, barrel: int, end: Vector3, flags: int, muzzle: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_sentry_shot(id, barrel, end, flags)
	_push(NetEvents.SENTRY_SHOT, off, M_NEAR, 0, false, 0, R_SENTRY_SHOT, muzzle, end, (muzzle + end) * 0.5, 3)
	_us_hooks += Time.get_ticks_usec() - t0


func charge_place(id: int, kind: int, placer, pos: Vector3, fuse: float, left: float) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_charge_place(id, kind, placer, pos, fuse, left)
	_state(NetEvents.CHARGE_PLACE, off, pos, pos)
	if fog != null:
		_obj_birth(id)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): beim Host-Spieler sofort im Nebel
	_us_hooks += Time.get_ticks_usec() - t0


func charge_gone(id: int, why: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_u8(NetEvents.CHARGE_GONE, id, why)
	_state(NetEvents.CHARGE_GONE, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func bomb_place(id: int, placer, host_kind: int, host_id: int, pos: Vector3, normal: Vector3, spin: float) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_bomb_place(id, placer, host_kind, host_id, pos, normal, spin)
	var wp := pos
	if host_kind != 0 and host_id != 0:
		var hp := _obj_pos(host_id)   # Lage relativ zum Träger: Prüfpunkt = Träger
		if hp.is_finite():
			wp = hp
	_state(NetEvents.BOMB_PLACE, off, wp, wp)
	if fog != null:
		_obj_birth(id)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): beim Host-Spieler sofort im Nebel
	_us_hooks += Time.get_ticks_usec() - t0


func wire_begin(id: int, agent, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_wire_begin(id, agent, at)
	_state(NetEvents.WIRE_BEGIN, off, at, at)
	if fog != null:
		_obj_birth(id)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): beim Host-Spieler sofort im Nebel
	_us_hooks += Time.get_ticks_usec() - t0


func wire_seg(id: int, a: Vector3, b: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_wire_seg(id, a, b)
	_state(NetEvents.WIRE_SEG, off, a, b)
	_us_hooks += Time.get_ticks_usec() - t0


func wire_cut(id: int, index: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_wire_cut(id, index)
	_state(NetEvents.WIRE_CUT, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func wire_done(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_p6(NetEvents.WIRE_DONE, id, at)
	_state(NetEvents.WIRE_DONE, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func wire_end(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.WIRE_END, id)
	_state(NetEvents.WIRE_END, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func wire_lay(id: int, weapon: String, a: Vector3, b: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_wire_lay(id, weapon, a, b)
	_state(NetEvents.WIRE_LAY, off, a, b)
	if fog != null:
		_obj_birth(id)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): beim Host-Spieler sofort im Nebel
	_us_hooks += Time.get_ticks_usec() - t0


func hole_fire(id: int, shooter, weapon: String, muzzle: Vector3, target: Vector3, spin: float, pull: float,
		life: float) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_hole_fire(id, shooter, weapon, muzzle, target, spin, pull, life)
	if fog != null:
		_actor(shooter, 6)   # Multiplayer Stufe 4: nach Kopf und Loch-ID
	_state(NetEvents.HOLE_FIRE, off, muzzle, target)
	_us_hooks += Time.get_ticks_usec() - t0


func hole_end(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.HOLE_END, id)
	_state(NetEvents.HOLE_END, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func dome(id: int, pos: Vector3, radius: float, duration: float, weapon: String) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_dome(id, pos, radius, duration, weapon)
	_state(NetEvents.DOME, off, pos, pos)
	_us_hooks += Time.get_ticks_usec() - t0


func dome_ripple(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_p6(NetEvents.DOME_RIPPLE, id, at)
	_push(NetEvents.DOME_RIPPLE, off, M_NEAR, 0, false, 0, R_DOME_RIPPLE, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func dome_end(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.DOME_END, id)
	_state(NetEvents.DOME_END, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func bubble(id: int, center: Vector3, ground: Vector3, radius: float, life: float, age: float, weapon: String) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_bubble(id, center, ground, radius, life, age, weapon)
	_state(NetEvents.BUBBLE, off, center, ground)
	_us_hooks += Time.get_ticks_usec() - t0


func bubble_end(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.BUBBLE_END, id)
	_state(NetEvents.BUBBLE_END, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func shuttle_spawn(id: int, start: Vector3, pad: Vector3, yaw: float, cruise: float) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_shuttle_spawn(id, start, pad, yaw, cruise)
	_state(NetEvents.SHUTTLE_SPAWN, off, start, pad)
	_us_hooks += Time.get_ticks_usec() - t0


func shuttle_gone(id: int, at: Vector3) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.SHUTTLE_GONE, id)
	_state(NetEvents.SHUTTLE_GONE, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


func truck_beam(car_id: int, at: Vector3, time: float) -> void:
	if not active or debug_off or car_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_truck_beam(car_id, at, time)
	_push(NetEvents.TRUCK_BEAM, off, M_NEAR, 0, true, 0, R_TRUCK, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func truck_beam_end(car_id: int, at: Vector3) -> void:
	if not active or debug_off or car_id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_only(NetEvents.TRUCK_BEAM_END, car_id)
	_push(NetEvents.TRUCK_BEAM_END, off, M_NEAR, 0, true, 0, R_TRUCK, at, at, at, 1)
	_us_hooks += Time.get_ticks_usec() - t0


func lift_ride(walker, entry_index: int, from_floor: int, to_floor: int, duration: float, shared: bool) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_lift_ride(walker, entry_index, from_floor, to_floor, duration, shared)
	var p := _pos_of(walker)
	var n0 := _n
	_state(NetEvents.LIFT_RIDE, off, p, p)
	if fog != null and _n > n0:
		_mi[n0 * MI + 7] = _id_of(walker)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): Fahrgast – flush hält Fahrten Verborgener zurück
	_us_hooks += Time.get_ticks_usec() - t0


func lift_end(walker, arrived: bool) -> void:
	if not active or debug_off:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_id_u8(NetEvents.LIFT_END, walker, 1 if arrived else 0)
	var p := _pos_of(walker)
	var n0 := _n
	_state(NetEvents.LIFT_END, off, p, p)
	if fog != null and _n > n0:
		_mi[n0 * MI + 7] = _id_of(walker)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): Fahrgast (siehe _fog_gate)
	_us_hooks += Time.get_ticks_usec() - t0


func power(index: int, state: int, at: Vector3) -> void:
	if not active or debug_off or index < 0:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_power(index, state)
	_state(NetEvents.POWER, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


## Multiplayer Stufe 4 (2026-11-18), VERTRAG mp4 6/9.1: liegendes Stück (weapon_drops.net_bus; Startpaket über
## weapon_drops.net_snapshot_start). d: id, weapon (Waffe oder Koffer), pos, tag, fixed, ammo. Zustand: zuverlässig an alle.
func drop_place(d: Dictionary) -> void:
	if not active or debug_off:
		return
	var id := int(d.get("id", 0))
	if id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var pv: Variant = d.get("pos")
	var p: Vector3 = pv if pv is Vector3 else Vector3.INF
	var am: Variant = d.get("ammo")
	var off: int = _ring.pos
	_ring.put_drop_place(id, str(d.get("weapon", "")), p if p.is_finite() else Vector3.ZERO, str(d.get("tag", "")),
			bool(d.get("fixed", false)), int(am) if am != null else -1)
	if p.is_finite():
		_drop_pos[id] = p
	_state(NetEvents.DROP_PLACE, off, p, p)
	_us_hooks += Time.get_ticks_usec() - t0


## Multiplayer Stufe 4 (2026-11-18): Stück weg (aufgehoben, verbraucht, zerstört – why wie weapon_drops es meldet)
func drop_gone(id: int, why: int) -> void:
	if not active or debug_off or id == 0:
		return
	var t0 := Time.get_ticks_usec()
	var pv: Variant = _drop_pos.get(id)
	var at: Vector3 = pv if pv is Vector3 else Vector3.INF
	_drop_pos.erase(id)
	var off: int = _ring.pos
	_ring.put_id_u8(NetEvents.DROP_GONE, id, why)
	_state(NetEvents.DROP_GONE, off, at, at)
	_us_hooks += Time.get_ticks_usec() - t0


# ==============================================================================
#  HAKEN – Versus 0.9 (E1) (2026-11-22), VERTRAG e1 8.1 (Signaturen fest; Aufrufer MatchVersus)
# ==============================================================================

## Gewehr-LOCK an/aus (R8) – zuverlässig NUR an den Besitzer des Ziels. Der Schütze ist Akteur: für einen Empfänger, dem er gerade
## verborgen ist, steht dort 0 (die Mündung bleibt, die Linie wird trotzdem gezeichnet).
func vs_lock(shooter, target, on: bool, muzzle: Vector3) -> void:
	if not active or debug_off:
		return
	var tp := _player_of(target)
	if tp < 1:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_vs_lock(shooter, target, on, muzzle)
	if fog != null:
		_actor(shooter, 2)
	_push(NetEvents.VS_LOCK, off, M_TARGET, 0, true, tp, 0.0, muzzle, muzzle, muzzle, 0)
	_vs_rec += 1
	_us_hooks += Time.get_ticks_usec() - t0


## Warnung (E1: kind 1 = MISSILE INBOUND) an/aus für den Agenten agent – zuverlässig NUR an seinen Besitzer
func vs_warn(agent, kind: int, on: bool, seconds: float, at: Vector3) -> void:
	if not active or debug_off:
		return
	var tp := _player_of(agent)
	if tp < 1:
		return
	var t0 := Time.get_ticks_usec()
	var off: int = _ring.pos
	_ring.put_vs_warn(agent, kind, on, seconds, at)
	_push(NetEvents.VS_WARN, off, M_TARGET, 0, true, tp, 0.0, at, at, at, 0)
	_vs_rec += 1
	_us_hooks += Time.get_ticks_usec() - t0


## Spieler einer Figur (Objekt oder NetId); 0 = keiner
func _player_of(o) -> int:
	var obj: Variant = o
	if typeof(o) == TYPE_INT:
		obj = NetIds.find(int(o)) if int(o) != 0 else null
	if typeof(obj) != TYPE_OBJECT or not is_instance_valid(obj):
		return 0
	return Squads.player_of(obj)


## BEAM_ANON-Fassung hinter den BEAM-Eintrag idx (Schlüssel 0 – _write setzt den Ersatzschlüssel je Empfänger)
func _anon_beam(idx: int, shooter, weapon: String, on: bool, to: Vector3) -> void:
	var aoff: int = _ring.pos
	_ring.put_beam_anon(0, weapon, on, _muzzle_of(shooter, weapon), to)
	_anon_alt[idx] = Vector2i(aoff, _ring.pos - aoff)


## CHARGE_ANON-Fassung hinter den CHARGE-Eintrag idx (Lage = Mündung der gezogenen Waffe)
func _anon_charge(idx: int, shooter, level: float) -> void:
	var weapon := ""
	if typeof(shooter) == TYPE_OBJECT and is_instance_valid(shooter):
		var wn: Variant = (shooter as Object).get("weapon_name")
		weapon = str(wn) if wn != null else ""
	var aoff: int = _ring.pos
	_ring.put_charge_anon(0, level, _muzzle_of(shooter, weapon))
	_anon_alt[idx] = Vector2i(aoff, _ring.pos - aoff)


## Mündung des Schützen wie combat (muzzle_position mit stats.muzzle); ohne Körper die Lage + 1,2 m, ganz ohne: Ursprung
func _muzzle_of(shooter, weapon: String) -> Vector3:
	if typeof(shooter) != TYPE_OBJECT or not is_instance_valid(shooter) or not (shooter is Node3D):
		return Vector3.ZERO
	if (shooter as Object).has_method("muzzle_position"):
		var m: Variant = (shooter as Object).call("muzzle_position", float(WeaponStats.of(weapon).get("muzzle", 0.3)))
		if m is Vector3:
			return m
	return (shooter as Node3D).global_position + Vector3.UP * 1.2


## Ersatzschlüssel eines Schützen (NetId → fortlaufender Zähler ab 1; nie die NetId)
func _anon_key(id: int) -> int:
	var k: Variant = _anon_keys.get(id)
	if k == null:
		k = _anon_next
		_anon_next += 1
		_anon_keys[id] = k
	return int(k)


## Zustand (Z-immer): zuverlässig an alle, QUIET außerhalb Sicht + QUIET_RANGE (ohne gültige Lage: QUIET)
func _state(t: int, off: int, a: Vector3, b: Vector3) -> void:
	var fa := a.is_finite()
	var fb := b.is_finite()
	if fa and fb:
		_push(t, off, M_STATE, 0, true, 0, 0.0, a, b, b, 2)
	elif fa or fb:
		var p := a if fa else b
		_push(t, off, M_STATE, 0, true, 0, 0.0, p, p, p, 1)
	else:
		_push(t, off, M_STATE, 0, true, 0, 0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0)


## Lage eines beliebigen Objekts: Node3D, Feld pos (Spinne, Loch), node bzw. root (Drohne, Turm); INF = unbekannt
func _any_pos(o) -> Vector3:
	if typeof(o) != TYPE_OBJECT or not is_instance_valid(o):
		return Vector3.INF
	if o is Node3D:
		return (o as Node3D).global_position
	var p: Variant = (o as Object).get("pos")
	if p is Vector3:
		return p
	for key in ["node", "root"]:
		var n: Variant = (o as Object).get(key)
		if n is Node3D and is_instance_valid(n):
			return (n as Node3D).global_position
	return Vector3.INF


# ==============================================================================
#  TAKT (replication_host._do_tick)
# ==============================================================================

## Bündel für einen Mitspieler bauen und senden. view = seine View (oder null, dann nur Eigenes/QUIET/TOAST).
func flush(player: int, view, now: int) -> void:
	if _held_n > 0 and fog != null:
		_release_held(player, now)   # Versus 0.9 (E1): wartende Objekte, die jetzt sichtbar sind (5 Hz), vor allem Neuen
	if _n == 0:
		return
	var t0 := Time.get_ticks_usec()
	var ps: PeerEv = _peers.get(player)
	if ps == null:
		ps = PeerEv.new()
		_peers[player] = ps
	if fog != _obj_fog_src:   # Versus 0.9 (E1): Objekt-Nebel nur mit einem fog, der obj_hidden kennt
		_obj_fog_src = fog
		_obj_fog_has = fog != null and is_instance_valid(fog) and (fog as Object).has_method("obj_hidden")
	var obj_gate := fog != null and _obj_fog_has
	var e := PackedFloat32Array()
	if view != null:
		e = view.edges
	var hv := e.size() >= 12
	var e0 := 0.0
	var e1 := 0.0
	var e2 := 0.0
	var e3 := 0.0
	var e4 := 0.0
	var e5 := 0.0
	var e6 := 0.0
	var e7 := 0.0
	var e8 := 0.0
	var e9 := 0.0
	var e10 := 0.0
	var e11 := 0.0
	if hv:
		e0 = e[0]
		e1 = e[1]
		e2 = e[2]
		e3 = e[3]
		e4 = e[4]
		e5 = e[5]
		e6 = e[6]
		e7 = e[7]
		e8 = e[8]
		e9 = e[9]
		e10 = e[10]
		e11 = e[11]
	_sel_r.clear()
	_u0.clear()
	_u1.clear()
	_u2.clear()
	if _quiet.size() < _n:
		_quiet.resize(_n + 64)
	var first := -1
	var mi := _mi
	var mf := _mf
	for i in _n:
		var k := i * MI
		if mi[k + 11] != 0 and mi[k + 11] != player:
			continue   # MP-PRÜFUNG (2026-11-30): Startpaket eines anderen Mitspielers
		var mode := mi[k + 4]
		var own := mi[k + 5] == player
		var dmin := INF
		if hv:
			var np := mi[k + 8]
			var f := i * MF + 1
			for j in np:
				var x := mf[f]
				var z := mf[f + 1]
				f += 2
				var d := maxf(maxf(e0 * x + e1 * z - e2, e3 * x + e4 * z - e5), maxf(e6 * x + e7 * z - e8, e9 * x + e10 * z - e11))
				if d < dmin:
					dmin = d
		var send := false
		var quiet := false
		var rank := 2
		if mode == M_NEAR:
			if own:
				send = true
				rank = 0
			elif dmin <= mf[i * MF]:
				send = true
				rank = 1 if dmin <= 0.0 else 2
		elif mode == M_STATE:
			send = true
			quiet = dmin > QUIET_RANGE
		elif mode == M_TARGET:
			send = mi[k + 7] == 0 or mi[k + 7] == player
		else:
			send = ps.proj.has(mi[k + 7])
			rank = 0 if own else (1 if dmin <= 0.0 else 2)
		if not send:
			continue
		if fog != null and (mi[k] == NetEvents.HIT or mi[k] == NetEvents.LIFT_RIDE or mi[k] == NetEvents.LIFT_END \
				or mi[k] == NetEvents.FX or mi[k] == NetEvents.BURN) and mi[k + 7] != 0:   # MP-PRÜFUNG (2026-11-30): + FX/BURN
			var g := _fog_gate(ps, player, mi[k], mi[k + 7])   # Versus 0.9 (E1) Nacharbeit (2026-11-22): 0 weg, 1 senden, 2 still
			if g == 0:
				continue
			if g == 2:
				quiet = true
		if obj_gate and mi[k] >= NetEvents.CHARGE_PLACE and mi[k] <= NetEvents.WIRE_LAY \
				and not _obj_gate(ps, player, mi[k], mi[k + 2], mi[k + 3], now):
			continue   # Versus 0.9 (E1): Ladung/Bombe/Draht im Nebel wartet bzw. *_GONE ohne Platz still verworfen
		var t := mi[k]
		if t == NetEvents.PROJ:
			ps.proj[mi[k + 7]] = now
		elif t == NetEvents.PROJ_END:
			ps.proj.erase(mi[k + 7])
		_quiet[i] = 1 if quiet else 0
		if quiet:
			ps.quiet += 1
		if first < 0:
			first = i
		if mi[k + 6] != 0:
			_sel_r.append(i)
		elif rank == 0:
			_u0.append(i)
		elif rank == 1:
			_u1.append(i)
		else:
			_u2.append(i)
	if first >= 0:
		var base := mi[first * MI + 1]
		if not _sel_r.is_empty():
			_write(ps, player, _sel_r, base, true, REL_MAX, 1 << 30)
		if not _u0.is_empty() or not _u1.is_empty() or not _u2.is_empty():
			var left := EV_BUDGET
			left = _write(ps, player, _u0, base, false, NetEvents.MAX_UNRELIABLE, left)
			left = _write(ps, player, _u1, base, false, NetEvents.MAX_UNRELIABLE, left)
			_write(ps, player, _u2, base, false, NetEvents.MAX_UNRELIABLE, left)
			_send_out(ps, player, false)
	var us := Time.get_ticks_usec() - t0
	_us_flush += us
	_us_tick += us


## Einträge in den Bündel-Schreiber; volle Pakete gehen sofort hinaus. Zuverlässig: am Ende senden. Liefert das Restbudget.
## Unzuverlässig bleibt ein angefangenes Paket offen (der nächste Rang füllt es weiter; flush sendet es zuletzt).
func _write(ps: PeerEv, player: int, list: PackedInt32Array, base: int, reliable: bool, limit: int, budget: int) -> int:
	var mi := _mi
	var w := _out
	if reliable or w.pos == 0:
		w.begin(_next_seq(ps, reliable), base)
		if not reliable:
			budget -= NetEvents.HEAD
	for i in list:
		var k := i * MI
		var n := mi[k + 3]
		var src := mi[k + 2]
		var t := mi[k]
		var hid := false
		var alt: Variant = null
		if mi[k + 9] != 0 and fog != null and bool(fog.fog_hidden(player, mi[k + 9])):
			hid = true
			if not _anon_alt.is_empty():
				alt = _anon_alt.get(i)   # Versus 0.9 (E1): BEAM/CHARGE eines Verborgenen → seine ANON-Fassung (andere Länge)
				if alt != null:
					var av: Vector2i = alt
					src = av.x
					n = av.y
					t = NetEvents.BEAM_ANON if t == NetEvents.BEAM else NetEvents.CHARGE_ANON
		if not reliable and n > budget:
			ps.dropped += 1
			continue
		if w.pos + n > limit:
			_send_out(ps, player, reliable)
			w.begin(_next_seq(ps, reliable), base)
			if not reliable:
				budget -= NetEvents.HEAD
				if n > budget:
					ps.dropped += 1
					continue
		var at := w.pos
		w.copy_entry(_ring, src, n, t | (NetEvents.QUIET if _quiet[i] != 0 else 0), mi[k + 1] - base)
		if alt != null:
			w.patch_u32(at + 2, _anon_key(mi[k + 9]))   # Versus 0.9 (E1): Ersatzschlüssel statt NetId
			_anon_sent += 1
		elif hid:
			w.patch_u32(at + mi[k + 10], 0)   # Multiplayer Stufe 4: Schütze im VERSUS-Nebel verborgen → Akteur 0
			_fog_anon += 1
		ps.sent[t] += 1
		if not reliable:
			budget -= n
	if reliable:
		_send_out(ps, player, true)
	return budget


## MP-PRÜFUNG (2026-11-30): nächste Folgenummer je Strom. Zuverlässige und unzuverlässige Bündel zählen getrennt – event_client
## prüft Lücken nur im unzuverlässigen Strom; teilten beide eine Zahl, sah jedes zuverlässige Bündel dazwischen wie ein Verlust aus.
## Leitungsformat unverändert (nur welche Zahl im Kopf steht); die zuverlässige Nummer liest der Empfänger nicht.
func _next_seq(ps: PeerEv, reliable: bool) -> int:
	var v: int
	if reliable:
		v = ps.seq_r
		ps.seq_r = (ps.seq_r + 1) & 0xFFFF
	else:
		v = ps.seq
		ps.seq = (ps.seq + 1) & 0xFFFF
	return v


func _send_out(ps: PeerEv, player: int, reliable: bool) -> void:
	var w := _out
	if w.pos > NetEvents.HEAD and _net != null and is_instance_valid(_net):
		var bytes: PackedByteArray = w.take()
		_net.call("send_events", player, bytes, reliable)
		if reliable:
			ps.bytes_r += bytes.size()
			ps.packets_r += 1
		else:
			ps.bytes_u += bytes.size()
			ps.packets_u += 1
	w.reset()


## Nach allen flush eines Takts: Ring leeren, Merklisten pflegen
func end_tick(now: int) -> void:
	_ticks += 1
	_ring_max = maxi(_ring_max, _n)
	_n = 0
	_ring.reset()
	if not _anon_alt.is_empty():
		_anon_alt.clear()   # Versus 0.9 (E1): Indizes gelten nur für diesen Takt
	_us_tick_max = maxi(_us_tick_max, _us_tick)
	_us_tick = 0
	if now >= _next_clean:
		_next_clean = now + CLEAN_MS
		_thr.clear()
		_thr_on.clear()
		for p in _peers.keys():
			var ps: PeerEv = _peers[p]
			for nid in ps.proj.keys():
				if now - int(ps.proj[nid]) > PROJ_FORGET_MS:
					ps.proj.erase(nid)


# ==============================================================================
#  HILFEN
# ==============================================================================

func _push(t: int, off: int, mode: int, owner: int, rel: bool, arg: int, margin: float, a: Vector3, b: Vector3, c: Vector3,
		np: int) -> void:
	if _n >= RING_MAX:
		_ring.pos = off   # zurücknehmen
		_ring_dropped += 1
		_act_id = 0
		_act_off = 0
		return
	var k := _n * MI
	if _mi.size() < k + MI:
		_mi.resize((_n + 256) * MI)
		_mf.resize((_n + 256) * MF)
	_mi[k] = t
	_mi[k + 1] = Time.get_ticks_msec()
	_mi[k + 2] = off
	_mi[k + 3] = _ring.pos - off
	_mi[k + 4] = mode
	_mi[k + 5] = owner
	_mi[k + 6] = 1 if rel else 0
	_mi[k + 7] = arg
	_mi[k + 8] = np
	_mi[k + 9] = _act_id    # Multiplayer Stufe 4: Akteur (nur mit fog gesetzt, sonst 0)
	_mi[k + 10] = _act_off
	_mi[k + 11] = only_player   # MP-PRÜFUNG (2026-11-30): nur an diesen Spieler (Startpaket), 0 = alle
	_act_id = 0
	_act_off = 0
	var f := _n * MF
	_mf[f] = margin
	_mf[f + 1] = a.x
	_mf[f + 2] = a.z
	_mf[f + 3] = b.x
	_mf[f + 4] = b.z
	_mf[f + 5] = c.x
	_mf[f + 6] = c.z
	_n += 1
	_rec[t] += 1


## Besitzer-Spieler des Schützen (nur Agenten; Gefolge, NPCs: 0)
func _owner(o) -> int:
	if typeof(o) != TYPE_OBJECT or not is_instance_valid(o):
		return 0
	var id := NetIds.of(o)
	if id == 0 or NetIds.kind_of(id) != NetIds.KIND_AGENT:
		return 0
	return Squads.player_of(o)


func _id_of(o) -> int:
	if typeof(o) == TYPE_INT:
		return o
	if typeof(o) != TYPE_OBJECT or not is_instance_valid(o):
		return 0
	return NetIds.of(o)


func _pos_of(o) -> Vector3:
	if typeof(o) == TYPE_OBJECT and is_instance_valid(o) and o is Node3D:
		return (o as Node3D).global_position
	return Vector3.INF


## Lage eines Props (Prop.position) bzw. Wagens (car.node) über die Netz-ID; INF = unbekannt
func _obj_pos(id: int) -> Vector3:
	var o := NetIds.find(id)
	if o == null:
		return Vector3.INF
	if o is Node3D:
		return (o as Node3D).global_position
	var p: Variant = o.get("position")
	if p is Vector3:
		return p
	var node: Variant = o.get("node")
	if node is Node3D and is_instance_valid(node):
		return (node as Node3D).global_position
	return Vector3.INF


## Grundflächen-Mitte eines Hauses (bld) bzw. einer Struktur über nid (ZERSTÖRUNG: Building.nid/Struct.nid), lazy
func _base_of(bld: bool, nid: int) -> Vector3:
	if not _pos_built:
		_pos_built = true
		if _destruction != null and is_instance_valid(_destruction):
			for pair in [["_buildings", _bld_pos], ["_structures", _str_pos]]:
				var list: Variant = _destruction.get(str(pair[0]))
				if not (list is Array):
					continue
				var into: Dictionary = pair[1]
				for b in list:
					if b == null:
						continue
					var id: Variant = b.get("nid")
					var base: Variant = b.get("base")
					if id != null and int(id) >= 0 and base is Vector3:
						into[int(id)] = base
	var v: Variant = (_bld_pos if bld else _str_pos).get(nid)
	return v if v is Vector3 else Vector3.INF


## Multiplayer Stufe 4 (2026-11-18): Akteur des nächsten _push merken – nur Agenten (nur sie stehen im VERSUS-Nebel).
## Versus 0.9 (E1) (2026-11-22): auch Figuren (Gefolge steht jetzt im Nebel; fog_hidden meldet NPCs nie verborgen). Nur mit fog gerufen.
func _actor(o, at: int) -> void:
	var id := _id_of(o)
	if id == 0:
		return
	# MP-PRÜFUNG (2026-11-30): ohne Arten-Filter – Spiel-IDs (bekehrte Passanten aus crowd.spawned) liefern KIND_NONE und blieben
	# sonst als Schützen sichtbar; fog_hidden meldet ohnehin nur Verborgene
	_act_id = id
	_act_off = at


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): OBJEKTE IM NEBEL – Wartelisten je Mitspieler (VERTRAG e1 5)
# ==============================================================================

## Typen 60–68 für diesen Mitspieler (nur mit fog.obj_hidden): true = jetzt senden. Platz-Typen eines für ihn verborgenen Objekts
## warten in Reihenfolge; wartet schon etwas von dem Objekt, wartet auch der neue Eintrag. *_GONE/WIRE_END gehen nur hinaus, wenn der
## Platz hinaus war (sonst still verworfen samt Wartendem); WIRE_CUT eines wartenden Drahts wartet mit (siehe Kopf).
func _obj_gate(ps: PeerEv, player: int, t: int, off: int, n: int, now: int) -> bool:
	var u0 := Time.get_ticks_usec()
	var oid := int(_ring.buf.decode_u32(off + 2))
	var ok := true
	if oid != 0:
		var gone := t == NetEvents.CHARGE_GONE or t == NetEvents.WIRE_END
		if gone or t == NetEvents.WIRE_CUT:
			if ps.obj_out.has(oid):
				if gone:
					ps.obj_out.erase(oid)
			elif ps.held.has(oid) and not gone:
				_hold(ps, oid, off, n, now)
				ok = false
			else:
				if ps.held.has(oid):
					var cnt := (ps.held[oid] as Array).size()
					_held_dropped += cnt
					ps.held_n -= cnt
					_held_n = maxi(0, _held_n - cnt)
					ps.held.erase(oid)
				_gone_dropped += 1
				ok = false
		elif ps.held.has(oid):
			_hold(ps, oid, off, n, now)
			ok = false
		elif not ps.obj_out.has(oid):
			if bool(fog.obj_hidden(player, oid)):
				_hold(ps, oid, off, n, now)
				ok = false
			else:
				ps.obj_out[oid] = true
	var us := Time.get_ticks_usec() - u0
	_us_hold += us
	_us_hold_max = maxi(_us_hold_max, us)
	return ok


## Versus 0.9 (E1) Nacharbeit (2026-11-22), Nebel-Lecks außerhalb des E1-Vertrags (nur mit fog, Koop: nie gerufen). id = Opfer bzw.
## Fahrgast (Spalte arg des Eintrags). 0 = für diesen Mitspieler weglassen, 1 = senden, 2 = senden mit QUIET.
## - HIT an einer Figur, die ihm gerade verborgen ist: weg (kein Blut, keine Blutspur am Trefferpunkt des Verborgenen; SHOT zeigt am
##   Körper ohnehin keinen Einschlag). Eigene Figuren und NPCs meldet fog_hidden nie verborgen.
## - LIFT_RIDE eines Verborgenen: weg (keine Türen, Anzeige, Buchung beim Gegner). Ging die Fahrt hinaus (lift_out), kommt ihr LIFT_END
##   immer – verborgen als QUIET –, damit der Mitspieler die Fahrt schließt; sonst geht LIFT_END nur an den, der den Fahrgast sieht.
func _fog_gate(ps: PeerEv, player: int, t: int, id: int) -> int:
	var hidden := bool(fog.fog_hidden(player, id))
	if t == NetEvents.HIT:
		return 0 if hidden else 1
	if t == NetEvents.LIFT_RIDE:
		if hidden:
			return 0
		ps.lift_out[id] = true
		return 1
	if ps.lift_out.has(id):
		ps.lift_out.erase(id)
		return 2 if hidden else 1
	return 0 if hidden else 1


## Versus 0.9 (E1) Nacharbeit (2026-11-22): neues Objekt (Ladung, Fernbombe, Draht) im Haken sofort einordnen – fog.obj_hidden ruft
## MatchVersus._obj_scan, der ein feindliches beim Host-Spieler (set_object_fogged) noch im Bild seiner Entstehung verbirgt (vorher erst
## im nächsten MatchVersus._process: ein Bild lang sichtbar, wenn es danach entstand). Nur mit fog; Rückgabe hier ohne Belang.
func _obj_birth(id: int) -> void:
	if id != 0 and fog != null and is_instance_valid(fog) and (fog as Object).has_method("obj_hidden"):
		fog.call("obj_hidden", Squads.LOCAL_PLAYER, id)


## Eintrag aus dem Ring in die Warteliste des Objekts kopieren (Typ-Byte ohne QUIET, Zeitpunkt für die Restzeit)
func _hold(ps: PeerEv, oid: int, off: int, n: int, now: int) -> void:
	var list: Variant = ps.held.get(oid)
	if list == null:
		list = []
		ps.held[oid] = list
	if (list as Array).size() >= HELD_MAX_OBJ or ps.held_n >= HELD_MAX_PEER:
		_held_dropped += 1
		return
	var e := _ring.buf.slice(off, off + n)
	e[0] = e[0] & NetEvents.TYPE_MASK
	(list as Array).append([e, now])
	ps.held_n += 1
	_held_n += 1
	_held_total += 1


## 5 Hz je Mitspieler: Objekte, die er jetzt sieht, mit allem Wartenden in einem zuverlässigen Bündel hinaus (QUIET: entdeckt, nicht
## gelegt – kein Legeton). CHARGE_PLACE: Restzeit um die Wartezeit gekürzt.
func _release_held(player: int, now: int) -> void:
	var ps: PeerEv = _peers.get(player)
	if ps == null or ps.held.is_empty() or now < ps.next_release:
		return
	var u0 := Time.get_ticks_usec()
	ps.next_release = now + RELEASE_MS
	var out: Array = []
	for oid in ps.held.keys():
		if bool(fog.obj_hidden(player, int(oid))):
			continue
		var list: Array = ps.held[oid]
		ps.held.erase(oid)
		ps.obj_out[oid] = true
		ps.held_n -= list.size()
		_held_n = maxi(0, _held_n - list.size())
		out.append_array(list)
	if not out.is_empty():
		var w := _out
		w.begin(_next_seq(ps, true), now)
		for item in out:
			var e: PackedByteArray = item[0]
			if w.pos + e.size() > REL_MAX:
				_send_out(ps, player, true)
				w.begin(_next_seq(ps, true), now)
			var at := w.pos
			var t := int(e[0]) & NetEvents.TYPE_MASK
			w.put_raw(e, t | NetEvents.QUIET, 0)
			if t == NetEvents.CHARGE_PLACE and e.size() >= NetEvents.SIZE[NetEvents.CHARGE_PLACE] and int(e[18]) != 255:
				var waited := roundi(float(now - int(item[1])) / 1000.0 / NetEvents.S_STEP)
				w.patch_u8(at + 18, maxi(0, int(e[18]) - waited))   # S8 „left“ (Stelle 18 im Eintrag)
			ps.sent[t] += 1
			_held_released += 1
		_send_out(ps, player, true)
	var us := Time.get_ticks_usec() - u0
	_us_hold += us
	_us_hold_max = maxi(_us_hold_max, us)
