extends RefCounted
## street_layout.gd – WELCHE STRASSENABSCHNITTE ES GIBT. Die Stadt bleibt ein 66-m-Raster (Config.BLOCK_SPACING),
## aber eine Mission kann einzelne Abschnitte zwischen zwei Kreuzungen STREICHEN (Straßen-Editor): Dort liegt dann
## eine Gehwegplatte über der Fahrbahn wie bei den Wahrzeichen-Superblöcken, es fährt nichts, und die beiden
## Blöcke daneben hängen zu Fuß zusammen. So entstehen Sackgassen, T-Kreuzungen, lange Blöcke und Fußgängerzonen.
##
## Kreuzungen tragen dieselben Indizes wie im Verkehr (traffic.gd _lines): Linie i liegt bei (i - half + 0,5) · 66,
## i = 0 .. 2·half-1. Ein Abschnitt heißt "x:i:j" (von Kreuzung (i, j) nach (i+1, j), also entlang x) oder
## "z:i:j" (von (i, j) nach (i, j+1)). Die Tabelle ist statisch: city_builder setzt sie vor dem Stadtbau aus der
## Mission (leer im freien Spiel), und jedes System fragt dieselbe Stelle – Verkehr, Zebrastreifen, Drohnen,
## Minikarte, Passanten.

const Config = preload("res://scripts/config.gd")

## gestrichene Abschnitte: Schlüssel -> true
static var removed: Dictionary = {}


static func set_from_city(city: Dictionary) -> void:
	removed = {}
	var streets: Variant = city.get("streets", {})
	if not (streets is Dictionary):
		return
	var list: Variant = (streets as Dictionary).get("removed", [])
	if not (list is Array):
		return
	for key: Variant in list:
		if key is String and _valid(key):
			removed[key] = true


static func _valid(key: String) -> bool:
	var parts := key.split(":")
	if parts.size() != 3 or not (parts[0] == "x" or parts[0] == "z"):
		return false
	var n := line_count()
	var i := int(parts[1])
	var j := int(parts[2])
	if parts[0] == "x":
		return i >= 0 and i < n - 1 and j >= 0 and j < n
	return i >= 0 and i < n and j >= 0 and j < n - 1


static func line_count() -> int:
	return Config.half_blocks() * 2


static func line_pos(i: int) -> float:
	return (float(i - Config.half_blocks()) + 0.5) * Config.BLOCK_SPACING


static func junction(cell: Vector2i) -> Vector3:
	return Vector3(line_pos(cell.x), 0.0, line_pos(cell.y))


## Schlüssel des Abschnitts zwischen zwei benachbarten Kreuzungen
static func key(a: Vector2i, b: Vector2i) -> String:
	if a.y == b.y:
		return "x:%d:%d" % [mini(a.x, b.x), a.y]
	return "z:%d:%d" % [a.x, mini(a.y, b.y)]


static func is_open(a: Vector2i, b: Vector2i) -> bool:
	return removed.is_empty() or not removed.has(key(a, b))


## Beide Kreuzungen eines Abschnitts
static func ends(segment: String) -> Array[Vector2i]:
	var parts := segment.split(":")
	var a := Vector2i(int(parts[1]), int(parts[2]))
	var b := a + (Vector2i(1, 0) if parts[0] == "x" else Vector2i(0, 1))
	return [a, b]


## Führt an dieser Kreuzung GAR KEIN Abschnitt mehr weg? (Dann gibt es sie nicht – wie in einem Superblock.)
static func junction_closed(cell: Vector2i) -> bool:
	if removed.is_empty():
		return false
	var n := line_count()
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var other := cell + step
		if other.x < 0 or other.y < 0 or other.x >= n or other.y >= n:
			continue
		if not removed.has(key(cell, other)):
			return false
	return true


## Fahrbahn-Rechteck (x/z) eines Abschnitts: zwischen den beiden Kreuzungsquadraten, so breit wie die Straße
static func strip(segment: String) -> Rect2:
	var pair := ends(segment)
	var a := junction(pair[0])
	var b := junction(pair[1])
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	if pair[0].y == pair[1].y:
		return Rect2(a.x + half_street, a.z - half_street, b.x - a.x - 2.0 * half_street, 2.0 * half_street)
	return Rect2(a.x - half_street, a.z + half_street, 2.0 * half_street, b.z - a.z - 2.0 * half_street)


## Liegt der Punkt auf einer Fahrbahn, die zugedeckt ist (gestrichener Abschnitt oder Kreuzung ohne Abschnitt)?
static func covered(pos: Vector3) -> bool:
	if removed.is_empty():
		return false
	var spacing := Config.BLOCK_SPACING
	var half := Config.half_blocks()
	var half_street := (spacing - Config.SIDEWALK_SIZE) / 2.0
	# nächste Linie in x und z (Index)
	var ix := clampi(int(floor(pos.x / spacing)) + half, 0, line_count() - 1)
	var iz := clampi(int(floor(pos.z / spacing)) + half, 0, line_count() - 1)
	var on_x := absf(pos.x - line_pos(ix)) <= half_street + 0.05   # auf einer Nord-Süd-Straße
	var on_z := absf(pos.z - line_pos(iz)) <= half_street + 0.05   # auf einer Ost-West-Straße
	if on_x and on_z:
		return junction_closed(Vector2i(ix, iz))
	if on_x:
		# zwischen Kreuzung (ix, j) und (ix, j+1)
		var j := int(floor((pos.z - line_pos(0)) / spacing))
		return j >= 0 and j < line_count() - 1 and removed.has("z:%d:%d" % [ix, j])
	if on_z:
		var i := int(floor((pos.x - line_pos(0)) / spacing))
		return i >= 0 and i < line_count() - 1 and removed.has("x:%d:%d" % [i, iz])
	return false


## Nächster Abschnitt zu einem Weltpunkt (für den Editor): Schlüssel oder "" (Punkt nicht auf einer Straße)
static func segment_at(pos: Vector3) -> String:
	var spacing := Config.BLOCK_SPACING
	var half := Config.half_blocks()
	var half_street := (spacing - Config.SIDEWALK_SIZE) / 2.0 + 1.5
	var ix := clampi(int(floor(pos.x / spacing)) + half, 0, line_count() - 1)
	var iz := clampi(int(floor(pos.z / spacing)) + half, 0, line_count() - 1)
	var dx := absf(pos.x - line_pos(ix))
	var dz := absf(pos.z - line_pos(iz))
	if dx <= half_street and dx <= dz:
		var j := int(floor((pos.z - line_pos(0)) / spacing))
		if j >= 0 and j < line_count() - 1:
			return "z:%d:%d" % [ix, j]
	if dz <= half_street:
		var i := int(floor((pos.x - line_pos(0)) / spacing))
		if i >= 0 and i < line_count() - 1:
			return "x:%d:%d" % [i, iz]
	return ""
