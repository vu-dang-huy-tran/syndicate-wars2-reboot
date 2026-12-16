extends Node3D
## crowd_spawner.gd – Wartet, bis das NavMesh bereit ist, und verteilt dann Passanten
## mit zufälliger Rolle und zufälligem Geschlecht über die Stadt.
## Nachschub: Wer stirbt, bleibt Config.REPOP_CORPSE_TIME liegen; danach wandert seine Rolle in eine
## Warteschlange. Ein eigener Takt (Config.REPOP_INTERVAL) holt daraus höchstens EINEN Nachrücker je Schlag:
## BEWOHNER (Zivilisten, Ärzte) treten aus der Tür eines HOCHHAUSES (dort wohnen die Leute), bevorzugt in
## Config.REPOP_CAMERA_RANGE zur Kamera – nah genug, dass man es sieht, aber nicht direkt vor der Nase.
## FRAKTIONSLEUTE (Polizei, Punks, Miliz, Church, fremdes Syndikat) kommen aus keinem Haus: Ein Space-Shuttle
## (dropship.gd) bringt sie zur Zentrale ihrer Fraktion, und erst beim Aussteigen entsteht die Figur. Ist die
## Zentrale eingestürzt, fliegt kein Shuttle und es kommt niemand. Obergrenzen: Config.NPC_COUNT
## Stadtbevölkerung, Config.HOSTESS_COUNT Hostessen, dazu Config.REPOP_MAX_PER_MINUTE als gleitendes
## Fenster – nach einem Massaker füllt sich die Stadt langsam wieder, nicht auf einen Schlag. Bestellte, noch
## fliegende Shuttles zählen bei beiden Decken schon mit, damit zwei Lieferungen zugleich sie nie sprengen.
## NETZ-IDs (Multiplayer Stufe 0, 2026-11-17): Die Startbevölkerung bekommt Aufbau-IDs aus dem Index ihrer EIGENEN Startschleife
## (NetIds.build_id(KIND_PED, i) bzw. KIND_HOSTESS, j) – auf zwei Rechnern dieselbe Zahl, ohne Übertragung. Alles, was später
## entsteht (Nachrücker, Shuttle-Fracht, spawn_unit, Etagenbewohner), bekommt eine Spiel-ID. _next_index taugt dafür nicht
## (spawn_unit zählt mit). Kein Zufallszug dazu. Türwahl der Nachrücker (REPOP_CAMERA_RANGE) misst zum nächsten Pivot aller Sichten.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Pedestrian = preload("res://scripts/characters/pedestrian.gd")
const SoftCoat = preload("res://scripts/characters/soft_coat.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Freie Karte (city.base = "freeform"): keine Stammplätze für Hostessen (_spawn_hostess)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## SAAT DES STADTLEBENS (Nutzer 2026-10-20: „bürger bewegen sich zufällig aber wenn ich die map restarte dann bewegen sie sich
## gleich. arbeite mit seeds“ – „der seed bleibt für jede map gleich, kann aber im editor geändert werden“): Startplätze,
## Nachschub, Hostessen und Waffen würfeln aus der Lebens-Saat der Karte (LifeSeed.mix), nie aus CITY_SEED + Versatz. Rollen,
## Geschlecht und Körper bleiben beim Stadtwürfel (_ctx.rng) – wer in dieser Stadt wohnt, ändert sich mit der Saat nicht.
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")   # Multiplayer Stufe 0: Netz-IDs der Figuren
const Views = preload("res://scripts/net/views.gd")      # Multiplayer Stufe 0: Zusatzsichten (Türabstand)

## Rollen-Verteilung: [Rolle, Anteil]. Der Rest sind Zivilisten.
## Anteile der Fraktionen (Rest: Zivilbevölkerung). Vorbild: Syndicate Wars.
const ROLE_WEIGHTS := [
	[Config.ROLE_POLICE, 0.14],
	[Config.ROLE_PUNK, 0.14],
	[Config.ROLE_DOCTOR, 0.08],
	[Config.ROLE_SOLDIER, 0.06],
	[Config.ROLE_ZEALOT, 0.07],
	[Config.ROLE_PRIEST, 0.02],
	[Config.ROLE_RIVAL_AGENT, 0.04],
]
## Wer bewaffnet ist und womit (Schlüssel aus weapons.gd). Zivilisten und Wissenschaftler tragen keine Waffen.
## Gezogen wird gleichverteilt, Mehrfachnennung ist also die Gewichtung.
##
## AUF DER STRASSE GEHT NUR, WAS AUF DIE STRASSE GEHÖRT. Das schwere Gerät – Raketenwerfer, Gravitonkanone,
## Nuklear – steht in den Zentralen (faction_squads.FACTIONS) und liegt als Fundstück in der Stadt
## (weapon_drops.gd), nicht in der Hand jedes zweiten Passanten. Ein Streifenpolizist trägt Dienstwaffen,
## keine Sprengladung.
## Die Church trägt AUSSCHLIESSLICH Energiewaffen: Elektronenkeule, Pulslaser, Plasmalanze. Der Priester
## führt die Lanze, ein Zelot greift sie nur ausnahmsweise – so ist die Keule ihr Erkennungszeichen, ohne
## dass alle Zeloten dasselbe tragen.
const ARSENAL := {
	Config.ROLE_POLICE: ["uzi", "uzi", "uzi", "uzi"],   # nur Uzi (Nutzer 2026-10-21: „Standardwaffen der Polizei nur noch Uzi, sie sind schon stark genug“) – gleiche Länge, gleiche Würfelfolge
	Config.ROLE_PUNK: ["uzi", "uzi", "minigun", "flamer", "high_explosive"],
	Config.ROLE_SOLDIER: ["minigun", "minigun", "pulse_laser", "uzi"],
	Config.ROLE_ZEALOT: ["electron_mace", "electron_mace", "pulse_laser", "plasma_lance"],
	Config.ROLE_PRIEST: ["plasma_lance", "plasma_lance", "pulse_laser"],
	Config.ROLE_RIVAL_AGENT: ["minigun", "pulse_laser", "pulse_laser", "flamer", "uzi", "long_range_rifle"],
}

## Nachschub: So viele Einträge werden je Versuch zufällig gezogen und geprüft. Ein linearer Durchlauf
## über alle ~1000 Gebäude der Stadt wäre bei jedem Nachrücker Verschwendung.
const REPOP_SAMPLES := 40
const REPOP_FRESH_DOORS := 3   # so viele noch unbekannte Türen werden je Aufruf eingerastet (siehe _cached_door_spot)
## Aus einer Tür treten nur BEWOHNER, und gewohnt wird in Hochhäusern: So hoch muss ein Gebäude
## mindestens sein (Erdgeschoss 3 m plus drei Obergeschosse). Flache Läden und Hallen haben keine
## Wohnungen – aus denen kommt niemand. Fraktionsleute kommen ohnehin nicht aus Gebäuden, sondern
## werden gebracht.
const REPOP_HIGHRISE_HEIGHT := 12.0
const REPOP_DOOR_CLEARANCE := 1.2  # so weit vor der Fassade steht er, wenn er aus der Tür tritt
const REPOP_SNAP_TOLERANCE := 1.5  # weicht der eingerastete Punkt weiter ab, taugt die Tür nicht
const REPOP_WINDOW := 60.0         # Länge des gleitenden Fensters der Rate (Sekunden)
const REPOP_SEED_OFFSET := 7823    # eigenes Salz des Nachschubs (LifeSeed.mix), damit die Stadt unverändert bleibt
## Stadtleben (city_life.gd, Knoten "CityLife" neben diesem unter main): Wer gerade „drinnen“ ist (Bar, Laden, Wohnung, Tunnel),
## steht in keiner Liste dieser Datei, gehört aber zur Bevölkerung – _population zählt ihn über diesen Knoten mit.
const CITY_LIFE_NODE := "CityLife"
## Shuttle-Auftrag ohne Aussteigen (Flug abgebrochen, Shuttle entfernt): Nach so vielen Sekunden verfällt die
## Reservierung in den Decken, sonst hielte ein verlorener Auftrag für immer einen Platz frei. Länger als
## jeder Anflug, sonst zählte eine Lieferung doppelt (Reservierung weg, Figur kommt trotzdem).
const SHUTTLE_ORDER_TIMEOUT := 60.0

signal spawned(person)  # neuer Passant (auch Nachwuchs nach einem Unfall)

var pedestrians: Array[Pedestrian] = []
## Wache Passanten (activity_manager.gd) – darüber laufen Verkehr, Kampf, Polizei und Zeugen. Ohne Verwaltung alle.
## Gefallene, die noch herumliegen. Sie bleiben, bis die Müllabfuhr kommt (oder Config.CORPSE_LIMIT greift).
var corpses: Array[Pedestrian] = []
var awake: Array = []

## Von main.gd NACHGEREICHT: Der Startspawn braucht sie nicht, der Nachschub schon – deshalb dürfen sie
## beim setup() noch fehlen (crowd entsteht in main.gd vor faction_squads). Alle vier werden defensiv benutzt.
var interiors                 # BuildingInteriors: entries mit Tür, Größe und Besitzer (faction)
var camera_rig: Node3D        # Kamerapivot: Türen in Config.REPOP_CAMERA_RANGE werden bevorzugt
var faction_squads            # FactionSquads: Tür der Zentrale einer Fraktion (erwartet hq_door(key) -> Vector3)
## Dropships (dropship.gd): bringt Fraktionsleute per Shuttle zur Zentrale. Erwartet
## "deliver(near: Vector3, on_arrival: Callable) -> bool" und "busy() -> bool". Fehlt es, bleiben
## Fraktionsleute in der Warteschlange stehen – es gibt keinen Ersatzweg, niemand erscheint aus der Luft.
var dropships
## MISSIONSWELT (main.gd, mission["world"]): no_police = keine Polizisten unter den Passanten – wer als Polizist
## gewürfelt wird, geht als Zivilist durch die Stadt (der Wurf selbst bleibt, damit die Zufallsfolge dieselbe ist).
## population_share skaliert die Hostessen mit; die Zahl der Passanten kommt schon skaliert über setup(count).
var no_police := false
## PAKET BTS (2026-11-24), S2 – RUHEKREISE AN DEN STARTPLÄTZEN (main._police_free_zones aus der Modusspalte start_calm_m, beide Rollen
## gleich): [[Vector3 Mitte (y 0), float Radius], …], waagerecht. Wer darin als Polizist gewürfelt wird, geht als Zivilist (der Wurf
## bleibt, wie bei no_police) – Startbevölkerung, Nachschub und queue_respawn (_spawn). Freie Beamte gehen hinaus (police_patrol
## _leave_calm). Leer (Kampagne, Free Roam, Koop, ONSLAUGHT) = wie bisher.
var police_free: Array = []
var population_share := 1.0
## EINSTIEGSMISSIONEN (Nutzer 2026-10-28 zu ec01: „viel zu viel Polizei, viel zu viel harte Waffen, habe auch nur Uzi“):
## role_factors (world.street_roles) = Faktor je Rolle auf ROLE_WEIGHTS, fehlende Rolle = 1, 0 nimmt sie ganz von der Straße
## (der Wurf bleibt, nur das Ergebnis fällt auf Zivilisten). light_arms (world.street_arms = "light"): Wer auf der Straße eine
## Waffe trägt, trägt die Uzi – der Waffenwurf bleibt ebenfalls, damit die Saat dieselbe Folge zieht.
var role_factors := {}
var light_arms := false
## JAGD+LEBEN (2026-11-24) – LEUTE DER KARTE (Auftrag „mehr Leben“ (3), DROP YARD): world.street_people der Mission (Kartendaten aus
## tools/mp_maps/*.py), einmal vor dem Startspawn gelesen (_read_street_people – main.gd reicht es nicht durch, darum liest der Spawner
## die Mission seines Elternknotens selbst; beide Rollen lesen dieselbe Datei, also dieselbe Bevölkerung):
##   "look"  – Kleidung der Straßen-Zivilisten (HumanoidBuilder.build_look, z. B. "technician" = Arbeitskleidung), "" = keine,
##   "share" – Anteil der Zivilisten in dieser Kleidung (0..1, eigener Würfel aus der Lebens-Saat, Salz PEOPLE_SALT; Träger sind Männer),
##   "tag"   – Meta (Wert true) an JEDEM Straßen-Zivilisten und -Arzt der Karte, auch an Nachrückern – daran erkennt der Wellenmodus
##             die Hafenleute von DROP YARD ("dock_worker"),
##   "avoid" – [[x, z, r], …]: dort wird niemand geboren (Startbevölkerung und Nachrücker ohne Tür; DROP YARD: Tore und Landeplätze
##             der Wellen) – bis AVOID_TRIES neue Würfe auf dem Gehwegnetz, danach bleibt der letzte Punkt.
## Fehlt der Schlüssel: alles wie bisher (kein Zug, keine Abfrage). Mit Kleidung baut build_look aus der eigenen Saat der Figur statt
## aus dem Stadtwürfel – die Würfelfolge der Stadt ändert sich also nur auf Karten MIT diesem Schlüssel.
var street_people := {}
var _people_rng := RandomNumberGenerator.new()
var _people_read := false
const PEOPLE_SALT := 8243
const AVOID_TRIES := 8

var _ctx: BuildContext
var _humanoids: HumanoidBuilder
var _navigation: CityNavigation
var _count := 0
var _next_index := 0
var _spawned := false
var _hostess_rng := RandomNumberGenerator.new()  # eigener Zufall, damit die übrige Menge gleich bleibt
## Nachschub – eigener Zufall mit eigenem Seed-Offset: Welche Tür und welcher Takt gewählt wird, darf die
## Zufallsfolge des Stadtbaus (_ctx.rng) nicht berühren, sonst sähe die ganze Stadt anders aus.
var _repop_rng := RandomNumberGenerator.new()
var _door_spots := {}     # Gebäudeeintrag -> Punkt vor der Tür (Vector3.INF = taugt nicht)
var _fresh_doors := 0
var _missing: Array[String] = []      # Warteschlange: Rollen der Toten, die nachrücken sollen
var _repop_delay := 0.0               # Restzeit bis zum nächsten Nachrücker
var _clock := 0.0                     # Laufzeit seit dem Startspawn (Bezug des gleitenden Fensters)
var _repop_stamps: Array[float] = []  # Zeitpunkte der letzten Nachrücker (gleitendes Fenster)
var _repop_total := 0                 # Nachrücker insgesamt
var _repop_dropped := 0               # verworfen, weil die Decke erreicht war
var _repop_door := 0                  # davon aus einer Tür getreten
var _repop_anywhere := 0              # davon aus der Not irgendwo auf dem Gehweg
var _repop_no_hq := 0                 # Fraktionsleute ohne Zentrale: Sie kommen nie nach
var _repop_hostess := 0               # davon Hostessen (sie kehren auf ihren Stammplatz zurück)
var _repop_shuttle := 0               # davon per Shuttle zur Zentrale gebracht (Fraktionsleute)
## Bestellte, noch nicht gelandete Shuttles: {"id", "role", "clock"} in Bestellreihenfolge. Jeder Eintrag
## reserviert einen Platz in der Bevölkerungsdecke und im Ratenfenster; beim Aussteigen (oder nach
## SHUTTLE_ORDER_TIMEOUT) verschwindet er wieder.
var _shuttle_orders: Array[Dictionary] = []
var _shuttle_seq := 0                 # laufende Nummer der Aufträge (macht jeden Eintrag eindeutig)
var _shuttle_refused := 0             # Schläge, in denen dropship.gd keinen Auftrag annahm (Rolle blieb stehen)
var _shuttle_expired := 0             # Aufträge ohne Aussteigen binnen SHUTTLE_ORDER_TIMEOUT


func _init() -> void:
	name = "Crowd"


func setup(ctx: BuildContext, humanoids: HumanoidBuilder, navigation: CityNavigation, count: int) -> void:
	_ctx = ctx
	_humanoids = humanoids
	_navigation = navigation
	_count = count
	# main.gd setzt die Lebens-Saat vor dem Stadtbau (LifeSeed.choose) – hier steht sie also schon fest
	_repop_rng.seed = LifeSeed.mix(["repop", REPOP_SEED_OFFSET])
	_repop_delay = _repop_rng.randf_range(Config.REPOP_INTERVAL.x, Config.REPOP_INTERVAL.y)


func _physics_process(_delta: float) -> void:
	if _spawned or _navigation == null or not _navigation.is_ready():
		return
	_spawned = true
	# STARTPLÄTZE AUS DER LEBENS-SAAT: random_point() (NavigationServer3D.region_get_random_point), random_point_near und das
	# erste Laufziel würfeln aus dem GLOBALEN Zufall. main.gd setzt ihn nach dem Stadtbau (LifeSeed.mix("global")), bis hierher
	# laufen aber noch Bilder (Netzabgleich, _settle_world) – wie viele, hängt am Rechner. Darum unmittelbar vor der Bevölkerung
	# noch einmal fest setzen: gleiche Karte + gleiche Saat = dieselben Startplätze, andere Saat = andere.
	_read_street_people()   # JAGD+LEBEN (2026-11-24): Leute der Karte (world.street_people) vor dem ersten _spawn
	seed(LifeSeed.mix("crowd_spawn"))
	for i in _count:
		_spawn(Vector3.INF, "", NetIds.build_id(NetIds.KIND_PED, i))   # Multiplayer Stufe 0: Aufbau-ID aus dem Schleifenindex
	_hostess_rng.seed = LifeSeed.mix("hostess")
	# Config.scaled: kleinere Stadt einer Mission (city_size.gd) – weniger Hostessen, dieselbe Dichte
	for i in roundi(Config.scaled(Config.HOSTESS_COUNT) * clampf(population_share, 0.0, 1.0)):
		_spawn_hostess(NetIds.build_id(NetIds.KIND_HOSTESS, i))
	set_physics_process(false)


## Takt des Nachschubs: höchstens EIN Nachrücker je Schlag, und nur solange überhaupt jemand fehlt. Läuft
## weiter, nachdem der Startspawn _physics_process abgeschaltet hat – je Frame nur ein Zeitzähler, nichts sonst.
func _process(delta: float) -> void:
	if not _spawned:
		return
	_clock += delta
	if _missing.is_empty():
		return
	_repop_delay -= delta
	if _repop_delay > 0.0:
		return
	_repop_delay = _repop_rng.randf_range(Config.REPOP_INTERVAL.x, Config.REPOP_INTERVAL.y)
	_repop_next()


## Ein Nachrücker aus der Warteschlange – oder keiner, wenn eine der Obergrenzen greift: Die Rate
## (gleitendes Fenster) lässt die Rolle in der Schlange, die Bevölkerungsdecke verwirft sie.
## Fraktionsleute werden nicht erzeugt, sondern BESTELLT: Ein Shuttle bringt sie zur Zentrale, die Figur
## entsteht erst beim Aussteigen (_on_shuttle_delivered). Nimmt dropship.gd den Auftrag nicht an (alle
## Shuttles in der Luft, kein Landeplatz, Modul fehlt), bleibt die Rolle an ihrem Platz in der Schlange und
## der Schlag geht an den nächsten Eintrag, der sich bedienen lässt – so verschwindet niemand stillschweigend,
## und ein Bewohner hinter einem wartenden Polizisten muss nicht mitwarten. Ein Nein gilt für den ganzen
## Schlag (busy() einmal vorab, dann keine weiteren Fragen). Findet sich kein Eintrag, war der Schlag leer.
## Buchhaltung: Eine Bestellung RESERVIERT sofort einen Platz in beiden Decken (Bevölkerung, Rate) – sonst
## könnten zwei fliegende Shuttles plus die Nachrücker der letzten Minute die Grenze sprengen. GEZÄHLT
## (_repop_stamps, _repop_total) wird aber erst, wenn wirklich jemand ausgestiegen ist; kommt binnen
## SHUTTLE_ORDER_TIMEOUT niemand, verfällt die Reservierung wieder (_expire_shuttle_orders).
func _repop_next() -> void:
	_expire_shuttle_orders()
	while not _repop_stamps.is_empty() and _clock - _repop_stamps[0] > REPOP_WINDOW:
		_repop_stamps.remove_at(0)
	var pending := _shuttle_orders.size()
	if _repop_stamps.size() + pending >= Config.REPOP_MAX_PER_MINUTE:
		return
	# Bevölkerung einmal je Schlag zählen (O(Passanten)), nicht je Eintrag der Schlange
	var city_population := _population(false)
	var hostess_population := _population(true)
	var shuttle_ready := _shuttle_ready()
	var refused := false
	for i in _missing.size():
		var role: String = _missing[i]
		var hostess: bool = role == Config.ROLE_HOSTESS
		var limit: int = Config.scaled(Config.HOSTESS_COUNT) if hostess else Config.scaled(Config.NPC_COUNT)
		var filled: int = hostess_population if hostess else city_population + pending
		if filled >= limit:
			_missing.remove_at(i)
			_repop_dropped += 1
			return
		var faction := String(Config.FACTION_OF_ROLE.get(role, ""))
		if faction != "":
			# Fraktionsleute kommen AUSSCHLIESSLICH per Shuttle zur Zentrale ihrer Fraktion. Ist die eingestürzt,
			# rückt niemand mehr nach: kein Shuttle, kein Ersatz aus einem fremden Haus – die Fraktion wird in
			# der Stadt dauerhaft dünner. Diese Folge hat sich der Spieler erarbeitet.
			var door := _hq_door(faction)
			if not door.is_finite():
				_missing.remove_at(i)
				_repop_no_hq += 1
				return
			if not shuttle_ready or not _order_shuttle(door, role):
				if not refused:
					_shuttle_refused += 1
					refused = true
				shuttle_ready = false
				continue  # Auftrag nicht angenommen: Rolle bleibt stehen, der nächste Eintrag ist dran
			_missing.remove_at(i)
			return
		_missing.remove_at(i)
		_repop_stamps.append(_clock)
		_repop_total += 1
		if hostess:
			_repop_hostess += 1
			_spawn_hostess()  # Hostessen haben einen Stammplatz, sie treten nicht aus einer Tür
			return
		# Bewohner (Zivilisten, Ärzte): Tür eines Hochhauses. Vector3.INF = keine taugliche gefunden, dann
		# fällt _spawn() auf einen Gehwegpunkt zurück.
		var spot := _entry_spot()
		if spot.is_finite():
			_repop_door += 1
		else:
			_repop_anywhere += 1
		_spawn(spot, role)
		return


## Wie viele Leute eine Decke schon füllen. Hostessen zählen getrennt (sie sind zusätzlich zur
## Stadtbevölkerung gespawnt), Trupp-Mitglieder der Zentralen (no_respawn) bei keiner von beiden –
## um die kümmert sich faction_squads. Läuft nur im Takt des Nachschubs, nie je Frame.
## Dazu, wer gerade „drinnen“ ist (Stadtleben, CITY_LIFE_NODE: versteckt in Bar, Laden, Wohnung, Tunnel) – das sind immer
## Zivilisten oder Ärzte, nie Hostessen. Ohne diese Zählung bestellte die Stadt für jeden, der hineinging, Ersatz.
func _population(hostess: bool) -> int:
	var total := 0
	for person in pedestrians:
		if person.has_meta("no_respawn"):
			continue
		if (person.role == Config.ROLE_HOSTESS) == hostess:
			total += 1
	if not hostess:
		total += _life_away()
	return total


## Zahl der Versteckten des Stadtlebens (0 ohne CityLife).
func _life_away() -> int:
	var host := get_parent()
	if host == null:
		return 0
	var life := host.get_node_or_null(CITY_LIFE_NODE)
	if life == null or not life.has_method("away_count"):
		return 0
	return int(life.away_count())


## Ersatz für eine Rolle bestellen, ohne dass jemand gestorben ist – das Stadtleben verliert Versteckte, wenn ihr Haus einstürzt
## (verschüttet, keine Leiche). Derselbe Weg wie nach REPOP_CORPSE_TIME: getaktet aus einer Tür bzw. per Shuttle.
func queue_respawn(role: String) -> void:
	if role == "" or not _spawned:
		return
	if _missing.size() < Config.NPC_COUNT + Config.HOSTESS_COUNT:
		_missing.append(role)


## Tür der Zentrale einer Fraktion – dorthin soll das Shuttle fliegen (nur ein Nahpunkt; den Landeplatz und
## den Ausstiegspunkt wählt dropship.gd, deshalb muss die Tür selbst kein Gehweg sein). faction_squads reicht
## main.gd nach und kann fehlen, deshalb defensiv: Erwartete Signatur dort ist
## "func hq_door(faction_key: String) -> Vector3" mit Vector3.INF, wenn es die Zentrale nicht (mehr) gibt.
## Fehlt Modul oder Funktion, gilt dasselbe wie ohne Zentrale: kein Shuttle, niemand rückt nach.
func _hq_door(faction: String) -> Vector3:
	if faction_squads == null or not is_instance_valid(faction_squads):
		return Vector3.INF
	if not faction_squads.has_method("hq_door"):
		return Vector3.INF
	var door: Vector3 = faction_squads.hq_door(faction)
	if not door.is_finite() or door == Vector3.ZERO:
		return Vector3.INF
	return door


## Kann dropship.gd gerade einen Auftrag annehmen? Einmal je Schlag gefragt, damit nicht jeder wartende
## Fraktionsmann in der Schlange ein eigenes deliver() anstößt. Das Modul reicht main.gd nach und darf fehlen.
func _shuttle_ready() -> bool:
	if dropships == null or not is_instance_valid(dropships) or not dropships.has_method("deliver"):
		return false
	if dropships.has_method("busy") and dropships.busy():
		return false
	return true


## Bestellt ein Shuttle mit dieser Rolle zur Tür der Zentrale. true = Auftrag angenommen, der Eintrag
## reserviert ab jetzt seinen Platz. Callable.bind hängt den Auftrag HINTER den Aufrufparameter: dropship.gd
## ruft on_arrival(spot), bei uns kommt _on_shuttle_delivered(spot, order) an. Nur nach _shuttle_ready() rufen.
func _order_shuttle(door: Vector3, role: String) -> bool:
	_shuttle_seq += 1
	var order := {"id": _shuttle_seq, "role": role, "clock": _clock}
	var accepted: bool = dropships.deliver(door, _on_shuttle_delivered.bind(order))
	if accepted:
		_shuttle_orders.append(order)
	return accepted


## Verlorene Aufträge (kein Aussteigen binnen SHUTTLE_ORDER_TIMEOUT) geben ihre Reservierung frei. Die
## Einträge stehen in Bestellreihenfolge, deshalb reicht es, vorn zu prüfen.
func _expire_shuttle_orders() -> void:
	while not _shuttle_orders.is_empty() and _clock - float(_shuttle_orders[0]["clock"]) > SHUTTLE_ORDER_TIMEOUT:
		_shuttle_orders.remove_at(0)
		_shuttle_expired += 1


## Das Shuttle ist gelandet, der Fraktionsmann steigt bei spot aus: Reservierung freigeben, dann ALLE Decken
## noch einmal prüfen – zwischen Bestellung und Ankunft liegen Sekunden. Im Zweifel steigt niemand aus:
##   - die Zentrale ist inzwischen eingestürzt (dorthin wird niemand gebracht) -> no_hq,
##   - die Bevölkerungsdecke ist inzwischen voll (andere Shuttles zählen mit) -> dropped,
##   - die Rate ist inzwischen ausgeschöpft (nur wenn ein Flug länger als SHUTTLE_ORDER_TIMEOUT dauerte und
##     sein Platz schon wieder vergeben wurde) -> dropped,
##   - kein brauchbarer Ausstiegspunkt (Nullpunkt = Navigationskarte nicht synchron) oder Spielende.
## Erst hier zählen Ratenfenster und Summen – vorher ist niemand in der Stadt.
func _on_shuttle_delivered(spot: Vector3, order: Dictionary) -> void:
	_shuttle_orders.erase(order)  # war die Reservierung schon verfallen, ändert sich nichts
	if not is_inside_tree() or not _spawned:
		return
	if not spot.is_finite() or spot == Vector3.ZERO:
		return
	var role := String(order["role"])
	var faction := String(Config.FACTION_OF_ROLE.get(role, ""))
	if faction != "" and not _hq_door(faction).is_finite():
		_repop_no_hq += 1
		return
	while not _repop_stamps.is_empty() and _clock - _repop_stamps[0] > REPOP_WINDOW:
		_repop_stamps.remove_at(0)
	var pending := _shuttle_orders.size()
	if _repop_stamps.size() + pending >= Config.REPOP_MAX_PER_MINUTE or _population(false) + pending >= Config.scaled(Config.NPC_COUNT):
		_repop_dropped += 1
		return
	_repop_stamps.append(_clock)
	_repop_total += 1
	_repop_shuttle += 1
	_spawn(spot, role)


## Tür eines Hochhauses: Zentralen (faction != "") und flache Gebäude scheiden aus – ein Bewohner kommt aus
## dem Haus, in dem er wohnt, und das ist ein Hochhaus. Ob im Erdgeschoss ein Laden sitzt, ist dabei egal:
## Die Wohnungen liegen darüber. Geprüft wird eine zufällige Stichprobe
## statt aller Einträge; bevorzugt wird eine Tür in Config.REPOP_CAMERA_RANGE, sonst die erste taugliche.
func _entry_spot() -> Vector3:
	if interiors == null or not is_instance_valid(interiors):
		return Vector3.INF
	var entries: Array = interiors.entries
	if entries.is_empty():
		return Vector3.INF
	var fallback := Vector3.INF
	_fresh_doors = REPOP_FRESH_DOORS
	for i in REPOP_SAMPLES:
		var entry = entries[_repop_rng.randi() % entries.size()]
		if String(entry.faction) != "":
			continue  # Zentrale einer Fraktion: dort wohnt niemand
		var size: Vector3 = entry.size
		if size.y < REPOP_HIGHRISE_HEIGHT:
			continue  # zu flach für Wohnungen
		var spot := _cached_door_spot(entry)
		if not spot.is_finite():
			continue
		var distance := _camera_distance(spot)
		if distance < 0.0 or (distance >= Config.REPOP_CAMERA_RANGE.x and distance <= Config.REPOP_CAMERA_RANGE.y):
			return spot
		if not fallback.is_finite():
			fallback = spot  # taugt, liegt aber zu nah oder zu weit weg
	return fallback


## Tür-Punkt eines Gebäudes für andere Systeme (Stadtleben: life_pois.gd rastet damit die Türen ein) – derselbe Zwischenspeicher
## wie der Nachschub. allow_fresh = false: nur, was schon bekannt ist (Vector3.INF sonst); true: notfalls JETZT berechnen
## (~1,4 ms, zwei Abfragen über die Stadtkarte) – nur getaktet aufrufen. Vector3.INF = Tür taugt nicht (Wand, Innenraum-Netz).
func door_spot_cached(entry, allow_fresh := true) -> Vector3:
	if entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body):
		return Vector3.INF
	if _door_spots.has(entry):
		return _door_spots[entry]
	if not allow_fresh or _navigation == null or not _navigation.is_ready():
		return Vector3.INF
	var spot := _door_spot(entry)
	_door_spots[entry] = spot
	return spot


