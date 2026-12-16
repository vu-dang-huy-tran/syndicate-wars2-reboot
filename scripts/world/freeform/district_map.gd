extends RefCounted
## district_map.gd – VIERTEL AUF FREIEN KARTEN (city.base == "freeform").
##
## Die Rasterstadt fragt das Viertel über den Block (Districts.of_block, 66-m-Raster). Eine gezeichnete Stadt hat keine
## Blöcke – deshalb ein eigenes Byte-Raster: 90 x 90 Zellen zu 11 m über ±495 m. 11 m, weil 66 / 11 = 6 und die
## Blockkanten der Rasterstadt (33 · ungerade) genau auf Zellkanten fallen: Eine spätere Umwandlung der Rasterstadt
## (Phase 3) bildet jedes Viertel BLOCKGENAU ab.
##
## Jede Zelle ist ein Index in keys (die Viertel-Schlüssel aus districts.gd) oder 255 = „nächster Saatpunkt“: dann
## gilt dasselbe Viertel, das die Rasterstadt an dieser Stelle hätte (Saatpunkt · 66 m, blockweise gerundet). Eine
## frische Karte ist also ganz 255 und sieht aus wie gewohnt; der Pinsel (Phase 2) malt nur Abweichungen.
##
## Gespeichert wird wie das Gelände: deflate + base64 ("u8-deflate-b64"). Leere data = überall nächster Saatpunkt.
## keys stehen mit in der Datei, damit ein Umbenennen oder Umsortieren in districts.gd alte Karten nicht verdreht.

const Districts = preload("res://scripts/data/districts.gd")
const Config = preload("res://scripts/config.gd")

const CELL := 11.0
const SIZE := 90
const HALF := 495.0          # SIZE * CELL / 2
const NEAREST := 255         # Zelle ohne eigene Zuordnung
const ENCODING := "u8-deflate-b64"

## Viertel-Schlüssel, auf die die Zellen zeigen
var keys: PackedStringArray = PackedStringArray()
## SIZE * SIZE Bytes, Zeile für Zeile (Index = j * SIZE + i, i längs x, j längs z)
var cells: PackedByteArray = PackedByteArray()

## Vorberechnetes „nächster Saatpunkt“-Raster (einmal je Prozess; nur Packed-Arrays – nichts, was beim Beenden
## als Objekt übrig bliebe)
static var _default_keys: PackedStringArray = PackedStringArray()
static var _default_cells: PackedByteArray = PackedByteArray()


## Karte ohne eigene Zuordnung: überall das Viertel der Rasterstadt an dieser Stelle
static func nearest_seed():
	var map = new()
	map.keys = PackedStringArray(Districts.DISTRICTS.keys())
	map.cells.resize(SIZE * SIZE)
	map.cells.fill(NEAREST)
	return map


