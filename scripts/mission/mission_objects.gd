extends Node
## mission_objects.gd – DIE GESETZTEN OBJEKTE EINER MISSION IM SPIEL. Kind des mission_runner. setup() erfasst beim
## Missionsstart (mission_runner._prepare, sobald die Navigation steht) alle Original-Objekte (city.objects) und
## Straßenmöbel (city.props), die der Stadtbau aufgestellt hat (main.mission_objects = city_edits.built), und versteckt
## die mit spawn "script". Danach beantwortet es die Fragen und Befehle der Regelsprache:
##   Auslöser   is_near (AGENT TOUCHES OBJECT), is_destroyed (OBJECT DESTROYED), damage_ratio (OBJECT HIT)
##   Aktionen   set_shown (SPAWN / REMOVE), destroy (DESTROY), move (MOVE OBJECT: Tor fährt herunter, Tür schwenkt)
##
## ABFRAGEN STATT SIGNALEN: destruction.gd und props.gd melden Zerstörung ohne Missions-id und Schaden gar nicht. Der
## Zustand wird an den Registereinträgen selbst abgelesen (Struct.health/destroyed, Prop.health/destroyed, gültiger
## Knoten) – ein paar Feldzugriffe je Frage, der Runner fragt alle 0,2 s. Den Prop hält dieser Index SELBST:
## props.prop_of liefert nach der Zerstörung null. Struct und Prop bleiben untypisiert: Ihr Typ hieße destruction.gd
## und props.gd vorzuladen – samt Verkehr, Effekten und Fahrzeugbau –, nur um zwei innere Klassen zu benennen.
##
## DER QUADER eines Objekts (Berühren, Mitte, Durchgang): bei Original-Objekten die Katalogmaße aus meta "swo" (gedreht
## wie das Objekt, Ursprung = Mitte der Grundfläche, bei losen Körpern = Quadermitte), bei Straßenmöbeln der Kasten
## um ihre sichtbaren Meshes im eigenen Drehrahmen. Lage und Drehung kommen immer live vom Knoten (bzw. vom losen
## Körper), der Quader dreht mit.
##
## VERSTECKT (spawn "script", REMOVE): Wurzel unsichtbar, alle Körper auf Ebene 0 (gemerkt), lose Körper eingefroren –
## mit Maske 0 fiele ein geweckter Körper sonst aus der Welt (props._sync_loose begräbt ihn still) –, Ausweich-
## Hindernisse aus, Registereintrag versteckt (destruction.set_struct_hidden / props.set_hidden: kein Schaden, keine
## Explosion, kein Brand), Deck aus bzw. Durchgang offen. Gezeigt kommt alles genau so zurück.
##
## BEWEGEN: eine Fahrt je Objekt in _physics_process, weich (smoothstep) oder gleichmäßig. Die Körper sind StaticBody3D
## (Jolt übernimmt die neue Lage im nächsten Schritt), lose Körper fahren eingefroren-kinematisch und schieben dabei. Was
## auf oder an dem Objekt liegt (Leichen, Waffen, loser Müll), wird unterwegs geweckt, die Register (Explosionen,
## Flammen) laufen alle MOVE_TICK nach. Bricht das Objekt unterwegs zusammen, endet die Fahrt – sein eigener Einsturz
## bewegt dieselbe Wurzel. Der Durchgang im Wegenetz (city_navigation.add_passage) schließt sich, sobald eine Fahrt
## Richtung "versperrt" beginnt, und öffnet sich erst am Ende einer Fahrt, die den Weg frei macht. Begehbare Objekte
## (Brücke, Rampe, Gleis) fahren nie: Ihre Wege und Höhentabellen sind beim Laden fest gebacken.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const KIND_OBJECT := "object"   # city.objects (Original-Objekte)
const KIND_PROP := "prop"       # city.props (Straßenmöbel)
## Höhenband beim Berühren: so weit unter der Unterkante und über der Oberkante zählt ein Fußpunkt noch
const TOUCH_BAND := 0.5
## Kürzeste Fahrt (s): "0 Sekunden" setzt das Ziel im nächsten Physikbild, und ein WAIT darauf endet sofort
const MOVE_MIN_TIME := 0.05
## Während einer Fahrt so oft (s): Liegendes wecken, Register nachführen
const MOVE_TICK := 0.2
## Durchgang offen, wenn die alte Grundfläche nur noch zu höchstens diesem Anteil belegt ist (OPEN_SAMPLES² Stichproben)
const OPEN_SHARE := 0.2
const OPEN_SAMPLES := 5
## Versunken: Oberkante höchstens so weit über dem Boden – man geht darüber hinweg
const SINK_CLEAR := 0.3
## Prüftakt (s) für Durchgänge zerstörter Objekte (ein zerschossener Zaun gibt den Weg frei)
const WATCH_TICK := 0.5
## Zerstören per Skript: so viel über die Lebenspunkte hinaus (Ruinen halten das Anderthalbfache aus)
const DESTROY_EXTRA := 1.0e6
## Weckkasten: so viel um den Quader herum (Leichen, Waffen, loser Müll – wie destruction._release)
const WAKE_MARGIN := 0.6
## Nach dem ÖFFNEN (_queue_reopen): je Bild höchstens so viele Figuren prüfen und davon so viele neu planen lassen –
## wie destruction (SWO_REPATH_CHECKS / SWO_REPATH_PER_FRAME), jede Neuplanung ist eine Wegsuche
const REOPEN_CHECKS := 48
const REOPEN_PER_FRAME := 4

