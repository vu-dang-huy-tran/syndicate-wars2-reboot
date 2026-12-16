extends RefCounted
## net_events.gd – EREIGNIS-FORMAT (Multiplayer Stufe 3 (2026-11-18)). Host → Mitspieler je Replikator-Takt EIN Bündel
## unzuverlässig (send_bytes, Kanal NetSession.CHANNEL_SNAP, Kennbyte 0x45 statt 0x53 der Schnappschüsse) und EIN Bündel
## zuverlässig (RPC NetSession._rpc_ev, Kanal 0). Binär, little-endian (PackedByteArray.encode_*/decode_*).
## Vertrag: scratchpad mp3/VERTRAG.md 2.2/2.3. Nur im Mehrspieler geladen (event_host.gd / event_client.gd per load()).
## - Kopf 8 B: u8 magic 0x45 · u8 version · u16 seq · u32 host_ms_base. Danach Einträge: u8 type (Bit 7 = QUIET) · u8 dt (ms
##   seit Basis, geklemmt 255) · Nutzlast nach Tabelle 2.3.
## - P6 = Lage 3×s16 (x/z × 0,02 m, y × 0,01 m – genau NetSnapshot), N2 = Richtung u8 Gier (atan2(x, z), 2π/256) + s8 Neigung
##   (×(π/2)/127), ID = u32 net_id (0 = keiner), W = u8 Index in weapon_ids() (255 = unbekannt).
## - ABWEICHUNG vom Vertrag (BUS entscheidet, Kodierung ist nur hier): Radius von EXPLODE und BLD_HIT in Schritten von 0,25 m
##   (u8 bis 63,75 m – eine Atombombe passt), FIRE ist 13 B (Tabelle nannte 14; die Felder ergeben 13).
## SCHREIBEN über ein Schreiber-Objekt (new(): Puffer + Schreibstelle als Felder, wiederverwendet, wächst bei Bedarf). Der
## Host nutzt EINEN Schreiber als Ring (Einträge eines Takts, dt noch 0) und je Mitspieler einen zweiten für die Bündel
## (copy_entry patcht type/dt). LESEN statisch: decode(bytes) → Array kleiner Dictionaries (nur beim Mitspieler).
## Kein Knoten, keine Zufallszahl, kein print.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.6: Typen 50–83 für die Sondersysteme (Drohnen,
## Spinnen, Wachroboter, Ladungen/Fernbomben, Drähte, Schwarze Löcher, Kuppel, Zeitblase, Shuttles, Müllstrahl, Aufzug, Strom).
## S8 = u8 Sekunden × 0,25, R8 = u8 Radius × 0,25 m, Gier u8 über 2π. VERSION bleibt 1 (Typen nur hinzugefügt, PROTOCOL 4).
## ABWEICHUNG: SPIDER_SPAWN ist 14 B (Tabelle nannte 15; die Felder ergeben 14).
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 6/9.1: DROP_PLACE 84 (liegende Waffe/Koffer, Texte veränderlich)
## und DROP_GONE 85 für weapon_drops; patch_u32 überschreibt im Bündel eine ID (VERSUS-Nebel: Akteur 0). VERSION bleibt 1.
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 8.1: 86 VS_LOCK (Gewehr-LOCK, zuverlässig an den Besitzer des Ziels),
## 87 VS_WARN (MISSILE INBOUND, ebenso), 88 BEAM_ANON / 89 CHARGE_ANON (Strahl/Ladung eines für den Empfänger verborgenen Schützen mit
## ERSATZSCHLÜSSEL statt NetId und eigener Lage; unzuverlässig, Kosmetik). TYPE_MAX bleibt 96, VERSION bleibt 1 (PROTOCOL 7 setzt ABLAUF).

const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

const MAGIC := 0x45
const VERSION := 1
const HEAD := 8
const MAX_UNRELIABLE := 1150        # wie NetSnapshot.MAX_PACKET: jedes unzuverlässige Paket für sich lesbar
const QUIET := 0x80                 # Bit 7 im Typ-Byte: nur Endzustand, ohne Fx/Ton/Animation
const TYPE_MASK := 0x7F

## Typen (Tabelle 2.3)
const SHOT := 1
const BEAM := 2
const CHARGE := 3
const PROJ := 4
const PROJ_STEER := 5
const PROJ_END := 6
const EXPLODE := 7
const HIT := 8
const DEATH := 9
const BURN := 10
const FX := 11
const BLD_HIT := 20
const FIRE := 21
const COLLAPSE := 22
const STR_HIT := 23
const STR_DESTROY := 24
const GLASS := 25
const PROP_HIT := 26
const PROP_DESTROY := 27
const PROP_IGNITE := 28
const CAR_STATE := 29
const TOAST := 40
## Multiplayer Stufe 3b (2026-11-18): Sondersysteme (Tabelle 3.6)
const DRONE_SPAWN := 50
const DRONE_GONE := 51
const SPIDER_SPAWN := 52
const SPIDER_STRIKE := 53
const SPIDER_DIE := 54
const SPIDER_GONE := 55
const SENTRY_SPAWN := 56
const SENTRY_STATE := 57
const SENTRY_SHOT := 58
const CHARGE_PLACE := 60
const CHARGE_GONE := 61
const BOMB_PLACE := 62
const WIRE_BEGIN := 63
const WIRE_SEG := 64
const WIRE_CUT := 65
const WIRE_DONE := 66
const WIRE_END := 67
const WIRE_LAY := 68
const HOLE_FIRE := 70
const HOLE_END := 71
const DOME := 72
const DOME_RIPPLE := 73
const DOME_END := 74
const BUBBLE := 75
const BUBBLE_END := 76
const SHUTTLE_SPAWN := 77
const SHUTTLE_GONE := 78
const TRUCK_BEAM := 79
const TRUCK_BEAM_END := 80
const LIFT_RIDE := 81
const LIFT_END := 82
const POWER := 83
## Multiplayer Stufe 4 (2026-11-18): liegende Stücke (weapon_drops.net_bus → event_host.drop_place/drop_gone)
const DROP_PLACE := 84
const DROP_GONE := 85
## Versus 0.9 (E1) (2026-11-22): Warnungen und anonyme Strahlen (Tabelle 8.1)
const VS_LOCK := 86
const VS_WARN := 87
const BEAM_ANON := 88
const CHARGE_ANON := 89
const WK_MISSILE := 1               # VS_WARN Art: 1 = MISSILE INBOUND (E1 einzige Art; LOCK läuft über VS_LOCK)
const TYPE_MAX := 96                # Zähler-Arrays je Typ (Stufe 3b: 64 → 96)
const SENTRY_SPAWN_MIN := 25        # SENTRY_SPAWN ohne Fraktionstext
const DROP_PLACE_MIN := 17          # Multiplayer Stufe 4: DROP_PLACE ohne Kennung und Marke
const DROP_TEXT_MAX := 48           # ... Kennung (Waffe/Koffer) und Marke (Drop.tag) je höchstens so viele UTF-8-Bytes
const DF_DROP_FIXED := 1            # DROP_PLACE-Bit: festes Stück
const FACTION_MAX := 32             # SENTRY_SPAWN: Fraktion höchstens so viele UTF-8-Bytes
const S_STEP := 0.25                # S8: Sekunden je Schritt (0..63,75 s)
const SPIN_STEP := 64.0             # HOLE_FIRE: Drehsinn s8 × 1/64
const TEAMS := ["", "hostile", "neutral"]   # SPIDER_SPAWN: Team-Code ↔ Spider.team

