extends RefCounted
## editor_roads.gd – CITY › ROADS (Taste K) auf Freiform-Karten: Straßen frei zeichnen und bearbeiten.
##
## DRAW: Linksklick setzt Punkte, die Kurve dazwischen rundet sich von selbst (zentripetales Catmull-Rom wie im
## CityModel). Endet der Strich auf einer Straße, entsteht eine T-Einmündung, kreuzt er eine, eine Kreuzung; endet er
## im Freien, eine Sackgasse mit Wendeschleife. Doppelklick, ENTER oder Rechtsklick schließt ab, RÜCKTASTE nimmt den
## letzten Punkt zurück, ESC verwirft. STRG = scharfe Ecke, UMSCHALT = 15°-Raster (Weltachsen und Fortsetzung der
## Straße), ALT = kein Einrasten. Ein ganzer Strich ist EIN Rückgängig-Schritt.
## Während ein Strich offen ist, schluckt das Werkzeug Ziffern, Buchstaben, Entf und Rücktaste – sonst wechselte
## eine „3“ mitten im Zeichnen das Werkzeug oder Entf löschte die Auswahl.
##
## EDIT: Klick wählt eine Straße (Formular rechts). Griffe nur an der gewählten und der überfahrenen Straße:
## Quadrat = Kreuzung verschieben (angehängte Häuser rücken mit), Punkt = Kurvenpunkt verschieben, „+“ = Kurvenpunkt
## einfügen. Rechtsklick auf einen Punkt löscht ihn, auf eine Straße die Straße. Eine Kreuzung auf eine andere
## fallen lassen verschmilzt beide. Klick in einen Block wählt seine Füllung (gepflastert, Boden, Rasen).
##
## Prüfung: Die Vorschau färbt sich cyan (gut), gelb (baubar, aber mit Grund) oder rot (nicht baubar). Rot mit zu
## kurzem Abstand zur nächsten Kreuzung bietet MERGE INTO JUNCTION an. Läuft der Strich durch Häuser, fragt der
## Editor mit der Verlustliste – Häuser verschwinden nie stillschweigend.
##
## BREITE (Straßenumbau 2026-10-21, Nutzer: „straßen und gehwege werden breiter … editor anpassen“): Fahrbahn und Gehweg
## sind frei wählbar. DRAW: Tafel NEW STREETS – ALLEY / STREET / AVENUE oder Regler ROAD und SIDEWALKS, gilt für jeden
## neuen Strich (Pinsel road_w / road_walk; STRG+Mausrad bzw. [ ] = Fahrbahn ±1 m), Vorschauband und Ring am Zeiger
## zeigen es sofort. EDIT: gewählte Straße – dieselben Knöpfe und Regler, beim Ziehen live in der Stadt (gedrosselt
## wie ein Griff), zusammen EIN Rückgängig-Schritt. Querschnittsbild in beiden Tafeln (Fassade, Gehweg mit Parkreihe,
## Fahrbahn mit Mittellinie). Alte Karten behalten ihre gespeicherten Maße.

const Config = preload("res://scripts/config.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")

const PRESET := "street"
## Einrasten: an Knoten bis 4 m, an Mittellinien bis halbe Breite + 1 m (Plan)
const SNAP_NODE := 4.0
const SNAP_ROAD_EXTRA := 1.0
const ANGLE_STEP := 15.0
const DOUBLE_MS := 380
const DOUBLE_PX := 8.0
## Vorschau höchstens ~30x je Sekunde, Live-Neubau beim Griffziehen höchstens 10x
const PREVIEW_MS := 33
const DRAG_MS := 100
const HANDLE_PX := 14.0
const MIN_GAP := 1.5
## RED-Regel: Mündungen unter 17,5 m ≈ 29,5 m Knoten zu Knoten (9-m-Straßen) – so weit sucht MERGE INTO JUNCTION
## (= CityModel.MERGE_NODE_DIST = RoadGeometry.NODE_GAP_RED; vorher 26)
const MERGE_REACH := 29.5
## Kartenrand: ±(495 − 10 − 3) m (CityModel.ROAD_BOUND)
const EDGE := 482.0
## Fahrbahnbreite im Editor (Regler, Inspektor): unter 6 m passt kein Wagen mehr in seine Spur (Taxi 3,98 m breit)
const ROAD_W_MIN := 6.0
const ROAD_W_MAX := 16.0
## Gehweg je Seite (= CityModel.WALK_MIN / WALK_MAX)
const WALK_LO := 2.0
const WALK_HI := 8.0
const SIZE_STEP := 0.5
## Querschnitte zum Anklicken: [Name, Fahrbahn, Gehweg je Seite, Erklärung]. STREET = CityModel.PRESETS street.
const SIZES := [
	["ALLEY", 6.0, 3.5, "Narrow old street: 6 m road, 3.5 m sidewalks – big cars barely pass, no curb parking"],
	["STREET", 9.0, 5.5, "Standard: 9 m road (one 4.5 m lane each way), 5.5 m sidewalks with curb parking"],
	["AVENUE", 12.0, 7.0, "Broad street: 12 m road, 7 m sidewalks"],
]
## Breite der gewählten Straße ziehen: Zwischenstände so viel breiter, damit die Straße nicht mitten im Ziehen mit
## einem gleich breiten Nachbarn verheilt (CityModel._heal) und danach beide mitwachsen. Der letzte Stand ist exakt.
const DRAG_NUDGE := 0.003
## Ohne Ziehen (Klick neben den Regler): so lange nach der letzten Änderung gilt sie als fertig
const WIDTH_IDLE_MS := 350
const LAMP_ITEMS := [[0.0, "OFF"], [20.0, "EVERY 20 M"], [30.0, "EVERY 30 M"], [40.0, "EVERY 40 M"]]
const COL_OK := Color(0.35, 0.95, 1.0)
const COL_AMBER := Color(1.0, 0.8, 0.25)
const COL_RED := Color(1.0, 0.3, 0.25)

var editor
var world
var live
var _pts := PackedVector2Array()     # gesetzte Punkte des offenen Strichs
var _sharp := PackedInt32Array()     # Indizes in _pts mit scharfer Ecke
var _cursor := Vector2.INF           # eingerasteter Zeigerpunkt
var _cursor_kind := ""               # "free" | "node" | "road" | "angle"
var _cursor_ref := ""
var _guide: Array = []               # [von, bis] Führungslinie des 15°-Rasters
var _last_press_ms := -100000
var _last_press_at := Vector2.ZERO
var _finished_ms := -100000
var _preview_ms := 0
var _preview_key := ""
var _preview_wait := false
var _check := {}                     # letzte Prüfung {severity, issues, text}
var _drag := {}                      # Griff wird gezogen: {kind, road, node, index, start, moved, p}
var _drag_ms := 0
var _hover := {}                     # Griff oder Straße unter dem Zeiger
var _overlay: MeshInstance3D
var _overlay_key := ""
var _wdrag := {}                     # Breite der gewählten Straße wird gezogen: {road, start: [w, walk], fields, pending, ms}
var _wdrag_ms := 0
var _slider_held := false
var _sel_card_key := ""              # gezeigte Tafel der gewählten Straße (Kennung + Maße)


func _init(mission_editor, editor_world, city_live) -> void:
	editor = mission_editor
	world = editor_world
	live = city_live


# ==============================================================================
#  WERKZEUG-SCHNITTSTELLE (mission_editor fragt zuerst hier)
# ==============================================================================

func busy() -> bool:
	return not _pts.is_empty() or not _drag.is_empty()


func cancel() -> void:
	if not _drag.is_empty():
		_end_drag(false)
	if not _wdrag.is_empty():
		_finish_width()
	_pts.clear()
	_sharp.clear()
	_check = {}
	_guide = []
	_hover = {}
	_cursor = Vector2.INF
	if live != null:
		live.clear_preview()
	_overlay_key = "x"
	if _overlay != null and is_instance_valid(_overlay):
		(_overlay.mesh as ImmediateMesh).clear_surfaces()


func selection() -> Dictionary:
	var sel: Dictionary = editor.selection
	return sel if String(sel.get("type", "")) in ["road", "face"] else {}


func _mode() -> String:
	return String(editor.brush.get("road_mode", "draw"))


