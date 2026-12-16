extends RefCounted
## road_mesher.gd – MESHES der gezeichneten (Freiform-)Straßen: Fahrbahn (Bänder, Kreuzungen, Wendeköpfe, Übergänge)
## und Pflaster (Gehwegbänder, Ecken, Innenflächen, Hausflächen, Vorplätze) aus RoadGeometry + RoadFaces.
##
## KACHELN: 128-m-Kacheln mit je zwei Flächen – Asphalt als MeshInstance3D OHNE Kollider unter navigation.streets
## (der Bodenkollider von freeform_ground trägt die Fahrbahn), Pflaster als StaticBody3D mit EINEM Trimesh (Oberseite +
## Seitenflächen) auf LAYER_GROUND unter navigation.sidewalks. Höchstens 2 Draw Calls je Kachel, sichtbar meist 12–24.
## keep_visible (level_of_detail darf den Boden nicht ausblenden), keine Schatten (liegt flach, wirft nichts).
## Der Editor baut nur die Kacheln im geänderten Rechteck neu (rebuild_rect): remove_child + queue_free, nie free().
##
## HÖHEN (Gelände): Jedes Dreieck wird an den 6-m-Rasterlinien UND der Zelldiagonale von terrain_builder geschnitten
## und bekommt die Höhe der Dreiecksebene (freeform_ground.height_tri) – so ist Netz = Kollider = GroundIndex.ground_at,
## nichts sticht durch, nichts schwebt. Asphalt liegt AUF dieser Höhe, Pflaster 10 cm darüber, die Seitenflächen reichen
## 5 cm darunter (konstant 0,15 m – deckt Rundungsfugen zum Boden). Flache Karten sparen sich das Schneiden.
## Normalen: EINE Quelle (freeform_ground.normal_at) für Band, Kreuzung, Pflaster und Boden – keine Lichtkanten an Nähten.
##
## VERTEX-VERTRAG (siehe shaders/road_surface.gdshader und paving_surface.gdshader, dort ausführlich):
##   Asphalt: 5 Punkte quer (−hw, −hw+0,6, 0, hw−0,6, hw); Bandenden = exakt die Mündungspunkte der Kreuzung (keine
##            T-Risse). UV (u, v), UV2 (Bordsteinabstand, along), CUSTOM0 (hw, v_mouth_a, v_mouth_b, flags),
##            CUSTOM1 (seed01, lanes_fwd, lanes_bwd, lane_w). Mittelblock-Zebras teilen das Band in Stücke mit eigenen
##            Mündungswerten. Kreuzung: 0,6-m-Rinnsteinring entlang der Bordsteinketten + Innenpolygon (Flag 16).
##   Pflaster: UV = Modus-Koordinaten (CURB (d, s) / LOCAL frame / WORLD xz), UV2 = (Modus, Gullideckel erlaubt),
##            CUSTOM0 = (d, s, Lauflänge, Deckel-Phase), COLOR = Viertelton sRGB + Art (1 Band/Ecke, 0,5 innen, 0 Seite).
##
## ZWISCHENSPEICHER (Editor, keep_fragments): Eine Kachel ist die Summe ihrer TEILSTÜCKE – Fahrbahnband je Strich,
## Kreuzung, Pflasterstück. Jedes Teilstück entsteht einmal als eigene kleine Fläche (Frag) unter einem Schlüssel aus
## GENAU den Eingaben, die seine Punkte bestimmen (Strich: Mittellinie, v, Mündungen …; Pflasterstück: Umriss, Art,
## Rahmen, Farbe, Außenkanten und die Bordsteinläufe in seiner Reichweite samt Reihenfolge; dazu die Höhen). Beim
## Neubau einer Kachel werden gleiche Teilstücke nur angehängt, nur geänderte neu gerechnet – das Ergebnis ist
## bitgleich zum Bau ohne Speicher (derselbe Code erzeugt jedes Teilstück, angehängt in derselben Reihenfolge).
## GEMESSEN vorher: ein Straßenstrich baute 4–9 Kacheln komplett (bis 290 ms Mesher je Übernahme). Das Spiel (F5) lässt
## den Speicher aus (keep_fragments = false) und rechnet dieselben Teilstücke ohne sie aufzuheben.
## GESTAFFELT (Editor): stage_rect legt einen Auftrag an, stage_step rechnet ihn Teilstück für Teilstück mit Zeitbudget
## ab (über mehrere Bilder), stage_commit tauscht die betroffenen Kacheln auf einen Schlag aus – bis dahin stehen die
## alten. rebuild_rect, build_all und warm_up sind derselbe Weg ohne Budget.
##
## EINGABEN kommen parallel aus Paket B (road_geometry / road_faces) – hier bewusst KEIN preload darauf: geo und faces
## werden nur über Felder gelesen (Objekt oder Dictionary, _field), die Art-/Modus-Konstanten von road_faces zur
## Laufzeit aus dem Skript (Vorgabe = Reihenfolge der Schnittstelle). So bleibt diese Datei für sich parsebar.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Districts = preload("res://scripts/data/districts.gd")
const FreeformGround = preload("res://scripts/world/freeform/freeform_ground.gd")
const FreeformMaterials = preload("res://scripts/world/freeform/freeform_materials.gd")

const TILE := 128.0
const GUTTER_W := 0.6            # Rinnsteinstreifen (Spalten −hw+0,6 / hw−0,6, Kreuzungsring)
const PAVING_LIFT := 0.1         # = Config.SIDEWALK_HEIGHT
const EDGE_DROP := 0.05          # Seitenflächen reichen so weit unter den Boden (0,1 + 0,05 = 0,15 m)
const PREVIEW_LIFT := 0.03       # Editor-Vorschau über der fertigen Straße
const MIDBLOCK_MOUTH := 2.5      # virtuelle Mündung hinter einem Mittelblock-Schnitt (Band 1,15..3,85 -> ±1,35 m)
const FAR := 1.0e6               # "keine Mündung" (geschlossener Ring ohne Kreuzung)
const ROAD_FACES_PATH := "res://scripts/world/freeform/road_faces.gd"
const DEFAULT_PAVEMENT := Color(0.47, 0.46, 0.43)

## RoadGeometry-Knotenarten (Schnittstelle Paket B)
const JUNCTION := 0
const END := 1
const JOIN := 2

## Flags in CUSTOM0.w (road_surface.gdshader)
const FLAG_CROSS_A := 1
const FLAG_CROSS_B := 2
const FLAG_ONEWAY := 4
const FLAG_NO_MARKS := 8
const FLAG_JUNCTION := 16
const FLAG_LOT := 32

## Modus-Codes in UV2.x (paving_surface.gdshader)
const MODE_CURB := 0
const MODE_LOCAL := 1
const MODE_WORLD := 2

const ASPHALT_FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
const PAVING_FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

## Vector2i -> {"asphalt": MeshInstance3D|null, "paving": StaticBody3D|null}
var tiles: Dictionary = {}
## Optional: Höhenkarte statt Terrain.heights (Tests). Leer = Terrain.heights, wenn Terrain.active, sonst flach.
var heights := PackedFloat32Array()
## Editor: Teilstücke zwischenspeichern (siehe ZWISCHENSPEICHER im Kopf; warm_up schaltet es ein)
var keep_fragments := false

var _fmats: FreeformMaterials
var _streets: Node3D
var _sidewalks: Node3D
var _bounds := {}               # Vector2i -> Rect2 des Inhalts (für rebuild_rect)
var _h := PackedFloat32Array()  # Höhen des laufenden Baus (leer = flach)
var _filter_rect := Rect2()
var _tint_cache := {}
var _frags := {}                # Schlüssel (Array) -> Frag
var _tile_frags := {}           # Vector2i -> Array der Frags, aus denen die gebaute Kachel besteht (Bau-Reihenfolge)
var _born: Array = []           # in diesem Bau neu angelegte Frags (unbenutzte werden danach weggeräumt)
var _h_key: Array = []          # Größe + Hash der Höhen des laufenden Baus – Teil jedes Schlüssels
var _runs: CurbRuns = null      # Bordsteinläufe des letzten Baus: gleiche Bordsteine + Laternen = dieselben Läufe
var _runs_curbs: Variant = null
var _runs_lamps: Variant = null
# Konstanten von road_faces.gd (Art, UV-Modus) – Vorgaben in der Reihenfolge der Schnittstelle
var _k_band := 0
var _k_corner := 1
var _m_curb := 0
var _m_local := 1


## Eine Fläche im Aufbau (Asphalt oder Pflaster einer Kachel, oder die ganze Vorschau)
class Surf:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	var faces := PackedVector3Array()   # Pflaster: Kollisionsdreiecke (verts[index[i]]), je Teilstück mitgerechnet
	var bounds := Rect2()
	var has_bounds := false

	func note(x: float, z: float) -> void:
		if has_bounds:
			bounds = bounds.expand(Vector2(x, z))
		else:
			bounds = Rect2(x, z, 0.0, 0.0)
			has_bounds = true

	## Dreieck mit Oberseite nach oben (Godot: im Uhrzeigersinn von oben gesehen = vorn); Nullflächen fallen weg
	func tri(i: int, j: int, k: int) -> void:
		var a := verts[i]
		var b := verts[j]
		var c := verts[k]
		var cross := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
		if absf(cross) < 1.0e-10:
			return
		if cross > 0.0:
			index.append_array(PackedInt32Array([i, j, k]))
		else:
			index.append_array(PackedInt32Array([i, k, j]))


## Ein zwischengespeichertes Teilstück (Fahrbahnband eines Strichs, eine Kreuzung oder ein Pflasterstück): seine
## Punkte je Kachel, Indizes ab 0 innerhalb des Stücks. Gleicher Schlüssel = gleiche Eingaben = bitgleiche Punkte.
class Frag:
	var key: Array = []
	var parts := {}          # Vector2i -> Surf
	var refs := 0            # so viele Kachel-Listen (_tile_frags) führen es gerade


