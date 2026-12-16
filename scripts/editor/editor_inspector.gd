extends RefCounted
## editor_inspector.gd – Das Formular rechts im Missionseditor, Reiter INSPECT: Eigenschaften der Auswahl (Figur,
## Agent, Wegpunkt, Waffe, Zone, Kameraeinstellung, Block, Haus …) und, wenn nichts gewählt ist, die Checkliste
## „BUILD YOUR MISSION“. Die Reiter SCRIPT und MISSION baut editor_script_panel.gd.
##
## Jede Änderung läuft über editor.edit(bezeichnung, änderung): Das legt einen Rückgängig-Schritt an, ändert die
## Daten und zeichnet die Marker neu. Die Formulare werden nach Rückgängig/Wiederholen komplett neu gebaut – die
## Callables hier halten Verweise auf die LEBENDEN Dictionaries der Mission.
##
## INSPECT spricht in Orten und Etagen statt in Koordinaten („BLDG 7356 · FLOOR 3“), zeigt, wo das Skript ein
## Ding benutzt, und bietet Ein-Klick-Vorlagen dafür an. Die Skript-Vorlagen und die Prüfung je Ding liefert
## das Skriptfeld (editor_script_panel.gd, editor.ui.script_panel) – fehlt es, bleiben diese Knöpfe weg.
##
## EREIGNISSE in zwei Klicks: Ding wählen → „+ WHEN TOUCHED ▾“ (bzw. DESTROYED, HIT, ENTERS, DIES, TAKEN) → Reaktion
## wählen – das Skriptfeld legt die ganze Regel an (add_reaction_rule) und zeigt sie. „+ MOVE THIS WHEN ▾“ macht aus
## einem Objekt ein Tor (add_gate_rule); das Ziel der Bewegung ist ein eigener Geist in der Stadt (Auswahl "pose",
## Formular _pose_form).

