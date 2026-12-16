extends RefCounted
## orders_data.gd – BEFEHLE EINER FIGUR: das Format units[].orders, seine Vorgaben, lesbare Sätze, die Prüfung und die
## Verweise. Nutzer 2026-10-13: „Map-Editor noch ergänzen, dass zum Beispiel eine Figur per Zeit-Trigger irgendwo hingeht,
## dort eine Bombe ablegt und einen Koffer mitnimmt und woanders hingeht. Einem NPC kann ich Aktionen triggern.“
##
## Eine Person (keine Spinne) trägt keinen, einen oder mehrere BEFEHLSSÄTZE:
##   units[].orders = [ {id: "A", name: "", start: "script" | "start", loop: false, then: "stay" | "resume" | "leave",
##                       steps: [ SCHRITT, … ]} ]
##   SCHRITT  {"do": "go", "to": ZIEL, "gait": "walk" | "run"}   ZIEL = {pos, level} | {zone} | {item} | {object} | {unit}
##            {"do": "wait", "seconds"}     {"do": "place_bomb", "weapon": "high_explosive" | "ion_mine" | "remote_explosive",
##                                           "fuse"}  – "fuse" gilt nur für die Zeitbomben (siehe BOMB_WEAPONS)
##            {"do": "pick_up", "item"}     {"do": "drop", "item": Kennung | "all"}     {"do": "power_off"}
##            {"do": "face", "yaw"}         {"do": "leave"}
## Gestartet wird ein Satz von einer Regel (Aktion {"do": "orders", unit, orders}, angehalten mit "orders_stop") oder – mit
## start "start" – beim Missionsbeginn. Regeln fragen nach {"if": "orders_done", unit, orders} und {"if": "orders_step",
## unit, orders, step} (step zählt ab 1, wie „STEP 2“ im Editor). KEIN zweites Ereignis-System (event-system.md): Auslöser
## bleiben die Bedingungen der Regeln, die Befehle sind nur eine neue Aktion und zwei neue Bedingungen.
##
## Reine Datenschicht für mission_data.gd, Editor und Runner. Sie lädt mission_data.gd NICHT vor – mission_data lädt sie,
## und ein Kreis bräche das Parsen. Darum eigene kleine Helfer (_find, _v3) statt MissionData.find/v3.
## Alte Missionen ohne "orders" bleiben bitgleich: normalize fasst den Schlüssel nur an, wenn es ihn gibt (wie "breaks").

