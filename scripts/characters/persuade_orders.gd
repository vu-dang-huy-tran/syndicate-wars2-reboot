extends Node
## persuade_orders.gd – Bekehren im Nahkontakt: Ein Rechtsklick mit dem Persuadertron auf eine Person schickt
## EINEN ausgewählten Agenten zu ihr hin. Erst wenn er dicht vor ihr steht (REACH, rund zwei Meter), springt
## der Funke über – combat.persuade_now spielt die Bekehrung ab, und die Person läuft danach mit dem Trupp.
##
## WARUM KEIN FERNSCHUSS MEHR: Bis 2026-09-25 war der Persuadertron eine Strahlwaffe mit 12 bzw. 16 m
## Reichweite und lief durch combat._update_firing wie jede Kugel. Damit hing an jedem Klick das ganze
## Schussgefolge: Magazin, Nachladen, _alarm im Umkreis von 16 m (JEDER unbewaffnete Passant rannte weg, auch
## das Ziel selbst – noch bevor der Strahl ankam), shots_fired samt Fahndungspunkten. Und gehalten feuerte die
## ganze Auswahl auf denselben Punkt, die Uzis mit. Im Original geht der Agent hin und legt dem Menschen die
## Hand auf – genau das Bild will der Spieler. Deshalb ist Bekehren jetzt ein LAUFAUFTRAG wie das Aufheben
## einer Waffe (weapon_drops.gd, Errand) und kein Schuss.
##
## WER GEHT: der nächste ausgewählte Agent zu Fuß, der einen Persuadertron trägt (gezogen oder nicht – der
## Auftrag zieht ihn selbst, aber erst auf den letzten Metern, siehe DRAW_AT). Ein Agent, der schon unterwegs ist, wird nur genommen, wenn alle anderen auch
## unterwegs sind: So kann man mit zwei Persuadertron-Agenten zwei Leute nacheinander anklicken, und beide
## laufen los, statt dass der Nähere seinen ersten Auftrag fallen lässt.
##
## TAKT: Nur solange es Aufträge gibt, und nur alle TICK Sekunden. Das Laufziel wird alle REPATH Sekunden
## neu gesetzt – ein einmaliges move_to geht verloren, sobald irgendetwas anderes den Agenten anfasst
## (weapon_drops hat das gemessen), und das Ziel läuft ja selbst weiter. KEIN closest_point je Takt: Die
## Abfrage kostet rund 0,7 ms, und eine Person steht ohnehin auf dem NavMesh – ihr Fußpunkt IST ein
## gültiges Laufziel.
##
## ABGEBROCHEN wird der Auftrag durch jeden Linksklick der Auswahl (main.gd ruft cancel_for_selection), wenn
## der Agent stirbt, liegt, einsteigt oder die Waffe wechselt bzw. wegsteckt, und wenn das Ziel stirbt,
## verschwindet, einsteigt, schon jemandem folgt, zu weit weg ist, auf eine andere Etage wechselt oder der
## Agent nach TIMEOUT Sekunden immer noch nicht dran ist.
##
## CLONE SHIELD: clone_orders.gd erbt diesen Ablauf und tauscht nur die Haken aus (_carries, _check, _arrive,
## _refuse, _mark_color) – Hinlaufen, Nachführen und Abbrechen sind für beide Geräte dieselben.
## HQ-RADAR: hack_orders.gd erbt Aufbau, Banner, Abbruch per Linksklick und _free_agent, hat aber einen eigenen Weg
## (Aufzug aufs Dach) und braucht kein Gerät.
##
## BEFEHLE STATT AUSWAHL (Multiplayer Stufe 0, 2026-11-17): Wer einen Auftrag annimmt, steht im Befehl – request(target, agents),
## cancel_for(agents), _candidates(agents); die Unterklassen (clone/dissolve/hack/power) ebenso. Die Ausführer lesen agent.selected
## nicht mehr. agents = null ist die HÜLLE für Altaufrufer und die Zielanzeige (target_info: hack_state, action_for, cover_for): Sie
## liest die Auswahl des lokalen Trupps genau wie bisher (_pool/_picked). Gruppenfragen, die bisher combat über die Auswahl
## beantwortete (selection_has_gun, _selection_has_dissolver, _shooters_drawn), rechnen _group_has_gun/_group_has_dissolver bzw.
## power_orders._shooting hier selbst über die Agenten – mit derselben Regel. Regeln für einen bestimmten Agenten (Zeugen,
## verbündetes HQ) nehmen die Fraktion SEINES Trupps (Squads.faction_of, _side_of); für Spieler 1 ist das PlayerFaction.current.

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Squads = preload("res://scripts/net/squads.gd")

