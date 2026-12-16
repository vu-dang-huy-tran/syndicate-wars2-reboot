extends Control
## campaign_screen.gd – EINE KAMPAGNE ALS KETTE und die Liste der EINZELMISSIONEN (Nutzerwunsch 2026-10-05: „Ich spiele
## eine KAMPAGNE: EuroCorp oder die Church of the New Epoch, die Missionen darin sind LINEAR – ich muss die erste
## schaffen, um die zweite zu spielen“). Eine Seite auf der Holo-Bühne des Hauptmenüs (main_menu.gd), zwei Gesichter:
##   campaign != ""  die Kette von oben nach unten: ✓ DONE (Bestzeit; eine Wiederholung zahlt weniger), ▶ NEXT
##                   (hervorgehoben, in der Farbe der Fraktion), LOCKED (Schloss, Titel gedämpft, Akte „CLASSIFIED“).
##                   Gesperrtes lässt sich von hier NIE starten – der Knopf meldet nur, was zuerst zu gewinnen ist.
##   campaign == ""  SINGLE MISSIONS: alle Missionen ohne Kampagne, in jeder Reihenfolge spielbar, mit Fraktionsschild
##                   (der Autor legt im Editor fest, wen der Spieler spielt).
## Rechts die Akte des gewählten Eintrags (Bedrohung, Ziele, Lage, Kartenvorschau, Lohn), unten BACK und OPEN BRIEFING.
## Die Seite startet nichts selbst: open_mission(path) meldet die Wahl, das Menü öffnet das Briefing.
##
## Fortschritt und Sperren kommen aus Profiles (campaign_progress / is_unlocked / mission_stats) mit der Kette, die das
## Menü EINMAL über Profiles.campaign_missions gelistet hat – dieselbe Reihenfolge, nach der Profiles.next_mission am
## Missionsende NEXT MISSION ▶ wählt. Ein Eintrag, der beim Wählen den Fokus bekommt, spielt map_highlight (wie die
## Karte des Originals), die Wahl map_lock.
##
## Dazu die BAUSTEINE, die alle Menüseiten teilen (Rahmen der Seite, Kopfkasten, Nutzerkasten, Abschnittsüberschrift,
## Guthaben- und Datumsschreibweise, Bedrohungsbalken, Schloss, Fortschrittsfelder) als statische Funktionen und innere
## Klassen – main_menu.gd und profile_select.gd benutzen sie. Hier und nicht im Menü: Das Menü lädt diese Seite, eine
## Seite, die das Menü lädt, gäbe einen Ring.
##
## ÖFFENTLICH
##   signal back                                      ◀ BACK (Esc behandelt das Menü)
##   signal open_mission(path: String)                eine freie Mission gewählt (Klick, Enter, OPEN BRIEFING)
##   func setup(campaign: String, missions: Array, summaries: Dictionary, stage: Control, focus_path := "") -> void
##        missions = Profiles.campaign_missions(campaign) bzw. Profiles.single_missions(); summaries = Pfad ->
##        BriefingData.summary; focus_path = dieser Eintrag hat beim Öffnen den Fokus (sonst NEXT bzw. der erste)
##   func focus_default() -> void                     Fokus setzen (erst im Baum möglich – das Menü ruft es nach show_page)
##   func flash(text: String, color := HoloStyle.COL_RED) -> void   kurze Meldung in der Fußzeile

signal back
signal open_mission(path: String)

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloList = preload("res://scripts/ui/holo/holo_list.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const BriefingMap = preload("res://scripts/ui/briefing_map.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Shop = preload("res://scripts/data/shop.gd")

## Seitenrand: oben Platz für Uhr und Datum der Bühne (holo_stage, oben links)
const MARGIN_X := 24
const MARGIN_TOP := 44
const MARGIN_BOTTOM := 18
const GAP := 12
const ROW_H := 50.0
## Liste : Akte – die Akte bekommt etwas mehr (Ziele, Lage, Karte), in der Liste stehen nur Zeilen
const LIST_RATIO := 0.82
## Höchstens so viele Zeilen für die Ziele in der Akte – bei mehr Zielen zählt die Zeile „+N MORE IN THE BRIEFING“ mit
## (Menü-Prüfung 2026-11-16: mit fünf Zielen schob die Zusatzzeile BACK / OPEN BRIEFING unten aus dem Bild)
const DETAIL_GOALS := 4
## Kartenvorschau der Akte: so niedrig darf sie werden, bevor die Seite über die Fußzeile wüchse (BriefingMap setzt für
## die Vorschau 120 – das reichte mit vier Zielen und drei Zeilen Lage bei 1152 x 648 schon nicht mehr ganz)
const MAP_MIN_H := 84.0
## Lage in der Akte: gut drei Zeilen – der Rest steht im Briefing. Knapp gehalten, weil die Akte bei 1152 x 648 mit
## vier Zielen und Karte gerade so passt
const DETAIL_TEXT_CHARS := 200
## Fließtext tippt schneller als Überschriften: bei jedem Fokuswechsel neu – mit 60 Zeichen je Sekunde stünde ein Absatz
## erst nach vier Sekunden
const BODY_RATE := 220.0
const FLASH_TIME := 2.6
## Bedrohungsstufe 0..4 (MINIMAL … EXTREME) – dieselben Farben wie das Briefing
const THREAT_COLORS := [Color(0.45, 0.47, 0.62), Color(0.35, 1.0, 0.5), Color(1.0, 0.82, 0.25), Color(1.0, 0.52, 0.2),
	Color(1.0, 0.24, 0.2)]

const STATE_DONE := "done"
const STATE_NEXT := "next"
const STATE_OPEN := "open"
const STATE_LOCKED := "locked"

const MONTHS := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]


# ==============================================================================
#  BAUSTEINE (auch für main_menu.gd und profile_select.gd)
# ==============================================================================

