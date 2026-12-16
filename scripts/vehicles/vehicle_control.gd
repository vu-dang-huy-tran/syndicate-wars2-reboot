extends Node
## vehicle_control.gd – Agenten steigen in Autos ein und fahren damit.
##
## BEDIENUNG (ohne neue Modustaste, alles über die vorhandene Steuerung):
##   Linksklick auf ein Auto  -> der Wagen hält an und die ausgewählten Agenten steigen ein.
##                              NUR in einen Wagen, der praktisch steht (Config.VEHICLE_BOARD_SPEED) und in
##                              dem niemand sitzt – in ein fahrendes oder besetztes Auto steigt niemand ein.
##                              Der Mauszeiger wird über einem freien Wagen zum Einsteigen-Zeiger.
##   Linksklick auf den eigenen, STEHENDEN Wagen -> die ausgewählten Insassen steigen wieder aus
##   Linksklick in die Welt   -> der Wagen fährt dorthin (Agenten zu Fuß laufen wie immer)
## Es gibt bewusst KEINE Taste dafür: Ein- und Aussteigen sind Klicks auf den Wagen, und der Mauszeiger
## sagt vorher, was passiert (target_info.gd: Pfeil in die Tür bzw. aus der Tür heraus).
##
## FLUGWAGEN (sky_cars.gd): Einsteigen nur, solange er auf dem Boden steht. Ein Klick in die Welt fliegt ihn
## über das Straßennetz hin, dort SCHWEBT er über dem Ziel und bleibt in der Luft – er landet nur, wenn man
## aussteigen will: Klick auf den eigenen Flugwagen in der Luft = "landen und aussteigen" (sky.land_then_exit),
## die Agenten stehen so lange in _exits und steigen aus, sobald er steht (Signal sky.landed). Solange er
## fliegt, steht der Kamera-Pivot auf seiner Flughöhe (_update_sky_camera).
## AUF DEM DACH (sky.roof_of): Wer ein begehbares Dach angeklickt hat, landet dort. Aus- und Türpunkte liegen dann
## auf der Navigation des Decks (interiors.snap_to_level statt navigation.closest_point), und wer aussteigt, wird
## oben angemeldet wie nach einer Aufzugsfahrt (interiors.arrive_on_level – ohne Türgeräusch und Einbruch).
## Einsteigen darf nur, wer auf DEMSELBEN Dach steht; von der Straße führt kein Weg hinauf (nur der Aufzug).
##
## WARUM KLICK-FAHREN UND NICHT WASD: WASD ist die Kamera – gerade beim Fahren braucht man sie am
## dringendsten. Vor allem aber fahren alle 120 Autos auf Fahrspuren mit Kreuzungs-Reservierung; ein frei
## gelenkter Wagen würde durch sie hindurchfahren. Über die Route (road_router.gd) erbt der Spielerwagen
## Bremsen, Kurventempo, Bremslichter, Hupe, Kreuzungssperren und Schaden unverändert von traffic.gd.
##
## ABLAUF DES EINSTEIGENS: Sitz reservieren -> Türpunkt auf dem NavMesh -> ganz normaler Laufbefehl ->
## an der Tür kurz stehen (Türgeräusch) -> Agent wird unsichtbar, ohne Kollision, und seine Position folgt
## ab jetzt dem Wagen. Dadurch funktionieren ohne Änderung weiter: Kamera auf Auswahl, Minikarte, Zeugen,
## Wachradius (fährt mit) und die Zielerfassung der Polizei.
##
## GEFÄHRLICHSTE REIHENFOLGE: Bei der Zerstörung des Wagens MÜSSEN die Insassen im car_wrecked-Handler
## hinausgeworfen werden – erst danach löst combat._on_car_destroyed die Explosion aus. Sonst träfe die
## Druckwelle unsichtbare Agenten und legte sie unsichtbar auf das Wrack.

