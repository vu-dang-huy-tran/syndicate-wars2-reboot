extends Node
## life_groups.gd – GRÜPPCHEN AUF DER STRASSE (Plan „Lebendige Stadt“, AP5, 2026-10-20). Nutzer: „achte drauf dass bürger nicht
## statisch die ganze zeit rumstehen … versammeln sich in gruppen irgendwo. das muss lebendig sein die stadt.“
##
## WAS MAN SIEHT: Zwei bis fünf Passanten treffen sich an einem Platz im Bild (Wahrzeichen, Ecke, vor einer Bar, am Kiosk – oder
## einfach dort, wo einer gerade steht), stellen sich im Kreis auf, drehen sich zur Mitte und reden. Immer EINER redet und
## gestikuliert (BreakPoses "chat_talk"), die anderen sehen ihn an (walker.look_point) und wenden sich ihm ein wenig zu; ab und zu
## lacht einer ("laugh"). Der Sprecher wechselt alle SPEAKER_EVERY Sekunden. Nach chat_time geht einer nach dem anderen
## (gestaffelt bis LEAVE_SPREAD) mit einer neuen Besorgung weiter. Ein Vorbeigehender schließt sich ab und zu an (JOIN_*).
##
## REGELN (Plan AP5): höchstens GROUP_MAX Grüppchen, höchstens eines neu je FORM_EVERY. Ort: im Bild (in_view, VIEW_INSIDE),
## PIVOT_RANGE vom Kamera-Pivot, SPACING zum nächsten Grüppchen, nicht im Umkreis einer Schießerei (fight_near, 35 m), nicht
## näher als AGENT_CLEAR an einem Agenten, nicht auf Zebrastreifen oder Fahrbahn. Größe 2–5 (SIZE_WEIGHTS), je Art begrenzt
## (KIND_SIZE). Mitglieder kommen aus CityLife.free_people_near und werden mit claim(p, "groups") gebunden (exklusiv, life_busy).
## RING: Radius RING_BASE + RING_PER·n (höchstens RING_MAX), gleichmäßige Winkel ± SLOT_JITTER – in der Reihenfolge, in der die
## Leute um die Mitte stehen, damit niemand quer durch den Kreis läuft. Ab dem Binden gilt life_hold (kein Bummel, keine eigene
## Wegsuche – auch nicht beim Ankommen); angekommen: resting (Ruhemodus, kein move_and_slide), idle_turn_scale 0 (kein
## Hin-und-her-Drehen), Blick zur Mitte (Tween wie pedestrian._face_street). Das Gespräch beginnt, sobald zwei da sind.
##
## AUFLÖSEN: Panik, Gefecht, Treffer (Lebenspunkte gesunken), Bekehrung, Psycho, controlled (Leichenfund, Diebstahl …) oder ein
## fremder Alarm-Merker an IRGENDEINEM Mitglied → das ganze Grüppchen sofort. Eine Polizeikontrolle (hold_still/hands_up),
## Einsteigen, Aufzug, eine fremde Skriptbahn oder eine Pause löst nur DIESES Mitglied; bleiben weniger als zwei, ist es vorbei.
## Außer Sicht (in_view + OUT_MARGIN): sofort, ohne Staffel – das sieht niemand. Gibt CityLife jemanden von sich aus frei
## (versteckt, Fremdübernahme), ruft es on_released(person).
##
## KOSTEN: Takt TICK (CityLife ruft tick(); bleibt das SELF_TICK_AFTER lang aus, treibt sich der Knoten selbst). Je Takt nur
## Feldvergleiche; Laufbefehle höchstens MOVES_PER_TICK und nur mit walker.path_token() (gemeinsamer Wegsuch-Eimer, eine Abfrage
## je Physikbild). Nie is_navigation_finished – das löste selbst eine Wegsuche aus (~0,7 ms). Eine Pose trägt nur der Sprecher
## (und wer gerade lacht); Zuhörer drehen nur den Kopf.
##
## ZUFALL: eigener Würfel aus LifeSeed (scripts/world/life_seed.gd, per load – Salz SALT), nie randf(): Gleiche Karte + gleicher
## Lebens-Seed = dieselben Grüppchen, soweit die Bildzeiten es zulassen. Fehlt LifeSeed, gilt hash([CITY_SEED, 0, SALT]).
##
## VERTRAG (life_final.md, AP5): Knoten "LifeGroups" unter main/CityLife.
##   func tick(dt: float) -> void ; func on_released(person) -> void
##   func form_now(center: Vector3, size: int, kind: String) -> bool   # ohne Ortsprüfung (Tests, Aufrufer wählt), GROUP_MAX gilt
##   func active_count() -> int
##   var stats := {"groups", "formed", "dissolved", "members", …}
## Fremde Pakete nur dynamisch (get/set/call/has_method): CityLife (claim, release, free_people_near, pois), walker (life_hold,
## resting, look_point, idle_turn_scale, path_token), activity (in_view_i), breaks (fight_near, on_break), LifeSeed. Ohne CityLife
## (Probe, SW2_LIFE=0) gilt ein Rückfall: wache freie Zivilisten aus crowd.awake, Merker life_busy selbst gesetzt.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const BreakPoses = preload("res://scripts/characters/break_poses.gd")

const NODE_NAME := "LifeGroups"
const LIFE_SEED_PATH := "res://scripts/world/life_seed.gd"
const OWNER := "groups"
const BUSY_META := "life_busy"
const AWAY_META := "life_away"
const GROUP_META := "life_group"        # Nummer des Grüppchens an jedem Mitglied (Anzeige, Fehlersuche)
const CHAT_ACTS := ["chat_talk", "laugh"]

const GROUP_MAX := 3
const SPACING := 10.0
const FORM_EVERY := 2.0
const JOIN_TIMEOUT := 20.0
const SALT := 8069
const TICK := 0.25
const SELF_TICK_AFTER := 1.0
const PIVOT_RANGE := Vector2(12.0, 50.0)
const VIEW_INSIDE := -3.0               # Ort mindestens so tief im Bild (in_view-Rand, negativ = innen)
const OUT_MARGIN := 20.0                # so weit außerhalb des Bilds löst sich ein Grüppchen auf
const AGENT_CLEAR := 4.0
const RECRUIT_RADIUS := 35.0
const SIZE_WEIGHTS := [0.35, 0.35, 0.2, 0.1]   # 2, 3, 4, 5 Leute
const SIZE_LIMIT := 5
const KIND_SIZE := {"landmark": Vector2i(3, 5), "corner": Vector2i(2, 3), "bar_front": Vector2i(3, 5), "kiosk": Vector2i(2, 3),
	"street": Vector2i(2, 4)}
