extends RefCounted
## editor_orders.gd – BEFEHLE im Missionseditor. Nutzer 2026-10-13: „Map-Editor noch ergänzen, dass zum Beispiel eine Figur
## per Zeit-Trigger irgendwo hingeht, dort eine Bombe ablegt und einen Koffer mitnimmt und woanders hingeht. Einem NPC kann
## ich Aktionen triggern.“ Dazu, seit dem 28.09.: „der Editor muss super intuitiv sein“.
##
## Was hier entsteht (Format und Prüfung: scripts/mission/orders_data.gd, Marker: editor_orders_markers.gd):
##   - Abschnitt ORDERS im Formular einer Person (editor_inspector._unit_form ruft unit_section): Sätze A, B … als Reiter,
##     START (bei Missionsbeginn oder „+ START WHEN ▾“ – legt eine Regel mit dem gewählten Auslöser an), die Schritte als
##     Liste (anklicken = Schrittformular, ▲▼, ✕), „+ STEP ▾“, THEN (stehen bleiben, zurück auf Posten, Karte verlassen),
##     LOOP, „+ WHEN FINISHED ▾“.
##   - Formular EINES Schritts (Auswahl {"type": "order_step", "id", "set", "index"} – step_form): Felder der Schrittart,
##     ⌖ PICK ON MAP, „+ WHEN THIS STEP IS DONE ▾“ (Ereignisse an den Schritt hängen: „WENN DIE BOMBE LIEGT …“).
##   - Punkte auf der Karte klicken (picking/pick_click – mission_editor._click fragt das vor allen Werkzeugen ab): jeder
##     Klick ein GO TO-Schritt, Etagen wie überall (Haus aufschneiden, in den Grundriss klicken).
##   - Zeilen der neuen Bedingungen/Aktionen im SCRIPT-Reiter (script_rows, fill_defaults, cond_title).
## Jede Änderung läuft über editor.edit (ein Rückgängig-Schritt). Callables holen Figur, Satz und Schritt beim Klick FRISCH
## aus editor.data (_fresh): Nach einem Rückgängig gehören die alten Dictionaries nicht mehr zur Mission.
##
## Lädt editor_inspector.gd, editor_markers.gd und mission_editor.gd NICHT vor (die laden diese Datei) – Editor und
## Inspektor kommen als Instanzen herein. Alle Texte für den Nutzer englisch (english-only-ui).

