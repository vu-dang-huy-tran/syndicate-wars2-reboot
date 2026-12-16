extends Node
## razor_wires.gd – RAZOR WIRE zum Hinterherziehen (Neubau 2026-10-07: „mit Rechtsklick geht der Agent zu der Position und zieht das
## Wire hinter sich her. Jeder, der nun drüber läuft, wird langsamer und wird verletzt. Das Wire verbraucht sich da an der Stelle“).
## Vorher: Rechtsklick spannte sofort eine Gerade zwischen Agent und Zeiger (combat._lay_wire). Das gilt weiter für den Trigger Wire
## und für NPCs, die einen Razor Wire tragen (Polizei). Nachwunsch: „von seiner jetzigen Position bis zur Mausposition soll er schon die
## Wire legen“ – der Draht liegt auf der GERADEN Start -> Zeiger und rollt sich mit dem Agenten aus, nicht auf seinem Umweg.
## ABLAUF: Rechtsklick -> order(): Der Agent geht zum Bodenpunkt unter der Maus (Navigation, wie beim Ablegen einer Ladung) und rollt den
## Draht auf der Linie Start -> Zeiger ab: alle STEP Meter, so weit er vorangekommen ist, entsteht ein Stück (über Hänge folgt es dem
## Boden); zwischen Hand und letztem Punkt hängt der Draht gespannt am Agenten. Angekommen (oder Linksklick, Vorrat leer, Waffenwechsel,
## Tod) wird der Draht an Ort und Stelle festgesetzt – was bis dahin liegt, bleibt liegen. Munition und Fahndungsmeldung zählen,
## sobald der Draht anliegt (erster Meter), nicht erst am Ziel.
## WIRKUNG: Wer näher als WIDTH an einem Stück steht (Figuren, Wagen am Boden), wird auf SLOW des Tempos gebremst und alle TICK Sekunden
## verletzt (stats "damage"). Jede Verletzung nutzt das berührte Stück ab (stats "durability", 10 Verletzungen); ist es verbraucht, springt es auseinander –
## der Draht lichtet sich genau dort, wo Leute durchgelaufen sind. Wer ihn legt, ist für ihn unsichtbar, solange er zieht und kurz danach.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WIRE_SHADER := preload("res://shaders/razor_wire.gdshader")

const STEP := 0.7              # Abstand der Stützpunkte (m): so lang ist ein Stück
const ARRIVE := 0.35           # so nah am Ziel gilt der Agent als angekommen: Er steht am ENDE des Drahts, nicht mitten darin
const ARRIVE_STUCK := 4.5      # näher lässt ihn die Navigation nicht heran (wie combat.LAY_ARRIVE_STUCK): auch dann endet der Gang
const TIMEOUT := 45.0          # kommt er so lange nicht an, endet der Gang (der Draht bleibt, wo er liegt)
const PULL_SLOW := 0.4         # Tempofaktor des Agenten beim Ziehen (Nutzer: „der Agent geht dabei viel langsamer“): Draht abrollen ist Schwerarbeit
const REPATH := 0.6            # Laufziel nachsetzen (wie combat.LAY_REPATH)
const WIDTH := 0.55            # Abstand von der Mitte des Drahts, bis zu dem er greift
const TICK := 0.6              # so oft verletzt der Draht dieselbe Figur
const SLOW := 0.35             # Tempofaktor am Draht
const SLOW_HOLD := 0.6         # so lange wirkt die Bremse nach dem letzten Kontakt
const SCAN := 0.1              # Prüftakt der Kontakte (s)
const LIFE := 150.0            # Standzeit eines Drahts (s)
const COLOR := Color(0.85, 0.92, 1.0)

var _combat
var _orders := {}                      # Agent -> Gang
var _wires: Array[Dictionary] = []
var _slowed := {}                      # Figur oder Wagen -> Zeit (s), bis die Bremse endet
var _unit: ArrayMesh
var _material: ShaderMaterial
var _scan := 0.0
var _clock := 0.0


func setup(combat) -> void:
	_combat = combat


func has_order(agent) -> bool:
	return _orders.has(agent)


