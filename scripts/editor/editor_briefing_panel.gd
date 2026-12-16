extends RefCounted
## editor_briefing_panel.gd – Reiter BRIEFING des Missionseditors (Nutzerwunsch 2026-10-05: „Bevor eine Mission
## startet, ist ein Briefing nötig … Der Missionsautor kann im Editor viel mehr Material festlegen, um dem Spieler mehr
## Informationen zu geben. Ansonsten nimmt das Briefing, was die Mission schon vorgibt.“).
##
## Von oben nach unten: ▶ PREVIEW BRIEFING (der echte Briefing-Bildschirm als Überlagerung, mission_editor.
## preview_briefing), Kopf (Deckname, Absender, Ort, Stadt auf der Weltkugel, Zeit, Bedrohung), Haupttext mit Sprecher und Musik, was der
## Spieler sieht (SHOW), die AUTO SUMMARY (genau das, was das Spiel aus der Mission ableitet – BriefingData.summary,
## dieselbe Stelle wie der Bildschirm), INTEL-Seiten, Dossiers, Lagekarte mit Markern und die Waffenkammer
## (Nutzerwunsch: „Kann ich auch die Waffen wählen, die ich für jeden Agenten will?“ – hier legt der Autor fest, was
## angeboten wird; im Briefing übernimmt der Spieler die Vorgaben der Mission oder stellt sich seine eigenen zusammen),
## zuletzt LOHN UND STRAFEN (Nutzerwünsche „Geld … damit kauft man Waffen“ und „Strafgeld … vom Lohn abgezogen“: was der
## Sieg zahlt, welche Waffen der erste Sieg schenkt, was Schaden an Zivilisten und ihrem Eigentum je Fall kostet).
##
## Leere Felder heißen AUTOMATISCH: Die Platzhalter zeigen, was das Spiel stattdessen einsetzt („AUTO – DOWNTOWN“,
## „AUTO (MEDIUM)“), damit der Autor nie raten muss, was der Spieler zu sehen bekommt.
##
## Wie die anderen Reiter: Jede Änderung läuft über editor.edit(bezeichnung, änderung) – ein Rückgängig-Schritt, danach
## wird der Reiter neu gebaut. Jede Änderung holt ihr Ziel FRISCH aus editor.data (_entry, nach Kennung): Rückrufe aus
## Dialogen, Importen, der Foto-Aufnahme und Klicks in die Stadt kommen später – nach einem Rückgängig gehören die
## Dictionaries des letzten Aufbaus nicht mehr zur Mission.
##
## Springen (reveal): Prüfung, USED IN SCRIPT und die Knöpfe im Inspektor („+ DOSSIER“, „+ MAP MARKER“) zeigen die
## Karte mit dieser Kennung – Reiter öffnen, hinscrollen, kurz aufblitzen (wie editor_script_panel.gd).

const MissionData = preload("res://scripts/mission/mission_data.gd")
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Inspector = preload("res://scripts/editor/editor_inspector.gd")
const EditorAudioField = preload("res://scripts/editor/editor_audio_field.gd")
const EditorImageField = preload("res://scripts/editor/editor_image_field.gd")
## Preise der Waffenkammer (Wert einer Belohnungswaffe im Tooltip, Gruppen nach Spielphase) – reine Daten
const Shop = preload("res://scripts/data/shop.gd")
## Seite des Spielers: Absender ohne Eintrag und PLAY AS in der Zusammenfassung – reine Daten
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## Städte der Weltkugel (Ladebildschirm): Auswahl GLOBE im Kopf – reine Daten
const WorldCities = preload("res://scripts/data/world_cities.gd")

## Beschriftungsspalte der Karten: „NARRATION“, „LOCATION“ passen gerade hinein
const CAPTION_W := 76.0
## Lautstärke in dB wie bei Zwischensequenzen (editor_script_panel.VOLUME_MIN/MAX)
const VOLUME_MIN := -40.0
const VOLUME_MAX := 12.0
## Was ein Dossier oder Kartenmarker zeigen kann – Markerarten für mission_editor.start_script_pick
const THING_KINDS := ["unit", "object", "prop", "zone", "item"]
const PICK_PROMPT := "CLICK THE PERSON, OBJECT, ZONE, WEAPON OR ITEM IN THE CITY – ESC CANCELS"
const PICK_NONE := "NOTHING TO PICK YET – PLACE PEOPLE, OBJECTS, ZONES, WEAPONS OR ITEMS FIRST"
const GONE := "THAT CARD IS GONE – NOTHING CHANGED"
## Farbe je Stufe des Bedrohungsbalkens (0 = MINIMAL … 4 = EXTREME)
const THREAT_COLORS := [EditorTheme.COL_DIM, EditorTheme.COL_CIVILIAN, EditorTheme.COL_NEUTRAL, EditorTheme.COL_ITEM,
	EditorTheme.COL_HOSTILE]
## Kartenmarker: Wert (MissionData.MARKER_COLORS) -> Anzeige und Farbe im Editor
const MARKER_LOOK := {"red": ["RED", EditorTheme.COL_HOSTILE], "cyan": ["CYAN", EditorTheme.COL_CYAN],
	"yellow": ["YELLOW", EditorTheme.COL_NEUTRAL], "green": ["GREEN", EditorTheme.COL_CIVILIAN],
	"white": ["WHITE", Color(0.92, 0.94, 1.0)]}
## SHOW: Schalter (MissionData.BRIEF_SHOW_KEYS) -> [Text, Erklärung]
const SHOW_ITEMS := {
	"objectives": ["OBJECTIVES", "The numbered objective list on the OVERVIEW page"],
	"defeat": ["DEFEAT", "What loses the mission (in red) and the time limit"],
	"enemies": ["ENEMY ESTIMATE", "How many hostiles, and the known ones as red dots on the map"],
	"squad": ["SQUAD", "The four agents and their weapons (the EQUIP page when players may choose weapons)"],
	"map": ["TACTICAL MAP", "The map on the right: streets, squad, targets, zones and your markers"],
	"targets": ["TARGET FILES", "The TARGETS page: your dossiers and the AUTO files on objective targets"],
}
## Kurzsprung oben im Reiter: [Kartenschlüssel, Text]
const JUMPS := [["header", "HEADER"], ["text", "TEXT"], ["summary", "SUMMARY"], ["pages", "INTEL"],
	["dossiers", "TARGETS"], ["map", "MAP"], ["armoury", "ARMOURY"], ["reward", "REWARD"]]
## Strafarten (MissionData.PENALTY_KINDS) -> [Beschriftung, Erklärung unter der Zeile]. Was zählt, entscheidet
## mission_penalties.gd – nur, was der Trupp anrichtet (Agenten, ihr Gefolge, ihre Sprengungen und Feuer).
const PENALTY_ROWS := {
	"civilian_killed": ["KILLED", "Each civilian, scientist or hostess the squad kills – also by followers, blasts and fire."],
	"civilian_hurt": ["HURT", "Each civilian the squad wounds – once per person every 5 s; a later kill counts as killed only."],
	"building": ["BUILDING", "Each city building that loses a floor or a facade or collapses – faction HQs cost nothing."],
	"property": ["PROPERTY", "Civilian cars, street furniture and objects – NOT the objects your script names as targets."],
}
## Schritt der Zahlenfelder: Lohn in Hunderten, Strafen in Zehnern, Wiederholungsanteil in 5 %
const PAYMENT_STEP := 100.0
const PENALTY_STEP := 10.0
const REPLAY_STEP := 5.0

var editor   # mission_editor.gd
## Schlüssel der Karte, zu der der nächste Aufbau springt (Kennung einer Seite/eines Dossiers/Markers oder ein
## Abschnitt: "header", "text", "show", "summary", "pages", "dossiers", "map", "markers", "armoury", "reward")
var focus_id := ""
var _cards := {}       # Schlüssel -> Control der Karte im zuletzt gebauten Reiter
var _compact := {}     # Rahmen der kleinen Knöpfe (einmal gebaut, von allen geteilt)
var _swatches := {}    # Markerfarbe -> kleines Farbfeld für die Auswahlliste
## Häkchenliste der Belohnungswaffen aufgeklappt? Nur Editorzustand (nie in die Mission) – überlebt den Neuaufbau nach
## jedem Häkchen, damit die Liste beim Ankreuzen nicht zuklappt
var _reward_list_open := false


func _init(mission_editor) -> void:
	editor = mission_editor


# ==============================================================================
#  ÖFFENTLICH: Inspektor, Prüfung, USED IN SCRIPT
# ==============================================================================

## Neues Dossier über dieses Ding (thing_id "" = freie Akte ohne Ding), Reiter zeigen, Karte aufblitzen. Hat das Ding
## schon eins, wird das gezeigt – zwei Akten über dieselbe Person verwirren nur.
func add_dossier(thing_id: String) -> void:
	var brief := _brief()
	if thing_id != "":
		for entry: Variant in brief["dossiers"]:
			if entry is Dictionary and String((entry as Dictionary).get("thing", "")) == thing_id:
				reveal(String((entry as Dictionary).get("id", "")))
				editor.ui.toast("%s ALREADY HAS A DOSSIER" % _thing_title(thing_id), EditorTheme.COL_NEUTRAL)
				return
	var dossier := MissionData.new_dossier(MissionData.new_id(editor.data), thing_id)
	var dossiers: Array = brief["dossiers"]
	editor.edit("New dossier", func() -> void: dossiers.append(dossier))
	reveal(String(dossier["id"]))
	editor.ui.toast("DOSSIER ADDED – %s · WRITE WHAT PLAYERS SHOULD KNOW" % (_thing_title(thing_id) if thing_id != ""
		else "FREE FILE"))


## Neuer Marker auf der Lagekarte: an einem Ding (thing_id – er wandert mit, wenn es verschoben wird) oder, mit
## thing_id "", an der Stelle pos. Ein Ding, das schon einen Marker hat, bekommt keinen zweiten.
func add_marker(thing_id: String, pos := Vector3.ZERO) -> void:
	var brief := _brief()
	var label := ""
	if thing_id != "":
		for entry: Variant in brief["markers"]:
			if entry is Dictionary and String((entry as Dictionary).get("thing", "")) == thing_id:
				reveal(String((entry as Dictionary).get("id", "")))
				editor.ui.toast("%s IS ALREADY MARKED ON THE MAP" % _thing_title(thing_id), EditorTheme.COL_NEUTRAL)
				return
		var thing := MissionData.find_thing(editor.data, thing_id)
		# Lage des Dings als Ausweichpunkt: Wird der Marker später auf A FIXED POINT gestellt, beginnt er dort
		if thing.has("pos"):
			pos = MissionData.v3(thing["pos"])
		label = String(thing.get("name", thing_id)) if MissionData.thing_kind(editor.data, thing_id) == "zone" else thing_id
	var marker := MissionData.new_marker(MissionData.new_id(editor.data), thing_id, pos)
	marker["label"] = label
	var markers: Array = brief["markers"]
	editor.edit("New map marker", func() -> void: markers.append(marker))
	reveal(String(marker["id"]))
	editor.ui.toast("MAP MARKER ADDED – %s" % (_thing_title(thing_id) if thing_id != "" else "AT THE VIEW CENTRE"))


