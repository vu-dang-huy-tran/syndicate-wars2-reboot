extends RefCounted
## police_landing.gd – LANDEPLATZ UND LANDEABLAUF DER FLUGSTREIFE (police_drones.gd, Bauplan Polizei Paket P2 „Flugstreife landet“).
## Statisch und ohne Knoten: police_drones hält den Ablauf (Zustände LAND, LANDED, LIFT), hier stehen die Maße, die Suche nach
## dem Platz, die Prüfungen und das Sinkprofil. Nutzerwunsch 2026-10-21: „drohnen so umbauen dass es eigentlich nur flug polizei
## autos sind mit 1 - 4 polizisten drin. das auto kann landen, polizisten können aussteigen und einsteigen“ – und nachgereicht:
## „sie können aber auch in den autos bleiben und von da schießen. das müssen sie selbst entscheiden“.
##
##   PLATZ      Version 1 NUR auf der Fahrbahn: eine Gerade mit mindestens JUNCTION_GAP Abstand zum Rand der Kreuzung, in der
##              Bodenspur (Config.LANE_OFFSET 2,25 rechts der Fahrtrichtung, Nase in Fahrtrichtung). Im Raster liegt die
##              Flugspur seit der 9-m-Fahrbahn genau darüber (POLICE_DRONE_LANE_OFFSET = LANE_OFFSET), der Wagen sinkt
##              senkrecht. Freie Karten: Bodenspur und Kreuzungsrand je Strich aus dem Flugnetz (ground_shift,
##              node_half_width). Dächer nie (Streifen fahren keinen Aufzug), Plätze erst in Version 2.
##   RASTER     die (höchstens) vier Geraden an der Zielkreuzung, je Gerade die Projektion des Ziels ± OFFSETS, beide Spuren.
##   FREIE KARTE die NET_EDGES Striche des Flugnetzes, die dem Ziel am nächsten liegen, je beide Spuren (lane_point); Anflug
##              gerade oder über den Knoten am Anfang/Ende der Spur (police_drones._check_spot, schmale Strahlen).
##   WAHL       Abstand zum Ziel plus END_WEIGHT · Weg bis zum ENDE der Geraden (Entscheidung 4: „Landung möglichst am Ende einer
##              Geraden“ – dahinter staut sich weniger). Höchstens MAX_CANDIDATES, police_drones prüft PER_FRAME je Bild.
##   PRÜFUNG    drei Strahlen von 0,3 m über dem Boden bis über die Flughöhe (Gebäude, Requisiten, loser Müll), eine Box auf
##              Figuren/Leichen/Müll, eine Schleife über die Wagen des Verkehrs (fahrend, stehend, abgestellt), die Wracks und
##              die anderen landenden bzw. gelandeten Streifen.
##   SINKEN     Profil aus sky_cars._descend: Sinkrate sqrt(2·FLARE·h) + FINAL_SINK, aus 5,8 m rund 2 s. Steht jemand darunter
##              (Prüfung alle PROBE_TICK), hält er mit der Unterkante auf HOLD_UNDERSIDE; bleibt es HOLD_REPICK lang belegt,
##              nimmt er den nächsten Platz. Nach MAX_FAILS Fehlversuchen gibt er auf (Signal landing_failed).
##   BESATZUNG  decide_local ist die Ersatzregel, solange PoliceCrews (P1) noch kein decide() hat: bleiben und aus der Tür
##              schießen, aussteigen oder alle raus. door_point: Schussöffnung an der dem Ziel zugewandten Seite.
##   MASSE      (scale_plan §2.6, Nutzer 2026-10-21: „nicht nur in der höhe sondern gleich überall skallieren“): Die Flugstreife ist
##              Modell #08 × K (vehicle_builder.CAR_SCALE, 1,30) – alle Maße unten kommen aus vehicle_builder.TYPES["police"] bzw.
##              wachsen mit K (Grundfläche, Wrack, Abstand zur nächsten Streife, Türpunkte auf den neuen Sitzreihen).
##              Kein Fahrer mehr (Nutzer: „auto brauchen keinen fahrer“): decide_local lässt auch einen einzelnen Beamten aussteigen.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Districts = preload("res://scripts/data/districts.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")

