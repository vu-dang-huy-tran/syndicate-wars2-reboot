extends Node
## cheat_console.gd – CHEAT-KONSOLE des Einzelspielers. Chat + Cheats (2026-11-22), Nutzerwunsch 2026-11-18: „im single player
## kann ich das chat eingabe benutzen um cheats einzugeben, stell mir ein cheat liste zsm zB um Waffen zu spawnen usw“.
##
## WER RUFT: scripts/ui/chat_line.gd (Knoten /root/ChatLine) legt diesen Knoten beim ERSTEN Konsolenbefehl per load() als Kind
## „CheatConsole“ an und ruft run(line, ctx, main) – nur ohne Netz-Sitzung und nur im Menü oder im Spiel; main ist dann
## get_tree().current_scene (main.gd ist Menü UND Spiel). Die Antwortzeilen ({"t", "k"}) zeigt ChatLine im selben Verlauf.
## Tab ruft complete(text) (Befehl, Waffe, Rolle, Wagentyp ergänzen).
##
## WAS ES TUT: Jeder Befehl ruft VORHANDENE Funktionen (VERTRAG chat 3.2) – private fremder Dateien nur über call()/get(); fremde
## Dateien werden nie geändert. Neue Haken gibt es nur in agent.gd (Meta cheat_god: apply_damage, take_hit, stun), profiles.gd
## (cheat_unlock_all, cheat_max_mods, is_unlocked) und free_roam_goal.gd (cheat_end).
## REGELN: Im Mehrspieler NICHTS (NO CHEATS IN MULTIPLAYER – /root/NetSession mit Zustand ≠ 0 oder main.net_game). Im Menü nur
## help, credits, unlock all, mods max (Profil-Teil) und fps; alles andere ONLY IN GAME. credits / unlock all / mods max schreiben
## DAUERHAFT ins aktive Profil (Entscheidung 2026-11-22). Gestrichen (VERTRAG 3.5): revive, police on/off, reveal, skip als
## „nächstes Ziel“ – sie antworten UNKNOWN COMMAND – TYPE HELP.
## STADTWÜRFEL (A8): Jeder Befehl, der etwas erzeugt (spawn, drop, nuke), sichert main.build_ctx.rng.state vorher und setzt ihn
## danach zurück (die Saat nie anfassen) – zusätzlich zu den eigenen Saaten der Erzeuger (crowd.spawn_unit mit look = Rolle ->
## humanoids.build_look, traffic.spawn_type_at). Die Konsole selbst würfelt nie.
## KOSTEN: Ohne Befehl läuft hier NICHTS – kein _process, kein _physics_process; nur die FPS-Anzeige hat einen 0,5-s-Takt,
## solange sie an ist. LOG: EINE Zeile „[CHEAT] <befehl>“ je erkanntem Befehl (notarget off druckt dazu die vorhandene
## [SETTLE]-Zeile von main.release_hold_fire). Agenten heißen in den Antworten nur „AGENT n“ (keine Personennamen).
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.4: VS PC (lokale Sitzung, local == true am
## Sitzungsknoten) zählt NICHT als Mehrspieler – die Konsole geht dort in Lobby und Spiel wie im Einzelspieler. Jeder angenommene
## Befehl außer help/fps setzt main.cheats_used (Feld von main; in E2 nur in ELIMINATION mit Wirkung: keine Auszahlung); im Modus
## ELIMINATION zeigt der erste Cheat eines Spiels einmal den Banner CHEATS USED – NO PAYOUT (mission_hud.post_banner). win/lose
## entscheiden in ELIMINATION über den Partieknoten „MatchVersus“ (cheat_end), sonst wie bisher.

const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Config = preload("res://scripts/config.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WorldEnvironmentBuilder = preload("res://scripts/world/world_environment_builder.gd")
const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")
const Modes = preload("res://scripts/data/modes.gd")   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Modus ELIMINATION (Banner, win/lose)

## PARTEIEN + GEFUEHL (E2) (2026-11-23): Befehle, die keinen Cheat zählen (main.cheats_used), Banner und Knotenname der Partie
const CHEAT_FREE := ["help", "fps"]
const TXT_CHEATS_USED := "CHEATS USED – NO PAYOUT"
const MATCH_NODE := "MatchVersus"

## Kontext – Spiegel von chat_line.gd (VERTRAG 2.1); dieses Skript lädt chat_line.gd nie
const CTX_NONE := 0
const CTX_MENU := 1
const CTX_LOADING := 2
const CTX_GAME := 3
## Spiegel von net_session.NODE_NAME – das Netzskript wird hier NIE geladen (Einzelspieler-Invariante E1)
const NET_NODE := "NetSession"

const KIND_OK := "ok"
const KIND_ERR := "err"
const KIND_INFO := "info"

const TXT_UNKNOWN := "UNKNOWN COMMAND – TYPE HELP"
const TXT_MULTI := "NO CHEATS IN MULTIPLAYER"
const TXT_ONLY_GAME := "ONLY IN GAME"
const TXT_NO_AGENT := "NO LIVING AGENT"
const TXT_NOT_YET := "NOT YET – WAIT FOR THE MISSION TO START"
const TXT_OVER := "MISSION ALREADY OVER"
const TXT_NO_STREET := "NO STREET NEAR THE CURSOR"
const TXT_UNKNOWN_WEAPON := "UNKNOWN WEAPON – TYPE HELP WEAPONS"
const TXT_UNKNOWN_ROLE := "UNKNOWN ROLE – CIVILIAN POLICE MILITIA ZEALOT PRIEST PUNK AGENT DOCTOR HOSTESS"
const TXT_UNKNOWN_CAR := "UNKNOWN CAR – SEDAN COUPE TAXI BIKE TRUCK POLICE VAN AMBULANCE FIRE GARBAGE"
const TXT_ROLES := "ROLES: CIVILIAN (CIV) · DOCTOR · HOSTESS · POLICE (COP) · MILITIA (SOLDIER) · ZEALOT (CHURCH) · PRIEST · PUNK (UNGUIDED) · AGENT (RIVAL)"
const TXT_CARS := "CARS: SEDAN COUPE TAXI BIKE TRUCK POLICE VAN AMBULANCE FIRE GARBAGE"
const TXT_NO_PROFILE := "NO ACTIVE PROFILE"
const TXT_PROFILE_OFF := "PROFILE IS OFF IN EDITOR TEST RUNS"
const TXT_SAVE_FAILED := "SAVE FAILED"

## Befehle (VERTRAG 3.2) und ihre Kurzformen. Reihenfolge = Tab-Ergänzung.
const COMMANDS := ["help", "give", "drop", "ammo", "heal", "god", "notarget", "speed", "teleport", "spawn", "killall",
	"clearwanted", "nuke", "rain", "time", "slowmo", "win", "lose", "skip", "credits", "unlock", "mods", "fps"]
const ALIASES := {"?": "help", "h": "help", "g": "give", "nt": "notarget", "tp": "teleport", "s": "spawn", "ka": "killall",
	"cw": "clearwanted", "sm": "slowmo", "cr": "credits"}
## Ohne laufende Welt (Hauptmenü): nur diese – alles andere ONLY IN GAME
const MENU_COMMANDS := ["help", "credits", "unlock", "mods", "fps"]

## Kurzformen der Waffen (VERTRAG 3.3). Genaue IDs (uzi, minigun, flamer, launcher, medikit, disrupter …) gehen immer; danach ein
## eindeutiger Anfang von ID oder Anzeigename. Koffer (cargo.gd) sind keine Waffen.
const WEAPON_SHORT := {
	"graviton": "graviton_gun", "grav": "graviton_gun",
	"mace": "electron_mace",
	"sniper": "long_range_rifle", "rifle": "long_range_rifle",
	"repulsor": "repulsor_rifle",
	"md9": "molecular_dissolver", "md-9": "molecular_dissolver", "dissolver": "molecular_dissolver", "knife": "molecular_dissolver",
	"nuke": "nuclear_grenade", "nuclear": "nuclear_grenade",
	"laser": "pulse_laser", "pulse": "pulse_laser",
	"lance": "plasma_lance", "plasma": "plasma_lance",
	"flame": "flamer",
	"rocket": "launcher",
	"he": "high_explosive", "explosive": "high_explosive",
	"mine": "ion_mine", "ion": "ion_mine",
	"remote": "remote_explosive", "c4": "remote_explosive",
	"persuader": "persuadertron", "persuader2": "persuadertron_2",
	"razor": "razor_wire", "wire": "razor_wire",
	"tripwire": "trigger_wire",
	"gas": "knockout_gas", "knockout": "knockout_gas",
	"psycho": "psycho_gas",
	"med": "medikit",
	"automed": "auto_medikit",
	"clone": "clone_shield",
	"sentry": "cerberus_iff", "cerberus": "cerberus_iff",
	"satellite": "satelite_rain", "sat": "satelite_rain",
	"chromo": "chromotap", "bubble": "chromotap",
	"stasis": "stasis_field",
	"dome": "displacertron", "displacer": "displacertron",
}

## Rollen (VERTRAG 3.3): Kurzform -> Config-Rolle
const ROLE_SHORT := {
	"civilian": Config.ROLE_CIVILIAN, "civ": Config.ROLE_CIVILIAN, "doctor": Config.ROLE_DOCTOR, "hostess": Config.ROLE_HOSTESS,
	"police": Config.ROLE_POLICE, "cop": Config.ROLE_POLICE, "militia": Config.ROLE_SOLDIER, "soldier": Config.ROLE_SOLDIER,
	"zealot": Config.ROLE_ZEALOT, "church": Config.ROLE_ZEALOT, "priest": Config.ROLE_PRIEST, "punk": Config.ROLE_PUNK,
	"unguided": Config.ROLE_PUNK, "agent": Config.ROLE_RIVAL_AGENT, "rival": Config.ROLE_RIVAL_AGENT,
}
## Waffe und Lebenspunkte je Rolle: Lebenspunkte gespiegelt aus mission_runner.ROLE_HEALTH (Zivilrollen dort 40 als Rückfall),
## Waffe nach dem Kommentar der Rollen in config.gd. "" = unbewaffnet.
const ROLE_KIT := {
	Config.ROLE_CIVILIAN: ["", 40.0], Config.ROLE_DOCTOR: ["", 40.0], Config.ROLE_HOSTESS: ["", 40.0],
	Config.ROLE_POLICE: ["uzi", 70.0], Config.ROLE_SOLDIER: ["minigun", 80.0], Config.ROLE_ZEALOT: ["electron_mace", 55.0],
	Config.ROLE_PRIEST: ["plasma_lance", 55.0], Config.ROLE_PUNK: ["uzi", 50.0], Config.ROLE_RIVAL_AGENT: ["uzi", 100.0],
}
## Anzeigename je Rolle: [Einzahl, Mehrzahl]
const ROLE_TITLE := {
	Config.ROLE_CIVILIAN: ["CIVILIAN", "CIVILIANS"], Config.ROLE_DOCTOR: ["DOCTOR", "DOCTORS"],
	Config.ROLE_HOSTESS: ["HOSTESS", "HOSTESSES"], Config.ROLE_POLICE: ["POLICE OFFICER", "POLICE"],
	Config.ROLE_SOLDIER: ["MILITIA SOLDIER", "MILITIA"], Config.ROLE_ZEALOT: ["ZEALOT", "ZEALOTS"],
	Config.ROLE_PRIEST: ["PRIEST", "PRIESTS"], Config.ROLE_PUNK: ["PUNK", "PUNKS"],
	Config.ROLE_RIVAL_AGENT: ["RIVAL AGENT", "RIVAL AGENTS"],
}
## Bodenfahrzeuge aus vehicle_builder.TYPES (Flugwagen lehnt traffic.spawn_type_at ab)
const CAR_TYPES := ["sedan", "coupe", "taxi", "bike", "truck", "police", "van", "ambulance", "fire", "garbage"]
## Regionen von city_navigation für den Straßenpunkt: draußen (Gehweg, Zebrastreifen, Fahrbahn) bzw. nur die Fahrbahn (Wagen)
const OUTDOOR_REGIONS := ["sidewalks", "crosswalks", "streets"]
const ROAD_REGIONS := ["streets"]
## Feuerpause der Stadt (main.HOLD_FIRE_SYSTEMS + Drohnen) für notarget
const NOTARGET_SYSTEMS := ["npc_combat", "police", "street_crime", "police_drones"]

const SNAP_REACH := 12.0          # so weit darf der Straßenpunkt vom Mauspunkt abweichen (waagerecht)
const GIVE_DROP_LIFT := 0.6       # GIVE ohne Platz: vor die Füße wie mission_runner._drop_at_feet
const TELEPORT_RING := 1.2        # jeder weitere Agent so weit um den Zielpunkt
const SPAWN_RING := 1.5           # jede weitere Figur so weit um den Zielpunkt
const SPAWN_MAX := 10
const HOSTILE_ALERT := 40.0       # Meta mission_hostile = Alarmradius (npc_combat greift den Trupp auf Sicht an)
const SPIDER_ALERT := 30.0
const DRONE_CREW := 2             # Besatzung statt Würfeln (police_drones.spawn_at)
const KILL_RANGE := 120.0         # killall: höchstens so weit vom Kamera-Pivot
const KILL_STRENGTH := 40.0       # wie mission_runner.KILL_STRENGTH: umfallen (Ragdoll) statt zerreißen
const SPEED_MIN := 0.25
const SPEED_MAX := 4.0
const SLOWMO_MIN := 0.1
const SLOWMO_MAX := 4.0
const SLOWMO_DEFAULT := 0.5
const HEAL_COLOR := Color(0.3, 1.0, 0.5)   # wie das Medikit / ACT_HEAL (mission_runner.COL_HEAL)
const META_GOD := &"cheat_god"
const META_SPEED := &"cheat_speed"
const FPS_LAYER := 205            # unter ChatLine (210), über Ladeschirm/Menü
const FPS_TICK := 0.5
const NUKE_EXCUSE := 4.0          # Strafgeld-Gedächtnis: Radius der Atombombe × das (wie ihr Alarm, combat._nuke)

## Übersicht (help) – höchstens 8 Zeilen samt Menü-Hinweis
const HELP_LINES := [
	"GIVE <WEAPON>|ALL (G) · DROP <WEAPON> · AMMO · HEAL · GOD · NOTARGET (NT)",
	"SPEED <0.25-4> · TELEPORT (TP) · SPAWN <ROLE> [1-10] [HOSTILE] (S)",
	"SPAWN CAR [TYPE] · SPAWN SPIDER [HOSTILE] · SPAWN DRONE · SPAWN SENTRY",
	"KILLALL (KA) · CLEARWANTED (CW) · NUKE · RAIN [ON|OFF] · TIME <0-1>",
	"SLOWMO [X] (SM) · WIN · LOSE · SKIP · FPS",
	"PROFILE, SAVED FOR GOOD: CREDITS <N> (CR) · UNLOCK ALL · MODS MAX",
	"HELP WEAPONS · HELP ROLES · HELP <COMMAND> · TAB COMPLETES · CURSOR = MOUSE",
]
const HELP_MENU := "IN THE MENU: CREDITS · UNLOCK ALL · MODS MAX · FPS – EVERYTHING ELSE IN GAME"
const HELP_TOPIC := {
	"help": "HELP · HELP WEAPONS · HELP ROLES · HELP <COMMAND>",
	"give": "GIVE <WEAPON> – TO THE SELECTED AGENTS (ELSE AGENT 1) · GIVE ALL – FULL KIT THAT FITS THE INVENTORY",
	"drop": "DROP <WEAPON> – A FULL WEAPON ON THE GROUND AT THE CURSOR",
	"ammo": "AMMO – FULL AMMO AND MEDIKITS FOR THE SELECTED AGENTS (ELSE AGENT 1)",
	"heal": "HEAL – ALL LIVING AGENTS TO FULL HEALTH AND STAMINA",
	"god": "GOD [ON|OFF] – AGENTS TAKE NO DAMAGE AND CANNOT BE STUNNED · BLASTS CAN STILL THROW THEM",
	"notarget": "NOTARGET (NT) [ON|OFF] – POLICE, GANGS AND DRONES HOLD FIRE, WANTED LEVEL CLEARS · MISSION SPIDERS STILL FIRE",
	"speed": "SPEED <0.25-4> – RUN SPEED OF ALL AGENTS (1 = NORMAL) · WALKING STAYS AT 3 M/S",
	"teleport": "TELEPORT (TP) – SELECTED AGENTS (ELSE AGENT 1) TO THE STREET AT THE CURSOR · OUTDOORS ONLY",
	"spawn": "SPAWN <ROLE> [1-10] [HOSTILE] · SPAWN CAR [TYPE] · SPAWN SPIDER [HOSTILE] · SPAWN DRONE · SPAWN SENTRY",
	"killall": "KILLALL (KA) – EVERY ARMED ENEMY IN VIEW (NOT SPIDERS OR DRONES)",
	"clearwanted": "CLEARWANTED (CW) – WANTED LEVEL OF ALL AGENTS TO ZERO",
	"nuke": "NUKE – NUCLEAR BLAST AT THE CURSOR · GOD MODE SHIELDS YOUR AGENTS",
	"rain": "RAIN [ON|OFF] – RAIN STARTS OR STOPS (NO ARGUMENT: TOGGLE)",
	"time": "TIME <0-1> – TIME OF DAY: 0 NIGHT, 1 DUSK",
	"slowmo": "SLOWMO (SM) [0.1-4] – GAME SPEED, 1 = NORMAL (NO ARGUMENT: 0.5 OR BACK TO NORMAL)",
	"win": "WIN · LOSE – END THE MISSION, BOOKED LIKE A REAL RESULT",
	"lose": "WIN · LOSE – END THE MISSION, BOOKED LIKE A REAL RESULT",
	"skip": "SKIP – SKIPS THE RUNNING CUTSCENE",
	"credits": "CREDITS (CR) <N> – ADDS CREDITS TO THE ACTIVE PROFILE (SAVED)",
	"unlock": "UNLOCK ALL – EVERY MISSION OF BOTH CAMPAIGNS PLAYABLE (SAVED, NO WINS ADDED)",
	"mods": "MODS MAX – ALL CYBER MODS OF THE SQUAD TO LEVEL 3 (SAVED, IN GAME AT ONCE)",
	"fps": "FPS – FRAME RATE AT THE TOP OF THE SCREEN (ON/OFF)",
}

## Zustand je Welt (Weltwechsel = andere Instanz von main): danach gelten god/notarget als AUS – die Agenten sind neu, die
## Feuerpause gehört der neuen Welt, Engine.time_scale setzt Session._change ohnehin auf 1.
var _world_id := 0
var _god := false
var _notarget := false
## FPS-Anzeige (bleibt über Szenenwechsel an: Kind dieses Knotens unter /root/ChatLine)
var _fps_layer: CanvasLayer = null
var _fps_label: Label = null


func _init() -> void:
	name = "CheatConsole"


# ==============================================================================
#  SCHNITTSTELLE (VERTRAG 3.1 / 5.1)
# ==============================================================================

## Eine Konsolenzeile ausführen. ctx: CTX_* (Spiegel chat_line.gd), main: current_scene. Rückgabe [{"t": TEXT, "k": ok|err|info}].
func run(line: String, ctx: int, main: Node) -> Array:
	var words := _words(line)
	if words.is_empty():
		return []
	if _in_multiplayer(main):
		return [_err(TXT_MULTI)]
	var cmd := _command_of(words[0])
	if cmd == "":
		return [_err(TXT_UNKNOWN)]
	var args: Array = []
	for i in range(1, words.size()):
		args.append(words[i])
	print("[CHEAT] %s" % " ".join(words))
	var in_game := ctx == CTX_GAME and _world_ok(main)
	if not in_game and not MENU_COMMANDS.has(cmd):
		return [_err(TXT_ONLY_GAME)]
	if in_game:
		_sync_world(main)
	if not CHEAT_FREE.has(cmd):
		_mark_cheat(main)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): vor dem Befehl – win/lose sieht das Feld schon
	match cmd:
		"help":
			return _cmd_help(args, in_game)
		"give":
			return _cmd_give(args, main)
		"drop":
			return _cmd_drop(args, main)
		"ammo":
			return _cmd_ammo(main)
		"heal":
			return _cmd_heal(main)
		"god":
			return _cmd_god(args, main)
		"notarget":
			return _cmd_notarget(args, main)
		"speed":
			return _cmd_speed(args, main)
		"teleport":
			return _cmd_teleport(main)
		"spawn":
			return _cmd_spawn(args, main)
		"killall":
			return _cmd_killall(main)
		"clearwanted":
			if _clear_wanted(main) < 0:
				return [_err("NO WANTED LEVEL ON THIS MAP")]
			return [_ok("WANTED LEVEL CLEARED")]
		"nuke":
			return _cmd_nuke(main)
		"rain":
			return _cmd_rain(args, main)
		"time":
			return _cmd_time(args, main)
		"slowmo":
			return _cmd_slowmo(args)
		"win":
			return _cmd_end(true, main)
		"lose":
			return _cmd_end(false, main)
		"skip":
			return _cmd_skip(main)
		"credits":
			return _cmd_credits(args)
		"unlock":
			return _cmd_unlock(args)
		"mods":
			return _cmd_mods(args, in_game, main)
		"fps":
			return [_ok("FPS ON" if _toggle_fps() else "FPS OFF")]
	return [_err(TXT_UNKNOWN)]


## TAB-ERGÄNZUNG (SOLL): die ganze Zeile mit ergänztem letztem Wort (eindeutig: mit Leerzeichen dahinter, sonst der gemeinsame
## Anfang aller Treffer); "" = nichts zu ergänzen. Klein geschrieben wie die Eingabe nach dem Zerlegen.
func complete(text: String) -> String:
	var lead := text.replace("\t", " ").strip_edges(true, false).to_lower()
	var slash := lead.begins_with("/")
	if slash:
		lead = lead.substr(1)
	var words := lead.split(" ", false)
	if words.is_empty():
		return ""
	var open := lead.ends_with(" ")
	var prefix := "" if open else String(words[words.size() - 1])
	var head := PackedStringArray()
	var count := words.size() if open else words.size() - 1
	for i in count:
		head.append(words[i])
	var pool: Array = []
	if head.is_empty():
		pool = COMMANDS.duplicate()
	else:
		match _command_of(head[0]):
			"give":
				if head.size() == 1:
					pool = _weapon_pool()
					pool.append("all")
			"drop":
				if head.size() == 1:
					pool = _weapon_pool()
			"spawn":
				if head.size() == 1:
					pool = ROLE_SHORT.keys().duplicate()
					pool.append_array(["car", "spider", "drone", "sentry"])
				elif head[1] == "car" and head.size() == 2:
					pool = CAR_TYPES.duplicate()
				else:
					pool = ["hostile"]
			"help":
				if head.size() == 1:
					pool = COMMANDS.duplicate()
					pool.append_array(["weapons", "roles"])
			"god", "notarget", "rain":
				if head.size() == 1:
					pool = ["on", "off"]
			"unlock":
				if head.size() == 1:
					pool = ["all"]
			"mods":
				if head.size() == 1:
					pool = ["max"]
	var hits: Array[String] = []
	for entry: Variant in pool:
		var word := String(entry)
		if word.begins_with(prefix) and not hits.has(word):
			hits.append(word)
	if hits.is_empty():
		return ""
	var done := hits[0] if hits.size() == 1 else _common_prefix(hits)
	if hits.size() > 1 and done.length() <= prefix.length():
		return ""   # mehrdeutig und nichts dazuzuschreiben
	var out := " ".join(head)
	if out != "":
		out += " "
	out += done
	if hits.size() == 1:
		out += " "
	return ("/" if slash else "") + out


# ==============================================================================
#  WAFFEN UND AUSRÜSTUNG
# ==============================================================================

## give <waffe> | give all – Regel von mission_runner._give NACHGEBAUT (im freien Spiel gibt es keinen Runner)
func _cmd_give(args: Array, main) -> Array:
	if args.is_empty():
		return [_err("GIVE <WEAPON> OR GIVE ALL – TYPE HELP WEAPONS")]
	var agents := _target_agents(main)
	if agents.is_empty():
		return [_err(TXT_NO_AGENT)]
	var arg := " ".join(PackedStringArray(args))
	if arg == "all":
		# Katalog-Kit des freien Spiels: set_loadout([]) -> ensure_inventory (ganzer Katalog, soweit das Raster reicht, ganzer
		# Gürtel). catalog_kit = true – am Missionsende bucht _record_result davon nichts als „behalten“ ins Profil.
		var parts := PackedStringArray()
		for agent in agents:
			agent.set_loadout([])
			_fill_ammo(agent, main)
			if String(agent.weapon_name) == "":
				agent.weapon_name = agent.first_wieldable()   # der Setter baut das Modell und meldet weapon_changed
			else:
				agent.weapon_changed.emit()
			parts.append("AGENT %d (%d ITEMS)" % [int(agent.number), (agent.loadout as Array).size()])
		return [_ok("FULL KIT: " + " · ".join(parts))]
	var found := _weapon_of(arg)
	if found.has("err"):
		return [_err(String(found["err"]))]
	var weapon := String(found["id"])
	var title := Weapons.display_name(weapon).to_upper()
	var given := PackedStringArray()
	var dropped := PackedStringArray()
	for agent in agents:
		if _give_one(agent, weapon, main):
			given.append(str(agent.number))
		else:
			dropped.append(str(agent.number))
	var out: Array = []
	if not given.is_empty():
		out.append(_ok("GIVEN: %s (AGENT %s)" % [title, ", ".join(given)]))
	if not dropped.is_empty():
		out.append(_err("NO ROOM – %s DROPPED (AGENT %s)" % [title, ", ".join(dropped)]))
	return out


## Ein Stück an einen Agenten – wie mission_runner._give (3075): die Waffe kommt DAZU mit voller Munition (schon getragen: die
## Munition wandert in den Vorrat), Gürtel höchstens Config.MEDIKIT_CARRY_MAX, in die Hand nur bei leerer Hand. Kein Platz im
## Raster: sie liegt vor seinen Füßen (false). Einziger Unterschied: Waffen ohne Magazin (full_ammo 0 = unbegrenzt) bekommen
## keinen Munitionseintrag.
func _give_one(agent, weapon: String, main) -> bool:
	var belt := Weapons.is_item(weapon)
	if agent.has_method("ensure_inventory"):
		agent.ensure_inventory()
	var known: bool = agent.carries(weapon) or String(agent.weapon_name) == weapon
	if not belt and not known and agent.has_method("can_take") and not bool(agent.can_take(weapon)):
		_drop_at_feet(agent, weapon, main)
		return false
	var added: Variant = agent.add_to_loadout(weapon)
	if added is bool and not bool(added) and not belt and not known:
		_drop_at_feet(agent, weapon, main)
		return false
	var full := WeaponStats.full_ammo(weapon)
	if full > 0:
		var before: int = int(agent.ammo.get(weapon, full)) if known else 0
		agent.ammo[weapon] = before + full
		if belt:
			agent.ammo[weapon] = mini(int(agent.ammo[weapon]), Config.MEDIKIT_CARRY_MAX)
	if not belt and String(agent.weapon_name) == "":
		agent.weapon_name = weapon   # der Setter baut das Modell und meldet weapon_changed
	else:
		agent.weapon_changed.emit()
	return true


func _drop_at_feet(agent, weapon: String, main) -> void:
	var drops = main.get("weapon_drops")
	if drops == null or not is_instance_valid(drops):
		return
	var feet: Vector3 = agent.global_position
	drops.place(weapon, feet + Vector3.UP * GIVE_DROP_LIFT, -1, false, Vector3.ZERO, false, "")


## drop <waffe> – volle Waffe am Mauspunkt (weapon_drops.place rastet selbst auf den Boden ein)
func _cmd_drop(args: Array, main) -> Array:
	if args.is_empty():
		return [_err("DROP <WEAPON> – TYPE HELP WEAPONS")]
	var found := _weapon_of(" ".join(PackedStringArray(args)))
	if found.has("err"):
		return [_err(String(found["err"]))]
	var weapon := String(found["id"])
	var drops = main.get("weapon_drops")
	if drops == null or not is_instance_valid(drops) or not drops.has_method("place"):
		return [_err("NO WEAPON DROPS ON THIS MAP")]
	var at := _cursor(main)
	var hold := _die_hold(main)
	var drop = drops.place(weapon, at, -1)
	_die_restore(hold)
	if drop == null:
		return [_err("DROP FAILED")]
	return [_ok("DROPPED: %s AT CURSOR" % Weapons.display_name(weapon).to_upper())]


## ammo – Zielagenten: volle Munition, Gürtel voll
func _cmd_ammo(main) -> Array:
	var agents := _target_agents(main)
	if agents.is_empty():
		return [_err(TXT_NO_AGENT)]
	var nums := PackedStringArray()
	for agent in agents:
		_fill_ammo(agent, main)
		agent.weapon_changed.emit()   # Kachel (agent_panel) zeigt Vorrat und Ladungen neu
		nums.append(str(agent.number))
	return [_ok("AMMO FULL (AGENT %s)" % ", ".join(nums))]


## Volle Munition. BEIM BAU GEPRÜFT (walker.gd 363 „Fehlt ein Eintrag, gilt die Waffe als VOLL“, combat._ammo_left 2547: ohne
## Eintrag = stats.ammo, Waffen ohne "ammo" = unbegrenzt): Für jede Waffe heißt „kein Eintrag“ voll – also löschen, aber nur, wo
## weniger als voll steht (mehr Vorrat aus GIVE/Aufheben bleibt). Gürtel auf MEDIKIT_CARRY_MAX, Zweitstücke mindestens voll.
## Das Magazin der Waffe in der Hand kommt sofort voll nach (Nachladen abgebrochen, combat._take_from_reserve aus dem vollen
## Vorrat) – sonst zeigte die Kachel bis zum nächsten Schuss ein leeres Magazin.
func _fill_ammo(agent, main) -> void:
	var store: Variant = agent.get("ammo")
	if not (store is Dictionary):
		return
	var ammo: Dictionary = store
	var ids: Array[String] = []
	for value: Variant in agent.loadout:
		ids.append(String(value))
	var hand := String(agent.weapon_name)
	if hand != "" and not ids.has(hand):
		ids.append(hand)
	for id: String in ids:
		if Weapons.is_item(id):
			ammo[id] = Config.MEDIKIT_CARRY_MAX
			continue
		var full := WeaponStats.full_ammo(id)
		if full > 0 and ammo.has(id) and int(ammo[id]) < full:
			ammo.erase(id)
	var spares: Variant = agent.get("spares")
	if spares is Array:
		for entry: Variant in spares:
			if entry is Dictionary:
				var spare_full := WeaponStats.full_ammo(String((entry as Dictionary).get("id", "")))
				if spare_full > 0:
					(entry as Dictionary)["ammo"] = maxi(int((entry as Dictionary).get("ammo", 0)), spare_full)
	_refill_magazine(agent, main)


func _refill_magazine(agent, main) -> void:
	var combat = main.get("combat")
	if combat == null or not is_instance_valid(combat) or not combat.has_method("_take_from_reserve"):
		return
	var guns: Variant = combat.get("_guns")
	if not (guns is Dictionary) or not (guns as Dictionary).has(agent):
		return
	var gun = (guns as Dictionary)[agent]
	if gun == null or String(gun.weapon_id) != String(agent.weapon_name):
		return
	var stats := WeaponStats.of(String(agent.weapon_name))
	var size := int(stats.get("mag", 0))
	if size <= 0:
		return
	gun.reload_ms = 0
	gun.mag_left = int(combat.call("_take_from_reserve", gun, stats, size))


## heal – alle lebenden Agenten voll (wie ACT_HEAL mit 100 %, dazu volle Ausdauer)
func _cmd_heal(main) -> Array:
	var n := 0
	for agent in _alive_agents(main):
		_heal_agent(agent)
		n += 1
	if n == 0:
		return [_err(TXT_NO_AGENT)]
	return [_ok("HEALED %d AGENT%s" % [n, "" if n == 1 else "S"])]


func _heal_agent(agent) -> void:
	agent.health = float(agent.max_health)   # Setter: Verletzung, Lebensbalken (health_changed)
	agent.stamina = 1.0
	Fx.heal_particles(agent, HEAL_COLOR)


# ==============================================================================
#  AGENTEN: GOD, NOTARGET, SPEED, TELEPORT
# ==============================================================================

## god [on|off] – Meta cheat_god an allen lebenden Agenten (Haken in agent.gd: apply_damage, take_hit, stun), einmal heilen
func _cmd_god(args: Array, main) -> Array:
	var want := _switch_arg(args, _god)
	if want < 0:
		return [_err("GOD [ON|OFF]")]
	_god = want == 1
	for agent in _all_agents(main):
		if _god:
			if agent.is_alive():
				agent.set_meta(META_GOD, true)
				_heal_agent(agent)
		elif agent.has_meta(META_GOD):
			agent.remove_meta(META_GOD)
	return [_ok("GOD MODE ON" if _god else "GOD MODE OFF")]


## notarget [on|off] – die vorhandene FEUERPAUSE der Stadt (main._hold_fire, main.gd 2597; Systeme wie HOLD_FIRE_SYSTEMS + Drohnen)
## und die Fahndung auf 0; AUS = main.release_hold_fire. Erst nach Missions-/Spielbeginn (vorher gehört die Pause dem Aufbau).
## Grenze: Spinnen einer Mission (eigene Alarmweite) feuern weiter.
func _cmd_notarget(args: Array, main) -> Array:
	var active := _notarget and _bool(main.get("_hold_fire_active"))
	var want := _switch_arg(args, active)
	if want < 0:
		return [_err("NOTARGET [ON|OFF]")]
	if want == 1:
		if not _mission_started(main):
			return [_err(TXT_NOT_YET)]
		if not main.has_method("_hold_fire"):
			return [_err("NOTARGET NOT AVAILABLE ON THIS MAP")]
		main.call("_hold_fire", NOTARGET_SYSTEMS)
		_notarget = true
		_clear_wanted(main)
		return [_ok("NOTARGET ON – NOBODY OPENS FIRE")]
	if active and main.has_method("release_hold_fire"):
		main.call("release_hold_fire")
	_notarget = false
	return [_ok("NOTARGET OFF")]


## speed <x> – Lauftempo aller Agenten, GENAU das Rezept von agent.install_mod (agent.gd 1251): speed im Verhältnis neu/alt,
## Obergrenze der Navigation mit, Gehende bleiben im Gehtempo (walk_gait). Der Faktor steht in Meta cheat_speed (1 = keine Meta).
## Ein späterer Einbau (install_mod) rechnet relativ weiter – der Cheat-Faktor bleibt dabei erhalten.
func _cmd_speed(args: Array, main) -> Array:
	if args.is_empty():
		var now := 1.0
		for agent in _alive_agents(main):
			if agent.has_meta(META_SPEED):
				now = float(agent.get_meta(META_SPEED))
				break
		return [_info("SPEED x%.1f – SPEED <0.25-4> CHANGES IT" % now)]
	var x := _float_arg(String(args[0]))
	if is_nan(x):
		return [_err("SPEED <0.25-4> – 1 = NORMAL")]
	x = clampf(x, SPEED_MIN, SPEED_MAX)
	var n := 0
	for agent in _alive_agents(main):
		var old := float(agent.get_meta(META_SPEED)) if agent.has_meta(META_SPEED) else 1.0
		agent.speed = float(agent.speed) * x / maxf(old, 0.01)
		var nav = agent.get("nav_agent")
		if nav != null and is_instance_valid(nav):
			nav.max_speed = float(agent.speed) * 3.0
		if agent.is_walking():
			agent.gait_goal = agent.walk_gait()
			agent.gait = agent.gait_goal
		if is_equal_approx(x, 1.0):
			if agent.has_meta(META_SPEED):
				agent.remove_meta(META_SPEED)
		else:
			agent.set_meta(META_SPEED, x)
		n += 1
	if n == 0:
		return [_err(TXT_NO_AGENT)]
	if is_equal_approx(x, 1.0):
		return [_ok("SPEED x1.0 – NORMAL")]
	return [_ok("SPEED x%.1f (ALL AGENTS)" % x)]


## teleport – Zielagenten (nicht im Wagen, nicht liegend, nicht im Aufzug) auf den Straßenpunkt am Mauszeiger, jeder weitere im
## Ring TELEPORT_RING (jeder Punkt eingerastet). Drinnen vorher interiors.put_outside (building_interiors.gd 5526), dann wie
## mission_runner._place_squad (743): Lage, Tempo 0, Halt (move_to auf die Stelle). Nur nach draußen – Etagen/Dächer bewusst nicht.
func _cmd_teleport(main) -> Array:
	var agents := _target_agents(main)
	if agents.is_empty():
		return [_err(TXT_NO_AGENT)]
	var spot := _street_point(main, _cursor(main))
	if not spot.is_finite():
		return [_err(TXT_NO_STREET)]
	var movers: Array = []
	for agent in agents:
		if agent.get("in_vehicle") != null or _bool(agent.get("is_down")) or _bool(agent.get("displaced")) \
				or _bool(agent.get("is_dead")):
			continue
		movers.append(agent)
	if movers.is_empty():
		return [_err("NOBODY TO TELEPORT – IN A CAR, DOWN OR IN A LIFT")]
	var squad = main.get("squad")
	if squad != null and is_instance_valid(squad) and squad.has_method("_end_column"):
		squad.call("_end_column", false)   # eine laufende Marschkolonne zöge sie sonst die alte Spur entlang zurück
	var interiors = main.get("interiors")
	for i in movers.size():
		var agent = movers[i]
		var at := spot
		if i > 0:
			var angle := TAU * float(i - 1) / float(maxi(movers.size() - 1, 1))
			var ring := _street_point(main, spot + Vector3(cos(angle), 0.0, sin(angle)) * TELEPORT_RING)
			if ring.is_finite():
				at = ring
		if interiors != null and is_instance_valid(interiors) and interiors.has_method("put_outside"):
			interiors.put_outside(agent)
		agent.global_position = at + Vector3.UP * 0.05
		agent.velocity = Vector3.ZERO
		agent.move_to(at)
	if main.has_method("_update_camera_floor"):
		main.call("_update_camera_floor")
	var rig = main.get("camera_rig")
	if rig != null and is_instance_valid(rig) and rig.has_method("focus_on"):
		rig.focus_on(spot)
	if movers.size() == 1:
		return [_ok("TELEPORTED AGENT %d" % int(movers[0].number))]
	return [_ok("TELEPORTED %d AGENTS" % movers.size())]


# ==============================================================================
#  ERZEUGEN: SPAWN (immer mit Würfel-Wache)
# ==============================================================================

func _cmd_spawn(args: Array, main) -> Array:
	if args.is_empty():
		return [_err(String(HELP_TOPIC["spawn"]))]
	var what := String(args[0])
	var rest: Array = args.slice(1)
	match what:
		"car", "cars":
			return _spawn_car(rest, main)
		"spider", "spiders":
			return _spawn_spider(rest, main)
		"drone", "drones":
			return _spawn_drone(main)
		"sentry", "sentries", "turret":
			return _spawn_sentry(main)
	var role := _role_of(what)
	if role == "":
		return [_err(TXT_UNKNOWN_ROLE)]
	var n := 1
	var hostile := false
	for value: Variant in rest:
		var word := String(value)
		if word == "hostile" or word == "enemy" or word == "enemies":
			hostile = true
			continue
		var count := _int_arg(word)
		if count < 0:
			return [_err("SPAWN <ROLE> [1-10] [HOSTILE]")]
		n = clampi(count, 1, SPAWN_MAX)
	return _spawn_people(role, n, hostile, main)


## spawn <rolle> [n] [hostile] – crowd.spawn_unit (crowd_spawner.gd 595) mit look = Rolle: build_look baut den Körper aus EIGENER
## Saat (Name der Figur) und setzt den Stadtwürfel zurück; die Würfel-Wache hier sichert ihn noch einmal. Unbewaffnet wie
## mission_runner 933 (equip("", null)) – und dann frei unterwegs wie die Stadt (controlled = false); bewaffnete stehen wie
## Missionsfiguren an der Stelle und wehren sich. hostile: Meta mission_hostile (npc_combat greift den Trupp auf Sicht an).
func _spawn_people(role: String, n: int, hostile: bool, main) -> Array:
	var crowd = main.get("crowd")
	if crowd == null or not is_instance_valid(crowd) or not crowd.has_method("spawn_unit"):
		return [_err("NO CROWD ON THIS MAP")]
	var spot := _street_point(main, _cursor(main))
	if not spot.is_finite():
		return [_err(TXT_NO_STREET)]
	var kit: Array = ROLE_KIT.get(role, ["", 40.0])
	var weapon := String(kit[0])
	var health := float(kit[1])
	var places: Array[Vector3] = [spot]
	for i in range(1, n):
		var angle := TAU * float(i - 1) / float(maxi(n - 1, 1))
		var ring := _street_point(main, spot + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RING)
		places.append(ring if ring.is_finite() else spot)
	var made := 0
	var hold := _die_hold(main)
	for at: Vector3 in places:
		var person = crowd.spawn_unit(role, at, weapon, health, role)
		if person == null:
			continue
		if weapon == "":
			person.equip("", null)   # spawn_unit baut immer ein Modell (Uzi als Rückfall) – unbewaffnet heißt ohne
			if not hostile:
				person.controlled = false
		if hostile:
			person.set_meta("mission_hostile", HOSTILE_ALERT)
		made += 1
	_die_restore(hold)
	if made == 0:
		return [_err("SPAWN FAILED")]
	var titles: Array = ROLE_TITLE.get(role, [role.to_upper(), role.to_upper()])
	var text := "SPAWNED %d %s" % [made, String(titles[0] if made == 1 else titles[1])]
	if made < n:
		text = "SPAWNED %d OF %d %s" % [made, n, String(titles[1])]
	return [_ok(text + (" (HOSTILE)" if hostile else ""))]


## spawn car [typ] – traffic.spawn_type_at (traffic.gd 789; eigener Würfel aus Saat, Typ und Lage), abgestellt längs der Fahrbahn
func _spawn_car(args: Array, main) -> Array:
	var traffic = main.get("traffic")
	if traffic == null or not is_instance_valid(traffic) or not traffic.has_method("spawn_type_at"):
		return [_err("NO TRAFFIC ON THIS MAP")]
	var car_type := "sedan" if args.is_empty() else String(args[0])
	if not CAR_TYPES.has(car_type):
		return [_err(TXT_UNKNOWN_CAR)]
	var spot := _street_point(main, _cursor(main), ROAD_REGIONS)
	if not spot.is_finite():
		return [_err("NO ROAD NEAR THE CURSOR")]
	var hold := _die_hold(main)
	var car = traffic.spawn_type_at(car_type, spot, true)
	_die_restore(hold)
	if car == null:
		return [_err("NO ROOM FOR A CAR HERE")]
	return [_ok("SPAWNED CAR: " + car_type.to_upper())]


## spawn spider [hostile] – spiders.spawn (spiders.gd 795) am Mauspunkt (Dach oder Straße); opts {} wie die freien Spinnen
## (main._spawn_free_spiders 1324: nur Lage und Blick), hostile wie eine feindliche Missionsspinne
func _spawn_spider(args: Array, main) -> Array:
	var spiders = main.get("spiders")
	if spiders == null or not is_instance_valid(spiders) or not spiders.has_method("spawn"):
		return [_err("NO SPIDERS ON THIS MAP")]
	var hostile := args.has("hostile") or args.has("enemy")
	var yaw := 0.0
	var rig = main.get("camera_rig")
	if rig != null and is_instance_valid(rig):
		yaw = float(rig.rotation.y)
	var opts := {"team": "hostile", "alert": SPIDER_ALERT} if hostile else {}
	var hold := _die_hold(main)
	var spider = spiders.spawn(_cursor(main), yaw, opts)
	_die_restore(hold)
	if spider == null:
		return [_err("NO SPIDERS ON THIS MAP")]
	return [_ok("SPAWNED SPIDER" + (" (HOSTILE)" if hostile else ""))]


## spawn drone – police_drones.spawn_at (police_drones.gd 2823) mit fester Besatzung statt Würfeln
func _spawn_drone(main) -> Array:
	var drones = main.get("police_drones")
	if drones == null or not is_instance_valid(drones) or not drones.has_method("spawn_at"):
		return [_err("NO DRONES ON THIS MAP")]
	var hold := _die_hold(main)
	var drone = drones.spawn_at(_cursor(main), DRONE_CREW)
	_die_restore(hold)
	if drone == null:
		return [_err("NO DRONES ON THIS MAP")]
	return [_ok("SPAWNED DRONE")]


## spawn sentry – je Zielagent zu Fuß ein eigener Cerberus-Turm: combat.sentries.deploy (sentries.gd 305) mit
## WeaponStats.of("cerberus_iff") – derselbe Weg wie combat._deploy_turret (5106), IFF wie beim Aufstellen
func _spawn_sentry(main) -> Array:
	var combat = main.get("combat")
	var sentries = combat.get("sentries") if combat != null and is_instance_valid(combat) else null
	if sentries == null or not is_instance_valid(sentries) or not sentries.has_method("deploy"):
		return [_err("NO SENTRIES ON THIS MAP")]
	var nums := PackedStringArray()
	var hold := _die_hold(main)
	for agent in _target_agents(main):
		if agent.get("in_vehicle") != null:
			continue
		sentries.deploy(agent, WeaponStats.of("cerberus_iff"))
		nums.append(str(agent.number))
	_die_restore(hold)
	if nums.is_empty():
		return [_err("NOBODY ON FOOT TO DEPLOY IT")]
	return [_ok("SENTRY DEPLOYED (AGENT %s)" % ", ".join(nums))]


# ==============================================================================
#  WELT: KILLALL, CLEARWANTED, NUKE, RAIN, TIME, SLOWMO
# ==============================================================================

## killall – jede lebende, bewaffnete Figur in crowd.pedestrians, die kein Gefolgsmann ist und als Feind gilt (Fraktionsrolle aus
## Config.FACTION_OF_ROLE oder Meta mission_hostile; die verbündete Fraktion der Spielerseite bleibt verschont), sichtbar im
## Kamerabild und höchstens KILL_RANGE vom Pivot. Getötet wie ACT_KILL (mission_runner._kill_unit 3041): ohne Täter, Strafgeld
## erlassen; der Stoß zeigt vom Pivot weg (kein Zufall). Spinnen und Drohnen nicht.
func _cmd_killall(main) -> Array:
	var crowd = main.get("crowd")
	var rig = main.get("camera_rig")
	if crowd == null or not is_instance_valid(crowd) or rig == null or not is_instance_valid(rig):
		return [_info("NO ENEMIES IN VIEW")]
	var cam = rig.get("camera")
	if not (cam is Camera3D) or not is_instance_valid(cam):
		return [_info("NO ENEMIES IN VIEW")]
	var center: Vector3 = rig.global_position
	var ally := String(PlayerFaction.ALLIES.get(PlayerFaction.current, ""))
	var penalties = null
	var runner = main.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		penalties = runner.get("penalties")
	var victims: Array = []
	var people: Variant = crowd.get("pedestrians")
	if not (people is Array):
		return [_info("NO ENEMIES IN VIEW")]
	for p in people:
		if not is_instance_valid(p) or _bool(p.get("is_dead")) or float(p.get("health")) <= 0.0:
			continue
		if String(p.get("weapon_name")) == "" or p.get("persuaded_by") != null or p.get("in_vehicle") != null:
			continue
		if not p.has_meta("mission_hostile"):
			var faction := String(Config.FACTION_OF_ROLE.get(String(p.get("role")), ""))
			if faction == "" or (ally != "" and faction == ally):
				continue
		var at: Vector3 = p.global_position
		if not p.is_visible_in_tree() or _flat(at, center) > KILL_RANGE:
			continue
		if not (cam as Camera3D).is_position_in_frustum(at + Vector3.UP):
			continue
		victims.append(p)
	for p in victims:
		if penalties != null and is_instance_valid(penalties) and penalties.has_method("excuse"):
			penalties.excuse(p)   # ein Tod aus der Regie geht nie aufs Konto des Trupps (wie _kill_unit)
		var push: Vector3 = p.global_position - center
		push.y = 0.0
		if push.length_squared() < 0.01:
			push = Vector3.FORWARD
		p.set_last_hit(KILL_STRENGTH, p.global_position + Vector3.UP, "blast")
		p.apply_damage(float(p.max_health) + 1.0, push.normalized(), true)
	if victims.is_empty():
		return [_info("NO ENEMIES IN VIEW")]
	return [_ok("KILLED %d ENEM%s" % [victims.size(), "Y" if victims.size() == 1 else "IES"])]


## clearwanted – Fahndung aller Agenten auf 0 (notoriety._set_level, notoriety.gd 814; meldet stage_changed). BEIM BAU GEPRÜFT:
## Es gibt keine bleibende Untergrenze – SEEN_FLOOR/SEEN_DRAWN_FLOOR hebt _raise_floor nur bei einem neuen Anlass (gezeigte Waffe
## unter Zeugen, Angriff gesehen …), _seen_ms zählt nur ab Stufe 2. Wer danach weiter offen eine Waffe zeigt, steigt wie sonst.
## -1 = kein Fahndungssystem.
func _clear_wanted(main) -> int:
	var noto = main.get("notoriety")
	var squad = main.get("squad")
	if noto == null or not is_instance_valid(noto) or not noto.has_method("_set_level") or squad == null:
		return -1
	var n := 0
	for agent in _all_agents(main):
		noto.call("_set_level", agent, 0.0)
		n += 1
	return n


## nuke – combat._nuke (combat.gd 5262: Pilz, Kamerafahrt, Druckwelle) am Mauspunkt mit Schütze null = anonym. BEIM BAU GEPRÜFT
## (nur gelesen): null ist auf dem ganzen Weg vorgesehen – explosion_caused-Empfänger (notoriety._responsible, police_response,
## npc_combat, floor_life, police_crews, mission_penalties) nehmen null, shoves.blame_next(null), shockwave.start („darf null
## sein“), _blast/_damage_walker (shooter null = kein Täter), _chain_charges(agent = null). In einer Mission wird das Strafgeld wie
## bei der Regelaktion EXPLODE erlassen (penalties.note_script_blast VOR dem Knall).
func _cmd_nuke(main) -> Array:
	var combat = main.get("combat")
	if combat == null or not is_instance_valid(combat) or not combat.has_method("_nuke"):
		return [_err("NO COMBAT ON THIS MAP")]
	var at := _cursor(main)
	var stats := WeaponStats.of("nuclear_grenade")
	var runner = main.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		var penalties = runner.get("penalties")
		if penalties != null and is_instance_valid(penalties) and penalties.has_method("note_script_blast"):
			penalties.note_script_blast(at, float(stats.get("radius", 16.0)) * NUKE_EXCUSE)
	var hold := _die_hold(main)
	combat.call("_nuke", at, stats, null)
	_die_restore(hold)
	return [_ok("NUKE AT CURSOR")]


## rain [on|off] – weather.set_rain (weather.gd 195) mit Übergang; ohne Argument umschalten nach weather._rain_target
func _cmd_rain(args: Array, main) -> Array:
	var weather = main.get("weather")
	if weather == null or not is_instance_valid(weather) or not weather.has_method("set_rain"):
		return [_err("NO WEATHER ON THIS MAP")]
	var target: Variant = weather.get("_rain_target")
	var now_on := (target is float or target is int) and float(target) >= 0.5
	var want := _switch_arg(args, now_on)
	if want < 0:
		return [_err("RAIN [ON|OFF]")]
	weather.set_rain(want == 1, false)
	return [_ok("RAIN ON" if want == 1 else "RAIN OFF")]


## time <0..1> – WorldEnvironmentBuilder.apply_dusk (world_environment_builder.gd 164; zur Laufzeit wie der Editor-Regler), danach
## die Menü-Faktoren exposure/ambient neu auf die eben gebauten Weltwerte (GraphicsSettings.apply_key, WORLD_BASE_META – nichts
## gespeichert)
func _cmd_time(args: Array, main) -> Array:
	if args.is_empty():
		return [_err("TIME <0-1> – 0 NIGHT, 1 DUSK")]
	var t := _float_arg(String(args[0]))
	if is_nan(t):
		return [_err("TIME <0-1> – 0 NIGHT, 1 DUSK")]
	t = clampf(t, 0.0, 1.0)
	var env: Variant = main.get("environment")
	if not (env is Environment):
		return [_err("NO SKY ON THIS MAP")]
	WorldEnvironmentBuilder.apply_dusk(main, env as Environment, t)
	var world := GraphicsSettings.world_from(main)
	for key: String in ["exposure", "ambient"]:
		GraphicsSettings.apply_key(key, GraphicsSettings.get_value(key), world)
	return [_ok("TIME %.2f (0 NIGHT – 1 DUSK)" % t)]


## slowmo [x] – Engine.time_scale (Session._change setzt ihn bei jedem Szenenwechsel auf 1); ohne Argument 0,5 <-> 1
func _cmd_slowmo(args: Array) -> Array:
	var x := SLOWMO_DEFAULT
	if args.is_empty():
		if not is_equal_approx(Engine.time_scale, 1.0):
			x = 1.0
	else:
		x = _float_arg(String(args[0]))
		if is_nan(x):
			return [_err("SLOWMO [0.1-4] – 1 = NORMAL")]
		x = clampf(x, SLOWMO_MIN, SLOWMO_MAX)
	Engine.time_scale = x
	if is_equal_approx(x, 1.0):
		return [_ok("SLOWMO OFF")]
	return [_ok("SLOWMO %.2f" % x)]


# ==============================================================================
#  MISSION: WIN, LOSE, SKIP
# ==============================================================================

## win / lose – Mission: mission_runner._end (3391; derselbe Weg wie die Regelaktionen WIN/FAIL – BUCHT wie ein echtes Ergebnis,
## im Editor-Testlauf nicht). Freies Spiel: free_goal.cheat_end (Haken free_roam_goal.gd).
## PARTEIEN + GEFUEHL (E2) (2026-11-23): ZUERST im Modus ELIMINATION der Partieknoten „MatchVersus“ (fester Name unter main) –
## cheat_end(won) entscheidet sofort (Grund CHEAT); fehlt er oder seine Funktion, weiter wie bisher
func _cmd_end(won: bool, main) -> Array:
	if str(main.get("game_mode")) == Modes.ELIMINATION:
		var mv = main.get_node_or_null(MATCH_NODE)
		if mv != null and is_instance_valid(mv) and mv.has_method("cheat_end"):
			mv.call("cheat_end", won)
			return [_ok("MATCH WON (CHEAT)" if won else "MATCH LOST (CHEAT)")]
	var runner = main.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		if _bool(runner.get("ended")):
			return [_err(TXT_OVER)]
		if not _bool(runner.get("started")):
			return [_err(TXT_NOT_YET)]
		runner.call("_end", won, "MISSION COMPLETE" if won else "MISSION FAILED")
		return [_ok("MISSION WON (CHEAT)" if won else "MISSION LOST (CHEAT)")]
	var goal = main.get("free_goal")
	if goal != null and is_instance_valid(goal) and goal.has_method("cheat_end"):
		if _bool(goal.get("ended")):
			return [_err(TXT_OVER)]
		if not _bool(goal.get("started")):
			return [_err(TXT_NOT_YET)]
		goal.cheat_end(won)
		return [_ok("MISSION WON (CHEAT)" if won else "MISSION LOST (CHEAT)")]
	return [_err("NO MISSION RUNNING")]


## skip – nur eine laufende Zwischensequenz (cutscene_player.net_skip, 553 = wie Esc samt Stimme aus). Ziele sind Bedingungen über
## den Weltzustand, kein Erledigt-Schalter (VERTRAG 3.5) – „nächstes Ziel“ gibt es darum nicht, win beendet.
func _cmd_skip(main) -> Array:
	var runner = main.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		var cutscenes = runner.get("cutscenes")
		if cutscenes != null and is_instance_valid(cutscenes) and _bool(cutscenes.get("playing")) \
				and cutscenes.has_method("net_skip"):
			cutscenes.net_skip()
			return [_ok("CUTSCENE SKIPPED")]
	return [_info("NOTHING TO SKIP – WIN ENDS THE MISSION")]


# ==============================================================================
#  PROFIL: CREDITS, UNLOCK ALL, MODS MAX (dauerhaft)
# ==============================================================================

## credits <n> – Profiles.earn (profiles.gd 797; speichert, zählt auch stats.credits_earned)
func _cmd_credits(args: Array) -> Array:
	if args.is_empty():
		return [_err("CREDITS <AMOUNT> – E.G. CREDITS 5000")]
	var n := _int_arg(String(args[0]))
	if n <= 0:
		return [_err("CREDITS <AMOUNT> – E.G. CREDITS 5000")]
	n = mini(n, Profiles.CREDITS_MAX)
	var why := _profile_problem()
	if why != "":
		return [_err(why)]
	var profile := Profiles.active()
	var result := Profiles.earn(profile, n)
	if result != "":
		return [_err(_profile_error(result))]
	return [_ok("CREDITS +%d – NOW %d CR" % [n, int(profile.get("credits", 0))])]


## unlock all – Profiles.cheat_unlock_all (Merkmal cheat_unlocked, is_unlocked; keine Siege)
func _cmd_unlock(args: Array) -> Array:
	if not args.is_empty() and String(args[0]) != "all":
		return [_err("UNLOCK ALL")]
	var why := _profile_problem()
	if why != "":
		return [_err(why)]
	var result := Profiles.cheat_unlock_all(Profiles.active())
	if result != "":
		return [_err(_profile_error(result))]
	return [_ok("ALL MISSIONS UNLOCKED")]


## mods max – Profil: Profiles.cheat_max_mods (alle Plätze, alle Teile auf Shop.MOD_MAX); im Spiel dazu je lebendem Agent
## install_mod je Teil (agent.gd 1251: Tempo, Raster refit_inventory, Werte über AgentMods.apply). Im Editor-Testlauf gibt es kein
## Profil – der Weltteil läuft trotzdem (nur für diesen Lauf).
func _cmd_mods(args: Array, in_game: bool, main) -> Array:
	if not args.is_empty() and String(args[0]) != "max":
		return [_err("MODS MAX")]
	var out: Array = []
	var saved := false
	var why := _profile_problem()
	if why == "":
		var result := Profiles.cheat_max_mods(Profiles.active())
		if result == "":
			saved = true
		else:
			why = _profile_error(result)
	var upgraded := -1
	if in_game:
		upgraded = 0
		for agent in _alive_agents(main):
			if not agent.has_method("install_mod"):
				continue
			for part: String in Shop.PARTS:
				agent.install_mod(part, Shop.MOD_MAX)
			upgraded += 1
	if saved:
		if upgraded < 0:
			out.append(_ok("MODS MAXED – PROFILE SAVED"))
		else:
			out.append(_ok("MODS MAXED – PROFILE SAVED, %d AGENT%s UPGRADED" % [upgraded, "" if upgraded == 1 else "S"]))
		return out
	out.append(_err(why))
	if upgraded > 0:
		out.append(_ok("MODS MAXED – %d AGENT%s UPGRADED FOR THIS RUN" % [upgraded, "" if upgraded == 1 else "S"]))
	return out


func _profile_problem() -> String:
	if Profiles.suppressed:
		return TXT_PROFILE_OFF
	if Profiles.active().is_empty():
		return TXT_NO_PROFILE
	return ""


func _profile_error(code: String) -> String:
	if code == Profiles.ERR_SAVE:
		return TXT_SAVE_FAILED
	if code == Profiles.ERR_NO_USER:
		return TXT_NO_PROFILE
	return code


# ==============================================================================
#  HILFE
# ==============================================================================

func _cmd_help(args: Array, in_game: bool) -> Array:
	var out: Array = []
	if args.is_empty():
		if not in_game:
			out.append(_info(HELP_MENU))
		for line: Variant in HELP_LINES:
			out.append(_info(String(line)))
		return out
	var topic := String(args[0])
	if topic in ["weapons", "weapon", "w", "guns"]:
		return _weapon_help()
	if topic in ["roles", "role", "cars", "car"]:
		return [_info(TXT_ROLES), _info(TXT_CARS)]
	var cmd := _command_of(topic)
	if cmd != "" and HELP_TOPIC.has(cmd):
		return [_info(String(HELP_TOPIC[cmd]))]
	return [_err(TXT_UNKNOWN)]


## help weapons – alle 30 IDs (leicht nach schwer, Weapons.ordered) mit ihren Kurzformen, vier je Zeile
func _weapon_help() -> Array:
	var shorts := {}
	for key: Variant in WEAPON_SHORT.keys():
		var id := String(WEAPON_SHORT[key])
		if String(key) == id:
			continue
		if not shorts.has(id):
			shorts[id] = PackedStringArray()
		var list: PackedStringArray = shorts[id]
		list.append(String(key).to_upper())
		shorts[id] = list
	var out: Array = [_info("WEAPONS – ID, SHORT FORM OR ANY UNIQUE START (GIVE GRAV, GIVE LONG RANGE RIFLE)")]
	var row := PackedStringArray()
	for id: String in Weapons.ordered():
		var entry := id.to_upper()
		if shorts.has(id):
			entry += " (" + "/".join(shorts[id]) + ")"
		row.append(entry)
		if row.size() == 4:
			out.append(_info(" · ".join(row)))
			row = PackedStringArray()
	if not row.is_empty():
		out.append(_info(" · ".join(row)))
	return out


# ==============================================================================
#  FPS-ANZEIGE (eigenes CanvasLayer-Kind „CheatFps“, Takt nur solange an)
# ==============================================================================

## An/aus. true = jetzt an. Unten rechts (Nachtrag 2026-11-22), 12 px, gedimmt; bleibt über Szenenwechsel an (hängt unter /root/ChatLine).
func _toggle_fps() -> bool:
	if _fps_layer != null and is_instance_valid(_fps_layer):
		_fps_layer.queue_free()
		_fps_layer = null
		_fps_label = null
		return false
	var layer := CanvasLayer.new()
	layer.name = "CheatFps"
	layer.layer = FPS_LAYER
	var label := Label.new()
	label.name = "Fps"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Nachtrag 2026-11-22 (Test-Befund): oben in der Mitte lag die Anzeige auf den Lebensbalken der Agentenleiste –
	# jetzt unten rechts, über der Ping-Zeile des Mehrspieler-HUD (net_hud: Rand 12, Zeile ~17 px)
	label.anchor_left = 1.0
	label.anchor_right = 1.0
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_left = -360.0
	label.offset_right = -12.0
	label.offset_top = -52.0
	label.offset_bottom = -34.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.72))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	layer.add_child(label)
	var timer := Timer.new()
	timer.name = "Tick"
	timer.wait_time = FPS_TICK
	timer.autostart = true
	timer.timeout.connect(_fps_tick)
	layer.add_child(timer)
	add_child(layer)
	_fps_layer = layer
	_fps_label = label
	_fps_tick()
	return true