## Waagerechte Linie (Abschnitte, Trenner) – dünn, Flieder, wie die Ränder der Holo-Kästen
class Rule extends Control:
	var color := Color(HoloStyle.COL_PANEL_LINE, 0.45)

	func _init(p_color := Color(HoloStyle.COL_PANEL_LINE, 0.45)) -> void:
		color = p_color
		custom_minimum_size = Vector2(0.0, 1.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_line(Vector2(0.0, 0.5), Vector2(size.x, 0.5), color, 1.0)


## Bedrohung als vier schräge Felder; die ersten level leuchten in der Farbe der Stufe
class ThreatBar extends Control:
	var level := 0
	var color := Color.WHITE

	func _init(min_size := Vector2(100.0, 12.0)) -> void:
		custom_minimum_size = min_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_level(p_level: int, p_color: Color) -> void:
		level = p_level
		color = p_color
		queue_redraw()

	func _draw() -> void:
		var gap := 3.0
		var slant := size.y * 0.5
		var w := (size.x - gap * 3.0 - slant) / 4.0
		for i in 4:
			var x := i * (w + gap)
			var quad := PackedVector2Array([Vector2(x + slant, 0.0), Vector2(x + slant + w, 0.0), Vector2(x + w, size.y),
				Vector2(x, size.y)])
			if i < level:
				draw_colored_polygon(quad, color)
			else:
				draw_colored_polygon(quad, Color(HoloStyle.COL_PANEL_FILL, 0.35))
				quad.append(quad[0])
				draw_polyline(quad, Color(HoloStyle.COL_PANEL_LINE, 0.4), 1.0)


## Kleines Vorhängeschloss aus Linien (gesperrte Kampagnenmission) – ein Emoji fehlte in der Schrift des Spiels
class LockIcon extends Control:
	var color := HoloStyle.COL_TEXT_DIM

	func _init(p_color := HoloStyle.COL_TEXT_DIM) -> void:
		color = p_color
		custom_minimum_size = Vector2(12.0, 14.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var body := Rect2(Vector2(1.0, size.y * 0.45), Vector2(size.x - 2.0, size.y * 0.55 - 1.0))
		draw_arc(Vector2(size.x * 0.5, body.position.y), size.x * 0.3, PI, TAU, 10, color, 1.5)
		draw_rect(body, Color(color, 0.35))
		draw_rect(body, color, false, 1.0)
		draw_line(body.get_center() - Vector2(0.0, 1.5), body.get_center() + Vector2(0.0, 2.0), color, 1.5)


## Fortschritt einer Kampagne als Reihe kleiner Felder: gewonnen = Fraktionsfarbe, offen = leer
class PipBar extends Control:
	var done := 0
	var total := 0
	var color := HoloStyle.COL_CYAN

	func _init(p_done: int, p_total: int, p_color: Color) -> void:
		done = p_done
		total = p_total
		color = p_color
		custom_minimum_size = Vector2(0.0, 10.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if total <= 0:
			draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), Color(HoloStyle.COL_PANEL_LINE, 0.35), false, 1.0)
			return
		var gap := 4.0
		var w := maxf((size.x - gap * float(total - 1)) / float(total), 2.0)
		for i in total:
			var r := Rect2(Vector2(i * (w + gap), 0.0), Vector2(w, size.y))
			if i < done:
				draw_rect(r, Color(color, 0.85))
			else:
				draw_rect(r, Color(HoloStyle.COL_PANEL_FILL, 0.3))
				draw_rect(r.grow(-0.5), Color(color, 0.45), false, 1.0)


## Fortschritt einer Kette als Knoten auf einer Spur (Bilanz unter der Missionsliste): gewonnen = gefüllte Raute mit
## Haken in der Fraktionsfarbe, NEXT = Raute mit Kern und Schein, gesperrt = matte Raute, offen (Einzelmissionen) =
## Cyanrand. Der gewählte Listeneintrag trägt einen hellen Rahmen – Liste und Spur zeigen auf dieselbe Mission.
class ChainStrip extends Control:
	const R := 8.0
	const NODE_Y := 12.0
	var states: Array = []
	var color := HoloStyle.COL_CYAN
	var linked := true          # Kampagne: die Reihenfolge zählt (durchgezogene Spur); Einzelmissionen: lose Knoten
	var focus := -1:
		set(value):
			focus = value
			queue_redraw()

	func _init(p_states: Array, p_color: Color, p_linked: bool) -> void:
		states = p_states
		color = p_color
		linked = p_linked
		custom_minimum_size = Vector2(0.0, 40.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func node_x(i: int) -> float:
		var n := states.size()
		var left := R + 8.0
		if n <= 1:
			return size.x * 0.5
		return left + (size.x - left * 2.0) * float(i) / float(n - 1)

	func _draw() -> void:
		var n := states.size()
		if n == 0:
			return
		var dim := Color(HoloStyle.COL_PANEL_LINE, 0.4)
		for i in n - 1:
			var a := Vector2(node_x(i) + R + 3.0, NODE_Y)
			var b := Vector2(node_x(i + 1) - R - 3.0, NODE_Y)
			if b.x <= a.x:
				continue
			var done := str(states[i]) == STATE_DONE
			if linked and done and str(states[i + 1]) in [STATE_DONE, STATE_NEXT]:
				draw_line(a, b, Color(color, 0.8), 2.0)
			elif linked:
				draw_dashed_line(a, b, dim, 1.0, 4.0)
		var font := HoloStyle.font("tracked")
		var step := (node_x(1) - node_x(0)) if n > 1 else 999.0
		for i in n:
			var c := Vector2(node_x(i), NODE_Y)
			var state := str(states[i])
			var diamond := PackedVector2Array([c + Vector2(0, -R), c + Vector2(R, 0), c + Vector2(0, R), c + Vector2(-R, 0)])
			var ring := PackedVector2Array(diamond)
			ring.append(diamond[0])
			match state:
				STATE_DONE:
					draw_colored_polygon(diamond, Color(color, 0.9))
					draw_polyline(PackedVector2Array([c + Vector2(-3.5, 0.0), c + Vector2(-1.0, 2.5), c + Vector2(3.5, -3.0)]),
						Color(0.04, 0.02, 0.12), 1.8)
				STATE_NEXT:
					var glow := PackedVector2Array()
					for p: Vector2 in ring:
						glow.append(c + (p - c) * 1.55)
					draw_polyline(glow, Color(color, 0.35), 1.0)
					draw_colored_polygon(diamond, Color(color, 0.22))
					draw_polyline(ring, color, 1.5)
					var core := PackedVector2Array()
					for p: Vector2 in diamond:
						core.append(c + (p - c) * 0.4)
					draw_colored_polygon(core, color)
				STATE_LOCKED:
					draw_colored_polygon(diamond, Color(HoloStyle.COL_PANEL_FILL, 0.3))
					draw_polyline(ring, Color(HoloStyle.COL_TEXT_DIM, 0.6), 1.0)
				_:
					draw_colored_polygon(diamond, Color(HoloStyle.COL_PANEL_FILL, 0.3))
					draw_polyline(ring, Color(HoloStyle.COL_CYAN, 0.8), 1.2)
			if i == focus:
				var mark := PackedVector2Array()
				for p: Vector2 in ring:
					mark.append(c + (p - c) * 1.9)
				draw_polyline(mark, Color(HoloStyle.COL_WHITE, 0.75), 1.0)
			# Nummern nur, wo sie sich nicht drängen (viele Missionen: erste, letzte, gewählte)
			if step >= 26.0 or i == 0 or i == n - 1 or i == focus:
				var label_color := HoloStyle.COL_TEXT_DIM
				if state == STATE_DONE:
					label_color = color
				elif state == STATE_NEXT or i == focus:
					label_color = HoloStyle.COL_WHITE
				draw_string(font, Vector2(c.x - 20.0, NODE_Y + R + 15.0), "%02d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER,
					40.0, 10, label_color)


## Holo-Schrift in einem Zug (die meisten Beschriftungen der Menüseiten)
static func make_label(text: String, font_size: int, color: Color, kind := "body") -> HoloLabel:
	return HoloLabel.new(text, font_size, color, kind)


## Fließtext: umbrechend und schneller getippt (BODY_RATE)
static func body_label(text: String, font_size := 13, color := HoloStyle.COL_TEXT) -> HoloLabel:
	var label := HoloLabel.new(text, font_size, color, "body")
	label.autowrap = true
	label.chars_per_second = BODY_RATE
	return label


## Eine Zeile, die zu lang sein kann (Titel, Untertitel): gekürzt mit „…“
static func clip_label(text: String, font_size: int, color: Color, kind := "body") -> HoloLabel:
	var label := HoloLabel.new(text, font_size, color, kind)
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## Text neu setzen: im Baum tippt er neu ein (der Projektor schreibt), vorher steht er nur bereit und tippt, sobald sein
## Kasten aufgebaut ist. Gleicher Text bleibt stehen – kein Flackern beim Zurückwandern über denselben Eintrag.
static func retext(label: HoloLabel, text: String) -> void:
	if label == null or label.text == text:
		return
	label.set_text(text, label.is_inside_tree())


## Rahmen jeder Menüseite: Rand (oben Platz für die Uhr der Bühne) und eine senkrechte Spalte darin
static func page_frame(page: Control) -> VBoxContainer:
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", MARGIN_X)
	margin.add_theme_constant_override("margin_right", MARGIN_X)
	margin.add_theme_constant_override("margin_top", MARGIN_TOP)
	margin.add_theme_constant_override("margin_bottom", MARGIN_BOTTOM)
	page.add_child(margin)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", GAP)
	margin.add_child(column)
	return column


## Kopfkasten einer Seite: kleine Zeile oben (Cyan, gesperrt), großer Titel, optional eine dritte Zeile
static func header_box(kicker: String, title: String, title_color := HoloStyle.COL_WHITE, line := "",
		accent: Variant = false) -> HoloBox:
	var box := HoloBox.new(16.0, 8.0)
	box.chamfer = true
	box.accent = accent
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(column)
	column.add_child(make_label(kicker, 11, HoloStyle.COL_CYAN, "tracked"))
	column.add_child(clip_label(title, 24, title_color, "title"))
	if line != "":
		column.add_child(clip_label(line, 12, HoloStyle.COL_TEXT_DIM))
	return box


## Nutzerkasten oben rechts: Name und Guthaben (gold); mit on_switch dazu ein kleiner SWITCH USER (nur Maus – die
## Tastatur bleibt in der Liste der Seite)
static func user_box(profile: Dictionary, on_switch := Callable()) -> HoloBox:
	var box := HoloBox.new(14.0, 7.0)
	box.big = 0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(who)
	who.add_child(make_label("USER", 10, HoloStyle.COL_CYAN, "tracked"))
	who.add_child(make_label(str(profile.get("display", "—")), 16, HoloStyle.COL_WHITE, "title"))
	var cash := VBoxContainer.new()
	cash.add_theme_constant_override("separation", 0)
	cash.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(cash)
	cash.add_child(make_label("CREDITS", 10, HoloStyle.COL_CYAN, "tracked"))
	cash.add_child(make_label(credits_text(int(profile.get("credits", 0))), 16, HoloStyle.COL_GOLD, "bold"))
	if on_switch.is_valid():
		var button := HoloButton.new("SWITCH USER", 11)
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(on_switch)
		row.add_child(button)
	return box


## Abschnittsüberschrift: gesperrte Zeile und eine Linie bis zum Rand
static func section(text: String, color := HoloStyle.COL_LILAC) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(make_label(text, 11, color, "tracked"))
	row.add_child(Rule.new(Color(color, 0.35)))
	return row


## Kennzahl: kleine gesperrte Beschriftung, darunter der Wert – Bilanz der Kette, Dienstakte des Nutzers im Hauptmenü
static func stat_cell(caption: String, value: String, color := HoloStyle.COL_WHITE) -> VBoxContainer:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(make_label(caption, 9, HoloStyle.COL_TEXT_DIM, "tracked"))
	cell.add_child(make_label(value, 15, color, "bold"))
	return cell


## Unsichtbarer Füller, der in einer Box den Rest einnimmt
static func spacer(vertical := true) -> Control:
	var fill := Control.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return fill


## GANZE ZEILEN statt halber: Höhe für eine rollende Liste (HoloList), deren unterer Rand nie mitten durch eine Zeile
## schneidet – die größte Unterkante eines Eintrags (bei einem Raster: einer Feldreihe), die in avail passt, plus der
## Innenrand der Liste. Passt alles, kommt avail zurück (dann gibt es nichts zu schneiden). Auf Bildern sahen halb
## abgeschnittene Zeilen wie ein Fehler aus; der Rest steht nach dem Rollen ebenso ganz da (gleiche Zeilenhöhen).
## Aufrufer: Liste ohne EXPAND, Füller dahinter, und dies bei jeder Größenänderung neu (fit_list erledigt beides).
static func snap_list_height(list: HoloList, avail: float) -> float:
	return snap_scroll_height(list.items if list != null else null, avail)


## Dasselbe für jede Rollfläche: items = die Spalte im Innenrand (MarginContainer) eines ScrollContainers. max_gap: mehr
## Luft als das lohnt nicht (ein langer Textblock, der nicht ganz passt, ließe sonst den halben Kasten leer) – dann
## bleibt die volle Höhe und der Block wird wie gewohnt vom Rand geschnitten.
static func snap_scroll_height(items: Control, avail: float, max_gap := INF) -> float:
	if items == null or avail <= 0.0:
		return maxf(avail, 0.0)
	var pad := items.get_parent() as Control
	var top := items.position.y
	var bottom_pad := float(pad.get_theme_constant("margin_bottom")) if pad is MarginContainer else 0.0
	if top + items.size.y + bottom_pad <= avail:
		return avail
	var best := 0.0
	for child: Node in items.get_children():
		var c := child as Control
		if c == null or not c.visible:
			continue
		var edges: Array[float] = []
		if c is GridContainer:
			for cell: Node in c.get_children():
				if cell is Control and (cell as Control).visible:
					edges.append(c.position.y + (cell as Control).position.y + (cell as Control).size.y)
		elif c.size.y > 1.0:
			edges.append(c.position.y + c.size.y)
		for edge: float in edges:
			var h := top + edge + bottom_pad
			if h <= avail + 0.5 and h > best:
				best = h
	if best <= 0.0 or avail - best > max_gap:
		return avail
	return best


## Liste in einer Spalte auf ganze Zeilen kürzen (snap_list_height): Die Liste dehnt sich nicht mehr selbst, ein Füller
## direkt hinter ihr nimmt den Rest; bei jeder Größenänderung der Spalte und jedem Neuordnen der Einträge neu gemessen
## (aufgeschoben – erst nach dem Sortieren stehen die Zeilen an ihrem Platz).
static func fit_list(list: HoloList, column: Control) -> void:
	fit_scroll(list, list.items, column)


## Dasselbe für jede Rollfläche (scroll) mit ihrer Spalte (items) in einer senkrechten Spalte (column) – das Briefing
## kürzt so seine Reiterseiten
static func fit_scroll(scroll: Control, items: Container, column: Control, max_gap := INF) -> void:
	scroll.size_flags_vertical = Control.SIZE_FILL
	var rest := spacer()
	rest.name = "ScrollRest"
	column.add_child(rest)
	column.move_child(rest, scroll.get_index() + 1)
	var refit := func() -> void:
		if not is_instance_valid(scroll) or not is_instance_valid(column) or not scroll.is_inside_tree():
			return
		# Platz bis zum Ende der Spalte, abzüglich dessen, was hinter dem Füller noch steht (z. B. ein Kasten darunter)
		var sep := float(column.get_theme_constant("separation")) if column is BoxContainer else 0.0
		var below := sep   # Abstand Rollfläche | Füller
		for i in range(rest.get_index() + 1, column.get_child_count()):
			var after := column.get_child(i) as Control
			if after != null and after.visible:
				below += after.get_combined_minimum_size().y + sep
		var avail := column.size.y - scroll.position.y - below
		var fit := snap_scroll_height(items, avail, max_gap)
		if absf(fit - scroll.custom_minimum_size.y) > 0.5:
			scroll.custom_minimum_size = Vector2(0.0, fit)
	var later := func() -> void: refit.call_deferred()
	# Fenster kleiner (Vollbild umgeschaltet): erst loslassen, dann neu messen – die alte Mindesthöhe hielte die Spalte
	# sonst größer als ihren Platz, und sie meldete nie ein resized
	var relax := func() -> void:
		if is_instance_valid(scroll):
			scroll.custom_minimum_size = Vector2.ZERO
			refit.call_deferred()
	column.resized.connect(later)
	items.sort_children.connect(later)
	var hook := func() -> void:
		var viewport := scroll.get_viewport()
		if viewport != null and not viewport.size_changed.is_connected(relax):
			viewport.size_changed.connect(relax)
	scroll.tree_entered.connect(hook)
	if scroll.is_inside_tree():
		hook.call()
	scroll.tree_exiting.connect(func() -> void:
		var viewport := scroll.get_viewport()
		if viewport != null and viewport.size_changed.is_connected(relax):
			viewport.size_changed.disconnect(relax))


## WEICHER RAND UNTEN statt Kürzen (Polish 2026-10-05, zweiter Durchgang): fit_scroll schnitt die Rollfläche an der
## Unterkante des letzten GANZEN Kastens ab – darunter blieb ein leerer Streifen, hinter dem ein ganzes Ziel (Briefing
## OVERVIEW) oder die ganze Waffenkammer (EQUIP) verschwand. Jetzt behält jede Rollfläche ihre volle Höhe, und solange
## darunter noch etwas kommt, läuft der Inhalt am unteren Rand weich aus: angeschnitten heißt sichtbar „es geht weiter“.
## Das Holo-Kit bringt dafür HoloStyle.add_scroll_fade(scroll) mit; fehlt es (oder erwartet es mehr Angaben), zeichnet
## ScrollFade denselben Verlauf – die Seiten laufen so mit jeder Fassung von holo_style.gd.
static func scroll_fade(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	if _style_takes("add_scroll_fade", 1):
		var style: Script = HoloStyle
		style.call("add_scroll_fade", scroll)
		return
	if scroll.has_meta("scroll_fade"):
		return
	scroll.set_meta("scroll_fade", true)
	# INTERN anhängen: ein ScrollContainer ordnet nur seine normalen Kinder an – ein normales hielte er für den Inhalt
	scroll.add_child(ScrollFade.new(scroll), false, Node.INTERNAL_MODE_BACK)


static var _style_checked := {}


## Hat holo_style.gd diese statische Funktion, und reicht ihr so viele Angaben? Geprüft über die Methodenliste des
## Skripts (ein direkter Aufruf einer fehlenden Funktion wäre schon beim Laden ein Fehler); einmal je Name.
static func _style_takes(method: String, given: int) -> bool:
	if not _style_checked.has(method):
		var ok := false
		var style: Script = HoloStyle
		for info: Dictionary in style.get_script_method_list():
			if str(info.get("name", "")) == method:
				var args: Array = info.get("args", [])
				var defaults: Array = info.get("default_args", [])
				ok = args.size() - defaults.size() <= given and given <= args.size()
				break
		_style_checked[method] = ok
	return bool(_style_checked[method])


## Verlauf über dem unteren Rand einer Rollfläche (Ersatz für HoloStyle.add_scroll_fade): transparent → Violett der
## Holo-Kästen, links bis zur Rollleiste (die bleibt unverdeckt). Stärke = wie viel Inhalt noch unter dem Rand liegt –
## ganz hinuntergerollt (oder passt alles) ist er weg, er schiebt sich also nie über die letzte Zeile. Klicks gehen durch.
class ScrollFade extends Control:
	const FADE_H := 30.0
	## Etwas dunkler als die Füllung der Kästen (gemessen ≈ 0,18–0,24 / 0,08–0,11 / 0,40–0,52): der Rand liest sich als
	## weicher Schatten, in den der Inhalt hineinläuft
	const COL_FADE := Color(0.13, 0.055, 0.32)
	const MAX_ALPHA := 0.88

	var _scroll: ScrollContainer
	var _bar: VScrollBar
	var _k := -1.0

	func _init(scroll: ScrollContainer) -> void:
		_scroll = scroll
		_bar = scroll.get_v_scroll_bar()
		name = "ScrollFade"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		offset_top = -FADE_H
		offset_bottom = 0.0
		_bar.changed.connect(_refresh)
		_bar.value_changed.connect(func(_v: float) -> void: _refresh())
		_bar.visibility_changed.connect(_refresh)
		scroll.resized.connect(_refresh)

	func _ready() -> void:
		_refresh()

	func _refresh() -> void:
		var below := _bar.max_value - _bar.page - _bar.value
		var k := clampf(below / FADE_H, 0.0, 1.0) if _bar.visible else 0.0
		var right := -(_bar.size.x + 2.0) if _bar.visible else 0.0
		if absf(offset_right - right) > 0.5:
			offset_right = right
		if absf(k - _k) > 0.01:
			_k = k
			visible = k > 0.0
			queue_redraw()

	func _draw() -> void:
		if _k <= 0.0:
			return
		# Zwei Bänder statt einem: oben flach anlaufen, unten dichter – ein einzelner linearer Verlauf zeigt eine Kante
		var mid := size.y * 0.45
		var c0 := Color(COL_FADE, 0.0)
		var c1 := Color(COL_FADE, MAX_ALPHA * _k * 0.3)
		var c2 := Color(COL_FADE, MAX_ALPHA * _k)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, mid), Vector2(0.0, mid)]),
			PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0.0, mid), Vector2(size.x, mid), size, Vector2(0.0, size.y)]),
			PackedColorArray([c1, c1, c2, c2]))