## Größe je Eintrag inkl. 2 B Eintragskopf (DEATH ohne Geschwindigkeit; mit +3; TOAST veränderlich)
const SIZE := {SHOT: 27, BEAM: 14, CHARGE: 7, PROJ: 23, PROJ_STEER: 12, PROJ_END: 11, EXPLODE: 11, HIT: 16, DEATH: 22,
		BURN: 7, FX: 15, BLD_HIT: 13, FIRE: 13, COLLAPSE: 7, STR_HIT: 14, STR_DESTROY: 5, GLASS: 13, PROP_HIT: 12,
		PROP_DESTROY: 9, PROP_IGNITE: 6, CAR_STATE: 7,
		DRONE_SPAWN: 15, DRONE_GONE: 7, SPIDER_SPAWN: 14, SPIDER_STRIKE: 13, SPIDER_DIE: 6, SPIDER_GONE: 6,
		SENTRY_SPAWN: SENTRY_SPAWN_MIN, SENTRY_STATE: 9, SENTRY_SHOT: 14, CHARGE_PLACE: 19, CHARGE_GONE: 7, BOMB_PLACE: 24,
		WIRE_BEGIN: 16, WIRE_SEG: 18, WIRE_CUT: 8, WIRE_DONE: 12, WIRE_END: 6, WIRE_LAY: 19, HOLE_FIRE: 26, HOLE_END: 6,
		DOME: 15, DOME_RIPPLE: 12, DOME_END: 6, BUBBLE: 22, BUBBLE_END: 6, SHUTTLE_SPAWN: 20, SHUTTLE_GONE: 6,
		TRUCK_BEAM: 13, TRUCK_BEAM_END: 6, LIFT_RIDE: 13, LIFT_END: 7, POWER: 5,
		DROP_PLACE: DROP_PLACE_MIN, DROP_GONE: 7,   # Multiplayer Stufe 4: DROP_PLACE veränderlich (Texte)
		VS_LOCK: 17, VS_WARN: 15, BEAM_ANON: 20, CHARGE_ANON: 13}   # Versus 0.9 (E1) (2026-11-22)
const TEXT_MAX := 120               # TOAST: Text und Tonname je höchstens so viele UTF-8-Bytes

## SHOT-Bits (F8)
const SF_HIT := 1
const SF_HOLE := 2
const SF_GLASS := 4
const SF_WATER := 8
const SF_RICOCHET := 16
const SF_LASER_CONE := 32
const SF_VICTIM := 64
## DEATH-Bits
const DF_PLUNGE := 1
const DF_VELOCITY := 2
const DF_FREEZE := 4
const DF_STAIRS := 8
## EXPLODE-Bits
const XF_CRATER := 1
const XF_SOUND := 2
const XF_NUKE := 4
const XF_ION := 8
## FX-Codes (2.3)
const FX_CHAR := 1
const FX_SMOKE := 2
const FX_GAS := 3
const FX_HEAL := 4
const FX_BLOOD_BURST := 5
const FX_SPARKS := 6
const FX_ION := 7
const FX_SCORCH := 8
const FX_DISSOLVE := 9
const FX_RELIABLE := 128            # Codes ab hier zuverlässig (frei für 3b)
## Projektil-Art
const PK_ROCKET := 0
const PK_GRENADE := 1

## kind (HIT/DEATH): Code ↔ walker-Text
const KINDS := ["bullet", "blast", "nuke", "fire", "car", "collapse", "fall", "dissolve", "stab", "shock"]
const KIND_OTHER := 10

const XZ_STEP := 0.02
const Y_STEP := 0.01
const INV_XZ := 1.0 / XZ_STEP
const INV_Y := 1.0 / Y_STEP
const YAW8 := 256.0 / TAU
const PITCH8 := 127.0 / (PI / 2.0)
const R_STEP := 0.25                # Radius EXPLODE/BLD_HIT (siehe Kopf)

static var _wids: Array = []        # sortierte Waffenschlüssel (einmal gebaut)
static var _widx := {}              # Schlüssel -> Index

var buf := PackedByteArray()
var pos := 0


func _init(capacity := 2048) -> void:
	buf.resize(capacity)


# ==============================================================================
#  WAFFEN, ARTEN
# ==============================================================================

## Alle Waffenschlüssel aus WeaponStats.STATS und Weapons.WEAPONS, sortiert, einmal gebaut (beide Rechner gleich)
static func weapon_ids() -> Array:
	if _wids.is_empty():
		var seen := {}
		for k in WeaponStats.STATS.keys():
			seen[str(k)] = true
		for k in Weapons.WEAPONS.keys():
			seen[str(k)] = true
		var list: Array = seen.keys()
		list.sort()
		_wids = list
		_widx.clear()
		for i in _wids.size():
			_widx[_wids[i]] = i
	return _wids


static func weapon_index(weapon: String) -> int:
	if _wids.is_empty():
		weapon_ids()
	var i: Variant = _widx.get(weapon)
	return int(i) if i != null and int(i) < 255 else 255


static func weapon_name(idx: int) -> String:
	if _wids.is_empty():
		weapon_ids()
	return str(_wids[idx]) if idx >= 0 and idx < _wids.size() and idx < 255 else ""


static func kind_code(text: String) -> int:
	var i := KINDS.find(text)
	return i if i >= 0 else KIND_OTHER


static func kind_text(code: int) -> String:
	return str(KINDS[code]) if code >= 0 and code < KINDS.size() else "bullet"


static func is_reliable_type(t: int) -> bool:
	return t == PROJ or t == PROJ_END or t == EXPLODE or t == DEATH or t == BURN or t >= BLD_HIT and t != PROP_HIT \
			and t != SPIDER_STRIKE and t != SENTRY_SHOT and t != DOME_RIPPLE \
			and t != BEAM_ANON and t != CHARGE_ANON   # Multiplayer Stufe 3b: drei Kosmetik-Typen; Versus 0.9 (E1): zwei ANON-Typen


