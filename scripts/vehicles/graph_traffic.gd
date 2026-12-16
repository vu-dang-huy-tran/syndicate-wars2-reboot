extends "res://scripts/vehicles/traffic.gd"
## graph_traffic.gd – FREIE KARTE (city.base = "freeform"): Autoverkehr auf dem Spurgraph (road_graph.gd) statt auf dem
## Kreuzungsraster. main.gd setzt ihn NUR auf freien Karten ein; die Rasterstadt fährt unverändert mit traffic.gd.
##
## GRUNDSATZ: Der ganze Fahrkern bleibt geerbt – Punktliste abfahren, Bremsen, Abstand, Figuren, Kreuzungssperre,
## Schweben (Rollen, Drohnen-Nicken), Salto-Wende, Bodenwende, Gleiten an den Bordstein, Panik, Schaden, Schlafen,
## grober Schritt. Hier wird nur ersetzt, was im Raster aus Kreuzungszellen und Blockabständen gerechnet wurde:
##   - Strecke (_plan_leg): Spurstück ab s bis zum Spurende, dahinter die KURVENKETTE: Verbinder, bei inneren Spuren
##     (kurze Stücke im selben Kreuzungskomplex) weiter durch die Spur und den nächsten Verbinder, bis eine normale Spur
##     beginnt. EINE Sperre (Komplex) für die ganze Kette. Nur über Übergänge (Knick, Verjüngung, Ringnaht): keine
##     Sperre, keine Haltelinie. car.cell = Vector2i(Komplex, 0) ist der Sperrschlüssel.
##   - Abzweigung: EIN _rng.randi() je Strecke wie im Raster; zufällig nur in der Hauptkomponente, Sackgasse = Wenden im
##     Hammer, Flucht weg von der Gefahr, Route aus dem Planer (lane_router.gd) für Spieler, Polizei und Müllabfuhr.
##   - leg_dir ist die Richtung des GERADEN Segments, auf dem der Wagen gerade fährt: So rechnen die geerbten Prüfungen
##     (Wenden, Einparken, Ausparken) im örtlichen Rahmen der Spur.
##   - Hindernisse voraus werden ENTLANG DES EIGENEN WEGES gemessen (_blocker): Auf einer gekrümmten Spur läge der
##     Vordermann sonst schon nach 10 m neben dem Blickstrahl.
##   - Die Salto-Wende und die Bodenwende gehen auf geraden Stücken mit Gegenspur; Radius, Salto-Versatz, Kopffreiheit und
##     Rammbreite kommen aus DER Spur (_lane_off/_road_hw, roads_plan §4 Etappe 1) – nicht aus den Rasterkonstanten. So
##     fahren alte Karten mit 6-m-Straßen weiter wie bisher und neue mit 9-m-Straßen wie die Rasterstadt.
##   - WENDEHAMMER: NPC-Wagen fahren am Ende einer Sackgasse sichtbar im Bogen durch den Hammer (road_graph._bulb_path),
##     nur BULB_LOOP_SHARE nimmt dort den Salto. Vorher plante JEDER Wagen mit Platz dafür die Wende in der Luft schon
##     auf der Geraden davor – der Hammer blieb leer (Testlauf 1b: nie beobachtet).
##   - Eine Kurvenkette fährt nie zweimal durch dieselbe innere Spur (Stummel-Kreise, siehe road_graph "STUMMEL").
## Die Haken in traffic.gd (_on_lane_straight, _has_way_back, _cruise_speed, ...) haben im Raster genau die alten
## Ausdrücke als Körper – dort ändert sich nichts.

const RoadGraph = preload("res://scripts/vehicles/road_graph.gd")
const LaneRouter = preload("res://scripts/vehicles/lane_router.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const GroundIndex = preload("res://scripts/world/freeform/ground_index.gd")

## Virtuelle Kreuzungsmitte: Im Raster liegt die Mündung (Gehwegecke) ROAD_HALF_WIDTH (4,5 m, vorher 3) vor der
## Kreuzungsmitte, und die geerbten Formeln der Wende in der Luft ziehen genau das wieder ab. Die freie Karte misst ab der
## echten Mündung und zählt dieselbe Strecke dazu – sie hebt sich auf, die Breite der echten Straße spielt keine Rolle.
const HALF_STREET := ROAD_HALF_WIDTH
## Bodenwende/Salto nur bei plausiblem Abstand zur Gegenspur (Mitte zu Mitte): 6-m-Straße 3,0, 9-m-Straße 4,5. Vorher
## musste er genau 2 · Config.LANE_OFFSET sein – mit der 9-m-Rasterspur wendete auf alten Karten niemand mehr.
const WAY_BACK_GAP := Vector2(2.4, 7.0)
const CHAIN_HOPS := 8              # so viele Verbinder höchstens in einer Kurvenkette (Komplexe sind klein)
const LOOP_RUN_MIN := 30.0         # Salto nur auf Spuren mit einem so langen geraden Stück
const CURB_SEARCH := 120.0         # Platzsuche am Bordstein höchstens so weit voraus (Physikabfragen)
const CHAIN_PROBE := 12.0          # Figurensuche entlang der Kurvenkette: alle so viele Meter ein Rasterblick
const BULB_LOOP_SHARE := 0.35      # so viele NPC-Wenden am Ende einer Sackgasse gehen trotzdem in die Luft (fest je
                                   # Wagen und Sackgasse); der Rest fährt durch den Wendehammer

var graph: RoadGraph = null
var _park_lane := -1                       # spawn_parked: an dieser Spur steht der Wagen, der gerade gebaut wird
var _chain_hammer := false                 # die zuletzt gebaute Kurvenkette wendet in einem Wendehammer
var _look := PackedVector3Array()          # Weg voraus für _blocker (Puffer)
var _look_cum := PackedFloat32Array()
var _look_dir := Vector3.FORWARD           # Richtung des Wegstücks am letzten Treffer von _along_look


func setup(ctx: BuildContext, crowd: CrowdSpawner, squad: Squad, count: int, sound_effects: Node = null,
		_removed_junctions: Array = []) -> void:
	_crowd = crowd
	_squad = squad
	_sfx = sound_effects
	_stop_gap = Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH + 0.5
	_builder = VehicleBuilder.new(ctx)
	_hazard_mat = ctx.materials.emissive(HAZARD_COLOR, HAZARD_ENERGY)
	_slot_query.shape = _slot_box
	_slot_query.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_LOOSE
	_loop_query.shape = _loop_box
	_loop_query.collision_mask = Config.LAYER_BUILDINGS
	graph = RoadGraph.active
	surface_hook = Callable(self, "_surface")
	if graph == null or graph.lane_count() == 0:
		return
	if count < 0:
		count = int(graph.scaled_counts(1.0)["cars"])
	var slots := graph.spawn_slots(ctx.rng, count)
	for k in slots.size():
		_spawn_car([slots[k]["lane"], slots[k]["s"]], ctx.rng, k)


func _exit_tree() -> void:
	surface_hook = Callable()   # statisches Callable auf diesen Knoten darf das Programmende nicht überleben


## Flächenabfrage für die statischen _on_road/_curb_base (traffic.surface_hook)
func _surface(x: float, z: float, what: int) -> Variant:
	var gi = GroundIndex.active
	if what == SURFACE_ROAD:
		return gi != null and gi.is_road(x, z)
	if gi != null and gi.paved_at(x, z):
		return Terrain.ground_at(x, z) - Config.SIDEWALK_HEIGHT
	return Terrain.height_at(x, z)


func has_roads() -> bool:
	return graph != null and graph.lane_count() > 0


# ==============================================================================
#  EINSETZEN
# ==============================================================================

## edge = [Spur, s]
func _spawn_car(edge: Array, rng: RandomNumberGenerator, k: int, wanted_type := "") -> Car:
	var car := Car.new()
	var type_name: String = wanted_type if wanted_type != "" else _builder.random_type()
	var visual := _builder.build(type_name)
	var spec: Dictionary = VehicleBuilder.TYPES[type_name]
	car.node = visual["node"]
	car.type_name = type_name
	car.node.name = "%s_%d" % [car.node.name, k]
	car.half_length = float(spec["length"]) / 2.0
	car.half_width = float(spec["width"]) / 2.0
	car.lightbar.assign(visual["lightbar"])
	car.beacon = visual["beacon"]
	car.beacon_colors = visual["beacon_colors"]
	car.tail_light = visual["tail_light"]
	car.hover_parts.assign(visual["hover"])
	car.headlight = visual["headlight"]
	car.lamps = visual.get("lamps", [])
	car.max_speed = rng.randf_range(7.0, 10.0)
	if type_name == "garbage":
		car.max_speed *= 0.72
	car.phase = rng.randf() * TAU
	_hover_setup(car, spec)
	add_child(car.node)
	_plan_leg_at(car, int(edge[0]), float(edge[1]))
	car.heading = _dir_of(car.points[1] - car.points[0], car.leg_dir)
	car.yaw = atan2(-car.heading.x, -car.heading.z)
	_place(car, car.points[0], HOVER_HEIGHT, 0.0, 1.0)
	car.speed = minf(car.max_speed, graph.env_at(car.lane, car.lane_s0))
	_hover_reset(car)
	cars.append(car)
	awake.append(car)
	return car


func spawn_service(type_name: String) -> Car:
	if graph == null or not VehicleBuilder.TYPES.has(type_name):
		return null
	var slot := graph.random_slot(_rng)
	for attempt in 12:
		if slot.is_empty() or not _spawn_area_busy([slot["lane"], slot["s"]]):
			break
		slot = graph.random_slot(_rng)
	if slot.is_empty():
		return null
	return _spawn_car([slot["lane"], slot["s"]], _rng, cars.size(), type_name)


func _respawn_car() -> void:
	if graph == null:
		return
	for attempt in 20:
		var slot := graph.random_slot(_rng)
		if slot.is_empty():
			return
		var edge := [slot["lane"], slot["s"]]
		var start := graph.lane_point(int(slot["lane"]), float(slot["s"]))
		var clear := not _spawn_area_busy(edge)
		if clear:
			for other in cars:
				var p: Vector3 = other.node.position
				if Vector2(p.x - start.x, p.z - start.z).length() < 14.0:
					clear = false
					break
		if clear:
			_spawn_car(edge, _rng, cars.size() + randi() % 100000)
			return


## Steht jemand auf den ersten 20 m der Spur ab dem Startplatz?
func _spawn_area_busy(edge: Array) -> bool:
	if graph == null:
		return false
	var lane := int(edge[0])
	var s := float(edge[1])
	var from := graph.lane_point(lane, s)
	var to := graph.lane_point(lane, minf(s + 20.0, graph.lane_len[lane]))
	var reach := graph.lane_hw[lane] - absf(graph.lane_side_u[lane]) + 2.0   # 6-m-Straße 3,5, 9-m-Straße 4,25
	for probe: Vector3 in [from, from.lerp(to, 0.5), to]:
		for walker: Node3D in _nearby_walkers(probe):
			var p := walker.global_position
			var closest := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0.0, p.z), from, to)
			if Vector2(closest.x - p.x, closest.z - p.z).length() < reach:
				return true
	return false