const Config = preload("res://scripts/config.gd")
const TrafficScript = preload("res://scripts/vehicles/traffic.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Insassen hinter den Scheiben (car_occupants.gd): beim Ein- und Aussteigen sofort neu besetzen – sonst säße der Agent bis zum
## nächsten Takt doppelt da (draußen und drin) bzw. gar nicht
const CarOccupants = preload("res://scripts/vehicles/car_occupants.gd")

const COL_INFO := Color(0.45, 0.85, 1.0)
const COL_WARN := Color(1.0, 0.45, 0.2)
const DOOR_SIDE := 0.85       # seitlicher Abstand der Tür von der Karosserie
const EXIT_LIFT := 0.05
const SNAP_TOLERANCE := 1.5   # so weit darf der NavMesh-Punkt vom Wunschpunkt abweichen (sonst Hauswand)
const ROOF_DOOR_CLEAR := 0.3  # Dach: so weit muss der eingerastete Türpunkt neben der Karosserie liegen (_side_spot)
const HALT_REFRESH := 1.0     # so lange wird der wartende Wagen jeweils angehalten (jeden Frame erneuert)
const BOARD_TIMEOUT := 12.0   # Notbremse, falls ein Agent seine Tür nie erreicht (eingekesselt).
							  # Kurz halten: Der wartende Wagen hält so lange auch den Verkehr hinter sich auf.
const EXIT_SPACING := 1.0     # Abstand der Aussteiger nebeneinander am Bordstein (sonst stünden zwei auf einem Punkt)
## Das Luftkissen gibt beim Ein- und Aussteigen nach (Stöße an traffic.hover_kick, m/s bzw. rad/s): Der Wagen sackt
## unter dem Einsteiger ein und kippt zur Türseite, beim Aussteigen federt er hoch und die Türseite hebt sich.
## Abgestellte Wagen und Flugwagen ignorieren das – ihr Kissen ist aus.
const BOARD_HEAVE := 0.35     # Einsteigen: sackt ein (m/s) ...
const BOARD_ROLL := 0.45      # ... und kippt zur Türseite (rad/s)
const EXIT_HEAVE := 0.25      # Aussteigen: federt hoch (m/s) ...
const EXIT_ROLL := 0.30       # ... die Türseite hebt sich (rad/s)

## Der Kamera-Pivot stand eben noch auf der Flughöhe und gehört jetzt wieder der Etage der Auswahl
## (gelandet, ausgestiegen, Auswahl gewechselt). main.gd rechnet daraufhin _update_camera_floor neu.
signal sky_camera_done

var squad
var traffic
var navigation
var camera_rig
var notoriety
var bystanders          # bystanders.gd: der Besitzer bemerkt den Diebstahl
var banner                    # notoriety_banner.gd: kurze Meldungen unter der Agenten-Leiste
var sfx
## sky_cars.gd (main.gd setzt es nach dem Aufbau, darf fehlen): Flugwagen starten, fliegen und landen dort.
## Beim Setzen werden seine Signale verbunden – landed (jetzt aussteigen), flight_message (Banner) und roof_lost
## (das Haus unter dem gelandeten Wagen stürzt ein: Insassen vor die Tür).
var sky = null:
	set(value):
		if sky == value:
			return
		sky = value
		if sky == null:
			return
		if sky.has_signal("landed") and not sky.is_connected("landed", _on_sky_landed):
			sky.connect("landed", _on_sky_landed)
		if sky.has_signal("flight_message") and not sky.is_connected("flight_message", _on_flight_message):
			sky.connect("flight_message", _on_flight_message)
		if sky.has_signal("roof_lost") and not sky.is_connected("roof_lost", _on_sky_roof_lost):
			sky.connect("roof_lost", _on_sky_roof_lost)
## building_interiors.gd (main.gd setzt es, darf fehlen): Aus- und Einstieg an einem Flugwagen auf einem Dach.
var interiors = null
## Merker: Der Kamera-Pivot folgt gerade der Flughöhe des gefahrenen Flugwagens (siehe _update_sky_camera).
var _sky_camera := false

## Agent -> {"car", "seat", "door", "wait", "time"}
var _boarding := {}
## Auto -> Array[Agent]: Insassen, die aussteigen wollen, sobald der Wagen steht
var _exits := {}
## Node3D -> Traffic.Car: nur für belegte Autos (car_wrecked liefert nur den Knoten)
var _by_node := {}
## Auto -> zuletzt gesehene Lebenspunkte (Insassen bekommen einen Teil des Schadens ab)
var _health := {}
var _warned := {}


func _init() -> void:
	name = "VehicleControl"


func setup(p_squad, p_traffic, p_navigation, p_camera_rig, p_notoriety, p_banner, p_sfx) -> void:
	squad = p_squad
	traffic = p_traffic
	navigation = p_navigation
	camera_rig = p_camera_rig
	notoriety = p_notoriety
	banner = p_banner
	sfx = p_sfx
	traffic.car_wrecked.connect(_on_car_wrecked)
	traffic.person_run_over.connect(_on_person_run_over)
	traffic.car_seizing.connect(_on_car_seizing)


# ==============================================================================
#  EINGABE (main.gd)
# ==============================================================================

## Linksklick. hovered ist das Ziel unter der Maus (target_info.hovered(): Figur, Traffic.Car oder null),
## target der eingerastete Bodenpunkt. Liefert true, wenn der Klick verbraucht ist (Einsteigen) – dann
## gibt main keinen Laufbefehl mehr. Sonst fahren die Wagen der Auswahl zum Ziel und main schickt
## zusätzlich die Agenten zu Fuß los (squad.move_selected überspringt Insassen).
## aim: Treffer an einem Haus (main._sky_aim), sonst INF – nur Flugwagen nutzen ihn (Schwebepunkt, Dachlandung).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls (verbs_world); null = Hülle für Altaufrufer, dann die
## Auswahl des lokalen Trupps wie bisher. driven_car() bleibt lokal (Kamera folgt der eigenen Auswahl).
func handle_click(hovered, target: Vector3, aim := Vector3.INF, agents = null) -> bool:
	var group: Array = squad.selected_agents() if agents == null else agents
	# Klick auf ein Auto. Im EIGENEN Wagen bedeutet er nicht "einsteigen":
	#   steht der Wagen    -> aussteigen (nochmal draufklicken ist die naheliegende Geste),
	#   fliegt der Wagen   -> landen und aussteigen, egal ob er schwebt oder noch unterwegs ist
	#                         (exit_selected -> sky.land_then_exit),
	#   fährt er           -> ganz normaler Fahrbefehl auf den Punkt darunter (fällt durch).
	if hovered != null and not hovered is Node3D:
		if _ours(hovered, group):
			if traffic.is_airborne(hovered) or hovered.speed < Config.VEHICLE_STANDING_SPEED:
				exit_group(group)
				return true
		elif board_car(hovered, group):
			return true
	cancel_boarding_of(group)  # ein Klick woandershin bricht das Einsteigen immer ab
	drive_group(group, target, aim)
	return false


## Die ausgewählten Agenten zu Fuß steigen in dieses Auto ein. Liefert false, wenn das nicht geht –
## und sagt dem Spieler warum, sonst laufen die Agenten scheinbar grundlos nicht los.
## agents (Multiplayer Stufe 0): die Agenten des Befehls; null = Auswahl des lokalen Trupps (Hülle).
func board_car(car, agents = null) -> bool:
	var problem := _board_problem(car)
	var who: Variant = [] if agents == null else agents   # Multiplayer Stufe 3: Besitzer der Meldung (leer = lokal)
	if not problem.is_empty():
		_post(problem, COL_WARN, who)
		return false
	var walking: Array = []
	for agent in (squad.selected_agents() if agents == null else agents):
		if _can_walk_to(agent, car):
			walking.append(agent)
	if walking.is_empty():
		if not _roof_of(car).is_empty():
			_post("THE FLYING CAR IS ON A ROOF", COL_WARN, who)   # sonst liefe niemand los, ohne Grund
		return false
	# Der Wagen bremst und wartet. Auf der Kreuzung geht das nicht – dort stehen zu bleiben würde den
	# ganzen Querverkehr verklemmen. Das ist die wichtigste Bremse dieser Funktion.
	# halt_for_boarding sagt auch nein, wenn der Fahrer in Panik ist oder der Flugwagen fliegt – dann nennt
	# _board_problem den wahren Grund statt eines falschen "AUF DER KREUZUNG". Ein abgestellter Wagen (auch
	# ein gelandeter Flugwagen, dessen Punktliste sky_cars führt) rollt nirgends hin, für ihn zählt das Nein nicht.
	if not car.parked and not traffic.halt_for_boarding(car, HALT_REFRESH):
		var why := _board_problem(car)
		_post(why if not why.is_empty() else "THE CAR IS IN THE INTERSECTION", COL_WARN, who)
		return false
	# Der nächste Agent fährt (kürzester Weg), die übrigen füllen die Plätze auf
	walking.sort_custom(func(a, b) -> bool:
		var da: float = a.global_position.distance_squared_to(car.node.global_position)
		var db: float = b.global_position.distance_squared_to(car.node.global_position)
		return da < db if not is_equal_approx(da, db) else a.number < b.number)
	var seats: int = TrafficScript.seats_of(car)
	var taken: int = car.occupants.size() + _reserved(car)
	var boarded := 0
	for agent in walking:
		if agent.boarding == car:
			continue
		if taken >= seats:
			_post("NO SEATS LEFT IN THE CAR", COL_WARN, agent)
			break
		cancel_boarding(agent)
		agent.boarding = car
		_boarding[agent] = {"car": car, "seat": taken, "door": Vector3.ZERO, "wait": 0.0, "time": 0.0}
		_send_to_door(agent)
		taken += 1
		boarded += 1
	return boarded > 0


## Fahrbefehl für alle Wagen, in denen ein ausgewählter Agent sitzt (aim siehe handle_click).
## Hülle für Altaufrufer (Multiplayer Stufe 0, 2026-11-17): die Auswahl des lokalen Trupps.
func drive_selected(target: Vector3, aim := Vector3.INF) -> bool:
	return drive_group(squad.selected_agents(), target, aim)


## Fahrbefehl für alle Wagen, in denen ein Agent des Befehls sitzt (Multiplayer Stufe 0, 2026-11-17)
func drive_group(agents: Array, target: Vector3, aim := Vector3.INF) -> bool:
	var driven := {}
	for agent in agents:
		var car = agent.in_vehicle
		if car == null or driven.has(car) or not traffic.cars.has(car):
			continue
		driven[car] = true
		_drive_to(car, target, aim)
	return not driven.is_empty()


## Aussteigen der ausgewählten Insassen (der Wagen hält vorher an). Liefert false, wenn niemand drin sitzt.
## Flugwagen bekommen NIE stop_soon (das ist Spurlogik): Gelandet steht er schon, in der Luft sucht er über
## sky.land_then_exit einen Landeplatz – ausgestiegen wird erst, wenn er steht (_exit_now, sky.landed).
## Hülle für Altaufrufer (Multiplayer Stufe 0, 2026-11-17): die Auswahl des lokalen Trupps.
func exit_selected() -> bool:
	return exit_group(squad.selected_agents())


## Aussteigen der Insassen unter diesen Agenten (Multiplayer Stufe 0, 2026-11-17: Agenten aus dem Befehl)
func exit_group(agents: Array) -> bool:
	var found := false
	var landing := {}   # Flugwagen in der Luft: je Wagen EINE Landung, auch wenn mehrere Insassen raus wollen
	for agent in agents:
		var car = agent.in_vehicle
		if car == null:
			continue
		found = true
		var waiting: Array = _exits.get(car, [])
		if waiting.is_empty():
			_exits[car] = waiting
		if not waiting.has(agent):
			waiting.append(agent)
		if car.flyer:
			if traffic.is_airborne(car):
				landing[car] = true
			continue
		if traffic.cars.has(car) and car.speed > 0.4 and not car.arrived:
			traffic.stop_soon(car)
			# Hinter curve_from beginnt die Kurve (nach dem Ausparken ist Punkt 2 noch die Gerade)
			if car.index > car.curve_from:
				_post("CLEARING THE INTERSECTION FIRST", COL_INFO, agent)
	for car in landing.keys():
		_land_for_exit(car)
	return found


## Flugwagen in der Luft soll landen, weil jemand aussteigen will. Landet er schon, genügt die Vormerkung
## in _exits. Findet sky_cars keinen Platz (Bucht, freie Fläche, Straße), wird die Vormerkung zurückgenommen –
## sonst stiegen die Agenten bei irgendeiner späteren Landung ungefragt aus.
func _land_for_exit(car) -> void:
	if car.crashing:
		return   # er stürzt ab: Beim Aufschlag wirft _on_car_wrecked ohnehin alle hinaus
	if sky != null and sky.is_landing(car):
		return
	if sky != null and sky.land_then_exit(car):
		return
	_exits.erase(car)
	_post("NO LANDING PAD NEARBY", COL_WARN, _car_subject(car))


## Einsteigen abbrechen (neuer Laufbefehl, Wagen weg, Agent gestorben).
func cancel_boarding(agent) -> void:
	if agent.boarding == null:
		return
	agent.boarding = null
	_boarding.erase(agent)


## Hülle für Altaufrufer (Multiplayer Stufe 0, 2026-11-17): die Auswahl des lokalen Trupps.
func cancel_boarding_of_selection() -> void:
	cancel_boarding_of(squad.selected_agents())


## Einsteigen dieser Agenten abbrechen (Multiplayer Stufe 0, 2026-11-17)
func cancel_boarding_of(agents: Array) -> void:
	for agent in agents:
		cancel_boarding(agent)


## Sitzt ein ausgewählter Agent am Steuer? (main.gd: Kamera folgt, HUD-Hinweise)
func driven_car():
	for agent in squad.selected_agents():
		if agent.in_vehicle != null and traffic.cars.has(agent.in_vehicle):
			return agent.in_vehicle
	return null


## Kann dieser Agent zu Fuß zu diesem Wagen laufen? Nicht, wer schon drin sitzt oder liegt; nicht, wer displaced ist
## (fährt gerade Fahrstuhl oder wurde vom Graviton-Strahl aus der Welt genommen: unsichtbar, Prozess aus – er liefe
## nie los, und der Wagen wartete BOARD_TIMEOUT lang mitten auf der Straße); und nicht, wer eine Etage oder mehr
## über oder unter dem Wagen steht: Vom Obergeschoss führt kein Weg auf die Straße und von der Straße keiner aufs
## Dach, nur der Aufzug. main.gd fängt den Klick auf ein Auto für Obergeschoss-Agenten ohnehin schon ab.
## Steht der Wagen auf einem DACH (Flugwagen, sky.roof_of), muss der Agent auf genau diesem Dach stehen – ein
## Nachbardach gleicher Höhe hat dieselbe Höhenzahl, ist aber genauso unerreichbar.
func _can_walk_to(agent, car) -> bool:
	if agent.in_vehicle != null or agent.is_down or bool(agent.displaced):
		return false
	var roof := _roof_of(car)
	if not roof.is_empty():
		if interiors.building_of(agent) != roof["entry"] or interiors.floor_of(agent) != int(roof["level"]):
			return false
	if Terrain.active:
		# GELÄNDE: am Hang liegen Agent und Wagen auf verschiedenen Höhen, ohne eine Etage auseinander zu sein.
		# Verglichen wird die Höhe ÜBER dem Boden: der Agent über der begehbaren Fläche (Gehweg, Hausplatte), der
		# Wagen über seinem Boden (car.ground_y; Flugwagen: Bucht, Platte oder Fahrbahn darunter).
		var a: Vector3 = agent.global_position
		var c: Vector3 = car.node.global_position
		var car_ground: float = Terrain.ground_at(c.x, c.z) if car.flyer else float(car.ground_y)
		return absf((a.y - Terrain.ground_at(a.x, a.z)) - (c.y - car_ground)) < Config.FLOOR_HEIGHT - 0.5
	return absf(agent.global_position.y - car.node.global_position.y) < Config.FLOOR_HEIGHT - 0.5


## Dach, auf dem dieser Flugwagen steht ({"entry", "level", "deck_y"}, siehe sky.roof_of) – leer bei jedem anderen
## Wagen und wenn sky oder interiors fehlen.
func _roof_of(car) -> Dictionary:
	if car == null or not car.flyer or sky == null or interiors == null or not sky.has_method("roof_of"):
		return {}
	return sky.roof_of(car)


## Warum kann in dieses Auto NICHT eingestiegen werden? "" heißt: es geht.
## Reihenfolge: der aussagekräftigste Grund zuerst – ein fliehender Wagen ist auch schnell, aber "DER FAHRER
## FLIEHT" erklärt, warum er nicht hält. target_info._can_board spiegelt diese Liste (Mauszeiger).
func _board_problem(car) -> String:
	if car == null or not traffic.cars.has(car) or not is_instance_valid(car.node) or car.crashing:
		return "NO VEHICLE"
	if traffic.is_airborne(car):
		return "THE FLYING CAR IS AIRBORNE"
	if car.driver != null or not car.occupants.is_empty():
		return "SOMEONE IS ALREADY IN THIS CAR"
	# Streifenwagen und Bulli mit Beamten an Bord (police_crews.gd, Entscheidung 2026-10-21): nicht zu kapern, solange jemand
	# drin sitzt – sind alle ausgestiegen (oder tot), geht es wieder
	if traffic.has_method("crew_inside") and int(traffic.crew_inside(car)) > 0:
		return "CREW ON BOARD"
	if _reserved(car) > 0:
		return "THE CAR IS ALREADY RESERVED"
	if car.panic_time > 0.0:
		return "THE DRIVER IS FLEEING"
	if car.speed >= Config.VEHICLE_BOARD_SPEED:
		return "CAN'T BOARD A MOVING CAR"
	return ""


## Sitzt einer der Agenten des Befehls schon in diesem Wagen? (Multiplayer Stufe 0, 2026-11-17: die Gruppe des Befehls statt
## agent.selected – die Gruppe des lokalen Spielers ist seine Auswahl)
func _ours(car, agents: Array) -> bool:
	for agent in car.occupants:
		if is_instance_valid(agent) and agents.has(agent):
			return true
	return false


func _reserved(car) -> int:
	var count := 0
	for entry: Dictionary in _boarding.values():
		if entry["car"] == car:
			count += 1
	return count


## Alle, die gerade zu diesem Wagen laufen, bekommen ihren Sitz wieder abgenommen (der Flugwagen hebt ab).
## Liefert, wie viele es waren.
func _cancel_boarders(car) -> int:
	var count := 0
	for agent in _boarding.keys():
		var entry: Dictionary = _boarding[agent]
		if entry["car"] != car:
			continue
		if is_instance_valid(agent):
			cancel_boarding(agent)
		else:
			_boarding.erase(agent)
		count += 1
	return count


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	_update_boarding(delta)
	_update_occupants(delta)
	_update_exits()
	var car = driven_car()
	if car != null and is_instance_valid(car.node):
		# follow_point: in der Salto-Wende gleitet die Kamera einmal ruhig vom Start zur Landestelle, statt die
		# Schleife (vor, zurück, zur Seite) mitzuschwingen; sonst die Wagenposition
		camera_rig.follow(traffic.follow_point(car), delta)
	_update_sky_camera(car)


## FLUGHÖHE IN DIE KAMERA. Der Pivot liegt sonst auf der Straße (bzw. der Etage) – 25 m unter einem
## fliegenden Wagen rutschte der an den oberen Bildrand, bei nahem Zoom ganz aus dem Bild. Solange der
## gefahrene Wagen fliegt, steht der Pivot deshalb JEDES Bild auf seiner Höhe (beim Starten und Landen ändert
## sie sich laufend; camera_rig zieht weich nach). Die ABSOLUTE Höhe (sky.pivot_height: Wagenunterkante), nicht
## die über dem Boden darunter: Im Sinkflug auf ein Dach ist der Boden das Deck, und der Pivot fiele 40 m tief,
## während der Wagen oben schwebt. main._update_camera_floor lässt die Höhe in dieser Zeit in Ruhe. Beim
## Übergang zurück (gelandet, ausgestiegen, Auswahl gewechselt) einmal 0 – und sky_camera_done, damit main sofort
## die richtige Etage nachträgt (auf dem Dach: dessen Höhe) statt erst beim nächsten Ereignis.
func _update_sky_camera(car) -> void:
	var flying := false
	if car != null and sky != null and is_instance_valid(car.node):
		flying = traffic.is_airborne(car)
	if flying:
		var height: float = sky.pivot_height(car) if sky.has_method("pivot_height") else sky.altitude(car)
		# GELÄNDE: pivot_height zählt ÜBER DEM BODEN – camera_rig legt Terrain.ground_at unter dem Pivot darunter.
		# sky.pivot_height ist absolut und wird darum um den Boden unter dem Wagen gekürzt (altitude ist schon
		# relativ). Ohne Gelände unverändert.
		if Terrain.active and sky.has_method("pivot_height"):
			var at: Vector3 = car.node.global_position
			height -= Terrain.ground_at(at.x, at.z)
		camera_rig.pivot_height = maxf(height, 0.0)
		_sky_camera = true
	elif _sky_camera:
		_sky_camera = false
		camera_rig.pivot_height = 0.0
		sky_camera_done.emit()


## Agenten auf dem Weg zur Tür: Wagen anhalten, Türpunkt nachführen, an der Tür einsteigen.
func _update_boarding(delta: float) -> void:
	for agent: Node3D in _boarding.keys():
		if not _boarding.has(agent):
			continue
		var entry: Dictionary = _boarding[agent]
		var car = entry["car"]
		if not is_instance_valid(agent) or agent.is_dead or agent.is_down or agent.is_psycho():
			cancel_boarding(agent)   # Psycho: steigt nicht beim Vorbeirennen ein
			continue
		if not traffic.cars.has(car) or not is_instance_valid(car.node):
			cancel_boarding(agent)
			_post("CAR DESTROYED", COL_WARN, agent)
			continue
		entry["time"] += delta
		# Der Wagen wartet (Bremslichter gehen von selbst an). Ein "nein" heißt meist nur: er rollt noch durch die
		# Kurve. Flieht der Fahrer aber in Panik oder ist der Flugwagen abgehoben, hält er nie mehr für uns an.
		if not traffic.halt_for_boarding(car, HALT_REFRESH):
			if traffic.is_airborne(car):
				cancel_boarding(agent)
				_post("TAKEOFF – BOARDING CANCELLED", COL_WARN, agent)
				continue
			if car.panic_time > 0.0:
				cancel_boarding(agent)
				_post("THE DRIVER IS FLEEING", COL_WARN, agent)
				continue
		# Kein Abbruch bei Tempo: Ein angeklickter Wagen rollt noch ein paar Meter aus, bevor er steht.
		# Weg ist er erst, wenn er trotz halt() davonfährt (z. B. lahmgelegt) oder es einfach zu lange dauert.
		if entry["time"] > BOARD_TIMEOUT or agent.global_position.distance_to(car.node.global_position) > 60.0:
			cancel_boarding(agent)
			_post("THE CAR IS GONE", COL_WARN, agent)
			continue
		# Beamte sind inzwischen wieder eingestiegen (police_crews.gd): dann nicht mehr
		if traffic.has_method("crew_inside") and int(traffic.crew_inside(car)) > 0:
			cancel_boarding(agent)
			_post("CREW ON BOARD", COL_WARN, agent)
			continue
		var door: Vector3 = entry["door"]
		var distance := Vector2(agent.global_position.x - door.x, agent.global_position.z - door.z).length()
		if distance > Config.VEHICLE_DOOR_REACH:
			entry["wait"] = 0.0
			# Der Wagen rollt beim Bremsen noch: Türpunkt nachführen, solange der Agent unterwegs ist
			if car.speed > 0.2:
				_send_to_door(agent)
			continue
		if car.speed > 0.5:
			continue  # der Wagen rollt noch aus: an der Tür warten, niemand springt auf ein fahrendes Auto
		# An der Tür: kurz stehen bleiben (Türgeräusch), dann verschwindet der Agent im Wagen
		if entry["wait"] <= 0.0 and sfx != null:
			sfx.play_at(Config.SFX_DOOR, door)
		entry["wait"] += delta
		if entry["wait"] >= Config.VEHICLE_DOOR_TIME:
			_embark(agent, car)


## Insassen: Position = Wagenposition, Schaden am Wagen geht anteilig durch, Tote werden hinausgelegt.
func _update_occupants(_delta: float) -> void:
	for car in _by_node.values():
		if not traffic.cars.has(car) or not is_instance_valid(car.node):
			continue
		if car.occupants.is_empty():
			_release(car)
			continue
		var at: Vector3 = car.node.global_position
		# Auf dem Boden unter dem Wagen (mit Gelände dessen begehbare Oberkante, sonst wie früher y = 0)
		var floor_y := Terrain.ground_at(at.x, at.z) if Terrain.active else 0.0
		var seats: Array = car.occupants.duplicate()  # Sitzordnung VOR dem ersten Hinauslegen, siehe _disembark
		for agent in seats:
			if not is_instance_valid(agent):
				car.occupants.erase(agent)
				continue
			agent.global_position = Vector3(at.x, floor_y, at.z)
			if agent.is_dead:
				_disembark(agent, car, seats.find(agent))  # Leiche neben den Wagen legen, nicht unsichtbar mitfahren
		_pass_damage(car)


## Schaden am Wagen (Beschuss, Explosionen) trifft die Insassen zu einem Teil mit; vor der Zerstörung warnen.
func _pass_damage(car) -> void:
	var before: float = _health.get(car, car.health)
	_health[car] = car.health
	if car.health < before:
		var share: float = (before - car.health) * Config.VEHICLE_OCCUPANT_DAMAGE
		for agent in car.occupants.duplicate():
			agent.apply_damage(share, -car.heading, false)
	var ratio: float = car.health / TrafficScript.CAR_HEALTH
	if ratio < Config.VEHICLE_BURN_WARNING and not _warned.has(car):
		_warned[car] = true
		# In der Luft hilft "aussteigen" nicht – erst muss er runter (Klick auf den Wagen = landen und aussteigen)
		if traffic.is_airborne(car):
			_post("FLYING CAR ON FIRE – LAND!", COL_WARN, _car_subject(car))
		else:
			_post("VEHICLE ON FIRE – EXIT!", COL_WARN, _car_subject(car))


## Wartende Aussteiger: Sobald der Wagen steht (und nicht auf der Kreuzung), steigen sie aus.
func _update_exits() -> void:
	for car in _exits.keys():
		if _exit_now(car):
			_exits.erase(car)


## Steigen die Wartenden dieses Wagens JETZT aus? true = erledigt (der Eintrag kann weg), false = weiter warten.
## Flugwagen: erst, wenn er wirklich steht – sky_cars setzt beim Aufsetzen set_parked(true). Solange er fliegt
## oder sinkt, wartet man; halt_for_boarding bremst ihn in der Luft nicht, die Landung führt sky_cars.
func _exit_now(car) -> bool:
	if not traffic.cars.has(car) or not is_instance_valid(car.node):
		return true
	if car.flyer:
		if not car.parked:
			return false
	elif car.speed > 0.4:
		traffic.halt_for_boarding(car, HALT_REFRESH)
		return false
	var waiting: Array = _exits[car]
	var seats: Array = car.occupants.duplicate()  # Sitzordnung VOR dem ersten Aussteigen, siehe _disembark
	for agent in waiting.duplicate():
		if is_instance_valid(agent) and agent.in_vehicle == car:
			_disembark(agent, car, seats.find(agent))
	return true


## sky_cars meldet: Der Flugwagen steht (set_parked(true) ist erfolgt). Sofort aussteigen lassen statt erst im
## nächsten Bild – das Signal kommt aus traffic._process, _disembark fasst traffic.cars aber nicht an.
func _on_sky_landed(car) -> void:
	if _exits.has(car) and _exit_now(car):
		_exits.erase(car)


## Banner-Texte des Flugleitstands (STARTET, SCHWEBT ÜBER DEM ZIEL, LANDET, ...).
func _on_flight_message(text: String, warn: bool) -> void:
	_post(text, COL_WARN if warn else COL_INFO)


## sky_cars meldet: Das Haus unter diesem auf dem Dach STEHENDEN Flugwagen stürzt ein (entry ist schon abgemeldet),
## gleich danach fällt der Wagen. Die Insassen steigen vorher aus und stehen vor der Tür auf dem Gehweg – genau wie
## jeder, der daneben auf dem Deck stand (building_interiors.remove_building). Sonst stürbe sicher, wer drin sitzt:
## Den Absturz überlebt kein Insasse (traffic._kill_crash_victims). Die Kamera gehört danach wieder der Etage der
## Auswahl (sky_camera_done – im Wagen auf dem Dach stand der Pivot auf dem Deck, main._update_camera_floor).
func _on_sky_roof_lost(car, entry) -> void:
	if car.occupants.is_empty() or interiors == null or not interiors.has_method("outside_spot"):
		return
	var spot: Vector3 = interiors.outside_spot(entry, car.node.global_position)
	var seats: Array = car.occupants.duplicate()   # Sitzordnung VOR dem ersten Aussteigen, siehe _disembark
	for agent in seats:
		if is_instance_valid(agent):
			_disembark(agent, car, seats.find(agent), spot)
	_exits.erase(car)
	_release(car)
	_post("ROOF COLLAPSING – EVERYONE OUT", COL_WARN, seats)
	sky_camera_done.emit()


# ==============================================================================
#  EIN- UND AUSSTEIGEN
# ==============================================================================

## Türpunkt bestimmen und den Agenten als ganz normalen Laufbefehl hinschicken.
func _send_to_door(agent) -> void:
	var entry: Dictionary = _boarding[agent]
	var door := _side_spot(entry["car"], entry["seat"])
	entry["door"] = door
	agent.move_to(door)


## Punkt neben dem Wagen für Sitz seat: Fahrertür links vorn, dann rechts vorn, hinten links, hinten rechts.
## Liegt die Seite in einer Hauswand (NavMesh-Punkt weit weg), wird die Gegenseite genommen.
## exit = true: ALLE steigen auf der BORDSTEINSEITE aus (rechts, +X lokal), nebeneinander im Abstand
## EXIT_SPACING um die Wagenmitte – nicht in die Fahrspur, in der gleich wieder Verkehr rollt. Rückfall links,
## dann direkt am Wagen. NIEMAND landet vor der Stoßstange: Wer vor dem eigenen Wagen steht, ist für traffic.gd
## eine stehende Figur im Weg – der Wagen hielte vor ihm an und müsste wenden, um wegzukommen.
## Flugwagen AUF EINEM DACH: dieselben Wunschpunkte, eingerastet auf die Navigation des Decks
## (interiors.snap_to_level) – navigation.closest_point kennt nur die Stadt und landete auf der Straße darunter.
## Nur die beiden Seiten, und der eingerastete Punkt muss ROOF_DOOR_CLEAR neben der Karosserie liegen: Die
## Navigation des Decks ist OHNE den Wagen gebacken und liegt auch unter ihm – der Notfall "direkt am Wagen" rastete
## dort praktisch immer ein, und auf einem knappen Deck stiegen alle mitten im Wagen aus. Rückfall: vor der
## Aufzugstür (lift_spot), der Punkt, an dem das Deck sicher begehbar ist und nie ein Wagen steht (LIFT_KEEP).
## AM BODEN zählt ein eingerasteter Punkt nur, wenn er IM FREIEN (_outdoors) und neben der Karosserie liegt: Breite
## Wagen (Taxi, Laster, Transporter, 3,3–3,5 m) stehen am Bordstein bis 6,4 m von der Straßenmitte, ihr Wunschpunkt
## auf der Bordsteinseite lag bei 7,2–7,4 m – HINTER der Fassade (6,5 m). closest_point kennt keine Layer und rastete
## dort in den Erdgeschoss-Streifen des Nachbarhauses ein. Dann gilt die Gegenseite (Fahrbahn), zuletzt dieselbe
## Seite einen Meter weiter draußen; "direkt am Wagen" gibt es am Boden nicht mehr (läge immer unter ihm).
func _side_spot(car, seat: int, exit := false) -> Vector3:
	if TrafficScript.seats_of(car) > 4 and _roof_of(car).is_empty():
		return _big_spot(car, seat, exit)   # Polizei-Bulli: 8 Sitze, Heck und zwei Reihen
	var side := -1.0 if seat % 2 == 0 else 1.0     # Vorwärts = -Z, links = -X (Fahrerseite, Rechtsverkehr)
	var along: float = -car.half_length * 0.25 if seat < 2 else car.half_length * 0.4
	if exit:
		side = 1.0
		var seats: int = TrafficScript.seats_of(car)
		along = (float(clampi(seat, 0, seats - 1)) - float(seats - 1) * 0.5) * EXIT_SPACING
		along = clampf(along, -car.half_length * 0.8, car.half_length * 0.8)
	var roof := _roof_of(car)
	var xform: Transform3D = car.node.global_transform
	for attempt in 3:
		if attempt == 2 and not roof.is_empty():
			break
		var local: Vector3 = Vector3(side * (car.half_width + DOOR_SIDE), 0.0, along)
		if attempt == 1:
			local.x = -local.x        # andere Seite
		elif attempt == 2:
			local.x = -side * (car.half_width + DOOR_SIDE + 1.0)  # Notfall: Gegenseite, weiter draußen
		var wish: Vector3 = xform * local
		var spot := Vector3.INF
		if roof.is_empty():
			# auf den Boden neben dem Wagen (mit Gelände Gehweg bzw. Fahrbahn dort – am Hang läge y = 0 metertief
			# darunter und closest_point rastete irgendwo ein)
			wish.y = Terrain.ground_at(wish.x, wish.z) if Terrain.active else 0.0
			spot = navigation.closest_point(wish)
			if not _outdoors(spot) or _under_car(car, xform, spot):
				continue
		else:
			spot = interiors.snap_to_level(roof["entry"], int(roof["level"]), wish, true)
			if not spot.is_finite() or _under_car(car, xform, spot):
				continue
		if Vector2(spot.x - wish.x, spot.z - wish.z).length() < SNAP_TOLERANCE:
			return spot
	if not roof.is_empty():
		var lift: Vector3 = interiors.lift_spot(roof["entry"], int(roof["level"]))
		if lift.is_finite():
			return lift
		return interiors.snap_to_level(roof["entry"], int(roof["level"]), car.node.global_position)
	var fallback: Vector3 = navigation.closest_point(car.node.global_position)
	return fallback


## TÜRPUNKTE DES BULLIS (mehr als 4 Sitze, nur am Boden – der Bulli fliegt nie): Mit der Regel oben fielen von 8 Aussteigern
## je zwei auf denselben Punkt (Abstand 1 m, auf ±0,8 · halbe Länge geklemmt: −1,92 −1,92 −1,5 … 1,92 1,92). Jetzt:
##   Sitz 0–3: Seitentür am Bordstein (+X) nebeneinander im Abstand EXIT_SPACING (−1,5 … +1,5 m),
##   Sitz 4–7: Hecktür (+Z, hinten), zwei Reihen zu je zwei (x = ±BIG_REAR_X, z = hl + BIG_REAR_GAP + Reihe · 1 m).
## Rückfälle je Sitz: Fahrbahnseite (−X), dann zweite Reihe am Bordstein. Beim AUSSTEIGEN merkt sich jeder Wagen die in diesem
## Bild schon vergebenen Punkte (_big_taken): Kein Punkt liegt näher als BIG_SPOT_MIN an einem anderen – auch wenn mehrere
## Wünsche auf denselben Navigationspunkt einrasten. Einsteigen: dieselben Wunschpunkte, ohne Merkliste (Türen dürfen sich teilen).
const BIG_REAR_X := 0.6
const BIG_REAR_GAP := 0.85
const BIG_SPOT_MIN := 0.8
var _big_taken := {}   # Wagen -> [Bildnummer, Array der vergebenen Punkte]


func _big_spot(car, seat: int, exit: bool) -> Vector3:
	var hw: float = car.half_width
	var hl: float = car.half_length
	var door := hw + DOOR_SIDE
	var wishes: Array[Vector3] = []
	if seat < 4:
		var along := (float(seat) - 1.5) * EXIT_SPACING
		if not exit:
			along = -hl * 0.25 if seat < 2 else hl * 0.4
		var first := 1.0 if exit else (-1.0 if seat % 2 == 0 else 1.0)
		wishes.append(Vector3(first * door, 0.0, along))
		wishes.append(Vector3(-first * door, 0.0, along))
		wishes.append(Vector3(first * (door + 1.0), 0.0, along))
	else:
		var k := clampi(seat - 4, 0, 3)
		var row := floori(k / 2.0)
		var x := BIG_REAR_X if k % 2 == 0 else -BIG_REAR_X
		wishes.append(Vector3(x, 0.0, hl + BIG_REAR_GAP + float(row)))
		wishes.append(Vector3(-(door + 1.0), 0.0, (float(k) - 1.5) * EXIT_SPACING))
		wishes.append(Vector3(door + 1.0, 0.0, (float(k) - 1.5) * EXIT_SPACING + 0.5))
	var taken: Array = []
	if exit:
		var frame := Engine.get_process_frames()
		var entry: Array = _big_taken.get(car, [])
		if entry.is_empty() or int(entry[0]) != frame:
			entry = [frame, []]
			_big_taken[car] = entry
			for old in _big_taken.keys():
				if int(_big_taken[old][0]) != frame:
					_big_taken.erase(old)   # alte Bilder fallen weg (die Liste bleibt klein)
		taken = entry[1]
	var xform: Transform3D = car.node.global_transform
	for local: Vector3 in wishes:
		var wish: Vector3 = xform * local
		wish.y = Terrain.ground_at(wish.x, wish.z) if Terrain.active else 0.0
		var spot: Vector3 = navigation.closest_point(wish)
		if not _outdoors(spot) or _under_car(car, xform, spot):
			continue
		if Vector2(spot.x - wish.x, spot.z - wish.z).length() >= SNAP_TOLERANCE:
			continue
		var free := true
		for other: Vector3 in taken:
			if Vector2(spot.x - other.x, spot.z - other.z).length() < BIG_SPOT_MIN:
				free = false
				break
		if not free:
			continue
		if exit:
			taken.append(spot)
		return spot
	var fallback: Vector3 = navigation.closest_point(car.node.global_position)
	return fallback


## Liegt der Punkt der Stadtkarte im Freien – Gehweg, Zebrastreifen oder Fahrbahn? Nicht im Erdgeschoss-Streifen
## oder Türdurchgang eines Hauses (dieselbe Abfrage wie navigation.is_walkway, um die Fahrbahn erweitert).
func _outdoors(p: Vector3) -> bool:
	if navigation == null or not navigation.is_inside_tree():
		return true
	var region: RID = NavigationServer3D.map_get_closest_point_owner(navigation.get_world_3d().navigation_map, p)
	for outdoor: NavigationRegion3D in [navigation.sidewalks, navigation.crosswalks, navigation.streets]:
		if outdoor != null and region == outdoor.get_rid():
			return true
	return false


## Liegt p (Welt) in der Grundfläche des Wagens (Lage und Drehung xform) samt ROOF_DOOR_CLEAR ringsum?
static func _under_car(car, xform: Transform3D, p: Vector3) -> bool:
	var local: Vector3 = xform.affine_inverse() * p
	return absf(local.x) < float(car.half_width) + ROOF_DOOR_CLEAR \
		and absf(local.z) < float(car.half_length) + ROOF_DOOR_CLEAR


## Auf welcher Seite des Wagens liegt p? +1 = rechts, -1 = links (Kipprichtung beim Ein- und Aussteigen).
## Rechts ist (cos yaw, 0, -sin yaw) – vorwärts -Z wie überall.
static func _door_side(car, p: Vector3) -> float:
	var rel: Vector3 = p - car.node.global_position
	var yaw: float = car.yaw
	return signf(rel.x * cos(yaw) - rel.z * sin(yaw))  # +1 = rechts


## Der Agent verschwindet im Wagen: unsichtbar, ohne Kollision, ohne eigene Physik.
## (Vorbild: combat._displace – dieselben vier Zeilen, damit es sich überall gleich verhält.)
func _embark(agent, car) -> void:
	cancel_boarding(agent)
	if not traffic.cars.has(car):
		return
	agent.move_to(agent.global_position)  # Pfad beenden, sonst zeichnet agent_paths eine Linie quer durch die Stadt
	agent.in_vehicle = car
	agent.visible = false
	if agent.has_method("end_squat"):
		agent.end_squat()  # sonst stiege er Minuten später gehockt wieder aus
	agent.process_mode = Node.PROCESS_MODE_DISABLED
	agent.get_node("Collision").set_deferred("disabled", true)
	agent.nav_agent.avoidance_enabled = false  # sonst weichen Passanten einem unsichtbaren Körper aus
	car.occupants.append(agent)
	if not car.flyer:
		traffic.hover_kick(car, -BOARD_HEAVE, 0.0, -_door_side(car, agent.global_position) * BOARD_ROLL)
	_by_node[car.node] = car
	_health[car] = car.health
	# Wer drin sitzt, bestimmt: Eine Panik des Vorbesitzers (Flucht, Warnblinker) oder ein laufendes
	# Durchfahren im Gefecht endet mit dem Einsteigen.
	car.panic_time = 0.0
	car.rush_time = 0.0
	if car.driver == null:
		car.driver = agent
		car.base_max_speed = car.max_speed
		car.max_speed = Config.VEHICLE_PLAYER_SPEED
		# Flugwagen gehören niemandem: Sie stehen für den Trupp bereit (das Skycab am Start ist immer belegt) –
		# Einsteigen ist kein Diebstahl, weder Aufmerksamkeit noch ein Besitzer, der angreift oder die Polizei ruft
		if not car.flyer:
			_report_theft(agent, car)
		# Bei weit herausgezoomter Kamera ist ein fahrendes Auto nur ein Punkt. set_zoom statt distance:
		# seit der Zoom gedämpft ist, zöge ein direkt gesetzter Abstand sofort wieder zum alten Ziel zurück.
		if camera_rig.distance > 55.0:
			camera_rig.set_zoom(Config.ZOOM_DEFAULT)
		var what := "THE FLYING CAR" if car.flyer else "THE VEHICLE"
		_post("AGENT %d TAKES OVER %s (CLICK THE CAR: EXIT)" % [agent.number, what], COL_INFO, agent)
	traffic.wake_car(car, 8.0)
	# Der Wagen wartet auf den Fahrbefehl, statt weiterzurollen. Ein Flugwagen steht ohnehin auf seiner
	# Bucht (parked) – seinen Zustand führt sky_cars, die Spurlogik von park() braucht er nicht.
	if not car.flyer:
		traffic.park(car)
	_occupants_refresh(car)


## Der Agent steht wieder neben dem Wagen (Umkehrung von _embark).
## seat: fester Platz in der Sitzordnung. Steigen mehrere im selben Bild aus, muss der Aufrufer ihn aus der
## Ordnung VOR dem ersten Aussteigen nehmen – sonst rückt jeder auf Platz 0 nach und alle landen auf
## demselben Punkt. -1 = aus der aktuellen Liste.
## at: fester Ausstiegspunkt statt neben dem Wagen (Einsturz unter einem Dach-Wagen: vor der Tür, _on_sky_roof_lost) –
## dann auch keine Anmeldung auf dem Dach.
func _disembark(agent, car, seat := -1, at := Vector3.INF) -> void:
	if seat < 0:
		seat = maxi(0, car.occupants.find(agent))
	car.occupants.erase(agent)
	agent.in_vehicle = null
	var roof: Dictionary = _roof_of(car) if not at.is_finite() else {}
	var spot: Vector3 = _side_spot(car, seat, true) if not at.is_finite() else at
	# Wrack (_on_car_wrecked): nicht mehr im Verkehr, kein Kissen. spot endlich: ein INF ergäbe NaN in den Federn.
	if not car.flyer and traffic.cars.has(car) and is_instance_valid(car.node) and spot.is_finite():
		traffic.hover_kick(car, EXIT_HEAVE, 0.0, _door_side(car, spot) * EXIT_ROLL)
	agent.global_position = spot + Vector3(0.0, EXIT_LIFT, 0.0)
	agent.visible = true
	agent.process_mode = Node.PROCESS_MODE_INHERIT
	agent.get_node("Collision").set_deferred("disabled", agent.is_down)
	agent.nav_agent.avoidance_enabled = not agent.is_down
	if not roof.is_empty():
		# Auf dem Dach: dort anmelden wie nach einer Aufzugsfahrt (Etagenkarte, Gebäude, Etage, floor_changed ->
		# Kamera-Pivot aufs Dach) – VOR move_to, damit das Ziel schon auf der Karte des Decks gesetzt wird. Ohne die
		# Anmeldung fände der 0,1-s-Takt ihn "neu im Haus" und meldete einen Türdurchgang samt Einbruch.
		interiors.arrive_on_level(agent, roof["entry"], int(roof["level"]))
	agent.move_to(spot)  # stehen bleiben statt loszulaufen
	if car.driver == agent:
		car.driver = car.occupants[0] if not car.occupants.is_empty() else null
	if sfx != null and is_instance_valid(car.node):
		sfx.play_at(Config.SFX_DOOR, spot)
	_occupants_refresh(car)


## Insassen-Rigs des Wagens sofort neu setzen (car_occupants.gd; ohne den Knoten – SW2_OCCUPANTS=0 – nichts).
func _occupants_refresh(car) -> void:
	var occ := CarOccupants.instance()
	if occ != null:
		occ.call("refresh", car)


## Letzter Insasse raus (ausgestiegen oder tot hinausgelegt).
##   Bodenwagen: traffic.abandon parkt ihn – steht er schon am Bordstein, sofort; sonst rollt er per Autopilot
##               zum nächsten freien Bordsteinplatz voraus. Früher stand hier clear_route, und der leere Wagen
##               fuhr als Geisterauto im Verkehr weiter.
##   Flugwagen:  gelandet bleibt er einfach stehen (parked). Stirbt die Besatzung in der Luft, landet er
##               selbst auf der nächsten freien Bucht (sky.autoland) – ein Absturz (crashing) läuft ohnehin.
## clear_route braucht es hier gar nicht mehr: Der einzige Fall ohne abandon ist der ZERSTÖRTE Wagen
## (_on_car_wrecked), und der steht schon nicht mehr in traffic.cars – dort ist weder zu parken noch eine
## Route zu löschen.
func _release(car) -> void:
	car.driver = null
	# Tempo des Vorbesitzers zurück (in _embark gesichert; früher erledigte das clear_route)
	if car.base_max_speed > 0.0:
		car.max_speed = car.base_max_speed
		car.base_max_speed = 0.0
	if traffic.cars.has(car):
		if not car.flyer:
			traffic.abandon(car)
		elif traffic.is_airborne(car) and not car.crashing and sky != null:
			sky.autoland(car)
	_by_node.erase(car.node)
	_health.erase(car)
	_warned.erase(car)


func _drive_to(car, target: Vector3, aim := Vector3.INF) -> void:
	# FLUGWAGEN ZUERST – vor jedem set_parked: Er startet selbst von seiner Bucht (sky_cars), und set_parked(false)
	# samt Spurplanung ist für ihn falsch. Er fliegt über dem Straßennetz hin und schwebt dort, bis ein neuer
	# Klick kommt oder jemand aussteigen will. aim (Treffer an einem Haus) wird sein Klickziel: So landet er beim
	# Aussteigen auf dem Dach, das angeklickt wurde.
	if car.flyer:
		if sky == null or not sky.fly_to(car, target, aim):
			_post("NO FLIGHT PATH", COL_WARN, _car_subject(car))
			return
		_exits.erase(car)  # ein Flugbefehl hebt eine wartende Landung zum Aussteigen auf
		# Wer noch zur Tür unterwegs war, bleibt am Boden: Ein Flugwagen wartet nicht mit offener Tür in der Luft
		if _cancel_boarders(car) > 0:
			_post("TAKEOFF – BOARDING CANCELLED", COL_WARN, _car_subject(car))
		return
	# Bodenwagen: abgestellt -> er hebt ab und fädelt ein; am Bordstein eingeparkt -> zurück auf die Spur.
	# route_start kennt beides und sagt, ab welcher Kreuzung geplant wird (die Kurve direkt vor ihm ist noch
	# ersetzbar, solange er sie nicht reserviert hat – so wendet ein Klick hinter den Wagen an der nächsten
	# Kreuzung, statt um den Block zu fahren).
	# Planen und Übergeben macht traffic.drive_to (Raster: route_start + RoadRouter + set_route wie bisher; freie Karte:
	# Spurgraph, graph_traffic.gd).
	traffic.prepare_drive(car)
	if not traffic.drive_to(car, target):
		_post("NO ROAD LEADS THERE", COL_WARN, _car_subject(car))
		return
	_exits.erase(car)  # ein Fahrbefehl hebt einen wartenden Ausstieg auf


# ==============================================================================
#  ZERSTÖRUNG UND AUFMERKSAMKEIT
# ==============================================================================

## Der Wagen ist zerstört: Insassen SOFORT hinauswerfen – die Explosion folgt im selben Frame
## (traffic.destroy_car: erst car_wrecked, dann car_destroyed -> combat._explode) und trifft sie dann
## auf dem normalen Weg, mit Wegschleudern und halbem Schaden.
func _on_car_wrecked(node: Node3D) -> void:
	var car = _by_node.get(node)
	if car == null:
		return
	# Alle im selben Bild: jeder auf SEINEN Platz der Sitzordnung davor (sonst rückten alle auf Platz 0 nach)
	var seats: Array = car.occupants.duplicate()
	for agent in seats:
		_disembark(agent, car, seats.find(agent))
	_post("VEHICLE DESTROYED", COL_WARN, seats)
	_release(car)


## Schwarzes Loch (Graviton Gun, combat/black_holes.gd): Der Wagen wird gleich eingesaugt. Alle Insassen SOFORT
## hinaus, wie beim zerstörten Wagen – das Loch zieht danach Wagen und Agenten einzeln (Wunsch 2026-09-25: "meine
## Agenten können auch reingerissen werden, alles").
func _on_car_seizing(node: Node3D) -> void:
	var car = _by_node.get(node)
	if car == null:
		return
	var seats: Array = car.occupants.duplicate()
	for agent in seats:
		_disembark(agent, car, seats.find(agent))
	_post("CAUGHT BY THE BLACK HOLE", COL_WARN, seats)
	_release(car)


func _on_person_run_over(car, walker) -> void:
	if car.driver == null or notoriety == null or walker == null:
		return
	var amount: float = Config.VEHICLE_RUN_OVER_KILL if walker.is_dead else Config.VEHICLE_RUN_OVER_HURT
	notoriety.report(car.driver, amount, walker.global_position)


## Ein Fahrzeug wegzunehmen fällt auf – ein Einsatzfahrzeug deutlich mehr.
func _report_theft(agent, car) -> void:
	if notoriety == null:
		return
	if bystanders != null:
		bystanders.car_stolen(agent, car)   # sieht es jemand, wird er zum Besitzer und reagiert
	var official: bool = car.type_name in ["police", "ambulance", "van", "fire"]
	var amount: float = Config.VEHICLE_THEFT_NOTORIETY_DUTY if official else Config.VEHICLE_THEFT_NOTORIETY
	notoriety.report(agent, amount, car.node.global_position)


## subject (Multiplayer Stufe 3, 2026-11-18): Agent bzw. Gruppe (Insassen, Befehl), deren Besitzer die Meldung bekommt
## (notoriety_banner.post_for; leere Gruppe = lokaler Spieler); null = lokal wie bisher (Flugleitstand ohne Wagenangabe).
func _post(text: String, color: Color, subject = null) -> void:
	if banner != null:
		if subject != null and banner.has_method("post_for"):
			banner.post_for(subject, text, color)
		else:
			banner.post(text, color)


## Wem gehört eine Wagen-Meldung (Multiplayer Stufe 3, 2026-11-18)? Der erste Agent unter den Insassen, sonst einer, der gerade zu
## diesem Wagen geht; niemand = leere Gruppe (lokaler Spieler, wie bisher).
func _car_subject(car) -> Variant:
	if car != null:
		for agent in car.occupants:
			if is_instance_valid(agent):
				return agent
		for agent in _boarding.keys():
			if is_instance_valid(agent) and _boarding[agent]["car"] == car:
				return agent
	return []


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): KAMERA FOLGT DEM PUPPENWAGEN (VERTRAG mp2 §3.2)
# ==============================================================================
## Beim Mitspieler steigt niemand lokal ein (Befehle gehen zum Host, der Handler läuft nicht): Einsteigen, Insassen und Aussteigen
## rechnet der Host. Hier bleibt nur: Sitzt ein ausgewählter Agent in einem Puppenwagen (agent.in_vehicle aus dem AGENT-STATE oder
## traffic.puppet_car_of), folgt die Kamera dem Wagen; fliegt er, steht der Pivot auf seiner Höhe. Dafür läuft das eigene _process
## NICHT mehr, sondern ein kleiner Kindknoten (PuppetCam), den es nur im Puppen-Modus gibt – im Einzelspieler kein zusätzlicher
## Code je Bild. process_priority 101: nach dem Replikator (100), die Kamera folgt der Lage desselben Bilds.
class PuppetCam extends Node:
	var vc = null

	func _process(delta: float) -> void:
		if vc != null and is_instance_valid(vc):
			vc.puppet_process(delta)


