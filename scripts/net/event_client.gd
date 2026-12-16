extends Node
## event_client.gd – EREIGNISBUS, SEITE DES MITSPIELERS (Multiplayer Stufe 3 (2026-11-18)). Knoten „NetEventsClient“, Kind
## von ReplicationClient, nur im Mehrspieler beim Mitspieler (replication_client lädt das Skript mit load(), nie preload).
## Vertrag: scratchpad mp3/VERTRAG.md 1.2, 2, 3, 9.1.
## - on_events(bytes, reliable): Bündel dekodieren (NetEvents.decode), jedes Ereignis mit seiner Host-Zeit t in die Warteschlange
##   (nach t geordnet, ≤ QUEUE_MAX). SOFORT laufen: Bit QUIET (nur Endzustand) und SHOT/BEAM/CHARGE/PROJ des EIGENEN Schützen
##   (Agent mit Squads.player_of == LOCAL_PLAYER: Klick → Schuss ohne den 100-ms-Puffer der Puppen).
## - _process (process_priority 99, also VOR dem Replikator mit 100): alles mit render_host_ms() >= t abspielen – bildgleich mit
##   den Puppen (Tod im selben Bild wie das DEAD-Bit). Älter als OLD_MS: Kosmetik weg, Zustand als QUIET anwenden.
##   Danach combat.net_step(delta) (Projektil-Bilder).
## - Darstellung über die net_*-Funktionen von KAMPF (combat.gd) und ZERSTÖRUNG (destruction.gd, props.gd), TOAST über
##   hud.notoriety_banner.post + sound_effects.play (gleicher Ton innerhalb SOUND_DEDUP_MS nur einmal). Fremde Funktionen
##   nur dynamisch (has_method einmal je Name geprüft). IDs über NetIds.find; unbekannte gezählt.
## Kein print je Bild (log_types: EINE Zeile je Typ beim ersten Auftreten), keine Zufallszahl, Dictionaries nur mit
## int-/String-Schlüsseln.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.6/8.1: Typen 50–83 an die Darstellungs-Funktionen der
## Sondersysteme (police_drones, spiders, dropships, garbage_trucks, combat und seine Kinder sentries/holes/domes/bubbles/razor/
## remote_bombs, interiors, PowerGrid.instance()). Alle Typen ≥ 50 sind Zustand außer SPIDER_STRIKE, SENTRY_SHOT, DOME_RIPPLE.
## Hat eine fremde Funktion weniger Parameter als hier übergeben, fallen die hinteren weg (_callf, z. B. ohne quiet).
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 4.2/6/9.1: Akteur 0 (Schütze im VERSUS-Nebel verborgen) wird
## ohne Schützen gezeichnet (Mündung und Ziel aus dem Ereignis; BEAM/CHARGE brauchen den Körper und fallen weg, gezählt anon_actor).
## DROP_PLACE/DROP_GONE → weapon_drops.net_place(d)/net_gone(id).
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 8.1: 86 VS_LOCK / 87 VS_WARN → main.net_match.net_on_event(type, d)
## (MatchVersus macht daraus warn_shown); 88 BEAM_ANON / 89 CHARGE_ANON → combat.net_show_beam_at / net_show_charge_at (Bild ohne
## Körper, Schlüssel = Ersatzschlüssel des Hosts). Die ANON-Typen sind Kosmetik (kein Zustand: alt = verworfen).
## EIN REGELWERK (E-R) (2026-11-23), Vertrag scratchpad er/VERTRAG.md 4.5/7: Warnungen und Rückblick gelten in jedem Modus. Ohne
## MatchVersus (Koop) gehen VS_LOCK/VS_WARN an main.combat_marks.net_on_event(type, d); ein TOAST mit dem Tonschlüssel RECAP_SOUND
## ("#recap") ist die Rückblick-Zeile eines eigenen Verlusts → main.combat_marks.net_recap(text) – kein Banner, kein Ton.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 7.4: G4 – je SHOT VOR der Verzweigung quiet/_own_shooter
## (eigene Schüsse außerhalb Sicht + 60 m kommen als QUIET) die Trefferbestätigung main.combat_marks.confirm_hit(victim, false): eigener
## Schütze, Opfer ≠ 0 und Agent, Opfer lebt (oder fiel gerade), Squads.hostile(Schütze, Opfer), Waffe mit Schaden > 0 (WeaponStats).
## KEINE SF-Bits (Kugeltreffer auf Figuren tragen nur SF_VICTIM, die Bits sind je Waffe anders belegt). Kopfton gibt es hier nicht (der
## Bus trägt keine Trefferzone). Stats confirms_rx.

