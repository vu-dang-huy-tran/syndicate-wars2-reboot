extends "res://scripts/characters/life_groups.gd"
## street_scenes.gd – STRASSENSZENEN AN HANDGESETZTEN ORTEN (Nutzer 2026-10-28: „die Stadt insgesamt ist mir nicht lebendig genug“ →
## Top 3: Dichte, Atmosphäre, kleine Szenen). Jede Karte nennt ihre Szenen in world.scenes [{kind, pos [x, z], yaw (Grad)}];
## yaw dreht die Szene: vorn = zur Straße bzw. zum Publikum. ARTEN:
##   fire_barrel  Feuerfass (Flammen, flackerndes Licht, Knistern), 3–4 Leute im Kreis drumherum, reden, wärmen sich
##   boombox      Kofferradio am Boden (Beat), 3–5 Leute im Kreis
##   preacher     Straßenprediger auf der Kiste mit Schild, redet ohne Pause, 2–5 Zuhörer im Halbkreis vor ihm, ab und zu lacht einer
##   food_stall   Nudelstand mit Leuchtschild: Koch hinter dem Tresen, Schlange davor; wer bedient ist, isst daneben (BreakPoses
##                "lunch", Schale in der Hand) und geht; Neue stellen sich an
##   argument     Streit: zwei stehen sich gegenüber und reden abwechselnd schnell aufeinander ein, 0–2 Schaulustige
## Die REQUISITEN stehen immer (beim Laden gebaut, ohne Kollision, Licht nur nahe der Kamera). Die LEUTE sind Passanten der Stadt:
## Ist der Ort im Bild, bindet die Szene freie Bürger aus der Nähe (CityLife.claim „scenes“) – sie laufen hin. Alles Weitere
## (Laufen, Ankommen, Auflösen bei Panik, Gefecht, Treffer, Polizeikontrolle, aus dem Bild) erbt sie von LifeGroups; hier stehen nur
## Plätze, Blickrichtungen und das, was jede Art tut. Nach dem Ende (Dauer DURATION) bildet sich die Szene nach COOLDOWN neu.

const SceneProps = preload("res://scripts/world/street_scene_props.gd")

const SCENE_OWNER := "scenes"
const SCENE_RANGE := 75.0           # Pivot höchstens so weit weg
const SCENE_RECRUIT := 45.0
const SCENE_FORM_EVERY := 1.0
const FAR_GRACE := 20.0             # wer von weiter her kommt, hat so viel länger Zeit (LifeGroups.JOIN_TIMEOUT 20 s)
const PREFILL := 14.0               # Szene bildet sich schon, wenn ihre Mitte so weit außerhalb des Bilds liegt
const COOLDOWN := Vector2(6.0, 16.0)
const DURATION := {"fire_barrel": Vector2(120.0, 240.0), "boombox": Vector2(90.0, 180.0), "preacher": Vector2(120.0, 240.0),
	"food_stall": Vector2(200.0, 360.0), "argument": Vector2(25.0, 45.0)}
const SIZE := {"fire_barrel": Vector2i(3, 4), "boombox": Vector2i(3, 5), "preacher": Vector2i(3, 5), "food_stall": Vector2i(3, 4),
	"argument": Vector2i(2, 4)}
const KINDS := ["fire_barrel", "boombox", "preacher", "food_stall", "argument"]
const SERVE_TIME := Vector2(6.0, 11.0)
const EAT_TIME := Vector2(25.0, 50.0)
const QUEUE_MAX := 3
const ARGUE_EVERY := Vector2(0.9, 2.0)

class Scene:
	var index := 0
	var kind := ""
	var center := Vector3.ZERO
	var fwd := Vector3.FORWARD
	var right := Vector3.RIGHT
	var group = null                # Group, solange sie läuft
	var next := 0.0
	var props: Node3D = null

