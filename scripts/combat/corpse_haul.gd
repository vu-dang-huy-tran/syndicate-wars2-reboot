extends Node
## corpse_haul.gd – LEICHEN WEGSCHAFFEN (Nutzer 2026-10-12: „Ich kann Leichen, wenn ich mit der Maus rüberfahre und auf Maustaste
## links, ziehen und aus dem Sichtfeld von Zeugen schaffen. Zum Beispiel kann ich die Leichen ins Wasser schmeißen. Das Hinterherziehen
## der Leiche hat zur Folge, dass der Agent seine Waffe wegsteckt. Mit Rechtsklick wird die Leiche in die Richtung geworfen.“ – dazu
## „Ragdoll wieder hier anwenden“: Die gezogene und geworfene Leiche ist wieder eine LEBENDE Ragdoll, Arme und Beine schleifen schlaff
## hinterher, ein Wurf fliegt echt.)
##
## ABLAUF
##   Greifen:  Linksklick auf eine Leiche (target_info zeigt GRAB, main.gd ruft handle_click) – der nächste freie ausgewählte Agent geht
##             hin (Auftrag wie beim Aufheben einer Waffe, weapon_drops._run_errand), steckt die Waffe weg (wie hack_orders, mit Ton), geht
##             in die Hocke (walker.place_down) und greift nach REACH_DOWN zu – vorher noch einmal prüfen, ob noch alles stimmt.
##   Ziehen:   Er läuft mit den normalen Laufbefehlen weiter (ein Laufklick bricht das Ziehen NICHT ab), aber höchstens HAUL_PACE schnell
##             (walker.haul_cap; Wasser halbiert das über das Bodentempo von selbst), nie rennend. Die Leiche hängt an einem „Seil“:
##             Der Kragen bleibt höchstens ROPE (0,35 m) hinter der Hand (hinter seinem Rücken auf Hüfthöhe), der Rest schleift hinterher.
##             Das SEIL führt diese Datei: Sie meldet gore.gd jeden Physik-Tick das Seilende (_rope_end: ROPE von der Hand in Richtung
##             Kragen; ist er näher, der Kragen selbst – Seil schlaff) über gore.set_grab_anchor. gore hält den Kragen dort nur mit
##             GRAB_SLACK Spiel und zieht nur den Rumpf der Ragdoll – Arme und Beine folgen über die Gelenke und schlenkern.
##   Werfen:   Rechtsklick (combat.set_trigger fragt throw() vor allem anderen): Er bleibt HEAVE_TIME stehen, dreht sich zum Ziel und lässt
##             nach RELEASE_AT mit einer Wurfparabel zum Mauspunkt los (Weite THROW_MIN..THROW_MAX, die Höhe des Ziels eingerechnet).
##             Danach ist sie eine freie Ragdoll.
##   Loslassen: Linksklick auf DIE Leiche, die er zieht. Außerdem lässt er sie von selbst an Ort und Stelle fallen, wenn er nicht mehr
##             kann (tot, liegt, betäubt, im Wagen, im Aufzug, weggebeamt, Psycho), die Waffe zieht (TAB, Feuerklick, Menü – „Leiche
##             fallen lassen und kämpfen“), sich wieder bückt (Waffe aufheben), die Leiche verschwindet (Müllwagen, Dissolver, Obergrenze),
##             ein Schwarzes Loch oder eine Explosion sie ihm entreißt (gore meldet sie nicht mehr gegriffen), sie hängen bleibt (Kragen
##             länger als LEASH_TIME weiter als LEASH von der Hand – Wand, Türrahmen) oder die Ebene wechselt (LEVEL_BREAK).
##
## WASSER: Jede geworfene oder fallen gelassene Leiche wird ein paar Sekunden beobachtet. Kommt sie im Wasser zu liegen (Water.surface_at
## unter der Körpermitte, Körpermitte höchstens SINK_MARGIN über dem Spiegel), GEHT SIE UNTER: aus crowd.corpses (niemand findet sie mehr,
## kein Müllwagen, keine Explosion greift nach ihr), Meta "sunk", eingebacken ohne Blutspur, Spritzer und Wellenring, dann SINK_DEPTH
## unter die Platte gezogen (das Wasser ist nur Zentimeter tief – der Boden darunter verdeckt sie) und aus der Welt genommen
## (crowd.remove_person, wie der Dissolver). Nur was der SPIELER loslässt, versinkt: Wer im Becken am Startplatz stirbt, bleibt liegen,
## und was ihm GENOMMEN wird (Zieher tot, betäubt, weggeschleudert; Explosion oder Schwarzes Loch reißt sie weg) ebenso (_end sink).
##
## ZEUGEN: Beim Greifen, beim Werfen und alle WITNESS_TICK Sekunden beim Ziehen sucht vision.gd einen Augenzeugen (Kegel, Reichweite,
## Hauswände). Gesehen -> notoriety.seen_hauling (mindestens SEHR VERDÄCHTIG, ein Polizist als Zeuge -> GESUCHT). Dass Passanten die
## gezogene LEICHE sofort melden (auf frischer Tat), regelt bystanders.gd über die Meta "hauled_by".
##
## OHNE RAGDOLL (F10 aus, Budget voll, weit weg von der Kamera, kein gore): gore.grab gibt false – dann schiebt diese Datei den liegenden
## Körper selbst hinter dem Agenten her (Kopf zur Hand gedreht, Höhe aus einem Bodenstrahl, nie mehr als SLIDE_STEP je Takt: gore backt
## Sprünge über 1,5 m als „teleport“ ein) und versucht jede RAGDOLL_RETRY Sekunden, doch noch eine Ragdoll zu bekommen. Ein Wurf fliegt
## dann als einfache Parabel des Roots (wie black_holes._update_flung) und bleibt liegen, wo er aufschlägt.
##
## FALLEN: Der Root einer AKTIVEN Ragdoll wird hier nie geschrieben (gore._sync überschreibt ihn und backt bei Sprüngen ein). Agent und
## Leiche bleiben untypisiert und werden jeden Takt mit is_instance_valid geprüft (Müllwagen, CORPSE_LIMIT, Missionsende).
## KOSTEN: Ohne Zieher, ohne beobachtete Leiche und ohne Untergang kehrt _physics_process sofort zurück; Aufträge laufen im 0,15-s-Takt.

