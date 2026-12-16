extends Control
## cutscene_marks.gd – ZIELE IN DER ZWISCHENSEQUENZ (Nutzer 2026-10-28: „im Cutscene markiere die Objectives mit einer coolen
## Animation“). Zeigt eine Einstellung auf etwas, das ein OFFENES Missionsziel nennt – Zielperson, Gegenstand, Objekt, Zone –, rastet
## darauf eine Holo-Markierung ein. Farben wie auf der Minikarte (minimap.GOAL_COLORS: rot töten/zerstören, grün bekehren, orange
## holen/abliefern, weiß Abholpunkt, blau begleiten).
## Gezeichnet in 2D über dem Bild (unter den Letterbox-Balken, cutscene_player legt die Ebene so an), jedes Bild neu per
## unproject_position – folgt Fahrt, Eigenbewegung, Q/E und der Figur selbst; sichtbar auch durch Wände (Thermalsicht der Drohne).
## Zur Einstellung gehört ein Ding, wenn es im Bild liegt und höchstens REACH_MIN bzw. REACH_ZOOM × Kameraabstand vom Pivot entfernt
## (eine Totale markiert nicht die halbe Stadt). Erst wenn die Kamera fast angekommen ist (track settled), mehrere nacheinander (STAGGER).
## ANIMATION je Marke (t = Sekunden seit dem Erscheinen):
##   0,00–0,40  vier Eckwinkel fliegen von weit außen und um 45° gedreht heran, schießen leicht über, Holo-Flackern
##   0,40       EINRASTEN: Winkel blitzen weiß, ein Ping-Ring läuft nach außen, Ton map_lock.wav (Holo-Menü)
##   ab 0,30    ein Segmentring dreht sich um das Ziel, Peilstriche gegenläufig; die Winkel atmen leicht
##   ab 0,40    Führungslinie knickt schräg zur Beschriftung und unterstreicht sie, Funke an der Spitze; Kopfzeile
##              „OBJECTIVE 03 // PERSUADE“ entschlüsselt sich Zeichen für Zeichen, darunter schreibt sich der Zieltext ein
##   ZONE       statt der Winkel ein Bodenring: zieht sich als gestrichelter Kreis auf und dreht, vier Pfeile zeigen hinein,
##              alle PULSE_EVERY s läuft ein Puls nach außen
##   AUSGANG    OUT_TIME: alles weitet sich und verblasst (Schnitt auf etwas anderes, Ende der Sequenz)

const SubtitleStyle = preload("res://scripts/ui/subtitle_style.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")

const LOCK_SOUND := "res://audio/menu/map_lock.wav"
const SOUND_DB := -6.0
const COLORS := {
	"kill": Color(1.0, 0.16, 0.12), "persuade": Color(0.25, 1.0, 0.3), "escort": Color(0.35, 0.65, 1.0),
	"item": Color(1.0, 0.6, 0.15), "deliver": Color(1.0, 0.6, 0.15), "destroy": Color(1.0, 0.16, 0.12),
	"reach": Color(0.75, 1.0, 1.0), "extract": Color(1.0, 1.0, 1.0)}
const VERBS := {"kill": "ELIMINATE", "persuade": "PERSUADE", "escort": "ESCORT", "item": "RECOVER", "deliver": "DELIVER",
	"destroy": "DESTROY", "reach": "REACH", "extract": "REACH"}
