extends RefCounted
## freeform_ground.gd – OFFENER BODEN der gezeichneten (Freiform-)Karten: alles, was weder Fahrbahn noch Pflaster ist.
##
## KEIN SENKEN, KEIN ÜBERLAPP: Die Bodenkacheln (6-m-Raster des Geländes, 12 x 12 Kacheln à 14 Zellen wie
## terrain_builder) werden EXAKT an der befestigten Fläche (faces.paved_union = Fahrbahn + Pflaster) ausgeschnitten –
## nur in Randzellen per Geometry2D, volle Zellen bleiben schlichte Quads. Der Asphalt liegt auf Bodenhöhe ohne Boden
## darunter, das Pflaster 10 cm darüber: Nirgends liegen zwei Flächen koplanar übereinander, also flimmert auch bei
## Zoom 20 nichts. (Die Rasterstadt versenkt ihren Boden unter den Blöcken – das geht hier nicht, die Flächen sind krumm.)
##
## HÖHEN: Auf dem Gelände liegt jedes Stück in GENAU einem Geländedreieck (Randzellen werden erst entlang derselben
## Diagonale wie terrain_builder in zwei Dreiecke geteilt, dann geschnitten). Die Höhe ist die Dreiecksebene
## (height_tri) – dieselbe Formel wie Kollision, road_mesher und GroundIndex.ground_at: Netz = Kollider = Abfrage.
## Normalen: bilinear aus den Rasterpunkt-Normalen (normal_at) – EINE Quelle für Boden, Fahrbahn, Kreuzung und Band.
##
## KOLLISION: flache Karte = EIN Quader (Oberkante y = 0) unter allem, wie die Rasterstadt; Gelände = je Kachel die
## volle (ungeschnittene) Dreiecksfläche als ConcavePolygonShape3D – sie trägt auch die Fahrbahn, denn der Asphalt
## selbst hat keinen Kollider. Beides auf LAYER_GROUND unter navigation.streets (dort wird nichts geparst).
##
## NAVIGATION: open_faces() liefert alle Dreiecke des offenen Bodens für die Gehweg-Region (freeform_navigation).
##
## RÜCKGABE von build(): Kachel (Vector2i) -> {"mesh": MeshInstance3D|null, "body": StaticBody3D|null,
## "faces": PackedVector3Array, "sig": Eingaben}; auf flachen Karten zusätzlich BOX_KEY -> {"mesh": null, "body": Quader,
## "faces": []}.
##
## EDITOR (rebuild_rect): Eine Kachel hängt nur an den befestigten Teilen IN ihr (auf sie beschnitten) und an den Höhen.
## Sind beide gleich wie beim letzten Bau ("sig"), bleibt die Kachel stehen – das Rechteck um einen neuen Straßenstrich
## ist großzügig (Straßenkasten + 24 m), die meisten Kacheln darin ändern sich gar nicht. Gemessen vorher: 25 ms je
## Strich auf einer Karte mit 13 Strichen, fast alles in unveränderten Kacheln.
## GESTAFFELT (Editor): stage_rect / stage_step / stage_commit rechnen die geänderten Kacheln in Häppchen (Zeitbudget je
## Bild) und hängen ihre Knoten erst in stage_commit ein – im selben Bild wie die neuen Fahrbahnkacheln, sonst sähe man
## kurz Asphalt auf ungeschnittenem Boden oder Löcher. rebuild_rect ist derselbe Weg ohne Budget.
##
## SPIELFELD (Nutzerwunsch 2026-09-30, CityModel.field – im Spiel gesetzt, im Editor leer): Bodenzellen entstehen nur
## noch IM Feld (begehbar, Quelle der Gehweg-Navigation) und in einem Saum von EDGE_SKIRT dahinter (nur Bild, KEINE
## Navigation). Kacheln ganz außerhalb werden gar nicht gebaut – DEAD END: 30 statt 144 Kacheln. Das Feld liegt auf dem
## 6-m-Raster, jede Zelle ist ganz drin oder ganz draußen. Am Feldrand steht eine niedrige Betonmauer (_build_wall),
## dahinter versinkt der Boden in Schwarz (_build_fade) – das Ende der Welt, wie die Karten im Original im Dunkel enden.
## WARUM MAUER UND DUNKEL (Entscheidung zum Look, Cyberpunk-Nacht): Nur Dunkel sähe aus wie „hier fehlt noch Boden“, und
## Figuren in Panik rennen ohne Navigation geradeaus (Spielerwunsch) – die Mauer hält sie und Weggeschleuderte physisch
## auf. Hüfthoch wie eine Baustellen-/Sperrzonen-Schwelle, damit sie nichts verdeckt; ein gestricheltes Leuchtband auf der
## Innenseite zeichnet den Rand auch aus der weiten Kamera nach, wie die Neonleisten der Stadt, ohne Licht zu werfen.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")

const CHUNK_CELLS := 14          # wie terrain_builder.GROUND_CHUNK_CELLS: 12 x 12 Kacheln
const BOX_KEY := "box"
const MIN_AREA := 1.0e-5         # m² – kleinere Schnittreste sind Rundungsstaub

## --- Spielfeldrand (nur im Spiel, siehe Kopf) ---
const EDGE_KEY := "edge"
## Saum hinter der Mauer (nur Bild): so weit läuft der Boden weiter, bis ihn der Schatten ganz schluckt (FADE_END < SKIRT)
const EDGE_SKIRT := 42.0
## Schatten ab der Außenkante der Mauer: in FADE_LEN von durchsichtig auf Schwarz (weich, smoothstep), danach schwarz bis
## FADE_FAR. Bei Zoom 70 reicht der Blick ~70 m über den Pivot (8 m innen): 34 m Übergang, der Rest ist Nacht.
const FADE_LEN := 34.0
const FADE_RINGS := 8
const FADE_FAR := 480.0
const FADE_LIFT := 0.06          # flach; auf Gelände FADE_LIFT_HILLS (die Ringe tasten die Höhe nur an ihren Ecken ab)
const FADE_LIFT_HILLS := 0.5
## Betonschwelle (New-Jersey-Profil): halbe Breite und Höhe über dem Boden, von unten nach oben – breiter Fuß, schräge
## Schulter, schmale Krone. 1,1 m: Figuren (1,6–1,9 m) schauen drüber, Agenten und Panische kommen nicht hinüber.
const WALL_PROFILE := [Vector2(0.30, 0.0), Vector2(0.28, 0.22), Vector2(0.15, 0.42), Vector2(0.10, 1.10)]
const WALL_THICK := 0.6          # = 2 · halbe Fußbreite; die Innenseite steht GENAU auf dem Feldrand (Navigation endet
                                 # 0,5 m davor – so schrammt niemand an der Wand entlang)
