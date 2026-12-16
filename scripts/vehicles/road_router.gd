extends RefCounted
## road_router.gd – Streckenplaner für den Spielerwagen: Breitensuche über das Kreuzungsraster von
## traffic.gd (Vector2i-Zellen). Ergebnis ist die Liste der Kreuzungen, die der Wagen der Reihe nach
## anfahren soll (traffic.set_route).
##
## Warum eine eigene Suche und kein NavMesh: Autos fahren auf Fahrspuren, nicht auf Flächen. Das Raster
## hat 14 x 14 = 196 Kreuzungen (15 x 15 Blöcke, die Straßen liegen dazwischen), die Suche läuft nur bei einem
## Klick – das kostet nichts.
##
## Zwei Regeln bilden die Fahrweise von _plan_leg nach:
##   - Wenden nur als LETZTE Wahl: An einer Kreuzung geht es geradeaus, links oder rechts weiter; zurück
##     (Wendebogen) erst danach und nie dort, wo traffic.allows_uturn nein sagt (Skywalk-Pfeiler in der
##     Kreuzungsmitte). Die Breitensuche nimmt so bei gleich vielen Kreuzungen immer den Weg ohne Wende –
##     aber ein Ziel hinter dem Wagen erreicht sie mit einer Wende statt mit einer Runde um den Block.
##     Weil an einer Kreuzung nicht jede Richtung erlaubt ist, ist ein Suchzustand Zelle + Anfahrtrichtung.
##   - Der erste Abschnitt steht meist schon fest: traffic.route_start liefert den Startzustand – die
##     Kreuzung vor dem Wagen, solange ihre Kurve noch ersetzbar ist, sonst die Kreuzung hinter der Kurve.
##
## Kein Zufall – die Reihenfolge des Stadtaufbaus (Config.CITY_SEED) bleibt unberührt.

const DIRECTIONS := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const MAX_STEPS := 900  # 196 Zellen x 4 Anfahrtsrichtungen = 784: mehr Zustände gibt es nicht


## Route von der (schon feststehenden) Zelle start, die in Richtung come_from angefahren wird, bis goal.
## Rückgabe: [start, ..., goal] – die Liste, die traffic.set_route erwartet. Leer, wenn es keinen Weg gibt.
## avoid_cell/avoid_dir: diese eine Spur (von avoid_cell in Richtung avoid_dir) nie befahren – traffic nach einer
## Umkehr vor einem Hindernis (die Suche kennt keine Hindernisse und führte sonst über eine Wende gleich wieder
## hinein). Ohne Angabe (avoid_dir = ZERO) gilt keine Sperre.
static func find(traffic, start: Vector2i, come_from: Vector3, goal: Vector2i,
		avoid_cell := Vector2i(-1, -1), avoid_dir := Vector3.ZERO) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	if start == goal:
		route.append(start)
		return route
	# Zustand: "x,y,dir" -> Vorgängerzustand. Die Richtung gehört dazu, weil nicht überall gewendet werden
	# darf: Dieselbe Zelle aus einer anderen Richtung hat andere Abzweigungen.
	var came := {}
	var queue: Array = [[start, come_from]]
	came[_key(start, come_from)] = null
	var steps := 0
	while not queue.is_empty() and steps < MAX_STEPS:
		steps += 1
		var state: Array = queue.pop_front()
		var cell: Vector2i = state[0]
		var dir: Vector3 = state[1]
		# Geradeaus/links/rechts zuerst, Wenden zuletzt (nur wo erlaubt)
		var moves: Array[Vector3] = []
		for candidate: Vector3 in DIRECTIONS:
			if candidate != -dir:
				moves.append(candidate)
		if traffic.allows_uturn(cell):
			moves.append(-dir)
		for candidate: Vector3 in moves:
			if not traffic.has_neighbor(cell, candidate):
				continue
			if cell == avoid_cell and candidate == avoid_dir:
				continue
			var next := cell + Vector2i(roundi(candidate.x), roundi(candidate.z))
			var key := _key(next, candidate)
			if came.has(key):
				continue
			came[key] = state
			if next == goal:
				return _unwind(came, [next, candidate])
			queue.append([next, candidate])
	return route


## Zustandskette rückwärts auflösen und die Zellen in Fahrtreihenfolge zurückgeben.
static func _unwind(came: Dictionary, state: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var current = state
	while current != null:
		cells.append(current[0])
		current = came.get(_key(current[0], current[1]))
	cells.reverse()
	return cells


static func _key(cell: Vector2i, dir: Vector3) -> String:
	return "%d,%d,%d,%d" % [cell.x, cell.y, roundi(dir.x), roundi(dir.z)]
