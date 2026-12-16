extends Node
## life_kiosks.gd – LEBENDIGE STADT: Passanten benutzen Kiosks und Tunnel (Plan „Lebendige Stadt“ AP4, Nutzer 2026-10-20: „sehe
## laufen rum, gehen essen, gehen in bars, laufen durch, tunnel, benutzen autos …“). Knoten „LifeKiosks“ unter „CityLife“
## (main/CityLife/LifeKiosks; CityLife legt ihn an: create(self), dann setup(main)).
## Die Kellereingänge (Kiosks, passages.gd) werden SICHTBAR benutzt, über die echten Stufen:
##   HINAB      descend(person, id): hingehen (Navigation bis vor die Kiosktür, ein Wegsuch-Token), dann die Stufen hinunter
##              (walker.follow_script_path auf passages.npc_stair_path – geskriptet: keine Physik, kein Ausweichen) bis DEPTH unter
##              die Straße; dort finished(p, id, true) – der Auftraggeber versteckt sie (CityLife._on_kiosk_finished: stash "kiosk"
##              mit eigenem exit_hint/until_s). Tut das niemand, versteckt LifeKiosks selbst (CityLife.stash(p, "kiosk", {id,
##              exit_hint, until_s, entry, through})); gab der Aufrufer exit_hint/until_s/through mit (through), zuerst selbst.
##   HERAUF     emerge(person, id): eine von CityLife wieder hergestellte Figur (sichtbar, nicht displaced, ohne life_away) wird
##              unten in den Schacht gesetzt und geht die Stufen hinauf auf den Gehweg vor die Kiosktür; dann CityLife.release.
##              feed(near, radius) erledigt beides (unstash_at + emerge) an einem Kiosk im Bild.
##   DURCHWEG   through(person, goal): Ziel weiter als THROUGH_MIN, Kiosk A höchstens THROUGH_NEAR_A von der Person und im Bild,
##              Kiosk B (unterirdisch erreichbar) höchstens THROUGH_NEAR_B vom Ziel: hinab bei A, versteckt für Weglänge /
##              THROUGH_PACE (until_s), Ausgang-Hinweis B. CityLife lässt die Person dort auftauchen (emerge), wenn B im Bild liegt.
## NIE begin_walk_transit/enter_level/leave_to (der Weg der Agenten): kein Schnitt im Boden, keine Etagenkarte, kein Türereignis.
## WÄHREND DER BAHN: life_hold (pedestrian.gd – der Bummel-Zweig fragt dann die Navigation nicht ab; follow_script_path setzt
## move_to(global_position), jede Abfrage wäre eine Wegsuche) und ein Wachfenster (wake_until_ms), damit activity_manager die Figur
## nicht mitten auf den Stufen schlafen legt. Am Bahnende kommt das Fenster auf den alten Wert zurück (CityLife.stash verlangt
## wake_until_ms <= jetzt). Ohne life_hold (pedestrian.gd vor AP1) hält controlled den Bummel-Zweig an (Rückfall).
## FREMDÜBERNAHME (Polizei, Panik, Kampf, Bekehrung, Treffer, Betäubung …): auf dem Weg hin Abbruch; unten statt zu verstecken dieselbe
## Bahn wieder hinauf (ebenso, wenn CityLife.stash ablehnt oder das Haus unten eingestürzt ist). Kiosk gesprengt: wer auf den Stufen
## ist, stirbt (wie bei passages._wreck_entrance für Agenten).
## REGELN: höchstens METRO_ACTIVE Passanten gleichzeitig auf einer Kiosktreppe (stadtweit), METRO_GAP s zwischen zwei Starts am
## selben Kiosk, nie gegen die Laufrichtung eines anderen auf derselben Treppe (die Kollision ist auf der Bahn aus), nie während ein
## Agent den Kiosk benutzt (passages.npc_kiosk_ok). Wer außerhalb des Bilds an der Tür ankommt, geht ohne Bahn hinein (kostet nichts);
## wer außerhalb des Bilds herauskommen soll, steht gleich vor der Tür.
## SIGNAL finished(person, id, down): down = true – unten angekommen (bzw. außer Sicht an der Tür), der Gang ist aus der Liste; der
## Empfänger versteckt (oder ruft emerge(p, id) – wieder hinauf). Versteckt bzw. führt danach niemand die Person, versucht LifeKiosks
## selbst CityLife.stash, sonst geht sie die Bahn wieder hinauf und meldet oben finished(p, id, false). down = false – sie steht frei
## auf der Straße (aufgetaucht, abgebrochen, wieder hinaufgegangen, von außen versetzt). Tote melden nichts (crowd.died). Gemeldet
## wird nie aus descend()/emerge() heraus (außer bei cancel): Ankunft außer Sicht läuft über PHASE_DIRECT im nächsten Bild.
## BINDUNG: descend/emerge holen CityLife.claim(p, "kiosks"), außer CityLife.busy(p) ist schon wahr (dann hält der Aufrufer sie).
## Eine eigene Bindung gibt LifeKiosks mit CityLife.release(p) zurück, wenn die Person wieder auf der Straße steht; beim Verstecken
## übernimmt CityLife.stash sie (life_busy -> life_away). life_hold kommt am Ende auf den Wert davor zurück (CityLife hält ihn selbst).
## ZUFALL: eigener Würfel aus LifeSeed (scripts/world/life_seed.gd, per load – fremdes Paket), sonst CITY_SEED + Salz – nie randf().
## KOSTEN: ein Durchlauf über die laufenden Gänge je Bild (höchstens eine Handvoll), nur solange einer läuft (set_process).
## Der Tunnelgraph (Häuser, Tunnel, Kiosks) entsteht einmal aus passages.entrance_info/info und wird bei Sprengung, Einsturz und
## verschüttetem Tunnel neu gebaut.

signal finished(person, id: String, down: bool)

const Config = preload("res://scripts/config.gd")

const NODE_NAME := "LifeKiosks"
const SELF_PATH := "res://scripts/characters/life_kiosks.gd"
const CITY_LIFE := "CityLife"
const LIFE_SEED_PATH := "res://scripts/world/life_seed.gd"
const SALT := "life_kiosks"
const CLAIM_OWNER := "kiosks"
const STASH_KIND := "kiosk"

