extends Node
## ug_stage1_driver.gd – ABNAHMETEST ETAPPE 1 (Keller per Aufzug + Untergrund-Ansicht), Testtreiber für ug_boot.gd (UG_DRIVER).
## Spielt den Weg aus final.md §6 „Etappe 1“ mit missions/ug_test.json nach, über die ECHTEN Wege des Spiels:
##   1. Agent 0 wird ins Erdgeschoss von Haus A (stripclub, basement 2) vor die Aufzugtür gesetzt und dort Bild für Bild
##      festgehalten, bis das Haus ihn führt und die Etage samt Kollision steht (vorher fiele er durch).
##   2. Taste F = elevator_control.open_picker(); die Kachel BASEMENT 2 der Tafel (floor_picker) wird „gedrückt“ (ihr
##      pressed-Signal, genau was ein Mausklick auslöst) -> floor_chosen -> elevator_control -> interiors.ride.
##   3. Unten: floor_of 29, is_underground, underground_spaces mit plausibler Box, Schnitt-Globals (bzw. ihr CPU-Abbild
##      UndergroundView.is_cut, falls der Dummy-Renderer Globals nicht zurückgibt), Kamera-Pivot unter 0, Agent steht auf
##      B2 (Höhe über 120 Physikbilder) und läuft 4 m auf der Etagenkarte (squad.move_selected wie ein Kellerklick).
##   4. Zurück zum Aufzug, B1, Erdgeschoss, dann wie ein Bodenklick auf die Straße vor dem Haus.
## Ausgabe: Zeilen „UG_STAGE1 …“, zuletzt „UG_STAGE1 PASS“ oder „UG_STAGE1 FAIL: <Gründe>“; danach beendet er das Spiel.
## Aufruf (Git-Bash, über den Sperr-Läufer):
##   UG_MISSION=res://missions/ug_test.json UG_DRIVER=res://tools/underground_tests/ug_stage1_driver.gd UG_FRAMES=20000 \
##     python -I <scratchpad>/godot_run.py --timeout 600 --log <log> -- --headless \
##       --path . --script res://tools/underground_tests/ug_boot.gd
## Zeitgrenzen zählen PHYSIKBILDER (60 je Spielsekunde) – headless laufen die Bilder ungebremst, die Physik nicht.

const Levels = preload("res://scripts/world/levels.gd")
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")

const WAIT_INTRO_FRAMES := 2400      # so lange auf das Ende des Ladeschirms warten (dann trotzdem weiter)
const PIN_FRAMES := 30               # mindestens so lange am Platz festhalten, auch wenn die Etage schon steht
const RIDE_FRAMES := 600             # 10 s bis floor_changed
const WALK_FRAMES := 900             # 15 s je Laufstück
const STAND_FRAMES := 120            # Stehprobe

var _main: Node
var _bi: Object          # building_interiors
var _ec: Object          # elevator_control
var _agent: Node3D
var _a: Object           # Entry Haus A
var _b: Object           # Entry Haus B
var _bottom := 0.0
var _fails: Array[String] = []
var _state := "wait"
var _frames := 0         # Physikbilder im aktuellen Zustand
var _total := 0
var _pin := Vector3.ZERO
var _arrived := {}       # Ebene -> true (floor_changed des Agenten)
var _y_min := INF
var _y_max := -INF
var _walk_from := Vector3.ZERO
var _walk_to := Vector3.ZERO
var _walk_level := 0
var _walk_max := 0.0
var _walk_wrong_level := false
var _next_after_walk := ""
var _walk_min := 0.0       # so weit muss das Laufstück mindestens tragen (m, waagerecht)
var _ride_target := 0
var _next_after_ride := ""
var _changed_count := 0


func _say(text: String) -> void:
	print("UG_STAGE1 " + text)


func _check(ok: bool, what: String) -> bool:
	if ok:
		_say("ok   " + what)
	else:
		_say("FAIL " + what)
		_fails.append(what)
	return ok


func _goto(state: String) -> void:
	_state = state
	_frames = 0


func _finish() -> void:
	if _fails.is_empty():
		_say("PASS")
	else:
		print("UG_STAGE1 FAIL: " + "; ".join(_fails))
	_goto("done")
	get_tree().quit(0 if _fails.is_empty() else 1)


func _physics_process(_delta: float) -> void:
	_frames += 1
	_total += 1
	match _state:
		"wait":
			_wait_world()
		"pin":
			_pin_agent()
		"ride_wait":
			_ride_wait()
		"at_b2":
			_at_b2()
		"stand":
			_stand()
		"walk":
			_walk()
		"out":
			_walk_out()
		"done":
			pass


