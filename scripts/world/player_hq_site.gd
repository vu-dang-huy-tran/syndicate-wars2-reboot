extends Node
## player_hq_site.gd – DAS EIGENE HQ IN DER WELT (Regeln und Buchung: player_hq.gd). Knoten „PlayerHQ“, Kind von main, angelegt
## nach dem Mission-Runner (main.gd, dynamisch geladen wie city_life: create(main) + setup(main)).
##
## BEIM START: Steht im aktiven Profil für diese Karte ein HQ (PlayerHq.saved_record), wird sein Haus über die Gebäudekennung gesucht
## und das HQ wieder hingestellt – Radar, Dachposten, Wachen. Fehlt das Haus (Karte geändert), ist das HQ vergessen.
## RADAR: dasselbe Radar wie auf den Fraktionszentralen (hq_radar.gd, Stil "player", goldenes Band), auf dem Dach nach
## interiors.enable_roof. Nicht hackbar, nur sprengbar. Zerstört = record.radar_down: Kaufen, Replizieren und das Nachrücken der Wachen
## sind gesperrt, bis REPAIR RADAR im Fenster es neu aufbaut. Ohne Strom im Haus (power_grid.gd) gilt dasselbe, solange er fehlt.
## WACHEN: Figuren der Spielerseite wie Gefolgsleute (crowd.spawn_unit + persuade an den ersten lebenden Agenten, follow_managed:
## followers.gd führt sie NICHT), mit den Metas aus npc_combat.gd (HQ_GUARD, HQ_POST, HQ_LEASH, HQ_SIGHT) und "garrison" (die Polizei
## jagt sie nicht, nur weil sie schießen). Im Look der Agenten der Spielerseite (PlayerFaction.look_role). Arten:
##   sniper     – zwei Scharfschützen hinter Sandsäcken auf dem Dach (Stand wie lookouts.gd: eigener Tritt auf LAYER_RAILING, stehen
##                still, Meta "lookout" – npc_combat schickt sie dann nicht vom Dach).
##   out / in   – Patrouille der Upgrades: die Ecken vor der Fassade bzw. freie Stehpunkte im Erdgeschoss, mit Pausen.
##   agent_out / agent_in – gekaufte HQ-Agenten auf denselben Runden, zäher und schwerer bewaffnet. Tot = weg (record zählt herunter).
## Upgrade-Wachen rücken nach RESPAWN_TIME nach – nur, wenn das HQ versorgt ist (Radar + Strom).
## RUHEN wie lookouts.gd: Fern von Kamera und Agenten wird die Figur ENTFERNT (der Platz bleibt), in der Nähe steht wieder jemand.
## ALARM (Privileged Access): Im ALARM_TICK-Takt wird gefragt, wer im Haus steht (interiors.walkers_in). Wer weder Agent noch Gefolge
## noch Wache ist, hat keine Keycard: Banner „HQ ALARM · INTRUDER“, Hupe an der Tür, alle Wachen gehen auf ihn los (npc_combat.provoke).
## Kein Würfel aus dem Stadt-RNG: Patrouillenpunkte aus eigenem Seed (Gebäudeposition + SEED_OFFSET).