## Tür-Punkt je Gebäude ZWISCHENGESPEICHERT: Er hängt nur an der Geometrie, und jede Berechnung kostet zwei
## Abfragen über die ganze Stadtkarte (closest_point + is_walkway, gemessen zusammen ~1,4 ms). Bei bis zu
## REPOP_SAMPLES Proben je Nachbesetzen waren das Spitzen von 8 ms und mehr. Neu berechnet werden höchstens
## REPOP_FRESH_DOORS Türen je Aufruf; der Rest der Stichprobe zählt nur, wenn er schon bekannt ist.
func _cached_door_spot(entry) -> Vector3:
	if not is_instance_valid(entry.body):
		return Vector3.INF
	if _door_spots.has(entry):
		return _door_spots[entry]
	if _fresh_doors <= 0:
		return Vector3.INF
	_fresh_doors -= 1
	var spot := _door_spot(entry)
	_door_spots[entry] = spot
	return spot


## Der Punkt liegt VOR der Tür im Freien: von der Gebäudemitte die halbe Gebäudetiefe in Richtung der
## Tür-Normalen plus etwas Luft, dazu der Türversatz entlang der Fassade. Danach auf das NavMesh einrasten:
## Weicht das Ergebnis zu weit ab, steckt die Tür in einer Wand oder der Punkt liegt im Gebäude.
## Vorsicht: closest_point() liefert (0,0,0), solange die Navigationskarte nicht synchron ist – bekannter
## Fall, ein exaktes Vector3.ZERO wird deshalb verworfen, wenn der Wunschpunkt weiter weg liegt.
## Und es beachtet die Navigations-Layer nicht: Der Türdurchgang (NAV_LAYER_INTERIOR) reicht 0,5 m ins Freie
## und liegt tiefer als der Gehweg, rastet dort also bevorzugt ein. Ein Passant darf nur NAV_LAYER_WALKWAY
## benutzen – stände er auf dem Durchgang, sänke er 0,25 m in den Gehweg ein und sein erster Weg begänne
## auf einem fremden Polygon. Solche Türen taugen nicht (in der Stadt betrifft das 3 von 1003).
func _door_spot(entry) -> Vector3:
	var body = entry.body
	if body == null or not is_instance_valid(body):
		return Vector3.INF
	var size: Vector3 = entry.size
	var normal: Vector3 = entry.door_normal
	var tangent := normal.cross(Vector3.UP)
	var wanted: Vector3 = body.global_position + tangent * float(entry.door_offset) \
		+ normal * (MeshFactory.facade_half_extent(size, normal) + REPOP_DOOR_CLEARANCE)
	# 0,3 m über dem Gehweg – mit Gelände über dem Boden an dieser Stelle, sonst rastete closest_point am Hang
	# auf einen Punkt weit unter oder über der Tür ein (und die Tür fiele als "steckt in der Wand" aus)
	wanted.y = 0.3 if not Terrain.active else Terrain.ground_at(wanted.x, wanted.z) + 0.2
	var snapped: Vector3 = _navigation.closest_point(wanted)
	if snapped == Vector3.ZERO and _flat(wanted, Vector3.ZERO) > REPOP_SNAP_TOLERANCE:
		return Vector3.INF
	if _flat(snapped, wanted) > REPOP_SNAP_TOLERANCE:
		return Vector3.INF
	if not _navigation.is_walkway(snapped):
		return Vector3.INF
	return snapped