const TICK := 0.12            # so oft wird nachgeführt und die Ankunft geprüft
const REPATH := 0.5           # so oft wird das Laufziel neu gesetzt (die Person läuft weiter)
## So nah muss der Agent heran: waagerecht gemessen, dazu höchstens REACH_HEIGHT Höhenunterschied (sonst
## bekehrte er durch die Decke hindurch jemanden auf der Etage darunter).
const REACH := 1.9
const REACH_HEIGHT := 1.5
## Kommt die Navigation nicht näher heran (Person steht zwischen Möbeln, am Bordstein, im Gedränge), reicht
## das hier – aber nur, wenn der Agent wirklich steht und der Auftrag schon eine Weile läuft. Sonst zählte
## gleich der erste Takt als „steckt fest“, bevor der Weg überhaupt berechnet ist.
const REACH_STUCK := 4.0
const STUCK_GRACE := 0.5
const LOST := 80.0            # so weit weg gilt das Ziel als verloren (wie follow_orders.LOST)
## Ziel auf einer anderen Etage: Dorthin führt kein Laufweg, nur der Aufzug. Eine Treppe oder ein Podest
## hebt die Person aber kurz an – erst wenn der Unterschied FLOOR_GRACE Sekunden anhält, ist sie wirklich weg.
const FLOOR_TOLERANCE := 2.5
const FLOOR_GRACE := 2.0
const TIMEOUT := 25.0         # länger läuft niemand hinter einem Menschen her
## ERST AUF DEN LETZTEN METERN ZIEHEN (seit 2026-09-26): Persuadertron und Clone Shield gelten jetzt als Waffe
## (bystanders.looks_like_weapon) – offen getragen jagen sie Passanten in die Flucht und rufen die Polizei auf den
## Plan. Zöge der Agent das Gerät schon beim Befehl, rennte gerade die Person davon, zu der er will. Also geht er mit
## weggestecktem Gerät hin und nimmt es erst so nah heraus in die Hand. Hatte der Spieler es schon gezogen, bleibt es.
const DRAW_AT := 3.5
## Markierung unter dem Ziel: ein eisblauer Ring, der sich zusammenzieht – „erfasst“. Er pulst beim Befehl und
## danach alle MARK_EVERY Sekunden, damit man im Gewühl sieht, WEN der Agent gerade holen geht. Ein Ring ist
## ein Knoten mit Tween (Fx.ring), also praktisch kostenlos.
const MARK_COLOR := Color(0.45, 0.75, 1.0)
const MARK_EVERY := 1.6
const REFUSE_COLOR := Color(1.0, 0.55, 0.25)


## Ein Agent, der zu einer Person unterwegs ist, um sie zu bekehren.
class Order:
	var agent
	var target: Node3D
	var time := 0.0        # seit wann der Auftrag läuft
	var repath := 0.0      # Restzeit bis zum nächsten move_to
	var off_floor := 0.0   # so lange steht das Ziel schon auf einer anderen Etage
	var mark := 0.0        # Restzeit bis zum nächsten Markierungspuls
	## Das Gerät ist für diesen Auftrag in der Hand: schon beim Befehl gezogen oder von DRAW_AT an. Erst DANACH
	## heißt „weggesteckt“ „lass es“ – vorher ist es nur noch nicht draußen.
	var drawn := false


