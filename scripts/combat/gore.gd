extends Node3D
## gore.gd – Ragdolls, abgetrennte Körperteile und die Blutspur Verwundeter.
##
## RAGDOLL: Stirbt eine Figur in Kameranähe, bekommt ihr Rig echte Jolt-Körper – zehn RigidBody3D (Rumpf,
## Kopf, Ober-/Unterarme, Ober-/Unterschenkel) mit neun Generic6DOFJoint3D dazwischen. Die Körper hängen
## HIER unter dem Gore-Knoten, nicht unter der Figur: Schlafende, Insassen und versteckte Etagen schalten die
## Figur auf PROCESS_MODE_DISABLED, und Godot nimmt Physikkörper darunter aus der Simulation
## (CollisionObject3D.disable_mode = REMOVE). Die sichtbaren Teile bleiben Kinder der Figur: Ihre Pivots
## werden top_level und folgen jeden Physik-Tick den Körpern. So funktionieren Etagen-Verstecken
## (walker.visible), Verkohlen (destruction._collect_meshes) und der Müllwagen (queue_free) wie bisher.
## Der Root der Figur folgt dem Rumpf starr – Holsterwaffen, Mantelschöße, Ringe, Label und Kennlicht
## reiten so mit, genau wie beim alten Brett-Kippen, das den ganzen Root drehte.
## Nach dem Liegen (alle schlafen, Stillstand oder spätestens RAGDOLL_MAX_TIME) wird EINGEBACKEN: Die Pivots
## werden wieder normale Kinder (top_level = false, die Pose bleibt), Gelenke und Körper verschwinden. Eine
## Leiche kostet danach nichts mehr, und spätere Umsiedlungen des Roots (Einsturz, Aussteigen) nehmen sie
## ganz mit. Springt der Root schon während der Simulation (> 1,5 m), wird sofort eingebacken.
##
## GELENKE: Godots Winkellimits beschränken node_a RELATIV ZU node_b; der Jolt-Adapter negiert und tauscht
## lower/upper und erhält genau diese Konvention. Mit node_a = KIND und node_b = ELTERN gelten darum die
## Bereiche des Rigs selbst (Knie −2,2..0, Ellbogen 0..2,4 …). Die Gelenkrahmen entstehen aus der Pose beim
## Anlegen – deshalb wird die aktuelle Beugung (mitten im Schritt, im Anschlag) von den Limits abgezogen.
## LIMIT_SIGN ist die Prüfkonstante für den Fensterlauf: Beugen sich Knie nach vorn, ist sie −1.
##
## GIBS: Ab DISMEMBER_DAMAGE je Treffer fliegt ein Teil (Kopf, ganzer Arm, ganzes Bein oder Unterschenkel –
## je ein Pivot-Teilbaum als EIN Körper), bei einem Explosionstod ab GIB_DAMAGE alles. Beide Schnittseiten
## bekommen Fleischkappe (die Körperseite dazu einen Knochenstumpf), Fontänen und Spritzer; wo das Teil
## liegen bleibt, entsteht eine kleine Lache. Verkohlte Figuren und Feuertote werden nie zerteilt.
##
## Budgets wie beim Feuer: RAGDOLL_MAX_ACTIVE (ältester Passant fliegt raus, Agenten behalten ihren Platz),
## GIB_MAX_ACTIVE, RAGDOLL_RANGE zur Kamera. Zufall NUR aus dem eigenen RNG, nie aus dem Stadt-Seed.
##
## GEPACKT (combat/corpse_haul.gd, Nutzer: "Leichen ziehen und aus dem Sichtfeld von Zeugen schaffen … mit
## Rechtsklick in die Richtung werfen" + "Ragdoll wieder hier anwenden"): grab() macht die Leiche wieder zur
## Ragdoll – OHNE Stoß – und hält sie, solange sie gezogen wird (kein Einbacken, kein Budget-Rauswurf). Jeden Tick
## zieht ein einseitiges Seil den Kragen an den Ankerpunkt hinter der Hand des Agenten (set_grab_anchor); nur der
## Rumpf wird gesteuert, Arme und Beine schleifen über die Gelenke schlaff hinterher. release() lässt los, mit
## throw_vel fliegt der ganze Körper frei. Explosion, Schwarzes Loch, Müllwagen und Umsiedlung nehmen ihn dem
## Agenten weg (is_grabbed → false, Merker "hauled" weg).
##
## RUCKLER 2026-11-16 (Messlauf: sechs gezündete Ladungen, Stoppuhren nur im Speicher). Zwei Dinge, beide ohne neue Regel:
##  - VORWÄRMEN (_prewarm, aus setup hinter dem Ladeschirm): Stumpfkappen und Knochenenden (FigureMeshes.stump/bone) entstanden
##    erst beim ERSTEN Abtrennen je Gelenk und Geschlecht – jedes neue Netz 1,2–1,3 ms (Querschnitte in GDScript plus
##    Detailstufen). Die erste Explosion der Sitzung baute 18 davon in einem Bild: 22,6 von 32 ms Skriptzeit; später kamen
##    einzelne mit 2,7–4 ms je Opfer nach. Jetzt liegen alle vor dem ersten Bild im Cache von FigureMeshes.
##  - AUFSCHIEBEN (_jobs, _run_jobs in _process): Dauerarbeit, die im Bild der Explosion nicht zu sehen sein muss, läuft in den
##    ein bis drei Bildern danach – abgerissene Teile, die an einem simulierten Segment hängen (_queue_gib; bis dahin fliegen
##    sie starr mit ihm mit), von der Druckwelle geweckte Leichen (blast; sie liegen ohnehin still) und die Schleifspur beim
##    Einbacken (_bake). Gleiche Zahl, gleiche Stöße, gleiche Würfe aus _rng – nur der Zeitpunkt wandert.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const WalkerScript = preload("res://scripts/characters/walker.gd")
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")
## Multiplayer Stufe 0 (2026-11-17): tote Agenten aller Trupps (Squads.all_agents); RAGDOLL_RANGE gilt zur lokalen Kamera
## (Fx.eye_position) ODER zum nächsten Pivot einer Zusatzsicht – die Leichenlage zählt fürs Spiel (Leiche finden, schleifen).
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
## So jung (s) gilt eine Ragdoll bzw. ein Teil als "in dieser Explosion entstanden" und bekommt von blast()
## keinen zweiten Stoß. Unter CHAIN_DELAY_MIN (0,12 s) von combat: Die nächste Ladung einer Kette stößt wieder.
const BLAST_FRESH := 0.1

## GEPACKTE LEICHE (siehe Kopf). Kragen = Punkt auf der Rumpfachse über dem Hüftpivot (Figur-Einheiten: Schulter
## liegt bei 0,53, Halsdrehpunkt bei 0,61); der Schwerpunkt ist die Kapselmitte (SEGMENTS.torso.off).
const GRAB_GRIP_Y := 0.58
const GRAB_COM_Y := 0.30
## Spiel des Kragens um den Ankerpunkt (m). Das SEIL (0,35 m Hand → Kragen) führt corpse_haul selbst: Es meldet als
## Anker schon das Seilende hinter der Hand (corpse_haul._rope_end), nicht die Hand. Hier hängt der Kragen also fast fest an
## diesem Punkt; nur innerhalb des Spiels bleibt er unangetastet (kein Zittern, ruhig hängend darf er schlafen).
## Damit liegt der Rumpf beim Gehen schräg ~1 m hinter dem Agenten, die Beine schleifen am Boden.
const GRAB_SLACK := 0.05
const GRAB_BETA := 0.25          # Anteil des Seilüberstands, der je Tick aufgeholt wird (weich, kein Ruck)
const GRAB_CATCH_UP := 2.5       # m/s: höchstens so schnell holt der Kragen einen Überstand auf (Aufheben)
const GRAB_MAX_DV := 2.0         # m/s Geschwindigkeitsänderung des Kragens je Tick – hängt ein Bein an der
                                 # Türzarge, reißt das Seil nicht am Körper (corpse_haul lässt nach 0,4 s los)
const GRAB_MAX_SPEED := 6.0      # m/s: schneller wird der gezogene Rumpf nie
const GRAB_TURN := 3.0           # rad/s je Fehlwinkel: Kragen dreht sich zur Hand …
const GRAB_TURN_GAIN := 4.0      # … und so schnell (1/s) nähert sich die Drehung diesem Wunsch
const GRAB_STALE_TICKS := 6      # ohne frischen Ankerpunkt (corpse_haul ruft jeden Tick) hängt der Körper schlaff
const GRAB_WAKE := 2.0           # s: ruhende Leiche aufwecken (PROCESS_MODE_DISABLED lehnt die Ragdoll ab)
const GRAB_THROW_SPIN := 2.0     # rad/s Überschlag beim Wurf
const GRAB_THROW_DROP := 0.6     # m: Fallhöhe eines Wurfs, wenn der Aufrufer keine nennt (corpse_haul gibt die echte bis zum Ziel)

## STURZ IN DEN TOD (siehe fall_victim unten, Nutzer 2026-10-20: „brücken könne durch explossives und raketen gesprengt werden, der
## der da drauf ist fällt in den tod“). Merker an der Figur: FALL_META = {"pool": Lache legen wir, "exclude": Array[RID] für den
## Bodenstrahl}, FALL_IMPACT_META = Aufpralltempo (m/s), sobald sie aufgeschlagen ist (Prüfungen lesen es).
const FALL_META := "fall_victim"
const FALL_IMPACT_META := "fall_impact"
const FALL_IMPACT_SPEED := 6.0    # m/s: schneller gefallen und dann schlagartig gebremst = Aufschlag (Rutschen auf dem Deck: < 4 m/s)
const FALL_IMPACT_KEEP := 0.4     # ... „gebremst“: Fallgeschwindigkeit danach unter diesem Anteil der höchsten
const FALL_IMPACT_PROBE := 1.2    # so tief (m) unter dem Rumpf muss beim Bremsen Boden sein (kein Aufschlag an Wand oder Geländer)
const FALL_GIB_SPEED := 13.0      # m/s (Ragdoll mit 1,5 g: ~6 m Sturz): ab hier reißt der Aufschlag ein Glied ab ...
const FALL_GIB_SPEED_TWO := 19.0  # ... ab hier (~12 m) zwei
const FALL_THROUGH := 5.0         # Absturz-Ragdoll: erst so weit (m) unter der Fahrbahn (bzw. dem tieferen Sterbeort) „durch die Welt“
## STURZ ALS PUPPE (walker._fall_plunge: tödlicher Sturz, Tod im Flug; siehe _tumble). Im freien Fall ziehen keine Kräfte die Glieder
## gegeneinander – ohne Zutun fiele die Ragdoll als Standbild der letzten Schrittpose.
const FALL_TUMBLE := 2.2          # rad/s Überschlag, Kopf voran in Flugrichtung (± 30 %)
const FALL_TWIST := 0.6           # rad/s höchstens dazu um die Hochachse
const FALL_LIMB_SPREAD := 0.8     # m/s Zufallsschub je Glied: Arme und Beine rudern ungleich
## Luftwiderstand je Glied bis zum Aufschlag (Rumpf behält RAGDOLL_LINEAR_DAMP): Arme und Unterschenkel bleiben hinter dem Rumpf zurück
## und schlagen nach oben aus. Zusammen nur ~10 % der Masse – der Sturz selbst wird kaum langsamer.
const FALL_LIMB_DAMP := {"arm_l": 2.0, "arm_r": 2.0, "fore_l": 2.6, "fore_r": 2.6, "shin_l": 1.2, "shin_r": 1.2, "head": 0.8}
const FALL_CATCH_SPEED := 4.0     # m/s abwärts: so schnell UND FALL_RAGDOLL_AFTER unter dem Sterbeort = Sturz über eine Kante (_sync)

## F10-Regler (graphics_panel.gd); nur Zahlen und Schalter, keine Knoten und keine Callables (fx.gd:release).
static var enabled := true
static var max_active := Config.RAGDOLL_MAX_ACTIVE
static var dismember_scale := 1.0     # 0 = nie; 2 = schon ab halbem Schaden
static var live_time := Config.RAGDOLL_LIVE_TIME   # Sekunden Physik, bevor eingebacken werden darf
static var LIMIT_SIGN := 1.0          # siehe Kopf: −1, falls sich Knie im Fensterlauf nach vorn beugen
static var debug := false             # [GORE]-Zeilen für den Messlauf
## Continuous Collision Detection nur für abgetrennte Teile (klein und schnell). Für die Ragdoll-Segmente war
## sie GEMESSEN der Preis: 123 Körper mit CCD 32 ms Physik je Tick, ohne 11 ms (Grundlast 13). Gegen Tunneln
## reicht Jolts spekulativer Kontakt (project.godot speculative_contact_distance 0,12 m = 7 m/s je Tick).
static var ccd := true
var _sync_usec := 0                   # Zeit der letzten Synchronisation (Messlauf)