## Abstand einer Tür zur Kamera in der Ebene (-1 = keine Kamera bekannt, dann zählt jede Tür).
## Multiplayer Stufe 0 (2026-11-17): zum NÄCHSTEN Pivot aller Sichten (ohne Zusatzsicht wie bisher; lokal gewinnt bei Gleichstand).
func _camera_distance(at: Vector3) -> float:
	if camera_rig == null or not is_instance_valid(camera_rig):
		return -1.0
	if Views.extra_count() > 0:
		return minf(_flat(camera_rig.global_position, at), Views.extra_pivot_dist(at))
	return _flat(camera_rig.global_position, at)


## Abstand in der Ebene (die Höhen schwanken um Bordstein und Gebäudemitte, sie würden nur stören).
func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Zahlen des Nachschubs für Tests und Anzeigen. "shuttle_pending" sind bestellte, noch fliegende Shuttles
## (verfallene Aufträge vorher ausgebucht), "shuttle_delivered" die per Shuttle gebrachten Fraktionsleute.
func stats() -> Dictionary:
	_expire_shuttle_orders()
	return {
		"queue": _missing.size(),
		"total": _repop_total,
		"dropped": _repop_dropped,
		"from_door": _repop_door,
		"from_anywhere": _repop_anywhere,
		"no_hq": _repop_no_hq,
		"hostesses": _repop_hostess,
		"shuttle_pending": _shuttle_orders.size(),
		"shuttle_delivered": _repop_shuttle,
		"shuttle_refused": _shuttle_refused,
		"shuttle_expired": _shuttle_expired,
		"last_minute": _repop_stamps.size(),
		"population": _population(false),
		"hostess_population": _population(true),
	}