## Phasen einer Landung (Landing.phase)
enum { SEARCH, TRANSIT, DESCEND, DOWN }

const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

# --- Maße des Wagens (SW-Streifenwagen #08 × K: Original 2,22 x 4,60 m, Mitte 0,49 m über den Schwebe-Pads) -------------------
## Modellmaßstab der Flugstreife (vehicle_builder.CAR_SCALE[8] = 1,30; ohne Config.CAR_SCALE 1,0) – aus TYPES abgeleitet
const K: float = VehicleBuilder.TYPES["police"]["length"] / 4.60
const HALF_WIDTH: float = VehicleBuilder.TYPES["police"]["width"] * 0.5     # 1,445 (Original 1,11)
const HALF_LENGTH: float = VehicleBuilder.TYPES["police"]["length"] * 0.5   # 2,99 (Original 2,30)
## Mitte über der Unterkante der Schwebe-Pads: police_drones.CAR_LIFT (0,42 × K) + Pads (0,07 × K) = 0,49 × K = 0,64
## (police_drones: Aufschlag bei boden + BODY_HALF)
const BODY_HALF: float = 0.49 * K
const REST_MID: float = BODY_HALF + 0.03   # gelandet: Mitte so hoch über dem Boden (3 cm Luft unter den Pads)
## Grundfläche für alle Prüfungen: halbe Breite/Länge plus Rand (Original 1,26 × 2,50)
const FOOT_HALF := Vector2(HALF_WIDTH + 0.15, HALF_LENGTH + 0.20)

# --- Platzsuche ---------------------------------------------------------------------------------------------------------
const JUNCTION_GAP := 9.0         # so weit bleibt der Wagen vom Rand der Kreuzung weg (sky_cars.ROAD_JUNCTION_GAP)
const OFFSETS: Array[float] = [0.0, 6.0, -6.0, 12.0, -12.0]   # Versatz um die Projektion des Ziels
## Zweiter Ring (Feinschliff 2026-10-21, Landetest freie Karte: Schutt eingestürzter Häuser und Gedränge belegten alle acht
## Plätze um die Projektion, die Streife gab nach drei Fehlversuchen 36 m vor dem Tatort auf): ab dem ersten Fehlversuch
## weiter draußen suchen – die schon verworfenen Plätze bleiben verworfen
const OFFSETS_WIDE: Array[float] = [18.0, -18.0, 24.0, -24.0, 30.0, -30.0]
const MAX_CANDIDATES := 8
const PER_FRAME := 2
const END_WEIGHT := 0.25          # Strafe je Meter bis zum Ende der Geraden (Entscheidung 4)
const COLUMN_RAYS: Array[float] = [-0.8, 0.0, 0.8]   # Strahlen längs des Wagens (Anteil der halben Länge)
const CAR_GAP := 1.2              # Längsabstand zu einem Wagen zusätzlich zu beiden halben Längen
const BUSY_GAP := -0.2            # beim Sinken: Grundfläche (FOOT_HALF.y 2,5) minus Rand = echte halbe Länge 2,3
const WRECK_RADIUS: float = 2.6 * K   # 3,4 (Original 2,6)
## zu einer anderen landenden/gelandeten Streife (Mitte zu Mitte): zwei Grundflächen hintereinander plus 1,6 m, mindestens 7 m
const OTHER_GAP: float = maxf(7.0, 2.0 * (HALF_LENGTH + 0.20) + 1.6)
const HIGH_FLYER := 6.0           # Wagen so weit über dem Platz fliegen (Flugwagen auf Reiseflughöhe): kein Hindernis
const COMBAT_MIN_GAP := 7.0       # Gefechtslandung: so nah nie ans Ziel
const NET_EDGES := 3              # freie Karte: so viele nächste Striche (je beide Spuren)
const NET_REACH := 60.0           # ... höchstens so weit vom Ziel

