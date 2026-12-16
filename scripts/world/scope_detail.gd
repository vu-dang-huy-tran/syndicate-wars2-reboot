extends Node
## scope_detail.gd – ZIELFERNROHR (2026-11-25): DETAILS AM ZIEL (Vertrag S/zielfernrohr/VERTRAG.md §5.3, Befund 6; Trupp AUGENHOEHE).
## level_of_detail.gd begrenzt die Sichtweite von Kleinkram nach Abstand zur Kamera (80/110/150 m, Leuchtschriften 110 m) – aus der
## Vogelperspektive unsichtbar, im Fernrohr bei 10× auf 120 m aber fehlen dann Kisten, Schilder, Laternenköpfe und Leuchtschrift.
## Dieses Modul hebt die Sichtweiten NUR im Blickkeil an:
##   * IM HINTERGRUND (ab SCOPE_SORT_DELAY_MS nach world_ready, höchstens SCOPE_SORT_PER_FRAME je Bild, dazu eine Zeitschranke)
##     wird das Register von level_of_detail.gd (Instanz-IDs + Grund-Sichtweiten, nie Knoten) in Zellen zu SCOPE_CELL m sortiert –
##     nach der Mitte der Hülle in Weltkoordinaten (daran misst Godot die Sichtweite). Später angehängte Einträge (Etagenbau)
##     sortiert es ebenso nach.
##   * IM VISIER ab SCOPE_MIN_MAG (Zielraste): Zellen im Keil – halber Winkel = halbes waagerechtes FOV + SCOPE_WEDGE_EXTRA_DEG, bis
##     ScopeState.fade_begin – bekommen visibility_range_end = min(Grund × k, fade_begin) mit k = clamp(Vergrößerung, 1, SCOPE_K_MAX).
##     Zellen, die den Keil verlassen, bekommen den Grundwert. Gesucht wird alle SCOPE_SEARCH_FRAMES Bilder oder sofort bei einer
##     Drehung > SCOPE_SEARCH_TURN_DEG bzw. neuem k. Geändert werden höchstens SCOPE_CHANGES_PER_FRAME Knoten je Bild (Warteschlange,
##     Zellen nahe dem Fokus zuerst).
##   * BEIM ZURÜCKSCHALTEN (Flanke world true -> false, im Schwarz der Iris) bekommen alle angehobenen Knoten ihren Grundwert,
##     höchstens SCOPE_RESTORE_PER_FRAME je Bild, der Rest in den Folgebildern. Freigegebene Knoten (instance_from_id null) überspringt es.
## Ohne Fernrohr arbeitet es nur beim einmaligen Einsortieren (zeitlich gedeckelt) und prüft sonst je Bild zwei Zahlen.
## Messhinweis (Test): stats() (Hebungen je Bild = "changes"), count_raised() prüft das ganze Register (nur für Tests, O(n)).

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")

const SCOPE_CELL := 33.0                 # m, Zellenkante
const SCOPE_SORT_DELAY_MS := 5000        # Einsortieren ab so lange nach world_ready
const SCOPE_SORT_PER_FRAME := 2000       # höchstens so viele Registereinträge je Bild ...
const SCOPE_SORT_BUDGET_US := 1200       # ... und nicht länger als das (geprüft alle 64 Einträge)
const SCOPE_MIN_MAG := 1.5               # darunter (1×) keine Hebung
const SCOPE_K_MAX := 4.0                 # Hebungsfaktor höchstens (Leistungs-Leiter Vertrag §9, Stufe 3: 2,5)
const SCOPE_WEDGE_EXTRA_DEG := 3.0       # Keil: halbes waagerechtes FOV + das
const SCOPE_SEARCH_FRAMES := 4           # Keilsuche alle so viele Bilder ...
const SCOPE_SEARCH_TURN_DEG := 2.0       # ... oder sofort ab so viel Drehung
const SCOPE_CHANGES_PER_FRAME := 400     # Knoten-Änderungen je Bild im Visier
const SCOPE_RESTORE_PER_FRAME := 3000    # ... beim Zurückstellen
const _NONE: Array[int] = []

