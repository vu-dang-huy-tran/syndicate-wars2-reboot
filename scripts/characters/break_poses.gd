extends Node3D
## break_poses.gd – WIE MAN PAUSE MACHT: Nudeln essen, rauchen, aus der Dose trinken. Nutzer 2026-10-13: „Wissenschaftler müssen
## gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor.“ – „Jeder macht mal zyklisch 'ne Pause. Außer meine
## Agents.“ Der Zeitplan (wer, wann, wohin) steht in scripts/world/breaks.gd; hier steht nur, was man SIEHT, sobald einer am Ziel
## ist. Fassade:
##   BreakPoses.start(person, "lunch" | "snack" | "smoke", spot)   – idempotent (gleiche Tätigkeit: nur der Platz wird übernommen)
##   BreakPoses.stop(person)                                       – Kleinteile sofort weg, Pose blendet in BLEND_OUT aus
##   BreakPoses.active(person) -> String                           – laufende Tätigkeit oder ""
## spot (alle Schlüssel freiwillig, Welt): "pos" (Standpunkt bzw. Sitzmitte), "facing" (Blickrichtung), "seat" + "seat_h" (sitzt,
## Sitzhöhe über dem Boden), "rest" (Punkt auf Tresen/Tisch, auf dem die Schale steht – fehlt = Schale in der Hand), "lean" + "wall"
## + "wall_n" (lehnt an der Wand: Wandpunkt, Wandnormale), "node" (Automat beim Snack). NoodleBars.reserve_spot und
## BreakVenues.snack_near/smoke_spot liefern genau diese Form.
##
## DIE POSE GEHÖRT NUR DEM BILD (dasselbe Verfahren wie die OP-Röhre, surgery_tube.gd): Ein Hilfsknoten "Weapon_BreakPose" hängt
## an der Person, _process mit Priorität 1000 (nach allen anderen) merkt sich die Stellung der Rig-Knoten und legt die Pose darüber,
## _physics_process mit -1000 (vor der Figur) stellt GENAU diese Werte zurück. walker.gd, soft_coat und gore sehen also nie eine
## Pause-Haltung – am Ende ist nichts zurückzurechnen, das Rig ist Bit für Bit das alte (Prüfung: Rundreise Start/Stop vergleicht
## alle Knoten-Transforms). Läuft in einem Bild kein Physik-Takt, stellt _process selbst erst zurück.
##
## ARME ÜBER ZIELPUNKTE (_ik): Statt Gelenkwinkel zu raten, nennt jede Tätigkeit die Stelle, an der die Hand sein soll – vor dem
## Mund, über der Schale, am Tastenfeld des Automaten –, und eine Zwei-Glied-Rechnung (Oberarm 0,28, Unterarm + Hand 0,34, je
## Körpergröße skaliert) stellt Schulter (Euler YXZ: Schwung x, Gieren y, Abspreizen z) und Ellbogen danach. Der Ellbogen bleibt
## dabei um SWIVEL nach außen gedreht – ein Mensch führt die Stäbchen nicht mit dem Ellbogen vor der Brust zum Mund.
## Mund und Schale kommen aus der GESTELLTEN Haltung (Kopf geneigt, Oberkörper vorgebeugt), darum treffen Stäbchen und Mund sich
## auch, wenn er sich über die Schale beugt.
##
## SITZEN (Hocker am Tresen, NoodleBars): Hüften auf Sitzhöhe + SEAT_HIP, Oberschenkel fast waagerecht nach vorn, Unterschenkel
## hängen (hohe Hocker: Füße auf dem Fußring) bzw. stehen schräg am Boden (niedrige Sitze: _sit_angles), Schuhe flach wie in der
## Hocke (walker._pose_squat). LEHNEN (Rauchen an der Wand): ganze Figur LEAN_TILT nach hinten gekippt, ein Bein angewinkelt mit
## der Sohle an der Wand. Beides verschiebt die direkten Körperteile (Hüften, Oberkörper, Schöße) – nie den CharacterBody: Steht
## er ein paar Dezimeter neben dem Hocker (Navigation endet vor dem Tresen), sitzt das Bild trotzdem auf dem Hocker (OFFSET_MAX).
## Der WEICHE Mantel und weiches Haar (soft_coat.gd) lesen die unverstellten Teile im Physik-Takt und stünden neben dem gerückten,
## gedrehten oder sitzenden Bild – sie sind darum wie in der OP-Röhre für die GANZE Pause ausgeblendet (die starren Schöße folgen
## der Pose); ein Umschalten zwischen Gehen und Sitzen baute den Stoff jedes Mal neu auf.
## DREHEN: Der Körper selbst dreht sich (höchstens TURN_RATE) zur Blickrichtung, solange er steht und niemand facing_override hält –
## Sehkegel und Kopf sehen dann wirklich zum Tresen. Den Rest bis dahin übernimmt die Pose.
##
## WÄHREND ER NOCH LÄUFT (zu früh gestartet, oder er geht schon zurück) gilt nur die Armhaltung: Beine und Sitz blenden aus, sobald
## sein Körper wirklich wandert (MOVE_SPEED, gemessen am Weg, nicht an velocity – das Ausweichen der Nachbarn zählt nicht) oder er
## weiter als BODY_REACH vom Platz steht.
## Gemessen (Integration Builder V, 2026-10-13): Rundreise Start/Stop für Zivilist, Arzt und Polizist in allen vier Haltungen –
## 21.588 Prüfungen (Stand nach der Rückstellung gegen den letzten Stand von walker, nur in Bildern mit Physik-Takt), Abweichung 0;
## Arm-Rechnung 345 Ziele, Fehler 0; keine Kleinteile übrig.
##
## KLEINTEILE (break_props.gd, top_level unter dem Hilfsknoten, je Bild aus der Hand gesetzt, nur solange er sichtbar ist): Schale
## (in der linken Hand oder auf dem Tresen), Stäbchen (rechts, zeigen von der Hand zur Schale bzw. zum Mund), Dampffahne über der
## Schale (wird mit der Zeit dünner – die Nudeln kühlen ab), Zigarette mit Glut (Zug: heller) und Rauchfaden, ausgeatmete Wolke,
## Dose (beim Trinken zum Mund gekippt). Kein Licht, keine Partikel, kein neues Material. Alles verschwindet beim stop() und beim
## Tod (dann ohne Rückstellung – gore.ragdoll übernimmt die Teile). Hält die eine Hand schon etwas (Missionskoffer, gezogene Waffe:
## ein sichtbares "Weapon_…" am Unterarm), nimmt die Tätigkeit die andere.
##
## GESPRÄCH (Stadtleben 2026-10-20, Nutzer: „versammeln sich in gruppen irgendwo. das muss lebendig sein die stadt“): Zwei weitere
## Tätigkeiten für die Grüppchen auf der Straße (life_groups.gd), dieselbe Fassade:
##   "chat_talk" – der gerade REDENDE: Hände gestikulieren vor der Brust (Zwei-Glied-Rechnung, CHAT_HZ), ab und zu nimmt er die
##                 zweite Hand dazu, der Kopf wandert langsam über die Runde, der Oberkörper nickt mit. Endet erst mit stop().
##   "laugh"     – kurzes Lachen (LAUGH_TIME): Oberkörper und Kopf zurück, Schultern wippen (LAUGH_BOB_HZ), eine Hand an den Bauch
##                 bzw. vor den Mund. Blendet danach VON SELBST aus.
## Beide: kein Platz, kein Drehen, keine Beine, keine Kleinteile – und der weiche Stoff bleibt AN (_is_chat): Der Sprecher wechselt
## alle paar Sekunden, ein Aus und An baute Haar und Mantel jedes Mal neu auf; die Pose bewegt fast nur Arme und Kopf. Zuhörer
## tragen KEINE Pose (nur walker.look_point) – das hält die Kosten bei einem Hilfsknoten je Grüppchen.
## Mittag, Snack und Rauchen rechnen Bit für Bit wie vorher (jede neue Stelle hängt an _is_chat bzw. an der Tätigkeit).