const REACH_MIN := 30.0       # so weit vom Pivot zählt ein Ding mindestens zur Einstellung ...
const REACH_ZOOM := 0.6       # ... bei weiten Einstellungen dieser Anteil des Kameraabstands
const EDGE := 24.0            # so weit innerhalb des Bildausschnitts muss ein Ding liegen
const STAGGER := 0.22         # Abstand, in dem mehrere Marken einer Einstellung nacheinander einrasten
const IN_TIME := 0.4
const OUT_TIME := 0.3
const LINE_TIME := 0.3
const FLICKER_TIME := 0.18
const HEAD_SIZE := 11
const TEXT_SIZE := 15
const HEAD_SPACING := 1.6     # Sperrung der Kopfzeile
const HEAD_STEP := 0.028      # je Zeichen der Kopfzeile später entschlüsselt
const TEXT_STEP := 0.011      # Schreibtempo des Zieltexts
const LABEL_WIDTH := 330.0
const LABEL_GAP := 8.0        # Mindestabstand zweier Beschriftungen übereinander
const BOX_MIN := 16.0         # halbe Kantenlänge der Winkel in Pixeln, mindestens ...
const BOX_MAX := 120.0        # ... und höchstens
const RING_POINTS := 48
const PULSE_EVERY := 1.6
const RUNNER_MARKER_LIFT := 0.9   # = mission_runner.MARKER_LIFT (steckt in _object_lift, hier wieder abgezogen)

var bar_height := 0.0         # Höhe JEDES Letterbox-Balkens in Pixeln (cutscene_player._set_bars) – der Bildausschnitt liegt dazwischen

var _runner
var _camera: Camera3D
var _goals: Array[Dictionary] = []   # {"key", "kind", "thing" (unit/item/object/zone), "id", "num", "text", "lift"}
var _live := {}                      # key -> {"goal", "t", "out" (-1 = steht), "anchor", "screen", "half", "ring", "label"}
var _stagger_at := 0.0               # frühester Einrast-Zeitpunkt der nächsten Marke (Uhr _clock)
var _clock := 0.0
var _sound: AudioStream


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	if ResourceLoader.exists(LOCK_SOUND):
		_sound = load(LOCK_SOUND)


## Zu Beginn einer Sequenz: die offenen Ziele der Mission und was sie nennen. Jedes Ding einmal (das erste Ziel, das es nennt, gibt
## Farbe und Text); erledigte Ziele markiert niemand mehr (eine Sequenz mitten in der Mission zeigt nur, was noch zu tun ist).
func setup_goals(runner, camera: Camera3D) -> void:
	_runner = runner
	_camera = camera
	_goals.clear()
	_live.clear()
	_stagger_at = _clock
	queue_redraw()
	var data: Dictionary = runner.data
	var seen := {}
	for i in runner.goals.size():
		var goal: Dictionary = runner.goals[i]
		if bool(goal.get("done", false)):
			continue
		var def: Dictionary = goal["def"]
		var text := MissionData.objective_text(def, data).to_upper()
		for cond: Variant in def.get("when", []):
			if not (cond is Dictionary) or bool((cond as Dictionary).get("not", false)):
				continue
			for entry: Array in _cond_things(cond):
				var key := "%s:%s" % [entry[0], entry[1]]
				if seen.has(key) or not _exists(str(entry[0]), str(entry[1])):
					continue
				seen[key] = true
				var lift := 1.0
				if entry[0] == "object" and runner.has_method("_object_lift"):
					lift = maxf(float(runner._object_lift(str(entry[1]))) - RUNNER_MARKER_LIFT, 0.5)
				_goals.append({"key": key, "thing": str(entry[0]), "id": str(entry[1]), "kind": str(entry[2]), "num": i + 1,
					"text": text, "lift": lift})


## Was eine Bedingung nennt: [[Art, Kennung, Markenart]]
func _cond_things(cond: Dictionary) -> Array:
	var out: Array = []
	match str(cond.get("if", "")):
		MissionData.COND_DEAD:
			out.append(["unit", str(cond.get("unit", "")), "kill"])
		MissionData.COND_PERSUADED:
			out.append(["unit", str(cond.get("unit", "")), "persuade"])
		MissionData.COND_IN_ZONE:
			var who := str(cond.get("who", ""))
			var escort: bool = _runner.units.has(who)
			if escort:
				out.append(["unit", who, "escort"])
			out.append(["zone", str(cond.get("zone", "")), "escort" if escort else "extract"])
		MissionData.COND_TAKEN:
			out.append(["item", str(cond.get("item", "")), "item"])
		MissionData.COND_DELIVERED:
			out.append(["item", str(cond.get("item", "")), "deliver"])
			out.append(["zone", str(cond.get("zone", "")), "deliver"])
		MissionData.COND_DESTROYED, MissionData.COND_DAMAGED:
			out.append(["object", str(cond.get("object", "")), "destroy"])
		MissionData.COND_TOUCHED:
			out.append(["object", str(cond.get("object", "")), "reach"])
	return out


