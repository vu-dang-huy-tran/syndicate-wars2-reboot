extends RefCounted
## road_graph.gd – FREIE KARTE: die Fahrspuren als Graph. Aus der 2D-Geometrie (RoadGeometry: Striche, Kreuzungen,
## Mündungen, Zebrastreifen, Laternen) entsteht hier einmal beim Stadtbau alles, was der Verkehr (graph_traffic.gd)
## und der Streckenplaner (lane_router.gd) brauchen. Kein Node, keine Physik – reine Daten plus Abfragen.
##
##   SPUREN      je Fahrtrichtung und Spur eine Polylinie (flach, y = 0; Höhe und Neigung setzt traffic._place),
##               versetzt um (k + 0,5) · Spurbreite von der Trennlinie – bei der Standardstraße ±1,5 m wie
##               Config.LANE_OFFSET. An beiden Enden um Mündung + TURN_LEAD gekürzt: dort beginnt der Bogen, genau wie
##               im Raster (traffic.TURN_LEAD). Punkte mit 3 cm Toleranz ausgedünnt – eine gerade Straße hat zwei Punkte,
##               Kurven behalten ihre Stützpunkte. Dazu Weglängen (cum), Bremshülle (env), gerade Stücke (runs).
##   VERBINDER   an jedem Knoten von jeder ankommenden zu jeder abgehenden Spur der anderen Arme: kubischer Bogen von
##               Tangente zu Tangente. Zu enge Bögen (< MIN_CONN_RADIUS) fallen weg – bliebe dadurch einer Spur gar keine
##               Ausfahrt, bekommt sie den am wenigsten engen trotzdem (sonst stand ein Wagen dort für immer oder wendete
##               als einzigem Ausweg). Wenden: im Wendehammer (Sackgasse) immer, an Kreuzungen nur ohne Merker "no_uturn"
##               und nie auf einer Spur, die gerade AUS einer Sackgasse kommt (sonst: Hammer, Kreuzung, wieder hinein ...
##               Testlauf 1b: ein Lkw kreiste so 10 s in einem 6-m-Stummel), an Übergängen (JOIN) nur als letzter Ausweg.
##   HAMMER      Wendebahn im Wendehammer: auf der Spur bis dorthin, wo die Ausrundung beginnt, S-Bogen auf den Kreis
##               (Hammerradius − BULB_EDGE, damit auch der breiteste Wagen auf der Fahrbahn bleibt), Halbkreis links
##               herum um die gezeichnete Hammermitte, S-Bogen zurück auf die Gegenspur.
##   STUMMEL     Sackgassen, die zu kurz für ihren Hammer sind (RoadGeometry kürzt dann die Rückversätze und zeichnet
##               nur einen Halbkreis mit der halben Fahrbahnbreite): KEINE Spuren. Darin kann kein Wagen wenden, er fuhr
##               über den Gehweg im Kreis. Sie bleiben Fläche (Gehweg, Pflaster); kein Ziel, kein Wendeplatz.
##   KOMPLEXE    Sperrschlüssel aus RoadGeometry (Kreuzungen mit überlappenden Scheiben teilen einen). Kurze Spuren
##               zwischen zwei Knoten desselben Komplexes sind INNEN: Dort startet, parkt und hält niemand, die Kurvenkette
##               des Verkehrs läuft durch sie hindurch (eine Sperre für alles).
##   KOMPONENTEN starke Zusammenhangskomponenten (Tarjan). Einsetzen, Ersatz und Parken nur in der größten – von dort
##               kommt jeder Wagen überall hin und wieder zurück.
##   BORDSTEIN   äußerste Spur mit Gehweg ≥ PARK_WALK_MIN (5 m): erlaubte s-Bereiche (Mündung + 6,5 m frei, Zebrastreifen
##               frei), Laternen und Türen als Punkte (die Lücke hängt von der Wagenlänge ab).
##   SUCHRASTER  16-m-Zellen über alle Spursegmente: nächste Spur, Projektion auf eine Spur, Ziele für den Planer.
##
## "active" setzt main.gd (über FreeformRuntime.build_road_graph) nach dem Stadtbau; main._exit_tree leert es.

const Config = preload("res://scripts/config.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")

const TURN_STRAIGHT := 0
const TURN_LEFT := 1
const TURN_RIGHT := 2
const TURN_UTURN := 3
const KIND_RING := -1                 # Verbinder am Ende einer geschlossenen Ringspur (Naht ohne Knoten)

const TURN_LEAD := 2.6                # = traffic.gd TURN_LEAD: so weit vor der Mündung beginnt der Bogen
const SIMPLIFY := 0.03                # Ausdünnen der Spurpunkte (m Abweichung)
const A_LAT := 3.0                    # Querbeschleunigung auf gekrümmten Spuren (m/s²) – Bremshülle
const A_LAT_CONN := 3.0               # ... in den Verbindern (Höchsttempo des engsten Bogens)
const BRAKE_ENV := 3.5                # Verzögerung vor einer Kurve in der Hülle (m/s²)
const V_TOP := 13.0                   # CityModel.PRESETS street "speed"
const MIN_CONN_RADIUS := 3.0          # engere Bögen fallen weg (Wenden ausgenommen)
const STRAIGHT_DEG := 35.0            # darunter heißt ein Verbinder "geradeaus"
const INTERNAL_MAX := 40.0            # Spur zwischen zwei Knoten desselben Komplexes, kürzer als das: innen
const RUN_ANGLE := 0.02               # gerades Stück: Richtungsänderung je Knick höchstens so viel (rad)
const RUN_MIN := 10.0                 # kürzere gerade Stücke zählen nicht
const HASH_CELL := 16.0
const HASH_STEP := 4.0                # Abtastschritt beim Eintragen langer Segmente ins Suchraster
const BULB_EXTRA := 3.0               # = RoadGeometry.BULB_EXTRA: Wendehammer-Radius = halbe Breite + 3 m
const BULB_EDGE := 2.1                # Wendebahn so weit innerhalb des Hammerrands (breitester Wagen: Taxi 3,98 m; vorher 1,8 für den Van)
const FLAG_NO_UTURN := 1              # = CityModel.FLAG_NO_UTURN
const CURB_MOUTH := 6.5               # Parken frühestens so weit hinter der Mündung (Raster: CURB_MIN 9,5 ab Mitte)
## Gehweg so breit, sonst kein Parken an dieser Seite (= CityModel.WALK_PARKING). Seit 9-m-Straßen mit 5,5-m-Gehweg
## (2026-10-21) 5,0 statt 3,5: Der Wagen steht AUF dem Gehweg am Bordstein (Bulli 3,50 m breit) – daneben bleibt ein
## Laufstreifen. Alte Karten (Gehweg 3,5) haben bis zum Umrechnen keine Parkreihe mehr.
const PARK_WALK_MIN := 5.0
const CROSS_CLEAR := 1.0              # Abstand der Parkreihe zum Zebrastreifen
const DOOR_CLEAR := 1.2               # ... und zur Haustür (plus halbe Wagenlänge)
const LAMP_CLEAR := 2.5               # = traffic.gd LAMP_CLEAR
const PARK_SPACING := 6.5             # abgestellte Wagen mindestens so weit auseinander (Mitte zu Mitte) – Untergrenze, siehe park_slots
const PARK_GAP := 1.6                 # = traffic.gd PARK_GAP: Mindestlücke zwischen zwei abgestellten Wagen
const SPAWN_GAP := 12.0               # fahrende Wagen beim Einsetzen mindestens so weit auseinander
const SPAWN_END := 9.0                # ... und nicht in den letzten Metern vor der Haltelinie
const CAR_PER_LANE_KM := 7.0          # Dichte: fahrende Wagen je Spur-km (höchstens Config.CAR_COUNT; 2026-10-27 von 4,8 –
                                       # Nutzer: „warum sind die Städte leer“)