func target_of(agent) -> Vector3:
	return _orders[agent]["target"]


## Rechtsklick eines Agenten mit Razor Wire: Gang zum Bodenpunkt unter der Maus (höchstens stats["range"] vom Agenten entfernt).
func order(gun, stats: Dictionary, aim: Vector3) -> void:
	var agent = gun.agent
	finish(agent, false)   # ein vorheriger Draht bleibt dort liegen, wo er endet
	var from: Vector3 = _combat._ground_at(agent.global_position)
	var flat := Vector3(aim.x - from.x, 0.0, aim.z - from.z)
	var reach := float(stats.get("range", 20.0))
	if flat.length() > reach:
		flat = flat.normalized() * reach
	if flat.length() < 1.5:
		flat = -agent.global_transform.basis.z * 4.0   # nichts Brauchbares gezeigt: vier Meter geradeaus
	# Der Draht liegt auf der GERADEN von hier bis zum Mauspunkt (nicht auf dem Weg des Agenten); steht ein Gebäude auf der Linie,
	# endet er davor
	var dir := flat.normalized()
	var space: PhysicsDirectSpaceState3D = _combat.get_world_3d().direct_space_state
	var ray_from := from + Vector3.UP * 0.35
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_from + flat, Config.LAYER_BUILDINGS))
	if not wall.is_empty():
		flat = flat.normalized() * maxf(ray_from.distance_to(wall["position"]) - 0.4, 0.0)
	var target: Vector3 = _combat._ground_at(from + flat, from.y)
	_orders[agent] = {"gun": gun, "stats": stats, "target": target, "weapon": agent.weapon_name, "time": 0.0, "repath": 0.0,
		"wire": null, "last": from, "length": 0.0, "start": from, "dir": dir, "total": flat.length(), "laid": 0.0}
	# Rückmeldung nur an den lokalen Spieler (Multiplayer Stufe 0, 2026-11-17: combat.owned_locally); Multiplayer Stufe 3 (2026-11-18):
	# der Agent eines Mitspielers bekommt sie beim Host als TOAST ohne Text (notoriety_banner.post_for)
	if _combat._sfx != null and Vector2(target.x - from.x, target.z - from.z).length() > ARRIVE:
		if _combat.owned_locally(agent):
			_combat._sfx.play(Config.SFX_GO_THERE)   # dieselbe Rückmeldung wie beim Gang zum Ablegen
		elif _combat.banner != null and _combat.banner.has_method("post_for"):
			_combat.banner.post_for(agent, "", Color.WHITE, 0.0, Config.SFX_GO_THERE)


## Linksklick (combat.cancel_lay_for): Der Draht endet dort, wo der Agent gerade steht. agents (Multiplayer Stufe 0, 2026-11-17): die
## Agenten des Befehls – nicht die Auswahl.
func cancel_for(agents: Array) -> void:
	if _combat == null or _combat._squad == null:
		return
	for agent in agents:
		if _orders.has(agent):
			finish(agent, false)


## Hülle für Altaufrufer: die Auswahl des lokalen Trupps
func cancel_for_selection() -> void:
	if _combat == null or _combat._squad == null:
		return
	cancel_for(_combat._squad.selected_agents())


## Gang beenden: der Draht wird festgesetzt (Pfosten am Ende), die Hand lässt ihn los. stop = der Agent bleibt stehen (angekommen).
func finish(agent, stop: bool) -> void:
	if not _orders.has(agent):
		return
	var o: Dictionary = _orders[agent]
	_orders.erase(agent)
	# slow_base, nicht slow: In einer Zeitblase (time_bubbles.gd) ist slow das Produkt mit time_warp und nie genau PULL_SLOW
	if is_instance_valid(agent) and is_equal_approx(float(agent.slow_base), PULL_SLOW):
		agent.slow = 1.0   # wieder volles Tempo
	var wire = o["wire"]
	if wire == null:
		return
	if is_instance_valid(wire["live"]):
		wire["live"].queue_free()
	wire["live"] = null
	if wire["segs"].is_empty():
		_remove(wire)
		return
	_post(wire, o["last"])
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_DONE (Ziehen vorbei, Pfosten am Ende)
		net_bus.call("wire_done", int(wire.get("net_id", 0)), o["last"])
	if is_instance_valid(agent):
		if stop:
			agent.move_to(agent.global_position)   # bleibt stehen, ohne sich hinzuknien (Nutzerwunsch)
		_combat._play(o["stats"].get("sounds", []), o["last"])


