extends Node
## power_maintenance.gd – WARTUNGSRUNDEN DER TECHNIKER (Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als
## Reparateur geklont getarnt bin – ohne Verdacht.“)
## Als Techniker getarnt (Clone Shield auf einen Techniker: Meta "trade", agent.clone_trade, power_orders.disguised_as_technician)
## meldet niemand die Arbeit am Stromkasten. Dafür muss der Spieler erst einen Techniker FINDEN. Die Reparaturtrupps
## (power_repair.gd) kommen nur zu Kästen, die nicht laufen – darum gehen zusätzlich ein paar WARTUNGSTECHNIKER von Verteiler zu
## Verteiler: hingehen, rund SERVICE_TIME s mit bloßen Händen arbeiten (Haltung, kleines Holo-Diagnosebild über dem linken
## Handschuh, ab und zu Funken und Werkzeugton – der Verteiler bleibt, wie er ist), weiter zu einem der NEXT_CHOICES nächsten
## laufenden Verteiler (nicht zu den letzten LAST_KEEP, nicht dorthin, wo schon ein anderer hingeht).
## OHNE KOFFER (Nutzer 2026-10-13: „Techniker weniger prominent und ohne Koffer gestalten.“): Das Werkzeug hängt am Gürtel
## (tech_gear.gd); er trägt nichts, stellt nichts ab und lässt nichts zurück.
##
## ZAHL: clamp(round(Verteiler / PER_DISTRIBUTORS), 1, MAX_ROUNDS) – nur mit Stromnetz. Eine Mission ohne Passanten
## (world.civilians 0 -> crowd.population_share 0) bekommt keine: Der Autor wollte leere Straßen.
## AUFTRITT: START_DELAY s nachdem das Netz da ist, tritt jeder aus der Tür eines Hauses nahe seinem ersten Verteiler
## (power_repair.door_near – dieselbe Türwahl wie bei den Trupps). Der ERSTE beginnt an dem Verteiler, der FIRST_NEAR m vom Trupp
## am nächsten kommt: Man soll ihn finden, ohne die Stadt abzusuchen. Getötet, bekehrt, weggeschleudert, im Wagen -> nach
## REPLACE_DELAY s kommt ein neuer. PANIK oder BETÄUBUNG: Er flieht bzw. liegt wie jeder Zivilist (pedestrian.panic) und macht danach
## weiter – wer einen betäubten Techniker klont, sieht ihn danach wieder arbeiten.
##
## KOSTEN: gewöhnliche Zivilisten über crowd.spawn_unit (Meta no_respawn – der Stadtnachschub ersetzt sie nicht, das macht diese
## Datei; sie zählen nicht zur Stadtbevölkerung). Gesteuerte Figuren schlafen nie (activity_manager) – deshalb wie bei den Trupps:
## Wer UNWATCHED_DROP s lang weiter als power_repair.WATCH_RANGE von Kamera und Agenten ist, wird still entfernt, und die Runde
## läuft als UHR weiter (gedachter Weg = Luftlinie / WALK_SPEED, dann die Arbeit am Verteiler). Kommt die Kamera an den Verteiler,
## an dem er gerade ist oder zu dem er geht, steht er dort schon arbeitend (wie power_repair: „er war ja da“). Je Bild höchstens
## MAX_ROUNDS kurze Schritte; Wegsuchen nur beim Losgehen und alle REPATH s.
## KEIN STADTWÜRFEL: eigener RandomNumberGenerator mit fester Saat; den Körper baut HumanoidBuilder.build_look (Würfel gesichert und
## zurückgesetzt). Kein class_name; power_repair lädt diese Datei zur Laufzeit und hängt sie als Kind an.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const PowerRepair = preload("res://scripts/world/power_repair.gd")
## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Ein Wartungstechniker meldet sich bei
## breaks.gd an. Pause nur ZWISCHEN zwei Verteilern (unterwegs nach getaner Arbeit) – mitten in der Arbeit legt niemand das
## Werkzeug hin. Früher nur in den ersten 4 s nach dem Losgehen: Die Fälligkeit wird alle 8–15 s neu geprüft und traf das Fenster (4 s je
## ~90 s Runde) kaum – Techniker machten so gut wie nie Pause. In der Pause ruht die Runde wie bei Panik (PAUSE), danach geht er
## weiter zu seinem Verteiler.
## Nur Zigarette oder Automat – eine kurze Pause im Stehen, die Runde geht danach weiter (eingeführt, als die linke Hand noch den
## Koffer trug; ohne Koffer bewusst gleich gelassen, damit Takt und Dauer der Runden bleiben). Reparaturtrupps (power_repair)
## kommen nur für einen Auftrag und melden sich nicht an.
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
const TechGear = preload("res://scripts/characters/tech_gear.gd")   # nur für _prewarm_gear (Ruckler 2026-11-15)
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")   # ebenso
const Squads = preload("res://scripts/net/squads.gd")   # Multiplayer Stufe 0 (2026-11-17): Agenten aller Trupps

