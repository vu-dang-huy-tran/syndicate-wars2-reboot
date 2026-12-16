extends RefCounted
## road_geometry.gd – FREIE KARTE, 2D-GEOMETRIE DES STRASSENNETZES. Aus dem gezeichneten Modell (CityModel: Knoten +
## Straßen) wird hier alles abgeleitet, was Netze, Pflaster, Gelände, Navigation, Raster und Verkehr brauchen – rein in
## (x, z), ohne einen einzigen Node. Wer baut, liest nur; niemand schreibt zurück.
##
##   STRICHE     Ketten von Straßen über Knoten vom Grad 2 mit gleichen Eigenschaften. Ein Strich hat EINE Bogenlänge
##               v – Strichelung, Laternenreihen und Gullideckel laufen über solche Knoten ohne Sprung.
##   KREUZUNGEN  Arme nach Winkel sortiert, Bordsteinlinien geschnitten und ausgerundet (Vorgabe 1,5 m: bei 90° liegt
##               die Mündung 4,5 m vom Knoten, nah an den 3 m der Rasterstadt), Mündungen mit 5 Punkten (genau die
##               Querpunkte des Fahrbahnbands – keine T-Risse), Rinnsteinketten, Innenpolygon samt Dreiecken.
##               Sackgassen (Grad 1) bekommen einen Wendehammer, Übergänge (Grad 2 mit anderen Maßen oder Knick) eine
##               Verjüngung bzw. einen Winkel.
##   ZEBRASTREIFEN an jedem Kreuzungsarm (nie an Sackgasse/Übergang), in langen Strecken (> 90 m) und auf jedem Ring
##               ohne Kreuzung – sonst wäre der umschlossene Block eine Insel.
##   LATERNEN    paarweise wie in der Rasterstadt (Mitte ± 15 m bei 30 m Abstand), neben dem 12-m-Gullideckelraster,
##               und weltweit mindestens 14 m auseinander: dichtes Zeichnen bringt nie mehr Licht je m² als heute.
##               Danach (place_walk_lamps, nach RoadFaces) Lücken entlang JEDER Bordsteinschleife – Kurven,
##               Wendehämmer, stumpfe Ecken – und ein lockeres Raster auf gepflasterten Plätzen.
##   GULLIS      4 je km, je Strich gewürfelt (eigener Würfel, nie der Stadtwürfel).
##   PRÜFLISTE   rot/gelb mit Text und Ort (Abstand, Winkel, Radius, Gehweg-Überlappung, Steigung, Kartenrand, Kreuzen).
##
## KONVENTIONEN (alle Freiform-Dateien):
##   - Punkte sind Vector2(x, z) in Weltmetern.
##   - rn(t) = Vector2(−t.y, t.x) ist die RECHTE Seite von t (Blick von oben, x rechts, z nach unten auf dem Bildschirm),
##     die linke ist (t.y, −t.x) – genau wie city_model.gd ("wer a->b fährt, hat walk.x links").
##   - "CCW" heißt: positive Schuhbandfläche in (x, z) (Geometry2D.is_polygon_clockwise() == false). Das Innere eines
##     solchen Polygons liegt auf der rn-Seite jeder Kante.
##   - Quer u > 0 = rechts von a->b. walk = Vector2(links, rechts), lanes = Vector2i(a->b, b->a) – je Strich auf seine
##     Richtung umgerechnet (erste Straße der Kette).
##   - Mündung: pts in Bandreihenfolge u = −hw, −hw+0,6, 0, hw−0,6, hw – exakt center[k] + normals[k]·u an der Ecke k
##     mit v[k] = mouth_v (die Ecke wird eingefügt). Wer ein Band baut, nimmt DIESE normals (Winkelhalbierende,
##     Länge 1) – dann sind Band und Mündung bitgleich.
##   - Junction-Polygon: CCW, Reihenfolge je Arm (nach Winkel sortiert): Mündung von der CW- zur CCW-Seite, dann die
##     Bordsteinkette zum nächsten Arm ohne ihre Endpunkte. curb_chains[i] läuft von Arm i (CCW-Ecke) zu Arm i+1
##     (CW-Ecke), Fahrbahn rechts (rn). gutter_chains[i] ist dieselbe Kette 0,6 m zur Fahrbahn hin, Punkt für Punkt.
##
## ZWISCHENSPEICHER: build(model, cache) übernimmt die abgetasteten Mittellinien unveränderter Straßen aus dem alten
## Stand (Schlüssel: Signatur der Straße + Lage ihrer Knoten). Kreuzungen, Laternen und Prüfliste sind billig und werden
## immer neu gerechnet. dirty_rect() nennt dem Editor das Rechteck, das nach einer Änderung neu gebaut werden muss.

const Terrain = preload("res://scripts/world/terrain.gd")

const JUNCTION := 0
const END := 1
const JOIN := 2

## Strich-Flags (Bits wie im Vertex-Vertrag der Fahrbahn: 1 cross_a, 2 cross_b, 4 one-way, 8 no markings)
const F_CROSS_A := 1
const F_CROSS_B := 2
const F_ONEWAY := 4
const F_NO_MARKS := 8
const F_CLOSED := 64

const GUTTER := 0.6                 # Rinnstein-Streifen entlang der Bordsteinketten
const MAX_SEG := 3.0                # längstes Segment der Mittellinie
const RASTER_CELL := 6.0            # Geländeraster (Terrain.CELL): Mittellinie bekommt Stützpunkte auf den Rasterlinien
const RASTER_ORIGIN := -498.0       # Terrain.HALF_EXTENT
const ARC_STEP := 0.10471975511965977   # 6° je Bogenstück
const SMOOTH_JOIN_DEG := 5.0        # Grad-2-Knoten mit mehr Knick werden eine Ecke (JOIN), kein Durchlauf
const ARM_PROBE := 2.0              # Armrichtung = Richtung zum Punkt 2 m entlang der Straße
const MIN_SETBACK := 1.0
const TAPER_PER_M := 3.0            # Verjüngung: 3 m Länge je Meter Breitenunterschied
const MITER_LIMIT := 3.0            # überstumpfe Ecke: Spitze bis 3·hw vom Knoten, sonst Rundung um den Knoten
const BULB_EXTRA := 3.0             # Wendehammer: Radius = halbe Breite + 3 m (STREET: 7,5 m; alte 6-m-Straße: 6 m)
const BULB_FILLET := 4.0            # Ausrundung vom geraden Bordstein in den Hammer
const CROSS_NEAR := 1.0             # Zebrastreifen: Mündung + 1 .. Mündung + 4 (wie heute hw+1 .. hw+4)
const CROSS_FAR := 4.0
const CROSS_OVER := 1.0             # Navigations-Viereck reicht 1 m in den Gehweg (Rand 1,0 m der Navigation)
const MIDBLOCK_EVERY := 90.0
const MIDBLOCK_HALF := 1.5          # Mittel-Zebrastreifen: v_c ± 1,5 m
const LAMP_CURB := 0.4              # Laterne 0,4 m hinter der Bordsteinkante
const LAMP_MARGIN := 1.5
const LAMP_MIN_RUN := 6.0
const LAMP_MIN_SPACING := 14.0
const LAMP_MIN_WALK := 1.0
const LAMP_CROSS_CLEAR := 2.5
const LAMP_DOOR_CLEAR := 1.5
const LAMP_CORNER_MAX := 2.1        # Eckleuchten nur an Ecken bis ~120°
## LATERNEN ÜBERALL, WO WEGE SIND (place_walk_lamps, Nutzerwunsch 2026-09-30) – Maße siehe dort
const LAMP_FILL_SLACK := 1.25       # Bordsteinlauf: Lücken über 1,25 x Abstand (37,5 m bei 30) werden aufgefüllt
const LAMP_DARK := 0.55             # ... und solche, in deren Mitte der Gehweg weiter als 0,55 x Abstand (16,5 m) liegt
const LAMP_DARK_SAME := 0.4         # Rest-Dunkelheit (_fill_dark_spots): Mindestabstand 0,4 x Abstand (12 m bei 30)
const LAMP_FILL_SAME := 0.45        # neue Laterne: mind. 0,45 x Abstand zu jeder Laterne derselben Bordsteinschleife
const LAMP_FILL_OTHER := 6.0        # ... und 6 m zu Laternen anderer Schleifen (Gegenüber über 9 m Fahrbahn: 9,8 m)
const LAMP_PROJECT := 1.2           # so nah am Bordstein zählt eine Laterne zu dessen Schleife
const LAMP_HOUSE_CLEAR := 0.5       # Gehweg-Laternen: Abstand zu Hauswänden
const LAMP_SHIFTS := [0.0, 1.5, -1.5, 3.0, -3.0, 4.5, -4.5]   # Ausweichen vor Tür/Zebrastreifen/Haus entlang des Laufs
const AREA_STEP := 0.8              # Platzraster: Gitterweite 0,8 x Abstand (24 m bei 30), jede zweite Reihe versetzt
const AREA_SAMPLE := 3.0            # Proben der Platzflächen (m) – dunkel ist, was weiter als der halbe Abstand liegt
const AREA_MIN_GAIN := 8            # eine Platzlaterne muss mind. so viele dunkle Proben erhellen (72 m²)
const AREA_HOUSE_CLEAR := 2.0       # Platzlaternen: Abstand zu Hauswänden, Türen, Bordsteinen
const AREA_DOOR_CLEAR := 3.0
const AREA_CURB_CLEAR := 0.9
const AREA_MIN_LAMP := 0.45         # Platzlaternen: mind. 0,45 x Abstand zu jeder anderen Laterne
const WIDE_WALK := 6.0              # Gehwege ab dieser Breite zählen auch als Platzfläche
## Stückarten von road_faces.gd (BAND, CORNER, INTERIOR, APRON, PAD) – kein preload (road_faces lädt diese Datei)
const PIECE_BAND := 0
const PIECE_CORNER := 1
const PIECE_INTERIOR := 2
const PIECE_APRON := 3
const MANHOLE_STEP := 12.0          # Gullideckel alle 12 m ab Mitte des Bordsteinlaufs (paving_surface)
const MANHOLE_DODGE := 0.6
const VENTS_PER_KM := 4.0
const VENT_CLEAR := 6.0
const HASH_CELL := 16.0
const MAP_MARGIN := 3.0
const KAPPA_REACH := 1.5            # Krümmung = Richtungsänderung über ±1,5 m (unabhängig von der Punktdichte)
const MIN_SEG := 0.3                # kürzere Segmente neben einer Knickecke falten den inneren Bordstein
const RASTER_CLEAR := 0.5           # Rasterpunkte nie näher als 0,5 m an einer vorhandenen Ecke
const MOUTH_CLEAR := 0.3            # Ecken so nah an einer Mündung fallen weg (die Mündung ersetzt sie)
const NODE_GAP_RED := 29.5          # 17,5 m Mündungsabstand + 2 · (4,5 + 1,5), Knoten zu Knoten (6-m-Straßen: 26)
const SALT_DRESSING := 9859         # CityModel.SALT_DRESSING
const FLAG_NO_CROSSWALK := 2        # CityModel.FLAG_NO_CROSSWALK

## Vorgabe, falls das Modell keine PRESETS liefert (Abschrift von city_model.gd – seit 2026-10-21 9 m / 5,5 m)
const STREET := {"w": 9.0, "lanes": Vector2i(1, 1), "walk": Vector2(5.5, 5.5), "lamps": 30.0, "cross": true,
	"marks": true, "fillet": 1.5, "min_radius": 12.0, "red_radius": 7.5, "min_angle_red": 20.0,
	"min_angle_amber": 30.0, "mouth_gap_red": 17.5, "link_amber": 40.0, "grade_amber": 0.08, "grade_red": 0.12,
	"speed": 13.0}

## Die Geometrie der laufenden freien Karte (FreeformBuilder setzt sie, Session.reset/release_all leert sie)
static var active = null
## Prüfstand (geometry_fuzz.gd): jede Kreuzung voll auf Selbstschnitt prüfen, nicht nur die riskanten
static var full_checks := false

## {id, roads: PackedStringArray, road_rev: PackedByteArray (1 = Straße läuft gegen den Strich), road_v:
##  PackedFloat32Array (v am Anfang jeder Straße, zuletzt die Länge), center, v, kappa, normals, hw, w, lanes, walk,
##  seed, lamps, marks, preset, node_a, node_b, closed, length, trim: Vector2, mouth_v: Vector2, k_a, k_b (Ecken an den
##  Mündungen), cross: Vector2i (Zebrastreifen gebaut), midblock_v, flags, bbox: Rect2, clamped}
var strokes: Array[Dictionary] = []
## Knoten-id -> {kind, pos, arms, poly (CCW), curb_chains, gutter_chains, inner, tris, mouths: [{stroke, at_start,
##  pts (5)}], radius, complex, corners, fillet}
var junctions: Dictionary = {}
## Navigations-Vierecke der Zebrastreifen (CCW): quer ±(hw + 1) – reichen 1 m in beide Gehwege
var crosswalks: Array[PackedVector2Array] = []
## Dieselben Streifen nur über der Fahrbahn (±hw) – Flächenklasse CROSSWALK im Raster
var crosswalk_road: Array[PackedVector2Array] = []
## Je Streifen: {stroke, v0, v1, node ("" = Mitte der Strecke), road}
var crosswalk_info: Array[Dictionary] = []
## {p: Vector2, toward_road: Vector2, road: String, slot: int, stroke, v, side (+1 links / −1 rechts vom Strich wie
##  die Anker im Modell, 0 = Ecke), node, kind ("stroke" | "corner" | "fill" | "plaza")} – "fill"/"plaza" haben
##  stroke −1 und side 0, wenn sie nicht am geraden Bordstein eines Strichs stehen (Ecke, Wendehammer, Platz)
var lamps: Array[Dictionary] = []
## Nur die Laternen aus _build_lamps (Paare entlang der Striche + Kreuzungsecken). place_walk_lamps setzt lamps neu
## auf diese plus Lücken und Plätze; die Deckel-Phase der Bordsteine (road_mesher) liest nur diese – sie ändern sich
## nicht, wenn bloß ein Haus versetzt wird
var lamps_base: Array[Dictionary] = []
var vents := PackedVector2Array()
## {road_km, lane_km, curb_km, walk_km_side, paved_m2 (RoadFaces trägt ein), junctions, crosswalks, lamps}
var stats: Dictionary = {}
## {severity: "red"|"amber", kind, id, pos: Vector2, text}
var issues: Array[Dictionary] = []
## Ergebnis von RoadFaces.build (trägt es selbst hier ein – GroundIndex liest es von hier)
var faces: Dictionary = {}
var road_stroke: Dictionary = {}    # Straßen-id -> Strich-Index
var node_pos: Dictionary = {}       # Knoten-id -> Vector2 (auch Durchgangsknoten)
var map_half := 495.0
var model_revision := -1
## Prüfliste noch nicht gerechnet (build mit defer_checks) – run_checks holt sie nach
var checks_pending := false

var _presets: Dictionary = {}
var _no_cross_bit := FLAG_NO_CROSSWALK
var _seg_a := PackedVector2Array()
var _seg_b := PackedVector2Array()
var _seg_stroke := PackedInt32Array()
var _seg_k := PackedInt32Array()
var _hash: Dictionary = {}          # Vector2i (16-m-Zelle) -> Array[int] Segmente
var _line_cache: Dictionary = {}    # Schlüssel (Straßen-Signatur + Knotenlage) -> PackedVector2Array
var _doors := PackedVector2Array()
# Arbeitsdaten von place_walk_lamps (nur während des Aufrufs gefüllt)
var _rings: Array = []              # je Bordsteinschleife {pts, cum, total, sp, sp_min, walk, road}
var _ring_hash: Dictionary = {}     # Vector2i (8-m-Zelle) -> Array[Vector2i(Schleife, Segment)]
var _lamp_grid: Dictionary = {}     # Vector2i (16-m-Zelle) -> Array[[Punkt, Schleife]]
var _l_houses: Array[Rect2] = []
var _l_house_hash: Dictionary = {}  # Vector2i (16-m-Zelle) -> Array[int] (Häuser samt AREA_HOUSE_CLEAR)
var _l_door_hash: Dictionary = {}   # Vector2i (16-m-Zelle) -> PackedVector2Array (Türpunkte samt AREA_DOOR_CLEAR)
var _l_cross_box: Array[Rect2] = [] # je Zebrastreifen sein Rahmen + LAMP_CROSS_CLEAR


## defer_checks: die Prüfliste (_validate_built, gemessen 6–8 ms von ~15 ms bei 14 Strichen) erst mit run_checks() –
## der Editor braucht sie nur für die Liste der Kartenprobleme, und die liest er am Ende seines gestaffelten Neubaus
static func build(model, cache = null, defer_checks := false):
	var geo = new()
	geo._build(model, cache, defer_checks)
	return geo


## Aufgeschobene Prüfliste nachholen (issues danach vollständig, in derselben Reihenfolge wie ohne Aufschub)
func run_checks() -> void:
	if checks_pending:
		checks_pending = false
		_validate_built()


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build(model, cache, defer_checks := false) -> void:
	_presets = presets_of(model)
	map_half = float(_mget(model, "map_size", 990.0)) * 0.5
	model_revision = int(_mget(model, "revision", -1))
	_no_cross_bit = int(_consts(model).get("FLAG_NO_CROSSWALK", FLAG_NO_CROSSWALK))
	var old_lines: Dictionary = {}
	if cache != null and cache is Object and "_line_cache" in cache:
		old_lines = cache._line_cache
	var node_src: Variant = _mget(model, "nodes", {})
	var road_src: Variant = _mget(model, "roads", {})
	var nodes := {}
	if node_src is Dictionary:
		for nid: Variant in _sorted_keys(node_src):
			var raw: Variant = node_src[nid]
			var d: Dictionary = raw if raw is Dictionary else {}
			var p := _v2(d.get("p", Vector2.ZERO), Vector2.ZERO)
			nodes[str(nid)] = {"p": p, "flags": d.get("flags", 0), "fillet": float(d.get("fillet", -1.0))}
			node_pos[str(nid)] = p
	var roads := {}
	var adj := {}
	if road_src is Dictionary:
		for rid_v: Variant in _sorted_keys(road_src):
			var rid := str(rid_v)
			var raw: Variant = road_src[rid_v]
			if not (raw is Dictionary):
				continue
			var r: Dictionary = raw
			var a := str(r.get("a", ""))
			var b := str(r.get("b", ""))
			if not nodes.has(a) or not nodes.has(b):
				continue   # verwaiste Straße: das Modell räumt sie weg
			var attrs := _road_attrs(model, rid, r)
			attrs["a"] = a
			attrs["b"] = b
			var line := _road_line(model, rid, r, attrs, nodes[a]["p"], nodes[b]["p"], old_lines)
			if line.size() < 2 or _length(line) < 0.5:
				continue
			attrs["line"] = line
			roads[rid] = attrs
			_adj_add(adj, a, rid, "a")
			_adj_add(adj, b, rid, "b")
	_doors = _door_points(model)
	var merged := _merged_nodes(adj, roads)
	_build_strokes(roads, adj, merged)
	_build_junctions(adj, merged, nodes)
	_apply_setbacks()
	for nid: String in _sorted_keys(junctions):
		_finish_junction(nid, junctions[nid])
	_assign_complexes()
	_build_hash()
	_build_crosswalks(nodes)
	_build_lamps()
	_build_vents()
	_build_stats()
	if defer_checks:
		checks_pending = true
	else:
		_validate_built()