var _nav            # CityNavigation (add_passage, set_passage_open, set_deck_alive, path_uses_*)
var _destruction    # Destruction oder null (library_struct, damage_structure, refresh_struct, queue_repath)
var _props          # Props oder null (props_for, damage, set_hidden, relocate, claim_loose)
var _crowd          # CrowdSpawner oder null (pedestrians) – für _queue_reopen
var _squad          # Squad oder null (agents)
var _reopen: Array = []   # Figuren, die nach einem Öffnen noch geprüft werden (_drain_reopen)
## id -> Eintrag: id, kind, def (Missionseintrag), node, swo, struct, prop, body (loser Körper), clutter (MultiMesh-Feld),
## indestructible, walkable, deck, passage, health0, home_pos, home_yaw, yaw_now, ground, center_off, half, box_yaw,
## last_center, shown, destroyed, ratio, saved, frozen, obstacles, gi_off
var _index := {}
var _moves := {}    # id -> laufende Fahrt: from_pos, to_pos, from_yaw, to_yaw, time, duration, linear, tick, freeze
var _watched: Array[String] = []   # ids mit Durchgang, deren Zerstörung noch nicht gesehen ist
var _watch_left := WATCH_TICK


func _init() -> void:
	name = "MissionObjects"


func _ready() -> void:
	set_physics_process(not _moves.is_empty())
	set_process(not _watched.is_empty())


## Verweise auf Register-Einträge lösen (Struct und Prop sind RefCounted und hielten Meshes und Körper fest).
func _exit_tree() -> void:
	_moves.clear()
	_index.clear()
	_watched.clear()
	_reopen.clear()


# ==============================================================================
#  ERFASSEN
# ==============================================================================

func setup(p_main, p_data: Dictionary) -> void:
	_index.clear()
	_moves.clear()
	_watched.clear()
	_reopen.clear()
	_nav = p_main.get("navigation")
	_crowd = p_main.get("crowd")
	_squad = p_main.get("squad")
	var combat = p_main.get("combat")
	_destruction = combat.get("destruction") if combat != null else null
	_props = _destruction.get("props") if _destruction != null else null
	var built_value: Variant = p_main.get("mission_objects")
	var built: Dictionary = built_value if built_value is Dictionary else {}
	var city_value: Variant = p_data.get("city", {})
	var city: Dictionary = city_value if city_value is Dictionary else {}
	# Missionseintrag je id (die Kennungen sind missionsweit eindeutig, MissionData.new_id)
	var defs := {}
	for pair: Array in [["objects", KIND_OBJECT], ["props", KIND_PROP]]:
		var list: Variant = city.get(pair[0], [])
		if not (list is Array):
			continue
		for entry: Variant in list:
			if entry is Dictionary:
				var id := str((entry as Dictionary).get("id", ""))
				if id != "" and not defs.has(id):
					defs[id] = [pair[1], entry]
	var nodes: Array = []
	for key: Variant in built:
		var node: Variant = built[key]
		if defs.has(str(key)) and is_instance_valid(node) and node is Node3D:
			nodes.append(node)
	var prop_by_node: Dictionary = {}
	if _props != null and _props.has_method("props_for"):
		prop_by_node = _props.props_for(nodes)
	for key: Variant in built:
		var id := str(key)
		var node_value: Variant = built[key]
		if not defs.has(id) or not is_instance_valid(node_value) or not (node_value is Node3D):
			continue
		var node: Node3D = node_value
		var def: Array = defs[id]
		var entry := _make_entry(id, str(def[0]), def[1], node, prop_by_node.get(node))
		_index[id] = entry
		if int(entry["passage"]) >= 0:
			_watched.append(id)
	var hidden := 0
	for id: String in _index:
		var def: Dictionary = _index[id]["def"]
		# spawn per get: Das Editor-Testspiel muss die Mission nicht normalisiert haben
		if str(def.get("spawn", "start")) == "script":
			set_shown(id, false)
			hidden += 1
	if not _index.is_empty():
		print("Missionsobjekte: %d erfasst, %d versteckt bis SPAWN, %d mit Durchgang" % [_index.size(), hidden,
			_watched.size()])
	set_physics_process(false)
	set_process(not _watched.is_empty() or not _reopen.is_empty())