func _fps_tick() -> void:
	if _fps_label == null or not is_instance_valid(_fps_label):
		return
	var fps := Engine.get_frames_per_second()
	var cpu := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_fps_label.text = "%d FPS · %.1f MS · CPU %.1f MS" % [roundi(fps), 1000.0 / maxf(fps, 1.0), cpu]


# ==============================================================================
#  HILFEN: Zerlegen, Ziele, Mauspunkt, Straßenpunkt, Würfel-Wache
# ==============================================================================

## Klein, Tabs zu Leerzeichen, führende „/“ weg, an Leerzeichen zerlegt (leere Teile fallen weg)
func _words(line: String) -> PackedStringArray:
	var s := line.replace("\t", " ").strip_edges().to_lower()
	while s.begins_with("/"):
		s = s.substr(1)
	return s.split(" ", false)


## Kanonischer Befehl ("" = unbekannt, auch für die gestrichenen revive/police/reveal)
func _command_of(word: String) -> String:
	var w := word.to_lower()
	if ALIASES.has(w):
		return String(ALIASES[w])
	return w if COMMANDS.has(w) else ""


## Waffe aus Text: genaue ID (Leerzeichen = _), Kurzform, dann eindeutiger Anfang von ID oder Anzeigename.
## {"id": …} oder {"err": Antworttext}
func _weapon_of(text: String) -> Dictionary:
	var q := text.strip_edges().to_lower()
	if q == "":
		return {"err": TXT_UNKNOWN_WEAPON}
	var key := q.replace(" ", "_")
	if Weapons.has(key):
		return {"id": key}
	if WEAPON_SHORT.has(q):
		return {"id": String(WEAPON_SHORT[q])}
	var compact := q.replace(" ", "").replace("_", "")
	if WEAPON_SHORT.has(compact):
		return {"id": String(WEAPON_SHORT[compact])}
	var hits: Array[String] = []
	for id: String in Weapons.ordered():
		if id.begins_with(key) or Weapons.display_name(id).to_lower().begins_with(q):
			hits.append(id)
	if hits.size() == 1:
		return {"id": hits[0]}
	if hits.size() > 1:
		var names := PackedStringArray()
		for id: String in hits:
			names.append(Weapons.display_name(id).to_upper())
		return {"err": "WHICH ONE? " + ", ".join(names)}
	return {"err": TXT_UNKNOWN_WEAPON}