const WALL_HEIGHT := 1.10
const WALL_BLOCK := 3.0          # Länge eines Betonteils
const WALL_GAP := 0.12           # Fuge zwischen zwei Teilen (nur im Bild; der Kollider läuft durch)
const WALL_SINK := 0.4           # so tief steckt der Fuß im Boden (Gelände: unter dem tiefsten Punkt des Teils)
const WALL_COLOR := Color(0.4, 0.4, 0.43)   # heller Beton: fängt Mond und Laternen, sonst verschwände die Mauer nachts
const WALL_GLOW := 0.35
## Leuchtband auf der Innenseite, je Teil ein Stück in der Mitte: gestrichelte Linie ums Feld. Energie wie eine dünne
## Neonleiste (Faustregel 2–4, darüber kippt AgX ins Weiß), Bernstein = Warnfarbe, fremd genug zum Stadt-Neon.
const STRIP_FROM := 0.82
const STRIP_TO := 0.94
const STRIP_LEN := 1.7
const STRIP_COLOR := Color(1.0, 0.58, 0.14)
const STRIP_ENERGY := 2.6

## usable_heights merkt sich das Ergebnis für die zuletzt geprüfte Karte (Hash): Auf flachen Karten lief die Schleife
## sonst bei JEDER Übernahme zweimal über alle Rasterpunkte (Mesher + Boden)
static var _usable_hash := 0
static var _usable_size := -1
static var _usable_flat := true


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## Baut alle Bodenkacheln unter parent. heights: die (angepasste) Geländekarte; leer oder überall 0 = flach.
## Mit Spielfeld (CityModel.field, nur im Spiel): nur Kacheln bis EDGE_SKIRT um das Feld, dazu Mauer und Schatten.
static func build(parent: Node3D, material: Material, faces: Dictionary, heights: PackedFloat32Array) -> Dictionary:
	var chunks := {}
	var h := usable_heights(heights)
	var field := play_field()
	var reach := field.grow(EDGE_SKIRT)
	var keys: Array[Vector2i] = []
	var n := _chunk_count()
	for cz in n:
		for cx in n:
			var key := Vector2i(cx, cz)
			if field.has_area() and not _chunk_rect(key).intersects(reach):
				continue   # ganz außerhalb von Feld und Saum: keine Kachel
			keys.append(key)
	_build_chunks(chunks, parent, material, _union(faces), h, keys, field)
	if h.is_empty():
		# Der Quader bleibt über die ganze Karte: Was über die Mauer fliegt (Ragdoll, Trümmer), landet im Dunkel
		# statt ewig zu fallen. Ein Kollider, kostet nichts.
		chunks[BOX_KEY] = {"mesh": null, "body": _box(parent), "faces": PackedVector3Array()}
	if field.has_area():
		chunks[EDGE_KEY] = {"mesh": _build_fade(parent, field, h), "body": _build_wall(parent, field, h),
			"faces": PackedVector3Array()}
	return chunks


## Spielfeld der laufenden Karte (CityModel.field) – Rect2() im Editor, auf der Rasterstadt und ohne Mission
static func play_field() -> Rect2:
	return CityModel.field


## Kacheln im Rechteck neu bauen (Editor: nach Straßen-/Flächenänderung oder Geländepinsel). Die Höhen kommen aus
## Terrain.heights (Terrain.active) – der Aufrufer hat sie vorher angepasst. Wechselt die Karte zwischen flach und
## hügelig, werden alle Kacheln neu gebaut (Quader <-> Kachel-Kollider).
static func rebuild_rect(chunks: Dictionary, parent: Node3D, material: Material, faces: Dictionary, rect: Rect2) -> void:
	var job := stage_rect(chunks, faces, rect)
	stage_step(job, chunks, 0)
	stage_commit(job, chunks, parent, material)


## Auftrag: Kacheln um rect nach diesen Flächen (Höhen aus Terrain.heights, wie sie jetzt stehen)
static func stage_rect(chunks: Dictionary, faces: Dictionary, rect: Rect2) -> Dictionary:
	var h := usable_heights(Terrain.heights if Terrain.active else PackedFloat32Array())
	var flat := h.is_empty()
	var n := _chunk_count()
	var switch_mode := flat != chunks.has(BOX_KEY)
	var area := rect.grow(0.05)
	var rows := {}        # Kachelreihe -> [Schlüssel …] (Vorbeschnitt je Reihe wie _build_chunks)
	var order: Array[Vector2i] = []
	for cz in n:
		for cx in n:
			var key := Vector2i(cx, cz)
			if switch_mode or _chunk_rect(key).intersects(area, true):
				if not rows.has(key.y):
					rows[key.y] = []
				(rows[key.y] as Array).append(key)
	for row: int in rows:
		for key: Vector2i in rows[row]:
			order.append(key)
	return {"h": h, "flat": flat, "switch": switch_mode, "rows": rows, "order": order, "i": 0, "polys": _union(faces),
		"row_polys": {}, "h_key": [h.size(), hash(h)], "built": {}, "field": play_field()}


