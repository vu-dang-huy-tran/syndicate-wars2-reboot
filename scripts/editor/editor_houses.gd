extends RefCounted
## editor_houses.gd – CITY › HOUSES (Taste H) auf Freiform-Karten: Häuser einzeln oder als Reihe setzen.
##
## Der Geist am Zeiger zeigt Grundriss, Höhe und Tür in echter Größe. Bis 25 m neben einer Straße rastet er ein
## (HouseBuilder.snap): Tür zur Straße, Front an die Hinterkante des Gehwegs, in 90°-Stufen – an schrägen oder
## gebogenen Straßen rückt er zurück, bis keine Ecke den Gehweg berührt, und sagt, wie schief er steht (freie Winkel
## kommen in Phase 2). UMSCHALT = frei setzen (R dreht um 90°).
## Klick setzt das Haus, Ziehen legt erst die Frontbreite, dann die Tiefe fest (0,5-m-Schritte). V oder Klick auf den
## Türpfeil wechselt die Türseite. [ ] (QWERTZ Ü/+) und STRG+Rad ändern die Etagen.
## REIHE: an einer Straße entlang ziehen – Häuser mit 6–12 m Front, jedes mit eigenem Würfel. Bei fester Etagenzahl
## bekommt jedes Haus ±1 Etage (nie zweimal hintereinander gleich hoch), dazu setzt HouseBuilder an jede Brandwand
## Pfeiler und Dachkappe – sonst verschmolz die Reihe zu einem Block. Die ganze Reihe ist EINE Übernahme.
## Gewähltes Haus: ziehen = verschieben, Kantenquadrate = Breite/Tiefe, Türpfeil = Tür, ENTF löscht, STRG+D kopiert
## auf den nächsten freien Platz an derselben Straße.
## Rot = überlappt ein Haus, eine Straße oder einen Gehweg: kein Bau. Gelb = baubar mit Hinweis (Hang, Türstufe).
## EINGÄNGE (Nutzerwunsch 2026-10-20: „ich kann auch gebäude eingänge entfernen, sodass manche gebäude nur durch tunnel zu
## erreichen“): Am gewählten Haus steht vor jeder Tür eine Marke – Klick (ohne Ziehen) versiegelt bzw. öffnet DIESE Tür; die
## Tafel hat ENTRANCES mit ALL OPEN / NONE – TUNNEL ONLY und warnt rot, wenn ein versiegeltes Haus keinen Tunnel, keinen
## Straßeneingang und keine Brücke hat. Daten und Prüfung liegen in editor_underground.gd (house.sealed).

const Config = preload("res://scripts/config.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")
const EditorUnderground = preload("res://scripts/editor/editor_underground.gd")

## Grundriss-Vorlagen [Name, Front, Tiefe]
const FOOTPRINTS := [["KIOSK", 5.0, 5.0], ["SHOP", 8.0, 12.0], ["ROW", 8.0, 15.0], ["BLOCK", 20.0, 20.0], ["HALL", 40.0, 25.0]]
const SIZE_MIN := 4.0
const SIZE_MAX := 80.0
const ROW_MIN := 6.0
const ROW_MAX := 12.0
## Fuge zwischen Reihenhäusern: unter HouseBuilder.PARTY_WALL (0,6) – die Seitenwände bleiben Brandwände ohne
## Läden und Türen, und die Dachplatten (je 0,15 m Überstand) berühren sich nicht (sonst flimmern sie gleich hoch)
const ROW_GAP := 0.5
const ROW_LIMIT := 60
const ROW_MS := 66
const DRAG_PX := 5.0
const HANDLE_PX := 14.0
## Stockwerke, wenn die Höhe „AUTO“ ist (nur für die Geisterhöhe – bauen tut der Typ bzw. das Viertel)
const AUTO_FLOORS := 3
## Typen mit FESTER Etagenzahl (house_builder.FREE_LAB_FLOORS): Das CYBER LAB hat immer zwei (Nutzer 2026-10-12: „Das Labor ist
## ein GROSSES Gebäude, nur ZWEI Etagen hoch“) – Anzeige und [ ] richten sich danach, statt eine Höhe zu versprechen, die der
## Bau verwirft.
const FIXED_FLOORS := {"cyberlab": 2}
## Grundriss, den der Pinsel bekommt, wenn man CYBER LAB wählt und er kleiner ist (ein Labor ist ein großes Haus)
const LAB_BRUSH := Vector2(20.0, 16.0)
const DOOR_NAMES := ["FRONT (+Z)", "RIGHT (+X)", "BACK (−Z)", "LEFT (−X)"]
const FACTIONS := [["", "NONE"], ["police", "POLICE"], ["church", "CHURCH"], ["militia", "MILITIA"],
	["unguided", "UNGUIDED"], ["syndicate", "SYNDICATE"]]
const COL_OK := Color(0.35, 0.95, 1.0)
const COL_AMBER := Color(1.0, 0.8, 0.25)
const COL_RED := Color(1.0, 0.3, 0.25)

var editor
var world
var live
var _cursor := Vector2.INF
var _ghost := {}              # {p, yaw, anchor, ok, severity, reason, deviation_deg, size, door, free}
var _hover_id := ""           # Haus unter dem Zeiger
var _press := {}              # {kind: place|row|move|edge|door, at, screen, moved, ...}
var _row: Array = []          # Geister der REIHE
var _row_ms := 0
var _row_wait := {}
var _overlay: MeshInstance3D
var _overlay_key := ""
var _ug = null                # EditorUnderground: Türmarken und Versiegeln (Daten + Prüfung, zeichnet nie selbst)


func _init(mission_editor, editor_world, city_live) -> void:
	editor = mission_editor
	world = editor_world
	live = city_live
	_ug = EditorUnderground.new(mission_editor, editor_world, city_live)


# ==============================================================================
#  WERKZEUG-SCHNITTSTELLE
# ==============================================================================

func busy() -> bool:
	return not _press.is_empty()


func cancel() -> void:
	_press = {}
	_row = []
	_ghost = {}
	_hover_id = ""
	_cursor = Vector2.INF
	_overlay_key = "x"
	if _overlay != null and is_instance_valid(_overlay):
		(_overlay.mesh as ImmediateMesh).clear_surfaces()