## Neuer Passant. at = Startpunkt (Vector3.INF: irgendwo auf einem Gehweg, wie beim Startspawn),
## role_hint = vorgegebene Rolle (leer: gewürfelt). ACHTUNG Determinismus: _roll_role() zieht aus _ctx.rng
## und wird deshalb IMMER aufgerufen – eine vorgegebene Rolle überschreibt nur das Ergebnis. Fiele der Zug
## weg, verschöbe sich die Zufallsfolge und die ganze Stadt sähe anders aus.
## net_id (Multiplayer Stufe 0): Aufbau-ID der Startschleife; 0 = neue Spiel-ID (Nachrücker, street_crime).
func _spawn(at := Vector3.INF, role_hint := "", net_id := 0) -> void:
	var rng := _ctx.rng
	var index := _next_index
	_next_index += 1
	var person := Pedestrian.new()
	NetIds.assign(person, net_id)
	var spot: Vector3 = at if at.is_finite() else _navigation.random_point()
	# JAGD+LEBEN (2026-11-24): Leute der Karte – nicht in den avoid-Kreisen geboren (nur Punkte ohne Vorgabe; Würfe aus demselben
	# festen globalen Zufall wie random_point, also auf beiden Rechnern gleich)
	if not _people_read:
		_read_street_people()
	if not at.is_finite() and street_people.has("avoid"):
		var tries := 0
		while tries < AVOID_TRIES and _people_avoid(spot):
			tries += 1
			spot = _navigation.random_point()
	person.position = spot + Vector3(0.0, 0.2, 0.0)
	add_child(person)

	var role := _roll_role(person.position)
	if role_hint != "":
		role = role_hint
	if no_police and role == Config.ROLE_POLICE:
		role = Config.ROLE_CIVILIAN
	elif role == Config.ROLE_POLICE and in_police_free(person.position):
		role = Config.ROLE_CIVILIAN   # PAKET BTS (2026-11-24), S2: im Ruhekreis eines Startplatzes kein Polizist (der Wurf bleibt)
	# JAGD+LEBEN (2026-11-24): Kleidung der Karte (street_people.look) für diesen Zivilisten? Eigener Würfel, vor dem Geschlecht –
	# Arbeitskleidung tragen Männer (wie die Techniker, spawn_unit); der Geschlechtswurf selbst bleibt
	var look := ""
	if role == Config.ROLE_CIVILIAN and not street_people.is_empty():
		look = str(street_people.get("look", ""))
		if look != "" and _people_rng.randf() >= clampf(float(street_people.get("share", 1.0)), 0.0, 1.0):
			look = ""
	# Frauen nur in zivilen Rollen und bei Unguided (Config.can_be_female, Nutzer 2026-10-13). Erst würfeln, dann die Regel – und build()
	# bekommt den WURF: Aus einer gewürfelten Unguided-/Miliz-/Kirchen-/EuroCorp-Frau baut es einen Mann, zieht aber ihre
	# Würfel nach (humanoid_builder.FORMERLY_FEMALE_ROLES), sonst würfelten alle späteren Passanten andere Rollen.
	var rolled_female := rng.randf() < 0.5
	var female := rolled_female and Config.can_be_female(role) and look == ""
	var height := rng.randf_range(1.55, 1.75) if female else rng.randf_range(1.7, 1.9)
	person.name = "%s_%d" % [role.capitalize(), index]
	person.female = female
	person.role = role
	if look != "":
		person.rig = _humanoids.build_look(person, height, look, false, person.name)
	else:
		person.rig = _humanoids.build(person, height, role, rolled_female)
	var tag := str(street_people.get("tag", "")) if not street_people.is_empty() else ""
	if tag != "" and (role == Config.ROLE_CIVILIAN or role == Config.ROLE_DOCTOR):
		person.set_meta(StringName(tag), true)
	_soft_cloth(person)
	if ARSENAL.has(role):
		# Eigener Zufall, damit die übrige Stadt gleich bleibt – aus der Lebens-Saat (je Saat andere Waffen, je Karte reproduzierbar)
		var arms_rng := LifeSeed.rng(["arms", index])
		var arsenal: Array = ARSENAL[role]
		var pick: String = arsenal[arms_rng.randi() % arsenal.size()]
		person.weapon_name = "uzi" if light_arms else pick
		var weapon := WeaponModel.build(person.weapon_name, _ctx.materials)
		WeaponModel.holster(person, weapon, person.weapon_name, height / 1.8)  # am Oberkörper, geht mit in die Hocke
		person.weapon_node = weapon
	# Passanten: nur Gehwege und Zebrastreifen
	person.setup(Config.NPC_SPEED, 0.35, height, 0.45, _navigation, Config.NAV_LAYER_WALKWAY)
	person.move_to(_navigation.random_point_near(person.position, Config.WALK_TARGET_RADIUS))
	person.died.connect(_on_died.bind(person))
	pedestrians.append(person)
	awake.append(person)
	spawned.emit(person)


