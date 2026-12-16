extends Control
## notoriety_banner.gd – Meldungen zur Aufmerksamkeit unter der Agenten-Leiste:
##   Stufenwechsel („AGENT 2 IST AUFGEFALLEN“ – mit Grund, wenn ihn ein Augenzeuge beim Aufheben einer Waffe oder beim
##   Angriff gesehen hat –, „FAHNDUNG: AGENT 2 WIRD GESUCHT“, „… WIEDER UNAUFFÄLLIG“),
##   Warnungen der Polizei und Beschuss. Solange ein Agent das Limit überschritten hat (HÖCHSTE FAHNDUNG),
##   blinkt dauerhaft eine rote Warnzeile.

const Notoriety = preload("res://scripts/combat/notoriety.gd")
const Config = preload("res://scripts/config.gd")
## Multiplayer Stufe 3 (2026-11-18): Besitzer einer Meldung (post_for). notoriety.gd lädt squads.gd ohnehin – kein neuer Kreis.
const Squads = preload("res://scripts/net/squads.gd")

const TOP := 86.0              # unter der Agenten-Leiste
const LINE_HEIGHT := 22.0
const MESSAGE_TIME := 4.5
const MAX_MESSAGES := 4
const FONT_SIZE := 15
const COL_WARN := Color(1.0, 0.85, 0.2)
const COL_ATTACK := Color(1.0, 0.35, 0.25)
## Nachschub einer Zentrale gekappt (Radar gehackt/zerstört, Zentrale zerstört): eigene Farbe, länger stehen lassen.
const COL_SUPPLY := Color(0.45, 1.0, 0.6)
const SUPPLY_TIME := 9.0

var _squad
var _notoriety
var _sfx
var _messages: Array[Dictionary] = []   # {"text", "color", "time"}
var _attack_ms := {}                   # Agent -> letzte Beschuss-Meldung (nicht zu oft)
## Multiplayer Stufe 3 (2026-11-18, VERTRAG mp3 Abschnitt 5): beim HOST im Mehrspieler der EventHost (replication_host setzt es,
## in _exit_tree zurück auf null), sonst null. post_for schickt darüber Meldungen für die Agenten eines Mitspielers als TOAST zu ihm.
var net_bus = null


func _init() -> void:
	name = "NotorietyBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Meldungen der Fraktionszentralen und ihrer Trupps (faction_squads.gd).
func watch_squads(faction_squads) -> void:
	faction_squads.dispatched.connect(func(hq_name: String, agent) -> void:
		post_for(agent, "%s DISPATCHES A SQUAD – TARGET: AGENT %d" % [hq_name, agent.number], Notoriety.stage_color(2)))
	faction_squads.search_started.connect(func(agent, _pos) -> void:
		post_for(agent, "SQUAD SEARCHING BUILDING NEAR AGENT %d" % agent.number, Color(0.45, 0.7, 1.0)))
	if faction_squads.has_signal("hq_status_changed"):
		faction_squads.hq_status_changed.connect(_on_hq_status.bind(faction_squads))


## Zustand einer Zentrale hat sich geändert (faction_squads.hq_status_changed). „– NO MORE REINFORCEMENTS“ nur, wenn
## GENAU dieses Ereignis den Nachschub gekappt hat (cut_reason) – ein später zerstörtes, schon gehacktes Radar nicht.
func _on_hq_status(key: String, what: String, faction_squads) -> void:
	var state: Dictionary = faction_squads.hq_state(key)
	var short: String = faction_squads.short_name(key)
	var cut_now: bool = str(state.get("cut_reason", "")) == what
	var tail := " – NO MORE REINFORCEMENTS" if cut_now else ""
	match what:
		"radar_hacked":
			post_for(null, "%s: RADAR HACKED%s" % [short, tail], COL_SUPPLY, SUPPLY_TIME)   # Weltmeldung: alle (Stufe 3)
		"radar_destroyed":
			post_for(null, "%s: RADAR DESTROYED%s" % [short, tail], COL_SUPPLY, SUPPLY_TIME)
		"hq_destroyed":
			post_for(null, "%s DESTROYED%s" % [short, tail], COL_SUPPLY, SUPPLY_TIME)