## BORDSTEINLÄUFE: die Bordsteinlinien (faces.curbs), an Ecken (Fillets, Knicke) in Läufe geteilt. Liefert je Punkt
## den Abstand zum Bordstein und die Lauflänge s – daraus malt der Shader Bordsteinstreifen, Kantenraster und Deckel.
## SCHNELL (gemessen: diese Abfragen waren 196 von 309 ms eines vollen Pflasterbaus mit 916 Stücken – der Hauptteil
## des Ruckelns beim Straßenzeichnen): Segmentdaten liegen flach vorgerechnet bereit (Anfang, Richtung, Länge²,
## Wurzel, Lauf-s am Anfang), die Rechnung steht inline statt in einem Aufruf je Segment, und project() fragt ein
## eigenes Zellraster je Lauf statt alle fremden Segmente im 5x5-Fenster zu überspringen. Dieselben Rechenschritte in
## derselben Besuchsreihenfolge wie vorher – die Ergebnisse sind bitgleich.
class CurbRuns:
	const CELL := 6.0
	const SPLIT_ANGLE := 0.35        # rad: schärfere Knicke trennen Läufe
	const SPLIT_CURV := 1.0 / 3.0    # 1/m: Radius unter 3 m ist Ecke (Fillet 1,5 m), Kurven (≥ 4,5 m) bleiben Lauf
	var pts: Array[PackedVector2Array] = []
	var cum: Array[PackedFloat32Array] = []
	var closed: Array[bool] = []
	var phase := PackedFloat32Array()
	var grid := {}                   # Vector2i -> Array globaler Segmentnummern (Lauf für Lauf, Segment für Segment)
	var run_grid := {}               # Vector3i(Zelle x, Zelle z, Lauf) -> Array (nur die Segmente dieses Laufs)
	var seg_a := PackedVector2Array()        # je Segment (global nummeriert): Anfangspunkt
	var seg_ab := PackedVector2Array()       # Richtung (Ende − Anfang)
	var seg_len2 := PackedFloat64Array()     # Länge²
	var seg_root := PackedFloat64Array()     # Länge (Wurzel aus seg_len2)
	var seg_cum := PackedFloat64Array()      # Lauf-s am Anfang
	var seg_run := PackedInt32Array()        # Lauf
	## Je Lauf alles, was ein Pflasterstück von ihm abliest: [Punkte, geschlossen, Deckel-Phase] (Schlüssel der Teilstücke)
	var run_sig: Array = []

	func build(curbs: Variant, lamps: Variant) -> void:
		if curbs is Array:
			for c: Variant in curbs:
				if c is PackedVector2Array:
					_split_runs(c)
		phase.resize(pts.size())
		phase.fill(0.0)
		if lamps is Array:
			_phase_for_lamps(lamps)
		for run in pts.size():
			run_sig.append([pts[run], closed[run], phase[run]])

	func length(run: int) -> float:
		var c := cum[run]
		return c[c.size() - 1]

	## Nächster Bordsteinpunkt im Umkreis: Vector3(Lauf, Abstand, s) – Lauf −1, wenn keiner. only_run: nur dieser Lauf.
	## Rechnung wie _seg_hit, Zeile für Zeile (gleiche float32/float64-Schritte), nur ohne Aufruf je Segment.
	func nearest(p: Vector2, radius: float, only_run := -1) -> Vector3:
		var best_run := -1
		var best_d := INF
		var best_s := 0.0
		var r := ceili(radius / CELL)
		var cx := floori(p.x / CELL)
		var cz := floori(p.y / CELL)
		for gz in range(cz - r, cz + r + 1):
			for gx in range(cx - r, cx + r + 1):
				var list: Variant = grid.get(Vector2i(gx, gz)) if only_run < 0 else run_grid.get(Vector3i(gx, gz, only_run))
				if list == null:
					continue
				for g: int in list:
					var a := seg_a[g]
					var ab := seg_ab[g]
					var len2 := seg_len2[g]
					var t := 0.0 if len2 < 1.0e-12 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
					var d := p.distance_to(a + ab * t)
					if d < best_d:
						best_d = d
						best_run = seg_run[g]
						best_s = seg_cum[g] + t * seg_root[g]
		if best_d > radius:
			return Vector3(-1.0, INF, 0.0)
		return Vector3(float(best_run), best_d, best_s)

	## (Abstand, s) von p zu einem bestimmten Lauf – erst über das Raster, sonst über alle Segmente des Laufs.
	func project(run: int, p: Vector2, radius: float) -> Vector2:
		var hit := nearest(p, radius, run)
		if hit.x >= 0.0:
			return Vector2(hit.y, hit.z)
		var best := Vector2(INF, 0.0)
		for seg in pts[run].size() - 1:
			var h := _seg_hit(run, seg, p)
			if h.x < best.x:
				best = h
		return best

	func _seg_hit(run: int, seg: int, p: Vector2) -> Vector2:
		var line := pts[run]
		var a := line[seg]
		var ab := line[seg + 1] - a
		var len2 := ab.length_squared()
		var t := 0.0 if len2 < 1.0e-12 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		return Vector2(p.distance_to(a + ab * t), cum[run][seg] + t * sqrt(len2))

	func _split_runs(poly: PackedVector2Array) -> void:
		var n := poly.size()
		if n < 2:
			return
		if n > 3 and poly[0].distance_squared_to(poly[n - 1]) < 1.0e-6:
			# geschlossene Schleife: an einer Ecke aufschneiden, damit kein Lauf künstlich bei Index 0 endet
			var ring := poly.slice(0, n - 1)
			var m := ring.size()
			var first := -1
			for i in m:
				if _sharp(ring[(i - 1 + m) % m], ring[i], ring[(i + 1) % m]):
					first = i
					break
			if first < 0:
				var loop := ring.duplicate()
				loop.append(ring[0])
				_add(loop, true)
				return
			var line := PackedVector2Array()
			for k in m + 1:
				line.append(ring[(first + k) % m])
			poly = line
			n = line.size()
		var cur := PackedVector2Array([poly[0]])
		for i in range(1, n):
			cur.append(poly[i])
			if i < n - 1 and _sharp(poly[i - 1], poly[i], poly[i + 1]):
				_add(cur, false)
				cur = PackedVector2Array([poly[i]])
		_add(cur, false)

	static func _sharp(a: Vector2, b: Vector2, c: Vector2) -> bool:
		var d1 := b - a
		var d2 := c - b
		var l1 := d1.length()
		var l2 := d2.length()
		if l1 < 1.0e-5 or l2 < 1.0e-5:
			return false
		var ang := absf(d1.angle_to(d2))
		return ang > SPLIT_ANGLE or ang / (0.5 * (l1 + l2)) > SPLIT_CURV

	func _add(line: PackedVector2Array, is_closed: bool) -> void:
		if line.size() < 2 or line.size() > 0xFFFF:
			return
		var c := PackedFloat32Array([0.0])
		for i in range(1, line.size()):
			c.append(c[i - 1] + line[i].distance_to(line[i - 1]))
		if c[c.size() - 1] < 0.01:
			return
		var run := pts.size()
		pts.append(line)
		cum.append(c)
		closed.append(is_closed)
		for seg in line.size() - 1:
			var a := line[seg]
			var b := line[seg + 1]
			var g := seg_a.size()
			var ab := b - a
			var len2 := ab.length_squared()
			seg_a.append(a)
			seg_ab.append(ab)
			seg_len2.append(len2)
			seg_root.append(sqrt(len2))
			seg_cum.append(c[seg])
			seg_run.append(run)
			for gz in range(floori(minf(a.y, b.y) / CELL), floori(maxf(a.y, b.y) / CELL) + 1):
				for gx in range(floori(minf(a.x, b.x) / CELL), floori(maxf(a.x, b.x) / CELL) + 1):
					var key := Vector2i(gx, gz)
					if not grid.has(key):
						grid[key] = []
					(grid[key] as Array).append(g)
					var own := Vector3i(gx, gz, run)
					if not run_grid.has(own):
						run_grid[own] = []
					(run_grid[own] as Array).append(g)

	## Deckel-Phase je Lauf (0 oder 6 m): die, bei der am wenigsten Laternen auf einem Deckelplatz stehen.
	func _phase_for_lamps(lamps: Array) -> void:
		var hits := {}
		for l: Variant in lamps:
			var lp: Variant = l.get("p") if l is Dictionary else l
			if not lp is Vector2:
				continue
			var h := nearest(lp, 1.5)
			if h.x < 0.0:
				continue
			var run := int(h.x)
			if not hits.has(run):
				hits[run] = []
			(hits[run] as Array).append(h.z)
		for run: int in hits:
			var total := length(run)
			var best_phase := 0.0
			var best_conflicts := 1 << 30
			for ph: float in [0.0, 6.0]:
				var anchor := total * 0.5 + ph
				var conflicts := 0
				for s: float in hits[run]:
					var slot := anchor + roundf((s - anchor) / 12.0) * 12.0
					if absf(s - slot) < 2.2:
						conflicts += 1
				if conflicts < best_conflicts:
					best_conflicts = conflicts
					best_phase = ph
			phase[run] = best_phase


func _init(fmats: FreeformMaterials) -> void:
	_fmats = fmats
	_read_face_constants()


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## Alles bauen (Stadtbau). Vorhandene Kacheln werden ersetzt.
func build_all(geo, faces: Dictionary, streets_parent: Node3D, sidewalks_parent: Node3D) -> void:
	_streets = streets_parent
	_sidewalks = sidewalks_parent
	for key: Variant in tiles.keys():
		_drop_tile(key)
	_frags.clear()
	_tile_frags.clear()
	_born.clear()
	_h = _resolve_heights()
	var job := _new_job(geo, faces, {})
	stage_step(job, 0)
	_swap_lists({}, job["lists"])
	_commit(job["asurfs"], job["psurfs"])


## Editor beim Öffnen einer freien Karte: Speicher einschalten und die Teilstücke der gebauten Kacheln einmal rechnen
## (ohne Knoten) – sonst zahlte der erste Strich in jeder Gegend den vollen Kachelbau. Gleicher Stand wie build_all.
func warm_up(geo, faces: Dictionary) -> void:
	keep_fragments = true
	_h = _resolve_heights()
	var job := _new_job(geo, faces, {})
	stage_step(job, 0)
	_swap_lists(_tile_frags.duplicate(), job["lists"])


## Nur die Kacheln neu bauen, deren alter oder neuer Inhalt das Rechteck berührt (Editor, dirty_rect von RoadGeometry).
func rebuild_rect(geo, faces: Dictionary, rect: Rect2) -> void:
	if _streets == null or _sidewalks == null:
		return
	var job := stage_rect(geo, faces, rect)
	stage_step(job, 0)
	stage_commit(job)


## Auftrag für einen gestaffelten Neubau der Kacheln um rect (Stand: diese Geometrie, diese Flächen, die Höhen von
## jetzt). Die Kacheln bleiben bis stage_commit unangetastet.
func stage_rect(geo, faces: Dictionary, rect: Rect2) -> Dictionary:
	_h = _resolve_heights()
	return _new_job(geo, faces, _affected(geo, faces, rect))


## Auftrag weiterrechnen, bis budget_usec verbraucht ist (0 = bis zum Ende). true = fertig.
func stage_step(job: Dictionary, budget_usec: int) -> bool:
	var start := Time.get_ticks_usec()
	_h = job["h"]
	_h_key = job["h_key"]
	_filter_rect = job["filter_rect"]
	var filter: Dictionary = job["affected"]
	var lists: Dictionary = job["lists"]
	while true:
		var phase := int(job["phase"])
		var i := int(job["i"])
		if phase == 0:
			# Fahrbahnbänder Strich für Strich
			var strokes: Array = job["strokes"]
			if i >= strokes.size():
				job["phase"] = 1
				job["i"] = 0
				continue
			job["i"] = i + 1
			var st: Dictionary = strokes[i]
			if not filter.is_empty():
				# wie in _stroke: ein Strich ganz außerhalb der Kacheln trägt nichts bei
				var center := _v2(st.get("center"))
				if center.size() < 2 or not _bbox(center).grow(float(st.get("hw", 3.0)) + 1.0).intersects(_filter_rect, true):
					continue
			_use(_stroke_frag(job["geo"], st, job["junctions"]), job["asurfs"], filter, lists)
		elif phase == 1:
			# Kreuzungen
			var ids: Array = job["jids"]
			if i >= ids.size():
				job["phase"] = 2
				job["i"] = 0
				continue
			job["i"] = i + 1
			var j: Dictionary = (job["junctions"] as Dictionary)[ids[i]]
			if not filter.is_empty() and not filter.has(_tile_of(_vec2(j.get("pos")))):
				continue
			_use(_junction_frag(j), job["asurfs"], filter, lists)
		elif phase == 2:
			_paving_prep(job)
			job["phase"] = 3
			job["i"] = 0
		elif phase == 3:
			# Pflaster Stück für Stück
			var infos: Array = job["infos"]
			if i >= infos.size():
				job["phase"] = 4
				return true
			job["i"] = i + 1
			var info: Array = infos[i]
			var bb: Rect2 = info[2]
			var tile := _tile_of(bb.get_center())
			_use(_piece_frag(info[0], info[1], bb, tile, job["runs"], job["edges"]), job["psurfs"], {tile: true}, lists)
		else:
			return true
		if budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec:
			return false
	return true