func press(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	var now := Time.get_ticks_msec()
	var double := now - _last_press_ms < DOUBLE_MS and screen.distance_to(_last_press_at) < DOUBLE_PX
	_last_press_ms = now
	_last_press_at = screen
	if hit.is_empty():
		return busy()
	var p := _clamp(_flat(hit["pos"]))
	if _pts.is_empty():
		# Zweiter Klick eines Doppelklicks, der schon auf einer Straße geendet hat: nicht gleich neu anfangen
		if now - _finished_ms < DOUBLE_MS:
			return true
		# Griffe der gewählten/überfahrenen Straße gehen in beiden Modi vor
		var handle := _handle_at(screen)
		if not handle.is_empty():
			_begin_drag(handle, p)
			return true
		if _mode() == "edit":
			return _edit_click(p)
	if double and _pts.size() >= 2:
		_finish()
		return true
	var snap := _snap(p, mods)
	var q: Vector2 = snap["p"]
	if _pts.is_empty():
		_pts.append(q)
		_sharp.clear()
		_preview_key = ""
		_update_preview(true)
		_redraw()
		return true
	if q.distance_to(_pts[_pts.size() - 1]) < MIN_GAP:
		return true
	_pts.append(q)
	if mods & KEY_MASK_CTRL:
		_sharp.append(_pts.size() - 1)
	_update_preview(true)
	if _pts.size() >= 2 and String(snap["kind"]) in ["node", "road"]:
		_finish()   # auf einer Straße oder Kreuzung enden = Einmündung
	_redraw()
	return true


func motion(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	if not _drag.is_empty():
		if not hit.is_empty():
			_drag_to(_clamp(_flat(hit["pos"])), screen, mods)
		return true
	if hit.is_empty():
		_cursor = Vector2.INF
		_redraw()
		return busy()
	var p := _clamp(_flat(hit["pos"]))
	if _pts.is_empty() and _mode() == "edit":
		_cursor = p
		_cursor_kind = "free"
		_guide = []
	else:
		var snap := _snap(p, mods)
		_cursor = snap["p"]
		_cursor_kind = String(snap["kind"])
		_cursor_ref = String(snap["ref"])
	if _pts.is_empty():
		_hover = _hover_at(screen, p)
	else:
		_hover = {}
		_update_preview(false)
	_redraw()
	return busy()


func release(_screen: Vector2, _hit: Dictionary, _mods: int) -> bool:
	if not _drag.is_empty():
		_end_drag(true)
		return true
	return true


## Kurzer Rechtsklick: Strich abschließen · Kurvenpunkt löschen · Straße löschen. false = nichts hier (Editor beendet
## dann das Werkzeug wie bei allen Platzier-Werkzeugen).
func right_click(screen: Vector2, hit: Dictionary, _mods: int) -> bool:
	if not _pts.is_empty():
		if _pts.size() >= 2:
			_finish()
		else:
			cancel()
			editor.ui.toast("STREET DROPPED")
		return true
	var handle := _handle_at(screen)
	if not handle.is_empty():
		match String(handle["kind"]):
			"shape":
				_delete_point(String(handle["road"]), int(handle["index"]))
			"node":
				editor.ui.toast("DROP A JUNCTION ONTO ANOTHER TO MERGE THEM · RIGHT-CLICK THE STREET TO DELETE IT",
					EditorTheme.COL_NEUTRAL)
			_:
				pass
		return true
	if hit.is_empty():
		return false
	var road: String = live.road_at(hit["pos"])
	if road != "":
		delete_road(road)
		return true
	return false


func key(event: InputEventKey) -> bool:
	var k := event.keycode
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if not _drag.is_empty():
		if k == KEY_ESCAPE:
			_end_drag(false)
			editor.ui.toast("MOVE CANCELLED")
		return true
	if not _pts.is_empty():
		match k:
			KEY_ESCAPE:
				cancel()
				editor.ui.toast("STREET DROPPED")
				return true
			KEY_ENTER, KEY_KP_ENTER:
				_finish()
				return true
			KEY_BACKSPACE, KEY_DELETE:
				_pop_point()
				return true
		if ctrl:
			if k == KEY_Z:
				_pop_point()
				return true
			return false   # Speichern & Co. dürfen weiter
		# Ziffern und Buchstaben gehören dem Strich (kein Werkzeugwechsel mitten im Zeichnen); F-Tasten nicht
		if (k >= KEY_0 and k <= KEY_9) or (k >= KEY_A and k <= KEY_Z) or k == KEY_SPACE or k == KEY_TAB:
			return true
		return false
	if ctrl:
		return false
	if k == KEY_TAB:
		editor.brush["road_mode"] = "edit" if _mode() == "draw" else "draw"
		editor.ui.refresh_tool()
		editor.ui.toast("ROADS: " + _mode().to_upper())
		return true
	if k == KEY_DELETE or k == KEY_BACKSPACE:
		if get_focus_is_text():
			return false
		var sel := selection()
		if String(sel.get("type", "")) == "road":
			delete_road(String(sel["id"]))
			return true
	return false


func get_focus_is_text() -> bool:
	return editor.get_viewport().gui_get_focus_owner() is LineEdit


## Je Bild: aufgeschobene Vorschau nachholen (Zeiger steht still) und gedrosselten Griff-Neubau abschließen
func process(_delta: float) -> void:
	if _preview_wait and Time.get_ticks_msec() - _preview_ms >= PREVIEW_MS:
		_update_preview(false)
	# Zwischenstände beim Ziehen erst, wenn die Stadt den letzten fertig gebaut hat (sonst finge sie immer neu an)
	if not _drag.is_empty() and bool(_drag.get("pending", false)) and Time.get_ticks_msec() - _drag_ms >= DRAG_MS 			and not live.busy():
		_apply_drag()
	# Breite der gewählten Straße (Regler): Zwischenstand gedrosselt wie ein Griff; ohne Ziehen nach kurzer Ruhe fertig
	if not _wdrag.is_empty():
		var now := Time.get_ticks_msec()
		if bool(_wdrag.get("pending", false)) and now - _wdrag_ms >= DRAG_MS and not live.busy():
			_apply_width(false)
		if not _slider_held and now - int(_wdrag.get("ms", now)) >= WIDTH_IDLE_MS:
			_finish_width()
	# Kamera bewegt sich: Griffe und Bänder behalten ihre Bildschirmbreite
	_redraw()


func cursor_text() -> String:
	return String(cursor_label().get("text", ""))


## Beschriftung am Zeiger: {"pos": Vector3, "text", "color"} oder {}
func cursor_label() -> Dictionary:
	if _cursor == Vector2.INF:
		return {}
	var at := Vector3(_cursor.x, Overlay.y_at(_cursor, 0.0), _cursor.y)
	if not _drag.is_empty():
		var text := "MOVE JUNCTION" if String(_drag["kind"]) == "node" else "MOVE BEND"
		if String(_drag.get("merge", "")) != "":
			text = "DROP = MERGE JUNCTIONS"
		return {"pos": at, "text": text, "color": COL_OK}
	if not _pts.is_empty():
		var pts := _live_points()
		var line: PackedVector2Array = live.sample_stroke(pts, _sharp)
		var lines := PackedStringArray(["STREET · %d M · %s · %s M WIDE" % [roundi(LiveCity.length_of(line)),
			_angle_text(pts), _m(new_width())]])
		var color := _severity_color()
		if String(_check.get("text", "")) != "":
			lines.append(String(_check["text"]).to_upper())
		match _cursor_kind:
			"node":
				lines.append("END AT THIS JUNCTION")
			"road":
				lines.append("END HERE = T-JUNCTION")
		return {"pos": at, "text": "\n".join(lines), "color": color}
	if _mode() == "edit":
		match String(_hover.get("kind", "")):
			"node":
				return {"pos": at, "text": "DRAG = MOVE JUNCTION", "color": COL_OK}
			"shape":
				return {"pos": at, "text": "DRAG = MOVE BEND · RIGHT-CLICK = DELETE", "color": COL_OK}
			"insert":
				return {"pos": at, "text": "DRAG = ADD A BEND", "color": COL_OK}
			"road":
				return {"pos": at, "text": "CLICK = SELECT · RIGHT-CLICK = DELETE", "color": COL_OK}
		var face: int = live.face_at(Vector3(_cursor.x, 0.0, _cursor.y))
		if face >= 0 and live.face_enclosed(face):
			return {"pos": at, "text": "CLICK = BLOCK FILL (%s)" % live.face_fill(_cursor).to_upper(), "color": EditorTheme.COL_CITY}
		return {}
	var size_line := "%s M ROAD · %s M SIDEWALKS" % [_m(new_width()), _m(new_walk())]
	match _cursor_kind:
		"node":
			return {"pos": at, "text": "START AT THIS JUNCTION\n" + size_line, "color": COL_OK}
		"road":
			return {"pos": at, "text": "START ON THIS STREET (T-JUNCTION)\n" + size_line, "color": COL_OK}
	if not _hover.is_empty() and String(_hover.get("kind", "")) != "road":
		return {"pos": at, "text": "DRAG = MOVE", "color": COL_OK}
	return {"pos": at, "text": "CLICK TO START A STREET\n" + size_line, "color": COL_OK}


## Statuszeile links
func status_hint() -> String:
	if not _drag.is_empty():
		return "Drag to move · drop a junction onto another to merge · ESC cancels"
	if not _pts.is_empty():
		return "Click = next point · double-click, ENTER or right-click = finish · BACKSPACE = take back a point · " + \
			"ESC = drop · CTRL = sharp corner · SHIFT = 15° steps · ALT = no snapping"
	if _mode() == "edit":
		return "Click a street to edit it · drag squares (junctions) and dots (bends) · + adds a bend · " + \
			"right-click deletes · click inside a block for its fill · TAB = DRAW"
	return "Click on the ground to start a street · end on a street = T-junction · cross one = crossing · " + \
		"CTRL+wheel or [ ] = road width · right-click a street deletes it · TAB = EDIT"


## STRG+Mausrad bzw. [ ]: Fahrbahn der NEUEN Straßen ±1 m (DRAW). Die Tafel baut der Editor danach neu.
func scale_brush(factor: float) -> bool:
	if _mode() != "draw" or not _wdrag.is_empty():
		return false
	var w := new_width() + (1.0 if factor > 1.0 else -1.0)
	set_new_size(w, new_walk())
	editor.ui.toast("NEW STREETS: %s M ROAD · %s M SIDEWALKS" % [_m(new_width()), _m(new_walk())], EditorTheme.COL_NEUTRAL)
	return true


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _flat(p: Variant) -> Vector2:
	return Vector2((p as Vector3).x, (p as Vector3).z) if p is Vector3 else Vector2.ZERO


func _clamp(p: Vector2) -> Vector2:
	return p.clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE))