func _physics_process(delta: float) -> void:
	_clock += delta
	for agent in _orders.keys():
		if not is_instance_valid(agent):
			_orders.erase(agent)
			continue
		_run(agent, _orders[agent], delta)
	for wire in _wires.duplicate():
		wire["life"] = float(wire["life"]) - delta
		if float(wire["life"]) <= 0.0:
			_remove(wire)
	if not _wires.is_empty() or not _slowed.is_empty():
		_scan += delta
		if _scan >= SCAN:
			_scan = 0.0
			_contacts()
			_release()


func _run(agent, o: Dictionary, delta: float) -> void:
	if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.weapon_name != o["weapon"] \
			or _combat.is_psycho(agent):
		finish(agent, false)
		return
	o["time"] += delta
	agent.slow = PULL_SLOW   # jedes Bild neu: andere Systeme (Stasisfeld) schreiben slow ebenfalls
	if o["time"] > TIMEOUT:
		finish(agent, true)
		return
	var pos: Vector3 = _combat._ground_at(agent.global_position)
	var target: Vector3 = o["target"]
	var weg := Vector2(target.x - pos.x, target.z - pos.z).length()
	if o["wire"] == null:
		_begin(agent, o)
	var wire: Dictionary = o["wire"]
	var last: Vector3 = o["last"]
	# Der Draht wird auf der Geraden Start -> Ziel ausgerollt, so weit der Agent auf ihr vorangekommen ist (seine Lage auf die Linie
	# projiziert, nie zurück): Er liegt also immer bis zu ihm, auch wenn der Agent einen Bogen um ein Hindernis geht.
	# Wechselt die Ebene (Treppe, Aufzug), reißt der Draht.
	var start: Vector3 = o["start"]
	var dir: Vector3 = o["dir"]
	var total: float = o["total"]
	var along := clampf((pos.x - start.x) * dir.x + (pos.z - start.z) * dir.z, 0.0, total)
	var laid_now := 0
	while float(o["laid"]) + STEP <= along and laid_now < 4:
		laid_now += 1
		var d: float = float(o["laid"]) + STEP
		var p: Vector3 = _combat._ground_at(start + dir * d, last.y)
		if absf(p.y - last.y) > 1.5:
			finish(agent, false)
			return
		_segment(wire, last, p)
		o["length"] = float(o["length"]) + last.distance_to(p)
		o["last"] = p
		o["laid"] = d
		last = p
	if float(o["length"]) >= float(o["stats"].get("length", 24.0)):
		finish(agent, true)   # Der Vorrat der Rolle ist abgerollt
		return
	# Angekommen: letztes Stück bis zum Zielpunkt, festsetzen
	var am_ende: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished() and o["time"] > 0.5
	if weg <= ARRIVE or (am_ende and weg <= ARRIVE_STUCK) or along >= total - 0.05:
		if Vector2(target.x - last.x, target.z - last.z).length() > 0.3 and absf(target.y - last.y) < 1.5:
			_segment(wire, last, target)
			o["last"] = target
		finish(agent, true)
		return
	_drag(wire, last, agent)
	# Das Ziel immer wieder setzen (ein einmaliges move_to geht verloren, sobald etwas anderes den Agenten anfasst)
	o["repath"] -= delta
	if o["repath"] <= 0.0:
		o["repath"] = REPATH
		var nav = _combat._navigation
		agent.move_to(nav.closest_point(target) if nav != null else target)