## Fertigen Auftrag einsetzen: betroffene Kacheln weg, neue hinein (ein Bild – keine halben Zustände zu sehen)
func stage_commit(job: Dictionary) -> void:
	if _streets == null or _sidewalks == null:
		return
	for key: Variant in job["affected"]:
		_drop_tile(key)
	_swap_lists(job["affected"], job["lists"])
	_commit(job["asurfs"], job["psurfs"])


## Kacheln, die ein Neubau um rect ersetzen muss
func _affected(geo, faces: Dictionary, rect: Rect2) -> Dictionary:
	var affected := {}
	# 1. Kacheln unter dem Rechteck (+4 m: ein Bandstück ist kürzer, sein Mittelpunkt liegt also darin)
	var grown := rect.grow(4.0)
	for tz in range(floori(grown.position.y / TILE), floori(grown.end.y / TILE) + 1):
		for tx in range(floori(grown.position.x / TILE), floori(grown.end.x / TILE) + 1):
			affected[Vector2i(tx, tz)] = true
	# 2. Kacheln, deren ALTER Inhalt hineinragt (große Innenflächen, verschwundene Kreuzungen)
	for key: Variant in _bounds:
		var old: Rect2 = _bounds[key]
		if old.grow(0.05).intersects(rect, true):
			affected[key] = true
	# 3. NEUE Kreuzungen und Pflasterstücke, die hineinragen – sie gehören der Kachel ihres Mittelpunkts
	var junctions := _dict(_field(geo, "junctions"))
	for id: Variant in junctions:
		var j: Dictionary = junctions[id]
		var poly := _v2(j.get("poly"))
		var pos := _vec2(j.get("pos"))
		var bb := _bbox(poly) if poly.size() >= 3 else Rect2(pos, Vector2.ZERO).grow(20.0)
		if bb.intersects(rect, true):
			affected[_tile_of(pos)] = true
	for piece: Variant in _arr(faces.get("paving")):
		if not piece is Dictionary:
			continue
		var poly := _v2((piece as Dictionary).get("poly"))
		if poly.size() >= 3:
			var bb := _bbox(poly)
			if bb.intersects(rect, true):
				affected[_tile_of(bb.get_center())] = true
	return affected


## Vorschau-Band des gerade gezogenen Strichs (Editor): alle Straßen und Kreuzungen von geo_local als EIN Mesh,
## 3 cm angehoben, Vorschau-Material mit Tiefen-Bias, ohne Kollision. Der Aufrufer entfernt es wieder.
func preview(parent: Node3D, geo_local) -> MeshInstance3D:
	_h = _resolve_heights()
	var s := Surf.new()
	for st: Dictionary in _strokes(geo_local):
		_stroke(geo_local, st, {}, {}, PREVIEW_LIFT, s)
	var junctions := _dict(_field(geo_local, "junctions"))
	for id: Variant in junctions:
		_junction(junctions[id], {}, {}, PREVIEW_LIFT, s)
	var mi := MeshInstance3D.new()
	mi.name = "RoadPreview"
	if s.index.size() >= 3:
		mi.mesh = _asphalt_mesh(s)
	mi.material_override = _fmats.preview
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("keep_visible", true)
	parent.add_child(mi)
	return mi


# ==============================================================================
#  ERZEUGEN
# ==============================================================================

## Auftrag: filter (affected) leer = alle Kacheln, sonst nur die Schlüssel darin. Alles läuft über Teilstücke (Frag):
## Strich für Strich, Kreuzung für Kreuzung, Stück für Stück – aus dem Speicher oder frisch gerechnet – und wird in der
## Reihenfolge des Baus an die Kachelflächen gehängt (asurfs/psurfs). lists: Kachel -> benutzte Frags (Speicher).
## Die Höhen (_h) gelten, wie sie beim Anlegen stehen.
func _new_job(geo, faces: Dictionary, filter: Dictionary) -> Dictionary:
	var filter_rect := Rect2()
	var first := true
	for key: Variant in filter:
		var r := Rect2(Vector2(key.x, key.y) * TILE, Vector2(TILE, TILE))
		filter_rect = r if first else filter_rect.merge(r)
		first = false
	var junctions := _dict(_field(geo, "junctions"))
	return {"geo": geo, "faces": faces, "affected": filter, "asurfs": {}, "psurfs": {}, "lists": {}, "h": _h,
		"h_key": [_h.size(), hash(_h)], "filter_rect": filter_rect, "strokes": _strokes(geo), "junctions": junctions,
		"jids": junctions.keys(), "phase": 0, "i": 0, "infos": [], "edges": {}, "runs": null}


## Fahrbahnband eines Strichs als Teilstück (alle Kacheln, die es berührt). Schlüssel: alles, was _stroke liest.
func _stroke_frag(geo, st: Dictionary, junctions: Dictionary) -> Frag:
	var sid := int(st.get("id", -1))
	var ja: Dictionary = junctions.get(String(st.get("node_a", "")), {})
	var jb: Dictionary = junctions.get(String(st.get("node_b", "")), {})
	var key := ["S", st.get("center"), st.get("v"), st.get("hw"), st.get("mouth_v"), st.get("midblock_v"),
		st.get("cross"), st.get("flags"), st.get("lanes"), st.get("seed"), _mouth_pts(ja, sid, true),
		_mouth_pts(jb, sid, false), -1 if ja.is_empty() else int(ja.get("kind", JUNCTION)),
		-1 if jb.is_empty() else int(jb.get("kind", JUNCTION)), _h_key]
	var frag: Frag = _frags.get(key) if keep_fragments else null
	if frag != null:
		return frag
	frag = Frag.new()
	frag.key = key
	_stroke(geo, st, frag.parts, {}, 0.0, null)
	_keep(frag)
	return frag


## Kreuzung / Wendekopf / Übergang als Teilstück (eine Kachel: die ihres Mittelpunkts)
func _junction_frag(j: Dictionary) -> Frag:
	var arms := []
	for m: Variant in _arr(j.get("mouths")):
		if m is Dictionary:
			var md: Dictionary = m
			arms.append([md.get("pts"), md.get("zebra", false), md.get("marks", true)])
		else:
			arms.append(null)
	var key := ["J", j.get("pos"), arms, j.get("curb_chains"), j.get("poly"), _h_key]
	var frag: Frag = _frags.get(key) if keep_fragments else null
	if frag != null:
		return frag
	frag = Frag.new()
	frag.key = key
	_junction(j, frag.parts, {}, 0.0, null)
	_keep(frag)
	return frag


## Pflasterstück als Teilstück. Seine Punkte hängen außer am Stück selbst an den Außenkanten (Seitenflächen) und an den
## Bordsteinläufen, die ein Punkt in 1,5 m erreicht (Wahl des Laufs samt Reihenfolge bei Gleichstand, Projektion auf
## den gewählten Lauf, dessen Länge und Deckel-Phase) – genau die stehen im Schlüssel (_near_runs).
func _piece_frag(piece: Dictionary, poly: PackedVector2Array, bb: Rect2, tile: Vector2i, runs: CurbRuns,
		edges: Dictionary) -> Frag:
	var n := poly.size()
	var mode_in := int(piece.get("uv_mode", -1))
	var outer := PackedByteArray()
	outer.resize(n)
	for i in n:
		outer[i] = 1 if int(edges.get(_ekey(poly[i], poly[(i + 1) % n]), 0)) == 1 else 0
	var key := ["P", poly, int(piece.get("kind", _k_band)), mode_in, piece.get("frame") if mode_in == _m_local else null,
		_tint(String(piece.get("tint_key", "")), bb.get_center()), outer, _near_runs(runs, bb), _h_key]
	var frag: Frag = _frags.get(key) if keep_fragments else null
	if frag != null:
		return frag
	frag = Frag.new()
	frag.key = key
	var s := Surf.new()
	_paving_piece(s, piece, poly, runs, edges)
	s.faces.resize(s.index.size())
	for i in s.index.size():
		s.faces[i] = s.verts[s.index[i]]
	frag.parts[tile] = s
	_keep(frag)
	return frag


## Bordsteinläufe mit einem Segment in Zellen, die das Stück samt 1,5 m Rand berühren – aufsteigend nach Laufnummer
## (bei gleichem Abstand gewinnt in nearest() der frühere Lauf). Obermenge der Läufe, die das Stück erreichen können.
static func _near_runs(runs: CurbRuns, bb: Rect2) -> Array:
	var r := bb.grow(1.5)
	var seen := {}
	for gz in range(floori(r.position.y / CurbRuns.CELL), floori(r.end.y / CurbRuns.CELL) + 1):
		for gx in range(floori(r.position.x / CurbRuns.CELL), floori(r.end.x / CurbRuns.CELL) + 1):
			var cell: Variant = runs.grid.get(Vector2i(gx, gz))
			if cell == null:
				continue
			for g: int in cell:
				seen[runs.seg_run[g]] = true
	var ids: Array = seen.keys()
	ids.sort()
	var out := []
	for id: int in ids:
		out.append(runs.run_sig[id])
	return out


## Neues Teilstück merken (nur mit Speicher)
func _keep(frag: Frag) -> void:
	if keep_fragments:
		_frags[frag.key] = frag
		_born.append(frag)


## Teilstück an die Kachelflächen hängen (nur Kacheln im Filter)
func _use(frag: Frag, surfs: Dictionary, filter: Dictionary, lists: Dictionary) -> void:
	for tile: Vector2i in frag.parts:
		if filter.is_empty() or filter.has(tile):
			_append(_surf(surfs, tile), frag.parts[tile])
			if keep_fragments:
				if not lists.has(tile):
					lists[tile] = []
				(lists[tile] as Array).append(frag)


## src hinten an dst: dieselben Punkte, Dreiecke um die Punktzahl von dst verschoben
static func _append(dst: Surf, src: Surf) -> void:
	if src.verts.is_empty():
		return
	var base := dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.normals.append_array(src.normals)
	dst.uv.append_array(src.uv)
	dst.uv2.append_array(src.uv2)
	dst.c0.append_array(src.c0)
	dst.c1.append_array(src.c1)
	dst.colors.append_array(src.colors)
	dst.faces.append_array(src.faces)
	if base == 0:
		dst.index.append_array(src.index)
	else:
		var at := dst.index.size()
		var count := src.index.size()
		dst.index.resize(at + count)
		for i in count:
			dst.index[at + i] = src.index[i] + base
	if src.has_bounds:
		dst.bounds = dst.bounds.merge(src.bounds) if dst.has_bounds else src.bounds
		dst.has_bounds = true


