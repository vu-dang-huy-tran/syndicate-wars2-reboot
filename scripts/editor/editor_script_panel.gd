extends RefCounted
## editor_script_panel.gd – Die Reiter SCRIPT und MISSION des Missionseditors (aus editor_inspector.gd gelöst):
##   SCRIPT    Missionsprüfung, Ziele (der Reihe nach), Niederlage, Regeln WENN … DANN … – die Skriptsprache
##   MISSION   Titel, Briefing, Kampagne und Seite (PLAY AS), Stadtleben, Zwischensequenzen
##
## Ziel: „Person X töten und zurück zur Zone Y“ soll eine Sache von Klicks sein. Deshalb:
##   - Vorlagen (+ ADD OBJECTIVE ▾ …) nehmen die Auswahl – oder lassen das Ding in der Stadt anklicken
##     (mission_editor.start_script_pick), statt eine Hex-Kennung aus einer Liste suchen zu lassen.
##   - Jede Bedingung/Aktion erklärt sich in einer Zeile, Sätze nennen Rollen und Zielnummern statt Kennungen.
##   - Jeder Eintrag der Missionsprüfung springt zu der Karte, die ihn verursacht (reveal: hinscrollen, aufblitzen).
##
## Jede Änderung läuft wie im Inspektor über editor.edit(bezeichnung, änderung): ein Rückgängig-Schritt, danach
## werden die Reiter neu gebaut. Was SPÄTER feuert (ein Klick in die Stadt nach einer Vorlage), holt sein Ziel frisch
## aus editor.data (_entry): Nach einem Rückgängig gehören die alten Dictionaries nicht mehr zur Mission.
##
## Aufgeklappte Regelkarten merkt sich diese Datei selbst (_open) – NIE im Regel-Dictionary, sonst stünde der
## Anzeigezustand in der gespeicherten JSON-Datei.
##
## Die Regeln SIND das Ereignis-System (mission_data.gd): Auslöser = Bedingung (Agent berührt Objekt, Objekt zerstört,
## Zähler, Countdown …), Ereignis = Aktionen (Tor absenken, Feinde erscheinen lassen, Ton, Explosion …). Der Inspektor
## legt solche Regeln in zwei Klicks an („+ WHEN TOUCHED ▾“ → Reaktion): trigger_items/reaction_items liefern die
## Menüs, add_reaction_rule/add_trigger_rule/add_gate_rule bauen die Regel und lassen das fehlende Ding gleich in der
## Stadt anklicken. Objekte und Props liegen unter data.city (nicht oben in der Mission) – _pick_list/_pick_find
## lösen das für jede Auswahlart auf.

const MissionData = preload("res://scripts/mission/mission_data.gd")
const WorldEnvironmentBuilder = preload("res://scripts/world/world_environment_builder.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Inspector = preload("res://scripts/editor/editor_inspector.gd")
const EditorAudioField = preload("res://scripts/editor/editor_audio_field.gd")
## Seiten und Kampagnen (MISSION-Reiter: CAMPAIGN, POSITION, PLAY AS) – reine Daten
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Levels = preload("res://scripts/world/levels.gd")

## Anzeigenamen – überall dieselben Wörter: PERSON (eine Figur), PEOPLE (mehrere), ZONE, WEAPON, ITEM (Missionsgegenstand
## aus cargo.gd: Koffer, Datenkern – liegt wie eine Waffe in items[], ist aber keine)
const COND_NAMES := {
	"start": "MISSION STARTS", "time": "TIME PASSED", "dead": "PERSON IS DEAD", "all_dead": "ALL HOSTILES DEAD",
	"in_zone": "AGENT OR PERSON IN ZONE", "persuaded": "PERSON PERSUADED", "taken": "WEAPON OR ITEM TAKEN",
	"flag": "FLAG IS SET",
	"objective": "OBJECTIVE DONE", "agents_dead": "ALL AGENTS DEAD", "alarm": "ALARM RAISED",
	"touched": "AGENT TOUCHES OBJECT", "destroyed": "OBJECT DESTROYED", "damaged": "OBJECT HIT",
	"counter": "COUNTER REACHES", "timer": "TIMER RUNS OUT", "health": "PERSON HURT", "cover_blown": "COVER BLOWN",
	"hq_down": "FACTION HQ DOWN", "delivered": "ITEM DELIVERED TO ZONE",
	"orders_done": "PERSON FINISHED ORDERS", "orders_step": "PERSON DID AN ORDER STEP",
	"bomb_armed": "BOMB IS ARMED", "body_found": "BODY FOUND",
}
const ACT_NAMES := {
	"message": "SHOW MESSAGE", "cutscene": "PLAY CUTSCENE", "wait": "WAIT", "flag": "SET FLAG",
	"alarm": "ALARM PEOPLE (ATTACK)", "spawn": "SPAWN / MAKE APPEAR", "move": "SEND PERSON TO ZONE",
	"win": "WIN MISSION", "fail": "FAIL MISSION",
	"remove": "REMOVE (DESPAWN)", "destroy": "DESTROY OBJECTS", "move_object": "MOVE OBJECT (GATE, DOOR, LIFT)",
	"sound": "PLAY SOUND", "music": "CHANGE MUSIC", "explode": "EXPLOSION", "shake": "SHAKE SCREEN",
	"kill": "KILL PEOPLE", "heal": "HEAL AGENTS", "give": "GIVE WEAPON TO AGENTS", "counter": "CHANGE COUNTER",
	"timer": "START / STOP TIMER", "rule": "ENABLE / DISABLE RULE",
	"orders": "PERSON RUNS ORDERS", "orders_stop": "PERSON STOPS ORDERS",
	"detonate": "DETONATE BOMB",
}
## Gruppen der Auswahllisten: [Überschrift, [Arten in dieser Reihenfolge]] – eine Art, die in keiner Gruppe steht,
## erscheint in KEINEM Menü (_kind_items läuft nur über die Gruppen)
const COND_GROUPS := [["PEOPLE", ["dead", "persuaded", "health", "all_dead", "agents_dead", "orders_done", "orders_step"]],
	["DETECTION", ["cover_blown", "alarm", "body_found"]], ["PLACES", ["in_zone"]],
	["OBJECTS", ["touched", "damaged", "destroyed"]], ["FACTIONS", ["hq_down"]],
	["WEAPONS & ITEMS", ["taken", "delivered", "bomb_armed"]],
	["TIME", ["start", "time", "timer"]], ["SCRIPT", ["objective", "flag", "counter"]]]
const ACT_GROUPS := [["STORY", ["message", "cutscene", "sound", "music"]],
	["PEOPLE", ["spawn", "remove", "alarm", "move", "kill", "orders", "orders_stop"]], ["OBJECTS", ["move_object", "destroy"]],
	["EFFECTS", ["explode", "detonate", "shake"]], ["AGENTS", ["heal", "give"]], ["SCRIPT", ["wait", "flag", "counter", "timer", "rule"]],
	["END", ["win", "fail"]]]
## Eine Zeile Erklärung unter jeder Bedingung/Aktion (und Tooltip in den Listen)
const COND_HINTS := {
	"start": "True once, the moment the mission begins.",
	"time": "Counts from the start of the mission.",
	"dead": "True once this person is killed.",
	"all_dead": "Every hostile is dead or persuaded.",
	"in_zone": "True while they stand inside the zone.",
	"persuaded": "An agent converted this person with the Persuadertron.",
	"taken": "An agent picked up this weapon or mission item.",
	"flag": "True after a rule ran SET FLAG with this name.",
	"objective": "True once that objective is done.",
	"agents_dead": "The whole squad is dead.",
	"alarm": "A hostile spotted the squad – or a rule ran ALARM PEOPLE.",
	"touched": "True while they stand within REACH of the object – a switch, a terminal, a door.",
	"destroyed": "True once the object is wrecked – by weapons, an explosion or DESTROY OBJECTS.",
	"damaged": "True once the object is hit (0 %) – or has taken at least this much damage.",
	"counter": "Compares a number that CHANGE COUNTER counts up or down (never changed = 0).",
	"timer": "True once the countdown of START / STOP TIMER with this name has run out.",
	"health": "True while they are hurt down to this share of their health (or worse).",
	"cover_blown": "True once an agent who is NOT disguised is hunted – attacked or chased by anyone, or WANTED by the " +
		"police. A Clone Shield disguise holds until an enemy hit lands. Stays true until that agent disguises again.",
	"hq_down": "True once that faction's HQ is cut off – an agent hacked the radar on its roof, the radar was blown up, " +
		"or the HQ itself was destroyed. It then sends no more squads, guards or street people. Stays true.",
	"delivered": "True while the item is inside the zone – carried by a living agent (or a person following ORDERS) " +
		"who stands in it, or lying on the ground in it. If the carrier dies, the item falls where they fell.",
	"orders_done": "True once this person has done the last step of these orders (orders that LOOP never finish). " +
		"The orders themselves are made in the person's form: ORDERS.",
	# REMOTE EXPLOSIVE der Figuren (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer
	# Regel-Aktion zum Zünden.“) – NOT allein ist schon vor dem Anheften wahr, darum der Hinweis auf ORDER STEP
	"bomb_armed": "True while a REMOTE EXPLOSIVE this person planted (PLACE BOMB in his ORDERS) is still stuck on, live. " +
		"NOT + PERSON DID AN ORDER STEP (his PLACE BOMB step), COMBINE ALL = it is gone: taken off by an agent, shot or blown up.",
	"body_found": "True once somebody saw this person's body, checked it and reported it – a citizen, the police, his own " +
		"comrades – or caught an agent dragging it. Empty = any body of the mission. Sunk in water or dissolved = never found. " +
		"Use it as FAIL to make the player hide the body (left-click it to drag, right-click to throw).",
	"orders_step": "True once this person has done this step of his orders – chain events to it: when the bomb is " +
		"placed, show a message, start a timer, alarm the guards …",
}
## FACTION HQ DOWN: welche Zentrale (HQ) und was mit ihr geschehen sein muss (WHEN) – Werte wie in der Missionsdatei
const HQ_WHAT_ITEMS := [
	["supply_cut", "CUT OFF (ANY WAY)", "Radar hacked or destroyed, or the HQ destroyed – no more reinforcements"],
	["radar_down", "RADAR DOWN", "The radar on the roof is hacked or blown up"],
	["radar_hacked", "RADAR HACKED", "An agent hacked the radar on the roof (8 s, watch out for witnesses)"],
	["radar_destroyed", "RADAR DESTROYED", "The radar was blown up – explosives only, bullets just spark"],
	["hq_destroyed", "HQ DESTROYED", "The HQ building itself was blown up or burnt out"],
]
const HQ_WHAT_WORDS := {"supply_cut": "CUT OFF", "radar_down": "RADAR DOWN", "radar_hacked": "RADAR HACKED",
	"radar_destroyed": "RADAR DESTROYED", "hq_destroyed": "DESTROYED"}
## COVER BLOWN: wer gejagt sein muss (WHO) und von wem (BY) – Werte wie in der Missionsdatei ("agent_1".."agent_4")
const COVER_BY_ITEMS := [
	["any", "ANYONE", "Any side hunting the agent counts"],
	["police", "POLICE (OR WANTED)", "Police officers, patrol cars and drones – or the agent is WANTED"],
	["church", "CHURCH", "Zealots and priests of the Church"],
	["militia", "MILITIA", "Militia soldiers and spiders"],
	["unguided", "UNGUIDED", "Unguided punks"],
	["syndicate", "RIVAL AGENTS", "Agents of a rival syndicate"],
	["mission", "MISSION ENEMIES", "People placed in this mission (guards, targets …)"],
]
const COVER_BY_WORDS := {"police": "POLICE", "church": "CHURCH", "militia": "MILITIA", "unguided": "UNGUIDED",
	"syndicate": "RIVAL AGENTS", "mission": "MISSION ENEMIES"}
const PICK_GATE := "CLICK THE GATE PARTS THAT SHOULD SINK (AGAIN = REMOVE) – ENTER WHEN DONE"
const PICK_TROOPS := "CLICK THE TROOPS THAT SHOULD STORM OUT (AGAIN = REMOVE) – ENTER WHEN DONE"
const ACT_HINTS := {
	"message": "Shown at the bottom of the screen.",
	"cutscene": "The rule waits until the cutscene has played.",
	"wait": "The next actions of this rule come this much later.",
	"flag": "Other rules and objectives can check it with FLAG IS SET.",
	"alarm": "They hunt the squad; also counts as ALARM RAISED.",
	"spawn": "People, objects, weapons and items set to APPEARS: BY SCRIPT appear in the city.",
	"move": "Walks there, then guards the spot.",
	"win": "Ends the mission as won, with this text.",
	"fail": "Ends the mission as lost, with this text.",
	"remove": "They vanish without a fight – people leave the mission, objects, weapons and items disappear " +
		"(an item an agent carries too).",
	"destroy": "Wrecks the objects with their own destruction effect.",
	"move_object": "Slides or turns the object away from where it was placed – gates sink, doors slide, lifts rise.",
	"sound": "Plays an audio file – everywhere, at a zone or at an object.",
	"music": "Replaces the game music; no file = back to the normal music.",
	"explode": "A blast that hurts everyone nearby and wrecks objects.",
	"detonate": "Sets off every REMOTE EXPLOSIVE this person planted (PLACE BOMB in his ORDERS) – even after he died; a car " +
		"bomb takes the car and everyone inside with it. Already taken off or blown up: nothing happens. The player is not blamed.",
	"shake": "Shakes the camera – also during cutscenes.",
	"kill": "These people die on the spot.",
	"heal": "Every living agent gets back this share of their health.",
	"give": "Every living agent gets this weapon or equipment.",
	"counter": "Counts up or down (or sets it) – COUNTER REACHES checks it.",
	"timer": "A countdown on screen – TIMER RUNS OUT fires when it reaches zero.",
	"rule": "Switches another rule on (it can run again) or off.",
	"orders": "He leaves his post and follows these orders step by step (walk, plant a bomb, take a briefcase …) – " +
		"made in his form: ORDERS. Running orders start again from step 1.",
	# unit_orders.stop wendet THEN des Satzes an – nicht immer „zurück auf Posten“
	"orders_stop": "He stops following his orders and does what their THEN says: stay there, go back to his post, " +
		"or leave the map.",
}
## Was ein Klick in die Stadt für ein Feld sucht: Markerarten, die zählen, Wort, Aufforderung, Hinweis ohne
## Kandidaten. "object" = Originalobjekt ODER Straßenmöbel (ein "object"-Feld nimmt beide, mission_data.find_object);
## "original" = nur Originalobjekte (MOVE OBJECT – Props haben keinen eigenen Körper zum Schieben).
## Die Kandidaten selbst liefert _pick_list: Objekte und Props liegen unter data.city, nicht oben in der Mission.
const PICKS := {
	"unit": {"kinds": ["unit"], "word": "PERSON", "prompt": "CLICK THE PERSON IN THE CITY – ESC CANCELS",
		"none": "NO PEOPLE YET – PLACE ONE WITH ENEMY (3), PERSON (4) OR SPIDER (M), THEN CHOOSE IT ON THE CARD"},
	"zone": {"kinds": ["zone"], "word": "ZONE", "prompt": "CLICK THE ZONE IN THE CITY – ESC CANCELS",
		"none": "NO ZONES YET – PLACE ONE WITH ZONE (7), THEN CHOOSE IT ON THE CARD"},
	"item": {"kinds": ["item"], "word": "ITEM", "prompt": "CLICK THE WEAPON OR ITEM IN THE CITY – ESC CANCELS",
		"none": "NOTHING ON THE GROUND YET – PLACE A WEAPON OR A MISSION ITEM (BRIEFCASE …) WITH ITEM (5), " +
			"THEN CHOOSE IT ON THE CARD"},
	"object": {"kinds": ["object", "prop"], "word": "OBJECT", "prompt": "CLICK THE OBJECT IN THE CITY – ESC CANCELS",
		"none": "NO OBJECTS YET – PLACE ONE WITH ORIGINALS (B) OR FURNITURE (0), THEN CHOOSE IT ON THE CARD"},
	"original": {"kinds": ["object"], "word": "OBJECT",
		"prompt": "CLICK THE GATE, DOOR OR OBJECT THAT SHOULD MOVE – ESC CANCELS",
		"none": "NO ORIGINAL OBJECTS YET – PLACE ONE WITH ORIGINALS (B), THEN CHOOSE IT ON THE CARD"},
}
## Mehrfachauswahl: in welche Liste einer Aktion ein Treffer dieser Markerart gehört
const THING_FIELDS := {"unit": "units", "object": "objects", "prop": "objects", "item": "items"}
const PICK_PEOPLE := "CLICK PEOPLE IN THE CITY (AGAIN = REMOVE) – ENTER WHEN DONE"
const PICK_OBJECTS := "CLICK OBJECTS IN THE CITY (AGAIN = REMOVE) – ENTER WHEN DONE"
const PICK_THINGS := "CLICK PEOPLE, OBJECTS, WEAPONS OR ITEMS IN THE CITY (AGAIN = REMOVE) – ENTER WHEN DONE"
const PICK_AMBUSH := "CLICK THE ENEMIES THAT SHOULD APPEAR – ENTER WHEN DONE"
const PICK_ESCORT := "CLICK THE PERSON TO ESCORT – ESC CANCELS"
const PICK_ESCORT_ZONE := "CLICK THE ZONE THE PERSON MUST REACH – ESC CANCELS"
## ITEM DELIVERED TO ZONE: erst der Gegenstand, dann die Zone (_ask_deliver)
const PICK_DELIVER_ITEM := "CLICK THE ITEM THAT MUST BE BROUGHT (BRIEFCASE …) – ESC CANCELS"
const PICK_DELIVER_ZONE := "CLICK THE ZONE THE ITEM MUST BE BROUGHT TO – ESC CANCELS"
## Höhe eines Objekts ohne Katalogmaße (SINK / RAISE / SLIDE) – ein übliches Tor
const FALLBACK_SIZE := 3.0
## So weit unter den Boden sinkt ein Tor über seine eigene Höhe hinaus: bündig abgesenkt flimmerte die Oberkante
## mit der Straße (z-fighting) und Figuren stolperten über die Kante
const SINK_EXTRA := 0.2
## Lautstärke-Spannen (dB) für Ton, Musik und Sprachzeilen
const VOLUME_MIN := -40.0
const VOLUME_MAX := 12.0
## Beschriftung links in den Zeilen der Karten: schmaler als Form.LABEL_WIDTH, damit Liste, ⌖ und SELECT
## nebeneinander passen, ohne dass „C3D8  RIVAL AGENT“ abgeschnitten wird (längere Wörter machen die Spalte selbst breiter)
const CAPTION_W := 60.0
const TIME_LIMIT := 300.0
## So lange gilt die Liste aller Missionsdateien (CAMPAIGN ORDER) – der MISSION-Reiter baut bei jeder Änderung neu
const MISSION_LIST_MS := 2000

## Einträge der Vorlagen-Menüs (Kennung = Index)
const GOAL_EMPTY := 0
const GOAL_KILL := 1
const GOAL_REACH := 2
const GOAL_ESCORT := 3
const GOAL_PERSUADE := 4
const GOAL_TAKE := 5
const GOAL_ALL_DEAD := 6
const GOAL_DESTROY := 7
const GOAL_DELIVER := 8      # Gegenstand in eine Zone bringen (Koffer stehlen und hinbringen, Nutzer 2026-10-12)
const FAIL_AGENTS := 0
const FAIL_SURVIVE := 1
const FAIL_TIME := 2
const FAIL_COVER := 3
## Auslöser der Schnellmenüs (trigger_items – Kennung = Index): „+ MOVE THIS WHEN ▾“, „PLAY WHEN ▾“
const TRIG_START := 0
const TRIG_TIME := 1
const TRIG_ZONE := 2
const TRIG_TOUCHED := 3
const TRIG_DESTROYED := 4
const TRIG_HIT := 5
const TRIG_DIES := 6
const TRIG_PERSUADED := 7
const TRIG_TAKEN := 8
const TRIG_FLAG := 9
const TRIG_ALARM := 10
const TRIG_OBJECTIVE := 11
const TRIG_TIMER := 12
const TRIG_COVER := 13      # nur ANHÄNGEN: Tor-, Erscheinen- und Zwischensequenz-Menüs teilen die Kennungen
const TRIG_HQ_DOWN := 14
## Gegenstand in eine Zone gebracht: Gegenstand und Zone werden nacheinander angeklickt (gibt es nur einen Koffer bzw.
## nur eine Zone, steht er/sie schon drin) – Tor öffnet sich, Zwischensequenz, Fluchtwagen erscheint …
const TRIG_DELIVERED := 15
## Reaktionen der Schnellmenüs (reaction_items – Kennung = Index): „+ WHEN TOUCHED ▾“ usw. im Inspektor
const REACT_CUTSCENE := 0
const REACT_SPAWN := 1
const REACT_MOVE_OBJECT := 2
const REACT_EXPLODE := 3
const REACT_SOUND := 4
const REACT_MESSAGE := 5
const REACT_ALARM := 6
const REACT_TIMER := 7
const REACT_FLAG := 8
const REACT_WIN := 9
const REACT_FAIL := 10
const REACT_EMPTY := 11
const REACT_GATE_TROOPS := 12   # Torteile sinken, Truppen erscheinen per Skript und greifen an (nur ANHÄNGEN)
## Kurzwort der Reaktion im Namen der neuen Regel („TOUCH OBJECT 3F9A → OPEN GATE“), Index wie REACT_*
const REACT_WORDS := ["CUTSCENE", "AMBUSH", "OPEN GATE", "EXPLOSION", "SOUND", "MESSAGE", "ALARM", "TIMER", "FLAG",
	"WIN", "FAIL", "", "GATE + TROOPS"]

var editor   # mission_editor.gd
## Schlüssel der Karte, zu der der nächste Aufbau springt: Kennung von Ziel/Regel/Zwischensequenz, "fail#n" für eine
## Niederlage-Zeile, "objectives" für die Zielliste. Wird beim Springen geleert.
var focus_id := ""
var _open := {}          # Regel-ID -> aufgeklappt? (nur Editorzustand, nie in die Mission)
var _cards := {}         # Schlüssel wie focus_id -> Control der Karte im zuletzt gebauten Reiter
var _rule_views := {}    # Regel-ID -> [zugeklappt, aufgeklappt] – Umschalten ohne Neuaufbau (Textfelder behalten Fokus)
var _goal_menu: MenuButton
var _fail_menu: MenuButton
var _compact := {}       # Rahmen der kleinen Knöpfe (einmal gebaut, von allen geteilt)
var _missions: Array[Dictionary] = []   # MissionData.list_missions, zuletzt gelesen um _missions_ms (CAMPAIGN ORDER)
var _missions_ms := -1
var _swatches := {}      # Farbe (HTML) -> kleines Farbfeld für die Auswahllisten CAMPAIGN / PLAY AS


func _init(mission_editor) -> void:
	editor = mission_editor


# ==============================================================================
#  LISTEN FÜR AUSWAHLFELDER
# ==============================================================================

func _unit_items(prefix: Array = []) -> Array:
	var items: Array = prefix.duplicate()
	for unit: Dictionary in editor.data["units"]:
		items.append([String(unit["id"]), "%s  %s" % [unit["id"], Inspector.unit_name(unit)]])
	return items


## Für SPAWN: wer durch das Skript erscheint, steht oben – die anderen sind noch von Anfang an da und werden beim
## Ankreuzen zu APPEARS: BY SCRIPT (_apply_things)
func _spawn_items() -> Array:
	return _scripted_first(_unit_items(), "units")


## Einträge [id, Text] umsortieren: BY SCRIPT oben, die übrigen mit Vermerk dahinter (list: units/items/objects)
func _scripted_first(items: Array, list: String) -> Array:
	var first: Array = []
	var later: Array = []
	for item: Array in items:
		var id := String(item[0])
		var entry := MissionData.find_object(editor.data, id) if list == "objects" else MissionData.find(editor.data, list, id)
		if MissionData.is_scripted(entry):
			first.append(item)
		else:
			later.append([id, String(item[1]) + "  (at start – becomes BY SCRIPT)"])
	return first + later


## Objekte für Auswahllisten: Originalobjekte („3F9A  BARRIER“), dann Straßenmöbel („1B2C  STREET LIGHT“).
## props = false: nur Originalobjekte (MOVE OBJECT – Props können sich nicht bewegen). groups: Überschriften dazu
## (nur für Form.option – Form.multi kennt keine Trennzeilen).
func _object_items(props := true, groups := false) -> Array:
	var items: Array = []
	var objects := _city("objects")
	if groups and props and not objects.is_empty():
		items.append([Form.SEP, "ORIGINAL OBJECTS"])
	for obj: Variant in objects:
		if obj is Dictionary:
			items.append([String(obj.get("id", "")), "%s  %s" % [obj.get("id", ""), _object_title(obj)]])
	if not props:
		return items
	var furniture := _city("props")
	if groups and not furniture.is_empty():
		items.append([Form.SEP, "STREET FURNITURE"])
	for prop: Variant in furniture:
		if prop is Dictionary:
			items.append([String(prop.get("id", "")), "%s  %s" % [prop.get("id", ""), _object_title(prop)]])
	return items


## Name eines Objekts oder Props in Großbuchstaben: Katalogname ohne Klammerzusatz („BARRIER“) bzw. Möbelsorte
func _object_title(entry: Dictionary) -> String:
	if entry.has("kind") and not entry.has("asset"):
		var spec: Dictionary = CityEdits.PROP_KINDS.get(String(entry.get("kind", "")), {})
		return String(spec.get("name", String(entry.get("kind", "")).replace("_", " ").to_upper()))
	var asset := String(entry.get("asset", ""))
	var name := String((editor.asset_info(asset) as Dictionary).get("name_en", asset))
	var cut := name.rfind(" (")
	if cut > 0 and name.ends_with(")"):
		name = name.substr(0, cut)
	return name.to_upper() if name != "" else "OBJECT"


## Andere Regeln für ENABLE / DISABLE RULE (die eigene fehlt: sich selbst schaltet man mit ONLY ONCE)
func _rule_items(except_id: String) -> Array:
	var items: Array = [["", "– choose rule –"]]
	for rule: Dictionary in editor.data["rules"]:
		var id := String(rule.get("id", ""))
		if id == except_id:
			continue
		var off := "  (OFF)" if not bool(rule.get("enabled", true)) else ""
		items.append([id, String(rule.get("name", id)) + off])
	return items


## Liste der Stadt (city.objects / city.props) – leer, wenn es sie nicht gibt
func _city(key: String) -> Array:
	var city: Variant = editor.data.get("city", {})
	if not (city is Dictionary):
		return []
	var list: Variant = (city as Dictionary).get(key, [])
	return list if list is Array else []


func _city_entry(key: String, id: String) -> Dictionary:
	for entry: Variant in _city(key):
		if entry is Dictionary and String((entry as Dictionary).get("id", "")) == id:
			return entry
	return {}


## Kandidaten einer Auswahlart (PICKS) – Personen/Zonen/Waffen oben in der Mission, Objekte und Props unter data.city
func _pick_list(kind: String) -> Array:
	match kind:
		"unit":
			return editor.data["units"]
		"zone":
			return editor.data["zones"]
		"item":
			return editor.data["items"]
		"object":
			return _city("objects") + _city("props")
		"original":
			return _city("objects")
	return []


## Eintrag einer Auswahlart mit dieser Kennung – {} wenn es ihn (so) nicht gibt
func _pick_find(kind: String, id: String) -> Dictionary:
	if id == "":
		return {}
	match kind:
		"unit":
			return MissionData.find(editor.data, "units", id)
		"zone":
			return MissionData.find(editor.data, "zones", id)
		"item":
			return MissionData.find(editor.data, "items", id)
		"object":
			return MissionData.find_object(editor.data, id)
		"original":
			return _city_entry("objects", id)
	return {}


func _zone_items() -> Array:
	var items: Array = []
	for zone: Dictionary in editor.data["zones"]:
		items.append([String(zone["id"]), "%s (%s)" % [zone.get("name", zone["id"]), zone["id"]]])
	return items


## Dinge am Boden („8C2F  BRIEFCASE“, „1A2B  UZI“): Missionsgegenstände (cargo) zuerst, dann die Waffen. groups:
## Überschriften MISSION ITEMS / WEAPONS dazu – nur für Form.option (Form.multi kennt keine Trennzeilen) und nur, wenn
## es Gegenstände gibt (eine reine Waffenmission sieht aus wie vorher).
func _item_items(groups := false) -> Array:
	var cargo: Array = []
	var weapons: Array = []
	for item: Dictionary in editor.data["items"]:
		var entry: Array = [String(item["id"]),
			"%s  %s" % [item["id"], Weapons.display_name(String(item.get("weapon", ""))).to_upper()]]
		if MissionData.is_cargo_item(item):
			cargo.append(entry)
		else:
			weapons.append(entry)
	if not groups or cargo.is_empty():
		return cargo + weapons
	var items: Array = [[Form.SEP, "MISSION ITEMS"]]
	items.append_array(cargo)
	if not weapons.is_empty():
		items.append([Form.SEP, "WEAPONS"])
		items.append_array(weapons)
	return items


## Liegt dieses Ding als Missionsgegenstand (Koffer …) statt als Waffe da?
func _is_cargo(item_id: String) -> bool:
	return MissionData.is_cargo_item(MissionData.find(editor.data, "items", item_id))


## Vorgabe für ITEM DELIVERED: der erste Missionsgegenstand in items[] – only: nur, wenn es GENAU einen gibt (Vorlagen
## und Schnellmenüs lassen sonst anklicken, statt still den falschen Koffer einzutragen). "" = keiner.
func _cargo_default(only := false) -> String:
	var found := ""
	for item: Dictionary in editor.data["items"]:
		if not MissionData.is_cargo_item(item):
			continue
		if found != "":
			return "" if only else found
		found = String(item["id"])
	return found


## Vorgabe für ITEM DELIVERED: die erste Zone – only: nur, wenn es genau eine gibt
func _zone_default(only := false) -> String:
	var zones: Array = editor.data["zones"]
	if zones.is_empty() or (only and zones.size() != 1) or not (zones[0] is Dictionary):
		return ""
	return String((zones[0] as Dictionary).get("id", ""))


func _cutscene_items() -> Array:
	var items: Array = []
	for scene: Dictionary in editor.data["cutscenes"]:
		items.append([String(scene["id"]), String(scene.get("name", scene["id"]))])
	return items


func _objective_items() -> Array:
	var items: Array = []
	var goals: Array = editor.data["objectives"]
	for i in goals.size():
		var goal: Dictionary = goals[i]
		items.append([String(goal["id"]), "#%d %s" % [i + 1, MissionData.objective_text(goal, editor.data)]])
	return items


## Arten einer Auswahlliste in Gruppen: [[SEP, "PEOPLE"], [art, Name, Erklärung], …]. current bleibt immer drin,
## auch wenn der Zusammenhang sie sonst nicht anbietet (alte Dateien).
func _kind_items(groups: Array, names: Dictionary, hints: Dictionary, allowed: Array, current := "") -> Array:
	var items: Array = []
	for group: Array in groups:
		var kinds: Array = []
		for kind: String in group[1]:
			if allowed.has(kind) or kind == current:
				kinds.append(kind)
		if kinds.is_empty():
			continue
		items.append([Form.SEP, String(group[0])])
		for kind: String in kinds:
			items.append([kind, String(names.get(kind, kind)), String(hints.get(kind, ""))])
	return items


## Welche Bedingungen passen wohin: Ein Ziel „MISSION STARTS“ wäre sofort erfüllt, „ALL AGENTS DEAD“ als Ziel ein
## Widerspruch; eine Niederlage beim Start ebenso.
func _cond_allowed(context: String) -> Array:
	var kinds: Array = MissionData.COND_KINDS.duplicate()
	if context == "objective":
		kinds.erase(MissionData.COND_START)
		kinds.erase(MissionData.COND_AGENTS_DEAD)
	elif context == "fail":
		kinds.erase(MissionData.COND_START)
	return kinds


## Alle Merker der Mission (gesetzt oder geprüft), sortiert – für die ▾-Liste neben FLAG
func _all_flags() -> Array:
	return _all_names(MissionData.COND_FLAG, MissionData.ACT_FLAG, "flag")


func _all_counters() -> Array:
	return _all_names(MissionData.COND_COUNTER, MissionData.ACT_COUNTER, "counter")


func _all_timers() -> Array:
	return _all_names(MissionData.COND_TIMER, MissionData.ACT_TIMER, "timer")


## Alle Namen eines Feldes (Merker, Zähler, Countdown), die eine Bedingung prüft oder eine Aktion setzt – sortiert
func _all_names(cond_kind: String, act_kind: String, field: String) -> Array:
	var found := {}
	for cond: Dictionary in _all_conditions():
		if String(cond.get("if", "")) == cond_kind and String(cond.get(field, "")) != "":
			found[String(cond[field])] = true
	for action: Dictionary in _all_actions():
		if String(action.get("do", "")) == act_kind and String(action.get(field, "")) != "":
			found[String(action[field])] = true
	var names: Array = found.keys()
	names.sort()
	return names


## Jede Bedingung der Mission (Ziele, Niederlage, Regeln)
func _all_conditions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Dictionary = editor.data
	var lists: Array = [data["fail"]]
	for goal: Dictionary in data["objectives"]:
		lists.append(goal.get("when", []))
	for rule: Dictionary in data["rules"]:
		lists.append(rule.get("when", []))
	for list: Variant in lists:
		for cond: Variant in (list if list is Array else []):
			if cond is Dictionary:
				out.append(cond)
	return out


## Jede Aktion aller Regeln
func _all_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rule: Dictionary in editor.data["rules"]:
		for action: Variant in rule.get("do", []):
			if action is Dictionary:
				out.append(action)
	return out


## Vorgabe für ein neues FLAG IS SET: der erste Merker, den eine Regel schon setzt – sonst passt nichts zusammen
func _default_flag() -> String:
	return _first_name(_all_actions(), "do", MissionData.ACT_FLAG, "flag",
		String(MissionData.new_condition(MissionData.COND_FLAG).get("flag", "")))


## Erster Name eines Feldes in entries (Bedingungen: key "if", Aktionen: key "do") der Art kind – sonst fallback.
## So nimmt eine neue Prüfung den Zähler, den eine Regel schon ändert, und eine neue Änderung den, der schon geprüft
## wird: Prüfen und Setzen passen von selbst zusammen.
func _first_name(entries: Array, key: String, kind: String, field: String, fallback: String) -> String:
	for entry: Dictionary in entries:
		if String(entry.get(key, "")) == kind and String(entry.get(field, "")).strip_edges() != "":
			return String(entry[field])
	return fallback


## Ein Name, den es in names noch nicht gibt: base1, base2 … (neuer Countdown aus einer Vorlage)
func _fresh_name(base: String, names: Array) -> String:
	var n := 1
	while names.has("%s%d" % [base, n]):
		n += 1
	return "%s%d" % [base, n]


## Kennung der Auswahl, wenn sie zur gesuchten Art passt ("unit" nimmt auch einen Wegpunkt – er gehört einer Person;
## "object" ein Originalobjekt oder ein Straßenmöbel)
func _selected(kind: String) -> String:
	var sel: Dictionary = editor.selection
	var type := String(sel.get("type", ""))
	var kinds: Array = PICKS[kind]["kinds"]
	# Wegpunkt und Befehlsschritt gehören einer Person – sie zählen wie die Person
	if not kinds.has(type) and not (kind == "unit" and (type == "waypoint" or type == "order_step")):
		return ""
	var id := String(sel.get("id", ""))
	return id if not _pick_find(kind, id).is_empty() else ""


func _zone_word(zone_id: String) -> String:
	return MissionData.zone_name(editor.data, zone_id).to_upper()


func _weapon_word(item_id: String) -> String:
	var item := MissionData.find(editor.data, "items", item_id)
	return Weapons.display_name(String(item.get("weapon", item_id))).to_upper()


## „OBJECT 3F9A“ bzw. „STREET LIGHT 1B2C“ – dieselben Wörter wie die Sätze der Regelliste
func _object_word(id: String) -> String:
	return MissionData.object_ref(editor.data, id).to_upper()


func _thing_word(kind: String, id: String) -> String:
	match kind:
		"zone":
			return "ZONE " + _zone_word(id)
		"item":
			return "%s %s (%s)" % ["ITEM" if _is_cargo(id) else "WEAPON", id, _weapon_word(id)]
		"object", "original", "prop":
			return _object_word(id)
	if MissionData.is_spider(MissionData.find(editor.data, "units", id)):
		return "SPIDER " + id
	return "PERSON " + id


# ==============================================================================
#  KLEINE BAUSTEINE
# ==============================================================================

## Zeile mit schmaler Beschriftung (siehe CAPTION_W)
func _row(parent: Control, caption: String, hint := "") -> HBoxContainer:
	var row := Form.row(parent, caption, hint)
	row.add_theme_constant_override("separation", 4)
	if row.get_child_count() > 0:
		(row.get_child(0) as Control).custom_minimum_size.x = CAPTION_W
	return row


## Kleiner Knopf (⌖, SELECT, ▲, ▼ …): engerer Rahmen, damit die Auswahlliste daneben Platz behält
func _small(parent: Control, text: String, on_press: Callable, tooltip := "") -> Button:
	if _compact.is_empty():
		var edge := Color(0.36, 0.40, 0.92, 0.8)
		_compact = {
			"normal": EditorTheme.box(EditorTheme.COL_BUTTON, edge, 5, 1, 3.0),
			"hover": EditorTheme.box(EditorTheme.COL_BUTTON_HOVER, EditorTheme.COL_CYAN.darkened(0.2), 5, 1, 3.0),
			"pressed": EditorTheme.box(EditorTheme.COL_BUTTON_PRESSED, EditorTheme.COL_CYAN, 5, 1, 3.0),
			"disabled": EditorTheme.box(Color(0.08, 0.07, 0.16), Color(0.2, 0.2, 0.3), 5, 1, 3.0),
		}
	var b := Form.button(parent, text, on_press, tooltip)
	b.add_theme_font_size_override("font_size", 12)
	for key: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(key, _compact[key])
	b.add_theme_stylebox_override("hover_pressed", _compact["pressed"])
	return b


## ✕ einer Karte oder Zeile: rot, mit Tooltip, WAS gelöscht wird
func _delete_button(parent: Control, on_press: Callable, tooltip: String) -> Button:
	var b := Form.button(parent, "✕", on_press, tooltip)
	b.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	b.add_theme_color_override("font_hover_color", EditorTheme.COL_HOSTILE.lightened(0.3))
	return b


func _caption_label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	label.add_theme_font_size_override("font_size", 12)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


## Erklärzeile unter einer Bedingung/Aktion: Form.hint, etwas zurückgenommen – sie steht unter JEDER Zeile und soll
## die Bedienelemente nicht übertönen
func _explain(parent: Control, text: String) -> Label:
	var label := Form.hint(parent, text)
	label.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.2))
	label.add_theme_font_size_override("font_size", 12)
	return label


