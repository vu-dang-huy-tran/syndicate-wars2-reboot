extends RefCounted
## net_snapshot.gd – SCHNAPPSCHUSS-FORMAT (Multiplayer Stufe 2, 2026-11-18). Host → Mitspieler ~20 Hz über
## SceneMultiplayer.send_bytes (unzuverlässig-geordnet, Kanal NetSession.CHANNEL_SNAP). Binär, little-endian
## (PackedByteArray.encode_*/decode_*), Format: scratchpad mp2/VERTRAG.md 2.2.
## - Ein Takt = 1..3 Pakete, JEDES ≤ MAX_PACKET Byte und für sich dekodierbar (ENet zerlegt größere unzuverlässige Pakete;
##   ginge ein Teil verloren, wäre das ganze Paket weg).
## - Kopf 12 Byte (seit Stufe 3b 13 Byte, siehe unten), danach n_agent AGENT- (19 B), n_ped PED- (16 B), n_car CAR-Einträge (17 B) – innerhalb eines Pakets immer
##   in dieser Reihenfolge.
## - Lage x/z: s16 × 0,02 m, y: s16 × 0,01 m (geklemmt). Gier u16/u8 über 2π. Flags sind für dieses Skript undurchsichtige
##   Zahlen (Bedeutung: walker.gd NET_F_* bzw. traffic.gd NET_CF_*).
## SCHREIBEN über ein Schreiber-Objekt (new(): Puffer fester Größe + Schreibstelle als Felder, wiederverwendet – keine
## Allokation je Eintrag; nur finish() schneidet das fertige Paket aus). LESEN statisch: decode(bytes) → Kopf + drei
## PackedFloat64Array reiner Zahlen (IDs als ganze Zahlen exakt, u32 passt in float64).
## Kein Knoten, keine Zufallszahl, kein print.
## Multiplayer Stufe 3b (2026-11-18), Vertrag scratchpad mp3b/VERTRAG.md 3.1–3.3: VERSION 2, Kopf 13 B (Byte 12 = n_obj), danach
## ein vierter Abschnitt OBJ (nach den Wagen): je Eintrag Kopf 18 B (u8 Art, u32 net_id, 3×s16 Lage wie oben, 3×s16 Drehung als
## Quaternion x/y/z × 32767 von q mit w ≥ 0, u8 Länge der Nutzlast) + Nutzlast der Art (0..15 B, schreibt/liest das Modul selbst).
## Ein OBJ-Eintrag wird nie über zwei Pakete geteilt.

const MAGIC := 0x53
const VERSION := 2
const HEAD := 13
const MAX_PACKET := 1150
const AGENT_SIZE := 19
const PED_SIZE := 16
const CAR_SIZE := 17
## Schritte der Quantisierung
const XZ_STEP := 0.02
const Y_STEP := 0.01
const SPEED_WALKER := 20.0      # u8 × 0,05 m/s
const SPEED_CAR := 4.0          # u8 × 0,25 m/s
const AIM_PITCH := 80.0         # s8 × 0,0125 rad
const CAR_TILT := 100.0         # s8 × 0,01 rad
## Schrittweite der dekodierten Einträge (PackedFloat64Array)
## AGENT: id, x, y, z, yaw, speed, flags, hp (0..1), stamina (0..1), aim_yaw, aim_pitch
const A_STRIDE := 11
## PED: id, x, y, z, yaw, speed, flags, aim_yaw, aim_pitch
const P_STRIDE := 9
## CAR: id, x, y, z, yaw, pitch, roll, speed, lift (0..1), flags
const C_STRIDE := 10
## Multiplayer Stufe 3b (2026-11-18): OBJ-Arten (Vertrag 3.3) und Kopfgröße
const O_DRONE := 1
const O_SPIDER := 2
const O_SENTRY := 3
const O_SHUTTLE := 4
const O_HOLE := 5
const O_LOOSE := 6
const O_BODY := 7
const OBJ_HEAD := 18
const OBJ_PAYLOAD_MAX := 15
const QUAT_SCALE := 32767.0

var buf := PackedByteArray()
var pos := 0
var n_agent := 0
var n_ped := 0
var n_car := 0
var n_obj := 0                     # Multiplayer Stufe 3b (2026-11-18)


func _init() -> void:
	buf.resize(MAX_PACKET)


# ==============================================================================
#  QUANTISIERUNG (statisch – der Host rechnet damit auch die Ruhe-Signatur)
# ==============================================================================