const METRO_GAP := 1.5             # s zwischen zwei Passanten-Starts am selben Kiosk
const METRO_ACTIVE := 2            # so viele Passanten höchstens gleichzeitig auf einer Kiosktreppe (stadtweit)
const DEPTH := 2.4                 # so tief (m) unter der Kiosktür verschwindet ein Passant im Schacht (Kopf unter dem Boden)
const STAIR_JOIN := 2.5            # so nah am Stehpunkt vor der Tür geht es gleich die Stufen hinunter
const APPROACH_NEAR := 4.5         # steckt der Weg hin fest, reicht so nah (m) – den Rest geht die Bahn (außen um die Kioskecke)
const APPROACH_REACH := 45.0       # weiter weg schickt descend niemanden los
const APPROACH_TIMEOUT := 25.0     # s für den Weg zur Tür
const APPROACH_STALL := 2.0        # s ohne Fortschritt: neu bestellen bzw. aufgeben
const APPROACH_RETRIES := 2        # so oft wird der Weg zur Tür neu bestellt
const APPROACH_PROGRESS := 0.3     # „Fortschritt“ heißt mindestens so viel (m) näher
const START_WAIT := 6.0            # an der Tür höchstens so lange (s) auf die Regeln warten (Lücke, Gegenverkehr, Deckel)
const PATH_SLACK := 3.0            # eine Bahn dauert höchstens so viel länger als geschätzt (Faktor), dann Notausgang ans Ende
const PATH_GRACE := 5.0            # ... plus so viele Sekunden
const WAKE_PAD := 4.0              # Wachfenster: Bahndauer plus so viel (s)
const STUCK_LIMIT := 30.0          # unten betäubt bzw. ohne Bahn: so lange (s) warten, dann vor die Tür versetzt
const VIEW_MARGIN := -3.0          # pick/plan_through: Stehpunkt so tief (m) im Bild (activity.in_view_i, vorzeichenrichtig)
const OFFVIEW_MARGIN := 8.0        # außerhalb des Bilds plus so viel (m): ohne Bahn hinein bzw. gleich vor der Tür
const METRO_STAY := Vector2(60.0, 240.0)   # s „drinnen“ nach einer gewöhnlichen Metro-Besorgung (until_s)
const THROUGH_MIN := 90.0          # Durchweg erst ab so weitem Ziel (m)
const THROUGH_NEAR_A := 25.0       # Kiosk A höchstens so weit (m) von der Person
const THROUGH_NEAR_B := 40.0       # Kiosk B höchstens so weit (m) vom Ziel
const THROUGH_GAIN := 20.0         # B liegt mindestens so viel (m) näher am Ziel als A – sonst lohnt der Tunnel nicht
const THROUGH_PACE := 2.2          # m/s unter der Erde (until_s = Weglänge / THROUGH_PACE)
const HOUSE_HOP := 8.0             # Weg durch einen Keller zwischen zwei Tunneln (Schätzung, m)
const CELLAR_LEG := 4.0            # Kellerkiosk: vom Fuß der Treppe in den Keller (Schätzung, m)
const PICK_CHOICES := 3            # pick/feed: Wurf unter den so vielen nächsten Kiosks ...
const PICK_FALLOFF := 15.0         # ... Gewicht 1 / (1 + Abstand / PICK_FALLOFF): der nahe Kiosk meist, der ferne manchmal

const PHASE_APPROACH := 0          # läuft per Navigation vor die Kiosktür
const PHASE_STAIRS := 1            # auf der Bahn (hinunter bzw. beim Auftauchen hinauf)
const PHASE_BACK := 2              # unten abgewiesen: dieselbe Bahn wieder hinauf
const PHASE_STUCK := 3             # unten ohne Bahn (betäubt): wartet, bis sie wieder gehen kann
const PHASE_DIRECT := 4            # außer Sicht: im nächsten Bild ohne Bahn hinein (hinab) bzw. gleich vor die Tür (herauf)

const HOLD_NONE := 0
const HOLD_LIFE := 1               # pedestrian.life_hold
const HOLD_CONTROLLED := 2         # Rückfall: controlled

# walker.SCRIPT_PATH_* (hier als Zahlen, ohne walker.gd vorzuladen)
const PATH_DONE := 1
const PATH_BACK := 2
const PATH_LEFT := 3
const PATH_DIED := 4

## Ein Gang eines Passanten an einem Kiosk.
class Trip:
	var person: Node3D
	var id := ""
	var down := true                   # true: hinab (descend), false: herauf (emerge)
	var phase := 0                     # PHASE_*
	var t := 0.0                       # Sekunden in dieser Phase
	var limit := 0.0                   # Notausgang der Bahn (s)
	var path := PackedVector3Array()   # die Bahn, die sie gerade geht
	var up_path := PackedVector3Array()   # Rückweg nach oben (hinab: die eigene Bahn umgekehrt; herauf: die Bahn selbst)
	var exit_hint := ""
	var until_s := 0.0
	var through := false
	var own_where := false             # exit_hint/until_s/through kamen vom Aufrufer: unten zuerst selbst verstecken
	var cancelled := false             # cancel() mitten auf den Stufen: unten nicht verstecken, wieder hinauf
	var claimed := false               # wir halten CityLife.claim(p, "kiosks")
	var hold := 0                      # HOLD_*
	var prev_controlled := false
	var prev_hold := false             # life_hold vor dem Gang (CityLife hält ihn bei seiner Metro-Besorgung selbst)
	var wake_set := 0                  # unser Wachfenster (msec), 0 = keins
	var wake_prev := 0                 # wake_until_ms davor
	var move_pending := false          # Weg zur Tür noch zu bestellen (wartet auf ein Wegsuch-Token)
	var moves := 0
	var best := INF                    # kleinster Abstand zur Tür bisher
	var stall := 0.0
	var wait := 0.0

var stats := {"descents": 0, "emerges": 0, "throughs": 0, "stashed": 0, "stash_refused": 0, "back_up": 0, "aborts": 0,
	"direct": 0, "instant_exit": 0, "died": 0, "feeds": 0, "left": 0}

var _main: Node = null
var _passages: Object = null
var _interiors: Object = null
var _trips: Array[Trip] = []
var _last_start := {}              # Kiosk-id -> msec des letzten Starts eines Passanten
var _rng := RandomNumberGenerator.new()
var _kiosks := {}                  # id -> {"door", "stand", "forward", "kind", "house" (String), "leg" (m), "entry"}
var _adj := {}                     # Haus ("h" + Instanz-ID des Entry) -> Array [[Haus, Gewicht m], …]
var _graph_dirty := true
var _path_cache := {}     # "id|1" (hinab) bzw. "id|0" (hinauf) -> Treppenbahn ohne eigenen Startpunkt (_stair_path)


## Knoten anlegen und an host hängen (CityLife: LifeKiosks.create(self), dann setup(main)). Über load statt preload des eigenen
## Pfads (ein Skript, das sich selbst vorlädt, wäre ein Zyklus).
static func create(host: Node) -> Node:
	var script: Variant = load(SELF_PATH)
	if not (script is GDScript):
		return null
	var node: Variant = (script as GDScript).new()
	if not (node is Node):
		return null
	if host != null:
		host.add_child(node as Node)
	return node as Node


func _init() -> void:
	name = NODE_NAME
	set_process(false)   # läuft nur, solange ein Gang läuft