const NetEvents = preload("res://scripts/net/net_events.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Squads = preload("res://scripts/net/squads.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Schaden der Waffe (G4)

const QUEUE_MAX := 512
const OLD_MS := 2000
const SOUND_DEDUP_MS := 500
const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"   # Multiplayer Stufe 3b: PowerGrid.instance() (statisch)
const RECAP_SOUND := "#recap"       # EIN REGELWERK (E-R) (2026-11-23): Spiegel von combat_marks.RECAP_SOUND (TOAST = Rückblick-Zeile)
const CONFIRM_FALL_MS := 300        # PARTEIEN + GEFUEHL (E2): ein Opfer, das so kurz vorher fiel, zählt noch als Treffer (G4)

## TEST: eine [NET]-Zeile je Ereignistyp beim ersten Abspielen
var log_types := false
## replication_client.on_manifest: Häuser/Strukturen gleich gezählt? Sonst BLD/STR/GLASS/COLLAPSE/Hausfeuer ignorieren.
var bld_ok := true

var _rep: Node = null
var _combat: Object = null
var _destruction: Object = null
var _props: Object = null
var _banner: Object = null
var _sfx: Object = null
var _has := {}                      # "Ziel:Methode" -> bool
var _queue: Array = []
var _sound_at := {}                 # Tonname -> ms
var _logged := {}                   # Typ -> true
var _rx := PackedInt32Array()
var _played := PackedInt32Array()
var _st := {"bundles_u": 0, "bundles_r": 0, "bytes_u": 0, "bytes_r": 0, "bad_bundles": 0, "dropped_old": 0,
		"dropped_full": 0, "unknown_ids": 0, "no_method": 0, "bld_skipped": 0, "late_n": 0, "late_total": 0, "late_max": 0,
		"immediate": 0, "own_shots": 0, "own_shot_last_ms": 0, "own_shot_us_max": 0, "queue_max": 0, "toasts": 0,
		"sounds": 0, "sounds_dedup": 0, "seq_gaps": 0, "anon_actor": 0, "marks_events": 0, "recaps": 0,
		"confirms_rx": 0, "confirms_no_marks": 0}
var _last_seq_u := -1
var _step_ok := -1                  # combat.net_step vorhanden? (-1 = noch nicht geprüft)
# Multiplayer Stufe 3b (2026-11-18): Module der Sondersysteme (untypisiert, dürfen fehlen)
var _drones: Object = null
var _spiders: Object = null
var _dropships: Object = null
var _trucks: Object = null
var _interiors: Object = null
var _sentries: Object = null
var _holes: Object = null
var _domes: Object = null
var _bubbles: Object = null
var _razor: Object = null
var _bombs: Object = null
var _grid_script: Script = null
var _argc := {}                     # "Ziel:Methode" -> Zahl der Parameter
var _drops: Object = null           # Multiplayer Stufe 4: weapon_drops (liegende Stücke)
var _main_ref: WeakRef = null       # Versus 0.9 (E1): main (net_match erst zur Laufzeit gelesen)


func _init() -> void:
	name = "NetEventsClient"
	process_priority = 99
	_rx.resize(NetEvents.TYPE_MAX)
	_played.resize(NetEvents.TYPE_MAX)


## replication_client.setup
func setup(main: Node, rep: Node) -> void:
	_rep = rep
	_combat = main.get("combat") as Object
	_destruction = _combat.get("destruction") as Object if _combat != null else null
	_props = _destruction.get("props") as Object if _destruction != null else null
	var hud: Variant = main.get("hud")
	_banner = (hud as Object).get("notoriety_banner") as Object if hud is Object else null
	_sfx = main.get("sfx") as Object
	NetEvents.weapon_ids()
	# Multiplayer Stufe 3b (2026-11-18)
	_drones = main.get("police_drones") as Object
	_spiders = main.get("spiders") as Object
	_dropships = main.get("dropships") as Object
	_trucks = main.get("garbage_trucks") as Object
	_interiors = main.get("interiors") as Object
	if _combat != null:
		_sentries = _combat.get("sentries") as Object
		_holes = _combat.get("holes") as Object
		_domes = _combat.get("domes") as Object
		_bubbles = _combat.get("bubbles") as Object
		_razor = _combat.get("razor") as Object
		_bombs = _combat.get("remote_bombs") as Object
	if ResourceLoader.exists(POWER_GRID_PATH):
		_grid_script = load(POWER_GRID_PATH) as Script
	_drops = main.get("weapon_drops") as Object   # Multiplayer Stufe 4 (2026-11-18)
	_main_ref = weakref(main)   # Versus 0.9 (E1) (2026-11-22): VS_LOCK/VS_WARN → main.net_match


func stats() -> Dictionary:
	var out := _st.duplicate()
	var rx := {}
	var pl := {}
	for t in NetEvents.TYPE_MAX:
		if _rx[t] > 0:
			rx[str(t)] = _rx[t]
		if _played[t] > 0:
			pl[str(t)] = _played[t]
	out["rx"] = rx
	out["played"] = pl
	out["late_ms"] = float(_st["late_total"]) / float(maxi(int(_st["late_n"]), 1))
	out["queue"] = _queue.size()
	out["bld_ok"] = bld_ok
	var missing: Array = []
	for k in _has.keys():
		if not bool(_has[k]):
			missing.append(k)
	out["missing_methods"] = missing
	return out


# ==============================================================================
#  EMPFANG
# ==============================================================================

## NetSession → ReplicationClient.on_events: ein Bündel (unzuverlässig Kanal 2 bzw. zuverlässig RPC _rpc_ev)
func on_events(bytes: PackedByteArray, reliable: bool) -> void:
	var list := NetEvents.decode(bytes)
	if list.is_empty():
		if bytes.size() > NetEvents.HEAD:
			_st["bad_bundles"] += 1
		return
	if reliable:
		_st["bundles_r"] += 1
		_st["bytes_r"] += bytes.size()
	else:
		_st["bundles_u"] += 1
		_st["bytes_u"] += bytes.size()
		var seq := NetEvents.seq_of(bytes)
		if _last_seq_u >= 0 and ((seq - _last_seq_u) & 0xFFFF) > 1 and ((seq - _last_seq_u) & 0xFFFF) < 0x8000:
			_st["seq_gaps"] += 1
		_last_seq_u = seq
	var now := Time.get_ticks_msec()
	for raw in list:
		var d: Dictionary = raw
		var t := int(d["type"])
		_rx[t] += 1
		d["rx"] = now
		d["rel"] = reliable
		if t == NetEvents.SHOT:
			_confirm_shot(t, d)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): G4 vor quiet/_own_shooter (_play macht aus den IDs Knoten)
		if bool(d["quiet"]):
			_st["immediate"] += 1
			_play(d)
		elif _own_shooter(t, d):
			_st["immediate"] += 1
			var u0 := Time.get_ticks_usec()
			_play(d)
			if t == NetEvents.SHOT or t == NetEvents.BEAM:
				_st["own_shots"] += 1
				_st["own_shot_last_ms"] = now
				_st["own_shot_us_max"] = maxi(int(_st["own_shot_us_max"]), Time.get_ticks_usec() - u0)
		else:
			_enqueue(d)