# --- Sinken und Halten (Profil wie sky_cars._descend) -------------------------------------------------------------------
const FLARE := 4.0
const SINK_ACCEL := 6.0
const SINK_BRAKE := 6.5
const FINAL_SINK := 0.35
const SINK_MAX := 4.0
const PROBE_TICK := 0.1           # so oft beim Sinken: steht jemand darunter?
const HOLD_UNDERSIDE := 3.0       # Halt: Unterkante so hoch über dem Boden, solange darunter jemand steht
const HOLD_REPICK := 7.0          # so lange belegt: nächster Platz
const MAX_FAILS := 3              # so viele Fehlversuche, dann landing_failed
const LAND_MAX := 45.0            # so lange darf eine Landung (Suche, Anflug, Sinken) höchstens dauern – dann aufgeben
const HOLD_DECAY := 0.5           # frei unter dem Wagen: die Haltezeit sinkt nur halb so schnell (Figur läuft rein und raus)
const LANE_BLOCK_BELOW := 2.5     # Unterkante tiefer als das: Spursperre für den Verkehr (traffic.add_lane_block)
const SETTLE_RATE := 3.0          # Restversatz beim Sinken herausziehen (je Sekunde)

# --- Anflug und Abheben ---------------------------------------------------------------------------------------------------
const TRANSIT_ACCEL := 3.0        # m/s² beschleunigen
const TRANSIT_BRAKE := 2.2        # m/s² bremsen vor dem Platz (Bremsweg-Kurve)
const ARRIVE_LEG := 2.0           # Zwischenpunkt (Kreuzung) gilt als erreicht
const ARRIVE_SPOT := 0.35         # über dem Platz
const BLOCKED_GIVE_UP := 3.0      # so lange steckt der Anflug (Kugelprüfung), dann gilt der Platz als verfehlt
const LIFT_RATE := 3.2            # Steigrate beim Abheben (m/s)
const LIFT_ACCEL := 3.0

# --- Ablauf am Boden --------------------------------------------------------------------------------------------------------
const ARRIVE_NEAR := 40.0         # so nah am Ziel gilt ein Landeauftrag als angekommen (Raster: auch d.cell == d.alert)
const JOB_TIMEOUT := 120.0        # so lange darf ein Landeauftrag unterwegs sein, dann landing_failed
const DEPLOY_GRACE := 8.0         # gelandet, aber niemand ist ausgestiegen: nach so vielen Sekunden wieder abheben
const DEPLOY_FALLBACK := 1.5      # Auftrag der Zentrale, und nach so vielen Sekunden hat niemand deploy gerufen: selbst rufen
const LANDED_MAX := 150.0         # so lange höchstens am Boden, dann ruft sie ihre Leute zurück (crews.recall)
const VIEW_MARGIN := 20.0         # Landen nur im Bild (activity.in_view_i(pos, 20)) ...
const AGENT_NEAR := 45.0          # ... oder höchstens so weit von einem Agenten

# --- Besatzung entscheidet (Nutzerwunsch 2) ----------------------------------------------------------------------------------
const DECIDE_TICK := Vector2(2.0, 4.0)   # so oft wird neu entschieden (gewürfelt je Streife)
const SWITCH_MIN := 15.0          # höchstens ein Wechsel je so viele Sekunden (außer „alle raus“)
const CLOSE_RANGE := 25.0         # Ziel zu Fuß näher als das: aussteigen (ab 2 Mann)
const HEALTH_BAIL := 0.4          # Wagen unter diesem Anteil: alle raus
const THREAT_TIME := 4.0          # Explosion/Granate so lange als Bedrohung merken
const THREAT_RANGE := 14.0        # ... in diesem Umkreis um den Wagen
const HEAVY_KINDS: Array[String] = ["rocket", "graviton", "lance"]   # gezogene Waffe des Ziels = schwere Bedrohung
const DOOR_RATE := 0.5            # jeder weitere Schütze erhöht die Feuerrate um diesen Anteil
## Schussöffnungen (Wagen-Raum, Mitte = Ursprung): vordere und hintere Seitentür, knapp außerhalb der Karosserie. Nur noch
## Rückfall (ohne Fensterwaffen-Rack, vehicle_guns.gd); z auf den Sitzreihen (vehicle_builder.CABIN_SEATS[8] −0,15/1,00 × K).
const DOOR_X: float = HALF_WIDTH + 0.11 * K
const DOOR_Y: float = 0.14 * K
const DOOR_Z: Array[float] = [-0.15 * K, 1.00 * K]


