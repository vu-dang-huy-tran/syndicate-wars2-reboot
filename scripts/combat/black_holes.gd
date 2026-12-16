extends Node3D
## black_holes.gd – Die Graviton Gun schießt eine Kugel aus verdichteter Schwerkraft ab. Am Ziel wird sie zum
## SCHWARZEN LOCH (Wunsch 2026-09-25): Es zieht alles in der Nähe an – Menschen, Autos, Wracks, liegende Waffen,
## Leichen, Müll, Kisten, Tonnen – und lässt es um sich kreisen. Am Ende seiner Lebenszeit zerfällt es in einer
## Explosion so stark wie eine Rakete (Wunsch 2026-09-25), und alles, was kreiste, fliegt nach außen weg.
##
## ABLAUF je Loch: FLUG (klein, schon mit Lichtbeugung und schon mit Sog: Was nah an der Bahn liegt, reißt die
## Kugel mit wie einen Kometenschweif) -> OFFEN (wächst in GROW_TIME auf, wandert, saugt LIFE Sekunden) ->
## KOLLAPS (Schatten schrumpft, alles wird eng herangezogen, der Photonenring blitzt) -> Explosion und Auswurf.
##
## WAS ES SAUGT, und wem es gehört, solange es kreist:
##   - Straßenkram (props.take_pieces / tear_loose): Die Knoten gehören dem Loch und kommen über
##     props.throw_piece in die Trümmerphysik zurück. Hohes (Laternen, Bäume, Masten) knickt zum Loch hin um.
##   - Autos (traffic.seize) und Wracks (destruction.seize_wreck): gehören dem Loch; danach fliegen sie im
##     Bogen weg und schlagen als Wrack auf (traffic.wreck_seized / destruction.settle_wreck). Autos explodieren
##     dabei wie jedes zerstörte Auto (combat._on_car_destroyed).
##   - Physikkörper (Ragdoll-Segmente und Teile über gore.pull_groups, liegende Waffen, Rauchgranaten-Dosen)
##     bleiben Physik. Das Loch setzt nur ihre Geschwindigkeit (Bahnregler, Schwerkraft ausgeglichen).
##   - Lebende zieht walker.drag zur Mitte – wer wegrennt, kommt am Rand noch davon, weiter innen nicht mehr. Im
##     Kern (KILL_RADIUS) nehmen sie Schaden, sterben, werden Ragdoll und kreisen mit.
## ES REISST ALLES HINEIN, AUCH DIE EIGENEN AGENTEN UND DAS GEFOLGE (Wunsch 2026-09-25: "meine Agenten können
## auch reingerissen werden, alles"). Sitzen Agenten im Auto, wirft das Fahrzeug-System sie vorher hinaus
## (traffic.seize -> car_seizing -> vehicle_control), dann holt das Loch Wagen und Agenten einzeln. Einzige Ausnahme:
## der Schütze, solange seine Kugel FLIEGT – sie startet an seiner Mündung und risse ihn sonst beim Abschuss mit.
## Ist das Loch offen, zieht es auch ihn. Die Explosion am Ende ist eine Rakete (combat._explode).
##
## LICHTBEUGUNG sitzt im Umriss-Post-Process (shaders/outline_dither.gdshader, Uniforms bh_*): Einsteinring,
## schwarzer Schatten, Photonenring. Dort und nicht auf einer eigenen Scheibe vor der Kamera, weil der Post-
## Process ein Vollbild im Transparent-Pass ist: Eine Scheibe danach bekäme nur die Bildkopie OHNE Umrisse,
## Tiefenschärfe und Lichtstreifen, und die Linse läge als glatter Fleck im gezeichneten Bild. So werden die
## Umrisse mitgebogen. Die leuchtende Scheibe (black_hole_disk.gdshader) ist deshalb UNDURCHSICHTIG
## (Alpha-Schere): Sie steht im Bild vor dem Post-Process und wird mitgebeugt – ihre Rückseite erscheint als
## Bogen über dem Schatten, wie man es von Bildern Schwarzer Löcher kennt.
##
## SCHÜSSE (Wunsch 2026-10-05: "Das schwarze Loch soll auch Schüsse ablenken."): Wie das Licht knickt jeder Schuss, der
## durch die Linse geht, zum Loch hin (bend_path; combat._shot_trace verfolgt den Weg Abschnitt für Abschnitt). Wer den
## Schatten trifft, dessen Schuss bleibt drin. Raketen fliegen im Bogen und werden im Schatten verschluckt (steer).
## Sichtlinien, Mauszielen und Laservisier bleiben gerade (combat._trace) – das sind Blicke, keine Schüsse.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const DISK_SHADER := preload("res://shaders/black_hole_disk.gdshader")

enum { FLIGHT, OPEN, COLLAPSE }

const MAX_OPEN := 8               # so viele OFFENE Löcher gleichzeitig, darüber zerfällt das älteste offene. Kugeln im
                                  # Flug werden nie verdrängt – sonst zerfiel die zweite Trupp-Salve die erste im Flug
const LENS_SLOTS := 8             # Linsenplätze im Umriss-Shader (bh_*[8]); die nächsten SICHTBAREN bekommen einen
const WALL_CLEAR := 3.0           # so weit bleibt die Mitte von Wänden weg – sonst kreist die halbe Bahn in der Fassade
const FLIGHT_SPEED := 12.0        # m/s der Kugel (stats "speed"); langsam genug, dass man den Sog im Flug sieht
const FLIGHT_SIZE := 0.28         # so groß ist die Kugel im Flug, gemessen am offenen Loch
## SOG SCHON IM FLUG (Wunsch 2026-09-25: "wenn das Loch losfliegt, soll es schon saugen"): Reichweite als Anteil
## von PULL_RADIUS (13 m -> 5,9 m um die Kugel). Eingefangenes fliegt mit – die Bahnen bekommen die Geschwindigkeit
## der Kugel vorgesteuert (_orbit_velocity), sonst hinge alles fünf Meter hinterher. Kernschaden gibt es erst am Ziel.
const FLIGHT_PULL := 0.6          # "saug mehr" (2026-09-25): 18 m × 0,6 = 10,8 m um die fliegende Kugel
const FLIGHT_BEND := 0.6          # Laternen und Bäume an der Flugbahn knicken schwächer an
const HOVER := 2.3                # so hoch schwebt die Mitte über dem Boden
const GROUND_PROBE := 6.5         # so weit unter dem Ziel wird Boden gesucht (sonst: Wand hoch oben)
const GROW_TIME := 0.45
const LIFE := 6.0                 # Lebenszeit (stats "life")
const COLLAPSE_TIME := 0.45
const TICK := 0.1                 # Einsammeln und Kernschaden
# Wandern (Wunsch 2026-09-25: "an der Stelle soll das Loch etwas wandern"): eine ruhige Drift in weichen Bögen um
# den Einschlagpunkt. Was kreist, zieht es mit – der Bahnregler rechnet immer zur aktuellen Mitte.
const WANDER_SPEED := 0.9         # m/s
const WANDER_RADIUS := 4.5        # so weit höchstens vom Einschlagpunkt
const WANDER_TURN := 1.1          # rad/s: so stark schlängelt es
const WANDER_WALL := 2.5          # so weit voraus wird nach Wänden getastet (dort dreht es ab)
const WANDER_LIFT := 3.0          # 1/s: so schnell folgt die Höhe dem Boden (Bordstein, Stufen)
## "SAUG MEHR" (Wunsch 2026-09-25): Reichweite 13 -> 18 m, Einsaugfront 1,6 -> 1,0 s, Sog auf Menschen 11 -> 15 m/s
## und linear statt steil abfallend, Deckel 70 -> 110 Dinge und 5 -> 8 Autos, Bahnregler schneller, und Hohes im
## inneren Bereich wird herausgerissen statt nur umgeknickt (RIP_SHARE).
const PULL_RADIUS := 18.0         # Reichweite des Sogs (stats "pull")
const CAPTURE_FRONT := 1.0        # s: so lange wächst der Einsaugradius von 35 % auf den vollen Sog
const BAND_DOWN := 1.5            # so weit unter dem Boden des Lochs wird nichts mehr erfasst ...
const BAND_UP := 6.0              # ... und so weit darüber (Etagen, Dächer)
const CATCH_MAX := 110            # so viele Dinge kreisen höchstens um ein Loch
const CARS_MAX := 8
const WAKE_MAX := 4               # so viele liegende Leichen werden je Takt wieder Ragdoll
const BEND_SHARE := 0.7           # im inneren Anteil des Sogs knicken Laternen, Bäume und Masten zum Loch hin ...
const BEND_DAMAGE := 40.0         # ... je Takt, am Rand weniger (props.pull_over)
const RIP_SHARE := 0.4            # ... und noch weiter innen werden sie herausgerissen und kreisen mit (props.RIP_KINDS)
# Lebende
const DRAG_MAX := 15.0            # m/s Sog direkt am Kern ...
const DRAG_CURVE := 1.0           # ... und so fällt er nach außen ab: linear, auf halbem Weg noch 7,5 m/s – mehr, als
                                  # ein flüchtender Passant rennt
const DRAG_SWIRL := 0.35          # Anteil quer zur Richtung: sie werden im Bogen hineingezogen
const KILL_RADIUS := 1.8          # waagerecht: hier nimmt man Kernschaden
const SPIDER_DRAG_SHARE := 0.8    # Miliz-Spinne: so viel vom Sog auf Menschen (schwer, aber es reißt ALLES hinein)
const SPIDER_CORE_REACH := 1.9    # ... und ihr Kern reicht um ihren halben Rumpf weiter (Rumpfmitte statt Füße)
const DRONE_BAND_UP := 12.0       # Polizeidrohnen: so hoch über dem Boden des Lochs werden sie noch erfasst (Streife 5,8 m)
const DRONE_CORE_REACH := 1.6     # ... ihr Kern reicht um den halben Wagen weiter (Trefferzylinder 1,75 m)
const DRONE_CRUSH_DAMAGE := 9999.0  # ... und dort sind sie sofort hin
const CORE_DPS := 1.6             # Kernschaden je Sekunde = stats.damage × CORE_DPS (Passant: tot in ~0,7 s)
const CORE_STRENGTH := 90.0       # Trefferwucht für Ragdoll und Zerreißen (walker.set_last_hit). Unter GIB_DAMAGE
                                  # (100): ein, zwei Gliedmaßen statt Vollzerlegung – sonst füllte jeder Kerntod das
                                  # Teile-Budget (24) mit fünf Körpern
# Kollaps
const EXPLOSION_SHARE := 1.22     # Explosion = stats.damage × das: 90 -> 110, genau der Raketenwerfer
const EXPLOSION_RADIUS := 4.5     # wie der Raketenwerfer (stats "radius")
const SQUEEZE_AGE := 0.2          # so viel enger werden die Bahnen bis zum Ende der Lebenszeit ...
const SQUEEZE_COLLAPSE := 0.35    # ... und auf diesen Anteil zieht der Kollaps sie zusammen
# Bahnen
const RADIAL_GAIN := 2.0          # m/s je Meter Abweichung vom Bahnradius
const RADIAL_MAX := 16.0          # schneller wird nichts hineingezogen
const PLANE_GAIN := 1.6           # so kräftig in die Bahnebene
const FLING_GRAVITY := 16.0       # geschleuderte Autos und Wracks (wie police_drones._crash)
const FLING_TIMEOUT := 5.0
# Bild
const LENS_RADIUS := 7.0          # Halbmesser der Beugung (m)
const HORIZON := 0.75             # Schatten (m)
const EINSTEIN := 1.6             # Einsteinring (m)
const SWIRL := 0.55               # Mitdrehen des Bildes am Einsteinring (rad)
const RING_COLOR := Color(0.85, 0.66, 1.0)
const RING_ENERGY := 5.0          # dünne Linie: Helligkeit statt Breite (siehe look-Notizen, scan_laser)
const DISK_OUTER := 2.7
const DISK_INNER := 0.38          # Anteil von DISK_OUTER (1,03 m – knapp außerhalb des Photonenrings)
const DISK_TILT := 0.62           # rad: die Scheibe kippt von der Kamera weg und wird fast von der Kante gesehen
const LIGHT_COLOR := Color(0.62, 0.38, 1.0)
const LIGHT_ENERGY := 3.0
const LIGHT_RANGE := 11.0
const STREAKS := 36               # einfallende Lichtschlieren je Loch
const STREAK_COLOR := Color(0.78, 0.6, 1.0)
const STREAK_ENERGY := 5.0
const ALARM_RADIUS := 24.0         # wie eine Explosion (combat.PANIC_RADIUS × 1,5): Passanten fliehen
const CHUNKS := 20                # Asphaltbrocken und Papier, die das Loch beim Öffnen aus dem Boden reißt
# Schüsse ablenken (Wunsch 2026-10-05: "Das schwarze Loch soll auch Schüsse ablenken.") – siehe bend_path und steer
const DEFLECT_K := 1.2            # rad·m: Knick = DEFLECT_K / b, b = kleinster Abstand der Schusslinie zur Mitte. Offenes Loch:
                                  # 3 m -> 23°, 1,5 m -> 46°, 1 m -> 69°; die Kugel im Flug nur × FLIGHT_SIZE
