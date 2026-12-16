extends RefCounted
## command.gd – BEFEHLSOBJEKT (Multiplayer Stufe 0, 2026-11-17): Jede Spielerhandlung läuft als Befehl in Weltkoordinaten
## mit ausdrücklich genannten Agenten und Zielen über EINEN Weg: Eingabe löst lokal auf (Kamera, Hover, Auswahl, Uhr,
## Modifikatoren) → Commands.execute(cmd) → Handler (Ausführer). Der Ausführer liest nichts Lokales.
## Stufe 0: agents/target sind Knoten bzw. Objekte; target_id füllt Commands (NetIds.ensure_id). Später (Netz) gehen IDs.
## Verbliste und Parameter: VERTRAG 2.4 (scratchpad mp0/VERTRAG.md).

const Command = preload("res://scripts/net/command.gd")

# --- Verben: Gruppe (wie selected_agents() gefiltert: lebend, nicht im OP) ---
const CLICK := 1            # point, hit, ray_from/dir, point2, target = Hover-Objekt, flags F_RUN/F_AMMO_ONLY/F_HOVER_BOMB, arg {corpse, entrance}
const MOVE := 2             # point, hit, flags F_RUN, point2
const FOLLOW := 3           # target = Walker
const BOARD := 4            # target = Car
const EXIT := 5             # target = Car
const DRIVE := 6            # point, point2
const PICKUP := 7           # target = Drop, flags F_AMMO_ONLY
const CORPSE := 8           # target = Leiche
const ENTRANCE := 9         # point (Türpunkt)
const COLLECT_BOMB := 10    # ray_from, ray_dir
const RIDE_LIFT := 11       # arg {"entry", "floor"}; agents: Führer zuerst, dann Mitfahrer
const TOGGLE_DRAW := 20     # Ergebnis "draw": bool (Ton bleibt lokal)
const DROP_WEAPONS := 21
const QUICK_WEAPON := 22    # arg = Index
# --- Abzug/Zielen (aim.group, nur Besitzer-Filter, leere Gruppe gültig) ---
const FIRE_PRESS := 30      # aim = Schnappschuss
const FIRE_RELEASE := 31
const AIM := 32             # aim = Schnappschuss (Treiber/Netz; lokal füllt der Füller direkt)
const CANCEL_TRIGGER := 33
const POWER_BOX := 34       # Gruppe, target = Prop
# --- Agent (genau einer; STANCE mit F_ALL mehrere) ---
const AGENT_DRAW := 40      # arg = bool
const MEDIKIT := 41         # arg = item
const DROP_CARGO := 42      # arg = Index
const STANCE := 43          # arg = float
const TAKE_IN_HAND := 44    # arg = Schlüssel
const TAKE_SPARE := 45      # arg = Index
const LOAD_SPARE := 46      # arg = Index
const MOVE_ITEM := 47       # arg = {"key", "cell", "loadout": bool}
const CARGO_TO_HAND := 48   # arg = Index
const DROP_ITEM := 49       # arg = {"what": "hand"|"weapon"|"spare"|"cargo", "key"/"index"}
const SELL := 50            # arg = Schlüssel
const UPGRADE := 51         # arg = Teil
## Multiplayer Stufe 4 (2026-11-18): Wirtschaft je Spieler (VERTRAG mp4 Abschnitt 6) – Besitzer = owner_player von agents[0]
const HQ := 52              # arg = {"what": "establish"|"upgrade"|"agent"|"replicate"|"repair"|"mark", "arg": String}
const JOB := 53             # arg = {"what": "accept"|"decline"|"abandon", "job": int}

const BUY := 54             # arg = Artikel der städtischen Armoury

# --- Flags ---
const F_RUN := 1
const F_SNAP := 2
const F_AMMO_ONLY := 4
const F_HOVER_BOMB := 8
const F_ALL := 16

var player := 1
var verb := 0
var agents: Array = []          # Stufe 0: Agenten-Knoten (Netz: IDs)
var target = null               # Stufe 0: Objekt (Walker/Car/Drop/Prop/Entry …); target_id füllt Commands
var target_id := 0
var point := Vector3.INF        # Boden-/Klickziel
var point2 := Vector3.INF       # Flugziel (main._sky_aim)
var hit := Vector3.INF          # Bodentreffer des Klickstrahls (für „upstairs“)
var ray_from := Vector3.ZERO
var ray_dir := Vector3.ZERO
var flags := 0
var arg = null                  # Index, Etage, Haltung, Inventar-Schlüssel, Zelle, Klick-Zusatz
var aim = null                  # PlayerAim-Schnappschuss (FIRE_PRESS, AIM)
var serial := 0                 # vergibt Commands


## Neuer Befehl. agents wird KOPIERT (nie die Liste des Aufrufers, etwa squad.agents, in den Befehl hängen).
static func make(p_player: int, p_verb: int, p_agents := [], p_target = null) -> Command:
	var c: Command = Command.new()
	c.player = p_player
	c.verb = p_verb
	c.agents.append_array(p_agents)
	c.target = p_target
	return c


func has_flag(f: int) -> bool:
	return (flags & f) != 0


## Gruppen-Verb? (Agentenliste wie selected_agents() gefiltert: lebend, nicht im OP; leer = abgelehnt)
static func is_group_verb(v: int) -> bool:
	return (v >= CLICK and v <= RIDE_LIFT) or (v >= TOGGLE_DRAW and v <= QUICK_WEAPON) or v == POWER_BOX


## Agenten-Verb? (genau ein Agent; STANCE darf mehrere tragen). Multiplayer Stufe 4 (2026-11-18): bis JOB (HQ, JOB)
static func is_agent_verb(v: int) -> bool:
	return v >= AGENT_DRAW and v <= BUY


## Ziel-Verb? (aim.group, nur Besitzer-Filter, leere Gruppe gültig)
static func is_aim_verb(v: int) -> bool:
	return v == FIRE_PRESS or v == AIM