var _main: Node
var _rig: Node3D
var _camera: Camera3D
var _ready_ms := -1          # Zeitpunkt von setup (= world_ready); -1 = noch kein setup
var _sorted := 0             # so viele Registereinträge sind einsortiert
var _cells := {}             # int (Zelle) -> Array[int]: Registerindizes
var _on := false
var _want := {}              # int (Zelle) -> float k (> 1): so soll die Zelle stehen
var _applied := {}           # int (Zelle) -> float k (> 1) so steht sie; -1 = halb umgestellt
var _queue: Array[int] = []  # Zellen, die umzustellen sind (vorn zuerst)
var _queued := {}            # int -> true
var _cur_key := 0            # Zelle, die gerade umgestellt wird ...
var _cur_k := 1.0            # ... auf diesen Faktor (1 = Grundwert) ...
var _cur_pos := -1           # ... ab diesem Index ihrer Liste (-1 = keine)
var _search_frame := -1000000
var _search_look := Vector2.ZERO
var _search_k := -1.0
var _changes := 0            # Knoten-Änderungen in diesem Bild
var _changes_total := 0
var _skipped := 0            # ungültige IDs (freigegeben)


func _init() -> void:
	name = "ScopeDetail"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


## Einmal nach world_ready (SniperScope).
func setup(main: Node, rig: Node3D) -> void:
	_main = main
	_rig = rig
	_camera = null
	if rig != null and is_instance_valid(rig):
		var cam: Variant = rig.get("camera")
		if typeof(cam) == TYPE_OBJECT and is_instance_valid(cam) and cam is Camera3D:
			_camera = cam
	_ready_ms = Time.get_ticks_msec()


func _process(_delta: float) -> void:
	_changes = 0
	var now_on := ScopeState.world and ScopeState.phase != ScopeState.OFF
	if now_on != _on:
		_on = now_on
		if now_on:
			_search_frame = -1000000   # gleich im ersten Bild suchen
		else:
			_release()
	if _on:
		_search_maybe()
		_work(SCOPE_CHANGES_PER_FRAME)
	elif _cur_pos >= 0 or not _queue.is_empty():
		_work(SCOPE_RESTORE_PER_FRAME)
	_sort_step()


## Werte für den Testtreiber.
func stats() -> Dictionary:
	return {"active": _on, "entries": LevelOfDetail.reg_ids.size(), "sorted": _sorted, "cells": _cells.size(),
		"want_cells": _want.size(), "raised_cells": _applied.size(), "queue": _queue.size() + (1 if _cur_pos >= 0 else 0),
		"changes": _changes, "changes_total": _changes_total, "skipped": _skipped}


## NUR FÜR TESTS (läuft über das ganze Register): Wie viele lebende Einträge stehen NICHT auf ihrem Grundwert? Nach dem Austritt 0.
func count_raised() -> int:
	var ids := LevelOfDetail.reg_ids
	var base := LevelOfDetail.reg_range
	var raised := 0
	for i in ids.size():
		var node := instance_from_id(ids[i]) as GeometryInstance3D
		if node != null and not is_equal_approx(node.visibility_range_end, base[i]):
			raised += 1
	return raised


# ------------------------------------------------------------------------------
#  Einsortieren (Hintergrund)
# ------------------------------------------------------------------------------