var _scenes: Array[Scene] = []
var _role := {}                     # Mitglieds-id -> "lead" | "crowd" | "queue" | "eat" | "vendor" | "rival" | "watch"
var _due := {}                      # Mitglieds-id -> Zeitpunkt (bedient bzw. fertig gegessen)
var _scene_of := {}                 # Gruppen-id -> Scene
var _props: SceneProps = null
var _snapped := false


## Einmal, sobald das Gehweg-Netz steht: Mitten (und Requisiten) auf die Gehweghöhe einrasten, Fehlplatzierte melden.
## Beim Laden steht das Netz noch nicht – setup_scenes nimmt dort die Geländehöhe.
func _snap_all() -> bool:
	var map := _props.get_world_3d().navigation_map
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	_snapped = true
	var bad := 0
	for sc: Scene in _scenes:
		var q := _props.ground_strict(sc.center)
		if q.is_finite():
			sc.center = q
			sc.props.position = q
		else:
			bad += 1
			push_warning("Straßenszene %s bei (%.1f, %.1f) liegt nicht auf dem Gehweg-Netz" % [sc.kind, sc.center.x, sc.center.z])
	print("Straßenszenen eingerastet: %d von %d auf dem Gehweg" % [_scenes.size() - bad, _scenes.size()])
	return true


func _init() -> void:
	name = "StreetScenes"
	form_enabled = false            # LifeGroups bildet selbst nichts; nur unsere festen Orte


## Szenen aus world.scenes anlegen und ihre Requisiten bauen. main ruft das nach dem Stadtbau.
func setup_scenes(main: Node, list: Array, materials) -> int:
	setup(main)
	_props = SceneProps.new()
	_props.name = "StreetSceneProps"
	main.add_child(_props)
	_props.setup(main, materials)
	for v: Variant in list:
		if not (v is Dictionary):
			continue
		var d: Dictionary = v
		var kind := str(d.get("kind", ""))
		var pos: Variant = d.get("pos")
		if not KINDS.has(kind) or not (pos is Array) or (pos as Array).size() < 2:
			push_warning("Straßenszene übersprungen: %s" % [d])
			continue
		var sc := Scene.new()
		sc.index = _scenes.size()
		sc.kind = kind
		var x := float((pos as Array)[0])
		var z := float((pos as Array)[(pos as Array).size() - 1])
		sc.center = _props.ground(Vector3(x, 0.0, z))
		var yaw := deg_to_rad(float(d.get("yaw", 0.0)))
		sc.fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
		sc.right = Vector3(-sc.fwd.z, 0.0, sc.fwd.x)
		sc.next = _rng.randf_range(0.5, 3.0)
		sc.props = _props.build(kind, sc.center, yaw, sc.index)
		_scenes.append(sc)
	return _scenes.size()


func scene_count() -> int:
	return _scenes.size()


# ==============================================================================
#  TAKT
# ==============================================================================

func _tick(dt: float) -> void:
	if not _ensure():
		return
	_dt = maxf(dt, 0.001)
	_time += dt
	if not _snapped and not _snap_all():
		return
	_moves_left = 2
	_pivot = _pivot_pos()
	for g: Group in _groups.duplicate():
		var sc: Scene = _scene_of.get(g.id)
		if sc != null:
			chat_time = DURATION[sc.kind]
		_step(g)
	if _time < _form_at or not _pivot.is_finite():
		return
	_form_at = _time + SCENE_FORM_EVERY
	for sc: Scene in _scenes:
		if sc.group != null or _time < sc.next:
			continue
		# schon kurz VOR dem Bildrand (PREFILL): dann sitzen die Leute schon da, wenn die Szene ins Bild kommt
		if _flat(sc.center, _pivot) > SCENE_RANGE or not _in_view(sc.center, PREFILL):
			continue
		if not _form_scene(sc):
			sc.next = _time + 4.0
		return   # höchstens eine neue je Takt (Wegsuch-Eimer)