## Straßen-Eigenschaften, auf Vorgaben ergänzt
func _road_attrs(model, rid: String, r: Dictionary) -> Dictionary:
	var preset_name := str(r.get("preset", "street"))
	var pr := preset(preset_name)
	var w := float(r.get("w", pr.get("w", STREET["w"])))
	var cross_def := Vector2i(1, 1) if bool(pr.get("cross", true)) else Vector2i.ZERO
	var sig := 0
	if model is Object and (model as Object).has_method("signature"):
		sig = int(model.signature("road", rid))
	if sig == 0:
		sig = hash(str(r))
	return {"id": rid, "preset": preset_name, "w": w, "hw": w * 0.5,
		"lanes": _v2i(r.get("lanes", null), pr.get("lanes", Vector2i(1, 1))),
		"walk": _v2(r.get("walk", null), pr.get("walk", STREET["walk"])),
		"lamps": float(r.get("lamps", pr.get("lamps", 30.0))),
		"cross": _v2i(r.get("cross", null), cross_def),
		"marks": bool(r.get("marks", pr.get("marks", true))),
		"seed": int(r.get("seed", hash(rid) & 0x7fffffff)),
		"fillet": float(pr.get("fillet", 1.5)), "sig": sig}


## Mittellinie a..b: vom Modell (centerline), sonst eigene Abtastung. Zwischengespeichert je Signatur + Knotenlage.
func _road_line(model, rid: String, r: Dictionary, attrs: Dictionary, pa: Vector2, pb: Vector2,
		old_lines: Dictionary) -> PackedVector2Array:
	var key := hash([attrs["sig"], pa, pb])
	if old_lines.has(key):
		_line_cache[key] = old_lines[key]
		return old_lines[key]
	var line := PackedVector2Array()
	if model is Object and (model as Object).has_method("centerline"):
		var got: Variant = model.centerline(rid)
		if got is PackedVector2Array:
			line = got
		elif got is Array:
			for q: Variant in got:
				line.append(_v2(q, Vector2.ZERO))
	if line.size() < 2 or line[0].distance_to(pa) > 1.0 or line[line.size() - 1].distance_to(pb) > 1.0:
		var ctrl := PackedVector2Array([pa])
		var shape: Variant = r.get("pts", [])
		if shape is PackedVector2Array or shape is Array:
			for q: Variant in shape:
				ctrl.append(_v2(q, Vector2.ZERO))
		ctrl.append(pb)
		var sharp := PackedInt32Array()
		var raw_sharp: Variant = r.get("sharp", [])
		if raw_sharp is PackedInt32Array or raw_sharp is Array:
			for s: Variant in raw_sharp:
				sharp.append(int(s) + 1)   # sharp zählt in pts, ctrl beginnt mit a
		line = sample_curve(ctrl, sharp, float(preset(str(r.get("preset", "street"))).get("min_radius", 12.0)))
	line = line.duplicate()
	# Enden exakt auf die Knoten: die Kreuzungsrechnung setzt dort an
	line[0] = pa
	line[line.size() - 1] = pb
	line = densify(dedupe(line, 1e-3), MAX_SEG)
	_line_cache[key] = line
	return line


static func _adj_add(adj: Dictionary, nid: String, rid: String, end: String) -> void:
	if not adj.has(nid):
		adj[nid] = []
	(adj[nid] as Array).append([rid, end])


## Durchgangsknoten: Grad 2, gleiche Eigenschaften (in Fahrtrichtung gelesen) und praktisch ohne Knick
func _merged_nodes(adj: Dictionary, roads: Dictionary) -> Dictionary:
	var merged := {}
	for nid: String in adj:
		var list: Array = adj[nid]
		if list.size() != 2:
			continue
		var e1: Array = list[0]
		var e2: Array = list[1]
		if e1[0] == e2[0]:
			merged[nid] = true     # eine Straße mit beiden Enden hier: geschlossener Ring
			continue
		var r1: Dictionary = roads[e1[0]]
		var r2: Dictionary = roads[e2[0]]
		var f1: bool = e1[1] == "b"    # r1 endet hier, wenn vorwärts gelesen
		var f2: bool = e2[1] == "a"    # r2 beginnt hier, wenn vorwärts gelesen
		if not _same_attrs(r1, f1, r2, f2):
			continue
		var t1 := _arrive_dir(r1["line"], f1)
		var t2 := _leave_dir(r2["line"], f2)
		if rad_to_deg(absf(t1.angle_to(t2))) > SMOOTH_JOIN_DEG:
			continue
		merged[nid] = true
	return merged


static func _same_attrs(r1: Dictionary, f1: bool, r2: Dictionary, f2: bool) -> bool:
	if str(r1["preset"]) != str(r2["preset"]) or not is_equal_approx(float(r1["w"]), float(r2["w"])):
		return false
	if bool(r1["marks"]) != bool(r2["marks"]) or not is_equal_approx(float(r1["lamps"]), float(r2["lamps"])):
		return false
	var l1: Vector2i = r1["lanes"]
	var l2: Vector2i = r2["lanes"]
	var w1: Vector2 = r1["walk"]
	var w2: Vector2 = r2["walk"]
	if not f1:
		l1 = Vector2i(l1.y, l1.x)
		w1 = Vector2(w1.y, w1.x)
	if not f2:
		l2 = Vector2i(l2.y, l2.x)
		w2 = Vector2(w2.y, w2.x)
	return l1 == l2 and w1.is_equal_approx(w2)


static func _arrive_dir(line: PackedVector2Array, forward: bool) -> Vector2:
	var total := _length(line)
	var probe := minf(ARM_PROBE, total * 0.25)
	if forward:
		return (line[line.size() - 1] - _point_on(line, total - probe)).normalized()
	return (line[0] - _point_on(line, probe)).normalized()


static func _leave_dir(line: PackedVector2Array, forward: bool) -> Vector2:
	var total := _length(line)
	var probe := minf(ARM_PROBE, total * 0.25)
	if forward:
		return (_point_on(line, probe) - line[0]).normalized()
	return (_point_on(line, total - probe) - line[line.size() - 1]).normalized()


## Ketten aus Straßen über Durchgangsknoten. Richtung = die der kleinsten Straßen-id der Kette (feste Reihenfolge).
func _build_strokes(roads: Dictionary, adj: Dictionary, merged: Dictionary) -> void:
	var visited := {}
	for rid: String in _sorted_keys(roads):
		if visited.has(rid):
			continue
		var found := _chain_from(rid, roads, adj, merged)
		var chain: Array = found["chain"]
		var closed: bool = found["closed"]
		var center := PackedVector2Array()
		var road_v := PackedFloat32Array()
		var rev := PackedByteArray()
		var ids := PackedStringArray()
		var acc := 0.0
		for e: Array in chain:
			var rd: Dictionary = roads[e[0]]
			visited[e[0]] = true
			var line: PackedVector2Array = rd["line"]
			if not e[1]:
				line = _reversed(line)
			road_v.append(acc)
			ids.append(e[0])
			rev.append(0 if e[1] else 1)
			for k in line.size():
				if k == 0 and not center.is_empty():
					continue
				if not center.is_empty():
					acc += center[center.size() - 1].distance_to(line[k])
				center.append(line[k])
		road_v.append(acc)
		center = _with_raster_points(_thin(center, MIN_SEG, closed))
		center = _unfold(center, float(roads[ids[0]]["hw"]), closed)
		var first: Dictionary = roads[ids[0]]
		var first_fwd := rev[0] == 0
		var last: Dictionary = roads[ids[ids.size() - 1]]
		var last_fwd := rev[rev.size() - 1] == 0
		var lanes: Vector2i = first["lanes"]
		var walk: Vector2 = first["walk"]
		if not first_fwd:
			lanes = Vector2i(lanes.y, lanes.x)
			walk = Vector2(walk.y, walk.x)
		var fcross: Vector2i = first["cross"]
		var lcross: Vector2i = last["cross"]
		var cross_a := fcross.x if first_fwd else fcross.y
		var cross_b := lcross.y if last_fwd else lcross.x
		var fr := _frame_arrays(center, closed)
		var total: float = (fr[0] as PackedFloat32Array)[center.size() - 1]
		# road_v auf die Bogenlänge nach dem Einfügen der Rasterpunkte umrechnen (gleiche Punkte, gleiche Längen)
		var s := {
			"id": strokes.size(), "roads": ids, "road_rev": rev, "road_v": road_v,
			"center": center, "v": fr[0], "kappa": fr[1], "normals": fr[2],
			"hw": float(first["hw"]), "w": float(first["w"]), "lanes": lanes, "walk": walk,
			"seed": int(first["seed"]), "lamps": float(first["lamps"]), "marks": bool(first["marks"]),
			"preset": str(first["preset"]), "fillet": float(first["fillet"]),
			"node_a": str(first["a"] if first_fwd else first["b"]),
			"node_b": str(last["b"] if last_fwd else last["a"]),
			"closed": closed, "length": total, "trim": Vector2.ZERO, "mouth_v": Vector2(0.0, total),
			"k_a": 0, "k_b": center.size() - 1, "cross": Vector2i.ZERO, "cross_auto": Vector2i(cross_a, cross_b),
			"midblock_v": PackedFloat32Array(), "flags": 0, "bbox": _bbox(center), "clamped": false,
		}
		for id in ids:
			road_stroke[id] = s["id"]
		strokes.append(s)


func _chain_from(rid: String, roads: Dictionary, adj: Dictionary, merged: Dictionary) -> Dictionary:
	var r := rid
	var f := true
	var closed := false
	var guard := 0
	# rückwärts bis zu einem Knoten, der kein Durchgangsknoten ist
	while guard < 200000:
		guard += 1
		var rd: Dictionary = roads[r]
		var start: String = rd["a"] if f else rd["b"]
		if not merged.has(start):
			break
		var other := _other_entry(adj[start], r, "a" if f else "b")
		if other.is_empty():
			break
		if other[0] == rid:
			closed = true
			break
		r = other[0]
		f = other[1] == "b"
	if closed:
		r = rid
		f = true
	var chain: Array = []
	var start_r := r
	while guard < 400000:
		guard += 1
		chain.append([r, f])
		var rd: Dictionary = roads[r]
		var end_n: String = rd["b"] if f else rd["a"]
		if not merged.has(end_n):
			break
		var other := _other_entry(adj[end_n], r, "b" if f else "a")
		if other.is_empty():
			break
		if other[0] == start_r:
			closed = true
			break
		if chain.size() > roads.size():
			break
		r = other[0]
		f = other[1] == "a"
	return {"chain": chain, "closed": closed}


static func _other_entry(list: Array, rid: String, end: String) -> Array:
	for e: Array in list:
		if not (e[0] == rid and e[1] == end):
			return e
	return []


## Stützpunkte auf den 6-m-Rasterlinien einfügen (Gelände: Netz = Kollider = Abfrage). Immer, auch flach – dann hängt
## die Geometrie nicht davon ab, ob die Karte Gelände hat.
static func _with_raster_points(c: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	if c.size() < 2:
		return c
	out.append(c[0])
	for i in c.size() - 1:
		var a := c[i]
		var b := c[i + 1]
		var ts: Array[float] = []
		for axis in 2:
			var a0 := a.x if axis == 0 else a.y
			var b0 := b.x if axis == 0 else b.y
			if absf(b0 - a0) < 1e-6:
				continue
			var lo := minf(a0, b0)
			var hi := maxf(a0, b0)
			var k0 := ceili((lo - RASTER_ORIGIN) / RASTER_CELL)
			var k1 := floori((hi - RASTER_ORIGIN) / RASTER_CELL)
			for k in range(k0, k1 + 1):
				var t := (RASTER_ORIGIN + k * RASTER_CELL - a0) / (b0 - a0)
				ts.append(t)
		ts.sort()
		# nie näher als 0,5 m an einen vorhandenen Punkt: ein kurzes Stück neben einer Knickecke faltet den inneren
		# Bordstein (die Enden bleiben exakt auf den Knoten)
		var seg := a.distance_to(b)
		var last_t := 0.0
		for t in ts:
			if (t - last_t) * seg > RASTER_CLEAR and (1.0 - t) * seg > RASTER_CLEAR:
				out.append(a.lerp(b, t))
				last_t = t
		out.append(b)
	return dedupe(out, 1e-3)


## v (Bogenlänge), kappa (Krümmung über ±1,5 m, > 0 = Bogen nach rechts/rn) und normals (Winkelhalbierende, Länge 1)
static func _frame_arrays(c: PackedVector2Array, closed: bool) -> Array:
	var n := c.size()
	var v := PackedFloat32Array()
	v.resize(n)
	var acc := 0.0
	for i in n:
		if i > 0:
			acc += c[i - 1].distance_to(c[i])
		v[i] = acc
	var dirs := PackedVector2Array()
	dirs.resize(maxi(n - 1, 1))
	for i in n - 1:
		dirs[i] = (c[i + 1] - c[i]).normalized()
	if n < 2:
		dirs[0] = Vector2.RIGHT
	var normals := PackedVector2Array()
	normals.resize(n)
	for i in n:
		var t0: Vector2
		var t1: Vector2
		if n < 2:
			t0 = dirs[0]
			t1 = dirs[0]
		elif i == 0:
			t1 = dirs[0]
			t0 = dirs[n - 2] if closed else dirs[0]
		elif i == n - 1:
			t0 = dirs[n - 2]
			t1 = dirs[0] if closed else dirs[n - 2]
		else:
			t0 = dirs[i - 1]
			t1 = dirs[i]
		var nn := _rn(t0) + _rn(t1)
		normals[i] = nn.normalized() if nn.length_squared() > 1e-8 else _rn(t1)
	var kappa := PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var lo := v[i] - KAPPA_REACH
		var hi := v[i] + KAPPA_REACH
		if not closed:
			lo = maxf(lo, 0.0)
			hi = minf(hi, acc)
		var span := hi - lo
		if span < 1e-3 or n < 3:
			kappa[i] = 0.0
			continue
		var ta := _dir_at(dirs, v, lo, acc, closed)
		var tb := _dir_at(dirs, v, hi, acc, closed)
		kappa[i] = ta.angle_to(tb) / span
	return [v, kappa, normals]


static func _dir_at(dirs: PackedVector2Array, v: PackedFloat32Array, x: float, total: float, closed: bool) -> Vector2:
	if closed and total > 0.0:
		x = fposmod(x, total)
	var k := clampi(v.bsearch(x, true) - 1, 0, dirs.size() - 1)
	return dirs[k]


# ==============================================================================
#  KREUZUNGEN
# ==============================================================================

func _build_junctions(adj: Dictionary, merged: Dictionary, nodes: Dictionary) -> void:
	var arms_at := {}
	for s: Dictionary in strokes:
		if bool(s["closed"]):
			continue
		for at_start: bool in [true, false]:
			var nid: String = s["node_a"] if at_start else s["node_b"]
			if merged.has(nid):
				continue
			if not arms_at.has(nid):
				arms_at[nid] = []
			var arm := _arm(s, at_start)
			(arms_at[nid] as Array).append(arm)
			s["arm_a" if at_start else "arm_b"] = arm
	for nid: String in _sorted_keys(arms_at):
		var arms: Array = arms_at[nid]
		arms.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			if not is_equal_approx(float(x["angle"]), float(y["angle"])):
				return float(x["angle"]) < float(y["angle"])
			if int(x["stroke"]) != int(y["stroke"]):
				return int(x["stroke"]) < int(y["stroke"])
			return bool(x["at_start"]) and not bool(y["at_start"]))
		var kind := JUNCTION if arms.size() >= 3 else (END if arms.size() == 1 else JOIN)
		var node: Dictionary = nodes.get(nid, {})
		var fil := float(node.get("fillet", -1.0))
		if fil < 0.0:
			fil = 0.0
			for arm: Dictionary in arms:
				fil = maxf(fil, float(strokes[int(arm["stroke"])]["fillet"]))
		var pos: Vector2 = node.get("p", Vector2.ZERO)
		var j := {"kind": kind, "pos": pos, "arms": arms, "fillet": fil, "corners": [], "poly": PackedVector2Array(),
			"curb_chains": [], "gutter_chains": [], "inner": PackedVector2Array(), "tris": PackedInt32Array(),
			"mouths": [], "radius": 0.0, "complex": -1, "node": nid, "flags": node.get("flags", 0)}
		if kind == END:
			var arm: Dictionary = arms[0]
			var bulb := _bulb(pos, arm)
			j["corners"] = [bulb]
			arm["setback"] = maxf(float(bulb["need_i"]), MIN_SETBACK)
		else:
			var n := arms.size()
			var corners: Array = []
			for i in n:
				corners.append(_corner(pos, arms[i], arms[(i + 1) % n], fil))
			j["corners"] = corners
			for i in n:
				var arm: Dictionary = arms[i]
				var before: Dictionary = corners[(i - 1 + n) % n]
				var after: Dictionary = corners[i]
				var need := maxf(float(before["need_j"]), float(after["need_i"]))
				if kind == JOIN:
					var other: Dictionary = arms[(i + 1) % n]
					need = maxf(need, TAPER_PER_M * absf(float(arm["hw"]) - float(other["hw"])))
				arm["setback"] = maxf(need, MIN_SETBACK)
		junctions[nid] = j


func _arm(s: Dictionary, at_start: bool) -> Dictionary:
	var total: float = s["length"]
	var probe := minf(ARM_PROBE, total * 0.25)
	var center: PackedVector2Array = s["center"]
	var p0: Vector2 = center[0] if at_start else center[center.size() - 1]
	var q := stroke_point(s, probe if at_start else total - probe)
	var d := (q - p0).normalized()
	if d.length_squared() < 0.5:
		d = Vector2.RIGHT
	var walk: Vector2 = s["walk"]
	var ids: PackedStringArray = s["roads"]
	var rev: PackedByteArray = s["road_rev"]
	var road: String = ids[0] if at_start else ids[ids.size() - 1]
	var cross_auto: Vector2i = s["cross_auto"]
	return {"stroke": int(s["id"]), "at_start": at_start, "dir": d, "angle": atan2(d.y, d.x), "hw": float(s["hw"]),
		"walk_ccw": walk.y if at_start else walk.x, "walk_cw": walk.x if at_start else walk.y,
		"road": road, "road_rev": int(rev[0] if at_start else rev[rev.size() - 1]),
		"cross_auto": cross_auto.x if at_start else cross_auto.y, "setback": 0.0, "mouth": PackedVector2Array(),
		"k": 0}