const DEFLECT_MAX := 1.3          # rad (75°): stärker knickt nichts – sonst flöge ein Streifschuss zurück zum Schützen
const DEFLECT_EDGE := 0.7         # ab diesem Anteil der Linse läuft der Knick weich auf 0 aus (kein Sprung am Linsenrand)
const DEFLECT_HOLES := 2          # an so vielen Löchern hintereinander knickt ein Schuss
const SWALLOW_FLASH_MS := 120     # verschluckte Schüsse blitzen höchstens so oft auf (Minigun 16/s, Licht-Budget der Explosionen)


## Ein Ding, das um ein Loch kreist.
class Catch:
	var kind := ""              # "piece" (Straßenkram, Trümmer), "car", "wreck", "body" (Physikkörper)
	var key                     # Eindeutigkeit (Knoten, Walker der Ragdoll, Körper)
	var node: Node3D            # kinematisch bewegt (piece, car, wreck)
	var bodies: Array = []      # RigidBody3D (body): alle Segmente einer Ragdoll teilen EINE Bahn
	var car = null              # traffic.Car bei "car"
	var pivot := Vector3.ZERO   # Mitte des Objekts in seinen lokalen Koordinaten: um sie dreht es sich
	var velocity := Vector3.ZERO
	var radius := 2.5           # Bahnradius
	var axis := Vector3.UP      # Normale der Bahnebene, mit Drehsinn
	var omega := 2.0            # Winkelgeschwindigkeit auf der Bahn (rad/s)
	var gain := 3.0             # so schnell folgt die Geschwindigkeit dem Bahnwunsch (1/s)
	var spin := Vector3.ZERO    # Eigendrehung (Achse × rad/s)
	var floor := 0.3            # so weit darf die Mitte an den Boden heran
	var lie := true             # Landepose beim Auswurf (props.throw_piece): auf der Seite oder flach aufliegend


class Hole:
	var shooter = null
	var stats := {}
	var state := FLIGHT
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var target := Vector3.ZERO
	var speed := FLIGHT_SPEED
	var velocity := Vector3.ZERO  # wie schnell sich die Mitte bewegt (Flug, Wandern): Vorsteuerung der Bahnen
	var travelled := 0.0
	var reach := 0.0
	var age := 0.0              # seit der Ankunft
	var life := LIFE
	var pull := PULL_RADIUS
	var fade := 0.0             # Kollaps 0..1
	var collapse_from := 1.0    # Größe beim Beginn des Kollapses (eine verdrängte Kugel ist noch klein)
	var size := FLIGHT_SIZE     # Wirkung und Bild 0..1
	var flare := 0.0            # Aufleuchten des Photonenrings
	var squeeze := 1.0          # Bahnen enger (Alter, Kollaps)
	var ground := 0.0           # Boden unter der Mitte
	## Fahrbahnhöhe (Terrain.height_at) unter der Mitte, solange der Boden des Lochs das GELÄNDE ist – dann folgen
	## Höhenband und Bahnboden dem Hang (_slope_shift). NAN auf Dach und Etage und ohne Gelände.
	var slope_base := NAN
	var anchor := Vector3.ZERO  # Einschlagpunkt: um ihn herum wandert das Loch
	var heading := 0.0          # Wanderrichtung (rad, waagerecht)
	var wobble := 0.0           # Phase des Schlängelns (je Loch verschieden)
	var hover := true           # hat Boden unter sich: Höhe folgt ihm (sonst hängt es vor einer hohen Wand)
	var tick := 0.0
	var trail := 0.0
	var spin_sign := 1.0
	var catches: Array = []
	var dragged: Array = []     # Lebende im Sog – Richtung und Stärke rechnet _physics_process je Schritt neu
	var disk: MeshInstance3D
	var light: OmniLight3D
	var streaks: MultiMeshInstance3D
	var streak_state: Array = []
	var core: MeshInstance3D    # schwarze Kugel, nur ohne Post-Process (TOON_OUTLINES aus)
	var net_id := 0             # Multiplayer Stufe 3b (2026-11-18): Spiel-ID, nur im Mehrspieler vergeben (HOLE_FIRE, O_HOLE)
	var net_prev := Vector3.ZERO  # Mitspieler: Lage im letzten Bild (Geschwindigkeit der Mitte für die lokalen Bahnen)
	var net_posed := false      # Mitspieler: schon eine Lage vom Host (O_HOLE) bekommen
	var net_t := 0.0            # Mitspieler: Alter der Puppe (Notbremse, falls HOLE_END nie käme)


var combat                        # combat.gd: Ziele, Schaden, Explosion, Handles auf Verkehr und Zerstörung
var _holes: Array = []
var _owned := {}                  # Knoten / Walker / Körper -> Hole: jedes Ding kreist nur um EIN Loch
var _flung: Array[Dictionary] = []  # weggeschleuderte Autos und Wracks im Flug (überleben ihr Loch)
var _post: ShaderMaterial
var _post_checked := false
var _lens_on := false
var _disk_material: ShaderMaterial
var _streak_mesh := BoxMesh.new()
var _chunk_mesh := BoxMesh.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _swallow_ms := -100000        # letzter Lichtblitz eines verschluckten Schusses (SWALLOW_FLASH_MS)


func setup(p_combat) -> void:
	combat = p_combat
	name = "BlackHoles"
	# NACH allen Kamerabewegungen (vehicle_control führt die Kamera im eigenen _process dem Wagen nach): Linse und
	# gezeichnetes Bild benutzen so dieselbe Kamera, der Schatten rutscht beim Fahren nicht von der Scheibe
	process_priority = 100
	_streak_mesh.size = Vector3.ONE
	_chunk_mesh.size = Vector3.ONE


func _exit_tree() -> void:
	_clear_lens()


