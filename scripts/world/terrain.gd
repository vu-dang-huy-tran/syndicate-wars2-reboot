extends RefCounted
## terrain.gd – DAS GELÄNDE: eine Höhenkarte über der ganzen Stadt. Straßen steigen und fallen mit ihr, Gehwege
## liegen 10 cm darüber, Häuser stehen auf ebenen Sockeln (Oberkante = höchster Punkt unter dem Grundriss).
##
## RASTER: Punkte alle CELL = 6 m. Beim 66-m-Blockraster (11 Zellen) lagen Blockmitten und Bordsteinkanten (±30 / ±36 m)
## genau auf Rasterpunkten. Seit der 9-m-Fahrbahn (2026-10-21) misst der Block 73 m – kein Vielfaches von 6. Damit die
## 10-cm-Platte trotzdem überall exakt parallel über der Fahrbahn liegt, bekommt das Fahrbahnnetz an jeder Bordsteinlinie
## eine eigene Stützlinie (terrain_builder.support_lines); die Platte setzt ihre Kanten ohnehin dorthin. Ohne sie
## schnitte die Straßenfläche zwischen zwei Rasterpunkten durch den Gehweg bzw. sänke vor dem Bordstein ab.
##
## Die Karte deckt die Stadt samt Rand (±498 m, 167 Punkte je Achse). Außerhalb gilt der Randwert.
##
## STATISCH wie street_layout.gd und Districts.block_overrides: city_builder setzt die Karte vor dem Stadtbau aus der
## Mission (leer/flach im freien Spiel), und jedes System fragt height_at(x, z). Solange active false ist, liefert
## height_at 0 – alle Stellen, die das Gelände beachten, verhalten sich dann wie vorher.
##
## SPEICHERN: Höhen in Zentimetern als int16, mit Deflate gepackt und Base64 – eine flache Karte sind ~100 Byte,
## eine hügelige einige KB. (mission_data: city.terrain = {"cell", "size", "origin", "data"})

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")

const CELL := 6.0
const HALF_EXTENT := 498.0             # ±498 m: 83 Zellen je Seite
const SIZE := 167                      # Punkte je Achse (2 · 83 + 1)
const MIN_HEIGHT := -30.0
const MAX_HEIGHT := 80.0
const ENCODING := "s16cm-deflate-b64"