const Config = preload("res://scripts/config.gd")
const PlayerHq = preload("res://scripts/world/player_hq.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const HqRadar = preload("res://scripts/world/hq_radar.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
const Lookouts = preload("res://scripts/characters/lookouts.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const HqWindow = preload("res://scripts/ui/hq_window.gd")
const Names = preload("res://scripts/data/names.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## Multiplayer Stufe 0 (2026-11-17): Wachen wachen auch um die Agenten aller Trupps und um Zusatzsichten (_update_guards).
## Das HQ selbst (Fenster, Anführer, Fraktion) bleibt beim LOKALEN Spieler.
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
## Multiplayer Stufe 4 (2026-11-18): Sites je Spieler, Spiegel beim Mitspieler, HQ-Befehl (Abschnitt am Dateiende)
const Command = preload("res://scripts/net/command.gd")
const VerbsAgent = preload("res://scripts/net/verbs_agent.gd")

const SEED_OFFSET := 9151
const TICK := 0.35                  # Wachen wecken/ruhen, Runden, Nachrücken
const ALARM_TICK := 0.5
const RESPAWN_TIME := 90.0
const SLEEP_HYSTERESIS := Config.ACTIVE_HYSTERESIS
## Wachen je Upgrade und Ausrüstung
const UPGRADE_GUARDS := {"snipers": 2, "patrol_out": 2, "patrol_in": 2}
const KIND_OF_UPGRADE := {"snipers": "sniper", "patrol_out": "out", "patrol_in": "in"}
const WEAPON_OF := {"sniper": "long_range_rifle", "out": "minigun", "in": "uzi", "agent_out": "minigun", "agent_in": "minigun"}
const HEALTH_OF := {"sniper": 120.0, "out": 120.0, "in": 100.0, "agent_out": 200.0, "agent_in": 200.0}
## Leine und Sicht (npc_combat.HQ_LEASH / HQ_SIGHT): Dachschützen weit, Patrouillen um das Haus
const LEASH_OF := {"sniper": 60.0, "out": 30.0, "in": 22.0, "agent_out": 32.0, "agent_in": 24.0}
const SIGHT_OF := {"sniper": 62.0, "out": 30.0, "in": 26.0, "agent_out": 32.0, "agent_in": 28.0}
## Runden: so weit vor der Fassade laufen die Außenwachen, so lange stehen sie an einer Ecke
const RING_OUT := 2.6
const CORNER_WAIT := Vector2(1.5, 4.0)
const INNER_POINTS := 6
const PATROL_SPEED := 0.85
## Dachposten (Maße wie lookouts.gd)
const ROOF_INSET := Lookouts.ROOF_INSET
const ROOF_PAD := Lookouts.ROOF_PAD
const BARRICADE_WIDTH := Lookouts.BARRICADE_WIDTH
const BARRICADE_HEIGHT := Lookouts.BARRICADE_HEIGHT
const BARRICADE_DEPTH := Lookouts.BARRICADE_DEPTH
const BARRICADE_GAP := Lookouts.BARRICADE_GAP
const GLOW_SIZE := Lookouts.GLOW_SIZE
const GLOW_ENERGY := 2.6
const DRIFT_LIMIT := Lookouts.DRIFT_LIMIT
const HORN_PATH := "res://audio/sfx/horn.wav"
const HORN_GAP_MS := 4000

## Eine Wache und ihr Platz
class Guard:
	var kind := ""             # sniper | out | in | agent_out | agent_in
	var bought := false        # gekaufter HQ-Agent: tot = weg
	var index := 0             # Platz innerhalb seiner Art (Startpunkt der Runde, Seite des Dachs)
	var person = null          # pedestrian.gd, untypisiert (kann freigegeben sein)
	var stand := Vector3.INF   # Dachposten: Stand; sonst Leinenmitte
	var yaw := 0.0
	var respawn_at := 0.0
	var leg := 0
	var wait := 0.0
	var parts: Node3D = null   # Sandsäcke und Tritt des Dachpostens

## Zustand (player_hq.gd, Kopf ZUSTAND) – {} = kein HQ
var record := {}
## Das HQ-Gebäude (building_interiors.Entry) oder null
var entry = null
## Schlüssel dieser Karte im Profil
var map_key := ""
var window: Control = null
## EIGENTÜMER MARKIEREN (Nutzer 2026-10-25: „zeig mir wer die besitzer sind“): das Haus, dessen offene Eigentümer gerade einen roten
## Rahmen mit Hex-Kennung und Etage tragen (Bildschirm-Deckschicht _marks) und auf der Minikarte als rote Punkte stehen. Gesetzt, wenn
## das HQ-Fenster in einem fremden Haus aufgeht; aus mit dem Knopf im Fenster oder sobald dort das HQ steht.
var marked = null
var _marks: Control = null
var _mark_rows: Array = []
var _mark_tick := 0.0

var _main
var _interiors
var _crowd
var _squad
var _npc_combat
var _floor_life
var _lookouts
var _camera_rig
var _sfx
var _banner
var _drops
var _navigation
var _materials
var _lights
var _props
var _radar = null
var _guards: Array[Guard] = []
var _clock := 0.0
var _tick := 0.0
var _alarm_tick := 0.0
var _horn_ms := -100000
var _reported := {}         # Eindringling (instance_id) -> true: schon gemeldet
var _outer: Array = []      # Runde draußen (Welt), [] = noch nicht gerechnet
var _inner: Array = []      # Runde im Erdgeschoss
var _populate_tick := 0.0
## Multiplayer Stufe 4 (2026-11-18): Spieler dieser Site (0 = Einzelspieler), Rolle (0 Einzelspieler, 1 Host rechnet, 2 Spiegel des
## Mitspielers), A15 (Haus vergeben – offline), Gründen-Spiegel des Hosts (est). Abschnitt am Dateiende.
var player := 0
var net_role := 0
var net_taken := false
var net_est := {}
var _net_went := false
var _net_clock := 0.0
var _net_why := ""
var _net_guards := {}
var _net_sent := ""
var _net_send_wait := 0.0
var _net_window_agent = null
var _net_window_until := 0.0
var _net_ping_wait := 0.0


static func create(main: Node) -> Node:
	var node = new()
	node.name = "PlayerHQ"
	main.add_child(node)
	return node


func setup(main: Node) -> void:
	_main = main
	_interiors = main.get("interiors")
	_crowd = main.get("crowd")
	_squad = main.get("squad")
	_npc_combat = main.get("npc_combat")
	_floor_life = main.get("floor_life")
	_lookouts = main.get("lookouts")
	_camera_rig = main.get("camera_rig")
	_sfx = main.get("sfx")
	_drops = main.get("weapon_drops")
	_navigation = main.get("navigation")
	_materials = main.get("materials")
	var hud = main.get("hud")
	_banner = hud.get("notoriety_banner") if hud != null else null
	var squads = main.get("faction_squads")
	_lights = squads.get("lights") if squads != null else null
	var combat = main.get("combat")
	var destruction = combat.get("destruction") if combat != null else null
	_props = destruction.get("props") if destruction != null else null
	map_key = _map_key()
	if main.get("net_game") == true:
		_net_setup_local(main)   # Multiplayer Stufe 4 (2026-11-18): Rolle und Spieler; erst ab GO wird etwas hingestellt
	PlayerHq.register_site(self, player)
	# Fenster (Taste H, Knopf HQ im Inventar) über dem HUD
	if hud != null:
		_marks = Control.new()
		_marks.name = "HqOwnerMarks"
		_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_marks.draw.connect(_draw_marks)
		hud.add_child(_marks)
		hud.move_child(_marks, 0)   # unter Leiste, Fenstern und Minikarte
		window = HqWindow.new()
		hud.add_child(window)
		if "hq_window" in hud:
			hud.set("hq_window", window)
		if hud.has_method("_raise_pickers"):
			hud.call("_raise_pickers")
	# Gespeichertes HQ dieser Karte wieder hinstellen
	if net_role != 0:
		return   # Multiplayer Stufe 4: der Host stellt es ab GO hin (_net_go), der Mitspieler spiegelt nur
	var saved := PlayerHq.saved_record(map_key)
	if not saved.is_empty():
		var found = _entry_by_code(str(saved["code"]))
		if found != null:
			entry = found
			record = saved
			_activate(false)


func _exit_tree() -> void:
	if player != 0 and PlayerHq.site(player) == self:
		PlayerHq.register_site(null, player)   # Multiplayer Stufe 4 (2026-11-18)
	if PlayerHq.site() == self:
		PlayerHq.register_site(null)


## Schlüssel im Profil: der Missionsschlüssel (free_roam.json -> "free_roam"), ohne Runner (Rückfall des freien Spiels) "free_city"
func _map_key() -> String:
	var runner = _main.get("mission_runner")
	if runner != null and is_instance_valid(runner) and str(runner.get("path")) != "":
		return Profiles.mission_key(str(runner.get("path")))
	return "free_city"


func _entry_by_code(code: String):
	if _interiors == null or code == "":
		return null
	for candidate in _interiors.entries:
		if is_instance_valid(candidate.body) and CyberLabs.code_of(candidate) == code:
			return candidate
	return null


# ==============================================================================
#  AUFRUFE AUS player_hq.gd
# ==============================================================================

## Frisch gegründet (schon gebucht)
func found(new_entry, rec: Dictionary) -> void:
	if marked == new_entry:
		mark(null)
	_drop_faction_radar(new_entry)
	entry = new_entry
	record = rec.duplicate(true)
	_activate(true)
	_post("HQ ESTABLISHED · BLDG %s" % CyberLabs.code_of(entry), PlayerHq.TINT)


## Eine eroberte Fraktionszentrale: Ihr (gehacktes oder zerstörtes) Radar weicht dem eigenen – es steht am selben Anker. Für
## faction_squads ist ein freigegebenes Radar zerstört: Ihr Nachschub bleibt gekappt.
func _drop_faction_radar(house) -> void:
	if house == null or str(house.faction) == "":
		return
	var squads = _main.get("faction_squads")
	if squads == null or not is_instance_valid(squads) or not squads.has_method("radar_of"):
		return
	var old = squads.radar_of(str(house.faction))
	if old != null and is_instance_valid(old) and (old as Node).get_parent() == house.body:
		(old as Node).queue_free()


## Neuer Zustand nach einem Kauf (schon gebucht); what = was gekauft wurde
func apply_record(rec: Dictionary, what: String) -> void:
	record = rec.duplicate(true)
	match what:
		"radar":
			_build_radar()
			_post("HQ RADAR ONLINE", PlayerHq.TINT)
		"access":
			_post("PRIVILEGED ACCESS · KEYCARDS ISSUED", PlayerHq.TINT)
		"armory":
			_post("ARMORY ONLINE · REPLICATION READY", PlayerHq.TINT)
		"agent_out", "agent_in":
			var kind := what
			_add_guard(kind, true, _count_kind(kind))
			_post("HQ AGENT HIRED · %s" % ("OUTSIDE" if kind == "agent_out" else "INSIDE"), PlayerHq.TINT)
		_:
			if UPGRADE_GUARDS.has(what):
				for i in int(UPGRADE_GUARDS[what]):
					_add_guard(String(KIND_OF_UPGRADE[what]), false, i)
				_post("%s ON DUTY" % String(PlayerHq.UPGRADE_TITLES[what]), PlayerHq.TINT)


## Replizierte Waffe an den Agenten: vor seine Füße gelegt und gleich aufgehoben (weapon_drops.take – mit der Hocke; ohne Platz bleibt
## sie liegen und das Banner sagt NO ROOM)
func hand_out(agent, weapon_id: String) -> void:
	if _drops == null or agent == null or not is_instance_valid(agent):
		return
	var at: Vector3 = agent.global_position - agent.global_transform.basis.z * 0.5 + Vector3.UP * 0.3
	var drop = _drops.place(weapon_id, at, -1, false, Vector3.ZERO, true)
	if drop != null:
		_drops.take(agent, drop)
	_post("%s REPLICATED" % Weapons.display_name(weapon_id).to_upper(), PlayerHq.TINT)


## Versorgung (player_hq.supply_problem): "" = Radar steht und Strom ist da
func supply_problem() -> String:
	if net_role == 2:
		return _net_why if entry != null else PlayerHq.ERR_NO_SITE   # Multiplayer Stufe 4: Spiegel des Hosts
	if entry == null or not is_instance_valid(entry.body):
		return PlayerHq.ERR_NO_SITE
	if bool(record.get("radar_down", false)) or _radar == null or not is_instance_valid(_radar) \
			or str(_radar.state_name()) != "online":
		return PlayerHq.ERR_RADAR
	if not CyberLabs.lab_powered(entry):
		return PlayerHq.ERR_NO_POWER
	return ""


## Eigentümer (player_hq.owners_left): Bewohner und Laborpersonal (floor_life) + Missionsfiguren und Leute einer Zentrale mit Zutritt
func owners_of(house) -> Dictionary:
	var out := {"left": 0, "floors": [], "checking": 0, "units": 0}
	if house == null:
		return out
	if net_role == 2:
		return _net_owners(house)   # Multiplayer Stufe 4: Zählung des Hosts
	if _floor_life != null and _floor_life.has_method("owners_of"):
		out = _floor_life.owners_of(house)
		out["units"] = 0
	for item: Dictionary in _extra_owners(house):
		var person = item["person"]
		if person.get("is_dead") == true or person.get("persuaded_by") != null:
			continue
		out["left"] = int(out["left"]) + 1
		out["units"] = int(out["units"]) + 1
	return out


## Fraktion liefert noch Nachschub? (player_hq.building_problem: eine Zentrale erst ohne Nachschub)
func faction_supplied(key: String) -> bool:
	var squads = _main.get("faction_squads")
	if squads == null or not is_instance_valid(squads) or not squads.has_method("supplies"):
		return false
	return bool(squads.supplies(key))


## Eigentümer außerhalb von floor_life: Missionsfiguren mit Zutritt (level -1) und die Leute einer Fraktionszentrale (Meta faction_hq,
## Zutritt aus faction_squads._spawn_member; level -2). Nur die Figuren der Stadt, einmal entdoppelt.
func _extra_owners(house) -> Array:
	var out: Array = []
	var seen := {}
	var runner = _main.get("mission_runner")
	if runner != null and is_instance_valid(runner) and runner.get("units") is Dictionary:
		for unit in (runner.get("units") as Dictionary).values():
			var person = unit.get("person")
			if person != null and is_instance_valid(person) and person is Node3D and _interiors.has_access(person, house):
				seen[person] = true
				out.append({"person": person, "level": -1})
	if str(house.faction) != "" and _crowd != null:
		for person in _crowd.pedestrians:
			if is_instance_valid(person) and not seen.has(person) and person.has_meta("faction_hq") \
					and _interiors.has_access(person, house):
				seen[person] = true
				out.append({"person": person, "level": -2})
	return out


## Eigentümer als Zeilen (player_hq.owner_rows, siehe dort)
func owner_rows(house) -> Array:
	var rows: Array = []
	if house == null:
		return rows
	if net_role == 2:
		return _net_owner_rows(house)   # Multiplayer Stufe 4: Zeilen des Hosts (ohne Figur)
	var list: Array = []
	if _floor_life != null and _floor_life.has_method("owner_list"):
		list = _floor_life.owner_list(house)
	list.append_array(_extra_owners(house))
	for item: Dictionary in list:
		var person = item["person"]
		var state := "open"
		if person.get("is_dead") == true:
			state = "dead"
		elif person.get("persuaded_by") != null:
			state = "persuaded"
		var level := int(item["level"])
		var where := "FLOOR %d" % level
		match level:
			-2:
				where = "GARRISON"
			-1:
				where = "MISSION"
			0:
				where = "GROUND FLOOR"
		if state == "open" and BreakRoles.on_break(person):
			where = "ON BREAK"
		elif state == "open" and level >= 0 and _interiors.building_of(person) != house:
			where = "OUTSIDE"
		var id := String(person.get_meta("mission_unit")) if person.has_meta("mission_unit") \
			else Names.person_id(Names.seed_of(person))   # Multiplayer Stufe 0 (2026-11-17): Saat aus der Netz-ID
		rows.append({"person": person, "id": id, "level": level, "state": state, "where": where})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (a["state"] == "open") != (b["state"] == "open"):
			return a["state"] == "open"
		return int(a["level"]) < int(b["level"]))
	return rows


## Eigentümer dieses Hauses markieren (null = aus)
func mark(house) -> void:
	marked = house
	_mark_rows.clear()
	_mark_tick = 0.0
	if _marks != null:
		_marks.queue_redraw()


func _update_marks(delta: float) -> void:
	if marked == null:
		return
	if not is_instance_valid(marked) or not is_instance_valid(marked.body) or PlayerHq.is_hq(marked):
		mark(null)
		return
	_mark_tick -= delta
	if _mark_tick <= 0.0:
		_mark_tick = 0.25
		_mark_rows = owner_rows(marked)
	if _marks != null:
		_marks.queue_redraw()


## Offene Eigentümer (Minikarte): Weltpunkte
func marked_positions() -> Array:
	var out: Array = []
	for row: Dictionary in _mark_rows:
		var person = row["person"]
		if row["state"] == "open" and is_instance_valid(person):
			out.append((person as Node3D).global_position)
	return out


## Roter Eckrahmen über jedem offenen Eigentümer mit Hex-Kennung und Etage – auch durch Wände und Decken (sonst fände man die oben
## nie). Gerechnet wie target_info (Kamera, Bildmaßstab des Pixel-Looks).
func _draw_marks() -> void:
	if marked == null or _mark_rows.is_empty():
		return
	var hud = _main.get("hud")
	var info = hud.get("target_info") if hud != null else null
	var camera: Camera3D = info.get("_camera") if info != null else null
	if camera == null:
		return
	var scale := float(info.get("_screen_scale"))
	var font := _marks.get_theme_default_font()
	var red := PlayerHq.ALARM_TINT
	var shade := Color(0.0, 0.0, 0.0, 0.75)
	for row: Dictionary in _mark_rows:
		var person = row["person"]
		if row["state"] != "open" or not is_instance_valid(person):
			continue
		var height := float(person.get("body_height")) if person.get("body_height") != null else 1.8
		var head: Vector3 = (person as Node3D).global_position + Vector3.UP * (height + 0.25)
		if camera.is_position_behind(head):
			continue
		var top := camera.unproject_position(head) * scale
		var foot := camera.unproject_position((person as Node3D).global_position) * scale
		var h := maxf(foot.y - top.y, 18.0)
		var box := Rect2(Vector2(top.x - h * 0.3, top.y), Vector2(h * 0.6, h))
		for corner in 4:
			var cx := box.position.x if corner % 2 == 0 else box.end.x
			var cy := box.position.y if corner < 2 else box.end.y
			var sx := 6.0 if corner % 2 == 0 else -6.0
			var sy := 6.0 if corner < 2 else -6.0
			_marks.draw_line(Vector2(cx, cy), Vector2(cx + sx, cy), red, 2.0)
			_marks.draw_line(Vector2(cx, cy), Vector2(cx, cy + sy), red, 2.0)
		var label := "OWNER %s · %s" % [String(row["id"]), String(row["where"])]
		var pos := Vector2(top.x - 80.0, top.y - 6.0)
		_marks.draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 12, 4, shade)
		_marks.draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 12, red)