# ---------------------------------------------------------------------------------------------------------------------

func _wait_world() -> void:
	_main = get_tree().current_scene
	if _main == null:
		return
	var nav: Variant = _main.get("navigation")
	var interiors: Variant = _main.get("interiors")
	var squad: Variant = _main.get("squad")
	if not (nav is Object) or not (interiors is Object) or not (squad is Object):
		return
	if not bool((nav as Object).call("is_ready")):
		return
	if ((squad as Object).get("agents") as Array).is_empty() or ((interiors as Object).get("entries") as Array).is_empty():
		return
	if _main.get("_intro") != null and _frames < WAIT_INTRO_FRAMES:
		return
	_bi = interiors
	_ec = _main.get("elevator_control")
	_say("world ready after %d physics frames (intro gone: %s)" % [_frames, str(_main.get("_intro") == null)])
	for e: Variant in _bi.get("entries"):
		var o: Object = e
		if String(o.get("type_key")) == "stripclub":
			_a = o
		elif int(o.get("basement_count")) == 0 and _b == null:
			_b = o
	if not _check(_a != null, "house A (stripclub) found"):
		_finish()
		return
	var body: Node3D = _a.get("body")
	var size: Vector3 = _a.get("size")
	_bottom = body.global_position.y - size.y / 2.0
	var stops: Array[int] = _bi.call("lift_stops", _a)
	_say("A floors=%d basements=%d stops=%s bottom=%.2f lift=%s" % [int(_a.get("floor_count")),
		int(_bi.call("basements_of", _a)), str(stops), _bottom, str(not (_a.get("lift") as Dictionary).is_empty())])
	_check(stops.size() >= 3 and stops[0] == 29 and stops[1] == 28 and stops[2] == 0, "lift_stops(A) starts [29, 28, 0]")
	if _b != null:
		var bstops: Array[int] = _bi.call("lift_stops", _b)
		_check(not bstops.has(28) and not bstops.has(29), "house B has no basement stops %s" % str(bstops))
	_check(absf(float(_bi.call("floor_world_y", _a, 29)) - (_bottom - 6.5)) < 0.01, "floor_world_y(A, B2) = bottom - 6.5")
	_check(absf(float(_bi.call("floor_world_y", _a, 28)) - (_bottom - 3.5)) < 0.01, "floor_world_y(A, B1) = bottom - 3.5")
	_bi.connect("floor_changed", _on_floor_changed)
	_bi.connect("underground_changed", func() -> void: _changed_count += 1)
	_agent = ((squad as Object).get("agents") as Array)[0]
	(squad as Object).call("select", 0)
	_pin = _bi.call("lift_spot", _a, 0)
	_say("agent 0 -> A ground floor at %s" % str(_pin))
	_place(_pin)
	_goto("pin")


func _place(at: Vector3) -> void:
	_agent.global_position = at + Vector3(0.0, 0.05, 0.0)
	_agent.set("velocity", Vector3.ZERO)
	_agent.call("move_to", at)


func _pin_agent() -> void:
	var floors: Dictionary = _a.get("floors")
	var level := int(_bi.call("floor_of", _agent))
	var ready: bool = level == 0 and _bi.call("building_of", _agent) == _a and floors.has(0)
	if not ready or _frames < PIN_FRAMES:
		if _frames > 600:
			_check(false, "agent registered on A ground floor (floor_of %d)" % level)
			_finish()
			return
		_agent.global_position = _pin + Vector3(0.0, 0.05, 0.0)
		_agent.set("velocity", Vector3.ZERO)
		return
	_check(true, "agent on A ground floor (y %.2f)" % _agent.global_position.y)
	_start_ride(29, "at_b2")


# --- Aufzug über die Tafel -------------------------------------------------------------------------------------------

func _start_ride(level: int, next: String) -> void:
	_ride_target = level
	_next_after_ride = next
	_arrived.erase(level)
	var picker: Object = _ec.get("floor_picker")
	_ec.call("open_picker")
	if not _check(picker != null and bool(picker.get("visible")), "floor picker opens (F) for ride to %s" % Levels.label(level)):
		_finish()
		return
	var stops: Array = picker.get("_stops")
	var items: Array = picker.get("_items")
	var index := stops.find(level)
	if not _check(index >= 0 and index < items.size() and items[index] != null, "picker has tile %s (stops %s)" % [
			Levels.label(level), str(stops)]):
		_finish()
		return
	var tile: Button = items[index]
	if level == 29:
		var info: Label = picker.get("_info")
		_say("picker tile '%s' info '%s'" % [tile.text, info.text if info != null else "?"])
		_check(tile.text.begins_with("BASEMENT 2"), "tile text BASEMENT 2")
		_check(info != null and info.text.contains("2 BASEMENTS"), "picker footer counts 2 BASEMENTS")
		var accent: Color = tile.get_theme_color("font_color")
		_check(accent.is_equal_approx(Color(0.45, 1.0, 0.6)), "basement tile is green")
	tile.pressed.emit()
	_goto("ride_wait")