func _make_entry(id: String, kind: String, def: Dictionary, node: Node3D, prop) -> Dictionary:
	var swo: Dictionary = {}
	if node.has_meta("swo") and node.get_meta("swo") is Dictionary:
		swo = node.get_meta("swo")
	var s = null
	if _destruction != null and kind == KIND_OBJECT and str(swo.get("route", "")) == "struct":
		s = _destruction.library_struct(id)
	var body: RigidBody3D = node as RigidBody3D
	if body == null and prop != null and is_instance_valid(prop.body) and prop.body is RigidBody3D:
		body = prop.body   # loser Straßenmüll aus dem Editor: Bild = MultiMesh-Feld, Körper unter props
	var physics := str(swo.get("physics", ""))
	var health0 := 0.0
	if s != null:
		health0 = float(s.max_health)
	elif prop != null:
		health0 = float(prop.health)
	var e := {
		"id": id, "kind": kind, "def": def, "node": node, "swo": swo, "struct": s, "prop": prop, "body": body,
		"clutter": node is MultiMeshInstance3D,
		"indestructible": bool(def.get("indestructible", false)) or str(swo.get("smash", "")) == "none",
		"walkable": physics == "walkable" or physics == "deck" or int(swo.get("deck", -1)) >= 0,
		# Props tragen den Durchgang nicht in "swo" (props._skin färbte sonst ihre Trümmer grau), sondern in "nav_passage"
		"deck": int(swo.get("deck", -1)), "health0": health0,
		"passage": int(swo.get("passage", node.get_meta("nav_passage") if node.has_meta("nav_passage") else -1)),
		"shown": true, "destroyed": false, "ratio": 0.0, "saved": [], "frozen": [], "obstacles": [],
		"gi_off": false,
	}
	var origin := _origin(e)
	var yaw := _yaw(e)
	e["home_pos"] = origin
	e["home_yaw"] = yaw
	e["yaw_now"] = yaw
	e["box_yaw"] = yaw
	if swo.get("size") is Vector3:
		var size: Vector3 = swo["size"]
		e["half"] = size * 0.5
		# Ursprung = Mitte der Grundfläche; ein loser Körper hat ihn in der Quadermitte (city_edits._build_physical)
		e["center_off"] = Vector3.ZERO if node is RigidBody3D else Vector3(0.0, size.y * 0.5, 0.0)
	else:
		var box := _mesh_box(node, origin, yaw)
		if box.size == Vector3.ZERO and prop != null:
			# nichts Sichtbares (Modell fehlt): der Trefferzylinder aus props.gd, achsparallel
			var radius := float(prop.radius)
			var height := float(prop.height)
			var foot: Vector3 = prop.position
			e["box_yaw"] = 0.0
			e["half"] = Vector3(radius, height * 0.5, radius)
			e["center_off"] = foot + Vector3.UP * height * 0.5 - origin
		else:
			if box.size == Vector3.ZERO:
				box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
			e["half"] = box.size * 0.5
			e["center_off"] = Basis(Vector3.UP, yaw) * box.get_center()
	var center: Vector3 = origin + (e["center_off"] as Vector3)
	e["last_center"] = center
	e["ground"] = Terrain.ground_at(center.x, center.z)
	return e


## Kasten um die sichtbaren Meshes im Rahmen (origin, yaw) – Größe 0, wenn es keine gibt. Nur MeshInstance3D und
## MultiMeshInstance3D: Ein Licht (Laterne) ist auch eine VisualInstance3D, seine AABB ist aber seine Reichweite.
static func _mesh_box(node: Node3D, origin: Vector3, yaw: float) -> AABB:
	var inv := Transform3D(Basis(Vector3.UP, yaw), origin).affine_inverse()
	var box := AABB()
	var first := true
	# owned = false: Die Kinder des Stadtbaus haben keinen Besitzer, find_children übersähe sie sonst
	var list: Array[Node] = node.find_children("*", "GeometryInstance3D", true, false)
	list.append(node)
	for child: Node in list:
		var geometry := child as GeometryInstance3D
		if geometry == null or not geometry.is_visible_in_tree():
			continue
		if geometry is MeshInstance3D:
			if (geometry as MeshInstance3D).mesh == null:
				continue
		elif geometry is MultiMeshInstance3D:
			if (geometry as MultiMeshInstance3D).multimesh == null:
				continue
		else:
			continue
		var local: AABB = (inv * geometry.global_transform) * geometry.get_aabb()
		if first:
			box = local
			first = false
		else:
			box = box.merge(local)
	return box


# ==============================================================================
#  FRAGEN
# ==============================================================================

func has_object(id: String) -> bool:
	return _index.has(id)


## Der Knoten, an dem man etwas festmachen kann (positionaler Ton): die Wurzel, bei losen Körpern der Körper. null, wenn
## es das Objekt nicht (mehr) gibt – und bei Editor-Straßenmüll ohne Körper (Poller): Dessen MultiMesh-Feld liegt im
## Ursprung der Stadt, nicht beim Stück. Dann gilt position_of.
func node_of(id: String) -> Node3D:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return null
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is RigidBody3D and not (body as Node).is_queued_for_deletion():
		return body
	if bool(e["clutter"]):
		return null
	# Ebenso eine Wurzel, deren Ursprung nicht im eigenen Quader liegt: Der Dampfgully (city_edits.build_prop) baut seine
	# Meshes an der Weltstelle in einen Halter im Stadtursprung – ein Ton daran klänge aus der Stadtmitte.
	if (e["center_off"] as Vector3).length() > (e["half"] as Vector3).length() + 1.0:
		return null
	var node: Variant = e["node"]
	if is_instance_valid(node) and node is Node3D and not (node as Node).is_queued_for_deletion():
		return node
	return null