## Abgestellte Wagen an den Bordstein (Stellplätze aus dem Spurgraph, Würfel des Stadtbaus wie im Raster)
func spawn_parked(count: int, rng: RandomNumberGenerator) -> void:
	if graph == null:
		return
	var slots := graph.park_slots(rng, count)
	for i in slots.size():
		var lane := int(slots[i]["lane"])
		var s := float(slots[i]["s"])
		var dir := graph.lane_tangent(lane, s)
		var right := dir.cross(Vector3.UP)
		# Grundlage wie im Raster (PARK_CURB = hw + 1,25 ab Straßenmitte); breite Wagen rückt _spawn_parked_car nach DER
		# Spur hinaus (_curb_shift -> RoadGraph.curb_lateral), nicht nach dem Rasterquerschnitt. Wie im Raster kein Taxi
		# (CURB_MAX_WIDTH): auf 3,5-m-Gehwegen ragte es 0,58 m in die Fahrspur.
		var spot := graph.lane_point(lane, s) + right * (graph.lane_hw[lane] + 1.25 - graph.lane_side_u[lane])
		_park_lane = lane
		var car := _spawn_parked_car(spot, dir, rng, cars.size(), CURB_MAX_WIDTH, right)
		_park_lane = -1
		if car == null:
			continue
		car.lane = lane
		car.lane_s0 = s


## Versatz von der Grundlinie hw + 1,25 an den Bordstein DIESER Spur (traffic._curb_shift)
func _curb_shift(half_width: float) -> float:
	if graph == null or _park_lane < 0:
		return super(half_width)
	return graph.curb_lateral(_park_lane, half_width) - (graph.lane_hw[_park_lane] + 1.25)


func spawn_parked_at(spots: Array, rng: RandomNumberGenerator) -> void:
	parking_spots = spots.duplicate()
	for spot: Dictionary in spots:
		var pos: Vector3 = spot["pos"]
		var yaw: float = spot["yaw"]
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var car := _spawn_parked_car(pos, dir, rng, cars.size(), BAY_MAX_WIDTH)
		if car != null:
			car.lane = -1   # Ausparken sucht die nächste Spur


# ==============================================================================
#  STRECKENPLANUNG
# ==============================================================================

func _plan_leg(car: Car) -> void:
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if graph == null or graph.lane_count() == 0:
		_stand_still(car, pos)
		return
	if car.next_lane >= 0:
		_plan_leg_at(car, car.next_lane, 0.0)
		return
	# Ende einer Sackgasse ohne Ausfahrt erreicht (grober Schritt, oder eine Kette ohne Verbinder): auf die Gegenspur
	if car.lane >= 0 and graph.lane_opposite[car.lane] >= 0:
		var opp := graph.lane_opposite[car.lane]
		_plan_leg_at(car, opp, float(graph.project(opp, pos)["s"]))
		return
	var hit := graph.nearest_lane(pos, 60.0)
	if hit.is_empty():
		_stand_still(car, pos)
		return
	_plan_leg_at(car, int(hit["lane"]), float(hit["s"]))


## Neue Strecke auf lane ab s: Spurstück bis zum Ende, dahinter die Kurvenkette. Dieselben Entscheidungen wie
## traffic._plan_leg (Autopilot-Platzsuche, Route, Flucht, Zufallswende in der Luft, seltenes Wenden an der Kreuzung).
func _plan_leg_at(car: Car, lane: int, s: float) -> void:
	var length := graph.lane_len[lane]
	s = clampf(s, 0.0, maxf(0.0, length - 0.05))
	car.lane = lane
	car.merge_end = 0
	car.lane_s0 = s
	var start := graph.lane_point(lane, s)
	var dir := graph.lane_tangent(lane, s)
	car.leg_dir = dir
	# Autopilot nach dem Aussteigen: auf jeder neuen Geraden nach einem freien Bordsteinplatz sehen
	if car.park_on_arrive and car.curb_slot == Vector3.INF:
		var slot := _find_slot_on(car, lane, s)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, dir, none, false)
	if car.routing and not car.route.is_empty() and car.route[0].x == lane:
		car.route.pop_front()
	var options := _options(car, lane)
	var uturn_c := _uturn_conn(lane)
	var chosen := uturn_c
	var roll := 0
	if not options.is_empty():
		roll = _rng.randi()
		chosen = options[roll % options.size()]
	var loopable := _lane_loopable(car, lane, dir, start)
	car.loop_wish = LoopReason.NONE
	if car.routing:
		if car.route.is_empty():
			car.stop_at = Vector3.INF   # Ziel: auf dieser Geraden wird angehalten
		else:
			var wanted := _conn_to_lane(lane, car.route[0].x)
			if wanted >= 0:
				chosen = wanted
			else:
				car.route.clear()   # Route passt nicht mehr: hier anhalten
	elif car.panic_time > 0.0:
		chosen = _flee_conn(car, lane, options, uturn_c, chosen)
	elif loopable and not options.is_empty() and float((roll >> 16) % 1000) < loop_chance() * 1000.0:
		# Zufallswende in der Luft irgendwo auf dieser Geraden (Stelle aus weiteren Bits DESSELBEN Wurfs)
		car.loop_wish = LoopReason.RANDOM
		car.loop_at = LOOP_AT_MIN + LOOP_AT_SPAN * float((roll >> 8) & 255) / 255.0
	elif not loopable and uturn_c >= 0 and not options.is_empty() and car.half_length * 2.0 < UTURN_MAX_LENGTH \
			and float((roll >> 16) % 1000) < Config.CAR_UTURN_CHANCE * 1000.0:
		chosen = uturn_c
	_set_chain(car, graph.slice(lane, s, length), chosen, roll)
	car.index = 1
	if chosen < 0 and not (car.routing and car.route.is_empty()):
		# Sackgasse ohne Wendemöglichkeit (Einbahnstraße ins Nichts): am Spurende anhalten
		car.routing = true
		car.route.clear()
		car.arrived = false
		car.stop_target = car.points[car.curve_from]
	# Jede andere Wende (Flucht, Route, Kreuzung) lieber vorher auf der Geraden in der Luft – die Wendekurve bleibt
	# Rückfall. Im Wendehammer nur der Anteil BULB_LOOP_SHARE (_air_turn_wanted), sonst wird er sichtbar umfahren.
	# Nicht, wenn er auf dieser Geraden sein Ziel hat: Vor einer Sackgasse drehte er sonst in der Luft um, BEVOR er am
	# Ziel ist (Testlauf: Spielerziel am Wendehammer, der Wagen landete 60 m davor auf der Gegenspur und hielt dort).
	if car.uturn and loopable and car.loop_wish == LoopReason.NONE and not (car.routing and car.route.is_empty()) \
			and _air_turn_wanted(car):
		car.loop_wish = LoopReason.PLANNED
		car.loop_at = LOOP_AT_MIN
	car.creep_walker = null
	car.creep_watch = null
	car.creep_time = 0.0
	if car.routing and car.route.is_empty():
		_set_stop_near(car)