## Ecke zwischen Arm i (seine CCW-Seite) und Arm j (seine CW-Seite). need_i/need_j = nötiger Rückversatz der Arme.
## pts = Punkte der Bordsteinkette zwischen den Mündungen (in Kettenrichtung i -> j).
static func _corner(pos: Vector2, ai: Dictionary, aj: Dictionary, fillet: float) -> Dictionary:
	var di: Vector2 = ai["dir"]
	var dj: Vector2 = aj["dir"]
	var hwi: float = ai["hw"]
	var hwj: float = aj["hw"]
	var ni := _rn(di)
	var nj := Vector2(dj.y, -dj.x)
	var pi0 := pos + ni * hwi
	var pj0 := pos + nj * hwj
	var delta := wrapf(float(aj["angle"]) - float(ai["angle"]), 0.0, TAU)
	var out := {"type": "straight", "pts": PackedVector2Array(), "need_i": 0.0, "need_j": 0.0, "delta": delta,
		"center": pos, "r": 0.0, "mid": (pi0 + pj0) * 0.5, "into": Vector2.ZERO}
	var cr := di.cross(dj)
	if absf(cr) < 1e-4:
		if di.dot(dj) < 0.0:
			return out   # gegenüberliegende Arme: gerader Bordstein (bei anderer Breite eine Verjüngung)
		return _round_corner(out, pos, ni, nj, hwi, hwj)   # entartet: gleiche Richtung
	var w := pj0 - pi0
	var t := w.cross(dj) / cr
	var s := w.cross(di) / cr
	var c := pi0 + di * t
	if delta < PI:
		var alpha := maxf(delta, 0.05)
		if fillet <= 0.01:
			out["type"] = "square"
			out["pts"] = PackedVector2Array([c])
			out["need_i"] = maxf(t, 0.0)
			out["need_j"] = maxf(s, 0.0)
			out["mid"] = c
			out["into"] = (di + dj).normalized()
			return out
		var tan_d := fillet / tan(alpha * 0.5)
		var ti := c + di * tan_d
		var tj := c + dj * tan_d
		var bis := (di + dj).normalized()
		var o := c + bis * (fillet / sin(alpha * 0.5))
		var arc := PackedVector2Array([ti])
		var a0 := (ti - o).angle()
		var sweep := wrapf((tj - o).angle() - a0, -PI, PI)
		_arc_to(arc, o, fillet, a0, sweep, tj)
		var mid := o + Vector2.from_angle(a0 + sweep * 0.5) * fillet
		out["type"] = "fillet"
		out["pts"] = arc
		out["need_i"] = t + tan_d
		out["need_j"] = s + tan_d
		out["center"] = o
		out["r"] = fillet
		out["mid"] = mid
		out["into"] = (o - mid).normalized()
		return out
	if c.distance_to(pos) <= MITER_LIMIT * maxf(hwi, hwj):
		out["type"] = "miter"
		out["pts"] = PackedVector2Array([c])
		out["need_i"] = maxf(t, 0.0)
		out["need_j"] = maxf(s, 0.0)
		out["mid"] = c
		return out
	return _round_corner(out, pos, ni, nj, hwi, hwj)


## Überstumpfe Ecke ohne brauchbare Spitze: Bogen um den Knoten (Außenseite einer Kehre)
static func _round_corner(out: Dictionary, pos: Vector2, ni: Vector2, nj: Vector2, hwi: float, hwj: float) -> Dictionary:
	var r := maxf(hwi, hwj)
	var a0 := ni.angle()
	var sweep := wrapf(nj.angle() - a0, 0.0, TAU)
	if sweep < 1e-3:
		sweep = TAU
	var pts := PackedVector2Array([pos + ni * hwi])
	_arc_to(pts, pos, r, a0, sweep, pos + nj * hwj)
	out["type"] = "round"
	out["pts"] = pts
	out["need_i"] = 0.0
	out["need_j"] = 0.0
	out["mid"] = pos + Vector2.from_angle(a0 + sweep * 0.5) * r
	return out


## Wendehammer: Kreis (hw + 3) um den Knoten, mit Ausrundungen aus dem geraden Bordstein. pts von der CCW-Seite um
## den Hammer zur CW-Seite.
static func _bulb(pos: Vector2, arm: Dictionary) -> Dictionary:
	var d: Vector2 = arm["dir"]
	var hw: float = arm["hw"]
	var n := _rn(d)
	var rb := hw + BULB_EXTRA
	var rf := BULB_FILLET
	var xf := sqrt(maxf((rb + rf) * (rb + rf) - (hw + rf) * (hw + rf), 0.0))
	var f_p := pos + d * xf + n * (hw + rf)
	var t1_p := pos + d * xf + n * hw
	var t2_p := pos + (f_p - pos).normalized() * rb
	var f_m := pos + d * xf - n * (hw + rf)
	var t1_m := pos + d * xf - n * hw
	var t2_m := pos + (f_m - pos).normalized() * rb
	var pts := PackedVector2Array([t1_p])
	var a0 := (t1_p - f_p).angle()
	_arc_to(pts, f_p, rf, a0, wrapf((t2_p - f_p).angle() - a0, -PI, PI), t2_p)
	a0 = (t2_p - pos).angle()
	_arc_to(pts, pos, rb, a0, wrapf((t2_m - pos).angle() - a0, 0.0, TAU), t2_m)
	a0 = (t2_m - f_m).angle()
	_arc_to(pts, f_m, rf, a0, wrapf((t1_m - f_m).angle() - a0, -PI, PI), t1_m)
	return {"type": "bulb", "pts": pts, "need_i": xf + 0.25, "need_j": 0.0, "delta": TAU, "center": pos, "r": rb,
		"mid": pos - d * rb, "into": Vector2.ZERO}


## Bogen um center (Radius r) ab Winkel a0 um sweep: hängt die Zwischenpunkte und zuletzt GENAU end an
static func _arc_to(out: PackedVector2Array, center: Vector2, r: float, a0: float, sweep: float, end: Vector2) -> void:
	var steps := maxi(1, ceili(absf(sweep) / ARC_STEP))
	for k in range(1, steps):
		out.append(center + Vector2.from_angle(a0 + sweep * float(k) / steps) * r)
	out.append(end)


## Rückversätze auf die Striche übertragen (zu kurze Striche anteilig kürzen), Mündungsecken einfügen
func _apply_setbacks() -> void:
	for s: Dictionary in strokes:
		var total: float = s["length"]
		if bool(s["closed"]):
			s["k_a"] = 0
			s["k_b"] = (s["center"] as PackedVector2Array).size() - 1
			s["mouth_v"] = Vector2(0.0, total)
			continue
		var arm_a: Dictionary = s.get("arm_a", {})
		var arm_b: Dictionary = s.get("arm_b", {})
		var sa := float(arm_a.get("setback", 0.0))
		var sb := float(arm_b.get("setback", 0.0))
		var avail := maxf(total - 1.0, total * 0.5)
		if sa + sb > avail:
			var f := avail / (sa + sb)
			sa *= f
			sb *= f
			s["clamped"] = true
		if not arm_a.is_empty():
			arm_a["setback"] = sa
		if not arm_b.is_empty():
			arm_b["setback"] = sb
		var got := _insert_mouths(s["center"], s["v"], sa, total - sb)
		var center: PackedVector2Array = got[0]
		var fr := _frame_arrays(center, false)
		s["center"] = center
		s["v"] = fr[0]
		s["kappa"] = fr[1]
		s["normals"] = fr[2]
		var ka: int = got[1]
		var kb: int = got[2]
		var v: PackedFloat32Array = s["v"]
		total = v[v.size() - 1]           # weggefallene Ecken an Kurven kürzen um Bruchteile eines Millimeters
		s["length"] = total
		s["k_a"] = ka
		s["k_b"] = kb
		s["trim"] = Vector2(v[ka], total - v[kb])
		s["mouth_v"] = Vector2(v[ka], v[kb])
		if not arm_a.is_empty():
			arm_a["mouth"] = _mouth_pts(s, ka)
			arm_a["k"] = ka
		if not arm_b.is_empty():
			arm_b["mouth"] = _mouth_pts(s, kb)
			arm_b["k"] = kb


## Mündungsecken bei v = xa und v = xb (xa < xb) einsetzen. Vorhandene Ecken näher als MOUTH_CLEAR an einer Mündung
## fallen weg (außer den Enden) – sonst läge ein Mini-Segment neben der Mündung. Liefert [Linie, Index a, Index b].
static func _insert_mouths(c: PackedVector2Array, v: PackedFloat32Array, xa: float, xb: float) -> Array:
	var targets: Array[float] = [xa, xb]
	var idx: Array[int] = [0, c.size() - 1]
	var out := PackedVector2Array()
	var last := c.size() - 1
	var t := 0
	for k in c.size():
		while k > 0 and t < 2 and targets[t] < v[k] - 1e-3:
			var f := (targets[t] - v[k - 1]) / maxf(v[k] - v[k - 1], 1e-9)
			out.append(c[k - 1].lerp(c[k], clampf(f, 0.0, 1.0)))
			idx[t] = out.size() - 1
			t += 1
		if t < 2 and absf(targets[t] - v[k]) <= 1e-3:
			out.append(c[k])
			idx[t] = out.size() - 1
			t += 1
			if t < 2 and absf(targets[t] - v[k]) <= 1e-3:
				idx[t] = out.size() - 1
				t += 1
			continue
		if k != 0 and k != last and (absf(targets[0] - v[k]) < MOUTH_CLEAR or absf(targets[1] - v[k]) < MOUTH_CLEAR):
			continue
		out.append(c[k])
	return [out, idx[0], idx[1]]


## Ecken näher als min_seg an der vorigen fallen weg (Enden bleiben)
static func _thin(c: PackedVector2Array, min_seg: float, closed: bool) -> PackedVector2Array:
	var n := c.size()
	if n < 3:
		return c
	var out := PackedVector2Array([c[0]])
	for k in range(1, n - 1):
		if out[out.size() - 1].distance_to(c[k]) >= min_seg and c[k].distance_to(c[n - 1]) >= min_seg:
			out.append(c[k])
	out.append(c[n - 1])
	return out


## Fällt der Bordstein (±hw) an einer Ecke rückwärts – kurzes Segment neben starkem Knick –, wird die Ecke mit dem
## kürzeren Nachbarsegment entfernt, bis nichts mehr faltet (höchstens 64 Runden)
static func _unfold(c: PackedVector2Array, hw: float, closed: bool) -> PackedVector2Array:
	var out := c
	for round_i in 64:
		var n := out.size()
		if n < 4:
			return out
		var fr := _frame_arrays(out, closed)
		var nor: PackedVector2Array = fr[2]
		var bad := -1
		for k in n - 1:
			var d := out[k + 1] - out[k]
			for u: float in [hw, -hw]:
				if ((out[k + 1] + nor[k + 1] * u) - (out[k] + nor[k] * u)).dot(d) <= 0.0:
					bad = k
					break
			if bad >= 0:
				break
		if bad < 0:
			return out
		# die innere Ecke des kürzeren Segments entfernen (nie die Enden)
		var drop := bad + 1 if bad + 1 < n - 1 else bad
		if bad > 0 and bad + 1 < n - 1:
			var before := out[bad - 1].distance_to(out[bad])
			var after := out[bad + 1].distance_to(out[mini(bad + 2, n - 1)])
			drop = bad if before < after else bad + 1
		if drop <= 0 or drop >= n - 1:
			return out
		out = out.duplicate()
		out.remove_at(drop)
	return out


## Ecke bei v = x einfügen (liegt eine näher als 1 mm, wird sie genommen). Liefert ihren Index.
static func _insert_v(s: Dictionary, x: float) -> int:
	var v: PackedFloat32Array = s["v"]
	var c: PackedVector2Array = s["center"]
	var k := _locate(v, x)
	if absf(v[k] - x) < 1e-3:
		return k
	if absf(v[k + 1] - x) < 1e-3:
		return k + 1
	var f := (x - v[k]) / maxf(v[k + 1] - v[k], 1e-9)
	var p := c[k].lerp(c[k + 1], f)
	var t := (c[k + 1] - c[k]).normalized()
	var kap: PackedFloat32Array = s["kappa"]
	var nor: PackedVector2Array = s["normals"]
	c.insert(k + 1, p)
	v.insert(k + 1, x)
	kap.insert(k + 1, lerpf(kap[k], kap[k + 1], f))
	nor.insert(k + 1, _rn(t))
	s["center"] = c
	s["v"] = v
	s["kappa"] = kap
	s["normals"] = nor
	return k + 1


static func _index_of_v(s: Dictionary, x: float) -> int:
	var v: PackedFloat32Array = s["v"]
	var k := _locate(v, x)
	return k if absf(v[k] - x) <= absf(v[k + 1] - x) else k + 1


static func _mouth_pts(s: Dictionary, k: int) -> PackedVector2Array:
	var c: Vector2 = (s["center"] as PackedVector2Array)[k]
	var n: Vector2 = (s["normals"] as PackedVector2Array)[k]
	var hw: float = s["hw"]
	var out := PackedVector2Array()
	for u: float in [-hw, -hw + GUTTER, 0.0, hw - GUTTER, hw]:
		out.append(c + n * u)
	return out


static func _ccw_corner(arm: Dictionary) -> Vector2:
	var m: PackedVector2Array = arm["mouth"]
	return m[4] if bool(arm["at_start"]) else m[0]


static func _cw_corner(arm: Dictionary) -> Vector2:
	var m: PackedVector2Array = arm["mouth"]
	return m[0] if bool(arm["at_start"]) else m[4]


## Polygon, Bordstein- und Rinnsteinketten, Innenpolygon. Fällt die Rundung aus dem Rahmen (gekürzte Arme, spitze
## Winkel), werden die Ketten gerade Sehnen; bleibt das Polygon trotzdem kaputt, landet es rot in der Prüfliste.
func _finish_junction(nid: String, j: Dictionary) -> void:
	var arms: Array = j["arms"]
	var pos: Vector2 = j["pos"]
	var n := arms.size()
	var mouths: Array[Dictionary] = []
	for arm: Dictionary in arms:
		mouths.append({"stroke": int(arm["stroke"]), "at_start": bool(arm["at_start"]), "pts": arm["mouth"],
			"marks": bool(strokes[int(arm["stroke"])]["marks"]), "zebra": false})
	j["mouths"] = mouths
	var chains: Array[PackedVector2Array] = []
	for i in n:
		chains.append(_chain(j, i, false))
	var poly := _assemble(arms, chains)
	if not _poly_ok(j, poly):
		chains.clear()
		for i in n:
			chains.append(_chain(j, i, true))
		poly = _assemble(arms, chains)
		if is_simple_ccw(poly):
			issues.append(_issue("amber", "junction", nid, pos, "JUNCTION SIMPLIFIED (TOO TIGHT FOR ROUNDED CURBS)"))
		else:
			issues.append(_issue("red", "junction", nid, pos, "BROKEN JUNCTION: ROADS OVERLAP HERE"))
	j["poly"] = poly
	j["curb_chains"] = chains
	var gutters: Array[PackedVector2Array] = []
	for i in n:
		var g := _offset_chain(chains[i], GUTTER)
		if g.size() >= 2:
			var ai: Dictionary = arms[i]
			var aj: Dictionary = arms[(i + 1) % n]
			var mi: PackedVector2Array = ai["mouth"]
			var mj: PackedVector2Array = aj["mouth"]
			g[0] = mi[3] if bool(ai["at_start"]) else mi[1]
			g[g.size() - 1] = mj[1] if bool(aj["at_start"]) else mj[3]
		gutters.append(g)
	j["gutter_chains"] = gutters
	var inner := PackedVector2Array()
	for i in n:
		var arm: Dictionary = arms[i]
		var m: PackedVector2Array = arm["mouth"]
		if bool(arm["at_start"]):
			inner.append(m[1])
			inner.append(m[2])
			inner.append(m[3])
		else:
			inner.append(m[3])
			inner.append(m[2])
			inner.append(m[1])
		var g: PackedVector2Array = gutters[i]
		for k in range(1, g.size() - 1):
			inner.append(g[k])
	j["inner"] = inner
	j["tris"] = _triangulate_safe(inner, nid, pos)
	var radius := 0.0
	for p in poly:
		radius = maxf(radius, p.distance_to(pos))
	j["radius"] = radius


## Polygon brauchbar? Die volle Selbstschnitt-Prüfung (quadratisch) nur, wo die Bauart sie nicht schon garantiert:
## gekürzte Arme oder spitze Winkel. Sonst reicht die positive Fläche – bei 250 Kreuzungen spart das je Neubau
## einige Zehntelsekunden im Editor.
func _poly_ok(j: Dictionary, poly: PackedVector2Array) -> bool:
	if poly.size() < 3 or signed_area(poly) <= 1e-6:
		return false
	var arms: Array = j["arms"]
	var risky := false
	for i in arms.size():
		var arm: Dictionary = arms[i]
		if bool(strokes[int(arm["stroke"])]["clamped"]):
			risky = true
			break
		if arms.size() > 1:
			var nxt: Dictionary = arms[(i + 1) % arms.size()]
			if wrapf(float(nxt["angle"]) - float(arm["angle"]), 0.0, TAU) < deg_to_rad(25.0):
				risky = true
				break
	return is_simple_ccw(poly) if risky or full_checks else true


## Bordsteinkette von Arm i zu Arm i+1 (bzw. um den Wendehammer). straight = nur die Sehne.
## ZWEITER DURCHGANG: Die Rückversätze stammen aus den idealen Bordsteinlinien ab dem Knoten. Die Kette selbst wird an
## den TATSÄCHLICHEN Mündungen verankert (Linie durch die Mündungsecke, senkrecht zur Mündung) – ist ein Arm nicht
## ganz gerade, läge die Mündungsecke sonst ein paar Zentimeter neben der idealen Linie und die Kette machte dort
## einen Seitenschritt (verdrehter Rinnstein, Pflaster-Splitter). Bei geraden Armen ist beides dasselbe.
func _chain(j: Dictionary, i: int, straight: bool) -> PackedVector2Array:
	var arms: Array = j["arms"]
	var n := arms.size()
	var ai: Dictionary = arms[i]
	var aj: Dictionary = arms[(i + 1) % n]
	var start := _ccw_corner(ai)
	var stop := _cw_corner(aj)
	var chain := PackedVector2Array([start])
	var pts := PackedVector2Array()
	if int(j["kind"]) == END:
		var corner: Dictionary = (j["corners"] as Array)[0]
		if straight or float(ai["setback"]) + 1e-3 < float(corner["need_i"]):
			return _half_circle(ai, start, stop)
		pts = _bulb_at_mouth(ai)
	elif not straight:
		pts = _corner_at_mouths(ai, aj, float(j["fillet"]))
	for p in pts:
		if chain[chain.size() - 1].distance_to(p) > 0.01:
			chain.append(p)
	if chain.size() > 1 and chain[chain.size() - 1].distance_to(stop) <= 0.01:
		chain[chain.size() - 1] = stop
	else:
		chain.append(stop)
	return chain