## Optional, von main.gd nachgereicht: Wer bekehren geht, lässt alles andere fallen – sonst überschrieben sich
## die Laufziele im Takt gegenseitig (Verfolgen alle 0,35 s, Aufheben alle 0,6 s, Einsteigen jedes Bild).
var follow_orders
var weapon_drops
var vehicle_control
var sfx
## hack_orders.gd (main.gd reicht es nach, darf fehlen): Wer bekehren, klonen oder zustoßen geht, lässt einen
## laufenden Hack fallen (_free_agent). Bei hack_orders selbst bleibt das Feld leer.
var hack_orders

var _squad
var _combat
var _navigation
var _banner
var _orders: Array[Order] = []
var _since := 0.0


func _init() -> void:
	name = "PersuadeOrders"


## banner = hud.notoriety_banner (post(text, color)), darf null sein.
func setup(squad, combat, navigation, banner) -> void:
	_squad = squad
	_combat = combat
	_navigation = navigation
	_banner = banner


## Trägt dieser Agent gerade einen Persuadertron (egal welchen)? WeaponStats.of("") liefert die Uzi – die leere
## Hand muss deshalb vorher abgefangen werden.
static func is_persuader(agent) -> bool:
	if agent == null or not is_instance_valid(agent):
		return false
	var weapon: String = agent.weapon_name
	return weapon != "" and String(WeaponStats.of(weapon).get("kind", "")) == "persuade"


## Rechtsklick auf eine Person (combat.set_trigger). true heißt: Der Klick ist erledigt – dann schießt auch
## kein anderer ausgewählter Agent auf sie, denn die will man ja bekehren und nicht umlegen.
## false heißt: Hier gibt es nichts zu bekehren, der Klick läuft als gewöhnlicher Schuss weiter. Das gilt
## bewusst für "hard" (Polizei, Miliz, Church, fremde Agenten ohne Persuadertron 2) und "full" (Gefolge voll),
## sobald noch eine echte Waffe in der Auswahl ist: Bekehrt wird dann ohnehin niemand, und wer außer dem
## Persuadertron noch Uzis dabeihat, will eben schießen. Nur ohne solche Waffe sagt das Banner, warum der
## Persuadertron nicht greift (siehe _refuse).
## agents (Multiplayer Stufe 0): die Agenten des Befehls (combat: Abzug-Gruppe des Spielers); null = Auswahl des lokalen Trupps.
func request(target: Node3D, agents = null) -> bool:
	if target == null or not is_instance_valid(target) or _squad == null or _combat == null:
		return false
	var candidates := _candidates(agents)
	if candidates.is_empty():
		return false
	# Schon jemand zu dieser Person unterwegs? Dann bleibt es dabei – ein zweiter Agent brächte nichts, und
	# der Klick soll trotzdem nicht als Schuss durchgehen.
	for order in _orders:
		if order.target == target:
			_mark(target)
			return true
	var reason := ""
	var best = null
	var best_free = null
	var best_d := INF
	var best_free_d := INF
	for agent in candidates:
		var why: String = _check(agent, target)
		if why != "":
			# Alle Gründe außer "hard" hängen am ZIEL und sind für jeden Agenten gleich. "hard" hängt am
			# Gerät: Trägt ein anderer den Persuadertron 2, geht eben der. Gemeldet wird deshalb ein
			# Zielgrund vor "hard" – "Gefolgschaft voll" ist die ehrlichere Auskunft.
			if reason == "" or reason == "hard":
				reason = why
			continue
		var d: float = agent.global_position.distance_to(target.global_position)
		if d < best_d:
			best_d = d
			best = agent
		if not has_order(agent) and d < best_free_d:
			best_free_d = d
			best_free = agent
	if best == null:
		return _refuse(reason, agents)
	var agent = best_free if best_free != null else best
	cancel(agent)          # ein neues Ziel löst das alte ab
	_free_agent(agent)
	var order := Order.new()
	order.agent = agent
	order.target = target
	order.mark = MARK_EVERY
	order.drawn = agent.weapon_drawn
	_orders.append(order)
	agent.move_to(target.global_position)
	order.repath = REPATH
	_mark(target)
	_go_there(agent)   # Multiplayer Stufe 3 (2026-11-18): Rückmelde-Ton an den Besitzer des Agenten
	# Steht er schon daneben, gleich bekehren – nicht erst im nächsten Takt, sonst läge zwischen Klick und
	# Funke eine spürbare Pause, obwohl der Agent sich gar nicht bewegen muss.
	_update(order, 0.0)
	return true