func selection() -> Dictionary:
	var sel: Dictionary = editor.selection
	return sel if String(sel.get("type", "")) == "house" else {}


func _selected_id() -> String:
	var id := String(selection().get("id", ""))
	return id if live.houses().has(id) else ""


func press(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	if hit.is_empty():
		return false
	var p := _flat(hit["pos"])
	var sel_id := _selected_id()
	if sel_id != "":
		var handle := _handle_at(screen, sel_id)
		# Türmarke (EINGÄNGE): Klick ohne Ziehen versiegelt/öffnet – auch wenn dort ein Kantenquadrat liegt (Ziehen bleibt
		# Größe ändern)
		var door_side := _door_slot_at(screen, sel_id)
		if handle.is_empty() and door_side >= 0:
			handle = {"kind": "seal"}
		if not handle.is_empty():
			_press = handle
			_press["at"] = p
			_press["screen"] = screen
			_press["moved"] = false
			_press["id"] = sel_id
			if door_side >= 0 and String(handle.get("kind", "")) != "door":
				_press["seal_side"] = door_side
			return true
	var id := _house_under(screen, p)
	if id != "":
		if id == sel_id:
			_press = {"kind": "move", "id": id, "at": p, "screen": screen, "moved": false}
		else:
			editor._select_and_inspect({"type": "house", "id": id})
			_overlay_key = ""
		return true
	_update_ghost(p, mods, _brush_size(), _brush_door(), "")
	_press = {"kind": "row" if _mode() == "row" else "place", "at": p, "screen": screen, "moved": false,
		"ghost": _ghost.duplicate(), "seed": randi()}
	return true


func motion(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	if hit.is_empty():
		_cursor = Vector2.INF
		_redraw()
		return busy()
	var p := _flat(hit["pos"])
	_cursor = p
	if _press.is_empty():
		_hover_id = _house_under(screen, p)
		if _hover_id == "":
			_update_ghost(p, mods, _brush_size(), _brush_door(), "")
		else:
			_ghost = {}
		_redraw()
		return false
	if not bool(_press["moved"]) and screen.distance_to(_press["screen"]) > DRAG_PX:
		_press["moved"] = true
	if not bool(_press["moved"]):
		return true
	match String(_press["kind"]):
		"place":
			_size_drag(p, mods)
		"row":
			_row_drag(p, mods)
		"move":
			var h: Dictionary = live.houses().get(String(_press["id"]), {})
			if not h.is_empty():
				_update_ghost(p, mods, LiveCity._house_size(h), LiveCity._door_side(h), String(_press["id"]))
		"edge":
			_edge_drag(p)
	_redraw()
	return true


func release(_screen: Vector2, _hit: Dictionary, _mods: int) -> bool:
	var was := _press
	_press = {}
	if was.is_empty():
		return false
	var moved := bool(was.get("moved", false))
	match String(was["kind"]):
		"place":
			if _ghost.is_empty():
				_ghost = was.get("ghost", {})
			_place([_ghost], "Place house")
		"row":
			if not moved:
				_place([_ghost], "Place house")
			else:
				_press = was   # die letzte, noch gedrosselte Zeigerstelle zählt mit
				_flush_row()
				_press = {}
				_place(_row, "Place row of houses")
			_row = []
		"move":
			if moved:
				_commit_move(String(was["id"]))
		"edge":
			if moved:
				_commit_edge(String(was["id"]))
			elif was.has("seal_side"):
				_toggle_seal(String(was["id"]), int(was["seal_side"]))
		"seal":
			if not moved and was.has("seal_side"):
				_toggle_seal(String(was["id"]), int(was["seal_side"]))
		"door":
			cycle_door()
	_overlay_key = ""
	_redraw()
	return true


func right_click(screen: Vector2, hit: Dictionary, _mods: int) -> bool:
	if not _press.is_empty():
		_press = {}
		_row = []
		editor.ui.toast("CANCELLED")
		return true
	var id := ""
	if hit.is_empty():
		id = LiveCity.house_id_of(world.pick_building(editor.cam.camera, screen))
	else:
		id = _house_under(screen, _flat(hit["pos"]))
	if id != "" and live.houses().has(id):
		delete_house(id)
		return true
	return false


func key(event: InputEventKey) -> bool:
	var k := event.keycode
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if not _press.is_empty():
		if k == KEY_ESCAPE:
			_press = {}
			_row = []
			editor.ui.toast("CANCELLED")
			_redraw()
		return true
	if ctrl:
		if k == KEY_D and _selected_id() != "":
			duplicate_house(_selected_id())
			return true
		return false
	match k:
		KEY_V:
			cycle_door()
			return true
		KEY_R:
			_rotate()
			return true
		KEY_DELETE, KEY_BACKSPACE:
			if editor.get_viewport().gui_get_focus_owner() is LineEdit:
				return false
			if _selected_id() != "":
				delete_house(_selected_id())
				return true
	return false


func process(_delta: float) -> void:
	if not _row_wait.is_empty() and Time.get_ticks_msec() - _row_ms >= ROW_MS:
		_flush_row()
	_redraw()


## [ ], STRG+Rad: Etagen des gewählten Hauses, sonst des Pinsels
func scale_brush(factor: float) -> bool:
	var step := 1 if factor > 1.0 else -1
	var id := _selected_id()
	if id != "":
		var h: Dictionary = live.houses()[id]
		var fixed_type := String(h.get("type", ""))
		if FIXED_FLOORS.has(fixed_type):
			editor.ui.toast("%s: ALWAYS %d FLOORS" % [_type_name(fixed_type), int(FIXED_FLOORS[fixed_type])])
			return true
		var size := LiveCity._house_size(h)
		var floors := clampi(_floors_of(size.y) + step, 1, Config.MAX_FLOORS)
		var new_size := Vector3(size.x, floors * Config.FLOOR_HEIGHT, size.z)
		editor.city_edit("House height", func(model) -> void: model.update_house(id, {"size": new_size}))
		editor.ui.toast("%s: %d FLOOR%s" % [id, floors, "" if floors == 1 else "S"])
		return true
	var now := int(editor.brush.get("house_floors", AUTO_FLOORS))
	editor.brush["house_floors"] = clampi((now if now > 0 else AUTO_FLOORS) + step, 1, Config.MAX_FLOORS)
	_overlay_key = ""
	return true


func cursor_text() -> String:
	return String(cursor_label().get("text", ""))


func cursor_label() -> Dictionary:
	if _cursor == Vector2.INF:
		return {}
	var sel := _selected_id()
	if sel != "" and _press.is_empty():
		# Türmarke unter dem Zeiger (EINGÄNGE): was ein Klick täte
		var side := _door_slot_at(editor.get_viewport().get_mouse_position(), sel)
		if side >= 0:
			for s: Dictionary in _door_slots(sel):
				if int(s["side"]) == side:
					var at: Vector2 = s["at"]
					var word := "MAIN DOOR" if bool(s.get("main", false)) else "DOOR %s" % EditorUnderground.SIDE_NAMES[side]
					return {"pos": Vector3(at.x, Overlay.y_at(at, 0.0) + 1.2, at.y),
						"text": "%s · %s\n%s" % [word, "SEALED" if bool(s["sealed"]) else "OPEN",
							"CLICK = OPEN IT" if bool(s["sealed"]) else "CLICK = SEAL IT (TUNNEL / BRIDGE ONLY WHEN ALL ARE)"],
						"color": EditorUnderground.COL_RED if bool(s["sealed"]) else EditorUnderground.COL_OPEN}
	if _press.is_empty() and _hover_id != "":
		var at := Vector3(_cursor.x, Overlay.y_at(_cursor, 0.0), _cursor.y)
		var text := "CLICK = SELECT %s" % _hover_id if _hover_id != _selected_id() else "DRAG = MOVE · RIGHT-CLICK = DELETE"
		return {"pos": at, "text": text, "color": EditorTheme.COL_CITY}
	if String(_press.get("kind", "")) == "row":
		var ok := 0
		for g: Dictionary in _row:
			if bool(g.get("ok", false)):
				ok += 1
		var p := _cursor
		return {"pos": Vector3(p.x, Overlay.y_at(p, 0.0), p.y), "text": "ROW: %d HOUSE%s" % [ok, "" if ok == 1 else "S"],
			"color": COL_OK}
	if String(_press.get("kind", "")) == "edge":
		var s: Vector3 = _press.get("size", Vector3.ZERO)
		return {"pos": Vector3(_cursor.x, Overlay.y_at(_cursor, 0.0), _cursor.y),
			"text": "%.1f × %.1f M" % [s.x, s.z], "color": COL_OK}
	if _ghost.is_empty():
		return {}
	var p: Vector2 = _ghost["p"]
	var size: Vector3 = _ghost["size"]
	var lines := PackedStringArray(["%s %s × %s M · %s" % [_type_name(String(editor.brush.get("house_type", ""))),
		_num(size.x), _num(size.z), _brush_floors_text(size.y)]])
	var dev := float(_ghost.get("deviation_deg", 0.0))
	if bool(_ghost.get("free", false)):
		lines.append("FREE PLACEMENT · R TURNS")
	elif (_ghost.get("anchor", {}) as Dictionary).is_empty():
		lines.append("NO STREET NEAR – DOOR SIDE %s (V)" % DOOR_NAMES[posmod(int(_ghost.get("door", 0)), 4)])
	elif dev > 1.0:
		lines.append("GRID-ALIGNED · %d° OFF THE ROAD (FREE ANGLES: PHASE 2)" % roundi(dev))
	if String(_ghost.get("reason", "")) != "":
		lines.append(String(_ghost["reason"]).to_upper())
	var height := _ghost_height(size)
	return {"pos": Vector3(p.x, Overlay.y_at(p, 0.0) + height, p.y), "text": "\n".join(lines), "color": _ghost_color(_ghost)}


func status_hint() -> String:
	if _selected_id() != "":
		return "Drag the house to move it · squares = width/depth · arrow or V = door side · click a door marker = seal/open it · " + \
			"[ ] = floors · DEL = delete · CTRL+D = copy next to it"
	if _mode() == "row":
		return "Drag along a street to line it with houses (6–12 m fronts, heights vary) · click = one house · SHIFT = free · ESC = done"
	return "Click near a street to build (door faces the street) · drag = frontage, then depth · V = door · " + \
		"SHIFT = free placement (R turns) · [ ] = floors · click a house to select it"


# ==============================================================================
#  GEIST
# ==============================================================================

func _mode() -> String:
	return String(editor.brush.get("house_mode", "single"))


func _flat(p: Variant) -> Vector2:
	return Vector2((p as Vector3).x, (p as Vector3).z) if p is Vector3 else Vector2.ZERO


func _brush_size() -> Vector3:
	var floors := int(editor.brush.get("house_floors", 0))
	return Vector3(float(editor.brush.get("house_w", 8.0)), float(floors) * Config.FLOOR_HEIGHT if floors > 0 else 0.0,
		float(editor.brush.get("house_d", 12.0)))


func _brush_door() -> int:
	return posmod(int(editor.brush.get("house_door", 0)), 4)


static func _floors_of(height: float) -> int:
	return maxi(1, roundi(height / Config.FLOOR_HEIGHT)) if height > 0.0 else AUTO_FLOORS


func _floors_text(height: float) -> String:
	if height <= 0.0:
		return "AUTO FLOORS"
	var f := _floors_of(height)
	return "%d FLOOR%s" % [f, "" if f == 1 else "S"]


## Etagen-Anzeige für den PINSEL: Ein Typ mit fester Etagenzahl (FIXED_FLOORS) zeigt sie statt der Pinselhöhe
func _brush_floors_text(height: float) -> String:
	var key := String(editor.brush.get("house_type", ""))
	if FIXED_FLOORS.has(key):
		return "%d FLOORS" % int(FIXED_FLOORS[key])
	return _floors_text(height)


static func _ghost_height(size: Vector3) -> float:
	return size.y if size.y > 0.0 else float(AUTO_FLOORS) * Config.FLOOR_HEIGHT


static func _num(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


func _type_name(key: String) -> String:
	if key == "":
		return "HOUSE"
	# spec() findet kleine UND große Typen (das CYBER LAB ist ein großer, house_builder.FREE_BIG)
	return String(BuildingTypes.spec(key).get("name", key)).to_upper()


## Geist an Stelle p: eingerastet an der nächsten Straße, mit UMSCHALT frei. ignore = Haus, das gerade verschoben wird.
func _update_ghost(p: Vector2, mods: int, size: Vector3, door: int, ignore: String) -> void:
	_ghost = _ghost_at(p, mods, size, door, ignore)


func _ghost_at(p: Vector2, mods: int, size: Vector3, door: int, ignore: String) -> Dictionary:
	var g := {}
	if mods & KEY_MASK_SHIFT:
		g = {"p": p, "yaw": float(editor.brush.get("house_yaw", 0.0)), "anchor": {}, "ok": true, "severity": "ok",
			"reason": "", "deviation_deg": 0.0, "free": true}
		var blocked := _road_blocked(LiveCity.rect_footprint(p, float(g["yaw"]), size, door))
		if blocked != "":
			g["ok"] = false
			g["severity"] = "red"
			g["reason"] = blocked
	else:
		g = live.snap_house(p, size, door, float(editor.brush.get("house_yaw", 0.0)), ignore).duplicate()
		g["p"] = LiveCity._v2(g.get("p", p))
		if not g.has("ok"):
			g["ok"] = true
	g["size"] = size
	g["door"] = door
	# Zusätzlich immer: kein Haus in ein anderes (auch wenn der Bauer nichts meldet)
	var poly := LiveCity.rect_footprint(g["p"], float(g.get("yaw", 0.0)), size, door)
	var clash := _house_clash(poly, ignore)
	if clash != "":
		g["ok"] = false
		g["severity"] = "red"
		g["reason"] = "OVERLAPS HOUSE " + clash
	return g


## Überlappt der Grundriss ein anderes Haus? Liefert dessen Kennung ("" = nein)
func _house_clash(poly: PackedVector2Array, ignore: String) -> String:
	var box := LiveCity.bbox(poly).grow(-0.05)
	var prints: Dictionary = live.all_footprints()
	for id: String in prints:
		if id == ignore:
			continue
		var other: PackedVector2Array = prints[id]
		if other.size() < 3 or not box.intersects(LiveCity.bbox(other)):
			continue
		if not Geometry2D.intersect_polygons(poly, other).is_empty():
			var area := 0.0
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, other):
				area += absf(_area(piece))
			if area > 0.25:
				return id
	return ""


## Freie Platzierung: steht eine Ecke, eine Kantenmitte oder die Mitte auf Fahrbahn oder Gehweg? Mit der echten
## Gehwegbreite jeder Straße (EditorCityLive.on_street) – vorher pauschal 3,5 m, seit Straßen 5,5 m Gehweg haben und
## jede Straße ihren eigenen Querschnitt (CITY › ROADS) zu wenig.
## Proben wie HouseBuilder._touches_road: entlang jeder Kante alle 1,5 m, 5 cm nach innen (die Wand darf die
## Gehweg-Hinterkante genau berühren), dazu die Mitte.
func _road_blocked(poly: PackedVector2Array) -> String:
	if poly.is_empty():
		return ""
	var c := Vector2.ZERO
	for q in poly:
		c += q
	c /= float(poly.size())
	var probes := PackedVector2Array([c])
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 1.5))
		for k in steps:
			var q := a.lerp(b, float(k) / float(steps))
			probes.append(q + (c - q).normalized() * 0.05 if q.distance_to(c) > 0.1 else q)
	for q in probes:
		if live.on_street(q):
			return "ON A STREET OR SIDEWALK"
	return ""


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