func setup(main: Node) -> void:
	_main = main
	_rng = _make_rng()
	_bind()


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## Ein Kiosk für eine Metro-Besorgung: benutzbar, Regeln frei (Lücke, Deckel, Gegenverkehr), Stehpunkt im Bild (VIEW_MARGIN),
## höchstens radius (m) von near – gewürfelt unter den PICK_CHOICES nächsten, der nähere öfter (_roll_near). "" = keiner.
func pick(near: Vector3, radius: float) -> String:
	if not _ensure():
		return ""
	var found: Array = []
	for key: Variant in _kiosks:
		var id := String(key)
		var d := _flat(_stand(id), near)
		if d <= radius and can_use(id, true):
			found.append([d, id])
	return _roll_near(found)


## Ausgang-Hinweis: ein anderer Kiosk, der unter der Erde von id aus erreichbar ist (Keller, Tunnel, Platztunnel) – der nächste an
## near, ohne near (INF) gewürfelt. Gibt es keinen, id selbst (zurück, wo sie hinein ist); "" = id unbekannt oder tot.
func tunnel_partner(id: String, near: Vector3) -> String:
	if not _ensure() or not _kiosks.has(id):
		return ""
	var dist := _distances(String(_kiosks[id]["house"]))
	var options: Array[String] = []
	for key: Variant in _kiosks:
		var other := String(key)
		if other != id and dist.has(String(_kiosks[other]["house"])) and _alive(other):
			options.append(other)
	if options.is_empty():
		return id if _alive(id) else ""
	if not near.is_finite():
		return options[_rng.randi() % options.size()]
	var best := options[0]
	for other: String in options:
		if _flat(_stand(other), near) < _flat(_stand(best), near):
			best = other
	return best


## Weglänge (m, geschätzt) unter der Erde von Kiosk a zu Kiosk b; INF = nicht verbunden.
func route_length(a: String, b: String) -> float:
	if not _ensure() or not _kiosks.has(a) or not _kiosks.has(b):
		return INF
	var ka: Dictionary = _kiosks[a]
	var kb: Dictionary = _kiosks[b]
	var straight := _flat(ka["door"], kb["door"])
	if a == b:
		return 2.0 * float(ka["leg"])
	var dist := _distances(String(ka["house"]))
	if not dist.has(String(kb["house"])):
		return INF
	return maxf(float(ka["leg"]) + float(dist[String(kb["house"])]) + float(kb["leg"]), straight)


## Darf JETZT ein Passant an diesem Kiosk hinab (down) bzw. herauf? Regeln (siehe Kopf) und – need_view – Stehpunkt im Bild.
func can_use(id: String, down: bool, need_view := true) -> bool:
	if not _ensure() or not _kiosks.has(id) or not _rules_ok(id, down):
		return false
	return not need_view or _in_view(_stand(id), VIEW_MARGIN)


## Passant geht zum Kiosk id und die Stufen hinab, unten CityLife.stash (siehe Kopf). opts: "exit_hint" (String, sonst
## tunnel_partner), "toward" (Vector3: Partner möglichst nah an diesem Punkt), "until_s" (float, sonst METRO_STAY), "through" (bool).
## false = jetzt nicht (Person nicht frei, Kiosk zu, zu weit weg, Bindung abgelehnt).
func descend(person, id: String, opts := {}) -> bool:
	if not _ensure() or not _kiosks.has(id) or not _person_ok(person) or _trip_of(person) != null:
		return false
	if not _kiosk_ok(id) or _flat((person as Node3D).global_position, _stand(id)) > APPROACH_REACH:
		return false
	var trip := Trip.new()
	trip.person = person as Node3D
	trip.id = id
	trip.down = true
	trip.through = bool(opts.get("through", false))
	trip.own_where = opts.has("exit_hint") or opts.has("until_s") or trip.through
	var toward: Variant = opts.get("toward", Vector3.INF)
	trip.exit_hint = String(opts.get("exit_hint", ""))
	if trip.exit_hint.is_empty():
		trip.exit_hint = tunnel_partner(id, toward if toward is Vector3 else Vector3.INF)
	trip.until_s = float(opts.get("until_s", -1.0))
	if trip.until_s < 0.0:
		trip.until_s = _rng.randf_range(METRO_STAY.x, METRO_STAY.y)
	if not _claim(trip):
		return false
	_hold(trip, true)
	_trips.append(trip)
	set_process(true)
	trip.phase = PHASE_APPROACH
	var d := _flat(trip.person.global_position, _stand(id))
	if d <= STAIR_JOIN and _rules_ok(id, true):
		if _start(trip):
			return true
		_end(trip, true, false)
		return false
	_set_wake(trip, APPROACH_TIMEOUT + WAKE_PAD)   # auf dem Weg zur Tür nicht einschlafen (Kamera schwenkt weg)
	trip.move_pending = d > STAIR_JOIN
	if trip.move_pending:
		_try_move(trip)
	return true


## Eine wieder hergestellte Figur (CityLife: sichtbar, nicht displaced, ohne life_away, in den Listen der Stadt) kommt am Kiosk id
## aus dem Schacht: unten hinsetzen, die Stufen hinauf, vor die Tür; dann CityLife.release und finished(p, id, false). Außerhalb
## des Bilds steht sie gleich vor der Tür. false = jetzt nicht (Regeln, Kiosk zu, Person nicht frei) – die Figur bleibt unberührt.
func emerge(person, id: String) -> bool:
	if not _ensure() or not _kiosks.has(id) or not _person_ok(person, true) or _trip_of(person) != null:
		return false
	if not _rules_ok(id, false):
		return false
	var trip := Trip.new()
	trip.person = person as Node3D
	trip.id = id
	trip.down = false
	if not _claim(trip):
		return false
	_hold(trip, true)
	_trips.append(trip)
	set_process(true)
	if _start(trip):
		return true
	_end(trip, true, false)
	return false


## Feed (CityLife: zu wenige im Bild): an einem Kiosk im Bild höchstens radius (m) von near eine Figur aus dem Vorrat holen
## (CityLife.unstash_at, Art "kiosk") und herauskommen lassen. null = keiner (kein Kiosk frei, Vorrat leer).
func feed(near: Vector3, radius: float) -> Node3D:
	var life := _life()
	if life == null or not life.has_method("unstash_at") or not _ensure():
		return null
	var found: Array = []
	for key: Variant in _kiosks:
		var id := String(key)
		var d := _flat(_stand(id), near)
		if d <= radius and can_use(id, false):
			found.append([d, id])
	var pick_id := _roll_near(found)
	if pick_id.is_empty():
		return null
	var path := _stair_path(pick_id, false, Vector3.INF)
	if path.size() < 2:
		return null
	var face := path[1] - path[0]
	face.y = 0.0
	var got: Variant = life.call("unstash_at", path[0], face.normalized() if face.length_squared() > 0.0001 else Vector3.FORWARD,
		STASH_KIND)
	if not (got is Node3D) or not is_instance_valid(got):
		return null
	if emerge(got, pick_id):
		stats["feeds"] = int(stats["feeds"]) + 1
		return got as Node3D
	# kam nicht heraus (Person nicht frei): zurück in den Vorrat
	if life.has_method("stash"):
		life.call("stash", got, STASH_KIND, {"id": pick_id, "exit_hint": pick_id, "until_s": 5.0})
	return null