## Schuss (combat._update_firing, kind "graviton"): Die Kugel fliegt von der Mündung zum Zielpunkt.
func fire(shooter, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var open: Array = []
	for other: Hole in _holes:
		if other.state == OPEN:
			open.append(other)
	if open.size() >= MAX_OPEN:
		_start_collapse(open[0])   # das älteste OFFENE macht Platz – nie eine Kugel im Flug
	var h := Hole.new()
	h.shooter = shooter
	h.stats = stats
	h.life = float(stats.get("life", LIFE))
	h.pull = float(stats.get("pull", PULL_RADIUS))
	h.speed = float(stats.get("speed", FLIGHT_SPEED))
	h.spin_sign = 1.0 if randf() < 0.5 else -1.0
	var reach := WeaponStats.range_with_height(stats, muzzle, aim)
	h.target = _goal(muzzle, aim, reach)
	h.pos = muzzle
	h.dir = (h.target - muzzle).normalized() if h.target.distance_to(muzzle) > 0.01 else Vector3.FORWARD
	h.reach = muzzle.distance_to(h.target)
	h.velocity = h.dir * h.speed
	var ground := _ground_y(muzzle + Vector3.UP * 0.2, GROUND_PROBE)
	h.ground = ground if not is_nan(ground) else muzzle.y - 1.3
	_build_visuals(h)
	_holes.append(h)
	if net_bus != null:   # Multiplayer Stufe 3b: HOLE_FIRE (Spiel-ID nur im Mehrspieler)
		_net_fire(h, muzzle)
	var color: Color = stats.get("color", LIGHT_COLOR)
	Fx.flash(combat, muzzle, color, 6.0, 6.0, 0.3)
	Fx.sparks(combat, muzzle, color.lightened(0.3), 10, 4.0)


## Wo die Kugel stehen bleibt: am Zielpunkt, aber HOVER über dem Boden darunter – sonst kreiste alles im Asphalt.
## Zielt man hoch an eine Fassade (kein Boden in GROUND_PROBE), bleibt sie einen Meter vor dem Ziel.
func _goal(muzzle: Vector3, aim: Vector3, reach: float) -> Vector3:
	var to := aim - muzzle
	var goal := aim
	if to.length() > reach:
		goal = muzzle + to.normalized() * reach
	var ground := _ground_y(goal + Vector3.UP * 0.5, GROUND_PROBE)
	if not is_nan(ground):
		return Vector3(goal.x, maxf(goal.y, ground + HOVER), goal.z)
	return goal - to.normalized() * minf(WALL_CLEAR, to.length() * 0.5)


## Bodenhöhe unter pos (Boden, Gehweg, Etagenplatte, Dach) oder NAN.
func _ground_y(pos: Vector3, depth: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * depth,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return NAN
	return float(hit["position"].y)


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if combat == null:
		return
	for h: Hole in _holes.duplicate():
		match h.state:
			FLIGHT:
				_fly(h, delta)
				if h.state == FLIGHT:
					h.tick -= delta
					if h.tick <= 0.0:
						h.tick = TICK
						_track_ground(h)
						_gather(h)
			OPEN:
				h.age += delta
				h.size = lerpf(FLIGHT_SIZE, 1.0, smoothstep(0.0, GROW_TIME, h.age))
				h.squeeze = 1.0 - SQUEEZE_AGE * clampf(h.age / h.life, 0.0, 1.0)
				h.tick -= delta
				if h.tick <= 0.0:
					h.tick = TICK
					_probe_way(h)
					_gather(h)
				_wander(h, delta)
				if h.age >= h.life:
					_start_collapse(h)
			COLLAPSE:
				h.fade = minf(h.fade + delta / COLLAPSE_TIME, 1.0)
				var k := h.fade * h.fade
				h.size = lerpf(h.collapse_from, 0.25 * h.collapse_from, k)
				h.flare = k
				h.squeeze = lerpf(1.0 - SQUEEZE_AGE, SQUEEZE_COLLAPSE, h.fade)
		if not _holes.has(h):
			continue
		for c: Catch in h.catches:
			if c.node != null:
				_move_node(h, c, delta)
		_update_visuals(h, delta)
		if h.state == COLLAPSE and h.fade >= 1.0:
			_detonate(h)
	_update_flung(delta)
	_update_lens()


## Physikkörper und Lebende im Physiktakt: Sonst liefe der Bahnregler bei niedriger Bildrate gegen mehrere
## Physikschritte je Bild an und die Körper ruckelten.
## Der Sog der Lebenden wird hier je Schritt aus der AKTUELLEN Mitte gerechnet: Im Flug legt die Kugel je Takt
## (TICK) über einen Meter zurück, eine im Takt gemerkte Richtung zeigte dann hinter sie.
## Der Sog MEHRERER Löcher wird je Figur aufsummiert und einmal gesetzt: walker.drag setzt, statt zu addieren – sonst
## überschriebe das jüngste, ferne Loch den starken Griff eines alten, nahen.
func _physics_process(delta: float) -> void:
	var pulls := {}
	for h: Hole in _holes:
		for c: Catch in h.catches:
			if c.kind == "body":
				_steer_bodies(h, c, delta)
		var reach := _pull(h)
		var scale := 0.7 + 0.3 * h.size
		for walker in h.dragged:
			if not is_instance_valid(walker) or walker.is_dead or not walker.has_method("drag"):
				continue
			var p: Vector3 = walker.global_position
			var flat := Vector3(h.pos.x - p.x, 0.0, h.pos.z - p.z)
			var d := flat.length()
			if d > reach or d < 0.05:
				continue
			var inward := flat / d
			var swirl := Vector3.UP.cross(inward) * h.spin_sign
			var strength := DRAG_MAX * pow(1.0 - d / reach, DRAG_CURVE) * scale
			pulls[walker] = pulls.get(walker, Vector3.ZERO) + (inward + swirl * DRAG_SWIRL).normalized() * strength
	for walker in pulls.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if is_instance_valid(walker):
			walker.drag((pulls[walker] as Vector3).limit_length(DRAG_MAX))
	_pull_spiders()
	_pull_drones()


func _fly(h: Hole, delta: float) -> void:
	h.velocity = h.dir * h.speed
	var step := h.speed * delta
	var left := h.reach - h.travelled
	var ahead := minf(step, left)
	# Schütze nur gültig oder null weiterreichen (2026-11-16): Stirbt er, während das Loch fliegt, und wird freigegeben,
	# warf _trace sonst je Bild einen Skriptfehler ("Left operand of 'is' is a previously freed instance", own_wall_rids).
	var hit: Dictionary = combat._trace(h.pos, h.dir, ahead + 0.3, h.shooter if is_instance_valid(h.shooter) else null)
	if hit["hit"]:
		h.pos = _stop_at(h, hit)
		_arrive(h)
		return
	if step >= left:
		h.pos = h.target
		_arrive(h)
		return
	h.pos += h.dir * step
	h.travelled += step
	h.trail -= delta
	if h.trail <= 0.0:
		h.trail = 0.06
		Fx.sparks(combat, h.pos, RING_COLOR, 3, 1.5)


## Die Kugel trifft unterwegs etwas: Wand -> einen Meter davor, sonst kurz vor dem Treffer. Danach wie beim Ziel
## HOVER über den Boden, wenn einer in Reichweite ist.
func _stop_at(h: Hole, hit: Dictionary) -> Vector3:
	var point: Vector3 = hit["point"]
	var normal: Vector3 = hit["normal"]
	var at := point - h.dir * 0.5
	if hit["walker"] == null and hit["car"] == null and normal.y < 0.5:
		# Wand: WALL_CLEAR davor, höchstens so weit, wie die Kugel schon geflogen ist (nie hinter den Schützen)
		at = point + normal * minf(WALL_CLEAR, h.travelled + 0.5)
	var ground := _ground_y(at + Vector3.UP * 0.3, GROUND_PROBE)
	if not is_nan(ground):
		at.y = maxf(at.y, ground + HOVER)
	return at


func _arrive(h: Hole) -> void:
	h.state = OPEN
	h.age = 0.0
	h.tick = 0.0
	h.velocity = Vector3.ZERO
	var ground := _ground_y(h.pos + Vector3.UP * 0.2, GROUND_PROBE)
	h.ground = ground if not is_nan(ground) else h.pos.y - HOVER
	h.hover = not is_nan(ground) and h.pos.y - h.ground < HOVER + 1.0
	h.anchor = h.pos
	h.heading = randf() * TAU
	h.wobble = randf() * TAU
	var color: Color = h.stats.get("color", LIGHT_COLOR)
	var foot := Vector3(h.pos.x, h.ground, h.pos.z)
	_update_slope(h)
	# Einsaugen: ein Ring am Boden, der sich ZUSAMMENZIEHT, und die Krümmung mit Kernsog
	Fx.ring(combat, foot, h.pull * 0.6, 0.6, color, 0.7, 0.1)
	Fx.shock_lens(combat, h.pos, 18.0, 0.8, 0.08, 0.18)
	Fx.flash(combat, h.pos, color, 14.0, 12.0, 0.6)
	if combat._sfx != null:
		combat._sfx.play_file_at(WeaponStats.sound_path("time_machine"), h.pos, 0.03, 3.0, 0.5)
	combat._alarm(h.pos, ALARM_RADIUS)
	if h.hover:
		_spawn_chunks(h)   # vor einer hohen Fassade ohne Boden darunter gäbe es nichts herauszureißen


func _start_collapse(h: Hole) -> void:
	if h.state == COLLAPSE:
		return
	if h.state == FLIGHT:
		_arrive(h)   # im Flug verdrängt: an Ort und Stelle öffnen und sofort zerfallen
	h.collapse_from = h.size
	h.state = COLLAPSE
	h.fade = 0.0
	h.velocity = Vector3.ZERO
	h.dragged.clear()
	if combat._sfx != null:
		combat._sfx.play_file_at(WeaponStats.sound_path("weapon_power_up"), h.pos, 0.03, 0.0, 0.6)


## Ende der Lebenszeit: alles, was kreist, fliegt nach außen weg, dann die Explosion (so stark wie eine Rakete).
func _detonate(h: Hole) -> void:
	if net_bus != null:   # Multiplayer Stufe 3b: HOLE_END (die Explosion kommt als EXPLODE)
		net_bus.call("hole_end", h.net_id, h.pos)
	_release_all(h)
	# Die Explosion sitzt etwas unter der Mitte: Der Sprengradius wird zu den FÜSSEN der Figuren gemessen, und in
	# 2,3 m Höhe erreichte eine Rakete von 4,5 m Radius am Boden nur noch gut 3,8 m.
	var boom := h.pos
	if h.pos.y - h.ground < HOVER + 1.0:
		boom.y = maxf(h.ground + 0.9, h.pos.y - 1.3)
	var shooter = h.shooter if is_instance_valid(h.shooter) else null
	var damage := float(h.stats.get("damage", 90.0)) * EXPLOSION_SHARE
	combat._explode(boom, float(h.stats.get("radius", EXPLOSION_RADIUS)), damage, shooter, true, 1, false)
	Fx.flash(combat, h.pos, LIGHT_COLOR, 18.0, 14.0, 0.5)
	Fx.ring(combat, Vector3(h.pos.x, h.ground, h.pos.z), 0.5, h.pull * 0.7, RING_COLOR, 0.6, 0.1)
	_free_visuals(h)
	_holes.erase(h)


# ==============================================================================
#  SCHÜSSE ABLENKEN
# ==============================================================================
## Wunsch 2026-10-05: "Das schwarze Loch soll auch Schüsse ablenken." Jeder Schuss, der an einem Loch vorbeigeht, knickt zu
## ihm hin wie das Licht in der Linse – Kugeln, Laser, Plasmalanze, Repulsor, Geschütz, ebenso die Schüsse von Passanten,
## Polizei, Drohnen und Spinnen (alle laufen über combat._shot_trace). Gerechnet wie die Lichtablenkung an einer Masse:
## Knick = DEFLECT_K / b, b = kleinster Abstand der Schusslinie zur Mitte. Statt einer Kurve EIN Knick am Punkt der größten
## Annäherung – dort schneiden sich die beiden Geraden einer echten Bahn, und ein Loch kostet so nur einen Strahl mehr je
## Schuss. Die Wirkung wächst mit dem Loch (h.size: die Kugel im Flug lenkt schon ab, aber schwach), reicht so weit wie die
## sichtbare Linse (dieselbe Formel wie _update_lens) und schwindet am Ende des Kollapses mit dem Bild.

## Gibt es gerade ein Loch? combat fragt das vor JEDEM Schuss (auch jedem NPC-Schuss) – ohne Loch bleibt er eine Gerade, und
## nichts wird angelegt.
func has_holes() -> bool:
	return not _holes.is_empty()


## Halbmesser der Ablenkung: so weit wie die sichtbare Linse (_update_lens).
func _deflect_lens(h: Hole) -> float:
	return LENS_RADIUS * (0.3 + 0.7 * h.size)


## Stärke (rad·m): wächst mit dem Loch, verlischt am Ende des Kollapses mit dem Bild (wie fade in _update_lens).
func _deflect_strength(h: Hole) -> float:
	var k := DEFLECT_K * h.size
	if h.state == COLLAPSE:
		k *= 1.0 - smoothstep(0.7, 1.0, h.fade)
	return k


## Die Knicke eines geraden Schusses von from in Richtung dir (Einheitsvektor) über reach Meter, in Wegreihenfolge, höchstens
## DEFLECT_HOLES: je Knick {"at": Punkt der größten Annäherung, "dir": Richtung danach, "swallow": der Schuss endet hier}.
## Hindernisse kennt die Rechnung nicht – die findet combat._shot_trace Abschnitt für Abschnitt. Leer: kein Loch nah genug.
## VERSCHLUCKT: Geht die Linie näher als der Schatten (HORIZON) an der Mitte vorbei, endet der Schuss dort, wo er in den
## Schatten eintaucht – die Leuchtspur hört sichtbar am schwarzen Rand auf, statt hinter ihm im Dunkel.
func bend_path(from: Vector3, dir: Vector3, reach: float) -> Array[Dictionary]:
	var bends: Array[Dictionary] = []
	var used: Array[Hole] = []
	var start := from
	var heading := dir
	var left := reach
	while bends.size() < DEFLECT_HOLES and used.size() < _holes.size():
		# das nächste Loch entlang der Linie, dessen Linse sie schneidet: vor dem Schützen und innerhalb der Reichweite
		var best: Hole = null
		var best_t := left
		for h: Hole in _holes:
			if used.has(h):
				continue
			var t := (h.pos - start).dot(heading)
			if t <= 0.05 or t >= best_t:
				continue
			var reach_h := _deflect_lens(h)
			if (start + heading * t).distance_squared_to(h.pos) < reach_h * reach_h:
				best = h
				best_t = t
		if best == null:
			break
		used.append(best)
		var at := start + heading * best_t
		var toward := best.pos - at
		var b := toward.length()
		var horizon := HORIZON * best.size
		if b < horizon:
			var dive := sqrt(maxf(horizon * horizon - b * b, 0.0))
			bends.append({"at": start + heading * maxf(best_t - dive, 0.0), "dir": heading, "swallow": true})
			break
		var lens := _deflect_lens(best)
		var angle := minf(_deflect_strength(best) / b, DEFLECT_MAX) * (1.0 - smoothstep(lens * DEFLECT_EDGE, lens, b))
		if angle < 0.002:
			continue   # Linsenrand, verlöschender Kollaps: kein sichtbarer Knick, also auch kein zusätzlicher Strahl
		# heading x toward als Achse dreht heading ZUR Mitte hin (toward steht senkrecht auf heading, Länge b)
		heading = heading.rotated(heading.cross(toward).normalized(), angle).normalized()
		bends.append({"at": at, "dir": heading, "swallow": false})
		# Der Knick führt nah vorbei geschossene Schüsse MITTEN DURCH den Schatten: Die neue Gerade verfehlt die Mitte nur noch
		# um b·cos(Knick) (b 1 m -> 0,36 m, tief im Schatten von 0,75 m). Ohne diese Prüfung flöge die Leuchtspur durch die
		# schwarze Scheibe und träfe dahinter – gegen "wer den Schatten trifft, dessen Schuss bleibt drin". Dann endet der Schuss
		# dort, wo der geknickte Weg in den Schatten taucht (ein Eintrag mehr als DEFLECT_HOLES, danach ist ohnehin Schluss).
		var miss := b * cos(angle)
		if miss < horizon:
			var dive := maxf(b * sin(angle) - sqrt(horizon * horizon - miss * miss), 0.0)
			if dive < left - best_t:
				bends.append({"at": at + heading * dive, "dir": heading, "swallow": true})
				break
		start = at
		left -= best_t
	return bends


## RAKETEN (combat._update_projectiles) fliegen im Bogen um die Löcher wie eine Masse durch ein Schwerefeld: Die Richtung dreht
## je Bild zur Mitte hin, das Tempo bleibt. Drehrate = Stärke · v · sin θ / (2 r²) – auf gerader Bahn vorbei summiert sich das
## genau zum Knick eines Schusses (DEFLECT_K / b); eine Rakete wird also so stark abgelenkt wie eine Kugel, nur sieht man den
## Bogen. Führt ihr Weg in diesem Bild durch den Schatten, ist sie verschluckt: Rückgabe Vector3.ZERO. Kein Loch in Reichweite:
## dir unverändert (derselbe Wert – der Aufrufer erkennt daran, dass nichts zu drehen ist).
func steer(pos: Vector3, dir: Vector3, speed: float, delta: float) -> Vector3:
	var step := speed * delta
	for h: Hole in _holes:
		var toward := h.pos - pos
		var lens := _deflect_lens(h)
		var r2 := toward.length_squared()
		if r2 >= lens * lens:
			continue
		# Schatten am nächsten Punkt des Wegs DIESES Bilds: Mit 28 m/s springt sie bei 30 Bildern fast einen Meter weit
		var horizon := HORIZON * h.size
		var t := clampf(toward.dot(dir), 0.0, step)
		if (pos + dir * t).distance_squared_to(h.pos) < horizon * horizon:
			return Vector3.ZERO
		var axis := dir.cross(toward)
		var across := axis.length()   # = r · sin θ
		if across < 0.0001:
			continue   # genau auf die Mitte zu oder von ihr weg: keine Querkraft
		var r := sqrt(r2)
		var rate := _deflect_strength(h) * speed * across / (2.0 * r2 * r) * (1.0 - smoothstep(lens * DEFLECT_EDGE, lens, r))
		dir = dir.rotated(axis / across, minf(rate * delta, dir.angle_to(toward))).normalized()
	return dir


## Ein Schuss (combat._shot_trace "swallowed") oder eine Rakete (big) verschwindet im Schatten: violette Funken und ein kleiner
## Lichtblitz – kein Einschlag, keine Explosion. Was hinter dem Horizont geschieht, kommt nicht heraus.
func swallowed_at(at: Vector3, big := false) -> void:
	Fx.sparks(combat, at, RING_COLOR, 12 if big else 4, 2.5)
	var now := Time.get_ticks_msec()
	if not big and now - _swallow_ms < SWALLOW_FLASH_MS:
		return
	_swallow_ms = now
	Fx.flash(combat, at, LIGHT_COLOR, 7.0 if big else 3.0, 6.0 if big else 4.0, 0.25 if big else 0.12)
	if big:
		Fx.shock_lens(combat, at, 6.0, 0.4, 0.05)


# ==============================================================================
#  WANDERN
# ==============================================================================

## Ruhige Drift: Die Richtung schlängelt sich (zwei Sinus), am Rand des Wanderkreises dreht sie zum
## Einschlagpunkt zurück. Setzt erst ein, wenn das Loch aufgeblüht ist.
func _wander(h: Hole, delta: float) -> void:
	var t := h.age + h.wobble
	h.heading += (sin(t * 0.9) + 0.6 * sin(t * 2.3 + 1.7)) * WANDER_TURN * delta
	var flat := Vector3(h.anchor.x - h.pos.x, 0.0, h.anchor.z - h.pos.z)
	var out := flat.length()
	if out > WANDER_RADIUS * 0.6:
		# zurück zur Mitte lenken, umso stärker, je weiter draußen
		var home := atan2(flat.z, flat.x)
		var pull := clampf((out - WANDER_RADIUS * 0.6) / (WANDER_RADIUS * 0.4), 0.0, 1.0)
		h.heading = lerp_angle(h.heading, home, minf(1.0, pull * 2.5 * delta))
	var speed := WANDER_SPEED * smoothstep(0.0, GROW_TIME * 2.0, h.age)
	var before := h.pos
	h.pos += Vector3(cos(h.heading), 0.0, sin(h.heading)) * speed * delta
	if h.hover:
		h.pos.y = lerpf(h.pos.y, h.ground + HOVER, minf(1.0, WANDER_LIFT * delta))
	h.velocity = (h.pos - before) / delta if delta > 0.0 else Vector3.ZERO


## Im Flug je Takt: Boden unter der Kugel nachführen (vom Dach auf die Straße, über Stufen). Er begrenzt das
## Höhenband, in dem sie einsammelt, und wie tief Eingefangenes sinken darf.
func _track_ground(h: Hole) -> void:
	var ground := _ground_y(h.pos + Vector3.UP * 0.3, GROUND_PROBE)
	if not is_nan(ground):
		h.ground = ground


## Im Takt: Boden unter der Mitte nachführen und nach Wänden voraus tasten – dort dreht das Loch ab.
func _probe_way(h: Hole) -> void:
	var space := get_world_3d().direct_space_state
	var ahead := Vector3(cos(h.heading), 0.0, sin(h.heading))
	var query := PhysicsRayQueryParameters3D.create(h.pos, h.pos + ahead * WANDER_WALL, Config.LAYER_BUILDINGS)
	if not space.intersect_ray(query).is_empty():
		h.heading += PI * randf_range(0.6, 1.0) * (1.0 if randf() < 0.5 else -1.0)
	# Abstand zu Wänden halten: sechs waagerechte Fühler. Was näher als WALL_CLEAR ist, schiebt Mitte und Anker weg,
	# je Takt höchstens 25 cm – es gleitet von der Fassade weg, statt zu springen.
	var push := Vector3.ZERO
	for i in 6:
		var a := TAU * float(i) / 6.0
		var feeler := PhysicsRayQueryParameters3D.create(h.pos, h.pos + Vector3(cos(a), 0.0, sin(a)) * WALL_CLEAR,
			Config.LAYER_BUILDINGS)
		var wall := space.intersect_ray(feeler)
		if wall.is_empty():
			continue
		var n: Vector3 = wall["normal"]
		n.y = 0.0
		var gap := WALL_CLEAR - h.pos.distance_to(wall["position"])
		if n.length_squared() > 0.01 and gap > 0.0:
			push += n.normalized() * gap
	if push.length_squared() > 0.0001:
		var step := push.limit_length(0.25)
		h.pos += step
		h.anchor += step
	if h.hover:
		var ground := _ground_y(h.pos + Vector3.UP * 0.5, GROUND_PROBE)
		if not is_nan(ground):
			h.ground = ground


# ==============================================================================
#  EINSAMMELN
# ==============================================================================

## Einsaugradius: im Flug FLIGHT_PULL; nach dem Öffnen wächst er von innen nach außen – das Loch holt sich erst
## das Nahe, dann das Ferne (nie unter den Flug-Sog, sonst ließe es an der Ankunft kurz los).
func _reach(h: Hole) -> float:
	if h.state == FLIGHT:
		return h.pull * FLIGHT_PULL
	return h.pull * minf(1.0, maxf(FLIGHT_PULL, 0.35 + 0.65 * h.age / CAPTURE_FRONT))


## Reichweite des Sogs auf Lebende: im Flug klein, offen der volle Radius.
func _pull(h: Hole) -> float:
	return h.pull * FLIGHT_PULL if h.state == FLIGHT else h.pull


func _in_band(h: Hole, p: Vector3) -> bool:
	var y := p.y - _slope_shift(h, p)   # am Hang: gegen den Boden an p gemessen, nicht gegen den unter dem Loch
	return y >= h.ground - BAND_DOWN and y <= h.ground + BAND_UP


func _gather(h: Hole) -> void:
	_drop_lost(h)
	_update_slope(h)
	var reach := _reach(h)
	var band := _band(h, reach)   # Höhenband für props/gore (am Hang um die Höhenspanne im Umkreis erweitert)
	var props = _props()
	# 1) Liegende Trümmer und Straßenkram, Hohes knickt zum Loch hin. Das Höhenband gilt schon in props: Was
	# take_pieces herausgibt, ist aus der Trümmerliste genommen – hinterher aussortiert hinge es für immer in der Luft.
	if props != null:
		var free := CATCH_MAX - h.catches.size()
		if free > 0:
			for item: Dictionary in props.take_pieces(h.pos, reach, free, band.x, band.y):
				var node: Node3D = item["node"]
				var piece := _catch_node(h, node, "piece", _mesh_center(node), "small")
				piece.lie = bool(item["lie"])
		free = CATCH_MAX - h.catches.size()
		if free > 0:
			for item: Dictionary in props.tear_loose(h.pos, reach, band.x, band.y, free,
					reach * RIP_SHARE):
				var c := _catch_node(h, item["node"], "piece", item["center"], "medium" if item["heavy"] else "small")
				# Lange Stücke (Laterne 4,2 m, Baum 4,3 m) taumeln um ihre Mitte – die bleibt so hoch, dass die Enden
				# nur selten den Boden streifen
				c.floor = maxf(c.floor, float(item.get("height", 0.0)) * 0.45)
		props.pull_over(h.pos, reach * BEND_SHARE, BEND_DAMAGE * (FLIGHT_BEND if h.state == FLIGHT else 1.0))
	# 2) Autos (belegte, fliegende und abstürzende nie – traffic.seize prüft das)
	var traffic = combat._traffic
	if traffic != null:
		var cars := 0
		for c: Catch in h.catches:
			if c.kind == "car" or c.kind == "wreck":
				cars += 1
		if cars < CARS_MAX:
			for car in traffic.cars.duplicate():
				if cars >= CARS_MAX or h.catches.size() >= CATCH_MAX:
					break
				if car.flyer or not is_instance_valid(car.node):
					continue
				var p: Vector3 = car.node.global_position
				if not _in_band(h, p) or Vector2(p.x - h.pos.x, p.z - h.pos.z).length() > reach:
					continue
				if car.asleep:
					traffic.wake_car(car, 8.0)   # ruhend = unsichtbar; das Loch holt ihn trotzdem
				if not traffic.seize(car):
					continue
				if is_instance_valid(h.shooter):
					car.node.set_meta("last_attacker", h.shooter)   # Fahndung: das Wrack geht auf den Schützen
				var height := float(VehicleBuilder.TYPES.get(car.type_name, {}).get("height", 1.2))
				var c := _catch_node(h, car.node, "car", car.node.global_transform * Vector3(0.0, height * 0.5, 0.0), "car")
				c.car = car
				c.floor = height * 0.5 + 0.1
				cars += 1
			# Wracks, die schon herumliegen
			var destruction = combat.destruction
			if destruction != null and destruction.has_method("seize_wreck"):
				for node: Node3D in traffic.wrecks.duplicate():
					if cars >= CARS_MAX or h.catches.size() >= CATCH_MAX:
						break
					if not is_instance_valid(node) or _owned.has(node) or not _in_band(h, node.global_position):
						continue
					var p := node.global_position
					if Vector2(p.x - h.pos.x, p.z - h.pos.z).length() > reach:
						continue
					if not destruction.seize_wreck(node):
						continue
					var c := _catch_node(h, node, "wreck", node.global_transform * Vector3(0.0, 0.6, 0.0), "car")
					c.floor = 0.75
					cars += 1
	# 3) Liegende Waffen und Rauchgranaten-Dosen
	var bodies: Array = []
	var gore = combat.gore
	if gore != null and gore.weapon_drops != null:
		for drop in gore.weapon_drops.drops:
			if drop.fixed or drop.taken:
				continue
			bodies.append(drop.node)
	bodies.append_array(combat._smoke_cans)
	if combat.has_method("armed_bomb_bodies"):
		bodies.append_array(combat.armed_bomb_bodies())   # scharfe Bomben (weapon_drops.BOMBS): piepen im Sog weiter
	# Loser Straßenmüll (props.gd, Kiste/Tonne/Sack) ist seit 2026-09-27 ein Physikkörper wie die Waffen: Er kreist
	# als Körper mit und fliegt beim Zerfall echt davon, statt Trümmer zu werden (tear_loose lässt ihn aus).
	if props != null and props.has_method("loose_bodies"):
		bodies.append_array(props.loose_bodies(h.pos, reach, band.x, band.y))
	for body in bodies:
		if h.catches.size() >= CATCH_MAX:
			break
		if not is_instance_valid(body) or not (body is RigidBody3D) or _owned.has(body):
			continue
		var p: Vector3 = (body as RigidBody3D).global_position
		if not _in_band(h, p) or p.distance_to(h.pos) > reach:
			continue
		_catch_bodies(h, body, [body], "small")
		if props != null and props.has_method("claim_loose"):
			props.claim_loose(body)   # loser Müll: sein Bild folgt ab jetzt dem Körper (Waffen/Dosen ignoriert props)
	# 4) Ragdolls, Teile, liegende Leichen – pull_groups hält dabei ihre Uhr an (kein Einbacken in der Luft)
	if gore != null and gore.has_method("pull_groups"):
		for group: Dictionary in gore.pull_groups(h.pos, reach, WAKE_MAX, band.x, band.y):
			var key = group["key"]
			var owner = _owned.get(key)
			if owner == h:
				for c: Catch in h.catches:
					if c.key == key:
						c.bodies = group["bodies"]   # ein Segment kann inzwischen abgetrennt sein
						break
			elif owner == null and h.catches.size() < CATCH_MAX:
				_catch_bodies(h, key, group["bodies"], "body")
	# 5) Lebende: Sog, im Kern Schaden
	_gather_living(h)


## Eingefangenes, das inzwischen weg ist (Müllwagen, eingebackene Teile, Ragdoll-Budget), gibt seinen Platz frei –
## sonst zählten tote Einträge gegen CATCH_MAX und spät im Leben des Lochs käme nichts Neues mehr dazu.
func _drop_lost(h: Hole) -> void:
	for i in range(h.catches.size() - 1, -1, -1):
		var c: Catch = h.catches[i]
		var alive := c.node != null and is_instance_valid(c.node)
		if c.node == null:
			for body in c.bodies:
				if is_instance_valid(body):
					alive = true
					break
		if not alive:
			_owned.erase(c.key)
			h.catches.remove_at(i)


func _gather_living(h: Hole) -> void:
	h.dragged.clear()
	var damage := float(h.stats.get("damage", 90.0)) * CORE_DPS * TICK
	var reach := _pull(h)
	for walker in combat._targets(true):   # ALLE: Passanten, Gefolge, die eigenen Agenten
		if not is_instance_valid(walker):
			continue
		if walker == h.shooter and h.state == FLIGHT:
			continue   # die Kugel verlässt gerade seine Mündung
		var p: Vector3 = walker.global_position
		if not _in_band(h, p):
			continue
		var flat := Vector3(h.pos.x - p.x, 0.0, h.pos.z - p.z)
		var d := flat.length()
		if d > reach:
			continue
		h.dragged.append(walker)
		if d > KILL_RADIUS or h.state != OPEN:
			continue   # Kernschaden erst am Ziel – im Flug wird nur gezogen
		var inward := flat / d if d > 0.05 else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
		# KERN: Schaden in Häppchen. Die Wucht (CORE_STRENGTH) geht an die Ragdoll, wenn er daran stirbt – sie wird
		# steil zur Mitte hin gerissen und vom Bahnregler eingefangen.
		var chest: Vector3 = p + Vector3.UP * 1.0
		var was_dead: bool = walker.is_dead
		if walker.has_method("set_last_hit"):
			walker.set_last_hit(CORE_STRENGTH, chest, "blast")
		# Schütze inzwischen freigegeben (eingesparter Passant, 2026-11-16: Skriptfehler in combat._damage_walker): dann zählt
		# der Kernschaden niemandem – wie bei der Schlussexplosion (_detonate) und bei Spinnen/Drohnen weiter unten
		# EIN REGELWERK (E-R) (2026-11-23), G4: ctx 1 (CTX_BLAST) – der Kern ist ein Explosionsweg und trägt schon _blast_factor;
		# ohne die Angabe hielte CombatRules.on_damage ihn für Direktfeuer (ctx 0) und legte den Eigenbeschuss-Faktor darauf
		combat._damage_walker(walker, damage * combat._blast_factor(walker), inward, false,
			h.shooter if is_instance_valid(h.shooter) else null, "", 1)
		combat._bleed(walker, chest, inward, damage * 3.0)
		if walker.is_dead and not was_dead:
			combat._death_blood(walker, chest, inward, CORE_STRENGTH)
	_crush_spiders(h, damage)
	_crush_drones(h)


## MILIZ-SPINNE (Nutzer 2026-10-05: „warum wird die Spinne nicht von der Graviton Gun angezogen?“ – es reißt ALLES
## hinein): Sie ist keine Figur, also kein walker.drag. Der Sog aller Löcher wird je Physikschritt aufsummiert wie bei
## den Lebenden und an spiders.gravity_pull übergeben; spiders.gd mischt ihn in die Bewegung (die Füße verlieren dabei
## den Halt). Sie ist schwer: SPIDER_DRAG_SHARE des Sogs auf Menschen. Kernschaden über spiders.crush (_crush_spiders,
## im Einsammel-Takt) – der Panzer hilft gegen Schwerkraft nicht. Fehlt die Schnittstelle (älteres spiders.gd), passiert nichts.
func _spider_manager():
	if combat == null:
		return null
	var manager = combat.get("spiders")
	if manager == null or not manager.has_method("gravity_pull"):
		return null
	return manager


func _pull_spiders() -> void:
	var manager = _spider_manager()
	if manager == null or _holes.is_empty():
		return
	for sp in manager.spiders:
		if sp.asleep or not manager.alive(sp):
			continue
		var p: Vector3 = sp.node.global_position
		var total := Vector3.ZERO
		for h: Hole in _holes:
			if h.state == COLLAPSE:
				continue
			var reach := _pull(h)
			var flat := Vector3(h.pos.x - p.x, 0.0, h.pos.z - p.z)
			var d := flat.length()
			if d > reach or d < 0.05 or not _in_band(h, p):
				continue
			var inward := flat / d
			var swirl := Vector3.UP.cross(inward) * h.spin_sign
			var strength := DRAG_MAX * pow(1.0 - d / reach, DRAG_CURVE) * (0.7 + 0.3 * h.size) * SPIDER_DRAG_SHARE
			total += (inward + swirl * DRAG_SWIRL).normalized() * strength
		if total != Vector3.ZERO:
			manager.gravity_pull(sp, total.limit_length(DRAG_MAX))


## Kernschaden an Spinnen (je TICK, nur offene Löcher): Rumpfmitte waagerecht im Kern plus ihr halber Rumpf.
func _crush_spiders(h: Hole, damage: float) -> void:
	var manager = _spider_manager()
	if manager == null or h.state != OPEN or not manager.has_method("crush"):
		return
	for sp in manager.spiders:
		if sp.asleep or not manager.alive(sp):
			continue
		var p: Vector3 = sp.node.global_position
		if not _in_band(h, p):
			continue
		if Vector2(h.pos.x - p.x, h.pos.z - p.z).length() > KILL_RADIUS + SPIDER_CORE_REACH:
			continue
		manager.crush(sp, damage, p, h.shooter if is_instance_valid(h.shooter) else null)


## POLIZEIDROHNEN (Nutzer 2026-10-05: „Polizeidrohnen werden im Loch zerstört“): Sog wie bei den Lebenden, aber in 3D zur
## Mitte hin – sie fliegen über dem Höhenband der Figuren (Streife 5,8 m), darum reicht ihr Band bis DRONE_BAND_UP. Im Kern
## (DRONE_CORE_REACH um die Mitte) sind sie hin: damage() mit Überschuss -> Absturz, Explosion, Wrack wie beim Abschuss;
## der Abschuss zählt für den Schützen des Lochs. Fehlt die Schnittstelle, passiert nichts.
func _drone_manager():
	if combat == null:
		return null
	var manager = combat.get("drones")
	if manager == null or not manager.has_method("gravity_pull"):
		return null
	return manager


func _drone_in_reach(h: Hole, p: Vector3, reach: float) -> bool:
	if p.y < h.ground - BAND_DOWN or p.y > h.ground + DRONE_BAND_UP:
		return false
	return Vector2(h.pos.x - p.x, h.pos.z - p.z).length() <= reach


func _pull_drones() -> void:
	var manager = _drone_manager()
	if manager == null or _holes.is_empty():
		return
	for d in manager.drones:
		if d.asleep or not manager.alive(d):
			continue
		var p: Vector3 = d.node.global_position
		var total := Vector3.ZERO
		for h: Hole in _holes:
			if h.state == COLLAPSE:
				continue
			var reach := _pull(h)
			if not _drone_in_reach(h, p, reach):
				continue
			var to := h.pos - p
			var flat := Vector3(to.x, 0.0, to.z)
			var d_flat := flat.length()
			if d_flat < 0.05 and absf(to.y) < 0.05:
				continue
			var swirl := Vector3.UP.cross(flat / d_flat) * h.spin_sign if d_flat > 0.05 else Vector3.ZERO
			var strength := DRAG_MAX * pow(1.0 - minf(d_flat / reach, 1.0), DRAG_CURVE) * (0.7 + 0.3 * h.size)
			total += (to.normalized() + swirl * DRAG_SWIRL).normalized() * strength
		if total != Vector3.ZERO:
			manager.gravity_pull(d, total.limit_length(DRAG_MAX))


func _crush_drones(h: Hole) -> void:
	var manager = _drone_manager()
	if manager == null or h.state != OPEN:
		return
	var shooter = h.shooter if is_instance_valid(h.shooter) else null
	for d in manager.drones.duplicate():
		if d.asleep or not manager.alive(d):
			continue
		var p: Vector3 = d.node.global_position
		if p.distance_to(h.pos) > KILL_RADIUS + DRONE_CORE_REACH:
			continue
		manager.damage(d, DRONE_CRUSH_DAMAGE, p, (h.pos - p).normalized() if p != h.pos else Vector3.DOWN, shooter)


func _props():
	var destruction = combat.destruction
	if destruction == null or destruction.props == null or not destruction.props.has_method("tear_loose"):
		return null
	return destruction.props


## Mitte eines Knotens aus der Hülle seiner Meshes (Trümmer, Feld-Kopien), sonst sein Ursprung.
static func _mesh_center(node: Node3D) -> Vector3:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node.global_transform * (node as MeshInstance3D).mesh.get_aabb().get_center()
	return node.global_position


func _catch_node(h: Hole, node: Node3D, kind: String, center: Vector3, weight: String) -> Catch:
	var c := Catch.new()
	c.kind = kind
	c.key = node
	c.node = node
	c.pivot = node.global_transform.affine_inverse() * center
	_orbit(h, c, weight)
	h.catches.append(c)
	_owned[node] = h
	return c


func _catch_bodies(h: Hole, key, bodies: Array, weight: String) -> Catch:
	var c := Catch.new()
	c.kind = "body"
	c.key = key
	c.bodies = bodies
	_orbit(h, c, weight)
	h.catches.append(c)
	_owned[key] = h
	return c


## Bahn nach Gewicht: Kleinkram kreist eng und schnell, Autos weit und träge – beides mit leicht gekippter
## Ebene, alle im selben Drehsinn wie die Scheibe.
func _orbit(h: Hole, c: Catch, weight: String) -> void:
	var tilt := 0.4
	var turn := 5.0
	match weight:
		"small":
			c.radius = randf_range(1.5, 3.1)
			c.omega = randf_range(2.3, 3.2)
			c.gain = 4.0
			turn = randf_range(3.0, 8.0)
			c.floor = 0.3
		"medium":
			c.radius = randf_range(2.3, 3.6)
			c.omega = randf_range(1.6, 2.2)
			c.gain = 2.8
			turn = randf_range(1.2, 3.5)
			tilt = 0.3
			c.floor = 0.6
		"body":
			c.radius = randf_range(2.0, 3.3)
			c.omega = randf_range(1.8, 2.5)
			c.gain = 3.6
			turn = randf_range(2.0, 4.0)
			tilt = 0.35
		"car":
			c.radius = randf_range(4.0, 5.6)
			c.omega = randf_range(1.1, 1.45)
			c.gain = 1.4
			turn = randf_range(0.5, 1.4)
			tilt = 0.14
	var lean := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
	lean = lean.normalized() if lean.length_squared() > 0.01 else Vector3.RIGHT
	c.axis = Vector3.UP.rotated(lean, randf_range(-tilt, tilt)) * h.spin_sign
	var spin_axis := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	c.spin = (spin_axis.normalized() if spin_axis.length_squared() > 0.01 else Vector3.UP) * turn


# ==============================================================================
#  BAHNEN
# ==============================================================================

## Wunschgeschwindigkeit an p: tangential auf der Bahn, radial zum Bahnradius hin, senkrecht in die Bahnebene.
## Von weit draußen ergibt das eine Spirale nach innen: Der radiale Anteil ist gedeckelt, der tangentiale wächst
## mit dem Abstand (bis zum 1,3-fachen Bahnradius).
func _orbit_velocity(h: Hole, c: Catch, p: Vector3) -> Vector3:
	var normal := c.axis.normalized()
	var rel := p - h.pos
	var along := rel.dot(normal)
	var flat := rel - normal * along
	var r := flat.length()
	var n := flat / r if r > 0.01 else normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD).normalized()
	var tangent := c.axis.cross(n)
	var radius := c.radius * h.squeeze * (0.55 + 0.45 * h.size)   # um die kleine Kugel im Flug enger
	var speed := c.omega * clampf(r, 0.6, radius * 1.3)
	var radial := clampf((radius - r) * RADIAL_GAIN, -RADIAL_MAX, RADIAL_MAX)
	var vertical := clampf(-along * PLANE_GAIN, -6.0, 6.0)
	# + Bewegung der Mitte: Im Flug (12 m/s) und beim Wandern fliegt alles MIT, statt hinterherzuhängen
	return tangent * speed + n * radial + normal * vertical + h.velocity


## Kinematisch: Straßenkram, Autos, Wracks. Die Mitte folgt dem Bahnregler, das Objekt dreht sich um seine Mitte.
## Die Drehung wird VON LINKS angesetzt: So bleibt eine Skalierung im Basis-Teil erhalten (Feld-Kopien sind skaliert).
func _move_node(h: Hole, c: Catch, delta: float) -> void:
	if not is_instance_valid(c.node):
		return
	var xform := c.node.global_transform
	var mid := xform * c.pivot
	var want := _orbit_velocity(h, c, mid)
	c.velocity += (want - c.velocity) * minf(1.0, c.gain * delta)
	mid += c.velocity * delta
	var floor_y := h.ground + c.floor + _slope_shift(h, mid)   # am Hang: über dem Boden an der Stelle
	if mid.y < floor_y:
		mid.y = floor_y
		c.velocity.y = maxf(c.velocity.y, 0.0)
	var basis := xform.basis
	var turn := c.spin.length() * delta
	if turn > 0.0:
		basis = Basis(c.spin / c.spin.length(), turn) * basis
	c.node.global_transform = Transform3D(basis, mid - basis * c.pivot)


## Physikkörper: nur die Geschwindigkeit setzen, die Schwerkraft ausgleichen. Die Gelenke einer Ragdoll halten die
## Segmente zusammen; jedes wird für sich auf die gemeinsame Bahn gezogen.
func _steer_bodies(h: Hole, c: Catch, delta: float) -> void:
	for body in c.bodies:
		if not is_instance_valid(body):
			continue
		var rb := body as RigidBody3D
		if rb == null or rb.freeze:
			continue
		var want := _orbit_velocity(h, c, rb.global_position)
		var v := rb.linear_velocity
		v += (want - v) * minf(1.0, c.gain * delta)
		v += Vector3.UP * _gravity * rb.gravity_scale * delta
		rb.linear_velocity = v
		rb.angular_velocity = rb.angular_velocity.lerp(c.spin, minf(1.0, 2.0 * delta))
		rb.sleeping = false


## Auswurf beim Zerfall: nach außen und nach oben. Physikkörper etwas schwächer – die Druckwelle der Explosion
## (gore.blast, _blast_cans) stößt sie gleich darauf noch einmal steil nach oben.
func _release_all(h: Hole) -> void:
	var props = _props()
	var released: Array = []   # Physikkörper, die gleich darauf die Zerfallsexplosion überleben sollen (spare_loose)
	for c: Catch in h.catches:
		_owned.erase(c.key)
		var mid := h.pos
		if c.node != null and is_instance_valid(c.node):
			mid = c.node.global_transform * c.pivot
		elif not c.bodies.is_empty() and is_instance_valid(c.bodies[0]):
			mid = (c.bodies[0] as Node3D).global_position
		var out := Vector3(mid.x - h.pos.x, 0.0, mid.z - h.pos.z)
		out = out.normalized() if out.length_squared() > 0.01 else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
		match c.kind:
			"piece":
				if not is_instance_valid(c.node):
					continue
				var v := out * randf_range(9.0, 16.0) + Vector3.UP * randf_range(4.0, 9.0) + c.velocity * 0.3
				if props != null:
					# h.ground ist nur die Schätzung: props tastet beim Aufsetzen nach dem echten Boden (Dachkante)
					props.throw_piece(c.node, v, c.spin * 1.5, h.ground + _slope_shift(h, mid), c.lie)
				else:
					c.node.queue_free()
			"car", "wreck":
				if not is_instance_valid(c.node):
					continue
				# Steckt die Mitte in einem Haus (die weite Bahn lief durch die Fassade), erst auf die Seite des Lochs
				# zurück und von der Wand weg werfen – sonst flöge der Wagen tiefer hinein und würde drinnen zum Wrack.
				var wall := get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(h.pos, mid, Config.LAYER_BUILDINGS))
				if not wall.is_empty():
					var normal: Vector3 = wall["normal"]
					c.node.global_position += (wall["position"] as Vector3) + normal * 1.6 - mid
					var away := Vector3(normal.x, 0.0, normal.z)
					if away.length_squared() > 0.01:
						out = away.normalized()
				_flung.append({"node": c.node, "kind": c.kind, "pivot": c.pivot, "spin": c.spin * 1.5, "time": 0.0,
					"velocity": out * randf_range(6.0, 10.0) + Vector3.UP * randf_range(5.0, 8.0)})
			"body":
				for body in c.bodies:
					if not is_instance_valid(body):
						continue
					var rb := body as RigidBody3D
					rb.linear_velocity = out * randf_range(4.0, 7.0) + Vector3.UP * randf_range(2.0, 4.0)
					rb.sleeping = false
					released.append(rb)
	# Loser Müll kreiste zuletzt eng um den Kern – die Explosion in _detonate zerlegte ihn sonst restlos zu Splittern.
	# So fliegt er ganz davon (Waffen und Dosen kennt props nicht und lässt sie aus).
	if props != null and props.has_method("spare_loose"):
		props.spare_loose(released)
	h.catches.clear()