const Names = preload("res://scripts/data/names.gd")
const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
## Inventar-Zeile der Agenten (kit_info: Belegung des Rasters – 8 x 4 ohne Brust-Mod bis 10 x 8 – und Gewicht) – dieselbe
## Rechnung wie im Briefing
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const Districts = preload("res://scripts/data/districts.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const EditorMarkers = preload("res://scripts/editor/editor_markers.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")
const EditorRoads = preload("res://scripts/editor/editor_roads.gd")
const EditorAudioField = preload("res://scripts/editor/editor_audio_field.gd")
const SwarsObjectPhysics = preload("res://scripts/data/swars_object_physics.gd")
const Levels = preload("res://scripts/world/levels.gd")

## PHYSICS eines Original-Objekts (city.objects[].physics) – AUTO zeigt dazu, was der Katalog daraus macht
const PHYSICS_ITEMS := [["loose", "LOOSE – pushed around (crates)", "A light body: agents, cars and blasts shove it"],
	["static", "STATIC – solid, never moves", "Stands fixed – blasts can still destroy it"],
	["walkable", "WALKABLE – walk on top", "Agents walk on top and underneath (bridge, ramp, platform)"]]
const EASE_ITEMS := [["smooth", "SMOOTH – starts and stops gently"], ["linear", "LINEAR – even speed (lift, conveyor)"]]

## Freie Karte: Auswahl für Laternen, Türseite, Dach, Zentrale und Blockfüllung
const LAMP_ITEMS := [[0.0, "OFF"], [20.0, "EVERY 20 M"], [30.0, "EVERY 30 M"], [40.0, "EVERY 40 M"]]
const DOOR_ITEMS := [[0, "FRONT (+Z)"], [1, "RIGHT (+X)"], [2, "BACK (−Z)"], [3, "LEFT (−X)"]]
const ROOF_ITEMS := [["auto", "AUTO"], ["walkable", "WALKABLE ROOF"], ["none", "NO ROOF ACCESS"]]
## Keller eines Hauses der freien Karte (house.basement; "auto" = Feld fehlt, die Stadtregel entscheidet)
const BASEMENT_ITEMS := [["auto", "AUTO"], [0, "NONE"], [1, "1 – BASEMENT 1"], [2, "2 – BASEMENTS 1 + 2"]]
## Straßentüren eines Hauses der freien Karte (house.sealed)
const SEALED_ITEMS := [["open", "ALL OPEN"], ["all", "ALL SEALED – TUNNEL / ENTRANCE / BRIDGE ONLY",
	"No street door: agents and people get in only through a tunnel, a street entrance or a bridge"]]
const FACTION_ITEMS := [["", "NONE – ordinary house"], ["police", "POLICE HQ"], ["church", "CHURCH HQ"],
	["militia", "MILITIA HQ"], ["unguided", "UNGUIDED HQ"], ["syndicate", "SYNDICATE HQ"]]
const FILL_ITEMS := [["paved", "PAVED", "Slabs like a sidewalk – pedestrians walk here"],
	["ground", "BARE GROUND", "The map's open ground (concrete, dirt …)"], ["grass", "GRASS", "A lawn"],
	["auto", "AUTO", "Enclosed blocks paved, everything outside bare ground"]]

const ROLES := [
	["soldier", "MILITIA SOLDIER"], ["police", "POLICE OFFICER"], ["punk", "UNGUIDED PUNK"],
	["zealot", "CHURCH ZEALOT"], ["priest", "CHURCH PRIEST"], ["rival_agent", "RIVAL AGENT"],
	["civilian", "CIVILIAN"], ["doctor", "SCIENTIST"], ["hostess", "HOSTESS"],
]
const TEAM_ITEMS := [["hostile", "HOSTILE – attacks on sight"], ["neutral", "NEUTRAL – acts like its role"],
	["civilian", "CIVILIAN – never fights"]]
const BEHAVIOR_ITEMS := [["guard", "GUARD – holds position"], ["patrol", "PATROL – walks waypoints"],
	["wander", "WANDER – strolls around"]]
const SPAWN_ITEMS := [["start", "AT MISSION START"], ["script", "BY SCRIPT (spawn action)"]]
## MILITIA SPIDER (kind "spider"): Name und Bewaffnung in jeder Anzeige, eigene Auswahltexte (die Wörter der Figuren –
## „holds position“, „strolls around“ – passen auf eine 25-m-Maschine nicht), und der Satz, was sie kann
const SPIDER_NAME := "MILITIA SPIDER"
const SPIDER_WEAPON_TEXT := "PULSE LASER ×4"
const SPIDER_TEAM_ITEMS := [["hostile", "HOSTILE – attacks on sight"], ["neutral", "NEUTRAL – fights only when attacked"]]
const SPIDER_BEHAVIOR_ITEMS := [["guard", "GUARD – stands over its spot"], ["patrol", "PATROL – walks its route over the roofs"],
	["wander", "WANDER – roams up to 70 m around"]]
const SPIDER_ABOUT := "Walks over roofs and up walls – its legs span the street canyons. Fires 4 pulse lasers at up to " + \
	"4 targets at once. Heavily armoured, but WEAK ON TOP – hit it from above (roofs)."
const PATROL_ITEMS := [["loop", "LOOP 1-2-3-1"], ["pingpong", "PING-PONG 1-2-3-2-1"], ["once", "ONCE, THEN STAY"]]
## POLIZEIFAHRZEUG (kind "police_vehicle", Werkzeug POLICE): Art, Verhalten je Art (die Flugstreife steht nie), Seite, und je
## Art ein Satz, was sie kann – die Besatzung entscheidet SELBST, ob sie drinbleibt und schießt oder aussteigt (Nutzer
## 2026-10-21: „sie können aber auch in den autos bleiben und von da schießen. das müssen sie selbst entscheiden“).
const VEHICLE_ITEMS := [
	["car", "PATROL CAR – 1 to 4 officers", "The ordinary police car (SW model #08) – drives on the street"],
	["van", "POLICE VAN – up to 8 officers", "The big police van (SW model #09) – street only, too tall for the skywalks"],
	["flyer", "AIR PATROL – flying, 1 to 4 officers", "The flying patrol car – lands on the street to let its crew out"]]
const VEHICLE_BEHAVIOR_ITEMS := [["parked", "PARKED – stands here, crew inside"],
	["patrol", "PATROL – drives with the city traffic"], ["respond", "RESPOND – waits, comes on ALARM"]]
const FLYER_BEHAVIOR_ITEMS := [["patrol", "PATROL – flies the city patrol"],
	["respond", "RESPOND – patrols, comes on ALARM"]]
const VEHICLE_TEAM_ITEMS := [["neutral", "CITY POLICE – WANTED agents and shooters"],
	["hostile", "HOSTILE – attacks the squad on sight"]]
const VEHICLE_ABOUT := {
	"car": "A patrol car with its crew. Fights from the windows or gets out – the officers decide themselves " +
		"(far away and in sight: stay and shoot; close, inside a building or out of sight: get out; rockets or fire: everybody out).",
	"van": "A police van with up to 8 officers – street only. Shoots from the windows and the rear door, or unloads " +
		"its crew to storm a building. The driver stays while it can drive.",
	"flyer": "A flying patrol car. Shoots from the air (belly gun, side doors) or lands on the street to let its crew " +
		"out – the officers decide themselves. Starts at the nearest crossing.",
}
const VEHICLE_CREW_TIP := "How many officers sit in it. Nobody gets out until they decide to: far away and in sight they " + \
	"stay and shoot from the windows, close or with the target inside they get out (the driver stays while it can drive). " + \
	"Destroying the vehicle kills everybody inside."
const ARCHETYPE_ITEMS := [["", "AUTO (RANDOM)"], ["solitaer", "HIGH-RISE"], ["tuerme", "TWIN TOWERS"],
	["blockrand", "PERIMETER BLOCK"], ["zeilen", "ROW HOUSES"], ["hallen", "WAREHOUSES"], ["gruen", "PARK"],
	["wasser", "WATER PLAZA"], ["parkplatz", "PARKING LOT"], ["platz", "OPEN PLAZA"]]
## Blickrichtung in Worten, je 45°: yaw 0 = Norden (oben in der Draufsicht), 90 = Westen, 270 = Osten – dieselbe
## Tabelle wie am Platzierungszeiger (mission_editor), damit Zeiger und Formular dasselbe Wort sagen.
const COMPASS := ["NORTH", "NORTH-WEST", "WEST", "SOUTH-WEST", "SOUTH", "SOUTH-EAST", "EAST", "NORTH-EAST"]
## Englische Mehrzahlen, die nicht auf -s enden (plural())
const _PLURAL_IRREGULAR := {"person": "people", "man": "men", "woman": "women", "child": "children"}
## Die Beispielmission, die ein leerer Editor anbietet
const EXAMPLE_MISSION := "ec01_welcome_to_eurocorp.json"

var editor


func _init(mission_editor) -> void:
	editor = mission_editor


static func clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## Waffen für Auswahllisten. grouped: mit Überschriften WEAPONS / EQUIPMENT (Form.SEP) und der Beschreibung als
## Tooltip je Eintrag – die Schlüssel im Katalog sind deutsch ("waffe" / "ausrüstung"), die Anzeige englisch.
## with_cargo (nur mit grouped): Gruppe MISSION ITEMS (Koffer, Datenkern … aus cargo.gd) zuerst – NUR für Dinge, die
## am Boden liegen (Formular der Waffe am Boden, Werkzeug ITEM). Ausrüstung von Agenten und Personen, GIVE und die
## Waffenkammer bekommen sie nie: Ein Koffer ist keine Waffe (Nutzer 2026-10-12, Koffer aus der Zentrale stehlen).
static func weapon_items(with_none := true, grouped := false, with_cargo := false) -> Array:
	var items: Array = []
	if with_none:
		items.append(["", "UNARMED"])
	if not grouped:
		for id: String in Weapons.ordered():
			items.append([id, Weapons.display_name(id).to_upper()])
		return items
	if with_cargo:
		items.append([Form.SEP, "MISSION ITEMS"])
		for id: String in Cargo.ids():
			items.append([id, Cargo.display_name(id).to_upper(), Cargo.description(id)])
	for group: Array in [[true, "WEAPONS"], [false, "EQUIPMENT"]]:
		items.append([Form.SEP, group[1]])
		for id: String in Weapons.ordered():
			var is_weapon := String(Weapons.WEAPONS[id].get("kind", "")) == "waffe"
			if is_weapon == bool(group[0]):
				items.append([id, Weapons.display_name(id).to_upper(), Weapons.description(id)])
	return items


static func role_name(role: String) -> String:
	for item: Array in ROLES:
		if item[0] == role:
			return item[1]
	return role.to_upper()


## DER Name einer gesetzten Einheit für jede Anzeige (Listen, Objektliste, Etagenleiste, Minikarte, Skript): die Rolle –
## bei einer Spinne MILITIA SPIDER (ihre Rolle "soldier" ist nur die Fraktion, „MILITIA SOLDIER“ wäre falsch)
static func unit_name(unit: Dictionary) -> String:
	if MissionData.is_spider(unit):
		return SPIDER_NAME
	if MissionData.is_police_vehicle(unit):
		return MissionData.vehicle_name(unit)
	return role_name(String(unit.get("role", "")))


## Bewaffnung einer Einheit in Worten: „UZI“, „UNARMED“ – die Spinne „PULSE LASER ×4“
static func unit_weapon(unit: Dictionary) -> String:
	if MissionData.is_spider(unit):
		return SPIDER_WEAPON_TEXT
	if MissionData.is_police_vehicle(unit):
		var crew := MissionData.crew_of(unit)
		return "CREW %d" % crew
	var weapon := String(unit.get("weapon", ""))
	return Weapons.display_name(weapon).to_upper() if weapon != "" else "UNARMED"


## Ist dieses Ding am Boden (items[]) ein Missionsgegenstand (Koffer, Datenkern …) statt einer Waffe? Dieselbe
## Frage wie MissionData.is_cargo_item – hier direkt über cargo.gd, damit Formular und Werkzeug nur den Katalog brauchen.
static func is_cargo(item: Dictionary) -> bool:
	return Cargo.has(String(item.get("weapon", "")))


## Zahl mit Wort in richtiger Einzahl/Mehrzahl: plural(1, "weapon") = "1 weapon", plural(3, "person") =
## "3 people". Groß-/Kleinschreibung folgt dem übergebenen Wort ("ZONE" → "2 ZONES").
static func plural(n: int, word: String) -> String:
	if n == 1 or word == "":
		return "%d %s" % [n, word]
	var upper := word != word.to_lower() and word == word.to_upper()
	var low := word.to_lower()
	var many := ""
	if _PLURAL_IRREGULAR.has(low):
		many = String(_PLURAL_IRREGULAR[low])
		many = many.to_upper() if upper else many
	elif low.length() > 1 and low.ends_with("y") and not "aeiou".contains(low[low.length() - 2]):
		many = word.left(-1) + ("IES" if upper else "ies")
	elif low.ends_with("s") or low.ends_with("x") or low.ends_with("ch") or low.ends_with("sh"):
		many = word + ("ES" if upper else "es")
	else:
		many = word + ("S" if upper else "s")
	return "%d %s" % [n, many]


## Himmelsrichtung zu einem Blickwinkel (Grad)
static func compass(yaw: float) -> String:
	return COMPASS[posmod(roundi(yaw / 45.0), 8)]


func _unit_items(prefix: Array = []) -> Array:
	var items: Array = prefix.duplicate()
	for unit: Dictionary in editor.data["units"]:
		items.append([String(unit["id"]), "%s  %s" % [unit["id"], unit_name(unit)]])
	return items


## Ort in Worten statt Koordinaten: „BLDG 7356 · FLOOR 3“, „STREET“ (die Zahlen stehen in der Statuszeile)
func _pos_text(pos: Variant, level: int) -> String:
	return editor.world.place_text(MissionData.v3(pos), level)


# ==============================================================================
#  HELFER: Skriptfeld, Verweise, Probleme, Listen
# ==============================================================================

## Das Skriptfeld (SCRIPT-/MISSION-Reiter, editor_script_panel.gd) – null nur vor dem Aufbau der Oberfläche
func _script_panel():
	if editor.ui == null:
		return null
	return editor.ui.get("script_panel")


## Eine Vorlage des Skriptfelds aufrufen (add_kill_objective …). Das Feld wird erst beim Klick geholt: Die
## Knöpfe leben länger als ein Neuaufbau der Oberfläche.
func _panel_call(method: String, args: Array) -> void:
	var panel = _script_panel()
	if panel != null:
		panel.callv(method, args)


## Verweise des Skripts auf dieses Ding: [{text, where, id, index}] – where = objective | fail | rule
func _references(kind: String, id: String) -> Array:
	return MissionData.references(editor.data, kind, id)


## Fehlerzeilen der Missionsprüfung (mit Weltprüfung, wenn das Skriptfeld da ist)
func _error_texts() -> Array:
	var panel = _script_panel()
	if panel != null:
		return panel.error_texts()
	return MissionData.validate(editor.data)


## Element in einer Liste um delta verschieben (▲ / ▼) – ein Rückgängig-Schritt
func _move_in(list: Array, index: int, delta: int, label: String) -> void:
	var to := index + delta
	if index < 0 or index >= list.size() or to < 0 or to >= list.size():
		return
	editor.edit(label, func() -> void:
		var item: Variant = list[index]
		list.remove_at(index)
		list.insert(to, item))


## ▲ / ▼ für Zeile index einer Liste; ▲ auf der ersten und ▼ auf der letzten sind gesperrt
func _order_buttons(parent: Control, list: Array, index: int, label: String, up_tip: String, down_tip: String,
		after := Callable()) -> void:
	var move := func(delta: int) -> void:
		_move_in(list, index, delta, label)
		if after.is_valid():
			after.call(index + delta)
	var up := Form.button(parent, "▲", move.bind(-1), up_tip)
	up.disabled = index <= 0
	var down := Form.button(parent, "▼", move.bind(1), down_tip)
	down.disabled = index >= list.size() - 1


## Rotes ✕ (Löschen) mit Tooltip, der sagt, WAS gelöscht wird
func _delete_button(parent: Control, on_press: Callable, tooltip: String) -> Button:
	var b := Form.button(parent, "✕", on_press, tooltip)
	b.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	b.add_theme_color_override("font_hover_color", EditorTheme.COL_HOSTILE.lightened(0.3))
	return b


## Probleme dieses Dings aus der Missionsprüfung (script_panel.object_problems) – oben im Formular, damit man
## sie sieht, ohne zu rollen. Fehler rot, Hinweise gedämpft; mit Knopf, wenn es eine Ein-Klick-Lösung gibt.
func _problems(box: VBoxContainer, kind: String, id: String) -> void:
	var panel = _script_panel()
	if panel == null:
		return
	var list: Array = panel.object_problems(kind, id)
	if list.is_empty():
		return
	var errors := 0
	for problem: Dictionary in list:
		if String(problem.get("level", "error")) == "error":
			errors += 1
	var card := Form.card(box, EditorTheme.COL_HOSTILE.darkened(0.2) if errors > 0 else EditorTheme.COL_PANEL_EDGE)
	for problem: Dictionary in list:
		var error := String(problem.get("level", "error")) == "error"
		Form.note(card, ("⚠ " if error else "· ") + String(problem.get("text", "")),
			EditorTheme.COL_HOSTILE if error else EditorTheme.COL_DIM)
		var fix: Variant = problem.get("fix")
		var fix_text := String(problem.get("fix_text", ""))
		if fix is Callable and (fix as Callable).is_valid() and fix_text != "":
			var bar := HBoxContainer.new()
			card.add_child(bar)
			Form.button(bar, fix_text, fix)


## USED IN SCRIPT: jeder Verweis ein Knopf, der die Stelle im SCRIPT-Reiter zeigt (aufgeklappt, aufblitzend)
func _script_section(box: VBoxContainer, kind: String, id: String) -> void:
	Form.separator(box)
	Form.heading(box, "USED IN SCRIPT")
	var refs := _references(kind, id)
	if refs.is_empty():
		Form.note(box, "Not used in the script yet.")
	for ref: Dictionary in refs:
		var where := String(ref.get("where", ""))
		var ref_id := String(ref.get("id", ""))
		var open_ref := func() -> void:
			var panel = _script_panel()
			if panel != null:
				panel.reveal(where, ref_id)
			else:
				editor.ui.show_script(true)
		Form.link(box, "→ " + String(ref.get("text", "")), open_ref, EditorTheme.COL_CYAN, "Show it in the SCRIPT tab")


## Die BRIEFING-Tafel (Reiter BRIEFING, editor_briefing_panel.gd) – null, solange die Oberfläche sie nicht hat
func _briefing_panel():
	if editor.ui == null:
		return null
	return editor.ui.get("briefing_panel")


## Eine Aktion der BRIEFING-Tafel (add_dossier, add_marker, reveal). Die Tafel wird erst beim Klick geholt – die
## Knöpfe leben länger als ein Neuaufbau der Oberfläche (wie _panel_call).
func _briefing_call(method: String, args: Array) -> void:
	var panel = _briefing_panel()
	if panel != null and panel.has_method(method):
		panel.callv(method, args)


## Erster Eintrag in brief.dossiers / brief.markers, der dieses Ding nennt – {} ohne
func _brief_entry(list_key: String, thing_id: String) -> Dictionary:
	var brief: Variant = editor.data.get("brief")
	var list: Variant = (brief as Dictionary).get(list_key, []) if brief is Dictionary else []
	if list is Array:
		for entry: Variant in list:
			if entry is Dictionary and str((entry as Dictionary).get("thing", "")) == thing_id:
				return entry
	return {}


## BRIEFING: Zielakte (Dossier) und Marker auf der Lagekarte für dieses Ding – zwei Klicks vom Ding zur Akte, statt im
## BRIEFING-Reiter das Ding aus einer Liste zu suchen. Die Tafel legt den Eintrag an (ein Rückgängig-Schritt), wechselt
## in den Reiter und klappt ihn auf. Gibt es schon eine Akte bzw. einen Marker, öffnet der Knopf den vorhandenen statt
## einen zweiten anzulegen (zwei Akten über dieselbe Wache verwirren nur). Ziele der Mission bekommen im Briefing ohnehin
## eine automatische Akte – das sagt der Hinweis, damit niemand meint, ohne eigene Akte fehle das Ziel.
## Ohne BRIEFING-Tafel bleibt der Abschnitt weg (wie die Skript-Vorlagen ohne Skriptfeld).
func _briefing_section(box: VBoxContainer, kind: String, id: String) -> void:
	if _briefing_panel() == null:
		return
	Form.separator(box)
	Form.heading(box, "BRIEFING")
	var dossier := _brief_entry("dossiers", id)
	var marker := _brief_entry("markers", id)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var b: Button
	if dossier.is_empty():
		b = Form.button(bar, "+ DOSSIER", func() -> void: _briefing_call("add_dossier", [id]),
			"Write a target file on %s for the mission briefing: your own text and an intel photo – the player reads it before the mission" % id)
	else:
		var dossier_id := String(dossier.get("id", ""))
		b = Form.button(bar, "▣ OPEN DOSSIER", func() -> void: _briefing_call("reveal", [dossier_id]),
			"%s already has a target file – show it in the BRIEFING tab" % id)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if marker.is_empty():
		b = Form.button(bar, "+ MAP MARKER", func() -> void: _briefing_call("add_marker", [id]),
			"Mark %s on the briefing's tactical map – the marker follows it when you move it" % id)
	else:
		var marker_id := String(marker.get("id", ""))
		b = Form.button(bar, "◎ SHOW MARKER", func() -> void: _briefing_call("reveal", [marker_id]),
			"%s is already marked on the briefing map – show the marker in the BRIEFING tab" % id)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not dossier.is_empty():
		return
	var target := false
	for ref: Dictionary in _references(kind, id):
		if String(ref.get("where", "")) == "objective":
			target = true
			break
	if target:
		Form.note(box, "Objective target: the briefing already shows an automatic file on it. + DOSSIER adds your own text and photo.")
	elif marker.is_empty():
		Form.note(box, "The player doesn't see it in the briefing yet – + DOSSIER adds a target file, + MAP MARKER a mark on the map.")


## Knopfraster für Skript-Vorlagen (zwei Spalten: vier Knöpfe nebeneinander passen nicht in die Spalte)
func _preset_grid(box: VBoxContainer) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	return grid


func _preset(parent: Control, text: String, method: String, args: Array, tooltip: String) -> Button:
	var b := Form.button(parent, text, func() -> void: _panel_call(method, args), tooltip)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Einträge einer Liste des Skriptfelds (reaction_items / trigger_items: [[Text, Tooltip], …], Index = Kennung) –
## leer, wenn das Skriptfeld sie (noch) nicht hat: dann fehlt nur das Menü, das Formular bleibt benutzbar
func _panel_items(method: String) -> Array:
	var panel = _script_panel()
	if panel == null or not panel.has_method(method):
		return []
	var items: Variant = panel.call(method)
	return items if items is Array else []


## Aufklappmenü „… ▾“ aus [[Text, Tooltip], …]; on_pick bekommt den Index
func _menu(parent: Control, text: String, items: Array, on_pick: Callable, tooltip: String) -> MenuButton:
	var m := MenuButton.new()
	m.text = text
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.tooltip_text = tooltip
	var popup := m.get_popup()
	_fill_popup(popup, items)
	popup.id_pressed.connect(func(id: int) -> void: on_pick.call(id))
	parent.add_child(m)
	return m


## Einträge [[Text, Tooltip], …] in ein Aufklappmenü; Kennung = Index (auch für Untermenüs, _deliver_event_menu)
static func _fill_popup(popup: PopupMenu, items: Array) -> void:
	for i in items.size():
		var item: Variant = items[i]
		var parts: Array = item if item is Array else [str(item)]
		popup.add_item(String(parts[0]) if not parts.is_empty() else "?", i)
		if parts.size() > 1 and String(parts[1]) != "":
			popup.set_item_tooltip(popup.item_count - 1, String(parts[1]))


## „+ WHEN … ▾“: Auslöser cond fest, die Reaktion wählt man im Menü – das Skriptfeld legt die ganze Regel in EINEM
## Rückgängig-Schritt an, öffnet sie und startet, wenn nötig, das Anklicken in der Stadt. here: Ort für „EXPLOSION
## HERE“ / „PLAY SOUND“ ({"zone": id} oder {"object": id}). Je Klick eine frische Kopie der Bedingung: Das Skriptfeld
## darf sie direkt in die Regel hängen.
func _event_menu(parent: Control, text: String, cond: Dictionary, here: Dictionary, tooltip: String) -> void:
	var items := _panel_items("reaction_items")
	if items.is_empty():
		return
	_menu(parent, text, items, func(reaction: int) -> void:
		_panel_call("add_reaction_rule", [cond.duplicate(true), reaction, here.duplicate(true)]), tooltip)


## Bedingung der Vorgabe (MissionData.new_condition) mit einem Feld belegt – für die Ereignis-Menüs
static func _cond(kind: String, field: String, id: String) -> Dictionary:
	var cond := MissionData.new_condition(kind)
	cond[field] = id
	return cond


## Liegt das Ding erst durch eine SPAWN-Aktion in der Welt, nennt die aber keine? Dann bietet das Formular
## „+ MAKE IT APPEAR WHEN ▾“ an (die Prüfung meldet es zugleich als Fehler).
func _never_spawned(list_key: String, id: String) -> bool:
	for rule: Variant in editor.data.get("rules", []):
		if not (rule is Dictionary):
			continue
		for action: Variant in (rule as Dictionary).get("do", []):
			if action is Dictionary and String((action as Dictionary).get("do", "")) == MissionData.ACT_SPAWN:
				var ids: Variant = (action as Dictionary).get(list_key, [])
				if ids is Array and (ids as Array).has(id):
					return false
	return true


## „+ MAKE IT APPEAR WHEN ▾“: neue Regel WHEN <Auslöser> THEN SPAWN (mit Lichtblitz) für dieses Ding (add_trigger_rule)
func _appear_menu(parent: Control, list_key: String, id: String) -> void:
	var items := _panel_items("trigger_items")
	if items.is_empty():
		return
	_menu(parent, "+ MAKE IT APPEAR WHEN ▾", items, func(trigger: int) -> void:
		var action := MissionData.new_action(MissionData.ACT_SPAWN)
		action[list_key] = [id]
		action["effect"] = MissionData.EFFECT_FLASH
		_panel_call("add_trigger_rule", [trigger, action, "APPEAR " + id]),
		"APPEARS BY SCRIPT – pick the moment it appears: a rule WHEN … THEN SPAWN %s is made for you" % id)


## Wo steht das Ding – in Worten – und, in einem Haus, die Etagenwahl dazu: So kommt eine Wache ein Stockwerk
## höher, ohne sie neu zu setzen. Die Etagenansicht geht mit, damit der Marker sichtbar bleibt.
func _place_rows(box: VBoxContainer, holder: Dictionary, floors := true) -> void:
	var level := int(holder.get("level", 0))
	Form.note(box, _pos_text(holder.get("pos"), level), EditorTheme.COL_CITY)
	var entry = editor.world.building_at(MissionData.v3(holder.get("pos")))
	if entry == null or not floors:
		return   # floors = false: Spinne und ihre Wegpunkte – sie steht AUF dem Haus, nie in einer Etage
	var count := int(entry.floor_count)
	var reachable: bool = editor.world.roof_reachable(entry)
	var items: Array = []
	# Dieselbe Ebenenliste wie Etagenleiste und BILD AUF/AB (editor_world.levels): Keller zuerst (intern 28/29, gespeichert
	# als -1/-2), dann ein Trenner, dann Erdgeschoss .. Dach
	var all: Array[int] = editor.world.levels(entry)
	for i in all.size():
		var l: int = all[i]
		var name := EditorWorld.level_name(entry, l)
		if Levels.is_basement(l):
			items.append([l, name, "Below the street – reached by the lift, a tunnel or a street entrance"])
			if i + 1 < all.size() and not Levels.is_basement(all[i + 1]):
				items.append([Form.SEP, "STREET"])
		elif l >= count and not reachable:
			items.append([l, name + " – NO LIFT", "No lift to this roof – only lookouts can stand here"])
		else:
			items.append([l, name])
	Form.option(Form.row(box, "FLOOR", "Move this to another floor of the building"), items, level,
		func(v: Variant) -> void:
			var to := int(v)
			editor.edit("Floor", func() -> void:
				holder["level"] = to
				var pos: Array = holder["pos"]
				pos[1] = snappedf(editor.world.level_y(entry, to), 0.01))
			editor.show_level(entry, to))


## FACING: Zahl, Himmelsrichtung dazu, und ⟲ / ⟳ in 45°-Schritten (wie R im Editor)
func _facing_row(box: VBoxContainer, holder: Dictionary, label: String, hint := "") -> void:
	var line := Form.row(box, "FACING", hint)
	var dir := Label.new()
	dir.text = "· " + compass(float(holder.get("yaw", 0.0)))
	dir.custom_minimum_size = Vector2(84.0, 0.0)   # NORTH-WEST passt, die Zeile springt beim Drehen nicht
	dir.add_theme_font_size_override("font_size", 12)
	dir.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	Form.spin(line, float(holder.get("yaw", 0.0)), -360.0, 360.0, 5.0, func(v: float) -> void:
		dir.text = "· " + compass(v)
		editor.edit(label, func() -> void: holder["yaw"] = v, false), "°")
	line.add_child(dir)
	Form.button(line, "⟲", func() -> void: editor.edit(label, func() -> void:
		holder["yaw"] = fposmod(float(holder.get("yaw", 0.0)) + 45.0, 360.0)), "Turn 45° to the left")
	Form.button(line, "⟳", func() -> void: editor.edit(label, func() -> void:
		holder["yaw"] = fposmod(float(holder.get("yaw", 0.0)) - 45.0, 360.0)), "Turn 45° to the right")


# ==============================================================================
#  INSPECT
# ==============================================================================

func build_inspector(box: VBoxContainer) -> void:
	clear(box)
	var sel: Dictionary = editor.selection
	match String(sel.get("type", "")):
		"agent":
			_agent_form(box, int(sel["index"]))
		"unit":
			_unit_form(box, MissionData.find(editor.data, "units", String(sel["id"])))
		"waypoint":
			_waypoint_form(box, String(sel["id"]), int(sel["index"]))
		"item":
			_item_form(box, MissionData.find(editor.data, "items", String(sel["id"])))
		"zone":
			_zone_form(box, MissionData.find(editor.data, "zones", String(sel["id"])))
		"shot":
			_shot_form(box, String(sel["id"]), int(sel["index"]))
		"prop":
			_prop_form(box, String(sel["id"]))
		"removed":
			_removed_form(box, int(sel["index"]))
		"object":
			_object_form(box, String(sel["id"]))
		"block":
			_block_form(box, String(sel["cell"]))
		"building":
			_building_form(box)
		"road":
			_road_form(box, String(sel.get("id", "")))
		"house":
			_house_form(box, String(sel.get("id", "")))
		"face":
			_face_form(box, sel.get("at", []))
		"pose":
			_pose_form(box, String(sel.get("id", "")), int(sel.get("index", -1)))
		"order_step":
			# Schritt eines Befehlssatzes (Nutzer 2026-10-13, „Einem NPC kann ich Aktionen triggern“) – editor_orders.gd
			var orders = _orders_tool()
			if orders != null:
				orders.step_form(self, box, sel)
		_:
			_overview(box)


## Nichts gewählt: Was ist zu tun, damit eine spielbare Mission entsteht? Checkliste mit Sprüngen ins passende
## Werkzeug, Probleme der Prüfung, das aktuelle Werkzeug in Schritten – statt einer Wand aus Tastenkürzeln.
func _overview(box: VBoxContainer) -> void:
	var d: Dictionary = editor.data
	Form.note(box, "Nothing selected · click something in the city to edit it here.")
	var card := Form.card(box, EditorTheme.COL_CYAN.darkened(0.35))
	Form.heading(card, "BUILD YOUR MISSION")
	_check_row(card, _agents_moved(), "Move your agents to their start", func() -> void: editor.set_tool("agent"),
		"AGENTS tool (2): click the ground to place agent 1, 2, 3 and 4")
	_check_row(card, not (d["units"] as Array).is_empty(), "Place enemies or targets",
		func() -> void: editor.set_tool("enemy"), "ENEMY tool (3): pick role and weapon, then click the ground")
	_check_row(card, _has_goal(), "Add an objective", func() -> void: editor.ui.show_script(true),
		"Opens the SCRIPT tab – objectives say how the mission is won")
	_check_row(card, not (d["zones"] as Array).is_empty(), "Optional: extraction zone",
		func() -> void: editor.set_tool("zone"), "ZONE tool (7): mark the place the agents must reach")
	_step_row(card, "▶", EditorTheme.COL_CYAN, "Test it – SAVE & PLAY (F5)", func() -> void: editor.play_test(),
		"Saves the mission and starts it – F5 in the game brings you back here")
	var problems := _error_texts()
	if not problems.is_empty():
		var shown: Array = problems.slice(0, 5)
		var tip := "\n".join(PackedStringArray(shown.map(func(p: Variant) -> String: return "• " + str(p))))
		if problems.size() > shown.size():
			tip += "\n…"
		_step_row(card, "⚠", EditorTheme.COL_NEUTRAL, "%s – SHOW" % plural(problems.size(), "problem"),
			func() -> void: editor.ui.show_script(true), tip, EditorTheme.COL_NEUTRAL)
	var example := MissionData.RES_DIR + EXAMPLE_MISSION
	if (d["units"] as Array).is_empty() and String(editor.path) != example and FileAccess.file_exists(example):
		var bar := HBoxContainer.new()
		card.add_child(bar)
		Form.button(bar, "OPEN EXAMPLE MISSION", func() -> void: editor.open_mission(example),
			"Open a finished mission and look how it is built")

	var hostile := 0
	for unit: Dictionary in d["units"]:
		if String(unit.get("team", "")) == MissionData.TEAM_HOSTILE:
			hostile += 1
	# Missionsgegenstände (Koffer …) eigens zählen – „3 weapons“ für zwei Waffen und einen Koffer wäre falsch
	var cargo := 0
	for item: Dictionary in d["items"]:
		if is_cargo(item):
			cargo += 1
	var ground := plural((d["items"] as Array).size() - cargo, "weapon")
	if cargo > 0:
		ground += " · " + plural(cargo, "mission item")
	Form.note(box, "%s (%d hostile) · %s · %s · %s · %s · %s" % [
		plural((d["units"] as Array).size(), "person"), hostile, ground,
		plural((d["zones"] as Array).size(), "zone"), plural((d["cutscenes"] as Array).size(), "cutscene"),
		plural((d["rules"] as Array).size(), "rule"), plural((d["objectives"] as Array).size(), "objective")],
		EditorTheme.COL_TEXT)

	var info: Dictionary = editor.ui.tool_info(editor.tool)
	var tool_card := Form.card(box)
	Form.heading(tool_card, "CURRENT TOOL: " + String(info.get("name", String(editor.tool).to_upper())))
	var steps := String(info.get("steps", ""))
	if steps == "":
		steps = String(info.get("hint", ""))
	if steps != "":
		Form.hint(tool_card, steps)

	# Die frühere Textwand „HOW TO“ steht jetzt geordnet in der Hilfe (F1, editor_ui.HOW_TO) – hier nur der Verweis
	var bar := HBoxContainer.new()
	box.add_child(bar)
	Form.button(bar, "? HOW TO BUILD A MISSION (F1)", func() -> void: editor.ui.help_dialog(),
		"The six steps from empty map to playable mission, and every key")


## Zeile der Checkliste: ✓ (erledigt, grün) oder ✗ (offen, gedämpft)
func _check_row(parent: Control, done: bool, text: String, on_press: Callable, tooltip := "") -> Button:
	return _step_row(parent, "✓" if done else "✗", EditorTheme.COL_CIVILIAN if done else EditorTheme.COL_DIM, text,
		on_press, tooltip)


## Anklickbare Zeile: Zeichen links in eigener Farbe, Text daneben, › rechts. Flacher Knopf mit Hover-Rahmen –
## man sieht, dass die Zeile etwas tut, ohne dass die Karte wie eine Knopfwand wirkt.
func _step_row(parent: Control, mark: String, mark_color: Color, text: String, on_press: Callable, tooltip := "",
		text_color := EditorTheme.COL_TEXT) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tooltip
	b.custom_minimum_size = Vector2(0.0, 26.0)
	Form.flat_style(b)
	b.pressed.connect(on_press)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 6.0
	line.offset_right = -6.0
	line.add_theme_constant_override("separation", 8)
	b.add_child(line)
	var parts := [[mark, mark_color], [text, text_color], ["›", EditorTheme.COL_DIM]]
	for i in parts.size():
		var label := Label.new()
		label.text = String(parts[i][0])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_FILL
		label.add_theme_color_override("font_color", parts[i][1])
		if i == 0:
			label.custom_minimum_size = Vector2(16.0, 0.0)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif i == 1:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(label)
	parent.add_child(b)
	return b


## Stehen die Agenten nicht mehr auf den Vorgabeplätzen einer neuen Mission?
func _agents_moved() -> bool:
	var fresh: Array = MissionData.new_mission()["squad"]
	var squad: Array = editor.data["squad"]
	for i in mini(squad.size(), fresh.size()):
		var now := MissionData.v3((squad[i] as Dictionary).get("pos"))
		if now.distance_to(MissionData.v3((fresh[i] as Dictionary).get("pos"))) > 0.05:
			return true
	return false


## Kann die Mission gewonnen werden? Ein Ziel – oder eine Regel mit WIN MISSION
func _has_goal() -> bool:
	if not (editor.data["objectives"] as Array).is_empty():
		return true
	for rule: Dictionary in editor.data["rules"]:
		for action: Dictionary in rule.get("do", []):
			if String(action.get("do", "")) == MissionData.ACT_WIN:
				return true
	return false


func _buttons(box: Control, focus := true, duplicate := true, delete := true) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	if focus:
		Form.button(bar, "FOCUS (F)", func() -> void: editor.focus_selection(), "Fly the camera to it")
	if duplicate:
		Form.button(bar, "DUPLICATE", func() -> void: editor.duplicate_selection(), "Place a copy next to it (CTRL+D)")
	if delete:
		var b := Form.button(bar, "DELETE", func() -> void: editor.delete_selection(), "Delete it (DEL) – CTRL+Z undoes")
		b.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)