var _puppet_cam: Node = null


## traffic.set_puppet_mode schaltet das mit (Mitspieler bei GO).
func set_puppet_mode(on: bool) -> void:
	if on == (_puppet_cam != null):
		return
	set_process(not on)
	if on:
		var cam := PuppetCam.new()
		cam.name = "PuppetCam"
		cam.vc = self
		cam.process_priority = 101
		add_child(cam)
		_puppet_cam = cam
	else:
		_puppet_cam.queue_free()
		_puppet_cam = null


## Je Bild im Puppen-Modus: Kamera folgt dem Wagen der Auswahl. Die Flughöhe kommt aus der Lage des Knotens – eine Puppe fliegt
## nicht selbst, sky.pivot_height kennt für im Spiel entstandene Flugwagen gar keinen Flugzustand.
func puppet_process(delta: float) -> void:
	var car = driven_car()
	if car == null and traffic != null and traffic.has_method("puppet_car_of"):
		for agent in squad.selected_agents():
			car = traffic.puppet_car_of(agent)
			if car != null:
				break
	if car != null and is_instance_valid(car.node):
		camera_rig.follow(traffic.follow_point(car), delta)
	var flying: bool = car != null and is_instance_valid(car.node) and traffic.is_airborne(car)
	if flying:
		var at: Vector3 = car.node.global_position
		var height := at.y
		if Terrain.active:
			height -= Terrain.ground_at(at.x, at.z)
		camera_rig.pivot_height = maxf(height, 0.0)
		_sky_camera = true
	elif _sky_camera:
		_sky_camera = false
		camera_rig.pivot_height = 0.0
		sky_camera_done.emit()