## Segmente in Figur-Einheiten (× s = body_height / 1,8). Kapselachse = lokales Y des Pivots; Glieder hängen
## entlang −Y, darum liegt ihr Mittelpunkt bei −h/2. x/y/z = Winkellimits (rad) relativ zum Elternpivot:
## X ist die Beugeachse (Jolt-Twist, große Bereiche), Y die Längsdrehung, Z das Abspreizen (Index 0 = links).
const SEGMENTS := {
	"torso": {"parent": "", "shape": "capsule", "r": 0.14, "h": 0.72, "off": Vector3(0.0, 0.30, 0.0), "mass": 32.0},
	"head": {"parent": "torso", "shape": "sphere", "r": 0.115, "off": Vector3(0.0, 0.14, 0.0), "mass": 5.0,
		"x": Vector2(-0.8, 0.5), "y": Vector2(-1.2, 1.2), "z": Vector2(-0.6, 0.6)},
	"arm_l": {"parent": "torso", "shape": "capsule", "r": 0.045, "h": 0.28, "off": Vector3(0.0, -0.14, 0.0), "mass": 2.5,
		"x": Vector2(-1.0, 2.9), "y": Vector2(-1.0, 1.0), "z": Vector2(-1.4, 0.3)},
	"arm_r": {"parent": "torso", "shape": "capsule", "r": 0.045, "h": 0.28, "off": Vector3(0.0, -0.14, 0.0), "mass": 2.5,
		"x": Vector2(-1.0, 2.9), "y": Vector2(-1.0, 1.0), "z": Vector2(-0.3, 1.4)},
	"fore_l": {"parent": "arm_l", "shape": "capsule", "r": 0.035, "h": 0.38, "off": Vector3(0.0, -0.19, 0.0), "mass": 1.8,
		"x": Vector2(0.0, 2.4), "y": Vector2(-0.3, 0.3), "z": Vector2(-0.05, 0.05)},
	"fore_r": {"parent": "arm_r", "shape": "capsule", "r": 0.035, "h": 0.38, "off": Vector3(0.0, -0.19, 0.0), "mass": 1.8,
		"x": Vector2(0.0, 2.4), "y": Vector2(-0.3, 0.3), "z": Vector2(-0.05, 0.05)},
	# Hüftbeugung bis 2,8 und Knie bis −2,4 (vorher 1,6 / −2,2): Wer in der HOCKE stirbt (walker._pose_squat),
	# hat den Oberschenkel 2,74 rad zum vorgeneigten Rumpf und das Knie −2,27 gebeugt. Außerhalb der Grenzen
	# ließe Jolt die Gelenke schnappen, und vorher sprang die Figur deshalb erst in den Stand (Kopf +0,5 m).
	"thigh_l": {"parent": "torso", "shape": "capsule", "r": 0.07, "h": 0.42, "off": Vector3(0.0, -0.21, 0.0), "mass": 8.5,
		"x": Vector2(-0.5, 2.8), "y": Vector2(-0.4, 0.4), "z": Vector2(-0.7, 0.25)},
	"thigh_r": {"parent": "torso", "shape": "capsule", "r": 0.07, "h": 0.42, "off": Vector3(0.0, -0.21, 0.0), "mass": 8.5,
		"x": Vector2(-0.5, 2.8), "y": Vector2(-0.4, 0.4), "z": Vector2(-0.25, 0.7)},
	"shin_l": {"parent": "thigh_l", "shape": "capsule", "r": 0.05, "h": 0.47, "off": Vector3(0.0, -0.235, 0.0), "mass": 5.0,
		"x": Vector2(-2.4, 0.05), "y": Vector2(-0.1, 0.1), "z": Vector2(-0.05, 0.05)},
	"shin_r": {"parent": "thigh_r", "shape": "capsule", "r": 0.05, "h": 0.47, "off": Vector3(0.0, -0.235, 0.0), "mass": 5.0,
		"x": Vector2(-2.4, 0.05), "y": Vector2(-0.1, 0.1), "z": Vector2(-0.05, 0.05)},
}
## Eltern zuerst, damit die Gelenke ihre Körper vorfinden.
const SEGMENT_ORDER := ["torso", "head", "arm_l", "arm_r", "fore_l", "fore_r", "thigh_l", "thigh_r", "shin_l", "shin_r"]
## Ein abgetrenntes Teil ist EIN Körper (der Ellbogen bzw. das Knie bleibt starr im Teil).
const GIB_BODIES := {
	"head": {"shape": "sphere", "r": 0.115, "off": Vector3(0.0, 0.14, 0.0), "mass": 5.0},
	"arm": {"shape": "capsule", "r": 0.045, "h": 0.62, "off": Vector3(0.0, -0.31, 0.0), "mass": 4.5},
	"leg": {"shape": "capsule", "r": 0.07, "h": 0.88, "off": Vector3(0.0, -0.44, 0.0), "mass": 13.0},
	"shin": {"shape": "capsule", "r": 0.05, "h": 0.47, "off": Vector3(0.0, -0.235, 0.0), "mass": 5.0},
	"fore": {"shape": "capsule", "r": 0.035, "h": 0.38, "off": Vector3(0.0, -0.19, 0.0), "mass": 1.8},
}
## Ragdoll-Segment -> Teilname (für Schüsse auf eine liegende oder fliegende Ragdoll)
const SEGMENT_PART := {"head": "head", "arm_l": "arm_l", "arm_r": "arm_r", "fore_l": "fore_l", "fore_r": "fore_r",
	"thigh_l": "leg_l", "thigh_r": "leg_r", "shin_l": "shin_l", "shin_r": "shin_r"}
const ALL_PARTS := ["head", "arm_l", "arm_r", "fore_l", "fore_r", "leg_l", "leg_r", "shin_l", "shin_r"]
## shoot(): Leichen weiter als so von der Schussstrecke werden gar nicht erst geprüft (Wurzel = Boden unter dem Rumpf, jedes
## Teil hängt ≤ ~1,5 m daran, größter Trefferradius 0,55 m)
const CORPSE_REACH := 2.5
## Welche Ragdoll-Segmente ein abgetrenntes Teil ersetzt.
const GIB_SKIP := {
	"head": ["head"], "arm_l": ["arm_l", "fore_l"], "arm_r": ["arm_r", "fore_r"],
	"leg_l": ["thigh_l", "shin_l"], "leg_r": ["thigh_r", "shin_r"], "shin_l": ["shin_l"], "shin_r": ["shin_r"],
}
const FULL_GIB := ["head", "arm_l", "arm_r", "leg_l", "leg_r"]
## Stumpfradien [weiblich, männlich] in Figur-Einheiten (humanoid_builder-Radien), +0,003 für Ärmel im Mittel.
const STUMP_R := {"neck": [0.047, 0.047], "shoulder": [0.041, 0.05], "elbow": [0.032, 0.039],
	"hip": [0.084, 0.09], "knee": [0.056, 0.062]}

var _materials
var _props        # props.gd: Fleischbrocken laufen über dessen Trümmerliste (burst_gore)
var _crowd        # crowd_spawner.gd: Leichen (corpses), die eine Explosion wieder aufweckt
var _squad        # squad.gd: tote Agenten ebenso
var weapon_drops = null   # weapon_drops.gd (von main gesetzt): liegende Waffen sind Physikkörper und fliegen mit
var _flesh: Material
var _bone: Material
var _ragdolls: Array[Dictionary] = []
var _gibs: Array[Dictionary] = []
var _trails: Array[Dictionary] = []
var _shapes := {}
var _rng := RandomNumberGenerator.new()
var _stats := {"baked_still": 0, "baked_sleep": 0, "baked_timeout": 0, "baked_teleport": 0, "baked_other": 0}
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
## AUFGESCHOBENE ARBEIT (Ruckler 2026-11-16, siehe Kopf und _run_jobs). Je Eintrag [Art, Bildnummer beim Vormerken, Werte ...].
const JOB_GIB := 0           # [.., Figur, Teil, Trefferinfo, s]: Teil abtrennen (_gib)
const JOB_WAKE := 1          # [.., Leiche, Trefferinfo]: liegende Leiche wieder zur Ragdoll (blast)
const JOB_STREAK := 2        # [.., von, nach, Breite]: Schleifspur einer eingebackenen Ragdoll (Marks.blood_streak)
const JOB_BUDGET_US := 400   # Zeit je Bild; der erste Posten eines Bilds läuft immer ...
const JOB_MAX_WAIT := 3      # ... und wer so viele Bilder wartet, läuft ohne Rücksicht auf die Zeit
## Einbacken aus diesen Gründen legt die Schleifspur erst im nächsten Bild (nicht Müllwagen, Versenken, Umsiedlung: dort
## räumt oder versetzt der Aufrufer gleich danach).
const STREAK_LATER := ["still", "sleep", "timeout", "budget"]
var _jobs: Array = []
var _in_jobs := false        # _run_jobs läuft: was dabei entsteht (Teile einer geweckten Leiche), wird nicht noch einmal aufgeschoben


func _init() -> void:
	name = "Gore"
	top_level = true   # Körper sind Kinder: ihre lokale Transformation muss die Welt sein


func setup(materials, props = null, crowd = null, squad = null) -> void:
	_materials = materials
	_props = props
	_crowd = crowd
	_squad = squad
	_rng.randomize()
	_flesh = materials.character(Color(0.36, 0.02, 0.025), 0.5, 0.0)
	_bone = materials.character(Color(0.82, 0.76, 0.62), 0.7, 0.0)
	_prewarm()   # Ruckler 2026-11-16: Stumpfkappen und Knochenenden jetzt bauen, nicht in der ersten Explosion


## VORWÄRMEN (Ruckler 2026-11-16, siehe Kopf): jedes Kappen- und Knochennetz, das _gib und _detach_segment je verlangen können –
## je Gelenk und Geschlecht der Stumpf (Körperseite), das Knochenende und der 1,1-fache Stumpf (Teilseite), mit genau der
## Rechnung aus _stump_radius (derselbe Radius = derselbe Schlüssel). Es füllt sich NUR der Cache von FigureMeshes: kein Knoten,
## kein Körper im Physikraum, kein Zähler, kein Budget, kein Ton, kein Zufallszug. Ein Probestück unter der Stadt braucht es
## nicht – gemessen übersetzte die erste Kappe keine neue Pipeline (Material und Netzformat teilt sie mit den Figurenteilen),
## und der erste Körper und das erste Gelenk kosteten so viel wie jedes spätere (0,03 / 0,04 ms).
func _prewarm() -> void:
	for joint_name: String in STUMP_R.keys():
		for female: bool in [true, false]:
			var radius := _stump_size(joint_name, female)
			FigureMeshes.stump(radius)
			FigureMeshes.bone(radius)
			FigureMeshes.stump(radius * 1.1)


## ZWEI Aufgaben unter einem Namen – GDScript kennt keine Überladung, und beide Aufrufer gibt es:
##  - Gore.release() OHNE Argument (combat._exit_tree; Hausregel: alles Statische wird beim Beenden zurückgesetzt):
##    Regler auf die Vorgaben.
##  - gore.release(walker, throw_vel, drop) (corpse_haul): gepackte Leiche fallen lassen bzw. werfen, siehe let_go.
## Unterschieden wird am TYP des ersten Arguments, nicht an "== null": Eine inzwischen freigegebene Leiche bleibt
## TYPE_OBJECT und setzt so nie die F10-Regler zurück (geprüft in 4.7.2, ebenso der Aufruf über die Instanz).
static func release(walker = null, throw_vel := Vector3.ZERO, drop := GRAB_THROW_DROP) -> void:
	if typeof(walker) != TYPE_NIL:
		var instance = WalkerScript.gore   # main.gd: Walker.gore = der Gore-Knoten
		if instance != null and is_instance_valid(instance):
			instance.let_go(walker, throw_vel, drop)
		return
	enabled = true
	max_active = Config.RAGDOLL_MAX_ACTIVE
	dismember_scale = 1.0
	live_time = Config.RAGDOLL_LIVE_TIME


func _exit_tree() -> void:
	for entry in _ragdolls:
		_free_entry(entry)
	_ragdolls.clear()
	for gib in _gibs:
		var body: RigidBody3D = gib["body"]
		if is_instance_valid(body):
			body.queue_free()
	_gibs.clear()
	_trails.clear()
	_jobs.clear()
	WalkerScript.gore = null


func stats() -> Dictionary:
	var bodies := 0
	var grabbed := 0
	for entry in _ragdolls:
		bodies += (entry["bodies"] as Dictionary).size()
		if bool(entry.get("grab", false)):
			grabbed += 1
	return {"ragdolls": _ragdolls.size(), "gibs": _gibs.size(), "bodies": bodies + _gibs.size(),
		"sync_us": _sync_usec, "grabbed": grabbed,
		"trails": _trails.size(), "baked_still": _stats["baked_still"], "baked_sleep": _stats["baked_sleep"],
		"baked_timeout": _stats["baked_timeout"], "baked_teleport": _stats["baked_teleport"]}


func is_active(walker) -> bool:
	for entry in _ragdolls:
		if entry["walker"] == walker:
			return true
	return false


## Ist dieses Teil ("head", "arm_l" …) von der Figur abgetrennt (fliegend oder liegend)?
func is_detached(walker, part: String) -> bool:
	if not is_instance_valid(walker) or walker.rig.is_empty():
		return false
	var pivot := _gib_pivot(walker.rig, part)
	return pivot != null and pivot.has_meta("gib")


# ==============================================================================
#  RAGDOLL
# ==============================================================================

## Von walker.knock_down gerufen, wenn die Figur tot ist. hit = {"strength", "point", "kind", "dir",
## optional "velocity" (Tod im Flug)}. false = kein Ragdoll (Budget, Entfernung, Zustand): Der Aufrufer
## nimmt dann das Zusammensacken.
func ragdoll(walker, hit: Dictionary) -> bool:
	# Wer stürzt (Tod im Flug mit tiefem Rest, Leiche auf einem einstürzenden Deck), wird auch fern der Kamera Ragdoll – nur das
	# Budget begrenzt (Nutzer 2026-10-20: nie mehr steif aus dem Stand zu Boden)
	if not _may_simulate(walker, bool(hit.get("plunge", false)) or str(hit.get("kind", "")) == "fall"):
		return false
	if not _reserve_slot(walker):
		return false
	FigureSkin.release(walker)   # gehäuteter Körperkern (figure_skin.gd): die Ragdoll bewegt die starren Teile
	var rig: Dictionary = walker.rig
	var s: float = float(walker.body_height) / 1.8
	if walker.has_method("hide_coat_tails"):
		walker.hide_coat_tails()   # steife Mantelschöße passen nicht zu einem liegenden Körper
	var parts := _choose_gibs(walker, hit)
	if parts.size() >= FULL_GIB.size():
		hit["full_gib"] = true
	var skip := {}
	for part: String in parts:
		for key: String in GIB_SKIP[part]:
			skip[key] = true
	# Liegend (Brett-Pose oder schon eingebackene Ragdoll, die eine Explosion wieder weckt): die Kapseln
	# stünden 14 cm im Boden – etwas anheben, sonst ploppt Jolt. Stehend gestorben: Root-Hochachse zeigt nach oben.
	var lift := Vector3.UP * (0.15 * s) if walker.global_transform.basis.y.y < 0.7 else Vector3.ZERO
	var entry := {"walker": walker, "s": s, "bodies": {}, "joints": [], "pivots": {}, "t": 0.0, "still": 0.0,
		# floor_y: Standhöhe beim Tod ÜBER DER FAHRBAHN (Terrain.above_ground, ohne Gelände einfach y) – eine Ragdoll,
		# die den Hang hinunterrutscht, ist nicht "durch die Welt gefallen", und bergauf liegt sie trotzdem am Boden
		"last_root": walker.global_position, "floor_y": Terrain.above_ground(walker.global_position), "contact": Vector3.INF,
		"parts": parts}
	var bodies: Dictionary = entry["bodies"]
	var pivots: Dictionary = entry["pivots"]
	for key: String in SEGMENT_ORDER:
		if skip.has(key):
			continue
		var spec: Dictionary = SEGMENTS[key]
		var parent_key: String = spec["parent"]
		if parent_key != "" and not bodies.has(parent_key):
			continue   # Elternsegment fehlt (abgetrennt oder Rig unvollständig): hängt am Teil, nicht hier
		var pivot := _segment_pivot(rig, key)
		if pivot == null or pivot.has_meta("gib"):
			continue   # schon abgetrennt (liegt woanders): wird unten als Teil neu geschleudert
		var xform: Transform3D = pivot.global_transform
		xform.origin += lift
		pivot.top_level = true
		bodies[key] = _spawn_body(xform, spec, s, walker)
		pivots[key] = pivot
	if not bodies.has("torso"):
		_free_entry(entry)
		return false
	var joints: Array = entry["joints"]
	for key: String in bodies:
		var parent_key: String = SEGMENTS[key]["parent"]
		if parent_key != "" and bodies.has(parent_key):
			joints.append(_spawn_joint(bodies[key], bodies[parent_key], SEGMENTS[key]))
	# Ruckler 2026-11-16: Bei einer Explosion reißen die Teile erst in den nächsten ein bis drei Bildern ab (_queue_gib)
	var late := not _in_jobs and str(hit.get("kind", "")) == "blast"
	for part: String in parts:
		if late:
			_queue_gib(walker, part, hit, s)
		else:
			_gib(walker, part, hit, s)
	# Früher abgetrennte, liegende Teile fliegen mit (Explosion weckt die Leiche) – beim Packen nicht: grab() hat
	# sie vorher an ihrem Platz festgesteckt (_pin_severed), ein Agent greift ja nur den Rumpf.
	var grabbing := str(hit.get("kind", "")) == "grab"
	if not grabbing:
		for part: String in ALL_PARTS:
			var detached := _gib_pivot(rig, part)
			if detached != null and detached.has_meta("gib") and not detached.top_level:
				_gib(walker, part, hit, s)
	if hit.get("full_gib", false):
		_full_gib_blood(walker, hit, s)
	_impulse(entry, hit)
	# Eine Leiche, die corpse_haul OHNE Ragdoll (Ersatzweg: Root kinematisch schieben) zieht und die jetzt eine
	# Explosion, ein Schuss oder ein Schwarzes Loch wieder zur Ragdoll macht, ist dem Agenten aus der Hand gerissen:
	# Merker weg, sonst schöbe er den Root einer simulierenden Ragdoll (→ sofortiges Einbacken als "teleport").
	if not grabbing and walker.has_meta("hauled"):
		walker.remove_meta("hauled")
	walker.set_meta("ragdoll", true)
	if not walker.has_meta("gore_exit_hook"):
		walker.set_meta("gore_exit_hook", true)
		walker.tree_exiting.connect(_on_walker_exiting.bind(walker))
	_ragdolls.append(entry)
	if debug:
		print("[GORE] ragdoll %s kind=%s strength=%.0f bodies=%d gibs=%s" % [walker.name, hit.get("kind", "?"),
			float(hit.get("strength", 0.0)), bodies.size(), str(parts)])
	return true


