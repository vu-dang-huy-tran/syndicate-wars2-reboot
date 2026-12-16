extends Node3D
## squad.gd – Die Spieler-Agenten: Aufstellung, Auswahl (einzeln/mehrere/alle)
## und Marschbefehle in Formation.

signal selection_changed
signal order_completed  # alle Agenten des letzten Befehls sind angekommen

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const Agent = preload("res://scripts/characters/agent.gd")
const SoftCoat = preload("res://scripts/characters/soft_coat.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## SPIELERFRAKTION (Nutzerwunsch 2026-10-05: „nicht nur EuroCorp spielen, sondern auch die anderen Fraktionen“): Die vier
## Agenten tragen den Körper ihrer Seite – EuroCorp den Agentenmantel wie bisher, die Kirche die Zelotenrobe, die Unguided
## die Punkjacke (PlayerFaction.look_role). Rein äußerlich: Tarnung, Polizei-Scan und Haltung der NPC fragen nie den Körper.
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## AUGMENTIERUNGEN aus dem Profil (CYBER LAB): Profiles.agent_mods liefert die Stufen je Körperteil, AgentMods setzt sie um
const Profiles = preload("res://scripts/mission/profiles.gd")
const AgentMods = preload("res://scripts/characters/agent_mods.gd")
## MULTIPLAYER STUFE 0 (2026-11-17): Es kann MEHRERE Trupps geben, je mit Besitzer (player), Team und Fraktion. Jeder Trupp
## meldet sich am Ende von spawn im Register an (Squads), seine Agenten tragen owner_player und eine Netz-ID
## (NetIds.build_id(KIND_AGENT, player * 16 + Platz)), und Zielen/Abzug liegen je Trupp in aim (PlayerAim). main.squad
## bleibt der Trupp des lokalen Spielers (Spieler 1); für ihn läuft spawn GENAU wie bisher.
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const PlayerAim = preload("res://scripts/net/player_aim.gd")

## Würfel-Kennung der Agentenkörper fremder Fraktionen (0-basierter Platz) – dieselbe wie die Agentenmarke im Editor
## (editor_markers: "AGENT-%d"), damit Vorschau und Spiel dasselbe Gesicht zeigen. Siehe build_body.
const LOOK_SEED := "AGENT-%d"

## Seitlicher Abstand im Marschraster. Eng gehalten, damit die Gruppe zusammen durch Türen, in ein Auto und
## vor allem in EINEN Fahrstuhl kommt: Mitfahren darf nur, wer höchstens Config.LIFT_REACH (2,5 m) von der
## Kabinenmitte steht, und beim alten Abstand von 0,9 m spreizte sich der Trupp über 2,2 m – der hinterste
## Agent stand dann zu weit weg und blieb einfach stehen.
## Enger als 0,5 m geht nicht: Jeder Agent hat einen Ausweich-Radius von 0,5 m (squad.spawn), ihre
## Mittelpunkte kommen also nie unter 1,0 m zusammen. Bei 0,62 m bleibt das Raster gerade noch stabil,
## statt dass sie sich gegenseitig herausschieben.
const SQUAD_SPACING := 0.62
## So weit darf ein eingerasteter Rasterplatz vom gewünschten abweichen, bevor der Agent lieber zum Ziel
## selbst läuft (siehe _formation_point).
const FORMATION_SNAP := 1.0
## Versatz der Agenten um den Zielpunkt (2x2-Raster).
const FORMATION := [
	Vector3(-SQUAD_SPACING, 0.0, -SQUAD_SPACING), Vector3(SQUAD_SPACING, 0.0, -SQUAD_SPACING),
	Vector3(-SQUAD_SPACING, 0.0, SQUAD_SPACING), Vector3(SQUAD_SPACING, 0.0, SQUAD_SPACING),
]

## MARSCHKOLONNE (Nutzerwunsch 2026-09-30: „Agenten sollen möglichst zusammen laufen, sich am besten nicht
## trennen“): Bei weiten Wegen führt der dem Ziel nächste Agent, die anderen laufen in seiner Spur – die Logik steckt
## in march_column.gd (dieselbe für alle Gruppen). Ziele auf einer Etage (snap = false) bleiben beim alten Raster.
const MarchColumn = preload("res://scripts/characters/march_column.gd")

var agents: Array[Agent] = []
## Fraktion, als die der Trupp gebaut wurde (PlayerFaction.current beim spawn). Bewusst hier und NICHT als `role` am
## Agenten: Etliche Stellen lesen node.get("role") == null als „kein Passant“ (npc_combat._faction_of, faction_squads,
## clone_role) – ein Agent mit role geriete in die Fehden der Stadt.
var faction: String = PlayerFaction.DEFAULT
## Besitzer (Spieler-Nummer, 1 = lokaler Spieler) und Team (Koop = gleiches Team, Versus = verschiedene) – Multiplayer Stufe 0
var player := 1
var team := 1
## Zielen und Abzug dieses Spielers in Weltkoordinaten (player_aim.gd); combat liest es statt Bildschirmpunkt und Auswahl
var aim: PlayerAim

## GEHEN ODER RENNEN (Nutzerwunsch 2026-10-01: „einmal klick sie gehen, doppelklick sie rennen“): Der Klick auf den Boden
## schickt die Auswahl im Gehtempo (agent.gd: WALK_SPEED), der Doppelklick im Renntempo. Der zweite Klick desselben
## Doppelklicks wiederholt den Befehl nicht, sondern stellt nur das Tempo um (run_upgrade): gleicher Weg, gleiche Kolonne,
## kein Zielsprung, kein neuer Spurbeginn. Beide Tempi laufen über agent.gait, das die Kolonne nicht anfasst.
## Radius, innerhalb dessen ein zweiter Klick als „derselbe“ Befehl gilt (der Doppelklick liegt Pixel daneben, 1 px ~ 5 cm)
const RUN_UPGRADE_RADIUS := 1.5

var _navigation: CityNavigation
var _pending: Array[Agent] = []
var _column = null   # MarchColumn der laufenden Kolonne (höchstens eine)
var _walk_click := {}   # letzter Geh-Klick: {"agents", "target", "snap"}; leer nach Rennen oder anderem Befehl
# _pending, _column und _walk_click sind je Trupp (Multiplayer Stufe 0): jeder Spieler hat seine eigene Kolonne und seinen Doppelklick


func _init() -> void:
	name = "Squad"
	aim = PlayerAim.new()


## opts (Multiplayer Stufe 0, nur Testtreiber/Netz über Squads.spawn_squad): player, team, faction. Ohne opts bzw. mit
## Spieler 1 GENAU der bisherige Ablauf (dieselben Würfe, dieselben Profilwerte, alle ausgewählt). Andere Spieler: _spawn_other.
func spawn(ctx: BuildContext, humanoids: HumanoidBuilder, navigation: CityNavigation, opts := {}) -> void:
	_navigation = navigation
	if opts.has("player"):
		player = int(opts["player"])
		team = int(opts.get("team", player))
	aim.player = player
	if player != Squads.LOCAL_PLAYER:
		_spawn_other(ctx, humanoids, navigation, opts)
		return
	# Multiplayer Stufe 1 (2026-11-17): Fraktion aus opts, falls angegeben (Mehrspieler: Fraktion aus der Lobby); ohne wie bisher
	faction = PlayerFaction.sanitize(opts.get("faction", PlayerFaction.current))
	var editor_test := _editor_test()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Agentenzahl aus opts.agents (START, EQUAL TEAMS 1..4); ohne Schlüssel
	# (Einzelspieler, Koop, Editor) wörtlich Config.SQUAD_SIZE wie bisher. Spieler 1 als EuroCorp mit n < 4 zieht
	# weniger Körperwürfe aus ctx.rng – auf allen Rechnern gleich (START trägt agents), Einzelspieler unberührt.
	var count := clampi(int(opts.get("agents", Config.SQUAD_SIZE)), 1, Config.SQUAD_SIZE)
	for i in count:
		var agent := Agent.new()
		agent.name = "Agent_%d" % (i + 1)
		agent.position = FORMATION[i % FORMATION.size()] * 1.2 + Vector3(0.0, Config.SIDEWALK_HEIGHT + 0.2, 0.0)
		if Terrain.active:
			# Gelände: auf den Boden an dieser Stelle (sonst stünde der Trupp bis zum Einsetzen durch die Mission
			# im Hügel und fiele durch die Welt)
			agent.position.y = Terrain.ground_at(agent.position.x, agent.position.z) + 0.2
		add_child(agent)
		if PlayerFaction.is_default(faction) and player == 1:
			# EuroCorp: genau der bisherige Bau – dieselben Würfe aus dem Stadtwürfel, die Menge danach bleibt bitgleich
			# (Multiplayer Stufe 1: nur Spieler 1 – auf jedem Rechner dieselben Würfe, siehe _spawn_other)
			agent.rig = humanoids.build(agent, Config.AGENT_HEIGHT, Config.ROLE_AGENT, false)
			_add_soft_coat(agent)
		else:
			agent.rig = build_body(humanoids, ctx.rng, agent, PlayerFaction.look_role(faction), i)
			if PlayerFaction.is_default(faction):
				_add_soft_coat(agent)   # Multiplayer Stufe 1: EuroCorp ab Spieler 2 trägt den Mantel wie im fremden Weg
		# Augmentierungen dieses Platzes (leer ohne Profil, im Editor-Testlauf und ohne Ausbau – dann wie bisher)
		var mods: Dictionary = {} if editor_test else Profiles.agent_mods(i)
		if opts.has("mods"):
			mods = _net_slot_mods(opts, i)   # Multiplayer Stufe 4 (2026-11-18): Mods aus START (nie aus dem Profil), überall gleich
		var speed := Config.AGENT_SPEED
		if not mods.is_empty():
			speed *= AgentMods.speed_mult(mods)   # BEINE: ins Grundtempo, nie in speed_factor (das schreibt die Marschkolonne um)
		# Agenten dürfen überall laufen: Gehwege, quer über die Fahrbahn und in Gebäude hinein. NAV_LAYERS_FREE (seit 2026-11-15
		# OHNE WALKWAY): Die Gehweg-Region trägt auch das Fahrbahn-Bit, die Zebra-Polygone gibt es für Agenten nicht mehr – an
		# ihren Enden blieben die Folgenden der Kolonne hängen (Kopf von city_navigation.gd).
		agent.setup(speed, Config.AGENT_RADIUS, Config.AGENT_HEIGHT, 0.5, navigation, Config.NAV_LAYERS_FREE)
		agent.nav_agent.avoidance_priority = 1.0  # Passanten weichen den Agenten aus, nicht umgekehrt
		agent.setup_agent(i + 1, Config.AGENT_WEAPONS[i % Config.AGENT_WEAPONS.size()], ctx.materials)
		# AGGRESSIONS-REGLER: zuletzt gewählte Stellung dieses Platzes (Profil); eine Mission kann sie danach vorgeben
		agent.stance = 0.0 if editor_test else Profiles.agent_stance(i)
		if opts.has("stance"):
			agent.stance = _net_slot_stance(opts, i)   # Multiplayer Stufe 4 (2026-11-18): Haltung aus START
		if not mods.is_empty():
			# Erst nach setup_agent: Dort bekommt der Agent seine Grundwerte, die Mods setzen darauf auf
			AgentMods.apply(agent, mods)
			# BRUST = INVENTAR-RASTER (Nutzer 2026-10-12, agent.grid_size): setup_agent hat das Katalog-Kit (ensure_inventory)
			# noch ohne Mods ins kleine 8 x 4-Raster gefüllt – mit der Brust-Stufe neu füllen, genau wie das Briefing es
			# anzeigt (BriefingData.free_kit). Eine Missionsausrüstung setzt mission_runner._place_squad erst danach, schon
			# mit dem richtigen Raster.
			agent.refit_inventory(true)
		agent.arrived.connect(_on_agent_arrived.bind(agent))
		agent.surgery_changed.connect(_on_agent_surgery.bind(agent))
		agents.append(agent)
	select_all()
	_register_agents()


## Trupp eines ANDEREN Spielers (Multiplayer Stufe 0): Name P<n>_Agent_<i>, Körper über build_body (Würfel gesichert und
## zurückgesetzt – damit ctx.rng und die Stadt unberührt bleiben), Mantel nur bei EuroCorp, keine Profil-Mods, Haltung 0,
## niemand ausgewählt (die Auswahl ist die Anzeige des lokalen Spielers).
## KÖRPERREGEL (Multiplayer Stufe 1, 2026-11-17): Spieler 1 als EuroCorp würfelt wie im lokalen Weg aus ctx.rng
## (humanoids.build) – so sieht er beim Mitspieler aus wie beim Host, und der Stadtwürfel läuft auf beiden Rechnern gleich
## weiter (main legt die Trupps aufsteigend an, Spieler 1 zuerst). Alle anderen: build_body ohne Wurf. Lokal und fremd
## unterscheiden sich nur in Auswahl, Ringen/Nummer, Profil-Mods und Profil-Haltung – keiner davon zieht eine Zufallszahl.
func _spawn_other(ctx: BuildContext, humanoids: HumanoidBuilder, navigation: CityNavigation, opts: Dictionary) -> void:
	faction = PlayerFaction.sanitize(opts.get("faction", PlayerFaction.current))
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Agentenzahl aus opts.agents wie im lokalen Weg (ohne Schlüssel Config.SQUAD_SIZE)
	var count := clampi(int(opts.get("agents", Config.SQUAD_SIZE)), 1, Config.SQUAD_SIZE)
	for i in count:
		var agent := Agent.new()
		agent.name = "P%d_Agent_%d" % [player, i + 1]
		agent.owner_player = player
		agent.position = FORMATION[i % FORMATION.size()] * 1.2 + Vector3(0.0, Config.SIDEWALK_HEIGHT + 0.2, 0.0)
		if Terrain.active:
			agent.position.y = Terrain.ground_at(agent.position.x, agent.position.z) + 0.2
		add_child(agent)
		if PlayerFaction.is_default(faction) and player == 1:
			agent.rig = humanoids.build(agent, Config.AGENT_HEIGHT, Config.ROLE_AGENT, false)
		else:
			agent.rig = build_body(humanoids, ctx.rng, agent, PlayerFaction.look_role(faction), i)
		if PlayerFaction.is_default(faction):
			_add_soft_coat(agent)
		# Multiplayer Stufe 4 (2026-11-18): Mods des Besitzers aus START (opts.mods) wie im lokalen Weg – ohne den Schlüssel wie bisher
		var mods: Dictionary = _net_slot_mods(opts, i) if opts.has("mods") else {}
		var speed := Config.AGENT_SPEED
		if not mods.is_empty():
			speed *= AgentMods.speed_mult(mods)
		agent.setup(speed, Config.AGENT_RADIUS, Config.AGENT_HEIGHT, 0.5, navigation, Config.NAV_LAYERS_FREE)
		agent.nav_agent.avoidance_priority = 1.0
		agent.setup_agent(i + 1, Config.AGENT_WEAPONS[i % Config.AGENT_WEAPONS.size()], ctx.materials)
		_hide_local_marks(agent)
		agent.stance = 0.0
		if opts.has("stance"):
			agent.stance = _net_slot_stance(opts, i)
		if not mods.is_empty():
			AgentMods.apply(agent, mods)
			agent.refit_inventory(true)   # Brust-Stufe = Inventar-Raster, wie im lokalen Weg
		agent.arrived.connect(_on_agent_arrived.bind(agent))
		agent.surgery_changed.connect(_on_agent_surgery.bind(agent))
		agents.append(agent)
	_register_agents()


## Multiplayer Stufe 0 (Schlussprüfung 2026-11-17): Auswahlring, schwacher Ring und Kopfnummer sind Bedienung des LOKALEN
## Spielers (VERTRAG I6). Ein Agent eines anderen Spielers trägt sie nicht – im Lauf mp2_drv stand sonst ein zweites Mal
## „1 2 3 4“ mit grünen Ringen in der Stadt. Der Setter selected stellt nur _ring/_ring_dim, und fremde Agenten werden nie
## ausgewählt; tot blendet health den schwachen Ring ohnehin aus.
static func _hide_local_marks(agent: Agent) -> void:
	for key in ["_ring", "_ring_dim", "_label"]:
		var mark: Variant = agent.get(key)
		if mark is Node3D:
			(mark as Node3D).visible = false


## Am Ende von spawn (Multiplayer Stufe 0): Besitzer und Netz-ID je Agent (Aufbau-ID aus Spieler und Platz, auf jedem
## Rechner gleich), dann ins Register. Keine Zufallszahl.
func _register_agents() -> void:
	for i in agents.size():
		agents[i].owner_player = player
		NetIds.assign(agents[i], NetIds.build_id(NetIds.KIND_AGENT, player * 16 + i))
	Squads.register_squad(self)


## Weicher Mantel (SoftBody3D, soft_coat.gd) für den EuroCorp-Agenten (Nutzerwunsch 2026-10-07: „die Mäntel sind total
## steif“). Nur die vier Agenten des Trupps tragen ihn – alle anderen Figuren behalten die starren Schöße. Der Knoten
## hängt am Agenten und kümmert sich selbst um Tod, Fahrzeug, Aufzug, Klon-Wechsel und Teleport. Ohne Trenchcoat im Rig
## (setup lehnt ab) bleibt alles beim Alten.
func _add_soft_coat(agent: Agent) -> void:
	var coat := SoftCoat.new()
	if coat.setup(agent, agent.rig):
		agent.add_child(coat)
	else:
		coat.free()


## Körper eines Agenten einer FREMDEN Fraktion (Kirche, Unguided) mit eigenem Würfel. Der Baukasten würfelt aus dem
## Stadtwürfel, und Zelot oder Punk ziehen andere und mehr Zahlen als der Agentenmantel – ohne eigenen Würfel sähe die
## ganze Menge danach anders aus, je nachdem, welche Seite man spielt. Darum wie editor_markers._figure_marker: Würfel
## sichern, aus LOOK_SEED säen, bauen, zurücksetzen. KEIN Wurf vor dem Bau – genau wie die Agentenmarke im Editor
## (editor_markers._agent_marker → _figure_marker mit squad_look): Beide Folgen müssen gleich bleiben, sonst zeigt die
## Vorschau ein anderes Gesicht als das Spiel. Agenten bleiben Männer (Vorlage der Originalsprites) und 1,8 m groß.
## Das Handy der Punks fällt weg: Die Ruhe-Animation höbe es sonst ans Ohr, und diese Pose gewinnt gegen den
## Zweihandgriff der Waffe (walker._animate_body).
## rng MUSS der Würfel des Baukastens sein (der ctx.rng, mit dem humanoids gebaut wurde), slot ist 0-basiert.
static func build_body(humanoids: HumanoidBuilder, rng: RandomNumberGenerator, parent: Node3D, look_role: String,
		slot: int) -> Dictionary:
	var saved_seed := rng.seed
	var saved_state := rng.state
	rng.seed = hash(LOOK_SEED % slot)
	var rig: Dictionary = humanoids.build(parent, Config.AGENT_HEIGHT, look_role, false)
	rng.seed = saved_seed
	rng.state = saved_state
	var phone: Variant = rig.get("phone")
	if phone is Node:
		(phone as Node).queue_free()
	rig["phone"] = null
	return rig


## Editor-Testlauf (F5 im Missionseditor)? Dann keine Augmentierungen – der Autor testet seine Mission, wie sie
## geschrieben ist. Profiles.suppressed regelt das schon (main.gd); der Blick auf main.from_editor ist die Sicherung,
## falls der Trupp vor dem Setzen gebaut wird.
func _editor_test() -> bool:
	if Profiles.suppressed:
		return true
	var host := get_parent()
	return host != null and host.get("from_editor") == true


## Agent auswählen. additive = true schaltet ihn zur bestehenden Auswahl hinzu/weg (Shift).
func select(index: int, additive := false) -> void:
	if index < 0 or index >= agents.size():
		return
	if additive:
		agents[index].selected = not agents[index].selected
	else:
		for i in agents.size():
			agents[i].selected = i == index
	selection_changed.emit()


func select_all() -> void:
	for agent in agents:
		agent.selected = true
	selection_changed.emit()


## Ausgewählte, lebende Agenten, die Befehle annehmen. NICHT dabei: wer im CYBER LAB auf dem OP-Tisch liegt
## (agent.in_surgery – Nutzer 2026-10-12: „In der Zeit kann ich den Agenten nicht steuern“). Er darf ausgewählt bleiben
## (Ring, Inventarfenster mit dem Fortschritt), aber jeder Weg, der Befehle verteilt – Laufen, Angriff, Fahrzeug, Aufzug,
## Schleifen, Waffenwechsel, Aufheben –, fragt diese Liste und geht so an ihm vorbei.
func selected_agents() -> Array[Agent]:
	var result: Array[Agent] = []
	for agent in agents:
		if agent.selected and agent.is_alive() and not agent.in_surgery():
			result.append(agent)
	return result


## Ausgewählte Agenten, die zu Fuß unterwegs sind (Insassen eines Autos fahren, sie laufen nicht).
func selected_on_foot() -> Array[Agent]:
	var result: Array[Agent] = []
	for agent in selected_agents():
		if agent.in_vehicle == null:
			result.append(agent)
	return result


## BEFEHLSGRUPPE (Multiplayer Stufe 0, 2026-11-17): Agenten eines Befehls, die zu Fuß Befehle annehmen – lebend, nicht im OP,
## nicht im Wagen; Reihenfolge erhalten. Für die Auswahl des lokalen Spielers (selected_agents()) genau selected_on_foot().
## Ausführer nehmen ihre Agenten aus dem Befehl und lesen nie agent.selected.
func on_foot(who: Array) -> Array[Agent]:
	var result: Array[Agent] = []
	for agent in who:
		if is_instance_valid(agent) and agent is Agent and agent.is_alive() and not agent.in_surgery() \
				and agent.in_vehicle == null:
			result.append(agent)
	return result


## Schickt die ausgewählten Agenten zum Ziel; mehrere stellen sich im Raster darum auf.
## Insassen eines Autos bleiben außen vor – sie bekommen den Klick als Fahrbefehl (vehicle_control.gd).
## snap = false: Das Ziel liegt auf einer Etage eines Hochhauses (building_interiors.click_target). Die Stadt-Karte
## kennt die Etage nicht, ihr nächster Punkt läge auf dem Gehweg draußen – der NavigationAgent rastet dann selbst
## auf der Karte seiner Etage ein.
## walk = true: im Gehtempo (einfacher Klick), sonst im Renntempo wie jeder andere Auftrag (Standard).
## Hülle für Altaufrufer (Multiplayer Stufe 0): die Auswahl des lokalen Spielers als Gruppe.
func move_selected(target: Vector3, snap := true, walk := false) -> void:
	move_group(selected_agents(), target, snap, walk)


## Marschbefehl für eine ausdrückliche Gruppe (Multiplayer Stufe 0): der Rumpf von move_selected mit group = on_foot(who).
func move_group(who: Array, target: Vector3, snap := true, walk := false) -> void:
	var group := on_foot(who)
	if group.is_empty():
		return
	_end_column(false)
	_pending = group.duplicate()
	_walk_click = {"agents": group.duplicate(), "target": target, "snap": snap} if walk else {}
	var slots := {}
	for i in group.size():
		var offset: Vector3 = FORMATION[i % FORMATION.size()] if group.size() > 1 else Vector3.ZERO
		slots[group[i]] = _formation_point(target, offset, snap)
	# click_scope: diese move_to-Aufrufe (und die der Kolonne) gehören zum Klickbefehl und behalten sein Tempo – jeder
	# andere Laufbefehl stellt den Agenten auf Rennen zurück (agent.move_to)
	Agent.click_scope = true
	for agent in group:
		agent.set_walking(walk)
	if snap and group.size() > 1:
		_column = MarchColumn.start(group, target, slots)
	if _column == null:
		for agent in group:
			agent.move_to(slots[agent])
	Agent.click_scope = false


## DOPPELKLICK: Lief der letzte Klickbefehl dieser Auswahl im Gehtempo zu (fast) demselben Ziel und gilt er für jeden
## noch (niemand hat inzwischen einen anderen Auftrag), wird nur das Tempo auf Rennen umgestellt – der Weg, die Kolonne
## und das Ziel bleiben. Liefert das unveränderte Ziel des ersten Klicks; Vector3.INF, wenn das nicht zutrifft –
## dann gibt der Aufrufer den Befehl als Rennen neu (move_selected).
## Hülle für Altaufrufer (Multiplayer Stufe 0): die Auswahl des lokalen Spielers als Gruppe.
func run_upgrade(target: Vector3, snap: bool) -> Vector3:
	return run_upgrade_group(selected_agents(), target, snap)


## Doppelklick-Umstellung für eine ausdrückliche Gruppe (Multiplayer Stufe 0): Rumpf von run_upgrade mit group = on_foot(who).
func run_upgrade_group(who: Array, target: Vector3, snap: bool) -> Vector3:
	if _walk_click.is_empty() or _pending.is_empty() or bool(_walk_click["snap"]) != snap:
		return Vector3.INF
	var old: Vector3 = _walk_click["target"]
	if Vector2(old.x - target.x, old.z - target.z).length() > RUN_UPGRADE_RADIUS or absf(old.y - target.y) > 1.5:
		return Vector3.INF
	var group := on_foot(who)
	var clicked: Array = _walk_click["agents"]
	if group.size() != clicked.size():
		return Vector3.INF
	for agent in group:
		if not clicked.has(agent) or not agent.is_walking():
			return Vector3.INF
	for agent in group:
		agent.set_walking(false)
	_walk_click = {}
	return old


## Rennen ist die ganze Auswahl nur, wenn keiner der Agenten zu Fuß stark verletzt ist (walker.can_run): Ein Verletzter hält
## die Kolonne auf Gehtempo (march_column._sync_pace), und das Zielsymbol zeigt Gehen (main._show_walk_target). Niemand = ja.
## Hülle für Altaufrufer (Multiplayer Stufe 0): die Auswahl des lokalen Spielers als Gruppe.
func selection_can_run() -> bool:
	return can_run(selected_agents())


## Darf die Gruppe rennen? (Multiplayer Stufe 0) Nur wenn keiner der zu Fuß Bereiten stark verletzt ist; niemand = ja.
func can_run(who: Array) -> bool:
	for agent in on_foot(who):
		if not agent.can_run():
			return false
	return true


## Platz eines Agenten im Raster. Der eingerastete Punkt kann weit vom gewünschten abweichen: Im Innenraum
## liegt neben dem Ziel schnell eine Trennwand oder der nächste Raum, und dann verteilt die Navigation den
## Trupp über das halbe Gebäude – gemessen 3,1 m Spreizung bei 0,9 m Rasterversatz, und damit kam nur noch
## ein Teil der Gruppe in den Fahrstuhl. Weicht der Platz zu weit ab, geht der Agent stattdessen zum Ziel
## selbst: lieber gedrängt zusammen als verstreut.


func _formation_point(target: Vector3, offset: Vector3, snap: bool) -> Vector3:
	if not snap:
		return target + offset
	var wish := target + offset
	var spot := _navigation.closest_point(wish)
	if Vector2(spot.x - wish.x, spot.z - wish.z).length() <= FORMATION_SNAP:
		return spot
	return _navigation.closest_point(target)


## Mittelpunkt der Auswahl (oder aller Agenten, falls keiner ausgewählt ist).
func selection_center() -> Vector3:
	var group := selected_agents()
	if group.is_empty():
		group = agents
	var sum := Vector3.ZERO
	for agent in group:
		sum += agent.global_position
	return sum / maxf(1.0, group.size())


func _on_agent_arrived(agent: Agent) -> void:
	# In der Kolonne erreichen die Folgenden laufend ihren wandernden Spurpunkt – das ist noch keine Ankunft
	if _column != null and _column.trailing(agent):
		return
	_pending.erase(agent)
	if _pending.is_empty():
		order_completed.emit()


## Operation im CYBER LAB begonnen (agent.begin_surgery): Der Agent kommt bei diesem Befehl nicht mehr an – aus der Liste der
## Erwarteten, sonst wartete order_completed auf ihn. Die Marschkolonne entlässt ihn selbst (march_column.usable: is_down).
func _on_agent_surgery(agent: Agent) -> void:
	if not agent.in_surgery() or not _pending.has(agent):
		return
	_pending.erase(agent)
	if _pending.is_empty():
		order_completed.emit()


# ==============================================================================
#  MARSCHKOLONNE (march_column.gd)
# ==============================================================================

func _physics_process(delta: float) -> void:
	if _column == null:
		return
	Agent.click_scope = true   # Spurpunkte und Plätze der Kolonne gehören zum Klickbefehl (Tempo bleibt, siehe move_selected)
	var verdict: int = _column.step(delta)
	Agent.click_scope = false
	if verdict != MarchColumn.RUNNING:
		_column = null


## Laufende Kolonne beenden (neuer Befehl). send_home: wer noch in der Spur lief, geht direkt auf seinen Platz.
func _end_column(send_home: bool) -> void:
	if _column != null:
		Agent.click_scope = true
		_column.cancel(send_home)
		Agent.click_scope = false
		_column = null


# ==============================================================================
#  MULTIPLAYER STUFE 4 (2026-11-18): Mods und Haltung je Platz aus START (main._spawn_net_squads, opts.mods/opts.stance)
# ==============================================================================

## Mods des Platzes i aus opts.mods (Array aus 4 Dicts {Teil: Stufe}) – wie Profiles.agent_mods: {} ohne Ausbau, sonst alle vier
## Teile (AgentMods.normalize). Kaputt oder fehlend = keine. Kein Zufall (AgentMods würfelt nicht – geprüft 2026-11-18).
static func _net_slot_mods(opts: Dictionary, i: int) -> Dictionary:
	var list: Variant = opts.get("mods")
	if not (list is Array) or i < 0 or i >= (list as Array).size() or not ((list as Array)[i] is Dictionary):
		return {}
	var raw: Dictionary = (list as Array)[i]
	if not AgentMods.has_any(raw):
		return {}
	return AgentMods.normalize(raw)


## Haltung (Aggressions-Regler) des Platzes i aus opts.stance (Array aus 4 Zahlen); fehlend = 0.0
static func _net_slot_stance(opts: Dictionary, i: int) -> float:
	var list: Variant = opts.get("stance")
	if not (list is Array) or i < 0 or i >= (list as Array).size():
		return 0.0
	var v: Variant = (list as Array)[i]
	return clampf(float(v), -1.0, 1.0) if (v is float or v is int) else 0.0