## Aus dem Missionsabschnitt layout.districts lesen. Tolerant: Fehlendes, fremdes Raster oder kaputte Daten ergeben
## die Saatpunkt-Karte (mit Warnung), nie einen Abbruch.
static func decode(d: Dictionary):
	var map = nearest_seed()
	if d.is_empty():
		return map
	var raw_keys: Variant = d.get("keys", [])
	if raw_keys is Array and not (raw_keys as Array).is_empty():
		var list := PackedStringArray()
		for key: Variant in raw_keys:
			list.append(str(key))
		map.keys = list
	var data := str(d.get("data", ""))
	if data == "":
		return map
	if str(d.get("encoding", ENCODING)) != ENCODING or int(d.get("size", SIZE)) != SIZE \
			or not is_equal_approx(float(d.get("cell", CELL)), CELL):
		push_warning("Viertelkarte: anderes Raster in der Mission – es gelten die Saatpunkte")
		return map
	var raw := Marshalls.base64_to_raw(data).decompress(SIZE * SIZE, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != SIZE * SIZE:
		push_warning("Viertelkarte: Daten beschädigt – es gelten die Saatpunkte")
		return map
	map.cells = raw
	return map


## Für den Missionsabschnitt. Nur Saatpunkte = leere data (die Datei bleibt klein und lesbar).
func encode() -> Dictionary:
	var out := {"cell": int(CELL), "size": SIZE, "encoding": ENCODING,
		"keys": Array(keys if not keys.is_empty() else PackedStringArray(Districts.DISTRICTS.keys())), "data": ""}
	if is_painted():
		out["data"] = Marshalls.raw_to_base64(cells.compress(FileAccess.COMPRESSION_DEFLATE))
	return out


## Hat irgendeine Zelle eine eigene Zuordnung?
func is_painted() -> bool:
	if cells.size() != SIZE * SIZE:
		return false
	for v in cells:
		if v != NEAREST:
			return true
	return false


## Viertel-Schlüssel an einer Weltstelle (x, z). Außerhalb der Karte gilt die Randzelle.
func at(x: float, z: float) -> String:
	var idx := _index(x, z)
	var v: int = cells[idx] if cells.size() == SIZE * SIZE else NEAREST
	if v < keys.size():
		return keys[v]
	_ensure_defaults()
	return _default_keys[_default_cells[idx]]


## Dieselbe Frage mit Vector3 – passt direkt als Districts.position_override (Callable (pos: Vector3) -> String)
func at_position(pos: Vector3) -> String:
	return at(pos.x, pos.z)


## Zelle (i, j) einem Viertel zuordnen; "" = zurück auf den nächsten Saatpunkt.
func set_cell(i: int, j: int, key: String) -> void:
	if i < 0 or j < 0 or i >= SIZE or j >= SIZE:
		return
	if cells.size() != SIZE * SIZE:
		cells.resize(SIZE * SIZE)
		cells.fill(NEAREST)
	cells[j * SIZE + i] = _key_index(key)


## Alle Zellen, deren Mitte im Rechteck (Weltkoordinaten x, z) liegt, einem Viertel zuordnen ("" = Saatpunkt).
func paint(rect: Rect2, key: String) -> void:
	var v := _key_index(key)
	if cells.size() != SIZE * SIZE:
		cells.resize(SIZE * SIZE)
		cells.fill(NEAREST)
	var i0 := clampi(ceili((rect.position.x + HALF) / CELL - 0.5), 0, SIZE - 1)
	var i1 := clampi(floori((rect.end.x + HALF) / CELL - 0.5), 0, SIZE - 1)
	var j0 := clampi(ceili((rect.position.y + HALF) / CELL - 0.5), 0, SIZE - 1)
	var j1 := clampi(floori((rect.end.y + HALF) / CELL - 0.5), 0, SIZE - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			cells[j * SIZE + i] = v


func _key_index(key: String) -> int:
	if key == "":
		return NEAREST
	var k := keys.find(key)
	if k < 0:
		if keys.size() >= NEAREST:
			return NEAREST
		keys.append(key)
		k = keys.size() - 1
	return k


static func _index(x: float, z: float) -> int:
	var i := clampi(floori((x + HALF) / CELL), 0, SIZE - 1)
	var j := clampi(floori((z + HALF) / CELL), 0, SIZE - 1)
	return j * SIZE + i


## Saatpunkt-Raster einmal ausrechnen. Bewusst NICHT über Districts.of_block: Das fragt auf freien Karten die
## position_override – und die zeigt hierher (Endlosschleife). Dieselbe Formel wie of_block ohne Übermalung.
static func _ensure_defaults() -> void:
	if _default_cells.size() == SIZE * SIZE:
		return
	_default_keys = PackedStringArray(Districts.DISTRICTS.keys())
	var table := PackedByteArray()
	table.resize(SIZE * SIZE)
	for j in SIZE:
		for i in SIZE:
			var gx := roundi((-HALF + (i + 0.5) * CELL) / Config.BLOCK_SPACING)
			var gz := roundi((-HALF + (j + 0.5) * CELL) / Config.BLOCK_SPACING)
			var best := 0
			var best_distance := INF
			for k in _default_keys.size():
				var seed_block: Vector2i = Districts.DISTRICTS[_default_keys[k]]["seed"]
				var d := Vector2(gx - seed_block.x, gz - seed_block.y).length_squared()
				if d < best_distance:
					best_distance = d
					best = k
			table[j * SIZE + i] = best
	_default_cells = table