## Einrasten: Knoten vor Straße vor 15°-Raster. ALT schaltet alles ab.
func _snap(p: Vector2, mods: int) -> Dictionary:
	_guide = []
	if mods & KEY_MASK_ALT:
		return {"p": p, "kind": "free", "ref": ""}
	var node: String = live.node_near(p, SNAP_NODE)
	if node != "":
		return {"p": live.node_pos(node), "kind": "node", "ref": node}
	var road: Dictionary = live.road_near(p, SNAP_ROAD_EXTRA)
	if not road.is_empty():
		return {"p": road["point"], "kind": "road", "ref": String(road.get("id", ""))}
	if (mods & KEY_MASK_SHIFT) and not _pts.is_empty():
		var last := _pts[_pts.size() - 1]
		var v := p - last
		if v.length() > 0.5:
			var angle := rad_to_deg(v.angle())
			var best := snappedf(angle, ANGLE_STEP)
			if _pts.size() >= 2:
				# auch relativ zur Fortsetzung des letzten Stücks (diagonale Straßen weiterführen)
				var prev := rad_to_deg((last - _pts[_pts.size() - 2]).angle())
				var rel := prev + snappedf(angle - prev, ANGLE_STEP)
				if absf(angle_difference(deg_to_rad(angle), deg_to_rad(rel))) < absf(angle_difference(deg_to_rad(angle), deg_to_rad(best))):
					best = rel
			var dir := Vector2.from_angle(deg_to_rad(best))
			var q := last + dir * v.length()
			_guide = [last - dir * 25.0, last + dir * (v.length() + 25.0)]
			return {"p": _clamp(q), "kind": "angle", "ref": ""}
	return {"p": p, "kind": "free", "ref": ""}


## Punkte des Strichs samt Zeiger (für Vorschau und Beschriftung)
func _live_points() -> PackedVector2Array:
	var pts := _pts.duplicate()
	if _cursor != Vector2.INF and (pts.is_empty() or _cursor.distance_to(pts[pts.size() - 1]) >= MIN_GAP):
		pts.append(_cursor)
	return pts


func _angle_text(pts: PackedVector2Array) -> String:
	var n := pts.size()
	if n < 2:
		return "0°"
	var cur := pts[n - 1] - pts[n - 2]
	if n < 3:
		# erstes Stück: Kompasskurs (0° = Norden, im Uhrzeigersinn)
		return "HEADING %d°" % posmod(roundi(rad_to_deg(atan2(cur.x, -cur.y))), 360)
	var prev := pts[n - 2] - pts[n - 3]
	return "TURN %d°" % absi(roundi(rad_to_deg(prev.angle_to(cur))))


func _update_preview(force: bool) -> void:
	if _pts.is_empty():
		live.clear_preview()
		_check = {}
		_preview_wait = false
		return
	var pts := _live_points()
	var key := var_to_str(pts) + var_to_str(_sharp)
	if key == _preview_key and not force:
		_preview_wait = false
		return
	if not force and Time.get_ticks_msec() - _preview_ms < PREVIEW_MS:
		_preview_wait = true
		return
	_preview_wait = false
	_preview_ms = Time.get_ticks_msec()
	_preview_key = key
	if pts.size() >= 2:
		_check = live.preview_stroke(pts, _sharp, PRESET, _fields())
	else:
		live.clear_preview()
		_check = {}


func _pop_point() -> void:
	if _pts.is_empty():
		return
	_pts.remove_at(_pts.size() - 1)
	var keep := PackedInt32Array()
	for i in _sharp:
		if i < _pts.size():
			keep.append(i)
	_sharp = keep
	if _pts.is_empty():
		cancel()
		editor.ui.toast("STREET DROPPED")
		return
	_update_preview(true)
	_redraw()


## Strich abschließen: Prüfung, Häuser im Weg, dann EIN Rückgängig-Schritt. merge = MERGE INTO JUNCTION gewählt:
## CityModel lässt neue Kreuzungen nahe an vorhandenen Knoten IN diese laufen (die rote Prüfung entfällt dann).
func _finish(merge := false) -> void:
	_last_press_ms = -100000
	if _pts.size() < 2:
		editor.ui.toast("CLICK A SECOND POINT – A STREET NEEDS TWO", EditorTheme.COL_NEUTRAL)
		return
	var pts := _pts.duplicate()
	var sharp := _sharp.duplicate()
	var check: Dictionary = live.preview_stroke(pts, sharp, PRESET, _fields())
	_check = check
	if String(check.get("severity", "ok")) == "red" and not merge:
		var target := _merge_target(pts, check)
		var options: Array = []
		if not target.is_empty():
			options.append({"text": "MERGE INTO JUNCTION", "call": func() -> void: _finish(true),
				"color": EditorTheme.COL_CIVILIAN})
		editor.ui.choice("THIS STREET CAN'T BE BUILT", String(check.get("text", "")).to_upper() +
			"\nBACKSPACE takes back the last point · ESC drops the street.", options, "KEEP DRAWING")
		return
	var ids: PackedStringArray = live.houses_in_corridor(pts, sharp, _half_width())
	if not ids.is_empty():
		var loss: Dictionary = live.losses(ids, editor.data)
		var n := int(loss["buildings"])
		var text := "%d BUILDING%s · %d UNIT%s · %d ACCESS" % [n, "" if n == 1 else "S", int(loss["units"]),
			"" if int(loss["units"]) == 1 else "S", int(loss["access"])]
		editor.ui.choice("STREET RUNS THROUGH BUILDINGS", text + "\nRemove them and build the street – or keep " +
			"drawing and go around them. Units inside stay where they are.", [
			{"text": "REMOVE %d BUILDING%s" % [n, "" if n == 1 else "S"], "call": func() -> void: _commit(pts, sharp, ids, merge),
				"color": EditorTheme.COL_HOSTILE}], "KEEP DRAWING")
		return
	_commit(pts, sharp, PackedStringArray(), merge)