## Karte mit dieser Kennung (Seite, Dossier, Marker) bzw. diesen Abschnitt zeigen: Reiter öffnen, hinscrollen,
## aufblitzen. "" = der Kopf des Briefings.
func reveal(id: String) -> void:
	var key := id if id != "" else "header"
	focus_id = key
	editor.ui.show_briefing(true)
	if focus_id != key:
		return   # der Reiter wurde eben neu gebaut und ist beim Aufbau schon hingesprungen
	var card: Variant = _cards.get(key)
	if _alive(card):
		focus_id = ""
		_reveal_card(card)


## Eintrag der Missionsprüfung (kind "brief") zeigen. Einträge ohne Kennung gehören dem Briefing selbst – welche Karte,
## sagt der Text (Lohn, Waffenkammer oder Haupttext mit Sprecher/Musik).
func reveal_entry(entry: Dictionary) -> void:
	var id := String(entry.get("id", ""))
	if id != "":
		reveal(id)
		return
	var text := String(entry.get("text", "")).to_lower()
	if text.begins_with("reward"):
		reveal("reward")
		return
	reveal("armoury" if text.contains("armoury") else "text")


# ==============================================================================
#  AUFBAU
# ==============================================================================

func build(box: VBoxContainer) -> void:
	# Ein Textfeld im Reiter, das noch den Fokus hat (die Knöpfe nehmen selbst keinen), übernimmt sonst erst beim
	# Entfernen in Inspector.clear – sein edit() baute dann mitten im remove_child neu (Parent busy, verwaiste Karten).
	# Darum vorher abgeben: Es übernimmt jetzt und baut normal neu; das Sprungziel überlebt diesen Zwischenaufbau.
	var focus: Control = null
	if box.is_inside_tree():
		focus = box.get_viewport().gui_get_focus_owner()
	if focus != null and box.is_ancestor_of(focus):
		var jump := focus_id
		focus.release_focus()
		focus_id = jump
	Inspector.clear(box)
	_cards.clear()
	var data: Dictionary = editor.data
	var brief := _brief()
	var info := BriefingData.summary(data)
	_check_box(box)
	_preview_block(box)
	_header_card(box, brief, info)
	_text_card(box, data, brief)
	_show_card(box, brief)
	_summary_card(box, brief, info)
	var things := _thing_items()
	_pages_section(box, brief)
	_dossier_section(box, brief, info, things)
	_map_section(box, brief, info, things)
	_armoury_card(box, brief, info)
	_reward_card(box, info)
	# Ein Sprungziel, das es (nicht mehr) gibt, verfällt – sonst spränge ein viel späterer Aufbau unvermittelt hin
	focus_id = ""


## Probleme des Briefings (aus der Missionsprüfung) oben im Reiter – nur, wenn es welche gibt. Klick springt hin.
func _check_box(box: VBoxContainer) -> void:
	var errors: Array[Dictionary] = []
	var hints: Array[Dictionary] = []
	for entry: Dictionary in MissionData.validate_entries(editor.data):
		if String(entry.get("kind", "")) != "brief":
			continue
		if String(entry.get("level", "")) == "error":
			errors.append(entry)
		else:
			hints.append(entry)
	if errors.is_empty() and hints.is_empty():
		return
	var card := Form.card(box, EditorTheme.COL_NEUTRAL if not errors.is_empty() else EditorTheme.COL_PANEL_EDGE)
	var head: Label
	if errors.is_empty():
		head = Form.note(card, "BRIEFING CHECK: only hints – the briefing works", EditorTheme.COL_DIM.lightened(0.2))
	else:
		head = Form.note(card, "BRIEFING CHECK: %d problem%s – click one to go there" % [errors.size(),
			"" if errors.size() == 1 else "s"], EditorTheme.COL_NEUTRAL)
	head.add_theme_font_size_override("font_size", 13)
	for entry: Dictionary in errors:
		Form.link(card, "⚠ " + String(entry["text"]), func() -> void: reveal_entry(entry), EditorTheme.COL_NEUTRAL,
			"Click to show it")
	for entry: Dictionary in hints:
		Form.link(card, "· " + String(entry["text"]), func() -> void: reveal_entry(entry), EditorTheme.COL_DIM,
			"Only a hint – the briefing works anyway. Click to show it.")


## ▶ PREVIEW BRIEFING (groß, grün wie SAVE & PLAY) und die Kurzsprünge zu den Abschnitten
func _preview_block(box: VBoxContainer) -> void:
	var b := Form.button(box, "▶  PREVIEW BRIEFING", _preview,
		"Show the briefing exactly as players will see it.\nPLAY TEST starts the mission like F5 – with the weapons " +
		"you chose there. CLOSE (ESC) comes back here.")
	b.custom_minimum_size = Vector2(0.0, 42.0)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
	b.add_theme_color_override("font_hover_color", EditorTheme.COL_CIVILIAN.lightened(0.4))
	b.add_theme_stylebox_override("normal", EditorTheme.box(EditorTheme.COL_BUTTON, EditorTheme.COL_CIVILIAN.darkened(0.35), 6, 1, 8.0))
	b.add_theme_stylebox_override("hover", EditorTheme.box(EditorTheme.COL_BUTTON_HOVER, EditorTheme.COL_CIVILIAN, 6, 1, 8.0))
	Form.hint(box, "Players read this before the mission starts. Everything you leave empty is filled in from the " +
		"mission itself – the grey text in each field says what. F5 still tests without the briefing.")
	var jumps := HFlowContainer.new()
	jumps.add_theme_constant_override("h_separation", 4)
	jumps.add_theme_constant_override("v_separation", 4)
	box.add_child(jumps)
	for jump: Array in JUMPS:
		var key := String(jump[0])
		_small(jumps, String(jump[1]), func() -> void: _jump(key), "Scroll to %s" % String(jump[1]))


func _preview() -> void:
	# Ein Textfeld, das noch den Fokus hat, übernimmt erst beim Verlassen – vorher abgeben, sonst zeigte die Vorschau
	# den alten Text (die Knöpfe nehmen selbst keinen Fokus)
	var focus := editor.ui.root.get_viewport().gui_get_focus_owner() as Control
	if focus != null:
		focus.release_focus()
	if editor.has_method("preview_briefing"):
		editor.preview_briefing()
	else:
		editor.ui.toast("PREVIEW IS NOT AVAILABLE IN THIS BUILD", EditorTheme.COL_NEUTRAL)


## KOPF: Deckname, Absender, Ort, Zeit, Bedrohung (mit Balken wie im Briefing)
func _header_card(box: VBoxContainer, brief: Dictionary, info: Dictionary) -> void:
	var card := _card(box, "header", EditorTheme.COL_CYAN.darkened(0.25))
	_title(card, "HEADER", "The top line of the briefing screen – leave a field empty to use the grey suggestion")
	_line_row(card, "CODENAME", "codename", String(brief.get("codename", "")), "e.g. OPERATION NIGHT OWL",
		"A code name above the mission title (optional)")
	# Absender ohne Eintrag: der der Seite, die der Spieler spielt (MISSION-Reiter PLAY AS bzw. die Kampagne) – derselbe
	# Text, den BriefingData.summary dem Bildschirm gibt
	var faction := String(info.get("faction", MissionData.player_faction_of(editor.data)))
	var sender := PlayerFaction.sender(faction)
	_line_row(card, "FROM", "sender", String(brief.get("sender", "")), sender,
		"Who sends the orders – empty = %s (the sender of %s, PLAY AS on the MISSION tab)" % [sender,
			PlayerFaction.display(faction)])
	var place := String(info.get("location", ""))
	_line_row(card, "LOCATION", "location", String(brief.get("location", "")),
		"AUTO – " + (place if place != "" else "district of the first target"),
		"Where it happens – empty = the CITY ON GLOBE and the district of the first objective target")
	_globe_row(card)
	_line_row(card, "TIME", "time", String(brief.get("time", "")), "e.g. 02:40 LOCAL", "Time of day (optional, free text)")
	var threat: Dictionary = info.get("threat", {})
	var auto_level := int(threat.get("auto_level", 0))
	var auto_word := String(threat.get("auto_word", BriefingData.threat_word(auto_level)))
	var reason := String(threat.get("reason", ""))
	var items: Array = [[MissionData.THREAT_AUTO, "AUTO (%s)" % auto_word, "Worked out from the hostiles: " + reason]]
	for i in range(1, MissionData.THREATS.size()):
		items.append([MissionData.THREATS[i], BriefingData.threat_word(i)])
	var row := _row(card, "THREAT", "How dangerous the mission looks on the briefing's threat bar")
	var current := String(brief.get("threat", MissionData.THREAT_AUTO))
	Form.option(row, items, current, func(v: Variant) -> void:
		_set_entry("", "", "threat", String(v), "Briefing threat"))
	_threat_bar(row, int(threat.get("level", auto_level)))
	if current == MissionData.THREAT_AUTO:
		_explain(card, "AUTO counts the hostiles: %s." % reason)
	else:
		_explain(card, "Set by you – AUTO would say %s (%s)." % [auto_word, reason])


## CITY ON GLOBE (Feld "world_city" der Mission, nicht brief – die Ladekugel liest es auch ohne Briefing): AUTO zeigt
## die Stadt, die der Titel ergibt (dieselbe Wahl wie Briefing und Kugel, WorldCities.auto_city), darunter alle Städte
## nach Kontinent. Beschriftung nur "GLOBE": "CITY ON GLOBE" passt nicht in die 76-px-Spalte dieses Reiters.
func _globe_row(card: VBoxContainer) -> void:
	var auto_name := String(WorldCities.auto_city(editor.data).get("name", ""))
	var items: Array = [[WorldCities.AUTO, "AUTO – %s" % auto_name,
		"Picked from the mission title – renaming the mission may pick another city"]]
	var region := ""
	for city: Dictionary in WorldCities.CITIES:
		if String(city["region"]) != region:
			region = String(city["region"])
			items.append([Form.SEP, region])
		items.append([String(city["key"]), String(city["name"])])
	var row := _row(card, "GLOBE", "CITY ON GLOBE – the loading screen's globe zooms into this city before the " +
		"drone hands over. An empty LOCATION starts with it.")
	var current := WorldCities.sanitize(editor.data.get("world_city", WorldCities.AUTO))
	Form.option(row, items, current, func(v: Variant) -> void:
		if String(v) == WorldCities.sanitize(editor.data.get("world_city", WorldCities.AUTO)):
			return
		editor.edit("Globe city", func() -> void: editor.data["world_city"] = String(v)))
	var chosen := WorldCities.for_mission(editor.data)
	_explain(card, "CITY ON GLOBE: %s%s – the loading globe zooms into it, then the drone takes over." % [
		String(chosen.get("name", "")), " (AUTO, from the title)" if bool(chosen.get("auto", true)) else ""])