## Wachen je Art für das Fenster: {"sniper": [im Dienst, Plätze], ...} – im Dienst = steht oder darf sofort (wieder) stehen
func guard_counts() -> Dictionary:
	if net_role == 2:
		return _net_guards.duplicate()   # Multiplayer Stufe 4: Spiegel des Hosts
	var out := {}
	for g in _guards:
		var line: Array = out.get(g.kind, [0, 0])
		var alive: bool = g.person != null and is_instance_valid(g.person) and not g.person.is_dead
		line[0] = int(line[0]) + (1 if alive or g.respawn_at <= _clock else 0)
		line[1] = int(line[1]) + 1
		out[g.kind] = line
	return out


## Fenster auf/zu (Taste H): für den ersten ausgewählten lebenden Agenten
func toggle_window() -> void:
	if window == null:
		return
	if window.visible:
		window.call("close")
		return
	var agent = _first_selected()
	if agent != null:
		window.call("open", agent)


func open_window(agent) -> void:
	if window != null and agent != null:
		window.call("open", agent)


func _first_selected():
	if _squad == null:
		return null
	for agent in _squad.selected_agents():
		if is_instance_valid(agent) and agent.is_alive():
			return agent
	for agent in _squad.agents:
		if is_instance_valid(agent) and agent.is_alive():
			return agent
	return null


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _activate(fresh: bool) -> void:
	_outer.clear()
	_inner.clear()
	if fresh:
		_clear_lookouts()
	if not bool(record.get("radar_down", false)):
		_build_radar()
	for name: String in record.get("upgrades", []):
		if UPGRADE_GUARDS.has(name):
			for i in int(UPGRADE_GUARDS[name]):
				_add_guard(String(KIND_OF_UPGRADE[name]), false, i)
	for i in int(record.get("agents_out", 0)):
		_add_guard("agent_out", true, i)
	for i in int(record.get("agents_in", 0)):
		_add_guard("agent_in", true, i)


