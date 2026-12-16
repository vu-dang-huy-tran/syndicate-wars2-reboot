extends Control
## briefing_map.gd – DIE LAGEKARTE DES BRIEFINGS: Straßen, Häuser, Objekte, Zonen und Marker aus
## BriefingData.summary(data).map, gezeichnet als Drahtgitter in Cyan auf fast schwarzem Grund – dieselbe Platte mit
## eingelassenem Feld wie die Minikarte im Spiel (sw_chrome.gd), damit Briefing und HUD wie EIN Gerät aussehen.
##
## Warum gezeichnet und nicht gebacken (wie die Minikarte): Im Menü und im Briefing steht keine Stadt – es gibt weder
## Bodenraster noch Häuserknoten. Die Zusammenfassung liefert Linien und Grundrisse als Zahlen; ein paar hundert
## draw-Aufrufe kosten weniger als ein einziges Bild zu backen, und die Karte bleibt in jeder Größe scharf.
##
## Norden ist oben (-z), x nach rechts – ohne Drehung wie die Minikarte, weil hier niemand eine Kamera dreht.
## highlight(thing) lässt ein Ding pulsieren (Ziel überfahren, Dossier gewählt, Agent gewählt). compact = die
## Vorschau im Hauptmenü: nur das Feld, ohne Kopfzeile und Legende.
##
## HOLO-LOOK (Nutzerwunsch 2026-10-05 „das Menü ist ein PROJEKTOR“): Die Karte zeichnet keine eigene Platte mehr – sie
## liegt in einem Holo-Kasten (briefing_screen.gd) und ist selbst ein Hologramm: durchscheinender Grund, Fliederrahmen,
## Drahtgitter in Cyan. reveal() lässt sie sich von oben nach unten materialisieren (das Feld wächst hinter einer hellen
## Abtastkante auf), sobald ihr Kasten steht; ohne Aufruf steht sie sofort ganz da (Menüvorschau). Überfahren eines
## Markers spielt den Kartenton des Originals (map_highlight.wav).
##
## ANKLICKBAR (Nutzerwunsch 2026-10-05: „wenn ich auf der Tactical Map auf Punkte drücke, wird mir das 3D-Modell als
## Hologramm … angezeigt“): Mit clickable = true (das Briefing) zeigt jeder Marker beim Überfahren einen Ring und die
## Zeigehand, auch Feinde und Agenten; eine Zone ohne Ziel trifft man in ihrer Fläche. Ein Klick meldet marker_clicked
## mit {kind, thing, slot, label, id, pos} – was daraus wird (Akte zeigen, Scan-Karte mit Hologramm), entscheidet der
## Bildschirm. Die Menüvorschau (compact) bleibt eine reine Ansicht.

signal marker_clicked(info: Dictionary)

const Chrome = preload("res://scripts/ui/sw_chrome.gd")
const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")   # Ebenen-Kurznamen (Keller B1/B2)
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")

const HEADER_H := 30.0
const LEGEND_H := 26.0
const PAD := 8.0
## Die Karte bewegt sich (Abtastlinie, Pulse) – 30 Bilder je Sekunde reichen dafür, der Rest der Oberfläche steht still
const REDRAW_HZ := 30.0
## Ab so vielen Pixeln Abstand zählt ein Marker beim Überfahren mit der Maus nicht mehr als getroffen
const HOVER_RADIUS := 12.0
## ÜBEREINANDERLIEGENDE MARKER (Polish 2026-10-05, dritter Durchgang – ein Punk stand auf dem Wissenschaftler, Ziel 1,
## und der Klick traf den Punk): Es gewinnt die nächste Mitte. Liegen Mitten höchstens HOVER_TIE Pixel weiter weg als
## die nächste, gilt das als Gleichstand – dann geht ein Ziel mit Nummer vor, danach ein Zielmarker, dann der Rest.
const HOVER_TIE := 3.0
## Stehen die vier Agenten enger als das beieinander, bekommt der Trupp EINE Beschriftung statt vier Nummern
const SQUAD_CLUSTER := 18.0
## Maßstabsbalken: so lang darf er werden (Pixel), die Länge in Metern ist die größte runde Zahl darunter
const SCALE_STEPS := [5.0, 10.0, 20.0, 25.0, 50.0, 100.0, 200.0, 250.0, 500.0, 1000.0]
const SCALE_MIN_PX := 40.0
const SCALE_MAX_PX := 100.0
## Rasterstadt: der Bürgersteigring eines Blocks; innen liegt das Grundstück (etwas heller)
const LOT_INSET := 7.0
## reveal(): so lange wächst das Feld von oben nach unten auf
const REVEAL_TIME := 0.7
## BESCHRIFTUNGEN NEBEN DEN MARKERN, NIE DARAUF (Polish 2026-10-05, zweiter Durchgang): Vorher standen sie mit festem
## Versatz an der Grundlinie – SQUAD lag im Ring der Hervorhebung, die Kennung eines Ziels an dessen Ring, EXTRACT auf
## dem gestrichelten Zonenrand. Jetzt hat jeder Marker eine Reichweite (so weit reicht seine Zeichnung um den
## Mittelpunkt), die Schrift beginnt LABEL_GAP dahinter, und unter vier Lagen (unten, oben, rechts, links) gewinnt die
## erste, die keinen Marker, kein Nummernschild und keine andere Beschriftung schneidet.
const LABEL_GAP := 3.0
const REACH_ENEMY := 5.0
const REACH_MARKER := 6.5
const REACH_SQUAD := 5.5
const REACH_TARGET := 8.0       # Ring 6,5 + halber Strich
const REACH_BADGE := 9.0        # Nummernschild 14 x 14 samt Strich
const REACH_HOVER := 12.0       # Ring beim Überfahren (11)
const REACH_HOVER_SMALL := 9.0  # kleiner Ring beim Überfahren eines Feinds oder Agenten (8) – sie stehen dicht
const REACH_LIT := 13.5         # weißer Ring der Hervorhebung (12) + Strich
## Größere Zonen: die Schrift steht unter dem Schild IN der Fläche (sie schneidet den Rand dort nicht)
const ZONE_RING_MAX := 34.0