static func q_xz(v: float) -> int:
	return clampi(roundi(v / XZ_STEP), -32768, 32767)


static func q_y(v: float) -> int:
	return clampi(roundi(v / Y_STEP), -32768, 32767)


static func q_yaw16(a: float) -> int:
	return roundi(fposmod(a, TAU) / TAU * 65536.0) & 0xFFFF


static func q_yaw8(a: float) -> int:
	return roundi(fposmod(a, TAU) / TAU * 256.0) & 0xFF


static func q_u8(v: float, scale: float) -> int:
	return clampi(roundi(v * scale), 0, 255)


static func q_s8(v: float, scale: float) -> int:
	return clampi(roundi(v * scale), -128, 127)


## Multiplayer Stufe 3b (2026-11-18): Drehung → x/y/z × 32767 (q normiert, w ≥ 0 – sonst q = −q; w ergibt sich beim Lesen)
static func q_quat(q: Quaternion) -> Vector3i:
	var n := q.normalized() if q.length_squared() > 0.000001 else Quaternion.IDENTITY
	if n.w < 0.0:
		n = Quaternion(-n.x, -n.y, -n.z, -n.w)
	return Vector3i(clampi(roundi(n.x * QUAT_SCALE), -32767, 32767), clampi(roundi(n.y * QUAT_SCALE), -32767, 32767),
			clampi(roundi(n.z * QUAT_SCALE), -32767, 32767))


## ... und zurück (w = sqrt(1 − x² − y² − z²), normiert)
static func dq_quat(x: int, y: int, z: int) -> Quaternion:
	var fx := x / QUAT_SCALE
	var fy := y / QUAT_SCALE
	var fz := z / QUAT_SCALE
	var w := sqrt(maxf(0.0, 1.0 - fx * fx - fy * fy - fz * fz))
	var q := Quaternion(fx, fy, fz, w)
	return q.normalized() if q.length_squared() > 0.000001 else Quaternion.IDENTITY


# ==============================================================================
#  SCHREIBEN (Schreiber-Objekt)
# ==============================================================================

## Neues Paket: Kopf mit seq (u16), host_ms (u32), Teil (0-basiert) und Teile – der Host zählt die Pakete eines Takts
## vorher aus (parts_for), damit jedes Paket für sich vollständig ist.
func begin(seq: int, host_ms: int, part := 0, parts := 1) -> void:
	buf.encode_u8(0, MAGIC)
	buf.encode_u8(1, VERSION)
	buf.encode_u16(2, seq & 0xFFFF)
	buf.encode_u32(4, host_ms & 0xFFFFFFFF)
	buf.encode_u8(8, ((part & 0xF) << 4) | (parts & 0xF))
	pos = HEAD
	n_agent = 0
	n_ped = 0
	n_car = 0
	n_obj = 0


## Passt noch ein Eintrag dieser Größe ins Paket?
func room(size: int) -> bool:
	return pos + size <= MAX_PACKET


func is_empty() -> bool:
	return pos <= HEAD


## AGENT (19 B): Werte schon quantisiert (q_*), hp/stamina u8, aim_yaw u8, aim_pitch s8
func put_agent(id: int, qx: int, qy: int, qz: int, yaw16: int, spd: int, flags: int, hp: int, st: int, aim_y: int,
		aim_p: int) -> void:
	var p := pos
	buf.encode_u32(p, id & 0xFFFFFFFF)
	buf.encode_s16(p + 4, qx)
	buf.encode_s16(p + 6, qy)
	buf.encode_s16(p + 8, qz)
	buf.encode_u16(p + 10, yaw16)
	buf.encode_u8(p + 12, spd)
	buf.encode_u16(p + 13, flags & 0xFFFF)
	buf.encode_u8(p + 15, hp)
	buf.encode_u8(p + 16, st)
	buf.encode_u8(p + 17, aim_y)
	buf.encode_s8(p + 18, aim_p)
	pos = p + AGENT_SIZE
	n_agent += 1


## PED (16 B)
func put_ped(id: int, qx: int, qy: int, qz: int, yaw8: int, spd: int, flags: int, aim_y: int, aim_p: int) -> void:
	var p := pos
	buf.encode_u32(p, id & 0xFFFFFFFF)
	buf.encode_s16(p + 4, qx)
	buf.encode_s16(p + 6, qy)
	buf.encode_s16(p + 8, qz)
	buf.encode_u8(p + 10, yaw8)
	buf.encode_u8(p + 11, spd)
	buf.encode_u16(p + 12, flags & 0xFFFF)
	buf.encode_u8(p + 14, aim_y)
	buf.encode_s8(p + 15, aim_p)
	pos = p + PED_SIZE
	n_ped += 1