## Erster Meter: Der Draht liegt an. Pfosten am Anfang, Munition, Alarm und Fahndungsmeldung.
func _begin(agent, o: Dictionary) -> void:
	var holder := Node3D.new()
	_combat.add_child(holder)
	var wire := {"agent": agent, "stats": o["stats"], "holder": holder, "segs": [], "live": null, "life": LIFE, "owner_clear": false,
		"hits": {}, "lo": Vector2(INF, INF), "hi": Vector2(-INF, -INF)}
	o["wire"] = wire
	_wires.append(wire)
	_post(wire, o["last"])
	var live := MeshInstance3D.new()
	live.mesh = _unit_mesh()
	live.material_override = _wire_material()
	live.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	live.top_level = true
	live.visible = false
	holder.add_child(live)
	live.set_instance_shader_parameter("phase", randf())
	wire["live"] = live
	var gun = o["gun"]
	_combat._spend_shot(gun, o["stats"])
	gun.cooldown = float(o["stats"].get("interval", 1.0))
	gun.alarm_timer = 0.5
	_combat._alarm(agent.global_position, _combat.PANIC_RADIUS)
	_combat.shots_fired.emit(agent, agent.global_position)
	_combat._play(o["stats"].get("sounds", []), agent.global_position)
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_BEGIN (Spiel-ID nur im Mehrspieler)
		net_bus.call("wire_begin", NetIds.assign_dict(wire), agent, o["last"])