## Die vier Felder des Bedrohungsbalkens: so viele leuchten, wie die Stufe sagt, in der Farbe der Stufe
func _threat_bar(row: Control, level: int) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 2)
	bar.tooltip_text = BriefingData.threat_word(level)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(bar)
	var lit: Color = THREAT_COLORS[clampi(level, 0, THREAT_COLORS.size() - 1)]
	for i in 4:
		var cell := ColorRect.new()
		cell.custom_minimum_size = Vector2(9.0, 16.0)
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.color = lit if i < level else Color(0.16, 0.15, 0.3)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(cell)


## HAUPTTEXT (dasselbe Feld "briefing" wie im MISSION-Reiter), Sprecher und Musik
func _text_card(box: VBoxContainer, data: Dictionary, brief: Dictionary) -> void:
	var card := _card(box, "text", EditorTheme.COL_CYAN.darkened(0.25))
	_title(card, "MAIN TEXT", "The story on the OVERVIEW page – typed out letter by letter. The MISSION tab edits the same text.")
	var text := Form.text_area(card, String(data.get("briefing", "")), func(v: String) -> void:
		editor.edit("Briefing", func() -> void: editor.data["briefing"] = v), 150.0)
	text.placeholder_text = "Who, where, why – what the agents must know. Empty = players only see the automatic summary."
	var voice := String(brief.get("voice", ""))
	EditorAudioField.build(card, editor, voice, func(v: String) -> void:
		_set_entry("", "", "voice", v, "Briefing narration"), "NARRATION", CAPTION_W)
	if voice != "":
		_volume_row(card, "", "", "voice_volume", float(brief.get("voice_volume", 0.0)), "Narration volume")
	else:
		_explain(card, "NARRATION: a voice reading the main text – plays once when the briefing opens (optional).")
	var music := String(brief.get("music", ""))
	EditorAudioField.build(card, editor, music, func(v: String) -> void:
		_set_entry("", "", "music", v, "Briefing music"), "MUSIC", CAPTION_W)
	if music != "":
		_volume_row(card, "", "", "music_volume", float(brief.get("music_volume", 0.0)), "Briefing music volume")
	else:
		_explain(card, "MUSIC: plays while the briefing is open (optional).")


## SHOW: was der Spieler sieht – sechs Schalter in zwei Spalten
func _show_card(box: VBoxContainer, brief: Dictionary) -> void:
	var card := _card(box, "show", EditorTheme.COL_PANEL_EDGE)
	_title(card, "SHOW TO THE PLAYER", "Untick what players should NOT be told – e.g. no enemy estimate for a mission into the unknown")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	card.add_child(grid)
	var show: Dictionary = brief.get("show", {})
	for key: String in MissionData.BRIEF_SHOW_KEYS:
		var item: Array = SHOW_ITEMS.get(key, [key.to_upper(), ""])
		var c := Form.check(grid, String(item[0]), bool(show.get(key, true)), func(on: bool) -> void:
			_set_entry("show", "", key, on, "Briefing: show " + String(item[0]).to_lower(), true), String(item[1]))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_font_size_override("font_size", 12)


## AUTO SUMMARY: was das Spiel aus der Mission ableitet – nur lesen, geändert wird es dort, wo es herkommt
func _summary_card(box: VBoxContainer, brief: Dictionary, info: Dictionary) -> void:
	var card := _card(box, "summary", EditorTheme.COL_CIVILIAN.darkened(0.4))
	_title(card, "AUTO SUMMARY – WHAT PLAYERS READ", "Worked out from the mission, exactly as the briefing shows it. " +
		"Change it where it comes from: objectives and defeat on the SCRIPT tab, people with the ENEMY and PERSON tools.")
	var show: Dictionary = info.get("show", {})
	var threat: Dictionary = info.get("threat", {})
	var level := int(threat.get("level", 0))
	_fact(card, "THREAT", "%s – %s" % [String(threat.get("word", "")), String(threat.get("reason", ""))],
		THREAT_COLORS[clampi(level, 0, THREAT_COLORS.size() - 1)])
	var place := String(info.get("location", ""))
	_fact(card, "LOCATION", place + ("  (AUTO)" if String(brief.get("location", "")).strip_edges() == "" else "") +
		"  ·  " + String(info.get("map_type", "")))
	# Seite und Kampagne (MISSION-Reiter) – der Kopf des Briefings zeigt sie in der Farbe der Seite
	var side := String(info.get("faction_full", ""))
	var campaign_title := String(info.get("campaign_title", ""))
	if campaign_title != "":
		side += "  ·  %s CAMPAIGN #%d" % [campaign_title, int(info.get("campaign_order", 1))]
	var side_color: Color = info.get("faction_color", EditorTheme.COL_AGENT)
	_fact(card, "PLAY AS", side, side_color)
	# Lohn (Karte REWARD & PENALTIES unten)
	var pay: Dictionary = info.get("reward", {})
	if not pay.is_empty():
		_fact(card, "PAYMENT", "%d CR%s  ·  replays %d CR" % [int(pay.get("credits", 0)),
			"  (AUTO)" if bool(pay.get("auto", false)) else "", int(pay.get("replay_credits", 0))], EditorTheme.COL_NEUTRAL)
	# Ziele
	var goals: Array = info.get("objectives", [])
	_sub(card, "OBJECTIVES", bool(show.get("objectives", true)))
	if goals.is_empty():
		Form.note(card, "None yet – players are not told what to do.", EditorTheme.COL_NEUTRAL)
		Form.link(card, "→ ADD OBJECTIVES ON THE SCRIPT TAB", func() -> void: editor.ui.show_script(true))
	for goal: Dictionary in goals:
		Form.note(card, "%d.  %s" % [int(goal.get("num", 0)), String(goal.get("text", ""))], EditorTheme.COL_TEXT)
	# Niederlagen und Zeitlimit
	var defeat: Array = info.get("defeat", [])
	_sub(card, "DEFEAT", bool(show.get("defeat", true)))
	if defeat.is_empty():
		Form.note(card, "No defeat conditions.", EditorTheme.COL_DIM)
	for line: Variant in defeat:
		Form.note(card, "✕  " + String(line), EditorTheme.COL_HOSTILE.lightened(0.2))
	var limit := float(info.get("time_limit", -1.0))
	if limit >= 0.0:
		Form.note(card, "TIME LIMIT  " + BriefingData.clock(limit), EditorTheme.COL_NEUTRAL)
	# Feindlage
	var foes: Dictionary = info.get("enemies", {})
	_sub(card, "ENEMIES", bool(show.get("enemies", true)))
	var parts := PackedStringArray()
	parts.append("%d at the start" % int(foes.get("start", 0)))
	if int(foes.get("reinforcements", 0)) > 0:
		parts.append(Inspector.plural(int(foes["reinforcements"]), "reinforcement"))
	if int(foes.get("spiders", 0)) > 0:
		parts.append(Inspector.plural(int(foes["spiders"]), "militia spider"))
	parts.append("police on patrol" if bool(foes.get("police", true)) else "no police")
	Form.note(card, " · ".join(parts), EditorTheme.COL_TEXT)
	var roles: Dictionary = foes.get("by_role", {})
	if not roles.is_empty():
		var role_parts := PackedStringArray()
		for role: Variant in roles:
			role_parts.append("%s %d" % [String(role), int(roles[role])])
		Form.note(card, " · ".join(role_parts), EditorTheme.COL_DIM.lightened(0.2))
	# INTEL und Akten
	var dossiers: Array = info.get("dossiers", [])
	var auto := 0
	for d: Variant in dossiers:
		if d is Dictionary and bool((d as Dictionary).get("auto", false)):
			auto += 1
	var pages: Array = info.get("pages", [])
	_fact(card, "FILES", "%s · %s (%d AUTO)" % [Inspector.plural(pages.size(), "intel page"),
		Inspector.plural(dossiers.size(), "target file"), auto])


# ==============================================================================
#  INTEL-SEITEN
# ==============================================================================

func _pages_section(box: VBoxContainer, brief: Dictionary) -> void:
	Form.separator(box)
	_register("pages", Form.heading(box, "INTEL PAGES"))
	Form.note(box, "Extra pages on the INTEL tab: a surveillance photo, an intercepted message, a voice recording. " +
		"Empty pages stay hidden.")
	var pages: Array = brief["pages"]
	for i in pages.size():
		if pages[i] is Dictionary:
			_page_card(box, pages, i)
	var add := Form.button(box, "+ INTEL PAGE", _add_page, "A new page for the INTEL tab – title, text, picture, sound")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _page_card(box: VBoxContainer, pages: Array, index: int) -> void:
	var page: Dictionary = pages[index]
	var id := String(page.get("id", ""))
	var card := Form.card(box, EditorTheme.COL_CITY.darkened(0.3))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	card.add_child(top)
	_caption(top, "PAGE %d" % (index + 1), EditorTheme.COL_CYAN)
	Form.line(top, String(page.get("title", "")), func(v: String) -> void:
		_set_entry("pages", id, "title", v, "Intel page title"), "Page title, e.g. INTERCEPT")
	_order_buttons(top, "pages", id, index, pages.size(), "intel page")
	var text := Form.text_area(card, String(page.get("text", "")), func(v: String) -> void:
		_set_entry("pages", id, "text", v, "Intel page text"), 80.0)
	text.placeholder_text = "What the page says – a report, a transcript, a rumour …"
	EditorImageField.build(card, editor, String(page.get("image", "")), func(v: String) -> void:
		_set_entry("pages", id, "image", v, "Intel page picture"), "IMAGE", CAPTION_W, _stem() + "_intel_%d" % (index + 1))
	var audio := String(page.get("audio", ""))
	EditorAudioField.build(card, editor, audio, func(v: String) -> void:
		_set_entry("pages", id, "audio", v, "Intel page audio"), "AUDIO", CAPTION_W)
	if audio != "":
		_volume_row(card, "pages", id, "audio_volume", float(page.get("audio_volume", 0.0)), "Intel page volume")
	var empty := true
	for key: String in ["text", "image", "audio"]:
		if String(page.get(key, "")).strip_edges() != "":
			empty = false
	var title := String(page.get("title", "")).strip_edges()
	if empty and (title == "" or title == MissionData.BRIEF_PAGE_TITLE):
		_explain(card, "Empty – players don't see this page until it has a text, a picture or a sound.")
	_register(id, card.get_parent())


func _add_page() -> void:
	var page := MissionData.new_brief_page(MissionData.new_id(editor.data))
	var pages: Array = _brief()["pages"]
	editor.edit("New intel page", func() -> void: pages.append(page))
	reveal(String(page["id"]))
	editor.ui.toast("INTEL PAGE ADDED – GIVE IT A TEXT, A PICTURE OR A SOUND")


# ==============================================================================
#  DOSSIERS
# ==============================================================================