func _form_scene(sc: Scene) -> bool:
	var size: Vector2i = SIZE[sc.kind]
	var layout := _layout(sc, _rng.randi_range(size.x, size.y))
	var g := Group.new()
	g.id = _next_id
	g.kind = sc.kind
	g.center = sc.center
	g.born = _time
	g.state = G_FORM
	g.axis_u = sc.right
	g.axis_v = sc.fwd
	g.radius = 1.05 if sc.kind == "fire_barrel" else 1.4
	g.ra = g.radius
	g.rb = g.radius
	# Besetzen: Plätze außerhalb des Bilds holt CityLife direkt dort aus dem Vorrat „drinnen“ (unstash_at) – die Szene steht,
	# wenn sie ins Bild kommt. Sichtbare Plätze bekommen freie Passanten aus der Nähe (die laufen hin), Hauptrollen zuerst.
	var picks: Array[Node3D] = _free_near(sc.center, SCENE_RECRUIT, layout.size() + 4)
	var filled: Array = []      # [Node3D, slot, role]
	for entry: Array in layout:
		var slot: Vector3 = entry[0]
		var p: Node3D = null
		if not _in_view(slot, 1.5):
			p = _emerge(slot, sc.center)
		if p == null:
			var best := -1
			for i in picks.size():
				if best < 0 or _flat(picks[i].global_position, slot) < _flat(picks[best].global_position, slot):
					best = i
			while best >= 0 and p == null:
				var cand: Node3D = picks.pop_at(best)
				if _claim(cand):
					p = cand
				best = 0 if not picks.is_empty() else -1
		var far := false
		if p == null:
			# Niemand frei in der Nähe: knapp außerhalb des Bilds herausholen, er läuft herein
			var hidden := _hidden_spot(sc)
			if hidden.is_finite():
				p = _emerge(hidden, sc.center)
				far = p != null
		if p != null:
			filled.append([p, slot, entry[1], far])
	var leads := 0
	for f: Array in filled:
		if ["lead", "vendor", "rival"].has(str(f[2])):
			leads += 1
	var need_leads := {"preacher": 1, "food_stall": 1, "argument": 2}
	if filled.size() < 2 or leads < int(need_leads.get(sc.kind, 0)):
		for f: Array in filled:
			_let_go(f[0], "")
		return false
	_next_id += 1
	for f: Array in filled:
		_add_role(g, f[0], f[1], f[2])
		if bool(f[3]):
			g.members[g.members.size() - 1].joined = _time + FAR_GRACE   # langer Weg: später als „zu spät“ werten
	_groups.append(g)
	_scene_of[g.id] = sc
	sc.group = g
	stats["formed"] = int(stats["formed"]) + 1
	return true


## Plätze und Rollen einer Szene mit n Leuten, Hauptrollen zuerst: [[Platz, Rolle], …]
func _layout(sc: Scene, n: int) -> Array:
	var out: Array = []
	match sc.kind:
		"fire_barrel", "boombox":
			var r := 1.05 if sc.kind == "fire_barrel" else 1.4
			var base := _rng.randf() * TAU
			for i in n:
				var ang := base + TAU * float(i) / float(n) + _rng.randf_range(-0.2, 0.2)
				out.append([sc.center + sc.right * cos(ang) * r + sc.fwd * sin(ang) * r, "crowd"])
		"preacher":
			out.append([sc.center - sc.fwd * 0.25, "lead"])
			for i in n - 1:
				out.append([_arc_slot(sc, i, n - 1), "crowd"])
		"food_stall":
			out.append([sc.center - sc.fwd * 0.5, "vendor"])
			for i in mini(n - 1, QUEUE_MAX):
				out.append([_queue_slot(sc, i), "queue"])
		"argument":
			out.append([sc.center - sc.right * 0.6, "rival"])
			out.append([sc.center + sc.right * 0.6, "rival"])
			for i in n - 2:
				out.append([sc.center + sc.fwd * 2.6 + sc.right * (1.3 if i == 0 else -1.4), "watch"])
	return out