## Grund durchscheinend: ein Hologramm, kein Bildschirm – der Holo-Kasten und das Büro schimmern leicht durch
const COL_GROUND := Color(0.022, 0.018, 0.062, 0.8)
const COL_FRAME := Color(0.659, 0.533, 0.988, 0.7)   # Rahmen des Felds: Flieder der Holo-Kästen (HoloStyle.COL_PANEL_LINE)
const COL_GRID := Color(0.25, 0.88, 1.0, 0.045)
const COL_BLOCK := Color(0.055, 0.05, 0.16)
const COL_BLOCK_EDGE := Color(0.25, 0.88, 1.0, 0.26)
const COL_LOT := Color(0.085, 0.08, 0.235)
const COL_LOT_EDGE := Color(0.25, 0.88, 1.0, 0.14)
const COL_ROAD := Color(0.05, 0.045, 0.13)     # etwas heller als der Boden: Straße liest sich als Weg, nicht als Loch
const COL_ROAD_EDGE := Color(0.25, 0.88, 1.0, 0.32)
const COL_HOUSE := Color(0.095, 0.09, 0.27)
const COL_HOUSE_EDGE := Color(0.25, 0.88, 1.0, 0.5)
const COL_OBJECT := Color(0.12, 0.11, 0.31)
const COL_OBJECT_EDGE := Color(0.25, 0.88, 1.0, 0.36)
const COL_BOUNDARY := Color(0.45, 0.3, 0.8, 0.85)
const COL_ZONE_IDLE := Color(0.85, 0.35, 1.0)   # Zone, die kein Ziel nennt (Regeln, Verstärkung): da, aber leise
const COL_SWEEP := Color(0.25, 0.88, 1.0)
const COL_LABEL := Color(0.92, 0.96, 1.0)
const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.92)
## Markerfarben (MissionData.MARKER_COLORS) – dieselben Töne wie die Teams im Editor
const MARKER_COLORS := {
	"red": Color(1.0, 0.28, 0.22),
	"cyan": Color(0.25, 0.88, 1.0),
	"yellow": Color(1.0, 0.82, 0.25),
	"green": Color(0.35, 1.0, 0.5),
	"white": Color(0.95, 0.97, 1.0),
}
const LEGEND := [
	["squad", "SQUAD"], ["target", "TARGET"], ["zone", "ZONE"], ["enemy", "HOSTILE"], ["marker", "MARKER"]]


## Das beschnittene Kartenfeld: Beim Hineinragen (Straßen über den Rahmen hinaus) läge die Stadt sonst über der Platte.
class Field extends Control:
	var map   # briefing_map.gd (ungetypt: die Felder der äußeren Klasse kennt der Prüfer hier nicht)

	func _init(p_map: Control) -> void:
		map = p_map
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		map._draw_field(self)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			map._hover_at((event as InputEventMouseMotion).position)
		elif event is InputEventMouseButton:
			var button := event as InputEventMouseButton
			if button.pressed and button.button_index == MOUSE_BUTTON_LEFT and map._click_at(button.position):
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			map._hover_at(Vector2(-1e6, -1e6))   # Maus raus: kein Ring bleibt stehen


var compact := false
## Marker und Zonen anklickbar (Ring + Zeigehand beim Überfahren, marker_clicked) – nur die große Karte
var clickable := false
## Kartenton beim Überfahren eines Markers (nur die große Karte)
var hover_sound := true
var _map: Dictionary = {}
var _field: Field
var _field_full := Vector2.ONE   # volle Feldgröße – während reveal() ist das Feld (der Ausschnitt) kürzer
var _reveal := 1.0               # 0..1 aufgebaut (1 = ganz da)
var _center := Vector2.ZERO
var _size_m := 240.0
var _scale := 1.0            # Pixel je Meter
var _origin := Vector2.ZERO  # Pixel des Kartenmittelpunkts im Feld
var _time := 0.0
var _redraw := 0.0
var _highlight: Array[String] = []
var _hover := -1             # Index in markers, -1 = keiner
var _hover_zone := ""        # Kennung der überfahrenen Zone (nur clickable, wenn kein Marker näher ist)
var _kinds := {}             # vorhandene Markerarten (Legende)
var _badges := {}  # Markerindex -> klickbare Mitte der Zielnummer
var _zone_labels: Array[Rect2] = []   # Schrift der Zonen ohne Ziel – die Marker-Beschriftungen weichen ihr aus


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_field = Field.new(self)
	_field.name = "Feld"
	add_child(_field)
	custom_minimum_size = Vector2(280.0, 240.0)
	resized.connect(_layout)


## map_info = summary.map. compact: Menüvorschau ohne Kopfzeile und Legende.
func setup(map_info: Dictionary, p_compact := false) -> void:
	_badges.clear()
	_map = map_info
	compact = p_compact
	custom_minimum_size = Vector2(160.0, 120.0) if compact else Vector2(280.0, 240.0)
	_center = map_info.get("center", Vector2.ZERO) if map_info.get("center") is Vector2 else Vector2.ZERO
	_size_m = maxf(float(map_info.get("size", 240.0)), 1.0)
	_kinds.clear()
	for marker: Dictionary in _markers():
		_kinds[str(marker.get("kind", ""))] = true
	if not (map_info.get("zones", []) as Array).is_empty():
		_kinds["zone"] = true
	_highlight.clear()
	_hover = -1
	_hover_zone = ""
	_layout()


## Ein Ding pulsieren lassen ("" = keins). Passt auf Marker mit diesem thing, auf Zonen dieser Kennung und auf
## Agenten mit dieser Hex-Kennung.
func highlight(thing_id: String) -> void:
	highlight_things([thing_id] if thing_id != "" else [])


