extends Control
## agent_panel.gd – Ein Agenten-Panel der oberen Leiste: Nummer, Lebensbalken, Waffen-Symbol.
## Klick wählt den Agenten aus, Shift+Klick nimmt ihn zur Auswahl hinzu. Komplett per _draw().
## Das Waffen-Symbol stammt aus assets/ui/weapons/, die Beschreibung erscheint als Tooltip.
## Klick auf die Waffen-Kachel öffnet das INVENTAR des Agenten (weapon_picker.gd – seit 2026-10-12 ein Fenster wie bei Diablo 2:
## links der Körper, rechts das Raster; es steht mitten im Bild, die Lage der Kachel braucht es nicht mehr),
## Rechtsklick steckt die Waffe weg bzw. zieht sie wieder.
## Unter dem Lebensbalken: Aufmerksamkeit (notoriety.gd) in der Farbe der Stufe, mit Markierung am Limit, und darunter
## die Ausdauer (walker.stamina, grün, wird beim Rennen leer und färbt sich dabei orange).
## Rechts neben der Waffen-Kachel sitzt je Medikit-Art, die der Agent trägt, ein Knopf (Kreuz + Ladungen): Klick benutzt SOFORT
## eine Ladung (combat.use_medikit). Medikits sind keine Waffen mehr und stehen nicht im Waffenmenü (weapons.gd "item").
## Ganz außen je MISSIONSGEGENSTAND, den der Agent trägt (agent.cargo, cargo.gd – Nutzer 2026-10-12: „einen Koffer aus einer Zentrale
## stehlen und zu einem Punkt bringen“), ein Kärtchen mit Koffer-Sinnbild und Kurzname: Klick legt ihn ab (weapon_drops.drop_cargo).
## OPERATION (Nutzer 2026-10-12: „Das Einbauen der Teile dauert, ungefähr 2 Minuten pro Teil“ – „in der Zeit kann ich den Agent nicht
## mehr steuern“): Liegt der Agent im Cyber Lab auf dem Tisch (agent.in_surgery / surgery_info), zeigt die Waffenkachel statt Waffe und
## Munition „SURGERY m:ss“ in Cyan mit einem Fortschrittsstreifen; neu gezeichnet wird einmal je Sekunde. Rechtsklick (wegstecken /
## ziehen) tut dann nichts, Klick öffnet weiter das Inventar (dort läuft die Operation mit).
## BEFEHLE (Multiplayer Stufe 0, 2026-11-17): Was die Kachel am Agenten ändert (Waffe ziehen/wegstecken, Medikit, Koffer ablegen,
## Haltung), geht als Befehl (command.gd) mit GENAU diesem Agenten – bei der Haltung mit Shift mit allen Ausgewählten (F_ALL) – über
## Commands.execute an verbs_agent.gd. Ton und Neuzeichnen bleiben hier; die Auswahl (Klick auf die Kachel) bleibt reine Anzeige.