## Ein Stück Draht a -> b ablegen: Bild, Schneidwirkung auf Müll dazwischen, Eintrag für die Berührungsprüfung.
func _segment(wire: Dictionary, a: Vector3, b: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _unit_mesh()
	node.material_override = _wire_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	wire["holder"].add_child(node)
	node.set_instance_shader_parameter("phase", randf())   # jedes Stück funkelt für sich
	node.global_transform = _span(a, b)
	wire["segs"].append({"a": a, "b": b, "hp": int(wire["stats"].get("durability", 10)), "node": node})
	var lo: Vector2 = wire["lo"]
	var hi: Vector2 = wire["hi"]
	for p: Vector3 in [a, b]:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	wire["lo"] = lo
	wire["hi"] = hi
	# Was zwischen den Punkten steht (Müllsack, Pflanze, Tonne), schneidet der Draht beim Ausrollen durch – wie beim alten Wire
	_combat._cut_props_along(a, b, float(wire["stats"]["damage"]), wire["agent"])
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_SEG (Stück-Nummer "n" für WIRE_CUT)
		_net_seg(wire, a, b)


## Der gespannte Teil zwischen letztem Punkt und Hand des Agenten (sein Gürtel hinter ihm).
func _drag(wire: Dictionary, last: Vector3, agent) -> void:
	var live = wire["live"]
	if not is_instance_valid(live):
		return
	var hand: Vector3 = agent.global_position + Vector3.UP * 0.3 + agent.global_transform.basis.z * 0.25
	if hand.distance_to(last) < 0.25:
		live.visible = false
		return
	live.visible = true
	live.global_transform = _span(last, hand)


## Pfosten (Erdnagel) am Anfang oder Ende des Drahts.
func _post(wire: Dictionary, at: Vector3) -> void:
	var post := MeshInstance3D.new()
	post.mesh = MeshFactory.box(Vector3(0.08, 0.5, 0.08))
	post.material_override = _combat._materials.metal
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire["holder"].add_child(post)
	post.global_position = at + Vector3.UP * 0.25


## Wer liegt gerade auf einem Stück Draht? Bremst, verletzt, nutzt das Stück ab.
func _contacts() -> void:
	if _wires.is_empty():
		return
	var now := _clock
	var friendly: bool = Config.FRIENDLY_FIRE
	var people: Array = _combat._targets(true)
	var cars: Array = _combat._traffic.cars if _combat._traffic != null else []
	for wire in _wires.duplicate():
		var owner = wire["agent"] if is_instance_valid(wire["agent"]) else null
		var lo: Vector2 = wire["lo"] - Vector2(WIDTH + 2.5, WIDTH + 2.5)
		var hi: Vector2 = wire["hi"] + Vector2(WIDTH + 2.5, WIDTH + 2.5)
		var damage := float(wire["stats"]["damage"])
		for walker in people:
			var p: Vector3 = walker.global_position
			if p.x < lo.x or p.x > hi.x or p.z < lo.y or p.z > hi.y:
				if walker == owner and wire["live"] == null:
					wire["owner_clear"] = true   # weit weg vom Draht: ab jetzt gilt er auch für den Leger
				continue
			if walker.is_down or walker.is_dead:
				continue
			# Der Leger ist für SEINEN Draht unverwundbar, bis er sich einmal ganz davon entfernt hat – er endet ja am Drahtende und
			# steht dort am Anfang oder Ende der Linie (Nutzer: „er steht am Ende mitten im Wire, das tut ihm weh“)
			if walker == owner and not wire["owner_clear"]:
				if wire["live"] == null and _touching(wire, p, WIDTH + 1.5) == null:
					wire["owner_clear"] = true
				continue
			# Der Trupp: Agenten nur mit Eigenbeschuss (wie Kugeln), Gefolgsleute nie. Multiplayer Stufe 0 (2026-11-17): „der Trupp“ ist
			# die Seite des Legers (combat._pair_side: mit einem Trupp wie bisher, sonst dasselbe Team) – Versus: fremde schneidet er.
			if walker.has_method("set_disguised") and not friendly and _combat._pair_side(owner, walker):
				continue
			if walker.get("persuaded_by") != null and _combat.is_squad_side(owner) and _combat._pair_side(owner, walker):
				continue
			var seg = _touching(wire, p, WIDTH)
			if seg == null:
				continue
			_slowed[walker] = now + SLOW_HOLD
			walker.slow = SLOW
			var last: float = wire["hits"].get(walker, -10.0)
			if now - last < TICK:
				continue
			wire["hits"][walker] = now
			var out: Vector3 = (seg["b"] - seg["a"]).cross(Vector3.UP).normalized()
			_combat._damage_walker(walker, damage, out, false, owner)
			# SCHMERZLAUT bei JEDER Verletzung (Nutzer 2026-10-07): apply_damage meldet hurt nur mit eigener Abklingzeit (Agent 0,7 s,
			# Passant HURT_COOLDOWN_MS) – bei 0,6 s Drahttakt bliebe jede zweite Verletzung stumm. Das Signal treibt nur den Laut
			# (main._add_hurt_sound, stadtweit mit Mindestabstand), sonst nichts.
			if not walker.is_dead:
				walker.hurt.emit()
			# Wer drüberläuft, blutet (Nutzer 2026-10-07): Spritzer an den Beinen, danach tropft er beim Weiterlaufen (gore.start_trail über
			# _bleed); wer am Draht stirbt, bekommt den großen Schwall wie bei jedem Treffer
			var spray: Vector3 = out if randf() < 0.5 else -out
			_combat._bleed(walker, p + Vector3.UP * 0.35, spray, damage * 2.0)
			if walker.is_dead:
				_combat._death_blood(walker, p + Vector3.UP * 0.6, spray, damage * 3.0)
			Fx.sparks(_combat, p + Vector3.UP * 0.3, COLOR, 4, 3.0)   # ein paar Funken vom Stahl
			_wear(wire, seg)
		for car in cars:
			if not is_instance_valid(car.node) or _combat._traffic.is_airborne(car):
				continue
			var cp: Vector3 = car.node.global_position
			if cp.x < lo.x or cp.x > hi.x or cp.z < lo.y or cp.z > hi.y:
				continue
			var seg = _touching(wire, cp, car.half_width + 0.3)
			if seg == null:
				continue
			_slowed[car] = now + SLOW_HOLD
			car.slow = SLOW
			var last_car: float = wire["hits"].get(car, -10.0)
			if now - last_car < TICK:
				continue
			wire["hits"][car] = now
			_combat._damage_car(car, damage * 1.5, owner, cp)
			Fx.sparks(_combat, cp + Vector3.UP * 0.2, COLOR, 10, 4.0)
			_wear(wire, seg)
		if wire["segs"].is_empty() and wire["live"] == null:
			_remove(wire)   # ganz verbraucht (ein Draht, der noch ausgerollt wird, hat nur noch keine Stücke)


## Das nächste lebende Stück, das p innerhalb reach (waagerecht) berührt, oder null. Höhe: gleiche Ebene (Flieger laufen nicht hinein).
func _touching(wire: Dictionary, p: Vector3, reach: float):
	var best = null
	var best_d := reach
	for seg: Dictionary in wire["segs"]:
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		if absf(p.y - minf(a.y, b.y)) > 1.4:
			continue
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := (ap - ab * t).length()
		if d < best_d:
			best_d = d
			best = seg
	return best


## Ein Stück nimmt Verschleiß; ist es verbraucht, springt es auseinander und verschwindet.
func _wear(wire: Dictionary, seg: Dictionary) -> void:
	seg["hp"] = int(seg["hp"]) - 1
	if int(seg["hp"]) > 0:
		return
	wire["segs"].erase(seg)
	var node = seg["node"]
	if is_instance_valid(node):
		node.queue_free()
	Fx.sparks(_combat, ((seg["a"] as Vector3) + (seg["b"] as Vector3)) * 0.5 + Vector3.UP * 0.2, COLOR, 14, 5.0)
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_CUT (das Stück ist verbraucht)
		net_bus.call("wire_cut", int(wire.get("net_id", 0)), int(seg.get("n", -1)), ((seg["a"] as Vector3) + (seg["b"] as Vector3)) * 0.5)


## Bremse zurücknehmen, wo der Kontakt vorbei ist.
func _release() -> void:
	for victim in _slowed.keys():
		if _clock < float(_slowed[victim]):
			continue
		_slowed.erase(victim)
		if is_instance_valid(victim):
			victim.slow = 1.0


func _remove(wire: Dictionary) -> void:
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_END
		net_bus.call("wire_end", int(wire.get("net_id", 0)), _net_at(wire))
	_wires.erase(wire)
	if is_instance_valid(wire["holder"]):
		wire["holder"].queue_free()


## Lage eines Drahtstücks von a nach b: x läuft entlang des Stücks (Länge = Maßstab), y ist oben.
func _span(a: Vector3, b: Vector3) -> Transform3D:
	var d := b - a
	var length := maxf(d.length(), 0.05)
	var x := d / length
	var z := x.cross(Vector3.UP)
	if z.length_squared() < 0.0001:
		z = Vector3.FORWARD
	z = z.normalized()
	var y := z.cross(x)
	return Transform3D(Basis(x * length, y, z), a)


func _wire_material() -> ShaderMaterial:
	if _material == null:
		# Fast durchsichtig und schimmernd (shaders/razor_wire.gdshader): additiv, ein Hauch Grundhelligkeit, laufender Glanzpunkt
		_material = ShaderMaterial.new()
		_material.shader = WIRE_SHADER
	return _material


## Einheitsstück (Länge 1 entlang x): zwei Längsdrähte, Zickzack dazwischen, Widerhaken an den Knicken – eine flache Drahtrolle.
func _unit_mesh() -> ArrayMesh:
	if _unit != null:
		return _unit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := 0.07
	var high := 0.34
	var n := 8
	_bar(st, Vector3(0.0, low, 0.0), Vector3(1.0, low, 0.0), 0.026)
	_bar(st, Vector3(0.0, high, 0.0), Vector3(1.0, high, 0.0), 0.026)
	for i in n:
		var y0 := low if i % 2 == 0 else high
		var y1 := high if i % 2 == 0 else low
		var x0 := float(i) / float(n)
		var x1 := float(i + 1) / float(n)
		_bar(st, Vector3(x0, y0, 0.0), Vector3(x1, y1, 0.0), 0.02)
		_bar(st, Vector3(x0, y0, -0.06), Vector3(x0, y0, 0.06), 0.02)   # Widerhaken quer
	st.generate_normals()
	_unit = st.commit()
	return _unit


## Ein dünner Quader von p0 nach p1 (Querschnitt t x t).
static func _bar(st: SurfaceTool, p0: Vector3, p1: Vector3, t: float) -> void:
	var axis := (p1 - p0).normalized()
	var up := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u := axis.cross(up).normalized() * t * 0.5
	var v := axis.cross(u).normalized() * t * 0.5
	var c: Array[Vector3] = [p0 - u - v, p0 + u - v, p0 + u + v, p0 - u + v, p1 - u - v, p1 + u - v, p1 + u + v, p1 - u + v]
	for quad: Array in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(c[quad[k]])



# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): GEZOGENER DRAHT ÜBER NETZ
# ==============================================================================
## Host (net_bus = EventHost): WIRE_BEGIN in _begin (Spiel-ID nur im Mehrspieler), WIRE_SEG je Stück (_segment; laufende Nummer "n"
## im Stück), WIRE_CUT beim verbrauchten Stück (_wear), WIRE_DONE am Ende des Ziehens (finish), WIRE_END in _remove.
## Mitspieler (net_puppet, _physics_process DISABLED): nur das Bild in _net_wires – Pfosten, Stücke (in Ankunftsreihenfolge
## nummeriert, WIRE_SEG ist zuverlässig und geordnet), gespannte Linie zur Hand der Agenten-PUPPE (puppet_step, vom ReplicationClient)
## bis WIRE_DONE. Kein _cut_props_along, keine Bremse, kein Schaden, keine Lebensdauer (das Ende kommt als WIRE_END).

const NetIds = preload("res://scripts/net/net_ids.gd")              # Multiplayer Stufe 3b: Spiel-IDs der Drähte (nur mit net_bus)
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")  # Mitspieler: Töne des Razor Wire

var net_bus = null
var net_puppet := false
var _net_wires: Array[Dictionary] = []   # Mitspieler: {"id", "holder", "live", "segs": [{"n", "node", "a", "b"}], "agent", "last", "n"}


## Host: Stück-Nummer vergeben (für WIRE_CUT) und WIRE_SEG melden.
func _net_seg(wire: Dictionary, a: Vector3, b: Vector3) -> void:
	var seg: Dictionary = wire["segs"].back()
	var n := int(wire.get("net_n", 0))
	seg["n"] = n
	wire["net_n"] = n + 1
	net_bus.call("wire_seg", int(wire.get("net_id", 0)), a, b)


## Prüfpunkt eines Drahts (Mitte seiner Hülle) für den QUIET-Filter.
func _net_at(wire: Dictionary) -> Vector3:
	var lo: Vector2 = wire["lo"]
	var hi: Vector2 = wire["hi"]
	if lo.x > hi.x:
		var agent = wire["agent"]
		return (agent as Node3D).global_position if agent != null and is_instance_valid(agent) else Vector3.ZERO
	var y := 0.0
	var segs: Array = wire["segs"]
	if not segs.is_empty():
		y = (segs[0]["a"] as Vector3).y
	return Vector3((lo.x + hi.x) * 0.5, y, (lo.y + hi.y) * 0.5)


## Host, Startpaket (FORMAT ruft es einmal bei GO): je Draht WIRE_BEGIN, alle Stücke (neu nummeriert, so wie der Mitspieler sie
## bekommt), WIRE_DONE, wenn das Ziehen schon vorbei ist.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for wire: Dictionary in _wires:
		var id := NetIds.assign_dict(wire)
		var segs: Array = wire["segs"]
		var agent = wire["agent"] if is_instance_valid(wire["agent"]) else null
		var start := Vector3.ZERO
		if not segs.is_empty():
			start = segs[0]["a"]
		for who in _orders.keys():
			if is_same(_orders[who]["wire"], wire):
				start = _orders[who]["start"]
		net_bus.call("wire_begin", id, agent, start)
		for i in segs.size():
			segs[i]["n"] = i
			net_bus.call("wire_seg", id, segs[i]["a"], segs[i]["b"])
		wire["net_n"] = segs.size()
		if wire["live"] == null:
			net_bus.call("wire_done", id, (segs.back()["b"] as Vector3) if not segs.is_empty() else start)


func _net_wire(id: int) -> Dictionary:
	for w: Dictionary in _net_wires:
		if int(w["id"]) == id:
			return w
	return {}


func _net_obj(v):
	if typeof(v) == TYPE_OBJECT:
		return v if is_instance_valid(v) else null
	if typeof(v) == TYPE_INT and int(v) != 0:
		var o = NetIds.find(int(v))
		return o if o != null and is_instance_valid(o) else null
	return null


## MITSPIELER: der Draht liegt an (WIRE_BEGIN) – Pfosten am Anfang und die gespannte Linie zur Hand der Puppe (wie _begin, ohne
## Munition, Alarm und Meldung).
func net_begin(id, agent, at) -> void:
	var key := int(id)
	if key == 0 or _combat == null:
		return
	net_end(key)
	var start: Vector3 = at if at is Vector3 else Vector3.ZERO
	var holder := Node3D.new()
	_combat.add_child(holder)
	var wire := {"id": key, "holder": holder, "segs": [], "live": null, "agent": _net_obj(agent), "last": start, "n": 0}
	_post(wire, start)
	var live := MeshInstance3D.new()
	live.mesh = _unit_mesh()
	live.material_override = _wire_material()
	live.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	live.top_level = true
	live.visible = false
	holder.add_child(live)
	live.set_instance_shader_parameter("phase", randf())
	wire["live"] = live
	_net_wires.append(wire)
	_combat._play(WeaponStats.of("razor_wire").get("sounds", []), start)


## MITSPIELER: ein Stück a -> b (WIRE_SEG) – Bild wie _segment, ohne Schneiden und Berührungsprüfung.
func net_seg(id, a, b) -> void:
	var wire := _net_wire(int(id))
	if wire.is_empty():
		return
	var node := MeshInstance3D.new()
	node.mesh = _unit_mesh()
	node.material_override = _wire_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	(wire["holder"] as Node).add_child(node)
	node.set_instance_shader_parameter("phase", randf())
	node.global_transform = _span(a, b)
	wire["segs"].append({"n": int(wire["n"]), "node": node, "a": a, "b": b})
	wire["n"] = int(wire["n"]) + 1
	wire["last"] = b


## MITSPIELER: ein Stück ist verbraucht (WIRE_CUT, Nummer wie beim Host) – es springt auseinander.
func net_cut(id, idx) -> void:
	var wire := _net_wire(int(id))
	if wire.is_empty():
		return
	for seg: Dictionary in wire["segs"]:
		if int(seg["n"]) != int(idx):
			continue
		wire["segs"].erase(seg)
		var node = seg["node"]
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
		Fx.sparks(_combat, ((seg["a"] as Vector3) + (seg["b"] as Vector3)) * 0.5 + Vector3.UP * 0.2, COLOR, 14, 5.0)
		return


## MITSPIELER: Ziehen vorbei (WIRE_DONE) – Pfosten am Ende, die Hand lässt los.
func net_done(id, at) -> void:
	var wire := _net_wire(int(id))
	if wire.is_empty():
		return
	var live = wire["live"]
	if live != null and is_instance_valid(live):
		(live as Node).queue_free()
	wire["live"] = null
	var end: Vector3 = at if at is Vector3 else wire["last"]
	_post(wire, end)
	_combat._play(WeaponStats.of("razor_wire").get("sounds", []), end)


## MITSPIELER: Draht weg (WIRE_END). true = die ID war ein gezogener Draht (sonst gehört sie combat: gelegter Draht).
func net_end(id) -> bool:
	var wire := _net_wire(int(id))
	if wire.is_empty():
		return false
	_net_wires.erase(wire)
	if is_instance_valid(wire["holder"]):
		(wire["holder"] as Node).queue_free()
	return true


## MITSPIELER, je Bild (ReplicationClient): die gespannte Linie vom letzten Stück zur Hand der Agenten-Puppe (_drag).
func puppet_step(_delta: float) -> void:
	if _net_wires.is_empty():
		return
	for wire: Dictionary in _net_wires:
		var live = wire["live"]
		if live == null or not is_instance_valid(live):
			continue
		var agent = wire["agent"]
		if agent == null or not is_instance_valid(agent) or bool(agent.get("is_dead")):
			(live as Node3D).visible = false
			continue
		_drag(wire, wire["last"], agent)