## Jeder Linksklick der Auswahl hebt ihre Aufträge auf (main.gd, wie follow_orders). Multiplayer Stufe 0 (2026-11-17): die Agenten
## kommen aus dem Befehl (verbs_world, Präambel jedes Klicks).
func cancel_for(agents: Array) -> void:
	if _squad == null:
		return
	for agent in agents:
		cancel(agent)


## Hülle für Altaufrufer: die Auswahl des lokalen Trupps.
func cancel_for_selection() -> void:
	if _squad == null:
		return
	cancel_for(_squad.selected_agents())


func cancel(agent) -> void:
	for order in _orders.duplicate():
		if order.agent == agent:
			_orders.erase(order)


func has_order(agent) -> bool:
	for order in _orders:
		if order.agent == agent:
			return true
	return false


## Zu wem ist dieser Agent unterwegs? null, wenn zu niemandem. combat.gd dreht ihn damit zum Ziel statt zur Maus.
func target_of(agent):
	for order in _orders:
		if order.agent == agent:
			return order.target if is_instance_valid(order.target) else null
	return null


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if _orders.is_empty():
		_since = 0.0
		return
	_since += delta
	if _since < TICK:
		return
	var step := _since
	_since = 0.0
	for order in _orders.duplicate():
		_update(order, step)


func _update(order: Order, step: float) -> void:
	if not _orders.has(order):
		return
	var agent = order.agent
	if _agent_unable(agent):
		_orders.erase(order)   # tot, liegt, im Wagen: Die Bewegung gehört jetzt dem, der ihn dorthin gebracht hat
		return
	if not _carries(agent) or (order.drawn and not agent.weapon_drawn):
		# Weggesteckt oder gewechselt: Das ist ein Befehl des Spielers, und der heißt „lass es“. Er bleibt stehen,
		# wo er ist – ohne move_to liefe er zum zuletzt nachgeführten Fußpunkt der Person weiter (walker.move_to
		# setzt nur das Ziel) und käme dort womöglich mit der neuen Waffe in der Hand an.
		_orders.erase(order)
		agent.move_to(agent.global_position)
		return
	# Erst prüfen, dann in eine typisierte Variable: Eine schon freigegebene Figur in eine Node3D-Variable zu
	# legen, bricht in Godot mit „previously freed instance“ ab.
	if _target_gone(order, agent):
		_orders.erase(order)
		agent.move_to(agent.global_position)   # Ziel weg: stehen bleiben statt ins Leere weiterzulaufen
		return
	var target := order.target
	order.time += step
	if order.time > TIMEOUT:
		_orders.erase(order)
		agent.move_to(agent.global_position)
		return
	var to: Vector3 = target.global_position - agent.global_position
	var flat := Vector2(to.x, to.z).length()
	var dy := _band_gap(target.global_position, agent.global_position)   # am Hang: über dem Boden gemessen
	if dy > FLOOR_TOLERANCE:
		order.off_floor += step
		if order.off_floor > FLOOR_GRACE:
			_orders.erase(order)
			agent.move_to(agent.global_position)
		return
	order.off_floor = 0.0
	if not order.drawn and flat <= _draw_at():
		_combat.draw_weapon(agent)   # jetzt erst sichtbar in der Hand (DRAW_AT)
		order.drawn = true
	var stuck: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished()
	if (flat <= _reach() and dy < REACH_HEIGHT) or (flat <= _reach_stuck() and stuck and order.time > STUCK_GRACE):
		_orders.erase(order)
		_arrive(agent, target)
		return
	order.repath -= step
	if order.repath <= 0.0:
		order.repath = REPATH
		agent.move_to(target.global_position)
	order.mark -= step
	if order.mark <= 0.0:
		order.mark = MARK_EVERY
		_mark(target)