## Punktliste = pts (Spurstück) + Kurvenkette ab Verbinder first. Setzt alles, was der Fahrkern über die Kurve wissen will.
func _set_chain(car: Car, pts: PackedVector3Array, first: int, roll: int) -> void:
	var points := pts
	var curve_from := points.size() - 1
	var cur := first
	var any_turn := false
	var uturn := false
	var arc_from := 0
	var arc_to := 0
	var needs_lock := false
	var vmax := INF
	var next := -1
	var hops := 0
	var visited := {car.lane: true}   # innere Spuren dieser Kette: keine zweimal (Stummel-Kreise)
	_chain_hammer = false
	while cur >= 0:
		hops += 1
		var cp: PackedVector3Array = graph.conn_pts[cur]
		var before := points.size() - 1
		for i in range(1, cp.size()):
			points.append(cp[i])
		var turn := graph.conn_turn[cur]
		if turn != RoadGraph.TURN_STRAIGHT:
			any_turn = true
		if turn == RoadGraph.TURN_UTURN and not uturn:
			uturn = true
			# Wendetempo nur im eigentlichen Bogen (im Hammer: der Halbkreis, nicht die S-Bögen davor und danach)
			var arc: Vector2 = graph.conn_arc[cur]
			arc_from = before + int(arc.x) - curve_from
			arc_to = before + int(arc.y) - curve_from
			_chain_hammer = graph.lane_to_kind[graph.conn_from[cur]] == RoadGeometry.END
		var kind := graph.conn_kind[cur]
		if kind == RoadGeometry.JUNCTION or kind == RoadGeometry.END:
			needs_lock = true
		vmax = minf(vmax, graph.conn_vmax[cur])
		var m := graph.conn_to[cur]
		next = m
		if graph.lane_internal[m] == 0 or hops >= CHAIN_HOPS:
			break
		# innere Spur: ganz durchfahren, dann den nächsten Verbinder anhängen (dieselbe Sperre)
		var lp: PackedVector3Array = graph.lane_pts[m]
		for i in range(1, lp.size()):
			points.append(lp[i])
		if car.routing and not car.route.is_empty() and car.route[0].x == m:
			car.route.pop_front()
		visited[m] = true
		cur = _internal_choice(car, m, roll, hops, visited)
		if cur < 0:
			next = -1
			break
	var n := points.size()
	if first < 0 or next < 0:
		# keine Ausfahrt: ein Stummelpunkt hinter dem Spurende hält die Punktliste im gewohnten Schema
		points.append(points[n - 1] + _dir_of(points[n - 1] - points[n - 2], car.leg_dir) * 0.3)
		n += 1
		next = -1
	car.points = points
	car.curve_from = curve_from
	car.next_lane = next
	car.conn = first
	car.cell = Vector2i(graph.lane_to_complex[car.lane], 0)
	car.lock_free = not needs_lock
	car.turning = any_turn or vmax < car.max_speed * 0.85
	car.uturn = uturn
	car.arc_from = arc_from
	car.arc_to = arc_to
	car.curve_vmax = vmax
	car.direction = graph.lane_tangent(next, 0.0) if next >= 0 else _dir_of(points[n - 1] - points[n - 2], car.leg_dir)
	car.cum = RoadGraph._cum(points)


## Kurvenkette ab first neu bauen, das Spurstück davor bleibt (auch ein Ausparkstück)
func _rechain(car: Car, first: int) -> void:
	var pts := PackedVector3Array()
	for i in car.curve_from + 1:
		pts.append(car.points[i])
	_set_chain(car, pts, first, int(car.phase * 1000003.0))
	if car.stop_at != Vector3.INF and car.stop_index > car.curve_from:
		car.stop_at = Vector3.INF
		car.stop_index = 0
		if car.routing and car.route.is_empty():
			_set_stop_near(car)
	var air := car.uturn and _air_turn_wanted(car)
	if air and car.loop_wish == LoopReason.NONE and not (car.routing and car.route.is_empty()) \
			and _lane_loopable(car, car.lane, car.leg_dir, car.points[0]):
		car.loop_wish = LoopReason.PLANNED
		car.loop_at = LOOP_AT_MIN
	elif not air and car.loop_wish == LoopReason.PLANNED:
		car.loop_wish = LoopReason.NONE


## Zufallsauswahl ohne Wenden. Aus der Hauptkomponente heraus nie (von dort käme ein Wagen nicht mehr überall hin),
## und nicht in kurze Stichstraßen im Komplex (die Kette hielte die Sperre bis zur Rückkehr) – außer es gibt nichts anderes.
func _options(car: Car, lane: int) -> Array[int]:
	var out: Array[int] = []
	var spur: Array[int] = []
	var main := graph.main_component
	var in_main := graph.lane_component[lane] == main
	for c: int in graph.lane_out[lane]:
		if graph.conn_turn[c] == RoadGraph.TURN_UTURN:
			continue
		var m := graph.conn_to[c]
		if in_main and graph.lane_component[m] != main:
			continue
		if graph.lane_internal[m] == 1 and graph.lane_to_kind[m] == RoadGeometry.END:
			spur.append(c)
			continue
		out.append(c)
	if out.is_empty() and car.routing:
		return spur
	return out if not out.is_empty() else spur


func _uturn_conn(lane: int) -> int:
	for c: int in graph.lane_out[lane]:
		if graph.conn_turn[c] == RoadGraph.TURN_UTURN:
			return c
	return -1


func _conn_to_lane(lane: int, target: int) -> int:
	for c: int in graph.lane_out[lane]:
		if graph.conn_to[c] == target:
			return c
	return -1


## Ausfahrt aus einer inneren Spur: Route, sonst Zufall aus denselben Bits, sonst irgendeine (auch Wenden). Spuren,
## die diese Kette schon befahren hat (visited), nur, wenn es gar nichts anderes gibt – vorher lief ein Wagen aus einem
## kurzen Stummel über die Wende an der Kreuzung wieder hinein, acht Verbinder lang und dann von vorn.
func _internal_choice(car: Car, m: int, roll: int, hop: int, visited := {}) -> int:
	if car.routing and not car.route.is_empty():
		var c := _conn_to_lane(m, car.route[0].x)
		if c >= 0:
			return c
		car.route.clear()
	var options := _options(car, m)
	var fresh: Array[int] = []
	for c: int in options:
		if not visited.has(graph.conn_to[c]):
			fresh.append(c)
	if not fresh.is_empty():
		options = fresh
	if options.is_empty():
		var outs: PackedInt32Array = graph.lane_out[m]
		var u := _uturn_conn(m)
		if u >= 0 and not visited.has(graph.conn_to[u]):
			return u
		for c: int in outs:
			if not visited.has(graph.conn_to[c]):
				return c
		if u >= 0:
			return u
		return outs[0] if not outs.is_empty() else -1
	if car.panic_time > 0.0 and not car.routing:
		return _flee_conn(car, m, options, -1, options[0])
	return options[(roll >> ((hop * 5) % 24)) % options.size()]


## Die Wende dieser Kette lieber in der Luft (geplanter Salto) als auf der Wendekurve? Ja – außer im WENDEHAMMER: Dort
## fahren NPC-Wagen sichtbar im Bogen herum, dafür ist er gebaut. Nur BULB_LOOP_SHARE von ihnen nimmt den Salto (fest je
## Wagen und Sackgasse, ohne Würfel: die Zufallsfolge des übrigen Verkehrs bleibt). Spielerwagen und Flucht wie bisher.
func _air_turn_wanted(car: Car) -> bool:
	if not _chain_hammer or car.driver != null or car.panic_time > 0.0:
		return true
	var pick := posmod(hash(Vector2i(car.lane, int(car.phase * 100000.0))), 1000)
	return float(pick) < BULB_LOOP_SHARE * 1000.0