## Durchweg planen (siehe Kopf): {"a", "b", "route" (m), "delay" (s)} – leer = lohnt nicht bzw. kein Kiosk passt.
func plan_through(from: Vector3, goal: Vector3) -> Dictionary:
	if not _ensure() or not from.is_finite() or not goal.is_finite() or _flat(from, goal) <= THROUGH_MIN:
		return {}
	var starts: Array = []
	for key: Variant in _kiosks:
		var id := String(key)
		var d := _flat(_stand(id), from)
		if d <= THROUGH_NEAR_A and can_use(id, true):
			starts.append([d, id])
	starts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for entry: Array in starts:
		var a := String(entry[1])
		var dist := _distances(String(_kiosks[a]["house"]))
		var best := ""
		var best_d := THROUGH_NEAR_B
		for key: Variant in _kiosks:
			var b := String(key)
			if b == a or not dist.has(String(_kiosks[b]["house"])):
				continue
			var dg := _flat(_kiosks[b]["door"], goal)
			if dg <= best_d and _alive(b):
				best = b
				best_d = dg
		if best != "" and best_d + THROUGH_GAIN < _flat(_kiosks[a]["door"], goal):
			var route := route_length(a, best)
			if is_finite(route):
				return {"a": a, "b": best, "route": route, "delay": route / THROUGH_PACE}
	return {}


## Durchweg zu goal (Transit-Besorgung von CityLife): true = die Person geht jetzt zu Kiosk A (plan_through), hinab und taucht
## später bei B auf (CityLife, exit_hint/until_s). false = normal weiterlaufen.
func through(person, goal: Vector3) -> bool:
	if not (person is Node3D) or not is_instance_valid(person):
		return false
	var plan := plan_through((person as Node3D).global_position, goal)
	if plan.is_empty():
		return false
	return descend(person, String(plan["a"]), {"exit_hint": String(plan["b"]), "until_s": float(plan["delay"]),
		"through": true})


## Punkt unten im Schacht, an dem eine Auftauchende beginnt (Bahnanfang hinauf); INF = Kiosk unbekannt bzw. tot.
func bottom_point(id: String) -> Vector3:
	if not _ensure():
		return Vector3.INF
	var path := _stair_path(id, false, Vector3.INF)
	return path[0] if path.size() >= 2 else Vector3.INF


## Gang abbrechen (CityLife: Fremdübernahme erkannt, Gruppe will die Person …): auf dem Weg hin sofort (finished false), auf den
## Stufen geht sie zu Ende – unten dann nicht verstecken, sondern wieder hinauf.
func cancel(person) -> void:
	var trip := _trip_of(person)
	if trip == null:
		return
	if trip.phase == PHASE_APPROACH:
		stats["aborts"] = int(stats["aborts"]) + 1
		_end(trip, true)
	else:
		trip.cancelled = true


## Ist diese Person gerade in einem Kiosk-Gang (hin, auf den Stufen, unten wartend)?
func busy_with(person) -> bool:
	return _trip_of(person) != null


## Laufende Gänge (alle Phasen) bzw. Passanten auf einer Kiosktreppe.
func active_count() -> int:
	return _trips.size()


func stairs_count() -> int:
	var n := 0
	for trip: Trip in _trips:
		if trip.phase == PHASE_STAIRS or trip.phase == PHASE_BACK or trip.phase == PHASE_STUCK:
			n += 1
	return n


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if _trips.is_empty():
		set_process(false)
		return
	for trip: Trip in _trips.duplicate():
		if _trips.has(trip):
			_step(trip, delta)


func _step(trip: Trip, delta: float) -> void:
	var p := trip.person
	if not is_instance_valid(p) or not p.is_inside_tree():
		_trips.erase(trip)   # freigegeben (crowd.remove_person) bzw. aus dem Baum genommen: nichts mehr anzufassen
		return
	trip.t += delta
	match trip.phase:
		PHASE_APPROACH:
			_step_approach(trip, delta)
		PHASE_STAIRS, PHASE_BACK:
			_step_stairs(trip)
		PHASE_DIRECT:
			_step_direct(trip)
		PHASE_STUCK:
			_step_stuck(trip)


## Weg zur Kiosktür: Fortschritt messen, ggf. neu bestellen; nah genug und Regeln frei -> Stufen.
func _step_approach(trip: Trip, delta: float) -> void:
	var p := trip.person
	if _foreign(trip) or not _kiosk_ok(trip.id) or trip.t > APPROACH_TIMEOUT:
		stats["aborts"] = int(stats["aborts"]) + 1
		_end(trip, true)
		return
	if trip.move_pending:
		_try_move(trip)
	var d := _flat(p.global_position, _stand(trip.id))
	if d < trip.best - APPROACH_PROGRESS:
		trip.best = d
		trip.stall = 0.0
	else:
		trip.stall += delta
	if d <= STAIR_JOIN or (trip.stall >= APPROACH_STALL and d <= APPROACH_NEAR):
		if _rules_ok(trip.id, true):
			if not _start(trip):
				stats["aborts"] = int(stats["aborts"]) + 1
				_end(trip, true)
			return
		trip.wait += delta
		if trip.wait > START_WAIT:
			stats["aborts"] = int(stats["aborts"]) + 1
			_end(trip, true)
		return
	if trip.stall >= APPROACH_STALL and not trip.move_pending:
		if trip.moves >= APPROACH_RETRIES:
			stats["aborts"] = int(stats["aborts"]) + 1
			_end(trip, true)
			return
		trip.move_pending = true
		trip.stall = 0.0


## Auf der Bahn: warten, bis sie endet (walker.script_path_result), Notausgang nach trip.limit.
func _step_stairs(trip: Trip) -> void:
	var p := trip.person
	if p.call("is_on_script_path") == true:
		if trip.t > trip.limit:
			# Notausgang (Zeitlupe, eingefroren …): ans Bahnende setzen und wie angekommen behandeln
			p.call("cancel_script_path")
			if not trip.path.is_empty():
				p.global_position = trip.path[trip.path.size() - 1]
			_path_end(trip, PATH_DONE)
		return
	_path_end(trip, int(p.get("script_path_result")))


## Unten ohne Bahn (betäubt): warten, bis sie wieder gehen kann, dann hinauf; nach STUCK_LIMIT vor die Tür versetzt.
func _step_stuck(trip: Trip) -> void:
	var p := trip.person
	if p.get("is_dead") == true:
		stats["died"] = int(stats["died"]) + 1
		_end(trip, true, false)
		return
	if trip.t > STUCK_LIMIT:
		_place_outside(trip)
		_end(trip, true)
		return
	if p.get("is_down") == true or p.get("displaced") == true or trip.up_path.size() < 2:
		return
	if _follow(trip, trip.up_path):
		trip.phase = PHASE_BACK


