extends Node
## city_life.gd – STADTLEBEN, die Drehscheibe (Plan „Lebendige Stadt“ 2026-10-20, AP2). Nutzer: „achte drauf dass bürger nicht
## statisch die ganze zeit rumstehen, sehe laufen rum, gehen essen, gehen in bars, laufen durch, tunnel, benutzen autos, versammeln
## sich in gruppen irgendwo. das muss lebendig sein die stadt. bisher sind bürger deaktiviert bis ich ein gebäude betrete. aktiver
## alle bürger.“ – und: „bürger bewegen sich zufällig aber wenn ich die map restarte dann bewegen sie sich gleich. arbeite mit
## seeds“ / „der seed bleibt für jede map gleich, kann aber im editor geändert werden.“
##
## EHRLICH GERECHNET: Alle ~143 Bürger von 7x7 wach zu halten kostete ~37 ms je Bild (0,26 ms je Figur) – das baut dieser Plan
## nicht. „Aktiv“ heißt hier: Jeder Bürger ist IRGENDWO – draußen mit einem Ziel unterwegs, „drinnen“ (Bar, Laden, Wohnung,
## Tunnel; versteckt, kostet 0 ms je Bild) oder fern und ruhend (activity_manager). Voll simuliert wird nur, was man sieht.
##
## BESORGUNGEN statt Zufallsbummel: Jeder freie Zivilist und Arzt (ohne Stammplatz, nur Gehweg, keine Missions-/Fraktionsmerker)
## wird beim Erscheinen EINGEHÄNGT (Meta life_hooked, pedestrian.errand_hook, idle_chance 0,05). Ist er an seinem Ziel, fragt
## pedestrian._pick_new_target (mit Wegsuch-Token, walker.path_token) diesen Haken: _errand_hook entscheidet, was als Nächstes
## kommt. Arten (WEIGHTS, Viertel-Faktoren DISTRICT_FACTORS):
##   transit  80 m voraus durch die Stadt, 60 % gehen danach in derselben Richtung weiter (Ströme durchs Bild)
##   window   vor einem Schaufenster stehen (4–10 s, Ruhemodus walker.resting, Blick zum Fenster), 35 % gehen danach hinein
##   shop/bar/home  zur Tür, per Skriptbahn hinein (life_hold!) und „drinnen“ versteckt (30–90 s / 60–180 s / 120–400 s)
##   bench    vor einem Wahrzeichen (bzw. an einer Ecke) verweilen, phone  stehen bleiben und aufs Handy schauen
##   metro    zum Kellerkiosk und die Treppe hinunter (life_kiosks.gd), car  zum geparkten Wagen (street_crime.request_owner)
##   wander   der alte Bummel
## Tür-, Kiosk- und Wagenziele nur, wenn sie IM BILD liegen (activity_manager.in_view_i, Rand DOOR_VIEW_MARGIN) – sonst sähe
## niemand den Übergang. Tempo je Person 0,92–1,12 × NPC_SPEED (nie auffällig, conspicuous rennt erst ab 4,2 m/s).
##
## VERSTECKEN (stash, Muster floor_life._park_recruit): unsichtbar, ohne Kollision, Physik und Ausweichen, displaced, aus
## crowd.pedestrians/crowd.awake (alle ~48 Schleifen über die Wachen sehen ihn nicht mehr), Meta life_away, bei breaks.gd
## abgemeldet. crowd_spawner._population zählt ihn über away_count weiter mit. Versteckt wird nur, wer frei ist (_may_stash: keine
## Kontrolle, kein Gefecht, keine Panik, keine Pause, nicht kürzlich geweckt, keine fremden Merker – FOREIGN_METAS).
## HERAUSKOMMEN (Feed, _feed_step): Sind weniger als view_target + FEED_AIM FREIE Eingehängte sichtbar im Bild (frei = nicht im
## Grüppchen, nicht am Wagen, nicht in Pause – Plan: „8 bis 11 freie Bürger mit Ziel unterwegs … dazu kommen Gruppen und Pausen“),
## kommt alle FEED_EVERY Sekunden (fehlen FEED_RUSH_DEFICIT oder mehr: × FEED_RUSH) EINER aus einer Tür im Bild (Innenpunkt hinter der
## Fassade -> Skriptbahn vor die Tür) oder einem Kiosk, bevorzugt wer seine Zeit hinter sich hat und dessen eigene Tür im Bild liegt.
## WECHSEL: Wessen Zeit um ist und dessen Tür im Bild liegt, kommt auch ohne Mangel heraus, solange das Bild unter view_target +
## FEED_SLACK bleibt – sonst blieben Türen im vollen Bild zu. Ist der Vorrat leer, wird ein ferner Schläfer erst hineingenommen
## (stats.relocated) – die Bevölkerung wächst nie. Vorrat höchstens max(STASH_MIN, STASH_SHARE × Bevölkerung).
## Integration 2026-10-20 (life_probe, Halbstadt headless 180 s): frei im Bild 8,4 (vorher 7,9 mit Gruppen gezählt, ohne sie ~6),
## Tür-Übergänge im Bild 17/min (vorher 2,1).
## REGLER: geglättete Bildzeit über REG_SLOW_MS -> view_target sinkt (bis VIEW_TARGET_MIN), unter REG_FAST_MS steigt er zurück.
## EINSTURZ: interiors.building_removed – wer in dem Haus versteckt war, ist verschüttet (crowd.remove_person, keine Leiche,
## Ersatz über crowd.queue_respawn).
## START (vor dem ersten Bild, _prestage): Bild auf view_target auffüllen, Vorrat halb füllen, 30 % der Leute im Bild mitten in eine
## Pause setzen (breaks.prestage).
##
## FALLEN (Plan): Ohne life_hold keine Skriptbahn – follow_script_path ruft move_to(global_position), und ein Bummel-Zweig, der
## währenddessen den NavigationAgent fragt, löst eine Wegsuche aus (~0,7 ms). crowd.spawned wird nie neu gesendet (main, combat und
## weapon_drops hängen daran) – Herauskommende meldet nur breaks wieder an. Zufall nur aus der Lebens-Saat (LifeSeed.rng(SALT)),
## nie aus _ctx.rng.
##
## VERTRAG (AP3 Autos, AP4 Kiosks, AP5 Gruppen programmieren dagegen – nur dynamisch über den Knoten "CityLife" unter main):
##   static func create(host) -> Node ; static func instance() -> Node ; static var enabled (SW2_LIFE=0 schaltet ab)
##   func setup(main) ; is_hooked(p) ; busy(p) ; claim(p, owner) ; release(p, next_kind := "")
##   func free_people_near(pos, radius, max_n) -> Array ; assign_errand(p, kind, opts := {}) -> bool
##   func stash(p, kind, where := {}) -> bool ; unstash_at(pos, facing, kind := "") -> Node3D ; away_count() ; inside_count(entry)
##   func pois(kind, center, radius, max_n := 8) -> Array ; on_floor_closed(entry) ; set_density(level)
##   var view_target ; var stats (dazu "kinds": Besorgungen je Art, "why": Gründe für Abbruch, Aufgeben, Warten – Messung)
##   signal person_stashed(person, kind) ; signal person_emerged(person, kind)   (kind = der Weg: door | kiosk | car | far)
## Metas: life_hooked (eingehängt), life_busy (Wert = Besitzer der Bindung bzw. Art der Besorgung: "cars", "groups", "kiosks",
## "shop", "bar", "home", "metro"), life_away (versteckt).
## Kinder (falls die Dateien da sind): LifeGroups (life_groups.gd, tick(dt) aus diesem Takt, on_released(p)), LifeKiosks
## (life_kiosks.gd, pick/tunnel_partner/descend/emerge, Signal finished(person, id, down)).

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const LifePois = preload("res://scripts/world/life_pois.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
const Districts = preload("res://scripts/data/districts.gd")
const PlayerHq = preload("res://scripts/world/player_hq.gd")   # das eigene HQ betritt kein Passant (Keycard, Alarm)
## MEHRERE SICHTEN UND TRUPPS (Multiplayer Stufe 0, 2026-11-17): _in_view fragt activity.in_view_i = IRGENDEINE Sicht (ohne Kamera-
## Ausschnitt dazu der Kreis um jeden Zusatz-Pivot), _far heißt also außerhalb aller Sichten; _agents_pos kommt aus allen Trupps.
## LOKAL bleiben (_in_view_local): die Zählung fürs Bild-Auffüllen (n_view/stats – das Auffüllen je Sicht ist Stufe 0b, der Feed
## füllt weiter das lokale Bild) und das Türgeräusch. Pivot-Abfragen (Türen, Kioske, Vorrat um _cam) bleiben am lokalen Pivot.
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

const NODE_NAME := "CityLife"
const SCRIPT_PATH := "res://scripts/characters/city_life.gd"
const GROUPS_PATH := "res://scripts/characters/life_groups.gd"
const KIOSKS_PATH := "res://scripts/characters/life_kiosks.gd"
const WALKER_PATH := "res://scripts/characters/walker.gd"

const HOOKED_META := "life_hooked"
const BUSY_META := "life_busy"
const AWAY_META := "life_away"

signal person_stashed(person, kind: String)
signal person_emerged(person, kind: String)

## SW2_LIFE=0: kein Stadtleben (Messlauf A, Testtreiber mit eigenen Passanten)
static var enabled := OS.get_environment("SW2_LIFE") != "0"
## SW2_LIFE_REG=0: Regler aus (Headless-Proben: dort sagt die Bildzeit nichts über das Spiel im Fenster)
static var regulate := OS.get_environment("SW2_LIFE_REG") != "0"
static var _inst: Node = null

const TICK := 0.25
enum { STAGE_NONE, STAGE_FEED, STAGE_GROUPS }
const FEED_EVERY := Vector2(1.5, 3.0)
const EMERGE_PER_TICK := 1            # (der Feed läuft ohnehin höchstens einmal je FEED_EVERY)
const FEED_AIM := 1                   # nachlegen, solange weniger als view_target + so viele frei im Bild sind: der Feed reagiert
                                      # erst auf einen Fehlenden – ohne Zugabe lag das Bild im Mittel unter dem Ziel
const FEED_RUSH := 0.4                # ... fehlen FEED_RUSH_DEFICIT oder mehr Freie im Bild: Abstand × so viel
const FEED_RUSH_DEFICIT := 1
const FEED_SLACK := 3                 # Wechsel durch die Tür (Zeit abgelaufen, eigene Tür im Bild) bis view_target + so viele
const SALT := 8053                    # eigenes Salz (frei, gesucht 2026-10-20)
const DENSITY_TARGETS := [8, 14, 20]  # Dial life_density 0/1/2 (vorher 6/8/11)
## 2026-10-28 von 8 auf 14 (Nutzer: „die Stadt insgesamt ist mir nicht lebendig genug“). Der Regler unten nimmt bei zu langer
## Bildzeit weiter einen nach dem anderen weg – mehr Leute kosten also nie die 61 FPS.
const VIEW_TARGET := 14
const VIEW_TARGET_MIN := 4
## Fenstermessung 2026-10-21 (Free Roam 7x7, 1920x1080, VSync aus): jeder zusätzliche Bürger im Bild kostet ~0,25 ms; mit 17,5/15,5
## lief B bei 16,7 ms (A 13,0), der Regler griff erst darüber. Jetzt zielt er auf die Abnahme (≤ 16,4 ms = 61 FPS).
const REG_SLOW_MS := 16.4             # Regler: geglättete Bildzeit darüber -> weniger im Bild (vorher 17,5)
const REG_FAST_MS := 15.0             # ... darunter langsam wieder hoch bis zum Dial (vorher 15,5)
const REG_DOWN_EVERY := 3.0
const REG_UP_EVERY := 6.0
const REG_ALPHA := 0.05
const STASH_MIN := 16
const STASH_SHARE := 0.3
const ABSORB_SHARE := 0.25            # Vorrat unter diesem Anteil: ein ferner Schläfer je Takt hinein
const IDLE_CHANCE_HOOKED := 0.05
const ARRIVE_REACH := 3.5             # so nah am Ziel gilt eine Besorgung als angekommen (Gedränge vor Fenster und Bank)
const DOOR_REACH := 4.5               # vor einer Tür bzw. einem Kiosk reicht das – den Rest geht die Skriptbahn (ohne Kollision)
const WALK_RETRIES := 4               # festgesessen (Gedränge, Zebrastreifen, Umweg): so oft dasselbe Ziel neu bestellen
const DOOR_STUCK_REACH := 10.0        # nach dem letzten Versuch so nah an der Tür: den Rest per Skriptbahn hinein
const WOKEN_WAIT_MAX := 8.0           # an der Tür, aber gerade geweckt (Schreck, Zeuge …): höchstens so lange warten, dann hinein
## FESTGEKLEMMT NEBEN DEM NETZ (gemessen 2026-10-20, auch mit SW2_LIFE=0: ~13 % der laufenden Zivilisten standen 0,85–1,6 m neben dem
## Gehweg-Netz, etwa an Blockkanten, und erreichten den ersten Wegpunkt nie): Nach UNSTICK_AFTER Versuchen geht die Figur per
## Skriptbahn (ohne Kollision) auf den Anfang ihres Wegs – höchstens UNSTICK_REACH weit. Keine Abfrage: der Weg ist schon gerechnet.
const UNSTICK_AFTER := 2
const UNSTICK_MIN := 0.6
const UNSTICK_REACH := 2.5
const DOOR_VIEW_MARGIN := -3.0        # Tür/Kiosk/Wagen nur so tief im Bild (vorzeichenrichtiger Rand, < 0 = innen)
const COUNT_MARGIN := 0.0             # „im Bild“ für die Zählung
const DOOR_SEARCH := 70.0
const FEED_DOORS_RADIUS := 95.0
const DOOR_CACHE_MOVE := 4.0          # Türabfrage des Feeds neu, wenn der Pivot so weit (m) gewandert ist ...
const DOOR_CACHE_AGE := 2.0           # ... oder nach so vielen Sekunden
const FAR_MARGIN := 40.0              # ferner Schläfer: so weit außerhalb des Bilds ...
const FAR_AGENT := 60.0               # ... und so weit von jedem Agenten
const FAR_SCAN := 24                  # so viele Passanten je Takt auf „fern und frei“ prüfen
const TRANSIT_AHEAD := 80.0
const TRANSIT_SPREAD := 30.0
const TRANSIT_MIN := 25.0
const TRANSIT_CHAIN := 0.6
const THROUGH_MIN := 90.0             # Durchweg durch den Tunnel erst ab so langem Weg
const THROUGH_CHANCE := 0.5
const KIOSK_REACH := 70.0
const CAR_REACH := 35.0
const CAR_NO_TYPES := ["police", "van", "ambulance", "fire", "garbage"]
const SPEED_SPAN := Vector2(0.92, 1.12)
const SCRIPT_PACE := Config.NPC_SPEED * 0.6
const DWELL := {"window": Vector2(4.0, 10.0), "bench": Vector2(15.0, 40.0), "phone": Vector2(3.0, 7.0),
	"corner": Vector2(2.0, 5.0)}
const STAY := {"shop": Vector2(30.0, 90.0), "bar": Vector2(60.0, 180.0), "home": Vector2(120.0, 400.0),
	"far": Vector2(20.0, 90.0), "kiosk": Vector2(60.0, 240.0), "car": Vector2(20.0, 60.0)}
const WINDOW_TO_SHOP := 0.35
const LUNCH_TO_BAR := 0.3
const LUNCH_BAR_REACH := 25.0
const ARRIVAL_DOOR := 0.7
const ARRIVAL_REACH := 50.0
const DOOR_COOLDOWN := 6.0
const PRESTAGE_BREAK_SHARE := 0.3
const PRESTAGE_STASH_SHARE := 0.5
const PRESTAGE_TRIES := 40
const SNAP_BUDGET_USEC := 6000
const SNAP_MAX_FRAMES := 240
const MOVES_PER_FRAME := 1
const SFX_GAP_MS := 1500
const SWEEP_PER_TICK := 16
const HELD_WAIT := 30.0               # Haken fragt, während ein anderer führt: so lange stehen (siehe _errand_hook)
const ROLES := [Config.ROLE_CIVILIAN, Config.ROLE_DOCTOR]
const BASE_LAYERS := Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD | Config.NAV_LAYER_INTERIOR
## Merker, die heißen: gehört einem anderen System (dann weder einhängen noch verstecken)
const FOREIGN_METAS := ["mission_unit", "no_respawn", "free_job", "faction_hq", "lookout", "garrison", "inspecting", "sweep_scanning",
	"burning", "power_crew", "lab_staff", "peek", "hauled_by", "ragdoll", "gib", "gibbed", "dissolving", "storming",
	"surgery_crew", "lab_fled", "lab_parked", "bomb_loot", "squad_status", "break_hidden", "floor_crowd", "mission_team",
	"sunk"]
const WEIGHTS := {"transit": 0.30, "window": 0.14, "shop": 0.10, "bar": 0.07, "home": 0.06, "bench": 0.07, "phone": 0.06,
	"metro": 0.05, "car": 0.05, "wander": 0.10}
const DISTRICT_FACTORS := {"vergnuegen": {"bar": 2.5}, "wohnen": {"home": 2.0, "bench": 1.3},
	"zentrum": {"window": 1.6, "shop": 1.6}, "industrie": {"transit": 1.2}}
const DOOR_KINDS := ["shop", "bar", "home"]
const DOOR_TAGS := {"shop": ["shop", "clinic"], "bar": ["bar", "club"], "home": ["home"]}

enum { S_IDLE, S_WALK, S_DWELL, S_ENTER, S_EXIT, S_MOVE, S_KIOSK, S_CLAIMED, S_HANDED, S_AWAY, S_UNSTICK }


## Ein eingehängter Bürger.
class Life:
	var person = null
	var id := 0
	var state := S_IDLE
	var kind := ""                 # Art der laufenden Besorgung
	var target := Vector3.INF      # Laufziel
	var pending := Vector3.INF     # bestelltes Laufziel (S_MOVE, wartet auf ein Wegsuch-Token)
	var poi: Dictionary = {}       # belegter Punkt (users gezählt)
	var entry = null               # Haus der Tür-Besorgung
	var door := Vector3.INF        # Tür-Punkt draußen
	var kiosk := ""
	var exit_hint := ""
	var through := false           # Durchweg durch den Tunnel (kurz versteckt, Ausgang am Partner-Kiosk)
	var through_delay := -1.0      # ... so lange unter der Erde (LifeKiosks.plan_through), < 0 = LifeKiosks würfelt
	var heading := Vector3.ZERO    # Richtung der Durchgangs-Besorgung (Kette)
	var tries := 0
	var since := 0.0
	var claim := ""                # "groups" | "cars" | "kiosks" | …
	var held := false              # life_hold von uns
	var own_controlled := false    # Rückfall ohne life_hold (älterer pedestrian.gd): controlled von uns
	var rested := false            # resting/look_point/idle_turn_scale von uns
	var next_kind := ""            # nächste Besorgung steht schon fest (Fenster -> Laden, Mittag -> Bar)
	var next_opts := {}
	var pace := 1.0


## Ein Versteckter („drinnen“).
class Away:
	var person = null
	var id := 0
	var kind := ""                 # door | kiosk | car | far
	var entry = null
	var body_id := 0
	var kiosk := ""
	var exit_hint := ""
	var until := 0.0
	var since := 0.0
	var role := ""


var view_target := VIEW_TARGET
var stats := {"hooked": 0, "in_view": 0, "moving_in_view": 0, "idle_in_view": 0, "stash": 0, "entered": 0, "emerged": 0,
	"relocated": 0, "errands": 0, "path_tokens": 0, "buried": 0, "tick_usec_max": 0, "aborted": 0, "pois": 0,
	"view_target": VIEW_TARGET, "frame_ms": 0.0, "kinds": {}, "why": {}}

var _main = null
var _crowd = null
var _nav = null
var _interiors = null
var _activity = null
var _camera = null
var _squad = null
var _street_crime = null
var _traffic = null
var _passages = null
var _breaks = null
var _groups: Node = null
var _kiosks: Node = null
var _rng := RandomNumberGenerator.new()
var _lives := {}          # instance_id -> Life
var _away := {}           # instance_id -> Away
var _inside := {}         # Gebäudekörper-instance_id -> Zahl der Versteckten
var _moves: Array = []    # Life mit bestelltem Laufziel (S_MOVE)
var _clock := 0.0
var _tick := 0.0
var _snap_clock := TICK * 0.5
var _feed := 0.0
var _phase := 0           # 0 warten (Navigation, Bevölkerung), 1 Türen einrasten, 2 läuft
var _snap_frames := 0
var _stage := STAGE_NONE   # nächstes Bild des Takts (siehe _process)
var _prestaged := false
var _break_acts := {}     # instance_id -> Tätigkeit der laufenden Pause
var _door_cool := {}      # Gebäudekörper-instance_id -> _clock, bis wann aus dieser Tür niemand kommt
var _door_cache: Array = []          # Türen um den Pivot (_doors_in_view), zuletzt abgefragt bei _door_cache_at
var _door_cache_at := Vector3.INF
var _door_cache_clock := -INF
var _frame_ms := 16.0
var _last_usec := 0
var _reg_at := 0.0
var _dial := VIEW_TARGET
var _cam := Vector3.INF
var _cam_r := 58.0
var _act_view := false
var _agents_pos: Array[Vector3] = []
var _far_at := 0
var _sweep_at := 0
var _walker_script: Script = null
var _token_fn := false
var _token_frame := -1
var _sfx_ms := 0
var _n_view := 0


func _init() -> void:
	name = NODE_NAME


func _enter_tree() -> void:
	var other: Node = instance()
	if other != null and other != self and other.is_inside_tree():
		queue_free()   # EIN Knoten je Runde (wie breaks.gd)
		return
	_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null
		LifePois.release()
	_lives.clear()
	_away.clear()
	_moves.clear()


# ==============================================================================
#  ÖFFENTLICH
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


## main.gd ruft das direkt nach break_roles.setup (Stadt, Navigation, Trupp, Kamera, Verkehr, street_crime, Pausen stehen).
func setup(main: Node) -> void:
	_main = main
	_rng = LifeSeed.rng(SALT)
	_feed = _rng.randf_range(FEED_EVERY.x, FEED_EVERY.y)
	if not enabled or main == null:
		set_process(false)
		set_physics_process(false)
		return
	_crowd = _field("crowd")
	_nav = _field("navigation")
	_interiors = _field("interiors")
	_camera = _field("camera_rig")
	_squad = _field("squad")
	_street_crime = _field("street_crime")
	_traffic = _field("traffic")
	_passages = _field("passages")
	_activity = _field("activity")
	_walker_script = load(WALKER_PATH)
	_token_fn = _script_has(_walker_script, "path_token")
	if _crowd != null and _crowd.has_signal("spawned"):
		# deferred wie break_roles: spawned kommt, BEVOR der Aufrufer no_respawn, home oder Missionsmerker setzt
		_crowd.spawned.connect(_on_spawned, CONNECT_DEFERRED)
		for person in _crowd.pedestrians:
			_on_spawned.call_deferred(person)
	if _interiors != null and _interiors.has_signal("building_removed"):
		_interiors.building_removed.connect(_on_building_removed)
	_connect_breaks()
	_make_children()


func is_hooked(p) -> bool:
	return p != null and is_instance_valid(p) and _lives.has((p as Object).get_instance_id())


## Besorgung mit Bindung (Tür, Kiosk, Gruppe, Wagen), unterwegs auf einer Skriptbahn, wartet auf sein Laufziel oder ist versteckt.
func busy(p) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_meta(BUSY_META) or p.has_meta(AWAY_META):
		return true
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null:
		return false
	return l.claim != "" or l.state in [S_ENTER, S_EXIT, S_MOVE, S_KIOSK, S_HANDED, S_CLAIMED, S_AWAY, S_UNSTICK]


## Exklusiv übernehmen ("groups" | "cars" | "kiosks"): Die laufende Besorgung endet, life_busy steht. false = nicht frei.
func claim(p, owner: String) -> bool:
	var l := _life(p)
	if l == null or l.claim != "" or l.state in [S_ENTER, S_EXIT, S_KIOSK, S_HANDED, S_AWAY, S_UNSTICK] or _foreign(p, l):
		return false
	_finish(p, l)
	l.claim = owner
	l.state = S_CLAIMED
	p.set_meta(BUSY_META, owner)   # Wert = Besitzer der Bindung (street_crime liest "cars")
	return true


## Zurückgeben: Merker (resting, look_point, idle_turn_scale, life_hold, life_busy) zurück, dann die nächste Besorgung
## (next_kind) bzw. nach einer kurzen Weile eine neue aus dem Haken.
func release(p, next_kind := "") -> void:
	var l := _life(p)
	if l == null:
		return
	l.claim = ""
	_reset_flags(p, l)
	if l.state != S_AWAY:
		l.state = S_IDLE
	if l.state == S_AWAY or _foreign(p, l):
		return
	if next_kind != "" and assign_errand(p, next_kind):
		return
	_hold_for(p, _rng.randf_range(0.3, 1.5))


## Wache, freie, ungebundene Eingehängte im Umkreis, nächste zuerst (höchstens max_n).
func free_people_near(pos: Vector3, radius: float, max_n: int) -> Array:
	var found: Array = []
	if _crowd == null:
		return found
	for p in _crowd.awake:
		if not is_instance_valid(p):
			continue
		# Abstand zuerst (billig), _free erst danach – sonst prüft jede Gruppenbildung alle ~200 Wachen (AP5 gemessen: 1,5 ms)
		var d := _flat((p as Node3D).global_position, pos)
		if d > radius:
			continue
		var l: Life = _lives.get((p as Object).get_instance_id())
		if l == null or not _free(p, l):
			continue
		found.append([d, p])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for i in mini(max_n, found.size()):
		out.append(found[i][1])
	return out


## Besorgung von außen geben (AP3 nach dem Aussteigen: "arrival"). Laufziel über die Warteschlange (Wegsuch-Token).
## kind: transit | window | shop | bar | home | phone | bench | metro | car | arrival | wander. opts: "entry" (Tür-Besorgung in
## genau dieses Haus), "radius".
func assign_errand(p, kind: String, opts := {}) -> bool:
	var l := _life(p)
	if l == null or l.claim != "" or l.state == S_AWAY or _foreign(p, l):
		return false
	if l.state != S_IDLE and l.state != S_MOVE:
		_finish(p, l)
	if _begin(p, l, kind, opts, false):
		_count_errand(l)
		return true
	if l.state == S_MOVE and not l.pending.is_finite():
		_next_queued(p, l, true)
	return false


## Verstecken („drinnen“). kind: door {entry} | kiosk {id, exit_hint} | car | far; dazu "until_s" (sonst nach Art gewürfelt).
func stash(p, kind: String, where := {}) -> bool:
	var l := _life(p)
	if l == null or l.state == S_AWAY or not _may_stash(p, l):
		return false
	return _stash_now(p, l, kind, where)


## Einen Versteckten bei pos herausholen (AP3: neben der Wagentür, kind "car"), Blick facing. Vorrat leer: ein ferner Schläfer.
## Danach steht er (life_hold) – der Aufrufer gibt ihm mit assign_errand eine Besorgung, sonst tut es der nächste Takt.
## null = niemand da.
func unstash_at(pos: Vector3, facing: Vector3, kind := "") -> Node3D:
	if not enabled or _crowd == null:
		return null
	var rec := _pick_away([], true, kind)
	if rec == null:
		rec = _absorb_one(true)
	if rec == null:
		return null
	var p = rec.person
	var l := _life(p)
	if l == null:
		return null
	_unhide(p, rec, pos, facing)
	l.state = S_MOVE
	l.pending = Vector3.INF
	l.since = _clock
	_set_hold(p, l, true)
	stats["emerged"] = int(stats["emerged"]) + 1
	person_emerged.emit(p, kind if kind != "" else rec.kind)
	return p as Node3D


func away_count() -> int:
	return _away.size()


## Wie viele gerade in diesem Haus „drinnen“ sind (floor_crowd: Erdgeschoss-Gäste beim Betreten).
func inside_count(entry) -> int:
	var id := _body_id(entry)
	return int(_inside.get(id, 0)) if id != 0 else 0


func pois(kind: String, center: Vector3, radius: float, max_n := 8) -> Array:
	return LifePois.query(kind, center, radius, max_n)


## floor_crowd löst das Erdgeschoss eines Hauses auf (kein Agent mehr drin): Wer dort versteckt ist, kommt bald heraus.
func on_floor_closed(entry) -> void:
	var id := _body_id(entry)
	if id == 0:
		return
	for rec: Away in _away.values():
		if rec.body_id == id:
			rec.until = minf(rec.until, _clock + _rng.randf_range(5.0, 15.0))


## Dial (graphics_settings „life_density“ 0/1/2 -> 6/8/11 im Bild). Der Regler arbeitet darunter weiter.
func set_density(level: int) -> void:
	_dial = int(DENSITY_TARGETS[clampi(level, 0, DENSITY_TARGETS.size() - 1)])
	view_target = _dial


## Menschendichte der Mission (main._world_crowd, world.crowd): Faktor auf die freien Bürger im Bild. Der Regler arbeitet darunter
## weiter und nimmt bei zu langer Bildzeit wieder welche weg.
func set_crowd(scale: float) -> void:
	_dial = maxi(roundi(VIEW_TARGET * scale), VIEW_TARGET_MIN)
	view_target = _dial


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	var now_us := Time.get_ticks_usec()
	if _last_usec > 0:
		var ms := float(now_us - _last_usec) / 1000.0
		_frame_ms = lerpf(_frame_ms, minf(ms, 100.0), REG_ALPHA)
	_last_usec = now_us
	_clock += delta
	match _phase:
		0:
			_try_begin()
		1:
			_snap_frames += 1
			if LifePois.snap_step(SNAP_BUDGET_USEC) <= 0 or _snap_frames > SNAP_MAX_FRAMES:
				_phase = 2
				stats["pois"] = LifePois.count()
				_prestage()
	# DER TAKT IN DREI BILDERN (Integration 2026-10-20): Aufsicht, dann Feed, dann Gruppen – je ein Bild. Am Stück kostete er headless
	# 1,2–2,8 ms in EINEM Bild (Aufsicht ~0,5, Feed bis ~1, Gruppen bis ~0,8 ms); tick_usec_max ist jetzt die größte Arbeit je Bild.
	_tick -= delta
	var t0 := Time.get_ticks_usec()
	if _tick <= 0.0:
		_tick = TICK
		_run_tick(TICK)
		_stage = STAGE_FEED if _phase >= 2 else STAGE_NONE
	elif _stage == STAGE_FEED:
		_stage = STAGE_GROUPS
		_run_feed(TICK)
	elif _stage == STAGE_GROUPS:
		_stage = STAGE_NONE
		_run_groups(TICK)
	else:
		t0 = -1
	if t0 >= 0:
		stats["tick_usec_max"] = maxi(int(stats["tick_usec_max"]), Time.get_ticks_usec() - t0)
	# TÜREN NACHRASTEN (~1,4 ms je Tür): höchstens eine je TICK, um einen halben Takt versetzt – nie im selben Bild wie ein Teil des
	# Takts (sonst im nächsten freien Bild)
	_snap_clock -= delta
	if _phase >= 2 and _snap_clock <= 0.0 and t0 < 0:
		_snap_clock = TICK
		if LifePois.pending() > 0:
			LifePois.snap_step(1)   # Rest nach SNAP_MAX_FRAMES: eine öffentliche Tür
		elif _cam.is_finite():
			LifePois.snap_home_near(_cam, FEED_DOORS_RADIUS)   # Wohnhaustüren erst bei Bedarf: die nächste zur Kamera


func _physics_process(_delta: float) -> void:
	_run_moves()


## Erst wenn Navigation und Bevölkerung stehen: Interessenpunkte anlegen (Türen rasten über mehrere Bilder ein).
func _try_begin() -> void:
	if _crowd == null or _nav == null or not _nav.is_ready():
		return
	var spawned: Variant = _crowd.get("_spawned")
	if spawned is bool and not bool(spawned):
		return
	_refresh_view()
	LifePois.build(_interiors, _nav, _crowd, _cam if _cam.is_finite() else Vector3.ZERO, _passages)
	_phase = 1


func _run_tick(_dt: float) -> void:
	if _crowd == null:
		return
	var t0 := Time.get_ticks_usec()
	_refresh_view()
	_sweep()
	_supervise()
	if _phase >= 2:
		if not _prestaged:
			_prestage()
		_regulate()
	_part_max("supervise_usec_max", Time.get_ticks_usec() - t0)
	stats["hooked"] = _lives.size()
	stats["stash"] = _away.size()
	stats["view_target"] = view_target
	stats["frame_ms"] = snappedf(_frame_ms, 0.01)


## Zweites Bild des Takts: Feed (herauskommen) und Vorrat auffüllen (ferner Schläfer hinein)
func _run_feed(dt: float) -> void:
	if _crowd == null:
		return
	var t0 := Time.get_ticks_usec()
	_feed_step(dt)
	_absorb_step()
	stats["stash"] = _away.size()
	_part_max("feed_usec_max", Time.get_ticks_usec() - t0)


## Drittes Bild des Takts: Grüppchen (LifeGroups.tick)
func _run_groups(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	if _groups != null and is_instance_valid(_groups) and _groups.has_method("tick"):
		_groups.tick(dt)
	_part_max("groups_usec_max", Time.get_ticks_usec() - t0)


## Teilzeiten des Takts (Messung; tick_usec_max ist die größte davon): größter Wert seit dem letzten Zurücksetzen durch die Probe
func _part_max(key: String, usec: int) -> void:
	stats[key] = maxi(int(stats.get(key, 0)), usec)


func _refresh_view() -> void:
	_cam = (_camera as Node3D).position if _camera != null and is_instance_valid(_camera) else Vector3.INF
	_act_view = _view_ready()
	if _activity != null and is_instance_valid(_activity) and _activity.has_method("camera_radius"):
		_cam_r = float(_activity.camera_radius())
	_agents_pos.clear()
	if _squad != null and is_instance_valid(_squad):
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and not agent.is_dead:
				_agents_pos.append((agent as Node3D).global_position)


## Rollende Prüfung aller Einträge: freigegebene Figuren vergessen (Tod und Bekehrung kommen über die Signale bzw. _supervise).
func _sweep() -> void:
	if _lives.is_empty():
		return
	var ids: Array = _lives.keys()
	for i in mini(SWEEP_PER_TICK, ids.size()):
		_sweep_at = (_sweep_at + 1) % ids.size()
		var id: int = ids[_sweep_at]
		var l: Life = _lives[id]
		if l.person == null or not is_instance_valid(l.person) or l.person.is_queued_for_deletion():
			_forget(id)


## Wache Eingehängte: Fremdübernahme -> Besorgung abbrechen; Bekehrte -> aushängen; dazu die Zählung im Bild.
func _supervise() -> void:
	var n_view := 0
	var n_free := 0
	var moving := 0
	var idle := 0
	for p in _crowd.awake.duplicate():
		if not is_instance_valid(p):
			continue
		var l: Life = _lives.get((p as Object).get_instance_id())
		if l == null:
			continue
		if p.is_dead:
			_unhook(p)
			continue
		if p.persuaded_by != null or p.is_in_group("followers") or p.has_meta("no_respawn"):
			_unhook(p)
			continue
		match l.state:
			S_HANDED:
				# street_crime führt ihn (zum Wagen, fahren); fertig, sobald er wieder frei auf dem Gehweg steht
				if not p.controlled and p.in_vehicle == null and p.boarding == null and not p.displaced:
					l.state = S_IDLE
					l.kind = ""
			S_MOVE:
				if not l.pending.is_finite() and _clock - l.since > 1.0:
					_next_queued(p, l, false)   # herausgeholt, aber niemand gab eine Besorgung (unstash_at ohne assign_errand)
			S_KIOSK:
				# Auf der Kiosktreppe führt LifeKiosks (Skriptbahn): kein Abbruch mittendrin – life_hold bliebe sonst nicht stehen
				if not (p.has_method("is_on_script_path") and p.is_on_script_path()):
					var why_k := _foreign_why(p, l)
					if why_k != "":
						_why("abort:" + why_k)
						_abort(p, l)
			_:
				if l.state != S_IDLE or l.claim != "" or l.rested or l.held:
					var why := _foreign_why(p, l)
					if why != "":
						_why("abort:" + why)
						_abort(p, l)
		var pos: Vector3 = (p as Node3D).global_position
		# nur wer zu SEHEN ist (wer im Wagen sitzt oder unsichtbar ist, zählt nicht – sonst fehlt er dem Bild)
		# Multiplayer Stufe 0: gezählt wird im LOKALEN Bild – der Feed füllt nur das lokale (je Sicht: Stufe 0b)
		if (p as Node3D).visible and _in_view_local(pos, COUNT_MARGIN):
			n_view += 1
			var on_break := BreakRoles.on_break(p)
			if l.claim == "" and l.state != S_HANDED and not on_break:
				n_free += 1
			if (p.velocity as Vector3).length_squared() > 0.25:
				moving += 1
			elif l.state in [S_IDLE, S_WALK] and l.claim == "" and not on_break and p.panic_time <= 0.0 \
					and not p.controlled and not p.hold_still:
				idle += 1
	# Der Feed zählt nur FREIE mit Ziel (Plan: „8 bis 11 freie Bürger mit Ziel unterwegs … dazu kommen Gruppen und Pausen“) –
	# wer in einem Grüppchen steht, am Wagen ist oder Pause macht, lässt einen weiteren aus der Tür kommen.
	_n_view = n_free
	stats["in_view"] = n_view
	stats["in_view_free"] = n_free
	stats["moving_in_view"] = moving
	stats["idle_in_view"] = idle


## SELBSTSCHUTZ: geglättete Bildzeit (_process) über REG_SLOW_MS -> einer weniger im Bild, darunter langsam zurück zum Dial.
func _regulate() -> void:
	if not regulate:
		return
	if _frame_ms > REG_SLOW_MS and view_target > VIEW_TARGET_MIN and _clock - _reg_at > REG_DOWN_EVERY:
		view_target -= 1
		_reg_at = _clock
	elif _frame_ms < REG_FAST_MS and view_target < _dial and _clock - _reg_at > REG_UP_EVERY:
		view_target += 1
		_reg_at = _clock


# ==============================================================================
#  EINHÄNGEN
# ==============================================================================

func _on_spawned(person) -> void:
	_hook(person)


func _hook(p) -> void:
	if not enabled or not _eligible(p):
		return
	var id := (p as Object).get_instance_id()
	if _lives.has(id):
		return
	var l := Life.new()
	l.person = p
	l.id = id
	l.pace = lerpf(SPEED_SPAN.x, SPEED_SPAN.y, float(LifeSeed.mix([SALT, String((p as Node).name)]) & 0xFFFF) / 65535.0)
	_lives[id] = l
	p.set_meta(HOOKED_META, true)
	p.set("idle_chance", IDLE_CHANCE_HOOKED)
	p.set("errand_hook", Callable(self, "_errand_hook"))
	if p.has_signal("died") and not p.died.is_connected(_on_died.bind(p)):
		p.died.connect(_on_died.bind(p))


## Freier Zivilist oder Arzt: kein Agent, kein Stammplatz, nur Gehweg, niemandes Gefolgsmann, keine fremden Merker.
func _eligible(p) -> bool:
	if p == null or not is_instance_valid(p) or not (p is Node3D) or p.is_queued_for_deletion():
		return false
	if p.has_method("set_disguised") or not ("errand_hook" in p or "controlled" in p):
		return false
	if bool(p.get("is_dead")) or not (String(p.get("role")) in ROLES):
		return false
	var home: Variant = p.get("home")
	if home is Vector3 and (home as Vector3).is_finite():
		return false
	if p.get("persuaded_by") != null or p.is_in_group("followers"):
		return false
	var agent: Variant = p.get("nav_agent")
	if agent == null or (int((agent as NavigationAgent3D).navigation_layers) & BASE_LAYERS) != Config.NAV_LAYER_WALKWAY:
		return false
	for meta: String in FOREIGN_METAS:
		if p.has_meta(meta):
			return false
	return true


func _unhook(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null:
		return
	if l.claim != "":
		_notify_released(p, l.claim)
		l.claim = ""
	if l.state in [S_ENTER, S_EXIT, S_UNSTICK] and p.has_method("is_on_script_path") and p.is_on_script_path():
		p.cancel_script_path()
	_reset_flags(p, l)
	p.set("errand_hook", Callable())
	p.set("idle_chance", 0.35)
	if p.has_meta(HOOKED_META):
		p.remove_meta(HOOKED_META)
	_forget(l.id)


func _forget(id: int) -> void:
	var l: Life = _lives.get(id)
	if l != null:
		_release_poi(l)
		_moves.erase(l)
	_lives.erase(id)
	_break_acts.erase(id)
	if _away.has(id):
		var rec: Away = _away[id]
		_inside_change(rec.body_id, -1)
		_away.erase(id)


func _on_died(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null:
		return
	if l.claim != "":
		_notify_released(p, l.claim)
		l.claim = ""
	_reset_flags(p, l)
	if p.has_meta(HOOKED_META):
		p.remove_meta(HOOKED_META)
	p.set("errand_hook", Callable())
	_forget(l.id)


# ==============================================================================
#  DER HAKEN (pedestrian._pick_new_target)
# ==============================================================================

## pedestrian ruft das, wenn ein Eingehängter sein Ziel erreicht hat, festsitzt oder seine Wartezeit vorbei ist – mit Token
## (walker.path_token), ein move_to hier ist also bezahlt. true = Laufziel oder Wartezeit (hold_for) gesetzt.
func _errand_hook(p) -> bool:
	if not enabled or p == null or not is_instance_valid(p):
		return false
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null or l.state == S_AWAY:
		return false
	if l.claim != "" or l.state in [S_ENTER, S_EXIT, S_KIOSK, S_HANDED, S_MOVE, S_CLAIMED, S_UNSTICK]:
		# ein anderer Teil führt ihn gerade: stehen bleiben – LANGE, denn jede Rückfrage kostet eine Wegsuch-Marke (hold_for läuft
		# auch unter life_hold ab); wer ihn führt, beendet das Stehen mit seinem nächsten move_to
		_hold_for(p, HELD_WAIT)
		return true
	if is_equal_approx(float(p.speed_factor), 1.0) and not is_equal_approx(l.pace, 1.0):
		p.speed_factor = l.pace   # eigenes Tempo (Panik und Pausen setzen es auf 1 zurück)
	match l.state:
		S_WALK:
			return _walk_end(p, l)
		S_DWELL:
			_end_dwell(p, l)
	return _follow_up(p, l, true)


## Angekommen (oder festgesteckt) – was die Besorgung dort tut.
func _walk_end(p, l: Life) -> bool:
	var pos: Vector3 = (p as Node3D).global_position
	if not l.target.is_finite() or _flat(pos, l.target) > (DOOR_REACH if l.kind in DOOR_KINDS or l.kind == "metro" else ARRIVE_REACH):
		l.tries += 1
		# Weg zu Ende, aber weit vom Ziel: Es liegt auf einer anderen Gehweg-Insel (der Stichprobenvorrat kennt keine Inseln) –
		# ein neuer Versuch endete an derselben Stelle. Nur wer unterwegs festsaß, versucht es noch einmal (Gedränge, Umweg).
		# Der Weg ist hier schon gerechnet (der Bummel-Zweig fragte eben danach): keine neue Wegsuche.
		var ended: bool = l.target.is_finite() and not bool(p.get("parked")) and p.nav_agent.is_navigation_finished()
		if l.target.is_finite() and not ended and l.tries <= WALK_RETRIES:
			if l.tries >= UNSTICK_AFTER and _unstick(p, l):
				return true
			_why("walk:retry")
			p.move_to(l.target)
			return true
		if l.kind in DOOR_KINDS and l.target.is_finite() and _flat(pos, l.target) <= DOOR_STUCK_REACH and _enter_door(p, l):
			return true   # vor der Tür im Gedränge festgesessen: das letzte Stück per Skriptbahn (ohne Kollision)
		_why(("walk:unreachable:" if ended else "walk:gave_up:") + l.kind)
		_finish(p, l)
		return _follow_up(p, l, true)
	_why("arrive:" + l.kind)
	match l.kind:
		"transit":
			if _rng.randf() < TRANSIT_CHAIN:
				var t := _transit_target(p, l, true)
				if t.is_finite():
					_go(p, l, t, true)
					return true
		"window":
			var look: Vector3 = l.poi.get("pos", pos) - (l.poi.get("facing", Vector3.ZERO) as Vector3) * -1.2 + Vector3.UP * 1.5
			_dwell(p, l, DWELL["window"], l.poi.get("facing", Vector3.ZERO), look)
			p.set("idle_turn_scale", 0.3)
			if _rng.randf() < WINDOW_TO_SHOP and l.poi.get("entry") != null:
				l.next_kind = "shop"
				l.next_opts = {"entry": l.poi["entry"]}
			return true
		"bench":
			_dwell(p, l, DWELL["corner"] if String(l.poi.get("kind", "")) == "corner" else DWELL["bench"],
				l.poi.get("facing", Vector3.ZERO), Vector3.INF)
			return true
		"shop", "bar", "home":
			# Gerade geweckt (Schreck in der Nähe, Zeuge – wake_until_ms): kurz vor der Tür warten statt aufzugeben
			var wait := (float(p.wake_until_ms) - float(Time.get_ticks_msec())) / 1000.0
			if wait > 0.0 and wait <= WOKEN_WAIT_MAX and _stash_block(p, l) == "woken":
				_why("enter:wait_woken")
				_hold_for(p, wait + 0.3)
				return true
			if _enter_door(p, l):
				return true
		"metro":
			if _descend(p, l):
				return true
	_finish(p, l)
	return _follow_up(p, l, true)


## Neben dem Netz festgeklemmt (siehe UNSTICK_*): per Skriptbahn auf den ersten Wegpunkt, danach dasselbe Ziel (Warteschlange).
func _unstick(p, l: Life) -> bool:
	if not p.has_method("follow_script_path"):
		return false
	var agent: NavigationAgent3D = p.nav_agent
	var path := agent.get_current_navigation_path()
	if path.is_empty():
		return false
	var pos: Vector3 = (p as Node3D).global_position
	var first := path[0]
	var gap := _flat(first, pos)
	if gap < UNSTICK_MIN or gap > UNSTICK_REACH:
		return false
	_set_hold(p, l, true)
	if not bool(p.follow_script_path(PackedVector3Array([Vector3(first.x, pos.y, first.z)]), SCRIPT_PACE)):
		_set_hold(p, l, false)
		return false
	l.state = S_UNSTICK
	var done := _on_unstuck.bind(p)
	if not p.script_path_done.is_connected(done):
		p.script_path_done.connect(done, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_why("walk:unstick")
	return true


func _on_unstuck(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null or l.state != S_UNSTICK:
		return
	if not l.target.is_finite() or _foreign(p, l):
		_abort(p, l)
		return
	var target := l.target
	var tries := l.tries
	_go(p, l, target, false)   # dasselbe Ziel, jetzt vom Netz aus (Warteschlange, Wegsuch-Token)
	l.tries = tries


## Nächste Besorgung: die schon bestimmte (next_kind), sonst eine gewürfelte, sonst ein Durchgang. false = alter Bummel.
func _follow_up(p, l: Life, direct: bool, no_doors := false) -> bool:
	if l.next_kind != "":
		var kind := l.next_kind
		var opts := l.next_opts
		l.next_kind = ""
		l.next_opts = {}
		if _begin(p, l, kind, opts, direct):
			_count_errand(l)
			return true
	var roll := _roll_kind(p, no_doors)
	if _begin(p, l, roll, {}, direct) or (roll != "transit" and _begin(p, l, "transit", {}, direct)):
		_count_errand(l)
		return true
	return false


## Zählung je Art (stats.errands, stats.kinds) – für Messung und Probe
func _count_errand(l: Life) -> void:
	stats["errands"] = int(stats["errands"]) + 1
	var kinds: Dictionary = stats["kinds"]
	kinds[l.kind] = int(kinds.get(l.kind, 0)) + 1


## Wie _follow_up, aber außerhalb des Hakens (nach dem Herauskommen): Laufziel über die Warteschlange. Klappt gar nichts, steht er
## kurz und fragt dann selbst (hold_for -> Haken).
func _next_queued(p, l: Life, no_doors: bool) -> void:
	l.state = S_IDLE
	if _follow_up(p, l, false, no_doors):
		return
	_set_hold(p, l, false)
	_hold_for(p, 0.5)


## Besorgung kind anfangen. direct: im Haken (Token bezahlt) sofort move_to; sonst über die Warteschlange (_run_moves).
func _begin(p, l: Life, kind: String, opts: Dictionary, direct: bool) -> bool:
	var pos: Vector3 = (p as Node3D).global_position
	match kind:
		"transit":
			if _try_through(p, l, direct):
				return true
			var t := _transit_target(p, l, bool(opts.get("chain", false)))
			if not t.is_finite():
				return false
			l.kind = "transit"
			_go(p, l, t, direct)
			return true
		"wander":
			if _nav == null:
				return false
			var t: Vector3 = _nav.random_point_near(pos, Config.WALK_TARGET_RADIUS)
			if not t.is_finite() or t == Vector3.ZERO:
				return false
			l.kind = "wander"
			l.heading = Vector3.ZERO
			_go(p, l, t, direct)
			return true
		"window", "bench":
			var poi := _free_poi("window" if kind == "window" else "landmark", pos, 60.0 if kind == "window" else 90.0)
			if poi.is_empty() and kind == "bench":
				poi = _free_poi("corner", pos, 45.0)
			if poi.is_empty():
				return false
			_take_poi(l, poi)
			l.kind = kind
			_go(p, l, _jitter(poi["pos"], 0.35 if kind == "window" else 1.6), direct)
			return true
		"phone":
			l.kind = "phone"
			_dwell(p, l, DWELL["phone"], Vector3.ZERO, Vector3.INF)
			_phone(p)
			return true
		"shop", "bar", "home":
			return _begin_door(p, l, kind, opts, direct)
		"metro":
			return _begin_metro(p, l, "", direct)
		"car":
			return _begin_car(p, l)
		"arrival":
			# Parkt, geht in die Bar (Plan): meist eine Tür in der Nähe, sonst weiter durch die Stadt
			if _rng.randf() < ARRIVAL_DOOR:
				var kinds: Array = DOOR_KINDS.duplicate()
				_shuffle(kinds)
				for k: String in kinds:
					if _begin_door(p, l, k, {"radius": ARRIVAL_REACH}, direct):
						return true
			return _begin(p, l, "transit", {}, direct)
	return false


func _go(p, l: Life, target: Vector3, direct: bool) -> void:
	l.target = target
	l.tries = 0
	l.since = _clock
	if is_equal_approx(float(p.speed_factor), 1.0) and not is_equal_approx(l.pace, 1.0):
		p.speed_factor = l.pace
	if direct:
		p.move_to(target)
		l.state = S_WALK
		return
	l.pending = target
	l.state = S_MOVE
	_set_hold(p, l, true)
	if not _moves.has(l):
		_moves.append(l)


## Warteschlange der Laufbefehle außerhalb des Hakens: höchstens MOVES_PER_FRAME je Physikbild und nur mit Wegsuch-Token.
func _run_moves() -> void:
	var n := 0
	while n < MOVES_PER_FRAME and not _moves.is_empty():
		var l: Life = _moves[0]
		var p = l.person
		if p == null or not is_instance_valid(p) or l.state != S_MOVE or not l.pending.is_finite() or not _lives.has(l.id):
			_moves.pop_front()
			continue
		if _foreign(p, l):
			_moves.pop_front()
			_abort(p, l)   # inzwischen Panik, Kontrolle, Pause …: kein move_to (es beendete etwa die Flucht ohne Navigation)
			continue
		if not _take_token():
			return
		_moves.pop_front()
		_set_hold(p, l, false)
		p.move_to(l.pending)
		l.target = l.pending
		l.pending = Vector3.INF
		l.state = S_WALK
		n += 1


## Ein Token des gemeinsamen Wegsuch-Eimers (walker.path_token: 5/s, Vorrat 3, höchstens 1 je Physikbild). Ohne ihn (älterer
## walker.gd): höchstens einer je Physikbild.
func _take_token() -> bool:
	var ok := false
	if _token_fn:
		ok = bool(_walker_script.call("path_token"))
	else:
		var frame := Engine.get_physics_frames()
		ok = frame != _token_frame
		if ok:
			_token_frame = frame
	if ok:
		stats["path_tokens"] = int(stats["path_tokens"]) + 1
	return ok


# ==============================================================================
#  ARTEN
# ==============================================================================

func _roll_kind(p, no_doors := false) -> String:
	var factors: Dictionary = DISTRICT_FACTORS.get(Districts.at_position((p as Node3D).global_position), {})
	var room := _stash_room() and LifePois.count() > 0
	var pool: Array = []
	var total := 0.0
	for kind: String in WEIGHTS:
		if kind in DOOR_KINDS and (no_doors or not room):
			continue
		if kind == "metro" and (_kiosks == null or not is_instance_valid(_kiosks) or not _kiosks.has_method("pick")):
			continue
		if kind == "car" and (_street_crime == null or not is_instance_valid(_street_crime) or not _street_crime.has_method("request_owner")):
			continue
		if (kind == "window" or kind == "bench") and LifePois.count() == 0:
			continue
		var w := float(WEIGHTS[kind]) * float(factors.get(kind, 1.0))
		pool.append([kind, w])
		total += w
	var roll := _rng.randf() * total
	for item: Array in pool:
		roll -= float(item[1])
		if roll <= 0.0:
			return String(item[0])
	return "transit"


## Ziel eines Durchgangs: 80 m voraus (gestreut), aus dem Stichprobenvorrat der Navigation – keine Serverabfrage.
func _transit_target(p, l: Life, chain: bool) -> Vector3:
	if _nav == null:
		return Vector3.INF
	var pos: Vector3 = (p as Node3D).global_position
	var dir := Vector3.ZERO
	if chain and l.heading != Vector3.ZERO:
		dir = l.heading.rotated(Vector3.UP, _rng.randf_range(-0.45, 0.45))
	else:
		var v: Vector3 = p.velocity
		v.y = 0.0
		dir = v.normalized() if v.length_squared() > 0.09 else -(p as Node3D).global_transform.basis.z
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = Vector3.FORWARD
		dir = dir.normalized().rotated(Vector3.UP, _rng.randf_range(-1.6, 1.6))
	var t: Vector3 = _nav.random_point_near(pos + dir * TRANSIT_AHEAD, TRANSIT_SPREAD)
	if _flat(t, pos) < TRANSIT_MIN:
		t = _nav.random_point_near(pos + dir * TRANSIT_AHEAD * 1.5, TRANSIT_SPREAD)
	if not t.is_finite() or t == Vector3.ZERO:
		return Vector3.INF
	var heading := t - pos
	heading.y = 0.0
	l.heading = heading.normalized() if heading.length_squared() > 0.01 else Vector3.ZERO
	return t


func _begin_door(p, l: Life, kind: String, opts: Dictionary, direct: bool) -> bool:
	if not _stash_room():
		return false
	var pos: Vector3 = (p as Node3D).global_position
	var poi := {}
	var entry: Variant = opts.get("entry")
	if entry != null:
		poi = LifePois.door_poi(entry)
		if not poi.is_empty() and not _door_ok(poi):
			poi = {}
	else:
		poi = _pick_door(kind, pos, float(opts.get("radius", DOOR_SEARCH)))
	if poi.is_empty():
		return false
	l.kind = kind
	l.entry = poi["entry"]
	l.door = poi["pos"]
	p.set_meta(BUSY_META, kind)
	_go(p, l, poi["pos"], direct)
	return true


## Eine Tür der Art im Bild (Rand DOOR_VIEW_MARGIN), nicht versiegelt, nicht voll – zufällig unter den drei nächsten.
func _pick_door(kind: String, pos: Vector3, radius: float) -> Dictionary:
	var tags: Array = DOOR_TAGS.get(kind, [])
	var poi_kind := "door_home" if kind == "home" else "door_public"
	var ok: Array = []
	for poi: Dictionary in LifePois.query(poi_kind, pos, radius, 12):
		if not (String(poi["tag"]) in tags) or not _door_ok(poi):
			continue
		ok.append(poi)
		if ok.size() >= 3:
			break
	if ok.is_empty():
		return {}
	return ok[_rng.randi() % ok.size()]


func _door_ok(poi: Dictionary) -> bool:
	if bool(poi["dead"]) or int(poi["users"]) >= int(poi["cap"]):
		return false
	var entry = poi["entry"]
	if entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body) or _sealed(entry) or PlayerHq.is_hq(entry):
		return false
	return _in_view(poi["pos"], DOOR_VIEW_MARGIN)


## TÜR: per Skriptbahn vom Tür-Punkt INSIDE_DEPTH hinter die Fassade, am Ende versteckt (_on_enter_done). life_hold vorher!
func _enter_door(p, l: Life) -> bool:
	var entry = l.entry
	if entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body) or _sealed(entry):
		_why("enter:no_house")
		return false
	if not _stash_room() or not p.has_method("follow_script_path"):
		_why("enter:full")
		return false
	var block := _stash_block(p, l)
	if block != "":
		_why("enter:" + block)
		return false
	var inside := LifePois.door_inside_point(entry)
	if not inside.is_finite():
		_why("enter:no_inside")
		return false
	var y: float = (p as Node3D).global_position.y
	var door := Vector3(l.door.x, y, l.door.z)
	inside.y = y
	_set_hold(p, l, true)
	if not bool(p.follow_script_path(PackedVector3Array([door, inside]), SCRIPT_PACE)):
		_set_hold(p, l, false)
		_why("enter:no_path")
		return false
	l.state = S_ENTER
	var done := _on_enter_done.bind(p)
	if not p.script_path_done.is_connected(done):
		p.script_path_done.connect(done, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	_door_sfx(door)
	return true


func _on_enter_done(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null or l.state != S_ENTER:
		return
	var result := int(p.get("script_path_result"))
	var block := _stash_block(p, l) if result == 1 else "path_%d" % result
	if block == "":   # walker.SCRIPT_PATH_DONE und frei
		if _stash_now(p, l, "door", {"entry": l.entry, "stay": l.kind}):
			return
	_why("enter_done:" + block)
	if result == 1 and l.door.is_finite():
		(p as Node3D).global_position = Vector3(l.door.x, (p as Node3D).global_position.y, l.door.z)   # nicht in der Wand lassen
	_abort(p, l)


func _begin_metro(p, l: Life, exit_hint: String, direct: bool) -> bool:
	if _kiosks == null or not is_instance_valid(_kiosks) or not _kiosks.has_method("pick"):
		return false
	var pos: Vector3 = (p as Node3D).global_position
	var id := String(_kiosks.pick(pos, KIOSK_REACH))
	if id == "":
		return false
	return _begin_metro_at(p, l, id, exit_hint, direct)


func _begin_metro_at(p, l: Life, id: String, exit_hint: String, direct: bool) -> bool:
	var stand := _kiosk_stand(id)
	if not stand.is_finite() or not _in_view(stand, DOOR_VIEW_MARGIN):
		return false
	l.kind = "metro"
	l.kiosk = id
	l.exit_hint = exit_hint
	l.through = exit_hint != ""
	l.through_delay = -1.0
	p.set_meta(BUSY_META, "metro")
	_go(p, l, stand, direct)
	return true


## DURCHWEG (Plan AP4): Langer Durchgang, Kiosk A nah bei der Person, Partner B nah am Ziel -> unten durch, oben bei B wieder heraus
## (LifeKiosks.plan_through: {"a", "b", "route", "delay"}; versteckt für delay Sekunden, Ausgang-Hinweis B).
func _try_through(p, l: Life, direct: bool) -> bool:
	if _kiosks == null or not is_instance_valid(_kiosks) or not _kiosks.has_method("plan_through") or _rng.randf() > THROUGH_CHANCE:
		return false
	var pos: Vector3 = (p as Node3D).global_position
	var probe := Life.new()
	var t := _transit_target(p, probe, false)
	if not t.is_finite() or _flat(t, pos) < THROUGH_MIN:
		return false
	var plan: Variant = _kiosks.plan_through(pos, t)
	if not (plan is Dictionary) or (plan as Dictionary).is_empty():
		return false
	var d: Dictionary = plan
	var a := String(d.get("a", ""))
	var b := String(d.get("b", ""))
	if a == "" or b == "":
		return false
	if not _begin_metro_at(p, l, a, b, direct):
		return false
	l.through_delay = float(d.get("delay", -1.0))
	return true


func _descend(p, l: Life) -> bool:
	if _kiosks == null or not is_instance_valid(_kiosks) or not _kiosks.has_method("descend") or not _may_stash(p, l):
		return false
	var opts := {}
	if l.exit_hint != "":
		opts["exit_hint"] = l.exit_hint
	if l.through:
		opts["through"] = true
		if l.through_delay > 0.0:
			opts["until_s"] = l.through_delay
	_set_hold(p, l, true)
	if not bool(_kiosks.descend(p, l.kiosk, opts)):
		_set_hold(p, l, false)
		return false
	l.state = S_KIOSK
	return true


## LifeKiosks meldet: down = die Person ist unten versteckt (LifeKiosks rief dafür selbst stash(p, "kiosk", …)) – nichts zu tun;
## sonst steht sie wieder frei auf der Straße (aufgetaucht, abgebrochen, wieder hinauf) -> nächste Besorgung, bei Fremdübernahme
## (Panik, Kontrolle …) nur aufräumen.
func _on_kiosk_finished(p, _id: String, down: bool) -> void:
	if down or p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null or l.state == S_AWAY:
		return
	l.kiosk = ""
	l.exit_hint = ""
	l.through = false
	if l.claim != "" or _foreign(p, l):
		if l.claim == "":
			_abort(p, l)
		return
	_next_queued(p, l, true)


func _begin_car(p, l: Life) -> bool:
	if _street_crime == null or not is_instance_valid(_street_crime) or not _street_crime.has_method("request_owner"):
		return false
	var pos: Vector3 = (p as Node3D).global_position
	var best = null
	if _street_crime.has_method("owner_car_near"):
		best = _street_crime.owner_car_near(pos, CAR_REACH, DOOR_VIEW_MARGIN)   # dieselben Regeln wie die Halter, ohne Wegprobe
	elif _traffic != null and is_instance_valid(_traffic):
		var best_d := CAR_REACH
		for car in _traffic.awake:
			if not car.parked or car.flyer or car.asleep or car.driver != null or not car.occupants.is_empty():
				continue
			if String(car.type_name) in CAR_NO_TYPES or not is_instance_valid(car.node) or not car.node.visible:
				continue
			var at: Vector3 = car.node.global_position
			var d := _flat(at, pos)
			if d >= best_d or d < 3.0 or not _in_view(at, DOOR_VIEW_MARGIN):
				continue
			best = car
			best_d = d
	if best == null:
		return false
	_reset_flags(p, l)   # sauber übergeben: kein life_hold, kein resting, keine Bindung (street_crime führt ihn jetzt)
	if bool(p.get("parked")) and p.has_method("unpark"):
		p.unpark()   # street_crime nimmt keinen Geparkten (_owner_person_ok)
	if not bool(_street_crime.request_owner(p, best)):
		return false
	l.kind = "car"
	l.state = S_HANDED
	l.since = _clock
	return true


# ==============================================================================
#  VERWEILEN
# ==============================================================================

func _dwell(p, l: Life, span: Vector2, facing: Vector3, look: Vector3) -> void:
	l.state = S_DWELL
	_set_hold(p, l, false)
	if facing != Vector3.ZERO:
		_face(p, facing)
	if look.is_finite():
		p.set("look_point", look)
	p.set("resting", true)
	l.rested = true
	_hold_for(p, _rng.randf_range(span.x, span.y))


func _end_dwell(p, l: Life) -> void:
	if l.rested:
		p.set("resting", false)
		p.set("look_point", Vector3.INF)
		p.set("idle_turn_scale", 1.0)
		l.rested = false
	_release_poi(l)
	l.state = S_IDLE
	l.kind = ""


func _phone(p) -> void:
	var rig: Variant = p.get("rig")
	if not (rig is Dictionary):
		return
	var d: Dictionary = rig
	if d.get("phone") == null or not (d.get("idle") is Dictionary):
		return
	(d["idle"] as Dictionary)["phone"] = _rng.randf_range(DWELL["phone"].x, DWELL["phone"].y)


# ==============================================================================
#  ABBRUCH, ENDE
# ==============================================================================

## Hat ein anderes System übernommen? (Kontrolle, Gefecht, Panik, Bekehrung, Psycho, Pause, Wagen …)
func _foreign(p, l: Life) -> bool:
	return _foreign_why(p, l) != ""


## Grund der Fremdübernahme ("" = keiner) – für stats.why (Messung, Probe)
func _foreign_why(p, l: Life) -> String:
	if p.is_dead or p.is_down:
		return "down"
	if p.persuaded_by != null:
		return "persuaded"
	if p.controlled and not l.own_controlled:
		if p.hold_still or p.hands_up:
			return "check"
		if l.claim == "" and BreakRoles.on_break(p):
			return "break"
		if p.has_meta("inspecting"):
			return "inspect"
		return "controlled"
	if p.hold_still or p.hands_up:
		return "check"
	if p.in_combat:
		return "combat"
	if p.panic_time > 0.0 or (p.run_dir as Vector3) != Vector3.ZERO:
		return "panic"
	if p.convert_time > 0.0 or p.psycho_time > 0.0:
		return "psycho"
	if p.in_vehicle != null or p.boarding != null:
		return "vehicle"
	if l.state != S_ENTER and l.state != S_EXIT and l.state != S_KIOSK and p.displaced:
		return "displaced"
	if l.claim == "" and BreakRoles.on_break(p):
		return "break"
	return ""


func _why(key: String) -> void:
	var why: Dictionary = stats["why"]
	why[key] = int(why.get(key, 0)) + 1


## Besorgung sofort beenden (Fremdübernahme): Merker, Punkt und Bindung zurück, auf einer Skriptbahn vor die Tür.
func _abort(p, l: Life) -> void:
	if l.claim != "":
		_notify_released(p, l.claim)
		l.claim = ""
	if l.state in [S_ENTER, S_EXIT, S_UNSTICK] and p.has_method("is_on_script_path") and p.is_on_script_path():
		p.cancel_script_path()
		if l.state != S_UNSTICK and l.door.is_finite():
			(p as Node3D).global_position = Vector3(l.door.x, (p as Node3D).global_position.y, l.door.z)
	_reset_flags(p, l)
	_moves.erase(l)
	l.state = S_IDLE
	l.kind = ""
	l.target = Vector3.INF
	l.pending = Vector3.INF
	l.entry = null
	l.door = Vector3.INF
	l.kiosk = ""
	l.exit_hint = ""
	l.through = false
	l.next_kind = ""
	l.next_opts = {}
	stats["aborted"] = int(stats["aborted"]) + 1


## Besorgung regulär zu Ende (next_kind bleibt stehen).
func _finish(p, l: Life) -> void:
	if l.rested:
		p.set("resting", false)
		p.set("look_point", Vector3.INF)
		p.set("idle_turn_scale", 1.0)
		l.rested = false
	_set_hold(p, l, false)
	if p.has_meta(BUSY_META) and l.claim == "":
		p.remove_meta(BUSY_META)
	_release_poi(l)
	_moves.erase(l)
	l.state = S_IDLE
	l.kind = ""
	l.target = Vector3.INF
	l.pending = Vector3.INF
	l.entry = null
	l.door = Vector3.INF
	l.tries = 0


func _reset_flags(p, l: Life) -> void:
	if "resting" in p:
		p.set("resting", false)
		p.set("look_point", Vector3.INF)
		p.set("idle_turn_scale", 1.0)
	l.rested = false
	_set_hold(p, l, false)
	if "life_hold" in p:
		p.set("life_hold", false)   # auch, was eine Gruppe gesetzt hat
	if p.has_meta(BUSY_META):
		p.remove_meta(BUSY_META)
	_release_poi(l)


## life_hold (AP1). Ohne ihn (älterer pedestrian.gd) hält controlled den Bummel an – nur als Rückfall.
func _set_hold(p, l: Life, on: bool) -> void:
	if "life_hold" in p:
		p.set("life_hold", on)
		l.held = on
		return
	if on and not p.controlled:
		p.controlled = true
		l.own_controlled = true
	elif not on and l.own_controlled:
		p.controlled = false
		l.own_controlled = false
	l.held = on


func _hold_for(p, seconds: float) -> void:
	if p.has_method("hold_for"):
		p.hold_for(seconds)
	else:
		p.set("_wait_time", seconds)


func _notify_released(p, owner: String) -> void:
	if owner == "groups" and _groups != null and is_instance_valid(_groups) and _groups.has_method("on_released"):
		_groups.on_released(p)
	elif owner == "scenes":
		# Straßenszenen (street_scenes.gd, Knoten main.street_scenes) erben das Verfahren der Grüppchen
		var scenes: Variant = _main.get("street_scenes") if _main != null else null
		if scenes is Object and is_instance_valid(scenes) and (scenes as Object).has_method("on_released"):
			(scenes as Object).call("on_released", p)


# ==============================================================================
#  VERSTECKEN UND HERAUSKOMMEN
# ==============================================================================

## Darf er jetzt verschwinden? Frei, wach seit einer Weile, keine Pause, keine fremden Merker (siehe Kopf).
func _may_stash(p, l: Life) -> bool:
	return _stash_block(p, l) == ""


## Was hält ihn draußen? "" = nichts (Gründe für stats.why)
func _stash_block(p, l: Life) -> String:
	if p == null or not is_instance_valid(p) or p.is_dead or p.is_down:
		return "down"
	if p.persuaded_by != null or p.is_in_group("followers"):
		return "follower"
	if p.controlled and not l.own_controlled:
		return "controlled"
	if p.hold_still or p.hands_up or p.in_combat or p.in_vehicle != null or p.boarding != null:
		return "busy"
	if p.panic_time > 0.0 or p.convert_time > 0.0 or p.psycho_time > 0.0:
		return "panic"
	if p.displaced:
		return "displaced"
	if int(p.wake_until_ms) > Time.get_ticks_msec():
		return "woken"
	if BreakRoles.on_break(p):
		return "break"
	for meta: String in FOREIGN_METAS:
		if p.has_meta(meta):
			return "meta:" + meta
	return ""


func _stash_room() -> bool:
	return _away.size() < _stash_max()


func _stash_max() -> int:
	var population: int = (_crowd.pedestrians.size() if _crowd != null else 0) + _away.size()
	return maxi(STASH_MIN, roundi(float(population) * STASH_SHARE))


func _stash_now(p, l: Life, kind: String, where: Dictionary) -> bool:
	var id := (p as Object).get_instance_id()
	if _away.has(id):
		return false
	var span: Vector2 = STAY.get(String(where.get("stay", kind)), STAY["far"])
	var until_s := float(where.get("until_s", _rng.randf_range(span.x, span.y)))
	if l.claim != "":
		_notify_released(p, l.claim)
		l.claim = ""
	_reset_flags(p, l)
	_moves.erase(l)
	BreakRoles.unregister(p)   # versteckt macht niemand Pause; beim Herauskommen meldet _unhide ihn wieder an
	p.velocity = Vector3.ZERO
	p.nav_agent.velocity = Vector3.ZERO
	p.nav_agent.avoidance_enabled = false
	p.visible = false
	p.collision_layer = 0
	p.displaced = true
	p.asleep = false   # versteckt ist nicht „ruhend“ – process_mode hält ihn an, activity_manager sieht ihn nicht mehr
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_crowd.pedestrians.erase(p)
	_crowd.awake.erase(p)
	p.set_meta(AWAY_META, true)
	var rec := Away.new()
	rec.person = p
	rec.id = id
	rec.kind = kind
	rec.entry = where.get("entry", null)
	rec.body_id = _body_id(rec.entry)
	rec.kiosk = String(where.get("id", ""))
	rec.exit_hint = String(where.get("exit_hint", ""))
	rec.until = _clock + until_s
	rec.since = _clock
	rec.role = String(p.role)
	_away[id] = rec
	_inside_change(rec.body_id, 1)
	l.state = S_AWAY
	l.kind = ""
	l.target = Vector3.INF
	l.entry = null
	l.door = Vector3.INF
	l.kiosk = ""
	l.through = false
	l.next_kind = ""
	if kind == "door" or kind == "kiosk":
		stats["entered"] = int(stats["entered"]) + 1
	stats["stash"] = _away.size()
	person_stashed.emit(p, kind)
	return true


## Sichtbar an at (Blick facing), zurück in die Listen der Stadt, bei breaks wieder angemeldet. Steht danach (life_hold).
func _unhide(p, rec: Away, at: Vector3, facing: Vector3) -> void:
	_away.erase(rec.id)
	_inside_change(rec.body_id, -1)
	if p.has_meta(AWAY_META):
		p.remove_meta(AWAY_META)
	(p as Node3D).global_position = at
	if facing != Vector3.ZERO:
		(p as Node3D).rotation.y = atan2(-facing.x, -facing.z)
	p.displaced = false
	p.collision_layer = Config.LAYER_AGENTS
	p.visible = true
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.nav_agent.avoidance_enabled = true
	p.velocity = Vector3.ZERO
	p.asleep = false
	if p.has_method("park"):
		p.park()   # das Laufziel von vor dem Verstecken gilt nicht mehr – stehen, ohne eine Wegsuche anzustoßen
	if not _crowd.pedestrians.has(p):
		_crowd.pedestrians.append(p)
	if not _crowd.awake.has(p):
		_crowd.awake.append(p)
	BreakRoles.register_street(p)
	stats["stash"] = _away.size()


## FEED (siehe Kopf): zu wenige im Bild -> einer kommt heraus (Tür oder Kiosk im Bild). Wer seine Zeit hinter sich hat und dessen
## eigene Tür im Bild liegt, kommt auch darüber hinaus (wenn der Vorrat fast voll ist), sonst stünde jede Tür für immer zu.
func _feed_step(dt: float) -> void:
	_feed -= dt
	if _feed > 0.0 or not _cam.is_finite():
		return
	# Weit unter dem Ziel (Durchgänge laufen schneller aus dem Bild, als einer je 1,5–3 s nachkommt – gemessen 5–7 frei im Bild
	# statt 8): schneller nachlegen. Derselbe eine Wurf, nur kürzer – die Zufallsfolge bleibt gleich.
	var rush := view_target - _n_view >= FEED_RUSH_DEFICIT
	_feed = _rng.randf_range(FEED_EVERY.x, FEED_EVERY.y) * (FEED_RUSH if rush else 1.0)
	var below := _n_view < view_target + FEED_AIM
	# WECHSEL (Plan: „Wer seine Wartezeit hinter sich hat, kommt bevorzugt aus seiner eigenen Tür, wenn die im Bild liegt“): auch
	# ohne Mangel, solange das Bild nicht schon FEED_SLACK über dem Ziel liegt – sonst blieben Türen im Bild zu, sobald es voll ist
	# (vorher nur bei fast vollem Vorrat: gemessen 2,1 Tür-Übergänge je Minute im Bild statt ≥ 6)
	var turnover := _n_view < view_target + FEED_SLACK or _away.size() >= roundi(_stash_max() * 0.7)
	if not below and not turnover:
		return
	if below and _kiosk_feed():
		_why("feed:kiosk")
		return
	var doors := _doors_in_view()
	if doors.is_empty():
		_why("feed:no_door")
		return
	var rec := _pick_away(doors, below, "")
	if rec == null and below:
		rec = _absorb_one(false)
	if rec == null:
		_why("feed:nobody" if below else "feed:no_turnover")
		return
	var door := _door_of_rec(rec, doors)
	if door.is_empty():
		if not below:
			return
		door = doors[_rng.randi() % doors.size()]
	_why("feed:door" if _emerge_door(rec, door) else "feed:door_failed")


## Unten versteckt mit Ausgang an einem Kiosk im Bild (Durchweg, Metro) – oder irgendwer, wenn ein Kiosk im Bild liegt.
func _kiosk_feed() -> bool:
	if _kiosks == null or not is_instance_valid(_kiosks) or not _kiosks.has_method("emerge") or _passages == null:
		return false
	var kiosks := LifePois.query("kiosk", _cam, FEED_DOORS_RADIUS, 6)
	var visible: Array = []
	for poi: Dictionary in kiosks:
		if _in_view(poi["pos"], DOOR_VIEW_MARGIN):
			visible.append(poi)
	if visible.is_empty():
		return false
	var chosen: Away = null
	var at := ""
	for rec: Away in _away.values():
		if rec.kind != "kiosk" or rec.until > _clock:
			continue
		for poi: Dictionary in visible:
			if String(poi["tag"]) == rec.exit_hint or String(poi["tag"]) == rec.kiosk:
				chosen = rec
				at = String(poi["tag"])
				break
		if chosen != null:
			break
	if chosen == null:
		if _rng.randf() > 0.25:
			return false
		chosen = _pick_away([], true, "")
		if chosen == null:
			return false
		at = String((visible[_rng.randi() % visible.size()] as Dictionary)["tag"])
	return _emerge_kiosk(chosen, at)


func _emerge_kiosk(rec: Away, id: String) -> bool:
	var p = rec.person
	var l := _life(p)
	if l == null or not is_instance_valid(p):
		return false
	var stand := _kiosk_stand(id)
	if _kiosks.has_method("bottom_point"):
		var bottom: Variant = _kiosks.bottom_point(id)
		if bottom is Vector3 and (bottom as Vector3).is_finite():
			stand = bottom   # unten im Schacht – emerge setzt sie dort ohnehin hin; so steht sie kein Bild lang oben
	if not stand.is_finite():
		return false
	var kind := rec.kind
	var keep := {"id": rec.kiosk, "exit_hint": rec.exit_hint, "entry": rec.entry, "until_s": maxf(rec.until - _clock, 5.0)}
	_unhide(p, rec, stand, Vector3.ZERO)
	l.state = S_KIOSK
	l.kiosk = id
	_set_hold(p, l, true)
	if not bool(_kiosks.emerge(p, id)):
		_stash_now(p, l, kind, keep)   # Kiosk gerade nicht frei: wieder hinein, ohne dass ein Bild dazwischen lief
		return false
	stats["emerged"] = int(stats["emerged"]) + 1
	person_emerged.emit(p, "kiosk")
	return true


## Türen im Bild, aus denen gerade jemand kommen darf (eingerastet, nicht versiegelt, nicht eben erst benutzt).
func _doors_in_view() -> Array:
	# Die Abfrage um den Pivot (~0,4 ms, sie sieht bei 95 m fast die ganze Halbstadt) nur neu, wenn der Pivot DOOR_CACHE_MOVE weiter
	# ist oder DOOR_CACHE_AGE um ist (Wohnhaustüren rasten nach und nach ein); Bild, Sperre und Haus prüft jeder Aufruf selbst.
	if not _door_cache_at.is_finite() or _flat(_cam, _door_cache_at) > DOOR_CACHE_MOVE or _clock - _door_cache_clock > DOOR_CACHE_AGE:
		_door_cache_at = _cam
		_door_cache_clock = _clock
		_door_cache = LifePois.query("door_public", _cam, FEED_DOORS_RADIUS, 24)
		_door_cache.append_array(LifePois.query("door_home", _cam, FEED_DOORS_RADIUS, 24))
	var out: Array = []
	for poi: Dictionary in _door_cache:
		var entry = poi["entry"]
		if bool(poi["dead"]) or entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body) or _sealed(entry):
			continue
		if float(_door_cool.get(_body_id(entry), 0.0)) > _clock:
			continue
		if _in_view(poi["pos"], DOOR_VIEW_MARGIN):
			out.append(poi)
	return out


## Wen holen? Abgelaufene mit eigener Tür im Bild zuerst, dann (nur wenn das Bild zu leer ist) Abgelaufene, dann irgendwer.
## kind "car": bevorzugt, wer „fern“ oder schon im Wagen war.
func _pick_away(doors: Array, below: bool, kind: String) -> Away:
	var best: Away = null
	var best_score := -INF
	for rec: Away in _away.values():
		var p = rec.person
		if p == null or not is_instance_valid(p):
			continue
		if rec.kind == "kiosk" and doors.size() > 0:
			continue   # Unten im Tunnel: kommt am Kiosk heraus (_kiosk_feed), nicht aus einer Haustür
		var expired := rec.until <= _clock
		var own := not _door_of_rec(rec, doors).is_empty()
		if not below and not (expired and own):
			continue
		var score := (4.0 if own else 0.0) + (2.0 if expired else 0.0) + minf(_clock - rec.since, 600.0) * 0.001
		if kind == "car" and (rec.kind == "far" or rec.kind == "car"):
			score += 1.0
		if score > best_score:
			best_score = score
			best = rec
	return best


func _door_of_rec(rec: Away, doors: Array) -> Dictionary:
	if rec.body_id == 0:
		return {}
	for poi: Dictionary in doors:
		if _body_id(poi["entry"]) == rec.body_id:
			return poi
	return {}


## Aus der Tür: am Innenpunkt sichtbar (hinter der Fassade), per Skriptbahn vor die Tür, dann eine Besorgung (_on_exit_done).
func _emerge_door(rec: Away, poi: Dictionary) -> bool:
	var p = rec.person
	var l := _life(p)
	if l == null or not is_instance_valid(p):
		return false
	var entry = poi["entry"]
	var inside := LifePois.door_inside_point(entry)
	if not inside.is_finite():
		return false
	var spot: Vector3 = poi["pos"]
	var door := Vector3(spot.x, inside.y, spot.z)
	var out_dir: Vector3 = -(poi["facing"] as Vector3)
	_unhide(p, rec, inside, out_dir)
	l.entry = entry
	l.door = door
	l.state = S_EXIT
	_set_hold(p, l, true)
	_door_cool[_body_id(entry)] = _clock + DOOR_COOLDOWN
	if p.has_method("follow_script_path") and bool(p.follow_script_path(PackedVector3Array([door]), SCRIPT_PACE)):
		var done := _on_exit_done.bind(p)
		if not p.script_path_done.is_connected(done):
			p.script_path_done.connect(done, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	else:
		(p as Node3D).global_position = door
		_on_exit_done.call_deferred(p)
	_door_sfx(door)
	stats["emerged"] = int(stats["emerged"]) + 1
	person_emerged.emit(p, "door")   # der Weg hinaus (auch wer als ferner Schläfer „drinnen“ war, kommt sichtbar aus der Tür)
	return true


func _on_exit_done(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	var l: Life = _lives.get((p as Object).get_instance_id())
	if l == null or l.state != S_EXIT:
		return
	l.entry = null
	_next_queued(p, l, true)   # gerade aus einer Tür: nicht gleich in die nächste


## Vorrat unter ABSORB_SHARE: ein ferner, freier Schläfer geht „hinein“ – eingefrorene Figuren am Stadtrand werden zu Leuten
## drinnen, die später im Bild aus einer Tür kommen.
func _absorb_step() -> void:
	if _away.size() >= maxi(4, roundi(_stash_max() * ABSORB_SHARE)):
		return
	_absorb_one(false)


## Einen fernen Schläfer verstecken (rollende Suche, FAR_SCAN je Aufruf; force: die ganze Liste). Rückgabe: sein Eintrag.
func _absorb_one(force: bool) -> Away:
	var list: Array = _crowd.pedestrians
	if list.is_empty():
		return null
	var n := list.size() if force else mini(FAR_SCAN, list.size())
	for i in n:
		_far_at = (_far_at + 1) % list.size()
		var p = list[_far_at]
		if not is_instance_valid(p) or not bool(p.asleep):
			continue
		var l: Life = _lives.get((p as Object).get_instance_id())
		if l == null or l.claim != "" or not (l.state in [S_IDLE, S_WALK]) or not _far((p as Node3D).global_position):
			continue
		if not _may_stash(p, l):
			continue
		if _stash_now(p, l, "far", {}):
			stats["relocated"] = int(stats["relocated"]) + 1
			return _away.get(l.id)
		return null
	return null


func _far(pos: Vector3) -> bool:
	if _in_view(pos, FAR_MARGIN):
		return false
	for a: Vector3 in _agents_pos:
		if _flat(pos, a) < FAR_AGENT:
			return false
	return true


## EINSTURZ: Wer in dem Haus versteckt war, ist verschüttet (keine Leiche, Ersatz über den Nachschub); wer gerade durch die Tür
## geht, bleibt draußen.
func _on_building_removed(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	LifePois.forget_body(body)
	var bid := body.get_instance_id()
	for rec: Away in _away.values().duplicate():
		if rec.body_id != bid:
			continue
		var p = rec.person
		_away.erase(rec.id)
		_inside_change(rec.body_id, -1)
		_lives.erase(rec.id)
		if p != null and is_instance_valid(p):
			var role := rec.role
			_crowd.remove_person(p)
			if _crowd.has_method("queue_respawn"):
				_crowd.queue_respawn(role)
		stats["buried"] = int(stats["buried"]) + 1
	for l: Life in _lives.values():
		if l.state in [S_ENTER, S_EXIT] and _body_id(l.entry) == bid and is_instance_valid(l.person):
			_abort(l.person, l)
	stats["stash"] = _away.size()


# ==============================================================================
#  START (vor dem ersten Bild)
# ==============================================================================

func _prestage() -> void:
	if _prestaged or _crowd == null or not _cam.is_finite():
		return
	_prestaged = true
	_supervise()
	# 1. Bild auffüllen: ferne Schläfer an Gehwegpunkte im Bild (niemand sieht es)
	var need := view_target - _n_view
	var tries := 0
	while need > 0 and tries < PRESTAGE_TRIES and _nav != null:
		tries += 1
		var spot: Vector3 = _nav.random_point_near(_cam, 45.0)
		if not spot.is_finite() or not _in_view(spot, -4.0):
			continue
		var p = _far_sleeper()
		if p == null:
			break
		var l := _life(p)
		(p as Node3D).global_position = spot + Vector3.UP * 0.2
		if p.has_method("park"):
			p.park()
		_next_queued(p, l, false)
		need -= 1
		stats["relocated"] = int(stats["relocated"]) + 1
	# 2. Vorrat halb füllen – mit Häusern um die Kamera, aus deren Türen sie bald kommen
	var doors := LifePois.query("door_public", _cam, 120.0, 32)
	doors.append_array(LifePois.query("door_home", _cam, 120.0, 16))
	var fill := roundi(_stash_max() * PRESTAGE_STASH_SHARE)
	var guard := 0
	while _away.size() < fill and guard < fill * 2:
		guard += 1
		var rec := _absorb_one(true)
		if rec == null:
			break
		if not doors.is_empty():
			var poi: Dictionary = doors[_rng.randi() % doors.size()]
			rec.entry = poi["entry"]
			_inside_change(rec.body_id, -1)
			rec.body_id = _body_id(rec.entry)
			_inside_change(rec.body_id, 1)
			rec.kind = "door"
		rec.until = _clock + _rng.randf_range(5.0, 60.0)
	# 3. Ein Teil steht schon mitten in der Pause (breaks.prestage)
	var breaks := _breaks_node()
	if breaks != null and breaks.has_method("prestage"):
		var here: Array = []
		for p in _crowd.awake:
			if is_instance_valid(p) and is_hooked(p) and _in_view((p as Node3D).global_position, COUNT_MARGIN):
				here.append(p)
		_shuffle(here)
		var want := roundi(here.size() * PRESTAGE_BREAK_SHARE)
		for p in here:
			if want <= 0:
				break
			var l := _life(p)
			if l == null or l.state in [S_MOVE, S_ENTER, S_EXIT, S_KIOSK, S_UNSTICK]:
				continue
			if bool(breaks.prestage(p)):
				want -= 1


func _far_sleeper():
	for i in _crowd.pedestrians.size():
		_far_at = (_far_at + 1) % _crowd.pedestrians.size()
		var p = _crowd.pedestrians[_far_at]
		if not is_instance_valid(p) or not bool(p.asleep):
			continue
		var l: Life = _lives.get((p as Object).get_instance_id())
		if l == null or l.claim != "" or not (l.state in [S_IDLE, S_WALK]) or not _far((p as Node3D).global_position):
			continue
		if _may_stash(p, l):
			return p
	return null


# ==============================================================================
#  PAUSEN (Mittag -> Bar)
# ==============================================================================

func _connect_breaks() -> void:
	var node := _breaks_node()
	if node == null:
		return
	if node.has_signal("break_started") and not node.break_started.is_connected(_on_break_started):
		node.break_started.connect(_on_break_started)
	if node.has_signal("break_ended") and not node.break_ended.is_connected(_on_break_ended):
		node.break_ended.connect(_on_break_ended)


func _breaks_node() -> Node:
	if _breaks != null and is_instance_valid(_breaks):
		return _breaks
	var script := BreakRoles.breaks()
	if script == null:
		return null
	var node: Variant = script.call("instance")
	_breaks = node if node is Node else null
	return _breaks


func _on_break_started(p, activity: String) -> void:
	if p != null and is_instance_valid(p) and is_hooked(p):
		_break_acts[(p as Object).get_instance_id()] = activity


## Nach einem Straßen-Mittag gehen LUNCH_TO_BAR in die Bar daneben (Plan) – als nächste Besorgung, die der Haken gleich abholt.
func _on_break_ended(p, aborted: bool) -> void:
	if p == null or not is_instance_valid(p):
		return
	var id := (p as Object).get_instance_id()
	var act := String(_break_acts.get(id, ""))
	_break_acts.erase(id)
	var l: Life = _lives.get(id)
	if l == null or aborted or act != "lunch" or _rng.randf() > LUNCH_TO_BAR:
		return
	for poi: Dictionary in LifePois.query("door_public", (p as Node3D).global_position, LUNCH_BAR_REACH, 4):
		if String(poi["tag"]) in DOOR_TAGS["bar"] and _door_ok(poi):
			l.next_kind = "bar"
			l.next_opts = {"entry": poi["entry"]}
			return


# ==============================================================================
#  KINDER (Gruppen, Kiosks)
# ==============================================================================

func _make_children() -> void:
	_groups = _make_child(GROUPS_PATH, "LifeGroups")
	_kiosks = _make_child(KIOSKS_PATH, "LifeKiosks")
	if _kiosks != null and _kiosks.has_signal("finished"):
		_kiosks.connect("finished", _on_kiosk_finished)


## Kind aus einer Datei eines anderen Pakets (per load – fehlt sie oder parst sie nicht, gibt es das eben nicht). setup bekommt
## je nach Parametername main oder diesen Knoten ("life"/"hub"/"city_life") – Vertrag: Knoten main/CityLife/<Name>.
func _make_child(path: String, child_name: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var script: Script = load(path)
	if script == null or not script.can_instantiate():
		return null
	var node: Variant = script.new()
	if not (node is Node):
		return null
	var child := node as Node
	child.name = child_name
	add_child(child)
	if child.has_method("setup"):
		# nur die Pflicht-Parameter (ohne Vorgabewert) belegen
		var args: Array = []
		for m: Dictionary in script.get_script_method_list():
			if String(m.get("name", "")) != "setup":
				continue
			var params: Array = m.get("args", [])
			var defaults: Array = m.get("default_args", [])
			for i in maxi(params.size() - defaults.size(), 0):
				var arg := String((params[i] as Dictionary).get("name", "")).to_lower()
				args.append(self if ("life" in arg or "hub" in arg or "owner" in arg) else _main)
			break
		child.callv("setup", args)
	return child


# ==============================================================================
#  HILFEN
# ==============================================================================

func _life(p) -> Life:
	if p == null or not is_instance_valid(p):
		return null
	return _lives.get((p as Object).get_instance_id())


## Frei für eine Gruppe oder einen Wagen: kein Anspruch, unterwegs ohne Bindung, nicht geführt, wach.
func _free(p, l: Life) -> bool:
	if l.claim != "" or not (l.state in [S_IDLE, S_WALK]) or not (l.kind in ["", "transit", "wander"]):
		return false
	if p.has_meta(BUSY_META) or bool(p.asleep) or _foreign(p, l):
		return false
	return not (p.has_method("is_on_script_path") and p.is_on_script_path())


## Steht der Bildausschnitt (activity_manager.view_poly, mindestens drei Ecken)? Vorher – und ohne Kamera (headless, Tests) –
## sagte in_view_i für jeden Punkt „nein“; dann gilt der Kreis um den Pivot (wie street_crime._frame_ready).
func _view_ready() -> bool:
	if _activity == null or not is_instance_valid(_activity) or not _activity.has_method("in_view_i"):
		return false
	var script: Script = _activity.get_script()
	var poly: Variant = script.get("view_poly") if script != null else null
	return poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3


## Im Bild? activity_manager.in_view_i (vorzeichenrichtiger Rand: < 0 tief innen); ohne ihn der Kreis um den Pivot.
## Multiplayer Stufe 0 (2026-11-17): in IRGENDEINER Sicht – in_view_i fragt die Zusatzsichten mit, im Kreis-Rückfall kommt der
## Kreis um jeden Zusatz-Pivot dazu (Radius wie activity.camera_radius). Ohne Zusatzsicht wie bisher.
func _in_view(pos: Vector3, margin: float) -> bool:
	if not pos.is_finite():
		return false
	if _act_view and is_instance_valid(_activity):
		return bool(_activity.in_view_i(pos, margin))
	if not _cam.is_finite():
		return Views.extra_count() > 0 and _in_extra_circle(pos, margin)
	if _flat(pos, _cam) <= _cam_r + margin:
		return true
	return Views.extra_count() > 0 and _in_extra_circle(pos, margin)


## Multiplayer Stufe 0: Kreis-Rückfall für die Zusatzsichten (camera_radius-Formel, Zoom gedeckelt)
func _in_extra_circle(pos: Vector3, margin: float) -> bool:
	return Views.extra_pivot_margin(pos, Config.ACTIVE_RADIUS_CAMERA_BASE, Config.ACTIVE_RADIUS_PER_ZOOM) <= margin


## Nur im LOKALEN Bild (Multiplayer Stufe 0): Zählung fürs lokale Auffüllen, Türgeräusch. Ohne Zusatzsicht = _in_view.
func _in_view_local(pos: Vector3, margin: float) -> bool:
	if Views.extra_count() == 0:
		return _in_view(pos, margin)
	if not pos.is_finite():
		return false
	if _act_view and is_instance_valid(_activity):
		if _activity.has_method("in_local_view_i"):
			return bool(_activity.in_local_view_i(pos, margin))
		return bool(_activity.in_view_i(pos, margin))
	if not _cam.is_finite():
		return false
	return _flat(pos, _cam) <= _cam_r + margin


func _free_poi(kind: String, pos: Vector3, radius: float) -> Dictionary:
	var ok: Array = []
	for poi: Dictionary in LifePois.query(kind, pos, radius, 8):
		if int(poi["users"]) < int(poi["cap"]):
			ok.append(poi)
			if ok.size() >= 3:
				break
	if ok.is_empty():
		return {}
	return ok[_rng.randi() % ok.size()]


func _take_poi(l: Life, poi: Dictionary) -> void:
	_release_poi(l)
	poi["users"] = int(poi["users"]) + 1
	l.poi = poi


func _release_poi(l: Life) -> void:
	if not l.poi.is_empty():
		l.poi["users"] = maxi(int(l.poi["users"]) - 1, 0)
		l.poi = {}


func _jitter(at: Vector3, r: float) -> Vector3:
	return at + Vector3(_rng.randf_range(-r, r), 0.0, _rng.randf_range(-r, r))


func _kiosk_stand(id: String) -> Vector3:
	if id == "" or _passages == null or not is_instance_valid(_passages) or not _passages.has_method("entrance_info"):
		return Vector3.INF
	var info: Dictionary = _passages.entrance_info(id)
	var stand: Variant = info.get("stand")
	if stand is Vector3 and (stand as Vector3).is_finite():
		return stand
	var door: Variant = info.get("door")
	return door if door is Vector3 else Vector3.INF


## Keine benutzbare Straßentür (Etappe 4: versiegelte Häuser) – dort geht niemand hinein oder heraus.
func _sealed(entry) -> bool:
	if entry == null:
		return false
	if bool(entry.get("no_street_door")):
		return true
	return _interiors != null and _interiors.has_method("all_sealed") and bool(_interiors.all_sealed(entry))


static func _body_id(entry) -> int:
	if entry == null or not is_instance_valid(entry):
		return 0
	var body: Variant = entry.get("body")
	if body == null or not is_instance_valid(body):
		return 0
	return (body as Object).get_instance_id()


func _inside_change(body_id: int, delta: int) -> void:
	if body_id == 0:
		return
	var n := int(_inside.get(body_id, 0)) + delta
	if n <= 0:
		_inside.erase(body_id)
	else:
		_inside[body_id] = n


## Tür-Geräusch, nur im Bild und nicht dauernd (Config.SFX_DOOR wie bei den Agenten)
func _door_sfx(at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _sfx_ms < SFX_GAP_MS or not _in_view_local(at, 0.0):   # Ton: nur das lokale Bild (Multiplayer Stufe 0)
		return
	var sfx = _field("sfx")
	if sfx != null and sfx.has_method("play_at"):
		_sfx_ms = now
		sfx.play_at(Config.SFX_DOOR, at)


## Weich in diese Richtung drehen (wie breaks._face)
static func _face(p, dir: Vector3) -> void:
	if p == null or not is_instance_valid(p) or dir == Vector3.ZERO:
		return
	var node: Node3D = p
	var yaw := atan2(-dir.x, -dir.z)
	var tween := node.create_tween()
	tween.tween_property(node, "rotation:y", node.rotation.y + wrapf(yaw - node.rotation.y, -PI, PI), 0.5) \
		.set_trans(Tween.TRANS_SINE)


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp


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


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