## Art des Treffpunkts (POI-Arten von CityLife.pois; "street" = dort, wo einer gerade steht – auch auf freien Karten)
const KIND_WEIGHTS := {"landmark": 0.25, "corner": 0.3, "bar_front": 0.2, "kiosk": 0.1, "street": 0.15}
const POI_MAX := 8
const POOL_MAX := 24                    # so viele freie Leute fragt ein Bildungsversuch ab (Ort und Mitglieder zusammen)
const SPOT_TESTS := 6                   # so viele Treffpunkte prüft ein Versuch höchstens (_spot_ok)
const SPOT_ENOUGH := 4                  # ... ein Platz mit so vielen freien Leuten im selben Block reicht (siehe _find_spot)
const BAR_FRONT_OUT := 1.2              # vor der Bar: Kreismitte so weit von der Front weg (POI facing)
const RING_BASE := 0.75
const RING_PER := 0.18
const RING_MAX := 1.3
const RING_ALONG := 1.25                # Gehweg-Oval: Längs-Halbachse = Radius × das ...
const RING_ACROSS := 0.8                # ... Quer-Halbachse höchstens das (Gehweg ~2,5 m)
const SLOT_JITTER := 0.25
const ARRIVE := 0.7                     # so nah am Platz gilt er als angekommen ...
const ARRIVE_STALLED := 2.5             # ... oder so nah, wenn er STALL_TIME nicht mehr vorankommt (Gedränge im Kreis) ...
const STALL_REACH := 1.6                # ... oder er steht so nah am Oval (Mitte + Längs-Halbachse + das): weiter lässt ihn das Netz nicht
const STALL_SPEED := 0.15
const STALL_TIME := 1.5
const RESEND_STALL := 6.0               # steht er weiter weg so lange still: Laufbefehl einmal neu
const MOVES_PER_TICK := 1
const SPEAKER_EVERY := Vector2(2.5, 5.0)
const LAUGH_CHANCE := 0.12
const LAUGH_SPREAD := 0.5               # so oft lacht ein zweiter Zuhörer mit
const CHAT_TIME := Vector2(35.0, 80.0)
const LEAVE_SPREAD := 8.0
const FACE_TOLERANCE := 0.35
const FACE_TIME := 0.6
const FACE_SPEAKER := 0.3               # Zuhörer wenden sich so weit (Anteil) vom Kreis zum Sprecher
const FACE_JITTER := 0.15
const JOIN_EVERY := 3.0
const JOIN_REACH := 6.0
const JOIN_CHANCE := 0.15
const HEAD_HEIGHT := 1.55               # Kopfhöhe bei 1,8 m Körper (look_point)
const HOLD_FALLBACK := 1.0e6            # Rückfall vor AP1: Wartezeit am Ziel statt life_hold
const ALERT_METAS := ["inspecting", "sweep_scanning", "burning", "hauled_by", "ragdoll", "gib", "gibbed", "dissolving", "storming",
	"peek", "power_crew", "surgery_crew", "lab_fled", "lab_parked", "sunk"]
const FOREIGN_METAS := ["no_respawn", "mission_unit"]

## Mitglied: gebunden und wartet auf den Laufbefehl, unterwegs, da, geht gleich (steht noch, leave_at)
const M_WAIT := 0
const M_WALK := 1
const M_HERE := 2
const M_LEAVE := 3
## Grüppchen: findet sich, redet, löst sich gestaffelt auf
const G_FORM := 0
const G_CHAT := 1
const G_END := 2
## Prüfung eines Mitglieds (_verdict)
const V_OK := 0
const V_SELF := 1
const V_ALL := 2
const V_GONE := 3


class Member:
	var p: Node3D = null
	var id := 0
	var slot := Vector3.ZERO
	var state := 0
	var joined := 0.0
	var last := Vector3.INF
	var still := 0.0
	var health := 0.0
	var leave_at := 0.0
	var moves := 0
	var yaw_off := 0.0
	var tween: Tween = null


class Group:
	var id := 0
	var kind := ""
	var center := Vector3.ZERO
	var radius := 1.0
	var axis_u := Vector3.RIGHT      # längs des Gehwegs
	var axis_v := Vector3.BACK       # quer
	var ra := 1.0                    # Halbachsen des Ovals (längs, quer)
	var rb := 1.0
	var members: Array[Member] = []
	var state := 0
	var born := 0.0
	var until := 0.0
	var speaker: Member = null
	var speaker_until := 0.0
	var join_at := 0.0


var stats := {"groups": 0, "formed": 0, "dissolved": 0, "members": 0, "chatting": 0, "cancelled": 0, "speaker_changes": 0,
	"laughs": 0, "joined": 0, "dropped": 0, "moves": 0, "tick_usec_max": 0, "step_usec_max": 0, "form_usec_max": 0,
	"why": {}}
## Für Tests verstellbar
var chat_time := CHAT_TIME
var form_enabled := true

var _main: Node = null
var _city: Node = null
var _groups: Array[Group] = []
var _of := {}                    # instance_id -> Group
var _rng: RandomNumberGenerator = null
var _time := 0.0
var _dt := TICK
var _form_at := 0.0
var _next_id := 1
var _moves_left := 0
var _since_tick := 0.0
var _self_acc := 0.0
var _pivot := Vector3.INF
var _pool: Array[Node3D] = []   # freie Leute aus dem Takt vor dem Bildungsversuch (siehe _tick)
var _pool_ready := false


func _init() -> void:
	name = NODE_NAME


## Freiwillig: main ausdrücklich setzen (sonst über den Elternknoten gefunden, siehe _ensure).
func setup(main: Node) -> void:
	_main = main
	_city = null
	_ensure()


## Ein Takt (CityLife ruft ihn alle TICK Sekunden).
func tick(dt: float) -> void:
	_since_tick = 0.0
	_self_acc = 0.0
	_tick(dt)


## Ohne tick() von außen (kein CityLife, Probe) treibt sich der Knoten selbst.
func _process(delta: float) -> void:
	_since_tick += delta
	if _since_tick < SELF_TICK_AFTER:
		return
	_self_acc += delta
	if _self_acc >= TICK:
		var dt := _self_acc
		_self_acc = 0.0
		_tick(dt)


func active_count() -> int:
	return _groups.size()