## "12,500 CR" – Tausender mit Komma (englische Oberfläche). DIE Schreibweise aller Menüseiten (Hauptmenü, Kampagne,
## Briefing, ARMOURY, CYBER LAB, Nutzerwahl) – Beträge nie mehr mit "%d CR" setzen; negative mit ASCII-Minus ("-1,500 CR")
static func credits_text(credits: int) -> String:
	var digits := str(absi(credits))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if credits < 0 else "") + digits + out + " CR"


static func threat_color(level: int) -> Color:
	return THREAT_COLORS[clampi(level, 0, THREAT_COLORS.size() - 1)]


## Summe aller Ausbaustufen der Agenten eines Profils (slot -1) bzw. eines Agenten (0..3) – Anzeige „x / y“
static func mod_total(profile: Dictionary, slot := -1) -> int:
	var total := 0
	for i in Profiles.SLOTS:
		if slot >= 0 and i != slot:
			continue
		for part: String in Shop.PARTS:
			total += Profiles.mod_level(profile, i, part)
	return total


## Höchste Summe dazu (alle Teile auf der letzten Stufe)
static func mod_max(slot := -1) -> int:
	return (1 if slot >= 0 else Profiles.SLOTS) * Shop.PARTS.size() * Shop.MOD_MAX


## Wann zuletzt: "TODAY 14:32", "YESTERDAY", "3 DAYS AGO", sonst "05 OCT 2026" – nach dem Kalendertag in Ortszeit
static func when_text(unix: int) -> String:
	if unix <= 0:
		return "NEVER"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var day := floori(float(unix + bias) / 86400.0)
	var today := floori((Time.get_unix_time_from_system() + float(bias)) / 86400.0)
	var stamp := Time.get_datetime_dict_from_unix_time(unix + bias)
	match today - day:
		0:
			return "TODAY %02d:%02d" % [int(stamp["hour"]), int(stamp["minute"])]
		1:
			return "YESTERDAY"
	if today - day > 1 and today - day < 7:
		return "%d DAYS AGO" % (today - day)
	return "%02d %s %d" % [int(stamp["day"]), MONTHS[clampi(int(stamp["month"]) - 1, 0, 11)], int(stamp["year"])]