const PARKED_PER_CURB_KM := 3.3       # abgestellte je km Parkreihe (höchstens Config.PARKED_CAR_COUNT)
const GARBAGE_KM := 5.5               # ein Müllwagen je so viel Straßen-km ...
const GARBAGE_MIN_KM := 2.0           # ... aber keiner unter so viel Straße

static var active = null

# --- Spuren ---
var lane_pts: Array[PackedVector3Array] = []
var lane_cum: Array[PackedFloat32Array] = []
var lane_env: Array[PackedFloat32Array] = []
var lane_v: Array[PackedFloat32Array] = []        # Strich-v je Punkt (für Laternen, Zebrastreifen, Türen)
var lane_runs: Array[PackedVector2Array] = []     # gerade Stücke (s0, s1)
var lane_len := PackedFloat32Array()
var lane_stroke := PackedInt32Array()
var lane_fwd := PackedByteArray()                 # 1 = in Strichrichtung a -> b
var lane_rank := PackedInt32Array()               # 0 = innen (an der Trennlinie)
var lane_side_u := PackedFloat32Array()           # Versatz von der Mittellinie zur rechten Seite der Fahrtrichtung
var lane_hw := PackedFloat32Array()               # halbe Fahrbahnbreite des Strichs
var lane_walk := PackedFloat32Array()             # Gehweg an der Bordsteinseite (0 = innere Spur)
var lane_opposite := PackedInt32Array()           # innerste Gegenspur (nur für innerste Spuren), sonst -1
var lane_from_node := PackedStringArray()         # "" = Ring
var lane_to_node := PackedStringArray()
var lane_to_complex := PackedInt32Array()         # Sperrschlüssel am Ende (-1 = Ring)
var lane_to_kind := PackedInt32Array()            # RoadGeometry.JUNCTION/END/JOIN am Ende, -1 = Ring
var lane_lead_a := PackedFloat32Array()           # Spuranfang so weit hinter der Mündung (-1 = Ring, keine Mündung)
var lane_lead_b := PackedFloat32Array()           # Spurende so weit vor der Mündung
var lane_closed := PackedByteArray()
var lane_internal := PackedByteArray()
var lane_out: Array[PackedInt32Array] = []
var lane_component := PackedInt32Array()
var main_component := -1
var lane_park: Array[PackedVector2Array] = []     # erlaubte s-Bereiche der Wagenmitte fürs Abstellen
var lane_cross: Array[PackedVector2Array] = []    # Zebrastreifen auf dieser Spur (s0, s1)
var lane_lamps: Array[PackedFloat32Array] = []    # Laternen an der Bordsteinseite (s)
var lane_doors: Array[PackedFloat32Array] = []    # Haustüren an der Bordsteinseite (s)
# --- Verbinder ---
var conn_pts: Array[PackedVector3Array] = []
var conn_len := PackedFloat32Array()
var conn_from := PackedInt32Array()
var conn_to := PackedInt32Array()
var conn_turn := PackedInt32Array()
var conn_kind := PackedInt32Array()
var conn_complex := PackedInt32Array()
var conn_vmax := PackedFloat32Array()
var conn_arc := PackedVector2Array()              # Wendebogen in conn_pts (erster, letzter Index) – langsam gefahren
var complex_center := {}                          # Komplex -> Vector3 (Mittel der Knoten)
var stub_strokes := {}                            # Strich-id -> true: Stummel ohne Spuren (siehe Kopf)
## {lane_km, curb_km, road_km, lanes, connectors, main_lanes, stubs, forced}
var stats := {}

var forced_conns := 0                             # Verbinder, die nur als einzige Ausfahrt drin sind (zu eng)
var _hash := {}                                   # Vector2i -> Array[int] Segmente
var _seg_lane := PackedInt32Array()
var _seg_k := PackedInt32Array()


static func build(model, geo, doors := PackedVector2Array(), lamps: Array = []):
	var g = new()
	g._build(model, geo, doors, lamps)
	return g


## Zur laufenden Karte machen (main.gd nach dem Stadtbau)
static func activate(g) -> void:
	active = g


## Leeren (main._exit_tree): keine Referenz überlebt das Programmende
static func release() -> void:
	active = null