## PAKET BTS (2026-11-24), S2: liegt p (waagerecht) in einem Ruhekreis (police_free)? Leer → false ohne jede Rechnung.
func in_police_free(p: Vector3) -> bool:
	for zone: Variant in police_free:
		if not (zone is Array) or (zone as Array).size() < 2:
			continue
		var c: Vector3 = (zone as Array)[0]
		var r := float((zone as Array)[1])
		if Vector2(p.x - c.x, p.z - c.z).length_squared() <= r * r:
			return true
	return false


## JAGD+LEBEN (2026-11-24): world.street_people der Mission des Elternknotens (main.mission) einmal übernehmen – siehe street_people.
## Ohne Schlüssel bleibt street_people leer (alles wie bisher). Der eigene Würfel wird nur mit Schlüssel gesetzt und gezogen.
func _read_street_people() -> void:
	_people_read = true
	var host := get_parent()
	var m: Variant = host.get("mission") if host != null else null
	if not (m is Dictionary):
		return
	var w: Variant = (m as Dictionary).get("world")
	if not (w is Dictionary):
		return
	var sp: Variant = (w as Dictionary).get("street_people")
	if not (sp is Dictionary) or (sp as Dictionary).is_empty():
		return
	street_people = (sp as Dictionary).duplicate(true)
	_people_rng.seed = LifeSeed.mix(["street_people", PEOPLE_SALT])