const BreakProps = preload("res://scripts/characters/break_props.gd")
## Buchführung der Esser und Automaten (keine der beiden Dateien lädt diese hier vor – kein Ring)
const NoodleBars = preload("res://scripts/world/noodle_bars.gd")
const BreakVenues = preload("res://scripts/world/break_venues.gd")

const NODE_NAME := "Weapon_BreakPose"
const OUT_SUFFIX := "_Out"
const ACTIVITIES := ["lunch", "snack", "smoke"]
## Gespräch der Grüppchen (siehe Kopf) – getrennt von ACTIVITIES, damit niemand sie für eine Pause hält
const CHAT_ACTIVITIES := ["chat_talk", "laugh"]

## Maße des Rigs (humanoid_builder.gd, bei 1,8 m Körper; alles wird mit s = body_height / 1,8 skaliert)
const UPPER_ARM := 0.28
const GRIP := 0.34              # Ellbogen -> Handmitte (FOREARM 0,27 + 0,07, wie das Handy der Passanten)
const GRIP_FWD := -0.04
const HIP_Y := 0.92
const MOUTH := Vector3(0.0, 0.065, -0.095)   # Mund im Kopfraum (Kopf-Drehpunkt am Hals)
const LEG_THIGH := 0.42
const LEG_SHIN := 0.5           # Knie -> Sohle (walker.LEG_SHIN)

## Ein- und Ausblenden der Pose (s)
const BLEND_IN := 0.6
const BLEND_OUT := 0.35
## Beine/Sitz nur, wenn er steht (Tempo) und nah am Platz ist
const MOVE_SPEED := 0.6
const BODY_REACH := 1.3
## So weit darf das Bild vom Körper abrücken (Hocker hinter der Möbel-Aussparung, Wand hinter dem Gehweg-Rand)
const OFFSET_MAX := 0.7
const OFFSET_MAX_STAND := 0.35
const TURN_RATE := 4.0          # rad/s, mit der sich der Körper zur Blickrichtung dreht

## Sitzen
const SEAT_HIP := 0.085         # Hüftgelenk über der Sitzfläche
const SEAT_BACK := 0.05         # Hüften hinter der Sitzmitte (die Oberschenkel liegen auf)
const SEAT_THIGH := 1.38        # Oberschenkel nach vorn (rad, 1,57 = waagerecht)
const SEAT_SPLAY := 0.1
const SEAT_LEAN := -0.22        # Oberkörper über die Schale (NEGATIV ist vorn)
## Lehnen
const LEAN_TILT := 0.075        # ganze Figur nach hinten gekippt (POSITIV ist hinten)
const LEAN_DIST := 0.34         # Fußmitte vor der Wand
const LEAN_THIGH := 0.55
const LEAN_KNEE := -1.45

## Arme: Ellbogen nach außen (rad), je Hand
const SWIVEL_BOWL := 0.3
const SWIVEL_STICKS := 0.5
const SWIVEL_CIG := 0.35
const SWIVEL_CROSS := 0.1
const SWIVEL_CAN := 0.4
const SWIVEL_TALK := 0.45

## Gespräch (chat_talk, laugh)
const CHAT_HZ := 0.8            # Schwünge der redenden Hand je Sekunde
const CHAT_BOTH := 0.55         # Anteil des Satz-Takts, in dem die zweite Hand mitredet (Mitte des Takts)
const CHAT_LOOK := 0.42         # so weit (rad) wandert der Kopf des Sprechers über die Runde
const LAUGH_TIME := 1.2         # s, dann blendet das Lachen von selbst aus
const LAUGH_BLEND := 0.2        # s Einblenden (eine Pause braucht BLEND_IN, ein Lachen setzt sofort ein)
const LAUGH_BACK := 0.12        # Oberkörper zurück (POSITIV ist hinten)
const LAUGH_HEAD := 0.24        # Kopf in den Nacken
const LAUGH_BOB_HZ := 4.0       # Schultern wippen

var _person: Node3D
var _activity := ""
var _spot := {}
var _t := 0.0
var _w_arms := 0.0
var _w_body := 0.0
var _ending := false
var _saved: Array = []          # [Knoten, Transform3D, Elternknoten]
var _applied := false
var _seed := 0.0                # 0..1 je Person
var _period := 3.4
var _main := 1                  # Hand der Tätigkeit (1 = rechts, 0 = links)
var _off_free := true           # die andere Hand ist frei
var _hips: Array = []           # Grundstellung der Hüften (walker verschiebt sie nur in der Hocke)
var _tails: Array = []
var _tail_len: Array = []
var _soft_hidden: Array = []
var _soft_off := false
var _bowl_rest := Vector3.INF
var _heat := 0.0
var _puff_age := -1.0
var _last_drag := -1
var _props := {}                # Name -> Node3D
var _speed := 0.0               # wirklicher Weg je Sekunde (siehe _moving)
var _last_at := Vector3.INF


# ==============================================================================
#  FASSADE
# ==============================================================================

## Pause-Haltung beginnen. Gleiche Tätigkeit läuft schon: nur den Platz übernehmen. Andere Tätigkeit: die alte sofort beenden.
## Auch "chat_talk" / "laugh" (CHAT_ACTIVITIES, siehe Kopf) – spot darf dort leer bleiben.
static func start(person, activity: String, spot: Dictionary = {}) -> void:
	if not _usable(person) or not (ACTIVITIES.has(activity) or CHAT_ACTIVITIES.has(activity)):
		return
	var node := person as Node3D
	var helper := node.get_node_or_null(NODE_NAME)
	if helper != null and helper.has_method("_take_spot") and not bool(helper.get("_ending")):
		if String(helper.get("_activity")) == activity:
			helper.call("_take_spot", spot)
			return
		helper.call("_finish_now")
		helper = null
	var fading := node.get_node_or_null(NODE_NAME + OUT_SUFFIX)
	if fading != null and fading.has_method("_finish_now"):
		fading.call("_finish_now")
	var script: Script = load("res://scripts/characters/break_poses.gd")
	var pose: Node3D = script.new()
	pose.call("_setup", node, activity, spot)


## Pause-Haltung beenden: Kleinteile sofort weg (auch Esser- und Automatenbuchung), die Pose blendet aus. Sichtbar unsichtbar
## (versteckte Etage, geparkt) oder ohne Verarbeitung: sofort zurück.
static func stop(person) -> void:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return
	var helper := (person as Node3D).get_node_or_null(NODE_NAME)
	if helper != null and helper.has_method("_begin_end"):
		helper.call("_begin_end")


## Laufende Tätigkeit ("lunch" / "snack" / "smoke" / "chat_talk" / "laugh") oder "".
static func active(person) -> String:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return ""
	var helper := (person as Node3D).get_node_or_null(NODE_NAME)
	if helper == null or bool(helper.get("_ending")):
		return ""
	return String(helper.get("_activity"))


static func _usable(person) -> bool:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return false
	if not (person as Node3D).is_inside_tree() or person.get("is_dead") == true or (person as Node).has_meta("ragdoll"):
		return false
	var rig: Variant = person.get("rig")
	return rig is Dictionary and not (rig as Dictionary).is_empty() and (rig as Dictionary).has("arms")