## CAR (17 B)
func put_car(id: int, qx: int, qy: int, qz: int, yaw16: int, pitch: int, roll: int, spd: int, lift: int, flags: int) -> void:
	var p := pos
	buf.encode_u32(p, id & 0xFFFFFFFF)
	buf.encode_s16(p + 4, qx)
	buf.encode_s16(p + 6, qy)
	buf.encode_s16(p + 8, qz)
	buf.encode_u16(p + 10, yaw16)
	buf.encode_s8(p + 12, pitch)
	buf.encode_s8(p + 13, roll)
	buf.encode_u8(p + 14, spd)
	buf.encode_u8(p + 15, lift)
	buf.encode_u8(p + 16, flags & 0xFF)
	pos = p + CAR_SIZE
	n_car += 1


## Multiplayer Stufe 3b (2026-11-18): OBJ (18 B + Nutzlast ≤ 15 B). Lage/Drehung schon quantisiert (q_xz/q_y, q_quat).
## Vorher room(OBJ_HEAD + payload.size()) prüfen. Längere Nutzlast wird abgeschnitten.
func put_obj(kind: int, id: int, qx: int, qy: int, qz: int, rx: int, ry: int, rz: int, payload: PackedByteArray) -> void:
	var p := pos
	var n := mini(payload.size(), OBJ_PAYLOAD_MAX)
	buf.encode_u8(p, kind & 0xFF)
	buf.encode_u32(p + 1, id & 0xFFFFFFFF)
	buf.encode_s16(p + 5, qx)
	buf.encode_s16(p + 7, qy)
	buf.encode_s16(p + 9, qz)
	buf.encode_s16(p + 11, rx)
	buf.encode_s16(p + 13, ry)
	buf.encode_s16(p + 15, rz)
	buf.encode_u8(p + 17, n)
	for i in n:
		buf[p + OBJ_HEAD + i] = payload[i]
	pos = p + OBJ_HEAD + n
	n_obj += 1


## Paket fertig: Zähler in den Kopf, Kopie der benutzten Bytes zurück
func finish() -> PackedByteArray:
	buf.encode_u8(9, n_agent)
	buf.encode_u8(10, n_ped)
	buf.encode_u8(11, n_car)
	buf.encode_u8(12, n_obj)
	return buf.slice(0, pos)


## Wie viele Pakete braucht ein Takt mit na/np/nc Einträgen (gierig in der Reihenfolge Agenten, Passanten, Wagen gepackt –
## genau so, wie der Host schreibt)? Mindestens 1. Multiplayer Stufe 3b: obj_sizes = Größen der OBJ-Einträge (Kopf + Nutzlast)
## in Schreibreihenfolge, nach den Wagen.
static func parts_for(na: int, np: int, nc: int, obj_sizes := PackedInt32Array()) -> int:
	var parts := 1
	var used := HEAD
	for sec in 3:
		var n := na if sec == 0 else (np if sec == 1 else nc)
		var size := AGENT_SIZE if sec == 0 else (PED_SIZE if sec == 1 else CAR_SIZE)
		for i in n:
			if used + size > MAX_PACKET:
				parts += 1
				used = HEAD
			used += size
	for osz in obj_sizes:
		if used + osz > MAX_PACKET:
			parts += 1
			used = HEAD
		used += osz
	return parts


# ==============================================================================
#  LESEN (statisch)
# ==============================================================================