## Posten fremder Fraktionen an diesem Haus ziehen ab (der Platz bleibt leer, die Figur geht ungesehen)
func _clear_lookouts() -> void:
	if _lookouts == null or not _lookouts.has_method("posts_on"):
		return
	for post in _lookouts.posts_on(entry.body):
		if post.person != null and is_instance_valid(post.person) and post.person.persuaded_by == null:
			_lookouts._dismiss(post)
		post.retired = true


func _build_radar() -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	if _radar != null and is_instance_valid(_radar):
		if str(_radar.state_name()) == "online":
			return
		_radar.queue_free()   # Wrack weg, ein neues hin (REPAIR RADAR)
	var body: Node3D = entry.body
	if not body.has_meta("radar_anchor") and _interiors != null and _interiors.has_method("enable_roof"):
		_interiors.enable_roof(entry)
	var foot := Vector3(0.0, entry.size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
	var yaw := 0.0
	if body.has_meta("radar_anchor"):
		foot = body.get_meta("radar_anchor")
	if body.has_meta("radar_yaw"):
		yaw = float(body.get_meta("radar_yaw"))
	_radar = HqRadar.build(body, foot, yaw, HqRadar.PLAYER_KEY, PlayerHq.TINT, _props, _lights)
	if _radar != null and is_instance_valid(_radar):
		_radar.state_changed.connect(_on_radar_state)


func _on_radar_state(_r) -> void:
	if _radar == null or not is_instance_valid(_radar) or str(_radar.state_name()) == "online":
		return
	if bool(record.get("radar_down", false)):
		return
	record["radar_down"] = true
	PlayerHq.store(record, player)
	_post("HQ RADAR DESTROYED – BUYING LOCKED", PlayerHq.ALARM_TINT)


func _count_kind(kind: String) -> int:
	var n := 0
	for g in _guards:
		if g.kind == kind:
			n += 1
	return n


## Platz anlegen – besetzt wird er im nächsten Takt, sobald jemand in der Nähe ist
func _add_guard(kind: String, bought: bool, index: int) -> void:
	var g := Guard.new()
	g.kind = kind
	g.bought = bought
	g.index = index
	g.respawn_at = 0.0   # erster Platz: sofort besetzbar, auch ohne Versorgung (Nachrücken erst nach einem Tod)
	if kind == "sniper":
		_place_sniper(g)
	_guards.append(g)


## Dachposten: Stand an einer der Kameraseiten (lookouts._place_roof), weg vom Radar; Sandsäcke + Tritt
func _place_sniper(g: Guard) -> void:
	var body: Node3D = entry.body
	var size: Vector3 = entry.size
	var tier := Lookouts._tier_of(body)
	if not tier.is_empty():
		body = tier["body"]
		size = tier["size"]
	var normal: Vector3 = [Vector3.RIGHT, Vector3.BACK][g.index % 2]
	var tangent := normal.cross(Vector3.UP)
	var reach := maxf(0.0, MeshFactory.side_half_length(size, normal) - BARRICADE_WIDTH / 2.0 - 0.3)
	var top := body.global_position + Vector3(0.0, size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
	var edge := top + normal * (MeshFactory.facade_half_extent(size, normal) - ROOF_INSET)
	# weg vom Radar: die Seite der Kante nehmen, die weiter vom Radarfuß liegt
	var radar_at := top
	if entry.body.has_meta("radar_anchor"):
		radar_at = entry.body.global_transform * Vector3(entry.body.get_meta("radar_anchor"))
	var a := edge + tangent * reach * 0.5
	var b := edge - tangent * reach * 0.5
	g.stand = a if a.distance_to(radar_at) >= b.distance_to(radar_at) else b
	g.yaw = atan2(-normal.x, -normal.z) + PI
	var parts := Node3D.new()
	parts.name = "HQPosten"
	body.add_child(parts)
	g.parts = parts
	var local: Vector3 = g.stand - body.global_position
	var stand_mat: Material = _materials.make(Rooftop.PARAPET_COLOR, 0.9, 0.0) if _materials != null else null
	var glow_mat: Material = _materials.emissive(PlayerHq.TINT, GLOW_ENERGY) if _materials != null else null
	var front := local + normal * BARRICADE_GAP + Vector3(0.0, BARRICADE_HEIGHT / 2.0, 0.0)
	parts.add_child(MeshFactory.instance(MeshFactory.box(
		MeshFactory.wall_box(BARRICADE_WIDTH, BARRICADE_HEIGHT, BARRICADE_DEPTH, normal)), stand_mat, front))
	parts.add_child(MeshFactory.instance(MeshFactory.box(
		MeshFactory.wall_box(BARRICADE_WIDTH, GLOW_SIZE, BARRICADE_DEPTH + 0.04, normal)), glow_mat,
		front + Vector3(0.0, BARRICADE_HEIGHT / 2.0, 0.0), false))
	var pad := StaticBody3D.new()
	pad.name = "HQPostenTritt"
	pad.collision_layer = Config.LAYER_RAILING
	pad.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = MeshFactory.wall_box(ROOF_PAD.x, ROOF_PAD.y, ROOF_PAD.z, normal)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = local - Vector3(0.0, ROOF_PAD.y / 2.0, 0.0)
	pad.add_child(shape)
	parts.add_child(pad)


# ==============================================================================
#  TAKT
# ==============================================================================

func _physics_process(delta: float) -> void:
	if net_role != 0:
		_net_physics(delta)   # Multiplayer Stufe 4 (2026-11-18): Abschnitt am Dateiende
		return
	if entry == null:
		return
	_clock += delta
	if not is_instance_valid(entry.body):
		_lost()
		return
	_hold_snipers(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_update_guards()
	if PlayerHq.has_upgrade("access"):
		_alarm_tick -= delta
		if _alarm_tick <= 0.0:
			_alarm_tick = ALARM_TICK
			_check_intruders()


func _process(delta: float) -> void:
	if net_role == 2:
		_update_marks(delta)   # Multiplayer Stufe 4: der Mitspieler bezieht keine Etagen (er erzeugt nie Figuren)
		return
	_update_marks(delta)
	# Offenes Fenster in einem fremden Haus: alle Etagen beziehen, damit die Eigentümer-Zählung stimmt (player_hq.gd, Kopf)
	if window == null or not window.visible:
		return
	_populate_tick -= delta
	if _populate_tick > 0.0:
		return
	_populate_tick = 1.0
	var agent = window.get("agent")
	var house = PlayerHq.building_of(agent)
	if house != null and not PlayerHq.is_hq(house) and _floor_life != null and _floor_life.has_method("populate_all"):
		_floor_life.populate_all(house)


## Das Haus ist weg (Einsturz, Sprengung): das HQ ist verloren
func _lost() -> void:
	for g in _guards:
		_dismiss(g)
	_guards.clear()
	_post("HQ LOST", PlayerHq.ALARM_TINT)
	record = {}
	entry = null
	_radar = null
	PlayerHq.store({"code": ""}, player)
	if _npc_combat != null and "hq_guard_count" in _npc_combat:
		_npc_combat.hq_guard_count = 0


## Wecken, ruhen, nachrücken, Runden (TICK)
func _update_guards() -> void:
	var center: Vector3 = entry.body.global_position
	var margin := INF
	if _camera_rig != null and is_instance_valid(_camera_rig):
		var zoom := float(_camera_rig.get("distance"))
		var r := Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * zoom
		margin = minf(margin, Vector2(center.x - _camera_rig.position.x, center.z - _camera_rig.position.z).length() - r)
	# Multiplayer Stufe 0 (2026-11-17): Zusatzsichten mit derselben UNGEDECKELTEN Radiusformel; Agenten aller Trupps
	if Views.extra_count() > 0:
		margin = minf(margin, Views.extra_pivot_margin(center, Config.ACTIVE_RADIUS_CAMERA_BASE, Config.ACTIVE_RADIUS_PER_ZOOM,
			0.0, false))
	if _squad != null:
		for agent in Squads.all_agents():
			if is_instance_valid(agent) and agent.is_alive():
				margin = minf(margin, Vector2(center.x - agent.global_position.x, center.z - agent.global_position.z).length()
					- Config.ACTIVE_RADIUS_AGENT)
	var supplied := supply_problem() == ""
	var alive := 0
	for g in _guards.duplicate():
		var p = g.person
		if p != null and is_instance_valid(p) and not p.is_dead:
			if margin > SLEEP_HYSTERESIS and not p.in_combat and not p.is_down:
				_dismiss(g)
				continue
			alive += 1
			if p.persuaded_by == null:
				_freed(g)   # Disrupter: ein gewöhnlicher Passant – der Platz ist frei
				continue
			_patrol(g)
		elif margin < 0.0 and _clock >= g.respawn_at and (g.respawn_at <= 0.0 or supplied):
			if _man(g):
				alive += 1
	if _npc_combat != null and "hq_guard_count" in _npc_combat:
		_npc_combat.hq_guard_count = alive


## Wache hinstellen: true = steht
func _man(g: Guard) -> bool:
	var leader = _first_agent()
	if leader == null or _crowd == null:
		return false
	var at := _start_point(g)
	if not at.is_finite():
		return false
	# E4a (2026-11-23), Vertrag e4 5.3: Aussehen der Wachen aus der ECHTEN Fraktion des Trupps (Squads.look_faction_of des Anführers –
	# unter FACTIONS: NEUTRAL sähe faction_of_player EUROCORP); Einzelspieler (player 0) wie bisher
	var role := PlayerFaction.look_role(PlayerFaction.current if player == 0 else Squads.look_faction_of(leader))
	var person = _crowd.spawn_unit(role, at, String(WEAPON_OF[g.kind]), float(HEALTH_OF[g.kind]))
	if person == null:
		return false
	person.name = "HQ_%s_%d" % [g.kind, g.index]
	person.persuade(leader)
	person.follow_managed = true
	person.speed_factor = PATROL_SPEED
	person.set_meta("hq_guard", true)   # npc_combat.HQ_GUARD und die Metas darunter
	person.set_meta("hq_post", g.stand if g.kind == "sniper" else _leash_center(g))
	person.set_meta("hq_leash", float(LEASH_OF[g.kind]))
	person.set_meta("hq_sight", float(SIGHT_OF[g.kind]))
	person.set_meta("garrison", true)
	if g.kind == "sniper":
		person.hold_still = true
		person.post_sway = true
		person.rotation.y = g.yaw
		person.set_meta("lookout", true)
	elif g.kind in ["in", "agent_in"]:
		_interiors.watch_resident(person, entry, 0)
	else:
		_interiors.watch_extra(person)
	person.died.connect(_on_guard_died.bind(g))
	g.person = person
	g.wait = 0.0
	g.leg = g.index
	return true


## Erst-/Nachrückpunkt einer Wache
func _start_point(g: Guard) -> Vector3:
	match g.kind:
		"sniper":
			return g.stand
		"in", "agent_in":
			var spots := _inner_points()
			return spots[g.index % spots.size()] if not spots.is_empty() else Vector3.INF
	var ring := _outer_points()
	return ring[(g.index * 2 + (1 if g.bought else 0)) % ring.size()] if not ring.is_empty() else Vector3.INF


## Leinenmitte der Patrouillen: das Haus (auf dem Boden)
func _leash_center(_g: Guard) -> Vector3:
	var c: Vector3 = entry.body.global_position
	return Vector3(c.x, c.y - entry.size.y / 2.0, c.z)


## Runde draußen: die vier Ecken RING_OUT vor der Fassade, auf das Gehweg-Netz eingerastet
func _outer_points() -> Array:
	if not _outer.is_empty():
		return _outer
	var body: Node3D = entry.body
	var hx: float = entry.size.x / 2.0 + RING_OUT
	var hz: float = entry.size.z / 2.0 + RING_OUT
	var y: float = -entry.size.y / 2.0 + 0.3
	for c: Vector3 in [Vector3(hx, y, hz), Vector3(-hx, y, hz), Vector3(-hx, y, -hz), Vector3(hx, y, -hz)]:
		var want: Vector3 = body.global_transform * c
		var snapped := want
		if _navigation != null and _navigation.has_method("closest_point"):
			snapped = _navigation.closest_point(want)
			if not snapped.is_finite() or snapped.length_squared() < 0.01 or Vector2(snapped.x - want.x, snapped.z - want.z).length() > 4.0:
				continue
		_outer.append(snapped)
	return _outer


## Runde drinnen: freie Stehpunkte im Erdgeschoss (eigener Würfel); das Erdgeschoss wird dafür gebaut
func _inner_points() -> Array:
	if not _inner.is_empty():
		return _inner
	if not entry.floors.has(0) and _interiors.has_method("_ensure_floor"):
		_interiors._ensure_floor(entry, 0)
	var rng := RandomNumberGenerator.new()
	var at: Vector3 = entry.body.global_position
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), 0, roundi(at.z * 10.0))) + SEED_OFFSET
	for spot: Dictionary in _interiors.free_spots(entry, 0, INNER_POINTS, rng):
		_inner.append(spot["at"])
	if _inner.is_empty():
		_inner = _interiors.floor_points(entry, 0, INNER_POINTS)
	return _inner