const Config = preload("res://scripts/config.gd")
const Water = preload("res://scripts/effects/water.gd")
const Marks = preload("res://scripts/combat/marks.gd")
## BLUTSPUR (Nutzer 2026-10-12: „eine gezogene Leiche hinterlässt Blut“): Alle SMEAR_STEP Meter Schleifweg ein Blutstreifen vom
## letzten Punkt bis zur Leiche (Marks.blood_streak – dieselben Decals wie gores Rutschspur, gemeinsames Budget BLOOD_DECAL_MAX),
## also entlang des echten Wegs, auch um Ecken. Frische Leichen (Meta died_ms, crowd_spawner) schmieren breiter, nach SMEAR_FADE
## schmaler. Keine Spur, solange die Leiche in der Luft hängt (Ausholen, Wurf) oder durch Wasser schleift (wäscht sich weg);
## eine Stufe/Treppe (> SMEAR_STEP_Y) setzt neu an, statt einen Streifen durch die Kante zu legen.
## UNREGELMÄSSIG (Nachwunsch 2026-10-12: „die Blutspur sieht noch zu gleichmäßig aus“): Marks.blood_smear (vier Schliere-Texturen
## statt der einen Tropfenform), Abschnittslänge SMEAR_STEP_MIN..MAX, Breite × SMEAR_WIDTH_VAR, das Ende pendelt seitlich
## (SMEAR_WOBBLE), trockene Lücken (SMEAR_GAP, bei alten Leichen öfter), manchmal eine zweite dünne Schliere daneben (ein Bein,
## SMEAR_LEG), verstreute Tropfen (SMEAR_DROPS), und wo der Agent stehen bleibt, ein Fleck (SMEAR_REST).
const SMEAR_STEP := 0.9           # mittlere Abschnittslänge (m Schleifweg)
const SMEAR_STEP_MIN := 0.55
const SMEAR_STEP_MAX := 1.35
const SMEAR_WIDTH_FRESH := 0.34   # Breite bei einer frischen Leiche
const SMEAR_WIDTH_OLD := 0.18     # ... nach SMEAR_FADE Sekunden
const SMEAR_WIDTH_VAR := Vector2(0.55, 1.3)   # Breite je Abschnitt × zufällig dazwischen
const SMEAR_WOBBLE := 0.12        # m seitlicher Versatz des Abschnittsendes (die Leiche schlingert)
const SMEAR_GAP := Vector2(0.1, 0.4)   # Wahrscheinlichkeit einer trockenen Lücke: frisch .. alt (nie zwei hintereinander)
const SMEAR_LEG := 0.3            # Wahrscheinlichkeit einer zweiten, dünnen Schliere seitlich (ein mitschleifendes Bein)
const SMEAR_DROPS := 0.55         # Wahrscheinlichkeit verstreuter Tropfen je Abschnitt
const SMEAR_REST := 1.2           # s Stillstand, bis unter der Leiche ein Fleck entsteht (einmal je Halt)
const SMEAR_FADE := 120.0
const SMEAR_LIFT := 0.6           # Körpermitte höher als das über dem Boden des Agenten: hängt in der Luft, keine Spur
const SMEAR_STEP_Y := 0.5
const Vision = preload("res://scripts/characters/vision.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Impacts = preload("res://scripts/combat/impacts.gd")
const Fx = preload("res://scripts/combat/fx.gd")

# --- Greifen (Auftrag wie weapon_drops) ---
const REACH := 1.0                # so nah (waagerecht, an der Körpermitte) greift er zu
const REACH_STUCK := 2.0          # Navigation fertig und nicht näher heran: dann auch von hier
## DIE LETZTEN METER GERADEAUS (Nutzer 2026-10-12: „die Wegfindung funktioniert nicht, daher kommt er nicht zu der Leiche“): Eine
## Leiche liegt oft NEBEN dem begehbaren Netz – auf Erde oder Rasen, am Bordstein, an einer Wand, im Gebüsch. Der nächste Punkt
## des Netzes (navigation.closest_point) liegt dann Meter entfernt, die Navigation endet dort, und der Agent stand bis zum
## Zeitlimit herum. Jetzt: Endet die Navigation (oder ist die Leiche nah), geht er die restlichen Meter mit dem Kampfschritt
## (walker.hop_to: geradeaus, mit Ausweichen und Kantenwache) – bis HOP_RANGE, wenn die Linie frei ist (Hauswand, Geländer).
## Scheitert der Schritt knapp davor, greift er auf Armlänge (REACH_ARM) zu – das Seil holt die Leiche heran.
const HOP_RANGE := 25.0
const HOP_PACE := 3.0             # m/s – Gehtempo
const HOP_STOP := 0.75            # so weit vor der Körpermitte bleibt er stehen
const HOP_TRIES := 2              # höchstens so oft je Auftrag
const REACH_ARM := 2.5            # nach einem gescheiterten Schritt: so weit greift er noch zu
const REACH_DOWN := 0.5           # Hand am Boden (walker.SQUAT_DOWN 0,45 .. 0,75) – erst dann gehört ihm die Leiche
const BAND := 1.5                 # Höhenunterschied Füße/Körpermitte, ab dem die Leiche auf einer anderen Ebene liegt
const WALK_TIMEOUT := 20.0        # kommt er so lange nicht hin, wird der Auftrag verworfen
const REPATH := 0.6               # Laufziel nachsetzen (ein einmaliges move_to geht verloren, siehe weapon_drops)
const ERRAND_TICK := 0.15
const PICK_RADIUS := 0.8          # Trefferradius des Mauszeigers um die Körpermitte
const PICK_PREFILTER := 2.5       # Root weiter als das vom Mausstrahl: gar nicht erst nach der Körpermitte fragen
const HAULING_PENALTY := 50.0     # wer schon eine Leiche zieht, geht nur, wenn sonst keiner kann

# --- Ziehen ---
## Nutzer 2026-10-12: „eine Leiche kann ich mit einer Hand ziehen, da es Cyborgs sind und sehr stark sind“ – fast Gehtempo,
## EINE Hand (die linke, seitlich hinter dem Agenten: HAND_SIDE), rennen weiterhin nicht (walker.can_run).
const HAUL_PACE := 2.6            # m/s: Gehen ist 3,0 – ein Cyborg schleift 75 kg beinahe im Schritt
const HAND_SIDE := 0.3            # linke Hand so weit seitlich (× s) – die Leiche schleift neben der Ferse, nicht durch die Beine
const COLLAR := 0.55              # Kragen über dem Hüft-Pivot des Rumpfs (× s; Schulter 1,45 − Hüfte 0,92)
const HAND_BACK := 0.25           # Hand hinter dem Rücken (wie razor_wires._drag)
const HAND_UP := 0.95             # Handhöhe stehend (× s)
const HAND_LOW := 0.45            # Handhöhe in der Hocke (× s)
const LIFT_RATE := 2.5            # so schnell hebt er nach dem Aufstehen an (Anteil je s)
const ROPE := 0.35                # Seil zwischen Hand und Kragen (mit Ragdoll: _rope_end, gore gibt nur GRAB_SLACK Spiel dazu)
const HAND_SPEED := 6.0           # Handtempo, das gore als Vorsteuerung bekommt, höchstens so viel (Versetzen ist kein Ziehen)
const LEASH := 1.8                # Kragen so weit von der Hand ...
const LEASH_TIME := 0.4           # ... so lange: hängengeblieben (Wand, Türrahmen) – loslassen
const LEASH_GRACE := 0.6          # nach dem Aufstehen erst einmal nicht: Das Seil holt die Leiche gerade heran
const LEVEL_BREAK := 1.5          # Höhensprung des Agenten in einem Takt (Aufzug, Versetzen) oder Kragen so weit über/unter der Hand
const SHOVE_DROP := 0.5           # Schub über Config.STAGGER_MAX (dort sättigt jeder Rückstoß) + so viel: weggeschleudert, Leiche fällt
const TURN_TIME := 0.5            # nach dem Greifen: so lange dreht er sich mit dem Rücken zur Leiche (nur im Stehen)
const FACE_RATE := 16.0           # Drehgeschwindigkeit beim Umdrehen und Ausholen (Anteil je s, exponentiell)
const STAND_SPEED := 0.3          # langsamer als das: Er steht – nur dann dreht diese Datei ihn (beim Laufen dreht der Walker)
const WITNESS_TICK := 0.5         # Zeugensuche beim Ziehen
const RIPPLE_TICK := 0.4          # Wellenringe hinter der Leiche im Wasser
const RIPPLE_STRENGTH := 0.5
const RAGDOLL_RETRY := 1.0        # ohne Ragdoll: so oft neu fragen (Kamera näher, Budget frei)
const SLIDE_STEP := 0.5           # ohne Ragdoll: höchstens so weit je Takt (gore backt Sprünge über 1,5 m ein)
const SLIDE_TURN := 5.0           # ohne Ragdoll: Drehung des liegenden Körpers zur Hand (rad/s)

# --- Werfen ---
const HEAVE_TIME := 0.35          # so lange steht er beim Wurf (= walker.HEAVE_TIME, die Armbewegung dazu)
const HEAVE_WIND := 0.08          # bis hier holt er aus (= walker.HEAVE_WIND), danach geht die Hand nach vorn oben
const RELEASE_AT := 0.2           # dann fliegt sie los (= walker.HEAVE_RELEASE)
const HEAVE_UP := 0.4             # die Hand geht beim Durchziehen so viel höher (× s) ...
const HEAVE_FRONT := 0.3          # ... und so weit vor den Körper (m)
const THROW_MIN := 1.5            # Wurfweite (m, waagerecht ab Körpermitte), geklemmt
const THROW_MAX := 5.0
const THROW_T0 := 0.55            # Flugzeit T = THROW_T0 + THROW_T_PER_M · Weite
const THROW_T_PER_M := 0.05
const THROW_GRAVITY := 9.8 * Config.RAGDOLL_GRAVITY_SCALE   # Ragdolls fallen mit 1,5 g (gore._spawn_body)
const LIE_Y := 0.15                # Körpermitte (Hüft-Pivot) einer liegenden Leiche über dem Boden: dort endet die Wurfparabel
const THROW_RISE_MAX := 1.0       # Fallhöhe der Parabel geklemmt: höchstens so weit hinauf (Mauersockel, Teichkern) ...
const THROW_FALL_MAX := 6.0       # ... und so weit hinunter (vom Deck in den Kanal)
const FLY_PAD := 0.3              # ohne Ragdoll: Prüfpunkt der Parabel über dem Root
const FLY_TIMEOUT := 3.0

# --- Wasser ---
const SINK_ARM := 0.1             # erst nach dem Loslassen prüfen (sie hängt ja noch an der Hand)
const SINK_MARGIN := 0.35         # Körpermitte höchstens so hoch über dem Spiegel: liegt im Wasser
const TRACK_TIME := 6.0           # so lange wird eine losgelassene Leiche beobachtet
const SETTLE_ARM := 0.3           # liegt sie früher still auf dem Trockenen, endet die Beobachtung
const SINK_DEPTH := 1.0           # so tief unter die Platte (das Wasser ist nur 3,5 cm tief)
const SINK_TIME := 1.4
const SINK_ROLL := 0.35           # leichtes Wegrollen um die Längsachse beim Untergehen (rad)
const SPLASH_STRENGTH := 2.5
const BUBBLE_TICK := 0.35
const BUBBLE_STRENGTH := 0.4
const POND_RING_COLOR := Color(0.10, 0.13, 0.16)   # Teich im Park: sein Shader kennt keine Ringe – ein matter Ring statt dessen


## Ein Agent ist zu einer Leiche unterwegs.
class Errand:
	var agent
	var corpse
	var time := 0.0
	var repath := 0.0
	var hops := 0                     # Kampfschritte geradeaus zur Leiche (HOP_TRIES)


## Ein Agent zieht eine Leiche.
class Haul:
	var agent
	var corpse
	var ragdoll := false              # gore lenkt die Ragdoll; false = diese Datei schiebt den liegenden Root
	var grip_local := Vector3.ZERO    # ohne Ragdoll: Kragen im Raum des Roots
	var root_lift := 0.0              # ohne Ragdoll: Root über dem Boden beim Greifen
	var hold := Vector3.ZERO          # Kragen beim Greifen: dort hält ihn gore, solange der Agent hockt
	var hand_prev := Vector3.INF      # Hand im letzten Tick (Tempo für gore)
	var lift := 0.0                   # Handhöhe 0 (Hocke) .. 1 (stehend)
	var leash := 0.0
	var grace := LEASH_GRACE
	var last_y := 0.0
	var squat := 0.0                  # place_down im letzten Takt: steigt es, hat eine neue Hocke begonnen
	var turn := TURN_TIME
	var witness := WITNESS_TICK
	var ripple := 0.0
	var smear_from := Vector3.INF     # Anfang des nächsten Blutstreifens (Boden unter der Leiche); INF = neu ansetzen
	var smear_len := SMEAR_STEP       # Länge des laufenden Abschnitts (je Abschnitt neu gewürfelt)
	var smear_gap := false            # der letzte Abschnitt war eine Lücke (keine zwei hintereinander)
	var smear_still := 0.0            # s, die die Leiche schon still liegt (SMEAR_REST)
	var smear_rested := false         # an diesem Halt liegt schon ein Fleck
	var smear_last := Vector3.INF     # Boden unter der Leiche im letzten Tick (Stillstand je Tick)
	var retry := RAGDOLL_RETRY
	var target := Vector3.INF         # Wurfziel; INF = kein Wurf
	var heaving := false              # Wurf läuft (walker.haul_heave gerufen)
	var heave := 0.0
	var thrown := false               # losgelassen; der Eintrag lebt nur noch bis HEAVE_TIME (er steht noch)


## Eine losgelassene Leiche, die gerade ins Wasser fallen könnte.
class Loose:
	var corpse
	var time := 0.0
	var ragdoll := false
	var flying := false               # ohne Ragdoll geworfen: Parabel des Roots
	var vel := Vector3.ZERO


var _squad
var _crowd
var _combat
var _gore
var _notoriety
var _navigation
var _sfx
var _interiors
var _gore_api := false

var _errands: Array[Errand] = []
var _taking := {}                     # Agent -> Leiche: hockt gerade und greift gleich zu
var _hauls := {}                      # Agent -> Haul
var _loose: Array[Loose] = []
var _sinking: Array[Dictionary] = []
var _tick := 0.0
## Doppelklick auf die eigene Leiche: main.gd ruft handle_click für BEIDE Drücke. Der erste lässt sie los, der zweite packte sie
## sofort wieder (derselbe Agent, sie liegt in Reichweite). Darum wird ein Klick auf genau diese Leiche innerhalb der
## Doppelklick-Frist von main.gd (Config.RUN_DOUBLE_CLICK_MS) nur verbraucht.
## JE SPIELER (Multiplayer Stufe 0, 2026-11-17): Spieler (int) -> [Leiche, Zeit in ms] – sonst schluckte der Doppelklick-Schutz von
## Spieler 1 den Klick von Spieler 2 auf dieselbe Leiche. Die Uhr läuft hier beim Ausführen; Stufe 0 führt jeden Befehl sofort an der
## Eingabestelle aus, die Zeit ist also die des Klicks.
var _dropped := {}


func _init() -> void:
	name = "CorpseHaul"


func setup(squad, crowd, combat, gore, notoriety, navigation, sfx, interiors) -> void:
	_squad = squad
	_crowd = crowd
	_combat = combat
	_gore = gore
	_notoriety = notoriety
	_navigation = navigation
	_sfx = sfx
	_interiors = interiors
	_gore_api = gore != null and gore.has_method("grab") and gore.has_method("body_center") and gore.has_method("grip_point")


func _exit_tree() -> void:
	for agent in _hauls.keys():
		_free_agent(agent)
	_hauls.clear()


# ==============================================================================
#  ABFRAGEN (target_info, combat, main)
# ==============================================================================

## Zieht dieser Agent gerade eine Leiche (Wurf noch nicht losgelassen)?
func is_hauling(agent) -> bool:
	if not _hauls.has(agent):
		return false
	var h: Haul = _hauls[agent]
	return not h.thrown


## Zieht einer der ausgewählten Agenten? (Zeiger WERFEN, Rechtsklick) – Hülle über any_hauling mit der Auswahl des lokalen Trupps.
func any_selected_hauling() -> bool:
	if _hauls.is_empty() or _squad == null:
		return false
	return any_hauling(_squad.selected_agents())


## Zieht einer dieser Agenten eine Leiche? (Multiplayer Stufe 0, 2026-11-17: die Agenten eines Befehls statt der Auswahl)
func any_hauling(agents) -> bool:
	if _hauls.is_empty() or agents == null:
		return false
	for agent in agents:
		if is_hauling(agent):
			return true
	return false


## Die Leiche, die dieser Agent zieht, oder null.
func corpse_of(agent):
	if not is_hauling(agent):
		return null
	var h: Haul = _hauls[agent]
	return h.corpse if is_instance_valid(h.corpse) else null


## Welche Leiche trifft dieser Mausstrahl? Die nächste zum Strahl innerhalb PICK_RADIUS um ihre Körpermitte (gore.body_center – der
## Root einer Ragdoll steht bis zu 0,9 m neben dem Rumpf). Nicht: versunken, zerfallend, unsichtbar, oder von einem NICHT ausgewählten
## Agenten gezogen. Die Leiche, die ein ausgewählter Agent zieht, ist wählbar – der Klick lässt sie los.
func corpse_under(from: Vector3, dir: Vector3):
	if _crowd == null:
		return null
	var selected: Array = _squad.selected_agents() if _squad != null else []
	var best = null
	var best_score := PICK_RADIUS
	var corpses: Array = _crowd.corpses
	for i in corpses.size():
		var corpse = corpses[i]
		if not is_instance_valid(corpse) or corpse.has_meta("sunk") or corpse.has_meta("dissolving"):
			continue
		if not corpse.is_visible_in_tree():
			continue
		var hauler = _hauler(corpse)
		if hauler != null and is_instance_valid(hauler) and _hauls.has(hauler) and not selected.has(hauler):
			continue
		var root: Vector3 = corpse.global_position
		var along_root := (root - from).dot(dir)
		if along_root <= 0.0 or (from + dir * along_root).distance_to(root) > PICK_PREFILTER:
			continue
		var at := _center(corpse)
		var along := (at - from).dot(dir)
		if along <= 0.0:
			continue
		var score := (from + dir * along).distance_to(at)
		if score < best_score:
			best_score = score
			best = corpse
	return best


# ==============================================================================
#  BEFEHLE
# ==============================================================================

## Linksklick auf eine Leiche (main.gd, nach weapon_drops). true = Klick verbraucht.
## Die eigene gezogene Leiche: loslassen. Eine andere: Der nächste freie ausgewählte Agent geht hin – zieht der schon eine, lässt er
## die erst fallen („andere Leiche anklicken = die alte liegen lassen und die neue holen“).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls CORPSE/CLICK; null = Auswahl des lokalen Trupps (Hülle).
func handle_click(corpse, agents = null) -> bool:
	if corpse == null or not is_instance_valid(corpse) or _squad == null:
		return false
	var group: Array = agents if agents != null else _squad.selected_agents()
	var player := _player_of(group)
	var lock: Variant = _dropped.get(player)
	if lock != null and is_instance_valid(lock[0]) and lock[0] == corpse \
			and Time.get_ticks_msec() - int(lock[1]) < Config.RUN_DOUBLE_CLICK_MS:
		return true   # zweiter Druck des Doppelklicks, der sie gerade losgelassen hat: liegen lassen
	var hauler = _hauler(corpse)
	if hauler != null and is_instance_valid(hauler) and _hauls.has(hauler):
		if group.has(hauler):
			_dropped[player] = [corpse, Time.get_ticks_msec()]
			_end(_hauls[hauler])
			return true
		return false   # gehört einem anderen, nicht ausgewählten Agenten
	if not _corpse_ok(corpse):
		return false
	for key in _taking.keys():
		if _taking[key] == corpse and is_instance_valid(key):
			return true   # ein Agent hockt schon daran und greift gleich zu
	var agent = _pick_agent(corpse, group)
	if agent == null:
		return false
	for other in _errands.duplicate():
		if other.agent == agent or other.corpse == corpse:
			_errands.erase(other)   # ein neuer Auftrag ersetzt den alten, und nur einer geht zu einer Leiche
	_taking.erase(agent)
	drop(agent)
	# Ein offener Aufheb-Auftrag holte ihn sonst alle 0,6 s zur Waffe zurück (main.gd verwirft ihn beim Klick nicht)
	var drops = _combat.get("weapon_drops") if _combat != null else null
	if drops != null and drops.has_method("cancel"):
		drops.cancel(agent)
	var errand := Errand.new()
	errand.agent = agent
	errand.corpse = corpse
	_errands.append(errand)
	agent.move_to(_nav_point(_center(corpse), agent))
	return true


## Laufklick der Auswahl (main.gd, Abbruchblock): nur die GANG-Aufträge zur Leiche verwerfen. Wer schon zieht, zieht weiter –
## „ziehen und dabei laufen“ ist ja genau der Sinn. Multiplayer Stufe 0 (2026-11-17): die Agenten des Befehls (verbs_world, Präambel).
func cancel_grab_for(agents: Array) -> void:
	if _squad == null:
		return
	for agent in agents:
		cancel_grab(agent)


## Hülle für Altaufrufer: die Auswahl des lokalen Trupps.
func cancel_grab_for_selection() -> void:
	if _squad == null:
		return
	cancel_grab_for(_squad.selected_agents())


## Gang zur Leiche (und den Griff aus der Hocke) dieses Agenten verwerfen.
func cancel_grab(agent) -> void:
	for errand in _errands.duplicate():
		if errand.agent == agent:
			_errands.erase(errand)
	_taking.erase(agent)


## Leiche an Ort und Stelle fallen lassen (von außen; dieselbe Folge wie der Klick auf die eigene Leiche). Ein Wurf, der schon
## losgelassen ist, fliegt weiter – nur das Nachschauen endet.
func drop(agent) -> void:
	if _hauls.has(agent):
		var h: Haul = _hauls[agent]
		if h.thrown:
			_hauls.erase(agent)
		else:
			_end(h)


## Rechtsklick eines ziehenden Agenten (combat.set_trigger, vor dem Ziehen der Waffen): Wurf zum Bodenpunkt unter der Maus.
## true = dieser Agent wirft (der Klick ist verbraucht). Ein zweiter Klick während des Ausholens setzt nur das Ziel neu.
func throw(agent, point: Vector3) -> bool:
	if not _hauls.has(agent):
		return false
	var h: Haul = _hauls[agent]
	if h.thrown:
		return true
	var first := not h.target.is_finite()
	h.target = point
	if first:
		h.heave = 0.0
		if is_instance_valid(agent):
			agent.move_to(agent.global_position)   # stehen bleiben und ausholen
			_check_witness(agent, h.corpse)
	return true


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if _errands.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = ERRAND_TICK
	for errand in _errands.duplicate():
		_run_errand(errand, ERRAND_TICK)


func _physics_process(delta: float) -> void:
	if _hauls.is_empty() and _loose.is_empty() and _sinking.is_empty():
		return
	for agent in _hauls.keys():
		if _hauls.has(agent):
			_run_haul(_hauls[agent], delta)
	for i in range(_loose.size() - 1, -1, -1):
		if _run_loose(_loose[i], delta):
			_loose.remove_at(i)
	for i in range(_sinking.size() - 1, -1, -1):
		if _run_sink(_sinking[i], delta):
			_sinking.remove_at(i)


# ==============================================================================
#  GREIFEN
# ==============================================================================

func _run_errand(errand: Errand, step: float) -> void:
	var agent = errand.agent
	var corpse = errand.corpse
	if _agent_unable(agent) or not _corpse_ok(corpse) or _hauled_by_other(corpse, agent):
		_errands.erase(errand)
		return
	errand.time += step
	if errand.time > WALK_TIMEOUT:
		_errands.erase(errand)
		return
	var at := _center(corpse)
	var pos: Vector3 = agent.global_position
	var distance := Vector2(at.x - pos.x, at.z - pos.z).length()
	var level_ok := absf(at.y - pos.y) <= BAND
	# Kampfschritt läuft: kein move_to (das bräche ihn ab); nah genug -> zugreifen
	if bool(agent.is_hopping()):
		if level_ok and distance <= REACH:
			agent.end_hop()
			_errands.erase(errand)
			_take(agent, corpse)
		return
	if level_ok and distance <= REACH:
		_errands.erase(errand)
		_take(agent, corpse)
		return
	# Schritt gescheitert (Kante, Hindernis, kein Vorankommen), aber auf Armlänge: zugreifen
	if errand.hops > 0 and int(agent.hop_result) == 2 and level_ok and distance <= REACH_ARM:
		_errands.erase(errand)
		_take(agent, corpse)
		return
	var stuck: bool = bool(agent.get("parked")) or (agent.nav_agent != null and agent.nav_agent.is_navigation_finished())
	if level_ok and distance <= REACH_STUCK and stuck and errand.time > 0.5:
		_errands.erase(errand)
		_take(agent, corpse)
		return
	# Die letzten Meter geradeaus: Navigation zu Ende (Leiche neben dem Netz) oder schon nah, Linie frei
	if level_ok and errand.hops < HOP_TRIES and distance <= HOP_RANGE and (stuck and errand.time > 0.5 or distance <= 4.0) \
			and _clear_line(pos, at):
		var dir := Vector3(at.x - pos.x, 0.0, at.z - pos.z) / maxf(distance, 0.001)
		if agent.hop_to(at - dir * HOP_STOP, HOP_PACE, distance / HOP_PACE + 2.0):
			errand.hops += 1
			return
	errand.repath -= step
	if errand.repath <= 0.0:
		errand.repath = REPATH
		agent.move_to(_nav_point(at, agent))


## Freie Linie für die letzten Meter: keine Hauswand und kein Geländer zwischen Agent und Leiche (Knie- und Hüfthöhe).
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var space := _space()
	if space == null:
		return true
	for lift: float in [0.35, 0.9]:
		var query := PhysicsRayQueryParameters3D.create(Vector3(from.x, from.y + lift, from.z), Vector3(to.x, from.y + lift, to.z),
			Config.LAYER_BUILDINGS | Config.LAYER_RAILING)
		if not space.intersect_ray(query).is_empty():
			return false
	return true


## Angekommen: Waffe weg (wie hack_orders – ohne sie danach wieder zu ziehen), in die Hocke, nach REACH_DOWN zugreifen. Dazwischen kann
## viel passieren (umgeworfen, eingestiegen, neuer Befehl, Waffe gezogen, Leiche weg) – darum danach alles noch einmal prüfen.
func _take(agent, corpse) -> void:
	_taking[agent] = corpse
	if bool(agent.weapon_drawn):
		agent.weapon_drawn = false
		if _sfx != null and String(agent.weapon_name) != "":
			_sfx.play_file_at(Config.SFX_WEAPON_HOLSTER_PATH, agent.global_position, 0.05)
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _taking.has(agent) or _taking[agent] != corpse:
		return   # abgebrochen oder ersetzt
	_taking.erase(agent)
	if _agent_unable(agent) or float(agent.place_down) <= 0.0 or bool(agent.weapon_drawn):
		return
	if not _corpse_ok(corpse) or _hauled_by_other(corpse, agent):
		return
	var at := _center(corpse)
	var pos: Vector3 = agent.global_position
	if Vector2(at.x - pos.x, at.z - pos.z).length() > REACH_ARM + 0.3 or absf(at.y - pos.y) > BAND:
		return   # weggeschleudert, während er sich bückte
	drop(agent)
	_attach(agent, corpse)


func _attach(agent, corpse) -> void:
	_untrack(corpse)
	corpse.set_meta("hauled_by", agent)
	var h := Haul.new()
	h.agent = agent
	h.corpse = corpse
	h.ragdoll = _gore_api and bool(_gore.grab(corpse))
	if not h.ragdoll:
		_prepare_slide(h)
	h.hold = _grip(corpse)
	h.squat = float(agent.place_down)
	h.last_y = float(agent.global_position.y)
	_hauls[agent] = h
	agent.haul_cap = HAUL_PACE
	agent.hauling = true
	_check_witness(agent, corpse)


# ==============================================================================
#  ZIEHEN
# ==============================================================================

func _run_haul(h: Haul, delta: float) -> void:
	var agent = h.agent
	if h.thrown:
		# Nach dem Loslassen steht er noch den Rest des Ausholens und schaut der Leiche nach (die fliegt schon für sich)
		h.heave += delta
		if h.heave >= HEAVE_TIME or _agent_unable(agent):
			_hauls.erase(agent)
		else:
			_face(agent, h.target, delta)
		return
	if not is_instance_valid(agent):
		_end(h, false)
		return
	var corpse = h.corpse
	if not _corpse_ok(corpse):
		_end(h)
		return
	if _agent_unable(agent):
		_end(h, false)   # kann nicht mehr (tot, liegt, betäubt, steigt ein …): genommen, nicht losgelassen – versinkt nicht
		return
	if agent.has_method("shove_velocity") and (agent.shove_velocity() as Vector3).length() > Config.STAGGER_MAX + SHOVE_DROP:
		# Weggeschleudert (Repulsor: walker.launch, Auto: shove_away – beide setzen is_down nicht): Sonst risse er sie mit
		# HAND_SPEED hinter sich her, bis die Leine reißt. Gewöhnlicher Rückstoß bleibt bei STAGGER_MAX und behält sie.
		_end(h, false)
		return
	if bool(agent.weapon_drawn):
		_end(h)   # der Spieler zieht die Waffe: Leiche fallen lassen und kämpfen
		return
	var place_down := float(agent.place_down)
	if place_down > h.squat + 0.01:
		_end(h)   # neue Hocke (Waffe aufheben): Die Hände werden gebraucht
		return
	h.squat = place_down
	var pos: Vector3 = agent.global_position
	if absf(pos.y - h.last_y) > LEVEL_BREAK:
		_end(h)   # versetzt (Aufzug, Einsturz-Umsiedlung)
		return
	h.last_y = pos.y
	# Hält gore sie noch? Ein Schwarzes Loch oder eine Explosion nimmt sie ihm aus der Hand.
	if h.ragdoll:
		if not bool(_gore.is_grabbed(corpse)):
			_end(h, false)   # weggerissen: Deren Flug gehört der Explosion bzw. dem Loch, versinken lässt sie diese Datei nicht
			return
	elif corpse.has_meta("ragdoll"):
		_end(h, false)   # ohne Griff zur Ragdoll geworden (Explosion, Kugel): den Root nicht mehr anfassen
		return
	else:
		h.retry -= delta
		if h.retry <= 0.0:
			h.retry = RAGDOLL_RETRY
			if _gore_api and bool(_gore.grab(corpse)):
				h.ragdoll = true   # doch noch eine Ragdoll: ab jetzt lenkt gore
	var squatting := place_down > 0.0
	var standing := Vector2(agent.velocity.x, agent.velocity.z).length() < STAND_SPEED
	h.lift = move_toward(h.lift, 0.0 if squatting else 1.0, LIFT_RATE * delta)
	var throwing := h.target.is_finite()
	if throwing and not squatting:
		if not h.heaving:
			h.heaving = true
			if agent.has_method("haul_heave"):
				agent.haul_heave()   # walker: HEAVE_TIME stillstehen, Arme von hinten unten nach vorn oben schwingen
		h.heave += delta
	var s: float = float(agent.body_height) / 1.8
	var back: Vector3 = (agent.global_transform.basis.z as Vector3).normalized()
	var height := lerpf(HAND_LOW, HAND_UP, h.lift)
	var behind := HAND_BACK
	if h.heaving:
		# Die Hand folgt dem Schwung der Arme (walker._heave_weights): nach dem Ausholen nach vorn oben bis zum Loslassen
		var fling := smoothstep(HEAVE_WIND, RELEASE_AT, h.heave)
		behind = lerpf(HAND_BACK, -HEAVE_FRONT, fling)
		height += HEAVE_UP * fling
	# links = −basis.x (vorwärts ist −Z); beim Wurf schwingt die Hand zur Mitte vor
	var left: Vector3 = -(agent.global_transform.basis.x as Vector3).normalized()
	var side := HAND_SIDE * (1.0 - smoothstep(HEAVE_WIND, RELEASE_AT, h.heave) if h.heaving else 1.0)
	var hand: Vector3 = pos + back * behind + left * (side * s) + Vector3.UP * (height * s)
	var hand_vel := Vector3.ZERO
	if h.hand_prev.is_finite():
		hand_vel = ((hand - h.hand_prev) / maxf(delta, 0.0001)).limit_length(HAND_SPEED)
	h.hand_prev = hand
	if not squatting:
		if throwing:
			_face(agent, h.target, delta)
		elif h.turn > 0.0:
			# Aufgestanden: mit dem Rücken zur Leiche drehen (er hat sie vor sich gegriffen). Läuft er schon, dreht der Walker.
			h.turn -= delta
			if standing:
				var grip_now := _grip(corpse)
				_face(agent, pos + Vector3(pos.x - grip_now.x, 0.0, pos.z - grip_now.z), delta)
			else:
				h.turn = 0.0
	if h.ragdoll:
		if squatting:
			# In der Hocke liegen seine Hände an der Leiche: Anker = Kragen beim Greifen, das Seil bleibt schlaff, sie liegt still
			_gore.set_grab_anchor(corpse, h.hold, Vector3.ZERO)
		else:
			_gore.set_grab_anchor(corpse, _rope_end(h, hand, _grip(corpse)), hand_vel)
	elif not squatting:
		_slide(h, hand, delta)
	if not squatting:
		var grip := _grip(corpse)
		h.grace -= delta
		if absf(grip.y - hand.y) > LEVEL_BREAK + 0.5:
			_end(h)   # Treppe, Kante: Die Leiche ist auf einer anderen Ebene geblieben
			return
		if h.grace <= 0.0 and grip.distance_to(hand) > LEASH:
			h.leash += delta
			if h.leash >= LEASH_TIME:
				_end(h)   # hängt fest (Wand, Türrahmen, Geländer)
				return
		else:
			h.leash = 0.0
	if throwing and h.heave >= RELEASE_AT:
		_release_throw(h)
		return
	h.ripple -= delta
	if h.ripple <= 0.0 and not standing:
		h.ripple = RIPPLE_TICK
		_ripple(corpse)
	_smear(h)
	h.witness -= delta
	if h.witness <= 0.0:
		h.witness = WITNESS_TICK
		_check_witness(agent, corpse)


## Seilende, an dem gore den Kragen hält (nur GRAB_SLACK Spiel): ROPE von der Hand in Richtung Kragen. Ist der Kragen näher, ist es
## der Kragen selbst – das Seil hängt schlaff, gore zieht nicht. Beim Ausholen die Hand selbst: Er reißt die Leiche mit hoch.
func _rope_end(h: Haul, hand: Vector3, grip: Vector3) -> Vector3:
	if h.heaving:
		return hand
	var d := grip - hand
	var length := d.length()
	if length <= ROPE:
		return grip
	return hand + d * (ROPE / length)


## Ziehen beenden: Die Leiche fällt an Ort und Stelle (gore lässt die Ragdoll los, sie backt ein, sobald sie still liegt), der Agent
## darf wieder normal laufen. Die Waffe bleibt weggesteckt. sink: Hat der SPIELER losgelassen (Klick, Waffe ziehen, Bücken, Leine,
## Ebene), wird sie aufs Wasser hin beobachtet; wurde sie ihm genommen (Zieher tot oder weggeschleudert, Explosion, Loch), nicht.
func _end(h: Haul, sink := true) -> void:
	_hauls.erase(h.agent)
	var corpse = h.corpse
	if is_instance_valid(corpse):
		if _hauler(corpse) == h.agent:
			corpse.remove_meta("hauled_by")
		# Immer release(): Es nimmt auch den Merker "hauled" weg, den grab() im Ersatzweg gesetzt hat. Hat eine Explosion oder ein
		# Schwarzes Loch die Leiche schon weggerissen, lässt gore deren Flug unangetastet.
		if _gore_api:
			_gore.release(corpse)
		if sink and _corpse_ok(corpse):
			_track(corpse, corpse.has_meta("ragdoll"))
	_free_agent(h.agent)


func _free_agent(agent) -> void:
	if is_instance_valid(agent):
		agent.haul_cap = INF
		agent.hauling = false


## Agent im Stand zu point drehen. Nur im Stand: Beim Laufen dreht _on_velocity_computed nach der Laufrichtung, und combat setzt
## facing_override bei weggesteckter Waffe jedes Bild auf false – die Drehung hier bleibt also stehen.
func _face(agent, point: Vector3, delta: float) -> void:
	var pos: Vector3 = agent.global_position
	var d := Vector2(point.x - pos.x, point.z - pos.z)
	if d.length() < 0.05:
		return
	var want := atan2(-d.x, -d.y)
	agent.rotation.y = lerp_angle(float(agent.rotation.y), want, 1.0 - exp(-FACE_RATE * delta))


# ==============================================================================
#  OHNE RAGDOLL: den liegenden Root selbst schieben
# ==============================================================================

func _prepare_slide(h: Haul) -> void:
	var corpse = h.corpse
	var xf: Transform3D = corpse.global_transform
	h.grip_local = xf.affine_inverse() * _grip(corpse)
	var ground := _ground_y(xf.origin, xf.origin.y, xf.origin.y)
	h.root_lift = clampf(xf.origin.y - ground, 0.0, 0.3)


## Kragen höchstens ROPE (waagerecht) hinter der Hand, Kopf zur Hand gedreht (lokal +Y ist bei jedem liegenden Körper die Kopfrichtung,
## walker._lie_dead wie gore._bake), Höhe vom Boden darunter. Steht eine Wand zwischen Hand und Kragen, bleibt der Körper hängen –
## dann zählt die Leine wie bei der Ragdoll.
func _slide(h: Haul, hand: Vector3, delta: float) -> void:
	var corpse = h.corpse
	var xf: Transform3D = corpse.global_transform
	var grip: Vector3 = xf * h.grip_local
	var to := Vector2(grip.x - hand.x, grip.z - hand.z)
	var length := to.length()
	if length <= ROPE or length < 0.001:
		return
	var goal := Vector2(hand.x, hand.z) + to / length * ROPE
	var basis := xf.basis
	var head := Vector3(basis.y.x, 0.0, basis.y.z)
	if head.length() > 0.2:
		var angle := head.signed_angle_to(Vector3(-to.x, 0.0, -to.y), Vector3.UP)
		var limit := SLIDE_TURN * delta
		basis = Basis(Vector3.UP, clampf(angle, -limit, limit)) * basis
	var offset: Vector3 = basis * h.grip_local
	var origin := Vector3(goal.x - offset.x, xf.origin.y, goal.y - offset.z)
	var move := Vector2(origin.x - xf.origin.x, origin.z - xf.origin.z)
	if move.length() > SLIDE_STEP:
		move = move.normalized() * SLIDE_STEP
		origin = Vector3(xf.origin.x + move.x, xf.origin.y, xf.origin.z + move.y)
	var top := maxf(float(h.agent.global_position.y), xf.origin.y)
	origin.y = _ground_y(origin, top, xf.origin.y) + h.root_lift
	var space := _space()
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(hand, origin + offset + Vector3.UP * 0.25, Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			return
	corpse.global_transform = Transform3D(basis, origin)


# ==============================================================================
#  WERFEN
# ==============================================================================

## Loslassen mit Wurfparabel zum Ziel: Weite D (ab Körpermitte, geklemmt), Flugzeit T = 0,55 + 0,05·D, waagerecht D/T, senkrecht so,
## dass sie nach T auf der Höhe des Ziels landet (Boden unter dem Mauspunkt, combat._ground_at): mit Ragdoll die Körpermitte als
## liegende Hüfte LIE_Y darüber, ohne Ragdoll der Prüfpunkt FLY_PAD über dem Root (dort setzt _fly ihn ab). gore bekommt dieselbe
## Fallhöhe für seine Flugzeit ohne Dämpfung.
func _release_throw(h: Haul) -> void:
	var agent = h.agent
	var corpse = h.corpse
	h.thrown = true
	if _hauler(corpse) == agent:
		corpse.remove_meta("hauled_by")
	_free_agent(agent)
	var from := _center(corpse)
	var flat := Vector3(h.target.x - from.x, 0.0, h.target.z - from.z)
	var distance := flat.length()
	var dir := Vector3.ZERO
	if distance > 0.1:
		dir = flat / distance
	else:
		var forward: Vector3 = -(agent.global_transform.basis.z as Vector3)
		dir = Vector3(forward.x, 0.0, forward.z).normalized()
	var reach := clampf(distance, THROW_MIN, THROW_MAX)
	var t := THROW_T0 + THROW_T_PER_M * reach
	var active: bool = h.ragdoll and _gore != null and bool(_gore.is_grabbed(corpse))
	# Echte Fallhöhe statt fester 0,6 m: Vom Deck 2 m über dem Kanal flöge sie sonst bis 1,7 m über das Ziel hinaus, auf den
	# Teichkern (0,36 m über der Straße) zu kurz.
	var drop_y: float = from.y - (h.target.y + LIE_Y) if active \
		else float(corpse.global_position.y) + FLY_PAD - h.target.y
	drop_y = clampf(drop_y, -THROW_RISE_MAX, THROW_FALL_MAX)
	var vel := dir * (reach / t) + Vector3.UP * (0.5 * THROW_GRAVITY * t - drop_y / t)
	if active:
		_gore.release(corpse, vel, drop_y)
		_track(corpse, true)
	else:
		if _gore_api:
			_gore.release(corpse)   # nur den Merker "hauled" weg (Ersatzweg)
		_track(corpse, false, vel)


# ==============================================================================
#  WASSER: beobachten, untergehen
# ==============================================================================

## Losgelassene Leiche beobachten. vel endlich = ohne Ragdoll geworfen (Parabel des Roots).
func _track(corpse, ragdoll: bool, vel := Vector3.INF) -> void:
	_untrack(corpse)
	var loose := Loose.new()
	loose.corpse = corpse
	loose.ragdoll = ragdoll
	if vel.is_finite():
		loose.flying = true
		loose.vel = vel
	_loose.append(loose)


func _untrack(corpse) -> void:
	for i in range(_loose.size() - 1, -1, -1):
		if _loose[i].corpse == corpse:
			_loose.remove_at(i)


## true = Beobachtung zu Ende (versunken, auf dem Trockenen liegen geblieben, weg, wieder gegriffen).
func _run_loose(loose: Loose, delta: float) -> bool:
	var corpse = loose.corpse
	if not _corpse_ok(corpse) or corpse.has_meta("hauled_by"):
		return true
	loose.time += delta
	if loose.flying:
		_fly(loose, delta)
	if loose.time >= SINK_ARM:
		var p := _center(corpse)
		var surface: float = Water.surface_at(p)
		if not is_nan(surface) and p.y <= surface + SINK_MARGIN and not _in_house(p):
			_sink(corpse, surface)
			return true
	if loose.time >= TRACK_TIME:
		return true
	if loose.time >= SETTLE_ARM:
		if loose.ragdoll:
			return not corpse.has_meta("ragdoll")   # eingebacken: liegt still auf dem Trockenen
		return not loose.flying
	return false


## Wurf ohne Ragdoll: Parabel des Roots mit Strahlprüfung (black_holes._update_flung). An der Wand abprallen, am Boden liegen bleiben.
func _fly(loose: Loose, delta: float) -> void:
	var corpse = loose.corpse
	if corpse.has_meta("ragdoll"):
		loose.flying = false   # inzwischen Ragdoll (Explosion): gore übernimmt, den Root nicht mehr anfassen
		loose.ragdoll = true
		return
	var xf: Transform3D = corpse.global_transform
	var v := loose.vel
	v.y -= THROW_GRAVITY * delta
	var mid := xf.origin + Vector3.UP * FLY_PAD
	var next := mid + v * delta
	var space := _space()
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, next,
			Config.LAYER_GROUND | Config.LAYER_BUILDINGS))
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"]
			if normal.y < 0.55 and loose.time < FLY_TIMEOUT:
				loose.vel = v.bounce(normal) * 0.35   # Wand: abprallen und weiterfallen
				return
			var point: Vector3 = hit["position"]
			corpse.global_transform = Transform3D(xf.basis, point)
			loose.flying = false
			return
	if loose.time >= FLY_TIMEOUT:
		var land := xf.origin
		land.y = _ground_y(land, land.y, land.y)
		corpse.global_transform = Transform3D(xf.basis, land)
		loose.flying = false
		return
	loose.vel = v
	corpse.global_transform = Transform3D(xf.basis, next - Vector3.UP * FLY_PAD)