func _weapon_pool() -> Array:
	var pool: Array = []
	for id: String in Weapons.ordered():
		pool.append(id)
	for key: Variant in WEAPON_SHORT.keys():
		if not pool.has(String(key)):
			pool.append(String(key))
	return pool


## Rolle aus Text ("" = unbekannt); Mehrzahl mit -s geht auch (cops, zealots …)
func _role_of(word: String) -> String:
	if ROLE_SHORT.has(word):
		return String(ROLE_SHORT[word])
	if word.ends_with("s") and ROLE_SHORT.has(word.left(-1)):
		return String(ROLE_SHORT[word.left(-1)])
	if word.ends_with("es") and ROLE_SHORT.has(word.left(-2)):
		return String(ROLE_SHORT[word.left(-2)])
	return ""


static func _common_prefix(words: Array[String]) -> String:
	if words.is_empty():
		return ""
	var prefix := words[0]
	for word: String in words:
		while prefix != "" and not word.begins_with(prefix):
			prefix = prefix.left(-1)
	return prefix


## Ein/aus-Argument: 1 an, 0 aus, -1 unverständlich; ohne Argument umschalten (current = jetziger Stand)
static func _switch_arg(args: Array, current: bool) -> int:
	if args.is_empty():
		return 0 if current else 1
	var word := String(args[0])
	if word in ["on", "1", "true", "yes"]:
		return 1
	if word in ["off", "0", "false", "no"]:
		return 0
	return -1