# ==============================================================================
#  SCHREIBEN
# ==============================================================================

## Bündel beginnen: Kopf an Stelle 0
func begin(seq: int, host_ms: int) -> void:
	buf.encode_u8(0, MAGIC)
	buf.encode_u8(1, VERSION)
	buf.encode_u16(2, seq & 0xFFFF)
	buf.encode_u32(4, host_ms & 0xFFFFFFFF)
	pos = HEAD


## Ring leeren (ohne Kopf)
func reset() -> void:
	pos = 0


func size() -> int:
	return pos


## Kopie der benutzten Bytes
func take() -> PackedByteArray:
	return buf.slice(0, pos)


func _room(n: int) -> void:
	if pos + n > buf.size():
		buf.resize(maxi(buf.size() * 2, pos + n + 256))


## Einen Eintrag aus einem anderen Schreiber (Ring) übernehmen; Typ-Byte (mit QUIET) und dt neu
func copy_entry(src, off: int, n: int, type_byte: int, dt: int) -> void:
	_room(n)
	var s: PackedByteArray = src.buf
	var p := pos
	buf[p] = type_byte & 0xFF
	buf[p + 1] = clampi(dt, 0, 255)
	for j in range(2, n):
		buf[p + j] = s[off + j]
	pos = p + n


func _head(t: int) -> void:
	buf[pos] = t
	buf[pos + 1] = 0
	pos += 2


func _u8(v: int) -> void:
	buf[pos] = v & 0xFF
	pos += 1


func _u16(v: int) -> void:
	buf.encode_u16(pos, v & 0xFFFF)
	pos += 2


func _id(obj) -> void:
	var id := 0
	var ty := typeof(obj)
	if ty == TYPE_INT:
		id = obj
	elif ty == TYPE_OBJECT and is_instance_valid(obj):   # freigegebene Objekte nie mit 'is' prüfen (Laufzeitfehler)
		id = NetIds.of(obj)
	buf.encode_u32(pos, id & 0xFFFFFFFF)
	pos += 4


func _p6(v: Vector3) -> void:
	buf.encode_s16(pos, clampi(roundi(v.x * INV_XZ), -32768, 32767))
	buf.encode_s16(pos + 2, clampi(roundi(v.y * INV_Y), -32768, 32767))
	buf.encode_s16(pos + 4, clampi(roundi(v.z * INV_XZ), -32768, 32767))
	pos += 6


func _n2(v: Vector3) -> void:
	var l := v.length()
	if l < 0.000001:
		buf[pos] = 0
		buf[pos + 1] = 0
	else:
		buf[pos] = roundi(fposmod(atan2(v.x, v.z), TAU) * YAW8) & 0xFF
		buf.encode_s8(pos + 1, clampi(roundi(asin(clampf(v.y / l, -1.0, 1.0)) * PITCH8), -127, 127))
	pos += 2


func _r8(r: float, step: float) -> void:
	buf[pos] = clampi(roundi(r / step), 0, 255)
	pos += 1


func put_shot(shooter, weapon: String, muzzle: Vector3, end: Vector3, flags: int, surface: int, normal: Vector3, victim) -> void:
	_room(27)
	_head(SHOT)
	_id(shooter)
	_u8(weapon_index(weapon))
	_p6(muzzle)
	_p6(end)
	_u8(flags)
	_u8(surface if surface >= 0 and surface < 255 else 255)
	_n2(normal)
	_id(victim)


func put_beam(shooter, weapon: String, on: bool, to: Vector3) -> void:
	_room(14)
	_head(BEAM)
	_id(shooter)
	_u8(weapon_index(weapon))
	_u8(1 if on else 0)
	_p6(to)


func put_charge(shooter, level: float) -> void:
	_room(7)
	_head(CHARGE)
	_id(shooter)
	_u8(clampi(roundi(level * 255.0), 0, 255))


func put_proj(nid: int, kind: int, weapon: String, shooter, from: Vector3, to: Vector3, speed_or_time: float) -> void:
	_room(23)
	_head(PROJ)
	_u16(nid)
	_u8(kind)
	_u8(weapon_index(weapon))
	_id(shooter)
	_p6(from)
	_p6(to)
	if kind == PK_GRENADE:
		_u8(clampi(roundi(speed_or_time / 0.02), 0, 255))   # Flugzeit × 20 ms
	else:
		_u8(clampi(roundi(speed_or_time), 0, 255))          # Tempo m/s


func put_proj_steer(nid: int, p: Vector3, dir: Vector3) -> void:
	_room(12)
	_head(PROJ_STEER)
	_u16(nid)
	_p6(p)
	_n2(dir)


func put_proj_end(nid: int, p: Vector3, flags: int) -> void:
	_room(11)
	_head(PROJ_END)
	_u16(nid)
	_p6(p)
	_u8(flags)


func put_explode(p: Vector3, radius: float, quality: int, flags: int) -> void:
	_room(11)
	_head(EXPLODE)
	_p6(p)
	_r8(radius, R_STEP)
	_u8(clampi(quality, 0, 255))
	_u8(flags)


func put_hit(victim, point: Vector3, dir: Vector3, damage: float, kind: String) -> void:
	_room(16)
	_head(HIT)
	_id(victim)
	_p6(point)
	_n2(dir)
	_u8(clampi(roundi(damage), 0, 255))
	_u8(kind_code(kind))


## hit = walker-Trefferbild {"strength", "point", "kind", "dir", ["velocity"], ["plunge"]}; flags: DF_* (ohne DF_VELOCITY)
func put_death(victim, hit: Dictionary, flags: int, shooter) -> void:
	_room(25)
	var vel: Variant = hit.get("velocity")
	var has_vel: bool = vel is Vector3 and (vel as Vector3).length_squared() > 0.0001
	if bool(hit.get("plunge", false)):
		flags |= DF_PLUNGE
	if has_vel:
		flags |= DF_VELOCITY
	_head(DEATH)
	_id(victim)
	_u8(kind_code(str(hit.get("kind", "bullet"))))
	_u16(clampi(roundi(float(hit.get("strength", 20.0)) / 0.5), 0, 65535))
	var pt: Variant = hit.get("point")
	_p6(pt if pt is Vector3 else Vector3.ZERO)
	var d: Variant = hit.get("dir")
	_n2(d if d is Vector3 else Vector3.ZERO)
	_u8(flags)
	if has_vel:
		var v: Vector3 = vel
		buf.encode_s8(pos, clampi(roundi(v.x * 4.0), -128, 127))
		buf.encode_s8(pos + 1, clampi(roundi(v.y * 4.0), -128, 127))
		buf.encode_s8(pos + 2, clampi(roundi(v.z * 4.0), -128, 127))
		pos += 3
	_id(shooter)