func _dossier_section(box: VBoxContainer, brief: Dictionary, info: Dictionary, things: Array) -> void:
	Form.separator(box)
	_register("dossiers", Form.heading(box, "TARGET DOSSIERS"))
	Form.note(box, "Files on people, objects, zones or weapons – your text and a photo, the game adds the facts. " +
		"Objective targets get an AUTO file anyway; write a dossier to say more.")
	if not bool((brief.get("show", {}) as Dictionary).get("targets", true)):
		Form.note(box, "TARGET FILES are switched off under SHOW – players won't see these.", EditorTheme.COL_NEUTRAL)
	var dossiers: Array = brief["dossiers"]
	var nums := {}   # Kennung des Dossiers -> erstes Ziel, das sein Ding nennt (aus der Zusammenfassung)
	for d: Variant in info.get("dossiers", []):
		if d is Dictionary:
			nums[String((d as Dictionary).get("id", ""))] = int((d as Dictionary).get("num", 0))
	for i in dossiers.size():
		if dossiers[i] is Dictionary:
			_dossier_card(box, dossiers, i, things, int(nums.get(String((dossiers[i] as Dictionary).get("id", "")), 0)))
	# Was das Spiel ohne eigene Akte zeigt: Ziele ohne Dossier – ein Klick legt eins an
	var autos: Array = []
	for d: Variant in info.get("dossiers", []):
		if d is Dictionary and bool((d as Dictionary).get("auto", false)):
			autos.append(d)
	if not autos.is_empty():
		_caption(box, "AUTO FILES (the game writes these – click to write your own)", EditorTheme.COL_DIM.lightened(0.25))
		for d: Dictionary in autos:
			var thing := String(d.get("thing", ""))
			Form.link(box, "+  %s – OBJECTIVE #%d" % [String(d.get("title", thing)), int(d.get("num", 0))],
				func() -> void: add_dossier(thing), EditorTheme.COL_DIM.lightened(0.3),
				"Write your own dossier on it – text and photo – instead of the automatic file")
	_menu(box, "+ DOSSIER ▾", _dossier_menu, "Add a target file – on the selection, a thing you click in the city, " +
		"an objective target or a free file")


func _dossier_card(box: VBoxContainer, dossiers: Array, index: int, things: Array, num: int) -> void:
	var dossier: Dictionary = dossiers[index]
	var id := String(dossier.get("id", ""))
	var thing := String(dossier.get("thing", ""))
	var card := Form.card(box, EditorTheme.COL_HOSTILE.darkened(0.45))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	card.add_child(top)
	_caption(top, "DOSSIER", EditorTheme.COL_HOSTILE.lightened(0.2))
	var auto_title := _thing_title(thing) if thing != "" else "DOSSIER"
	Form.line(top, String(dossier.get("title", "")), func(v: String) -> void:
		_set_entry("dossiers", id, "title", v, "Dossier title"), "AUTO – " + auto_title)
	_order_buttons(top, "dossiers", id, index, dossiers.size(), "dossier")
	var row := _row(card, "TARGET", "Who or what the file is about – it is highlighted on the map when players read it")
	Form.option(row, [["", "– NONE (FREE FILE) –"]] + things, thing, func(v: Variant) -> void:
		_set_dossier_thing(id, String(v)))
	_small(row, "⌖", func() -> void: _pick_thing(func(hit_id: String) -> void: _set_dossier_thing(id, hit_id)),
		"Pick it in the city")
	var select := _small(row, "SELECT", func() -> void: _select_thing(thing), "Select it in the city and fly there")
	select.disabled = thing == "" or MissionData.thing_kind(editor.data, thing) == ""
	var text := Form.text_area(card, String(dossier.get("text", "")), func(v: String) -> void:
		_set_entry("dossiers", id, "text", v, "Dossier text"), 80.0)
	text.placeholder_text = "What players should know – habits, guards, weak spots, why it matters …"
	EditorImageField.build(card, editor, String(dossier.get("image", "")), func(v: String) -> void:
		_set_entry("dossiers", id, "image", v, "Dossier picture"), "IMAGE", CAPTION_W,
		_stem() + "_dossier_" + (thing.to_lower() if thing != "" else id.to_lower()))
	if thing == "":
		_explain(card, "Free file – no facts, no highlight on the map.")
	else:
		var facts := BriefingData.thing_facts(editor.data, thing)
		if facts.is_empty():
			Form.note(card, "%s no longer exists – choose another target or delete the dossier." % thing, EditorTheme.COL_HOSTILE)
		else:
			_explain(card, "THE GAME ADDS:  " + "  ·  ".join(PackedStringArray(facts)))
		if num > 0:
			Form.note(card, "TARGET OF OBJECTIVE #%d" % num, EditorTheme.COL_NEUTRAL)
	_register(id, card.get_parent())


## Einträge von „+ DOSSIER ▾“: die Auswahl (falls ein Ding gewählt ist), in der Stadt anklicken, freie Akte, dann jedes
## Ziel-Ding, das noch kein eigenes Dossier hat
func _dossier_menu() -> Array:
	var entries: Array = []
	var picked := _selected_thing()
	if picked != "":
		entries.append(["ON THE SELECTION: " + _thing_title(picked), func() -> void: add_dossier(picked),
			"A dossier on what is selected in the city"])
	entries.append(["⌖ PICK IN THE CITY …", func() -> void: _pick_thing(func(hit_id: String) -> void: add_dossier(hit_id)),
		"Click a person, object, zone or weapon in the city"])
	entries.append(["FREE FILE (NO TARGET)", func() -> void: add_dossier(""),
		"A file on someone or something that is not on the map – a client, a rumour, a rival syndicate"])
	var covered := {}
	for value: Variant in _brief()["dossiers"]:
		if value is Dictionary:
			covered[String((value as Dictionary).get("thing", ""))] = true
	var open: Array[String] = []
	for thing: String in BriefingData.objective_things(editor.data):
		if not covered.has(thing):
			open.append(thing)
	if not open.is_empty():
		entries.append([Form.SEP, "OBJECTIVE TARGETS"])
		for thing: String in open:
			entries.append([_thing_title(thing), func() -> void: add_dossier(thing),
				"Write your own dossier instead of the automatic file"])
	return entries


func _set_dossier_thing(id: String, thing: String) -> void:
	var target := _entry("dossiers", id)
	if target.is_empty():
		editor.ui.toast(GONE, EditorTheme.COL_NEUTRAL)
		return
	editor.edit("Dossier target", func() -> void: target["thing"] = thing)
	reveal(id)
	if thing != "":
		editor.ui.toast("DOSSIER TARGET: " + _thing_title(thing))


# ==============================================================================
#  LAGEKARTE UND MARKER
# ==============================================================================

func _map_section(box: VBoxContainer, brief: Dictionary, info: Dictionary, things: Array) -> void:
	Form.separator(box)
	var map: Dictionary = brief.get("map", {})
	var shown: Dictionary = info.get("map", {})
	var card := _card(box, "map", EditorTheme.COL_CYAN.darkened(0.25))
	_title(card, "TACTICAL MAP", "The map on the right of the briefing: streets, the squad, targets, zones and your markers")
	if not bool((brief.get("show", {}) as Dictionary).get("map", true)):
		Form.note(card, "TACTICAL MAP is switched off under SHOW – players won't see it.", EditorTheme.COL_NEUTRAL)
	var auto := bool(map.get("auto", true))
	var center: Vector2 = shown.get("center", Vector2.ZERO)
	var size := float(shown.get("size", MissionData.BRIEF_MAP_SIZE))
	Form.check(card, "AUTO FRAME", auto, func(on: bool) -> void: _set_auto_frame(on, center, size),
		"On: the map frames the squad, the targets, the zones and your markers by itself.\nOff: you set the centre and size.")
	if auto:
		_explain(card, "Frames the squad, targets, zones and markers by itself – now X %d · Z %d, %d m across." %
			[roundi(center.x), roundi(center.y), roundi(size)])
	else:
		var row := _row(card, "CENTRE", "The middle of the map (metres east X / south Z)")
		var at := Label.new()
		at.text = "X %d · Z %d" % [roundi(center.x), roundi(center.y)]
		at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		at.add_theme_font_size_override("font_size", 13)
		row.add_child(at)
		_small(row, "FROM VIEW", _centre_from_view, "Take the middle of the editor view as the map centre")
		var size_row := _row(card, "SIZE", "Width of the map in metres")
		Form.spin(size_row, size, MissionData.BRIEF_MAP_MIN, MissionData.BRIEF_MAP_MAX, 10.0, func(v: float) -> void:
			_set_entry("map", "", "size", v, "Map size", true), " m")
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	card.add_child(bar)
	var fit := _small(bar, "FRAME = VIEW", _frame_from_view, "Use what the editor camera looks at now as the map (switches AUTO FRAME off)")
	fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var look := _small(bar, "◎ SHOW IN CITY", func() -> void: _show_frame(center, size),
		"Fly the editor camera over the map frame (top view)")
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Marker
	_register("markers", _caption(card, "MAP MARKERS", EditorTheme.COL_CYAN))
	_explain(card, "Extra marks with a label: on a person, object or zone (they move with it) or at a fixed point.")
	var markers: Array = brief["markers"]
	for i in markers.size():
		if markers[i] is Dictionary:
			_marker_card(card, markers, i, things)
	_menu(card, "+ MARKER ▾", _marker_menu, "Add a mark to the map – on the selection, a thing you click or at the view centre")


func _marker_card(box: VBoxContainer, markers: Array, index: int, things: Array) -> void:
	var marker: Dictionary = markers[index]
	var id := String(marker.get("id", ""))
	var thing := String(marker.get("thing", ""))
	var color := String(marker.get("color", MissionData.MARKER_COLORS[0]))
	var look: Array = MARKER_LOOK.get(color, MARKER_LOOK["red"])
	var card := Form.card(box, Color(look[1] as Color, 0.7))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	card.add_child(top)
	var colors: Array = []
	for value: String in MissionData.MARKER_COLORS:
		colors.append([value, String((MARKER_LOOK.get(value, [value.to_upper()]) as Array)[0])])
	var pick := Form.option(top, colors, color, func(v: Variant) -> void:
		_set_entry("markers", id, "color", String(v), "Marker colour"))
	pick.size_flags_horizontal = Control.SIZE_FILL
	pick.custom_minimum_size = Vector2(96.0, 0.0)
	pick.tooltip_text = "Colour of the mark on the map"
	for i in mini(pick.item_count, MissionData.MARKER_COLORS.size()):
		pick.set_item_icon(i, _swatch(String(MissionData.MARKER_COLORS[i])))
	Form.line(top, String(marker.get("label", "")), func(v: String) -> void:
		_set_entry("markers", id, "label", v, "Marker label"), (thing if thing != "" else "Label on the map"))
	_delete_button(top, func() -> void: _delete("markers", id, "Delete map marker"), "Delete this map marker")
	var row := _row(card, "ON", "What the mark sits on – it follows the thing when you move it")
	Form.option(row, [["", "– A FIXED POINT –"]] + things, thing, func(v: Variant) -> void:
		_set_marker_thing(id, String(v)))
	_small(row, "⌖", func() -> void: _pick_thing(func(hit_id: String) -> void: _set_marker_thing(id, hit_id)),
		"Pick it in the city")
	if thing != "":
		var select := _small(row, "SELECT", func() -> void: _select_thing(thing), "Select it in the city and fly there")
		select.disabled = MissionData.thing_kind(editor.data, thing) == ""
	else:
		var p := MissionData.v3(marker.get("pos"))
		var at := _row(card, "POINT", "Where the mark stands (metres east X / south Z)")
		var where := Label.new()
		where.text = "X %d · Z %d" % [roundi(p.x), roundi(p.z)]
		where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		where.add_theme_font_size_override("font_size", 13)
		at.add_child(where)
		var to_view := func() -> void: _set_entry("markers", id, "pos", MissionData.arr3(_view_point()), "Marker point")
		_small(at, "TO VIEW CENTRE", to_view, "Move the mark to the middle of the editor view")
		_small(at, "◎", func() -> void: editor.cam.focus(Vector3(p.x, float(editor.cam.pivot.y), p.z)),
			"Fly the editor camera there")
	_register(id, card.get_parent())