## Kommazahl („0,5“ wie „0.5“, auch „x2“/„2x“); NAN = keine Zahl
static func _float_arg(text: String) -> float:
	var t := text.replace(",", ".")
	if t.begins_with("x"):
		t = t.substr(1)
	if t.ends_with("x"):
		t = t.left(-1)
	return t.to_float() if t.is_valid_float() else NAN


## Ganze Zahl; Tausenderpunkte/-kommas fallen weg („5.000“), k/m = Tausend/Million; -1 = keine Zahl
static func _int_arg(text: String) -> int:
	var t := text.replace(".", "").replace(",", "").replace("_", "").replace("'", "")
	var mult := 1
	if t.ends_with("k"):
		mult = 1000
		t = t.left(-1)
	elif t.ends_with("m"):
		mult = 1000000
		t = t.left(-1)
	if t == "" or not t.is_valid_int():
		return -1
	if t.length() > 10:
		return Profiles.CREDITS_MAX
	return mini(t.to_int() * mult, Profiles.CREDITS_MAX)


static func _bool(value: Variant) -> bool:
	return value is bool and bool(value)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _ok(text: String) -> Dictionary:
	return {"t": text, "k": KIND_OK}


static func _err(text: String) -> Dictionary:
	return {"t": text, "k": KIND_ERR}


