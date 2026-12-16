extends Node
## police_crews.gd – BESATZUNGEN DER POLIZEIFAHRZEUGE (Bauplan „Flugstreife, Streifenwagen und Polizei-Bulli mit Besatzung“,
## Paket P1, 2026-10-21). Nutzer: „drohnen so umbauen dass es eigentlich nur flug polizei autos sind mit 1 - 4 polizisten drin.
## das auto kann landen, polizisten können aussteigen und einsteigen. auch polizei autos können stoppen und es könen polizististen
## aussteigen. es gibt polizei bullies. da könen bis zu 8 polizisten drin sitzen und ausstiegen.“ – nachgereicht: „sie können aber
## auch in den autos bleiben und von da schießen. das müssen sie selbst entscheiden“.
##
## MODELL „ERST BEIM AUSSTEIGEN ECHT“: Solange niemand ausgestiegen ist, ist eine Besatzung nur eine Zahl (Crew.inside) – keine
## Knoten, keine Rechenzeit, der Wagen darf schlafen. Gewürfelt wird träge beim ersten Zugriff (Streifenwagen "police" und
## Flugstreife 1–4, Bulli "van" 4–8) aus der Lebens-Saat (LifeSeed.rng([SALT, Knotenname]) – je Fahrzeug reproduzierbar, egal in
## welcher Reihenfolge gefragt wird; nie _ctx.rng). Flugstreifen meldet police_drones selbst an (register).
## AUSSTEIGEN (deploy): Türpunkte aus EINER Gehweg-Abfrage je Einsatz (navigation.closest_point ~0,7 ms, Sonde eine Reihe weiter
## draußen: rastet sie nicht zurück, passen zwei Reihen, sonst eine, sonst keine – dann Fahrbahnseite), danach nur Versatz längs der
## Bordsteinlinie (ALONG, Reihen ROW_GAP, nie zwei Punkte näher als SLOT_MIN). Bulli: zuerst vier Plätze am Heck (zwei Reihen).
## Je Figur alle DOOR_TIME Sekunden: Tür-Geräusch, das Luftkissen gibt nach (traffic.hover_kick), die Figur erscheint an der Tür
## (aus dem Vorrat des Wagens, sonst crowd.spawn_unit – höchstens SPAWN_PER_FRAME Neubau und UNHIDE_PER_FRAME Vorrat je Bild) und
## geht per Skriptbahn (life_hold, ohne Wegsuche) auf den Gehweg. Dort: "scene" -> police_response.adopt (Tatort-Ring),
## "fight"/"bail" -> npc_combat.provoke gegen das Ziel, "raid" -> adopt (Meta crew_mode "raid", police_response führt den Zugriff).
## "bail" = alle auf einmal, rennend, entlang des Gehwegs weg von der Gefahr (SCATTER) – die Deckung sucht danach
## npc_tactics wie bei jedem Polizisten. Ohne Abnehmer (kein police_response, kein Ziel) bleiben sie stehen und steigen nach
## SCENE_IDLE wieder ein.
## EINSTEIGEN (return_member/recall): sweep_scans.cancel, Pausen abmelden, dann zum Gehwegpunkt – move_to nur mit einem Token des
## gemeinsamen Wegsuch-Eimers (Walker.path_token, ≤ 1 je Physikbild), aus DIRECT_REACH gleich per Skriptbahn –, angekommen
## (ARRIVE_REACH) per Skriptbahn zur Tür, verstecken (Muster CityLife._stash_now: unsichtbar, ohne Kollision/Physik/Ausweichen,
## displaced, aus crowd.pedestrians/awake, beim Wagen abgelegt). Nie mitten im Gefecht (in_combat). Kampf-Aussteiger kommen von
## selbst zurück, wenn sie FIGHT_IDLE ohne Gefecht waren. Wer nicht zurückkommt (Wagen weg, RETURN_TIMEOUT nach dem Rückruf), wird
## WAISE: gewöhnlicher Fußpolizist, sobald ihn kein Einsatz mehr führt, und verschwindet, wenn er ORPHAN_UNSEEN außer Sicht war.
## SICHTBARKEIT (LOD): Ausgestiegen wird nur in der Wachzone (activity.in_view_i(pos, VIEW_MARGIN) oder ≤ AGENT_NEAR zu einem Agenten),
## sonst wartet der Auftrag abstrakt am Wagen (held) und läuft an, sobald die Stelle ins Bild kommt. Wer draußen ist und LOD_UNSEEN
## lang weder im Bild noch ≤ LOD_AGENT bei einem Agenten war, ist sofort und unsichtbar wieder drin (stats.recalls_lod).
## ABSCHUSS (kill_inside, VOR der Explosion – traffic.car_destroying bzw. police_drones._crash): Versteckte werden an der
## Aufschlagstelle sichtbar und sterben (vor der Druckwelle, sonst stünden sie wieder auf – traffic._kill_crash_victims), wer nie
## ausgestiegen war, liegt danach als Leiche da (≤ 1 Neubau je Bild, ≤ CORPSES_MAX, nur in der Wachzone, sonst nur gezählt). Je Toten
## CREW_DEATH_EVENT Aufmerksamkeit für den Schützen (Nutzerentscheidung §7.1). Wer draußen ist, überlebt und wird Waise.
## FENSTER (Wunsch 2): decide(vehicle, ctx) entscheidet je Fahrzeug "stay" (drinbleiben, aus den Fenstern schießen – wie viele:
## shooters_inside), "dismount" (raus, Modus "fight") oder "bail" (alle raus, rennend). Abgewogen alle 2–4 s
## (EVAL_EVERY, Hysterese HYST, höchstens ein Wechsel je SWITCH_MIN; "bail" sofort): Entfernung gemessen an der Waffenreichweite
## (ctx.weapon_range, sonst CLOSE_RANGE – die Streife schießt nur bis 24 m, ein fester 25-m-Schwellwert ließ im Testlauf fast jede
## Besatzung aussteigen): dicht dran (≤ NEAR_SHARE) zu Fuß ab 2 Mann -> raus, Mitte (≤ MID_SHARE) -> Temperament und Deckung,
## Rand/weit + Sicht -> bleiben; Ziel im Haus oder außer Sicht -> raus, Ziel im Wagen -> bleiben, Wagen als Deckung
## zwischen Besatzung und Ziel (ctx.cover) -> bleiben, schwere Bedrohung (Explosion/Granate nah, Wagen < BAIL_HEALTH, Feuer) ->
## "bail", Temperament je Besatzung (vorsichtig .. draufgängerisch, aus derselben Saat).
## KEIN FAHRER (Nutzer 2026-10-21: „auto brauchen keinen fahrer, also lenkung weg.“): Die Fahrzeuge fahren und fliegen selbst. Alle
## dürfen aussteigen (_keep_inside 0, auch ein einzelner Beamter), ein leerer Bodenwagen bleibt stehen (wartet auf seine Leute bzw.
## parkt, wenn keiner mehr kommt) oder fährt allein ab, eine leere Flugstreife hebt allein ab (police_drones) und holt ihre Leute
## später wieder ab (pickup_point; wer zurück will, wartet so lange am Gehweg). ready_to_leave gilt auch für einen leeren Wagen.
## FENSTERWAFFEN (Nutzer: „sind 4 polizisten im flugauto, gucken auch 4 waffen aus jedem fenster“, „van … nur zwei haben vorne
## fenster zum schießen“, „standard waffen von polizei nur noch uzi“): shooters_inside = alle drinnen bis WINDOW_GUNS (Streife und
## Flugstreife 4, Bulli 2 – nur die Kabinenfenster); WER davon schießt, entscheidet die Sicht je Mündung (vehicle_guns.gd). Beamte
## der Besatzungen tragen nur noch Uzis (CREW_WEAPONS).
## Wer am Fenster schießt, ist treffbar: Jeder Wagenschaden (traffic.car_damaged; Flugstreife: window_hit von police_drones) trifft
## mit WINDOW_HIT_CHANCE je Schütze (höchstens 2 gezählt – mehr Läufe heißt nicht mehr Tote je Treffer) einen von ihnen – er fällt
## tot aus der Tür. Geschossen wird über den bestehenden Schussweg in
## npc_combat/police_drones (nicht hier). Ruft der Fragende deploy nicht selbst (ctx.caller_deploys fehlt/false), lässt P1 nach
## ACT_GRACE selbst aussteigen, sobald das Fahrzeug steht.
## MEISTGESUCHT -> Bulli (Plan §3): läuft hier nur, wenn police_response das nicht selbst tut (wanted_vans_enabled = false).
##
## VERTRAG (pol_design.md §2 + Wunsch 2; andere Pakete sprechen diesen Knoten nur dynamisch an – Knoten „PoliceCrews“ unter main):
##   static func create(host) -> Node ; static func instance() -> Node ; static var enabled (SW2_CREWS=0 schaltet ab)
##   func setup(main) ; register(vehicle, kind, count := -1) ; forget(vehicle)
##   func crew_inside(v) / crew_out(v) / crew_total(v) -> int ; out_total() -> int ; pending_for(pos, radius) -> int
##   func dispatch(v, goal, mode, n, target = null) ; deploy(v, frame, goal, n, mode, target = null) -> int
##   func recall(v) ; return_member(person) -> bool ; ready_to_leave(v) -> bool ; kill_inside(v, at, culprit) -> int
##   func decide(v, ctx := {}) -> String ; shooters_inside(v) -> int ; window_hit(v, culprit = null, roll := true) -> bool
##   func frame_of(v) -> Dictionary ; window_point(v, i, aim) -> Vector3 ; crew_info(v) -> Dictionary ; is_crew(p) ; vehicle_of(p)
##   func pickup_point(v) -> Vector3 (Flugstreife leer abgehoben: wo ihre Leute auf sie warten, INF = niemand)
##   signal crew_boarded(vehicle) ; signal crew_deployed(vehicle, n)
##   frame = {"pos": Boden unter der Mitte, "basis": nur Gier, "hl", "hw", "curb": Aussteigeseite +1 rechts / −1 links, "rear": Heck}
##   Personen-Metas: crew_of (instance_id des Fahrzeugs), crew_mode, crew_orphan (Waise), crew_hidden (im Wagen versteckt).
## FALLEN: Member hält das Fahrzeug, nie die Crew (RefCounted-Kreis = Leck am Ende). Typisierte Arrays (traffic.cars,
## police_drones.drones) nur mit dem passenden Typ fragen (has() mit fremdem Typ meldet Fehler). get_meta nie mit null-Vorgabe.

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const PoliceLanding = preload("res://scripts/characters/police_landing.gd")   # Maße der Flugstreife (#08 × K)
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps (Wachzone, Fahndung) und Zusatzsichten (Waisen gehen weg vom nächsten Pivot)
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

const NODE_NAME := "PoliceCrews"
const SCRIPT_PATH := "res://scripts/characters/police_crews.gd"
const WALKER_PATH := "res://scripts/characters/walker.gd"
const BREAK_ROLES_PATH := "res://scripts/characters/break_roles.gd"
## Insassen (car_occupants.gd, nur dynamisch): leaver_look-Kopplung beim Aussteigen (_appear)
const OCCUPANTS_PATH := "res://scripts/vehicles/car_occupants.gd"

signal crew_boarded(vehicle)
signal crew_deployed(vehicle, n: int)

static var enabled := OS.get_environment("SW2_CREWS") != "0"
static var _inst: Node = null

# --- Vertrag (pol_design.md §2) ---
const OUT_MAX := 10                  # Beamte draußen, stadtweit, Waisen mitgezählt. Feinschliff 2026-10-21 (vorher 16): gemessen
                                     # kostet jeder ausgestiegene Beamte im Fenster ~0,46 ms (stehend 0,36, laufend 0,62); ein
                                     # Tatort der Stufe 3 braucht höchstens RESPONSE_OFFICERS 7 (police_response deckelt darauf),
                                     # der Rest bleibt für Gefechts-Aussteiger
const POOL_MAX := 24                 # versteckte Körper in der ganzen Stadt
const SPAWN_PER_FRAME := 1           # Figur bauen ~1 ms
const UNHIDE_PER_FRAME := 2
const DOOR_TIME := 0.35              # Abstand zweier Aussteiger an derselben Tür
const RETURN_TIMEOUT := 40.0         # nach dem Rückruf: wer dann noch fehlt, wird Waise
const CREW_DEATH_EVENT := 6.0        # Aufmerksamkeit je Beamtem, der im Fahrzeug stirbt (zusätzlich zum Abschuss)
const SALT := 8161                   # eigenes Salz (gesucht 2026-10-21: 7001, 7103, 7717, 7823, 8053, 9733 belegt)

# --- Besatzung ---
const KINDS := ["car", "van", "flyer"]
const MODES := ["scene", "fight", "raid", "bail"]
const CREW_SIZE := {"car": Vector2i(1, 4), "flyer": Vector2i(1, 4), "van": Vector2i(4, 8)}
const SEATS := {"car": 4, "flyer": 4, "van": 8}
## Fensterläufe je Art (fw_plan §8: alle sichtbaren Läufe dürfen feuern; Bulli NUR die zwei vorderen Kabinenfenster)
const WINDOW_GUNS := {"car": 4, "flyer": 4, "van": 2}
const CREW_HEALTH := 70.0            # wie die Polizeizentrale (faction_squads FACTIONS.police.health)
## Nutzer 2026-10-21: „standard waffen von polizei nur noch uzi, sie sind schon stark genug“. Gleiche Länge wie vorher (zwei
## Einträge): Die Folge der Würfe und die Indizes bleiben, nur die Waffe ist überall die Uzi.
const CREW_WEAPONS := ["uzi", "uzi"]
## Flugstreife (SW-Modell #08 × K = 2,89 × 5,98 m, police_landing) – nur Rückfall ohne police_drones.door_frame
const FLYER_HL: float = PoliceLanding.HALF_LENGTH
const FLYER_HW: float = PoliceLanding.HALF_WIDTH
const STATE_CRASH := 3               # police_drones.State.CRASH (0–3 unverändert, Vertrag)
const CRASH_FORGET := 20.0           # stürzt länger als so lange (hängt fest): Besatzung doch vergessen (Absturz dauert ~2–5 s)
const FLYER_JOB_GRACE := 1.0         # Flugstreifen-Auftrag ohne Landeauftrag bei police_drones so lange alt: verfallen

# --- Takte und Sichtbarkeit ---
const TICK := 0.25
const SLOW_TICK := 1.0
const VIEW_MARGIN := 20.0            # activity.in_view_i-Rand für Aussteigen und Wachzone
const AGENT_NEAR := 45.0             # ... oder so nah an einem Agenten
const LOD_AGENT := 60.0              # draußen: weiter weg von jedem Agenten und außer Bild ...
const LOD_UNSEEN := 5.0              # ... so lange -> unsichtbar zurück in den Wagen
const ORPHAN_UNSEEN := 5.0           # Waise so lange außer Sicht -> crowd.remove_person
const ORPHAN_LINGER := 8.0           # Waise so lange untätig im Bild -> geht zu Fuß ORPHAN_WALK aus dem Bild (Feinschliff 2026-10-21)
const ORPHAN_WALK := 70.0
const WAKE_TIME := 25.0              # = Config.RESPONSE_WAKE

# --- Türpunkte ---
const DOOR_OUT := 0.3                # die Figur erscheint so weit neben der Karosserie
const CURB_OUT := 0.85               # erste Reihe auf dem Gehweg (= vehicle_control.DOOR_SIDE)
const ROW_GAP := 1.0
const ALONG := [-0.5, 0.5, -1.5, 1.5]   # Versatz längs der Bordsteinlinie, Mitte zuerst
const SLOT_MIN := 0.8                # zwei Plätze nie näher (vehicle_control._side_spot stapelte Leute auf einen Punkt)
const SNAP_TOLERANCE := 0.35         # Sonde rastet höchstens so weit: zwei Reihen frei
const REAR_OUT := 0.85               # Bulli: Hecktür, lokal z = hl + REAR_OUT
const REAR_X := 0.6
const SCATTER := Vector2(3.0, 6.0)   # "bail": so weit entlang des Gehwegs weg vom Wagen
const RUN_FACTOR := 1.6              # = Config.RESPONSE_RUN_SPEED
const BAIL_DOOR_TIME := 0.1          # "bail": alle auf einmal