const PER_DISTRIBUTORS := 25.0               # ein Wartungstechniker je so viele Verteiler ...
const MAX_ROUNDS := 4                        # ... höchstens so viele (mindestens einer)
const START_DELAY := Vector2(5.0, 20.0)      # Sekunden nach dem Stadtbau bis zum ersten Auftritt
const REPLACE_DELAY := Vector2(90.0, 150.0)  # getötet/bekehrt/weg: so lange bis zum Nachfolger
const SERVICE_TIME := Vector2(17.0, 23.0)    # Arbeit an einem Verteiler (~20 s)
const NEXT_CHOICES := 4                      # der nächste Verteiler: einer dieser nächsten
const LAST_KEEP := 3                         # so viele zuletzt gewartete scheiden aus
const FIRST_NEAR := 45.0                     # der erste Techniker beginnt an dem Verteiler, der so weit vom Trupp am nächsten kommt
const WALK_SPEED := 1.7                      # gedachtes Tempo der unsichtbaren Runde (m/s Luftlinie, Umwege grob eingepreist)
const UNWATCHED_DROP := 20.0                 # so lange unbeobachtet, dann wird er unsichtbar (wie power_repair)
const WALK_TIMEOUT := 120.0                  # so lange unterwegs ohne anzukommen: weiter zum nächsten Verteiler
const STUCK_TIME := 1.5
const RETRY := 10.0                          # kein laufender Verteiler / niemand erschienen: so lange bis zum nächsten Versuch
const SPARK_EVERY := Vector2(2.0, 4.5)       # seltener als bei der Reparatur – er prüft nur
const WATCH_TICK := 0.5                      # so oft prüft eine unsichtbare Runde, ob die Kamera an ihren Verteiler kommt
const RADIUS_FALLBACK := 0.8
const META := "power_maintenance"            # an der Figur, solange sie eine Runde geht
const WARM_TRIES := 60                       # so viele Probe-Körper höchstens (_prewarm_gear) ...
const WARM_MS := 600                         # ... so lange höchstens ...
const WARM_QUIET := 12                       # ... und Schluss, wenn so viele in Folge nichts Neues mehr brachten

enum Phase { WAIT, WALK, SERVICE, PAUSE, OFFSCREEN, ENTER }   # ENTER: Türsuche läuft (Ruckler 2026-11-15, _entering)


## Ein Wartungstechniker und seine Runde.
class Round:
	var person = null          # Figur in der Welt (untypisiert: kann freigegeben sein) oder null (WAIT, OFFSCREEN)
	var phase := 0             # Phase
	var wait := 0.0            # WAIT: Restzeit bis er (wieder) kommt
	var record = null          # Verteiler (power_grid Record), zu dem er geht bzw. an dem er arbeitet
	var spot := Vector3.INF    # Standplatz davor (INF = noch nicht berechnet)
	var visited: Array = []    # zuletzt gewartete Verteiler
	var work_left := 0.0       # Restarbeit am Verteiler (bleibt bei einer Unterbrechung stehen)
	var trip := 0.0            # OFFSCREEN: Restzeit des gedachten Wegs (0 = er ist am Verteiler)
	var time := 0.0
	var best := INF
	var still := 0.0
	var repath := 0.0
	var unwatched := 0.0
	var spark := 0.0
	var pose_t := 0.0
	var appeared := false      # schon einmal erschienen (der allererste Auftritt beginnt nahe dem Trupp)
	var door = null            # Türsuche von power_repair (DoorJob), solange Phase ENTER läuft