func _exists(thing: String, id: String) -> bool:
	match thing:
		"unit":
			return _runner.units.has(id)
		"item":
			return _runner.items.has(id)
		"zone":
			return _runner.zones.has(id)
		"object":
			return _runner.objects != null and _runner.objects.has_object(id)
	return false


## Jedes Bild der Sequenz: welche Ziele gehören zur Einstellung? pivot/zoom = Blick der Regie, settled = die Kamera ist (fast) da –
## erst dann rasten neue Marken ein. Was nicht mehr dazugehört, blendet aus.
func track(pivot: Vector3, zoom: float, settled: bool) -> void:
	if _camera == null or _goals.is_empty():
		return
	var reach := maxf(REACH_MIN, zoom * REACH_ZOOM)
	var frame := _frame().grow(-EDGE).abs()
	for goal: Dictionary in _goals:
		var key: String = goal["key"]
		var anchor := _anchor(goal)
		var inside := false
		if not anchor.is_empty() and not _camera.is_position_behind(anchor["pos"]):
			var pos: Vector3 = anchor["pos"]
			var flat := Vector2(pos.x - pivot.x, pos.z - pivot.z).length() - float(anchor.get("radius", 0.0))
			inside = flat <= reach and frame.has_point(_project(pos))
		var live: Dictionary = _live.get(key, {})
		if inside and settled and (live.is_empty() or float(live["out"]) >= 0.0):
			var start := maxf(_clock, _stagger_at)
			_stagger_at = start + STAGGER
			_live[key] = {"goal": goal, "t": _clock - start, "out": -1.0, "locked": false}
			set_process(true)
		elif not inside and not live.is_empty() and float(live["out"]) < 0.0:
			live["out"] = 0.0


## Alle Marken ausblenden (Ende der Sequenz)
func clear() -> void:
	for live: Dictionary in _live.values():
		if float(live["out"]) < 0.0:
			live["out"] = 0.0


func _process(delta: float) -> void:
	_clock += delta
	if _live.is_empty():
		set_process(false)
		queue_redraw()
		return
	for key: String in _live.keys():
		var live: Dictionary = _live[key]
		live["t"] = float(live["t"]) + delta
		if float(live["out"]) >= 0.0:
			live["out"] = float(live["out"]) + delta
			if float(live["out"]) >= OUT_TIME:
				_live.erase(key)
				continue
		if not bool(live["locked"]) and float(live["t"]) >= IN_TIME and float(live["out"]) < 0.0:
			live["locked"] = true
			_play_lock()
	queue_redraw()


func _play_lock() -> void:
	if _sound == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = _sound
	player.volume_db = SOUND_DB
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


# ------------------------------------------------------------------------------ Lage

## Weltpunkt eines Ziels: {"pos", "height" (Weltgröße für die Winkel)} bzw. für Zonen {"pos", "radius"}; leer = gerade nicht zu zeigen
## (tot, getragen von einem Agenten, zerstört, versteckt).
func _anchor(goal: Dictionary) -> Dictionary:
	var id: String = goal["id"]
	match str(goal["thing"]):
		"unit":
			var person: Node3D = _runner.unit_node(id)
			if person == null or not person.visible or bool(person.get("is_dead")):
				return {}
			var height := float(person.get("body_height")) if person.get("body_height") != null else 1.8
			return {"pos": person.global_position + Vector3.UP * height * 0.55, "height": height}
		"item":
			var where: Dictionary = _runner.item_position(id)
			if where.is_empty():
				return {}
			var holder = where.get("carrier")
			if holder != null:
				if holder.has_method("set_disguised"):
					return {}   # ein Agent trägt ihn schon
				var tall := float(holder.body_height)
				return {"pos": (where["pos"] as Vector3) + Vector3.UP * tall * 0.55, "height": tall}
			return {"pos": (where["pos"] as Vector3) + Vector3.UP * 0.35, "height": 0.7}
		"object":
			if _runner.objects.is_destroyed(id) or not _runner.objects.is_shown(id):
				return {}
			return {"pos": _runner.objects.position_of(id), "height": float(goal["lift"]) * 2.0}
		"zone":
			var zone: Dictionary = _runner.zones.get(id, {})
			if zone.is_empty():
				return {}
			return {"pos": MissionData.v3(zone.get("pos")) + Vector3.UP * 0.1, "radius": float(zone.get("radius", 6.0))}
	return {}