## SHOT/BEAM/CHARGE/PROJ eines eigenen Agenten?
func _own_shooter(t: int, d: Dictionary) -> bool:
	if t != NetEvents.SHOT and t != NetEvents.BEAM and t != NetEvents.CHARGE and t != NetEvents.PROJ:
		return false
	var sid := int(d.get("shooter", 0))
	if sid == 0 or NetIds.kind_of(sid) != NetIds.KIND_AGENT:
		return false
	var a := NetIds.find(sid)
	return a != null and Squads.player_of(a) == Squads.LOCAL_PLAYER


## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 7.4: Trefferbestätigung eines eigenen Schusses (G4) – sofort beim Empfang, nur Anzeige
func _confirm_shot(t: int, d: Dictionary) -> void:
	var vid := int(d.get("victim", 0))
	if vid == 0 or NetIds.kind_of(vid) != NetIds.KIND_AGENT or not _own_shooter(t, d):
		return
	var victim := NetIds.find(vid)
	var shooter := NetIds.find(int(d.get("shooter", 0)))
	if victim == null or shooter == null or not is_instance_valid(victim) or not is_instance_valid(shooter):
		return
	if victim.get("is_dead") == true and not _just_fell(victim):
		return
	if not Squads.hostile(shooter, victim):
		return
	if float(WeaponStats.of(String(d.get("weapon", ""))).get("damage", 0.0)) <= 0.0:
		return   # z. B. Repulsor (Schaden 0,0): stößt nur
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var marks: Variant = (main as Object).get("combat_marks") if main is Object and is_instance_valid(main) else null
	if marks is Object and is_instance_valid(marks) and (marks as Object).has_method("confirm_hit"):
		(marks as Object).call("confirm_hit", vid, false)
		_st["confirms_rx"] += 1
	else:
		_st["confirms_no_marks"] += 1