var _repair                      # power_repair.gd (Beobachtung, Türwahl)
var _crowd
var _navigation
var _squad
var _combat
var _sfx
var _rounds: Array[Round] = []
var _rng := RandomNumberGenerator.new()
var _net_id := 0                 # instance_id des Netzknotens (neue Stadt -> neu anmelden)
var _watch_clock := 0.0


func _init() -> void:
	name = "PowerMaintenance"


## repair: power_repair.gd (Elternknoten); parts wie power_repair.setup (crowd, navigation, squad, combat, sfx – alle dürfen fehlen).
func setup(repair: Node, parts: Dictionary) -> void:
	_repair = repair
	_crowd = parts.get("crowd")
	_navigation = parts.get("navigation")
	_squad = parts.get("squad")
	_combat = parts.get("combat")
	_sfx = parts.get("sfx")
	_prewarm_gear()


## RUCKLER (2026-11-15, Messläufe mit Stoppuhren je Funktion): Erschien ein Techniker, kostete crowd.spawn_unit 23 ms in EINEM
## Bild (der erste der Sitzung 52 ms) – eine gewöhnliche Figur kostet 1–2 ms. Zwei Zwischenspeicher füllten sich erst im Spiel:
## (1) Die Arbeitsausrüstung (tech_gear.gd) baut ihre Meshes beim ersten Gebrauch, den Rumpf je KÖRPERBAU (fünf Männerkörper) –
##     ein noch nicht gesehener Körperbau baute Gurt, Rucksack und Platten neu (7–36 ms).
## (2) walker.setup zeichnet Passanten als EIN gehäutetes Mesh (figure_skin.gd), gebaut je Teile-Kombination beim ersten
##     Auftreten (rund 15 ms) – auch das für jeden Techniker mit einer neuen Kombination.
## Hier entstehen deshalb beim Aufbau (hinter dem Ladeschirm) so lange Probe-Techniker an einem eigenen Knoten 80 m unter der
## Stadt, bis WARM_QUIET in Folge nichts Neues mehr in die beiden Zwischenspeicher legen (höchstens WARM_TRIES Körper bzw.
## WARM_MS); jeder wird im selben Aufruf wieder freigegeben, nichts davon wird je gezeichnet. In der Welt entsteht nichts:
## kein spawn_unit (kein Zähler, kein Signal), build_look sichert den Stadtwürfel und setzt ihn zurück (kein Zug), und dieser
## Knoten würfelt dabei nicht. Seltene Kombinationen, die die Probe-Körper nicht trafen, kosten beim ersten Auftreten weiter
## ihre ~15 ms. Auch die Reparaturtrupps (power_repair._spawn) haben davon.
func _prewarm_gear() -> void:
	if _crowd == null or not is_instance_valid(_crowd):
		return
	var humanoids = _crowd.get("_humanoids")
	if humanoids == null or not humanoids.has_method("build_look"):
		return
	var skins := FigureSkin.enabled() and is_inside_tree()   # attach verlangt einen Knoten im Baum
	var quiet := 0
	var t0 := Time.get_ticks_msec()
	for i in WARM_TRIES:
		if quiet >= WARM_QUIET or Time.get_ticks_msec() - t0 > WARM_MS:
			break
		var before := TechGear._cache.size() + int(FigureSkin.stats["meshes"])
		var holder := Node3D.new()
		if skins:
			add_child(holder)
			holder.position = Vector3(0.0, -80.0, 0.0)
		var rig: Dictionary = humanoids.build_look(holder, 1.8, HumanoidBuilder.LOOK_TECHNICIAN, false, "tech_warm_%d" % i)
		if skins:
			if FigureSkin.attach(holder, rig):
				FigureSkin.release(holder)
			remove_child(holder)
		holder.free()
		quiet = quiet + 1 if TechGear._cache.size() + int(FigureSkin.stats["meshes"]) == before else 0


func _exit_tree() -> void:
	for r: Round in _rounds:
		r.person = null
	_rounds.clear()


