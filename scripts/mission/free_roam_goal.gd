extends Node
## free_roam_goal.gd – Auftrag und Ausrüstung des FREIEN SPIELS (Nutzerwunsch 2026-10-08: „bei free roam beginnt man nur
## mit einem Messer, die Mission ist es am Ende das Militärgebäude zu zerstören“).
##
## AUSRÜSTUNG: Jeder Agent beginnt mit dem Molecular Dissolver (MD-9, das Kampfmesser – die einzige Klinge im Katalog) und
## SONST NICHTS: set_loadout macht aus „der ganze Katalog“ eine begrenzte Ausrüstung (agent.loadout_limited), genau wie in
## einer Mission. Alles Weitere muss man sich holen: Aufgehobene Waffen kommen DAZU (weapon_drops.take), die Fallenden der
## Polizei, der Miliz und der Banden lassen ihre Waffen liegen.
##
## ZIEL: Die Miliz-Kaserne (faction_squads.hq_state("militia")) zerstören. Gemeldet wird, sobald das Gebäude fällt oder als
## ausgebrannter Kern steht (hq.destroyed, dieselbe Messung wie die Nachschub-Sperre und die Regeln einer Mission).
##
## SCHNITTSTELLE: Das Mission-HUD (mission_hud.gd) liest einen Runner – Zieltafel, Durchsagen, Pause, Endschirm. Dieser Knoten
## spricht dieselben Signale und Abfragen, ist aber KEIN MissionRunner und wird NICHT in main.mission_runner eingetragen:
## Viele Systeme fragen dort „läuft eine Mission?“ und hielten das freie Spiel sonst für eine (Spinnen, Stadtanteile,
## Weltstadt). Er hängt nur am HUD (main.free_goal). free_roam = true lässt das HUD bei RETRY ein neues freies Spiel starten.

signal objectives_changed
signal message_posted(text: String)
signal banner_posted(text: String)
signal mission_ended(won: bool, text: String)

const KNIFE := "molecular_dissolver"
const TARGET := "militia"
const POLL := 0.5   # Sekunden zwischen zwei Blicken auf die Kaserne
const OBJECTIVE := "Destroy the militia barracks"
const WIN_TEXT := "MILITIA BARRACKS DESTROYED"

var main
var faction := "eurocorp"       # für RETRY: dieselbe Spielerfraktion
var free_roam := true           # mission_hud._retry: neues freies Spiel statt Missionsdatei
var started := false            # gesetzt von begin() nach dem Aufdecken (das HUD blendet die Tafel erst dann ein)
var ended := false
var won := false
var clock := 0.0                # Sekunden seit begin() (steht, solange das Spiel pausiert)
var from_editor := false
var path := ""
var data: Dictionary = {}
var result: Dictionary = {}     # kein Profil, keine Abrechnung: der Endschirm zeigt dann keinen Lohnkasten
var _poll := 0.0


func _init() -> void:
	name = "FreeRoamGoal"


func setup(p_main, p_faction: String) -> void:
	main = p_main
	faction = p_faction


## Das Messer in jede Hand. Ausgerüstet, aber weggesteckt: Agenten beginnen unauffällig (Polizei-Scan findet den MD-9
## ohnehin nie).
func arm(agents: Array) -> void:
	for agent in agents:
		if agent == null or not is_instance_valid(agent):
			continue
		agent.set_loadout([KNIFE])
		agent.weapon_name = KNIFE
		agent.weapon_drawn = false


## Der Schirm ist weg (main._ready): Uhr an, Ziel anzeigen.
func begin() -> void:
	if started or ended:
		return
	started = true
	clock = 0.0
	objectives_changed.emit()
	banner_posted.emit("NEW OBJECTIVE")


func _process(delta: float) -> void:
	if not started or ended:
		return
	clock += delta
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL
	if _barracks_down():
		objectives_changed.emit()
		ended = true
		won = true
		mission_ended.emit(true, WIN_TEXT)


func _barracks_down() -> bool:
	if main == null or not is_instance_valid(main):
		return false
	var squads = main.get("faction_squads")
	if squads == null or not is_instance_valid(squads) or not squads.has_method("hq_state"):
		return false
	return bool((squads.hq_state(TARGET) as Dictionary).get("destroyed", false))


## Chat + Cheats (2026-11-22): ENDE VON AUSSEN – Cheat-Konsole „win“ / „lose“ (scripts/ui/cheat_console.gd). Derselbe Weg wie das
## Ende in _process: Zieltafel neu, ended/won setzen, mission_ended an das HUD (Endschirm, RETRY = neues freies Spiel). Kein
## Profil, keine Abrechnung (result bleibt leer). Schon vorbei: nichts.
func cheat_end(p_won: bool) -> void:
	if ended:
		return
	objectives_changed.emit()
	ended = true
	won = p_won
	mission_ended.emit(p_won, WIN_TEXT if p_won else "MISSION FAILED")


# ==============================================================================
#  ANZEIGE (mission_hud.gd fragt hier nach)
# ==============================================================================

## [{"text", "state"}] – state: "done", "current", "open"
func objective_lines() -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	lines.append({"text": OBJECTIVE, "state": "done" if won else "current"})
	return lines


func title() -> String:
	return "Free Roam"


## Keine Countdowns im freien Spiel.
func visible_timers() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return none