## Auftrag weiterrechnen, bis budget_usec verbraucht ist (0 = bis zum Ende). true = fertig. Kacheln mit gleichen
## Eingaben ("sig") bleiben stehen (außer beim Wechsel flach/hügelig).
static func stage_step(job: Dictionary, chunks: Dictionary, budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	var order: Array = job["order"]
	var h: PackedFloat32Array = job["h"]
	while int(job["i"]) < order.size():
		var key: Vector2i = order[int(job["i"])]
		job["i"] = int(job["i"]) + 1
		var row_polys: Variant = (job["row_polys"] as Dictionary).get(key.y)
		if row_polys == null:
			var row_keys: Array = job["rows"][key.y]
			var row_rect := Rect2()
			for i in row_keys.size():
				var r := _chunk_rect(row_keys[i])
				row_rect = r if i == 0 else row_rect.merge(r)
			row_polys = _clip_to(job["polys"], row_rect.grow(0.01))
			job["row_polys"][key.y] = row_polys
		var local := _clip_to(row_polys, _chunk_rect(key).grow(0.01))
		var sig := [local, job["h_key"], job["field"]]
		var old: Dictionary = chunks.get(key, {})
		if not bool(job["switch"]) and not old.is_empty() and old.get("sig") == sig:
			continue
		var data := _chunk_data(key, local, h, job["field"])
		data.append(sig)
		job["built"][key] = data
		if budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec:
			return int(job["i"]) >= order.size()
	return true


## Fertigen Auftrag einsetzen: geänderte Kacheln ersetzen (ein Bild)
static func stage_commit(job: Dictionary, chunks: Dictionary, parent: Node3D, material: Material) -> void:
	var h: PackedFloat32Array = job["h"]
	if bool(job["switch"]):
		for key: Vector2i in job["order"]:
			_free_entry(chunks.get(key, {}))
			chunks.erase(key)
		_free_entry(chunks.get(BOX_KEY, {}))
		chunks.erase(BOX_KEY)
		if bool(job["flat"]):
			chunks[BOX_KEY] = {"mesh": null, "body": _box(parent), "faces": PackedVector3Array()}
	var built: Dictionary = job["built"]
	for key: Vector2i in built:
		var data: Array = built[key]
		_free_entry(chunks.get(key, {}))
		var entry := _chunk_nodes(parent, material, key, data[0], data[1], h, data[2], data[3])
		entry["sig"] = data[4]
		chunks[key] = entry


## Alle Dreiecke des offenen Bodens (Weltkoordinaten, Oberseite vorn) – Quelle für die Gehweg-Navigation.
static func open_faces(chunks: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for key: Variant in chunks:
		var entry: Dictionary = chunks[key]
		var tri: PackedVector3Array = entry.get("faces", PackedVector3Array())
		out.append_array(tri)
	return out


## Höhe der Dreiecksebene an (x, z) – dieselbe Diagonale wie terrain_builder (Zellpunkte b=(ix+1,iz), c=(ix,iz+1)).
## h leer = flach (0).
static func height_tri(h: PackedFloat32Array, x: float, z: float) -> float:
	if h.size() != Terrain.SIZE * Terrain.SIZE:
		return 0.0
	var fx := clampf((x + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(Terrain.SIZE - 1))
	var fz := clampf((z + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(Terrain.SIZE - 1))
	var ix := mini(int(fx), Terrain.SIZE - 2)
	var iz := mini(int(fz), Terrain.SIZE - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * Terrain.SIZE + ix
	var a := h[i]
	var b := h[i + 1]
	var c := h[i + Terrain.SIZE]
	var d := h[i + Terrain.SIZE + 1]
	if tx + tz <= 1.0:
		return a + (b - a) * tx + (c - a) * tz
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)


## Glatte Normale an (x, z): bilinear aus den Rasterpunkt-Normalen (Formel von terrain_builder._grid_normal).
static func normal_at(h: PackedFloat32Array, x: float, z: float) -> Vector3:
	if h.size() != Terrain.SIZE * Terrain.SIZE:
		return Vector3.UP
	var fx := clampf((x + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(Terrain.SIZE - 1))
	var fz := clampf((z + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(Terrain.SIZE - 1))
	var ix := mini(int(fx), Terrain.SIZE - 2)
	var iz := mini(int(fz), Terrain.SIZE - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var n0 := _grid_normal(h, ix, iz).lerp(_grid_normal(h, ix + 1, iz), tx)
	var n1 := _grid_normal(h, ix, iz + 1).lerp(_grid_normal(h, ix + 1, iz + 1), tx)
	return n0.lerp(n1, tz).normalized()


## Die Karte, wenn sie Gelände trägt – sonst leer (flach). Größe falsch oder überall 0 = flach.
static func usable_heights(heights: PackedFloat32Array) -> PackedFloat32Array:
	if heights.size() != Terrain.SIZE * Terrain.SIZE:
		return PackedFloat32Array()
	var sig := hash(heights)
	if sig != _usable_hash or heights.size() != _usable_size:
		_usable_hash = sig
		_usable_size = heights.size()
		_usable_flat = true
		for v in heights:
			if absf(v) > 0.0001:
				_usable_flat = false
				break
	return PackedFloat32Array() if _usable_flat else heights


# ==============================================================================
#  AUFBAU
# ==============================================================================

static func _chunk_count() -> int:
	return int(ceil(float(Terrain.SIZE - 1) / CHUNK_CELLS))


static func _chunk_cells(key: Vector2i) -> Rect2i:
	var cells := Terrain.SIZE - 1
	var x0 := key.x * CHUNK_CELLS
	var z0 := key.y * CHUNK_CELLS
	return Rect2i(x0, z0, mini(x0 + CHUNK_CELLS, cells) - x0, mini(z0 + CHUNK_CELLS, cells) - z0)


static func _chunk_rect(key: Vector2i) -> Rect2:
	var c := _chunk_cells(key)
	return Rect2(-Terrain.HALF_EXTENT + c.position.x * Terrain.CELL, -Terrain.HALF_EXTENT + c.position.y * Terrain.CELL,
		c.size.x * Terrain.CELL, c.size.y * Terrain.CELL)


## Befestigte Fläche als [Polygon, Vorzeichen, Hüllrechteck]. Regel: NONZERO-Umlaufzahl. Das Vorzeichen ist die
## Orientierung des Polygons – damit zählen Löcher einer Vereinigung (Gegenorientierung) richtig als offen, und auch
## eine überlappende Stückliste (gleich orientiert) bleibt richtig befestigt. Die Orientierung muss vor jedem Clipper-
## Aufruf gemerkt werden: dessen Ergebnis ist immer "außen" orientiert.
static func _union(faces: Dictionary) -> Array:
	var out := []
	var raw: Array = faces.get("paved_union", [])
	for item: Variant in raw:
		if not item is PackedVector2Array:
			continue
		var poly: PackedVector2Array = item
		if poly.size() < 3:
			continue
		var area := _signed_area(poly)
		if absf(area) < MIN_AREA:
			continue
		out.append([poly, 1 if area > 0.0 else -1, _bbox(poly)])
	return out


## Stücke der befestigten Fläche auf ein Rechteck beschneiden (Vorzeichen bleibt). Ganz Enthaltenes unverändert.
static func _clip_to(polys: Array, rect: Rect2) -> Array:
	var out := []
	var rect_poly := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)])
	for entry: Array in polys:
		var bb: Rect2 = entry[2]
		if not bb.intersects(rect):
			continue
		if rect.encloses(bb):
			out.append(entry)
			continue
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(entry[0], rect_poly):
			if absf(_signed_area(piece)) > MIN_AREA:
				out.append([piece, entry[1], _bbox(piece)])
	return out


## Kacheln bauen. Große Polygone (eine Vereinigung kann die ganze Stadt umfassen) werden erst je Kachelreihe, dann je
## Kachel vorbeschnitten – sonst liefe jede Zelle mit Tausenden Ecken durch Clipper. Eine vorhandene Kachel mit
## denselben Eingaben (beschnittene Teile + Höhen, "sig") bleibt stehen; eine andere wird erst hier ersetzt.
static func _build_chunks(chunks: Dictionary, parent: Node3D, material: Material, polys: Array,
		h: PackedFloat32Array, keys: Array[Vector2i], field := Rect2()) -> void:
	var h_key := [h.size(), hash(h)]
	var rows := {}
	for key in keys:
		if not rows.has(key.y):
			rows[key.y] = []
		(rows[key.y] as Array).append(key)
	for row: int in rows:
		var row_keys: Array = rows[row]
		var row_rect := Rect2()
		for i in row_keys.size():
			var r := _chunk_rect(row_keys[i])
			row_rect = r if i == 0 else row_rect.merge(r)
		var row_polys := _clip_to(polys, row_rect.grow(0.01))
		for key: Vector2i in row_keys:
			var local := _clip_to(row_polys, _chunk_rect(key).grow(0.01))
			var sig := [local, h_key, field]   # dieselbe Form wie in stage_step, sonst baute der Editor alles neu
			var old: Dictionary = chunks.get(key, {})
			if not old.is_empty() and old.get("sig") == sig:
				continue
			_free_entry(old)
			var entry := _make_chunk(parent, material, key, local, h, field)
			entry["sig"] = sig
			chunks[key] = entry


static func _make_chunk(parent: Node3D, material: Material, key: Vector2i, local: Array,
		h: PackedFloat32Array, field := Rect2()) -> Dictionary:
	var data := _chunk_data(key, local, h, field)
	return _chunk_nodes(parent, material, key, data[0], data[1], h, data[2], data[3])


## Zelle (ix, iz) gegen das Spielfeld: 1 = im Feld (begehbar), 2 = Saum dahinter (nur Bild), 0 = gar nicht.
## Ohne Feld ist alles 1. Das Feld liegt auf dem Zellraster – die Zellmitte entscheidet eindeutig.
static func _cell_class(field: Rect2, skirt: Rect2, ix: int, iz: int) -> int:
	if not field.has_area():
		return 1
	var c := Vector2(-Terrain.HALF_EXTENT + (float(ix) + 0.5) * Terrain.CELL, -Terrain.HALF_EXTENT + (float(iz) + 0.5) * Terrain.CELL)
	if field.has_point(c):
		return 1
	return 2 if skirt.has_point(c) else 0


## Dreiecke des offenen Bodens einer Kachel: [tris, normals, skirt_tris, skirt_normals] (reine Rechnung, keine Knoten).
## tris = im Spielfeld (Netz + Navigation), skirt_* = Saum hinter der Mauer (nur Netz). Ohne Feld ist der Saum leer.
static func _chunk_data(key: Vector2i, local: Array, h: PackedFloat32Array, field := Rect2()) -> Array:
	var cells := _chunk_cells(key)
	var flat := h.is_empty()
	var skirt := field.grow(EDGE_SKIRT)
	# Stücke je Zelle vorsortieren (Hüllrechteck -> Zellbereich), damit keine Zelle alle Stücke prüft
	var bins := {}
	for entry: Array in local:
		var bb: Rect2 = entry[2]
		var cx0 := maxi(int(floor((bb.position.x + Terrain.HALF_EXTENT) / Terrain.CELL)), cells.position.x)
		var cx1 := mini(int(floor((bb.end.x + Terrain.HALF_EXTENT) / Terrain.CELL)), cells.end.x - 1)
		var cz0 := maxi(int(floor((bb.position.y + Terrain.HALF_EXTENT) / Terrain.CELL)), cells.position.y)
		var cz1 := mini(int(floor((bb.end.y + Terrain.HALF_EXTENT) / Terrain.CELL)), cells.end.y - 1)
		for iz in range(cz0, cz1 + 1):
			for ix in range(cx0, cx1 + 1):
				var cell := Vector2i(ix, iz)
				if not bins.has(cell):
					bins[cell] = []
				(bins[cell] as Array).append(entry)
	var tris := PackedVector3Array()      # offener Boden, Dreiecksliste (Oberseite vorn)
	var normals := PackedVector3Array()
	var skirt_tris := PackedVector3Array()      # Saum hinter der Mauer (nur Bild)
	var skirt_normals := PackedVector3Array()
	for iz in range(cells.position.y, cells.end.y):
		var run_from := -1   # flach: zusammenhängende volle Zellen EINER Art einer Reihe als EIN Quad
		var run_class := 0
		for ix in range(cells.position.x, cells.end.x + 1):
			var full := false
			var cell_class := 0
			var hits: Array = []
			if ix < cells.end.x:
				cell_class = _cell_class(field, skirt, ix, iz)
				if cell_class != 0:
					hits = bins.get(Vector2i(ix, iz), [])
					full = hits.is_empty()
			if flat and full and (run_from < 0 or cell_class == run_class):
				if run_from < 0:
					run_from = ix
					run_class = cell_class
				continue
			if run_from >= 0:
				if run_class == 1:
					_emit_quad(tris, normals, run_from, ix, iz)
				else:
					_emit_quad(skirt_tris, skirt_normals, run_from, ix, iz)
				run_from = -1
				if flat and full:
					# die Art wechselt mitten in der Reihe (Feldrand): hier beginnt der nächste Lauf
					run_from = ix
					run_class = cell_class
					continue
			if ix >= cells.end.x:
				break
			if cell_class == 0:
				continue
			var out_tris := tris if cell_class == 1 else skirt_tris
			var out_normals := normals if cell_class == 1 else skirt_normals
			if full:
				_emit_full_cell(out_tris, out_normals, h, ix, iz)
			else:
				_emit_cut_cell(out_tris, out_normals, h, ix, iz, hits)
	return [tris, normals, skirt_tris, skirt_normals]


## Knoten einer Kachel aus ihren Dreiecken: Netz (ohne Schatten, immer sichtbar), auf Gelände dazu der Kollider.
## Der Saum (skirt_*) kommt mit ins Netz, aber NICHT in "faces" – die speisen die Gehweg-Navigation.
static func _chunk_nodes(parent: Node3D, material: Material, key: Vector2i, tris: PackedVector3Array,
		normals: PackedVector3Array, h: PackedFloat32Array, skirt_tris := PackedVector3Array(),
		skirt_normals := PackedVector3Array()) -> Dictionary:
	var flat := h.is_empty()
	var entry := {"mesh": null, "body": null, "faces": tris}
	var all_tris := tris
	var all_normals := normals
	if not skirt_tris.is_empty():
		all_tris = tris.duplicate()
		all_tris.append_array(skirt_tris)
		all_normals = normals.duplicate()
		all_normals.append_array(skirt_normals)
	if not all_tris.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = all_tris
		arrays[Mesh.ARRAY_NORMAL] = all_normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "OpenGround_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("keep_visible", true)   # Sichtweiten (level_of_detail.gd) gelten für den Boden nicht
		parent.add_child(mi)
		entry["mesh"] = mi
	if not flat:
		entry["body"] = _terrain_body(parent, key, h)
	return entry


## Flache Karte: Zellen ix0..ix1-1 der Reihe iz als ein Quad (y = 0)
static func _emit_quad(tris: PackedVector3Array, normals: PackedVector3Array, ix0: int, ix1: int, iz: int) -> void:
	var x0 := -Terrain.HALF_EXTENT + ix0 * Terrain.CELL
	var x1 := -Terrain.HALF_EXTENT + ix1 * Terrain.CELL
	var z0 := -Terrain.HALF_EXTENT + iz * Terrain.CELL
	var z1 := z0 + Terrain.CELL
	for p: Vector3 in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z1),
			Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]:
		tris.append(p)
		normals.append(Vector3.UP)


## Volle Zelle auf dem Gelände: die zwei Dreiecke von terrain_builder
static func _emit_full_cell(tris: PackedVector3Array, normals: PackedVector3Array, h: PackedFloat32Array,
		ix: int, iz: int) -> void:
	if h.is_empty():
		_emit_quad(tris, normals, ix, ix + 1, iz)
		return
	var s := Terrain.SIZE
	var i := iz * s + ix
	var a := Terrain.point(ix, iz) + Vector3(0.0, h[i], 0.0)
	var b := Terrain.point(ix + 1, iz) + Vector3(0.0, h[i + 1], 0.0)
	var c := Terrain.point(ix, iz + 1) + Vector3(0.0, h[i + s], 0.0)
	var d := Terrain.point(ix + 1, iz + 1) + Vector3(0.0, h[i + s + 1], 0.0)
	var na := _grid_normal(h, ix, iz)
	var nb := _grid_normal(h, ix + 1, iz)
	var nc := _grid_normal(h, ix, iz + 1)
	var nd := _grid_normal(h, ix + 1, iz + 1)
	tris.append_array([a, b, c, b, d, c])
	normals.append_array([na, nb, nc, nb, nd, nc])


## Randzelle: Zelle (bzw. ihre zwei Geländedreiecke) minus befestigte Fläche.
static func _emit_cut_cell(tris: PackedVector3Array, normals: PackedVector3Array, h: PackedFloat32Array,
		ix: int, iz: int, hits: Array) -> void:
	var x0 := -Terrain.HALF_EXTENT + ix * Terrain.CELL
	var z0 := -Terrain.HALF_EXTENT + iz * Terrain.CELL
	var x1 := x0 + Terrain.CELL
	var z1 := z0 + Terrain.CELL
	var cell := PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
	# Die befestigten Teile IN der Zelle (klein, egal wie groß das Ursprungspolygon war)
	var parts := []
	var mixed := false
	for entry: Array in hits:
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(entry[0], cell):
			if absf(_signed_area(piece)) > MIN_AREA:
				parts.append([piece, int(entry[1])])
				if int(entry[1]) != int(parts[0][1]):
					mixed = true
	var pieces: Array = []
	if h.is_empty():
		pieces.append(cell)
	else:
		# erst entlang der Geländediagonale teilen: jedes Reststück liegt dann in EINER Dreiecksebene
		pieces.append(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1)]))
		pieces.append(PackedVector2Array([Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]))
	if parts.is_empty():
		for piece: PackedVector2Array in pieces:
			_emit_piece(tris, normals, h, piece)
		return
	if not mixed:
		# Häufiger Fall: nur gleich orientierte Teile -> befestigt = ihre Vereinigung, einfach abziehen
		for part: Array in parts:
			var next: Array = []
			for piece: PackedVector2Array in pieces:
				next.append_array(_subtract(piece, part[0], 0))
			pieces = next
		for piece: PackedVector2Array in pieces:
			_emit_piece(tris, normals, h, piece)
		return
	# Löcher im Spiel: an allen Teilen zerlegen, dann jedes Stück nach seiner Umlaufzahl einordnen
	for part: Array in parts:
		var next: Array = []
		for piece: PackedVector2Array in pieces:
			for inside: PackedVector2Array in Geometry2D.intersect_polygons(piece, part[0]):
				if absf(_signed_area(inside)) > MIN_AREA:
					next.append(inside)
			next.append_array(_subtract(piece, part[0], 0))
		pieces = next
	for piece: PackedVector2Array in pieces:
		var probe := _interior_point(piece)
		var winding := 0
		for part: Array in parts:
			if Geometry2D.is_point_in_polygon(probe, part[0]):
				winding += int(part[1])
		if winding == 0:
			_emit_piece(tris, normals, h, piece)