## Fiel das Opfer gerade erst (Todeszeit der Puppe, walker._net_dead_ms, höchstens CONFIRM_FALL_MS alt)?
func _just_fell(victim: Object) -> bool:
	var ms: Variant = victim.get("_net_dead_ms")
	return ms != null and int(ms) > 0 and Time.get_ticks_msec() - int(ms) <= CONFIRM_FALL_MS


func _enqueue(d: Dictionary) -> void:
	var t := int(d["t"])
	var i := _queue.size()
	while i > 0 and int((_queue[i - 1] as Dictionary)["t"]) > t:
		i -= 1
	_queue.insert(i, d)
	while _queue.size() > QUEUE_MAX:
		var old: Dictionary = _queue.pop_front()
		_st["dropped_full"] += 1
		if _is_state(int(old["type"])):
			old["quiet"] = true
			_play(old)
	_st["queue_max"] = maxi(int(_st["queue_max"]), _queue.size())


## Zustand (muss ankommen, notfalls ohne Bild) statt Kosmetik. Multiplayer Stufe 3b: Typen ≥ 50 Zustand außer drei Kosmetik-Typen
static func _is_state(t: int) -> bool:
	if t >= NetEvents.DRONE_SPAWN:
		return t != NetEvents.SPIDER_STRIKE and t != NetEvents.SENTRY_SHOT and t != NetEvents.DOME_RIPPLE \
				and t != NetEvents.BEAM_ANON and t != NetEvents.CHARGE_ANON   # Versus 0.9 (E1): ANON-Typen sind Kosmetik
	return t == NetEvents.DEATH or t == NetEvents.BURN or t == NetEvents.TOAST or t >= NetEvents.BLD_HIT


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(delta: float) -> void:
	if not _queue.is_empty():
		var now := Time.get_ticks_msec()
		var rt := 0
		if _rep != null and is_instance_valid(_rep):
			rt = int(_rep.call("render_host_ms"))
		while not _queue.is_empty():
			var d: Dictionary = _queue[0]
			var t := int(d["t"])
			if rt == 0 or rt < t:
				if now - int(d["rx"]) <= OLD_MS:
					break
				_queue.pop_front()
				if _is_state(int(d["type"])):
					d["quiet"] = int(d["type"]) != NetEvents.TOAST and int(d["type"]) != NetEvents.DEATH
					_play(d)
				else:
					_st["dropped_old"] += 1
				continue
			_queue.pop_front()
			var late := rt - t
			_st["late_n"] += 1
			_st["late_total"] += late
			_st["late_max"] = maxi(int(_st["late_max"]), late)
			_play(d)
	if _step_ok < 0:
		_step_ok = 1 if _ok(_combat, "c", "net_step") else 0
	if _step_ok == 1 and is_instance_valid(_combat):
		_combat.call("net_step", delta)


# ==============================================================================
#  DARSTELLUNG
# ==============================================================================

