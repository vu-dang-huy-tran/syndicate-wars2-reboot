extends Node
## elevator_control.gd – Bedienung der Fahrstühle: verbindet Taste F bzw. den Klick auf den Aufzug mit dem
## Stockwerkswähler (ui/floor_picker.gd) und der Aufzugsmechanik (world/building_interiors.gd:
## lift_at / ride / floor_changed). Ablauf:
##   - Steht ein ausgewählter Agent an einem Aufzug, öffnet sich die Etagentafel für ihn; sonst gibt es nur
##     eine kurze Meldung unter der Agenten-Leiste.
##   - Die Wahl schickt ihn per ride() in die Etage – und mit ihm ALLE anderen ausgewählten Agenten, die im
##     selben Haus auf derselben Etage in der Nähe stehen: Der Spieler hält seinen Trupp zusammen, niemand will
##     vier Agenten einzeln hochschicken. Wer woanders steht oder im Auto sitzt, bleibt, wo er ist.
##   - Bis floor_changed für alle Mitfahrer gemeldet ist, geht keine neue Wahl durch. Bleibt das Signal aus
##     (RIDE_TIMEOUT), wird die Bedienung wieder freigegeben – nichts darf im HUD klemmen.
## Alles hier ist defensiv: Fehlt die Mechanik oder eine Abhängigkeit (null), passiert nichts statt eines
## Absturzes. So läuft das Spiel auch, wenn building_interiors die Aufzüge noch nicht kennt.
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Ob ein Aufzug etwas anzubieten hat, sagen
## seine HALTESTELLEN (lift_at()["stops"] bzw. interiors.lift_stops), nicht mehr „floors >= 2“ – ein eingeschossiges Haus
## mit Keller fährt G <-> B1. Alle Ebenen hier sind INTERN (Keller 28/29, levels.gd); Tafel und ride() sprechen dieselbe
## Zahl. Mitfahrer und Gefolgsleute brauchen nichts Neues: Sie vergleichen floor_of, und der Keller ist eine Ebene wie jede.

