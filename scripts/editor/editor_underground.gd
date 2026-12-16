extends RefCounted
## editor_underground.gd – CITY › UNDERGROUND (Taste U, Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4):
## Keller, Straßeneingänge (Treppenkiosks), Tunnel und versiegelte Haustüren – auf BEIDEN Kartenarten. Fünf Modi:
##   BASEMENT  Klick auf ein Haus: 0 → 1 → 2 Keller, Rechtsklick (oder [ ]) rückwärts. Landmarken und Cyber Labs: rot.
##   ENTRANCE  Zeiger auf dem Gehweg vor einer Fassade (bis FACADE_REACH): KELLERKIOSK längs an der Wand, unten der Ausgang in
##             DIESER Kellerwand; R dreht die Tür um. Auf offener Fläche: PLATZKIOSK (R dreht 45°, UMSCHALT+R 15°) – nach dem
##             Klick verlangt er seinen Tunnel: Knicke auf den Boden klicken, dann das Haus. Kiosk + Tunnel = EINE Übernahme.
##   TUNNEL    Haus A klicken, Knicke klicken (UMSCHALT = achsparallel, Rücktaste/Rechtsklick nimmt den letzten zurück), dann
##             Haus B oder einen Platzkiosk ohne Tunnel. Ebene B1/B2 in der Tafel. Fehlt ein Keller, kommt er mit (amber).
##   DOORS     Nutzerwunsch 2026-10-20 (W2): „ich kann auch gebäude eingänge entfernen, sodass manche gebäude nur durch
##             tunnel zu erreichen“ – Klick auf eine Türmarke versiegelt bzw. öffnet DIESE Tür, Klick aufs Haus alle. Ohne
##             Tunnel, Kiosk oder Brücke warnt es rot: „NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE“.
##   REMOVE    Klick auf Tunnel, Kiosk oder Brücke löscht (ein Platzkiosk und sein Tunnel gehen zusammen). Automatische der
##             Rasterstadt landen in city.underground.removed. Rechtsklick auf ein Element löscht in JEDEM Modus.
## GEIST rot = geht nicht (der Grund steht am Zeiger), amber = geht mit Hinweis (z. B. „bekommt einen Keller“), cyan = gut.
## Bestehende Durchgänge zeichnet das Werkzeug schematisch (grün gebaut, blass automatisch, amber geplant/vor F6, rot vom
## Register abgelehnt), Kiosks als Grundfläche mit Türpfeil.
## ÜBERNAHME = EIN Undo: freie Karte über editor.city_edit (live – editor_city_live baut Häuser und Durchgänge neu, ohne Bake),
## Rasterstadt über editor.edit (nur Daten; zu sehen nach REBUILD CITY F6, die Tafel zeigt NOT BUILT YET).
## DATEN (mission_data.gd / city_model.gd; Ebenen im Speicher INTERN 28/29, save_file schreibt -1/-2):
##   freie Karte  layout.tunnels/bridges/entrances (Häuser über ihre Kennung), house.basement 0..2, house.sealed
##   Raster       city.underground {auto, houses {"x,z": n}, sealed {"x,z": …}, tunnels[], bridges[], entrances[], removed[]}
##                (Häuser über die Grundrissmitte, UndergroundPlan.house_key, Fangradius 1 m)
##   sealed       [] | "all" | [Seiten 0..3 wie door.side: 0 = lokal +Z, 1 = +X, 2 = −Z, 3 = −X] (Raster: Weltachsen)
## Alle Schreibzugriffe laufen über change() und GENs Datenschnittstelle CityEdits.ug_* (city_edits.gd, „UNTERGRUND-DATEN
## FÜR DEN EDITOR“) – EINE Stelle. editor_bridges.gd und editor_houses.gd benutzen dieselben Helfer über eine eigene Instanz
## (die nie zeichnet). Gelesen wird nur lesend (_ug, _lists …): ug_section legte fehlende Teile an und änderte so den Stand,
## mit dem NOT BUILT YET vergleicht.
## Werkzeug-Schnittstelle wie editor_houses.gd (mission_editor ruft alles über call(): busy, cancel, press, motion, release,
## right_click, key, process, scale_brush, cursor_label, status_hint, build_panel).

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")

const MODES := ["basement", "entrance", "tunnel", "doors", "remove"]
const MODE_NAMES := {"basement": "BASEMENT", "entrance": "STREET ENTRANCE", "tunnel": "TUNNEL", "doors": "SEAL DOORS",
	"remove": "REMOVE"}
const MODE_HELP := {
	"basement": "Click a house: 0 → 1 → 2 basement levels (right-click or [ ] goes back). Basements are reached by the lift.",
	"entrance": "Point at the sidewalk next to a house: a stair kiosk down into its basement (R turns the door). " +
		"On open paving: a metro kiosk – then click its tunnel's bends and the house it leads to.",
	"tunnel": "Click house A, click bends on the ground (SHIFT = along the axes), then click house B. " +
		"Missing basements are added.",
	"doors": "Click a door marker to seal or open that door – click the house to seal or open all. " +
		"A sealed house is reached only by tunnel, street entrance or bridge.",
	"remove": "Click a tunnel, street entrance or bridge to remove it. Right-click removes in every mode."}
const COL_OK := Color(0.35, 0.95, 1.0)
const COL_AMBER := Color(1.0, 0.8, 0.25)
const COL_RED := Color(1.0, 0.3, 0.25)
## Kellergrün wie floor_picker COL_BASEMENT (Etagenleiste B1/B2 im Spiel)
const COL_UG := Color(0.45, 1.0, 0.6)
const COL_OPEN := Color(0.35, 1.0, 0.5)
## Weglänge eines Tunnels höchstens (= Passages.MAX_LENGTH) – länger lehnt das Register ab
const TUNNEL_MAX := 140.0
## Platzkiosk-Tunnel ab hier amber (UndergroundPlan.PLAZA_TUNNEL_MAX: so weit plant die Automatik höchstens)
const PLAZA_LONG := 60.0
## Fußböden beider Enden höchstens so weit auseinander (= Passages.LEVEL_TOLERANCE)
const LEVEL_DY := 0.3
## Gang zum Platzkiosk mindestens (= Passages.ENTRANCE_TUNNEL_MIN)
const KIOSK_TUNNEL_MIN := 2.0
## Kellerkiosk: so weit vor einer Fassade rastet der Geist an ihr ein (Gehweg + 1 m Luft; Raster und neue freie
## Straßen 5,5 m seit 2026-10-21, vorher 3,5 -> 4,5)
const FACADE_REACH := Config.SIDEWALK_SETBACK + 1.0
## Mitte zu Mitte zweier Kiosks mindestens
const KIOSK_CLEAR := 3.5
## Türmarke so weit vor der Wand; Türspur um den Kiosk (Türen der Häuser bleiben frei)
const DOOR_OUT := 0.9
const DOOR_LANE_GROW := 0.8
## Bildpunkte, in denen eine Türmarke / Brücke den Zeiger fängt
const PICK_PX := 16.0
## Fremder Keller im Weg: Proben alle SAMPLE_STEP m, ohne END_SKIP an den eigenen Fassaden (wie Passages._foreign_basement)
const END_SKIP := 1.0
const SAMPLE_STEP := 1.0
## Platzkiosk drehen (R, UMSCHALT+R)
const PLAZA_TURN := 45.0
const PLAZA_TURN_FINE := 15.0
## Keller und versiegelte Türen werden in diesem Umkreis um die Kamera eingefärbt (Rasterstadt: Tausende Häuser)
const SHOW_REACH := 260.0
const SIDE_NAMES := ["+Z", "+X", "−Z", "−X"]

var editor
var world
var live
var _cursor := Vector2.INF     # Bodenpunkt unter dem Zeiger (x/z)
var _screen := Vector2.ZERO
var _mods := 0
var _hover := {}               # was unter dem Zeiger liegt: {"what": "house"|"kiosk"|"element", "entry", "ref", ...}
var _ghost := {}               # Vorschau des nächsten Klicks: {"severity": ok|amber|red, "reason", ...}
var _draft := {}               # angefangener Vorgang: {"kind": "tunnel"|"plaza", ...}
var _pressed := false          # dieser Klick gehörte dem Werkzeug (release meldet es zurück)
var _overlay: MeshInstance3D
var _overlay_key := ""
var _cache := {}               # {"key", "list"}: Elemente (Tunnel, Kiosks, Brücken) für Zeichnen und Treffer
var _built_ug := ""            # Rasterstadt: city.underground, mit dem die Stadt gebaut ist (NOT BUILT YET)
var _watching := false


func _init(mission_editor, editor_world, city_live) -> void:
	editor = mission_editor
	world = editor_world
	live = city_live
	if not freeform():
		_built_ug = _ug_json()


# ==============================================================================
#  WERKZEUG-SCHNITTSTELLE
# ==============================================================================

func busy() -> bool:
	return not _draft.is_empty()


func cancel() -> void:
	_draft = {}
	_ghost = {}
	_hover = {}
	_cursor = Vector2.INF
	_pressed = false
	_overlay_key = "x"
	if _overlay != null and is_instance_valid(_overlay):
		(_overlay.mesh as ImmediateMesh).clear_surfaces()


func selection() -> Dictionary:
	return {}


func mode() -> String:
	var m := String(editor.brush.get("ug_mode", "basement"))
	return m if MODES.has(m) else "basement"


func press(screen: Vector2, hit: Dictionary, mods: int) -> bool:
	_pressed = false
	_track(screen, hit, mods)
	if hit.is_empty() and _hover.is_empty():
		return false
	match mode():
		"basement":
			_click_basement(1)
		"entrance":
			_click_entrance()
		"tunnel":
			_click_tunnel()
		"doors":
			_click_doors()
		"remove":
			_click_remove()
	_pressed = true
	_cache = {}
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
	_track(screen, hit, mods)
	if not _draft.is_empty():
		_undo_point()
		return true
	if mode() == "basement" and _hover.has("entry"):
		_click_basement(-1)
		return true
	var el := element_under(screen, _cursor, ["tunnel", "entrance", "bridge"])
	if not el.is_empty():
		remove_element(el)
		return true
	return false


func key(event: InputEventKey) -> bool:
	var k := event.keycode
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if not _draft.is_empty():
		if k == KEY_ESCAPE:
			_draft = {}
			editor.ui.toast("CANCELLED")
			_overlay_key = ""
			return true
		if k == KEY_BACKSPACE or k == KEY_DELETE or (ctrl and k == KEY_Z):
			_undo_point()
			return true
		if ctrl or (k >= KEY_F1 and k <= KEY_F12):
			return false
		return true   # Ziffern und Werkzeugtasten wechseln mitten im Tunnel nicht das Werkzeug
	if ctrl:
		return false
	if k == KEY_R and mode() == "entrance":
		_turn_kiosk(event.shift_pressed)
		return true
	return false


func process(_delta: float) -> void:
	_redraw()


## [ ], STRG+Rad: im Modus BASEMENT die Keller des Hauses unter dem Zeiger
func scale_brush(factor: float) -> bool:
	if mode() != "basement" or not _hover.has("entry"):
		return false
	_click_basement(1 if factor > 1.0 else -1)
	return true


func cursor_text() -> String:
	return String(cursor_label().get("text", ""))


func cursor_label() -> Dictionary:
	_drop_stale()
	if _cursor == Vector2.INF and _hover.is_empty():
		return {}
	var lines := PackedStringArray()
	var at := _label_at()
	match mode():
		"basement":
			if not _hover.has("entry"):
				return {}
			var now := int(_ghost.get("now", 0))
			lines.append("%s · %s" % [name_of(_hover["entry"]), _plural(now, "BASEMENT")])
			if String(_ghost.get("severity", "ok")) != "red":
				var next := int(_ghost.get("next", 0))
				lines.append("CLICK = %s · RIGHT-CLICK = BACK" % (_plural(next, "BASEMENT") if next > 0 else "NO BASEMENT"))
		"entrance":
			lines.append_array(_entrance_lines())
		"tunnel":
			lines.append_array(_tunnel_lines())
		"doors":
			lines.append_array(_door_lines())
		"remove":
			if not _hover.has("el"):
				return {}
			var el: Dictionary = _hover["el"]
			lines.append("%s %s · CLICK = REMOVE" % [_element_word(el), String(el.get("id", ""))])
			if bool(el.get("auto", false)):
				lines.append("AUTOMATIC – STAYS AWAY AFTER REBUILD CITY (F6)")
	if lines.is_empty():
		return {}
	var reason := String(_ghost.get("reason", ""))
	if reason != "":
		lines.append(reason.to_upper())
	return {"pos": at, "text": "\n".join(lines), "color": _severity_color(_ghost) if not _ghost.is_empty() else COL_OK}


func status_hint() -> String:
	var tail := "" if freeform() else " · grid city: REBUILD CITY (F6) builds it"
	match mode():
		"basement":
			return "Click a house: 0 → 1 → 2 basements · right-click or [ ] = fewer · reached by the lift" + tail
		"entrance":
			if String(_draft.get("kind", "")) == "plaza":
				return "Click bends of its tunnel on the ground · click the house it leads to · BACKSPACE = last bend · ESC = cancel"
			return "Sidewalk next to a house = stair kiosk into its basement · open paving = metro kiosk with a tunnel · R = turn" + tail
		"tunnel":
			if not _draft.is_empty():
				return "Click bends · SHIFT = along the axes · click house B (or a metro kiosk) to finish · BACKSPACE = last bend · ESC = cancel"
			return "Click a house to start a tunnel in its basement · level B1/B2 in the panel" + tail
		"doors":
			return "Click a door marker = seal / open it · click the house = all doors · sealed houses need a tunnel, entrance or bridge" + tail
		"remove":
			return "Click a tunnel, street entrance or bridge to remove it · CTRL+Z brings it back"
	return ""


# ==============================================================================
#  ZEIGER: WAS LIEGT DARUNTER, WAS TÄTE EIN KLICK
# ==============================================================================