## Grüppchen sofort bilden – ohne Ortsprüfung (der Aufrufer wählt den Platz: Tests, Stadtleben). GROUP_MAX gilt.
func form_now(center: Vector3, size: int, kind: String) -> bool:
	if not _ensure() or _groups.size() >= GROUP_MAX:
		return false
	_pivot = _pivot_pos()
	return _form(center, clampi(size, 2, SIZE_LIMIT), kind if kind != "" else "street")


## CityLife hat diese Person von sich aus freigegeben (versteckt, Fremdübernahme, entfernt): austragen – nicht noch einmal
## release() rufen. Bitte VOR einer neuen Besorgung rufen: Hier fallen Pose, Blickpunkt und Drehsperre weg. War es ein Alarm
## (Panik, Gefecht, Treffer, Bekehrung, controlled), löst sich das ganze Grüppchen auf (die anderen über release()).
func on_released(person) -> void:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return
	var g: Group = _of.get((person as Object).get_instance_id())
	if g == null:
		return
	for m: Member in g.members:
		if m.p == person:
			# CityLife sieht Fremdzugriffe im selben Takt VOR uns: Panik, Gefecht, Treffer … lösen trotzdem das ganze Grüppchen
			var verdict := _verdict(m)
			_why("released")
			_drop(g, m, false)
			if verdict == V_ALL:
				_why("alarm")
				_dissolve(g)
			return


func _exit_tree() -> void:
	# Szenenwechsel oder Abbau: nur unsere eigenen Spuren an noch lebenden Figuren löschen (CityLife geht mit der Szene)
	for g: Group in _groups:
		for m: Member in g.members:
			if m.tween != null and m.tween.is_valid():
				m.tween.kill()
			if m.p != null and is_instance_valid(m.p) and m.p.is_inside_tree() and not m.p.is_queued_for_deletion():
				_clear_marks(m.p, true)
	_groups.clear()
	_of.clear()


# ==============================================================================
#  TAKT
# ==============================================================================

func _tick(dt: float) -> void:
	if not _ensure():
		return
	var t0 := Time.get_ticks_usec()
	_dt = maxf(dt, 0.001)
	_time += dt
	_moves_left = MOVES_PER_TICK
	_pivot = _pivot_pos()
	for g: Group in _groups.duplicate():
		_step(g)
	var t1 := Time.get_ticks_usec()
	stats["step_usec_max"] = maxi(int(stats["step_usec_max"]), t1 - t0)
	if form_enabled and _time >= _form_at and _groups.size() < GROUP_MAX:
		# Zwei Takte: erst die freien Leute abfragen (CityLife läuft dabei über alle Wachen), im nächsten Ort und Mitglieder
		if not _pool_ready:
			_pool = _free_near(_pivot, PIVOT_RANGE.y + RECRUIT_RADIUS, POOL_MAX) if _pivot.is_finite() else _pool
			_pool_ready = true
		else:
			_pool_ready = false
			_form_at = _time + FORM_EVERY
			_try_form(_pool)
			_pool.clear()
		stats["form_usec_max"] = maxi(int(stats["form_usec_max"]), Time.get_ticks_usec() - t1)
	var members := 0
	var chatting := 0
	for g: Group in _groups:
		members += g.members.size()
		if g.state != G_FORM:
			chatting += 1
	stats["groups"] = _groups.size()
	stats["members"] = members
	stats["chatting"] = chatting
	stats["tick_usec_max"] = maxi(int(stats["tick_usec_max"]), Time.get_ticks_usec() - t0)


## main, CityLife und den Würfel finden. LifeGroups hängt unter main/CityLife (Vertrag) – oder direkt unter main (Probe).
func _ensure() -> bool:
	if _main != null and not is_instance_valid(_main):
		_main = null
	if _main == null:
		var parent := get_parent()
		if parent == null:
			return false
		if parent.has_method("claim") and parent.has_method("free_people_near"):
			_city = parent
			_main = parent.get_parent()
		else:
			_main = parent
	if _city != null and not is_instance_valid(_city):
		_city = null
	if _city == null and _main != null:
		var c := _main.get_node_or_null("CityLife")
		if c != null and c.has_method("claim") and c.has_method("free_people_near"):
			_city = c
	if _rng == null:
		_rng = _make_rng()
	return _main != null and _main.get("crowd") != null


## Würfel aus LifeSeed (per load: die Datei gehört einem anderen Paket) – sonst derselbe Hash, den LifeSeed mit Wert 0 bildet.
static func _make_rng() -> RandomNumberGenerator:
	if ResourceLoader.exists(LIFE_SEED_PATH):
		var script: Variant = load(LIFE_SEED_PATH)
		if script is Script and _has_static(script as Script, "rng"):
			var made: Variant = (script as Script).call("rng", SALT)
			if made is RandomNumberGenerator:
				return made
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([Config.CITY_SEED, 0, SALT])
	return rng


static func _has_static(script: Script, method: String) -> bool:
	for info: Dictionary in script.get_script_method_list():
		if str(info.get("name", "")) == method:
			return true
	return false


# ==============================================================================
#  BILDEN
# ==============================================================================