## Untergehen. Sofort aus crowd.corpses (Zeugen, Müllwagen, Explosionen, Kugeln, Schwarze Löcher greifen nur dort), einbacken ohne
## Blutspur, Spritzer – dann zieht _run_sink sie unter die Platte und nimmt sie aus der Welt.
func _sink(corpse, surface: float) -> void:
	_crowd.corpses.erase(corpse)
	corpse.set_meta("sunk", true)
	if corpse.has_meta("hauled_by"):
		corpse.remove_meta("hauled_by")
	if _gore != null and _gore.has_method("settle"):
		_gore.settle(corpse)
	var p := _center(corpse)
	var at := Vector3(p.x, surface, p.z)
	if Water.current != null:
		Water.current.splash(at, SPLASH_STRENGTH)
	if not Water.is_water(at) and _combat != null:
		Fx.ring(_combat, at - Vector3.UP * 0.08, 0.3, 1.8, POND_RING_COLOR, 1.1, 0.12)   # Teich: kein Ring im Shader
	var impacts = _combat.get("impacts") if _combat != null else null
	if impacts != null:
		# Drei Tropfenfontänen, weiter auseinander als impacts.MERGE_DISTANCE (sonst legt es sie zu einer zusammen)
		for offset: Vector3 in [Vector3(0.5, 0.0, 0.0), Vector3(-0.3, 0.0, 0.45), Vector3(0.0, 0.0, -0.55)]:
			impacts.bullet(at + offset, Vector3.UP, Vector3.DOWN, Impacts.WATER)
	var xf: Transform3D = corpse.global_transform
	_sinking.append({"corpse": corpse, "t": 0.0, "origin": xf.origin, "basis": xf.basis, "at": at,
		"roll": SINK_ROLL * (1.0 if randf() < 0.5 else -1.0), "bubble": BUBBLE_TICK})


