extends RefCounted
## freeform_flight_net.gd – FREIE KARTE (city.base = "freeform"): das Flugnetz der Polizeistreife (police_drones.gd)
## über dem SELBST GEZEICHNETEN Straßennetz. In der Rasterstadt fliegt die Streife von Kreuzung zu Kreuzung über den
## 66-m-Straßen (police_drones._next_step). Über einer gezeichneten Stadt gibt es diese Kreuzungen nicht – die Streife
## flöge Rasterlinien ins Leere, quer durch die Häuser. Darum entsteht hier aus RoadGeometry (Striche = Mittellinien
## samt Kurven, Kreuzungen, Sackgassen) ein eigenes Netz. Kein Node; Physik nur beim einmaligen Abtasten.
## Geladen wird die Datei über FreeformRuntime.script_of (load statt preload): Fehlt sie oder parst sie nicht, bleibt
## die Rasterstadt unberührt – dort fragt police_drones.gd sie nie an.
##
##   SPUREN     je Strich zwei Flugspuren: Mittellinie + Normale · Versatz DES STRICHS (edge_off), also rechts der
##              Flugrichtung wie im Raster – Gegenläufer ziehen aneinander vorbei. Der Versatz folgt der Fahrbahnbreite wie
##              im Raster (dort POLICE_DRONE_LANE_OFFSET = halbe halbe Fahrbahn): 9-m-Straße 2,25, 6-m-Straße 1,545 (halbe
##              Wagenbreite + 0,1 – zwei Gegenläufer streifen sich nicht). Vorher galt der Rasterwert für jede Straße
##              (roads_plan §4 Etappe 1). Dazu je Strich die halbe Fahrbahn und die Bodenspur (police_landing).
##              Die Kurven sind die Stützpunkte der Mittellinie
##              selbst (höchstens 3 m, RoadGeometry.MAX_SEG): Die Streife fliegt jede gezeichnete Kurve mit.
##   KNOTEN     die Knoten aus RoadGeometry.junctions (Kreuzung, Sackgasse, Übergang). Geschlossene Ringe ohne
##              Kreuzung haben keinen – dort kreist die Streife einfach.
##   ROUTE      je Streife eine laufende Punktkette (Route): die aktuelle Spur und die nächsten, an den Knoten um TRIM
##              gekürzt – die Sehne quer über die Kreuzung IST der Abbiegebogen. Gelenkt wird wie ein Fahrer mit Blick
##              LOOKAHEAD voraus: police_drones._fly bekommt diesen Punkt als waypoint und dreht mit TURN_RATE hin.
##   ABBIEGEN   geradeaus 0,6, sonst je 0,2 (wie _next_step im Raster), Kehrtwende nur, wo es nicht weitergeht.
##   WENDEN     am Sackgassenende eine Wendeschleife IN DER LUFT um die Mitte des Wendehammers: Radius nach Abtastung
##              4,5 / 3,5 / 2,6 m, sonst eine Pirouette von Spur zu Gegenspur (Halbkreis 1,2 m). Mit Tempobremse (cap).
##   EINSATZ    plan_goal: Dijkstra vom Tatort über das Netz; an jedem Knoten gewinnt der Arm, der näher heranführt.
##              Ist die Luft frei, fliegt sie DIREKT (police_drones prüft das mit einer Kugel, go_direct).
##   ABTASTEN   einmal, sobald der Physikraum antwortet: Strahlen in Flughöhe entlang jeder Mittellinie (quer
##              ±PROBE_SIDE, hoch/tief ±PROBE_LIFT – dieselben Maße wie police_drones._probe_segment). Versperrte
##              Striche fallen aus dem Netz, Sackgassen bekommen den größten freien Schleifenradius.
##
## KONVENTION wie RoadGeometry: Punkte sind Vector2(x, z); rechts von t ist Vector2(−t.y, t.x).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")

const MODE_NET := 0                 # folgt der Punktkette auf dem Netz
const MODE_DIRECT := 1              # fliegt gerade auf einen Punkt zu (Einsatz bei freier Luft, Rückkehr ins Netz)