## Mehrere Dinge zugleich (ein Ziel nennt Zone UND Figur)
func highlight_things(ids: Array) -> void:
	_highlight.clear()
	for id: Variant in ids:
		if str(id) != "" and not _highlight.has(str(id)):
			_highlight.append(str(id))
	if _field != null:
		_field.queue_redraw()


## Karte von oben nach unten materialisieren lassen (Holo-Aufbau, REVEAL_TIME). Nochmal aufrufen = von vorn.
func reveal() -> void:
	_reveal = 0.0
	_apply_reveal()


func _layout() -> void:
	if _field == null:
		return
	var rect := Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0) if compact \
		else Rect2(PAD, HEADER_H, size.x - PAD * 2.0, size.y - HEADER_H - LEGEND_H)
	_field.position = rect.position
	_field_full = rect.size.max(Vector2(1.0, 1.0))
	_scale = minf(_field_full.x, _field_full.y) / _size_m
	_origin = _field_full * 0.5
	_apply_reveal()


## Ausschnitt des Felds nach dem Aufbau: Das Feld beschneidet seine Zeichnung (clip_contents), gezeichnet wird immer
## die ganze Karte – ein kürzeres Feld zeigt also nur ihren oberen Teil, ohne dass sich Maßstab oder Lage ändern.
func _apply_reveal() -> void:
	if _field == null:
		return
	var k := _reveal * _reveal * (3.0 - 2.0 * _reveal)
	_field.size = Vector2(_field_full.x, maxf(_field_full.y * k, 1.0))
	queue_redraw()
	_field.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if _reveal < 1.0:
		_reveal = minf(_reveal + delta / REVEAL_TIME, 1.0)
		_apply_reveal()
	_redraw -= delta
	if _redraw > 0.0:
		return
	_redraw = 1.0 / REDRAW_HZ
	_field.queue_redraw()


func _px(p: Vector2) -> Vector2:
	return _origin + (p - _center) * _scale


func _world(px: Vector2) -> Vector2:
	return _center + (px - _origin) / maxf(_scale, 0.0001)


func _markers() -> Array:
	var list: Variant = _map.get("markers", [])
	return list if list is Array else []


func _hover_at(pos: Vector2) -> void:
	var markers := _markers()
	var dist := PackedFloat32Array()
	dist.resize(markers.size())
	var nearest := HOVER_RADIUS
	for i in markers.size():
		dist[i] = _px((markers[i] as Dictionary).get("pos", Vector2.ZERO)).distance_to(pos)
		nearest = minf(nearest, dist[i])
	# Nächste Mitte, bei Gleichstand (HOVER_TIE) Ziele zuerst
	var best := -1
	var best_rank := -1
	for i in markers.size():
		if dist[i] >= HOVER_RADIUS or dist[i] > nearest + HOVER_TIE:
			continue
		var rank := _pick_rank(markers[i] as Dictionary)
		if rank > best_rank or (rank == best_rank and dist[i] < dist[best]):
			best = i
			best_rank = rank
	# Versetzte Nummern treffen dieselbe Figur wie der ursprüngliche Kartenpunkt.
	for index: int in _badges:
		if Rect2(_badges[index] - Vector2(8,8), Vector2(16,16)).has_point(pos):
			best = index
			break
	# Zone treffen: nur ohne Marker unter der Maus, die kleinste, in deren Fläche (mindestens 8 px) der Zeiger steht
	var zone_hit := ""
	if clickable and not compact and best < 0:
		var smallest := INF
		for value: Variant in (_map.get("zones", []) as Array if _map.get("zones") is Array else []):
			if not (value is Dictionary):
				continue
			var zone: Dictionary = value
			var r := maxf(float(zone.get("radius", 6.0)) * _scale, 8.0)
			if _px(zone.get("pos", Vector2.ZERO)).distance_to(pos) <= r and r < smallest:
				smallest = r
				zone_hit = str(zone.get("id", ""))
	if clickable and not compact:
		_field.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if best >= 0 or zone_hit != "" \
			else Control.CURSOR_ARROW
	if zone_hit != _hover_zone:
		_hover_zone = zone_hit
		_field.queue_redraw()
	if best != _hover:
		_hover = best
		_field.queue_redraw()
		if best >= 0 and hover_sound and not compact:
			HoloSounds.play(HoloSounds.MAP_HIGHLIGHT)


## Vorrang bei Gleichstand: Ziel mit Nummer 2, Zielmarker 1, sonst 0
static func _pick_rank(marker: Dictionary) -> int:
	if int(marker.get("num", 0)) > 0:
		return 2
	return 1 if str(marker.get("kind", "")) == "target" else 0


## Klick ins Feld: Marker (oder Zone) unter dem Zeiger melden. true = getroffen (das Feld schluckt den Klick).
func _click_at(pos: Vector2) -> bool:
	if not clickable or compact:
		return false
	_hover_at(pos)
	var info := {}
	var markers := _markers()
	if _hover >= 0 and _hover < markers.size():
		var marker: Dictionary = markers[_hover]
		info = {"kind": str(marker.get("kind", "")), "thing": str(marker.get("thing", "")),
			"slot": int(marker.get("slot", -1)), "label": str(marker.get("label", "")), "id": str(marker.get("id", "")),
			"pos": marker.get("pos", Vector2.ZERO)}
	elif _hover_zone != "":
		for value: Variant in (_map.get("zones", []) as Array if _map.get("zones") is Array else []):
			if value is Dictionary and str((value as Dictionary).get("id", "")) == _hover_zone:
				var zone: Dictionary = value
				info = {"kind": "zone", "thing": _hover_zone, "slot": -1, "label": str(zone.get("label", "")), "id": "",
					"pos": zone.get("pos", Vector2.ZERO)}
				break
	if info.is_empty():
		return false
	marker_clicked.emit(info)
	return true


# ==============================================================================
#  PLATTE, KOPFZEILE, LEGENDE
# ==============================================================================