## Nach einem Bau: die neu gebauten Kacheln führen ab jetzt diese Frags (lists); was keine Kachel mehr führt, fällt aus
## dem Speicher. affected: Kacheln, deren alte Listen damit ersetzt sind.
func _swap_lists(affected: Dictionary, lists: Dictionary) -> void:
	if not keep_fragments:
		_born.clear()
		return
	var dropped: Array = []
	for tile: Variant in affected:
		for f: Frag in _tile_frags.get(tile, []):
			f.refs -= 1
			dropped.append(f)
		_tile_frags.erase(tile)
	for tile: Variant in lists:
		for f: Frag in lists[tile]:
			f.refs += 1
		_tile_frags[tile] = lists[tile]
	for f: Frag in dropped:
		if f.refs <= 0:
			_frags.erase(f.key)
	for f: Frag in _born:
		if f.refs <= 0:
			_frags.erase(f.key)
	_born.clear()


## Bordsteinläufe für diese Bordsteine und Laternen – mit Speicher der letzte Stand, solange beide gleich sind (reine
## Hausänderungen: dieselben Bordsteine)
func _curb_runs(curbs: Variant, lamps: Array) -> CurbRuns:
	if keep_fragments and _runs != null and (is_same(curbs, _runs_curbs) or curbs == _runs_curbs) \
			and (is_same(lamps, _runs_lamps) or lamps == _runs_lamps):
		return _runs
	var runs := CurbRuns.new()
	runs.build(curbs, lamps)
	if keep_fragments:
		_runs = runs
		_runs_curbs = curbs
		_runs_lamps = lamps
	return runs


## FAHRBAHN-BAND einer Straße (Kette aus Knoten 2. Grades): von Mündung a bis Mündung b, 5 Spalten quer.
func _stroke(geo, st: Dictionary, surfs: Dictionary, filter: Dictionary, lift: float, whole: Surf) -> void:
	var center := _v2(st.get("center"))
	var n := center.size()
	if n < 2:
		return
	var hw := float(st.get("hw", 3.0))
	if hw <= 0.05:
		return
	if not filter.is_empty() and whole == null:
		if not _bbox(center).grow(hw + 1.0).intersects(_filter_rect, true):
			return
	var vs := _f32(st.get("v"))
	if vs.size() != n:
		vs = PackedFloat32Array([0.0])
		for i in range(1, n):
			vs.append(vs[i - 1] + center[i].distance_to(center[i - 1]))
	var v0 := vs[0]
	var v1 := vs[n - 1]
	var mv: Variant = st.get("mouth_v")
	if mv is Vector2:
		v0 = clampf((mv as Vector2).x, vs[0], vs[n - 1])
		v1 = clampf((mv as Vector2).y, v0, vs[n - 1])
	if v1 - v0 < 0.05:
		return
	var gw := minf(GUTTER_W, hw * 0.4)
	var junctions := _dict(_field(geo, "junctions"))
	var sid := int(st.get("id", -1))
	var ja: Dictionary = junctions.get(String(st.get("node_a", "")), {})
	var jb: Dictionary = junctions.get(String(st.get("node_b", "")), {})
	var mouth_a := _mouth_pts(ja, sid, true)
	var mouth_b := _mouth_pts(jb, sid, false)
	var cross := Vector2i(1, 1)
	var cv: Variant = st.get("cross")
	if cv is Vector2i:
		cross = cv
	# Zebras nur an echten Kreuzungen (nie an Wendekopf oder Übergang)
	var cross_a := not ja.is_empty() and int(ja.get("kind", JUNCTION)) == JUNCTION and cross.x > 0
	var cross_b := not jb.is_empty() and int(jb.get("kind", JUNCTION)) == JUNCTION and cross.y > 0
	var base_flags := int(st.get("flags", 0)) & (FLAG_ONEWAY | FLAG_NO_MARKS | FLAG_LOT)
	var lanes := Vector2i(1, 1)
	var lv: Variant = st.get("lanes")
	if lv is Vector2i:
		lanes = lv
	var lane_w := 2.0 * hw / maxf(float(lanes.x + lanes.y), 1.0)
	var seed01 := float(posmod(int(st.get("seed", 0)), 65521)) / 65521.0
	var k1 := PackedFloat32Array([seed01, float(lanes.x), float(lanes.y), lane_w])

	# Mittelblock-Schnitte (mindestens 3 m von den Mündungen)
	var cuts := PackedFloat32Array()
	for m in _f32(st.get("midblock_v")):
		if m > v0 + 3.0 and m < v1 - 3.0:
			cuts.append(m)
	cuts.sort()
	# Abtastpunkte: Mündungen, Schnitte und alle Mittellinienpunkte dazwischen
	var sv := PackedFloat32Array([v0])
	for v in vs:
		if v > v0 + 0.05 and v < v1 - 0.05 and not _near_any(v, cuts, 0.05):
			sv.append(v)
	sv.append_array(cuts)
	sv.append(v1)
	sv.sort()
	# Tangenten an den Mittellinienpunkten (Mittel der Nachbarsegmente)
	var tan := PackedVector2Array()
	tan.resize(n)
	for i in n:
		var d := Vector2.ZERO
		if i > 0:
			d += (center[i] - center[i - 1]).normalized()
		if i < n - 1:
			d += (center[i + 1] - center[i]).normalized()
		tan[i] = d.normalized() if d.length_squared() > 1.0e-12 else Vector2.RIGHT
	var U := PackedFloat32Array([-hw, -hw + gw, 0.0, hw - gw, hw])
	var D := PackedFloat32Array([0.0, gw, hw, gw, 0.0])
	var rows: Array[PackedVector2Array] = []
	var ctr := PackedVector2Array()
	var seg := 0
	for v in sv:
		while seg < n - 2 and vs[seg + 1] < v:
			seg += 1
		var span := vs[seg + 1] - vs[seg]
		var t := 0.0 if span <= 1.0e-6 else clampf((v - vs[seg]) / span, 0.0, 1.0)
		var c := center[seg].lerp(center[seg + 1], t)
		var tg := tan[seg].lerp(tan[seg + 1], t)
		tg = tg.normalized() if tg.length_squared() > 1.0e-12 else tan[seg]
		var nrm := Vector2(-tg.y, tg.x)   # + = rechts in Fahrtrichtung a->b (x/z von oben)
		var row := PackedVector2Array()
		for k in 5:
			row.append(c + nrm * U[k])
		rows.append(row)
		ctr.append(c)
	# Bandenden = exakt die Mündungspunkte der Kreuzung (dieselben Zahlen -> keine Risse)
	if mouth_a.size() == 5:
		rows[0] = _oriented(mouth_a, rows[0])
	if mouth_b.size() == 5:
		rows[rows.size() - 1] = _oriented(mouth_b, rows[rows.size() - 1])
	# along je Spalte: echte Bogenlänge der eigenen Spalte (Strichlänge in Kurven innen wie außen richtig)
	var along: Array[PackedFloat32Array] = []
	for j in rows.size():
		var cur := PackedFloat32Array()
		for k in 5:
			cur.append(v0 if j == 0 else along[j - 1][k] + rows[j][k].distance_to(rows[j - 1][k]))
		along.append(cur)
	# Stücke zwischen den Schnitten, jedes mit eigenen Mündungswerten und Zebra-Flags
	var marks := PackedInt32Array([0])
	for cut in cuts:
		marks.append(sv.find(cut))
	marks.append(sv.size() - 1)
	var count := marks.size() - 1
	for p in count:
		var j0 := marks[p]
		var j1 := marks[p + 1]
		if j1 <= j0:
			continue
		var ma: float = (v0 if not ja.is_empty() else -FAR) if p == 0 else sv[j0] - MIDBLOCK_MOUTH
		var mb: float = (v1 if not jb.is_empty() else FAR) if p == count - 1 else sv[j1] + MIDBLOCK_MOUTH
		var flags := base_flags
		if p > 0 or cross_a:
			flags |= FLAG_CROSS_A
		if p < count - 1 or cross_b:
			flags |= FLAG_CROSS_B
		var k0 := PackedFloat32Array([hw, ma, mb, float(flags)])
		_ribbon_piece(surfs, filter, whole, rows, along, sv, ctr, j0, j1, U, D, k0, k1, lift)


func _ribbon_piece(surfs: Dictionary, filter: Dictionary, whole: Surf, rows: Array[PackedVector2Array],
		along: Array[PackedFloat32Array], sv: PackedFloat32Array, ctr: PackedVector2Array, j0: int, j1: int,
		U: PackedFloat32Array, D: PackedFloat32Array, k0: PackedFloat32Array, k1: PackedFloat32Array,
		lift: float) -> void:
	var none := Vector2i(1 << 30, 1 << 30)
	var prev_key := none
	var prev_ids := PackedInt32Array()
	for j in range(j0, j1):
		var tile := _tile_of((ctr[j] + ctr[j + 1]) * 0.5)
		if whole == null and not filter.is_empty() and not filter.has(tile):
			prev_key = none
			continue
		var key := Vector2i(-(1 << 30), 0) if whole != null else tile
		var s: Surf = whole if whole != null else _surf(surfs, tile)
		var ra := _row_recs(rows[j], U, sv[j], D, along[j])
		var rb := _row_recs(rows[j + 1], U, sv[j + 1], D, along[j + 1])
		if _h.is_empty():
			# flach: 5 Punkte je Abtastung, von Nachbarstücken derselben Kachel geteilt
			var ids_a := prev_ids if key == prev_key else _add_row(s, ra, k0, k1, lift)
			var ids_b := _add_row(s, rb, k0, k1, lift)
			for k in 4:
				s.tri(ids_a[k], ids_a[k + 1], ids_b[k + 1])
				s.tri(ids_a[k], ids_b[k + 1], ids_b[k])
			prev_ids = ids_b
			prev_key = key
		else:
			for k in 4:
				_a_tri(s, ra[k], ra[k + 1], rb[k + 1], k0, k1, lift)
				_a_tri(s, ra[k], rb[k + 1], rb[k], k0, k1, lift)


static func _row_recs(row: PackedVector2Array, U: PackedFloat32Array, v: float, D: PackedFloat32Array,
		al: PackedFloat32Array) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for k in 5:
		out.append(PackedFloat32Array([row[k].x, row[k].y, U[k], v, D[k], al[k]]))
	return out


func _add_row(s: Surf, recs: Array[PackedFloat32Array], k0: PackedFloat32Array, k1: PackedFloat32Array,
		lift: float) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for r in recs:
		ids.append(_av(s, r, k0, k1, lift))
	return ids