## Weiter auf der Runde: am Ziel kurz stehen, dann der nächste Punkt (im Gefecht führt npc_combat)
func _patrol(g: Guard) -> void:
	var p = g.person
	if g.kind == "sniper" or p.in_combat or p.is_down or p.displaced:
		return
	var points := _inner_points() if g.kind in ["in", "agent_in"] else _outer_points()
	if points.is_empty():
		return
	if not p.nav_agent.is_navigation_finished():
		return
	g.wait -= TICK
	if g.wait > 0.0:
		return
	g.leg = (g.leg + (1 if g.index % 2 == 0 else points.size() - 1)) % points.size()
	g.wait = randf_range(CORNER_WAIT.x, CORNER_WAIT.y)
	p.speed_factor = PATROL_SPEED
	p.move_to(points[g.leg])


## Dachschützen stehen still (wie lookouts._hold): hold_still jeden Schritt, Drift zurück, ohne Ziel zurück zur Blickrichtung
func _hold_snipers(delta: float) -> void:
	for g in _guards:
		if g.kind != "sniper":
			continue
		var p = g.person
		if p == null or not is_instance_valid(p) or p.is_dead or p.persuaded_by == null:
			continue
		p.hold_still = true
		if p.is_down or p.displaced:
			continue
		if not p.facing_override:
			p.rotation.y = lerp_angle(p.rotation.y, g.yaw + p.post_turn(), minf(1.0, 2.5 * delta))
		if absf(p.global_position.y - g.stand.y) > Lookouts.LEAVE_DROP:
			_freed(g)   # vom Dach gestoßen oder weggebeamt: kein Posten mehr
			continue
		var drift := Vector2(p.global_position.x - g.stand.x, p.global_position.z - g.stand.z)
		if drift.length() > DRIFT_LIMIT:
			p.global_position = p.global_position.lerp(Vector3(g.stand.x, p.global_position.y, g.stand.z), minf(1.0, 3.0 * delta))