## Angekommen: stehen bleiben und bekehren. Die Prüfung läuft hier noch einmal, denn unterwegs kann die
## Gefolgschaft voll geworden sein (ein zweiter Agent war schneller) – dann sagt das Banner, warum nichts passiert.
func _arrive(agent, target: Node3D) -> void:
	agent.move_to(agent.global_position)
	_combat.draw_weapon(agent)   # angekommen, ohne DRAW_AT zu kreuzen (steckte fest): jetzt ziehen
	var why: String = _check(agent, target)
	if why != "":
		_explain(why, agent)   # hier immer: Der Agent steht davor, und nichts passiert – das braucht eine Auskunft
		return
	_combat.persuade_now(agent, target)


## Kann der Agent den Auftrag nicht mehr ausführen? Tot, liegend, im Wagen, beim Einsteigen, aus der Welt
## genommen. (Weggesteckt oder gewechselt prüft _update eigens – dort bleibt er stehen, hier nicht.)
func _agent_unable(agent) -> bool:
	if agent == null or not is_instance_valid(agent) or agent.is_dead or not agent.is_alive() or agent.is_down:
		return true
	return agent.in_vehicle != null or agent.boarding != null or agent.displaced or agent.is_psycho()


## Ist das Ziel weg? Tot, liegend, in einem Wagen, aus der Welt genommen, schon bekehrt (von einem anderen
## Agenten, oder es war mitten im Anlauf schneller), oder zu weit weg.
func _target_gone(order: Order, agent) -> bool:
	var target = order.target   # untypisiert: kann schon freigegeben sein (siehe _update)
	if target == null or not is_instance_valid(target):
		return true
	if target.is_dead or target.is_down or target.displaced or target.in_vehicle != null:
		return true
	if target.get("persuaded_by") != null:
		return true
	return target.global_position.distance_to(agent.global_position) > LOST


# ==============================================================================
#  HILFEN
# ==============================================================================

## Lebende Agenten zu Fuß mit einem Persuadertron – aus agents (Befehl) bzw. bei null die ausgewählten des lokalen Trupps. Wer
## gerade zu einem Wagen läuft, zählt mit: Der neue Befehl geht vor, _free_agent bricht das Einsteigen ab.
func _candidates(agents = null) -> Array:
	var result: Array = []
	for agent in _pool(agents):
		if not _picked(agent, agents) or not agent.is_alive() or agent.is_down:
			continue
		if agent.in_vehicle != null or agent.displaced:
			continue
		if _carries(agent):
			result.append(agent)
	return result


## AGENTEN EINES AUFTRAGS (Multiplayer Stufe 0, 2026-11-17): Die Ausführer lesen keine Auswahl – die Agenten stehen im Befehl.
## agents = null ist die Hülle für Altaufrufer und die Zielanzeige: die Agenten des lokalen Trupps, von denen _picked nur die
## ausgewählten durchlässt – genau die bisherige Schleife über agent.selected, ohne neues Array.
func _pool(agents) -> Array:
	if agents != null:
		return agents
	return _squad.agents if _squad != null else []


static func _picked(agent, agents) -> bool:
	if agents != null:
		return is_instance_valid(agent)
	return bool(agent.selected)


## Fraktion der Spielerseite eines Befehls (Regel F): die des Trupps seiner Agenten; "" = lokale Fraktion (PlayerFaction.current).
static func _side_of(agents) -> String:
	if agents == null or agents.is_empty() or not is_instance_valid(agents[0]):
		return ""
	return Squads.faction_of(agents[0])