const TRIM := 4.0                   # Spuren an Kreuzungen/Übergängen um so viel kürzen: die Sehne ist der Bogen
const TRIM_SHARE := 0.4             # ... höchstens diesen Anteil der Spur (kurze Stummel behalten ihre Mitte)
const LOOKAHEAD := 6.0              # Lenkpunkt so weit voraus (police_drones.ARRIVE = 5,5: der Punkt bleibt davor)
const AHEAD := 30.0                 # so viel Kette hält die Route vorrätig
const CAP_REACH := 10.0             # Tempobremse so weit im Voraus beachten (6 m/s -> 4 m/s braucht ~4 m)
const REJOIN := 6.0                 # weiter als das von der Kette weg (nach Gefecht, Eingriff): zurück ins Netz
const JOIN_AHEAD := 8.0             # Einstiegspunkt so weit voraus: sie fädelt flach und vorwärts ein
## Direktflug: so nah am Ziel wechselt sie ins Netz – aber nur, wenn sie höchstens JOIN_LATERAL neben der Spur ist
## (oder fast am Punkt). GEMESSEN im ersten Testlauf: Wer erst 3 m vor dem Punkt quer zur Spur umschaltet, schwingt
## bei 6 m/s und TURN_RATE 1,15 rad/s gut 5 m über die Spur hinaus – bis über den Gehweg an die Reihenhäuser.
const ARRIVE_DIRECT := 8.0
const JOIN_LATERAL := 3.0
const ARRIVE_FORCE := 2.0
const LOOP_RADII := [4.5, 3.5, 2.6] # Wendeschleife: Wendehammer 6 m (hw 3 + BULB_EXTRA 3), halbe Wagendiagonale 2,56
## Pirouette (keine Schleife frei): Halbkreis genau von Spur zu Gegenspur – Radius = Spurversatz des Strichs an der Sackgasse
## (edge_off). Die feste 1,2 hier folgte einer Änderung des Versatzes nicht mit (skalierte Flugstreife: 1,55, scale_plan
## §2.5); PIROUETTE bleibt nur als Rückfall vor dem ersten build.
const PIROUETTE := 1.2
const LOOP_STEP := 15.0             # Grad je Schleifenpunkt (bei 4,5 m knapp 1,2 m Abstand)
const LOOP_LEAD := 2.0              # Spur endet so viel vor dem Schleifeneintritt (sanfter Schwenk nach außen)
const PROBE_STEP := 4.0             # Abtastschritt entlang der Mittellinie: Sehnenfehler bei R 12 m unter 0,2 m
const PROBE_RING := 16              # Sehnen je Schleifenring
## Halbe Wagenbreite der Flugstreife aus VehicleBuilder.TYPES: im Original 1,11 (2,22 m), seit die Wagen gleichmäßig größer
## sind (vehicle_builder.CAR_SCALE, Streife × 1,30) 1,44 – die Ringprüfung der Wendeschleifen (_ring_free) misst damit.
const BODY_HALF: float = float(VehicleBuilder.TYPES["police"]["width"]) * 0.5
## Halbe Fahrbahn der Rasterstadt: build(geo, lane_offset) bekommt den Rasterversatz (Config.POLICE_DRONE_LANE_OFFSET) und
## rechnet ihn je Strich im Verhältnis seiner halben Fahrbahn um.
const GRID_HW: float = (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
const OFF_MIN: float = BODY_HALF + 0.1   # Gegenläufer mindestens 0,2 m auseinander (6-m-Straße: 1,545)
const HASH_CELL := 16.0
const NEAR_REACH := 32.0            # nächster Netzpunkt: erst in diesem Umkreis suchen, dann überall
const SPOT_STEP := 10.0             # Einsetzpunkte alle 10 m ...
const SPOT_CLEAR := 8.0             # ... nicht näher als 8 m am Knoten
const SPAWN_SPACING := 60.0         # wie im Raster: die Streifen sollen nicht im Rudel starten
const GOAL_NEAR := 25.0             # so nah am Tatort gilt er als erreicht; danach streift sie um ihn herum


## Laufende Route einer Streife. Die Ketten werden NUR über die eigenen Methoden verändert (add/clear/compact):
## Gepackte Felder eines fremden Objekts über obj.feld.append() zu ändern, ist in GDScript nicht verlässlich.
class Route:
	var pts := PackedVector2Array()     # Punktkette voraus (Flugspur, schon versetzt)
	var cum := PackedFloat32Array()     # Bogenlänge je Punkt
	var cap := PackedFloat32Array()     # Höchsttempo je Punkt (m/s, INF = keines) – Wendeschleife
	var seg := 0                        # aktuelles Segment pts[seg] -> pts[seg + 1]
	var tail := -1                      # zuletzt angehängte Spur: an ihrem Endknoten fällt die nächste Wahl
	var mode := 0                       # MODE_NET / MODE_DIRECT
	var target := Vector2.ZERO          # Lenkpunkt (police_drones: d.waypoint)
	var slow := INF                     # Höchsttempo gerade jetzt
	var off := 0.0                      # Abstand zur eigenen Kette (Direktflug: 0) – police_drones prüft ab 2 m Freiraum
	var axis := Vector2.RIGHT          # Straßenrichtung unter ihr (Achse fürs Umkreisen im Gefecht)
	var direct := Vector2.ZERO          # Direktflug: Ziel
	var direct_goal := false            # ... zum Tatort (true) oder zurück ins Netz (false)
	var join_lane := -1                # ... und wo sie danach ins Netz einfädelt
	var join_s := 0.0
	var hold := 0.0                     # Direktflug: Mindesthöhe (Weltkoordinate, 0 = Streifenflughöhe)
	var alert := false                  # Einsatz läuft (police_drones setzt es je Bild aus alert_time)
	var reached := false                # Tatort in diesem Einsatz schon erreicht (dann kein Direktflug mehr)
	var check := 0.0                    # Sekunden bis zur nächsten Luftprüfung für den Direktflug
	var goal := Vector2.ZERO            # Tatort auf dem Netz
	var goal_edge := -1
	var goal_along := 0.0               # Abstand des Tatorts vom Anfang (node_a) seines Strichs
	var goal_lane := -1
	var goal_s := 0.0
	var goal_dist: Dictionary = {}      # Knoten -> Meter zum Tatort (Dijkstra, von allen Streifen geteilt, nur gelesen)
	var loops := 0                      # geflogene Wendeschleifen (Statistik)
	var turns := 0                      # Abzweige mit Wahl (Statistik)

	func clear() -> void:
		pts = PackedVector2Array()
		cum = PackedFloat32Array()
		cap = PackedFloat32Array()
		seg = 0

	func add(p: Vector2, limit: float) -> void:
		var n := pts.size()
		if n > 0:
			var d := pts[n - 1].distance_to(p)
			if d < 0.2:
				cap[n - 1] = minf(cap[n - 1], limit)
				return
			cum.append(cum[n - 1] + d)
		else:
			cum.append(0.0)
		pts.append(p)
		cap.append(limit)

	func length() -> float:
		return cum[cum.size() - 1] if not cum.is_empty() else 0.0

	func point_at(s: float) -> Vector2:
		var n := pts.size()
		if n == 0:
			return Vector2.ZERO
		var k := seg
		while k < n - 1 and cum[k + 1] < s:
			k += 1
		if k >= n - 1:
			return pts[n - 1]
		var f := clampf((s - cum[k]) / maxf(cum[k + 1] - cum[k], 1e-6), 0.0, 1.0)
		return pts[k].lerp(pts[k + 1], f)

	## Abgeflogenes abschneiden, damit die Kette nicht endlos wächst
	func compact() -> void:
		if seg < 48:
			return
		var cut := seg - 1
		var base := cum[cut]
		pts = pts.slice(cut)
		cap = cap.slice(cut)
		var rest := cum.slice(cut)
		for i in rest.size():
			rest[i] -= base
		cum = rest
		seg -= cut


var offset := PIROUETTE   # Rasterversatz aus build (Config.POLICE_DRONE_LANE_OFFSET) – je Strich gilt edge_off
# --- Spuren (2e = Strich e von node_a nach node_b, 2e + 1 zurück) ---
var lane_pts: Array[PackedVector2Array] = []
var lane_cum: Array[PackedFloat32Array] = []
var lane_len := PackedFloat32Array()
var lane_from := PackedStringArray()   # "" = geschlossener Ring
var lane_to := PackedStringArray()
var lane_ok := PackedByteArray()       # 0 = beim Abtasten versperrt
# --- Striche ---
var edge_center: Array[PackedVector2Array] = []
var edge_normals: Array[PackedVector2Array] = []
var edge_len := PackedFloat32Array()
var edge_a := PackedStringArray()
var edge_b := PackedStringArray()
var edge_closed := PackedByteArray()
var edge_off := PackedFloat32Array()      # Flugspurversatz je Strich (rechts der Flugrichtung)
var edge_hw := PackedFloat32Array()       # halbe Fahrbahn je Strich
var edge_ground := PackedVector2Array()   # Bodenspur rechts der Fahrtrichtung: x = Spur 2e (a -> b), y = Spur 2e + 1
# --- Knoten ---
var node_pos := {}      # id -> Vector2
var node_kind := {}     # id -> RoadGeometry.JUNCTION/END/JOIN
var node_out := {}      # id -> Array[int] Spuren, die hier beginnen
var node_adj := {}      # id -> Array von [Nachbar-id, Länge] (nur befliegbare Striche)
var node_loop := {}     # Sackgasse (befliegbar Grad 1) -> Schleifenradius
## {edges, blocked, km, loops, rays, ms, probed}
var stats := {}

var _hash := {}                        # Vector2i -> PackedInt32Array Segmente
var _seg_lane := PackedInt32Array()
var _seg_k := PackedInt32Array()


## Netz aus der Geometrie der laufenden Karte (RoadGeometry.active). null = keine befliegbare Straße.
static func build(geo, lane_offset: float):
	var net = new()
	net._build(geo, lane_offset)
	return net if net.lane_len.size() > 0 else null


func _build(geo, lane_offset: float) -> void:
	offset = lane_offset
	if geo == null:
		return
	var junctions: Dictionary = geo.junctions
	for nid in junctions:
		var j: Dictionary = junctions[nid]
		node_pos[str(nid)] = j["pos"]
		node_kind[str(nid)] = int(j["kind"])
		node_out[str(nid)] = []
	for s: Dictionary in geo.strokes:
		var c: PackedVector2Array = (s["center"] as PackedVector2Array).duplicate()
		var nor: PackedVector2Array = (s["normals"] as PackedVector2Array).duplicate()
		if c.size() < 2 or nor.size() != c.size():
			continue
		var closed := bool(s["closed"])
		if closed and c[0].distance_to(c[c.size() - 1]) > 0.05:
			c.append(c[0])        # Ring schließen: dieselbe Spur hängt sich nahtlos an sich selbst
			nor.append(nor[0])
		var a := "" if closed else str(s["node_a"])
		var b := "" if closed else str(s["node_b"])
		if not closed and (not node_pos.has(a) or not node_pos.has(b)):
			continue   # Strich ohne bekannte Enden (sollte es nicht geben): lieber nicht befliegen
		var e := edge_len.size()
		var hw := float(s.get("hw", GRID_HW))
		var off := _stroke_offset(hw, lane_offset)
		edge_off.append(off)
		edge_hw.append(hw)
		edge_ground.append(_ground_lanes(s, hw))
		var fwd := PackedVector2Array()
		var rev := PackedVector2Array()
		for k in c.size():
			fwd.append(c[k] + nor[k] * off)
		for k in range(c.size() - 1, -1, -1):
			rev.append(c[k] - nor[k] * off)
		edge_center.append(c)
		edge_normals.append(nor)
		edge_len.append(_poly_len(c))
		edge_a.append(a)
		edge_b.append(b)
		edge_closed.append(1 if closed else 0)
		_add_lane(fwd, a, b)
		_add_lane(rev, b, a)
		if not closed:
			(node_out[a] as Array).append(2 * e)
			(node_out[b] as Array).append(2 * e + 1)
	_build_hash()
	_build_adjacency()
	stats = {"edges": edge_len.size(), "blocked": 0, "km": length_km(), "loops": 0, "rays": 0, "ms": 0.0,
		"probed": false}


## Flugspurversatz eines Strichs: der Rasterversatz im Verhältnis der halben Fahrbahn (9 m wie im Raster), nie enger als
## OFF_MIN, nie über die Fahrbahn hinaus.
static func _stroke_offset(hw: float, grid_offset: float) -> float:
	return clampf(grid_offset * hw / GRID_HW, minf(OFF_MIN, hw), maxf(hw - 0.5, OFF_MIN))


## Bodenspuren eines Strichs (wie road_graph._add_stroke_lanes): innerste Spur je Richtung, als Abstand rechts der
## Fahrtrichtung. Einbahnstraßen: die Gegenrichtung landet auf der äußeren Spur, die Nase in Flugrichtung. Geklemmt,
## damit die gelandete Streife (halbe Breite + Rand) auf der Fahrbahn bleibt.
static func _ground_lanes(s: Dictionary, hw: float) -> Vector2:
	var lanes: Vector2i = s.get("lanes", Vector2i(1, 1))
	var count := maxi(lanes.x + lanes.y, 1)
	var lw := 2.0 * hw / float(count)
	var divider := -hw + float(lanes.y) * lw
	var fwd := divider + 0.5 * lw if lanes.x > 0 else hw - 0.5 * lw
	var rev := 0.5 * lw - divider if lanes.y > 0 else hw - 0.5 * lw
	var lim := maxf(hw - BODY_HALF - 0.02, 0.0)   # Außenkante der gelandeten Streife höchstens bis 2 cm vor den Bordstein
	return Vector2(clampf(fwd, -lim, lim), clampf(rev, -lim, lim))


func _add_lane(pts: PackedVector2Array, from: String, to: String) -> void:
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	var acc := 0.0
	for k in pts.size():
		if k > 0:
			acc += pts[k - 1].distance_to(pts[k])
		cum[k] = acc
	lane_pts.append(pts)
	lane_cum.append(cum)
	lane_len.append(acc)
	lane_from.append(from)
	lane_to.append(to)
	lane_ok.append(1)


static func _poly_len(c: PackedVector2Array) -> float:
	var acc := 0.0
	for k in range(1, c.size()):
		acc += c[k - 1].distance_to(c[k])
	return acc


func _build_hash() -> void:
	_hash.clear()
	_seg_lane = PackedInt32Array()
	_seg_k = PackedInt32Array()
	for lane in lane_pts.size():
		var pts := lane_pts[lane]
		for k in pts.size() - 1:
			var id := _seg_lane.size()
			_seg_lane.append(lane)
			_seg_k.append(k)
			var lo := Vector2(minf(pts[k].x, pts[k + 1].x), minf(pts[k].y, pts[k + 1].y))
			var hi := Vector2(maxf(pts[k].x, pts[k + 1].x), maxf(pts[k].y, pts[k + 1].y))
			for cx in range(floori(lo.x / HASH_CELL), floori(hi.x / HASH_CELL) + 1):
				for cz in range(floori(lo.y / HASH_CELL), floori(hi.y / HASH_CELL) + 1):
					var cell := Vector2i(cx, cz)
					if not _hash.has(cell):
						_hash[cell] = PackedInt32Array()
					var list: PackedInt32Array = _hash[cell]
					list.append(id)
					_hash[cell] = list


## Nachbarschaft der Knoten über befliegbare Striche (Dijkstra des Einsatzes)
func _build_adjacency() -> void:
	node_adj.clear()
	for e in edge_len.size():
		if edge_closed[e] == 1 or lane_ok[2 * e] == 0:
			continue
		var a := edge_a[e]
		var b := edge_b[e]
		if not node_adj.has(a):
			node_adj[a] = []
		if not node_adj.has(b):
			node_adj[b] = []
		(node_adj[a] as Array).append([b, edge_len[e]])
		(node_adj[b] as Array).append([a, edge_len[e]])


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

func lane_count() -> int:
	return lane_len.size()


## Flugspurversatz und halbe Fahrbahn des Strichs unter dieser Flugspur
func lane_offset(lane: int) -> float:
	return edge_off[lane >> 1] if lane >= 0 and (lane >> 1) < edge_off.size() else offset


func lane_half_width(lane: int) -> float:
	return edge_hw[lane >> 1] if lane >= 0 and (lane >> 1) < edge_hw.size() else GRID_HW


## Bodenspur minus Flugspur, rechts der Flugrichtung (police_landing: Landeplatz neben der Flugspur)
func ground_shift(lane: int) -> float:
	var e := lane >> 1
	if lane < 0 or e >= edge_ground.size():
		return Config.LANE_OFFSET - offset
	var g := edge_ground[e]
	return (g.x if (lane & 1) == 0 else g.y) - edge_off[e]


## Breiteste halbe Fahrbahn an einem Knoten (Kreuzungsrand für police_landing). Ring/unbekannt: 0.
func node_half_width(node: String) -> float:
	var best := 0.0
	for o: int in node_out.get(node, []):
		best = maxf(best, lane_half_width(o))
	return best


## Befliegbare Netzlänge (Mittellinien) in km
func length_km() -> float:
	var total := 0.0
	for e in edge_len.size():
		if lane_ok[2 * e] == 1:
			total += edge_len[e]
	return total / 1000.0


## Zahl der Streifen nach Netzlänge: Config.POLICE_DRONE_PER_KM, ab POLICE_DRONE_NET_MIN mindestens eine,
## höchstens max_count (Config.POLICE_DRONE_COUNT wie in der Rasterstadt).
func drone_count(max_count: int) -> int:
	var metres := length_km() * 1000.0
	if metres < Config.POLICE_DRONE_NET_MIN or max_count <= 0:
		return 0
	return clampi(roundi(length_km() * Config.POLICE_DRONE_PER_KM), 1, max_count)


func lane_point(lane: int, s: float) -> Vector2:
	var pts := lane_pts[lane]
	var cum := lane_cum[lane]
	var n := pts.size()
	if n < 2:
		return pts[0] if n > 0 else Vector2.ZERO
	var k := clampi(cum.bsearch(s, true) - 1, 0, n - 2)
	var f := clampf((s - cum[k]) / maxf(cum[k + 1] - cum[k], 1e-6), 0.0, 1.0)
	return pts[k].lerp(pts[k + 1], f)


func lane_dir(lane: int, s: float) -> Vector2:
	var pts := lane_pts[lane]
	var cum := lane_cum[lane]
	var n := pts.size()
	if n < 2:
		return Vector2.RIGHT
	var k := clampi(cum.bsearch(s, true) - 1, 0, n - 2)
	var d := pts[k + 1] - pts[k]
	return d.normalized() if d.length_squared() > 1e-8 else Vector2.RIGHT


## Nächster Punkt auf einer befliegbaren Spur. pref (Flugrichtung, darf 0 sein): Spuren gegen diese Richtung zählen
## 4 m weiter weg – so fädelt eine Streife in ihrer Richtung ein statt zu wenden.
## {lane, s, point, distance} oder {} ohne Netz.
func nearest(p: Vector2, pref: Vector2, max_dist: float) -> Dictionary:
	var best := _nearest_in(p, pref, _cells_around(p, NEAR_REACH))
	if best.is_empty():
		var all := PackedInt32Array()
		all.resize(_seg_lane.size())
		for i in all.size():
			all[i] = i
		best = _nearest_in(p, pref, [all])
	if best.is_empty() or float(best["distance"]) > max_dist:
		return {}
	return best


func _cells_around(p: Vector2, reach: float) -> Array:
	var lists: Array = []
	for cx in range(floori((p.x - reach) / HASH_CELL), floori((p.x + reach) / HASH_CELL) + 1):
		for cz in range(floori((p.y - reach) / HASH_CELL), floori((p.y + reach) / HASH_CELL) + 1):
			var cell := Vector2i(cx, cz)
			if _hash.has(cell):
				lists.append(_hash[cell])
	return lists


func _nearest_in(p: Vector2, pref: Vector2, lists: Array) -> Dictionary:
	var best_score := INF
	var best := {}
	var use_pref := pref.length_squared() > 0.01
	for list: PackedInt32Array in lists:
		for id in list:
			var lane := _seg_lane[id]
			if lane_ok[lane] == 0:
				continue
			var k := _seg_k[id]
			var a := lane_pts[lane][k]
			var b := lane_pts[lane][k + 1]
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var dist := q.distance_to(p)
			var score := dist
			if use_pref and (b - a).dot(pref) < 0.0:
				score += 4.0
			if score < best_score:
				best_score = score
				best = {"lane": lane, "s": lane_cum[lane][k] + a.distance_to(q), "point": q, "distance": dist}
	return best


# ==============================================================================
#  ABTASTEN (einmal, sobald der Physikraum antwortet)
# ==============================================================================

## Antwortet der Physikraum schon? Der Boden der freien Karte (freeform_ground: Quader oder Geländekacheln auf
## LAYER_GROUND) liegt unter jeder Straße – findet ihn der Strahl nicht, stehen die Körper noch nicht im Raum.
func physics_ready(space: PhysicsDirectSpaceState3D) -> bool:
	if lane_pts.is_empty() or lane_pts[0].is_empty():
		return true
	var p := lane_pts[0][0]
	var h := Terrain.height_at(p.x, p.y)
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 40.0, p.y), Vector3(p.x, h - 3.0, p.y),
		Config.LAYER_GROUND)
	return not space.intersect_ray(query).is_empty()