func _track(screen: Vector2, hit: Dictionary, mods: int) -> void:
	_screen = screen
	_mods = mods
	_cursor = _flat(hit["pos"]) if not hit.is_empty() else Vector2.INF
	_hover = {}
	_ghost = {}
	match mode():
		"basement":
			_track_basement()
		"entrance":
			_track_entrance()
		"tunnel":
			_track_tunnel()
		"doors":
			_track_doors()
		"remove":
			var el := element_under(screen, _cursor, ["tunnel", "entrance", "bridge"])
			if not el.is_empty():
				_hover = {"what": "element", "el": el}
				_ghost = {"severity": "red", "reason": ""}


func _track_basement() -> void:
	var entry = house_under(_screen, _cursor)
	if entry == null:
		return
	var ref := ref_of(entry)
	_hover = {"what": "house", "entry": entry, "ref": ref}
	var now := basements_now(ref, entry)
	var next := (now + 1) % (Levels.MAX_BASEMENTS + 1)
	_ghost = {"severity": "ok", "reason": "", "now": now, "next": next}
	var why := basement_blocked(entry)
	if why != "":
		_ghost["severity"] = "red"
		_ghost["reason"] = why
		return
	var lost := passages_needing(ref, next)
	if lost > 0:
		_ghost["severity"] = "amber"
		_ghost["reason"] = "THIS HOUSE LOSES %s (TUNNEL OR ENTRANCE)" % _plural(lost, "PASSAGE")


func _track_entrance() -> void:
	if String(_draft.get("kind", "")) == "plaza":
		_track_plaza_tunnel()
		return
	if _cursor == Vector2.INF:
		return
	_ghost = entrance_ghost(_cursor)


func _track_tunnel() -> void:
	var entry = house_under(_screen, _cursor)
	var level := int(_draft.get("level", tunnel_level()))
	if _draft.is_empty():
		if entry == null:
			return
		var ref := ref_of(entry)
		_hover = {"what": "house", "entry": entry, "ref": ref}
		_ghost = {"severity": "ok", "reason": ""}
		var why := basement_blocked(entry)
		if why != "":
			_ghost = {"severity": "red", "reason": why}
		elif basements_now(ref, entry) < Levels.depth(level):
			_ghost = {"severity": "amber", "reason": "GETS %s" % _plural(Levels.depth(level), "BASEMENT")}
		return
	var a_ref := String(_draft["a"])
	var a_entry = entry_of(a_ref)
	if a_entry == null:
		_draft = {}   # Haus verschwunden (Rückgängig)
		return
	var bends: PackedVector2Array = _draft["bends"]
	var start := centre2(a_entry)
	var last: Vector2 = bends[bends.size() - 1] if not bends.is_empty() else start
	var path := PackedVector2Array([start])
	path.append_array(bends)
	var kiosk := {}
	if entry == null and _cursor != Vector2.INF:
		kiosk = plaza_at(_cursor)
	if entry != null and entry != a_entry:
		var ref := ref_of(entry)
		_hover = {"what": "house", "entry": entry, "ref": ref}
		_ghost = _best_route(path, last, centre2(entry), false, func(raw: PackedVector2Array) -> Dictionary:
			return check_tunnel(a_ref, a_entry, raw, ref, entry, {}, level))
		_ghost["raw"] = _ghost.get("raw", path)
		return
	elif not kiosk.is_empty():
		_hover = {"what": "kiosk", "el": kiosk}
		_ghost = _best_route(path, last, kiosk["centre"], false, func(raw: PackedVector2Array) -> Dictionary:
			return check_tunnel(a_ref, a_entry, raw, "", null, kiosk, level))
		return
	else:
		if _cursor != Vector2.INF:
			path.append_array(_leg(last, _cursor, true))
		var line := clip_start(path, entry_rect(a_entry))
		_ghost = {"severity": "amber", "reason": "", "line": line, "length": LiveCity.length_of(line), "open": true}
		if entry != null and entry == a_entry:
			_ghost["reason"] = "THAT IS THE START HOUSE – CLICK ANOTHER ONE"
	_ghost["raw"] = path


func _track_plaza_tunnel() -> void:
	var entry = house_under(_screen, _cursor)
	var start: Vector2 = _draft["centre"]
	var bends: PackedVector2Array = _draft["bends"]
	var last: Vector2 = bends[bends.size() - 1] if not bends.is_empty() else start
	var path := PackedVector2Array([start])
	path.append_array(bends)
	if entry == null:
		if _cursor != Vector2.INF:
			path.append_array(_leg(last, _cursor, true))
		_ghost = {"severity": "amber", "reason": "", "line": path, "length": LiveCity.length_of(path), "open": true}
		return
	var ref := ref_of(entry)
	_hover = {"what": "house", "entry": entry, "ref": ref}
	# Im Datensatz läuft der Tunnel vom Haus (a) zum Kiosk (b = {"entrance"}): jede Wegvariante umdrehen
	_ghost = _best_route(path, last, centre2(entry), true, func(raw: PackedVector2Array) -> Dictionary:
		return check_tunnel(ref, entry, raw, "", null, {"centre": start, "id": "", "tunnel": ""}, Levels.basement(1)))


func _track_doors() -> void:
	var entry = house_under(_screen, _cursor)
	if entry == null and _cursor != Vector2.INF:
		entry = _house_near(_cursor, DOOR_OUT + 1.5)   # Türmarken liegen knapp VOR der Wand
	if entry == null:
		return
	var ref := ref_of(entry)
	if ref == "":
		return
	var slots := door_slots(ref, entry)
	var slot := _slot_at(slots, _screen)
	_hover = {"what": "house", "entry": entry, "ref": ref, "slots": slots, "slot": slot}
	var all := is_sealed_all(ref, entry)
	var will_seal := not all
	if slot >= 0:
		will_seal = not bool((slots[slot] as Dictionary)["sealed"])
	_ghost = {"severity": "ok", "reason": ""}
	if will_seal and way_in(ref, entry) == 0:
		var sealing_all := slot < 0 or _remaining_open(slots, int((slots[slot] as Dictionary)["side"])) == 0
		if sealing_all:
			_ghost = {"severity": "amber", "reason": "THEN NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE"}
	elif all and way_in(ref, entry) == 0:
		_ghost = {"severity": "red", "reason": "NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE"}


## Offene Türen, die übrig blieben, wenn side versiegelt wird
static func _remaining_open(slots: Array, side: int) -> int:
	var n := 0
	for s: Dictionary in slots:
		if not bool(s["sealed"]) and int(s["side"]) != side:
			n += 1
	return n


## Weg zum Zielhaus: erst gerade (bzw. mit UMSCHALT achsparallel); stößt er an eine Hausecke oder anderes Rotes, die beiden
## L-Formen (erst entlang x bzw. z) – die erste brauchbare gilt und sagt es amber. check(raw) prüft eine Variante;
## reverse: der Datensatz läuft vom Ziel zurück (Platzkiosk). Ergebnis = Geist samt "raw" (Weg für die Datei).
func _best_route(path: PackedVector2Array, last: Vector2, target: Vector2, reverse: bool, check: Callable) -> Dictionary:
	var tries: Array = [_leg(last, target, false)]
	if not (_mods & KEY_MASK_SHIFT) and absf(target.x - last.x) > 0.5 and absf(target.y - last.y) > 0.5:
		tries.append(PackedVector2Array([Vector2(target.x, last.y), target]))
		tries.append(PackedVector2Array([Vector2(last.x, target.y), target]))
	var first := {}
	for i in tries.size():
		var raw := path.duplicate()
		raw.append_array(tries[i])
		if reverse:
			raw.reverse()
		var g: Dictionary = check.call(raw)
		g["raw"] = raw
		if i == 0:
			first = g
		if String(g.get("severity", "ok")) != "red":
			if i > 0:
				_amber(g, "ROUTED AROUND A CORNER – CLICK BENDS FOR ANOTHER WAY")
			return g
	return first


## Bein vom letzten Punkt zum Ziel. UMSCHALT: achsparallel – offenes Ende rastet auf die längere Achse, ein Ziel bekommt
## einen Eckpunkt (L-Form).
func _leg(from: Vector2, to: Vector2, open_end: bool) -> PackedVector2Array:
	if not (_mods & KEY_MASK_SHIFT):
		return PackedVector2Array([to])
	var d := to - from
	var corner := from + (Vector2(d.x, 0.0) if absf(d.x) >= absf(d.y) else Vector2(0.0, d.y))
	if open_end:
		return PackedVector2Array([corner])
	if absf(d.x) < 0.05 or absf(d.y) < 0.05:
		return PackedVector2Array([to])
	return PackedVector2Array([corner, to])


func _label_at() -> Vector3:
	var p := _cursor
	if p == Vector2.INF and _hover.has("entry"):
		p = centre2(_hover["entry"])
	if p == Vector2.INF:
		return Vector3.ZERO
	return Vector3(p.x, Overlay.y_at(p, 0.0) + 1.2, p.y)


func _entrance_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if String(_draft.get("kind", "")) == "plaza":
		var length := float(_ghost.get("length", 0.0))
		if _hover.has("entry"):
			lines.append("TUNNEL %d M → %s · B1" % [roundi(length), name_of(_hover["entry"])])
			if String(_ghost.get("severity", "ok")) != "red":
				lines.append("CLICK = BUILD ENTRANCE + TUNNEL")
		else:
			lines.append("TUNNEL %d M SO FAR" % roundi(length))
			lines.append("CLICK = BEND · CLICK A HOUSE TO FINISH")
		return lines
	match String(_ghost.get("kind", "")):
		"cellar":
			lines.append("STAIRS DOWN TO B1 OF %s" % name_of(_ghost["entry"]))
			lines.append("CLICK = BUILD · R = TURN THE DOOR")
		"plaza":
			lines.append("PLAZA ENTRANCE ON OPEN PAVING")
			lines.append("CLICK = PLACE, THEN ITS HOUSE · R = TURN")
	return lines


func _tunnel_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var level := int(_draft.get("level", tunnel_level()))
	if _draft.is_empty():
		if _hover.has("entry"):
			lines.append("%s · %s" % [name_of(_hover["entry"]), Levels.short_label(level)])
			lines.append("CLICK = START A TUNNEL HERE")
		return lines
	var length := float(_ghost.get("length", 0.0))
	if _hover.has("entry") and _hover["entry"] != entry_of(String(_draft["a"])):
		lines.append("TUNNEL %d M · %s → %s" % [roundi(length), Levels.short_label(level), name_of(_hover["entry"])])
		if String(_ghost.get("severity", "ok")) != "red":
			lines.append("CLICK = BUILD")
	elif String(_hover.get("what", "")) == "kiosk":
		lines.append("TUNNEL %d M → ENTRANCE %s" % [roundi(length), String((_hover["el"] as Dictionary).get("id", ""))])
		if String(_ghost.get("severity", "ok")) != "red":
			lines.append("CLICK = BUILD")
	else:
		lines.append("TUNNEL %d M SO FAR · %s" % [roundi(length), Levels.short_label(level)])
		lines.append("CLICK = BEND · CLICK HOUSE B TO FINISH")
	return lines


func _door_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if not _hover.has("entry"):
		return lines
	var slots: Array = _hover.get("slots", [])
	var slot := int(_hover.get("slot", -1))
	if slot >= 0:
		var s: Dictionary = slots[slot]
		var word := "MAIN DOOR" if bool(s.get("main", false)) else "DOOR %s" % SIDE_NAMES[int(s["side"])]
		lines.append("%s · %s" % [word, "SEALED" if bool(s["sealed"]) else "OPEN"])
		lines.append("CLICK = OPEN IT" if bool(s["sealed"]) else "CLICK = SEAL IT")
		return lines
	lines.append("%s · %s" % [name_of(_hover["entry"]), door_state_text(String(_hover["ref"]), _hover["entry"])])
	if is_sealed_all(String(_hover["ref"]), _hover["entry"]):
		lines.append("CLICK = OPEN ALL DOORS")
	else:
		lines.append("CLICK = SEAL ALL DOORS (TUNNEL / BRIDGE ONLY)")
	return lines


# ==============================================================================
#  KLICKS
# ==============================================================================

func _click_basement(step: int) -> void:
	if not _hover.has("entry"):
		editor.ui.toast("CLICK A HOUSE TO GIVE IT A BASEMENT", EditorTheme.COL_NEUTRAL)
		return
	var entry = _hover["entry"]
	var ref := String(_hover["ref"])
	var why := basement_blocked(entry)
	if why != "":
		editor.ui.toast(why, EditorTheme.COL_HOSTILE)
		return
	var n := posmod(basements_now(ref, entry) + step, Levels.MAX_BASEMENTS + 1)
	set_basements(ref, n)
	var text := "%s: %s" % [name_of(entry), _plural(n, "BASEMENT") if n > 0 else "NO BASEMENT"]
	editor.ui.toast(text + (" · CTRL+Z UNDOES" if freeform() else " · REBUILD CITY (F6) TO SEE IT"))