func _commit(pts: PackedVector2Array, sharp: PackedInt32Array, remove_ids: PackedStringArray, merge := false) -> void:
	var made: Array = []
	var fields := _fields()
	editor.city_edit("Draw street", func(model) -> void:
		for id in remove_ids:
			model.remove_house(id)
		made.append(model.connect_stroke(pts, sharp, PRESET, SNAP_NODE, merge, fields)))
	var amber := String(_check.get("severity", "")) == "amber"
	var reason := String(_check.get("text", ""))
	_pts.clear()
	_sharp.clear()
	_check = {}
	# Das Band bleibt liegen, bis die echten Kacheln stehen (die Stadt zieht sie über ein paar Bilder nach)
	live.clear_preview(true)
	_finished_ms = Time.get_ticks_msec()
	var result: Dictionary = made[0] if not made.is_empty() and made[0] is Dictionary else {}
	var new_roads: Variant = result.get("roads", PackedStringArray())
	var length := roundi(LiveCity.length_of(live.sample_stroke(pts, sharp)))
	var text := "STREET BUILT · %d M" % length
	if not remove_ids.is_empty():
		text += " · %d BUILDING%s REMOVED" % [remove_ids.size(), "" if remove_ids.size() == 1 else "S"]
	if amber and reason != "":
		editor.ui.toast(text + " · NOTE: " + reason.to_upper(), EditorTheme.COL_NEUTRAL)
	else:
		editor.ui.toast(text + " · CLICK TO START THE NEXT ONE · CTRL+Z UNDOES")
	if (new_roads is PackedStringArray or new_roads is Array) and new_roads.size() > 0:
		editor.select({"type": "road", "id": String(new_roads[new_roads.size() - 1])}, false)
	_overlay_key = ""
	_redraw()


## Welche Kreuzung beim roten Mündungsabstand die Einmündung übernehmen kann: {"end": 0|1, "node": id} oder {}
func _merge_target(pts: PackedVector2Array, check: Dictionary) -> Dictionary:
	var ends: Array[Vector2] = [pts[0], pts[pts.size() - 1]]
	for issue: Variant in check.get("issues", []):
		if issue is Dictionary and String((issue as Dictionary).get("severity", "")) == "red":
			var id := String((issue as Dictionary).get("id", ""))
			if live.nodes().has(id):
				var q: Vector2 = live.node_pos(id)
				var end := 0 if ends[0].distance_to(q) <= ends[1].distance_to(q) else 1
				if ends[end].distance_to(q) <= MERGE_REACH:
					return {"end": end, "node": id}
	var best := {}
	var best_d := MERGE_REACH
	for end in 2:
		var near: String = live.node_near(ends[end], MERGE_REACH)
		if near == "":
			continue
		var d: float = ends[end].distance_to(live.node_pos(near))
		if d > SNAP_NODE and d < best_d:
			best_d = d
			best = {"end": end, "node": near}
	return best


## Halbe Breite NEUER Straßen samt Gehweg (Häuser im Weg, Vorschaukante)
func _half_width() -> float:
	return new_width() * 0.5 + new_walk()


# ==============================================================================
#  BREITE (Fahrbahn und Gehweg)
# ==============================================================================

## Vorgabe aus CityModel.PRESETS (STREET: 9 m / 5,5 m)
func _preset_w() -> float:
	return float(live.preset(PRESET).get("w", 9.0))


func _preset_walk() -> float:
	var walk: Variant = live.preset(PRESET).get("walk", Vector2(5.5, 5.5))
	return maxf((walk as Vector2).x, (walk as Vector2).y) if walk is Vector2 else 5.5


## Fahrbahn / Gehweg (je Seite) der NÄCHSTEN Straßen – Pinsel des Werkzeugs, sonst die Vorgabe
func new_width() -> float:
	return clampf(float(editor.brush.get("road_w", _preset_w())), ROAD_W_MIN, ROAD_W_MAX)


func new_walk() -> float:
	return clampf(float(editor.brush.get("road_walk", _preset_walk())), WALK_LO, WALK_HI)


## Querschnitt für CityModel.connect_stroke / preview_stroke
func _fields() -> Dictionary:
	return {"w": new_width(), "walk": Vector2(new_walk(), new_walk())}


## Pinsel umstellen: offener Strich (Band, Prüfung), Ring am Zeiger und Beschriftung folgen sofort
func set_new_size(w: float, walk: float) -> void:
	editor.brush["road_w"] = clampf(snappedf(w, SIZE_STEP), ROAD_W_MIN, ROAD_W_MAX)
	editor.brush["road_walk"] = clampf(snappedf(walk, SIZE_STEP), WALK_LO, WALK_HI)
	if not _pts.is_empty():
		_preview_key = ""
		_update_preview(true)
	_overlay_key = ""
	_redraw()