## Die Bahn ist zu Ende: hinab -> verstecken (sonst wieder hinauf), hinauf -> frei auf der Straße.
func _path_end(trip: Trip, result: int) -> void:
	_restore_wake(trip)
	var going_down := trip.phase == PHASE_STAIRS and trip.down
	if result == PATH_DIED or trip.person.get("is_dead") == true:
		stats["died"] = int(stats["died"]) + 1   # die Leiche liegt auf den Stufen (walker._lie_on_script_path)
		_end(trip, true, false)
		return
	if result == PATH_LEFT:
		stats["left"] = int(stats["left"]) + 1   # von außen versetzt (Sog, Displacertron, Einsteigen): nicht zurückholen
		_end(trip, true)
		return
	if result == PATH_BACK:
		if going_down:
			_end(trip, true)   # betäubt früh auf der Treppe: wieder oben am Anfang der Bahn, auf der Straße
		else:
			trip.phase = PHASE_STUCK   # beim Hinaufgehen betäubt: zurück unten im Schacht
			trip.t = 0.0
		return
	if going_down:
		if not _arrive_below(trip, false):
			_go_up(trip)
		return
	_end(trip, true)   # oben angekommen


## Unten angekommen (bzw. außer Sicht an der Tür, direct): übergeben. true = erledigt (versteckt, oder der Empfänger führt sie weiter,
## z. B. mit emerge), false = niemand nahm sie: der Gang bleibt in der Liste, sie geht wieder hinauf (direct: Abbruch).
## Reihenfolge: finished(p, id, true) – CityLife versteckt im Handler mit eigenem exit_hint/until_s; danach, falls weder versteckt
## noch weitergeführt, selbst CityLife.stash. Kamen exit_hint/until_s/through vom Aufrufer (own_where), zuerst selbst.
func _arrive_below(trip: Trip, direct: bool) -> bool:
	var p := trip.person
	if trip.cancelled or _foreign(trip) or not _alive(trip.id):
		return false
	_restore_wake(trip)   # CityLife.stash verlangt wake_until_ms <= jetzt (direct: das Fenster des Wegs zur Tür läuft noch)
	_hold(trip, false)    # Halt auf den Stand davor (stash prüft controlled – Rückfall)
	_trips.erase(trip)
	var stashed := trip.own_where and _stash_self(trip)
	finished.emit(p, trip.id, true)
	if not is_instance_valid(p):
		return true
	var next := _trip_of(p)
	if not stashed and not _is_away(p) and next == null:
		stashed = _stash_self(trip)   # niemand hat sie versteckt oder weitergeführt: selbst
		if not stashed:
			stats["stash_refused"] = int(stats["stash_refused"]) + 1
			_trips.append(trip)
			_hold(trip, true)
			return false
	if next != null and trip.claimed and not _is_away(p):
		next.claimed = true   # der Empfänger schickt sie gleich wieder hinauf (emerge): unsere Bindung geht mit
	elif stashed or _is_away(p):
		stats["stashed"] = int(stats["stashed"]) + 1
		if direct:
			stats["direct"] = int(stats["direct"]) + 1
		if trip.through:
			stats["throughs"] = int(stats["throughs"]) + 1
	trip.claimed = false   # versteckt: CityLife.stash hat die Bindung aufgelöst (life_busy -> life_away)
	return true


## Selbst verstecken: CityLife.stash(p, "kiosk", {id, exit_hint, until_s, entry, through}).
func _stash_self(trip: Trip) -> bool:
	var life := _life()
	if life == null or not life.has_method("stash") or not is_instance_valid(trip.person):
		return false
	var k: Dictionary = _kiosks.get(trip.id, {})
	var exit := trip.exit_hint if not trip.exit_hint.is_empty() else trip.id
	return life.call("stash", trip.person, STASH_KIND, {"id": trip.id, "exit_hint": exit, "until_s": trip.until_s,
		"entry": k.get("entry"), "through": trip.through}) == true


## Außer Sicht (PHASE_DIRECT, ein Bild nach _start): hinab ohne Bahn verstecken, herauf gleich vor die Tür.
func _step_direct(trip: Trip) -> void:
	if trip.down:
		if not _arrive_below(trip, true):
			stats["aborts"] = int(stats["aborts"]) + 1
			_end(trip, true)
		return
	var p := trip.person
	p.global_position = trip.path[trip.path.size() - 1] if trip.path.size() >= 2 else _stand(trip.id)
	stats["instant_exit"] = int(stats["instant_exit"]) + 1
	_end(trip, true)


static func _is_away(p: Object) -> bool:
	return (p as Node).has_meta("life_away") or p.get("displaced") == true


## Unten abgewiesen (Fremdübernahme, stash lehnt ab, Haus eingestürzt, cancel): dieselbe Bahn wieder hinauf.
func _go_up(trip: Trip) -> void:
	stats["back_up"] = int(stats["back_up"]) + 1
	trip.phase = PHASE_BACK
	trip.t = 0.0
	if not _follow(trip, trip.up_path):
		trip.phase = PHASE_STUCK


# ==============================================================================
#  BAHN, BINDUNG, WACHFENSTER
# ==============================================================================

## Stufen beginnen (hinab ab der eigenen Lage, herauf unten im Schacht). Außerhalb des Bilds ohne Bahn (PHASE_DIRECT): hinab gleich
## verstecken, herauf gleich vor die Tür. false = ging nicht (Bahn leer, Figur kann gerade keinen Weg gehen).
func _start(trip: Trip) -> bool:
	var p := trip.person
	var path := _stair_path(trip.id, trip.down, p.global_position if trip.down else Vector3.INF)
	if path.size() < 2:
		return false
	if not _in_view(_stand(trip.id), OFFVIEW_MARGIN):
		# außer Sicht: keine Bahn – im nächsten Bild (nie aus descend/emerge heraus melden) hinein bzw. vor die Tür
		trip.phase = PHASE_DIRECT
		trip.t = 0.0
		trip.path = path
		return true
	if not trip.down:
		# unten in den Schacht setzen, Blick die Bahn entlang
		p.global_position = path[0]
		p.set("velocity", Vector3.ZERO)
		var ahead := path[1] - path[0]
		if Vector2(ahead.x, ahead.z).length_squared() > 0.0001:
			p.rotation.y = atan2(-ahead.x, -ahead.z)
	if p.get("asleep") == true and p.has_method("set_asleep"):
		p.call("set_asleep", false)
	if not _follow(trip, path):
		return false
	trip.phase = PHASE_STAIRS
	if trip.down:
		trip.up_path = path.duplicate()
		trip.up_path.reverse()
		stats["descents"] = int(stats["descents"]) + 1
	else:
		trip.up_path = path
		stats["emerges"] = int(stats["emerges"]) + 1
	_last_start[trip.id] = Time.get_ticks_msec()
	return true