func _click_entrance() -> void:
	if String(_draft.get("kind", "")) == "plaza":
		_click_plaza_tunnel()
		return
	var kind := String(_ghost.get("kind", ""))
	if _ghost.is_empty() or kind == "" or kind == "none":
		var why := String(_ghost.get("reason", ""))
		editor.ui.toast(why if why != "" else "POINT AT A SIDEWALK NEXT TO A HOUSE, OR AT OPEN PAVING", EditorTheme.COL_NEUTRAL)
		return
	if String(_ghost.get("severity", "ok")) == "red":
		editor.ui.toast("CAN'T BUILD HERE – " + String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
		return
	if kind == "cellar":
		_commit_cellar(_ghost)
		return
	_draft = {"kind": "plaza", "centre": _ghost["centre"], "yaw": float(_ghost["yaw"]), "door": _ghost["door"],
		"size": _ghost["size"], "poly": _ghost["poly"], "bends": PackedVector2Array()}
	editor.ui.toast("NOW CLICK THE HOUSE ITS TUNNEL LEADS TO · CLICKS ON THE GROUND ADD BENDS · ESC CANCELS")


func _click_plaza_tunnel() -> void:
	if _hover.has("entry"):
		if String(_ghost.get("severity", "ok")) == "red":
			editor.ui.toast("CAN'T BUILD THIS TUNNEL – " + String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
			return
		_commit_plaza()
		return
	_add_bend()


func _click_tunnel() -> void:
	if _draft.is_empty():
		if not _hover.has("entry"):
			editor.ui.toast("CLICK A HOUSE – THE TUNNEL STARTS IN ITS BASEMENT", EditorTheme.COL_NEUTRAL)
			return
		if String(_ghost.get("severity", "ok")) == "red":
			editor.ui.toast(String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
			return
		_draft = {"kind": "tunnel", "a": String(_hover["ref"]), "bends": PackedVector2Array(), "level": tunnel_level()}
		editor.ui.toast("TUNNEL FROM %s · CLICK BENDS, THEN THE OTHER HOUSE (SHIFT = ALONG THE AXES)" % name_of(_hover["entry"]))
		return
	var target_house: bool = _hover.has("entry") and _hover["entry"] != entry_of(String(_draft["a"]))
	if target_house or String(_hover.get("what", "")) == "kiosk":
		if String(_ghost.get("severity", "ok")) == "red":
			editor.ui.toast("CAN'T BUILD THIS TUNNEL – " + String(_ghost.get("reason", "")).to_upper(), EditorTheme.COL_HOSTILE)
			return
		_commit_tunnel()
		return
	if _hover.has("entry"):
		editor.ui.toast("THAT IS THE START HOUSE – CLICK ANOTHER ONE", EditorTheme.COL_NEUTRAL)
		return
	_add_bend()


## Knick an der Zeigerstelle (UMSCHALT: achsparallel zum letzten Punkt)
func _add_bend() -> void:
	if _cursor == Vector2.INF:
		return
	var bends: PackedVector2Array = _draft["bends"]
	var last: Vector2 = Vector2.INF
	if not bends.is_empty():
		last = bends[bends.size() - 1]
	elif String(_draft.get("kind", "")) == "plaza":
		last = _draft["centre"]
	else:
		var a_entry = entry_of(String(_draft["a"]))
		last = centre2(a_entry) if a_entry != null else _cursor
	var leg := _leg(last, _cursor, true)
	var p := leg[leg.size() - 1]
	if p.distance_to(last) < 0.5:
		return
	bends.append(p)
	_draft["bends"] = bends
	_overlay_key = ""


## Rücktaste / Rechtsklick im Entwurf: letzter Knick weg – ohne Knicke bricht der Entwurf ab
func _undo_point() -> void:
	var bends: PackedVector2Array = _draft.get("bends", PackedVector2Array())
	if bends.is_empty():
		_draft = {}
		editor.ui.toast("CANCELLED")
	else:
		bends.remove_at(bends.size() - 1)
		_draft["bends"] = bends
	_overlay_key = ""


func _click_doors() -> void:
	if not _hover.has("entry"):
		editor.ui.toast("CLICK A HOUSE OR ONE OF ITS DOOR MARKERS", EditorTheme.COL_NEUTRAL)
		return
	var ref := String(_hover["ref"])
	var entry = _hover["entry"]
	var slot := int(_hover.get("slot", -1))
	if slot >= 0:
		toggle_door(ref, entry, int(((_hover["slots"] as Array)[slot] as Dictionary)["side"]))
	else:
		set_all_sealed(ref, entry, not is_sealed_all(ref, entry))


func _click_remove() -> void:
	if not _hover.has("el"):
		editor.ui.toast("CLICK A TUNNEL, STREET ENTRANCE OR BRIDGE TO REMOVE IT", EditorTheme.COL_NEUTRAL)
		return
	remove_element(_hover["el"])


## R: Kellerkiosk – Tür umdrehen; Platzkiosk – 45° (UMSCHALT 15°)
func _turn_kiosk(fine: bool) -> void:
	if String(_ghost.get("kind", "")) == "cellar":
		editor.brush["ug_flip"] = not bool(editor.brush.get("ug_flip", false))
		editor.ui.toast("STREET ENTRANCE: DOOR TURNED")
	else:
		var step := PLAZA_TURN_FINE if fine else PLAZA_TURN
		editor.brush["ug_plaza_yaw"] = fposmod(float(editor.brush.get("ug_plaza_yaw", 0.0)) + step, 360.0)
		editor.ui.toast("PLAZA ENTRANCE TURNED TO %d°" % roundi(float(editor.brush["ug_plaza_yaw"])))
	if _cursor != Vector2.INF:
		_ghost = entrance_ghost(_cursor)
	_overlay_key = ""


# ==============================================================================
#  PRÜFEN: KIOSK UND TUNNEL
# ==============================================================================

## Geist eines Straßeneingangs an p: Kellerkiosk an der nächsten Fassade (bis FACADE_REACH), sonst Platzkiosk.
## {"kind": cellar|plaza|none, "severity", "reason", "centre", "yaw", "dir", "door", "size", "poly", "entry", "ref", "foot"}
func entrance_ghost(p: Vector2) -> Dictionary:
	var near := _facade_near(p, FACADE_REACH)
	if near.has("inside"):
		return {"kind": "none", "severity": "red", "reason": "INSIDE A HOUSE – POINT AT THE SIDEWALK NEXT TO IT"}
	if not near.is_empty():
		return _cellar_ghost(p, near)
	var size: Vector3 = UndergroundPlan.PLAZA_KIOSK
	var yaw := deg_to_rad(float(editor.brush.get("ug_plaza_yaw", 0.0)))
	var dir := Vector2(sin(yaw), cos(yaw))
	var g := {"kind": "plaza", "severity": "ok", "reason": "", "size": size, "centre": p, "yaw": yaw, "dir": dir,
		"door": p + dir * size.z / 2.0, "poly": kiosk_poly(p, yaw, size)}
	_check_kiosk(g, null)
	return g


## Nächste Hauswand vor p (p außerhalb, höchstens reach davor, nicht schräg hinter einer Ecke):
## {"entry", "ref", "n": Vector2, "rect": Rect2} | {"inside": entry} | {}
func _facade_near(p: Vector2, reach: float) -> Dictionary:
	var best := {}
	var best_d := reach
	for entry in _entries_near(Rect2(p - Vector2(reach, reach), Vector2(reach, reach) * 2.0)):
		if freeform() and ref_of(entry) == "":
			continue
		var r := entry_rect(entry)
		if r.has_point(p):
			return {"inside": entry}
		var d := INF
		var n := Vector2.ZERO
		if p.y >= r.position.y - 0.5 and p.y <= r.end.y + 0.5:
			if p.x > r.end.x:
				d = p.x - r.end.x
				n = Vector2(1.0, 0.0)
			elif p.x < r.position.x:
				d = r.position.x - p.x
				n = Vector2(-1.0, 0.0)
		if p.x >= r.position.x - 0.5 and p.x <= r.end.x + 0.5:
			if p.y > r.end.y and p.y - r.end.y < d:
				d = p.y - r.end.y
				n = Vector2(0.0, 1.0)
			elif p.y < r.position.y and r.position.y - p.y < d:
				d = r.position.y - p.y
				n = Vector2(0.0, -1.0)
		if d < best_d:
			best_d = d
			best = {"entry": entry, "ref": ref_of(entry), "n": n, "rect": r}
	return best


## Kellerkiosk längs an der Wand near: Mitte KIOSK_WALL_GAP + halbe Breite vor der Fassade, Ausgang unter der Mitte (in die
## Wandspanne geklemmt wie UndergroundPlan._explicit_kiosk), Tür den Gehweg entlang von der Wandmitte weg (R dreht)
func _cellar_ghost(p: Vector2, near: Dictionary) -> Dictionary:
	var entry = near["entry"]
	var ref := String(near["ref"])
	var r: Rect2 = near["rect"]
	var n: Vector2 = near["n"]
	var size: Vector3 = UndergroundPlan.CELLAR_KIOSK
	var along_x := absf(n.y) > 0.5   # Wand quer zu z: entlang läuft x
	var margin := UndergroundPlan.KIOSK_EXIT_WIDTH / 2.0 + UndergroundPlan.CORNER_CLEAR
	var lo := (r.position.x if along_x else r.position.y) + margin
	var hi := (r.end.x if along_x else r.end.y) - margin
	var g := {"kind": "cellar", "entry": entry, "ref": ref, "severity": "ok", "reason": "", "size": size, "n": n}
	if hi < lo:
		g["severity"] = "red"
		g["reason"] = "THIS WALL IS TOO SHORT FOR AN ENTRANCE"
		hi = lo
	var along := clampf(p.x if along_x else p.y, lo, hi)
	var face := 0.0
	if along_x:
		face = r.end.y if n.y > 0.0 else r.position.y
	else:
		face = r.end.x if n.x > 0.0 else r.position.x
	var foot := Vector2(along, face) if along_x else Vector2(face, along)
	var centre := foot + n * (UndergroundPlan.KIOSK_WALL_GAP + size.x / 2.0)
	var tangent := Vector2(1.0, 0.0) if along_x else Vector2(0.0, 1.0)
	var dir := tangent * (1.0 if along >= (lo + hi) * 0.5 else -1.0)
	if bool(editor.brush.get("ug_flip", false)):
		dir = -dir
	var yaw := atan2(dir.x, dir.y)
	g["centre"] = centre
	g["foot"] = foot
	g["dir"] = dir
	g["yaw"] = yaw
	g["door"] = centre + dir * size.z / 2.0
	g["poly"] = kiosk_poly(centre, yaw, size)
	if String(g["severity"]) == "red":
		return g
	_check_kiosk(g, entry)
	if String(g["severity"]) == "red":
		return g
	var why := basement_blocked(entry)
	if why != "":
		g["severity"] = "red"
		g["reason"] = why
	elif basements_now(ref, entry) < 1:
		g["adds"] = true
		_amber(g, "%s GETS A BASEMENT" % name_of(entry))
	return g


## Kiosk-Grundfläche frei? Fahrbahn, Häuser, andere Kiosks: rot; vor einer Haustür: amber.
func _check_kiosk(g: Dictionary, owner) -> void:
	var poly: PackedVector2Array = g["poly"]
	var centre: Vector2 = g["centre"]
	var probes := poly.duplicate()
	probes.append(centre)
	for q: Vector2 in probes:
		if on_road(q):
			_red(g, "ON THE ROAD – PUT IT ON THE SIDEWALK OR A SQUARE")
			return
	var box := LiveCity.bbox(poly)
	for entry in _entries_near(box.grow(1.0)):
		if overlap_area(poly, entry_poly(entry)) > 0.05:
			_red(g, "HITS %s" % name_of(entry))
			return
	for el: Dictionary in elements():
		if String(el["kind"]) == "entrance" and (el["centre"] as Vector2).distance_to(centre) < KIOSK_CLEAR:
			_red(g, "TOO CLOSE TO ENTRANCE %s" % String(el["id"]))
			return
	var size: Vector3 = g["size"]
	var lane := kiosk_poly(centre, float(g["yaw"]), size + Vector3(DOOR_LANE_GROW * 2.0, 0.0, DOOR_LANE_GROW * 2.0))
	for entry in _entries_near(box.grow(3.0)):
		for spot: Vector2 in door_spots(entry):
			if Geometry2D.is_point_in_polygon(spot, lane):
				_amber(g, "IN FRONT OF A DOOR OF %s" % name_of(entry) if entry != owner else "IN FRONT OF ITS DOOR – SLIDE ALONG")
				return


## Tunnel prüfen. raw = Linienzug ab Haus A (Mitte, Knicke, Ziel), b_entry = Zielhaus oder null, kiosk = Platzkiosk am Ende
## ({"centre", "id", "tunnel"}) oder {}. Ergebnis: {"severity", "reason", "line" (an den Fassaden gekürzt, wie der Planer),
## "length", "adds": [[ref, Kellerzahl]]}
func check_tunnel(a_ref: String, a_entry, raw: PackedVector2Array, b_ref: String, b_entry, kiosk: Dictionary,
		level: int) -> Dictionary:
	var g := {"severity": "ok", "reason": "", "adds": []}
	var depth := Levels.depth(level)
	var ra := entry_rect(a_entry)
	var line := PackedVector2Array()
	if b_entry != null:
		line = _facing_line(ra, entry_rect(b_entry), raw)
		if line.is_empty():
			line = clip_start(raw, ra)
			line.reverse()
			line = clip_start(line, entry_rect(b_entry))
			line.reverse()
	else:
		line = clip_start(raw, ra)
	g["line"] = line
	var length := LiveCity.length_of(line)
	g["length"] = length
	if b_entry != null and b_entry == a_entry:
		return _red(g, "SAME HOUSE – CLICK ANOTHER ONE")
	if line.size() < 2:
		return _red(g, "THE HOUSES TOUCH – NO ROOM FOR A TUNNEL")
	for e: Variant in [a_entry, b_entry]:
		if e != null and basement_blocked(e) != "":
			return _red(g, basement_blocked(e))
	if length > TUNNEL_MAX:
		return _red(g, "TOO LONG – %d M (MAX %d M)" % [roundi(length), roundi(TUNNEL_MAX)])
	if not kiosk.is_empty():
		if String(kiosk.get("tunnel", "")) != "":
			return _red(g, "THIS ENTRANCE ALREADY HAS ITS TUNNEL")
		if length < KIOSK_TUNNEL_MIN:
			return _red(g, "TOO SHORT – MOVE THE ENTRANCE AWAY FROM THE HOUSE")
	var ya: float = world.interiors.floor_world_y(a_entry, level)
	if b_entry != null:
		var yb: float = world.interiors.floor_world_y(b_entry, level)
		if absf(ya - yb) > LEVEL_DY:
			return _red(g, "FLOORS NOT LEVEL – %.1f M APART (HILL)" % absf(ya - yb))
	if not _end_fits(line[0], a_entry, Config.PASSAGE_TUNNEL_WIDTH):
		return _red(g, "TOO CLOSE TO THE CORNER OF %s – CLICK A BEND OR HOLD SHIFT" % name_of(a_entry))
	if b_entry != null and not _end_fits(line[line.size() - 1], b_entry, Config.PASSAGE_TUNNEL_WIDTH):
		return _red(g, "TOO CLOSE TO THE CORNER OF %s – CLICK A BEND OR HOLD SHIFT" % name_of(b_entry))
	var foreign := _foreign_basement(line, Config.PASSAGE_TUNNEL_WIDTH, [a_entry, b_entry])
	if foreign != "":
		return _red(g, "CROSSES THE BASEMENT OF %s" % foreign)
	var adds: Array = []
	for pair: Array in [[a_ref, a_entry], [b_ref, b_entry]]:
		if pair[1] == null or String(pair[0]) == "":
			continue
		if basements_now(String(pair[0]), pair[1]) < depth:
			adds.append([String(pair[0]), depth])
			_amber(g, "%s GETS %s" % [name_of(pair[1]), _plural(depth, "BASEMENT")])
	g["adds"] = adds
	if not kiosk.is_empty() and length > PLAZA_LONG:
		_amber(g, "LONG WALK – %d M" % roundi(length))
	if b_ref != "" and connected(a_ref, b_ref, "tunnels"):
		_amber(g, "ALREADY CONNECTED – THIS IS A SECOND TUNNEL")
	return g


## Passt eine Öffnung der Breite width an diesem Fassadenpunkt in die Wand? Wand nach der Lage des Punkts (wie
## Passages._facade: der größere Anteil am halben Maß), Lage entlang der Wand höchstens halbe Wand − width/2 − 0,05.
static func _end_fits(at: Vector2, entry, width: float) -> bool:
	var r := entry_rect(entry)
	var local := at - r.get_center()
	var half := r.size / 2.0
	var rx := absf(local.x) / maxf(half.x, 0.01)
	var rz := absf(local.y) / maxf(half.y, 0.01)
	var along_half := half.y if rx >= rz else half.x
	var offset := local.y if rx >= rz else local.x
	return absf(offset) <= along_half - width / 2.0 - 0.05


## Stehen sich zwei Häuser gegenüber und hat der Weg keine Knicke: die gerade Verbindung zwischen den Fassaden an der
## mittleren Lage (wie UndergroundPlan._explicit_line – sonst zeigte der Geist eine Schräge, gebaut würde gerade). Leer sonst.
static func _facing_line(ra: Rect2, rb: Rect2, raw: PackedVector2Array) -> PackedVector2Array:
	if raw.size() > 2 or raw.size() < 2:
		return PackedVector2Array()
	var half := Config.PASSAGE_TUNNEL_WIDTH / 2.0
	var mid := (raw[0] + raw[raw.size() - 1]) * 0.5
	if ra.end.x <= rb.position.x or rb.end.x <= ra.position.x:
		var lo := maxf(ra.position.y, rb.position.y) + half
		var hi := minf(ra.end.y, rb.end.y) - half
		if hi >= lo:
			var at := clampf(mid.y, lo, hi)
			var a_first := ra.end.x <= rb.position.x
			return PackedVector2Array([Vector2(ra.end.x if a_first else ra.position.x, at),
				Vector2(rb.position.x if a_first else rb.end.x, at)])
	if ra.end.y <= rb.position.y or rb.end.y <= ra.position.y:
		var lo := maxf(ra.position.x, rb.position.x) + half
		var hi := minf(ra.end.x, rb.end.x) - half
		if hi >= lo:
			var at := clampf(mid.x, lo, hi)
			var a_first := ra.end.y <= rb.position.y
			return PackedVector2Array([Vector2(at, ra.end.y if a_first else ra.position.y),
				Vector2(at, rb.position.y if a_first else rb.end.y)])
	return PackedVector2Array()


## Fremder Keller im Weg (Name), leer = frei – wie Passages._foreign_basement: unter Häusern OHNE Keller darf ein Tunnel
## durch, durch eine fremde Grube nicht (seine Röhre reicht bis zur Straße hinauf)
func _foreign_basement(line: PackedVector2Array, width: float, own: Array) -> String:
	var length := LiveCity.length_of(line)
	if length <= END_SKIP * 2.0:
		return ""
	var grow := width / 2.0 + 0.2
	var cands: Array = []
	for entry in _entries_near(LiveCity.bbox(line).grow(grow + 1.0)):
		if own.has(entry) or basements_now(ref_of(entry), entry) <= 0:
			continue
		cands.append([entry, entry_rect(entry).grow(grow)])
	if cands.is_empty():
		return ""
	var s := END_SKIP
	while s <= length - END_SKIP:
		var q: Vector2 = LiveCity.point_at(line, s)["point"]
		for c: Array in cands:
			if (c[1] as Rect2).has_point(q):
				return name_of(c[0])
		s += SAMPLE_STEP
	return ""


static func _red(g: Dictionary, why: String) -> Dictionary:
	g["severity"] = "red"
	g["reason"] = why
	return g


## Amber nur, wenn noch nichts Schlimmeres dasteht; der erste Hinweis bleibt stehen
static func _amber(g: Dictionary, why: String) -> void:
	if String(g.get("severity", "ok")) == "red":
		return
	if String(g.get("severity", "ok")) != "amber":
		g["severity"] = "amber"
		g["reason"] = why


# ==============================================================================
#  ÜBERNEHMEN
# ==============================================================================

func _commit_cellar(g: Dictionary) -> void:
	var ref := String(g["ref"])
	var door: Vector2 = g["door"]
	var yaw := float(g["yaw"])
	var sign := String(editor.brush.get("ug_sign", "")).strip_edges().to_upper()
	var adds := bool(g.get("adds", false))
	var made: Array = []
	change("Street entrance", func(target) -> void:
		if adds:
			CityEdits.ug_set_basement(target, ref, 1)
		made.append(CityEdits.ug_add_entrance(target, "cellar", door, yaw, {"house": ref, "level": Levels.basement(1)}, sign)))
	var id := String(made[0]) if not made.is_empty() else "?"
	editor.ui.toast(("STREET ENTRANCE %s BUILT – STAIRS DOWN TO B1 OF %s" % [id, name_of(g["entry"])]) + _done_tail())


## Platzkiosk + sein Tunnel (b = {"entrance"}), danach zeigt der Kiosk auf den Tunnel (to.tunnel) – EINE Übernahme
func _commit_plaza() -> void:
	var ref := String(_hover["ref"])
	var entry = _hover["entry"]
	var raw: PackedVector2Array = _ghost.get("raw", PackedVector2Array())
	var door: Vector2 = _draft["door"]
	var yaw := float(_draft["yaw"])
	var sign := String(editor.brush.get("ug_sign", "")).strip_edges().to_upper()
	var adds: Array = _ghost.get("adds", [])
	var length := float(_ghost.get("length", 0.0))
	var made: Array = []
	change("Metro entrance", func(target) -> void:
		for pair: Array in adds:
			CityEdits.ug_set_basement(target, String(pair[0]), int(pair[1]))
		var kiosk_id := CityEdits.ug_add_entrance(target, "plaza", door, yaw, {"tunnel": ""}, sign)
		var tunnel_id := CityEdits.ug_add_tunnel(target, {"house": ref, "level": Levels.basement(1)}, {"entrance": kiosk_id}, raw)
		CityEdits.ug_update(target, kiosk_id, {"to": {"tunnel": tunnel_id}})
		made.append(kiosk_id))
	_draft = {}
	var id := String(made[0]) if not made.is_empty() else "?"
	editor.ui.toast(("PLAZA ENTRANCE %s BUILT – TUNNEL %d M TO %s" % [id, roundi(length), name_of(entry)]) + _done_tail())


func _commit_tunnel() -> void:
	var a_ref := String(_draft["a"])
	var level := int(_draft["level"])
	var raw: PackedVector2Array = _ghost.get("raw", PackedVector2Array())
	var kiosk_id := ""
	var b := {}
	if String(_hover.get("what", "")) == "kiosk":
		kiosk_id = String((_hover["el"] as Dictionary).get("id", ""))
		b = {"entrance": kiosk_id}
	else:
		b = {"house": String(_hover["ref"]), "level": level}
	var adds: Array = _ghost.get("adds", [])
	var length := float(_ghost.get("length", 0.0))
	var made: Array = []
	change("Tunnel", func(target) -> void:
		for pair: Array in adds:
			CityEdits.ug_set_basement(target, String(pair[0]), int(pair[1]))
		var id := CityEdits.ug_add_tunnel(target, {"house": a_ref, "level": level}, b, raw)
		if kiosk_id != "":
			CityEdits.ug_update(target, kiosk_id, {"to": {"tunnel": id}})   # der Platzkiosk zeigt jetzt auf diesen Tunnel
		made.append(id))
	_draft = {}
	var id := String(made[0]) if not made.is_empty() else "?"
	editor.ui.toast(("TUNNEL %s BUILT · %d M · %s" % [id, roundi(length), Levels.short_label(level)]) + _done_tail())


func _done_tail() -> String:
	return " · CTRL+Z UNDOES" if freeform() else " · PLANNED – REBUILD CITY (F6) TO SEE IT"


## Element löschen (CityEdits.ug_remove: ein Platzkiosk und sein Tunnel gehen zusammen, automatische der Rasterstadt landen
## in removed[])
func remove_element(el: Dictionary) -> void:
	var id := String(el.get("id", ""))
	if id == "":
		return
	var known := _is_auto(id)
	var lists := _lists()
	for kind: String in LiveCity.PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if d is Dictionary and String((d as Dictionary).get("id", "")) == id:
				known = true
	if not known:
		editor.ui.toast("NOTHING TO REMOVE", EditorTheme.COL_NEUTRAL)
		return
	var word := _element_word(el)
	var gone: Array = []
	change("Remove " + word.to_lower(), func(target) -> void: gone.append_array(CityEdits.ug_remove(target, id)))
	_hover = {}
	var also := "" if gone.size() <= 1 else " (+%d LINKED)" % (gone.size() - 1)
	editor.ui.toast("%s %s REMOVED%s%s" % [word, id, also, " – CTRL+Z BRINGS IT BACK" if freeform() else
		" · REBUILD CITY (F6) TO SEE IT"])


## AUTO-FILL (freie Karte): UndergroundPlan.autofill schlägt Keller, Tunnel und Brücken vor, CityEdits.ug_apply_autofill trägt
## sie mit neuen Kennungen ein – alles in EINER Übernahme
func autofill() -> void:
	if not freeform():
		return
	var result: Variant = LiveCity.call_by_names(UndergroundPlan, "autofill", {"model": live.model,
		"interiors": world.interiors, "passages": passages()})
	if not (result is Dictionary) or (result as Dictionary).is_empty():
		editor.ui.toast("AUTO-FILL FOUND NOTHING TO ADD", EditorTheme.COL_NEUTRAL)
		return
	var fill: Dictionary = result
	var count := 0
	for key: String in ["tunnels", "bridges"]:
		count += (fill.get(key, []) as Array).size() if fill.get(key) is Array else 0
	if count == 0 and (not (fill.get("houses") is Dictionary) or (fill["houses"] as Dictionary).is_empty()):
		editor.ui.toast("AUTO-FILL FOUND NOTHING TO ADD", EditorTheme.COL_NEUTRAL)
		return
	var out: Array = [{}]
	change("Auto-fill underground", func(target) -> void: out[0] = CityEdits.ug_apply_autofill(target, fill))
	var got: Dictionary = out[0]
	editor.ui.toast("AUTO-FILL: %s · %s · %s – CTRL+Z UNDOES" % [_plural(int(got.get("houses", 0)), "BASEMENT"),
		_plural((got.get("tunnels", []) as Array).size(), "TUNNEL"), _plural((got.get("bridges", []) as Array).size(), "BRIDGE")])


## Rasterstadt: automatische Keller, Tunnel, Brücken, Kiosks und Tresore an/aus (city.underground.auto)
func set_auto(on: bool) -> void:
	if freeform():
		return
	change("Automatic underground", func(target) -> void: CityEdits.ug_set_auto(target, on))
	editor.ui.toast(("AUTOMATIC UNDERGROUND ON" if on else "AUTOMATIC UNDERGROUND OFF – ONLY WHAT YOU DRAW") +
		" · REBUILD CITY (F6) TO SEE IT")


## Rasterstadt: alle gelöschten automatischen Durchgänge zurück
func restore_removed() -> void:
	if freeform():
		return
	var removed: Array = (_ug().get("removed", []) as Array).duplicate() if _ug().get("removed") is Array else []
	change("Restore removed underground", func(target) -> void:
		for id: Variant in removed:
			CityEdits.ug_restore_auto(target, String(id)))
	editor.ui.toast("REMOVED AUTOMATIC PASSAGES COME BACK · REBUILD CITY (F6) TO SEE IT")


# ==============================================================================
#  TÜREN VERSIEGELN (Nutzerwunsch W2)
# ==============================================================================

## Türmarken eines Hauses: [{"side", "at": Vector2 (vor der Tür), "n": Vector2, "sealed": bool, "main": bool}], nach Seite.
## Türen aus dem gebauten Eintrag (door_normal/offset + extra_doors); versiegelte Seiten, deren Tür der Bau weggelassen hat,
## bekommen ihre Marke in der Wandmitte.
func door_slots(ref: String, entry) -> Array:
	var out: Array = []
	if not valid(entry):
		return out
	var yaw := yaw_of(ref)
	var sealed: Variant = sealed_value(ref)
	var all := sealed is String and String(sealed) == "all"
	var sides := _sides(sealed)
	var c := centre2(entry)
	var half := Vector2(entry.size.x, entry.size.z) / 2.0
	var main_n: Vector3 = entry.door_normal
	var main_side := LiveCity.side_of(yaw, Vector2(main_n.x, main_n.z)) if main_n.length_squared() > 0.01 else -1
	var seen := {}
	for d: Dictionary in door_list(entry):
		var n3: Vector3 = d["normal"]
		if n3.length_squared() < 0.01:
			continue
		var n := Vector2(n3.x, n3.z).normalized()
		var side := LiveCity.side_of(yaw, n)
		if seen.has(side):
			continue
		seen[side] = true
		var ext := absf(n.x) * half.x + absf(n.y) * half.y
		out.append({"side": side, "at": c + n * (ext + DOOR_OUT) + Vector2(-n.y, n.x) * float(d.get("offset", 0.0)), "n": n,
			"sealed": all or sides.has(side), "main": side == main_side})
	var missing: Array = sides.duplicate()
	if all and seen.is_empty():
		missing = [0, 1, 2, 3]
	for side: Variant in missing:
		if seen.has(int(side)):
			continue
		var n := LiveCity.door_dir(yaw, int(side))
		var ext := absf(n.x) * half.x + absf(n.y) * half.y
		out.append({"side": int(side), "at": c + n * (ext + DOOR_OUT), "n": n, "sealed": true, "main": false})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["side"]) < int(y["side"]))
	return out


## Türmarke unter dem Zeiger (Index in slots, -1 = keine)
func _slot_at(slots: Array, screen: Vector2) -> int:
	var camera: Camera3D = editor.cam.camera
	var best := -1
	var best_d := PICK_PX
	for i in slots.size():
		var at: Vector2 = (slots[i] as Dictionary)["at"]
		var p := Vector3(at.x, Overlay.y_at(at, 0.0) + 0.3, at.y)
		if camera.is_position_behind(p):
			continue
		var d := camera.unproject_position(p).distance_to(screen)
		if d < best_d:
			best_d = d
			best = i
	return best


## Eine Tür versiegeln bzw. öffnen. Deckt die Liste danach alle Türen ab, wird sie zu "all".
func toggle_door(ref: String, entry, side: int) -> void:
	var door_sides := LiveCity.door_sides(entry, yaw_of(ref))
	var sealed: Variant = sealed_value(ref)
	var list: Array = []
	if sealed is String and String(sealed) == "all":
		list = door_sides.duplicate() if not door_sides.is_empty() else [0, 1, 2, 3]
	else:
		list = _sides(sealed)
	var sealing := not list.has(side)
	if sealing:
		list.append(side)
	else:
		list.erase(side)
	list.sort()
	var value: Variant = list
	if sealing and LiveCity.sealed_covers(list, door_sides):
		value = "all"
	_set_sealed(ref, value, "Seal door" if sealing else "Open door")
	var word := "DOOR %s" % SIDE_NAMES[side]
	_after_seal(ref, entry, "%s: %s %s" % [name_of(entry), word, "SEALED" if sealing else "OPEN AGAIN"])


## Alle Türen versiegeln (on) bzw. alle öffnen
func set_all_sealed(ref: String, entry, on: bool) -> void:
	_set_sealed(ref, "all" if on else [], "Seal all doors" if on else "Open all doors")
	_after_seal(ref, entry, "%s: %s" % [name_of(entry), "ALL DOORS SEALED" if on else "ALL DOORS OPEN"])


func _set_sealed(ref: String, value: Variant, label: String) -> void:
	change(label, func(target) -> void: CityEdits.ug_set_sealed(target, ref, value))


## Meldung nach dem Versiegeln: ohne Weg hinein rot, mit nur Tunnel/Brücke grün
func _after_seal(ref: String, entry, text: String) -> void:
	var fresh = entry_of(ref)   # freie Karte: das Haus ist eben neu gebaut worden
	if fresh == null:
		fresh = entry
	if is_sealed_all(ref, fresh):
		if way_in(ref, fresh) == 0:
			editor.ui.toast(text + " – NO WAY IN YET: ADD A TUNNEL, STREET ENTRANCE OR BRIDGE", EditorTheme.COL_HOSTILE)
		else:
			editor.ui.toast(text + " – REACHED ONLY THROUGH ITS TUNNELS AND BRIDGES" + ("" if freeform() else
				" · REBUILD CITY (F6)"), EditorTheme.COL_CIVILIAN)
		return
	editor.ui.toast(text + ("" if freeform() else " · REBUILD CITY (F6) TO SEE IT"))


## Sind alle Türen versiegelt?
func is_sealed_all(ref: String, entry) -> bool:
	return LiveCity.sealed_covers(sealed_value(ref), LiveCity.door_sides(entry, yaw_of(ref)))


## „2 OF 4 DOORS SEALED“ und Ähnliches
func door_state_text(ref: String, entry) -> String:
	var slots := door_slots(ref, entry)
	var sealed := 0
	for s: Dictionary in slots:
		if bool(s["sealed"]):
			sealed += 1
	if slots.is_empty():
		return "NO STREET DOOR"
	if sealed == 0:
		return "%s · ALL OPEN" % _plural(slots.size(), "DOOR")
	if sealed >= slots.size():
		return "ALL DOORS SEALED"
	return "%d OF %d DOORS SEALED" % [sealed, slots.size()]


## Wege hinein außer den Türen: Tunnel, Brücken, Kellerkiosks (Datei) – auf der Rasterstadt dazu die gebauten automatischen
func way_in(ref: String, entry) -> int:
	if freeform():
		return int(live.way_in_count(ref))
	var n := 0
	var lists := _lists()
	for kind: String in LiveCity.PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if d is Dictionary and _touches(d, ref):
				n += 1
	if n > 0 or entry == null:
		return n
	for el: Dictionary in elements():
		if bool(el.get("auto", false)) and String(el.get("state", "")) == "built" \
				and (el.get("entries", []) as Array).has(entry):
			n += 1
	return n


## Abschnitt ENTRANCES für ein Haus (Tafel des HOUSES-Werkzeugs, Formular im Inspektor): Zustand, ALL OPEN / NONE –
## TUNNEL ONLY, rote Warnung ohne Weg hinein. Hält sich mit einem eigenen Takt aktuell (geht mit der Karte weg).
func entrances_panel(box: Control, ref: String) -> void:
	if entry_of(ref) == null:
		return
	var card := Form.card(box, EditorTheme.COL_HOSTILE.darkened(0.45))
	Form.heading(card, "ENTRANCES")
	var state := Form.note(card, "", EditorTheme.COL_TEXT)
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(row)
	var open_all := Button.new()
	open_all.text = "ALL OPEN"
	open_all.toggle_mode = true
	open_all.focus_mode = Control.FOCUS_NONE
	open_all.clip_text = true
	open_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_all.tooltip_text = "Every street door opens"
	row.add_child(open_all)
	var seal_all := Button.new()
	seal_all.text = "NONE – TUNNEL ONLY"
	seal_all.toggle_mode = true
	seal_all.focus_mode = Control.FOCUS_NONE
	seal_all.clip_text = true
	seal_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seal_all.tooltip_text = "Seal every street door – the house is reached only through tunnels, street entrances or bridges"
	row.add_child(seal_all)
	open_all.pressed.connect(func() -> void: set_all_sealed(ref, entry_of(ref), false))
	seal_all.pressed.connect(func() -> void: set_all_sealed(ref, entry_of(ref), true))
	Form.note(card, "Or click a single door marker at the house to seal or open just that door.")
	var warn := Form.note(card, "", EditorTheme.COL_HOSTILE)
	var refresh := func() -> void:
		if not is_instance_valid(state) or not is_instance_valid(warn):
			return
		var entry = entry_of(ref)
		if entry == null:
			return
		var text := door_state_text(ref, entry)
		if state.text != text:
			state.text = text
		var all := is_sealed_all(ref, entry)
		var none := _sides(sealed_value(ref)).is_empty() and not all
		open_all.set_pressed_no_signal(none)
		seal_all.set_pressed_no_signal(all)
		var w := "NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE" if all and way_in(ref, entry) == 0 else ""
		warn.visible = w != ""
		if warn.text != w:
			warn.text = w
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.autostart = true
	timer.timeout.connect(refresh)
	card.add_child(timer)
	refresh.call()


# ==============================================================================
#  DATEN (die EINE Stelle, die city.underground / layout schreibt)
# ==============================================================================

func freeform() -> bool:
	return live != null and bool(live.ready())


## Register der Durchgänge der gebauten Stadt (freie Karte: nach dem letzten Neuaufbau) – null ohne
func passages():
	if freeform():
		return live.passages()
	var p: Variant = editor.city.get("passages") if editor.city != null else null
	return p if p is Node and is_instance_valid(p) else null


## Rasterstadt: city.underground (nur lesen, {} wenn es fehlt)
func _ug() -> Dictionary:
	var city: Variant = editor.data.get("city", {})
	var ug: Variant = (city as Dictionary).get("underground", {}) if city is Dictionary else {}
	return ug if ug is Dictionary else {}


func _ug_json() -> String:
	return var_to_str(_ug())


## Rasterstadt: Untergrund geändert, die Stadt steht noch im alten Stand (NOT BUILT YET)
func not_built() -> bool:
	return not freeform() and _ug_json() != _built_ug


## Die drei Sammlungen (nur lesen): freie Karte layout (Modell), Raster city.underground
func _lists() -> Dictionary:
	if freeform():
		return LiveCity.passage_lists(live.model)
	var ug := _ug()
	var out := {}
	for kind: String in LiveCity.PASSAGE_KINDS:
		out[kind] = ug.get(kind, []) if ug.get(kind) is Array else []
	return out


## EINE Übernahme (ein Undo): fn(target) schreibt über CityEdits.ug_* (GEN, „UNTERGRUND-DATEN FÜR DEN EDITOR“) – target ist
## auf der freien Karte das CityModel (editor.city_edit: live neu gebaut), auf der Rasterstadt der Missionsabschnitt city
## (editor.edit: Daten, gebaut mit F6)
func change(label: String, fn: Callable) -> void:
	_cache = {}
	_overlay_key = ""
	if freeform():
		editor.city_edit(label, func(model) -> void: fn.call(model))
		return
	editor.edit(label, func() -> void: fn.call(editor.data["city"]))


## Keller eines Hauses setzen (eine Übernahme)
func set_basements(ref: String, n: int) -> void:
	change("Basement", func(target) -> void: CityEdits.ug_set_basement(target, ref, clampi(n, 0, Levels.MAX_BASEMENTS)))


## Vorgabe der Datei für die Keller (-1 = keine, AUTO)
func basement_value(ref: String) -> int:
	if freeform():
		var h: Variant = live.houses().get(ref)
		if h is Dictionary:
			var b: Variant = (h as Dictionary).get("basement")
			if b is int or b is float:
				return int(b)
		return -1
	var table: Variant = _ug().get("houses", {})
	if table is Dictionary:
		var v: Variant = (table as Dictionary).get(_grid_key(table, ref))
		if v is int or v is float:
			return int(v)
	return -1


## Was gilt: Vorgabe der Datei, sonst der gebaute Stand (Automatik)
func basements_now(ref: String, entry) -> int:
	var v := basement_value(ref)
	if v >= 0:
		return v
	return int(world.interiors.basements_of(entry)) if entry != null else 0


## Kann dieses Haus keinen Keller haben? Grund (englisch) oder "" (final.md E3: Wahrzeichen, Cyber Labs)
func basement_blocked(entry) -> String:
	if entry == null:
		return "NO HOUSE"
	if not (entry.roof_spec as Dictionary).is_empty():
		return "LANDMARKS HAVE NO BASEMENTS"
	if String(entry.type_key) == "cyberlab":
		return "CYBER LABS HAVE NO BASEMENTS"
	if not freeform():
		var c := centre2(entry)
		if not Districts.landmark_at(roundi(c.x / Config.BLOCK_SPACING), roundi(c.y / Config.BLOCK_SPACING)).is_empty():
			return "LANDMARKS HAVE NO BASEMENTS"
	return ""


## Versiegelung aus der Datei: "all" | [Seiten] ([] = keine)
func sealed_value(ref: String) -> Variant:
	if freeform():
		var h: Variant = live.houses().get(ref)
		return (h as Dictionary).get("sealed", []) if h is Dictionary else []
	var table: Variant = _ug().get("sealed", {})
	if table is Dictionary:
		var key := _grid_key(table, ref)
		if (table as Dictionary).has(key):
			return (table as Dictionary)[key]
	# keine Vorgabe der Datei: so, wie gebaut (Tresor-Automatik der Rasterstadt, UndergroundPlan.sealed_for)
	return _built_sealed(entry_of(ref))


## Versiegelung des GEBAUTEN Eintrags: "all" (building_interiors.all_sealed) | [Seiten der zugemauerten Türen] (Weltachsen)
func _built_sealed(entry) -> Variant:
	if entry == null or world.interiors == null:
		return []
	if world.interiors.has_method("all_sealed") and bool(world.interiors.all_sealed(entry)):
		return "all"
	var out: Array = []
	var shut: Variant = entry.get("sealed_doors")
	if shut is Array:
		for d: Variant in shut:
			if d is Dictionary and (d as Dictionary).get("normal") is Vector3:
				var n: Vector3 = (d as Dictionary)["normal"]
				var side := LiveCity.side_of(0.0, Vector2(n.x, n.z))
				if not out.has(side):
					out.append(side)
	return out


## Drehung (Grad) eines Hauses für die Seitennummern (Raster: 0, Weltachsen)
func yaw_of(ref: String) -> float:
	if freeform():
		var h: Variant = live.houses().get(ref)
		return float((h as Dictionary).get("yaw", 0.0)) if h is Dictionary else 0.0
	return 0.0


## Durchgänge, die beim Rückbau auf depth_left Keller nicht mehr gingen (Tunnel tiefer, Kellerkiosks ohne Keller)
func passages_needing(ref: String, depth_left: int) -> int:
	var n := 0
	var lists := _lists()
	for kind: String in ["tunnels", "entrances"]:
		for d: Variant in lists[kind]:
			if not (d is Dictionary):
				continue
			for end_key: String in ["a", "b", "to"]:
				var end: Variant = (d as Dictionary).get(end_key)
				if end is Dictionary and _same_ref(String((end as Dictionary).get("house", "")), ref):
					if Levels.depth(Levels.from_public(int((end as Dictionary).get("level", -1)))) > depth_left:
						n += 1
	return n


## Gibt es schon einen Durchgang dieser Art zwischen a und b?
func connected(a_ref: String, b_ref: String, kind: String) -> bool:
	for d: Variant in _lists().get(kind, []):
		if d is Dictionary and _touches(d, a_ref) and _touches(d, b_ref):
			return true
	return false


func _touches(d: Dictionary, ref: String) -> bool:
	for end_key: String in ["a", "b", "to"]:
		var end: Variant = d.get(end_key)
		if end is Dictionary and _same_ref(String((end as Dictionary).get("house", "")), ref):
			return true
	return false


## Gleiches Haus? Freie Karte: gleiche Kennung; Raster: Schlüssel im Fangradius (UndergroundPlan.KEY_CATCH)
func _same_ref(x: String, y: String) -> bool:
	if x == y:
		return x != ""
	if freeform():
		return false
	var px := _parse_ref(x)
	var py := _parse_ref(y)
	return px != Vector2.INF and py != Vector2.INF and px.distance_to(py) <= UndergroundPlan.KEY_CATCH


## Vorhandener Schlüssel der Tabelle im Fangradius von ref, sonst ref selbst
func _grid_key(table: Variant, ref: String) -> String:
	if not (table is Dictionary) or (table as Dictionary).has(ref):
		return ref
	var at := _parse_ref(ref)
	if at == Vector2.INF:
		return ref
	for key: Variant in table:
		var p := _parse_ref(String(key))
		if p != Vector2.INF and p.distance_to(at) <= UndergroundPlan.KEY_CATCH:
			return String(key)
	return ref


static func _parse_ref(ref: String) -> Vector2:
	var parts := ref.split(",")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_float() or not parts[1].strip_edges().is_valid_float():
		return Vector2.INF
	return Vector2(parts[0].strip_edges().to_float(), parts[1].strip_edges().to_float())


## Seiten aus einer Versiegelung ([] für "all" – das fragt is_sealed_all)
static func _sides(sealed: Variant) -> Array:
	var out: Array = []
	if sealed is Array:
		for s: Variant in sealed:
			if (s is int or s is float) and not out.has(int(s)) and int(s) >= 0 and int(s) <= 3:
				out.append(int(s))
	return out


## Haus-Kennung für die Daten: freie Karte die Layout-Kennung, Raster der Schlüssel "x,z" der Grundrissmitte
func ref_of(entry) -> String:
	if entry == null or not is_instance_valid(entry.body):
		return ""
	if freeform():
		return LiveCity.house_id_of(entry)
	var c: Vector3 = entry.body.global_position
	return UndergroundPlan.house_key(Vector3(c.x, c.y - entry.size.y / 2.0, c.z))


## Eintrag zu einer Haus-Kennung (null, wenn es das Haus nicht gibt)
func entry_of(ref: String):
	if ref == "":
		return null
	if freeform():
		return live.house_entry(ref)
	var at := _parse_ref(ref)
	if at == Vector2.INF:
		return null
	var entry = world.building_at(Vector3(at.x, 0.0, at.y))
	if entry == null:
		return null
	return entry if centre2(entry).distance_to(at) <= UndergroundPlan.KEY_CATCH else null


## Anzeigename: freie Karte „HOUSE 0A3F“, Raster „BLDG 7A21“ (wie überall im Editor)
func name_of(entry) -> String:
	if entry == null:
		return "?"
	if freeform():
		var id := LiveCity.house_id_of(entry)
		if id != "":
			return "HOUSE " + id
	return String(world.building_code(entry))


# ==============================================================================
#  ELEMENTE: TUNNEL, KIOSKS, BRÜCKEN (gebaut genau, sonst aus der Datei)
# ==============================================================================

## Alle Durchgänge zum Zeichnen und Treffen: {"kind": tunnel|bridge|entrance, "id", "state": built|pending|refused,
## "auto": bool, "pts": PackedVector3Array (y = Fußboden), "width", "entrance" (Tunnel zu einem Platzkiosk), "entries"
## (Häuser an den Enden) – Kiosks dazu "plaza", "centre", "yaw", "size", "door", "poly", "tunnel"}
func elements() -> Array:
	var p = passages()
	var key := _elements_key(p)
	if String(_cache.get("key", "")) == key:
		return _cache["list"]
	var list: Array = []
	var lists := _lists()
	var in_data := {}
	for kind: String in LiveCity.PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if d is Dictionary:
				in_data[String((d as Dictionary).get("id", ""))] = true
	var seen := {}
	var removed: Array = _ug().get("removed", []) if not freeform() and _ug().get("removed") is Array else []
	if p != null:
		for id: String in _built_ids(p):
			var info: Variant = p.info(id) if p.has_method("info") else {}
			if not (info is Dictionary) or (info as Dictionary).is_empty():
				continue
			var i: Dictionary = info
			var entries: Array = []
			for e: Variant in i.get("ends", []):
				if e is Dictionary and (e as Dictionary).get("entry") != null:
					entries.append((e as Dictionary)["entry"])
			list.append({"kind": "bridge" if String(i.get("kind", "")) == "bridge" else "tunnel", "id": id,
				"state": _built_state(id, in_data, removed), "auto": _is_auto(id), "pts": i.get("pts", PackedVector3Array()),
				"width": float(i.get("width", Config.PASSAGE_TUNNEL_WIDTH)), "entrance": String(i.get("entrance", "")),
				"entries": entries})
			seen[id] = true
		if p.has_method("entrance_ids"):
			for id: Variant in p.entrance_ids():
				var info: Variant = p.entrance_info(String(id))
				if not (info is Dictionary) or (info as Dictionary).is_empty():
					continue
				var i: Dictionary = info
				var fwd: Vector3 = i.get("forward", Vector3.BACK)
				var origin: Vector3 = i.get("origin", Vector3.ZERO)
				var size: Vector3 = i.get("size", UndergroundPlan.CELLAR_KIOSK)
				var yaw := atan2(fwd.x, fwd.z)
				var centre := Vector2(origin.x, origin.z)
				var door: Vector3 = i.get("door", origin)
				var entries: Array = [i["entry"]] if i.get("entry") != null else []
				list.append({"kind": "entrance", "id": String(id), "state": _built_state(String(id), in_data, removed),
					"auto": _is_auto(String(id)),
					"plaza": String(i.get("kind", "")) == "plaza", "centre": centre, "yaw": yaw, "size": size,
					"door": Vector2(door.x, door.z), "poly": kiosk_poly(centre, yaw, size), "tunnel": String(i.get("tunnel", "")),
					"entries": entries})
				seen[String(id)] = true
	var pending := not_built()
	for kind: String in LiveCity.PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if not (d is Dictionary) or seen.has(String((d as Dictionary).get("id", ""))):
				continue
			var el := _element_from_data(kind, d)
			if el.is_empty():
				continue
			el["state"] = "pending" if pending else "refused"
			list.append(el)
	_cache = {"key": key, "list": list}
	return list


## Automatisch geplant (Rasterstadt, UndergroundPlan: Kennungen auto_tunnel_ / auto_bridge_ / auto_entrance_ …)?
func _is_auto(id: String) -> bool:
	return not freeform() and id.begins_with("auto_")


## Stand eines GEBAUTEN Elements: built, oder removed (Rasterstadt: gelöscht, steht aber bis F6 noch da)
func _built_state(id: String, in_data: Dictionary, removed: Array) -> String:
	if freeform():
		return "built"
	if _is_auto(id):
		return "removed" if removed.has(id) else "built"
	return "built" if in_data.has(id) else "removed"


func _elements_key(p) -> String:
	var parts: Array = []
	if freeform():
		parts = [live.model.get_instance_id(), live.revision(), live.underground_revision]
	else:
		parts = [hash(_ug_json())]
	parts.append(p.get_instance_id() if p != null else 0)
	return str(parts)


## Kennungen der eingetragenen Tunnel und Brücken des Registers
static func _built_ids(p) -> Array[String]:
	var out: Array[String] = []
	if p.has_method("passage_ids"):
		for id: Variant in p.passage_ids():
			out.append(String(id))
		return out
	var known: Variant = p.get("_passages")
	if known is Dictionary:
		for id: Variant in (known as Dictionary).keys():
			out.append(String(id))
	return out


## Element aus der Datei (nicht gebaut: vor F6 oder abgelehnt) – Lage so gut es ohne Register geht
func _element_from_data(kind: String, d: Dictionary) -> Dictionary:
	var id := String(d.get("id", ""))
	if kind == "entrances":
		var p := _xz(d.get("p"))
		if p == Vector2.INF:
			return {}
		var plaza := String(d.get("kind", "cellar")) == "plaza"
		var size: Vector3 = UndergroundPlan.PLAZA_KIOSK if plaza else UndergroundPlan.CELLAR_KIOSK
		var raw_yaw: Variant = d.get("yaw")
		var yaw := float(raw_yaw) if (raw_yaw is int or raw_yaw is float) else 0.0
		var centre := p - Vector2(sin(yaw), cos(yaw)) * size.z / 2.0
		var to: Variant = d.get("to")
		var to_d: Dictionary = to if to is Dictionary else {}
		var entries: Array = []
		var owner = entry_of(String(to_d.get("house", "")))
		if owner != null:
			entries.append(owner)
		return {"kind": "entrance", "id": id, "auto": false, "plaza": plaza, "centre": centre, "yaw": yaw, "size": size,
			"door": p, "poly": kiosk_poly(centre, yaw, size), "tunnel": String(to_d.get("tunnel", "")), "entries": entries}
	var ends: Array = []
	var entries: Array = []
	var level := Levels.basement(1) if kind == "tunnels" else Config.BRIDGE_MIN_LEVEL
	for end_key: String in ["a", "b"]:
		var end: Variant = d.get(end_key)
		if end is Dictionary:
			var e = entry_of(String((end as Dictionary).get("house", "")))
			ends.append(e)
			if e != null:
				entries.append(e)
				if end_key == "a":
					level = Levels.from_public(int((end as Dictionary).get("level", level)))
	var pts2 := PackedVector2Array()
	var raw: Variant = d.get("pts")
	if raw is Array or raw is PackedVector2Array:
		for v: Variant in raw:
			var q := _xz(v)
			if q != Vector2.INF:
				pts2.append(q)
	if pts2.size() < 2:
		pts2 = PackedVector2Array()
		for e: Variant in ends:
			if e != null:
				pts2.append(centre2(e))
	if pts2.size() < 2:
		return {}
	var y := -3.5 if kind == "tunnels" else float(level) * Config.FLOOR_HEIGHT
	if not ends.is_empty() and ends[0] != null:
		y = float(world.interiors.floor_world_y(ends[0], level))
	var pts := PackedVector3Array()
	for q: Vector2 in pts2:
		pts.append(Vector3(q.x, y, q.y))
	var b: Variant = d.get("b")
	return {"kind": "tunnel" if kind == "tunnels" else "bridge", "id": id, "auto": false, "pts": pts,
		"width": float(d.get("width", Config.PASSAGE_TUNNEL_WIDTH if kind == "tunnels" else Config.PASSAGE_BRIDGE_WIDTH)),
		"entrance": String((b as Dictionary).get("entrance", "")) if b is Dictionary else "", "entries": entries}


## Element unter dem Zeiger (kinds: welche Arten): Kiosks über die Grundfläche, Tunnel über den Abstand zur Mittellinie am
## Boden, Brücken über den Bildabstand zum Deck (sie hängen in der Luft)
func element_under(screen: Vector2, p: Vector2, kinds: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	var camera: Camera3D = editor.cam.camera
	for el: Dictionary in elements():
		var kind := String(el["kind"])
		if not kinds.has(kind) or String(el.get("state", "")) == "removed":
			continue
		var d := INF
		match kind:
			"entrance":
				if p != Vector2.INF:
					var poly: PackedVector2Array = el["poly"]
					if Geometry2D.is_point_in_polygon(p, poly):
						d = -1.0
					else:
						var c: Vector2 = el["centre"]
						var size: Vector3 = el["size"]
						var reach := size.z / 2.0 + 0.6
						if c.distance_to(p) <= reach:
							d = c.distance_to(p) - reach
			"tunnel":
				if p != Vector2.INF:
					var line := flat_pts(el["pts"])
					var hit := LiveCity.closest_on(line, p)
					var dist := float(hit.get("distance", INF))
					if dist <= float(el["width"]) / 2.0 + 0.8:
						d = dist
			"bridge":
				var pts: PackedVector3Array = el["pts"]
				if pts.size() >= 2 and not camera.is_position_behind(pts[0]) and not camera.is_position_behind(pts[pts.size() - 1]):
					var a := camera.unproject_position(pts[0])
					var b := camera.unproject_position(pts[pts.size() - 1])
					var px := Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)
					if px <= PICK_PX:
						d = px * 0.1
		if d < best_d:
			best_d = d
			best = el
	return best


## Platzkiosk unter p (Tunnelziel) – {} sonst
func plaza_at(p: Vector2) -> Dictionary:
	for el: Dictionary in elements():
		if String(el["kind"]) == "entrance" and bool(el.get("plaza", false)):
			var poly: PackedVector2Array = el["poly"]
			if Geometry2D.is_point_in_polygon(p, poly) or (el["centre"] as Vector2).distance_to(p) < 1.5:
				var out := el.duplicate()
				# Tunnel gilt nur, wenn es ihn wirklich gibt (sonst darf man einen neuen ziehen)
				var t := String(out.get("tunnel", ""))
				if t != "" and not _has_passage(t):
					out["tunnel"] = ""
				return out
	return {}


func _has_passage(id: String) -> bool:
	for el: Dictionary in elements():
		if String(el["id"]) == id and String(el["kind"]) == "tunnel":
			return true
	return false


static func _element_word(el: Dictionary) -> String:
	match String(el.get("kind", "")):
		"tunnel":
			return "TUNNEL"
		"bridge":
			return "BRIDGE"
		"entrance":
			return "PLAZA ENTRANCE" if bool(el.get("plaza", false)) else "STREET ENTRANCE"
	return "PASSAGE"


## Kurzbilanz für die Tafel
func summary() -> String:
	var counts := {"tunnel": 0, "bridge": 0, "entrance": 0, "refused": 0, "pending": 0}
	for el: Dictionary in elements():
		var state := String(el.get("state", "built"))
		if state == "removed":
			continue
		counts[String(el["kind"])] = int(counts[String(el["kind"])]) + 1
		if state == "refused" or state == "pending":
			counts[state] = int(counts[state]) + 1
	var text := "%s · %s · %s" % [_plural(int(counts["tunnel"]), "tunnel"), _plural(int(counts["entrance"]), "street entrance"),
		_plural(int(counts["bridge"]), "bridge")]
	var sealed := _sealed_refs().size()
	if sealed > 0:
		text += " · %s with sealed doors" % _plural(sealed, "house")
	if int(counts["pending"]) > 0:
		text += "\n%d planned – REBUILD CITY (F6) builds them" % int(counts["pending"])
	return text


## Rote Warnungen für die Tafel: abgelehnte Durchgänge, versiegelte Häuser ohne Weg hinein
func warnings_text() -> String:
	var lines := PackedStringArray()
	for el: Dictionary in elements():
		if String(el.get("state", "")) == "refused":
			lines.append("⛔ %s %s IS NOT BUILT – CHECK BASEMENTS, FLOORS AND ITS WAY" % [_element_word(el), String(el["id"])])
	for ref: String in _sealed_refs():
		var entry = entry_of(ref)
		if entry != null and is_sealed_all(ref, entry) and way_in(ref, entry) == 0:
			lines.append("⛔ %s: NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE" % name_of(entry))
		if lines.size() >= 6:
			break
	return "\n".join(lines)


## Häuser mit versiegelten Türen (Kennungen)
func _sealed_refs() -> Array:
	var out: Array = []
	if freeform():
		var house_list: Dictionary = live.houses()
		for id: Variant in house_list:
			var h: Variant = house_list[id]
			if h is Dictionary:
				var s: Variant = (h as Dictionary).get("sealed", [])
				if (s is String and String(s) == "all") or (s is Array and not (s as Array).is_empty()):
					out.append(String(id))
		return out
	var table: Variant = _ug().get("sealed", {})
	if table is Dictionary:
		for key: Variant in table:
			out.append(String(key))
	return out


## Rasterstadt: Karte „NOT BUILT YET“ mit REBUILD (nur sichtbar, solange der Untergrund geändert und nicht gebaut ist)
func not_built_card(box: Control) -> void:
	if freeform():
		return
	var card := Form.card(box, EditorTheme.COL_NEUTRAL)
	var head := Label.new()
	head.text = "NOT BUILT YET"
	head.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	head.add_theme_font_size_override("font_size", 15)
	card.add_child(head)
	Form.note(card, "Your underground changes are planned – the 3D view still shows the old city.", EditorTheme.COL_TEXT)
	var rebuild := Form.button(card, "⟳ REBUILD CITY (F6)", func() -> void: editor.rebuild_city(),
		"Build the city with your changes (takes a few seconds) – UNDO keeps working")
	rebuild.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	var holder := card.get_parent() as Control
	editor.ui.tool_panel._live(func() -> void:
		if is_instance_valid(holder):
			holder.visible = not_built())


# ==============================================================================
#  ÜBERLAGERUNG
# ==============================================================================

func _redraw() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Overlay.make(editor, "UndergroundToolOverlay", 9)
	_watch()
	_drop_stale()
	var dist: float = editor.cam.distance
	var pivot: Vector3 = editor.cam.pivot
	var key := "%s|%s|%s|%s|%s|%d|%s|%s" % [mode(), str(_ghost), str(_hover), str(_draft), _elements_key(passages()),
		roundi(log(maxf(dist, 1.0)) * 12.0), str(Vector2i(roundi(pivot.x / 40.0), roundi(pivot.z / 40.0))),
		str(editor.brush.get("ug_level", 0))]
	if key == _overlay_key:
		return
	_overlay_key = key
	var m := Overlay.begin(_overlay)
	var w := Overlay.px_width(dist, 3.0)
	match mode():
		"basement":
			_draw_basements(m, w)
		"doors":
			_draw_sealed(m, w)
	draw_elements(m, w, String((_hover.get("el", {}) as Dictionary).get("id", "")) if _hover.get("el") is Dictionary else "")
	match mode():
		"basement":
			if _hover.has("entry"):
				var poly := entry_poly(_hover["entry"])
				Overlay.outline(m, poly, w * 1.4, Color(_severity_color(_ghost), 0.95))
		"entrance":
			_draw_entrance_ghost(m, w)
		"tunnel":
			_draw_tunnel_ghost(m, w)
		"doors":
			if _hover.has("entry"):
				Overlay.outline(m, entry_poly(_hover["entry"]), w, Color(1.0, 1.0, 1.0, 0.8))
				_draw_slots(m, w, _hover.get("slots", []), int(_hover.get("slot", -1)))
	m.surface_end()


## Bestehende Durchgänge schematisch: Tunnel als Band am Boden (echte Breite blass, Mittellinie kräftig), Kiosks als
## Grundfläche mit Türpfeil, Brücken als Deck in ihrer Höhe. Grün gebaut, blass automatisch, amber geplant, rot abgelehnt.
func draw_elements(m: ImmediateMesh, w: float, highlight := "", kinds: Array = ["tunnel", "entrance", "bridge"]) -> void:
	for el: Dictionary in elements():
		var kind := String(el["kind"])
		if not kinds.has(kind):
			continue
		var col := COL_UG
		var alpha := 0.9
		if bool(el.get("auto", false)):
			alpha = 0.45
		match String(el.get("state", "built")):
			"pending":
				col = COL_AMBER
			"refused":
				col = COL_RED
			"removed":
				col = COL_RED
				alpha = 0.3
		if String(el["id"]) == highlight:
			col = COL_RED
			alpha = 1.0
		var dashed := String(el.get("state", "built")) != "built"
		match kind:
			"tunnel":
				var line := flat_pts(el["pts"])
				Overlay.band(m, line, float(el["width"]), Color(col, alpha * 0.22))
				if dashed:
					for i in line.size() - 1:
						Overlay.dashed(m, line[i], line[i + 1], w, 1.5, Color(col, alpha))
				else:
					Overlay.band(m, line, w, Color(col, alpha))
			"entrance":
				var poly: PackedVector2Array = el["poly"]
				Overlay.fill(m, poly, Color(col, alpha * 0.35))
				Overlay.outline(m, poly, w, Color(col, alpha))
				var yaw := float(el["yaw"])
				Overlay.arrow(m, el["door"], Vector2(sin(yaw), cos(yaw)), 1.6, w, Color(col, alpha))
			"bridge":
				var pts: PackedVector3Array = el["pts"]
				if pts.size() >= 2:
					var a := pts[0]
					var b := pts[pts.size() - 1]
					band3(m, a, b, float(el["width"]), Color(COL_OK if col == COL_UG else col, alpha * 0.3))
					band3(m, a, b, w, Color(COL_OK if col == COL_UG else col, alpha))


## BASEMENT: Häuser mit Keller um die Kamera grün eingefärbt (kräftiger mit 2 Kellern)
func _draw_basements(m: ImmediateMesh, w: float) -> void:
	var pivot: Vector3 = editor.cam.pivot
	var reach := maxf(SHOW_REACH, float(editor.cam.distance) * 1.5)
	for entry in _entries_near(Rect2(Vector2(pivot.x, pivot.z) - Vector2(reach, reach), Vector2(reach, reach) * 2.0)):
		var n := basements_now(ref_of(entry), entry)
		if n <= 0:
			continue
		var poly := entry_poly(entry)
		Overlay.fill(m, poly, Color(COL_UG, 0.08 + 0.1 * float(n)))
		Overlay.outline(m, poly, w * 0.8, Color(COL_UG, 0.35 + 0.25 * float(n)))


## DOORS: Häuser mit versiegelten Türen rot (alle) bzw. amber (einzelne) umrandet
func _draw_sealed(m: ImmediateMesh, w: float) -> void:
	for ref: String in _sealed_refs():
		var entry = entry_of(ref)
		if entry == null:
			continue
		var all := is_sealed_all(ref, entry)
		var poly := entry_poly(entry)
		Overlay.fill(m, poly, Color(COL_RED if all else COL_AMBER, 0.12))
		Overlay.outline(m, poly, w, Color(COL_RED if all else COL_AMBER, 0.85))
		for s: Dictionary in door_slots(ref, entry):
			if bool(s["sealed"]):
				_draw_sealed_mark(m, s["at"], w)


## Türmarken: offen = grünes Kästchen mit Pfeil nach außen, versiegelt = rotes Feld mit Kreuz; die unter dem Zeiger größer
func _draw_slots(m: ImmediateMesh, w: float, slots: Array, hot: int) -> void:
	for i in slots.size():
		var s: Dictionary = slots[i]
		var at: Vector2 = s["at"]
		var big := 1.4 if i == hot else 1.0
		if bool(s["sealed"]):
			_draw_sealed_mark(m, at, w * big)
		else:
			Overlay.square(m, at, 0.55 * big, Color(COL_OPEN, 0.95), w * big)
			Overlay.arrow(m, at, s["n"], 1.2 * big, w * big, Color(COL_OPEN, 0.95))


func _draw_sealed_mark(m: ImmediateMesh, at: Vector2, w: float) -> void:
	Overlay.disc(m, at, 0.6, Color(COL_RED, 0.75))
	Overlay.band(m, PackedVector2Array([at + Vector2(-0.45, -0.45), at + Vector2(0.45, 0.45)]), w, Color(1.0, 1.0, 1.0, 0.95))
	Overlay.band(m, PackedVector2Array([at + Vector2(-0.45, 0.45), at + Vector2(0.45, -0.45)]), w, Color(1.0, 1.0, 1.0, 0.95))


func _draw_entrance_ghost(m: ImmediateMesh, w: float) -> void:
	if String(_draft.get("kind", "")) == "plaza":
		var poly: PackedVector2Array = _draft["poly"]
		Overlay.fill(m, poly, Color(COL_OK, 0.3))
		Overlay.outline(m, poly, w, Color(COL_OK, 0.95))
		var yaw := float(_draft["yaw"])
		Overlay.arrow(m, _draft["door"], Vector2(sin(yaw), cos(yaw)), 1.8, w, Color(COL_OK, 1.0))
		_draw_trench(m, w, _ghost)
		for q: Vector2 in (_draft["bends"] as PackedVector2Array):
			Overlay.square(m, q, 0.5, Color(1.0, 1.0, 1.0, 0.9), w)
		if _hover.has("entry"):
			Overlay.outline(m, entry_poly(_hover["entry"]), w * 1.3, Color(_severity_color(_ghost), 0.95))
		return
	if _ghost.is_empty() or not _ghost.has("poly"):
		return
	var color := _severity_color(_ghost)
	var poly: PackedVector2Array = _ghost["poly"]
	Overlay.fill(m, poly, Color(color, 0.3))
	Overlay.outline(m, poly, w * 1.2, Color(color, 0.95))
	var yaw := float(_ghost["yaw"])
	Overlay.arrow(m, _ghost["door"], Vector2(sin(yaw), cos(yaw)), 1.8, w * 1.1, Color(color, 1.0))
	if String(_ghost.get("kind", "")) == "cellar":
		# unten: Ausgang in der Kellerwand unter der Kioskmitte
		var foot: Vector2 = _ghost["foot"]
		var n: Vector2 = _ghost["n"]
		var t := Vector2(-n.y, n.x) * UndergroundPlan.KIOSK_EXIT_WIDTH / 2.0
		Overlay.band(m, PackedVector2Array([foot - t, foot + t]), w * 2.0, Color(COL_UG, 0.95))
		Overlay.outline(m, entry_poly(_ghost["entry"]), w, Color(color, 0.7))


func _draw_tunnel_ghost(m: ImmediateMesh, w: float) -> void:
	if _draft.is_empty():
		if _hover.has("entry"):
			Overlay.outline(m, entry_poly(_hover["entry"]), w * 1.4, Color(_severity_color(_ghost), 0.95))
		return
	var a_entry = entry_of(String(_draft["a"]))
	if a_entry != null:
		Overlay.outline(m, entry_poly(a_entry), w * 1.4, Color(COL_OK, 0.95))
	_draw_trench(m, w, _ghost)
	for q: Vector2 in (_draft["bends"] as PackedVector2Array):
		Overlay.square(m, q, 0.5, Color(1.0, 1.0, 1.0, 0.9), w)
	if _hover.has("entry") and _hover["entry"] != a_entry:
		Overlay.outline(m, entry_poly(_hover["entry"]), w * 1.4, Color(_severity_color(_ghost), 0.95))
	elif String(_hover.get("what", "")) == "kiosk":
		Overlay.outline(m, (_hover["el"] as Dictionary)["poly"], w * 1.4, Color(_severity_color(_ghost), 0.95))


## Geistgraben: echte Breite blass, Mittellinie kräftig; offenes Ende gestrichelt
func _draw_trench(m: ImmediateMesh, w: float, g: Dictionary) -> void:
	var line: PackedVector2Array = g.get("line", PackedVector2Array())
	if line.size() < 2:
		return
	var color := _severity_color(g) if not bool(g.get("open", false)) else COL_OK
	Overlay.band(m, line, Config.PASSAGE_TUNNEL_WIDTH, Color(color, 0.25))
	if bool(g.get("open", false)):
		for i in line.size() - 1:
			Overlay.dashed(m, line[i], line[i + 1], w * 1.2, 1.2, Color(color, 0.95))
	else:
		Overlay.band(m, line, w * 1.2, Color(color, 0.95))


func _severity_color(g: Dictionary) -> Color:
	match String(g.get("severity", "ok")):
		"red":
			return COL_RED
		"amber":
			return COL_AMBER
	return COL_OK


## Überlagerung weg, sobald ein anderes Werkzeug dran ist (der Editor ruft process nur beim aktiven) – ein Bildtakt prüft es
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
#  GEOMETRIE (reine Hilfen, auch für editor_bridges / editor_houses)
# ==============================================================================

func _entries_near(r: Rect2) -> Array:
	var out: Array = []
	var interiors = world.interiors if world != null else null
	if interiors == null:
		return out
	var by_cell: Dictionary = interiors._by_cell
	var bs := Config.BLOCK_SPACING
	var lo := Vector2i(roundi(r.position.x / bs), roundi(r.position.y / bs))
	var hi := Vector2i(roundi(r.end.x / bs), roundi(r.end.y / bs))
	var seen := {}
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for entry in by_cell.get(Vector2i(cx, cz), []):
				if seen.has(entry) or not is_instance_valid(entry.body) or not (entry.body as Node).is_inside_tree():
					continue
				seen[entry] = true
				if entry_rect(entry).intersects(r, true):
					out.append(entry)
	return out


## Öffentlich für die anderen Werkzeuge
func entries_near(r: Rect2) -> Array:
	return _entries_near(r)


## Haus unter dem Zeiger: erst der Strahl auf die Hauskörper (Dach/Fassade), dann der Grundriss am Bodenpunkt. Auf freien
## Karten nur Häuser des Layouts.
func house_under(screen: Vector2, p: Vector2):
	var entry = world.pick_building(editor.cam.camera, screen)
	if entry == null and p != Vector2.INF:
		entry = world.building_at(Vector3(p.x, 0.0, p.y))
	if entry != null and ref_of(entry) == "":
		return null
	return entry


## Nächstes Haus, dessen Grundriss (um reach gewachsen) p enthält
func _house_near(p: Vector2, reach: float):
	var best = null
	var best_d := INF
	for entry in _entries_near(Rect2(p - Vector2(reach, reach), Vector2(reach, reach) * 2.0)):
		var r := entry_rect(entry)
		if not r.grow(reach).has_point(p) or ref_of(entry) == "":
			continue
		var d := centre2(entry).distance_to(p)
		if d < best_d:
			best_d = d
			best = entry
	return best


## Liegt q auf der Fahrbahn? Freie Karte: Mittellinie näher als die halbe Breite; Raster: wie Passages._over_street
func on_road(q: Vector2) -> bool:
	if freeform():
		return not (live.road_near(q, 0.0) as Dictionary).is_empty()
	return grid_street(q)


static func grid_street(q: Vector2) -> bool:
	if Terrain.ground_override.is_valid():
		return false
	var bx := roundf(q.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(q.y / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	if absf(q.x - bx) <= half and absf(q.y - bz) <= half:
		return false
	var at := Vector3(q.x, 0.0, q.y)
	return not (Districts.in_superblock(at) or StreetLayout.covered(at))


## Ebene der Tunnel (Tafel B1/B2, intern)
func tunnel_level() -> int:
	var l := int(editor.brush.get("ug_level", Levels.basement(1)))
	return l if Levels.is_basement(l) else Levels.basement(1)


## Steht der Eintrag noch (freie Karte: ein live neu gebautes Haus ist ein NEUER Eintrag, der alte Körper hängt aus und
## wird am Bildende frei – globale Lage gibt es dann nicht mehr)?
static func valid(entry) -> bool:
	return entry != null and is_instance_valid(entry.body) and (entry.body as Node).is_inside_tree()


## Zeiger-Stand mit verschwundenen Häusern verwerfen (nach einer Übernahme, Rückgängig) – der nächste Zug rechnet neu
func _drop_stale() -> void:
	if _hover.has("entry") and not valid(_hover["entry"]):
		_hover = {}
		_ghost = {}
	if _ghost.has("entry") and not valid(_ghost["entry"]):
		_ghost = {}


static func centre2(entry) -> Vector2:
	var c: Vector3 = entry.body.global_position
	return Vector2(c.x, c.z)


## Grundriss als Rechteck (Häuser stehen achsparallel; size ist in Weltachsen registriert)
static func entry_rect(entry) -> Rect2:
	var c := centre2(entry)
	var half := Vector2(entry.size.x, entry.size.z) / 2.0
	return Rect2(c - half, half * 2.0)


static func entry_poly(entry) -> PackedVector2Array:
	var r := entry_rect(entry)
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Türen eines Eintrags: [{"normal": Vector3, "offset": float}] – Haupttür, weitere offene und die zugemauerten
## (building_interiors filtert versiegelte aus door_normal/extra_doors heraus und führt sie in sealed_doors)
static func door_list(entry) -> Array:
	var out: Array = [{"normal": entry.door_normal, "offset": float(entry.door_offset)}]
	var more: Array = []
	for d: Variant in entry.extra_doors:
		more.append(d)
	var shut: Variant = entry.get("sealed_doors")
	if shut is Array:
		more.append_array(shut)
	for d: Variant in more:
		if not (d is Dictionary):
			continue
		var n: Variant = (d as Dictionary).get("normal", Vector3.ZERO)
		var off := float((d as Dictionary).get("offset", 0.0))
		var known := false
		for o: Dictionary in out:
			if n is Vector3 and (o["normal"] as Vector3).is_equal_approx(n) and absf(float(o["offset"]) - off) < 0.05:
				known = true
				break
		if not known and n is Vector3:
			out.append({"normal": n, "offset": off})
	return out


## Punkte out_dist VOR allen Türen eines Eintrags (wie building_interiors.door_spots_by_block)
static func door_spots(entry, out_dist := 0.6) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := centre2(entry)
	var half := Vector2(entry.size.x, entry.size.z) / 2.0
	for d: Dictionary in door_list(entry):
		var n3: Vector3 = d["normal"]
		if n3.length_squared() < 0.01:
			continue
		var n := Vector2(n3.x, n3.z).normalized()
		var ext := absf(n.x) * half.x + absf(n.y) * half.y
		out.append(c + n * (ext + out_dist) + Vector2(-n.y, n.x) * float(d["offset"]))
	return out


## Grundfläche eines Kiosks: Mitte, yaw wie Basis(UP, yaw) (Tür = (sin yaw, cos yaw)), size x quer, z längs
static func kiosk_poly(centre: Vector2, yaw: float, size: Vector3) -> PackedVector2Array:
	var fwd := Vector2(sin(yaw), cos(yaw))
	var side := Vector2(cos(yaw), -sin(yaw))
	var hx := side * size.x / 2.0
	var hz := fwd * size.z / 2.0
	return PackedVector2Array([centre - hx - hz, centre + hx - hz, centre + hx + hz, centre - hx + hz])


static func overlap_area(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var area := 0.0
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		var s := 0.0
		for i in piece.size():
			var p := piece[i]
			var q := piece[(i + 1) % piece.size()]
			s += p.x * q.y - q.x * p.y
		area += absf(s) * 0.5
	return area


## Linienzug ab der Stelle, an der er das Rechteck verlässt (Anfang innen), bzw. mit dem Lot auf die nächste Kante davor
## (Anfang außen) – dieselbe Rechnung wie UndergroundPlan._clip_start, damit Geist und Bau übereinstimmen
static func clip_start(pts: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i < pts.size() and r.has_point(pts[i]):
		i += 1
	if i >= pts.size():
		return out
	if i == 0:
		out.append(pts[0].clamp(r.position, r.end))
	else:
		out.append(_leave(r, pts[i - 1], pts[i]))
	for k in range(i, pts.size()):
		if pts[k].distance_to(out[out.size() - 1]) > 0.01:
			out.append(pts[k])
	return out


static func _leave(r: Rect2, p: Vector2, q: Vector2) -> Vector2:
	var d := q - p
	var t := 1.0
	if d.x > 0.0:
		t = minf(t, (r.end.x - p.x) / d.x)
	elif d.x < 0.0:
		t = minf(t, (r.position.x - p.x) / d.x)
	if d.y > 0.0:
		t = minf(t, (r.end.y - p.y) / d.y)
	elif d.y < 0.0:
		t = minf(t, (r.position.y - p.y) / d.y)
	return p + d * clampf(t, 0.0, 1.0)


static func flat_pts(pts: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts is PackedVector3Array:
		for v: Vector3 in (pts as PackedVector3Array):
			out.append(Vector2(v.x, v.z))
	return out


## Waagrechtes Band von a nach b in der Höhe der Punkte (Brückendeck, Etagenband an der Fassade)
static func band3(m: ImmediateMesh, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length_squared() < 0.0001:
		return
	var n2 := Vector2(-d.y, d.x).normalized() * width * 0.5
	var n := Vector3(n2.x, 0.0, n2.y)
	for v: Vector3 in [a + n, b + n, b - n, a + n, b - n, a - n]:
		m.surface_set_color(color)
		m.surface_add_vertex(v)


static func _flat(p: Variant) -> Vector2:
	return Vector2((p as Vector3).x, (p as Vector3).z) if p is Vector3 else Vector2.INF


## [x, z] | [x, y, z] | Vector2 | Vector3 -> Vector2 (INF, wenn nichts davon)
static func _xz(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Vector3:
		return Vector2((v as Vector3).x, (v as Vector3).z)
	if v is Array and (v as Array).size() == 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Array and (v as Array).size() >= 3:
		return Vector2(float(v[0]), float(v[2]))
	return Vector2.INF


## Punkt für die Datei: [x, z] auf 0,01 m
static func arr2(p: Vector2) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]


static func arr_pts(pts: PackedVector2Array) -> Array:
	var out: Array = []
	for p: Vector2 in pts:
		out.append(arr2(p))
	return out


static func _plural(n: int, word: String) -> String:
	if n == 1:
		return "%d %s" % [n, word]
	return "%d %s%s" % [n, word, "S" if word == word.to_upper() else "s"]


# ==============================================================================
#  TAFEL
# ==============================================================================

func build_panel(box: VBoxContainer) -> void:
	var ui = editor.ui
	var brush: Dictionary = editor.brush
	var current := mode()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(grid)
	for m: Array in [["basement", "▼ BASEMENT", "Click a house: 0 → 1 → 2 basement levels – reached by its lift"],
			["entrance", "▣ ENTRANCE", "A stair kiosk on the sidewalk down into a basement – or a metro kiosk on open paving with its own tunnel"],
			["tunnel", "TUNNEL", "From basement to basement: click house A, bends, then house B"],
			["doors", "SEAL DOORS", "Seal street doors – a house with all doors sealed is reached only by tunnel, entrance or bridge"],
			["remove", "✕ REMOVE", "Click a tunnel, street entrance or bridge to remove it"]]:
		var key := String(m[0])
		var b := Button.new()
		b.text = String(m[1])
		b.toggle_mode = true
		b.button_pressed = current == key
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(m[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			brush["ug_mode"] = key
			cancel()
			ui.refresh_tool())
		grid.add_child(b)
	var card := Form.card(box, COL_UG.darkened(0.45))
	Form.heading(card, "CHOSEN: " + String(MODE_NAMES[current]))
	Form.note(card, String(MODE_HELP[current]), EditorTheme.COL_TEXT)
	match current:
		"tunnel":
			var levels := GridContainer.new()
			levels.columns = 2
			levels.add_theme_constant_override("h_separation", 4)
			levels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			Form.row(box, "LEVEL", "Both ends of a tunnel lie on the same basement level").add_child(levels)
			for l: int in [Levels.basement(1), Levels.basement(2)]:
				var level := l
				var b := Button.new()
				b.text = Levels.short_label(level)
				b.toggle_mode = true
				b.button_pressed = tunnel_level() == level
				b.focus_mode = Control.FOCUS_NONE
				b.tooltip_text = Levels.label(level)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(func() -> void:
					brush["ug_level"] = level
					cancel()
					ui.refresh_tool())
				levels.add_child(b)
	if freeform():
		Form.button(box, "✦ AUTO-FILL", func() -> void: autofill(),
			"Suggest basements, tunnels, bridges and street entrances for the whole map – one undo")
	else:
		# NOT BUILT YET zeigt die Stadt-Tafel oben (editor_tool_panel._ug_pending -> not_built)
		Form.check(box, "AUTOMATIC UNDERGROUND", bool(_ug().get("auto", true)), func(on: bool) -> void: set_auto(on),
			"Basements, tunnels, bridges and street entrances the city plans by itself (like Free Roam)")
		var removed: Array = _ug().get("removed", []) if _ug().get("removed") is Array else []
		if not removed.is_empty():
			Form.button(box, "RESTORE %d REMOVED" % removed.size(), func() -> void:
				restore_removed()
				ui.refresh_tool(), "Bring back the automatic passages you removed")
	Form.hint(box, "Green = built · pale = automatic · amber = planned · red = refused.\n" +
		"The ghost turns red when it can't be built – the reason is at the pointer.")
	Form.separator(box)
	var stats := Form.note(box, "", EditorTheme.COL_TEXT)
	var warn := Form.note(box, "", EditorTheme.COL_HOSTILE)
	ui.tool_panel._live(func() -> void:
		if not is_instance_valid(stats) or not is_instance_valid(warn):
			return
		var text := summary()
		if stats.text != text:
			stats.text = text
		var w := warnings_text()
		warn.visible = w != ""
		if warn.text != w:
			warn.text = w)