## KREUZUNG / WENDEKOPF / ÜBERGANG: 0,6-m-Rinnsteinring entlang der Bordsteinketten, dazu das Innenpolygon aus den
## inneren Mündungspunkten und den inneren Ketten. Rückfall (unerwartete Topologie): das Polygon ohne Rinnstein.
func _junction(j: Dictionary, surfs: Dictionary, filter: Dictionary, lift: float, whole: Surf) -> void:
	var pos := _vec2(j.get("pos"))
	var tile := _tile_of(pos)
	if whole == null and not filter.is_empty() and not filter.has(tile):
		return
	var s: Surf = whole if whole != null else _surf(surfs, tile)
	var arms: Array[PackedVector2Array] = []
	for m: Variant in _arr(j.get("mouths")):
		if m is Dictionary:
			var pts := _v2((m as Dictionary).get("pts"))
			if pts.size() == 5:
				arms.append(pts)
	var hw := 3.0
	if not arms.is_empty():
		hw = 0.0
		for pts in arms:
			hw = maxf(hw, pts[0].distance_to(pts[4]) * 0.5)
	var gw := minf(GUTTER_W, hw * 0.4)
	var k0 := PackedFloat32Array([hw, -FAR, FAR, float(FLAG_JUNCTION)])
	var k1 := PackedFloat32Array([0.0, 1.0, 1.0, hw])
	var loops := _junction_loops(j, arms, hw, gw)
	if loops.is_empty():
		var poly := _v2(j.get("poly"))
		if poly.size() >= 3:
			for tri: PackedVector2Array in _triangles(poly):
				_a_tri(s, _jrec(tri[0], 5.0), _jrec(tri[1], 5.0), _jrec(tri[2], 5.0), k0, k1, lift)
		return
	for strip: Array in loops["strips"]:
		var outer: PackedVector2Array = strip[0]
		var inner: PackedVector2Array = strip[1]
		for i in outer.size() - 1:
			var o0 := _jrec(outer[i], 0.0)
			var o1 := _jrec(outer[i + 1], 0.0)
			var g0 := _jrec(inner[i], gw)
			var g1 := _jrec(inner[i + 1], gw)
			_a_tri(s, o0, o1, g1, k0, k1, lift)
			_a_tri(s, o0, g1, g0, k0, k1, lift)
	var ring: PackedVector2Array = loops["inner"]
	var ring_d: PackedFloat32Array = loops["inner_d"]
	var idx := Geometry2D.triangulate_polygon(ring)
	if idx.size() >= 3:
		for t in range(0, idx.size() - 2, 3):
			_a_tri(s, _jrec(ring[idx[t]], ring_d[idx[t]]), _jrec(ring[idx[t + 1]], ring_d[idx[t + 1]]),
				_jrec(ring[idx[t + 2]], ring_d[idx[t + 2]]), k0, k1, lift)
	else:
		for tri: PackedVector2Array in _triangles(ring):
			_a_tri(s, _jrec(tri[0], gw), _jrec(tri[1], gw), _jrec(tri[2], gw), k0, k1, lift)
	var pair := _main_pair(j, arms, pos)
	_guide_lines(s, arms, pair, lift)
	_box(s, j, arms, pair, ring, lift)


## LEITLINIEN durch die Kreuzung (Nutzer 2026-10-28: „Haltelinien dazu“ + gestrichelte Leitlinien): die beiden Randlinien
## der durchgehenden Hauptstraße laufen gestrichelt über die Kreuzung, wie bei einer Vorfahrtsstraße. Durchgehend = zwei
## fast gegenüberliegende Arme gleicher Breite; von mehreren Paaren das breiteste. Je Linie ein 0,12-m-Streifen knapp über
## dem Kreuzungsasphalt (Flag 64, Striche im road_surface-Shader nach v).
const GUIDE_W := 0.12
const GUIDE_LIFT := 0.012
const FLAG_GUIDE := 64