func _agent_form(box: VBoxContainer, index: int) -> void:
	var slot: Dictionary = editor.data["squad"][index]
	Form.heading(box, "AGENT %d" % (index + 1))
	_place_rows(box, slot)
	_problems(box, "squad", str(index))
	_facing_row(box, slot, "Agent facing", "Where the agent looks when the mission starts. 0° = north (up in TOP view)")
	_cover_section(box, index)
	_stance_section(box, index)
	Form.separator(box)
	Form.heading(box, "LOADOUT")
	var weapons: Array = slot["weapons"]
	if weapons.is_empty():
		Form.note(box, "Empty = like free play: every weapon that fits the inventory.")
	for i in weapons.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		box.add_child(line)
		var label := Label.new()
		label.text = ("IN HAND:  " if i == 0 else "") + Weapons.display_name(String(weapons[i])).to_upper()
		label.tooltip_text = Weapons.description(String(weapons[i]))
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", EditorTheme.COL_CYAN if i == 0 else EditorTheme.COL_TEXT)
		line.add_child(label)
		_order_buttons(line, weapons, i, "Loadout order", "Move up (first = in hand)", "Move down")
		var last := weapons.size() == 1
		var remove := func() -> void:
			editor.edit("Remove weapon", func() -> void: weapons.remove_at(i))
			if last:
				editor.ui.toast("LOADOUT EMPTY – AGENT %d GETS THE FREE PLAY KIT" % (index + 1), EditorTheme.COL_NEUTRAL)
		_delete_button(line, remove, "Remove – the agent then gets the free play kit (every weapon that fits the inventory)" if last else "Remove weapon")
	_inventory_note(box, weapons, index)
	var add_ref: Array = []
	var add := Form.option(Form.row(box, "ADD", "Weapons and equipment this agent starts with"),
		[["", "– choose weapon –"]] + weapon_items(false, true), "", func(v: Variant) -> void:
			if String(v) == "":
				return
			if weapons.has(v):
				editor.ui.toast("ALREADY IN LOADOUT", EditorTheme.COL_NEUTRAL)
				if not add_ref.is_empty():
					var o: OptionButton = add_ref[0]
					o.select(0)
					Form.sync_tooltip(o)
				return
			editor.edit("Add weapon", func() -> void: weapons.append(v)))
	add_ref.append(add)
	var all_row := HBoxContainer.new()
	box.add_child(all_row)
	var copy_all := func() -> void:
		for other: Dictionary in editor.data["squad"]:
			other["weapons"] = weapons.duplicate()
	Form.button(all_row, "COPY TO ALL AGENTS", func() -> void: editor.edit("Loadout for all", copy_all),
		"Give all four agents this loadout")
	Form.button(all_row, "FOCUS (F)", func() -> void: editor.focus_selection(), "Fly the camera to this person")


## INVENTAR (Nutzer 2026-10-12: Raster wie Diablo 2, „statt Geld zeige das Gewicht an“): kleine Zeile unter der
## Ausrüstung – belegte Felder und Gewicht, so eingeräumt wie im Einsatz (BriefingData.kit_info, agent.set_loadout).
## DAS RASTER HÄNGT AN DER BRUST (Nutzer 2026-10-12: „weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“), und
## welche Mods der Spieler hat, weiß der Editor nicht. Darum beide Grenzen in einer Zeile:
##   „INVENTORY 18/32 (NO CHEST) · 18/80 (CHEST 3) · 9.5 KG“
## Rot nur, wenn es nicht einmal ins größte Raster passt (dann trägt es kein Agent – die Prüfung oben meldet einen Fehler,
## mission_data "weapons don't fit"). Passt es nur ohne Brust nicht, bleibt die Zeile ruhig und sagt NEEDS CHEST (die Prüfung:
## ein Hinweis). Welche Stücke liegen bleiben, sagt der Tooltip. Leere Liste: was der Agent "wie im freien Spiel" bekommt
## (BriefingData.free_kit – je Raster ein anderes Kit).
func _inventory_note(box: VBoxContainer, weapons: Array, index: int) -> void:
	var free := weapons.is_empty()
	var base_grid := Inventory.grid_for(0)
	var top_level := Inventory.GRID_BY_CHEST.size() - 1
	var full_grid := Inventory.grid_for(top_level)
	var base_kit := BriefingData.kit_info(BriefingData.free_kit(index, base_grid) if free else weapons, base_grid)
	var full_kit := BriefingData.kit_info(BriefingData.free_kit(index, full_grid) if free else weapons, full_grid)
	var fits := bool(full_kit.get("fits", true))
	var fits_base := bool(base_kit.get("fits", true))
	var overflow: Array = full_kit.get("overflow", [])
	var text := "INVENTORY %d/%d (NO CHEST) · %d/%d (CHEST %d)" % [int(base_kit.get("used", 0)), base_grid.x * base_grid.y,
		int(full_kit.get("used", 0)), full_grid.x * full_grid.y, top_level]
	if free:
		text += " · FREE PLAY KIT"
	else:
		text += " · %.1f KG" % float(full_kit.get("weight", 0.0))
		if not fits:
			text += " · %d WON'T FIT" % overflow.size()
		elif not fits_base:
			text += " · NEEDS CHEST"
	var label := Form.note(box, text, EditorTheme.COL_DIM if fits else EditorTheme.COL_HOSTILE)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = ("Cells used in the agent's inventory and the total weight (belt items with all charges).\n"
		+ "The inventory grows with the CHEST upgrade: %d×%d without one, %d×%d at chest level %d.") % [
		base_grid.x, base_grid.y, full_grid.x, full_grid.y, top_level]
	if free:
		label.tooltip_text += "\nEmpty loadout: the agent takes every weapon that fits, light to heavy – %.1f KG without a chest upgrade, %.1f KG at chest level %d." % [
			float(base_kit.get("weight", 0.0)), float(full_kit.get("weight", 0.0)), top_level]
	elif not fits:
		var names := PackedStringArray()
		for value: Variant in overflow:
			names.append(Weapons.display_name(str(value)))
		label.tooltip_text += "\nNo room even at chest level %d – left behind: %s" % [top_level, ", ".join(names)]
	elif not fits_base:
		var short := PackedStringArray()
		for value: Variant in (base_kit.get("overflow", []) as Array):
			short.append(Weapons.display_name(str(value)))
		label.tooltip_text += "\nAn agent without a CHEST upgrade leaves behind: " + ", ".join(short)


## COVER: Der Agent beginnt schon getarnt – wie mit dem Clone Shield, aber ohne Gerät und ohne Ladung. Entweder eine
## Rolle (zufälliges, aber festes Aussehen) oder genau eine Person dieser Mission (ihr Aussehen, ihre Rolle, ihr
## Gebäudezutritt). Dauer 0 = bis zum ersten feindlichen Treffer. Daten: squad[i].disguise / disguise_unit /
## disguise_seconds (mission_data.gd); der Marker in der Stadt zeigt den Klon (editor_markers, build_seeded).
func _cover_section(box: VBoxContainer, index: int) -> void:
	var slot: Dictionary = editor.data["squad"][index]
	var role := String(slot.get("disguise", ""))
	var unit_id := String(slot.get("disguise_unit", ""))
	Form.separator(box)
	Form.heading(box, "COVER")
	var items: Array = [["", "OWN BODY – NOT DISGUISED", "The agent starts the mission in his own body"],
		[Form.SEP, "DISGUISED AS A ROLE"]]
	for entry: Array in ROLES:
		items.append(["role:" + String(entry[0]), String(entry[1]),
			"Starts in the body of a %s – police scans and guards of that side are fooled" % String(entry[1]).to_lower()])
	# TECHNIKER (Nutzer 2026-10-13): keine Rolle einer Person, sondern Arbeitskleidung (MissionData.DISGUISE_TECHNICIAN) – so getarnt
	# meldet niemand, dass der Agent Stromkästen abschaltet oder repariert
	items.append(["role:" + MissionData.DISGUISE_TECHNICIAN, "TECHNICIAN",
		"Starts in a technician's work clothes – nobody reports him for switching power boxes off or repairing them"])
	var people: Array = []
	for unit: Dictionary in editor.data["units"]:
		if MissionData.is_spider(unit):
			continue   # eine Maschine lässt sich nicht kopieren
		var id := String(unit["id"])
		people.append(["unit:" + id, "%s  %s" % [id, unit_name(unit)],
			"Looks exactly like %s, takes the role and may enter the buildings %s may enter" % [id, id]])
	if not people.is_empty():
		items.append([Form.SEP, "AS A PERSON OF THIS MISSION"])
		items.append_array(people)
	var current := ""
	if unit_id != "":
		current = "unit:" + unit_id
	elif role != "":
		current = "role:" + role
	var start := Form.row(box, "START AS", "The agent begins the mission already disguised – like a Clone Shield, " +
		"but without the device")
	Form.option(start, items, current, func(v: Variant) -> void: _set_cover(index, String(v)))
	Form.button(start, "⌖", func() -> void: _pick_cover(index), "Click the person in the city this agent should look like")
	if current != "":
		var seconds := maxf(float(slot.get("disguise_seconds", 0.0)), 0.0)
		var line := Form.row(box, "DURATION", "Seconds the start disguise lasts – 0 = until an enemy hit lands")
		var until := Label.new()
		until.text = "= UNTIL HIT" if seconds <= 0.0 else ""
		until.custom_minimum_size = Vector2(84.0, 0.0)
		until.add_theme_font_size_override("font_size", 12)
		until.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
		Form.spin(line, seconds, 0.0, 3600.0, 5.0, func(v: float) -> void:
			until.text = "= UNTIL HIT" if v <= 0.0 else ""
			editor.edit("Disguise duration", func() -> void: slot["disguise_seconds"] = v, false), " s")
		line.add_child(until)
		var look := role
		var copied: Dictionary = MissionData.find(editor.data, "units", unit_id) if unit_id != "" else {}
		if not copied.is_empty():
			look = String(copied.get("role", role))
		var text := ("Starts disguised as %s. Police scans and guards of the same side ignore the agent; " %
			role_name(look)) + "firing does NOT end the disguise – the first enemy hit does. No Clone Shield needed."
		if look == MissionData.DISGUISE_TECHNICIAN:
			text += " As a technician, switching power boxes off or repairing them raises no suspicion."
		if not copied.is_empty():
			var access: Variant = copied.get("access", [])
			var count: int = (access as Array).size() if access is Array else 0
			text += " Looks exactly like %s%s." % [unit_id,
				(" and may enter %s" % plural(count, "building")) if count > 0 else ""]
		Form.note(box, text, EditorTheme.COL_TEXT)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var same := func() -> void:
		var squad: Array = editor.data["squad"]
		var source: Dictionary = squad[index]
		editor.edit("Cover for all", func() -> void:
			for other: Variant in squad:
				if other is Dictionary:
					var target: Dictionary = other
					target["disguise"] = String(source.get("disguise", ""))
					target["disguise_unit"] = String(source.get("disguise_unit", ""))
					target["disguise_seconds"] = float(source.get("disguise_seconds", 0.0)))
		editor.ui.toast("ALL AGENTS START %s" % ("IN THEIR OWN BODIES" if current == "" else "DISGUISED LIKE AGENT %d" % (index + 1)))
	Form.button(bar, "SAME COVER FOR ALL AGENTS", same, "Give all four agents this start disguise and duration")
	if _script_panel() != null and not _panel_items("reaction_items").is_empty():
		var grid := _preset_grid(box)
		var mine := MissionData.new_condition(MissionData.COND_COVER_BLOWN)
		mine["who"] = MissionData.who_agent(index)
		_event_menu(grid, "+ WHEN THIS AGENT'S COVER IS BLOWN ▾", mine, {},
			"Agent %d is hunted while not disguised – then … (open a gate and send troops, fail the mission …)" % (index + 1))
		_event_menu(grid, "+ WHEN ANY COVER IS BLOWN ▾", MissionData.new_condition(MissionData.COND_COVER_BLOWN), {},
			"Any agent is hunted while not disguised – then …")


## AGGRESSIONS-REGLER (agent_stance.gd, Nutzer 2026-11-10): Startwert des Reglers über der Waffenkachel. PLAYER'S CHOICE = kein Schlüssel –
## dann gilt, was der Spieler zuletzt eingestellt hat (Profil). Daten: squad[i].stance (mission_data.gd), -1..+1.
const STANCE_PRESETS := [
	["-1", "DEFENSIVE – FULL LEFT", "Returns fire only when he is attacked, takes cover nearby, then goes back to his spot"],
	["-0.5", "DEFENSIVE – HALF", "Returns fire only when he is attacked, slower, mostly stays where he is"],
	["0", "NEUTRAL", "Never shoots or moves on his own"],
	["0.35", "ASSERTIVE", "Leaves his spot to attack whoever attacks the squad and known armed enemies"],
	["1", "AGGRESSIVE – FULL RIGHT", "Leaves his spot and attacks anyone armed – never civilians"],
]