func _sentence(parent: Control, text: String) -> Label:
	return Form.note(parent, text, EditorTheme.COL_CYAN)


## Aufklappmenü aus Texten; on_pick bekommt den Index
func _menu(parent: Control, text: String, texts: Array, tips: Array, on_pick: Callable, tooltip := "") -> MenuButton:
	var m := MenuButton.new()
	m.text = text
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.tooltip_text = tooltip
	var popup := m.get_popup()
	for i in texts.size():
		popup.add_item(String(texts[i]), i)
		if i < tips.size():
			popup.set_item_tooltip(i, String(tips[i]))
	popup.id_pressed.connect(func(id: int) -> void: on_pick.call(id))
	parent.add_child(m)
	return m


## Aufklappmenü aus Arten mit Gruppen (siehe _kind_items); on_pick bekommt die Art
func _kind_menu(parent: Control, text: String, entries: Array, on_pick: Callable, tooltip := "") -> MenuButton:
	var m := MenuButton.new()
	m.text = text
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.tooltip_text = tooltip
	var popup := m.get_popup()
	var kinds: Array = []
	for entry: Array in entries:
		if String(entry[0]) == Form.SEP:
			popup.add_separator(String(entry[1]))
			continue
		popup.add_item(String(entry[1]), kinds.size())
		if entry.size() > 2 and String(entry[2]) != "":
			popup.set_item_tooltip(popup.item_count - 1, String(entry[2]))
		kinds.append(String(entry[0]))
	popup.id_pressed.connect(func(id: int) -> void: on_pick.call(kinds[id]))
	parent.add_child(m)
	return m


# ==============================================================================
#  SPRINGEN: Karte zeigen, hinscrollen, aufblitzen
# ==============================================================================

func _focus_key(kind: String, id: String) -> String:
	if kind == "fail":
		return "fail#" + id
	if kind == "objective" and id == "":
		return "objectives"
	return id


## Karte merken; ist sie die gesuchte, gleich hinspringen
func _register(key: String, control: Control) -> void:
	if key == "":
		return
	_cards[key] = control
	if focus_id != "" and key == focus_id:
		focus_id = ""
		_reveal_card(control)


## Zeigt die Karte von Regel/Ziel/Niederlage ("fail", id = Nummer) im SCRIPT-Reiter bzw. einer Zwischensequenz im
## MISSION-Reiter: Reiter öffnen, hinscrollen, kurz aufblitzen lassen, Regel aufklappen. "brief" (Dossier, Kartenmarker,
## INTEL-Seite – so nennt MissionData.references die Verweise des Briefings) zeigt der BRIEFING-Reiter.
func reveal(kind: String, id: String) -> void:
	if kind == "brief":
		_reveal_brief(id)
		return
	if kind == "squad":
		# „AGENT n STARTS DISGUISED AS THIS PERSON“ (MissionData.references): der Agent, nicht der SCRIPT-Reiter
		editor.select({"type": "agent", "index": int(id)}, true)
		editor.ui.show_inspector()
		return
	if kind == "orders":
		# „ORDERS A OF 5F75 – STEP 3: …“ (MissionData.references): die Person – ihr Formular zeigt die Befehle
		editor.select({"type": "unit", "id": id}, true)
		editor.ui.show_inspector()
		return
	var key := _focus_key(kind, id)
	focus_id = key
	if kind == "rule" and id != "":
		_open[id] = true
	if kind == "cutscene":
		editor.ui.show_mission(true)
	else:
		editor.ui.show_script(true)
	if focus_id != key:
		return   # der Reiter wurde eben neu gebaut und ist beim Aufbau schon hingesprungen
	# Kein Neuaufbau (der Reiter war schon offen und aktuell): die Karte steht schon da
	var card: Variant = _cards.get(key)
	if card != null and is_instance_valid(card) and not (card as Control).is_queued_for_deletion() \
			and (card as Control).is_inside_tree():
		focus_id = ""
		if kind == "rule":
			_set_rule_open(id, true)
		_reveal_card(card)