## Gehwegpunkt nahe der Szene, der gerade NICHT im Bild ist (längs des Gehwegs zuerst) – INF, wenn alles sichtbar ist.
func _hidden_spot(sc: Scene) -> Vector3:
	for d: float in [14.0, 20.0, 27.0, 34.0]:
		for dir: Vector3 in [sc.right, -sc.right, -sc.fwd, sc.fwd]:
			var p := _props.ground_strict(sc.center + dir * d)
			if p.is_finite() and not _in_view(p, 2.0):
				return p
	return Vector3.INF


## Einen Bürger aus dem Vorrat „drinnen“ genau an slot hinstellen und binden (null = niemand da oder nicht bindbar).
func _emerge(slot: Vector3, look_at_pos: Vector3) -> Node3D:
	if _city == null or not is_instance_valid(_city) or not _city.has_method("unstash_at"):
		return null
	var face := look_at_pos - slot
	face.y = 0.0
	var p: Variant = _city.call("unstash_at", slot, face.normalized() if face.length() > 0.05 else Vector3.FORWARD, "")
	if not (p is Node3D) or not is_instance_valid(p):
		return null
	if not _claim(p as Node3D):
		_city.call("release", p, "")
		return null
	stats["emerged"] = int(stats.get("emerged", 0)) + 1
	return p as Node3D


func _add_role(g: Group, p: Node3D, slot: Vector3, role: String) -> void:
	_add_member(g, p, slot)
	_role[p.get_instance_id()] = role


## Zuhörer im Halbkreis vor dem Prediger (Radius 3,2 m, ±60°)
func _arc_slot(sc: Scene, i: int, n: int) -> Vector3:
	var k := 0.5 if n <= 1 else float(i) / float(n - 1)
	var a := lerpf(-1.05, 1.05, k) + _rng.randf_range(-0.12, 0.12)
	var r := 3.2 + _rng.randf_range(-0.3, 0.4)
	return sc.center + (sc.fwd * cos(a) + sc.right * sin(a)) * r


func _queue_slot(sc: Scene, i: int) -> Vector3:
	return sc.center + sc.fwd * (1.25 + 0.85 * float(i)) + sc.right * (0.12 * float(i % 2))


func _eat_slot(sc: Scene, g: Group) -> Vector3:
	var spots := [sc.center + sc.right * 2.3 + sc.fwd * 0.6, sc.center - sc.right * 2.3 + sc.fwd * 0.6,
		sc.center + sc.right * 2.6 + sc.fwd * 1.7, sc.center - sc.right * 2.6 + sc.fwd * 1.7]
	for s: Vector3 in spots:
		var taken := false
		for m: Member in g.members:
			if _role.get(m.id, "") == "eat" and _flat(m.slot, s) < 0.5:
				taken = true
				break
		if not taken:
			return s
	return sc.center + sc.right * _rng.randf_range(-3.0, 3.0) + sc.fwd * 2.4


# ==============================================================================
#  WAS JEDE ART TUT (läuft am Ende jedes _step)
# ==============================================================================

func _talk(g: Group, here: Array[Member]) -> void:
	var sc: Scene = _scene_of.get(g.id)
	if sc == null:
		super._talk(g, here)
		return
	match sc.kind:
		"fire_barrel", "boombox":
			super._talk(g, here)
		"preacher":
			_talk_preacher(g, here)
		"food_stall":
			_talk_stall(sc, g, here)
		"argument":
			_talk_argument(g, here)


func _talk_preacher(g: Group, here: Array[Member]) -> void:
	var lead: Member = _first(g, "lead")
	if lead == null:
		if g.state == G_CHAT:
			_end(g)   # ohne Prediger kein Publikum
		return
	if lead.state == M_HERE and BreakPoses.active(lead.p) != "chat_talk":
		BreakPoses.start(lead.p, "chat_talk", {})
	g.speaker = lead
	var head := _head(lead.p)
	for m: Member in here:
		if m == lead:
			_put(m.p, "look_point", g.center + _scene_of[g.id].fwd * 4.0 + Vector3.UP * HEAD_HEIGHT)
		else:
			_put(m.p, "look_point", head)
			if _rng.randf() < 0.02 and BreakPoses.active(m.p) == "":
				BreakPoses.start(m.p, "laugh", {})
				stats["laughs"] = int(stats["laughs"]) + 1