## Für Prüfskripte und Anzeige: [Phase-Name, Figur oder null, Verteiler-Kennung] je Runde.
func rounds_info() -> Array:
	var out: Array = []
	for r: Round in _rounds:
		var label := PowerRepair.label_of(_prop_of(r.record), r.record) if r.record != null else ""
		out.append([Phase.keys()[r.phase], r.person if r.person != null and is_instance_valid(r.person) else null, label])
	return out


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	var net := PowerRepair.live()
	if net == null:
		return
	if net.get_instance_id() != _net_id:
		_attach(net)
	if _rounds.is_empty() or _navigation == null or not _navigation.is_ready():
		return
	_watch_clock -= delta
	var look := _watch_clock <= 0.0
	if look:
		_watch_clock = WATCH_TICK
	for r: Round in _rounds:
		match r.phase:
			Phase.WAIT:
				r.wait -= delta
				if r.wait <= 0.0:
					_enter(r)
			Phase.WALK:
				_walk(r, delta)
			Phase.SERVICE:
				_service(r, delta)
			Phase.PAUSE:
				_pause(r, delta)
			Phase.OFFSCREEN:
				_offscreen(r, delta, look)
			Phase.ENTER:
				_entering(r)


## Neue Stadt (neues Netz): Runden neu anlegen. Zahl aus den Verteilern; ohne Passanten keine.
func _attach(net: Object) -> void:
	_net_id = net.get_instance_id()
	# Neues Netz in derselben Szene: alte Techniker gehören zur alten Stadt – loslassen statt verwaist
	# stehen lassen (heute baut ein Sitzungswechsel die Hauptszene neu, dann ist hier nichts zu tun)
	for old: Round in _rounds:
		_drop(old, true)
	_rounds.clear()
	if _crowd == null or _navigation == null or not _crowd.has_method("spawn_unit"):
		return
	var share: Variant = _crowd.get("population_share")
	if (share is float or share is int) and float(share) <= 0.0:
		return
	var count := _distributors().size()
	if count == 0:
		return
	# Feste Saat aus Stadtsaat und Netzgröße: dieselbe Karte, dieselben Runden – und kein Zug aus dem Stadtwürfel
	_rng.seed = hash([Config.CITY_SEED, "power_maintenance", count])
	for i in clampi(roundi(count / PER_DISTRIBUTORS), 1, MAX_ROUNDS):
		var r := Round.new()
		r.phase = Phase.WAIT
		r.wait = _rng.randf_range(START_DELAY.x, START_DELAY.y)
		_rounds.append(r)


# ==============================================================================
#  RUNDE
# ==============================================================================

## Er kommt (erster Auftritt oder Nachfolger): erster Verteiler, dann aus einer Tür in der Nähe – oder, ungesehen, gleich als Uhr.
func _enter(r: Round) -> void:
	r.record = _first_record(r)
	r.visited.clear()
	r.work_left = 0.0
	r.spot = Vector3.INF
	if r.record == null:
		r.wait = RETRY
		return
	var at := _pos_of(r.record)
	if _watched(at):
		r.spot = _spot_of(r.record, at)
		# Türsuche in Scheiben (Ruckler 2026-11-15): power_repair fragt je Bild EINEN Fußweg ab (door_step) statt zehn in
		# diesem Bild; er tritt dann ein paar Bilder später aus der Tür (_entering).
		if _repair != null and is_instance_valid(_repair) and _repair.has_method("door_job"):
			r.door = _repair.door_job(at, r.spot)
			if r.door != null:
				r.phase = Phase.ENTER
				return
	r.appeared = true
	_go_offscreen(r, 0.0)


## Phase ENTER: ein Schritt der Türsuche je Bild; steht die Tür fest, erscheint er dort und geht los (sonst unsichtbare Runde).
func _entering(r: Round) -> void:
	var door := Vector3.INF
	if _repair != null and is_instance_valid(_repair) and r.door != null:
		if not _repair.door_step(r.door):
			return
		door = r.door.pos
	r.door = null
	r.appeared = true
	if door.is_finite() and _spawn(r, door):
		_walk_to(r)
		return
	_go_offscreen(r, 0.0)


func _walk(r: Round, delta: float) -> void:
	if _lost(r) or _paused(r) or not _watched_now(r, delta):
		return
	if not _usable(r.record):
		_next(r)   # abgeschaltet, zerschossen oder weg: dort gibt es nichts zu warten
		return
	var person = r.person
	r.time += delta
	if r.time > WALK_TIMEOUT:
		_next(r)
		return
	var at := _pos_of(r.record)
	var radius := _radius_of(r.record)
	var flat := _flat(person.global_position, at)
	if flat < r.best - 0.2:
		r.best = flat
		r.still = 0.0
	else:
		r.still += delta
	var stopped: bool = person.nav_agent != null and person.nav_agent.is_navigation_finished()
	if flat <= radius + PowerRepair.ARRIVE_PAD \
			or ((stopped or r.still > STUCK_TIME) and flat <= radius + PowerRepair.STUCK_PAD and r.time > 0.5):
		_start_service(r)
		return
	r.repath -= delta
	if r.repath <= 0.0:
		r.repath = PowerRepair.REPATH
		person.move_to(r.spot)


