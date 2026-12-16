extends RefCounted
## editor_bridges.gd – CITY › BRIDGES (Taste Y, Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): Brücken
## zwischen zwei Häusern – auf BEIDEN Kartenarten.
##   DRAW    Zeiger auf eine Fassade: ein leuchtendes Etagenband zeigt, WELCHE Etage gemeint ist – die offene Etage dieses
##           Hauses, sonst die Höhe des Zeigers an der Wand; [ ] (STRG+Rad) schiebt sie hoch und runter. Klick setzt den
##           Anfang (Haus A), dann Haus B anklicken: Die Brücke geht GERADE aus der Wand hinaus (wie SkybridgeKit und der
##           Planer sie bauen) und landet an der zugewandten Fassade von B auf der gleich hohen Etage.
##   REMOVE  Klick (oder Rechtsklick in jedem Modus) auf ein Deck löscht die Brücke.
## REGELN wie im Stadtbau (passages.gd, underground_plan.gd): ab Config.BRIDGE_MIN_LEVEL, beide Enden Haltestellen eines
## Aufzugs, Fußböden ±0,3 m gleich hoch, über einer Fahrbahn nur mit Deck ab Config.BRIDGE_STREET_MIN_DECK (Flugwagen fliegen
## 10 ± 2 m, die Streife 6 m), höchstens MAX_SPAN lang, kein höheres Haus dazwischen, ≤ PER_HOUSE Brücken je Haus (amber).
## Geist rot = geht nicht (Grund am Zeiger: „TOO LOW OVER STREET“, „LEVELS DIFFER“, „BLOCKED BY …“), amber = Hinweis,
## cyan = gut. EINE Übernahme = EIN Undo; Daten, Elemente und Zeichenhilfen kommen aus editor_underground.gd (eigene
## Instanz, die nie zeichnet) – freie Karte live (layout.bridges), Rasterstadt city.underground.bridges + F6.
## Werkzeug-Schnittstelle wie editor_houses.gd (mission_editor ruft alles über call()).

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")
const EditorUnderground = preload("res://scripts/editor/editor_underground.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")

const COL_OK := Color(0.35, 0.95, 1.0)
const COL_AMBER := Color(1.0, 0.8, 0.25)
const COL_RED := Color(1.0, 0.3, 0.25)
## Längste Brücke (UndergroundPlan.LONG_BRIDGE_GAP.y – so lang baut auch die Automatik)
const MAX_SPAN := 40.0
const MIN_SPAN := 0.3
## Mehr Brücken je Haus plant die Automatik nicht (amber, nicht verboten)
const PER_HOUSE := 2
## Ein Haus dazwischen ist frei, wenn sein Dach so weit unter dem Deck bleibt
const BLOCK_CLEAR := 0.5
## Fußböden beider Enden (= Passages.LEVEL_TOLERANCE)
const LEVEL_DY := 0.3
## Ein Ende so weit von den Hausecken weg (halbe Deckbreite + Rand)
const END_CORNER := 0.5
const SAMPLE_STEP := 1.0

var editor
var world
var live
var _ug                        # EditorUnderground (Daten, Elemente, Hilfen – zeichnet nie)
var _cursor := Vector2.INF
var _screen := Vector2.ZERO
var _mods := 0
var _hover := {}               # Fassade unter dem Zeiger: {"entry", "ref", "n", "point", "level", "y", "rect"} | {"el": Brücke}
var _ghost := {}
var _draft := {}               # Anfang (Haus A) wie _hover beim Klick
var _level_shift := 0          # [ ] verschiebt die Etage gegenüber der Zeigerhöhe (gilt für das Haus _shift_house)
var _shift_house = null
var _pressed := false
var _overlay: MeshInstance3D
var _overlay_key := ""
var _watching := false


func _init(mission_editor, editor_world, city_live) -> void:
	editor = mission_editor
	world = editor_world
	live = city_live
	_ug = EditorUnderground.new(mission_editor, editor_world, city_live)