## Höhen, Zeilen entlang x (index = iz * SIZE + ix)
static var heights: PackedFloat32Array = PackedFloat32Array()
## true, sobald irgendein Punkt nicht 0 ist
static var active := false
## Ebene Flächen der Blöcke (block_builder, PAD_APRON): Vector2i (Block) -> [{"rect": Rect2, "base": float}]
static var block_pads: Dictionary = {}
const PAD_APRON := 3.0
## FREIE KARTEN (freeform/freeform_builder.gd): Boden-Oberkante aus dem Flächenraster der gezeichneten Straßen
## (GroundIndex.ground_at: Fahrbahn, Gehweg +0,1, Hausflächen) statt aus dem 66-m-Blockraster. ground_at fragt es
## ZUERST. Auf der Rasterstadt bleibt es leer – dann rechnet ground_at genau wie bisher. reset() und
## set_from_city() leeren es: Ein vergessener Rest aus einer freien Karte verböge sonst jede Höhe der Rasterstadt.
static var ground_override := Callable()


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Geländehöhe an (x, z), bilinear zwischen den Rasterpunkten. 0 ohne Gelände.
static func height_at(x: float, z: float) -> float:
	if not active:
		return 0.0
	var fx := clampf((x + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var fz := clampf((z + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var ix := mini(int(fx), SIZE - 2)
	var iz := mini(int(fz), SIZE - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * SIZE + ix
	var a := heights[i]
	var b := heights[i + 1]
	var c := heights[i + SIZE]
	var d := heights[i + SIZE + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


static func height_at_v(p: Vector3) -> float:
	return height_at(p.x, p.z)


## BODEN-OBERKANTE an (x, z): auf einem Block die Gehwegplatte (unter Häusern auf deren ebener Fläche, dazwischen
## die Rampen), auf geschlossenen Straßen und Wahrzeichen-Plätzen die Platte, sonst die Fahrbahn. Ohne Gelände
## genau die alten Werte (Gehweg 0,1, Fahrbahn 0). Für Figuren, Möbel, Spawns – height_at ist nur die Fahrbahn.
static func ground_at(x: float, z: float) -> float:
	if ground_override.is_valid():
		return float(ground_override.call(x, z))
	var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	var on_block := absf(x - bx) <= half and absf(z - bz) <= half
	var raw := height_at(x, z)
	if on_block:
		var cell := Vector2i(roundi(bx / Config.BLOCK_SPACING), roundi(bz / Config.BLOCK_SPACING))
		return pad_surface(block_pads.get(cell, []), x, z)
	if Districts.in_superblock(Vector3(x, 0.0, z)) or StreetLayout.covered(Vector3(x, 0.0, z)):
		return raw + Config.SIDEWALK_HEIGHT
	return raw


## Oberkante über ebenen Flächen: Gelände + Gehweghöhe, unter einem Pad eben auf dessen Höhe, im Rand PAD_APRON
## weich dazwischen; in mehreren Pads (Aufsatz auf Sockel) gilt das höchste.
static func pad_surface(list: Array, x: float, z: float) -> float:
	var raw := height_at(x, z) + Config.SIDEWALK_HEIGHT
	if list.is_empty():
		return raw
	var inside := -INF
	var wsum := 0.0
	var bsum := 0.0
	var offset := 0.0   # größter Versatz einer beteiligten Hausfläche zum Hang (curb_keep)
	for pad: Dictionary in list:
		var r: Rect2 = pad["rect"]
		var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		var d := maxf(dx, dz)
		if d <= 0.0:
			inside = maxf(inside, float(pad["base"]))
			continue
		if d >= PAD_APRON:
			continue
		var w := 1.0 - smoothstep(0.0, PAD_APRON, d)
		wsum += w
		bsum += w * float(pad["base"])
		offset = maxf(offset, absf(float(pad["base"]) - raw))
	if inside > -INF:
		return inside
	if wsum <= 0.0:
		return raw
	return lerpf(raw, bsum / wsum, minf(wsum, 1.0) * curb_keep(x, z, offset))


## BORDSTEIN-STREIFEN (2026-09-30). Der Rand PAD_APRON (3 m) reichte bei 3,5 m Gehweg vor der Hausflucht
## (Config.SIDEWALK_SETBACK, seit 2026-10-21 5,5 m) fast bis an den Bordstein. Liegt eine Hausfläche weit neben dem Hang (ihre Höhe gilt an der
## Tür, die Hausecken stehen am Hang 1–4 m höher oder tiefer), war der GANZE Gehweg davor steiler als 25°: Nur der
## äußerste halbe Meter folgte dem Hang, und den trägt Recast mit dem Figurenradius (0,5 m) ab. Gemessen auf der
## Hügelkarte (10 m hoch, sigma 22 m, kleine Karte): 12 % des Rings um die Blöcke ohne Netz, 11 Schnitte, der Gehweg an
## der Kuppe eine Insel ohne Weg hinab; der Streifen 0,5–2 m am Bordstein zu 8,1 % steiler als 25° – das Gelände dort 0 %.
## Jetzt folgt ein Streifen von CURB_STRIP Metern ab Bordstein dem Hang (Gelände + Gehweghöhe, wie in der Ebene); die
## Rampe zur Hausfläche liegt zwischen ihm und der Hausflucht (CURB_FADE, bis 3,5 m; die Flucht liegt bei 5,5 m). 2,5 m, weil Recast an beiden
## Seiten eine Zelle (0,5 m) abträgt – übrig bleiben drei Zellen, genug, dass ein Hindernis im Streifen ihn nicht
## gleich wieder durchtrennt. Nur wo eine Hausfläche deutlich neben dem Hang liegt (Versatz CURB_GUARD_FROM..FULL):
## Bis 0,8 m war die alte 3-m-Rampe begehbar (höchstens 0,4 m Anstieg je Meter, 22°), dort bleibt alles, wie es war –
## auch der ebene Weg zu Türen abseits der Frontmitte. Gezählt wird der Versatz JEDER beteiligten Fläche, nicht der
## gemischten Höhe: Zwischen zwei Nachbarhäusern 3 m verschiedener Höhe liegt die Mischung nahe am Hang, der Gehweg
## davor kippt aber in Laufrichtung (gemessen: ein Schnitt am Übergang zweier Hausflächen 0,57 / 3,57 m).
## Die Gehwegplatte bekommt an den Grenzen des Streifens eigene Stützstellen (city_builder._pad_cuts).
## Danach auf derselben Karte: 0,5 % des Rings ohne Netz (fast nur Straßenmöbel am Bordstein, die den Gehweg auch in
## der Ebene durchtrennen), Streifen 0,3 % steiler als 25°, der Weg von der Kuppe bergab ist wieder da.
## Ohne Gelände gibt es keine Pads (block_pads bleibt leer) – die flache Stadt kommt hier nie an.
const CURB_STRIP := 2.5
const CURB_FADE := 1.0
const CURB_GUARD_FROM := 0.8
const CURB_GUARD_FULL := 1.1


## Anteil der Hausflächen-Rampe, der an (x, z) bleiben darf: 1 = unverändert, 0 = Gelände (Bordstein-Streifen).
## offset: wie weit die am weitesten abweichende beteiligte Hausfläche hier neben dem Hang liegt (Meter).
static func curb_keep(x: float, z: float, offset: float) -> float:
	if offset <= CURB_GUARD_FROM:
		return 1.0
	var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var edge := Config.SIDEWALK_SIZE / 2.0 - maxf(absf(x - bx), absf(z - bz))   # Abstand zum Bordstein
	var keep := smoothstep(CURB_STRIP, CURB_STRIP + CURB_FADE, edge)
	return lerpf(1.0, keep, smoothstep(CURB_GUARD_FROM, CURB_GUARD_FULL, offset))


## Höhe und Steigung an (x, z): Vector3(h, dh/dx, dh/dz). Ein Aufruf je Fahrzeug und Bild – keine Physikabfrage.
static func sample_grad(x: float, z: float) -> Vector3:
	if not active:
		return Vector3.ZERO
	var fx := clampf((x + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var fz := clampf((z + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var ix := mini(int(fx), SIZE - 2)
	var iz := mini(int(fz), SIZE - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * SIZE + ix
	var a := heights[i]
	var b := heights[i + 1]
	var c := heights[i + SIZE]
	var d := heights[i + SIZE + 1]
	var h := lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)
	var dx := lerpf(b - a, d - c, tz) / CELL
	var dz := lerpf(c - a, d - b, tx) / CELL
	return Vector3(h, dx, dz)


## Höhe über dem Gelände (Figuren, Fahrzeuge: „steht jemand erhöht?“) – ohne Gelände einfach y
static func above_ground(p: Vector3) -> float:
	return p.y - height_at(p.x, p.z)


## Punkt auf den Boden setzen (Straßenhöhe + lift)
static func on_ground(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, height_at(p.x, p.z) + lift, p.z)


## Höchster und tiefster Geländepunkt unter einem achsparallelen Rechteck (Mitte x/z, halbe Kanten). Geprüft
## werden die Ecken, die Mitte und alle Rasterpunkte im Inneren – die Fläche ist bilinear, ihre Extreme liegen
## also genau auf solchen Punkten.
static func range_under(center: Vector3, half_x: float, half_z: float) -> Vector2:
	if not active:
		return Vector2.ZERO
	var lo := INF
	var hi := -INF
	for p: Vector2 in [Vector2(-half_x, -half_z), Vector2(half_x, -half_z), Vector2(-half_x, half_z), Vector2(half_x, half_z), Vector2.ZERO]:
		var h := height_at(center.x + p.x, center.z + p.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	var x0 := int(ceil((center.x - half_x + HALF_EXTENT) / CELL))
	var x1 := int(floor((center.x + half_x + HALF_EXTENT) / CELL))
	var z0 := int(ceil((center.z - half_z + HALF_EXTENT) / CELL))
	var z1 := int(floor((center.z + half_z + HALF_EXTENT) / CELL))
	for iz in range(maxi(z0, 0), mini(z1, SIZE - 1) + 1):
		for ix in range(maxi(x0, 0), mini(x1, SIZE - 1) + 1):
			var h := heights[iz * SIZE + ix]
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)


## Neigung (Anstieg je Meter) an einer Stelle in Richtung dir (x/z)
static func slope_along(p: Vector3, dir: Vector3, step := 1.0) -> float:
	if not active:
		return 0.0
	var d := Vector3(dir.x, 0.0, dir.z).normalized() * step
	return (height_at(p.x + d.x, p.z + d.z) - height_at(p.x - d.x, p.z - d.z)) / (2.0 * step)


## Flächennormale an (x, z)
static func normal_at(x: float, z: float) -> Vector3:
	if not active:
		return Vector3.UP
	var e := CELL * 0.5
	var dx := height_at(x + e, z) - height_at(x - e, z)
	var dz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


# ==============================================================================
#  AUS DER MISSION / IN DIE MISSION
# ==============================================================================

static func blank() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	out.fill(0.0)
	return out


## Karte aus dem Missionsabschnitt city.terrain setzen (vor dem Stadtbau). Flach, wenn nichts da ist.
static func set_from_city(city: Dictionary) -> void:
	var terrain: Variant = city.get("terrain", {})
	heights = decode(terrain if terrain is Dictionary else {})
	flatten_landmarks(heights)
	active = _any(heights)
	block_pads = {}
	ground_override = Callable()


## FREIE KARTEN: die ANGEGLICHENE Arbeitskopie der Höhen setzen (freeform/terrain_conform.gd: Straßenprofile,
## ebene Kreuzungen, Hausflächen). Ohne flatten_landmarks – die Wahrzeichen der Rasterstadt gibt es dort nicht, ihr
## Einebnen drückte sonst mitten in die gezeichnete Stadt 18-m-Mulden. Die Werte werden übernommen, nicht kopiert.
static func set_working_heights(values: PackedFloat32Array) -> void:
	heights = values if values.size() == SIZE * SIZE else blank()
	active = _any(heights)
	block_pads = {}


static func reset() -> void:
	heights = PackedFloat32Array()
	active = false
	block_pads = {}
	ground_override = Callable()


static func _any(values: PackedFloat32Array) -> bool:
	for v in values:
		if absf(v) > 0.005:
			return true
	return false


static func decode(terrain: Dictionary) -> PackedFloat32Array:
	var out := blank()
	if terrain.is_empty() or String(terrain.get("encoding", "")) != ENCODING:
		return out
	if int(terrain.get("size", 0)) != SIZE or not is_equal_approx(float(terrain.get("cell", 0.0)), CELL):
		push_warning("Gelände: anderes Raster in der Mission (%s) – wird flach geladen" % str(terrain.get("size")))
		return out
	var packed := Marshalls.base64_to_raw(String(terrain.get("data", "")))
	var raw := packed.decompress(SIZE * SIZE * 2, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != SIZE * SIZE * 2:
		push_warning("Gelände: Daten beschädigt – wird flach geladen")
		return out
	for i in SIZE * SIZE:
		out[i] = float(raw.decode_s16(i * 2)) / 100.0
	return out


## Für die Mission: {} bei flacher Karte (hält die JSON klein und das freie Spiel unverändert)
static func encode(values: PackedFloat32Array) -> Dictionary:
	if values.size() != SIZE * SIZE or not _any(values):
		return {}
	var raw := PackedByteArray()
	raw.resize(SIZE * SIZE * 2)
	for i in SIZE * SIZE:
		raw.encode_s16(i * 2, clampi(roundi(values[i] * 100.0), -32000, 32000))
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return {"encoding": ENCODING, "cell": CELL, "size": SIZE, "data": Marshalls.raw_to_base64(packed)}


## Wahrzeichen stehen auf einer großen ebenen Platte: Das Gelände darunter wird auf seinen Mittelwert gesetzt und
## nach außen über RIM Meter weich angeglichen. Ohne das stünden Stadion und Tempel halb in der Luft.
const RIM := 18.0


static func flatten_landmarks(values: PackedFloat32Array) -> void:
	if not _any(values):
		return
	for landmark: Dictionary in Districts.layout_for(Config.layout_half()):   # kleinere Stadt einer Mission (city_size.gd): wo sie wirklich stehen
		var center := Districts.landmark_center(landmark)
		var half := Districts.landmark_slab(landmark) / 2.0 + 3.0
		flatten_rect(values, center, half, half, RIM)


## Rechteck (Mitte, halbe Kanten) auf seine mittlere Höhe einebnen, Rand über rim Meter weich angleichen
static func flatten_rect(values: PackedFloat32Array, center: Vector3, half_x: float, half_z: float, rim: float) -> void:
	var sum := 0.0
	var count := 0
	var reach_x := half_x + rim
	var reach_z := half_z + rim
	var x0 := maxi(int(floor((center.x - reach_x + HALF_EXTENT) / CELL)), 0)
	var x1 := mini(int(ceil((center.x + reach_x + HALF_EXTENT) / CELL)), SIZE - 1)
	var z0 := maxi(int(floor((center.z - reach_z + HALF_EXTENT) / CELL)), 0)
	var z1 := mini(int(ceil((center.z + reach_z + HALF_EXTENT) / CELL)), SIZE - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := point(ix, iz)
			if absf(p.x - center.x) <= half_x and absf(p.z - center.z) <= half_z:
				sum += values[iz * SIZE + ix]
				count += 1
	if count == 0:
		return
	var level := sum / float(count)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := point(ix, iz)
			var out_x := maxf(absf(p.x - center.x) - half_x, 0.0)
			var out_z := maxf(absf(p.z - center.z) - half_z, 0.0)
			var d := maxf(out_x, out_z)
			if d > rim:
				continue
			var w := 1.0 if d <= 0.0 else smoothstep(1.0, 0.0, d / maxf(rim, 0.01))
			var i := iz * SIZE + ix
			values[i] = lerpf(values[i], level, w)


static func point(ix: int, iz: int) -> Vector3:
	return Vector3(-HALF_EXTENT + ix * CELL, 0.0, -HALF_EXTENT + iz * CELL)


static func index_near(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(roundi((x + HALF_EXTENT) / CELL), 0, SIZE - 1), clampi(roundi((z + HALF_EXTENT) / CELL), 0, SIZE - 1))


# ==============================================================================
#  PINSEL (Editor) – arbeiten auf einer übergebenen Karte, nicht auf der statischen
# ==============================================================================

const BRUSH_RAISE := "raise"
const BRUSH_LOWER := "lower"
const BRUSH_SMOOTH := "smooth"
const BRUSH_FLATTEN := "flatten"
const BRUSH_RESET := "reset"

## Ein Pinselstrich-Schritt. amount: Meter bei voller Wirkung (Mitte); target: Zielhöhe für FLATTEN.
## Liefert das berührte Rechteck in Rasterindizes (x0, z0, x1, z1) – der Editor baut nur dort die Vorschau neu.
static func brush(values: PackedFloat32Array, mode: String, center: Vector3, radius: float, amount: float,
		target := 0.0) -> Rect2i:
	var x0 := maxi(int(floor((center.x - radius + HALF_EXTENT) / CELL)), 0)
	var x1 := mini(int(ceil((center.x + radius + HALF_EXTENT) / CELL)), SIZE - 1)
	var z0 := maxi(int(floor((center.z - radius + HALF_EXTENT) / CELL)), 0)
	var z1 := mini(int(ceil((center.z + radius + HALF_EXTENT) / CELL)), SIZE - 1)
	var source := values.duplicate() if mode == BRUSH_SMOOTH else values
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := point(ix, iz)
			var d := Vector2(p.x - center.x, p.z - center.z).length()
			if d > radius:
				continue
			# weicher Abfall zum Rand (Kosinus): Hügel statt Tafelberge
			var w := 0.5 + 0.5 * cos(PI * d / radius)
			var i := iz * SIZE + ix
			match mode:
				BRUSH_RAISE:
					values[i] = values[i] + amount * w
				BRUSH_LOWER:
					values[i] = values[i] - amount * w
				BRUSH_FLATTEN:
					values[i] = lerpf(values[i], target, clampf(w * 0.6, 0.0, 1.0))
				BRUSH_RESET:
					values[i] = lerpf(values[i], 0.0, clampf(w * 0.6, 0.0, 1.0))
				BRUSH_SMOOTH:
					var sum := 0.0
					var n := 0
					for oz in range(-1, 2):
						for ox in range(-1, 2):
							var jx := clampi(ix + ox, 0, SIZE - 1)
							var jz := clampi(iz + oz, 0, SIZE - 1)
							sum += source[jz * SIZE + jx]
							n += 1
					values[i] = lerpf(source[i], sum / float(n), clampf(w * 0.8, 0.0, 1.0))
			values[i] = clampf(values[i], MIN_HEIGHT, MAX_HEIGHT)
	return Rect2i(x0, z0, x1 - x0, z1 - z0)


## Höhe einer übergebenen Karte an (x, z) (wie height_at, aber ohne die statische Karte)
static func sample(values: PackedFloat32Array, x: float, z: float) -> float:
	if values.size() != SIZE * SIZE:
		return 0.0
	var fx := clampf((x + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var fz := clampf((z + HALF_EXTENT) / CELL, 0.0, float(SIZE - 1))
	var ix := mini(int(fx), SIZE - 2)
	var iz := mini(int(fz), SIZE - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * SIZE + ix
	return lerpf(lerpf(values[i], values[i + 1], tx), lerpf(values[i + SIZE], values[i + SIZE + 1], tx), tz)