func put_burn(victim, seconds: float) -> void:
	_room(7)
	_head(BURN)
	_id(victim)
	_u8(clampi(roundi(seconds), 0, 255) if seconds > 0.0 else 0)


func put_fx(code: int, p: Vector3, a: float, b: float, obj) -> void:
	_room(15)
	_head(FX)
	_u8(code)
	_p6(p)
	_u8(clampi(roundi(a), 0, 255))
	_u8(clampi(roundi(b), 0, 255))
	_id(obj)


func put_bld_hit(bidx: int, health: float, soot: float, at: Vector3, radius: float) -> void:
	_room(13)
	_head(BLD_HIT)
	_u16(bidx)
	_u8(clampi(roundi(health * 255.0), 0, 255))
	_u8(clampi(roundi(soot * 255.0), 0, 255))
	_p6(at)
	_r8(radius, R_STEP)


func put_fire(owner_kind: int, owner_index: int, p: Vector3, size_m: float, life: float) -> void:
	_room(13)
	_head(FIRE)
	_u8(owner_kind)
	_u16(owner_index if owner_index >= 0 else 0xFFFF)
	_p6(p)
	_r8(size_m, 0.05)
	_u8(clampi(roundi(life), 0, 255))


func put_collapse(bidx: int, mode: int, dir: Vector3) -> void:
	_room(7)
	_head(COLLAPSE)
	_u16(bidx)
	_u8(mode)
	_n2(dir)


func put_str_hit(sidx: int, health: float, at: Vector3, normal: Vector3, flags: int) -> void:
	_room(14)
	_head(STR_HIT)
	_u16(sidx)
	_u8(clampi(roundi(health * 255.0), 0, 255))
	_p6(at)
	_n2(normal)
	_u8(flags)


func put_str_destroy(sidx: int, mode: int) -> void:
	_room(5)
	_head(STR_DESTROY)
	_u16(sidx)
	_u8(mode)


func put_glass(bidx: int, at: Vector3, normal: Vector3, shards: int) -> void:
	_room(13)
	_head(GLASS)
	_u16(bidx)
	_p6(at)
	_n2(normal)
	_u8(clampi(shards, 0, 255))


func put_prop_hit(prop_id: int, at: Vector3) -> void:
	_room(12)
	_head(PROP_HIT)
	_id(prop_id)
	_p6(at)


func put_prop_destroy(prop_id: int, dir: Vector3, flags: int) -> void:
	_room(9)
	_head(PROP_DESTROY)
	_id(prop_id)
	_n2(dir)
	_u8(flags)


func put_prop_ignite(prop_id: int) -> void:
	_room(6)
	_head(PROP_IGNITE)
	_id(prop_id)


func put_car_state(car_id: int, stage: int) -> void:
	_room(7)
	_head(CAR_STATE)
	_id(car_id)
	_u8(stage)


func put_toast(player: int, text: String, color: Color, seconds: float, sound: String) -> void:
	var tb := text.to_utf8_buffer()
	var sb := sound.to_utf8_buffer()
	if tb.size() > TEXT_MAX:
		tb = tb.slice(0, TEXT_MAX)
	if sb.size() > TEXT_MAX:
		sb = PackedByteArray()   # abgeschnittener Tonname wäre ein anderer Ton
	_room(9 + tb.size() + sb.size())
	_head(TOAST)
	_u8(player)
	_u8(clampi(roundi(color.r * 255.0), 0, 255))
	_u8(clampi(roundi(color.g * 255.0), 0, 255))
	_u8(clampi(roundi(color.b * 255.0), 0, 255))
	_u8(clampi(roundi(seconds * 10.0), 0, 255))
	_u8(tb.size())
	for i in tb.size():
		buf[pos + i] = tb[i]
	pos += tb.size()
	_u8(sb.size())
	for i in sb.size():
		buf[pos + i] = sb[i]
	pos += sb.size()


# ==============================================================================
#  SCHREIBEN – Multiplayer Stufe 3b (2026-11-18), Tabelle 3.6
# ==============================================================================

func _s8sec(sec: float) -> void:
	buf[pos] = clampi(roundi(maxf(sec, 0.0) / S_STEP), 0, 255) if is_finite(sec) else 255
	pos += 1


func _yaw8(a: float) -> void:
	buf[pos] = roundi(fposmod(a, TAU) * YAW8) & 0xFF
	pos += 1


## Nur ID (SPIDER_DIE, SPIDER_GONE, WIRE_END, HOLE_END, DOME_END, BUBBLE_END, SHUTTLE_GONE, TRUCK_BEAM_END)
func put_id_only(t: int, id) -> void:
	_room(6)
	_head(t)
	_id(id)


## ID + u8 (DRONE_GONE, CHARGE_GONE, LIFT_END)
func put_id_u8(t: int, id, v: int) -> void:
	_room(7)
	_head(t)
	_id(id)
	_u8(v)


## ID + P6 (WIRE_DONE, DOME_RIPPLE)
func put_id_p6(t: int, id, at: Vector3) -> void:
	_room(12)
	_head(t)
	_id(id)
	_p6(at)


func put_drone_spawn(drone, at: Vector3, yaw: float, crew: int, flags: int) -> void:
	_room(15)
	_head(DRONE_SPAWN)
	_id(drone)
	_p6(at)
	_yaw8(yaw)
	_u8(clampi(crew, 0, 255))
	_u8(flags)


func put_spider_spawn(spider, at: Vector3, yaw: float, team: int) -> void:
	_room(14)
	_head(SPIDER_SPAWN)
	_id(spider)
	_p6(at)
	_yaw8(yaw)
	_u8(team)


func put_spider_strike(spider, leg: int, tip: Vector3) -> void:
	_room(13)
	_head(SPIDER_STRIKE)
	_id(spider)
	_u8(leg)
	_p6(tip)


func put_sentry_spawn(sentry, owner, weapon: String, start: Vector3, ground: Vector3, facing: float, faction: String) -> void:
	var fb := faction.to_utf8_buffer()
	if fb.size() > FACTION_MAX:
		fb = fb.slice(0, FACTION_MAX)
	_room(SENTRY_SPAWN_MIN + fb.size())
	_head(SENTRY_SPAWN)
	_id(sentry)
	_id(owner)
	_u8(weapon_index(weapon))
	_p6(start)
	_p6(ground)
	_yaw8(facing)
	_u8(fb.size())
	for i in fb.size():
		buf[pos + i] = fb[i]
	pos += fb.size()