## Durchgehende Hauptstraße einer Kreuzung (ab 3 Armen): Indizes der beiden Arme, sonst (-1, -1)
func _main_pair(j: Dictionary, arms: Array[PackedVector2Array], pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	if int(j.get("kind", JUNCTION)) != JUNCTION or arms.size() < 3:
		return best
	var best_w := 0.0
	for a in arms.size():
		for b in range(a + 1, arms.size()):
			var da := (arms[a][2] - pos).normalized()
			var db := (arms[b][2] - pos).normalized()
			var wa := arms[a][0].distance_to(arms[a][4])
			var wb := arms[b][0].distance_to(arms[b][4])
			if da.dot(db) > -0.94 or absf(wa - wb) > 1.0:
				continue
			if minf(wa, wb) > best_w + 0.01:
				best_w = minf(wa, wb)
				best = Vector2i(a, b)
	return best


func _guide_lines(s: Surf, arms: Array[PackedVector2Array], best: Vector2i, lift: float) -> void:
	if best.x < 0:
		return
	var pa := arms[best.x]
	var pb := arms[best.y]
	var ea := [_inset(pa[0], pa[4]), _inset(pa[4], pa[0])]
	var eb := [_inset(pb[0], pb[4]), _inset(pb[4], pb[0])]
	# Seiten zuordnen: die kürzere Paarung (gegenüberliegende Arme zählen ihre Punkte gespiegelt)
	if (ea[0] as Vector2).distance_to(eb[0]) + (ea[1] as Vector2).distance_to(eb[1]) > \
			(ea[0] as Vector2).distance_to(eb[1]) + (ea[1] as Vector2).distance_to(eb[0]):
		eb.reverse()
	var k0 := PackedFloat32Array([GUIDE_W * 0.5, -FAR, FAR, float(FLAG_GUIDE)])
	var k1 := PackedFloat32Array([0.0, 1.0, 1.0, 1.0])
	for side in 2:
		var p: Vector2 = ea[side]
		var q: Vector2 = eb[side]
		var len := p.distance_to(q)
		if len < 1.0:
			continue
		var d := (q - p) / len
		var nrm := Vector2(-d.y, d.x) * GUIDE_W * 0.5
		var r0 := PackedFloat32Array([p.x - nrm.x, p.y - nrm.y, -GUIDE_W * 0.5, 0.0, 5.0, 0.0])
		var r1 := PackedFloat32Array([p.x + nrm.x, p.y + nrm.y, GUIDE_W * 0.5, 0.0, 5.0, 0.0])
		var r2 := PackedFloat32Array([q.x + nrm.x, q.y + nrm.y, GUIDE_W * 0.5, len, 5.0, len])
		var r3 := PackedFloat32Array([q.x - nrm.x, q.y - nrm.y, -GUIDE_W * 0.5, len, 5.0, len])
		_a_tri(s, r0, r1, r2, k0, k1, lift + GUIDE_LIFT)
		_a_tri(s, r0, r2, r3, k0, k1, lift + GUIDE_LIFT)


## BOX in der Kreuzungsmitte (Nutzer 2026-10-28: „auf der Kreuzungsmitte muss auch was sein“): gelber Rahmen mit
## Kreuzschraffur wie eine Box-Junction, genau die Schnittfläche beider Fahrbahnen, 1,2 m innerhalb der Bordsteine
## (die weißen Leitlinien liegen bei 0,72 m außen davor). Straße 1 = Hauptstraße (sonst der breiteste Arm), Straße 2 =
## der breiteste übrige Arm; schräge Kreuzungen ergeben ein Parallelogramm. Nur wo beide Arme Zebra und Markierung haben
## (keine Kreiseleinfahrten, Höfe, Gassen ohne Zebra). Eigene Fläche knapp über dem Asphalt, auf das Innenpolygon
## zugeschnitten; u/v = Abstand zur Achse von Straße 1/2, Halbmaße in CUSTOM1.y/z (Flag 128, Shader zeichnet).
const BOX_INSET := 1.2
const BOX_LIFT := 0.006
const BOX_MIN_HALF := 2.0
const FLAG_BOX := 128

func _box(s: Surf, j: Dictionary, arms: Array[PackedVector2Array], pair: Vector2i, ring: PackedVector2Array,
		lift: float) -> void:
	if int(j.get("kind", JUNCTION)) != JUNCTION or arms.size() < 3 or ring.size() < 3:
		return
	var mouths := _arr(j.get("mouths"))
	var ok := func(i: int) -> bool:
		var md: Dictionary = mouths[i] if i < mouths.size() and mouths[i] is Dictionary else {}
		return bool(md.get("zebra", false)) and bool(md.get("marks", true))
	var width := func(i: int) -> float: return arms[i][0].distance_to(arms[i][4])
	var r1 := pair.x
	var r2 := -1
	for i in arms.size():
		if i == pair.x or i == pair.y or not ok.call(i):
			continue
		if r1 < 0:
			r1 = i
		elif r2 < 0 or width.call(i) > width.call(r2):
			r2 = i
	if r1 < 0 or r2 < 0 or not ok.call(r1) or (pair.y >= 0 and not ok.call(pair.y)):
		return
	# Achsen: Mitte der Mündung, Richtung quer zur Mündungslinie; die Hauptstraße läuft durch beide Mündungsmitten
	var c1 := arms[r1][2]
	var d1 := (arms[r1][4] - arms[r1][0]).orthogonal().normalized()
	var w1: float = width.call(r1)
	if pair.y >= 0:
		d1 = (arms[pair.y][2] - c1).normalized()
		w1 = minf(w1, width.call(pair.y))
	var c2 := arms[r2][2]
	var d2 := (arms[r2][4] - arms[r2][0]).orthogonal().normalized()
	var n1 := d1.orthogonal()
	var n2 := d2.orthogonal()
	var h1 := w1 * 0.5 - BOX_INSET
	var h2: float = width.call(r2) * 0.5 - BOX_INSET
	var det := n1.x * n2.y - n1.y * n2.x
	if h1 < BOX_MIN_HALF or h2 < BOX_MIN_HALF or absf(det) < 0.3:
		return
	# Ecken: dot(P, n1) = dot(c1, n1) ± h1 und dot(P, n2) = dot(c2, n2) ± h2
	var para := PackedVector2Array()
	for sg: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var e1 := c1.dot(n1) + sg.x * h1
		var e2 := c2.dot(n2) + sg.y * h2
		para.append(Vector2((e1 * n2.y - e2 * n1.y) / det, (n1.x * e2 - n2.x * e1) / det))
	var k0 := PackedFloat32Array([1.0, -FAR, FAR, float(FLAG_BOX)])
	var k1 := PackedFloat32Array([0.0, h1, h2, 1.0])
	# Schnitt einer konvexen Box mit einem einfachen Polygon: keine Löcher
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(para, ring):
		var idx := Geometry2D.triangulate_polygon(poly)
		for t in range(0, idx.size() - 2, 3):
			var rec: Array[PackedFloat32Array] = []
			for q in 3:
				var p := poly[idx[t + q]]
				rec.append(PackedFloat32Array([p.x, p.y, (p - c1).dot(n1), (p - c2).dot(n2), 5.0, 0.0]))
			_a_tri(s, rec[0], rec[1], rec[2], k0, k1, lift + BOX_LIFT)


## Punkt der Randlinie an einer Mündung: 0,72 m vom Bordsteinpunkt edge Richtung other (wie im Band: curb = 0,72)
static func _inset(edge: Vector2, other: Vector2) -> Vector2:
	return edge + (other - edge).normalized() * 0.72


static func _jrec(p: Vector2, d: float) -> PackedFloat32Array:
	return PackedFloat32Array([p.x, p.y, 0.0, 0.0, d, 0.0])


## Ring um die Kreuzung: Arm für Arm (innere Mündungspunkte) und Kette für Kette (innere Rinnsteinlinie).
## Liefert {} bei unerwarteter Topologie (Kette ohne passende Mündung, Umlauf schließt nicht).
func _junction_loops(j: Dictionary, arms: Array[PackedVector2Array], hw: float, gw: float) -> Dictionary:
	var chains: Array[PackedVector2Array] = []
	for c: Variant in _arr(j.get("curb_chains")):
		var pc := _v2(c)
		if pc.size() >= 2:
			chains.append(pc)
	if arms.is_empty() or chains.is_empty():
		return {}
	var at := {}   # Vector2i(Arm, Ende 0|4) -> [Kette, umgedreht]
	for ci in chains.size():
		var ch := chains[ci]
		var e0 := _match_end(arms, ch[0])
		var e1 := _match_end(arms, ch[ch.size() - 1])
		if e0.x < 0 or e1.x < 0 or at.has(e0) or at.has(e1):
			return {}
		at[e0] = [ci, false]
		at[e1] = [ci, true]
	var inner := PackedVector2Array()
	var inner_d := PackedFloat32Array()
	var strips: Array = []
	var arm := 0
	var entry := 0
	var steps := 0
	while true:
		var pts := arms[arm]
		var leave := 4 if entry == 0 else 0
		for idx: int in ([1, 2, 3] if entry == 0 else [3, 2, 1]):
			inner.append(pts[idx])
			inner_d.append(hw if idx == 2 else gw)
		var link: Variant = at.get(Vector2i(arm, leave))
		if link == null:
			return {}
		var ch := chains[int(link[0])]
		if bool(link[1]):
			ch = _reversed(ch)
		var nxt := _match_end(arms, ch[ch.size() - 1])
		if nxt.x < 0:
			return {}
		var npts := arms[nxt.x]
		var start_in := pts[3] if leave == 4 else pts[1]
		var end_in := npts[1] if nxt.y == 0 else npts[3]
		var g := _offset_chain(ch, start_in, end_in, gw)
		strips.append([ch, g])
		for i in range(1, g.size() - 1):
			inner.append(g[i])
			inner_d.append(gw)
		arm = nxt.x
		entry = nxt.y
		steps += 1
		if arm == 0 or steps > arms.size():
			break
	if arm != 0 or entry != 0 or steps != arms.size():
		return {}
	# doppelte Nachbarpunkte raus (Ketten ohne Innenpunkte, geschlossener Umlauf) – sonst scheitert die Triangulierung
	var ring := PackedVector2Array()
	var ring_d := PackedFloat32Array()
	for i in inner.size():
		if ring.is_empty() or ring[ring.size() - 1].distance_squared_to(inner[i]) > 1.0e-6:
			ring.append(inner[i])
			ring_d.append(inner_d[i])
	if ring.size() > 1 and ring[0].distance_squared_to(ring[ring.size() - 1]) <= 1.0e-6:
		ring.remove_at(ring.size() - 1)
		ring_d.remove_at(ring_d.size() - 1)
	if ring.size() < 3:
		return {}
	return {"strips": strips, "inner": ring, "inner_d": ring_d}


## Äußeren Mündungspunkt (Ende 0 oder 4) eines Arms zu p finden (5 cm Toleranz): Vector2i(Arm, Ende) oder (−1, −1)
static func _match_end(arms: Array[PackedVector2Array], p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 0.0025
	for a in arms.size():
		for e: int in [0, 4]:
			var d := arms[a][e].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = Vector2i(a, e)
	return best


## Innere Rinnsteinlinie einer Bordsteinkette: gw nach innen versetzt; die Enden sind exakt die inneren Mündungspunkte.
## Die Seite liest sich am Startpunkt ab: dort liegt der innere Mündungspunkt quer zur Kette.
static func _offset_chain(ch: PackedVector2Array, start_in: Vector2, end_in: Vector2, gw: float) -> PackedVector2Array:
	var m := ch.size()
	var g := ch.duplicate()
	g[0] = start_in
	g[m - 1] = end_in
	if m <= 2:
		return g
	var d0 := ch[1] - ch[0]
	if d0.length_squared() < 1.0e-10:
		d0 = ch[m - 1] - ch[0]
	d0 = d0.normalized()
	var side := 1.0 if (start_in - ch[0]).dot(Vector2(-d0.y, d0.x)) >= 0.0 else -1.0
	for i in range(1, m - 1):
		var da := (ch[i] - ch[i - 1]).normalized()
		var db := (ch[i + 1] - ch[i]).normalized()
		var na := Vector2(-da.y, da.x)
		var nb := Vector2(-db.y, db.x)
		var nm := na + nb
		nm = nm.normalized() if nm.length_squared() > 1.0e-8 else na
		var scale := 1.0 / maxf(nm.dot(na), 0.5)   # Gehrung, begrenzt
		g[i] = ch[i] + nm * side * gw * scale
	return g


## PFLASTER: alle Stücke der Partition (faces.paving) plus Seitenflächen an ihren Außenkanten (Bordstein zur Fahrbahn,
## Rückkante zum offenen Boden). Außenkante = Kante, die kein zweites Stück teilt (die Partition ist wasserdicht).
## Vorbereitung des Pflasters eines Auftrags: Stücke der Kacheln (infos), Kantenzählung (Außenkanten bekommen
## Seitenflächen) und Bordsteinläufe
func _paving_prep(job: Dictionary) -> void:
	var faces: Dictionary = job["faces"]
	var filter: Dictionary = job["affected"]
	var list := _arr(faces.get("paving"))
	if list.is_empty():
		return
	var infos: Array = job["infos"]
	var emit_rect := Rect2()
	var have_rect := false
	var all: Array = []
	for item: Variant in list:
		if not item is Dictionary:
			continue
		var poly := _v2((item as Dictionary).get("poly"))
		if poly.size() < 3:
			continue
		var bb := _bbox(poly)
		var info := [item, poly, bb]
		all.append(info)
		if not filter.is_empty() and not filter.has(_tile_of(bb.get_center())):
			continue
		infos.append(info)
		emit_rect = emit_rect.merge(bb) if have_rect else bb
		have_rect = true
	if infos.is_empty():
		return
	# Kanten zählen – nur über Stücke, die an die gebauten grenzen können
	var edges := {}
	var near := emit_rect.grow(0.1)
	for info: Array in all:
		var ib: Rect2 = info[2]
		if not filter.is_empty() and not ib.intersects(near, true):
			continue
		var poly: PackedVector2Array = info[1]
		for i in poly.size():
			var key := _ekey(poly[i], poly[(i + 1) % poly.size()])
			edges[key] = int(edges.get(key, 0)) + 1
	job["edges"] = edges
	# Deckel-Phase nur nach den Strich- und Ecklaternen (lamps_base): Lücken- und Platzlaternen hängen auch an Häusern –
	# ein versetztes Haus schöbe sonst die Gullideckel eines ganzen Bordsteinlaufs, auch außerhalb der neu gebauten Kacheln
	var base: Variant = _field(job["geo"], "lamps_base")
	job["runs"] = _curb_runs(faces.get("curbs"), _arr(base if base is Array else _field(job["geo"], "lamps")))


## top_only: nur die Deckfläche (eine aufgelöste Schleife, siehe unten) – die Seitenflächen kommen vom ganzen Stück.
func _paving_piece(s: Surf, piece: Dictionary, poly: PackedVector2Array, runs: CurbRuns, edges: Dictionary,
		top_only := false) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	var untangled := false
	if idx.size() < 3 and not top_only:
		# SICH SELBST KREUZENDES STÜCK (10.11.2026): Ein Platz (ganze Fläche als ein Stück, road_faces) übernimmt die
		# Bordsteinschleife, und die kreuzt sich, wo ein Bogen über die Ecke hinausschießt (ch07/ec12: zwei Lappen von
		# 0,1 m²) oder zwei Straßen ohne Kreuzung übereinander liegen (ch16/ec16). triangulate_polygon scheitert daran,
		# decompose_polygon_in_convex ebenso ("Convex decomposing failed") – die Deckfläche fehlte ganz (914 bis 2571 m²).
		# Jetzt: in einfache Schleifen auflösen, jede als eigene Deckfläche. Die Seitenflächen bleiben die des ganzen
		# Stücks (unten, wie bisher).
		var loops := _uncrossed(poly)
		if not loops.is_empty():
			for loop: PackedVector2Array in loops:
				_paving_piece(s, piece, loop, runs, edges, true)
			untangled = true
	var n := poly.size()
	var kind := int(piece.get("kind", _k_band))
	var mode_in := int(piece.get("uv_mode", -1))
	var mode := MODE_WORLD
	if mode_in == _m_curb:
		mode = MODE_CURB
	elif mode_in == _m_local:
		mode = MODE_LOCAL
	var is_band := kind == _k_band or kind == _k_corner
	var centroid := _bbox(poly).get_center()
	var tint := _tint(String(piece.get("tint_key", "")), centroid)
	var col := Color(tint.r, tint.g, tint.b, 1.0 if is_band else 0.5)
	# road_faces liefert frame als Welt -> Plattenkoordinaten (dort: uv = frame * p). NICHT invertieren: Das drehte
	# die Eckplatten falsch herum, und die entarteten Rahmen der CURB-Stücke (die ihn gar nicht brauchen) meldeten
	# bei affine_inverse "det == 0".
	var frame_uv := Transform2D.IDENTITY
	var fv: Variant = piece.get("frame")
	if mode == MODE_LOCAL and fv is Transform2D:
		frame_uv = fv
	# Bordsteinabstand d und Lauflänge s je Punkt
	var ds := PackedFloat32Array()
	var ss := PackedFloat32Array()
	ds.resize(n)
	ss.resize(n)
	ss.fill(0.0)
	var run_len := 0.0
	var phase := 0.0
	var manholes := 0.0
	var run := -1
	if mode == MODE_CURB:
		var best := Vector3(-1.0, INF, 0.0)
		for p in poly:
			var hit := runs.nearest(p, 1.5)
			if hit.x >= 0.0 and hit.y < best.y:
				best = hit
		run = int(best.x)
		if run < 0:
			mode = MODE_WORLD   # kein Bordstein in Reichweite: wie eine Innenfläche behandeln
	if run >= 0:
		for i in n:
			var h := runs.project(run, poly[i], 8.0)
			ds[i] = h.x
			ss[i] = h.y
		run_len = runs.length(run)
		if runs.closed[run]:
			# Stück über der Naht einer geschlossenen Schleife: s entrollen, sonst läuft ein Dreieck über die ganze Länge
			var lo := INF
			var hi := -INF
			for v in ss:
				lo = minf(lo, v)
				hi = maxf(hi, v)
			if hi - lo > run_len * 0.5:
				for i in n:
					if ss[i] < run_len * 0.5:
						ss[i] += run_len
		phase = runs.phase[run]
		manholes = 1.0 if kind == _k_band else 0.0
	else:
		for i in n:
			var hit := runs.nearest(poly[i], 1.0)
			ds[i] = hit.y if hit.x >= 0.0 else 99.0
	var recs: Array[PackedFloat32Array] = []
	for i in n:
		var p := poly[i]
		var uvp := p
		if mode == MODE_CURB:
			uvp = Vector2(ds[i], ss[i])
		elif mode == MODE_LOCAL:
			uvp = frame_uv * p
		recs.append(PackedFloat32Array([p.x, p.y, uvp.x, uvp.y, ds[i], ss[i]]))
	var mode_ok := Vector2(float(mode), manholes)
	if idx.size() < 3 and not untangled:
		idx = _fallback_indices(poly)
	if _h.is_empty() and not untangled:   # aufgelöst: keine Deckfläche hier (sonst nur unbenutzte Punkte), idx ist leer
		var ids := PackedInt32Array()
		for r in recs:
			ids.append(_pv(s, r, run_len, phase, mode_ok, col))
		for t in range(0, idx.size() - 2, 3):
			s.tri(ids[idx[t]], ids[idx[t + 1]], ids[idx[t + 2]])
	else:
		for t in range(0, idx.size() - 2, 3):
			for part: Array in _drape([recs[idx[t]], recs[idx[t + 1]], recs[idx[t + 2]]]):
				var ids := PackedInt32Array()
				for r: PackedFloat32Array in part:
					ids.append(_pv(s, r, run_len, phase, mode_ok, col))
				for k in range(1, ids.size() - 1):
					s.tri(ids[0], ids[k], ids[k + 1])
	if top_only:
		return
	# Seitenflächen an den Außenkanten, Vorderseite nach außen
	var area := _signed_area(poly)
	var side_col := Color(tint.r, tint.g, tint.b, 0.0)
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		if int(edges.get(_ekey(a, b), 0)) != 1:
			continue
		var d := b - a
		if d.length_squared() < 1.0e-8:
			continue
		d = d.normalized()
		var out := Vector2(d.y, -d.x) if area > 0.0 else Vector2(-d.y, d.x)
		_edge_face(s, a, b, out, side_col)


func _edge_face(s: Surf, a: Vector2, b: Vector2, out: Vector2, col: Color) -> void:
	var ts := PackedFloat32Array([0.0, 1.0])
	if not _h.is_empty():
		for fam in 3:
			var fa := _fam2(a, fam)
			var fb := _fam2(b, fam)
			if absf(fb - fa) < 1.0e-6:
				continue
			var origin := -Terrain.HALF_EXTENT if fam < 2 else -2.0 * Terrain.HALF_EXTENT
			var lo := minf(fa, fb)
			var hi := maxf(fa, fb)
			for k in range(int(floor((lo - origin) / Terrain.CELL)) + 1, int(ceil((hi - origin) / Terrain.CELL))):
				var line := origin + k * Terrain.CELL
				if line > lo and line < hi:
					ts.append((line - fa) / (fb - fa))
		ts.sort()
	var n3 := Vector3(out.x, 0.0, out.y)
	var no_uv := Vector2.ZERO
	var mode_ok := Vector2(float(MODE_WORLD), 0.0)
	for i in ts.size() - 1:
		if ts[i + 1] - ts[i] < 1.0e-5:
			continue
		var p := a.lerp(b, ts[i])
		var q := a.lerp(b, ts[i + 1])
		var hp := FreeformGround.height_tri(_h, p.x, p.y)
		var hq := FreeformGround.height_tri(_h, q.x, q.y)
		var base := s.verts.size()
		for v: Vector3 in [Vector3(p.x, hp - EDGE_DROP, p.y), Vector3(p.x, hp + PAVING_LIFT, p.y),
				Vector3(q.x, hq - EDGE_DROP, q.y), Vector3(q.x, hq + PAVING_LIFT, q.y)]:
			s.verts.append(v)
			s.normals.append(n3)
			s.uv.append(no_uv)
			s.uv2.append(mode_ok)
			s.c0.append_array(PackedFloat32Array([99.0, 0.0, 0.0, 0.0]))
			s.colors.append(col)
		s.note(p.x, p.y)
		s.note(q.x, q.y)
		# unten p, oben p, unten q, oben q – Wicklung so, dass die Fläche nach außen zeigt (terrain_builder.slab)
		var probe := (s.verts[base + 1] - s.verts[base]).cross(s.verts[base + 2] - s.verts[base])
		if probe.dot(n3) < 0.0:
			s.index.append_array(PackedInt32Array([base, base + 1, base + 2, base + 2, base + 1, base + 3]))
		else:
			s.index.append_array(PackedInt32Array([base, base + 2, base + 1, base + 2, base + 3, base + 1]))


# ==============================================================================
#  PUNKTE, GELÄNDE, KACHELN
# ==============================================================================

func _av(s: Surf, r: PackedFloat32Array, k0: PackedFloat32Array, k1: PackedFloat32Array, lift: float) -> int:
	var x := r[0]
	var z := r[1]
	s.verts.append(Vector3(x, FreeformGround.height_tri(_h, x, z) + lift, z))
	s.normals.append(FreeformGround.normal_at(_h, x, z))
	s.uv.append(Vector2(r[2], r[3]))
	s.uv2.append(Vector2(r[4], r[5]))
	s.c0.append_array(k0)
	s.c1.append_array(k1)
	s.note(x, z)
	return s.verts.size() - 1


func _pv(s: Surf, r: PackedFloat32Array, run_len: float, phase: float, mode_ok: Vector2, col: Color) -> int:
	var x := r[0]
	var z := r[1]
	s.verts.append(Vector3(x, FreeformGround.height_tri(_h, x, z) + PAVING_LIFT, z))
	s.normals.append(FreeformGround.normal_at(_h, x, z))
	s.uv.append(Vector2(r[2], r[3]))
	s.uv2.append(mode_ok)
	s.c0.append_array(PackedFloat32Array([r[4], r[5], run_len, phase]))
	s.colors.append(col)
	s.note(x, z)
	return s.verts.size() - 1


## Asphalt-Dreieck: auf dem Gelände an Raster und Diagonale geschnitten, sonst direkt
func _a_tri(s: Surf, a: PackedFloat32Array, b: PackedFloat32Array, c: PackedFloat32Array, k0: PackedFloat32Array,
		k1: PackedFloat32Array, lift: float) -> void:
	for part: Array in _drape([a, b, c]):
		var ids := PackedInt32Array()
		for r: PackedFloat32Array in part:
			ids.append(_av(s, r, k0, k1, lift))
		for k in range(1, ids.size() - 1):
			s.tri(ids[0], ids[k], ids[k + 1])


## Ein konvexes Polygon (Punkte = [x, z, Attribute...]) an allen Rasterlinien x, z und den Zelldiagonalen x + z
## schneiden: jedes Teil liegt danach in genau einem Geländedreieck. Attribute werden linear mitgeteilt.
func _drape(poly: Array) -> Array:
	if _h.is_empty():
		return [poly]
	var pieces: Array = [poly]
	for fam in 3:
		pieces = _split_family(pieces, fam)
	return pieces


static func _split_family(pieces: Array, fam: int) -> Array:
	var out: Array = []
	var origin := -Terrain.HALF_EXTENT if fam < 2 else -2.0 * Terrain.HALF_EXTENT
	for poly: Array in pieces:
		var lo := INF
		var hi := -INF
		for r: PackedFloat32Array in poly:
			var val := _fam(r, fam)
			lo = minf(lo, val)
			hi = maxf(hi, val)
		var rest: Array = poly
		for k in range(int(floor((lo - origin) / Terrain.CELL)) + 1, int(ceil((hi - origin) / Terrain.CELL))):
			var line := origin + k * Terrain.CELL
			if line <= lo + 1.0e-4 or line >= hi - 1.0e-4:
				continue
			var halves := _split(rest, fam, line)
			var below: Array = halves[0]
			if below.size() >= 3:
				out.append(below)
			rest = halves[1]
			if rest.size() < 3:
				break
		if rest.size() >= 3:
			out.append(rest)
	return out


## Sutherland-Hodgman an einer Linie: [darunter, darüber]; Punkte auf der Linie gehören zu beiden
static func _split(poly: Array, fam: int, line: float) -> Array:
	var below: Array = []
	var above: Array = []
	var n := poly.size()
	for i in n:
		var p: PackedFloat32Array = poly[i]
		var q: PackedFloat32Array = poly[(i + 1) % n]
		var dp := _fam(p, fam) - line
		var dq := _fam(q, fam) - line
		if dp <= 0.0:
			below.append(p)
		if dp >= 0.0:
			above.append(p)
		if (dp < 0.0 and dq > 0.0) or (dp > 0.0 and dq < 0.0):
			var t := dp / (dp - dq)
			var m := p.duplicate()
			for k in m.size():
				m[k] = p[k] + (q[k] - p[k]) * t
			if fam == 0:
				m[0] = line   # exakt auf der Rasterlinie (kein Rundungsversatz zwischen Nachbarteilen)
			elif fam == 1:
				m[1] = line
			below.append(m)
			above.append(m)
	return [below, above]


static func _fam(r: PackedFloat32Array, fam: int) -> float:
	if fam == 0:
		return r[0]
	if fam == 1:
		return r[1]
	return r[0] + r[1]


static func _fam2(p: Vector2, fam: int) -> float:
	if fam == 0:
		return p.x
	if fam == 1:
		return p.y
	return p.x + p.y


func _resolve_heights() -> PackedFloat32Array:
	if not heights.is_empty():
		return FreeformGround.usable_heights(heights)
	if Terrain.active:
		return FreeformGround.usable_heights(Terrain.heights)
	return PackedFloat32Array()


static func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


static func _surf(surfs: Dictionary, key: Vector2i) -> Surf:
	if not surfs.has(key):
		surfs[key] = Surf.new()
	return surfs[key]


func _commit(asurfs: Dictionary, psurfs: Dictionary) -> void:
	var keys := {}
	for key: Variant in asurfs:
		keys[key] = true
	for key: Variant in psurfs:
		keys[key] = true
	for key: Vector2i in keys:
		var entry := {"asphalt": null, "paving": null}
		var bounds := Rect2()
		var has := false
		var a: Surf = asurfs.get(key)
		if a != null and a.index.size() >= 3:
			var mi := MeshInstance3D.new()
			mi.name = "RoadTile_%d_%d" % [key.x, key.y]
			mi.mesh = _asphalt_mesh(a)
			mi.material_override = _fmats.asphalt
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("keep_visible", true)
			# keine Mesh-LOD: die Vereinfachung legt Dreiecke quer über die Fahrbahn, die Markierungen aus den
			# Vertex-Attributen (Bordsteinabstand) laufen dann als weiße Schrägstriche über die Straße (ec11, Nutzer)
			mi.set_meta(&"keep_mesh", true)
			_streets.add_child(mi)
			entry["asphalt"] = mi
			bounds = a.bounds
			has = true
		var p: Surf = psurfs.get(key)
		if p != null and p.index.size() >= 3:
			entry["paving"] = _paving_body(key, p)
			bounds = bounds.merge(p.bounds) if has else p.bounds
			has = true
		if has:
			tiles[key] = entry
			_bounds[key] = bounds


func _asphalt_mesh(s: Surf) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s.verts
	arrays[Mesh.ARRAY_NORMAL] = s.normals
	arrays[Mesh.ARRAY_TEX_UV] = s.uv
	arrays[Mesh.ARRAY_TEX_UV2] = s.uv2
	arrays[Mesh.ARRAY_CUSTOM0] = s.c0
	arrays[Mesh.ARRAY_CUSTOM1] = s.c1
	arrays[Mesh.ARRAY_INDEX] = s.index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, ASPHALT_FORMAT)
	return mesh


func _paving_body(key: Vector2i, s: Surf) -> StaticBody3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s.verts
	arrays[Mesh.ARRAY_NORMAL] = s.normals
	arrays[Mesh.ARRAY_COLOR] = s.colors
	arrays[Mesh.ARRAY_TEX_UV] = s.uv
	arrays[Mesh.ARRAY_TEX_UV2] = s.uv2
	arrays[Mesh.ARRAY_CUSTOM0] = s.c0
	arrays[Mesh.ARRAY_INDEX] = s.index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, PAVING_FORMAT)
	var body := StaticBody3D.new()
	body.name = "PavingTile_%d_%d" % [key.x, key.y]
	body.collision_layer = Config.LAYER_GROUND
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _fmats.paving
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("keep_visible", true)
	mi.set_meta(&"keep_mesh", true)   # wie der Asphalt: Pflastermuster hängt an Vertex-Attributen, keine Mesh-LOD
	body.add_child(mi)
	# EIN Trimesh je Kachel aus den eigenen Dreiecken (nicht create_trimesh_shape: das liest die GPU zurück). Die
	# Teilstücke bringen ihre Dreiecke schon mit (s.faces, in Index-Reihenfolge angehängt).
	var faces := s.faces
	if faces.size() != s.index.size():
		faces = PackedVector3Array()
		faces.resize(s.index.size())
		for i in s.index.size():
			faces[i] = s.verts[s.index[i]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = false
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_sidewalks.add_child(body)
	return body


## Kachel entfernen: remove_child + queue_free (nie free() – Renderer und Physik halten die Knoten noch)
func _drop_tile(key: Variant) -> void:
	var entry: Dictionary = tiles.get(key, {})
	for field: String in ["asphalt", "paving"]:
		var value: Variant = entry.get(field)
		if value == null or not is_instance_valid(value):
			continue
		var node := value as Node
		var p := node.get_parent()
		if p != null:
			p.remove_child(node)
		node.queue_free()
	tiles.erase(key)
	_bounds.erase(key)


# ==============================================================================
#  HILFEN
# ==============================================================================

func _read_face_constants() -> void:
	# road_faces.gd entsteht parallel (Paket B): Konstanten zur Laufzeit lesen statt preload – fehlt die Datei
	# oder ein Name, gelten die Vorgaben (Reihenfolge der Schnittstelle: BAND, CORNER, …; CURB, LOCAL, WORLD).
	if not ResourceLoader.exists(ROAD_FACES_PATH):
		return
	var script := load(ROAD_FACES_PATH) as Script
	if script == null:
		return
	var c := script.get_script_constant_map()
	_k_band = int(c.get("BAND", _k_band))
	_k_corner = int(c.get("CORNER", _k_corner))
	_m_curb = int(c.get("CURB", _m_curb))
	_m_local = int(c.get("LOCAL", _m_local))


func _tint(key: String, at: Vector2) -> Color:
	if key == "":
		key = Districts.at_position(Vector3(at.x, 0.0, at.y))
	if _tint_cache.has(key):
		return _tint_cache[key]
	var c: Color = Districts.info(key).get("pavement", DEFAULT_PAVEMENT)
	_tint_cache[key] = c
	return c


static func _mouth_pts(j: Dictionary, stroke: int, at_start: bool) -> PackedVector2Array:
	for m: Variant in _arr(j.get("mouths")):
		if not m is Dictionary:
			continue
		var md: Dictionary = m
		if int(md.get("stroke", -2)) == stroke and bool(md.get("at_start", false)) == at_start:
			return _v2(md.get("pts"))
	return PackedVector2Array()


## Mündungspunkte in der Reihenfolge des Bandes (Index 0 auf der −hw-Seite)
static func _oriented(pts: PackedVector2Array, row: PackedVector2Array) -> PackedVector2Array:
	if pts[0].distance_squared_to(row[0]) <= pts[4].distance_squared_to(row[0]):
		return pts
	return _reversed(pts)


static func _reversed(p: PackedVector2Array) -> PackedVector2Array:
	var out := p.duplicate()
	out.reverse()
	return out


static func _near_any(v: float, list: PackedFloat32Array, eps: float) -> bool:
	for x in list:
		if absf(v - x) < eps:
			return true
	return false


## Dreiecke eines Polygons mit Rückfällen: Triangulierung -> konvexe Zerlegung -> konvexe Hülle
static func _triangles(poly: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.size() >= 3:
		for t in range(0, idx.size() - 2, 3):
			out.append(PackedVector2Array([poly[idx[t]], poly[idx[t + 1]], poly[idx[t + 2]]]))
		return out
	var parts := Geometry2D.decompose_polygon_in_convex(poly)
	if parts.is_empty():
		var hull := Geometry2D.convex_hull(poly)
		if hull.size() > 3:
			hull.remove_at(hull.size() - 1)   # convex_hull wiederholt den ersten Punkt am Ende
			parts.append(hull)
	for part in parts:
		for t in range(1, part.size() - 1):
			out.append(PackedVector2Array([part[0], part[t], part[t + 1]]))
	return out


## Indizes einer konvexen Zerlegung (Rückfall, wenn triangulate_polygon an Rundungsstaub scheitert)
static func _fallback_indices(poly: PackedVector2Array) -> PackedInt32Array:
	var lookup := {}
	for i in poly.size():
		lookup[poly[i]] = i
	var out := PackedInt32Array()
	for part in Geometry2D.decompose_polygon_in_convex(poly):
		for t in range(1, part.size() - 1):
			if lookup.has(part[0]) and lookup.has(part[t]) and lookup.has(part[t + 1]):
				out.append_array(PackedInt32Array([lookup[part[0]], lookup[part[t]], lookup[part[t + 1]]]))
	return out


## Sich selbst kreuzendes Polygon in einfache Schleifen: jeden echten Kreuzungspunkt in beide Kanten einfügen und beim
## Ablaufen dort auf die andere Kante umsteigen. Behalten werden die Schleifen mit positiver Fläche (Umlauf wie das
## Stück), die verdrehten Lappen (negativ: Bogen-Überschuss, die Fahrbahn zwischen zwei gekreuzten Bordsteinen) fallen
## weg – wie Clippers Regel "positiv". Die Ecken des Stücks bleiben exakt (Kantenschlüssel der Seitenflächen).
## [] = keine echte Kreuzung (dann der alte Rückfall). Aufwand n² über die Kanten, nur im Rückfall.
static func _uncrossed(poly: PackedVector2Array) -> Array[PackedVector2Array]:
	const TOUCH2 := 1.0e-10   # (1e-5 m)²: Schnitt an einer Ecke ist eine Berührung, keine Kreuzung
	var out: Array[PackedVector2Array] = []
	var n := poly.size()
	if n < 4:
		return out
	var lo := PackedVector2Array()
	var hi := PackedVector2Array()
	lo.resize(n)
	hi.resize(n)
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		lo[i] = Vector2(minf(a.x, b.x), minf(a.y, b.y))
		hi[i] = Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	# 1. Kreuzungen je Kante: [Abstand² vom Kantenanfang, Punkt, Nummer]
	var on_edge: Array[Array] = []
	on_edge.resize(n)
	for i in n:
		on_edge[i] = []
	var count := 0
	for i in n:
		for j in range(i + 2, n):
			if (i == 0 and j == n - 1) or lo[j].x > hi[i].x or hi[j].x < lo[i].x or lo[j].y > hi[i].y or hi[j].y < lo[i].y:
				continue
			var a := poly[i]
			var b := poly[(i + 1) % n]
			var c := poly[j]
			var d := poly[(j + 1) % n]
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
			if not hit is Vector2:
				continue
			var x: Vector2 = hit
			if x.distance_squared_to(a) < TOUCH2 or x.distance_squared_to(b) < TOUCH2 \
					or x.distance_squared_to(c) < TOUCH2 or x.distance_squared_to(d) < TOUCH2:
				continue
			on_edge[i].append([a.distance_squared_to(x), x, count])
			on_edge[j].append([c.distance_squared_to(x), x, count])
			count += 1
	if count == 0:
		return out
	# 2. Ring mit eingefügten Kreuzungspunkten, je Kreuzung ihre beiden Plätze (Zwillinge)
	var ring := PackedVector2Array()
	var cross := PackedInt32Array()
	for i in n:
		ring.append(poly[i])
		cross.append(-1)
		var hits: Array = on_edge[i]
		hits.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		for h: Array in hits:
			ring.append(h[1])
			cross.append(int(h[2]))
	var m := ring.size()
	var twin := PackedInt32Array()
	twin.resize(m)
	twin.fill(-1)
	var first := PackedInt32Array()
	first.resize(count)
	first.fill(-1)
	for k in m:
		var c := cross[k]
		if c < 0:
			continue
		if first[c] < 0:
			first[c] = k
		else:
			twin[k] = first[c]
			twin[first[c]] = k
	# 3. Ablaufen: Kante k -> k+1; liegt k+1 auf einer Kreuzung, geht es auf der Kante des Zwillings weiter. Jede Kante
	# hat genau einen Vorgänger, also schließt sich jede Schleife.
	var used := PackedByteArray()
	used.resize(m)
	used.fill(0)
	for start in m:
		if used[start] != 0:
			continue
		var loop := PackedVector2Array()
		var k := start
		while used[k] == 0:
			used[k] = 1
			loop.append(ring[k])
			var j := (k + 1) % m
			k = twin[j] if twin[j] >= 0 else j
		if loop.size() >= 3 and _signed_area(loop) > 1.0e-6:
			out.append(loop)
	return out


static func _ekey(a: Vector2, b: Vector2) -> Vector4i:
	var qa := Vector2i(roundi(a.x * 1000.0), roundi(a.y * 1000.0))
	var qb := Vector2i(roundi(b.x * 1000.0), roundi(b.y * 1000.0))
	if qb.x < qa.x or (qb.x == qa.x and qb.y < qa.y):
		var t := qa
		qa = qb
		qb = t
	return Vector4i(qa.x, qa.y, qb.x, qb.y)


static func _signed_area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		sum += a.x * b.y - b.x * a.y
	return sum * 0.5


static func _bbox(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


## Feld aus Objekt ODER Dictionary (RoadGeometry ist ein RefCounted, der Editor kann auch Dictionaries reichen)
static func _field(obj: Variant, name: String) -> Variant:
	if obj is Dictionary:
		return (obj as Dictionary).get(name)
	if obj is Object and is_instance_valid(obj):
		return (obj as Object).get(name)
	return null


func _strokes(geo: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st: Variant in _arr(_field(geo, "strokes")):
		if st is Dictionary:
			out.append(st)
	return out


static func _arr(v: Variant) -> Array:
	return v if v is Array else []


static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _v2(v: Variant) -> PackedVector2Array:
	return v if v is PackedVector2Array else PackedVector2Array()


static func _f32(v: Variant) -> PackedFloat32Array:
	if v is PackedFloat32Array:
		return v
	if v is PackedFloat64Array:
		return PackedFloat32Array(v)
	return PackedFloat32Array()


static func _vec2(v: Variant) -> Vector2:
	return v if v is Vector2 else Vector2.ZERO