## true = fertig (unten, versteckt, aus der Welt).
func _run_sink(sink: Dictionary, delta: float) -> bool:
	var corpse = sink["corpse"]
	if not is_instance_valid(corpse):
		return true
	var t: float = float(sink["t"]) + delta
	sink["t"] = t
	var k := clampf(t / SINK_TIME, 0.0, 1.0)
	var basis0: Basis = sink["basis"]
	var axis := basis0.y.normalized()
	if axis.length_squared() < 0.5:
		axis = Vector3.RIGHT
	var basis := Basis(axis, float(sink["roll"]) * k) * basis0
	var origin: Vector3 = sink["origin"]
	corpse.global_transform = Transform3D(basis, origin + Vector3.DOWN * (SINK_DEPTH * k * k))   # erst langsam, dann weg
	var bubble: float = float(sink["bubble"]) - delta
	if bubble <= 0.0 and k < 0.85:
		bubble = BUBBLE_TICK
		if Water.current != null:
			Water.current.splash(sink["at"], BUBBLE_STRENGTH)
	sink["bubble"] = bubble
	if k < 1.0:
		return false
	corpse.visible = false
	if _crowd != null and _crowd.has_method("remove_person"):
		_crowd.remove_person(corpse)
	else:
		corpse.queue_free()
	return true