func _stance_section(box: VBoxContainer, index: int) -> void:
	var slot: Dictionary = editor.data["squad"][index]
	Form.separator(box)
	Form.heading(box, "STANCE")
	var items: Array = [["", "PLAYER'S CHOICE", "Starts with the stance the player chose last time (saved per agent)"]]
	var current := ""
	var best := INF
	for entry: Array in STANCE_PRESETS:
		items.append([String(entry[0]), String(entry[1]), String(entry[2])])
		if slot.has("stance"):
			var gap := absf(float(String(entry[0])) - float(slot["stance"]))
			if gap < best:
				best = gap
				current = String(entry[0])
	var line := Form.row(box, "START", "Where the agent's stance slider (above his weapon) starts in this mission")
	Form.option(line, items, current, func(v: Variant) -> void: _set_start_stance(index, String(v)))


func _set_start_stance(index: int, key: String) -> void:
	var squad: Array = editor.data["squad"]
	if index < 0 or index >= squad.size():
		return
	var slot: Dictionary = squad[index]
	editor.edit("Agent stance", func() -> void:
		if key == "":
			slot.erase("stance")
		else:
			slot["stance"] = clampf(float(key), -1.0, 1.0))
	editor.ui.toast("AGENT %d STARTS %s" % [index + 1, "WITH THE PLAYER'S STANCE" if key == "" else "AT STANCE " + key])


## START AS übernehmen: "" = eigener Körper, "role:<rolle>", "unit:<kennung>" (Rolle der Person gleich mit, damit
## die Tarnung bleibt, wenn die Person später gelöscht wird – USE THE ROLE ONLY)
func _set_cover(index: int, value: String) -> void:
	var squad: Array = editor.data["squad"]
	if index < 0 or index >= squad.size():
		return
	var slot: Dictionary = squad[index]
	var role := ""
	var unit_id := ""
	if value.begins_with("role:"):
		role = value.trim_prefix("role:")
	elif value.begins_with("unit:"):
		unit_id = value.trim_prefix("unit:")
		var unit := MissionData.find(editor.data, "units", unit_id)
		if unit.is_empty() or MissionData.is_spider(unit):
			editor.ui.toast("ONLY PEOPLE CAN BE COPIED – NOT A SPIDER", EditorTheme.COL_NEUTRAL)
			return
		role = String(unit.get("role", ""))
	editor.edit("Agent cover", func() -> void:
		slot["disguise"] = role
		slot["disguise_unit"] = unit_id
		if not slot.has("disguise_seconds"):
			slot["disguise_seconds"] = 0.0)
	if role == "":
		editor.ui.toast("AGENT %d STARTS IN HIS OWN BODY" % (index + 1))
	elif unit_id != "":
		editor.ui.toast("AGENT %d STARTS DISGUISED AS %s (%s)" % [index + 1, unit_id, role_name(role)])
	else:
		editor.ui.toast("AGENT %d STARTS DISGUISED AS %s" % [index + 1, role_name(role)])


## ⌖ neben START AS: die Person in der Stadt anklicken, deren Aussehen der Agent trägt
func _pick_cover(index: int) -> void:
	var people := 0
	for unit: Dictionary in editor.data["units"]:
		if not MissionData.is_spider(unit):
			people += 1
	if people == 0:
		editor.ui.toast("NO PEOPLE YET – PLACE ONE WITH ENEMY (3) OR PERSON (4)", EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(["unit"], "CLICK THE PERSON AGENT %d SHOULD LOOK LIKE – ESC CANCELS" % (index + 1),
		func(hit: Dictionary) -> void:
			var id := String(hit.get("id", ""))
			if id != "":
				_set_cover(index, "unit:" + id)
				editor.select({"type": "agent", "index": index}, false))


func _unit_form(box: VBoxContainer, unit: Dictionary) -> void:
	if unit.is_empty():
		return
	if MissionData.is_spider(unit):
		_spider_form(box, unit)
		return
	if MissionData.is_police_vehicle(unit):
		_vehicle_form(box, unit)
		return
	var id := String(unit["id"])
	var team := String(unit.get("team", ""))
	var hostile := team == MissionData.TEAM_HOSTILE
	var civilian := team == MissionData.TEAM_CIVILIAN
	var head := Form.heading(box, ("ENEMY %s" if hostile else "PERSON %s") % id)
	head.add_theme_color_override("font_color", EditorTheme.team_color(team))
	_place_rows(box, unit)
	_problems(box, "unit", id)
	if _orders_tool() != null:
		_orders_tool().summary_link(box, unit)   # „▶ ORDERS A (5 STEPS) – SHOW ▾“: springt hinunter zu den Befehlen
	Form.option(Form.row(box, "ROLE", "Looks and default behaviour in the city"), ROLES, unit.get("role", "soldier"),
		func(v: Variant) -> void: editor.edit("Role", func() -> void: unit["role"] = v))
	Form.option(Form.row(box, "TEAM", "How this person treats the squad"), TEAM_ITEMS, unit.get("team", "hostile"),
		func(v: Variant) -> void:
			var drops := String(v) == MissionData.TEAM_CIVILIAN and String(unit.get("weapon", "")) != ""
			editor.edit("Team", func() -> void:
				unit["team"] = v
				if v == MissionData.TEAM_CIVILIAN:
					unit["weapon"] = "")
			if drops:
				editor.ui.toast("CIVILIANS CAN'T CARRY WEAPONS – WEAPON REMOVED", EditorTheme.COL_NEUTRAL))
	var weapon := Form.option(Form.row(box, "WEAPON"), weapon_items(true, true), unit.get("weapon", ""),
		func(v: Variant) -> void: editor.edit("Weapon", func() -> void: unit["weapon"] = v))
	if civilian:
		weapon.disabled = true
		weapon.tooltip_text = "Civilians never carry weapons – choose NEUTRAL for an armed person"
	Form.option(Form.row(box, "BEHAVIOR", "What they do until they spot the squad"), BEHAVIOR_ITEMS,
		unit.get("behavior", "guard"), func(v: Variant) -> void: editor.edit("Behavior", func() -> void: unit["behavior"] = v))
	# PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): an = wie bisher jede Figur der Stadt;
	# aus schreibt "breaks": false (MissionData.takes_breaks)
	Form.check(box, "TAKES BREAKS", MissionData.takes_breaks(unit),
		func(on: bool) -> void: editor.edit("Takes breaks", func() -> void: _set_breaks(unit, on), false),
		"Now and then leaves the post for a smoke or a noodle lunch, then comes back. Off = never leaves the post")
	if hostile:
		Form.spin(Form.row(box, "ALERT RANGE", "How close the squad may come before they notice and attack"),
			float(unit.get("alert", 22.0)), 3.0, 60.0, 1.0,
			func(v: float) -> void: editor.edit("Alert range", func() -> void: unit["alert"] = v, false), " m")
	Form.spin(Form.row(box, "HEALTH", "100 % = normal. 150 % takes half again as many hits"),
		float(unit.get("health", 1.0)) * 100.0, 10.0, 1000.0, 10.0,
		func(v: float) -> void: editor.edit("Health", func() -> void: unit["health"] = v / 100.0, false), " %")
	_facing_row(box, unit, "Facing",
		"Where they look while guarding. 0° = north (up in TOP view), 90° = west, 180° = south, 270° = east")
	Form.option(Form.row(box, "APPEARS", "BY SCRIPT = invisible until a rule runs SPAWN for this person"), SPAWN_ITEMS,
		unit.get("spawn", "start"), func(v: Variant) -> void: editor.edit("Spawn", func() -> void: unit["spawn"] = v))
	if MissionData.is_scripted(unit) and _never_spawned("units", id):
		var appear := HBoxContainer.new()
		box.add_child(appear)
		_appear_menu(appear, "units", id)
	_buttons(box)
	_script_section(box, "unit", id)
	if _script_panel() != null:
		var grid := _preset_grid(box)
		_preset(grid, "+ KILL TARGET", "add_kill_objective", [id], "New objective: kill %s" % id)
		_preset(grid, "+ MUST SURVIVE", "add_survive_defeat", [id], "The mission is lost when %s dies" % id)
		_preset(grid, "+ PERSUADE", "add_persuade_objective", [id],
			"New objective: persuade %s with the Persuadertron" % id)
		_preset(grid, "+ ESCORT TO ZONE…", "add_escort", [id],
			"Objectives: persuade %s, then bring them to a zone – they must survive" % id)
		_event_menu(grid, "+ WHEN THIS PERSON DIES ▾", _cond(MissionData.COND_DEAD, "unit", id), {},
			"Pick what happens when %s dies (spawn enemies, open a gate, play a cutscene …) – the rule is made for you" % id)
		# LEICHE VERSTECKEN (Nutzer 2026-10-27): „Mission verloren, wenn seine Leiche gefunden wird“ – ein Klick
		_event_menu(grid, "+ WHEN HIS BODY IS FOUND ▾", _cond(MissionData.COND_BODY_FOUND, "unit", id), {},
			"Pick what happens when somebody finds and reports the body of %s (FAIL MISSION = the player must hide it)" % id)
	_disguise_menu(box, unit)
	_briefing_section(box, "unit", id)
	_access_section(box, unit)
	_route_section(box, unit, false)
	# BEFEHLE (Nutzer 2026-10-13: „Einem NPC kann ich Aktionen triggern“): hingehen, Bombe legen, Koffer nehmen … – editor_orders.gd
	var orders = _orders_tool()
	if orders != null:
		orders.unit_section(self, box, unit)


## Befehle im Editor (editor_orders.gd, mission_editor.orders_tool) – null vor dem Aufbau
func _orders_tool():
	return editor.get("orders_tool") if editor != null else null


## TAKES BREAKS: an = Feld weg (Standard), aus = "breaks": false – alte Dateien bleiben unverändert, solange niemand umschaltet
static func _set_breaks(unit: Dictionary, on: bool) -> void:
	if on:
		unit.erase("breaks")
	else:
		unit["breaks"] = false


## „+ DISGUISE AN AGENT AS THIS PERSON ▾“: Agent 1–4 (oder alle) startet im Körper dieser Person – ihr Aussehen, ihre
## Rolle, ihr Gebäudezutritt (COVER im Agentenformular zeigt und ändert es)
func _disguise_menu(box: VBoxContainer, unit: Dictionary) -> void:
	var id := String(unit["id"])
	var role := String(unit.get("role", ""))
	var known := false
	for entry: Array in ROLES:
		if String(entry[0]) == role:
			known = true
	var squad: Array = editor.data["squad"]
	if not known or squad.is_empty():
		return
	var items: Array = []
	for i in squad.size():
		var other: String = String((squad[i] as Dictionary).get("disguise_unit", "")) if squad[i] is Dictionary else ""
		items.append(["AGENT %d%s" % [i + 1, " (ALREADY)" if other == id else ""],
			"Agent %d starts the mission looking exactly like %s" % [i + 1, id]])
	items.append(["ALL AGENTS", "All agents start looking exactly like %s" % id])
	var bar := HBoxContainer.new()
	box.add_child(bar)
	_menu(bar, "+ DISGUISE AN AGENT AS THIS PERSON ▾", items, func(pick: int) -> void:
		var slots: Array = editor.data["squad"]
		var chosen: Array[int] = []
		for i in slots.size():
			if pick >= slots.size() or pick == i:
				chosen.append(i)
		editor.edit("Disguise agent as person", func() -> void:
			for i: int in chosen:
				if slots[i] is Dictionary:
					var slot: Dictionary = slots[i]
					slot["disguise"] = role
					slot["disguise_unit"] = id
					if not slot.has("disguise_seconds"):
						slot["disguise_seconds"] = 0.0)
		if pick >= slots.size():
			editor.ui.toast("ALL AGENTS START DISGUISED AS %s (%s)" % [id, role_name(role)])
		else:
			editor.ui.toast("AGENT %d STARTS DISGUISED AS %s (%s)" % [pick + 1, id, role_name(role)]),
		"Let an agent start the mission in this person's body – same look, same role, same building access")


## MILITIA SPIDER: eigenes Formular. Keine ROLLE (immer Miliz), keine Waffenwahl (vier Pulslaser), kein Bekehren und
## kein Geleit (eine Maschine lässt sich nicht überreden), kein Zutritt (sie betritt kein Haus), keine Etagenwahl (sie
## steht AUF dem Haus). Oben steht in einem Satz, was sie kann und wo sie verwundbar ist – das braucht man beim Bauen.
func _spider_form(box: VBoxContainer, unit: Dictionary) -> void:
	var id := String(unit["id"])
	var team := String(unit.get("team", ""))
	var hostile := team != MissionData.TEAM_NEUTRAL
	var head := Form.heading(box, "%s %s" % [SPIDER_NAME, id])
	head.add_theme_color_override("font_color", EditorTheme.team_color(team))
	_place_rows(box, unit, false)
	_problems(box, "unit", id)
	Form.note(box, SPIDER_ABOUT, EditorTheme.COL_TEXT)
	var arms := Form.row(box, "WEAPON", "Four pulse laser pods on its rim – it shoots at up to four targets at once")
	var weapon := Label.new()
	weapon.text = SPIDER_WEAPON_TEXT
	weapon.tooltip_text = "Fixed – a spider always carries four pulse lasers"
	weapon.mouse_filter = Control.MOUSE_FILTER_PASS
	weapon.add_theme_font_size_override("font_size", 13)
	weapon.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	arms.add_child(weapon)
	Form.option(Form.row(box, "TEAM", "How the spider treats the squad"), SPIDER_TEAM_ITEMS,
		MissionData.TEAM_HOSTILE if hostile else MissionData.TEAM_NEUTRAL,
		func(v: Variant) -> void: editor.edit("Team", func() -> void: unit["team"] = v))
	Form.option(Form.row(box, "BEHAVIOR", "What it does until it spots the squad"), SPIDER_BEHAVIOR_ITEMS,
		unit.get("behavior", "guard"), func(v: Variant) -> void: editor.edit("Behavior", func() -> void: unit["behavior"] = v))
	if hostile:
		Form.spin(Form.row(box, "ALERT RANGE", "How close the squad may come before it notices and attacks (it sees 60 m)"),
			float(unit.get("alert", MissionData.SPIDER_ALERT)), 3.0, 60.0, 1.0,
			func(v: float) -> void: editor.edit("Alert range", func() -> void: unit["alert"] = v, false), " m")
	Form.spin(Form.row(box, "HEALTH", "100 % = normal (it is heavily armoured). 200 % takes twice as many hits"),
		float(unit.get("health", 1.0)) * 100.0, 10.0, 1000.0, 10.0,
		func(v: float) -> void: editor.edit("Health", func() -> void: unit["health"] = v / 100.0, false), " %")
	_facing_row(box, unit, "Facing",
		"Where it looks at the start. 0° = north (up in TOP view), 90° = west, 180° = south, 270° = east")
	Form.option(Form.row(box, "APPEARS", "BY SCRIPT = invisible until a rule runs SPAWN for it"), SPAWN_ITEMS,
		unit.get("spawn", "start"), func(v: Variant) -> void: editor.edit("Spawn", func() -> void: unit["spawn"] = v))
	_buttons(box)
	_script_section(box, "unit", id)
	if _script_panel() != null:
		var grid := _preset_grid(box)
		_preset(grid, "+ KILL TARGET", "add_kill_objective", [id], "New objective: destroy the spider %s" % id)
		_preset(grid, "+ MUST SURVIVE", "add_survive_defeat", [id], "The mission is lost when %s is destroyed" % id)
	_briefing_section(box, "unit", id)
	_route_section(box, unit, true)

## POLIZEIFAHRZEUG: eigenes Formular. Oben der Satz, was es kann; dann Art, BESATZUNG als Schieber (1..4, Bulli 1..8 – die
## Anzeige „3 OF 4“ läuft beim Ziehen mit, übernommen wird beim Loslassen: ein Rückgängig-Schritt), Verhalten der Art,
## Seite, Alarmweite (feindlich), Panzerung, Erscheinen. Keine Rolle, keine Waffe, kein Zutritt, keine Route, keine Befehle,
## kein Bekehren, keine Tarnung – das sind Dinge einer Figur.
func _vehicle_form(box: VBoxContainer, unit: Dictionary) -> void:
	var id := String(unit["id"])
	var kind := MissionData.vehicle_of(unit)
	var team := String(unit.get("team", ""))
	var hostile := team == MissionData.TEAM_HOSTILE
	var head := Form.heading(box, "%s %s" % [MissionData.vehicle_name(unit), id])
	head.add_theme_color_override("font_color", EditorTheme.team_color(team))
	_place_rows(box, unit, false)
	_problems(box, "unit", id)
	Form.note(box, String(VEHICLE_ABOUT.get(kind, "")), EditorTheme.COL_TEXT)
	Form.option(Form.row(box, "VEHICLE", "Which police vehicle – the crew range follows (patrol car and air patrol 1–4, van 1–8)"),
		VEHICLE_ITEMS, kind, func(v: Variant) -> void:
			editor.edit("Vehicle", func() -> void:
				unit["vehicle"] = v
				unit["crew"] = MissionData.crew_of(unit)
				if not MissionData.vehicle_behaviors(String(v)).has(String(unit.get("behavior", ""))):
					unit["behavior"] = MissionData.VEHICLE_PATROL))
	# BESATZUNG: Schieber, Anzeige „3 OF 4“ läuft mit
	var span := MissionData.crew_range(kind)
	var crew_row := Form.row(box, "CREW", VEHICLE_CREW_TIP)
	var shown := Label.new()
	shown.custom_minimum_size = Vector2(54.0, 0.0)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.add_theme_font_size_override("font_size", 13)
	shown.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	var slider := Form.slider(crew_row, float(MissionData.crew_of(unit)), float(span.x), float(span.y), 1.0,
		func(v: float) -> void: editor.edit("Crew", func() -> void: unit["crew"] = roundi(v), false), shown,
		"%d OF " + str(span.y))
	slider.tooltip_text = VEHICLE_CREW_TIP
	crew_row.add_child(shown)
	Form.option(Form.row(box, "BEHAVIOR", "What it does until it meets the squad"),
		FLYER_BEHAVIOR_ITEMS if kind == MissionData.VEHICLE_FLYER else VEHICLE_BEHAVIOR_ITEMS,
		unit.get("behavior", MissionData.VEHICLE_PARKED),
		func(v: Variant) -> void: editor.edit("Behavior", func() -> void: unit["behavior"] = v))
	Form.option(Form.row(box, "TEAM", "How the crew treats the squad"), VEHICLE_TEAM_ITEMS,
		MissionData.TEAM_HOSTILE if hostile else MissionData.TEAM_NEUTRAL,
		func(v: Variant) -> void: editor.edit("Team", func() -> void: unit["team"] = v))
	if hostile:
		Form.spin(Form.row(box, "ALERT RANGE", "How close the squad may come before the crew attacks (the windows shoot 24 m)"),
			float(unit.get("alert", MissionData.VEHICLE_ALERT)), 3.0, 60.0, 1.0,
			func(v: float) -> void: editor.edit("Alert range", func() -> void: unit["alert"] = v, false), " m")
	Form.spin(Form.row(box, "ARMOUR", "100 % = a normal police vehicle. 300 % takes three times as many hits"),
		float(unit.get("health", 1.0)) * 100.0, 10.0, 1000.0, 10.0,
		func(v: float) -> void: editor.edit("Armour", func() -> void: unit["health"] = v / 100.0, false), " %")
	Form.option(Form.row(box, "APPEARS", "BY SCRIPT = not there until a rule runs SPAWN for it"), SPAWN_ITEMS,
		unit.get("spawn", "start"), func(v: Variant) -> void: editor.edit("Spawn", func() -> void: unit["spawn"] = v))
	if MissionData.is_scripted(unit) and _never_spawned("units", id):
		var appear := HBoxContainer.new()
		box.add_child(appear)
		_appear_menu(appear, "units", id)
	var behavior := String(unit.get("behavior", ""))
	if behavior == MissionData.VEHICLE_RESPOND:
		Form.note(box, "Comes to the squad when the mission ALARM goes (or a rule runs ALARM for it)" +
			(" – or as soon as it sees the squad." if hostile else "."), EditorTheme.COL_TEXT)
	elif behavior == MissionData.VEHICLE_PATROL and not hostile:
		Form.note(box, "An ordinary city patrol – the police may call it to any crime scene.", EditorTheme.COL_DIM)
	# Knöpfe: DUPLICATE legt die Kopie eine Wagenlänge weiter (editor_police_tool), nicht 1,6 m daneben ins Blech
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	Form.button(bar, "FOCUS (F)", func() -> void: editor.focus_selection(), "Fly the camera to it")
	Form.button(bar, "DUPLICATE", func() -> void:
		var tool = editor.markers.get("police_tool") if editor.markers != null else null
		if tool != null:
			tool.duplicate_vehicle(unit)
		else:
			editor.duplicate_selection(), "Place a copy behind it (CTRL+D)")
	var del := Form.button(bar, "DELETE", func() -> void: editor.delete_selection(), "Delete it (DEL) – CTRL+Z undoes")
	del.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	_script_section(box, "unit", id)
	if _script_panel() != null:
		var grid := _preset_grid(box)
		_preset(grid, "+ DESTROY TARGET", "add_kill_objective", [id],
			"New objective: destroy %s (or kill its whole crew)" % id)
		_preset(grid, "+ MUST SURVIVE", "add_survive_defeat", [id], "The mission is lost when %s is destroyed" % id)
		_event_menu(grid, "+ WHEN DESTROYED ▾", _cond(MissionData.COND_DEAD, "unit", id), {},
			"Pick what happens when %s is destroyed or its crew is dead – the rule is made for you" % id)
	_briefing_section(box, "unit", id)


## PATROL ROUTE einer Person oder Spinne: Art, Wegpunkte mit Wartezeit, Knöpfe. Die Spinne läuft (RUN gibt es für sie
## nicht) über Dächer: Ihre Punkte klickt man auf die Dächer, ein Straßenpunkt schickt sie in die Häuserschlucht hinab.
func _route_section(box: VBoxContainer, unit: Dictionary, spider: bool) -> void:
	Form.separator(box)
	Form.heading(box, "PATROL ROUTE")
	var patrol: Dictionary = unit["patrol"]
	var points: Array = patrol["points"]
	Form.option(Form.row(box, "MODE", "How it walks the route" if spider else "How they walk the route"), PATROL_ITEMS,
		patrol.get("mode", "loop"), func(v: Variant) -> void: editor.edit("Patrol mode", func() -> void: patrol["mode"] = v))
	if not spider:
		Form.check(box, "RUN BETWEEN WAYPOINTS", bool(patrol.get("run", false)),
			func(on: bool) -> void: editor.edit("Patrol run", func() -> void: patrol["run"] = on, false),
			"Run instead of walk from point to point")
	if points.is_empty():
		if spider:
			Form.note(box, "No waypoints yet. Press + PATROL ROUTE (6) and click ROOFS in the city – it walks from roof " +
				"to roof in that order. A point on the street sends it down into the canyon.")
		else:
			Form.note(box, "No waypoints yet. Press + PATROL ROUTE (6) and click into the city – the person walks them in order.")
	for i in points.size():
		_route_row(box, unit, points, i)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	var add_points := func() -> void:
		editor.brush["patrol_insert"] = -1
		editor.start_patrol_tool()
	Form.button(bar, "+ PATROL ROUTE (6)", add_points,
		"Click roofs for its route – ENTER when done" if spider else "Click waypoints into the city – ENTER when done")
	if not points.is_empty():
		Form.button(bar, "CLEAR ROUTE", func() -> void: editor.edit("Clear route", func() -> void: points.clear()),
			"Delete all waypoints")
	if not points.is_empty() and String(unit.get("behavior", "")) != MissionData.BEHAVIOR_PATROL:
		Form.note(box, "BEHAVIOR is not PATROL – the route is ignored until you switch.", EditorTheme.COL_NEUTRAL)
		var fix := HBoxContainer.new()
		box.add_child(fix)
		var to_patrol := func() -> void: editor.edit("Behavior", func() -> void: unit["behavior"] = MissionData.BEHAVIOR_PATROL)
		var tip := "Set BEHAVIOR to PATROL so it walks this route" if spider else "Set BEHAVIOR to PATROL so they walk this route"
		Form.button(fix, "SWITCH TO PATROL", to_patrol, tip)


## Eine Zeile der Route: Nummer, Wartezeit, ▲ ▼, SELECT, ✕
func _route_row(box: VBoxContainer, unit: Dictionary, points: Array, i: int) -> void:
	var wp: Dictionary = points[i]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	box.add_child(line)
	var tag := Label.new()
	tag.text = "%d." % (i + 1)
	tag.custom_minimum_size = Vector2(24.0, 0.0)
	tag.tooltip_text = _pos_text(wp.get("pos"), int(wp.get("level", 0)))
	tag.mouse_filter = Control.MOUSE_FILTER_PASS
	tag.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	line.add_child(tag)
	var wait := Form.spin(line, float(wp.get("wait", 0.0)), 0.0, 600.0, 0.5,
		func(v: float) -> void: editor.edit("Waypoint wait", func() -> void: wp["wait"] = v, false), " s wait")
	wait.tooltip_text = "Seconds they wait at this point"
	_order_buttons(line, points, i, "Route order", "Walk this point earlier", "Walk this point later")
	Form.button(line, "SELECT", func() -> void: editor.select({"type": "waypoint", "id": unit["id"], "index": i}, true),
		"Select this waypoint and fly to it")
	_delete_button(line, func() -> void: editor.edit("Delete waypoint", func() -> void: points.remove_at(i)),
		"Delete waypoint")


## BUILDING ACCESS: Häuser, die diese Person betreten darf – ohne Einbruchsmeldung, ohne Zentralenalarm. Wer sie
## im Spiel mit dem Clone Shield kopiert, darf für die Dauer der Tarnung ebenfalls hinein.
func _access_section(box: VBoxContainer, unit: Dictionary) -> void:
	Form.separator(box)
	Form.heading(box, "BUILDING ACCESS")
	var list: Array = unit.get("access", [])
	if list.is_empty():
		Form.note(box, "No buildings. Entering a private building or a faction HQ raises the alarm – for agents. " +
			"Give this person access and an agent who CLONES them can walk in unnoticed.")
	for i in list.size():
		var entry = editor.access_building(list[i])
		var text := "MISSING (building changed)"
		if entry != null:
			# PUBLIC/PRIVATE dazu: Zutritt zu einem öffentlichen Haus ändert nichts – das soll man sehen
			text = "%s · %s" % [editor.world.describe(entry), "PUBLIC" if entry.public else "PRIVATE"]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		box.add_child(line)
		var label := Label.new()
		label.text = text
		label.tooltip_text = text + (" – access not needed" if entry != null and entry.public else "")
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3) if entry != null else EditorTheme.COL_NEUTRAL)
		line.add_child(label)
		if entry != null:
			Form.button(line, "SHOW", func() -> void:
				editor.cam.focus(entry.body.global_position, maxf(entry.size.y * 1.6, 40.0)), "Fly to this building")
		_delete_button(line, func() -> void: editor.edit("Remove access", func() -> void: list.remove_at(i)),
			"Remove access")
	var bar := HBoxContainer.new()
	box.add_child(bar)
	if editor.access_pick == String(unit["id"]):
		Form.button(bar, "DONE (ESC)", func() -> void: editor.stop_access_pick())
		Form.note(box, "Click buildings in the city – click again to remove.", Color(1.0, 0.82, 0.3))
	else:
		Form.button(bar, "+ PICK BUILDINGS", func() -> void: editor.start_access_pick(String(unit["id"])),
			"Click the buildings this person may enter")
		var home = editor.world.building_at(MissionData.v3(unit["pos"]))
		if home != null and editor._access_index(unit, home) < 0:
			Form.button(bar, "+ BUILDING AT THIS SPOT", func() -> void: editor.toggle_access(String(unit["id"]), home),
				"Let this person enter the building they stand in")
	if not list.is_empty():
		Form.button(bar, "CLEAR", func() -> void: editor.edit("Clear access", func() -> void: list.clear()),
			"Remove all buildings from the list")