## Eine Landung im Gange (Drone.landing). Gehört police_drones; hier nur die Felder.
class Landing:
	var job: Dictionary = {}        # {"goal", "mode" scene|fight, "own" bool, "target", "kind" dismount|bail|scene}
	var goal := Vector3.ZERO
	var junction := Vector2i.ZERO   # Raster: Kreuzung, an deren Geraden gesucht wird
	var min_gap := 0.0
	var phase := SEARCH
	var cands: Array = []
	var next := 0
	var wait := 0.0
	var fails := 0
	var rejected: Array[Vector3] = []
	var spot: Dictionary = {}       # gewählter Kandidat
	var ground := 0.0
	var face := 0.0                 # Gierwinkel beim Aufsetzen (Nase in Fahrtrichtung der Spur)
	var path: Array[Vector3] = []   # Anflugpunkte in Flughöhe (Raster: Kreuzung, dann der Platz)
	var leg := 0
	var blocked := 0.0
	var sink := 0.0                 # Sinkrate (DESCEND) bzw. Steigrate (LIFT)
	var probe := 0.0
	var busy := false
	var hold_time := 0.0
	var hold_low := INF             # tiefste Mitte während eines Halts (Test: Halt auf 3 m)
	var time := 0.0                 # seit Beginn der Landung
	var landed_time := 0.0
	var check := 0.0
	var had_out := false            # jemand war draußen
	var deployed := false           # deploy wurde gerufen (von uns oder bemerkt)
	var deploy_at := 0.0            # landed_time beim Ruf
	var recalled := false
	var release := false            # release_landing: abheben, sobald alle drin sind
	var lift_engage := false        # nach dem Abheben gleich ins Gefecht
	var hit := false                # am Boden beschossen worden
	var last_fight := -INF          # Zeit der letzten Gefechts-Absetzung (höchstens eine je SWITCH_MIN)
	var yaw_goal := 0.0             # wohin die Nase gerade dreht (Anflug: Flugrichtung, sonst face)
	var last_speed := 0.0           # für das Nicken beim Bremsen
	var empty_time := 0.0           # alle ausgestiegen (Gefechtslandung): so lange schon leer am Boden -> hebt leer ab


## Spurachse im Raster (= police_drones._lane_pos)
static func lane_pos(index: int) -> float:
	return (index + 0.5) * Config.BLOCK_SPACING