## Mitte des Quaders, live – nach der Zerstörung die zuletzt bekannte.
func position_of(id: String) -> Vector3:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return Vector3.ZERO
	if _node_ok(e):
		e["last_center"] = _frame(e).origin
	return e["last_center"]


## Mitte der Unterkante (der Quader steht immer aufrecht, _frame) – dort setzt eine EXPLOSION am Objekt ihren Krater an:
## combat._crater_at sucht den Boden nur 1 m unter dem Punkt, die Mitte eines 3-m-Tors liegt 1,5 m hoch.
func foot_of(id: String) -> Vector3:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return Vector3.ZERO
	return position_of(id) + Vector3.DOWN * (e["half"] as Vector3).y


func is_destroyed(id: String) -> bool:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return false
	_poll(e)
	return bool(e["destroyed"])


## 0 unversehrt .. 1 zerstört. Lebenspunkte wachsen nicht nach – der Wert steigt nur.
func damage_ratio(id: String) -> float:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return 0.0
	_poll(e)
	return float(e["ratio"])


## Steht pos (Fußpunkt) bis reach Meter am gedrehten Quader, im Höhenband TOUCH_BAND um Unter- und Oberkante?
## Versteckte und zerstörte Objekte berührt niemand.
func is_near(id: String, pos: Vector3, reach: float) -> bool:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty() or not bool(e["shown"]) or not _node_ok(e):
		return false
	_poll(e)
	if bool(e["destroyed"]):
		return false
	var local := _frame(e).affine_inverse() * pos
	var half: Vector3 = e["half"]
	var r := maxf(reach, 0.0)
	return absf(local.x) <= half.x + r and absf(local.z) <= half.z + r \
		and local.y >= -half.y - TOUCH_BAND and local.y <= half.y + TOUCH_BAND


## Sichtbar in der Welt: nicht vom Skript versteckt und noch vorhanden.
func is_shown(id: String) -> bool:
	var e: Dictionary = _index.get(id, {})
	return not e.is_empty() and bool(e["shown"]) and _node_ok(e)


# ==============================================================================
#  ZEIGEN UND VERSTECKEN
# ==============================================================================

## Erscheinen (SPAWN) oder verschwinden (REMOVE): Bild, Kollision, Register, Navigation. Ein zerstörtes Objekt kommt
## nicht wieder; verstecken lässt sich auch ein Wrack. Eine laufende Fahrt springt vorher an ihr Ziel.
func set_shown(id: String, shown: bool) -> void:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty() or bool(e["shown"]) == shown or not _node_ok(e):
		return
	if shown:
		_poll(e)
		if bool(e["destroyed"]):
			return
	if _moves.has(id):
		_end_move(id, true)
	if shown:
		_show(e)
	else:
		_hide(e)


func _hide(e: Dictionary) -> void:
	var node: Node3D = e["node"]
	var saved: Array = []
	var frozen: Array = []
	for body: CollisionObject3D in _collision_objects(e):
		var rigid := body as RigidBody3D
		if rigid != null:
			frozen.append([rigid, rigid.freeze])
			rigid.freeze = true
		saved.append([body, body.collision_layer, body.collision_mask])
		body.collision_layer = 0
		body.collision_mask = 0
	var obstacles: Array = []
	for child: Node in node.find_children("*", "NavigationObstacle3D", true, false):
		var obstacle := child as NavigationObstacle3D
		if obstacle.avoidance_enabled:
			obstacle.avoidance_enabled = false
			obstacles.append(obstacle)
	node.visible = false
	e["saved"] = saved
	e["frozen"] = frozen
	e["obstacles"] = obstacles
	e["shown"] = false
	var s = e["struct"]
	if s != null and _destruction != null and _destruction.has_method("set_struct_hidden"):
		_destruction.set_struct_hidden(s, true)
	var prop = e["prop"]
	if prop != null and _props != null and _props.has_method("set_hidden"):
		_props.set_hidden(prop, true)
	_set_deck(e, false)
	_set_passage(e, true)
	_wake_around(e)   # was darauf lag, fällt


func _show(e: Dictionary) -> void:
	var node: Node3D = e["node"]
	var saved: Array = e["saved"]
	for i in range(saved.size() - 1, -1, -1):
		var item: Array = saved[i]
		if is_instance_valid(item[0]):
			var body: CollisionObject3D = item[0]
			body.collision_layer = int(item[1])
			body.collision_mask = int(item[2])
	for item: Array in e["frozen"]:
		if is_instance_valid(item[0]):
			var rigid: RigidBody3D = item[0]
			rigid.freeze = bool(item[1])
	for obstacle: Variant in e["obstacles"]:
		if is_instance_valid(obstacle):
			(obstacle as NavigationObstacle3D).avoidance_enabled = true
	e["saved"] = []
	e["frozen"] = []
	e["obstacles"] = []
	node.visible = true
	e["shown"] = true
	var s = e["struct"]
	if s != null and _destruction != null and _destruction.has_method("set_struct_hidden"):
		_destruction.set_struct_hidden(s, false)   # trägt sich an der heutigen Stelle wieder ins Raster ein
	var prop = e["prop"]
	if prop != null and _props != null and _props.has_method("set_hidden"):
		_props.set_hidden(prop, false)
		if _props.has_method("relocate"):
			_props.relocate(prop)
	_set_deck(e, true)
	_set_passage(e, _pose_clear(e, _mover_pos(e), float(e["yaw_now"])))
	_wake_around(e)   # loser Müll, der inzwischen hineingerollt ist, wird von Jolt herausgeschoben