## JAGD+LEBEN (2026-11-24): liegt p (waagerecht) in einem avoid-Kreis der Leute der Karte ([[x, z, r], …])?
func _people_avoid(p: Vector3) -> bool:
	var zones: Variant = street_people.get("avoid")
	if not (zones is Array):
		return false
	for zone: Variant in zones:
		if not (zone is Array) or (zone as Array).size() < 3:
			continue
		var dx := p.x - float((zone as Array)[0])
		var dz := p.z - float((zone as Array)[1])
		var r := float((zone as Array)[2])
		if dx * dx + dz * dz <= r * r:
			return true
	return false


## Weicher Stoff (SoftBody3D, soft_coat.gd) für Polizei (Überwurf), Zeloten (Cape) und lange Haare (lang, Mähne, Pferdeschwanz).
## Die Knoten hängen immer an; ob sie wirklich simulieren, entscheiden Menüschalter (SoftCoat.enabled / npc_max) und die
## Rangbildung (nur die nächsten Figuren um den Kamera-Pivot) – alle anderen zeigen die starren Teile. Kein Zufall im Spiel
## (der Würfel der Stadt bleibt unberührt).
func _soft_cloth(person: Pedestrian) -> void:
	if person.role in [Config.ROLE_POLICE, Config.ROLE_ZEALOT]:
		var cape := SoftCoat.new()
		if cape.setup(person, person.rig, true):
			person.add_child(cape)
		else:
			cape.free()
	var info: Variant = person.rig.get("hair_soft")
	if info is Dictionary and not (info as Dictionary).is_empty():
		var hair := SoftCoat.new()
		if hair.setup_hair(person, person.rig, info, true):
			person.add_child(hair)
		else:
			hair.free()


## Ruckler 2026-11-15 (Nutzer: „Haare und Shader hinter dem Ladeschirm vorwärmen“): Körper der weichen Passanten-Stoffe hinter
## dem Ladeschirm bauen und in den Vorrat legen (soft_coat.prewarm) – main._settle_world ruft das je Bild, bis nichts mehr
## fehlt; im Spiel werden sie nur noch zurückgeholt. Vor dem Startspawn gibt es nichts zu bauen. Liefert die noch Fehlenden.
func prewarm_soft_cloth() -> int:
	if not _spawned:
		return 0
	return SoftCoat.prewarm()


## Trupp-Mitglied einer Fraktionszentrale (faction_squads.gd): darf auch Innenräume betreten (die Fahrbahn wie alle
## Fußgänger nur auf Zebrastreifen), sucht sich keine eigenen Ziele und wird nach seinem Tod nicht ersetzt.
## look: Kleidung statt der Rolle (HumanoidBuilder.LOOK_TECHNICIAN – Techniker von power_repair/power_maintenance, Nutzer
## 2026-10-13), "" = wie bisher. Dann würfelt der Körper aus einer eigenen Saat (build_look): Diese Leute entstehen erst im Spiel,
## der Stadtwürfel bleibt unberührt.
## net_id (Multiplayer Stufe 0, 2026-11-17): 0 = neue Spiel-ID (Missionsfiguren mit Aufbau-ID: Stufe 0b).
func spawn_unit(role: String, pos: Vector3, weapon_id: String, max_health: float, look := "", net_id := 0) -> Pedestrian:
	var index := _next_index
	_next_index += 1
	var person := Pedestrian.new()
	NetIds.assign(person, net_id)
	person.position = pos + Vector3(0.0, 0.2, 0.0)
	add_child(person)
	# Frauen nur in zivilen Rollen und bei Unguided (Config.can_be_female, Nutzer 2026-10-13: „Nur Zivilisten können Frauen sein.“): Der Wurf
	# bleibt (gleich viele randf()), die Regel kommt danach. build() bekommt den Wurf und zieht für den Mann, den es daraus macht,
	# die Würfel des Frauenkörpers aus dem Stadtwürfel nach (humanoid_builder.FORMERLY_FEMALE_ROLES). Techniker sind Männer.
	var rolled_female := role in [Config.ROLE_PUNK, Config.ROLE_ZEALOT, Config.ROLE_RIVAL_AGENT] and randf() < 0.3
	var female := rolled_female and Config.can_be_female(role) and look != HumanoidBuilder.LOOK_TECHNICIAN
	var height := randf_range(1.6, 1.75) if female else randf_range(1.75, 1.9)
	person.name = "Trupp_%s_%d" % [role.capitalize(), index]
	person.role = role
	person.female = female
	person.set_meta("no_respawn", true)
	if look != "":
		person.rig = _humanoids.build_look(person, height, look, female, person.name)
	else:
		person.rig = _humanoids.build(person, height, role, rolled_female)
	_soft_cloth(person)
	person.weapon_name = weapon_id
	var weapon := WeaponModel.build(weapon_id, _ctx.materials)
	WeaponModel.holster(person, weapon, weapon_id, height / 1.8)
	person.weapon_node = weapon
	person.max_health = max_health  # Schutzausrüstung
	person.health = person.max_health
	person.setup(Config.NPC_SPEED, 0.35, height, 0.45, _navigation, Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_INTERIOR)
	person.controlled = true
	person.died.connect(_on_died.bind(person))
	pedestrians.append(person)
	awake.append(person)
	spawned.emit(person)
	return person