# ==============================================================================
#  LEBENSLAUF DES HILFSKNOTENS
# ==============================================================================

func _init() -> void:
	name = NODE_NAME
	process_priority = 1000            # nach allem anderen: die Pose gilt nur bis zum Zeichnen
	process_physics_priority = -1000   # vor der Figur: walker bekommt seine eigene Stellung zurück


func _setup(person: Node3D, activity: String, spot: Dictionary) -> void:
	_person = person
	_activity = activity
	_seed = float(posmod(hash(person.get_instance_id()) + 7867, 10007)) / 10007.0
	var rig: Dictionary = person.get("rig")
	for leg: Node3D in _nodes(rig, "legs"):
		_hips.append(leg.position)
	for tail: Node3D in _nodes(rig, "coat"):
		_tails.append(tail.get_meta("coat_rest") if tail.has_meta("coat_rest") else tail.position)
		_tail_len.append(maxf(-_lowest_y(tail, Transform3D.IDENTITY), 0.05))
	_main = 1
	_off_free = true
	var elbows := _nodes(rig, "elbows")
	if elbows.size() == 2:
		# Rechte Hand belegt (Waffe, Koffer): die linke nimmt die Tätigkeit, sofern sie frei ist; die andere ist dann nicht frei
		if _holds_something(elbows[1]) and not _holds_something(elbows[0]):
			_main = 0
		_off_free = not _holds_something(elbows[1 - _main])
	match activity:
		"lunch":
			_period = lerpf(3.0, 3.9, _seed)
		"snack":
			_period = lerpf(5.5, 7.0, _seed)
		"smoke":
			_period = lerpf(6.5, 8.5, _seed)
		"chat_talk":
			_period = lerpf(3.6, 5.4, _seed)    # ein „Satz“: so lange, bis die zweite Hand wieder mitredet
		"laugh":
			_period = LAUGH_TIME
	person.add_child(self)
	_take_spot(spot)
	_build_props()
	# Weicher Stoff liest die unverstellten Teile: für die ganze Pause aus (die starren Schöße folgen der Pose, siehe Kopf).
	# Ein Umschalten je nach Sitzen/Stehen baute den Stoff jedes Mal neu auf. Gespräch: bleibt an (siehe Kopf, GESPRÄCH).
	if not _is_chat():
		_show_soft(false)
	if activity == "lunch":
		NoodleBars.start_eating(person, _spot)
	elif activity == "snack":
		BreakVenues.bind_snack(person, _spot.get("node"))


## Platz übernehmen (auch beim zweiten start() mit derselben Tätigkeit).
func _take_spot(spot: Dictionary) -> void:
	_spot = spot.duplicate()
	var rest: Variant = _spot.get("rest")
	_bowl_rest = rest if rest is Vector3 and (rest as Vector3).is_finite() else Vector3.INF
	if _activity == "lunch" and _props.has("bowl"):
		NoodleBars.start_eating(_person, _spot)


func _begin_end() -> void:
	if _ending:
		return
	_ending = true
	_free_props()
	_book_out()
	name = NODE_NAME + OUT_SUFFIX
	if _person == null or not is_instance_valid(_person) or not _person.is_visible_in_tree() or not can_process():
		_finish_now()


## Sofort weg: Pose zurück, Mantel an, aus dem Baum.
func _finish_now() -> void:
	_ending = true
	_restore_pose()
	_free_props()
	_book_out()
	_show_soft(true)
	set_process(false)
	set_physics_process(false)
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	queue_free()


## Gestorben (oder weg): Kleinteile weg, NICHTS zurückstellen – gore.ragdoll hat die Teile übernommen.
func _dispose_dead() -> void:
	_applied = false
	_saved.clear()
	_ending = true
	_free_props()
	_book_out()
	_soft_hidden.clear()
	_soft_off = false
	set_process(false)
	set_physics_process(false)
	queue_free()


func _book_out() -> void:
	if _person == null or not is_instance_valid(_person):
		return
	if _activity == "lunch":
		NoodleBars.stop_eating(_person)
	elif _activity == "snack":
		BreakVenues.unbind_snack(_person)


func _exit_tree() -> void:
	_restore_pose()
	_show_soft(true)


func _physics_process(delta: float) -> void:
	_restore_pose()
	if not _alive():
		return
	var at := _person.global_position
	if _last_at.is_finite() and delta > 0.0:
		var step := Vector2(at.x - _last_at.x, at.z - _last_at.z).length() / delta
		_speed = lerpf(_speed, minf(step, 20.0), 0.25)
	_last_at = at
	if not _ending:
		_turn_body(delta)


func _process(delta: float) -> void:
	_restore_pose()
	if not _alive():
		_dispose_dead()
		return
	_t += delta
	if _activity == "laugh" and not _ending and _t >= LAUGH_TIME:
		# Lachen ist kurz: von selbst ausblenden (unsichtbar: _begin_end räumt sofort ab – dann ist hier nichts mehr zu tun)
		_begin_end()
		if not is_inside_tree():
			return
	_update_weights(delta)
	if _ending and _w_arms <= 0.0 and _w_body <= 0.0:
		_finish_now()
		return
	if not _person.is_visible_in_tree():
		return
	_apply()


func _alive() -> bool:
	return _person != null and is_instance_valid(_person) and _person.get("is_dead") != true \
		and not _person.has_meta("ragdoll")


# ==============================================================================
#  GEWICHTE, DREHEN
# ==============================================================================

func _update_weights(delta: float) -> void:
	var arms_goal := 0.0 if _ending else 1.0
	var body_goal := 0.0 if _ending or _moving() or _far() else 1.0
	var blend_in := LAUGH_BLEND if _activity == "laugh" else BLEND_IN
	_w_arms = move_toward(_w_arms, arms_goal, delta / (blend_in if arms_goal > _w_arms else BLEND_OUT))
	_w_body = move_toward(_w_body, body_goal, delta / (blend_in if body_goal > _w_body else BLEND_OUT))


## Geht er? Gemessen am WIRKLICHEN Weg des Körpers (_speed, geglättet im Physik-Takt), nicht an velocity: Ein Angekommener, den das
## Ausweichen der Nachbarn (RVO – zwei Hocker stehen 0,64 m auseinander) anschiebt, meldet dort Tempo, rührt sich aber kaum; das
## Bild bleibt sitzen, der Versatz zum Platz (OFFSET_MAX) fängt das Rutschen auf.
func _moving() -> bool:
	return _speed > MOVE_SPEED


func _far() -> bool:
	var pos: Variant = _spot.get("pos")
	if not (pos is Vector3):
		return false
	var p: Vector3 = pos
	return Vector2(p.x - _person.global_position.x, p.z - _person.global_position.z).length() > BODY_REACH


## Den Körper selbst zur Blickrichtung drehen (nur im Stand, nur ohne facing_override – dann gehört die Drehung jemand anderem).
func _turn_body(delta: float) -> void:
	var facing := _facing()
	if facing == Vector3.ZERO or _moving() or _far() or _person.get("facing_override") == true:
		return
	var goal := atan2(-facing.x, -facing.z)
	var yaw := _person.global_rotation.y
	var diff := angle_difference(yaw, goal)
	if absf(diff) < 0.02:
		return
	_person.global_rotation.y = yaw + clampf(diff, -TURN_RATE * delta, TURN_RATE * delta)