const Config = preload("res://scripts/config.gd")
const FloorPicker = preload("res://scripts/ui/floor_picker.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Squads = preload("res://scripts/net/squads.gd")     # Multiplayer Stufe 0: lokaler Spieler
const Command = preload("res://scripts/net/command.gd")   # Etagenwahl -> Befehl RIDE_LIFT
const Commands = preload("res://scripts/net/commands.gd")

const RIDE_TIMEOUT := 6.0        # so lange warten wir höchstens auf floor_changed, dann gilt die Fahrt als vorbei
const LIFT_CLICK_RADIUS := 1.6   # so nah (Meter, waagerecht) muss ein Klick am Aufzug liegen, um als Bedienung zu gelten
## So weit darf ein MITFAHRER vom Anführer entfernt stehen. Früher musste jeder für sich in Config.LIFT_REACH
## (2,5 m) um die Kabinenmitte stehen – gemessen kamen bei einem Klick 1,8 m neben der Kabine nur 2,7 von 4
## Agenten mit, weil die Formation die Vierergruppe auf mehrere Meter auseinanderzieht. Die enge Regel brachte
## auch nichts: Mitfahrer werden ohnehin in die Kabine versetzt. Jetzt zählt nur noch, dass sie im selben Haus
## auf derselben Etage in Rufweite stehen.
const COMPANION_REACH := Config.COMPANION_REACH
## GEFOLGSLEUTE (Persuadertron) fahren mit: Knotengruppe, in der followers.gd jeden Bekehrten führt.
const FOLLOWER_GROUP := "followers"
## So weit darf ein mitfahrender Gefolgsmann höchstens von der Kabine entfernt stehen. Ob er mitkommt,
## entscheidet die Kette in _follower_companions (Rufweite zu einem Mitfahrer); diese Zahl ist nur die Decke,
## die ride() selbst prüft: Agent bis 6 m vor der Kabine, dahinter zwei Glieder der Gefolgsleute-Formation.
const FOLLOWER_RIDE_REACH := Config.COMPANION_REACH * 3.0
const COL_INFO := Color(0.45, 0.85, 1.0)
const COL_WARN := Color(1.0, 0.45, 0.2)

var squad             # squad.gd: Auswahl der Agenten
var interiors         # building_interiors.gd: lift_at(walker), ride(walker, etage), Signal floor_changed
var floor_picker      # ui/floor_picker.gd: die Etagentafel (Signal floor_chosen)
var banner            # ui/notoriety_banner.gd: kurze Meldungen unter der Agenten-Leiste

## Fahrsperre JE SPIELER (Multiplayer Stufe 0, 2026-11-17): Spieler -> Mitfahrer, deren Fahrt noch nicht mit floor_changed
## bestätigt ist. Nur Spieler mit laufender Fahrt stehen darin (leer = niemand fährt, _process tut nichts).
var _riding := {}
var _ride_timer := {}       # Spieler -> Restzeit bis zur Notfreigabe (RIDE_TIMEOUT)
var _lead = null            # Agent, für den die Tafel gerade offen ist (Bedienung des LOKALEN Spielers)
var _lead_entry = null      # sein Aufzug (Entry) – nur wer am selben steht, fährt mit


func _init() -> void:
	name = "ElevatorControl"


## Türgeräusch und Etagenanzeige macht die Mechanik selbst (building_interiors.sfx) – für jede Fahrt, auch die
## eines Fahnders oder eine abgebrochene; hier gibt es deshalb keinen zweiten Sound.
func setup(p_squad, p_interiors, p_floor_picker, p_banner) -> void:
	squad = p_squad
	interiors = p_interiors
	floor_picker = p_floor_picker
	banner = p_banner
	if floor_picker != null and floor_picker.has_signal("floor_chosen"):
		floor_picker.floor_chosen.connect(_on_floor_chosen)
	if interiors != null and interiors.has_signal("floor_changed"):
		interiors.floor_changed.connect(_on_floor_changed)


## Gibt es die Aufzugsmechanik überhaupt? Ohne lift_at/ride ist jeder Aufruf hier ein stiller Leerlauf.
func available() -> bool:
	return interiors != null and interiors.has_method("lift_at") and interiors.has_method("ride")


## Fahrt läuft: keine neue Wahl, bis alle Mitfahrer angekommen sind (oder RIDE_TIMEOUT abgelaufen ist).
## player (Multiplayer Stufe 0, 2026-11-17): die Sperre gilt je Spieler; ohne Angabe (0) der lokale Spieler
## (Multiplayer Stufe 1, 2026-11-17: Squads.LOCAL_PLAYER statt fest 1 – beim Mitspieler ist das Spieler 2..4).
func is_riding(player := 0) -> bool:
	if player == 0:
		player = Squads.LOCAL_PLAYER
	return _riding.has(player)


## Taste F: Tafel für den ersten ausgewählten Agenten öffnen, der an einem Aufzug steht.
func open_picker() -> void:
	if floor_picker == null or squad == null:
		return
	if not available():
		_post("ELEVATOR OUT OF ORDER", COL_WARN)
		return
	if is_riding():
		_post("ELEVATOR MOVING", COL_INFO)
		return
	for agent in _selected_on_foot():
		var info := _lift_info(agent)
		if not info.is_empty():
			_open_for(agent, info)
			return
	_post("NO ELEVATOR NEARBY", COL_WARN)


## Linksklick (main.gd, _handle_move_click): Liegt der Klick auf dem Aufzug, an dem ein ausgewählter Agent
## steht, öffnet sich die Tafel statt eines Marschbefehls. hovered ist die Figur oder das Auto unter der
## Maus (target_info.hovered()) – ein Auto hat Vorrang, das ist ein Einsteigebefehl (vehicle_control.gd).
## Liefert true, wenn der Klick verbraucht wurde.
## Hülle für Altaufrufer (Multiplayer Stufe 0, 2026-11-17): Der Klickbefehl fragt lift_click (verbs_world), die Tafel öffnet main.
func handle_click(hovered, target: Vector3) -> bool:
	var hit := lift_click(hovered, target, squad.selected_agents() if squad != null else [])
	if hit.is_empty():
		return false
	_open_for(hit["lead"], hit["info"])
	return true


## REINE ABFRAGE des Linksklicks (Multiplayer Stufe 0, 2026-11-17; verbs_world, Befehl CLICK): Liegt der Klick auf dem Aufzug,
## an dem einer dieser Agenten zu Fuß steht? {} oder {"lead": Agent, "entry": sein Aufzug, "info": lift_at-Daten}. Öffnet nichts –
## die Etagentafel ist Bedienung des lokalen Spielers (main öffnet sie mit open_for). Die Fahrsperre ist die des Besitzers.
func lift_click(hovered, target: Vector3, agents: Array) -> Dictionary:
	if hovered != null and not hovered is Node3D:
		return {}
	if floor_picker == null or squad == null or not available() or is_riding(_player_of(agents)):
		return {}
	for agent in _on_foot_of(agents):
		var info := _lift_info(agent)
		if info.is_empty():
			continue
		var lift := _lift_position(info, agent)
		if Vector2(target.x - lift.x, target.z - lift.z).length() <= LIFT_CLICK_RADIUS:
			return {"lead": agent, "entry": info.get("entry"), "info": info}
	return {}


## Tafel für diesen Agenten öffnen (main nach einem Klickbefehl mit Zweig "lift" – nur der lokale Spieler)
func open_for(agent, info: Dictionary) -> void:
	if agent == null or not is_instance_valid(agent) or info.is_empty():
		return
	_open_for(agent, info)


## Weltpunkte der Aufzüge, die ein ausgewählter Agent gerade bedienen kann. Für den Mauszeiger
## (target_info.gd): Liegt die Maus über einem davon, zeigt sie das Fahrstuhl-Sinnbild.
func usable_lifts() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	if floor_picker == null or squad == null or not available() or is_riding():
		return spots
	for agent in _selected_on_foot():
		var info := _lift_info(agent)
		if info.is_empty() or _stops_of(info).size() < 2:
			continue
		spots.append(_lift_position(info, agent))
	return spots


func _open_for(agent, info: Dictionary) -> void:
	var floors := int(info.get("floors", 0))
	var current := int(info.get("current", 0))
	var stops := _stops_of(info)
	if stops.size() < 2:
		_post("ELEVATOR: NO OTHER FLOORS", COL_WARN)
		return
	_lead = agent
	_lead_entry = info.get("entry")
	var companions := _companions(agent, _lead_entry)
	# Die Tafel nennt alle, die mitfahren werden – auch die Gefolgsleute ("+N MITFAHRER"). Endgültig gezählt
	# wird bei der Wahl (_on_floor_chosen); bis dahin kann sich die Gruppe noch bewegen.
	var riders: Array = [agent]
	riders.append_array(companions)
	var level: int = current
	if interiors.has_method("floor_of"):
		level = interiors.floor_of(agent)
	var followers := _follower_companions(riders, _lead_entry, level)
	# Hat das Haus einen Aufzug bis aufs Dach, ist die oberste Etage (floors - 1) das DACH und kein Obergeschoss.
	# Der Stockwerkswähler beschriftet sie dann anders – kennt er die Eigenschaft noch nicht, bleibt alles beim Alten.
	if "rooftop" in floor_picker:
		floor_picker.rooftop = bool(info.get("rooftop", false))
	# Keller: Zahl für die Fußzeile der Tafel, die Kacheln selbst kommen aus den Haltestellen (stops)
	if "basements" in floor_picker:
		var cellars := 0
		for stop: int in stops:
			if Levels.is_basement(stop):
				cellars += 1
		floor_picker.basements = cellars
	floor_picker.open(agent, floors, current, companions.size() + followers.size(), stops)


## Der Spieler hat eine Etage gewählt: alle Mitfahrer am selben Aufzug losschicken und die Bedienung sperren.
## Multiplayer Stufe 0 (2026-11-17): Die Tafel ist Bedienung des lokalen Spielers – sie baut den Befehl RIDE_LIFT mit dem
## Führer und den Mitfahrern ZUM ZEITPUNKT DER WAHL (wie bisher); die Fahrt selbst macht ride_group.
func _on_floor_chosen(floor_index: int) -> void:
	var lead = _lead
	var entry = _lead_entry
	_lead = null
	_lead_entry = null
	if lead == null or not available() or is_riding():
		return
	var riders: Array = [lead]
	riders.append_array(_companions(lead, entry))
	var cmd := Command.make(Squads.LOCAL_PLAYER, Command.RIDE_LIFT, riders)
	cmd.arg = {"entry": entry, "floor": floor_index, "lead": lead}
	var result := Commands.execute(cmd)
	if bool(result.get("ok", false)):
		return
	var why := String(result.get("why", ""))
	if why == "no handler" or why == "no commands" or why == "unknown player":
		ride_group(lead, riders.slice(1), entry, floor_index, Squads.LOCAL_PLAYER)   # ohne Befehlsweg (Testszene): direkt
	elif why == "no agents":
		_post("ELEVATOR BLOCKED", COL_WARN)   # alle inzwischen tot: wie bisher die Meldung der abgewiesenen Fahrt


## AUFZUGFAHRT (Multiplayer Stufe 0, 2026-11-17; verbs_world, Befehl RIDE_LIFT): lead und die Mitfahrer companions vom Aufzug
## entry auf die Ebene floor_index, die Gefolgsleute der Fahrenden mit. Sperrt die Bedienung des Spielers player, bis alle
## angekommen sind. false = keine Fahrt (Sperre, keine Mechanik, alle abgewiesen: ELEVATOR BLOCKED).
## Tafel (set_busy) ist Anzeige des lokalen Spielers – nur für ihn. Die Banner gehen seit Multiplayer Stufe 3 (2026-11-18) an den
## Spieler der Fahrt (notoriety_banner.post_for: lokal wie bisher, beim Host als TOAST an den Mitspieler, ohne Netz still).
func ride_group(lead, companions: Array, entry, floor_index: int, player := 1) -> bool:
	if lead == null or not available() or is_riding(player):
		return false
	var local := player == Squads.LOCAL_PLAYER
	var riders: Array = [lead]
	riders.append_array(companions)
	# Einstiegsetage JETZT merken: ride() trägt jede Figur schon beim Einsteigen auf der ZIELetage ein
	# (floor_of) – nach der ersten Fahrt fände die Suche nach Gefolgsleuten sonst niemanden mehr.
	var level: int = interiors.floor_of(lead) if interiors.has_method("floor_of") else -1
	var riding: Array = []
	for rider in riders:
		if not is_instance_valid(rider):
			continue
		var started: bool = interiors.ride(rider, floor_index, COMPANION_REACH)
		if started:
			riding.append(rider)
	if riding.is_empty():
		_post("ELEVATOR BLOCKED", COL_WARN, player)
		return false
	_riding[player] = riding
	var followers := _ride_followers(_follower_companions(riding, entry, level), floor_index)
	_ride_timer[player] = RIDE_TIMEOUT
	if local and floor_picker != null and floor_picker.has_method("set_busy"):
		floor_picker.set_busy(true)
	var text := "ELEVATOR: AGENT %d" % int(lead.get("number"))
	if riding.size() > 1:
		text += " (+%d)" % (riding.size() - 1)
	if followers == 1:
		text += " WITH 1 FOLLOWER"
	elif followers > 1:
		text += " WITH %d FOLLOWERS" % followers
	_post("%s GOING %s" % [text, _target_text(entry, floor_index)], COL_INFO, player)
	return true


## Ziel der Fahrt fürs Banner: "TO THE ROOF", "TO THE GROUND FLOOR", "TO FLOOR 3", "TO BASEMENT 1" (kein "DOWN": von B2
## nach B1 geht es hinauf). Die oberste Etage eines Hauses mit Dachzugang heißt DACH und nicht "7. OG" – die Mechanik
## kennt ihre Nummer. Ein Keller heißt nie ROOF oder GROUND FLOOR: Er wird VOR der Dachfrage erkannt.
func _target_text(entry, level: int) -> String:
	if Levels.is_basement(level):
		return "TO " + Levels.label(level)
	var roof: bool = entry != null and interiors.has_method("rooftop_level") and interiors.rooftop_level(entry) == level
	if roof:
		return "TO THE ROOF"
	return ("TO THE " if level <= 0 else "TO ") + FloorPicker.floor_name(level)


## Ein Mitfahrer ist angekommen. Sind alle da, ist die Bedienung (seines Spielers) wieder frei.
func _on_floor_changed(walker, _entry, _floor_index: int) -> void:
	if _riding.is_empty():
		return
	for player in _riding.keys():
		var riding: Array = _riding[player]
		if not riding.has(walker):
			continue
		riding.erase(walker)
		if riding.is_empty():
			_finish_ride(player)
		return


## Notbremse: Meldet die Mechanik keine Ankunft (Fahrt abgebrochen, Agent gestorben), geben wir trotzdem frei.
func _process(delta: float) -> void:
	if _riding.is_empty():
		return
	for player in _riding.keys():
		_ride_timer[player] = float(_ride_timer.get(player, 0.0)) - delta
		if float(_ride_timer[player]) <= 0.0:
			_finish_ride(player)


## Fahrt des Spielers player vorbei: Sperre weg; die Tafel gibt nur der lokale Spieler frei.
func _finish_ride(player := 0) -> void:
	if player == 0:
		player = Squads.LOCAL_PLAYER   # Multiplayer Stufe 1: ohne Angabe der lokale Spieler
	_riding.erase(player)
	_ride_timer.erase(player)
	if player == Squads.LOCAL_PLAYER and floor_picker != null and floor_picker.has_method("set_busy"):
		floor_picker.set_busy(false)


## Ausgewählte, lebende Agenten zu Fuß – Insassen eines Autos und gerade Einsteigende fahren keinen Aufzug.
## Auswahl des lokalen Spielers (Taste F, Mauszeiger, Etagentafel).
func _selected_on_foot() -> Array:
	if squad == null or not squad.has_method("selected_agents"):
		return []
	return _on_foot_of(squad.selected_agents())


## Dieselbe Regel für eine ausdrückliche Gruppe (Multiplayer Stufe 0, 2026-11-17: Agenten aus dem Befehl)
func _on_foot_of(agents: Array) -> Array:
	var result: Array = []
	for agent in agents:
		if agent.get("in_vehicle") != null or agent.get("boarding") != null:
			continue
		if bool(agent.get("displaced")):
			continue
		result.append(agent)
	return result


## Besitzer einer Gruppe (Multiplayer Stufe 0): owner_player des ersten Agenten, ohne Angabe der lokale Spieler 1
func _player_of(agents: Array) -> int:
	if agents.is_empty() or not is_instance_valid(agents[0]):
		return Squads.LOCAL_PLAYER
	var owner: Variant = (agents[0] as Object).get("owner_player")
	return int(owner) if owner != null else Squads.LOCAL_PLAYER


## Alle anderen ausgewählten Agenten, die mitfahren: im selben Haus, auf derselben Etage und höchstens
## COMPANION_REACH vom Anführer entfernt (siehe dort). Kennt die Mechanik building_of/floor_of nicht, bleibt
## es beim alten, strengen Test über lift_at().
## agents (Multiplayer Stufe 0, 2026-11-17): unter wem gesucht wird; null = die Auswahl des lokalen Spielers (wie bisher).
func _companions(lead, entry, agents = null) -> Array:
	var result: Array = []
	var loose: bool = interiors.has_method("building_of") and interiors.has_method("floor_of")
	var level: int = interiors.floor_of(lead) if loose else 0
	var origin: Vector3 = lead.global_position
	for agent in (_selected_on_foot() if agents == null else _on_foot_of(agents)):
		if agent == lead:
			continue
		if not loose:
			var info := _lift_info(agent)
			if info.is_empty() or (entry != null and info.get("entry") != entry):
				continue
			result.append(agent)
			continue
		if interiors.building_of(agent) != entry or interiors.floor_of(agent) != level:
			continue
		var p: Vector3 = agent.global_position
		if Vector2(p.x - origin.x, p.z - origin.z).length() > COMPANION_REACH:
			continue
		result.append(agent)
	return result


## Gefolgsleute, die mit diesen Mitfahrern (riders: Agenten, die fahren bzw. fahren werden) den Aufzug nehmen.
## Der Trupp soll als GRUPPE die Etage wechseln: Ohne das stand die ganze Gefolgschaft nach jeder Fahrt auf der
## alten Etage – ohne Treppe, und auf der Etagen-Karte liegt kein Weg zur neuen.
## Mit darf, wer im selben Haus auf derselben Etage steht (building_interiors führt jeden Gefolgsmann, der mit
## dem Trupp durch die Tür ging) und in Rufweite COMPANION_REACH eines Mitfahrers – oder eines Gefolgsmanns,
## der schon mitfährt: Die Gefolgschaft läuft in Reihen HINTER dem Trupp, und ohne diese Kette bliebe genau das
## Ende des Zugs zurück. Die Kette hält dieselbe Grenze wie die Agenten ein, nur eben Glied für Glied.
## Ausschließlich eigene Liste: Gefolgsleute kommen nie in _riding oder in eine Agentenliste – dort wird
## .selected und .number gelesen, das hat ein Passant nicht. Kosten: nur beim Öffnen der Tafel und bei der Wahl,
## höchstens zehn Gefolgsleute mal eine Handvoll Abstände.
## outdoors (party_of, Kellereingänge): auch DRAUSSEN suchen – entry null und level < 0 heißen dann „auf der Straße“ statt „kein
## Aufzug“. Der Aufzug selbst ruft ohne und bleibt bei seiner Regel.
func _follower_companions(riders: Array, entry, level: int, outdoors := false) -> Array:
	var result: Array = []
	var street: bool = outdoors and entry == null and level < 0
	if (not street and (entry == null or level < 0)) or not is_inside_tree():
		return result
	if not interiors.has_method("building_of") or not interiors.has_method("floor_of"):
		return result
	var pool: Array = []
	for node in get_tree().get_nodes_in_group(FOLLOWER_GROUP):
		# Nur wer einem der Mitfahrer folgt: Jeder Gefolgsmann gehört seinem Agenten (followers.gd). Fährt Agent 1
		# hinauf, bleibt das Gefolge von Agent 2 unten bei Agent 2, auch wenn es neben der Kabine steht.
		if _may_ride_along(node, entry, level) and riders.has(node.persuaded_by):
			pool.append(node)
	var anchors: Array = []
	for rider in riders:
		if is_instance_valid(rider) and rider is Node3D:
			anchors.append(rider.global_position)
	var grew := true
	while grew and not pool.is_empty():
		grew = false
		for i in range(pool.size() - 1, -1, -1):
			var p: Vector3 = pool[i].global_position
			for anchor: Vector3 in anchors:
				if Vector2(p.x - anchor.x, p.z - anchor.z).length() <= COMPANION_REACH:
					result.append(pool[i])
					anchors.append(p)
					pool.remove_at(i)
					grew = true
					break
	return result


## Taugt dieser Gefolgsmann als Mitfahrer? Die Gruppe kann kurz hinterherhinken (Tod, Freigabe durch den
## Disrupter) – deshalb wird persuaded_by selbst geprüft und nicht nur die Gruppe geglaubt. Wer liegt, in der
## Kabine steckt oder in einem Auto sitzt, bleibt; ride() prüft das auch, aber erst NACH dem Etagenvergleich.
func _may_ride_along(node, entry, level: int) -> bool:
	if not is_instance_valid(node) or not (node is Node3D) or not ("persuaded_by" in node):
		return false
	if node.persuaded_by == null or node.is_dead or node.is_down or node.displaced:
		return false
	if node.in_vehicle != null or node.boarding != null:
		return false
	return interiors.building_of(node) == entry and interiors.floor_of(node) == level


## Gefolgsleute losschicken – über dieselbe Mechanik wie die Agenten (ride), im selben Frame von derselben zur
## selben Etage: building_interiors._shared_ride lässt sie ZUSTEIGEN, sie kommen also im selben Augenblick an
## wie der Trupp. Sie landen bewusst NICHT in _riding: Die Bedienung wartet nur auf die Agenten, und eine Fahrt,
## die ein Gefolgsmann nicht antritt, blockiert nichts. Liefert, wie viele wirklich eingestiegen sind.
func _ride_followers(followers: Array, floor_index: int) -> int:
	var count := 0
	for follower in followers:
		if is_instance_valid(follower) and interiors.ride(follower, floor_index, FOLLOWER_RIDE_REACH):
			count += 1
	return count


## {} oder {"entry", "floors", "current", "reach", "rooftop", "stops", "basements"} – alles andere (null, fremder Typ)
## zählt als kein Aufzug.
func _lift_info(agent) -> Dictionary:
	var raw = interiors.lift_at(agent)
	if raw is Dictionary:
		return raw
	return {}


## HALTESTELLEN eines Aufzugs, unten -> oben (interne Ebenen): lift_at()["stops"], sonst interiors.lift_stops(entry), und
## ohne beides die alte Folge 0 .. floors-1. Weniger als zwei = der Aufzug kann nirgendwohin fahren.
## Typisiert kopiert: Ein ungetyptes Array aus dem Dictionary in ein Array[int] zu geben, bricht die Funktion still ab.
func _stops_of(info: Dictionary) -> Array[int]:
	var stops: Array[int] = []
	var raw: Variant = info.get("stops")
	var entry = info.get("entry")
	if not (raw is Array) and entry != null and interiors.has_method("lift_stops"):
		raw = interiors.lift_stops(entry)
	if raw is Array:
		for level: Variant in raw:
			stops.append(int(level))
		return stops
	for level: int in range(int(info.get("floors", 0))):
		stops.append(level)
	return stops


## Weltposition des Aufzugs für den Klick-Test und den Mauszeiger. Der Reihe nach: "position" im Ergebnis
## von lift_at, dann die Kabinenmitte aus der Mechanik (interiors.lift_center – der Normalfall), dann
## lift_position bzw. lift {"center": Vector2 lokal} am Entry, zuletzt der Agent selbst: lift_at sagt ja,
## dass er am Aufzug steht, also liegt man damit höchstens LIFT_REACH daneben.
func _lift_position(info: Dictionary, agent) -> Vector3:
	var direct = info.get("position")
	if direct is Vector3:
		return direct
	var entry = info.get("entry")
	# Die Mechanik kennt die Kabinenmitte selbst – das ist der einzige Punkt, der wirklich stimmt. Ohne ihn
	# fiel die Kette bis auf "der Agent selbst" durch, und dann lag der Aufzug dort, wo der Agent steht:
	# Der Klick traf nur zufällig, und der Mauszeiger wechselte über der Kabine gar nicht.
	if entry != null and interiors != null and interiors.has_method("lift_center"):
		var cabin: Vector3 = interiors.lift_center(entry, int(info.get("current", 0)))
		if cabin != Vector3.INF:
			return cabin
	if entry is Object:
		var stored = entry.get("lift_position")
		if stored is Vector3:
			return stored
		var lift = entry.get("lift")
		var body = entry.get("body")
		if lift is Dictionary and body is Node3D and lift.get("center") is Vector2:
			var center: Vector2 = lift["center"]
			return body.global_position + Vector3(center.x, 0.0, center.y)
	return agent.global_position


## subject (Multiplayer Stufe 3, 2026-11-18): Spieler bzw. Agent, dem die Meldung gehört (notoriety_banner.post_for); null = lokal.
func _post(text: String, color: Color, subject = null) -> void:
	if banner != null and banner.has_method("post"):
		if subject != null and banner.has_method("post_for"):
			banner.post_for(subject, text, color)
		else:
			banner.post(text, color)


# ==============================================================================
#  GETEILT MIT DEN KELLEREINGÄNGEN (passages.gd, Etappe 3, 2026-10-19)
# ==============================================================================
## Der Kiosk-Transit („verschwinden wie im Lift“) soll dieselbe Gruppe mitnehmen wie der Aufzug und in derselben Zeile melden.
## main.gd reicht diese Bedienung an passages weiter (setup_play bzw. set("elevator_control")); hier liegt nur, was es schon gibt.

## Meldung unter der Agenten-Leiste („ENTRANCE BLOCKED“, „ENTRANCE OUT OF REACH“) – dieselbe Zeile wie ELEVATOR BLOCKED.
## Ohne Farbe Warnorange (COL_WARN); COL_INFO ist das Blau der Fahrtmeldungen.
func post(text: String, color: Color = COL_WARN) -> void:
	_post(text, color)


## Wer mit lead geht, wenn er einen Kiosk benutzt: {"agents": [lead, Mitfahrer ...], "followers": [Gefolgsleute ...]}.
## Dieselben Regeln wie am Aufzug – Mitfahrer sind ausgewählte Agenten zu Fuß im selben Haus auf derselben Ebene (draußen: beide
## draußen, building_of null, floor_of -1) höchstens COMPANION_REACH vom Anführer; Gefolgsleute folgen einem der Mitfahrer und
## hängen in der Rufweiten-Kette (_follower_companions). Anders als am Aufzug zählt auch DRAUSSEN: Der Kiosk steht auf dem Gehweg.
## lead ungültig -> beide Listen leer.
## group (Multiplayer Stufe 0, 2026-11-17): Gruppe des Befehls, unter der die Mitfahrer gesucht werden; null = lokale Auswahl.
func party_of(lead, group = null) -> Dictionary:
	var agents: Array = []
	var followers: Array = []
	if lead == null or not is_instance_valid(lead) or not (lead is Node3D) or interiors == null:
		return {"agents": agents, "followers": followers}
	agents.append(lead)
	if not interiors.has_method("building_of") or not interiors.has_method("floor_of"):
		return {"agents": agents, "followers": followers}
	var entry = interiors.building_of(lead)
	var level: int = interiors.floor_of(lead)
	agents.append_array(_companions(lead, entry, group))
	followers = _follower_companions(agents, entry, level, true)
	return {"agents": agents, "followers": followers}


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18) – Fahrten des Hosts beim Mitspieler (VERTRAG mp3b 2/5)
# ==============================================================================
## MITSPIELER: interiors.net_ride meldet je Fahrgast mit Besitzer (Agent) den Start. Die Fahrt rechnet der Host; hier nur die
## Fahrsperre des Spielers wie in ride_group (keine zweite Wahl, Mauszeiger, Taste F) und die Tafel set_busy NUR für den lokalen
## Spieler. Frei wird sie wie gewohnt über floor_changed (interiors.net_step am Fahrtende), net_ride_finished oder RIDE_TIMEOUT.
func net_ride_started(player, lead) -> void:
	var p := int(player)
	if p <= 0:
		return
	var riding: Array = _riding.get(p, [])
	if lead != null and is_instance_valid(lead) and not riding.has(lead):
		riding.append(lead)
	_riding[p] = riding
	_ride_timer[p] = RIDE_TIMEOUT
	if p == Squads.LOCAL_PLAYER and floor_picker != null and floor_picker.has_method("set_busy"):
		floor_picker.set_busy(true)


## MITSPIELER: Fahrt des Spielers vorbei, ohne dass jeder Fahrgast floor_changed gemeldet hat (Abbruch, Haus weg).
func net_ride_finished(player) -> void:
	var p := int(player)
	if _riding.has(p):
		_finish_ride(p)