## piece minus part. Liegt part ganz im Inneren (Clipper meldet dann Umriss + Loch), wird piece senkrecht durch part
## geteilt und jede Hälfte einzeln behandelt – Löcher kann die Triangulierung nicht.
static func _subtract(piece: PackedVector2Array, part: PackedVector2Array, depth: int) -> Array:
	var out: Array = []
	var result := Geometry2D.clip_polygons(piece, part)
	var has_hole := false
	if result.size() > 1:
		var first := Geometry2D.is_polygon_clockwise(result[0])
		for r: PackedVector2Array in result:
			if Geometry2D.is_polygon_clockwise(r) != first:
				has_hole = true
				break
	if has_hole and depth < 3:
		var bb := _bbox(part)
		var cut := bb.get_center().x
		var pb := _bbox(piece)
		var left := Rect2(pb.position.x - 1.0, pb.position.y - 1.0, cut - pb.position.x + 1.0, pb.size.y + 2.0)
		var right := Rect2(cut, pb.position.y - 1.0, pb.end.x - cut + 1.0, pb.size.y + 2.0)
		for half_rect: Rect2 in [left, right]:
			var half_poly := PackedVector2Array([half_rect.position, Vector2(half_rect.end.x, half_rect.position.y),
				half_rect.end, Vector2(half_rect.position.x, half_rect.end.y)])
			for half: PackedVector2Array in Geometry2D.intersect_polygons(piece, half_poly):
				if absf(_signed_area(half)) > MIN_AREA:
					out.append_array(_subtract(half, part, depth + 1))
		return out
	for r: PackedVector2Array in result:
		if absf(_signed_area(r)) > MIN_AREA:
			out.append(r)
	return out