## Paket → {"seq", "host_ms", "part", "parts", "agents", "peds", "cars", "objs"} (drei PackedFloat64Array, Schrittweite
## A/P/C_STRIDE, Werte schon zurückgerechnet: Meter, Radiant, m/s, 0..1; Multiplayer Stufe 3b: "objs" = Array von
## [kind, id, Vector3 Lage, Quaternion Drehung, PackedByteArray Nutzlast]). {} bei kaputtem Paket (Kopf, Größe passt nicht
## zu den Zählern bzw. den OBJ-Längen – das Ende muss genau passen).
static func decode(bytes: PackedByteArray) -> Dictionary:
	var size := bytes.size()
	if size < HEAD or bytes.decode_u8(0) != MAGIC or bytes.decode_u8(1) != VERSION:
		return {}
	var na := bytes.decode_u8(9)
	var np := bytes.decode_u8(10)
	var nc := bytes.decode_u8(11)
	var no := bytes.decode_u8(12)
	var fixed := HEAD + na * AGENT_SIZE + np * PED_SIZE + nc * CAR_SIZE
	if fixed > size:
		return {}
	# Multiplayer Stufe 3b: OBJ-Längen aus den Eintragsköpfen
	var o_end := fixed
	for i in no:
		if o_end + OBJ_HEAD > size:
			return {}
		o_end += OBJ_HEAD + bytes.decode_u8(o_end + 17)
	if o_end != size:
		return {}
	var part_byte := bytes.decode_u8(8)
	var agents := PackedFloat64Array()
	var peds := PackedFloat64Array()
	var cars := PackedFloat64Array()
	agents.resize(na * A_STRIDE)
	peds.resize(np * P_STRIDE)
	cars.resize(nc * C_STRIDE)
	var p := HEAD
	var k := 0
	for i in na:
		agents[k] = float(bytes.decode_u32(p))
		agents[k + 1] = bytes.decode_s16(p + 4) * XZ_STEP
		agents[k + 2] = bytes.decode_s16(p + 6) * Y_STEP
		agents[k + 3] = bytes.decode_s16(p + 8) * XZ_STEP
		agents[k + 4] = bytes.decode_u16(p + 10) * (TAU / 65536.0)
		agents[k + 5] = bytes.decode_u8(p + 12) / SPEED_WALKER
		agents[k + 6] = float(bytes.decode_u16(p + 13))
		agents[k + 7] = bytes.decode_u8(p + 15) / 255.0
		agents[k + 8] = bytes.decode_u8(p + 16) / 255.0
		agents[k + 9] = bytes.decode_u8(p + 17) * (TAU / 256.0)
		agents[k + 10] = bytes.decode_s8(p + 18) / AIM_PITCH
		p += AGENT_SIZE
		k += A_STRIDE
	k = 0
	for i in np:
		peds[k] = float(bytes.decode_u32(p))
		peds[k + 1] = bytes.decode_s16(p + 4) * XZ_STEP
		peds[k + 2] = bytes.decode_s16(p + 6) * Y_STEP
		peds[k + 3] = bytes.decode_s16(p + 8) * XZ_STEP
		peds[k + 4] = bytes.decode_u8(p + 10) * (TAU / 256.0)
		peds[k + 5] = bytes.decode_u8(p + 11) / SPEED_WALKER
		peds[k + 6] = float(bytes.decode_u16(p + 12))
		peds[k + 7] = bytes.decode_u8(p + 14) * (TAU / 256.0)
		peds[k + 8] = bytes.decode_s8(p + 15) / AIM_PITCH
		p += PED_SIZE
		k += P_STRIDE
	k = 0
	for i in nc:
		cars[k] = float(bytes.decode_u32(p))
		cars[k + 1] = bytes.decode_s16(p + 4) * XZ_STEP
		cars[k + 2] = bytes.decode_s16(p + 6) * Y_STEP
		cars[k + 3] = bytes.decode_s16(p + 8) * XZ_STEP
		cars[k + 4] = bytes.decode_u16(p + 10) * (TAU / 65536.0)
		cars[k + 5] = bytes.decode_s8(p + 12) / CAR_TILT
		cars[k + 6] = bytes.decode_s8(p + 13) / CAR_TILT
		cars[k + 7] = bytes.decode_u8(p + 14) / SPEED_CAR
		cars[k + 8] = bytes.decode_u8(p + 15) / 255.0
		cars[k + 9] = float(bytes.decode_u8(p + 16))
		p += CAR_SIZE
		k += C_STRIDE
	var objs: Array = []
	for i in no:
		var n := bytes.decode_u8(p + 17)
		objs.append([bytes.decode_u8(p), bytes.decode_u32(p + 1),
				Vector3(bytes.decode_s16(p + 5) * XZ_STEP, bytes.decode_s16(p + 7) * Y_STEP, bytes.decode_s16(p + 9) * XZ_STEP),
				dq_quat(bytes.decode_s16(p + 11), bytes.decode_s16(p + 13), bytes.decode_s16(p + 15)),
				bytes.slice(p + OBJ_HEAD, p + OBJ_HEAD + n)])
		p += OBJ_HEAD + n
	return {"seq": bytes.decode_u16(2), "host_ms": bytes.decode_u32(4), "part": (part_byte >> 4) & 0xF,
			"parts": part_byte & 0xF, "agents": agents, "peds": peds, "cars": cars, "objs": objs}