func _marker_menu() -> Array:
	var entries: Array = []
	var picked := _selected_thing()
	if picked != "":
		entries.append(["ON THE SELECTION: " + _thing_title(picked), func() -> void: add_marker(picked),
			"A mark on what is selected in the city"])
	entries.append(["⌖ ON A PERSON, OBJECT OR ZONE – PICK IN THE CITY …",
		func() -> void: _pick_thing(func(hit_id: String) -> void: add_marker(hit_id)),
		"Click it in the city – the mark follows it when you move it"])
	entries.append(["AT THE VIEW CENTRE", func() -> void: add_marker("", _view_point()),
		"A fixed point in the middle of the editor view"])
	return entries


func _set_marker_thing(id: String, thing: String) -> void:
	var target := _entry("markers", id)
	if target.is_empty():
		editor.ui.toast(GONE, EditorTheme.COL_NEUTRAL)
		return
	var found := MissionData.find_thing(editor.data, thing)
	editor.edit("Marker target", func() -> void:
		target["thing"] = thing
		# Die Lage des Dings mitschreiben: Stellt man später auf A FIXED POINT, steht der Marker, wo das Ding war
		if found.has("pos"):
			target["pos"] = MissionData.arr3(MissionData.v3(found["pos"])))
	reveal(id)


## AUTO FRAME umschalten. Aus: Mitte und Größe übernehmen den Rahmen, den die Karte gerade zeigt – die Karte springt
## beim Abschalten nicht, man stellt von dort aus nach.
func _set_auto_frame(on: bool, center: Vector2, size: float) -> void:
	var map := _entry("map", "")
	if map.is_empty():
		return
	editor.edit("Map auto frame", func() -> void:
		map["auto"] = on
		if not on:
			map["center"] = [snappedf(center.x, 0.1), snappedf(center.y, 0.1)]
			map["size"] = clampf(size, MissionData.BRIEF_MAP_MIN, MissionData.BRIEF_MAP_MAX))


func _centre_from_view() -> void:
	var p := _view_point()
	_set_entry("map", "", "center", [snappedf(p.x, 0.1), snappedf(p.z, 0.1)], "Map centre")


## FRAME = VIEW: Mitte und Größe aus der Editoransicht (Breite des Bodens, den die Kamera senkrecht im Bild hat)
func _frame_from_view() -> void:
	var map := _entry("map", "")
	if map.is_empty():
		return
	var p := _view_point()
	var size := _view_size()
	editor.edit("Map frame from view", func() -> void:
		map["auto"] = false
		map["center"] = [snappedf(p.x, 0.1), snappedf(p.z, 0.1)]
		map["size"] = size)
	editor.ui.toast("MAP FRAME = VIEW  ·  %d M ACROSS" % roundi(size))


## Kamera von oben über den Rahmen der Karte stellen – so sieht man im Editor, was die Lagekarte zeigt
func _show_frame(center: Vector2, size: float) -> void:
	var cam = editor.cam
	var half_fov := deg_to_rad(float(cam.camera.fov)) * 0.5
	var distance := size * 0.5 / maxf(tan(half_fov), 0.05)
	cam.top_view()
	cam.focus(Vector3(center.x, float(cam.pivot.y), center.y), distance)


## Mitte der Editoransicht = Drehpunkt der Kamera (mission_editor.cam)
func _view_point() -> Vector3:
	var pivot: Vector3 = editor.cam.pivot
	return pivot


## Bodenbreite, die die Kamera senkrecht im Bild hat (aus Abstand und Blickwinkel), in 10-m-Schritten
func _view_size() -> float:
	var cam = editor.cam
	var distance := float(cam.distance)
	var half_fov := deg_to_rad(float(cam.camera.fov)) * 0.5
	return clampf(snappedf(2.0 * distance * tan(half_fov), 10.0), MissionData.BRIEF_MAP_MIN, MissionData.BRIEF_MAP_MAX)


# ==============================================================================
#  WAFFENKAMMER
# ==============================================================================

## ARMOURY: darf der Spieler wählen, wie viele Waffen je Agent, was angeboten wird (alle oder eine Liste), und die
## Vorgaben der vier Agenten (die stehen an den Agenten selbst – ein Klick wählt den Agenten)
func _armoury_card(box: VBoxContainer, brief: Dictionary, info: Dictionary) -> void:
	Form.separator(box)
	var arm: Dictionary = brief.get("armoury", {})
	var arm_info: Dictionary = info.get("armoury", {})
	var card := _card(box, "armoury", EditorTheme.COL_ITEM.darkened(0.35))
	_title(card, "ARMOURY – AGENTS' WEAPONS", "Before the mission players keep the MISSION LOADOUT (the weapons set on " +
		"the agents) or put together their OWN LOADOUT from what you offer here")
	var choose := bool(arm.get("choose", true))
	Form.check(card, "PLAYERS MAY CHOOSE WEAPONS", choose, func(on: bool) -> void:
		_set_entry("armoury", "", "choose", on, "Armoury: players choose", true),
		"On: the briefing has an EQUIP page – MISSION LOADOUT or OWN LOADOUT.\nOff: players go in with the loadout below.")
	if choose:
		var limit := int(arm.get("max", MissionData.ARMOURY_MAX))
		var row := _row(card, "PER AGENT", "How many weapons each agent may carry in an OWN LOADOUT")
		Form.spin(row, float(limit), 1.0, float(MissionData.ARMOURY_MAX_LIMIT), 1.0, func(v: float) -> void:
			_set_entry("armoury", "", "max", int(v), "Armoury: weapons per agent", true), " weapons")
		_explain(card, "Medikits don't count – each agent may add up to %d." % int(arm_info.get("belt_max", 0)))
		var listed: Array = arm.get("weapons", []) if arm.get("weapons", []) is Array else []
		var offer := _row(card, "OFFER", "Which weapons players can pick from")
		Form.option(offer, [["all", "ALL WEAPONS", "Every weapon and every piece of equipment of the game"],
			["only", "ONLY THESE", "Only the ticked ones – plus the agents' own weapons, which are always offered"]],
			"all" if listed.is_empty() else "only", func(v: Variant) -> void: _set_offer(String(v)))
		if not listed.is_empty():
			_weapon_checklist(card, listed)
	else:
		_explain(card, "Players can't change anything – every agent goes in with the loadout below.")
	_caption(card, "MISSION LOADOUT – click an agent to change it (INSPECT)", EditorTheme.COL_CYAN)
	var cap := int(arm_info.get("max", MissionData.ARMOURY_MAX))
	var free: Array = arm_info.get("free", [])
	for slot: Variant in info.get("squad", []):
		if not (slot is Dictionary):
			continue
		var agent: Dictionary = slot
		var index := int(agent.get("slot", 0))
		var names := PackedStringArray()
		for weapon_name: Variant in agent.get("weapons", []):
			names.append(String(weapon_name).to_upper())
		var count := 0
		for weapon_id: Variant in agent.get("ids", []):
			if not Weapons.is_item(String(weapon_id)):
				count += 1
		var is_free := index < free.size() and bool(free[index])
		var over := choose and count > cap and not is_free
		var text := "AGENT %s:  %s%s" % [String(agent.get("id", "")), ", ".join(names) if not names.is_empty() else "UNARMED",
			"   ⚠ MORE THAN %d" % cap if over else ""]
		var open_agent := func() -> void:
			editor.select({"type": "agent", "index": index}, true)
			editor.ui.show_inspector()
		Form.link(card, text, open_agent, EditorTheme.COL_NEUTRAL if over else EditorTheme.COL_TEXT,
			"Select this agent – his weapons are in the INSPECT form" +
			("\nNo list set: he carries everything, like in free roam" if is_free else ""))


## Häkchenliste der angebotenen Waffen (ONLY THESE): Waffen, dann Gürtelausrüstung, zwei Spalten. Die Vorgaben der
## Agenten sind immer angeboten (BriefingData.armoury) – dort ein gesperrtes Häkchen, damit niemand glaubt, er könne
## sie wegnehmen. Jedes Häkchen ein Rückgängig-Schritt.
func _weapon_checklist(card: VBoxContainer, listed: Array) -> void:
	var forced := {}
	for id: String in _forced_ids():
		forced[id] = true
	for group: Array in [["WEAPONS", Weapons.wieldable()], ["EQUIPMENT – BELT, DOESN'T COUNT", Weapons.items()]]:
		_caption(card, String(group[0]), EditorTheme.COL_DIM.lightened(0.25))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 0)
		card.add_child(grid)
		for id: String in group[1]:
			var locked := forced.has(id)
			var tip := Weapons.description(id)
			var stats := BriefingData.stat_line(id)
			if stats != "":
				tip = stats + ("\n" + tip if tip != "" else "")
			if locked:
				tip = "An agent starts with it – always offered.\n" + tip
			var c := Form.check(grid, Weapons.display_name(id).to_upper(), locked or listed.has(id),
				func(on: bool) -> void: _toggle_weapon(id, on), tip)
			c.disabled = locked
			c.clip_text = true
			c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.custom_minimum_size = Vector2(60.0, 0.0)
			c.add_theme_font_size_override("font_size", 12)
	var unknown := PackedStringArray()
	for value: Variant in listed:
		if not Weapons.has(String(value)):
			unknown.append(String(value))
	if not unknown.is_empty():
		Form.link(card, "⚠ Unknown weapons in the list: %s – click to remove them" % ", ".join(unknown),
			func() -> void: _drop_unknown(), EditorTheme.COL_HOSTILE, "Typing errors from a hand-edited file")
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	card.add_child(bar)
	var all := _small(bar, "TICK ALL", func() -> void: _offer_ids(Array(Weapons.ordered()), "Armoury: tick all"),
		"Offer every weapon and piece of equipment (still listed one by one)")
	all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var only := _small(bar, "ONLY THE AGENTS' OWN", func() -> void: _offer_ids(_forced_ids(), "Armoury: only own weapons"),
		"Untick everything but the weapons the agents start with")
	only.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## ALL WEAPONS / ONLY THESE. ONLY THESE beginnt mit den Vorgaben der Agenten (die sind ohnehin dabei) – der Autor hakt