func lane_count() -> int:
	return lane_len.size()


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build(_model, geo, doors: PackedVector2Array, lamps: Array) -> void:
	if geo == null:
		_finish_stats(0.0)
		return
	var strokes: Array = geo.strokes
	var junctions: Dictionary = geo.junctions
	var fwd_of := {}   # Strich -> Array[int] Spuren a -> b (innen zuerst)
	var rev_of := {}   # Strich -> Array[int] Spuren b -> a
	stub_strokes = _find_stubs(strokes, junctions)
	for s: Dictionary in strokes:
		if not stub_strokes.has(int(s["id"])):
			_add_stroke_lanes(s, junctions, fwd_of, rev_of)
	for i in lane_count():
		lane_out.append(PackedInt32Array())
	# Gegenspuren: die beiden innersten eines Strichs
	for si: int in fwd_of:
		var f: Array = fwd_of[si]
		var r: Array = rev_of.get(si, [])
		if not f.is_empty() and not r.is_empty():
			lane_opposite[int(f[0])] = int(r[0])
			lane_opposite[int(r[0])] = int(f[0])
	# Verbinder an den Knoten
	var node_ids: Array = junctions.keys()
	node_ids.sort()
	var centers := {}
	for nid: String in node_ids:
		var j: Dictionary = junctions[nid]
		var kind := int(j["kind"])
		var complex := int(j["complex"])
		var pos: Vector2 = j["pos"]
		if not centers.has(complex):
			centers[complex] = []
		(centers[complex] as Array).append(pos)
		var no_uturn := RoadGeometry._has_flag(j.get("flags", 0), "no_uturn", FLAG_NO_UTURN)
		var arms: Array = j["arms"]
		var ins: Array = []
		var outs: Array = []
		for arm: Dictionary in arms:
			var si := int(arm["stroke"])
			var f: Array = fwd_of.get(si, [])
			var r: Array = rev_of.get(si, [])
			if bool(arm["at_start"]):
				ins.append(r)    # b -> a endet an node_a
				outs.append(f)
			else:
				ins.append(f)
				outs.append(r)
		var n := arms.size()
		var hammer := _hammer_of(j) if kind == RoadGeometry.END else {}
		for i in n:
			for li: int in ins[i]:
				if kind == RoadGeometry.END:
					for lo: int in outs[i]:
						_add_conn(li, lo, kind, complex, pos, true, hammer)
					continue
				# Alle Abzweigungen; zu enge fallen weg. Bliebe keine, kommt die am wenigsten enge trotzdem dazu.
				var linked := false
				var best_lo := -1
				var best_r := -INF
				for jx in n:
					if jx == i:
						continue
					for lo: int in outs[jx]:
						var bend := _add_conn(li, lo, kind, complex, pos, false, {})
						if bend >= MIN_CONN_RADIUS:
							linked = true
						elif bend > best_r:
							best_r = bend
							best_lo = lo
				if not linked and best_lo >= 0:
					_add_conn(li, best_lo, kind, complex, pos, false, {}, true)
					forced_conns += 1
				# Wenden an der Kreuzung – nicht, wer gerade aus einer Sackgasse kommt: Er hat dort schon gewendet und
				# führe sonst gleich wieder hinein (Hammer, Kreuzung, Hammer ... im Kreis)
				var from_j: Dictionary = junctions.get(lane_from_node[li], {})
				var from_end := not from_j.is_empty() and int(from_j["kind"]) == RoadGeometry.END
				if kind == RoadGeometry.JUNCTION and not no_uturn and lane_rank[li] == 0 and not from_end:
					for lo: int in outs[i]:
						if lane_rank[lo] == 0:
							_add_conn(li, lo, kind, complex, pos, true, {})
				# Gar keine Ausfahrt (der Rest ist ein Stummel ohne Spuren, oder alles Weitere fehlt): hier wenden,
				# mit Sperre wie im Hammer – sonst stünde der Wagen am Spurende für immer
				if lane_out[li].is_empty() and lane_rank[li] == 0:
					for lo: int in outs[i]:
						if lane_rank[lo] == 0:
							_add_conn(li, lo, RoadGeometry.JUNCTION if kind == RoadGeometry.JUNCTION else RoadGeometry.END,
									complex, pos, true, {})
	for complex: int in centers:
		var sum := Vector2.ZERO
		for p: Vector2 in centers[complex]:
			sum += p
		sum /= float((centers[complex] as Array).size())
		complex_center[complex] = Vector3(sum.x, 0.0, sum.y)
	# Ringe: Naht vom Spurende zum Spuranfang (derselbe Punkt)
	for l in lane_count():
		if lane_closed[l] == 1:
			_add_ring_conn(l)
	# Innere Spuren (kurz, beide Enden im selben Komplex, mit Ausfahrt)
	for l in lane_count():
		var internal := lane_closed[l] == 0 and lane_from_node[l] != "" and lane_to_node[l] != "" \
				and lane_len[l] < INTERNAL_MAX and not lane_out[l].is_empty()
		if internal:
			var ca := int((junctions[lane_from_node[l]] as Dictionary)["complex"])
			internal = ca >= 0 and ca == lane_to_complex[l]
		lane_internal[l] = 1 if internal else 0
	_components()
	_curb_data(geo, doors, lamps)
	_build_hash()
	var road_km := 0.0
	var geo_stats: Variant = geo.get("stats")
	if geo_stats is Dictionary:
		road_km = float((geo_stats as Dictionary).get("road_km", 0.0))
	_finish_stats(road_km)


func _add_stroke_lanes(s: Dictionary, junctions: Dictionary, fwd_of: Dictionary, rev_of: Dictionary) -> void:
	var lanes: Vector2i = s["lanes"]
	var count := lanes.x + lanes.y
	if count <= 0:
		return
	var si := int(s["id"])
	var hw := float(s["hw"])
	var lane_w := 2.0 * hw / float(count)
	var divider := -hw + float(lanes.y) * lane_w
	var closed := bool(s["closed"])
	var length := float(s["length"])
	var mv: Vector2 = s["mouth_v"]
	var va := 0.0
	var vb := length
	var lead_a := -1.0
	var lead_b := -1.0
	if not closed:
		var span := mv.y - mv.x
		var lead := minf(TURN_LEAD, maxf(0.0, (span - 1.0) * 0.5))
		va = mv.x + lead
		vb = mv.y - lead
		if vb - va < 0.1:
			var mid := (mv.x + mv.y) * 0.5
			va = clampf(mid - 0.05, 0.0, length)
			vb = clampf(mid + 0.05, 0.0, length)
		lead_a = va - mv.x
		lead_b = mv.y - vb
	var walk: Vector2 = s["walk"]
	var node_a := "" if closed else str(s["node_a"])
	var node_b := "" if closed else str(s["node_b"])
	var fl: Array = []
	var rl: Array = []
	for k in lanes.x:
		var u := divider + (float(k) + 0.5) * lane_w
		var curb_walk := walk.y if k == lanes.x - 1 else 0.0   # rechts von a -> b
		fl.append(_new_lane(s, va, vb, u, false, k, curb_walk, node_a, node_b, lead_a, lead_b, junctions))
	for k in lanes.y:
		var u := divider - (float(k) + 0.5) * lane_w
		var curb_walk := walk.x if k == lanes.y - 1 else 0.0   # links von a -> b = rechts von b -> a
		rl.append(_new_lane(s, va, vb, u, true, k, curb_walk, node_b, node_a, lead_b, lead_a, junctions))
	fwd_of[si] = fl
	rev_of[si] = rl


func _new_lane(s: Dictionary, va: float, vb: float, u: float, rev: bool, rank: int, curb_walk: float,
		from_node: String, to_node: String, lead_start: float, lead_end: float, junctions: Dictionary) -> int:
	var c: PackedVector2Array = s["center"]
	var v: PackedFloat32Array = s["v"]
	var nor: PackedVector2Array = s["normals"]
	var p2 := PackedVector2Array()
	var vs := PackedFloat32Array()
	p2.append(RoadGeometry.stroke_point(s, va) + RoadGeometry.stroke_normal(s, va) * u)
	vs.append(va)
	for k in c.size():
		if v[k] > va + 0.02 and v[k] < vb - 0.02:
			p2.append(c[k] + nor[k] * u)
			vs.append(v[k])
	p2.append(RoadGeometry.stroke_point(s, vb) + RoadGeometry.stroke_normal(s, vb) * u)
	vs.append(vb)
	if rev:
		p2.reverse()
		vs.reverse()
	var keep := _simplify(p2, SIMPLIFY)
	var pts := PackedVector3Array()
	var kv := PackedFloat32Array()
	for i in p2.size():
		if keep[i] == 1:
			pts.append(Vector3(p2[i].x, 0.0, p2[i].y))
			kv.append(vs[i])
	if pts.size() < 2 or pts[0].distance_to(pts[pts.size() - 1]) < 0.02 and not bool(s["closed"]):
		# entartet (Strich kürzer als die Mündungen): ein kurzes Stück in Strichrichtung
		var t := RoadGeometry.stroke_tangent(s, va)
		var t3 := Vector3(t.x, 0.0, t.y) * (-1.0 if rev else 1.0)
		var p0 := pts[0] if not pts.is_empty() else Vector3(p2[0].x, 0.0, p2[0].y)
		pts = PackedVector3Array([p0, p0 + t3 * 0.1])
		kv = PackedFloat32Array([va, vb])
	var cum := _cum(pts)
	var id := lane_len.size()
	lane_pts.append(pts)
	lane_cum.append(cum)
	lane_v.append(kv)
	lane_len.append(cum[cum.size() - 1])
	lane_env.append(_envelope(pts, cum))
	lane_runs.append(_runs(pts, cum))
	lane_stroke.append(int(s["id"]))
	lane_fwd.append(0 if rev else 1)
	lane_rank.append(rank)
	lane_side_u.append(-u if rev else u)
	lane_hw.append(float(s["hw"]))
	lane_walk.append(curb_walk)
	lane_opposite.append(-1)
	lane_from_node.append(from_node)
	lane_to_node.append(to_node)
	var to_j: Dictionary = junctions.get(to_node, {})
	lane_to_complex.append(int(to_j.get("complex", -1)))
	lane_to_kind.append(int(to_j.get("kind", -1)) if not to_j.is_empty() else -1)
	lane_lead_a.append(lead_start)
	lane_lead_b.append(lead_end)
	lane_closed.append(1 if bool(s["closed"]) else 0)
	lane_internal.append(0)
	lane_component.append(-1)
	lane_park.append(PackedVector2Array())
	lane_cross.append(PackedVector2Array())
	lane_lamps.append(PackedFloat32Array())
	lane_doors.append(PackedFloat32Array())
	return id