## Blickrichtung des Platzes (waagerecht, Welt) oder ZERO.
func _facing() -> Vector3:
	var f: Variant = _spot.get("facing")
	if f is Vector3:
		var v := Vector3((f as Vector3).x, 0.0, (f as Vector3).z)
		if v.length() > 0.01:
			return v.normalized()
	if bool(_spot.get("lean", false)) and _spot.get("wall_n") is Vector3:
		var n: Vector3 = _spot["wall_n"]
		var v2 := Vector3(n.x, 0.0, n.z)
		if v2.length() > 0.01:
			return v2.normalized()
	return Vector3.ZERO


## Gespräch statt Pause (siehe Kopf, GESPRÄCH)?
func _is_chat() -> bool:
	return CHAT_ACTIVITIES.has(_activity)


## "seat", "lean" oder "" – was die Beine tun.
func _body_pose() -> String:
	if bool(_spot.get("seat", false)):
		return "seat"
	if _activity == "smoke" and bool(_spot.get("lean", false)):
		return "lean"
	return ""


# ==============================================================================
#  POSE (nur fürs Bild)
# ==============================================================================

func _restore_pose() -> void:
	if not _applied:
		return
	_applied = false
	var ok: bool = _person != null and is_instance_valid(_person) and _person.get("is_dead") != true and not _person.has_meta("ragdoll")
	if ok:
		for entry: Array in _saved:
			var node: Variant = entry[0]
			if not is_instance_valid(node):
				continue
			var n3 := node as Node3D
			if n3 == null or n3.top_level or n3.get_parent() != entry[2]:
				continue
			n3.transform = entry[1]
	_saved.clear()


func _remember(node: Node3D) -> void:
	_saved.append([node, node.transform, node.get_parent()])


func _apply() -> void:
	var rig_v: Variant = _person.get("rig")
	if not (rig_v is Dictionary):
		return
	var rig: Dictionary = rig_v
	var upper := _node(rig.get("upper"))
	var head := _node(rig.get("head"))
	var arms := _nodes(rig, "arms")
	var elbows := _nodes(rig, "elbows")
	if upper == null or head == null or arms.size() != 2 or elbows.size() != 2:
		return
	var s := _scale()
	var pose := _body_pose()
	var wb := _w_body
	var wa := _w_arms
	_saved.clear()

	# --- Wurzel: Versatz zum Platz, Drehung zur Blickrichtung, Kippen an die Wand -----------------------------------------
	var root := Transform3D.IDENTITY
	var anchor := _anchor()
	if anchor.is_finite():
		var local := _person.to_local(anchor)
		local.y = 0.0
		var limit := OFFSET_MAX if pose != "" else OFFSET_MAX_STAND
		if local.length() > limit:
			local = local.normalized() * limit
		root.origin = local
	var facing := _facing()
	if facing != Vector3.ZERO:
		var fl := _person.global_transform.basis.inverse() * facing
		root.basis = Basis(Vector3.UP, atan2(-fl.x, -fl.z))
	if pose == "lean":
		root.basis = root.basis * Basis(Vector3.RIGHT, LEAN_TILT)
	var root_w := Transform3D.IDENTITY.interpolate_with(root, wb)

	# --- Beine und Schöße ---------------------------------------------------------------------------------------------------
	var legs := _nodes(rig, "legs")
	var knees := _nodes(rig, "knees")
	var feet := _nodes(rig, "feet")
	var tails := _nodes(rig, "coat")
	var drop := 0.0
	if pose == "seat":
		var seat_h := float(_spot.get("seat_h", 0.7))
		var hip_y := seat_h + SEAT_HIP * s
		drop = HIP_Y * s - hip_y
		var angles := _sit_angles(hip_y, s)
		for i in legs.size():
			var leg := legs[i]
			var hip: Vector3 = _hips[i] if i < _hips.size() else leg.position
			var side := _side(hip.x, i)
			_remember(leg)
			var goal := Transform3D(Basis.from_euler(Vector3(angles.x, 0.0, side * SEAT_SPLAY)), hip + Vector3(0.0, -drop, SEAT_BACK * s))
			var leg_local := leg.transform.interpolate_with(goal, wb)
			leg.transform = root_w * leg_local
			if i < knees.size():
				_remember(knees[i])
				knees[i].transform = knees[i].transform.interpolate_with(
					Transform3D(Basis(Vector3.RIGHT, angles.y), knees[i].position), wb)
				if i < feet.size():
					# SCHUH FLACH wie in walker._pose_squat: Gegendrehung zu Hüfte und Knie (ohne die Wurzel – die dreht ihn mit)
					_remember(feet[i])
					var flat := (leg_local.basis * knees[i].basis).inverse().get_rotation_quaternion()
					var foot_rot := feet[i].basis.get_rotation_quaternion().slerp(flat, wb)
					feet[i].transform = Transform3D(Basis(foot_rot) * Basis.from_scale(feet[i].scale), feet[i].position)
		_pose_tails(tails, angles.x, drop, root_w, wb, s)
	elif pose == "lean":
		for i in legs.size():
			var leg2 := legs[i]
			_remember(leg2)
			var bent := _side(leg2.position.x, i) > 0.0   # rechtes Bein an die Wand
			if bent:
				var goal2 := Transform3D(Basis(Vector3.RIGHT, LEAN_THIGH), leg2.position)
				leg2.transform = root_w * leg2.transform.interpolate_with(goal2, wb)
				if i < knees.size():
					_remember(knees[i])
					knees[i].transform = knees[i].transform.interpolate_with(
						Transform3D(Basis(Vector3.RIGHT, LEAN_KNEE), knees[i].position), wb)
				if i < feet.size():
					_remember(feet[i])
					feet[i].transform = feet[i].transform.interpolate_with(
						Transform3D(Basis(Vector3.RIGHT, 0.5), feet[i].position), wb)
			else:
				leg2.transform = root_w * leg2.transform
		_pose_tails(tails, LEAN_THIGH * 0.5, 0.0, root_w, wb, s)
	elif _is_chat():
		pass   # Gespräch: kein Platz, keine Drehung – die Beine gehören walker
	else:
		for leg3 in legs:
			_remember(leg3)
			leg3.transform = root_w * leg3.transform
		for tail in tails:
			_remember(tail)
			tail.transform = root_w * tail.transform

	# --- Oberkörper und Kopf --------------------------------------------------------------------------------------------------
	var lean_upper := 0.0
	var head_pitch := 0.0
	var head_yaw := 0.0     # nur Gespräch (Kopf wandert über die Runde)
	var up_yaw := 0.0       # nur Gespräch (Oberkörper folgt dem Blick ein wenig)
	var up_lift := 0.0      # nur Lachen (Schultern wippen)
	var head_w := wa
	var u := _cycle_phase()
	match _activity:
		"lunch":
			var lift := _lunch_lift(u)
			lean_upper = lerpf(-0.12, SEAT_LEAN, wb if pose == "seat" else 0.0) - 0.05 * (1.0 - lift)
			if _bowl_rest.is_finite():
				lean_upper -= 0.1
			head_pitch = lerpf(-0.5, -0.22, lift) + 0.025 * sin(_t * 17.0) * (1.0 - lift)
		"snack":
			var buy := _buy_phase()
			if buy.x >= 0.0:
				lean_upper = -0.3 * buy.y
				head_pitch = -0.35
			else:
				var sip := _sip(u)
				head_pitch = 0.32 * sip
				lean_upper = 0.04 * sip
		"smoke":
			var exhale := _exhale()
			head_pitch = 0.2 * exhale - 0.05 * (1.0 - exhale)
		"chat_talk":
			# leicht vorgebeugt (zugewandt), nickt im Satz-Takt, der Blick wandert langsam von einem Zuhörer zum nächsten
			var talk := _talk_beat()
			var look := sin(_t * 0.55 + _seed * 6.0)
			lean_upper = -0.05 + 0.03 * talk
			head_pitch = -0.03 + 0.05 * sin(_t * TAU * 1.3 + _seed * 5.0) * (0.4 + 0.6 * talk)
			head_yaw = CHAT_LOOK * look
			up_yaw = 0.1 * look
		"laugh":
			# zurück in den Nacken, die Schultern schütteln (klingt zum Ende hin ab); manche krümmen sich nach vorn
			var shake := _laugh_shake()
			var forward := _seed > 0.72
			lean_upper = (-0.14 if forward else LAUGH_BACK) + 0.035 * shake
			head_pitch = (0.05 if forward else LAUGH_HEAD) + 0.06 * shake
			head_yaw = head.rotation.y   # der Blick bleibt beim Sprecher (walker.look_point), nur der Kopf geht in den Nacken
			up_lift = 0.012 * s * shake
	_remember(upper)
	# Lage nur beim Sitzen (Gewicht des Körpers), Neigung nach der Tätigkeit (Gewicht der Arme)
	var up_pos := upper.position
	if pose == "seat":
		var base_y := upper.position.y
		var idle: Variant = rig.get("idle")
		if idle is Dictionary:
			base_y = float((idle as Dictionary).get("base_y", base_y))
		var breath := sin(_t * 1.6 + _seed * 6.0) * 0.004 * s
		up_pos = upper.position.lerp(Vector3(upper.position.x, base_y - drop + breath, SEAT_BACK * s), wb)
	if up_lift != 0.0:
		up_pos.y += up_lift * wa
	var up_rot := upper.basis.get_rotation_quaternion().slerp(
		Basis.from_euler(Vector3(lean_upper, up_yaw, upper.rotation.z * 0.3)).get_rotation_quaternion(), wa)
	upper.transform = root_w * Transform3D(Basis(up_rot) * Basis.from_scale(upper.scale), up_pos)
	_remember(head)
	if _is_chat():
		head.transform = head.transform.interpolate_with(
			Transform3D(Basis.from_euler(Vector3(head_pitch, head_yaw, 0.0)), head.position), head_w)
	else:
		head.transform = head.transform.interpolate_with(Transform3D(Basis(Vector3.RIGHT, head_pitch), head.position), head_w)
	_applied = true

	# --- Arme ------------------------------------------------------------------------------------------------------------------
	var mouth := head.transform * (MOUTH * s)       # im Raum des Oberkörpers
	var up_inv := upper.global_transform.affine_inverse()
	match _activity:
		"lunch":
			_arms_lunch(arms, elbows, upper, up_inv, mouth, s, u, wa)
		"snack":
			_arms_snack(arms, elbows, upper, up_inv, mouth, s, u, wa)
		"smoke":
			_arms_smoke(arms, elbows, upper, up_inv, mouth, s, u, wa)
		"chat_talk":
			_arms_chat(arms, elbows, s, u, wa)
		"laugh":
			_arms_laugh(arms, elbows, mouth, s, wa)
	_process_props_first_show()