## Richtung vom Knoten weg an der Mündung, genau senkrecht zur Mündungslinie
func _mouth_dir(arm: Dictionary) -> Vector2:
	var s: Dictionary = strokes[int(arm["stroke"])]
	var nk: Vector2 = (s["normals"] as PackedVector2Array)[int(arm["k"])]
	var t := Vector2(nk.y, -nk.x)          # rn(t) = nk
	return t if bool(arm["at_start"]) else -t


## Ecke zwischen den Bordsteinlinien durch die Mündungsecken (Arm i CCW, Arm j CW). Passt die Rundung nicht mehr ganz
## (Arm kürzer als nötig), wird ihr Radius verkleinert; überstumpfe Ecken bekommen ihre Spitze, wenn sie hinter
## beiden Mündungen liegt. Leere Liste = gerade Sehne.
func _corner_at_mouths(ai: Dictionary, aj: Dictionary, fillet: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var di := _mouth_dir(ai)
	var dj := _mouth_dir(aj)
	var pi0 := _ccw_corner(ai)
	var pj0 := _cw_corner(aj)
	var cr := di.cross(dj)
	if absf(cr) < 1e-4:
		return out
	var w := pj0 - pi0
	var t := w.cross(dj) / cr
	var s := w.cross(di) / cr
	if t > 0.01 or s > 0.01:
		return out   # Schnittpunkt vor einer Mündung: Sehne
	var c := pi0 + di * t
	var delta := wrapf(dj.angle() - di.angle(), 0.0, TAU)
	if delta >= PI:
		if c.distance_to((pi0 + pj0) * 0.5) > MITER_LIMIT * maxf(float(ai["hw"]), float(aj["hw"])) * 2.0:
			return out
		out.append(c)
		return out
	var alpha := maxf(delta, 0.05)
	var room := minf(-t, -s)
	var tan_d := fillet / tan(alpha * 0.5) if fillet > 0.01 else 0.0
	if tan_d > room:
		tan_d = maxf(room, 0.0)
	if tan_d <= 0.01:
		out.append(c)
		return out
	var r := tan_d * tan(alpha * 0.5)
	var ti := c + di * tan_d
	var tj := c + dj * tan_d
	var o := c + (di + dj).normalized() * (r / sin(alpha * 0.5))
	out.append(ti)
	var a0 := (ti - o).angle()
	_arc_to(out, o, r, a0, wrapf((tj - o).angle() - a0, -PI, PI), tj)
	return out


## Wendehammer an der tatsächlichen Mündung: Mitte = Mündungsmitte, um den Rückversatz zurück (entlang der Mündung)
func _bulb_at_mouth(arm: Dictionary) -> PackedVector2Array:
	var d := _mouth_dir(arm)
	var m: PackedVector2Array = arm["mouth"]
	var virtual := {"dir": d, "hw": arm["hw"]}
	var center := m[2] - d * float(arm["setback"])
	var bulb := _bulb(center, virtual)
	return bulb["pts"]


## Sackgasse ohne Platz für den Hammer: Halbkreis um die Mündungsmitte
static func _half_circle(arm: Dictionary, start: Vector2, stop: Vector2) -> PackedVector2Array:
	var m: PackedVector2Array = arm["mouth"]
	var tmp := PackedVector2Array([start])
	_arc_to(tmp, m[2], start.distance_to(m[2]), (start - m[2]).angle(), PI, stop)
	return tmp


static func _assemble(arms: Array, chains: Array[PackedVector2Array]) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i in arms.size():
		var arm: Dictionary = arms[i]
		var m: PackedVector2Array = arm["mouth"]
		if m.size() != 5:
			continue
		if bool(arm["at_start"]):
			for k in 5:
				poly.append(m[k])
		else:
			for k in 5:
				poly.append(m[4 - k])
		var ch: PackedVector2Array = chains[i]
		for k in range(1, ch.size() - 1):
			poly.append(ch[k])
	return poly


## Kette um dist zur rn-Seite versetzt (Gehrung an den Ecken, begrenzt)
static func _offset_chain(ch: PackedVector2Array, dist: float) -> PackedVector2Array:
	var n := ch.size()
	var out := PackedVector2Array()
	if n < 2:
		return ch.duplicate()
	for k in n:
		var tp := (ch[k] - ch[k - 1]).normalized() if k > 0 else (ch[1] - ch[0]).normalized()
		var tn := (ch[k + 1] - ch[k]).normalized() if k < n - 1 else tp
		if k == 0:
			tp = tn
		var nb := _rn(tp) + _rn(tn)
		if nb.length_squared() < 1e-8:
			nb = _rn(tn)
		nb = nb.normalized()
		var cos_half := maxf(nb.dot(_rn(tn)), 0.33)
		out.append(ch[k] + nb * (dist / cos_half))
	return out


## Dreiecke des Innenpolygons (Indizes in inner): Ohrenschneiden, sonst konvexe Zerlegung, sonst Hülle
func _triangulate_safe(inner: PackedVector2Array, nid: String, pos: Vector2) -> PackedInt32Array:
	if inner.size() < 3:
		return PackedInt32Array()
	var tris := Geometry2D.triangulate_polygon(inner)
	if not tris.is_empty():
		return _ccw_tris(inner, tris)
	var lookup := {}
	for k in inner.size():
		lookup[inner[k]] = k
	var out := PackedInt32Array()
	var ok := is_simple_ccw(inner)   # auf verdrehten Polygonen meldet die Engine sonst "Convex decomposing failed!"
	var parts: Array = Geometry2D.decompose_polygon_in_convex(inner) if ok else []
	for part: PackedVector2Array in parts:
		for k in range(1, part.size() - 1):
			if not (lookup.has(part[0]) and lookup.has(part[k]) and lookup.has(part[k + 1])):
				ok = false
				break
			out.append(lookup[part[0]])
			out.append(lookup[part[k]])
			out.append(lookup[part[k + 1]])
		if not ok:
			break
	if ok and not out.is_empty():
		return _ccw_tris(inner, out)
	out.clear()
	var hull := Geometry2D.convex_hull(inner)   # geschlossen: letzter Punkt = erster
	for k in range(1, hull.size() - 2):
		if lookup.has(hull[0]) and lookup.has(hull[k]) and lookup.has(hull[k + 1]):
			out.append(lookup[hull[0]])
			out.append(lookup[hull[k]])
			out.append(lookup[hull[k + 1]])
	# Dreiecke immer CCW wie das Polygon
	for k in range(0, out.size() - 2, 3):
		if (inner[out[k + 1]] - inner[out[k]]).cross(inner[out[k + 2]] - inner[out[k]]) < 0.0:
			var tmp := out[k + 1]
			out[k + 1] = out[k + 2]
			out[k + 2] = tmp
	issues.append(_issue("amber", "junction", nid, pos, "JUNCTION SURFACE SIMPLIFIED"))
	return out


## Dreiecke gleich orientiert wie das Polygon (CCW); flache (fast kollineare) fallen weg
static func _ccw_tris(pts: PackedVector2Array, tris: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in range(0, tris.size() - 2, 3):
		var a := tris[k]
		var b := tris[k + 1]
		var c := tris[k + 2]
		var cr := (pts[b] - pts[a]).cross(pts[c] - pts[a])
		if absf(cr) < 1e-8:
			continue
		out.append(a)
		if cr > 0.0:
			out.append(b)
			out.append(c)
		else:
			out.append(c)
			out.append(b)
	return out


## Kreuzungen, deren Scheiben (Radius + 2,6 m Anfahrt + 5 m) sich überlappen, teilen einen Sperrschlüssel
func _assign_complexes() -> void:
	var ids := _sorted_keys(junctions)
	var parent := {}
	var cells := {}
	var reach := 0.0
	for id: String in ids:
		parent[id] = id
		reach = maxf(reach, float(junctions[id]["radius"]) + 7.6)
	var size := maxf(2.0 * reach, 32.0)
	for a in ids.size():
		var p: Vector2 = junctions[ids[a]]["pos"]
		var cell := Vector2i(floori(p.x / size), floori(p.y / size))
		if not cells.has(cell):
			cells[cell] = []
		(cells[cell] as Array).append(a)
	for a in ids.size():
		var ja: Dictionary = junctions[ids[a]]
		var pa: Vector2 = ja["pos"]
		var ra := float(ja["radius"]) + 7.6
		var cell := Vector2i(floori(pa.x / size), floori(pa.y / size))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for b: int in cells.get(cell + Vector2i(dx, dz), []):
					if b <= a:
						continue
					var jb: Dictionary = junctions[ids[b]]
					if pa.distance_to(jb["pos"]) < ra + float(jb["radius"]) + 7.6:
						var x := _uf_find(parent, ids[a])
						var y := _uf_find(parent, ids[b])
						if x != y:
							parent[y] = x
	var number := {}
	for id: String in ids:
		var root := _uf_find(parent, id)
		if not number.has(root):
			number[root] = number.size()
		junctions[id]["complex"] = number[root]


static func _uf_find(parent: Dictionary, x: String) -> String:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


# ==============================================================================
#  SUCHRASTER, ZEBRASTREIFEN, LATERNEN, GULLIS
# ==============================================================================

func _build_hash() -> void:
	_hash.clear()
	_seg_a.clear()
	_seg_b.clear()
	_seg_stroke.clear()
	_seg_k.clear()
	for s: Dictionary in strokes:
		var c: PackedVector2Array = s["center"]
		for k in c.size() - 1:
			var idx := _seg_a.size()
			_seg_a.append(c[k])
			_seg_b.append(c[k + 1])
			_seg_stroke.append(int(s["id"]))
			_seg_k.append(k)
			for cell in _cells_of(Rect2(c[k], Vector2.ZERO).expand(c[k + 1])):
				if not _hash.has(cell):
					_hash[cell] = []
				(_hash[cell] as Array).append(idx)


static func _cells_of(r: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cx in range(floori(r.position.x / HASH_CELL), floori(r.end.x / HASH_CELL) + 1):
		for cz in range(floori(r.position.y / HASH_CELL), floori(r.end.y / HASH_CELL) + 1):
			out.append(Vector2i(cx, cz))
	return out


func _build_crosswalks(nodes: Dictionary) -> void:
	var zones := {}   # Strich -> Array von Vector2 (v0, v1)
	for nid: String in _sorted_keys(junctions):
		var j: Dictionary = junctions[nid]
		if int(j["kind"]) != JUNCTION:
			continue
		if _has_flag(nodes.get(nid, {}).get("flags", 0), "no_crosswalk", _no_cross_bit):
			continue
		for ai in (j["arms"] as Array).size():
			var arm: Dictionary = j["arms"][ai]
			if int(arm["cross_auto"]) == 0:
				continue
			var s: Dictionary = strokes[int(arm["stroke"])]
			var mv: Vector2 = s["mouth_v"]
			var v0: float
			var v1: float
			if bool(arm["at_start"]):
				v0 = mv.x + CROSS_NEAR
				v1 = mv.x + CROSS_FAR
			else:
				v0 = mv.y - CROSS_FAR
				v1 = mv.y - CROSS_NEAR
			if v0 < mv.x - 1e-3 or v1 > mv.y + 1e-3 or _zone_hit(zones, int(s["id"]), v0, v1, 0.5):
				continue
			_add_crosswalk(s, v0, v1, nid, zones)
			var cross: Vector2i = s["cross"]
			if bool(arm["at_start"]):
				cross.x = 1
			else:
				cross.y = 1
			s["cross"] = cross
			# Mündung mit Zebra merken: nur solche Kreuzungen bekommen die Box in der Mitte (road_mesher._box)
			(j["mouths"][ai] as Dictionary)["zebra"] = true
	for s: Dictionary in strokes:
		var mv: Vector2 = s["mouth_v"]
		var cross: Vector2i = s["cross"]
		var mids := PackedFloat32Array()
		if bool(s["closed"]):
			# Ring ohne Kreuzung: einer, sonst wäre der umschlossene Block eine Insel
			var total: float = s["length"]
			if total > 30.0:
				mids.append(_calm_spot(s, total * 0.5, total * 0.5, 0.0, total))
		else:
			var ja: Dictionary = junctions.get(s["node_a"], {})
			var jb: Dictionary = junctions.get(s["node_b"], {})
			var both := not ja.is_empty() and not jb.is_empty() and int(ja["kind"]) == JUNCTION and int(jb["kind"]) == JUNCTION
			var span := mv.y - mv.x
			if both and span > MIDBLOCK_EVERY:
				var lo := mv.x + (CROSS_FAR if cross.x == 1 else 0.0) + 4.0
				var hi := mv.y - (CROSS_FAR if cross.y == 1 else 0.0) - 4.0
				var count := int(span / MIDBLOCK_EVERY)
				for k in range(1, count + 1):
					var target := mv.x + span * float(k) / float(count + 1)
					mids.append(_calm_spot(s, target, 10.0, lo, hi))
		var kept := PackedFloat32Array()
		for vc in mids:
			if vc < 0.0 or _zone_hit(zones, int(s["id"]), vc - MIDBLOCK_HALF, vc + MIDBLOCK_HALF, 2.0):
				continue
			_add_crosswalk(s, vc - MIDBLOCK_HALF, vc + MIDBLOCK_HALF, "", zones)
			kept.append(vc)
		s["midblock_v"] = kept
		var flags := 0
		if cross.x == 1:
			flags |= F_CROSS_A
		if cross.y == 1:
			flags |= F_CROSS_B
		var lanes: Vector2i = s["lanes"]
		if lanes.x == 0 or lanes.y == 0:
			flags |= F_ONEWAY
		if not bool(s["marks"]):
			flags |= F_NO_MARKS
		if bool(s["closed"]):
			flags |= F_CLOSED
		s["flags"] = flags


func _add_crosswalk(s: Dictionary, v0: float, v1: float, nid: String, zones: Dictionary) -> void:
	var hw: float = s["hw"]
	crosswalks.append(_quad(s, v0, v1, hw + CROSS_OVER))
	crosswalk_road.append(_quad(s, v0, v1, hw))
	crosswalk_info.append({"stroke": int(s["id"]), "v0": v0, "v1": v1, "node": nid,
		"road": road_at_v(s, (v0 + v1) * 0.5)})
	var id := int(s["id"])
	if not zones.has(id):
		zones[id] = []
	(zones[id] as Array).append(Vector2(v0, v1))


static func _zone_hit(zones: Dictionary, id: int, v0: float, v1: float, pad: float) -> bool:
	for z: Vector2 in zones.get(id, []):
		if v1 + pad > z.x and v0 - pad < z.y:
			return true
	return false


## Viereck entlang des Strichs von v0 bis v1, quer ±half (CCW)
static func _quad(s: Dictionary, v0: float, v1: float, half: float) -> PackedVector2Array:
	var pa := stroke_point(s, v0)
	var na := stroke_normal(s, v0)
	var pb := stroke_point(s, v1)
	var nb := stroke_normal(s, v1)
	return PackedVector2Array([pa - na * half, pb - nb * half, pb + nb * half, pa + na * half])


## Ruhigste Stelle (wenig Krümmung, keine Haustür davor) um target ± reach, innerhalb [lo, hi]. −1 = keine.
func _calm_spot(s: Dictionary, target: float, reach: float, lo: float, hi: float) -> float:
	var a := maxf(target - reach, lo)
	var b := minf(target + reach, hi)
	if b < a:
		return -1.0
	var hw: float = s["hw"]
	var walk: Vector2 = s["walk"]
	var reach_door := hw + maxf(walk.x, walk.y) + 3.0
	var best := -1.0
	var best_score := INF
	var x := a
	while x <= b + 1e-3:
		var k := absf(stroke_kappa(s, x))
		var score := k * 100.0 + absf(x - target) * 0.01
		var p := stroke_point(s, x)
		for d in _doors:
			if d.distance_to(p) < reach_door:
				score += 10.0
				break
		if score < best_score:
			best_score = score
			best = x
		x += 1.0
	return best


func _build_lamps() -> void:
	var grid := {}
	var zones_of := {}
	for i in crosswalk_info.size():
		var info: Dictionary = crosswalk_info[i]
		var id := int(info["stroke"])
		if not zones_of.has(id):
			zones_of[id] = []
		(zones_of[id] as Array).append(Vector2(float(info["v0"]) - LAMP_CROSS_CLEAR, float(info["v1"]) + LAMP_CROSS_CLEAR))
	for s: Dictionary in strokes:
		var spacing: float = s["lamps"]
		if spacing <= 0.0:
			continue
		var mv: Vector2 = s["mouth_v"]
		var v0 := mv.x + LAMP_MARGIN
		var v1 := mv.y - LAMP_MARGIN
		var run := v1 - v0
		if run < LAMP_MIN_RUN:
			continue
		var steps := maxi(1, roundi(run / spacing))
		var vmid := (mv.x + mv.y) * 0.5
		var zones: Array = zones_of.get(int(s["id"]), [])
		var walk: Vector2 = s["walk"]
		var hw: float = s["hw"]
		for i in steps:
			var v := v0 + run * (float(i) + 0.5) / float(steps)
			var rel := v - vmid
			if absf(rel - MANHOLE_STEP * roundf(rel / MANHOLE_STEP)) < MANHOLE_DODGE:
				v += MANHOLE_DODGE
			v = _dodge(v, zones, v0, v1)
			if v < 0.0:
				continue
			var pair_key := int(s["id"]) * 100000 + i
			var p0 := stroke_point(s, v)
			var n0 := stroke_normal(s, v)
			for right: int in [1, -1]:   # +1 = rechte Seite (rn)
				if (walk.y if right > 0 else walk.x) < LAMP_MIN_WALK:
					continue
				var p := p0 + n0 * float(right) * (hw + LAMP_CURB)
				if _near_door(p, LAMP_DOOR_CLEAR):
					continue
				var road := road_at_v(s, v)
				var ls := _road_s(s, v)
				var rev := _road_rev_at(s, v)
				var side_code := (0 if right > 0 else 1) if not rev else (1 if right > 0 else 0)
				_try_lamp(grid, {"p": p, "toward_road": -n0 * float(right), "road": road,
					"slot": roundi(ls) * 4 + side_code, "stroke": int(s["id"]), "v": v, "side": -right, "node": "",
					"kind": "stroke"}, pair_key)
	# Ecken: an runden/eckigen Kreuzungsecken bis ~120°, wenn dort Platz ist
	var corner_key := 1 << 40
	for nid: String in _sorted_keys(junctions):
		var j: Dictionary = junctions[nid]
		if int(j["kind"]) != JUNCTION:
			continue
		var arms: Array = j["arms"]
		var corners: Array = j["corners"]
		var chains: Array = j["curb_chains"]
		for i in arms.size():
			var c: Dictionary = corners[i]
			if not (str(c["type"]) in ["fillet", "square"]) or float(c["delta"]) > LAMP_CORNER_MAX:
				continue
			if (chains[i] as PackedVector2Array).size() <= 2:
				continue   # Rundung wurde zur Sehne: keine Ecke
			var ai: Dictionary = arms[i]
			var aj: Dictionary = arms[(i + 1) % arms.size()]
			if minf(float(ai["walk_ccw"]), float(aj["walk_cw"])) < LAMP_MIN_WALK:
				continue
			# lamps = 0 gilt auch hier: Ecke nur, wenn wenigstens einer der beiden Arme Laternen hat (vorher stand an jeder
			# Kreuzungsecke eine, auch zwischen zwei ausgeschalteten Straßen)
			if float(strokes[int(ai["stroke"])]["lamps"]) <= 0.0 and float(strokes[int(aj["stroke"])]["lamps"]) <= 0.0:
				continue
			var into: Vector2 = c["into"]
			var p: Vector2 = (c["mid"] as Vector2) + into * (LAMP_CURB + 0.2)
			if _near_door(p, LAMP_DOOR_CLEAR):
				continue
			corner_key += 1
			var s: Dictionary = strokes[int(ai["stroke"])]
			var at_v: float = (s["mouth_v"] as Vector2).x if bool(ai["at_start"]) else (s["mouth_v"] as Vector2).y
			_try_lamp(grid, {"p": p, "toward_road": -into, "road": str(ai["road"]),
				"slot": roundi(_road_s(s, at_v)) * 4 + 2, "stroke": int(ai["stroke"]), "v": at_v, "side": 0,
				"node": nid, "kind": "corner"}, corner_key)
	lamps_base = lamps.duplicate()


## v aus den Sperrzonen (Zebrastreifen) schieben – −1, wenn kein Platz im Lauf bleibt
static func _dodge(v: float, zones: Array, lo: float, hi: float) -> float:
	for pass_i in 3:
		var moved := false
		for z: Vector2 in zones:
			if v > z.x and v < z.y:
				v = z.x - 0.1 if v - z.x < z.y - v else z.y + 0.1
				moved = true
		if not moved:
			break
	if v < lo or v > hi:
		return -1.0
	for z: Vector2 in zones:
		if v > z.x and v < z.y:
			return -1.0
	return v


func _near_door(p: Vector2, reach: float) -> bool:
	for d in _doors:
		if d.distance_to(p) < reach:
			return true
	return false


## Weltweiter Mindestabstand 14 m – das Gegenüber desselben Paars zählt nicht
func _try_lamp(grid: Dictionary, lamp: Dictionary, pair_key: int) -> void:
	var p: Vector2 = lamp["p"]
	var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for other: Array in grid.get(cell + Vector2i(dx, dz), []):
				if int(other[1]) != pair_key and (other[0] as Vector2).distance_to(p) < LAMP_MIN_SPACING:
					return
	if not grid.has(cell):
		grid[cell] = []
	(grid[cell] as Array).append([p, pair_key])
	lamps.append(lamp)


# ==============================================================================
#  LATERNEN ÜBERALL, WO WEGE SIND
# ==============================================================================

## Nutzerwunsch 2026-09-30 „straßenlaternen immer automatisch da setzen wo wege sind“. Läuft NACH RoadFaces (braucht
## Bordsteinschleifen und Pflasterstücke) – RoadFaces.build und RoadFaces.update_houses rufen es selbst auf.
## lamps = lamps_base (Paare entlang der Striche, Kreuzungsecken) plus
##   LÜCKEN  Jede Bordsteinschleife (faces.lamp_lines, Gehweg rechts) wird als EIN Lauf abgegangen – durch
##           Kreuzungsecken, Kurven und Wendehämmer hindurch. Die vorhandenen Laternen werden auf sie projiziert; wo
##           zwischen zweien mehr als LAMP_FILL_SLACK x Abstand liegt, kommen gleichmäßig verteilt neue dazu (0,4 m
##           hinter dem Bordstein, ausweichend vor Türen, Zebrastreifen und Hauswänden). Keine Doppelungen: Eck- und
##           Strichlaternen sind die Stützpunkte. Straße mit lamps = 0: ihr Stück der Schleife bleibt dunkel; eine
##           Kreuzungsecke leuchtet, wenn einer ihrer beiden Arme Laternen hat.
##   PLÄTZE  Gepflasterte Blockinnenflächen, Vorplätze und sehr breite Gehwege (ab WIDE_WALK): Proben alle 3 m, dunkel
##           ist, was weiter als der halbe Abstand von jeder Laterne liegt. Aus einem festen, versetzten Weltraster
##           (AREA_STEP x Abstand – ein Platz behält seine Laternen, wenn weit weg etwas geändert wird) nimmt es gierig
##           den Punkt, der die meisten dunklen Proben erhellt, bis keiner mehr AREA_MIN_GAIN schafft. Abstand eines
##           Blocks = kleinster eingeschalteter Abstand seiner Bordsteine (alle aus = Block bleibt dunkel).
## Häuser und Türen kommen frisch aus dem Modell (update_houses ändert Häuser ohne neue Geometrie). Deterministisch:
## feste Reihenfolge (Schleifen, Stücke, Raster), kein Würfel – die Farbe würfelt freeform_dressing je Platz (slot).
## GEMESSEN (missions/dead_end.json: 8 Straßen, 4 Sackgassen, 35 Häuser; Proben je m², ohne Hausgrundrisse): vorher
## 36 Laternen, 21,5 % der Wegfläche (Gehwege, Ecken, Blockinneres, Vorplätze) weiter als 15 m von jeder Laterne –
## alle vier Wendehämmer ganz, die Außenseiten der Kurven, das Innere des gepflasterten Blocks. Nachher 45 (32 Paare,
## 4 Ecken, 8 Lücken, 1 Platz), 2,3 % dunkel (Reste 15–16,5 m hinter Gehwegen und zwischen dicht stehenden Häusern).
## Die 1-m-Pflasterränder HINTER Häusern auf offenem Boden bleiben bewusst ohne Laterne (kein Weg). Kosten ~5 ms.
func place_walk_lamps(faces: Dictionary, model) -> void:
	lamps = lamps_base.duplicate()
	var raw_lines: Variant = faces.get("lamp_lines", [])
	_lamp_setup(model, raw_lines if raw_lines is Array else [])
	var anchors := {}   # Schleife -> Array (s der projizierten Laternen)
	for lamp: Dictionary in lamps:
		var p: Vector2 = lamp["p"]
		var at := _ring_project(p, LAMP_PROJECT)
		_lamp_note(p, int(at.x))
		if at.x >= 0.0:
			if not anchors.has(int(at.x)):
				anchors[int(at.x)] = []
			(anchors[int(at.x)] as Array).append(at.y)
	for li in _rings.size():
		(_rings[li]["lamp_s"] as Array).append_array(anchors.get(li, []))
		_fill_ring(li, anchors.get(li, []))
	for li in _rings.size():
		_fill_dark_spots(li)
	_area_lamps(faces)
	stats["lamps"] = lamps.size()
	_lamp_release()


## Arbeitsdaten: Schleifen (Bogenlänge, Abstand/Gehweg/Straße je Segment) samt 8-m-Segmentraster, Häuser und Türen
## des Modells in 16-m-Zellen, Zebrastreifen-Rahmen
func _lamp_setup(model, lines: Array) -> void:
	_lamp_release()
	for raw: Variant in lines:
		var line: Dictionary = raw if raw is Dictionary else {}
		var pts: PackedVector2Array = line.get("pts", PackedVector2Array())
		var m := pts.size()
		var cum := PackedFloat32Array()
		cum.resize(m + 1)
		for i in m:
			cum[i + 1] = cum[i] + pts[i].distance_to(pts[(i + 1) % m])
		var sp: PackedFloat32Array = line.get("sp", PackedFloat32Array())
		var sp_min := 0.0
		for x in sp:
			if x > 0.0 and (sp_min <= 0.0 or x < sp_min):
				sp_min = x
		var ri := _rings.size()
		_rings.append({"pts": pts, "cum": cum, "total": cum[m], "sp": sp, "sp_min": sp_min,
			"walk": line.get("walk", PackedFloat32Array()), "road": line.get("road", PackedStringArray()), "lamp_s": []})
		for i in m:
			var a := pts[i]
			var b := pts[(i + 1) % m]
			for cx in range(floori(minf(a.x, b.x) / 8.0), floori(maxf(a.x, b.x) / 8.0) + 1):
				for cz in range(floori(minf(a.y, b.y) / 8.0), floori(maxf(a.y, b.y) / 8.0) + 1):
					var key := Vector2i(cx, cz)
					if not _ring_hash.has(key):
						_ring_hash[key] = []
					(_ring_hash[key] as Array).append(Vector2i(ri, i))
	var houses: Variant = _mget(model, "houses", {})
	if houses is Dictionary:
		for id: Variant in _sorted_keys(houses):
			var h: Variant = houses[id]
			if not (h is Dictionary):
				continue
			var hr := house_rect(h)
			var idx := _l_houses.size()
			_l_houses.append(hr["rect"])
			for cell in _cells_of((hr["rect"] as Rect2).grow(AREA_HOUSE_CLEAR)):
				if not _l_house_hash.has(cell):
					_l_house_hash[cell] = []
				(_l_house_hash[cell] as Array).append(idx)
			var door: Vector2 = hr["door"]
			for cell in _cells_of(Rect2(door, Vector2.ZERO).grow(AREA_DOOR_CLEAR)):
				if not _l_door_hash.has(cell):
					_l_door_hash[cell] = PackedVector2Array()
				var list: PackedVector2Array = _l_door_hash[cell]
				list.append(door)
				_l_door_hash[cell] = list
	for quad in crosswalks:
		_l_cross_box.append(_bbox(quad).grow(LAMP_CROSS_CLEAR))


func _lamp_release() -> void:
	_rings.clear()
	_ring_hash.clear()
	_lamp_grid.clear()
	_l_houses.clear()
	_l_house_hash.clear()
	_l_door_hash.clear()
	_l_cross_box.clear()


## Nächster Bordsteinpunkt im Umkreis reach: Vector2(Schleife, Bogenlänge s) – Schleife −1, wenn keiner
func _ring_project(p: Vector2, reach: float) -> Vector2:
	var best := reach
	var out := Vector2(-1.0, 0.0)
	var cell := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e: Vector2i in _ring_hash.get(cell + Vector2i(dx, dz), []):
				var ring: Dictionary = _rings[e.x]
				var pts: PackedVector2Array = ring["pts"]
				var a := pts[e.y]
				var q := Geometry2D.get_closest_point_to_segment(p, a, pts[(e.y + 1) % pts.size()])
				var d := q.distance_to(p)
				if d < best:
					best = d
					out = Vector2(float(e.x), (ring["cum"] as PackedFloat32Array)[e.y] + a.distance_to(q))
	return out


func _lamp_note(p: Vector2, ring: int) -> void:
	var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
	if not _lamp_grid.has(cell):
		_lamp_grid[cell] = []
	(_lamp_grid[cell] as Array).append([p, ring])


## Steht schon eine Laterne zu nah? Laternen derselben Schleife (ring ≥ 0) zählen mit same_min, alle anderen mit
## other_min
func _lamp_near(p: Vector2, ring: int, same_min: float, other_min: float) -> bool:
	var r := ceili(maxf(same_min, other_min) / HASH_CELL)
	var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for e: Array in _lamp_grid.get(cell + Vector2i(dx, dz), []):
				var lim := same_min if ring >= 0 and int(e[1]) == ring else other_min
				if (e[0] as Vector2).distance_to(p) < lim:
					return true
	return false


## Haus (Wand + house_clear), Tür (door_clear) oder Zebrastreifen (LAMP_CROSS_CLEAR) im Weg?
func _lamp_blocked(p: Vector2, house_clear: float, door_clear: float) -> bool:
	if _in_house(p, house_clear):
		return true
	var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
	for d in _l_door_hash.get(cell, PackedVector2Array()):
		if d.distance_to(p) < door_clear:
			return true
	for i in _l_cross_box.size():
		if not _l_cross_box[i].has_point(p):
			continue
		var quad := crosswalks[i]
		if Geometry2D.is_point_in_polygon(p, quad):
			return true
		for k in quad.size():
			if Geometry2D.get_closest_point_to_segment(p, quad[k], quad[(k + 1) % quad.size()]).distance_to(p) < LAMP_CROSS_CLEAR:
				return true
	return false


func _in_house(p: Vector2, clear: float) -> bool:
	for idx: int in _l_house_hash.get(Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL)), []):
		if _l_houses[idx].grow(clear).has_point(p):
			return true
	return false


## Punkt auf der Laternenlinie der Schleife bei Bogenlänge x: [Punkt 0,4 m hinter dem Bordstein, Segment, Gehweg-Normale]
func _ring_at(li: int, x: float) -> Array:
	var ring: Dictionary = _rings[li]
	var pts: PackedVector2Array = ring["pts"]
	var cum: PackedFloat32Array = ring["cum"]
	var m := pts.size()
	var s := fposmod(x, float(ring["total"]))
	var i := clampi(cum.bsearch(s, true) - 1, 0, m - 1)
	var a := pts[i]
	var d := pts[(i + 1) % m] - a
	var l := d.length()
	var t := d / l if l > 1e-6 else Vector2.RIGHT
	var n := _rn(t)
	return [a + t * clampf(s - cum[i], 0.0, l) + n * LAMP_CURB, i, n]


func _ring_sp(li: int, x: float) -> float:
	var at := _ring_at(li, x)
	return (_rings[li]["sp"] as PackedFloat32Array)[int(at[1])]


## Eine Schleife auffüllen: beleuchtete Stücke (Abstand > 0, Gehweg ≥ LAMP_MIN_WALK) einzeln, ganz beleuchtete Schleifen
## als Ring. found: Bogenlängen der schon stehenden Laternen auf ihr.
func _fill_ring(li: int, found: Array) -> void:
	var ring: Dictionary = _rings[li]
	var m := (ring["pts"] as PackedVector2Array).size()
	var sp: PackedFloat32Array = ring["sp"]
	var walk: PackedFloat32Array = ring["walk"]
	var total: float = ring["total"]
	if m < 3 or sp.size() != m or walk.size() != m or total < LAMP_MIN_RUN:
		return
	var cum: PackedFloat32Array = ring["cum"]
	var lit := PackedByteArray()
	lit.resize(m)
	var first_dark := -1
	for i in m:
		var on := sp[i] > 0.0 and walk[i] >= LAMP_MIN_WALK
		lit[i] = 1 if on else 0
		if not on and first_dark < 0:
			first_dark = i
	var anchors: Array[float] = []
	for s: Variant in found:
		anchors.append(float(s))
	anchors.sort()
	if first_dark < 0:
		_fill_stretch(li, 0.0, total, true, anchors)
		return
	# Läufe beleuchteter Segmente, einmal rundherum ab dem ersten dunklen
	var k := 0
	while k < m:
		if lit[(first_dark + 1 + k) % m] == 0:
			k += 1
			continue
		var from_k := k
		while k < m and lit[(first_dark + 1 + k) % m] == 1:
			k += 1
		var i0 := (first_dark + 1 + from_k) % m
		var i1 := (first_dark + k) % m
		var s0 := cum[i0]
		var s1 := cum[i1 + 1]
		if s1 <= s0:
			s1 += total   # läuft über den Anfang der Schleife
		var own: Array[float] = []
		for a in anchors:
			var x := a if a >= s0 else a + total
			if x <= s1:
				own.append(x)
		own.sort()
		_fill_stretch(li, s0, s1, false, own)


## Lücken eines Stücks [s0, s1] füllen. Offene Stücke: an ihren dunklen Enden gilt eine gedachte Laterne einen halben
## Abstand weiter draußen (die erste echte steht dann einen halben Abstand vom Ende, wie bei den Strichpaaren).
func _fill_stretch(li: int, s0: float, s1: float, cyclic: bool, anchors: Array[float]) -> void:
	var length := s1 - s0
	var spots: Array[float] = []
	var room: Array[float] = []   # so weit darf jeder Wunschort ausweichen
	if anchors.is_empty():
		var sp0 := _ring_sp(li, s0 + length * 0.5)
		if sp0 <= 0.0 or length < LAMP_MIN_RUN:
			return
		var n := maxi(1, roundi(length / sp0))
		for k in n:
			spots.append(s0 + length * (float(k) + 0.5) / float(n))
			room.append(length / float(n) * 0.25)
	else:
		var bounds: Array[float] = []
		if cyclic:
			bounds.append_array(anchors)
			bounds.append(anchors[0] + length)
		else:
			bounds.append(s0 - _ring_sp(li, s0 + 0.01) * 0.5)
			bounds.append_array(anchors)
			bounds.append(s1 + _ring_sp(li, s1 - 0.01) * 0.5)
		for b in bounds.size() - 1:
			var gap := bounds[b + 1] - bounds[b]
			var sp := _ring_sp(li, (bounds[b] + bounds[b + 1]) * 0.5)
			if sp <= 0.0:
				continue
			var n := maxi(ceili(gap / (sp * LAMP_FILL_SLACK)) - 1, 0)
			# Bogenlänge allein reicht nicht: an Kurvenaußenseiten und am Hals eines Wendehammers liegt die Mitte
			# zwischen zwei Laternen weiter weg, als die Lauflänge vermuten lässt
			while n < 8 and _gap_dark(li, bounds[b], bounds[b + 1], n, sp):
				n += 1
			for k in range(1, n + 1):
				spots.append(bounds[b] + gap * float(k) / float(n + 1))
				room.append(gap / float(n + 1) * 0.25)
	for k in spots.size():
		_try_fill(li, spots[k], room[k], s0, s1, cyclic)


## Bliebe mit n gleichmäßig verteilten Laternen in [x0, x1] ein Stück Gehweg dunkel? Geprüft wird je Teilstück die
## Mitte auf der Laternenlinie und am Gehweg (höchstens 4 m hinter dem Bordstein) gegen die beiden Nachbarlaternen –
## dunkel ab LAMP_DARK x Abstand (16,5 m bei 30; ein gerader Gehweg zwischen zwei Paaren liegt bei 15,8 m).
func _gap_dark(li: int, x0: float, x1: float, n: int, sp: float) -> bool:
	var step := (x1 - x0) / float(n + 1)
	var walk: PackedFloat32Array = _rings[li]["walk"]
	for k in n + 1:
		var a: Vector2 = _ring_at(li, x0 + step * float(k))[0]
		var b: Vector2 = _ring_at(li, x0 + step * float(k + 1))[0]
		var mid := _ring_at(li, x0 + step * (float(k) + 0.5))
		var line_p: Vector2 = mid[0]
		var back := line_p + (mid[2] as Vector2) * maxf(minf(walk[int(mid[1])], 4.0) - LAMP_CURB, 0.0)
		for q: Vector2 in [line_p, back]:
			if minf(q.distance_to(a), q.distance_to(b)) > LAMP_DARK * sp:
				return true
	return false


## Rest-Dunkelheit am Gehweg (Hals eines Wendehammers, Ausrundungen, Gehwege bis WIDE_WALK Breite): Proben alle 3 m auf
## der Laternenlinie und an der Gehweg-Hinterkante; die dunkelste zuerst bekommt eine Laterne an ihrer Stelle der
## Schleife (Mindestabstand hier 0,4 x Abstand), danach gilt, was sie erhellt, als hell.
func _fill_dark_spots(li: int) -> void:
	var ring: Dictionary = _rings[li]
	var sp_list: PackedFloat32Array = ring["sp"]
	var walk: PackedFloat32Array = ring["walk"]
	var total: float = ring["total"]
	var m := (ring["pts"] as PackedVector2Array).size()
	if m < 3 or sp_list.size() != m or walk.size() != m or total < LAMP_MIN_RUN:
		return
	var pts: PackedVector2Array = ring["pts"]
	var cum: PackedFloat32Array = ring["cum"]
	var on_ring := PackedFloat32Array(ring["lamp_s"])   # Laternen dieser Schleife (s) – spart die meisten Rasterfragen
	on_ring.sort()
	var spots: Array = []   # [Abstand zur nächsten Laterne, s, Probe, Abstand der Straße]
	var s := 2.0
	for i in m:
		var sp := sp_list[i]
		if sp <= 0.0 or walk[i] < LAMP_MIN_WALK:
			s = maxf(s, cum[i + 1])
			continue
		var a := pts[i]
		var dir := pts[(i + 1) % m] - a
		var l := dir.length()
		if l < 1e-6:
			continue
		var t := dir / l
		var n := _rn(t)
		var lateral := maxf(minf(walk[i], WIDE_WALK) - 0.3, LAMP_CURB)
		var reach := LAMP_DARK * sp
		while s < cum[i + 1]:
			# Sicher hell: Laterne derselben Schleife so nah entlang des Bordsteins, dass Bogen (x 1,27 für die 0,4 m
			# weiter außen liegende Laternenlinie an 1,5-m-Ausrundungen) plus Gehwegbreite nicht an reach heranreicht
			if 1.27 * _ring_gap(on_ring, s, total) + lateral <= reach:
				s += 4.0
				continue
			var back := a + t * (s - cum[i]) + n * lateral
			if not _lamp_near(back, -1, reach, reach):
				spots.append([_nearest_lamp(back, 3.0 * reach), s, back, sp])
			s += 4.0
	spots.sort_custom(func(x: Array, y: Array) -> bool:
		return float(x[0]) > float(y[0]) if not is_equal_approx(float(x[0]), float(y[0])) else float(x[1]) < float(y[1]))
	for spot: Array in spots:
		var sp: float = spot[3]
		if _nearest_lamp(spot[2], LAMP_DARK * sp) <= LAMP_DARK * sp:
			continue   # inzwischen erhellt
		_try_fill(li, float(spot[1]), 4.5, 0.0, total, true, LAMP_DARK_SAME)


## Kürzester Abstand entlang der Schleife von s zur nächsten Laterne in sorted (Schleife der Länge total; INF = keine)
static func _ring_gap(sorted: PackedFloat32Array, s: float, total: float) -> float:
	var n := sorted.size()
	if n == 0:
		return INF
	var k := sorted.bsearch(s)
	var a := sorted[posmod(k - 1, n)]
	var b := sorted[k % n]
	return minf(fposmod(s - a, total), fposmod(b - s, total))


## Abstand zur nächsten Laterne, höchstens bis cap gesucht (INF = keine so nah)
func _nearest_lamp(p: Vector2, cap: float) -> float:
	var best := INF
	var r := ceili(cap / HASH_CELL)
	var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for e: Array in _lamp_grid.get(cell + Vector2i(dx, dz), []):
				best = minf(best, (e[0] as Vector2).distance_to(p))
	return best if best <= cap else INF


func _try_fill(li: int, s: float, room: float, s0: float, s1: float, cyclic: bool, same := LAMP_FILL_SAME) -> void:
	var ring: Dictionary = _rings[li]
	var sp_list: PackedFloat32Array = ring["sp"]
	var walk: PackedFloat32Array = ring["walk"]
	for shift: float in LAMP_SHIFTS:
		if absf(shift) > room:
			continue
		var x := s + shift
		if not cyclic and (x < s0 + 0.5 or x > s1 - 0.5):
			continue
		var at := _ring_at(li, x)
		var seg := int(at[1])
		var sp := sp_list[seg]
		if sp <= 0.0 or walk[seg] < LAMP_MIN_WALK:
			continue
		var q: Vector2 = at[0]
		if _lamp_blocked(q, LAMP_HOUSE_CLEAR, LAMP_DOOR_CLEAR) or _lamp_near(q, li, same * sp, LAMP_FILL_OTHER):
			continue
		var roads: PackedStringArray = ring["road"]
		var lamp := {"p": q, "toward_road": -(at[2] as Vector2), "road": roads[seg] if seg < roads.size() else "",
			"slot": _pos_slot(q), "stroke": -1, "v": 0.0, "side": 0, "node": "", "kind": "fill"}
		# Am geraden Bordstein eines Strichs: Strich, v und Seite wie die Paare (der Spurgraph parkt dort nicht)
		var hit := stroke_at(q, 40.0)
		if not hit.is_empty():
			var st: Dictionary = strokes[int(hit["stroke"])]
			var mv: Vector2 = st["mouth_v"]
			var v := float(hit["v"])
			if absf(float(hit["distance"]) - float(st["hw"]) - LAMP_CURB) < 0.3 and v > mv.x and v < mv.y:
				lamp["stroke"] = int(hit["stroke"])
				lamp["v"] = v
				lamp["side"] = int(hit["side"])
		lamps.append(lamp)
		_lamp_note(q, li)
		(ring["lamp_s"] as Array).append(fposmod(x, float(ring["total"])))
		return


## Fester Platz einer Laterne ohne Strich-Bogenlänge (Würfel der Farbe in freeform_dressing: Salt je Laterne)
static func _pos_slot(p: Vector2) -> int:
	return hash(Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))) & 0x7fffffff