## Douglas-Peucker ohne Rekursion: 1 = Punkt bleibt
static func _simplify(p: PackedVector2Array, eps: float) -> PackedByteArray:
	var keep := PackedByteArray()
	keep.resize(p.size())
	keep.fill(0)
	if p.size() <= 2:
		keep.fill(1)
		return keep
	keep[0] = 1
	keep[p.size() - 1] = 1
	var stack: Array[Vector2i] = [Vector2i(0, p.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var a := p[span.x]
		var b := p[span.y]
		var best := -1.0
		var best_i := -1
		for i in range(span.x + 1, span.y):
			var d := Geometry2D.get_closest_point_to_segment(p[i], a, b).distance_to(p[i])
			if d > best:
				best = d
				best_i = i
		if best_i >= 0 and best > eps:
			keep[best_i] = 1
			stack.append(Vector2i(span.x, best_i))
			stack.append(Vector2i(best_i, span.y))
	return keep


static func _cum(pts: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(pts.size())
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i - 1].distance_to(pts[i])
		out[i] = acc
	return out


## Bremshülle: an jedem Punkt das Tempo, das die Krümmung dort erlaubt (Querbeschleunigung A_LAT), rückwärts so
## begrenzt, dass mit BRAKE_ENV vorher gebremst wird – der Wagen liest sie per Nachschlagen (env_at), ohne Vorausschau.
static func _envelope(pts: PackedVector3Array, cum: PackedFloat32Array) -> PackedFloat32Array:
	var n := pts.size()
	var env := PackedFloat32Array()
	env.resize(n)
	for i in n:
		var cap := V_TOP
		if i > 0 and i < n - 1:
			var d0 := pts[i] - pts[i - 1]
			var d1 := pts[i + 1] - pts[i]
			var l := 0.5 * (d0.length() + d1.length())
			if l > 0.01 and d0.length_squared() > 1e-6 and d1.length_squared() > 1e-6:
				var ang := absf(Vector2(d0.x, d0.z).angle_to(Vector2(d1.x, d1.z)))
				var kappa := ang / l
				if kappa > 1e-4:
					cap = minf(cap, sqrt(A_LAT / kappa))
		env[i] = cap
	for i in range(n - 2, -1, -1):
		var ds := cum[i + 1] - cum[i]
		env[i] = minf(env[i], sqrt(env[i + 1] * env[i + 1] + 2.0 * BRAKE_ENV * ds))
	return env


## Gerade Stücke: aufeinanderfolgende Segmente mit (fast) gleicher Richtung, mindestens RUN_MIN lang
static func _runs(pts: PackedVector3Array, cum: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	var k := 0
	while k < n - 1:
		var d0 := pts[k + 1] - pts[k]
		var dir0 := Vector2(d0.x, d0.z).normalized()
		var e := k + 1
		while e < n - 1:
			var d1 := pts[e + 1] - pts[e]
			if absf(dir0.angle_to(Vector2(d1.x, d1.z).normalized())) > RUN_ANGLE:
				break
			e += 1
		if cum[e] - cum[k] >= RUN_MIN:
			out.append(Vector2(cum[k], cum[e]))
		k = e
	return out


## Verbinder li -> lo bauen. Liefert den engsten Radius des Bogens; eingetragen wird er, wenn er weit genug ist,
## gewendet wird oder force gilt (einzige Ausfahrt). hammer: Wendehammer der Sackgasse (_hammer_of), sonst leer.
func _add_conn(li: int, lo: int, kind: int, complex: int, node: Vector2, uturn: bool, hammer: Dictionary,
		force := false) -> float:
	var a: PackedVector3Array = lane_pts[li]
	var b: PackedVector3Array = lane_pts[lo]
	var p0 := a[a.size() - 1]
	var t0 := _flat_dir(a[a.size() - 1] - a[a.size() - 2], Vector3.FORWARD)
	var p3 := b[0]
	var t3 := _flat_dir(b[1] - b[0], t0)
	var node3 := Vector3(node.x, 0.0, node.y)
	var pts: PackedVector3Array
	var turn := TURN_STRAIGHT
	var arc := Vector2(0.0, 0.0)
	if uturn:
		turn = TURN_UTURN
		if not hammer.is_empty():
			var got := _bulb_path(p0, p3, hammer["center"], hammer["dir"], float(hammer["neck"]), float(hammer["r"]))
			pts = got[0]
			arc = got[1]
		else:
			pts = _uturn_path(p0, t0, p3, node3)
			arc = Vector2(0.0, float(pts.size() - 1))
	else:
		var cr := t3.x * (-t0.z) + t3.z * t0.x   # t3 · rechts(t0): > 0 = rechts abbiegen
		if absf(atan2(cr, t0.dot(t3))) > deg_to_rad(STRAIGHT_DEG):
			turn = TURN_RIGHT if cr > 0.0 else TURN_LEFT
		pts = _cubic(p0, t0, p3, t3)
	var min_r := _min_radius(pts)
	if not uturn and not force and min_r < MIN_CONN_RADIUS:
		return min_r
	var id := conn_len.size()
	conn_pts.append(pts)
	conn_len.append(_cum(pts)[pts.size() - 1])
	conn_from.append(li)
	conn_to.append(lo)
	conn_turn.append(turn)
	conn_kind.append(kind)
	conn_complex.append(complex)
	conn_vmax.append(clampf(sqrt(A_LAT_CONN * min_r), 2.0, V_TOP))
	conn_arc.append(arc)
	lane_out[li].append(id)
	return min_r


func _add_ring_conn(l: int) -> void:
	var pts: PackedVector3Array = lane_pts[l]
	var id := conn_len.size()
	conn_pts.append(PackedVector3Array([pts[pts.size() - 1]]))
	conn_len.append(0.0)
	conn_from.append(l)
	conn_to.append(l)
	conn_turn.append(TURN_STRAIGHT)
	conn_kind.append(KIND_RING)
	conn_complex.append(-1)
	conn_vmax.append(V_TOP)
	conn_arc.append(Vector2.ZERO)
	lane_out[l].append(id)


## STUMMEL: Striche mit einem Sackgassenende, dessen Hammer nicht hineinpasst (Rückversatz gekürzt – dann zeichnet
## RoadGeometry._chain nur den Halbkreis mit der halben Fahrbahnbreite). Gemessen an der Standardstraße: unter ~13 m
## Knoten-zu-Knoten (Einmündung 4,5 m + Hammer 7,4 m + 1 m Mindestspur).
static func _find_stubs(strokes: Array, junctions: Dictionary) -> Dictionary:
	var out := {}
	for s: Dictionary in strokes:
		if bool(s["closed"]):
			continue
		for key: String in ["node_a", "node_b"]:
			var j: Dictionary = junctions.get(str(s[key]), {})
			if j.is_empty() or int(j["kind"]) != RoadGeometry.END:
				continue
			var arms: Array = j["arms"]
			var corners: Array = j["corners"]
			if arms.is_empty() or corners.is_empty():
				continue
			if float((arms[0] as Dictionary)["setback"]) + 1e-3 < float((corners[0] as Dictionary)["need_i"]):
				out[int(s["id"])] = true
	return out


## Der gezeichnete Wendehammer einer Sackgasse (wie RoadGeometry._bulb_at_mouth): Mitte = Mündungsmitte, um den
## Rückversatz zurück; dir = Fahrtrichtung in den Hammer; neck = Abstand Mitte – Beginn der Ausrundung; r = Radius.
static func _hammer_of(j: Dictionary) -> Dictionary:
	var arm: Dictionary = (j["arms"] as Array)[0]
	var corner: Dictionary = (j["corners"] as Array)[0]
	var pos: Vector2 = j["pos"]
	var away: Vector2 = arm["dir"]
	var center := pos
	var m: PackedVector2Array = arm.get("mouth", PackedVector2Array())
	if m.size() >= 5 and m[4].distance_to(m[0]) > 0.01:
		var nk := (m[4] - m[0]).normalized()
		var t := Vector2(nk.y, -nk.x)              # Strichrichtung an der Mündung (rn(t) = Normale)
		away = t if bool(arm["at_start"]) else -t   # vom Knoten weg
		center = m[2] - away * float(arm["setback"])
	var into := Vector3(-away.x, 0.0, -away.y).normalized()
	return {"center": Vector3(center.x, 0.0, center.y), "dir": into,
		"neck": maxf(float(corner["need_i"]) - 0.25, 0.0), "r": float(corner["r"])}


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-8 else fallback


## Kubischer Bogen von p0 (Richtung t0) nach p3 (Richtung t3), Griffe 0,42 × Sehne – nah am Kreisbogen
static func _cubic(p0: Vector3, t0: Vector3, p3: Vector3, t3: Vector3) -> PackedVector3Array:
	var chord := p0.distance_to(p3)
	if chord < 0.01:
		return PackedVector3Array([p0, p3])
	var h := 0.42 * chord
	var p1 := p0 + t0 * h
	var p2 := p3 - t3 * h
	var n := clampi(ceili(chord * 1.3), 8, 24)
	var out := PackedVector3Array()
	for i in n + 1:
		var u := float(i) / float(n)
		var w := 1.0 - u
		out.append(p0 * (w * w * w) + p1 * (3.0 * w * w * u) + p2 * (3.0 * w * u * u) + p3 * (u * u * u))
	out[0] = p0
	out[n] = p3
	return out


## Wenden an einer Kreuzung wie im Raster: gerade bis 1 m hinter die Knotenmitte, Halbkreis nach links hinüber
static func _uturn_path(p0: Vector3, t0: Vector3, p3: Vector3, node: Vector3) -> PackedVector3Array:
	var d := t0
	var r := d.cross(Vector3.UP)
	var c := node + d * 1.0
	if (c - p0).dot(d) < 0.5:
		c = p0 + d * 0.5
	var lat_in := (p0 - c).dot(r)
	var lat_out := (p3 - c).dot(r)
	var rho := maxf((lat_in - lat_out) * 0.5, 0.5)
	var cc := c + r * ((lat_in + lat_out) * 0.5)
	var out := PackedVector3Array([p0])
	for s in range(0, 17):
		var th := PI * float(s) / 16.0
		out.append(cc + r * (rho * cos(th)) + d * (rho * sin(th)))
	out.append(p3)
	return out


## Wendehammer: auf der Spur bis zum Beginn der Ausrundung (neck vor der Mitte c), S-Bogen hinaus auf den Kreis
## (Radius Hammer − max(Spurversatz, BULB_EDGE)), Halbkreis links herum um c, S-Bogen zurück auf die Gegenspur.
## Vorher begann der S-Bogen schon am Spurende (Radius Hammer − Spurversatz): Nachgerechnet für die Standardstraße kam
## die Wagenmitte dem Bordstein bis auf 0,62 m nahe – ein Taxi (3,27 m breit) ragte 1 m über den Gehweg. Jetzt bleibt
## sie überall ≥ 1,5 m vom Rand, wie auf der Geraden (engster Radius 4,2 m, Wendebahn 34 m).
## Liefert [Punkte, Vector2(erster, letzter Index des Halbkreises)] – nur der Halbkreis wird im Wendetempo gefahren.
static func _bulb_path(p0: Vector3, p3: Vector3, c: Vector3, d: Vector3, neck: float, bulb_r: float) -> Array:
	var r := d.cross(Vector3.UP)                  # rechts der Fahrtrichtung in den Hammer
	var lat_in := (p0 - c).dot(r)
	var lat_out := (p3 - c).dot(r)
	var rad := maxf(bulb_r - maxf(absf(lat_in), BULB_EDGE), 2.0)
	var a := c + r * rad
	var b := c - r * rad
	var out := PackedVector3Array([p0])
	var q_in := c + r * lat_in - d * neck
	if (q_in - p0).dot(d) > 0.3:
		out.append(q_in)
	var s_in := _cubic(out[out.size() - 1], d, a, d)
	for i in range(1, s_in.size()):
		out.append(s_in[i])
	var arc_a := out.size() - 1
	for s in range(1, 17):
		var th := PI * float(s) / 16.0
		out.append(c + r * (rad * cos(th)) + d * (rad * sin(th)))
	var arc_b := out.size() - 1
	var q_out := c + r * lat_out - d * neck
	var hold := (p3 - q_out).dot(-d) > 0.3
	var back := _cubic(b, -d, q_out if hold else p3, -d)
	for i in range(1, back.size()):
		out.append(back[i])
	if hold:
		out.append(p3)
	return [out, Vector2(float(arc_a), float(arc_b))]


## Engster Umkreisradius über je drei aufeinanderfolgende Punkte (INF = gerade)
static func _min_radius(pts: PackedVector3Array) -> float:
	var best := INF
	for i in range(1, pts.size() - 1):
		var a := Vector2(pts[i - 1].x, pts[i - 1].z)
		var b := Vector2(pts[i].x, pts[i].z)
		var c := Vector2(pts[i + 1].x, pts[i + 1].z)
		var cr := absf((b - a).cross(c - a))
		if cr < 1e-6:
			continue
		best = minf(best, a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * cr))
	return best


## Starke Zusammenhangskomponenten (Tarjan, ohne Rekursion). Hauptkomponente = größte Spurlänge.
func _components() -> void:
	var n := lane_count()
	var index_of := PackedInt32Array()
	index_of.resize(n)
	index_of.fill(-1)
	var low := PackedInt32Array()
	low.resize(n)
	var on_stack := PackedByteArray()
	on_stack.resize(n)
	on_stack.fill(0)
	var stack := PackedInt32Array()
	var counter := 0
	var comp := 0
	for root in n:
		if index_of[root] != -1:
			continue
		var work: Array[Vector2i] = [Vector2i(root, 0)]   # (Spur, nächster Verbinder)
		index_of[root] = counter
		low[root] = counter
		counter += 1
		stack.append(root)
		on_stack[root] = 1
		while not work.is_empty():
			var top: Vector2i = work[work.size() - 1]
			var v := top.x
			var outs: PackedInt32Array = lane_out[v]
			if top.y < outs.size():
				work[work.size() - 1] = Vector2i(v, top.y + 1)
				var w := conn_to[outs[top.y]]
				if index_of[w] == -1:
					index_of[w] = counter
					low[w] = counter
					counter += 1
					stack.append(w)
					on_stack[w] = 1
					work.append(Vector2i(w, 0))
				elif on_stack[w] == 1:
					low[v] = mini(low[v], index_of[w])
				continue
			work.pop_back()
			if not work.is_empty():
				var parent: int = work[work.size() - 1].x
				low[parent] = mini(low[parent], low[v])
			if low[v] == index_of[v]:
				while true:
					var x := stack[stack.size() - 1]
					stack.resize(stack.size() - 1)
					on_stack[x] = 0
					lane_component[x] = comp
					if x == v:
						break
				comp += 1
	var size := PackedFloat32Array()
	size.resize(comp)
	size.fill(0.0)
	for l in n:
		if lane_internal[l] == 0:
			size[lane_component[l]] += lane_len[l]
	main_component = -1
	var best := 0.0
	for c in comp:
		if size[c] > best:
			best = size[c]
			main_component = c


## Bordstein: erlaubte s-Bereiche (ohne Mündungszone und Zebrastreifen), Laternen und Türen an dieser Seite
func _curb_data(geo, doors: PackedVector2Array, lamps: Array) -> void:
	var cross_info: Array = geo.crosswalk_info if "crosswalk_info" in geo else []
	var by_stroke := {}
	for l in lane_count():
		if lane_walk[l] < PARK_WALK_MIN or lane_internal[l] == 1:
			continue
		var si := lane_stroke[l]
		if not by_stroke.has(si):
			by_stroke[si] = []
		(by_stroke[si] as Array).append(l)
		var length := lane_len[l]
		var lo := 0.0
		var hi := length
		if lane_closed[l] == 0:
			lo = maxf(0.0, CURB_MOUTH - lane_lead_a[l])
			hi = length - maxf(0.0, CURB_MOUTH - lane_lead_b[l])
		# Bereich für die Wagenmitte (wie CURB_MIN im Raster); Zebrastreifen prüft curb_ok mit der Wagenlänge
		var parts := PackedVector2Array()
		if hi - lo >= 5.0:
			parts.append(Vector2(lo, hi))
		lane_park[l] = parts
		var cuts := PackedVector2Array()
		for cw: Dictionary in cross_info:
			if int(cw.get("stroke", -1)) != si:
				continue
			var s0 := s_at_v(l, float(cw["v0"]))
			var s1 := s_at_v(l, float(cw["v1"]))
			cuts.append(Vector2(minf(s0, s1), maxf(s0, s1)))
		lane_cross[l] = cuts
	if by_stroke.is_empty():
		return
	# Laternen: an der Bordsteinseite dieser Spur (side −1 = rechts von a -> b, +1 = links)
	for lamp: Variant in lamps:
		if not (lamp is Dictionary):
			continue
		var si := int((lamp as Dictionary).get("stroke", -1))
		if not by_stroke.has(si):
			continue
		var side := int((lamp as Dictionary).get("side", 0))
		for l: int in by_stroke[si]:
			if side == (-1 if lane_fwd[l] == 1 else 1):
				lane_lamps[l].append(s_at_v(l, float((lamp as Dictionary).get("v", 0.0))))
	# Türen: auf den nächsten Strich projiziert, nur wenn sie am Gehweg dieser Seite liegen
	if geo.has_method("stroke_at"):
		for door in doors:
			var hit: Dictionary = geo.stroke_at(door, 16.0)
			if hit.is_empty() or not by_stroke.has(int(hit["stroke"])):
				continue
			for l: int in by_stroke[int(hit["stroke"])]:
				if float(hit["distance"]) > lane_hw[l] + lane_walk[l] + 1.5:
					continue
				if int(hit["side"]) == (-1 if lane_fwd[l] == 1 else 1):
					lane_doors[l].append(s_at_v(l, float(hit["v"])))


func _build_hash() -> void:
	for l in lane_count():
		var pts: PackedVector3Array = lane_pts[l]
		for k in pts.size() - 1:
			var id := _seg_lane.size()
			_seg_lane.append(l)
			_seg_k.append(k)
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			var steps := maxi(1, ceili(a.distance_to(b) / HASH_STEP))
			var cells := {}
			for i in steps + 1:
				var q := a.lerp(b, float(i) / float(steps))
				var cx := floori(q.x / HASH_CELL)
				var cz := floori(q.y / HASH_CELL)
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						cells[Vector2i(cx + dx, cz + dz)] = true
			for cell: Vector2i in cells:
				if not _hash.has(cell):
					_hash[cell] = []
				(_hash[cell] as Array).append(id)


func _finish_stats(road_km: float) -> void:
	var lane_m := 0.0
	var curb_m := 0.0
	var main_lanes := 0
	for l in lane_count():
		if lane_component[l] != main_component or lane_internal[l] == 1:
			continue
		main_lanes += 1
		lane_m += lane_len[l]
		for p: Vector2 in lane_park[l]:
			curb_m += p.y - p.x
	stats = {"lane_km": lane_m / 1000.0, "curb_km": curb_m / 1000.0, "road_km": road_km, "lanes": lane_count(),
		"connectors": conn_len.size(), "main_lanes": main_lanes, "stubs": stub_strokes.size(), "forced": forced_conns}


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Wie viele Wagen passen auf diese Karte? share = world.traffic der Mission (0..1). Eine leere Karte hat 0.
func scaled_counts(share: float) -> Dictionary:
	var lane_km := float(stats.get("lane_km", 0.0))
	var curb_km := float(stats.get("curb_km", 0.0))
	var road_km := float(stats.get("road_km", 0.0))
	var cars := roundi(minf(float(Config.CAR_COUNT), lane_km * CAR_PER_LANE_KM) * share)
	var parked := roundi(minf(float(Config.PARKED_CAR_COUNT), curb_km * PARKED_PER_CURB_KM) * share)
	var garbage := 0
	if road_km >= GARBAGE_MIN_KM and lane_km > 0.0:
		garbage = mini(Config.GARBAGE_TRUCK_COUNT, maxi(1, int(road_km / GARBAGE_KM)))
	return {"cars": cars, "parked": parked, "garbage": garbage, "lane_km": lane_km, "curb_km": curb_km}


## Segment von lane, auf dem s liegt
func seg_at(lane: int, s: float) -> int:
	var cum: PackedFloat32Array = lane_cum[lane]
	return clampi(cum.bsearch(s, true) - 1, 0, maxi(cum.size() - 2, 0))


func lane_point(lane: int, s: float) -> Vector3:
	var pts: PackedVector3Array = lane_pts[lane]
	var cum: PackedFloat32Array = lane_cum[lane]
	var k := seg_at(lane, s)
	var span := cum[k + 1] - cum[k]
	var f := clampf((s - cum[k]) / span, 0.0, 1.0) if span > 1e-6 else 0.0
	return pts[k].lerp(pts[k + 1], f)


func lane_tangent(lane: int, s: float) -> Vector3:
	var pts: PackedVector3Array = lane_pts[lane]
	var k := seg_at(lane, s)
	return _flat_dir(pts[k + 1] - pts[k], Vector3.FORWARD)


## Punkte der Spur von s0 bis s1: Anfang, alle Stützpunkte dazwischen, Ende (immer mindestens zwei verschiedene)
func slice(lane: int, s0: float, s1: float) -> PackedVector3Array:
	var pts: PackedVector3Array = lane_pts[lane]
	var cum: PackedFloat32Array = lane_cum[lane]
	var out := PackedVector3Array([lane_point(lane, s0)])
	for i in pts.size():
		if cum[i] > s0 + 0.01 and cum[i] < s1 - 0.01:
			out.append(pts[i])
	var end := lane_point(lane, s1)
	if end.distance_to(out[out.size() - 1]) < 0.01:
		if out.size() >= 2:
			return out
		end = out[0] + lane_tangent(lane, s0) * 0.05
	out.append(end)
	return out


## Tempo der Bremshülle bei s (linear zwischen den Punkten – das liegt unter der Bremskurve, also sicher)
func env_at(lane: int, s: float) -> float:
	var env: PackedFloat32Array = lane_env[lane]
	var cum: PackedFloat32Array = lane_cum[lane]
	var k := seg_at(lane, s)
	var span := cum[k + 1] - cum[k]
	var f := clampf((s - cum[k]) / span, 0.0, 1.0) if span > 1e-6 else 0.0
	return lerpf(env[k], env[k + 1], f)


## Gerades Stück, das s enthält (Vector2(-1, -1) = keines)
func run_at(lane: int, s: float) -> Vector2:
	for r: Vector2 in lane_runs[lane]:
		if s >= r.x - 0.01 and s <= r.y + 0.01:
			return r
	return Vector2(-1.0, -1.0)


func has_run(lane: int, min_len: float) -> bool:
	for r: Vector2 in lane_runs[lane]:
		if r.y - r.x >= min_len:
			return true
	return false


## Strich-v -> Spur-s (lineare Zuordnung über die Stützpunkte)
func s_at_v(lane: int, v: float) -> float:
	var vs: PackedFloat32Array = lane_v[lane]
	var cum: PackedFloat32Array = lane_cum[lane]
	var n := vs.size()
	if n < 2:
		return 0.0
	var up := vs[n - 1] >= vs[0]
	if (up and v <= vs[0]) or (not up and v >= vs[0]):
		return 0.0
	for k in n - 1:
		var a := vs[k]
		var b := vs[k + 1]
		if (up and v <= b) or (not up and v >= b):
			var f := (v - a) / (b - a) if absf(b - a) > 1e-6 else 0.0
			return lerpf(cum[k], cum[k + 1], clampf(f, 0.0, 1.0))
	return cum[n - 1]


## Lot von p auf die Spur: {s, point, tangent, distance, lateral (+ = rechts der Fahrtrichtung)}
func project(lane: int, p: Vector3) -> Dictionary:
	var q := Vector2(p.x, p.z)
	var radius := 8.0
	while radius <= 64.0:
		var got := _project_near(lane, q, radius)
		if not got.is_empty():
			return got
		radius *= 2.0
	# weit weg: alle Segmente der Spur
	var pts: PackedVector3Array = lane_pts[lane]
	var best := INF
	var best_k := 0
	var best_q := Vector2.ZERO
	for k in pts.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(q, Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z))
		var d := c.distance_squared_to(q)
		if d < best:
			best = d
			best_k = k
			best_q = c
	return _hit(lane, best_k, best_q, q)


func _project_near(lane: int, q: Vector2, radius: float) -> Dictionary:
	var best := INF
	var best_k := -1
	var best_q := Vector2.ZERO
	var pts: PackedVector3Array = lane_pts[lane]
	var seen := {}
	for cx in range(floori((q.x - radius) / HASH_CELL), floori((q.x + radius) / HASH_CELL) + 1):
		for cz in range(floori((q.y - radius) / HASH_CELL), floori((q.y + radius) / HASH_CELL) + 1):
			for id: int in _hash.get(Vector2i(cx, cz), []):
				if _seg_lane[id] != lane or seen.has(id):
					continue
				seen[id] = true
				var k := _seg_k[id]
				var c := Geometry2D.get_closest_point_to_segment(q, Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z))
				var d := c.distance_squared_to(q)
				if d < best:
					best = d
					best_k = k
					best_q = c
	if best_k < 0 or sqrt(best) > radius:
		return {}
	return _hit(lane, best_k, best_q, q)