## Punkt unter den Hüften (Sitz) bzw. Fußmitte (Lehnen, Stehen) in der Welt – Vector3.INF = keiner.
func _anchor() -> Vector3:
	var pose := _body_pose()
	if pose == "lean":
		var wall: Variant = _spot.get("wall")
		var n: Variant = _spot.get("wall_n")
		if wall is Vector3 and n is Vector3:
			var wn := Vector3((n as Vector3).x, 0.0, (n as Vector3).z).normalized()
			var foot := (wall as Vector3) + wn * LEAN_DIST
			foot.y = _person.global_position.y
			return foot
	# Snack: der Platz direkt vor dem Automaten (das Netz endet weiter davor), sonst Stand- bzw. Sitzpunkt
	var pos: Variant = _spot.get("stand") if _spot.get("stand") is Vector3 else _spot.get("pos")
	if pos is Vector3:
		var p: Vector3 = pos
		return Vector3(p.x, _person.global_position.y, p.z)
	return Vector3.INF


## Sitzwinkel: (Oberschenkel, Knie) – Oberschenkel fast waagerecht; die Füße stehen am Boden, wenn er tief sitzt, sonst hängen
## die Unterschenkel fast senkrecht (Fußring des Barhockers).
func _sit_angles(hip_y: float, s: float) -> Vector2:
	var thigh := SEAT_THIGH
	var knee_y := hip_y - LEG_THIGH * s * cos(thigh)
	var shin_abs := 0.12
	if knee_y < LEG_SHIN * s:
		shin_abs = acos(clampf(knee_y / (LEG_SHIN * s), 0.0, 1.0))
	return Vector2(thigh, shin_abs - thigh)


## Starre Schöße legen sich über die Oberschenkel und werden gekürzt, statt in Sitz oder Boden zu stecken (wie walker._pose_squat).
func _pose_tails(tails: Array[Node3D], thigh: float, drop: float, root_w: Transform3D, wb: float, s: float) -> void:
	for i in tails.size():
		var tail := tails[i]
		_remember(tail)
		var base: Vector3 = _tails[i] if i < _tails.size() else tail.position
		var lean := thigh * 0.45
		var length: float = _tail_len[i] if i < _tail_len.size() else 0.5
		var pos := base + Vector3(0.0, -drop, (SEAT_BACK * s) if drop > 0.0 else 0.0)
		var room := pos.y - 0.12
		var shrink := clampf(room / maxf(length * cos(lean), 0.05), 0.3, 1.0)
		var goal := Transform3D(Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(tail.scale.x, shrink, tail.scale.z)), pos)
		tail.transform = root_w * tail.transform.interpolate_with(goal, wb)


# ------------------------------------------------------------------------------
#  Tätigkeiten
# ------------------------------------------------------------------------------

## 0..1 im laufenden Takt der Tätigkeit (je Person versetzt).
func _cycle_phase() -> float:
	return fposmod(_t + _seed * _period, _period) / _period


## NUDELN: 0 = Stäbchen in der Schale, 1 = am Mund. Takt: eintauchen und rühren, heben, schlürfen, senken, kauen.
static func _lunch_lift(u: float) -> float:
	if u < 0.3:
		return 0.0
	if u < 0.45:
		return smoothstep(0.3, 0.45, u)
	if u < 0.62:
		return 1.0
	if u < 0.78:
		return 1.0 - smoothstep(0.62, 0.78, u)
	return 0.0