func _start_service(r: Round) -> void:
	var person = r.person
	r.phase = Phase.SERVICE
	r.time = 0.0
	if r.work_left <= 0.0:
		r.work_left = _rng.randf_range(SERVICE_TIME.x, SERVICE_TIME.y)
	person.move_to(person.global_position)
	person.facing_override = true
	person.face_point = _center_of(r.record)


func _service(r: Round, delta: float) -> void:
	if _lost(r) or _paused(r) or not _watched_now(r, delta):
		return
	if not _usable(r.record):
		_finish_service(r)   # während der Arbeit abgeschaltet oder zerschossen: weiter (repariert wird von den Trupps)
		return
	var person = r.person
	if _flat(person.global_position, _pos_of(r.record)) > _radius_of(r.record) + PowerRepair.STUCK_PAD + 1.0:
		# weggestoßen: zurück an den Verteiler
		PowerRepair._rest(person)
		_walk_to(r)
		return
	person.facing_override = true
	person.face_point = _center_of(r.record)
	r.pose_t += delta
	PowerRepair._pose(person, r.pose_t)
	r.spark -= delta
	if r.spark <= 0.0:
		r.spark = _rng.randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
		var host := _fx_parent()
		if host != null:
			Fx.sparks(host, _center_of(r.record), PowerRepair.SPARK_COLOR, 4, 1.8)
		if _sfx != null and is_instance_valid(_sfx):
			_sfx.play_file_at(PowerRepair.SOUND_TOOL_PATH, _pos_of(r.record), 0.15, PowerRepair.SOUND_TOOL_DB)
	# Holo-Diagnose über dem linken Handschuh (nur prüfen: Suchbalken statt Füllstand)
	PowerRepair.holo_keep(_fx_parent(), _prop_of(r.record), r.record, person, -1.0, PowerRepair.OFF_COLOR)
	r.work_left -= delta
	if r.work_left <= 0.0:
		_finish_service(r)


## Fertig an diesem Verteiler (oder dort gibt es nichts mehr zu tun): weiter zum nächsten.
func _finish_service(r: Round) -> void:
	r.work_left = 0.0
	var person = r.person
	PowerRepair._release_pose(person)
	_next(r)


## Nächster Verteiler und hin (in der Welt) – findet sich keiner, wartet er hier weiter.
func _next(r: Round) -> void:
	_remember(r)
	var from: Vector3 = r.person.global_position if r.person != null and is_instance_valid(r.person) else _pos_of(r.record)
	var next = _pick_next(r, from)
	if next != null:
		r.record = next
		r.spot = Vector3.INF
		r.work_left = 0.0
	elif not _usable(r.record):
		r.record = null
	if r.record == null:
		# Kein laufender Verteiler mehr in der Stadt: Er geht als gewöhnlicher Passant weiter (kein Verschwinden vor der Kamera),
		# ein Nachfolger kommt später
		_drop(r, false)
		r.phase = Phase.WAIT
		r.wait = _rng.randf_range(REPLACE_DELAY.x, REPLACE_DELAY.y)
		return
	_walk_to(r)


func _walk_to(r: Round) -> void:
	var person = r.person
	if not r.spot.is_finite():
		r.spot = _spot_of(r.record, person.global_position)
	r.phase = Phase.WALK
	r.time = 0.0
	r.best = INF
	r.still = 0.0
	r.repath = PowerRepair.REPATH
	person.facing_override = false
	person.move_to(r.spot)


## Panik (flieht wie jeder Zivilist) oder betäubt/umgeworfen: Die Arbeit ruht, die Restarbeit bleibt.
## Ebenso in der Pause (siehe BreakRoles oben). true = er pausiert (der Aufrufer hört auf).
func _paused(r: Round) -> bool:
	var person = r.person
	if float(person.get("panic_time")) <= 0.0 and not bool(person.is_down) and not BreakRoles.on_break(person):
		return false
	PowerRepair._release_pose(person)
	r.phase = Phase.PAUSE
	return true