func _ghost_color(g: Dictionary) -> Color:
	match String(g.get("severity", "ok")):
		"red":
			return COL_RED
		"amber":
			return COL_AMBER
	return COL_RED if not bool(g.get("ok", true)) else COL_OK


## Ziehen nach dem Klick: erst die Frontbreite (entlang der Straße), dann die Tiefe (von der Straße weg)
func _size_drag(p: Vector2, mods: int) -> void:
	var g0: Dictionary = _press.get("ghost", {})
	if g0.is_empty():
		return
	var door := _brush_door()
	var front := LiveCity.door_dir(float(g0.get("yaw", 0.0)), door)
	var along := Vector2(-front.y, front.x)
	var start: Vector2 = _press["at"]
	var v := p - start
	var a := v.dot(along)
	var b := -v.dot(front)
	var size := _brush_size()
	if absf(a) > 1.0:
		size.x = clampf(snappedf(absf(a), 0.5), SIZE_MIN, SIZE_MAX)
	if b > 1.0:
		size.z = clampf(snappedf(b, 0.5), SIZE_MIN, SIZE_MAX)
	var cursor := start + along * signf(a if absf(a) > 0.01 else 1.0) * size.x * 0.5
	if b > 1.0:
		cursor -= front * size.z * 0.5
	_update_ghost(cursor, mods, size, door, "")