## Bildpunkt in den Einheiten dieser Ebene (die Kamera kann in einen eigenen SubViewport rendern). Gemessen am Bild der Ebene, nicht an
## size: Die Fläche hat beim ersten Bild der Sequenz noch keine Größe (gemessen: Ausschnitt negativ) – wie _set_bars.
func _project(world: Vector3) -> Vector2:
	var view := _camera.get_viewport().get_visible_rect().size
	var full := get_viewport_rect().size
	var ratio := full / view if view.x > 0.0 and view.y > 0.0 else Vector2.ONE
	return _camera.unproject_position(world) * ratio


## Der sichtbare Bildausschnitt zwischen den Balken
func _frame() -> Rect2:
	var full := get_viewport_rect().size
	return Rect2(0.0, bar_height, maxf(full.x, 1.0), maxf(full.y - bar_height * 2.0, 1.0))


# ------------------------------------------------------------------------------ Zeichnen

func _draw() -> void:
	if _live.is_empty() or _camera == null:
		return
	var frame := _frame()
	# Erst alle Lagen und Beschriftungen bestimmen, dann Beschriftungen entzerren (keine übereinander), dann zeichnen
	var shown: Array[Dictionary] = []
	for live: Dictionary in _live.values():
		var anchor := _anchor(live["goal"])
		if not anchor.is_empty() and not _camera.is_position_behind(anchor["pos"]):
			live["anchor"] = anchor
		if not live.has("anchor"):
			continue   # nie gesehen: nichts zu zeichnen (ein verschwundenes Ziel bleibt dort, wo es zuletzt war, und blendet aus)
		_layout(live, frame)
		shown.append(live)
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["label"] as Rect2).position.y < (b["label"] as Rect2).position.y)
	var floor_y := -INF
	for live: Dictionary in shown:
		var box: Rect2 = live["label"]
		if box.position.y < floor_y:
			box.position.y = floor_y
			live["label"] = box
		floor_y = box.end.y + LABEL_GAP
	for live: Dictionary in shown:
		_draw_mark(live)


## Lage einer Marke im Bild: Mitte, halbe Winkelgröße bzw. Bodenring, und der Kasten der Beschriftung (rechts, am Rand links)
func _layout(live: Dictionary, frame: Rect2) -> void:
	var anchor: Dictionary = live["anchor"]
	var goal: Dictionary = live["goal"]
	var pos: Vector3 = anchor["pos"]
	var center := _project(pos)
	live["screen"] = center
	var right := center
	var top := center
	if anchor.has("radius"):
		var r := float(anchor["radius"])
		var ring := PackedVector2Array()
		var spin := float(live["t"]) * 0.25
		for i in RING_POINTS + 1:
			var a := TAU * float(i) / RING_POINTS + spin
			var p := _project(pos + Vector3(cos(a) * r, 0.0, sin(a) * r))
			ring.append(p)
			if p.x > right.x:
				right = p
			if p.y < top.y:
				top = p
		live["ring"] = ring
		live["half"] = 0.0
		right = Vector2(right.x, top.y)
	else:
		var tall := float(anchor["height"])
		var a := _project(pos + Vector3.UP * tall * 0.5)
		var b := _project(pos - Vector3.UP * tall * 0.5)
		var half := clampf(a.distance_to(b) * 0.55, BOX_MIN, BOX_MAX)
		live["half"] = half
		right = center + Vector2(half, -half)
	var width := _label_width(goal)
	var height := _label_height(goal)
	var at := right + Vector2(26.0, -height - 10.0)
	if at.x + width > frame.end.x - 12.0:
		at.x = (center.x - (right.x - center.x)) - 26.0 - width   # rechts kein Platz: links vom Ziel
		live["left"] = true
	else:
		live["left"] = false
	at.x = clampf(at.x, frame.position.x + 12.0, maxf(frame.end.x - width - 12.0, frame.position.x + 12.0))
	at.y = clampf(at.y, frame.position.y + 8.0, maxf(frame.end.y - height - 8.0, frame.position.y + 8.0))
	live["label"] = Rect2(at, Vector2(width, height))
	live["corner"] = right if not bool(live["left"]) else Vector2(center.x - (right.x - center.x), right.y)