## PLÄTZE (siehe place_walk_lamps)
func _area_lamps(faces: Dictionary) -> void:
	var paving: Variant = faces.get("paving", [])
	var face_list: Variant = faces.get("faces", [])
	if not (paving is Array) or not (face_list is Array):
		return
	var samples := {}   # Vector2i (3-m-Zelle) -> Abstand der Fläche
	for piece: Variant in paving:
		if not (piece is Dictionary):
			continue
		var sp := _piece_spacing(piece, face_list)
		if sp <= 0.0:
			continue
		var poly: PackedVector2Array = (piece as Dictionary)["poly"]
		var bb := _bbox(poly)
		for ix in range(floori(bb.position.x / AREA_SAMPLE), floori(bb.end.x / AREA_SAMPLE) + 1):
			for iz in range(floori(bb.position.y / AREA_SAMPLE), floori(bb.end.y / AREA_SAMPLE) + 1):
				var key := Vector2i(ix, iz)
				if samples.has(key):
					continue
				var q := _sample_pos(key)
				if Geometry2D.is_point_in_polygon(q, poly) and not _in_house(q, 0.0):
					samples[key] = sp
	var dark := {}
	for key: Vector2i in samples:
		var reach := 0.5 * float(samples[key])
		if not _lamp_near(_sample_pos(key), -1, reach, reach):
			dark[key] = true
	if dark.is_empty():
		return
	# Kandidaten: Punkte des versetzten Weltrasters, die eine dunkle Probe erreichen
	var cands: Array[Dictionary] = []
	var seen := {}
	for key: Vector2i in dark:
		var q := _sample_pos(key)
		var sp: float = samples[key]
		var reach := 0.5 * sp
		var a := AREA_STEP * sp
		var h := a * 0.8660254
		for row in range(floori((q.y - reach) / h), ceili((q.y + reach) / h) + 1):
			var off := a * 0.5 if posmod(row, 2) == 1 else 0.0
			for col in range(floori((q.x - reach - off) / a), ceili((q.x + reach - off) / a) + 1):
				var ck := Vector3i(col, row, roundi(sp * 10.0))
				if seen.has(ck):
					continue
				var grid_p := Vector2(float(col) * a + off, float(row) * h)
				if grid_p.distance_to(q) > reach:
					continue
				seen[ck] = true
				var at := _area_spot(grid_p, a, sp, samples)
				if at != Vector2.INF:
					cands.append({"p": at, "sp": sp, "gain": _area_gain(at, 0.5 * sp, dark), "alive": true})
	# Gierig: immer der Kandidat, der die meisten dunklen Proben erhellt
	while true:
		var best := -1
		var best_gain := AREA_MIN_GAIN - 1
		for i in cands.size():
			if bool(cands[i]["alive"]) and int(cands[i]["gain"]) > best_gain:
				best_gain = int(cands[i]["gain"])
				best = i
		if best < 0:
			break
		var c: Dictionary = cands[best]
		c["alive"] = false
		var p: Vector2 = c["p"]
		var sp: float = c["sp"]
		if _lamp_near(p, -1, AREA_MIN_LAMP * sp, AREA_MIN_LAMP * sp):
			continue   # seit der Bewertung ist eine andere Platzlaterne zu nah gekommen
		lamps.append({"p": p, "toward_road": Vector2.ZERO, "road": "", "slot": _pos_slot(p), "stroke": -1, "v": 0.0,
			"side": 0, "node": "", "kind": "plaza"})
		_lamp_note(p, -1)
		var reach := 0.5 * sp
		var r := ceili(reach / AREA_SAMPLE)
		var center := Vector2i(floori(p.x / AREA_SAMPLE), floori(p.y / AREA_SAMPLE))
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var key := center + Vector2i(dx, dz)
				if dark.has(key) and _sample_pos(key).distance_to(p) <= 0.5 * float(samples[key]):
					dark.erase(key)
		for other: Dictionary in cands:
			if bool(other["alive"]) and (other["p"] as Vector2).distance_to(p) < reach + 0.5 * float(other["sp"]):
				other["gain"] = _area_gain(other["p"], 0.5 * float(other["sp"]), dark)