func _hit(lane: int, k: int, c: Vector2, q: Vector2) -> Dictionary:
	var pts: PackedVector3Array = lane_pts[lane]
	var cum: PackedFloat32Array = lane_cum[lane]
	var a := Vector2(pts[k].x, pts[k].z)
	var t := _flat_dir(pts[k + 1] - pts[k], Vector3.FORWARD)
	var rel := q - c
	return {"lane": lane, "s": cum[k] + a.distance_to(c), "point": Vector3(c.x, 0.0, c.y), "tangent": t,
		"distance": rel.length(), "lateral": rel.x * (-t.z) + rel.y * t.x}


## Nächste Spur bis max_dist: {lane, s, point, tangent, distance, lateral} oder {}. want_dir: nur Spuren, die grob in
## diese Richtung laufen. Innere Spuren (in Kreuzungskomplexen) nur auf Wunsch.
func nearest_lane(p: Vector3, max_dist := 40.0, want_dir := Vector3.ZERO, allow_internal := false) -> Dictionary:
	var found := nearest_lanes(p, max_dist, 1, want_dir, allow_internal)
	return found[0] if not found.is_empty() else {}


## Die count nächsten Spuren (je Spur der nächste Punkt), nach Abstand sortiert
func nearest_lanes(p: Vector3, max_dist: float, count: int, want_dir := Vector3.ZERO, allow_internal := false) -> Array:
	var q := Vector2(p.x, p.z)
	var per_lane := {}
	var seen := {}
	for cx in range(floori((q.x - max_dist) / HASH_CELL), floori((q.x + max_dist) / HASH_CELL) + 1):
		for cz in range(floori((q.y - max_dist) / HASH_CELL), floori((q.y + max_dist) / HASH_CELL) + 1):
			for id: int in _hash.get(Vector2i(cx, cz), []):
				if seen.has(id):
					continue
				seen[id] = true
				var l := _seg_lane[id]
				if lane_internal[l] == 1 and not allow_internal:
					continue
				var k := _seg_k[id]
				var pts: PackedVector3Array = lane_pts[l]
				if want_dir != Vector3.ZERO and _flat_dir(pts[k + 1] - pts[k], Vector3.ZERO).dot(want_dir) < 0.3:
					continue
				var c := Geometry2D.get_closest_point_to_segment(q, Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z))
				var d := c.distance_to(q)
				if d > max_dist:
					continue
				var prev: Variant = per_lane.get(l)
				if prev == null or d < float((prev as Array)[0]):
					per_lane[l] = [d, k, c]
	var rows: Array = []
	for l: int in per_lane:
		var e: Array = per_lane[l]
		rows.append([float(e[0]), l, int(e[1]), e[2]])
	rows.sort_custom(func(x: Array, y: Array) -> bool:
		return float(x[0]) < float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
	var out: Array = []
	for row: Array in rows:
		if out.size() >= count:
			break
		out.append(_hit(int(row[1]), int(row[2]), row[3], q))
	return out


## Ziele für den Streckenplaner um p: bis zu 4 Spuren in 40 m (beide Richtungen), sonst die nächste überhaupt
func goals_near(p: Vector3) -> Array:
	var found := nearest_lanes(p, 40.0, 4)
	var radius := 80.0
	while found.is_empty() and radius <= 1600.0:
		found = nearest_lanes(p, radius, 1)
		radius *= 2.0
	var out: Array = []
	for hit: Dictionary in found:
		out.append({"lane": int(hit["lane"]), "s": float(hit["s"]), "point": hit["point"]})
	return out


## Abstand der Wagenmitte von der Straßenmitte, wenn er an dieser Spur am Bordstein steht (wie traffic._curb_lateral:
## Innenkante 5 cm hinter der Bordsteinkante, mindestens hw + 1,25 = PARK_CURB, höchstens 10 cm vor der Fassade)
func curb_lateral(lane: int, half_width: float) -> float:
	var hw := lane_hw[lane]
	var facade := hw + lane_walk[lane] - 0.1
	return clampf(hw + half_width + 0.05, hw + 1.25, maxf(hw + 1.25, facade - half_width))


## Stellplatzmitte neben der Spur bei s (flach)
func curb_point(lane: int, s: float, half_width: float) -> Vector3:
	var t := lane_tangent(lane, s)
	var right := t.cross(Vector3.UP)
	return lane_point(lane, s) + right * (curb_lateral(lane, half_width) - lane_side_u[lane])


## Darf ein Wagen (halbe Länge hl) bei s am Bordstein stehen? Erlaubter Bereich, Laternen, Türen – ohne Physik.
func curb_ok(lane: int, s: float, hl: float) -> bool:
	var extra := maxf(0.0, hl - 2.3)   # lange Wagen ragen sonst in die Mündung (wie traffic._curb_slot_free)
	var inside := false
	for p: Vector2 in lane_park[lane]:
		if s >= p.x + extra and s <= p.y - extra:
			inside = true
			break
	if not inside:
		return false
	for c: Vector2 in lane_cross[lane]:
		if s + hl > c.x - CROSS_CLEAR and s - hl < c.y + CROSS_CLEAR:
			return false
	var lamp_gap := maxf(LAMP_CLEAR, hl + 0.4)
	for lamp in lane_lamps[lane]:
		if absf(s - lamp) < lamp_gap:
			return false
	for door in lane_doors[lane]:
		if absf(s - door) < hl + DOOR_CLEAR:
			return false
	return true


## Spuren, auf denen eingesetzt werden darf (Hauptkomponente, nicht innen, lang genug)
func _spawn_lanes(min_len: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for l in lane_count():
		if lane_component[l] == main_component and lane_internal[l] == 0 and lane_len[l] >= min_len:
			out.append(l)
	return out


## Startplätze für count fahrende Wagen: je Spur alle SPAWN_GAP ein Platz (Phase gewürfelt), daraus count gezogen
func spawn_slots(rng: RandomNumberGenerator, count: int) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	if count <= 0:
		return slots
	var all: Array[Dictionary] = []
	for l in _spawn_lanes(SPAWN_END + 3.0):
		var hi := lane_len[l] - SPAWN_END
		var s := 1.0 + rng.randf() * minf(SPAWN_GAP, maxf(0.0, hi - 1.0))
		while s <= hi:
			all.append({"lane": l, "s": s})
			s += SPAWN_GAP
	var n := all.size()
	for i in mini(count, n):
		var j := i + rng.randi() % (n - i)
		var tmp: Dictionary = all[i]
		all[i] = all[j]
		all[j] = tmp
		slots.append(all[i])
	return slots


## Einzelner Startplatz (Ersatz, Dienstwagen): zufällige Spur der Hauptkomponente, s im vorderen Teil. {} = keine.
func random_slot(rng: RandomNumberGenerator) -> Dictionary:
	var lanes := _spawn_lanes(SPAWN_END + 3.0)
	if lanes.is_empty():
		return {}
	var l := lanes[rng.randi() % lanes.size()]
	return {"lane": l, "s": rng.randf_range(1.0, maxf(1.0, lane_len[l] - SPAWN_END))}


## Stellplätze für count abgestellte Wagen: Bereiche nach Länge gewichtet, Laternen, Türen und Zebrastreifen frei.
## ECHTE WAGENLÄNGEN (seit die SW-Wagen gleichmäßig größer sind, vehicle_builder.CAR_SCALE): Der Typ wird erst danach
## gewürfelt (graph_traffic._spawn_parked_car), darum gilt für jeden Platz die halbe Länge des LÄNGSTEN Typs, der
## gewürfelt werden kann (park_half_length, Taxi 6,57 m) – Laternen-/Türlücke (curb_ok) und Abstand Mitte zu Mitte
## (2 · halbe Länge + PARK_GAP, mindestens PARK_SPACING). Vorher eine mittlere Länge 4,6 m: Streife, Feuerwehr und Taxi
## überdeckten ihren Nachbarn. [{lane, s}]
func park_slots(rng: RandomNumberGenerator, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if count <= 0:
		return out
	var parts: Array = []   # [Spur, Bereich]
	var total := 0.0
	for l in lane_count():
		if lane_component[l] != main_component:
			continue
		for p: Vector2 in lane_park[l]:
			parts.append([l, p])
			total += p.y - p.x
	if parts.is_empty() or total <= 0.0:
		return out
	var half := park_half_length()
	var spacing := maxf(PARK_SPACING, 2.0 * half + PARK_GAP)
	var placed := {}   # Spur -> Array[float]
	var tries := 0
	while out.size() < count and tries < count * 12:
		tries += 1
		var pick := rng.randf() * total
		var chosen: Array = parts[parts.size() - 1]
		for e: Array in parts:
			var p: Vector2 = e[1]
			pick -= p.y - p.x
			if pick <= 0.0:
				chosen = e
				break
		var l: int = chosen[0]
		var range_s: Vector2 = chosen[1]
		if range_s.y - range_s.x < 5.0:
			continue
		var s := rng.randf_range(range_s.x + 2.5, range_s.y - 2.5)
		if not curb_ok(l, s, half):
			continue
		var free := true
		for other: float in placed.get(l, []):
			if absf(other - s) < spacing:
				free = false
				break
		if not free:
			continue
		if not placed.has(l):
			placed[l] = []
		(placed[l] as Array).append(s)
		out.append({"lane": l, "s": s})
	return out


## Halbe Länge des längsten Wagens, der am Bordstein abgestellt werden kann (VehicleBuilder.TYPES mit weight > 0, echte
## skalierte Maße). Einmal gelesen; zur Laufzeit geladen statt vorgeladen (keine Ladekette Spurgraph -> Wagenbau).
static var _park_half := -1.0


static func park_half_length() -> float:
	if _park_half > 0.0:
		return _park_half
	var half := 2.3
	var script: Variant = load("res://scripts/vehicles/vehicle_builder.gd")
	if script is Script:
		var types: Variant = (script as Script).get_script_constant_map().get("TYPES")
		if types is Dictionary:
			for spec: Variant in (types as Dictionary).values():
				if spec is Dictionary and float((spec as Dictionary).get("weight", 0.0)) > 0.0:
					half = maxf(half, float((spec as Dictionary).get("length", 4.6)) * 0.5)
	_park_half = half
	return half