## Flucht in Panik: die Ausfahrt, die am weitesten von panic_from wegführt; liegt die Gefahr voraus, auch Wenden
func _flee_conn(car: Car, lane: int, options: Array[int], uturn_c: int, fallback: int) -> int:
	var length := graph.lane_len[lane]
	var end := graph.lane_point(lane, length)
	var away := Vector3(end.x - car.panic_from.x, 0.0, end.z - car.panic_from.z)
	if away.length_squared() < 0.01:
		return fallback
	away = away.normalized()
	var best := fallback
	var best_score := -INF
	for c in options:
		var score := graph.lane_tangent(graph.conn_to[c], 0.0).dot(away)
		if score > best_score:
			best_score = score
			best = c
	var dir := graph.lane_tangent(lane, length)
	var danger_ahead := (car.panic_from - graph.lane_point(lane, 0.0)).dot(dir) > 0.0
	if uturn_c >= 0 and danger_ahead and (-dir).dot(away) > best_score:
		best = uturn_c
	return best


## Kann dieser Wagen auf dieser Spur in der Luft wenden? Größe (geerbt) plus Gegenspur und ein langes gerades Stück.
func _lane_loopable(car: Car, lane: int, dir: Vector3, start: Vector3) -> bool:
	return graph.lane_opposite[lane] >= 0 and graph.has_run(lane, LOOP_RUN_MIN) and _loop_capable(car, dir, start)


## SPURMASSE JE WAGEN (traffic._lane_off/_road_hw): halber Abstand zur Gegenspur bzw. eigener Spurversatz, halbe Fahrbahn
## des Strichs. Ohne Spur (Parkplatz, gerade abgestellt) die Rasterwerte.
func _lane_off(car: Car) -> float:
	if graph == null or car.lane < 0 or car.lane >= graph.lane_count():
		return Config.LANE_OFFSET
	var opp := graph.lane_opposite[car.lane]
	if opp >= 0:
		return 0.5 * (graph.lane_side_u[car.lane] + graph.lane_side_u[opp])
	return maxf(absf(graph.lane_side_u[car.lane]), 0.5)


func _road_hw(car: Car) -> float:
	if graph == null or car.lane < 0 or car.lane >= graph.lane_count():
		return ROAD_HALF_WIDTH
	return graph.lane_hw[car.lane]


## Ohne Straßen: stehen bleiben, wo er ist (leere Karte)
func _stand_still(car: Car, pos: Vector3) -> void:
	var fwd := car.heading if car.heading != Vector3.ZERO else Vector3.FORWARD
	car.points = PackedVector3Array([pos, pos + fwd * 0.1])
	car.index = 1
	car.curve_from = 1
	car.merge_end = 0
	car.cum = PackedFloat32Array()
	car.lane = -1
	car.next_lane = -1
	car.lock_free = true
	car.routing = true
	car.arrived = true
	car.leg_dir = fwd