func _waypoint_form(box: VBoxContainer, unit_id: String, index: int) -> void:
	var unit := MissionData.find(editor.data, "units", unit_id)
	if unit.is_empty():
		return
	var points: Array = unit["patrol"]["points"]
	if index >= points.size():
		return
	var wp: Dictionary = points[index]
	var spider := MissionData.is_spider(unit)
	Form.heading(box, "WAYPOINT %d OF %d · %s" % [index + 1, points.size(), unit_id])
	_place_rows(box, wp, not spider)
	if spider:
		Form.note(box, "Route of the %s – on a roof it walks over the towers, on the street it climbs down into the canyon." %
			SPIDER_NAME, EditorTheme.COL_TEXT)
	Form.spin(Form.row(box, "WAIT HERE", "Seconds it stands here before walking on"),
		float(wp.get("wait", 0.0)), 0.0, 600.0, 0.5,
		func(v: float) -> void: editor.edit("Waypoint wait", func() -> void: wp["wait"] = v, false), " s")
	var order := HBoxContainer.new()
	box.add_child(order)
	# Nach dem Verschieben bleibt DERSELBE Punkt gewählt (er hat jetzt eine andere Nummer)
	var move := func(delta: int) -> void:
		_move_in(points, index, delta, "Route order")
		editor.select({"type": "waypoint", "id": unit_id, "index": index + delta}, false)
	var up := Form.button(order, "▲ EARLIER", move.bind(-1), "Walk this point earlier")
	up.disabled = index == 0
	var down := Form.button(order, "▼ LATER", move.bind(1), "Walk this point later")
	down.disabled = index >= points.size() - 1
	var insert := func() -> void:
		editor.brush["patrol_insert"] = index + 1
		editor.start_patrol_tool()
	var mid := HBoxContainer.new()
	box.add_child(mid)
	Form.button(mid, "INSERT POINTS AFTER THIS", insert,
		"Click new waypoints into the city – they go in right after this one · ENTER when done")
	var bar := HBoxContainer.new()
	box.add_child(bar)
	Form.button(bar, "SELECT SPIDER" if spider else "SELECT PERSON",
		func() -> void: editor.select({"type": "unit", "id": unit_id}, true), "Select %s and fly there" % unit_id)
	var append := func() -> void:
		editor.select({"type": "unit", "id": unit_id}, false)
		editor.brush["patrol_insert"] = -1
		editor.start_patrol_tool()
	Form.button(bar, "+ POINTS AT END (6)", append, "Click more waypoints – they go at the end of the route")
	_buttons(box, true, false, true)


## Ding am Boden: eine Waffe ODER ein Missionsgegenstand (Koffer, Datenkern … aus cargo.gd – Nutzer 2026-10-12: „in
## einer Mission muss ich einen Koffer aus einer Zentrale stehlen und zu einem Punkt bringen“). Beides steht in items[]
## und wird im Spiel mit der Maus aufgehoben; der Gegenstand landet in der linken Hand statt im Waffenmenü. Darum EIN
## Formular – Überschrift, Hinweis und Vorlagen sagen ITEM statt WEAPON, und „+ BRING TO ZONE ▾“ macht das Lieferziel
## in einem Klick (COND_DELIVERED). Die Wahl in ITEM schaltet zwischen beidem um; das Formular baut sich danach neu.
func _item_form(box: VBoxContainer, item: Dictionary) -> void:
	if item.is_empty():
		return
	var id := String(item["id"])
	var weapon := String(item.get("weapon", "uzi"))
	var cargo := Cargo.has(weapon)
	var head := Form.heading(box, ("ITEM %s" if cargo else "WEAPON %s") % id)
	head.add_theme_color_override("font_color", EditorTheme.COL_ITEM)
	_place_rows(box, item)
	_problems(box, "item", id)
	Form.option(Form.row(box, "ITEM", "Lies here until an agent picks it up – a weapon, or a mission item (briefcase …) " +
		"he carries somewhere"), weapon_items(false, true, true), weapon,
		func(v: Variant) -> void: editor.edit("Item type", func() -> void: item["weapon"] = v))
	if cargo:
		Form.note(box, Cargo.description(weapon))
		# Was der Spieler damit tut, in einem Satz – sonst rätselt man, ob der Koffer ins Waffenmenü kommt
		Form.note(box, "MISSION ITEM – an agent picks it up with a click and carries it in his left hand. If he dies, " +
			"it falls to the ground. Never in the shop or the armoury.", EditorTheme.COL_ITEM)
	elif Weapons.description(weapon) != "":
		Form.note(box, Weapons.description(weapon))
	Form.option(Form.row(box, "APPEARS", "BY SCRIPT = not lying there until a rule runs SPAWN for it (a weapon drop, a reward)"),
		SPAWN_ITEMS, item.get("spawn", MissionData.SPAWN_START),
		func(v: Variant) -> void: editor.edit("Spawn", func() -> void: item["spawn"] = v))
	if MissionData.is_scripted(item) and _never_spawned("items", id):
		var appear := HBoxContainer.new()
		box.add_child(appear)
		_appear_menu(appear, "items", id)
	_buttons(box)
	_script_section(box, "item", id)
	if _script_panel() != null:
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 6)
		box.add_child(bar)
		# Aufheben-Ziel bleibt COND_TAKEN (add_take_weapon_objective) – beim Koffer heißt es nur ITEM: „stehlen“
		if cargo:
			_preset(bar, "+ TAKE ITEM OBJECTIVE", "add_take_weapon_objective", [id],
				"New objective: an agent must pick up this item – steal it")
		else:
			_preset(bar, "+ TAKE WEAPON OBJECTIVE", "add_take_weapon_objective", [id],
				"New objective: an agent must pick up this weapon")
		_event_menu(bar, "+ WHEN TAKEN ▾", _cond(MissionData.COND_TAKEN, "item", id), {},
			"Pick what happens when an agent picks it up (ambush, alarm, message …) – the rule is made for you")
		_deliver_section(box, id, cargo)
	_briefing_section(box, "item", id)


## „Bring es dorthin“ (COND_DELIVERED {item, zone}): „+ BRING TO ZONE ▾“ (Ziel) und „+ WHEN DELIVERED ▾“ (Zone, dann
## Reaktion) für dieses Ding. Geliefert zählt, wenn ein lebender Agent es in der Zone trägt oder es dort liegt – das
## klappt auch mit Waffen, darum gibt es die Menüs für beide. Ohne Zone gäbe es nichts zu wählen: beim Missions-
## gegenstand stattdessen der Weg dorthin (Hinweis + Knopf ins ZONE-Werkzeug), bei einer Waffe nichts (sie wird
## selten geliefert, der Hinweis wäre dort nur Lärm).
func _deliver_section(box: VBoxContainer, item_id: String, cargo: bool) -> void:
	var panel = _script_panel()
	if panel == null or not panel.has_method("add_deliver_objective"):
		return
	var zones := _zone_items()
	var what := "item" if cargo else "weapon"
	if zones.is_empty():
		if not cargo:
			return
		Form.note(box, "Place a ZONE first (tool ZONE, key 7) – then + BRING TO ZONE ▾ makes the delivery objective.",
			EditorTheme.COL_NEUTRAL)
		var hint_bar := HBoxContainer.new()
		box.add_child(hint_bar)
		var go := Form.button(hint_bar, "PLACE A ZONE (7)", func() -> void: editor.set_tool("zone"),
			"Switch to the ZONE tool and click the drop-off point into the city")
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var labels: Array = []
	for zone: Array in zones:
		labels.append([String(zone[1]), "New objective: bring the %s %s into this zone" % [what, item_id]])
	var pick := func(i: int) -> void:
		if i >= 0 and i < zones.size():
			_panel_call("add_deliver_objective", [item_id, String(zones[i][0])])
	_menu(bar, "+ BRING TO ZONE ▾", labels, pick,
		"New objective: an agent must carry this %s into a zone (or it lies there) – pick the zone" % what)
	_deliver_event_menu(bar, item_id, zones)