func _draw_mark(live: Dictionary) -> void:
	var goal: Dictionary = live["goal"]
	var t := float(live["t"])
	if t < 0.0:
		return   # gestaffelt: noch nicht dran
	var out := float(live["out"])
	var fade := 1.0 if out < 0.0 else 1.0 - clampf(out / OUT_TIME, 0.0, 1.0)
	var grow := 1.0 if out < 0.0 else 1.0 + 0.6 * clampf(out / OUT_TIME, 0.0, 1.0)
	var alpha := fade
	if t < FLICKER_TIME:
		alpha *= [1.0, 0.25, 0.9, 0.4, 1.0, 0.65][int(t * 33.0) % 6]
	var tint: Color = COLORS.get(str(goal["kind"]), Color.WHITE)
	var flash := clampf(1.0 - absf(t - IN_TIME) / 0.12, 0.0, 1.0)   # Blitz beim Einrasten
	var color := tint.lerp(Color.WHITE, flash * 0.85)
	var center: Vector2 = live["screen"]
	if live.has("ring"):
		_draw_zone(live, t, alpha, grow, color, tint)
	else:
		_draw_brackets(center, float(live["half"]), t, alpha, grow, color, tint)
	_draw_label(live, t, alpha, tint)


## Eckwinkel, Segmentring, Peilstriche, Ping
func _draw_brackets(center: Vector2, half: float, t: float, alpha: float, grow: float, color: Color, tint: Color) -> void:
	var k := clampf(t / IN_TIME, 0.0, 1.0)
	var e := _ease_out_back(k)
	var s := half * lerpf(3.0, 1.0, e) * grow * (1.0 + 0.035 * sin(t * 4.0) * clampf((t - IN_TIME) * 3.0, 0.0, 1.0))
	var angle := lerpf(PI * 0.25, 0.0, e)
	var arm := clampf(s * 0.42, 6.0, 26.0)
	var shade := Color(0.0, 0.0, 0.0, 0.55 * alpha)
	for corner in 4:
		var sx := -1.0 if corner == 0 or corner == 3 else 1.0
		var sy := -1.0 if corner < 2 else 1.0
		var tip := Vector2(sx * s, sy * s)
		var pts := PackedVector2Array([tip - Vector2(0.0, sy * arm), tip, tip - Vector2(sx * arm, 0.0)])
		for i in pts.size():
			pts[i] = center + pts[i].rotated(angle)
		draw_polyline(pts, shade, 4.5, true)
		draw_polyline(pts, Color(color, alpha), 2.0, true)
	# Segmentring: drei Bögen, die sich drehen; vier Peilstriche gegenläufig
	var ring_in := clampf((t - 0.3) / 0.3, 0.0, 1.0)
	if ring_in > 0.0:
		var r := s * 1.38
		var spin := t * 0.7
		for i in 3:
			var a0 := spin + TAU * float(i) / 3.0
			draw_arc(center, r, a0, a0 + deg_to_rad(68.0) * ring_in, 18, Color(tint, 0.55 * alpha * ring_in), 1.6, true)
		var back := -t * 0.45
		for i in 4:
			var a := back + TAU * float(i) / 4.0
			var dir := Vector2(cos(a), sin(a))
			draw_line(center + dir * (r + 4.0), center + dir * (r + 10.0), Color(tint, 0.8 * alpha * ring_in), 1.6, true)
	# Ping beim Einrasten
	var p := (t - IN_TIME) / 0.6
	if p > 0.0 and p < 1.0:
		draw_arc(center, s * lerpf(1.2, 2.8, _ease_out(p)), 0.0, TAU, 40, Color(color, 0.8 * (1.0 - p) * alpha), 1.6, true)
	# Mitte: kleiner Punkt
	draw_circle(center, 2.2, Color(color, 0.9 * alpha * ring_in))