static func _sample_pos(key: Vector2i) -> Vector2:
	return Vector2((float(key.x) + 0.5) * AREA_SAMPLE, (float(key.y) + 0.5) * AREA_SAMPLE)


## Rasterpunkt oder, wenn dort ein Haus, eine Tür, ein Zebrastreifen, ein Bordstein oder eine Laterne im Weg ist,
## einer von sechs Ersatzpunkten ein Drittel Gitterweite daneben. INF = keiner geht.
func _area_spot(grid_p: Vector2, a: float, sp: float, samples: Dictionary) -> Vector2:
	for k in 7:
		var p := grid_p if k == 0 else grid_p + Vector2.from_angle(PI / 6.0 + float(k - 1) * PI / 3.0) * (a / 3.0)
		if not samples.has(Vector2i(floori(p.x / AREA_SAMPLE), floori(p.y / AREA_SAMPLE))):
			continue   # nicht auf dem Pflaster dieser Flächen
		if _lamp_blocked(p, AREA_HOUSE_CLEAR, AREA_DOOR_CLEAR) or _ring_project(p, AREA_CURB_CLEAR).x >= 0.0:
			continue
		if _lamp_near(p, -1, AREA_MIN_LAMP * sp, AREA_MIN_LAMP * sp):
			continue
		return p
	return Vector2.INF


func _area_gain(p: Vector2, reach: float, dark: Dictionary) -> int:
	var n := 0
	var r := ceili(reach / AREA_SAMPLE)
	var center := Vector2i(floori(p.x / AREA_SAMPLE), floori(p.y / AREA_SAMPLE))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var key := center + Vector2i(dx, dz)
			if dark.has(key) and _sample_pos(key).distance_to(p) <= reach:
				n += 1
	return n


## Laternenabstand für ein Pflasterstück als Platzfläche: Blockinneres = kleinster eingeschalteter Abstand seiner
## Bordsteinschleife, Vorplatz = Abstand der nächsten Straße, Gehweg/Ecke nur ab WIDE_WALK Breite. 0 = kein Platz.
func _piece_spacing(piece: Dictionary, face_list: Array) -> float:
	match int(piece.get("kind", -1)):
		PIECE_INTERIOR:
			var fi := int(piece.get("face", -1))
			if fi < 0 or fi >= face_list.size():
				return 0.0
			var li := int((face_list[fi] as Dictionary).get("loop_index", -1))
			return float(_rings[li]["sp_min"]) if li >= 0 and li < _rings.size() else 0.0
		PIECE_APRON:
			var hit := stroke_at(_bbox(piece["poly"]).get_center(), 60.0)
			return float(strokes[int(hit["stroke"])]["lamps"]) if not hit.is_empty() else 0.0
		PIECE_BAND:
			var sid := int(road_stroke.get(str(piece.get("owner", "")), -1))
			if sid < 0:
				return 0.0
			var walk: Vector2 = strokes[sid]["walk"]
			return float(strokes[sid]["lamps"]) if maxf(walk.x, walk.y) >= WIDE_WALK else 0.0
		PIECE_CORNER:
			var j: Dictionary = junctions.get(str(piece.get("owner", "")), {})
			var widest := 0.0
			var sp := 0.0
			for arm: Dictionary in j.get("arms", []):
				widest = maxf(widest, maxf(float(arm["walk_ccw"]), float(arm["walk_cw"])))
				var x := float(strokes[int(arm["stroke"])]["lamps"])
				if x > 0.0 and (sp <= 0.0 or x < sp):
					sp = x
			return sp if widest >= WIDE_WALK else 0.0
	return 0.0


func _build_vents() -> void:
	for s: Dictionary in strokes:
		var mv: Vector2 = s["mouth_v"]
		var lo := mv.x + VENT_CLEAR
		var hi := mv.y - VENT_CLEAR
		if hi - lo < 1.0:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(int(s["seed"]), SALT_DRESSING, 7))
		var count := int(floor((hi - lo) / 1000.0 * VENTS_PER_KM + rng.randf()))
		for i in count:
			var v := rng.randf_range(lo, hi)
			var blocked := false
			for info: Dictionary in crosswalk_info:
				if int(info["stroke"]) == int(s["id"]) and v > float(info["v0"]) - 4.0 and v < float(info["v1"]) + 4.0:
					blocked = true
					break
			if not blocked:
				vents.append(stroke_point(s, v))


func _build_stats() -> void:
	var road_m := 0.0
	var lane_m := 0.0
	var curb_m := 0.0
	var walk_m := 0.0
	for s: Dictionary in strokes:
		var total: float = s["length"]
		var lanes: Vector2i = s["lanes"]
		var mv: Vector2 = s["mouth_v"]
		var walk: Vector2 = s["walk"]
		road_m += total
		lane_m += total * float(lanes.x + lanes.y)
		curb_m += 2.0 * (mv.y - mv.x)
		walk_m += (mv.y - mv.x) * ((1.0 if walk.x > 0.0 else 0.0) + (1.0 if walk.y > 0.0 else 0.0))
	for j: Dictionary in junctions.values():
		for ch: PackedVector2Array in j["curb_chains"]:
			var l := _length(ch)
			curb_m += l
			walk_m += l
	stats = {"road_km": road_m / 1000.0, "lane_km": lane_m / 1000.0, "curb_km": curb_m / 1000.0,
		"walk_km_side": walk_m / 1000.0, "paved_m2": 0.0, "junctions": junctions.size(),
		"crosswalks": crosswalks.size(), "lamps": lamps.size(), "strokes": strokes.size()}


# ==============================================================================
#  PRÜFLISTE (gebautes Netz)
# ==============================================================================

func _validate_built() -> void:
	for nid: String in _sorted_keys(junctions):
		var j: Dictionary = junctions[nid]
		var arms: Array = j["arms"]
		if arms.size() < 2:
			continue
		var pr := preset(str(strokes[int((arms[0] as Dictionary)["stroke"])]["preset"]))
		var smallest := TAU
		for i in arms.size():
			var a: Dictionary = arms[i]
			var b: Dictionary = arms[(i + 1) % arms.size()]
			smallest = minf(smallest, wrapf(float(b["angle"]) - float(a["angle"]), 0.0, TAU))
		var deg := rad_to_deg(smallest)
		if deg < float(pr["min_angle_red"]):
			issues.append(_issue("red", "angle", nid, j["pos"], "ANGLE TOO SHARP (%d°)" % roundi(deg)))
		elif deg < float(pr["min_angle_amber"]):
			issues.append(_issue("amber", "angle", nid, j["pos"], "ACUTE JUNCTION (%d°)" % roundi(deg)))
	for s: Dictionary in strokes:
		var pr := preset(str(s["preset"]))
		var rid: String = (s["roads"] as PackedStringArray)[0]
		var mv: Vector2 = s["mouth_v"]
		var hw: float = s["hw"]
		var walk: Vector2 = s["walk"]
		var wmax := maxf(walk.x, walk.y)
		var mid := stroke_point(s, (mv.x + mv.y) * 0.5)
		var stub_end := _short_dead_end(s)
		if stub_end != "":
			# Sackgasse zu kurz für den Wendehammer (Rückversatz unter need_i gestaucht): Der Verkehr gibt ihr keine
			# Fahrspuren (road_graph._find_stubs, dieselbe Bedingung) – sonst kreisten Wagen darin: an der Kreuzung
			# wenden, wieder hinein, wenden … Bisher stand hier das rote JUNCTIONS OVERLAP, obwohl es gar keine zweite
			# Kreuzung gibt. Gebaut wird die Sackgasse trotzdem (Halbkreis statt Hammer), daher nur gelb.
			issues.append(_issue("amber", "spacing", rid, (junctions[stub_end] as Dictionary)["pos"],
				"DEAD END TOO SHORT TO TURN: NO TRAFFIC"))
		elif bool(s["clamped"]):
			issues.append(_issue("red", "spacing", rid, mid, "JUNCTIONS OVERLAP: MERGE INTO JUNCTION"))
		elif not bool(s["closed"]):
			var ja: Dictionary = junctions.get(s["node_a"], {})
			var jb: Dictionary = junctions.get(s["node_b"], {})
			if not ja.is_empty() and not jb.is_empty() and int(ja["kind"]) == JUNCTION and int(jb["kind"]) == JUNCTION:
				if mv.y - mv.x < float(pr["mouth_gap_red"]):
					issues.append(_issue("red", "spacing", rid, mid, "JUNCTIONS TOO CLOSE: MERGE INTO JUNCTION"))
				elif float(s["length"]) < float(pr["link_amber"]):
					issues.append(_issue("amber", "spacing", rid, mid, "SHORT LINK: ONLY 1 CAR WAITS HERE"))
		# Kurvenradius (nur zwischen den Mündungen – dort liegt Fahrbahn mit Gehweg)
		var kap: PackedFloat32Array = s["kappa"]
		var v: PackedFloat32Array = s["v"]
		var worst := 0.0
		var worst_at := 0.0
		for k in kap.size():
			if v[k] < mv.x + KAPPA_REACH or v[k] > mv.y - KAPPA_REACH:
				continue
			if absf(kap[k]) > worst:
				worst = absf(kap[k])
				worst_at = v[k]
		if worst > 1e-4:
			var radius := 1.0 / worst
			var fold := maxf(float(pr["red_radius"]), hw + wmax + 1.0)
			if radius < fold - 0.25:
				issues.append(_issue("red", "radius", rid, stroke_point(s, worst_at),
					"CURVE TOO TIGHT (R %d M): SIDEWALK WOULD FOLD" % roundi(radius)))
			elif radius < float(pr["min_radius"]) - 0.5:
				issues.append(_issue("amber", "radius", rid, stroke_point(s, worst_at), "TIGHT CURVE (R %d M)" % roundi(radius)))
		# Kartenrand
		var bound := map_half - hw - wmax - MAP_MARGIN
		for p in (s["center"] as PackedVector2Array):
			if absf(p.x) > bound + 0.01 or absf(p.y) > bound + 0.01:
				issues.append(_issue("red", "bounds", rid, p, "OUTSIDE THE MAP"))
				break
		# Steigung
		if Terrain.active and Terrain.heights.size() == Terrain.SIZE * Terrain.SIZE:
			var g := _max_grade(s["center"] as PackedVector2Array)
			if float(g[0]) > float(pr["grade_red"]) + 0.005:
				issues.append(_issue("red", "grade", rid, g[1], "TOO STEEP (%d %%)" % roundi(float(g[0]) * 100.0)))
			elif float(g[0]) > float(pr["grade_amber"]):
				issues.append(_issue("amber", "grade", rid, g[1], "STEEP (%d %%)" % roundi(float(g[0]) * 100.0)))
	_validate_crossings()
	_validate_overlaps()