func _arms_lunch(arms: Array[Node3D], elbows: Array[Node3D], upper: Node3D, up_inv: Transform3D, mouth: Vector3, s: float,
		u: float, wa: float) -> void:
	var m := _main
	var o := 1 - m
	var side_m := _hand_side(m)
	var lift := _lunch_lift(u)
	# Schale: auf dem Tresen (Ruheplatz) oder in der freien Hand vor der Brust, beim Schlürfen ein Stück angehoben
	var bowl_local := Vector3.ZERO
	var held := not _bowl_rest.is_finite() and _off_free
	if _bowl_rest.is_finite():
		bowl_local = up_inv * _bowl_rest
	elif held:
		var hold := Vector3(-0.05 * side_m, 0.4, -0.27) * s + Vector3(0.0, 0.045, 0.05) * s * lift
		_set_arm(arms[o], elbows[o], hold, s, _hand_side(o), SWIVEL_BOWL, wa)
		bowl_local = up_inv * _grip_world(elbows[o], s) + Vector3(0.0, 0.004, 0.0)
	else:
		bowl_local = Vector3(0.12 * side_m, 0.3, -0.3) * s   # keine freie Hand und kein Tresen: Schale in der Haupthand (siehe unten)
	if _bowl_rest.is_finite() and _off_free:
		# freie Hand hält die Schale am Rand
		var rim := bowl_local + Vector3(-0.085 * side_m, 0.04, 0.0) * s
		_set_arm(arms[o], elbows[o], rim, s, _hand_side(o), SWIVEL_BOWL, wa)
	var top := bowl_local + Vector3(0.0, BreakProps.BOWL_TOP, 0.0)
	var stir := Vector3(cos(_t * 5.5), 0.0, sin(_t * 5.5)) * 0.014 * s * (1.0 - lift)
	var dip := top + Vector3(0.02 * side_m * s, 0.13 * s, 0.015 * s) + stir
	var at_mouth := mouth + Vector3(0.065 * side_m, -0.055, -0.13) * s + Vector3(0.0, 0.006 * sin(_t * 14.0), 0.0) * s
	var no_sticks := not _bowl_rest.is_finite() and not held
	if no_sticks:
		# Schale in der Haupthand und daraus trinken (Koffer oder Waffe in der anderen)
		var cup := (Vector3(0.1 * side_m, 0.36, -0.28) * s).lerp(mouth + Vector3(0.0, -0.07, -0.09) * s, lift)
		_set_arm(arms[m], elbows[m], cup, s, side_m, SWIVEL_BOWL, wa)
	else:
		_set_arm(arms[m], elbows[m], dip.lerp(at_mouth, lift), s, side_m, SWIVEL_STICKS, wa)
	_place_lunch_props(upper, elbows, mouth, top, s, lift, held, no_sticks)


func _place_lunch_props(upper: Node3D, elbows: Array[Node3D], mouth: Vector3, top_local: Vector3, s: float, lift: float,
		held: bool, no_sticks: bool) -> void:
	var up_g := upper.global_transform
	var yaw_basis := Basis(Vector3.UP, _visual_yaw(upper))
	var bowl: Node3D = _props.get("bowl")
	var bowl_at := Vector3.ZERO
	if bowl != null:
		if _bowl_rest.is_finite():
			bowl_at = _bowl_rest
		elif held:
			bowl_at = _grip_world(elbows[1 - _main], s) + Vector3(0.0, 0.005, 0.0)
		else:
			bowl_at = _grip_world(elbows[_main], s) + Vector3(0.0, 0.005, 0.0)
		var tilt := Basis.IDENTITY
		if no_sticks:
			tilt = Basis(yaw_basis * Vector3.RIGHT, 0.9 * lift)
		bowl.global_transform = Transform3D(tilt * yaw_basis, bowl_at)
		bowl.visible = true
	var sticks: Node3D = _props.get("sticks")
	if sticks != null:
		sticks.visible = not no_sticks
		if not no_sticks:
			var hand := _grip_world(elbows[_main], s)
			var tip := (up_g * top_local).lerp(up_g * mouth, lift)
			sticks.global_transform = Transform3D(_look_basis(tip - hand), hand)
	var steam: Node3D = _props.get("steam")
	if steam != null and bowl != null:
		steam.global_transform = Transform3D(Basis.from_scale(Vector3(0.24, 0.45, 0.24)), bowl_at + Vector3(0.0, BreakProps.BOWL_TOP + 0.01, 0.0))
		# die Nudeln kühlen ab: der Dampf wird über 90 s dünner (über 1 = dichter als der Grundwert des Shaders)
		(steam as GeometryInstance3D).set_instance_shader_parameter("strength", lerpf(1.5, 0.6, clampf(_t / 90.0, 0.0, 1.0)) * _w_arms)


## SNACK: erst am Automaten (wählen, Dose aus dem Fach), dann trinken. Rückgabe von _buy_phase: x = Abschnitt (-1 = vorbei),
## y = Beugen 0..1.
func _buy_phase() -> Vector2:
	if _machine() == null:
		return Vector2(-1.0, 0.0)
	if _t > 3.4:
		return Vector2(-1.0, 0.0)
	if _t < 1.3:
		return Vector2(0.0, 0.0)
	if _t < 2.5:
		return Vector2(1.0, smoothstep(1.3, 1.8, _t))
	return Vector2(2.0, 1.0 - smoothstep(2.5, 3.2, _t))


## Der Automat des Platzes (nur, solange er steht und der Körper davor steht) oder null.
func _machine() -> Node3D:
	var mv: Variant = _spot.get("node")
	if mv == null or not is_instance_valid(mv) or not (mv is Node3D):
		return null
	var machine := mv as Node3D
	if not machine.is_inside_tree():
		return null
	var at := machine.global_position
	if Vector2(at.x - _person.global_position.x, at.z - _person.global_position.z).length() > 1.9:
		return null
	return machine


## 0..1: Dose am Mund (Schluck)
static func _sip(u: float) -> float:
	if u < 0.6:
		return 0.0
	if u < 0.7:
		return smoothstep(0.6, 0.7, u)
	if u < 0.88:
		return 1.0
	return 1.0 - smoothstep(0.88, 1.0, u)


func _arms_snack(arms: Array[Node3D], elbows: Array[Node3D], upper: Node3D, up_inv: Transform3D, mouth: Vector3, s: float,
		u: float, wa: float) -> void:
	var m := _main
	var side_m := _hand_side(m)
	var buy := _buy_phase()
	var hold := Vector3(0.14 * side_m, 0.3, -0.22) * s
	var target := hold
	var sip := 0.0
	var machine := _machine()
	if buy.x == 0.0 and machine != null:
		target = up_inv * (machine.global_transform * Vector3(0.24 * side_m, 0.08, 0.43))     # Tastenfeld
	elif buy.x == 1.0 and machine != null:
		target = up_inv * (machine.global_transform * Vector3(0.0, -0.25, 0.43))              # Ausgabefach
	elif buy.x == 2.0 and machine != null:
		var slot := up_inv * (machine.global_transform * Vector3(0.0, -0.25, 0.43))
		target = slot.lerp(hold, smoothstep(2.5, 3.2, _t))
	else:
		sip = _sip(u)
		target = hold.lerp(mouth + Vector3(0.025 * side_m, -0.04, -0.065) * s, sip)
	_set_arm(arms[m], elbows[m], target, s, side_m, SWIVEL_CAN, wa)
	var can: Node3D = _props.get("can")
	if can == null:
		return
	# Die Dose erscheint, wenn er sie aus dem Fach nimmt
	can.visible = buy.x < 0.0 or buy.x >= 2.0 or (buy.x == 1.0 and _t > 2.1)
	var hand := _grip_world(elbows[m], s)
	var yaw_basis := Basis(Vector3.UP, _visual_yaw(upper))
	var up_dir := Vector3.UP
	if sip > 0.0:
		var to_mouth := (upper.global_transform * mouth) - hand
		var tipped := (to_mouth.normalized() * 1.2 + Vector3.UP * 0.25).normalized()
		up_dir = Vector3.UP.slerp(tipped, sip * 0.95)
	can.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up_dir)) * yaw_basis, hand + Vector3(0.0, 0.01, 0.0))


## RAUCHEN: Zigarette locker an der Hüfte, Arm verschränkt; Zug: zum Mund, Glut hell; dann ausatmen (Wolke vor dem Mund).
func _drag(u: float) -> float:
	if u < 0.55:
		return 0.0
	if u < 0.65:
		return smoothstep(0.55, 0.65, u)
	if u < 0.78:
		return 1.0
	if u < 0.86:
		return 1.0 - smoothstep(0.78, 0.86, u)
	return 0.0