## Stück triangulieren, Höhen aus der Dreiecksebene, Oberseite nach oben (Godot: im Uhrzeigersinn von oben = vorn).
static func _emit_piece(tris: PackedVector3Array, normals: PackedVector3Array, h: PackedFloat32Array,
		poly: PackedVector2Array) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.size() < 3:
		_emit_sliver(tris, normals, h, poly)
		return
	for t in range(0, idx.size() - 2, 3):
		_emit_tri(tris, normals, h, poly[idx[t]], poly[idx[t + 1]], poly[idx[t + 2]])


## Rückfall für Stücke, an denen triangulate_polygon scheitert. URSACHE (nachgerechnet an allen 35 solchen Stücken der
## freien Karten): Die Engine liest den Umlaufsinn aus einer float32-Flächensumme über WELTkoordinaten. 100 m vom Ursprung
## sind die Produkte ~2000 (Rundung 2,4e-4), die Splitter haben aber nur 2e-5 bis 7e-4 m²: Die Summe wird 0 oder negativ,
## die Ecken laufen falsch herum, kein Ohr passt mehr. decompose_polygon_in_convex rechnet ebenso und scheitert bei
## negativer Summe ab 4 Ecken mit „Convex decomposing failed“ – das Stück fehlte dann. Dasselbe gilt für Stücke mit
## Selbstberührung (Clipper legt Ecken nach der Rundung aufeinander). Darum hier:
## - Dreieck: wie bisher decompose – ein Dreieck kommt immer zurück, schlimmstenfalls umgedreht (_emit_tri richtet es).
## - Sonst: _ear_clip, ganz in GDScript-float (64 Bit). Bleibt mehr als Staub (MIN_AREA) übrig, ist das eine laute Meldung.
static func _emit_sliver(tris: PackedVector3Array, normals: PackedVector3Array, h: PackedFloat32Array,
		poly: PackedVector2Array) -> void:
	if poly.size() == 3:
		for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(poly):
			for t in range(1, part.size() - 1):
				_emit_tri(tris, normals, h, part[0], part[t], part[t + 1])
		return
	var idx := _ear_clip(poly)
	var cut_area := 0.0
	for t in range(0, idx.size() - 2, 3):
		var a := poly[idx[t]]
		var b := poly[idx[t + 1]]
		var c := poly[idx[t + 2]]
		_emit_tri(tris, normals, h, a, b, c)
		cut_area += absf(_turn(a, b, c)) * 0.5
	if absf(cut_area - absf(_signed_area(poly))) > MIN_AREA:
		push_error("FreeformGround: Stück nicht zerlegbar (%d Ecken, %.6f m², zerlegt %.6f m²) bei %s"
			% [poly.size(), absf(_signed_area(poly)), cut_area, str(poly[0])])