## Knoten des Sackgassen-Endes, dessen Rückversatz unter den Wendehammer gestaucht ist ("" sonst). Gleiche Bedingung
## wie road_graph._find_stubs (dort bekommt der Strich keine Fahrspuren) – ändert sich eine, die andere mitziehen.
func _short_dead_end(s: Dictionary) -> String:
	if bool(s["closed"]):
		return ""
	for key: String in ["node_a", "node_b"]:
		var j: Dictionary = junctions.get(str(s[key]), {})
		if j.is_empty() or int(j["kind"]) != END:
			continue
		var arms: Array = j["arms"]
		var corners: Array = j["corners"]
		if not arms.is_empty() and not corners.is_empty() \
				and float((arms[0] as Dictionary)["setback"]) + 1e-3 < float((corners[0] as Dictionary)["need_i"]):
			return str(s[key])
	return ""


## Mittellinien, die sich ohne Knoten schneiden (auch ein Strich mit sich selbst)
func _validate_crossings() -> void:
	var seen := {}
	for cell: Vector2i in _hash:
		var list: Array = _hash[cell]
		for x in list.size():
			var a: int = list[x]
			for y in range(x + 1, list.size()):
				var b: int = list[y]
				var sa := _seg_stroke[a]
				var sb := _seg_stroke[b]
				if sa == sb and absi(_seg_k[a] - _seg_k[b]) <= 1:
					continue
				if sa == sb and bool(strokes[sa]["closed"]) and absi(_seg_k[a] - _seg_k[b]) >= (strokes[sa]["center"] as PackedVector2Array).size() - 2:
					continue
				var key := Vector2i(mini(sa, sb), maxi(sa, sb))
				if seen.has(key):
					continue
				var hit: Variant = seg_cross(_seg_a[a], _seg_b[a], _seg_a[b], _seg_b[b])
				if hit == null:
					continue
				if _near_shared_node(sa, sb, hit, 0.5):
					continue
				seen[key] = true
				var rid: String = (strokes[sa]["roads"] as PackedStringArray)[0]
				issues.append(_issue("red", "cross", rid, hit,
					"ROAD CROSSES ITSELF" if sa == sb else "ROADS CROSS WITHOUT A JUNCTION"))


func _near_shared_node(sa: int, sb: int, p: Vector2, reach: float) -> bool:
	var a: Dictionary = strokes[sa]
	var b: Dictionary = strokes[sb]
	for n1: String in [a["node_a"], a["node_b"]]:
		if n1 == str(b["node_a"]) or n1 == str(b["node_b"]):
			if (node_pos.get(n1, Vector2.INF) as Vector2).distance_to(p) < reach:
				return true
	return false


## Gehweg eines Strichs reicht auf die Fahrbahn eines anderen (außerhalb gemeinsamer Kreuzungen)
func _validate_overlaps() -> void:
	var seen := {}
	for s: Dictionary in strokes:
		var hw: float = s["hw"]
		var walk: Vector2 = s["walk"]
		var reach := hw + maxf(walk.x, walk.y)
		var mv: Vector2 = s["mouth_v"]
		var x := mv.x + 1.0
		while x < mv.y - 1.0:
			var p := stroke_point(s, x)
			x += 3.0
			var cell := Vector2i(floori(p.x / HASH_CELL), floori(p.y / HASH_CELL))
			var foreign := false
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for idx: int in _hash.get(cell + Vector2i(dx, dz), []):
						if _seg_stroke[idx] != int(s["id"]):
							foreign = true
							break
			if not foreign:
				continue
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for idx: int in _hash.get(cell + Vector2i(dx, dz), []):
						var other := _seg_stroke[idx]
						if other == int(s["id"]):
							continue
						var key := Vector2i(mini(other, int(s["id"])), maxi(other, int(s["id"])))
						if seen.has(key):
							continue
						var o: Dictionary = strokes[other]
						var limit := reach + float(o["hw"]) - 0.05
						var q := Geometry2D.get_closest_point_to_segment(p, _seg_a[idx], _seg_b[idx])
						if q.distance_to(p) >= limit:
							continue
						if _in_shared_junction(s, o, p, reach + float(o["hw"]) + 2.0):
							continue
						seen[key] = true
						issues.append(_issue("red", "overlap", (s["roads"] as PackedStringArray)[0], p,
							"SIDEWALK OVERLAPS ANOTHER ROAD"))


func _in_shared_junction(a: Dictionary, b: Dictionary, p: Vector2, extra: float) -> bool:
	for n1: String in [a["node_a"], a["node_b"]]:
		if n1 == str(b["node_a"]) or n1 == str(b["node_b"]):
			var j: Dictionary = junctions.get(n1, {})
			var r := float(j.get("radius", 0.0)) + extra
			if (node_pos.get(n1, Vector2.INF) as Vector2).distance_to(p) < r:
				return true
	return false


## [größte Steigung über 6 m, Ort] entlang einer Linie (aktuelles Gelände)
static func _max_grade(line: PackedVector2Array) -> Array:
	var total := _length(line)
	var worst := 0.0
	var at := line[0] if not line.is_empty() else Vector2.ZERO
	var x := 0.0
	while x + 6.0 <= total:
		var a := _point_on(line, x)
		var b := _point_on(line, x + 6.0)
		var g := absf(Terrain.height_at(b.x, b.y) - Terrain.height_at(a.x, a.y)) / 6.0
		if g > worst:
			worst = g
			at = (a + b) * 0.5
		x += 3.0
	return [worst, at]


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Nächster Punkt auf einer Mittellinie: {stroke, v, point, tangent, side (+1 links / −1 rechts vom Strich, wie die
## Anker im Modell), distance, road, s (Bogenlänge auf der Straße ab ihrem a), road_side (+1 links von a->b der
## Straße)} – {} wenn keine bis max_dist
func stroke_at(p: Vector2, max_dist: float) -> Dictionary:
	var best := INF
	var best_idx := -1
	var best_q := Vector2.ZERO
	var r := Rect2(p, Vector2.ZERO).grow(max_dist)
	var seen := {}
	for cell in _cells_of(r):
		for idx: int in _hash.get(cell, []):
			if seen.has(idx):
				continue
			seen[idx] = true
			var q := Geometry2D.get_closest_point_to_segment(p, _seg_a[idx], _seg_b[idx])
			var d := q.distance_squared_to(p)
			if d < best:
				best = d
				best_idx = idx
				best_q = q
	if best_idx < 0 or sqrt(best) > max_dist:
		return {}
	var s: Dictionary = strokes[_seg_stroke[best_idx]]
	var k := _seg_k[best_idx]
	var v: PackedFloat32Array = s["v"]
	var at := v[k] + _seg_a[best_idx].distance_to(best_q)
	var t := (_seg_b[best_idx] - _seg_a[best_idx]).normalized()
	var side := 1 if (p - best_q).dot(Vector2(t.y, -t.x)) >= 0.0 else -1
	var rev := _road_rev_at(s, at)
	return {"stroke": int(s["id"]), "v": at, "point": best_q, "tangent": t, "side": side, "distance": sqrt(best),
		"road": road_at_v(s, at), "s": _road_s(s, at), "road_side": -side if rev else side}


## Rechteck, das nach einer Änderung dieser Knoten/Straßen neu gebaut werden muss (Striche samt Gehweg und Laternen,
## Kreuzungen samt ihren Armen). Auf der ALTEN und der NEUEN Geometrie aufrufen und vereinigen – gelöschte Elemente
## kennt nur die alte.
func dirty_rect(changed_nodes: PackedStringArray, changed_roads: PackedStringArray) -> Rect2:
	var out := Rect2()
	var have := false
	var touched := {}
	for rid in changed_roads:
		if road_stroke.has(rid):
			touched[int(road_stroke[rid])] = true
	for nid in changed_nodes:
		if junctions.has(nid):
			var j: Dictionary = junctions[nid]
			for arm: Dictionary in j["arms"]:
				touched[int(arm["stroke"])] = true
			var box := _bbox(j["poly"]) if (j["poly"] as PackedVector2Array).size() > 0 else Rect2(j["pos"], Vector2.ZERO)
			out = box if not have else out.merge(box)
			have = true
		elif node_pos.has(nid):
			var hit := stroke_at(node_pos[nid], 0.5)
			if not hit.is_empty():
				touched[int(hit["stroke"])] = true
			var box := Rect2(node_pos[nid], Vector2.ZERO)
			out = box if not have else out.merge(box)
			have = true
	for si: int in touched:
		var s: Dictionary = strokes[si]
		var box: Rect2 = s["bbox"]
		out = box if not have else out.merge(box)
		have = true
		for key: String in ["node_a", "node_b"]:
			var j: Dictionary = junctions.get(s[key], {})
			if not j.is_empty() and (j["poly"] as PackedVector2Array).size() > 0:
				out = out.merge(_bbox(j["poly"]))
	if not have:
		return Rect2()
	var grow := 0.0
	for s: Dictionary in strokes:
		var walk: Vector2 = s["walk"]
		grow = maxf(grow, float(s["hw"]) + maxf(walk.x, walk.y))
	return out.grow(maxf(grow, 6.5) + 8.0)


## Prüfung eines noch nicht eingefügten Strichs (Editor-Vorschau). pts = die geklickten Punkte samt Enden, sharp =
## Indizes in pts (Strg-Ecken). Lokal über das Suchraster, ohne das Netz neu zu bauen. Rote Einträge mit einer
## Knoten-id bieten im Editor MERGE INTO JUNCTION an. fields: eigener Querschnitt des Strichs ({"w", "walk"} wie
## CityModel.connect_stroke) statt der Vorgabe – Kartenrand, Faltradius und Gehweg-Überlappung rechnen damit.
func validate_stroke(model, pts: PackedVector2Array, sharp: PackedInt32Array, preset_name: String, fields := {}) -> Array:
	var out: Array = []
	if pts.size() < 2:
		return out
	var pr := preset(preset_name)
	if fields.has("w"):
		pr["w"] = float(fields["w"])
	if fields.has("walk"):
		var raw: Variant = fields["walk"]
		pr["walk"] = Vector2(float(raw), float(raw)) if raw is float or raw is int else _v2(raw, pr["walk"])
	var hw := float(pr["w"]) * 0.5
	var walk: Vector2 = pr["walk"]
	var wmax := maxf(walk.x, walk.y)
	var line := PackedVector2Array()
	if model is Object and (model as Object).has_method("sample_stroke"):
		var got: Variant = model.sample_stroke(pts, sharp, preset_name)
		if got is PackedVector2Array:
			line = got
	if line.size() < 2:
		line = sample_curve(pts, sharp, float(pr["min_radius"]))
	line = densify(dedupe(line, 1e-3), MAX_SEG)
	if line.size() < 2:
		return out
	var cum := _cum(line)
	var total := cum[cum.size() - 1]
	if total < 0.5:
		return out
	# 1. Kartenrand
	var bound := map_half - hw - wmax - MAP_MARGIN
	for p in line:
		if absf(p.x) > bound or absf(p.y) > bound:
			out.append(_issue("red", "bounds", "", p, "OUTSIDE THE MAP"))
			break
	# 2. Kurvenradius (Krümmung über ±1,5 m, Enden ausgenommen)
	var fr := _frame_arrays(line, false)
	var kap: PackedFloat32Array = fr[1]
	var worst := 0.0
	var worst_p := line[0]
	for k in kap.size():
		if cum[k] < KAPPA_REACH or cum[k] > total - KAPPA_REACH:
			continue
		if absf(kap[k]) > worst:
			worst = absf(kap[k])
			worst_p = line[k]
	if worst > 1e-4:
		var radius := 1.0 / worst
		var fold := maxf(float(pr["red_radius"]), hw + wmax + 1.0)
		if radius < fold - 0.25:
			out.append(_issue("red", "radius", "", worst_p, "CURVE TOO TIGHT (R %d M): SIDEWALK WOULD FOLD" % roundi(radius)))
		elif radius < float(pr["min_radius"]) - 0.5:
			out.append(_issue("amber", "radius", "", worst_p, "TIGHT CURVE (R %d M)" % roundi(radius)))
	# 3. Selbstkreuzung
	var own := _local_hash(line)
	var self_hit: Variant = null
	for cell: Vector2i in own:
		var list: Array = own[cell]
		for x in list.size():
			for y in range(x + 1, list.size()):
				var a: int = list[x]
				var b: int = list[y]
				if absi(a - b) <= 1:
					continue
				var hit: Variant = seg_cross(line[a], line[a + 1], line[b], line[b + 1])
				if hit != null and not ((hit as Vector2).distance_to(line[0]) < 0.5 and (hit as Vector2).distance_to(line[line.size() - 1]) < 0.5):
					self_hit = hit
					break
			if self_hit != null:
				break
		if self_hit != null:
			break
	if self_hit != null:
		out.append(_issue("red", "cross", "", self_hit, "STREET CROSSES ITSELF – DRAW A LOOP INSTEAD"))
	# 4. Enden: an Knoten (4 m) oder auf eine Mittellinie (halbe Breite + 1 m)
	var joints: Array = []
	for end in 2:
		var e := line[0] if end == 0 else line[line.size() - 1]
		var probe := minf(ARM_PROBE, total * 0.25)
		var q := _point_on(line, probe) if end == 0 else _point_on(line, total - probe)
		var dir := (q - e).normalized()
		var nid := _nearest_node(e, 4.0)
		if nid != "":
			var smallest := 180.0
			for d: Vector2 in _node_dirs(nid):
				smallest = minf(smallest, rad_to_deg(absf(dir.angle_to(d))))
			_angle_issue(out, pr, smallest, node_pos[nid])
			joints.append({"at": 0.0 if end == 0 else total, "pos": node_pos[nid], "node": nid})
			continue
		var hit := stroke_at(e, 12.0)
		if not hit.is_empty() and float(hit["distance"]) <= float(strokes[int(hit["stroke"])]["hw"]) + 1.0:
			var t: Vector2 = hit["tangent"]
			_angle_issue(out, pr, rad_to_deg(acos(clampf(absf(dir.dot(t)), 0.0, 1.0))), hit["point"])
			_spacing_issue(out, pr, int(hit["stroke"]), float(hit["v"]), hit["point"])
			joints.append({"at": 0.0 if end == 0 else total, "pos": hit["point"], "node": ""})
	# 5. Kreuzungen mit bestehenden Straßen (werden X-Kreuzungen)
	var crossed := {}
	for k in line.size() - 1:
		for cell in _cells_of(Rect2(line[k], Vector2.ZERO).expand(line[k + 1])):
			for idx: int in _hash.get(cell, []):
				if crossed.has(Vector2i(k, idx)):
					continue
				crossed[Vector2i(k, idx)] = true
				var hit: Variant = seg_cross(line[k], line[k + 1], _seg_a[idx], _seg_b[idx])
				if hit == null:
					continue
				var x: Vector2 = hit
				if x.distance_to(line[0]) < 1.0 or x.distance_to(line[line.size() - 1]) < 1.0:
					continue   # Ende auf einer Straße: schon unter 4.
				var known := false
				for jt: Dictionary in joints:
					if (jt["pos"] as Vector2).distance_to(x) < 1.0:
						known = true   # derselbe Schnitt, an einer Segmentgrenze doppelt gefunden
						break
				if known:
					continue
				var si := _seg_stroke[idx]
				var s: Dictionary = strokes[si]
				var t := (_seg_b[idx] - _seg_a[idx]).normalized()
				var dir := (line[k + 1] - line[k]).normalized()
				_angle_issue(out, pr, rad_to_deg(acos(clampf(absf(dir.dot(t)), 0.0, 1.0))), x)
				var at_v := float((s["v"] as PackedFloat32Array)[_seg_k[idx]]) + _seg_a[idx].distance_to(x)
				_spacing_issue(out, pr, si, at_v, x)
				joints.append({"at": cum[k] + line[k].distance_to(x), "pos": x, "node": ""})
	# 6. Abstände der neuen Kreuzungen entlang des Strichs
	joints.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["at"]) < float(q["at"]))
	for i in range(1, joints.size()):
		var a: Dictionary = joints[i - 1]
		var b: Dictionary = joints[i]
		var gap := float(b["at"]) - float(a["at"])
		if gap < 0.5:
			continue
		var id := str(a["node"]) if str(a["node"]) != "" else str(b["node"])
		var where: Vector2 = ((a["pos"] as Vector2) + (b["pos"] as Vector2)) * 0.5
		if gap < NODE_GAP_RED:
			out.append(_issue("red", "spacing", id, where, "JUNCTIONS TOO CLOSE (%d M): MERGE INTO JUNCTION" % roundi(gap)))
		elif gap < float(pr["link_amber"]):
			out.append(_issue("amber", "spacing", id, where, "SHORT LINK: ONLY 1 CAR WAITS HERE"))
	# 7. Gehweg reicht auf eine andere Fahrbahn (außerhalb der Anschlüsse)
	var overlap_done := false
	var x := 1.0
	while x < total - 1.0 and not overlap_done:
		var p := _point_on(line, x)
		x += 2.0
		var near_joint := false
		for jt: Dictionary in joints:
			if absf(float(jt["at"]) - (x - 2.0)) < 2.0 * (hw + wmax) + 6.0:
				near_joint = true
				break
		if near_joint:
			continue
		var hit := stroke_at(p, hw + wmax + 12.0)
		if hit.is_empty():
			continue
		var o: Dictionary = strokes[int(hit["stroke"])]
		var o_walk: Vector2 = o["walk"]
		var limit := maxf(hw + wmax + float(o["hw"]), float(o["hw"]) + maxf(o_walk.x, o_walk.y) + hw)
		if float(hit["distance"]) < limit - 0.05:
			out.append(_issue("red", "overlap", str(hit["road"]), p, "SIDEWALK OVERLAPS ANOTHER ROAD"))
			overlap_done = true
	# 8. Steigung
	if Terrain.active and Terrain.heights.size() == Terrain.SIZE * Terrain.SIZE:
		var g := _max_grade(line)
		if float(g[0]) > float(pr["grade_red"]) + 0.005:
			out.append(_issue("red", "grade", "", g[1], "TOO STEEP (%d %%)" % roundi(float(g[0]) * 100.0)))
		elif float(g[0]) > float(pr["grade_amber"]):
			out.append(_issue("amber", "grade", "", g[1], "STEEP (%d %%)" % roundi(float(g[0]) * 100.0)))
	var reds: Array = []
	var ambers: Array = []
	for issue: Dictionary in out:
		if str(issue["severity"]) == "red":
			reds.append(issue)
		else:
			ambers.append(issue)
	reds.append_array(ambers)
	return reds