func _on_guard_died(g: Guard) -> void:
	g.person = null
	if g.bought:
		_guards.erase(g)
		var key := "agents_out" if g.kind == "agent_out" else "agents_in"
		record[key] = maxi(int(record.get(key, 0)) - 1, 0)
		PlayerHq.store(record, player)
		_post("HQ AGENT KILLED", PlayerHq.ALARM_TINT)
		return
	g.respawn_at = _clock + RESPAWN_TIME


## Wache ruht: aus der Welt (der Platz bleibt); remove_person nimmt keine Gefolgsleute, darum erst lösen
func _dismiss(g: Guard) -> void:
	var p = g.person
	g.person = null
	if p == null or not is_instance_valid(p):
		return
	if p.died.is_connected(_on_guard_died.bind(g)):
		p.died.disconnect(_on_guard_died.bind(g))
	if p.is_dead:
		return
	p.persuaded_by = null
	if _interiors != null:
		_interiors.unwatch(p)
	_crowd.remove_person(p)


## Die Wache gehört nicht mehr zum HQ (Disrupter, vom Dach gefallen): Metas weg, Platz wie nach einem Tod
func _freed(g: Guard) -> void:
	var p = g.person
	g.person = null
	if p != null and is_instance_valid(p):
		if p.died.is_connected(_on_guard_died.bind(g)):
			p.died.disconnect(_on_guard_died.bind(g))
		for meta in ["hq_guard", "hq_post", "hq_leash", "hq_sight", "lookout", "garrison"]:
			if p.has_meta(meta):
				p.remove_meta(meta)
		p.hold_still = false
	if g.bought:
		_guards.erase(g)
		var key := "agents_out" if g.kind == "agent_out" else "agents_in"
		record[key] = maxi(int(record.get(key, 0)) - 1, 0)
		PlayerHq.store(record, player)
	else:
		g.respawn_at = _clock + RESPAWN_TIME


func _first_agent():
	if _squad == null:
		return null
	for agent in _squad.agents:
		if is_instance_valid(agent) and agent.is_alive():
			return agent
	return null


# ==============================================================================
#  ALARM (Privileged Access)
# ==============================================================================

func _check_intruders() -> void:
	if _interiors == null:
		return
	for walker in _interiors.walkers_in(entry):
		if not is_instance_valid(walker) or walker.get("is_dead") == true or walker.has_method("set_disguised"):
			continue   # Tote, Agenten (Keycard, auch geklont)
		if walker.get("persuaded_by") != null:
			continue   # Gefolge und Wachen
		_alarm(walker)