static func _dir_of(v: Vector3, fallback: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-8 else fallback


static func _route_of(lanes: PackedInt32Array, from: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(from, lanes.size()):
		out.append(Vector2i(lanes[i], 0))
	return out


## Spur-s von pos auf dem geraden Segment, auf dem der Wagen fährt (sonst Lot auf die ganze Spur)
func _lane_s(car: Car, pos: Vector3) -> float:
	if car.lane < 0 or graph == null:
		return 0.0
	var n := car.points.size()
	if car.cum.size() == n and n >= 2 and car.index <= car.curve_from:
		var k := clampi(car.index, maxi(car.merge_end, 0) + 1, maxi(car.curve_from, 1))
		var a := car.points[k - 1]
		var seg := car.points[k] - a
		var l2 := seg.length_squared()
		var t := clampf((pos - a).dot(seg) / l2, 0.0, 1.0) if l2 > 1e-8 else 0.0
		return car.lane_s0 + car.cum[k - 1] + t * sqrt(l2)
	return float(graph.project(car.lane, pos)["s"])


# ==============================================================================
#  FAHREN (Kern geerbt)
# ==============================================================================

func _drive(car: Car, delta: float, t: float) -> void:
	# leg_dir = Richtung des geraden Segments unter dem Wagen (beim Ausparken: das erste Segment der Spur)
	if not car.looping and not car.turning_back and not car.gliding and car.index <= car.curve_from:
		var k := maxi(car.index, maxi(car.merge_end, 0) + 1)
		if k >= 1 and k < car.points.size():
			var d := car.points[k] - car.points[k - 1]
			d.y = 0.0
			if d.length_squared() > 1e-4:
				car.leg_dir = d.normalized()
	super._drive(car, delta, t)


func _on_unpark_stretch(car: Car) -> bool:
	return car.index <= car.merge_end


func _on_lane_straight(car: Car) -> bool:
	return car.index <= car.curve_from and car.index > maxi(car.merge_end, 0)


func _needs_lock(car: Car) -> bool:
	return not car.lock_free


## Bremshülle der Spur: vor Kurven der Straße selbst rechtzeitig langsamer (geerbte Kurvenbremse gilt weiter)
func _cruise_speed(car: Car, pos: Vector3) -> float:
	if graph == null or car.lane < 0 or car.index > car.curve_from or car.cum.size() != car.points.size():
		return car.max_speed
	var k := car.index
	var s := car.lane_s0 + car.cum[k - 1] + car.points[k - 1].distance_to(pos)
	return minf(car.max_speed, graph.env_at(car.lane, s))


## In der Kette: an echten Kreuzungen wie im Raster (TURN_SPEED_FACTOR), über Übergänge voll – beides höchstens so
## schnell, wie der engste Bogen erlaubt
func _curve_factor(car: Car) -> float:
	var f := 1.0 if car.lock_free else TURN_SPEED_FACTOR
	return minf(f, car.curve_vmax / maxf(car.max_speed, 0.1))


## Haltepunkt auf dem Spurstück (bis zum Kurvenanfang) möglichst nah an stop_target; in der Kette: an ihrem Ende
func _set_stop_near(car: Car) -> void:
	var flat := Vector3(car.stop_target.x, 0.0, car.stop_target.z)
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if car.index > car.curve_from:
		car.stop_at = car.points[car.points.size() - 1]
		car.stop_index = car.points.size() - 1
		return
	var first := maxi(car.index, maxi(car.merge_end, 0) + 1)
	car.stop_at = car.points[car.curve_from]
	car.stop_index = car.curve_from
	var best := INF
	for i in range(first, car.curve_from + 1):
		var a: Vector3 = pos if i == car.index else car.points[i - 1]
		var q := Geometry3D.get_closest_point_to_segment(flat, a, car.points[i])
		var d := q.distance_squared_to(flat)
		if d < best:
			best = d
			car.stop_at = q
			car.stop_index = i


## Ausparken: eigene Spur um den Einfädelpunkt frei (von hinten 12 m, vorn eine Wagenlänge)?
func _merge_clear(car: Car) -> bool:
	if car.merge_end < 1 or car.merge_end + 1 >= car.points.size():
		return true
	var join: Vector3 = car.points[car.merge_end]
	var dir := _dir_of(car.points[car.merge_end + 1] - join, car.leg_dir)
	var right := dir.cross(Vector3.UP)
	for other: Car in _cars_near(join):
		if other == car:
			continue
		var rel := other.node.position - join
		if absf(rel.x * right.x + rel.z * right.z) >= LANE_CLEARANCE_CARS:
			continue
		var along := rel.x * dir.x + rel.z * dir.z
		if along > -12.0 - other.half_length and along < car.half_length + other.half_length + 1.0:
			return false
	return true


## Weg voraus entlang der Punktliste (flach), bis max_len; reicht sie nicht, geradeaus in car.direction weiter
func _build_look(car: Car, pos: Vector3, max_len: float) -> void:
	_look.clear()
	_look_cum.clear()
	_look.append(pos)
	_look_cum.append(0.0)
	var acc := 0.0
	var prev := pos
	for i in range(car.index, car.points.size()):
		var p := car.points[i]
		var d := prev.distance_to(p)
		if d < 1e-4:
			continue
		if acc + d >= max_len:
			_look.append(prev + (p - prev) * ((max_len - acc) / d))
			_look_cum.append(max_len)
			return
		acc += d
		_look.append(p)
		_look_cum.append(acc)
		prev = p
	_look.append(prev + car.direction * (max_len - acc))
	_look_cum.append(max_len)


## Lot von p (flach) auf den Weg voraus: Vector2(Weg bis zum Lotpunkt, Seitenabstand). Setzt _look_dir.
func _along_look(p: Vector3, max_len: float) -> Vector2:
	var best := INF
	var along := INF
	for i in _look.size() - 1:
		if _look_cum[i] > max_len:
			break
		var a := _look[i]
		var b := _look[i + 1]
		var q := Geometry3D.get_closest_point_to_segment(p, a, b)
		var d := Vector2(p.x - q.x, p.z - q.z).length_squared()
		if d < best:
			best = d
			along = _look_cum[i] + a.distance_to(q)
			_look_dir = _dir_of(b - a, _look_dir)
	return Vector2(along, sqrt(best))


## Was steht voraus? Wie traffic._blocker (dieselben Ergebnisse in _block_dist/_block_walker/_block_stuck), aber
## ENTLANG DES WEGES gemessen: Abstand = Weg bis zum Lotpunkt, Spur = Seitenabstand zum Weg.
func _blocker(car: Car, pos: Vector3, _aim: Vector3) -> Blocker:
	_block_walker = null
	_block_dist = INF
	_block_stuck = false
	_bump_room = INF
	if car.parked:
		return Blocker.NONE
	var result := Blocker.NONE
	var brake := car.speed * car.speed / (2.0 * BRAKING)
	_build_look(car, pos, CAR_GRID_CELL)
	if car.panic_time <= 0.0 and car.rush_time <= 0.0:
		var look := clampf(brake + car.half_length + 1.5, LOOK_AHEAD_WALKERS, GRID_CELL)
		var reach := maxf(LANE_CLEARANCE_WALKERS, car.half_width + 0.45)
		var r2 := (look + reach) * (look + reach)
		var car_on_road := _on_road(pos)   # beim Ausparken vom Gehweg zählt jeder, der im Weg steht
		for walker: Node3D in _nearby_walkers(pos):
			if walker == car.creep_walker:
				continue
			var p := walker.global_position
			if (p.x - pos.x) * (p.x - pos.x) + (p.z - pos.z) * (p.z - pos.z) > r2:
				continue
			var hit := _along_look(Vector3(p.x, 0.0, p.z), look)
			# Wer schon unter der Karosserie steht, hält den Wagen nicht fest
			if hit.x < car.half_length or hit.x > look or hit.x >= _block_dist or hit.y >= reach:
				continue
			if car_on_road and not _on_road(p):
				continue   # wartet auf dem Gehweg, will nicht über die Straße
			_block_dist = hit.x
			_block_walker = walker
			result = Blocker.WALKER
		if result == Blocker.WALKER:
			_block_stuck = _is_standing(_block_walker)
	# Wracks und gelandete Flugwagen: auch beim Auflösen von Blockaden nicht durchfahren
	var fixed_look := minf(maxf(LOOK_AHEAD_CARS, brake + car.half_length + 3.5), CAR_GRID_CELL)
	for wreck in wrecks:
		if not is_instance_valid(wreck):
			continue
		var w := wreck.position
		var hit := _along_look(Vector3(w.x, 0.0, w.z), fixed_look)
		if hit.x > 0.5 and hit.x <= fixed_look and hit.y < LANE_CLEARANCE_CARS and hit.x < _block_dist:
			_block_dist = hit.x
			_block_walker = null
			_block_stuck = true
			result = Blocker.CAR
	for flyer in _lane_blocks:
		var f := flyer.node.position
		var hit := _along_look(Vector3(f.x, 0.0, f.z), fixed_look)
		if hit.x > 0.5 and hit.x <= fixed_look and hit.y < LANE_CLEARANCE_CARS and hit.x < _block_dist:
			_block_dist = hit.x
			_block_walker = null
			_block_stuck = true
			result = Blocker.CAR
	var right := car.heading.cross(Vector3.UP)
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var rel := other.node.position - pos
		var look := minf(maxf(LOOK_AHEAD_CARS, brake + car.half_length + other.half_length + 1.0), CAR_GRID_CELL)
		if other.turning_back:
			# Wendet quer über beide Spuren: Hindernis für jeden, egal in welche Richtung er fährt
			var ahead := rel.x * car.heading.x + rel.z * car.heading.z
			if ahead > 0.5 and ahead <= look and ahead < _block_dist \
					and absf(rel.x * right.x + rel.z * right.z) < _tb_clearance(other):
				_block_dist = ahead
				_block_walker = null
				_block_stuck = true
				result = Blocker.CAR
			continue
		if rel.x * rel.x + rel.z * rel.z > (look + 3.0) * (look + 3.0):
			continue
		var hit := _along_look(Vector3(other.node.position.x, 0.0, other.node.position.z), look)
		if hit.x <= 0.5 or hit.x > look or hit.y >= LANE_CLEARANCE_CARS:
			continue
		# Querverkehr ignorieren (Kreuzungen regelt die Sperre); sieht der andere uns vor sich, folgt keiner dem anderen
		if other.heading.dot(_look_dir) < 0.2 or -rel.dot(other.heading) > 0.5:
			continue
		# Stoßstangen-Grenze gilt immer, auch beim Auflösen einer Kreisblockade (traffic.CAR_BUMP_GAP)
		_bump_room = minf(_bump_room, hit.x - car.half_length - other.half_length - CAR_BUMP_GAP)
		if car.escape_time > 0.0 or hit.x >= _block_dist:
			continue
		_block_dist = hit.x
		_block_walker = null
		_block_stuck = _stands_for_good(other)
		result = Blocker.CAR
	return result


# ==============================================================================
#  KREUZUNGSSPERRE
# ==============================================================================

## Punkte entlang der Kurvenkette, um die herum Figuren gesucht werden (Einfahrt, alle CHAIN_PROBE Meter, Ausfahrt)
func _chain_probes(car: Car) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := car.points.size()
	var from := mini(car.curve_from, n - 1)
	out.append(car.points[from])
	var acc := 0.0
	for i in range(from + 1, n):
		acc += car.points[i - 1].distance_to(car.points[i])
		if acc >= CHAIN_PROBE:
			out.append(car.points[i])
			acc = 0.0
	out.append(car.points[n - 1])
	return out


## Wie traffic._junction_problem (Rückgabe 0/1/2/4), nur mit der Kurvenkette statt der Rasterkreuzung: Figuren im
## Kreuzungspolygon des Komplexes zählen immer, auf Zebrastreifen und Fahrbahn nur stehende.
func _junction_problem(car: Car, reckless: bool) -> int:
	var n := car.points.size()
	var exit: Vector3 = car.points[n - 1]
	var out := car.direction
	var out_right := out.cross(Vector3.UP)
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	var entry: Vector3 = car.points[mini(car.curve_from, n - 1)]
	var complex := car.cell.x
	if not reckless:
		var gi = GroundIndex.active
		var reach := car.half_width + WALKER_GAP
		var seen := {}
		for probe: Vector3 in _chain_probes(car):
			for walker: Node3D in _nearby_walkers(probe):
				if seen.has(walker):
					continue
				seen[walker] = true
				var p := walker.global_position
				if not _on_road(p):
					continue
				# Wer über einen Zebrastreifen GEHT, ist vorbei, bis der Wagen dort ist. Im Kreuzungspolygon zählt jeder.
				if not _is_standing(walker):
					var jc: int = gi.junction_at(p.x, p.z) if gi != null else -1
					if complex < 0 or jc != complex:
						continue
				if _near_route(car, pos, Vector3(p.x, 0.0, p.z), out, reach):
					return 1
		# ... und stehend in der Ausfahrt (dort hielte sie den Wagen noch IN der Kette fest)
		var tail := LOOK_AHEAD_WALKERS + 1.0
		for walker: Node3D in _nearby_walkers(exit + out * (tail * 0.5)):
			var p := walker.global_position
			if not _is_standing(walker) or not _on_road(p):
				continue
			var rel := p - exit
			var along := rel.x * out.x + rel.z * out.z
			if along > -0.5 and along < tail \
					and absf(rel.x * out_right.x + rel.z * out_right.z) < maxf(LANE_CLEARANCE_WALKERS, car.half_width + 0.45):
				return 1
	# Feste Hindernisse: in der Ausfahrt, in der Kette selbst oder geradeaus in der Zufahrt bis hinter die Mündung
	var need_fixed := _stop_gap + 2.0 + LOOK_AHEAD_CARS + car.half_length - TURN_LEAD + 1.0
	var reach_fixed := car.half_width + 1.3
	var lane_right := car.leg_dir.cross(Vector3.UP)
	var lane_reach := (entry - pos).dot(car.leg_dir) + TURN_LEAD + 3.0
	var fixed: Array[Vector3] = []
	for wreck in wrecks:
		if is_instance_valid(wreck):
			fixed.append(wreck.position)
	for flyer: Car in _lane_blocks:
		fixed.append(flyer.node.position)
	for w: Vector3 in fixed:
		if _in_exit(w - exit, 0.0, out, out_right, need_fixed) \
				or _ahead_in_lane(w - pos, car.leg_dir, lane_right, lane_reach, LANE_CLEARANCE_CARS) < INF:
			return 4
		if Vector2(w.x - entry.x, w.z - entry.z).length() < 60.0 \
				and _near_route(car, pos, Vector3(w.x, 0.0, w.z), out, reach_fixed):
			return 4
	# Wagen in der Ausfahrt: festsitzend wie ein festes Hindernis, ein fahrender Stau nur ganz dicht (2)
	var need := car.half_length + 1.0
	for other: Car in _cars_near(exit):
		if other == car:
			continue
		var rel := other.node.position - exit
		if other.stuck and (_in_exit(rel, 0.0, out, out_right, need_fixed) \
				or _in_exit(rel, other.half_length, out, out_right, need)):
			return 4
		if car.escape_time <= 0.0 and _in_exit(rel, other.half_length, out, out_right, need):
			return 2
	return 0


## Ausfahrt dauerhaft versperrt: ein Wagen ohne Ziel nimmt eine andere Kette (feste Reihenfolge ab car.phase)
func _try_other_exit(car: Car, reckless: bool) -> bool:
	if car.routing or not _curve_replaceable(car) or car.lane < 0:
		return false
	var planned := car.conn
	var outs: PackedInt32Array = graph.lane_out[car.lane]
	var n := outs.size()
	if n == 0:
		return false
	var main := graph.main_component
	var in_main := graph.lane_component[car.lane] == main
	var first := int(car.phase * 7.0) % n
	for k in n:
		var c := outs[(first + k) % n]
		if c == planned:
			continue
		if graph.conn_turn[c] == RoadGraph.TURN_UTURN and car.half_length * 2.0 >= UTURN_MAX_LENGTH:
			continue   # wie das Zufallswenden: nie mit einem langen Kasten
		if in_main and graph.lane_component[graph.conn_to[c]] != main:
			continue
		_rechain(car, c)
		var problem := _junction_problem(car, reckless)
		if problem != 1 and problem != 4:
			return true
	if planned >= 0:
		_rechain(car, planned)
	return false


## Nur zur Sicherheit (die Rasteraufrufer sind hier alle ersetzt): Kette mit der Ausfahrt, die am besten zu next_dir passt
func _replace_curve(car: Car, next_dir: Vector3) -> void:
	if graph == null or car.lane < 0:
		return
	var best := -1
	var best_dot := -INF
	for c: int in graph.lane_out[car.lane]:
		var d := graph.lane_tangent(graph.conn_to[c], 0.0).dot(next_dir)
		if d > best_dot:
			best_dot = d
			best = c
	if best >= 0:
		_rechain(car, best)


# ==============================================================================
#  ROUTEN (Spieler, Polizei, Müllabfuhr)
# ==============================================================================

## Route über den Spurgraph (lane_router.gd). Start: auf der eigenen Spur, solange die Kette vor ihm noch ersetzbar ist
## (Spielerwagen), sonst hinter der Kette (Einsatzfahrten, after_curve); in der Luft ab der Landung auf der Gegenspur.
func drive_to(car: Car, target: Vector3, after_curve := false) -> bool:
	if graph == null or car.flyer or graph.lane_count() == 0:
		return false
	var goals := graph.goals_near(target)
	if goals.is_empty():
		return false
	var from_lane := -1
	var from_s := 0.0
	var replace := false
	if car.looping and car.lp != null:
		from_lane = graph.lane_opposite[car.lane] if car.lane >= 0 else -1
		if from_lane < 0:
			return false
		from_s = float(graph.project(from_lane, LoopTurn.land_point(car.lp))["s"])
	else:
		if car.parked or car.at_curb or car.gliding:
			prepare_drive(car)
		var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
		if not after_curve and car.lane >= 0 and _curve_replaceable(car):
			from_lane = car.lane
			from_s = _lane_s(car, pos)
			replace = true
		else:
			from_lane = car.next_lane
			if from_lane < 0 and car.lane >= 0:
				from_lane = car.lane
				from_s = _lane_s(car, pos)
				replace = _curve_replaceable(car)
	if from_lane < 0:
		return false
	var res := LaneRouter.find(graph, from_lane, from_s, goals, true)
	if res.is_empty():
		return false
	_apply_route(car, res["lanes"], replace, target)
	return true


## Wie traffic.set_route, mit Spuren statt Kreuzungen. car.route = die noch zu befahrenden Spuren als Vector2i(Spur, 0);
## die Spur, auf der eine Strecke beginnt, wird beim Planen abgehakt – leer heißt: auf dieser Geraden anhalten.
func _apply_route(car: Car, lanes: PackedInt32Array, replace: bool, target: Vector3) -> void:
	car.routing = true
	car.stop_target = target
	car.arrived = false
	car.halt_time = 0.0
	car.stop_at = Vector3.INF
	car.stop_index = 0
	car.curb_tried = false
	car.park_on_arrive = false
	car.curb_slot = Vector3.INF
	car.stop_asap = false
	wake_car(car, 6.0)
	if car.looping:
		# Mitten in der Wende: geplant ab der Landung, _reverse_leg übernimmt die Route dort
		car.route = _route_of(lanes, 0)
		car.lp_keep_route = true
		return
	if car.loop_wish != LoopReason.NONE:
		car.loop_wish = LoopReason.NONE   # ein neuer Befehl entscheidet neu über das Wenden
	if replace and _graph_player_loop(car, target, lanes):
		return
	if replace:
		car.route = _route_of(lanes, 1)
		if not car.route.is_empty():
			var c := _conn_to_lane(car.lane, car.route[0].x)
			if c >= 0:
				_rechain(car, c)
			else:
				car.route.clear()
	else:
		car.route = _route_of(lanes, 0)
	if car.route.is_empty():
		_set_stop_near(car)   # Ziel liegt schon auf der laufenden Geraden


## Spielerziel hinter dem Wagen: gleich hier in der Luft wenden (wie traffic._player_loop). Zwei Fälle: Die Route
## beginnt mit der Wende an der Kreuzung vor ihm, oder das Ziel liegt auf DIESER Straße mehr als LOOP_PLAYER_BEHIND
## hinter ihm – dann landet er knapp davor und hält.
func _graph_player_loop(car: Car, target: Vector3, lanes: PackedInt32Array) -> bool:
	if car.driver == null or car.lane < 0 or not _curve_replaceable(car) or not _on_lane_straight(car):
		return false
	var opp := graph.lane_opposite[car.lane]
	if opp < 0:
		return false
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	var dir := car.leg_dir
	var rel := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var behind := -rel.dot(dir)
	var u_turn := lanes.size() >= 2 and lanes[0] == car.lane and lanes[1] == opp
	# quer bis zur Fassade dieser Straße (halbe Fahrbahn + Gehweg + Spurversatz; war fest 8 = 3 + 3,5 + 1,5)
	var reach := graph.lane_hw[car.lane] + maxf(maxf(graph.lane_walk[car.lane], graph.lane_walk[opp]), 3.5) + _lane_off(car)
	var same_street := behind > LOOP_PLAYER_BEHIND and absf(rel.dot(dir.cross(Vector3.UP))) < reach \
			and behind < _straight_along(car, pos)
	if not u_turn and not same_street:
		return false
	var saved: Array[Vector2i] = car.route.duplicate()
	if same_street:
		car.route.clear()
	else:
		car.route = _route_of(lanes, 1)   # beginnt mit der Gegenspur: dort landet er
	if _try_loop(car, pos, LoopReason.PLAYER, behind - 1.5 if same_street else -1.0):
		return true
	car.route.assign(saved)
	if last_loop_refusal in ["GAP", "AIRSPACE", "SPACING", "BUDGET"]:
		car.loop_wish = LoopReason.PLAYER
		car.loop_at = 0.0
		car.loop_retry = 0.25
	return false


## Weg zum alten Ziel nach einer Umkehr, ab (lane, s) und möglichst OHNE die Spur, aus der er kommt
func _graph_route_back(car: Car, lane: int, s: float, avoid: int) -> bool:
	var res := LaneRouter.find(graph, lane, s, graph.goals_near(car.stop_target), true, avoid)
	if res.is_empty():
		car.route.clear()
		return false
	car.route = _route_of(res["lanes"], 0)
	return true


func set_route(car: Car, _route: Array[Vector2i], target: Vector3) -> void:
	drive_to(car, target)   # Rasterrouten gibt es hier nicht: neu planen


func _player_loop(_car: Car, _target: Vector3) -> bool:
	return false   # ersetzt durch _graph_player_loop (braucht die Spurroute)


func route_start(car: Car) -> Array:
	if car.parked or car.at_curb:
		prepare_drive(car)
	return [Vector2i.ZERO, car.leg_dir]


func cell_near(_pos: Vector3) -> Vector2i:
	return Vector2i.ZERO


func _junction(cell: Vector2i) -> Vector3:
	if graph == null:
		return Vector3.ZERO
	return graph.complex_center.get(cell.x, Vector3.ZERO)


func _has_neighbor(_cell: Vector2i, _dir: Vector3) -> bool:
	return false


# ==============================================================================
#  UMKEHR (Bodenwende, Salto, Ausparken zurück)
# ==============================================================================

## Gegenspur in plausiblem Abstand (WAY_BACK_GAP; die Wendegeometrie rechnet mit seiner Hälfte, _lane_off), in derselben
## Komponente, und der Wagen steht auf einem geraden Stück mit etwas Luft zu beiden Enden
func _has_way_back(car: Car) -> bool:
	if graph == null or car.lane < 0:
		return false
	var opp := graph.lane_opposite[car.lane]
	if opp < 0:
		return false
	var gap := graph.lane_side_u[car.lane] + graph.lane_side_u[opp]
	if gap < WAY_BACK_GAP.x or gap > WAY_BACK_GAP.y:
		return false
	if graph.lane_component[car.lane] == graph.main_component and graph.lane_component[opp] != graph.main_component:
		return false
	var s := _lane_s(car, Vector3(car.node.position.x, 0.0, car.node.position.z))
	var run := graph.run_at(car.lane, s)
	return run.x >= 0.0 and s - run.x >= 4.0 and run.y - s >= 4.0


## Platz zum Wenden: auf der Spurmitte und weit genug hinter der Mündung, von der er kommt (dort kommen Wagen aus der
## Kreuzung auf die Gegenspur, auf der die Wende endet)
func _turn_back_room(car: Car, pos: Vector3) -> bool:
	if not _on_lane_straight(car) or car.leg_dir == Vector3.ZERO or car.lane < 0:
		return false
	var foot := _lane_foot(car, pos, car.leg_dir)
	if Vector2(pos.x - foot.x, pos.z - foot.z).length() > 0.6:
		return false
	var lead := graph.lane_lead_a[car.lane]
	if lead < 0.0:
		return true   # Ring: keine Kreuzung dahinter
	return _lane_s(car, pos) + lead >= _stop_gap + car.half_length + 2.0


## Wie weit hinter der (virtuellen) Kreuzungsmitte, von der er kommt – auf einer Kurve 0: Die Wende in der Luft ist eine
## gerade Bahn und braucht ein gerades Stück, auch nach hinten bis zur Landestelle.
func _straight_along(car: Car, pos: Vector3) -> float:
	if graph == null or car.lane < 0:
		return 0.0
	var s := _lane_s(car, pos)
	var run := graph.run_at(car.lane, s)
	if run.x < 0.0:
		return 0.0
	var run_based := s - run.x + HALF_STREET + _stop_gap + 0.5
	var lead := graph.lane_lead_a[car.lane]
	if lead < 0.0:
		return run_based
	return minf(s + lead + HALF_STREET, run_based)


func _to_next_junction(car: Car, pos: Vector3, _from_prev: float) -> float:
	if graph == null or car.lane < 0:
		return 0.0
	var s := _lane_s(car, pos)
	var run := graph.run_at(car.lane, s)
	if run.x < 0.0:
		return 0.0
	var run_based := run.y - s + HALF_STREET + Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH + 0.5
	var lead := graph.lane_lead_b[car.lane]
	if lead < 0.0:
		return run_based
	return minf(graph.lane_len[car.lane] - s + lead + HALF_STREET, run_based)


func _lane_foot(car: Car, pos: Vector3, dir: Vector3) -> Vector3:
	if car.lane < 0 or car.points.size() < 2:
		return pos
	var k := clampi(car.index, maxi(car.merge_end, 0) + 1, maxi(car.curve_from, 1))
	var a := car.points[k - 1]
	return a + dir * (pos - a).dot(dir)


func _stop_line_along(other: Car, land: Vector3, land_dir: Vector3) -> float:
	var cf := other.curve_from
	if other.lock_free or cf < 1 or cf >= other.points.size():
		return INF   # keine Haltelinie vor seiner Kette
	var end := other.points[cf]
	var t := _dir_of(end - other.points[cf - 1], other.leg_dir)
	return (end + t * (TURN_LEAD - _stop_gap - other.half_length) - land).dot(land_dir)


func _hold_room(car: Car, p: Vector3, _land_dir: Vector3) -> Vector2:
	if graph == null or car.lane < 0 or graph.lane_opposite[car.lane] < 0:
		return Vector2(-INF, -INF)
	var opp := graph.lane_opposite[car.lane]
	var s := float(graph.project(opp, p)["s"])
	var run := graph.run_at(opp, s)
	if run.x < 0.0 or s < run.x + 1.0 or s > run.y - 1.0:
		return Vector2(-INF, -INF)
	var ahead := INF
	var behind := INF
	if graph.lane_lead_b[opp] >= 0.0:
		ahead = graph.lane_len[opp] - s + graph.lane_lead_b[opp] + HALF_STREET
	if graph.lane_lead_a[opp] >= 0.0:
		behind = s + graph.lane_lead_a[opp] + HALF_STREET
	return Vector2(ahead, behind)


## Die Route geht mit der Gegenspur weiter (die nächste Spur der Route ist die, auf der er nach der Wende landet)
func _route_starts_behind(car: Car) -> bool:
	return car.route.is_empty() or (graph != null and car.lane >= 0 and car.route[0].x == graph.lane_opposite[car.lane])


## Umkehr: neue Strecke auf der Gegenspur ab der Stelle von pos (wie traffic._reverse_leg)
func _reverse_leg(car: Car, pos: Vector3, merge: bool, keep_route := false) -> void:
	if graph == null or graph.lane_count() == 0:
		_stand_still(car, pos)
		return
	var old := car.lane
	var opp := graph.lane_opposite[old] if old >= 0 else -1
	if opp < 0:
		opp = int(graph.nearest_lane(pos, 15.0, -car.leg_dir).get("lane", -1))
	if opp < 0:
		opp = old if old >= 0 else int(graph.nearest_lane(pos, 200.0).get("lane", -1))
	if opp < 0:
		_stand_still(car, pos)
		return
	var s := float(graph.project(opp, pos)["s"])
	if merge:
		s = minf(s + UNPARK_LEAD, maxf(0.0, graph.lane_len[opp] - 0.3))
	var failed := false
	if car.park_on_arrive:
		_drive_on(car)   # der angepeilte Platz liegt jetzt hinter ihm: unten ab hier neu suchen
	elif car.routing and not car.arrived:
		if car.stop_asap:
			car.route.clear()
			car.stop_target = pos - car.leg_dir * 2.0   # so bald wie möglich (Aussteigen)
		elif not keep_route:
			failed = not _graph_route_back(car, opp, s, old)
	_plan_leg_at(car, opp, s)
	if merge:
		_merge_front(car, pos)
	else:
		var points := car.points
		points[0] = pos
		car.points = points
		car.index = 1
		car.cum = RoadGraph._cum(points)
	if car.park_on_arrive:
		car.curb_slot = Vector3.INF
		if not _seek_curb(car):
			_drive_on(car)
	elif car.routing and car.route.is_empty() and not car.arrived:
		_set_stop_near(car)
	if failed:
		park(car)   # kein Weg mehr zum Ziel: stehen bleiben und auf einen neuen Befehl warten


## Ausparkstück dauerhaft versperrt: in die Gegenrichtung einfädeln (wie traffic._try_unpark_back)
func _try_unpark_back(car: Car, pos: Vector3) -> bool:
	if graph == null or car.lane < 0 or graph.lane_opposite[car.lane] < 0 or car.halt_time > 0.0 \
			or car.disabled_time > 0.0:
		return false
	var dir := car.leg_dir
	var right := dir.cross(Vector3.UP)
	var join: Vector3 = car.points[mini(maxi(car.merge_end, 0), car.points.size() - 1)]
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var r := other.node.position - join
		if absf(r.x * right.x + r.z * right.z) >= LANE_CLEARANCE_CARS:
			continue
		var rel := other.node.position - pos
		var along := rel.x * dir.x + rel.z * dir.z
		if along > -UNPARK_BACK_CLEAR - other.half_length and along < other.half_length + 1.0:
			return false
	_release_lock(car)
	car.stuck = false
	car.stuck_time = 0.0
	car.speed = 0.0
	_reverse_leg(car, pos, true)
	wake_car(car, 6.0)
	return true


# ==============================================================================
#  AUSPARKEN, EINPARKEN
# ==============================================================================

## Vom Gehweg auf die eigene Spur: Strecke ab UNPARK_LEAD vor dem Lotpunkt, davor das Einfädelstück
func _unpark(car: Car) -> void:
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if graph == null or graph.lane_count() == 0:
		_stand_still(car, pos)
		return
	var lane := car.lane
	if lane < 0 or lane >= graph.lane_count() or graph.lane_internal[lane] == 1:
		var fwd := car.heading if car.heading != Vector3.ZERO else Vector3.ZERO
		var hit := graph.nearest_lane(pos, 40.0, fwd)
		if hit.is_empty():
			hit = graph.nearest_lane(pos, 200.0)
		if hit.is_empty():
			_stand_still(car, pos)
			return
		lane = int(hit["lane"])
	var s_foot := float(graph.project(lane, pos)["s"])
	_plan_leg_at(car, lane, minf(s_foot + UNPARK_LEAD, maxf(0.0, graph.lane_len[lane] - 0.3)))
	_merge_front(car, pos)
	if car.routing and car.route.is_empty():
		_set_stop_near(car)


func _prepend_merge(car: Car, pos: Vector3) -> void:
	_merge_front(car, pos)


## pos vor die frisch geplante Strecke setzen: [pos, Einfädelpunkt, ...], merge_end = 1
func _merge_front(car: Car, pos: Vector3) -> void:
	var points := PackedVector3Array([pos])
	points.append_array(car.points)
	car.points = points
	car.index = 1
	car.curve_from += 1
	car.merge_end = 1
	car.lane_s0 -= pos.distance_to(points[1])
	if car.stop_at != Vector3.INF:
		car.stop_index += 1
	car.cum = RoadGraph._cum(points)


func _finish_glide(car: Car) -> void:
	super._finish_glide(car)
	car.cum = PackedFloat32Array()   # zwei neue Punkte am Bordstein: die Weglängen der Spur gelten nicht mehr
	car.merge_end = 0


## Freier Bordsteinplatz auf lane ab from_s (höchstens CURB_SEARCH weit), sonst INF
func _find_slot_on(car: Car, lane: int, from_s: float) -> Vector3:
	if graph == null or lane < 0 or graph.lane_walk[lane] < RoadGraph.PARK_WALK_MIN or graph.lane_internal[lane] == 1:
		return Vector3.INF
	var length := graph.lane_len[lane]
	var s := maxf(from_s, 0.0)
	var stop := minf(length, s + CURB_SEARCH)
	_collect_curb_cars(graph.lane_point(lane, (s + stop) * 0.5), (stop - s) * 0.5 + 8.0)
	while s <= stop:
		if graph.curb_ok(lane, s, car.half_length):
			var spot := graph.curb_point(lane, s, car.half_width)
			if _curb_free_at(car, lane, s, spot):
				return spot
		s += CURB_STEP
	return Vector3.INF


func _find_curb_slot(car: Car, _a: Vector3, _dir: Vector3, from_along: float) -> Vector3:
	return _find_slot_on(car, car.lane, from_along)


func _curb_slot_free(car: Car, spot: Vector3, _dir: Vector3) -> bool:
	if graph == null or car.lane < 0:
		return false
	var s := float(graph.project(car.lane, spot)["s"])
	return graph.curb_ok(car.lane, s, car.half_length) and _curb_free_at(car, car.lane, s, spot)


## Wie traffic._curb_slot_free ohne den Rasterteil (Kreuzungsabstand, Laternen – die prüft RoadGraph.curb_ok):
## andere Abgestellte, Flugwagen daneben, Figuren, Straßenkram (Physik), zerstörbare Objekte, Hangneigung
func _curb_free_at(car: Car, lane: int, s: float, spot: Vector3) -> bool:
	var dir := graph.lane_tangent(lane, s)
	var right := dir.cross(Vector3.UP)
	for other: Car in _curb_cars:
		if other == car:
			continue
		var r := _curb_position(other) - spot
		if absf(r.x * right.x + r.z * right.z) > 2.2:
			continue   # andere Reihe
		if absf(r.x * dir.x + r.z * dir.z) < car.half_length + other.half_length + PARK_GAP:
			return false
	for flyer: Car in _lane_blocks:
		var f: Vector3 = flyer.node.position - spot
		var ahead := f.x * dir.x + f.z * dir.z
		var side := f.x * right.x + f.z * right.z
		if ahead > 0.0 and ahead < CURB_FLYER_GAP and side < -1.0 \
				and side > -(graph.curb_lateral(lane, car.half_width) - absf(graph.lane_side_u[lane]) + 1.5):
			return false
	for walker: Node3D in _nearby_walkers(spot):
		var w := walker.global_position - spot
		if absf(w.x * dir.x + w.z * dir.z) < car.half_length + 0.6 \
				and absf(w.x * right.x + w.z * right.z) < car.half_width + 0.6:
			return false
	var lat := graph.curb_lateral(lane, car.half_width)
	var box_width := minf(car.half_width * 2.0 + 0.2, 2.0 * (graph.lane_hw[lane] + graph.lane_walk[lane] - lat) - 0.02)
	_slot_box.size = Vector3(maxf(box_width, 0.2), 1.0, car.half_length * 2.0 + 0.2)
	var base := _curb_base(spot.x, spot.z)
	if Terrain.active:
		_curb_pose(car, spot.x, spot.z, atan2(-dir.x, -dir.z))
		if _pose_gap > PARK_FLOAT_MAX:
			return false
	if is_inside_tree():
		_slot_query.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), Vector3(spot.x, base + 0.8, spot.z))
		if not get_world_3d().direct_space_state.intersect_shape(_slot_query, 1).is_empty():
			return false
	if props != null:
		for k: float in [-0.8, 0.0, 0.8]:
			var from := spot - dir * (car.half_length + 0.3) + right * (k * car.half_width) + Vector3.UP * (base + 0.5)
			var hit: Dictionary = props.trace(from, dir, car.half_length * 2.0 + 0.6)
			if not hit.is_empty():
				return false
	return true