## dazu, was er noch erlaubt. Eine leere Liste hieße wieder ALLE (MissionData.normalize_brief), darum nie leer.
func _set_offer(mode: String) -> void:
	if mode == "all":
		_offer_ids([], "Armoury: all weapons")
		return
	var ids := _forced_ids()
	if ids.is_empty() and not Weapons.wieldable().is_empty():
		ids.append(Weapons.wieldable()[0])
	_offer_ids(ids, "Armoury: only these weapons")
	editor.ui.toast("ARMOURY: TICK THE WEAPONS PLAYERS MAY TAKE")


func _toggle_weapon(id: String, on: bool) -> void:
	var arm := _entry("armoury", "")
	if arm.is_empty():
		return
	var next: Array = (arm.get("weapons", []) as Array).duplicate() if arm.get("weapons", []) is Array else []
	if on and not next.has(id):
		next.append(id)
	elif not on:
		next.erase(id)
	if next.is_empty():
		# Leer hieße ALLE – das letzte Häkchen weg heißt aber „nur die eigenen Waffen der Agenten“
		next = _forced_ids()
		if next.is_empty():
			editor.ui.toast("AT LEAST ONE WEAPON – OR CHOOSE ALL WEAPONS", EditorTheme.COL_NEUTRAL)
			return
	editor.edit(("Armoury: offer " if on else "Armoury: drop ") + Weapons.display_name(id).to_upper(),
		func() -> void: arm["weapons"] = next)


## Angebotsliste setzen (eine einfache Liste von Texten – die Mission bleibt reines JSON)
func _offer_ids(ids: Array, label: String) -> void:
	var plain: Array = []
	for value: Variant in ids:
		var id := String(value)
		if id != "" and not plain.has(id):
			plain.append(id)
	_set_entry("armoury", "", "weapons", plain, label)


func _drop_unknown() -> void:
	var arm := _entry("armoury", "")
	if arm.is_empty():
		return
	var keep: Array = []
	for value: Variant in (arm.get("weapons", []) if arm.get("weapons", []) is Array else []):
		if Weapons.has(String(value)):
			keep.append(String(value))
	if keep.is_empty():
		keep = _forced_ids()   # leer hieße ALLE
	editor.edit("Armoury: remove unknown weapons", func() -> void: arm["weapons"] = keep)


## Was immer angeboten wird: die Liste jedes Agenten, bei einem Agenten ohne Liste (trägt alles wie im freien Spiel)
## nur seine Waffe in der Hand – genau wie BriefingData.armoury
func _forced_ids() -> Array:
	var info := BriefingData.armoury(editor.data)
	var defaults: Array = info.get("defaults", [])
	var free: Array = info.get("free", [])
	var out: Array = []
	for i in defaults.size():
		var ids: Array = defaults[i] if defaults[i] is Array else []
		if i < free.size() and bool(free[i]):
			ids = ids.slice(0, 1)
		for value: Variant in ids:
			var id := String(value)
			if id != "" and not out.has(id):
				out.append(id)
	return out


# ==============================================================================
#  LOHN UND STRAFEN
# ==============================================================================

## REWARD & PENALTIES: Lohn des ersten Siegs (AUTO aus der Bedrohung oder fest), Anteil jedes weiteren Siegs,
## Belohnungswaffen des ersten Siegs und die vier Strafsätze. Jeder Betrag hier kommt aus BriefingData.reward – derselben
## Stelle, die Briefing und Abrechnung am Missionsende benutzen: Der Autor sieht nie einen anderen Betrag, als der
## Spieler bekommt.
func _reward_card(box: VBoxContainer, info: Dictionary) -> void:
	Form.separator(box)
	var reward := _reward()
	var pay: Dictionary = info.get("reward", {})
	if pay.is_empty():
		pay = BriefingData.reward(editor.data)
	var card := _card(box, "reward", EditorTheme.COL_NEUTRAL.darkened(0.45))
	_title(card, "REWARD & PENALTIES", "What a win pays into the player's profile, the weapons the first win hands " +
		"over, and what harm to civilians costs. Free roam and editor tests (F5) never pay.")
	_explain(card, "Players earn credits with each win and spend them on weapons (menu) and agent upgrades (CYBER LAB in the city). Harm the " +
		"squad does to civilians is taken off the payment – never below 0.")
	# --- Lohn des ersten Siegs ---------------------------------------------------------
	var threat: Dictionary = info.get("threat", {})
	var level := maxi(int(threat.get("level", 0)), 0)
	var goals := int(pay.get("objectives", 0))
	var auto_credits := _auto_payment(level)
	var auto := int(reward.get("credits", MissionData.REWARD_AUTO)) < 0
	var credits := int(pay.get("credits", auto_credits))
	var row := _row(card, "PAYMENT", "Credits for the FIRST win of this mission")
	var auto_check := Form.check(row, "AUTO", auto, func(on: bool) -> void: _set_payment_auto(on, auto_credits),
		"On: the payment follows the threat level and the number of objectives.\nOff: you set a fixed amount.")
	auto_check.add_theme_font_size_override("font_size", 12)
	if auto:
		var value := Label.new()
		value.text = "%d CR" % credits
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", 15)
		value.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
		row.add_child(value)
	else:
		Form.spin(row, float(credits), 0.0, float(MissionData.REWARD_MAX), PAYMENT_STEP, func(v: float) -> void:
			_set_reward("", "credits", int(v), "Reward: payment", true), " CR")
	var base := int(BriefingData.REWARD_BY_THREAT[clampi(level, 0, BriefingData.REWARD_BY_THREAT.size() - 1)])
	var formula := "threat %s pays %d CR" % [BriefingData.threat_word(level), base]
	if goals > 1:
		formula += " + %d CR for each objective after the first (%d)" % [BriefingData.REWARD_PER_EXTRA_OBJECTIVE, goals - 1]
	if auto:
		_explain(card, "AUTO: %s = %d CR. The THREAT in the HEADER sets the level." % [formula, auto_credits])
	else:
		_explain(card, "Fixed by you – AUTO would pay %d CR (%s)." % [auto_credits, formula])
	# --- Jeder weitere Sieg ----------------------------------------------------------------
	var percent := int(pay.get("replay_percent", MissionData.REWARD_REPLAY_PERCENT))
	var replay := _row(card, "REPLAY", "Share of the payment for every later win of the same mission")
	Form.spin(replay, float(percent), 0.0, 100.0, REPLAY_STEP, func(v: float) -> void:
		_set_reward("", "replay_percent", int(v), "Reward: replay share", true), " %")
	_explain(card, "Every later win pays %d CR (%d %% of the payment) – 0 = nothing, so a mission can't be farmed." %
		[int(pay.get("replay_credits", 0)), percent])
	# --- Belohnungswaffen ------------------------------------------------------------------
	_reward_weapons(card, reward, pay)
	# --- Strafen ---------------------------------------------------------------------------
	_penalty_rows(card, reward, credits)


## Belohnungswaffen: was der erste Sieg schenkt (in die Waffenkammer des Spielers), die Häkchenliste zum Aufklappen –
## 29 Einträge stünden sonst immer im Weg, auch wenn die Mission keine Waffe verschenkt
func _reward_weapons(card: VBoxContainer, reward: Dictionary, pay: Dictionary) -> void:
	var chosen: Array = reward.get("weapons", []) if reward.get("weapons", []) is Array else []
	_gap(card)
	_caption(card, "REWARD WEAPONS – FIRST WIN ONLY", EditorTheme.COL_CYAN)
	var names: Array = pay.get("weapons", [])
	if names.is_empty():
		_explain(card, "None – the first win pays credits only. Tick weapons below to hand them over for free; " +
			"players who already own one get nothing extra.")
	else:
		var worth := 0
		for id: Variant in pay.get("weapon_ids", []):
			worth += maxi(Shop.price(String(id)), 0)
		var upper := PackedStringArray()
		for weapon_name: Variant in names:
			upper.append(String(weapon_name).to_upper())
		Form.note(card, "FIRST WIN GIVES:  %s   (worth %d CR in the ARMOURY)" % [", ".join(upper), worth],
			EditorTheme.COL_CIVILIAN)
	var unknown := PackedStringArray()
	for value: Variant in chosen:
		if not Weapons.has(String(value)):
			unknown.append(String(value))
	if not unknown.is_empty():
		Form.link(card, "⚠ Unknown reward weapons: %s – click to remove them" % ", ".join(unknown),
			func() -> void: _drop_unknown_rewards(), EditorTheme.COL_HOSTILE, "Typing errors from a hand-edited file – " +
			"players would never receive them")
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.visible = _reward_list_open
	# Knopf vor der Liste, Liste darunter: Der Rückruf braucht den Knopf selbst (Text umschalten) – über eine Liste,
	# weil ein Lambda den Wert einer Variablen beim Anlegen festhält
	var holder: Array = []
	var toggle := _small(card, "", func() -> void:
		_reward_list_open = not _reward_list_open
		list.visible = _reward_list_open
		(holder[0] as Button).text = _reward_toggle_text(chosen.size()),
		"Show or hide the list of every weapon and piece of equipment")
	holder.append(toggle)
	toggle.text = _reward_toggle_text(chosen.size())
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(list)
	_reward_checklist(list, chosen)


func _reward_toggle_text(count: int) -> String:
	if _reward_list_open:
		return "▴ HIDE THE WEAPON LIST"
	return "CHOOSE REWARD WEAPONS ▾" + ("   (%d ticked)" % count if count > 0 else "")


## Häkchenliste der Belohnungswaffen: Waffen nach Spielphase (wie die Waffenkammer im Menü, Shop.catalogue), dann die
## Gürtelausrüstung; die Preisspanne steht an der Gruppe, Preis und Werte im Tooltip jedes Eintrags
func _reward_checklist(parent: VBoxContainer, chosen: Array) -> void:
	var groups := {"early": [], "mid": [], "late": [], "equipment": []}
	for id: String in Shop.catalogue():
		(groups["equipment" if Weapons.is_item(id) else Shop.phase(id)] as Array).append(id)
	var titles := {"early": "EARLY WEAPONS", "mid": "MID WEAPONS", "late": "LATE WEAPONS", "equipment": "EQUIPMENT – BELT"}
	for key: String in ["early", "mid", "late", "equipment"]:
		var ids: Array = groups[key]
		if ids.is_empty():
			continue
		var low := -1
		var high := 0
		for id: Variant in ids:
			var price := Shop.price(String(id))
			low = price if low < 0 else mini(low, price)
			high = maxi(high, price)
		_caption(parent, "%s  ·  %d–%d CR" % [String(titles[key]), low, high], EditorTheme.COL_DIM.lightened(0.25))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 0)
		parent.add_child(grid)
		for value: Variant in ids:
			var id := String(value)
			var tip := "Worth %d CR in the ARMOURY" % Shop.price(id)
			var stats := BriefingData.stat_line(id)
			if stats != "":
				tip += "\n" + stats
			var text := Weapons.description(id)
			if text != "":
				tip += "\n" + text
			var c := Form.check(grid, Weapons.display_name(id).to_upper(), chosen.has(id),
				func(on: bool) -> void: _toggle_reward_weapon(id, on), tip)
			c.clip_text = true
			c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.custom_minimum_size = Vector2(60.0, 0.0)
			c.add_theme_font_size_override("font_size", 12)