## 0..1: Kopf beim Ausatmen leicht gehoben (eine Weile nach dem Zug)
func _exhale() -> float:
	if _puff_age < 0.0:
		return 0.0
	return sin(clampf(_puff_age / 1.6, 0.0, 1.0) * PI)


func _arms_smoke(arms: Array[Node3D], elbows: Array[Node3D], upper: Node3D, up_inv: Transform3D, mouth: Vector3, s: float,
		u: float, wa: float) -> void:
	var m := _main
	var o := 1 - m
	var side_m := _hand_side(m)
	var drag := _drag(u)
	var rest := Vector3(0.16 * side_m, 0.2, -0.16) * s + Vector3(0.0, 0.015 * sin(_t * 0.9 + _seed * 4.0), 0.0) * s
	var lips := mouth + Vector3(0.02 * side_m, -0.015, -0.035) * s
	_set_arm(arms[m], elbows[m], rest.lerp(lips, drag), s, side_m, SWIVEL_CIG, wa)
	if _off_free:
		# verschränkt: die freie Hand quer vor dem Bauch, unter dem Ellbogen der Rauchhand
		_set_arm(arms[o], elbows[o], Vector3(0.09 * side_m, 0.27, -0.17) * s, s, _hand_side(o), SWIVEL_CROSS, wa)
	# Glut und Rauch: ein Zug je Takt, danach die Wolke
	var cycle := int(floor((_t + _seed * _period) / _period))
	var dt := get_process_delta_time()
	if drag > 0.6:
		_heat = move_toward(_heat, 1.0, dt * 3.0)
		_last_drag = cycle
	else:
		_heat = move_toward(_heat, 0.12 + 0.05 * sin(_t * 9.0 + _seed * 11.0), dt * 0.8)
	if _puff_age >= 0.0:
		_puff_age += dt
		if _puff_age > 1.8:
			_puff_age = -1.0
	if _last_drag == cycle and u > 0.8 and _puff_age < 0.0:
		_puff_age = 0.0
		_last_drag = -1
	var hand := _grip_world(elbows[m], s)
	var yaw := _visual_yaw(upper)
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT * side_m
	var rest_dir := (fwd * 0.75 + right * 0.45 + Vector3.DOWN * 0.3).normalized()
	var drag_dir := (fwd * 0.95 + right * 0.3 + Vector3.DOWN * 0.12).normalized()
	var dir := rest_dir.slerp(drag_dir, drag)
	var cig: Node3D = _props.get("cig")
	if cig != null:
		cig.global_transform = Transform3D(_look_basis(dir), hand)
		(cig as GeometryInstance3D).set_instance_shader_parameter("heat", _heat)
	var thread: Node3D = _props.get("smoke")
	if thread != null:
		thread.global_transform = Transform3D(Basis.from_scale(Vector3(0.12, 0.42, 0.12)), hand + dir * BreakProps.CIG_REACH)
		(thread as GeometryInstance3D).set_instance_shader_parameter("strength", (1.0 - drag) * 0.8 * _w_arms)
	var cloud: Node3D = _props.get("puff")
	if cloud != null:
		cloud.visible = _puff_age >= 0.0
		if _puff_age >= 0.0:
			var k := clampf(_puff_age / 1.8, 0.0, 1.0)
			var at := upper.global_transform * mouth + fwd * (0.1 + 0.25 * k) + Vector3.UP * (0.02 + 0.12 * k)
			var size := lerpf(0.3, 0.75, k)
			cloud.global_transform = Transform3D(Basis.from_scale(Vector3(size, size, size)), at - Vector3.UP * size * 0.5)
			(cloud as GeometryInstance3D).set_instance_shader_parameter("puff", k)


## GESPRÄCH: 0..1 – Nachdruck im Satz (Mitte des Satz-Takts _period), treibt Nicken und die zweite Hand.
func _talk_beat() -> float:
	var u := _cycle_phase()
	var half := CHAT_BOTH * 0.5
	return smoothstep(0.5 - half, 0.5 - half + 0.12, u) * (1.0 - smoothstep(0.5 + half - 0.12, 0.5 + half, u))


## LACHEN: Schulterschütteln -1..1 (LAUGH_BOB_HZ), klingt über LAUGH_TIME auf gut die Hälfte ab.
func _laugh_shake() -> float:
	var fade := 1.0 - 0.45 * clampf(_t / LAUGH_TIME, 0.0, 1.0)
	return sin(_t * TAU * LAUGH_BOB_HZ) * fade


## Der REDENDE: die Haupthand malt kleine Bögen vor der Brust (CHAT_HZ), stößt im Takt etwas nach vorn; im Nachdruck des Satzes
## (_talk_beat) redet die zweite Hand mit, sofern sie frei ist. Ziele im Raum des Oberkörpers wie bei den Pausen.
func _arms_chat(arms: Array[Node3D], elbows: Array[Node3D], s: float, _u: float, wa: float) -> void:
	var m := _main
	var o := 1 - m
	var side_m := _hand_side(m)
	var ph := _t * TAU * CHAT_HZ + _seed * 9.0
	var beat := maxf(sin(ph), 0.0)
	var talk := _talk_beat()
	var base := Vector3(0.14 * side_m, 0.3, -0.26) * s
	var wave := Vector3(0.05 * side_m * sin(ph * 0.5 + 1.0), 0.045 * sin(ph), -0.05 * beat - 0.04 * talk) * s
	_set_arm(arms[m], elbows[m], base + wave, s, side_m, SWIVEL_TALK, wa)
	if _off_free and talk > 0.0:
		var side_o := _hand_side(o)
		var base_o := Vector3(0.14 * side_o, 0.28, -0.25) * s
		var wave_o := Vector3(0.04 * side_o * sin(ph * 0.5 + 2.4), 0.04 * sin(ph + 1.3), -0.04 * beat - 0.04 * talk) * s
		_set_arm(arms[o], elbows[o], base_o + wave_o, s, side_o, SWIVEL_TALK, wa * talk)


## Das LACHEN: Hand an den Bauch (die meisten) oder vor den Mund (_seed); wer sich nach vorn krümmt, nimmt beide Hände an den Bauch.
func _arms_laugh(arms: Array[Node3D], elbows: Array[Node3D], mouth: Vector3, s: float, wa: float) -> void:
	var m := _main
	var o := 1 - m
	var side_m := _hand_side(m)
	var shake := _laugh_shake()
	var jitter := Vector3(0.0, 0.012 * shake, 0.0) * s
	if _seed < 0.3:
		_set_arm(arms[m], elbows[m], mouth + Vector3(0.015 * side_m, -0.03, -0.085) * s + jitter, s, side_m, SWIVEL_CIG, wa)
		return
	_set_arm(arms[m], elbows[m], Vector3(0.05 * side_m, 0.1, -0.2) * s + jitter, s, side_m, SWIVEL_CROSS, wa)
	if _off_free and _seed > 0.72:
		var side_o := _hand_side(o)
		_set_arm(arms[o], elbows[o], Vector3(0.05 * side_o, 0.08, -0.19) * s + jitter, s, side_o, SWIVEL_CROSS, wa)


# ------------------------------------------------------------------------------
#  Zwei-Glied-Rechnung für einen Arm
# ------------------------------------------------------------------------------