const Agent = preload("res://scripts/characters/agent.gd")
const Command = preload("res://scripts/net/command.gd")
const Squads = preload("res://scripts/net/squads.gd")
const VerbsAgent = preload("res://scripts/net/verbs_agent.gd")
const Squad = preload("res://scripts/characters/squad.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const WeaponPicker = preload("res://scripts/ui/weapon_picker.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const TargetInfo = preload("res://scripts/ui/target_info.gd")   # Koffer-Sinnbild (draw_cargo_icon) und seine Farbe
const AgentStance = preload("res://scripts/combat/agent_stance.gd")   # Zonen und Namen des Aggressions-Reglers

const Chrome = preload("res://scripts/ui/sw_chrome.gd")
const Config = preload("res://scripts/config.gd")
const GameRules = preload("res://scripts/data/game_rules.gd")   # EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE – Heilwert am Medikit-Knopf

## Aufteilung einer Kachel (Anteile der Kachelhöhe). Oben die Lebensanzeige als eigene Platte, darunter
## die Reihe aus Nummernkachel und Waffenkachel – genau die zwei Etagen des Vorbilds.
const TOP_SHARE := 0.44          # Höhe der oberen Platte (Leben, Aufmerksamkeit und Ausdauer übereinander)
const ROW_GAP := 3.0             # Luft zwischen den beiden Etagen
const CHIP_SHARE := 0.22         # Breite der Nummernkachel, höchstens dieser Anteil der Kachelbreite
const PAD := 7.0                 # Rand der Balken in der oberen Platte
const HEALTH_H := 9.0
const ATTENTION_H := 4.0
const STAMINA_H := 4.0
## AGGRESSIONS-REGLER (Nutzer 2026-11-10: „über seiner Waffenauswahl“): Streifen zwischen oberer Platte und Waffenkachel. Links Cyan
## (DEFENSIVE), Mitte ruhiges Grau (NEUTRAL – nie selbst), rechts Orange bis Rot (ASSERTIVE, ab STANCE_ALL_ARMED AGGRESSIVE).
const STANCE_H := 9.0
const STANCE_KNOB_W := 6.0
const STANCE_HIT_PAD := 3.0          # so viel über und unter dem Streifen zählt der Griff noch
const COL_STANCE_LEFT := Color(0.25, 0.88, 1.0)
const COL_STANCE_MID := Color(0.30, 0.31, 0.40)
const COL_STANCE_RIGHT := Color(1.0, 0.55, 0.15)
const COL_STANCE_ALL := Color(1.0, 0.18, 0.12)
const RELOAD_H := 3.0
const MED_GAP := 4.0             # Luft zwischen Waffenkachel und Medikit-Knöpfen (und zwischen ihnen)
const MED_WIDTH := 1.15          # Breite eines Medikit-Knopfs als Vielfaches der Zeilenhöhe (Kreuz links, Ladungen rechts)
const MED_MIN_WEAPON_W := 64.0   # so breit bleibt die Waffenkachel mindestens – schmale Leisten zeigen weniger Knöpfe
## Kärtchen eines Missionsgegenstands: schmal so breit wie ein Medikit-Knopf (nur das Sinnbild), mit Platz daneben auch der Kurzname
const CARGO_FONT := 10
const CARGO_ICON := Vector2(0.62, 0.42)   # Feld des Sinnbilds als Anteil der Zeilenhöhe (breit wie ein liegender Koffer)
const CARGO_PAD := 7.0                    # Rand links und rechts im breiten Kärtchen
const COL_CARGO := TargetInfo.COL_CARGO   # Mint wie der Aufheben-Zeiger und die Fundstück-Tafel

const COL_ICON_HOLSTERED := Color(0.38, 0.72, 0.83)   # weggesteckt: dasselbe Cyan, stark gedämpft
const COL_ICON_DEAD := Color(0.30, 0.30, 0.35)
const COL_AMMO := Color(0.80, 0.88, 1.0)
const COL_AMMO_LOW := Color(1.0, 0.65, 0.2)      # weniger als ein Magazin im Vorrat
const COL_AMMO_EMPTY := Color(1.0, 0.30, 0.25)
const COL_RELOAD := Color(1.0, 0.80, 0.25)
const COL_HEAT_HOT := Color(1.0, 0.45, 0.2)      # Schriftfarbe bei OVERHEATED
const COL_DEAD := Color(0.38, 0.38, 0.44)
const COL_STAMINA := Color(0.50, 0.92, 0.28)     # Ausdauer: Limettengrün – Rot ist das Leben, die Aufmerksamkeit hat ihre Stufenfarben
const COL_STAMINA_LOW := Color(1.0, 0.65, 0.2)   # fast leer: dasselbe Orange wie "wenig Munition"
const STAMINA_LOW := 0.25                        # darunter färbt sich der Streifen
const AMMO_FONT := 11
## Operation: dasselbe Cyan wie im Inventar (weapon_picker.gd COL_SURGERY); Schrift klein wie die Zustände der Kachel
const COL_SURGERY := Color(0.4, 0.95, 1.0)
const SURGERY_FONT := 10
## Dauer einer Operation, falls surgery_info keine nennt (cyber_labs.gd SURGERY_SECONDS)
const SURGERY_FALLBACK := 120.0

const Notoriety = preload("res://scripts/combat/notoriety.gd")

## Kampfsystem (combat.gd); ohne es gibt es keine Munitionsanzeige. Wird wie notoriety nachgereicht.
var combat:
	set(value):
		combat = value
		queue_redraw()

## Aufmerksamkeit (Notoriety); ohne sie wird kein Balken gezeichnet
var notoriety:
	set(value):
		notoriety = value
		queue_redraw()
var _shown_level := -1.0
var _shown_stage := -1
var _shown_blink := false  # Blinkphase des Aufmerksamkeitsstreifens beim letzten Zeichnen (ab GESUCHT)
var _shown_weapon := ""   # zuletzt gezeichneter Waffenzustand (Munition, Hitze, Nachladen)
## Munitionszähler höchstens so oft neu zeichnen: Die Minigun schießt 16-mal je Sekunde, und jedes Zeichnen einer
## Kachel kostet gemessen ~0,5 ms (abgerundete Platten mit eigener Kreisrechnung).
const WEAPON_REDRAW_MS := 90
var _weapon_pending := false
var _weapon_drawn_ms := 0


var _agent: Agent
var _squad: Squad
var _hover := false
var _icon: Texture2D
var _screen := TextureRect.new()
# Der Bildhintergrund der alten Symbole darf die dunkle HUD-Fläche nicht übermalen.
# Vier Proben im Pixel halten auch dünne Konturen beim Verkleinern zusammen.
static var _symbol_material: ShaderMaterial
const SYMBOL_SHADER := """
shader_type canvas_item;
render_mode unshaded;
varying vec4 tint;
void vertex() { tint = COLOR; }
float line_at(vec4 t) {
	return smoothstep(0.26, 0.62, t.g) * t.a;
}
void fragment() {
	vec2 d = 0.25 * fwidth(UV);
	vec2 e = vec2(d.x, -d.y);
	float mask = (line_at(texture(TEXTURE, UV+d)) + line_at(texture(TEXTURE, UV-d)) + line_at(texture(TEXTURE, UV+e)) + line_at(texture(TEXTURE, UV-e))) * 0.25;
	COLOR = vec4(tint.rgb, tint.a * min(1.0, mask * 1.65));
}
"""
var _picker: WeaponPicker
var _weapon_rect := Rect2()  # klickbarer Bereich von Symbol + Name (in _draw berechnet)
var _med_rects: Array = []   # Medikit-Knöpfe als [Geräte-ID, Rect2] (in _draw berechnet)
var _med_hover := ""         # Geräte-ID des Knopfs unter der Maus, "" = keiner
var _cargo_rects: Array = [] # Missionsgegenstände als [Index in agent.cargo, Rect2] (in _draw berechnet)
var _cargo_hover := -1       # Index des Kärtchens unter der Maus, -1 = keins
var _cargo_polled := false   # Figur ohne Signal cargo_changed: die Anzahl läuft im Änderungsvergleich von _process mit
var _shown_stamina := -1     # Ausdauer beim letzten Zeichnen, auf 2 % gerundet
var _shown_riding := false   # sitzt im Fahrzeug (für Tooltip und Neuzeichnen)
var _shown_surgery := -1     # Restsekunden der Operation beim letzten Zeichnen (aufgerundet), -1 = keine
var _stance_rect := Rect2()  # Aggressions-Regler (in _draw berechnet)
var _stance_drag := false    # wird gerade gezogen
var _shown_stance_active := false   # handelte der Agent beim letzten Zeichnen von selbst (Knauf glimmt)


## Wird die Kachel gerade mit der linken Maustaste GEHALTEN? Dann verfolgt die Kamera diesen Agenten,
## solange sie unten bleibt (main._follow_target). Godot schickt das Loslassen an dieselbe Kachel, die den
## Druck bekommen hat – verlässt die Maus dabei das Fenster, räumt main die Markierung auf.
var held := false


## Der Agent dieser Kachel, wenn sie gerade gehalten wird – sonst null.
func held_agent() -> Agent:
	return _agent if held and _agent.is_alive() else null


func setup(agent: Agent, squad: Squad, picker: WeaponPicker = null) -> void:
	_picker = picker
	_agent = agent
	_squad = squad
	name = "AgentPanel_%d" % agent.number
	custom_minimum_size = Vector2(150.0, 78.0)   # mit Aggressions-Regler (agent_bar.BAR_HEIGHT 90)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # Pixel-Symbole scharf skalieren
	if _symbol_material == null:
		_symbol_material = ShaderMaterial.new()
		_symbol_material.shader = Shader.new()
		_symbol_material.shader.code = SYMBOL_SHADER
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.material = _symbol_material
	add_child(_screen)
	_update_weapon()
	agent.weapon_changed.connect(_update_weapon)
	agent.health_changed.connect(queue_redraw)
	# Missionsgegenstand aufgehoben, abgelegt, beim Tod verloren: Das Signal sagt es der Kachel sofort (über den Namen verbunden –
	# fehlt es, zählt _process die Gegenstände im selben Vergleich wie Munition und Medikits)
	if agent.has_signal("cargo_changed"):
		agent.connect("cargo_changed", _on_cargo_changed)
	else:
		_cargo_polled = true
	squad.selection_changed.connect(queue_redraw)
	if agent.has_signal("stance_changed"):
		agent.connect("stance_changed", queue_redraw)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _update_weapon() -> void:
	# Leere Hand: kein Symbol, dafür das Wort UNARMED (siehe _draw).
	_icon = null if _agent.weapon_name == "" else TextureLoader.load_texture(Weapons.icon_path(_agent.weapon_name))
	_screen.texture = _icon
	if _agent.weapon_name == "":
		tooltip_text = "Unarmed\n(Click: inventory)"
		queue_redraw()
		return
	tooltip_text = "%s\n%s\n(Click: inventory, Right-click: holster/draw)" % [Weapons.display_name(_agent.weapon_name), Weapons.description(_agent.weapon_name)]
	if _shown_riding:
		tooltip_text += "\nIn vehicle (click the car: exit)"
	queue_redraw()


func _process(_delta: float) -> void:
	var riding: bool = _agent.in_vehicle != null
	if riding != _shown_riding:
		_shown_riding = riding
		_update_weapon()
	# Operation: einmal je Sekunde (die Restzeit steht in ganzen Sekunden da) – und sofort bei Beginn und Ende
	var surgery := _surgery_info()
	var surgery_mark := -1
	if not surgery.is_empty():
		surgery_mark = maxi(ceili(float(surgery.get("left", 0.0))), 0)
	if surgery_mark != _shown_surgery:
		_shown_surgery = surgery_mark
		queue_redraw()
	# Munition, Nachladen und Hitze ändern sich laufend. Neu gezeichnet wird trotzdem nur, wenn sich am
	# BILD etwas ändert: der Zähler bei jedem Schuss, die Balken in groben Stufen. Sonst liefe die Leiste
	# im Gefecht mit 60 Hz durch vier Panels.
	if _agent.is_alive():
		# Ausdauer ändert sich nur im 0,5-s-Takt der Figur (walker._vitals_refresh) und nur beim Rennen/Erholen
		var stamina := roundi(_agent.stamina * 50.0)
		if stamina != _shown_stamina:
			_shown_stamina = stamina
			queue_redraw()
	if combat != null and _agent.is_alive():
		var state: Dictionary = combat.weapon_state(_agent)
		var mark := "%d/%d/%d/%d/%s/%s" % [int(state["mag"]), int(state["reserve"]),
			roundi(float(state["heat"]) * 12.0), roundi(float(state["reloading"]) * 10.0),
			str(state["overheated"]), str(state.get("armed_bomb", false))]
		# Medikit-Knöpfe: Ladungen und "jetzt benutzbar" (Leben, Pause) gehören zum Bild wie die Munition
		for item_id: String in Weapons.items():
			mark += "/%d%d" % [combat.item_count(_agent, item_id), 1 if combat.can_use_medikit(_agent, item_id) else 0]
		if _cargo_polled:
			mark += "/c%d" % _cargo().size()
		if _agent.has_meta(&"vs_warn"): mark += "/w" + _vs_warn_text()   # Versus 0.9 (E1) (2026-11-22): Kachel-Warnung (combat_marks)
		if _agent.has_meta(&"under_fire"): mark += "/u%d" % (1 if _under_fire() else 0)   # EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE
		if mark != _shown_weapon:
			_shown_weapon = mark
			_weapon_pending = true
	if _weapon_pending and Time.get_ticks_msec() - _weapon_drawn_ms >= WEAPON_REDRAW_MS:
		_weapon_pending = false
		_weapon_drawn_ms = Time.get_ticks_msec()
		queue_redraw()
	# Aggressions-Regler: Der Knauf glimmt, solange der Agent von selbst handelt (agent_stance.active)
	var acting := false
	if combat != null and _agent.is_alive():
		var brain = combat.get("stance")
		acting = brain != null and bool(brain.active(_agent))
	if acting != _shown_stance_active:
		_shown_stance_active = acting
		queue_redraw()
	if notoriety == null:
		return
	var level: float = notoriety.level(_agent)
	var stage: int = notoriety.stage(_agent)
	# Neu zeichnen, wenn sich der Wert sichtbar ändert – ab GESUCHT nur, wenn das Blinken umschlägt (dieselbe
	# Rechnung wie in _draw_attention). Vorher zeichnete jede gesuchte Kachel in JEDEM Bild neu: gemessen bis
	# 3,8 Kacheln je Bild, 2 ms – und ein toter Agent bleibt für den Rest der Sitzung gesucht.
	var blink := stage >= 2 and _agent.is_alive() and fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.5
	if absf(level - _shown_level) > 0.25 or stage != _shown_stage or blink != _shown_blink:
		_shown_level = level
		_shown_stage = stage
		_shown_blink = blink
		queue_redraw()


func _set_hover(value: bool) -> void:
	_hover = value
	if not value:
		_med_hover = ""
		_cargo_hover = -1
	queue_redraw()


func _on_cargo_changed() -> void:
	_cargo_hover = -1   # die Kärtchen rücken neu – der alte Index zeigte womöglich schon auf ein anderes
	queue_redraw()


## Die laufende Operation des Agenten (agent.surgery_info: {"part", "level", "left", "total"}) – {} = keine. Über has_method/call:
## Die Kachel zeichnet auch für eine Fassung von agent.gd ohne Operationen (dann nie eine).
func _surgery_info() -> Dictionary:
	if not _agent.is_alive() or not _agent.has_method("surgery_info"):
		return {}
	if _agent.has_method("in_surgery") and not bool(_agent.call("in_surgery")):
		return {}
	var info: Variant = _agent.call("surgery_info")
	if not (info is Dictionary) or String((info as Dictionary).get("part", "")) == "":
		return {}
	return info


## Sekunden als m:ss ("2:00", "0:07"), aufgerundet – dieselbe Schreibweise wie im Inventar.
static func _clock(seconds: float) -> String:
	var s := maxi(ceili(seconds), 0)
	return "%d:%02d" % [floori(float(s) / 60.0), s % 60]


## Was der Agent an Missionsgegenständen trägt (agent.cargo, je {"id", "tag"}), sonst []. Über get(): Die Kachel zeichnet auch für eine
## Figur ohne dieses Feld, dann eben ohne Kärtchen.
func _cargo() -> Array:
	var carried: Variant = _agent.get("cargo")
	if carried is Array:
		return carried
	return []


## Kann der Agent gerade etwas hinlegen? Lebend, auf den Beinen, nicht im Fahrzeug – sonst ist sein Kärtchen gedämpft und leuchtet
## unter der Maus nicht auf (weapon_drops.drop_cargo lehnt dann ohnehin ab).
func _can_put_down() -> bool:
	return _agent.is_alive() and not _agent.is_down and _agent.in_vehicle == null


## Welcher Medikit-Knopf liegt unter diesem Punkt (Kachelkoordinaten)? "" = keiner.
func _med_at(point: Vector2) -> String:
	for entry: Array in _med_rects:
		if (entry[1] as Rect2).has_point(point):
			return String(entry[0])
	return ""


## Welches Kärtchen eines Missionsgegenstands liegt unter diesem Punkt? Index in agent.cargo, -1 = keins.
func _cargo_at(point: Vector2) -> int:
	for entry: Array in _cargo_rects:
		if (entry[1] as Rect2).has_point(point):
			return int(entry[0])
	return -1


## Tooltip je Bereich: über einem Medikit-Knopf dessen Beschreibung, über einem Missionsgegenstand dessen, sonst der Text der
## Kachel (_update_weapon).
func _get_tooltip(at_position: Vector2) -> String:
	if _stance_hit(at_position):
		return _stance_tooltip()
	var cargo_index := _cargo_at(at_position)
	var carried := _cargo()
	if cargo_index >= 0 and cargo_index < carried.size():
		var cargo_id := String((carried[cargo_index] as Dictionary).get("id", ""))
		var hint := "(In vehicle – get out to put it down)" if _agent.in_vehicle != null else "(Click: put it down)"
		return "%s – mission item\n%s\n%s" % [Cargo.display_name(cargo_id), Cargo.description(cargo_id), hint]
	var item_id := _med_at(at_position)
	if item_id == "":
		var surgery := _surgery_info()
		if not surgery.is_empty():
			return "Surgery in a Cyber Lab – %s left\nThe agent is sedated and can't be controlled until it is done.\n(Click: inventory)" \
				% _clock(float(surgery.get("left", 0.0)))
		return tooltip_text
	var count: int = combat.item_count(_agent, item_id) if combat != null else 0
	var text := "%s  x%d\n%s" % [Weapons.display_name(item_id), count, Weapons.description(item_id)]
	if item_id == "auto_medikit":
		text += "\nFires on its own below %d health." % int(Config.AUTO_MEDIKIT_BELOW)
	if item_id == "medikit" and _fire_medikit():   # EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE
		text += "\nUnder fire – heals %d, then a %.1f s pause." % [int(GameRules.MEDIKIT_UNDER_FIRE_HEAL),
			float(GameRules.MEDIKIT_UNDER_FIRE_PAUSE_S)]
	if count <= 0:
		text += "\n(No charges left)"
	elif _agent.health >= _agent.max_health:
		text += "\n(Click: use one – health is full)"
	else:
		text += "\n(Click: use one now)"
	return text


func _gui_input(event: InputEvent) -> void:
	# AGGRESSIONS-REGLER zuerst: Ziehen, Mausrad, Rechtsklick auf dem Streifen – ohne Auswahl, ohne Kamera, ohne Inventar
	if _stance_input(event):
		accept_event()
		return
	if event is InputEventMouseMotion:
		var over := _med_at(event.position)
		var over_cargo := _cargo_at(event.position)
		if over != _med_hover or over_cargo != _cargo_hover:
			_med_hover = over
			_cargo_hover = over_cargo
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _agent.is_alive() and _weapon_rect.has_point(event.position):
			# Während einer Operation nicht: er liegt betäubt auf dem Tisch (Nutzer 2026-10-12: „nicht mehr steuern“)
			if _surgery_info().is_empty():
				_order(Command.AGENT_DRAW, not _agent.weapon_drawn)
				if _picker != null:
					_picker.play_handling_sound(_agent.weapon_drawn)
			accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			held = false
			return
		var cargo_index := _cargo_at(event.position)
		if cargo_index >= 0:
			# Kärtchen eines Missionsgegenstands: ablegen – Hocke, vor die Füße, Banner (weapon_drops.drop_cargo, läuft als Coroutine
			# weiter). Wie beim Medikit-Knopf ohne den Agenten zu wählen und ohne Kamera.
			var drops = combat.weapon_drops if combat != null else null
			if drops != null and _agent.is_alive():
				_order(Command.DROP_CARGO, cargo_index)
			accept_event()
			return
		var item_id := _med_at(event.position)
		if item_id != "":
			# Medikit-Knopf: sofort eine Ladung verbrauchen – ohne den Agenten zu wählen, ohne Kamera, ohne Waffe zu berühren
			if combat != null and _agent.is_alive():
				_order(Command.MEDIKIT, item_id)
			accept_event()
			return
		if _picker != null and _agent.is_alive() and _weapon_rect.has_point(event.position):
			# Inventar (mitten im Bild); ein zweiter Klick auf die Kachel landet auf dem Fenster daneben und schließt es
			_picker.open(_agent, get_global_rect())
		else:
			_squad.select(_agent.number - 1, event.shift_pressed)
			held = true   # gehalten = die Kamera bleibt an ihm dran
		accept_event()


func _draw() -> void:
	_screen.visible = false
	var w := size.x
	var h := size.y
	var alive := _agent.is_alive()
	var selected := _agent.selected and alive
	var font := get_theme_default_font()
	var state: Dictionary = combat.weapon_state(_agent) if combat != null and alive else {}
	var heat: float = clampf(float(state.get("heat", 0.0)), 0.0, 1.0)

	# Rand und Füllung der Platten. AUSGEWÄHLT heißt heller und cyan umrandet – im Vorbild ist das der
	# einzige Unterschied zwischen den Kacheln, und er reicht völlig, weil er die ganze Kachel betrifft.
	var rim := Chrome.COL_RIM
	var oben := Chrome.COL_PLATE_TOP
	var unten := Chrome.COL_PLATE_BOTTOM
	if not alive:
		rim = Chrome.COL_RIM_DEAD
		oben = Chrome.COL_PLATE_TOP_DEAD
		unten = Chrome.COL_PLATE_BOTTOM_DEAD
	elif selected:
		rim = Chrome.COL_RIM_BRIGHT
		oben = oben.lightened(0.045)
		unten = unten.lightened(0.02)
	if _hover and alive:
		oben = oben.lightened(0.10)
	var rim_width := 1.5 if selected else 1.0

	# --- obere Platte: Lebensbalken, darunter der Aufmerksamkeitsstreifen ----------------
	# Zwischen Platte und unterer Reihe liegt der Aggressions-Regler (STANCE_H) – die Platte teilt sich die Höhe ohne ihn
	var top_h := roundf((h - STANCE_H - ROW_GAP) * TOP_SHARE)
	Chrome.plate(self, Rect2(0.0, 0.0, w, top_h), 5.0, rim, rim_width, oben, unten)
	var bar := Rect2(PAD, 5.0, w - PAD * 2.0, HEALTH_H)
	Chrome.gauge(self, bar, _agent.health / _agent.max_health,
		Chrome.COL_HEALTH if alive else Chrome.COL_TROUGH_DEAD,
		Chrome.COL_TROUGH if alive else Chrome.COL_TROUGH_DEAD.darkened(0.35))
	var strip_y := bar.end.y + 3.0
	if notoriety != null and strip_y + ATTENTION_H < top_h - 1.0:
		_draw_attention(Rect2(PAD, strip_y, bar.size.x, ATTENTION_H), alive, font)
		strip_y += ATTENTION_H + 2.0
	if strip_y + STAMINA_H < top_h - 1.0:
		_draw_stamina(Rect2(PAD, strip_y, bar.size.x, STAMINA_H), alive)

	# --- untere Reihe: Nummernkachel + Waffenkachel + Medikit-Knöpfe ---------------------
	# Darüber der AGGRESSIONS-REGLER (genau über der Waffenkachel); die Nummernkachel reicht über beide Etagen
	var stance_y := top_h + ROW_GAP
	var row_y := stance_y + STANCE_H + ROW_GAP
	var row_h := h - row_y
	var chip_w := minf(row_h * 1.05, w * CHIP_SHARE)
	var chip := Rect2(0.0, stance_y, chip_w, h - stance_y)
	Chrome.plate(self, chip, 5.0, rim, rim_width, oben, unten)
	_stance_rect = Rect2(chip_w + 4.0, stance_y, w - chip_w - 4.0, STANCE_H)
	_draw_stance(_stance_rect, alive)
	# Im Vorbild sitzt hier das Medikit-Kreuz. Bei uns steht die NUMMER darin: Sie ist die Taste, mit der
	# man den Agenten wählt (1–4), und ohne sie wüsste niemand, welche Kachel zu welcher Taste gehört.
	var num_color := Chrome.COL_CYAN
	if not alive:
		num_color = COL_DEAD
	elif not selected:
		num_color = Chrome.COL_CYAN_DIM.lerp(Chrome.COL_CYAN, 0.45)
	var num_size := int(row_h * 0.58)
	draw_string(font, Vector2(chip.position.x, chip.get_center().y + num_size * 0.36), str(_agent.number),
		HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, num_size, num_color)

	# Medikit-Knöpfe rechts neben der Waffenkachel – nur, was der Agent trägt, und nur so viele, wie neben eine Waffenkachel
	# von MED_MIN_WEAPON_W passen. Die Reihenfolge ist die des Katalogs (Medikit vor Auto Medikit), links nach rechts.
	# Ganz außen die Kärtchen der MISSIONSGEGENSTÄNDE. Sie bekommen den Platz ZUERST – der Koffer ist die Mission, ein Medikit nur
	# Ausrüstung –, schmal wie ein Medikit-Knopf; was nach den Medikits übrig bleibt, macht sie breit genug für den Kurznamen.
	var med_w := row_h * MED_WIDTH
	var spare := w - chip.end.x - 4.0 - MED_MIN_WEAPON_W   # Platz neben der kleinsten erlaubten Waffenkachel
	var carried: Array = _cargo() if alive else []
	var cargo_widths: Array[float] = []
	for _entry in carried:
		if spare < med_w + MED_GAP:
			break
		cargo_widths.append(med_w)
		spare -= med_w + MED_GAP
	var med_ids: Array = []
	var med_widths: Array[float] = []   # EIN REGELWERK (E-R) (2026-11-23): je Knopf eine Breite (UNDER FIRE macht „medikit“ breiter)
	if alive:
		for item_id: String in Weapons.items():
			if _agent.carries(item_id) and spare >= med_w + MED_GAP:
				med_ids.append(item_id)
				med_widths.append(med_w)
				spare -= med_w + MED_GAP
	for i in cargo_widths.size():
		var named := _cargo_named_width(carried[i], font, row_h)
		if named - med_w <= spare:
			spare -= named - med_w
			cargo_widths[i] = named
	# EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE (Meta under_fire, VERTRAG 2.4 W6) – der Knopf „medikit“ wird so breit wie
	# „UNDER FIRE – 40“, soweit nach den Koffer-Namen noch Platz ist (sonst schrumpft die Schrift in _draw_medikit_fire)
	var fire_at := med_ids.find("medikit") if _fire_medikit() else -1
	if fire_at >= 0:
		var want := font.get_string_size(_under_fire_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNDER_FIRE_FONT).x \
			+ UNDER_FIRE_PAD * 2.0
		var grow := clampf(want - med_w, 0.0, maxf(spare, 0.0))
		med_widths[fire_at] = med_w + grow
		spare -= grow
	var side_total := 0.0
	for button_w: float in med_widths:
		side_total += button_w + MED_GAP
	for card_w: float in cargo_widths:
		side_total += card_w + MED_GAP
	var wep := Rect2(chip.end.x + 4.0, row_y, w - chip.size.x - 4.0 - side_total, row_h)
	_weapon_rect = wep
	_med_rects.clear()
	var next_x := wep.end.x + MED_GAP
	for i in med_ids.size():
		var button := Rect2(next_x, row_y, med_widths[i], row_h)
		_med_rects.append([med_ids[i], button])
		_draw_medikit(button, med_ids[i], alive, font, rim, oben, unten)
		next_x += med_widths[i] + MED_GAP
	_cargo_rects.clear()
	for i in cargo_widths.size():
		var card := Rect2(next_x, row_y, cargo_widths[i], row_h)
		_cargo_rects.append([i, card])
		_draw_cargo(card, carried[i], i, font, rim, oben, unten)
		next_x += cargo_widths[i] + MED_GAP
	# Hitze färbt die ganze Waffenkachel von blau nach rot, ab gut der Hälfte glüht auch ihr Rand.
	var hot := Color(0.95, 0.20, 0.08, heat * 0.8)
	Chrome.plate(self, wep, 5.0, Chrome.COL_RIM_HOT if heat > 0.55 else rim, rim_width, oben, unten, hot)

	# OPERATION: statt Waffe, Munition und Zustand nur „SURGERY m:ss“ – er kann ohnehin nichts davon benutzen
	var surgery := _surgery_info()   # tot: {}
	if not surgery.is_empty():
		_draw_surgery(wep, surgery, font)
		return

	# --- Inhalt der Waffenkachel: Zustand links, Munition rechts, Symbol dazwischen -------
	var inner := wep.grow(-5.0)
	var mitte := inner.get_center().y
	var links := inner.position.x + 3.0
	var rechts := inner.end.x - 3.0

	var ammo_text := _ammo_text(state)
	if ammo_text != "":
		var ammo_color := COL_AMMO
		if int(state["mag"]) == 0 and int(state["reserve"]) == 0:
			ammo_color = COL_AMMO_EMPTY
		elif int(state["reserve"]) < int(state["mag_size"]):
			ammo_color = COL_AMMO_LOW
		var ammo_w := font.get_string_size(ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, AMMO_FONT).x
		draw_string(font, Vector2(rechts - ammo_w, mitte + 4.0), ammo_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, AMMO_FONT, ammo_color)
		rechts -= ammo_w + 8.0

	# Im Fahrzeug: kleines Auto-Piktogramm (hell beim Fahrer, gedämpft beim Mitfahrer). Flugwagen in ihrer
	# Signaturfarbe und mit Turbinen statt Rädern – dieselbe Farbe wie am Wagen, in der Zielanzeige und auf der Karte.
	if alive and _agent.in_vehicle != null:
		var driving: bool = _agent.in_vehicle.driver == _agent
		var flyer: bool = _agent.in_vehicle.flyer
		var badge: Color = Chrome.COL_RIM_BRIGHT if driving else Chrome.COL_TEXT_DIM
		if flyer:
			badge = Config.SKY_SIGNATURE if driving else Config.SKY_SIGNATURE.darkened(0.45)
		_draw_car_badge(Vector2(links, mitte), badge, flyer)
		links += 18.0

	# KEIN Waffenname – das Symbol sagt schon, welche Waffe es ist. Geschrieben wird nur, was man NICHT
	# sieht: weggesteckt, nachladend, glühend, leer. Der volle Name steht im Tooltip der Kachel.
	var weapon_text := ""
	var status_color := Chrome.COL_TEXT_DIM
	if _agent.weapon_name == "":
		weapon_text = "UNARMED"
	elif not alive:
		weapon_text = ""
	elif bool(state.get("armed_bomb", false)):
		# REMOTE EXPLOSIVE (remote_bombs.gd, 2026-10-19): Eine eigene Bombe haftet scharf – der nächste Rechtsklick zündet sie,
		# auch mit weggestecktem Zünder. Rot wie EMPTY, ein Wort wie die übrigen Zustände.
		weapon_text = "ARMED"
		status_color = COL_AMMO_EMPTY
	elif not _agent.weapon_drawn:
		weapon_text = "HOLSTERED"
	elif bool(state.get("overheated", false)):
		weapon_text = "OVERHEATED"
		status_color = COL_HEAT_HOT
	elif float(state.get("reloading", 0.0)) > 0.0:
		weapon_text = "RELOADING"
		status_color = COL_RELOAD
	elif not state.is_empty() and int(state.get("mag_size", 0)) > 0 and int(state["mag"]) == 0 and int(state["reserve"]) == 0:
		# nur Waffen mit Magazin können leer sein – die Klinge des Molecular Dissolvers hat keins
		weapon_text = "EMPTY"
		status_color = COL_AMMO_EMPTY
	if weapon_text != "":
		draw_string(font, Vector2(links, mitte + 4.0), weapon_text, HORIZONTAL_ALIGNMENT_LEFT,
			maxf(rechts - links, 10.0), 10, status_color)
		links += font.get_string_size(weapon_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0

	# Symbol in den Platz, der zwischen beiden Beschriftungen übrig bleibt – so überlagert sich nie etwas,
	# egal wie breit die Leiste gerade ist.
	if _icon != null and rechts - links > 16.0:
		var frei := Rect2(links, inner.position.y, rechts - links, inner.size.y)
		Chrome.slot(self, frei, 3.0)
		var seiten := float(_icon.get_width()) / float(_icon.get_height())
		var ih := frei.size.y
		var iw := ih * seiten
		if iw > frei.size.x:
			iw = frei.size.x
			ih = iw / seiten
		var tint := Chrome.COL_CYAN
		if not alive:
			tint = COL_ICON_DEAD
		elif not _agent.weapon_drawn:
			tint = COL_ICON_HOLSTERED
		_screen.position = (frei.get_center() - Vector2(iw, ih) * 0.5).round()
		_screen.size = Vector2(iw, ih).round()
		_screen.self_modulate = tint
		_screen.visible = true

	# Nachladen als schmaler Streifen am unteren Rand der Waffenkachel (die Hitze hat schon die Fläche).
	var reloading: float = float(state.get("reloading", 0.0))
	if reloading > 0.0:
		var total: float = maxf(Weapons.reload_time(_agent.weapon_name), 0.01)
		var strip := Rect2(inner.position.x, wep.end.y - RELOAD_H - 3.0, inner.size.x, RELOAD_H)
		Chrome.slot(self, strip, RELOAD_H * 0.5)
		var done: float = clampf(1.0 - reloading / total, 0.0, 1.0)
		if done > 0.01:
			draw_polygon(Chrome.rounded(Rect2(strip.position, Vector2(maxf(strip.size.x * done, RELOAD_H), RELOAD_H)),
				RELOAD_H * 0.5), PackedColorArray([COL_RELOAD]))
	if _agent.has_meta(&"vs_warn"): _draw_vs_warn(wep, font)   # Versus 0.9 (E1) (2026-11-22): roter Warnstreifen (combat_marks)


## Waffenkachel während einer Operation: links ein kleines Kreuz (Cyber Lab), daneben „SURGERY m:ss“ in Cyan, unten ein schmaler
## Streifen, der sich bis zum Ende der Operation füllt – gebaut wie der Nachlade-Streifen.
func _draw_surgery(wep: Rect2, surgery: Dictionary, font: Font) -> void:
	var inner := wep.grow(-5.0)
	var mid := inner.get_center().y
	var arm := clampf(inner.size.y * 0.2, 2.5, 5.0)
	var cross_x := inner.position.x + 3.0 + arm
	Chrome.cross(self, Vector2(cross_x, mid - 1.0), arm, maxf(arm * 0.6, 1.5), COL_SURGERY)
	var left := float(surgery.get("left", 0.0))
	var text := "SURGERY  " + _clock(left)
	var x := cross_x + arm + 6.0
	var room := maxf(inner.end.x - 3.0 - x, 10.0)
	var font_size := SURGERY_FONT
	while font_size > 7 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
	draw_string(font, Vector2(x, mid + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, room, font_size, COL_SURGERY)
	var total := float(surgery.get("total", 0.0))
	if total <= 0.0:
		total = SURGERY_FALLBACK
	var strip := Rect2(inner.position.x, wep.end.y - RELOAD_H - 3.0, inner.size.x, RELOAD_H)
	Chrome.slot(self, strip, RELOAD_H * 0.5)
	var done: float = clampf(1.0 - left / total, 0.0, 1.0)
	if done > 0.01:
		draw_polygon(Chrome.rounded(Rect2(strip.position, Vector2(maxf(strip.size.x * done, RELOAD_H), RELOAD_H)), RELOAD_H * 0.5),
			PackedColorArray([COL_SURGERY]))


## "MAGAZIN·VORRAT" – oder "" für Waffen ohne Magazin (Granaten, Minen: da gibt es nichts zu zählen).
func _ammo_text(state: Dictionary) -> String:
	if state.is_empty() or int(state.get("mag_size", 0)) <= 0:
		return ""
	return "%d·%d" % [int(state["mag"]), int(state["reserve"])]


## Winziges Auto von der Seite (14 x 7 px): Karosserie, Dach, zwei Räder. Mehr Form als Symbol – bei dieser
## Größe erkennt man ein Auto nur an der Dachkontur.
## flyer: statt der Räder zwei breite Turbinen an den Enden, darunter ein Luftspalt – er schwebt.
func _draw_car_badge(center: Vector2, color: Color, flyer := false) -> void:
	var body := Rect2(center.x, center.y - 1.0, 14.0, 4.0)
	draw_rect(body, color)
	draw_rect(Rect2(center.x + 3.0, center.y - 4.0, 7.0, 3.0), color)
	if flyer:
		for offset: float in [-2.0, 13.0]:
			draw_rect(Rect2(center.x + offset, center.y - 2.0, 3.0, 2.0), color)
		draw_rect(Rect2(center.x + 2.0, center.y + 5.0, 10.0, 1.0), Color(color, 0.55))
		return
	for offset: float in [3.0, 10.0]:
		draw_rect(Rect2(center.x + offset - 1.0, center.y + 3.0, 2.0, 2.0), color)


## Aufmerksamkeit als schmaler Streifen unter dem Lebensbalken: Füllung in der Farbe der Stufe, ein heller
## Strich an der Grenze zur höchsten Fahndung. Ab GESUCHT blinkt er. Absichtlich VIEL dünner als der
## Lebensbalken – im Vorbild dominiert der rote Balken die Kachel, und das soll er hier auch.
func _draw_attention(rect: Rect2, alive: bool, _font: Font) -> void:
	var level: float = notoriety.level(_agent)
	var stage: int = notoriety.stage(_agent)
	var color := Notoriety.stage_color(stage) if alive else COL_DEAD
	Chrome.slot(self, rect, rect.size.y * 0.5)
	if level > 0.0:
		var blink := stage < 2 or fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.5
		var füllung := Rect2(rect.position, Vector2(
			maxf(rect.size.x * level / Notoriety.MAX_LEVEL, rect.size.y), rect.size.y))
		draw_polygon(Chrome.rounded(füllung, rect.size.y * 0.5),
			PackedColorArray([color if blink else color.darkened(0.45)]))
	var limit: float = rect.position.x + rect.size.x * Notoriety.THRESHOLDS[Notoriety.THRESHOLDS.size() - 1] / Notoriety.MAX_LEVEL
	draw_line(Vector2(limit, rect.position.y - 1.0), Vector2(limit, rect.end.y + 1.0), Chrome.COL_TICK, 1.0)


## Ausdauer als schmaler Streifen unter der Aufmerksamkeit: Limettengrün von links, unter STAMINA_LOW wird er orange – dann
## streut jeder Schuss merklich breiter (walker.aim_spread). Gleiche Bauform wie der Aufmerksamkeitsstreifen.
func _draw_stamina(rect: Rect2, alive: bool) -> void:
	Chrome.slot(self, rect, rect.size.y * 0.5)
	var stamina: float = clampf(_agent.stamina, 0.0, 1.0)
	if not alive or stamina <= 0.0:
		return
	var color := COL_STAMINA.lerp(COL_STAMINA_LOW, clampf(1.0 - stamina / STAMINA_LOW, 0.0, 1.0))
	var füllung := Rect2(rect.position, Vector2(maxf(rect.size.x * stamina, rect.size.y), rect.size.y))
	draw_polygon(Chrome.rounded(füllung, rect.size.y * 0.5), PackedColorArray([color]))


## Ein Medikit-Knopf: Platte, Kreuz links, Ladungen rechts. Das Kreuz trägt die Farbe des Geräts (Medikit grün, Auto Medikit
## cyan, dazu ein Ring – es zündet von selbst). Leuchtend = JETZT benutzbar; gedämpft = Leben voll oder kurze Pause; grau und
## rot = keine Ladung mehr. Unter der Maus (und benutzbar) hellt die Platte auf und der Rand leuchtet.
func _draw_medikit(rect: Rect2, item_id: String, alive: bool, font: Font, rim: Color, oben: Color, unten: Color) -> void:
	var count: int = combat.item_count(_agent, item_id) if combat != null else 0
	var usable: bool = combat != null and alive and combat.can_use_medikit(_agent, item_id)
	if item_id == "medikit" and alive and count > 0 and _under_fire():   # EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE
		_draw_medikit_fire(rect, usable, font)
		return
	var lit: bool = usable and _med_hover == item_id
	Chrome.plate(self, rect, 5.0, Chrome.COL_RIM_BRIGHT if lit else rim, 1.5,
		oben.lightened(0.18) if lit else oben, unten)
	var tint: Color = WeaponStats.of(item_id)["color"]
	var color := COL_ICON_DEAD
	if count > 0:
		color = tint if usable else tint.darkened(0.55)
	var middle := Vector2(rect.position.x + rect.size.x * 0.33, rect.get_center().y)
	var arm := rect.size.y * 0.2
	Chrome.cross(self, middle, arm, arm * 0.7, color)
	if item_id == "auto_medikit":
		draw_arc(middle, arm * 1.35, 0.0, TAU, 20, color, 1.5)
	var count_color := COL_AMMO_EMPTY if count <= 0 else (COL_AMMO if usable else COL_ICON_HOLSTERED)
	draw_string(font, Vector2(rect.position.x + rect.size.x * 0.67, rect.get_center().y + 4.0), str(count),
		HORIZONTAL_ALIGNMENT_LEFT, -1, AMMO_FONT, count_color)


## Breite eines Kärtchens MIT Kurzname: Rand, Sinnbild, Luft, Name, Rand.
func _cargo_named_width(entry: Dictionary, font: Font, row_h: float) -> float:
	var label := Cargo.short_name(String(entry.get("id", ""))).to_upper()
	return CARGO_PAD + row_h * CARGO_ICON.x + 5.0 \
		+ font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, CARGO_FONT).x + CARGO_PAD


## Kärtchen eines MISSIONSGEGENSTANDS: Platte wie ein Medikit-Knopf, darin das Koffer-Sinnbild (target_info.draw_cargo_icon) in Mint –
## dieselbe Farbe wie der Aufheben-Zeiger und die Fundstück-Tafel, man erkennt den Koffer wieder. Ist das Kärtchen breiter als ein
## Medikit-Knopf, steht der Kurzname daneben. Unter der Maus hellt es auf und der Rand leuchtet: Klick legt den Gegenstand ab. Im
## Fahrzeug oder am Boden gedämpft – dort kann der Agent nichts hinlegen.
func _draw_cargo(rect: Rect2, entry: Dictionary, index: int, font: Font, rim: Color, oben: Color, unten: Color) -> void:
	var cargo_id := String(entry.get("id", ""))
	var able := _can_put_down()
	var lit := able and _cargo_hover == index
	Chrome.plate(self, rect, 5.0, Chrome.COL_RIM_BRIGHT if lit else rim, 1.5,
		oben.lightened(0.18) if lit else oben, unten)
	var color := COL_CARGO if able else COL_CARGO.darkened(0.5)
	var icon := Vector2(rect.size.y * CARGO_ICON.x, rect.size.y * CARGO_ICON.y)
	var named := rect.size.x > rect.size.y * MED_WIDTH + 0.5
	var icon_x := rect.position.x + CARGO_PAD if named else rect.get_center().x - icon.x * 0.5
	TargetInfo.draw_cargo_icon(self, Rect2(icon_x, rect.get_center().y - icon.y * 0.5, icon.x, icon.y), cargo_id,
		color.lightened(0.2) if lit else color)
	if named:
		draw_string(font, Vector2(icon_x + icon.x + 5.0, rect.get_center().y + 4.0), Cargo.short_name(cargo_id).to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, CARGO_FONT, color)


# ==============================================================================
#  AGGRESSIONS-REGLER (agent_stance.gd, Nutzer 2026-11-10)
# ==============================================================================

## Liegt der Punkt auf dem Regler (mit etwas Griff darüber und darunter)?
func _stance_hit(point: Vector2) -> bool:
	return _stance_rect.size.x > 0.0 and _stance_rect.grow_individual(0.0, STANCE_HIT_PAD, 0.0, STANCE_HIT_PAD).has_point(point)


## Bereich, in dem der Knauf läuft (ohne die Rundung der Rinne)
func _stance_inner() -> Rect2:
	var pad := STANCE_KNOB_W * 0.5 + 2.0
	return _stance_rect.grow_individual(-pad, -2.0, -pad, -2.0)


func _stance_x(inner: Rect2, value: float) -> float:
	return inner.position.x + (clampf(value, -1.0, 1.0) + 1.0) * 0.5 * inner.size.x


func _stance_from_x(x: float) -> float:
	var inner := _stance_inner()
	if inner.size.x <= 1.0:
		return 0.0
	return clampf((x - inner.position.x) / inner.size.x * 2.0 - 1.0, -1.0, 1.0)


## Ziehen (links, stufenlos), Mausrad (± STANCE_WHEEL_STEP), Rechtsklick (Mitte). Shift: alle Ausgewählten gleich. true = verbraucht.
func _stance_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		if not _stance_drag:
			return false
		var motion := event as InputEventMouseMotion
		_set_stance(_stance_from_x(motion.position.x), motion.shift_pressed)
		return true
	if not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _stance_drag:
		_stance_drag = false
		return true
	if not mb.pressed or not _stance_hit(mb.position):
		return false
	if not _agent.is_alive() or not _surgery_info().is_empty():
		return true   # tot oder auf dem OP-Tisch: der Regler ist gesperrt, der Klick fällt trotzdem nicht durch
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			_stance_drag = true
			_set_stance(_stance_from_x(mb.position.x), mb.shift_pressed)
		MOUSE_BUTTON_RIGHT:
			_set_stance(0.0, mb.shift_pressed)
		MOUSE_BUTTON_WHEEL_UP:
			_set_stance(float(_agent.stance) + Config.STANCE_WHEEL_STEP, mb.shift_pressed)
		MOUSE_BUTTON_WHEEL_DOWN:
			_set_stance(float(_agent.stance) - Config.STANCE_WHEEL_STEP, mb.shift_pressed)
		_:
			return false
	return true


func _set_stance(value: float, all_selected: bool) -> void:
	var targets: Array = [_agent]
	if all_selected:
		for other in _squad.selected_agents():
			if other != _agent and other.is_alive():
				targets.append(other)
	_order(Command.STANCE, value, targets, Command.F_ALL if all_selected else 0)
	# Kein Ton an den Zonengrenzen: Das Projekt hat keinen leisen UI-Klick (play_select_sound ist die Waffenansage der Stimme)
	queue_redraw()


## Befehl des lokalen Spielers für den Agenten dieser Kachel (agents = null) bzw. die genannten Agenten (Multiplayer Stufe 0, 2026-11-17).
func _order(verb: int, arg = null, agents = null, flags := 0) -> Dictionary:
	var cmd = Command.make(Squads.LOCAL_PLAYER, verb, [_agent] if agents == null else agents)
	cmd.arg = arg
	cmd.flags = flags
	return VerbsAgent.run(cmd)


func _stance_tooltip() -> String:
	var value := float(_agent.stance)
	var text := "Stance: %s" % AgentStance.name_of(value)
	if absf(value) >= Config.STANCE_NEUTRAL:
		text += "  (%+.2f)" % value
	var zone := AgentStance.zone_of(value)
	if zone == AgentStance.Zone.LEFT:
		text += "\nAttacks only whoever attacks the squad, takes cover nearby, then goes back to his spot."
	elif zone == AgentStance.Zone.NEUTRAL:
		text += "\nNever shoots or moves on his own."
	elif zone == AgentStance.Zone.RIGHT:
		text += "\nLeaves his spot to attack whoever attacks the squad and known armed enemies." \
			+ "\nShooting first raises suspicion and can blow his cover."
	else:
		text += "\nLeaves his spot and attacks everyone in range – armed or not, police and civilians included." \
			+ "\nWith the MD-9 he stabs from behind on his own. Makes him wanted fast and can blow his cover."
	if zone != AgentStance.Zone.NEUTRAL:
		text += "\nDraws a holstered weapon himself when he attacks and puts it away after the fight."
	text += "\nIn disguise he only defends himself."
	text += "\n(Drag: set · Shift: all selected · Wheel: step · Right-click: neutral)"
	return text


## Rinne mit Farbverlauf, heller Mittelstrich, feiner Strich an der Grenze zu AGGRESSIVE, Knauf in der Farbe seiner Stelle. Handelt der
## Agent gerade von selbst, glimmt der Knauf. Tot: alles grau.
func _draw_stance(rect: Rect2, alive: bool) -> void:
	Chrome.slot(self, rect, rect.size.y * 0.5)
	var inner := _stance_inner()
	if inner.size.x <= 2.0:
		return
	var stops: Array = [[-1.0, COL_STANCE_LEFT], [-Config.STANCE_NEUTRAL, COL_STANCE_MID], [Config.STANCE_NEUTRAL, COL_STANCE_MID],
		[Config.STANCE_ALL_ARMED, COL_STANCE_RIGHT], [1.0, COL_STANCE_ALL]]
	var band := inner.grow_individual(0.0, -1.0, 0.0, -1.0)
	for i in stops.size() - 1:
		var xa := _stance_x(band, float(stops[i][0]))
		var xb := _stance_x(band, float(stops[i + 1][0]))
		var ca: Color = stops[i][1]
		var cb: Color = stops[i + 1][1]
		if not alive:
			ca = COL_DEAD.darkened(0.3)
			cb = ca
		ca.a = 0.55
		cb.a = 0.55
		draw_polygon(PackedVector2Array([Vector2(xa, band.position.y), Vector2(xb, band.position.y), Vector2(xb, band.end.y),
			Vector2(xa, band.end.y)]), PackedColorArray([ca, cb, cb, ca]))
	var mid := _stance_x(inner, 0.0)
	draw_line(Vector2(mid, rect.position.y + 1.0), Vector2(mid, rect.end.y - 1.0), Chrome.COL_TICK if alive else COL_DEAD, 1.0)
	var all_x := _stance_x(inner, Config.STANCE_ALL_ARMED)
	draw_line(Vector2(all_x, band.position.y), Vector2(all_x, band.end.y), Color(1.0, 1.0, 1.0, 0.35), 1.0)
	var value := float(_agent.stance)
	var kx := _stance_x(inner, value)
	var knob := Rect2(kx - STANCE_KNOB_W * 0.5, rect.position.y - 1.5, STANCE_KNOB_W, rect.size.y + 3.0)
	var color := _stance_color(value) if alive else COL_DEAD
	if absf(value) < Config.STANCE_NEUTRAL and alive:
		color = Chrome.COL_TEXT   # Mitte: heller Knauf auf grauem Grund
	var lit := alive and _shown_stance_active
	if lit:
		draw_polygon(Chrome.rounded(knob.grow(2.0), 3.0), PackedColorArray([Color(color, 0.35)]))
	draw_polygon(Chrome.rounded(knob, 2.0), PackedColorArray([color.lightened(0.35) if lit else color]))
	var outline := Chrome.rounded(knob, 2.0)
	outline.append(outline[0])
	draw_polyline(outline, Color(0.0, 0.0, 0.0, 0.6), 1.0)


## Farbe einer Stelle des Reglers (derselbe Verlauf wie in der Rinne, voll deckend)
static func _stance_color(value: float) -> Color:
	if value <= -Config.STANCE_NEUTRAL:
		return COL_STANCE_MID.lerp(COL_STANCE_LEFT, AgentStance.intensity(value))
	if value < Config.STANCE_NEUTRAL:
		return COL_STANCE_MID
	if value < Config.STANCE_ALL_ARMED:
		return COL_STANCE_MID.lerp(COL_STANCE_RIGHT, inverse_lerp(Config.STANCE_NEUTRAL, Config.STANCE_ALL_ARMED, value))
	return COL_STANCE_RIGHT.lerp(COL_STANCE_ALL, inverse_lerp(Config.STANCE_ALL_ARMED, 1.0, value))


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): KACHEL-WARNUNG (VERTRAG e1 7)
# ==============================================================================
## Meta vs_warn {"t": Text, "until": ms} am Agenten (setzt combat_marks.gd – EIN REGELWERK (E-R) (2026-11-23): in jedem Spiel, sobald
## eine Warnung gilt; vorher versus_marks, nur im Versus): roter Streifen quer über die Waffenkachel
## mit dem Text („SNIPER LOCK“, „MISSILE INBOUND“), über allem, was die Kachel sonst zeigt. Neu gezeichnet wird nur über die
## Änderungsmarke in _process (Beginn, Wechsel, Ablauf von until) – kein Blinken, kein Zeichnen je Bild. Ohne die Meta (Einzelspieler,
## Koop) sind beide Haken je ein has_meta.
const COL_VS_WARN := Color(0.80, 0.05, 0.04, 0.94)
const COL_VS_WARN_RIM := Color(1.0, 0.38, 0.30)
const COL_VS_WARN_TEXT := Color(1.0, 0.95, 0.92)
const VS_WARN_FONT := 11


## Text der laufenden Warnung, "" ohne oder nach Ablauf
func _vs_warn_text() -> String:
	if not _agent.has_meta(&"vs_warn"):
		return ""
	var w: Variant = _agent.get_meta(&"vs_warn")
	if not (w is Dictionary) or Time.get_ticks_msec() >= int((w as Dictionary).get("until", 0)):
		return ""
	return str((w as Dictionary).get("t", ""))


func _draw_vs_warn(wep: Rect2, font: Font) -> void:
	var text := _vs_warn_text()
	if text == "" or not _agent.is_alive():
		return
	var band_h := clampf(wep.size.y - 6.0, 10.0, 17.0)
	var band := Rect2(wep.position.x + 2.0, wep.get_center().y - band_h * 0.5, wep.size.x - 4.0, band_h)
	draw_polygon(Chrome.rounded(band.grow(1.0), band_h * 0.3), PackedColorArray([COL_VS_WARN_RIM]))
	draw_polygon(Chrome.rounded(band, band_h * 0.3), PackedColorArray([COL_VS_WARN]))
	var font_size := VS_WARN_FONT
	while font_size > 7 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > band.size.x - 6.0:
		font_size -= 1
	draw_string(font, Vector2(band.position.x, band.get_center().y + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER,
		band.size.x, font_size, COL_VS_WARN_TEXT)


# ==============================================================================
#  EIN REGELWERK (E-R) (2026-11-23): UNDER FIRE AM MEDIKIT-KNOPF (VERTRAG scratchpad er/VERTRAG.md 2.2 G5, 2.4 W6)
# ==============================================================================
## Meta &"under_fire" = bis ms (int) am Agenten (setzt combat_marks.gd: getroffen von einer FREMDEN Seite in den letzten
## GameRules.UNDER_FIRE_MS). Solange sie gilt und der Agent Medikit-Ladungen trägt, zeigt der Knopf „medikit“ statt Kreuz und Zahl
## „UNDER FIRE – 40“ (Heilwert GameRules.MEDIKIT_UNDER_FIRE_HEAL) auf einer warmroten Platte – so heilt er jetzt (40 LP, 3 s Pause).
## Neu gezeichnet wird über die Änderungsmarke in _process (Beginn und Ende); ohne die Meta (Einzelspieler, Koop) ist der Haken je ein
## has_meta. Die Darstellung von vs_warn (_draw_vs_warn) bleibt unverändert.
const TXT_UNDER_FIRE := "UNDER FIRE – %d"
const UNDER_FIRE_FONT := 10
const UNDER_FIRE_PAD := 6.0
const COL_FIRE_TOP := Color(0.62, 0.09, 0.07)
const COL_FIRE_BOTTOM := Color(0.24, 0.02, 0.03)


## Gilt UNDER FIRE gerade (Meta bis ms > jetzt)?
func _under_fire() -> bool:
	if not _agent.has_meta(&"under_fire"):
		return false
	var until: Variant = _agent.get_meta(&"under_fire")
	return (until is int or until is float) and int(until) > Time.get_ticks_msec()


## UNDER FIRE und noch Medikit-Ladungen (nur dann ändert sich der Knopf)
func _fire_medikit() -> bool:
	return combat != null and _agent.is_alive() and _under_fire() and int(combat.item_count(_agent, "medikit")) > 0


func _under_fire_text() -> String:
	return TXT_UNDER_FIRE % int(GameRules.MEDIKIT_UNDER_FIRE_HEAL)


## Der Knopf unter Feuer: warmrote Platte (Rand wie der Warnstreifen), Text mittig; passt er nicht in die Breite, wird die Schrift
## kleiner (bis 7), zuletzt steht nur „– 40“. Gedämpft, solange die Pause läuft (nicht benutzbar).
func _draw_medikit_fire(rect: Rect2, usable: bool, font: Font) -> void:
	var lit: bool = usable and _med_hover == "medikit"
	Chrome.plate(self, rect, 5.0, COL_VS_WARN_RIM if usable else COL_VS_WARN_RIM.darkened(0.45), 2.0 if lit else 1.5,
		COL_FIRE_TOP.lightened(0.16) if lit else COL_FIRE_TOP, COL_FIRE_BOTTOM)
	var text := _under_fire_text()
	var room := rect.size.x - 6.0
	var font_size := UNDER_FIRE_FONT
	while font_size > 7 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		text = "– %d" % int(GameRules.MEDIKIT_UNDER_FIRE_HEAL)
	var color := COL_VS_WARN_TEXT if usable else COL_VS_WARN_TEXT.darkened(0.4)
	draw_string(font, Vector2(rect.position.x, rect.get_center().y + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x, font_size, color)