# ==============================================================================
#  ZUSTAND
# ==============================================================================

var campaign := ""
var _stage: HoloStage = null
var _profile: Dictionary = {}
var _faction := PlayerFaction.DEFAULT
var _color := HoloStyle.COL_CYAN
var _rows: Array[Dictionary] = []   # {path, key, title, summary, state, stats}
var _buttons: Array[HoloButton] = []
var _progress: Dictionary = {}
var _focus_index := 0
var _shown := -2                    # gezeigte Akte (-1 = leere Liste, -2 = noch keine)
var _done := false
var _flash_left := 0.0

# Akte (rechts)
var _d_kicker: HoloLabel
var _d_title: HoloLabel
var _d_meta: HoloLabel
var _d_threat: HBoxContainer
var _d_bar: ThreatBar
var _d_word: HoloLabel
var _d_reason: HoloLabel
var _d_goals_head: Control
var _d_goals: VBoxContainer
var _d_text_head: Control
var _d_text: HoloLabel
var _d_map: BriefingMap
var _d_spacer: Control
var _d_pay: HoloLabel
var _d_status: HoloLabel
var _open_button: HoloButton
var _hint: HoloLabel
var _strip: ChainStrip               # Spur der Bilanz unter der Liste (null = leere Liste)


func _init() -> void:
	name = "CampaignScreen"
	set_process(false)