## Am Ziel an den Bordstein (wie traffic._try_curb): Spielerwagen einmal neben sich, Autopilot am angepeilten Platz
func _try_curb(car: Car, pos: Vector3) -> bool:
	if graph == null or car.lane < 0:
		return false
	var lane := car.lane
	var dir := car.leg_dir
	var here := _lane_s(car, pos)
	if car.park_on_arrive:
		if car.curb_slot != Vector3.INF:
			var slot_s := float(graph.project(lane, car.curb_slot)["s"])
			if absf(slot_s - here) < 4.0:
				_collect_curb_cars(car.curb_slot, 14.0)
				if graph.curb_ok(lane, slot_s, car.half_length) and _curb_free_at(car, lane, slot_s, car.curb_slot):
					_start_glide(car, pos, car.curb_slot)
					return true
		# Der Platz ist inzwischen belegt: weiter vorn suchen, sonst normal weiterfahren (_plan_leg sucht weiter)
		car.curb_slot = Vector3.INF
		var slot := _find_slot_on(car, lane, here + 3.0)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, dir, none, true)
		else:
			_drive_on(car)
		return false
	car.curb_tried = true
	if graph.lane_walk[lane] < RoadGraph.PARK_WALK_MIN:
		return false   # innere Spur oder schmaler Gehweg: er hält auf der Fahrbahn
	_collect_curb_cars(pos, 18.0)
	for offset: float in [0.5, 2.5, -1.5, 4.5, 6.5]:
		var s := here + offset
		if s < 0.0 or s > graph.lane_len[lane] or not graph.curb_ok(lane, s, car.half_length):
			continue
		var spot := graph.curb_point(lane, s, car.half_width)
		if _curb_free_at(car, lane, s, spot):
			_start_glide(car, pos, spot)
			return true
	return false