func _sort_step() -> void:
	if _ready_ms < 0 or Time.get_ticks_msec() - _ready_ms < SCOPE_SORT_DELAY_MS:
		return
	var ids := LevelOfDetail.reg_ids
	var n := ids.size()
	if n < _sorted:
		_reset()   # Register geleert (neue Stadt): alles verwerfen
	if _sorted >= n:
		return
	var base := LevelOfDetail.reg_range
	var cap := ScopeState.fade_begin
	var t0 := Time.get_ticks_usec()
	var stop := mini(n, _sorted + SCOPE_SORT_PER_FRAME)
	while _sorted < stop:
		var i := _sorted
		_sorted += 1
		var node := instance_from_id(ids[i]) as GeometryInstance3D
		if node != null and node.is_inside_tree():
			var at := node.global_transform * node.get_aabb().get_center()
			var key := _key(floori(at.x / SCOPE_CELL), floori(at.z / SCOPE_CELL))
			var list: Array[int]
			if _cells.has(key):
				list = _cells[key]
			else:
				list = []
				_cells[key] = list
			list.append(i)
			# Zelle steht im Visier schon angehoben und wird gerade nicht umgestellt: den Neuen gleich mitnehmen
			if _on and _applied.has(key) and not (key == _cur_key and _cur_pos >= 0):
				var k := float(_applied[key])
				if k > 1.0:
					node.visibility_range_end = maxf(minf(base[i] * k, cap), base[i])
		if (_sorted & 63) == 0 and Time.get_ticks_usec() - t0 > SCOPE_SORT_BUDGET_US:
			break


func _reset() -> void:
	_cells.clear()
	_sorted = 0
	_want.clear()
	_applied.clear()
	_queue.clear()
	_queued.clear()
	_cur_pos = -1


## Zellschlüssel als int (Vertrag §0.2: neue Wörterbücher nur mit int-/String-Schlüsseln).
static func _key(cx: int, cz: int) -> int:
	return (cx + 32768) * 65536 + (cz + 32768)


# ------------------------------------------------------------------------------
#  Keil im Visier
# ------------------------------------------------------------------------------

func _search_maybe() -> void:
	var look := _flat_look()
	var k := _factor()
	var frame := Engine.get_process_frames()
	if frame - _search_frame < SCOPE_SEARCH_FRAMES and is_equal_approx(k, _search_k) \
			and look.dot(_search_look) >= cos(deg_to_rad(SCOPE_SEARCH_TURN_DEG)):
		return
	_search_frame = frame
	_search_look = look
	_search_k = k
	_search(look, k)


## Blickrichtung waagerecht (Kamera, sonst ScopeState.look).
func _flat_look() -> Vector2:
	var look := ScopeState.look
	if _camera != null and is_instance_valid(_camera):
		look = -_camera.global_transform.basis.z
	var flat := Vector2(look.x, look.z)
	return flat.normalized() if flat.length_squared() > 0.000001 else Vector2(0.0, -1.0)


## Hebungsfaktor aus der ZIELRASTE (nicht dem gedämpften Istwert: der wanderte beim Zoomen durch und stellte Zellen mehrfach um).
func _factor() -> float:
	var mags: Array = ScopeState.MAGS
	var mag := float(mags[clampi(ScopeState.mag_index, 0, mags.size() - 1)])
	if mag < SCOPE_MIN_MAG - 0.001:
		return 1.0
	return clampf(mag, 1.0, SCOPE_K_MAX)