func _play(d: Dictionary) -> void:
	var t := int(d["type"])
	var quiet := bool(d["quiet"])
	if log_types and not _logged.has(t):
		_logged[t] = true
		print("[NET] Ereignis %d zum ersten Mal gespielt" % t)
	match t:
		NetEvents.SHOT:
			if not _ok(_combat, "c", "net_show_shot"):
				return
			if int(d["shooter"]) == 0:
				_st["anon_actor"] += 1   # Multiplayer Stufe 4: Akteur 0 – Schuss ohne Schützen (net_show_shot kommt ohne aus)
			d["shooter"] = _obj(int(d["shooter"]))
			d["victim"] = _obj(int(d["victim"]))
			_combat.call("net_show_shot", d)
		NetEvents.BEAM:
			if not _ok(_combat, "c", "net_show_beam"):
				return
			_combat.call("net_show_beam", _obj(int(d["shooter"])), d["weapon"], d["on"], d["to"])
		NetEvents.CHARGE:
			if not _ok(_combat, "c", "net_show_charge"):
				return
			var sh := _obj(int(d["shooter"]))
			if sh == null:
				if int(d["shooter"]) == 0:
					_st["anon_actor"] += 1   # Multiplayer Stufe 4: Ladung eines Verborgenen – kein Körper, kein Bild
				return
			_combat.call("net_show_charge", sh, d["level"])
		NetEvents.PROJ:
			if not _ok(_combat, "c", "net_proj_start"):
				return
			d["shooter"] = _obj(int(d["shooter"]))
			_combat.call("net_proj_start", d)
		NetEvents.PROJ_STEER:
			if _ok(_combat, "c", "net_proj_steer"):
				_combat.call("net_proj_steer", d["nid"], d["pos"], d["dir"])
		NetEvents.PROJ_END:
			if _ok(_combat, "c", "net_proj_end"):
				_combat.call("net_proj_end", d["nid"], d["pos"], d["flags"])
		NetEvents.EXPLODE:
			if _ok(_combat, "c", "net_show_explosion"):
				_combat.call("net_show_explosion", d["pos"], d["radius"], d["quality"], d["flags"])
		NetEvents.HIT:
			var v := _obj(int(d["victim"]))
			if v == null or not _ok(_combat, "c", "net_show_hit"):
				return
			_combat.call("net_show_hit", v, d["point"], d["dir"], d["damage"], d["kind"])
		NetEvents.DEATH:
			var v := _obj(int(d["victim"]))
			if v == null or not _ok(_combat, "c", "net_show_death"):
				return
			_combat.call("net_show_death", v, d["hit"], d["flags"], _obj(int(d["shooter"])))
		NetEvents.BURN:
			var v := _obj(int(d["victim"]))
			if v == null or not _ok(_combat, "c", "net_show_burn"):
				return
			_combat.call("net_show_burn", v, d["seconds"])
		NetEvents.FX:
			if not _ok(_combat, "c", "net_show_fx"):
				return
			_combat.call("net_show_fx", d["code"], d["pos"], d["a"], d["b"], _obj(int(d["obj"])))
		NetEvents.BLD_HIT:
			if _bld_check() and _ok(_destruction, "d", "net_building_hit"):
				_destruction.call("net_building_hit", d["bidx"], d["health"], d["soot"], d["at"], d["radius"], quiet)
		NetEvents.FIRE:
			if int(d["owner_kind"]) != 0 and not _bld_check():
				return
			if _ok(_destruction, "d", "net_fire"):
				_destruction.call("net_fire", d["owner_kind"], d["owner_index"], d["pos"], d["size"], d["life"], quiet)
		NetEvents.COLLAPSE:
			if _bld_check() and _ok(_destruction, "d", "net_collapse"):
				_destruction.call("net_collapse", d["bidx"], d["mode"], d["dir"], quiet)
		NetEvents.STR_HIT:
			if _bld_check() and _ok(_destruction, "d", "net_struct_hit"):
				_destruction.call("net_struct_hit", d["sidx"], d["health"], d["at"], d["normal"], d["flags"], quiet)
		NetEvents.STR_DESTROY:
			if _bld_check() and _ok(_destruction, "d", "net_struct_destroy"):
				_destruction.call("net_struct_destroy", d["sidx"], d["mode"], quiet)
		NetEvents.GLASS:
			if _bld_check() and _ok(_destruction, "d", "net_glass"):
				_destruction.call("net_glass", d["bidx"], d["at"], d["normal"], d["shards"], quiet)
		NetEvents.PROP_HIT:
			var pr := _obj(int(d["prop"]))
			if pr == null or not _ok(_props, "p", "net_prop_hit"):
				return
			_props.call("net_prop_hit", pr, d["at"])
		NetEvents.PROP_DESTROY:
			var pr := _obj(int(d["prop"]))
			if pr == null or not _ok(_props, "p", "net_prop_destroy"):
				return
			_props.call("net_prop_destroy", pr, d["dir"], d["flags"], quiet)
		NetEvents.PROP_IGNITE:
			var pr := _obj(int(d["prop"]))
			if pr == null or not _ok(_props, "p", "net_prop_ignite"):
				return
			_props.call("net_prop_ignite", pr, quiet)
		NetEvents.CAR_STATE:
			var car := _obj(int(d["car"]))
			if car == null or not _ok(_destruction, "d", "net_car_state"):
				return
			_destruction.call("net_car_state", car, d["stage"], quiet)
		NetEvents.TOAST:
			_toast(d)
		# --- Versus 0.9 (E1) (2026-11-22): Warnungen an MatchVersus, Strahl/Ladung verborgener Schützen ohne Körper ---
		NetEvents.VS_LOCK, NetEvents.VS_WARN:
			var m: Object = _net_match()
			if m == null:
				# EIN REGELWERK (E-R) (2026-11-23): ohne MatchVersus (Koop) zeigt CombatMarks die Warnung
				var cm: Object = _combat_marks()
				if cm == null or not cm.has_method("net_on_event"):
					_st["no_method"] += 1
					return
				cm.call("net_on_event", t, d)
				_st["marks_events"] += 1
			else:
				m.call("net_on_event", t, d)
		NetEvents.BEAM_ANON:
			if not _ok(_combat, "c", "net_show_beam_at"):
				return
			_combat.call("net_show_beam_at", int(d["key"]), String(d["weapon"]), bool(d["on"]), d["from"], d["to"])
		NetEvents.CHARGE_ANON:
			if not _ok(_combat, "c", "net_show_charge_at"):
				return
			_combat.call("net_show_charge_at", int(d["key"]), float(d["level"]), d["at"])
		_:
			if t < NetEvents.DRONE_SPAWN or not _play_3b(t, d, quiet):
				return
	_played[t] += 1