## Ohrenschneiden in GDScript-float (64 Bit, float32-Eingaben sind damit praktisch exakt): Ein Ohr ist eine linksdrehende
## Ecke, in deren Dreieck (Rand zählt) kein anderer Punkt liegt, außer einer sitzt genau auf einer Dreiecksecke. Findet sich
## keins, fällt eine Ecke ohne Fläche weg (Doppelpunkt, Punkt auf gerader Linie, Spitze) – sonst blieben Stücke mit
## Selbstberührung hängen (gefunden im Zufallstest: 17 m² Fehlfläche). Reihenfolge wie ein Fächer ab der ersten Ecke, wo das
## geht. Eckenindizes je Dreieck; endet früher, wenn sich nichts mehr schneiden lässt.
static func _ear_clip(poly: PackedVector2Array) -> PackedInt32Array:
	var n := poly.size()
	var forward := _signed_area(poly) > 0.0
	var ring: Array[int] = []
	for i in n:
		ring.append(i if forward else n - 1 - i)
	var out := PackedInt32Array()
	while ring.size() > 2:
		var m := ring.size()
		var cut := -1
		var flat := -1
		for k in m:
			var tip := (k + 1) % m
			var a := poly[ring[k]]
			var b := poly[ring[tip]]
			var c := poly[ring[(k + 2) % m]]
			var turn := _turn(a, b, c)
			if turn == 0.0 and flat < 0:
				flat = tip
			if turn > 0.0 and _ear_is_free(poly, ring, a, b, c):
				out.append_array([ring[k], ring[tip], ring[(k + 2) % m]])
				cut = tip
				break
		if cut < 0:
			cut = flat
		if cut < 0:
			break
		ring.remove_at(cut)
	return out


## Liegt außer den drei Ecken (und Punkten genau auf ihnen) kein Ringpunkt im Dreieck oder auf seinem Rand?
static func _ear_is_free(poly: PackedVector2Array, ring: Array[int], a: Vector2, b: Vector2, c: Vector2) -> bool:
	for other: int in ring:
		var q := poly[other]
		if q != a and q != b and q != c and _turn(a, b, q) >= 0.0 and _turn(b, c, q) >= 0.0 and _turn(c, a, q) >= 0.0:
			return false
	return true