func setup(squad, notoriety, npc_combat, sound_effects) -> void:
	_squad = squad
	_notoriety = notoriety
	_sfx = sound_effects
	notoriety.stage_changed.connect(_on_stage_changed)
	# Polizei-Scan (notoriety.police_scan): erkannt = rot, sauber = ruhiges Blau – so sieht man, was der
	# Molecular Dissolver wert ist
	if notoriety.has_signal("check_fled"):
		notoriety.check_fled.connect(func(agent, source: String) -> void:
			post_for(agent, "AGENT %d FLED A %s CHECK" % [agent.number, source], Notoriety.stage_color(1)))
	notoriety.scan_result.connect(func(agent, source: String, identified: bool) -> void:
		if identified:
			post_for(agent, "%s SCAN: AGENT %d IDENTIFIED" % [source, agent.number], Notoriety.stage_color(3))
		else:
			post_for(agent, "%s SCAN: AGENT %d – NO WEAPON FOUND" % [source, agent.number], Color(0.45, 0.7, 1.0)))
	if npc_combat != null:
		npc_combat.warning_given.connect(func(_person, agent) -> void:
			post_for(agent, "POLICE TO AGENT %d: DROP IT!" % agent.number, COL_WARN))
		npc_combat.engaged.connect(_on_engaged)


func post(text: String, color: Color, seconds := MESSAGE_TIME) -> void:
	if text == "":
		return   # Multiplayer Stufe 3 (2026-11-18): ein reiner Ton (post_for/TOAST mit leerem Text) zeichnet keine leere Zeile
	for message in _messages:
		if message["text"] == text:
			message["time"] = maxf(float(message["time"]), seconds)  # gleiche Meldung nur auffrischen
			return
	_messages.push_front({"text": text, "color": color, "time": seconds})
	if _messages.size() > MAX_MESSAGES:
		_messages.pop_back()


## MELDUNG FÜR EINEN SPIELER (Multiplayer Stufe 3, 2026-11-18; VERTRAG mp3 Abschnitt 5): Eine Meldung (Banner, Rückmelde-Ton)
## gehört dem Spieler, dessen Agent oder Gefolgsmann sie betrifft; Weltmeldungen (subject null) gehören allen. Ziel aus
## player_of_subject. Ziel lokal oder alle → post (+ Ton sound_effects.play(sound), falls sound nicht leer; Text leer = nur Ton).
## Beim Host (net_bus gesetzt) und fremdem Ziel → net_bus.toast(Ziel, …) – der Host sieht/hört sie dann NICHT; Ziel alle →
## zusätzlich toast(0, …) an alle Mitspieler. Fremdes Ziel ohne Bus (Mitspieler, Treiber ohne Netz): still.
## Einzelspieler: alle Agenten gehören Spieler 1 = LOCAL_PLAYER → genau post(text, color, seconds) (+ Ton).
func post_for(subject, text: String, color: Color, seconds := MESSAGE_TIME, sound := "") -> void:
	var target := player_of_subject(subject)
	if target == 0 or target == Squads.LOCAL_PLAYER:
		post(text, color, seconds)
		if sound != "" and _sfx != null:
			_sfx.play(sound)
	if net_bus != null and target != Squads.LOCAL_PLAYER:
		net_bus.call("toast", target, text, color, seconds, sound)


## Besitzer einer Meldung (Multiplayer Stufe 3, 2026-11-18): Agent → owner_player; Gefolgsmann → owner_player seines persuaded_by;
## int → dieser Spieler; Array (Gruppe eines Befehls, agents-Parameter der Aufträge) → Besitzer des ersten gültigen Mitglieds,
## leer = lokaler Spieler (die Auswahl, null-Gruppe der Hüllen); null, Passanten, Maschinen, Ungültiges → 0 = alle.
static func player_of_subject(subject) -> int:
	if subject == null:
		return 0
	if typeof(subject) == TYPE_INT:
		return int(subject)
	if typeof(subject) == TYPE_ARRAY:
		for member: Variant in subject:
			if typeof(member) == TYPE_OBJECT and is_instance_valid(member):
				return player_of_subject(member)
		return Squads.LOCAL_PLAYER
	if typeof(subject) != TYPE_OBJECT or not is_instance_valid(subject):
		return 0
	var owner: Variant = (subject as Object).get("owner_player")
	if owner != null:
		return int(owner)
	var lead: Variant = (subject as Object).get("persuaded_by")
	if lead != null and typeof(lead) == TYPE_OBJECT and is_instance_valid(lead):
		var lead_owner: Variant = (lead as Object).get("owner_player")
		return int(lead_owner) if lead_owner != null else Squads.LOCAL_PLAYER
	return 0