## BLUTSPUR der geschleiften Leiche (siehe SMEAR_STEP). Boden = Fußhöhe des Agenten: Er geht auf derselben Etage wie die Leiche –
## Terrain.ground_at kennte nur die Straße, nicht den Boden eines Obergeschosses.
func _smear(h: Haul) -> void:
	if _gore == null or not is_instance_valid(_gore) or not (_gore is Node3D):
		return
	var corpse = h.corpse
	var agent = h.agent
	var center := _center(corpse)
	var floor_y: float = (agent as Node3D).global_position.y
	if center.y - floor_y > SMEAR_LIFT or not is_nan(Water.surface_at(center)):
		h.smear_from = Vector3.INF   # in der Luft oder im Wasser: keine Spur, danach neu ansetzen
		return
	var at := Vector3(center.x, floor_y, center.z)
	var age := 0.0
	if corpse.has_meta("died_ms"):
		age = float(Time.get_ticks_msec() - int(corpse.get_meta("died_ms"))) / 1000.0
	var old := clampf(age / SMEAR_FADE, 0.0, 1.0)
	if not h.smear_from.is_finite() or absf(at.y - h.smear_from.y) > SMEAR_STEP_Y:
		h.smear_from = at
		h.smear_len = randf_range(SMEAR_STEP_MIN, SMEAR_STEP_MAX)
		return
	var moved := Vector2(at.x - h.smear_from.x, at.z - h.smear_from.z).length()
	# Halt: Liegt die Leiche eine Weile still (Bewegung je Tick, nicht seit dem Abschnittsanfang), sickert unter ihr ein Fleck
	# (einmal je Halt)
	var tick_move := at.distance_to(h.smear_last) if h.smear_last.is_finite() else 1.0
	h.smear_last = at
	if tick_move < 0.01:
		h.smear_still += get_physics_process_delta_time()
		if h.smear_still >= SMEAR_REST and not h.smear_rested:
			h.smear_rested = true
			for i in 2 + int(randf() * 2.0 * (1.0 - old)):
				Marks.blood_trail_drop(_gore, at + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25)), floor_y)
	else:
		h.smear_still = 0.0
		h.smear_rested = false
	if moved < h.smear_len:
		return
	var dir := Vector3(at.x - h.smear_from.x, 0.0, at.z - h.smear_from.z) / moved
	var side := Vector3(-dir.z, 0.0, dir.x)
	var end := at + side * randf_range(-SMEAR_WOBBLE, SMEAR_WOBBLE)   # das Ende pendelt: die Leiche schlingert
	var gap := not h.smear_gap and randf() < lerpf(SMEAR_GAP.x, SMEAR_GAP.y, old)
	if not gap:
		var width := lerpf(SMEAR_WIDTH_FRESH, SMEAR_WIDTH_OLD, old) * randf_range(SMEAR_WIDTH_VAR.x, SMEAR_WIDTH_VAR.y)
		# Leicht überlappend ansetzen, damit die Stücke ineinanderlaufen statt Kante an Kante
		Marks.blood_smear(_gore, h.smear_from - dir * 0.08, end, width)
		if randf() < SMEAR_LEG:
			var leg := side * randf_range(0.18, 0.3) * (1.0 if randf() < 0.5 else -1.0)
			Marks.blood_smear(_gore, h.smear_from + leg, end + leg * randf_range(0.6, 1.2), width * randf_range(0.3, 0.5))
		if randf() < SMEAR_DROPS * (1.0 - 0.5 * old):
			for i in randi_range(1, 3):
				var t := randf()
				var p := h.smear_from.lerp(end, t) + side * randf_range(-0.35, 0.35)
				Marks.blood_trail_drop(_gore, p, floor_y)
	h.smear_gap = gap
	h.smear_from = end
	h.smear_len = randf_range(SMEAR_STEP_MIN, SMEAR_STEP_MAX)