## „+ WHEN DELIVERED ▾“: erst die Zone (Untermenü je Zone), dann die Reaktion – die fertige Bedingung geht wie bei
## _event_menu an add_reaction_rule; EXPLOSION / SOUND HERE geschehen in der gewählten Zone.
func _deliver_event_menu(parent: Control, item_id: String, zones: Array) -> void:
	var reactions := _panel_items("reaction_items")
	if reactions.is_empty() or zones.is_empty():
		return
	var m := MenuButton.new()
	m.text = "+ WHEN DELIVERED ▾"
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.tooltip_text = "Pick the zone, then what happens when it arrives there (message, win, open gate …) – the rule is made for you"
	var popup := m.get_popup()
	for zone: Array in zones:
		var zone_id := String(zone[0])
		var sub := PopupMenu.new()
		_fill_popup(sub, reactions)
		sub.id_pressed.connect(func(reaction: int) -> void:
			_panel_call("add_reaction_rule", [_deliver_cond(item_id, zone_id), reaction, {"zone": zone_id}]))
		popup.add_submenu_node_item(String(zone[1]), sub)
	parent.add_child(m)


## Bedingung „Ding item_id ist in Zone zone_id“ (je Aufruf frisch – das Skriptfeld hängt sie direkt in die Regel)
static func _deliver_cond(item_id: String, zone_id: String) -> Dictionary:
	var cond := _cond(MissionData.COND_DELIVERED, "item", item_id)
	cond["zone"] = zone_id
	return cond


## Zonen der Mission für Menüs: [[Kennung, Anzeige], …]. Anzeige = Name, mit Kennung, wenn der Name sie nicht schon
## enthält (zwei gleichnamige „EXTRACT“ bleiben unterscheidbar; „ZONE 3F9A“ nicht doppelt)
func _zone_items() -> Array:
	var items: Array = []
	for zone: Dictionary in editor.data["zones"]:
		var zone_id := String(zone["id"])
		var zone_name := String(zone.get("name", "")).strip_edges().to_upper()
		if zone_name == "":
			zone_name = "ZONE " + zone_id
		elif not zone_name.contains(zone_id.to_upper()):
			zone_name = "%s (%s)" % [zone_name, zone_id]
		items.append([zone_id, zone_name])
	return items


## Dinge am Boden für Menüs: [[Kennung, Anzeige, Tooltip], …] – Missionsgegenstände zuerst (die liefert man meistens)
func _ground_items() -> Array:
	var cargo_items: Array = []
	var weapon_list: Array = []
	for item: Dictionary in editor.data["items"]:
		var item_id := String(item["id"])
		var weapon := String(item.get("weapon", ""))
		if Cargo.has(weapon):
			cargo_items.append([item_id, "%s  %s" % [item_id, Cargo.display_name(weapon).to_upper()], "Mission item"])
		else:
			weapon_list.append([item_id, "%s  %s" % [item_id, Weapons.display_name(weapon).to_upper()], "Weapon"])
	return cargo_items + weapon_list


func _zone_form(box: VBoxContainer, zone: Dictionary) -> void:
	if zone.is_empty():
		return
	var id := String(zone["id"])
	var head := Form.heading(box, "ZONE %s" % id)
	head.add_theme_color_override("font_color", EditorTheme.COL_ZONE)
	_place_rows(box, zone)
	_problems(box, "zone", id)
	Form.line(Form.row(box, "NAME", "The script and the objectives show this name"), String(zone.get("name", "")),
		func(v: String) -> void: editor.edit("Zone name", func() -> void: zone["name"] = v), "e.g. EXTRACT, AMBUSH")
	Form.spin(Form.row(box, "RADIUS", "Anyone within this distance of the centre counts as inside"),
		float(zone.get("radius", 6.0)), 1.0, 120.0, 0.5,
		func(v: float) -> void: editor.edit("Zone radius", func() -> void: zone["radius"] = v, false), " m")
	_buttons(box, true, true, true)
	Form.separator(box)
	Form.heading(box, "WHEN AGENTS ENTER THIS ZONE:")
	if _script_panel() != null:
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 6)
		box.add_child(bar)
		_preset(bar, "AMBUSH…", "add_zone_rule", [id, "ambush"],
			"Click the enemies that should appear – they spawn and run here when an agent walks in")
		if _panel_items("reaction_items").is_empty():
			_preset(bar, "SHOW MESSAGE", "add_zone_rule", [id, "message"], "Show a message when an agent walks in")
			_preset(bar, "WIN MISSION", "add_zone_rule", [id, "win"], "The mission is won as soon as an agent walks in")
		else:
			# Alle Reaktionen in einem Menü (Nachricht, Sieg, Tor öffnen, Explosion HIER, Ton HIER …) statt einer Knopfreihe
			_event_menu(bar, "+ WHEN AN AGENT ENTERS ▾", _cond(MissionData.COND_IN_ZONE, "zone", id), {"zone": id},
				"Pick what happens when an agent walks in – the rule is made for you (EXPLOSION / SOUND happen in this zone)")
		var bar2 := HBoxContainer.new()
		box.add_child(bar2)
		var extract := _preset(bar2, "+ EXTRACTION OBJECTIVE", "add_reach_zone_objective", [id],
			"New objective: the agents must reach this zone")
		extract.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_delivered_here_menu(box, id)
	else:
		var bar := HBoxContainer.new()
		box.add_child(bar)
		Form.button(bar, "NEW RULE FOR THIS ZONE", func() -> void: editor.add_rule_for_zone(id),
			"Adds a rule: when an agent is in this zone, show a message")
	_script_section(box, "zone", id)
	_briefing_section(box, "zone", id)


## „+ ITEM DELIVERED HERE ▾“: Lieferziel von der Zone aus – dieselbe Vorlage wie „+ BRING TO ZONE ▾“ am Ding, nur
## andersherum gewählt (wer zuerst die Abgabestelle baut, findet es hier). Eigene Zeile: neben EXTRACTION wäre der Text
## in 392 px abgeschnitten. Ohne Dinge am Boden gesperrt, der Tooltip sagt, womit man eins setzt.
func _delivered_here_menu(box: VBoxContainer, zone_id: String) -> void:
	var panel = _script_panel()
	if panel == null or not panel.has_method("add_deliver_objective"):
		return
	var things := _ground_items()
	var labels: Array = []
	for thing: Array in things:
		labels.append([String(thing[1]), "New objective: bring %s into this zone (%s)" % [thing[0], String(thing[2]).to_lower()]])
	var bar := HBoxContainer.new()
	box.add_child(bar)
	var pick := func(i: int) -> void:
		if i >= 0 and i < things.size():
			_panel_call("add_deliver_objective", [String(things[i][0]), zone_id])
	var m := _menu(bar, "+ ITEM DELIVERED HERE ▾", labels, pick,
		"New objective: an agent must bring a mission item (briefcase …) or a weapon into this zone – pick it")
	if things.is_empty():
		m.disabled = true
		m.tooltip_text = "Place a mission item first – tool ITEM (5), e.g. a briefcase – then make it the delivery objective here"


func _shot_form(box: VBoxContainer, scene_id: String, index: int) -> void:
	var scene := MissionData.find(editor.data, "cutscenes", scene_id)
	if scene.is_empty():
		return
	var shots: Array = scene["shots"]
	if index >= shots.size():
		return
	var shot: Dictionary = shots[index]
	var top := HBoxContainer.new()
	box.add_child(top)
	var head := EditorTheme.heading("%s – SHOT %d / %d" % [scene.get("name", scene_id), index + 1, shots.size()])
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(head)
	_delete_button(top, func() -> void: editor.delete_selection(), "Delete this cutscene shot")
	var panel = _script_panel()
	if panel != null:
		var by := String(panel.played_by(scene_id))
		if by != "":
			Form.note(box, "PLAYED BY: " + by)
		else:
			Form.note(box, "NOT PLAYED YET – a rule must play this cutscene (MISSION tab).", EditorTheme.COL_NEUTRAL)
	Form.text_area(Form.stacked(box, "CAPTION", "Text shown at the bottom of the screen during this shot"),
		String(shot.get("text", "")), func(v: String) -> void: editor.edit("Shot caption", func() -> void: shot["text"] = v),
		52.0)
	# Ton der Einstellung: Die Wahl kann später kommen (Auswahldialog, Import) – dann die Einstellung frisch holen, ein
	# Rückgängig dazwischen hätte die Daten ersetzt
	var set_audio := func(path: String) -> void:
		var now := MissionData.find(editor.data, "cutscenes", scene_id)
		var list: Array = now.get("shots", []) if not now.is_empty() else []
		if index >= list.size():
			return
		var target: Dictionary = list[index]
		editor.edit("Shot audio", func() -> void: target["audio"] = path)
	EditorAudioField.build(box, editor, String(shot.get("audio", "")), set_audio, "AUDIO")
	Form.note(box, "A voice line or sound that starts with this shot (▶ previews it).")
	if String(shot.get("audio", "")) != "":
		Form.spin(Form.row(box, "VOLUME", "Loudness of the shot's audio – 0 dB = as recorded, −6 dB ≈ half as loud"),
			float(shot.get("audio_volume", 0.0)), -40.0, 12.0, 1.0,
			func(v: float) -> void: editor.edit("Shot audio volume", func() -> void: shot["audio_volume"] = v, false), " dB")
		Form.check(box, "WAIT FOR AUDIO", bool(shot.get("audio_wait", false)),
			func(on: bool) -> void: editor.edit("Shot audio wait", func() -> void: shot["audio_wait"] = on, false),
			"The shot holds at least until the audio has finished – a voice line is never cut off by the next shot")
	Form.spin(Form.row(box, "MOVE TIME", "How long the camera flies here from the shot before (0 = cut)"),
		float(shot.get("move", 1.5)), 0.0, 30.0, 0.1,
		func(v: float) -> void: editor.edit("Shot move", func() -> void: shot["move"] = v, false), " s")
	Form.spin(Form.row(box, "HOLD", "How long the camera stays on this view"), float(shot.get("hold", 2.0)), 0.0, 60.0, 0.1,
		func(v: float) -> void: editor.edit("Shot hold", func() -> void: shot["hold"] = v, false), " s")
	Form.option(Form.row(box, "FOLLOW", "The camera keeps this person in view"), _unit_items([["", "– fixed camera –"]]),
		shot.get("follow", ""), func(v: Variant) -> void: editor.edit("Shot follow", func() -> void: shot["follow"] = v))
	Form.spin(Form.row(box, "DISTANCE", "How far the camera is from the point it looks at"),
		float(shot.get("zoom", 40.0)), 6.0, 400.0, 1.0,
		func(v: float) -> void: editor.edit("Shot zoom", func() -> void: shot["zoom"] = v, false), " m")
	Form.spin(Form.row(box, "ROTATION", "Turns the camera around the point it looks at"),
		float(shot.get("yaw", 45.0)), -360.0, 360.0, 1.0,
		func(v: float) -> void: editor.edit("Shot yaw", func() -> void: shot["yaw"] = v, false), "°")
	Form.spin(Form.row(box, "TILT", "How steeply the camera looks down – 90° = straight down"),
		float(shot.get("pitch", 40.0)), 10.0, 89.5, 0.5,
		func(v: float) -> void: editor.edit("Shot pitch", func() -> void: shot["pitch"] = v, false), "°")
	var bar := HBoxContainer.new()
	box.add_child(bar)
	Form.button(bar, "VIEW", func() -> void: editor.view_shot(shot), "Look through this shot with the editor camera")
	Form.button(bar, "RE-RECORD FROM VIEW", func() -> void: editor.set_shot_from_view(shot),
		"Replace this shot with the current editor camera view")
	var bar2 := HBoxContainer.new()
	box.add_child(bar2)
	Form.button(bar2, "▶ PREVIEW FROM HERE", func() -> void: editor.preview_cutscene(scene_id, index),
		"Play the cutscene from this shot on – ESC or click stops")
	_order_buttons(bar2, shots, index, "Shot order", "Show this shot earlier", "Show this shot later",
		func(to: int) -> void: editor.select({"type": "shot", "id": scene_id, "index": to}, false))


func _prop_form(box: VBoxContainer, id: String) -> void:
	var prop := _city_entry("props", id)
	if prop.is_empty():
		return
	var spec: Dictionary = CityEdits.PROP_KINDS.get(String(prop.get("kind", "")), {})
	# Kennung in der Überschrift: Regeln nennen das Möbel so ("street light 3F9A")
	Form.heading(box, "PLACED %s  %s" % [String(spec.get("name", prop.get("kind", ""))), id])
	Form.note(box, _pos_text(prop["pos"], 0), EditorTheme.COL_CITY)
	_problems(box, "prop", id)
	Form.spin(Form.row(box, "ROTATION"), float(prop.get("yaw", 0.0)), -360.0, 360.0, 5.0,
		func(v: float) -> void: editor.edit("Prop rotation", func() -> void: prop["yaw"] = v, false), "°")
	_appears_row(box, prop, "objects", id)
	_buttons(box)
	_events_section(box, id, false)
	_script_section(box, "prop", id)
	_briefing_section(box, "prop", id)


## APPEARS (AT START / BY SCRIPT) für Objekte und Props, darunter „+ MAKE IT APPEAR WHEN ▾“, solange keine SPAWN-Aktion
## es nennt. Im Editor steht ein Ding mit BY SCRIPT halb durchsichtig da – im Spiel ist es bis dahin unsichtbar.
func _appears_row(box: VBoxContainer, holder: Dictionary, list_key: String, id: String) -> void:
	Form.option(Form.row(box, "APPEARS", "BY SCRIPT = invisible and without collision until a rule runs SPAWN for it " +
		"(shown see-through here)"), SPAWN_ITEMS, holder.get("spawn", MissionData.SPAWN_START),
		func(v: Variant) -> void: editor.edit("Spawn", func() -> void: holder["spawn"] = v))
	if MissionData.is_scripted(holder) and _never_spawned(list_key, id):
		var appear := HBoxContainer.new()
		box.add_child(appear)
		_appear_menu(appear, list_key, id)


## EVENTS eines Objekts oder Props: „+ WHEN TOUCHED ▾“, „+ WHEN DESTROYED ▾“, „+ WHEN HIT ▾“ (Reaktion wählen, die
## Regel entsteht fertig), bei Original-Objekten dazu „+ MOVE THIS WHEN ▾“ (Tor, Tür, Aufzug) und je Bewegung ein
## Sprung zu ihrem Ziel-Geist in der Stadt.
func _events_section(box: VBoxContainer, id: String, movable: bool) -> void:
	if _script_panel() == null:
		return
	Form.separator(box)
	Form.heading(box, "EVENTS")
	if _panel_items("reaction_items").is_empty():
		Form.note(box, "Build events in the SCRIPT tab: AGENT TOUCHES OBJECT, OBJECT DESTROYED, MOVE OBJECT …")
		return
	Form.note(box, "Pick a trigger, then what happens – the rule is made for you and opens in the SCRIPT tab.")
	var grid := _preset_grid(box)
	_event_menu(grid, "+ WHEN TOUCHED ▾", _cond(MissionData.COND_TOUCHED, "object", id), {"object": id},
		"An agent walks up to it (within 1.5 m) – then … (open a gate, spawn enemies, play a cutscene …)")
	_event_menu(grid, "+ WHEN DESTROYED ▾", _cond(MissionData.COND_DESTROYED, "object", id), {"object": id},
		"It is destroyed (weapons, explosions, a DESTROY action) – then …")
	_event_menu(grid, "+ WHEN HIT ▾", _cond(MissionData.COND_DAMAGED, "object", id), {"object": id},
		"The first shot or blast that hits it – then … (raise the alarm, a guard runs over …)")
	if movable:
		var triggers := _panel_items("trigger_items")
		if not triggers.is_empty():
			_menu(grid, "+ MOVE THIS WHEN ▾", triggers, func(trigger: int) -> void:
				_panel_call("add_gate_rule", [id, trigger]),
				"Make it move – it sinks into the ground like a gate when … happens. Drag its ghost to change where it goes")
	# Bewegungen dieses Objekts: je eine Zeile, die den Ziel-Geist wählt (dort zieht man das Ziel)
	var rules: Array = editor.data.get("rules", [])
	for rule: Variant in rules:
		if not (rule is Dictionary):
			continue
		var rule_id := String((rule as Dictionary).get("id", ""))
		var actions: Array = (rule as Dictionary).get("do", [])
		for i in actions.size():
			var action: Variant = actions[i]
			if not (action is Dictionary) or String((action as Dictionary).get("do", "")) != MissionData.ACT_MOVE_OBJECT \
					or String((action as Dictionary).get("object", "")) != id:
				continue
			var text := "◆ MOVE TARGET – RULE '%s'" % MissionData.rule_name(editor.data, rule_id)
			if bool((action as Dictionary).get("back", false)):
				text = "◆ MOVES BACK – RULE '%s'" % MissionData.rule_name(editor.data, rule_id)
			var at := i
			Form.link(box, text, func() -> void: editor.select({"type": "pose", "id": rule_id, "index": at}, true),
				EditorTheme.COL_CYAN, "Select the target in the city – drag the ghost to change where it moves")


