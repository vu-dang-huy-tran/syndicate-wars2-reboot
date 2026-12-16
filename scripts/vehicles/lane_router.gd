extends RefCounted
## lane_router.gd – FREIE KARTE: Streckenplaner über den Spurgraph (road_graph.gd). A* über Spuren, die Verbinder sind
## die Übergänge. Kosten = Fahrzeit (Spur: Länge / V_LANE, Verbinder: Länge / V_CONN) plus Abbiegestrafe (rechts 1 s,
## links 3 s, Wenden 30 s – letzter Ausweg, aber erlaubt wie im Raster). Mehrere Ziele (bis zu 4 Spuren nahe dem
## Klick, beide Richtungen): gewonnen hat das billigste. Gerechnet wird nur beim Klick oder bei einem Einsatz, nie je Bild.
##
## Ergebnis: {lanes: PackedInt32Array (Startspur zuerst, Zielspur zuletzt), goal_lane, goal_s} oder {} (kein Weg).
## avoid_lane: diese Spur möglichst nicht wieder befahren (Umkehr vor einem Hindernis – der Planer kennt keine
## Hindernisse und führte sonst über eine Wende gleich wieder hinein). Sie kostet AVOID_PENALTY, gesperrt ist sie nicht.

const V_LANE := 8.0
const V_CONN := 4.0
const V_BOUND := 13.0          # schneller fährt niemand: Schätzung Luftlinie / V_BOUND unterschätzt immer (A* bleibt exakt)
const PENALTY := [0.0, 3.0, 1.0, 30.0]   # nach RoadGraph.TURN_*: geradeaus, links, rechts, wenden
const AVOID_PENALTY := 120.0


static func find(graph, from_lane: int, from_s: float, goals: Array, can_uturn := true, avoid_lane := -1) -> Dictionary:
	if graph == null or goals.is_empty():
		return {}
	var n: int = graph.lane_count()
	if from_lane < 0 or from_lane >= n:
		return {}
	var goal_s := {}
	var goal_pts: Array[Vector3] = []
	for goal: Dictionary in goals:
		var l := int(goal.get("lane", -1))
		if l < 0 or l >= n:
			continue
		var s := float(goal.get("s", 0.0))
		if not goal_s.has(l) or s < float(goal_s[l]):
			goal_s[l] = s
		goal_pts.append(goal.get("point", graph.lane_point(l, s)))
	if goal_s.is_empty():
		return {}
	var lane_len: PackedFloat32Array = graph.lane_len
	var lane_out: Array = graph.lane_out
	var lane_pts: Array = graph.lane_pts
	var conn_to: PackedInt32Array = graph.conn_to
	var conn_turn: PackedInt32Array = graph.conn_turn
	var conn_len: PackedFloat32Array = graph.conn_len
	var g := PackedFloat32Array()
	g.resize(n)
	g.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)
	closed.fill(0)
	var best_cost := INF
	var best_lane := -1
	# Kosten am ANFANG einer Spur; die Startspur beginnt "hinter" dem Wagen (negativ), ihr Ende kostet (Länge − s)/V
	g[from_lane] = -from_s / V_LANE
	if goal_s.has(from_lane) and float(goal_s[from_lane]) >= from_s - 0.5:
		best_cost = maxf(0.0, (float(goal_s[from_lane]) - from_s) / V_LANE)
		best_lane = from_lane
	var heap := Heap.new()
	heap.push(g[from_lane] + _h(lane_pts[from_lane][0], goal_pts), from_lane)
	while not heap.is_empty():
		var f := heap.top_key()
		var lane := heap.pop()
		if closed[lane] == 1:
			continue
		closed[lane] = 1
		if f >= best_cost:
			break
		var end_cost := g[lane] + lane_len[lane] / V_LANE
		for c: int in lane_out[lane]:
			var turn := conn_turn[c]
			if turn == 3 and not can_uturn:
				continue
			var m := conn_to[c]
			var cost := end_cost + conn_len[c] / V_CONN + float(PENALTY[turn])
			if m == avoid_lane:
				cost += AVOID_PENALTY
			if cost >= g[m]:
				continue
			g[m] = cost
			prev[m] = lane
			if goal_s.has(m):
				var total := cost + float(goal_s[m]) / V_LANE
				if total < best_cost:
					best_cost = total
					best_lane = m
			heap.push(cost + _h(lane_pts[m][0], goal_pts), m)
	if best_lane < 0:
		return {}
	var lanes := PackedInt32Array()
	var cur := best_lane
	var guard := 0
	while cur >= 0 and guard <= n:
		lanes.append(cur)
		if cur == from_lane:
			break
		cur = prev[cur]
		guard += 1
	if lanes.is_empty() or lanes[lanes.size() - 1] != from_lane:
		return {}
	lanes.reverse()
	return {"lanes": lanes, "goal_lane": best_lane, "goal_s": float(goal_s[best_lane])}


## Schätzung: Luftlinie zum nächsten Ziel bei Höchsttempo (unterschätzt immer)
static func _h(p: Vector3, goals: Array[Vector3]) -> float:
	var best := INF
	for q in goals:
		best = minf(best, Vector2(p.x - q.x, p.z - q.z).length())
	return best / V_BOUND


## Binärer Min-Heap über gepackte Felder (Schlüssel = geschätzte Gesamtkosten, Wert = Spur)
class Heap:
	var keys := PackedFloat32Array()
	var vals := PackedInt32Array()

	func is_empty() -> bool:
		return keys.is_empty()

	func top_key() -> float:
		return keys[0]

	func push(key: float, val: int) -> void:
		keys.append(key)
		vals.append(val)
		var i := keys.size() - 1
		while i > 0:
			var parent := (i - 1) >> 1
			if keys[parent] <= keys[i]:
				break
			_swap(i, parent)
			i = parent

	func pop() -> int:
		var out := vals[0]
		var last := keys.size() - 1
		keys[0] = keys[last]
		vals[0] = vals[last]
		keys.resize(last)
		vals.resize(last)
		var i := 0
		while true:
			var l := 2 * i + 1
			var r := l + 1
			var m := i
			if l < last and keys[l] < keys[m]:
				m = l
			if r < last and keys[r] < keys[m]:
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return out

	func _swap(a: int, b: int) -> void:
		var k := keys[a]
		keys[a] = keys[b]
		keys[b] = k
		var v := vals[a]
		vals[a] = vals[b]
		vals[b] = v