static func _m(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


## Gehweg, ab dem am Bordstein geparkt wird (CityModel.WALK_PARKING = RoadGraph.PARK_WALK_MIN)
func _park_walk() -> float:
	var cm: Script = live.lib("city_model.gd")
	var v: Variant = cm.get("WALK_PARKING") if cm != null else null
	return float(v) if v != null else 5.0


## Ein Satz zum Querschnitt: „20 m wall to wall · lanes 4.5 m · curb parking both sides“
func _size_text(w: float, walk_l: float, walk_r: float) -> String:
	var park := _park_walk()
	var sides := int(walk_l >= park - 0.01) + int(walk_r >= park - 0.01)
	var parking := "curb parking both sides"
	if sides == 1:
		parking = "curb parking one side"
	elif sides == 0:
		parking = "no curb parking (needs %s m sidewalk)" % _m(park)
	return "%s m wall to wall · lanes %s m · %s" % [_m(w + walk_l + walk_r), _m(w * 0.5), parking]


## Name des Querschnitts (ALLEY / STREET / AVENUE) oder "" für eigene Maße
static func _size_name(w: float, walk_l: float, walk_r: float) -> String:
	for size: Array in SIZES:
		if is_equal_approx(w, float(size[1])) and is_equal_approx(walk_l, float(size[2])) \
				and is_equal_approx(walk_r, float(size[2])):
			return String(size[0])
	return ""


## Gewählte Straße: Breite ziehen. Der erste geänderte Wert öffnet den Schritt (city_drag_begin), Zwischenstände
## laufen gedrosselt über city_drag_step, Loslassen (oder WIDTH_IDLE_MS Ruhe ohne Ziehen) schließt ihn – EIN
## Rückgängig-Schritt. Unverändert zurückgezogen: kein Schritt.
func _width_changed(road_id: String, key: String, value: float) -> void:
	if _wdrag.is_empty():
		var r: Dictionary = live.roads().get(road_id, {})
		if r.is_empty():
			return
		_wdrag = {"road": road_id, "start": [LiveCity._road_w(r), LiveCity._walk(r)], "fields": {}, "pending": false}
		editor.city_drag_begin("Street width")
	var fields: Dictionary = _wdrag["fields"]
	if key == "w":
		fields["w"] = value
	else:
		fields["walk"] = Vector2(value, value)
	_wdrag["pending"] = true
	_wdrag["ms"] = Time.get_ticks_msec()
	if Time.get_ticks_msec() - _wdrag_ms >= DRAG_MS and not live.busy():
		_apply_width(false)


## Zwischenstand (exact = false: um DRAG_NUDGE breiter, damit nichts verheilt) oder Endstand ins Modell
func _apply_width(exact: bool) -> void:
	_wdrag_ms = Time.get_ticks_msec()
	_wdrag["pending"] = false
	var road_id := String(_wdrag["road"])
	var fields: Dictionary = (_wdrag["fields"] as Dictionary).duplicate()
	if fields.is_empty():
		return
	if not exact:
		fields["w"] = float(fields.get("w", float((_wdrag["start"] as Array)[0]))) + DRAG_NUDGE
	var renamed: Array = []
	editor.city_drag_step(func(model) -> void:
		if not model.roads.has(road_id):
			return
		model.update_road(road_id, fields)
		renamed.append(String(model.call("_resolve", road_id)) if model.has_method("_resolve") else road_id))
	if not renamed.is_empty() and String(renamed[0]) != road_id and live.roads().has(String(renamed[0])):
		_wdrag["road"] = String(renamed[0])   # verheilt: die Straße heißt jetzt wie ihr Nachbar
	_overlay_key = ""


func _finish_width() -> void:
	if _wdrag.is_empty():
		return
	var fields: Dictionary = _wdrag["fields"]
	var start: Array = _wdrag["start"]
	var same := (not fields.has("w") or is_equal_approx(float(fields["w"]), float(start[0]))) and \
		(not fields.has("walk") or (fields["walk"] as Vector2).is_equal_approx(start[1]))
	if same:
		_wdrag = {}
		editor.city_drag_end(false)   # zurückgezogen: Schnappschuss weg, Stadt wieder aus der Mission
		_sel_card_key = ""
		return
	_apply_width(true)
	var road_id := String(_wdrag["road"])
	_wdrag = {}
	editor.city_drag_end(true)
	_after_size(road_id)


## Knopf ALLEY / STREET / AVENUE an der gewählten Straße: EIN Rückgängig-Schritt
func _set_road_size(road_id: String, w: float, walk: float) -> void:
	if not live.roads().has(road_id) or not _wdrag.is_empty():
		return
	var renamed: Array = []
	editor.city_edit("Street size", func(model) -> void:
		model.update_road(road_id, {"w": w, "walk": Vector2(walk, walk)})
		renamed.append(String(model.call("_resolve", road_id)) if model.has_method("_resolve") else road_id))
	_after_size(String(renamed[0]) if not renamed.is_empty() else road_id)


## Nach einer Breitenänderung: Auswahl auf die (evtl. verheilte) Straße, Meldung, Tafel neu
func _after_size(road_id: String) -> void:
	if live.roads().has(road_id):
		editor.select({"type": "road", "id": road_id}, false)
	var r: Dictionary = live.roads().get(road_id, {})
	if not r.is_empty():
		var walk := LiveCity._walk(r)
		var walk_text := _m(walk.x) if is_equal_approx(walk.x, walk.y) else "%s/%s" % [_m(walk.x), _m(walk.y)]
		editor.ui.toast("STREET %s: %s M ROAD · %s M SIDEWALKS · CTRL+Z UNDOES" % [road_id, _m(LiveCity._road_w(r)),
			walk_text])
	_sel_card_key = ""


func delete_road(road_id: String) -> void:
	if not live.roads().has(road_id):
		return
	editor.city_edit("Delete street", func(model) -> void: model.remove_road(road_id))
	editor.select({})
	editor.ui.toast("STREET DELETED – CTRL+Z BRINGS IT BACK")


# ==============================================================================
#  BEARBEITEN
# ==============================================================================

func _edit_click(p: Vector2) -> bool:
	var road: String = live.road_at(Vector3(p.x, 0.0, p.y))
	if road != "":
		editor._select_and_inspect({"type": "road", "id": road})
		return true
	var face: int = live.face_at(Vector3(p.x, 0.0, p.y))
	if face >= 0 and live.face_enclosed(face):
		editor._select_and_inspect({"type": "face", "at": [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]})
		return true
	editor.select({})
	return true


## Griffe einer Straße: Kreuzungen (Quadrat), Kurvenpunkte (Punkt), Einfügestellen (+) zwischen den Stützpunkten
func _handles(road_id: String) -> Array:
	var list: Array = []
	var r: Dictionary = live.roads().get(road_id, {})
	if r.is_empty():
		return list
	var a := String(r.get("a", ""))
	var b := String(r.get("b", ""))
	var chain: Array[Vector2] = [live.node_pos(a)]
	var pts := _road_pts(r)
	for i in pts.size():
		list.append({"kind": "shape", "road": road_id, "index": i, "p": pts[i]})
		chain.append(pts[i])
	chain.append(live.node_pos(b))
	for k in chain.size() - 1:
		if chain[k] != Vector2.INF and chain[k + 1] != Vector2.INF and chain[k].distance_to(chain[k + 1]) > 8.0:
			list.append({"kind": "insert", "road": road_id, "index": k, "p": (chain[k] + chain[k + 1]) * 0.5})
	for node: String in [a, b]:
		if live.node_pos(node) != Vector2.INF:
			list.append({"kind": "node", "road": road_id, "node": node, "p": live.node_pos(node)})
	return list


static func _road_pts(r: Dictionary) -> PackedVector2Array:
	var got: Variant = r.get("pts", PackedVector2Array())
	if got is PackedVector2Array:
		return got
	var out := PackedVector2Array()
	if got is Array:
		for p: Variant in got:
			out.append(LiveCity._v2(p))
	return out


static func _road_sharp(r: Dictionary) -> PackedInt32Array:
	var got: Variant = r.get("sharp", PackedInt32Array())
	if got is PackedInt32Array:
		return got
	var out := PackedInt32Array()
	if got is Array:
		for i: Variant in got:
			out.append(int(i))
	return out


## Griff unter dem Zeiger (Bildschirmabstand) an der gewählten oder überfahrenen Straße – Knoten vor Punkt vor +
func _handle_at(screen: Vector2) -> Dictionary:
	var ids: Array[String] = []
	var sel := selection()
	if String(sel.get("type", "")) == "road":
		ids.append(String(sel["id"]))
	# Griffe der überfahrenen Straße nur in EDIT – beim Zeichnen soll ein Klick auf eine Kreuzung dort einen neuen
	# Strich beginnen, nicht die Kreuzung greifen
	var hover_road := String(_hover.get("road", ""))
	if _mode() == "edit" and hover_road != "" and not ids.has(hover_road):
		ids.append(hover_road)
	var camera: Camera3D = editor.cam.camera
	var best := {}
	var best_rank := 99
	var best_d := HANDLE_PX
	for id in ids:
		for h: Dictionary in _handles(id):
			var q: Vector2 = h["p"]
			var at := Vector3(q.x, Overlay.y_at(q, 0.0), q.y)
			if camera.is_position_behind(at):
				continue
			var d := camera.unproject_position(at).distance_to(screen)
			var rank := {"node": 0, "shape": 1, "insert": 2}.get(String(h["kind"]), 3) as int
			if d <= HANDLE_PX and (rank < best_rank or (rank == best_rank and d < best_d)):
				best = h
				best_rank = rank
				best_d = d
	return best


func _hover_at(screen: Vector2, p: Vector2) -> Dictionary:
	var handle := _handle_at(screen)
	if not handle.is_empty():
		return handle
	var road: String = live.road_at(Vector3(p.x, 0.0, p.y))
	return {"kind": "road", "road": road} if road != "" else {}


func _begin_drag(handle: Dictionary, p: Vector2) -> void:
	_drag = handle.duplicate()
	_drag["start"] = p
	_drag["moved"] = false
	_drag["pending"] = false
	_drag["merge"] = ""
	editor.select({"type": "road", "id": String(handle["road"])}, false)


func _drag_to(p: Vector2, _screen: Vector2, mods: int) -> void:
	if not bool(_drag["moved"]):
		if p.distance_to(_drag["start"]) < 0.5:
			return
		_drag["moved"] = true
		var label := {"node": "Move junction", "shape": "Move bend", "insert": "Add bend"}.get(String(_drag["kind"]), "Edit street") as String
		editor.city_drag_begin(label)
		if String(_drag["kind"]) == "insert":
			# Einfügen: neuen Kurvenpunkt anlegen, ab jetzt zieht man IHN
			var road_id := String(_drag["road"])
			var index := int(_drag["index"])
			editor.city_drag_step(func(model) -> void: _insert_point(model, road_id, index, p))
			_drag["kind"] = "shape"
	_drag["merge"] = ""
	var target := p
	if String(_drag["kind"]) == "node" and not (mods & KEY_MASK_ALT):
		var other: String = live.node_near(p, SNAP_NODE)
		if other != "" and other != String(_drag["node"]):
			target = live.node_pos(other)
			_drag["merge"] = other
	_drag["p"] = target
	_drag["pending"] = true
	_cursor = target
	if Time.get_ticks_msec() - _drag_ms >= DRAG_MS and not live.busy():
		_apply_drag()


## Gezogenen Griff ins Modell übernehmen und die Stadt live nachziehen (gedrosselt)
func _apply_drag() -> void:
	_drag_ms = Time.get_ticks_msec()
	_drag["pending"] = false
	if not _drag.has("p"):
		return
	var p: Vector2 = _drag["p"]
	var kind := String(_drag["kind"])
	var road_id := String(_drag["road"])
	# Nur über CityModel-Operationen: die zählen die Revision hoch (Mittellinien, Signaturen, Minikarte)
	if kind == "node":
		var node_id := String(_drag["node"])
		editor.city_drag_step(func(model) -> void: model.move_node(node_id, p))
	elif kind == "shape":
		var index := int(_drag["index"])
		editor.city_drag_step(func(model) -> void:
			var pts := _road_pts(model.roads.get(road_id, {}))
			if index < pts.size():
				pts[index] = p
				model.update_road(road_id, {"pts": pts}))
		if not live.roads().has(road_id):
			_drag = {}   # beim Heilen umbenannt: der Griff gehört zu keiner Straße mehr
	_overlay_key = ""


func _end_drag(commit: bool) -> void:
	var was := _drag
	_drag = {}
	if not bool(was.get("moved", false)):
		# Nur geklickt. DRAW + Kreuzungsgriff: dort einen neuen Strich beginnen (Netz vom Knoten aus weiterzeichnen);
		# sonst ist nur die Straße gewählt
		if _mode() == "draw" and String(was.get("kind", "")) == "node" and commit:
			var at: Vector2 = live.node_pos(String(was["node"]))
			if at != Vector2.INF:
				_pts = PackedVector2Array([at])
				_sharp.clear()
				_preview_key = ""
				_update_preview(true)
		_overlay_key = ""
		return
	if not commit:
		editor.city_drag_end(false)
		return
	if bool(was.get("pending", false)) or was.has("p"):
		_drag = was
		_apply_drag()
		_drag = {}
	var merge := String(was.get("merge", ""))
	if merge != "" and String(was.get("kind", "")) == "node":
		var drop := String(was["node"])
		editor.city_drag_step(func(model) -> void: model.merge_nodes(merge, drop))
		editor.ui.toast("JUNCTIONS MERGED")
	editor.city_drag_end(true)
	_overlay_key = ""


func _insert_point(model, road_id: String, index: int, p: Vector2) -> void:
	var r: Dictionary = model.roads.get(road_id, {})
	if r.is_empty():
		return
	var pts := _road_pts(r)
	pts.insert(clampi(index, 0, pts.size()), p)
	var sharp := PackedInt32Array()
	for i in _road_sharp(r):
		sharp.append(i + 1 if i >= index else i)
	model.update_road(road_id, {"pts": pts, "sharp": sharp})


func _delete_point(road_id: String, index: int) -> void:
	editor.city_edit("Delete bend", func(model) -> void:
		var r: Dictionary = model.roads.get(road_id, {})
		var pts := _road_pts(r)
		if index >= pts.size():
			return
		pts.remove_at(index)
		var sharp := PackedInt32Array()
		for i in _road_sharp(r):
			if i != index:
				sharp.append(i - 1 if i > index else i)
		model.update_road(road_id, {"pts": pts, "sharp": sharp}))
	editor.ui.toast("BEND DELETED")


# ==============================================================================
#  ÜBERLAGERUNG (Vorschaulinien und Griffe)
# ==============================================================================

func _severity_color() -> Color:
	match String(_check.get("severity", "ok")):
		"red":
			return COL_RED
		"amber":
			return COL_AMBER
	return COL_OK


func _redraw() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Overlay.make(editor, "RoadToolOverlay", 9)
	var dist: float = editor.cam.distance
	var sel := selection()
	var key := "%s|%s|%s|%s|%s|%s|%s|%d|%d|%s|%s|%s" % [var_to_str(_pts), _cursor, _check.get("severity", ""), str(_guide),
		str(sel), str(_hover), str(_drag.get("p", "")), live.revision(), roundi(log(maxf(dist, 1.0)) * 12.0),
		new_width(), new_walk(), _mode()]
	if key == _overlay_key:
		return
	_overlay_key = key
	var m := Overlay.begin(_overlay)
	var w := Overlay.px_width(dist, 3.0)
	# Gewählte und überfahrene Straße: Mittellinie hervorheben, Griffe zeigen
	var shown: Array[String] = []
	if String(sel.get("type", "")) == "road":
		shown.append(String(sel["id"]))
	var hover_road := String(_hover.get("road", ""))
	if hover_road != "" and not shown.has(hover_road):
		shown.append(hover_road)
	for id in shown:
		var selected := id == String(sel.get("id", "")) and String(sel.get("type", "")) == "road"
		var line: PackedVector2Array = live.centerline(id)
		Overlay.band(m, line, w * (1.4 if selected else 1.0), Color(1.0, 1.0, 1.0, 0.55 if selected else 0.3))
		if not _pts.is_empty() or (not selected and _mode() == "draw"):
			continue
		for h: Dictionary in _handles(id):
			var q: Vector2 = h["p"]
			var hot := String(_hover.get("kind", "")) == String(h["kind"]) and (_hover.get("p", Vector2.INF) as Vector2) == q
			var color := Color(1.0, 1.0, 1.0, 1.0) if hot else Color(COL_OK, 0.9)
			match String(h["kind"]):
				"node":
					Overlay.square(m, q, w * 3.0, color, w)
				"shape":
					Overlay.disc(m, q, w * 2.2, color)
				"insert":
					Overlay.plus(m, q, w * 2.2, w * 0.8, Color(color, 0.75))
	# Gezogener Griff: Zielpunkt (grün = verschmelzen)
	if not _drag.is_empty() and _drag.has("p"):
		var target: Vector2 = _drag["p"]
		var merge := String(_drag.get("merge", "")) != ""
		Overlay.square(m, target, w * (4.0 if merge else 3.0), EditorTheme.COL_CIVILIAN if merge else Color.WHITE, w)
	# Offener Strich: Mittellinie, Fahrbahnkante, Gehwegkante, Stützpunkte, Führungslinie
	if not _pts.is_empty():
		var color := _severity_color()
		var pts := _live_points()
		var line: PackedVector2Array = live.sample_stroke(pts, _sharp)
		var hw := new_width() * 0.5
		var outer := _half_width()
		Overlay.band(m, line, w, Color(color, 0.95))
		for side: float in [-1.0, 1.0]:
			Overlay.band(m, _offset(line, hw * side), w * 0.6, Color(color, 0.8))
			Overlay.band(m, _offset(line, outer * side), w * 0.45, Color(color, 0.45))
		for i in _pts.size():
			if _sharp.has(i):
				Overlay.square(m, _pts[i], w * 1.8, Color(color, 1.0), w * 0.8)
			else:
				Overlay.disc(m, _pts[i], w * 1.6, Color(color, 1.0))
		if _guide.size() == 2:
			Overlay.dashed(m, _guide[0], _guide[1], w * 0.5, 2.0 + dist * 0.01, Color(1.0, 1.0, 1.0, 0.6))
	# DRAW, noch kein Punkt: Ring um den Zeiger = Breite der nächsten Straße (innen Fahrbahn, außen Gehweg-Hinterkante)
	if _cursor != Vector2.INF and _drag.is_empty() and _pts.is_empty() and _mode() == "draw":
		Overlay.outline(m, _circle(_cursor, new_width() * 0.5), w * 0.7, Color(COL_OK, 0.55))
		Overlay.outline(m, _circle(_cursor, _half_width()), w * 0.45, Color(COL_OK, 0.28))
	# Einrastpunkt am Zeiger
	if _cursor != Vector2.INF and _drag.is_empty() and (not _pts.is_empty() or _mode() == "draw"):
		match _cursor_kind:
			"node":
				Overlay.square(m, _cursor, w * 3.2, EditorTheme.COL_CIVILIAN, w)
			"road":
				Overlay.disc(m, _cursor, w * 2.4, EditorTheme.COL_CIVILIAN)
			_:
				Overlay.disc(m, _cursor, w * 1.4, Color(COL_OK, 0.8))
	m.surface_end()


static func _circle(c: Vector2, r: float, n := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + Vector2.from_angle(TAU * float(i) / float(n)) * r)
	return out


## Polylinie seitlich versetzt (Kanten der Vorschau). Normalen gemittelt – für Vorschauzwecke genau genug.
static func _offset(line: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := line.size()
	for i in n:
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, n - 1)]
		var t := (b - a).normalized()
		out.append(line[i] + Vector2(-t.y, t.x) * d)
	return out