func _on_floor_changed(walker: Node3D, _entry, level: int) -> void:
	if walker == _agent:
		_arrived[level] = true


func _ride_wait() -> void:
	if _arrived.has(_ride_target):
		var want_y := float(_bi.call("floor_world_y", _a, _ride_target))
		_say("arrived on %s after %d physics frames, y %.2f (floor %.2f)" % [Levels.label(_ride_target), _frames,
			_agent.global_position.y, want_y])
		_check(int(_bi.call("floor_of", _agent)) == _ride_target, "floor_of == %d after ride" % _ride_target)
		_goto(_next_after_ride)
		return
	if _frames > RIDE_FRAMES:
		_check(false, "ride to %s finished (floor_changed)" % Levels.label(_ride_target))
		_finish()


# --- Unten auf B2 ----------------------------------------------------------------------------------------------------

func _at_b2() -> void:
	if _frames < 45:   # Takt (0,1 s), underground_changed, UndergroundView._rebuild, Aufdecken 0,3 s, Kamera
		return
	var floor_y := float(_bi.call("floor_world_y", _a, 29))
	_check(int(_bi.call("floor_of", _agent)) == 29, "floor_of == 29")
	_check(bool(_bi.call("is_underground", _agent)), "is_underground")
	_check(_changed_count >= 1, "underground_changed fired (%d)" % _changed_count)
	var spaces: Array = _bi.call("underground_spaces")
	if _check(not spaces.is_empty(), "underground_spaces not empty"):
		var s: Dictionary = spaces[0]
		var body: Node3D = _a.get("body")
		var size: Vector3 = _a.get("size")
		var c: Vector3 = s["center"]
		var h: Vector3 = s["half"]
		_say("space %s level %d focus %d center %s half %s floor_y %.2f top_y %.2f" % [s["key"], int(s["level"]),
			int(s["focus"]), str(c), str(h), float(s["floor_y"]), float(s["top_y"])])
		_check(s["entry"] == _a and int(s["level"]) == 29 and int(s["focus"]) == 0, "space is A/B2 with focus 0")
		_check(Vector2(c.x - body.global_position.x, c.z - body.global_position.z).length() < 0.01, "space centred on A")
		_check(absf(h.x - size.x / 2.0) < 0.01 and absf(h.z - size.z / 2.0) < 0.01, "space half = footprint/2")
		_check(absf(float(s["floor_y"]) - floor_y) < 0.01 and absf(float(s["top_y"]) - _bottom) < 0.3,
			"space floor_y/top_y")
		_check(c.y - h.y < floor_y and absf(c.y + h.y - float(s["top_y"])) < 0.01, "space box spans floor..ground")
	# Schnitt-Globals: der Dummy-Renderer gibt sie womöglich nicht zurück -> CPU-Abbild (dieselbe Rechnung wie der Shader)
	var eye: Variant = RenderingServer.global_shader_parameter_get(&"sw2_cut_eye")
	var h0: Variant = RenderingServer.global_shader_parameter_get(&"sw2_cut0_h")
	if eye is Vector4 and h0 is Vector4:
		_check((eye as Vector4).w == 1.0 and (h0 as Vector4).x > 0.0 and (h0 as Vector4).w > 0.0,
			"sw2_cut globals set (eye %s, cut0_h %s)" % [str(eye), str(h0)])
	else:
		_say("globals not readable on this renderer (%s) - checking UndergroundView state instead" % type_string(typeof(eye)))
		var volumes: Array = _view_volumes()
		_check(not volumes.is_empty(), "UndergroundView has an active cut volume (%d)" % volumes.size())
	var body2: Node3D = _a.get("body")
	var above := Vector3(body2.global_position.x, _bottom, body2.global_position.z)
	_check(UndergroundView.is_cut(above), "ground above A is cut (is_cut)")
	_check(not UndergroundView.is_cut(above + Vector3(60.0, 0.0, 60.0)), "ground 60 m away is not cut")
	# Maus: Die Kellerdecke ist nur noch Kollision – die Zielanzeige muss den Agenten im Keller sehen (anwählen, angreifen)
	var hud: Object = _main.get("hud")
	var ti: Object = hud.get("target_info") if hud != null else null
	_check(ti != null and bool(ti.call("camera_sees", _agent.global_position + Vector3.UP)),
		"target_info sees the agent in B2 (camera_sees)")
	# Kamera
	var rig: Node3D = _main.get("camera_rig")
	var abs_y := float(rig.get("pivot_abs_y"))
	var target_y := float(rig.call("_ziel_hoehe"))
	var cam: Camera3D = rig.get("camera")
	_say("camera pivot_abs_y %.2f target %.2f pivot y %.2f camera y %.2f zoom %.2f" % [abs_y, target_y, rig.position.y,
		cam.global_position.y if cam != null else NAN, float(rig.get("distance"))])
	_check(not is_nan(abs_y) and absf(abs_y - floor_y) < 0.01, "camera_rig.pivot_abs_y = B2 floor")
	_check(target_y < -1.0, "camera pivot target below ground (%.2f)" % target_y)
	_check(rig.position.y < 0.0, "camera pivot moving below ground (%.2f)" % rig.position.y)
	_check(cam != null and cam.global_position.y > _bottom + 2.9, "camera itself stays above ground")
	_y_min = INF
	_y_max = -INF
	_goto("stand")