func _may_simulate(walker, far_ok := false) -> bool:
	if not enabled or max_active <= 0:
		return false
	if not is_instance_valid(walker) or not walker.is_inside_tree():
		return false
	var rig: Dictionary = walker.rig
	if rig.is_empty() or not rig.has("elbows") or not rig.has("knees") or rig.get("upper") == null:
		return false
	if walker.in_vehicle != null or walker.displaced or not walker.visible:
		return false
	if walker.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	if walker.has_meta("stair_corpse"):
		return false   # tot auf einer Kiosktreppe liegend (walker._lie_on_script_path): unter den Stufen keine Kollision
	if not far_ok and Fx.eye_position.is_finite() and walker.global_position.distance_to(Fx.eye_position) > Config.RAGDOLL_RANGE:
		# Multiplayer Stufe 0: Abstand = min(lokales Auge, nächster Zusatz-Pivot) – ohne Zusatzsicht wie bisher
		if Views.extra_count() == 0 or Views.extra_pivot_dist(walker.global_position) > Config.RAGDOLL_RANGE:
			return false
	return true


## Budget: Ist es voll, fliegt die älteste Passanten-Ragdoll raus (eingebacken, nicht entfernt) – aber nur
## eine, die schon liegt (t >= 0,6 s). Eine frische würde stehend eingebacken: 14 Tote im selben Bild ließen
## den 13. als aufrechte Leiche stehen. Gibt es keine alte, bekommt der Neue keinen Platz (Zusammensacken).
## Agenten bekommen immer einen Platz – ebenso eine Leiche, die ein Agent gerade packt (Merker "hauled"): Sie
## verdrängt notfalls auch eine frische oder gehaltene, aber NIE eine andere gepackte Ragdoll (die würde dem
## ziehenden Agenten mitten im Schritt erstarren). Sind alle Plätze gepackt, gibt es keinen.
func _reserve_slot(walker) -> bool:
	while _ragdolls.size() >= max_active:
		var victim := -1
		for i in _ragdolls.size():
			var entry: Dictionary = _ragdolls[i]
			if not _is_agent(entry["walker"]) and float(entry["t"]) >= 0.6 and not _held(entry):
				victim = i
				break
		if victim < 0:
			if not _is_agent(walker) and not walker.has_meta("hauled"):
				return false
			victim = _forced_victim()
			if victim < 0:
				return false
		var evicted: Dictionary = _ragdolls[victim]
		_ragdolls.remove_at(victim)
		_bake(evicted, "budget")
	return true


## Notfall-Platz: zuerst die älteste nicht gehaltene Ragdoll, sonst die älteste nicht gepackte; -1 = alle gepackt.
func _forced_victim() -> int:
	for i in _ragdolls.size():
		if not _held(_ragdolls[i]):
			return i
	for i in _ragdolls.size():
		if not bool(_ragdolls[i].get("grab", false)):
			return i
	return -1


static func _is_agent(walker) -> bool:
	return is_instance_valid(walker) and walker.has_method("set_disguised")


func _segment_pivot(rig: Dictionary, key: String) -> Node3D:
	match key:
		"torso":
			return rig.get("upper")
		"head":
			return rig.get("head")
		"arm_l":
			return _rig_node(rig, "arms", 0)
		"arm_r":
			return _rig_node(rig, "arms", 1)
		"fore_l":
			return _rig_node(rig, "elbows", 0)
		"fore_r":
			return _rig_node(rig, "elbows", 1)
		"thigh_l":
			return _rig_node(rig, "legs", 0)
		"thigh_r":
			return _rig_node(rig, "legs", 1)
		"shin_l":
			return _rig_node(rig, "knees", 0)
		"shin_r":
			return _rig_node(rig, "knees", 1)
	return null


static func _rig_node(rig: Dictionary, list_key: String, index: int) -> Node3D:
	var list: Array = rig.get(list_key, [])
	if index >= list.size():
		return null
	var node: Node3D = list[index]
	return node if is_instance_valid(node) else null


## Körper an dieser Welt-Transformation. Die Transformation MUSS vor add_child gesetzt werden: Außerhalb des
## Baums liefert global_transform nur die Einheitsmatrix (mit Fehlerzeile).
func _spawn_body(xform: Transform3D, spec: Dictionary, s: float, walker, fast := false) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = Config.LAYER_GORE
	# Posten auf Dachkanten dürfen über die Brüstung kippen (lookouts.gd): für sie kein Geländer
	var railing: int = 0 if walker.has_meta("lookout") else Config.LAYER_RAILING
	body.collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS | railing
	body.mass = float(spec["mass"])
	body.continuous_cd = ccd and fast
	body.gravity_scale = Config.RAGDOLL_GRAVITY_SCALE
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = Config.RAGDOLL_LINEAR_DAMP
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = Config.RAGDOLL_ANGULAR_DAMP
	body.can_sleep = true
	body.transform = xform.orthonormalized()
	var collision := CollisionShape3D.new()
	collision.shape = _shape(spec, s)
	collision.position = (spec["off"] as Vector3) * s
	body.add_child(collision)
	add_child(body)
	return body


func _shape(spec: Dictionary, s: float) -> Shape3D:
	var key := "%s_%.3f_%.3f_%.3f" % [spec["shape"], float(spec["r"]), float(spec.get("h", 0.0)), s]
	if _shapes.has(key):
		return _shapes[key]
	var shape: Shape3D
	if spec["shape"] == "sphere":
		var sphere := SphereShape3D.new()
		sphere.radius = float(spec["r"]) * s
		shape = sphere
	else:
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(spec["r"]) * s
		capsule.height = maxf(float(spec["h"]) * s, capsule.radius * 2.0 + 0.01)
		shape = capsule
	_shapes[key] = shape
	return shape


## Gelenk zwischen Kind- und Elternkörper am Ursprung des Kindes, ausgerichtet wie der Elternkörper (siehe
## Kopf). node_a/node_b sind absolute Pfade, beide Körper stehen schon im Baum; Transformation und Pfade
## werden VOR add_child gesetzt, weil Joint3D sich genau einmal beim Betreten des Baums konfiguriert.
## Weichheits-, Rückprall- und Dämpfungsparameter bleiben unangetastet (Jolt kennt sie nicht und warnt).
func _spawn_joint(child: RigidBody3D, parent: RigidBody3D, spec: Dictionary) -> Generic6DOFJoint3D:
	var joint := Generic6DOFJoint3D.new()
	joint.node_a = child.get_path()
	joint.node_b = parent.get_path()
	var parent_basis: Basis = parent.global_transform.basis.orthonormalized()
	joint.transform = Transform3D(parent_basis, child.global_transform.origin)
	# Aktuelle Beugung des Kindes gegenüber dem Elternteil: Die Limits gelten ab der Pose beim Anlegen, also
	# wird sie abgezogen, damit die absoluten Rig-Bereiche herauskommen.
	var rel: Vector3 = (parent_basis.inverse() * child.global_transform.basis.orthonormalized()).get_euler()
	for axis_name: String in ["x", "y", "z"]:
		joint.set("linear_limit_%s/enabled" % axis_name, true)
	_limit(joint, 0, spec["x"], rel.x)
	_limit(joint, 1, spec["y"], rel.y)
	_limit(joint, 2, spec["z"], rel.z)
	add_child(joint)
	return joint


func _limit(joint: Generic6DOFJoint3D, axis: int, lim: Vector2, rel: float) -> void:
	var lo := lim.x - rel
	var hi := lim.y - rel
	if LIMIT_SIGN < 0.0:
		var swapped := -hi
		hi = -lo
		lo = swapped
	match axis:
		0:
			joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, lo)
			joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, hi)
		1:
			joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, lo)
			joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, hi)
		_:
			joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, lo)
			joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, hi)


## Anstoß nach Trefferart. Kugel: Rumpf und der getroffene Körper (mit Hebelarm, also Drall); Explosion, Auto,
## Einsturz: ein Geschwindigkeitsfeld auf alle Körper. Höchstens 10 m/s = 0,17 m je Tick, dazu CCD.
func _impulse(entry: Dictionary, hit: Dictionary) -> void:
	var kind: String = str(hit.get("kind", "bullet"))
	if kind == "grab":
		return   # gepackt: kein Stoß – der Standardzweig ("bullet") schleuderte sonst mit 1,5 m/s und Drall
	var bodies: Dictionary = entry["bodies"]
	var strength := float(hit.get("strength", 20.0))
	var dir: Vector3 = hit.get("dir", Vector3.FORWARD)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
	flat = flat.normalized()
	if hit.has("velocity"):
		var flight: Vector3 = hit["velocity"]
		for key: String in bodies:
			(bodies[key] as RigidBody3D).linear_velocity = flight
		if kind == "fall":
			_tumble(entry, flat)   # Sturz als Puppe: kein Stoß, nur Überschlag und schlaffe Glieder
			return
	var torso: RigidBody3D = bodies["torso"]
	var field := true
	var v := 3.0
	var d := flat
	match kind:
		"blast", "nuke":
			# steil nach oben, siehe Config.BLAST_LAUNCH_*
			v = clampf(Config.BLAST_LAUNCH_BASE + Config.BLAST_LAUNCH_PER_DAMAGE * strength,
				Config.BLAST_LAUNCH_MIN, Config.BLAST_LAUNCH_MAX)
			d = (flat * Config.BLAST_LAUNCH_FLAT + Vector3.UP * Config.BLAST_LAUNCH_UP).normalized()
		"car":
			v = clampf(0.9 * strength / 5.0, 3.0, 7.0)   # traffic meldet Tempo × HIT_DAMAGE_PER_SPEED (5)
			d = (flat + Vector3.UP * 0.3).normalized()
		"collapse":
			v = 3.5
			d = (flat + Vector3.DOWN * 0.3).normalized()
		_:
			field = false
			v = clampf(1.2 + 0.03 * strength, 1.5, 4.5)
	# Jeder Körper bekommt die Geschwindigkeit v (Impuls = Masse × v, sonst flöge ein 2,5-kg-Arm mit dem
	# Impuls des ganzen Rumpfes davon); bei einer Kugel zusätzlich ein Extra-Stoß mit Hebelarm auf den
	# getroffenen Körper – der reißt dann herum, der Rest folgt.
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		body.apply_central_impulse(d * body.mass * v * _rng.randf_range(0.85, 1.15))
	if not field:
		var point: Vector3 = hit.get("point", torso.global_position)
		var nearest: RigidBody3D = torso
		var best := INF
		for key: String in bodies:
			var body: RigidBody3D = bodies[key]
			var dist := body.global_position.distance_to(point)
			if dist < best:
				best = dist
				nearest = body
		nearest.apply_impulse(d * nearest.mass * v * 0.8, point - nearest.global_position)
	var spin := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized()
	torso.apply_torque_impulse(spin * torso.mass * v * 0.08)


func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_sync(delta)
	_sync_usec = Time.get_ticks_usec() - t0


func _sync(delta: float) -> void:
	_drive_grabs(delta)
	for i in range(_ragdolls.size() - 1, -1, -1):
		var entry: Dictionary = _ragdolls[i]
		var walker = entry["walker"]
		if not is_instance_valid(walker) or not walker.is_inside_tree():
			_ragdolls.remove_at(i)
			_free_entry(entry)
			continue
		# Von außen versetzt (Einsturz-Umsiedlung, Aussteigen): sofort einbacken statt nachzuziehen
		if walker.global_position.distance_to(entry["last_root"]) > 1.5:
			_ragdolls.remove_at(i)
			_bake(entry, "teleport")
			_bake_gibs_of(walker, "teleport")
			continue
		var bodies: Dictionary = entry["bodies"]
		var pivots: Dictionary = entry["pivots"]
		var vmax := 0.0
		var all_sleep := true
		for key: String in bodies:
			var body: RigidBody3D = bodies[key]
			var pivot: Node3D = pivots[key]
			if is_instance_valid(pivot):
				pivot.global_transform = body.global_transform
			vmax = maxf(vmax, body.linear_velocity.length())
			all_sleep = all_sleep and body.sleeping
		var torso: RigidBody3D = bodies["torso"]
		var tt: Transform3D = torso.global_transform
		walker.global_transform = Transform3D(tt.basis, tt.origin - tt.basis.y * (HumanoidBuilder.HIP_Y * float(entry["s"])))
		entry["last_root"] = walker.global_position
		var t: float = float(entry["t"]) + delta
		entry["t"] = t
		entry["still"] = float(entry["still"]) + delta if vmax < Config.RAGDOLL_STILL_SPEED else 0.0
		# Geworfen (release mit throw_vel): ohne Luftwiderstand geflogen, damit der Wurf dort landet, wohin
		# corpse_haul ihn ballistisch gerechnet hat – nach der Landung wieder die übliche Dämpfung.
		if entry.has("flight_until") and t >= float(entry["flight_until"]):
			entry.erase("flight_until")
			for key: String in bodies:
				(bodies[key] as RigidBody3D).linear_damp = Config.RAGDOLL_LINEAR_DAMP
		# Gepackt: weder Schleifspur noch Einbacken (Stillstand, Zeit, "fell" auf der Treppe hinunter) – erst
		# release(), settle() oder ein Ereignis, das ihn dem Agenten wegnimmt (Explosion, Loch, Müllwagen).
		if bool(entry.get("grab", false)):
			continue
		# Anfang einer möglichen Schleifspur – erst, wenn der Rumpf am Boden liegt. Mitten im Flug (Schwarzes Loch,
		# steiler Explosionswurf, geworfene Leiche bis "land_after") gemerkt, zog _bake später einen Blutstreifen
		# quer über die Straße.
		var rel_y := Terrain.above_ground(tt.origin)   # Rumpfhöhe über der Fahrbahn darunter (siehe floor_y)
		# ÜBER EINE KANTE GEKIPPT (Posten über die Brüstung, Explosion auf Dach oder Deck, geworfene Leiche, Tod im Flug ohne Vorhersage):
		# Liegt der Rumpf Config.FALL_RAGDOLL_AFTER unter dem Sterbeort und fällt schnell, ist es ein Sturz – Aufschlag unten mit Blut
		# und Gliedern, die Lache dort, kein Einbacken „fell“ mitten im Fall (das ließ die Leiche neu aus der Ruhe fallen)
		if not entry.has("fall") and float(entry["floor_y"]) - rel_y >= Config.FALL_RAGDOLL_AFTER \
				and torso.linear_velocity.y < -FALL_CATCH_SPEED:
			_catch_fall(entry, walker)
		var falling := entry.has("fall")   # Sturz in den Tod (fall_to_death): Aufschlag suchen, nie mitten im Fall einbacken
		if falling:
			_watch_fall(entry, torso)
		if t >= maxf(0.35, float(entry.get("land_after", 0.0))) and not (entry["contact"] as Vector3).is_finite() \
				and rel_y - float(entry["floor_y"]) < 0.6 * float(entry["s"]) and (not falling or bool(entry.get("landed", false))):
			entry["contact"] = tt.origin
		var reason := ""
		var alive_phase := t < live_time   # noch Physik: Explosionen dürfen sie herumschleudern
		var through := minf(float(entry["floor_y"]), 0.0) - FALL_THROUGH if falling else float(entry["floor_y"]) - 5.0
		if not alive_phase and t >= Config.RAGDOLL_MIN_TIME and float(entry["still"]) >= Config.RAGDOLL_STILL_TIME:
			reason = "still"
		elif not alive_phase and all_sleep and t >= 0.3:
			reason = "sleep"
		elif t >= live_time + Config.RAGDOLL_MAX_TIME:
			reason = "timeout"
		elif rel_y < through:
			reason = "fell"
		if debug and vmax > 15.0 and not falling:   # im Sturz sind 15+ m/s echt (12 m: ~17 m/s)
			print("[GORE] WARN body speed %.1f m/s on %s" % [vmax, walker.name])
		if reason != "":
			_ragdolls.remove_at(i)
			_bake(entry, reason)

	for i in range(_gibs.size() - 1, -1, -1):
		var gib: Dictionary = _gibs[i]
		var walker = gib["walker"]
		var pivot: Node3D = gib["pivot"]
		var body: RigidBody3D = gib["body"]
		if not is_instance_valid(walker) or not is_instance_valid(pivot) or not is_instance_valid(body):
			_gibs.remove_at(i)
			if is_instance_valid(body):
				body.queue_free()
			continue
		if not is_active(walker) and walker.global_position.distance_to(gib["root"]) > 1.5:
			_gibs.remove_at(i)
			_bake_gib(gib, "teleport")
			continue
		gib["root"] = walker.global_position
		pivot.global_transform = body.global_transform
		var t: float = float(gib["t"]) + delta
		gib["t"] = t
		var speed := body.linear_velocity.length()
		gib["still"] = float(gib["still"]) + delta if speed < Config.RAGDOLL_STILL_SPEED else 0.0
		var reason := ""
		if t >= live_time and t > 0.5 and body.sleeping:
			reason = "sleep"
		elif t >= live_time and t >= 0.8 and float(gib["still"]) >= Config.RAGDOLL_STILL_TIME:
			reason = "still"
		elif t >= live_time + Config.GIB_MAX_TIME:
			reason = "timeout"
		if reason != "":
			_gibs.remove_at(i)
			_bake_gib(gib, reason)