## Wellenringe hinter der gezogenen Leiche, wenn sie durch Wasser schleift (water.gd tritt Ringe nur für Lebende).
func _ripple(corpse) -> void:
	if Water.current == null:
		return
	var p := _center(corpse)
	if not is_nan(Water.surface_at(p)):
		Water.current.splash(p, RIPPLE_STRENGTH)


# ==============================================================================
#  ZEUGEN
# ==============================================================================

## Sieht jemand den Agenten mit der Leiche? Erster Augenzeuge nach vision.gd (Kegel, Reichweite, im Haus nur nah, Hauswände). Täter und
## Leiche zählen nicht. Ein Polizist als Zeuge wiegt schwerer (notoriety.seen_hauling).
func _check_witness(agent, corpse) -> void:
	if _notoriety == null or _crowd == null or not is_instance_valid(agent):
		return
	var space := _space()
	if space == null:
		return
	var exclude: Array = [agent]
	if is_instance_valid(corpse):
		exclude.append(corpse)
	var witness = Vision.first_witness(_crowd.awake, agent.presence_point(), Config.VISION_RANGE, space, _interiors, agent,
		exclude)
	if witness != null and _notoriety.has_method("seen_hauling"):
		_notoriety.seen_hauling(agent, witness.get("role") == Config.ROLE_POLICE)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Kann der Agent nicht (mehr) ziehen oder greifen? Wie persuade_orders._agent_unable, dazu die Aufzugsfahrt.