## Geschleuderte Autos und Wracks: Wurfparabel mit Strahlprüfung gegen Boden und Häuser. An einer Wand prallen
## sie ab, am Boden schlagen sie auf – ein Auto als brennendes Wrack mit Explosion, ein Wrack liegt wieder.
func _update_flung(delta: float) -> void:
	for f: Dictionary in _flung.duplicate():
		# ERST prüfen, dann typisiert zuweisen: Ein freigegebener Knoten in einer typisierten Variable ist ein
		# Laufzeitfehler – und der Eintrag würde nie entfernt (Müllwagen holt ein fliegendes Wrack ab)
		var raw = f["node"]
		if not is_instance_valid(raw):
			_flung.erase(f)
			continue
		var node: Node3D = raw
		f["time"] = float(f["time"]) + delta
		var v: Vector3 = f["velocity"]
		v.y -= FLING_GRAVITY * delta
		var xform := node.global_transform
		var pivot: Vector3 = f["pivot"]
		var mid := xform * pivot
		var next := mid + v * delta
		var query := PhysicsRayQueryParameters3D.create(mid, next, Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and float((hit["normal"] as Vector3).y) < 0.55 and float(f["time"]) < FLING_TIMEOUT:
			v = v.bounce(hit["normal"]) * 0.35   # Wand: abprallen und weiterfallen
			f["velocity"] = v
			continue
		if not hit.is_empty() or float(f["time"]) >= FLING_TIMEOUT:
			_land(f, hit)
			continue
		f["velocity"] = v
		var spin: Vector3 = f["spin"]
		var basis := xform.basis
		if spin.length_squared() > 0.0001:
			basis = Basis(spin.normalized(), spin.length() * delta) * basis
		node.global_transform = Transform3D(basis, next - basis * pivot)


func _land(f: Dictionary, hit: Dictionary) -> void:
	_flung.erase(f)
	var node: Node3D = f["node"]
	var at := node.global_position
	if not hit.is_empty():
		at = hit["position"]
	else:
		var ground := _ground_y(at + Vector3.UP * 2.0, 60.0)
		if not is_nan(ground):
			at.y = ground
	# Aufrecht aufsetzen, die Fahrtrichtung bleibt. Die Explosion (Auto) bzw. der Aufschlag (Wrack) überdeckt
	# den Sprung aus der Taumelbewegung.
	var scale := node.global_transform.basis.get_scale()
	var forward := -node.global_transform.basis.z
	var yaw := atan2(-forward.x, -forward.z) if Vector2(forward.x, forward.z).length_squared() > 0.0001 else randf() * TAU
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(scale), at)
	node.set_meta("wreck_floor", at.y)   # auf einem Dach bleibt es dort (destruction._wreck_ground)
	Fx.wall_impact(combat, at, Vector3.UP, 0.9)
	if f["kind"] == "car":
		if combat._traffic != null:
			combat._traffic.wreck_seized(node)
		else:
			node.queue_free()
	elif combat.destruction != null and combat.destruction.has_method("settle_wreck"):
		combat.destruction.settle_wreck(node)