## Multiplayer Stufe 3b (2026-11-18): Typen 50–83 (VERTRAG mp3b 3.6, Ziel-Funktionen 8.1). false = nicht gespielt (Modul/
## Funktion fehlt, Objekt unbekannt).
func _play_3b(t: int, d: Dictionary, quiet: bool) -> bool:
	match t:
		NetEvents.DRONE_SPAWN:
			if not _ok(_drones, "dr", "net_spawn"):
				return false
			_callf(_drones, "dr", "net_spawn", [int(d["id"]), d["pos"], d["yaw"], d["crew"], d["flags"]])
		NetEvents.DRONE_GONE:
			if not _ok(_drones, "dr", "net_gone"):
				return false
			_callf(_drones, "dr", "net_gone", [int(d["id"]), d["why"], quiet])
		NetEvents.SPIDER_SPAWN:
			if not _ok(_spiders, "sp", "net_spawn"):
				return false
			_spiders.call("net_spawn", d)
		NetEvents.SPIDER_STRIKE:
			var s := _obj(int(d["id"]))
			if s == null or not _ok(_spiders, "sp", "net_strike"):
				return false
			_spiders.call("net_strike", s, d["leg"], d["tip"])
		NetEvents.SPIDER_DIE:
			var s := _obj(int(d["id"]))
			if s == null or not _ok(_spiders, "sp", "net_die"):
				return false
			_callf(_spiders, "sp", "net_die", [s, quiet])
		NetEvents.SPIDER_GONE:
			if not _ok(_spiders, "sp", "net_gone"):
				return false
			_callf(_spiders, "sp", "net_gone", [int(d["id"])])
		NetEvents.SENTRY_SPAWN:
			if not _ok(_sentries, "se", "net_spawn"):
				return false
			d["owner_id"] = int(d["owner"])
			d["owner"] = _obj(int(d["owner"]))
			_sentries.call("net_spawn", d)
		NetEvents.SENTRY_STATE:
			if not _ok(_sentries, "se", "net_state"):
				return false
			_callf(_sentries, "se", "net_state", [int(d["id"]), d["state"], d["timer"], quiet])
		NetEvents.SENTRY_SHOT:
			var s := _obj(int(d["id"]))
			if s == null or not _ok(_sentries, "se", "net_shot"):
				return false
			_sentries.call("net_shot", s, d["barrel"], d["end"], d["flags"])
		NetEvents.CHARGE_PLACE:
			if not _ok(_combat, "c", "net_charge_place"):
				return false
			d["placer_id"] = int(d["placer"])
			d["placer"] = _obj(int(d["placer"]))
			_combat.call("net_charge_place", d)
		NetEvents.CHARGE_GONE:
			var known: Variant = false
			if _ok(_combat, "c", "net_charge_gone"):
				known = _callf(_combat, "c", "net_charge_gone", [int(d["id"]), d["why"]])
			if not (known is bool and bool(known)):
				if not _ok(_bombs, "rb", "net_gone"):
					return false
				_bombs.call("net_gone", int(d["id"]))
		NetEvents.BOMB_PLACE:
			if not _ok(_bombs, "rb", "net_place"):
				return false
			d["placer_id"] = int(d["placer"])
			d["placer"] = _obj(int(d["placer"]))
			d["host_id"] = int(d["host"])
			d["host"] = _obj(int(d["host"])) if int(d["host_kind"]) != 0 else null
			if int(d["host_kind"]) != 0 and d["host"] == null:
				return false   # Träger unbekannt: zählt _obj
			_bombs.call("net_place", d)
		NetEvents.WIRE_BEGIN:
			if not _ok(_razor, "rz", "net_begin"):
				return false
			_razor.call("net_begin", int(d["id"]), _obj(int(d["agent"])), d["at"])
		NetEvents.WIRE_SEG:
			if not _ok(_razor, "rz", "net_seg"):
				return false
			_razor.call("net_seg", int(d["id"]), d["a"], d["b"])
		NetEvents.WIRE_CUT:
			if not _ok(_razor, "rz", "net_cut"):
				return false
			_razor.call("net_cut", int(d["id"]), d["index"])
		NetEvents.WIRE_DONE:
			if not _ok(_razor, "rz", "net_done"):
				return false
			_razor.call("net_done", int(d["id"]), d["at"])
		NetEvents.WIRE_END:
			# Ein Typ für zwei Drähte: zuerst der gelegte (combat, Rückgabe true = kannte die ID), sonst der gezogene (razor)
			var done: Variant = false
			if _combat != null and is_instance_valid(_combat) and _combat.has_method("net_wire_end"):
				done = _combat.call("net_wire_end", int(d["id"]))
			if not (done is bool and bool(done)):
				if not _ok(_razor, "rz", "net_end"):
					return false
				_razor.call("net_end", int(d["id"]))
		NetEvents.WIRE_LAY:
			if not _ok(_combat, "c", "net_wire_lay"):
				return false
			_combat.call("net_wire_lay", d)
		NetEvents.HOLE_FIRE:
			if not _ok(_holes, "ho", "net_fire"):
				return false
			d["shooter_id"] = int(d["shooter"])
			d["shooter"] = _obj(int(d["shooter"]))
			_holes.call("net_fire", d)
		NetEvents.HOLE_END:
			if not _ok(_holes, "ho", "net_end"):
				return false
			_holes.call("net_end", int(d["id"]))
		NetEvents.DOME:
			if not _ok(_domes, "do", "net_spawn"):
				return false
			_domes.call("net_spawn", d)
		NetEvents.DOME_RIPPLE:
			if not _ok(_domes, "do", "net_ripple"):
				return false
			_domes.call("net_ripple", int(d["id"]), d["at"])
		NetEvents.DOME_END:
			if not _ok(_domes, "do", "net_end"):
				return false
			_domes.call("net_end", int(d["id"]))
		NetEvents.BUBBLE:
			if not _ok(_bubbles, "bu", "net_spawn"):
				return false
			_bubbles.call("net_spawn", d)
		NetEvents.BUBBLE_END:
			if not _ok(_bubbles, "bu", "net_end"):
				return false
			_bubbles.call("net_end", int(d["id"]))
		NetEvents.SHUTTLE_SPAWN:
			if not _ok(_dropships, "ds", "net_spawn"):
				return false
			_dropships.call("net_spawn", d)
		NetEvents.SHUTTLE_GONE:
			if not _ok(_dropships, "ds", "net_gone"):
				return false
			_dropships.call("net_gone", int(d["id"]))
		NetEvents.TRUCK_BEAM:
			var car := _obj(int(d["car"]))
			if car == null or not _ok(_trucks, "gt", "net_beam"):
				return false
			_trucks.call("net_beam", car, d["at"], d["time"])
		NetEvents.TRUCK_BEAM_END:
			var car := _obj(int(d["car"]))
			if car == null or not _ok(_trucks, "gt", "net_beam_end"):
				return false
			_trucks.call("net_beam_end", car)
		NetEvents.LIFT_RIDE:
			var w := _obj(int(d["walker"]))
			if w == null or not _ok(_interiors, "in", "net_ride"):
				return false
			_interiors.call("net_ride", w, d["entry_index"], d["from"], d["to"], d["duration_ms"], d["shared"])
		NetEvents.LIFT_END:
			var w := _obj(int(d["walker"]))
			if w == null or not _ok(_interiors, "in", "net_ride_end"):
				return false
			_interiors.call("net_ride_end", w, d["arrived"])
		NetEvents.POWER:
			var grid := _power_grid()
			if not _ok(grid, "pg", "net_set_state"):
				return false
			_callf(grid, "pg", "net_set_state", [d["index"], d["state"], quiet])
		# --- Multiplayer Stufe 4 (2026-11-18): liegende Stücke (WIRTSCHAFT weapon_drops) ---
		NetEvents.DROP_PLACE:
			if not _ok(_drops, "wd", "net_place"):
				return false
			_drops.call("net_place", d)
		NetEvents.DROP_GONE:
			if not _ok(_drops, "wd", "net_gone"):
				return false
			_drops.call("net_gone", int(d["id"]))
		_:
			return false
	return true