func _agent_unable(agent) -> bool:
	if agent == null or not is_instance_valid(agent) or agent.is_dead or not agent.is_alive() or agent.is_down:
		return true
	if agent.in_vehicle != null or agent.boarding != null or agent.displaced or agent.is_psycho():
		return true
	return _interiors != null and _interiors.is_riding(agent)


## Ist das noch eine Leiche, die man ziehen kann (gültig, in der Welt, in crowd.corpses, nicht zerfallend oder versunken)?
func _corpse_ok(corpse) -> bool:
	if corpse == null or not is_instance_valid(corpse) or not corpse.is_inside_tree():
		return false
	if corpse.has_meta("dissolving") or corpse.has_meta("sunk"):
		return false
	return _crowd != null and _crowd.corpses.has(corpse)


## Steht hier ein begehbares Haus? Gemaltes Wasser bleibt unter einem Erdgeschoss Wasser (surface_paint überspringt dort nur das
## Netz) – im Hausflur versinkt keine Leiche.
func _in_house(p: Vector3) -> bool:
	return _interiors != null and _interiors.has_method("building_at") and _interiors.building_at(p) != null


## Zieht ein ANDERER Agent sie gerade?
## Wer zieht diese Leiche (Meta "hauled_by") – null, wenn niemand. NICHT get_meta(name, null): Godot unterscheidet den Standardwert
## null nicht von „kein Standardwert“ und meldet bei fehlender Meta jedes Mal einen Fehler.
static func _hauler(corpse):
	return corpse.get_meta("hauled_by") if corpse.has_meta("hauled_by") else null