## Einbacken: Root auf den Boden unter dem Rumpf, Pivots wieder normale Kinder (die Pose bleibt – Godot
## rechnet die lokale Transformation aus der unveränderten globalen), Gelenke vor den Körpern freigeben.
func _bake(entry: Dictionary, reason: String) -> void:
	var walker = entry["walker"]
	_end_grab(entry)   # Müllwagen, Umsiedlung, settle: der Agent hält danach nichts mehr
	if is_instance_valid(walker):
		var bodies: Dictionary = entry["bodies"]
		var torso: RigidBody3D = bodies.get("torso")
		var torso_at: Vector3 = walker.global_position
		if torso != null and is_instance_valid(torso):
			torso_at = torso.global_position
			# Abgestürzt und unten liegend: Strahl erst knapp über dem Rumpf – Schutt eines Hauses, der NACH dem Aufschlag über die Leiche
			# fiel, hob den Root sonst auf seine Oberkante (gemessen ug_destroy g: 1,11 m über der Straße, der Körper lag unten)
			var lift := 0.3 if entry.has("fall") and bool(entry.get("landed", false)) else 1.0
			var ground := _ground_under(torso_at, float(walker.global_position.y), lift)
			walker.global_position = Vector3(torso_at.x, ground, torso_at.z)
			if entry.has("fall") and not bool(entry.get("landed", false)) and walker.has_meta(FALL_META):
				_tween_fall(walker)   # mitten im Sturz eingebacken (Budget, Zeit, Umsiedlung): weiter fallen, Aufschlag am Ende
			elif reason == "fell":
				_fall_to_floor(walker)
		var pivots: Dictionary = entry["pivots"]
		for key: String in pivots:
			var pivot: Node3D = pivots[key]
			if is_instance_valid(pivot):
				pivot.top_level = false
		if walker.has_meta("ragdoll"):
			walker.remove_meta("ragdoll")
		if entry.has("fall") and bool(entry.get("landed", false)):
			_fall_done(walker)   # unten liegend eingebacken: jetzt die Lache unter dem Rumpf
		# Schleifspur: Der Rumpf ist nach dem Aufschlag noch ein Stück gerutscht
		var contact: Vector3 = entry["contact"]
		if contact.is_finite() and not walker.has_meta("charred") and Marks.blood_amount > 0.0:
			var moved := Vector2(torso_at.x - contact.x, torso_at.z - contact.z).length()
			if moved >= 0.6:
				var y: float = float(walker.global_position.y)
				var streak_from := Vector3(contact.x, y, contact.z)
				var streak_to := Vector3(torso_at.x, y, torso_at.z)
				if reason in STREAK_LATER:
					# Ruckler 2026-11-16: Die Vordach-Probe der Schleifspur (0,3–1 ms) lief im Tick des Einbackens – die
					# Ragdolls einer Explosion backen aber im selben Tick ein, und "budget" fällt ins Bild der nächsten
					# Explosion. Gleiche Spur, ein bis drei Bilder später (_run_jobs).
					_jobs.append([JOB_STREAK, Engine.get_process_frames(), streak_from, streak_to, 0.35])
				else:
					Marks.blood_streak(self, streak_from, streak_to, 0.35)
		if debug:
			print("[GORE] bake %s reason=%s t=%.2f" % [walker.name, reason, float(entry["t"])])
	_free_entry(entry)
	var key := "baked_" + reason
	_stats[key if _stats.has(key) else "baked_other"] += 1


func _free_entry(entry: Dictionary) -> void:
	for joint in entry["joints"]:
		if is_instance_valid(joint):
			(joint as Node).queue_free()
	var bodies: Dictionary = entry["bodies"]
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		if is_instance_valid(body):
			body.queue_free()
	entry["joints"] = []
	entry["bodies"] = {}


## Die Figur verlässt den Baum (Müllwagen, CORPSE_LIMIT): Körper und Gelenke gehen mit, die Pivots sterben
## ohnehin mit der Figur.
func _on_walker_exiting(walker) -> void:
	for i in range(_ragdolls.size() - 1, -1, -1):
		if _ragdolls[i]["walker"] == walker:
			var entry: Dictionary = _ragdolls[i]
			_ragdolls.remove_at(i)
			_free_entry(entry)
	for i in range(_gibs.size() - 1, -1, -1):
		if _gibs[i]["walker"] == walker:
			var body: RigidBody3D = _gibs[i]["body"]
			if is_instance_valid(body):
				body.queue_free()
			_gibs.remove_at(i)


## IM FALL EINGEBACKEN („fell“: Rumpf mehr als 5 m unter seiner Standhöhe – gedacht für „durch die Welt gefallen“, trifft aber auch
## jeden tiefen Sturz): _ground_under sucht nur 6 m tief, mitten im Fall fand es nichts, und die Leiche hing in der Luft (gemessen
## 2026-10-20: gesprengte Brücke S002, Agent 9,3 m über dem Gehweg). Sie fällt nun beschleunigt bis auf das, was darunter liegt
## (tieferes Deck, Dach, Straße) – wie destruction._drop_corpse. Unter dem Gelände (wirklich durch die Welt) bleibt alles wie bisher.
func _fall_to_floor(walker: Node3D) -> void:
	var at := walker.global_position
	var floor_y := Terrain.ground_at(at.x, at.z)
	if at.y - floor_y < 0.05:
		return
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, floor_y - 1.0, at.z),
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y
	var height := at.y - floor_y
	if height < 0.05:
		return
	var tween := create_tween()
	tween.tween_property(walker, "global_position:y", floor_y, sqrt(2.0 * height / 9.8)) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _ground_under(pos: Vector3, fallback_y: float, lift := 1.0) -> float:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * lift, pos + Vector3.DOWN * 6.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else fallback_y


# ==============================================================================
#  STURZ IN DEN TOD (gesprengte Brücke)
# ==============================================================================

## Wer auf einer Brücke steht, die gesprengt wird oder mit einem Haus einstürzt (passages._destroy_bridge), stürzt mit ihr: Der
## tödliche Treffer kommt, wenn das Deck nachgibt (leicht, ohne abgerissene Glieder – passages.FALL_KILL_STRENGTH), die Ragdoll fällt
## von der Deckhöhe GANZ hinunter – kein Einbacken „fell“ mitten im Sturz (das hieß „durch die Welt“, traf aber jeden tiefen Fall:
## gemessen S002, Leiche stand bei 9,5 m still und fiel dann neu aus der Ruhe) – und der AUFSCHLAG unten ist der eigentliche Tod:
## Blutkranz (Marks.blood_burst), bei hartem Aufschlag ein oder zwei abgerissene Glieder (FALL_GIB_SPEED*), die Lache unter der
## Leiche, sobald sie liegt. Ohne Ragdoll (Budget, Entfernung, F10 aus) fällt die liegende Figur beschleunigt (_tween_fall) und
## bekommt am Ende denselben Aufschlag ohne Glieder.
## VOR dem Treffer aufrufen: pool = die Lache legen wir am Ende des Sturzes – dazu "blood_pool" setzen, damit combat._on_walker_died
## (startet beim Tod, wartet nur auf das Einbacken einer Ragdoll) bei einer Leiche ohne Ragdoll keine Lache mitten in die Luft legt.
## Wer schon tot ist (die Explosion auf der Brücke traf ihn), hat seine Lache schon bei combat bestellt: Die wartet auf das Einbacken
## und liegt damit unten richtig. exclude: Körper, die der Bodenstrahl übersehen soll (die fallenden Brückenhälften).
func fall_victim(walker, exclude: Array[RID] = []) -> void:
	if not is_instance_valid(walker):
		return
	if net_puppet and walker.get("is_dead") != true:
		return   # Multiplayer Stufe 3 (2026-11-18): Lebende fallen beim Mitspieler nicht (Lage und Tod kommen vom Host)
	var pool: bool = not walker.has_meta("blood_pool") and walker.get("is_dead") != true
	if pool:
		walker.set_meta("blood_pool", true)
	walker.set_meta(FALL_META, {"pool": pool, "exclude": exclude.duplicate()})


## NACH dem Treffer: fallen lassen. Aktive Ragdoll: nur markieren (_sync sucht den Aufschlag). Eingebackene Leiche auf dem Deck: wieder
## zur Ragdoll, ohne nennenswerten Stoß (kind "fall": nichts reißt ab), sie rutscht mit dem kippenden Deck. Sonst Tween.
func fall_to_death(walker, exclude: Array[RID] = []) -> void:
	if not is_instance_valid(walker) or not (walker is Node3D) or not walker.is_inside_tree():
		return
	if net_puppet and walker.get("is_dead") != true:
		return   # Multiplayer Stufe 3 (2026-11-18): wie fall_victim – nur Tote fallen beim Mitspieler (walker.puppet_die)
	if not walker.has_meta(FALL_META):
		fall_victim(walker, exclude)
	var entry := _entry_of(walker)
	if entry.is_empty() and walker.get("is_dead") == true and not walker.has_meta("ragdoll") and not walker.has_meta("hauled"):
		var hit := {"strength": 0.0, "point": walker.global_position + Vector3.UP, "kind": "fall", "dir": Vector3.ZERO}
		if ragdoll(walker, hit):
			entry = _entry_of(walker)
	if not entry.is_empty():
		entry["fall"] = true
		entry["fall_vy"] = 0.0
		entry.erase("landed")
		return
	_tween_fall(walker)


## Eine Ragdoll, die über eine Kante fällt (_sync), wird zum Sturz wie bei fall_to_death – die Lache bleibt bei combat (die Figur ist tot,
## fall_victim übernimmt sie nicht).
func _catch_fall(entry: Dictionary, walker) -> void:
	if not walker.has_meta(FALL_META):
		fall_victim(walker)
	entry["fall"] = true
	entry["fall_vy"] = 0.0
	entry.erase("landed")
	if debug:
		print("[GORE] fall caught %s %.1f m below where it died" % [walker.name,
			float(entry["floor_y"]) - Terrain.above_ground((entry["bodies"]["torso"] as RigidBody3D).global_position)])


## Doch nicht gestürzt (walker._die_falling, und nichts tötet die Figur): Merker zurück, die Lache gehört wieder combat.
func fall_cancel(walker) -> void:
	if not is_instance_valid(walker) or not walker.has_meta(FALL_META):
		return
	var info: Variant = walker.get_meta(FALL_META)
	walker.remove_meta(FALL_META)
	if info is Dictionary and bool((info as Dictionary).get("pool", false)) and walker.has_meta("blood_pool"):
		walker.remove_meta("blood_pool")


## STURZ ALS PUPPE (siehe FALL_TUMBLE): ein Überschlag als STARRE Drehung um den gemeinsamen Schwerpunkt – jedes Glied bekommt ω × r dazu,
## die Gelenke bleiben dabei ungespannt –, Kopf voran in Flugrichtung flat, etwas Drall um die Hochachse; dazu ein Zufallsschub je Glied
## und Luftwiderstand an Armen und Unterschenkeln bis zum Aufschlag (_watch_fall nimmt ihn zurück). Schwerpunkte der Körper = Kapselmitte
## (CollisionShape bei SEGMENTS.off), wie Jolt sie aus der Form rechnet.
func _tumble(entry: Dictionary, flat: Vector3) -> void:
	var bodies: Dictionary = entry["bodies"]
	var s := float(entry["s"])
	var centers := {}
	var com := Vector3.ZERO
	var mass := 0.0
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		var c: Vector3 = body.global_transform * ((SEGMENTS[key]["off"] as Vector3) * s)
		centers[key] = c
		com += c * body.mass
		mass += body.mass
	com /= maxf(mass, 0.001)
	var omega := Vector3.UP.cross(flat).normalized() * FALL_TUMBLE * _rng.randf_range(0.7, 1.3) \
		+ Vector3.UP * _rng.randf_range(-FALL_TWIST, FALL_TWIST)
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		body.angular_velocity = omega
		body.linear_velocity += omega.cross((centers[key] as Vector3) - com)
		if key != "torso":
			body.linear_velocity += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-1.0, 1.0)) \
				* FALL_LIMB_SPREAD
		if FALL_LIMB_DAMP.has(key):
			body.linear_damp = float(FALL_LIMB_DAMP[key])
	entry["limb_drag"] = true


func _end_limb_drag(entry: Dictionary) -> void:
	if not entry.has("limb_drag"):
		return
	entry.erase("limb_drag")
	var bodies: Dictionary = entry["bodies"]
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		if is_instance_valid(body):
			body.linear_damp = Config.RAGDOLL_LINEAR_DAMP