func _talk_argument(g: Group, here: Array[Member]) -> void:
	var rivals: Array[Member] = []
	for m: Member in here:
		if _role.get(m.id, "") == "rival":
			rivals.append(m)
	if rivals.size() < 2:
		if g.state == G_CHAT:
			_end(g)
		return
	if g.speaker == null or not rivals.has(g.speaker) or _time >= g.speaker_until:
		var next: Member = rivals[1] if g.speaker == rivals[0] else rivals[0]
		if g.speaker != null and is_instance_valid(g.speaker.p) and BreakPoses.active(g.speaker.p) == "chat_talk":
			BreakPoses.stop(g.speaker.p)
		BreakPoses.start(next.p, "chat_talk", {})
		g.speaker = next
		g.speaker_until = _time + _rng.randf_range(ARGUE_EVERY.x, ARGUE_EVERY.y)
		var head := _head(next.p)
		for m: Member in here:
			if m != next:
				_put(m.p, "look_point", head)
		var other: Member = rivals[0] if next == rivals[1] else rivals[1]
		_put(next.p, "look_point", _head(other.p))


## Nudelstand: Koch bedient den Ersten der Schlange (SERVE_TIME), der geht mit der Schale zur Seite und isst (EAT_TIME);
## die Schlange rückt auf. Neue Kunden über _try_join.
func _talk_stall(sc: Scene, g: Group, here: Array[Member]) -> void:
	var vendor: Member = _first(g, "vendor")
	if vendor == null:
		if g.state == G_CHAT:
			_end(g)
		return
	var queue: Array[Member] = []
	for m: Member in g.members:
		if _role.get(m.id, "") == "queue":
			queue.append(m)
	queue.sort_custom(func(a: Member, b: Member) -> bool: return _flat(a.slot, sc.center) < _flat(b.slot, sc.center))
	var front: Member = queue[0] if not queue.is_empty() else null
	var serving := vendor.state == M_HERE and front != null and front.state == M_HERE
	if serving:
		if not _due.has(front.id):
			_due[front.id] = _time + _rng.randf_range(SERVE_TIME.x, SERVE_TIME.y)
			BreakPoses.start(vendor.p, "chat_talk", {})
			_put(vendor.p, "look_point", _head(front.p))
			_put(front.p, "look_point", _head(vendor.p))
		elif _time >= float(_due[front.id]):
			# Bedient: Schale holen, zur Seite, essen; die Schlange rückt nach
			_due.erase(front.id)
			_role[front.id] = "eat"
			_due[front.id] = -1.0
			front.slot = _eat_slot(sc, g)
			front.state = M_WAIT
			front.moves = 0
			_put(front.p, "resting", false)
			if BreakPoses.active(vendor.p) == "chat_talk":
				BreakPoses.stop(vendor.p)
			for i in range(1, queue.size()):
				queue[i].slot = _queue_slot(sc, i - 1)
				if queue[i].state == M_HERE:
					queue[i].state = M_WAIT
					_put(queue[i].p, "resting", false)
	elif vendor.state == M_HERE and BreakPoses.active(vendor.p) == "chat_talk":
		BreakPoses.stop(vendor.p)
	# Essende: Schale in der Hand, nach EAT_TIME fertig
	for m: Member in g.members.duplicate():
		if _role.get(m.id, "") != "eat" or m.state != M_HERE:
			continue
		var due := float(_due.get(m.id, -1.0))
		if due < 0.0:
			_due[m.id] = _time + _rng.randf_range(EAT_TIME.x, EAT_TIME.y)
			BreakPoses.start(m.p, "lunch", {"pos": m.slot, "facing": (sc.center - m.slot).normalized()})
		elif _time >= due:
			_due.erase(m.id)
			_drop(g, m, true)


