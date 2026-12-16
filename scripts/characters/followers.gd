extends Node
## followers.gd – Die Bekehrten (Persuadertron) als GEFOLGE: Aufstellung, Tempo, Waffen aufheben.
##
## WARUM EIN MANAGER UND NICHT JEDER FÜR SICH: Bisher lief jeder Überzeugte alle 0,5 s an "seinen" Agenten heran
## (pedestrian._follow) – ein Klumpen dicht an ihm. Hier steht das Gefolge in Reihen hinter ihm, und die teure
## Arbeit (jeder Laufbefehl ist eine Wegsuche von gemessen ~0,7 ms auf der Stadtkarte) wird über die Bilder
## verteilt: höchstens ORDERS_PER_FRAME je Bild und ORDER_RATE je Sekunde für ALLE zusammen. Kein
## navigation.closest_point je Gefolgsmann und Takt – ein Laufziel neben dem Netz ist kein Problem, der Wegsucher
## rastet selbst ein.
##
## JEDER FOLGT SEINEM AGENTEN (Wunsch des Spielers): nur dem, der ihn bekehrt hat (persuaded_by) – nicht dem Trupp.
## Schickt der Spieler Agent 2 allein los, geht dessen Gefolge mit ihm, das von Agent 1 bleibt bei Agent 1. Erst wenn
## der eigene Agent stirbt, übernimmt der nächste lebende (pedestrian._reassign) – sonst stünde das Gefolge herrenlos
## da. (Bis 2026-09-25 folgte alles der Mitte des Trupps; der Spieler wollte es so nicht.)
##
## AUFSTELLUNG: Je Agent ein Anker (Anchor): wo er steht, die geglättete Laufrichtung (im Stand bleibt die letzte)
## und sein Tempo. Die Plätze liegen in Dreierreihen DAHINTER (FIRST_ROW, SLOT_SPACING), jeder Gefolgsmann hat seinen
## festen Platz im Gefolge seines Agenten (Reihenfolge der Bekehrung; wer fällt, dessen Hintermann rückt auf). Neu
## bestellt wird nur, wenn der Platz mehr als REORDER_DISTANCE weitergewandert ist oder der Gefolgsmann weit weg ohne
## Weg dasteht. Ein Platz in einer Hauswand wird mit einem Strahl vom Agenten aus davor gezogen – sonst läge der
## nächste Netzpunkt womöglich IM Haus (Gefolgsleute dürfen in Innenräume) und er ginge hinein.
##
## IN DER SPUR (seit 2026-09-30): Solange sein Agent LÄUFT, gilt statt des Rasters die mitgeschriebene Bahn seines
## Agenten – Zweierreihen dahinter, das Tempo nach dem Abstand geregelt. Läuft der Trupp als Marschkolonne (squad.gd),
## reiht sich das Gefolge aller Agenten der Kolonne hinter dem letzten Agenten ein (siehe TRAIL_STEP).
##
## TEMPO: FOLLOW_SPEED (pedestrian.gd) normal, CATCH_UP_SPEED wenn er zurückliegt, SETTLE_SPEED auf den letzten
## Metern, wenn sein Agent steht. Jeden Takt neu gesetzt, denn npc_combat und police_response setzen speed_factor
## zurück – außer im Gefecht und während der Bekehrung, da gehört das Tempo anderen.
##
## FAHRZEUG: Sitzt sein Agent im Wagen, bleibt das Gefolge stehen, wo es ist, und läuft wieder los, sobald er
## aussteigt. Agent auf einer anderen Etage (> FLOOR_TOLERANCE): dorthin, wo er ist – die Fahrt im Aufzug
## übernimmt elevator_control.gd über die Gruppe "followers" (nur das Gefolge der Mitfahrer).
##
## WAFFEN: Wer keine Waffe trägt, mit der er kämpfen kann (FIGHT_KINDS), schaut etwa einmal je Sekunde nach einer
## losen Waffe in der Nähe (weapon_drops.nearest_loose), reserviert sie, läuft hin, bückt sich und nimmt sie
## (take_for_follower). Wer schon eine hat, tauscht nur gegen eine DEUTLICH bessere in der Nähe (WEAPON_RANK) und
## nur, wenn gerade niemand kämpft. Waffenlager der Zentralen sind tabu, und ein Aufheb-Klick des Spielers geht vor.
## Gekämpft wird in npc_combat.gd (Gegnerwahl, Leine am Agenten, keine Flächenwaffe auf die eigenen Leute).
##
## KOSTEN: _process läuft nur mit Gefolge. Je Bild eine Schleife über höchstens MAX_FOLLOWERS Einträge; die
## Überlegung je Gefolgsmann alle TICK Sekunden, gestaffelt. Gefolgsleute schlafen nie (activity_manager) und kosten
## als wache Figur je ~0,26 ms – daher der Deckel MAX_FOLLOWERS, den combat.persuade_check über is_full_for() prüft (EIN
## REGELWERK (E-R) (2026-11-23): Weltdeckel, bei mehreren Seiten dazu der Anteil je Seite).

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const WeaponDrops = preload("res://scripts/combat/weapon_drops.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Marschkolonne des Trupps (squad.gd): Ihre Bahn ist die Spur, in der das Gefolge hinter der Kolonne läuft
const MarchColumn = preload("res://scripts/characters/march_column.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – Plätze im Raster meiden die Agenten ALLER Trupps (Squads.all_agents),
## und die Marschkolonne ist die des Trupps SEINES Agenten (bei mehreren Trupps je Trupp eine Schlange). Mit einem Trupp wie bisher.
const Squads = preload("res://scripts/net/squads.gd")
## EIN REGELWERK (E-R) (2026-11-23): Regeln des ganzen Spiels – der Weltdeckel des Gefolges steht in game_rules.gd (CAPS)
const GameRules = preload("res://scripts/data/game_rules.gd")

## EIN REGELWERK (E-R) (2026-11-23), C1: Weltdeckel (10); je Seite der Anteil GameRules.side_cap (is_full_for, Banner)
const MAX_FOLLOWERS := GameRules.FOLLOWERS_WORLD
## Waffenarten (WeaponStats "kind"), mit denen ein Gefolgsmann kämpfen darf. Alles andere läuft in NPC-Händen über
## denselben combat._update_firing wie beim Agenten und richtet Unheil an: ein Persuadertron bekehrte Leute für
## einen PASSANTEN, der Disrupter befreite das eigene Gefolge, Medikit/Tarnung/Minen/Gas sind für Agenten gebaut.
const FIGHT_KINDS := ["bullet", "laser", "lance", "mace", "flame", "rocket", "graviton"]
const GROUP := "followers"
## Leichte Waffen: Nur DIE nehmen bekehrte Zivilisten und Forscher auf (Config.CIVIL_ROLES – Zivilisten,
## Wissenschaftler im Kittel, Hostessen). Alles andere ist ihnen zu schwer (Wunsch des Spielers). Bekehrte Punks,
## Polizisten, Soldaten, Zeloten und fremde Agenten tragen, was sie finden.
const LIGHT_WEAPONS := ["uzi", "minigun"]
## Grobe Güte der Waffen für den Tausch (gleiches oder schlechteres wird nie getauscht, siehe UPGRADE_MARGIN).
const WEAPON_RANK := {
	"uzi": 1, "flamer": 2, "electron_mace": 2, "minigun": 3, "long_range_rifle": 3,
	"pulse_laser": 4, "plasma_lance": 4, "launcher": 5, "graviton_gun": 5,
}

const TICK := 0.3                 # so oft überlegt jeder Gefolgsmann (gestaffelt)
const ANCHOR_TICK := 0.15         # so oft werden die Anker (Standort je Agent) neu bestimmt
## Laufbefehle sind Wegsuchen: höchstens einer je Bild und ORDER_RATE je Sekunde für alle, mit etwas Vorrat
## (ORDER_BURST). Wer keinen bekommt, fragt im nächsten Bild noch einmal.
const ORDERS_PER_FRAME := 1
const ORDER_RATE := 12.0
const ORDER_BURST := 3.0
const SLOTS_PER_ROW := 3
const SLOT_SPACING := 1.3         # Abstand der Plätze, quer und nach hinten
## Erste Reihe hinter dem eigenen Agenten. Der Trupp steht im 2x2-Raster (squad.gd, 1,24 m Abstand, Ausweichradius
## 0,5): Steht sein Agent vorn, steht ein Kamerad 1,24 m hinter ihm – 2,6 m lassen dem noch Luft, und das Gefolge
## schiebt die Agenten nicht herum.
const FIRST_ROW := 2.6
## Plätze verschiedener Agenten (und die Agenten selbst) mindestens so weit auseinander – zwei Gefolgsleute brauchen
## 2 x 0,45 m Ausweichradius (crowd_spawner). Näher: nächster Platz im eigenen Raster, höchstens SLOT_SKIPS Mal.
const SLOT_CLEARANCE := 1.0
const SLOT_SKIPS := 6
const WALL_MARGIN := 0.6          # so weit vor einer Hauswand endet ein verschobener Platz
const REORDER_DISTANCE := 1.2     # neuer Laufbefehl erst, wenn der Platz so weit gewandert ist
const ARRIVE := 0.9               # so nah am Platz gilt er als angekommen
const FAR_FROM_SLOT := 3.0        # weiter weg und ohne Weg: neu bestellen ...
const STUCK_REORDER := 1.0        # ... frühestens nach so vielen Sekunden
const STUCK_SNAP_AFTER := 3       # nach so vielen vergeblichen Versuchen einmal auf das Netz einrasten
## Festgesteckt im Gedränge oder auf einer Netz-Insel (Pflanzkübel): Das regelt walker.gd für ALLE Figuren
## (_watch_jam: Umweg, notfalls Sprung an den erreichbaren Punkt) – hier nichts Eigenes mehr.
const FLOOR_TOLERANCE := 2.5      # Anker auf einer anderen Etage (wie follow_orders.gd)
const CATCH_UP_DISTANCE := 8.0    # so weit zurück: aufholen
const CATCH_UP_SPEED := 2.9       # 2,2 m/s x 2,9 = 6,4 m/s, knapp über den Agenten (6,0); Deckel ist speed x 3
const SETTLE_SPEED := 1.2         # die letzten Meter zum Platz, wenn sein Agent steht: gehen, nicht sprinten
const SETTLE_DISTANCE := 2.5
const MOVING_SPEED := 1.0         # ab dieser Ankergeschwindigkeit (m/s) ist sein Agent unterwegs
const TRAIL_CATCH_UP := 3.0       # unterwegs schon ab so viel Rückstand aufholen, sonst hängt er dauerhaft hinten
const LEAD_TIME := 0.35           # unterwegs zielt er so viele Sekunden vor seinen Platz (siehe _follow_slot)
const LEAD_MAX_SPEED := 7.0       # Deckel fürs Vorhalten (ein Sprung des Ankers ist kein Tempo)
const HEADING_MIN_SPEED := 0.8    # darunter bleibt die alte Laufrichtung (Stehen, Zappeln im Gedränge)
const HEADING_SMOOTH := 0.5       # Anteil der neuen Richtung je Ankertakt
const ANCHOR_JUMP := 5.0          # springt der Anker weiter (Agent aufgestanden, ausgestiegen), ist das keine Laufrichtung
## IN DER SPUR (Nutzerwunsch 2026-09-30: „Checke dass jeder Squad zusammen läuft“): Läuft sein Agent, steuert ein
## Gefolgsmann keinen Rasterplatz mehr an, sondern einen Punkt auf der mitgeschriebenen BAHN seines Agenten (Anchor.trail) –
## Zweierreihen dahinter, mit dem Tempo seines Agenten plus Aufholen (TRAIL_GAIN). Läuft der Trupp als Marschkolonne
## (squad.gd, march_column.gd), reiht sich das Gefolge ALLER Agenten dieser Kolonne hinter dem letzten Agenten auf der Bahn
## des Führenden ein – die Rasterplätze hinter einem vorderen Agenten lägen mitten in der Kolonne der anderen. Gemessen
## vorher (dead_end.json, Kolonne aus 4 Agenten, 2 x 3 Bekehrte, 95 m): Das Raster hielt das Gefolge auf dem Weg
## (höchstens 2,3 m neben der Bahn seines Agenten), aber als drei Mann breiten Pulk neben und hinter der Kolonne
## (Median 1,3 m seitlich der Bahn, 95 % unter 1,5 m). Nachher in der Spur: Median 0,7 m (= die halbe Zweierreihe),
## 95 % unter 1,0 m; ein Agent allein mit drei Bekehrten: Median 0,7 m, höchstens 1,5 m, 2,7 m hinter ihm.
## Steht sein Agent, gilt wieder das Raster.
const TRAIL_STEP := 0.4           # alle so viele Meter seines Agenten ein Bahnpunkt (wie march_column.TRAIL_STEP)
const TRAIL_MAX := 400            # mehr Punkte (160 m) behält eine Bahn nicht ...
const TRAIL_KEEP := 200           # ... dann bleibt die jüngere Hälfte
const TRAIL_FIRST := 1.6          # erste Zweierreihe so weit hinter dem letzten Agenten (Ausweichradien 0,5 + 0,45 und Luft)
const TRAIL_ROW := 1.3            # Abstand der Zweierreihen
const TRAIL_SIDE := 0.65          # halber Abstand in der Reihe (Mitten 1,3 m auseinander, wie SLOT_SPACING)
const TRAIL_GAIN := 1.0           # m/s mehr je Meter Rückstand auf seinen Punkt (davor: weniger, bis zum Stehen)
const TRAIL_LOST := 3.0           # weiter neben der Bahn (nach Gefecht, Aufheben): nicht in der Spur, direkt zu seinem Punkt
const TRAIL_BACK := 16.0          # so weit hinter seinem Punkt sucht er sich noch auf der Bahn
## Laufziel voraus: so viel mal die Strecke, die sein Agent bis zum nächsten Laufbefehl zurücklegt (Befehle sind knapp,
## ORDER_RATE für alle zusammen) – der Abstand kommt aus dem Tempo, das Ziel gibt nur den Weg vor. Mit 1,5 (4,5 m bei
## sechs Gefolgsleuten) hing die hintere Reihe im Messlauf 1–3 m hinter ihrem Punkt – vermutlich Stop-and-go: Zwischen
## zwei Befehlen vergehen bei sechs Gefolgsleuten 0,5–0,7 s, und wer sein Ziel vorher erreicht, bleibt stehen.
const TRAIL_LEAD := 2.5
const TRAIL_LEAD_MIN := 3.0
const TRAIL_LEAD_MAX := 8.0
const TRAIL_REORDER := 1.0        # neuer Laufbefehl erst, wenn das Ziel so weit gewandert ist (oder der Weg zu Ende)
const TRAIL_HOLD := 8.0           # sein Punkt liegt noch vor dem Anfang der Bahn: so nah am Anfang wartet er dort
const PICKUP_RADIUS := 14.0       # Unbewaffnete suchen so weit um sich ...
const PICKUP_ANCHOR_RADIUS := 18.0  # ... aber nur, was auch so nah an seinem Agenten liegt
const PICKUP_ANCHOR_SLACK := 6.0  # läuft der Agent weiter weg, wird abgebrochen
const SAME_FLOOR_BAND := 1.5      # Höhenband: nur die eigene Etage
const LOOK_INTERVAL := 1.0        # so oft schaut ein Unbewaffneter nach einer Waffe
const LOOK_DELAY := 0.6           # nach der Bekehrung erst einmal ankommen
const LOOK_RETRY := 2.0           # nach einem Abbruch so lange nicht wieder suchen
const UPGRADE_RADIUS := 8.0       # Bewaffnete tauschen nur, was fast vor ihren Füßen liegt ...
const UPGRADE_INTERVAL := 2.5     # ... schauen seltener ...
const UPGRADE_MARGIN := 2         # ... und nur gegen deutlich Besseres (Rang +2)
const PICKUP_TIMEOUT := 12.0      # kommt er so lange nicht hin, gibt er auf
const PICKUP_REPATH := 0.6        # Laufziel zur Waffe nachführen (Physik-Waffen rutschen und fliegen)
const TAKE_TIME := 1.25           # Hocke (walker.PLACE_TIME 1,2) – so lange steht er still
## ZURÜCKGEBLIEBEN auf einer Etage (Aufzug verpasst – im Gefecht, beim Aufheben, am Boden gelegen – oder das Dach,
## von dem sein Agent weggeflogen ist): Den Aufzug bedient sonst nur elevator_control, und nur für die, die beim
## Klick in der Nähe stehen. Nach STRAY_GRACE fährt er deshalb selbst zu seinem Agenten (dessen Etage im selben Haus, sonst
## ins Erdgeschoss); klappt das bis STRAY_GIVE_UP nicht, der Notausgang vor die Tür (interiors.put_outside, wie
## faction_squads._recover_strays). Ohne das stand er für immer oben an der Fassade, hielt das Haus aufgeschnitten
## (er ist angemeldet, watch_extra) und belegte einen Platz im Gefolge.
const STRAY_GRACE := 2.0          # so lange darf sein Agent kurz woanders sein (gleich zurück im Aufzug)
const STRAY_GIVE_UP := 20.0
const STRAY_RIDE_REACH := Config.COMPANION_REACH   # so nah an der Kabine steigt er ein (wie Mitfahrer)
const STRAY_GAP := 1.0            # länger nicht hier gewesen (Gefecht, lag am Boden, Agent im Wagen): neu zählen
const BANNER_COLOR := Color(0.55, 0.85, 1.0)
## Merkmal des OP-Teams im Cyber Lab (surgery_crew.CREW_META): solange es steht, führt surgery_crew.gd den Gefolgsmann
const CREW_META := "surgery_crew"


## Ein Gefolgsmann und was der Manager über ihn weiß.
class Member:
	var person                        # pedestrian.gd
	var think_at := 0.0               # nächste Überlegung (Spielzeit _time)
	var last_order := Vector3.INF     # zuletzt bestellter Platz (INF = neu einordnen)
	var ordered_at := -100.0
	var stuck_orders := 0             # vergebliche Befehle in Folge (weit weg, Weg zu Ende)
	var fighting := false             # war beim letzten Blick im Gefecht
	var waiting := false              # sein Agent sitzt im Wagen: steht und wartet
	var drop = null                   # WeaponDrops.Drop, zu der er unterwegs ist (reserviert)
	var pickup_since := 0.0
	var repath_at := 0.0
	var taking_until := 0.0           # bückt sich gerade (take_for_follower läuft)
	var held := false                 # hold_still stammt von uns (Bücken)
	var look_at := 0.0                # nächste Waffensuche
	var stray_since := -1.0           # seit wann er auf einer anderen Etage als sein Agent festsitzt (-1 = nicht)
	var stray_seen := -100.0          # letzter Takt, in dem _recover_stray für ihn lief
	var to_lift := false              # Laufbefehl zur Kabine ist unterwegs
	var slot := Vector3.INF           # sein Platz, vergeben in _assign_slots (INF = keiner)
	var slot_leader = null            # für diesen Agenten wurde der Platz vergeben
	var trail_rank := 0               # Platz in der Spur (Zweierreihen: 0 und 1 = erste Reihe), vergeben in _assign_trail
	var trail_count := 1              # so viele in derselben Schlange (letzte Reihe allein: auf der Bahn)
	var trail_column := false         # reiht sich hinter der Marschkolonne des Trupps ein (sonst hinter seinem Agenten)
	var proj := Vector2(0.0, INF)     # wo er auf der Bahn steht: (Bahnlänge, Abstand) – einmal je Takt (_follow_trail)
	var proj_at := -100.0
	var proj_column := false          # ... gemessen auf der Bahn der Kolonne (sonst auf der seines Agenten)


## Anker EINES Agenten: wo er steht, wohin er läuft, wie schnell. valid = false: Er sitzt im Wagen, ist tot oder
## weg – sein Gefolge wartet.
class Anchor:
	var pos := Vector3.ZERO
	var heading := Vector3.ZERO       # Laufrichtung (waagerecht, normiert; ZERO = noch keine)
	var speed := 0.0                  # m/s, geglättet
	var valid := false
	var trail := PackedVector3Array() # Bahn des Agenten, ein Punkt je TRAIL_STEP (_record_trails) – für die Spur
	var lens := PackedFloat32Array()  # Bahnlänge bis zu jedem Punkt (nach dem Kürzen nicht mehr ab 0)


var _squad
var _combat
var _npc_combat
var _drops
var _interiors
var _navigation
var _crowd
var _banner
var _members: Array[Member] = []
var _time := 0.0
var _tokens := ORDER_BURST
var _frame_orders := 0
var _rotor := 0
var _anchors := {}                # Agent -> Anchor, für jeden Agenten mit Gefolge
var _anchor_timer := 0.0
## EIN REGELWERK (E-R) (2026-11-23): CombatRules (setzt es selbst, in JEDEM Spiel beim Rechner der Regeln; beim Mitspieler null) –
## nur für den Zugang M5 in _find_weapon (_mode_accept). Deckel je Seite (is_full_for) und Banner rechnen ohne combat_rules.
var combat_rules = null


func _init() -> void:
	name = "Followers"


## ctx: "squad", "combat", "npc_combat", "weapon_drops", "interiors", "navigation", "crowd", "banner" – jeder
## Wert darf null sein (dann fehlt eben das, wofür er gebraucht wird). Hängt sich selbst an combat.persuaded.
func setup(ctx: Dictionary) -> void:
	_squad = ctx.get("squad")
	_combat = ctx.get("combat")
	_npc_combat = ctx.get("npc_combat")
	_drops = ctx.get("weapon_drops")
	_interiors = ctx.get("interiors")
	_navigation = ctx.get("navigation")
	_crowd = ctx.get("crowd")
	_banner = ctx.get("banner")
	if _combat != null and _combat.has_signal("persuaded") and not _combat.persuaded.is_connected(_on_persuaded):
		_combat.persuaded.connect(_on_persuaded)
	# npc_combat braucht die Liste (Schutz der eigenen Leute vor Flächenwaffen, gemeinsame Vergeltung),
	# weapon_drops braucht npc_combat (Kampfwerte nach dem Aufheben neu lesen). Beide Dateien gehören zum Gefolge.
	if _npc_combat != null and "followers" in _npc_combat:
		_npc_combat.followers = self
	if _drops != null and "npc_combat" in _drops:
		_drops.npc_combat = _npc_combat


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Lebende Gefolgsleute.
func count() -> int:
	var n := 0
	for m in _members:
		if not _gone(m):
			n += 1
	return n


## Gefolge voll? (combat.persuade_check fragt das vor jeder Bekehrung.)
func is_full() -> bool:
	return count() >= MAX_FOLLOWERS


## Lebende Gefolgsleute (pedestrian-Knoten), als neue Liste.
func list() -> Array:
	var result: Array = []
	for m in _members:
		if not _gone(m):
			result.append(m.person)
	return result


## Kann ein Gefolgsmann mit dieser Waffe kämpfen? (FIGHT_KINDS; unbekannte IDs nicht – WeaponStats.of fiele
## dort auf die Uzi zurück, und ein Gefolgsmann mit einem Phantasie-Eintrag schösse mit Uzi-Werten.)
static func can_fight_with(weapon_id: String) -> bool:
	if weapon_id == "" or not WeaponStats.STATS.has(weapon_id):
		return false
	var kind: String = WeaponStats.STATS[weapon_id]["kind"]
	return kind in FIGHT_KINDS


## Kann DIESE Person die Waffe tragen? Zivilisten und Forscher nur die leichten (LIGHT_WEAPONS).
static func can_carry(person, weapon_id: String) -> bool:
	if person.role in Config.CIVIL_ROLES:
		return weapon_id in LIGHT_WEAPONS
	return true


static func rank_of(weapon_id: String) -> int:
	return int(WEAPON_RANK.get(weapon_id, 1))


# ==============================================================================
#  AUFNEHMEN UND ENTLASSEN
# ==============================================================================

func _on_persuaded(_agent, target) -> void:
	adopt(target)


## Ins Gefolge aufnehmen: Liste, Gruppe "followers", Innenräume (Türen, Etagenkarten wie bei den Fahndern), wach
## halten, und pedestrian._follow schweigt ab jetzt (follow_managed). Der Deckel ist Sache von combat (is_full) –
## wer trotzdem hier ankommt, wird aufgenommen, statt als Waise herumzustehen.
func adopt(person) -> void:
	if person == null or not is_instance_valid(person) or person.is_dead or person.get("persuaded_by") == null:
		return
	for m in _members:
		if m.person == person:
			return
	var m := Member.new()
	m.person = person
	m.think_at = _time + randf() * TICK
	m.look_at = _time + float(person.convert_time) + LOOK_DELAY + randf()
	person.follow_managed = true
	if not person.is_in_group(GROUP):
		person.add_to_group(GROUP)
	person.wake(5.0)
	if _interiors != null and _interiors.has_method("watch_extra"):
		# Türen, Etagenkarten, Aufzug – wie bei den Fahndern. Wer schon angemeldet war (Bewohner, Sturmtrupp,
		# Wache), bleibt es: watch_extra meldet niemanden doppelt an, und die alten Besitzer (floor_crowd,
		# police_response, faction_squads) geben einen Bekehrten ab, ohne ihn abzumelden.
		_interiors.watch_extra(person)
	_members.append(m)
	_update_anchors(0.0)   # legt den Anker an; "hinten" ist dort, wo der Bekehrte steht (siehe _update_anchors)
	if _banner != null:
		# Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten, dem der Bekehrte folgt (post_for über persuaded_by)
		_banner.post_for(person, "PERSUADED – FOLLOWERS %d/%d" % _banner_counts(person), BANNER_COLOR)   # EIN REGELWERK (E-R) (2026-11-23): eigene Seite/Anteil (allein n/10)


## Freigegeben (Disrupter, alle Agenten tot), gestorben oder verschwunden: Reservierung zurück, Haltung frei,
## Gruppe und Innenraum-Anmeldung weg. pedestrian.persuade(null) und take_hit räumen ihren Teil selbst auf.
func _release(m: Member) -> void:
	if m.drop != null and _drops != null:
		_drops.unclaim(m.drop, m.person)
	m.drop = null
	var p = m.person
	if p == null or not is_instance_valid(p):
		return
	if m.held:
		m.held = false
		p.hold_still = false
	p.follow_managed = false
	if p.is_in_group(GROUP):
		p.remove_from_group(GROUP)
	if not p.is_dead and p.is_inside_tree():
		# Wieder ein gewöhnlicher Passant: Waffe weg und den Kämpfer-Eintrag neu anlegen lassen – sonst behielte er
		# die schlechteren Werte eines Bekehrten (npc_combat.FOLLOWER_SPREAD).
		if not p.in_combat:
			p.set_weapon_drawn(false)
		if _npc_combat != null and _npc_combat.has_method("rearm"):
			_npc_combat.rearm(p)
	# Abmelden: Die Anmeldung gehört ab der Bekehrung dem Gefolge (siehe adopt), und niemand sonst nimmt sie
	# zurück. Ein Freigegebener ist ein gewöhnlicher Passant. TOTE bleiben angemeldet: building_interiors merkt
	# sich ihre Etage und versteckt die Leiche, solange eine andere Etage gezeigt wird (eine Leiche öffnet dort
	# kein Haus, der Takt überspringt Tote). Abgemeldet läge ein im 7. Stock Gefallener sichtbar über dem
	# aufgeschnittenen 5. Stock. Wird die Leiche später freigegeben, räumt building_interiors selbst ab.
	if _interiors != null and _interiors.has_method("unwatch") and not p.is_dead:
		# DRINNEN FREIGEGEBEN (Disrupter im Haus): erst vor die Tür, dann abmelden. Abgemeldet allein bliebe er auf
		# der Etagenkarte stehen – mit den Ebenen eines Straßenpassanten (persuade(null)) findet er dort keinen
		# Weg, niemand bringt ihn herunter (floor_crowd hat ihn bei der Bekehrung abgegeben), und building_interiors
		# versteckte ihn nicht mehr: Er schwebte sichtbar über dem aufgeschnittenen tieferen Stockwerk. Dieselbe
		# Warnung steht bei police_response._release_raider; der Notausgang ist der von faction_squads.
		# Auch im Erdgeschoss: Dessen Etagenkarte trägt nur NAV_LAYER_INTERIOR. Wer gerade Aufzug fährt, bleibt
		# unberührt – put_outside mitten in der Fahrt stellte ihn hin, während die Fahrt weiterliefe (und aus der
		# Welt genommen trifft ihn der Disrupter ohnehin nicht).
		if _interiors.has_method("put_outside") and int(_interiors.floor_of(p)) >= 0 \
				and not (_interiors.has_method("is_riding") and _interiors.is_riding(p)):
			_interiors.put_outside(p)
		_interiors.unwatch(p)
	# Wieder ein gewöhnlicher Passant, ohne Besitzer: Bewohner, Wachen und Posten tragen "no_respawn" (ihr Modul
	# ersetzt sie selbst), und damit ließe activity_manager sie nie ruhen – ein Freigegebener bliebe für den Rest
	# des Spiels wach. Ohne das Merkmal zählt er zur Stadtbevölkerung, darf schlafen und wird nach dem Tod ersetzt.
	if not p.is_dead and p.has_meta("no_respawn"):
		p.remove_meta("no_respawn")


## ABGEBEN an ein anderes System (Nutzer 2026-10-12: „Sobald ich Wissenschaftler, die ich entführt habe, ins Labor bringe,
## BLEIBEN sie dort“ – floor_life.gd nimmt sie als Laborpersonal auf). Wie eine Freigabe (_release + persuade(null): Leuchten,
## Gruppe, Navigationsebenen, Trupp – der EINE Ausgang in pedestrian.gd), aber OHNE vor die Tür setzen, OHNE Abmelden bei den
## Innenräumen (der Abnehmer meldet ihn selbst an, er steht ja im Labor) und das Merkmal "no_respawn" bleibt (der Abnehmer
## führt ihn weiter). Sofort aus der Liste: count() und die Anzeige stimmen im selben Bild. true = war Gefolgsmann, jetzt frei.
func hand_over(person) -> bool:
	if person == null or not is_instance_valid(person):
		return false
	for i in range(_members.size() - 1, -1, -1):
		var m: Member = _members[i]
		if m.person != person:
			continue
		_members.remove_at(i)
		if m.drop != null and _drops != null:
			_drops.unclaim(m.drop, person)
		m.drop = null
		if m.held:
			m.held = false
			person.hold_still = false
		if not person.in_combat:
			person.set_weapon_drawn(false)
		person.persuade(null)   # räumt follow_managed, Gruppe "followers", Leuchten, Ebenen
		if _npc_combat != null and _npc_combat.has_method("rearm"):
			_npc_combat.rearm(person)   # Kämpfer-Eintrag eines Bekehrten neu (wie _release)
		if _members.is_empty():
			_anchors.clear()
		return true
	return false


static func _gone(m: Member) -> bool:
	var p = m.person
	return p == null or not is_instance_valid(p) or p.is_dead or p.persuaded_by == null or not p.is_inside_tree()


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if _members.is_empty():
		return
	_time += delta
	_tokens = minf(_tokens + ORDER_RATE * delta, ORDER_BURST)
	_frame_orders = 0
	for i in range(_members.size() - 1, -1, -1):
		if _gone(_members[i]):
			_release(_members[i])
			_members.remove_at(i)
	if _members.is_empty():
		_anchors.clear()   # die nächste Bekehrung stellt sich wieder dort auf, wo sie steht
		return
	_anchor_timer -= delta
	if _anchor_timer <= 0.0:
		_update_anchors(ANCHOR_TICK - _anchor_timer)
		_anchor_timer = ANCHOR_TICK
	_record_trails()
	# ECHTES REIHUM: Die Suche beginnt hinter dem, der zuletzt einen Laufbefehl BEKOMMEN hat (_rotor rückt nur dann
	# weiter). Vorher rückte _rotor jedes Bild um eins – bei 60 Bildern und ORDER_RATE 12 ist aber nur jedes fünfte
	# Bild ein Befehl frei, also begann die Suche in den Bildern MIT Befehl immer an denselben ein, zwei Stellen
	# (n = 5 oder 10). Wer dahinter kam, bekam unterwegs nie wieder einen Befehl: gemessen 110–120 m zurück nach 20 s.
	var n := _members.size()
	var start := _rotor % n
	for k in n:
		var index := (start + k) % n
		var m: Member = _members[index]
		if _time < m.think_at:
			continue
		m.think_at = _time + TICK
		var before := _frame_orders
		_think(m)
		if _frame_orders > before:
			_rotor = (index + 1) % n   # der Nächste nach dem Bedienten ist als Erster dran


## Anker je Agent mit Gefolge: wo er steht, seine Laufrichtung und sein Tempo. elapsed = seit dem letzten Mal
## (0 = nur nachtragen, z. B. bei einer Bekehrung: dann wird keine Geschwindigkeit gemessen).
func _update_anchors(elapsed: float) -> void:
	var leaders := {}   # Agent -> Zahl seiner Gefolgsleute
	var sums := {}      # Agent -> Summe ihrer Standorte (erste Laufrichtung, siehe unten)
	for m in _members:
		var q = m.person
		if q == null or not is_instance_valid(q):
			continue
		var leader = q.persuaded_by
		if leader != null and is_instance_valid(leader):
			leaders[leader] = int(leaders.get(leader, 0)) + 1
			var sum: Vector3 = sums.get(leader, Vector3.ZERO)
			sums[leader] = sum + q.global_position
	for key in _anchors.keys():
		if not leaders.has(key):
			_anchors.erase(key)   # Agent ohne Gefolge (gestorben, alle übergeben): Anker weg
	for leader in leaders.keys():
		var a: Anchor = _anchors.get(leader)
		if a == null:
			a = Anchor.new()
			_anchors[leader] = a
		if leader.is_dead or not leader.is_alive() or leader.in_vehicle != null or leader.is_psycho():
			a.valid = false   # Psycho-Anführer: das Gefolge wartet, statt ihm in die Wolke nachzurennen
			a.speed = 0.0
			continue
		var now: Vector3 = leader.global_position
		if a.valid and elapsed > 0.0:
			var moved := Vector3(now.x - a.pos.x, 0.0, now.z - a.pos.z)
			if moved.length() > ANCHOR_JUMP:
				a.speed = 0.0   # Sprung (ausgestiegen, Aufzug): keine Laufrichtung
			else:
				var speed_now := moved.length() / maxf(elapsed, 0.01)
				a.speed = lerpf(a.speed, speed_now, 0.5)
				if speed_now > HEADING_MIN_SPEED:
					var dir := moved.normalized()
					var mixed: Vector3 = a.heading * (1.0 - HEADING_SMOOTH) + dir * HEADING_SMOOTH
					a.heading = mixed.normalized() if mixed.length_squared() > 0.0001 else dir
		a.pos = now
		a.valid = true
		# Steht er, fängt seine Bahn neu an: Der nächste Weg ist ein neuer. Sonst suchte sich das Gefolge nach einer
		# Kehrtwende auf der alten Bahn und liefe erst bis zum Wendepunkt.
		if a.speed < MOVING_SPEED * 0.5 and a.trail.size() > 1:
			a.trail = PackedVector3Array([now])
			a.lens = PackedFloat32Array([0.0])
		if a.heading == Vector3.ZERO:
			# ERSTE LAUFRICHTUNG, solange er noch nicht gelaufen ist: "hinten" ist dort, wo sein Gefolge schon steht –
			# es muss nicht erst um ihn herum. Gilt für JEDEN neuen Anker: für den Bekehrten (adopt) wie für das
			# Gefolge eines gefallenen Agenten (pedestrian._reassign). Vorher bekam nur adopt eine Richtung; nach der
			# Übergabe fiel _slot_point auf Vector3.FORWARD zurück, und das ganze Gefolge lief an die Welt-+Z-Seite
			# des neuen Agenten, woher es auch kam – stand dort eine Wand, drängte es sich an ihm (_clear_spot).
			var mean: Vector3 = sums[leader] / float(leaders[leader])
			a.heading = _flat_dir(now - mean)
	_assign_slots()
	_assign_trail()


# ==============================================================================
#  ÜBERLEGEN
# ==============================================================================

func _think(m: Member) -> void:
	var p = m.person
	if p.is_down or p.displaced or p.in_vehicle != null:
		return   # liegt, fährt Aufzug (interiors versteckt ihn), ist aus der Welt genommen
	if p.has_meta(CREW_META):
		# OP-TEAM IM CYBER LAB (surgery_crew.gd): Ein bekehrter Wissenschaftler steht während der Operation seines Agenten mit
		# am Rohr und arbeitet – kein Platz in der Aufstellung, kein Aufheben, kein Ziehen. Danach neu einordnen.
		_abort_pickup(m)
		_release_hold(m)
		m.last_order = Vector3.INF
		return
	if p.is_psycho():
		# Psychogas: Irrlauf und Ballern steuern walker und combat – kein Platz, kein Aufheben, kein Halt
		_abort_pickup(m)
		_release_hold(m)
		m.last_order = Vector3.INF
		return
	if p.convert_time > 0.0:
		m.last_order = Vector3.INF   # wird gerade bekehrt: danach neu einordnen
		return
	# Ebenen jeden Takt prüfen: police_response._release_raider stellt beim Abziehen die ALTEN Ebenen wieder her,
	# bis zu einer Viertelsekunde nach der Bekehrung. Ein Vergleich kostet nichts.
	# NAV_LAYERS_FREE wie die Agenten (2026-11-15: ohne WALKWAY, keine Zebra-Polygone – Kopf von city_navigation.gd); muss
	# pedestrian.persuade gleichen, sonst setzte dieser Vergleich die Ebenen jeden Takt neu
	var layers: int = Config.NAV_LAYERS_FREE
	# Dazu die Bits der lebenden begehbaren Original-Objekte (Brücken, Decks: CityNavigation.object_layers, die
	# walker.move_to ebenso nachzieht). Ohne sie striche dieser Vergleich die Deck-Bits jeden Takt wieder weg, move_to
	# setzte sie wieder – und jeder Gefolgsmann suchte seinen Weg für immer neu.
	var want: int = p.navigation.object_layers(layers) if p.navigation != null else layers
	if p.nav_agent.navigation_layers != want:
		p.nav_agent.navigation_layers = want
	if p.in_combat:
		# Das Gefecht führt npc_combat (Tempo, Laufziel, Waffe). Ein Weg zur Waffe ist damit vorbei.
		m.fighting = true
		if m.drop != null:
			_abort_pickup(m)
		_release_hold(m)
		return
	if p.is_hopping():
		return   # Granatensprung ohne Gefecht (npc_tactics): kein neuer Befehl, keine Wegabfrage; danach geht es hier weiter
	if m.fighting:
		m.fighting = false
		m.last_order = Vector3.INF   # Gefecht vorbei: zurück an den Platz
	_mirror_weapon(p)
	var a: Anchor = _anchors.get(p.persuaded_by)
	if a == null:
		_update_anchors(0.0)   # neuer Agent (der alte ist gefallen, pedestrian._reassign): Anker gleich nachtragen
		a = _anchors.get(p.persuaded_by)
	if a == null or not a.valid:
		_wait(m)
		return
	if m.waiting:
		m.waiting = false
		m.last_order = Vector3.INF
	if _time < m.taking_until:
		return   # bückt sich gerade
	_release_hold(m)
	if m.drop != null:
		_run_pickup(m, a)
		return
	if _time >= m.look_at:
		m.look_at = _time + (UPGRADE_INTERVAL if can_fight_with(p.weapon_name) else LOOK_INTERVAL) + randf() * 0.3
		if _find_weapon(m, a):
			_run_pickup(m, a)
			return
	_follow_slot(m, a)


## WAFFE WIE DER AGENT (Wunsch des Spielers): Zieht der eigene Agent, zieht das Gefolge; steckt er ein, steckt es
## ein. Durch den gestaffelten Takt (TICK) ziehen sie nicht alle im selben Bild, sondern kurz nacheinander – das
## wirkt wie eine Reaktion. Im Gefecht entscheidet npc_combat (wer sich wehrt, zieht; danach _disengage wieder wie
## der Agent), während der Bekehrung wird hier gar nicht gedacht. Sitzt der Agent im Wagen, bleibt die Waffe weg.
## Gleiche Regel wie npc_combat._leader_drawn, das daran festmacht, ob das Gefolge aus eigenem Antrieb angreift.
func _mirror_weapon(p) -> void:
	if p.weapon_node == null or not is_instance_valid(p.weapon_node):
		return
	var drawn := false
	if can_fight_with(p.weapon_name):   # Medikit, Mine & Co. bleiben am Gürtel
		var leader = p.persuaded_by
		drawn = leader != null and is_instance_valid(leader) and leader.weapon_drawn == true \
				and leader.in_vehicle == null
	if p.weapon_drawn != drawn:
		p.set_weapon_drawn(drawn)


## Sein Agent sitzt im Wagen (oder ist gerade weg): stehen bleiben, wo er ist (einmal anhalten, dann nichts mehr).
func _wait(m: Member) -> void:
	if m.drop != null:
		_abort_pickup(m)
	_release_hold(m)
	m.person.speed_factor = m.person.FOLLOW_SPEED
	if not m.waiting and _order(m, m.person.global_position, Vector3.INF):
		m.waiting = true


## An den eigenen Platz hinter seinem Agenten (oder, auf einer anderen Etage, unter/über ihn).
func _follow_slot(m: Member, a: Anchor) -> void:
	var p = m.person
	var here: Vector3 = p.global_position
	var other_floor := _band_gap(a.pos, here) > FLOOR_TOLERANCE   # am Hang: über dem Boden gemessen
	if not other_floor:
		m.stray_since = -1.0
	elif _recover_stray(m):
		return
	var moving := a.speed > MOVING_SPEED
	if not other_floor and _follow_trail(m, a, moving):
		return   # läuft in der Spur seines Agenten (bzw. hinter der Marschkolonne)
	var goal: Vector3 = Vector3(a.pos.x, here.y, a.pos.z) if other_floor else _slot_point(a, m)
	if moving and not other_floor:
		# VORHALT: Laufbefehle sind knapp (ORDER_RATE), ein Gefolgsmann bekommt unterwegs nur etwa jede 0,8 s einen
		# neuen. Ohne Vorhalt erreichte er den alten Platz, blieb stehen und wartete – Stop-and-go. Der Vorhalt
		# schrumpft mit dem geglätteten Tempo des Ankers; hält sein Agent an, wandert der Platz zurück und wird
		# (REORDER_DISTANCE) neu bestellt.
		goal += a.heading * minf(a.speed, LEAD_MAX_SPEED) * LEAD_TIME
	var to_goal := _flat(here, goal)
	# Tempo: unterwegs schon bei kleinem Rückstand aufholen (sonst hängt er dauerhaft hinten – mit 5,3 m/s ist er
	# langsamer als die Agenten mit 6,0), im Stand erst bei großem; die letzten Meter gehen.
	if to_goal > CATCH_UP_DISTANCE or (moving and to_goal > TRAIL_CATCH_UP):
		p.speed_factor = CATCH_UP_SPEED
	elif not moving and to_goal < SETTLE_DISTANCE:
		p.speed_factor = SETTLE_SPEED
	else:
		p.speed_factor = p.FOLLOW_SPEED
	if not m.last_order.is_finite():
		if to_goal > ARRIVE:
			_order_slot(m, goal, other_floor, a)
		return
	if _flat(m.last_order, goal) > REORDER_DISTANCE:
		m.stuck_orders = 0
		_order_slot(m, goal, other_floor, a)
		return
	if to_goal <= FAR_FROM_SLOT:
		m.stuck_orders = 0
		return
	if p.nav_agent.is_navigation_finished() and _time - m.ordered_at > STUCK_REORDER:
		# Weit weg, und der Weg ist zu Ende: Das Ziel war nicht erreichbar (hinter einem Zaun, im Gedränge).
		if not _can_order():
			m.think_at = _time   # erst zählen, wenn der Befehl auch hinausgeht
			return
		m.stuck_orders += 1
		if m.stuck_orders >= STUCK_SNAP_AFTER and not other_floor and _navigation != null and _on_street(p):
			# Selten und einmalig: auf das Stadtnetz neben seinem Agenten einrasten (closest_point, ~0,7 ms)
			m.stuck_orders = 0
			_order(m, _navigation.closest_point(a.pos), goal)
			return
		_order_slot(m, goal, other_floor, a)


## ZURÜCKGEBLIEBEN auf einer Etage (siehe STRAY_GRACE). true = dieser Takt ist erledigt (steigt in den Aufzug,
## läuft zur Kabine, steht vor der Tür); false = wie bisher unter seinen Agenten stellen – in den ersten Sekunden,
## draußen, im Erdgeschoss (von dort führt ein Laufweg durch die Tür) und wenn sein Agent auf seiner Etage steht.
func _recover_stray(m: Member) -> bool:
	if _interiors == null or not _interiors.has_method("ride") or not _interiors.has_method("put_outside"):
		return false
	var p = m.person
	var level: int = int(_interiors.floor_of(p))
	var entry = _interiors.building_of(p)
	if level < 1 or entry == null:
		m.stray_since = -1.0
		return false
	var target := _stray_floor(p, entry)
	if target == level:
		m.stray_since = -1.0
		return false
	# Die Zeit zählt nur, solange er wirklich hier festsitzt: Wer dazwischen kämpfte, lag oder auf den Wagen wartete,
	# fängt neu an – sonst ginge er nach einem langen Gefecht ohne einen Versuch mit dem Aufzug gleich zur Notluke.
	if m.stray_since < 0.0 or _time - m.stray_seen > STRAY_GAP:
		m.stray_since = _time
		m.to_lift = false
	m.stray_seen = _time
	var stray := _time - m.stray_since
	if stray < STRAY_GRACE:
		return false
	if stray > STRAY_GIVE_UP:
		_put_outside(m)
		return true
	if _interiors.ride(p, target, STRAY_RIDE_REACH):
		m.stray_since = -1.0
		m.to_lift = false
		m.last_order = Vector3.INF   # nach der Fahrt neu einordnen
		return true
	p.speed_factor = CATCH_UP_SPEED
	if m.to_lift and not (p.nav_agent.is_navigation_finished() and _time - m.ordered_at > STUCK_REORDER):
		return true   # unterwegs zur Kabine
	if not _can_order():
		m.think_at = _time   # Budget erst prüfen, dann die Kabine auf der Etagenkarte suchen
		return true
	var cabin: Vector3 = _interiors.lift_spot(entry, level)
	if not cabin.is_finite():
		_put_outside(m)   # kein Aufzug: Von hier führt kein Weg hinunter
		return true
	if _order(m, cabin, Vector3.INF):
		m.to_lift = true
	return true


## Notausgang: vor die Tür des Hauses (building_interiors setzt Karte, Sichtbarkeit und Etage zurück).
func _put_outside(m: Member) -> void:
	m.stray_since = -1.0
	m.to_lift = false
	m.last_order = Vector3.INF
	_interiors.put_outside(m.person)


## Wohin fährt ein Zurückgebliebener? Zur Etage seines Agenten, wenn der im selben Haus ist, sonst ins
## Erdgeschoss – von dort bringt ihn der gewöhnliche Laufweg durch die Tür zu ihm.
func _stray_floor(p, entry) -> int:
	var leader = p.persuaded_by
	if leader != null and is_instance_valid(leader) and _interiors.building_of(leader) == entry:
		return maxi(int(_interiors.floor_of(leader)), 0)
	return 0


## Sein Platz hinter seinem Agenten, vergeben in _assign_slots (je Ankertakt, für alle zugleich). Ist der Eintrag
## veraltet – anderer Agent (pedestrian._reassign) oder noch keiner –, gleich neu vergeben.
func _slot_point(a: Anchor, m: Member) -> Vector3:
	if m.slot_leader != m.person.persuaded_by or not m.slot.is_finite():
		_assign_slots()
	if m.slot.is_finite():
		return m.slot
	return _grid_point(a, 0, 1)


## PLÄTZE FÜR ALLE AUF EINMAL. Jeder Agent hat sein eigenes Raster hinter sich – aber die Agenten stehen im 2x2-Raster
## des Trupps (squad.gd, 1,24 m), fast genau SLOT_SPACING (1,3) und FIRST_ROW (2,6). Zwei nebeneinander laufende
## Agenten mit je drei Gefolgsleuten bekamen so zwei Platzpaare 6 cm auseinander, ein vorderer und ein hinterer
## Agent ebenso: Beide liefen auf denselben Punkt, RVO schob den ersten beiseite, und keiner ging je zurück (innerhalb
## FAR_FROM_SLOT) – schiefe Reihen und Lücken nach jedem Halt. Darum reihum vergeben (Agenten in Trupp-Reihenfolge,
## je Agent in Bekehrungsreihenfolge; wer fällt, dessen Hintermann rückt auf), und ein Platz näher als SLOT_CLEARANCE
## an einem schon vergebenen oder an einem Agenten wird übersprungen: Der Gefolgsmann nimmt den nächsten Platz im
## Raster SEINES Agenten. Höchstens MAX_FOLLOWERS Plätze und vier Agenten – das kostet nichts.
func _assign_slots() -> void:
	var taken: Array[Vector3] = []
	var order: Array = []
	if _squad != null and is_instance_valid(_squad) and "agents" in _squad:
		for agent in Squads.all_agents():
			if agent == null or not is_instance_valid(agent) or agent.is_dead or agent.in_vehicle != null:
				continue
			taken.append(agent.global_position)
			if _anchors.has(agent):
				order.append(agent)
	for leader in _anchors.keys():
		if not order.has(leader):
			order.append(leader)
	for leader in order:
		var a: Anchor = _anchors[leader]
		var mine: Array[Member] = []
		for m in _members:
			var q = m.person
			if q != null and is_instance_valid(q) and q.persuaded_by == leader:
				mine.append(m)
		var index := 0
		for m in mine:
			m.slot_leader = leader
			if not a.valid:
				m.slot = Vector3.INF   # sein Agent sitzt im Wagen oder ist weg: Das Gefolge wartet (_wait)
				continue
			var spot := _grid_point(a, index, mine.size())
			var skips := 0
			while skips < SLOT_SKIPS and _crowded(spot, taken):
				skips += 1
				index += 1
				spot = _grid_point(a, index, mine.size())
			m.slot = spot
			taken.append(spot)
			index += 1


## Platz Nummer index im Raster hinter dem Agenten: Reihen zu SLOTS_PER_ROW, die letzte (unvollständige) Reihe mittig.
## Übersprungene Plätze schieben einen über die eigene Zahl hinaus – dort gilt die Reihe als voll (ein Zusammenfallen
## mit einem mittigen Platz derselben Reihe fängt _crowded ab, denn eigene Plätze stehen auch in taken).
func _grid_point(a: Anchor, index: int, total: int) -> Vector3:
	var forward := a.heading if a.heading != Vector3.ZERO else Vector3.FORWARD
	var right := forward.cross(Vector3.UP)
	@warning_ignore("integer_division")
	var row: int = index / SLOTS_PER_ROW
	var col: int = index % SLOTS_PER_ROW
	var in_row: int = clampi(total - row * SLOTS_PER_ROW, 1, SLOTS_PER_ROW)
	if col >= in_row:
		in_row = SLOTS_PER_ROW
	var across := (float(col) - float(in_row - 1) * 0.5) * SLOT_SPACING
	var behind := FIRST_ROW + float(row) * SLOT_SPACING
	return a.pos - forward * behind + right * across


## Liegt der Platz zu nah an einem schon vergebenen (oder an einem Agenten) auf derselben Etage?
static func _crowded(spot: Vector3, taken: Array[Vector3]) -> bool:
	for t in taken:
		if absf(t.y - spot.y) < FLOOR_TOLERANCE and _flat(t, spot) < SLOT_CLEARANCE:
			return true
	return false


## Laufbefehl zum Platz. Auf derselben Etage wird ein Platz hinter einer Wand vor die Wand gezogen (ein Strahl,
## Mikrosekunden – statt closest_point mit 0,7 ms). Gemerkt wird der UNVERSCHOBENE Platz, damit das
## Weiterwandern (REORDER_DISTANCE) immer gleich gemessen wird.
func _order_slot(m: Member, goal: Vector3, other_floor: bool, a: Anchor) -> void:
	# Erst das Budget, dann der Strahl – wie im Steckt-fest-Zweig: Wer keinen Befehl bekommt, fragt jedes Bild neu,
	# und unterwegs warten meist mehrere. Ihr Strahl wäre jedes Bild verworfene Arbeit.
	if not _can_order():
		m.think_at = _time
		return
	var spot := goal if other_floor else _clear_spot(a.pos, goal)
	_order(m, spot, goal)


func _clear_spot(anchor: Vector3, spot: Vector3) -> Vector3:
	var from := anchor + Vector3.UP * 1.0
	var to := Vector3(spot.x, anchor.y + 1.0, spot.z)
	if from.distance_squared_to(to) < 0.01:
		return spot
	var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_BUILDINGS)
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return spot
	var at: Vector3 = hit["position"]
	var back: Vector3 = (to - from).normalized() * WALL_MARGIN
	# Nicht HINTER den Agenten ziehen: Liegt die Wand näher als WALL_MARGIN, bleibt er eben an ihm
	var safe := at - back if from.distance_to(at) > WALL_MARGIN else from
	return Vector3(safe.x, spot.y, safe.z)


## Einen Laufbefehl ausgeben, wenn das Budget es zulässt. Sonst im nächsten Bild noch einmal überlegen.
## remember = was als "bestellter Platz" gilt (INF: nichts merken, z. B. der Weg zur Waffe).
func _order(m: Member, point: Vector3, remember: Vector3) -> bool:
	if not _can_order():
		m.think_at = _time   # gleich im nächsten Bild wieder dran
		return false
	_tokens -= 1.0
	_frame_orders += 1
	m.person.move_to(point)
	m.last_order = remember
	m.ordered_at = _time
	return true


## Ist in diesem Bild noch ein Laufbefehl frei?
func _can_order() -> bool:
	return _tokens >= 1.0 and _frame_orders < ORDERS_PER_FRAME


# ==============================================================================
#  IN DER SPUR (siehe TRAIL_STEP)
# ==============================================================================

## Bahn jedes Agenten mit Gefolge, jedes Bild (höchstens vier Agenten): ein Punkt je TRAIL_STEP Meter. Ein Sprung (Aufzug,
## ausgestiegen), eine andere Etage oder ein ungültiger Anker (im Wagen) fangen sie neu an, im Stand _update_anchors.
func _record_trails() -> void:
	for leader in _anchors.keys():   # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		var a: Anchor = _anchors[leader]
		if not a.valid or not is_instance_valid(leader):
			if not a.trail.is_empty():
				a.trail.clear()
				a.lens.clear()
			continue
		var now: Vector3 = leader.global_position
		var n := a.trail.size()
		if n > 0:
			var last := a.trail[n - 1]
			var moved := _flat(now, last)
			if moved < TRAIL_STEP:
				continue
			if moved <= ANCHOR_JUMP and absf(now.y - last.y) <= FLOOR_TOLERANCE:
				a.trail.append(now)
				a.lens.append(a.lens[n - 1] + moved)
				if a.trail.size() > TRAIL_MAX:
					a.trail = a.trail.slice(a.trail.size() - TRAIL_KEEP)
					a.lens = a.lens.slice(a.lens.size() - TRAIL_KEEP)
				continue
			a.trail.clear()
			a.lens.clear()
		a.trail.append(now)
		a.lens.append(0.0)


## PLÄTZE IN DER SPUR, für alle zugleich (je Ankertakt). Läuft der Trupp als Marschkolonne, bilden die Gefolgsleute ALLER
## Agenten dieser Kolonne EINE Schlange hinter dem letzten Agenten (Agenten in Kolonnen-Reihenfolge, je Agent in
## Bekehrungsreihenfolge) – auf der Bahn des Führenden. Sonst hat jeder Agent seine eigene Schlange hinter sich.
func _assign_trail() -> void:
	for m in _members:
		m.trail_column = false
	if Squads.is_multi():
		for sq in Squads.squads():   # Multiplayer Stufe 0: jeder Trupp mit seiner eigenen Kolonne
			_column_line(_squad_column(sq))
	else:
		_column_line(_squad_column())
	var own := {}   # Agent -> seine Gefolgsleute außerhalb der Kolonne
	for m in _members:
		if m.trail_column or _gone(m):
			continue
		var leader = m.person.persuaded_by
		if not own.has(leader):
			own[leader] = []
		own[leader].append(m)
	for leader in own.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		_rank(own[leader])


## Die Schlange hinter einer Kolonne (Agenten in Kolonnen-Reihenfolge, je Agent in Bekehrungsreihenfolge); column null = keine
## (dann nur _rank einer leeren Reihe wie bisher). Multiplayer Stufe 0 (2026-11-17): aus _assign_trail herausgelöst, je Trupp gerufen.
func _column_line(column) -> void:
	var order: Array = []
	if column != null:
		order.append(column.leader)
		order.append_array(column.members)
	var line: Array = []
	for agent in order:
		for m in _members:
			if not _gone(m) and m.person.persuaded_by == agent:
				m.trail_column = true
				line.append(m)
	_rank(line)


static func _rank(line: Array) -> void:
	for k in line.size():
		var m: Member = line[k]
		m.trail_rank = k
		m.trail_count = line.size()


## Die laufende Marschkolonne des Trupps (squad.gd, Variable _column) – oder null. Nur gelesen: squad.gd hat dafür keine
## eigene Abfrage, und leader, members, trail und lens der Kolonne (march_column.gd) sind öffentlich.
## Multiplayer Stufe 0 (2026-11-17): squad = Trupp, dessen Kolonne gefragt ist; null = der eigene (_squad, wie bisher).
func _squad_column(squad = null):
	if squad == null:
		squad = _squad
	if squad == null or not is_instance_valid(squad):
		return null
	var column = squad.get("_column")
	if column == null or not is_instance_valid(column.leader):
		return null
	return column


## IN DER SPUR: sein Punkt auf der Bahn (Zweierreihe hinter dem letzten Agenten), Tempo nach dem Rückstand darauf,
## Laufziel ein Stück voraus auf der Bahn. false = gilt gerade nicht (sein Agent steht und läuft in keiner Kolonne, oder
## die Bahn ist noch zu kurz und er steht weit weg) – dann das Raster wie bisher.
func _follow_trail(m: Member, a: Anchor, moving: bool) -> bool:
	var p = m.person
	var leader = p.persuaded_by
	var trail: PackedVector3Array
	var lens: PackedFloat32Array
	var head: Vector3
	var front := 0.0   # so weit hinter dem Kopf der Bahn läuft der letzte Agent – dahinter beginnt das Gefolge
	var on_column := false
	# Multiplayer Stufe 0: bei mehreren Trupps die Kolonne des Trupps SEINES Agenten
	var column = (_squad_column(Squads.squad_of(leader)) if Squads.is_multi() else _squad_column()) if m.trail_column else null
	if column != null and (column.leader == leader or column.members.has(leader)):
		trail = column.trail
		lens = column.lens
		head = column.leader.global_position
		front = float(column.members.size()) * MarchColumn.GAP
		on_column = true
	elif moving and not a.trail.is_empty():
		trail = a.trail
		lens = a.lens
		head = leader.global_position
	else:
		return false
	var n := trail.size()
	if n == 0 or lens.size() != n:
		return false
	var here: Vector3 = p.global_position
	var head_len: float = lens[n - 1] + _flat(head, trail[n - 1])
	@warning_ignore("integer_division")
	var row: int = m.trail_rank / 2
	var spot_len: float = head_len - front - TRAIL_FIRST - float(row) * TRAIL_ROW
	if spot_len <= lens[0]:
		# Sein Punkt liegt noch vor dem Anfang der Bahn (eben erst losgelaufen): Wer nah am Anfang steht, wartet – so löst
		# sich die Schlange von vorn nach hinten auf, statt dass alle zugleich auf den Startpunkt zulaufen.
		if _flat(here, trail[0]) > TRAIL_HOLD:
			return false
		p.speed_factor = p.FOLLOW_SPEED
		if m.last_order.is_finite() and _flat(m.last_order, here) > 2.0 and not p.nav_agent.is_navigation_finished():
			_order(m, here, here)   # läuft noch woandershin (alter Befehl): stehen bleiben
		return true
	# Wo steht er auf der Bahn? Einmal je Takt (wer im Bild kein Laufbefehl-Budget bekommt, fragt mit dem Merker neu).
	if _time - m.proj_at >= TICK * 0.9 or m.proj_column != on_column:
		m.proj = _project(trail, lens, here, spot_len - TRAIL_BACK, spot_len + TRAIL_ROW)
		m.proj_at = _time
		m.proj_column = on_column
	var on_trail: bool = m.proj.y <= TRAIL_LOST
	var behind: float = spot_len - m.proj.x if on_trail else _flat(here, _trail_point(trail, lens, spot_len))
	# TEMPO: wie sein Agent, dazu TRAIL_GAIN je Meter Rückstand – vor seinem Punkt langsamer, bis zum Stehen. So hält er
	# den Abstand, obwohl sein Laufziel weiter vorn liegt (Deckel CATCH_UP_SPEED wie überall im Gefolge).
	var want: float = a.speed + TRAIL_GAIN * behind
	p.speed_factor = clampf(want / maxf(float(p.speed), 0.1), 0.0, CATCH_UP_SPEED)
	# LAUFZIEL voraus auf der Bahn, ab dort, wo er steht (von der Bahn abgekommen: ab seinem Punkt). Höchstens bis zum
	# Kopf der Bahn – das Ziel gibt nur den Weg vor, den Abstand hält das Tempo.
	var lead: float = clampf(a.speed * maxf(TICK, float(_members.size()) / ORDER_RATE) * TRAIL_LEAD,
		TRAIL_LEAD_MIN, TRAIL_LEAD_MAX)
	var from_len: float = maxf(m.proj.x, spot_len - TRAIL_BACK) if on_trail else spot_len
	var goal_len: float = minf(from_len + lead, head_len)
	var goal := _trail_point(trail, lens, goal_len)
	if m.trail_count - row * 2 >= 2:
		# Zweierreihe: links bzw. rechts neben der Bahn, quer zu ihr an dieser Stelle
		var along := _trail_point(trail, lens, goal_len + 0.8) - _trail_point(trail, lens, goal_len - 0.8)
		var side := -TRAIL_SIDE if m.trail_rank % 2 == 0 else TRAIL_SIDE
		goal = _side_clear(goal, goal + _flat_dir(along).cross(Vector3.UP) * side)
	if m.last_order.is_finite() and _flat(m.last_order, goal) <= TRAIL_REORDER \
			and not p.nav_agent.is_navigation_finished():
		return true
	if not _can_order():
		m.think_at = _time   # im nächsten Bild noch einmal (die Lage auf der Bahn ist gemerkt)
		return true
	_order(m, goal, goal)
	return true


## Wo auf der Bahn steht p? Vector2(Bahnlänge am nächsten Punkt, waagerechter Abstand dazu), gesucht auf den Stücken
## zwischen den Längen lo und hi (binäre Suche nach dem ersten, dann der Reihe nach – bei TRAIL_BACK gut 40 Stücke).
static func _project(trail: PackedVector3Array, lens: PackedFloat32Array, p: Vector3, lo: float, hi: float) -> Vector2:
	var n := trail.size()
	if n == 0:
		return Vector2(0.0, INF)
	if n == 1:
		return Vector2(lens[0], _flat(p, trail[0]))
	var q := Vector2(p.x, p.z)
	var best := Vector2(lens[0], INF)
	var i := _index_at(lens, lo)
	while i < n - 1:
		var a := Vector2(trail[i].x, trail[i].z)
		var ab := Vector2(trail[i + 1].x, trail[i + 1].z) - a
		var l2 := ab.length_squared()
		var k := clampf((q - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0.000001 else 0.0
		var d := q.distance_to(a + ab * k)
		if d < best.y:
			best = Vector2(lens[i] + (lens[i + 1] - lens[i]) * k, d)
		if lens[i + 1] >= hi:
			break
		i += 1
	return best


## Index des letzten Bahnpunkts mit Länge <= at – höchstens der vorletzte, damit ein Stück dahinter liegt.
static func _index_at(lens: PackedFloat32Array, at: float) -> int:
	var lo := 0
	var hi := lens.size() - 1
	if hi <= 0 or at <= lens[0]:
		return 0
	if at >= lens[hi]:
		return hi - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if lens[mid] <= at:
			lo = mid
		else:
			hi = mid
	return lo


## Punkt auf der Bahn bei Länge at (davor: der Anfang, dahinter: das Ende).
static func _trail_point(trail: PackedVector3Array, lens: PackedFloat32Array, at: float) -> Vector3:
	var n := trail.size()
	if n == 1 or at <= lens[0]:
		return trail[0]
	if at >= lens[n - 1]:
		return trail[n - 1]
	var i := _index_at(lens, at)
	var span := lens[i + 1] - lens[i]
	return trail[i].lerp(trail[i + 1], (at - lens[i]) / span if span > 0.0 else 0.0)


## Platz neben der Bahn – liegt eine Hauswand dazwischen, bleibt er auf der Bahn (ein Strahl, Mikrosekunden; wie
## _clear_spot). Sonst läge der nächste Netzpunkt womöglich IM Haus (Gefolgsleute dürfen in Innenräume).
func _side_clear(center: Vector3, side: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP, side + Vector3.UP, Config.LAYER_BUILDINGS)
	if get_viewport().world_3d.direct_space_state.intersect_ray(query).is_empty():
		return side
	return center


# ==============================================================================
#  WAFFEN AUFHEBEN
# ==============================================================================

## Nach einer Waffe schauen: Unbewaffnete (oder mit Unbrauchbarem in der Hand) nach jeder kampftauglichen,
## Bewaffnete nur nach einer deutlich besseren ganz in der Nähe – und nur, wenn gerade niemand kämpft.
func _find_weapon(m: Member, a: Anchor) -> bool:
	if _drops == null:
		return false
	var p = m.person
	if _band_gap(a.pos, p.global_position) > FLOOR_TOLERANCE:
		return false   # erst zu seinem Agenten, dann einkaufen
	var accept: Callable
	var radius := PICKUP_RADIUS
	var current: String = p.weapon_name
	if can_fight_with(current):
		if _any_fighting():
			return false
		var needed := rank_of(current) + UPGRADE_MARGIN
		accept = func(weapon_id: String) -> bool:
			return can_fight_with(weapon_id) and can_carry(p, weapon_id) and rank_of(weapon_id) >= needed
		radius = UPGRADE_RADIUS
	else:
		accept = func(weapon_id: String) -> bool: return can_fight_with(weapon_id) and can_carry(p, weapon_id)
	if combat_rules != null: accept = _mode_accept(accept)   # EIN REGELWERK (E-R) (2026-11-23), M5: Geräte, die der Modus nicht zulässt, nie ansteuern
	var drop = _drops.nearest_loose(p.global_position, radius, SAME_FLOOR_BAND, accept, a.pos, PICKUP_ANCHOR_RADIUS)
	if drop == null or not _drops.claim(drop, p):
		return false
	m.drop = drop
	m.pickup_since = _time
	m.repath_at = 0.0
	return true


## Unterwegs zur reservierten Waffe: Ziel nachführen, bei Ankunft bücken und nehmen. Abbruch, wenn sie weg ist,
## ein Agent sie will (Reservierung aufgehoben), sein Agent davonläuft oder es zu lange dauert.
func _run_pickup(m: Member, a: Anchor) -> void:
	var p = m.person
	var drop = m.drop
	if not _drops.is_claimed_by(drop, p) or _time - m.pickup_since > PICKUP_TIMEOUT:
		_abort_pickup(m)
		return
	var at: Vector3 = drop.position
	if _band_gap(at, p.global_position) > SAME_FLOOR_BAND \
			or _flat(at, a.pos) > PICKUP_ANCHOR_RADIUS + PICKUP_ANCHOR_SLACK:
		_abort_pickup(m)
		return
	p.speed_factor = p.FOLLOW_SPEED
	var distance: float = p.global_position.distance_to(at)
	var stuck: bool = p.nav_agent.is_navigation_finished()
	# Dieselbe Ankunftsregel wie bei den Agenten (weapon_drops._run_errand): nah genug, oder so nah, wie das Netz
	# ihn lässt (Waffe auf der Fahrbahn, halb unter einer Leiche).
	if distance <= WeaponDrops.REACH or (distance <= WeaponDrops.REACH_STUCK and stuck and _time - m.pickup_since > 0.5):
		m.drop = null
		m.taking_until = _time + TAKE_TIME
		m.last_order = Vector3.INF
		if not p.hold_still:
			p.hold_still = true   # zum Bücken stehen bleiben, nicht im Gehen nach dem Boden greifen
			m.held = true
		_drops.take_for_follower(p, drop)   # Koroutine, nicht abwarten: sie bückt sich und nimmt nach REACH_DOWN
		return
	if _time >= m.repath_at and _order(m, at, Vector3.INF):
		m.repath_at = _time + PICKUP_REPATH


func _abort_pickup(m: Member) -> void:
	if m.drop != null and _drops != null:
		_drops.unclaim(m.drop, m.person)
	m.drop = null
	m.last_order = Vector3.INF
	m.look_at = _time + LOOK_RETRY


func _release_hold(m: Member) -> void:
	if m.held:
		m.held = false
		m.person.hold_still = false


## Kämpft gerade ein Gefolgsmann? (Dann wird keine Waffe getauscht.)
func _any_fighting() -> bool:
	for m in _members:
		if not _gone(m) and m.person.in_combat:
			return true
	return false


# ==============================================================================
#  HILFEN
# ==============================================================================

## Auf der Straße (nicht auf einer Etage)? Nur dort darf auf die Stadtkarte eingerastet werden – closest_point
## kennt keine Obergeschosse und läge unten auf dem Gehweg.
func _on_street(p) -> bool:
	if _interiors == null or not _interiors.has_method("floor_of"):
		return true
	return int(_interiors.floor_of(p)) <= 0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _flat_dir(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD


## Höhenabstand zweier Punkte für Höhenbänder ("dieselbe Etage?"): mit Gelände jeweils über dem Boden darunter
## gemessen (Terrain.ground_at – ein Hang ist keine andere Etage, eine Etage im Haus zählt ab dessen ebener Fläche),
## ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))


# ==============================================================================
#  EIN REGELWERK (E-R) (2026-11-23): GEFOLGE JE SEITE (C1) – vorher „je Spieler“ nur im Versus (Versus 0.9 (E1), R7)
# ==============================================================================

## combat.persuade_check (jedes Spiel, ohne combat_rules): voll für DIESEN Agenten? Ganz voll (is_full, Weltdeckel MAX_FOLLOWERS)
## ODER das Gefolge seiner Seite (Squads.team_of) hat den Anteil GameRules.side_cap(MAX_FOLLOWERS, Squads.side_count()) erreicht.
## Mit EINER Seite (allein, Koop) ist der Anteil der Weltdeckel – genau is_full() wie bisher; zwei Seiten 5, drei 3, vier 2.
func is_full_for(agent) -> bool:
	if is_full():
		return true
	var sides := Squads.side_count()
	if sides <= 1 or agent == null or not is_instance_valid(agent):
		return false
	return _side_count(Squads.team_of(agent)) >= GameRules.side_cap(MAX_FOLLOWERS, sides)


## Lebende Gefolgsleute der Seite team (Team ihres Agenten, Squads.team_of über persuaded_by).
func _side_count(team: int) -> int:
	var n := 0
	for m in _members:
		if not _gone(m) and Squads.team_of(m.person) == team:
			n += 1
	return n


## EIN REGELWERK (E-R) (2026-11-23), M5: Annahme für _find_weapon – Geräte, die der Modus nicht zulässt (combat_rules.is_denied_id,
## modes.gd deny_devices; Kampagne/Free Roam: keine), steuert kein Gefolgsmann an (er liefe sonst hin und würde abgewiesen); alles
## andere entscheidet die alte Annahme. Nur mit combat_rules gerufen (_find_weapon).
func _mode_accept(inner: Callable) -> Callable:
	var rules = combat_rules
	return func(weapon_id: String) -> bool: return not bool(rules.is_denied_id(weapon_id)) and bool(inner.call(weapon_id))


## Bekehr-Banner: [Zahl, Deckel] – mit EINER Seite [count(), MAX_FOLLOWERS] wie bisher (n/10), sonst [Gefolge der Seite des
## Agenten, dem der Bekehrte folgt, Anteil dieser Seite] (1v1: n/5).
func _banner_counts(person) -> Array:
	var sides := Squads.side_count()
	if sides <= 1:
		return [count(), MAX_FOLLOWERS]
	return [_side_count(Squads.team_of(person)), GameRules.side_cap(MAX_FOLLOWERS, sides)]