func _view_volumes() -> Array:
	var view: Variant = _main.get("underground_view")
	if not (view is Object):
		return []
	var slots: Variant = (view as Object).get("_slots")
	return slots if slots is Array else []


func _stand() -> void:
	var y := _agent.global_position.y
	_y_min = minf(_y_min, y)
	_y_max = maxf(_y_max, y)
	if _frames < STAND_FRAMES:
		return
	var floor_y := float(_bi.call("floor_world_y", _a, 29))
	_say("stand on B2: y %.2f .. %.2f (floor %.2f, bottom - 6.5 = %.2f)" % [_y_min, _y_max, floor_y, _bottom - 6.5])
	_check(absf(_y_min - floor_y) < 0.35 and absf(_y_max - floor_y) < 0.35, "agent stands on B2 slab, not falling")
	# 4 m auf B2 laufen (wie ein Klick in den gezeigten Keller: snap = false)
	var wanted := _floor_target(29, 4.8)
	if not _check(wanted.is_finite(), "found a B2 floor point >= 4.8 m away"):
		_finish()
		return
	# Der Klickweg von main._handle_move_click: Kamerastrahl durch den Punkt, Bodentreffer als Rückfall, click_target findet
	# den Fußboden des gezeigten Kellers unter dem aufgeschnittenen Boden (snap = false, weil weit unter dem Bodentreffer)
	var rig: Node3D = _main.get("camera_rig")
	var cam: Camera3D = rig.get("camera")
	var from := cam.global_position
	var to := from + (wanted - from).normalized() * 2000.0
	var target: Vector3 = _bi.call("click_target", from, to, Vector3(wanted.x, _bottom, wanted.z))
	_say("click_target through %s -> %s" % [str(wanted), str(target)])
	_check(Vector2(target.x - wanted.x, target.z - wanted.z).length() < 1.0 		and absf(target.y - float(_bi.call("floor_world_y", _a, 29))) < 0.8, "click_target lands on the B2 floor")
	_begin_walk(target, 29, "b2_back", false, 4.0)