func _pause(r: Round, delta: float) -> void:
	if _lost(r) or not _watched_now(r, delta):
		return
	var person = r.person
	if float(person.get("panic_time")) > 0.0 or bool(person.is_down) or BreakRoles.on_break(person):
		return
	# Gefahr vorbei bzw. wieder auf den Beinen: zurück an seinen Verteiler (läuft der nicht mehr, nimmt _walk den nächsten)
	_walk_to(r)


## Unsichtbare Runde: Uhr für Weg und Arbeit; kommt die Kamera an seinen Verteiler, steht er dort schon arbeitend.
func _offscreen(r: Round, delta: float, look: bool) -> void:
	if r.record == null or not _usable(r.record):
		var next = _pick_next(r, _pos_of(r.record) if r.record != null else _squad_center())
		if next == null:
			r.phase = Phase.WAIT
			r.wait = RETRY
			return
		var from := _pos_of(r.record) if r.record != null else _pos_of(next)
		r.record = next
		r.spot = Vector3.INF
		r.trip = _trip(from, _pos_of(next))
		r.work_left = _rng.randf_range(SERVICE_TIME.x, SERVICE_TIME.y)
	if r.trip > 0.0:
		r.trip -= delta
	else:
		r.work_left -= delta
		if r.work_left <= 0.0:
			_remember(r)
			var at := _pos_of(r.record)
			var next = _pick_next(r, at)
			if next != null:
				r.record = next
				r.spot = Vector3.INF
				r.trip = _trip(at, _pos_of(next))
			r.work_left = _rng.randf_range(SERVICE_TIME.x, SERVICE_TIME.y)
	if not look or not _watched(_pos_of(r.record)):
		return
	# Die Kamera kommt an seinen Verteiler (oder an den, zu dem er gerade geht): er steht dort schon und arbeitet
	if not r.spot.is_finite():
		r.spot = _spot_of(r.record, _pos_of(r.record))
	if not _spawn(r, r.spot):
		return
	r.trip = 0.0
	_start_service(r)


func _go_offscreen(r: Round, trip: float) -> void:
	r.phase = Phase.OFFSCREEN
	r.trip = trip
	if r.work_left <= 0.0:
		r.work_left = _rng.randf_range(SERVICE_TIME.x, SERVICE_TIME.y)


## Ist er noch zu gebrauchen? Tot, bekehrt, weggeschleudert, im Wagen, aus der Welt -> loslassen; nach REPLACE_DELAY kommt ein neuer.
## true = verloren (der Aufrufer hört auf).
func _lost(r: Round) -> bool:
	var person = r.person
	var gone: bool = person == null or not is_instance_valid(person) or person.is_dead or person.get("persuaded_by") != null \
		or person.displaced or person.in_vehicle != null
	if not gone:
		return false
	_drop(r, false)
	r.phase = Phase.WAIT
	r.wait = _rng.randf_range(REPLACE_DELAY.x, REPLACE_DELAY.y)
	r.record = null
	r.work_left = 0.0
	return true


## Unbeobachtet zu lange: Figur still entfernen, die Runde läuft als Uhr weiter. false = er ist weg.
func _watched_now(r: Round, delta: float) -> bool:
	if _watched(r.person.global_position) or _watched(_pos_of(r.record)):
		r.unwatched = 0.0
		return true
	r.unwatched += delta
	if r.unwatched < UNWATCHED_DROP:
		return true
	var trip := 0.0
	if r.phase != Phase.SERVICE:
		trip = _trip(r.person.global_position, _pos_of(r.record))
	_drop(r, true)
	_go_offscreen(r, trip)
	return false