# --- Zurück zum Wagen ---
const ARRIVE_REACH := 1.2
const DIRECT_REACH := 3.0            # so nah am Gehwegpunkt: ohne Wegsuche gleich per Skriptbahn
const STALL_TIME := 6.0
const STALL_REACH := 10.0            # festgesessen, aber so nah: den Rest per Skriptbahn
const RETRIES := 3
const FIGHT_IDLE := 15.0             # Kampf-Aussteiger so lange ohne Gefecht -> zurück
const SCENE_IDLE := 20.0             # ohne Abnehmer (kein police_response) so lange stehen -> zurück
const CURB_WAIT := 3.0               # crew_stop: so lange nach der Ankunft auf das Einparken warten, dann auf der Spur
const JAM_NEAR := 45.0               # Stau vor dem Tatort: steht der Wagen so nah am Ziel still ...
const JAM_WAIT := 5.0                # ... so lange, steigen sie hier aus und gehen den Rest (Integrationslauf: Streifen hinter dem
                                     # ersten Wagen, der auf der Spur hielt, kamen nie an – der Tatort wartete auf sie)
const JAM_FAR := 100.0               # ... auch bis so weit, aber erst nach JAM_WAIT_FAR Stillstand (Fußweg wie ein Fußbeamter)
const JAM_WAIT_FAR := 12.0
const BOARD_NEAR := 1.5
const OUT_FULL_GIVEUP := 4.0         # angekommen, aber OUT_MAX voll: so lange warten, dann verfällt der Auftrag (Fußbeamte übernehmen)
const OWN_QUERY_GAP := 0.4           # Wegsuch-Eimer leer: höchstens so oft eine eigene Abfrage (walker.claim_nav_query, weiter höchstens
                                     # EINE je Physikbild stadtweit). Im Fenster leeren die Passanten den Eimer (5/s) in jedem Physikbild,
                                     # bevor dieses _process fragt – ohne das stieg im Fensterlauf nie jemand wieder ein (tokens 1,
                                     # boarded 0 in 3 min), und OUT_MAX blieb voll: keine Aussteiger mehr (Integration 2026-10-21)

# --- Entscheidung (Wunsch 2) ---
const EVAL_EVERY := Vector2(2.0, 4.0)
const SWITCH_MIN := 15.0
const CLOSE_RANGE := 25.0           # Rückfall-Reichweite, wenn ctx.weapon_range fehlt (Plan: „nah ≤ ~25 m“)
const NEAR_SHARE := 0.45             # Ziel näher als dieser Anteil der Reichweite: aussteigen lohnt (Streife 24 m -> ~11 m)
const MID_SHARE := 0.8               # ... bis hierher: Abwägung (Temperament, Deckung)
const FAR_RANGE := 35.0
const HIGH_TARGET := 3.0
const HYST := 0.35
const TEMPER_WEIGHT := 0.5
const HELD_FIGHT_MAX := 8.0          # abstrakt wartender Kampf-Ausstieg (außer Sicht) verfällt danach – das Gefecht ist dann vorbei
## "bail" NUR BEI ECHTER GEFAHR (Feinschliff 2026-10-21: vorher holte jede Explosion bis Radius + 6 m, jede Granate in der Nähe
## und jeder Wagen unter 40 % die ganze Besatzung heraus – viele Körper draußen, viele tote Beamte): Explosion/Granate höchstens
## Wirkungsradius + THREAT_PAD vom Wagen, ctx.threat ab BAIL_THREAT (npc_combat: 1 im Zentrum, 0,5 am Rand der Reichweite),
## Feuer, oder eigene Panzerung unter BAIL_HEALTH (gemessen an der EIGENEN vollen Panzerung, Editor ARMOUR)
const BAIL_HEALTH := 0.3
const BAIL_THREAT := 0.75
const BAIL_HOLD := 10.0              # "bail" gilt mindestens so lange nach der letzten schweren Bedrohung
const THREAT_MS := 4000
const THREAT_PAD := 2.0
const THREAT_KEEP := 16
const NPC_STAY := 0.6                # Ziel ist kein Agent (Punk, Schütze): lieber aus dem Wagen schießen als auszusteigen
const FIGHT_GAP := 20.0              # "fight"-Ausstieg höchstens so oft je Fahrzeug (Plan §3)
const ACT_GRACE := 1.2               # verdict ohne deploy des Fragenden: so lange warten, dann selbst
const FIGHT_RECENT := 3.0            # decide in den letzten Sekunden gefragt = Fahrzeug im Gefecht (Fenstertreffer)
const WINDOW_HIT_CHANCE := 0.03      # je Schütze und Wagentreffer ... (Feinschliff 2026-10-21: 0,1 -> 0,03, zu viele sinnlose Tote)
const WINDOW_HIT_GAP := 20.0         # ... und höchstens einer je so viele Sekunden (Testlauf: 0,18 ohne Sperre = 18 Tote in 30 s;
                                     # 4 s ergaben im Dauerlauf noch 45 tote Polizisten in 3 min; 0,04/12 s im Fenster noch bis 9
                                     # Fenstertote je Lauf am Startplatz – jede Leiche bleibt im Bild und kostet ~0,2 ms)
## Mündungshöhe am Seitenfenster über dem Fahrzeugknoten (Streife: Unterkante; Halterung vehicle_guns 0,48 × K + Lauf)
const WINDOW_HEIGHT: float = 0.55 * PoliceLanding.K
## Augenhöhe der Sitzenden über dem Fahrzeugknoten je Art (Sitz vehicle_builder.CABIN_SEATS + Kopf 0,75; Flugstreife: Knoten =
## Wagenmitte, CAR_LIFT 0,42 × K über der Unterkante) – für die Sichtprüfung der Entscheidung (_los)
const EYE_HEIGHT := {"car": 0.04 * PoliceLanding.K + 0.75, "van": 0.92 + 0.75,
	"flyer": 0.04 * PoliceLanding.K + 0.75 - 0.42 * PoliceLanding.K}

# --- Abschuss, Nachbesetzen, Fahndung ---
const CORPSES_MAX := 8
const GOLDEN := 2.399963
const REFILL_SLEEP := 120.0          # leerer Bodenwagen: so lange schlafend, dann neue Besatzung (nur mit Nachschub)
const WANTED_VANS_MAX := 2
const WANTED_VAN_GAP := 60.0
const WANTED_TIP := 10.0
const VAN_RANGE := 260.0
const WANTED_JOB_MAX := 180.0
const DEAD_MEMORY_MS := 60000

# --- Luftkissen und Ton (wie vehicle_control) ---
const EXIT_HEAVE := 0.25
const EXIT_ROLL := 0.30
const BOARD_HEAVE := 0.35
const BOARD_ROLL := 0.45
const SFX_GAP_MS := 250

const HIDDEN_META := "crew_hidden"
const ORPHAN_META := "crew_orphan"

enum M { QUEUED, STEP, ACTIVE, RET_TOKEN, RET_WALK, BOARDING, WAIT_BOARD }


## Ein Beamter draußen (oder gleich an der Tür). Hält das FAHRZEUG, nicht die Crew (kein RefCounted-Kreis).
class Member:
	var vehicle = null
	var person = null
	var state := 0
	var mode := "scene"
	var goal := Vector3.INF
	var target = null
	var door := Vector3.INF            # Tür beim Aussteigen (Welt)
	var door_local := Vector3.ZERO     # dieselbe im Fahrzeugrahmen (x rechts, z Heck) – fürs Einsteigen nach Verschieben
	var anchor := Vector3.INF          # Fahrzeugmitte beim Aussteigen
	var curb := Vector3.INF            # Gehwegpunkt
	var path := PackedVector3Array()   # Weg hinaus ab der Tür
	var side := 1.0                    # Türseite (hover_kick)
	var due := 0.0
	var weapon := "uzi"
	var unseen := 0.0
	var idle := 0.0
	var best := INF
	var stall := 0.0
	var tries := 0
	var since := 0.0
	var return_t := -1.0               # Rückweg begonnen (RETURN_TIMEOUT je Beamtem)
	var return_after := false
	var handed := false


class Crew:
	var vehicle = null
	var kind := "car"
	var node: Node3D = null
	var initial := 0
	var inside := 0
	var dead := 0
	var lost := 0                      # Waisen, Bekehrte, Verschwundene
	var out: Array = []                # Member
	var pool: Array = []               # versteckte Körper (Teil von inside)
	var job := {}                      # dispatch: {goal, mode, n, target, t}
	var held := {}                     # deploy außerhalb der Wachzone: wartet abstrakt
	var rng := RandomNumberGenerator.new()
	var temper := 0.0                  # −1 vorsichtig .. +1 draufgängerisch
	var verdict := "stay"
	var switch_t := -INF
	var next_eval := 0.0
	var decided_t := -INF
	var act_t := -INF
	var fight_t := -INF
	var bail_t := -INF
	var caller_deploys := false
	var last_target = null
	var last_target_pos := Vector3.INF
	var recall_t := -1.0
	var door_t := 0.0
	var arrive_wait := 0.0
	var empty_done := false
	var empty_since := -1.0
	var own := ""                      # "wanted": eigener Bulli bei MEISTGESUCHT
	var own_t := 0.0
	var window_t := -INF               # letzter Fenstertreffer (WINDOW_HIT_GAP)
	var out_full := false              # letztes deploy scheiterte nur an OUT_MAX
	var full_t := 0.0                  # so lange wartet der angekommene Auftrag schon auf Platz unter OUT_MAX
	var crash_t := -1.0                # Absturz bemerkt (_clock) – die Besatzung bleibt bis kill_inside angemeldet


var stats := {"registered": 0, "inside": 0, "out": 0, "pooled": 0, "spawned": 0, "deaths": 0, "orphans": 0, "recalls_lod": 0,
	"tokens": 0, "token_double": 0, "unhidden": 0, "boarded": 0, "deployed": 0, "held": 0, "corpses": 0, "window_hits": 0,
	"closest": 0, "bails": 0, "self_deploys": 0, "wanted_vans": 0, "refills": 0, "own_queries": 0, "out_full": 0, "deaths_out": 0, "deaths_inside": 0,
	"verdicts": {"stay": 0, "dismount": 0, "bail": 0}}
var wanted_vans := true              # MEISTGESUCHT-Bulli von hier (nur, wenn police_response es nicht selbst tut)

var _main = null
var _traffic = null
var _crowd = null
var _response = null
var _drones = null
var _occ_script: Script = null      # car_occupants.gd (leaver_look-Kopplung, _occupants)
var _occ_checked := false
var _npc_combat = null
var _notoriety = null
var _squads = null
var _activity = null
var _sfx = null
var _nav = null
var _squad = null
var _combat = null
var _sweeps = null
var _interiors = null
var _walker_script: Script = null
var _break_roles: Script = null
var _token_fn := false
var _claim_fn := false
var _own_query_t := -INF
var _token_frame := -1
var _landed_state := -1
var _car_full := 120.0           # traffic.CAR_HEALTH (einmal gelesen)
var _wired_drones = null
var _rng := RandomNumberGenerator.new()
var _crews := {}             # Fahrzeug -> Crew
var _members := {}           # Person-instance_id -> Member
var _queue: Array = []       # Member im Zustand QUEUED
var _token_wait: Array = []  # Member im Zustand RET_TOKEN
var _corpse_queue: Array = []   # {"pos", "from", "weapon"}
var _orphans: Array = []     # {"p", "unseen", "down"}
var _pooled: Array = []      # [Person, Fahrzeug, Zeit] – älteste zuerst (POOL_MAX)
var _threats: Array = []     # [pos, radius, ms]
var _dead_ids := {}          # instance_id zerstörter Fahrzeuge -> ms (kein Neuanmelden durch späte Aufrufe)
var _clock := 0.0
var _tick := 0.0
var _slow := 0.0
var _build_left := 0
var _unhide_left := 0
var _sfx_ms := 0
var _wanted_at := -INF
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	name = NODE_NAME


func _enter_tree() -> void:
	var other: Node = instance()
	if other != null and other != self and other.is_inside_tree():
		queue_free()   # EIN Knoten je Runde
		return
	_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null
	_crews.clear()
	_members.clear()
	_queue.clear()
	_token_wait.clear()
	_corpse_queue.clear()
	_orphans.clear()
	_pooled.clear()
	_occ_script = null


# ==============================================================================
#  ÖFFENTLICH: ANLEGEN, ANMELDEN, ZÄHLEN
# ==============================================================================

static func instance() -> Node:
	if _inst != null and is_instance_valid(_inst) and not _inst.is_queued_for_deletion():
		return _inst
	return null


## Den Knoten unter host (main) anlegen – mehrfach harmlos, gibt den bestehenden zurück. Danach setup(main).
static func create(host: Node) -> Node:
	var me := instance()
	if me != null:
		return me
	if host == null or not is_instance_valid(host):
		return null
	var script: Script = load(SCRIPT_PATH)
	me = script.new()
	_inst = me
	host.add_child(me)
	return me


## main.gd ruft das nach dem Aufbau von Verkehr, Passanten, Polizei-Einsatz und Drohnen. Holt alles über die Feldnamen von main.
func setup(main: Node) -> void:
	_main = main
	_rng = LifeSeed.rng(SALT)
	if not enabled or main == null:
		set_process(false)
		return
	_traffic = _field("traffic")
	_crowd = _field("crowd")
	_response = _field("police_response")
	_drones = _field("police_drones")
	_npc_combat = _field("npc_combat")
	_notoriety = _field("notoriety")
	_squads = _field("faction_squads")
	_activity = _field("activity")
	_sfx = _field("sfx")
	_nav = _field("navigation")
	_squad = _field("squad")
	_combat = _field("combat")
	_sweeps = _field("sweep_scans")
	_interiors = _field("interiors")
	_walker_script = load(WALKER_PATH)
	_token_fn = _script_has(_walker_script, "path_token")
	_claim_fn = _script_has(_walker_script, "claim_nav_query")
	_break_roles = load(BREAK_ROLES_PATH)
	if _traffic != null and _traffic.get_script() != null:
		_car_full = float((_traffic.get_script() as Script).get_script_constant_map().get("CAR_HEALTH", _car_full))
	_wire()


## Besatzung anmelden. kind "car"|"van"|"flyer" ("police" = "car"); count −1 = würfeln. Schon angemeldet und noch niemand
## ausgestiegen oder gestorben: die Zahl wird ersetzt (Missionen, police_drones beim Bau).
func register(vehicle, kind: String, count := -1) -> void:
	if kind == "police":
		kind = "car"
	if not (kind in KINDS) or vehicle == null or not (vehicle is Object) or not is_instance_valid(vehicle):
		return
	_dead_ids.erase((vehicle as Object).get_instance_id())
	var crew: Crew = _crews.get(vehicle)
	if crew == null:
		_add_crew(vehicle, kind, count)
		return
	if count >= 0 and crew.out.is_empty() and crew.dead == 0 and crew.lost == 0:
		crew.initial = clampi(count, 0, int(SEATS.get(kind, 4)))
		crew.inside = crew.initial
		crew.empty_done = false


## Fahrzeug weg (ohne Abschuss): versteckte Körper freigeben, wer draußen ist, wird Waise.
func forget(vehicle) -> void:
	var crew: Crew = _crews.get(vehicle) if vehicle != null else null
	if crew != null:
		_forget_crew(crew, false)


func crew_inside(vehicle) -> int:
	var crew := _crew(vehicle)
	return crew.inside if crew != null else 0


func crew_out(vehicle) -> int:
	var crew := _crew(vehicle)
	return crew.out.size() if crew != null else 0