static func _info(text: String) -> Dictionary:
	return {"t": text, "k": KIND_INFO}


## Mehrspieler-Sperre (VERTRAG 3.1): /root/NetSession mit Zustand ≠ 0 (über den Knoten, das Skript wird nie geladen) oder eine
## Netzpartie (main.net_game). PARTEIEN + GEFUEHL (E2) (2026-11-23): ERSTE Prüfung – eine lokale Sitzung (VS PC, local == true am
## Sitzungsknoten) ist kein Mehrspieler (Menü und Spiel)
func _in_multiplayer(main) -> bool:
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree == null and main != null and is_instance_valid(main) and (main as Node).is_inside_tree():
		tree = (main as Node).get_tree()
	if tree != null and tree.root != null:
		var net := tree.root.get_node_or_null(NET_NODE)
		if net != null and not net.is_queued_for_deletion() and net.get("local") == true:
			return false
		if net != null and not net.is_queued_for_deletion():
			var state: Variant = net.get("state")
			if (state is int or state is float) and int(state) != 0:
				return true
	if main != null and is_instance_valid(main):
		return _bool(main.get("net_game"))
	return false


## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.4: angenommener Cheat – main.cheats_used setzen (in jedem
## Spiel; ohne Wirkung außerhalb ELIMINATION in E2). Erster Cheat dieses Spiels im Modus ELIMINATION: einmal der Banner
## CHEATS USED – NO PAYOUT über main.mission_hud.post_banner. Wörter-frei (Modus + Felder von main).
func _mark_cheat(main) -> void:
	if main == null or not is_instance_valid(main):
		return
	var first := not _bool(main.get("cheats_used"))
	main.set("cheats_used", true)
	if not first or str(main.get("game_mode")) != Modes.ELIMINATION:
		return
	var hud = main.get("mission_hud")
	if hud != null and is_instance_valid(hud) and hud.has_method("post_banner"):
		hud.call("post_banner", TXT_CHEATS_USED)