# ==============================================================================
#  BILD
# ==============================================================================

func _build_visuals(h: Hole) -> void:
	if _disk_material == null:
		_disk_material = ShaderMaterial.new()
		_disk_material.shader = DISK_SHADER
		_disk_material.set_shader_parameter("inner", DISK_INNER)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	h.disk = MeshInstance3D.new()
	h.disk.name = "AccretionDisk"
	h.disk.mesh = plane
	h.disk.material_override = _disk_material
	h.disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.disk.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	h.disk.top_level = true
	add_child(h.disk)
	h.disk.set_instance_shader_parameter("turn", h.spin_sign)
	h.disk.set_instance_shader_parameter("power", 0.0)

	h.light = OmniLight3D.new()
	h.light.top_level = true
	h.light.light_color = LIGHT_COLOR
	h.light.light_energy = 0.0
	h.light.omni_range = LIGHT_RANGE
	h.light.shadow_enabled = false
	h.light.light_volumetric_fog_energy = 1.0
	add_child(h.light)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _streak_mesh
	multimesh.instance_count = STREAKS
	h.streaks = MultiMeshInstance3D.new()
	h.streaks.multimesh = multimesh
	h.streaks.material_override = combat._materials.emissive(STREAK_COLOR, STREAK_ENERGY)
	h.streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	h.streaks.custom_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 20, 20))
	h.streaks.top_level = true
	add_child(h.streaks)
	for i in STREAKS:
		var s := {}
		_new_streak(s)
		s["t"] = randf() * float(s["life"])   # nicht alle gleichzeitig
		h.streak_state.append(s)

	if _post_material() == null:
		# Ohne Post-Process keine Lichtbeugung – dann wenigstens der schwarze Kern
		var sphere := SphereMesh.new()
		sphere.radius = HORIZON
		sphere.height = HORIZON * 2.0
		var dark := StandardMaterial3D.new()
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color = Color.BLACK
		h.core = MeshInstance3D.new()
		h.core.mesh = sphere
		h.core.material_override = dark
		h.core.top_level = true
		add_child(h.core)
	_update_visuals(h, 0.0)