# ==============================================================================
#  AUFBAU
# ==============================================================================

func setup(p_campaign: String, missions: Array, summaries: Dictionary, stage: Control, focus_path := "") -> void:
	campaign = PlayerFaction.sanitize_campaign(p_campaign)
	_stage = stage as HoloStage
	_profile = Profiles.active()
	_faction = PlayerFaction.campaign_faction(campaign) if campaign != "" else PlayerFaction.DEFAULT
	_color = PlayerFaction.color(_faction)
	_collect_rows(missions, summaries)
	_focus_index = _initial_focus(focus_path)
	_build()
	_show_detail(_focus_index if not _rows.is_empty() else -1)


## Zustand je Eintrag aus dem Profil: gewonnen = DONE; in einer Kampagne gesperrt = LOCKED, die erste offene = NEXT
func _collect_rows(missions: Array, summaries: Dictionary) -> void:
	_rows.clear()
	var chain: Array = []
	for entry: Variant in missions:
		if entry is Dictionary:
			chain.append(entry)
	_progress = Profiles.campaign_progress(_profile, campaign, chain) if campaign != "" and not chain.is_empty() else \
		{"done": 0, "total": chain.size(), "next_index": -1, "complete": false}
	if campaign == "":
		var won := 0
		for entry: Dictionary in chain:
			if Profiles.has_won(_profile, str(entry.get("key", ""))):
				won += 1
		_progress["done"] = won
	var next_index := int(_progress.get("next_index", -1))
	for i in chain.size():
		var entry: Dictionary = chain[i]
		var path := str(entry.get("path", ""))
		var key := str(entry.get("key", Profiles.mission_key(path)))
		var summary: Dictionary = summaries.get(path, {}) if summaries.get(path) is Dictionary else {}
		var stats := Profiles.mission_stats(_profile, key)
		var state := STATE_OPEN
		if int(stats.get("wins", 0)) > 0:
			state = STATE_DONE
		elif campaign != "" and not Profiles.is_unlocked(_profile, campaign, i, chain):
			state = STATE_LOCKED
		elif campaign != "" and i == next_index:
			state = STATE_NEXT
		var title := str(summary.get("title", entry.get("title", ""))).strip_edges().to_upper()
		_rows.append({"path": path, "key": key, "title": title if title != "" else "UNTITLED OPERATION",
			"summary": summary, "state": state, "stats": stats})


func _initial_focus(focus_path: String) -> int:
	for i in _rows.size():
		if focus_path != "" and str(_rows[i]["path"]) == focus_path:
			return i
	for i in _rows.size():
		if str(_rows[i]["state"]) == STATE_NEXT:
			return i
	return 0


func _build() -> void:
	var column := page_frame(self)
	column.add_child(_build_header())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)

	var list_box := HoloBox.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.size_flags_stretch_ratio = LIST_RATIO
	body.add_child(list_box)
	var list_column := VBoxContainer.new()
	list_column.add_theme_constant_override("separation", 8)
	list_box.add_child(list_column)
	list_column.add_child(section("CAMPAIGN CHAIN" if campaign != "" else "OPERATIONS ON FILE"))
	var list := HoloList.new(6)
	list_column.add_child(list)
	for i in _rows.size():
		list.add_item(_row_button(i))
	if _rows.is_empty():
		list.add_item(body_label("Nothing here yet.", 13, HoloStyle.COL_TEXT_DIM))
	# Volle Höhe bis zur Bilanz unten im Kasten, weicher Rand als Rollhinweis. Kein fit_list mehr: Das Kürzen auf ganze
	# Zeilen ließ bei langen Listen einen leeren Streifen stehen, hinter dem die nächste Zeile verschwand.
	scroll_fade(list)
	_build_record(list_column)

	var detail_box := HoloBox.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.fill_alpha = 0.62
	body.add_child(detail_box)
	detail_box.add_child(_build_detail())

	column.add_child(_build_footer())
	resized.connect(func() -> void: _fit_detail.call_deferred())