func _removed_form(box: VBoxContainer, index: int) -> void:
	var removed: Array = editor.data["city"]["removed"]
	if index >= removed.size():
		return
	var entry: Dictionary = removed[index]
	var spec: Dictionary = CityEdits.PROP_KINDS.get(String(entry.get("kind", "")), {})
	Form.heading(box, "REMOVED " + String(spec.get("name", entry.get("kind", ""))))
	Form.note(box, "This piece of the generated city is left out in the mission.")
	var bar := HBoxContainer.new()
	box.add_child(bar)
	Form.button(bar, "RESTORE", func() -> void: editor.delete_selection(), "Put this piece back into the city")


func _object_form(box: VBoxContainer, id: String) -> void:
	var obj := _city_entry("objects", id)
	if obj.is_empty():
		return
	# Die Kennung vorn (Regeln nennen „object 3F9A“), das Bibliotheksstück dahinter
	Form.heading(box, "ORIGINAL OBJECT  %s" % id)
	var info: Dictionary = editor.asset_info(String(obj.get("asset", "")))
	if not info.is_empty():
		Form.note(box, "%s · %s\n%s" % [String(info.get("name_en", "")), String(obj.get("asset", "")),
			String(info.get("description_en", ""))], EditorTheme.COL_TEXT)
	else:
		Form.note(box, String(obj.get("asset", "")), EditorTheme.COL_TEXT)
	Form.note(box, _pos_text(obj["pos"], 0), EditorTheme.COL_CITY)
	_problems(box, "object", id)
	Form.spin(Form.row(box, "ROTATION"), float(obj.get("yaw", 0.0)), -360.0, 360.0, 5.0,
		func(v: float) -> void: editor.edit("Object rotation", func() -> void: obj["yaw"] = v, false), "°")
	Form.spin(Form.row(box, "SCALE", "1 x = game size (original x1.3)"), float(obj.get("scale", 1.0)), 0.05, 20.0, 0.05,
		func(v: float) -> void: editor.edit("Object scale", func() -> void: obj["scale"] = v, false), " x")
	var pos: Array = obj["pos"]
	Form.spin(Form.row(box, "HEIGHT (Y)", "Height above sea level in metres"), float(pos[1]), -20.0, 200.0, 0.1,
		func(v: float) -> void: editor.edit("Object height", func() -> void: pos[1] = snappedf(v, 0.01), false), " m")
	# Hochstraßen, Röhren und Reklametafeln hingen im Original über dem Boden – ihre alte Höhe steht im Katalog
	if float(info.get("elevation", 0.0)) > 0.05:
		var lift := func() -> void: pos[1] = snappedf(float(pos[1]) + float(info["elevation"]), 0.01)
		Form.button(box, "ORIGINAL HEIGHT (+%.1f M)" % float(info.get("elevation", 0.0)),
			func() -> void: editor.edit("Object original height", lift), "Lift it to the height it had in the original game")
	_appears_row(box, obj, "objects", id)
	Form.check(box, "INDESTRUCTIBLE", bool(obj.get("indestructible", false)),
		func(on: bool) -> void: editor.edit("Object indestructible", func() -> void: obj["indestructible"] = on),
		"Weapons and explosions can't destroy it (a DESTROY action only makes it vanish)")
	_physics_rows(box, obj, info)
	_buttons(box)
	_events_section(box, id, true)
	_script_section(box, "object", id)
	_briefing_section(box, "object", id)


## PHYSICS eines Original-Objekts: AUTO (mit dem, was der Katalog daraus macht) oder LOOSE / STATIC / WALKABLE –
## und darunter in Worten, was im Spiel daraus wird (resolve rechnet Maßstab und Vorgabe ein, z. B. „zu groß für lose“).
func _physics_rows(box: VBoxContainer, obj: Dictionary, info: Dictionary) -> void:
	var auto_text := "AUTO"
	if not info.is_empty():
		var auto := SwarsObjectPhysics.classify(info)
		auto_text = "AUTO (%s, %s)" % [SwarsObjectPhysics.physics_label(auto), SwarsObjectPhysics.smash_label(auto)]
	var items: Array = [["auto", auto_text, "What the original object is – decided from its kind and size"]]
	items.append_array(PHYSICS_ITEMS)
	Form.option(Form.row(box, "PHYSICS", "How it behaves in the game: pushed around, solid, or walkable on top"), items,
		String(obj.get("physics", "auto")),
		func(v: Variant) -> void: editor.edit("Object physics", func() -> void: obj["physics"] = v))
	if info.is_empty():
		return
	var spec := SwarsObjectPhysics.resolve(info, obj)
	var line := "%s · %s · %s" % [SwarsObjectPhysics.physics_label(spec), SwarsObjectPhysics.smash_label(spec),
		SwarsObjectPhysics.paths_label(spec)]
	Form.note(box, "IN THE GAME: " + line)
	if String(spec.get("warning", "")) != "":
		Form.note(box, String(spec["warning"]), EditorTheme.COL_NEUTRAL)


## Ziel einer MOVE OBJECT-Aktion (Auswahl "pose"): Versatz, Drehung, Dauer, Art – und die Abkürzungen VERSENKEN /
## ANHEBEN, ▶ PREVIEW und der Sprung zur Regel. Gezogen wird der Geist in der Stadt (SHIFT = hoch/runter, R dreht);
## dieselben Felder stehen auch in der Aktionszeile im SCRIPT-Reiter.
func _pose_form(box: VBoxContainer, rule_id: String, index: int) -> void:
	var rule := MissionData.find(editor.data, "rules", rule_id)
	var actions: Variant = rule.get("do", []) if not rule.is_empty() else []
	if not (actions is Array) or index < 0 or index >= (actions as Array).size():
		return
	var found: Variant = (actions as Array)[index]
	if not (found is Dictionary) or String((found as Dictionary).get("do", "")) != MissionData.ACT_MOVE_OBJECT:
		return
	var action := found as Dictionary
	var obj_id := String(action.get("object", ""))
	var head := Form.heading(box, "MOVE TARGET · %s" % MissionData.object_ref(editor.data, obj_id).to_upper())
	head.add_theme_color_override("font_color", EditorMarkers.COL_POSE)
	Form.note(box, "RULE '%s' – THEN %s" % [MissionData.rule_name(editor.data, rule_id),
		MissionData.action_text(action, editor.data)], EditorTheme.COL_TEXT)
	var list := MissionData.object_list_of(editor.data, obj_id)
	if list == "":
		Form.note(box, "⚠ The object is gone – choose another one in the rule (SCRIPT tab).", EditorTheme.COL_HOSTILE)
	elif list == "props":
		Form.note(box, "⚠ Only original objects (ORIGINALS, B) can move – street furniture stays put.",
			EditorTheme.COL_HOSTILE)
	var back := bool(action.get("back", false))
	Form.check(box, "BACK TO START", back,
		func(on: bool) -> void: editor.edit("Move back", func() -> void: action["back"] = on),
		"Move it back to its placed spot instead (close the gate again) – then there is no target to set")
	if back:
		Form.note(box, "It returns to where it was placed – no target to set here.", EditorTheme.COL_NEUTRAL)
	else:
		Form.note(box, "Drag the ghost in the city to slide the target · SHIFT + drag = up / down · R turns it 45°.")
		var offset := MissionData.v3(action.get("offset"))
		var axes := [["MOVE X", "Metres east (+) or west (−) of its placed spot"],
			["MOVE Y", "Metres up (+) or down into the ground (−)"],
			["MOVE Z", "Metres south (+) or north (−) of its placed spot"]]
		for axis in 3:
			var a := axis
			Form.spin(Form.row(box, String(axes[a][0]), String(axes[a][1])), offset[a], -500.0, 500.0, 0.1,
				func(v: float) -> void: editor.edit("Move target", func() -> void:
					var off := MissionData.v3(action.get("offset"))
					off[a] = v
					action["offset"] = MissionData.arr3(off), false), " m")
		Form.spin(Form.row(box, "TURN", "Turns around itself while moving: + = left, − = right, 90 = a quarter turn"),
			float(action.get("turn", 0.0)), -720.0, 720.0, 5.0,
			func(v: float) -> void: editor.edit("Move turn", func() -> void: action["turn"] = v, false), "°")
		var height := _object_height(MissionData.find_object(editor.data, obj_id))
		var quick := HBoxContainer.new()
		quick.add_theme_constant_override("separation", 6)
		box.add_child(quick)
		var set_y := func(y: float, label: String) -> void:
			editor.edit(label, func() -> void:
				var off := MissionData.v3(action.get("offset"))
				off.y = y
				action["offset"] = MissionData.arr3(off))
		Form.button(quick, "▼ SINK INTO GROUND", set_y.bind(-(height + 0.2), "Sink target"),
			"Down by its own height (%.1f m) – the gate disappears into the street" % (height + 0.2))
		Form.button(quick, "▲ RAISE", set_y.bind(height, "Raise target"),
			"Up by its own height (%.1f m) – a barrier lifts, a platform rises" % height)
		Form.button(quick, "⟲ RESET", func() -> void: editor.edit("Reset move target", func() -> void:
			action["offset"] = [0.0, 0.0, 0.0]
			action["turn"] = 0.0), "No move, no turn – then drag the ghost to a new target")
	Form.spin(Form.row(box, "TIME", "How long the move takes (0 = it jumps there)"), float(action.get("seconds", 2.0)),
		0.0, 120.0, 0.1, func(v: float) -> void: editor.edit("Move time", func() -> void: action["seconds"] = v, false), " s")
	Form.option(Form.row(box, "EASE", "How it speeds up and slows down"), EASE_ITEMS,
		String(action.get("ease", MissionData.EASE_SMOOTH)),
		func(v: Variant) -> void: editor.edit("Move ease", func() -> void: action["ease"] = v))
	Form.check(box, "WAIT UNTIL DONE", bool(action.get("wait", false)),
		func(on: bool) -> void: editor.edit("Move wait", func() -> void: action["wait"] = on, false),
		"The rule's next actions start only when the object has arrived")
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	Form.button(bar, "▶ PREVIEW", func() -> void: editor.preview_object_move(rule_id, index),
		"Watch it move there and back in the editor (nothing is changed)")
	Form.button(bar, "FOCUS (F)", func() -> void: editor.focus_selection(), "Fly the camera to the target")
	if list == "objects":
		Form.button(bar, "SELECT OBJECT", func() -> void: editor.select({"type": "object", "id": obj_id}, true),
			"Select %s itself" % obj_id)
	Form.link(box, "→ OPEN RULE '%s' IN THE SCRIPT TAB" % MissionData.rule_name(editor.data, rule_id), func() -> void:
		var panel = _script_panel()
		if panel != null:
			panel.reveal("rule", rule_id)
		else:
			editor.ui.show_script(true), EditorTheme.COL_CYAN, "Show the whole rule – its trigger and its other actions")


## Höhe eines Original-Objekts in Metern (Katalog × Maßstab) – für VERSENKEN/ANHEBEN; ohne Katalog 3 m
func _object_height(obj: Dictionary) -> float:
	var info: Dictionary = editor.asset_info(String(obj.get("asset", ""))) if not obj.is_empty() else {}
	var size: Variant = info.get("size", [])
	if size is Array and (size as Array).size() >= 2 and float(size[1]) > 0.0:
		return snappedf(float(size[1]) * clampf(float(obj.get("scale", 1.0)), 0.05, 20.0), 0.1)
	return 3.0


func _city_entry(list_key: String, id: String) -> Dictionary:
	for entry: Dictionary in editor.data["city"].get(list_key, []):
		if String(entry.get("id", "")) == id:
			return entry
	return {}


## Zeile unter HEIGHT: wie viele Etagen die Höhe ergibt. „≈“, weil TWIN TOWERS und AUTO die Höhe streuen.
static func _height_text(height: float) -> String:
	if height <= 0.0:
		return "0 = random height"
	var floors := clampi(int(height / Config.FLOOR_HEIGHT), 1, Config.MAX_FLOORS)
	return "%d m ≈ %s · every floor and the roof walkable" % [roundi(height), plural(floors, "floor")]


func _block_form(box: VBoxContainer, cell_key: String) -> void:
	var blocks: Dictionary = editor.data["city"]["blocks"]
	var block: Dictionary = blocks.get(cell_key, {})
	Form.heading(box, "CITY BLOCK  " + cell_key)
	var cell := CityEdits.parse_key(cell_key)
	var natural := Districts.info(Districts.of_block(cell.x, cell.y))
	Form.note(box, "Built now: %s" % String(editor.built_archetype(cell)).to_upper())
	# rebuild = false beim Zahlenfeld: Das Feld behält den Fokus, und schnelle Klicks sind EIN Rückgängig-Schritt
	var set_field := func(field: String, value: Variant, rebuild: bool) -> void:
		var change := func() -> void:
			var b: Dictionary = blocks.get(cell_key, {})
			if value is String and String(value) == "" or (value is float and float(value) <= 0.0):
				b.erase(field)
			else:
				b[field] = value
			if b.is_empty():
				blocks.erase(cell_key)
			else:
				blocks[cell_key] = b
		editor.edit("Block " + field, change, rebuild)
	Form.option(Form.row(box, "BUILDING", "What stands on this block after REBUILD CITY (F6)"), ARCHETYPE_ITEMS,
		block.get("archetype", ""), func(v: Variant) -> void: set_field.call("archetype", v, true))
	if String(block.get("archetype", "")) == "solitaer":
		var types: Array = [["", "AUTO"]]
		for key: String in BuildingTypes.BIG:
			types.append([key, String(BuildingTypes.BIG[key].get("name", key))])
		Form.option(Form.row(box, "TYPE", "Which kind of high-rise"), types, block.get("type", ""),
			func(v: Variant) -> void: set_field.call("type", v, true))
	var arche := String(block.get("archetype", ""))
	if arche in ["", "solitaer", "tuerme"]:
		var height := float(block.get("height", 0.0))
		var max_height := float(Config.MAX_FLOORS) * Config.FLOOR_HEIGHT
		var floors_note := Label.new()
		var warn := Label.new()
		var on_height := func(v: float) -> void:
			floors_note.text = _height_text(v)
			warn.visible = v > max_height
			set_field.call("height", v, false)
		Form.spin(Form.row(box, "HEIGHT", "0 = random. The floor count follows the height (3 m per floor)"),
			height, 0.0, 150.0, 3.0, on_height, " m")
		box.add_child(floors_note)
		floors_note.text = _height_text(height)
		floors_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		floors_note.add_theme_font_size_override("font_size", 12)
		floors_note.add_theme_color_override("font_color", EditorTheme.COL_DIM)
		box.add_child(warn)
		warn.text = "Above %d m the upper part is solid – only %d floors can be entered." % [roundi(max_height),
			Config.MAX_FLOORS]
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.add_theme_font_size_override("font_size", 12)
		warn.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
		warn.visible = height > max_height
	var districts: Array = [["", "AUTO (%s)" % String(natural.get("name", ""))]]
	for key: String in Districts.DISTRICTS:
		districts.append([key, String(Districts.DISTRICTS[key].get("name", key))])
	Form.option(Form.row(box, "DISTRICT", "Look of the block and its streets – changes after REBUILD CITY (F6)"),
		districts, block.get("district", ""), func(v: Variant) -> void: set_field.call("district", v, true))
	if not editor.is_block_built(cell_key):
		Form.note(box, "Changed – press REBUILD CITY (F6) to see the real buildings.", EditorTheme.COL_NEUTRAL)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	Form.button(bar, "RESET BLOCK", func() -> void: editor.edit("Reset block", func() -> void: blocks.erase(cell_key)),
		"Back to what the city generator builds here")
	Form.button(bar, "REBUILD CITY (F6)", func() -> void: editor.rebuild_city(), "Build the city again with your changes")


func _building_form(box: VBoxContainer) -> void:
	var entry = editor.selected_building
	if entry == null or not is_instance_valid(entry.body):
		return
	Form.heading(box, editor.world.building_code(entry))
	Form.note(box, editor.world.describe(entry), EditorTheme.COL_TEXT)
	# Öffentlich oder privat – dasselbe wie die Türplakette im Spiel (grün / rot)
	if entry.public:
		Form.note(box, "PUBLIC – anyone may enter, no access needed (green door light)", EditorTheme.COL_CIVILIAN)
	else:
		Form.note(box, "PRIVATE – agents entering without access raise the alarm (red door light)", EditorTheme.COL_HOSTILE)
	if editor.world.shown_entry == entry and int(editor.world.shown_level) >= 0:
		Form.note(box, "OPEN: " + EditorWorld.level_name(entry, int(editor.world.shown_level)), EditorTheme.COL_CYAN)
	Form.note(box, "Choose the floor in the strip on the right (PAGE UP / PAGE DOWN). HOME closes the building.")
	var bar := HBoxContainer.new()
	box.add_child(bar)
	var house_id := LiveCity.house_id_of(entry) if editor.city_live != null else ""
	if house_id != "":
		# Freie Karte: kein Block – das Haus selbst bearbeiten (Größe, Tür, Fassade, Zentrale)
		Form.button(bar, "EDIT HOUSE", func() -> void:
			editor.select({"type": "house", "id": house_id}, false)
			editor.ui.show_inspector(), "Size, door, facade and faction of this house")
	else:
		var edit_block := func() -> void:
			var c: Vector3 = entry.body.global_position
			editor.select({"type": "block", "cell": CityEdits.block_key(Vector2i(roundi(c.x / Config.BLOCK_SPACING), roundi(c.z / Config.BLOCK_SPACING)))}, false)
		Form.button(bar, "EDIT BLOCK", edit_block, "Change what the city builds on this block")
	# Wer darf hinein? (dieselbe Liste wie BUILDING ACCESS im Personenformular, nur von der Hausseite)
	Form.separator(box)
	Form.heading(box, "PEOPLE WITH ACCESS")
	var holders: Array = editor.access_holders(entry)
	if holders.is_empty():
		Form.note(box, "Nobody has access yet.")
		if not entry.public:
			Form.note(box, "Faction HQs are chosen when the mission starts and are always private.")
	for id: String in holders:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		box.add_child(line)
		var unit := MissionData.find(editor.data, "units", id)
		var label := Label.new()
		label.text = "%s · %s" % [id, unit_name(unit)]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", EditorTheme.team_color(String(unit.get("team", ""))))
		line.add_child(label)
		Form.button(line, "SELECT", func() -> void: editor.select({"type": "unit", "id": id}, true), "Select this person")
		_delete_button(line, func() -> void: editor.toggle_access(id, entry), "Remove access")
	var others: Array = []
	for unit: Dictionary in editor.data["units"]:
		# Spinnen betreten keine Häuser – sie stehen nicht zur Wahl
		if not holders.has(String(unit["id"])) and not MissionData.is_spider(unit):
			others.append([String(unit["id"]), "%s  %s" % [String(unit["id"]), unit_name(unit)]])
	if not others.is_empty():
		Form.option(Form.row(box, "ADD PERSON", "This person may enter without raising the alarm"), [["", "—"]] + others, "",
			func(v: Variant) -> void:
				if String(v) != "":
					editor.toggle_access(String(v), entry))