## Die vier Strafsätze (Credits je Fall, 0 = keine Strafe) mit je einer Zeile, was zählt, dazu ein Rechenbeispiel und
## STANDARD RATES
func _penalty_rows(card: VBoxContainer, reward: Dictionary, credits: int) -> void:
	_gap(card)
	_caption(card,"PENALTIES – CREDITS PER CASE, 0 = NO PENALTY", EditorTheme.COL_HOSTILE.lightened(0.25))
	var rates: Dictionary = reward.get("penalties", {}) if reward.get("penalties", {}) is Dictionary else {}
	var standard := true
	for kind: String in MissionData.PENALTY_KINDS:
		var look: Array = PENALTY_ROWS.get(kind, [kind.to_upper(), ""])
		var rate := int(rates.get(kind, MissionData.PENALTY_DEFAULTS[kind]))
		standard = standard and rate == int(MissionData.PENALTY_DEFAULTS[kind])
		var row := _row(card, String(look[0]), String(look[1]))
		Form.spin(row, float(rate), 0.0, float(MissionData.PENALTY_MAX), PENALTY_STEP, func(v: float) -> void:
			_set_reward("penalties", kind, int(v), "Penalty: " + String(look[0]).to_lower(), true), " CR")
		_explain(card, String(look[1]) + ("  Now free – no penalty." if rate == 0 else ""))
	var killed := int(rates.get("civilian_killed", 0))
	var building := int(rates.get("building", 0))
	var cost := 2 * killed + building
	# Rechenbeispiel abgesetzt und gedämpft gold (wie der Betrag bei PAYMENT): In derselben Farbe direkt unter PROPERTY
	# las es sich wie der zweite Satz der PROPERTY-Erklärung statt wie die Summe aller Sätze
	_gap(card, 2.0)
	var example := _explain(card, "Example: a win with 2 civilians killed and 1 building down pays %d − %d = %d CR." %
		[credits, cost, maxi(0, credits - cost)])
	example.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL.lerp(EditorTheme.COL_DIM, 0.4))
	var defaults := PackedStringArray()
	for kind: String in MissionData.PENALTY_KINDS:
		defaults.append(str(int(MissionData.PENALTY_DEFAULTS[kind])))
	_gap(card, 2.0)
	var reset := _small(card, "STANDARD RATES", _reset_penalties,
		"Set the four rates back to %s CR (killed / hurt / building / property)" % " / ".join(defaults))
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if standard:
		# Der gemeinsame Aus-Rahmen der kleinen Knöpfe (fast schwarz, Schrift COL_DIM.darkened) passt für ▲/▼ am
		# Listenende – hier ließ er den Knopf fast verschwinden, und der Autor suchte ihn. Aus, aber lesbar: sichtbarer
		# Rahmen, Schrift wie die Erklärzeilen, ✓ und Tooltip sagen „schon Standard“ statt „hier fehlt etwas“.
		reset.disabled = true
		reset.text = "✓ STANDARD RATES"
		reset.tooltip_text = "Already standard rates"
		reset.add_theme_stylebox_override("disabled", EditorTheme.box(EditorTheme.COL_BUTTON.darkened(0.45),
			EditorTheme.COL_PANEL_EDGE.darkened(0.3), 5, 1, 3.0))
		reset.add_theme_color_override("font_disabled_color", EditorTheme.COL_DIM.lightened(0.2))


## Was AUTO bei dieser Bedrohungsstufe zahlt – über BriefingData.reward mit credits -1, nicht mit einer eigenen Formel
## (sonst zeigte der Editor nach einer Änderung dort einen anderen Betrag als Briefing und Abrechnung)
func _auto_payment(level: int) -> int:
	var probe := {"reward": {"credits": MissionData.REWARD_AUTO}, "objectives": editor.data.get("objectives", [])}
	return int(BriefingData.reward(probe, maxi(level, 0)).get("credits", 0))


## AUTO an/aus. Aus: der feste Betrag beginnt beim AUTO-Wert – nichts springt, man stellt von dort aus nach.
func _set_payment_auto(on: bool, auto_credits: int) -> void:
	_set_reward("", "credits", MissionData.REWARD_AUTO if on else auto_credits,
		"Reward: auto payment" if on else "Reward: fixed payment")


## Belohnungswaffe an/aus. Die Liste bleibt in der Reihenfolge der Waffenkammer (Shop.catalogue) – Briefing und
## Abrechnung zählen sie so auf; Unbekanntes (von Hand) bleibt hinten stehen, bis der Autor es entfernt.
func _toggle_reward_weapon(id: String, on: bool) -> void:
	var reward := _reward()
	var current: Array = reward["weapons"]
	var wanted := current.duplicate()
	if on and not wanted.has(id):
		wanted.append(id)
	elif not on:
		wanted.erase(id)
	var next: Array = []
	for known: String in Shop.catalogue():
		if wanted.has(known):
			next.append(known)
	for value: Variant in wanted:
		if not next.has(String(value)):
			next.append(String(value))
	editor.edit(("Reward: give " if on else "Reward: drop ") + Weapons.display_name(id).to_upper(),
		func() -> void: reward["weapons"] = next)


func _drop_unknown_rewards() -> void:
	var reward := _reward()
	var keep: Array = []
	for value: Variant in reward["weapons"]:
		if Weapons.has(String(value)):
			keep.append(String(value))
	editor.edit("Reward: remove unknown weapons", func() -> void: reward["weapons"] = keep)


func _reset_penalties() -> void:
	var reward := _reward()
	var rates: Dictionary = MissionData.PENALTY_DEFAULTS.duplicate()
	editor.edit("Penalties: standard rates", func() -> void: reward["penalties"] = rates)


# ==============================================================================
#  DATEN: frisch holen, ändern, umsortieren, löschen
# ==============================================================================

## reward der Mission – fehlt er oder ist er unvollständig (Arbeitsstand aus einer älteren Sitzung), wird er aufgefüllt
## (MissionData.normalize_reward füllt das vorhandene Dictionary). Kein Rückgängig-Schritt: normalize macht beim Laden
## dasselbe.
func _reward() -> Dictionary:
	var data: Dictionary = editor.data
	var raw: Variant = data.get("reward")
	var ok := raw is Dictionary
	if ok:
		var reward: Dictionary = raw
		ok = reward.has("credits") and reward.has("replay_percent") and reward.get("weapons") is Array \
			and reward.get("penalties") is Dictionary
		if ok:
			for kind: String in MissionData.PENALTY_KINDS:
				if not (reward["penalties"] as Dictionary).has(kind):
					ok = false
	if not ok:
		data["reward"] = MissionData.normalize_reward(raw)
	return data["reward"]


## Ein Feld des Lohns setzen (group "" = reward selbst, "penalties" = die Strafsätze) – ein Rückgängig-Schritt; merge
## wie _set_entry (Zahlenfelder: schnell aufeinanderfolgende Klicks werden EIN Schritt)
func _set_reward(group: String, field: String, value: Variant, label: String, merge := false) -> void:
	var reward := _reward()
	var target: Dictionary = reward
	if group != "":
		if not (reward.get(group) is Dictionary):
			editor.ui.toast(GONE, EditorTheme.COL_NEUTRAL)
			return
		target = reward[group]
	editor.edit(label, func() -> void: target[field] = value, not merge)

## brief der Mission – fehlt er (Arbeitsstand aus einer älteren Sitzung) oder ist unvollständig, wird er aufgefüllt.
## Das ist kein Rückgängig-Schritt: normalize macht beim Laden dasselbe.
func _brief() -> Dictionary:
	var data: Dictionary = editor.data
	var raw: Variant = data.get("brief")
	var ok := raw is Dictionary
	if ok:
		for key: String in ["show", "pages", "dossiers", "markers", "map", "armoury"]:
			if not (raw as Dictionary).has(key):
				ok = false
				break
	if not ok:
		data["brief"] = MissionData.normalize_brief(raw, data)
	return data["brief"]


## Ziel einer Änderung FRISCH aus editor.data: list_key "" = brief selbst, "map"/"armoury"/"show" = dessen
## Unter-Dictionary, "pages"/"dossiers"/"markers" = der Eintrag mit Kennung id. {} = gibt es nicht (mehr).
func _entry(list_key: String, id: String) -> Dictionary:
	var brief := _brief()
	match list_key:
		"":
			return brief
		"map", "armoury", "show":
			return brief[list_key] if brief.get(list_key) is Dictionary else {}
		"pages", "dossiers", "markers":
			var list: Variant = brief.get(list_key)
			for entry: Variant in (list if list is Array else []):
				if entry is Dictionary and String((entry as Dictionary).get("id", "")) == id:
					return entry
	return {}


## Ein Feld setzen – ein Rückgängig-Schritt. merge: schnell aufeinanderfolgende Änderungen desselben Felds (Zahlenfeld,
## Häkchen) werden EIN Schritt (editor.edit mit rebuild_forms = false).
func _set_entry(list_key: String, id: String, field: String, value: Variant, label: String, merge := false) -> void:
	var target := _entry(list_key, id)
	if target.is_empty():
		editor.ui.toast(GONE, EditorTheme.COL_NEUTRAL)
		return
	editor.edit(label, func() -> void: target[field] = value, not merge)


func _move(list_key: String, id: String, delta: int, label: String) -> void:
	var list: Array = _brief()[list_key]
	var index := _index_of(list, id)
	var to := index + delta
	if index < 0 or to < 0 or to >= list.size():
		return
	editor.edit(label, func() -> void:
		var item: Variant = list[index]
		list.remove_at(index)
		list.insert(to, item))


func _delete(list_key: String, id: String, label: String) -> void:
	var list: Array = _brief()[list_key]
	var index := _index_of(list, id)
	if index < 0:
		return
	editor.edit(label, func() -> void: list.remove_at(index))