## Techniker loslassen. remove = aus der Welt nehmen (unbeobachtet); sonst bleibt er als gewöhnliche Figur (bekehrt, …) – in
## Arbeitskleidung und mit dem Beruf (Meta "trade"): Wer ihn später klont, ist trotzdem Techniker.
func _drop(r: Round, remove: bool) -> void:
	var person = r.person
	r.person = null
	if person != null and is_instance_valid(person):
		if person.has_meta(META):
			person.remove_meta(META)
		if not person.is_dead:
			PowerRepair._release_pose(person)
			if remove:
				if _crowd != null and is_instance_valid(_crowd):
					_crowd.remove_person(person)
				return
			# Er gehört ab jetzt sich selbst (Gefolge …): kein gesteuerter Auftrag mehr
			if person.get("persuaded_by") == null:
				person.controlled = false
	# tot oder weg: Am Verteiler bleibt nichts zurück (kein Koffer mehr, siehe Kopf); das Holo endet mit dem Herzschlag


## Techniker erscheinen lassen (Zivilist in Arbeitskleidung, Hände frei). false = keiner (kein Platz, kein Spawner).
func _spawn(r: Round, pos: Vector3) -> bool:
	if _crowd == null or not is_instance_valid(_crowd) or not pos.is_finite():
		return false
	var person = _crowd.spawn_unit(Config.ROLE_CIVILIAN, pos, "", PowerRepair.TECH_HEALTH, HumanoidBuilder.LOOK_TECHNICIAN)
	if person == null:
		return false
	person.equip("", null)   # spawn_unit baut immer ein Waffenmodell (Uzi als Rückfall) – der Techniker trägt keins
	person.set_meta(PowerRepair.TRADE_META, PowerRepair.TRADE_TECHNICIAN)
	person.set_meta(META, true)
	r.person = person
	r.time = 0.0
	r.best = INF
	r.still = 0.0
	r.unwatched = 0.0
	r.repath = 0.0
	r.spark = _rng.randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
	r.pose_t = _rng.randf() * 10.0
	BreakRoles.register(person, "technician", {
		"activities": ["smoke", "snack"],   # kurz und im Stehen (siehe BreakRoles oben)
		"return": false,                    # kein fester Platz: danach weiter zum nächsten Verteiler
		"can_leave": _break_ok.bind(r),
		"detach": _break_detach.bind(r),
		"resume": _break_resume.bind(r),
	})
	return true


## PAUSE (siehe BreakRoles oben): nur unterwegs nach getaner Arbeit; in der Pause nur seine eigene Runde
func _break_ok(person, r: Round) -> bool:
	if r.person != person or person == null or not is_instance_valid(person):
		return false
	if BreakRoles.on_break(person):
		return true
	# work_left > 0: unterwegs MITTEN in einer Arbeit (weggestoßen, nach Panik zurück zum Verteiler). Früher sperrte das der
	# Koffer, der dann am Verteiler stand (Pause nur mit Koffer in der Hand); ohne Koffer hält die Restarbeit dieselbe Regel.
	return r.phase == Phase.WALK and not r.visited.is_empty() and r.work_left <= 0.0


## Loslassen: Arbeitshaltung aus, die Runde ruht (PAUSE – _pause wartet, bis die Pause vorbei ist)
func _break_detach(person, r: Round) -> void:
	if r.person != person or not is_instance_valid(person) or person.is_dead:
		return
	PowerRepair._release_pose(person)
	person.facing_override = false
	r.phase = Phase.PAUSE


## Zurück: weiter zu seinem Verteiler (wie nach einer Panik)
func _break_resume(person, r: Round) -> void:
	if r.person != person or not is_instance_valid(person) or person.is_dead or r.phase != Phase.PAUSE:
		return
	if float(person.get("panic_time")) <= 0.0 and not bool(person.is_down) and r.record != null:
		_walk_to(r)


func _remember(r: Round) -> void:
	if r.record == null:
		return
	r.visited.erase(r.record)
	r.visited.append(r.record)
	while r.visited.size() > LAST_KEEP:
		r.visited.pop_front()


# ==============================================================================
#  VERTEILER
# ==============================================================================

## Alle lebenden Verteiler des Netzes (power_grid.distributors) – leer ohne Netz.
static func _distributors() -> Array:
	var g := PowerRepair.grid()
	if g == null or not g.has_method("distributors"):
		return []
	var list: Variant = g.call("distributors")
	return list if list is Array else []


## Läuft er und gibt es ihn noch?
static func _usable(record) -> bool:
	if record == null:
		return false
	var g := PowerRepair.grid()
	if g != null and g.has_method("is_alive") and not bool(g.call("is_alive", record)):
		return false
	return PowerRepair.state_of(record) == PowerRepair.STATE_ON