func _on_stage_changed(agent, stage: int) -> void:
	var up: bool = stage > int(agent.get_meta("notoriety_shown", 0))
	agent.set_meta("notoriety_shown", stage)
	var color := Notoriety.stage_color(stage)
	var text := ""
	match stage:
		0:
			text = "AGENT %d IS UNNOTICED AGAIN" % agent.number
		1:
			text = "AGENT %d HAS BEEN NOTICED" % agent.number if up else "MANHUNT FOR AGENT %d CALLED OFF" % agent.number
			if up:
				text += _seen_suffix(agent)
		2:
			text = "MANHUNT: AGENT %d IS WANTED" % agent.number if up else "AGENT %d: BACK DOWN TO WANTED" % agent.number
			# Ein Polizist sah ihn eine Leiche schleifen (notoriety.seen_hauling): Das macht gleich GESUCHT – der Grund gehört
			# dann hierher, sonst stünde er nirgends. Die übrigen Gründe heben nur bis VERDÄCHTIG und bleiben dort.
			# Ebenso beim Anheften einer Bombe gesehen (notoriety.seen_planting, Nutzer 2026-10-19: „sobald man mich erwischt wie
			# ich die trigger bomb irgendwo dran mache, geht ne fahndung raus“) – „… – SEEN PLANTING A BOMB“.
			if up and _notoriety != null and _notoriety.has_method("reason") \
					and String(_notoriety.reason(agent)) in ["haul", "bomb"]:
				text += _seen_suffix(agent)
		3:
			text = "LIMIT EXCEEDED – AGENT %d IS MOST WANTED" % agent.number
	# Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten (post_for). Einzelspieler wie bisher: erst die Zeile, dann
	# derselbe eine pick_random-Ton (gleiche Zufallszahl an derselben Bedingung).
	var sound := ""
	if up and stage >= 2 and _sfx != null:
		sound = Config.SFX_POLICE.pick_random()
	post_for(agent, text, color, MESSAGE_TIME, sound)


## Warum aufgefallen? GESEHEN = VERDÄCHTIG (notoriety.seen_floor, Wünsche 2026-10-11): Hat ein Augenzeuge den Agenten
## beim Aufheben einer Waffe oder beim Angriff gesehen, steht das hinten an derselben Zeile – keine zweite Meldung, kein
## neues Element. notoriety.reason() gilt nur während stage_changed, also genau jetzt.
func _seen_suffix(agent) -> String:
	if _notoriety == null or not _notoriety.has_method("reason"):
		return ""
	match String(_notoriety.reason(agent)):
		"pickup":
			return " – SEEN TAKING A WEAPON"
		"attack":
			return " – SEEN ATTACKING"
		"drawn":
			return " – SEEN DRAWING A WEAPON"
		"together":
			return " – SEEN WITH A SUSPECT"
		"haul":
			return " – SEEN DRAGGING A BODY"   # corpse_haul.gd: Leiche geschleift oder geworfen (notoriety.seen_hauling)
		"sabotage":
			return " – SEEN TAMPERING WITH POWER"   # power_orders.gd: am Stromkasten abgeschaltet/repariert (Nutzer 2026-10-13)
		"bomb":
			return " – SEEN PLANTING A BOMB"   # remote_bombs.gd: Remote Explosive angeheftet (Nutzer 2026-10-19)
	return ""