## Punkt auf der Navigation einer Etage, mindestens min_d waagerecht vom Agenten entfernt (der weiteste der Suchpunkte,
## falls keiner so weit liegt).
func _floor_target(level: int, min_d: float) -> Vector3:
	var best := Vector3.INF
	var best_d := -1.0
	var p := _agent.global_position
	var pts: Array = _bi.call("floor_points", _a, level, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	pts.append_array(_bi.call("free_spots", _a, level, 12, rng))
	for q: Variant in pts:
		if not (q is Vector3):
			continue
		var d := Vector2((q as Vector3).x - p.x, (q as Vector3).z - p.z).length()
		if d >= min_d and d <= min_d + 3.0:
			return q
		if d > best_d:
			best_d = d
			best = q
	return best


func _begin_walk(target: Vector3, level: int, next: String, snap: bool, min_move := 0.0) -> void:
	_walk_from = _agent.global_position
	_walk_min = min_move
	_walk_to = target
	_walk_level = level
	_walk_max = 0.0
	_walk_wrong_level = false
	_y_min = INF
	_y_max = -INF
	_next_after_walk = next
	_say("walk on %s from %s to %s (%.1f m)" % [Levels.label(level), str(_walk_from), str(target),
		Vector2(target.x - _walk_from.x, target.z - _walk_from.z).length()])
	var squad: Object = _main.get("squad")
	squad.call("move_selected", target, snap, true)
	_goto("walk")


func _walk() -> void:
	var p := _agent.global_position
	_walk_max = maxf(_walk_max, Vector2(p.x - _walk_from.x, p.z - _walk_from.z).length())
	_y_min = minf(_y_min, p.y)
	_y_max = maxf(_y_max, p.y)
	if int(_bi.call("floor_of", _agent)) != _walk_level:
		_walk_wrong_level = true
	var left := Vector2(p.x - _walk_to.x, p.z - _walk_to.z).length()
	if left > 0.8 and _frames < WALK_FRAMES:
		return
	var floor_y := float(_bi.call("floor_world_y", _a, _walk_level))
	var want := Vector2(_walk_to.x - _walk_from.x, _walk_to.z - _walk_from.z).length()
	_say("walk done after %d frames: moved %.2f m of %.2f, left %.2f, y %.2f .. %.2f" % [_frames, _walk_max, want, left,
		_y_min, _y_max])
	_check(left <= 0.8, "reached walk target on %s (left %.2f m)" % [Levels.label(_walk_level), left])
	if _walk_min > 0.0:
		_check(_walk_max >= _walk_min, "walked at least %.1f m on %s (%.2f m)" % [_walk_min, Levels.label(_walk_level), _walk_max])
	_check(not _walk_wrong_level, "stayed on %s while walking" % Levels.label(_walk_level))
	_check(absf(_y_min - floor_y) < 0.35 and absf(_y_max - floor_y) < 0.35, "walked on the slab (no fall)")
	match _next_after_walk:
		"b2_back":
			_begin_walk(_bi.call("lift_spot", _a, 29), 29, "ride_b1", false)
		"ride_b1":
			_start_ride(28, "at_b1")
		_:
			_finish()


# --- B1, Erdgeschoss, hinaus -----------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	# Zustände ohne Physikbezug (an Ankunftsfolgen gekoppelt)
	match _state:
		"at_b1":
			if _frames < 30:
				return
			var floor_y := float(_bi.call("floor_world_y", _a, 28))
			_check(int(_bi.call("floor_of", _agent)) == 28, "floor_of == 28 on B1")
			_check(absf(_agent.global_position.y - floor_y) < 0.35, "agent on B1 slab (y %.2f, floor %.2f)" % [
				_agent.global_position.y, floor_y])
			var spaces: Array = _bi.call("underground_spaces")
			_check(not spaces.is_empty() and int((spaces[0] as Dictionary)["level"]) == 28, "underground space now B1")
			_start_ride(0, "at_g")
		"at_g":
			if _frames < 30:
				return
			_check(int(_bi.call("floor_of", _agent)) == 0, "floor_of == 0 back on the ground floor")
			_check(not bool(_bi.call("is_underground", _agent)), "not underground on G")
			_check((_bi.call("underground_spaces") as Array).is_empty(), "no underground space on G")
			var rig: Node3D = _main.get("camera_rig")
			_check(is_nan(float(rig.get("pivot_abs_y"))), "camera pivot_abs_y back to NAN")
			# hinaus: wie ein Bodenklick (snap = true) auf den Gehweg vor der Haustür
			var body: Node3D = _a.get("body")
			var size: Vector3 = _a.get("size")
			var n: Vector3 = _a.get("door_normal")
			var off := float(_a.get("door_offset"))
			var door := body.global_position + n.cross(Vector3.UP) * off + n * (size.z / 2.0 if absf(n.z) > 0.5 else size.x / 2.0)
			var street := door + n * 2.5   # Gehweg (3,5 m breit) vor der Fassade, nicht die Fahrbahn
			street.y = _bottom + 0.1
			_walk_from = _agent.global_position
			_walk_to = street
			_say("walk out through the door %s to the street %s" % [str(door), str(street)])
			var squad: Object = _main.get("squad")
			squad.call("move_selected", street, true, true)
			_goto("out")


func _walk_out() -> void:
	var p := _agent.global_position
	var left := Vector2(p.x - _walk_to.x, p.z - _walk_to.z).length()
	var outside: bool = _bi.call("building_of", _agent) == null and int(_bi.call("floor_of", _agent)) < 0
	if (left > 0.8 or not outside) and _frames < WALK_FRAMES * 2:
		return
	_say("walk out done after %d frames: at %s, left %.2f m, building_of %s, floor_of %d" % [_frames, str(p), left,
		str(_bi.call("building_of", _agent)), int(_bi.call("floor_of", _agent))])
	_check(outside, "agent is outside again")
	_check(left <= 0.8, "agent reached the sidewalk in front of A (left %.2f m)" % left)
	_check(absf(p.y - _bottom) < 1.0, "agent on street level (y %.2f)" % p.y)
	_finish()