## Trägt ein Agent der Gruppe (null: ein Ausgewählter) eine Waffe, mit der ein Rechtsklick SCHIESST (gezogen oder nicht)? Dieselbe
## Regel wie combat.selection_has_gun (combat.NO_GUN_KINDS) – hier über die Agenten des Befehls gerechnet statt über die Auswahl.
func _group_has_gun(agents) -> bool:
	for agent in _pool(agents):
		if _picked(agent, agents) and agent.is_alive() and not agent.is_down and agent.weapon_name != "" \
				and not (WeaponStats.of(agent.weapon_name)["kind"] in _combat.NO_GUN_KINDS):
			return true
	return false


## Trägt ein Agent der Gruppe (null: ein Ausgewählter) den Molecular Dissolver? Dieselbe Regel wie combat._selection_has_dissolver.
func _group_has_dissolver(agents) -> bool:
	for agent in _pool(agents):
		if _picked(agent, agents) and agent.is_alive() and agent.weapon_name != "" \
				and WeaponStats.of(agent.weapon_name)["kind"] == "dissolve":
			return true
	return false


## Alles andere fallen lassen: Verfolgen, Weg zu einer Waffe, Einsteigen, Gang zum Radar (hack_orders).
func _free_agent(agent) -> void:
	if follow_orders != null:
		follow_orders.cancel(agent)
	if hack_orders != null and hack_orders != self and is_instance_valid(hack_orders) and hack_orders.has_method("cancel"):
		hack_orders.cancel(agent)
	if weapon_drops != null and weapon_drops.has_method("cancel"):
		weapon_drops.cancel(agent)
	if vehicle_control != null and agent.boarding != null:
		vehicle_control.cancel_boarding(agent)
	# Gang zu einer Leiche (corpse_haul) ebenfalls verwerfen – sonst Zickzack zwischen beiden Zielen, und das Greifen steckte
	# das Gerät wieder weg
	var haul = _combat.get("corpse_haul") if _combat != null else null
	if haul != null and is_instance_valid(haul) and haul.has_method("cancel_grab"):
		haul.cancel_grab(agent)


## Kein Agent kann diese Person bekehren. Rückgabe wie request().
## "hard" und "full": Trägt ein anderer Ausgewählter eine echte Waffe (combat.selection_has_gun), wird der Klick zum
## Schuss – ohne Banner. Sonst stünde "PERSUADERTRON 2 NÖTIG" bei jedem Klick eines Polizeigefechts oben, und bei
## vollem Gefolge verschluckte der Persuadertron JEDEN Rechtsklick auf eine Person: Niemand wurde bekehrt, und die
## Uzis schwiegen, während ein Punk auf den Trupp schoss. Ohne Waffe in der Auswahl sagt das Banner, warum nichts
## passiert; "full" behält den Klick dann (es gäbe ohnehin nichts zu schießen, nur den Persuadertron zu ziehen).
## "taken": sie folgt dem Trupp schon – dazu braucht es keine Meldung, das sieht man. Gründe, die gar nicht nach
## Bekehren klingen (tot, liegt, sitzt im Wagen), lassen den Klick als Schuss durch.
## agents: die Gruppe des Befehls (null = Auswahl des lokalen Trupps) – „eine echte Waffe dabei?“ fragt nach DIESER Gruppe.
func _refuse(reason: String, agents = null) -> bool:
	match reason:
		"hard", "full":
			if _group_has_gun(agents):
				return false
			# Eine Klinge (Molecular Dissolver) in der Auswahl: Der Klick gehört ihr (combat.set_trigger fragt sie erst,
			# wenn niemand bekehrt) – sonst stünde der MD-9-Agent bei vollem Gefolge oder vor der Polizei nur herum.
			if _group_has_dissolver(agents):
				return false
			_explain(reason, [] if agents == null else agents)
			return reason == "full"
		"taken":
			# eigener Gefolgsmann: nichts zu bekehren – der Klick geht weiter (Klinge, Schuss). Seit 2026-09-26 darf
			# man die eigenen Leute gezielt angreifen; vorher schluckte der Persuadertron diesen Klick.
			return false
	return false