const Cargo = preload("res://scripts/data/cargo.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
## KELLER: Zielebenen auf Platte -1/-2, im Speicher 28/29 (levels.gd) – umgerechnet nur in normalize und levels_to_file
const Levels = preload("res://scripts/world/levels.gd")

## Arten in Regeln (dieselben Wörter wie MissionData.COND_ORDERS_* / ACT_ORDERS* – hier eigens, siehe Kopf)
const COND_ORDERS_DONE := "orders_done"
const COND_ORDERS_STEP := "orders_step"
const ACT_ORDERS := "orders"
const ACT_ORDERS_STOP := "orders_stop"

## Wann ein Satz läuft: "script" = erst, wenn eine Regel ihn startet; "start" = von Missionsbeginn an
const START_SCRIPT := "script"
const START_AT_START := "start"
const STARTS := [START_SCRIPT, START_AT_START]
## Nach dem letzten Schritt: stehen bleiben, zurück auf Posten/Streife, die Karte verlassen
const THEN_STAY := "stay"
const THEN_RESUME := "resume"
const THEN_LEAVE := "leave"
const THENS := [THEN_STAY, THEN_RESUME, THEN_LEAVE]
const GAIT_WALK := "walk"
const GAIT_RUN := "run"
const GAITS := [GAIT_WALK, GAIT_RUN]

## Schrittarten – neue nur ANS ENDE (der Editor zählt Menüeinträge darüber)
const STEP_GO := "go"
const STEP_WAIT := "wait"
const STEP_PLACE_BOMB := "place_bomb"
const STEP_PICK_UP := "pick_up"
const STEP_DROP := "drop"
const STEP_POWER_OFF := "power_off"
const STEP_FACE := "face"
const STEP_LEAVE := "leave"
const STEP_KINDS := [STEP_GO, STEP_WAIT, STEP_PLACE_BOMB, STEP_PICK_UP, STEP_DROP, STEP_POWER_OFF, STEP_FACE, STEP_LEAVE]

## Ziele eines GO TO – in dieser Reihenfolge gelesen (steht von Hand mehr als eines darin, gewinnt das erste)
const TARGET_POS := "pos"
const TARGET_ZONE := "zone"
const TARGET_ITEM := "item"
const TARGET_OBJECT := "object"
const TARGET_UNIT := "unit"
const TARGET_KINDS := [TARGET_POS, TARGET_ZONE, TARGET_ITEM, TARGET_OBJECT, TARGET_UNIT]
## Wort im Prüfsatz ("GO TO: zone E5C1 was deleted")
const KIND_WORDS := {TARGET_ZONE: "zone", TARGET_ITEM: "item", TARGET_OBJECT: "object", TARGET_UNIT: "person"}

## PLACE BOMB: dieselben Ladungen wie die der Agenten (combat._lay_charge) – Zünder in Sekunden, Vorgabe wie dort.
## REMOTE EXPLOSIVE (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer Regel-Aktion
## zum Zünden.“): die Haftbombe aus remote_bombs.gd – an einen geparkten Wagen, an die Wand vor ihm oder auf den Boden. Sie hat
## KEINEN Zünder: "fuse" bleibt im Schritt stehen (Wechsel zurück auf HE behält ihn), gilt aber nicht. Hoch geht sie über die
## Regel-Aktion DETONATE BOMB (ACT_DETONATE), Beschuss oder eine Kette. Datenformat unverändert {"do": "place_bomb", "weapon"}.
## Neue Ladungen nur ANS ENDE (Index 0 ist die Vorgabe eines neuen Schritts).
const BOMB_WEAPONS := ["high_explosive", "ion_mine", "remote_explosive"]
const REMOTE_BOMB := "remote_explosive"
## Regel-Wörter der Remote (dieselben wie MissionData.ACT_DETONATE / COND_BOMB_ARMED – hier eigens, siehe Kopf)
const ACT_DETONATE := "detonate"
const COND_BOMB_ARMED := "bomb_armed"
const DEFAULT_FUSE := 10.0
const FUSE_MIN := 1.0
const FUSE_MAX := 600.0
## DROP: alles, was er trägt
const DROP_ALL := "all"
const DEFAULT_WAIT := 5.0

## Ein Zeichen je Schrittart für Listen und Schilder (Symbole, die Editor-Schrift und Label3D schon zeigen)
const STEP_ICONS := {STEP_GO: "▸", STEP_WAIT: "◷", STEP_PLACE_BOMB: "✹", STEP_PICK_UP: "▣", STEP_DROP: "▢",
	STEP_POWER_OFF: "⚡", STEP_FACE: "↻", STEP_LEAVE: "⇢"}


# ==============================================================================
#  VORGABEN
# ==============================================================================

static func new_set(id: String) -> Dictionary:
	return {"id": id, "name": "", "start": START_SCRIPT, "loop": false, "then": THEN_STAY, "steps": []}


## Neuer Schritt mit Vorgaben. GO TO bekommt ein LEERES Ziel – der Editor trägt es sofort ein (Klick auf die Karte, Zone …);
## von Hand ohne Ziel meldet die Prüfung es, statt still zum Ursprung zu laufen.
static func new_step(kind: String) -> Dictionary:
	var step := {"do": kind}
	match kind:
		STEP_GO:
			step["to"] = {}
			step["gait"] = GAIT_WALK
		STEP_WAIT:
			step["seconds"] = DEFAULT_WAIT
		STEP_PLACE_BOMB:
			step["weapon"] = BOMB_WEAPONS[0]
			step["fuse"] = DEFAULT_FUSE
		STEP_PICK_UP:
			step["item"] = ""
		STEP_DROP:
			step["item"] = DROP_ALL
		STEP_FACE:
			step["yaw"] = 0.0
	return step


## Ziel eines GO TO: ein Punkt der Karte (level wie überall: 0 = Straße/Erdgeschoss, n = Etage, floor_count = Dach; Keller
## im Speicher 28/29, in der Datei -1/-2 – siehe normalize / levels_to_file)
static func point_target(pos: Vector3, level: int) -> Dictionary:
	return {"pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)], "level": level}


## Ziel eines GO TO auf ein Ding der Mission (kind = TARGET_ZONE / ITEM / OBJECT / UNIT)
static func thing_target(kind: String, id: String) -> Dictionary:
	return {kind: id}


# ==============================================================================
#  LESEN
# ==============================================================================

## Befehlssätze einer Figur – das LEBENDE Array (zum Ändern) oder ein leeres, wenn sie keine hat
static func sets_of(unit: Dictionary) -> Array:
	var list: Variant = unit.get("orders", [])
	return list if list is Array else []


## Hat diese Figur mindestens einen Befehlssatz?
static func has_orders(unit: Dictionary) -> bool:
	for entry: Variant in sets_of(unit):
		if entry is Dictionary:
			return true
	return false


static func find_set(unit: Dictionary, set_id: String) -> Dictionary:
	for entry: Variant in sets_of(unit):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == set_id:
			return entry
	return {}


## Schritte eines Satzes – das lebende Array oder ein leeres
static func steps_of(order_set: Dictionary) -> Array:
	var list: Variant = order_set.get("steps", [])
	return list if list is Array else []


## Nächste freie Satz-Kennung: A, B, … Z, danach A2, B2 …
static func next_set_id(unit: Dictionary) -> String:
	var used := {}
	for entry: Variant in sets_of(unit):
		if entry is Dictionary:
			used[str((entry as Dictionary).get("id", ""))] = true
	for round_no in 9:
		for c in 26:
			var id := String.chr(65 + c) + ("" if round_no == 0 else str(round_no + 1))
			if not used.has(id):
				return id
	return "X%d" % used.size()


## Art eines GO TO-Ziels: TARGET_* – "" bei leerem oder kaputtem Ziel
static func target_kind(to: Variant) -> String:
	if not (to is Dictionary):
		return ""
	var t := to as Dictionary
	for key: String in TARGET_KINDS:
		if not t.has(key):
			continue
		if key == TARGET_POS:
			return key if t[key] is Array and (t[key] as Array).size() >= 3 else ""
		return key if str(t[key]) != "" else ""
	return ""


## Kennung des Dings hinter einem Ziel ("" bei einem Punkt)
static func target_id(to: Variant) -> String:
	var kind := target_kind(to)
	if kind == "" or kind == TARGET_POS:
		return ""
	return str((to as Dictionary)[kind])


## Ort eines Ziels in den Missionsdaten: {"pos": Vector3, "level": int} – {} wenn das Ding fehlt. Personen stehen hier an ihrem
## GESETZTEN Platz; im Spiel laufen sie weiter, der Runner fragt dort laufend nach.
static func target_point(data: Dictionary, to: Variant) -> Dictionary:
	var kind := target_kind(to)
	if kind == "":
		return {}
	if kind == TARGET_POS:
		var t := to as Dictionary
		return {"pos": _v3(t[TARGET_POS]), "level": int(_num(t.get("level", 0), 0.0))}
	var id := target_id(to)
	var entry := {}
	match kind:
		TARGET_ZONE:
			entry = _find(data, "zones", id)
		TARGET_ITEM:
			entry = _find(data, "items", id)
		TARGET_UNIT:
			entry = _find(data, "units", id)
		TARGET_OBJECT:
			entry = _find_object(data, id)
	if entry.is_empty():
		return {}
	return {"pos": _v3(entry.get("pos")), "level": int(_num(entry.get("level", 0), 0.0))}


## Wo die Person bei jedem Schritt eines Satzes steht: je Schritt {"pos": Vector3, "level": int, "moved": bool}. moved = der
## Schritt bringt sie an einen neuen Ort (GO TO; PICK UP – sie läuft erst zum Gegenstand). Anfang: ihr gesetzter Platz.
## Für Marker, Linien und den Fokus im Editor (LEAVE kennt sein Ziel erst im Spiel – der nächste Ausgang).
static func chain(data: Dictionary, unit: Dictionary, order_set: Dictionary) -> Array:
	var here: Dictionary = {"pos": _v3(unit.get("pos")), "level": int(_num(unit.get("level", 0), 0.0))}
	var out: Array = []
	for step: Variant in steps_of(order_set):
		var moved := false
		if step is Dictionary:
			var kind := str((step as Dictionary).get("do", ""))
			var point := {}
			if kind == STEP_GO:
				point = target_point(data, (step as Dictionary).get("to"))
			elif kind == STEP_PICK_UP:
				point = target_point(data, {TARGET_ITEM: str((step as Dictionary).get("item", ""))})
			if not point.is_empty():
				here = point
				moved = true
		out.append({"pos": here["pos"], "level": here["level"], "moved": moved})
	return out


## Regeln, die diesen Satz starten (Aktion "orders" für Figur und Satz) – in Regelreihenfolge
static func starters(data: Dictionary, unit_id: String, set_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rule: Variant in (data.get("rules", []) if data.get("rules") is Array else []):
		if not (rule is Dictionary):
			continue
		for action: Variant in ((rule as Dictionary).get("do", []) if (rule as Dictionary).get("do") is Array else []):
			if action is Dictionary and str((action as Dictionary).get("do", "")) == ACT_ORDERS \
					and str((action as Dictionary).get("unit", "")) == unit_id \
					and str((action as Dictionary).get("orders", "")) == set_id:
				out.append(rule)
				break
	return out


## REMOTE EXPLOSIVE: Heftet dieser Schritt eine Haftbombe an (PLACE BOMB mit BOMB_WEAPONS REMOTE_BOMB)?
static func is_remote_step(step: Variant) -> bool:
	return step is Dictionary and str((step as Dictionary).get("do", "")) == STEP_PLACE_BOMB \
		and str((step as Dictionary).get("weapon", "")) == REMOTE_BOMB


## Heftet diese Figur in irgendeinem ihrer Sätze eine REMOTE EXPLOSIVE an? (Spinnen nie – sie nehmen keine Befehle)
static func plants_remote(unit: Dictionary) -> bool:
	if _is_spider(unit):
		return false
	for order_set: Variant in sets_of(unit):
		if not (order_set is Dictionary):
			continue
		for step: Variant in steps_of(order_set):
			if is_remote_step(step):
				return true
	return false


## Legt sie irgendwo eine ZEITbombe (High Explosive, Ion Mine)? Nur für den Hinweis an DETONATE BOMB.
static func _plants_timed(unit: Dictionary) -> bool:
	for order_set: Variant in sets_of(unit):
		if not (order_set is Dictionary):
			continue
		for step: Variant in steps_of(order_set):
			if step is Dictionary and str((step as Dictionary).get("do", "")) == STEP_PLACE_BOMB and not is_remote_step(step):
				return true
	return false


## Kennungen aller Figuren, die eine REMOTE EXPLOSIVE anheften – in der Reihenfolge der Mission
static func remote_planters(data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if value is Dictionary and plants_remote(value):
			out.append(str((value as Dictionary).get("id", "")))
	return out


## Regeln mit DETONATE BOMB, die die Bomben dieser Figur zünden – genau ihre (unit) oder alle der Mission (unit "") –, in
## Regelreihenfolge
static func detonators(data: Dictionary, unit_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rule: Variant in (data.get("rules", []) if data.get("rules") is Array else []):
		if not (rule is Dictionary):
			continue
		for action: Variant in ((rule as Dictionary).get("do", []) if (rule as Dictionary).get("do") is Array else []):
			if not (action is Dictionary) or str((action as Dictionary).get("do", "")) != ACT_DETONATE:
				continue
			var who := str((action as Dictionary).get("unit", ""))
			if who == "" or who == unit_id:
				out.append(rule)
				break
	return out


## Wartet irgendeine Bedingung (Ziel, Niederlage, Regel) auf das ENDE dieses Satzes?
static func watched_done(data: Dictionary, unit_id: String, set_id: String) -> bool:
	for cond: Dictionary in _all_conditions(data):
		if str(cond.get("if", "")) == COND_ORDERS_DONE and str(cond.get("unit", "")) == unit_id \
				and str(cond.get("orders", "")) == set_id:
			return true
	return false


# ==============================================================================
#  LESBARE FORM
# ==============================================================================

## "A" bzw. mit Namen "A – ESCAPE PLAN"
static func set_label(order_set: Dictionary) -> String:
	var id := str(order_set.get("id", "?"))
	var name := str(order_set.get("name", "")).strip_edges()
	return id if name == "" else "%s – %s" % [id, name.to_upper()]


## Satz in der Regelsprache: "A" / "A (escape plan)" – kleiner als set_label, er steht mitten im Satz
static func set_ref(data: Dictionary, unit_id: String, set_id: String) -> String:
	var order_set := find_set(_find(data, "units", unit_id), set_id)
	var name := str(order_set.get("name", "")).strip_edges()
	var id := set_id if set_id != "" else "?"
	return id if name == "" else "%s (%s)" % [id, name.to_lower()]


## Ziel in Worten, Großbuchstaben: "ZONE ESCAPE", "ITEM C45E (BRIEFCASE)", "OBJECT 3F9A", "PERSON 5F75", "A POINT" –
## der Editor hängt beim Punkt den Ort an ("BLDG 7356 · FLOOR 3"), den nur er kennt
static func target_text(data: Dictionary, to: Variant) -> String:
	var id := target_id(to)
	match target_kind(to):
		TARGET_POS:
			return "A POINT"
		TARGET_ZONE:
			var zone := _find(data, "zones", id)
			return "ZONE " + (str(zone.get("name", id)).to_upper() if not zone.is_empty() else id + " (DELETED)")
		TARGET_ITEM:
			return "ITEM " + _item_words(data, id)
		TARGET_OBJECT:
			return ("OBJECT " + id) if not _find_object(data, id).is_empty() else "OBJECT %s (DELETED)" % id
		TARGET_UNIT:
			return ("PERSON " + id) if not _find(data, "units", id).is_empty() else "PERSON %s (DELETED)" % id
	return "NOWHERE (PICK A TARGET)"


## "C45E (BRIEFCASE)" – gelöscht "C45E (DELETED)", leer "?"
static func _item_words(data: Dictionary, id: String) -> String:
	if id == "":
		return "?"
	var item := _find(data, "items", id)
	if item.is_empty():
		return id + " (DELETED)"
	var thing := str(item.get("weapon", ""))
	var name := Cargo.display_name(thing) if Cargo.has(thing) else Weapons.display_name(thing)
	return "%s (%s)" % [id, name.to_upper()]


## Ein Schritt als Zeile in Großbuchstaben: "GO TO ZONE ESCAPE · RUN", "PLACE BOMB · HIGH EXPLOSIVE · 10 S"
static func step_text(data: Dictionary, step: Dictionary) -> String:
	match str(step.get("do", "")):
		STEP_GO:
			var text := "GO TO " + target_text(data, step.get("to"))
			return text + (" · RUN" if str(step.get("gait", GAIT_WALK)) == GAIT_RUN else "")
		STEP_WAIT:
			return "WAIT %s S" % _num_text(step.get("seconds", DEFAULT_WAIT))
		STEP_PLACE_BOMB:
			# Remote: kein Zünder – sie geht mit DETONATE BOMB hoch (die Sekunden stünden sonst irreführend dahinter)
			if is_remote_step(step):
				return "PLACE BOMB · %s" % bomb_name(REMOTE_BOMB)
			return "PLACE BOMB · %s · %s S" % [bomb_name(str(step.get("weapon", ""))),
				_num_text(step.get("fuse", DEFAULT_FUSE))]
		STEP_PICK_UP:
			return "PICK UP " + _item_words(data, str(step.get("item", ""))) + \
				(" · RUN" if str(step.get("gait", GAIT_WALK)) == GAIT_RUN else "")
		STEP_DROP:
			var what := str(step.get("item", DROP_ALL))
			return "DROP EVERYTHING HE CARRIES" if what == DROP_ALL or what == "" else "DROP " + _item_words(data, what)
		STEP_POWER_OFF:
			return "SWITCH OFF THE POWER"
		STEP_FACE:
			return "FACE %s°" % _num_text(step.get("yaw", 0.0))
		STEP_LEAVE:
			return "LEAVE THE MAP"
	return "UNKNOWN STEP '%s'" % str(step.get("do", ""))


## Name einer Ladung ("HIGH EXPLOSIVE", "ION MINE") – Unbekanntes bleibt als Kennung stehen (die Prüfung meldet es)
static func bomb_name(weapon: String) -> String:
	if Weapons.WEAPONS.has(weapon):
		return Weapons.display_name(weapon).to_upper()
	return ("'%s'" % weapon) if weapon != "" else "?"


## Was die Person mit Schritt n getan HAT – für ORDER STEP DONE ("5F75 placed the bomb (orders A, step 2)").
## Klein geschrieben wie die übrigen Sätze der Regelliste.
static func step_done_phrase(data: Dictionary, step: Dictionary) -> String:
	match str(step.get("do", "")):
		STEP_GO:
			return "reached " + target_text(data, step.get("to")).to_lower()
		STEP_WAIT:
			return "waited %ss" % _num_text(step.get("seconds", DEFAULT_WAIT))
		STEP_PLACE_BOMB:
			return "placed the bomb"
		STEP_PICK_UP:
			return "picked up item " + _item_words(data, str(step.get("item", ""))).to_lower()
		STEP_DROP:
			return "dropped what he carries"
		STEP_POWER_OFF:
			return "switched off the power"
		STEP_FACE:
			return "turned around"
		STEP_LEAVE:
			return "left the map"
	return "did a step"


## Bedingung ORDER STEP DONE in Worten, ohne die Person vorn: "placed the bomb (orders A, step 2)"
static func step_condition_text(data: Dictionary, cond: Dictionary) -> String:
	var unit_id := str(cond.get("unit", ""))
	var set_id := str(cond.get("orders", ""))
	var n := int(_num(cond.get("step", 1), 1.0))
	var steps := steps_of(find_set(_find(data, "units", unit_id), set_id))
	var phrase := "did step %d" % n
	if n >= 1 and n <= steps.size() and steps[n - 1] is Dictionary:
		phrase = step_done_phrase(data, steps[n - 1])
	# Nur die Kennung des Satzes: sein Name stünde in Klammern in Klammern ("orders A (courier run), step 2")
	return "%s (orders %s, step %d)" % [phrase, set_id if set_id != "" else "?", n]


# ==============================================================================
#  PRÜFEN
# ==============================================================================

## Probleme EINES Schritts: [[Text, "error" | "hint"], …] – Text ohne Ortsangabe (der Aufrufer setzt "5F75, orders A, step 3:"
## davor). Dieselbe Liste zeigt das Schrittformular des Editors.
static func step_problems(data: Dictionary, unit: Dictionary, order_set: Dictionary, index: int) -> Array:
	var out: Array = []
	var steps := steps_of(order_set)
	if index < 0 or index >= steps.size() or not (steps[index] is Dictionary):
		return out
	var step: Dictionary = steps[index]
	var unit_id := str(unit.get("id", ""))
	for i in index:
		if steps[i] is Dictionary and str((steps[i] as Dictionary).get("do", "")) == STEP_LEAVE:
			out.append(["this step never runs – he already left the map (LEAVE THE MAP is step %d)." % (i + 1), "hint"])
			break
	match str(step.get("do", "")):
		STEP_GO:
			var to: Variant = step.get("to")
			var kind := target_kind(to)
			if kind == "":
				out.append(["GO TO has no target – click a point on the map or choose a zone, item, object or person.", "error"])
			elif kind == TARGET_UNIT and target_id(to) == unit_id:
				out.append(["GO TO points at himself – choose another person.", "error"])
			elif target_point(data, to).is_empty():
				out.append(["GO TO: %s %s was deleted." % [str(KIND_WORDS.get(kind, kind)), target_id(to)], "error"])
			elif kind == TARGET_UNIT and _is_spider(_find(data, "units", target_id(to))):
				out.append(["GO TO a MILITIA SPIDER – it stands on roofs, he can't reach it. Pick a point instead.", "hint"])
		STEP_WAIT:
			if _num(step.get("seconds", 0.0), 0.0) <= 0.0:
				out.append(["WAIT 0 s does nothing.", "hint"])
		STEP_PLACE_BOMB:
			var weapon := str(step.get("weapon", ""))
			if not BOMB_WEAPONS.has(weapon):
				out.append(["PLACE BOMB needs HIGH EXPLOSIVE, ION MINE or REMOTE EXPLOSIVE (not %s)." % bomb_name(weapon), "error"])
			elif weapon == REMOTE_BOMB:
				# Ohne DETONATE BOMB haftet sie nur (Beschuss, Kette und Einsammeln gehen trotzdem) – fast immer vergessen
				if detonators(data, unit_id).is_empty():
					out.append(["nothing sets this REMOTE EXPLOSIVE off yet – + SET OFF WHEN ▾ (a rule with DETONATE BOMB). " +
						"Until then only a shot or another blast does.", "hint"])
				if bool(order_set.get("loop", false)):
					out.append(["these orders LOOP – he plants another REMOTE EXPLOSIVE every round (DETONATE BOMB sets off all " +
						"of them).", "hint"])
		STEP_PICK_UP:
			var item_id := str(step.get("item", ""))
			var item := _find(data, "items", item_id)
			if item_id == "":
				out.append(["PICK UP has no item chosen.", "error"])
			elif item.is_empty():
				out.append(["PICK UP: item %s was deleted." % item_id, "error"])
			elif not Cargo.has(str(item.get("weapon", ""))):
				out.append(["PICK UP: %s is a weapon – only mission items (briefcase, data core …) can be carried." %
					_item_words(data, item_id), "error"])
		STEP_DROP:
			var what := str(step.get("item", DROP_ALL))
			var picked := _picked_before(order_set, index)
			if what == DROP_ALL or what == "":
				if picked.is_empty():
					out.append(["DROP: he picks nothing up before this step – there is nothing to drop.", "hint"])
			elif not picked.has(what):
				out.append(["DROP: he never picks up %s before this step." % _item_words(data, what), "hint"])
		STEP_POWER_OFF, STEP_FACE, STEP_LEAVE:
			pass
		_:
			out.append(["unknown step '%s' – it is skipped." % str(step.get("do", "")), "error"])
	return out


## Gegenstände, die der Satz VOR Schritt index aufhebt (Kennungen)
static func _picked_before(order_set: Dictionary, index: int) -> Array:
	var out: Array = []
	var steps := steps_of(order_set)
	for i in mini(index, steps.size()):
		if steps[i] is Dictionary and str((steps[i] as Dictionary).get("do", "")) == STEP_PICK_UP:
			var id := str((steps[i] as Dictionary).get("item", ""))
			if id != "" and not out.has(id):
				out.append(id)
	return out


## Prüfung aller Befehle als Einträge der Missionsprüfung ({text, level, kind: "unit", id, …} wie
## MissionData.validate_entries). Zusätzlich "order_step" (Auswahl des Editors: der Klick springt zum Schritt) und – bei einem
## Satz, den nichts startet – "code" "orders_idle" mit "set" (Sofortlösung des Editors: AT MISSION START).
static func validate(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if not (value is Dictionary) or not (value as Dictionary).has("orders"):
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		var sets := sets_of(unit)
		if sets.is_empty():
			continue
		if _is_spider(unit):
			out.append({"text": "%s is a MILITIA SPIDER – it does not take orders (they are ignored)." % unit_id,
				"level": "error", "kind": "unit", "id": unit_id})
			continue
		var seen := {}
		for entry: Variant in sets:
			if not (entry is Dictionary):
				continue
			var order_set: Dictionary = entry
			var set_id := str(order_set.get("id", ""))
			var where := "%s, orders %s" % [unit_id, set_label(order_set)]
			if seen.has(set_id):
				out.append({"text": "%s: two order sets are called %s – rename one." % [unit_id, set_id], "level": "error",
					"kind": "unit", "id": unit_id})
			seen[set_id] = true
			var steps := steps_of(order_set)
			if steps.is_empty():
				out.append({"text": "%s have no steps – + STEP ▾ adds them." % _cap(where), "level": "error", "kind": "unit",
					"id": unit_id})
			for i in steps.size():
				for problem: Variant in step_problems(data, unit, order_set, i):
					out.append({"text": "%s, step %d: %s" % [_cap(where), i + 1, str(problem[0])], "level": str(problem[1]),
						"kind": "unit", "id": unit_id,
						"order_step": {"type": "order_step", "id": unit_id, "set": set_id, "index": i}})
			var at_start := str(order_set.get("start", START_SCRIPT)) == START_AT_START
			var started := not starters(data, unit_id, set_id).is_empty()
			if not at_start and not started and not steps.is_empty():
				out.append({"text": "%s never start – no rule runs them (set START: AT MISSION START or + START WHEN ▾)." %
					_cap(where), "level": "hint", "kind": "unit", "id": unit_id, "code": "orders_idle", "set": set_id})
			if bool(order_set.get("loop", false)) and watched_done(data, unit_id, set_id):
				out.append({"text": "%s repeat (LOOP) – FINISHED ORDERS never becomes true." % _cap(where), "level": "hint",
					"kind": "unit", "id": unit_id})
	return out


## Probleme einer Bedingung FINISHED ORDERS / ORDER STEP DONE: [[Text, Stufe], …] (der Aufrufer setzt den Ort davor)
static func condition_problems(cond: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var unit_id := str(cond.get("unit", ""))
	var unit := _find(data, "units", unit_id)
	if unit.is_empty():
		out.append(["no person with orders chosen (or it was deleted).", "error"])
		return out
	if _is_spider(unit):
		out.append(["%s is a MILITIA SPIDER – it takes no orders." % unit_id, "error"])
		return out
	var set_id := str(cond.get("orders", ""))
	var order_set := find_set(unit, set_id)
	if order_set.is_empty():
		out.append(["%s has no orders %s – make them in his form (ORDERS)." % [unit_id, set_id if set_id != "" else "?"],
			"error"])
		return out
	if str(cond.get("if", "")) == COND_ORDERS_STEP:
		var n := int(_num(cond.get("step", 1), 1.0))
		var count := steps_of(order_set).size()
		if n < 1 or n > count:
			out.append(["orders %s of %s have no step %d (they have %d)." % [set_id, unit_id, n, count], "error"])
	elif bool(order_set.get("loop", false)) and not bool(cond.get("not", false)):
		out.append(["orders %s of %s repeat (LOOP) – they never finish." % [set_id, unit_id], "hint"])
	return out


## Probleme einer Aktion DETONATE BOMB bzw. einer Bedingung BOMB IS ARMED ({unit}; "" = jede Bombe einer Missionsfigur):
## [[Text, Stufe], …] – der Aufrufer setzt den Ort davor. Gelöschte Person = Fehler; eine Person ohne REMOTE EXPLOSIVE in
## ihren Befehlen nur ein Hinweis (die Aktion täte nichts, die Bedingung bliebe falsch – vielleicht kommt der Schritt noch).
static func bomb_problems(entry: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var acting := str(entry.get("do", "")) == ACT_DETONATE
	var verb := "DETONATE BOMB" if acting else "BOMB IS ARMED"
	var effect := "it does nothing" if acting else "it stays false"
	var unit_id := str(entry.get("unit", ""))
	if unit_id == "":
		if remote_planters(data).is_empty():
			out.append(["%s (ANY MISSION BOMB): nobody plants a REMOTE EXPLOSIVE – %s. Give a person ORDERS with PLACE BOMB · " %
				[verb, effect] + "REMOTE EXPLOSIVE.", "hint"])
		return out
	var unit := _find(data, "units", unit_id)
	if unit.is_empty():
		out.append(["%s has no person chosen (or it was deleted)." % verb, "error"])
		return out
	if _is_spider(unit):
		out.append(["%s is a MILITIA SPIDER – it plants no bombs." % unit_id, "error"])
		return out
	if plants_remote(unit):
		return out
	if _plants_timed(unit):
		out.append(["%s: %s's PLACE BOMB is a timed charge that goes off by itself – %s. Choose BOMB: REMOTE EXPLOSIVE in his ORDERS." %
			[verb, unit_id, effect], "hint"])
	else:
		out.append(["%s: %s never plants a REMOTE EXPLOSIVE – %s. Add PLACE BOMB · REMOTE EXPLOSIVE to his ORDERS." %
			[verb, unit_id, effect], "hint"])
	return out


## Probleme einer Aktion RUN ORDERS / STOP ORDERS: [[Text, Stufe], …]
static func action_problems(action: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var unit_id := str(action.get("unit", ""))
	var unit := _find(data, "units", unit_id)
	var verb := "RUN ORDERS" if str(action.get("do", "")) == ACT_ORDERS else "STOP ORDERS"
	if unit.is_empty():
		out.append(["%s has no person chosen (or it was deleted)." % verb, "error"])
		return out
	if _is_spider(unit):
		out.append(["%s is a MILITIA SPIDER – it takes no orders." % unit_id, "error"])
		return out
	if str(action.get("do", "")) == ACT_ORDERS:
		var set_id := str(action.get("orders", ""))
		if find_set(unit, set_id).is_empty():
			out.append(["%s has no orders %s – make them in his form (ORDERS)." % [unit_id, set_id if set_id != "" else "?"],
				"error"])
	elif not has_orders(unit):
		out.append(["%s has no orders to stop." % unit_id, "hint"])
	return out


# ==============================================================================
#  VERWEISE (Löschwarnung, USED IN SCRIPT)
# ==============================================================================

## Schritte, die auf ein Ding zeigen: kind "zone" | "item" | "object" (auch Props) | "unit". Liefert [{text, unit, index}] –
## unit = Kennung der Figur mit den Befehlen, index = Nummer des Schritts (0-basiert).
static func references(data: Dictionary, kind: String, id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if id == "":
		return out
	if kind == "prop":
		kind = "object"
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if not (value is Dictionary):
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		for entry: Variant in sets_of(unit):
			if not (entry is Dictionary):
				continue
			var steps := steps_of(entry)
			for i in steps.size():
				if not (steps[i] is Dictionary):
					continue
				var step: Dictionary = steps[i]
				var uses := false
				match str(step.get("do", "")):
					STEP_GO:
						uses = target_kind(step.get("to")) == kind and target_id(step.get("to")) == id
					STEP_PICK_UP, STEP_DROP:
						uses = kind == "item" and str(step.get("item", "")) == id
				if uses:
					out.append({"text": "ORDERS %s OF %s – STEP %d: %s" % [str((entry as Dictionary).get("id", "")), unit_id,
						i + 1, step_text(data, step)], "unit": unit_id, "index": i})
	return out


# ==============================================================================
#  LADEN (MissionData.normalize)
# ==============================================================================

## Felder auffüllen, Zahlen zurechtrücken (JSON: level 2 kommt als 2.0) – NUR, wenn die Figur "orders" hat. Unbekannte
## Schrittarten (neuere Datei) bleiben, wie sie sind; die Prüfung nennt sie.
static func normalize(unit: Dictionary) -> void:
	if not unit.has("orders"):
		return
	var raw: Variant = unit["orders"]
	var sets: Array = []
	var used := {}
	for entry: Variant in (raw if raw is Array else []):
		if not (entry is Dictionary):
			continue
		var order_set: Dictionary = entry
		_fill(order_set, new_set(""))
		var id := str(order_set["id"]).strip_edges()
		if id == "" or used.has(id):
			id = _free_id(used)
		used[id] = true
		order_set["id"] = id
		order_set["name"] = str(order_set["name"]) if order_set["name"] != null else ""
		var start := str(order_set["start"])
		order_set["start"] = start if STARTS.has(start) else START_SCRIPT
		order_set["loop"] = _flag(order_set["loop"])
		var then := str(order_set["then"])
		order_set["then"] = then if THENS.has(then) else THEN_STAY
		var steps: Array = []
		for step: Variant in (order_set["steps"] if order_set["steps"] is Array else []):
			if step is Dictionary:
				_normalize_step(step)
				steps.append(step)
		order_set["steps"] = steps
		sets.append(order_set)
	unit["orders"] = sets


static func _normalize_step(step: Dictionary) -> void:
	var kind := str(step.get("do", ""))
	if not STEP_KINDS.has(kind):
		return
	_fill(step, new_step(kind))
	match kind:
		STEP_GO:
			step["to"] = _clean_target(step["to"])
			var gait := str(step["gait"])
			step["gait"] = gait if GAITS.has(gait) else GAIT_WALK
		STEP_WAIT:
			step["seconds"] = maxf(_num(step["seconds"], DEFAULT_WAIT), 0.0)
		STEP_PLACE_BOMB:
			step["weapon"] = str(step["weapon"])
			step["fuse"] = clampf(_num(step["fuse"], DEFAULT_FUSE), FUSE_MIN, FUSE_MAX)
		STEP_PICK_UP:
			step["item"] = str(step["item"]) if step["item"] != null else ""
		STEP_DROP:
			var what := str(step["item"]) if step["item"] != null else ""
			step["item"] = what if what != "" else DROP_ALL
		STEP_FACE:
			step["yaw"] = _num(step["yaw"], 0.0)


## Ziel säubern: genau EIN Schlüssel (der erste aus TARGET_KINDS), Punkt als [x, y, z] mit ganzzahliger Etage. Kaputt = {}.
static func _clean_target(to: Variant) -> Dictionary:
	var kind := target_kind(to)
	if kind == "":
		return {}
	if kind == TARGET_POS:
		var t := to as Dictionary
		# KELLER: -1/-2 aus der Datei werden 28/29 (idempotent – ein schon interner Wert bleibt)
		return point_target(_v3(t[TARGET_POS]), Levels.from_public(int(_num(t.get("level", 0), 0.0))))
	return {kind: target_id(to)}


## KELLER: Zielt ein GO TO dieser Figur auf eine interne Kellerebene (28/29)? MissionData.save_file braucht dann eine Kopie.
static func uses_basements(unit: Dictionary) -> bool:
	for to: Dictionary in _point_targets(unit):
		if Levels.is_basement(int(_num(to.get("level", 0), 0.0))):
			return true
	return false


## KELLER: Zielebenen der Befehle -> Platte (-1/-2), in place – nur auf der Kopie aus MissionData.save_file.
static func levels_to_file(unit: Dictionary) -> void:
	for to: Dictionary in _point_targets(unit):
		to["level"] = Levels.to_public(int(_num(to.get("level", 0), 0.0)))


## Alle Punkt-Ziele ({pos, level}) der GO-TO-Schritte einer Figur – die lebenden Dictionaries
static func _point_targets(unit: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for order_set: Variant in sets_of(unit):
		if not (order_set is Dictionary):
			continue
		for step: Variant in steps_of(order_set):
			if not (step is Dictionary) or str((step as Dictionary).get("do", "")) != STEP_GO:
				continue
			var to: Variant = (step as Dictionary).get("to")
			if to is Dictionary and (to as Dictionary).has(TARGET_POS):
				out.append(to as Dictionary)
	return out


# ==============================================================================
#  HILFEN (ohne mission_data.gd – siehe Kopf)
# ==============================================================================

static func _find(data: Dictionary, list_key: String, id: String) -> Dictionary:
	if id == "":
		return {}
	var list: Variant = data.get(list_key, [])
	for entry: Variant in (list if list is Array else []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == id:
			return entry
	return {}


## Objekt hinter einer Kennung: city.objects, dann city.props (wie MissionData.find_object)
static func _find_object(data: Dictionary, id: String) -> Dictionary:
	if id == "":
		return {}
	var city: Variant = data.get("city", {})
	if not (city is Dictionary):
		return {}
	for key: String in ["objects", "props"]:
		var list: Variant = (city as Dictionary).get(key, [])
		for entry: Variant in (list if list is Array else []):
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == id:
				return entry
	return {}


static func _is_spider(unit: Dictionary) -> bool:
	return str(unit.get("kind", "person")) == "spider"


## Jede Bedingung der Mission (Ziele, Niederlage, Regeln)
static func _all_conditions(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lists: Array = [data.get("fail", [])]
	for key: String in ["objectives", "rules"]:
		var owners: Variant = data.get(key, [])
		for owner: Variant in (owners if owners is Array else []):
			if owner is Dictionary:
				lists.append((owner as Dictionary).get("when", []))
	for list: Variant in lists:
		for cond: Variant in (list if list is Array else []):
			if cond is Dictionary:
				out.append(cond)
	return out


static func _v3(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		return Vector3(_num(value[0], 0.0), _num(value[1], 0.0), _num(value[2], 0.0))
	if value is Vector3:
		return value
	return Vector3.ZERO


## Zahl eines Felds (JSON: float; von Hand vielleicht Text oder null) – sonst fallback
static func _num(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return (value as String).to_float()
	return fallback


static func _flag(value: Variant) -> bool:
	if value is bool:
		return value
	if value is float or value is int:
		return float(value) != 0.0
	return false


## Zahl im Satz: ganze ohne ".0"
static func _num_text(value: Variant) -> String:
	var v := _num(value, 0.0)
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(snappedf(v, 0.1))


static func _fill(target: Dictionary, defaults: Dictionary) -> void:
	for key: String in defaults:
		if not target.has(key):
			target[key] = defaults[key]


static func _free_id(used: Dictionary) -> String:
	for c in 26:
		var id := String.chr(65 + c)
		if not used.has(id):
			return id
	return "X%d" % used.size()


static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1) if text != "" else text