## REIHE: Häuser entlang der gezogenen Linie (gedrosselt – jede Stelle fragt den Bauer nach dem Einrasten)
func _row_drag(p: Vector2, mods: int) -> void:
	_row_wait = {"p": p, "mods": mods}
	if Time.get_ticks_msec() - _row_ms >= ROW_MS:
		_flush_row()


func _flush_row() -> void:
	if _row_wait.is_empty() or _press.is_empty():
		_row_wait = {}
		return
	_row_ms = Time.get_ticks_msec()
	var p: Vector2 = _row_wait["p"]
	var mods := int(_row_wait["mods"])
	_row_wait = {}
	var start: Vector2 = _press["at"]
	var length := start.distance_to(p)
	if length < 1.0:
		return
	var dir := (p - start) / length
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_press.get("seed", 1))
	var base := _brush_size()
	var door := _brush_door()
	_row = []
	var polys: Array = []
	var s := 0.0
	var prev_floors := 0
	while s < length and _row.size() < ROW_LIMIT:
		var w := snappedf(rng.randf_range(ROW_MIN, ROW_MAX), 0.5)
		var height := base.y
		if base.y > 0.0:
			height = float(_row_floors(_floors_of(base.y), prev_floors, rng)) * Config.FLOOR_HEIGHT
		var g := _ghost_at(start + dir * (s + w * 0.5), mods, Vector3(w, height, base.z), door, "")
		var poly := LiveCity.rect_footprint(g["p"], float(g.get("yaw", 0.0)), g["size"], door)
		var free := true
		for other: PackedVector2Array in polys:
			if not Geometry2D.intersect_polygons(poly, other).is_empty():
				free = false
				break
		if free:
			_row.append(g)
			polys.append(poly)
			prev_floors = _floors_of(height) if height > 0.0 else 0
		s += w + ROW_GAP
	_overlay_key = ""