## Banner: warum der Persuadertron hier nicht greift.
## who (Multiplayer Stufe 3, 2026-11-18): wem die Auskunft gehört – Agent oder Befehlsgruppe (notoriety_banner.player_of_subject;
## leere Gruppe = lokaler Spieler). null = wie bisher der lokale Spieler.
func _explain(reason: String, who = null) -> void:
	match reason:
		"hard":
			_post("STRONG-WILLED – PERSUADERTRON 2 NEEDED", who)
		"full":
			_post("FOLLOWERS FULL (%d)" % int(_combat.follower_limit()), who)


## Multiplayer Stufe 3 (2026-11-18): an den Besitzer von who (notoriety_banner.post_for); null = lokal wie bisher (post).
func _post(text: String, who = null) -> void:
	if _banner != null:
		if who != null and _banner.has_method("post_for"):
			_banner.post_for(who, text, REFUSE_COLOR)
		else:
			_banner.post(text, REFUSE_COLOR)


## Rückmelde-Ton GO THERE eines Auftrags (Multiplayer Stufe 3, 2026-11-18; VERTRAG mp3 Abschnitt 5): eigener Agent wie bisher
## sfx.play – Agent eines Mitspielers beim Host als TOAST ohne Text an ihn (notoriety_banner.post_for), sonst still.
## Einzelspieler: genau sfx.play(Config.SFX_GO_THERE).
func _go_there(agent) -> void:
	_feedback_sound(agent, Config.SFX_GO_THERE)


## Nicht-positionaler Rückmelde-Ton (Name für sound_effects.play) an den Besitzer des Agenten – Regel wie _go_there.
func _feedback_sound(agent, sound: String) -> void:
	if sfx == null:
		return
	if _combat == null or not _combat.has_method("owned_locally") or _combat.owned_locally(agent):
		sfx.play(sound)
	elif _banner != null and _banner.has_method("post_for"):
		_banner.post_for(agent, "", Color.WHITE, 0.0, sound)


## Eisblauer Ring unter dem Ziel, der sich zusammenzieht: „der da“. combat ist der Elternknoten wie bei jedem
## anderen Effekt (Fx braucht einen Node3D, dieser Knoten ist nur ein Node).
func _mark(target: Node3D) -> void:
	if _combat == null or not is_instance_valid(target):
		return
	Fx.ring(_combat, target.global_position, 1.25, 0.45, _mark_color(), 0.5, 0.12)


# ==============================================================================
#  HAKEN (clone_orders.gd überschreibt sie)
# ==============================================================================

## Trägt dieser Agent das Gerät dieses Auftrags?
func _carries(agent) -> bool:
	return is_persuader(agent)


## Ab hier nimmt der Agent das Gerät in die Hand (DRAW_AT). 0 = erst beim Ankommen (_arrive).
func _draw_at() -> float:
	return DRAW_AT


## So nah muss er heran (waagerecht). Die Klinge des Molecular Dissolvers braucht weniger als Armlänge + Ausfallschritt.
func _reach() -> float:
	return REACH


## So nah reicht, wenn die Navigation nicht weiter kommt (siehe REACH_STUCK).
func _reach_stuck() -> float:
	return REACH_STUCK


## Darf dieser Agent diese Person jetzt? "" = ja, sonst ein Grund (combat.persuade_check).
func _check(agent, target) -> String:
	return _combat.persuade_check(agent, target)


func _mark_color() -> Color:
	return MARK_COLOR


## Höhenabstand zweier Punkte für Höhenbänder ("dieselbe Etage?"): mit Gelände jeweils über dem Boden darunter
## gemessen (Terrain.ground_at – ein Hang ist keine andere Etage, eine Etage im Haus zählt ab dessen ebener Fläche),
## ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))