## Steht eine Welt mit Trupp? (main._world_ready, main.squad)
func _world_ok(main) -> bool:
	if main == null or not is_instance_valid(main):
		return false
	if not _bool(main.get("_world_ready")):
		return false
	var squad = main.get("squad")
	return squad != null and is_instance_valid(squad)


## Weltwechsel: alle Schalter gelten als AUS
func _sync_world(main) -> void:
	var id: int = (main as Object).get_instance_id()
	if id == _world_id:
		return
	_world_id = id
	_god = false
	_notarget = false


## Läuft die Mission / das freie Spiel schon (runner.started bzw. free_goal.started)?
func _mission_started(main) -> bool:
	var runner = main.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		return _bool(runner.get("started"))
	var goal = main.get("free_goal")
	if goal != null and is_instance_valid(goal):
		return _bool(goal.get("started"))
	return false


## ZIELAGENTEN (give, drop-Ziel, ammo, teleport, sentry): die Auswahl (squad.selected_agents: lebend, nicht auf dem OP-Tisch);
## leer -> Agent 1, ist er tot -> der erste lebende
func _target_agents(main) -> Array:
	var squad = main.get("squad")
	if squad == null or not is_instance_valid(squad):
		return []
	var out: Array = []
	if squad.has_method("selected_agents"):
		for agent in squad.selected_agents():
			out.append(agent)
	if not out.is_empty():
		return out
	var all := _all_agents(main)
	if not all.is_empty() and all[0].is_alive():
		return [all[0]]
	for agent in all:
		if agent.is_alive():
			return [agent]
	return []