## Lebende Besatzung, drinnen und draußen.
func crew_total(vehicle) -> int:
	var crew := _crew(vehicle)
	return crew.inside + crew.out.size() if crew != null else 0


## Ausgestiegene Beamte der ganzen Stadt (ohne Waisen).
func out_total() -> int:
	var n := 0
	for crew: Crew in _crews.values():
		n += crew.out.size()
	return n


## Beamte, die mit einem Fahrzeug zu diesem Tatort unterwegs sind: bestellte (dispatch, noch nicht ausgestiegen, auch abstrakt
## wartende) plus die, die gerade an der Tür bzw. auf dem Weg zum Gehweg sind. Ein Auftrag, den OUT_MAX länger als
## OUT_FULL_GIVEUP festhält, verfällt (_update_crew) – dann zählt er hier nicht mehr, und police_response holt Fußbeamte
## (Integration 2026-10-21: bei vollem OUT_MAX zählten die Wartenden ewig als „unterwegs“, der Tatort blieb leer).
## max_age: ältere Aufträge (seit dispatch bzw. dem abstrakten Warten) zählen nicht mehr – police_response holt dann Fußbeamte
## (Messlauf 2026-10-21: im Stau steckende Wagen und Flugstreifen, die unterwegs ins Gefecht gerieten, hielten den Tatort der
## Stufe 3 bis zu einer Minute mit 0–2 Beamten; wer später doch noch ankommt, steigt wieder ein, wenn der Tatort voll ist).
func pending_for(pos: Vector3, radius: float, max_age := INF) -> int:
	var n := 0
	for crew: Crew in _crews.values():
		var job: Dictionary = crew.job if not crew.job.is_empty() else crew.held
		if not job.is_empty() and _clock - float(job.get("t", _clock)) <= max_age:
			var goal: Vector3 = job.get("goal", Vector3.INF)
			if goal.is_finite() and _flat(goal, pos) <= radius:
				n += _job_size(crew, job)
		for m: Member in crew.out:
			if (m.state == M.QUEUED or m.state == M.STEP) and m.goal.is_finite() and _flat(m.goal, pos) <= radius:
				n += 1
	return n


func is_crew(person) -> bool:
	return person != null and is_instance_valid(person) and _members.has((person as Object).get_instance_id())


func vehicle_of(person):
	if person == null or not is_instance_valid(person):
		return null
	var m: Member = _members.get((person as Object).get_instance_id())
	return m.vehicle if m != null else null


## Für Anzeige und Tests: {inside, out, total, initial, dead, lost, pooled, verdict, kind, temper, job, held, queued (an der Tür
## wartend oder gerade auf dem Weg hinaus), returning (will wieder einsteigen)}.
func crew_info(vehicle) -> Dictionary:
	var crew := _crew(vehicle)
	if crew == null:
		return {}
	var queued := 0
	var returning := 0
	for m: Member in crew.out:
		if m.state == M.QUEUED or m.state == M.STEP:
			queued += 1
		elif m.state != M.ACTIVE:
			returning += 1
	return {"inside": crew.inside, "out": crew.out.size(), "total": crew.inside + crew.out.size(), "initial": crew.initial,
		"dead": crew.dead, "lost": crew.lost, "pooled": crew.pool.size(), "verdict": crew.verdict, "kind": crew.kind,
		"temper": crew.temper, "job": not crew.job.is_empty(), "held": not crew.held.is_empty(), "queued": queued,
		"returning": returning}


## LEER ABGEHOBENE FLUGSTREIFE (police_drones): Wo warten ihre Leute, die wieder einsteigen wollen (Rückweg begonnen, am Gehweg
## wartend, nicht im Gefecht)? Mitte ihrer Standorte, INF = niemand. police_drones landet dann dort zum Abholen.
func pickup_point(vehicle) -> Vector3:
	var crew: Crew = _crews.get(vehicle) if vehicle != null else null
	if crew == null or crew.out.is_empty():
		return Vector3.INF
	var sum := Vector3.ZERO
	var n := 0
	for m: Member in crew.out:
		if m.state != M.RET_TOKEN and m.state != M.RET_WALK and m.state != M.BOARDING and m.state != M.WAIT_BOARD:
			continue
		var p = m.person
		if p == null or not is_instance_valid(p) or p.is_dead or p.in_combat:
			continue
		sum += (p as Node3D).global_position
		n += 1
	return sum / float(n) if n > 0 else Vector3.INF


## Bilanz aller Besatzungen: drinnen + draußen + tot + verloren == angemeldet (Tests).
func balance_ok() -> bool:
	for crew: Crew in _crews.values():
		if crew.inside + crew.out.size() + crew.dead + crew.lost != crew.initial:
			return false
	return true


# ==============================================================================
#  ÖFFENTLICH: EINSATZ
# ==============================================================================

## Auftrag merken: n Beamte (−1 = alle) sollen bei goal aussteigen. Bodenwagen: P1 erkennt die Ankunft selbst
## (at_curb, geparkt oder angekommen und steht); Flugstreife: Signal landed bzw. gelandet im nächsten Takt. Ein zweiter Aufruf vor
## dem Aussteigen ersetzt den Auftrag (Hochstufen). target: Ziel für "fight" (sonst Meta crew_target am Knoten, darf fehlen).
func dispatch(vehicle, goal: Vector3, mode: String, n: int, target = null) -> void:
	var crew := _crew(vehicle)
	if crew == null:
		return
	if not (mode in MODES):
		mode = "scene"
	if target == null and crew.node != null and is_instance_valid(crew.node) and crew.node.has_meta("crew_target"):
		target = crew.node.get_meta("crew_target")
	crew.job = {"goal": goal, "mode": mode, "n": n, "target": target, "t": _clock}
	crew.held = {}
	crew.recall_t = -1.0
	crew.arrive_wait = 0.0


## AUSSTEIGEN lassen. frame leer = selbst bestimmen (frame_of). n −1 = alle (kein Fahrer, der sitzen bleiben müsste).
## Gibt die Zahl der Aussteiger zurück. 0: niemand (OUT_MAX, Fahrzeug fährt noch, "fight" erst wieder nach FIGHT_GAP, außer Sicht
## – dann wartet der Auftrag abstrakt am Wagen und läuft an, sobald die Stelle in die Wachzone kommt).
func deploy(vehicle, frame: Dictionary, goal: Vector3, n: int, mode: String, target = null) -> int:
	var crew := _crew(vehicle)
	if crew == null or not _alive_vehicle(crew.vehicle, crew.kind) or _stolen(crew):
		return 0
	if not (mode in MODES):
		mode = "scene"
	if mode == "fight" and crew.verdict == "bail":
		mode = "bail"   # npc_combat lädt auch beim "bail" im Modus "fight" aus – dann alle, sofort, ohne FIGHT_GAP
	var fight := mode == "fight" or mode == "bail"
	if mode == "fight" and _clock - crew.fight_t < FIGHT_GAP:
		return 0
	if target == null and crew.node != null and crew.node.has_meta("crew_target"):
		target = crew.node.get_meta("crew_target")
	var keep := _keep_inside(crew, mode)
	var want: int = crew.inside - keep if n < 0 else mini(n, crew.inside - keep)
	var room := OUT_MAX - out_total() - _orphans.size()
	crew.out_full = want > 0 and room <= 0   # nur OUT_MAX hält ihn fest (_update_crew: nach OUT_FULL_GIVEUP verfällt der Auftrag)
	want = mini(want, room)
	if want <= 0:
		return 0
	if not _stopped(crew):
		if crew.job.is_empty():
			crew.job = {"goal": goal, "mode": mode, "n": n, "target": target, "t": _clock}
		return 0
	if frame.is_empty():
		frame = frame_of(crew.vehicle)
	var pos: Vector3 = frame.get("pos", Vector3.INF)
	if not pos.is_finite():
		return 0
	if not _wake_zone(pos, VIEW_MARGIN, AGENT_NEAR):
		crew.held = {"frame": frame, "goal": goal, "n": n, "mode": mode, "target": target, "t": _clock}
		crew.job = {}
		stats["held"] = int(stats["held"]) + 1
		return 0
	crew.held = {}
	crew.job = {}
	crew.recall_t = -1.0
	if fight:
		crew.fight_t = _clock
		if target != null and is_instance_valid(target) and target is Node3D:
			crew.last_target = target
			crew.last_target_pos = _presence(target)
	var slots := _slots(crew, frame, want, mode)
	if slots.is_empty():
		return 0
	var right := _flat_dir((frame.get("basis", Basis.IDENTITY) as Basis).x, Vector3.RIGHT)
	var back := _flat_dir((frame.get("basis", Basis.IDENTITY) as Basis).z, Vector3.BACK)
	crew.door_t = maxf(crew.door_t, _clock)
	var gap := BAIL_DOOR_TIME if mode == "bail" else DOOR_TIME
	var index := crew.initial - crew.inside   # Waffen abwechselnd wie die Zentrale (Minigun, Uzi, …)
	for slot: Dictionary in slots:
		var m := Member.new()
		m.vehicle = crew.vehicle
		m.mode = mode
		m.goal = goal if goal.is_finite() else pos
		m.target = target
		m.door = slot["door"]
		m.curb = slot["curb"]
		m.path = slot["path"]
		m.anchor = pos
		var rel: Vector3 = m.door - pos
		m.door_local = Vector3(rel.dot(right), 0.0, rel.dot(back))
		m.side = 1.0 if m.door_local.x >= 0.0 else -1.0
		m.weapon = String(CREW_WEAPONS[index % CREW_WEAPONS.size()])
		index += 1
		m.due = crew.door_t
		crew.door_t += gap
		m.state = M.QUEUED
		crew.inside -= 1
		crew.out.append(m)
		_queue.append(m)
	if mode == "bail":
		stats["bails"] = int(stats["bails"]) + 1
	stats["deployed"] = int(stats["deployed"]) + slots.size()
	crew.empty_done = false
	if crew.kind != "flyer" and _traffic != null:
		_traffic.set_duty(crew.vehicle, 6.0)
		_traffic.wake_car(crew.vehicle, 10.0)
	crew_deployed.emit(crew.vehicle, slots.size())
	return slots.size()


## Alle zurück zum Fahrzeug (Auftrag zurückgenommen, wer draußen ist, geht zur Tür). Wer gerade kämpft, kommt danach.
func recall(vehicle) -> void:
	var crew: Crew = _crews.get(vehicle) if vehicle != null else null
	if crew == null:
		return
	crew.job = {}
	crew.held = {}
	if crew.verdict != "bail":
		crew.verdict = "stay"
	if crew.recall_t < 0.0:
		crew.recall_t = _clock
	for m: Member in crew.out.duplicate():
		if m.state == M.QUEUED:
			_cancel_queued(crew, m)
		elif m.person != null and is_instance_valid(m.person):
			return_member(m.person)


## Ein Beamter geht zu Fuß zurück zu seiner Tür (police_response._drop). true = P1 führt ihn ab jetzt. false = keiner von uns
## (mehr): kein Fahrzeug, Waise, tot, bekehrt – dann gilt _stand_down beim Aufrufer.
func return_member(person) -> bool:
	if person == null or not is_instance_valid(person):
		return false
	var m: Member = _members.get((person as Object).get_instance_id())
	if m == null:
		return false
	var crew: Crew = _crews.get(m.vehicle)
	if crew == null or person.is_dead or person.persuaded_by != null:
		return false
	match m.state:
		M.STEP:
			m.return_after = true
		M.ACTIVE:
			_begin_return(m)
	return true


## Darf das Fahrzeug abfahren/abheben? Alle drin, alle tot – oder RETURN_TIMEOUT nach dem Rückruf (die Fehlenden werden Waisen).
## Auch LEER (0 drin, niemand draußen): Die Fahrzeuge fahren und fliegen ohne Fahrer.
func ready_to_leave(vehicle) -> bool:
	var crew: Crew = _crews.get(vehicle) if vehicle != null else null
	if crew == null or crew.out.is_empty():
		return true
	if crew.recall_t >= 0.0 and _clock - crew.recall_t >= RETURN_TIMEOUT:
		for m: Member in crew.out.duplicate():
			if m.state == M.QUEUED:
				_cancel_queued(crew, m)
			else:
				_orphan(m)
		return true
	return false


## ABSCHUSS: Wer drinsitzt, stirbt – VOR der Explosion rufen (traffic.car_destroying, police_drones._crash). Versteckte werden an
## der Aufschlagstelle at sichtbar und sterben, nie Ausgestiegene liegen danach als Leichen da (Wachzone). Zählt CREW_DEATH_EVENT
## je Toten beim Schützen (culprit, sonst last_attacker/culprit des Fahrzeugs). Danach ist die Besatzung vergessen: Wer draußen ist,
## überlebt als Waise. Gibt die Zahl der Toten zurück (genau einmal je Fahrzeug).
func kill_inside(vehicle, at: Vector3, culprit) -> int:
	var crew := _crew(vehicle, true, true)
	if crew == null:
		return 0
	if not at.is_finite():
		at = _pos_of(crew)
	for m: Member in crew.out.duplicate():
		if m.state == M.QUEUED:
			_cancel_queued(crew, m)   # stand noch an der Tür: saß noch drin
	var n := crew.inside
	if n > 0:
		var i := 0
		for p in crew.pool.duplicate():
			_pool_erase(crew, p)
			if p == null or not is_instance_valid(p):
				continue
			var spot := at + _ring(i)
			spot.y = _ground_y(spot, at.y)
			_unhide(p, spot, spot - at)
			_kill(p, at)
			i += 1
		var rest := n - i
		if rest > 0 and _wake_zone(at, VIEW_MARGIN, AGENT_NEAR):
			for k in mini(rest, maxi(CORPSES_MAX - i, 0)):
				var spot := at + _ring(i + k)
				spot.y = _ground_y(spot, at.y)
				_corpse_queue.append({"pos": spot, "from": at, "weapon": CREW_WEAPONS[(i + k) % CREW_WEAPONS.size()]})
		crew.dead += n
		crew.inside = 0
		stats["deaths"] = int(stats["deaths"]) + n
		stats["deaths_inside"] = int(stats["deaths_inside"]) + n   # im zerstörten Fahrzeug
		_report_deaths(culprit if _valid(culprit) else _culprit_of(crew), n, at)
	_forget_crew(crew, true)
	return n


## Rahmen fürs Aussteigen aus dem Fahrzeug selbst (Flugstreife: police_drones.door_frame, sonst Rückfall).
func frame_of(vehicle) -> Dictionary:
	if vehicle == null or not (vehicle is Object) or not is_instance_valid(vehicle):
		return {}
	var kind := _kind_of(vehicle)
	if kind == "":
		var crew: Crew = _crews.get(vehicle)
		if crew == null:
			return {}
		kind = crew.kind
	var node = vehicle.get("node")
	if node == null or not is_instance_valid(node) or not (node is Node3D):
		return {}
	var pos: Vector3 = (node as Node3D).global_position
	if kind == "flyer":
		if _drones != null and is_instance_valid(_drones) and _drones.has_method("door_frame"):
			var f: Variant = _drones.call("door_frame", vehicle)
			if f is Dictionary and not (f as Dictionary).is_empty():
				return f
		var heading: Vector3 = vehicle.get("heading") if vehicle.get("heading") is Vector3 else Vector3.FORWARD
		var yaw := atan2(-heading.x, -heading.z)
		var ground := Terrain.ground_at(pos.x, pos.z) if Terrain.active else 0.0
		return {"pos": Vector3(pos.x, ground, pos.z), "basis": Basis(Vector3.UP, yaw), "hl": FLYER_HL, "hw": FLYER_HW,
			"curb": 1.0, "rear": false}
	var ground_y: float = float(vehicle.get("ground_y")) if vehicle.get("ground_y") != null else _ground_y(pos, 0.0)
	return {"pos": Vector3(pos.x, ground_y, pos.z), "basis": Basis(Vector3.UP, float(vehicle.get("yaw"))),
		"hl": float(vehicle.get("half_length")), "hw": float(vehicle.get("half_width")), "curb": 1.0, "rear": kind == "van"}