func _search(look: Vector2, k: float) -> void:
	var wanted := PackedInt64Array()   # (Abstand zum Fokus in dm) << 32 | Zellschlüssel: nativ sortiert = nächste zuerst
	if k > 1.0:
		var eye := ScopeState.eye
		var fov := ScopeState.fov
		var aspect := 16.0 / 9.0
		var keep_width := false
		if _camera != null and is_instance_valid(_camera):
			eye = _camera.global_position
			fov = _camera.fov
			keep_width = _camera.keep_aspect == Camera3D.KEEP_WIDTH
			var size := _camera.get_viewport().get_visible_rect().size
			if size.y > 0.0:
				aspect = size.x / size.y
		# Beim Zoomen wandert das FOV noch: das weitere von Ist und Ziel nehmen
		var target_fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(ScopeState.BASE_FOV * 0.5)) / maxf(_mag_target(), 1.0)))
		var vfov := deg_to_rad(maxf(fov, target_fov))
		var half := (vfov * 0.5 if keep_width else atan(tan(vfov * 0.5) * aspect)) + deg_to_rad(SCOPE_WEDGE_EXTRA_DEG)
		var reach := ScopeState.fade_begin
		var r_cell := SCOPE_CELL * 0.7072
		var focus := Vector2(ScopeState.focus.x, ScopeState.focus.z)
		var lo_x := floori((eye.x - reach - r_cell) / SCOPE_CELL)
		var hi_x := floori((eye.x + reach + r_cell) / SCOPE_CELL)
		var lo_z := floori((eye.z - reach - r_cell) / SCOPE_CELL)
		var hi_z := floori((eye.z + reach + r_cell) / SCOPE_CELL)
		for cx in range(lo_x, hi_x + 1):
			for cz in range(lo_z, hi_z + 1):
				var key := _key(cx, cz)
				if not _cells.has(key):
					continue
				var center := Vector2((cx + 0.5) * SCOPE_CELL, (cz + 0.5) * SCOPE_CELL)
				var rel := center - Vector2(eye.x, eye.z)
				var d := rel.length()
				if d > reach + r_cell:
					continue
				if d > r_cell:
					var angle := acos(clampf(rel.dot(look) / d, -1.0, 1.0))
					if angle > half + asin(r_cell / d):
						continue
				wanted.append((mini(int(center.distance_to(focus) * 10.0), 0x7FFFFFFF) << 32) | key)
		wanted.sort()
	# Abgleich: Zellen außerhalb zurück, Zellen im Keil (nächste zum Fokus zuerst) angehoben
	var inside := {}
	for code in wanted:
		inside[code & 0xFFFFFFFF] = true
	for key: int in _want.keys():
		if not inside.has(key):
			_set_want(key, 1.0)
	for code in wanted:
		_set_want(code & 0xFFFFFFFF, k)


func _mag_target() -> float:
	var mags: Array = ScopeState.MAGS
	return float(mags[clampi(ScopeState.mag_index, 0, mags.size() - 1)])


# ------------------------------------------------------------------------------
#  Umstellen (Warteschlange)
# ------------------------------------------------------------------------------

func _set_want(key: int, k: float) -> void:
	if k > 1.0:
		_want[key] = k
	else:
		_want.erase(key)
	if key == _cur_key and _cur_pos >= 0:
		if is_equal_approx(k, _cur_k):
			return
		_applied[key] = -1.0   # halb umgestellt: muss ganz neu
		_cur_pos = -1
	if not is_equal_approx(float(_applied.get(key, 1.0)), k):
		_enqueue(key)


func _enqueue(key: int) -> void:
	if not _queued.has(key):
		_queued[key] = true
		_queue.append(key)


## Austritt: alles zurück auf den Grundwert (die Arbeit selbst macht _work, im Schwarz mit SCOPE_RESTORE_PER_FRAME).
func _release() -> void:
	_want.clear()
	if _cur_pos >= 0:
		_applied[_cur_key] = -1.0
		_cur_pos = -1
	for key: int in _applied.keys():
		_enqueue(key)


func _work(budget: int) -> void:
	var ids := LevelOfDetail.reg_ids
	var base := LevelOfDetail.reg_range
	var n := ids.size()
	var cap := ScopeState.fade_begin
	var done := 0
	while done < budget:
		if _cur_pos < 0:
			if _queue.is_empty():
				break
			var key: int = _queue.pop_front()
			_queued.erase(key)
			var k := float(_want.get(key, 1.0))
			if is_equal_approx(k, float(_applied.get(key, 1.0))):
				continue
			_cur_key = key
			_cur_k = k
			_cur_pos = 0
		var items: Array[int] = _cells.get(_cur_key, _NONE)
		var count := items.size()
		while _cur_pos < count and done < budget:
			var i := items[_cur_pos]
			_cur_pos += 1
			done += 1
			if i >= n:
				continue
			var node := instance_from_id(ids[i]) as GeometryInstance3D
			if node == null:
				_skipped += 1
				continue
			var r := base[i]
			node.visibility_range_end = maxf(minf(r * _cur_k, cap), r) if _cur_k > 1.0 else r
		if _cur_pos >= count:
			if _cur_k > 1.0:
				_applied[_cur_key] = _cur_k
			else:
				_applied.erase(_cur_key)
			_cur_pos = -1
	_changes += done
	_changes_total += done