static func _index_of(list: Array, id: String) -> int:
	for i in list.size():
		if list[i] is Dictionary and String((list[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


## Grundname der Fotos dieser Mission (Datei- bzw. Titelname): "night_owl" -> night_owl_intel_2.png
func _stem() -> String:
	var path := String(editor.path)
	return path.get_file().get_basename() if path != "" else MissionData.slug(String(editor.data.get("title", "")))


# ==============================================================================
#  DINGE: Auswahlliste, in der Stadt anklicken, auswählen
# ==============================================================================

## Alle Dinge, auf die ein Dossier oder Marker zeigen kann, in Gruppen – mit den Überschriften, die auch das Briefing
## zeigt (BriefingData.thing_title: „MILITIA C3D8“, „STREET LIGHT 1B2C“). Einmal je Aufbau, von allen Karten geteilt.
func _thing_items() -> Array:
	var data: Dictionary = editor.data
	var items: Array = []
	# items[] hält Waffen UND Missionsgegenstände (Koffer …, Nutzer 2026-10-12) – die Überschrift nennt beides
	var groups: Array = [["PEOPLE", data.get("units", [])], ["ZONES", data.get("zones", [])],
		["WEAPONS & ITEMS ON THE GROUND", data.get("items", [])]]
	var city: Variant = data.get("city", {})
	if city is Dictionary:
		groups.append(["ORIGINAL OBJECTS", (city as Dictionary).get("objects", [])])
		groups.append(["STREET FURNITURE", (city as Dictionary).get("props", [])])
	for group: Array in groups:
		var list: Variant = group[1]
		if not (list is Array) or (list as Array).is_empty():
			continue
		items.append([Form.SEP, String(group[0])])
		for entry: Variant in list:
			if not (entry is Dictionary):
				continue
			var id := String((entry as Dictionary).get("id", ""))
			if id == "":
				continue
			var title := BriefingData.thing_title(data, id)
			# Zonen heißen nach ihrem Namen – die Kennung dazu, damit zwei gleichnamige unterscheidbar bleiben
			items.append([id, "%s (%s)" % [title, id] if String(group[0]) == "ZONES" else title])
	return items


func _thing_title(thing_id: String) -> String:
	return BriefingData.thing_title(editor.data, thing_id)


## Kennung der Auswahl in der Stadt, wenn sie ein Ding ist, das ein Dossier/Marker zeigen kann ("" sonst)
func _selected_thing() -> String:
	var sel: Dictionary = editor.selection
	if not THING_KINDS.has(String(sel.get("type", ""))):
		return ""
	var id := String(sel.get("id", ""))
	return id if MissionData.thing_kind(editor.data, id) != "" else ""


## ⌖: ein Ding in der Stadt anklicken (mission_editor.start_script_pick), on_hit bekommt seine Kennung
func _pick_thing(on_hit: Callable) -> void:
	var data: Dictionary = editor.data
	var any := false
	for key: String in ["units", "zones", "items"]:
		if not (data.get(key, []) as Array).is_empty():
			any = true
	var city: Variant = data.get("city", {})
	if city is Dictionary:
		for key: String in ["objects", "props"]:
			var list: Variant = (city as Dictionary).get(key, [])
			if list is Array and not (list as Array).is_empty():
				any = true
	if not any:
		editor.ui.toast(PICK_NONE, EditorTheme.COL_NEUTRAL)
		return
	editor.start_script_pick(THING_KINDS, PICK_PROMPT, func(hit: Dictionary) -> void:
		var id := String(hit.get("id", ""))
		if id != "":
			on_hit.call(id))


## SELECT: das Ding in der Stadt auswählen und hinfliegen – der Reiter bleibt offen
func _select_thing(thing: String) -> void:
	var kind := MissionData.thing_kind(editor.data, thing)
	if kind != "":
		editor.select({"type": kind, "id": thing}, true)


# ==============================================================================
#  KLEINE BAUSTEINE
# ==============================================================================

## Karte mit Rahmen, unter key zum Springen gemerkt
func _card(box: VBoxContainer, key: String, accent: Color) -> VBoxContainer:
	var card := Form.card(box, accent)
	_register(key, card.get_parent())
	return card


## Überschrift einer Karte; die Erklärung als Tooltip (Hilfe-Mauszeiger zeigt, dass es eine gibt)
func _title(card: Control, text: String, hint: String) -> Label:
	var label := Form.heading(card, text)
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.mouse_default_cursor_shape = Control.CURSOR_HELP
	return label


## Zeile mit Beschriftung in der Spaltenbreite dieses Reiters
func _row(parent: Control, caption: String, hint := "") -> HBoxContainer:
	var row := Form.row(parent, caption, hint)
	row.add_theme_constant_override("separation", 4)
	if row.get_child_count() > 0:
		(row.get_child(0) as Control).custom_minimum_size.x = CAPTION_W
	return row


## Textzeile eines Kopffelds (brief[field]) – übernommen beim Bestätigen/Verlassen
func _line_row(card: Control, caption: String, field: String, value: String, placeholder: String, hint: String) -> void:
	var edit := Form.line(_row(card, caption, hint), value, func(v: String) -> void:
		_set_entry("", "", field, v.strip_edges(), "Briefing " + caption.to_lower()), placeholder)
	if value == "":
		edit.tooltip_text = hint


## VOLUME in dB (Sprecher, Musik, Ton einer Seite): 0 = so laut wie die Datei
func _volume_row(parent: Control, list_key: String, id: String, field: String, value: float, label: String) -> void:
	var row := _row(parent, "VOLUME", "Louder (+) or quieter (−) than the file itself, in decibels – 0 = as recorded")
	Form.spin(row, value, VOLUME_MIN, VOLUME_MAX, 1.0, func(v: float) -> void:
		_set_entry(list_key, id, field, v, label, true), " dB")


## Zeile der AUTO SUMMARY: Beschriftung links, Wert daneben (bricht um)
func _fact(card: Control, caption: String, text: String, color := EditorTheme.COL_TEXT) -> void:
	var row := _row(card, caption)
	var value := Label.new()
	value.text = text
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.custom_minimum_size = Vector2(60.0, 0.0)
	value.add_theme_font_size_override("font_size", 13)
	value.add_theme_color_override("font_color", color)
	row.add_child(value)


## Zwischenüberschrift der AUTO SUMMARY; shown = false: der Spieler sieht diesen Teil nicht (SHOW)
func _sub(card: Control, text: String, shown: bool) -> void:
	var label := _caption(card, text + ("" if shown else "  – HIDDEN (SHOW)"),
		EditorTheme.COL_CYAN if shown else EditorTheme.COL_DIM)
	if not shown:
		label.tooltip_text = "Switched off under SHOW TO THE PLAYER – players don't see this part"
		label.mouse_filter = Control.MOUSE_FILTER_PASS


func _caption(parent: Control, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


## Senkrechter Abstand vor einem Abschnitt einer Karte – Zwischenüberschriften (REWARD WEAPONS, PENALTIES) klebten sonst
## an der letzten Erklärzeile davor und lasen sich wie deren Fortsetzung
func _gap(parent: Control, height := 4.0) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0.0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## Erklärzeile (wie editor_script_panel._explain): Form.hint, etwas zurückgenommen
func _explain(parent: Control, text: String) -> Label:
	var label := Form.hint(parent, text)
	label.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.2))
	label.add_theme_font_size_override("font_size", 12)
	return label


## Kleiner Knopf (⌖, SELECT, ▲, ▼ …) mit engem Rahmen – derselbe wie im SCRIPT-Reiter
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


## ✕ einer Karte: rot, mit Tooltip, WAS gelöscht wird
func _delete_button(parent: Control, on_press: Callable, tooltip: String) -> Button:
	var b := _small(parent, "✕", on_press, tooltip)
	b.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	b.add_theme_color_override("font_hover_color", EditorTheme.COL_HOSTILE.lightened(0.3))
	return b


## ▲ ▼ ✕ einer Seite oder eines Dossiers (word: „intel page“, „dossier“)
func _order_buttons(parent: Control, list_key: String, id: String, index: int, count: int, word: String) -> void:
	var up := _small(parent, "▲", func() -> void: _move(list_key, id, -1, "Move " + word), "Move this %s up" % word)
	up.disabled = index <= 0
	var down := _small(parent, "▼", func() -> void: _move(list_key, id, 1, "Move " + word), "Move this %s down" % word)
	down.disabled = index >= count - 1
	_delete_button(parent, func() -> void: _delete(list_key, id, "Delete " + word),
		"Delete this %s (CTRL+Z brings it back)" % word)


## Aufklappmenü: entries() liefert [[Text, Callable, Tooltip], …], [Form.SEP, "TITEL"] = Trennzeile mit Gruppenname.
## Gefüllt wird bei jedem Aufklappen neu – „ON THE SELECTION“ zeigt so die Auswahl von JETZT, nicht die beim Aufbau
## des Reiters (ein Auswahlwechsel baut den Reiter nicht neu).
func _menu(parent: Control, text: String, entries: Callable, tooltip := "") -> MenuButton:
	var m := MenuButton.new()
	m.text = text
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.tooltip_text = tooltip
	var popup := m.get_popup()
	var calls: Array[Callable] = []
	var fill := func() -> void:
		popup.clear()
		calls.clear()
		for entry: Array in entries.call():
			if String(entry[0]) == Form.SEP:
				popup.add_separator(String(entry[1]))
				continue
			popup.add_item(String(entry[0]), calls.size())
			if entry.size() > 2 and String(entry[2]) != "":
				popup.set_item_tooltip(popup.item_count - 1, String(entry[2]))
			calls.append(entry[1] as Callable)
	fill.call()
	m.about_to_popup.connect(fill)
	popup.id_pressed.connect(func(id: int) -> void:
		if id >= 0 and id < calls.size():
			calls[id].call())
	parent.add_child(m)
	return m


## Farbfeld 12 x 12 für die Markerfarben in der Auswahlliste
func _swatch(color_key: String) -> Texture2D:
	if _swatches.has(color_key):
		return _swatches[color_key]
	var look: Array = MARKER_LOOK.get(color_key, MARKER_LOOK["red"])
	var image := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(look[1] as Color)
	var texture := ImageTexture.create_from_image(image)
	_swatches[color_key] = texture
	return texture


# ==============================================================================
#  SPRINGEN: Karte zeigen, hinscrollen, aufblitzen (wie editor_script_panel.gd)
# ==============================================================================

## Karte merken; ist sie die gesuchte, gleich hinspringen
func _register(key: String, control: Control) -> void:
	if key == "":
		return
	_cards[key] = control
	if focus_id != "" and key == focus_id:
		focus_id = ""
		_reveal_card(control)


## Kurzsprung oben: ohne Neuaufbau hinscrollen
func _jump(key: String) -> void:
	var card: Variant = _cards.get(key)
	if _alive(card):
		_reveal_card(card)


static func _alive(card: Variant) -> bool:
	return card != null and is_instance_valid(card) and card is Control and not (card as Control).is_queued_for_deletion() \
		and (card as Control).is_inside_tree()


## Eigene Koroutine: Erst nach dem Sortieren der Container stimmen Lage und Höhe der neuen Karte – dann hinscrollen
## und 0,6 s aufblitzen lassen
func _reveal_card(card: Control) -> void:
	var tree := card.get_tree() if card.is_inside_tree() else null
	if tree == null:
		return
	for _pass in 2:
		await tree.process_frame
	if not _alive(card):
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