## Eigene Koroutine: Erst nach dem Sortieren der Container (verzögert, bei verschachtelten Karten zwei Durchgänge)
## stimmen Lage und Höhe der neuen Karte – dann hinscrollen und 0,6 s aufblitzen lassen.
func _reveal_card(card: Control) -> void:
	var tree := card.get_tree() if card.is_inside_tree() else null
	if tree == null:
		return
	for _pass in 2:
		await tree.process_frame
	if not is_instance_valid(card) or card.is_queued_for_deletion() or not card.is_inside_tree():
		return
	var scroll := _scroll_of(card)
	if scroll != null:
		# Beide Rechtecke VOR dem Rollen messen: Die Kinder rücken erst beim nächsten Sortieren nach
		var view := scroll.get_global_rect()
		var rect := card.get_global_rect()
		if rect.size.y <= view.size.y - 16.0:
			if rect.position.y < view.position.y or rect.end.y > view.end.y:
				scroll.ensure_control_visible(card)
		else:
			# höher als der sichtbare Ausschnitt: den Anfang zeigen, nicht das Ende
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical + int(rect.position.y - view.position.y) - 8)
	card.modulate = Color(1.9, 1.9, 2.3)
	var tween := card.create_tween()
	tween.tween_property(card, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _scroll_of(control: Control) -> ScrollContainer:
	var node := control.get_parent()
	while node != null:
		if node is ScrollContainer:
			return node
		node = node.get_parent()
	return null


func _set_rule_open(rule_id: String, on: bool) -> void:
	_open[rule_id] = on
	var views: Array = _rule_views.get(rule_id, [])
	if views.size() == 2 and is_instance_valid(views[0]) and is_instance_valid(views[1]):
		(views[0] as Control).visible = not on
		(views[1] as Control).visible = on


# ==============================================================================
#  MISSIONSPRÜFUNG
# ==============================================================================

## Fehler als Zeilen: Datenprüfung (mission_data) plus die Prüfungen gegen die gebaute Stadt. Für PLAY und die
## Anzeige „⚠ N PROBLEMS“ oben.
func error_texts() -> Array[String]:
	var out := MissionData.validate(editor.data)
	for entry: Dictionary in _world_entries():
		if String(entry["level"]) == "error":
			out.append(String(entry["text"]))
	return out


## Probleme EINES Dings (für sein Formular): [{text, level, fix_text, fix}] – fix_text "" = keine Sofortlösung
func object_problems(kind: String, id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _all_entries():
		if String(entry["kind"]) != kind or String(entry["id"]) != id:
			continue
		var fix: Array = _data_fix(entry) if not entry.has("fix") else [String(entry["fix_text"]), entry["fix"]]
		out.append({"text": String(entry["text"]), "level": String(entry["level"]), "fix_text": String(fix[0]),
			"fix": fix[1]})
	return out


func _all_entries() -> Array[Dictionary]:
	var out := MissionData.validate_entries(editor.data)
	out.append_array(_world_entries())
	return out


## Sofortlösung für einen Eintrag der Datenprüfung: [Knopftext, Callable] (leer, wenn es keine gibt)
func _data_fix(entry: Dictionary) -> Array:
	var id := String(entry["id"])
	match String(entry.get("code", "")):
		"no_route":
			return ["+ PATROL ROUTE (6)", func() -> void:
				editor.select({"type": "unit", "id": id}, false)
				editor.start_patrol_tool()]
		"never_spawned":
			# Figur, Waffe, Objekt oder Prop – beim Klick frisch gesucht (der Knopf kann einen Rückgängig-Schritt überleben)
			return ["APPEAR AT START", func() -> void:
				var thing := MissionData.find_thing(editor.data, id)
				if not thing.is_empty():
					editor.edit("Appear at start", func() -> void: thing["spawn"] = MissionData.SPAWN_START)]
		"disguise_missing":
			# Die kopierte Person ist weg (oder eine Spinne): Der Agent behält die Rolle, sieht aber nicht mehr wie sie aus
			return ["USE THE ROLE ONLY", func() -> void:
				var squad: Array = editor.data["squad"]
				var index := int(id)
				if index >= 0 and index < squad.size() and squad[index] is Dictionary:
					var slot: Dictionary = squad[index]
					editor.edit("Disguise role only", func() -> void: slot["disguise_unit"] = "")]
		"orders_idle":
			# Befehle, die nichts startet (orders_data.validate): ab Missionsbeginn laufen lassen
			var set_id := String(entry.get("set", ""))
			return ["START AT MISSION START", func() -> void:
				var unit := MissionData.find(editor.data, "units", id)
				var order_set := MissionData.OrdersData.find_set(unit, set_id)
				if not order_set.is_empty():
					editor.edit("Orders start", func() -> void: order_set["start"] = MissionData.OrdersData.START_AT_START)]
	return ["", Callable()]


## Prüfungen, die die GEBAUTE Stadt brauchen (nur der Editor kennt sie): Dinge auf Dächern ohne Zugang und auf
## Etagen eines Hauses, das es so nicht mehr gibt (Block umgeplant, Gelände verändert – nach REBUILD steht dort ein
## anderes Haus). Personen auf Dächern sind KEIN Fehler: Ein Späher dort oben ist gewollt.
func _world_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if editor.world == null:
		return out
	var data: Dictionary = editor.data
	var goal_zones := {}   # Zonen, die ein Ziel verlangt – nur dann ist ein unerreichbares Dach ein Fehler
	for goal: Dictionary in data["objectives"]:
		for cond: Dictionary in goal.get("when", []):
			# Hinkommen ODER etwas hinbringen: beides verlangt, dass ein Agent dort stehen kann
			if String(cond.get("if", "")) in [MissionData.COND_IN_ZONE, MissionData.COND_DELIVERED]:
				goal_zones[String(cond.get("zone", ""))] = true
	var squad: Array = data["squad"]
	for i in squad.size():
		_place_check(out, squad[i], "squad", str(i), "Agent %d" % (i + 1), "stands", "error")
	for unit: Dictionary in data["units"]:
		var id := String(unit["id"])
		if MissionData.is_spider(unit):
			continue   # die Spinne steht AUF dem, was darunter ist (auch nach einem Umbau) – keine Etage, kein Zutritt
		_place_check(out, unit, "unit", id, id, "", "")
		var points: Array = unit.get("patrol", {}).get("points", [])
		for p in points.size():
			if points[p] is Dictionary:
				_place_check(out, points[p], "unit", id, "Waypoint %d of %s" % [p + 1, id], "", "")
		var access: Array = unit.get("access", []) if unit.get("access", []) is Array else []
		for anchor: Variant in access:
			if editor.access_building(anchor) == null:
				var forget := func() -> void: editor.edit("Remove missing access", func() -> void: access.erase(anchor))
				out.append({"text": "%s may enter a building that no longer exists." % id, "level": "hint", "kind": "unit",
					"id": id, "fix_text": "REMOVE IT", "fix": forget})
	for item: Dictionary in data["items"]:
		_place_check(out, item, "item", String(item["id"]),
			("Item %s" if MissionData.is_cargo_item(item) else "Weapon %s") % item["id"], "lies", "error")
	for zone: Dictionary in data["zones"]:
		var zone_id := String(zone["id"])
		_place_check(out, zone, "zone", zone_id, "Zone %s" % zone.get("name", zone_id), "lies",
			"error" if goal_zones.has(zone_id) else "hint")
	return out


## Ein Ding in einer Etage oder auf einem Dach prüfen. roof_level: "" = Dach nie melden (Personen), sonst die Stufe.
func _place_check(out: Array[Dictionary], holder: Dictionary, kind: String, id: String, name: String, verb: String,
		roof_level: String) -> void:
	var level := int(holder.get("level", 0))
	if level <= 0 or not (holder.get("pos") is Array):
		return
	var world = editor.world
	var pos := MissionData.v3(holder["pos"])
	# KELLER (intern 28/29, auf Platte -1/-2): das Haus des Grundrisses oder einer seiner Tunnelhälften – und den Keller muss
	# es noch geben (Keller weggenommen, Haus neu gewürfelt). Keller sind nie ein Dach, auch wenn 28 > floor_count ist.
	var basement := Levels.is_basement(level)
	var entry = world.building_for(pos, level) if basement else world.building_at(pos)
	var floors := int(entry.floor_count) if entry != null else 0
	var roof := entry != null and not basement and level >= floors
	var changed: bool = entry == null or not bool(world.has_level(entry, level))
	if not changed:
		# In einer Etage liegt alles auf dem Boden; auf dem Dach darf es höher stehen (Brüstung, Aufbauten)
		var dy := pos.y - float(world.level_y(entry, level))
		changed = dy < -1.0 or dy > (3.0 if roof else 1.0)
	var street := func() -> void:
		editor.edit("Move to street", func() -> void:
			var p: Array = holder["pos"]
			holder["level"] = 0
			p[1] = snappedf(Terrain.ground_at(float(p[0]), float(p[2])), 0.01))
	if changed:
		var fixes: Array = []
		if entry != null:
			var target: int = world.clamp_level(entry, level)   # Keller, den es nicht mehr gibt: der tiefste, sonst Erdgeschoss
			var snap := func() -> void:
				editor.edit("Snap to floor", func() -> void:
					holder["level"] = target
					(holder["pos"] as Array)[1] = snappedf(float(editor.world.level_y(entry, target)), 0.01))
			fixes.append({"text": "SNAP TO FLOOR", "call": snap})
		fixes.append({"text": "MOVE TO STREET", "call": street})
		out.append({"text": "%s was on %s of a building that changed." % [name, Levels.label(level, roof)], "level": "error",
			"kind": kind, "id": id, "fix_text": String(fixes[0]["text"]), "fix": fixes[0]["call"], "fixes": fixes})
		return
	if roof_level != "" and roof and not bool(world.roof_reachable(entry)):
		var top := maxi(floors - 1, 0)
		var down := func() -> void:
			editor.edit("Move to top floor", func() -> void:
				holder["level"] = top
				(holder["pos"] as Array)[1] = snappedf(float(editor.world.level_y(entry, top)), 0.01))
		out.append({"text": "%s %s on a roof agents cannot reach." % [name, verb], "level": roof_level, "kind": kind,
			"id": id, "fix_text": "MOVE TO TOP FLOOR", "fix": down,
			"fixes": [{"text": "MOVE TO TOP FLOOR", "call": down}, {"text": "MOVE TO STREET", "call": street}]})


## Kasten oben in SCRIPT und MISSION: jeder Eintrag ein flacher Knopf, der zur Ursache springt. Fehler gelb mit ⚠,
## Hinweise gedimmt mit · – Hinweise halten PLAY nie auf.
func _check_box(box: VBoxContainer) -> void:
	var errors: Array[Dictionary] = []
	var hints: Array[Dictionary] = []
	for entry: Dictionary in _all_entries():
		if String(entry["level"]) == "error":
			errors.append(entry)
		else:
			hints.append(entry)
	var ok := errors.is_empty()
	var card := Form.card(box, EditorTheme.COL_CIVILIAN if ok else EditorTheme.COL_NEUTRAL)
	var head: Label
	if ok:
		head = Form.note(card, "MISSION CHECK: ready to play", EditorTheme.COL_CIVILIAN)
	else:
		head = Form.note(card, "MISSION CHECK: %d problem%s – click one to go there" % [errors.size(),
			"" if errors.size() == 1 else "s"], EditorTheme.COL_NEUTRAL)
	head.add_theme_font_size_override("font_size", 13)
	for entry: Dictionary in errors:
		Form.link(card, "⚠ " + String(entry["text"]), func() -> void: _open_entry(entry), EditorTheme.COL_NEUTRAL,
			"Click to show it")
	for entry: Dictionary in hints:
		Form.link(card, "· " + String(entry["text"]), func() -> void: _open_entry(entry), EditorTheme.COL_DIM,
			"Only a hint – the mission plays anyway. Click to show it.")


## Klick auf einen Eintrag der Prüfung: Skriptkarte zeigen oder das Ding in der Stadt auswählen
func _open_entry(entry: Dictionary) -> void:
	var kind := String(entry["kind"])
	var id := String(entry["id"])
	match kind:
		"rule", "objective", "fail", "cutscene":
			reveal(kind, id)
		"unit", "zone", "item":
			# Fehler eines Befehlsschritts (orders_data.validate): gleich den Schritt wählen, nicht nur die Person
			var step: Variant = entry.get("order_step")
			editor.select(step if step is Dictionary else {"type": kind, "id": id}, true)
			editor.ui.show_inspector()
		"object", "prop":
			# Markerart aus den Daten: ein Eintrag "object" kann auf ein Prop zeigen (gemeinsames Feld "object")
			var type := MissionData.thing_kind(editor.data, id)
			editor.select({"type": type if type in ["object", "prop"] else kind, "id": id}, true)
			editor.ui.show_inspector()
		"squad":
			editor.select({"type": "agent", "index": int(id)}, true)
			editor.ui.show_inspector()
		"brief":
			_reveal_brief(id, entry)


## Briefing-Karte zeigen (editor_briefing_panel.gd). Mit entry: Eintrag der Prüfung – einer ohne Kennung gehört dem
## Briefing selbst, das Feld sagt der Text (reveal_entry). Fehlt die Tafel (vor dem Aufbau), bleibt der MISSION-Reiter.
func _reveal_brief(id: String, entry: Dictionary = {}) -> void:
	var panel = editor.ui.get("briefing_panel") if editor.ui != null else null
	if panel == null:
		if editor.ui != null:
			editor.ui.show_mission(true)
		return
	if entry.is_empty():
		panel.reveal(id)
	else:
		panel.reveal_entry(entry)


# ==============================================================================
#  SCRIPT (Ziele, Niederlage, Regeln)
# ==============================================================================

func build_script(box: VBoxContainer) -> void:
	Inspector.clear(box)
	var data: Dictionary = editor.data
	_check_box(box)

	_register("objectives", Form.heading(box, "OBJECTIVES – IN THIS ORDER"))
	Form.note(box, "The mission is WON when the last objective is done. Objective 2 only counts after objective 1, and so on.")
	var goals: Array = data["objectives"]
	for i in goals.size():
		_objective_card(box, goals, i)
	_goal_menu = _menu(box, "+ ADD OBJECTIVE ▾", _goal_texts(), [
		"An objective without conditions – add them yourself",
		"Uses the selected person – or click one in the city",
		"Uses the selected zone – or click one in the city",
		"Persuade the person, then bring them to the zone – and the mission fails if they die",
		"Convert the person with the Persuadertron",
		"Uses the selected weapon or item on the ground – or click one in the city",
		"Every hostile must be dead or persuaded",
		"Wreck an object – uses the selected object or furniture, or click one in the city",
		"Steal a mission item (briefcase …) and carry it into a zone – uses the selected item or zone, " +
			"otherwise click them in the city",
	], _on_goal_menu, "Templates use the selected person, zone, weapon, item or object – or let you click one in the city")

	Form.separator(box)
	Form.heading(box, "DEFEAT – IF ANY OF THESE HAPPENS")
	var fail: Array = data["fail"]
	for i in fail.size():
		_defeat_card(box, fail, i)
	_fail_menu = _menu(box, "+ ADD DEFEAT ▾", _fail_texts(), [
		"The mission is lost when the whole squad is dead",
		"The mission is lost if this person dies – uses the selected person or a click in the city",
		"The mission is lost after %d seconds – change the time on the card" % int(TIME_LIMIT),
		"The mission is lost the moment an agent who is not disguised is hunted – a Clone Shield disguise holds " +
			"until an enemy hit. Uses the selected agent, otherwise any agent",
	], _on_fail_menu, "What loses the mission")

	Form.separator(box)
	Form.heading(box, "RULES – WHEN … THEN …")
	Form.note(box, "Rules drive the mission: open with a cutscene, trigger an ambush when an agent enters a zone, " +
		"spawn reinforcements after a kill, set flags that other rules and objectives check.")
	var rules: Array = data["rules"]
	for i in rules.size():
		_rule_card(box, rules, i)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	var add_rule := Form.button(bar, "+ RULE", _add_empty_rule, "A new rule: WHEN mission starts THEN … – change both")
	add_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var intro := Form.button(bar, "+ INTRO CUTSCENE", add_intro, "Play a cutscene when the mission starts")
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Zweite Zeile: Tarnung aufgeflogen → Reaktion (Mission verloren, Tor + Truppen …) in zwei Klicks
	var cover_bar := HBoxContainer.new()
	cover_bar.add_theme_constant_override("separation", 6)
	box.add_child(cover_bar)
	var texts: Array = []
	var tips: Array = []
	for item: Array in reaction_items():
		texts.append(String(item[0]))
		tips.append(String(item[1]) if item.size() > 1 else "")
	_menu(cover_bar, "+ WHEN COVER IS BLOWN ▾", texts, tips, func(reaction: int) -> void:
		add_reaction_rule(_new_condition(MissionData.COND_COVER_BLOWN), reaction),
		"An agent who is not disguised is hunted – then … (open a gate and send troops, fail the mission …). " +
		"Uses the selected agent, otherwise any agent")


func _objective_card(box: VBoxContainer, goals: Array, index: int) -> void:
	var goal: Dictionary = goals[index]
	var goal_id := String(goal.get("id", ""))
	var card := Form.card(box, EditorTheme.COL_CIVILIAN.darkened(0.3))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	card.add_child(top)
	var number := Label.new()
	number.text = "OBJECTIVE #%d" % (index + 1)
	number.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(number)
	Form.spacer(top)
	var up := _small(top, "▲", func() -> void: editor.edit("Objective order", func() -> void:
		goals.remove_at(index)
		goals.insert(index - 1, goal)), "Move up – objectives are done in this order")
	up.disabled = index == 0
	var down := _small(top, "▼", func() -> void: editor.edit("Objective order", func() -> void:
		goals.remove_at(index)
		goals.insert(index + 1, goal)), "Move down")
	down.disabled = index >= goals.size() - 1
	_delete_button(top, func() -> void: editor.edit("Delete objective", func() -> void: goals.remove_at(index)),
		"Delete objective #%d" % (index + 1))
	# Titel auf eigener Zeile in voller Breite (vorher neben #1 abgeschnitten); leer = der Befehl aus den Bedingungen
	var bare := goal.duplicate()
	bare["text"] = ""
	var auto := MissionData.objective_text(bare, editor.data)
	var own := String(goal.get("text", ""))
	var set_title := func(v: String) -> void: editor.edit("Objective text", func() -> void: goal["text"] = v)
	var title := Form.line(card, own, set_title, auto)
	title.tooltip_text = own if own != "" else "What the player reads. Empty = \"%s\"" % auto
	_mode_row(card, goal)
	var conds: Array = goal["when"]
	for i in conds.size():
		_condition_row(card, conds, i, "objective", goal_id)
	_add_condition_menu(card, conds, "objective")
	_register(goal_id, card.get_parent())


func _defeat_card(box: VBoxContainer, fail: Array, index: int) -> void:
	var card := Form.card(box, EditorTheme.COL_HOSTILE.darkened(0.35))
	_condition_row(card, fail, index, "fail", "")
	_register("fail#%d" % index, card.get_parent())


## Regelkarte, auf- und zuklappbar. Zugeklappt: Name, Satz, ▲▼ / ⧉ / ✎ / ✕ – so liest sich die Logik der Mission auf
## einen Blick. Offen ist die neueste Regel (und jede, zu der gesprungen wird oder die man selbst aufklappt).
## Eine ausgeschaltete Regel (ACTIVE AT START aus) steht gedimmt mit „(OFF)“ da: Sie wartet auf ENABLE RULE.
func _rule_card(box: VBoxContainer, rules: Array, index: int) -> void:
	var rule: Dictionary = rules[index]
	var rule_id := String(rule.get("id", ""))
	var name := String(rule.get("name", ""))
	var enabled := bool(rule.get("enabled", true))
	var card := Form.card(box, EditorTheme.COL_ZONE.darkened(0.35 if enabled else 0.6))
	var open := bool(_open.get(rule_id, index == rules.size() - 1)) or (focus_id != "" and focus_id == rule_id)
	var sentence := MissionData.rule_text(rule, editor.data)
	var delete := func() -> void: editor.edit("Delete rule", func() -> void: rules.remove_at(index))
	var closed := VBoxContainer.new()
	closed.add_theme_constant_override("separation", 2)
	card.add_child(closed)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	closed.add_child(head)
	var shown := (name if name != "" else "(no name)") + ("" if enabled else "  (OFF)")
	var title := Form.link(head, shown, func() -> void: _set_rule_open(rule_id, true),
		EditorTheme.COL_TEXT if enabled else EditorTheme.COL_DIM,
		"Open this rule" if enabled else "Open this rule – it is OFF until an ENABLE / DISABLE RULE action switches it on")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rule_order_buttons(head, rules, index)
	_small(head, "⧉", func() -> void: _duplicate_rule(rules, index), "Duplicate this rule (right below it)")
	_small(head, "✎", func() -> void: _set_rule_open(rule_id, true), "Edit this rule")
	_delete_button(head, delete, "Delete rule '%s'" % name)
	_sentence(closed, sentence)

	var opened := VBoxContainer.new()
	opened.add_theme_constant_override("separation", 4)
	card.add_child(opened)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	opened.add_child(top)
	Form.line(top, name, func(v: String) -> void: editor.edit("Rule name", func() -> void: rule["name"] = v), "Rule name")
	_rule_order_buttons(top, rules, index)
	_small(top, "⧉", func() -> void: _duplicate_rule(rules, index), "Duplicate this rule (right below it)")
	_small(top, "▴", func() -> void: _set_rule_open(rule_id, false), "Fold this rule up")
	_delete_button(top, delete, "Delete rule '%s'" % name)
	_sentence(opened, sentence)
	var set_enabled := func(on: bool) -> void: editor.edit("Rule active", func() -> void: rule["enabled"] = on, false)
	Form.check(opened, "ACTIVE AT START", enabled, set_enabled,
		"Off = this rule sleeps until an ENABLE / DISABLE RULE action switches it on – e.g. a trap that is armed later")
	if not enabled:
		var by := _switched_on_by(rule_id)
		_explain(opened, "OFF – switched on by %s." % by if by != "" else
			"OFF – no rule switches it on yet: add ENABLE / DISABLE RULE to another rule.")
	var when_row := HBoxContainer.new()
	when_row.add_theme_constant_override("separation", 4)
	opened.add_child(when_row)
	var when := Label.new()
	when.text = "WHEN"
	when.add_theme_color_override("font_color", EditorTheme.COL_ZONE)
	when.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	when_row.add_child(when)
	var once := Form.option(when_row, [[true, "ONLY ONCE", "Runs the first time the condition is true, then never again"],
		[false, "EVERY TIME", "EVERY TIME = runs again whenever the condition becomes true again"]],
		bool(rule.get("once", true)), func(v: Variant) -> void:
			editor.edit("Rule once", func() -> void: rule["once"] = bool(v)))
	once.size_flags_horizontal = Control.SIZE_SHRINK_END
	once.fit_to_longest_item = true
	once.clip_text = false
	_mode_row(opened, rule)
	var conds: Array = rule["when"]
	for i in conds.size():
		_condition_row(opened, conds, i, "rule", rule_id)
	_add_condition_menu(opened, conds, "rule")
	var then := Label.new()
	then.text = "THEN (in order)"
	then.add_theme_color_override("font_color", EditorTheme.COL_ZONE)
	opened.add_child(then)
	var actions: Array = rule["do"]
	for i in actions.size():
		_action_row(opened, actions, i, rule)
	var add_action := func(kind: String) -> void: editor.edit("Add action", func() -> void: actions.append(_new_action(kind, rule)))
	_kind_menu(opened, "+ ACTION ▾", _kind_items(ACT_GROUPS, ACT_NAMES, ACT_HINTS, MissionData.ACT_KINDS), add_action,
		"Add something this rule does")
	if _spawns_people(rule):
		# Hinterhalt: Alarm NICHT von selbst (er löst jede ALARM-RAISED-Regel aus) – hier bewusst zuschaltbar. Nur, wenn
		# die Regel Leute erscheinen lässt: Ohne Namen hieße der Alarm „alle Feinde“ (ein Tor zu zeigen ist kein Hinterhalt)
		var set_alarm := func(on: bool) -> void: editor.edit("Ambush alarm", func() -> void: _toggle_alarm(rule, on))
		var alarm := Form.check(opened, "ALSO RAISE THE ALARM (triggers ALARM RAISED rules)",
			_has_action(rule, MissionData.ACT_ALARM), set_alarm,
			"ALARM makes the spawned people hunt the squad at once – and fires every ALARM RAISED rule (e.g. SPOTTED)")
		alarm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		alarm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		alarm.custom_minimum_size.x = 60.0
	closed.visible = not open
	opened.visible = open
	_rule_views[rule_id] = [closed, opened]
	_register(rule_id, card.get_parent())


## ▲ / ▼ einer Regelkarte: Regeln werden von oben nach unten geprüft – feuern zwei im selben Moment, läuft die obere
## zuerst (z. B. erst die Zwischensequenz, dann die Meldung)
func _rule_order_buttons(parent: Control, rules: Array, index: int) -> void:
	var rule: Dictionary = rules[index]
	var up := _small(parent, "▲", func() -> void:
		_freeze_open(rules)
		editor.edit("Rule order", func() -> void:
			rules.remove_at(index)
			rules.insert(index - 1, rule)), "Move up – rules are checked top to bottom")
	up.disabled = index == 0
	var down := _small(parent, "▼", func() -> void:
		_freeze_open(rules)
		editor.edit("Rule order", func() -> void:
			rules.remove_at(index)
			rules.insert(index + 1, rule)), "Move down")
	down.disabled = index >= rules.size() - 1


## Auf/Zu jeder Regel festschreiben, bevor sich die Reihenfolge ändert: Ohne Eintrag in _open ist die LETZTE Regel
## offen – nach ▲ / ▼ / ⧉ klappte sonst die Karte unter der Maus zu und eine andere auf
func _freeze_open(rules: Array) -> void:
	for i in rules.size():
		var id := String(rules[i].get("id", ""))
		_open[id] = bool(_open.get(id, i == rules.size() - 1))


## Kopie direkt darunter, mit neuer Kennung (sonst fänden Sprünge, Verweise und ENABLE RULE zwei Regeln mit derselben).
## Schaltet die Regel sich selbst (ENABLE / DISABLE RULE auf die eigene Kennung), schaltet die Kopie sich selbst.
func _duplicate_rule(rules: Array, index: int) -> void:
	var rule: Dictionary = rules[index]
	var old_id := String(rule.get("id", ""))
	var copy: Dictionary = rule.duplicate(true)
	var new_id := MissionData.new_id(editor.data)
	copy["id"] = new_id
	copy["name"] = (String(rule.get("name", "")) + " COPY").strip_edges()
	for action: Variant in copy.get("do", []):
		if action is Dictionary and String(action.get("do", "")) == MissionData.ACT_RULE \
				and String(action.get("rule", "")) == old_id:
			action["rule"] = new_id
	_freeze_open(rules)
	editor.edit("Duplicate rule", func() -> void: rules.insert(index + 1, copy))
	_open[new_id] = true
	reveal("rule", new_id)
	editor.ui.toast("RULE DUPLICATED: %s" % String(copy["name"]))


## Namen der Regeln, die diese Regel einschalten („TRAP ARMED, ALARM“) – "" wenn keine
func _switched_on_by(rule_id: String) -> String:
	var names := PackedStringArray()
	for rule: Dictionary in editor.data["rules"]:
		for action: Variant in rule.get("do", []):
			if action is Dictionary and String(action.get("do", "")) == MissionData.ACT_RULE \
					and String(action.get("rule", "")) == rule_id and bool(action.get("on", true)) \
					and String(rule.get("id", "")) != rule_id:
				names.append(String(rule.get("name", rule.get("id", ""))))
				break
	return ", ".join(names)


## Lässt eine SPAWN-Aktion dieser Regel Leute erscheinen (nicht nur Objekte oder Waffen)?
func _spawns_people(rule: Dictionary) -> bool:
	for action: Variant in rule.get("do", []):
		if action is Dictionary and String(action.get("do", "")) == MissionData.ACT_SPAWN \
				and not _list_field(action, "units").is_empty():
			return true
	return false


func _has_action(rule: Dictionary, kind: String) -> bool:
	for action: Dictionary in rule.get("do", []):
		if String(action.get("do", "")) == kind:
			return true
	return false


## ALARM für die Leute, die diese Regel erscheinen lässt, hinzufügen bzw. alle ALARM-Aktionen der Regel entfernen
func _toggle_alarm(rule: Dictionary, on: bool) -> void:
	var actions: Array = rule["do"]
	if on:
		var ids: Array = []
		for action: Dictionary in actions:
			if String(action.get("do", "")) == MissionData.ACT_SPAWN:
				for id: Variant in action.get("units", []):
					if not ids.has(id):
						ids.append(id)
		var alarm := MissionData.new_action(MissionData.ACT_ALARM)
		alarm["units"] = ids
		actions.append(alarm)
		return
	for i in range(actions.size() - 1, -1, -1):
		if String(actions[i].get("do", "")) == MissionData.ACT_ALARM:
			actions.remove_at(i)


func _mode_row(card: Control, owner: Dictionary) -> void:
	var conds: Array = owner.get("when", [])
	if conds.size() < 2:
		return
	Form.option(_row(card, "COMBINE", "ALL = every condition must be true · ANY = one is enough"),
		[["all", "ALL of these (AND)"], ["any", "ANY of these (OR)"]],
		owner.get("mode", "all"), func(v: Variant) -> void: editor.edit("Combine", func() -> void: owner["mode"] = v))


func _add_condition_menu(parent: Control, list: Array, context: String) -> void:
	var add := func(kind: String) -> void: editor.edit("Add condition", func() -> void: list.append(_new_condition(kind)))
	_kind_menu(parent, "+ CONDITION ▾", _kind_items(COND_GROUPS, COND_NAMES, COND_HINTS, _cond_allowed(context)), add,
		"Add another condition – COMBINE then says whether ALL or ANY must be true")


## Neue Bedingung: passt die Auswahl (Person, Zone, Waffe, Objekt), ist sie schon eingetragen. Zähler und Countdown
## nehmen den Namen, den eine Regel schon ändert bzw. startet.
func _new_condition(kind: String) -> Dictionary:
	var cond := MissionData.new_condition(kind)
	match kind:
		MissionData.COND_FLAG:
			cond["flag"] = _default_flag()
		MissionData.COND_DEAD, MissionData.COND_PERSUADED, MissionData.COND_BODY_FOUND:
			cond["unit"] = _selected("unit")
		MissionData.COND_IN_ZONE:
			cond["zone"] = _selected("zone")
		MissionData.COND_TAKEN:
			cond["item"] = _selected("item")
		MissionData.COND_DELIVERED:
			# Gewählter Gegenstand bzw. gewählte Zone – sonst der erste Missionsgegenstand und die erste Zone: Meist gibt
			# es genau einen Koffer und einen Zielort, und eine leere Liste wäre nur ein Fehler mehr in der Prüfung
			var item := _selected("item")
			cond["item"] = item if item != "" else _cargo_default()
			var zone := _selected("zone")
			cond["zone"] = zone if zone != "" else _zone_default()
		MissionData.COND_TOUCHED, MissionData.COND_DESTROYED, MissionData.COND_DAMAGED:
			cond["object"] = _selected("object")
		MissionData.COND_HEALTH:
			var unit := _selected("unit")
			if unit != "":
				cond["who"] = unit
		MissionData.COND_COUNTER:
			cond["counter"] = _first_name(_all_actions(), "do", MissionData.ACT_COUNTER, "counter", String(cond["counter"]))
		MissionData.COND_TIMER:
			cond["timer"] = _first_name(_all_actions(), "do", MissionData.ACT_TIMER, "timer", String(cond["timer"]))
		MissionData.COND_COVER_BLOWN:
			# Ein Agent ist gewählt: genau seine Tarnung
			var sel: Dictionary = editor.selection
			if String(sel.get("type", "")) == "agent":
				cond["who"] = MissionData.who_agent(int(sel.get("index", 0)))
		MissionData.COND_ORDERS_DONE, MissionData.COND_ORDERS_STEP, MissionData.COND_BOMB_ARMED:
			# Gewählte Person (auch über ihren Schritt), ihr gezeigter Satz, der gewählte Schritt – editor_orders.gd
			# (BOMB IS ARMED: wer eine REMOTE EXPLOSIVE anheftet)
			var orders = editor.get("orders_tool")
			if orders != null:
				orders.fill_defaults(cond)
	return cond


## „ AS ZEALOT“ – wie der Agent startet (MissionData.disguise_of), "" ohne Tarnung
func _disguise_suffix(index: int) -> String:
	var squad: Array = editor.data["squad"]
	if index < 0 or index >= squad.size() or not (squad[index] is Dictionary):
		return ""
	var look: Dictionary = MissionData.disguise_of(editor.data, squad[index], index)
	var role := String(look.get("role", ""))
	if role == "":
		return ""
	return " AS " + String(MissionData.ROLE_WORDS.get(role, role)).to_upper()


## Neue Aktion: SET FLAG bekommt einen Namen aus dem Regelnamen ("TARGET DOWN" -> "target_down") statt "flag1";
## Zähler und Countdown den Namen, den eine Bedingung schon prüft; Objekt, Zone, Person aus der Auswahl
func _new_action(kind: String, rule: Dictionary) -> Dictionary:
	var action := MissionData.new_action(kind)
	match kind:
		MissionData.ACT_FLAG:
			action["flag"] = MissionData.slug(String(rule.get("name", "")))
		MissionData.ACT_COUNTER:
			action["counter"] = _first_name(_all_conditions(), "if", MissionData.COND_COUNTER, "counter",
				String(MissionData.new_condition(MissionData.COND_COUNTER)["counter"]))
		MissionData.ACT_TIMER:
			action["timer"] = _first_name(_all_conditions(), "if", MissionData.COND_TIMER, "timer", String(action["timer"]))
		MissionData.ACT_MOVE_OBJECT:
			var obj := _selected("original")
			if obj != "":
				action["object"] = obj
				action["offset"] = _sink_offset(obj)
		MissionData.ACT_DESTROY:
			var obj := _selected("object")
			if obj != "":
				action["objects"] = [obj]
		MissionData.ACT_KILL:
			var unit := _selected("unit")
			if unit != "":
				action["units"] = [unit]
		MissionData.ACT_SOUND, MissionData.ACT_EXPLODE:
			_place_at(action, {"object": _selected("object"), "zone": _selected("zone")})
		MissionData.ACT_ORDERS, MissionData.ACT_ORDERS_STOP, MissionData.ACT_DETONATE:
			# DETONATE BOMB: die gewählte Person, wenn sie eine REMOTE EXPLOSIVE anheftet – sonst die erste, die das tut
			var orders = editor.get("orders_tool")
			if orders != null:
				orders.fill_defaults(action)
	return action


## Ort einer SOUND-/EXPLOSION-Aktion aus here ({"zone": id} oder {"object": id}): das Objekt vor der Zone. Ohne Ort
## bleibt SOUND überall hörbar und EXPLOSION wartet auf eine Zone.
func _place_at(action: Dictionary, here: Dictionary) -> bool:
	var obj := String(here.get("object", ""))
	var zone := String(here.get("zone", ""))
	if obj != "":
		action["where"] = MissionData.WHERE_OBJECT
		action["object"] = obj
		return true
	if zone != "":
		action["where"] = MissionData.WHERE_ZONE
		action["zone"] = zone
		return true
	return false


## Eine Bedingung. context: "objective" | "fail" | "rule" (bestimmt die angebotenen Arten); owner_id: Kennung des
## Ziels bzw. der Regel – damit ein späterer Klick in die Stadt (⌖) die Bedingung wiederfindet.
func _condition_row(parent: Control, list: Array, index: int, context: String, owner_id := "") -> void:
	var cond: Dictionary = list[index]
	var kind := String(cond.get("if", ""))
	var at := {"where": context, "owner": owner_id, "part": "when", "index": index}
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	parent.add_child(line)
	# NOT steht VOR der Art und liest sich mit ihr ("NOT  PERSON IS DEAD"); gedrückt orange, damit man es sieht
	var neg := Button.new()
	neg.text = "NOT"
	neg.toggle_mode = true
	neg.button_pressed = bool(cond.get("not", false))
	neg.focus_mode = Control.FOCUS_NONE
	neg.tooltip_text = "Invert: true when this does NOT happen"
	var orange := EditorTheme.box(EditorTheme.COL_ITEM.darkened(0.35), EditorTheme.COL_ITEM)
	neg.add_theme_stylebox_override("pressed", orange)
	neg.add_theme_stylebox_override("hover_pressed", orange)
	neg.add_theme_font_size_override("font_size", 12)
	neg.toggled.connect(func(on: bool) -> void: editor.edit("Condition not", func() -> void: cond["not"] = on, false))
	line.add_child(neg)
	Form.option(line, _kind_items(COND_GROUPS, COND_NAMES, COND_HINTS, _cond_allowed(context), kind), kind,
		func(v: Variant) -> void:
			editor.edit("Condition kind", func() -> void:
				var fresh := _new_condition(String(v))
				fresh["not"] = cond.get("not", false)
				# Was auf der Karte schon gewählt war, bleibt beim Wechsel der Art: WEAPON OR ITEM TAKEN → ITEM DELIVERED behält
				# den Koffer, IN ZONE → ITEM DELIVERED die Zone. Die Vorgabe (_new_condition) füllt nur, was vorher leer war.
				for key: String in ["item", "zone", "unit", "object"]:
					if fresh.has(key) and cond.get(key) is String and String(cond[key]) != "":
						fresh[key] = cond[key]
				cond.clear()
				cond.merge(fresh)))
	_delete_button(line, func() -> void: editor.edit("Delete condition", func() -> void: list.remove_at(index)),
		"Remove this defeat condition" if context == "fail" else "Remove this condition")
	var params := VBoxContainer.new()
	params.add_theme_constant_override("separation", 3)
	params.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(params)
	match kind:
		MissionData.COND_TIME:
			Form.spin(_row(params, "AFTER"), float(cond.get("seconds", 30.0)), 0.0, 7200.0, 1.0,
				func(v: float) -> void: editor.edit("Condition time", func() -> void: cond["seconds"] = v, false), " s")
		MissionData.COND_DEAD, MissionData.COND_PERSUADED:
			_ref_row(params, "PERSON", "unit", _unit_items([["", "– choose person –"]]), cond, "unit", at, "Condition person")
		MissionData.COND_BODY_FOUND:
			_ref_row(params, "WHOSE BODY", "unit", _unit_items([["", "– any body –"]]), cond, "unit", at, "Condition person")
		MissionData.COND_IN_ZONE:
			var who := _who_row(params, cond, at, "Who must be in the zone: an agent, the whole squad – or a person you escort",
				"One agent in the zone is enough", "Every living agent must stand in the zone")
			_ref_row(params, "ZONE", "zone", [["", "– choose zone –"]] + _zone_items(), cond, "zone", at, "Condition zone")
			if who != "":
				Form.note(params, "Agents must persuade %s (Persuadertron) so the person follows them – or use SEND PERSON TO ZONE in a rule." % who)
		MissionData.COND_TAKEN:
			_ref_row(params, "ITEM", "item", [["", "– choose weapon or item –"]] + _item_items(true), cond, "item", at,
				"Condition item")
		MissionData.COND_DELIVERED:
			_ref_row(params, "ITEM", "item", [["", "– choose item –"]] + _item_items(true), cond, "item", at, "Condition item")
			_ref_row(params, "ZONE", "zone", [["", "– choose zone –"]] + _zone_items(), cond, "zone", at, "Condition zone")
			_deliver_note(params, String(cond.get("item", "")))
		MissionData.COND_FLAG:
			_flag_row(params, cond, "Condition flag")
		MissionData.COND_OBJECTIVE:
			# Zieltitel sind lang – Liste in voller Breite unter der Beschriftung
			Form.option(Form.stacked(params, "OBJECTIVE"), [["", "– choose –"]] + _objective_items(), cond.get("objective", ""),
				func(v: Variant) -> void: editor.edit("Condition objective", func() -> void: cond["objective"] = v))
		MissionData.COND_TOUCHED:
			_object_ref_row(params, cond, at, "Condition object")
			_who_row(params, cond, at, "Who must touch it: an agent, the whole squad – or a person (e.g. one you escort)",
				"One agent at the object is enough", "Every living agent must stand at the object")
			Form.spin(_row(params, "REACH", "How close counts as touching – metres from the object's edge"),
				float(cond.get("reach", 1.5)), 0.2, 30.0, 0.1,
				func(v: float) -> void: editor.edit("Condition reach", func() -> void: cond["reach"] = v, false), " m")
		MissionData.COND_DESTROYED:
			_object_ref_row(params, cond, at, "Condition object")
			_indestructible_note(params, String(cond.get("object", "")), "it can never be destroyed")
		MissionData.COND_DAMAGED:
			_object_ref_row(params, cond, at, "Condition object")
			Form.spin(_row(params, "DAMAGE", "0 % = the first hit counts · 50 % = half wrecked"),
				float(cond.get("percent", 0.0)), 0.0, 100.0, 5.0,
				func(v: float) -> void: editor.edit("Condition damage", func() -> void: cond["percent"] = v, false), " %")
			_indestructible_note(params, String(cond.get("object", "")), "it never takes damage")
		MissionData.COND_COUNTER:
			_name_row(params, "COUNTER", "counter", _all_counters(), cond, "Condition counter",
				"A name you choose – the same word links CHANGE COUNTER and COUNTER REACHES", "e.g. kills")
			var test := _row(params, "IS", "How the counter is compared with the number")
			Form.option(test, [[MissionData.OP_AT_LEAST, "AT LEAST", "The counter is this number or more"],
				[MissionData.OP_AT_MOST, "AT MOST", "The counter is this number or less"],
				[MissionData.OP_EXACTLY, "EXACTLY", "The counter is exactly this number"]],
				String(cond.get("op", MissionData.OP_AT_LEAST)),
				func(v: Variant) -> void: editor.edit("Condition compare", func() -> void: cond["op"] = v))
			Form.spin(test, float(cond.get("value", 1.0)), -9999.0, 9999.0, 1.0,
				func(v: float) -> void: editor.edit("Condition number", func() -> void: cond["value"] = v, false))
		MissionData.COND_TIMER:
			_name_row(params, "TIMER", "timer", _all_timers(), cond, "Condition timer",
				"A name you choose – the same word links START / STOP TIMER and TIMER RUNS OUT", "e.g. bomb")
		MissionData.COND_HEALTH:
			_who_row(params, cond, at, "Whose health counts: any agent, every agent – or one person",
				"One hurt agent is enough", "Every living agent must be this hurt")
			Form.spin(_row(params, "HEALTH", "True at this share of their health or less – 50 % = half dead"),
				float(cond.get("percent", 50.0)), 1.0, 100.0, 5.0,
				func(v: float) -> void: editor.edit("Condition health", func() -> void: cond["percent"] = v, false), " %")
		MissionData.COND_COVER_BLOWN:
			_cover_rows(params, cond)
		MissionData.COND_HQ_DOWN:
			_hq_rows(params, cond)
		MissionData.COND_ORDERS_DONE, MissionData.COND_ORDERS_STEP, MissionData.COND_BOMB_ARMED:
			_orders_rows(params, cond, at)
	_explain(params, String(COND_HINTS.get(kind, "")))


## PERSON / ORDERS / STEP der Befehle (Bedingungen und Aktionen) – editor_orders.gd baut die Zeilen
func _orders_rows(params: VBoxContainer, target: Dictionary, at: Dictionary) -> void:
	var orders = editor.get("orders_tool")
	if orders != null:
		orders.script_rows(self, params, target, at)


## FACTION HQ DOWN: HQ (eine Fraktion, irgendeine, jede) und WHEN (gekappt, Radar, zerstört)
func _hq_rows(params: Control, cond: Dictionary) -> void:
	var hq_items: Array = [
		[MissionData.HQ_ANY, "ANY HQ", "The first faction HQ that goes down"],
		[MissionData.HQ_ALL, "EVERY HQ", "Every faction HQ on the map must be down"],
		[Form.SEP, "ONE HQ"],
	]
	for key: String in MissionData.HQ_FACTIONS:
		hq_items.append([key, String(MissionData.HQ_NAMES.get(key, key)).to_upper(), "Only the %s" % MissionData.HQ_NAMES.get(key, key)])
	var faction := String(cond.get("faction", MissionData.HQ_ANY))
	Form.option(_row(params, "HQ", "Which faction HQ"), hq_items, faction, func(v: Variant) -> void:
		editor.edit("Condition HQ", func() -> void: cond["faction"] = v))
	Form.option(_row(params, "WHEN", "What must have happened to it"), HQ_WHAT_ITEMS,
		String(cond.get("what", MissionData.HQ_SUPPLY_CUT)), func(v: Variant) -> void:
			editor.edit("Condition HQ state", func() -> void: cond["what"] = v))
	var own := PlayerFaction.ally(MissionData.player_faction_of(editor.data))
	if own != "" and (faction == own or faction == MissionData.HQ_ALL):
		Form.note(params, "The %s is on the player's side – its radar cannot be hacked, only blown up." %
			String(MissionData.HQ_NAMES.get(own, own)), EditorTheme.COL_ITEM)


## COVER BLOWN: WHO (ein Agent, alle, oder Agent 1–4 – mit seiner Starttarnung „AS ZEALOT“) und BY (welche Seite jagt)
func _cover_rows(params: Control, cond: Dictionary) -> void:
	var who_items: Array = [
		[MissionData.WHO_ANY_AGENT, "ANY AGENT", "One exposed agent is enough – a killed agent counts too"],
		[MissionData.WHO_ALL_AGENTS, "ALL AGENTS", "Every living agent must be exposed"],
		[Form.SEP, "ONE AGENT"],
	]
	var squad: Array = editor.data["squad"]
	for i in squad.size():
		who_items.append([MissionData.who_agent(i), "AGENT %d%s" % [i + 1, _disguise_suffix(i)],
			"Only agent %d – set the start disguise in the agent's form (AGENTS tool, 2)" % (i + 1)])
	Form.option(_row(params, "WHO", "Whose cover must be blown"), who_items,
		String(cond.get("who", MissionData.WHO_ANY_AGENT)), func(v: Variant) -> void:
			editor.edit("Condition who", func() -> void: cond["who"] = v))
	Form.option(_row(params, "BY", "Which side must be hunting the agent"), COVER_BY_ITEMS,
		String(cond.get("by", "any")), func(v: Variant) -> void:
			editor.edit("Condition by", func() -> void: cond["by"] = v))
	if bool(cond.get("not", false)):
		Form.note(params, "NOT: true while the cover holds – the agents stay undetected.", EditorTheme.COL_CYAN)


## WHO: ein Agent, der ganze Trupp – oder eine bestimmte Person (mit ⌖ / SELECT). Gibt die Person zurück ("" bei
## ANY / ALL AGENTS).
func _who_row(params: Control, cond: Dictionary, at: Dictionary, hint: String, any_tip: String, all_tip: String) -> String:
	var who := String(cond.get("who", MissionData.WHO_ANY_AGENT))
	var person := who != MissionData.WHO_ANY_AGENT and who != MissionData.WHO_ALL_AGENTS
	var who_items: Array = [[MissionData.WHO_ANY_AGENT, "ANY AGENT", any_tip], [MissionData.WHO_ALL_AGENTS, "ALL AGENTS", all_tip]]
	var people := _unit_items()
	if not people.is_empty():
		who_items.append([Form.SEP, "A PERSON"])
		who_items.append_array(people)
	var who_row := _row(params, "WHO", hint)
	Form.option(who_row, who_items, who, func(v: Variant) -> void:
		editor.edit("Condition who", func() -> void: cond["who"] = v))
	_pick_buttons(who_row, "unit", who if person else "", at, "who")
	return who if person else ""


## OBJECT einer Bedingung: Originalobjekte und Straßenmöbel, ⌖ nimmt beide
func _object_ref_row(params: Control, target: Dictionary, at: Dictionary, label: String) -> void:
	_ref_row(params, "OBJECT", "object", [["", "– choose object –"]] + _object_items(true, true), target, "object", at, label)


## Hinweis direkt an der Zeile: Ein unzerstörbares Objekt wird nie getroffen/zerstört (die Prüfung meldet es auch)
func _indestructible_note(params: Control, obj_id: String, what: String) -> void:
	if bool(_city_entry("objects", obj_id).get("indestructible", false)):
		Form.note(params, "%s is INDESTRUCTIBLE – %s. Untick INDESTRUCTIBLE in its form." % [_object_word(obj_id), what],
			EditorTheme.COL_ITEM)


## Hinweis an ITEM DELIVERED: Ohne Missionsgegenstand in der Mission sagen, wo der Koffer herkommt – er steht im
## Werkzeug ITEM (5, früher WEAPON) ganz oben, nicht zwischen den Waffen. Eine gewählte Waffe zählt auch (getragen oder liegend).
func _deliver_note(params: Control, item_id: String) -> void:
	if _cargo_default() == "":
		Form.note(params, "No mission items yet – place a BRIEFCASE (or another item) with ITEM (5): " +
			"MISSION ITEMS are at the top of its list. Agents pick it up with a click and carry it in hand.",
			EditorTheme.COL_ITEM)
	elif item_id != "" and not _is_cargo(item_id) and not MissionData.find(editor.data, "items", item_id).is_empty():
		Form.note(params, "%s is a weapon – it counts too: carried by an agent who stands in the zone, or lying in it." %
			_weapon_word(item_id), EditorTheme.COL_DIM)


## Zeile PERSON / ZONE / WEAPON: Auswahlliste, ⌖ (in der Stadt anklicken), SELECT (in der Stadt zeigen)
func _ref_row(parent: Control, caption: String, kind: String, items: Array, target: Dictionary, field: String,
		at: Dictionary, label: String) -> void:
	var row := _row(parent, caption)
	Form.option(row, items, target.get(field, ""), func(v: Variant) -> void:
		editor.edit(label, func() -> void: target[field] = v))
	_pick_buttons(row, kind, String(target.get(field, "")), at, field)


func _pick_buttons(row: Control, kind: String, current: String, at: Dictionary, field: String) -> void:
	_small(row, "⌖", func() -> void: _ask_pick(at, field, kind), "Pick in the city")
	_select_button(row, kind, current)


## SELECT: das Ding auswählen und hinfliegen. Bei Objekten die Markerart aus den Daten (Originalobjekt oder Prop).
func _select_button(row: Control, kind: String, current: String) -> Button:
	var select := _small(row, "SELECT", func() -> void: _select_thing(kind, current),
		"Select it and fly there – this tab stays open")
	select.disabled = current == "" or _pick_find(kind, current).is_empty()
	return select


func _select_thing(kind: String, id: String) -> void:
	var type := kind
	if kind == "object" or kind == "original":
		type = MissionData.thing_kind(editor.data, id)
		if not (type in ["object", "prop"]):
			return
	editor.select({"type": type, "id": id}, true)


## FLAG: freier Name plus ▾ mit allen Merkern der Mission – derselbe Name verbindet SET FLAG und FLAG IS SET
func _flag_row(parent: Control, target: Dictionary, label: String) -> void:
	_name_row(parent, "FLAG", "flag", _all_flags(), target, label,
		"A name you choose – the same word links SET FLAG and FLAG IS SET", "e.g. target_down")


## Name-Feld mit ▾ (FLAG, COUNTER, TIMER): freier Name plus die Namen, die die Mission schon nutzt – derselbe Name
## verbindet Setzen und Prüfen. Kleingeschrieben gespeichert, damit „Kills“ und „kills“ nicht zwei Zähler sind.
func _name_row(parent: Control, caption: String, field: String, names: Array, target: Dictionary, label: String,
		hint: String, placeholder: String) -> void:
	var row := _row(parent, caption, hint)
	var commit := func(v: String) -> void: editor.edit(label, func() -> void: target[field] = v.strip_edges().to_lower())
	var line := Form.line(row, String(target.get(field, "")), commit, placeholder)
	var menu := MenuButton.new()
	menu.text = "▾"
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	menu.disabled = names.is_empty()
	var word := caption.to_lower()
	menu.tooltip_text = ("Use a %s that is already in this mission" % word) if not names.is_empty() \
		else ("No %ss in this mission yet" % word)
	for entry: String in names:
		menu.get_popup().add_item(entry)
	menu.get_popup().index_pressed.connect(func(i: int) -> void:
		var chosen := String(names[i])
		line.text = chosen
		editor.edit(label, func() -> void: target[field] = chosen))
	row.add_child(menu)


func _action_row(parent: Control, list: Array, index: int, rule: Dictionary) -> void:
	var action: Dictionary = list[index]
	var kind := String(action.get("do", ""))
	var at := {"where": "rule", "owner": String(rule.get("id", "")), "part": "do", "index": index}
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	parent.add_child(line)
	var tag := Label.new()
	tag.text = "%d." % (index + 1)
	tag.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	line.add_child(tag)
	Form.option(line, _kind_items(ACT_GROUPS, ACT_NAMES, ACT_HINTS, MissionData.ACT_KINDS, kind), kind,
		func(v: Variant) -> void:
			editor.edit("Action kind", func() -> void:
				var fresh := _new_action(String(v), rule)
				action.clear()
				action.merge(fresh)))
	_delete_button(line, func() -> void: editor.edit("Delete action", func() -> void: list.remove_at(index)),
		"Remove this action")
	var params := VBoxContainer.new()
	params.add_theme_constant_override("separation", 3)
	params.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(params)
	match kind:
		MissionData.ACT_MESSAGE, MissionData.ACT_WIN, MissionData.ACT_FAIL:
			var text_box := Form.stacked(params, "TEXT", "What the player reads")
			var set_text := func(v: String) -> void: editor.edit("Action text", func() -> void: action["text"] = v)
			Form.text_area(text_box, String(action.get("text", "")), set_text, 52.0)
		MissionData.ACT_CUTSCENE:
			var scene_id := String(action.get("cutscene", ""))
			var row := _row(params, "CUTSCENE")
			Form.option(row, [["", "– choose –"]] + _cutscene_items(), scene_id,
				func(v: Variant) -> void: editor.edit("Action cutscene", func() -> void: action["cutscene"] = v))
			var show := _small(row, "SHOW", func() -> void: reveal("cutscene", scene_id), "Show this cutscene on the MISSION tab")
			show.disabled = MissionData.find(editor.data, "cutscenes", scene_id).is_empty()
		MissionData.ACT_WAIT:
			Form.spin(_row(params, "SECONDS"), float(action.get("seconds", 2.0)), 0.0, 600.0, 0.5,
				func(v: float) -> void: editor.edit("Action wait", func() -> void: action["seconds"] = v, false), " s")
		MissionData.ACT_FLAG:
			_flag_row(params, action, "Action flag")
		MissionData.ACT_ALARM:
			_things_row(params, "PEOPLE", action, "units", _unit_items(), at, ["unit"], "ALL HOSTILES",
				"Who attacks – nobody chosen = every hostile")
		MissionData.ACT_SPAWN, MissionData.ACT_REMOVE:
			_things_rows(params, action, at)
		MissionData.ACT_MOVE:
			_ref_row(params, "PERSON", "unit", _unit_items([["", "– choose person –"]]), action, "unit", at, "Action person")
			_ref_row(params, "ZONE", "zone", [["", "– choose zone –"]] + _zone_items(), action, "zone", at, "Action zone")
			var set_run := func(on: bool) -> void: editor.edit("Action run", func() -> void: action["run"] = on, false)
			Form.check(params, "RUN", bool(action.get("run", false)), set_run, "Run instead of walk")
		MissionData.ACT_DESTROY:
			_things_row(params, "OBJECTS", action, "objects", _object_items(), at, ["object", "prop"], "(NOTHING)",
				"What gets wrecked – original objects and street furniture")
			for obj_id: Variant in _list_field(action, "objects"):
				_indestructible_note(params, String(obj_id), "DESTROY only makes it vanish")
		MissionData.ACT_KILL:
			_things_row(params, "PEOPLE", action, "units", _unit_items(), at, ["unit"], "(NOBODY)", "Who dies")
		MissionData.ACT_MOVE_OBJECT:
			_move_object_rows(params, action, at)
		MissionData.ACT_SOUND:
			_sound_rows(params, action, at)
		MissionData.ACT_MUSIC:
			_music_rows(params, action, at)
		MissionData.ACT_EXPLODE:
			_explode_rows(params, action, at)
		MissionData.ACT_SHAKE:
			var row := _row(params, "STRENGTH", "1 = a strong rumble · 0.3 = a light tremor")
			Form.spin(row, float(action.get("strength", 1.0)), 0.1, 3.0, 0.1,
				func(v: float) -> void: editor.edit("Shake strength", func() -> void: action["strength"] = v, false))
			_caption_label(row, "TIME")
			Form.spin(row, float(action.get("seconds", 1.0)), 0.1, 10.0, 0.1,
				func(v: float) -> void: editor.edit("Shake time", func() -> void: action["seconds"] = v, false), " s")
		MissionData.ACT_HEAL:
			Form.spin(_row(params, "AMOUNT", "Share of their full health they get back – 100 % = fully healed"),
				float(action.get("amount", 100.0)), 1.0, 100.0, 5.0,
				func(v: float) -> void: editor.edit("Heal amount", func() -> void: action["amount"] = v, false), " %")
		MissionData.ACT_GIVE:
			Form.option(_row(params, "WEAPON", "What every living agent gets – a weapon or belt equipment"),
				Inspector.weapon_items(false, true), String(action.get("weapon", "")),
				func(v: Variant) -> void: editor.edit("Give weapon", func() -> void: action["weapon"] = v))
		MissionData.ACT_COUNTER:
			_name_row(params, "COUNTER", "counter", _all_counters(), action, "Action counter",
				"A name you choose – the same word links CHANGE COUNTER and COUNTER REACHES", "e.g. kills")
			var row := _row(params, "DO", "ADD counts up (a negative number counts down) · SET TO puts it to the number")
			Form.option(row, [[MissionData.OP_ADD, "ADD", "Add the number – e.g. 1 per kill, −1 to count down"],
				[MissionData.OP_SET, "SET TO", "Replace the counter with the number"]],
				String(action.get("op", MissionData.OP_ADD)),
				func(v: Variant) -> void: editor.edit("Counter change", func() -> void: action["op"] = v))
			Form.spin(row, float(action.get("value", 1.0)), -9999.0, 9999.0, 1.0,
				func(v: float) -> void: editor.edit("Counter number", func() -> void: action["value"] = v, false))
		MissionData.ACT_TIMER:
			_timer_rows(params, action)
		MissionData.ACT_RULE:
			var target := String(action.get("rule", ""))
			var row := _row(params, "RULE", "The rule to switch on or off")
			Form.option(row, _rule_items(String(at["owner"])), target,
				func(v: Variant) -> void: editor.edit("Switch rule", func() -> void: action["rule"] = v))
			var show := _small(row, "SHOW", func() -> void: reveal("rule", target), "Show that rule")
			show.disabled = MissionData.find(editor.data, "rules", target).is_empty()
			Form.option(_row(params, "SWITCH", "ON = it runs when its conditions are true · OFF = it is ignored"),
				[[true, "ON (ENABLE)", "It can run – a ONLY ONCE rule can run once more"],
				[false, "OFF (DISABLE)", "It is ignored until a rule switches it on again"]],
				bool(action.get("on", true)),
				func(v: Variant) -> void: editor.edit("Switch rule on", func() -> void: action["on"] = bool(v)))
		MissionData.ACT_ORDERS, MissionData.ACT_ORDERS_STOP, MissionData.ACT_DETONATE:
			_orders_rows(params, action, at)
	# Erklärung und – bei mehreren Aktionen – die Reihenfolge-Pfeile in einer Zeile: So bleibt die Artenliste oben
	# breit genug für „MOVE OBJECT (GATE, DOOR, LIFT)“
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	params.add_child(foot)
	var explain := _explain(foot, String(ACT_HINTS.get(kind, "")))
	explain.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if list.size() > 1:
		var up := _small(foot, "▲", func() -> void: editor.edit("Action order", func() -> void:
			list.remove_at(index)
			list.insert(index - 1, action)), "Move up – actions run top to bottom")
		up.disabled = index == 0
		var down := _small(foot, "▼", func() -> void: editor.edit("Action order", func() -> void:
			list.remove_at(index)
			list.insert(index + 1, action)), "Move down")
		down.disabled = index >= list.size() - 1


## Listenfeld einer Aktion (units, objects, items) – leer, wenn es fehlt oder von Hand kaputt bearbeitet wurde
func _list_field(action: Dictionary, field: String) -> Array:
	var list: Variant = action.get(field, [])
	return list if list is Array else []


## Mehrfachliste einer Aktion (PEOPLE / OBJECTS / WEAPONS) mit ⌖. pick_kinds: Markerarten, die der Klick in die Stadt
## annimmt – bei SPAWN/REMOVE alle, und jeder Treffer landet nach seiner Art in der passenden Liste (_toggle_thing).
func _things_row(params: Control, caption: String, action: Dictionary, field: String, items: Array, at: Dictionary,
		pick_kinds: Array, empty_text: String, hint: String) -> HBoxContainer:
	var row := _row(params, caption, hint)
	Form.multi(row, items, _list_field(action, field), func(v: Array) -> void: _set_things(action, field, v), empty_text)
	var tip := "Click people in the city to add or remove them"
	if not pick_kinds.has("unit"):
		tip = "Click objects in the city to add or remove them"
	elif pick_kinds.size() > 1:
		tip = "Click people, objects, weapons or items in the city to add or remove them – each lands in its own list"
	_small(row, "⌖", func() -> void: _pick_things(at, pick_kinds), tip)
	return row


## SPAWN / REMOVE: Personen, Objekte (Originale und Möbel) und Waffen in je einer Liste – OBJECTS und WEAPONS nur,
## wenn die Mission solche Dinge hat (oder die Aktion schon welche nennt), sonst wäre die Karte voller leerer Zeilen.
func _things_rows(params: Control, action: Dictionary, at: Dictionary) -> void:
	var spawn := String(action.get("do", "")) == MissionData.ACT_SPAWN
	var kinds: Array = ["unit", "object", "prop", "item"]
	_things_row(params, "PEOPLE", action, "units", _spawn_items() if spawn else _unit_items(), at, kinds, "(NOBODY)",
		"People who step into the city – they are set to APPEARS: BY SCRIPT" if spawn else "People who leave the mission")
	var objects := _object_items()
	if not objects.is_empty() or not _list_field(action, "objects").is_empty():
		_things_row(params, "OBJECTS", action, "objects", _scripted_first(objects, "objects") if spawn else objects, at,
			kinds, "(NONE)", "Objects that appear – hidden until then (a barricade, a crate)" if spawn
			else "Objects that disappear (collision too)")
	var weapons := _item_items()
	if not weapons.is_empty() or not _list_field(action, "items").is_empty():
		# Missionsgegenstände (Koffer) stehen in derselben Liste wie die Waffen (items[]) – die Beschriftung sagt es nur,
		# wenn es welche gibt: das längere Wort macht die Spalte breiter
		var caption := "WEAPONS & ITEMS" if _cargo_default() != "" else "WEAPONS"
		_things_row(params, caption, action, "items", _scripted_first(weapons, "items") if spawn else weapons, at,
			kinds, "(NONE)", "Weapons and mission items that appear on the ground" if spawn
			else "Weapons and mission items that disappear – an item an agent carries is taken from them")
	Form.option(_row(params, "EFFECT", "How they appear or vanish"),
		[[MissionData.EFFECT_NONE, "NONE", "Simply there – or gone"],
		[MissionData.EFFECT_FLASH, "FLASH", "Sparks and a burst of light at each one"]],
		String(action.get("effect", MissionData.EFFECT_NONE)),
		func(v: Variant) -> void: editor.edit("Action effect", func() -> void: action["effect"] = v))


## Liste aus der Mehrfachauswahl übernehmen (ein Rückgängig-Schritt, kurz hintereinander zusammengefasst)
func _set_things(action: Dictionary, field: String, ids: Array) -> void:
	var made := [0]
	var label := String({"units": "Action people", "objects": "Action objects", "items": "Action weapons & items"}.get(field,
		"Action list"))
	editor.edit(label, func() -> void: made[0] = _apply_things(action, field, ids), false)
	_toast_scripted(int(made[0]))


## Liste einer SPAWN/REMOVE/…-Aktion setzen. SPAWN macht neu Angekreuztes gleich zu APPEARS: BY SCRIPT – wer in der
## Liste steht, soll ja erst auf Befehl erscheinen (sonst meldete die Prüfung „already there at the start“, und man
## müsste jedes Ding einzeln umstellen). Gibt zurück, wie viele umgestellt wurden. Nur INNERHALB von editor.edit rufen.
func _apply_things(action: Dictionary, field: String, ids: Array) -> int:
	var before := _list_field(action, field)
	action[field] = ids.duplicate()
	if String(action.get("do", "")) != MissionData.ACT_SPAWN:
		return 0
	var made := 0
	for id: Variant in ids:
		if before.has(id):
			continue
		var thing := MissionData.find_thing(editor.data, String(id))
		if thing.is_empty() or MissionData.thing_kind(editor.data, String(id)) == "zone" or MissionData.is_scripted(thing):
			continue   # gelöscht, eine Zone (erscheint nie) oder schon BY SCRIPT
		thing["spawn"] = MissionData.SPAWN_SCRIPT
		made += 1
	return made


func _toast_scripted(count: int) -> void:
	if count > 0:
		editor.ui.toast("%s NOW APPEAR%s BY SCRIPT – THIS RULE BRINGS %s" % [Inspector.plural(count, "THING"),
			"S" if count == 1 else "", "IT" if count == 1 else "THEM"])


## MOVE OBJECT: Objekt, Weg (X/Y/Z, Drehung, Zeit, Verlauf), ZURÜCK / WARTEN und Schnellknöpfe, die die Maße des
## Objekts kennen (SINK = so tief, wie es hoch ist). Der Weg ist relativ zur GESETZTEN Lage – verschiebt man das Tor im
## Editor, wandert sein Ziel mit.
func _move_object_rows(params: Control, action: Dictionary, at: Dictionary) -> void:
	var obj_id := String(action.get("object", ""))
	var obj := _city_entry("objects", obj_id)
	var row := _row(params, "OBJECT", "The original object that moves – a gate, door, lift or barrier")
	Form.option(row, [["", "– choose object –"]] + _object_items(false), obj_id, func(v: Variant) -> void:
		editor.edit("Move object", func() -> void: _set_move_target(action, String(v))))
	_small(row, "⌖", func() -> void: _ask_move_object(at), "Click the object in the city")
	_select_button(row, "original", obj_id)
	if not _city_entry("props", obj_id).is_empty():
		Form.note(params, "%s is street furniture – only original objects (ORIGINALS, B) can move." % _object_word(obj_id),
			EditorTheme.COL_HOSTILE)
	elif not obj.is_empty() and MissionData.is_walkable_object(obj):
		Form.note(params, "%s is WALKABLE – people walk on it, so it cannot move. Set PHYSICS: STATIC in its form." %
			_object_word(obj_id), EditorTheme.COL_HOSTILE)
	var back := bool(action.get("back", false))
	var offset := MissionData.v3(action.get("offset", []))
	var move := _row(params, "MOVE", "Metres away from where it was placed: X east (+) / west (−), Y up (+) / down (−), " +
		"Z south (+) / north (−)")
	var axes := ["X", "Y", "Z"]
	for axis in 3:
		_caption_label(move, String(axes[axis]))
		var spin := Form.spin(move, offset[axis], -200.0, 200.0, 0.1, func(v: float) -> void:
			editor.edit("Move object distance", func() -> void: _set_offset_axis(action, axis, v), false))
		spin.custom_minimum_size.x = 56.0
		spin.editable = not back
	var turn_row := _row(params, "TURN", "Degrees around its upright axis – a swing door turns 90°")
	var turn := Form.spin(turn_row, float(action.get("turn", 0.0)), -720.0, 720.0, 5.0,
		func(v: float) -> void: editor.edit("Move object turn", func() -> void: action["turn"] = v, false), "°")
	turn.editable = not back
	_caption_label(turn_row, "TIME")
	var time := Form.spin(turn_row, float(action.get("seconds", 2.0)), 0.0, 120.0, 0.1,
		func(v: float) -> void: editor.edit("Move object time", func() -> void: action["seconds"] = v, false), " s")
	time.tooltip_text = "Seconds the move takes – 0 = at once"
	Form.option(_row(params, "EASE", "How it speeds up and slows down"),
		[[MissionData.EASE_SMOOTH, "SMOOTH", "Starts and stops gently – gates, doors"],
		[MissionData.EASE_LINEAR, "LINEAR", "Same speed all the way – lifts, conveyors"]],
		String(action.get("ease", MissionData.EASE_SMOOTH)),
		func(v: Variant) -> void: editor.edit("Move object ease", func() -> void: action["ease"] = v))
	var checks := HBoxContainer.new()
	checks.add_theme_constant_override("separation", 8)
	params.add_child(checks)
	Form.check(checks, "BACK TO START", back,
		func(on: bool) -> void: editor.edit("Move object back", func() -> void: action["back"] = on, false),
		"Moves it back to where it was placed – e.g. close the gate again. MOVE and TURN are ignored.")
	Form.check(checks, "WAIT UNTIL DONE", bool(action.get("wait", false)),
		func(on: bool) -> void: editor.edit("Move object wait", func() -> void: action["wait"] = on, false),
		"The next actions of this rule wait until it has arrived")
	# Schnellknöpfe: die häufigsten Wege mit den Maßen des Objekts – niemand soll die Höhe eines Tors abmessen müssen
	var size := _object_size(obj_id)
	var has_obj := not obj.is_empty()
	var quick := GridContainer.new()
	quick.columns = 2
	quick.add_theme_constant_override("h_separation", 4)
	quick.add_theme_constant_override("v_separation", 4)
	params.add_child(quick)
	var no_object := "Choose the object first"
	_quick(quick, "▼ SINK INTO GROUND", func() -> void: _quick_move(action, Vector3(0.0, -(size.y + SINK_EXTRA), 0.0)),
		"Down by its own height (%.1f m) – it disappears below the street" % size.y if has_obj else no_object, has_obj)
	_quick(quick, "▲ RAISE", func() -> void: _quick_move(action, Vector3(0.0, size.y, 0.0)),
		"Up by its own height (%.1f m) – a lift, a barrier that lifts" % size.y if has_obj else no_object, has_obj)
	_quick(quick, "◀ SLIDE", func() -> void: _quick_move(action, _slide(obj, -size.x)),
		"Sideways by its own width (%.1f m), to its left – a sliding door" % size.x if has_obj else no_object, has_obj)
	_quick(quick, "SLIDE ▶", func() -> void: _quick_move(action, _slide(obj, size.x)),
		"Sideways by its own width (%.1f m), to its right" % size.x if has_obj else no_object, has_obj)
	_quick(quick, "◆ SHOW TARGET", func() -> void: _show_pose(at),
		"Select the see-through copy at the target in the city – drag it to change where the object goes" if has_obj
		else no_object, has_obj)
	_quick(quick, "▶ PREVIEW", func() -> void: _preview_move(at),
		"Play the move here in the editor – nothing is changed" if has_obj else no_object, has_obj)
	if back:
		_explain(params, "Moves back to where it was placed (after an earlier MOVE OBJECT).")


## Knopf der Schnellleiste: kompakt, füllt seine Spalte
func _quick(parent: Control, text: String, on_press: Callable, tooltip: String, enabled := true) -> Button:
	var b := _small(parent, text, on_press, tooltip)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not enabled
	return b


## Schnellknopf übernehmen: neuer Weg, nicht mehr ZURÜCK – ein Rückgängig-Schritt
func _quick_move(action: Dictionary, offset: Vector3) -> void:
	editor.edit("Move object preset", func() -> void:
		action["offset"] = MissionData.arr3(offset)
		action["back"] = false)


func _set_offset_axis(action: Dictionary, axis: int, value: float) -> void:
	var offset := MissionData.v3(action.get("offset", []))
	offset[axis] = value
	action["offset"] = MissionData.arr3(offset)


## Objekt einer MOVE-OBJECT-Aktion wechseln. Stand der Weg noch auf der Vorgabe (oder dem automatischen Absenken des
## vorigen Objekts), sinkt das neue Objekt um SEINE Höhe – die Vorgabe 3 m passte nur zufällig.
func _set_move_target(action: Dictionary, obj_id: String) -> void:
	var before := String(action.get("object", ""))
	var offset := MissionData.v3(action.get("offset", []))
	var auto := offset.is_equal_approx(MissionData.v3(MissionData.new_action(MissionData.ACT_MOVE_OBJECT)["offset"])) \
		or (before != "" and offset.is_equal_approx(MissionData.v3(_sink_offset(before))))
	action["object"] = obj_id
	if obj_id != "" and auto and not bool(action.get("back", false)) and is_zero_approx(float(action.get("turn", 0.0))):
		action["offset"] = _sink_offset(obj_id)


## Maße eines Originalobjekts in Metern (Katalog „size“ × Maßstab des Objekts): x Breite, y Höhe, z Tiefe. Ohne
## Katalogeintrag (unbekannte Kennung) ein übliches Tor.
func _object_size(obj_id: String) -> Vector3:
	var obj := _city_entry("objects", obj_id)
	if obj.is_empty():
		return Vector3.ONE * FALLBACK_SIZE
	var scale := clampf(float(obj.get("scale", 1.0)), 0.05, 20.0)
	var info: Dictionary = editor.asset_info(String(obj.get("asset", "")))
	var size: Variant = info.get("size", [])
	if size is Array and (size as Array).size() >= 3 and float(size[1]) > 0.01:
		return Vector3(maxf(float(size[0]), 0.1), float(size[1]), maxf(float(size[2]), 0.1)) * scale
	return Vector3.ONE * FALLBACK_SIZE


## Weg „ganz in den Boden“: eigene Höhe plus SINK_EXTRA nach unten
func _sink_offset(obj_id: String) -> Array:
	return MissionData.arr3(Vector3(0.0, -(_object_size(obj_id).y + SINK_EXTRA), 0.0))


## Seitwärts entlang der EIGENEN X-Achse des Objekts (yaw wie im Editor: rotation.y = deg_to_rad(yaw))
func _slide(obj: Dictionary, distance: float) -> Vector3:
	var yaw := deg_to_rad(float(obj.get("yaw", 0.0)))
	return Basis(Vector3.UP, yaw) * Vector3(distance, 0.0, 0.0)


## ◆ SHOW TARGET: die Zielmarke (durchsichtige Kopie) auswählen. Die Auswahlart "pose" baut mission_editor.gd; kennt
## er sie (noch) nicht, bliebe die Auswahl leer – dann nur ein Hinweis statt eines stillen Fehlklicks.
func _show_pose(at: Dictionary) -> void:
	var sel := {"type": "pose", "id": String(at["owner"]), "index": int(at["index"])}
	var target := _entry("rule", String(at["owner"]), "do", int(at["index"]))
	if target.is_empty() or _city_entry("objects", String(target.get("object", ""))).is_empty():
		editor.ui.toast("CHOOSE THE OBJECT FIRST", EditorTheme.COL_NEUTRAL)
		return
	if not editor.has_method("_sel_dict") or (editor.call("_sel_dict", sel) as Dictionary).is_empty():
		editor.ui.toast("THE TARGET MARKER IS NOT AVAILABLE IN THIS EDITOR VERSION", EditorTheme.COL_NEUTRAL)
		return
	editor.select(sel, true)


## ▶ PREVIEW: der Editor spielt die Bewegung an seinem Modell ab und stellt es danach zurück (ändert keine Daten)
func _preview_move(at: Dictionary) -> void:
	if not editor.has_method("preview_object_move"):
		editor.ui.toast("PREVIEW IS NOT AVAILABLE IN THIS EDITOR VERSION", EditorTheme.COL_NEUTRAL)
		return
	editor.preview_object_move(String(at["owner"]), int(at["index"]))


## PLAY SOUND: Datei, Ort (überall / Zone / Objekt), Lautstärke, warten
func _sound_rows(params: Control, action: Dictionary, at: Dictionary) -> void:
	EditorAudioField.build(params, editor, String(action.get("file", "")),
		func(v: String) -> void: _set_entry_field(at, "file", v, "Sound file"), "FILE", CAPTION_W)
	var where := String(action.get("where", MissionData.WHERE_EVERYWHERE))
	Form.option(_row(params, "WHERE", "Where it is heard"),
		[[MissionData.WHERE_EVERYWHERE, "EVERYWHERE", "Same loudness everywhere – a radio call, a city-wide siren"],
		[MissionData.WHERE_ZONE, "AT A ZONE", "From the middle of the zone – quieter further away"],
		[MissionData.WHERE_OBJECT, "AT AN OBJECT", "From the object – the sound moves along when the object moves"]],
		where, func(v: Variant) -> void: editor.edit("Sound place", func() -> void: action["where"] = v))
	match where:
		MissionData.WHERE_ZONE:
			_ref_row(params, "ZONE", "zone", [["", "– choose zone –"]] + _zone_items(), action, "zone", at, "Sound zone")
		MissionData.WHERE_OBJECT:
			_object_ref_row(params, action, at, "Sound object")
	_volume_row(params, action, "volume", "Sound volume")
	Form.check(params, "WAIT UNTIL IT ENDS", bool(action.get("wait", false)),
		func(on: bool) -> void: editor.edit("Sound wait", func() -> void: action["wait"] = on, false),
		"The next actions of this rule wait until the sound has played")


## CHANGE MUSIC: Datei ("" = zurück zur Spielmusik), Überblenden, Schleife
func _music_rows(params: Control, action: Dictionary, at: Dictionary) -> void:
	var file := String(action.get("file", ""))
	EditorAudioField.build(params, editor, file,
		func(v: String) -> void: _set_entry_field(at, "file", v, "Music file"), "MUSIC", CAPTION_W)
	if file == "":
		Form.note(params, "No file = the normal game music comes back.")
	var row := _row(params, "FADE", "Seconds the old music fades out while the new one fades in")
	Form.spin(row, float(action.get("fade", 1.5)), 0.0, 10.0, 0.1,
		func(v: float) -> void: editor.edit("Music fade", func() -> void: action["fade"] = v, false), " s")
	if file != "":
		Form.check(row, "LOOP", bool(action.get("loop", true)),
			func(on: bool) -> void: editor.edit("Music loop", func() -> void: action["loop"] = on, false),
			"Start the track again when it ends")


## EXPLOSION: Ort (Zone / Objekt), Radius, Schaden, Krater
func _explode_rows(params: Control, action: Dictionary, at: Dictionary) -> void:
	var where := String(action.get("where", MissionData.WHERE_ZONE))
	Form.option(_row(params, "WHERE", "Where the blast goes off"),
		[[MissionData.WHERE_ZONE, "AT A ZONE", "In the middle of the zone"],
		[MissionData.WHERE_OBJECT, "AT AN OBJECT", "Right at the object (where it is now, if it moved)"]],
		where, func(v: Variant) -> void: editor.edit("Explosion place", func() -> void: action["where"] = v))
	if where == MissionData.WHERE_OBJECT:
		_object_ref_row(params, action, at, "Explosion object")
	else:
		_ref_row(params, "ZONE", "zone", [["", "– choose zone –"]] + _zone_items(), action, "zone", at, "Explosion zone")
	var row := _row(params, "RADIUS", "How far the blast reaches")
	Form.spin(row, float(action.get("radius", 6.0)), 1.0, 40.0, 0.5,
		func(v: float) -> void: editor.edit("Explosion radius", func() -> void: action["radius"] = v, false), " m")
	_caption_label(row, "DAMAGE")
	var damage := Form.spin(row, float(action.get("damage", 150.0)), 0.0, 2000.0, 10.0,
		func(v: float) -> void: editor.edit("Explosion damage", func() -> void: action["damage"] = v, false))
	damage.tooltip_text = "How hard it hits – 150 is a heavy blast"
	Form.check(params, "CRATER IN THE GROUND", bool(action.get("crater", true)),
		func(on: bool) -> void: editor.edit("Explosion crater", func() -> void: action["crater"] = on, false),
		"Leaves a scorched crater in the street")


## START / STOP TIMER: Name, Start/Stopp, Dauer, Anzeige im HUD
func _timer_rows(params: Control, action: Dictionary) -> void:
	_name_row(params, "TIMER", "timer", _all_timers(), action, "Action timer",
		"A name you choose – the same word links START / STOP TIMER and TIMER RUNS OUT", "e.g. bomb")
	var op := String(action.get("op", MissionData.OP_START))
	Form.option(_row(params, "DO", "START (re)starts the countdown · STOP halts it and hides it"),
		[[MissionData.OP_START, "START", "Starts the countdown – again from the full time if it already runs"],
		[MissionData.OP_STOP, "STOP", "Halts the countdown and hides it – TIMER RUNS OUT never fires"]],
		op, func(v: Variant) -> void: editor.edit("Timer start or stop", func() -> void: action["op"] = v))
	if op != MissionData.OP_START:
		return
	Form.spin(_row(params, "SECONDS", "Length of the countdown"), float(action.get("seconds", 60.0)), 1.0, 7200.0, 1.0,
		func(v: float) -> void: editor.edit("Timer seconds", func() -> void: action["seconds"] = v, false), " s")
	var show := bool(action.get("show", true))
	Form.check(params, "SHOW ON SCREEN", show,
		func(on: bool) -> void: editor.edit("Timer show", func() -> void: action["show"] = on, false),
		"The player sees TEXT  M:SS at the top of the screen (red in the last 10 seconds)")
	if show:
		Form.line(_row(params, "TEXT", "Shown before the time"), String(action.get("text", "")),
			func(v: String) -> void: editor.edit("Timer text", func() -> void: action["text"] = v.strip_edges().to_upper()),
			"TIME LEFT")


## VOLUME in dB (Ton, Musik, Sprachzeile): 0 = so laut wie die Datei
func _volume_row(params: Control, target: Dictionary, field: String, label: String) -> HBoxContainer:
	var row := _row(params, "VOLUME", "Louder (+) or quieter (−) than the file itself, in decibels – 0 = as recorded")
	Form.spin(row, float(target.get(field, 0.0)), VOLUME_MIN, VOLUME_MAX, 1.0,
		func(v: float) -> void: editor.edit(label, func() -> void: target[field] = v, false), " dB")
	return row


## Feld eines Eintrags setzen, das SPÄTER gewählt wurde (Audiodialog, Import): Ziel frisch aus editor.data holen –
## nach einem Rückgängig gehört das alte Dictionary nicht mehr zur Mission
func _set_entry_field(at: Dictionary, field: String, value: Variant, label: String) -> void:
	var target := _entry(String(at["where"]), String(at["owner"]), String(at.get("part", "when")), int(at["index"]))
	if target.is_empty():
		editor.ui.toast("THAT CARD IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
		return
	editor.edit(label, func() -> void: target[field] = value)


# ==============================================================================
#  IN DER STADT ANKLICKEN (mission_editor.start_script_pick)
# ==============================================================================

## Bedingungs- bzw. Aktionsliste frisch aus editor.data (where "objective"/"rule" mit Kennung, "fail" ohne)
func _list_of(where: String, owner_id: String, part := "when") -> Array:
	match where:
		"fail":
			return editor.data["fail"]
		"objective":
			var goal := MissionData.find(editor.data, "objectives", owner_id)
			return goal.get("when", []) if not goal.is_empty() else []
		"rule":
			var rule := MissionData.find(editor.data, "rules", owner_id)
			return rule.get(part, []) if not rule.is_empty() else []
	return []


func _entry(where: String, owner_id: String, part: String, index: int) -> Dictionary:
	var list := _list_of(where, owner_id, part)
	if index < 0 or index >= list.size() or not (list[index] is Dictionary):
		return {}
	return list[index]


## Klick in die Stadt für EIN Feld (at = {where, owner, part, index}). Ohne Kandidaten nur ein Hinweis.
func _ask_pick(at: Dictionary, field: String, kind: String) -> void:
	var info: Dictionary = PICKS[kind]
	if _pick_list(kind).is_empty():
		editor.ui.toast(String(info["none"]), EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(info["kinds"], String(info["prompt"]), func(hit: Dictionary) -> void:
		_set_later(at, field, kind, String(hit.get("id", ""))))


## ⌖ neben OBJECT einer MOVE-OBJECT-Aktion: nur Originalobjekte; ein frisch gewähltes Tor sinkt gleich um seine
## eigene Höhe (_set_move_target), statt um die Vorgabe
func _ask_move_object(at: Dictionary) -> void:
	var info: Dictionary = PICKS["original"]
	if _pick_list("original").is_empty():
		editor.ui.toast(String(info["none"]), EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(info["kinds"], String(info["prompt"]), func(hit: Dictionary) -> void:
		var id := String(hit.get("id", ""))
		var target := _entry("rule", String(at["owner"]), "do", int(at["index"]))
		if target.is_empty() or id == "":
			editor.ui.toast("THAT CARD IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
			return
		editor.edit("Pick object", func() -> void: _set_move_target(target, id))
		reveal("rule", String(at["owner"]))
		editor.ui.toast("%s CHOSEN – ▼ SINK, ▲ RAISE OR SLIDE ON THE CARD, ▶ PREVIEW TO SEE IT" % _object_word(id)))


## Gewähltes Ding eintragen – das Ziel frisch geholt, ein Rückgängig-Schritt, dann die Karte zeigen
func _set_later(at: Dictionary, field: String, kind: String, value: String) -> void:
	var where := String(at["where"])
	var index := int(at["index"])
	var target := _entry(where, String(at["owner"]), String(at.get("part", "when")), index)
	if target.is_empty() or value == "":
		editor.ui.toast("THAT CARD IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
		return
	editor.edit("Pick " + String(PICKS[kind]["word"]).to_lower(), func() -> void: target[field] = value)
	var owner := str(index) if where == "fail" else String(at["owner"])
	reveal(where, owner)
	var goal := MissionData.find(editor.data, "objectives", owner) if where == "objective" else {}
	if not goal.is_empty():
		var number := (editor.data["objectives"] as Array).find(goal) + 1
		editor.ui.toast("OBJECTIVE #%d: %s" % [number, MissionData.objective_text(goal, editor.data)])
	else:
		editor.ui.toast("%s CHOSEN" % _thing_word(kind, value))


## ⌖ neben PEOPLE / OBJECTS / WEAPONS (SPAWN, REMOVE, DESTROY, KILL, ALARM): mehrere nacheinander anklicken, nochmal =
## wieder heraus, ENTER übernimmt. kinds: Markerarten, die zählen; jeder Treffer landet nach seiner Art in units,
## objects oder items der Aktion (THING_FIELDS) – EIN Klickgang für eine gemischte Liste.
func _pick_things(at: Dictionary, kinds: Array) -> void:
	var picked := {}   # Feld der Aktion -> angeklickte Kennungen (Startwert: was schon drinsteht)
	var start := _entry("rule", String(at["owner"]), "do", int(at["index"]))
	var candidates := 0
	for kind: String in kinds:
		var field := String(THING_FIELDS.get(kind, ""))
		if field != "" and not picked.has(field):
			picked[field] = _list_field(start, field).duplicate()
	if kinds.has("unit"):
		candidates += (editor.data["units"] as Array).size()
	if kinds.has("object") or kinds.has("prop"):
		candidates += _pick_list("object").size()
	if kinds.has("item"):
		candidates += (editor.data["items"] as Array).size()
	if candidates == 0:
		editor.ui.toast(String(PICKS["unit" if kinds.has("unit") else "object"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	var prompt := PICK_THINGS
	if kinds.size() == 1 and kinds.has("unit"):
		prompt = PICK_PEOPLE
	elif not kinds.has("unit") and not kinds.has("item"):
		prompt = PICK_OBJECTS
	var done := func() -> void:
		var target := _entry("rule", String(at["owner"]), "do", int(at["index"]))
		if target.is_empty():
			editor.ui.toast("THAT CARD IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
			return
		var made := [0]
		editor.edit("Pick things", func() -> void:
			for field: String in picked:
				made[0] += _apply_things(target, field, picked[field]))
		reveal("rule", String(at["owner"]))
		_toast_scripted(int(made[0]))
	editor.start_script_pick(kinds, prompt, _toggle_thing.bind(picked), true, done)


## Ein Klick der gemischten Mehrfachauswahl: nach Markerart in die passende Liste (oder wieder heraus)
func _toggle_thing(hit: Dictionary, picked: Dictionary) -> void:
	var field := String(THING_FIELDS.get(String(hit.get("type", "")), ""))
	if field == "" or not picked.has(field):
		return
	_toggle_pick(hit, picked[field])


## Ein Klick einer Mehrfachauswahl: dazu oder – nochmal angeklickt – wieder heraus (picked wird verändert)
func _toggle_pick(hit: Dictionary, picked: Array) -> void:
	var id := String(hit.get("id", ""))
	if id == "":
		return
	if not picked.has(id):
		picked.append(id)
		return
	picked.erase(id)
	# nach der Meldung des Editors („+ id“) anzeigen, sonst stünde dort das Falsche
	Callable(editor.ui, "toast").call_deferred("– %s REMOVED – ENTER WHEN DONE" % id, EditorTheme.COL_CYAN)


# ==============================================================================
#  VORLAGEN: Ziele und Niederlagen
# ==============================================================================

func _goal_texts() -> Array:
	var unit := _selected("unit")
	var zone := _selected("zone")
	var item := _selected("item")
	var obj := _selected("object")
	var escort := "ESCORT PERSON TO ZONE…"
	if unit != "":
		escort = "ESCORT %s TO ZONE…" % unit
	elif zone != "":
		escort = "ESCORT PERSON TO %s…" % _zone_word(zone)
	# Hinbringen: was add_deliver_objective nehmen wird – Auswahl, sonst der einzige Koffer bzw. die einzige Zone
	var cargo := item if item != "" else _cargo_default(true)
	var target := zone if zone != "" else _zone_default(true)
	var deliver := "BRING %s TO %s" % ["THE " + _weapon_word(cargo) if cargo != "" else "ITEM",
		_zone_word(target) if target != "" else "ZONE"]
	if cargo == "" or target == "":
		deliver += "…"
	return [
		"EMPTY",
		"KILL %s" % unit if unit != "" else "KILL PERSON…",
		"REACH %s" % _zone_word(zone) if zone != "" else "REACH ZONE…",
		escort,
		"PERSUADE %s" % unit if unit != "" else "PERSUADE PERSON…",
		"TAKE THE %s" % _weapon_word(item) if item != "" else "TAKE WEAPON OR ITEM…",
		"KILL ALL HOSTILES",
		"DESTROY %s" % _object_word(obj) if obj != "" else "DESTROY OBJECT…",
		deliver,
	]


func _fail_texts() -> Array:
	var unit := _selected("unit")
	var sel: Dictionary = editor.selection
	var cover := "COVER BLOWN (ANY AGENT)"
	if String(sel.get("type", "")) == "agent":
		cover = "AGENT %d'S COVER BLOWN" % (int(sel.get("index", 0)) + 1)
	return ["ALL AGENTS DEAD", "%s MUST SURVIVE" % unit if unit != "" else "PERSON MUST SURVIVE…",
		"TIME LIMIT (%d S)" % int(TIME_LIMIT), cover]


## Texte der Vorlagen an die Auswahl anpassen („KILL C3D8“ statt „KILL PERSON…“) – OHNE den Reiter neu zu bauen:
## Ein Neuaufbau bei jedem Klick in die Stadt nähme einem Textfeld den Fokus.
func refresh_presets() -> void:
	for pair: Array in [[_goal_menu, _goal_texts()], [_fail_menu, _fail_texts()]]:
		var menu: Variant = pair[0]
		if not is_instance_valid(menu):
			continue
		var popup: PopupMenu = (menu as MenuButton).get_popup()
		var texts: Array = pair[1]
		for i in texts.size():
			var index := popup.get_item_index(i)
			if index >= 0:
				popup.set_item_text(index, String(texts[i]))


func _on_goal_menu(id: int) -> void:
	match id:
		GOAL_EMPTY:
			_add_goal("", "", "", "Add objective")
		GOAL_KILL:
			add_kill_objective(_selected("unit"))
		GOAL_REACH:
			add_reach_zone_objective(_selected("zone"))
		GOAL_ESCORT:
			add_escort(_selected("unit"), _selected("zone"))
		GOAL_PERSUADE:
			add_persuade_objective(_selected("unit"))
		GOAL_TAKE:
			add_take_weapon_objective(_selected("item"))
		GOAL_ALL_DEAD:
			_add_goal(MissionData.COND_ALL_DEAD, "", "", "Add objective: kill all hostiles")
		GOAL_DESTROY:
			_add_goal(MissionData.COND_DESTROYED, "object", _selected("object"), "Add objective: destroy")
		GOAL_DELIVER:
			add_deliver_objective(_selected("item"), _selected("zone"))


func _on_fail_menu(id: int) -> void:
	match id:
		FAIL_AGENTS:
			var fail: Array = editor.data["fail"]
			for i in fail.size():
				if fail[i] is Dictionary and String(fail[i].get("if", "")) == MissionData.COND_AGENTS_DEAD \
						and not bool(fail[i].get("not", false)):
					reveal("fail", str(i))
					editor.ui.toast("THIS IS ALREADY A DEFEAT CONDITION", EditorTheme.COL_NEUTRAL)
					return
			_add_fail(MissionData.new_condition(MissionData.COND_AGENTS_DEAD), "Add defeat: all agents dead")
			editor.ui.toast("DEFEAT ADDED: ALL AGENTS DEAD")
		FAIL_SURVIVE:
			add_survive_defeat(_selected("unit"))
		FAIL_TIME:
			var cond := MissionData.new_condition(MissionData.COND_TIME)
			cond["seconds"] = TIME_LIMIT
			_add_fail(cond, "Add defeat: time limit")
			editor.ui.toast("DEFEAT ADDED: TIME LIMIT %d S – CHANGE IT ON THE CARD" % int(TIME_LIMIT))
		FAIL_COVER:
			var cover := _new_condition(MissionData.COND_COVER_BLOWN)
			var fail: Array = editor.data["fail"]
			for i in fail.size():
				var other: Variant = fail[i]
				if other is Dictionary and String(other.get("if", "")) == MissionData.COND_COVER_BLOWN \
						and not bool(other.get("not", false)) and String(other.get("who", "")) == String(cover["who"]) \
						and String(other.get("by", "any")) == String(cover.get("by", "any")):
					reveal("fail", str(i))
					editor.ui.toast("THIS IS ALREADY A DEFEAT CONDITION", EditorTheme.COL_NEUTRAL)
					return
			_add_fail(cover, "Add defeat: cover blown")
			editor.ui.toast("DEFEAT ADDED: %s – SET WHO AND BY WHOM ON THE CARD" % _cond_title(cover))


## Ziel mit EINER Bedingung anlegen (kind "" = ganz leer). Fehlt die Person/Zone/Waffe, gleich in der Stadt anklicken.
func _add_goal(kind: String, field: String, value: String, label: String, extra := {}) -> void:
	var data: Dictionary = editor.data
	var goal := MissionData.new_objective(MissionData.new_id(data))
	if kind != "":
		var cond := MissionData.new_condition(kind)
		cond.merge(extra, true)
		if field != "":
			cond[field] = value
		goal["when"] = [cond]
	editor.edit(label, func() -> void: (data["objectives"] as Array).append(goal))
	var goal_id := String(goal["id"])
	reveal("objective", goal_id)
	if field != "" and value == "":
		_ask_pick({"where": "objective", "owner": goal_id, "part": "when", "index": 0}, field, String(field if field != "who" else "unit"))
		return
	var number := (data["objectives"] as Array).size()
	if kind == "":
		editor.ui.toast("OBJECTIVE #%d ADDED – ADD A CONDITION ON THE CARD" % number)
	else:
		editor.ui.toast("OBJECTIVE #%d ADDED: %s" % [number, MissionData.objective_text(goal, data)])


func add_kill_objective(unit_id: String) -> void:
	_add_goal(MissionData.COND_DEAD, "unit", unit_id, "Add objective: kill")


func add_persuade_objective(unit_id: String) -> void:
	_add_goal(MissionData.COND_PERSUADED, "unit", unit_id, "Add objective: persuade")


func add_reach_zone_objective(zone_id: String) -> void:
	_add_goal(MissionData.COND_IN_ZONE, "zone", zone_id, "Add objective: reach zone", {"who": MissionData.WHO_ANY_AGENT})


func add_take_weapon_objective(item_id: String) -> void:
	# Rückgängig-Text nach dem Ding: ein Koffer ist keine Waffe (+ TAKE ITEM OBJECTIVE im Formular)
	_add_goal(MissionData.COND_TAKEN, "item", item_id,
		"Add objective: take item" if _is_cargo(item_id) else "Add objective: take weapon")


## HINBRINGEN (Nutzerwunsch 2026-10-12: „einen Koffer aus einer Zentrale stehlen und zu einem Punkt bringen“): EIN Ziel
## ITEM DELIVERED TO ZONE in einem Rückgängig-Schritt. Ohne eigenen Titel – der Befehl kommt aus der Bedingung
## („BRING THE BRIEFCASE TO EXTRACT“) und bleibt so richtig, wenn man Koffer oder Zone später tauscht. Fehlt etwas:
## gibt es nur EINEN Koffer bzw. nur EINE Zone, steht er/sie gleich drin; sonst erst den Gegenstand, dann die Zone in
## der Stadt anklicken (wie beim Geleit).
func add_deliver_objective(item_id: String, zone_id: String) -> void:
	if item_id == "":
		item_id = _cargo_default(true)
	if zone_id == "":
		zone_id = _zone_default(true)
	if item_id != "":
		_add_goal(MissionData.COND_DELIVERED, "zone", zone_id, "Add objective: deliver item", {"item": item_id})
		return
	var data: Dictionary = editor.data
	var goal := MissionData.new_objective(MissionData.new_id(data))
	var cond := MissionData.new_condition(MissionData.COND_DELIVERED)
	cond["item"] = ""
	cond["zone"] = zone_id
	goal["when"] = [cond]
	editor.edit("Add objective: deliver item", func() -> void: (data["objectives"] as Array).append(goal))
	var goal_id := String(goal["id"])
	reveal("objective", goal_id)
	_ask_deliver({"where": "objective", "owner": goal_id, "part": "when", "index": 0})


func _add_fail(cond: Dictionary, label: String) -> int:
	var fail: Array = editor.data["fail"]
	editor.edit(label, func() -> void: fail.append(cond))
	var index := fail.size() - 1
	reveal("fail", str(index))
	return index


func add_survive_defeat(unit_id: String) -> void:
	var cond := MissionData.new_condition(MissionData.COND_DEAD)
	cond["unit"] = unit_id
	var index := _add_fail(cond, "Add defeat: person must survive")
	if unit_id == "":
		_ask_pick({"where": "fail", "owner": "", "part": "", "index": index}, "unit", "unit")
	else:
		editor.ui.toast("DEFEAT ADDED: THE MISSION FAILS IF %s DIES" % unit_id)


## Geleit in EINEM Schritt: Ziel „PERSUADE X“, Ziel „BRING X TO ZONE“ und die Niederlage „X is dead“. Eine Person
## folgt dem Trupp nur bekehrt (Persuadertron) – deshalb gehört das Bekehren als erstes Ziel dazu.
func add_escort(unit_id: String, zone_id := "") -> void:
	var data: Dictionary = editor.data
	var ids := _fresh_ids(2)
	var persuade := MissionData.new_objective(ids[0])
	var first := MissionData.new_condition(MissionData.COND_PERSUADED)
	first["unit"] = unit_id
	persuade["when"] = [first]
	var bring := MissionData.new_objective(ids[1])
	var second := MissionData.new_condition(MissionData.COND_IN_ZONE)
	second["who"] = unit_id
	second["zone"] = zone_id
	bring["when"] = [second]
	var dead := MissionData.new_condition(MissionData.COND_DEAD)
	dead["unit"] = unit_id
	editor.edit("Add escort objective", func() -> void:
		(data["objectives"] as Array).append(persuade)
		(data["objectives"] as Array).append(bring)
		(data["fail"] as Array).append(dead))
	var fail_index := (data["fail"] as Array).size() - 1
	reveal("objective", ids[0])
	if unit_id != "":
		editor.ui.toast("ESCORT ADDED: PERSUADE %s, THEN BRING %s TO THE ZONE" % [unit_id, unit_id])
		if zone_id == "":
			_ask_escort_zone(ids[1])
		return
	if (data["units"] as Array).is_empty():
		editor.ui.toast(String(PICKS["unit"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(["unit"], PICK_ESCORT, _escort_person_picked.bind(ids, fail_index, zone_id == ""))


## Die Person steht an drei Stellen (bekehren, hinbringen, darf nicht sterben) – ein Klick füllt alle drei
func _escort_person_picked(hit: Dictionary, ids: Array, fail_index: int, then_zone: bool) -> void:
	var id := String(hit.get("id", ""))
	if id == "":
		return
	var a := _entry("objective", String(ids[0]), "when", 0)
	var b := _entry("objective", String(ids[1]), "when", 0)
	var f := _entry("fail", "", "", fail_index)
	editor.edit("Pick escort person", func() -> void:
		if not a.is_empty():
			a["unit"] = id
		if not b.is_empty():
			b["who"] = id
		if not f.is_empty() and String(f.get("if", "")) == MissionData.COND_DEAD and String(f.get("unit", "")) == "":
			f["unit"] = id)
	reveal("objective", String(ids[0]))
	editor.ui.toast("ESCORT: PERSUADE %s, THEN BRING %s TO THE ZONE" % [id, id])
	if then_zone:
		# erst nach diesem Klick: der Editor beendet die Einzelauswahl NACH on_pick – sonst endete die neue gleich mit
		_ask_escort_zone.call_deferred(String(ids[1]))


func _ask_escort_zone(goal_id: String) -> void:
	if (editor.data["zones"] as Array).is_empty():
		editor.ui.toast(String(PICKS["zone"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	var at := {"where": "objective", "owner": goal_id, "part": "when", "index": 0}
	editor.start_script_pick(["zone"], PICK_ESCORT_ZONE, func(hit: Dictionary) -> void:
		_set_later(at, "zone", "zone", String(hit.get("id", ""))))


## n neue Kennungen, die weder in der Mission noch untereinander vorkommen (mehrere Einträge in EINEM Schritt)
func _fresh_ids(count: int) -> Array[String]:
	var ids: Array[String] = []
	while ids.size() < count:
		var id := MissionData.new_id(editor.data)
		if not ids.has(id):
			ids.append(id)
	return ids


# ==============================================================================
#  VORLAGEN: Regeln (Zone, Hinterhalt, Intro)
# ==============================================================================

## Neue Regel anlegen, aufklappen und zeigen. when leer = Vorgabe (MISSION STARTS).
func _add_rule(name: String, when: Array, actions: Array, label: String) -> String:
	var data: Dictionary = editor.data
	var rule := MissionData.new_rule(MissionData.new_id(data))
	if name != "":
		rule["name"] = name
	if not when.is_empty():
		rule["when"] = when
	rule["do"] = actions
	editor.edit(label, func() -> void: (data["rules"] as Array).append(rule))
	var rule_id := String(rule["id"])
	_open[rule_id] = true
	reveal("rule", rule_id)
	return rule_id


func _add_empty_rule() -> void:
	_add_rule("", [], [], "Add rule")
	editor.ui.toast("RULE ADDED")


func _zone_condition(zone_id: String) -> Dictionary:
	var cond := MissionData.new_condition(MissionData.COND_IN_ZONE)
	cond["who"] = MissionData.WHO_ANY_AGENT
	cond["zone"] = zone_id
	return cond


## Regel „wenn ein Agent die Zone betritt“: what = "ambush" (Leute anklicken, die dort erscheinen und hinrennen),
## "message" (Meldung) oder "win" (Mission gewonnen)
func add_zone_rule(zone_id: String, what: String) -> void:
	if zone_id == "":
		zone_id = _selected("zone")
	var zone := _zone_word(zone_id)
	match what:
		"ambush":
			_start_ambush(zone_id)
		"win":
			_add_rule("WIN AT " + zone, [_zone_condition(zone_id)], [MissionData.new_action(MissionData.ACT_WIN)],
				"Zone rule: win")
			editor.ui.toast("RULE ADDED: WHEN AN AGENT REACHES %s THE MISSION IS WON" % zone)
		_:
			var message := MissionData.new_action(MissionData.ACT_MESSAGE)
			message["text"] = "AGENT REACHED " + zone
			_add_rule("ENTER " + zone, [_zone_condition(zone_id)], [message], "Zone rule: message")
			editor.ui.toast("RULE ADDED: WHEN AN AGENT REACHES %s – EDIT THE MESSAGE ON THE CARD" % zone)


## Hinterhalt: die Gegner in der Stadt anklicken (nochmal = wieder heraus), ENTER baut in EINEM Schritt die Regel.
## Kein ALARM von selbst – der würde jede ALARM-RAISED-Regel auslösen; die Karte bietet ihn als Häkchen an.
func _start_ambush(zone_id: String) -> void:
	if (editor.data["units"] as Array).is_empty():
		editor.ui.toast(String(PICKS["unit"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	var picked: Array = []
	editor.start_script_pick(["unit"], PICK_AMBUSH, _toggle_pick.bind(picked), true, _finish_ambush.bind(zone_id, picked))


func _finish_ambush(zone_id: String, ids: Array) -> void:
	if ids.is_empty():
		editor.ui.toast("NOBODY PICKED – NO AMBUSH ADDED", EditorTheme.COL_NEUTRAL)
		return
	var data: Dictionary = editor.data
	var rule := MissionData.new_rule(MissionData.new_id(data))
	rule["name"] = "AMBUSH AT " + _zone_word(zone_id)
	rule["when"] = [_zone_condition(zone_id)]
	var spawn := MissionData.new_action(MissionData.ACT_SPAWN)
	spawn["units"] = ids.duplicate()
	var actions: Array = [spawn]
	for id: Variant in ids:
		var move := MissionData.new_action(MissionData.ACT_MOVE)
		move["unit"] = String(id)
		move["zone"] = zone_id
		move["run"] = true
		actions.append(move)
	rule["do"] = actions
	editor.edit("Add ambush", func() -> void:
		for id: Variant in ids:
			var unit := MissionData.find(data, "units", String(id))
			if not unit.is_empty():
				unit["spawn"] = MissionData.SPAWN_SCRIPT
		(data["rules"] as Array).append(rule))
	var rule_id := String(rule["id"])
	_open[rule_id] = true
	reveal("rule", rule_id)
	editor.ui.toast("AMBUSH ADDED – %d %s NOW APPEAR%s BY SCRIPT" % [ids.size(), "PERSON" if ids.size() == 1 else "PEOPLE",
		"S" if ids.size() == 1 else ""])


# ==============================================================================
#  EREIGNISSE IN ZWEI KLICKS: Inspektor („+ WHEN TOUCHED ▾“, „+ MOVE THIS WHEN ▾“ …) und Zwischensequenz
#  („PLAY WHEN ▾“). Ein Ding wählen → Menü → Reaktion: die Regel steht, offen im SCRIPT-Reiter, und was noch fehlt
#  (das Tor, die Feinde, die Zone, die Datei) wird gleich in der Stadt angeklickt bzw. im Dialog gewählt.
# ==============================================================================

## Auslöser der Schnellmenüs: [[Text, Tooltip], …], Kennung = Index (TRIG_*). „…“ = danach wird das Ding in der Stadt
## angeklickt (oder auf der Karte gewählt).
func trigger_items() -> Array:
	return [
		["MISSION STARTS", "Right when the mission begins"],
		["AFTER TIME…", "30 seconds after the start – change the time on the rule card"],
		["AGENT ENTERS ZONE…", "Then click the zone in the city"],
		["AGENT TOUCHES OBJECT…", "An agent walks up to an object (switch, terminal, door) – then click it in the city"],
		["OBJECT DESTROYED…", "When an object is wrecked – then click it in the city"],
		["OBJECT HIT…", "At the first hit on an object – then click it in the city"],
		["PERSON DIES…", "Then click the person in the city"],
		["PERSON PERSUADED…", "An agent converts the person with the Persuadertron – then click them in the city"],
		["WEAPON OR ITEM TAKEN…", "An agent picks up a weapon or a mission item – then click it in the city"],
		["FLAG IS SET", "Another rule ran SET FLAG – check the flag name on the card"],
		["ALARM RAISED", "A hostile spots the squad"],
		["OBJECTIVE DONE…", "When an objective is done – choose it on the card"],
		["TIMER RUNS OUT", "A countdown of START / STOP TIMER reaches zero – check the timer name on the card"],
		["COVER BLOWN", "An agent who is not disguised is hunted – a Clone Shield disguise holds until an enemy hit lands"],
		["FACTION HQ CUT OFF", "A faction HQ's radar is hacked or blown up, or the HQ is destroyed – choose the HQ on the card"],
		["ITEM DELIVERED…", "An agent brings a mission item (briefcase …) into a zone – then click the item and the zone " +
			"in the city (a single briefcase or zone is filled in by itself)"],
	]


## Reaktionen der Schnellmenüs: [[Text, Tooltip], …], Kennung = Index (REACT_*)
func reaction_items() -> Array:
	return [
		["PLAY CUTSCENE…", "Plays a cutscene – choose it on the card if there is more than one"],
		["SPAWN ENEMIES…", "Then click the people who should appear – they are set to APPEARS: BY SCRIPT"],
		["MOVE OBJECT (OPEN GATE)…", "Then click the gate, door or lift in the city – it sinks into the ground; " +
			"SLIDE, RAISE and PREVIEW on the card"],
		["EXPLOSION HERE", "A blast right here"],
		["PLAY SOUND…", "Then choose an audio file – it is heard right here"],
		["SHOW MESSAGE", "A line of text at the bottom of the screen – edit it on the card"],
		["ALARM ALL HOSTILES", "Every hostile hunts the squad"],
		["START TIMER", "A 60-second countdown on screen – a rule with TIMER RUNS OUT says what happens at zero"],
		["SET FLAG", "Other rules and objectives can check it with FLAG IS SET"],
		["WIN MISSION", "The mission is won"],
		["FAIL MISSION", "The mission is lost"],
		["EMPTY RULE", "Only the trigger – add the actions on the card"],
		["OPEN GATE + SEND TROOPS…", "Click the gate parts (each sinks by its own height), ENTER, then click the troops – " +
			"they appear BY SCRIPT with a flash and attack at once"],
	]


## Neue Regel WHEN cond THEN <Reaktion> in EINEM Rückgängig-Schritt, aufgeklappt im SCRIPT-Reiter. here = {"zone": id}
## oder {"object": id}: der Ort für EXPLOSION HERE / PLAY SOUND (und bei SPAWN ENEMIES in einer Zone: die Gerufenen
## rennen dorthin, wie beim Hinterhalt). Reaktionen mit Ziel starten danach die Auswahl (Leute, Tor, Zone, Datei).
func add_reaction_rule(cond: Dictionary, reaction: int, here: Dictionary = {}) -> void:
	var data: Dictionary = editor.data
	var when := MissionData.new_condition(String(cond.get("if", MissionData.COND_START)))
	when.merge(cond, true)
	var word: String = String(REACT_WORDS[reaction]) if reaction >= 0 and reaction < REACT_WORDS.size() else ""
	var title := _cond_title(when)
	var name: String = ("%s → %s" % [title, word]) if word != "" else title
	var action := {}
	var follow := ""   # was nach dem Anlegen noch fehlt: "spawn" | "move" | "zone" | "sound"
	var note := ""
	match reaction:
		REACT_CUTSCENE:
			action = MissionData.new_action(MissionData.ACT_CUTSCENE)
			var scenes: Array = data["cutscenes"]
			if scenes.size() == 1 and scenes[0] is Dictionary:
				action["cutscene"] = String(scenes[0].get("id", ""))
			elif scenes.is_empty():
				note = "NO CUTSCENES YET – MAKE ONE ON THE MISSION TAB (+ NEW CUTSCENE), THEN CHOOSE IT ON THE CARD"
			else:
				note = "CHOOSE THE CUTSCENE ON THE CARD"
		REACT_SPAWN:
			action = MissionData.new_action(MissionData.ACT_SPAWN)
			follow = "spawn"
		REACT_MOVE_OBJECT:
			action = MissionData.new_action(MissionData.ACT_MOVE_OBJECT)
			follow = "move"
		REACT_EXPLODE:
			action = MissionData.new_action(MissionData.ACT_EXPLODE)
			if not _place_at(action, here):
				follow = "zone"
		REACT_SOUND:
			action = MissionData.new_action(MissionData.ACT_SOUND)
			_place_at(action, here)
			follow = "sound"
		REACT_MESSAGE:
			action = MissionData.new_action(MissionData.ACT_MESSAGE)
			action["text"] = MissionData.condition_text(when, data, false).to_upper()
			note = "EDIT THE MESSAGE ON THE CARD"
		REACT_ALARM:
			action = MissionData.new_action(MissionData.ACT_ALARM)
		REACT_TIMER:
			action = MissionData.new_action(MissionData.ACT_TIMER)
			action["timer"] = _fresh_name("timer", _all_timers())
			note = "ADD A RULE WITH TIMER RUNS OUT '%s' FOR WHAT HAPPENS AT ZERO" % action["timer"]
		REACT_FLAG:
			action = MissionData.new_action(MissionData.ACT_FLAG)
			action["flag"] = MissionData.slug(title)
		REACT_WIN:
			action = MissionData.new_action(MissionData.ACT_WIN)
		REACT_FAIL:
			action = MissionData.new_action(MissionData.ACT_FAIL)
			if String(when.get("if", "")) == MissionData.COND_COVER_BLOWN and not bool(when.get("not", false)):
				action["text"] = "COVER BLOWN"
		REACT_GATE_TROOPS:
			follow = "gate_troops"   # Aktionen entstehen erst mit den Klicks (Torteile, dann Truppen)
	var rule_id := _add_rule(name, [when], [action] if not action.is_empty() else [], "Add event rule")
	var at := {"where": "rule", "owner": rule_id, "part": "do", "index": 0}
	match follow:
		"spawn":
			_start_reaction_spawn(rule_id, String(here.get("zone", "")))
		"move":
			_ask_move_object(at)
		"gate_troops":
			_ask_gate_parts(rule_id)
		"zone":
			_ask_pick(at, "zone", "zone")
		"sound":
			EditorAudioField.open_picker(editor, "", func(path: String) -> void:
				_set_entry_field(at, "file", path, "Sound file"), "CHOOSE THE SOUND")
		_:
			# Fehlt dem Auslöser selbst noch sein Ding (Aufruf ohne Kennung), gleich anklicken lassen
			if not _ask_missing({"where": "rule", "owner": rule_id, "part": "when", "index": 0}, when):
				editor.ui.toast(("RULE ADDED: %s – " % name) + note if note != "" else "RULE ADDED: " + name)


## Neue Regel WHEN <Auslöser aus trigger_items> THEN action (wird kopiert). name "" = der Satz der Aktion. Braucht
## der Auslöser ein Ding (Zone, Objekt, Person, Waffe), wird es gleich in der Stadt angeklickt.
func add_trigger_rule(trigger: int, action: Dictionary, name := "") -> void:
	var cond := _trigger_condition(trigger)
	var act: Dictionary = action.duplicate(true)
	var title: String = name if name != "" else MissionData.action_text(act, editor.data, false).to_upper()
	var rule_id := _add_rule(title, [cond], [act] if not act.is_empty() else [], "Add event rule")
	if _ask_missing({"where": "rule", "owner": rule_id, "part": "when", "index": 0}, cond):
		return
	match trigger:
		TRIG_TIME:
			editor.ui.toast("RULE ADDED: %s – SET THE TIME ON THE CARD" % title)
		TRIG_OBJECTIVE:
			if String(cond.get("objective", "")) == "":
				editor.ui.toast("RULE ADDED: %s – CHOOSE THE OBJECTIVE ON THE CARD" % title)
			else:
				editor.ui.toast("RULE ADDED: " + title)
		TRIG_FLAG:
			editor.ui.toast("RULE ADDED: %s – CHECK THE FLAG NAME ON THE CARD" % title)
		TRIG_TIMER:
			editor.ui.toast("RULE ADDED: %s – CHECK THE TIMER NAME ON THE CARD" % title)
		TRIG_COVER:
			editor.ui.toast("RULE ADDED: %s – SET WHO AND BY WHOM ON THE CARD" % title)
		TRIG_HQ_DOWN:
			editor.ui.toast("RULE ADDED: %s – CHOOSE THE HQ ON THE CARD" % title)
		_:
			editor.ui.toast("RULE ADDED: " + title)


## Tor-Regel: WHEN <Auslöser> THEN MOVE OBJECT object_id – ganz in den Boden (eigene Höhe + SINK_EXTRA), ohne zu
## warten. Weg, Drehung und Zeit lassen sich danach auf der Karte ändern (SLIDE, RAISE, PREVIEW).
func add_gate_rule(object_id: String, trigger: int) -> void:
	var move := MissionData.new_action(MissionData.ACT_MOVE_OBJECT)
	move["object"] = object_id
	move["offset"] = _sink_offset(object_id)
	move["wait"] = false
	add_trigger_rule(trigger, move, "OPEN " + _object_word(object_id))


## Bedingung zu einem Auslöser (TRIG_*), so weit wie ohne Klick möglich gefüllt
func _trigger_condition(trigger: int) -> Dictionary:
	match trigger:
		TRIG_TIME:
			return MissionData.new_condition(MissionData.COND_TIME)
		TRIG_ZONE:
			return _zone_condition("")
		TRIG_TOUCHED:
			return MissionData.new_condition(MissionData.COND_TOUCHED)
		TRIG_DESTROYED:
			return MissionData.new_condition(MissionData.COND_DESTROYED)
		TRIG_HIT:
			return MissionData.new_condition(MissionData.COND_DAMAGED)
		TRIG_DIES:
			return MissionData.new_condition(MissionData.COND_DEAD)
		TRIG_PERSUADED:
			return MissionData.new_condition(MissionData.COND_PERSUADED)
		TRIG_TAKEN:
			return MissionData.new_condition(MissionData.COND_TAKEN)
		TRIG_FLAG:
			var flag := MissionData.new_condition(MissionData.COND_FLAG)
			flag["flag"] = _default_flag()
			return flag
		TRIG_ALARM:
			return MissionData.new_condition(MissionData.COND_ALARM)
		TRIG_OBJECTIVE:
			var done := MissionData.new_condition(MissionData.COND_OBJECTIVE)
			var goals: Array = editor.data["objectives"]
			if goals.size() == 1 and goals[0] is Dictionary:
				done["objective"] = String(goals[0].get("id", ""))
			return done
		TRIG_TIMER:
			var timer := MissionData.new_condition(MissionData.COND_TIMER)
			timer["timer"] = _first_name(_all_actions(), "do", MissionData.ACT_TIMER, "timer", String(timer["timer"]))
			return timer
		TRIG_COVER:
			return MissionData.new_condition(MissionData.COND_COVER_BLOWN)
		TRIG_HQ_DOWN:
			return MissionData.new_condition(MissionData.COND_HQ_DOWN)
		TRIG_DELIVERED:
			# Nur, was eindeutig ist (der einzige Koffer, die einzige Zone) – den Rest klickt man an (_ask_missing). Die
			# Auswahl zählt hier nicht: Gewählt ist das Ding, das sich bewegen oder erscheinen soll.
			var deliver := MissionData.new_condition(MissionData.COND_DELIVERED)
			deliver["item"] = _cargo_default(true)
			deliver["zone"] = _zone_default(true)
			return deliver
	return MissionData.new_condition(MissionData.COND_START)


## Was einer Bedingung noch fehlt, das man in der Stadt anklickt: [Feld, Auswahlart] – [] wenn nichts fehlt
func _missing_pick(cond: Dictionary) -> Array:
	var pick: Array = []
	match String(cond.get("if", "")):
		MissionData.COND_IN_ZONE:
			pick = ["zone", "zone"]
		MissionData.COND_TOUCHED, MissionData.COND_DESTROYED, MissionData.COND_DAMAGED:
			pick = ["object", "object"]
		MissionData.COND_DEAD, MissionData.COND_PERSUADED:
			pick = ["unit", "unit"]
		MissionData.COND_TAKEN:
			pick = ["item", "item"]
		MissionData.COND_DELIVERED:
			# Zwei Dinge: erst der Gegenstand (danach fragt _ask_deliver selbst nach der Zone), sonst die Zone
			pick = ["item", "item"] if String(cond.get("item", "")) == "" else ["zone", "zone"]
	if pick.is_empty() or String(cond.get(String(pick[0]), "")) != "":
		return []
	return pick


## Was dem Auslöser fehlt (_missing_pick), in der Stadt anklicken lassen – at zeigt auf die Bedingung. ITEM DELIVERED
## ohne Gegenstand fragt danach gleich die Zone ab. false = es fehlt nichts.
func _ask_missing(at: Dictionary, cond: Dictionary) -> bool:
	var missing := _missing_pick(cond)
	if missing.is_empty():
		return false
	if String(cond.get("if", "")) == MissionData.COND_DELIVERED and String(missing[0]) == "item":
		_ask_deliver(at)
	else:
		_ask_pick(at, String(missing[0]), String(missing[1]))
	return true


## ITEM DELIVERED: den Gegenstand anklicken – ist danach die Zone noch leer, gleich die Zone (wie beim Geleit)
func _ask_deliver(at: Dictionary) -> void:
	if _pick_list("item").is_empty():
		editor.ui.toast(String(PICKS["item"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(PICKS["item"]["kinds"], PICK_DELIVER_ITEM, func(hit: Dictionary) -> void:
		var id := String(hit.get("id", ""))
		_set_later(at, "item", "item", id)
		var target := _entry(String(at["where"]), String(at["owner"]), String(at.get("part", "when")), int(at["index"]))
		if id != "" and not target.is_empty() and String(target.get("zone", "")) == "":
			# erst nach diesem Klick: der Editor beendet die Einzelauswahl NACH on_pick – sonst endete die neue gleich mit
			_ask_deliver_zone.call_deferred(at))


func _ask_deliver_zone(at: Dictionary) -> void:
	if (editor.data["zones"] as Array).is_empty():
		editor.ui.toast(String(PICKS["zone"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(["zone"], PICK_DELIVER_ZONE, func(hit: Dictionary) -> void:
		_set_later(at, "zone", "zone", String(hit.get("id", ""))))


## Kurzer Name eines Auslösers für den Regelnamen („TOUCH OBJECT 3F9A“, „ENTER EXTRACT“, „C3D8 DIES“)
func _cond_title(cond: Dictionary) -> String:
	var obj := String(cond.get("object", ""))
	var thing: String = _object_word(obj) if obj != "" else "OBJECT…"
	var unit := String(cond.get("unit", ""))
	match String(cond.get("if", "")):
		MissionData.COND_START:
			return "MISSION START"
		MissionData.COND_TIME:
			return "AFTER %d S" % int(float(cond.get("seconds", 30.0)))
		MissionData.COND_IN_ZONE:
			var zone := String(cond.get("zone", ""))
			return "ENTER " + (_zone_word(zone) if zone != "" else "ZONE…")
		MissionData.COND_TOUCHED:
			return "TOUCH " + thing
		MissionData.COND_DESTROYED:
			return thing + " DESTROYED"
		MissionData.COND_DAMAGED:
			return thing + " HIT"
		MissionData.COND_DEAD:
			return (unit if unit != "" else "PERSON…") + " DIES"
		MissionData.COND_PERSUADED:
			return (unit if unit != "" else "PERSON…") + " PERSUADED"
		MissionData.COND_BODY_FOUND:
			return ("BODY OF " + unit if unit != "" else "A BODY") + " FOUND"
		MissionData.COND_TAKEN:
			var item := String(cond.get("item", ""))
			return "TAKE " + (_weapon_word(item) if item != "" else "WEAPON…")
		MissionData.COND_DELIVERED:
			# "BRING BRIEFCASE TO EXTRACT" – dieselben Wörter wie der Zieltext
			var item := String(cond.get("item", ""))
			var zone := String(cond.get("zone", ""))
			return "BRING %s TO %s" % [_weapon_word(item) if item != "" else "ITEM…",
				_zone_word(zone) if zone != "" else "ZONE…"]
		MissionData.COND_FLAG:
			return "FLAG " + String(cond.get("flag", "")).to_upper()
		MissionData.COND_ALARM:
			return "ALARM"
		MissionData.COND_OBJECTIVE:
			return "OBJECTIVE DONE"
		MissionData.COND_TIMER:
			return "TIMER %s RUNS OUT" % String(cond.get("timer", "")).to_upper()
		MissionData.COND_COVER_BLOWN:
			var who := String(cond.get("who", MissionData.WHO_ANY_AGENT))
			var text := "COVER BLOWN"
			if who == MissionData.WHO_ALL_AGENTS:
				text = "ALL COVERS BLOWN"
			elif MissionData.agent_slot(who) >= 0:
				text = "A%d COVER BLOWN" % (MissionData.agent_slot(who) + 1)
			var by := String(cond.get("by", "any"))
			if COVER_BY_WORDS.has(by):
				text += " BY " + String(COVER_BY_WORDS[by])
			return ("NOT " + text) if bool(cond.get("not", false)) else text
		MissionData.COND_HQ_DOWN:
			# "POLICE HQ RADAR HACKED" / "ANY HQ CUT OFF" / "EVERY HQ DESTROYED"
			var faction := String(cond.get("faction", MissionData.HQ_ANY))
			var hq := "ANY HQ" if faction == MissionData.HQ_ANY else ("EVERY HQ" if faction == MissionData.HQ_ALL
				else String(MissionData.HQ_NAMES.get(faction, faction)).to_upper())
			var text := "%s %s" % [hq, String(HQ_WHAT_WORDS.get(String(cond.get("what", "")), "CUT OFF"))]
			return ("NOT " + text) if bool(cond.get("not", false)) else text
		MissionData.COND_ORDERS_DONE, MissionData.COND_ORDERS_STEP, MissionData.COND_BOMB_ARMED:
			# "5F75 FINISHED ORDERS A" / "5F75 PLACED THE BOMB (A2)" / "BOMB OF 5F75 GONE"
			var orders = editor.get("orders_tool")
			if orders != null:
				return String(orders.cond_title(cond))
	return MissionData.condition_text(cond, editor.data, false).to_upper()


## SPAWN ENEMIES aus einem Schnellmenü: Leute anklicken (nochmal = heraus), ENTER trägt sie in die SPAWN-Aktion der
## neuen Regel ein, stellt sie auf BY SCRIPT und – war der Auslöser eine Zone – lässt sie dorthin rennen (Hinterhalt)
## alarm: OPEN GATE + SEND TROOPS – die Gewählten erscheinen mit Lichtblitz und bekommen gleich ALARM (greifen an)
func _start_reaction_spawn(rule_id: String, zone_id: String, alarm := false) -> void:
	if (editor.data["units"] as Array).is_empty():
		editor.ui.toast(String(PICKS["unit"]["none"]), EditorTheme.COL_NEUTRAL)
		return
	var picked: Array = []
	editor.start_script_pick(["unit"], PICK_TROOPS if alarm else PICK_AMBUSH, _toggle_pick.bind(picked), true,
		_finish_reaction_spawn.bind(rule_id, zone_id, picked, alarm))


## OPEN GATE + SEND TROOPS, Schritt 1: Torteile anklicken (nochmal = heraus) – jedes bekommt ein eigenes MOVE OBJECT,
## das es um SEINE Höhe versenkt (zwei Torflügel verschiedener Größe sinken beide ganz). Danach Schritt 2: die Truppen.
func _ask_gate_parts(rule_id: String) -> void:
	if _pick_list("original").is_empty():
		editor.ui.toast("NO ORIGINAL OBJECTS FOR A GATE – NOW CLICK THE TROOPS", EditorTheme.COL_NEUTRAL)
		_start_reaction_spawn.call_deferred(rule_id, "", true)
		return
	var picked: Array = []
	editor.start_script_pick(PICKS["original"]["kinds"], PICK_GATE, _toggle_pick.bind(picked), true,
		_finish_gate_parts.bind(rule_id, picked))


func _finish_gate_parts(rule_id: String, ids: Array) -> void:
	var rule := MissionData.find(editor.data, "rules", rule_id)
	if rule.is_empty():
		editor.ui.toast("THAT RULE IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
		return
	var parts: Array = []
	for id: Variant in ids:
		if not _city_entry("objects", String(id)).is_empty():
			parts.append(String(id))
	if parts.is_empty():
		editor.ui.toast("NO GATE PICKED – NOW CLICK THE TROOPS", EditorTheme.COL_NEUTRAL)
	else:
		var actions: Array = rule["do"]
		editor.edit("Pick gate parts", func() -> void:
			for id: String in parts:
				var move := MissionData.new_action(MissionData.ACT_MOVE_OBJECT)
				move["object"] = id
				move["offset"] = _sink_offset(id)
				move["wait"] = false
				actions.append(move))
		editor.ui.toast("%s SINK – NOW CLICK THE TROOPS, ENTER WHEN DONE" % Inspector.plural(parts.size(), "GATE PART"))
	# erst nach diesem Klick: der Editor beendet die laufende Auswahl, bevor die nächste beginnt
	_start_reaction_spawn.call_deferred(rule_id, "", true)


func _finish_reaction_spawn(rule_id: String, zone_id: String, ids: Array, alarm := false) -> void:
	var rule := MissionData.find(editor.data, "rules", rule_id)
	if rule.is_empty():
		editor.ui.toast("THAT RULE IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
		return
	if ids.is_empty():
		reveal("rule", rule_id)
		editor.ui.toast("NOBODY PICKED – CHOOSE THE PEOPLE ON THE CARD", EditorTheme.COL_NEUTRAL)
		return
	var actions: Array = rule["do"]
	editor.edit("Pick ambush", func() -> void:
		var spawn := {}
		for action: Variant in actions:
			if action is Dictionary and String(action.get("do", "")) == MissionData.ACT_SPAWN:
				spawn = action
				break
		if spawn.is_empty():
			spawn = MissionData.new_action(MissionData.ACT_SPAWN)
			actions.append(spawn)
		var listed := _list_field(spawn, "units").duplicate()
		for id: Variant in ids:
			if not listed.has(id):
				listed.append(id)
		_apply_things(spawn, "units", listed)   # neu Angekreuzte erscheinen ab jetzt BY SCRIPT
		if alarm:
			spawn["effect"] = MissionData.EFFECT_FLASH
			# ALARM genau für diese Truppen – eine ALARM-Aktion mit leerer Liste meint schon alle Feinde
			var alarm_act := {}
			for action: Variant in actions:
				if action is Dictionary and String(action.get("do", "")) == MissionData.ACT_ALARM:
					alarm_act = action
					break
			if alarm_act.is_empty():
				alarm_act = MissionData.new_action(MissionData.ACT_ALARM)
				alarm_act["units"] = ids.duplicate()
				actions.append(alarm_act)
			elif not _list_field(alarm_act, "units").is_empty():
				var units := _list_field(alarm_act, "units").duplicate()
				for id: Variant in ids:
					if not units.has(id):
						units.append(id)
				alarm_act["units"] = units
		if zone_id != "":
			for id: Variant in ids:
				var move := MissionData.new_action(MissionData.ACT_MOVE)
				move["unit"] = String(id)
				move["zone"] = zone_id
				move["run"] = true
				actions.append(move))
	reveal("rule", rule_id)
	if alarm:
		editor.ui.toast("%s STORM%s OUT WHEN THIS RULE RUNS – THEY APPEAR BY SCRIPT AND ATTACK AT ONCE" %
			[Inspector.plural(ids.size(), "PERSON"), "S" if ids.size() == 1 else ""])
		return
	editor.ui.toast("%s APPEAR%s BY SCRIPT WHEN THIS RULE RUNS%s" % [Inspector.plural(ids.size(), "PERSON"),
		"S" if ids.size() == 1 else "", (" – THEY RUN TO " + _zone_word(zone_id)) if zone_id != "" else ""])


func _is_start_rule(rule: Dictionary) -> bool:
	for cond: Dictionary in rule.get("when", []):
		if String(cond.get("if", "")) == MissionData.COND_START and not bool(cond.get("not", false)):
			return true
	return false


## Regeln, die diese Zwischensequenz abspielen
func _players(scene_id: String) -> Array:
	var out: Array = []
	for rule: Dictionary in editor.data["rules"]:
		for action: Dictionary in rule.get("do", []):
			if String(action.get("do", "")) == MissionData.ACT_CUTSCENE and String(action.get("cutscene", "")) == scene_id:
				out.append(rule)
				break
	return out


## „OPENING (when mission starts)“ – welche Regel(n) die Zwischensequenz abspielen; "" = keine
func played_by(scene_id: String) -> String:
	var parts := PackedStringArray()
	for rule: Dictionary in _players(scene_id):
		parts.append("%s (%s)" % [String(rule.get("name", rule.get("id", ""))), _when_text(rule)])
	return ", ".join(parts)


func _when_text(rule: Dictionary) -> String:
	var parts := PackedStringArray()
	for cond: Dictionary in rule.get("when", []):
		parts.append(MissionData.condition_text(cond, editor.data))
	if parts.is_empty():
		return "never"
	return "when " + (" or " if String(rule.get("mode", MissionData.MODE_ALL)) == MissionData.MODE_ANY else " and ").join(parts)


## + INTRO CUTSCENE: Gibt es schon ein Intro, dorthin springen statt es doppelt laufen zu lassen. Sonst die erste
## Zwischensequenz, die noch keine Regel abspielt – oder eine neue, leere „INTRO“ – beim Start abspielen.
func add_intro() -> void:
	for rule: Dictionary in editor.data["rules"]:
		if _is_start_rule(rule) and _has_action(rule, MissionData.ACT_CUTSCENE):
			reveal("rule", String(rule["id"]))
			editor.ui.toast("THIS MISSION ALREADY HAS AN INTRO: %s" % String(rule.get("name", rule["id"])), EditorTheme.COL_NEUTRAL)
			return
	var scene_id := ""
	for scene: Dictionary in editor.data["cutscenes"]:
		if _players(String(scene["id"])).is_empty():
			scene_id = String(scene["id"])
			break
	_play_at_start(scene_id)


## Diese Zwischensequenz beim Missionsstart abspielen (Knopf PLAY AT MISSION START) – nie doppelt
func play_at_start(scene_id: String) -> void:
	for rule: Dictionary in _players(scene_id):
		if _is_start_rule(rule):
			reveal("rule", String(rule["id"]))
			editor.ui.toast("ALREADY PLAYS WHEN THE MISSION STARTS: %s" % String(rule.get("name", rule["id"])), EditorTheme.COL_NEUTRAL)
			return
	_play_at_start(scene_id)


## Regel INTRO (start -> spielen). scene_id "" = neue leere Zwischensequenz „INTRO“. Ohne Einstellungen geht es
## gleich ins Werkzeug CUTSCENE, denn dort entstehen die Einstellungen (Taste C).
func _play_at_start(scene_id: String) -> void:
	var data: Dictionary = editor.data
	var ids := _fresh_ids(2)
	var scene := MissionData.find(data, "cutscenes", scene_id)
	var fresh := {}
	if scene.is_empty():
		fresh = MissionData.new_cutscene(ids[1])
		fresh["name"] = "INTRO"
		scene = fresh
	var rule := MissionData.new_rule(ids[0])
	rule["name"] = "INTRO"
	var action := MissionData.new_action(MissionData.ACT_CUTSCENE)
	action["cutscene"] = String(scene["id"])
	rule["do"] = [action]
	editor.edit("Intro cutscene", func() -> void:
		if not fresh.is_empty():
			(data["cutscenes"] as Array).append(fresh)
		(data["rules"] as Array).append(rule))
	_open[ids[0]] = true
	reveal("rule", ids[0])
	if (scene.get("shots", []) as Array).is_empty():
		editor.brush["cutscene"] = String(scene["id"])
		editor.set_tool("camera")
		editor.ui.toast("FLY TO THE FIRST VIEW AND PRESS C")
	else:
		editor.ui.toast("INTRO ADDED: %s PLAYS WHEN THE MISSION STARTS" % String(scene.get("name", scene["id"])))


# ==============================================================================
#  MISSION (Titel, Briefing, Stadtleben, Zwischensequenzen)
# ==============================================================================

func build_mission(box: VBoxContainer) -> void:
	Inspector.clear(box)
	var data: Dictionary = editor.data
	_check_box(box)
	Form.heading(box, "MISSION")
	Form.line(_row(box, "TITLE", "Shown in the main menu"), String(data.get("title", "")),
		func(v: String) -> void: editor.edit("Title", func() -> void: data["title"] = v), "Mission title")
	Form.note(box, "BRIEFING (shown in the mission menu)")
	Form.text_area(box, String(data.get("briefing", "")),
		func(v: String) -> void: editor.edit("Briefing", func() -> void: data["briefing"] = v), 110.0)
	Form.note(box, "File: " + (String(editor.path).get_file() if String(editor.path) != "" else "(not saved yet)"))
	_campaign_section(box, data)
	Form.separator(box)
	Form.heading(box, "CITY LIFE")
	var world: Dictionary = data["world"]
	var civ := _row(box, "CIVILIANS", "How many people walk the streets")
	var civ_label := Label.new()
	Form.slider(civ, float(world.get("civilians", 1.0)) * 100.0, 0.0, 100.0, 5.0,
		func(v: float) -> void: editor.edit("Civilians", func() -> void: world["civilians"] = v / 100.0), civ_label)
	civ.add_child(civ_label)
	var traffic := _row(box, "TRAFFIC", "How many cars drive and fly")
	var traffic_label := Label.new()
	Form.slider(traffic, float(world.get("traffic", 1.0)) * 100.0, 0.0, 100.0, 5.0,
		func(v: float) -> void: editor.edit("Traffic", func() -> void: world["traffic"] = v / 100.0), traffic_label)
	traffic.add_child(traffic_label)
	for label: Label in [civ_label, traffic_label]:
		label.custom_minimum_size.x = 44.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# SAAT DES STADTLEBENS (world.life_seed, life_seed.gd; Nutzer 2026-10-20: „der seed bleibt für jede map gleich, kann aber im
	# editor geändert werden.“): Zahlenfeld (behält beim Tippen den Fokus) und Würfel für eine neue. Die Stadt selbst bleibt gleich.
	var seed_row := _row(box, "LIFE SEED", "Same seed = same city life on every start")
	Form.spin(seed_row, float(MissionData.life_seed_of(data, String(editor.path))), 0.0, float(MissionData.LIFE_SEED_MAX), 1.0,
		func(v: float) -> void: editor.edit("Life seed", func() -> void: world[MissionData.LIFE_SEED_KEY] = int(v), false))
	_small(seed_row, "⚄ ROLL", func() -> void:
		var fresh := MissionData.new_life_seed()
		editor.edit("Life seed", func() -> void: world[MissionData.LIFE_SEED_KEY] = fresh),
		"Roll a new random seed – people walk, gather and drive differently; the city itself stays the same")
	_explain(box, "Same seed = same city life on every start")
	# TAGESZEIT (world.dusk): sofort sichtbar – der Regler stellt Licht, Himmel und Dunst des Editors gleich mit
	var dusk_row := _row(box, "TIME OF DAY", "Deep night (0) … sunset (100): sky, ambient light, a low sun instead of the moon, warm haze")
	var dusk_label := Label.new()
	Form.slider(dusk_row, float(world.get("dusk", 0.0)) * 100.0, 0.0, 100.0, 5.0,
		func(v: float) -> void:
			editor.edit("Time of day", func() -> void: world["dusk"] = v / 100.0)
			WorldEnvironmentBuilder.apply_dusk(editor, editor.environment, v / 100.0), dusk_label)
	dusk_row.add_child(dusk_label)
	dusk_label.custom_minimum_size.x = 44.0
	dusk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Form.note(box, "TIME OF DAY: 0 = deep night, 100 = sunset")
	Form.check(box, "POLICE PATROLS AND DRONES", bool(world.get("police", true)),
		func(on: bool) -> void: editor.edit("Police", func() -> void: world["police"] = on, false),
		"Police officers walk the streets and drones fly over the city")
	Form.check(box, "AUTO FACTION HQS", bool(world.get("auto_hq", true)),
		func(on: bool) -> void: editor.edit("Auto HQs", func() -> void: world["auto_hq"] = on, false),
		"On: every faction without a flagged house takes the biggest free house as its HQ (guards, squads, radar). " +
		"Off: only houses you gave a FACTION flag become HQs")

	Form.separator(box)
	Form.heading(box, "CUTSCENES")
	Form.note(box, "Record shots with the CUTSCENE tool (8): fly the camera to a view and press C. " +
		"A cutscene only plays when a rule says PLAY CUTSCENE – e.g. PLAY AT MISSION START.")
	var scenes: Array = data["cutscenes"]
	for i in scenes.size():
		_cutscene_card(box, scenes, i)
	Form.button(box, "+ NEW CUTSCENE", _add_cutscene, "A new, empty cutscene – the CUTSCENE tool (8) records its shots")


## KAMPAGNE UND SEITE (Nutzerwünsche 2026-10-05: „Ich spiele eine KAMPAGNE: EuroCorp oder die Church of the New Epoch,
## die Missionen darin sind LINEAR“ und „nicht nur EuroCorp spielen, sondern auch die anderen FRAKTIONEN“): Kampagne,
## Stelle darin und die Reihenfolge der ganzen Kampagne, darunter PLAY AS. In einer Kampagne IST die Seite die der
## Kampagne – PLAY AS ist dann gesperrt und zeigt sie (MissionData.player_faction_of: dieselbe Regel wie Spiel und Menü,
## auch für ungespeicherte Daten).
func _campaign_section(box: VBoxContainer, data: Dictionary) -> void:
	Form.separator(box)
	Form.heading(box, "CAMPAIGN & SIDE")
	var campaign := PlayerFaction.sanitize_campaign(data.get("campaign", MissionData.CAMPAIGN_NONE))
	var row := _row(box, "CAMPAIGN", "A single mission, or one step of the EuroCorp or Church campaign")
	var pick := Form.option(row, PlayerFaction.CAMPAIGN_ITEMS, campaign, func(v: Variant) -> void:
		_set_campaign(String(v)))
	_tint_items(pick, PlayerFaction.CAMPAIGN_ITEMS, true)
	if campaign == MissionData.CAMPAIGN_NONE:
		_explain(box, "A single mission – listed under SINGLE MISSIONS in the menu and always playable. Choose a " +
			"campaign to make it one step of a chain.")
	else:
		var pos := _row(box, "POSITION", "Where this mission stands in the campaign – the menu lists the campaign in this order")
		var spin := Form.spin(pos, float(_campaign_order(data)), 1.0, float(MissionData.CAMPAIGN_ORDER_MAX), 1.0,
			func(v: float) -> void: editor.edit("Campaign position", func() -> void: data["campaign_order"] = int(v), false))
		spin.prefix = "#"
		_explain(box, "Players must win #1 to unlock #2, #2 to unlock #3 … Gaps don't matter, only the order.")
		_campaign_list(box, data, campaign)
	# PLAY AS – in einer Kampagne gesperrt (die Kampagne bestimmt die Seite)
	var locked := campaign != MissionData.CAMPAIGN_NONE
	var faction := MissionData.player_faction_of(data)
	var side := _row(box, "PLAY AS", "Faction of your four agents")
	var play := Form.option(side, PlayerFaction.ITEMS, faction, func(v: Variant) -> void: _set_play_as(String(v)))
	_tint_items(play, PlayerFaction.ITEMS, false)
	play.disabled = locked
	if locked:
		play.tooltip_text = "%s – set by the campaign. Choose CAMPAIGN NONE to pick freely." % PlayerFaction.full_name(faction)
		_explain(box, "Set by the campaign: every %s mission is played as %s. Choose CAMPAIGN NONE to pick the side freely."
			% [PlayerFaction.campaign_title(campaign), PlayerFaction.full_name(faction)])
		return
	var tip := ""
	for item: Array in PlayerFaction.ITEMS:
		if String(item[0]) == faction:
			tip = String(item[2])
	_explain(box, "Faction of your four agents – allies won't attack you, their enemies will. " + tip)


## Kampagne wählen. Neu in einer Kampagne: ans ENDE der Kette (höchste Stelle der anderen Missionen + 1) – eine neue
## Mission schiebt sich so nie still vor eine, die Spieler schon gewonnen haben. Die Seite der Kampagne wird gleich
## mitgeschrieben (wie normalize beim Laden), damit Datei, Agenten im Bild und Briefing sofort stimmen. Zurück auf NONE
## bleibt die Seite stehen – PLAY AS ist dann wieder frei.
func _set_campaign(campaign: String) -> void:
	var data: Dictionary = editor.data
	var key := PlayerFaction.sanitize_campaign(campaign)
	if key == PlayerFaction.sanitize_campaign(data.get("campaign", MissionData.CAMPAIGN_NONE)):
		return
	if key == MissionData.CAMPAIGN_NONE:
		editor.edit("Campaign", func() -> void: data["campaign"] = key)
		editor.ui.toast("SINGLE MISSION – PLAY AS IS FREE AGAIN")
		return
	var order := mini(_last_position(key) + 1, MissionData.CAMPAIGN_ORDER_MAX)
	var faction := PlayerFaction.campaign_faction(key)
	editor.edit("Campaign", func() -> void:
		data["campaign"] = key
		data["campaign_order"] = order
		data["player_faction"] = faction)
	editor.ui.toast("%s CAMPAIGN · POSITION #%d · PLAYED AS %s" % [PlayerFaction.campaign_title(key), order,
		PlayerFaction.display(faction)], PlayerFaction.color(faction))


func _set_play_as(value: String) -> void:
	var data: Dictionary = editor.data
	var key := PlayerFaction.sanitize(value)
	editor.edit("Play as", func() -> void: data["player_faction"] = key)
	editor.ui.toast("YOUR AGENTS: %s" % PlayerFaction.full_name(key), PlayerFaction.color(key))


## CAMPAIGN ORDER, nur lesen: die Kette, wie das Menü sie zeigt – diese Mission hervorgehoben, gleiche Stellen gelb
## (dann entscheidet der Titel, und das ist selten gemeint). Der Tooltip jeder Zeile sagt, was sie freischaltet.
func _campaign_list(box: VBoxContainer, data: Dictionary, campaign: String) -> void:
	var chain := _campaign_chain(data, campaign)
	var counts := {}
	for entry: Dictionary in chain:
		var order := int(entry.get("campaign_order", 1))
		counts[order] = int(counts.get(order, 0)) + 1
	var accent: Color = PlayerFaction.campaign(campaign).get("color", EditorTheme.COL_PANEL_EDGE)
	var card := Form.card(box, accent.darkened(0.35))
	var head := _caption_label(card, "CAMPAIGN ORDER – %s" % PlayerFaction.campaign_title(campaign))
	head.add_theme_color_override("font_color", accent)
	var clash := false
	for i in chain.size():
		var entry: Dictionary = chain[i]
		var mine := bool(entry.get("this", false))
		var order := int(entry.get("campaign_order", 1))
		var double := int(counts.get(order, 0)) > 1
		clash = clash or double
		var title := String(entry.get("title", "")).strip_edges()
		var line := Label.new()
		line.text = "%s#%d   %s%s%s" % ["▶ " if mine else "", order, title.to_upper() if title != "" else "(UNTITLED)",
			"   ◀ THIS MISSION" if mine else "", "   ⚠ SAME POSITION" if double else ""]
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.custom_minimum_size = Vector2(60.0, 0.0)
		line.add_theme_font_size_override("font_size", 13 if mine else 12)
		var color := EditorTheme.COL_CYAN if mine else EditorTheme.COL_TEXT
		if double:
			color = EditorTheme.COL_NEUTRAL
		line.add_theme_color_override("font_color", color)
		var file := String(entry.get("file", ""))
		var unlock := "Always playable – the first mission of the campaign." if i == 0 else \
			"Unlocked once players have won %s." % String(chain[i - 1].get("title", "the mission before")).to_upper()
		line.tooltip_text = "%s\n%s%s" % [line.text, unlock,
			"\nFile: " + file if file != "" else "\nNot saved yet"]
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		if mine:
			# Die eigene Zeile auf einem hellen Streifen – auf einen Blick zu finden, auch in einer langen Kampagne
			var strip := PanelContainer.new()
			strip.add_theme_stylebox_override("panel", EditorTheme.box(Color(EditorTheme.COL_CYAN, 0.12),
				EditorTheme.COL_CYAN.darkened(0.3), 4, 1, 2.0))
			card.add_child(strip)
			strip.add_child(line)
		else:
			card.add_child(line)
	if clash:
		Form.note(card, "Yellow: two missions share a position – the title decides their order. Give each its own number.",
			EditorTheme.COL_NEUTRAL)
	Form.note(card, "The menu reads the saved files – SAVE to put this mission's changes into the campaign.")


## Die Kette einer Kampagne: alle lesbaren Missionsdateien mit dieser Kampagne, DIESE Mission mit ihren ungespeicherten
## Werten statt der gespeicherten (Eintrag mit "this"), sortiert wie das Menü (profiles.gd campaign_missions: Stelle,
## Titel, Dateiname) – der Autor sieht dieselbe Reihenfolge wie die Spieler.
func _campaign_chain(data: Dictionary, campaign: String) -> Array[Dictionary]:
	var own_file := String(editor.path).get_file()
	var chain: Array[Dictionary] = []
	for entry: Dictionary in _mission_list():
		if entry.has("error") or (own_file != "" and String(entry.get("file", "")) == own_file):
			continue
		if String(entry.get("campaign", "")) == campaign:
			chain.append(entry)
	chain.append({"title": String(data.get("title", "")), "file": own_file,
		"key": own_file.get_basename() if own_file != "" else "", "campaign": campaign,
		"campaign_order": _campaign_order(data), "this": true})
	chain.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("campaign_order", 1)) != int(b.get("campaign_order", 1)):
			return int(a.get("campaign_order", 1)) < int(b.get("campaign_order", 1))
		if String(a.get("title", "")) != String(b.get("title", "")):
			return String(a.get("title", "")) < String(b.get("title", ""))
		return String(a.get("key", "")) < String(b.get("key", "")))
	return chain


## Höchste Stelle der ANDEREN Missionen dieser Kampagne (0 = die Kampagne ist noch leer)
func _last_position(campaign: String) -> int:
	var own_file := String(editor.path).get_file()
	var last := 0
	for entry: Dictionary in _mission_list():
		if entry.has("error") or (own_file != "" and String(entry.get("file", "")) == own_file):
			continue
		if String(entry.get("campaign", "")) == campaign:
			last = maxi(last, int(entry.get("campaign_order", 1)))
	return last


## Alle Missionsdateien – kurz zwischengespeichert: Der MISSION-Reiter baut bei jeder Änderung neu, und jedes Mal alle
## Dateien zu lesen und aufzufüllen kostet je Mission etwa eine Millisekunde
func _mission_list() -> Array[Dictionary]:
	var now := Time.get_ticks_msec()
	if _missions_ms < 0 or now - _missions_ms > MISSION_LIST_MS:
		_missions = MissionData.list_missions()
		_missions_ms = now
	return _missions


## Stelle in der Kampagne (1..), auch aus ungespeicherten Daten (dort kann noch Text oder null stehen)
static func _campaign_order(data: Dictionary) -> int:
	var value: Variant = data.get("campaign_order", 1)
	var order := int(value) if value is int or value is float else 1
	return clampi(order, 1, MissionData.CAMPAIGN_ORDER_MAX)


## Farbfelder vor den Einträgen von CAMPAIGN / PLAY AS: die Farbe der Seite (wie im Menü und im Briefing). Eintrag i der
## Liste = Eintrag i von items (Form.option ohne Trennzeilen); campaigns: items sind Kampagnen ("" = keine – ohne Feld).
func _tint_items(o: OptionButton, items: Array, campaigns: bool) -> void:
	for i in mini(o.item_count, items.size()):
		var key := String((items[i] as Array)[0])
		if key == "":
			continue
		var color: Color = PlayerFaction.campaign(key).get("color", PlayerFaction.color(key)) if campaigns \
			else PlayerFaction.color(key)
		o.set_item_icon(i, _swatch(color))


func _swatch(color: Color) -> Texture2D:
	var key := color.to_html(false)
	if _swatches.has(key):
		return _swatches[key]
	var image := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var texture := ImageTexture.create_from_image(image)
	_swatches[key] = texture
	return texture


func _add_cutscene() -> void:
	var scenes: Array = editor.data["cutscenes"]
	var scene := MissionData.new_cutscene(MissionData.new_id(editor.data))
	editor.edit("New cutscene", func() -> void: scenes.append(scene))
	# Das Werkzeug CUTSCENE nimmt gleich diese auf
	editor.brush["cutscene"] = String(scene["id"])
	reveal("cutscene", String(scene["id"]))
	editor.ui.toast("CUTSCENE ADDED – FLY TO A VIEW AND PRESS + SHOT FROM VIEW")


func _cutscene_card(box: VBoxContainer, scenes: Array, index: int) -> void:
	var scene: Dictionary = scenes[index]
	var scene_id := String(scene.get("id", ""))
	var name := String(scene.get("name", ""))
	var card := Form.card(box, Color(0.8, 0.8, 1.0, 0.6))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	card.add_child(top)
	Form.line(top, name, func(v: String) -> void: editor.edit("Cutscene name", func() -> void: scene["name"] = v), "Cutscene name")
	_delete_button(top, func() -> void: editor.edit("Delete cutscene", func() -> void: scenes.remove_at(index)),
		"Delete cutscene '%s' with all its shots" % name)
	# Wer spielt sie ab? Ohne Regel läuft sie im Spiel nie – das soll man hier sehen, nicht erst beim Testen
	var players := _players(scene_id)
	var triggers := trigger_items()
	var trigger_texts: Array = triggers.map(func(item: Array) -> String: return String(item[0]))
	var trigger_tips: Array = triggers.map(func(item: Array) -> String: return String(item[1]))
	var play_when := func(trigger: int) -> void: _play_when(scene_id, trigger)
	if players.is_empty():
		var warn := Label.new()
		warn.text = "NOT PLAYED YET"
		warn.add_theme_color_override("font_color", EditorTheme.COL_ITEM)
		warn.add_theme_font_size_override("font_size", 13)
		card.add_child(warn)
		# Beide Wege nebeneinander: beim Start – oder durch einen Auslöser (Zone, Objekt, Tod, Countdown …)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)
		var at_start := Form.button(row, "PLAY AT MISSION START", func() -> void: play_at_start(scene_id),
			"Adds a rule: WHEN mission starts THEN play this cutscene")
		at_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_menu(row, "PLAY WHEN ▾", trigger_texts, trigger_tips, play_when,
			"Adds a rule: WHEN … THEN play this cutscene – e.g. when an agent enters a zone or an object is destroyed")
	for rule: Dictionary in players:
		var rule_id := String(rule.get("id", ""))
		Form.link(card, "PLAYED BY: %s (%s)" % [String(rule.get("name", rule_id)), _when_text(rule)],
			func() -> void: reveal("rule", rule_id), EditorTheme.COL_CIVILIAN, "Show this rule on the SCRIPT tab")
	if not players.is_empty():
		_menu(card, "+ ALSO PLAY WHEN ▾", trigger_texts, trigger_tips, play_when,
			"Adds another rule that plays this cutscene – WHEN …")
	Form.check(card, "LETTERBOX (cinema bars)", bool(scene.get("letterbox", true)),
		func(on: bool) -> void: editor.edit("Letterbox", func() -> void: scene["letterbox"] = on, false),
		"Black bars at the top and bottom while it plays")
	# Musik der Sequenz: läuft statt der Spielmusik, danach kehrt die vorige zurück. Später gewählt (Dialog) – darum
	# holt der Rückruf die Sequenz frisch (_set_scene_field)
	var music := String(scene.get("music", ""))
	EditorAudioField.build(card, editor, music,
		func(v: String) -> void: _set_scene_field(scene_id, -1, "music", v, "Cutscene music"), "MUSIC", CAPTION_W)
	if music != "":
		_volume_row(card, scene, "music_volume", "Cutscene music volume")
	else:
		_explain(card, "MUSIC: plays instead of the game music while the cutscene runs (optional).")
	var shots: Array = scene["shots"]
	var total := 0.0
	for shot: Dictionary in shots:
		total += float(shot.get("move", 0.0)) + float(shot.get("hold", 0.0))
	Form.note(card, "%d shot%s · %.1f s" % [shots.size(), "" if shots.size() == 1 else "s", total] if not shots.is_empty()
		else "No shots yet – press + SHOT FROM VIEW (or C in the CUTSCENE tool).")
	for s in shots.size():
		_shot_block(card, shots, s, scene_id)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	card.add_child(bar)
	var add := Form.button(bar, "+ SHOT FROM VIEW", func() -> void: editor.add_shot_from_view(scene_id),
		"Record the current editor camera view as the next shot (C in the CUTSCENE tool)")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var preview := Form.button(bar, "▶ PREVIEW", func() -> void: editor.preview_cutscene(scene_id), "Play it here in the editor – ESC stops")
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_register(scene_id, card.get_parent())


## Eine Einstellung direkt in der Karte bearbeiten: Text (zwei Zeilen, bricht um), Flugzeit, Standzeit, Reihenfolge,
## Ton (Sprachzeile/Geräusch ab Beginn der Einstellung)
func _shot_block(card: VBoxContainer, shots: Array, s: int, scene_id: String) -> void:
	var shot: Dictionary = shots[s]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	card.add_child(head)
	var label := Label.new()
	label.text = "SHOT %d" % (s + 1)
	label.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	label.add_theme_font_size_override("font_size", 12)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(label)
	Form.spacer(head)
	_small(head, "VIEW", func() -> void: editor.view_shot(shot), "Move the editor camera to this shot")
	_small(head, "RE-RECORD", func() -> void: editor.set_shot_from_view(shot), "Replace this shot with the current camera view")
	var up := _small(head, "▲", func() -> void: editor.edit("Shot order", func() -> void:
		shots.remove_at(s)
		shots.insert(s - 1, shot)), "Move up")
	up.disabled = s == 0
	var down := _small(head, "▼", func() -> void: editor.edit("Shot order", func() -> void:
		shots.remove_at(s)
		shots.insert(s + 1, shot)), "Move down")
	down.disabled = s >= shots.size() - 1
	_delete_button(head, func() -> void: editor.edit("Delete shot", func() -> void: shots.remove_at(s)),
		"Delete shot %d" % (s + 1))
	var set_caption := func(v: String) -> void: editor.edit("Shot caption", func() -> void: shot["text"] = v)
	var caption := Form.text_area(card, String(shot.get("text", "")), set_caption, 52.0)
	caption.placeholder_text = "Caption at the bottom of the screen (optional)"
	var times := HBoxContainer.new()
	times.add_theme_constant_override("separation", 4)
	card.add_child(times)
	_caption_label(times, "MOVE")
	var move := Form.spin(times, float(shot.get("move", 1.5)), 0.0, 30.0, 0.1,
		func(v: float) -> void: editor.edit("Shot move", func() -> void: shot["move"] = v, false), " s")
	move.tooltip_text = "Seconds the camera flies from the previous view"
	_caption_label(times, "HOLD")
	var hold := Form.spin(times, float(shot.get("hold", 2.0)), 0.0, 60.0, 0.1,
		func(v: float) -> void: editor.edit("Shot hold", func() -> void: shot["hold"] = v, false), " s")
	hold.tooltip_text = "Seconds it stays on this view"
	# Ton der Einstellung: Sprachzeile oder Geräusch, startet mit ihr. WAIT FOR AUDIO hält die Einstellung, bis es
	# verklungen ist – sonst schnitte die nächste Einstellung den Satz mitten im Wort ab.
	var audio := String(shot.get("audio", ""))
	EditorAudioField.build(card, editor, audio,
		func(v: String) -> void: _set_scene_field(scene_id, s, "audio", v, "Shot audio"), "AUDIO", CAPTION_W)
	if audio == "":
		return
	var row := _volume_row(card, shot, "audio_volume", "Shot audio volume")
	Form.check(row, "WAIT FOR AUDIO", bool(shot.get("audio_wait", false)),
		func(on: bool) -> void: editor.edit("Shot audio wait", func() -> void: shot["audio_wait"] = on, false),
		"The shot holds at least until the audio has finished – a voice line is never cut off")


## Feld einer Zwischensequenz (index -1) oder ihrer Einstellung index setzen – SPÄTER gewählt (Audiodialog, Import),
## darum frisch aus editor.data geholt
func _set_scene_field(scene_id: String, index: int, field: String, value: Variant, label: String) -> void:
	var scene := MissionData.find(editor.data, "cutscenes", scene_id)
	var target := scene
	if not scene.is_empty() and index >= 0:
		var shots: Array = scene.get("shots", []) if scene.get("shots", []) is Array else []
		target = shots[index] if index < shots.size() and shots[index] is Dictionary else {}
	if target.is_empty():
		editor.ui.toast("THAT CUTSCENE IS GONE – NOTHING CHANGED", EditorTheme.COL_NEUTRAL)
		return
	editor.edit(label, func() -> void: target[field] = value)


## PLAY WHEN ▾ auf der Karte einer Zwischensequenz: Regel WHEN <Auslöser> THEN diese Sequenz. MISSION STARTS geht
## über play_at_start – das legt nie ein zweites Intro an.
func _play_when(scene_id: String, trigger: int) -> void:
	if trigger == TRIG_START:
		play_at_start(scene_id)
		return
	var action := MissionData.new_action(MissionData.ACT_CUTSCENE)
	action["cutscene"] = scene_id
	var scene := MissionData.find(editor.data, "cutscenes", scene_id)
	add_trigger_rule(trigger, action, "PLAY " + String(scene.get("name", scene_id)).to_upper())