## Bodenring einer Zone: zieht sich gestrichelt auf, dreht (der Drehwinkel steckt schon in den Punkten, _layout), Pfeile hinein, Puls
func _draw_zone(live: Dictionary, t: float, alpha: float, grow: float, color: Color, tint: Color) -> void:
	var ring: PackedVector2Array = live["ring"]
	var center: Vector2 = live["screen"]
	if grow > 1.0:
		for i in ring.size():
			ring[i] = center + (ring[i] - center) * grow
	var drawn := _ease_out(clampf(t / 0.6, 0.0, 1.0))
	var shade := Color(0.0, 0.0, 0.0, 0.45 * alpha)
	var count := ring.size() - 1
	for i in count:
		if float(i) / count > drawn:
			break
		if i % 2 == 0:
			draw_line(ring[i], ring[i + 1], shade, 4.0, true)
			draw_line(ring[i], ring[i + 1], Color(color, alpha), 2.0, true)
		else:
			draw_line(ring[i], ring[i + 1], Color(tint, 0.25 * alpha), 1.0, true)
	# vier Pfeile, die zur Mitte zeigen
	if drawn >= 1.0:
		for q in 4:
			var at := ring[(q * count) / 4]
			var dir := (center - at).normalized()
			var side := Vector2(-dir.y, dir.x)
			var tip := at + dir * 9.0
			draw_polyline(PackedVector2Array([at - side * 6.0, tip, at + side * 6.0]), Color(color, 0.9 * alpha), 2.0, true)
	# Puls nach außen
	var p := fmod(t, PULSE_EVERY) / PULSE_EVERY
	if t > 0.6:
		var pulse := PackedVector2Array()
		for i in range(0, ring.size(), 2):
			pulse.append(center + (ring[i] - center) * lerpf(1.0, 1.35, _ease_out(p)))
		pulse.append(pulse[0])
		draw_polyline(pulse, Color(tint, 0.55 * (1.0 - p) * alpha), 1.4, true)


