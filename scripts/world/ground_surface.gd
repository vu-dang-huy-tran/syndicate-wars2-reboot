extends RefCounted
## ground_surface.gd – WORAUF STEHT MAN HIER? Untergrund je Stelle für das Lauftempo (Nutzer 2026-09-30: „warum laufen
## alle gleich schnell einen Hügel hoch/runter – beachte die Untergründe“). walker.gd fragt alle JAM_SAMPLE Sekunden
## pace_at() und multipliziert das Tempo damit (zusammen mit der Hangneigung, siehe walker._ground_refresh).
##
## Quellen, in dieser Reihenfolge:
##   1. Gemalte Flächen (surface_paint.gd: GRASS, WATER) – Editor-Pinsel, Rasterstadt und freie Karte.
##   2. Hier eingetragene Flächen (mark_rect/mark_poly): Rasen der Grünanlagen (block_builder._build_green), der
##      Zentralpark (park.gd), Grasflächen der freien Karte (freeform_builder, Füllung "grass"). Dasselbe 2-m-Raster
##      wie surface_paint (index_of), nur zur Laufzeit – nichts davon wird gespeichert.
##   3. Freie Karte mit Boden „dirt“: offener Boden (GroundIndex.OPEN) ist Erde.
##   Sonst: harter Belag (Asphalt, Pflaster, Beton, Innenräume) = volles Tempo.
## Dachgärten stehen bewusst NICHT drin: Das Raster ist flach, ein Dachrasen bremste sonst auch die Leute auf der
## Straße darunter (walker prüft ohnehin nur Figuren am Boden).
##
## Tempo je Untergrund (Anteil vom Belag): Rasen 0,88, Erde/Schotter 0,85, flaches Wasser (waten) 0,5. Bewusst mild –
## ein Agent rennt 6 m/s, auf Rasen 5,3 m/s: sichtbar, aber kein Sumpf.

const Config = preload("res://scripts/config.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")

const HARD := 0
const GRASS := 1
const DIRT := 2
const WATER := 3
const PACE := [1.0, 0.88, 0.85, 0.5]
const GROUND_OPEN := 0           # GroundIndex.OPEN (freie Karte, offener Boden)

static var _cells := PackedByteArray()
static var _marked := false
## Freie Karte mit Boden "dirt": offener Boden zählt als Erde (freeform_builder setzt das)
static var open_dirt := false


static func reset() -> void:
	_cells = PackedByteArray()
	_marked = false
	open_dirt = false


## Untergrund an (x, z): HARD, GRASS, DIRT oder WATER
static func kind_at(x: float, z: float) -> int:
	match SurfacePaint.kind_at(x, z):
		SurfacePaint.GRASS:
			return GRASS
		SurfacePaint.WATER:
			return WATER
	if _marked:
		var index := SurfacePaint.index_of(x, z)
		if index >= 0 and _cells[index] != HARD:
			return _cells[index]
	if open_dirt:
		var gi: Variant = FreeformRuntime.ground_index()
		if gi != null and int(gi.class_at(x, z)) == GROUND_OPEN:
			return DIRT
	return HARD


## Tempo-Anteil des Untergrunds an (x, z) (1 = Belag)
static func pace_at(x: float, z: float) -> float:
	return float(PACE[kind_at(x, z)])


## Rechteck um center (halbe Kanten half) eintragen; keep(x, z) filtert je Zelle (leer = alles)
static func mark_rect(center: Vector2, half: Vector2, kind: int, keep := Callable()) -> void:
	_ensure()
	var r := SurfacePaint.CELL
	var x := center.x - half.x + r * 0.5
	while x < center.x + half.x:
		var z := center.y - half.y + r * 0.5
		while z < center.y + half.y:
			if not keep.is_valid() or bool(keep.call(x, z)):
				var index := SurfacePaint.index_of(x, z)
				if index >= 0:
					_cells[index] = kind
			z += r
		x += r


## Vieleck eintragen (Zellmitte im Vieleck und in keinem der Löcher)
static func mark_poly(poly: PackedVector2Array, kind: int, holes: Array = []) -> void:
	if poly.size() < 3:
		return
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	mark_rect(box.get_center(), box.size * 0.5 + Vector2.ONE * SurfacePaint.CELL, kind,
		func(x: float, z: float) -> bool:
			var q := Vector2(x, z)
			if not Geometry2D.is_point_in_polygon(q, poly):
				return false
			for h: Variant in holes:
				if h is PackedVector2Array and Geometry2D.is_point_in_polygon(q, h):
					return false
			return true)


static func _ensure() -> void:
	if _cells.size() != SurfacePaint.SIZE * SurfacePaint.SIZE:
		_cells = PackedByteArray()
		_cells.resize(SurfacePaint.SIZE * SurfacePaint.SIZE)
	_marked = true
