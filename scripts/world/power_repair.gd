extends Node
## power_repair.gd – WER DEN STROM WIEDER ANMACHT (Nutzer 2026-10-13: „Jedes Haus hat außen einen Stromkasten. Jeder Block hat
## zusätzlich einen Stromverteiler. Wenn ich ihn kaputtschieße oder deaktiviere, gibt es dort keinen Strom mehr … Jeder kann einen
## Stromkasten aber wieder reparieren.“ – „Ausschalten dauert 10 Sekunden. Reparieren 1 Minute.“)
## Drei Teile teilen sich das Stromnetz: power_grid.gd (Zustände ON/OFF/DESTROYED, Kästen, Dunkelheit), power_orders.gd (Agenten
## schalten ab oder reparieren auf Rechtsklick) und diese Datei: die REPARATURTRUPPS der Stadt und die gemeinsamen Hilfen.
##
## GEMEINSAME HILFEN (statisch, power_orders und target_info benutzen sie):
##   - Zugriff auf power_grid.gd OHNE preload (grid(), has_power, record_of, state_of, switch_off, repair, seconds, pick_wreck): Das
##     Netz kann fehlen (Prüfskript, ältere Fassung) – dann hat jedes Haus Strom und niemand repariert etwas. Was das Netz über den
##     Vertrag hinaus anbietet (records, pick, work_spot, label_of, entries_of, Signal record_changed), wird genutzt, wenn es da ist
##     (Script.has_method), sonst gibt es einen eigenen Rückfall.
##   - ARBEITSSTAND AM KASTEN (work_*): Fortschritt 0..1 und Art ("switch" = abschalten, "repair" = reparieren) stehen AM EINTRAG des
##     Netzes (Record.progress / Record.task / Record.worker – power_grid setzt beides bei jedem Zustandswechsel zurück). Er bleibt
##     stehen, wenn die Arbeit abbricht – der nächste (Agent, Techniker, Fraktionsmann) macht dort weiter („Fortschritt bleibt am
##     Kasten“). Wechselt die Art, beginnt sie bei 0. Ohne solche Felder führt _work den Stand.
##   - FORTSCHRITTSRING über dem Kasten (eine Leinwand je arbeitendem Kasten, Shader-Bogen, immer zur Kamera, durch Wände sichtbar).
##     Er steht, solange in den letzten RING_HOLD_MS gearbeitet wurde (rings_tick, einmal je Bild, wer zuerst fragt).
##   - Name und Standplatz (label_of/title_of, stand_spot) – Tafel, Banner und Laufziel sagen dasselbe.
##
## REPARATURTRUPPS: Steht ein Kasten nicht auf ON (abgeschaltet oder zerschossen), schickt die Stadt nach WAIT_CITY (45–90 s) einen
## TECHNIKER: einen Zivilisten in Technikermontur, der aus der Tür eines Hauses in der Nähe tritt (DOOR_MIN bis DOOR_MAX m vom
## Kasten), hingeht und mit bloßen Händen arbeitet (Ring, Funken, über dem linken Handschuh ein kleines Holo-Diagnosebild,
## holo_keep / effects/tech_holo.gd), bis der Kasten nach insgesamt REPAIR_SECONDS wieder läuft. Dann geht er durch dieselbe Tür
## zurück. OHNE KOFFER (Nutzer 2026-10-13: „Techniker weniger prominent und ohne Koffer gestalten.“): Das Werkzeug hängt am Gürtel
## (tech_gear.gd) – er trägt nichts, stellt nichts ab, und wer ihn tötet, findet am Kasten nichts. Kappt der Kasten eine ZENTRALE (ihr
## eigener Kasten oder der Verteiler ihres Blocks), kommt statt des Technikers einer ihrer Leute aus der Zentrale, und früher
## (WAIT_HQ) – eine dunkle Zentrale bekommt keinen Nachschub (faction_squads._hq_supplies).
## Wird der Reparateur getötet, bekehrt, umgeworfen oder vertrieben (Panik), bleibt der Fortschritt am Kasten, und nach WAIT_RETRY
## kommt der nächste. Ein Fraktionsmann im Gefecht arbeitet nicht weiter, bleibt aber Reparateur.
##
## UNBEOBACHTET (weit weg von Kamera und Agenten, WATCH_RANGE): Gesteuerte Figuren schlafen nie (activity_manager), deshalb
## entsteht dort niemand – die Reparatur läuft unsichtbar weiter (OFFSCREEN). Kommt die Kamera näher, steht der Techniker schon
## arbeitend am Kasten (er war ja da). Wer UNWATCHED_DROP Sekunden unbeobachtet läuft oder arbeitet, wird ebenso unsichtbar.
## Höchstens MAX_PEOPLE Reparateure gleichzeitig in der Welt; die übrigen Kästen warten oder laufen unsichtbar.
##
## ZENTRALEN: Wird eine Zentrale dunkel bzw. wieder hell, sagt das Banner es (_check_hqs, Sekundentakt) – der Nachschub selbst hängt
## an faction_squads._hq_supplies.
##
## BERUF TECHNIKER (Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als Reparateur geklont getarnt bin – ohne
## Verdacht.“): Jeder, den diese Datei schickt – der Techniker der Stadt UND der Fraktionsmann einer Zentrale –, trägt das Meta
## TRADE_META = TRADE_TECHNICIAN. Ein Agent, der so einen per Clone Shield kopiert, erbt es (agent.clone_trade), und dann meldet
## niemand seine Arbeit am Kasten (power_orders.disguised_as_technician). Der Techniker der Stadt trägt dazu Arbeitskleidung
## (HumanoidBuilder.LOOK_TECHNICIAN: Cyberpunk-Ausrüstung aus tech_gear.gd, über crowd.spawn_unit gebaut, ohne Zug aus dem
## Stadtwürfel) – man muss
## ihn auf der Straße erkennen. Der Fraktionsmann bleibt in der Kluft seiner Zentrale (er ist ihr Mann, bewaffnet). Damit man
## nicht erst einen Kasten abschalten muss, um einen Techniker zu treffen, gehen zusätzlich WARTUNGSTECHNIKER von Verteiler zu
## Verteiler: power_maintenance.gd, ein Kind dieses Knotens (zur Laufzeit geladen, sie lädt diese Datei per preload).
##
## KOSTEN: Zustandswechsel kommen über record_changed sofort; je CHECK_TICK werden nur die Kästen geprüft, die gerade NICHT laufen
## (power_grid.outages – Review 2026-10-13, vorher ein Rundlauf über alle ~1.000). Nur ohne outages (ältere Netzfassung) gibt es
## das Verzeichnis aller Kästen (power_grid.records() bzw. props.gd alle SCAN_EVERY s, CHECK_PER_TICK je Takt). Arbeit und Wege nur
## für die paar Kästen, die gerade nicht laufen. Kein Zug aus dem Stadtwürfel.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Names = preload("res://scripts/data/names.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const TechGear = preload("res://scripts/characters/tech_gear.gd")
const TechHolo = preload("res://scripts/effects/tech_holo.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)
## Multiplayer Stufe 0 (2026-11-17): „beobachtet“ (_watched, WATCH_RANGE) = nah an irgendeinem Pivot (lokal + Zusatzsichten) oder an
## einem Agenten irgendeines Trupps. Ohne Zusatzsicht und mit einem Trupp wie bisher.
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
## Wartungsrunden (zur Laufzeit geladen: power_maintenance.gd lädt DIESE Datei per preload – ein preload hier wäre ein Kreis)
const MAINTENANCE_PATH := "res://scripts/world/power_maintenance.gd"
## Beruf der Reparateure (Meta an der Figur) – dasselbe Wort wie power_orders.TRADE_TECHNICIAN und agent.clone_trade
const TRADE_META := "trade"
const TRADE_TECHNICIAN := "technician"
## Sorten in props.gd (power_grid.gd meldet die Kästen so an)
const KIND_BOX := "power_box"
const KIND_GRID := "power_grid"
## Zustände wie power_grid.gd (STATE_ON/OFF/DESTROYED) – hier gespiegelt, damit nichts ohne das Netz abbricht
const STATE_ON := 0
const STATE_OFF := 1
const STATE_DESTROYED := 2
## Arten der Arbeit am Kasten – dieselben Namen wie Record.task in power_grid.gd
const MODE_OFF := "switch"
const MODE_REPAIR := "repair"
## Rückfall, falls power_grid.gd seine Konstanten (SWITCH_SECONDS, REPAIR_SECONDS) nicht hat
const SWITCH_FALLBACK := 10.0
const REPAIR_FALLBACK := 60.0

const OFF_COLOR := Color(1.0, 0.62, 0.15)      # abschalten: Bernstein
const REPAIR_COLOR := Color(0.35, 0.95, 0.55)  # reparieren: Grün
const RING_HOLD_MS := 400                      # so lange nach dem letzten Arbeitsschritt steht der Ring noch
const RING_SIZE := 0.8
const RING_LIFT := 0.45                        # so weit über der Oberkante des Kastens

## Reparaturtrupps
const WAIT_CITY := Vector2(45.0, 90.0)         # Sekunden, bis die Stadt einen Techniker schickt
const WAIT_HQ := Vector2(20.0, 35.0)           # ... bzw. die Zentrale einen ihrer Leute
const WAIT_RETRY := Vector2(30.0, 60.0)        # Reparateur tot/vertrieben: so lange bis zum nächsten
const WATCH_RANGE := 90.0                      # so nah an Kamera-Pivot oder Agent entsteht ein sichtbarer Reparateur
const UNWATCHED_DROP := 20.0                   # so lange unbeobachtet, dann wird er unsichtbar (OFFSCREEN)
const MAX_PEOPLE := 3
const DOOR_MIN := 12.0                         # Tür des Technikers: mindestens so weit vom Kasten ...
const DOOR_MAX := 70.0                         # ... und höchstens so weit
const DOOR_STEP := 1.2                         # so weit vor der Tür entsteht er
const DOOR_CANDIDATES := 10                    # so viele der nächsten Türen werden nach Fußweg zum Kasten verglichen
const DOOR_PATH_END := 2.5                     # endet der Fußweg weiter als so weit vom Standplatz, kommt er von dort nicht hin
const TECH_HEALTH := 40.0
const ARRIVE_PAD := 0.85                       # am Kasten: so nah über dessen Radius hinaus ...
const STUCK_PAD := 2.4                         # ... oder so nah, wenn er nicht weiterkommt
const STUCK_TIME := 1.5
const WALK_TIMEOUT := 90.0
const LEAVE_TIMEOUT := 40.0
const REPATH := 0.6
const SPARK_EVERY := Vector2(0.7, 1.6)
const SPARK_COLOR := Color(1.0, 0.82, 0.45)
const SOUND_TOOL_PATH := "res://audio/menu/weapon_solid.wav"
const SOUND_TOOL_DB := -16.0
## Arbeitshaltung (wie surgery_crew._pose): Hände vorn auf Brusthöhe, kleine Bewegungen
const WORK_ARM := 0.9
const WORK_ELBOW := 0.8
const WORK_SWAY := 0.09
const WORK_INWARD := 0.3
## Prüftakt des Kastenverzeichnisses
const CHECK_TICK := 0.5
const CHECK_PER_TICK := 200
const SCAN_EVERY := 5.0
const HQ_TICK := 1.0
const COL_HQ_DARK := Color(1.0, 0.55, 0.2)
const COL_HQ_LIT := Color(0.45, 0.9, 1.0)

enum Phase { WAIT, WALK, WORK, OFFSCREEN, DOOR }   # DOOR: Türsuche läuft (Ruckler 2026-11-15, _door_step)


## Ein Kasten, der nicht läuft, und wer ihn repariert.
class Crew:
	var prop                  # props.gd Prop des Kastens
	var record                # Eintrag von power_grid.gd
	var hq_key := ""          # kappt er eine Zentrale: deren Schlüssel (dann kommt einer ihrer Leute)
	var phase := 0            # Phase
	var wait := 0.0           # Restzeit bis jemand losgeht
	var person = null         # Techniker oder Fraktionsmann (untypisiert: kann freigegeben sein)
	var exit := Vector3.INF   # wohin er nach getaner Arbeit geht (seine Tür bzw. die Zentrale)
	var spot := Vector3.INF   # Standplatz am Kasten
	var repath := 0.0
	var time := 0.0           # Laufzeit der Phase
	var best := INF
	var still := 0.0
	var unwatched := 0.0
	var spark := 0.0
	var pose_t := 0.0
	var announced := false
	var door = null            # DoorJob, solange die Türsuche läuft (Phase DOOR)
	var door_work := false    # ... und ob er danach schon arbeitend am Kasten steht (_dispatch at_work)


## Wer nach getaner Arbeit heimgeht
class Leaver:
	var person
	var exit := Vector3.INF
	var time := 0.0


static var _grid: Script = null
static var _grid_tried := false
## Arbeitsstand je Kasten: Prop-instance_id -> {"prop", "mode", "progress", "ms", "ring", "color"}
static var _work := {}
static var _ring_frame := -1
static var _ring_shader: Shader = null
static var _ring_mesh: QuadMesh = null
## Zerstörte Kästen (pflegt power_repair): Mausziel für power_orders.wreck_under – props.trace sieht Zerstörtes nicht mehr
static var _wrecks: Array = []
## Kästen, die sich gerade geändert haben (power_orders: abgeschaltet) – power_repair prüft sie im nächsten Takt zuerst
static var _poked: Array = []

var _crowd
var _navigation
var _interiors
var _faction_squads
var _squad
var _combat
var _camera_rig
var _sfx
var _banner
var power_orders

var _registry: Array = []        # alle Kästen (Props)
var _scanned := 0                # props._props.size() beim letzten Sammeln
var _scan_last = null            # letzter gesammelter Prop (erkennt ein Umsortieren der Liste)
var _scan_clock := 0.0
var _cursor := -1
var _check_clock := 0.0
var _hq_clock := 0.0
var _hq_power := {}              # Fraktion -> zuletzt gemeldeter Stromzustand der Zentrale
var _crews := {}                 # Prop-instance_id -> Crew
var _leavers: Array[Leaver] = []
var _rng := RandomNumberGenerator.new()
var _net_id := 0                 # instance_id des Netzknotens, an dem wir hängen (neue Stadt -> neu anmelden)
var _maintenance = null          # power_maintenance.gd (Kind, untypisiert) – oder null, wenn die Datei fehlt


func _init() -> void:
	name = "PowerRepair"
	_rng.randomize()   # Laufzeit, nicht Stadtbau: kein Zug aus dem Stadtwürfel


## parts: crowd, navigation, interiors, faction_squads, squad, combat, camera_rig, sfx, banner, power_orders – alle dürfen fehlen.
func setup(parts: Dictionary) -> void:
	_crowd = parts.get("crowd")
	_navigation = parts.get("navigation")
	_interiors = parts.get("interiors")
	_faction_squads = parts.get("faction_squads")
	_squad = parts.get("squad")
	_combat = parts.get("combat")
	_camera_rig = parts.get("camera_rig")
	_sfx = parts.get("sfx")
	_banner = parts.get("banner")
	power_orders = parts.get("power_orders")
	_work.clear()
	_wrecks.clear()
	_poked.clear()
	# Wartungsrunden der Techniker (Nutzer 2026-10-13): dieselben Teile, dazu dieser Knoten (Türwahl, Beobachtung)
	if _maintenance == null and ResourceLoader.exists(MAINTENANCE_PATH):
		var script: Script = load(MAINTENANCE_PATH)
		if script != null:
			_maintenance = script.new()
			add_child(_maintenance)
	if _maintenance != null:
		_maintenance.setup(self, parts)


func _exit_tree() -> void:
	_crews.clear()
	release()


## Statische Reste der Stadt freigeben (Szenenwechsel, Spielende): Ringe, Wrackliste, geteilte Netze und Materialien – statische
## Verweise auf Ressourcen überleben sonst die Szene und melden sich beim Beenden als Leck.
static func release() -> void:
	for data: Variant in _work.values():
		var ring: Variant = (data as Dictionary).get("ring")
		if ring != null and is_instance_valid(ring):
			(ring as Node).queue_free()
	_work.clear()
	_wrecks.clear()
	_poked.clear()
	_ring_shader = null
	_ring_mesh = null
	TechHolo.release()   # Holo-Diagnosebilder der Techniker
	TechGear.release()   # geteilte Ausrüstungs-Meshes und ihr Material
	_grid = null
	_grid_tried = false


# ==============================================================================
#  NETZ (power_grid.gd, zur Laufzeit geladen)
# ==============================================================================

## Das Skript des Stromnetzes – oder null, wenn es (noch) keins gibt.
static func grid() -> Script:
	if _grid == null and not _grid_tried:
		_grid_tried = true
		if ResourceLoader.exists(POWER_GRID_PATH):
			_grid = load(POWER_GRID_PATH) as Script
	return _grid


## Der Netzknoten der laufenden Stadt – oder null (vor dem Stadtbau, ohne Netz).
static func live() -> Object:
	var g := grid()
	if g == null:
		return null
	var node: Variant = g.call("instance")
	if node == null or not is_instance_valid(node):
		return null
	return node as Object


## Hat dieses Haus (building_interiors Entry) Strom? Ohne Netz immer.
static func has_power(entry) -> bool:
	var g := grid()
	if g == null or entry == null:
		return true
	return bool(g.call("has_power", entry))


## Eintrag des Netzes zu einem Kasten (props.gd Prop) – oder null.
static func record_of(prop) -> Variant:
	var g := grid()
	if g == null or prop == null:
		return null
	return g.call("record_of", prop)


static func state_of(record) -> int:
	var g := grid()
	if g == null or record == null:
		return STATE_ON
	return int(g.call("state_of", record))


static func switch_off(record, by = null) -> void:
	var g := grid()
	if g != null and record != null:
		g.call("switch_off", record, by)


static func repair(record, by = null) -> void:
	var g := grid()
	if g != null and record != null:
		g.call("repair", record, by)


## Dauer einer Arbeit in Sekunden (power_grid.SWITCH_SECONDS / REPAIR_SECONDS).
static func seconds(mode: String) -> float:
	var fallback := SWITCH_FALLBACK if mode == MODE_OFF else REPAIR_FALLBACK
	var g := grid()
	if g == null:
		return fallback
	var value: Variant = g.get("SWITCH_SECONDS" if mode == MODE_OFF else "REPAIR_SECONDS")
	if (value is float or value is int) and float(value) > 0.0:
		return float(value)
	return fallback


## Ist das ein Stromkasten oder Stromverteiler (props.gd Prop)?
static func is_power_prop(prop) -> bool:
	if prop == null or not (prop is Object) or not is_instance_valid(prop):
		return false
	var kind: Variant = (prop as Object).get("kind")
	return kind is String and (kind == KIND_BOX or kind == KIND_GRID)


static func is_box(prop) -> bool:
	return is_power_prop(prop) and String(prop.kind) == KIND_BOX


## Feld eines Netzeintrags (Dictionary oder Objekt), das erste vorhandene der Namen – oder null.
static func field(record, names: Array) -> Variant:
	if record == null:
		return null
	for key: String in names:
		if record is Dictionary:
			if (record as Dictionary).has(key):
				return record[key]
		elif record is Object and is_instance_valid(record):
			var value: Variant = (record as Object).get(key)
			if value != null:
				return value
	return null


## Haus eines Stromkastens (building_interiors Entry) – oder null (Verteiler, unbekannt).
static func entry_of(record) -> Variant:
	var entry: Variant = field(record, ["entry"])
	if entry is Object and is_instance_valid(entry) and "body" in entry:
		return entry
	return null


## Block (Rasterzelle) eines Verteilers: aus dem Eintrag, sonst aus dem Fußpunkt (Blöcke liegen auf Vielfachen von BLOCK_SPACING).
static func block_of(record, prop) -> Vector2i:
	var value: Variant = field(record, ["block", "cell", "gcell"])
	if value is Vector2i:
		return value
	if value is Vector2:
		return Vector2i(roundi((value as Vector2).x), roundi((value as Vector2).y))
	var at: Vector3 = prop.position if prop != null else Vector3.ZERO
	return Vector2i(roundi(at.x / Config.BLOCK_SPACING), roundi(at.z / Config.BLOCK_SPACING))


## Kennung für Tafel und Banner: "BLDG 3F9A" (Kasten) bzw. "BLOCK 2,-1" (Verteiler) – Record.code des Netzes, sonst selbst gebildet.
static func label_of(prop, record = null) -> String:
	if prop == null:
		return ""
	if record == null:
		record = record_of(prop)
	var code_field: Variant = field(record, ["code"])
	if code_field is String and code_field != "":
		return code_field
	if is_box(prop):
		var entry: Variant = entry_of(record)
		var code := CyberLabs.code_of(entry) if entry != null else ""
		if code == "":
			code = Names.building_id(prop.position)
		return "BLDG %s" % code
	var cell := block_of(record, prop)
	return "BLOCK %d,%d" % [cell.x, cell.y]


## Name der Sorte für Tafel und Banner
static func kind_name(prop) -> String:
	return "Power Box" if is_box(prop) else "Power Distributor"


## Titel der Tafel: "Power Box · BLDG 3F9A" / "Power Distributor · BLOCK 2,-1" (power_grid.label_of, sonst Sorte + Kennung)
static func title_of(prop, record = null) -> String:
	if record == null:
		record = record_of(prop)
	var g := grid()
	if g != null and record != null and g.has_method("label_of"):
		var text: Variant = g.call("label_of", record)
		if text is String and text != "":
			return text
	return "%s · %s" % [kind_name(prop), label_of(prop, record)]


## Mitte des Trefferzylinders (Blickpunkt bei der Arbeit, Funken)
static func center_of(prop) -> Vector3:
	return prop.position + Vector3.UP * float(prop.height) * 0.6


## Standplatz vor dem Kasten, auf der Navigation eingerastet. Kasten mit bekanntem Haus: vor der Fassade, an der er hängt (die
## Fassadenachse im Hausraum, auf der der Kasten am weitesten draußen liegt). Sonst (Verteiler): der freieste von vier Punkten um
## ihn herum, der nächste zu from. Vier Abfragen an den Navigationsserver – einmal je Auftrag.
static func stand_spot(prop, record, navigation, from: Vector3) -> Vector3:
	var foot: Vector3 = prop.position
	var reach: float = float(prop.radius) + 0.65
	if navigation == null:
		return foot
	# Das Netz kennt die Vorderseite des Kastens (Record.facing): power_grid.work_spot, auf die Navigation eingerastet
	var g := grid()
	if g != null and record != null and g.has_method("work_spot"):
		var spot: Variant = g.call("work_spot", record)
		if spot is Vector3 and spot != Vector3.ZERO:
			var snapped: Vector3 = navigation.closest_point(spot)
			if Vector2(snapped.x - spot.x, snapped.z - spot.z).length() < 1.5:
				return snapped
	var entry: Variant = entry_of(record)
	if entry != null and is_instance_valid(entry.body):
		var body: Node3D = entry.body
		var local: Vector3 = body.global_transform.affine_inverse() * foot
		var half: Vector3 = entry.size * 0.5
		var axis := Vector3(signf(local.x), 0.0, 0.0)
		if absf(local.z) / maxf(half.z, 0.01) > absf(local.x) / maxf(half.x, 0.01):
			axis = Vector3(0.0, 0.0, signf(local.z))
		var out: Vector3 = body.global_transform.basis * axis
		out.y = 0.0
		if out.length_squared() > 0.0001:
			var want := foot + out.normalized() * reach
			var got: Vector3 = navigation.closest_point(want)
			if Vector2(got.x - want.x, got.z - want.z).length() < 1.2:
				return got
	var best := Vector3.INF
	var best_score := INF
	for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var want := foot + dir * reach
		var got: Vector3 = navigation.closest_point(want)
		var off := Vector2(got.x - want.x, got.z - want.z).length()
		var score := off * 3.0 + Vector2(got.x - from.x, got.z - from.z).length() * 0.05
		if off < 0.8 and score < best_score:
			best_score = score
			best = got
	if best.is_finite():
		return best
	return navigation.closest_point(foot)


# ==============================================================================
#  ARBEITSSTAND AM KASTEN (gemeinsam: Agenten, Techniker, Fraktionsleute)
# ==============================================================================

## Stand am Kasten: [Art, Fortschritt]. Vom Eintrag des Netzes (Record.task / Record.progress), sonst aus _work.
static func _task_of(prop) -> Array:
	if prop == null:
		return ["", 0.0]
	var record: Variant = record_of(prop)
	if _has_task(record):
		return [String(record.task), float(record.progress)]
	var data: Variant = _work.get(prop.get_instance_id())
	if data == null:
		return ["", 0.0]
	return [String(data.get("mode", "")), float(data.get("progress", 0.0))]


## Trägt der Eintrag den Arbeitsstand selbst (power_grid.Record)?
static func _has_task(record) -> bool:
	return record is Object and is_instance_valid(record) and "task" in record and "progress" in record


## Fortschritt 0..1 dieser Art am Kasten (0, wenn gerade an etwas anderem gearbeitet wurde)
static func work_progress(prop, mode: String) -> float:
	var task := _task_of(prop)
	return float(task[1]) if String(task[0]) == mode else 0.0


## Woran zuletzt gearbeitet wurde (MODE_OFF, MODE_REPAIR oder "")
static func work_mode(prop) -> String:
	var task := _task_of(prop)
	return String(task[0]) if float(task[1]) > 0.0 or work_active(prop) else ""


## Wird gerade (in den letzten RING_HOLD_MS) daran gearbeitet?
static func work_active(prop) -> bool:
	if prop == null:
		return false
	var data: Variant = _work.get(prop.get_instance_id())
	return data != null and Time.get_ticks_msec() - int(data.get("ms", 0)) < RING_HOLD_MS


## Ein Arbeitsschritt: Fortschritt + amount (Anteil 0..1). parent: Elternknoten des Rings (null = ohne Ring, unsichtbare Arbeit).
## worker: wer gerade arbeitet (Record.worker). Rückgabe: neuer Fortschritt.
static func work_add(prop, mode: String, amount: float, parent: Node3D = null, worker = null) -> float:
	if prop == null:
		return 0.0
	var progress := clampf(work_progress(prop, mode) + amount, 0.0, 1.0)
	var record: Variant = record_of(prop)
	if _has_task(record):
		record.task = mode
		record.progress = progress
		if "worker" in record:
			record.worker = worker
	var key: int = prop.get_instance_id()
	var data: Dictionary = _work.get(key, {})
	if data.is_empty():
		data = {"prop": prop, "mode": mode, "progress": 0.0, "ms": 0, "ring": null}
		_work[key] = data
	data["mode"] = mode
	data["progress"] = progress
	if parent != null:
		data["ms"] = Time.get_ticks_msec()
		var ring := _ring_for(data, parent)
		if ring != null:
			ring.visible = true
			ring.global_position = prop.position + Vector3.UP * (float(prop.height) + RING_LIFT)
			var mat := ring.material_override as ShaderMaterial
			if mat != null:
				var color := OFF_COLOR if mode == MODE_OFF else REPAIR_COLOR
				mat.set_shader_parameter("tint", color)
				mat.set_shader_parameter("progress", progress)
	return progress


## Wer hier arbeitete, hört auf (Abbruch): Record.worker frei, der Fortschritt bleibt.
static func work_release(prop, worker) -> void:
	var record: Variant = record_of(prop)
	if record is Object and is_instance_valid(record) and "worker" in record and record.worker == worker:
		record.worker = null


## Arbeit fertig (Kasten umgeschaltet): Stand und Ring weg.
static func work_done(prop) -> void:
	if prop == null:
		return
	var record: Variant = record_of(prop)
	if record is Object and is_instance_valid(record) and "worker" in record:
		record.worker = null
	var key: int = prop.get_instance_id()
	var data: Variant = _work.get(key)
	if data != null:
		var ring: Variant = data.get("ring")
		if ring != null and is_instance_valid(ring):
			(ring as Node).queue_free()
	_work.erase(key)


## Ringe aus, an denen gerade niemand arbeitet; leere Einträge weg. Einmal je Bild (wer zuerst fragt).
static func rings_tick() -> void:
	var frame := Engine.get_process_frames()
	if frame == _ring_frame:
		return
	_ring_frame = frame
	TechHolo.tick()   # Holos der Techniker ohne Herzschlag freigeben (tech_holo.gd)
	if _work.is_empty():
		return
	var now := Time.get_ticks_msec()
	for key: Variant in _work.keys():
		var data: Dictionary = _work[key]
		var active := now - int(data.get("ms", 0)) < RING_HOLD_MS
		var ring: Variant = data.get("ring")
		var valid := ring != null and is_instance_valid(ring)
		if valid:
			(ring as Node3D).visible = active
		var prop: Variant = data.get("prop")
		var gone: bool = prop == null or (prop.node != null and not is_instance_valid(prop.node))
		# Ohne Arbeit weg – der Stand selbst steht am Eintrag des Netzes (_has_task), nur ohne den hält _work ihn
		var kept: bool = not gone and not _has_task(record_of(prop)) and float(data.get("progress", 0.0)) > 0.0
		if gone or (not active and not kept):
			if valid:
				(ring as Node).queue_free()
			_work.erase(key)


## Zerstörte Kästen (Mausziel, power_orders.wreck_under)
static func wrecks() -> Array:
	return _wrecks


## Kasten unter dem Mausstrahl laut Netz (power_grid.pick: Zylinder, Sichtlinie, auch Wracks): [Prop oder null, kann das Netz das].
## Kann es das nicht (zweites Feld false), sucht power_orders selbst in wrecks().
static func pick_prop(from: Vector3, dir: Vector3) -> Array:
	var g := grid()
	if g == null or not g.has_method("pick"):
		return [null, false]
	var record: Variant = g.call("pick", from, dir, 0.2)
	if record == null:
		return [null, true]
	return [field(record, ["prop"]), true]


## Dieser Kasten hat sich gerade geändert (power_orders: abgeschaltet) – im nächsten Takt prüfen.
static func poke(prop) -> void:
	if prop != null and not _poked.has(prop):
		_poked.append(prop)


static func _ring_for(data: Dictionary, parent: Node3D) -> MeshInstance3D:
	var ring: Variant = data.get("ring")
	if ring != null and is_instance_valid(ring) and ring is MeshInstance3D:
		return ring as MeshInstance3D
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Weapon_PowerRing"   # "Weapon_…": Klon-, Bekehrungs- und Staubeffekte lassen solche Teilbäume aus
	if _ring_mesh == null:
		_ring_mesh = QuadMesh.new()
		_ring_mesh.size = Vector2(RING_SIZE, RING_SIZE)
	mi.mesh = _ring_mesh
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader_get()
	mat.render_priority = 10
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	parent.add_child(mi)
	data["ring"] = mi
	return mi


## Bogen 0..progress im Uhrzeigersinn ab 12 Uhr, dunkle Restspur, feiner Außenrand. Immer zur Kamera gedreht, ohne Tiefentest
## (durch Wände und Figuren sichtbar), ohne Licht und Nebel.
static func _ring_shader_get() -> Shader:
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.15, 1.0);
uniform float progress = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.002) * 1.5;
	float band = smoothstep(0.56 - aa, 0.56 + aa, r) * (1.0 - smoothstep(0.84 - aa, 0.84 + aa, r));
	float rim = smoothstep(0.9 - aa, 0.9 + aa, r) * (1.0 - smoothstep(0.97 - aa, 0.97 + aa, r));
	float a = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);
	float filled = step(a, progress);
	ALBEDO = mix(tint.rgb * 0.22, tint.rgb * 1.5, filled);
	ALPHA = clamp(band * mix(0.45, 1.0, filled) + rim * 0.55, 0.0, 1.0) * tint.a;
}
"""
	return _ring_shader


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	rings_tick()
	var net := live()
	if net == null:
		return
	if net.get_instance_id() != _net_id:
		_attach(net)
	_scan_clock -= delta
	if _scan_clock <= 0.0:
		_scan_clock = SCAN_EVERY
		_scan_props()
	_check_clock -= delta
	if _check_clock <= 0.0:
		_check_clock = CHECK_TICK
		while not _poked.is_empty():
			_check_prop(_poked.pop_back())
		_check_states()
	_hq_clock -= delta
	if _hq_clock <= 0.0:
		_hq_clock = HQ_TICK
		_check_hqs()
	for crew: Crew in _crews.values():
		_update_crew(crew, delta)
	for leaver in _leavers.duplicate():
		_update_leaver(leaver, delta)


## Ein (neues) Netz ist da: Verzeichnis neu, auf Zustandswechsel hören – power_grid.record_changed, dazu props.prop_destroyed (ein
## zerschossener Kasten soll sofort als Wrack anklickbar sein, nicht erst, wenn der Prüftakt ihn erreicht).
func _attach(net: Object) -> void:
	_net_id = net.get_instance_id()
	_registry.clear()
	_scanned = 0
	_scan_last = null
	_cursor = -1
	_scan_clock = 0.0
	if net.has_signal("record_changed") and not net.is_connected("record_changed", _on_record_changed):
		net.connect("record_changed", _on_record_changed)
	var props = _props_node()
	if props != null and props.has_signal("prop_destroyed") and not props.prop_destroyed.is_connected(_on_prop_destroyed):
		props.prop_destroyed.connect(_on_prop_destroyed)


func _on_record_changed(record) -> void:
	poke(field(record, ["prop"]))


func _on_prop_destroyed(pos: Vector3, kind: String) -> void:
	if kind != KIND_BOX and kind != KIND_GRID:
		return
	# props meldet die MITTE des Trefferzylinders – verglichen wird waagerecht mit dem Fußpunkt
	for prop in _registry:
		if prop != null and String(prop.kind) == kind and _flat(prop.position, pos) < 0.5:
			poke(prop)
			return


func _props_node():
	if _combat == null or not is_instance_valid(_combat):
		return null
	var destruction = _combat.get("destruction")
	if destruction == null or not is_instance_valid(destruction):
		return null
	return destruction.get("props")


## Verzeichnis der Kästen: aus dem Netz (power_grid.records – nur lebende Einträge), sonst aus props.gd: neue Objekte hinten
## anhängen; wurde die Liste umsortiert (props verdichtet sie), alles neu.
func _scan_props() -> void:
	var g := grid()
	if g != null and g.has_method("outages"):
		_registry.clear()   # nicht gebraucht: _check_states liest outages, Zustandswechsel kommen über record_changed (Review)
		return
	if g != null and g.has_method("records"):
		var records: Variant = g.call("records")
		if records is Array:
			_registry.clear()
			for record: Variant in records:
				var owned: Variant = field(record, ["prop"])
				if owned != null:
					_registry.append(owned)
			_cursor = mini(_cursor, _registry.size() - 1)
			return
	var props = _props_node()
	if props == null:
		return
	var list: Variant = props.get("_props")
	if not (list is Array):
		return
	var all: Array = list
	var n := all.size()
	if n == _scanned and (n == 0 or all[n - 1] == _scan_last):
		return
	var start := _scanned
	if n < _scanned or (_scanned > 0 and all[_scanned - 1] != _scan_last):
		start = 0
		_registry.clear()
		_cursor = -1
	for i in range(start, n):
		var prop = all[i]
		if is_power_prop(prop) and not bool(prop.removed):
			_registry.append(prop)
	_scanned = n
	_scan_last = all[n - 1] if n > 0 else null


func _check_states() -> void:
	# Das Netz führt selbst die Liste der Kästen, die gerade NICHT laufen (power_grid.outages – eine Handvoll). Review 2026-10-13:
	# Der Rundlauf unten prüfte je Takt 200 von ~1.000 Kästen über Script.call (record_of, state_of) – gut 1 ms alle 0,5 s für
	# nichts, denn jeder Zustandswechsel kommt ohnehin über record_changed (poke). Er bleibt nur der Rückfall ohne outages.
	var g := grid()
	if g != null and g.has_method("outages"):
		var down: Variant = g.call("outages")
		if down is Array:
			for record: Variant in down:
				var owned: Variant = field(record, ["prop"])
				if owned != null:
					_check_prop(owned)
			return
	var n := _registry.size()
	if n == 0:
		return
	for i in mini(CHECK_PER_TICK, n):
		_cursor = (_cursor + 1) % n
		_check_prop(_registry[_cursor])


## Läuft der Kasten? Sonst einen Reparaturtrupp anlegen; läuft er wieder, ist der Trupp fertig. Pflegt die Wrackliste.
func _check_prop(prop) -> void:
	if prop == null or bool(prop.removed) or (prop.node != null and not is_instance_valid(prop.node)):
		_set_wreck(prop, false)
		return
	var record: Variant = record_of(prop)
	if record == null:
		return
	var state := state_of(record)
	_set_wreck(prop, state == STATE_DESTROYED)
	var key: int = prop.get_instance_id()
	if state == STATE_ON:
		if _crews.has(key):
			_finish(_crews[key])
		return
	if _crews.has(key):
		return
	var crew := Crew.new()
	crew.prop = prop
	crew.record = record
	crew.hq_key = _hq_key_for(prop, record)
	var span := WAIT_HQ if crew.hq_key != "" else WAIT_CITY
	crew.wait = _rng.randf_range(span.x, span.y)
	crew.phase = Phase.WAIT
	_crews[key] = crew


static func _set_wreck(prop, wrecked: bool) -> void:
	if prop == null:
		return
	var has := _wrecks.has(prop)
	if wrecked and not has:
		_wrecks.append(prop)
	elif not wrecked and has:
		_wrecks.erase(prop)


## Kappt dieser Kasten eine Zentrale? Ihr eigener Stromkasten oder der Verteiler ihres Blocks -> Schlüssel der Fraktion, sonst "".
func _hq_key_for(prop, record) -> String:
	if _faction_squads == null or not is_instance_valid(_faction_squads) or not ("headquarters" in _faction_squads):
		return ""
	# Das Netz weiß, welche Häuser an diesem Eintrag hängen (power_grid.entries_of) – sonst Haus des Kastens bzw. Blockzelle
	var g := grid()
	if g != null and g.has_method("entries_of"):
		var fed: Variant = g.call("entries_of", record)
		if fed is Array:
			for hq in _faction_squads.headquarters:
				if hq.entry != null and (fed as Array).has(hq.entry):
					return String(hq.key)
			return ""
	var box := is_box(prop)
	var entry: Variant = entry_of(record) if box else null
	for hq in _faction_squads.headquarters:
		if hq.entry == null or not is_instance_valid(hq.entry.body):
			continue
		if box:
			if entry != null and entry == hq.entry:
				return String(hq.key)
			if entry == null and _flat(prop.position, CyberLabs.door_of(hq.entry)) < 10.0:
				return String(hq.key)
		else:
			var at: Vector3 = hq.entry.body.global_position
			if block_of(record, prop) == Vector2i(roundi(at.x / Config.BLOCK_SPACING), roundi(at.z / Config.BLOCK_SPACING)):
				return String(hq.key)
	return ""


## Zentralen: dunkel bzw. wieder hell -> Banner (Sekundentakt, höchstens fünf Abfragen)
func _check_hqs() -> void:
	if _faction_squads == null or not is_instance_valid(_faction_squads) or not ("headquarters" in _faction_squads):
		return
	for hq in _faction_squads.headquarters:
		if hq.entry == null or not is_instance_valid(hq.entry.body) or bool(hq.destroyed):
			continue
		var key := String(hq.key)
		var lit := has_power(hq.entry)
		var before: bool = bool(_hq_power.get(key, true))
		if lit == before:
			continue
		_hq_power[key] = lit
		var short: String = _faction_squads.short_name(key) if _faction_squads.has_method("short_name") else key.to_upper()
		if lit:
			_say("%s: POWER RESTORED" % short, COL_HQ_LIT)
		else:
			_say("%s: NO POWER – NO REINFORCEMENTS" % short, COL_HQ_DARK)


# ==============================================================================
#  REPARATURTRUPP
# ==============================================================================

func _update_crew(crew: Crew, delta: float) -> void:
	var prop = crew.prop
	if prop == null or (prop.node != null and not is_instance_valid(prop.node)):
		_finish(crew)
		return
	match crew.phase:
		Phase.WAIT:
			crew.wait -= delta
			if crew.wait <= 0.0:
				_dispatch(crew)
		Phase.OFFSCREEN:
			# Unsichtbare Reparatur. Kommt die Kamera näher, steht der Techniker schon am Kasten.
			if _watched(prop.position):
				if _people() < MAX_PEOPLE:
					_dispatch(crew, true)
				# Review 2026-10-13: Unter den Augen des Spielers repariert sich kein Kasten von selbst – ohne freien Platz für einen
				# sichtbaren Reparateur (MAX_PEOPLE) wartet die Arbeit, statt den Kasten mit niemandem davor wieder einzuschalten.
				return
			if work_add(prop, MODE_REPAIR, delta / seconds(MODE_REPAIR)) >= 1.0:
				_complete(crew)
		Phase.WALK:
			_walk(crew, delta)
		Phase.WORK:
			_work_step(crew, delta)
		Phase.DOOR:
			# Türsuche: je Bild eine Wegabfrage (_door_step). Danach dieselben Prüfungen wie beim Losschicken – in den paar Bildern
			# kann die Kamera weggefahren oder ein anderer Trupp erschienen sein.
			if crew.door == null or _door_step(crew.door):
				var found: Vector3 = crew.door.pos if crew.door != null else Vector3.INF
				crew.door = null
				if not _watched(prop.position):
					crew.phase = Phase.OFFSCREEN
				elif _people() >= MAX_PEOPLE or _crowd == null or _navigation == null:
					if crew.door_work:
						# Ruckler-Nachlese 2026-11-16: Der Auftrag kam aus OFFSCREEN (Techniker soll schon arbeitend am Kasten stehen).
						# Ist das Kontingent während der Türsuche voll geworden, zurück nach OFFSCREEN – dort wartet er wie vor dem
						# Umbau auf einen freien Platz. Über WAIT käme er nach 5 s zu Fuß aus einer Tür (_dispatch ohne at_work).
						crew.phase = Phase.OFFSCREEN
					else:
						crew.phase = Phase.WAIT
						crew.wait = 5.0
				else:
					_dispatch_from(crew, {"pos": found} if found.is_finite() else {}, crew.door_work)


## Jemand geht los. at_work = er steht schon arbeitend am Kasten (die Kamera kam an eine unsichtbare Reparatur heran).
func _dispatch(crew: Crew, at_work := false) -> void:
	var prop = crew.prop
	if not crew.announced and crew.hq_key != "":
		crew.announced = true
		var short: String = _faction_squads.short_name(crew.hq_key) if _faction_squads.has_method("short_name") else crew.hq_key
		_say("%s SENDS A REPAIR CREW – %s" % [short, label_of(prop, crew.record)], COL_HQ_DARK)
	if not _watched(prop.position):
		crew.phase = Phase.OFFSCREEN
		return
	if _people() >= MAX_PEOPLE or _crowd == null or _navigation == null:
		crew.phase = Phase.WAIT
		crew.wait = 5.0
		return
	if not crew.spot.is_finite():
		crew.spot = stand_spot(prop, crew.record, _navigation, prop.position)
	if crew.hq_key == "":
		# Techniker der Stadt: Türsuche in Scheiben (Phase DOOR, eine Wegabfrage je Bild), danach _dispatch_from
		crew.door = _door_job(prop.position, crew.spot)
		crew.door_work = at_work
		crew.phase = Phase.DOOR
		return
	_dispatch_from(crew, _hq_start(crew.hq_key), at_work)


## Zweiter Teil des Losschickens: Startpunkt steht fest (Tür bzw. Zentrale) – Figur erscheinen lassen und losgehen.
func _dispatch_from(crew: Crew, start: Dictionary, at_work: bool) -> void:
	var exit: Vector3 = start.get("pos", Vector3.INF)
	var pos: Vector3 = crew.spot if at_work else exit
	if not pos.is_finite():
		crew.phase = Phase.OFFSCREEN
		return
	var person = _spawn(crew, pos)
	if person == null:
		crew.phase = Phase.OFFSCREEN
		return
	crew.person = person
	crew.exit = exit if exit.is_finite() else pos
	crew.time = 0.0
	crew.best = INF
	crew.still = 0.0
	crew.unwatched = 0.0
	crew.repath = 0.0
	crew.spark = _rng.randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
	crew.pose_t = _rng.randf() * 10.0
	if at_work:
		_start_work(crew)
	else:
		crew.phase = Phase.WALK
		person.move_to(crew.spot)


## Reparateur erscheinen lassen: Fraktionsmann der Zentrale (bewaffnet, wie ihre Wachen) oder Techniker (Zivilist in Montur, Hände frei).
func _spawn(crew: Crew, pos: Vector3):
	var person = null
	if crew.hq_key != "":
		var hq = _faction_squads.headquarters_of(crew.hq_key) if _faction_squads.has_method("headquarters_of") else null
		if hq == null:
			return null
		var units: Array = hq.info.get("units", [])
		if units.is_empty():
			return null
		var unit: Array = units[0]
		person = _crowd.spawn_unit(String(unit[0]), pos, String(unit[1]), float(hq.info.get("health", 50.0)))
		if person == null:
			return null
		person.set_meta("faction_hq", hq.info.get("name", "HQ"))   # Straßenkriminalität und Polizeieinsatz lassen ihn in Ruhe
		if _interiors != null and hq.entry != null:
			_interiors.grant_access(person, hq.entry)
	else:
		# In Arbeitskleidung (Cyberpunk-Techniker, tech_gear.gd – Nutzer 2026-10-13: man muss ihn erkennen, um ihn zu klonen)
		person = _crowd.spawn_unit(Config.ROLE_CIVILIAN, pos, "", TECH_HEALTH, HumanoidBuilder.LOOK_TECHNICIAN)
		if person == null:
			return null
		person.equip("", null)   # spawn_unit baut immer ein Waffenmodell (Uzi als Rückfall) – der Techniker trägt keins
	person.set_meta("power_crew", true)
	# Beruf (siehe Kopf): bleibt auch, wenn er den Auftrag verliert (_drop_person) – er sieht ja weiter so aus
	person.set_meta(TRADE_META, TRADE_TECHNICIAN)
	return person


## Start des Technikers: vor der Tür eines Hauses DOOR_MIN..DOOR_MAX m vom Kasten (er kommt aus dem Haus), sonst ein Gehwegpunkt in
## der Nähe. {"pos"} oder {} – ein Durchlauf über die Häuser, nur beim Losschicken.
## Von den DOOR_CANDIDATES nächsten Türen gewinnt die mit dem kürzesten FUSSWEG zum Standplatz (Gehweg-Navigation wie die Passanten,
## eine Wegabfrage je Tür, nur beim Losschicken). Gemessen 2026-10-13 auf cyber_lab_test: Die Luftlinie allein holte ihn aus der Tür
## HINTER dem Labor (46 s um das ganze Haus), die erste Tür mit freier Linie aus dem Haus GEGENÜBER – 13,5 m Luftlinie, aber 98 m
## Fußweg über die Zebrastreifen (44 s, Integration). Geht keine Wegabfrage (Netz noch nicht fertig), gilt die freie Linie (ein
## Strahl gegen Gebäude) wie vorher.
func _door_start(near: Vector3, goal: Vector3) -> Dictionary:
	var job := _door_job(near, goal)
	while not _door_step(job):
		pass
	return {"pos": job.pos} if job.pos.is_finite() else {}


## TÜRSUCHE IN SCHEIBEN (Ruckler 2026-11-15, Messlauf mit Stoppuhren je Funktion): _door_start verglich die Fußwege von bis zu
## DOOR_CANDIDATES Türen in EINEM Bild – zehn Wegabfragen zu 0,2–1,4 ms, zusammen gut 3 ms, im selben Bild wie der Bau der
## Figur. Dieselbe Suche als Auftrag: _door_job sammelt die Türen (ein Durchlauf über die Häuser), _door_step fragt je Aufruf
## EINEN Fußweg ab und schließt am Ende ab (freie Linie, Gehwegpunkt – wie bisher). Reihenfolge der Abfragen und Ergebnis sind
## dieselben wie vorher; _door_start ruft die Schritte nur hintereinander. Die Trupps (_dispatch) und die Wartungsrunden
## (power_maintenance._enter) lassen je Bild einen Schritt laufen: Der Techniker tritt ein paar Bilder später aus der Tür.
class DoorJob:
	var goal := Vector3.INF
	var near := Vector3.INF
	var candidates: Array = []     # [Abstand, Startpunkt], nach Abstand sortiert
	var listed := false            # Häuser durchgesehen (nur mit Innenräumen)
	var paths := false             # Fußwege werden verglichen (Standplatz und Navigationskarte vorhanden)
	var map: RID
	var layers := 0
	var index := 0
	var best := Vector3.INF
	var best_length := INF
	var done := false
	var pos := Vector3.INF         # Ergebnis: Startpunkt des Technikers (INF = keiner)


func _door_job(near: Vector3, goal: Vector3) -> DoorJob:
	var job := DoorJob.new()
	job.near = near
	job.goal = goal
	if _interiors != null and "entries" in _interiors:
		job.listed = true
		for entry in _interiors.entries:
			if entry == null or not is_instance_valid(entry.body) or String(entry.faction) != "":
				continue
			var door := CyberLabs.door_of(entry)
			var d := _flat(door, near)
			if d < DOOR_MIN or d > DOOR_MAX:
				continue
			var normal: Vector3 = entry.body.global_transform.basis * entry.door_normal
			normal.y = 0.0
			job.candidates.append([d, door + normal.normalized() * DOOR_STEP if normal.length_squared() > 0.0001 else door])
		job.candidates.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		if goal.is_finite() and get_viewport() != null and get_viewport().world_3d != null:
			job.paths = true
			job.map = get_viewport().world_3d.navigation_map
			job.layers = Config.NAV_LAYER_WALKWAY
			if _navigation.has_method("object_layers"):
				job.layers = int(_navigation.object_layers(job.layers))
	return job


## Ein Schritt der Türsuche: höchstens EINE Wegabfrage. true = fertig (Ergebnis in job.pos).
func _door_step(job: DoorJob) -> bool:
	if job.done:
		return true
	var count := mini(job.candidates.size(), DOOR_CANDIDATES)
	if job.paths and job.index < count:
		var start: Vector3 = job.candidates[job.index][1]
		var length := _path_length(job.map, start, job.goal, job.layers)
		if length < job.best_length:
			job.best_length = length
			job.best = start
		job.index += 1
		if job.index < count:
			return false
	job.done = true
	if job.listed:
		var space: PhysicsDirectSpaceState3D = null
		if get_viewport() != null and get_viewport().world_3d != null:
			space = get_viewport().world_3d.direct_space_state
		var best := job.best
		for i in count:
			if best.is_finite():
				break
			var start: Vector3 = job.candidates[i][1]
			if space == null or not job.goal.is_finite():
				best = start
				break
			var query := PhysicsRayQueryParameters3D.create(start + Vector3.UP, job.goal + Vector3.UP, Config.LAYER_BUILDINGS)
			if space.intersect_ray(query).is_empty():
				best = start
				break
		if not best.is_finite() and not job.candidates.is_empty():
			best = job.candidates[0][1]
		if best.is_finite():
			job.pos = _navigation.closest_point(best)
			return true
	for i in 8:
		var p: Vector3 = _navigation.random_point_near(job.near, DOOR_MAX * 0.6)
		if p.is_finite() and _flat(p, job.near) >= DOOR_MIN:
			job.pos = p
			return true
	return true


## Länge des Fußwegs von start zum Standplatz auf den Layern layers – INF, wenn es keinen Weg gibt oder er vor dem Ziel endet.
static func _path_length(map: RID, start: Vector3, goal: Vector3, layers: int) -> float:
	if not map.is_valid():
		return INF
	var path := Walker.jam_path(map, start, goal, layers)
	if path.size() < 2 or _flat(path[path.size() - 1], goal) > DOOR_PATH_END:
		return INF
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


## Start eines Fraktionsmanns: vor der Tür seiner Zentrale.
func _hq_start(key: String) -> Dictionary:
	if _faction_squads == null or not _faction_squads.has_method("headquarters_of"):
		return {}
	var hq = _faction_squads.headquarters_of(key)
	if hq == null or not (hq.door is Vector3):
		return {}
	return {"pos": _navigation.closest_point(hq.door)}


func _walk(crew: Crew, delta: float) -> void:
	var person = crew.person
	if _lost(crew):
		return
	if not _watched_now(crew, delta):
		return
	crew.time += delta
	if crew.time > WALK_TIMEOUT:
		_drop_person(crew, true)
		crew.phase = Phase.OFFSCREEN
		return
	if bool(person.get("in_combat")):
		return   # Fraktionsmann im Gefecht: npc_combat führt ihn, der Auftrag wartet
	var prop = crew.prop
	var flat := _flat(person.global_position, prop.position)
	if flat < crew.best - 0.2:
		crew.best = flat
		crew.still = 0.0
	else:
		crew.still += delta
	var stopped: bool = person.nav_agent != null and person.nav_agent.is_navigation_finished()
	if flat <= float(prop.radius) + ARRIVE_PAD \
			or ((stopped or crew.still > STUCK_TIME) and flat <= float(prop.radius) + STUCK_PAD and crew.time > 0.5):
		_start_work(crew)
		return
	crew.repath -= delta
	if crew.repath <= 0.0:
		crew.repath = REPATH
		person.move_to(crew.spot)


func _start_work(crew: Crew) -> void:
	var person = crew.person
	crew.phase = Phase.WORK
	crew.time = 0.0
	person.move_to(person.global_position)
	person.facing_override = true
	person.face_point = center_of(crew.prop)


func _work_step(crew: Crew, delta: float) -> void:
	var person = crew.person
	if _lost(crew):
		return
	if not _watched_now(crew, delta):
		return
	if bool(person.get("in_combat")):
		_rest(person)
		return
	var prop = crew.prop
	if _flat(person.global_position, prop.position) > float(prop.radius) + STUCK_PAD + 1.0:
		# weggestoßen: zurück an den Kasten
		crew.phase = Phase.WALK
		crew.time = 0.0
		crew.best = INF
		_rest(person)
		return
	person.facing_override = true
	person.face_point = center_of(prop)
	crew.pose_t += delta
	_pose(person, crew.pose_t)
	crew.spark -= delta
	if crew.spark <= 0.0:
		crew.spark = _rng.randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
		var host := _fx_parent()
		if host != null:
			Fx.sparks(host, center_of(prop), SPARK_COLOR, 6, 2.2)
		if _sfx != null:
			_sfx.play_file_at(SOUND_TOOL_PATH, prop.position, 0.15, SOUND_TOOL_DB)
	var progress := work_add(prop, MODE_REPAIR, delta / seconds(MODE_REPAIR), _fx_parent(), person)
	holo_keep(_fx_parent(), prop, crew.record, person, progress, REPAIR_COLOR)   # nur in Montur (Handschuh), nicht der Fraktionsmann
	if progress >= 1.0:
		_complete(crew)


## Kasten repariert (vom Reparateur oder unsichtbar): Netz umschalten, Banner in Sichtweite, Reparateur geht heim.
func _complete(crew: Crew) -> void:
	var prop = crew.prop
	work_done(prop)
	if state_of(crew.record) != STATE_ON:
		repair(crew.record, crew.person if crew.person != null and is_instance_valid(crew.person) else null)
		if _watched(prop.position):
			var host := _fx_parent()
			if host != null:
				Fx.sparks(host, center_of(prop), REPAIR_COLOR, 14, 3.5)
			_say("POWER RESTORED – %s" % label_of(prop, crew.record), REPAIR_COLOR)
	_set_wreck(prop, false)
	_finish(crew)


## Trupp beenden: Kasten läuft (wieder). Ein Reparateur in der Welt geht heim.
func _finish(crew: Crew) -> void:
	if crew.prop != null:
		_crews.erase(crew.prop.get_instance_id())
	if crew.person != null and is_instance_valid(crew.person) and not crew.person.is_dead:
		var leaver := Leaver.new()
		leaver.person = crew.person
		leaver.exit = crew.exit
		_release_pose(crew.person)
		if crew.exit.is_finite():
			crew.person.move_to(crew.exit)
		_leavers.append(leaver)
	crew.person = null


func _update_leaver(leaver: Leaver, delta: float) -> void:
	var person = leaver.person
	if person == null or not is_instance_valid(person) or person.is_dead:
		_leavers.erase(leaver)
		return
	leaver.time += delta
	var home := leaver.exit.is_finite() and _flat(person.global_position, leaver.exit) < 1.5
	if home or leaver.time > LEAVE_TIMEOUT or not _watched(person.global_position):
		_leavers.erase(leaver)
		if _crowd != null and is_instance_valid(person):
			_crowd.remove_person(person)


## Ist der Reparateur noch zu gebrauchen? Tot, liegt, bekehrt, in Panik, im Wagen, aus der Welt -> loslassen; der Fortschritt bleibt
## am Kasten, nach WAIT_RETRY kommt der nächste. true = verloren (der Aufrufer hört auf).
func _lost(crew: Crew) -> bool:
	var person = crew.person
	var gone: bool = person == null or not is_instance_valid(person) or person.is_dead or person.is_down \
		or person.get("persuaded_by") != null or float(person.get("panic_time")) > 0.0 or person.displaced \
		or person.in_vehicle != null
	if not gone:
		return false
	_drop_person(crew, false)
	crew.phase = Phase.WAIT
	crew.wait = _rng.randf_range(WAIT_RETRY.x, WAIT_RETRY.y)
	return true


## Unbeobachtet zu lange: Figur still entfernen, die Reparatur läuft unsichtbar weiter. false = er ist weg.
func _watched_now(crew: Crew, delta: float) -> bool:
	if _watched(crew.person.global_position) or _watched(crew.prop.position):
		crew.unwatched = 0.0
		return true
	crew.unwatched += delta
	if crew.unwatched < UNWATCHED_DROP:
		return true
	_drop_person(crew, true)
	crew.phase = Phase.OFFSCREEN
	return false


## Reparateur loslassen. remove = aus der Welt nehmen (unbeobachtet); sonst bleibt er als gewöhnliche Figur (geflohen, bekehrt …).
func _drop_person(crew: Crew, remove: bool) -> void:
	var person = crew.person
	crew.person = null
	work_release(crew.prop, person)   # Record.worker frei – der Fortschritt bleibt am Kasten
	if person != null and is_instance_valid(person):
		if person.has_meta("power_crew"):
			person.remove_meta("power_crew")
		if not person.is_dead:
			_release_pose(person)
			if remove:
				if _crowd != null:
					_crowd.remove_person(person)
				return
			# Er gehört ab jetzt sich selbst (Panik, Gefolge): kein gesteuerter Auftrag mehr
			if person.get("persuaded_by") == null:
				person.controlled = false
	# tot oder weg: Am Kasten bleibt nichts zurück (kein Koffer mehr, siehe Kopf); das Holo endet mit dem Herzschlag


## Arbeitshaltung: beide Hände vorn auf Brusthöhe, kleine Bewegungen (Vorzeichen wie walker: Schulter POSITIV ist vorn).
static func _pose(person, t: float) -> void:
	var a := sin(t * 2.4)
	var b := sin(t * 3.1 + 1.3)
	person.right_arm_pose = WORK_ARM + WORK_SWAY * a
	person.right_elbow_pose = WORK_ELBOW + 0.15 * b
	person.right_arm_swing = 0.0
	person.left_arm_pose = WORK_ARM + WORK_SWAY * b
	person.left_elbow_pose = WORK_ELBOW + 0.15 * a
	person.left_arm_inward = WORK_INWARD


## Ruhehaltung (dieselben Werte wie WeaponModel.mount beim Wegstecken)
static func _rest(person) -> void:
	person.right_arm_pose = 0.0
	person.right_elbow_pose = 0.2
	person.right_arm_swing = 1.0
	person.left_arm_pose = 0.0
	person.left_elbow_pose = 0.2
	person.left_arm_inward = 0.0


static func _release_pose(person) -> void:
	_rest(person)
	person.facing_override = false


## Holo-Diagnosebild über dem linken Handschuh halten (ein Bild Arbeit; effects/tech_holo.gd gibt es frei, sobald niemand mehr
## ruft) – Reparaturtrupps, Wartungsrunden und der als Techniker getarnte Agent. progress 0..1, unter 0 = nur prüfen (Wartung);
## color: Farbe des Fortschritts (wie der Ring: Abschalten Bernstein, Reparieren Grün). Seit es keinen Koffer mehr gibt (Kopf),
## wirft es der Isolierhandschuh der Technikermontur (tech_gear.gauntlet) – wer keinen trägt (Fraktionsmann, ungetarnter Agent),
## arbeitet ohne Holo. Der Eintrag (_record) bleibt in der Signatur, damit die Aufrufer gleich bleiben; gebraucht wird er nicht mehr.
static func holo_keep(host: Node3D, prop, _record, worker: Node3D, progress: float, color: Color) -> void:
	if host == null or prop == null or worker == null or not is_instance_valid(worker):
		return
	var glove := TechGear.gauntlet(worker)
	if glove == null or not glove.is_visible_in_tree():
		return
	var facing: Vector3 = center_of(prop) - worker.global_position
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		facing = -worker.global_transform.basis.z
	TechHolo.keep(host, worker.get_instance_id(), TechGear.projector_point(glove), facing, progress, color)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Für die Wartungsrunden (power_maintenance.gd): dieselbe Beobachtung (WATCH_RANGE) und dieselbe Türwahl wie die Trupps.
func watched(pos: Vector3) -> bool:
	return _watched(pos)


## Startpunkt vor einer Haustür nahe near mit kurzem Fußweg zu goal (siehe _door_start) – Vector3.INF, wenn es keinen gibt.
func door_near(near: Vector3, goal: Vector3) -> Vector3:
	if _navigation == null:
		return Vector3.INF
	var start: Dictionary = _door_start(near, goal)
	var pos: Variant = start.get("pos", Vector3.INF)
	return pos if pos is Vector3 else Vector3.INF


## Dieselbe Türwahl in Scheiben (siehe DoorJob): door_job legt den Auftrag an (null ohne Navigation), door_step macht je Aufruf
## höchstens eine Wegabfrage und liefert true, sobald job.pos feststeht (Vector3.INF = keine Tür).
func door_job(near: Vector3, goal: Vector3) -> Variant:
	if _navigation == null:
		return null
	return _door_job(near, goal)


func door_step(job) -> bool:
	return job == null or _door_step(job)


## Nah an Kamera-Pivot oder einem lebenden Agenten?
func _watched(pos: Vector3) -> bool:
	if _camera_rig != null and is_instance_valid(_camera_rig) and _flat(_camera_rig.position, pos) < WATCH_RANGE:
		return true
	if Views.extra_count() > 0 and Views.near_extra_pivot(pos, WATCH_RANGE):   # Multiplayer Stufe 0: Zusatz-Pivots
		return true
	if _squad != null and is_instance_valid(_squad):
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and not agent.is_dead and _flat(agent.global_position, pos) < WATCH_RANGE:
				return true
	return false


## Reparateure, die gerade in der Welt sind (arbeitend oder unterwegs)
func _people() -> int:
	var count := 0
	for crew: Crew in _crews.values():
		if crew.person != null:
			count += 1
	return count


func _fx_parent() -> Node3D:
	if _combat != null and is_instance_valid(_combat) and _combat is Node3D:
		return _combat as Node3D
	return null


func _say(text: String, color: Color) -> void:
	if _banner != null and is_instance_valid(_banner) and _banner.has_method("post"):
		_banner.post(text, color)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