## BILANZ unter der Liste: Spur mit einem Knoten je Mission, darunter gewonnen · Versuche · verdient · noch zu
## verdienen und die Bonuswaffen, die noch zu holen sind (nur aus freien Missionen – Gesperrtes bleibt CLASSIFIED)
func _build_record(column: VBoxContainer) -> void:
	if _rows.is_empty():
		return
	column.add_child(section("CAMPAIGN RECORD" if campaign != "" else "SERVICE RECORD"))
	var states: Array = []
	var won := 0
	var attempts := 0
	var earned := 0
	var open := 0
	var bonus := PackedStringArray()
	for row: Dictionary in _rows:
		var state := str(row["state"])
		states.append(state)
		var stats: Dictionary = row["stats"]
		attempts += int(stats.get("attempts", 0))
		earned += int(stats.get("paid", 0))
		if int(stats.get("wins", 0)) > 0:
			won += 1
			continue
		var summary: Dictionary = row["summary"]
		var reward: Dictionary = summary.get("reward", {}) if summary.get("reward") is Dictionary else {}
		open += int(reward.get("credits", 0))
		if state == STATE_LOCKED:
			continue
		for weapon: Variant in (reward.get("weapons", []) as Array if reward.get("weapons") is Array else []):
			var name_text := str(weapon).to_upper()
			if name_text != "" and not bonus.has(name_text):
				bonus.append(name_text)
	_strip = ChainStrip.new(states, _color, campaign != "")
	_strip.focus = _focus_index
	column.add_child(_strip)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(grid)
	grid.add_child(stat_cell("MISSIONS WON", "%d / %d" % [won, _rows.size()],
		HoloStyle.COL_GOLD if won == _rows.size() else HoloStyle.COL_WHITE))
	grid.add_child(stat_cell("ATTEMPTS", str(attempts)))
	# Nullwerte wie alle anderen Kennzahlen in Weiß: grau stand „0 CR“ neben weißem „0“ und sah abgeschaltet aus
	grid.add_child(stat_cell("EARNED", credits_text(earned), HoloStyle.COL_GOLD if earned > 0 else HoloStyle.COL_WHITE))
	grid.add_child(stat_cell("STILL TO EARN", credits_text(open), HoloStyle.COL_GOLD if open > 0 else HoloStyle.COL_WHITE))
	if not bonus.is_empty():
		column.add_child(clip_label("BONUS WEAPONS ON OFFER  ·  " + ", ".join(bonus), 10, HoloStyle.COL_GREEN, "tracked"))


func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if campaign != "":
		var entry := PlayerFaction.campaign(campaign)
		row.add_child(header_box("CAMPAIGN  ·  PLAY AS " + PlayerFaction.display(_faction),
			PlayerFaction.campaign_title(campaign), _color, str(entry.get("tagline", "")), _color))
	else:
		row.add_child(header_box("OPERATIONS", "SINGLE MISSIONS", HoloStyle.COL_WHITE,
			"Stand-alone operations – play them in any order, as the faction each one names."))
	# Fortschritt: x / y und darunter, ob die Kampagne durch ist
	var progress := HoloBox.new(14.0, 7.0)
	progress.big = 0
	row.add_child(progress)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_child(column)
	var done := int(_progress.get("done", 0))
	var total := _rows.size()
	column.add_child(make_label("PROGRESS" if campaign != "" else "COMPLETED", 10, HoloStyle.COL_CYAN, "tracked"))
	column.add_child(make_label("%d / %d" % [done, total], 20, HoloStyle.COL_WHITE, "title"))
	var state := "MISSIONS WON"
	var state_color := HoloStyle.COL_TEXT_DIM
	if bool(_progress.get("complete", false)):
		state = "CAMPAIGN COMPLETE"
		state_color = HoloStyle.COL_GOLD
	elif total == 0:
		state = "NO MISSIONS YET"
	column.add_child(make_label(state, 10, state_color, "tracked"))
	row.add_child(user_box(_profile))
	return row


## Eine Zeile der Kette: Nummer, Titel, Unterzeile (Bedrohung · Ziele, siehe _row_line), Zustand rechts
func _row_button(i: int) -> HoloButton:
	var row: Dictionary = _rows[i]
	var state := str(row["state"])
	var summary: Dictionary = row["summary"]
	var locked := state == STATE_LOCKED
	var button := HoloButton.new("", 15)
	button.custom_minimum_size = Vector2(0.0, ROW_H)
	button.hover_sound = HoloSounds.MAP_HIGHLIGHT
	button.press_sound = "" if locked else HoloSounds.MAP_LOCK   # gesperrt: eigener Fehlerton (_on_row_pressed)
	if state == STATE_NEXT:
		button.accent = _color
		button.chamfer = true
	elif locked:
		button.fill_alpha = 0.2
	var box := HBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 12.0
	box.offset_right = -12.0
	box.offset_top = 4.0
	box.offset_bottom = -4.0
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)
	if campaign != "":
		var num := make_label("%02d" % (i + 1), 18, HoloStyle.COL_TEXT_DIM if locked else _color, "title")
		num.custom_minimum_size = Vector2(30.0, 0.0)
		num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(num)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	middle.add_theme_constant_override("separation", 1)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(middle)
	middle.add_child(clip_label(str(row["title"]), 15, HoloStyle.COL_TEXT_DIM if locked else HoloStyle.COL_WHITE, "title"))
	middle.add_child(clip_label(_row_line(row), 10, HoloStyle.COL_TEXT_DIM, "tracked"))
	if campaign == "" and not summary.is_empty():
		var faction := str(summary.get("faction", PlayerFaction.DEFAULT))
		var badge := make_label(PlayerFaction.display(faction), 10, PlayerFaction.color(faction), "tracked")
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(badge)
	var tag := HBoxContainer.new()
	tag.add_theme_constant_override("separation", 5)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tag)
	match state:
		STATE_DONE:
			var best := float((row["stats"] as Dictionary).get("best_time", -1.0))
			tag.add_child(make_label("✓ DONE" + ("  " + BriefingData.clock(best) if best >= 0.0 else ""), 12,
				HoloStyle.COL_GREEN, "tracked"))
		STATE_NEXT:
			tag.add_child(make_label("▶ NEXT", 12, _color, "tracked"))
		STATE_LOCKED:
			tag.add_child(LockIcon.new())
			tag.add_child(make_label("LOCKED", 11, HoloStyle.COL_TEXT_DIM, "tracked"))
		_:
			var tried := int((row["stats"] as Dictionary).get("attempts", 0)) > 0
			tag.add_child(make_label("OPEN" if tried else "NEW", 12, HoloStyle.COL_CYAN, "tracked"))
	button.focus_entered.connect(_on_row_focus.bind(i))
	button.pressed.connect(_on_row_pressed.bind(i))
	_buttons.append(button)
	return button