## Alle Körper des Objekts: der ganze Teilbaum der Wurzel, dazu der lose Körper des Editor-Mülls (hängt unter props) und
## der Platzhalter-Körper eines Pollers (Kollisionsform des Felds, props Prop.collision).
func _collision_objects(e: Dictionary) -> Array:
	var out: Array = []
	var node: Variant = e["node"]
	if is_instance_valid(node) and node is Node:
		_collect_bodies(node, out)
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is CollisionObject3D and not out.has(body):
		out.append(body)
	var prop = e["prop"]
	if prop != null and is_instance_valid(prop.collision) and prop.collision is Node:
		var parent: Node = (prop.collision as Node).get_parent()
		if parent is CollisionObject3D and not out.has(parent):
			out.append(parent)
	return out


static func _collect_bodies(node: Node, out: Array) -> void:
	if node is CollisionObject3D:
		out.append(node)
	for child in node.get_children():
		_collect_bodies(child, out)


# ==============================================================================
#  ZERSTÖREN
# ==============================================================================

## DESTROY: mit dem eigenen Zerstörbild des Objekts – Struktur über destruction.damage_structure (Einsturz, Zerspringen,
## Explosion, Ausbrennen je Klasse), Straßenmöbel und kleine Objekte über props.damage. Unzerstörbare und nirgends
## angemeldete (Dampfgully, Objekt ohne Klasse) verschwinden still – gelten danach aber als zerstört, damit
## "OBJECT DESTROYED" feuert. Ein verstecktes Objekt verschwindet ohne Bild.
func destroy(id: String) -> void:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty():
		return
	_poll(e)
	if bool(e["destroyed"]):
		return
	if _moves.has(id):
		_end_move(id, false)   # bleibt stehen, wo es gerade ist – dort bricht es zusammen
	if not bool(e["shown"]) or not _node_ok(e):
		_mark_destroyed(e)
		return
	var frame := _frame(e)
	var half: Vector3 = e["half"]
	var top := frame.origin + Vector3.UP * half.y
	if not bool(e["indestructible"]):
		var s = e["struct"]
		if s != null and _destruction != null:
			var amount := maxf(float(s.max_health), 1.0) + DESTROY_EXTRA
			_destruction.damage_structure(s, amount, top, Vector3.DOWN, Vector3.UP, false)
			_poll(e)
			if bool(e["destroyed"]):
				return
		var prop = e["prop"]
		if prop != null and _props != null:
			_props.damage(prop, maxf(float(prop.health), 1.0) + DESTROY_EXTRA, frame.origin, Vector3.DOWN, false, false)
			_poll(e)
			if bool(e["destroyed"]):
				return
	# Rückfall: still verschwinden
	_hide(e)
	_mark_destroyed(e)


# ==============================================================================
#  BEWEGEN
# ==============================================================================

## MOVE OBJECT: Fahrt um offset (Weltmeter) und turn_deg (Grad um Y) relativ zur GESETZTEN Lage, in seconds Sekunden,
## ease "smooth" oder "linear"; back = zurück in die gesetzte Lage. Eine neue Fahrt beginnt, wo die alte gerade ist.
## Rückgabe: die Dauer (s) – 0, wenn das Objekt nicht fahren kann (fehlt, zerstört, begehbar, Straßenmöbel).
func move(id: String, offset: Vector3, turn_deg: float, seconds: float, ease: String, back: bool) -> float:
	var e: Dictionary = _index.get(id, {})
	if e.is_empty() or str(e["kind"]) != KIND_OBJECT or bool(e["walkable"]) or not _node_ok(e):
		return 0.0
	_poll(e)
	if bool(e["destroyed"]) or _breaking(e):
		return 0.0
	if _moves.has(id):
		_end_move(id, false)
	var home_pos: Vector3 = e["home_pos"]
	var home_yaw: float = e["home_yaw"]
	var duration := maxf(seconds, MOVE_MIN_TIME)
	var m := {
		"from_pos": _mover_pos(e), "to_pos": home_pos if back else home_pos + offset,
		"from_yaw": float(e["yaw_now"]), "to_yaw": home_yaw if back else home_yaw + deg_to_rad(turn_deg),
		"time": 0.0, "duration": duration, "linear": ease == "linear", "tick": MOVE_TICK, "freeze": [],
	}
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is RigidBody3D:
		# Lose Körper fahren kinematisch: Jolt schiebt, was im Weg liegt, und die Schwerkraft zieht nicht mit
		var rigid: RigidBody3D = body
		m["freeze"] = [rigid.freeze, rigid.freeze_mode]
		rigid.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		rigid.freeze = true
	if not bool(e["gi_off"]):
		# Bewegte Geometrie ließe die Globalbeleuchtung ständig neu rechnen (wie destruction._set_gi_off)
		e["gi_off"] = true
		_gi_off(e["node"])
	_moves[id] = m
	# Fährt es in den Weg (Tor schließt sich wieder), ist der Durchgang SOFORT zu – niemand plant mehr durch ein Tor,
	# das gleich steht. Den Weg frei macht erst das Ende der Fahrt (_end_move).
	if bool(e["shown"]) and not _pose_clear(e, m["to_pos"], float(m["to_yaw"])):
		_set_passage(e, false)
	set_physics_process(true)
	return duration