## Ein Versuch je FORM_EVERY. EINE Abfrage der freien Leute (CityLife.free_people_near läuft über alle Wachen, im Takt davor) für
## Ort UND Mitglieder: die nächsten POOL_MAX um den Pivot bis PIVOT_RANGE.y + RECRUIT_RADIUS. claim prüft jeden noch einmal voll.
func _try_form(found: Array[Node3D]) -> void:
	if not _pivot.is_finite():
		return
	var pool: Array[Node3D] = []
	for v: Variant in found:
		if is_instance_valid(v) and _free_light(v):
			pool.append(v as Node3D)
	if pool.size() < 2:
		return
	var kind := _pick_kind()
	var spot := _find_spot(kind, pool)
	if spot.is_empty() and kind != "street":
		spot = _find_spot("street", pool)   # Rückfall: freie Karte, keine passenden Interessenpunkte im Bild
	if spot.is_empty():
		return
	var k: String = spot["kind"]
	var center: Vector3 = spot["center"]
	var axis: Vector3 = spot["axis"]
	var near: Array = []
	for p: Node3D in pool:
		var d := _flat(p.global_position, center)
		if d <= RECRUIT_RADIUS and _same_block(p.global_position, center):
			near.append([d, p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var picks: Array[Node3D] = []
	for entry: Array in near:
		picks.append(entry[1] as Node3D)
	_form(center, _pick_size(k), k, picks, axis)


func _pick_kind() -> String:
	var total := 0.0
	for k: String in KIND_WEIGHTS:
		total += float(KIND_WEIGHTS[k])
	var roll := _rng.randf() * total
	for k: String in KIND_WEIGHTS:
		roll -= float(KIND_WEIGHTS[k])
		if roll <= 0.0:
			return k
	return "street"


func _pick_size(kind: String) -> int:
	var roll := _rng.randf()
	var size := 2
	for i in SIZE_WEIGHTS.size():
		roll -= float(SIZE_WEIGHTS[i])
		if roll <= 0.0:
			size = 2 + i
			break
	var lim: Vector2i = KIND_SIZE.get(kind, Vector2i(2, SIZE_LIMIT))
	return clampi(size, lim.x, lim.y)


## Treffpunkt der Art kind im Bild: {kind, center} oder {}.
## Kandidaten in Würfel-Reihenfolge prüfen, der erste passende gewinnt (höchstens SPOT_TESTS Prüfungen je Versuch).
func _find_spot(kind: String, pool: Array[Node3D]) -> Dictionary:
	var options: Array = []   # [Mitte, Gehweg-Achse]
	if kind == "street":
		for p: Node3D in pool:
			options.append([p.global_position, _walk_axis(p.global_position, p)])
	elif _city != null and _city.has_method("pois"):
		var found: Variant = _city.call("pois", kind, _pivot, PIVOT_RANGE.y, POI_MAX)
		if found is Array:
			for item: Variant in found:
				if not (item is Dictionary):
					continue
				var poi: Dictionary = item
				var pos_v: Variant = poi.get("pos")
				if not (pos_v is Vector3):
					continue
				var center: Vector3 = pos_v
				var axis := Vector3.ZERO
				var f: Variant = poi.get("facing")
				if f is Vector3 and Vector2((f as Vector3).x, (f as Vector3).z).length() > 0.01:
					# POI-facing = Blickrichtung DORT (life_pois: Tür, Fenster, Barfront schauen zur Fassade) – die Straße liegt
					# gegenüber. Für die Gehweg-Achse egal, für den Versatz vor der Bar nicht (sonst rückte die Mitte in die Wand).
					var out := -Vector3((f as Vector3).x, 0.0, (f as Vector3).z).normalized()
					axis = Vector3(-out.z, 0.0, out.x)   # quer zum Blick zur Straße = den Gehweg entlang
					if kind == "bar_front":
						center += out * BAR_FRONT_OUT
				options.append([center, axis])
	# Unter den tauglichen Plätzen der mit den meisten freien Leuten im selben Block (Integration 2026-10-20: der erste taugliche
	# hatte oft nur zwei in Reichweite – fast nur Zweiergrüppchen, eine Gruppe ab drei war in 13–65 % der Stichproben zu sehen).
	# Ein randi je Prüfung wie bisher; ein Platz mit SPOT_ENOUGH Leuten beendet die Suche.
	var tests := 0
	var best := {}
	var best_n := -1
	while not options.is_empty() and tests < SPOT_TESTS:
		var option: Array = options.pop_at(_rng.randi_range(0, options.size() - 1))
		tests += 1
		var spot_center: Vector3 = option[0]
		if not _spot_ok(spot_center):
			continue
		var n := 0
		for p: Node3D in pool:
			if _flat(p.global_position, spot_center) <= RECRUIT_RADIUS and _same_block(p.global_position, spot_center):
				n += 1
		if n > best_n:
			best_n = n
			best = {"kind": kind, "center": spot_center, "axis": option[1]}
			if n >= SPOT_ENOUGH:
				break
	return best


func _spot_ok(center: Vector3) -> bool:
	if not center.is_finite():
		return false
	var d := _flat(center, _pivot)
	if d < PIVOT_RANGE.x or d > PIVOT_RANGE.y or not _in_view(center, VIEW_INSIDE):
		return false
	if Terrain.above_ground(center) <= Config.SIDEWALK_HEIGHT * 0.5:
		return false   # Zebrastreifen bzw. Fahrbahn (wie pedestrian beim Stehenbleiben)
	for g: Group in _groups:
		if _flat(g.center, center) < SPACING:
			return false
	return not _agent_near(center, AGENT_CLEAR) and not _fight_near(center)


## Leute binden, Plätze verteilen (picks: Kandidaten nach Nähe zur Mitte; leer = selbst suchen; axis: Gehweg-Richtung, ZERO =
## die des Nächsten). true = mindestens zwei kommen.
## GEHWEG-OVAL: Ein Gehweg ist zwischen Bordstein und Fassade nur ~2,5 m breit – ein Kreis mit 1,3 m Radius läge halb in der Wand
## und halb auf der Fahrbahn (gemessen: die Leute blieben 2,5–3 m vor solchen Plätzen stehen). Darum ein Oval: längs des Gehwegs
## RING_ALONG × Radius, quer höchstens RING_ACROSS. Wer trotzdem nicht ganz hinkommt, gilt als angekommen, sobald er steht und
## nahe genug am Oval ist (_walk_check, STALL_REACH).
func _form(center: Vector3, size: int, kind: String, picks: Array[Node3D] = [], axis := Vector3.ZERO) -> bool:
	var claimed: Array[Node3D] = []
	if picks.is_empty():
		picks = _free_near(center, RECRUIT_RADIUS, size + 6)
	for p: Node3D in picks:
		if claimed.size() >= size:
			break
		if _same_block(p.global_position, center) and _claim(p):
			claimed.append(p)
	if claimed.size() < 2:
		for p: Node3D in claimed:
			_let_go(p, "")
		return false
	var g := Group.new()
	g.id = _next_id
	_next_id += 1
	g.kind = kind
	g.center = center
	g.born = _time
	g.state = G_FORM
	g.radius = minf(RING_BASE + RING_PER * float(claimed.size()), RING_MAX)
	var u := Vector3(axis.x, 0.0, axis.z)
	if u.length() < 0.01:
		u = _walk_axis(center, claimed[0])
	g.axis_u = u.normalized()
	g.axis_v = Vector3(-g.axis_u.z, 0.0, g.axis_u.x)
	g.ra = g.radius * RING_ALONG
	g.rb = minf(g.radius, RING_ACROSS)
	# Plätze in der Reihenfolge, in der die Leute um die Mitte stehen: Jeder läuft auf seine Seite, keiner quer durch den Kreis
	var pairs: Array = []
	for p: Node3D in claimed:
		pairs.append([_oval_angle(g, p.global_position), p])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var n := pairs.size()
	var base := float(pairs[0][0]) + _rng.randf_range(-SLOT_JITTER, SLOT_JITTER)
	for i in n:
		var angle := base + TAU * float(i) / float(n) + (_rng.randf_range(-SLOT_JITTER, SLOT_JITTER) if i > 0 else 0.0)
		_add_member(g, pairs[i][1] as Node3D, _oval_point(g, angle))
	_groups.append(g)
	stats["formed"] = int(stats["formed"]) + 1
	return true


## Punkt auf dem Gehweg-Oval (Winkel im Oval-Raum: 0 = längs axis_u)
func _oval_point(g: Group, angle: float) -> Vector3:
	return g.center + g.axis_u * cos(angle) * g.ra + g.axis_v * sin(angle) * g.rb


## Winkel eines Punkts im Oval-Raum (Gegenstück zu _oval_point)
func _oval_angle(g: Group, at: Vector3) -> float:
	var rel := at - g.center
	return atan2(rel.dot(g.axis_v) / maxf(g.rb, 0.01), rel.dot(g.axis_u) / maxf(g.ra, 0.01))


## RASTERSTADT: Gehwege laufen um die Blöcke (Config.BLOCK_SPACING). Wer auf einem anderen Block steht, käme nur über einen
## Zebrastreifen – gemessen liefen solche Rekruten 7–11 Wegpunkte lang um die Ecke und kamen nie an. Die freie Karte (main._freeform)
## hat kein Raster: dort gilt das nicht.
func _grid() -> bool:
	return _main != null and not _b(_main, "_freeform")


func _same_block(a: Vector3, b: Vector3) -> bool:
	if not _grid():
		return true
	var s := Config.BLOCK_SPACING
	return roundi(a.x / s) == roundi(b.x / s) and roundi(a.z / s) == roundi(b.z / s)


## Richtung des Gehwegs bei pos: In der Rasterstadt aus der Lage im Block (an der Ost-/Westseite läuft er nach Norden, sonst nach
## Osten) – die Blickrichtung einer Figur taugt nicht, wer vor einem Schaufenster steht, sieht quer dazu. Sonst die Laufrichtung von who.
func _walk_axis(pos: Vector3, who: Node3D) -> Vector3:
	if _grid():
		var s := Config.BLOCK_SPACING
		var local := pos - Vector3(roundf(pos.x / s) * s, 0.0, roundf(pos.z / s) * s)
		return Vector3(0.0, 0.0, 1.0) if absf(local.x) >= absf(local.z) else Vector3(1.0, 0.0, 0.0)
	return _forward(who) if who != null else Vector3.RIGHT


## Waagerechte Blickrichtung der Figur (Laufrichtung, wenn sie geht)
static func _forward(p: Node3D) -> Vector3:
	var v: Variant = p.get("velocity")
	if v is Vector3 and Vector2((v as Vector3).x, (v as Vector3).z).length() > 0.3:
		return Vector3((v as Vector3).x, 0.0, (v as Vector3).z).normalized()
	var f := -p.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


func _add_member(g: Group, p: Node3D, slot: Vector3) -> void:
	var m := Member.new()
	m.p = p
	m.id = p.get_instance_id()
	m.slot = Vector3(slot.x, g.center.y, slot.z)
	m.state = M_WAIT
	m.joined = _time
	m.last = p.global_position
	m.health = _f(p, "health")
	m.yaw_off = _rng.randf_range(-FACE_JITTER, FACE_JITTER)
	g.members.append(m)
	_of[m.id] = g
	p.set_meta(GROUP_META, g.id)
	_hold(p, true)


# ==============================================================================
#  LAUFEN, ANKOMMEN, REDEN
# ==============================================================================

func _step(g: Group) -> void:
	for m: Member in g.members.duplicate():
		var verdict := _verdict(m)
		if verdict == V_ALL:
			_why("alarm")
			_dissolve(g)
			return
		if verdict == V_GONE:
			_why("gone")
			_drop(g, m, false)
		elif verdict == V_SELF:
			_why("taken")
			_drop(g, m, true)
	if g.members.is_empty() or not _in_view(g.center, OUT_MARGIN):
		_why("out_of_view" if not g.members.is_empty() else "empty")
		_dissolve(g)
		return
	for m: Member in g.members.duplicate():
		match m.state:
			M_WAIT:
				_send(g, m)
			M_WALK:
				_walk_check(g, m)
			M_HERE:
				_face(m, _face_goal(g, m), false)
			M_LEAVE:
				if _time >= m.leave_at:
					_drop(g, m, true)
				else:
					_face(m, _face_goal(g, m), false)
	var here := _talkers(g)
	match g.state:
		G_FORM:
			if here.size() >= 2:
				g.state = G_CHAT
				g.until = _time + _rng.randf_range(chat_time.x, chat_time.y)
				g.join_at = _time + JOIN_EVERY
			elif _time - g.born > JOIN_TIMEOUT + 1.0:
				stats["cancelled"] = int(stats["cancelled"]) + 1
				_why("nobody_came")
				_dissolve(g)
				return
		G_CHAT:
			if _time >= g.until or g.members.size() < 2:
				_end(g)
			else:
				_try_join(g)
	if g.state != G_FORM and here.size() < 2 and _walkers(g) == 0:
		_why("alone" if g.state == G_CHAT else "finished")
		_dissolve(g)   # allein übrig: geht auch
		return
	_talk(g, here)


## Laufbefehl zum Platz – nur mit Marke aus dem gemeinsamen Wegsuch-Eimer.
func _send(g: Group, m: Member) -> void:
	if _flat(m.p.global_position, m.slot) <= ARRIVE:
		_arrive(g, m)
		return
	if _moves_left <= 0 or not _path_token(m.p):
		return
	_moves_left -= 1
	m.p.call("move_to", m.slot)
	m.state = M_WALK
	m.still = 0.0
	m.last = m.p.global_position
	m.moves += 1
	stats["moves"] = int(stats["moves"]) + 1


func _walk_check(g: Group, m: Member) -> void:
	var at := m.p.global_position
	var speed := _flat(at, m.last) / _dt if m.last.is_finite() else 1.0
	m.last = at
	m.still = m.still + _dt if speed < STALL_SPEED else 0.0
	var d := _flat(at, m.slot)
	if d <= ARRIVE or (m.still >= STALL_TIME and (d <= ARRIVE_STALLED or _flat(at, g.center) <= g.ra + STALL_REACH)):
		_arrive(g, m)   # am Platz – oder so nah, wie das Netz ihn lässt (Platz in der Wand bzw. auf der Fahrbahn, Gedränge)
	elif _time - m.joined > JOIN_TIMEOUT:
		stats["dropped"] = int(stats["dropped"]) + 1
		_why("late")
		_drop(g, m, true)
	elif m.still >= RESEND_STALL:
		if m.moves < 2:
			m.state = M_WAIT   # steht fern still (Weg verworfen, abgedrängt): einmal neu schicken
		else:
			_why("stuck")      # kommt auch beim zweiten Mal nicht hin (andere Insel, versperrt): nicht bis JOIN_TIMEOUT warten
			_drop(g, m, true)


func _arrive(g: Group, m: Member) -> void:
	m.state = M_HERE
	m.still = 0.0
	_put(m.p, "resting", true)
	_put(m.p, "idle_turn_scale", 0.0)
	_face(m, _face_goal(g, m), true)
	if g.speaker != null and g.speaker != m and is_instance_valid(g.speaker.p):
		_put(m.p, "look_point", _head(g.speaker.p))
	else:
		_put(m.p, "look_point", g.center + Vector3.UP * HEAD_HEIGHT)


## Blickziel: die Mitte – Zuhörer wenden sich ein Stück (FACE_SPEAKER) zum Sprecher.
func _face_goal(g: Group, m: Member) -> Vector3:
	if g.speaker != null and g.speaker != m and is_instance_valid(g.speaker.p):
		return g.center.lerp(g.speaker.p.global_position, FACE_SPEAKER)
	return g.center


## Zum Ziel drehen (weich, Tween). force: auch bei kleiner Abweichung; sonst erst ab FACE_TOLERANCE.
func _face(m: Member, goal: Vector3, force: bool) -> void:
	var p := m.p
	var dir := goal - p.global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		return
	var err := angle_difference(p.rotation.y, atan2(-dir.x, -dir.z) + m.yaw_off)
	if not force and absf(err) < FACE_TOLERANCE:
		return
	if m.tween != null and m.tween.is_valid() and m.tween.is_running():
		return
	m.tween = p.create_tween()
	m.tween.tween_property(p, "rotation:y", p.rotation.y + err, FACE_TIME).set_trans(Tween.TRANS_SINE)


## Sprecher wechseln, Zuhörer sehen ihn an, ab und zu lacht einer.
func _talk(g: Group, here: Array[Member]) -> void:
	if here.size() < 2:
		_silence(g)
		return
	if g.speaker != null and here.has(g.speaker) and _time < g.speaker_until:
		return
	var old: Member = g.speaker if g.speaker != null and is_instance_valid(g.speaker.p) else null
	var options: Array[Member] = []
	for m: Member in here:
		if m != old and BreakPoses.active(m.p) != "laugh":
			options.append(m)
	if options.is_empty():
		g.speaker_until = _time + 1.0
		return
	var next: Member = options[_rng.randi_range(0, options.size() - 1)]
	if old != null and BreakPoses.active(old.p) == "chat_talk":
		BreakPoses.stop(old.p)
	BreakPoses.start(next.p, "chat_talk", {})
	g.speaker = next
	g.speaker_until = _time + _rng.randf_range(SPEAKER_EVERY.x, SPEAKER_EVERY.y)
	stats["speaker_changes"] = int(stats["speaker_changes"]) + 1
	var head := _head(next.p)
	for m: Member in here:
		if m == next:
			_put(m.p, "look_point", _head(old.p) if old != null else g.center + Vector3.UP * HEAD_HEIGHT)
		else:
			_put(m.p, "look_point", head)
			_face(m, _face_goal(g, m), false)
	# Der Satz eben war komisch: ein Zuhörer lacht (nicht der alte Sprecher – der blendet gerade aus), manchmal ein zweiter
	if old != null and _rng.randf() < LAUGH_CHANCE:
		var pool: Array[Member] = []
		for m: Member in here:
			if m != next and m != old:
				pool.append(m)
		var laughs := 1 + (1 if _rng.randf() < LAUGH_SPREAD else 0)
		while laughs > 0 and not pool.is_empty():
			var who: Member = pool.pop_at(_rng.randi_range(0, pool.size() - 1))
			BreakPoses.start(who.p, "laugh", {})
			stats["laughs"] = int(stats["laughs"]) + 1
			laughs -= 1


func _silence(g: Group) -> void:
	if g.speaker != null and is_instance_valid(g.speaker.p) and BreakPoses.active(g.speaker.p) == "chat_talk":
		BreakPoses.stop(g.speaker.p)
	g.speaker = null


## Ein Vorbeigehender in JOIN_REACH schließt sich an (JOIN_CHANCE je JOIN_EVERY), Platz in der größten Lücke des Kreises.
func _try_join(g: Group) -> void:
	if _time < g.join_at:
		return
	g.join_at = _time + JOIN_EVERY
	if _rng.randf() >= JOIN_CHANCE or g.members.size() >= SIZE_LIMIT or _walkers(g) > 0:
		return
	for p: Node3D in _free_near(g.center, JOIN_REACH, 2):
		if _same_block(p.global_position, g.center) and _claim(p):
			_add_member(g, p, _gap_slot(g))
			stats["joined"] = int(stats["joined"]) + 1
			return


func _gap_slot(g: Group) -> Vector3:
	var angles: Array[float] = []
	for m: Member in g.members:
		angles.append(_oval_angle(g, m.slot))
	angles.sort()
	var best := 0.0
	var gap := -1.0
	for i in angles.size():
		var a := angles[i]
		var b := angles[(i + 1) % angles.size()] + (TAU if i + 1 >= angles.size() else 0.0)
		if b - a > gap:
			gap = b - a
			best = a + (b - a) * 0.5
	return _oval_point(g, best)


## Ende des Gesprächs: wer noch unterwegs ist, wird gleich frei; die anderen gehen gestaffelt (LEAVE_SPREAD).
func _end(g: Group) -> void:
	g.state = G_END
	var first := true
	for m: Member in g.members.duplicate():
		if m.state == M_WAIT or m.state == M_WALK:
			_drop(g, m, true)
			continue
		m.state = M_LEAVE
		m.leave_at = _time + (0.0 if first else _rng.randf_range(0.5, LEAVE_SPREAD))
		first = false


func _talkers(g: Group) -> Array[Member]:
	var out: Array[Member] = []
	for m: Member in g.members:
		if m.state == M_HERE or m.state == M_LEAVE:
			out.append(m)
	return out


func _walkers(g: Group) -> int:
	var n := 0
	for m: Member in g.members:
		if m.state == M_WAIT or m.state == M_WALK:
			n += 1
	return n


# ==============================================================================
#  AUFLÖSEN
# ==============================================================================

## Wie steht es um dieses Mitglied? V_OK, V_SELF (nur ihn freigeben), V_ALL (ganzes Grüppchen), V_GONE (nicht mehr unser).
func _verdict(m: Member) -> int:
	if m.p == null or not is_instance_valid(m.p):
		return V_GONE
	var p := m.p
	if not p.is_inside_tree() or p.is_queued_for_deletion() or p.has_meta(AWAY_META):
		return V_GONE
	if _b(p, "is_dead") or _b(p, "is_down"):
		return V_ALL
	if _f(p, "panic_time") > 0.0 or _f(p, "psycho_time") > 0.0 or _f(p, "convert_time") > 0.0 or p.get("in_combat") == true:
		return V_ALL
	var run: Variant = p.get("run_dir")
	if run is Vector3 and (run as Vector3) != Vector3.ZERO:
		return V_ALL
	if p.get("persuaded_by") != null or _f(p, "health") < m.health - 0.01:
		return V_ALL   # bekehrt bzw. getroffen
	if _b(p, "hold_still") or _b(p, "hands_up"):
		return V_SELF  # Polizeikontrolle o. Ä.: nur er
	if _b(p, "controlled"):
		return V_ALL
	for meta: String in ALERT_METAS:
		if p.has_meta(meta):
			return V_ALL
	if _b(p, "displaced") or p.get("in_vehicle") != null or p.get("boarding") != null:
		return V_SELF
	if p.has_method("is_on_script_path") and bool(p.call("is_on_script_path")):
		return V_SELF
	if _on_break(p):
		return V_SELF
	return V_OK


## Grund mitzählen (stats["why"]: alarm, gone, taken, out_of_view, nobody_came, alone, finished, late, released)
func _why(reason: String) -> void:
	var w: Dictionary = stats["why"]
	w[reason] = int(w.get(reason, 0)) + 1


func _dissolve(g: Group) -> void:
	for m: Member in g.members.duplicate():
		_drop(g, m, true)
	_groups.erase(g)
	stats["dissolved"] = int(stats["dissolved"]) + 1


## Mitglied austragen. release: auch bei CityLife freigeben (dann gibt es seine nächste Besorgung); sonst gehört er schon wem anders.
func _drop(g: Group, m: Member, release: bool) -> void:
	g.members.erase(m)
	_of.erase(m.id)
	if g.speaker == m:
		g.speaker = null
	if m.tween != null and m.tween.is_valid():
		m.tween.kill()
	m.tween = null
	if m.p == null or not is_instance_valid(m.p):
		return
	if release:
		_let_go(m.p, "")
	else:
		# Versteckt bzw. übernommen: Haltesperre und Ruhemodus gehören jetzt dem neuen Besitzer – nur unsere Spuren weg
		_clear_marks(m.p, not m.p.has_meta(AWAY_META) and not _b(m.p, "controlled"))


## Freigeben: Spuren weg, Sperre auf, dann CityLife (nächste Besorgung) bzw. Rückfall-Merker weg.
func _let_go(p: Node3D, next_kind: String) -> void:
	_of.erase(p.get_instance_id())
	_clear_marks(p, true)
	if _city != null and is_instance_valid(_city):
		_city.call("release", p, next_kind)
	elif p.has_meta(BUSY_META) and str(p.get_meta(BUSY_META)) == OWNER:
		p.remove_meta(BUSY_META)


## Unsere Spuren an der Figur: Gesprächs-Pose, Blickpunkt, Drehsperre, Nummer; hold = auch Haltesperre und Ruhemodus.
func _clear_marks(p: Node3D, hold: bool) -> void:
	if p.has_meta(GROUP_META):
		p.remove_meta(GROUP_META)
	if CHAT_ACTS.has(BreakPoses.active(p)):
		BreakPoses.stop(p)
	_put(p, "look_point", Vector3.INF)
	_put(p, "idle_turn_scale", 1.0)
	if hold:
		_put(p, "resting", false)
		_hold(p, false)


# ==============================================================================
#  LEUTE
# ==============================================================================

## Freie Leute um pos (nächste zuerst): CityLife.free_people_near, sonst wache freie Zivilisten aus crowd.awake. Beides geht noch
## einmal durch _free (dieselben Regeln, egal woher).
func _free_near(pos: Vector3, radius: float, max_n: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if _city != null and is_instance_valid(_city):
		var found: Variant = _city.call("free_people_near", pos, radius, max_n)
		if found is Array:
			for p: Variant in found:
				if _free_light(p):
					out.append(p as Node3D)
		return out
	var crowd: Variant = _main.get("crowd")
	if not (crowd is Object) or not is_instance_valid(crowd):
		return out
	var awake: Variant = (crowd as Object).get("awake")
	if not (awake is Array):
		return out
	var pairs: Array = []
	for p: Variant in awake:
		if p is Node3D and is_instance_valid(p):
			var d := _flat((p as Node3D).global_position, pos)
			if d <= radius and _free(p):
				pairs.append([d, p])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(max_n, pairs.size()):
		out.append(pairs[i][1] as Node3D)
	return out


## Darf diese Figur in ein Grüppchen? Freier Zivilist oder Arzt auf dem Gehweg, wach, unbewaffnet, ohne Stammplatz, ohne
## fremde Aufgabe (Kontrolle, Pause, Mission, Skriptbahn, versteckt, gebunden).
func _free(p: Variant, city_owned := false) -> bool:
	if not (p is Node3D) or not is_instance_valid(p):
		return false
	var n := p as Node3D
	if not n.is_inside_tree() or n.is_queued_for_deletion() or _of.has(n.get_instance_id()):
		return false
	if n.has_method("set_disguised") or not n.has_method("move_to") or not ("panic_time" in n):
		return false   # Agent bzw. kein Passant
	var role := str(n.get("role"))
	if role != Config.ROLE_CIVILIAN and role != Config.ROLE_DOCTOR:
		return false
	if n.get("asleep") == true or _b(n, "is_dead") or _b(n, "is_down") or _b(n, "controlled"):
		return false
	if _b(n, "hold_still") or _b(n, "hands_up") or n.get("in_combat") == true or _b(n, "displaced"):
		return false
	if _f(n, "panic_time") > 0.0 or _f(n, "psycho_time") > 0.0 or _f(n, "convert_time") > 0.0:
		return false
	if n.get("persuaded_by") != null or n.get("in_vehicle") != null or n.get("boarding") != null:
		return false
	if str(n.get("weapon_name")) != "":
		return false
	var run: Variant = n.get("run_dir")
	if run is Vector3 and (run as Vector3) != Vector3.ZERO:
		return false
	var home: Variant = n.get("home")
	if home is Vector3 and (home as Vector3).is_finite():
		return false   # Stammplatz (Hostess)
	if n.has_meta(AWAY_META) or n.has_meta(GROUP_META) or (n.has_meta(BUSY_META) and not city_owned):
		return false
	for meta: String in ALERT_METAS:
		if n.has_meta(meta):
			return false
	for meta: String in FOREIGN_METAS:
		if n.has_meta(meta):
			return false
	if n.has_method("is_on_script_path") and bool(n.call("is_on_script_path")):
		return false
	var agent: Variant = n.get("nav_agent")
	if agent is NavigationAgent3D and ((agent as NavigationAgent3D).navigation_layers & Config.NAV_LAYER_INTERIOR) != 0:
		return false   # Bewohner/Etagenleute (Gehweg UND Innenraum)
	return not _on_break(n)


## Was CityLife.free_people_near NICHT prüft (dort: wach, frei, ungebunden, kein fremder Zugriff, keine Pause, keine Skriptbahn):
## schon bei uns, unbewaffnet, Arzt/Zivilist, keine Alarm- und Missions-Merker. Spart die volle Prüfung je Kandidat.
func _free_light(p: Variant) -> bool:
	if not (p is Node3D) or not is_instance_valid(p):
		return false
	var n := p as Node3D
	if _of.has(n.get_instance_id()) or n.has_meta(GROUP_META) or n.has_meta(AWAY_META) or str(n.get("weapon_name")) != "":
		return false
	var role := str(n.get("role"))
	if role != Config.ROLE_CIVILIAN and role != Config.ROLE_DOCTOR:
		return false
	for meta: String in ALERT_METAS:
		if n.has_meta(meta):
			return false
	for meta: String in FOREIGN_METAS:
		if n.has_meta(meta):
			return false
	return true


## Binden: volle Prüfung (_free, CityLife-Merker ausgenommen – claim prüft sie selbst), dann CityLife.claim bzw. Rückfall-Merker.
func _claim(p: Node3D) -> bool:
	if _city != null and is_instance_valid(_city):
		return _free_light(p) and _free(p, true) and bool(_city.call("claim", p, OWNER))
	if not _free(p):
		return false
	p.set_meta(BUSY_META, OWNER)
	return true


## Haltesperre: life_hold (AP1) – sonst (vor dem LOD-Kern) die Wartezeit am Ziel, wie hold_for sie setzt.
func _hold(p: Node3D, on: bool) -> void:
	if "life_hold" in p:
		p.set("life_hold", on)
	elif p.has_method("hold_for"):
		p.call("hold_for", HOLD_FALLBACK if on else 0.0)
	elif "_wait_time" in p:
		p.set("_wait_time", HOLD_FALLBACK if on else 0.0)


## Marke aus dem gemeinsamen Wegsuch-Eimer (walker.path_token, AP1) – sonst wenigstens eine Abfrage je Physikbild.
func _path_token(p: Node3D) -> bool:
	if p.has_method("path_token"):
		return bool(p.call("path_token"))
	if p.has_method("claim_nav_query"):
		return bool(p.call("claim_nav_query"))
	return true


func _on_break(p: Node3D) -> bool:
	var b: Variant = _main.get("breaks") if _main != null else null
	return b is Object and is_instance_valid(b) and (b as Object).has_method("on_break") and bool((b as Object).call("on_break", p))


# ==============================================================================
#  UMGEBUNG
# ==============================================================================

func _pivot_pos() -> Vector3:
	var rig: Variant = _main.get("camera_rig") if _main != null else null
	if rig is Node3D and is_instance_valid(rig):
		return (rig as Node3D).global_position
	return Vector3.INF


## Im Bild (activity.in_view_i, AP1; margin < 0 = so tief innen)? Rückfall: Kreis um den Pivot (camera_radius).
func _in_view(pos: Vector3, margin: float) -> bool:
	var act: Variant = _main.get("activity") if _main != null else null
	if act is Object and is_instance_valid(act):
		var a := act as Object
		if a.has_method("in_view_i"):
			return bool(a.call("in_view_i", pos, margin))
		if a.has_method("camera_radius") and _pivot.is_finite():
			return _flat(pos, _pivot) <= float(a.call("camera_radius")) + margin
	return _pivot.is_finite() and _flat(pos, _pivot) <= 60.0 + margin


func _agent_near(pos: Vector3, reach: float) -> bool:
	var squad: Variant = _main.get("squad")
	if not (squad is Object) or not is_instance_valid(squad):
		return false
	var agents: Variant = (squad as Object).get("agents")
	if not (agents is Array):
		return false
	for a: Variant in agents:
		if a is Node3D and is_instance_valid(a) and _flat((a as Node3D).global_position, pos) < reach:
			if not (a as Node3D).has_method("is_alive") or bool((a as Node3D).call("is_alive")):
				return true
	return false


## Schießerei in der Nähe (breaks.fight_near bzw. police_response.fight_near, 35 m)?
func _fight_near(pos: Vector3) -> bool:
	for field: String in ["breaks", "police_response"]:
		var node: Variant = _main.get(field)
		if node is Object and is_instance_valid(node) and (node as Object).has_method("fight_near"):
			return bool((node as Object).call("fight_near", pos))
	return false


func _head(p: Node3D) -> Vector3:
	var h := _f(p, "body_height")
	return p.global_position + Vector3.UP * HEAD_HEIGHT * (h / 1.8 if h > 0.5 else 1.0)


## Feld setzen, wenn es das gibt (look_point, resting, idle_turn_scale stammen aus AP1 – ohne sie bleibt alles beim Alten).
static func _put(p: Object, field: String, value: Variant) -> void:
	if field in p:
		p.set(field, value)


static func _b(p: Object, field: String) -> bool:
	var v: Variant = p.get(field)
	return v is bool and bool(v)


static func _f(p: Object, field: String) -> float:
	var v: Variant = p.get(field)
	return float(v) if v is float or v is int else 0.0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