func _hauled_by_other(corpse, agent) -> bool:
	var hauler = _hauler(corpse)
	return hauler != null and hauler != agent and is_instance_valid(hauler) and _hauls.has(hauler)


## Wer holt die Leiche? Der nächste ausgewählte Agent, der kann – wer schon eine zieht, nur, wenn sonst keiner frei ist.
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls; null = Auswahl des lokalen Trupps.
func _pick_agent(corpse, agents = null):
	var at := _center(corpse)
	var best = null
	var best_score := INF
	for agent in (agents if agents != null else _squad.selected_agents()):
		if _agent_unable(agent):
			continue
		var score: float = (agent.global_position as Vector3).distance_to(at)
		if is_hauling(agent):
			score += HAULING_PENALTY
		if score < best_score:
			best_score = score
			best = agent
	return best


## Spieler eines Befehls (Doppelklick-Sperre je Spieler): Besitzer seines ersten Agenten; ohne Agenten der lokale Spieler 1.
static func _player_of(agents) -> int:
	if agents != null and not agents.is_empty() and is_instance_valid(agents[0]) and agents[0].get("owner_player") != null:
		return int(agents[0].owner_player)
	return 1


## Körpermitte (gore.body_center: Rumpf der Ragdoll, sonst der Hüft-Pivot des Rigs).
func _center(corpse) -> Vector3:
	if _gore_api:
		return _gore.body_center(corpse)
	var rig: Dictionary = corpse.rig
	var upper = rig.get("upper")
	if upper is Node3D and is_instance_valid(upper):
		return (upper as Node3D).global_position
	return (corpse.global_position as Vector3) + Vector3.UP * 0.3


## Kragen der Leiche, an dem das Seil hängt: gore.grip_point (derselbe Punkt, an dem gore zieht), ohne gore selbst gerechnet.
func _grip(corpse) -> Vector3:
	if _gore_api:
		return _gore.grip_point(corpse)
	return _collar(corpse)


## Kragen ohne gore: über dem Hüft-Pivot des Rumpfs entlang seiner Achse.
func _collar(corpse) -> Vector3:
	var rig: Dictionary = corpse.rig
	var upper = rig.get("upper")
	if upper is Node3D and is_instance_valid(upper):
		var s: float = float(corpse.body_height) / 1.8
		return (upper as Node3D).global_transform * Vector3(0.0, COLLAR * s, 0.0)
	return _center(corpse)


## Laufziel zur Leiche. Steht der Agent in einem Obergeschoss oder auf dem Dach und liegt sie auf seiner Ebene, genau dorthin: Seine
## Etagenkarte rastet den Punkt selbst ein. Die Stadt-Navigation (closest_point) kennt keine Etage und lieferte den Gehweg vor dem
## Haus – er liefe an die Außenwand und griffe nie zu (dieselbe Regel wie weapon_drops._walk_target, Nutzer 2026-10-12).
func _nav_point(at: Vector3, agent = null) -> Vector3:
	if is_instance_valid(agent) and _interiors != null and _interiors.has_method("floor_of") \
			and int(_interiors.floor_of(agent)) > 0 and absf(at.y - float(agent.global_position.y)) < BAND:
		return at
	return _navigation.closest_point(at) if _navigation != null else at


## Bodenhöhe unter at: Strahl von top + 1 m nach unten (Boden, Gehweg, Etagenplatte), sonst Gelände, sonst fallback.
func _ground_y(at: Vector3, top: float, fallback: float) -> float:
	var space := _space()
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, top + 1.0, at.z), Vector3(at.x, top - 2.5, at.z),
			Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			return float((hit["position"] as Vector3).y)
	if Terrain.active:
		return Terrain.ground_at(at.x, at.z)
	return fallback


func _space() -> PhysicsDirectSpaceState3D:
	if _combat == null or not is_instance_valid(_combat) or not _combat.is_inside_tree():
		return null
	return _combat.get_world_3d().direct_space_state