## Nach dem Aussteigen: nächster freier Platz auf der laufenden Spur (vor dem Wagen) oder der nächsten
func _seek_curb(car: Car) -> bool:
	if graph == null:
		return false
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if car.index <= car.curve_from and car.lane >= 0:
		var here := _lane_s(car, pos)
		var slot := _find_slot_on(car, car.lane, here + car.speed * car.speed / (2.0 * BRAKING) + 3.0)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, car.leg_dir, none, true)
			return true
	if car.next_lane >= 0:
		var next_slot := _find_slot_on(car, car.next_lane, 0.0)
		if next_slot != Vector3.INF:
			var route: Array[Vector2i] = [Vector2i(car.next_lane, 0)]
			_aim_curb(car, next_slot, graph.lane_tangent(car.next_lane, 0.0), route, true)
			return true
	return false


## Autopilot auf einen Platz ansetzen: Haltepunkt auf der Spur neben dem Platz (_set_stop_near fällt das Lot)
func _aim_curb(car: Car, slot: Vector3, _dir: Vector3, route: Array[Vector2i], set_stop: bool) -> void:
	car.curb_slot = slot
	car.routing = true
	car.route.assign(route)
	car.arrived = false
	car.stop_asap = false
	car.stop_target = slot
	car.stop_at = Vector3.INF
	car.stop_index = 0
	if set_stop and car.route.is_empty():
		_set_stop_near(car)