## Etagen eines Reihenhauses bei fester Etagenzahl: floors −1, ±0 oder +1, aber nie dieselbe Höhe wie der Vorgänger
## (in der Rasterstadt würfelt jede Parzelle ihre Höhe selbst). Der Würfel der Reihe hält das beim Ziehen stabil.
static func _row_floors(floors: int, prev: int, rng: RandomNumberGenerator) -> int:
	var choices: Array[int] = []
	for d: int in [-1, 0, 1]:
		var f := clampi(floors + d, 1, Config.MAX_FLOORS)
		if f != prev and not choices.has(f):
			choices.append(f)
	if choices.is_empty():
		return floors
	return choices[rng.randi_range(0, choices.size() - 1)]


## Haus unter dem Zeiger: erst der Strahl auf die Hauskörper (Dach/Fassade), dann der Grundriss am Bodenpunkt
func _house_under(screen: Vector2, p: Vector2) -> String:
	var entry = world.pick_building(editor.cam.camera, screen)
	var id := LiveCity.house_id_of(entry) if entry != null else ""
	if id != "" and live.houses().has(id):
		return id
	return live.house_at(Vector3(p.x, 0.0, p.y))


# ==============================================================================
#  ÄNDERN
# ==============================================================================

func _new_seed() -> int:
	var cm: Script = live.lib("city_model.gd")
	if cm != null:
		var s: Variant = cm.call("new_seed")
		if s is int:
			return s
	return randi() & 0x7FFFFFFF


func _house_dict(g: Dictionary) -> Dictionary:
	return {"p": g["p"], "yaw": float(g.get("yaw", 0.0)), "size": g["size"],
		"type": String(editor.brush.get("house_type", "")), "door": {"side": int(g.get("door", 0)), "off": 0.0},
		"roof": "auto", "faction": "", "district": "", "seed": _new_seed(),
		"anchor": (g.get("anchor", {}) as Dictionary).duplicate(true) if g.get("anchor") is Dictionary else {}}


func _place(list: Array, label: String) -> void:
	var good: Array = []
	var reason := ""
	for g: Variant in list:
		if g is Dictionary and not (g as Dictionary).is_empty():
			if bool((g as Dictionary).get("ok", false)):
				good.append(_house_dict(g))
			elif reason == "":
				reason = String((g as Dictionary).get("reason", ""))
	if good.is_empty():
		editor.ui.toast("CAN'T BUILD HERE" + (" – " + reason.to_upper() if reason != "" else ""), EditorTheme.COL_HOSTILE)
		return
	var ids: Array = []
	editor.city_edit(label, func(model) -> void:
		for h: Dictionary in good:
			ids.append(model.add_house(h)))
	var last := String(ids.back()) if not ids.is_empty() else ""
	if last != "":
		editor.select({"type": "house", "id": last}, false)
	var first: Dictionary = good[0]
	var size: Vector3 = first["size"]
	if good.size() == 1:
		editor.ui.toast("HOUSE BUILT · %s × %s M · %s · CTRL+Z UNDOES" % [_num(size.x), _num(size.z), _brush_floors_text(size.y)])
	else:
		editor.ui.toast("%d HOUSES BUILT · CTRL+Z UNDOES" % good.size())
	# Die aufgezogene Größe gilt für die nächsten Häuser weiter
	if label == "Place house":
		editor.brush["house_w"] = size.x
		editor.brush["house_d"] = size.z


func _commit_move(id: String) -> void:
	if _ghost.is_empty() or not bool(_ghost.get("ok", false)):
		editor.ui.toast("CAN'T MOVE IT THERE – " + String(_ghost.get("reason", "BLOCKED")).to_upper(), EditorTheme.COL_HOSTILE)
		return
	var fields := {"p": _ghost["p"], "yaw": float(_ghost.get("yaw", 0.0)),
		"anchor": (_ghost.get("anchor", {}) as Dictionary).duplicate(true) if _ghost.get("anchor") is Dictionary else {}}
	editor.city_edit("Move house", func(model) -> void: model.update_house(id, fields))


## Gewähltes Haus: Kante ziehen (gegenüberliegende Kante bleibt)
func _edge_drag(p: Vector2) -> void:
	var h: Dictionary = live.houses().get(String(_press["id"]), {})
	if h.is_empty():
		return
	var center: Vector2 = LiveCity._house_p(h)
	var mid: Vector2 = _press["mid"]
	var n := (mid - center).normalized()
	var opposite := center - (mid - center)
	var length := clampf(snappedf((p - opposite).dot(n), 0.5), SIZE_MIN, SIZE_MAX)
	var size := LiveCity._house_size(h)
	var door := LiveCity._door_side(h)
	var yaw := float(h.get("yaw", 0.0))
	if absf(n.dot(LiveCity.door_dir(yaw, door))) > 0.7:
		size.z = length
	else:
		size.x = length
	_press["size"] = size
	_press["p"] = opposite + n * length * 0.5
	var poly := LiveCity.rect_footprint(_press["p"], yaw, size, door)
	var clash := _house_clash(poly, String(_press["id"]))
	_ghost = {"p": _press["p"], "yaw": yaw, "size": size, "door": door, "ok": clash == "",
		"severity": "red" if clash != "" else "ok", "reason": ("OVERLAPS HOUSE " + clash) if clash != "" else "",
		"anchor": h.get("anchor", {})}