func _physics_process(delta: float) -> void:
	for id: String in _moves.keys():
		var e: Dictionary = _index.get(id, {})
		if e.is_empty() or not _node_ok(e) or _breaking(e):
			_end_move(id, false)   # eigener Einsturz oder Absturz übernimmt die Wurzel
			continue
		var m: Dictionary = _moves[id]
		m["time"] = float(m["time"]) + delta
		var t := clampf(float(m["time"]) / float(m["duration"]), 0.0, 1.0)
		var k := t if bool(m["linear"]) else smoothstep(0.0, 1.0, t)
		var from_pos: Vector3 = m["from_pos"]
		_apply_pose(e, from_pos.lerp(m["to_pos"], k), lerpf(float(m["from_yaw"]), float(m["to_yaw"]), k))
		if t >= 1.0:
			_end_move(id, true)
			continue
		m["tick"] = float(m["tick"]) - delta
		if float(m["tick"]) <= 0.0:
			m["tick"] = MOVE_TICK
			_wake_around(e)
			_refresh_registry(e)
	if _moves.is_empty():
		set_physics_process(false)


## Fahrt beenden. arrived = am Ziel (sonst angehalten, wo es gerade ist). Lose Körper werden wieder frei, die Register
## nachgeführt, der Durchgang nach der neuen Lage gestellt.
func _end_move(id: String, arrived: bool) -> void:
	var m: Dictionary = _moves.get(id, {})
	_moves.erase(id)
	var e: Dictionary = _index.get(id, {})
	if m.is_empty() or e.is_empty():
		return
	if arrived and _node_ok(e) and not _breaking(e):
		_apply_pose(e, m["to_pos"], float(m["to_yaw"]))
	var body: Variant = e["body"]
	var freeze: Array = m["freeze"]
	if is_instance_valid(body) and body is RigidBody3D and freeze.size() == 2:
		var rigid: RigidBody3D = body
		rigid.freeze_mode = freeze[1]
		rigid.freeze = bool(freeze[0])
		if not rigid.freeze:
			rigid.sleeping = false
			if _props != null:
				_props.claim_loose(rigid)   # das Bild folgt dem Körper, bis er wieder liegt
	if not _node_ok(e) or _breaking(e):
		return
	_refresh_registry(e)
	if bool(e["shown"]):
		_wake_around(e)
		_set_passage(e, _pose_clear(e, _mover_pos(e), float(e["yaw_now"])))


func _apply_pose(e: Dictionary, pos: Vector3, yaw: float) -> void:
	var mover := _mover(e)
	if mover == null:
		return
	mover.global_position = pos
	mover.rotation.y = yaw   # lokal: Gehweg-Region und Stadtwurzel sind ungedreht; der Maßstab der Wurzel bleibt
	e["yaw_now"] = yaw


## Hülle und Rasterzellen in destruction / props an die neue Lage (Explosionen, Flammen, Rammen treffen es dort).
func _refresh_registry(e: Dictionary) -> void:
	var s = e["struct"]
	if s != null and _destruction != null and _destruction.has_method("refresh_struct"):
		_destruction.refresh_struct(s)
	var prop = e["prop"]
	if prop != null and _props != null and _props.has_method("relocate"):
		_props.relocate(prop)


## Leichen, Ragdolls, liegende Waffen und losen Müll in und um den Quader wecken – Jolt weckt nichts, dessen Stütze
## sich bewegt oder verschwindet (destruction._release macht es ebenso). Eingefrorenes (versteckte lose Objekte) und der
## eigene Körper bleiben.
func _wake_around(e: Dictionary) -> void:
	var node := _mover(e)
	if node == null or not node.is_inside_tree():
		return
	var half: Vector3 = e["half"]
	var box := BoxShape3D.new()
	box.size = (half + Vector3.ONE * WAKE_MARGIN) * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = _frame(e)
	query.collision_mask = Config.LAYER_GORE | Config.LAYER_LOOSE
	var own: Variant = e["body"]
	var own_id := (own as Object).get_instance_id() if is_instance_valid(own) else 0
	for hit: Dictionary in node.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var rigid := hit.get("collider") as RigidBody3D
		if rigid == null or rigid.get_instance_id() == own_id or rigid.freeze:
			continue
		rigid.sleeping = false
		if _props != null:
			_props.claim_loose(rigid)   # loser Müll: das Bild folgt dem Körper (fremde Körper ignoriert props)