# ==============================================================================
#  TAFEL (links, im CITY-Werkzeug)
# ==============================================================================

func build_panel(box: VBoxContainer) -> void:
	var ui = editor.ui
	var brush: Dictionary = editor.brush
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	for m: Array in [["draw", "✎ DRAW", "Click on the ground to draw streets (TAB switches)"],
			["edit", "✥ EDIT", "Select streets, drag junctions and bends, set block fills (TAB switches)"]]:
		var key := String(m[0])
		var b := Button.new()
		b.text = String(m[1])
		b.toggle_mode = true
		b.button_pressed = _mode() == key
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(m[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			cancel()
			brush["road_mode"] = key
			ui.refresh_tool())
		grid.add_child(b)
	if _mode() == "draw":
		_new_size_card(box)
		Form.hint(box, "1. Click on the ground to start – every click adds a bend, curves round off by themselves.\n" +
			"2. End on a street = T-junction · cross a street = crossing · end in the open = dead end with a turning circle.\n" +
			"3. Double-click, ENTER or right-click finishes · BACKSPACE takes back a point · ESC drops it.")
		Form.note(box, "CTRL = sharp corner · SHIFT = 15° steps · ALT = no snapping")
		# Spielfeld (Nutzerwunsch 2026-09-30): wächst von selbst mit – ein Satz genügt, der Rahmen zeigt den Rest
		Form.note(box, "Dashed frame = play area – it grows by itself. In the game a low wall ends it.", EditorTheme.COL_DIM)
		var state := Form.note(box, "", EditorTheme.COL_CYAN)
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 4)
		box.add_child(bar)
		var finish := Form.button(bar, "✓ FINISH (ENTER)", func() -> void: _finish(), "Build the street you are drawing")
		finish.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var drop := Form.button(bar, "✕ DROP (ESC)", func() -> void:
			cancel()
			ui.toast("STREET DROPPED"), "Throw away the street you are drawing")
		drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ui.tool_panel._live(func() -> void:
			var drawing := not _pts.is_empty()
			finish.disabled = _pts.size() < 2
			drop.disabled = not drawing
			var text := ""
			if drawing:
				text = "DRAWING: %d POINT%s" % [_pts.size(), "" if _pts.size() == 1 else "S"]
				if String(_check.get("text", "")) != "":
					text += " · " + String(_check["text"]).to_upper()
			else:
				text = "Ready – click on the ground to start a street."
			if state.text != text:
				state.text = text
			state.add_theme_color_override("font_color", _severity_color() if drawing else EditorTheme.COL_DIM))
	else:
		# Breite der gewählten Straße – oben, gleich unter DRAW/EDIT: Karte folgt der Auswahl (Ticker, 4x je Sekunde),
		# nicht während des Ziehens
		var sel_box := VBoxContainer.new()
		sel_box.add_theme_constant_override("separation", 4)
		box.add_child(sel_box)
		Form.hint(box, "Click a street to select it – its form opens on the right.\n" +
			"Drag a square = move the junction (houses follow) · drag a dot = move a bend · drag + = add a bend.\n" +
			"Right-click a dot = delete it · right-click a street = delete the street · drop a junction onto another = merge.")
		Form.note(box, "Click inside a block to choose its fill: paved, bare ground or grass.")
		_sel_card_key = ""
		ui.tool_panel._live(func() -> void:
			if not _wdrag.is_empty() or _slider_held:
				return
			var sel := selection()
			var id := String(sel.get("id", "")) if String(sel.get("type", "")) == "road" else ""
			var r: Dictionary = live.roads().get(id, {})
			var key := "%s|%s|%s" % [id, LiveCity._road_w(r) if not r.is_empty() else 0.0, LiveCity._walk(r) if not r.is_empty() else Vector2.ZERO]
			if key == _sel_card_key:
				return
			_sel_card_key = key
			for child in sel_box.get_children():
				child.queue_free()
			_road_size_card(sel_box, id, r))
	Form.separator(box)
	var stats := Form.note(box, "", EditorTheme.COL_TEXT)
	ui.tool_panel._live(func() -> void:
		var total := 0.0
		for line: Variant in live.all_lines().values():
			total += LiveCity.length_of(line)
		# Grad je Knoten in EINEM Durchgang über die Straßen (degree() je Knoten wäre quadratisch)
		var count := {}
		for r: Variant in live.roads().values():
			for end: String in ["a", "b"]:
				var id := str((r as Dictionary).get(end, ""))
				count[id] = int(count.get(id, 0)) + 1
		var junctions := 0
		for n: Variant in count.values():
			if int(n) >= 3:
				junctions += 1
		var text := "%d street%s · %.2f km · %d junction%s" % [live.roads().size(), "" if live.roads().size() == 1 else "s",
			total / 1000.0, junctions, "" if junctions == 1 else "s"]
		var field: Rect2 = live.field
		if field.has_area():
			text += "\nPlay area %d × %d m" % [roundi(field.size.x), roundi(field.size.y)]
		if stats.text != text:
			stats.text = text)