## Aufschlag einer Absturz-Ragdoll: Der Rumpf fiel schneller als FALL_IMPACT_SPEED und wird schlagartig gebremst, UND unter ihm liegt
## Boden (Straße, Dach, Wagen – nicht eine Brückenhälfte, die noch kippt: dann fällt er gleich weiter, wir messen neu).
func _watch_fall(entry: Dictionary, torso: RigidBody3D) -> void:
	if bool(entry.get("landed", false)):
		return
	var vy := torso.linear_velocity.y
	var top := float(entry.get("fall_vy", 0.0))
	if vy < top:
		entry["fall_vy"] = vy
		return
	if top > -FALL_IMPACT_SPEED or vy <= top * FALL_IMPACT_KEEP:
		return
	var at := torso.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * FALL_IMPACT_PROBE,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var collider: Variant = hit.get("collider")
	if hit.is_empty() or (collider is Node and (collider as Node).has_meta("passage")):
		entry["fall_vy"] = vy   # an Geländer, Wand oder dem kippenden Deck gebremst: weiter beobachten
		return
	entry["landed"] = true
	_end_limb_drag(entry)
	_land(entry["walker"], -top, hit["position"], entry)


## Der Aufschlag (Ragdoll: _watch_fall mit ihrem Eintrag, Tween: am Ende ohne): Tempo merken, Blutkranz, Glieder, ohne Ragdoll gleich
## die Lache. at = Bodenpunkt.
func _land(walker, speed: float, at: Vector3, entry: Dictionary) -> void:
	if not is_instance_valid(walker):
		return
	walker.set_meta(FALL_IMPACT_META, speed)
	var charred: bool = walker.has_meta("charred")
	if not charred and Marks.blood_amount > 0.0 and speed >= FALL_IMPACT_SPEED:
		var k := clampf(speed / FALL_GIB_SPEED, 0.5, 2.0)
		Marks.blood_burst(self, at, 0.5 + 0.45 * k, k, clampf(0.4 + 0.3 * k, 0.5, 1.0))
	if not entry.is_empty() and not charred:
		_impact_gibs(entry, speed, at)
	if debug:
		print("[GORE] fall impact %s at %s speed %.1f m/s ragdoll %s charred %s" % [walker.name, str(at), speed,
			str(not entry.is_empty()), str(charred)])
	if entry.is_empty():
		_fall_done(walker)


## Harter Aufschlag reißt Glieder ab (wie ein Schuss auf die liegende Ragdoll: _detach_segment) – ab FALL_GIB_SPEED eins, ab
## FALL_GIB_SPEED_TWO zwei; Kopf selten, Arm am häufigsten (wie _choose_gibs). F10-Regler dismember_scale wie überall.
func _impact_gibs(entry: Dictionary, speed: float, at: Vector3) -> void:
	if dismember_scale <= 0.0 or speed < FALL_GIB_SPEED / maxf(dismember_scale, 0.01):
		return
	var count := 2 if speed >= FALL_GIB_SPEED_TWO / maxf(dismember_scale, 0.01) else 1
	var bodies: Dictionary = entry["bodies"]
	for i in count:
		var roll := _rng.randf()
		var side := "_l" if _rng.randf() < 0.5 else "_r"
		var key := "head" if roll < 0.12 else ("arm" + side if roll < 0.55 else ("shin" + side if roll < 0.8 else "fore" + side))
		if not bodies.has(key):
			continue
		var body: RigidBody3D = bodies[key]
		if not is_instance_valid(body):
			continue
		var flat := Vector3(body.global_position.x - at.x, 0.0, body.global_position.z - at.z)
		if flat.length_squared() < 0.0001:
			flat = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
		_detach_segment(entry, key, flat.normalized(), body.global_position)


## Fallen ohne Ragdoll: beschleunigt (Erdbeschleunigung) bis auf das, was darunter liegt (Strahl ohne die Brückenhälften aus
## FALL_META), dann der Aufschlag.
func _tween_fall(walker) -> void:
	if not is_instance_valid(walker) or not walker.is_inside_tree():
		return
	var at: Vector3 = walker.global_position
	var floor_y := _floor_below(walker, at)
	var height := at.y - floor_y
	if height < 0.05:
		_land(walker, 0.0, Vector3(at.x, floor_y, at.z), {})
		return
	var time := sqrt(2.0 * height / maxf(_gravity, 0.1))
	var tween := create_tween()
	tween.tween_property(walker, "global_position:y", floor_y, time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_land.bind(walker, _gravity * time, Vector3(at.x, floor_y, at.z), {}))


func _floor_below(walker, at: Vector3) -> float:
	var floor_y := Terrain.ground_at(at.x, at.z)
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, floor_y - 1.0, at.z),
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var info: Variant = walker.get_meta(FALL_META, {})
	if info is Dictionary and (info as Dictionary).get("exclude") is Array:
		var exclude: Array[RID] = []
		exclude.assign((info as Dictionary)["exclude"])
		query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else floor_y


## Sturz zu Ende, die Leiche liegt: Lache (wenn wir sie übernommen haben), Merker weg.
func _fall_done(walker) -> void:
	if not is_instance_valid(walker) or not walker.has_meta(FALL_META):
		return
	var info: Variant = walker.get_meta(FALL_META)
	walker.remove_meta(FALL_META)
	if info is Dictionary and bool((info as Dictionary).get("pool", false)) and not walker.has_meta("charred") \
			and walker.is_inside_tree():
		var at: Vector3 = walker.global_position
		var top: Node3D = null
		if not walker.rig.is_empty():
			top = walker.rig.get("upper") if walker.has_meta("gib_head") else walker.rig.get("head")
		if top != null and is_instance_valid(top) and top.global_position.distance_to(at) < 2.5:
			at = (at + top.global_position) * 0.5   # wie combat._on_walker_died: zwischen Hüfte und Kopf
		Marks.blood_pool(self, walker, Vector3(at.x, _ground_under(at, float(walker.global_position.y), 0.5), at.z))


# ==============================================================================
#  ZERSTÜCKELUNG
# ==============================================================================

## Welche Teile fliegen? Aus der Trefferinfo, NICHT aus dem Verkohlt-Merker: combat._blast verkohlt erst
## nach dem Schaden (und damit nach dieser Entscheidung); Feuertote (kind "fire") und die Atombombe ("nuke")
## werden nie zerteilt. Je stärker über der Schwelle, desto sicherer; Kopf/Arm/Bein nach Trefferhöhe.
func _choose_gibs(walker, hit: Dictionary) -> Array[String]:
	var none: Array[String] = []
	if dismember_scale <= 0.0 or walker.has_meta("charred"):
		return none
	var kind: String = str(hit.get("kind", "bullet"))
	if not kind in ["bullet", "blast", "car", "collapse"]:
		return none
	var scale := maxf(dismember_scale, 0.01)
	var strength := float(hit.get("strength", 0.0))
	var threshold := Config.DISMEMBER_DAMAGE / scale
	if strength < threshold:
		return none
	if kind == "blast" and strength >= Config.GIB_DAMAGE / scale:
		var all: Array[String] = []
		all.assign(FULL_GIB)
		return all
	if _rng.randf() > clampf((strength - threshold) / threshold + 0.35, 0.35, 1.0):
		return none
	var point: Vector3 = hit.get("point", walker.global_position + Vector3.UP)
	var f := (point.y - float(walker.global_position.y)) / maxf(float(walker.body_height), 0.1)
	if kind != "bullet":
		# Explosion, Auto, Einsturz melden immer die Brust: Teil würfeln (Arm am häufigsten, Kopf selten)
		var roll := _rng.randf()
		f = 0.9 if roll < 0.15 else (0.6 if roll < 0.55 else (0.4 if roll < 0.8 else 0.1))
	var side_dot: float = (point - walker.global_position).dot(walker.global_transform.basis.x)
	var side := "_r" if side_dot > 0.05 else ("_l" if side_dot < -0.05 else ("_r" if _rng.randf() < 0.5 else "_l"))
	var one: Array[String] = []
	if f >= 0.80:
		one.append("head")
	elif f >= 0.52:
		one.append("arm" + side)
	elif f >= 0.30:
		one.append("leg" + side)
	else:
		one.append("shin" + side)
	return one


func _gib_pivot(rig: Dictionary, part: String) -> Node3D:
	match part:
		"head":
			return rig.get("head")
		"arm_l":
			return _rig_node(rig, "arms", 0)
		"arm_r":
			return _rig_node(rig, "arms", 1)
		"leg_l":
			return _rig_node(rig, "legs", 0)
		"leg_r":
			return _rig_node(rig, "legs", 1)
		"shin_l":
			return _rig_node(rig, "knees", 0)
		"shin_r":
			return _rig_node(rig, "knees", 1)
		"fore_l":
			return _rig_node(rig, "elbows", 0)
		"fore_r":
			return _rig_node(rig, "elbows", 1)
	return null


static func _gib_kind(part: String) -> String:
	return part.split("_")[0]   # head | arm | fore | leg | shin


static func _joint_name(part: String) -> String:
	match _gib_kind(part):
		"head":
			return "neck"
		"arm":
			return "shoulder"
		"fore":
			return "elbow"
		"leg":
			return "hip"
	return "knee"


## Ein Teil abtrennen: Pivot wird top_level, bekommt seinen eigenen Körper, fliegt in Trefferrichtung weg.
func _gib(walker, part: String, hit: Dictionary, s: float) -> void:
	FigureSkin.release(walker)
	var rig: Dictionary = walker.rig
	var pivot := _gib_pivot(rig, part)
	if pivot == null or pivot.top_level:
		return
	while _gibs.size() >= Config.GIB_MAX_ACTIVE:
		# Das älteste NICHT gehaltene Teil einbacken. Hält ein Schwarzes Loch alle, bleibt dieses Teil dran –
		# ein eingebackenes Teil im Orbit hinge in der Luft oder klebte schief am kreisenden Rumpf.
		var victim := -1
		for i in _gibs.size():
			if not _held(_gibs[i]):
				victim = i
				break
		if victim < 0:
			return
		var oldest: Dictionary = _gibs[victim]
		_gibs.remove_at(victim)
		_bake_gib(oldest, "budget")
	var parent_pivot := pivot.get_parent() as Node3D
	var rest_local: Vector3 = pivot.position   # Gelenkpunkt im Elternteil, VOR top_level (danach = Welt)
	var again := pivot.has_meta("gib")         # liegt schon abgetrennt da: nur neu schleudern
	var xform: Transform3D = pivot.global_transform
	if again:
		xform.origin += Vector3.UP * (0.08 * s)   # aus dem Boden heben, sonst ploppt Jolt
	pivot.top_level = true
	var spec: Dictionary = GIB_BODIES[_gib_kind(part)]
	var body := _spawn_body(xform, spec, s, walker, true)
	var dir: Vector3 = hit.get("dir", Vector3.FORWARD)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
	var scatter := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized()
	# Explosion: Teile fliegen steil hoch (Config.BLAST_LAUNCH_*); Teile haben CCD, 10 m/s sind unkritisch
	var blast: bool = str(hit.get("kind", "")) in ["blast", "nuke"]
	var lift := Config.BLAST_LAUNCH_UP / Config.BLAST_LAUNCH_FLAT if blast else 0.45
	var d := (flat.normalized() * 0.7 + scatter * 0.3 + Vector3.UP * lift).normalized()
	body.apply_central_impulse(d * body.mass * (_rng.randf_range(6.5, Config.BLAST_LAUNCH_MAX) if blast \
		else _rng.randf_range(5.0, 8.0)))
	body.angular_velocity = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() \
		* _rng.randf_range(6.0, 14.0)
	var head := part == "head"
	walker.set_meta("gib", true)
	if again:
		_gibs.append({"walker": walker, "pivot": pivot, "body": body, "t": 0.0, "still": 0.0,
			"root": walker.global_position, "part": part})
		return
	# Stumpfkappen: Körperseite (mit Knochen) am Elternpivot, Teilseite am Pivot selbst
	var radius := _stump_radius(_joint_name(part), walker)
	if parent_pivot != null:
		_cap(parent_pivot, rest_local, radius, true, s)
	_cap(pivot, Vector3(0.0, -0.01 if head else 0.01, 0.0) * s, radius * 1.1, false, s)
	pivot.set_meta("gib", true)
	walker.set_meta("gibbed", true)
	if head:
		walker.set_meta("gib_head", true)
	# Blut: Fontänen an beiden Seiten und ein Spritzer am Schnitt. Beim Voll-Gib übernimmt der Burst.
	# Aufgeschoben (_queue_gib, Ruckler 2026-11-16): Es zählt, ob die Figur beim TREFFER verkohlt war ("gib_wet") – combat._blast
	# verkohlt erst danach, und sofort abgetrennt hätte das Teil noch geblutet.
	var charred: bool = not bool(hit["gib_wet"]) if hit.has("gib_wet") else walker.has_meta("charred")
	if not hit.get("full_gib", false) and not charred and Marks.blood_amount > 0.0:
		var out: Vector3 = xform.basis.y if head else -xform.basis.y   # entlang des Teils, vom Körper weg
		if parent_pivot != null:
			var local_out: Vector3 = parent_pivot.global_transform.basis.orthonormalized().inverse() * out
			Marks.blood_spurt(parent_pivot, rest_local, local_out, 1.4)
		Marks.blood_spurt(pivot, Vector3(0.0, 0.02, 0.0) * s, Vector3.DOWN if head else Vector3.UP, 0.9)
		if not hit.has("gib_wet"):
			walker.set_meta("blood_ms", 0)   # die 150-ms-Drossel von combat._bleed einmal umgehen (aufgeschoben: schon in _queue_gib)
		Marks.blood_hit(self, xform.origin, dir, float(walker.global_position.y) + 0.02, 30.0)
	_gibs.append({"walker": walker, "pivot": pivot, "body": body, "t": 0.0, "still": 0.0,
		"root": walker.global_position, "part": part})


## Voll zerlegt: Blutring, Nebel und Fleischbrocken aus der Brust.
func _full_gib_blood(walker, _hit: Dictionary, s: float) -> void:
	if walker.has_meta("charred") or Marks.blood_amount <= 0.0:
		return
	var chest: Vector3 = walker.global_position + Vector3.UP * (1.1 * s)
	Marks.blood_burst(self, chest, 1.6, 2.0)
	if _props != null and _props.has_method("burst_gore"):
		var count := 6 + int(4.0 * clampf(Marks.blood_amount, 0.0, 2.0))
		_props.burst_gore(chest, count, float(walker.global_position.y))


func _stump_radius(joint_name: String, walker) -> float:
	var female: bool = bool(walker.get("female")) if walker.get("female") != null else false
	return _stump_size(joint_name, female)


## Stumpfradius je Gelenk und Geschlecht. Auch _prewarm rechnet hiermit: derselbe Radius = derselbe Schlüssel im Cache von
## FigureMeshes (Ruckler 2026-11-16).
static func _stump_size(joint_name: String, female: bool) -> float:
	var pair: Array = STUMP_R[joint_name]
	return float(pair[0] if female else pair[1]) + 0.003