## Versus 0.9 (E1) (2026-11-22): main.net_match mit net_on_event (MatchVersus) oder null (Koop, vor GO, schon abgebaut)
func _net_match() -> Object:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	if main == null or not is_instance_valid(main):
		return null
	var m: Variant = (main as Object).get("net_match")
	if m == null or not is_instance_valid(m) or not (m as Object).has_method("net_on_event"):
		return null
	return m as Object


## EIN REGELWERK (E-R) (2026-11-23): main.combat_marks (CombatMarks, in jedem Spiel) oder null
func _combat_marks() -> Object:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	if main == null or not is_instance_valid(main):
		return null
	var cm: Variant = (main as Object).get("combat_marks")
	if cm == null or not is_instance_valid(cm):
		return null
	return cm as Object


## PowerGrid.instance() (statisch; null ohne Stromnetz)
func _power_grid() -> Object:
	if _grid_script == null:
		return null
	var g: Variant = _grid_script.call("instance")
	return g as Object if g is Object and is_instance_valid(g) else null


## Aufruf mit so vielen Argumenten, wie die fremde Funktion Parameter hat (hintere fallen weg; Zahl je Ziel/Name gemerkt)
func _callf(target: Object, tag: String, method: String, args: Array) -> Variant:
	var key := tag + ":" + method
	var n: Variant = _argc.get(key)
	if n == null:
		n = target.get_method_argument_count(method)
		_argc[key] = n
	if int(n) >= 0 and int(n) < args.size():
		return target.callv(method, args.slice(0, int(n)))
	return target.callv(method, args)