## Flughöhe abtasten: Was in Flughöhe auf mask steht (Brücken, Überbauten, Häuser zu nah am Strich), sperrt den
## ganzen Strich. Danach Sackgassen samt Schleifenradius. Maße von police_drones (side = PROBE_SIDE 2,31: Spur 1,2 +
## halbe Wagenbreite; lift = PROBE_LIFT 0,86: halbe Höhe + Wippen + Schräglage).
func probe(space: PhysicsDirectSpaceState3D, mask: int, side: float, lift: float) -> Dictionary:
	var started := Time.get_ticks_usec()
	var rays := 0
	var blocked := 0
	for e in edge_len.size():
		var c := edge_center[e]
		var nor := edge_normals[e]
		var keep := _probe_samples(c)
		var bad := false
		for i in keep.size() - 1:
			var ka := keep[i]
			var kb := keep[i + 1]
			var a := _air(c[ka])
			var b := _air(c[kb])
			for lat: float in [-side, 0.0, side]:
				var oa := Vector3(nor[ka].x, 0.0, nor[ka].y) * lat
				var ob := Vector3(nor[kb].x, 0.0, nor[kb].y) * lat
				for up: float in [-lift, lift]:
					rays += 1
					if _blocked(space, mask, a + oa + Vector3.UP * up, b + ob + Vector3.UP * up):
						bad = true
						break
				if bad:
					break
			if bad:
				break
		if bad:
			lane_ok[2 * e] = 0
			lane_ok[2 * e + 1] = 0
			blocked += 1
	# Sackgassen – auch "unechte", deren andere Arme gerade versperrt sind: größter freier Schleifenradius
	node_loop.clear()
	var loops := 0
	for nid in node_out:
		var usable := 0
		for o: int in node_out[nid]:
			if lane_ok[o] == 1:
				usable += 1
		if usable != 1:
			continue
		var radius := offset
		for o: int in node_out[nid]:
			if lane_ok[o] == 1:
				radius = lane_offset(o)
		var center := _air(node_pos[nid])
		for candidate: float in LOOP_RADII:
			var got := _ring_free(space, mask, center, candidate, lift)
			rays += int(got[1])
			if bool(got[0]):
				radius = candidate
				break
		node_loop[nid] = radius
		loops += 1
	_build_adjacency()
	stats = {"edges": edge_len.size(), "blocked": blocked, "km": length_km(), "loops": loops, "rays": rays,
		"ms": (Time.get_ticks_usec() - started) / 1000.0, "probed": true}
	return stats