## Bahn gehen lassen (walker.follow_script_path) mit Wachfenster; true = läuft.
func _follow(trip: Trip, path: PackedVector3Array) -> bool:
	var p := trip.person
	if path.size() < 2 or not p.has_method("follow_script_path"):
		return false
	var pace := Config.NPC_SPEED
	if p.has_method("script_path_speed"):
		pace = float(p.call("script_path_speed"))
	pace = maxf(pace, 0.5)
	var length := _path_len(path) + p.global_position.distance_to(path[0])
	_set_wake(trip, length / pace + WAKE_PAD)
	if not bool(p.call("follow_script_path", path, pace, pace)):
		_restore_wake(trip)
		return false
	trip.path = path
	trip.t = 0.0
	trip.limit = length / pace * PATH_SLACK + PATH_GRACE
	return true


## Weg zur Kiosktür bestellen – mit Wegsuch-Token (walker.path_token, AP1), sonst im nächsten Bild noch einmal.
func _try_move(trip: Trip) -> void:
	var p := trip.person
	if p.has_method("path_token") and p.call("path_token") != true:
		return
	p.call("move_to", _stand(trip.id))
	trip.move_pending = false
	trip.moves += 1
	trip.stall = 0.0


## Wer sich im Schacht nicht mehr rührt: vor die Tür (Bahnende hinauf bzw. Stehpunkt).
func _place_outside(trip: Trip) -> void:
	var p := trip.person
	var spot := _stand(trip.id)
	var up := _stair_path(trip.id, false, Vector3.INF)
	if up.size() >= 2:
		spot = up[up.size() - 1]
	elif trip.up_path.size() >= 2:
		spot = trip.up_path[trip.up_path.size() - 1]
	if p.call("is_on_script_path") == true:
		p.call("cancel_script_path")
	p.global_position = spot


## Gang beenden: Wachfenster und Halt zurück, eigene Bindung freigeben (CityLife.release), finished(p, id, false) melden.
func _end(trip: Trip, release: bool, emit := true) -> void:
	_trips.erase(trip)
	var p := trip.person
	if not is_instance_valid(p):
		return
	_restore_wake(trip)
	_hold(trip, false)
	if release and trip.claimed:
		trip.claimed = false
		var life := _life()
		if life != null and life.has_method("release"):
			life.call("release", p)
	if emit:
		finished.emit(p, trip.id, false)


## Bindung holen: hält der Aufrufer (CityLife) schon eine (busy), bleibt es dabei; sonst claim(p, "kiosks"). Ohne CityLife frei.
func _claim(trip: Trip) -> bool:
	var life := _life()
	if life == null:
		return true
	if life.has_method("busy") and life.call("busy", trip.person) == true:
		return true
	if life.has_method("claim"):
		trip.claimed = life.call("claim", trip.person, CLAIM_OWNER) == true
		return trip.claimed
	return true


## Bummel-Zweig an/aus: pedestrian.life_hold (AP1; aus = Wert davor), sonst Rückfall controlled.
func _hold(trip: Trip, on: bool) -> void:
	var p := trip.person
	if not is_instance_valid(p) or on == (trip.hold != HOLD_NONE):
		return
	if on:
		if "life_hold" in p:
			trip.prev_hold = p.get("life_hold") == true
			p.set("life_hold", true)
			trip.hold = HOLD_LIFE
		else:
			trip.prev_controlled = p.get("controlled") == true
			p.set("controlled", true)
			trip.hold = HOLD_CONTROLLED
		return
	if trip.hold == HOLD_LIFE:
		p.set("life_hold", trip.prev_hold)
	elif trip.hold == HOLD_CONTROLLED:
		p.set("controlled", trip.prev_controlled)
	trip.hold = HOLD_NONE


## Wachfenster für seconds: activity_manager legt die Figur bis dahin nicht schlafen.
func _set_wake(trip: Trip, seconds: float) -> void:
	var p := trip.person
	var current := _wake_of(p)
	if trip.wake_set == 0:
		trip.wake_prev = current
	elif current == trip.wake_set:
		current = trip.wake_prev   # unser eigenes Fenster (Weg zur Tür) wird ersetzt, nicht verlängert
	trip.wake_set = Time.get_ticks_msec() + int(seconds * 1000.0)
	p.set("wake_until_ms", maxi(current, trip.wake_set))


## Wachfenster zurück auf den alten Wert – nur, wenn niemand es inzwischen verlängert hat (Treffer, Alarm).
func _restore_wake(trip: Trip) -> void:
	if trip.wake_set == 0:
		return
	var p := trip.person
	if is_instance_valid(p) and _wake_of(p) == trip.wake_set:
		p.set("wake_until_ms", trip.wake_prev)
	trip.wake_set = 0


# ==============================================================================
#  PRÜFUNGEN
# ==============================================================================

## Frei für einen Kiosk-Gang? Wie CityLife.stash: nicht tot/liegend/versetzt/im Wagen, keine fremde Steuerung, keine Panik, kein
## Wachfenster, keine Missions- oder Stadtleben-Sperre, kein Stammplatz, keine laufende Bahn, wach.
func _person_ok(p: Variant, emerging := false) -> bool:
	if not (p is Node3D) or not is_instance_valid(p) or not (p as Node).is_inside_tree():
		return false
	var o := p as Object
	if not o.has_method("follow_script_path") or o.call("is_on_script_path") == true:
		return false
	if o.get("is_dead") == true or o.get("is_down") == true or o.get("displaced") == true or o.get("in_vehicle") != null:
		return false
	if o.get("controlled") == true or o.get("in_combat") == true or o.get("hold_still") == true or o.get("hands_up") == true:
		return false
	if o.get("persuaded_by") != null:
		return false
	if _num(o, "panic_time") > 0.0 or _num(o, "convert_time") > 0.0 or _num(o, "psycho_time") > 0.0:
		return false
	if _wake_of(o) > Time.get_ticks_msec():
		return false
	if not emerging and o.get("asleep") == true:
		return false
	var home: Variant = o.get("home")
	if home is Vector3 and (home as Vector3).is_finite():
		return false
	for meta: String in ["life_away", "no_respawn", "mission_unit", "hauled_by", "ragdoll", "burning"]:
		if (p as Node).has_meta(meta):
			return false
	return true


## Hat ein anderes System die Person übernommen (siehe Kopf)?
func _foreign(trip: Trip) -> bool:
	var p := trip.person
	if p.get("is_dead") == true or p.get("is_down") == true or p.get("displaced") == true or p.get("in_vehicle") != null:
		return true
	if p.get("in_combat") == true or p.get("hold_still") == true or p.get("hands_up") == true or p.get("persuaded_by") != null:
		return true
	if _num(p, "panic_time") > 0.0 or _num(p, "convert_time") > 0.0 or _num(p, "psycho_time") > 0.0:
		return true
	if trip.hold != HOLD_CONTROLLED and p.get("controlled") == true:
		return true
	var wake := _wake_of(p)
	return wake > Time.get_ticks_msec() and wake != trip.wake_set