## Laufende Verteiler, zu denen gerade keine andere Runde geht
func _free_records(r: Round) -> Array:
	var taken: Array = []
	for other: Round in _rounds:
		if other != r and other.record != null:
			taken.append(other.record)
	var out: Array = []
	for record: Variant in _distributors():
		if not taken.has(record) and _usable(record):
			out.append(record)
	return out


## Erster Verteiler einer Runde: beim allerersten Auftritt der ersten Runde der, der FIRST_NEAR m vom Trupp am nächsten kommt;
## sonst ein beliebiger freier.
func _first_record(r: Round) -> Variant:
	var pool := _free_records(r)
	if pool.is_empty():
		return null
	var center := _squad_center()
	if not r.appeared and r == _rounds[0] and center.is_finite():
		var best: Variant = null
		var best_gap := INF
		for record: Variant in pool:
			var gap := absf(_flat(_pos_of(record), center) - FIRST_NEAR)
			if gap < best_gap:
				best_gap = gap
				best = record
		return best
	return pool[_rng.randi() % pool.size()]


## Nächster Verteiler: einer der NEXT_CHOICES nächsten freien (ohne den jetzigen und die zuletzt gewarteten); gibt es keinen,
## auch zuletzt gewartete; sonst null.
func _pick_next(r: Round, from: Vector3) -> Variant:
	var pool: Array = []
	var fallback: Array = []
	for record: Variant in _free_records(r):
		if record == r.record:
			continue
		if r.visited.has(record):
			fallback.append(record)
		else:
			pool.append(record)
	if pool.is_empty():
		pool = fallback
	if pool.is_empty():
		return null
	if from.is_finite():
		pool.sort_custom(func(a: Variant, b: Variant) -> bool: return _flat(_pos_of(a), from) < _flat(_pos_of(b), from))
	return pool[_rng.randi() % mini(NEXT_CHOICES, pool.size())]


static func _prop_of(record) -> Variant:
	var prop: Variant = PowerRepair.field(record, ["prop"])
	return prop if prop != null and is_instance_valid(prop) else null


## Fußpunkt des Verteilers
static func _pos_of(record) -> Vector3:
	var prop: Variant = _prop_of(record)
	if prop != null:
		return prop.position
	var node: Variant = PowerRepair.field(record, ["node"])
	if node is Node3D and is_instance_valid(node):
		return (node as Node3D).global_position
	return Vector3.INF


static func _radius_of(record) -> float:
	var prop: Variant = _prop_of(record)
	return float(prop.radius) if prop != null else RADIUS_FALLBACK


static func _center_of(record) -> Vector3:
	var prop: Variant = _prop_of(record)
	if prop != null:
		return PowerRepair.center_of(prop)
	return _pos_of(record) + Vector3.UP


## Standplatz vor dem Verteiler (power_repair.stand_spot – Vorderseite laut Netz, auf die Navigation eingerastet)
func _spot_of(record, from: Vector3) -> Vector3:
	var prop: Variant = _prop_of(record)
	if prop != null:
		return PowerRepair.stand_spot(prop, record, _navigation, from)
	return _navigation.closest_point(_pos_of(record))


# ==============================================================================
#  HILFEN
# ==============================================================================

func _watched(pos: Vector3) -> bool:
	if not pos.is_finite() or _repair == null or not is_instance_valid(_repair):
		return false
	return bool(_repair.watched(pos))


## Mitte der lebenden Agenten – Vector3.INF ohne Trupp. Multiplayer Stufe 0: über die Agenten aller Trupps (ein Trupp: wie bisher).
func _squad_center() -> Vector3:
	if _squad == null or not is_instance_valid(_squad):
		return Vector3.INF
	var sum := Vector3.ZERO
	var n := 0
	for agent in Squads.all_agents():
		if is_instance_valid(agent) and not agent.is_dead:
			sum += agent.global_position
			n += 1
	return sum / n if n > 0 else Vector3.INF


func _fx_parent() -> Node3D:
	if _combat != null and is_instance_valid(_combat) and _combat is Node3D:
		return _combat as Node3D
	return null


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Gedachte Wegzeit der unsichtbaren Runde (Luftlinie / WALK_SPEED); 0, wenn ein Ende unbekannt ist
static func _trip(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return 0.0
	return _flat(a, b) / WALK_SPEED