const MissionData = preload("res://scripts/mission/mission_data.gd")
const OrdersData = preload("res://scripts/mission/orders_data.gd")
const OrdersMarkers = preload("res://scripts/editor/editor_orders_markers.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const Form = preload("res://scripts/editor/editor_form.gd")

const COL_ORDERS := Color(1.0, 0.72, 0.2)

## „+ STEP ▾“ – Index = Eintrag (add_step). GO TO zweimal: Punkte klicken ist der häufigste Fall, ein Ding (Zone, Koffer,
## Person) der zweithäufigste – beide ohne Umweg über ein Formular
const STEP_MENU := [
	["GO TO – CLICK POINTS ON THE MAP…", "Each click on the map adds a GO TO step – streets, roofs, and floors of an open " +
		"building (click a wall to open it). ESC or ENTER when done"],
	["GO TO A ZONE, ITEM, OBJECT OR PERSON…", "Then click it in the city – he walks to where it is (a person: to wherever " +
		"that person is right then)"],
	["WAIT", "He stands still for a few seconds"],
	["PLACE BOMB", "He crouches and plants a bomb: a High Explosive charge at his feet (10 s fuse, it beeps) – or a " +
		"REMOTE EXPLOSIVE on a parked car, a wall or the ground that a rule sets off (DETONATE BOMB). Choose BOMB in the step"],
	["PICK UP ITEM…", "He walks to a mission item (briefcase …) and takes it in his left hand – click it in the city"],
	["DROP ITEM", "He puts down what he carries, right where he stands"],
	["SWITCH OFF POWER", "He switches off the nearest power box or distributor within 25 m (takes 10 s)"],
	["FACE A DIRECTION", "He turns to look one way"],
	["LEAVE THE MAP", "He walks to the nearest exit door or map edge and disappears – gone, not dead"],
]
const MENU_GO_POINTS := 0
const MENU_GO_THING := 1
## Einträge 2.. -> Schrittart
const MENU_KINDS := {2: OrdersData.STEP_WAIT, 3: OrdersData.STEP_PLACE_BOMB, 4: OrdersData.STEP_PICK_UP,
	5: OrdersData.STEP_DROP, 6: OrdersData.STEP_POWER_OFF, 7: OrdersData.STEP_FACE, 8: OrdersData.STEP_LEAVE}
const STEP_NAMES := {OrdersData.STEP_GO: "GO TO", OrdersData.STEP_WAIT: "WAIT", OrdersData.STEP_PLACE_BOMB: "PLACE BOMB",
	OrdersData.STEP_PICK_UP: "PICK UP ITEM", OrdersData.STEP_DROP: "DROP ITEM", OrdersData.STEP_POWER_OFF: "SWITCH OFF POWER",
	OrdersData.STEP_FACE: "FACE A DIRECTION", OrdersData.STEP_LEAVE: "LEAVE THE MAP"}
const START_ITEMS := [
	["start", "AT MISSION START", "He follows these orders from the first second"],
	["script", "WHEN A RULE STARTS THEM", "He keeps his post or patrol until a rule runs these orders (+ START WHEN ▾)"],
]
const THEN_ITEMS := [
	["stay", "STAY THERE", "After the last step he stands and guards that spot"],
	["resume", "BACK TO HIS POST", "He walks back to where he was placed and carries on (guard, patrol, wander)"],
	["leave", "LEAVE THE MAP", "He walks to the nearest exit and disappears – gone, not dead"],
]
## Tooltips der Ladungen im Feld BOMB (Schrittformular) – was sie in einem BEFEHL tun, nicht die Ladenbeschreibung
const BOMB_TIPS := {
	"high_explosive": "A timed charge at his feet – beeps, goes off after FUSE seconds",
	"ion_mine": "A timed ion charge at his feet – after FUSE seconds an electromagnetic pulse disables machines and burns bodies",
	"remote_explosive": "A sticky bomb on a parked car, a wall or the ground – it goes off when a rule runs DETONATE BOMB",
}
## RUN = 2,2 × Schritttempo (unit_orders.RUN_FACTOR, ≈ 4,8 m/s – ein echtes Rennen, Agenten rennen 6,0)
const GAIT_ITEMS := [["walk", "WALK", "An ordinary pace – nobody looks twice"],
	["run", "RUN", "A real run – about twice his walking pace; running agents still catch him"]]
## Beschriftung der Zeile mit dem Ziel-Ding je Art
const TARGET_WORDS := {"zone": "ZONE", "item": "ITEM", "object": "OBJECT", "unit": "PERSON"}
const TARGET_ITEMS := [
	["pos", "A POINT ON THE MAP", "Click the spot – street, roof or a floor of a building"],
	["zone", "A ZONE", "The middle of a zone"],
	["item", "AN ITEM OR WEAPON", "Where it lies"],
	["object", "AN OBJECT", "An original object or street furniture"],
	["unit", "A PERSON", "Wherever that person is right then"],
]
const INTRO := "Script this person: walk somewhere, plant a bomb, grab a briefcase, walk off. A trigger starts it – " + \
	"after 20 seconds, when an agent enters a zone, when someone dies …"
const BEHAVIOUR := "While he follows his orders he leaves his post. An alarm, a fight or panic pauses them – he " + \
	"carries on afterwards. If he dies, what he carries falls to the ground and a planted bomb stays armed. " + \
	"Persuaded, his orders end."

var editor   # mission_editor.gd
## Gezeigter Satz je Figur (Kennung -> Satz-Kennung) – nur Editorzustand, nie in der Mission
var _current := {}
## Punkte klicken: {"unit", "set", "mode": "add" | "set", "index"} – add fügt GO TO-Schritte ab index ein, set setzt das
## Ziel von Schritt index neu. {} = aus.
var _pick := {}


func _init(mission_editor) -> void:
	editor = mission_editor


# ==============================================================================
#  NACHSCHLAGEN (immer frisch aus editor.data)
# ==============================================================================

func _unit(unit_id: String) -> Dictionary:
	return MissionData.find(editor.data, "units", unit_id)


func _order_set(unit_id: String, set_id: String) -> Dictionary:
	return OrdersData.find_set(_unit(unit_id), set_id)


## Schritt hinter einer Auswahl {"type": "order_step", "id", "set", "index"} – {} wenn es ihn nicht (mehr) gibt
func _step_of(sel: Dictionary) -> Dictionary:
	var steps := OrdersData.steps_of(_order_set(String(sel.get("id", "")), String(sel.get("set", ""))))
	var i := int(sel.get("index", -1))
	if i < 0 or i >= steps.size() or not (steps[i] is Dictionary):
		return {}
	return steps[i]


## Satz, den der ORDERS-Abschnitt dieser Figur zeigt: der zuletzt gewählte, sonst der erste – {} ohne Befehle
func current_set(unit: Dictionary) -> Dictionary:
	var sets := OrdersData.sets_of(unit)
	var wanted := String(_current.get(String(unit.get("id", "")), ""))
	var first := {}
	for entry: Variant in sets:
		if not (entry is Dictionary):
			continue
		if first.is_empty():
			first = entry
		if String((entry as Dictionary).get("id", "")) == wanted:
			return entry
	return first


## Der Ort eines Punkt-Ziels in Worten: "A POINT ON THE STREET", "BLDG 7356 · FLOOR 3"
func _point_words(to: Dictionary) -> String:
	var at := MissionData.v3(to.get("pos"))
	var place: String = editor.world.place_text(at, int(to.get("level", 0))) if editor.world != null else "STREET"
	return "A POINT ON THE STREET" if place == "STREET" else place


## Ein Schritt als Zeile – wie OrdersData.step_text, Punkte aber mit ihrem Ort (den kennt nur der Editor)
func step_summary(step: Dictionary) -> String:
	if String(step.get("do", "")) == OrdersData.STEP_GO and OrdersData.target_kind(step.get("to")) == OrdersData.TARGET_POS:
		var text := "GO TO " + _point_words(step["to"])
		return text + (" · RUN" if String(step.get("gait", "")) == OrdersData.GAIT_RUN else "")
	return OrdersData.step_text(editor.data, step)


## Kennung der gewählten Person: die Person selbst, ihr Wegpunkt oder einer ihrer Schritte – sonst ""
func _selected_person() -> String:
	var sel: Dictionary = editor.selection
	if String(sel.get("type", "")) in ["unit", "waypoint", "order_step"]:
		var id := String(sel.get("id", ""))
		if not _unit(id).is_empty():
			return id
	return ""


# ==============================================================================
#  ABSCHNITT ORDERS IM FORMULAR DER PERSON
# ==============================================================================

## Eine Zeile OBEN im Formular einer Person: mit Befehlen, was sie vorhat (ein Klick springt hinunter zum Abschnitt ORDERS),
## ohne „+ GIVE ORDERS“ (das Formular ist lang – ohne die Zeile sähe man nach dem Anklicken nicht, dass die Figur einen Plan
## hat oder bekommen kann)
func summary_link(box: VBoxContainer, unit: Dictionary) -> void:
	if MissionData.is_spider(unit):
		return
	if not OrdersData.has_orders(unit):
		# Ohne Befehle stand der Einstieg (+ NEW ORDERS) nur ganz unten unter Streife, Zutritt, Tarnung … – wer eine Person
		# anklickt, sah nicht, dass man ihr Aktionen geben kann („super intuitiv“). Ein Klick legt Satz A an und rollt hin.
		var unit_id := String(unit.get("id", ""))
		var give := func() -> void:
			new_set(unit_id)
			_scroll_later()
		Form.link(box, "+ GIVE ORDERS (WALK, PLANT A BOMB, TAKE A CASE …) ▾", give, COL_ORDERS,
			"Script this person: walk somewhere, plant a bomb, grab a briefcase, walk off – started by a trigger. " +
			"Opens ORDERS at the bottom of this form")
		return
	var parts := PackedStringArray()
	for entry: Variant in OrdersData.sets_of(unit):
		if entry is Dictionary:
			var count := OrdersData.steps_of(entry).size()
			parts.append("%s (%d STEP%s)" % [OrdersData.set_label(entry), count, "" if count == 1 else "S"])
	Form.link(box, "▶ ORDERS %s – SHOW ▾" % ", ".join(parts), _scroll_to_orders, COL_ORDERS,
		"Jump down to his ORDERS: the steps, what starts them, what happens after")


## Überschrift ORDERS des zuletzt gebauten Formulars (für summary_link)
var _heading: Control = null


func _scroll_to_orders() -> void:
	if _heading == null or not is_instance_valid(_heading) or not _heading.is_inside_tree():
		return
	var node: Node = _heading.get_parent()
	while node != null and not (node is ScrollContainer):
		node = node.get_parent()
	if node == null:
		return
	var scroll := node as ScrollContainer
	scroll.scroll_vertical = maxi(0, scroll.scroll_vertical + int(_heading.global_position.y - scroll.global_position.y) - 8)


## Nach einem Neubau des Formulars hinrollen: Die Container ordnen erst im nächsten Bild – vorher stimmt die Lage der
## Überschrift nicht
func _scroll_later() -> void:
	if editor == null or not editor.is_inside_tree():
		return
	var tree: SceneTree = editor.get_tree()
	await tree.process_frame
	await tree.process_frame
	_scroll_to_orders()


func unit_section(inspector, box: VBoxContainer, unit: Dictionary) -> void:
	if unit.is_empty() or MissionData.is_spider(unit):
		return
	var unit_id := String(unit.get("id", ""))
	Form.separator(box)
	var head := Form.heading(box, "ORDERS")
	head.add_theme_color_override("font_color", COL_ORDERS)
	_heading = head
	var order_set := current_set(unit)
	if order_set.is_empty():
		Form.note(box, INTRO, EditorTheme.COL_TEXT)
		var bar := HBoxContainer.new()
		box.add_child(bar)
		var b := Form.button(bar, "+ NEW ORDERS", func() -> void: new_set(unit_id),
			"Give %s a plan – then add steps (GO TO, PLACE BOMB, PICK UP …) and pick what starts it" % unit_id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return
	_set_tabs(box, unit, order_set)
	_set_body(inspector, box, unit, order_set, -1)


## Reiter der Sätze (A, B …) und „+“ für einen weiteren
func _set_tabs(box: VBoxContainer, unit: Dictionary, shown: Dictionary) -> void:
	var unit_id := String(unit.get("id", ""))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	box.add_child(bar)
	var sets := OrdersData.sets_of(unit)
	for entry: Variant in sets:
		if not (entry is Dictionary):
			continue
		var set_id := String((entry as Dictionary).get("id", ""))
		var b := Form.button(bar, "ORDERS " + set_id, func() -> void: show_set(unit_id, set_id),
			"Show orders %s" % OrdersData.set_label(entry))
		b.toggle_mode = true
		b.button_pressed = entry == shown
		if entry == shown:
			b.add_theme_color_override("font_color", COL_ORDERS)
			b.add_theme_color_override("font_pressed_color", COL_ORDERS)
	Form.button(bar, "+", func() -> void: new_set(unit_id),
		"Another set of orders – e.g. B for a second phase, started by another rule")


## Inhalt eines Satzes. selected >= 0: im Formular dieses Schritts – dann nur die Schrittliste (der Schritt leuchtet) und
## „+ STEP AFTER THIS ▾“; NAME, START, THEN, LOOP stehen im Formular der Person (SELECT PERSON)
func _set_body(inspector, box: VBoxContainer, unit: Dictionary, order_set: Dictionary, selected: int) -> void:
	var unit_id := String(unit.get("id", ""))
	var set_id := String(order_set.get("id", ""))
	var full := selected < 0
	if full:
		var name_row := Form.row(box, "NAME", "Optional – the script shows it (\"RUNS ORDERS A – ESCAPE\")")
		Form.line(name_row, String(order_set.get("name", "")), func(v: String) -> void:
			editor.edit("Orders name", func() -> void: order_set["name"] = v.strip_edges()), "e.g. ESCAPE")
		inspector._delete_button(name_row, func() -> void: delete_set(unit_id, set_id),
			"Delete orders %s with all their steps (rules that start them are kept – the check lists them)" % set_id)
		_start_rows(inspector, box, unit, order_set)
	var caption := Form.note(box, "STEPS – HE DOES THEM IN THIS ORDER", COL_ORDERS)
	caption.add_theme_font_size_override("font_size", 12)
	var steps := OrdersData.steps_of(order_set)
	if steps.is_empty():
		Form.note(box, "No steps yet. + STEP ▾ → GO TO – CLICK POINTS ON THE MAP, then PLACE BOMB, PICK UP ITEM …",
			EditorTheme.COL_NEUTRAL)
	for i in steps.size():
		_step_line(inspector, box, unit_id, set_id, steps, i, selected)
	if _picking_for(unit_id, set_id):
		Form.note(box, "Clicking points: each click on the map adds a GO TO step · ESC or ENTER when done",
			COL_ORDERS)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var insert := selected + 1 if selected >= 0 else steps.size()
	inspector._menu(bar, "+ STEP ▾" if selected < 0 else "+ STEP AFTER THIS ▾", STEP_MENU,
		func(pick: int) -> void: add_step(unit_id, set_id, pick, insert),
		"Add what he does next – walk, wait, plant a bomb, pick up a briefcase, switch off the power, leave …")
	if not full:
		return
	Form.option(Form.row(box, "THEN", "What he does after the last step"), THEN_ITEMS,
		String(order_set.get("then", OrdersData.THEN_STAY)), func(v: Variant) -> void:
			editor.edit("Orders then", func() -> void: order_set["then"] = v))
	Form.check(box, "REPEAT FROM STEP 1 (LOOP)", bool(order_set.get("loop", false)),
		func(on: bool) -> void: editor.edit("Orders loop", func() -> void: order_set["loop"] = on),
		"After the last step he starts again with step 1 – a courier run, a round of sabotage. Looping orders never FINISH")
	var reactions: Array = inspector._panel_items("reaction_items")
	if not reactions.is_empty():
		var events := HBoxContainer.new()
		box.add_child(events)
		var done := MissionData.new_condition(MissionData.COND_ORDERS_DONE)
		done["unit"] = unit_id
		done["orders"] = set_id
		inspector._event_menu(events, "+ WHEN %s FINISHED ORDERS %s ▾" % [unit_id, set_id], done, {},
			"Pick what happens once he has done the last step (fail the mission: he escaped, a cutscene, an explosion …) – " +
			"the rule is made for you")
	Form.note(box, BEHAVIOUR, EditorTheme.COL_DIM)


## START: bei Missionsbeginn oder durch eine Regel. Darunter jede Regel, die diesen Satz startet (anklicken = im SCRIPT-
## Reiter zeigen) – eine reine Zeitregel („AFTER 20 S“) direkt mit ihrem Zahlenfeld, das ist der häufigste Auslöser.
func _start_rows(inspector, box: VBoxContainer, unit: Dictionary, order_set: Dictionary) -> void:
	var unit_id := String(unit.get("id", ""))
	var set_id := String(order_set.get("id", ""))
	var start := String(order_set.get("start", OrdersData.START_SCRIPT))
	Form.option(Form.row(box, "START", "When he begins these orders"), START_ITEMS, start, func(v: Variant) -> void:
		editor.edit("Orders start", func() -> void: order_set["start"] = v))
	var rules := OrdersData.starters(editor.data, unit_id, set_id)
	for rule: Dictionary in rules:
		var rule_id := String(rule.get("id", ""))
		var when := PackedStringArray()
		for cond: Variant in rule.get("when", []):
			if cond is Dictionary:
				when.append(MissionData.condition_text(cond, editor.data, false))
		var joiner := " or " if String(rule.get("mode", "all")) == MissionData.MODE_ANY else " and "
		var text := "▶ STARTED WHEN %s" % joiner.join(when).to_upper() if not when.is_empty() else "▶ STARTED BY RULE"
		if not bool(rule.get("enabled", true)):
			text += " (RULE OFF AT START)"
		Form.link(box, text, func() -> void: inspector._panel_call("reveal", ["rule", rule_id]), COL_ORDERS,
			"Rule '%s' – click to show it in the SCRIPT tab" % String(rule.get("name", rule_id)))
		var conds: Array = rule.get("when", []) if rule.get("when") is Array else []
		# Das AFTER-Feld auch bei „AFTER 20 S und 5F75 lebt noch“ (Demo): genau EINE Zeitbedingung in einer ALLE-Regel
		var timers: Array[Dictionary] = []
		for cond: Variant in conds:
			if cond is Dictionary and String((cond as Dictionary).get("if", "")) == MissionData.COND_TIME \
					and not bool((cond as Dictionary).get("not", false)):
				timers.append(cond)
		if timers.size() == 1 and (conds.size() == 1 or String(rule.get("mode", "all")) != MissionData.MODE_ANY):
			var timed: Dictionary = timers[0]
			Form.spin(Form.row(box, "AFTER", "Seconds after the mission starts"), float(timed.get("seconds", 30.0)), 0.0,
				7200.0, 1.0, func(v: float) -> void: editor.edit("Orders start time", func() -> void: timed["seconds"] = v, false),
				" s")
	if start == OrdersData.START_SCRIPT and rules.is_empty():
		Form.note(box, "Nothing starts these orders yet – pick the moment with + START WHEN ▾ (or START: AT MISSION START).",
			EditorTheme.COL_NEUTRAL)
	var triggers: Array = inspector._panel_items("trigger_items")
	if not triggers.is_empty():
		var bar := HBoxContainer.new()
		box.add_child(bar)
		inspector._menu(bar, "+ START WHEN ▾", triggers, func(trigger: int) -> void: start_when(unit_id, set_id, trigger),
			"Pick the moment he starts: after some seconds, when an agent enters a zone, when someone dies … – a rule " +
			"WHEN … THEN %s RUNS ORDERS %s is made for you" % [unit_id, set_id])


## Eine Zeile der Schrittliste: Nummer, Zeichen + Satz (anklicken = Schrittformular), ▲ ▼, ✕. Fehler des Schritts färben
## die Zeile rot (Text im Tooltip).
func _step_line(inspector, box: VBoxContainer, unit_id: String, set_id: String, steps: Array, i: int, selected: int) -> void:
	if not (steps[i] is Dictionary):
		return
	var step: Dictionary = steps[i]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	box.add_child(line)
	var number := Label.new()
	number.text = "%d." % (i + 1)
	number.custom_minimum_size = Vector2(22.0, 0.0)
	number.add_theme_color_override("font_color", COL_ORDERS if i == selected else EditorTheme.COL_DIM.lightened(0.25))
	line.add_child(number)
	var kind := String(step.get("do", ""))
	var text := "%s %s" % [String(OrdersData.STEP_ICONS.get(kind, "?")), step_summary(step)]
	var problems := OrdersData.step_problems(editor.data, _unit(unit_id), _order_set(unit_id, set_id), i)
	var color := COL_ORDERS if i == selected else EditorTheme.COL_TEXT
	var tip := "Select this step – its form opens here, the map shows where"
	for problem: Variant in problems:
		if String(problem[1]) == "error":
			color = EditorTheme.COL_HOSTILE
		tip += "\n" + ("⚠ " if String(problem[1]) == "error" else "· ") + String(problem[0])
	var link := Form.link(line, text, func() -> void: select_step(unit_id, set_id, i), color, tip)
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ▲ ▼ über _move_step statt inspector._order_buttons: Die Bedingungen ORDER STEP DONE rücken im selben Rückgängig-Schritt mit
	var up := Form.button(line, "▲", func() -> void: _move_step(unit_id, set_id, i, -1, selected == i), "Do this step earlier")
	up.disabled = i <= 0
	var down := Form.button(line, "▼", func() -> void: _move_step(unit_id, set_id, i, 1, selected == i), "Do this step later")
	down.disabled = i >= steps.size() - 1
	inspector._delete_button(line, func() -> void: _delete_step_at(unit_id, set_id, i), "Delete step %d" % (i + 1))


# ==============================================================================
#  FORMULAR EINES SCHRITTS (Auswahl "order_step")
# ==============================================================================

func step_form(inspector, box: VBoxContainer, sel: Dictionary) -> void:
	var unit_id := String(sel.get("id", ""))
	var set_id := String(sel.get("set", ""))
	var index := int(sel.get("index", -1))
	var unit := _unit(unit_id)
	var order_set := OrdersData.find_set(unit, set_id)
	var steps := OrdersData.steps_of(order_set)
	if index < 0 or index >= steps.size() or not (steps[index] is Dictionary):
		return
	var step: Dictionary = steps[index]
	_current[unit_id] = set_id
	var kind := String(step.get("do", ""))
	var head := Form.heading(box, "ORDERS %s · STEP %d OF %d" % [set_id, index + 1, steps.size()])
	head.add_theme_color_override("font_color", COL_ORDERS)
	var role := String(MissionData.ROLE_WORDS.get(String(unit.get("role", "")), String(unit.get("role", "")))).to_upper()
	Form.note(box, "%s %s · PERSON %s (%s)" % [String(OrdersData.STEP_ICONS.get(kind, "?")),
		String(STEP_NAMES.get(kind, kind.to_upper())), unit_id, role], EditorTheme.COL_TEXT)
	for problem: Variant in OrdersData.step_problems(editor.data, unit, order_set, index):
		var error := String(problem[1]) == "error"
		Form.note(box, ("⚠ " if error else "· ") + String(problem[0]), EditorTheme.COL_HOSTILE if error else EditorTheme.COL_DIM)
	match kind:
		OrdersData.STEP_GO:
			_go_rows(inspector, box, unit_id, set_id, index, step)
		OrdersData.STEP_WAIT:
			Form.spin(Form.row(box, "SECONDS", "How long he stands still"), float(step.get("seconds", OrdersData.DEFAULT_WAIT)),
				0.0, 3600.0, 0.5, func(v: float) -> void: editor.edit("Wait time", func() -> void: step["seconds"] = v, false), " s")
		OrdersData.STEP_PLACE_BOMB:
			var bombs: Array = []
			for weapon: String in OrdersData.BOMB_WEAPONS:
				bombs.append([weapon, Weapons.display_name(weapon).to_upper(), String(BOMB_TIPS.get(weapon,
					Weapons.description(weapon)))])
			var weapon := String(step.get("weapon", OrdersData.BOMB_WEAPONS[0]))
			Form.option(Form.row(box, "BOMB", "The same bombs the agents use – timed charges go off by themselves, a " +
				"REMOTE EXPLOSIVE waits for a rule"), bombs, weapon, func(v: Variant) -> void:
					editor.edit("Bomb", func() -> void: step["weapon"] = v))
			if weapon == OrdersData.REMOTE_BOMB:
				# REMOTE EXPLOSIVE (Nutzer 2026-10-19: „… mit einer Regel-Aktion zum Zünden.“): kein FUSE – was sie zündet, steht hier
				_remote_rows(inspector, box, unit_id)
			else:
				Form.spin(Form.row(box, "FUSE", "Seconds from planting to the blast"), float(step.get("fuse", OrdersData.DEFAULT_FUSE)),
					OrdersData.FUSE_MIN, OrdersData.FUSE_MAX, 1.0,
					func(v: float) -> void: editor.edit("Bomb fuse", func() -> void: step["fuse"] = v, false), " s")
				Form.note(box, "He crouches and plants it at his feet, then goes on with the next step. It beeps, agents can " +
					"shoot it or run, it sets off other charges nearby. The player is not blamed for the blast.", EditorTheme.COL_DIM)
		OrdersData.STEP_PICK_UP:
			_item_row(box, unit_id, set_id, index, step, "ITEM", "The mission item he takes – he walks to it first", true)
			# Die Laufzeit liest gait auch hier (unit_orders._pick_step) – ohne Feld brauchte „zum Koffer rennen“ ein GO TO davor
			Form.option(Form.row(box, "PACE", "Walk or run to the item"), GAIT_ITEMS,
				String(step.get("gait", OrdersData.GAIT_WALK)), func(v: Variant) -> void:
					editor.edit("Pick up pace", func() -> void: step["gait"] = v))
			Form.note(box, "He walks to it, crouches and carries it in his left hand. If he dies or is knocked down, it " +
				"falls – an agent can pick it up. Only mission items (briefcase, data core …), never weapons.",
				EditorTheme.COL_DIM)
		OrdersData.STEP_DROP:
			_item_row(box, unit_id, set_id, index, step, "ITEM", "What he puts down", false)
			Form.note(box, "He puts it down right here – the item's tag goes with it, ITEM DELIVERED and TAKEN still find it.",
				EditorTheme.COL_DIM)
		OrdersData.STEP_POWER_OFF:
			Form.note(box, "He switches off the nearest power box or distributor within 25 m – it takes 10 s, like an " +
				"agent. Lights and devices on that grid go dark. Send him next to the box first (GO TO).", EditorTheme.COL_TEXT)
		OrdersData.STEP_FACE:
			inspector._facing_row(box, step, "Step facing", "Where he looks. 0° = north (up in TOP view), 90° = west")
		OrdersData.STEP_LEAVE:
			Form.note(box, "He walks to the nearest exit door or the map edge and disappears. He counts as GONE, not dead – " +
				"PERSON IS DEAD stays false; a briefcase he carries leaves with him.", EditorTheme.COL_TEXT)
	var reactions: Array = inspector._panel_items("reaction_items")
	if not reactions.is_empty():
		var events := HBoxContainer.new()
		box.add_child(events)
		var cond := MissionData.new_condition(MissionData.COND_ORDERS_STEP)
		cond["unit"] = unit_id
		cond["orders"] = set_id
		cond["step"] = index + 1
		var here := {}
		if kind == OrdersData.STEP_GO and OrdersData.target_kind(step.get("to")) == OrdersData.TARGET_ZONE:
			here = {"zone": OrdersData.target_id(step.get("to"))}
		inspector._event_menu(events, "+ WHEN THIS STEP IS DONE ▾", cond, here,
			"Chain an event to this step – when the bomb is placed: show a message, start a timer, alarm the guards … " +
			"(a rule WHEN %s DID STEP %d is made for you)" % [unit_id, index + 1])
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	box.add_child(nav)
	var prev := Form.button(nav, "◀ STEP %d" % index, func() -> void: select_step(unit_id, set_id, index - 1, true),
		"Previous step")
	prev.disabled = index <= 0
	var next := Form.button(nav, "STEP %d ▶" % (index + 2), func() -> void: select_step(unit_id, set_id, index + 1, true),
		"Next step")
	next.disabled = index >= steps.size() - 1
	var up := Form.button(nav, "▲ EARLIER", func() -> void: _move_step(unit_id, set_id, index, -1), "Do this step earlier")
	up.disabled = index <= 0
	var down := Form.button(nav, "▼ LATER", func() -> void: _move_step(unit_id, set_id, index, 1), "Do this step later")
	down.disabled = index >= steps.size() - 1
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	Form.button(bar, "FOCUS (F)", func() -> void: editor.focus_selection(), "Fly the camera to where this step happens")
	Form.button(bar, "SELECT PERSON", func() -> void: editor.select({"type": "unit", "id": unit_id}, true),
		"Select %s – his form lists all his orders" % unit_id)
	var del := Form.button(bar, "DELETE STEP", func() -> void: editor.delete_selection(), "Delete this step (DEL) – CTRL+Z undoes")
	del.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	Form.separator(box)
	var all := Form.heading(box, "ALL STEPS OF ORDERS %s" % OrdersData.set_label(order_set))
	all.add_theme_color_override("font_color", COL_ORDERS)
	_set_body(inspector, box, unit, order_set, index)


## PLACE BOMB · REMOTE EXPLOSIVE (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer
## Regel-Aktion zum Zünden.“): statt FUSE, was sie hochgehen lässt – jede Regel mit DETONATE BOMB für diese Person (oder für
## alle Missionsbomben) als anklickbare Zeile, „+ SET OFF WHEN ▾“ legt die Regel an. Darunter, wo er sie anheftet.
func _remote_rows(inspector, box: VBoxContainer, unit_id: String) -> void:
	Form.note(box, "✹ Goes off when a rule runs DETONATE BOMB.", COL_ORDERS)
	var rules := OrdersData.detonators(editor.data, unit_id)
	for rule: Dictionary in rules:
		var rule_id := String(rule.get("id", ""))
		var when := PackedStringArray()
		for cond: Variant in rule.get("when", []):
			if cond is Dictionary:
				when.append(MissionData.condition_text(cond, editor.data, false))
		var joiner := " or " if String(rule.get("mode", "all")) == MissionData.MODE_ANY else " and "
		var text := "✹ SET OFF WHEN %s" % joiner.join(when).to_upper() if not when.is_empty() else "✹ SET OFF BY A RULE"
		if not bool(rule.get("enabled", true)):
			text += " (RULE OFF AT START)"
		Form.link(box, text, func() -> void: inspector._panel_call("reveal", ["rule", rule_id]), COL_ORDERS,
			"Rule '%s' – click to show it in the SCRIPT tab" % String(rule.get("name", rule_id)))
	# Ohne Regel steht der Hinweis schon oben unter den Problemen des Schritts (OrdersData.step_problems) – nicht doppelt
	var triggers: Array = inspector._panel_items("trigger_items")
	if not triggers.is_empty():
		var bar := HBoxContainer.new()
		box.add_child(bar)
		inspector._menu(bar, "+ SET OFF WHEN ▾", triggers, func(trigger: int) -> void: detonate_when(unit_id, trigger),
			"Pick the moment it goes off: after some seconds, when an agent enters a zone, when someone dies … – a rule " +
			"WHEN … THEN DETONATE THE BOMBS OF %s is made for you" % unit_id)
	Form.note(box, "He crouches and sticks it to a parked car within 2.5 m (low at the rear or side – it rides along when " +
		"the car drives off), else to the wall right in front of him, else to the ground at his feet. Agents can shoot it, " +
		"or take it off in 4 s (left click). Each PLACE BOMB plants one more – DETONATE BOMB sets off all of his, even after " +
		"he died. The player is not blamed for the blast.", EditorTheme.COL_DIM)


## „+ SET OFF WHEN ▾“: Regel WHEN <Auslöser> THEN DETONATE BOMB <Person> – über das Skriptfeld (add_trigger_rule) wie
## „+ START WHEN ▾“; fehlt dem Auslöser ein Ding (Zone, Person …), wird es gleich angeklickt
func detonate_when(unit_id: String, trigger: int) -> void:
	var action := MissionData.new_action(MissionData.ACT_DETONATE)
	action["unit"] = unit_id
	var panel = editor.ui.get("script_panel") if editor.ui != null else null
	if panel != null:
		panel.add_trigger_rule(trigger, action, "DETONATE THE BOMBS OF %s" % unit_id)


## GO TO: Art des Ziels, das Ziel selbst (Punkt mit ⌖ PICK ON MAP und Etage – oder Zone, Ding, Person mit ⌖), Gangart
func _go_rows(inspector, box: VBoxContainer, unit_id: String, set_id: String, index: int, step: Dictionary) -> void:
	var to: Variant = step.get("to")
	var kind := _target_key(to)
	Form.option(Form.row(box, "GO TO", "Where he walks"), TARGET_ITEMS, kind if kind != "" else "pos",
		func(v: Variant) -> void: _set_target_kind(unit_id, set_id, index, String(v)))
	if kind == "" or kind == OrdersData.TARGET_POS:
		if kind == OrdersData.TARGET_POS:
			inspector._place_rows(box, to)
		else:
			Form.note(box, "No point yet – ⌖ PICK ON MAP, then click the spot.", EditorTheme.COL_NEUTRAL)
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 6)
		box.add_child(bar)
		var b := Form.button(bar, "⌖ PICK ON MAP", func() -> void: start_set_pick(unit_id, set_id, index),
			"Click the spot he walks to – open a building (click its wall) to pick a floor inside")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _picking_step(unit_id, set_id, index):
			Form.note(box, "Click the spot on the map · ESC cancels", COL_ORDERS)
		Form.note(box, "Or drag the marker on the map.", EditorTheme.COL_DIM)
	else:
		var row := Form.row(box, String(TARGET_WORDS.get(kind, kind.to_upper())), "Choose it – or ⌖ and click it in the city")
		var current := OrdersData.target_id(to)
		Form.option(row, [["", "– choose –"]] + _thing_items(kind, unit_id), current, func(v: Variant) -> void:
			editor.edit("Go to target", func() -> void: step["to"] = OrdersData.thing_target(kind, String(v))))
		Form.button(row, "⌖", func() -> void: _pick_target_thing(unit_id, set_id, index, kind), "Click it in the city")
		var shown := Form.button(row, "SELECT", func() -> void: _select_thing(kind, current), "Select it and fly there")
		shown.disabled = current == "" or OrdersData.target_point(editor.data, to).is_empty()
		if kind == OrdersData.TARGET_UNIT:
			Form.note(box, "He walks to wherever that person is when this step starts – and keeps after them if they move.",
				EditorTheme.COL_DIM)
	Form.option(Form.row(box, "PACE", "Walk or run there – a run step stays a run after an interruption"), GAIT_ITEMS,
		String(step.get("gait", OrdersData.GAIT_WALK)), func(v: Variant) -> void:
			editor.edit("Go pace", func() -> void: step["gait"] = v))


## Art des Ziels wie target_kind – aber auch mit noch LEERER Kennung ({"zone": ""} heißt: Zone, noch keine gewählt), damit
## die Auswahl ZONE stehen bleibt, bis man eine anklickt
static func _target_key(to: Variant) -> String:
	var kind := OrdersData.target_kind(to)
	if kind != "" or not (to is Dictionary):
		return kind
	for key: String in OrdersData.TARGET_KINDS:
		if key != OrdersData.TARGET_POS and (to as Dictionary).has(key):
			return key
	return ""


## Auswahl eines Ziel-Dings je Art: [[Kennung, Anzeige], …] (die eigene Person fehlt – zu sich selbst geht niemand)
func _thing_items(kind: String, own_id: String) -> Array:
	var items: Array = []
	var data: Dictionary = editor.data
	match kind:
		OrdersData.TARGET_ZONE:
			for zone: Dictionary in data["zones"]:
				items.append([String(zone["id"]), "%s (%s)" % [String(zone.get("name", zone["id"])).to_upper(), zone["id"]]])
		OrdersData.TARGET_ITEM:
			for item: Dictionary in data["items"]:
				items.append([String(item["id"]), "%s  %s" % [item["id"], MissionData.item_name(String(item.get("weapon", ""))).to_upper()]])
		OrdersData.TARGET_UNIT:
			for unit: Dictionary in data["units"]:
				var id := String(unit["id"])
				if id != own_id and not MissionData.is_spider(unit):
					items.append([id, "%s  %s" % [id, String(MissionData.ROLE_WORDS.get(String(unit.get("role", "")), "")).to_upper()]])
		OrdersData.TARGET_OBJECT:
			for key: String in ["objects", "props"]:
				for entry: Variant in (data["city"] as Dictionary).get(key, []):
					if entry is Dictionary and String((entry as Dictionary).get("id", "")) != "":
						var id := String((entry as Dictionary)["id"])
						items.append([id, MissionData.object_ref(data, id).to_upper()])
	return items


## PICK UP / DROP: Missionsgegenstände (DROP zusätzlich „EVERYTHING HE CARRIES“), ⌖ und SELECT
func _item_row(box: VBoxContainer, unit_id: String, set_id: String, index: int, step: Dictionary, caption: String,
		hint: String, pick_up: bool) -> void:
	var items: Array = []
	if not pick_up:
		items.append([OrdersData.DROP_ALL, "EVERYTHING HE CARRIES"])
	else:
		items.append(["", "– choose item –"])
	for item: Dictionary in editor.data["items"]:
		if MissionData.is_cargo_item(item):
			items.append([String(item["id"]), "%s  %s" % [item["id"], MissionData.item_name(String(item.get("weapon", ""))).to_upper()]])
	var current := String(step.get("item", ""))
	var row := Form.row(box, caption, hint)
	Form.option(row, items, current, func(v: Variant) -> void:
		editor.edit("Step item", func() -> void: step["item"] = String(v)))
	Form.button(row, "⌖", func() -> void: _pick_cargo_later(unit_id, set_id, index), "Click the item in the city")
	var shown := Form.button(row, "SELECT", func() -> void: _select_thing("item", current), "Select it and fly there")
	shown.disabled = MissionData.find(editor.data, "items", current).is_empty()
	if items.size() <= 1:
		Form.note(box, "No mission items yet – place a BRIEFCASE with ITEM (5): MISSION ITEMS are at the top of its list.",
			EditorTheme.COL_ITEM)


# ==============================================================================
#  ÄNDERN
# ==============================================================================

func new_set(unit_id: String) -> void:
	var unit := _unit(unit_id)
	if unit.is_empty() or MissionData.is_spider(unit):
		return
	var set_id := OrdersData.next_set_id(unit)
	var fresh := OrdersData.new_set(set_id)
	editor.edit("New orders", func() -> void:
		if not (unit.get("orders") is Array):
			unit["orders"] = []
		(unit["orders"] as Array).append(fresh))
	_current[unit_id] = set_id
	editor.select({"type": "unit", "id": unit_id}, false)
	editor.ui.toast("ORDERS %s FOR %s – NOW + STEP ▾ (E.G. GO TO – CLICK POINTS ON THE MAP)" % [set_id, unit_id], COL_ORDERS)


func show_set(unit_id: String, set_id: String) -> void:
	_current[unit_id] = set_id
	if String(editor.selection.get("type", "")) == "unit" and String(editor.selection.get("id", "")) == unit_id:
		editor.ui.refresh_selection()
	else:
		editor.select({"type": "unit", "id": unit_id}, false)
	editor.markers.set_highlight(editor.selection, editor.hover)


## Satz löschen. Leer geworden, verschwindet auch das Feld "orders" (die Figur sieht in der Datei wieder aus wie vorher).
func delete_set(unit_id: String, set_id: String) -> void:
	var unit := _unit(unit_id)
	var order_set := OrdersData.find_set(unit, set_id)
	if order_set.is_empty():
		return
	stop_pick()
	editor.edit("Delete orders", func() -> void:
		var sets := OrdersData.sets_of(unit)
		sets.erase(order_set)
		if sets.is_empty():
			unit.erase("orders"))
	_current.erase(unit_id)
	editor.select({"type": "unit", "id": unit_id}, false)
	var used := OrdersData.starters(editor.data, unit_id, set_id).size()
	# Ein Klick auf ✕ neben NAME löscht alle Schritte ohne Rückfrage – darum der Hinweis auf Rückgängig
	editor.ui.toast("ORDERS %s DELETED%s · CTRL+Z UNDOES" % [set_id, (" – %d RULE%s STILL START THEM (SEE THE CHECK)" % [used, "" if used == 1 else "S"]) if used > 0 else ""],
		EditorTheme.COL_NEUTRAL if used > 0 else COL_ORDERS)


## „+ START WHEN ▾“: Regel WHEN <Auslöser> THEN <Person> RUNS ORDERS <Satz> – über das Skriptfeld (add_trigger_rule), wie
## jedes andere „… WHEN ▾“-Menü; fehlt dem Auslöser ein Ding (Zone, Person …), wird es gleich angeklickt
func start_when(unit_id: String, set_id: String, trigger: int) -> void:
	var order_set := _order_set(unit_id, set_id)
	if order_set.is_empty():
		return
	if String(order_set.get("start", "")) != OrdersData.START_SCRIPT:
		editor.edit("Orders start", func() -> void: order_set["start"] = OrdersData.START_SCRIPT)
	var action := MissionData.new_action(MissionData.ACT_ORDERS)
	action["unit"] = unit_id
	action["orders"] = set_id
	var panel = editor.ui.get("script_panel") if editor.ui != null else null
	if panel != null:
		panel.add_trigger_rule(trigger, action, "%s RUNS ORDERS %s" % [unit_id, set_id])


## Ein Eintrag aus „+ STEP ▾“ (STEP_MENU). insert = Stelle des neuen Schritts.
func add_step(unit_id: String, set_id: String, pick: int, insert: int) -> void:
	match pick:
		MENU_GO_POINTS:
			start_add_pick(unit_id, set_id, insert)
		MENU_GO_THING:
			_pick_go_thing(unit_id, set_id, insert)
		_:
			var kind := String(MENU_KINDS.get(pick, ""))
			if kind == "":
				return
			var step := OrdersData.new_step(kind)
			if kind == OrdersData.STEP_PICK_UP:
				_pick_cargo_new(unit_id, set_id, insert)
				return
			if kind == OrdersData.STEP_FACE:
				step["yaw"] = float(_unit(unit_id).get("yaw", 0.0))
			_insert(unit_id, set_id, insert, step, "Add step")


## Schritt an Stelle at einfügen (ein Rückgängig-Schritt), wählen, Meldung
func _insert(unit_id: String, set_id: String, at: int, step: Dictionary, label: String) -> void:
	var order_set := _order_set(unit_id, set_id)
	if order_set.is_empty():
		editor.ui.toast("THESE ORDERS ARE GONE – NOTHING ADDED", EditorTheme.COL_NEUTRAL)
		return
	if not (order_set.get("steps") is Array):
		order_set["steps"] = []
	var steps: Array = order_set["steps"]
	var where := clampi(at, 0, steps.size())
	editor.edit(label, func() -> void:
		steps.insert(where, step)
		_renumber(unit_id, set_id, func(n: int) -> int: return n + 1 if n > where else n))
	select_step(unit_id, set_id, where, false)
	editor.ui.toast("STEP %d: %s" % [where + 1, step_summary(step)], COL_ORDERS)


## ORDER STEP DONE zählt die Schritte ab 1. Rückt ein Schritt (einfügen, löschen, verschieben), wandern die Bedingungen, die
## auf diesen Satz warten, mit – sonst hinge „WHEN 5F75 PLACED THE BOMB“ nach „+ STEP AFTER THIS ▾“ still am Schritt davor.
## remap: alte Nummer -> neue. Nur INNERHALB von editor.edit rufen (derselbe Rückgängig-Schritt wie die Änderung).
func _renumber(unit_id: String, set_id: String, remap: Callable) -> void:
	for cond: Dictionary in OrdersData._all_conditions(editor.data):
		if String(cond.get("if", "")) != OrdersData.COND_ORDERS_STEP or String(cond.get("unit", "")) != unit_id \
				or String(cond.get("orders", "")) != set_id:
			continue
		var n := int(cond.get("step", 1))
		var to := int(remap.call(n))
		if to != n:
			cond["step"] = to


## Wie viele Bedingungen warten auf Schritt n (ab 1) dieses Satzes?
func _waiting_for(unit_id: String, set_id: String, n: int) -> int:
	var count := 0
	for cond: Dictionary in OrdersData._all_conditions(editor.data):
		if String(cond.get("if", "")) == OrdersData.COND_ORDERS_STEP and String(cond.get("unit", "")) == unit_id \
				and String(cond.get("orders", "")) == set_id and int(cond.get("step", 1)) == n:
			count += 1
	return count


func _delete_step_at(unit_id: String, set_id: String, index: int) -> void:
	var steps := OrdersData.steps_of(_order_set(unit_id, set_id))
	if index < 0 or index >= steps.size():
		return
	var was_selected := String(editor.selection.get("type", "")) == "order_step"
	var waiting := _waiting_for(unit_id, set_id, index + 1)
	editor.edit("Delete step", func() -> void:
		steps.remove_at(index)
		_renumber(unit_id, set_id, func(n: int) -> int: return n - 1 if n > index + 1 else n))
	if was_selected:
		editor.select({"type": "unit", "id": unit_id}, false)
	if waiting > 0:
		# Wer auf den gelöschten Schritt wartete, wartet jetzt auf den, der nachrückt (oder auf keinen mehr – die Prüfung
		# meldet das) – das soll man sehen
		editor.ui.toast("STEP %d DELETED – %d RULE%s WAITED FOR IT, CHECK THE SCRIPT – CTRL+Z UNDOES" % [
			index + 1, waiting, "" if waiting == 1 else "S"], EditorTheme.COL_NEUTRAL)
		return
	editor.ui.toast("STEP %d DELETED – CTRL+Z UNDOES" % (index + 1), EditorTheme.COL_NEUTRAL)


## DEL auf einem gewählten Schritt (mission_editor._delete)
func delete_step(sel: Dictionary) -> void:
	_delete_step_at(String(sel.get("id", "")), String(sel.get("set", "")), int(sel.get("index", -1)))


## Schritt index um delta verschieben. follow: danach diesen Schritt wählen; sonst bleibt die Auswahl – ein gewählter Schritt
## desselben Satzes behält seinen Inhalt (seine Nummer rückt mit).
func _move_step(unit_id: String, set_id: String, index: int, delta: int, follow := true) -> void:
	var steps := OrdersData.steps_of(_order_set(unit_id, set_id))
	var to := index + delta
	if index < 0 or to < 0 or index >= steps.size() or to >= steps.size():
		return
	var remap := func(n: int) -> int:
		var i := n - 1
		if i == index:
			return to + 1
		if index < to and i > index and i <= to:
			return n - 1
		if to < index and i >= to and i < index:
			return n + 1
		return n
	var sel: Dictionary = editor.selection
	var shown := -1
	if String(sel.get("type", "")) == "order_step" and String(sel.get("id", "")) == unit_id \
			and String(sel.get("set", "")) == set_id:
		shown = int(sel.get("index", -1))
	editor.edit("Step order", func() -> void:
		var step: Variant = steps[index]
		steps.remove_at(index)
		steps.insert(to, step)
		_renumber(unit_id, set_id, remap))
	if follow:
		select_step(unit_id, set_id, to, false)
	elif shown >= 0:
		select_step(unit_id, set_id, int(remap.call(shown + 1)) - 1, false)


## Schritt wählen: Schrittformular rechts, Marker leuchtet. focus = Kamera hinfliegen.
func select_step(unit_id: String, set_id: String, index: int, focus := false) -> void:
	var steps := OrdersData.steps_of(_order_set(unit_id, set_id))
	if index < 0 or index >= steps.size():
		return
	_current[unit_id] = set_id
	editor.select({"type": "order_step", "id": unit_id, "set": set_id, "index": index}, focus)
	if editor.ui != null and editor.ui.current_tab() != 0 and editor.ui.current_tab() != 1:
		editor.ui.show_inspector()


## Art des GO TO-Ziels wechseln: Ein Punkt übernimmt den Ort des bisherigen Ziels (der Marker bleibt stehen, man zieht ihn
## von dort weiter); ein Ding nimmt das erste passende – oder lässt es gleich anklicken
func _set_target_kind(unit_id: String, set_id: String, index: int, kind: String) -> void:
	var step := _step_of({"id": unit_id, "set": set_id, "index": index})
	if step.is_empty() or _target_key(step.get("to")) == kind:
		return
	if kind == OrdersData.TARGET_POS:
		var point := OrdersData.target_point(editor.data, step.get("to"))
		if point.is_empty():
			var chain := OrdersData.chain(editor.data, _unit(unit_id), _order_set(unit_id, set_id))
			point = chain[index] if index < chain.size() else {}
		if point.is_empty():
			editor.edit("Go to target", func() -> void: step["to"] = {})
			start_set_pick(unit_id, set_id, index)
			return
		var to := OrdersData.point_target(point["pos"], int(point["level"]))
		editor.edit("Go to target", func() -> void: step["to"] = to)
		return
	var items := _thing_items(kind, unit_id)
	var first := String((items[0] as Array)[0]) if items.size() == 1 else ""
	editor.edit("Go to target", func() -> void: step["to"] = OrdersData.thing_target(kind, first) if first != "" else {kind: ""})
	if first == "" and not items.is_empty():
		_pick_target_thing(unit_id, set_id, index, kind)
	elif items.is_empty():
		editor.ui.toast("NOTHING OF THAT KIND ON THE MAP YET", EditorTheme.COL_NEUTRAL)


func _select_thing(kind: String, id: String) -> void:
	if id == "":
		return
	var type := kind
	if kind == OrdersData.TARGET_OBJECT:
		type = MissionData.thing_kind(editor.data, id)
		if not (type in ["object", "prop"]):
			return
	editor.select({"type": type, "id": id}, true)


# ==============================================================================
#  IN DER STADT ANKLICKEN
# ==============================================================================

const THING_KINDS := ["zone", "item", "object", "prop", "unit"]


## „GO TO A ZONE, ITEM, OBJECT OR PERSON…“: anklicken, dann steht der Schritt
func _pick_go_thing(unit_id: String, set_id: String, insert: int) -> void:
	editor.start_script_pick(THING_KINDS, "CLICK THE ZONE, ITEM, OBJECT OR PERSON %s SHOULD GO TO – ESC CANCELS" % unit_id,
		func(hit: Dictionary) -> void:
			var target := _hit_target(hit, unit_id)
			if target.is_empty():
				return
			var step := OrdersData.new_step(OrdersData.STEP_GO)
			step["to"] = target
			_insert(unit_id, set_id, insert, step, "Add step"))


## Ziel eines vorhandenen GO TO anklicken (⌖ neben dem Ding)
func _pick_target_thing(unit_id: String, set_id: String, index: int, kind: String) -> void:
	var kinds: Array = ["object", "prop"] if kind == OrdersData.TARGET_OBJECT else [kind]
	editor.start_script_pick(kinds, "CLICK THE %s %s SHOULD GO TO – ESC CANCELS" % [
		"OBJECT" if kind == OrdersData.TARGET_OBJECT else ("PERSON" if kind == OrdersData.TARGET_UNIT else kind.to_upper()),
		unit_id], func(hit: Dictionary) -> void:
			var target := _hit_target(hit, unit_id)
			var step := _step_of({"id": unit_id, "set": set_id, "index": index})
			if target.is_empty() or step.is_empty():
				return
			editor.edit("Go to target", func() -> void: step["to"] = target)
			select_step(unit_id, set_id, index, false))


## Treffer der Skript-Auswahl als GO TO-Ziel ({} = nicht erlaubt, Meldung schon gezeigt)
func _hit_target(hit: Dictionary, unit_id: String) -> Dictionary:
	var type := String(hit.get("type", ""))
	var id := String(hit.get("id", ""))
	if id == "":
		return {}
	if type == "unit" and id == unit_id:
		editor.ui.toast("HE CAN'T WALK TO HIMSELF – PICK SOMETHING ELSE", EditorTheme.COL_NEUTRAL)
		return {}
	if type == "unit" and MissionData.is_spider(_unit(id)):
		editor.ui.toast("A SPIDER STANDS ON THE ROOFS – PICK A POINT NEAR IT INSTEAD", EditorTheme.COL_NEUTRAL)
		return {}
	return OrdersData.thing_target("object" if type == "prop" else type, id)


## Missionsgegenstände der Mission: [[Kennung, Anzeige], …]
func _cargo_ids() -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in editor.data["items"]:
		if MissionData.is_cargo_item(item):
			out.append(String(item["id"]))
	return out


## „PICK UP ITEM…“: Gibt es genau einen Koffer, steht er gleich drin – sonst anklicken
func _pick_cargo_new(unit_id: String, set_id: String, insert: int) -> void:
	var cargo := _cargo_ids()
	if cargo.is_empty():
		editor.ui.toast("NO MISSION ITEM YET – PLACE A BRIEFCASE WITH ITEM (5) FIRST", EditorTheme.COL_NEUTRAL)
		return
	if cargo.size() == 1:
		var step := OrdersData.new_step(OrdersData.STEP_PICK_UP)
		step["item"] = cargo[0]
		_insert(unit_id, set_id, insert, step, "Add step")
		return
	editor.start_script_pick(["item"], "CLICK THE BRIEFCASE (OR OTHER MISSION ITEM) %s SHOULD PICK UP – ESC CANCELS" % unit_id,
		func(hit: Dictionary) -> void:
			var id := String(hit.get("id", ""))
			if not _cargo_ids().has(id):
				editor.ui.toast("THAT IS A WEAPON – ONLY MISSION ITEMS (BRIEFCASE …) CAN BE CARRIED", EditorTheme.COL_NEUTRAL)
				return
			var step := OrdersData.new_step(OrdersData.STEP_PICK_UP)
			step["item"] = id
			_insert(unit_id, set_id, insert, step, "Add step"))


## ⌖ neben ITEM eines PICK UP / DROP
func _pick_cargo_later(unit_id: String, set_id: String, index: int) -> void:
	if _cargo_ids().is_empty():
		editor.ui.toast("NO MISSION ITEM YET – PLACE A BRIEFCASE WITH ITEM (5) FIRST", EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(["item"], "CLICK THE MISSION ITEM – ESC CANCELS", func(hit: Dictionary) -> void:
		var id := String(hit.get("id", ""))
		var step := _step_of({"id": unit_id, "set": set_id, "index": index})
		if step.is_empty():
			return
		if not _cargo_ids().has(id):
			editor.ui.toast("THAT IS A WEAPON – ONLY MISSION ITEMS (BRIEFCASE …) CAN BE CARRIED", EditorTheme.COL_NEUTRAL)
			return
		editor.edit("Step item", func() -> void: step["item"] = id)
		select_step(unit_id, set_id, index, false))


# ------------------------------------------------------------------------------
#  PUNKTE KLICKEN (mission_editor._click / _refresh_banner / _cancel fragen hier nach)
# ------------------------------------------------------------------------------

## Jeder Klick auf die Karte fügt ab insert einen GO TO-Schritt ein (wie Wegpunkte einer Streife)
func start_add_pick(unit_id: String, set_id: String, insert: int) -> void:
	_begin_pick({"unit": unit_id, "set": set_id, "mode": "add", "index": insert})
	editor.ui.toast("CLICK POINTS ON THE MAP – EACH CLICK ADDS A GO TO STEP · ESC OR ENTER WHEN DONE", COL_ORDERS)


## Ein Klick setzt das Ziel von Schritt index neu (⌖ PICK ON MAP)
func start_set_pick(unit_id: String, set_id: String, index: int) -> void:
	_begin_pick({"unit": unit_id, "set": set_id, "mode": "set", "index": index})
	editor.ui.toast("CLICK THE SPOT %s SHOULD WALK TO – ESC CANCELS" % unit_id, COL_ORDERS)


func _begin_pick(state: Dictionary) -> void:
	if editor.script_pick_active():
		editor.stop_script_pick(false)
	if editor.access_pick != "":
		editor.stop_access_pick()
	_pick = state
	editor._refresh_banner()
	editor.ui.refresh_selection()


## Läuft das Punkteklicken? Gehört die Auswahl nicht mehr zu dieser Person (andere Person, Haus, nichts) oder ist der Satz
## weg, endet es still – der Modus gehört der Person, deren Formular ihn gestartet hat.
func picking() -> bool:
	if _pick.is_empty():
		return false
	var unit_id := String(_pick.get("unit", ""))
	var sel: Dictionary = editor.selection
	var own := String(sel.get("type", "")) in ["unit", "order_step"] and String(sel.get("id", "")) == unit_id
	if not own or _order_set(unit_id, String(_pick.get("set", ""))).is_empty():
		_pick = {}
		return false
	return true


func _picking_for(unit_id: String, set_id: String) -> bool:
	return not _pick.is_empty() and String(_pick.get("unit", "")) == unit_id and String(_pick.get("set", "")) == set_id \
		and String(_pick.get("mode", "")) == "add"


func _picking_step(unit_id: String, set_id: String, index: int) -> bool:
	return not _pick.is_empty() and String(_pick.get("unit", "")) == unit_id and String(_pick.get("set", "")) == set_id \
		and String(_pick.get("mode", "")) == "set" and int(_pick.get("index", -1)) == index


func stop_pick() -> void:
	if _pick.is_empty():
		return
	_pick = {}
	editor._refresh_banner()
	editor.ui.refresh_selection()


## Hinweisband oben: {"text", "key"} – {} ohne Punkteklicken
func banner() -> Dictionary:
	if _pick.is_empty():
		return {}
	var unit_id := String(_pick.get("unit", ""))
	var set_id := String(_pick.get("set", ""))
	if String(_pick.get("mode", "")) == "set":
		return {"text": "CLICK THE SPOT %s WALKS TO (STEP %d OF ORDERS %s)" % [unit_id, int(_pick.get("index", 0)) + 1, set_id],
			"key": "orders|set|%s|%s|%d" % [unit_id, set_id, int(_pick.get("index", 0))], "button": "CANCEL (ESC)"}
	return {"text": "ORDERS %s OF %s: CLICK POINTS – EACH CLICK = GO TO STEP %d · OPEN A BUILDING TO WALK INSIDE" % [
		set_id, unit_id, int(_pick.get("index", 0)) + 1], "key": "orders|add|%s|%s|%d" % [unit_id, set_id, int(_pick.get("index", 0))],
		"button": "DONE (ENTER)"}


## Klick auf die Karte im Punkteklicken. Eine Hauswand öffnet erst die Etage dahinter (wie die Platzier-Werkzeuge) – aber
## OHNE das Haus auszuwählen: Die Person bleibt gewählt, ihr gehört der Modus.
func pick_click(screen: Vector2) -> void:
	var hit: Dictionary = editor.world.pick(editor.cam.camera, screen)
	if hit.has("facade") and hit["facade"] != null:
		var entry = hit["facade"]
		var level := int(hit.get("facade_level", 0))
		editor.show_level(entry, level)
		editor.ui.toast("%s OPEN – CLICK INSIDE THE OUTLINE" % EditorWorld.level_name(entry, level), COL_ORDERS)
		return
	if hit.is_empty():
		editor.ui.toast("CLICK THE GROUND, A ROOF OR AN OPEN FLOOR – ESC WHEN DONE", EditorTheme.COL_NEUTRAL)
		return
	var unit_id := String(_pick.get("unit", ""))
	var set_id := String(_pick.get("set", ""))
	var order_set := _order_set(unit_id, set_id)
	if order_set.is_empty():
		stop_pick()
		return
	var to := OrdersData.point_target(hit["pos"], int(hit["level"]))
	var no_lift := String(hit.get("kind", "")) == EditorWorld.HIT_ROOF and not bool(hit.get("reachable", true))
	var steps := OrdersData.steps_of(order_set)
	var index := int(_pick.get("index", 0))
	if String(_pick.get("mode", "")) == "set":
		var step := _step_of({"id": unit_id, "set": set_id, "index": index})
		_pick = {}
		if step.is_empty():
			editor._refresh_banner()
			return
		editor.edit("Go to point", func() -> void: step["to"] = to)
		select_step(unit_id, set_id, index, false)
		editor._refresh_banner()
		editor.ui.toast("STEP %d: GO TO %s%s" % [index + 1, _point_words(to), " – NO LIFT TO THIS ROOF, HE CAN'T GET UP" if no_lift else ""],
			EditorTheme.COL_NEUTRAL if no_lift else COL_ORDERS)
		return
	var step := OrdersData.new_step(OrdersData.STEP_GO)
	step["to"] = to
	# Gangart des vorigen Wegs übernehmen: wer zur Flucht rennt, rennt meist auch die nächste Ecke
	for i in range(mini(index, steps.size()) - 1, -1, -1):
		if steps[i] is Dictionary and String((steps[i] as Dictionary).get("do", "")) == OrdersData.STEP_GO:
			step["gait"] = String((steps[i] as Dictionary).get("gait", OrdersData.GAIT_WALK))
			break
	var at := clampi(index, 0, steps.size())
	editor.edit("Add go to", func() -> void:
		steps.insert(at, step)
		_renumber(unit_id, set_id, func(n: int) -> int: return n + 1 if n > at else n))
	_pick["index"] = at + 1
	select_step(unit_id, set_id, at, false)
	editor._refresh_banner()
	editor.ui.toast("STEP %d: GO TO %s%s – CLICK THE NEXT POINT · ENTER WHEN DONE" % [at + 1, _point_words(to),
		" (NO LIFT TO THIS ROOF!)" if no_lift else ""], EditorTheme.COL_NEUTRAL if no_lift else COL_ORDERS)


# ==============================================================================
#  AUSWAHL "order_step" (mission_editor._sel_dict / selection_position)
# ==============================================================================

## Das Dictionary hinter der Auswahl: beim GO TO zu einem Punkt sein Ziel ({pos, level} – Ziehen, Etagenwahl und das
## Öffnen der Etage beim Auswählen laufen darüber), sonst der Schritt selbst (kein pos: nicht ziehbar). {} = gibt es nicht.
func step_holder(sel: Dictionary) -> Dictionary:
	var step := _step_of(sel)
	if step.is_empty():
		return {}
	var to: Variant = step.get("to")
	if String(step.get("do", "")) == OrdersData.STEP_GO and to is Dictionary and (to as Dictionary).has("pos"):
		return to
	return step


## Ort, an dem der Schritt geschieht (Fokus F, Minikarte) – INF ohne
func step_position(sel: Dictionary) -> Vector3:
	var unit := _unit(String(sel.get("id", "")))
	var order_set := OrdersData.find_set(unit, String(sel.get("set", "")))
	var chain := OrdersData.chain(editor.data, unit, order_set)
	var i := int(sel.get("index", -1))
	if i < 0 or i >= chain.size():
		return Vector3.INF
	var at: Vector3 = (chain[i] as Dictionary)["pos"]
	return at


# ==============================================================================
#  OBJEKTLISTE (editor_ui.refresh_outline)
# ==============================================================================

## Unter der Person in der Objektliste: „ORDERS A · 2. ✹ PLACE BOMB …“ – anklicken wählt den Schritt
func outline_leaves(ui, parent: TreeItem, unit: Dictionary) -> void:
	var unit_id := String(unit.get("id", ""))
	for entry: Variant in OrdersData.sets_of(unit):
		if not (entry is Dictionary):
			continue
		var set_id := String((entry as Dictionary).get("id", ""))
		var steps := OrdersData.steps_of(entry)
		for i in steps.size():
			if steps[i] is Dictionary:
				var kind := String((steps[i] as Dictionary).get("do", ""))
				ui._leaf(parent, "ORDERS %s · %d. %s %s" % [set_id, i + 1, String(OrdersData.STEP_ICONS.get(kind, "?")),
					step_summary(steps[i])], {"type": "order_step", "id": unit_id, "set": set_id, "index": i})


# ==============================================================================
#  SCRIPT-REITER: Bedingungen FINISHED ORDERS / ORDER STEP DONE, Aktionen RUN ORDERS / STOP ORDERS
# ==============================================================================

## Personen für die Listen: wer Befehle hat, zuerst
func _people_items() -> Array:
	var have: Array = []
	var without: Array = []
	for unit: Dictionary in editor.data["units"]:
		if MissionData.is_spider(unit):
			continue
		var id := String(unit["id"])
		var role := String(MissionData.ROLE_WORDS.get(String(unit.get("role", "")), "")).to_upper()
		if OrdersData.has_orders(unit):
			var ids := PackedStringArray()
			for entry: Variant in OrdersData.sets_of(unit):
				if entry is Dictionary:
					ids.append(String((entry as Dictionary).get("id", "")))
			have.append([id, "%s  %s · ORDERS %s" % [id, role, ", ".join(ids)]])
		else:
			without.append([id, "%s  %s · NO ORDERS YET" % [id, role]])
	var items: Array = [["", "– choose person –"]]
	if not have.is_empty():
		items.append([Form.SEP, "WITH ORDERS"])
		items.append_array(have)
	if not without.is_empty():
		items.append([Form.SEP, "OTHER PEOPLE"])
		items.append_array(without)
	return items


## Satz und Schritt passend zur (neuen) Person: unbekannter Satz -> ihr erster, Schritt im Rahmen
func _fit(target: Dictionary) -> void:
	if not target.has("orders"):
		return
	var unit := _unit(String(target.get("unit", "")))
	if OrdersData.find_set(unit, String(target.get("orders", ""))).is_empty():
		var first := current_set(unit)
		target["orders"] = String(first.get("id", "A")) if not first.is_empty() else "A"
	if target.has("step"):
		var count := OrdersData.steps_of(OrdersData.find_set(unit, String(target["orders"]))).size()
		target["step"] = clampi(int(target.get("step", 1)), 1, maxi(count, 1))


## Zeilen einer Bedingung/Aktion der Befehle auf ihrer Karte. panel = editor_script_panel (_row, _small, _pick_buttons);
## at = Ort der Karte für ⌖ (wie dort).
func script_rows(panel, params: VBoxContainer, target: Dictionary, at: Dictionary) -> void:
	var kind := String(target.get("if", target.get("do", "")))
	if kind == MissionData.ACT_DETONATE or kind == MissionData.COND_BOMB_ARMED:
		_bomb_rows(panel, params, target, at)
		return
	var unit_id := String(target.get("unit", ""))
	var unit := _unit(unit_id)
	var row: HBoxContainer = panel._row(params, "PERSON", "Whose orders")
	Form.option(row, _people_items(), unit_id, func(v: Variant) -> void:
		editor.edit("Orders person", func() -> void:
			target["unit"] = v
			_fit(target)))
	panel._pick_buttons(row, "unit", unit_id, at, "unit")
	if kind == MissionData.ACT_ORDERS_STOP or unit.is_empty():
		return
	var sets := OrdersData.sets_of(unit)
	if sets.is_empty():
		Form.note(params, "%s has no orders yet – select him: ORDERS at the bottom of his form, + NEW ORDERS." % unit_id,
			EditorTheme.COL_ITEM)
		var bar := HBoxContainer.new()
		params.add_child(bar)
		panel._small(bar, "OPEN %s" % unit_id, func() -> void: _open_orders(unit_id, ""), "Select %s and show his form" % unit_id)
		return
	var set_items: Array = []
	for entry: Variant in sets:
		if entry is Dictionary:
			set_items.append([String((entry as Dictionary).get("id", "")), "ORDERS " + OrdersData.set_label(entry)])
	var set_id := String(target.get("orders", ""))
	var set_row: HBoxContainer = panel._row(params, "ORDERS", "Which of his order sets")
	Form.option(set_row, set_items, set_id, func(v: Variant) -> void:
		editor.edit("Orders set", func() -> void:
			target["orders"] = v
			_fit(target)))
	panel._small(set_row, "SHOW", func() -> void: _open_orders(unit_id, set_id), "Show these orders in his form")
	if kind == MissionData.COND_ORDERS_STEP:
		var steps := OrdersData.steps_of(OrdersData.find_set(unit, set_id))
		var step_items: Array = []
		for i in steps.size():
			if steps[i] is Dictionary:
				step_items.append([i + 1, "%d. %s" % [i + 1, step_summary(steps[i])]])
		var step_row: HBoxContainer = panel._row(params, "STEP", "The step he must have done")
		Form.option(step_row, step_items, int(target.get("step", 1)), func(v: Variant) -> void:
			editor.edit("Orders step", func() -> void: target["step"] = int(v)))
		var n := int(target.get("step", 1))
		panel._small(step_row, "SHOW", func() -> void:
			select_step(unit_id, set_id, n - 1, true), "Select this step on the map")


## DETONATE BOMB / BOMB IS ARMED (REMOTE EXPLOSIVE der Figuren, Nutzer 2026-10-19): PERSON – wer eine anheftet, steht oben und
## trägt ✹; ANY MISSION BOMB = "" (jede Bombe einer Missionsfigur). ⌖ / SELECT wie überall. Heftet die gewählte Person keine an,
## sagt ein Hinweis das gleich an der Zeile (mit Knopf zu ihren Befehlen) – die Prüfung meldet es auch.
func _bomb_rows(panel, params: VBoxContainer, target: Dictionary, at: Dictionary) -> void:
	var acting := String(target.get("do", "")) == MissionData.ACT_DETONATE
	var unit_id := String(target.get("unit", ""))
	var row: HBoxContainer = panel._row(params, "PERSON",
		"Whose bombs – the person who plants them (PLACE BOMB · REMOTE EXPLOSIVE in his ORDERS)")
	Form.option(row, _bomber_items(acting), unit_id, func(v: Variant) -> void:
		editor.edit("Bomb person", func() -> void: target["unit"] = v))
	panel._pick_buttons(row, "unit", unit_id, at, "unit")
	var effect := "this sets nothing off" if acting else "this stays false"
	if unit_id == "":
		var planters := OrdersData.remote_planters(editor.data)
		if planters.is_empty():
			Form.note(params, "Nobody plants a REMOTE EXPLOSIVE yet – %s. Select a person: ORDERS, + STEP ▾ PLACE BOMB, " % effect +
				"BOMB: REMOTE EXPLOSIVE.", EditorTheme.COL_ITEM)
		else:
			Form.note(params, "Every remote bomb planted by %s." % ", ".join(planters), EditorTheme.COL_DIM)
		return
	var unit := _unit(unit_id)
	if unit.is_empty() or OrdersData.plants_remote(unit):
		return
	Form.note(params, "%s never plants a REMOTE EXPLOSIVE – %s. Give him PLACE BOMB · REMOTE EXPLOSIVE in his ORDERS." %
		[unit_id, effect], EditorTheme.COL_ITEM)
	var bar := HBoxContainer.new()
	params.add_child(bar)
	panel._small(bar, "OPEN %s" % unit_id, func() -> void: _open_orders(unit_id, ""), "Select %s and show his ORDERS" % unit_id)


## Personen für DETONATE BOMB / BOMB IS ARMED: ANY MISSION BOMB, dann wer eine REMOTE EXPLOSIVE anheftet, dann die übrigen
func _bomber_items(acting: bool) -> Array:
	var items: Array = [["", "ANY MISSION BOMB", ("Every" if acting else "Any") +
		" remote bomb a person of this mission planted"]]
	var planters: Array = []
	var others: Array = []
	for unit: Dictionary in editor.data["units"]:
		if MissionData.is_spider(unit):
			continue
		var id := String(unit["id"])
		var role := String(MissionData.ROLE_WORDS.get(String(unit.get("role", "")), "")).to_upper()
		if OrdersData.plants_remote(unit):
			planters.append([id, "%s  %s · ✹ REMOTE BOMB" % [id, role], "%s plants a REMOTE EXPLOSIVE in his ORDERS" % id])
		else:
			others.append([id, "%s  %s · NO REMOTE BOMB" % [id, role], "%s has no PLACE BOMB · REMOTE EXPLOSIVE yet" % id])
	if not planters.is_empty():
		items.append([Form.SEP, "PLANTS A REMOTE EXPLOSIVE"])
		items.append_array(planters)
	if not others.is_empty():
		items.append([Form.SEP, "OTHER PEOPLE"])
		items.append_array(others)
	return items


## Vorgabe von DETONATE BOMB / BOMB IS ARMED: die gewählte Person (auch über ihren Schritt), wenn sie eine Remote anheftet –
## sonst die erste, die das tut; heftet niemand eine an, bleibt es ANY MISSION BOMB ("")
func _fill_bomber(entry: Dictionary) -> void:
	var unit_id := _selected_person()
	if unit_id != "" and OrdersData.plants_remote(_unit(unit_id)):
		entry["unit"] = unit_id
		return
	var planters := OrdersData.remote_planters(editor.data)
	entry["unit"] = planters[0] if not planters.is_empty() else ""


## Formular der Person zeigen, Satz vorn (INSPECT-Reiter)
func _open_orders(unit_id: String, set_id: String) -> void:
	if set_id != "":
		_current[unit_id] = set_id
	editor.select({"type": "unit", "id": unit_id}, true)
	editor.ui.show_inspector()


## Vorgaben einer neuen Bedingung/Aktion der Befehle: die gewählte Person (auch über ihren Schritt), sonst die erste mit
## Befehlen; ihr gezeigter Satz; beim Schritt der gewählte – sonst der erste PLACE BOMB (der häufigste Auslöser), sonst 1
func fill_defaults(entry: Dictionary) -> void:
	var kind := String(entry.get("if", entry.get("do", "")))
	if kind == MissionData.ACT_DETONATE or kind == MissionData.COND_BOMB_ARMED:
		_fill_bomber(entry)
		return
	var unit_id := _selected_person()
	if unit_id == "" or not OrdersData.has_orders(_unit(unit_id)):
		for unit: Dictionary in editor.data["units"]:
			if OrdersData.has_orders(unit) and not MissionData.is_spider(unit):
				unit_id = String(unit["id"])
				break
	if unit_id == "":
		return
	entry["unit"] = unit_id
	if not entry.has("orders"):
		return
	var order_set := current_set(_unit(unit_id))
	var sel: Dictionary = editor.selection
	if String(sel.get("type", "")) == "order_step" and String(sel.get("id", "")) == unit_id:
		order_set = _order_set(unit_id, String(sel.get("set", "")))
	entry["orders"] = String(order_set.get("id", "A")) if not order_set.is_empty() else "A"
	if entry.has("step"):
		var step := 1
		if String(sel.get("type", "")) == "order_step" and String(sel.get("id", "")) == unit_id:
			step = int(sel.get("index", 0)) + 1
		else:
			var steps := OrdersData.steps_of(order_set)
			for i in steps.size():
				if steps[i] is Dictionary and String((steps[i] as Dictionary).get("do", "")) == OrdersData.STEP_PLACE_BOMB:
					step = i + 1
					break
		entry["step"] = step


## Kurzer Name des Auslösers für den Regelnamen („5F75 FINISHED ORDERS A“, „5F75 PLACED THE BOMB“)
func cond_title(cond: Dictionary) -> String:
	var unit_id := String(cond.get("unit", ""))
	var who := unit_id if unit_id != "" else "PERSON…"
	var set_id := String(cond.get("orders", ""))
	var text := ""
	if String(cond.get("if", "")) == MissionData.COND_BOMB_ARMED:
		# „BOMB OF 5F75 ARMED“ – mit NOT „… GONE“: entschärft, eingesammelt oder hochgegangen
		if bool(cond.get("not", false)):
			return ("BOMB OF %s GONE" % unit_id) if unit_id != "" else "ALL MISSION BOMBS GONE"
		return ("BOMB OF %s ARMED" % unit_id) if unit_id != "" else "A MISSION BOMB ARMED"
	if String(cond.get("if", "")) == MissionData.COND_ORDERS_STEP:
		var n := int(cond.get("step", 1))
		var steps := OrdersData.steps_of(_order_set(unit_id, set_id))
		var phrase := "DID STEP %d" % n
		if n >= 1 and n <= steps.size() and steps[n - 1] is Dictionary:
			phrase = OrdersData.step_done_phrase(editor.data, steps[n - 1]).to_upper()
		text = "%s %s (%s%d)" % [who, phrase, set_id, n]
	else:
		text = "%s FINISHED ORDERS %s" % [who, set_id]
	return ("NOT " + text) if bool(cond.get("not", false)) else text