## Gierwinkel eines Knotens, dessen Nase (−Z) in Richtung dir (x, z) zeigt
static func yaw_of(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


## RASTER: Kandidaten an den Geraden der Kreuzung cell, um das Ziel goal. segment_ok(cell, step) -> bool kommt von
## police_drones (_segment_ok: Flugnetz frei, kein Superblock, nicht die Skywalk-Achse). min_gap: so nah nie ans Ziel.
## Je Eintrag: pos (Bodenpunkt, y noch Geländehöhe), dir (Fahrtrichtung, Vector3), yaw, score, cell, step (Gerade ab cell),
## travel (Fahrtrichtung als Rasterschritt), ahead (Kreuzung vor der Nase), net = false.
static func grid_candidates(goal: Vector3, cell: Vector2i, segment_ok: Callable, min_gap := 0.0, wide := false) -> Array:
	var out: Array = []
	var center := Vector2(lane_pos(cell.x), lane_pos(cell.y))
	var g := Vector2(goal.x, goal.z)
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var margin := half_street + JUNCTION_GAP + FOOT_HALF.y
	var length := Config.BLOCK_SPACING
	if length < 2.0 * margin:
		return out
	for step: Vector2i in STEPS:
		if not bool(segment_ok.call(cell, step)):
			continue
		var dir := Vector2(step.x, step.y)
		var right := Vector2(-dir.y, dir.x)   # rechts von dir (Rechtsverkehr: dort fährt die Spur von cell weg)
		var t0 := clampf((g - center).dot(dir), margin, length - margin)
		var used: Array[float] = []
		for off: float in (OFFSETS_WIDE if wide else OFFSETS):
			var t := clampf(t0 + off, margin, length - margin)
			var dup := false
			for u: float in used:
				if absf(u - t) < 1.5:
					dup = true
					break
			if dup:
				continue
			used.append(t)
			for side: float in [1.0, -1.0]:
				var p := center + dir * t + right * side * Config.LANE_OFFSET
				if Districts.in_superblock(Vector3(p.x, 0.0, p.y)):
					continue
				var dist := p.distance_to(g)
				if dist < min_gap:
					continue
				var travel := dir * side
				# Ende der Geraden in Fahrtrichtung: rechte Spur fährt von cell weg (Ende bei length), linke auf cell zu
				var to_end := (length - margin - t) if side > 0.0 else (t - margin)
				out.append({
					"pos": Vector3(p.x, Terrain.height_at(p.x, p.y), p.y),
					"dir": Vector3(travel.x, 0.0, travel.y),
					"yaw": yaw_of(travel),
					"score": dist + END_WEIGHT * to_end,
					"cell": cell,
					"step": step,
					"travel": step if side > 0.0 else -step,
					"ahead": cell + step if side > 0.0 else cell,
					"net": false,
				})
	return _best(out)


## FREIE KARTE: Kandidaten auf den NET_EDGES Strichen des Flugnetzes, die dem Ziel am nächsten liegen (je Strich beide
## Spuren; Lot des Ziels auf jede befliegbare Spur – einmal je Suche, bei 2 km Netz rund 1.500 Punkte). net ist
## freeform_flight_net.gd (nur dynamisch angesprochen). Bodenspur = Flugspur + net.ground_shift(lane) nach rechts (je
## Strich: innerste Spur minus Flugspurversatz), Abstand zur Kreuzung ab ihrem Rand (net.node_half_width: breiteste
## halbe Fahrbahn am Knoten; vorher fest 3 m) – beides unabhängig von den Rastermaßen (roads_plan §4 Etappe 1).
## Je Eintrag zusätzlich from/to: Knoten am Anfang/Ende der Spur (Anflug über den Knoten, police_drones._check_spot).
static func net_candidates(net, goal: Vector3, min_gap := 0.0, wide := false) -> Array:
	var out: Array = []
	if net == null:
		return out
	var g := Vector2(goal.x, goal.z)
	var near_lanes: Array = []   # [Abstand, Spur, s]
	for lane in int(net.lane_count()):
		if int(net.lane_ok[lane]) == 0:
			continue
		var pts: PackedVector2Array = net.lane_pts[lane]
		var cum: PackedFloat32Array = net.lane_cum[lane]
		var best := INF
		var best_s := 0.0
		for k in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(g, pts[k], pts[k + 1])
			var dd := q.distance_to(g)
			if dd < best:
				best = dd
				best_s = cum[k] + pts[k].distance_to(q)
		if best <= NET_REACH:
			near_lanes.append([best, lane, best_s])
	near_lanes.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var edges := {}
	for entry: Array in near_lanes:
		var lane: int = entry[1]
		var edge := lane >> 1
		if not edges.has(edge) and edges.size() >= NET_EDGES:
			continue
		edges[edge] = true
		var length: float = float(net.lane_len[lane])
		var from_id := String(net.lane_from[lane])
		var to_id := String(net.lane_to[lane])
		var shift := float(net.ground_shift(lane))
		var margin_a := 0.0 if from_id == "" else (float(net.node_half_width(from_id)) + JUNCTION_GAP + FOOT_HALF.y)
		var margin_b := 0.0 if to_id == "" else (float(net.node_half_width(to_id)) + JUNCTION_GAP + FOOT_HALF.y)
		if length < margin_a + margin_b + 1.0:
			continue
		var s0 := float(entry[2])
		var used: Array[float] = []
		for off: float in (OFFSETS_WIDE if wide else OFFSETS):
			var s := clampf(s0 + off, margin_a, length - margin_b)
			var dup := false
			for u: float in used:
				if absf(u - s) < 1.5:
					dup = true
					break
			if dup:
				continue
			used.append(s)
			var t: Vector2 = net.lane_dir(lane, s)
			var p: Vector2 = net.lane_point(lane, s) + Vector2(-t.y, t.x) * shift
			var dist := p.distance_to(g)
			if dist < min_gap:
				continue
			out.append({
				"pos": Vector3(p.x, Terrain.height_at(p.x, p.y), p.y),
				"dir": Vector3(t.x, 0.0, t.y),
				"yaw": yaw_of(t),
				"score": dist + END_WEIGHT * (length - margin_b - s),
				"lane": lane,
				"s": s,
				"from": from_id,
				"to": to_id,
				"net": true,
			})
	return _best(out)


static func _best(list: Array) -> Array:
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	if list.size() > MAX_CANDIDATES:
		list.resize(MAX_CANDIDATES)
	return list


## Bodenhöhe an (x, z): Strahl von from_y nach unten auf LAYER_GROUND (Gelände, Brückendeck); sonst die Geländehöhe.
static func ground_at(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float) -> float:
	var h := Terrain.height_at(x, z)
	if space == null:
		return h
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, h - 4.0, z), Config.LAYER_GROUND)
	var hit := space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else h