func put_sentry_state(id: int, state: int, t: float) -> void:
	_room(9)
	_head(SENTRY_STATE)
	_id(id)
	_u8(state)
	_u16(clampi(roundi(maxf(t, 0.0) * 100.0), 0, 65535) if is_finite(t) else 65535)


func put_sentry_shot(id: int, barrel: int, end: Vector3, flags: int) -> void:
	_room(14)
	_head(SENTRY_SHOT)
	_id(id)
	_u8(barrel)
	_p6(end)
	_u8(flags)


func put_charge_place(id: int, kind: int, placer, at: Vector3, fuse: float, left: float) -> void:
	_room(19)
	_head(CHARGE_PLACE)
	_id(id)
	_u8(kind)
	_id(placer)
	_p6(at)
	_s8sec(fuse)
	_s8sec(left)


func put_bomb_place(id: int, placer, host_kind: int, host_id: int, at: Vector3, normal: Vector3, spin: float) -> void:
	_room(24)
	_head(BOMB_PLACE)
	_id(id)
	_id(placer)
	_u8(host_kind)
	_id(host_id)
	_p6(at)
	_n2(normal)
	_yaw8(spin)


func put_wire_begin(id: int, agent, at: Vector3) -> void:
	_room(16)
	_head(WIRE_BEGIN)
	_id(id)
	_id(agent)
	_p6(at)


func put_wire_seg(id: int, a: Vector3, b: Vector3) -> void:
	_room(18)
	_head(WIRE_SEG)
	_id(id)
	_p6(a)
	_p6(b)


func put_wire_cut(id: int, index: int) -> void:
	_room(8)
	_head(WIRE_CUT)
	_id(id)
	_u16(clampi(index, 0, 65535))


func put_wire_lay(id: int, weapon: String, a: Vector3, b: Vector3) -> void:
	_room(19)
	_head(WIRE_LAY)
	_id(id)
	_u8(weapon_index(weapon))
	_p6(a)
	_p6(b)


func put_hole_fire(id: int, shooter, weapon: String, muzzle: Vector3, target: Vector3, spin: float, pull: float,
		life: float) -> void:
	_room(26)
	_head(HOLE_FIRE)
	_id(id)
	_id(shooter)
	_u8(weapon_index(weapon))
	_p6(muzzle)
	_p6(target)
	buf.encode_s8(pos, clampi(roundi(spin * SPIN_STEP), -127, 127))
	pos += 1
	_r8(pull, R_STEP)
	_s8sec(life)


func put_dome(id: int, at: Vector3, radius: float, duration: float, weapon: String) -> void:
	_room(15)
	_head(DOME)
	_id(id)
	_p6(at)
	_r8(radius, R_STEP)
	_s8sec(duration)
	_u8(weapon_index(weapon))


func put_bubble(id: int, center: Vector3, ground: Vector3, radius: float, life: float, age: float, weapon: String) -> void:
	_room(22)
	_head(BUBBLE)
	_id(id)
	_p6(center)
	_p6(ground)
	_r8(radius, R_STEP)
	_s8sec(life)
	_s8sec(age)
	_u8(weapon_index(weapon))


func put_shuttle_spawn(id: int, start: Vector3, pad: Vector3, yaw: float, cruise: float) -> void:
	_room(20)
	_head(SHUTTLE_SPAWN)
	_id(id)
	_p6(start)
	_p6(pad)
	_yaw8(yaw)
	_u8(clampi(roundi(cruise), 0, 255))


func put_truck_beam(car_id: int, at: Vector3, time: float) -> void:
	_room(13)
	_head(TRUCK_BEAM)
	_id(car_id)
	_p6(at)
	_s8sec(time)


func put_lift_ride(walker, entry_index: int, from_floor: int, to_floor: int, duration: float, shared: bool) -> void:
	_room(13)
	_head(LIFT_RIDE)
	_id(walker)
	_u16(clampi(entry_index, 0, 65535))
	buf.encode_s8(pos, clampi(from_floor, -128, 127))
	buf.encode_s8(pos + 1, clampi(to_floor, -128, 127))
	pos += 2
	_u16(clampi(roundi(maxf(duration, 0.0) * 1000.0), 0, 65535) if is_finite(duration) else 65535)
	_u8(1 if shared else 0)


func put_power(index: int, state: int) -> void:
	_room(5)
	_head(POWER)
	_u16(clampi(index, 0, 65535))
	_u8(state)


## Multiplayer Stufe 4 (2026-11-18): liegendes Stück. ID · P6 · u8 Bits (DF_DROP_FIXED) · u16 Munition (0xFFFF = keine Angabe) ·
## u8 Länge + Kennung (Waffe oder Koffer) · u8 Länge + Marke (Drop.tag). Zu lange Texte gehen leer hinaus (abgeschnitten wäre es ein
## anderes Stück).
func put_drop_place(id: int, weapon: String, at: Vector3, tag: String, fixed: bool, ammo: int) -> void:
	var wb := weapon.to_utf8_buffer()
	var tb := tag.to_utf8_buffer()
	if wb.size() > DROP_TEXT_MAX:
		wb = PackedByteArray()
	if tb.size() > DROP_TEXT_MAX:
		tb = PackedByteArray()
	_room(DROP_PLACE_MIN + wb.size() + tb.size())
	_head(DROP_PLACE)
	_id(id)
	_p6(at)
	_u8(DF_DROP_FIXED if fixed else 0)
	_u16(clampi(ammo, 0, 0xFFFE) if ammo >= 0 else 0xFFFF)
	_u8(wb.size())
	for i in wb.size():
		buf[pos + i] = wb[i]
	pos += wb.size()
	_u8(tb.size())
	for i in tb.size():
		buf[pos + i] = tb[i]
	pos += tb.size()


## Multiplayer Stufe 4 (2026-11-18): eine u32 an Stelle at im eigenen Puffer überschreiben (event_host._write: Akteur-ID 0 im Bündel
## eines Mitspielers, dem der Schütze im VERSUS-Nebel verborgen ist)
func patch_u32(at: int, v: int) -> void:
	if at >= 0 and at + 4 <= pos:
		buf.encode_u32(at, v & 0xFFFFFFFF)


## Versus 0.9 (E1) (2026-11-22): ein u8 an Stelle at im eigenen Puffer überschreiben (event_host: Restzeit S8 einer wartenden
## CHARGE_PLACE beim späten Hinausgehen)
func patch_u8(at: int, v: int) -> void:
	if at >= 0 and at < pos:
		buf[at] = v & 0xFF


## Versus 0.9 (E1) (2026-11-22): einen fertigen Eintrag (Kopie aus dem Ring, event_host-Warteliste) anhängen; Typ-Byte und dt neu
func put_raw(e: PackedByteArray, type_byte: int, dt: int) -> void:
	var n := e.size()
	if n < 2:
		return
	_room(n)
	var p := pos
	for j in range(2, n):
		buf[p + j] = e[j]
	buf[p] = type_byte & 0xFF
	buf[p + 1] = clampi(dt, 0, 255)
	pos = p + n