func _commit_edge(id: String) -> void:
	if not bool(_ghost.get("ok", false)):
		editor.ui.toast("CAN'T RESIZE – " + String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
		return
	var h: Dictionary = live.houses().get(id, {})
	var size: Vector3 = _ghost["size"]
	var fields := {"size": size, "p": _ghost["p"]}
	var anchor: Variant = h.get("anchor", {})
	if anchor is Dictionary and not (anchor as Dictionary).is_empty():
		# Angebundenes Haus: Front bleibt an der Gehwegkante – der Bauer rastet mit der neuen Größe neu ein
		var snap: Dictionary = live.snap_house(_ghost["p"], size, LiveCity._door_side(h))
		if snap.has("p"):
			fields["p"] = LiveCity._v2(snap["p"])
			fields["yaw"] = float(snap.get("yaw", h.get("yaw", 0.0)))
			if snap.get("anchor") is Dictionary and not (snap["anchor"] as Dictionary).is_empty():
				fields["anchor"] = snap["anchor"]
	editor.city_edit("Resize house", func(model) -> void: model.update_house(id, fields))
	editor.ui.toast("%s: %s × %s M" % [id, _num(size.x), _num(size.z)])


## Türseite weiterschalten (gewähltes Haus, sonst der Pinsel). Angebundene Häuser drehen sich dabei mit, damit die
## Tür an der Straße bleibt.
func cycle_door() -> void:
	var id := _selected_id()
	if id == "":
		editor.brush["house_door"] = (_brush_door() + 1) % 4
		editor.ui.toast("DOOR: " + DOOR_NAMES[_brush_door()])
		_overlay_key = ""
		return
	var h: Dictionary = live.houses()[id]
	var side := (LiveCity._door_side(h) + 1) % 4
	var fields := {"door": {"side": side, "off": 0.0}}
	var anchor: Variant = h.get("anchor", {})
	if anchor is Dictionary and not (anchor as Dictionary).is_empty():
		var snap: Dictionary = live.snap_house(LiveCity._house_p(h), LiveCity._house_size(h), side)
		if snap.has("p"):
			fields["p"] = LiveCity._v2(snap["p"])
			fields["yaw"] = float(snap.get("yaw", h.get("yaw", 0.0)))
	editor.city_edit("House door", func(model) -> void: model.update_house(id, fields))
	editor.ui.toast("%s: DOOR %s" % [id, DOOR_NAMES[side]])


## R: freies Haus des Pinsels (UMSCHALT) bzw. gewähltes freies Haus um 90° drehen
func _rotate() -> void:
	var id := _selected_id()
	if id != "":
		var h: Dictionary = live.houses()[id]
		var anchor: Variant = h.get("anchor", {})
		if anchor is Dictionary and not (anchor as Dictionary).is_empty():
			editor.ui.toast("THIS HOUSE FOLLOWS ITS STREET – V TURNS THE DOOR, SHIFT+DRAG PLACES IT FREELY", EditorTheme.COL_NEUTRAL)
			return
		var yaw := fposmod(float(h.get("yaw", 0.0)) + 90.0, 360.0)
		editor.city_edit("Turn house", func(model) -> void: model.update_house(id, {"yaw": yaw}))
		return
	editor.brush["house_yaw"] = fposmod(float(editor.brush.get("house_yaw", 0.0)) + 90.0, 360.0)
	editor.ui.toast("FREE HOUSES (SHIFT) TURNED TO %d°" % roundi(float(editor.brush["house_yaw"])))
	_overlay_key = ""


func delete_house(id: String) -> void:
	if not live.houses().has(id):
		return
	editor.city_edit("Delete house", func(model) -> void: model.remove_house(id))
	editor.select({})
	editor.ui.toast("HOUSE %s DELETED – CTRL+Z BRINGS IT BACK" % id)


## STRG+D: Kopie auf den nächsten freien Frontplatz an derselben Straße (sonst daneben)
func duplicate_house(id: String) -> void:
	var h: Dictionary = live.houses().get(id, {})
	if h.is_empty():
		return
	var size := LiveCity._house_size(h)
	var door := LiveCity._door_side(h)
	var yaw := float(h.get("yaw", 0.0))
	var p := LiveCity._house_p(h)
	var along := LiveCity.door_dir(yaw, door).orthogonal()
	var found := {}
	for k in range(1, 9):
		for sgn: float in [1.0, -1.0]:
			var cursor := p + along * sgn * (size.x + 0.5) * float(k)
			var anchor: Variant = h.get("anchor", {})
			var g := _ghost_at(cursor, 0 if anchor is Dictionary and not (anchor as Dictionary).is_empty() else KEY_MASK_SHIFT,
				size, door, "")
			if bool(g.get("ok", false)):
				found = g
				break
		if not found.is_empty():
			break
	if found.is_empty():
		editor.ui.toast("NO FREE SPOT NEXT TO %s" % id, EditorTheme.COL_NEUTRAL)
		return
	var copy := _house_dict(found)
	for field: String in ["type", "roof", "faction", "district"]:
		copy[field] = h.get(field, copy[field])
	copy["faction"] = ""   # eine Zentrale je Fraktion reicht – die Kopie ist ein gewöhnliches Haus
	var made: Array = []
	editor.city_edit("Duplicate house", func(model) -> void: made.append(model.add_house(copy)))
	if not made.is_empty():
		editor.select({"type": "house", "id": String(made[0])}, false)
	editor.ui.toast("COPY OF %s BUILT NEXT TO IT (NEW FACADE)" % id)


# ==============================================================================
#  GRIFFE UND ÜBERLAGERUNG
# ==============================================================================

## Griffe des gewählten Hauses: vier Kantenquadrate und der Türpfeil
func _handles(id: String) -> Array:
	var list: Array = []
	var h: Dictionary = live.houses().get(id, {})
	if h.is_empty():
		return list
	var poly: PackedVector2Array = live.footprint(h)
	if poly.size() < 4:
		return list
	for i in 4:
		list.append({"kind": "edge", "mid": (poly[i] + poly[(i + 1) % 4]) * 0.5, "p": (poly[i] + poly[(i + 1) % 4]) * 0.5})
	var size := LiveCity._house_size(h)
	var yaw := float(h.get("yaw", 0.0))
	var door := LiveCity._door_side(h)
	var tip := LiveCity.door_point(LiveCity._house_p(h), yaw, size, door) + LiveCity.door_dir(yaw, door) * 3.0
	list.append({"kind": "door", "p": tip})
	return list


func _handle_at(screen: Vector2, id: String) -> Dictionary:
	var camera: Camera3D = editor.cam.camera
	var best := {}
	var best_d := HANDLE_PX
	for h: Dictionary in _handles(id):
		var q: Vector2 = h["p"]
		var at := Vector3(q.x, Overlay.y_at(q, 0.0), q.y)
		if camera.is_position_behind(at):
			continue
		var d := camera.unproject_position(at).distance_to(screen)
		if d < best_d:
			best_d = d
			best = h.duplicate()
	return best


func _redraw() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Overlay.make(editor, "HouseToolOverlay", 9)
	var dist: float = editor.cam.distance
	var sel_id := _selected_id()
	var key := "%s|%s|%s|%s|%s|%d|%d|%d" % [str(_ghost), _hover_id, sel_id, str(_press.get("size", "")),
		str(_row.size()), live.revision(), roundi(log(maxf(dist, 1.0)) * 12.0), 1 if _press.is_empty() else 2]
	if key == _overlay_key:
		return
	_overlay_key = key
	var m := Overlay.begin(_overlay)
	var w := Overlay.px_width(dist, 3.0)
	if sel_id != "":
		var h: Dictionary = live.houses()[sel_id]
		var poly: PackedVector2Array = live.footprint(h)
		Overlay.outline(m, poly, w * 1.2, Color(1.0, 1.0, 1.0, 0.9))
		for handle: Dictionary in _handles(sel_id):
			if String(handle["kind"]) == "edge":
				Overlay.square(m, handle["p"], w * 2.6, Color(COL_OK, 0.95), w)
		var size := LiveCity._house_size(h)
		var yaw := float(h.get("yaw", 0.0))
		var door := LiveCity._door_side(h)
		Overlay.arrow(m, LiveCity.door_point(LiveCity._house_p(h), yaw, size, door), LiveCity.door_dir(yaw, door),
			4.0, w * 1.2, EditorTheme.COL_CIVILIAN)
	if sel_id != "":
		_draw_door_marks(m, w, sel_id)
	if _hover_id != "" and _hover_id != sel_id and _press.is_empty():
		Overlay.outline(m, live.footprint(live.houses().get(_hover_id, {})), w, Color(EditorTheme.COL_CITY, 0.8))
	var ghosts: Array = _row if String(_press.get("kind", "")) == "row" else ([_ghost] if not _ghost.is_empty() and _hover_id == "" else [])
	for g: Dictionary in ghosts:
		_draw_ghost(m, g, w)
	m.surface_end()


# ==============================================================================
#  EINGÄNGE (Türen versiegeln – Daten und Prüfung in editor_underground.gd)
# ==============================================================================

## Türmarken des Hauses: [{"side", "at", "n", "sealed", "main"}] (leer, solange das Haus nicht gebaut ist)
func _door_slots(id: String) -> Array:
	var entry = live.house_entry(id)
	return _ug.door_slots(id, entry) if entry != null else []


## Seite der Türmarke unter dem Zeiger (-1 = keine)
func _door_slot_at(screen: Vector2, id: String) -> int:
	var camera: Camera3D = editor.cam.camera
	var best := -1
	var best_d := HANDLE_PX
	for s: Dictionary in _door_slots(id):
		var q: Vector2 = s["at"]
		var at := Vector3(q.x, Overlay.y_at(q, 0.0) + 0.3, q.y)
		if camera.is_position_behind(at):
			continue
		var d := camera.unproject_position(at).distance_to(screen)
		if d < best_d:
			best_d = d
			best = int(s["side"])
	return best


func _toggle_seal(id: String, side: int) -> void:
	var entry = live.house_entry(id)
	if entry == null:
		return
	_ug.toggle_door(id, entry, side)


## Türmarken am gewählten Haus: offen = grünes Kästchen mit Pfeil nach außen, versiegelt = rotes Feld mit Kreuz
func _draw_door_marks(m: ImmediateMesh, w: float, id: String) -> void:
	for s: Dictionary in _door_slots(id):
		var at: Vector2 = s["at"]
		if bool(s["sealed"]):
			Overlay.disc(m, at, 0.6, Color(EditorUnderground.COL_RED, 0.75))
			Overlay.band(m, PackedVector2Array([at + Vector2(-0.45, -0.45), at + Vector2(0.45, 0.45)]), w, Color(1.0, 1.0, 1.0, 0.95))
			Overlay.band(m, PackedVector2Array([at + Vector2(-0.45, 0.45), at + Vector2(0.45, -0.45)]), w, Color(1.0, 1.0, 1.0, 0.95))
		else:
			Overlay.square(m, at, 0.55, Color(EditorUnderground.COL_OPEN, 0.95), w)


func _draw_ghost(m: ImmediateMesh, g: Dictionary, w: float) -> void:
	var p: Vector2 = g["p"]
	var size: Vector3 = g["size"]
	var yaw := float(g.get("yaw", 0.0))
	var door := int(g.get("door", 0))
	var color := _ghost_color(g)
	var poly := LiveCity.rect_footprint(p, yaw, size, door)
	Overlay.fill(m, poly, Color(color, 0.14))
	Overlay.outline(m, poly, w, Color(color, 0.95))
	var y0 := Overlay.y_at(p, 0.0)
	var top := y0 + _ghost_height(size)
	for q in poly:
		Overlay.post(m, q, y0, top, w * 0.7, Color(color, 0.55))
	Overlay.ring_at(m, poly, top, w * 0.7, Color(color, 0.55))
	Overlay.arrow(m, LiveCity.door_point(p, yaw, size, door), LiveCity.door_dir(yaw, door), 3.5, w * 1.1, Color(color, 1.0))


# ==============================================================================
#  TAFEL
# ==============================================================================

func build_panel(box: VBoxContainer) -> void:
	var ui = editor.ui
	var brush: Dictionary = editor.brush
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	for m: Array in [["single", "▣ SINGLE", "Click = one house · drag = its frontage, then its depth"],
			["row", "▤▤ ROW", "Drag along a street – it fills with houses 6–12 m wide, each a little taller or lower than the last"]]:
		var key := String(m[0])
		var b := Button.new()
		b.text = String(m[1])
		b.toggle_mode = true
		b.button_pressed = _mode() == key
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(m[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			brush["house_mode"] = key
			ui.refresh_tool())
		grid.add_child(b)
	var type_key := String(brush.get("house_type", ""))
	var card := Form.card(box, EditorTheme.COL_CYAN.darkened(0.3))
	Form.heading(card, "CHOSEN: " + _type_name(type_key))
	var chosen := Form.note(card, "", EditorTheme.COL_TEXT)
	ui.tool_panel._live(func() -> void:
		var s := _brush_size()
		var text := "%s × %s m · %s · door %s" % [_num(s.x), _num(s.z), _brush_floors_text(s.y).to_lower(),
			DOOR_NAMES[_brush_door()].to_lower()]
		if _mode() == "row":
			var floors_text := _floors_text(s.y).to_lower()
			if s.y > 0.0:
				floors_text = "%d floors ±1" % _floors_of(s.y)
			text = "fronts 6–12 m · %s m deep · %s" % [_num(s.z), floors_text]
		if chosen.text != text:
			chosen.text = text)
	var types: Array = []
	var hb: Script = live.lib("house_builder.gd")
	var gallery: Variant = hb.call("gallery") if hb != null else null
	if gallery is Array and not (gallery as Array).is_empty():
		# HouseBuilder.gallery: GENERIC zuerst, dann das CYBER LAB (großer Typ), dann die kleinen Bautypen mit Grundriss- und
		# Etagenspanne
		for g: Variant in gallery:
			if g is Dictionary:
				var fp: Variant = (g as Dictionary).get("footprint", Vector2.ZERO)
				var fl: Variant = (g as Dictionary).get("floors", Vector2i.ONE)
				var tip := ""
				if fp is Vector2 and fl is Vector2i:
					tip = "Typical front %d–%d m · %d–%d floors" % [roundi((fp as Vector2).x), roundi((fp as Vector2).y),
						(fl as Vector2i).x, (fl as Vector2i).y]
				types.append([String((g as Dictionary).get("key", "")), String((g as Dictionary).get("name", "")).to_upper(), tip])
	if types.is_empty():
		types.append(["", "GENERIC", "Plain house – look from the district"])
		for key: String in BuildingTypes.SMALL:
			types.append([key, String(BuildingTypes.SMALL[key].get("name", key)).to_upper(), "Small building type"])
	Form.option(Form.stacked(box, "TYPE", "What kind of building – CYBER LAB is a big two-storey lab (implants, surgery); other big types come later with FILL LOT"), types, type_key,
		func(v: Variant) -> void:
			brush["house_type"] = String(v)
			# Ein Labor ist ein großes Haus: ein kleiner Pinsel wächst auf LAB_BRUSH (Nutzer: „ein GROSSES Gebäude“)
			if FIXED_FLOORS.has(String(v)) and (float(brush.get("house_w", 8.0)) < LAB_BRUSH.x or float(brush.get("house_d", 12.0)) < LAB_BRUSH.y):
				brush["house_w"] = maxf(float(brush.get("house_w", 8.0)), LAB_BRUSH.x)
				brush["house_d"] = maxf(float(brush.get("house_d", 12.0)), LAB_BRUSH.y)
				editor.ui.toast("CYBER LAB · %s × %s M · 2 FLOORS" % [_num(float(brush["house_w"])), _num(float(brush["house_d"]))])
			ui.refresh_tool())
	if _mode() == "single":
		var presets := GridContainer.new()
		presets.columns = 3
		presets.add_theme_constant_override("h_separation", 4)
		presets.add_theme_constant_override("v_separation", 4)
		box.add_child(presets)
		for f: Array in FOOTPRINTS:
			var fw := float(f[1])
			var fd := float(f[2])
			var b := Button.new()
			b.text = String(f[0])
			b.toggle_mode = true
			b.button_pressed = is_equal_approx(float(brush.get("house_w", 8.0)), fw) and is_equal_approx(float(brush.get("house_d", 12.0)), fd)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = "%s × %s m" % [_num(fw), _num(fd)]
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func() -> void:
				brush["house_w"] = fw
				brush["house_d"] = fd
				ui.refresh_tool())
			presets.add_child(b)
		Form.spin(Form.row(box, "FRONT", "Width along the door wall (the street side)"), float(brush.get("house_w", 8.0)),
			SIZE_MIN, SIZE_MAX, 0.5, func(v: float) -> void: brush["house_w"] = v, " m")
	Form.spin(Form.row(box, "DEPTH", "From the street to the back wall"), float(brush.get("house_d", 12.0)),
		SIZE_MIN, SIZE_MAX, 0.5, func(v: float) -> void: brush["house_d"] = v, " m")
	Form.spin(Form.row(box, "FLOORS", "0 = automatic (from type and district) · [ ] or CTRL + WHEEL change it"),
		float(brush.get("house_floors", 0)), 0.0, float(Config.MAX_FLOORS), 1.0,
		func(v: float) -> void: brush["house_floors"] = int(v))
	Form.option(Form.row(box, "DOOR", "Which wall has the door – near a street the house turns so the door faces it (V)"),
		[[0, DOOR_NAMES[0]], [1, DOOR_NAMES[1]], [2, DOOR_NAMES[2]], [3, DOOR_NAMES[3]]], _brush_door(),
		func(v: Variant) -> void: brush["house_door"] = int(v))
	Form.hint(box, "1. Point near a street – the ghost snaps with its door to the street.\n" +
		"2. Click to build · drag = frontage, then depth · SHIFT = place freely (R turns).\n" +
		"3. Click a house to select it: drag to move, squares = size, arrow = door, DEL = delete.")
	Form.note(box, "Every house is built at once with walkable floors. Houses follow their street when you move it.")
	# EINGÄNGE des gewählten Hauses: die Karte folgt der Auswahl (ein eigener Takt baut sie neu, wenn ein anderes Haus gewählt
	# wird – die Tafel selbst wird beim Auswählen nicht neu gebaut)
	var doors := VBoxContainer.new()
	doors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(doors)
	var follow := func() -> void:
		if not is_instance_valid(doors):
			return
		var id := _selected_id()
		if String(doors.get_meta("house", "")) == id:
			return
		doors.set_meta("house", id)
		for child in doors.get_children():
			if child is Timer:
				continue   # der Takt selbst bleibt
			doors.remove_child(child)
			child.queue_free()
		if id != "":
			_ug.entrances_panel(doors, id)
	var watch := Timer.new()
	watch.wait_time = 0.25
	watch.autostart = true
	watch.timeout.connect(follow)
	doors.add_child(watch)
	follow.call()
	Form.separator(box)
	var stats := Form.note(box, "", EditorTheme.COL_TEXT)
	ui.tool_panel._live(func() -> void:
		var n: int = live.houses().size()
		var text := "%d house%s on the map" % [n, "" if n == 1 else "s"]
		if stats.text != text:
			stats.text = text)