## Stützpunkt-Indizes etwa alle PROBE_STEP Meter (Anfang und Ende immer)
static func _probe_samples(c: PackedVector2Array) -> PackedInt32Array:
	var keep := PackedInt32Array([0])
	var acc := 0.0
	for k in range(1, c.size()):
		acc += c[k - 1].distance_to(c[k])
		if acc >= PROBE_STEP or k == c.size() - 1:
			keep.append(k)
			acc = 0.0
	return keep


## Ring um die Schleife (innen und außen um die halbe Wagenbreite), hoch und tief. [frei, Strahlen]
func _ring_free(space: PhysicsDirectSpaceState3D, mask: int, center: Vector3, radius: float, lift: float) -> Array:
	var rays := 0
	for rr: float in [radius + BODY_HALF, radius - BODY_HALF]:
		if rr < 0.3:
			continue
		for i in PROBE_RING:
			var a0 := TAU * float(i) / float(PROBE_RING)
			var a1 := TAU * float(i + 1) / float(PROBE_RING)
			var pa := center + Vector3(cos(a0), 0.0, sin(a0)) * rr
			var pb := center + Vector3(cos(a1), 0.0, sin(a1)) * rr
			for up: float in [-lift, lift]:
				rays += 1
				if _blocked(space, mask, pa + Vector3.UP * up, pb + Vector3.UP * up):
					return [false, rays]
	return [true, rays]