func _alarm(intruder) -> void:
	var id: int = intruder.get_instance_id()
	if not _reported.has(id):
		_reported[id] = true
		_post("HQ ALARM · INTRUDER · BLDG %s" % CyberLabs.code_of(entry), PlayerHq.ALARM_TINT)
	var now := Time.get_ticks_msec()
	if now - _horn_ms > HORN_GAP_MS and _sfx != null:
		_horn_ms = now
		_sfx.play_file_at(HORN_PATH, CyberLabs.door_of(entry), 0.0, -3.0, 0.7)
	if _npc_combat == null:
		return
	for g in _guards:
		var p = g.person
		if p != null and is_instance_valid(p) and not p.is_dead and p.persuaded_by != null:
			_npc_combat.provoke(p, intruder)


func _post(text: String, color: Color) -> void:
	if player != 0 and player != Squads.LOCAL_PLAYER:
		if _banner != null and is_instance_valid(_banner) and _banner.has_method("post_for"):
			_banner.post_for(player, text, color)   # Multiplayer Stufe 4: Meldung nur beim Besitzer (TOAST)
		return
	if _banner != null and is_instance_valid(_banner):
		_banner.post(text, color)


# ==============================================================================
#  MEHRSPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6, A15)
# ==============================================================================
## ROLLEN: net_role 0 = Einzelspieler (oben alles wörtlich), 1 = Host (rechnet Radar, Wachen, Eindringlinge für JEDE Site), 2 = Spiegel
## beim Mitspieler (zeigt nur, was der Host schickt: {"k": "hq", "record", "supplied", "why", "guards", "taken", "est", "last"}).
## Der Host hat je Mitspieler eine eigene Site ohne Fenster („PlayerHQ_<n>“, net_setup_remote), angelegt ab GO von der lokalen Site.
## ZEITPUNKT (Falle aus 3a): Vor GO entsteht auf KEINEM Rechner etwas (kein Radar, kein Posten, keine Wache) – der Host stellt die
## gespeicherten HQs erst hin, wenn main.net_wallets da ist (_net_go); der Mitspieler erzeugt nie Figuren (Wachen kommen per SPAWN).
## A15: Beansprucht ein Mitspieler laut Profil dasselbe Haus wie eine schon stehende Site, bleibt seine offline (net_taken).
## Fenster des Mitspielers: Es schickt alle NET_PING_S den Befehl HQ {"what": "mark", "arg": "open"}; solange bezieht der Host die
## Etagen des Hauses (wie _process für das eigene Fenster) und schickt den Gründen-Spiegel est = {"code", "why", "owners", "rows"}.

const NET_SEND_S := 0.5        # Host: so oft wird verglichen, ob sich der Spiegel geändert hat
const NET_WINDOW_S := 3.0      # Host: so lange gilt ein Fenster-Ping
const NET_PING_S := 2.0        # Mitspieler: Ping-Abstand bei offenem Fenster


## Lokale Site im Mehrspieler (setup): Rolle und Spieler merken, beim Mitspieler den Partie-Kanal hören. Sonst NICHTS (ZEITPUNKT).
func _net_setup_local(main: Node) -> void:
	net_role = 2 if main.get("net_client") == true else 1
	player = Squads.LOCAL_PLAYER
	if net_role == 2:
		var net: Variant = main.call("net_session") if main.has_method("net_session") else null
		if net is Node and is_instance_valid(net) and (net as Node).has_signal("match_message"):
			(net as Node).connect("match_message", _net_on_match)


## Host: Site eines Mitspielers (ohne Fenster und Marken). Wird ab GO von der lokalen Site angelegt (_net_go).
func net_setup_remote(main: Node, p: int) -> void:
	_main = main
	_interiors = main.get("interiors")
	_crowd = main.get("crowd")
	_squad = Squads.squad_of_player(p)
	_npc_combat = main.get("npc_combat")
	_floor_life = main.get("floor_life")
	_lookouts = main.get("lookouts")
	_camera_rig = main.get("camera_rig")
	_sfx = main.get("sfx")
	_drops = main.get("weapon_drops")
	_navigation = main.get("navigation")
	_materials = main.get("materials")
	var hud = main.get("hud")
	_banner = hud.get("notoriety_banner") if hud != null else null
	var squads = main.get("faction_squads")
	_lights = squads.get("lights") if squads != null else null
	var combat = main.get("combat")
	var destruction = combat.get("destruction") if combat != null else null
	_props = destruction.get("props") if destruction != null else null
	player = p
	net_role = 1
	map_key = _map_key()
	PlayerHq.register_site(self, p)


## Takt im Mehrspieler (statt _physics_process): Host = der alte Takt + Alarm nach Team + Spiegel; Mitspieler = Fenster-Ping
func _net_physics(delta: float) -> void:
	if net_role == 2:
		_net_mirror_tick(delta)
		return
	if not _net_went:
		if _main == null or _main.get("net_wallets") == null:
			return   # ZEITPUNKT: vor GO entsteht nichts
		_net_went = true
		_net_go()
	_net_clock += delta
	_net_window_tick(delta)
	if entry != null:
		_clock += delta
		if not is_instance_valid(entry.body):
			_lost()
		else:
			_hold_snipers(delta)
			_tick -= delta
			if _tick <= 0.0:
				_tick = TICK
				_update_guards()
			if (record.get("upgrades", []) as Array).has("access"):
				_alarm_tick -= delta
				if _alarm_tick <= 0.0:
					_alarm_tick = ALARM_TICK
					_net_check_intruders()
	if player != Squads.LOCAL_PLAYER:
		_net_send_wait -= delta
		if _net_send_wait <= 0.0:
			_net_send_wait = NET_SEND_S
			var sig := "%s|%s|%s|%s" % [str(record), supply_problem(), str(guard_counts()), str(net_taken)]
			if sig != _net_sent:
				net_send()


## Host, ab GO: gespeichertes HQ dieser Site hinstellen (Profil bzw. Wallet-Kopie des Besitzers); die lokale Site legt danach die
## Sites der Mitspieler an. A15: ein Haus, das schon eine andere Site hat, bleibt für diesen Spieler offline.
func _net_go() -> void:
	var saved := PlayerHq.saved_record(map_key, player)
	if not saved.is_empty():
		var found = _entry_by_code(str(saved["code"]))
		if found != null and PlayerHq.is_hq(found):
			net_taken = true   # A15: der Mitspieler sieht es über seinen Spiegel ("taken")
		elif found != null:
			entry = found
			record = saved
			_activate(false)
	if player == Squads.LOCAL_PLAYER:
		_net_make_remotes()
	else:
		net_send()


## Lokale Site des Hosts: je nicht gegangenem Mitspieler aus START eine eigene Site
func _net_make_remotes() -> void:
	var start: Variant = _main.get("net_start")
	var players: Variant = (start as Dictionary).get("players", []) if start is Dictionary else []
	if not (players is Array):
		return
	for item: Variant in players:
		if not (item is Dictionary):
			continue
		var p := int((item as Dictionary).get("player", 0))
		if p <= 0 or p == player or PlayerHq.site(p) != null or Squads.squad_of_player(p) == null:
			continue
		var node: Node = (get_script() as Script).new()
		node.name = "PlayerHQ_%d" % p
		_main.add_child(node)
		node.call("net_setup_remote", _main, p)