## Menü-Prüfung 2026-11-16: Deckname und Kartentyp passten neben Titel und Zustand nie ganz in die Zeile („OPERATION
## FIRST LIGHT · THREAT LO…“) – sie stehen in der Akte (Kopfzeile bzw. Karte); hier nur, was man beim Durchgehen vergleicht
func _row_line(row: Dictionary) -> String:
	var summary: Dictionary = row["summary"]
	if summary.is_empty():
		return "FILE DAMAGED – OPEN IT IN THE MISSION EDITOR"
	if str(row["state"]) == STATE_LOCKED:
		return "CLASSIFIED"
	var parts := PackedStringArray()
	var threat: Dictionary = summary.get("threat", {}) if summary.get("threat") is Dictionary else {}
	parts.append("THREAT " + str(threat.get("word", "")))
	var goals: Array = summary.get("objectives", []) if summary.get("objectives") is Array else []
	parts.append("%d OBJECTIVE%s" % [goals.size(), "" if goals.size() == 1 else "S"])
	return "  ·  ".join(parts)


## Akte rechts: Bausteine einmal anlegen, _show_detail füllt sie je Eintrag
func _build_detail() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	_d_kicker = make_label("", 11, HoloStyle.COL_CYAN, "tracked")
	box.add_child(_d_kicker)
	_d_title = clip_label("", 22, HoloStyle.COL_WHITE, "title")
	box.add_child(_d_title)
	_d_meta = clip_label("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	box.add_child(_d_meta)
	_d_threat = HBoxContainer.new()
	_d_threat.add_theme_constant_override("separation", 10)
	box.add_child(_d_threat)
	_d_bar = ThreatBar.new()
	_d_threat.add_child(_d_bar)
	_d_word = make_label("", 14, HoloStyle.COL_WHITE, "bold")
	_d_word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_d_threat.add_child(_d_word)
	_d_reason = clip_label("", 11, HoloStyle.COL_TEXT_DIM)
	_d_reason.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_d_threat.add_child(_d_reason)
	_d_goals_head = section("OBJECTIVES")
	box.add_child(_d_goals_head)
	_d_goals = VBoxContainer.new()
	_d_goals.add_theme_constant_override("separation", 2)
	box.add_child(_d_goals)
	_d_text_head = section("SITUATION")
	box.add_child(_d_text_head)
	_d_text = body_label("", 13)
	box.add_child(_d_text)
	_d_map = BriefingMap.new()
	_d_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_d_map)
	_d_spacer = spacer()
	box.add_child(_d_spacer)
	var pay_row := HBoxContainer.new()
	pay_row.add_theme_constant_override("separation", 10)
	box.add_child(pay_row)
	_d_pay = clip_label("", 13, HoloStyle.COL_GOLD, "bold")
	pay_row.add_child(_d_pay)
	_d_status = make_label("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_d_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pay_row.add_child(_d_status)
	return box


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back_button := HoloButton.new("◀  BACK", 14)
	back_button.press_sound = HoloSounds.CANCEL
	back_button.focus_mode = Control.FOCUS_NONE   # Tastatur bleibt in der Liste; zurück geht mit Esc
	back_button.custom_minimum_size = Vector2(150.0, 36.0)
	back_button.pressed.connect(func() -> void:
		if not _done:
			_done = true
			back.emit())
	row.add_child(back_button)
	_hint = make_label("", 12, HoloStyle.COL_RED, "tracked")
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_hint)
	_open_button = HoloButton.new("OPEN BRIEFING  ▶", 15)
	_open_button.accent = true
	_open_button.chamfer = true
	_open_button.press_sound = ""   # der gewählte Eintrag spielt seinen eigenen Ton (map_lock bzw. Fehler)
	_open_button.focus_mode = Control.FOCUS_NONE
	_open_button.custom_minimum_size = Vector2(240.0, 38.0)
	_open_button.disabled = _rows.is_empty()
	_open_button.pressed.connect(func() -> void:
		if _shown >= 0:
			_activate(_shown, true))
	row.add_child(_open_button)
	return row


# ==============================================================================
#  AKTE
# ==============================================================================

func _show_detail(i: int) -> void:
	if i == _shown:
		return
	_shown = i
	_clear_goals()
	if i < 0 or i >= _rows.size():
		_show_empty()
		return
	var row: Dictionary = _rows[i]
	var summary: Dictionary = row["summary"]
	var state := str(row["state"])
	_open_button.disabled = state == STATE_LOCKED or summary.is_empty()
	if summary.is_empty():
		_show_note("FILE DAMAGED", str(row["title"]), "This mission file could not be read. Open it in the MISSION EDITOR to see what is wrong.")
		return
	if state == STATE_LOCKED:
		_show_note("CLASSIFIED", str(row["title"]), _lock_reason(i) + "\nCampaign operations unlock one after another: win each one to open the next.")
		_d_title.color = HoloStyle.COL_TEXT_DIM
		return
	_d_title.color = HoloStyle.COL_WHITE
	_d_text.color = HoloStyle.COL_TEXT
	var show: Dictionary = summary.get("show", {}) if summary.get("show") is Dictionary else {}
	var codename := str(summary.get("codename", "")).strip_edges()
	retext(_d_kicker, codename.to_upper() if codename != "" else "OPERATION FILE")
	retext(_d_title, str(row["title"]))
	var meta := PackedStringArray()
	meta.append("FROM " + str(summary.get("sender", "")).to_upper())
	# Ohne Kartentyp (die Karte steht darunter) und mit engeren Trennern – die Zeile endete sonst mit „F…“
	for key: String in ["location", "time"]:
		var value := str(summary.get(key, "")).strip_edges()
		if value != "":
			meta.append(value.to_upper())
	retext(_d_meta, "  ·  ".join(meta))
	var threat: Dictionary = summary.get("threat", {}) if summary.get("threat") is Dictionary else {}
	var level := int(threat.get("level", 0))
	var color := threat_color(level)
	_d_bar.set_level(level, color)
	_d_word.color = color
	retext(_d_word, str(threat.get("word", "")))
	retext(_d_reason, str(threat.get("reason", "")))
	_d_threat.visible = true
	_d_meta.visible = true
	var goals: Array = summary.get("objectives", []) if summary.get("objectives") is Array else []
	var show_goals := bool(show.get("objectives", true))
	_d_goals_head.visible = show_goals
	_d_goals.visible = show_goals
	if goals.is_empty():
		_d_goals.add_child(body_label("No objectives – move freely.", 13, HoloStyle.COL_TEXT_DIM))
	# Mehr Ziele als Zeilen: eine Zeile weniger zeigen, die letzte sagt, wie viele noch im Briefing stehen
	var listed := goals.size() if goals.size() <= DETAIL_GOALS else DETAIL_GOALS - 1
	for g in listed:
		var goal: Dictionary = goals[g] if goals[g] is Dictionary else {}
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var num := make_label(str(int(goal.get("num", g + 1))), 13, _color, "bold")
		num.custom_minimum_size = Vector2(16.0, 0.0)
		line.add_child(num)
		line.add_child(clip_label(str(goal.get("text", "")), 13, HoloStyle.COL_TEXT))
		_d_goals.add_child(line)
	if goals.size() > listed:
		_d_goals.add_child(make_label("+%d MORE IN THE BRIEFING" % (goals.size() - listed), 10,
			HoloStyle.COL_TEXT_DIM, "tracked"))
	var situation := str(summary.get("text", "")).strip_edges()
	if situation.length() > DETAIL_TEXT_CHARS:
		situation = situation.left(DETAIL_TEXT_CHARS).strip_edges() + "…"
	_d_text_head.visible = situation != ""
	_d_text.visible = situation != ""
	retext(_d_text, situation)
	var show_map := bool(show.get("map", true))
	_d_map.visible = show_map
	_d_spacer.visible = not show_map
	if show_map:
		var map_info: Variant = summary.get("map", {})
		_d_map.setup(map_info if map_info is Dictionary else {}, true)
		# Die Karte füllt weiter den Rest (EXPAND_FILL); nur ihre Mindesthöhe ist kleiner als die der Vorschau (MAP_MIN_H)
		_d_map.custom_minimum_size = Vector2(_d_map.custom_minimum_size.x, minf(_d_map.custom_minimum_size.y, MAP_MIN_H))
	retext(_d_pay, _pay_text(row))
	_d_pay.visible = true
	retext(_d_status, _status_text(row))
	_fit_detail.call_deferred()