func _free_visuals(h: Hole) -> void:
	for node: Node in [h.disk, h.light, h.streaks, h.core]:
		if node != null and is_instance_valid(node):
			node.queue_free()


func _update_visuals(h: Hole, delta: float) -> void:
	var s := h.size
	var power := s if h.state == FLIGHT else s * (1.0 + h.flare * 0.8)
	# Scheibe: kippt von der Kamera weg, damit sie fast von der Kante gesehen wird (dann erscheint ihre Rückseite
	# durch die Beugung als Bogen über dem Schatten)
	var cam: Camera3D = combat._camera
	var away := Vector3.FORWARD
	if cam != null and is_instance_valid(cam):
		var to_cam := cam.global_position - h.pos
		to_cam.y = 0.0
		if to_cam.length_squared() > 0.01:
			away = -to_cam.normalized()
	var side := Vector3.UP.cross(away).normalized()
	var normal := Vector3.UP.rotated(side, DISK_TILT)
	h.disk.global_transform = Transform3D(Basis(side, normal, side.cross(normal)).scaled(Vector3.ONE * DISK_OUTER * s), h.pos)
	h.disk.set_instance_shader_parameter("power", power)
	h.light.global_position = h.pos
	h.light.light_energy = LIGHT_ENERGY * power * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.009))
	h.light.omni_range = LIGHT_RANGE * maxf(s, 0.4)
	if h.core != null:
		h.core.global_position = h.pos
		h.core.scale = Vector3.ONE * maxf(s, 0.05)
	_update_streaks(h, delta)


func _new_streak(s: Dictionary) -> void:
	s["t"] = 0.0
	s["life"] = randf_range(0.7, 1.3)
	s["r"] = randf_range(4.0, 7.5)
	s["theta"] = randf() * TAU
	s["y"] = randf_range(-1.6, 2.6)
	s["turn"] = randf_range(1.8, 3.4)


## Einfallende Lichtschlieren: Spiralen von außen in den Schatten, schneller werdend, an beiden Enden dünn.
func _update_streaks(h: Hole, delta: float) -> void:
	var multimesh := h.streaks.multimesh
	var s := h.size
	h.streaks.global_transform = Transform3D(Basis.IDENTITY, h.pos)
	for i in STREAKS:
		var st: Dictionary = h.streak_state[i]
		st["t"] = float(st["t"]) + delta
		if float(st["t"]) >= float(st["life"]):
			_new_streak(st)
		var k := float(st["t"]) / float(st["life"])
		var p := _streak_point(st, k, s)
		var q := _streak_point(st, minf(k + 0.04, 1.0), s)
		var along := q - p
		var length := along.length()
		if length < 0.0001:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), p))
			continue
		var dir := along / length
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var thin := sin(k * PI)
		var basis := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(0.035 * thin + 0.0001, 0.035 * thin + 0.0001,
			(0.15 + length * 5.0) * thin + 0.0001))
		multimesh.set_instance_transform(i, Transform3D(basis, p))


func _streak_point(st: Dictionary, k: float, s: float) -> Vector3:
	var r := float(st["r"]) * s * pow(1.0 - k, 1.6) + HORIZON * s * 0.9
	var theta := float(st["theta"]) + float(st["turn"]) * k * k
	var y := float(st["y"]) * s * (1.0 - k)
	return Vector3(cos(theta) * r, y, sin(theta) * r)