# ==============================================================================
#  SCHREIBEN – Versus 0.9 (E1) (2026-11-22), Tabelle 8.1
# ==============================================================================

## 86 VS_LOCK: Schütze u32 (Akteur – für Verborgene patcht event_host 0, die Linie bleibt) · Ziel u32 · an u8 · Mündung P6
func put_vs_lock(shooter, target, on: bool, muzzle: Vector3) -> void:
	_room(17)
	_head(VS_LOCK)
	_id(shooter)
	_id(target)
	_u8(1 if on else 0)
	_p6(muzzle)


## 87 VS_WARN: Agent u32 · Art u8 (WK_MISSILE) · an u8 · Sekunden S8 · Ursprung P6
func put_vs_warn(agent, kind: int, on: bool, seconds: float, at: Vector3) -> void:
	_room(15)
	_head(VS_WARN)
	_id(agent)
	_u8(kind)
	_u8(1 if on else 0)
	_s8sec(seconds)
	_p6(at)


## 88 BEAM_ANON: Ersatzschlüssel u32 (nie die NetId; event_host patcht ihn je Empfänger) · Waffe u8 · an u8 · von P6 · nach P6
func put_beam_anon(key: int, weapon: String, on: bool, from: Vector3, to: Vector3) -> void:
	_room(20)
	_head(BEAM_ANON)
	_id(key)
	_u8(weapon_index(weapon))
	_u8(1 if on else 0)
	_p6(from)
	_p6(to)


## 89 CHARGE_ANON: Ersatzschlüssel u32 · Ladung u8 · Lage P6
func put_charge_anon(key: int, level: float, at: Vector3) -> void:
	_room(13)
	_head(CHARGE_ANON)
	_id(key)
	_u8(clampi(roundi(level * 255.0), 0, 255))
	_p6(at)


# ==============================================================================
#  LESEN (statisch, nur Mitspieler)
# ==============================================================================

## Kopf: seq, -1 bei kaputtem Bündel
static func seq_of(bytes: PackedByteArray) -> int:
	if bytes.size() < HEAD or bytes.decode_u8(0) != MAGIC or bytes.decode_u8(1) != VERSION:
		return -1
	return bytes.decode_u16(2)


static func _rp6(b: PackedByteArray, p: int) -> Vector3:
	return Vector3(b.decode_s16(p) * XZ_STEP, b.decode_s16(p + 2) * Y_STEP, b.decode_s16(p + 4) * XZ_STEP)


static func _rn2(b: PackedByteArray, p: int) -> Vector3:
	var yaw := b.decode_u8(p) * (TAU / 256.0)
	var pitch := b.decode_s8(p + 1) / PITCH8
	var c := cos(pitch)
	return Vector3(sin(yaw) * c, sin(pitch), cos(yaw) * c)