# ==============================================================================
#  ÖFFENTLICH: SELBST ENTSCHEIDEN (Wunsch 2) UND FENSTER
# ==============================================================================

## Die Besatzung entscheidet selbst: "stay" (drinbleiben und aus den Fenstern schießen), "dismount" (aussteigen, Modus "fight" –
## alle, auch ein einzelner Beamter: kein Fahrer) oder "bail" (alle raus). ctx – alle Schlüssel dürfen fehlen, dann wird selbst
## geschätzt:
##   target (Figur), target_pos, distance, los (aus dem Fahrzeug zu sehen), target_on_foot, target_inside (im Haus), target_high,
##   cover (Fahrzeug steht als Deckung zwischen Besatzung und Ziel), health 0..1, burning, threat (bool oder 0..1, ≥ 0,5 = schwer),
##   under_fire, can_drive, airborne (Flugstreife in der Luft), caller_deploys (true: der Fragende ruft deploy selbst), force.
## Abgewogen alle EVAL_EVERY (je Besatzung gewürfelt), Hysterese HYST, höchstens ein Wechsel je SWITCH_MIN; "bail" sofort.
func decide(vehicle, ctx := {}) -> String:
	var verdict := _decide(vehicle, ctx)
	var verdicts: Dictionary = stats["verdicts"]
	verdicts[verdict] = int(verdicts.get(verdict, 0)) + 1
	return verdict


func _decide(vehicle, ctx: Dictionary) -> String:
	var crew := _crew(vehicle)
	if crew == null:
		return "stay"
	crew.decided_t = _clock
	crew.caller_deploys = bool(ctx.get("caller_deploys", false))
	_note_target(crew, ctx)
	if crew.inside <= 0:
		return "dismount" if not crew.out.is_empty() else "stay"
	if _heavy_threat(crew, ctx):
		crew.bail_t = _clock
		if crew.verdict != "bail":
			_switch(crew, "bail")
		return "bail"
	if crew.verdict == "bail":
		if _clock - crew.bail_t < BAIL_HOLD:
			return "bail"
		crew.verdict = "stay"   # die Gefahr ist vorbei: neu abwägen
		crew.next_eval = 0.0
	if _clock < crew.next_eval and not bool(ctx.get("force", false)):
		return crew.verdict
	crew.next_eval = _clock + crew.rng.randf_range(EVAL_EVERY.x, EVAL_EVERY.y)
	var want := "dismount" if _dismount_score(crew, ctx) > 0.0 else "stay"
	if want != crew.verdict and _clock - crew.switch_t >= SWITCH_MIN:
		_switch(crew, want)
	return crew.verdict


## Wie viele dürfen gerade aus den Fenstern schießen: "bail" keiner (sie springen raus); sonst jeder, der drin sitzt, bis zu
## WINDOW_GUNS je Art (Streife/Flugstreife 4, Bulli 2 – nur die Kabinenfenster). Kein Fahrer, der fahren muss (Nutzer: „auto
## brauchen keinen fahrer“) – wer von ihnen wirklich feuert, entscheidet die freie Sicht je Mündung (vehicle_guns.gd).
func shooters_inside(vehicle) -> int:
	var crew := _crew(vehicle)
	if crew == null or crew.inside <= 0 or crew.verdict == "bail":
		return 0
	return clampi(crew.inside, 0, int(WINDOW_GUNS.get(crew.kind, 2)))


## Mündung des i-ten Schützen (Welt): Seitenfenster auf der Seite von aim (vorn, hinten), beim Bulli als dritte die Hecktür.
## Nur noch Rückfall – die Fensterläufe selbst führt vehicle_guns.gd (Halterung je Sitz, Arm des Insassen).
func window_point(vehicle, index: int, aim: Vector3) -> Vector3:
	var frame := frame_of(vehicle)
	if frame.is_empty():
		return Vector3.INF
	var pos: Vector3 = frame["pos"]
	var basis: Basis = frame["basis"]
	var right := _flat_dir(basis.x, Vector3.RIGHT)
	var back := _flat_dir(basis.z, Vector3.BACK)
	var hl := float(frame["hl"])
	var hw := float(frame["hw"])
	var node = vehicle.get("node")
	var top: float = (node as Node3D).global_position.y if node is Node3D else pos.y + 0.6
	var side := 1.0 if (aim - pos).dot(right) >= 0.0 else -1.0
	if bool(frame.get("rear", false)) and index == 2:
		return pos + back * (hl + 0.1) + Vector3.UP * (top - pos.y + 1.1)
	var along := -0.25 * hl if index % 2 == 0 else 0.2 * hl
	return pos + right * side * (hw + 0.2) + back * along + Vector3.UP * (top - pos.y + WINDOW_HEIGHT)


## Treffer aufs Fahrzeug, während drin geschossen wird: Mit WINDOW_HIT_CHANCE je Schütze (höchstens einer je WINDOW_HIT_GAP)
## stirbt einer der Schützen am Fenster – er fällt tot aus der Tür, wenn man es sieht; CREW_DEATH_EVENT beim Schützen. Je Treffer
## rufen (police_drones bei Treffern auf eine Flugstreife; Bodenwagen laufen über traffic.car_damaged). roll = false: sicher
## (ohne Würfel und Sperre). true = einer ist tot.
func window_hit(vehicle, culprit = null, roll := true) -> bool:
	var crew: Crew = _crews.get(vehicle) if vehicle != null else null
	if crew == null or crew.inside <= 0:
		return false
	var shooters := shooters_inside(vehicle)
	if shooters <= 0:
		return false
	if roll:
		# höchstens 2 Schützen zählen (fw_plan §4): vier Läufe heißen nicht doppelte Todeschance je Treffer
		if _clock - crew.window_t < WINDOW_HIT_GAP or _rng.randf() >= WINDOW_HIT_CHANCE * float(mini(shooters, 2)):
			return false
	crew.window_t = _clock
	crew.inside -= 1
	crew.dead += 1
	stats["deaths"] = int(stats["deaths"]) + 1
	stats["window_hits"] = int(stats["window_hits"]) + 1
	var frame := frame_of(vehicle)
	var at := _pos_of(crew)
	var out_dir := Vector3.RIGHT
	if not frame.is_empty():
		out_dir = _flat_dir((frame["basis"] as Basis).x, Vector3.RIGHT)
		at = (frame["pos"] as Vector3) + out_dir * (float(frame["hw"]) + DOOR_OUT)
		at.y = _ground_y(at, (frame["pos"] as Vector3).y)
	if at.is_finite() and _wake_zone(at, VIEW_MARGIN, AGENT_NEAR):
		if not crew.pool.is_empty():
			var p = crew.pool.back()
			_pool_erase(crew, p)
			if p != null and is_instance_valid(p):
				_unhide(p, at, out_dir)
				_kill(p, at - out_dir)
		else:
			_corpse_queue.append({"pos": at, "from": at - out_dir, "weapon": CREW_WEAPONS[0]})
	elif not crew.pool.is_empty():
		_free_body(crew.pool.back(), crew)
	_report_deaths(culprit if _valid(culprit) else _culprit_of(crew), 1, at)
	return true


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	_clock += delta
	_build_left = SPAWN_PER_FRAME
	_unhide_left = UNHIDE_PER_FRAME
	if not _queue.is_empty():
		_run_queue()
	if not _token_wait.is_empty():
		_run_tokens()
	if not _corpse_queue.is_empty():
		_run_corpses()
	_tick += delta
	if _tick >= TICK:
		var dt := _tick
		_tick = 0.0
		_update(dt)
	_slow += delta
	if _slow >= SLOW_TICK:
		var dt := _slow
		_slow = 0.0
		_slow_update(dt)


func _update(dt: float) -> void:
	for crew: Crew in _crews.values():
		_update_crew(crew, dt)
	if not _orphans.is_empty():
		_update_orphans(dt)
	var inside := 0
	var out := 0
	for crew: Crew in _crews.values():
		inside += crew.inside
		out += crew.out.size()
	stats["inside"] = inside
	stats["out"] = out
	stats["pooled"] = _pooled.size()


func _update_crew(crew: Crew, dt: float) -> void:
	if not _alive_vehicle(crew.vehicle, crew.kind):
		# ABSTURZ (Flugstreife State.CRASH, Flugwagen crashing): Die Besatzung bleibt angemeldet, bis kill_inside sie beim Aufschlag
		# tötet. Vergessen hieß: kill_inside würfelte eine NEUE Besatzung (Review 2026-10-21: 2 statt 3 Tote, 12 statt 18
		# Fahndung, Versteckte per remove_person entfernt statt an der Absturzstelle getötet, Missionsbesatzung übergangen).
		# Niemand steigt mehr aus oder ein (_alive_vehicle/_stopped sperren); wer draußen ist, wird weiter geführt.
		if _crashing(crew) and (crew.crash_t < 0.0 or _clock - crew.crash_t < CRASH_FORGET):
			if crew.crash_t < 0.0:
				crew.crash_t = _clock
			crew.job = {}
			crew.held = {}
			for m: Member in crew.out.duplicate():
				_update_member(crew, m, dt)
			return
		_forget_crew(crew, false)
		return
	crew.crash_t = -1.0
	# GESTOHLEN (Agent am Steuer – geht nur ohne Besatzung an Bord, „CREW ON BOARD“): Der Wagen gehört nicht mehr der Streife.
	# Kein Auftrag, kein Halten, kein Blaulicht; wer draußen ist, wird Waise (Review 2026-10-21: halt() alle 0,25 s fror den
	# gestohlenen Wagen bis zu ~55 s ein, die Ausgestiegenen warteten in WAIT_BOARD auf einen Wagen, der nie frei wurde).
	var stolen := _stolen(crew)
	if stolen and (not crew.out.is_empty() or not crew.job.is_empty() or not crew.held.is_empty()):
		_lose_to_thief(crew)
	# Flugstreife: Auftrag bzw. abstrakt wartender Ausstieg ohne Landung dazu (abgehoben, Landung ohne Signal abgebrochen) ist
	# verfallen – sonst zählte pending_for Phantom-Beamte, und die nächste eigene Landung irgendwo setzte sie zum alten Tatort ab
	# (Review 2026-10-21). held entsteht nur gelandet; job hängt an einem Landeauftrag bei police_drones (landing_job).
	if crew.kind == "flyer" and not _stopped(crew):
		if not crew.held.is_empty():
			crew.held = {}
		if not crew.job.is_empty() and _clock - float(crew.job.get("t", _clock)) > FLYER_JOB_GRACE and _no_landing(crew):
			crew.job = {}
	# Auftrag: angekommen bzw. gelandet -> aussteigen; abstrakt wartender: sobald die Stelle in der Wachzone liegt
	if not crew.job.is_empty():
		if _arrived(crew, dt):
			var job := crew.job
			crew.out_full = false
			deploy(crew.vehicle, {}, job.get("goal", Vector3.INF), int(job.get("n", -1)), String(job.get("mode", "scene")),
				job.get("target"))
			# OUT_MAX voll (Straßenkämpfe ringsum): nach OUT_FULL_GIVEUP verfällt der Auftrag – die Besatzung bleibt drin, und
			# police_response füllt den Tatort mit Fußbeamten auf (pending_for zählt ihn dann nicht mehr)
			crew.full_t = crew.full_t + dt if crew.out_full and not crew.job.is_empty() else 0.0
			if crew.full_t >= OUT_FULL_GIVEUP:
				crew.job = {}
				crew.full_t = 0.0
				stats["out_full"] = int(stats["out_full"]) + 1
	elif not crew.held.is_empty() and String(crew.held.get("mode", "")) in ["fight", "bail"] 			and _clock - float(crew.held.get("t", _clock)) > HELD_FIGHT_MAX:
		crew.held = {}   # außer Sicht ausgestiegen wäre längst vorbei: verfällt
	elif not crew.held.is_empty() and _stopped(crew):
		var held := crew.held
		var frame: Dictionary = held.get("frame", {})
		var pos: Vector3 = frame.get("pos", _pos_of(crew))
		if pos.is_finite() and _flat(pos, _pos_of(crew)) > 1.5:
			frame = {}   # das Fahrzeug steht inzwischen woanders
		if _wake_zone(_pos_of(crew), VIEW_MARGIN, AGENT_NEAR):
			deploy(crew.vehicle, frame, held.get("goal", Vector3.INF), int(held.get("n", -1)), String(held.get("mode", "scene")),
				held.get("target"))
	if not crew.out.is_empty():   # ohne Leute draußen keine Kopie (rund 35 Besatzungen viermal je Sekunde)
		for m: Member in crew.out.duplicate():
			_update_member(crew, m, dt)
	# Leute draußen: Blaulicht an, Wagen wach und stehen lassen (nie den Wagen eines Agenten)
	if not crew.out.is_empty() and crew.kind != "flyer" and _traffic != null and not stolen:
		var car = crew.vehicle
		_traffic.set_duty(car, 4.0)
		_traffic.wake_car(car, 4.0)
		if not bool(car.get("parked")) and not bool(car.get("at_curb")) and absf(float(car.get("speed"))) < 1.5:
			_traffic.halt(car, 0.6)
	# Entscheidung ohne deploy des Fragenden: nach ACT_GRACE selbst, sobald das Fahrzeug steht (einmal je Entscheidung)
	if (crew.verdict == "dismount" or crew.verdict == "bail") and not crew.caller_deploys and crew.act_t > crew.fight_t \
			and _clock - crew.act_t >= ACT_GRACE and _clock - crew.decided_t < FIGHT_RECENT * 2.0 and _stopped(crew):
		crew.act_t = -INF
		var mode := "bail" if crew.verdict == "bail" else "fight"
		if deploy(crew.vehicle, {}, crew.last_target_pos, -1, mode, crew.last_target) > 0:
			stats["self_deploys"] = int(stats["self_deploys"]) + 1
	# Leer (alle tot oder weg): Bodenwagen parkt und wird nicht mehr angefordert
	if crew.inside + crew.out.size() == 0 and not crew.empty_done:
		crew.empty_done = true
		if crew.kind != "flyer" and _traffic != null and not bool(crew.vehicle.get("parked")) \
				and crew.vehicle.get("driver") == null:
			_traffic.abandon(crew.vehicle)