func _on_engaged(attacker, agent) -> void:
	if not agent.has_method("set_disguised"):
		return
	var now := Time.get_ticks_msec()
	if now - int(_attack_ms.get(agent, -100000)) < 8000:
		return
	_attack_ms[agent] = now
	var who := "PATROL CAR" if attacker.get("role") == null else _role_name(attacker.role)
	post_for(agent, "%s OPENS FIRE ON AGENT %d" % [who, agent.number], COL_ATTACK)


static func _role_name(role: String) -> String:
	match role:
		Config.ROLE_POLICE:
			return "POLICE"
		Config.ROLE_PUNK:
			return "UNGUIDED"
		Config.ROLE_SOLDIER:
			return "MILITIA"
		Config.ROLE_ZEALOT, Config.ROLE_PRIEST:
			return "CHURCH OF THE NEW EPOCH"
		Config.ROLE_RIVAL_AGENT:
			return "RIVAL AGENT"
	return "ARMED HOSTILE"


func _process(delta: float) -> void:
	for message in _messages.duplicate():
		message["time"] -= delta
		if message["time"] <= 0.0:
			_messages.erase(message)
	queue_redraw()


func _draw() -> void:
	if _notoriety == null:
		return
	var font := get_theme_default_font()
	var y := TOP
	# Dauerhafte Warnung, solange ein Agent über dem Limit ist
	var over: Array[String] = []
	for agent in _squad.agents:
		if agent.is_alive() and _notoriety.stage(agent) >= 3:
			over.append(str(agent.number))
	if not over.is_empty():
		var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.9) < 0.6
		var text := "!! MOST WANTED – AGENT %s – ALL ARMED UNITS SHOOT ON SIGHT !!" % ", ".join(over)
		_draw_line(font, text, y, Notoriety.stage_color(3) if blink else Notoriety.stage_color(3).darkened(0.45), true)
		y += LINE_HEIGHT + 4.0
	for message in _messages:
		var alpha := clampf(float(message["time"]) / 0.6, 0.0, 1.0)
		var color: Color = message["color"]
		color.a = alpha
		_draw_line(font, message["text"], y, color, false)
		y += LINE_HEIGHT


func _draw_line(font: Font, text: String, y: float, color: Color, boxed: bool) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var x := (size.x - width) / 2.0
	var box := Rect2(x - 10.0, y - 2.0, width + 20.0, LINE_HEIGHT)
	draw_rect(box, Color(0.03, 0.01, 0.05, 0.75 * color.a))
	if boxed:
		draw_rect(box, color, false, 2.0)
	draw_string_outline(font, Vector2(x, y + 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color(0, 0, 0, color.a))
	draw_string(font, Vector2(x, y + 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


# ==============================================================================
#  Versus 0.9 (E1) Nacharbeit (2026-11-22): MELDUNGEN UNTER DIE WERTUNG (Befund B2, Bild e1/gefecht.png)
# ==============================================================================
## Im Versus stehen oben in der Mitte Wertungs- und Serienzeile (net_hud VersusLabel ab VERSUS_TOP 96) und in den ersten Sekunden die
## Regelkarte – genau dort, wo die Meldungen ab TOP 86 beginnen; „AGENT 1 UNDER FIRE“ lag auf „P1 4 – 3 P2 · 04:53“. net_hud meldet
## über vs_below die Unterkante dieser Zeilen (Bildkoordinaten, Luft schon eingerechnet): Die GANZE Fläche gleitet so weit nach
## unten, dass der Kasten der ersten Zeile (y − 2) dort beginnt. y < 0 = zurück auf die Lage des Einzelspielers.
## Nur net_hud ruft das, nur im Versus – _draw und _process bleiben wörtlich (Einzelspieler: kein Code je Bild, Lage unverändert).
const VS_SLIDE_S := 0.25
var _vs_slide: Tween = null


func vs_below(y: float) -> void:
	var dy := maxf(0.0, y - (TOP - 2.0)) if y >= 0.0 else 0.0
	if _vs_slide != null and _vs_slide.is_valid():
		_vs_slide.kill()
	_vs_slide = create_tween().set_parallel(true)
	_vs_slide.tween_property(self, "offset_top", dy, VS_SLIDE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_vs_slide.tween_property(self, "offset_bottom", dy, VS_SLIDE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