## Host: Spiegel an den Besitzer dieser Site schicken (last = Ergebnis eines Befehls {"what", "arg", "why"})
func net_send(last := {}) -> void:
	if net_role != 1 or player == Squads.LOCAL_PLAYER or _main == null:
		return
	var net: Variant = _main.call("net_session") if _main.has_method("net_session") else null
	if not (net is Node) or not is_instance_valid(net) or not (net as Node).has_method("send_match"):
		return
	var why := supply_problem()
	var d := {"k": "hq", "record": record.duplicate(true), "supplied": why == "", "why": why, "guards": guard_counts(),
		"taken": net_taken}
	if _net_window_agent != null and is_instance_valid(_net_window_agent) and _net_clock < _net_window_until:
		d["est"] = _net_est_for(_net_window_agent)
	if not last.is_empty():
		d["last"] = last
	_net_sent = "%s|%s|%s|%s" % [str(record), why, str(d["guards"]), str(net_taken)]
	(net as Node).call("send_match", player, d)


## Host: Fenster des Mitspielers ist offen (Befehl HQ mark/open) – Etagen beziehen und Gründen-Spiegel schicken
func net_window_ping(agent) -> void:
	_net_window_agent = agent
	_net_window_until = _net_clock + NET_WINDOW_S
	_populate_tick = 0.0
	_net_window_tick(0.0)
	net_send()


func _net_window_tick(delta: float) -> void:
	if _net_window_agent == null or player == Squads.LOCAL_PLAYER:
		return
	if not is_instance_valid(_net_window_agent) or _net_clock >= _net_window_until:
		_net_window_agent = null
		return
	_populate_tick -= delta
	if _populate_tick > 0.0:
		return
	_populate_tick = 1.0
	var house = PlayerHq.building_of(_net_window_agent)
	if house != null and not PlayerHq.is_hq(house) and _floor_life != null and _floor_life.has_method("populate_all"):
		_floor_life.populate_all(house)
	if delta > 0.0:
		net_send()


## Gründen-Spiegel für das Haus, in dem der Agent steht: Kennung, Grund des Hosts, Zählung und Zeilen (ohne Figur)
func _net_est_for(agent) -> Dictionary:
	var house = PlayerHq.building_of(agent)
	if house == null:
		return {}
	var rows: Array = []
	for row: Dictionary in PlayerHq.owner_rows(house):
		rows.append({"id": str(row.get("id", "")), "level": int(row.get("level", 0)), "state": str(row.get("state", "")),
			"where": str(row.get("where", ""))})
	return {"code": PlayerHq.code_of(house), "why": PlayerHq.site_problem(agent), "owners": PlayerHq.owners_left(house).duplicate(true),
		"rows": rows}


## Host: Eindringlinge nach TEAM (A15) – Agenten und Gefolge des eigenen Teams tragen die Keycard (Koop: beide Spieler), alle
## anderen (auch fremde Agenten im Versus) lösen den Alarm aus
func _net_check_intruders() -> void:
	if _interiors == null or entry == null:
		return
	var team := int(_squad.get("team")) if _squad != null and is_instance_valid(_squad) and _squad.get("team") != null else 1
	for walker in _interiors.walkers_in(entry):
		if not is_instance_valid(walker) or walker.get("is_dead") == true:
			continue
		if walker.has_method("set_disguised") or walker.get("persuaded_by") != null:
			if Squads.team_of(walker) == team:
				continue   # Keycard: Agenten (auch geklont) und Gefolge des eigenen Teams
		_alarm(walker)


# --- Spiegel beim Mitspieler ---

func _net_on_match(d: Dictionary) -> void:
	match str(d.get("k", "")):
		"hq":
			_net_apply(d)
		"ledger":
			CyberLabs.net_set_ledger(d.get("entries", []))


func _net_apply(d: Dictionary) -> void:
	var rec := PlayerHq.clean_record(d.get("record", {}))
	var code := str(rec.get("code", ""))
	if code == "":
		entry = null
	elif entry == null or not is_instance_valid(entry.body) or CyberLabs.code_of(entry) != code:
		entry = _entry_by_code(code)
	record = rec if entry != null else {}
	_net_why = str(d.get("why", ""))
	var guards: Variant = d.get("guards", {})
	_net_guards = guards if guards is Dictionary else {}
	var taken := bool(d.get("taken", false))
	if taken and not net_taken:
		_post(PlayerHq.ERR_OFFLINE, PlayerHq.ALARM_TINT)
	net_taken = taken
	var est: Variant = d.get("est", null)
	if est is Dictionary:
		net_est = est
	_net_radar_visual()
	var last: Variant = d.get("last", null)
	if last is Dictionary and window != null and window.has_method("net_result"):
		window.call("net_result", last)


## Mitspieler: das Radar auf dem Dach nur als Bild (kein Prop, keine Logik – Zerstörung meldet der Host über radar_down)
func _net_radar_visual() -> void:
	var want := entry != null and is_instance_valid(entry.body) and not bool(record.get("radar_down", false))
	if not want:
		if _radar != null and is_instance_valid(_radar):
			_radar.queue_free()
		_radar = null
		return
	if _radar != null and is_instance_valid(_radar):
		return
	var body: Node3D = entry.body
	if not body.has_meta("radar_anchor") and _interiors != null and _interiors.has_method("enable_roof"):
		_interiors.enable_roof(entry)
	var foot := Vector3(0.0, entry.size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
	if body.has_meta("radar_anchor"):
		foot = body.get_meta("radar_anchor")
	var yaw := float(body.get_meta("radar_yaw")) if body.has_meta("radar_yaw") else 0.0
	_radar = HqRadar.build(body, foot, yaw, HqRadar.PLAYER_KEY, PlayerHq.TINT, null, _lights)


func _net_owners(house) -> Dictionary:
	var est := net_est
	if house != null and str(est.get("code", "")) == CyberLabs.code_of(house) and est.get("owners") is Dictionary:
		return (est["owners"] as Dictionary).duplicate(true)
	return {"left": 0, "floors": [], "checking": 1, "units": 0}


func _net_owner_rows(house) -> Array:
	var rows: Array = []
	var est := net_est
	if house == null or str(est.get("code", "")) != CyberLabs.code_of(house) or not (est.get("rows") is Array):
		return rows
	for row: Variant in est["rows"]:
		if row is Dictionary:
			var line: Dictionary = (row as Dictionary).duplicate()
			line["person"] = null
			rows.append(line)
	return rows


## Mitspieler: offenes Fenster meldet sich beim Host (Befehl HQ mark/open), damit er Etagen bezieht und den Gründen-Spiegel schickt
func _net_mirror_tick(delta: float) -> void:
	if window == null or not window.visible:
		_net_ping_wait = 0.0
		return
	_net_ping_wait -= delta
	if _net_ping_wait > 0.0:
		return
	_net_ping_wait = NET_PING_S
	var agent = window.get("agent")
	if agent == null or not is_instance_valid(agent):
		return
	var cmd = Command.make(Squads.LOCAL_PLAYER, Command.HQ, [agent])
	cmd.arg = {"what": "mark", "arg": "open"}
	VerbsAgent.run(cmd)