# ==============================================================================
#  TAFEL: BREITE (NEW STREETS im DRAW, gewählte Straße im EDIT)
# ==============================================================================

## DRAW: Querschnitt der nächsten Straßen – Knöpfe, zwei Regler, Bild und ein Satz. Wirkt sofort auf den offenen
## Strich (Band, Prüfung) und den Ring am Zeiger; kein Rückgängig-Schritt (Pinsel, keine Missionsdaten).
func _new_size_card(box: VBoxContainer) -> void:
	var card := Form.card(box, EditorTheme.COL_CYAN.darkened(0.3))
	Form.heading(card, "NEW STREETS")
	var refs := {}
	var refresh := func() -> void:
		var w := new_width()
		var walk := new_walk()
		(refs["section"] as Section).set_values(w, walk, walk, _park_walk())
		(refs["summary"] as Label).text = _size_text(w, walk, walk) + "\nOne lane each way · lamps every 30 m · " + \
			"neon crosswalks at every junction."
		_press_size(refs["buttons"], _size_name(w, walk, walk))
		_set_slider(refs["w"], w)
		_set_slider(refs["walk"], walk)
	refs["buttons"] = _size_buttons(card, func(size: Array) -> void:
		set_new_size(float(size[1]), float(size[2]))
		refresh.call())
	refs["w"] = _size_slider(card, "ROAD", "Width of the carriageway, curb to curb – one lane each way", new_width(),
		ROAD_W_MIN, ROAD_W_MAX, func(v: float) -> void:
			set_new_size(v, new_walk())
			refresh.call())
	refs["walk"] = _size_slider(card, "SIDEWALKS", "Sidewalk on each side – parked cars stand on it from %s m" % _m(_park_walk()),
		new_walk(), WALK_LO, WALK_HI, func(v: float) -> void:
			set_new_size(new_width(), v)
			refresh.call())
	refs["section"] = _section(card)
	refs["summary"] = Form.note(card, "", EditorTheme.COL_TEXT)
	refresh.call()


## EDIT: Breite der gewählten Straße. Regler ziehen = live in der Stadt, EIN Rückgängig-Schritt je Zug; Knöpfe = ein
## Schritt. id leer: nur ein Hinweis.
func _road_size_card(box: VBoxContainer, id: String, r: Dictionary) -> void:
	if id == "" or r.is_empty():
		Form.note(box, "Select a street to change its width – road and sidewalks, live.", EditorTheme.COL_DIM)
		return
	var card := Form.card(box, EditorTheme.COL_CYAN.darkened(0.3))
	Form.heading(card, "STREET %s · WIDTH" % id)
	var w0 := LiveCity._road_w(r)
	var walk0 := LiveCity._walk(r)
	var refs := {"w": w0, "l": walk0.x, "r": walk0.y}
	var show := func() -> void:
		var w := float(refs["w"])
		(refs["section"] as Section).set_values(w, float(refs["l"]), float(refs["r"]), _park_walk())
		(refs["summary"] as Label).text = _size_text(w, float(refs["l"]), float(refs["r"]))
		_press_size(refs["buttons"], _size_name(w, float(refs["l"]), float(refs["r"])))
	refs["buttons"] = _size_buttons(card, func(size: Array) -> void:
		_set_road_size(id, float(size[1]), float(size[2])))
	_size_slider(card, "ROAD", "Width of this carriageway – drag to see it live, one undo step", w0, ROAD_W_MIN,
		ROAD_W_MAX, func(v: float) -> void:
			refs["w"] = v
			show.call()
			_width_changed(id, "w", v))
	_size_slider(card, "SIDEWALKS", "Both sidewalks of this street – parked cars stand on them from %s m" % _m(_park_walk()),
		maxf(walk0.x, walk0.y), WALK_LO, WALK_HI, func(v: float) -> void:
			refs["l"] = v
			refs["r"] = v
			show.call()
			_width_changed(id, "walk", v))
	refs["section"] = _section(card)
	refs["summary"] = Form.note(card, "", EditorTheme.COL_TEXT)
	if not is_equal_approx(walk0.x, walk0.y):
		Form.note(card, "Left %s m · right %s m – the slider sets both. One side only: the form on the right." %
			[_m(walk0.x), _m(walk0.y)], EditorTheme.COL_NEUTRAL)
	Form.link(card, "USE THIS SIZE FOR NEW STREETS", func() -> void:
		set_new_size(w0, maxf(walk0.x, walk0.y))
		editor.ui.toast("NEW STREETS: %s M ROAD · %s M SIDEWALKS" % [_m(new_width()), _m(new_walk())]),
		EditorTheme.COL_CYAN, "Draw the next streets with this road and sidewalk width")
	show.call()