## Teil einer Explosionsleiche erst in einem der nächsten Bilder abtrennen (Ruckler 2026-11-16, siehe _run_jobs) – ein Teil
## kostet 0,10 ms (Körper, zwei Kappen, Knochen), mit Fontänen 0,23 ms, und eine Explosion reißt fünf je Zerfetztem ab.
## Aufgeschoben wird nur, was an einem SIMULIERTEN Segment hängt (dessen Pivot ist top_level und folgt seinem Körper: Kopf
## und Arme am Rumpf, Unterschenkel am Oberschenkel): Bis es abreißt, fliegt das Teil starr mit ihm mit. Ein ganzes Bein
## hängt am Root der Figur, und der springt im ersten Physik-Tick auf die Lage des Rumpfs (siehe Kopf) – das Bein spränge
## für diese Bilder mit; es reißt darum sofort ab wie bisher.
## "gib_wet" in der Trefferinfo hält fest, ob die Figur JETZT blutet (combat._blast verkohlt erst nach dem Schaden), und die
## Drossel von combat._bleed fällt schon jetzt, weil _bleed gleich nach dem Treffer läuft – beides wie beim sofortigen Abtrennen.
func _queue_gib(walker, part: String, hit: Dictionary, s: float) -> void:
	var pivot := _gib_pivot(walker.rig, part)
	var holder: Node3D = null
	if pivot != null:
		holder = pivot.get_parent() as Node3D
	if pivot == null or pivot.top_level or holder == null or not holder.top_level:
		_gib(walker, part, hit, s)
		return
	if not hit.has("gib_wet"):
		hit["gib_wet"] = not walker.has_meta("charred")
	if not hit.get("full_gib", false) and bool(hit["gib_wet"]) and Marks.blood_amount > 0.0:
		walker.set_meta("blood_ms", 0)
	_jobs.append([JOB_GIB, Engine.get_process_frames(), walker, part, hit, s])


## AUFGESCHOBENE ARBEIT abarbeiten (Ruckler 2026-11-16, siehe Kopf), in der Reihenfolge des Vormerkens. Nie im Bild des
## Vormerkens: gore läuft im Baum NACH combat, sonst fiele alles doch ins Bild der Explosion. Der erste Posten eines Bilds
## läuft immer, weitere, solange JOB_BUDGET_US nicht verbraucht ist (rund vier Teile oder eine geweckte Leiche je Bild); wer
## JOB_MAX_WAIT Bilder wartet, läuft in jedem Fall – später als drei Bilder kommt nichts. Jeder Posten wird VOR dem Ausführen
## aus der Liste genommen (ein Fehler darin wiederholte sich sonst jedes Bild). Was während des Abarbeitens entsteht
## (Schleifspur einer verdrängten Ragdoll), trägt die laufende Bildnummer und wartet damit bis zum nächsten Bild.
func _run_jobs() -> void:
	var frame := Engine.get_process_frames()
	var t0 := Time.get_ticks_usec()
	var done := 0
	_in_jobs = true
	while not _jobs.is_empty():
		var job: Array = _jobs[0]
		var waited := frame - int(job[1])
		if waited <= 0:
			break
		if done > 0 and waited < JOB_MAX_WAIT and Time.get_ticks_usec() - t0 >= JOB_BUDGET_US:
			break
		_jobs.pop_front()
		done += 1
		match int(job[0]):
			JOB_GIB:
				var walker = job[2]
				if is_instance_valid(walker) and walker.is_inside_tree() and not walker.rig.is_empty():
					_gib(walker, job[3], job[4], float(job[5]))
			JOB_WAKE:
				var corpse = job[2]
				if is_instance_valid(corpse) and not is_active(corpse) and not corpse.rig.is_empty():
					ragdoll(corpse, job[3])
			JOB_STREAK:
				Marks.blood_streak(self, job[2], job[3], float(job[4]))
	_in_jobs = false


## Fleischkappe (und Knochenstumpf) als Kind eines Pivots. Eine Fläche je Mesh, geteilte Materialien, keine
## Schatten (vision_modes markiert nur Schattenwerfer – so bleiben die Kappen in jedem Modus gleich).
func _cap(holder: Node3D, local_pos: Vector3, radius: float, with_bone: bool, s: float) -> void:
	var cap := MeshInstance3D.new()
	cap.mesh = FigureMeshes.stump(radius)
	cap.material_override = _flesh
	cap.position = local_pos
	cap.scale = Vector3.ONE * s
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	holder.add_child(cap)
	if with_bone:
		var bone := MeshInstance3D.new()
		bone.mesh = FigureMeshes.bone(radius)
		bone.material_override = _bone
		bone.position = local_pos
		bone.scale = Vector3.ONE * s
		bone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		holder.add_child(bone)


## Teil liegt: Pivot wieder normales Kind, Körper weg, kleine Lache darunter.
## pin: Das Teil bleibt top_level an seinem Platz liegen, statt Kind der Leiche zu werden – bei einer gezogenen
## Leiche (sonst hinge der abgetrennte Arm starr in seinem Abstand am weggezogenen Rumpf) und beim Versenken
## (settle: der Root sinkt, das Teil am Ufer nicht mit). quiet: keine Lache.
func _bake_gib(gib: Dictionary, reason: String, pin := false, quiet := false) -> void:
	var walker = gib["walker"]
	var pivot: Node3D = gib["pivot"]
	var body: RigidBody3D = gib["body"]
	if is_instance_valid(pivot):
		pivot.top_level = pin or (is_instance_valid(walker) and walker.has_meta("hauled"))
		if is_instance_valid(body) and is_instance_valid(walker) and not walker.has_meta("charred") \
				and Marks.blood_amount > 0.0 and reason != "budget" and not quiet:
			var at: Vector3 = body.global_position
			var ground := _ground_under(at, at.y - 0.1)
			var size: Vector2 = Vector2(0.7, 1.0) if gib["part"] == "head" else Config.BLOOD_GIB_POOL_SIZE
			Marks.blood_pool(self, null, Vector3(at.x, ground, at.z), size, 3.0)
	if is_instance_valid(body):
		body.queue_free()
	if is_instance_valid(walker) and walker.has_meta("gib"):
		var more := false
		for other in _gibs:
			if other["walker"] == walker and other != gib:
				more = true
				break
		if not more:
			walker.remove_meta("gib")


func _bake_gibs_of(walker, reason: String, pin := false, quiet := false) -> void:
	for i in range(_gibs.size() - 1, -1, -1):
		if _gibs[i]["walker"] == walker:
			var gib: Dictionary = _gibs[i]
			_gibs.remove_at(i)
			_bake_gib(gib, reason, pin, quiet)


# ==============================================================================
#  EXPLOSIONEN
# ==============================================================================

## Eine Explosion (combat._blast, Minen) stößt alle simulierten Körper im Umkreis an und weckt liegende Leichen
## (eingebackene Ragdolls, klassisch Gefallene, verkohlte) wieder als Ragdoll – bis zum Budget. Der Stoß
## fällt nach außen ab wie bei den Lebenden (1 − 0,6·d/r); strength ist der Explosionsschaden.
func blast(pos: Vector3, radius: float, strength: float, nuke := false) -> void:
	if not enabled:
		return
	# FRISCHE Ragdolls und Teile (t < BLAST_FRESH) auslassen: Sie sind in DIESER Explosion entstanden und haben
	# ihren Stoß schon in _impulse/_gib bekommen. Seit die Druckwelle steil nach oben wirft, addierte sich der
	# doppelte Stoß auf ~19 m/s – gemessen stieg ein Rumpf 8,6 m statt ~2,4 m hoch.
	for entry in _ragdolls:
		if float(entry["t"]) < BLAST_FRESH:
			continue
		var bodies: Dictionary = entry["bodies"]
		if _push_bodies(bodies.values(), pos, radius, strength):
			entry["still"] = 0.0
			_end_grab(entry)   # die Druckwelle reißt die gezogene Leiche aus der Hand (is_grabbed → false)
	for gib in _gibs:
		if float(gib["t"]) < BLAST_FRESH:
			continue
		if _push_bodies([gib["body"]], pos, radius, strength):
			gib["still"] = 0.0
	_push_bodies(_drop_bodies(), pos, radius, strength)
	var candidates: Array = []
	if _crowd != null:
		candidates.append_array(_crowd.corpses)
	if _squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if agent.is_dead:
				candidates.append(agent)
	if debug:
		print("[GORE] blast at %s r=%.1f strength=%.0f candidates=%d crowd=%s" % [str(pos), radius, strength, candidates.size(), str(_crowd != null)])
	var reach := radius * 1.3   # Leichen fliegen auch noch am Rand der Druckwelle
	for walker in candidates:
		if not is_instance_valid(walker) or is_active(walker) or walker.rig.is_empty():
			continue
		var d: float = walker.global_position.distance_to(pos)
		if debug:
			print("[GORE] corpse %s d=%.1f" % [walker.name, d])
		if d > reach:
			continue
		var falloff := 1.0 - 0.6 * d / reach
		if strength * falloff < Config.THROW_MIN_DAMAGE:
			continue
		if debug:
			print("[GORE] wake %s d=%.1f may=%s visible=%s mode=%d" % [walker.name, d, str(_may_simulate(walker)), str(walker.visible), walker.process_mode])
		var push: Vector3 = walker.global_position - pos
		push.y = 0.0
		if push.length_squared() < 0.01:
			push = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
		var hit := {"strength": strength * falloff, "point": walker.global_position + Vector3.UP * 0.5,
			"kind": "nuke" if nuke else "blast", "dir": push.normalized(), "ms": Time.get_ticks_msec()}
		# Ruckler 2026-11-16: Geweckte Leichen werden nacheinander in den nächsten Bildern wieder Ragdoll (_run_jobs; eine kostet
		# 0,5–1 ms) – sie liegen bis dahin still wie zuvor. Stoß, Budget und Prüfungen (_may_simulate) wie bisher, nur dann.
		_jobs.append([JOB_WAKE, Engine.get_process_frames(), walker, hit])


## Stoß auf simulierte Körper im Umkreis. Liefert, ob einer getroffen wurde.
func _push_bodies(bodies: Array, pos: Vector3, radius: float, strength: float) -> bool:
	var any := false
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var rb := body as RigidBody3D
		var d: float = rb.global_position.distance_to(pos)
		if d > radius * 1.3:
			continue
		var falloff := 1.0 - 0.6 * clampf(d / (radius * 1.3), 0.0, 1.0)
		# steil nach oben wie beim ersten Anstoß (_impulse), am Rand der Druckwelle etwas schwächer
		var v := clampf(Config.BLAST_LAUNCH_BASE + Config.BLAST_LAUNCH_PER_DAMAGE * strength * falloff,
			3.0, Config.BLAST_LAUNCH_MAX)
		var out: Vector3 = rb.global_position - pos
		out.y = 0.0
		if out.length_squared() < 0.01:
			out = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
		var dir := (out.normalized() * Config.BLAST_LAUNCH_FLAT + Vector3.UP * Config.BLAST_LAUNCH_UP).normalized()
		rb.sleeping = false
		rb.apply_central_impulse(dir * rb.mass * v * _rng.randf_range(0.85, 1.15))
		any = true
	return any


## SCHWARZES LOCH (Graviton Gun, combat/black_holes.gd): simulierte Körper im Umkreis, je Ragdoll EINE Gruppe mit
## allen Segmenten, je Teil eine. Liefert [{"key": Walker bzw. Körper, "bodies": [RigidBody3D]}]. Ihre Uhr wird
## dabei angehalten (t höchstens PULL_HOLD_T, still 0): Im Orbit kämen sie sonst nach live_time +
## RAGDOLL_MAX_TIME ins Einbacken und erstarrten. PULL_HOLD_T liegt über 0,6 s, damit das Budget sie trotzdem
## verdrängen darf. Liegende Leichen im Umkreis werden (höchstens wake_max je Aufruf) wieder Ragdoll, zur Mitte hin.
## GEHALTEN (held_ms): Das Budget (_reserve_slot, _gib) verdrängt Gehaltenes nicht – sonst würde eine kreisende
## Ragdoll mitten in der Luft eingebacken und hinge dort, bis der Müllwagen kommt. Die Schleifspur beginnt erst,
## wenn der Körper wieder am Boden liegt (contact, siehe _sync), nicht an einem Punkt im Orbit.
## y_min/y_max: nur Körper in diesem Höhenband (ein Loch auf dem Dach holt keine Leichen von der Straße durch die
## Fassade).
const PULL_HOLD_T := 1.0
const HOLD_MS := 1500   # so lange nach dem letzten Halten gilt ein Körper noch als gehalten (Kollaps, Auswurf)

func pull_groups(center: Vector3, radius: float, wake_max: int, y_min := -INF, y_max := INF) -> Array:
	var groups: Array = []
	if not enabled:
		return groups
	var now := Time.get_ticks_msec()
	for entry in _ragdolls:
		var bodies: Dictionary = entry["bodies"]
		var torso = bodies.get("torso")
		if torso == null or not is_instance_valid(torso):
			continue
		var at: Vector3 = (torso as RigidBody3D).global_position
		if at.y < y_min or at.y > y_max or at.distance_to(center) > radius:
			continue
		_end_grab(entry)   # das Loch gewinnt gegen die Hand: Seil und Sog zögen sonst gegeneinander
		entry["t"] = minf(float(entry["t"]), PULL_HOLD_T)
		entry["still"] = 0.0
		entry["held_ms"] = now
		entry["contact"] = Vector3.INF
		groups.append({"key": entry["walker"], "bodies": bodies.values()})
	for gib in _gibs:
		var body: RigidBody3D = gib["body"]
		if not is_instance_valid(body):
			continue
		var at := body.global_position
		if at.y < y_min or at.y > y_max or at.distance_to(center) > radius:
			continue
		gib["t"] = minf(float(gib["t"]), PULL_HOLD_T)
		gib["still"] = 0.0
		gib["held_ms"] = now
		groups.append({"key": body, "bodies": [body]})
	var woke := 0
	for walker in _corpses():
		if woke >= wake_max or _ragdolls.size() >= max_active:
			break   # Budget voll: keine gehaltene Ragdoll für eine neue opfern
		if is_active(walker) or walker.rig.is_empty():
			continue
		var feet: Vector3 = walker.global_position
		if feet.y < y_min or feet.y > y_max:
			continue
		var to: Vector3 = center - feet
		if to.length() > radius:
			continue
		to.y = 0.0
		var hit := {"strength": 40.0, "point": walker.global_position + Vector3.UP * 0.5, "kind": "blast",
			"dir": to.normalized() if to.length_squared() > 0.01 else Vector3.FORWARD, "ms": Time.get_ticks_msec()}
		if ragdoll(walker, hit):
			woke += 1
	return groups


static func _held(entry: Dictionary) -> bool:
	if bool(entry.get("grab", false)):
		return true   # gepackt: nie verdrängen, nie einbacken (siehe _reserve_slot)
	return entry.has("held_ms") and Time.get_ticks_msec() - int(entry["held_ms"]) < HOLD_MS


# ==============================================================================
#  GEPACKTE LEICHEN (Ziehen und Werfen, combat/corpse_haul.gd)
# ==============================================================================