## Ist dieser Platz frei? "" = ja, sonst der Grund (column | figure | car | wreck | patrol). c["pos"].y ist schon die echte
## Bodenhöhe, top die Oberkante der Säule (über der Flughöhe). box: geteilte BoxShape3D von police_drones. cars: Wagen des
## Verkehrs (traffic.cars, duck-typed: node, half_length, half_width, heading), wrecks: Wrack-Knoten, others: Mitten anderer
## Streifen am Boden oder im Landeanflug.
static func check(space: PhysicsDirectSpaceState3D, c: Dictionary, top: float, box: BoxShape3D, cars: Array,
		wrecks: Array, others: Array) -> String:
	var pos: Vector3 = c["pos"]
	var dir: Vector3 = c["dir"]
	var yaw := float(c["yaw"])
	for o: Vector3 in others:
		if Vector2(o.x - pos.x, o.z - pos.z).length() < OTHER_GAP:
			return "patrol"
	if car_in(pos, dir, cars, CAR_GAP, 0.3):
		return "car"
	for w in wrecks:
		if w == null or not is_instance_valid(w):
			continue
		var wp: Vector3 = (w as Node3D).global_position
		if Vector2(wp.x - pos.x, wp.z - pos.z).length() < WRECK_RADIUS + FOOT_HALF.y:
			return "wreck"
	if space == null:
		return ""
	for k: float in COLUMN_RAYS:
		var p := pos + dir * (FOOT_HALF.y * k)
		var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, Vector3(p.x, top, p.z),
			Config.LAYER_BUILDINGS | Config.LAYER_LOOSE)
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider = hit.get("collider")
			c["hit"] = String((collider as Node).name) if collider is Node else str(collider)
			return "column"
	if not box_free(space, box, pos, yaw, Config.LAYER_AGENTS | Config.LAYER_GORE | Config.LAYER_LOOSE):
		return "figure"
	return ""


## Steht/fährt ein Wagen auf der Grundfläche (Achsen des Platzes, Ausdehnung des Wagens in diese Achsen gedreht)?
## gap: Längsabstand obendrauf (negativ = nur echte Überdeckung der Karosserien), side: Querabstand obendrauf.
static func car_in(pos: Vector3, dir: Vector3, cars: Array, gap: float, side: float) -> bool:
	var right := Vector3(-dir.z, 0.0, dir.x)
	for car in cars:
		if car == null:
			continue
		var node = car.node
		if node == null or not is_instance_valid(node):
			continue
		var cp: Vector3 = (node as Node3D).global_position
		var rel := cp - pos
		if absf(rel.x) > 16.0 or absf(rel.z) > 16.0 or rel.y > HIGH_FLYER:
			continue
		var head: Vector3 = car.heading
		var ca := absf(Vector3(head.x, 0.0, head.z).normalized().dot(dir)) if head.length_squared() > 0.0001 else 1.0
		var sa := sqrt(maxf(0.0, 1.0 - ca * ca))
		var hl := float(car.half_length)
		var hw := float(car.half_width)
		var ext_x := sa * hl + ca * hw
		var ext_z := ca * hl + sa * hw
		if absf(rel.dot(right)) < FOOT_HALF.x + ext_x + side and absf(rel.dot(dir)) < FOOT_HALF.y + ext_z + gap:
			return true
	return false