## Drei Knöpfe ALLEY / STREET / AVENUE (umschaltbar: der passende leuchtet)
func _size_buttons(parent: Control, on_pick: Callable) -> Array:
	var grid := GridContainer.new()
	grid.columns = SIZES.size()
	grid.add_theme_constant_override("h_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(grid)
	var out: Array = []
	for size: Array in SIZES:
		var b := Button.new()
		b.text = String(size[0])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(size[3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true   # drei Knöpfe in der schmalen Tafel: lieber kürzen als die Karte verbreitern
		b.add_theme_font_size_override("font_size", 12)
		b.set_meta("size", String(size[0]))
		var pick: Array = size
		b.pressed.connect(func() -> void: on_pick.call(pick))
		grid.add_child(b)
		out.append(b)
	return out


static func _press_size(buttons: Variant, size_name: String) -> void:
	if not (buttons is Array):
		return
	for b: Variant in buttons:
		if b is Button and is_instance_valid(b):
			(b as Button).set_pressed_no_signal(String((b as Button).get_meta("size", "")) == size_name)


## Regler-Zeile: Beschriftung, Schieber (0,5-m-Raster), Wert in Metern. on_change bei jeder Bewegung – ob daraus ein
## Rückgängig-Schritt wird, entscheidet der Aufrufer (_width_changed schließt ihn beim Loslassen).
func _size_slider(parent: Control, caption: String, hint: String, value: float, lo: float, hi: float,
		on_change: Callable) -> HSlider:
	var row := Form.row(parent, caption, hint)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = SIZE_STEP
	s.value = value
	s.scrollable = false   # Mausrad rollt die Tafel, statt still eine Breite zu verstellen
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(60.0, 18.0)
	s.tooltip_text = hint
	row.add_child(s)
	var label := Label.new()
	label.text = _m(value) + " m"
	label.custom_minimum_size = Vector2(38.0, 0.0)
	label.add_theme_font_size_override("font_size", 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
	row.add_child(label)
	s.set_meta("label", label)
	s.drag_started.connect(func() -> void: _slider_held = true)
	s.drag_ended.connect(func(_changed: bool) -> void:
		_slider_held = false
		if not _wdrag.is_empty():
			_finish_width())
	s.value_changed.connect(func(v: float) -> void:
		label.text = _m(v) + " m"
		on_change.call(v))
	return s


static func _set_slider(slider: Variant, v: float) -> void:
	if not (slider is HSlider) or not is_instance_valid(slider):
		return
	var s := slider as HSlider
	s.set_value_no_signal(v)
	var label: Variant = s.get_meta("label") if s.has_meta("label") else null
	if label is Label:
		(label as Label).text = _m(v) + " m"


func _section(parent: Control) -> Section:
	var section := Section.new()
	parent.add_child(section)
	return section


## Querschnitt von oben im Kleinen, fester Maßstab (36 m = Tafelbreite – breitere Straßen werden sichtbar breiter):
## Fassade | Gehweg (Parkreihe, wenn breit genug) | Fahrbahn mit Mittellinie und je Spur einem Bulli (3,5 m; rot, wenn
## er nicht in seine Spur passt) | Gehweg | Fassade. Darunter die Maße.
class Section extends Control:
	const SPAN := 36.0
	const FACADE := 2.0
	const PARKED_W := 2.7      # Limousine 2,66 m am Bordstein
	const VAN_W := 3.5         # Bulli – der breiteste Wagen, der am Bordstein parkt
	var road_w := 9.0
	var walk_l := 5.5
	var walk_r := 5.5
	var park := 5.0

	func _init() -> void:
		custom_minimum_size = Vector2(0.0, 46.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(w: float, left: float, right: float, park_min: float) -> void:
		road_w = w
		walk_l = left
		walk_r = right
		park = park_min
		queue_redraw()

	func _draw() -> void:
		var k := maxf(size.x - 6.0, 40.0) / SPAN
		var total := 2.0 * FACADE + walk_l + road_w + walk_r
		var x := (size.x - total * k) * 0.5
		var top := 2.0
		var h := 28.0
		var font := get_theme_default_font()
		draw_rect(Rect2(x, top, FACADE * k, h), Color(0.22, 0.26, 0.33))
		x += FACADE * k
		var walk_x0 := x
		draw_rect(Rect2(x, top, walk_l * k, h), Color(0.42, 0.43, 0.47))
		if walk_l >= park - 0.01:
			_car(Rect2(x + (walk_l - 0.05 - PARKED_W) * k, top + 3.0, PARKED_W * k, h - 6.0), Color(0.95, 0.72, 0.3, 0.9))
		x += walk_l * k
		var road_x0 := x
		draw_rect(Rect2(x, top, road_w * k, h), Color(0.09, 0.10, 0.12))
		var lane := road_w * 0.5
		var van_col := Color(0.35, 0.9, 1.0, 0.85) if lane >= VAN_W + 0.1 else Color(1.0, 0.35, 0.3, 0.9)
		for side in 2:
			var c := x + (lane * 0.5 + lane * float(side)) * k
			_car(Rect2(c - VAN_W * 0.5 * k, top + (4.0 if side == 0 else 12.0), VAN_W * k, h - 16.0), van_col)
		var mid := x + road_w * 0.5 * k
		var y := top
		while y < top + h:
			draw_line(Vector2(mid, y), Vector2(mid, minf(y + 3.0, top + h)), Color(1.0, 0.8, 0.25), 1.0)
			y += 6.0
		x += road_w * k
		var walk_x1 := x
		draw_rect(Rect2(x, top, walk_r * k, h), Color(0.42, 0.43, 0.47))
		if walk_r >= park - 0.01:
			_car(Rect2(x + 0.05 * k, top + 3.0, PARKED_W * k, h - 6.0), Color(0.95, 0.72, 0.3, 0.9))
		x += walk_r * k
		draw_rect(Rect2(x, top, FACADE * k, h), Color(0.22, 0.26, 0.33))
		# Bordsteine
		for cx: float in [road_x0, walk_x1]:
			draw_line(Vector2(cx, top), Vector2(cx, top + h), Color(0.85, 0.87, 0.9), 1.5)
		# Maße darunter
		var label_y := top + h + 12.0
		var dim := Color(0.75, 0.82, 0.9)
		_label(font, walk_x0, walk_l * k, label_y, _fmt(walk_l), dim)
		_label(font, road_x0, road_w * k, label_y, _fmt(road_w) + " m", Color(0.55, 0.95, 1.0))
		_label(font, walk_x1, walk_r * k, label_y, _fmt(walk_r), dim)

	func _car(r: Rect2, color: Color) -> void:
		draw_rect(r, color)
		draw_rect(r, Color(0.0, 0.0, 0.0, 0.5), false, 1.0)

	func _label(font: Font, x0: float, width: float, y: float, text: String, color: Color) -> void:
		draw_string(font, Vector2(x0, y), text, HORIZONTAL_ALIGNMENT_CENTER, maxf(width, 1.0), 10, color)

	static func _fmt(v: float) -> String:
		return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