func _first(g: Group, role: String) -> Member:
	for m: Member in g.members:
		if _role.get(m.id, "") == role:
			return m
	return null


# ==============================================================================
#  ÜBERSCHRIEBENE TEILE VON LIFEGROUPS
# ==============================================================================

## Blickziel je Rolle (die Pose dreht den Rest)
func _face_goal(g: Group, m: Member) -> Vector3:
	var sc: Scene = _scene_of.get(g.id)
	if sc == null:
		return super._face_goal(g, m)
	match str(_role.get(m.id, "")):
		"lead", "vendor":
			return g.center + sc.fwd * 5.0
		"queue":
			return g.center
		"eat":
			return g.center
		"rival":
			for o: Member in g.members:
				if o != m and _role.get(o.id, "") == "rival":
					return o.p.global_position
			return g.center
		"watch":
			return g.center
		_:
			if sc.kind == "preacher":
				var lead := _first(g, "lead")
				return lead.p.global_position if lead != null else g.center
			return super._face_goal(g, m)


## Wer dazukommt: Ring-Arten wie LifeGroups (größte Lücke), Prediger ins Publikum, Nudelstand in die Schlange, Streit als Schaulustiger.
func _try_join(g: Group) -> void:
	var sc: Scene = _scene_of.get(g.id)
	if sc == null or sc.kind == "fire_barrel" or sc.kind == "boombox":
		super._try_join(g)
		return
	if _time < g.join_at:
		return
	g.join_at = _time + JOIN_EVERY
	var chance := {"preacher": 0.35, "food_stall": 0.5, "argument": 0.25}
	if _rng.randf() >= float(chance.get(sc.kind, 0.2)) or _walkers(g) > 1:
		return
	var role := ""
	var slot := Vector3.ZERO
	match sc.kind:
		"preacher":
			if g.members.size() >= 7:
				return
			role = "crowd"
			slot = _arc_slot(sc, _rng.randi_range(0, 4), 5)
		"food_stall":
			var n := 0
			for m: Member in g.members:
				if _role.get(m.id, "") == "queue":
					n += 1
			if n >= QUEUE_MAX:
				return
			role = "queue"
			slot = _queue_slot(sc, n)
		"argument":
			var w := 0
			for m: Member in g.members:
				if _role.get(m.id, "") == "watch":
					w += 1
			if w >= 3:
				return
			role = "watch"
			slot = sc.center + sc.fwd * 2.6 + sc.right * _rng.randf_range(-2.0, 2.0)
	for p: Node3D in _free_near(g.center, 18.0, 2):
		if _claim(p):
			_add_role(g, p, slot, role)
			stats["joined"] = int(stats["joined"]) + 1
			return
	var hidden := _hidden_spot(sc)
	if hidden.is_finite():
		var q := _emerge(hidden, sc.center)
		if q != null:
			_add_role(g, q, slot, role)
			g.members[g.members.size() - 1].joined = _time + FAR_GRACE
			stats["joined"] = int(stats["joined"]) + 1


func _dissolve(g: Group) -> void:
	super._dissolve(g)
	var sc: Scene = _scene_of.get(g.id)
	_scene_of.erase(g.id)
	if sc != null and sc.group == g:
		sc.group = null
		sc.next = _time + _rng.randf_range(COOLDOWN.x, COOLDOWN.y)


## Wie LifeGroups – dazu Essen und Rolle weg
func _clear_marks(p: Node3D, hold: bool) -> void:
	var act := BreakPoses.active(p)
	if act == "lunch":
		BreakPoses.stop(p)
	_role.erase(p.get_instance_id())
	_due.erase(p.get_instance_id())
	super._clear_marks(p, hold)


func _claim(p: Node3D) -> bool:
	if _city != null and is_instance_valid(_city):
		return _free_light(p) and _free(p, true) and bool(_city.call("claim", p, SCENE_OWNER))
	if not _free(p):
		return false
	p.set_meta(BUSY_META, SCENE_OWNER)
	return true