## Box über der Grundfläche (1,9 m hoch, ab 0,1 m über dem Boden) frei von mask?
static func box_free(space: PhysicsDirectSpaceState3D, box: BoxShape3D, pos: Vector3, yaw: float, mask: int) -> bool:
	if space == null or box == null:
		return true
	box.size = Vector3(FOOT_HALF.x * 2.0 + 0.4, 1.9, FOOT_HALF.y * 2.0 + 0.4)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * 1.05)
	query.collision_mask = mask
	return space.intersect_shape(query, 1).is_empty()


## Sinkflug, alle PROBE_TICK: steht eine Figur (auch Leiche, loser Müll) unter dem Wagen, oder fährt bzw. steht ein Wagen
## darin (auch ein stehender: im Stau rückt einer während des Sinkens nach)? Bei Wagen zählt nur echte Überdeckung der
## Karosserien (BUSY_GAP) – sonst hielte ihn der Wagen, der vor der eigenen Spursperre wartet, ewig auf 3 m.
static func busy(space: PhysicsDirectSpaceState3D, box: BoxShape3D, c: Dictionary, cars: Array) -> bool:
	var pos: Vector3 = c["pos"]
	if car_in(pos, c["dir"], cars, BUSY_GAP, 0.1):
		return true
	return not box_free(space, box, pos, float(c["yaw"]), Config.LAYER_AGENTS | Config.LAYER_GORE | Config.LAYER_LOOSE)


## Neue Sinkrate (m/s, positiv = abwärts) für h Meter über dem Sollpunkt; negatives h steigt zurück (Halt auf 3 m).
static func sink_step(sink: float, h: float, delta: float) -> float:
	var want := 0.0
	if h > 0.0:
		want = minf(SINK_MAX, sqrt(2.0 * FLARE * h) + FINAL_SINK)
	else:
		want = clampf(h * 1.6, -2.0, 0.0)
	if sink < want:
		return minf(want, sink + SINK_ACCEL * delta)
	return maxf(want, sink - SINK_BRAKE * delta)


## Steigrate beim Abheben: anfahren, oben ausfedern (rest = Meter bis zur Flughöhe)
static func lift_step(rate: float, rest: float, delta: float) -> float:
	var want := minf(LIFT_RATE, sqrt(2.0 * FLARE * maxf(rest, 0.0)) + 0.25)
	if rate < want:
		return minf(want, rate + LIFT_ACCEL * delta)
	return maxf(want, rate - SINK_BRAKE * delta)


## Ersatzregel, solange PoliceCrews kein decide() hat (Nutzerwunsch 2, gleiche Kriterien wie im Vertrag):
## schwere Bedrohung oder Wagen schwer getroffen -> "bail" (alle raus); Ziel im Haus/außer Sicht oder zu Fuß nah -> "dismount"
## (seit 2026-10-21 auch für EINEN Beamten – kein Fahrer, der sitzen bleiben müsste); sonst "stay" (drinbleiben und aus dem
## Fenster schießen). Hysterese und Takt hält police_drones.
static func decide_local(ctx: Dictionary) -> String:
	var inside := int(ctx.get("crew_inside", 0))
	if inside <= 0:
		return "stay"
	# threat ist seit 2026-10-21 eine Stufe 0..1 (police_drones._threatened); ein bool (ältere Aufrufer) zählt wie 1
	var threat: Variant = ctx.get("threat", 0.0)
	var heavy: bool = (threat is bool and bool(threat)) or ((threat is float or threat is int) and float(threat) >= 0.75)
	if heavy or bool(ctx.get("fire", false)) or float(ctx.get("health", 1.0)) < HEALTH_BAIL:
		return "bail"
	if bool(ctx.get("target_inside", false)) or not bool(ctx.get("los", true)):
		return "dismount"
	if float(ctx.get("distance", INF)) <= CLOSE_RANGE and bool(ctx.get("target_on_foot", true)):
		return "dismount"
	return "stay"


## Schussöffnung eines Türschützen (index 1, 2, … reihum vorn/hinten) an der Seite, die dem Ziel zugewandt ist.
static func door_point(xform: Transform3D, aim: Vector3, index: int) -> Vector3:
	var local := xform.affine_inverse() * aim
	var side := 1.0 if local.x >= 0.0 else -1.0
	return xform * Vector3(side * DOOR_X, DOOR_Y, DOOR_Z[absi(index) % DOOR_Z.size()])