func _draw() -> void:
	# Rahmen um das GANZE Feld (auch während es sich aufbaut – der Projektor hat den Kasten schon gezogen)
	var frame := Rect2(_field.position - Vector2(1.5, 1.5), _field_full + Vector2(3.0, 3.0))
	if compact:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.015, 0.06, 0.55))
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), COL_FRAME, false, 1.0)
		return
	var font := get_theme_default_font()
	draw_rect(frame, COL_FRAME, false, 1.0)
	# Kopf: Name links (gesperrt wie die Überschriften der Holo-Seiten), Maßstab rechts
	draw_string(HoloStyle.font("tracked"), Vector2(PAD + 2.0, 19.0), "TACTICAL MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		HoloStyle.COL_CYAN)
	var meters := _scale_meters()
	var bar := meters * _scale
	var right := size.x - PAD - 4.0
	var label := "%d M" % int(meters)
	var label_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var x0 := right - label_w - 8.0 - bar
	var y := 15.0
	var ink := HoloStyle.COL_TEXT
	draw_line(Vector2(x0, y), Vector2(x0 + bar, y), ink, 2.0)
	draw_line(Vector2(x0, y - 4.0), Vector2(x0, y + 4.0), ink, 1.5)
	draw_line(Vector2(x0 + bar, y - 4.0), Vector2(x0 + bar, y + 4.0), ink, 1.5)
	draw_line(Vector2(x0 + bar * 0.5, y - 2.0), Vector2(x0 + bar * 0.5, y + 2.0), ink, 1.0)
	draw_string(font, Vector2(right - label_w, y + 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
	# Legende: nur, was auf dieser Karte vorkommt
	var lx := PAD + 2.0
	var ly := size.y - LEGEND_H * 0.5 + 1.0
	for entry: Array in LEGEND:
		var kind: String = entry[0]
		if not _kinds.has(kind):
			continue
		var text: String = entry[1]
		_legend_glyph(kind, Vector2(lx + 5.0, ly - 1.0))
		draw_string(font, Vector2(lx + 14.0, ly + 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, HoloStyle.COL_TEXT_DIM.lightened(0.3))
		lx += 14.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 14.0
		if lx > size.x - 40.0:
			break


func _legend_glyph(kind: String, at: Vector2) -> void:
	match kind:
		"squad":
			_diamond(self, at, 4.0, MARKER_COLORS["cyan"])
		"target":
			draw_arc(at, 4.5, 0.0, TAU, 16, MARKER_COLORS["red"], 1.5, true)
			draw_circle(at, 1.5, MARKER_COLORS["red"])
		"zone":
			draw_arc(at, 4.5, 0.0, TAU, 16, MARKER_COLORS["yellow"], 1.5, true)
		"enemy":
			_triangle(self, at, 4.0, MARKER_COLORS["red"])
		"marker":
			_diamond(self, at, 4.0, MARKER_COLORS["white"])


## Größte runde Meterzahl, deren Balken zwischen SCALE_MIN_PX und SCALE_MAX_PX lang ist
func _scale_meters() -> float:
	var best: float = SCALE_STEPS[0]
	for step: float in SCALE_STEPS:
		if step * _scale <= SCALE_MAX_PX:
			best = step
	if best * _scale < SCALE_MIN_PX:
		for step: float in SCALE_STEPS:
			if step * _scale >= SCALE_MIN_PX:
				return step
	return best


# ==============================================================================
#  KARTENFELD
# ==============================================================================

## Gezeichnet wird immer die volle Karte (_field_full); das Feld schneidet ab, was noch nicht aufgebaut ist
func _draw_field(c: CanvasItem) -> void:
	var field_size: Vector2 = _field_full
	c.draw_rect(Rect2(Vector2.ZERO, field_size), COL_GROUND)
	if not _map.is_empty():
		var font := get_theme_default_font()
		_draw_grid(c, field_size)
		if bool(_map.get("grid", false)):
			_draw_blocks(c, field_size)
		else:
			_draw_layout(c)
		_draw_objects(c)
		_draw_zones(c, font)
		_draw_markers(c, font, field_size)
		_draw_sweep(c, field_size)
		_draw_brackets(c, field_size, font)
	if _reveal < 1.0:
		# Abtastkante des Aufbaus: hell an der Unterkante des schon sichtbaren Teils, mit kurzem Schein darüber
		var edge := _field.size.y - 1.0
		for k in 4:
			c.draw_rect(Rect2(0.0, edge - 3.0 * float(k + 1), field_size.x, 3.0), Color(COL_SWEEP, 0.08 * float(4 - k) / 4.0))
		c.draw_line(Vector2(0.0, edge), Vector2(field_size.x, edge), Color(HoloStyle.COL_CYAN_PALE, 0.9), 1.5)


## Millimeterpapier: feine Linien in runden Abständen (etwa 40–80 Pixel), an Weltkoordinaten verankert
func _draw_grid(c: CanvasItem, field_size: Vector2) -> void:
	var step := _scale_meters()
	if step * _scale < 24.0:
		step *= 2.0
	var lo := _world(Vector2.ZERO)
	var hi := _world(field_size)
	var lines := PackedVector2Array()
	var x := floorf(lo.x / step) * step
	while x <= hi.x:
		var px := _px(Vector2(x, 0.0)).x
		lines.append(Vector2(px, 0.0))
		lines.append(Vector2(px, field_size.y))
		x += step
	var z := floorf(lo.y / step) * step
	while z <= hi.y:
		var py := _px(Vector2(0.0, z)).y
		lines.append(Vector2(0.0, py))
		lines.append(Vector2(field_size.x, py))
		z += step
	if not lines.is_empty():
		c.draw_multiline(lines, COL_GRID, 1.0)


## Rasterstadt: Blöcke alle spacing Meter (Bürgersteig + Grundstück), Straßen sind die Lücken dazwischen. Blockvorgaben
## der Mission (Wahrzeichen, Parks) bleiben außen vor – die Karte zeigt das Straßennetz, das ist es, was man plant.
func _draw_blocks(c: CanvasItem, field_size: Vector2) -> void:
	var spacing := maxf(float(_map.get("spacing", Config.BLOCK_SPACING)), 1.0)
	var extent := float(_map.get("extent", Config.FLOOR_SIZE * 0.5))
	var half := Config.SIDEWALK_SIZE * 0.5
	var limit := maxi(roundi((extent - spacing * 0.5) / spacing), 0)
	var lo := _world(Vector2.ZERO)
	var hi := _world(field_size)
	for gx in range(maxi(floori(lo.x / spacing) - 1, -limit), mini(ceili(hi.x / spacing) + 1, limit) + 1):
		for gz in range(maxi(floori(lo.y / spacing) - 1, -limit), mini(ceili(hi.y / spacing) + 1, limit) + 1):
			var mid := Vector2(gx, gz) * spacing
			var block := Rect2(_px(mid - Vector2(half, half)), Vector2(half, half) * 2.0 * _scale)
			c.draw_rect(block, COL_BLOCK)
			c.draw_rect(block, COL_BLOCK_EDGE, false, 1.0)
			var lot_half := half - LOT_INSET
			if lot_half * _scale > 3.0:
				var lot := Rect2(_px(mid - Vector2(lot_half, lot_half)), Vector2(lot_half, lot_half) * 2.0 * _scale)
				c.draw_rect(lot, COL_LOT)
				c.draw_rect(lot, COL_LOT_EDGE, false, 1.0)
	var edge := Rect2(_px(Vector2(-extent, -extent)), Vector2(extent, extent) * 2.0 * _scale)
	c.draw_rect(edge, COL_BOUNDARY, false, 1.5)


## Freie Karte: Straßen als Bänder mit leuchtender Kante (erst alle Kanten, dann alle Füllungen – so verschmelzen
## Kreuzungen, statt dass jede Straße die andere überdeckt), dann die Häuser als Grundrisse.
func _draw_layout(c: CanvasItem) -> void:
	var extent := float(_map.get("extent", 0.0))
	if extent > 0.0:
		var edge := Rect2(_px(Vector2(-extent, -extent)), Vector2(extent, extent) * 2.0 * _scale)
		c.draw_rect(edge, COL_BOUNDARY, false, 1.5)
	var roads: Array = _map.get("roads", []) if _map.get("roads") is Array else []
	var widths: Array = _map.get("road_widths", []) if _map.get("road_widths") is Array else []
	var lines: Array[PackedVector2Array] = []
	var px_widths: Array[float] = []
	for i in roads.size():
		if not (roads[i] is PackedVector2Array):
			continue
		var line := PackedVector2Array()
		for p: Vector2 in (roads[i] as PackedVector2Array):
			line.append(_px(p))
		if line.size() < 2:
			continue
		lines.append(line)
		px_widths.append(maxf(float(widths[i]) if i < widths.size() else 6.0, 1.0) * _scale)
	for pass_index in 2:
		for i in lines.size():
			var w: float = px_widths[i] + (2.0 if pass_index == 0 else 0.0)
			var color := COL_ROAD_EDGE if pass_index == 0 else COL_ROAD
			c.draw_polyline(lines[i], color, maxf(w, 1.0), true)
			# Gelenke: draw_polyline lässt an Knicken Lücken – runde Kappen schließen sie
			if w > 3.0:
				for p: Vector2 in lines[i]:
					c.draw_circle(p, w * 0.5, color)
	var houses: Array = _map.get("houses", []) if _map.get("houses") is Array else []
	for value: Variant in houses:
		if not (value is PackedVector2Array) or (value as PackedVector2Array).size() < 3:
			continue
		var poly := PackedVector2Array()
		for p: Vector2 in (value as PackedVector2Array):
			poly.append(_px(p))
		c.draw_colored_polygon(poly, COL_HOUSE)
		poly.append(poly[0])
		c.draw_polyline(poly, COL_HOUSE_EDGE, 1.0)


## Original-Objekte: gedrehte Grundflächen. Ein Ziel-Objekt bekommt seinen Rahmen in Rot (der Marker sitzt ohnehin darauf).
func _draw_objects(c: CanvasItem) -> void:
	var targets := {}
	for marker: Dictionary in _markers():
		if str(marker.get("kind", "")) == "target":
			targets[str(marker.get("thing", ""))] = true
	var objects: Array = _map.get("objects", []) if _map.get("objects") is Array else []
	for value: Variant in objects:
		if not (value is Dictionary):
			continue
		var obj: Dictionary = value
		var at: Vector2 = obj.get("pos", Vector2.ZERO)
		var foot: Vector2 = obj.get("size", Vector2(3.0, 3.0))
		var yaw := deg_to_rad(float(obj.get("yaw", 0.0)))
		var half := foot * 0.5
		var poly := PackedVector2Array()
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
			# rotation.y = yaw dreht (x, z) zu (x cos + z sin, -x sin + z cos) – in der Karte also um -yaw
			poly.append(_px(at + corner.rotated(-yaw)))
		var hot := targets.has(str(obj.get("id", "")))
		var scripted := bool(obj.get("scripted", false))
		c.draw_colored_polygon(poly, Color(COL_OBJECT, 0.5 if scripted else 1.0))
		poly.append(poly[0])
		c.draw_polyline(poly, Color(MARKER_COLORS["red"], 0.9) if hot else COL_OBJECT_EDGE, 1.5 if hot else 1.0)


func _draw_zones(c: CanvasItem, font: Font) -> void:
	_zone_labels.clear()
	var zones: Array = _map.get("zones", []) if _map.get("zones") is Array else []
	for value: Variant in zones:
		if not (value is Dictionary):
			continue
		var zone: Dictionary = value
		var at := _px(zone.get("pos", Vector2.ZERO))
		var r := maxf(float(zone.get("radius", 6.0)) * _scale, 4.0)
		var goal := int(zone.get("num", 0)) > 0
		var color: Color = MARKER_COLORS["yellow"] if goal else COL_ZONE_IDLE
		var lit := _highlight.has(str(zone.get("id", ""))) or (_hover_zone != "" and _hover_zone == str(zone.get("id", "")))
		c.draw_circle(at, r, Color(color, 0.13 if goal else 0.07))
		# gestrichelter Rand: 24 Bögen mit Lücken – ein Kreis aus Strichen liest sich als „Bereich“, nicht als Ding
		var dashes := 24
		for i in dashes:
			var a0 := TAU * float(i) / float(dashes) + _time * 0.15
			c.draw_arc(at, r, a0, a0 + TAU / float(dashes) * 0.6, 4, Color(color, 0.95 if goal else 0.6),
				2.0 if lit else 1.3, true)
		if not goal:
			var text := str(zone.get("label", "")).to_upper()
			var spot := _label_rect(font, text, 9, at, r + 1.0, "below")
			_label(c, font, spot.position + Vector2(0.0, font.get_ascent(9)), text, Color(color, 0.85), 9, false)
			_zone_labels.append(spot)


func _draw_markers(c: CanvasItem, font: Font, field_size: Vector2) -> void:
	var markers := _markers()
	var bounds := Rect2(Vector2.ZERO, field_size).grow(-10.0)
	# Trupp: dicht beieinander = eine Beschriftung SQUAD an ihrer Mitte
	var squad_pts: Array[Vector2] = []
	for marker: Dictionary in markers:
		if str(marker.get("kind", "")) == "squad":
			squad_pts.append(_px(marker.get("pos", Vector2.ZERO)))
	var squad_close := true
	var squad_mid := Vector2.ZERO
	for p: Vector2 in squad_pts:
		squad_mid += p
		for q: Vector2 in squad_pts:
			if p.distance_to(q) > SQUAD_CLUSTER:
				squad_close = false
	if not squad_pts.is_empty():
		squad_mid /= float(squad_pts.size())
	# Erst alle Umrisse sammeln (discs: [Mitte, Reichweite]) – die Schrift muss auch Markern ausweichen, die erst
	# später gezeichnet werden. Beschriftungen werden nur vorgemerkt und am Ende über allem gesetzt.
	var zone_rings := {}
	var zones: Array = _map.get("zones", []) if _map.get("zones") is Array else []
	for value: Variant in zones:
		if value is Dictionary:
			var zone: Dictionary = value
			zone_rings[str(zone.get("id", ""))] = maxf(float(zone.get("radius", 6.0)) * _scale, 4.0)
	var discs: Array = []
	var reach := {}           # Index -> Reichweite des Markers (für seine eigene Beschriftung)
	var squad_reach := 0.0    # Reichweite des ganzen Trupps um squad_mid
	for i in markers.size():
		var marker: Dictionary = markers[i]
		var at := _px(marker.get("pos", Vector2.ZERO))
		if not bounds.has_point(at):
			continue
		var kind := str(marker.get("kind", ""))
		var r := REACH_MARKER
		match kind:
			"enemy":
				r = REACH_ENEMY
			"squad":
				r = REACH_SQUAD
			"target":
				r = REACH_TARGET
			"zone":
				r = REACH_BADGE
		if _is_lit(marker):
			r = maxf(r, REACH_LIT)
		elif i == _hover and kind != "enemy" and kind != "squad":
			r = maxf(r, REACH_HOVER)
		elif i == _hover and clickable:
			r = maxf(r, REACH_HOVER_SMALL)
		discs.append([at, r])
		reach[i] = r
		if kind == "zone":
			# Die eigene Schrift einer kleinen Zone steht UNTER ihrem gestrichelten Rand statt darauf
			var ring := float(zone_rings.get(str(marker.get("thing", "")), 0.0))
			if ring > 0.0 and ring < ZONE_RING_MAX:
				reach[i] = maxf(r, ring + 1.5)
		elif kind == "squad":
			squad_reach = maxf(squad_reach, at.distance_to(squad_mid) + r)
	# Nummern erst nach den Markerpositionen vergeben. Bei eng stehenden Zielen
	# bleiben die Weltkoordinaten exakt, nur die Schildchen rücken auseinander.
	_badges.clear()
	for kind: String in ["zone", "target"]:
		for index: int in reach:
			var marker: Dictionary = markers[index]
			if marker.get("kind") != kind or int(marker.get("num", 0)) <= 0:
				continue
			var point := _px(marker.get("pos", Vector2.ZERO))
			var badge := _badge_position(point, kind == "zone", bounds, discs)
			_badges[index] = badge
			discs.append([badge, REACH_BADGE])
			if point.distance_to(badge) > 10:
				c.draw_line(point, badge, Color(0.75, 0.81, 1.0, 0.75), 1.0, true)
	var labels: Array = []   # [Rang, Anker, Reichweite, Text, Farbe, Lagen] – Rang 0 wird zuerst gesetzt
	# Erst Feinde (unten), dann Marker, Ziele, Trupp – das Wichtige liegt oben
	for pass_kind: String in ["enemy", "marker", "zone", "target", "squad"]:
		for i in markers.size():
			var marker: Dictionary = markers[i]
			var kind := str(marker.get("kind", ""))
			if kind != pass_kind:
				continue
			var at := _px(marker.get("pos", Vector2.ZERO))
			var color: Color = MARKER_COLORS.get(str(marker.get("color", "red")), MARKER_COLORS["red"])
			var lit := _is_lit(marker)
			if not bounds.has_point(at):
				if kind != "enemy":
					_edge_arrow(c, at, bounds, color)
				continue
			# Etage als Kürzel hinter dem Namen: " F3" im Obergeschoss, " B1" im Keller (Levels.short_label; from_public,
			# falls die Zahl noch die von der Platte ist)
			var level := Levels.from_public(int(marker.get("level", 0)))
			var label := str(marker.get("label", ""))
			if Levels.is_basement(level):
				label += " " + Levels.short_label(level)
			elif level > 0:
				label += " F%d" % level
			var r: float = reach.get(i, REACH_MARKER)
			match kind:
				"enemy":
					_triangle(c, at, 4.0, Color(color, 0.9))
					if lit or i == _hover:
						labels.append([4, at, r, label, color, ["above", "below", "right", "left"]])
				"marker":
					_diamond(c, at, 5.5, color)
					_diamond(c, at, 2.0, COL_GROUND)
					labels.append([3, at, r, label, color, ["above", "below", "right", "left"]])
				"zone":
					labels.append([2, at, r, label.to_upper(), color, ["below", "above", "right", "left"]])
				"target":
					# langsamer Ping: ein Ring läuft alle 2,4 s nach außen, je Ziel versetzt
					var ping := fmod(_time / 2.4 + float(i) * 0.37, 1.0)
					c.draw_arc(at, 6.0 + ping * 16.0, 0.0, TAU, 28, Color(color, (1.0 - ping) * 0.55), 1.2, true)
					c.draw_arc(at, 6.5, 0.0, TAU, 24, color, 2.0, true)
					c.draw_circle(at, 2.2, color)
					labels.append([1, at, r, label, color, ["below", "left", "above", "right"]])
				"squad":
					_diamond(c, at, 4.5, COL_SHADOW)
					_diamond(c, at, 3.5, color)
					if not squad_close or lit or i == _hover:
						labels.append([0, at, r, str(int(marker.get("slot", 0)) + 1), color,
							["above", "right", "left", "below"]])
			if lit:
				_pulse(c, at, color, field_size)
			elif i == _hover and kind != "enemy" and kind != "squad":
				c.draw_arc(at, 11.0, 0.0, TAU, 24, Color(color, 0.7), 1.0, true)
			elif i == _hover and clickable:
				# Feinde und Agenten stehen dicht: ein kleinerer Ring zeigt, wen der Klick trifft
				c.draw_arc(at, 8.0, 0.0, TAU, 20, Color(color.lightened(0.3), 0.85), 1.0, true)
	for index: int in _badges:
		var marker: Dictionary = markers[index]
		var ink: Color = MARKER_COLORS.get(str(marker.get("color", "red")), MARKER_COLORS["red"])
		_number_badge(c, font, _badges[index], int(marker.num), ink.lightened(0.18))
	if squad_close and not squad_pts.is_empty() and bounds.has_point(squad_mid):
		labels.append([0, squad_mid, maxf(squad_reach, REACH_SQUAD), "SQUAD", MARKER_COLORS["cyan"],
			["below", "above", "right", "left"]])
	# Setzen: wichtigste zuerst (Trupp, Ziele, Zonen …), jede weicht Umrissen und schon gesetzter Schrift aus
	labels.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var area := Rect2(Vector2.ZERO, field_size).grow(-3.0)
	var taken: Array[Rect2] = _zone_labels.duplicate()
	var ascent := font.get_ascent(10)
	for entry: Array in labels:
		var text := str(entry[3])
		var spot := _place_label(font, text, 10, entry[1], float(entry[2]), entry[5], discs, taken, area)
		if spot.size.x <= 0.0:
			continue
		taken.append(spot)
		_label(c, font, spot.position + Vector2(0.0, ascent), text, entry[4], 10, false)


## Beschriftung in vier Richtungen suchen und dabei Kartenrand und belegte Flächen freihalten.
static func _place_label(font: Font, text: String, font_size: int, at: Vector2, clear: float, sides: Array,
		discs: Array, taken: Array[Rect2], area: Rect2) -> Rect2:
	if text == "":
		return Rect2()
	for offset: float in [0.0, 10.0, 20.0, 30.0, 42.0]:
		for side: Variant in sides:
			var rect := _label_rect(font, text, font_size, at, clear + offset, str(side))
			var probe := rect.grow(2.0)
			if not area.encloses(probe):
				continue
			var blocked := false
			for disc: Array in discs:
				if _rect_hits_circle(probe, disc[0], float(disc[1])):
					blocked = true
					break
			if not blocked:
				for other: Rect2 in taken:
					if probe.intersects(other):
						blocked = true
						break
			if not blocked:
				return rect
	# Bei Platzmangel bleiben Nummer und anklickbarer Marker erhalten.
	return Rect2()


## Rechteck der Schrift (Oberkante = Oberlänge) an einer Seite eines Markers mit Reichweite clear
static func _label_rect(font: Font, text: String, font_size: int, at: Vector2, clear: float, side: String) -> Rect2:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var h := font.get_ascent(font_size) + font.get_descent(font_size)
	var d := clear + LABEL_GAP
	match side:
		"above":
			return Rect2(at.x - w * 0.5, at.y - d - h, w, h)
		"right":
			return Rect2(at.x + d, at.y - h * 0.5, w, h)
		"left":
			return Rect2(at.x - d - w, at.y - h * 0.5, w, h)
	return Rect2(at.x - w * 0.5, at.y + d, w, h)


static func _rect_hits_circle(rect: Rect2, center: Vector2, radius: float) -> bool:
	var near := Vector2(clampf(center.x, rect.position.x, rect.end.x), clampf(center.y, rect.position.y, rect.end.y))
	return near.distance_squared_to(center) < radius * radius


func _is_lit(marker: Dictionary) -> bool:
	if _highlight.is_empty():
		return false
	var thing := str(marker.get("thing", ""))
	if thing != "" and _highlight.has(thing):
		return true
	# Marker des Autors ohne Ding: über seine eigene Kennung (Scan-Karte im Briefing)
	var own := str(marker.get("id", ""))
	if own != "" and _highlight.has(own):
		return true
	return str(marker.get("kind", "")) == "squad" and _highlight.has(str(marker.get("label", "")))


## Hervorhebung: zwei Ringe laufen nach außen, Fadenkreuz über das ganze Feld
func _pulse(c: CanvasItem, at: Vector2, color: Color, field_size: Vector2) -> void:
	var hair := Color(color, 0.22)
	c.draw_line(Vector2(0.0, at.y), Vector2(field_size.x, at.y), hair, 1.0)
	c.draw_line(Vector2(at.x, 0.0), Vector2(at.x, field_size.y), hair, 1.0)
	for k in 2:
		var t := fmod(_time * 1.1 + float(k) * 0.5, 1.0)
		c.draw_arc(at, 9.0 + t * 18.0, 0.0, TAU, 32, Color(color.lightened(0.3), 1.0 - t), 2.0, true)
	c.draw_arc(at, 12.0, 0.0, TAU, 32, Color.WHITE, 1.0, true)


## Ding außerhalb des Ausschnitts: kleiner Pfeil am Rand in seine Richtung
func _edge_arrow(c: CanvasItem, at: Vector2, bounds: Rect2, color: Color) -> void:
	var mid := bounds.get_center()
	var dir := (at - mid).normalized()
	if dir == Vector2.ZERO:
		return
	var t := INF
	if absf(dir.x) > 0.0001:
		t = minf(t, (bounds.size.x * 0.5) / absf(dir.x))
	if absf(dir.y) > 0.0001:
		t = minf(t, (bounds.size.y * 0.5) / absf(dir.y))
	var tip := mid + dir * t
	var side := dir.orthogonal() * 4.5
	c.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 9.0 + side, tip - dir * 9.0 - side]), color)


## Abtastlinie: läuft alle vier Sekunden von oben nach unten, mit einer kurzen Spur darüber
func _draw_sweep(c: CanvasItem, field_size: Vector2) -> void:
	var y := fmod(_time * 0.25, 1.0) * (field_size.y + 40.0) - 20.0
	for k in 6:
		var h := 6.0
		c.draw_rect(Rect2(0.0, y - h * float(k + 1), field_size.x, h), Color(COL_SWEEP, 0.035 * float(6 - k) / 6.0))
	c.draw_line(Vector2(0.0, y), Vector2(field_size.x, y), Color(COL_SWEEP, 0.22), 1.0)


## Eckwinkel und Nordpfeil – der Rahmen eines Zielgeräts
func _draw_brackets(c: CanvasItem, field_size: Vector2, font: Font) -> void:
	var arm := 12.0
	var col := Color(Chrome.COL_CYAN, 0.75)
	var inset := 4.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var p := Vector2(inset + corner.x * (field_size.x - inset * 2.0), inset + corner.y * (field_size.y - inset * 2.0))
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		c.draw_line(p, p + Vector2(arm * sx, 0.0), col, 1.5)
		c.draw_line(p, p + Vector2(0.0, arm * sy), col, 1.5)
	var n := Vector2(field_size.x - 18.0, 20.0)
	c.draw_colored_polygon(PackedVector2Array([n + Vector2(0.0, -8.0), n + Vector2(4.5, 3.0), n + Vector2(-4.5, 3.0)]),
		Color(Chrome.COL_CYAN, 0.8))
	c.draw_string(font, n + Vector2(-4.0, 15.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Chrome.COL_CYAN, 0.8))
	if compact:
		var meters := _scale_meters()
		var bar := meters * _scale
		var y := field_size.y - 10.0
		var x0 := field_size.x - 12.0 - bar
		c.draw_line(Vector2(x0, y), Vector2(x0 + bar, y), Color(Chrome.COL_TEXT, 0.8), 1.5)
		c.draw_string(font, Vector2(x0, y - 4.0), "%d M" % int(meters), HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
			Color(Chrome.COL_TEXT, 0.8))


# ==============================================================================
#  ZEICHENHILFEN
# ==============================================================================

static func _diamond(c: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), color)