## Führungslinie, Kopfzeile (entschlüsselt sich), Zieltext (schreibt sich ein), weicher Grund dahinter
func _draw_label(live: Dictionary, t: float, alpha: float, tint: Color) -> void:
	var lt := t - IN_TIME
	if lt <= 0.0:
		return
	var goal: Dictionary = live["goal"]
	var box: Rect2 = live["label"]
	var left := bool(live["left"])
	var head := _head(goal)
	var fh := SubtitleStyle.font("name")
	var ft := SubtitleStyle.font("text")
	var base := box.position.y + HEAD_SIZE
	var under := base + 5.0
	# weicher Grund
	var ground := Rect2(box.position - Vector2(28.0, 12.0), box.size + Vector2(56.0, 24.0))
	draw_texture_rect(SubtitleStyle._band_texture(), ground, false, Color(SubtitleStyle.COL_BAND, 0.6 * alpha * clampf(lt / 0.3, 0.0, 1.0)))
	# Führungslinie: vom Winkel schräg zur Kopfzeile, dann unter ihr entlang
	var corner: Vector2 = live["corner"]
	var elbow := Vector2(box.end.x + 6.0 if left else box.position.x - 6.0, under)
	var end := Vector2(box.position.x if left else box.end.x, under)
	var lp := _ease_out(clampf(lt / LINE_TIME, 0.0, 1.0))
	var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
	var first := clampf(lp * 2.0, 0.0, 1.0)
	var mid := corner.lerp(elbow, first)
	draw_line(corner, mid, shade, 3.5, true)
	draw_line(corner, mid, Color(tint, 0.9 * alpha), 1.5, true)
	var tip := mid
	if lp > 0.5:
		tip = elbow.lerp(end, clampf(lp * 2.0 - 1.0, 0.0, 1.0))
		draw_line(elbow, tip, shade, 3.5, true)
		draw_line(elbow, tip, Color(tint, 0.9 * alpha), 1.5, true)
	if lp < 1.0:
		draw_circle(tip, 2.6, Color(1.0, 1.0, 1.0, alpha))   # Funke an der Spitze
	# Kopfzeile: jedes Zeichen rattert, rastet nacheinander ein und blitzt dabei weiß
	var x := box.position.x
	for i in head.length():
		var ct := lt - 0.08 - i * HEAD_STEP
		if ct < -0.12:
			break
		var ch := head[i] if ct >= 0.0 else SubtitleStyle._scramble_char(i, lt)
		var c := tint.lerp(Color.WHITE, clampf(1.0 - ct / 0.12, 0.0, 1.0)) if ct >= 0.0 else Color(tint, 0.45)
		draw_string(fh, Vector2(x, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, HEAD_SIZE, Color(c, c.a * alpha))
		x += fh.get_string_size(head[i], HORIZONTAL_ALIGNMENT_LEFT, -1, HEAD_SIZE).x + HEAD_SPACING
	# Zieltext: Zeichen für Zeichen, kurz verwürfelt, dann weiß
	var rows := _rows(goal)
	var y := under + 6.0 + TEXT_SIZE
	var n := 0
	var start := 0.08 + head.length() * HEAD_STEP * 0.5
	for row: String in rows:
		var rx := box.position.x
		for i in row.length():
			var ct := lt - start - n * TEXT_STEP
			n += 1
			if ct < 0.0:
				break
			var ch := row[i] if ct >= 0.07 or row[i] == " " else SubtitleStyle._scramble_char(n, lt)
			var c := Color(1.0, 1.0, 1.0).lerp(tint, clampf(1.0 - ct / 0.35, 0.0, 1.0) * 0.6)
			draw_string(ft, Vector2(rx + 1.0, y + 1.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(0.0, 0.0, 0.0, 0.6 * alpha))
			draw_string(ft, Vector2(rx, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(c, alpha))
			rx += ft.get_string_size(row[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		y += TEXT_SIZE + 4.0


func _head(goal: Dictionary) -> String:
	return "OBJECTIVE %02d  //  %s" % [int(goal["num"]), str(VERBS.get(str(goal["kind"]), "TARGET"))]


## Zieltext in Zeilen (gemerkt je Ziel – die Schrift misst nicht jedes Bild neu)
func _rows(goal: Dictionary) -> PackedStringArray:
	if goal.has("rows"):
		return goal["rows"]
	var ft := SubtitleStyle.font("text")
	var rows := PackedStringArray()
	var line := ""
	for word: String in str(goal["text"]).split(" ", false):
		var probe := word if line == "" else line + " " + word
		if line != "" and ft.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x > LABEL_WIDTH:
			rows.append(line)
			line = word
		else:
			line = probe
	if line != "":
		rows.append(line)
	goal["rows"] = rows
	return rows


func _label_width(goal: Dictionary) -> float:
	if goal.has("width"):
		return float(goal["width"])
	var ft := SubtitleStyle.font("text")
	var fh := SubtitleStyle.font("name")
	var head := _head(goal)
	var width := fh.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, HEAD_SIZE).x + head.length() * HEAD_SPACING
	for row: String in _rows(goal):
		width = maxf(width, ft.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x)
	goal["width"] = width
	return width


func _label_height(goal: Dictionary) -> float:
	return HEAD_SIZE + 11.0 + _rows(goal).size() * (TEXT_SIZE + 4.0)


static func _ease_out(k: float) -> float:
	var c := clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - c, 3.0)


## Weich ankommen mit kleinem Überschießen (Einrasten)
static func _ease_out_back(k: float) -> float:
	var c := clampf(k, 0.0, 1.0)
	var s := 1.9
	return 1.0 + (s + 1.0) * pow(c - 1.0, 3.0) + s * pow(c - 1.0, 2.0)