## Streifenflughöhe über dem Boden an p (= police_drones._patrol_alt)
static func _air(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.height_at(p.x, p.y) + Config.POLICE_DRONE_ALTITUDE, p.y)


static func _blocked(space: PhysicsDirectSpaceState3D, mask: int, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.hit_from_inside = true  # sonst meldet ein Strahl, der IN einem Baukörper beginnt, nichts
	return not space.intersect_ray(query).is_empty()


# ==============================================================================
#  EINSETZEN
# ==============================================================================

## Einsetzpunkte: alle SPOT_STEP m auf jeder befliegbaren Spur, nicht direkt an Knoten.
## {lane, s, point, dir}
func spots() -> Array:
	var out: Array = []
	for lane in lane_len.size():
		if lane_ok[lane] == 0:
			continue
		var total := lane_len[lane]
		var ring := lane_from[lane] == ""
		var lo := 0.0 if ring else SPOT_CLEAR
		var hi := total if ring else total - SPOT_CLEAR
		var s := lo + SPOT_STEP * 0.5
		while s < hi:
			out.append({"lane": lane, "s": s, "point": lane_point(lane, s), "dir": lane_dir(lane, s)})
			s += SPOT_STEP
	return out


## count Einsetzpunkte: der erste am nächsten bei near (dort starten die Agenten – eine Stadtwache, der man nie
## begegnet, gibt es genauso gut nicht), die übrigen zufällig mit SPAWN_SPACING Abstand (wie police_drones.spawn).
func spawn_spots(count: int, near: Vector2, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var cands := spots()
	if cands.is_empty() or count <= 0:
		return out
	var first: Dictionary = cands[0]
	var best := INF
	for c: Dictionary in cands:
		var d := (c["point"] as Vector2).distance_to(near)
		if d < best:
			best = d
			first = c
	out.append(first)
	for i in count - 1:
		var pick: Dictionary = cands[rng.randi() % cands.size()]
		for attempt in 40:
			var far := true
			for other: Dictionary in out:
				if (other["point"] as Vector2).distance_to(pick["point"]) < SPAWN_SPACING:
					far = false
					break
			if far:
				break
			pick = cands[rng.randi() % cands.size()]
		out.append(pick)
	return out


## Ersatz: ein zufälliger Einsetzpunkt, der von allen avoid-Punkten (Kamera, Agenten) mindestens min_dist weg ist.
## {} = gerade keiner (auf kleinen Karten sieht die Kamera oft alles – dann später nochmal).
func respawn_spot(avoid: Array, min_dist: float, rng: RandomNumberGenerator) -> Dictionary:
	var ok: Array = []
	for c: Dictionary in spots():
		var p: Vector2 = c["point"]
		var far := true
		for a: Vector2 in avoid:
			if a.distance_to(p) < min_dist:
				far = false
				break
		if far:
			ok.append(c)
	if ok.is_empty():
		return {}
	return ok[rng.randi() % ok.size()]


## Neue Route ab (lane, s)
func start(lane: int, s: float) -> Route:
	var r := Route.new()
	_start_on(r, lane, s)
	r.axis = lane_dir(lane, s)
	r.target = lane_point(lane, minf(s + LOOKAHEAD, lane_len[lane]))
	return r


func _start_on(r: Route, lane: int, s: float) -> void:
	r.clear()
	r.mode = MODE_NET
	r.hold = 0.0
	var s1 := lane_len[lane] - _trim_end(lane)
	if s1 < s + 1.0:
		s1 = lane_len[lane]   # schon im gekürzten Ende: den Rest der Spur nehmen, dann weiter wie immer
	_append(r, lane, s, maxf(s1, s))
	r.tail = lane


# ==============================================================================
#  FLUG
# ==============================================================================

## Je Bild: Lenkpunkt (r.target), Höchsttempo (r.slow) und Straßenachse (r.axis) für die Streife an pos.
## Hängt Spuren an, wenn die Kette knapp wird (Abbiegen, Wenden), und schickt eine abgekommene Streife zurück ins
## Netz (Direktflug zum nächsten Punkt in ihrer Richtung, Höhe gehalten).
func steer(r: Route, pos: Vector3, heading: Vector3, rng: RandomNumberGenerator) -> void:
	var p := Vector2(pos.x, pos.z)
	if r.alert and not r.reached and r.goal_edge >= 0 and p.distance_to(r.goal) < GOAL_NEAR:
		r.reached = true
	if r.mode == MODE_DIRECT:
		var to := r.direct - p
		var switch := to.length() < ARRIVE_FORCE
		if not switch and to.length() < ARRIVE_DIRECT:
			switch = _join_projection(r, p).y < JOIN_LATERAL
		if not switch:
			r.target = r.direct
			r.slow = INF
			r.off = 0.0
			if to.length() > 0.5:
				r.axis = to.normalized()
			return
		# Einfädeln: die Kette beginnt am Lotpunkt auf der Spur, der Lenkpunkt liegt LOOKAHEAD davor – ein flacher
		# S-Bogen statt eines Hakens über den Gehweg
		if r.join_lane < 0 or r.join_lane >= lane_len.size():
			finish_direct(r)
		else:
			_start_on(r, r.join_lane, _join_projection(r, p).x)
	if r.pts.size() < 2:
		_rejoin(r, pos, heading)
		return
	var best_k := r.seg
	var best_d := INF
	var best_q := r.pts[r.seg]
	var last := mini(r.seg + 12, r.pts.size() - 2)
	for k in range(r.seg, last + 1):
		var q := Geometry2D.get_closest_point_to_segment(p, r.pts[k], r.pts[k + 1])
		var dd := q.distance_squared_to(p)
		if dd < best_d:
			best_d = dd
			best_k = k
			best_q = q
	if sqrt(best_d) > REJOIN:
		_rejoin(r, pos, heading)
		return
	r.off = sqrt(best_d)
	r.seg = best_k
	var s_now := r.cum[best_k] + r.pts[best_k].distance_to(best_q)
	var guard := 0
	while r.length() - s_now < AHEAD and guard < 6:
		_extend(r, rng)
		guard += 1
	r.target = r.point_at(s_now + LOOKAHEAD)
	var limit := INF
	var k2 := best_k
	var n := r.pts.size()
	while k2 < n and r.cum[k2] <= s_now + CAP_REACH:
		limit = minf(limit, r.cap[k2])
		k2 += 1
	if k2 < n:
		limit = minf(limit, r.cap[k2])
	r.slow = limit
	var along := r.pts[best_k + 1] - r.pts[best_k]
	if along.length_squared() > 1e-6:
		r.axis = along.normalized()
	r.compact()


## Direktflug beginnen: gerade auf target, danach ab (lane, s) im Netz weiter. hold = Mindesthöhe (Weltkoordinate).
## to_goal: Direktflug zum Tatort (ein neuer Alarm bricht ihn ab), sonst Rückkehr ins Netz.
func go_direct(r: Route, target: Vector2, lane: int, s: float, hold: float, to_goal := false) -> void:
	r.mode = MODE_DIRECT
	r.direct_goal = to_goal
	r.direct = target
	r.join_lane = lane
	r.join_s = s
	r.hold = hold
	r.target = target


## Direktflug beenden (angekommen oder abgekürzt): ab dem Einstiegspunkt weiter im Netz
func finish_direct(r: Route) -> void:
	var lane := r.join_lane
	if lane < 0 or lane >= lane_len.size():
		var near := nearest(r.direct, Vector2.ZERO, INF)
		if near.is_empty():
			r.mode = MODE_NET
			r.clear()
			return
		lane = int(near["lane"])
		r.join_s = float(near["s"])
	_start_on(r, lane, clampf(r.join_s, 0.0, lane_len[lane]))


## Lotpunkt der Streife auf ihrer Einstiegsspur, nur im Stück kurz vor dem Einstiegspunkt gesucht (join_s − 20 m ..
## join_s + 2 m): Vector2(s, Abstand). Ohne gültige Spur (join_s, 0).
func _join_projection(r: Route, p: Vector2) -> Vector2:
	var lane := r.join_lane
	if lane < 0 or lane >= lane_len.size():
		return Vector2(r.join_s, 0.0)
	var pts := lane_pts[lane]
	var cum := lane_cum[lane]
	var lo := r.join_s - 20.0
	var hi := r.join_s + 2.0
	var best := INF
	var best_s := r.join_s
	for k in pts.size() - 1:
		if cum[k + 1] < lo or cum[k] > hi:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
		var dd := q.distance_squared_to(p)
		if dd < best:
			best = dd
			best_s = cum[k] + pts[k].distance_to(q)
	if best == INF:
		return Vector2(r.join_s, p.distance_to(lane_point(lane, r.join_s)))
	return Vector2(best_s, sqrt(best))


func _rejoin(r: Route, pos: Vector3, heading: Vector3) -> void:
	var near := nearest(Vector2(pos.x, pos.z), Vector2(heading.x, heading.z), INF)
	if near.is_empty():
		r.target = Vector2(pos.x, pos.z)   # kein Netz mehr: auf der Stelle schweben
		r.slow = 0.0
		return
	var lane := int(near["lane"])
	var s := minf(float(near["s"]) + JOIN_AHEAD, lane_len[lane])
	# Höhe halten (nach einem Gefecht hängt sie womöglich über den Dächern): erst über dem Einstieg sinkt sie
	go_direct(r, lane_point(lane, s), lane, s, pos.y)


## Die nächste Spur an die Kette hängen: am Endknoten der letzten wählen, in der Sackgasse wenden, im Ring kreisen.
func _extend(r: Route, rng: RandomNumberGenerator) -> void:
	var lane := r.tail
	if lane < 0:
		return
	var node := lane_to[lane]
	if node == "":
		_append(r, lane, 0.0, lane_len[lane])   # geschlossener Ring ohne Kreuzung: einfach weiter im Kreis
		return
	var options: Array[int] = []
	for o: int in node_out.get(node, []):
		if lane_ok[o] == 1 and o != (lane ^ 1):
			options.append(o)
	if options.is_empty():
		# Sackgasse: Wendeschleife über dem Wendehammer, dann die Gegenspur zurück
		var back := lane ^ 1
		_append_loop(r, node, lane)
		r.loops += 1
		var s0 := _trim_start(back)
		_append(r, back, s0, maxf(lane_len[back] - _trim_end(back), s0))
		r.tail = back
		return
	var next := options[0]
	if options.size() > 1:
		next = _choose(r, lane, node, options, rng)
		r.turns += 1
	var s1 := _trim_start(next)
	_append(r, next, s1, maxf(lane_len[next] - _trim_end(next), s1))
	r.tail = next


## Abbiegen: geradeaus 0,6, sonst je 0,2 (police_drones._next_step). Im Einsatz gewinnt mit 8 zu 0,05 der Arm, der dem
## Tatort über das Netz am nächsten kommt – bis sie dort ist; danach streift sie um ihn herum.
func _choose(r: Route, lane: int, node: String, options: Array[int], rng: RandomNumberGenerator) -> int:
	var t_in := _end_dir(lane)
	var seek: bool = r.alert and r.goal_edge >= 0 and (node_pos[node] as Vector2).distance_to(r.goal) > GOAL_NEAR
	var best := -1
	if seek:
		var best_cost := INF
		for i in options.size():
			var cost := _goal_cost(r, options[i])
			if cost < best_cost:
				best_cost = cost
				best = i
		if best < 0:
			seek = false   # Tatort über das Netz nicht erreichbar (anderer Netzteil): streifen wie immer
	var straight := -1
	var best_dot := 0.5    # "geradeaus" erst unter 60° Abweichung
	if not seek:
		for i in options.size():
			var dot := t_in.dot(_start_dir(options[i]))
			if dot > best_dot:
				best_dot = dot
				straight = i
	var weights := PackedFloat32Array()
	var total := 0.0
	for i in options.size():
		var w := 0.2
		if seek:
			w = 8.0 if i == best else 0.05
		elif i == straight:
			w = 0.6
		weights.append(w)
		total += w
	var roll := rng.randf() * total
	for i in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			return options[i]
	return options[options.size() - 1]


## Meter bis zum Tatort, wenn die Streife in Spur o einbiegt
func _goal_cost(r: Route, o: int) -> float:
	var e := o >> 1
	if e == r.goal_edge:
		return r.goal_along if (o & 1) == 0 else edge_len[e] - r.goal_along
	var to := lane_to[o]
	if to == "" or not r.goal_dist.has(to):
		return INF
	return edge_len[e] + float(r.goal_dist[to])


## Wendeschleife an einer Sackgasse: Kreis um die Mitte des Wendehammers, links herum (rechts ankommen, links
## zurück), von −45° bis 225° – ein Birnenbogen: erst leicht nach außen, dann herum. Bei der Pirouette ein
## Halbkreis genau von Spur zu Gegenspur. Die Punkte tragen die Tempobremse (Kurvenradius bei TURN_RATE 1,15 rad/s:
## 4 m/s -> 3,5 m, passt in 4,5 m).
func _append_loop(r: Route, node: String, lane: int) -> void:
	var c: Vector2 = node_pos[node]
	var f := _end_dir(lane)
	var rt := Vector2(-f.y, f.x)
	var radius := float(node_loop.get(node, lane_offset(lane)))
	var wide := radius > 2.0
	var a0 := -45.0 if wide else 0.0
	var a1 := 225.0 if wide else 180.0
	var limit := clampf(radius * 0.9, 1.0, 4.0)
	var deg := a0
	while deg <= a1 + 0.01:
		var ph := deg_to_rad(deg)
		r.add(c + rt * (cos(ph) * radius) + f * (sin(ph) * radius), limit)
		deg += LOOP_STEP


## Spurstück s0..s1 an die Kette hängen
func _append(r: Route, lane: int, s0: float, s1: float) -> void:
	var pts := lane_pts[lane]
	var cum := lane_cum[lane]
	r.add(lane_point(lane, s0), INF)
	for k in pts.size():
		if cum[k] > s0 + 0.05 and cum[k] < s1 - 0.05:
			r.add(pts[k], INF)
	r.add(lane_point(lane, s1), INF)


func _trim_start(lane: int) -> float:
	var node := lane_from[lane]
	if node == "":
		return 0.0
	return minf(_node_trim(node), lane_len[lane] * TRIM_SHARE)


func _trim_end(lane: int) -> float:
	var node := lane_to[lane]
	if node == "":
		return 0.0
	return minf(_node_trim(node), lane_len[lane] * TRIM_SHARE)


## Wie weit vor einem Knoten die Spur endet: an Kreuzung und Übergang TRIM, an der Sackgasse der Schleifeneintritt
func _node_trim(node: String) -> float:
	if node_loop.has(node):
		var radius := float(node_loop[node])
		return radius * 0.7071 + LOOP_LEAD if radius > 2.0 else 0.0
	return TRIM


## Flugrichtung am Ende bzw. Anfang einer Spur (über 3 m gemittelt)
func _end_dir(lane: int) -> Vector2:
	var pts := lane_pts[lane]
	var d := pts[pts.size() - 1] - lane_point(lane, maxf(lane_len[lane] - 3.0, 0.0))
	return d.normalized() if d.length_squared() > 1e-6 else lane_dir(lane, lane_len[lane])


func _start_dir(lane: int) -> Vector2:
	var d := lane_point(lane, minf(3.0, lane_len[lane])) - lane_pts[lane][0]
	return d.normalized() if d.length_squared() > 1e-6 else lane_dir(lane, 0.0)


# ==============================================================================
#  EINSATZ
# ==============================================================================

## Tatort aufs Netz legen: nächster Spurpunkt, sein Strich und die Netzentfernung jedes Knotens dorthin (Dijkstra).
## {} ohne Netz.
func plan_goal(p: Vector2) -> Dictionary:
	var near := nearest(p, Vector2.ZERO, INF)
	if near.is_empty():
		return {}
	var lane := int(near["lane"])
	var e := lane >> 1
	var s := float(near["s"])
	var along := clampf(s if (lane & 1) == 0 else edge_len[e] - s, 0.0, edge_len[e])   # Spur ~ Mittellinie
	var dist := {}
	if edge_closed[e] == 0:
		var seeds := {}
		seeds[edge_a[e]] = along
		seeds[edge_b[e]] = minf(float(seeds.get(edge_b[e], INF)), edge_len[e] - along)
		dist = _dijkstra(seeds)
	return {"point": near["point"], "edge": e, "along": along, "lane": lane, "s": s, "dist": dist}


## Einsatz an eine Route hängen (police_drones.divert_to)
func set_goal(r: Route, plan: Dictionary) -> void:
	r.goal = plan["point"]
	r.goal_edge = int(plan["edge"])
	r.goal_along = float(plan["along"])
	r.goal_lane = int(plan["lane"])
	r.goal_s = float(plan["s"])
	r.goal_dist = plan["dist"]
	r.reached = false
	r.check = 0.0
	if r.mode == MODE_DIRECT and r.direct_goal:
		# Neuer Tatort mitten im Direktflug zum alten: abbrechen. Die Kette ist leer, also fädelt steer sie am nächsten
		# Netzpunkt wieder ein, und die Luftprüfung entscheidet neu (gemessen im zweiten Testlauf: Ohne das flogen zwei
		# Streifen noch 6 s zum alten Tatort weiter).
		r.clear()
		r.mode = MODE_NET
		r.direct_goal = false


## Kürzeste Netzentfernung jedes Knotens zu den Startknoten (seeds: id -> Anfangskosten). Binärer Haufen, weil ein
## Tatort-Alarm auf großen Karten nicht an V² hängen darf.
func _dijkstra(seeds: Dictionary) -> Dictionary:
	var dist := {}
	var heap: Array = []
	for id in seeds:
		var cost := float(seeds[id])
		if cost < float(dist.get(id, INF)):
			dist[id] = cost
			_heap_push(heap, [cost, str(id)])
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var cost := float(top[0])
		var id: String = top[1]
		if cost > float(dist.get(id, INF)) + 1e-4:
			continue
		for link: Array in node_adj.get(id, []):
			var other: String = link[0]
			var next := cost + float(link[1])
			if next < float(dist.get(other, INF)) - 1e-4:
				dist[other] = next
				_heap_push(heap, [next, other])
	return dist


static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if float(heap[parent][0]) <= float(heap[i][0]):
			break
		var tmp: Array = heap[parent]
		heap[parent] = heap[i]
		heap[i] = tmp
		i = parent


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	var n := heap.size()
	while true:
		var l := 2 * i + 1
		var rr := l + 1
		var m := i
		if l < n and float(heap[l][0]) < float(heap[m][0]):
			m = l
		if rr < n and float(heap[rr][0]) < float(heap[m][0]):
			m = rr
		if m == i:
			break
		var tmp: Array = heap[m]
		heap[m] = heap[i]
		heap[i] = tmp
		i = m
	return top