## Leiche packen (Nutzer: "Ragdoll wieder hier anwenden"): aufwecken, Merker "hauled", abgetrennte Teile an ihrem
## Platz feststecken, wieder zur Ragdoll machen – Art "grab": KEIN Stoß, keine Teile neu geschleudert – und als
## gepackt halten (nie verdrängt, nie eingebacken). Auch eine längst eingebackene oder nie simulierte Leiche
## (Zusammensacken) wird so wieder schlaff. true = es gibt jetzt eine gepackte, simulierende Ragdoll, und
## corpse_haul ruft jeden Physik-Tick set_grab_anchor. false = gore kann sie nicht simulieren (F10 aus, weiter als
## RAGDOLL_RANGE, versteckte Etage, alle Plätze gepackt): Der Aufrufer schiebt dann den Root selbst (Ersatzweg)
## und ruft am Ende trotzdem release(), damit der Merker "hauled" verschwindet.
func grab(walker) -> bool:
	if not is_instance_valid(walker) or not walker.is_inside_tree() or walker.rig.is_empty():
		return false
	walker.set_meta("hauled", true)
	if walker.has_method("wake"):
		walker.wake(GRAB_WAKE)   # ruhend (PROCESS_MODE_DISABLED) lehnte _may_simulate die Ragdoll ab
	_pin_severed(walker)
	var entry := _entry_of(walker)
	if entry.is_empty():
		var hit := {"kind": "grab", "strength": 0.0, "dir": Vector3.FORWARD, "point": walker.global_position,
			"ms": Time.get_ticks_msec()}
		if not ragdoll(walker, hit):
			return false
		entry = _entry_of(walker)
		if entry.is_empty():
			return false
	entry["grab"] = true
	entry["anchor"] = Vector3.INF
	entry["anchor_vel"] = Vector3.ZERO
	entry["anchor_frame"] = -1000
	entry["t"] = minf(float(entry["t"]), PULL_HOLD_T)
	entry["still"] = 0.0
	entry["contact"] = Vector3.INF
	entry["held_ms"] = Time.get_ticks_msec()
	entry.erase("land_after")
	var bodies: Dictionary = entry["bodies"]
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		if is_instance_valid(body):
			body.sleeping = false
			if entry.has("flight_until"):
				body.linear_damp = Config.RAGDOLL_LINEAR_DAMP   # mitten im Wurf wieder gepackt
	entry.erase("flight_until")
	if debug:
		print("[GORE] grab %s bodies=%d" % [walker.name, bodies.size()])
	return true


## Ankerpunkt dieses Physik-Ticks: wo der Kragen hängen soll – bei corpse_haul das Seilende 0,35 m hinter der Hand
## (point) – und sein Tempo (vel, Vorsteuerung). Der Kragen wird bis auf GRAB_SLACK dorthin gezogen. Bleibt der
## Aufruf GRAB_STALE_TICKS aus, hängt der Körper schlaff.
func set_grab_anchor(walker, point: Vector3, vel: Vector3) -> void:
	var entry := _entry_of(walker)
	if entry.is_empty() or not bool(entry.get("grab", false)):
		return
	entry["anchor"] = point
	entry["anchor_vel"] = vel
	entry["anchor_frame"] = Engine.get_physics_frames()