## Hostess im Vergnügungsviertel: steht vor einer Hausfassade (Stammplatz auf dem Gehwegstreifen zwischen Bordstein
## und Haus, Blick zur Straße), schlendert höchstens ein paar Schritte und flieht nur bei Gefahr.
## net_id (Multiplayer Stufe 0): Aufbau-ID der Startschleife; 0 = neue Spiel-ID (Nachschub).
func _spawn_hostess(net_id := 0) -> void:
	# FREIE KARTE: Der Stammplatz wird aus Rasterblöcken des Vergnügungsviertels gewürfelt (Blockmitte, Fassadenseite,
	# Gehwegstreifen) – auf einer selbst gezeichneten Stadt stünde die Hostess irgendwo im Leeren. Bis die freie Karte
	# eigene Plätze vor Häusern kennt (Phase 2), gibt es dort keine. Die Zahl der Passanten (setup) ist davon unberührt.
	if FreeformRuntime.ground_index() != null:
		return
	var blocks: Array[Vector2i] = []
	var half := Config.half_blocks()
	for gx in range(-half, half + 1):
		for gz in range(-half, half + 1):
			if Districts.of_block(gx, gz) == "vergnuegen" and Districts.landmark_at(gx, gz).is_empty():
				blocks.append(Vector2i(gx, gz))
	if blocks.is_empty():
		return
	var rng := _hostess_rng
	var block: Vector2i = blocks[rng.randi() % blocks.size()]
	var sides := [Vector3.RIGHT, Vector3.BACK]  # nur vor den Fassaden, die zur Kamera zeigen (sonst stehen sie verdeckt)
	var side: Vector3 = sides[rng.randi() % sides.size()]
	var tangent := side.cross(Vector3.UP)
	var along_limit := Config.SIDEWALK_SIZE / 2.0 - Config.CROSSWALK_OFFSET - Config.CROSSWALK_WIDTH - 1.0
	var spot := Vector3(block.x * Config.BLOCK_SPACING, 0.0, block.y * Config.BLOCK_SPACING) \
		+ side * (Config.SIDEWALK_SIZE / 2.0 - Config.SIDEWALK_SETBACK + 1.3) + tangent * rng.randf_range(-along_limit, along_limit)
	spot.y = Config.SIDEWALK_HEIGHT if not Terrain.active else Terrain.ground_at(spot.x, spot.z)
	# Auf das NavMesh einrasten – direkt nach dem Backen liefert die Karte aber noch (0,0,0); dann bleibt der
	# berechnete Platz (er liegt ohnehin auf dem Gehwegstreifen)
	var snapped: Vector3 = _navigation.closest_point(spot + Vector3.UP * 0.3)
	if snapped.distance_to(spot) < 3.0:
		spot = snapped

	var index := _next_index
	_next_index += 1
	var person := Pedestrian.new()
	NetIds.assign(person, net_id)
	person.position = spot + Vector3(0.0, 0.2, 0.0)
	add_child(person)
	var height := rng.randf_range(1.62, 1.8)
	person.name = "Hostess_%d" % index
	person.female = true
	person.role = Config.ROLE_HOSTESS
	person.rig = _humanoids.build(person, height, Config.ROLE_HOSTESS, true)
	_soft_cloth(person)
	person.setup(Config.NPC_SPEED * 0.8, 0.35, height, 0.45, _navigation, Config.NAV_LAYER_WALKWAY)
	person.home = spot
	person.home_facing = side
	person.rotation.y = atan2(-side.x, -side.z)
	person.move_to(spot)
	person.died.connect(_on_died.bind(person))
	pedestrians.append(person)
	awake.append(person)
	spawned.emit(person)


## Lebende Figur sofort entfernen (z. B. abziehender Fahndungstrupp außer Sicht).
## Nie einen lebenden GEFOLGSMANN (Persuadertron): Alle, die hier Leute abräumen – ruhende Wachen
## (faction_squads), Posten (lookouts), Bewohner und Gewimmel beim Verlassen des Hauses (floor_life,
## floor_crowd) –, lassen Bekehrte inzwischen selbst los. Das hier ist der Gurt für den nächsten Aufrufer, der
## es vergisst: Ein Gefolgsmann, der hinter dem Trupp herläuft und plötzlich weg ist, wäre der schlimmere
## Fehler als eine Figur, die ein Modul vergeblich aufzuräumen versucht. Gibt ihn das Gefolge frei
## (persuade(null)), gilt wieder die alte Regel. Leichen sind nie Gefolgsleute (take_hit löscht persuaded_by).
func remove_person(person: Pedestrian) -> void:
	if is_instance_valid(person) and person.persuaded_by != null and not person.is_dead:
		return
	pedestrians.erase(person)
	awake.erase(person)
	person.queue_free()


## MULTIPLAYER STUFE 2 (2026-11-18): PUPPE einer Figur, die beim Host im Spiel entstand (SPAWN, VERTRAG 2.4/4.3) – nur beim
## Mitspieler, gerufen von replication_client.gd. d = pedestrian.net_spawn_params() des Hosts: id, k, name, role, female, h,
## look (rig["look"] samt height), w, mh, hp, spd, p, y, meta, dead. Gebaut aus dem LOOK (humanoid_builder.build_from_look sichert
## den Stadtwürfel und setzt ihn zurück – keine neue Zufallszahl aus ctx.rng), dazu weicher Stoff und die geholsterte Waffe wie bei
## _spawn/spawn_unit. Keine Wegsuche, kein Laufziel, kein died-Anschluss (eine Puppe stirbt nie selbst – Tod kommt als Zustandsbit,
## Nachschub rechnet der Host): Sie steht in pedestrians/awake, ist set_puppet(true) und wird nur noch vom Replikator gestellt.
## null ohne ID oder ohne Look.
func spawn_puppet(d: Dictionary) -> Pedestrian:
	var id := int(d.get("id", 0))
	var look_v: Variant = d.get("look")
	if id == 0 or not (look_v is Dictionary) or (look_v as Dictionary).is_empty():
		return null
	var have: Variant = NetIds.find(id)
	if have is Pedestrian and not (have as Node).is_queued_for_deletion():
		return have   # dieselbe Figur gibt es schon (Aufbau-ID oder früheres SPAWN): keine zweite
	var height := float(d.get("h", 1.8))
	var look: Dictionary = (look_v as Dictionary).duplicate()
	if not look.has("height"):
		look["height"] = height
	var person := Pedestrian.new()
	NetIds.assign(person, id)
	var at: Variant = d.get("p", Vector3.ZERO)
	person.position = at if at is Vector3 else Vector3.ZERO
	person.rotation.y = float(d.get("y", 0.0))
	add_child(person)
	var role := str(d.get("role", Config.ROLE_CIVILIAN))
	var given := str(d.get("name", ""))
	person.name = given if given != "" else "Puppet_%s_%d" % [role.capitalize(), id & 0xFFFFFF]
	person.female = bool(d.get("female", false))
	person.role = role
	person.rig = _humanoids.build_from_look(person, look)
	_soft_cloth(person)
	var weapon_id := str(d.get("w", ""))
	if weapon_id != "":
		person.weapon_name = weapon_id
		var weapon := WeaponModel.build(weapon_id, _ctx.materials)
		WeaponModel.holster(person, weapon, weapon_id, height / 1.8)
		person.weapon_node = weapon
	person.max_health = float(d.get("mh", person.max_health))
	person.health = float(d.get("hp", person.max_health))
	person.setup(float(d.get("spd", Config.NPC_SPEED)), 0.35, height, 0.45, _navigation, Config.NAV_LAYER_WALKWAY)
	var meta: Variant = d.get("meta")
	if meta is Dictionary:
		for key: Variant in (meta as Dictionary).keys():
			person.set_meta(StringName(str(key)), (meta as Dictionary)[key])
	pedestrians.append(person)
	if person.has_method("set_puppet"):
		person.call("set_puppet", true)
	else:
		person.set_physics_process(false)   # Notbehelf, solange walker.set_puppet fehlt: wenigstens keine eigene Wegsuche
	if bool(d.get("dead", false)):
		if person.has_method("puppet_pose"):
			# 1 = walker.NET_F_DEAD (Zahl gespiegelt, VERTRAG 3.1): zusammengesackt, ohne Signal
			person.call("puppet_pose", person.global_position, person.rotation.y, Vector3.ZERO, 0.0, 1, Vector2.ZERO)
	else:
		awake.append(person)
	spawned.emit(person)
	return person