## Brocken aus dem Boden reißen: Auch auf einer leeren Straße kreist dann etwas um das Loch. Sie landen später als
## Trümmer (props.throw_piece) und werden vom Müllwagen abgeholt.
func _spawn_chunks(h: Hole) -> void:
	var mats: Array = [
		combat._materials.make(Color(0.12, 0.12, 0.13), 0.9),
		combat._materials.make(Color(0.32, 0.31, 0.3), 0.9),
		combat._materials.make(Color(0.68, 0.66, 0.58), 0.8),
		combat._materials.make(Color(0.55, 0.12, 0.1), 0.6)]
	for i in CHUNKS:
		var angle := randf() * TAU
		var d := randf_range(1.5, 5.0)
		var at := Vector3(h.pos.x + cos(angle) * d, h.ground + 0.1, h.pos.z + sin(angle) * d)
		at.y += _slope_shift(h, at)
		var chunk := MeshInstance3D.new()
		chunk.mesh = _chunk_mesh
		chunk.material_override = mats[i % mats.size()]
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var size := randf_range(0.12, 0.34)
		var flat := i % mats.size() == 2   # Papier: flach
		chunk.scale = Vector3(size * randf_range(0.8, 1.6), size * (0.08 if flat else randf_range(0.4, 0.9)), size)
		add_child(chunk)
		chunk.global_position = at
		chunk.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
		var c := _catch_node(h, chunk, "piece", at, "small")
		c.velocity = Vector3.UP * randf_range(3.0, 6.0)
		c.lie = false   # Brocken und Papier liegen flach auf, nicht hochkant
	Fx.wall_impact(combat, Vector3(h.pos.x, h.ground, h.pos.z), Vector3.UP, 1.2)


# ==============================================================================
#  LICHTBEUGUNG (Post-Process)
# ==============================================================================

func _post_material() -> ShaderMaterial:
	if _post_checked:
		return _post
	var cam: Camera3D = combat._camera
	if cam == null or not is_instance_valid(cam):
		return null
	_post_checked = true
	var quad := cam.get_node_or_null("OutlinePostProcess") as MeshInstance3D
	if quad != null and quad.material_override is ShaderMaterial:
		_post = quad.material_override
	return _post


## Je Bild: Bildschirmlage, Größe und Tiefe der nächsten SICHTBAREN Löcher (höchstens LENS_SLOTS) an den Umriss-Shader.
func _update_lens() -> void:
	var mat := _post_material()
	if mat == null:
		return
	if _holes.is_empty():
		_clear_lens()
		return
	var cam: Camera3D = combat._camera
	var view := cam.get_viewport().get_visible_rect().size
	if view.x < 1.0 or view.y < 1.0:
		return
	var eye := cam.global_position
	var order := _holes.duplicate()
	order.sort_custom(func(a: Hole, b: Hole) -> bool: return a.pos.distance_squared_to(eye) < b.pos.distance_squared_to(eye))
	var right := cam.global_transform.basis.x
	var to_view := cam.global_transform.affine_inverse()
	var pos := PackedVector4Array()
	var size := PackedVector4Array()
	var glow := PackedVector4Array()
	for h: Hole in order:
		if pos.size() >= LENS_SLOTS:
			break
		if cam.is_position_behind(h.pos):
			continue
		# SCHON IM FLUG krümmt sich das Licht (Wunsch 2026-09-25): Die Beugung schrumpft mit der Kugel nicht
		# mit, der Schatten schon. Bei FLIGHT_SIZE ist die Linse 3,5 m groß, der Einsteinring 0,85 m, der Kern
		# 0,21 m – ein kleiner schwarzer Punkt, um den sich Straße und Fassaden deutlich biegen.
		var s := h.size
		var lens := LENS_RADIUS * (0.3 + 0.7 * s)
		var einstein := EINSTEIN * (0.35 + 0.65 * s)
		var horizon := HORIZON * s
		var center := cam.unproject_position(h.pos)
		var edge := cam.unproject_position(h.pos + right * lens)
		var radius_px := (edge - center).length()
		if center.x + radius_px < 0.0 or center.x - radius_px > view.x or center.y + radius_px < 0.0 \
				or center.y - radius_px > view.y:
			continue   # ganz außerhalb des Bildes: Platz für eine sichtbare Linse
		var depth := -(to_view * h.pos).z
		var fade := 1.0 - smoothstep(0.7, 1.0, h.fade) if h.state == COLLAPSE else 1.0
		pos.append(Vector4(center.x / view.x, center.y / view.y, depth, fade))
		size.append(Vector4((edge - center).length() / view.x, horizon / lens, einstein / lens, SWIRL * h.spin_sign))
		var ring := RING_COLOR * RING_ENERGY
		glow.append(Vector4(ring.r, ring.g, ring.b, h.flare))
	while pos.size() < LENS_SLOTS:
		pos.append(Vector4.ZERO)
		size.append(Vector4.ZERO)
		glow.append(Vector4.ZERO)
	var count := 0
	for v: Vector4 in size:
		if v.x > 0.0:
			count += 1
	_lens_on = true
	mat.set_shader_parameter("bh_count", count)
	mat.set_shader_parameter("bh_pos", pos)
	mat.set_shader_parameter("bh_size", size)
	mat.set_shader_parameter("bh_glow", glow)


func _clear_lens() -> void:
	if _post != null and _lens_on:
		_post.set_shader_parameter("bh_count", 0)
	_lens_on = false


# ==============================================================================
#  GELÄNDE
# ==============================================================================

## Steht das Loch über dem Gelände (sein Boden liegt auf Terrain.ground_at, kein Dach, keine Etage)? Dann merkt es
## sich die Fahrbahnhöhe darunter (slope_base). Im Takt (_gather) und beim Öffnen – das Loch wandert.
func _update_slope(h: Hole) -> void:
	h.slope_base = NAN
	if Terrain.active and absf(h.ground - Terrain.ground_at(h.pos.x, h.pos.z)) < 1.0:
		h.slope_base = Terrain.height_at(h.pos.x, h.pos.z)


## Um so viel liegt der Boden an p höher als unter dem Loch (0 ohne Gelände oder über einem Dach). Höhenband und
## Bahnboden werden darum verschoben: 18 m Sog reichen am Hang über mehrere Meter Höhenunterschied.
func _slope_shift(h: Hole, p: Vector3) -> float:
	if is_nan(h.slope_base):
		return 0.0
	return Terrain.height_at(p.x, p.z) - h.slope_base


## Höhenband (unten, oben) für die Abfragen in props und gore, die nur feste Grenzen kennen: am Hang um die Spanne
## des Geländes im Umkreis reach erweitert (Terrain.range_under), sonst genau h.ground - BAND_DOWN .. + BAND_UP.
func _band(h: Hole, reach: float) -> Vector2:
	var band := Vector2(h.ground - BAND_DOWN, h.ground + BAND_UP)
	if is_nan(h.slope_base):
		return band
	var span := Terrain.range_under(h.pos, reach, reach)
	return Vector2(band.x + minf(span.x - h.slope_base, 0.0), band.y + maxf(span.y - h.slope_base, 0.0))



# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): SCHWARZE LÖCHER ÜBER NETZ
# ==============================================================================
## Host (net_bus = EventHost): HOLE_FIRE in fire (Spiel-ID net_id nur im Mehrspieler), HOLE_END in _detonate (erste Zeile); je Takt
## net_rows (O_HOLE: Mitte, Zustand, Größe, Kollaps, Aufleuchten, Enge) und net_bodies (mitgerissene und geschleuderte Wagen/Wracks ->
## O_BODY, FORMAT bildet Knoten -> Car-ID).
## Mitspieler (net_puppet, _process/_physics_process DISABLED): Die Puppen-Löcher stehen in _holes – Linse, bend_path, steer und
## has_holes gelten so auch beim Mitspieler. puppet_pose setzt Lage und Zustand (Wechsel mit dem Bild des Öffnens/Kollabierens),
## puppet_step (vom ReplicationClient je Bild) führt NUR Bild und lokale Fänge: Trümmer ohne ID (props.take_pieces), lokale
## Ragdolls/Leichen (gore.pull_groups), die Brocken beim Öffnen. Kein Sog an Lebenden/Spinnen/Drohnen, kein Wagen-/Wrack-/Loser-
## Körper-Fang (die kommen als Lagen), kein pull_over/tear_loose, kein Schaden, kein Alarm; die Explosion kommt als EXPLODE.
## Geknickte Schüsse: net_bend rekonstruiert aus Mündung und Ende die ursprüngliche Richtung und knickt über bend_path.

const NetIds = preload("res://scripts/net/net_ids.gd")   # Multiplayer Stufe 3b: Spiel-IDs der Löcher (nur mit net_bus)
const NET_O_HOLE := 5            # = NetSnapshot.O_HOLE (FORMAT, Vertrag 3.3)
const NET_SHADOW_SLACK := 0.4    # Mitspieler: so weit außerhalb des Schattens gilt ein Schussende ohne Einschlag als verschluckt
const NET_LIFE_SLACK := 20.0     # Mitspieler: so lange über Flug + Lebenszeit hinaus ohne HOLE_END -> still weg
const NET_BEND_NEAR := 3.0       # net_bend: Löcher, deren Linse × so viel der Strecke Mündung -> Ende nahe kommt
const NET_BEND_FIRST := 0.002    # ... erste Probe so nah (rad) neben der Richtung zur Mitte (der Schatten ist dort schmal) ...
const NET_BEND_GROW := 1.2       # ... jede weitere um diesen Faktor weiter weg ...
const NET_BEND_SPAN := 1.4       # ... bis so weit (rad), je Ast (Loch links / rechts der ursprünglichen Richtung)

var net_bus = null
var net_puppet := false


## Host: Spiel-ID vergeben, HOLE_FIRE melden (auch aus dem Startpaket mit der aktuellen Mitte als Mündung).
func _net_fire(h: Hole, muzzle: Vector3) -> void:
	NetIds.assign(h)
	var shooter = h.shooter if is_instance_valid(h.shooter) else null
	var weapon := "graviton_gun"
	if combat != null and combat.has_method("_net_weapon"):
		var w := String(combat.call("_net_weapon", shooter, h.stats))
		if w != "":
			weapon = w
	net_bus.call("hole_fire", h.net_id, shooter, weapon, muzzle, h.target, h.spin_sign, h.pull, h.life)


## Host, je Takt (FORMAT): je Loch [O_HOLE, net_id, Lage, Nutzlast u8 state, size, fade, flare, squeeze].
func net_rows(out: Array) -> void:
	for h: Hole in _holes:
		if h.net_id == 0:
			continue
		var p := PackedByteArray()
		p.resize(5)
		p[0] = h.state
		p[1] = clampi(roundi(h.size * 255.0), 0, 255)
		p[2] = clampi(roundi(h.fade * 255.0), 0, 255)
		p[3] = clampi(roundi(h.flare * 255.0), 0, 255)
		p[4] = clampi(roundi(h.squeeze * 255.0), 0, 255)
		out.append([NET_O_HOLE, h.net_id, Transform3D(Basis.IDENTITY, h.pos), p])


## Host, je Takt (FORMAT): Knoten der mitgerissenen Wagen und Wracks und der geschleuderten (überleben ihr Loch) – O_BODY.
func net_bodies() -> Array:
	var out: Array = []
	for h: Hole in _holes:
		for c: Catch in h.catches:
			if (c.kind == "car" or c.kind == "wreck") and c.node != null and is_instance_valid(c.node):
				out.append(c.node)
	for f: Dictionary in _flung:
		var node = f["node"]
		if node != null and is_instance_valid(node):
			out.append(node)
	return out


## Loch zur Netz-ID (Host und Mitspieler) – Holes stehen nicht im NetIds-Register des Mitspielers.
func net_find(id: int) -> Object:
	if id == 0:
		return null
	for h: Hole in _holes:
		if h.net_id == id:
			return h
	return null


## Host, Startpaket (FORMAT ruft es einmal bei GO): HOLE_FIRE aller laufenden Löcher.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for h: Hole in _holes:
		_net_fire(h, h.pos)