## Loslassen (Einstieg: release(walker, throw_vel), siehe oben). Ohne throw_vel fällt der Körper, wo er hängt,
## und wird eingebacken, sobald er liegt. Mit throw_vel fliegen ALLE Körper mit genau dieser Geschwindigkeit
## (corpse_haul rechnet die Wurfparabel mit g = 9,8 × 1,5), ohne Luftwiderstand bis zur Landung, mit leichtem
## Überschlag; danach volle Physik bis zum Liegen (t = 0). drop: wie tief der Rumpf bis zur Landung fällt (corpse_haul:
## bis zum Ziel, negativ = hinauf) – daraus die Flugzeit ohne Dämpfung. Hat eine Explosion oder ein Schwarzes Loch ihn schon
## weggerissen, bleibt dessen Flug unangetastet. Der Merker "hauled" geht in jedem Fall weg (auch im Ersatzweg).
func let_go(walker, throw_vel := Vector3.ZERO, drop := GRAB_THROW_DROP) -> void:
	if not is_instance_valid(walker):
		return
	if walker.has_meta("hauled"):
		walker.remove_meta("hauled")
	var entry := _entry_of(walker)
	if entry.is_empty() or not bool(entry.get("grab", false)):
		return
	_end_grab(entry)
	var bodies: Dictionary = entry["bodies"]
	var torso = bodies.get("torso")
	if torso == null or not is_instance_valid(torso):
		return
	var at: Vector3 = (torso as RigidBody3D).global_position
	# Standhöhe neu messen: Wer eine Leiche die Treppe hinuntergezogen hat, ließe sie sonst als "durch die Welt
	# gefallen" (floor_y vom Sterbeort, ein Stockwerk höher) sofort einbacken.
	entry["floor_y"] = Terrain.above_ground(Vector3(at.x, _ground_under(at, at.y - 0.3), at.z))
	entry["still"] = 0.0
	entry["contact"] = Vector3.INF
	entry["held_ms"] = Time.get_ticks_msec()
	if throw_vel.length_squared() < 0.0001:
		entry["t"] = maxf(float(entry["t"]), live_time)   # fallen lassen: einbacken, sobald er liegt
		for key: String in bodies:
			var body: RigidBody3D = bodies[key]
			if is_instance_valid(body):
				body.sleeping = false
		return
	for key: String in bodies:
		var body: RigidBody3D = bodies[key]
		if not is_instance_valid(body):
			continue
		body.linear_velocity = throw_vel
		body.angular_velocity = Vector3.ZERO
		body.linear_damp = 0.0
		body.sleeping = false
	# Überschlag um die Querachse zur Wurfrichtung, ein wenig Drehung um die Hochachse
	var spin_axis := Vector3.UP.cross(Vector3(throw_vel.x, 0.0, throw_vel.z))
	spin_axis = spin_axis.normalized() if spin_axis.length_squared() > 0.0001 else Vector3.RIGHT
	var spin := GRAB_THROW_SPIN * _rng.randf_range(0.6, 1.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var torso_body := torso as RigidBody3D
	torso_body.angular_velocity = spin_axis * spin + Vector3.UP * _rng.randf_range(-0.6, 0.6)
	torso_body.continuous_cd = ccd   # bis ~8 m/s: der Rumpf soll nicht durch eine dünne Wand tunneln
	# Flugzeit bis drop unter dem Abwurf: erst danach beginnt eine Schleifspur, dann wieder Dämpfung
	var g := _gravity * Config.RAGDOLL_GRAVITY_SCALE
	var vy := throw_vel.y
	var flight := (vy + sqrt(maxf(vy * vy + 2.0 * g * drop, 0.0))) / maxf(g, 0.1)
	entry["t"] = 0.0
	entry["land_after"] = clampf(flight, 0.35, 2.0)
	entry["flight_until"] = clampf(flight, 0.2, 2.0)
	if debug:
		print("[GORE] throw %s v=%s flight=%.2f s" % [walker.name, str(throw_vel), flight])


## Gilt die Leiche noch als gepackt? false, sobald Explosion, Schwarzes Loch, Müllwagen, Umsiedlung (teleport)
## oder settle sie genommen haben – corpse_haul lässt dann los. Im Ersatzweg (grab() lieferte false) immer false.
func is_grabbed(walker) -> bool:
	if not is_instance_valid(walker) or not walker.has_meta("hauled"):
		return false
	var entry := _entry_of(walker)
	return not entry.is_empty() and bool(entry.get("grab", false))


## Körpermitte für Wasserprüfung und Mauszeiger: Hüftpunkt des Rumpfkörpers (simulierend), sonst des Rumpf-Pivots
## (eingebacken oder zusammengesackt), sonst knapp über dem Root.
func body_center(walker) -> Vector3:
	if not is_instance_valid(walker):
		return Vector3.ZERO
	return _torso_frame(walker).origin


## Kragenpunkt (Welt), an dem das Seil hängt – für die Leine in corpse_haul und den Ersatzweg ohne Ragdoll.
func grip_point(walker) -> Vector3:
	if not is_instance_valid(walker):
		return Vector3.ZERO
	var frame := _torso_frame(walker)
	var s: float = float(walker.body_height) / 1.8 if walker.get("body_height") != null else 1.0
	return frame.origin + frame.basis.y.normalized() * (GRAB_GRIP_Y * s)


## Jetzt einbacken (Versenken im Wasser): Ragdoll und fliegende Teile erstarren auf der Stelle. quiet = ohne
## Schleifspur und ohne Lachen unter den Teilen; Teile bleiben top_level liegen, wenn der Root danach absinkt.
func settle(walker, quiet := true) -> void:
	if not is_instance_valid(walker):
		return
	for i in range(_ragdolls.size() - 1, -1, -1):
		var entry: Dictionary = _ragdolls[i]
		if entry["walker"] == walker:
			_ragdolls.remove_at(i)
			if quiet:
				entry["contact"] = Vector3.INF
			_bake(entry, "settle")
	_bake_gibs_of(walker, "settle", true, quiet)


func _entry_of(walker) -> Dictionary:
	if not is_instance_valid(walker):
		return {}
	for entry in _ragdolls:
		if entry["walker"] == walker:
			return entry
	return {}


## Rumpf-Rahmen (Ursprung = Hüftpivot, basis.y = Rumpfachse): simulierender Körper, sonst Pivot, sonst Root.
func _torso_frame(walker) -> Transform3D:
	if walker.has_meta("ragdoll"):
		var entry := _entry_of(walker)
		if not entry.is_empty():
			var torso = (entry["bodies"] as Dictionary).get("torso")
			if torso != null and is_instance_valid(torso):
				return (torso as RigidBody3D).global_transform
	var rig: Dictionary = walker.rig
	var upper = rig.get("upper")
	if upper != null and is_instance_valid(upper):
		return (upper as Node3D).global_transform
	return Transform3D(walker.global_transform.basis, walker.global_position + Vector3.UP * 0.3)


## Die Hand ist weg (release, Explosion, Loch, Einbacken): Griff und Anker löschen, Merker "hauled" weg.
func _end_grab(entry: Dictionary) -> void:
	if not bool(entry.get("grab", false)):
		return
	entry.erase("grab")
	entry.erase("anchor")
	entry.erase("anchor_vel")
	entry.erase("anchor_frame")
	var walker = entry["walker"]
	if is_instance_valid(walker) and walker.has_meta("hauled"):
		walker.remove_meta("hauled")


## Abgetrennte, liegende Teile (eingebackene Gibs, normale Kinder ihres Elternpivots) an ihrem Platz feststecken:
## Sonst hinge der abgeschossene Arm starr in seinem Abstand am weggezogenen Rumpf. top_level behält die
## Welt-Lage; shoot() und _gib() lassen festgesteckte Teile aus, der Müllwagen findet sie an ihrem Platz (clear_around).
func _pin_severed(walker) -> void:
	var rig: Dictionary = walker.rig
	for part: String in ALL_PARTS:
		var pivot := _gib_pivot(rig, part)
		if pivot != null and pivot.has_meta("gib") and not pivot.top_level:
			pivot.top_level = true


## Je Physik-Tick (Anfang von _sync): gepackte Ragdolls am Leben halten und den Rumpf am Seil zur Hand ziehen.
## Nur der Rumpf wird gesteuert – ein 1,8-kg-Unterarm mit Geschwindigkeitsvorgabe risse an den Gelenken; die
## Glieder schleifen über die Gelenke schlaff hinterher.
func _drive_grabs(delta: float) -> void:
	var frame := Engine.get_physics_frames()
	var now := Time.get_ticks_msec()
	for entry in _ragdolls:
		if not bool(entry.get("grab", false)):
			continue
		entry["t"] = minf(float(entry["t"]), PULL_HOLD_T)
		entry["still"] = 0.0
		entry["held_ms"] = now
		entry["contact"] = Vector3.INF
		if frame - int(entry.get("anchor_frame", -1000)) > GRAB_STALE_TICKS:
			continue
		var anchor: Vector3 = entry["anchor"]
		var torso = (entry["bodies"] as Dictionary).get("torso")
		if not anchor.is_finite() or torso == null or not is_instance_valid(torso):
			continue
		_pull_collar(torso as RigidBody3D, float(entry["s"]), anchor, entry["anchor_vel"], delta)


## Seil an den Kragen, wie die Geschwindigkeitssteuerung des Schwarzen Lochs (black_holes._steer_bodies), aber
## als EINSEITIGE Bindung am Kragenpunkt: Entfernt sich der Kragen weiter als GRAB_SLACK vom Anker, bekommt der
## Rumpf genau den Impuls am Kragen, der das verhindert (mit Hebelarm – der Rumpf schwenkt so von selbst hinter
## die Hand, die Hüfte schleift). Die Schwerkraft dieses Ticks ist schon eingerechnet (das Seil trägt den
## Oberkörper), Tempo höchstens GRAB_MAX_SPEED. Dazu eine weiche Drehung, die die Rumpfachse zum Anker richtet.
## Ist das Seil schlaff, bleibt der Körper unangetastet und darf einschlafen.
func _pull_collar(torso: RigidBody3D, s: float, anchor: Vector3, anchor_vel: Vector3, delta: float) -> void:
	var tt := torso.global_transform
	var b := tt.basis.orthonormalized()
	var axis := b.y
	var grip := tt.origin + axis * (GRAB_GRIP_Y * s)
	var to := anchor - grip
	var dist := to.length()
	if dist < 0.005:
		return   # Kragen sitzt am Anker
	var gap := dist - GRAB_SLACK
	var v := torso.linear_velocity
	var w := torso.angular_velocity
	var w_before := w
	# 1) Drehen: Rumpfachse (Hüfte → Kragen) zum Anker, nur quer zur Achse – das Rollen um sie bleibt frei
	var at_hand := anchor - tt.origin
	if at_hand.length_squared() > 0.0001:
		var roll := axis * w.dot(axis)
		var swing := (w - roll).lerp(axis.cross(at_hand.normalized()) * GRAB_TURN, minf(1.0, GRAB_TURN_GAIN * delta))
		w = roll + swing
	# 2) Seil: Kragentempo relativ zur Hand nach diesem Tick (samt Schwerkraft) entlang n = von der Hand weg.
	#    Erlaubt ist Entfernen nur bis zur Seillänge; ein Überstand wird weich (GRAB_BETA) aufgeholt.
	var n := -to / dist
	var r := axis * ((GRAB_GRIP_Y - GRAB_COM_Y) * s)   # Schwerpunkt → Kragen
	var fall := Vector3.DOWN * (_gravity * torso.gravity_scale * delta)
	var away := (v + w.cross(r) + fall - anchor_vel).dot(n)
	var allowed := -minf(GRAB_BETA * gap / delta, GRAB_CATCH_UP) if gap > 0.0 else -gap / delta
	var pulled := false
	if away > allowed:
		# Impuls J = −n·λ am Kragen: Δv = J/m, Δω = I⁻¹·(r × J). Trägheit der Rumpfkapsel als Zylinder genähert
		# (die angehängten Glieder machen ihn träger – der Rest wird in den Folgeticks aufgeholt).
		var m := maxf(torso.mass, 0.1)
		var rad := float(SEGMENTS["torso"]["r"]) * s
		var h := float(SEGMENTS["torso"]["h"]) * s
		var inv_ax := 1.0 / maxf(0.5 * m * rad * rad, 0.0001)
		var inv_perp := 1.0 / maxf(m * (3.0 * rad * rad + h * h) / 12.0, 0.0001)
		var rn := r.cross(n)
		var wn := b.x * (b.x.dot(rn) * inv_perp) + b.y * (b.y.dot(rn) * inv_ax) + b.z * (b.z.dot(rn) * inv_perp)
		var k := 1.0 / m + rn.dot(wn)
		var lam := minf(away - allowed, GRAB_MAX_DV) / k
		v -= n * (lam / m)
		w -= wn * lam
		pulled = true
	if v.length() > GRAB_MAX_SPEED:
		v = v.limit_length(GRAB_MAX_SPEED)
		pulled = true
	if not pulled and (w - w_before).length_squared() < 0.0001:
		return   # ruhig hängend und nichts zu korrigieren: darf einschlafen
	torso.linear_velocity = v
	torso.angular_velocity = w
	torso.sleeping = false


# ==============================================================================
#  SCHÜSSE AUF LEICHEN
# ==============================================================================

## Ein Schuss (combat: Kugel, Laser, Graviton) prüft, ob er auf dem Weg bis max_dist eine Ragdoll, ein Teil
## oder eine liegende Leiche streift. Die Kugel fliegt trotzdem weiter (Leichen blockieren keinen Schuss auf
## den Gegner dahinter) – aber der Getroffene bekommt den Stoß, blutet und verliert ab DISMEMBER_DAMAGE das
## getroffene Teil. Eingebackene Leichen werden dafür wieder zur Ragdoll. Liefert, ob etwas getroffen wurde.
func shoot(from: Vector3, dir: Vector3, max_dist: float, damage: float) -> bool:
	if not enabled or max_dist <= 0.0:
		return false
	var best_t := max_dist
	var best := {}
	for entry in _ragdolls:
		var bodies: Dictionary = entry["bodies"]
		for key: String in bodies:
			var body: RigidBody3D = bodies[key]
			var t := _ray_hit(from, dir, body.global_position, 0.32, best_t)
			if t >= 0.0:
				best_t = t
				best = {"what": "segment", "entry": entry, "key": key, "body": body}
	for gib in _gibs:
		var body: RigidBody3D = gib["body"]
		if not is_instance_valid(body):
			continue
		var t := _ray_hit(from, dir, body.global_position, 0.28, best_t)
		if t >= 0.0:
			best_t = t
			best = {"what": "gib", "gib": gib}
	for body in _drop_bodies():
		var t := _ray_hit(from, dir, (body as RigidBody3D).global_position, 0.35, best_t)
		if t >= 0.0:
			best_t = t
			best = {"what": "drop", "body": body}
	# VORAUSWAHL (Messung 2026-10-21: gore.shoot kostete je NPC-Schuss 0,3–0,8 ms, weil JEDE Leiche der Stadt mit 9 Teilen
	# geprüft wurde – global_position je Teil zieht die Transformationen nach): Eine Leiche, deren Wurzel weiter als
	# CORPSE_REACH von der Schussstrecke liegt, kann von keinem ihrer Teile getroffen werden (alle Teile hängen ≤ 2 m an
	# der Wurzel, größter Trefferradius 0,55 m). Gleiche Treffer, gleiches Bild – nur ohne die Arbeit für ferne Leichen.
	var corpse_list: Array = _crowd.corpses if _crowd != null else []
	var agents: Array = Squads.all_agents() if _squad != null else []   # Multiplayer Stufe 0: Agenten aller Trupps
	for k in corpse_list.size() + agents.size():
		var walker = corpse_list[k] if k < corpse_list.size() else agents[k - corpse_list.size()]
		if not is_instance_valid(walker) or (k >= corpse_list.size() and not walker.is_dead):
			continue
		var root: Vector3 = walker.global_position
		var along := clampf((root - from).dot(dir), 0.0, best_t)
		if (from + dir * along).distance_squared_to(root) > CORPSE_REACH * CORPSE_REACH:
			continue
		if is_active(walker) or walker.rig.is_empty():
			continue
		var upper: Node3D = walker.rig.get("upper")
		if upper != null:
			var t := _ray_hit(from, dir, upper.global_position + Vector3.UP * 0.1, 0.55, best_t)
			if t >= 0.0:
				best_t = t
				best = {"what": "corpse", "walker": walker}
		for part: String in ALL_PARTS:
			var pivot := _gib_pivot(walker.rig, part)
			if pivot == null or not pivot.has_meta("gib") or pivot.top_level:
				continue
			var t := _ray_hit(from, dir, pivot.global_position, 0.3, best_t)
			if t >= 0.0:
				best_t = t
				best = {"what": "part", "walker": walker, "part": part}
	if best.is_empty():
		return false
	var point := from + dir * best_t
	var hit := {"strength": damage, "point": point, "kind": "bullet", "dir": dir, "ms": Time.get_ticks_msec()}
	match best["what"]:
		"segment":
			var entry: Dictionary = best["entry"]
			var body: RigidBody3D = best["body"]
			var key: String = best["key"]
			var walker = entry["walker"]
			_kick(body, dir, damage, point)
			entry["still"] = 0.0
			if is_instance_valid(walker) and not walker.has_meta("charred") and Marks.blood_amount > 0.0:
				Marks.blood_hit(self, point, dir, float(walker.global_position.y) + 0.02, maxf(damage, 5.0))
			if SEGMENT_PART.has(key) and _wants_part(damage):
				_detach_segment(entry, key, dir, point)
		"gib":
			var gib: Dictionary = best["gib"]
			_kick(gib["body"], dir, damage, point)
			gib["still"] = 0.0
		"drop":
			_kick(best["body"], dir, damage, point)
		"corpse":
			ragdoll(best["walker"], hit)
		"part":
			var walker = best["walker"]
			_gib(walker, best["part"], hit, float(walker.body_height) / 1.8)
	if debug:
		print("[GORE] shot hits %s at %.1f m (damage %.0f)" % [str(best["what"]), best_t, damage])
	return true


## Abstand des Strahls zu einem Punkt: liefert die Strahllänge bis zur nächsten Stelle oder -1.
static func _ray_hit(from: Vector3, dir: Vector3, at: Vector3, radius: float, max_t: float) -> float:
	var t := (at - from).dot(dir)
	if t <= 0.0 or t >= max_t:
		return -1.0
	return t if (from + dir * t).distance_to(at) <= radius else -1.0


## Liegende Waffen als Körper (nicht die eingefrorenen Lager).
func _drop_bodies() -> Array:
	var result: Array = []
	if weapon_drops == null:
		return result
	for drop in weapon_drops.drops:
		if drop.fixed:
			continue
		var body = drop.node
		if body != null and is_instance_valid(body) and body is RigidBody3D:
			result.append(body)
	return result


func _corpses() -> Array:
	var result: Array = []
	if _crowd != null:
		for person in _crowd.corpses:
			if is_instance_valid(person):
				result.append(person)
	if _squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and agent.is_dead:
				result.append(agent)
	return result


## Stoß eines Schusses auf einen Körper: Geschwindigkeit nach Schaden, mit Hebelarm (Drall).
func _kick(body: RigidBody3D, dir: Vector3, damage: float, point: Vector3) -> void:
	if not is_instance_valid(body):
		return
	var v := clampf(1.2 + 0.03 * damage, 1.5, 4.5)
	var d := (dir + Vector3.UP * 0.25).normalized()
	body.sleeping = false
	body.apply_impulse(d * body.mass * v, point - body.global_position)


func _wants_part(damage: float) -> bool:
	if dismember_scale <= 0.0:
		return false
	var threshold := Config.DISMEMBER_DAMAGE / maxf(dismember_scale, 0.01)
	if damage < threshold:
		return false
	return _rng.randf() <= clampf((damage - threshold) / threshold + 0.35, 0.35, 1.0)


## Segment einer AKTIVEN Ragdoll abtrennen: das Gelenk zum Elternteil geht weg, der Körper (mit seinen
## eigenen Kindsegmenten) fliegt frei weiter. Kappen, Fontänen und Merker wie bei _gib; die Pivots bleiben im
## Ragdoll-Eintrag und werden mit ihm eingebacken.
func _detach_segment(entry: Dictionary, key: String, dir: Vector3, point: Vector3) -> void:
	var bodies: Dictionary = entry["bodies"]
	var pivots: Dictionary = entry["pivots"]
	var body: RigidBody3D = bodies.get(key)
	var pivot: Node3D = pivots.get(key)
	var walker = entry["walker"]
	if body == null or pivot == null or pivot.has_meta("gib") or not is_instance_valid(walker):
		return
	var part: String = SEGMENT_PART[key]
	var joints: Array = entry["joints"]
	var body_path := body.get_path()
	for i in range(joints.size() - 1, -1, -1):
		var joint = joints[i]
		if is_instance_valid(joint) and (joint as Generic6DOFJoint3D).node_a == body_path:
			(joint as Node).queue_free()
			joints.remove_at(i)
	var s := float(entry["s"])
	var holder := pivot.get_parent() as Node3D
	var head := part == "head"
	var radius := _stump_radius(_joint_name(part), walker)
	if holder != null:
		# Ruheposition des Gelenks im Elternteil: aus der aktuellen Welt-Lage zurückgerechnet (der Pivot ist
		# top_level, seine position ist Welt)
		var rest_local: Vector3 = holder.global_transform.affine_inverse() * pivot.global_position
		_cap(holder, rest_local, radius, true, s)
		if not walker.has_meta("charred") and Marks.blood_amount > 0.0:
			var out: Vector3 = pivot.global_transform.basis.y if head else -pivot.global_transform.basis.y
			var local_out: Vector3 = holder.global_transform.basis.orthonormalized().inverse() * out
			Marks.blood_spurt(holder, rest_local, local_out, 1.4)
	_cap(pivot, Vector3(0.0, -0.01 if head else 0.01, 0.0) * s, radius * 1.1, false, s)
	if not walker.has_meta("charred") and Marks.blood_amount > 0.0:
		Marks.blood_spurt(pivot, Vector3(0.0, 0.02, 0.0) * s, Vector3.DOWN if head else Vector3.UP, 0.9)
	pivot.set_meta("gib", true)
	walker.set_meta("gibbed", true)
	if head:
		walker.set_meta("gib_head", true)
	var d := (Vector3(dir.x, 0.0, dir.z).normalized() * 0.7 + Vector3.UP * 0.45).normalized()
	body.sleeping = false
	body.apply_central_impulse(d * body.mass * _rng.randf_range(4.0, 7.0))
	if debug:
		print("[GORE] detached %s from %s by shot" % [part, walker.name])


# ==============================================================================
#  BLUTSPUR VERWUNDETER
# ==============================================================================

## combat._bleed meldet jeden Treffer; wer unter BLOOD_TRAIL_HEALTH liegt und weiterläuft, tropft.
func start_trail(walker) -> void:
	if not is_instance_valid(walker) or walker.is_dead or walker.in_vehicle != null or Marks.blood_amount <= 0.0:
		return
	if walker.get("max_health") == null or walker.get("health") == null:
		return
	var max_health := float(walker.max_health)
	if max_health <= 0.0 or float(walker.health) / max_health >= Config.BLOOD_TRAIL_HEALTH:
		return
	var until := Time.get_ticks_msec() + int(Config.BLOOD_TRAIL_TIME * 1000.0)
	for trail in _trails:
		if trail["walker"] == walker:
			trail["until"] = until
			return
	while _trails.size() >= Config.BLOOD_TRAIL_MAX:
		_trails.remove_at(0)
	_trails.append({"walker": walker, "last": walker.global_position, "until": until})


func _process(_delta: float) -> void:
	if not _jobs.is_empty():
		_run_jobs()   # Ruckler 2026-11-16: aufgeschobene Teile, geweckte Leichen, Schleifspuren
	if _trails.is_empty():
		return
	var now := Time.get_ticks_msec()
	for i in range(_trails.size() - 1, -1, -1):
		var trail: Dictionary = _trails[i]
		var walker = trail["walker"]
		if not is_instance_valid(walker) or walker.is_dead or walker.in_vehicle != null or now > int(trail["until"]):
			_trails.remove_at(i)
			continue
		var pos: Vector3 = walker.global_position
		if vs_fog and walker.has_meta(&"net_fog"):   # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): im Nebel verborgen – beim Host kein Tropfen
			trail["last"] = pos   # die Spur läuft weiter (until), getropft wird erst wieder ab der Stelle, an der er auftaucht
			continue
		if pos.distance_to(trail["last"]) >= Config.BLOOD_TRAIL_SPACING:
			trail["last"] = pos
			Marks.blood_trail_drop(self, pos, pos.y + 0.02)


# ==============================================================================
#  AUFRÄUMEN
# ==============================================================================

## Müllwagen: Ragdolls im Umkreis einbacken und Teile-Körper freigeben, BEVOR die Leichen selbst verschwinden
## (die sichtbaren Teile hängen an der Leiche und gehen mit ihr). Gibt zurück, wie viele es waren.
func clear_around(center: Vector3, radius: float, band := INF) -> int:
	var count := 0
	for i in range(_ragdolls.size() - 1, -1, -1):
		var entry: Dictionary = _ragdolls[i]
		var walker = entry["walker"]
		if is_instance_valid(walker) and _within(walker.global_position, center, radius, band):
			_ragdolls.remove_at(i)
			_bake(entry, "truck")
			count += 1
	for i in range(_gibs.size() - 1, -1, -1):
		var gib: Dictionary = _gibs[i]
		var body: RigidBody3D = gib["body"]
		if is_instance_valid(body) and _within(body.global_position, center, radius, band):
			_gibs.remove_at(i)
			_bake_gib(gib, "truck")
			count += 1
	# FESTGESTECKTE Teile (grab: _pin_severed, beim Ziehen eingebacken) liegen, wo der Körper lag, nicht bei ihm (corpse_haul):
	# nach ihrer eigenen Lage einsammeln. Nur ausblenden, nicht freigeben – walker.rig hält die Pivots weiter (shoot, blast, ragdoll).
	for walker in _corpses():
		if not walker.has_meta("gibbed"):
			continue
		var rig: Dictionary = walker.rig
		if rig.is_empty():
			continue
		for part: String in ALL_PARTS:
			var pivot := _gib_pivot(rig, part)
			if pivot == null or not pivot.visible or not pivot.top_level or not pivot.has_meta("gib"):
				continue
			if _within(pivot.global_position, center, radius, band):
				pivot.visible = false
				count += 1
	return count


static func _within(at: Vector3, center: Vector3, radius: float, band: float) -> bool:
	if absf(at.y - center.y) > band:
		return false
	return Vector2(at.x - center.x, at.z - center.z).length() <= radius


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18)
# ==============================================================================
## Mitspieler (ReplicationClient.setup setzt es): Ragdolls, Gibs, Blutspur, blast/shoot, Sturz Toter und Einbacken laufen LOKAL
## weiter – reines Bild. Gesperrt ist, was LEBENDE trifft: gore.gd fügt niemandem Schaden zu und tötet nicht (Grep: kein
## apply_damage/take_hit/knock_down/health); einzig fall_victim und fall_to_death fassen Lebende an (Brücke, kippendes Deck: Merker,
## Tween der Lage) – beide kehren beim Mitspieler für Lebende sofort zurück. Einzelspieler: eine bool-Prüfung je Sturz-Aufruf.
var net_puppet := false
## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Host im Versus (VersusCombat.setup setzt es, _exit_tree nimmt es zurück) – eine laufende
## Blutspur tropft nicht, solange ihr Agent im Nebel verborgen ist (Meta net_fog, walker.set_fog_hidden); sonst verriete die Spur ihn
## beim Host. Einzelspieler/Koop: false, die Spur läuft wie bisher.
var vs_fog := false