func _update_member(crew: Crew, m: Member, dt: float) -> void:
	if m.state == M.QUEUED:
		return
	var p = m.person
	if p == null or not is_instance_valid(p):
		_drop_member(crew, m)
		crew.lost += 1   # verschwunden (Müllwagen, entfernt)
		return
	if p.is_dead:
		_drop_member(crew, m)
		crew.dead += 1
		stats["deaths"] = int(stats["deaths"]) + 1
		stats["deaths_out"] = int(stats["deaths_out"]) + 1   # draußen gefallen (Gefecht, Tatort) – Messung, wo Tote entstehen
		return
	if p.persuaded_by != null:
		_drop_member(crew, m)
		crew.lost += 1   # gehört jetzt dem Spieler (Persuadertron)
		for meta: String in ["crew_of", "crew_mode"]:
			if p.has_meta(meta):
				p.remove_meta(meta)
		return
	var fighting := bool(p.in_combat)
	# Rückweg zu lang (versperrt, Wagen weg): Waise. Wer auf eine leer abgehobene Flugstreife wartet, bekommt die doppelte Zeit
	# (sie muss erst zum Abholen landen, police_drones)
	var limit_return := RETURN_TIMEOUT
	if m.state == M.WAIT_BOARD and crew.kind == "flyer" and not _stopped(crew):
		limit_return = RETURN_TIMEOUT * 2.0
	if m.state != M.ACTIVE and m.state != M.STEP and m.return_t >= 0.0 and _clock - m.return_t >= limit_return:
		_orphan(m)
		return
	match m.state:
		M.STEP:
			if not p.is_on_script_path() and _clock - m.since > 3.0:
				_on_step_done(m)   # Bahn lief ohne Signal aus (ersetzt) – nicht stehen lassen
		M.ACTIVE:
			var duty := _on_duty(p)
			m.idle = 0.0 if fighting or duty else m.idle + dt
			var limit := FIGHT_IDLE if (m.mode == "fight" or m.mode == "bail") else SCENE_IDLE
			if not duty and not fighting and m.idle >= limit and _may_return(crew, m):
				_begin_return(m)
			elif not fighting:
				_lod(crew, m, dt)
		M.RET_TOKEN:
			if not fighting:
				_lod(crew, m, dt)
		M.RET_WALK:
			if fighting:
				m.state = M.RET_TOKEN   # erst kämpfen, dann neu losgehen (mit Token)
				if not _token_wait.has(m):
					_token_wait.append(m)
				return
			var d := _flat((p as Node3D).global_position, _return_point(m))
			if d <= ARRIVE_REACH:
				_start_board(m)
				return
			if d < m.best - 0.3:
				m.best = d
				m.stall = 0.0
			else:
				m.stall += dt
			if m.stall >= STALL_TIME:
				m.stall = 0.0
				m.best = INF
				m.tries += 1
				if d <= STALL_REACH:
					_start_board(m)
				elif m.tries > RETRIES:
					_orphan(m)
				else:
					m.state = M.RET_TOKEN
					_token_wait.append(m)
				return
			_lod(crew, m, dt)
		M.BOARDING:
			if not p.is_on_script_path() and _clock - m.since > 2.0:
				_board(m)
		M.WAIT_BOARD:
			if fighting:
				return
			if _boardable(crew):
				var door := _door_now(m)
				if door.is_finite() and _flat((p as Node3D).global_position, door) <= BOARD_NEAR:
					_board(m)
				else:
					_start_board(m)


## Sichtbarkeit (LOD): LOD_UNSEEN weder im Bild noch nah an einem Agenten -> sofort und unsichtbar wieder drin.
func _lod(crew: Crew, m: Member, dt: float) -> void:
	var p = m.person
	if _wake_zone((p as Node3D).global_position, VIEW_MARGIN, LOD_AGENT):
		m.unseen = 0.0
		return
	m.unseen += dt
	if m.unseen < LOD_UNSEEN or p.in_combat or not _alive_vehicle(crew.vehicle, crew.kind):
		return
	_stash(p, crew)
	_drop_member(crew, m)
	crew.inside += 1
	stats["recalls_lod"] = int(stats["recalls_lod"]) + 1
	if crew.out.is_empty():
		crew.recall_t = -1.0
		crew_boarded.emit(crew.vehicle)


func _slow_update(_dt: float) -> void:
	if _drones == null:
		_drones = _field("police_drones")
	_wire()
	var now := Time.get_ticks_msec()
	for id in _dead_ids.keys():
		if now - int(_dead_ids[id]) > DEAD_MEMORY_MS:
			_dead_ids.erase(id)
	while not _threats.is_empty() and now - int(_threats[0][2]) > THREAT_MS:
		_threats.pop_front()
	_refill_step()
	_wanted_step()


# ==============================================================================
#  AUSSTEIGEN: WARTESCHLANGE AN DER TÜR
# ==============================================================================

func _run_queue() -> void:
	for m: Member in _queue.duplicate():
		if _build_left <= 0 and _unhide_left <= 0:
			return
		if m.due > _clock:
			continue
		var crew: Crew = _crews.get(m.vehicle)
		if crew == null or m.state != M.QUEUED:
			_queue.erase(m)
			continue
		# Fahrzeug weggefahren oder abgehoben, bevor er dran war: sitzen bleiben
		if not _stopped(crew) or _flat(_pos_of(crew), m.anchor) > 1.5:
			_cancel_queued(crew, m)
			continue
		_appear(crew, m)