## Arm so stellen, dass die Handmitte bei target liegt (Raum des Oberkörpers), Ellbogen um swivel nach außen; Anteil w über die
## Stellung von walker gelegt.
func _set_arm(arm: Node3D, elbow: Node3D, target: Vector3, s: float, side: float, swivel: float, w: float) -> void:
	var solved := solve_arm(arm.position, target, UPPER_ARM * s, GRIP * s, side * swivel)
	var shoulder_rot: Vector3 = solved[0]
	var bend: float = solved[1]
	_remember(arm)
	_remember(elbow)
	arm.transform = arm.transform.interpolate_with(
		Transform3D(Basis.from_euler(shoulder_rot) * Basis.from_scale(arm.scale), arm.position), w)
	elbow.transform = elbow.transform.interpolate_with(
		Transform3D(Basis(Vector3.RIGHT, bend) * Basis.from_scale(elbow.scale), elbow.position), w)


## Zwei-Glied-Rechnung: Schulter bei shoulder, Ziel target (beide im Raum des Elternknotens), Oberarm a, Unterarm+Hand b, Ellbogen
## um twist (rad, Vorzeichen = Seite) abgespreizt. Rückgabe [Euler der Schulter (YXZ: x Schwung, y Gieren, z Abspreizen), Beugung
## des Ellbogens (rotation.x, POSITIV = Unterarm nach vorn)]. Unerreichbares wird auf die Armlänge geklemmt.
static func solve_arm(shoulder: Vector3, target: Vector3, a: float, b: float, twist: float) -> Array:
	var v := target - shoulder
	if v.length() < 0.0001:
		v = Vector3(0.0, -0.001, 0.0)
	var d := clampf(v.length(), absf(a - b) + 0.005, (a + b) * 0.998)
	v = v.normalized() * d
	var bend := acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))
	var hand := Vector3(0.0, -a - b * cos(bend), -b * sin(bend))
	var spread := Basis(Vector3.BACK, twist) * hand   # erst abspreizen (Euler YXZ: z wirkt zuerst)
	var wx := spread.x
	var wy := v.y
	var wz := -sqrt(maxf(d * d - wx * wx - wy * wy, 0.0))
	var swing := atan2(wz, wy) - atan2(spread.z, spread.y)
	var yaw := atan2(v.x, v.z) - atan2(wx, wz)
	return [Vector3(swing, yaw, twist), bend]


# ------------------------------------------------------------------------------
#  Kleinteile
# ------------------------------------------------------------------------------

func _build_props() -> void:
	var p := _person
	match _activity:
		"lunch":
			_add_prop("bowl", BreakProps.node(BreakProps.BOWL_WHITE if _seed > 0.62 else BreakProps.BOWL, "Weapon_Bowl"))
			_add_prop("sticks", BreakProps.node(BreakProps.STICKS, "Weapon_Sticks"))
			_add_prop("steam", BreakProps.wisp("Weapon_Steam", _seed * 13.0))
		"snack":
			var can := BreakProps.node(BreakProps.CAN, "Weapon_Can")
			var tint: Color = BreakProps.CAN_TINTS[int(_seed * 1000.0) % BreakProps.CAN_TINTS.size()]
			can.set_instance_shader_parameter("tint", tint)
			_add_prop("can", can)
		"smoke":
			_add_prop("cig", BreakProps.node(BreakProps.CIGARETTE, "Weapon_Cigarette"))
			var thread := BreakProps.wisp("Weapon_SmokeThread", _seed * 17.0)
			_add_prop("smoke", thread)
			var cloud := BreakProps.wisp("Weapon_SmokePuff", _seed * 23.0)
			cloud.visible = false
			_add_prop("puff", cloud)
	# Erst sichtbar, wenn _apply sie zum ersten Mal setzt (sonst ein Bild lang am Ursprung der Welt)
	for prop: Node3D in _props.values():
		prop.global_transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3.UP)
		if prop.visible:
			prop.visible = false
			prop.set_meta("show_on_apply", true)


func _add_prop(key: String, prop: Node3D) -> void:
	add_child(prop)
	_props[key] = prop


func _free_props() -> void:
	for prop in _props.values():
		if is_instance_valid(prop):
			(prop as Node).queue_free()
	_props.clear()


func _process_props_first_show() -> void:
	for prop: Node3D in _props.values():
		if prop.has_meta("show_on_apply"):
			prop.remove_meta("show_on_apply")
			prop.visible = true


## Weltpunkt der Handmitte (am gestellten Unterarm).
static func _grip_world(elbow: Node3D, s: float) -> Vector3:
	return elbow.global_transform * (Vector3(0.0, -GRIP, GRIP_FWD) * s)


## Basis, deren -Z in Richtung dir zeigt (Stäbchen, Zigarette).
static func _look_basis(dir: Vector3) -> Basis:
	var d := dir
	if d.length() < 0.0001:
		d = Vector3.FORWARD
	d = d.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.97 else Vector3.BACK
	return Basis.looking_at(d, up)


## Gieren des gezeigten Oberkörpers in der Welt (Körper + Pose)
static func _visual_yaw(upper: Node3D) -> float:
	var z := upper.global_transform.basis.z
	return atan2(z.x, z.z)


# ------------------------------------------------------------------------------
#  Hilfen
# ------------------------------------------------------------------------------

## Hält diese Hand schon etwas Sichtbares (Missionskoffer, gezogene Waffe)?
static func _holds_something(elbow: Node3D) -> bool:
	for child in elbow.get_children():
		if child is Node3D and (child as Node3D).visible and String(child.name).begins_with("Weapon_"):
			return true
	return false


## Seite einer Hand im Rig: 0 = links (x negativ), 1 = rechts
static func _hand_side(index: int) -> float:
	return -1.0 if index == 0 else 1.0


static func _side(x: float, index: int) -> float:
	if absf(x) > 0.001:
		return signf(x)
	return -1.0 if index == 0 else 1.0


func _scale() -> float:
	var h: Variant = _person.get("body_height")
	if (h is float or h is int) and float(h) > 0.5:
		return float(h) / 1.8
	return 1.0


static func _node(v: Variant) -> Node3D:
	if v == null or not is_instance_valid(v):
		return null
	if v is Node3D:
		return v as Node3D
	return null


static func _nodes(d: Dictionary, key: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var v: Variant = d.get(key)
	if v is Array:
		for item: Variant in v:
			var n := _node(item)
			if n != null:
				out.append(n)
	return out


## Tiefster Punkt aller Meshes unter node in dessen Raum (Schoßlänge, wie walker._lowest_y).
static func _lowest_y(node: Node, xform: Transform3D) -> float:
	var lowest := 0.0
	for child in node.get_children():
		if not child is Node3D:
			continue
		var t: Transform3D = xform * (child as Node3D).transform
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var box: AABB = (child as MeshInstance3D).mesh.get_aabb()
			for k in 8:
				lowest = minf(lowest, (t * box.get_endpoint(k)).y)
		lowest = minf(lowest, _lowest_y(child, t))
	return lowest


## Weicher Mantel/Haar (soft_coat.gd) aus, solange er sitzt oder lehnt – sie läsen die unverstellten Teile (siehe Kopf).
func _show_soft(on: bool) -> void:
	if on:
		if not _soft_off:
			return
		_soft_off = false
		for node in _soft_hidden:
			if is_instance_valid(node):
				(node as Node3D).visible = true
		_soft_hidden.clear()
		return
	if _soft_off or _person == null or not is_instance_valid(_person):
		return
	_soft_off = true
	for child in _person.get_children():
		if child is Node3D and child.has_method("is_on") and child.has_method("body") and (child as Node3D).visible:
			(child as Node3D).visible = false
			_soft_hidden.append(child)