## Regeln je Kiosk und Richtung: frei laut passages, Deckel METRO_ACTIVE, Lücke METRO_GAP, kein Gegenverkehr auf den Stufen.
func _rules_ok(id: String, down: bool) -> bool:
	if not _kiosk_ok(id) or stairs_count() >= METRO_ACTIVE:
		return false
	if Time.get_ticks_msec() - int(_last_start.get(id, -1000000)) < int(METRO_GAP * 1000.0):
		return false
	for trip: Trip in _trips:
		if trip.id == id and trip.phase != PHASE_APPROACH and trip.phase != PHASE_DIRECT 				and (trip.phase == PHASE_STAIRS and trip.down) != down:
			return false
	return true


func _kiosk_ok(id: String) -> bool:
	if _passages == null or not is_instance_valid(_passages):
		return false
	if _passages.has_method("npc_kiosk_ok"):
		return _passages.call("npc_kiosk_ok", id) == true
	return _alive(id)


## Führt der Kiosk noch irgendwohin (unabhängig davon, ob gerade ein Agent ihn benutzt)?
func _alive(id: String) -> bool:
	if _passages == null or not is_instance_valid(_passages):
		return false
	var info: Variant = _passages.call("entrance_info", id)
	return info is Dictionary and (info as Dictionary).get("usable", false) == true


## Liegt pos im Bild (activity.in_view_i, AP1; vorzeichenrichtig: margin < 0 = tief im Bild)? Rückfall: alter Wachkreis um den
## Kamera-Pivot (camera_radius). Ohne Kamera: ja.
## Multiplayer Stufe 0 (2026-11-17): in_view_i heißt jetzt „in IRGENDEINER Sicht“ (lokal + Zusatzsichten) – Kioskwege mit Bahn
## also auch im Bild eines Mitspielers, „außer Sicht“ (PHASE_DIRECT) nur außerhalb aller. Ohne Zusatzsicht wie bisher.
func _in_view(pos: Vector3, margin: float) -> bool:
	if _main == null or not is_instance_valid(_main):
		return true
	var act: Variant = _main.get("activity")
	if not (act is Object) or not is_instance_valid(act):
		return true
	if (act as Object).has_method("in_view_i"):
		return (act as Object).call("in_view_i", pos, margin) == true
	var rig: Variant = _main.get("camera_rig")
	if (act as Object).has_method("camera_radius") and rig is Node3D and is_instance_valid(rig):
		var c := (rig as Node3D).global_position
		return Vector2(pos.x - c.x, pos.z - c.z).length() - float((act as Object).call("camera_radius")) < margin
	return true


# ==============================================================================
#  KIOSKS UND TUNNELGRAPH
# ==============================================================================

## Bahn von passages.npc_stair_path; Rückfall (ältere passages.gd): Rampe Stehpunkt -> Tür -> DEPTH tief in den Kiosk hinein.
func _stair_path(id: String, down: bool, from: Vector3) -> PackedVector3Array:
	if _passages == null or not is_instance_valid(_passages):
		return PackedVector3Array()
	if _passages.has_method("npc_stair_path"):
		# Ohne eigenen Startpunkt ist die Bahn je Kiosk und Richtung immer dieselbe – gemerkt (die hinauf endet an einem
		# eingerasteten Straßenpunkt: closest_point, ~0,5 ms; gemessen kostete ein Herauskommen am Kiosk so bis 0,9 ms im Takt).
		# Ein toter Kiosk (_alive) bekommt keine; _build_graph (Kiosk gesprengt, Tunnel eingestürzt, Haus weg) leert den Speicher.
		var key := "%s|%d" % [id, 1 if down else 0]
		if not from.is_finite():
			var hit: Variant = _path_cache.get(key)
			if hit is PackedVector3Array:
				return hit if _alive(id) else PackedVector3Array()
		var got: Variant = _passages.call("npc_stair_path", id, down, DEPTH, from)
		var path: PackedVector3Array = got if got is PackedVector3Array else PackedVector3Array()
		if not from.is_finite() and path.size() >= 2:
			_path_cache[key] = path
		return path
	if not _kiosks.has(id) or not _alive(id):
		return PackedVector3Array()
	var k: Dictionary = _kiosks[id]
	var door: Vector3 = k["door"]
	var inner := door - (k["forward"] as Vector3) * 1.5 + Vector3.DOWN * DEPTH
	var pts := PackedVector3Array([k["stand"], door, inner])
	if not down:
		pts.reverse()
	return pts


func _stand(id: String) -> Vector3:
	var k: Variant = _kiosks.get(id)
	return (k as Dictionary)["stand"] if k is Dictionary else Vector3.INF


## Bereit? Hauptszene, passages, Graph aktuell.
func _ensure() -> bool:
	if _main == null or not is_instance_valid(_main):
		_main = get_tree().current_scene if is_inside_tree() else null
		if _main == null:
			return false
	_bind()
	if _passages == null:
		return false
	if _graph_dirty:
		_build_graph()
	return true


## passages und interiors der Hauptszene holen; Signale für den Neubau des Graphen einmal verbinden.
func _bind() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var p: Variant = _main.get("passages")
	var pass_obj: Object = p as Object if p is Object and is_instance_valid(p) else null
	if pass_obj != _passages:
		_passages = pass_obj
		_graph_dirty = true
		if _passages != null:
			_connect(_passages, "entrance_destroyed", _on_entrance_destroyed)
			_connect(_passages, "tunnel_caved", _on_tunnel_caved)
	var bi: Variant = _main.get("interiors")
	var bi_obj: Object = bi as Object if bi is Object and is_instance_valid(bi) else null
	if bi_obj != _interiors:
		_interiors = bi_obj
		_graph_dirty = true
		if _interiors != null:
			_connect(_interiors, "building_removed", _on_building_removed)


static func _connect(source: Object, signal_name: String, target: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, target):
		source.connect(signal_name, target)