# ==============================================================================
#  FREIE KARTE: STRASSE, HAUS, BLOCKFLÄCHE (Formulare zu CITY › ROADS / HOUSES)
# ==============================================================================

## Wie ein Knoten für den Nutzer heißt (nach der Zahl der Straßen daran)
## Meter ohne überflüssige Nachkommastelle: 9 / 5.5
static func _num(v: float) -> String:
	return str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


static func _end_word(degree: int) -> String:
	match degree:
		0, 1:
			return "DEAD END"
		2:
			return "BEND"
	return "JUNCTION"


## Straße: Gehwege, Laternen, Zebrastreifen je Ende, Markierungen – dazu teilen, begradigen, löschen. Jede Änderung
## ist ein Rückgängig-Schritt und sofort in der Stadt zu sehen (city_edit baut nur diese Straße und ihre Nachbarn).
func _road_form(box: VBoxContainer, id: String) -> void:
	var live = editor.city_live
	if live == null:
		return
	var r: Dictionary = live.roads().get(id, {})
	if r.is_empty():
		Form.note(box, "This street no longer exists.")
		return
	Form.heading(box, "STREET  " + id)
	var line: PackedVector2Array = live.centerline(id)
	var length := LiveCity.length_of(line)
	var a := String(r.get("a", ""))
	var b := String(r.get("b", ""))
	Form.note(box, "%d m · from %s to %s · one lane each way" % [roundi(length), _end_word(live.degree(a)).to_lower(),
		_end_word(live.degree(b)).to_lower()], EditorTheme.COL_TEXT)
	var change := func(fields: Dictionary, label: String) -> void:
		editor.city_edit(label, func(model) -> void: model.update_road(id, fields))
	var walk := LiveCity._walk(r)
	# Querschnitt (Straßenumbau 2026-10-21): Fahrbahn und Gehwege je Straße; Grenzen und Parkregel aus CityModel
	# (Regler mit Live-Vorschau: CITY › ROADS › EDIT, Tafel links)
	var cm: Script = live.lib("city_model.gd")
	var park := float(cm.get("WALK_PARKING")) if cm != null and cm.get("WALK_PARKING") != null else 5.0
	var walk_lo := float(cm.get("WALK_MIN")) if cm != null and cm.get("WALK_MIN") != null else 2.0
	var walk_hi := float(cm.get("WALK_MAX")) if cm != null and cm.get("WALK_MAX") != null else 8.0
	Form.spin(Form.row(box, "ROAD", "Width of the carriageway, curb to curb – one lane each way (standard 9 m)"),
		LiveCity._road_w(r), EditorRoads.ROAD_W_MIN, EditorRoads.ROAD_W_MAX, 0.5,
		func(v: float) -> void: change.call({"w": v}, "Road width"), " m")
	var walk_hint := "%s–%s m · curb parking needs %s m" % [_num(walk_lo), _num(walk_hi), _num(park)]
	Form.spin(Form.row(box, "SIDEWALK L", "Left sidewalk (seen from start to end), " + walk_hint),
		walk.x, walk_lo, walk_hi, 0.5, func(v: float) -> void: change.call({"walk": Vector2(v, walk.y)}, "Sidewalk width"), " m")
	Form.spin(Form.row(box, "SIDEWALK R", "Right sidewalk (seen from start to end), " + walk_hint),
		walk.y, walk_lo, walk_hi, 0.5, func(v: float) -> void: change.call({"walk": Vector2(walk.x, v)}, "Sidewalk width"), " m")
	if minf(walk.x, walk.y) < park - 0.01:
		Form.note(box, "No curb parking on a sidewalk under %s m." % _num(park), EditorTheme.COL_NEUTRAL)
	Form.option(Form.row(box, "LAMPS", "Street lights along this street"), LAMP_ITEMS, float(r.get("lamps", 30.0)),
		func(v: Variant) -> void: change.call({"lamps": float(v)}, "Street lights"))
	var cross: Variant = r.get("cross", Vector2i.ONE)
	var cross_v: Vector2i = cross if cross is Vector2i else Vector2i.ONE
	Form.check(box, "Neon crosswalk at the start", cross_v.x > 0, func(on: bool) -> void:
		change.call({"cross": Vector2i(1 if on else 0, cross_v.y)}, "Crosswalk"),
		"Pedestrians cross here – AUTO puts one at every junction")
	Form.check(box, "Neon crosswalk at the end", cross_v.y > 0, func(on: bool) -> void:
		change.call({"cross": Vector2i(cross_v.x, 1 if on else 0)}, "Crosswalk"),
		"Pedestrians cross here – AUTO puts one at every junction")
	Form.check(box, "Lane markings", bool(r.get("marks", true)), func(on: bool) -> void:
		change.call({"marks": on}, "Lane markings"), "White edge lines and the yellow centre line")
	Form.note(box, "Shape: drag the squares (junctions) and dots (bends) in the city – CITY › ROADS › EDIT (TAB).")
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	Form.button(bar, "EDIT SHAPE", func() -> void:
		editor.brush["road_mode"] = "edit"
		editor.open_city_mode("roads"), "Show the handles of this street")
	Form.button(bar, "SPLIT", func() -> void:
		if line.size() < 2:
			return
		var mid: Vector2 = LiveCity.point_at(line, length * 0.5)["point"]
		editor.city_edit("Split street", func(model) -> void: model.split_road(id, mid))
		editor.ui.toast("STREET SPLIT IN THE MIDDLE – A NEW JUNCTION POINT YOU CAN DRAG"),
		"Cut the street in the middle into two streets")
	var pts: Variant = r.get("pts", PackedVector2Array())
	if (pts is PackedVector2Array and (pts as PackedVector2Array).size() > 0) or (pts is Array and (pts as Array).size() > 0):
		Form.button(bar, "STRAIGHTEN", func() -> void:
			editor.city_edit("Straighten street", func(model) -> void: model.straighten_road(id)),
			"Remove all bends – a straight line between its two ends")
	_buttons(box, true, false, true)


## Haus der freien Karte: Typ, Größe, Etagen, Tür, Dach, Zentrale, neue Fassade, Etagen öffnen, Zutritt
func _house_form(box: VBoxContainer, id: String) -> void:
	var live = editor.city_live
	if live == null:
		return
	var h: Dictionary = live.houses().get(id, {})
	if h.is_empty():
		Form.note(box, "This house no longer exists.")
		return
	var entry = live.house_entry(id)
	Form.heading(box, "HOUSE  " + id)
	if entry != null:
		Form.note(box, editor.world.describe(entry), EditorTheme.COL_TEXT)
	var anchor: Variant = h.get("anchor", {})
	var anchored: bool = anchor is Dictionary and not (anchor as Dictionary).is_empty()
	if anchored:
		Form.note(box, "Stands at street %s – follows it when you move the street." % String((anchor as Dictionary).get("road", "")),
			EditorTheme.COL_CITY)
	else:
		Form.note(box, "Placed freely – not tied to a street.")
	var size := LiveCity._house_size(h)
	var side := LiveCity._door_side(h)
	var yaw := float(h.get("yaw", 0.0))
	var p := LiveCity._house_p(h)
	# Größe oder Tür eines angebundenen Hauses: neu einrasten, damit die Front an der Gehwegkante bleibt
	var change := func(fields: Dictionary, label: String) -> void:
		var out := fields.duplicate()
		if anchored and (out.has("size") or out.has("door")):
			var new_size: Vector3 = out.get("size", size)
			var new_side := int((out.get("door", {"side": side}) as Dictionary).get("side", side))
			var snap: Dictionary = live.snap_house(p, new_size, new_side, yaw, id)
			if snap.has("p"):
				out["p"] = LiveCity._v2(snap["p"])
				out["yaw"] = float(snap.get("yaw", yaw))
				if snap.get("anchor") is Dictionary and not (snap["anchor"] as Dictionary).is_empty():
					out["anchor"] = snap["anchor"]
		editor.city_edit(label, func(model) -> void: model.update_house(id, out))
	var types: Array = [["", "GENERIC"]]
	var hb: Script = live.lib("house_builder.gd")
	var gallery: Variant = hb.call("gallery") if hb != null else null
	if gallery is Array:
		types = []
		for g: Variant in gallery:
			if g is Dictionary:
				types.append([String((g as Dictionary).get("key", "")), String((g as Dictionary).get("name", "")).to_upper()])
	Form.option(Form.row(box, "TYPE", "Kind of building (big types come later with FILL LOT)"), types,
		String(h.get("type", "")), func(v: Variant) -> void: change.call({"type": String(v)}, "House type"))
	Form.spin(Form.row(box, "FRONT", "Width along the door wall"), size.x, 4.0, 80.0, 0.5,
		func(v: float) -> void: change.call({"size": Vector3(v, size.y, size.z)}, "House size"), " m")
	Form.spin(Form.row(box, "DEPTH", "From the door wall to the back"), size.z, 4.0, 80.0, 0.5,
		func(v: float) -> void: change.call({"size": Vector3(size.x, size.y, v)}, "House size"), " m")
	var floors := roundi(size.y / Config.FLOOR_HEIGHT) if size.y > 0.0 else 0
	Form.spin(Form.row(box, "FLOORS", "0 = automatic from type and district · [ ] in the HOUSES tool"), float(floors), 0.0,
		float(Config.MAX_FLOORS), 1.0, func(v: float) -> void:
			change.call({"size": Vector3(size.x, float(int(v)) * Config.FLOOR_HEIGHT, size.z)}, "House height"))
	Form.option(Form.row(box, "DOOR", "Door wall – at a street the house turns so the door faces it (V)"), DOOR_ITEMS, side,
		func(v: Variant) -> void: change.call({"door": {"side": int(v), "off": 0.0}}, "House door"))
	Form.option(Form.row(box, "ROOF", "Can agents walk on the roof?"), ROOF_ITEMS, String(h.get("roof", "auto")),
		func(v: Variant) -> void: change.call({"roof": String(v)}, "House roof"))
	# KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“): house.basement 0..2, AUTO = Feld fehlt (null schreibt es
	# weg, city_model._house_from). Ein Keller bringt den Aufzug mit; das Haus wird live neu gebaut (Signatur).
	var basement_v: Variant = h.get("basement")
	var basement_now: Variant = "auto"
	if basement_v is int or basement_v is float:
		basement_now = int(basement_v)
	Form.option(Form.row(box, "BASEMENT", "Floors below the street – reached by the lift (a basement brings one), " +
		"a tunnel or a street entrance · CITY › UNDERGROUND (U) draws tunnels"), BASEMENT_ITEMS, basement_now,
		func(v: Variant) -> void:
			var fields := {"basement": null}   # AUTO: Feld weg
			if str(v) != "auto":
				fields["basement"] = int(v)
			change.call(fields, "House basement"))
	# VERSIEGELTE STRASSENTÜREN (Nutzer 2026-10-20: „gebäude eingänge entfernen, sodass manche gebäude nur durch tunnel zu
	# erreichen“): house.sealed = [] | "all" | [Seiten 0..3 wie DOOR]. Hier nur ALLE auf / ALLE zu – einzelne Türen setzt
	# CITY › UNDERGROUND; eine Teilliste bleibt stehen, bis man hier etwas anderes wählt.
	var sealed_v: Variant = h.get("sealed", [])
	var sealed_now := "open"
	var door_items: Array = SEALED_ITEMS.duplicate()
	if sealed_v is String and String(sealed_v) == "all":
		sealed_now = "all"
	elif sealed_v is Array and not (sealed_v as Array).is_empty():
		sealed_now = "some"
		door_items.append(["some", "%d OF 4 SEALED" % (sealed_v as Array).size(),
			"Single doors sealed with CITY › UNDERGROUND – choose ALL OPEN or ALL SEALED to replace"])
	Form.option(Form.row(box, "STREET DOORS", "Seal the street doors: the house is then reached only through a tunnel, a " +
		"street entrance or a bridge (and the lift inside)"), door_items, sealed_now, func(v: Variant) -> void:
			if str(v) == "open":
				change.call({"sealed": []}, "Street doors")
			elif str(v) == "all":
				change.call({"sealed": "all"}, "Street doors"))
	if sealed_now != "open" and entry != null and editor.interiors != null and editor.interiors.has_method("has_way_in") \
			and not bool(editor.interiors.call("has_way_in", entry)):
		Form.note(box, "NO WAY IN – nobody can enter this house. Add a tunnel or a street entrance (CITY › UNDERGROUND, U) " +
			"or a bridge (CITY › BRIDGES, Y).", EditorTheme.COL_HOSTILE)
	Form.option(Form.row(box, "FACTION HQ", "This house becomes the headquarters of a faction (always private, guarded)"),
		FACTION_ITEMS, String(h.get("faction", "")), func(v: Variant) -> void: change.call({"faction": String(v)}, "Faction HQ"))
	# Radar auf dem Dach jeder Zentrale (faction_squads, hq_radar.gd): Hinweis, wie man den Nachschub kappt
	if String(h.get("faction", "")) != "":
		Form.note(box, "RADAR ON THE ROOF – an agent hacks it up there (8 s, witnesses blow the cover) or blows it up " +
			"(explosives only). The HQ then sends no more squads, guards or street people (script: FACTION HQ DOWN).",
			EditorTheme.COL_CYAN)
		if String(h.get("roof", "auto")) == "none":
			Form.note(box, "ROOF is NO ROOF ACCESS – agents may not get up to the radar; then it can only be blown up. " +
				"Set ROOF to AUTO or WALKABLE ROOF to allow hacking.", EditorTheme.COL_ITEM)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	Form.button(bar, "NEW FACADE", func() -> void:
		var cm: Script = live.lib("city_model.gd")
		var seed: Variant = cm.call("new_seed") if cm != null else null
		change.call({"seed": int(seed) if seed is int else (randi() & 0x7FFFFFFF)}, "New facade")
		editor.ui.toast("NEW FACADE – THE FLOOR PLANS INSIDE STAY THE SAME"),
		"Roll a new look for the outside (windows, ads, colours)")
	if entry != null:
		Form.button(bar, "OPEN FLOORS", func() -> void:
			editor.select_building(entry)
			editor.show_level(entry, 0), "Cut the house open and look at its floors (PAGE UP / DOWN)")
	# Zutritt über die Kennung des Hauses: bleibt gültig, wenn das Haus mit seiner Straße wandert
	if entry != null:
		Form.separator(box)
		Form.heading(box, "PEOPLE WITH ACCESS")
		var holders: Array = editor.access_holders(entry)
		if holders.is_empty():
			Form.note(box, "Nobody yet.")
		for unit_id: Variant in holders:
			var holder := String(unit_id)
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 4)
			box.add_child(line)
			var unit := MissionData.find(editor.data, "units", holder)
			var label := Label.new()
			label.text = "%s · %s" % [holder, unit_name(unit)]
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.add_theme_color_override("font_color", EditorTheme.team_color(String(unit.get("team", ""))))
			line.add_child(label)
			_delete_button(line, func() -> void: editor.toggle_access(holder, entry), "Remove access")
		var others: Array = []
		for unit: Dictionary in editor.data["units"]:
			if not holders.has(String(unit["id"])) and not MissionData.is_spider(unit):
				others.append([String(unit["id"]), "%s  %s" % [String(unit["id"]), unit_name(unit)]])
		if not others.is_empty():
			Form.option(Form.row(box, "ADD PERSON", "This person may enter without raising the alarm"), [["", "—"]] + others,
				"", func(v: Variant) -> void:
					if String(v) != "":
						editor.toggle_access(String(v), entry))
	_buttons(box, true, true, true)


## Blockfläche (von Straßen umschlossen): gepflastert, Boden oder Rasen
func _face_form(box: VBoxContainer, at: Variant) -> void:
	var live = editor.city_live
	if live == null or not (at is Array) or (at as Array).size() < 2:
		return
	var p := Vector2(float(at[0]), float(at[1]))
	Form.heading(box, "CITY BLOCK")
	Form.note(box, "The area your streets enclose. Pedestrians walk on paved blocks; bare ground and grass are walkable too.")
	var current: String = live.face_fill(p)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for item: Array in FILL_ITEMS:
		var fill := String(item[0])
		var title := String(item[1])
		var b := Button.new()
		b.text = title
		b.tooltip_text = String(item[2])
		b.toggle_mode = true
		b.button_pressed = fill == current
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			editor.city_edit("Block fill", func(model) -> void: live.set_face_fill(model, p, fill))
			editor.ui.toast("BLOCK: " + title))
		grid.add_child(b)