## Alle Agenten des Trupps (gültige Knoten, auch tote)
func _all_agents(main) -> Array:
	var out: Array = []
	var squad = main.get("squad")
	if squad == null or not is_instance_valid(squad):
		return out
	var list: Variant = squad.get("agents")
	if not (list is Array):
		return out
	for agent in list:
		if agent != null and is_instance_valid(agent):
			out.append(agent)
	return out


## ALLE AGENTEN (heal, god, speed, mods max): die lebenden
func _alive_agents(main) -> Array:
	var out: Array = []
	for agent in _all_agents(main):
		if agent.is_alive():
			out.append(agent)
	return out


## MAUSPUNKT: derselbe Zielstrahl wie beim Schießen (combat._aim_trace mit dem lokalen Aufschnitt, combat.gd 1594) an der
## AKTUELLEN Mausstelle – combat.local_aim.point allein wird nur nachgeführt, solange jemand zielt (set_aim: dirty), und stünde
## sonst auf dem letzten Rechtsklick. Rückfall: local_aim.point, dann der Kamera-Pivot (Bildmitte am Boden).
func _cursor(main) -> Vector3:
	var combat = main.get("combat")
	if combat != null and is_instance_valid(combat):
		var cam: Variant = combat.get("_camera")
		if cam is Camera3D and is_instance_valid(cam) and combat.has_method("_aim_trace") and (main as Node).is_inside_tree():
			var scale: Variant = combat.get("_screen_scale")
			var factor := float(scale) if (scale is float or scale is int) else 1.0
			var pos: Vector2 = (main as Node).get_viewport().get_mouse_position() / maxf(factor, 0.01)
			var from: Vector3 = (cam as Camera3D).project_ray_origin(pos)
			var dir: Vector3 = (cam as Camera3D).project_ray_normal(pos)
			var hit: Variant = combat.call("_aim_trace", from, dir)
			if hit is Dictionary and _bool((hit as Dictionary).get("hit", false)):
				var p: Variant = (hit as Dictionary).get("point")
				if p is Vector3 and (p as Vector3).is_finite():
					return p
		var aim = combat.get("local_aim")
		if aim != null:
			var last: Variant = aim.get("point")
			if last is Vector3 and (last as Vector3).is_finite() and last != Vector3.ZERO:
				return last
	var rig = main.get("camera_rig")
	if rig != null and is_instance_valid(rig):
		return rig.global_position
	return Vector3.ZERO