## Bündel → Array von Dictionaries {"type", "quiet", "t" (Host-ms), Felder je Typ; IDs als int}. Leer bei kaputtem Kopf;
## ein kaputter Eintrag beendet das Lesen (die vorderen gelten).
static func decode(bytes: PackedByteArray) -> Array:
	var out: Array = []
	var n := bytes.size()
	if n < HEAD or bytes.decode_u8(0) != MAGIC or bytes.decode_u8(1) != VERSION:
		return out
	var base := bytes.decode_u32(4)
	var p := HEAD
	while p + 2 <= n:
		var tb := bytes.decode_u8(p)
		var t := tb & TYPE_MASK
		var need: int = SIZE.get(t, 0)
		if t == TOAST:
			need = 9
		elif t == SENTRY_SPAWN and p + SENTRY_SPAWN_MIN <= n:
			need = SENTRY_SPAWN_MIN + bytes.decode_u8(p + SENTRY_SPAWN_MIN - 1)   # Multiplayer Stufe 3b: Fraktionstext
		if need == 0 or p + need > n:
			break
		var d := {"type": t, "quiet": (tb & QUIET) != 0, "t": base + bytes.decode_u8(p + 1)}
		var q := p + 2
		match t:
			SHOT:
				d["shooter"] = bytes.decode_u32(q)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 4))
				d["muzzle"] = _rp6(bytes, q + 5)
				d["end"] = _rp6(bytes, q + 11)
				d["flags"] = bytes.decode_u8(q + 17)
				var sf := bytes.decode_u8(q + 18)
				d["surface"] = sf if sf != 255 else -1
				d["normal"] = _rn2(bytes, q + 19)
				d["victim"] = bytes.decode_u32(q + 21)
			BEAM:
				d["shooter"] = bytes.decode_u32(q)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 4))
				d["on"] = bytes.decode_u8(q + 5) != 0
				d["to"] = _rp6(bytes, q + 6)
			CHARGE:
				d["shooter"] = bytes.decode_u32(q)
				d["level"] = bytes.decode_u8(q + 4) / 255.0
			PROJ:
				d["nid"] = bytes.decode_u16(q)
				var k := bytes.decode_u8(q + 2)
				d["kind"] = k
				d["weapon"] = weapon_name(bytes.decode_u8(q + 3))
				d["shooter"] = bytes.decode_u32(q + 4)
				d["from"] = _rp6(bytes, q + 8)
				d["to"] = _rp6(bytes, q + 14)
				var sp := bytes.decode_u8(q + 20)
				d["speed"] = sp * 0.02 if k == PK_GRENADE else float(sp)
			PROJ_STEER:
				d["nid"] = bytes.decode_u16(q)
				d["pos"] = _rp6(bytes, q + 2)
				d["dir"] = _rn2(bytes, q + 8)
			PROJ_END:
				d["nid"] = bytes.decode_u16(q)
				d["pos"] = _rp6(bytes, q + 2)
				d["flags"] = bytes.decode_u8(q + 8)
			EXPLODE:
				d["pos"] = _rp6(bytes, q)
				d["radius"] = bytes.decode_u8(q + 6) * R_STEP
				d["quality"] = bytes.decode_u8(q + 7)
				d["flags"] = bytes.decode_u8(q + 8)
			HIT:
				d["victim"] = bytes.decode_u32(q)
				d["point"] = _rp6(bytes, q + 4)
				d["dir"] = _rn2(bytes, q + 10)
				d["damage"] = float(bytes.decode_u8(q + 12))
				d["kind"] = kind_text(bytes.decode_u8(q + 13))
			DEATH:
				var fl := bytes.decode_u8(q + 15)
				if (fl & DF_VELOCITY) != 0:
					need += 3
					if p + need > n:
						break
				d["victim"] = bytes.decode_u32(q)
				var hit := {"kind": kind_text(bytes.decode_u8(q + 4)), "strength": bytes.decode_u16(q + 5) * 0.5,
						"point": _rp6(bytes, q + 7), "dir": _rn2(bytes, q + 13)}
				var r := q + 16
				if (fl & DF_VELOCITY) != 0:
					hit["velocity"] = Vector3(bytes.decode_s8(r) * 0.25, bytes.decode_s8(r + 1) * 0.25, bytes.decode_s8(r + 2) * 0.25)
					r += 3
				if (fl & DF_PLUNGE) != 0:
					hit["plunge"] = true
				d["hit"] = hit
				d["flags"] = fl
				d["shooter"] = bytes.decode_u32(r)
			BURN:
				d["victim"] = bytes.decode_u32(q)
				d["seconds"] = float(bytes.decode_u8(q + 4))
			FX:
				d["code"] = bytes.decode_u8(q)
				d["pos"] = _rp6(bytes, q + 1)
				d["a"] = float(bytes.decode_u8(q + 7))
				d["b"] = float(bytes.decode_u8(q + 8))
				d["obj"] = bytes.decode_u32(q + 9)
			BLD_HIT:
				d["bidx"] = bytes.decode_u16(q)
				d["health"] = bytes.decode_u8(q + 2) / 255.0
				d["soot"] = bytes.decode_u8(q + 3) / 255.0
				d["at"] = _rp6(bytes, q + 4)
				d["radius"] = bytes.decode_u8(q + 10) * R_STEP
			FIRE:
				d["owner_kind"] = bytes.decode_u8(q)
				var oi := bytes.decode_u16(q + 1)
				d["owner_index"] = oi if oi != 0xFFFF else -1
				d["pos"] = _rp6(bytes, q + 3)
				d["size"] = bytes.decode_u8(q + 9) * 0.05
				d["life"] = float(bytes.decode_u8(q + 10))
			COLLAPSE:
				d["bidx"] = bytes.decode_u16(q)
				d["mode"] = bytes.decode_u8(q + 2)
				d["dir"] = _rn2(bytes, q + 3)
			STR_HIT:
				d["sidx"] = bytes.decode_u16(q)
				d["health"] = bytes.decode_u8(q + 2) / 255.0
				d["at"] = _rp6(bytes, q + 3)
				d["normal"] = _rn2(bytes, q + 9)
				d["flags"] = bytes.decode_u8(q + 11)
			STR_DESTROY:
				d["sidx"] = bytes.decode_u16(q)
				d["mode"] = bytes.decode_u8(q + 2)
			GLASS:
				d["bidx"] = bytes.decode_u16(q)
				d["at"] = _rp6(bytes, q + 2)
				d["normal"] = _rn2(bytes, q + 8)
				d["shards"] = bytes.decode_u8(q + 10)
			PROP_HIT:
				d["prop"] = bytes.decode_u32(q)
				d["at"] = _rp6(bytes, q + 4)
			PROP_DESTROY:
				d["prop"] = bytes.decode_u32(q)
				d["dir"] = _rn2(bytes, q + 4)
				d["flags"] = bytes.decode_u8(q + 6)
			PROP_IGNITE:
				d["prop"] = bytes.decode_u32(q)
			CAR_STATE:
				d["car"] = bytes.decode_u32(q)
				d["stage"] = bytes.decode_u8(q + 4)
			TOAST:
				d["player"] = bytes.decode_u8(q)
				d["color"] = Color(bytes.decode_u8(q + 1) / 255.0, bytes.decode_u8(q + 2) / 255.0, bytes.decode_u8(q + 3) / 255.0)
				d["seconds"] = bytes.decode_u8(q + 4) * 0.1
				var tl := bytes.decode_u8(q + 5)
				if q + 6 + tl + 1 > n:
					break
				d["text"] = bytes.slice(q + 6, q + 6 + tl).get_string_from_utf8()
				var sl := bytes.decode_u8(q + 6 + tl)
				if q + 7 + tl + sl > n:
					break
				d["sound"] = bytes.slice(q + 7 + tl, q + 7 + tl + sl).get_string_from_utf8()
				need = 9 + tl + sl
			# --- Multiplayer Stufe 3b (2026-11-18) ---
			SPIDER_DIE, SPIDER_GONE, WIRE_END, HOLE_END, DOME_END, BUBBLE_END, SHUTTLE_GONE:
				d["id"] = bytes.decode_u32(q)
			TRUCK_BEAM_END:
				d["car"] = bytes.decode_u32(q)
			DRONE_GONE, CHARGE_GONE:
				d["id"] = bytes.decode_u32(q)
				d["why"] = bytes.decode_u8(q + 4)
			LIFT_END:
				d["walker"] = bytes.decode_u32(q)
				d["arrived"] = (bytes.decode_u8(q + 4) & 1) != 0
			WIRE_DONE, DOME_RIPPLE:
				d["id"] = bytes.decode_u32(q)
				d["at"] = _rp6(bytes, q + 4)
			DRONE_SPAWN:
				d["id"] = bytes.decode_u32(q)
				d["pos"] = _rp6(bytes, q + 4)
				d["yaw"] = bytes.decode_u8(q + 10) * (TAU / 256.0)
				d["crew"] = bytes.decode_u8(q + 11)
				d["flags"] = bytes.decode_u8(q + 12)
			SPIDER_SPAWN:
				d["id"] = bytes.decode_u32(q)
				d["pos"] = _rp6(bytes, q + 4)
				d["yaw"] = bytes.decode_u8(q + 10) * (TAU / 256.0)
				var tc := bytes.decode_u8(q + 11)
				d["team"] = tc
				d["team_name"] = str(TEAMS[tc]) if tc < TEAMS.size() else ""
			SPIDER_STRIKE:
				d["id"] = bytes.decode_u32(q)
				d["leg"] = bytes.decode_u8(q + 4)
				d["tip"] = _rp6(bytes, q + 5)
			SENTRY_SPAWN:
				d["id"] = bytes.decode_u32(q)
				d["owner"] = bytes.decode_u32(q + 4)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 8))
				d["start"] = _rp6(bytes, q + 9)
				d["ground"] = _rp6(bytes, q + 15)
				d["facing"] = bytes.decode_u8(q + 21) * (TAU / 256.0)
				var fl8 := bytes.decode_u8(q + 22)
				d["faction"] = bytes.slice(q + 23, q + 23 + fl8).get_string_from_utf8()
			SENTRY_STATE:
				d["id"] = bytes.decode_u32(q)
				d["state"] = bytes.decode_u8(q + 4)
				# MP-PRÜFUNG (2026-11-30): eigener Schlüssel – "t" ist die Host-Zeit, nach der event_client die Warteschlange ordnet
				d["timer"] = bytes.decode_u16(q + 5) * 0.01
			SENTRY_SHOT:
				d["id"] = bytes.decode_u32(q)
				d["barrel"] = bytes.decode_u8(q + 4)
				d["end"] = _rp6(bytes, q + 5)
				d["flags"] = bytes.decode_u8(q + 11)
			CHARGE_PLACE:
				d["id"] = bytes.decode_u32(q)
				d["kind"] = bytes.decode_u8(q + 4)
				d["placer"] = bytes.decode_u32(q + 5)
				d["pos"] = _rp6(bytes, q + 9)
				d["fuse"] = bytes.decode_u8(q + 15) * S_STEP
				d["left"] = bytes.decode_u8(q + 16) * S_STEP
			BOMB_PLACE:
				d["id"] = bytes.decode_u32(q)
				d["placer"] = bytes.decode_u32(q + 4)
				d["host_kind"] = bytes.decode_u8(q + 8)
				d["host"] = bytes.decode_u32(q + 9)
				d["pos"] = _rp6(bytes, q + 13)
				d["normal"] = _rn2(bytes, q + 19)
				d["spin"] = bytes.decode_u8(q + 21) * (TAU / 256.0)
			WIRE_BEGIN:
				d["id"] = bytes.decode_u32(q)
				d["agent"] = bytes.decode_u32(q + 4)
				d["at"] = _rp6(bytes, q + 8)
			WIRE_SEG:
				d["id"] = bytes.decode_u32(q)
				d["a"] = _rp6(bytes, q + 4)
				d["b"] = _rp6(bytes, q + 10)
			WIRE_CUT:
				d["id"] = bytes.decode_u32(q)
				d["index"] = bytes.decode_u16(q + 4)
			WIRE_LAY:
				d["id"] = bytes.decode_u32(q)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 4))
				d["a"] = _rp6(bytes, q + 5)
				d["b"] = _rp6(bytes, q + 11)
			HOLE_FIRE:
				d["id"] = bytes.decode_u32(q)
				d["shooter"] = bytes.decode_u32(q + 4)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 8))
				d["muzzle"] = _rp6(bytes, q + 9)
				d["target"] = _rp6(bytes, q + 15)
				d["spin"] = bytes.decode_s8(q + 21) / SPIN_STEP
				d["pull"] = bytes.decode_u8(q + 22) * R_STEP
				d["life"] = bytes.decode_u8(q + 23) * S_STEP
			DOME:
				d["id"] = bytes.decode_u32(q)
				d["pos"] = _rp6(bytes, q + 4)
				d["radius"] = bytes.decode_u8(q + 10) * R_STEP
				d["duration"] = bytes.decode_u8(q + 11) * S_STEP
				d["weapon"] = weapon_name(bytes.decode_u8(q + 12))
			BUBBLE:
				d["id"] = bytes.decode_u32(q)
				d["center"] = _rp6(bytes, q + 4)
				d["ground"] = _rp6(bytes, q + 10)
				d["radius"] = bytes.decode_u8(q + 16) * R_STEP
				d["life"] = bytes.decode_u8(q + 17) * S_STEP
				d["age"] = bytes.decode_u8(q + 18) * S_STEP
				d["weapon"] = weapon_name(bytes.decode_u8(q + 19))
			SHUTTLE_SPAWN:
				d["id"] = bytes.decode_u32(q)
				d["start"] = _rp6(bytes, q + 4)
				d["pad"] = _rp6(bytes, q + 10)
				d["yaw"] = bytes.decode_u8(q + 16) * (TAU / 256.0)
				d["cruise"] = float(bytes.decode_u8(q + 17))
			TRUCK_BEAM:
				d["car"] = bytes.decode_u32(q)
				d["at"] = _rp6(bytes, q + 4)
				d["time"] = bytes.decode_u8(q + 10) * S_STEP
			LIFT_RIDE:
				d["walker"] = bytes.decode_u32(q)
				d["entry_index"] = bytes.decode_u16(q + 4)
				d["from"] = bytes.decode_s8(q + 6)
				d["to"] = bytes.decode_s8(q + 7)
				d["duration_ms"] = bytes.decode_u16(q + 8)
				d["shared"] = (bytes.decode_u8(q + 10) & 1) != 0
			POWER:
				d["index"] = bytes.decode_u16(q)
				d["state"] = bytes.decode_u8(q + 2)
			# --- Multiplayer Stufe 4 (2026-11-18) ---
			DROP_PLACE:
				d["id"] = bytes.decode_u32(q)
				d["pos"] = _rp6(bytes, q + 4)
				d["fixed"] = (bytes.decode_u8(q + 10) & DF_DROP_FIXED) != 0
				var am := bytes.decode_u16(q + 11)
				d["ammo"] = -1 if am == 0xFFFF else am
				var wl := bytes.decode_u8(q + 13)
				if q + 15 + wl > n:
					break
				d["weapon"] = bytes.slice(q + 14, q + 14 + wl).get_string_from_utf8()
				var gl := bytes.decode_u8(q + 14 + wl)
				if q + 15 + wl + gl > n:
					break
				d["tag"] = bytes.slice(q + 15 + wl, q + 15 + wl + gl).get_string_from_utf8()
				need = DROP_PLACE_MIN + wl + gl
			DROP_GONE:
				d["id"] = bytes.decode_u32(q)
				d["why"] = bytes.decode_u8(q + 4)
			# --- Versus 0.9 (E1) (2026-11-22) ---
			VS_LOCK:
				d["shooter"] = bytes.decode_u32(q)
				d["target"] = bytes.decode_u32(q + 4)
				d["on"] = bytes.decode_u8(q + 8) != 0
				d["muzzle"] = _rp6(bytes, q + 9)
			VS_WARN:
				d["agent"] = bytes.decode_u32(q)
				d["kind"] = bytes.decode_u8(q + 4)
				d["on"] = bytes.decode_u8(q + 5) != 0
				d["seconds"] = bytes.decode_u8(q + 6) * S_STEP
				d["at"] = _rp6(bytes, q + 7)
			BEAM_ANON:
				d["key"] = bytes.decode_u32(q)
				d["weapon"] = weapon_name(bytes.decode_u8(q + 4))
				d["on"] = bytes.decode_u8(q + 5) != 0
				d["from"] = _rp6(bytes, q + 6)
				d["to"] = _rp6(bytes, q + 12)
			CHARGE_ANON:
				d["key"] = bytes.decode_u32(q)
				d["level"] = bytes.decode_u8(q + 4) / 255.0
				d["at"] = _rp6(bytes, q + 5)
		out.append(d)
		p += need
	return out