## Einer erscheint an der Tür (aus dem Vorrat oder neu gebaut) und geht per Skriptbahn auf den Gehweg.
func _appear(crew: Crew, m: Member) -> void:
	var facing: Vector3 = (m.path[m.path.size() - 1] - m.door) if m.path.size() > 0 else Vector3.ZERO
	facing.y = 0.0
	var p = null
	if not crew.pool.is_empty():
		if _unhide_left <= 0:
			return
		_unhide_left -= 1
		p = crew.pool.back()
		_pool_erase(crew, p)
		if p == null or not is_instance_valid(p) or p.is_dead:
			return   # nächstes Bild ein anderer Körper bzw. ein Neubau
		_unhide(p, m.door, facing)
		stats["unhidden"] = int(stats["unhidden"]) + 1
	else:
		if _build_left <= 0 or _crowd == null or not _crowd.has_method("spawn_unit"):
			return
		_build_left -= 1
		# KOPPLUNG (Fixer 2026-10-21): Dieser Neubau trägt den Look des Insassen, der eben noch auf dem obersten besetzten Platz saß
		# (car_occupants zählt crew_inside + die Wartenden an der Tür; der oberste steigt zuerst aus). Abgelegt unmittelbar vor
		# GENAU diesem Bau und danach verworfen – keine Liste, die ein anderer Wagen, eine Leiche oder ein Fußbeamter leert.
		var occ_script := _occupants()
		if occ_script != null:
			occ_script.call("expect_leaver", _vehicle_node(crew), crew.inside + _queued_of(crew.vehicle) - 1)
		p = _crowd.spawn_unit(Config.ROLE_POLICE, m.door, m.weapon, CREW_HEALTH)
		if occ_script != null:
			occ_script.call("clear_leaver")
		if p == null:
			_cancel_queued(crew, m)
			return
		stats["spawned"] = int(stats["spawned"]) + 1
		if facing != Vector3.ZERO:
			(p as Node3D).rotation.y = atan2(-facing.x, -facing.z)
	_queue.erase(m)
	m.person = p
	m.state = M.STEP
	m.since = _clock
	_members[(p as Object).get_instance_id()] = m
	p.set_meta("crew_of", (crew.vehicle as Object).get_instance_id())
	p.set_meta("crew_mode", m.mode)
	p.controlled = true
	p.panic_time = 0.0
	p.hold_still = false
	p.facing_override = false
	p.speed_factor = RUN_FACTOR if (m.mode == "fight" or m.mode == "bail") else 1.0
	p.set_weapon_drawn(m.mode != "scene")
	if p.has_method("wake"):
		p.wake(WAKE_TIME)
	_door_fx(crew, m.door, m.side, true)
	p.life_hold = true
	if bool(p.follow_script_path(m.path, Config.NPC_SPEED)):
		var done := _on_step_done.bind(m)
		if not p.script_path_done.is_connected(done):
			p.script_path_done.connect(done, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	else:
		_on_step_done.call_deferred(m)


## Auf dem Gehweg angekommen: übergeben (Tatort, Gefecht, Zugriff) oder stehen bleiben.
func _on_step_done(m: Member) -> void:
	if m.state != M.STEP:
		return
	var p = m.person
	if p == null or not is_instance_valid(p) or p.is_dead:
		return
	p.life_hold = false
	m.state = M.ACTIVE
	m.since = _clock
	m.idle = 0.0
	m.unseen = 0.0
	if m.return_after:
		_begin_return(m)
		return
	var handed := false
	var crew: Crew = _crews.get(m.vehicle)
	if m.mode == "fight" or m.mode == "bail":
		if _target_ok(m.target) and _npc_combat != null and is_instance_valid(_npc_combat) and _npc_combat.has_method("provoke"):
			_npc_combat.provoke(p, m.target)
			handed = true
		elif m.mode == "fight":
			# Ziel schon weg (tot, verschwunden), bevor er auf dem Gehweg stand: wieder einsteigen, statt einen Tatort in der
			# Nähe über sein Soll aufzublähen (Feinschliff 2026-10-21, Fenstermessung: 9 statt 7 Beamte am Tatort)
			if crew != null and _may_return(crew, m):
				_begin_return(m)
				return
			handed = _adopt(m)
	else:
		handed = _adopt(m)
	m.handed = handed
	if not handed:
		# Kein Abnehmer (Tatort voll, Polizei aus): gleich zurück in den Wagen statt SCENE_IDLE lang herumzustehen
		if m.mode == "scene" and crew != null and _may_return(crew, m):
			_begin_return(m)
			return
		if p.has_method("park"):
			p.park()


func _adopt(m: Member) -> bool:
	if _response == null or not is_instance_valid(_response) or not _response.has_method("adopt"):
		return false
	if _response.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	var at: Vector3 = m.goal if m.goal.is_finite() else (m.person as Node3D).global_position
	return bool(_response.adopt(m.person, at))


## Wartende an der Tür dieses Fahrzeugs (noch im Wagen, siehe car_occupants._crew_count).
func _queued_of(vehicle) -> int:
	var n := 0
	for q: Member in _queue:
		if q.vehicle == vehicle and q.state == M.QUEUED:
			n += 1
	return n


## Fahrzeugknoten (car.node / Drone.node – die Saat der Insassen, car_occupants.passenger_seed).
func _vehicle_node(crew: Crew) -> Node:
	if crew.node != null and is_instance_valid(crew.node):
		return crew.node
	var node: Variant = (crew.vehicle as Object).get("node") if crew.vehicle is Object else null
	return node as Node if is_instance_valid(node) and node is Node else null


## car_occupants.gd mit expect_leaver/clear_leaver (einmal geladen; null ohne – dann ohne Kopplung).
func _occupants() -> Script:
	if _occ_checked:
		return _occ_script
	_occ_checked = true
	if ResourceLoader.exists(OCCUPANTS_PATH):
		var script: Variant = load(OCCUPANTS_PATH)
		if script is Script:
			var names := {}
			for method: Dictionary in (script as Script).get_script_method_list():
				names[String(method.get("name", ""))] = true
			if names.has("expect_leaver") and names.has("clear_leaver"):
				_occ_script = script
	return _occ_script


func _cancel_queued(crew: Crew, m: Member) -> void:
	_queue.erase(m)
	crew.out.erase(m)
	crew.inside += 1
	m.state = -1


# ==============================================================================
#  TÜRPUNKTE
# ==============================================================================

## Plätze für n Aussteiger: [{door, curb, path}]. EINE Gehweg-Abfrage (closest_point) je Einsatz, danach nur Versatz.
func _slots(crew: Crew, frame: Dictionary, n: int, mode: String) -> Array:
	var result: Array = []
	var pos: Vector3 = frame.get("pos", Vector3.INF)
	var basis: Basis = frame.get("basis", Basis.IDENTITY)
	var hl := float(frame.get("hl", 2.3))
	var hw := float(frame.get("hw", 1.1))
	var side := 1.0 if float(frame.get("curb", 1.0)) >= 0.0 else -1.0
	var rear := bool(frame.get("rear", crew.kind == "van"))
	var right := _flat_dir(basis.x, Vector3.RIGHT)
	var back := _flat_dir(basis.z, Vector3.BACK)
	var fwd := -back
	var out_dir := right * side
	# Sonde eine Reihe weiter draußen: rastet sie nicht zurück, passen zwei Reihen; sonst so weit, wie der Gehweg reicht
	var rows := 1
	var lat0 := CURB_OUT
	var probe := pos + out_dir * (hw + CURB_OUT + ROW_GAP)
	var snap := _snap(probe)
	if snap.is_finite():
		var reach := (snap - pos).dot(out_dir) - hw
		if _flat(snap, probe) <= SNAP_TOLERANCE:
			rows = 2
		elif reach >= CURB_OUT - 0.3:
			lat0 = minf(CURB_OUT, reach - 0.1)
		else:
			rows = 0   # Hauswand, Brüstung: auf dieser Seite niemand
	var taken: Array[Vector3] = []
	for m: Member in crew.out:
		var at: Vector3 = m.curb
		if m.person != null and is_instance_valid(m.person):
			at = (m.person as Node3D).global_position
		if at.is_finite():
			taken.append(at)
	var cands: Array = []
	if rear:
		for row in 2:
			for x: float in [-REAR_X, REAR_X]:
				var curb := pos + right * x + back * (hl + REAR_OUT + float(row) * ROW_GAP)
				var door := pos + right * (x * 0.5) + back * (hl + 0.25)
				cands.append([door, curb, back])
	for row in rows:
		for a: float in ALONG:
			var along := clampf(a, -(hl + 0.2), hl + 0.2)
			var curb := pos + out_dir * (hw + lat0 + float(row) * ROW_GAP) + fwd * along
			var door := pos + out_dir * (hw + DOOR_OUT) + fwd * clampf(along, -hl * 0.55, hl * 0.55)
			cands.append([door, curb, fwd])
	# Rückfall: Gegenseite (Fahrbahn), zwei Reihen
	for row in 2:
		for a: float in ALONG:
			var along := clampf(a, -(hl + 0.2), hl + 0.2)
			var curb := pos - out_dir * (hw + CURB_OUT + float(row) * ROW_GAP) + fwd * along
			var door := pos - out_dir * (hw + DOOR_OUT) + fwd * clampf(along, -hl * 0.55, hl * 0.55)
			cands.append([door, curb, fwd])
	# "bail": weg von der Gefahr (Ziel bzw. letzte Explosion) entlang der Wagenachse, gestaffelt
	var away := fwd
	var danger := crew.last_target_pos
	if not danger.is_finite() and not _threats.is_empty():
		danger = _threats[_threats.size() - 1][0]
	if danger.is_finite():
		away = -fwd if (danger - pos).dot(fwd) > 0.0 else fwd
	for c: Array in cands:
		if result.size() >= n:
			break
		var curb: Vector3 = c[1]
		var free := true
		for t: Vector3 in taken:
			if _flat(t, curb) < SLOT_MIN:
				free = false
				break
		if not free:
			continue
		taken.append(curb)
		var door: Vector3 = c[0]
		door.y = _ground_y(door, pos.y)
		curb.y = _ground_y(curb, pos.y)
		var path := PackedVector3Array([door, curb])
		if mode == "bail":
			var axis: Vector3 = c[2]
			var dir: Vector3 = back if axis == back else away
			var k := result.size()
			var far := curb + dir * (SCATTER.x + (SCATTER.y - SCATTER.x) * float(k % 3) / 2.0)
			far.y = _ground_y(far, curb.y)
			path.append(far)
		result.append({"door": door, "curb": curb, "path": path})
	return result


## Gehweg einrasten (eine Abfrage beim Navigationsserver, ~0,7 ms). INF = unbekannt (Karte nicht bereit, zu weit weg).
func _snap(probe: Vector3) -> Vector3:
	if _nav == null or not is_instance_valid(_nav) or not _nav.has_method("closest_point"):
		return Vector3.INF
	stats["closest"] = int(stats["closest"]) + 1
	var s: Vector3 = _nav.closest_point(probe)
	if not s.is_finite() or (s == Vector3.ZERO and probe.length() > 3.0) or _flat(s, probe) > 4.0:
		return Vector3.INF
	return s


# ==============================================================================
#  EINSTEIGEN
# ==============================================================================

func _begin_return(m: Member) -> void:
	var p = m.person
	if _sweeps != null and is_instance_valid(_sweeps) and _sweeps.has_method("cancel"):
		_sweeps.cancel(p)
	_break_unregister(p)
	p.controlled = true
	p.hold_still = false
	p.facing_override = false
	p.speed_factor = 1.0
	p.life_hold = false
	if not p.in_combat:
		p.set_weapon_drawn(false)
	m.state = M.RET_TOKEN
	m.return_t = _clock
	m.best = INF
	m.stall = 0.0
	m.unseen = 0.0
	if not _token_wait.has(m):
		_token_wait.append(m)


## Je Bild höchstens EIN Laufbefehl (Token des gemeinsamen Eimers); wer nah genug ist, geht ohne Wegsuche per Skriptbahn.
func _run_tokens() -> void:
	for m: Member in _token_wait.duplicate():
		if m.state != M.RET_TOKEN or m.person == null or not is_instance_valid(m.person) or m.person.is_dead:
			_token_wait.erase(m)
			continue
		var p = m.person
		if p.in_combat:
			continue
		var crew: Crew = _crews.get(m.vehicle)
		if crew == null:
			_token_wait.erase(m)
			continue
		var target := _return_point(m)
		if not target.is_finite():
			_token_wait.erase(m)
			_orphan(m)
			continue
		if _flat((p as Node3D).global_position, target) <= DIRECT_REACH:
			_token_wait.erase(m)
			_start_board(m)
			continue
		if not _take_token():
			return
		_token_wait.erase(m)
		p.move_to(target)
		m.state = M.RET_WALK
		m.since = _clock
		return


## Die letzten Meter per Skriptbahn zur Tür (ohne Kollision, keine Wegsuche), dann verstecken (_board).
func _start_board(m: Member) -> void:
	var p = m.person
	var crew_of: Crew = _crews.get(m.vehicle)
	if crew_of != null and crew_of.kind == "flyer" and not _stopped(crew_of):
		# Flugstreife noch in der Luft: am Gehweg warten (WAIT_BOARD), bis sie zum Abholen gelandet ist (pickup_point)
		_token_wait.erase(m)
		if p.has_method("park"):
			p.park()
		m.state = M.WAIT_BOARD
		return
	var door := _door_now(m)
	if not door.is_finite():
		_orphan(m)
		return
	_token_wait.erase(m)
	var pts := PackedVector3Array()
	var curb := _return_point(m)
	if curb.is_finite() and _flat((p as Node3D).global_position, curb) > 0.3 and _flat(curb, door) > 0.2:
		pts.append(curb)
	pts.append(door)
	p.life_hold = true
	m.state = M.BOARDING
	m.since = _clock
	if bool(p.follow_script_path(pts, Config.NPC_SPEED)):
		var done := _on_board_done.bind(m)
		if not p.script_path_done.is_connected(done):
			p.script_path_done.connect(done, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	else:
		p.life_hold = false
		m.state = M.WAIT_BOARD


func _on_board_done(m: Member) -> void:
	if m.state != M.BOARDING:
		return
	if m.person != null and is_instance_valid(m.person):
		m.person.life_hold = false
	_board(m)


func _board(m: Member) -> void:
	var p = m.person
	if p == null or not is_instance_valid(p) or p.is_dead:
		return
	var crew: Crew = _crews.get(m.vehicle)
	if crew == null:
		_orphan(m)
		return
	if not _boardable(crew) or p.in_combat:
		m.state = M.WAIT_BOARD
		return
	var door := _door_now(m)
	_stash(p, crew)
	_drop_member(crew, m)
	crew.inside += 1
	stats["boarded"] = int(stats["boarded"]) + 1
	_door_fx(crew, door if door.is_finite() else _pos_of(crew), m.side, false)
	if crew.out.is_empty():
		crew.recall_t = -1.0
		crew_boarded.emit(crew.vehicle)


## Gehwegpunkt fürs Zurückkommen: der vom Aussteigen – steht das Fahrzeug inzwischen woanders, ein Punkt vor der neuen Tür.
func _return_point(m: Member) -> Vector3:
	var crew: Crew = _crews.get(m.vehicle)
	if crew == null:
		return Vector3.INF
	# Flugstreife in der Luft (leer abgehoben, police_drones holt ab): am eigenen Gehwegpunkt warten, nicht unter dem Wagen
	if crew.kind == "flyer" and not _stopped(crew) and m.curb.is_finite():
		return m.curb
	var door := _door_now(m)
	if not door.is_finite():
		return Vector3.INF
	if m.curb.is_finite() and _flat(_pos_of(crew), m.anchor) < 1.5:
		return m.curb
	var center := _pos_of(crew)
	var out_dir := Vector3(door.x - center.x, 0.0, door.z - center.z)
	out_dir = out_dir.normalized() if out_dir.length() > 0.01 else Vector3.RIGHT
	var point := door + out_dir * (CURB_OUT - DOOR_OUT)
	point.y = _ground_y(point, door.y)
	return point


## Tür dieses Beamten am Fahrzeug, wie es JETZT steht (Rahmen + door_local).
func _door_now(m: Member) -> Vector3:
	var crew: Crew = _crews.get(m.vehicle)
	if crew == null:
		return Vector3.INF
	if _flat(_pos_of(crew), m.anchor) < 0.3:
		return m.door
	var frame := frame_of(crew.vehicle)
	if frame.is_empty():
		return Vector3.INF
	var basis: Basis = frame["basis"]
	var pos: Vector3 = frame["pos"]
	var door := pos + _flat_dir(basis.x, Vector3.RIGHT) * m.door_local.x + _flat_dir(basis.z, Vector3.BACK) * m.door_local.z
	door.y = _ground_y(door, pos.y)
	return door


# ==============================================================================
#  VERSTECKEN UND ZEIGEN (Muster CityLife._stash_now/_unhide)
# ==============================================================================

func _stash(p, crew: Crew) -> void:
	if p.has_method("is_on_script_path") and p.is_on_script_path():
		p.cancel_script_path()
	if _sweeps != null and is_instance_valid(_sweeps) and _sweeps.has_method("cancel"):
		_sweeps.cancel(p)
	_break_unregister(p)
	p.set_weapon_drawn(false)
	p.life_hold = false
	p.controlled = true
	p.speed_factor = 1.0
	p.hold_still = false
	p.facing_override = false
	p.velocity = Vector3.ZERO
	p.nav_agent.velocity = Vector3.ZERO
	p.nav_agent.avoidance_enabled = false
	p.visible = false
	p.collision_layer = 0
	p.displaced = true
	p.asleep = false   # versteckt ist nicht „ruhend“ – process_mode hält ihn an, activity_manager sieht ihn nicht mehr
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var under := _pos_of(crew)
	if under.is_finite():
		(p as Node3D).global_position = under
	if _crowd != null:
		_crowd.pedestrians.erase(p)
		_crowd.awake.erase(p)
	p.set_meta(HIDDEN_META, true)
	crew.pool.append(p)
	_pooled.append([p, crew.vehicle, _clock])
	_trim_pool()


func _unhide(p, at: Vector3, facing: Vector3) -> void:
	_pooled_erase(p)
	if p.has_meta(HIDDEN_META):
		p.remove_meta(HIDDEN_META)
	(p as Node3D).global_position = at
	facing.y = 0.0
	if facing.length_squared() > 0.0001:
		(p as Node3D).rotation.y = atan2(-facing.x, -facing.z)
	p.displaced = false
	p.collision_layer = Config.LAYER_AGENTS
	p.visible = true
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.nav_agent.avoidance_enabled = true
	p.velocity = Vector3.ZERO
	p.asleep = false
	if p.has_method("park"):
		p.park()   # das Laufziel von vor dem Verstecken gilt nicht mehr
	if _crowd != null:
		if not _crowd.pedestrians.has(p):
			_crowd.pedestrians.append(p)
		if not _crowd.awake.has(p):
			_crowd.awake.append(p)


## POOL_MAX: wer am längsten im Wagen schläft, wird freigegeben – die Zahl im Wagen bleibt (beim nächsten Aussteigen: Neubau).
func _trim_pool() -> void:
	while _pooled.size() > POOL_MAX:
		var entry: Array = _pooled.pop_front()
		var crew: Crew = _crews.get(entry[1])
		if crew != null:
			crew.pool.erase(entry[0])
		_free_body(entry[0], null)


func _pool_erase(crew: Crew, p) -> void:
	crew.pool.erase(p)
	_pooled_erase(p)


func _pooled_erase(p) -> void:
	for i in _pooled.size():
		if _pooled[i][0] == p:
			_pooled.remove_at(i)
			return


func _free_body(p, crew) -> void:
	if crew != null:
		(crew as Crew).pool.erase(p)
	_pooled_erase(p)
	if p == null or not is_instance_valid(p):
		return
	if _crowd != null and _crowd.has_method("remove_person"):
		_crowd.remove_person(p)
	else:
		p.queue_free()


# ==============================================================================
#  WAISEN, ABSCHUSS, VERGESSEN
# ==============================================================================

func _drop_member(crew: Crew, m: Member) -> void:
	crew.out.erase(m)
	_queue.erase(m)
	_token_wait.erase(m)
	if m.person != null and is_instance_valid(m.person):
		_members.erase((m.person as Object).get_instance_id())


## Kein Fahrzeug mehr bzw. nicht rechtzeitig zurück: gewöhnlicher Fußpolizist, sobald ihn kein Einsatz mehr führt; verschwindet,
## wenn er ORPHAN_UNSEEN außer Sicht war.
func _orphan(m: Member) -> void:
	var crew: Crew = _crews.get(m.vehicle)
	if crew != null:
		_drop_member(crew, m)
		crew.lost += 1
	else:
		_queue.erase(m)
		_token_wait.erase(m)
		if m.person != null and is_instance_valid(m.person):
			_members.erase((m.person as Object).get_instance_id())
	m.state = -1
	var p = m.person
	if p == null or not is_instance_valid(p) or p.is_dead:
		return
	if p.has_method("is_on_script_path") and p.is_on_script_path():
		p.cancel_script_path()
	p.life_hold = false
	p.set_meta(ORPHAN_META, true)
	_orphans.append({"p": p, "unseen": 0.0, "down": false})
	stats["orphans"] = int(stats["orphans"]) + 1


func _update_orphans(dt: float) -> void:
	for o: Dictionary in _orphans.duplicate():
		var p = o["p"]
		if p == null or not is_instance_valid(p) or p.is_dead or p.persuaded_by != null:
			_orphans.erase(o)
			continue
		if p.in_combat or _on_duty(p):
			o["unseen"] = 0.0
			continue
		if not bool(o["down"]):
			o["down"] = true
			_stand_down(p)
		# Nur das Bild zählt (Feinschliff 2026-10-21): Eine Waise hat keine Aufgabe mehr – nah am Agenten, aber außer Bild, darf sie
		# verschwinden (vorher hielt die Agentennähe sie dauerhaft wach: im Fenstermittel bis 5 Waisen am Tatort, je ~0,4 ms)
		if _wake_zone((p as Node3D).global_position, VIEW_MARGIN, 0.0):
			o["unseen"] = 0.0
			# Im Bild ohne Aufgabe: nach ORPHAN_LINGER zu Fuß aus dem Bild gehen (dann verschwindet er wie jede Waise), statt für
			# immer am Tatort herumzustehen (Fenstermessung 2026-10-21: im Mittel bis 8 Waisen im Bild, je ~0,4 ms). Ein Laufbefehl
			# je ORPHAN_LINGER, nur mit Token des Wegsuch-Eimers; controlled: kein Einsatz und kein Stadtleben holt ihn zurück.
			o["idle"] = float(o.get("idle", 0.0)) + dt
			if float(o["idle"]) >= ORPHAN_LINGER and _take_token():
				o["idle"] = 0.0
				p.controlled = true
				p.move_to(_orphan_exit(p))
			continue
		o["unseen"] = float(o["unseen"]) + dt
		if float(o["unseen"]) >= ORPHAN_UNSEEN:
			_orphans.erase(o)
			if _crowd != null and _crowd.has_method("remove_person"):
				_crowd.remove_person(p)


## Wohin eine Waise aus dem Bild geht: ORPHAN_WALK weg von der Kamera (sonst in eine gewürfelte Richtung).
func _orphan_exit(p) -> Vector3:
	var pos: Vector3 = (p as Node3D).global_position
	var away := Vector3.ZERO
	var cam = _field("camera_rig")
	if cam != null and cam is Node3D:
		away = pos - (cam as Node3D).global_position
		away.y = 0.0
	# Multiplayer Stufe 0 (2026-11-17): weg vom NÄCHSTEN Pivot – eine Zusatzsicht zählt nur, wenn ihr Pivot näher liegt als
	# die lokale Kamera (Gleichstand: lokal). Ohne Zusatzsicht unverändert.
	if Views.extra_count() > 0:
		var ep := Views.nearest_extra_pivot(pos)
		var other := Vector3(pos.x - ep.x, 0.0, pos.z - ep.z)
		if ep.is_finite() and (cam == null or not (cam is Node3D) or other.length() < away.length()):
			away = other
	if away.length() < 1.0:
		var a := _rng.randf() * TAU
		away = Vector3(cos(a), 0.0, sin(a))
	return pos + away.normalized() * ORPHAN_WALK


func _stand_down(p) -> void:
	p.controlled = false
	p.hold_still = false
	p.facing_override = false
	p.speed_factor = 1.0
	p.life_hold = false
	if not p.in_combat:
		p.set_weapon_drawn(false)


## Besatzung abmelden: versteckte Körper frei, Wartende an der Tür bleiben im Fahrzeug (verschwinden mit ihm), Draußen -> Waisen.
func _forget_crew(crew: Crew, destroyed: bool) -> void:
	for p in crew.pool.duplicate():
		_free_body(p, crew)
	crew.pool.clear()
	for m: Member in crew.out.duplicate():
		if m.state == M.QUEUED:
			_queue.erase(m)
			crew.out.erase(m)
			crew.lost += 1
		else:
			_orphan(m)
	_crews.erase(crew.vehicle)
	if destroyed and crew.vehicle != null and is_instance_valid(crew.vehicle):
		var now := Time.get_ticks_msec()
		_dead_ids[(crew.vehicle as Object).get_instance_id()] = now


func _kill(p, from: Vector3) -> void:
	if p == null or not is_instance_valid(p) or p.is_dead:
		return
	var push: Vector3 = (p as Node3D).global_position - from
	push.y = 0.0
	push = push.normalized() if push.length() > 0.01 else Vector3.FORWARD
	if p.has_method("set_last_hit"):
		p.set_last_hit(80.0, (p as Node3D).global_position + Vector3.UP, "blast")
	p.apply_damage(float(p.health) + 1000.0, push, true)


## Leiche eines nie Ausgestiegenen: je Bild höchstens ein Neubau (teilt sich das Budget mit dem Aussteigen).
func _run_corpses() -> void:
	if _build_left <= 0 or _crowd == null or not _crowd.has_method("spawn_unit"):
		return
	var c: Dictionary = _corpse_queue.pop_front()
	_build_left -= 1
	var p = _crowd.spawn_unit(Config.ROLE_POLICE, c["pos"], String(c["weapon"]), CREW_HEALTH)
	if p == null:
		return
	p.set_meta("crew_dead", true)
	p.controlled = true
	_kill(p, c["from"])
	stats["corpses"] = int(stats["corpses"]) + 1


func _report_deaths(culprit, n: int, at: Vector3) -> void:
	if _notoriety == null or not is_instance_valid(_notoriety) or n <= 0 or not _notoriety.has_method("report"):
		return
	var agent = _responsible(culprit)
	if agent == null:
		return
	_notoriety.report(agent, CREW_DEATH_EVENT * float(n), at if at.is_finite() else (agent as Node3D).global_position,
		false, false)   # laut (Wrack, Schüsse): rundum


## Wem wird es zugerechnet? Dem Agenten selbst oder dem, dem ein Bekehrter folgt (wie notoriety._responsible).
static func _responsible(culprit):
	if culprit == null or not is_instance_valid(culprit) or not (culprit is Object):
		return null
	if (culprit as Object).has_method("set_disguised"):
		return culprit
	var leader = (culprit as Object).get("persuaded_by")
	if leader != null and is_instance_valid(leader) and (leader as Object).has_method("set_disguised"):
		return leader
	return null


func _culprit_of(crew: Crew):
	if crew.node != null and is_instance_valid(crew.node) and crew.node.has_meta("last_attacker"):
		return crew.node.get_meta("last_attacker")
	if crew.kind == "flyer":
		return crew.vehicle.get("culprit")
	return null


# ==============================================================================
#  ENTSCHEIDUNG
# ==============================================================================

func _switch(crew: Crew, verdict: String) -> void:
	crew.verdict = verdict
	crew.switch_t = _clock
	if verdict != "stay":
		crew.act_t = _clock


func _note_target(crew: Crew, ctx: Dictionary) -> void:
	var target = ctx.get("target")
	if target != null and is_instance_valid(target) and target is Node3D:
		crew.last_target = target
	var at: Variant = ctx.get("target_pos")
	if at is Vector3 and (at as Vector3).is_finite():
		crew.last_target_pos = at
	elif crew.last_target != null and is_instance_valid(crew.last_target):
		crew.last_target_pos = _presence(crew.last_target)


## Schwere Bedrohung: Explosion/Granate wirklich nah (ctx.threat ab BAIL_THREAT bzw. eigenes Gedächtnis: Radius + THREAT_PAD),
## Feuer, Fahrzeug unter BAIL_HEALTH der eigenen Panzerung. ctx.threat als bool (ältere Aufrufer) zählt wie 1.
func _heavy_threat(crew: Crew, ctx: Dictionary) -> bool:
	var threat: Variant = ctx.get("threat", 0.0)
	if threat is bool and bool(threat):
		return true
	if (threat is float or threat is int) and float(threat) >= BAIL_THREAT:
		return true
	if bool(ctx.get("burning", false)):
		return true
	if crew.node != null and is_instance_valid(crew.node) and crew.node.has_meta("fire"):
		return true
	if float(ctx.get("health", _health_of(crew))) < BAIL_HEALTH:
		return true
	return _threat_near(_pos_of(crew))


## > 0: aussteigen. Gewichte siehe Kopf (Wunsch 2).
func _dismount_score(crew: Crew, ctx: Dictionary) -> float:
	var pos := _pos_of(crew)
	var target = crew.last_target
	var at := crew.last_target_pos
	if not at.is_finite() or not pos.is_finite():
		return -1.0   # kein Ziel: drinbleiben
	var d := float(ctx.get("distance", _flat(pos, at)))
	var los: bool = bool(ctx["los"]) if ctx.has("los") else _los(crew, at)
	var in_house := bool(ctx.get("target_inside", false))
	if not ctx.has("target_inside") and target != null and is_instance_valid(target) and _interiors != null \
			and is_instance_valid(_interiors) and _interiors.has_method("building_of") and target is Node3D:
		in_house = _interiors.building_of(target) != null
	var on_foot := bool(ctx.get("target_on_foot", target == null or not is_instance_valid(target) \
		or target.get("in_vehicle") == null))
	var high := bool(ctx.get("target_high", at.y - pos.y > HIGH_TARGET))
	var cover := bool(ctx.get("cover", false))
	var airborne := bool(ctx.get("airborne", crew.kind == "flyer" and not _stopped(crew)))
	var reach := float(ctx.get("weapon_range", CLOSE_RANGE))
	var s := 0.0
	# Kein Fahrer mehr: auch EIN Beamter darf aussteigen (vorher erst ab 2 Mann – einer blieb am Steuer)
	if d <= reach * NEAR_SHARE:
		s += 0.9 if on_foot else 0.2      # dicht dran, zu Fuß: aussteigen und stellen
	elif d <= reach * MID_SHARE:
		s += 0.3 if on_foot else -0.2     # mittlere Distanz: Temperament und Deckung entscheiden
	elif d < FAR_RANGE:
		s -= 0.5          # am Rand der Reichweite: aus dem Fenster schießen
	else:
		s -= 1.0          # weit weg mit Sicht: drinbleiben
	if not los:
		s += 1.6          # außer Sicht: aussteigen und nachsetzen
	if in_house:
		s += 2.5          # im Haus: nur zu Fuß
	if not on_foot:
		s -= 0.8          # Ziel im Wagen: aus dem Wagen auf den Wagen
	if high:
		s += 0.5          # steil über dem Wagen: aus dem Seitenfenster kaum zu treffen
	if cover:
		s -= 0.5          # der Wagen steht als Deckung zwischen Besatzung und Ziel: drinbleiben
	if airborne:
		s -= 0.6          # erst landen kostet Zeit
	if ctx.has("target_is_agent") and not bool(ctx["target_is_agent"]):
		s -= NPC_STAY     # ein Punk/Schütze auf der Straße: aus dem Wagen (Deckung) stellen, nicht für jeden aussteigen
	s += TEMPER_WEIGHT * crew.temper
	s += HYST if crew.verdict == "dismount" else -HYST
	return s


func _los(crew: Crew, at: Vector3) -> bool:
	if crew.node == null or not is_instance_valid(crew.node) or not crew.node.is_inside_tree():
		return true
	var space := crew.node.get_world_3d().direct_space_state
	_ray.from = crew.node.global_position + Vector3.UP * float(EYE_HEIGHT.get(crew.kind, WINDOW_HEIGHT))
	_ray.to = at + Vector3.UP * 1.2
	_ray.collision_mask = Config.LAYER_BUILDINGS
	_ray.collide_with_areas = false
	return space.intersect_ray(_ray).is_empty()


func _threat_near(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	var now := Time.get_ticks_msec()
	for entry: Array in _threats:
		if now - int(entry[2]) <= THREAT_MS and _flat(pos, entry[0]) <= float(entry[1]) + THREAT_PAD:
			return true
	return false


func _fighters_out(crew: Crew) -> int:
	var n := 0
	for m: Member in crew.out:
		if m.mode == "fight" or m.mode == "bail":
			n += 1
	return n


# ==============================================================================
#  SIGNALE
# ==============================================================================

func _wire() -> void:
	if _traffic != null and is_instance_valid(_traffic):
		if _traffic.has_signal("car_destroying"):
			if not _traffic.is_connected("car_destroying", _on_car_destroying):
				_traffic.connect("car_destroying", _on_car_destroying)
		elif _traffic.has_signal("car_wrecked") and not _traffic.is_connected("car_wrecked", _on_car_wrecked):
			_traffic.connect("car_wrecked", _on_car_wrecked)   # älterer Verkehr: Rückfall (nach cars.erase)
		if _traffic.has_signal("car_damaged") and not _traffic.is_connected("car_damaged", _on_car_damaged):
			_traffic.connect("car_damaged", _on_car_damaged)
	if _combat != null and is_instance_valid(_combat):
		if _combat.has_signal("explosion_caused") and not _combat.is_connected("explosion_caused", _on_explosion):
			_combat.connect("explosion_caused", _on_explosion)
		if _combat.has_signal("anonymous_blast") and not _combat.is_connected("anonymous_blast", _on_explosion):
			_combat.connect("anonymous_blast", _on_explosion)
		if _combat.has_signal("grenade_thrown") and not _combat.is_connected("grenade_thrown", _on_grenade):
			_combat.connect("grenade_thrown", _on_grenade)
	if _drones != null and is_instance_valid(_drones) and _wired_drones != _drones:
		_wired_drones = _drones
		if _drones.has_signal("landed"):
			_drones.connect("landed", _on_drone_landed)
		if _drones.has_signal("landing_failed"):
			_drones.connect("landing_failed", _on_drone_landing_failed)
		if _drones.has_signal("lifted"):
			_drones.connect("lifted", _on_drone_lifted)
		var script: Script = _drones.get_script()
		if script != null:
			var states: Variant = script.get_script_constant_map().get("State")
			if states is Dictionary and (states as Dictionary).has("LANDED"):
				_landed_state = int(states["LANDED"])


func _on_car_destroying(car) -> void:
	if car == null or not ("type_name" in car):
		return
	var crew := _crew(car, true, true)
	if crew == null:
		return
	var node = car.get("node")
	var at: Vector3 = _pos_of(crew)
	if node is Node3D and is_instance_valid(node):
		at = (node as Node3D).global_position
	kill_inside(car, at, _culprit_of(crew))


## Rückfall ohne car_destroying: das Wrack ist schon aus traffic.cars – über den Knoten finden.
func _on_car_wrecked(node: Node3D) -> void:
	for crew: Crew in _crews.values():
		if crew.node == node:
			kill_inside(crew.vehicle, node.global_position if is_instance_valid(node) else _pos_of(crew), _culprit_of(crew))
			return


## Wagenschaden, während drin geschossen wird: Mit WINDOW_HIT_CHANCE je Schütze trifft es einen am Fenster.
func _on_car_damaged(car) -> void:
	var crew: Crew = _crews.get(car)
	if crew == null or crew.inside <= 0 or _clock - crew.decided_t > FIGHT_RECENT:
		return
	window_hit(car, _culprit_of(crew))


func _on_explosion(_shooter, pos: Vector3, radius: float) -> void:
	_note_threat(pos, radius)


func _on_grenade(pos: Vector3, radius: float, _fuse: float, _thrower) -> void:
	_note_threat(pos, radius)


func _note_threat(pos: Vector3, radius: float) -> void:
	_threats.append([pos, radius, Time.get_ticks_msec()])
	if _threats.size() > THREAT_KEEP:
		_threats.pop_front()


func _on_drone_landed(d) -> void:
	var crew: Crew = _crews.get(d) if d != null else null
	if crew == null or crew.job.is_empty():
		return
	var job := crew.job
	deploy(d, {}, job.get("goal", Vector3.INF), int(job.get("n", -1)), String(job.get("mode", "scene")), job.get("target"))


func _on_drone_landing_failed(d) -> void:
	var crew: Crew = _crews.get(d) if d != null else null
	if crew != null:
		crew.job = {}


## Abgehoben (von selbst nach DEPLOY_GRACE, Treffer, Schwarzes Loch, Abflug): Ein Auftrag, der am Boden nicht mehr ausgeladen
## wurde (OUT_MAX voll, außer Sicht), ist erledigt – er zählte sonst weiter in pending_for und ginge bei der nächsten Landung
## irgendwo los (Review 2026-10-21). Wer draußen ist, bleibt draußen und kommt wie gehabt zurück bzw. wird Waise.
func _on_drone_lifted(d) -> void:
	var crew: Crew = _crews.get(d) if d != null else null
	if crew != null:
		crew.job = {}
		crew.held = {}


# ==============================================================================
#  NACHBESETZEN UND MEISTGESUCHT
# ==============================================================================

## Leerer Bodenwagen: nach REFILL_SLEEP Schlaf und nur mit Nachschub der Polizeizentrale eine neue Besatzung.
func _refill_step() -> void:
	for crew: Crew in _crews.values():
		if crew.kind == "flyer" or crew.inside + crew.out.size() > 0:
			crew.empty_since = -1.0
			continue
		if not bool(crew.vehicle.get("asleep")):
			crew.empty_since = -1.0
			continue
		if crew.empty_since < 0.0:
			crew.empty_since = _clock
		elif _clock - crew.empty_since >= REFILL_SLEEP and _supplies():
			var span: Vector2i = CREW_SIZE.get(crew.kind, Vector2i(1, 4))
			var n := crew.rng.randi_range(span.x, span.y)
			crew.initial = n
			crew.inside = n
			crew.dead = 0
			crew.lost = 0
			crew.empty_done = false
			crew.empty_since = -1.0
			stats["refills"] = int(stats["refills"]) + 1


## MEISTGESUCHT (Plan §3): höchstens WANTED_VANS_MAX Bullis im Modus „fight“, alle WANTED_VAN_GAP einer mehr, nur mit
## Nachschub. Läuft nur, wenn police_response es nicht selbst tut (wanted_vans_enabled) – sonst führen zwei Stellen Bullis.
func _wanted_step() -> void:
	for crew: Crew in _crews.values():
		if crew.own == "wanted":
			_wanted_follow(crew)
	if not wanted_vans or _traffic == null or _notoriety == null or not is_instance_valid(_notoriety):
		return
	if _response != null and is_instance_valid(_response) and "wanted_vans_enabled" in _response \
			and bool(_response.get("wanted_vans_enabled")) and _response.process_mode != Node.PROCESS_MODE_DISABLED:
		return
	if not _notoriety.has_method("top_stage") or int(_notoriety.top_stage()) < 3:
		return
	if _clock - _wanted_at < WANTED_VAN_GAP or not _supplies():
		return
	var active := 0
	for crew: Crew in _crews.values():
		if crew.own == "wanted":
			active += 1
	if active >= WANTED_VANS_MAX:
		return
	var agent = _most_wanted()
	if agent == null:
		return
	_wanted_at = _clock - WANTED_VAN_GAP + 5.0   # misslingt es, nicht jede Sekunde neu suchen
	var dir := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	var tip: Vector3 = (agent as Node3D).global_position + dir.normalized() * _rng.randf() * WANTED_TIP
	var van = _free_van(tip)
	if van == null and _traffic.has_method("spawn_service"):
		van = _traffic.spawn_service("van")
		if van != null:
			register(van, "van")
	if van == null or not _send(van, tip):
		return
	var crew := _crew(van)
	if crew == null:
		return
	crew.own = "wanted"
	crew.own_t = _clock
	dispatch(van, tip, "fight", -1, agent)
	_wanted_at = _clock
	stats["wanted_vans"] = int(stats["wanted_vans"]) + 1


func _wanted_follow(crew: Crew) -> void:
	var age := _clock - crew.own_t
	var target = crew.job.get("target") if not crew.job.is_empty() else crew.last_target
	var gone: bool = target == null or not is_instance_valid(target) or (target.has_method("is_alive") and not target.is_alive())
	if not crew.job.is_empty() and (gone or age > WANTED_JOB_MAX * 0.5):
		crew.job = {}   # kommt nicht an bzw. Ziel tot: abbrechen
	if (crew.job.is_empty() and crew.out.is_empty() and age > 5.0) or age > WANTED_JOB_MAX:
		if not crew.out.is_empty():
			recall(crew.vehicle)
			if not ready_to_leave(crew.vehicle):
				return
		crew.own = ""
		crew.held = {}
		_leave(crew)


func _most_wanted():
	if _squad == null or not is_instance_valid(_squad):
		return null
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if is_instance_valid(agent) and agent.is_alive() and int(_notoriety.stage(agent)) >= 3:
			return agent
	return null


func _free_van(near: Vector3):
	var best = null
	var best_d := VAN_RANGE
	for car in _traffic.cars:
		if String(car.type_name) != "van" or car.driver != null or not is_instance_valid(car.node):
			continue
		if not bool(car.parked) and bool(car.routing):
			continue
		if "crew_stop" in car and bool(car.get("crew_stop")):
			continue   # schon in einem Auftrag (police_response, Mission)
		var d := _flat(car.node.global_position, near)
		if d >= best_d:
			continue
		var crew := _crew(car)
		if crew == null or crew.inside < 2 or not crew.out.is_empty() or not crew.job.is_empty() or crew.own != "":
			continue
		best = car
		best_d = d
	return best


func _send(car, goal: Vector3) -> bool:
	if bool(car.parked):
		_traffic.set_parked(car, false)
	if "crew_stop" in car:
		car.set("crew_stop", true)
	if not bool(_traffic.drive_to(car, goal, true)):
		if "crew_stop" in car:
			car.set("crew_stop", false)
		return false
	_traffic.wake_car(car, WAKE_TIME)
	_traffic.set_duty(car, WAKE_TIME)
	return true


func _leave(crew: Crew) -> void:
	if crew.kind == "flyer" or _traffic == null or not _alive_vehicle(crew.vehicle, crew.kind):
		return
	var car = crew.vehicle
	if car.driver != null:
		return
	if _traffic.has_method("leave_curb"):
		_traffic.leave_curb(car)
	else:
		if "crew_stop" in car:
			car.set("crew_stop", false)
		_traffic.clear_route(car)


func _supplies() -> bool:
	if _squads == null or not is_instance_valid(_squads) or not _squads.has_method("supplies"):
		return true
	return bool(_squads.supplies("police"))


# ==============================================================================
#  HILFEN
# ==============================================================================

## Besatzung des Fahrzeugs – angelegt beim ersten Zugriff (Streifenwagen, Bulli, Flugstreife), nie für zerstörte.
func _crew(vehicle, create := true, crashing := false) -> Crew:
	if vehicle == null or not (vehicle is Object) or not is_instance_valid(vehicle):
		return null
	var crew: Crew = _crews.get(vehicle)
	if crew != null or not create:
		return crew
	if _dead_ids.has((vehicle as Object).get_instance_id()):
		return null
	var kind := _kind_of(vehicle)
	if kind == "":
		return null
	if crashing:
		var node = vehicle.get("node")
		if node == null or not is_instance_valid(node):
			return null   # abstürzend (kill_inside): nur der Knoten muss noch stehen
		# Nie angemeldet bzw. doch vergessen: die bekannte Besatzung der Flugstreife (Drone.crew, Mission/Bau) statt neu würfeln
		var known: Variant = vehicle.get("crew") if kind == "flyer" else null
		if (known is int or known is float) and int(known) > 0:
			return _add_crew(vehicle, kind, int(known))
	elif not _alive_vehicle(vehicle, kind):
		return null
	return _add_crew(vehicle, kind, -1)


func _add_crew(vehicle, kind: String, count: int) -> Crew:
	var crew := Crew.new()
	crew.vehicle = vehicle
	crew.kind = kind
	var node = vehicle.get("node")
	if node != null and is_instance_valid(node) and node is Node3D:
		crew.node = node
	var key := String(crew.node.name) if crew.node != null else str((vehicle as Object).get_instance_id())
	crew.rng = LifeSeed.rng([SALT, kind, key])
	var span: Vector2i = CREW_SIZE.get(kind, Vector2i(1, 4))
	var rolled := crew.rng.randi_range(span.x, span.y)   # immer würfeln: das Temperament folgt in derselben Folge
	crew.temper = crew.rng.randf_range(-1.0, 1.0)
	var n := count if count >= 0 else rolled
	crew.initial = clampi(n, 0, int(SEATS.get(kind, 4)))
	crew.inside = crew.initial
	_crews[vehicle] = crew
	stats["registered"] = int(stats["registered"]) + 1
	return crew


## "car" (Streifenwagen), "van" (Bulli), "flyer" (Flugstreife) oder "". Typisierte Listen nur mit dem passenden Typ fragen.
func _kind_of(vehicle) -> String:
	if vehicle == null or not (vehicle is Object) or not is_instance_valid(vehicle):
		return ""
	if "type_name" in vehicle:
		match String(vehicle.get("type_name")):
			"police":
				return "car"
			"van":
				return "van"
		return ""
	if "flughoehe" in vehicle and "altitude" in vehicle:
		return "flyer"   # police_drones.Drone
	return ""


func _alive_vehicle(vehicle, kind: String) -> bool:
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	var node = vehicle.get("node")
	if node == null or not is_instance_valid(node) or not (node is Node3D) or not (node as Node).is_inside_tree():
		return false
	if kind == "flyer":
		if int(vehicle.get("state")) == STATE_CRASH:
			return false
		if _drones != null and is_instance_valid(_drones) and "drones" in _drones:
			return (_drones.get("drones") as Array).has(vehicle)
		return true
	if bool(vehicle.get("crashing")):
		return false
	if _traffic != null and is_instance_valid(_traffic):
		return (_traffic.cars as Array).has(vehicle)
	return true


## Stürzt das Fahrzeug gerade ab und steht noch in seiner Liste (Flugstreife State.CRASH bis zum Aufschlag, Flugwagen crashing
## bis destroy_car)? Dann kommt kill_inside noch – die Besatzung nicht vergessen.
func _crashing(crew: Crew) -> bool:
	var v = crew.vehicle
	if v == null or not is_instance_valid(v) or crew.node == null or not is_instance_valid(crew.node) \
			or not crew.node.is_inside_tree():
		return false
	if crew.kind == "flyer":
		if int(v.get("state")) != STATE_CRASH:
			return false
		if _drones != null and is_instance_valid(_drones) and "drones" in _drones:
			return (_drones.get("drones") as Array).has(v)
		return true
	if not bool(v.get("crashing")):
		return false
	if _traffic != null and is_instance_valid(_traffic):
		return (_traffic.cars as Array).has(v)
	return true


## Bodenwagen mit einem Agenten am Steuer (gestohlen).
func _stolen(crew: Crew) -> bool:
	return crew.kind != "flyer" and crew.vehicle != null and is_instance_valid(crew.vehicle) \
		and crew.vehicle.get("driver") != null


## Gestohlen: Auftrag weg; Wartende an der Tür bleiben im Wagen und sind verloren (wie beim Vergessen – säßen sie wieder drin,
## schössen sie aus dem Wagen des Agenten); wer draußen ist, wird Waise (gewöhnlicher Fußpolizist).
func _lose_to_thief(crew: Crew) -> void:
	crew.job = {}
	crew.held = {}
	for m: Member in crew.out.duplicate():
		if m.state == M.QUEUED:
			_queue.erase(m)
			crew.out.erase(m)
			crew.lost += 1
			m.state = -1
		else:
			_orphan(m)
	crew.recall_t = -1.0
	if "duty" in crew.vehicle:
		crew.vehicle.set("duty", 0.0)   # kein Einsatz mehr: das Blaulicht geht aus (traffic._update_lightbar)


## Flugstreife ohne Landeauftrag bei police_drones (weder unterwegs noch beim Landen/am Boden/beim Abheben).
func _no_landing(crew: Crew) -> bool:
	if _drones == null or not is_instance_valid(_drones) or not _drones.has_method("landing_job"):
		return false
	var job: Variant = _drones.call("landing_job", crew.vehicle)
	return not (job is Dictionary) or (job as Dictionary).is_empty()


## Steht das Fahrzeug so, dass man aus- und einsteigen kann? Bodenwagen: nicht gleitend, langsamer als 1 m/s. Flugstreife: gelandet
## (police_drones.State.LANDED – ohne diesen Zustand nie).
func _stopped(crew: Crew) -> bool:
	var v = crew.vehicle
	if crew.kind == "flyer":
		return _landed_state >= 0 and int(v.get("state")) == _landed_state
	if bool(v.get("gliding")) or bool(v.get("looping")):
		return false
	return absf(float(v.get("speed"))) < 1.0


func _boardable(crew: Crew) -> bool:
	if not _alive_vehicle(crew.vehicle, crew.kind) or not _stopped(crew):
		return false
	return crew.kind == "flyer" or crew.vehicle.get("driver") == null


func _arrived(crew: Crew, dt: float) -> bool:
	if crew.kind == "flyer":
		return _stopped(crew)
	var car = crew.vehicle
	if bool(car.get("gliding")):
		return false
	if bool(car.get("at_curb")) or bool(car.get("parked")):
		return true
	if bool(car.get("arrived")) and absf(float(car.get("speed"))) < 0.3:
		if "crew_stop" in car and bool(car.get("crew_stop")):
			crew.arrive_wait += dt
			return crew.arrive_wait >= CURB_WAIT   # erst aufs Einparken warten, dann eben auf der Spur
		return true
	# STAU VOR DEM TATORT: Hält der erste Wagen auf der Spur (Bordstein voll), stehen die nächsten dahinter und kämen nie an –
	# nah genug am Ziel steigen sie nach JAM_WAIT Stillstand hier aus und gehen den Rest (Polizei lässt den Wagen stehen).
	var goal: Vector3 = crew.job.get("goal", Vector3.INF)
	var gap := _flat(_pos_of(crew), goal) if goal.is_finite() else INF
	if absf(float(car.get("speed"))) < 0.3 and gap <= JAM_FAR:
		# Weiter weg (Feinschliff 2026-10-21, Messlauf: ein Streifenwagen stand 60 s lang 58 m vor dem Tatort im Stau, sein
		# Auftrag zählte die ganze Zeit als „unterwegs“ und der Tatort blieb unterbesetzt): nach JAM_WAIT_FAR auch dort raus
		crew.arrive_wait += dt
		return crew.arrive_wait >= (JAM_WAIT if gap <= JAM_NEAR else JAM_WAIT_FAR)
	crew.arrive_wait = 0.0
	return false


func _can_drive(crew: Crew) -> bool:
	var v = crew.vehicle
	if crew.kind == "flyer":
		return int(v.get("state")) != STATE_CRASH
	return not bool(v.get("crashing")) and float(v.get("disabled_time")) <= 0.0 and float(v.get("health")) > 0.0 \
		and v.get("driver") == null


## Anteil der EIGENEN vollen Panzerung (Meta "max_health" am Knoten, gesetzt vom Missions-Runner nach der Editor-Panzerung
## ARMOUR 10–1000 %) – sonst die Vorgabe (Review 2026-10-21: bei 30 % stieg jede Besatzung sofort „bail“ aus, bei 1000 % nie).
func _health_of(crew: Crew) -> float:
	var v = crew.vehicle
	var full: float = Config.POLICE_DRONE_HEALTH if crew.kind == "flyer" else _car_full
	if crew.node != null and is_instance_valid(crew.node) and crew.node.has_meta("max_health"):
		full = float(crew.node.get_meta("max_health"))
	return clampf(float(v.get("health")) / maxf(full, 1.0), 0.0, 1.0)


## Wer muss sitzen bleiben? Niemand mehr (Nutzer 2026-10-21: „auto brauchen keinen fahrer, also lenkung weg.“) – vorher blieb der
## Fahrer drin, solange zwei an Bord waren und der Wagen fahren konnte. Die Funktion bleibt als eine Stelle für diese Regel.
func _keep_inside(_crew: Crew, _mode: String) -> int:
	return 0


func _job_size(crew: Crew, job: Dictionary) -> int:
	var mode := String(job.get("mode", "scene"))
	var keep := _keep_inside(crew, mode)
	var n := int(job.get("n", -1))
	var free := crew.inside - keep
	return clampi(free if n < 0 else mini(n, free), 0, 99)


func _may_return(crew: Crew, m: Member) -> bool:
	if not _alive_vehicle(crew.vehicle, crew.kind):
		return false
	if m.mode == "bail":
		# Feinschliff 2026-10-21: nach BAIL_HOLD ohne neue Gefahr wieder einsteigen – fragte im ruhigen Gefecht niemand mehr
		# decide, blieb das Urteil „bail“ stehen und die Leute standen draußen, bis ein Rückruf kam (Körper kosten im Bild)
		return (crew.verdict != "bail" or _clock - crew.bail_t >= BAIL_HOLD) and not _heavy_threat(crew, {})
	return true


## Boden unter der Fahrzeugmitte (Bodenwagen: ground_y; Flugstreife: Gelände bzw. 0).
func _pos_of(crew: Crew) -> Vector3:
	if crew.node == null or not is_instance_valid(crew.node):
		return Vector3.INF
	var p: Vector3 = crew.node.global_position
	if crew.kind != "flyer" and crew.vehicle.get("ground_y") != null:
		return Vector3(p.x, float(crew.vehicle.get("ground_y")), p.z)
	return Vector3(p.x, Terrain.ground_at(p.x, p.z) if Terrain.active else 0.0, p.z)


## Bodenhöhe per Strahl nach unten (Boden + Gehweg, LAYER_GROUND); ohne Treffer fallback.
func _ground_y(p: Vector3, fallback: float) -> float:
	if _main == null or not is_instance_valid(_main) or not (_main is Node3D) or not (_main as Node3D).is_inside_tree():
		return fallback
	var space := (_main as Node3D).get_world_3d().direct_space_state
	_ray.from = Vector3(p.x, maxf(p.y, fallback) + 2.0, p.z)
	_ray.to = Vector3(p.x, minf(p.y, fallback) - 3.0, p.z)
	_ray.collision_mask = Config.LAYER_GROUND
	_ray.collide_with_areas = false
	var hit := space.intersect_ray(_ray)
	return float((hit["position"] as Vector3).y) if not hit.is_empty() else fallback


func _wake_zone(pos: Vector3, margin: float, agent_range: float) -> bool:
	if not pos.is_finite():
		return false
	if _activity == null or not is_instance_valid(_activity):
		return true
	if _activity.has_method("in_view_i") and bool(_activity.in_view_i(pos, margin)):
		return true
	# Multiplayer Stufe 0 (2026-11-17): in_view_i ist „in irgendeiner Sicht“ (activity_manager); Agenten aller Trupps
	if _squad != null and is_instance_valid(_squad):
		for agent in Squads.all_agents():
			if is_instance_valid(agent) and agent.is_alive() and _flat(agent.global_position, pos) <= agent_range:
				return true
	return false


func _on_duty(p) -> bool:
	return _response != null and is_instance_valid(_response) and _response.has_method("on_duty") and bool(_response.on_duty(p))


func _target_ok(t) -> bool:
	if t == null or not is_instance_valid(t) or not (t is Node3D):
		return false
	if t.has_method("is_alive"):
		return bool(t.is_alive())
	return not bool(t.get("is_dead"))


static func _valid(o) -> bool:
	return o != null and o is Object and is_instance_valid(o)


static func _presence(target) -> Vector3:
	if target.has_method("presence_point"):
		return target.presence_point()
	return (target as Node3D).global_position


func _break_unregister(p) -> void:
	if _break_roles != null and _script_has(_break_roles, "unregister"):
		_break_roles.call("unregister", p)


## Ein Token des gemeinsamen Wegsuch-Eimers (Walker.path_token: 5/s, ≤ 1 je Physikbild). Ohne ihn: höchstens einer je Physikbild.
func _take_token() -> bool:
	var frame := Engine.get_physics_frames()
	var ok := false
	if _token_fn:
		ok = bool(_walker_script.call("path_token"))
		if not ok and _claim_fn and _clock - _own_query_t >= OWN_QUERY_GAP:
			ok = bool(_walker_script.call("claim_nav_query"))   # Eimer leer: eigene Abfrage, das Physikbild gehört dann uns
			if ok:
				_own_query_t = _clock
				stats["own_queries"] = int(stats["own_queries"]) + 1
	else:
		ok = frame != _token_frame
	if ok:
		if frame == _token_frame:
			stats["token_double"] = int(stats["token_double"]) + 1
		_token_frame = frame
		stats["tokens"] = int(stats["tokens"]) + 1
	return ok


## Tür-Geräusch (nur im Bild, nicht dauernd) und das Luftkissen gibt nach (Bodenwagen, wie vehicle_control).
func _door_fx(crew: Crew, at: Vector3, side: float, exiting: bool) -> void:
	if crew.kind != "flyer" and _traffic != null and is_instance_valid(_traffic) and _traffic.has_method("hover_kick"):
		if exiting:
			_traffic.hover_kick(crew.vehicle, EXIT_HEAVE, 0.0, side * EXIT_ROLL)
		else:
			_traffic.hover_kick(crew.vehicle, -BOARD_HEAVE, 0.0, -side * BOARD_ROLL)
	var now := Time.get_ticks_msec()
	if now - _sfx_ms < SFX_GAP_MS or _sfx == null or not is_instance_valid(_sfx) or not _sfx.has_method("play_at"):
		return
	# Multiplayer Stufe 0 (2026-11-17): Schmuck – nur das LOKALE Bild (in_view_i heißt jetzt „irgendeine Sicht“)
	if _activity != null and is_instance_valid(_activity) and _activity.has_method("in_local_view_i"):
		if not bool(_activity.in_local_view_i(at, 0.0)):
			return
	elif _activity != null and is_instance_valid(_activity) and _activity.has_method("in_view_i") \
			and not bool(_activity.in_view_i(at, 0.0)):
		return
	_sfx_ms = now
	_sfx.play_at(Config.SFX_DOOR, at)


func _field(field: String):
	if _main == null or not is_instance_valid(_main):
		return null
	var v: Variant = _main.get(field)
	if v == null or not (v is Object) or not is_instance_valid(v):
		return null
	return v


static func _script_has(script: Script, method: String) -> bool:
	if script == null:
		return false
	for m: Dictionary in script.get_script_method_list():
		if String(m.get("name", "")) == method:
			return true
	return false


static func _ring(i: int) -> Vector3:
	var a := GOLDEN * float(i)
	return Vector3(cos(a), 0.0, sin(a)) * (1.0 + 0.35 * float(i))


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 0.0001 else fallback


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