func _toast(d: Dictionary) -> void:
	var target := int(d.get("player", 0))
	if target != 0 and target != Squads.LOCAL_PLAYER:
		return
	_st["toasts"] += 1
	var text := str(d.get("text", ""))
	var sound := str(d.get("sound", ""))
	if sound == RECAP_SOUND:
		# EIN REGELWERK (E-R) (2026-11-23): Rückblick-Zeile eines eigenen Verlusts (Host: CombatMarks → post_for) – kein Banner, kein Ton
		var cm: Object = _combat_marks()
		if cm != null and cm.has_method("net_recap"):
			cm.call("net_recap", text)
			_st["recaps"] += 1
		else:
			_st["no_method"] += 1
		return
	if text != "" and _banner != null and is_instance_valid(_banner) and _banner.has_method("post"):
		_banner.call("post", text, d["color"], maxf(float(d["seconds"]), 0.5))
	if sound != "" and _sfx != null and is_instance_valid(_sfx) and _sfx.has_method("play"):
		var now := Time.get_ticks_msec()
		if now - int(_sound_at.get(sound, -100000)) < SOUND_DEDUP_MS:
			_st["sounds_dedup"] += 1
			return
		_sound_at[sound] = now
		_sfx.call("play", sound)
		_st["sounds"] += 1


func _bld_check() -> bool:
	if not bld_ok:
		_st["bld_skipped"] += 1
	return bld_ok


## Objekt zur Netz-ID; null bei 0 oder unbekannt (gezählt)
func _obj(id: int) -> Object:
	if id == 0:
		return null
	var o := NetIds.find(id)
	if o == null or (o is Node and (o as Node).is_queued_for_deletion()):
		_st["unknown_ids"] += 1
		return null
	return o


## Methode vorhanden? (einmal je Ziel und Name geprüft; fehlend gezählt)
func _ok(target: Object, tag: String, method: String) -> bool:
	var key := tag + ":" + method
	var have: Variant = _has.get(key)
	if have == null:
		have = target != null and is_instance_valid(target) and target.has_method(method)
		_has[key] = have
		if not bool(have):
			print("[NET] Ereignis-Darstellung fehlt: %s" % key)
	if not bool(have):
		_st["no_method"] += 1
		return false
	return is_instance_valid(target)