## MULTIPLAYER STUFE 2: SÄUBERUNG bei GO (nur Mitspieler, main._net_client_world Schritt 1, VERTRAG 1.2/4.1): Figuren mit Spiel-ID
## oder ganz ohne ID sind HIER im Spiel entstanden (Garnisonen, Posten, Etagenleute, Missionsfiguren, Hostessen-Nachschub …) – der
## Host schickt seine als SPAWN. Weg aus allen Listen und aus dem ID-Register (sonst trüge die freigegebene Figur noch die Nummer,
## die der Host gleich für eine andere vergibt: „clash“). Ohne remove_person: dessen Gefolgsmann-Gurt gilt hier nicht. Agenten
## stehen nie in pedestrians. Liefert die Anzahl.
func puppet_purge_runtime() -> int:
	var gone: Array = []
	for list: Array in [pedestrians, corpses]:
		for person: Variant in list:
			if not is_instance_valid(person) or gone.has(person):
				continue
			var id := NetIds.of(person)
			if id == 0 or (id & NetIds.RUNTIME_BASE) != 0:
				gone.append(person)
	for person: Variant in gone:
		pedestrians.erase(person)
		awake.erase(person)
		corpses.erase(person)
		NetIds.release(person)
		(person as Node).queue_free()
	return gone.size()


## Leiche bleibt Config.REPOP_CORPSE_TIME liegen, dann wird sie entfernt – und die Rolle wandert in die
## Warteschlange. Ersatz kommt NICHT sofort: _process() lässt ihn getaktet aus einer Tür treten (Bewohner)
## oder per Shuttle bringen (Fraktionsleute).
## Trupp-Mitglieder der Zentralen (no_respawn) werden hier nicht ersetzt, das macht faction_squads.
## Eine Figur ist gefallen. Nach REPOP_CORPSE_TIME bestellt die Stadt Ersatz – die LEICHE bleibt aber
## liegen. Sie verschwindet erst, wenn die Müllabfuhr sie holt (clear_corpses_around) oder die Obergrenze
## greift. Ein Schlachtfeld, das sich nach 30 Sekunden von selbst aufräumt, nimmt jedem Gefecht die Folgen.
func _on_died(person: Pedestrian) -> void:
	# Rolle und Nachschub-Merkmal JETZT merken: Nach 30 s kann die Figur längst freigegeben sein (Molecular Dissolver
	# entfernt den Körper nach der Auflösung, der Müllwagen und CORPSE_LIMIT räumen Leichen weg). Früher kam für
	# solche Tote nie jemand nach, und die Stadt leerte sich.
	if not is_instance_valid(person):
		return
	var role: String = person.role
	var respawn := not person.has_meta("no_respawn")
	# Wer zu Staub zerfällt (dissolve_fx.gd), ist keine Leiche: nicht in corpses, sonst griffen Explosionen, Schwarze
	# Löcher, Kugeln (gore) und der Müllwagen nach dem noch stehenden Körper.
	if not person.has_meta("dissolving"):
		corpses.append(person)
		person.set_meta("died_ms", Time.get_ticks_msec())   # Todeszeit: eine frische Leiche blutet beim Schleifen stärker (corpse_haul)
	while corpses.size() > Config.CORPSE_LIMIT:
		# Die älteste, die gerade NICHT geschleift wird (corpse_haul.gd, Meta "hauled_by") – sonst verschwände eine Leiche
		# dem Agenten aus der Hand
		var index := 0
		while index < corpses.size() - 1 and is_instance_valid(corpses[index]) and corpses[index].has_meta("hauled_by"):
			index += 1
		var oldest: Pedestrian = corpses[index]
		corpses.remove_at(index)
		if is_instance_valid(oldest):
			remove_person(oldest)
	await get_tree().create_timer(Config.REPOP_CORPSE_TIME).timeout
	if not respawn:
		return
	# Schlange deckeln: mehr als eine ganze Stadtbevölkerung kann ohnehin nie fehlen
	if _missing.size() < Config.NPC_COUNT + Config.HOSTESS_COUNT:
		_missing.append(role)


## Gefallene in diesem Umkreis – dieselbe Auswahl wie clear_corpses_around, nur ohne sie zu entfernen.
func corpses_around(center: Vector3, radius: float, band := INF) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for person in corpses:
		if not is_instance_valid(person) or (band < INF and _band_gap(person.global_position, center) > band):
			continue
		if Vector2(person.global_position.x - center.x, person.global_position.z - center.z).length() <= radius:
			found.append(person.global_position)
	return found


## Leichen in diesem Umkreis abholen (garbage_truck.gd). Gibt zurück, wie viele es waren.
## band begrenzt den Umkreis nach oben und unten: Der flach gerechnete Radius erwischt sonst auch die
## Leiche, die drei Etagen über dem Wagen im Hochhaus liegt.
func clear_corpses_around(center: Vector3, radius: float, band := INF) -> int:
	var count := 0
	for person in corpses.duplicate():
		if not is_instance_valid(person):
			corpses.erase(person)
			continue
		if band < INF and _band_gap(person.global_position, center) > band:
			continue
		if Vector2(person.global_position.x - center.x, person.global_position.z - center.z).length() > radius:
			continue
		corpses.erase(person)
		remove_person(person)
		count += 1
	return count


## Höhenabstand zweier Punkte für Höhenbänder ("dieselbe Etage?"): mit Gelände jeweils über dem Boden darunter
## gemessen (Terrain.ground_at – ein Hang ist keine andere Etage, eine Etage im Haus zählt ab dessen ebener Fläche),
## ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))


## Rolle würfeln; das Viertel am Ort verschiebt die Anteile (Polizei im Regierungsviertel, Unguided in den Slums ...).
func _roll_role(pos: Vector3) -> String:
	var factors: Dictionary = Districts.info(Districts.at_position(pos)).get("roles", {})
	var roll := _ctx.rng.randf()
	for entry in ROLE_WEIGHTS:
		roll -= float(entry[1]) * float(factors.get(entry[0], 1.0)) * float(role_factors.get(entry[0], 1.0))
		if roll < 0.0:
			return entry[0]
	return Config.ROLE_CIVILIAN