## STRASSENPUNKT wie mission_runner._street_spot (696) – Gelände-y, Einrasten aufs Navigationsnetz höchstens SNAP_REACH waagerecht –,
## aber nur auf die Regionen DRAUSSEN (Gehweg, Zebrastreifen, Fahrbahn; Wagen nur Fahrbahn): closest_point allein fände auch
## Türdurchgänge und Etagen (city_navigation.is_walkway, Kopf). Fehlen die Regionen (andere Karte), dann closest_point. Höhe per
## Strahl auf Boden/Gebäude. Vector3.INF = keine Straße in Reichweite (dann nichts tun – nie aufs Dach).
func _street_point(main, p: Vector3, regions: Array = OUTDOOR_REGIONS) -> Vector3:
	if not p.is_finite():
		return Vector3.INF
	var at := p
	if Terrain.active:
		at.y = maxf(p.y, Terrain.ground_at(p.x, p.z))   # Gelände: y 0 am Hügel läge im Hang
	var nav = main.get("navigation")
	if nav == null or not is_instance_valid(nav):
		return Vector3.INF
	var best := Vector3.INF
	var best_d := SNAP_REACH
	for key: Variant in regions:
		var region: Variant = nav.get(String(key))
		if not (region is NavigationRegion3D) or not is_instance_valid(region):
			continue
		var q := NavigationServer3D.region_get_closest_point((region as NavigationRegion3D).get_rid(), at)
		if not q.is_finite() or q == Vector3.ZERO:
			continue
		var d := _flat(q, p)
		if d <= best_d:
			best_d = d
			best = q
	if not best.is_finite() and nav.has_method("closest_point"):
		var near: Vector3 = nav.closest_point(at)
		if near.is_finite() and near != Vector3.ZERO and _flat(near, p) <= SNAP_REACH:
			best = near
	if not best.is_finite():
		return Vector3.INF
	best.y = _ground_y(main, best)
	return best


## Höhe des Bodens unter at (Straße, Gehweg, Gebäude) – at.y, wenn der Strahl nichts trifft (wie mission_runner._ground_y)
func _ground_y(main, at: Vector3) -> float:
	if not (main is Node3D) or not (main as Node3D).is_inside_tree():
		return at.y
	var space := (main as Node3D).get_world_3d().direct_space_state
	if space == null:
		return at.y
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return at.y
	return float((hit["position"] as Vector3).y)


## WÜRFEL-WACHE (A8): Stand des Stadtwürfels (main.build_ctx.rng) merken – [rng, state] oder [] ohne Würfel
func _die_hold(main) -> Array:
	var ctx = main.get("build_ctx")
	if ctx == null or not is_instance_valid(ctx):
		return []
	var rng: Variant = ctx.get("rng")
	if not (rng is RandomNumberGenerator):
		return []
	return [rng, (rng as RandomNumberGenerator).state]


## ... und genau diesen Stand zurücksetzen (die Saat bleibt, wie sie ist)
func _die_restore(hold: Array) -> void:
	if hold.size() != 2 or not (hold[0] is RandomNumberGenerator):
		return
	(hold[0] as RandomNumberGenerator).state = int(hold[1])