static func _triangle(c: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.95, r * 0.7), at + Vector2(-r * 0.95, r * 0.7)]),
		color)


## Kandidaten je Ring in fester Reihenfolge, damit die Ziffern beim Pulsieren ruhig bleiben.
func _badge_position(at: Vector2, zone: bool, area: Rect2, discs: Array) -> Vector2:
	var best := at
	var lowest := INF
	for distance: float in [0.0, 19.0, 28.0, 39.0, 51.0, 65.0]:
		if distance == 0.0 and not zone:
			continue
		for i in (1 if distance == 0.0 else 8):
			var p := (at + Vector2.RIGHT.rotated((i - 1) * TAU / 8.0) * distance).round()
			if not area.has_point(p):
				continue
			var box := Rect2(p - Vector2(9,9), Vector2(18,18))
			var cost := 0.0
			for other: Vector2 in _badges.values():
				if absf(other.x - p.x) < 18.0 and absf(other.y - p.y) < 18.0:
					cost += 100.0
			for disc: Array in discs:
				if distance == 0.0 and at.is_equal_approx(disc[0]):
					continue
				if _rect_hits_circle(box, disc[0], minf(float(disc[1]), REACH_BADGE)):
					cost += 1.0
			for label: Rect2 in _zone_labels:
				if label.intersects(box):
					cost += 1.0
			if cost == 0.0:
				return p
			if cost < lowest:
				best = p
				lowest = cost
	return best


## Nummer eines Ziels im kleinen Schild (0 = keins)
static func _number_badge(c: CanvasItem, font: Font, at: Vector2, num: int, color: Color) -> void:
	if num <= 0:
		return
	var rect := Rect2(at - Vector2(7.0, 7.0), Vector2(14.0, 14.0))
	c.draw_rect(rect, Color(0.02, 0.01, 0.05, 0.95))
	c.draw_rect(rect, color, false, 1.5)
	c.draw_string(font, Vector2(rect.position.x, rect.end.y - 3.0), str(num), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, color)


## Beschriftung mit dunklem Rand (liest sich auf Straße wie auf Haus), mittig über at
static func _label(c: CanvasItem, font: Font, at: Vector2, text: String, color: Color, font_size: int, centered: bool) -> void:
	if text == "":
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(width * 0.5 if centered else 0.0, 0.0)
	c.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, COL_SHADOW)
	c.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color.lerp(COL_LABEL, 0.25))