# ==============================================================================
#  WERKZEUG-SCHNITTSTELLE
# ==============================================================================

func busy() -> bool:
	return not _draft.is_empty()


func cancel() -> void:
	_draft = {}
	_hover = {}
	_ghost = {}
	_cursor = Vector2.INF
	_pressed = false
	_overlay_key = "x"
	if _overlay != null and is_instance_valid(_overlay):
		(_overlay.mesh as ImmediateMesh).clear_surfaces()


func selection() -> Dictionary:
	return {}


func mode() -> String:
	return "remove" if String(editor.brush.get("bridge_mode", "draw")) == "remove" else "draw"


func press(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	_pressed = false
	_track(screen, hit, mods)
	if hit.is_empty() and _hover.is_empty():
		return false
	if mode() == "remove":
		if _hover.has("el"):
			_ug.remove_element(_hover["el"])
		else:
			editor.ui.toast("CLICK A BRIDGE DECK TO REMOVE IT", EditorTheme.COL_NEUTRAL)
	elif _draft.is_empty():
		_click_start()
	else:
		_click_end()
	_pressed = true
	_overlay_key = ""
	return true


func motion(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	_track(screen, hit, mods)
	_redraw()
	return busy()


func release(_screen_at: Vector2, _hit: Dictionary, _mods_now: int) -> bool:
	var was := _pressed
	_pressed = false
	return was


func right_click(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	if not _draft.is_empty():
		_draft = {}
		editor.ui.toast("CANCELLED")
		_overlay_key = ""
		return true
	_track(screen, hit, mods)
	var el: Dictionary = _ug.element_under(screen, _cursor, ["bridge"])
	if not el.is_empty():
		_ug.remove_element(el)
		return true
	return false


func key(event: InputEventKey) -> bool:
	var k := event.keycode
	if not _draft.is_empty() and k == KEY_ESCAPE:
		_draft = {}
		editor.ui.toast("CANCELLED")
		_overlay_key = ""
		return true
	return false


func process(_delta: float) -> void:
	_redraw()


## [ ], STRG+Rad: Etage des Anfangs (vor dem Klick am Zeiger, danach der gesetzte Anfang) hoch / runter
func scale_brush(factor: float) -> bool:
	if mode() != "draw":
		return false
	var step := 1 if factor > 1.0 else -1
	if not _draft.is_empty():
		var entry = _draft["entry"]
		var level := clampi(int(_draft["level"]) + step, 0, maxi(int(entry.floor_count) - 1, 0))
		_draft["level"] = level
		_draft["y"] = float(world.interiors.floor_world_y(entry, level))
		editor.ui.toast("BRIDGE START: %s" % Levels.label(level))
	else:
		_level_shift += step
		editor.ui.toast("BRIDGE FLOOR %s" % ("+%d" % _level_shift if _level_shift > 0 else str(_level_shift)))
	_overlay_key = ""
	return true


func cursor_text() -> String:
	return String(cursor_label().get("text", ""))


func cursor_label() -> Dictionary:
	_drop_stale()
	var lines := PackedStringArray()
	var at := Vector3.ZERO
	if mode() == "remove":
		if not _hover.has("el"):
			return {}
		var el: Dictionary = _hover["el"]
		lines.append("BRIDGE %s · CLICK = REMOVE" % String(el.get("id", "")))
		var pts: PackedVector3Array = el["pts"]
		at = pts[0].lerp(pts[pts.size() - 1], 0.5) + Vector3.UP * 1.5
		return {"pos": at, "text": "\n".join(lines), "color": COL_RED}
	if _draft.is_empty():
		if not _hover.has("level") or not EditorUnderground.valid(_hover.get("entry")):
			return {}
		lines.append("%s · %s · %d M" % [_ug.name_of(_hover["entry"]), Levels.label(int(_hover["level"])),
			roundi(float(_hover["y"]) - _ground(_hover["point"]))])
		if String(_ghost.get("severity", "ok")) != "red":
			lines.append("CLICK = START A BRIDGE HERE · [ ] = FLOOR")
		var p: Vector2 = _hover["point"]
		at = Vector3(p.x, float(_hover["y"]) + 1.6, p.y)
	else:
		var a: Vector2 = _draft["point"]
		var y := float(_draft["y"])
		if _ghost.has("b"):
			var b: Vector2 = _ghost["b"]
			lines.append("BRIDGE %d M · %s" % [roundi(float(_ghost.get("span", a.distance_to(b)))), Levels.label(int(_draft["level"]))])
			if _hover.has("entry") and int(_ghost.get("level_b", -1)) >= 0:
				lines.append("→ %s · %s" % [_ug.name_of(_hover["entry"]), Levels.label(int(_ghost["level_b"]))])
			if String(_ghost.get("severity", "ok")) != "red":
				lines.append("CLICK = BUILD")
			var mid := a.lerp(b, 0.5)
			at = Vector3(mid.x, y + 1.6, mid.y)
		else:
			lines.append("CLICK THE HOUSE ACROSS · ESC = CANCEL")
			var c := _cursor if _cursor != Vector2.INF else a
			at = Vector3(c.x, y + 1.6, c.y)
	var reason := String(_ghost.get("reason", ""))
	if reason != "":
		lines.append(reason.to_upper())
	return {"pos": at, "text": "\n".join(lines), "color": _severity_color(_ghost)}


func status_hint() -> String:
	var tail := "" if _ug.freeform() else " · grid city: REBUILD CITY (F6) builds it"
	if mode() == "remove":
		return "Click a bridge deck to remove it · CTRL+Z brings it back"
	if not _draft.is_empty():
		return "Click the house across – the bridge goes straight out of the wall · [ ] = start floor · ESC = cancel"
	return "Point at a facade: the glowing band is the floor (open floor, pointer height, [ ]) · click = start, then the house across" + tail


# ==============================================================================
#  ZEIGER
# ==============================================================================

func _track(screen: Vector2, hit: Dictionary, mods: int) -> void:
	_screen = screen
	_mods = mods
	_cursor = Vector2((hit["pos"] as Vector3).x, (hit["pos"] as Vector3).z) if not hit.is_empty() and hit["pos"] is Vector3 \
		else Vector2.INF
	_hover = {}
	_ghost = {}
	if mode() == "remove":
		var el: Dictionary = _ug.element_under(screen, _cursor, ["bridge"])
		if not el.is_empty():
			_hover = {"el": el}
		return
	var pick: Dictionary = world.pick_building_hit(editor.cam.camera, screen)
	var entry = pick.get("entry") if not pick.is_empty() else null
	if entry != null and _ug.ref_of(entry) == "":
		entry = null
	if _draft.is_empty():
		if entry == null:
			return
		_hover = _facade_pick(entry, pick["at"], int(pick.get("level", 0)))
		_ghost = _check_start(_hover)
		return
	if entry == null:
		return
	if entry == _draft["entry"]:
		_hover = {"entry": entry, "ref": _ug.ref_of(entry)}
		_ghost = {"severity": "red", "reason": "THAT IS THE START HOUSE – CLICK THE HOUSE ACROSS"}
		return
	_hover = {"entry": entry, "ref": _ug.ref_of(entry)}
	_ghost = check_bridge(_draft, entry)


## Fassade und Etage am Trefferpunkt: nächste Hauswand, Punkt darauf (von den Ecken weg), Etage = offene Etage dieses
## Hauses, sonst die Wandhöhe am Zeiger, verschoben um [ ]
func _facade_pick(entry, at: Vector3, hit_level: int) -> Dictionary:
	var r: Rect2 = EditorUnderground.entry_rect(entry)
	var p := Vector2(at.x, at.z)
	var dists: Array[float] = [absf(p.x - r.position.x), absf(p.x - r.end.x), absf(p.y - r.position.y), absf(p.y - r.end.y)]
	var normals: Array[Vector2] = [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]
	var faces: Array[float] = [r.position.x, r.end.x, r.position.y, r.end.y]
	var best := 0
	for i in range(1, 4):
		if dists[i] < dists[best]:
			best = i
	var n := normals[best]
	var along_x := best >= 2
	var margin := Config.PASSAGE_BRIDGE_WIDTH / 2.0 + END_CORNER
	var lo := (r.position.x if along_x else r.position.y) + margin
	var hi := (r.end.x if along_x else r.end.y) - margin
	var along := clampf(p.x if along_x else p.y, lo, maxf(lo, hi))
	var point := Vector2(along, faces[best]) if along_x else Vector2(faces[best], along)
	if entry != _shift_house:
		_shift_house = entry
		_level_shift = 0
	var level := hit_level
	var shown: Variant = world.get("shown_level")
	if world.get("shown_entry") == entry and shown is int and Levels.is_upper(int(shown)):
		level = int(shown)
	level = clampi(level + _level_shift, 0, maxi(int(entry.floor_count) - 1, 0))
	return {"entry": entry, "ref": _ug.ref_of(entry), "n": n, "point": point, "level": level,
		"y": float(world.interiors.floor_world_y(entry, level)), "rect": r, "narrow": hi < lo}


func _check_start(h: Dictionary) -> Dictionary:
	var g := {"severity": "ok", "reason": ""}
	var entry = h["entry"]
	var level := int(h["level"])
	if level < Config.BRIDGE_MIN_LEVEL:
		return _red(g, "BRIDGES START AT FLOOR %d – AIM HIGHER OR PRESS ]" % Config.BRIDGE_MIN_LEVEL)
	if (entry.lift as Dictionary).is_empty():
		return _red(g, "%s HAS NO LIFT – NOBODY COULD REACH A BRIDGE" % _ug.name_of(entry))
	if not bool(world.interiors.is_stop(entry, level)):
		return _red(g, "THE LIFT DOES NOT STOP ON %s" % Levels.label(level))
	if bool(h.get("narrow", false)):
		return _red(g, "THIS WALL IS TOO NARROW FOR A BRIDGE")
	if bridges_of(String(h["ref"])) >= PER_HOUSE:
		_amber(g, "%s ALREADY HAS %d BRIDGES" % [_ug.name_of(entry), bridges_of(String(h["ref"]))])
	return g


## Brücke vom gesetzten Anfang a zum Haus b prüfen: gerade aus der Wand, Landepunkt auf der zugewandten Fassade von b.
## {"severity", "reason", "b": Vector2, "span", "level_b"}
func check_bridge(a: Dictionary, b_entry) -> Dictionary:
	var g := {"severity": "ok", "reason": "", "level_b": -1}
	var n: Vector2 = a["n"]
	var pa: Vector2 = a["point"]
	var ya := float(a["y"])
	var rb: Rect2 = EditorUnderground.entry_rect(b_entry)
	var face := INF
	if n.x > 0.5 and rb.position.x >= pa.x - 0.01:
		face = rb.position.x
	elif n.x < -0.5 and rb.end.x <= pa.x + 0.01:
		face = rb.end.x
	elif n.y > 0.5 and rb.position.y >= pa.y - 0.01:
		face = rb.position.y
	elif n.y < -0.5 and rb.end.y <= pa.y + 0.01:
		face = rb.end.y
	if face == INF:
		g["b"] = _cursor if _cursor != Vector2.INF else pa + n * 4.0
		return _red(g, "NOT ACROSS FROM THE START – A BRIDGE GOES STRAIGHT OUT OF THE WALL")
	var pb := Vector2(face, pa.y) if absf(n.x) > 0.5 else Vector2(pa.x, face)
	g["b"] = pb
	var span := pa.distance_to(pb)
	g["span"] = span
	var along := pa.y if absf(n.x) > 0.5 else pa.x
	var b_lo := (rb.position.y if absf(n.x) > 0.5 else rb.position.x) + Config.PASSAGE_BRIDGE_WIDTH / 2.0
	var b_hi := (rb.end.y if absf(n.x) > 0.5 else rb.end.x) - Config.PASSAGE_BRIDGE_WIDTH / 2.0
	if along < b_lo or along > b_hi:
		return _red(g, "MISSES %s – MOVE THE START ALONG THE WALL" % _ug.name_of(b_entry))
	if span > MAX_SPAN:
		return _red(g, "TOO LONG – %d M (MAX %d M)" % [roundi(span), roundi(MAX_SPAN)])
	if span < MIN_SPAN:
		return _red(g, "THE HOUSES TOUCH – NO ROOM FOR A BRIDGE")
	if (b_entry.lift as Dictionary).is_empty():
		return _red(g, "%s HAS NO LIFT – NOBODY COULD LEAVE THE BRIDGE" % _ug.name_of(b_entry))
	var lb := level_at_height(b_entry, ya)
	if lb < 0:
		return _red(g, "LEVELS DIFFER – %s HAS NO LIFT STOP AT %.1f M" % [_ug.name_of(b_entry), ya])
	g["level_b"] = lb
	var blocker := _blocking_house(pa, pb, ya, [a["entry"], b_entry])
	if blocker != "":
		return _red(g, "BLOCKED BY %s" % blocker)
	var deck := street_deck(pa, pb, ya)
	if deck < Config.BRIDGE_STREET_MIN_DECK:
		return _red(g, "TOO LOW OVER STREET – DECK %d M, NEEDS %d M (SKY CARS)" % [roundi(deck),
			roundi(Config.BRIDGE_STREET_MIN_DECK)])
	var b_ref := String(_ug.ref_of(b_entry))
	for pair: Array in [[String(a["ref"]), a["entry"]], [b_ref, b_entry]]:
		if bridges_of(String(pair[0])) >= PER_HOUSE:
			_amber(g, "%s ALREADY HAS %d BRIDGES" % [_ug.name_of(pair[1]), bridges_of(String(pair[0]))])
	if _ug.connected(String(a["ref"]), b_ref, "bridges"):
		_amber(g, "ALREADY CONNECTED – THIS IS A SECOND BRIDGE")
	return g


## Etage von entry, deren Fußboden y am nächsten liegt (±LEVEL_DY), ab BRIDGE_MIN_LEVEL, unter dem Dach, mit Haltestelle
## des Aufzugs; -1 = keine
func level_at_height(entry, y: float) -> int:
	var best := -1
	var best_d := LEVEL_DY
	for level in range(Config.BRIDGE_MIN_LEVEL, int(entry.floor_count)):
		if not bool(world.interiors.is_stop(entry, level)):
			continue
		var d := absf(float(world.interiors.floor_world_y(entry, level)) - y)
		if d <= best_d:
			best_d = d
			best = level
	return best


## Höheres Haus zwischen den Fassaden (sein Dach reicht über das Deck): Name, leer = frei
func _blocking_house(pa: Vector2, pb: Vector2, y: float, own: Array) -> String:
	var length := pa.distance_to(pb)
	if length < 1.0:
		return ""
	var box := Rect2(pa, Vector2.ZERO).expand(pb).grow(Config.PASSAGE_BRIDGE_WIDTH)
	var cands: Array = []
	for entry in _ug.entries_near(box):
		if own.has(entry) or float(world.top_y(entry)) < y - BLOCK_CLEAR:
			continue
		cands.append([entry, EditorUnderground.entry_rect(entry)])
	if cands.is_empty():
		return ""
	var s := 0.5
	while s <= length - 0.5:
		var q := pa.lerp(pb, s / length)
		for c: Array in cands:
			if (c[1] as Rect2).has_point(q):
				return _ug.name_of(c[0])
		s += SAMPLE_STEP
	return ""


## Kleinste Deckhöhe über einer Fahrbahn unter der Brücke (INF = keine Straße darunter). Freie Karte: Mittellinie näher
## als halbe Breite + 0,5 m; Raster: wie Passages._over_street.
func street_deck(pa: Vector2, pb: Vector2, y: float) -> float:
	var length := pa.distance_to(pb)
	var deck := INF
	var steps := maxi(int(ceil(length / SAMPLE_STEP)), 1)
	for k in range(0, steps + 1):
		var q := pa.lerp(pb, float(k) / float(steps))
		var over := false
		if _ug.freeform():
			over = not (live.road_near(q, 0.5) as Dictionary).is_empty()
		else:
			over = EditorUnderground.grid_street(q)
		if over:
			deck = minf(deck, y - _ground(q))
	return deck


## Brücken an diesem Haus (Datei + gebaute automatische)
func bridges_of(ref: String) -> int:
	var n := 0
	var lists: Dictionary = _ug._lists()
	for d: Variant in lists.get("bridges", []):
		if d is Dictionary and _ug._touches(d, ref):
			n += 1
	var entry = _ug.entry_of(ref)
	if entry == null:
		return n
	for el: Dictionary in _ug.elements():
		if String(el["kind"]) == "bridge" and bool(el.get("auto", false)) and String(el.get("state", "")) == "built" \
				and (el.get("entries", []) as Array).has(entry):
			n += 1
	return n


# ==============================================================================
#  KLICKS
# ==============================================================================

func _click_start() -> void:
	if not _hover.has("entry"):
		editor.ui.toast("CLICK A FACADE – THE BRIDGE STARTS ON THAT FLOOR", EditorTheme.COL_NEUTRAL)
		return
	if String(_ghost.get("severity", "ok")) == "red":
		editor.ui.toast(String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
		return
	_draft = _hover.duplicate()
	editor.ui.toast("BRIDGE FROM %s · %s – NOW CLICK THE HOUSE ACROSS" % [_ug.name_of(_draft["entry"]),
		Levels.label(int(_draft["level"]))])


func _click_end() -> void:
	if not _hover.has("entry") or _hover["entry"] == _draft["entry"]:
		editor.ui.toast("CLICK THE HOUSE ACROSS – ESC CANCELS", EditorTheme.COL_NEUTRAL)
		return
	if String(_ghost.get("severity", "ok")) == "red":
		editor.ui.toast("CAN'T BUILD THIS BRIDGE – " + String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
		return
	var a_ref := String(_draft["ref"])
	var b_ref := String(_hover["ref"])
	var la := int(_draft["level"])
	var lb := int(_ghost["level_b"])
	var pa: Vector2 = _draft["point"]
	var pb: Vector2 = _ghost["b"]
	var pts := PackedVector2Array([pa, pb])
	var made: Array = []
	_ug.change("Bridge", func(target) -> void:
		made.append(CityEdits.ug_add_bridge(target, {"house": a_ref, "level": la}, {"house": b_ref, "level": lb}, pts)))
	var id := String(made[0]) if not made.is_empty() else "?"
	_draft = {}
	_hover = {}
	_ghost = {}
	editor.ui.toast("BRIDGE %s BUILT · %d M · %s ↔ %s%s" % [id, roundi(pa.distance_to(pb)), Levels.label(la),
		Levels.label(lb), " · CTRL+Z UNDOES" if _ug.freeform() else " · PLANNED – REBUILD CITY (F6) TO SEE IT"])


## Häuser, die inzwischen neu gebaut wurden (freie Karte: jede Übernahme), nicht mehr anfassen: Anfang über seine Kennung neu
## holen (gleiche Fassade, gleiche Etage), sonst abbrechen; Zeiger-Stand verwerfen
func _drop_stale() -> void:
	if not _draft.is_empty() and not EditorUnderground.valid(_draft.get("entry")):
		var fresh = _ug.entry_of(String(_draft.get("ref", "")))
		if fresh != null:
			_draft["entry"] = fresh
			_draft["rect"] = EditorUnderground.entry_rect(fresh)
			_draft["y"] = float(world.interiors.floor_world_y(fresh, int(_draft["level"])))
		else:
			_draft = {}
	if _hover.has("entry") and not EditorUnderground.valid(_hover["entry"]):
		_hover = {}
		_ghost = {}


static func _red(g: Dictionary, why: String) -> Dictionary:
	g["severity"] = "red"
	g["reason"] = why
	return g


static func _amber(g: Dictionary, why: String) -> void:
	if String(g.get("severity", "ok")) == "ok":
		g["severity"] = "amber"
		g["reason"] = why


func _severity_color(g: Dictionary) -> Color:
	match String(g.get("severity", "ok")):
		"red":
			return COL_RED
		"amber":
			return COL_AMBER
	return COL_OK


static func _ground(p: Vector2) -> float:
	return Terrain.ground_at(p.x, p.y)


# ==============================================================================
#  ÜBERLAGERUNG
# ==============================================================================

func _redraw() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Overlay.make(editor, "BridgeToolOverlay", 9)
	_watch()
	_drop_stale()
	var dist: float = editor.cam.distance
	var key := "%s|%s|%s|%s|%s|%d" % [mode(), str(_ghost), str(_hover), str(_draft), _ug._elements_key(_ug.passages()),
		roundi(log(maxf(dist, 1.0)) * 12.0)]
	if key == _overlay_key:
		return
	_overlay_key = key
	var m := Overlay.begin(_overlay)
	var w := Overlay.px_width(dist, 3.0)
	var hot := ""
	if _hover.get("el") is Dictionary:
		hot = String((_hover["el"] as Dictionary).get("id", ""))
	_ug.draw_elements(m, w, hot, ["bridge"])
	if mode() == "draw":
		if _draft.is_empty():
			if _hover.has("rect"):
				_draw_floor_band(m, w, _hover, _severity_color(_ghost))
		else:
			_draw_floor_band(m, w, _draft, COL_OK)
			_draw_deck_ghost(m, w)
	m.surface_end()


## Etagenband an der Fassade: Linie über die ganze Wand in Fußbodenhöhe, Kästchen am Anfangspunkt, Stab zum Boden
func _draw_floor_band(m: ImmediateMesh, w: float, h: Dictionary, color: Color) -> void:
	var r: Rect2 = h["rect"]
	var n: Vector2 = h["n"]
	var p: Vector2 = h["point"]
	var y := float(h["y"]) + 0.05
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	if absf(n.x) > 0.5:
		a = Vector2(p.x, r.position.y)
		b = Vector2(p.x, r.end.y)
	else:
		a = Vector2(r.position.x, p.y)
		b = Vector2(r.end.x, p.y)
	var out := n * 0.15
	EditorUnderground.band3(m, Vector3(a.x + out.x, y, a.y + out.y), Vector3(b.x + out.x, y, b.y + out.y), w * 1.6,
		Color(color, 0.95))
	var half := Config.PASSAGE_BRIDGE_WIDTH / 2.0
	var t := Vector2(-n.y, n.x) * half
	var o := p + n * 0.6
	EditorUnderground.band3(m, Vector3(o.x - t.x, y, o.y - t.y), Vector3(o.x + t.x, y, o.y + t.y), 1.2, Color(color, 0.45))
	Overlay.post(m, p + n * 0.3, _ground(p), y, w, Color(color, 0.5))


## Geistdeck vom Anfang bis zur Landestelle auf B (echte Breite blass, Kanten kräftig), Stäbe an beiden Enden
func _draw_deck_ghost(m: ImmediateMesh, w: float) -> void:
	var pa: Vector2 = _draft["point"]
	var y := float(_draft["y"]) + 0.05
	var pb := Vector2.INF
	if _ghost.has("b"):
		pb = _ghost["b"]
	elif _cursor != Vector2.INF:
		var n: Vector2 = _draft["n"]
		pb = pa + n * maxf((_cursor - pa).dot(n), 1.0)
	if pb == Vector2.INF:
		return
	var color := _severity_color(_ghost) if _ghost.has("b") else COL_OK
	var a3 := Vector3(pa.x, y, pa.y)
	var b3 := Vector3(pb.x, y, pb.y)
	EditorUnderground.band3(m, a3, b3, Config.PASSAGE_BRIDGE_WIDTH, Color(color, 0.3))
	var d := (pb - pa).normalized()
	var side := Vector2(-d.y, d.x) * Config.PASSAGE_BRIDGE_WIDTH / 2.0
	for s: float in [-1.0, 1.0]:
		var off := Vector3(side.x * s, 0.0, side.y * s)
		EditorUnderground.band3(m, a3 + off, b3 + off, w, Color(color, 0.95))
	Overlay.post(m, pb, _ground(pb), y, w, Color(color, 0.5))
	if _hover.has("entry") and _hover["entry"] != _draft["entry"]:
		Overlay.outline(m, EditorUnderground.entry_poly(_hover["entry"]), w, Color(color, 0.8))


## Überlagerung weg, sobald ein anderes Werkzeug dran ist (wie editor_underground._watch)
func _watch() -> void:
	if _watching or not (editor is Node) or not (editor as Node).is_inside_tree():
		return
	var tree := (editor as Node).get_tree()
	if tree == null:
		return
	tree.process_frame.connect(_on_frame)
	_watching = true


func _on_frame() -> void:
	if editor == null or not is_instance_valid(editor) or not (editor as Node).is_inside_tree():
		_unwatch()
		return
	if editor.call("city_tool") == self:
		return
	cancel()
	_unwatch()


func _unwatch() -> void:
	if not _watching:
		return
	_watching = false
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_on_frame):
		tree.process_frame.disconnect(_on_frame)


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
	for m: Array in [["draw", "BRIDGE", "Click a facade (the glowing band is the floor), then the house across"],
			["remove", "✕ REMOVE", "Click a bridge deck to remove it"]]:
		var key := String(m[0])
		var b := Button.new()
		b.text = String(m[1])
		b.toggle_mode = true
		b.button_pressed = mode() == key
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(m[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			brush["bridge_mode"] = key
			cancel()
			ui.refresh_tool())
		grid.add_child(b)
	var card := Form.card(box, EditorTheme.COL_CYAN.darkened(0.3))
	Form.heading(card, "CHOSEN: " + ("REMOVE" if mode() == "remove" else "SKY BRIDGE"))
	Form.note(card, "Floor %d and up · both floors at the same height · over a street only from %d m (sky cars fly at 10 m) · up to %d m long" % [
		Config.BRIDGE_MIN_LEVEL, roundi(Config.BRIDGE_STREET_MIN_DECK), roundi(MAX_SPAN)], EditorTheme.COL_TEXT)
	Form.hint(box, "1. Point at a facade – the glowing band shows the floor (the open floor, the pointer height or [ ]).\n" +
		"2. Click, then click the house across – the bridge goes straight out of the wall.\n" +
		"3. Red = not possible, the reason is at the pointer. Right-click a deck removes it.")
	Form.separator(box)
	var stats := Form.note(box, "", EditorTheme.COL_TEXT)
	ui.tool_panel._live(func() -> void:
		if not is_instance_valid(stats):
			return
		var n := 0
		for el: Dictionary in _ug.elements():
			if String(el["kind"]) == "bridge" and String(el.get("state", "")) != "removed":
				n += 1
		var text := "%d bridge%s on the map" % [n, "" if n == 1 else "s"]
		if stats.text != text:
			stats.text = text)