## MITSPIELER: Graviton-Schuss (HOLE_FIRE) – die Kugel wie in fire, ohne Logik. d: id, shooter, weapon, muzzle, target, spin, pull, life.
func net_fire(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0 or combat == null or net_find(id) != null:
		return
	var stats: Dictionary = WeaponStats.of(String(d.get("weapon", "graviton_gun")))
	var muzzle: Vector3 = d.get("muzzle", Vector3.ZERO)
	var target: Vector3 = d.get("target", muzzle)
	var h := Hole.new()
	h.net_id = id
	var shooter = d.get("shooter")
	h.shooter = shooter if typeof(shooter) == TYPE_OBJECT and is_instance_valid(shooter) else null
	h.stats = stats
	h.life = float(d.get("life", stats.get("life", LIFE)))
	h.pull = float(d.get("pull", stats.get("pull", PULL_RADIUS)))
	h.speed = float(stats.get("speed", FLIGHT_SPEED))
	h.spin_sign = 1.0 if float(d.get("spin", 1.0)) >= 0.0 else -1.0
	h.target = target
	h.pos = muzzle
	h.net_prev = muzzle
	h.dir = (target - muzzle).normalized() if target.distance_to(muzzle) > 0.01 else Vector3.FORWARD
	h.reach = muzzle.distance_to(target)
	h.velocity = h.dir * h.speed
	var ground := _ground_y(muzzle + Vector3.UP * 0.2, GROUND_PROBE)
	h.ground = ground if not is_nan(ground) else muzzle.y - 1.3
	_build_visuals(h)
	_holes.append(h)
	if not bool(d.get("quiet", false)):
		var color: Color = stats.get("color", LIGHT_COLOR)
		Fx.flash(combat, muzzle, color, 6.0, 6.0, 0.3)
		Fx.sparks(combat, muzzle, color.lightened(0.3), 10, 4.0)


## MITSPIELER: Loch zerfällt (HOLE_END) – lokale Fänge fliegen weg, Blitz und Ring wie _detonate (Explosion = EXPLODE).
func net_end(id) -> void:
	var h = net_find(int(id))
	if h == null:
		return
	_net_drop(h, false)


func _net_drop(h: Hole, quiet: bool) -> void:
	_release_all(h)
	if not quiet:
		Fx.flash(combat, h.pos, LIGHT_COLOR, 18.0, 14.0, 0.5)
		Fx.ring(combat, Vector3(h.pos.x, h.ground, h.pos.z), 0.5, h.pull * 0.7, RING_COLOR, 0.6, 0.1)
	_free_visuals(h)
	_holes.erase(h)


## MITSPIELER, je Bild (FORMAT aus O_HOLE, geglättet): Lage und Zustand. Ein Zustandswechsel zeigt das Bild des Öffnens bzw.
## Kollabierens (_net_state); Größe, Kollaps, Aufleuchten und Enge treiben _update_visuals, die Linse und die lokalen Bahnen.
func puppet_pose(h, pos: Vector3, _rot: Quaternion, payload: PackedByteArray) -> void:
	if not (h is Hole):
		return
	var hole: Hole = h
	hole.pos = pos
	hole.net_posed = true
	if payload.size() < 5:
		return
	var state := int(payload[0])
	if state != hole.state and state >= FLIGHT and state <= COLLAPSE:
		_net_state(hole, state)
	hole.size = float(payload[1]) / 255.0
	hole.fade = float(payload[2]) / 255.0
	hole.flare = float(payload[3]) / 255.0
	hole.squeeze = float(payload[4]) / 255.0


## Zustandswechsel der Puppe: Öffnen = das Bild von _arrive (Ring, Krümmung, Blitz, Ton, Brocken) ohne Alarm; Kollaps = Ton.
func _net_state(h: Hole, state: int) -> void:
	if state >= OPEN and h.state == FLIGHT:
		h.state = OPEN
		h.age = 0.0
		h.tick = 0.0
		var ground := _ground_y(h.pos + Vector3.UP * 0.2, GROUND_PROBE)
		h.ground = ground if not is_nan(ground) else h.pos.y - HOVER
		h.hover = not is_nan(ground) and h.pos.y - h.ground < HOVER + 1.0
		_update_slope(h)
		var color: Color = h.stats.get("color", LIGHT_COLOR)
		var foot := Vector3(h.pos.x, h.ground, h.pos.z)
		Fx.ring(combat, foot, h.pull * 0.6, 0.6, color, 0.7, 0.1)
		Fx.shock_lens(combat, h.pos, 18.0, 0.8, 0.08, 0.18)
		Fx.flash(combat, h.pos, color, 14.0, 12.0, 0.6)
		if combat._sfx != null:
			combat._sfx.play_file_at(WeaponStats.sound_path("time_machine"), h.pos, 0.03, 3.0, 0.5)
		if h.hover:
			_spawn_chunks(h)
	if state == COLLAPSE and h.state != COLLAPSE:
		h.collapse_from = h.size
		h.state = COLLAPSE
		if combat._sfx != null:
			combat._sfx.play_file_at(WeaponStats.sound_path("weapon_power_up"), h.pos, 0.03, 0.0, 0.6)


## MITSPIELER, je Bild (ReplicationClient): Bild, Linse und die lokalen Fänge der Puppen-Löcher.
func puppet_step(delta: float) -> void:
	if _holes.is_empty():
		if _lens_on:
			_clear_lens()
		return
	for h: Hole in _holes.duplicate():
		h.net_t += delta
		if h.net_t > h.life + NET_LIFE_SLACK + h.reach / maxf(h.speed, 1.0):
			_net_drop(h, true)
			continue
		if not h.net_posed and h.state == FLIGHT:
			# bis zur ersten Lage vom Host weiterfliegen wie _fly (ohne Trefferprüfung, höchstens bis zum Ziel)
			var step := minf(h.speed * delta, maxf(h.reach - h.travelled, 0.0))
			h.pos += h.dir * step
			h.travelled += step
		if delta > 0.0:
			var moved := ((h.pos - h.net_prev) / delta).limit_length(30.0)
			h.velocity = h.velocity.lerp(moved, minf(1.0, 8.0 * delta))
		h.net_prev = h.pos
		if h.state == OPEN:
			h.age += delta
		elif h.state == FLIGHT:
			h.trail -= delta
			if h.trail <= 0.0:
				h.trail = 0.06
				Fx.sparks(combat, h.pos, RING_COLOR, 3, 1.5)
		h.tick -= delta
		if h.tick <= 0.0:
			h.tick = TICK
			_net_gather(h)
		for c: Catch in h.catches:
			if c.node != null:
				_move_node(h, c, delta)
			elif c.kind == "body":
				_steer_bodies(h, c, delta)
		_update_visuals(h, delta)
	_update_lens()


## Lokale Fänge der Puppe (Takt TICK): nur Trümmer ohne ID und lokale Ragdolls/Leichen – Teil 1 und 4 von _gather.
func _net_gather(h: Hole) -> void:
	_drop_lost(h)
	_track_ground(h)
	_update_slope(h)
	var reach := _reach(h)
	var band := _band(h, reach)
	var props = _props()
	if props != null:
		var free := CATCH_MAX - h.catches.size()
		if free > 0:
			for item: Dictionary in props.take_pieces(h.pos, reach, free, band.x, band.y):
				var node: Node3D = item["node"]
				var piece := _catch_node(h, node, "piece", _mesh_center(node), "small")
				piece.lie = bool(item["lie"])
	var gore = combat.gore
	if gore != null and gore.has_method("pull_groups"):
		for group: Dictionary in gore.pull_groups(h.pos, reach, WAKE_MAX, band.x, band.y):
			var key = group["key"]
			var owner = _owned.get(key)
			if owner == h:
				for c: Catch in h.catches:
					if c.key == key:
						c.bodies = group["bodies"]
						break
			elif owner == null and h.catches.size() < CATCH_MAX:
				_catch_bodies(h, key, group["bodies"], "body")


## MITSPIELER: Liegt das Ende eines Schusses ohne Einschlag am Schatten eines Lochs? (= verschluckt, combat.net_show_shot)
func net_in_shadow(at: Vector3) -> bool:
	for h: Hole in _holes:
		if at.distance_to(h.pos) <= HORIZON * h.size + NET_SHADOW_SLACK:
			return true
	return false


## MITSPIELER: Weg eines vom Host gemeldeten Schusses (nur Mündung und Ende) um die Puppen-Löcher – leer = gerade.
## Für das Loch, das der Strecke am nächsten ist, wird die ursprüngliche Richtung d0 gesucht: In der Ebene Mündung–Mitte–Ende liegt der
## Knick dort, wo die Gerade aus d0 der Mitte am nächsten kommt, und d0 dreht dort um denselben Winkel wie in bend_path zur Mitte hin;
## gesucht ist d0, nach dessen Knick der Strahl genau durchs Ende geht. ZWEI Äste (Loch links bzw. rechts von d0, Proben enger an der
## Mitte), meist eine Lösung je Ast: Ein nah vorbeigehender Schuss knickt über die Mitte hinweg auf die andere Seite, ein weit
## vorbeigehender bleibt auf seiner. Entscheidet hint (Blickrichtung des Schützen), sonst die Lösung nächst der Geraden; die Gerade selbst
## zählt mit, wo sie möglich ist (außerhalb der Linse oder das Ende vor dem Loch). Die Knicke liefert dann bend_path(muzzle, d0, …) –
## ein zweites Loch auf dem Weg knickt so wie beim Host mit.
func net_bend(muzzle: Vector3, end: Vector3, hint := Vector3.ZERO) -> PackedVector3Array:
	var out := PackedVector3Array()
	var seg := end - muzzle
	var length := seg.length()
	if length < 0.5 or _holes.is_empty():
		return out
	var u := seg / length
	var best: Hole = null
	var best_d := INF
	for h: Hole in _holes:
		var t := (h.pos - muzzle).dot(u)
		if t <= 0.05:
			continue
		var d := (muzzle + u * minf(t, length) - h.pos).length()
		if d < _deflect_lens(h) * NET_BEND_NEAR and d < best_d:
			best = h
			best_d = d
	if best == null:
		return out
	var hm := best.pos - muzzle
	var hx := hm.dot(u)
	var perp := hm - u * hx
	var hy := perp.length()
	if hy < 0.01:
		return out   # genau auf die Mitte: kein Knick (verschluckt oder gerade)
	var ey := perp / hy
	var strength := _deflect_strength(best)
	var lens := _deflect_lens(best)
	var horizon := HORIZON * best.size
	var want := hint.normalized() if hint.length_squared() > 0.0001 else Vector3.ZERO
	var best_phi := NAN
	var best_score := -INF
	if hy >= lens or hx >= length:
		best_score = u.dot(want) if want != Vector3.ZERO else 0.0   # die Gerade ist möglich (keine Ablenkung bzw. Ende vor dem Loch)
	var psi := atan2(hy, hx)
	for side: float in [1.0, -1.0]:
		var prev_phi := NAN
		var prev_g := NAN
		var off := NET_BEND_FIRST
		while off <= NET_BEND_SPAN:
			var phi := psi - side * off
			var g := _net_bend_miss(phi, side, hx, hy, length, strength, lens, horizon)
			if not is_nan(g) and not is_nan(prev_g) and (g < 0.0) != (prev_g < 0.0):
				var a := prev_phi
				var b := phi
				var ga := prev_g
				for _k in 18:
					var mid := (a + b) * 0.5
					var gm := _net_bend_miss(mid, side, hx, hy, length, strength, lens, horizon)
					if is_nan(gm) or (gm < 0.0) == (ga < 0.0):
						a = mid
						if not is_nan(gm):
							ga = gm
					else:
						b = mid
				var root := (a + b) * 0.5
				var d0 := u * cos(root) + ey * sin(root)
				var score := d0.dot(want) if want != Vector3.ZERO else -absf(root)
				if score > best_score:
					best_score = score
					best_phi = root
			prev_phi = phi
			prev_g = g
			off *= NET_BEND_GROW
	if is_nan(best_phi):
		return out   # keine Lösung oder die Gerade passt am besten
	var dir := (u * cos(best_phi) + ey * sin(best_phi)).normalized()
	out.append(muzzle)
	for bend: Dictionary in bend_path(muzzle, dir, length * 1.5):
		var at: Vector3 = bend["at"]
		if muzzle.distance_to(at) >= length:
			break
		out.append(at)
		if bool(bend["swallow"]):
			break
	if out.size() < 2:
		return PackedVector3Array()
	out.append(end)
	return out


## net_bend, in der Ebene (x = Mündung -> Ende, Loch bei (hx, hy), hy > 0): Wie weit verfehlt der bei phi abgeschossene, am Loch um
## side × Knick (side +1: Loch links von d0, gegen den Uhrzeigersinn) geknickte Strahl das Ende? Das Vorzeichen wechselt an der Lösung;
## NAN = keine gültige Bahn (Knick hinter der Mündung, im Schatten, Ende hinter dem Knick).
static func _net_bend_miss(phi: float, side: float, hx: float, hy: float, length: float, strength: float, lens: float,
		horizon: float) -> float:
	var d0 := Vector2(cos(phi), sin(phi))
	var hole := Vector2(hx, hy)
	var t := hole.dot(d0)
	if t <= 0.05 or t >= length * 1.5:
		return NAN
	var knee := d0 * t
	var b := (hole - knee).length()
	if b < horizon:
		return NAN
	var angle := minf(strength / maxf(b, 0.001), DEFLECT_MAX) * (1.0 - smoothstep(lens * DEFLECT_EDGE, lens, b))
	var d1 := d0.rotated(side * angle)
	var to_end := Vector2(length, 0.0) - knee
	if to_end.dot(d1) <= 0.0:
		return NAN
	return d1.cross(to_end)