# ==============================================================================
#  NAVIGATION
# ==============================================================================

## Deck eines begehbaren Objekts an/aus (versteckt). Wer gerade darüber will, plant neu.
func _set_deck(e: Dictionary, on: bool) -> void:
	var deck := int(e["deck"])
	if deck < 0 or _nav == null or not _nav.has_method("set_deck_alive"):
		return
	var live_before := int(_nav.live_object_bits)
	var bit := int(_nav.set_deck_alive(deck, on))
	if bit != 0 and _destruction != null and _destruction.has_method("queue_repath"):
		_destruction.queue_repath(bit, Callable(_nav, "path_uses_deck").bind(deck))
	if (int(_nav.live_object_bits) & ~live_before) != 0:
		_queue_reopen()


## Durchgang auf/zu. Beim Schließen planen die Figuren neu, deren aktueller Weg hindurchführt; beim Öffnen die, deren
## Weg davor zu Ende war (_queue_reopen).
func _set_passage(e: Dictionary, open: bool) -> void:
	var index := int(e["passage"])
	if index < 0 or _nav == null or not _nav.has_method("set_passage_open"):
		return
	var live_before := int(_nav.live_object_bits)
	var bit := int(_nav.set_passage_open(index, open))
	if bit != 0 and _destruction != null and _destruction.has_method("queue_repath"):
		_destruction.queue_repath(bit, Callable(_nav, "path_uses_passage").bind(index))
	if (int(_nav.live_object_bits) & ~live_before) != 0:
		_queue_reopen()


## Ein Durchgang ist aufgegangen oder ein Deck wieder da. Die Figuren holen sich das neue Bit sonst erst beim nächsten
## move_to – wer davor stehen geblieben ist (Weg zu Ende am geschlossenen Tor, Ziel noch dahinter: ein Spielerbefehl,
## eine Marschkolonne am Ziel, ein Aufgeben der Sprungsuche), bekäme nie wieder einen und stünde für immer vor der
## offenen Tür. Alle Figuren in die Warteschlange; walker.reopen_path entscheidet je Figur, gedrosselt in _process.
func _queue_reopen() -> void:
	_reopen.clear()   # die ganze Liste neu: deckt auch eine halb abgearbeitete ab
	if _crowd != null:
		_reopen.append_array(_crowd.pedestrians)
	if _squad != null:
		_reopen.append_array(_squad.agents)
	if not _reopen.is_empty():
		set_process(true)


func _drain_reopen() -> void:
	var checks := 0
	var repaths := 0
	while not _reopen.is_empty() and checks < REOPEN_CHECKS and repaths < REOPEN_PER_FRAME:
		var w: Variant = _reopen.pop_back()
		checks += 1
		if not is_instance_valid(w) or not (w as Object).has_method("reopen_path"):
			continue
		if bool(w.reopen_path()):
			repaths += 1


## Ist die GESETZTE Grundfläche frei, wenn das Objekt in dieser Lage steht? Frei heißt: versunken (Oberkante höchstens
## SINK_CLEAR über dem Boden), hochgefahren (Unterkante über Kopfhöhe, Config.WALK_UNDER_CLEARANCE) oder zur Seite
## gefahren/gedreht, bis höchstens OPEN_SHARE der alten Grundfläche noch belegt sind.
func _pose_clear(e: Dictionary, pos: Vector3, yaw: float) -> bool:
	var half: Vector3 = e["half"]
	var off: Vector3 = e["center_off"]
	var box_yaw: float = e["box_yaw"]
	var turn := yaw - float(e["home_yaw"])
	var center := pos + Basis(Vector3.UP, turn) * off
	var ground: float = e["ground"]
	if center.y + half.y <= ground + SINK_CLEAR:
		return true
	if center.y - half.y >= ground + Config.WALK_UNDER_CLEARANCE:
		return true
	var home := Transform3D(Basis(Vector3.UP, box_yaw), (e["home_pos"] as Vector3) + off)
	var now_inv := Transform3D(Basis(Vector3.UP, box_yaw + turn), center).affine_inverse()
	var inside := 0
	for i in OPEN_SAMPLES:
		for j in OPEN_SAMPLES:
			var u := (float(i) + 0.5) / float(OPEN_SAMPLES) * 2.0 - 1.0
			var v := (float(j) + 0.5) / float(OPEN_SAMPLES) * 2.0 - 1.0
			var q := now_inv * (home * Vector3(u * half.x, 0.0, v * half.z))
			if absf(q.x) <= half.x and absf(q.z) <= half.z:
				inside += 1
	return float(inside) <= OPEN_SHARE * float(OPEN_SAMPLES * OPEN_SAMPLES)