## Graph der Unterwelt: Kiosk -> Haus seiner unteren Tür (Keller bzw. Besitzer des Platztunnels), Tunnel zwischen zwei Häusern als
## Kante (beide Enden leben, nicht verschüttet, kein Einsturz). Ein Platzkiosk hinter einem Einsturz in seinem Tunnel ist eine Insel.
func _build_graph() -> void:
	_graph_dirty = false
	_path_cache.clear()
	_kiosks.clear()
	_adj.clear()
	if _passages == null or not is_instance_valid(_passages):
		return
	for key: Variant in _passages.call("entrance_ids"):
		var id := String(key)
		var info: Variant = _passages.call("entrance_info", id)
		if not (info is Dictionary) or (info as Dictionary).is_empty():
			continue
		var d: Dictionary = info
		var entry: Variant = d.get("entry")
		var house := _house_key(entry)
		var leg := CELLAR_LEG
		var tube := String(d.get("tunnel", ""))
		if String(d.get("kind", "")) == "plaza" and not tube.is_empty():
			var t: Variant = _passages.call("info", tube)
			if t is Dictionary and not (t as Dictionary).is_empty():
				leg = _path_len((t as Dictionary).get("pts", PackedVector3Array()))
				if not _tunnel_open(t as Dictionary):
					house = "island:" + id   # hinter einem Einsturz im eigenen Platztunnel: eine Insel
		var stand: Variant = d.get("stand", Vector3.INF)
		var door: Variant = d.get("door", Vector3.INF)
		if not (stand is Vector3) or not (stand as Vector3).is_finite():
			stand = door
		_kiosks[id] = {"door": door, "stand": stand, "forward": d.get("forward", Vector3.BACK), "kind": d.get("kind", ""),
			"house": house, "leg": leg, "entry": entry}
	for key: Variant in _passages.call("passage_ids"):
		var t: Variant = _passages.call("info", String(key))
		if not (t is Dictionary) or String((t as Dictionary).get("kind", "")) != "tunnel":
			continue
		var td: Dictionary = t
		if not String(td.get("entrance", "")).is_empty() or not _tunnel_open(td):
			continue
		var ends: Variant = td.get("ends", [])
		if not (ends is Array) or (ends as Array).size() < 2:
			continue
		var houses: Array[String] = []
		for end: Variant in ends:
			houses.append(_house_key((end as Dictionary).get("entry") if end is Dictionary else null))
		if houses[0].is_empty() or houses[1].is_empty() or houses[0] == houses[1]:
			continue
		var w := _path_len(td.get("pts", PackedVector3Array())) + HOUSE_HOP
		_add_edge(houses[0], houses[1], w)
		_add_edge(houses[1], houses[0], w)


## Schlüssel eines Hauses im Graphen: "h" + Instanz-ID des Entry (RefCounted: die IDs sind negativ), "" = keins.
static func _house_key(entry: Variant) -> String:
	if entry is Object and is_instance_valid(entry):
		return "h%d" % (entry as Object).get_instance_id()
	return ""


func _add_edge(a: String, b: String, w: float) -> void:
	var list: Array = _adj.get(a, [])
	list.append([b, w])
	_adj[a] = list


## Tunnel begehbar: beide Enden leben, kein Mund verschüttet, kein Einsturz, Link nicht für immer weg.
static func _tunnel_open(t: Dictionary) -> bool:
	if t.get("severed", false) == true:
		return false
	var caves: Variant = t.get("caves", [])
	if caves is Array and not (caves as Array).is_empty():
		return false
	for key: String in ["alive", "buried"]:
		var pair: Variant = t.get(key, [])
		if pair is Array:
			for v: Variant in pair:
				if (key == "alive" and v == false) or (key == "buried" and v == true):
					return false
	return true


## Kürzeste Wege (m) von einem Haus über die Tunnel (Dijkstra; der Graph ist klein).
func _distances(start: String) -> Dictionary:
	var dist := {start: 0.0}
	if start.is_empty():
		return dist
	var open: Array[String] = [start]
	var done := {}
	while not open.is_empty():
		var bi := 0
		for i in range(1, open.size()):
			if float(dist[open[i]]) < float(dist[open[bi]]):
				bi = i
		var h: String = open[bi]
		open.remove_at(bi)
		if done.has(h):
			continue
		done[h] = true
		for edge: Variant in _adj.get(h, []):
			var n := String((edge as Array)[0])
			var nd := float(dist[h]) + float((edge as Array)[1])
			if nd < float(dist.get(n, INF)):
				dist[n] = nd
				open.append(n)
	return dist


func _on_tunnel_caved(_id: String, _at: Vector3) -> void:
	_graph_dirty = true


func _on_building_removed(_body: Node3D) -> void:
	_graph_dirty = true


## Kiosk gesprengt: wer auf seinen Stufen ist, stirbt (wie die Agenten in passages._wreck_entrance), wer hinläuft, bricht ab.
func _on_entrance_destroyed(id: String) -> void:
	_graph_dirty = true
	for trip: Trip in _trips.duplicate():
		if trip.id != id or not is_instance_valid(trip.person):
			continue
		if trip.phase == PHASE_APPROACH or trip.phase == PHASE_DIRECT:
			stats["aborts"] = int(stats["aborts"]) + 1
			_end(trip, true)
			continue
		var p := trip.person
		if p.get("is_dead") == true or not p.has_method("apply_damage"):
			continue
		var lethal := maxf(1000.0, _num(p, "max_health") + _num(p, "health") + 1.0)
		var push := p.global_position - _stand(id)
		push.y = 0.0
		if p.has_method("set_last_hit"):
			p.call("set_last_hit", 60.0, p.global_position + Vector3.UP * 1.4, "collapse")
		p.call("apply_damage", lethal, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, true)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Aus [[Abstand, id], …] würfeln: die PICK_CHOICES nächsten, Gewicht 1 / (1 + Abstand / PICK_FALLOFF). "" = leer.
func _roll_near(found: Array) -> String:
	if found.is_empty():
		return ""
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var n := mini(found.size(), PICK_CHOICES)
	var total := 0.0
	for i in n:
		total += 1.0 / (1.0 + float(found[i][0]) / PICK_FALLOFF)
	var roll := _rng.randf() * total
	for i in n:
		roll -= 1.0 / (1.0 + float(found[i][0]) / PICK_FALLOFF)
		if roll <= 0.0:
			return String(found[i][1])
	return String(found[n - 1][1])


func _trip_of(person: Variant) -> Trip:
	for trip: Trip in _trips:
		if trip.person == person:
			return trip
	return null


func _life() -> Object:
	var parent := get_parent()
	if parent != null and (String(parent.name) == CITY_LIFE or parent.has_method("stash")):
		return parent
	if _main != null and is_instance_valid(_main):
		return _main.get_node_or_null(CITY_LIFE)
	return null


## Eigener Würfel: LifeSeed.rng(SALT) (scripts/world/life_seed.gd – gleiche Karte + gleicher Seed = gleiches Leben), sonst
## CITY_SEED + Salz.
func _make_rng() -> RandomNumberGenerator:
	if ResourceLoader.exists(LIFE_SEED_PATH):
		var script: Variant = load(LIFE_SEED_PATH)
		if script is Script:
			var made: Variant = (script as Object).call("rng", SALT)
			if made is RandomNumberGenerator:
				return made
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([Config.CITY_SEED, SALT])
	return rng


static func _wake_of(o: Object) -> int:
	var v: Variant = o.get("wake_until_ms")
	return int(v) if v is int or v is float else 0


static func _num(o: Object, prop: String) -> float:
	var v: Variant = o.get(prop)
	return float(v) if v is float or v is int else 0.0


static func _flat(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _path_len(pts: Variant) -> float:
	var total := 0.0
	if pts is PackedVector3Array:
		var list: PackedVector3Array = pts
		for i in range(1, list.size()):
			total += list[i - 1].distance_to(list[i])
	return total