## Linksdrehung von a über b nach c als Kreuzprodukt (GDScript-float, 64 Bit)
static func _turn(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


static func _emit_tri(tris: PackedVector3Array, normals: PackedVector3Array, h: PackedFloat32Array,
		a: Vector2, b: Vector2, c: Vector2) -> void:
	var cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	if absf(cross) < 1.0e-9:
		return
	if cross < 0.0:
		var t := b
		b = c
		c = t
	for p: Vector2 in [a, b, c]:
		tris.append(Vector3(p.x, height_tri(h, p.x, p.y), p.y))
		normals.append(normal_at(h, p.x, p.y))


## Punkt sicher im Inneren eines (evtl. konkaven) Stücks: Schwerpunkt seines ersten echten Dreiecks
static func _interior_point(poly: PackedVector2Array) -> Vector2:
	var idx := Geometry2D.triangulate_polygon(poly)
	for t in range(0, idx.size() - 2, 3):
		var a := poly[idx[t]]
		var b := poly[idx[t + 1]]
		var c := poly[idx[t + 2]]
		if absf((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) > 1.0e-8:
			return (a + b + c) / 3.0
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / maxf(float(poly.size()), 1.0)


## Gelände: volle Dreiecksfläche der Kachel als Kollider (trägt auch die Fahrbahn – die hat keinen eigenen)
static func _terrain_body(parent: Node3D, key: Vector2i, h: PackedFloat32Array) -> StaticBody3D:
	var cells := _chunk_cells(key)
	var faces := PackedVector3Array()
	var s := Terrain.SIZE
	for iz in range(cells.position.y, cells.end.y):
		for ix in range(cells.position.x, cells.end.x):
			var i := iz * s + ix
			var a := Terrain.point(ix, iz) + Vector3(0.0, h[i], 0.0)
			var b := Terrain.point(ix + 1, iz) + Vector3(0.0, h[i + 1], 0.0)
			var c := Terrain.point(ix, iz + 1) + Vector3(0.0, h[i + s], 0.0)
			var d := Terrain.point(ix + 1, iz + 1) + Vector3(0.0, h[i + s + 1], 0.0)
			faces.append_array([a, b, c, b, d, c])
	var body := StaticBody3D.new()
	body.name = "OpenGroundBody_%d_%d" % [key.x, key.y]
	body.collision_layer = Config.LAYER_GROUND
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = false
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


## Flache Karte: EIN Bodenquader über das ganze Raster, Oberkante y = 0 (wie die Rasterstadt)
static func _box(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "OpenGroundBox"
	body.collision_layer = Config.LAYER_GROUND
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * Terrain.HALF_EXTENT, 1.0, 2.0 * Terrain.HALF_EXTENT)
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(collision)
	parent.add_child(body)
	return body


# ==============================================================================
#  SPIELFELDRAND: MAUER UND SCHATTEN (nur im Spiel, siehe Kopf)
# ==============================================================================

## Betonschwelle rund ums Feld: Innenseite GENAU auf dem Feldrand, Teile zu ~WALL_BLOCK m mit Fuge, auf Gelände jedes
## Teil auf seiner eigenen Höhe (Krone waagrecht, Fuß unter dem tiefsten Punkt). EIN Netz mit zwei Flächen (Beton,
## Leuchtband); Kollider als durchlaufende Quader, ein neuer nur, wo sich die Höhe ändert (flach: vier). Auf
## LAYER_BUILDINGS: Figuren, Kugeln, Blicke und Wagen halten an ihr wie an einer Hauswand.
static func _build_wall(parent: Node3D, field: Rect2, h: PackedFloat32Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "FieldWall"
	body.set_meta(&"field_wall", true)   # Einzelspieler-Fix (Nutzer freigegeben, 2026-11-22): keine Bruch-Struktur (destruction._scan_structure_parent)
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	var cv := PackedVector3Array()   # Beton: Ecken, Normalen
	var cn := PackedVector3Array()
	var sv := PackedVector3Array()   # Leuchtband
	var sn := PackedVector3Array()
	var t := WALL_THICK
	var x0 := field.position.x
	var z0 := field.position.y
	var x1 := field.end.x
	var z1 := field.end.y
	# Seiten: Anfang der Innenkante, Richtung, Länge, Außennormale. Nord/Süd laufen über die Ecken, West/Ost dazwischen.
	var sides := [
		[Vector2(x0 - t, z0), Vector2(1.0, 0.0), x1 - x0 + 2.0 * t, Vector2(0.0, -1.0)],
		[Vector2(x0 - t, z1), Vector2(1.0, 0.0), x1 - x0 + 2.0 * t, Vector2(0.0, 1.0)],
		[Vector2(x0, z0), Vector2(0.0, 1.0), z1 - z0, Vector2(-1.0, 0.0)],
		[Vector2(x1, z0), Vector2(0.0, 1.0), z1 - z0, Vector2(1.0, 0.0)],
	]
	for side: Array in sides:
		var start: Vector2 = side[0]
		var d: Vector2 = side[1]
		var length: float = side[2]
		var n: Vector2 = side[3]
		var count := maxi(1, ceili(length / WALL_BLOCK))
		var piece := length / float(count)
		var run := {}   # durchlaufender Kollider: from, to, base, top
		for k in count:
			var s0 := piece * float(k)
			var s1 := piece * float(k + 1)
			var a := start + d * s0 + n * (t * 0.5)   # Mittellinie der Mauer
			var b := start + d * s1 + n * (t * 0.5)
			var lo := INF
			var hi := -INF
			for p: Vector2 in [a - n * (t * 0.5), a + n * (t * 0.5), b - n * (t * 0.5), b + n * (t * 0.5), (a + b) * 0.5]:
				var y := height_tri(h, p.x, p.y)
				lo = minf(lo, y)
				hi = maxf(hi, y)
			var base := lo - WALL_SINK
			var top := hi + WALL_HEIGHT
			var gap := WALL_GAP * 0.5 if count > 1 else 0.0
			_wall_block(cv, cn, sv, sn, a + d * gap, b - d * gap, d, n, base, hi, (s1 - s0) - 2.0 * gap)
			if not run.is_empty() and absf(float(run["base"]) - base) < 0.01 and absf(float(run["top"]) - top) < 0.01:
				run["to"] = s1
			else:
				if not run.is_empty():
					_wall_collider(body, start, d, n, run)
				run = {"from": s0, "to": s1, "base": base, "top": top}
		if not run.is_empty():
			_wall_collider(body, start, d, n, run)
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = WALL_COLOR
	concrete_mat.roughness = 0.9
	# Leichtes Eigenleuchten wie bei den Figuren (weit unter der Glow-Schwelle): Im ersten Fensterlauf lag die dem Mond
	# abgewandte Innenseite als schwarzes Band im Bild – die Mauer soll nachts als grauer Beton lesbar bleiben
	concrete_mat.emission_enabled = true
	concrete_mat.emission = WALL_COLOR
	concrete_mat.emission_energy_multiplier = WALL_GLOW
	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color.BLACK
	strip_mat.roughness = 0.5
	strip_mat.emission_enabled = true
	strip_mat.emission = STRIP_COLOR
	strip_mat.emission_energy_multiplier = STRIP_ENERGY
	for mat: StandardMaterial3D in [concrete_mat, strip_mat]:
		# wie material_library.make: Cartoon-Look der übrigen Stadt
		if Config.TOON_SHADING and Config.TOON_DIFFUSE:
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		if Config.TOON_SHADING and Config.TOON_SPECULAR:
			mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	var mesh := ArrayMesh.new()
	for part: Array in [[cv, cn, concrete_mat], [sv, sn, strip_mat]]:
		var part_verts: PackedVector3Array = part[0]
		if part_verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part_verts
		arrays[Mesh.ARRAY_NORMAL] = part[1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part[2])
	var mi := MeshInstance3D.new()
	mi.name = "FieldWallMesh"
	mi.mesh = mesh
	mi.set_meta("keep_visible", true)   # läuft ums ganze Feld – Sichtweiten nach Mittelpunkt griffen hier falsch
	body.add_child(mi)
	parent.add_child(body)
	return body


## Ein Betonteil von a nach b (Mittellinie) mit dem Profil WALL_PROFILE; Fuß bei base, Profilhöhen ab ground (höchster
## Boden unter dem Teil). Dazu in der Mitte der Innenseite ein Stück Leuchtband.
static func _wall_block(cv: PackedVector3Array, cn: PackedVector3Array, sv: PackedVector3Array, sn: PackedVector3Array,
		a: Vector2, b: Vector2, d: Vector2, n: Vector2, base: float, ground: float, length: float) -> void:
	var k := WALL_PROFILE.size()
	var ai: Array[Vector3] = []
	var ao: Array[Vector3] = []
	var bi: Array[Vector3] = []
	var bo: Array[Vector3] = []
	for j in k:
		var p: Vector2 = WALL_PROFILE[j]
		var y := base if j == 0 else ground + p.y
		ai.append(_xz(a - n * p.x, y))
		ao.append(_xz(a + n * p.x, y))
		bi.append(_xz(b - n * p.x, y))
		bo.append(_xz(b + n * p.x, y))
	var inner := Vector3(-n.x, 0.0, -n.y)
	var outer := Vector3(n.x, 0.0, n.y)
	for j in k - 1:
		_quad3(cv, cn, ai[j], bi[j], bi[j + 1], ai[j + 1], inner)
		_quad3(cv, cn, ao[j], bo[j], bo[j + 1], ao[j + 1], outer)
	_quad3(cv, cn, ai[k - 1], bi[k - 1], bo[k - 1], ao[k - 1], Vector3.UP)
	# Stirnseiten: konvexes Profil, Fächer ab dem inneren Fußpunkt
	var back := Vector3(-d.x, 0.0, -d.y)
	var front := Vector3(d.x, 0.0, d.y)
	for j in range(1, k - 1):
		_tri3(cv, cn, ai[0], ai[j], ai[j + 1], back)
		_tri3(cv, cn, bi[0], bi[j], bi[j + 1], front)
	for j in range(0, k - 1):
		_tri3(cv, cn, ai[0], ao[j], ao[j + 1], back)
		_tri3(cv, cn, bi[0], bo[j], bo[j + 1], front)
	_tri3(cv, cn, ai[0], ao[k - 1], ai[k - 1], back)
	_tri3(cv, cn, bi[0], bo[k - 1], bi[k - 1], front)
	# Leuchtband: auf der oberen Schräge der Innenseite, 1,5 cm davor (kein Flimmern), mittig im Teil
	var band := minf(STRIP_LEN, length * 0.7)
	if band < 0.3:
		return
	var mid := (a + b) * 0.5
	var p0 := mid - d * (band * 0.5)
	var p1 := mid + d * (band * 0.5)
	var w0 := _profile_half(STRIP_FROM) + 0.015
	var w1 := _profile_half(STRIP_TO) + 0.015
	_quad3(sv, sn, _xz(p0 - n * w0, ground + STRIP_FROM), _xz(p1 - n * w0, ground + STRIP_FROM),
		_xz(p1 - n * w1, ground + STRIP_TO), _xz(p0 - n * w1, ground + STRIP_TO), inner)


## Halbe Mauerbreite auf Höhe y über dem Boden (zwischen den Profilpunkten linear)
static func _profile_half(y: float) -> float:
	for j in range(1, WALL_PROFILE.size()):
		var lo: Vector2 = WALL_PROFILE[j - 1]
		var hi: Vector2 = WALL_PROFILE[j]
		if y <= hi.y:
			return lerpf(lo.x, hi.x, clampf((y - lo.y) / maxf(hi.y - lo.y, 0.001), 0.0, 1.0))
	return (WALL_PROFILE[WALL_PROFILE.size() - 1] as Vector2).x


## Durchlaufender Quader der Mauer von run.from bis run.to entlang der Seite (Höhe base..top, Dicke WALL_THICK)
static func _wall_collider(body: StaticBody3D, start: Vector2, d: Vector2, n: Vector2, run: Dictionary) -> void:
	var from := float(run["from"])
	var to := float(run["to"])
	var base := float(run["base"])
	var top := float(run["top"])
	var center := start + d * ((from + to) * 0.5) + n * (WALL_THICK * 0.5)
	var box := BoxShape3D.new()
	var along := to - from
	box.size = Vector3(along, top - base, WALL_THICK) if absf(d.x) > 0.5 else Vector3(WALL_THICK, top - base, along)
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.position = Vector3(center.x, (base + top) * 0.5, center.y)
	body.add_child(collision)


## Schatten hinter der Mauer: Ringe um das Feld, von der Außenkante der Mauer in FADE_LEN von durchsichtig auf Schwarz
## (smoothstep), dann schwarz über den Saum hinaus bis FADE_FAR – der Boden versinkt in der Nacht, statt an einer Kante
## zu enden, und der Hintergrund kommt nie ins Bild (die Kamera schaut bei 40° Neigung nie bis zum Horizont).
## Unbeleuchtet, Nebel wie der Boden (sonst stünde ein schwarzes Loch im violetten Dunst), wirft und empfängt nichts.
static func _build_fade(parent: Node3D, field: Rect2, h: PackedFloat32Array) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var lift := FADE_LIFT if h.is_empty() else FADE_LIFT_HILLS
	var dists: Array[float] = []
	var alphas: Array[float] = []
	for i in FADE_RINGS + 1:
		var f := float(i) / float(FADE_RINGS)
		dists.append(WALL_THICK + FADE_LEN * f)
		alphas.append(f * f * (3.0 - 2.0 * f))
	dists.append(EDGE_SKIRT + Terrain.CELL)   # bis hinter das Ende des Saums noch mit Geländehöhen
	alphas.append(1.0)
	dists.append(FADE_FAR)
	alphas.append(1.0)
	for i in dists.size() - 1:
		_fade_band(verts, colors, field, dists[i], dists[i + 1], alphas[i], alphas[i + 1], h, lift)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	var mi := MeshInstance3D.new()
	mi.name = "FieldFade"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("keep_visible", true)
	parent.add_child(mi)
	return mi


## Ein Ring zwischen den Abständen d0 und d1 um das Feld (vier Trapeze, Ecken auf Gehrung), auf Gelände alle 6 m
## unterteilt, damit er dem Boden folgt
static func _fade_band(verts: PackedVector3Array, colors: PackedColorArray, field: Rect2, d0: float, d1: float,
		a0: float, a1: float, h: PackedFloat32Array, lift: float) -> void:
	var r0 := field.grow(d0)
	var r1 := field.grow(d1)
	var c0 := Color(0.0, 0.0, 0.0, a0)
	var c1 := Color(0.0, 0.0, 0.0, a1)
	var inner := [r0.position, Vector2(r0.end.x, r0.position.y), r0.end, Vector2(r0.position.x, r0.end.y)]
	var outer := [r1.position, Vector2(r1.end.x, r1.position.y), r1.end, Vector2(r1.position.x, r1.end.y)]
	for s in 4:
		var i0: Vector2 = inner[s]
		var i1: Vector2 = inner[(s + 1) % 4]
		var o0: Vector2 = outer[s]
		var o1: Vector2 = outer[(s + 1) % 4]
		var steps := 1 if h.is_empty() else maxi(1, ceili(o0.distance_to(o1) / Terrain.CELL))
		for k in steps:
			var f0 := float(k) / float(steps)
			var f1 := float(k + 1) / float(steps)
			var p := [i0.lerp(i1, f0), i0.lerp(i1, f1), o0.lerp(o1, f1), o0.lerp(o1, f0)]
			var v: Array[Vector3] = []
			for q: Vector2 in p:
				v.append(Vector3(q.x, height_tri(h, q.x, q.y) + lift, q.y))
			_fade_tri(verts, colors, v[0], v[1], v[2], c0, c0, c1)
			_fade_tri(verts, colors, v[0], v[2], v[3], c0, c1, c1)


## Dreieck mit der Oberseite nach oben (Wicklung wie _emit_tri: im Uhrzeigersinn von oben = vorn)
static func _fade_tri(verts: PackedVector3Array, colors: PackedColorArray, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	var cross := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
	if absf(cross) < 1.0e-9:
		return
	if cross < 0.0:
		verts.append_array([a, c, b])
		colors.append_array([ca, cc, cb])
	else:
		verts.append_array([a, b, c])
		colors.append_array([ca, cb, cc])


static func _xz(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Viereck (flach genug für eine Normale) mit Außenseite zur Richtung hint
static func _quad3(verts: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		hint: Vector3) -> void:
	_tri3(verts, normals, a, b, c, hint)
	_tri3(verts, normals, a, c, d, hint)


## Dreieck mit flacher Normale, deren Außenseite zu hint zeigt; Wicklung so, dass diese Seite vorn ist (Godot: das
## Kreuzprodukt (b − a) × (c − a) zeigt von der Vorderseite WEG – siehe _emit_tri, dort für den Boden von oben)
static func _tri3(verts: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		hint: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1.0e-12:
		return
	nrm = nrm.normalized()
	if nrm.dot(hint) < 0.0:
		nrm = -nrm
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		verts.append_array([a, c, b])
	else:
		verts.append_array([a, b, c])
	normals.append_array([nrm, nrm, nrm])


## Knoten eines Eintrags lösen: remove_child + queue_free (NIE free() mitten im Bau – Renderer/Physik halten sie noch)
static func _free_entry(entry: Dictionary) -> void:
	for field: String in ["mesh", "body"]:
		var value: Variant = entry.get(field)
		if value == null or not is_instance_valid(value):
			continue
		var node := value as Node
		var p := node.get_parent()
		if p != null:
			p.remove_child(node)
		node.queue_free()


static func _grid_normal(h: PackedFloat32Array, ix: int, iz: int) -> Vector3:
	var s := Terrain.SIZE
	ix = clampi(ix, 0, s - 1)
	iz = clampi(iz, 0, s - 1)
	var l := h[iz * s + maxi(ix - 1, 0)]
	var r := h[iz * s + mini(ix + 1, s - 1)]
	var d := h[maxi(iz - 1, 0) * s + ix]
	var u := h[mini(iz + 1, s - 1) * s + ix]
	return Vector3(l - r, 2.0 * Terrain.CELL, d - u).normalized()


static func _signed_area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		sum += a.x * b.y - b.x * a.y
	return sum * 0.5


static func _bbox(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r