## Durchgänge ZERSTÖRTER Objekte: Ein zerschossener Zaun (props.gd gibt seine Körper frei) gibt auch den Weg frei. Eine
## zerstörte Struktur nicht – sie hinterlässt Schutt, ein Wrack oder einen Rahmen mit Kollision.
func _process(delta: float) -> void:
	if not _reopen.is_empty():
		_drain_reopen()
	_watch_left -= delta
	if _watch_left > 0.0:
		return
	_watch_left = WATCH_TICK
	for i in range(_watched.size() - 1, -1, -1):
		var e: Dictionary = _index.get(_watched[i], {})
		if e.is_empty():
			_watched.remove_at(i)
			continue
		_poll(e)
		if not bool(e["destroyed"]):
			continue
		_watched.remove_at(i)
		if e["struct"] == null and bool(e["shown"]):
			_set_passage(e, true)
	if _watched.is_empty() and _reopen.is_empty():
		set_process(false)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Zustand aus den Registern ablesen (siehe Kopf). Zerstört bleibt zerstört.
func _poll(e: Dictionary) -> void:
	if bool(e["destroyed"]):
		return
	var s = e["struct"]
	if s != null:
		if bool(s.destroyed) or bool(s.collapsing) or bool(s.sinking):
			_mark_destroyed(e)
			return
		var max_health := float(s.max_health)
		if max_health > 0.0:
			e["ratio"] = maxf(float(e["ratio"]), clampf(1.0 - float(s.health) / max_health, 0.0, 1.0))
	var prop = e["prop"]
	if prop != null:
		if bool(prop.destroyed):
			_mark_destroyed(e)
			return
		var health0 := float(e["health0"])
		if health0 > 0.0:
			e["ratio"] = maxf(float(e["ratio"]), clampf(1.0 - float(prop.health) / health0, 0.0, 1.0))
	if bool(e["shown"]) and not _node_ok(e):
		_mark_destroyed(e)   # ohne uns verschwunden (mit einem Haus eingestürzt, abgeräumt)


func _mark_destroyed(e: Dictionary) -> void:
	e["destroyed"] = true
	e["ratio"] = 1.0
	if _node_ok(e):
		e["last_center"] = _frame(e).origin


## Bricht das Objekt gerade zusammen (oder ist es schon)? Dann gehört seine Wurzel destruction bzw. props.
static func _breaking(e: Dictionary) -> bool:
	var s = e["struct"]
	if s != null and (bool(s.collapsing) or bool(s.sinking) or bool(s.destroyed)):
		return true
	var prop = e["prop"]
	return prop != null and bool(prop.destroyed)


## Gibt es die Wurzel noch? (Ein loser Original-Körper IST die Wurzel; Editor-Müll behält sein Feld auch ohne Körper –
## dessen Zerstörung meldet der Prop.)
static func _node_ok(e: Dictionary) -> bool:
	var node: Variant = e["node"]
	return is_instance_valid(node) and node is Node3D and not (node as Node).is_queued_for_deletion()


## Was bewegt wird und woran Lage und Drehung hängen: der lose Körper oder die Wurzel.
static func _mover(e: Dictionary) -> Node3D:
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is RigidBody3D:
		return body
	var node: Variant = e["node"]
	if is_instance_valid(node) and node is Node3D:
		return node
	return null


static func _mover_pos(e: Dictionary) -> Vector3:
	var mover := _mover(e)
	return mover.global_position if mover != null else (e["home_pos"] as Vector3)


## Bezugspunkt des Quaders: Körpermitte (lose), Instanzursprung (Editor-Müll im Feld), sonst Ursprung der Wurzel.
static func _origin(e: Dictionary) -> Vector3:
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is RigidBody3D:
		return (body as Node3D).global_position
	var node: Variant = e["node"]
	if not is_instance_valid(node) or not (node is Node3D):
		return e.get("home_pos", Vector3.ZERO)
	if node is MultiMeshInstance3D:
		var field: MultiMeshInstance3D = node
		if field.multimesh != null and field.multimesh.instance_count > 0:
			return field.global_transform * field.multimesh.get_instance_transform(0).origin
	return (node as Node3D).global_position


static func _yaw(e: Dictionary) -> float:
	var body: Variant = e["body"]
	if is_instance_valid(body) and body is RigidBody3D:
		return (body as Node3D).global_basis.orthonormalized().get_euler().y
	var node: Variant = e["node"]
	if not is_instance_valid(node) or not (node is Node3D):
		return float(e.get("home_yaw", 0.0))
	if node is MultiMeshInstance3D:
		var field: MultiMeshInstance3D = node
		if field.multimesh != null and field.multimesh.instance_count > 0:
			var xform := field.global_transform * field.multimesh.get_instance_transform(0)
			return xform.basis.orthonormalized().get_euler().y
	return (node as Node3D).rotation.y


## Rahmen des Quaders jetzt: Mitte und Drehung (die Drehung seit dem Setzen dreht den Versatz zur Mitte mit).
static func _frame(e: Dictionary) -> Transform3D:
	var turn := _yaw(e) - float(e["home_yaw"])
	var center := _origin(e) + Basis(Vector3.UP, turn) * (e["center_off"] as Vector3)
	return Transform3D(Basis(Vector3.UP, float(e["box_yaw"]) + turn), center)


static func _gi_off(node: Variant) -> void:
	if not is_instance_valid(node) or not (node is Node):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in (node as Node).get_children():
		_gi_off(child)