## Lohn: beim ersten Sieg voll (mit Belohnungswaffen), danach der Wiederholungsanteil
func _pay_text(row: Dictionary) -> String:
	var summary: Dictionary = row["summary"]
	var reward: Dictionary = summary.get("reward", {}) if summary.get("reward") is Dictionary else {}
	if reward.is_empty():
		return ""
	if str(row["state"]) == STATE_DONE:
		return "REPLAY PAYS %s (%d %%)" % [credits_text(int(reward.get("replay_credits", 0))),
			int(reward.get("replay_percent", 0))]
	var text := "PAYMENT " + credits_text(int(reward.get("credits", 0)))
	var weapons: Array = reward.get("weapons", []) if reward.get("weapons") is Array else []
	if not weapons.is_empty():
		text += "  +  " + ", ".join(PackedStringArray(weapons)).to_upper()
	return text


func _status_text(row: Dictionary) -> String:
	var stats: Dictionary = row["stats"]
	var wins := int(stats.get("wins", 0))
	if wins > 0:
		var best := float(stats.get("best_time", -1.0))
		return "WON %d×%s" % [wins, ("  ·  BEST " + BriefingData.clock(best)) if best >= 0.0 else ""]
	var attempts := int(stats.get("attempts", 0))
	if attempts > 0:
		return "%d ATTEMPT%s" % [attempts, "" if attempts == 1 else "S"]
	return "NOT PLAYED YET"


## Akte ohne Lagebild (gesperrt, kaputt, leer): Titel und ein erklärender Absatz
func _show_note(kicker: String, title: String, text: String) -> void:
	retext(_d_kicker, kicker)
	_d_title.color = HoloStyle.COL_WHITE
	retext(_d_title, title)
	_d_meta.visible = false
	_d_threat.visible = false
	_d_goals_head.visible = false
	_d_goals.visible = false
	_d_text_head.visible = false
	_d_text.visible = true
	retext(_d_text, text)
	_d_map.visible = false
	_d_spacer.visible = true
	_d_pay.visible = false
	retext(_d_status, "")


func _show_empty() -> void:
	_open_button.disabled = true
	if campaign != "":
		_show_note("NO OPERATIONS", "NO MISSIONS YET",
			"ADD THEM IN THE MISSION EDITOR (MISSION TAB → CAMPAIGN).\nGive each mission a POSITION – players must win #1 to unlock #2.")
	else:
		_show_note("NO OPERATIONS", "NO SINGLE MISSIONS YET",
			"Build one in the MISSION EDITOR. Every mission without a campaign is listed here and can be played in any order.")


## Menü-Prüfung 2026-11-16: Die Akte wächst nie über die Fußzeile. Verlangt die Seite trotz gekürzter Ziele und kleiner
## Karte mehr Höhe, als das Fenster hat, weicht die Lage (sie steht vollständig im Briefing); der nächste Eintrag zeigt
## sie wieder, wenn sie passt. Nach jedem Füllen und jeder Größenänderung, aufgeschoben (erst dann stehen die Maße).
func _fit_detail() -> void:
	var column := get_node_or_null("Margin/Column") as Control
	if column == null or not is_inside_tree() or size.y <= 1.0 or _d_text == null or not _d_text.visible:
		return
	var room := size.y - float(MARGIN_TOP + MARGIN_BOTTOM)
	if column.get_combined_minimum_size().y > room + 0.5:
		_d_text_head.visible = false
		_d_text.visible = false


func _clear_goals() -> void:
	for child: Node in _d_goals.get_children():
		_d_goals.remove_child(child)
		child.queue_free()


func _lock_reason(i: int) -> String:
	if i <= 0 or i > _rows.size():
		return "LOCKED"
	return "WIN #%d %s TO UNLOCK THIS OPERATION." % [i, str(_rows[i - 1]["title"])]


# ==============================================================================
#  BEDIENUNG
# ==============================================================================

func focus_default() -> void:
	if _buttons.is_empty():
		return
	var i := clampi(_focus_index, 0, _buttons.size() - 1)
	_buttons[i].grab_focus()


func _on_row_focus(i: int) -> void:
	_focus_index = i
	_show_detail(i)
	if _strip != null:
		_strip.focus = i


func _on_row_pressed(i: int) -> void:
	_activate(i, false)


## Eintrag starten: gesperrt oder kaputt nur melden (mit Fehlerton), sonst open_mission – genau einmal
func _activate(i: int, from_button: bool) -> void:
	if _done or i < 0 or i >= _rows.size():
		return
	var row: Dictionary = _rows[i]
	if str(row["state"]) == STATE_LOCKED or (row["summary"] as Dictionary).is_empty():
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		flash(_lock_reason(i).trim_suffix(".") if str(row["state"]) == STATE_LOCKED else "MISSION FILE DAMAGED")
		return
	if from_button:
		HoloSounds.play(HoloSounds.MAP_LOCK)
	_done = true
	open_mission.emit(str(row["path"]))


func flash(text: String, color := HoloStyle.COL_RED) -> void:
	if _hint == null:
		return
	_hint.color = color
	_hint.set_text(text, _hint.is_inside_tree())
	_flash_left = FLASH_TIME
	set_process(true)


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		set_process(false)
		return
	_flash_left -= delta
	if _flash_left <= 0.0:
		_hint.text = ""
		set_process(false)