static func _angle_issue(out: Array, pr: Dictionary, deg: float, pos: Vector2) -> void:
	if deg < float(pr["min_angle_red"]):
		out.append(_issue("red", "angle", "", pos, "ANGLE TOO SHARP (%d°)" % roundi(deg)))
	elif deg < float(pr["min_angle_amber"]):
		out.append(_issue("amber", "angle", "", pos, "ACUTE JUNCTION (%d°)" % roundi(deg)))


## Neue Kreuzung bei v auf Strich si: Abstand zu den Endknoten des Strichs (Kreuzung, Sackgasse, Übergang)
func _spacing_issue(out: Array, pr: Dictionary, si: int, at_v: float, pos: Vector2) -> void:
	var s: Dictionary = strokes[si]
	if bool(s["closed"]):
		return
	var total: float = s["length"]
	for key: String in ["node_a", "node_b"]:
		var nid: String = s[key]
		var j: Dictionary = junctions.get(nid, {})
		if j.is_empty():
			continue
		var d := at_v if key == "node_a" else total - at_v
		if d < NODE_GAP_RED:
			out.append(_issue("red", "spacing", nid, pos, "TOO CLOSE TO A JUNCTION (%d M): MERGE INTO JUNCTION" % roundi(d)))
		elif d < float(pr["link_amber"]) and int(j["kind"]) == JUNCTION:
			out.append(_issue("amber", "spacing", nid, pos, "SHORT LINK: ONLY 1 CAR WAITS HERE"))


func _nearest_node(p: Vector2, reach: float) -> String:
	var best := ""
	var best_d := reach
	for nid: String in node_pos:
		var d := (node_pos[nid] as Vector2).distance_to(p)
		if d <= best_d:
			best_d = d
			best = nid
	return best


## Richtungen der Straßen, die einen Knoten verlassen
func _node_dirs(nid: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if junctions.has(nid):
		for arm: Dictionary in junctions[nid]["arms"]:
			out.append(arm["dir"])
		return out
	var hit := stroke_at(node_pos.get(nid, Vector2.ZERO), 0.5)
	if not hit.is_empty():
		var t: Vector2 = hit["tangent"]
		out.append(t)
		out.append(-t)
	return out


static func _local_hash(line: PackedVector2Array) -> Dictionary:
	var out := {}
	for k in line.size() - 1:
		for cell in _cells_of(Rect2(line[k], Vector2.ZERO).expand(line[k + 1])):
			if not out.has(cell):
				out[cell] = []
			(out[cell] as Array).append(k)
	return out


# ==============================================================================
#  STRICH-HILFEN (öffentlich: Netze, Verkehr, Gelände)
# ==============================================================================

static func stroke_point(s: Dictionary, x: float) -> Vector2:
	var v: PackedFloat32Array = s["v"]
	var c: PackedVector2Array = s["center"]
	if c.size() < 2:
		return c[0] if not c.is_empty() else Vector2.ZERO
	var k := _locate(v, x)
	var f := clampf((x - v[k]) / maxf(v[k + 1] - v[k], 1e-9), 0.0, 1.0)
	return c[k].lerp(c[k + 1], f)


## Normale (rechts, Länge 1) bei v = x – zwischen den Ecken-Normalen gemittelt
static func stroke_normal(s: Dictionary, x: float) -> Vector2:
	var v: PackedFloat32Array = s["v"]
	var nor: PackedVector2Array = s["normals"]
	if nor.size() < 2:
		return nor[0] if not nor.is_empty() else Vector2.DOWN
	var k := _locate(v, x)
	var f := clampf((x - v[k]) / maxf(v[k + 1] - v[k], 1e-9), 0.0, 1.0)
	var n := nor[k].lerp(nor[k + 1], f)
	return n.normalized() if n.length_squared() > 1e-8 else nor[k]


static func stroke_tangent(s: Dictionary, x: float) -> Vector2:
	var v: PackedFloat32Array = s["v"]
	var c: PackedVector2Array = s["center"]
	if c.size() < 2:
		return Vector2.RIGHT
	var k := _locate(v, x)
	return (c[k + 1] - c[k]).normalized()


static func stroke_kappa(s: Dictionary, x: float) -> float:
	var v: PackedFloat32Array = s["v"]
	var kap: PackedFloat32Array = s["kappa"]
	if kap.size() < 2:
		return 0.0
	var k := _locate(v, x)
	var f := clampf((x - v[k]) / maxf(v[k + 1] - v[k], 1e-9), 0.0, 1.0)
	return lerpf(kap[k], kap[k + 1], f)


## Straßen-id bei v = x
static func road_at_v(s: Dictionary, x: float) -> String:
	var ids: PackedStringArray = s["roads"]
	var rv: PackedFloat32Array = s["road_v"]
	for i in ids.size():
		if x <= rv[i + 1] + 1e-4 or i == ids.size() - 1:
			return ids[i]
	return ids[0] if not ids.is_empty() else ""


static func _road_index(s: Dictionary, x: float) -> int:
	var ids: PackedStringArray = s["roads"]
	var rv: PackedFloat32Array = s["road_v"]
	for i in ids.size():
		if x <= rv[i + 1] + 1e-4:
			return i
	return maxi(ids.size() - 1, 0)


static func _road_rev_at(s: Dictionary, x: float) -> bool:
	var rev: PackedByteArray = s["road_rev"]
	return rev.size() > 0 and rev[_road_index(s, x)] == 1


## Bogenlänge auf der Straße (ab IHREM a) bei Strich-v = x
static func _road_s(s: Dictionary, x: float) -> float:
	var i := _road_index(s, x)
	var rv: PackedFloat32Array = s["road_v"]
	if rv.size() < 2:
		return x
	var local := clampf(x - rv[i], 0.0, rv[i + 1] - rv[i])
	return (rv[i + 1] - rv[i]) - local if _road_rev_at(s, x) else local


static func _locate(v: PackedFloat32Array, x: float) -> int:
	return clampi(v.bsearch(x, true) - 1, 0, maxi(v.size() - 2, 0))


# ==============================================================================
#  VORGABEN UND MODELL-ZUGRIFF (duck typing: CityModel oder ein Wörterbuch mit denselben Feldern)
# ==============================================================================

static func presets_of(model) -> Dictionary:
	var consts := _consts(model)
	var got: Variant = consts.get("PRESETS", {})
	return got if got is Dictionary and not (got as Dictionary).is_empty() else {"street": STREET}


## Vorgabe mit allen Schlüsseln (fehlende aus STREET)
func preset(preset_name: String) -> Dictionary:
	var src: Dictionary = _presets if not _presets.is_empty() else {"street": STREET}
	var got: Variant = src.get(preset_name, src.get("street", STREET))
	var out: Dictionary = STREET.duplicate()
	if got is Dictionary:
		out.merge(got, true)
	return out


static func _consts(model) -> Dictionary:
	if model is Object:
		var script: Variant = (model as Object).get_script()
		if script is Script:
			return (script as Script).get_script_constant_map()
	return {}


static func _mget(model, key: String, fallback: Variant) -> Variant:
	if model is Dictionary:
		return (model as Dictionary).get(key, fallback)
	if model is Object:
		var got: Variant = (model as Object).get(key)
		return fallback if got == null else got
	return fallback


static func _has_flag(flags: Variant, flag_name: String, bit: int) -> bool:
	if flags is int:
		return (int(flags) & bit) != 0
	if flags is Array or flags is PackedStringArray:
		for f: Variant in flags:
			if str(f) == flag_name:
				return true
	return false


## Punkte vor den Haustüren aus dem Modell (0,5 m vor der Mitte der Türwand – wie HouseBuilder.door_point)
static func _door_points(model) -> PackedVector2Array:
	var out := PackedVector2Array()
	var houses: Variant = _mget(model, "houses", {})
	if not (houses is Dictionary):
		return out
	for id: Variant in _sorted_keys(houses):
		var h: Variant = houses[id]
		if h is Dictionary:
			var r := house_rect(h)
			out.append(r["door"])
	return out


## Grundriss eines Hauses wie house_builder.gd (Phase 1: Drehung in 90°-Stufen): {rect: Rect2, center, door_dir,
## door (0,5 m vor der Türwand), facade (Mitte der Türwand), front: float, depth: float}
static func house_rect(h: Dictionary) -> Dictionary:
	var p := _v2(h.get("p", Vector2.ZERO), Vector2.ZERO)
	var size_v: Variant = h.get("size", Vector3(8.0, 0.0, 12.0))
	var size := Vector3(8.0, 0.0, 12.0)
	if size_v is Vector3:
		size = size_v
	elif size_v is Array and (size_v as Array).size() >= 3:
		size = Vector3(float(size_v[0]), float(size_v[1]), float(size_v[2]))
	var front := clampf(size.x, 3.4, 200.0)
	var depth := clampf(size.z, 2.6, 200.0)
	var door: Variant = h.get("door", {})
	var side := int((door as Dictionary).get("side", 0)) if door is Dictionary else 0
	var world_side := posmod(side + posmod(roundi(float(h.get("yaw", 0.0)) / 90.0), 4), 4)
	var normals := [Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0)]
	var n: Vector2 = normals[world_side]
	var ext := Vector2(front, depth) if world_side % 2 == 0 else Vector2(depth, front)
	return {"rect": Rect2(p - ext * 0.5, ext), "center": p, "door_dir": n, "door": p + n * (depth * 0.5 + 0.5),
		"facade": p + n * (depth * 0.5), "front": front, "depth": depth}


# ==============================================================================
#  ALLGEMEINE 2D-HILFEN
# ==============================================================================

static func _rn(t: Vector2) -> Vector2:
	return Vector2(-t.y, t.x)


static func signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## Einfaches Polygon mit positiver Fläche (keine Selbstschnitte)?
static func is_simple_ccw(poly: PackedVector2Array) -> bool:
	var n := poly.size()
	if n < 3 or signed_area(poly) <= 1e-6:
		return false
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		for j in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			var c := poly[j]
			var d := poly[(j + 1) % n]
			if seg_cross(a, b, c, d) != null:
				return false
	return true


## Schnittpunkt zweier Strecken oder null. Anders als Geometry2D.segment_intersects_segment meldet sie fast kollineare,
## sich NICHT berührende Strecken nicht als Schnitt (die Engine tut das bei |Querabstand| < 1e-5 – bei dicht
## abgetasteten Mittellinien ständig). Parallele/kollineare Paare gelten als schnittfrei.
static func seg_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Variant:
	var r := b - a
	var q := d - c
	var den := r.cross(q)
	var scale := r.length() * q.length()
	if scale < 1e-12 or absf(den) <= 1e-7 * scale:
		return null
	var w := c - a
	var t := w.cross(q) / den
	var u := w.cross(r) / den
	if t < -1e-9 or t > 1.0 + 1e-9 or u < -1e-9 or u > 1.0 + 1e-9:
		return null
	return a + r * t


static func _length(line: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, line.size()):
		l += line[i - 1].distance_to(line[i])
	return l


static func _cum(line: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(line.size())
	var acc := 0.0
	for i in line.size():
		if i > 0:
			acc += line[i - 1].distance_to(line[i])
		out[i] = acc
	return out


static func _point_on(line: PackedVector2Array, x: float) -> Vector2:
	if line.size() < 2:
		return line[0] if not line.is_empty() else Vector2.ZERO
	var acc := 0.0
	for i in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		if acc + l >= x or i == line.size() - 2:
			return line[i].lerp(line[i + 1], clampf((x - acc) / maxf(l, 1e-9), 0.0, 1.0))
		acc += l
	return line[line.size() - 1]


static func _reversed(line: PackedVector2Array) -> PackedVector2Array:
	var out := line.duplicate()
	out.reverse()
	return out


static func dedupe(line: PackedVector2Array, eps: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > eps:
			out.append(p)
	if out.size() == 1 and line.size() > 1:
		out.append(line[line.size() - 1])
	return out


static func densify(line: PackedVector2Array, max_seg: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		if i == 0:
			out.append(line[0])
			continue
		var a := line[i - 1]
		var b := line[i]
		var steps := maxi(1, ceili(a.distance_to(b) / max_seg))
		for k in range(1, steps + 1):
			out.append(a.lerp(b, float(k) / steps) if k < steps else b)
	return out


static func _bbox(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


static func _sorted_keys(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort()
	return keys


static func _v2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Vector2i:
		return Vector2(value)
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


static func _v2i(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Vector2:
		return Vector2i(roundi((value as Vector2).x), roundi((value as Vector2).y))
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return fallback


static func _issue(severity: String, kind: String, id: String, pos: Vector2, text: String) -> Dictionary:
	return {"severity": severity, "kind": kind, "id": id, "pos": pos, "text": text}


## Eigene Abtastung (nur Rückfall – das Modell tastet selbst ab): centripetales Catmull-Rom durch ctrl, an den
## Indizes in sharp eine Ecke, auf min_radius ausgerundet. Höchstens 2 cm Pfeilhöhe, Segmente ≤ 3 m.
static func sample_curve(ctrl: PackedVector2Array, sharp: PackedInt32Array, min_radius := 12.0) -> PackedVector2Array:
	var pts := dedupe(ctrl, 1e-3)
	if pts.size() < 2:
		return pts
	var corners := {}
	for i in sharp:
		if i > 0 and i < pts.size() - 1:
			corners[i] = true
	# Abschnitte zwischen Ecken je als eigene Spline
	var out := PackedVector2Array()
	var corner_idx := PackedInt32Array()
	var start := 0
	for i in range(1, pts.size()):
		if corners.has(i) or i == pts.size() - 1:
			var part := pts.slice(start, i + 1)
			var sampled := _cr_run(part)
			for k in sampled.size():
				if k == 0 and not out.is_empty():
					continue
				out.append(sampled[k])
			if corners.has(i):
				corner_idx.append(out.size() - 1)
			start = i
	# Ecken ausrunden (von hinten, damit die Indizes stimmen)
	for ci in range(corner_idx.size() - 1, -1, -1):
		out = _fillet_vertex(out, corner_idx[ci], min_radius)
	return densify(out, MAX_SEG)


static func _cr_run(p: PackedVector2Array) -> PackedVector2Array:
	var n := p.size()
	var out := PackedVector2Array([p[0]])
	if n == 2:
		out.append(p[1])
		return out
	for i in n - 1:
		var p0 := p[i - 1] if i > 0 else p[0] * 2.0 - p[1]
		var p1 := p[i]
		var p2 := p[i + 1]
		var p3 := p[i + 2] if i + 2 < n else p[n - 1] * 2.0 - p[n - 2]
		var t0 := 0.0
		var t1 := t0 + maxf(sqrt(p0.distance_to(p1)), 1e-3)
		var t2 := t1 + maxf(sqrt(p1.distance_to(p2)), 1e-3)
		var t3 := t2 + maxf(sqrt(p2.distance_to(p3)), 1e-3)
		var steps := clampi(ceili(p1.distance_to(p2) / 0.5), 1, 400)
		var run := PackedVector2Array([p1])
		for k in range(1, steps + 1):
			var t := lerpf(t1, t2, float(k) / steps)
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			run.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)) if k < steps else p2)
		# ausdünnen: höchstens 2 cm Abweichung, höchstens 3 m je Segment
		var anchor := 0
		var j := 2
		while j < run.size():
			var bad := run[anchor].distance_to(run[j]) > MAX_SEG
			if not bad:
				for m in range(anchor + 1, j):
					if Geometry2D.get_closest_point_to_segment(run[m], run[anchor], run[j]).distance_to(run[m]) > 0.02:
						bad = true
						break
			if bad:
				out.append(run[j - 1])
				anchor = j - 1
			j += 1
		out.append(run[run.size() - 1])
	return dedupe(out, 1e-3)


## Ecke k einer Linie durch einen Kreisbogen (Radius r, Tangentenlänge höchstens 45 % der Nachbarstrecken) ersetzen
static func _fillet_vertex(line: PackedVector2Array, k: int, r: float) -> PackedVector2Array:
	if k <= 0 or k >= line.size() - 1:
		return line
	var p := line[k]
	var din := (p - line[k - 1]).normalized()
	var dout := (line[k + 1] - p).normalized()
	var turn := din.angle_to(dout)
	if absf(turn) < 0.01 or absf(turn) > PI - 0.01:
		return line
	var head := line.slice(0, k + 1)
	var tail := line.slice(k)
	var head_len := _length(head)
	var tail_len := _length(tail)
	var tl := minf(r * tan(absf(turn) * 0.5), 0.45 * minf(head_len, tail_len))
	var radius := tl / tan(absf(turn) * 0.5)
	var e_in := _point_on(head, head_len - tl)
	var e_out := _point_on(tail, tl)
	var center := e_in + din.rotated(signf(turn) * PI * 0.5) * radius
	# alles bis e_in behalten, dann der Bogen, dann ab e_out
	var out := PackedVector2Array([head[0]])
	var acc := 0.0
	for i in range(1, head.size()):
		acc += head[i - 1].distance_to(head[i])
		if acc >= head_len - tl - 1e-4:
			break
		out.append(head[i])
	out.append(e_in)
	var a0 := (e_in - center).angle()
	var steps := maxi(2, ceili(absf(turn) / ARC_STEP))
	for s in range(1, steps):
		out.append(center + Vector2.from_angle(a0 + turn * float(s) / steps) * radius)
	out.append(e_out)
	acc = 0.0
	for i in range(1, tail.size()):
		acc += tail[i - 1].distance_to(tail[i])
		if acc > tl + 1e-3:
			out.append(tail[i])
	return dedupe(out, 1e-3)
