extends Node3D
## power_grid.gd – STROMNETZ DER STADT (Nutzer 2026-10-13: „Jedes Haus hat außen einen STROMKASTEN. Jeder Block hat auch einen
## STROMVERTEILER. Wenn ich ihn kaputt schieße oder deaktiviere, gibt es dort keinen Strom mehr: alles DUNKEL, keine OP mehr,
## kein Nachschub aus dem HQ. Aber JEDER kann einen Stromkasten wieder reparieren.“ – „Ausschalten dauert 10 Sekunden,
## Reparieren 1 Minute.“)
##
## EINHEITEN: Jedes registrierte Haus (building_interiors Entry, auch Wahrzeichen mit Eingang) bekommt EINEN Hauskasten an der
## Erdgeschossfassade neben der Haupttür; jede Blockzelle (roundi(pos / BLOCK_SPACING)) bekommt EINEN Verteiler am Gehweg, nahe
## einer Ecke. Rasterstadt: jeder bebaute Block und jeder Wahrzeichen-Platz, dazu jede Zelle, in der ein Haus steht; freie
## Karte: jede 66-m-Zelle mit Häusern. Ein Haus hat Strom, wenn sein Kasten AN ist UND der Verteiler seiner Zelle AN ist.
## Zustände: AN / AUS (abgeschaltet, heil) / ZERSTÖRT. Laternen gehören dem Verteiler ihrer Zelle.
##
## VERTRAG (alle Bauer programmieren dagegen):
##   const PowerGrid = preload("res://scripts/world/power_grid.gd")
##   PowerGrid.STATE_ON / STATE_OFF / STATE_DESTROYED, SWITCH_SECONDS 10, REPAIR_SECONDS 60
##   instance() -> Node (null vor der Stadt), has_power(entry), has_power_at(pos), record_of(prop_or_node), state_of(record),
##   switch_off(record, by), repair(record, by) – SOFORTIGE Zustandswechsel, die Zeit messen die Aufträge.
##   Signal power_changed(entries: Array) am Knoten: Häuser, deren Strom sich gerade geändert hat.
##   SHADER: Was in Häusern selbst leuchtet, darf "instance uniform float powered = 1.0;" deklarieren – das Netz setzt dann
##   powered 0/1 über set_instance_shader_parameter, und zwar NUR auf GeometryInstance3D, deren Shader das deklariert (einmal je
##   Shader geprüft, gemerkt). Alles andere schaltet die Sammlung unten.
## Zusätzlich (frei verwendbar): records(), boxes(), distributors(), box_of(entry), distributor_of(entry), distributor_at(pos),
## pick(from, dir), label_of(record), state_name(state), position_of(record), work_spot(record), action_for(record), outages(),
## needs_repair(record), is_alive(record), entries_of(record), Signal record_changed(record).
##
## STROMAUSFALL, UMKEHRBAR (Gegenstück zu destruction._power_down/_collect_power, das beim Einsturz EINMALIG abschaltet): Alles,
## was ein Haus leuchten lässt, wird gesammelt und mit seinem An-Wert in einer Meta (META) am Knoten gemerkt – Fenster der
## Fassade (Instanzparameter signature x und z), Leuchtmaterialien (dunkle Kopie, je Material einmal), Holo/Lichtlachen
## (versteckt), Schriften (gedimmt), Lichter (light_cull_mask 0 + Nebelenergie 0 – NICHT visible, das schaltet light_culler je
## Takt um, und NICHT light_energy, das schreiben Flackerskripte), Shader mit "powered" (0). Die Rückkehr stellt genau diese Werte
## wieder her, aber nur, wo noch UNSER Aus-Wert steht: Hat inzwischen jemand anderes umgeschaltet (zerschossene Laterne, neue
## Türfarbe), bleibt sein Stand. Beide Richtungen flackern kurz (zwei Kreise wie beim Einsturz: Fenster und der Rest).
## Die Arbeit läuft über eine Warteschlange mit Zeitbudget (JOB_BUDGET_USEC): Ein Verteiler schaltet 20–40 Häuser – so geht der
## Block Haus für Haus aus, statt dass ein Bild 50 ms hängt.
##
## KEIN WÜRFEL: Lage, Richtung und Ecke kommen aus Hausmaßen, Türen und einem Ortshash – der Stadt-RNG bleibt unberührt.
## Gebaut wird NUR im Spiel (city_builder.physical_objects), nach dem ganzen Stadtbau und VOR dem Backen der Navigation: Der
## Verteiler hat Kollision (LAYER_BUILDINGS) und wird ins Gehweg-Netz gestanzt, der Hauskasten nicht (er hängt an der Wand,
## getroffen wird er über den Trefferzylinder in props.gd).
## Kein class_name: preload("res://scripts/world/power_grid.gd").

const Config = preload("res://scripts/config.gd")
const Names = preload("res://scripts/data/names.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")

const STATE_ON := 0
const STATE_OFF := 1
const STATE_DESTROYED := 2
## Nutzer 2026-10-13: „Ausschalten dauert 10 Sekunden. Reparieren 1 Minute.“ (gemessen von den Aufträgen, nicht hier)
const SWITCH_SECONDS := 10.0
const REPAIR_SECONDS := 60.0

## Sorten in props.gd und die Meta, über die props.gd und record_of den Eintrag finden
const KIND_BOX := "power_box"
const KIND_GRID := "power_grid"
const RECORD_META := "power_record"
const STATE_NAMES := ["ON", "OFF", "DESTROYED"]

## HAUSKASTEN (lokal: Ursprung = Mitte der Unterkante, +Z = nach außen, Rückseite an der Wand)
const BOX_SIZE := Vector3(0.5, 0.8, 0.25)       # Breite entlang der Wand, Höhe, Tiefe
const BOX_BOTTOM := 0.9                          # Unterkante über dem Erdgeschossboden
const BOX_DOOR_GAP := 1.75                       # Kastenmitte bis Türmitte: Tür 2,0 + Rahmen 0,16 + halber Kasten + Luft
const BOX_DOOR_GAP_FAR := 2.65                   # zweiter Versuch, falls neben der Tür ein Automat steht
const BOX_EDGE := 0.15                           # so weit bleibt der Kasten von der Hausecke weg
const BOX_WALL_GAP := 0.012                      # Luft zur Wand (gegen Z-Fighting mit der Fassade)
## VERTEILER (lokal: Ursprung = Fußpunkt Mitte, +Z = Vorderseite zur Straße, Rückseite zur Hausflucht)
const GRID_SIZE := Vector3(1.4, 1.7, 0.7)
const GRID_WALL_GAP := 0.08
const GRID_CORNER_GAP := 0.35                    # Abstand von der Ecke der Hausflucht
const GRID_CORNER_STEPS: Array[float] = [0.0, 2.4, 4.8]   # weiter von der Ecke weg, wenn dort etwas steht
const GRID_DOOR_CLEAR := 2.8                     # Mindestabstand zu einem Türvorplatz (building_interiors.door_spots_by_block)
const GRID_DOOR_CLEAR_RELAXED := 1.8
const GRID_PARK_CLEAR := 3.5                     # zu Parkbuchten
const GRID_SLOPE_MAX := 0.3                      # Gelände: höchstens so viel Höhenunterschied unter dem Schrank
## Lichtstärken (look-lighting-pipeline: Punkte bis 6, dünne Leisten 2–4, Glow-Schwelle 1,6)
const LED_ENERGY := 5.0
const STRIP_ENERGY := 2.6
const LED_GREEN := Color(0.25, 1.0, 0.4)
const LED_AMBER := Color(1.0, 0.62, 0.1)
const LED_RED := Color(1.0, 0.14, 0.08)
const STRIP_GREEN := Color(0.3, 1.0, 0.75)
## Funken an zerstörten Kästen in Kameranähe (nur Optik)
const SPARK_EVERY := Vector2(1.6, 4.2)
const SPARK_RANGE := 70.0
## STROMAUSFALL
const META := "pg"                     # [Art, An-Wert, Aus-Wert] am geschalteten Knoten
const FACADE_SHADER_PATH := "res://shaders/facade.gdshader"
const JOB_BUDGET_USEC := 3000          # Arbeit der Warteschlange je Bild
const FLICKER_STEPS := Vector2i(2, 4)  # Aussetzer je Kreis
const DIM_TINT := 0.12                 # Schriften im Dunkeln: so viel ihrer Farbe bleibt
## Leuchtende Shader, nach Dateiname (wie destruction.GLOW_*): verschwinden bzw. werden schwarzes Glas. Dazu das Schaufenster
## (shopfront_glass): Seine Lichtleiste und die Ware dahinter brennen ohne Strom nicht.
const GLOW_HIDE := ["hologram", "holo_projection", "holo_figure", "light_beam", "fx_additive", "sky_write_beam",
	"interior_cone", "clone_holo", "holo_dancer", "holo_dancer_hair",
	"light_pool_streak",   # Lichtlache mit Spur (material_library.light_pool): als ShaderMaterial nur am Namen erkennbar
	"led_wall_spill"]      # Lichtzunge unter der Riesenwand (advertising_builder._mega_spill)
const GLOW_DARK := ["video_screen", "wanted_screen", "interior_screen", "ad_poster", "holo_billboard", "status_led",
	"bulb_string", "landmark_casino_neon", "landmark_cinema_screen", "shopfront_glass"]
## Arten einer Schaltstelle (erstes Feld der Meta)
const K_LIGHT := 0
const K_FACADE := 1
const K_OVERRIDE := 2
const K_SURFACE := 3
const K_HIDE := 4
const K_TINT := 5
const K_POWERED := 6

## Ein Hauskasten oder ein Verteiler. Felder sind öffentlich (Aufträge, Techniker, Anzeige lesen sie):
class Record:
	extends RefCounted
	var kind := "box"            # "box" (Hauskasten) | "grid" (Blockverteiler)
	var state := 0               # STATE_ON / STATE_OFF / STATE_DESTROYED
	var node: Node3D = null      # Hauskasten: MeshInstance3D an der Fassade; Verteiler: StaticBody3D auf dem Gehweg
	var entry = null             # Hauskasten: sein Haus (building_interiors Entry); Verteiler: null
	var cell := Vector2i.ZERO    # Blockzelle
	var code := ""               # "BLDG 3F9A" / "BLOCK 2,-1"
	var title := ""              # "Power Box" / "Power Distributor"
	var facing := Vector3.FORWARD  # Vorderseite (waagerecht, nach außen)
	var ground_y := 0.0          # Boden vor dem Kasten (Standplatz)
	## Laufende Arbeit: Fortschritt 0..1 und was er misst ("switch" | "repair"). Die Aufträge schreiben beides; ein Abbruch lässt
	## den Fortschritt stehen (Nutzer: „Fortschritt bleibt am Kasten“), ein Zustandswechsel setzt ihn zurück.
	var progress := 0.0
	var task := ""
	var worker = null            # wer gerade daran arbeitet (Agent, Techniker) – null = niemand
	var by = null                # wer den Zustand zuletzt geändert hat (null = Beschuss, Einsturz)
	var changed_ms := 0          # Time.get_ticks_msec() der letzten Zustandsänderung
	var gone := false            # Haus eingestürzt oder Knoten weg: zählt nicht mehr
	var prop = null              # props.gd Prop (ab props.setup)
	var props = null             # props.gd selbst (revive nach der Reparatur)
	var lamps: Array = []        # Verteiler: Straßenlaternen seiner Zelle
	var entries: Array = []      # Verteiler: Häuser seiner Zelle
	var led: MeshInstance3D = null   # Hauskasten: Statusdiode; Verteiler: Leuchtleiste
	var smoke: Node3D = null     # Verteiler zerstört: Rauchfahne
	var layer := 0               # Verteiler: Kollisionsschicht (props._bury nimmt sie, die Reparatur gibt sie zurück)
	var spark_left := 0.0        # zerstört: Sekunden bis zum nächsten Funken
	var grid_ref: WeakRef = null # das Netz – schwach, damit kein Ring entsteht

	## props.gd ruft das beim Anmelden (add_object), wenn der Knoten die Meta "power_record" trägt – ohne preload dieser Datei.
	func attach_prop(p_props: Object, p_prop: Object) -> void:
		props = p_props
		prop = p_prop
		var grid: Object = grid_ref.get_ref() if grid_ref != null else null
		if grid != null:
			grid.call("_hook_prop", self)


## Häuser, deren Strom sich gerade geändert hat (an ODER aus). Kommt sofort beim Zustandswechsel, das Licht folgt danach.
signal power_changed(entries: Array)
## Ein Kasten oder Verteiler hat seinen Zustand geändert (Anzeige, Minikarte, Techniker).
signal record_changed(record: Record)

static var _instance: Node = null
## Geteilte Meshes und Materialien (je Lauf einmal, beim Verlassen freigegeben – siehe _exit_tree)
static var _meshes := {}
static var _mats := {}

var _interiors = null
var _ground := Callable()
var _records: Array = []
var _box_of := {}          # Entry -> Record
var _box_by_body := {}     # Gebäudekörper -> Record
var _grid_of := {}         # Vector2i -> Record
var _home := {}            # Entry -> Vector2i (Zelle seines Verteilers)
var _by_cell := {}         # Vector2i -> Array[Record] (Kästen und Verteiler je Zelle – pick fragt nur neun Zellen)
var _dark := {}            # Entry -> true: Haus ist dunkel geschaltet
var _down := {}            # Record -> true: nicht AN (Minikarte, Techniker – ohne über alle Einträge zu laufen)
var _dark_lamps := {}      # Vector2i -> true: Laternen der Zelle sind aus
var _jobs: Array = []      # [Schlüssel, dunkel, flackern]
var _serial := {}          # Schlüssel -> laufende Nummer (alte Flacker-Tweens brechen ab)
var _tweens := {}          # Schlüssel -> Array[Tween]
var _dead_mats := {}       # Material-ID -> ausgeschaltete Fassung
var _dead_screen: StandardMaterial3D = null
var _powered_shaders := {} # Shader-ID -> bool (deklariert "powered")
var _blockers := {}        # Vector2i (8-m-Raster) -> Array [Rect2, y0, y1]
var _spark_clock := 0.0
var _placed_relaxed := 0
var _placed_forced := 0

const BLOCKER_CELL := 8.0


# ==============================================================================
#  ÖFFENTLICH (statisch – sicher vor der Stadt, im Editor und in Tests)
# ==============================================================================

static func instance() -> Node:
	if _instance != null and is_instance_valid(_instance) and _instance.is_inside_tree():
		return _instance
	return null


## Hat dieses Haus Strom? Ohne Netz (Editor, Test, vor dem Stadtbau) immer ja.
static func has_power(entry) -> bool:
	var grid = instance()
	if grid == null or entry == null:
		return true
	return grid._powered(entry)


## Strom an diesem Punkt: im Haus darunter wie has_power, sonst der Verteiler der Zelle (Straße, Laternen).
static func has_power_at(pos: Vector3) -> bool:
	var grid = instance()
	if grid == null:
		return true
	return grid._powered_at(pos)


## Eintrag zu einem props.gd-Prop, einem Knoten des Kastens (auch Kind/Kollision) oder schon ein Eintrag – sonst null.
static func record_of(prop_or_node) -> Variant:
	if prop_or_node == null:
		return null
	# ERST die Gültigkeit, DANN "is": Ein schon freigegebener Knoten bricht bei "is Record" mit „previously freed instance“ ab
	# (Review 2026-10-13) – typeof prüft nur die Art, ohne das Objekt anzufassen.
	if typeof(prop_or_node) == TYPE_OBJECT and not is_instance_valid(prop_or_node):
		return null
	if prop_or_node is Record:
		return prop_or_node if not (prop_or_node as Record).gone else null
	var node: Node = null
	if prop_or_node is Node:
		node = prop_or_node
	elif prop_or_node is Object and "node" in prop_or_node:
		var held: Variant = prop_or_node.get("node")
		# auch hier erst die Gültigkeit: Der Knoten eines zerstörten Kastens kann schon freigegeben sein (power_repair fragt
		# weiter nach – gemessen 10.815 Fehler „previously freed instance“ in einem Freispiel-Lauf, 2026-10-19)
		if is_instance_valid(held) and held is Node:
			node = held
	var depth := 0
	while node != null and depth < 4:
		if node.has_meta(RECORD_META):
			var record: Variant = node.get_meta(RECORD_META)
			if record is Record and not (record as Record).gone:
				return record
			return null
		node = node.get_parent()
		depth += 1
	return null


## Zustand (STATE_*) – -1 für keinen Eintrag.
static func state_of(record) -> int:
	return (record as Record).state if record is Record else -1


## Abschalten (nur aus AN). Sofort – die 10 Sekunden misst der Auftrag. by = wer (Zeugen, Anzeige).
static func switch_off(record, by = null) -> void:
	var grid = instance()
	if grid != null and record is Record and (record as Record).state == STATE_ON:
		grid._set_state(record, STATE_OFF, by)


## Instand setzen (aus AUS oder ZERSTÖRT wieder AN). Sofort – die Minute misst der Auftrag.
static func repair(record, by = null) -> void:
	var grid = instance()
	if grid != null and record is Record and (record as Record).state != STATE_ON:
		grid._set_state(record, STATE_ON, by)


## Alle lebenden Einträge (Kästen und Verteiler).
static func records() -> Array:
	var grid = instance()
	if grid == null:
		return []
	return grid._records.filter(func(r: Record) -> bool: return not r.gone and is_instance_valid(r.node))


static func boxes() -> Array:
	return records().filter(func(r: Record) -> bool: return r.kind == "box")


static func distributors() -> Array:
	return records().filter(func(r: Record) -> bool: return r.kind == "grid")


## Hauskasten eines Hauses (oder null).
static func box_of(entry) -> Variant:
	var grid = instance()
	if grid == null or entry == null:
		return null
	return grid._box_of.get(entry)


## Verteiler, an dem ein Haus hängt (oder null).
static func distributor_of(entry) -> Variant:
	var grid = instance()
	if grid == null or entry == null:
		return null
	return grid._grid_of.get(grid._home_of(entry))


## Verteiler der Zelle unter pos (oder null).
static func distributor_at(pos: Vector3) -> Variant:
	var grid = instance()
	if grid == null:
		return null
	return grid._grid_of.get(cell_at(pos))


## Häuser an diesem Eintrag: Hauskasten = sein Haus, Verteiler = alle Häuser seiner Zelle.
static func entries_of(record) -> Array:
	if not (record is Record):
		return []
	var r: Record = record
	if r.kind == "box":
		return [r.entry] if r.entry != null else []
	return r.entries.duplicate()


static func is_alive(record) -> bool:
	return record is Record and not (record as Record).gone and is_instance_valid((record as Record).node)


## Braucht eine Reparatur (AUS oder ZERSTÖRT, und es gibt ihn noch)?
static func needs_repair(record) -> bool:
	return is_alive(record) and (record as Record).state != STATE_ON


## Was ein Rechtsklick tut: "switch" (AN -> AUS, SWITCH_SECONDS), "repair" (AUS/ZERSTÖRT -> AN, REPAIR_SECONDS), "" = nichts.
static func action_for(record) -> String:
	if not is_alive(record):
		return ""
	return "switch" if (record as Record).state == STATE_ON else "repair"


static func state_name(state: int) -> String:
	return STATE_NAMES[state] if state >= 0 and state < STATE_NAMES.size() else "?"


## Anzeige: "Power Box · BLDG 3F9A" / "Power Distributor · BLOCK 2,-1" (Spieltext englisch)
static func label_of(record) -> String:
	if not (record is Record):
		return ""
	return "%s · %s" % [(record as Record).title, (record as Record).code]


## Mitte des Kastens (Welt) – für Ringe, Balken, Zielanzeige.
static func position_of(record) -> Vector3:
	if not is_alive(record):
		return Vector3.ZERO
	var r: Record = record
	var size := BOX_SIZE if r.kind == "box" else GRID_SIZE
	return r.node.global_position + Vector3.UP * size.y * 0.5


## Höhe des Kastens (Trefferzylinder, Anzeige).
static func height_of(record) -> float:
	return BOX_SIZE.y if record is Record and (record as Record).kind == "box" else GRID_SIZE.y


## Standplatz vor dem Kasten (auf dem Boden): hier arbeitet, wer schaltet oder repariert.
static func work_spot(record) -> Vector3:
	if not is_alive(record):
		return Vector3.ZERO
	var r: Record = record
	var depth := BOX_SIZE.z if r.kind == "box" else GRID_SIZE.z
	var p := r.node.global_position + r.facing * (depth * 0.5 + 0.55)
	p.y = r.ground_y
	return p


## Blockzelle eines Punkts (dieselbe Rundung wie building_interiors._cell_of).
static func cell_at(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))


## Kasten unter einem Mausstrahl (Zylindertreffer wie hack_orders.radar_under, Sichtlinie gegen LAYER_BUILDINGS) – oder null.
## margin weitet die Zylinder (Pixel-Look: der Kasten ist aus der Ferne ein paar Bildpunkte groß).
static func pick(from: Vector3, dir: Vector3, margin := 0.2) -> Variant:
	var grid = instance()
	if grid == null or dir.y > -0.01:
		return null
	return grid._pick(from, dir.normalized(), margin)


## Etwas im Dunkeln Neues sofort abdunkeln (building_interiors: eben gezeigte Etage, neue Türfarbe). Ohne Flackern.
static func darken_now(roots: Array) -> void:
	var grid = instance()
	if grid == null:
		return
	var items: Array = []
	for root: Variant in roots:
		# is_instance_valid VOR "is Node" (ein freigegebener Knoten bräche bei "is" ab)
		if is_instance_valid(root) and root is Node:
			grid._collect_off(root, items)
	_set_items(items, false)


## Alle Einträge, die gerade NICHT an sind (AUS oder ZERSTÖRT) und noch existieren – billig, ohne Lauf über alle Kästen.
static func outages() -> Array:
	var grid = instance()
	if grid == null:
		return []
	var result: Array = []
	for record: Record in grid._down.keys():
		if is_alive(record):
			result.append(record)
	return result


## Ist das Haus gerade dunkel geschaltet (Licht, nicht Regel – die Regel ist has_power)?
static func is_dark(entry) -> bool:
	var grid = instance()
	return grid != null and grid._dark.has(entry)


# ==============================================================================
#  AUFBAU (city_builder.build, nur im Spiel)
# ==============================================================================

## Netz anlegen und unter root hängen. interiors = building_interiors, sidewalks = Gehweg-Navigation (dort steht der Verteiler,
## damit er ins Netz gestanzt wird), ctx = BuildContext (Parkbuchten), ground = Callable(x, z) -> Boden-Oberkante,
## free_map = freie Karte (Zellen nur, wo Häuser stehen; Plätze über den GroundIndex).
static func create(root: Node3D, interiors, sidewalks: Node3D, ctx, ground: Callable, free_map: bool) -> Node:
	var grid = new()
	grid.name = "PowerGrid"
	root.add_child(grid)
	_instance = grid
	grid._build(root, interiors, sidewalks, ctx, ground, free_map)
	return grid


## Beim Verlassen: Ringe auflösen. Ein Eintrag hält seinen Prop, der Prop hält über on_destroyed (gebundene Callable) wieder den
## Eintrag – zwei RefCounted im Kreis, die sonst als Lecks beim Beenden gemeldet werden (gemessen: ~4.000 ObjectDB-Instanzen).
func _exit_tree() -> void:
	for record: Record in _records:
		if record.prop != null:
			record.prop.set("on_destroyed", Callable())
		record.prop = null
		record.props = null
		record.entry = null
		record.entries.clear()
		record.lamps.clear()
		record.worker = null
		record.by = null
	_records.clear()
	_box_of.clear()
	_box_by_body.clear()
	_grid_of.clear()
	_home.clear()
	_dark.clear()
	_down.clear()
	_by_cell.clear()
	_jobs.clear()
	if _instance == self:
		_instance = null
		_meshes.clear()
		_mats.clear()


func _build(root: Node3D, interiors, sidewalks: Node3D, ctx, ground: Callable, free_map: bool) -> void:
	var started := Time.get_ticks_usec()
	_interiors = interiors
	_ground = ground
	var tree := root.get_tree()
	_index_blockers(sidewalks, tree)
	var entries: Array = interiors.entries.duplicate() if interiors != null else []
	# 1. HAUSKÄSTEN – in der Reihenfolge der Registrierung (fest)
	for entry in entries:
		_add_box(entry)
	# 2. ZELLEN: Rasterblöcke und Wahrzeichen-Plätze (Quadrat), dazu jede Zelle mit Häusern
	var cells := {}
	if not free_map:
		var half := Config.half_blocks()
		for gx in range(-half, half + 1):
			for gz in range(-half, half + 1):
				var landmark := Districts.landmark_at(gx, gz)
				if landmark.is_empty():
					cells[Vector2i(gx, gz)] = {"center": Vector3(gx * Config.BLOCK_SPACING, 0.0, gz * Config.BLOCK_SPACING),
						"half": Config.SIDEWALK_SIZE / 2.0}
				elif Vector2i(gx, gz) == landmark["block"]:
					var center := Districts.landmark_center(landmark)
					cells[cell_at(center)] = {"center": center, "half": Districts.landmark_slab(landmark) / 2.0}
	for entry in entries:
		if not is_instance_valid(entry.body):
			continue
		var home := cell_at(entry.body.global_position)
		_home[entry] = home
		if cells.has(home):
			continue
		var square := {}
		if not free_map:
			var landmark := Districts.landmark_at(home.x, home.y)
			if not landmark.is_empty():
				square = {"center": Districts.landmark_center(landmark), "half": Districts.landmark_slab(landmark) / 2.0}
		cells[home] = square
	# 3. VERTEILER – Zellen sortiert (feste Reihenfolge: jeder gesetzte Schrank ist für den nächsten ein Hindernis)
	var doors: Dictionary = interiors.door_spots_by_block() if interiors != null else {}
	var parking: Array = []
	if ctx != null and "parking_spots" in ctx:
		parking.append_array(ctx.parking_spots)
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	for cell: Vector2i in keys:
		_add_distributor(sidewalks, cell, cells[cell], entries, doors, parking)
	# 4. Häuser und Laternen den Verteilern zuordnen
	for entry in entries:
		var dist: Record = _grid_of.get(_home_of(entry))
		if dist != null:
			dist.entries.append(entry)
	for lamp in tree.get_nodes_in_group("street_lights"):
		if lamp is Node3D and (lamp as Node3D).is_inside_tree():
			var dist: Record = _grid_of.get(cell_at((lamp as Node3D).global_position))
			if dist != null:
				dist.lamps.append(lamp)
	for record: Record in _records:
		_apply_look(record)
	if interiors != null and interiors.has_signal("building_removed"):
		interiors.building_removed.connect(_on_building_removed)
	_blockers.clear()   # nur für den Aufbau
	print("Stromnetz: %d Hauskästen, %d Verteiler (%d mit gelockerter Platzwahl, %d erzwungen) in %.1f ms" % [
		_box_of.size(), _grid_of.size(), _placed_relaxed, _placed_forced, (Time.get_ticks_usec() - started) / 1000.0])


func _file(record: Record) -> void:
	if not _by_cell.has(record.cell):
		_by_cell[record.cell] = []
	(_by_cell[record.cell] as Array).append(record)


func _home_of(entry) -> Vector2i:
	if _home.has(entry):
		return _home[entry]
	if entry != null and is_instance_valid(entry.body):
		return cell_at(entry.body.global_position)
	return Vector2i(1 << 20, 1 << 20)


# ------------------------------------------------------------------------------
#  Hindernisse für die Platzwahl (nur während des Aufbaus)
# ------------------------------------------------------------------------------

## Grundflächen aller festen Körper unter den Gehwegen (je Körper EIN Rechteck über alle seine Formen – bei einem Haus ist das
## sein Grundriss, so landet auch nichts zwischen seinen Innenwänden) und die Plätze der Straßenmöbel.
func _index_blockers(sidewalks: Node3D, tree: SceneTree) -> void:
	_blockers.clear()
	if sidewalks != null:
		for child in sidewalks.get_children():
			var body := child as CollisionObject3D
			if body == null or (body.collision_layer & (Config.LAYER_BUILDINGS | Config.LAYER_RAILING)) == 0:
				continue
			var box := AABB()
			var any := false
			for part in body.get_children():
				var shape_node := part as CollisionShape3D
				if shape_node == null or shape_node.disabled or shape_node.shape == null:
					continue
				var local := _shape_aabb(shape_node.shape)
				if local.size == Vector3.ZERO:
					continue
				var world := shape_node.global_transform * local
				box = world if not any else box.merge(world)
				any = true
			if any:
				_add_blocker(Rect2(box.position.x, box.position.z, box.size.x, box.size.z), box.position.y, box.end.y)
	for group: String in ["street_lights", "trees", "ad_columns", "vending_machines", "holo_projectors", "props"]:
		for node in tree.get_nodes_in_group(group):
			if node is Node3D and (node as Node3D).is_inside_tree():
				var p := (node as Node3D).global_position
				_add_blocker(Rect2(p.x - 0.7, p.z - 0.7, 1.4, 1.4), p.y - 1.0, p.y + 3.0)
	# KIOSKS der Kellereingänge (Etappe 3): Ihre Gehäuse hängen unter „Underground“, nicht unter sidewalks – die Grundflächen
	# kommen aus dem Plan des Stadtbaus (UndergroundPlan.kiosks, gedrehte Rechtecke), als achsparalleler Kasten drumherum.
	for raw: Variant in UndergroundPlan.kiosks:
		if not (raw is Dictionary):
			continue
		var f: Dictionary = raw
		var c: Vector2 = f.get("c", Vector2.ZERO)
		var half: Vector2 = f.get("half", Vector2.ZERO)
		var yaw := float(f.get("yaw", 0.0))
		var ex := absf(half.x * cos(yaw)) + absf(half.y * sin(yaw))
		var ez := absf(half.x * sin(yaw)) + absf(half.y * cos(yaw))
		var ground := Terrain.ground_at(c.x, c.y)
		_add_blocker(Rect2(c.x - ex, c.y - ez, ex * 2.0, ez * 2.0), ground - 1.0, ground + 3.5)


static func _shape_aabb(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is CylinderShape3D:
		var c := shape as CylinderShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is CapsuleShape3D:
		var k := shape as CapsuleShape3D
		return AABB(Vector3(-k.radius, -k.height * 0.5, -k.radius), Vector3(k.radius * 2.0, k.height, k.radius * 2.0))
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
	if shape is ConvexPolygonShape3D:
		var points := (shape as ConvexPolygonShape3D).points
		if points.is_empty():
			return AABB()
		var box := AABB(points[0], Vector3.ZERO)
		for p in points:
			box = box.expand(p)
		return box
	return AABB()


func _add_blocker(rect: Rect2, y0: float, y1: float) -> void:
	for cx in range(floori(rect.position.x / BLOCKER_CELL), floori(rect.end.x / BLOCKER_CELL) + 1):
		for cz in range(floori(rect.position.y / BLOCKER_CELL), floori(rect.end.y / BLOCKER_CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _blockers.has(key):
				_blockers[key] = []
			(_blockers[key] as Array).append([rect, y0, y1])


## Ist das Rechteck (Welt x/z) zwischen y0 und y1 frei?
func _rect_free(rect: Rect2, y0: float, y1: float) -> bool:
	for cx in range(floori(rect.position.x / BLOCKER_CELL), floori(rect.end.x / BLOCKER_CELL) + 1):
		for cz in range(floori(rect.position.y / BLOCKER_CELL), floori(rect.end.y / BLOCKER_CELL) + 1):
			var bucket: Variant = _blockers.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for blocker: Array in bucket:
				var other: Rect2 = blocker[0]
				if float(blocker[2]) <= y0 or float(blocker[1]) >= y1:
					continue
				if rect.intersects(other):
					return false
	return true


## Grundriss (x/z) eines Schranks mit Vorderseite n: tangential um side, nach vorn um front gewachsen, nach hinten gar nicht
## (die Rückseite steht an der Hausflucht – sonst stieße jeder Platz an die eigene Wand).
static func _footprint(center: Vector3, n: Vector3, size: Vector3, side: float, front: float) -> Rect2:
	var t := n.cross(Vector3.UP)
	var corners: Array[Vector3] = []
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			var depth := (size.z * 0.5 + front) if b > 0.0 else size.z * 0.5
			corners.append(center + t * a * (size.x * 0.5 + side) + n * b * depth)
	var rect := Rect2(corners[0].x, corners[0].z, 0.0, 0.0)
	for c in corners:
		rect = rect.expand(Vector2(c.x, c.z))
	return rect


static func _grain(at: Vector3, salt: float) -> float:
	var v := sin(at.x * 12.9898 + at.z * 78.233 + salt * 37.719) * 43758.5453
	return v - floor(v)


# ------------------------------------------------------------------------------
#  Hauskasten
# ------------------------------------------------------------------------------

func _add_box(entry) -> void:
	var body: Node3D = entry.body
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return
	var spot := _box_spot(entry)
	if spot.is_empty():
		return
	var foot: Vector3 = spot["pos"]
	var n: Vector3 = spot["normal"]
	var record := Record.new()
	record.kind = "box"
	record.entry = entry
	record.cell = cell_at(body.global_position)
	record.code = "BLDG %s" % Names.building_id(body.global_position)
	record.title = "Power Box"
	record.facing = n
	record.ground_y = foot.y - BOX_BOTTOM
	record.grid_ref = weakref(self)
	var root := MeshInstance3D.new()
	root.name = "PowerBox"
	root.mesh = _box_mesh(false)
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta("kind", KIND_BOX)
	root.set_meta("prop_height", BOX_SIZE.y)
	root.set_meta("prop_foot", Vector3.ZERO)
	root.set_meta("power_ground", record.ground_y)   # props._break_power: Splitter fallen auf den Gehweg, nicht auf 0,9 m
	root.set_meta(RECORD_META, record)
	root.add_to_group("props")
	body.add_child(root)
	root.global_transform = Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), foot)
	var led := MeshInstance3D.new()
	led.name = "Led"
	led.mesh = MeshFactory.box(Vector3(0.045, 0.045, 0.02))
	led.position = Vector3(0.17, 0.66, BOX_SIZE.z * 0.5 + 0.018)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(led)
	record.node = root
	record.led = led
	_records.append(record)
	_file(record)
	_box_of[entry] = record
	_box_by_body[body] = record
	# Der Kasten ist für die Verteiler ein Hindernis (kein Schrank vor einem Hauskasten)
	_add_blocker(_footprint(foot, n, BOX_SIZE, 0.2, 0.2), foot.y - BOX_BOTTOM, foot.y + BOX_SIZE.y)


## Platz des Hauskastens: an der Fassade der Haupttür, BOX_DOOR_GAP neben der Tür (zuerst zur Hausmitte hin), sonst etwas
## weiter, sonst an einer der weiteren Türen. Gegen Automaten, Säulen, Laternen und Bäume an der Wand. Nichts davon würfelt.
func _box_spot(entry) -> Dictionary:
	var c: Vector3 = entry.body.global_position
	var size: Vector3 = entry.size
	var bottom := c.y - size.y / 2.0
	var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
	doors.append_array(entry.extra_doors)
	var fallback := {}
	for door: Dictionary in doors:
		var n: Vector3 = door["normal"]
		var tangent := n.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		var offset := float(door["offset"])
		var limit := half_side - BOX_SIZE.x / 2.0 - BOX_EDGE
		var first := -1.0 if offset > 0.01 else 1.0
		if absf(offset) <= 0.01:
			first = 1.0 if _grain(c, 71.0) < 0.5 else -1.0
		for gap: float in [BOX_DOOR_GAP, BOX_DOOR_GAP_FAR]:
			for s: float in [first, -first]:
				var o := offset + s * gap
				if absf(o) > limit:
					continue
				var foot := c + n * (half_ext + BOX_SIZE.z / 2.0 + BOX_WALL_GAP) + tangent * o
				foot.y = bottom + BOX_BOTTOM
				var spot := {"pos": foot, "normal": n}
				if fallback.is_empty():
					fallback = spot
				if _rect_free(_footprint(foot, n, BOX_SIZE, 0.15, 0.25), bottom + 0.05, foot.y + BOX_SIZE.y):
					return spot
	if fallback.is_empty():
		# Fassade zu schmal für Tür und Kasten nebeneinander: so weit wie möglich von der Tür weg, auf derselben Wand
		var n: Vector3 = entry.door_normal
		var half_side := MeshFactory.side_half_length(size, n)
		var limit := maxf(0.0, half_side - BOX_SIZE.x / 2.0 - BOX_EDGE)
		var o := limit * (-1.0 if float(entry.door_offset) > 0.0 else 1.0)
		var foot := c + n * (MeshFactory.facade_half_extent(size, n) + BOX_SIZE.z / 2.0 + BOX_WALL_GAP) + n.cross(Vector3.UP) * o
		foot.y = bottom + BOX_BOTTOM
		fallback = {"pos": foot, "normal": n}
	return fallback


# ------------------------------------------------------------------------------
#  Verteiler
# ------------------------------------------------------------------------------

func _add_distributor(sidewalks: Node3D, cell: Vector2i, square: Dictionary, entries: Array, doors: Dictionary,
		parking: Array) -> void:
	if sidewalks == null:
		return
	var spots: Array = _square_spots(cell, square) if not square.is_empty() else _house_spots(cell, entries)
	if spots.is_empty():
		return
	var near_doors := PackedVector2Array()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Variant = doors.get(cell + Vector2i(dx, dz))
			if list is PackedVector2Array:
				near_doors.append_array(list)
	var chosen: Array = []
	for strict: bool in [true, false]:
		for spot: Array in spots:
			if _grid_spot_ok(spot[0], spot[1], near_doors, parking, strict, square.is_empty()):
				chosen = spot
				break
		if not chosen.is_empty():
			if not strict:
				_placed_relaxed += 1
			break
	if chosen.is_empty():
		chosen = spots[0]
		_placed_forced += 1
	var foot: Vector3 = chosen[0]
	var n: Vector3 = chosen[1]
	foot.y = _ground_at(foot.x, foot.z)
	var record := Record.new()
	record.kind = "grid"
	record.cell = cell
	record.code = "BLOCK %d,%d" % [cell.x, cell.y]
	record.title = "Power Distributor"
	record.facing = n
	record.ground_y = foot.y
	record.grid_ref = weakref(self)
	var body := StaticBody3D.new()
	body.name = "PowerDistributor_%d_%d" % [cell.x, cell.y]
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.position = foot
	body.rotation = Vector3(0.0, atan2(n.x, n.z), 0.0)
	body.set_meta("kind", KIND_GRID)
	body.set_meta("prop_height", GRID_SIZE.y)
	body.set_meta("prop_foot", Vector3.ZERO)
	body.set_meta(RECORD_META, record)
	body.add_to_group("props")
	var shape := BoxShape3D.new()
	shape.size = GRID_SIZE
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = Vector3(0.0, GRID_SIZE.y * 0.5, 0.0)
	body.add_child(collision)
	var cabinet := MeshInstance3D.new()
	cabinet.name = "Cabinet"
	cabinet.mesh = _grid_mesh(false)
	body.add_child(cabinet)
	var strip := MeshInstance3D.new()
	strip.name = "StatusStrip"
	strip.mesh = MeshFactory.box(Vector3(1.0, 0.05, 0.02))
	strip.position = Vector3(0.0, 1.5, GRID_SIZE.z * 0.5 + 0.02)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(strip)
	sidewalks.add_child(body)
	record.node = body
	record.led = strip
	record.layer = body.collision_layer
	_records.append(record)
	_file(record)
	_grid_of[cell] = record
	_add_blocker(_footprint(foot, n, GRID_SIZE, 0.3, 0.3), foot.y - 0.2, foot.y + GRID_SIZE.y)


## Plätze an den Ecken eines Rasterquadrats (Block oder Wahrzeichen-Platz): an der Hausflucht, Rückseite zum Haus, Front zur
## Straße – die Zebrastreifen-Zugänge liegen am Bordstein, die Möbel des Straßenbaus enden 24,5 m vor der Blockmitte.
## Ecken nah an der eigenen Zelle zuerst (Superblock mit mehreren Zellen), sonst dreht ein Ortshash den Anfang.
func _square_spots(cell: Vector2i, square: Dictionary) -> Array:
	var center: Vector3 = square["center"]
	var half := float(square["half"])
	var line := half - Config.SIDEWALK_SETBACK
	var out := line + GRID_SIZE.z * 0.5 + GRID_WALL_GAP
	var target := Vector3(cell.x * Config.BLOCK_SPACING, 0.0, cell.y * Config.BLOCK_SPACING)
	var turn := posmod(hash(Vector3i(cell.x, 4111, cell.y)), 8)
	var raw: Array = []
	for k in GRID_CORNER_STEPS.size():
		var along := line - GRID_CORNER_GAP - GRID_SIZE.x * 0.5 - GRID_CORNER_STEPS[k]
		var index := 0
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner := center + Vector3(sx * line, 0.0, sz * line)
				var rank := roundi(Vector2(corner.x - target.x, corner.z - target.z).length() / 8.0)
				raw.append([center + Vector3(sx * out, 0.0, sz * along), Vector3(sx, 0.0, 0.0), k, rank, posmod(index + turn, 8)])
				index += 1
				raw.append([center + Vector3(sx * along, 0.0, sz * out), Vector3(0.0, 0.0, sz), k, rank, posmod(index + turn, 8)])
				index += 1
	raw.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[2]) != int(b[2]):
			return int(a[2]) < int(b[2])
		if int(a[3]) != int(b[3]):
			return int(a[3]) < int(b[3])
		return int(a[4]) < int(b[4]))
	var spots: Array = []
	for r: Array in raw:
		spots.append([r[0], r[1]])
	return spots


## Freie Karte (oder Zelle ohne Raster): an den Häusern der Zelle, größtes zuerst – an einer Türfassade nahe einer Hausecke,
## dann an den übrigen Seiten. Ob dort Gehweg ist, prüft _grid_spot_ok über den GroundIndex.
func _house_spots(cell: Vector2i, entries: Array) -> Array:
	var mine: Array = []
	for entry in entries:
		if is_instance_valid(entry.body) and _home_of(entry) == cell:
			mine.append(entry)
	mine.sort_custom(func(a, b) -> bool:
		var area_a: float = a.size.x * a.size.z
		var area_b: float = b.size.x * b.size.z
		if not is_equal_approx(area_a, area_b):
			return area_a > area_b
		var pa: Vector3 = a.body.global_position
		var pb: Vector3 = b.body.global_position
		return pa.x < pb.x or (pa.x == pb.x and pa.z < pb.z))
	var spots: Array = []
	for entry in mine:
		var c: Vector3 = entry.body.global_position
		var size: Vector3 = entry.size
		var sides: Array[Vector3] = [entry.door_normal]
		for door: Dictionary in entry.extra_doors:
			if not sides.has(door["normal"]):
				sides.append(door["normal"])
		for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			if not sides.has(n):
				sides.append(n)
		for n: Vector3 in sides:
			var t := n.cross(Vector3.UP)
			var half_ext := MeshFactory.facade_half_extent(size, n)
			var along := MeshFactory.side_half_length(size, n) - GRID_CORNER_GAP - GRID_SIZE.x * 0.5
			if along < 0.0:
				continue
			for s: float in [1.0, -1.0]:
				spots.append([c + n * (half_ext + GRID_SIZE.z * 0.5 + GRID_WALL_GAP) + t * s * along, n])
	return spots


func _grid_spot_ok(foot: Vector3, n: Vector3, doors: PackedVector2Array, parking: Array, strict: bool, free_map: bool) -> bool:
	var ground := _ground_at(foot.x, foot.z)
	var rect := _footprint(foot, n, GRID_SIZE, 0.3 if strict else 0.1, 0.45 if strict else 0.2)
	if not _rect_free(rect, ground - 0.2, ground + GRID_SIZE.y):
		return false
	var clear := GRID_DOOR_CLEAR if strict else GRID_DOOR_CLEAR_RELAXED
	var flat := Vector2(foot.x, foot.z)
	for door in doors:
		if flat.distance_to(door) < clear:
			return false
	for bay: Variant in parking:
		if bay is Dictionary and (bay as Dictionary).get("pos") is Vector3:
			var at: Vector3 = bay["pos"]
			if flat.distance_to(Vector2(at.x, at.z)) < GRID_PARK_CLEAR:
				return false
	# Ecken des Schranks: kein Haus darunter, Gelände flach genug, auf der freien Karte Gehweg/Pflaster (keine Fahrbahn, kein Zebra)
	var t := n.cross(Vector3.UP)
	var index = FreeformRuntime.ground_index() if free_map else null
	var low := INF
	var high := -INF
	for a: float in [-0.5, 0.5]:
		for b: float in [-0.5, 0.5]:
			var p := foot + t * a * GRID_SIZE.x + n * b * GRID_SIZE.z
			if _interiors != null and _interiors.building_at(p) != null:
				return false
			var h := _ground_at(p.x, p.z)
			low = minf(low, h)
			high = maxf(high, h)
			if index != null and not bool(index.is_walkway(p.x, p.z, false)):
				return false
	if high - low > GRID_SLOPE_MAX:
		return false
	return true


func _ground_at(x: float, z: float) -> float:
	if _ground.is_valid():
		return float(_ground.call(x, z))
	return Config.SIDEWALK_HEIGHT


# ==============================================================================
#  BILD: Meshes, Materialien, Zustandsbild
# ==============================================================================

## Kasten-Mesh (eine Fläche, Farben als Vertexfarben – ein Material, ein Draw Call). broken = offene Tür, verrußt, Kabel.
static func _box_mesh(broken: bool) -> ArrayMesh:
	var key := "box_broken" if broken else "box"
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := BOX_SIZE.x
	var h := BOX_SIZE.y
	var d := BOX_SIZE.z
	var metal := Color(0.47, 0.49, 0.51) if not broken else Color(0.13, 0.12, 0.11)
	var lid := Color(0.36, 0.37, 0.39) if not broken else Color(0.09, 0.085, 0.08)
	var door := Color(0.53, 0.55, 0.57) if not broken else Color(0.16, 0.15, 0.13)
	var dark := Color(0.1, 0.1, 0.11)
	var pipe := Color(0.3, 0.31, 0.33)
	var front := d * 0.5
	_cube(st, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), metal)
	_cube(st, Vector3(w + 0.06, 0.035, d + 0.05), Vector3(0.0, h + 0.0175, 0.02), lid)
	if not broken:
		_cube(st, Vector3(w - 0.06, h - 0.08, 0.012), Vector3(0.0, h * 0.5, front + 0.006), door)
		_cube(st, Vector3(0.025, 0.09, 0.03), Vector3(0.17, h * 0.52, front + 0.027), dark)
		for i in 3:
			_cube(st, Vector3(0.2, 0.012, 0.006), Vector3(-0.05, 0.14 + i * 0.04, front + 0.015), dark)
		# Warnaufkleber: gelbes Feld mit schwarzem Blitz
		_cube(st, Vector3(0.11, 0.1, 0.004), Vector3(-0.1, h * 0.77, front + 0.014), Color(0.95, 0.78, 0.12))
		_cube(st, Vector3(0.022, 0.065, 0.004), Vector3(-0.1, h * 0.77, front + 0.018), Color(0.04, 0.04, 0.04),
			Basis(Vector3.BACK, 0.35))
	else:
		# Tür aufgesprengt: hängt 100° offen an der linken Kante, dahinter das schwarze Innere mit losen Kabeln
		var hinge := Vector3(-(w - 0.06) * 0.5, h * 0.5, front + 0.006)
		var swing := Basis(Vector3.UP, deg_to_rad(-100.0))
		_cube(st, Vector3(w - 0.06, h - 0.08, 0.012), hinge + swing * Vector3((w - 0.06) * 0.5, 0.0, 0.0), door, swing)
		_cube(st, Vector3(w - 0.06, h - 0.08, 0.01), Vector3(0.0, h * 0.5, front - 0.004), Color(0.025, 0.025, 0.028))
		_cube(st, Vector3(0.015, 0.26, 0.015), Vector3(0.06, h * 0.32, front + 0.01), Color(0.7, 0.12, 0.08), Basis(Vector3.BACK, 0.4))
		_cube(st, Vector3(0.015, 0.2, 0.015), Vector3(-0.08, h * 0.28, front + 0.012), Color(0.85, 0.7, 0.1), Basis(Vector3.BACK, -0.3))
		# Rußfahne über dem Kasten an der Wand
		_cube(st, Vector3(w * 0.8, 0.45, 0.004), Vector3(0.0, h + 0.26, -d * 0.5 - BOX_WALL_GAP + 0.004), Color(0.03, 0.03, 0.03))
	# Kabel: nach oben in die Wand, nach unten in den Boden
	_cube(st, Vector3(0.06, 0.95, 0.06), Vector3(-0.17, h + 0.475, -d * 0.5 + 0.04), pipe)
	_cube(st, Vector3(0.06, 0.06, 0.12), Vector3(-0.17, h + 0.92, -d * 0.5 - 0.02), pipe)
	_cube(st, Vector3(0.06, BOX_BOTTOM, 0.06), Vector3(0.15, -BOX_BOTTOM * 0.5, -d * 0.5 + 0.04), pipe)
	var mesh := st.commit()
	mesh.surface_set_material(0, _vertex_material())
	_meshes[key] = mesh
	return mesh


## Verteiler-Mesh: Betonsockel, Schrank mit Doppeltür, Lüftungsschlitzen, Warnschild, Typenschild, Dachkante. broken = linke Tür
## aufgerissen, verrußt, Inneres schwarz.
static func _grid_mesh(broken: bool) -> ArrayMesh:
	var key := "grid_broken" if broken else "grid"
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := GRID_SIZE.x
	var h := GRID_SIZE.y
	var d := GRID_SIZE.z
	var plinth := 0.12
	var body := Color(0.3, 0.37, 0.33) if not broken else Color(0.1, 0.1, 0.09)
	var door := Color(0.35, 0.42, 0.38) if not broken else Color(0.13, 0.12, 0.11)
	var cap := Color(0.21, 0.25, 0.23) if not broken else Color(0.07, 0.07, 0.065)
	var dark := Color(0.07, 0.08, 0.08)
	var front := d * 0.5
	_cube(st, Vector3(w + 0.12, plinth, d + 0.12), Vector3(0.0, plinth * 0.5, 0.0), Color(0.42, 0.41, 0.39))
	_cube(st, Vector3(w, h - plinth - 0.08, d), Vector3(0.0, plinth + (h - plinth - 0.08) * 0.5, 0.0), body)
	_cube(st, Vector3(w + 0.1, 0.08, d + 0.1), Vector3(0.0, h - 0.04, 0.0), cap)
	var door_h := h - plinth - 0.3
	var door_y := plinth + 0.1 + door_h * 0.5
	for side: float in [-1.0, 1.0]:
		var dx := side * (w * 0.25 - 0.005)
		if broken and side < 0.0:
			# linke Tür aufgerissen: 70° offen an der Außenkante, dahinter schwarz mit Sammelschienen
			var hinge := Vector3(-w * 0.5 + 0.02, door_y, front + 0.008)
			var swing := Basis(Vector3.UP, deg_to_rad(-70.0))
			_cube(st, Vector3(w * 0.5 - 0.04, door_h, 0.015), hinge + swing * Vector3(w * 0.25 - 0.02, 0.0, 0.0), door, swing)
			_cube(st, Vector3(w * 0.5 - 0.04, door_h, 0.01), Vector3(dx, door_y, front - 0.004), Color(0.02, 0.02, 0.025))
			for i in 3:
				_cube(st, Vector3(0.5, 0.03, 0.03), Vector3(dx, door_y + 0.3 - i * 0.25, front - 0.02), Color(0.55, 0.35, 0.15))
			continue
		_cube(st, Vector3(w * 0.5 - 0.04, door_h, 0.015), Vector3(dx, door_y, front + 0.008), door)
		_cube(st, Vector3(0.03, 0.14, 0.04), Vector3(side * 0.07, door_y, front + 0.035), dark)
		for i in 4:
			_cube(st, Vector3(0.4, 0.02, 0.012), Vector3(dx, plinth + 0.22 + i * 0.06, front + 0.02), dark)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_cube(st, Vector3(0.012, 0.02, 0.4), Vector3(side * (w * 0.5 + 0.006), plinth + 0.9 + i * 0.07, 0.0), dark)
	if not broken:
		# Warnschild (gelbes Dreieck mit schwarzem Blitz) auf der linken, Typenschild auf der rechten Tür
		_triangle(st, Vector3(-w * 0.25, door_y + door_h * 0.22, front + 0.017), 0.3, Color(0.96, 0.78, 0.1))
		_cube(st, Vector3(0.03, 0.12, 0.004), Vector3(-w * 0.25, door_y + door_h * 0.2, front + 0.021), Color(0.04, 0.04, 0.04),
			Basis(Vector3.BACK, 0.35))
		_cube(st, Vector3(0.22, 0.08, 0.004), Vector3(w * 0.25, door_y + door_h * 0.24, front + 0.017), Color(0.78, 0.78, 0.74))
	else:
		_cube(st, Vector3(w * 0.9, 0.5, 0.004), Vector3(0.1, h - 0.35, front + 0.02), Color(0.03, 0.03, 0.03))
	var mesh := st.commit()
	mesh.surface_set_material(0, _vertex_material())
	_meshes[key] = mesh
	return mesh


## Quader in den SurfaceTool (sechs Flächen, Normale und Farbe je Fläche).
static func _cube(st: SurfaceTool, size: Vector3, center: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var faces := [
		[Vector3.RIGHT, [Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz)]],
		[Vector3.LEFT, [Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz)]],
		[Vector3.UP, [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz)]],
		[Vector3.DOWN, [Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)]],
		[Vector3.BACK, [Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz)]],
		[Vector3.FORWARD, [Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz)]],
	]
	for face: Array in faces:
		var n: Vector3 = basis * (face[0] as Vector3)
		var q: Array = face[1]
		var p: Array[Vector3] = []
		for v: Vector3 in q:
			p.append(center + basis * v)
		_quad(st, p[0], p[1], p[2], p[3], n, color)


## Vierecks-Fläche mit Normale n. Godot zeichnet Dreiecke im UHRZEIGERSINN (von vorn gesehen) als Vorderseite – die Reihenfolge
## wird hier aus der Normale bestimmt, nicht aus der Annahme über die Eckenfolge.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
	var order: Array[Vector3] = [a, b, c, a, c, d]
	if (b - a).cross(c - a).dot(n) > 0.0:
		order = [a, c, b, a, d, c]
	for v in order:
		st.set_normal(n)
		st.set_color(color)
		st.add_vertex(v)


## Gleichseitiges Dreieck (Warnschild) in der x/y-Ebene, Vorderseite +Z.
static func _triangle(st: SurfaceTool, center: Vector3, side: float, color: Color) -> void:
	var r := side / sqrt(3.0)
	var top := center + Vector3(0.0, r, 0.0)
	var left := center + Vector3(-side * 0.5, -r * 0.5, 0.0)
	var right := center + Vector3(side * 0.5, -r * 0.5, 0.0)
	var n := Vector3.BACK
	var order: Array[Vector3] = [top, left, right]
	if (left - top).cross(right - top).dot(n) > 0.0:
		order = [top, right, left]
	for v in order:
		st.set_normal(n)
		st.set_color(color)
		st.add_vertex(v)


static func _vertex_material() -> StandardMaterial3D:
	if _mats.has("vertex"):
		return _mats["vertex"]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.metallic = 0.35
	mat.roughness = 0.55
	_mats["vertex"] = mat
	return mat


## Leuchtmaterial der Diode/Leiste (geteilt je Farbe und Stärke). energy 0 = dunkel (kein Strom, zerstört).
static func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(false), energy]
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	if energy > 0.0:
		mat.albedo_color = color.darkened(0.6)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
	else:
		mat.albedo_color = color.darkened(0.88)
		mat.roughness = 0.35
	_mats[key] = mat
	return mat


## Zustandsbild: Diode/Leiste, heiles oder kaputtes Mesh, Rauch, Kollision. Der Hauskasten zeigt AN grün, AN ohne Verteiler
## dunkel (kein Strom), AUS bernstein, ZERSTÖRT rot; der Verteiler AN grün-türkis, AUS bernstein, ZERSTÖRT dunkel.
func _apply_look(record: Record) -> void:
	if not is_alive(record):
		return
	var broken := record.state == STATE_DESTROYED
	if record.kind == "box":
		(record.node as MeshInstance3D).mesh = _box_mesh(broken)
		var led_mat: Material
		match record.state:
			STATE_ON:
				var feed: Record = _grid_of.get(record.cell)
				var fed := feed == null or feed.state == STATE_ON
				led_mat = _glow_material(LED_GREEN, LED_ENERGY) if fed else _glow_material(LED_GREEN, 0.0)
			STATE_OFF:
				led_mat = _glow_material(LED_AMBER, LED_ENERGY)
			_:
				led_mat = _glow_material(LED_RED, LED_ENERGY * 0.7)
		if record.led != null and is_instance_valid(record.led):
			record.led.material_override = led_mat
			record.led.visible = true
		return
	var cabinet := record.node.get_node_or_null("Cabinet") as MeshInstance3D
	if cabinet != null:
		cabinet.mesh = _grid_mesh(broken)
	if record.led != null and is_instance_valid(record.led):
		match record.state:
			STATE_ON:
				record.led.material_override = _glow_material(STRIP_GREEN, STRIP_ENERGY)
			STATE_OFF:
				record.led.material_override = _glow_material(LED_AMBER, STRIP_ENERGY)
			_:
				record.led.material_override = _glow_material(LED_RED, 0.0)
	if broken:
		if record.smoke == null or not is_instance_valid(record.smoke):
			record.smoke = Fx.smoke_plume(record.node, Vector3(-0.3, GRID_SIZE.y * 0.6, GRID_SIZE.z * 0.5), 0.22,
				Color(0.07, 0.065, 0.06), true)
	elif record.smoke != null:
		if is_instance_valid(record.smoke):
			Fx.extinguish(record.smoke, 1.2)
		record.smoke = null
	var body := record.node as CollisionObject3D
	if body != null and not broken and body.collision_layer == 0 and record.layer != 0:
		body.collision_layer = record.layer   # unter einem Einsturz begraben (props._bury) und wieder aufgestellt


# ==============================================================================
#  ZUSTAND
# ==============================================================================

## props.gd hat den Prop angemeldet (Record.attach_prop): ab jetzt hört der Eintrag auf Zerstörung.
func _hook_prop(record: Record) -> void:
	if record.prop == null:
		return
	record.prop.set("on_destroyed", Callable(self, "_on_prop_destroyed").bind(record))


## props.gd: Kasten zerschossen, gesprengt oder unter einem Einsturz begraben (buried).
func _on_prop_destroyed(_buried: bool, record: Record) -> void:
	_set_state(record, STATE_DESTROYED, null)


func _set_state(record: Record, state: int, by) -> void:
	if net_puppet and not _net_apply:
		return   # Multiplayer Stufe 3b (2026-11-18): beim Mitspieler schaltet nur POWER (net_set_state)
	if record.gone or record.state == state:
		return
	var touched: Array = entries_of(record)
	var before := {}
	for entry in touched:
		before[entry] = _powered(entry)
	var old := record.state
	record.state = state
	if net_bus != null:
		net_bus.call("power", _records.find(record), state, _net_at(record))   # Multiplayer Stufe 3b (2026-11-18): POWER
	if state == STATE_ON:
		_down.erase(record)
	else:
		_down[record] = true
	record.by = by
	record.changed_ms = Time.get_ticks_msec()
	record.progress = 0.0
	record.task = ""
	if state == STATE_ON and old == STATE_DESTROYED:
		_revive(record)
	_apply_look(record)
	if record.kind == "grid":
		for entry in touched:
			var box: Record = _box_of.get(entry)
			if box != null:
				_apply_look(box)   # Dioden der Hauskästen: ohne Verteiler dunkel
		_refresh_lamps(record)
	var changed: Array = []
	for entry in touched:
		if bool(before[entry]) != _powered(entry):
			changed.append(entry)
	_refresh(touched)
	record_changed.emit(record)
	if not changed.is_empty():
		power_changed.emit(changed)


## Zerstörter Kasten wieder heil: props zählt ihn wieder (Leben voll, Explosion scharf), der Rückruf wird neu gesetzt.
func _revive(record: Record) -> void:
	if record.node != null and is_instance_valid(record.node) and not record.node.visible:
		record.node.visible = true   # unter einem Einsturz begraben (props._bury)
	if record.props != null and is_instance_valid(record.props) and record.prop != null:
		if record.props.has_method("revive"):
			record.props.call("revive", record.prop)
		_hook_prop(record)


func _on_building_removed(body: Node3D) -> void:
	var record: Record = _box_by_body.get(body)
	if record == null:
		return
	record.gone = true
	_down.erase(record)
	_box_by_body.erase(body)
	_box_of.erase(record.entry)
	_dark.erase(record.entry)
	# Review 2026-10-13: Wartende Aufträge und laufendes Flackern des Hauses verwerfen – der Einsturz hat es eben selbst
	# abgeschaltet (destruction._power_fail), ein später Auftrag zum Wiedereinschalten ließe den sinkenden Körper aufleuchten.
	_unqueue(record.entry)
	_serial.erase(record.entry)
	var dist: Record = _grid_of.get(_home_of(record.entry))
	if dist != null:
		dist.entries.erase(record.entry)
	_home.erase(record.entry)


func _powered(entry) -> bool:
	var box: Record = _box_of.get(entry)
	if box != null and not box.gone and box.state != STATE_ON:
		return false
	var dist: Record = _grid_of.get(_home_of(entry))
	return dist == null or dist.gone or dist.state == STATE_ON


func _powered_at(pos: Vector3) -> bool:
	if _interiors != null and is_instance_valid(_interiors):
		var entry = _interiors.building_at(pos)
		if entry != null:
			return _powered(entry)
	var dist: Record = _grid_of.get(cell_at(pos))
	return dist == null or dist.gone or dist.state == STATE_ON


func _pick(from: Vector3, dir: Vector3, margin: float) -> Variant:
	# Kästen stehen bodennah: Der Strahl kreuzt die Höhen 0..2 m nur in der Nähe seines Bodenpunkts
	var t_ground := from.y / maxf(-dir.y, 0.01)
	var ground := from + dir * t_ground
	var center := cell_at(ground)
	var best: Record = null
	var best_t := INF
	var candidates: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = _by_cell.get(center + Vector2i(dx, dz))
			if bucket is Array:
				candidates.append_array(bucket)
	for record: Record in candidates:
		if record.gone or not is_instance_valid(record.node) or not record.node.is_visible_in_tree():
			continue
		var base := record.node.global_position
		var radius := (0.32 if record.kind == "box" else 0.8) + margin
		var height := height_of(record) + margin
		var t := _cylinder_hit(from, dir, base - Vector3.UP * margin * 0.5, radius, height)
		if t < best_t:
			best_t = t
			best = record
	if best == null:
		return null
	# Sichtlinie: steht ein Haus davor (Kasten auf der Rückseite), zählt der Treffer nicht
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * maxf(best_t - 0.05, 0.0), Config.LAYER_BUILDINGS)
		if best.node is CollisionObject3D:
			query.exclude = [(best.node as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			return null
	return best


## Eintritt eines Strahls in einen senkrechten Zylinder (Fuß base, Radius r, Höhe h) – INF = verfehlt.
static func _cylinder_hit(from: Vector3, dir: Vector3, base: Vector3, r: float, h: float) -> float:
	var ox := from.x - base.x
	var oz := from.z - base.z
	var a := dir.x * dir.x + dir.z * dir.z
	var best := INF
	if a > 1e-8:
		var b := 2.0 * (ox * dir.x + oz * dir.z)
		var c := ox * ox + oz * oz - r * r
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var t := (-b - sqrt(disc)) / (2.0 * a)
			if t > 0.0:
				var y := from.y + dir.y * t
				if y >= base.y and y <= base.y + h:
					best = t
	# Deckel oben (Blick von oben auf den Schrank)
	if absf(dir.y) > 1e-6:
		var t_top := (base.y + h - from.y) / dir.y
		if t_top > 0.0 and t_top < best:
			var p := from + dir * t_top
			if Vector2(p.x - base.x, p.z - base.z).length() <= r:
				best = t_top
	return best


# ==============================================================================
#  STROMAUSFALL – sammeln, schalten, flackern (umkehrbar)
# ==============================================================================

## Häuser neu bewerten: wer dunkel sein soll und es nicht ist (oder umgekehrt), kommt in die Warteschlange.
func _refresh(entries: Array, flicker := true) -> void:
	for entry in entries:
		if entry == null or not is_instance_valid(entry.body):
			continue
		var want_dark := not _powered(entry)
		if want_dark == _dark.has(entry):
			continue
		if want_dark:
			_dark[entry] = true
		else:
			_dark.erase(entry)
		_queue(entry, want_dark, flicker)


func _refresh_lamps(record: Record) -> void:
	var want_dark := record.state != STATE_ON
	if want_dark == _dark_lamps.has(record.cell):
		return
	if want_dark:
		_dark_lamps[record.cell] = true
	else:
		_dark_lamps.erase(record.cell)
	_queue(record.cell, want_dark, true)


func _queue(key, dark: bool, flicker: bool) -> void:
	_unqueue(key)
	_jobs.append([key, dark, flicker])
	set_process(true)


## Laufendes Flackern und wartende Schaltaufträge dieses Ziels verwerfen.
func _unqueue(key) -> void:
	_cancel(key)
	for i in range(_jobs.size() - 1, -1, -1):
		var other: Variant = _jobs[i][0]
		# Schlüssel sind Häuser (Entry) ODER Zellen (Vector2i) – GDScript wirft beim Vergleich verschiedener Typen
		if typeof(other) == typeof(key) and other == key:
			_jobs.remove_at(i)


## Laufendes Flackern dieses Ziels abbrechen (neue Nummer, Tweens weg)
func _cancel(key) -> void:
	_serial[key] = int(_serial.get(key, 0)) + 1
	var running: Variant = _tweens.get(key)
	if running is Array:
		for tween: Variant in running:
			if tween is Tween and (tween as Tween).is_valid():
				(tween as Tween).kill()
	_tweens.erase(key)


func _process(delta: float) -> void:
	var started := Time.get_ticks_usec()
	while not _jobs.is_empty() and Time.get_ticks_usec() - started < JOB_BUDGET_USEC:
		var job: Array = _jobs.pop_front()
		_run_job(job[0], bool(job[1]), bool(job[2]))
	_spark_clock -= delta
	if _spark_clock <= 0.0:
		_spark_clock = 0.5
		_sputter()


func _run_job(key, dark: bool, flicker: bool) -> void:
	var roots: Array = []
	var lamps := key is Vector2i
	if lamps:
		var record: Record = _grid_of.get(key)
		if record == null:
			return
		for lamp in record.lamps:
			if is_instance_valid(lamp):
				roots.append(lamp)
	else:
		var entry = key
		if not is_instance_valid(entry.body):
			return
		roots.append(entry.body)
		for other in entry.linked:
			if is_instance_valid(other):
				roots.append(other)
		if entry.interior != null and is_instance_valid(entry.interior):
			if dark:
				# Nur die gezeigte Etage – jede andere wird beim Zeigen abgedunkelt (building_interiors._power_floor)
				var storey = entry.floors.get(entry.shown_floor)
				if storey != null and is_instance_valid(storey.node):
					roots.append(storey.node)
			else:
				roots.append(entry.interior)
	var items: Array = []
	if dark:
		for root: Node in roots:
			_collect_off(root, items)
	else:
		for root: Node in roots:
			var part: Array = []
			var spoiled := _collect_on(root, part)
			# Laterne zerschossen, während sie dunkel war (props "lamp": dunkler Kopf): ihr Licht bleibt aus
			if lamps and spoiled:
				for item: Array in part:
					if int(item[0]) == K_LIGHT:
						(item[1] as Node).remove_meta(META)
				part = part.filter(func(item: Array) -> bool: return int(item[0]) != K_LIGHT)
			items.append_array(part)
	if items.is_empty():
		return
	if not flicker:
		_set_items(items, not dark)
		if not dark:
			_forget(items)
		return
	_flicker(key, items, dark)


## Zwei Kreise wie beim Einsturz (destruction._power_fail): die Fenster und der Rest, je mit eigenem Takt. Beim Ausschalten
## enden beide aus, beim Einschalten an (dann fallen die Merker weg).
func _flicker(key, items: Array, dark: bool) -> void:
	var serial := int(_serial.get(key, 0))
	var windows: Array = []
	var rest: Array = []
	for item: Array in items:
		if int(item[0]) == K_FACADE:
			windows.append(item)
		else:
			rest.append(item)
	var tweens: Array = []
	for circuit: Array in [rest, windows]:
		if circuit.is_empty():
			continue
		var tween := create_tween()
		tween.tween_interval(randf_range(0.0, 0.25))
		for k in randi_range(FLICKER_STEPS.x, FLICKER_STEPS.y):
			tween.tween_callback(_step.bind(key, serial, circuit, not dark))
			tween.tween_interval(randf_range(0.04, 0.14))
			tween.tween_callback(_step.bind(key, serial, circuit, dark))
			tween.tween_interval(randf_range(0.03, 0.2))
		tween.tween_callback(_step.bind(key, serial, circuit, not dark, true))
		tweens.append(tween)
	_tweens[key] = tweens


## lit = Zielzustand AN? final = letzter Schritt (beim Einschalten fallen danach die Merker weg).
func _step(key, serial: int, items: Array, lit: bool, final := false) -> void:
	if int(_serial.get(key, -1)) != serial:
		return
	_set_items(items, lit)
	if final and lit:
		_forget(items)


static func _set_items(items: Array, lit: bool) -> void:
	for item: Array in items:
		var node: Variant = item[1]
		if not is_instance_valid(node):
			continue
		var value: Variant = item[2] if lit else item[3]
		match int(item[0]):
			K_LIGHT:
				var light := node as Light3D
				light.light_cull_mask = int(value[0])
				light.light_volumetric_fog_energy = float(value[1])
			K_FACADE:
				(node as GeometryInstance3D).set_instance_shader_parameter("signature", value)
			K_OVERRIDE:
				_set_override(node as GeometryInstance3D, value)
			K_SURFACE:
				for pair: Array in value:
					(node as MeshInstance3D).set_surface_override_material(int(pair[0]), pair[1])
			K_HIDE:
				(node as Node3D).visible = bool(value)
			K_TINT:
				node.set("modulate", value)
			K_POWERED:
				(node as GeometryInstance3D).set_instance_shader_parameter("powered", value)


static func _forget(items: Array) -> void:
	for item: Array in items:
		var node: Variant = item[1]
		if is_instance_valid(node) and (node as Node).has_meta(META):
			(node as Node).remove_meta(META)


## AUS sammeln: alles Leuchtende unter node, das nicht schon UNSER Aus zeigt. Merkt den An-Wert als Meta [Art, an, aus].
## Ein Knoten, der schon einen Merker trägt, aber inzwischen anders leuchtet (neue Türfarbe), wird mit dem neuen An-Wert erfasst.
func _collect_off(node: Node, out: Array) -> void:
	if node.has_meta(RECORD_META):
		return   # der Stromkasten selbst zeigt seinen eigenen Zustand
	if node.has_meta("fire_size"):
		return   # ein BRAND (Fx.fire, etwa ein brennendes Möbelstück der Etage oder das Radarwrack am Dach) braucht keinen Strom (Review)
	var item := _off_item(node)
	if not item.is_empty():
		node.set_meta(META, [item[0], item[2], item[3]])
		out.append(item)
	for child in node.get_children():
		_collect_off(child, out)


## AN sammeln: alles mit Merker. Steht dort nicht mehr unser Aus-Wert, hat jemand anderes umgeschaltet – der Merker fällt, der
## Stand bleibt. Rückgabe: true, wenn so ein fremd geänderter Knoten dabei war.
func _collect_on(node: Node, out: Array) -> bool:
	var spoiled := false
	if node.has_meta(RECORD_META):
		return false
	if node.has_meta(META):
		var memo: Variant = node.get_meta(META)
		if memo is Array and (memo as Array).size() == 3 and _shows(node, int(memo[0]), memo[2]):
			out.append([memo[0], node, memo[1], memo[2]])
		else:
			node.remove_meta(META)
			spoiled = true
	for child in node.get_children():
		if _collect_on(child, out):
			spoiled = true
	return spoiled


## Zeigt der Knoten gerade genau diesen Wert dieser Art?
static func _shows(node: Node, kind: int, value: Variant) -> bool:
	match kind:
		K_LIGHT:
			return node is Light3D and (node as Light3D).light_cull_mask == int(value[0])
		K_FACADE:
			return node is GeometryInstance3D and (node as GeometryInstance3D).get_instance_shader_parameter("signature") == value
		K_OVERRIDE:
			return node is GeometryInstance3D and _override_of(node as GeometryInstance3D) == value
		K_SURFACE:
			if not (node is MeshInstance3D):
				return false
			for pair: Array in value:
				if (node as MeshInstance3D).get_surface_override_material(int(pair[0])) != pair[1]:
					return false
			return true
		K_HIDE:
			return node is Node3D and (node as Node3D).visible == bool(value)
		K_TINT:
			return node.get("modulate") == value
		K_POWERED:
			var current: Variant = (node as GeometryInstance3D).get_instance_shader_parameter("powered") \
				if node is GeometryInstance3D else null
			return current != null and is_equal_approx(float(current), float(value))
	return false


## Schaltstelle [Art, Knoten, an, aus] für einen Knoten, der gerade leuchtet – sonst [].
func _off_item(node: Node) -> Array:
	var memo: Variant = node.get_meta(META) if node.has_meta(META) else null
	if memo is Array and (memo as Array).size() == 3 and _shows(node, int(memo[0]), memo[2]):
		return []   # zeigt schon unser Aus
	if node is Light3D:
		var light := node as Light3D
		if light.light_cull_mask == 0:
			return []
		return [K_LIGHT, light, [light.light_cull_mask, light.light_volumetric_fog_energy], [0, 0.0]]
	if node is Label3D or node is Sprite3D:
		if not (node as Node3D).visible:
			return []
		var tint: Color = node.get("modulate")
		var dim := Color(tint.r * DIM_TINT, tint.g * DIM_TINT, tint.b * DIM_TINT * 1.15, tint.a)
		return [K_TINT, node, tint, dim]
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		return _glow_item(node as GeometryInstance3D)
	return []


func _glow_item(geo: GeometryInstance3D) -> Array:
	if geo.has_meta("wire_twin"):
		return []
	# Unsichtbar heißt NICHT „leuchtet nicht“ (Review 2026-10-13): Die Blinkfeuer auf den Dächern (LightAnimator.add_blink) schalten
	# visible im Takt – im Aus-Takt erfasst, blinkten sie im dunklen Haus mit ihrem Leuchtmaterial weiter. Dunkle Kopie, Fenster und
	# "powered" schaden einem versteckten Teil nicht; nur VERSTECKEN (K_HIDE) setzt Sichtbarkeit voraus, sonst zeigte die Rückkehr
	# etwas, das vorher gar nicht zu sehen war.
	var shown := geo.visible
	var override := _override_of(geo)
	var mesh: Mesh = null
	if geo is MeshInstance3D:
		mesh = (geo as MeshInstance3D).mesh
	elif geo is MultiMeshInstance3D and (geo as MultiMeshInstance3D).multimesh != null:
		mesh = (geo as MultiMeshInstance3D).multimesh.mesh
	# 1. Shader mit "powered" (Vertrag): Instanzparameter, sonst nichts an diesem Teil
	if _declares_powered(override) or (override == null and mesh != null and _mesh_declares_powered(geo, mesh)):
		# An-Wert = was jetzt dasteht, auch "nie gesetzt" (null): Das Zurückschreiben von null stellt die Vorgabe des Shaders her –
		# der Teil sieht danach genau so aus wie vorher, nicht nur gleich hell.
		var current: Variant = geo.get_instance_shader_parameter("powered")
		if current != null and float(current) <= 0.001:
			return []
		return [K_POWERED, geo, current, 0.0]
	# 2. Fassade: Fenster und Lichtband aus, Farbe und Schmutz bleiben (destruction._collect_glow). Erst am Shader erkennen, dann
	# den Instanzparameter lesen – das Lesen geht über den RenderingServer und soll nicht für jedes Teil eines Hauses laufen.
	var sig: Variant = geo.get_instance_shader_parameter("signature") if _is_facade(override) else null
	if sig is Vector4:
		var on: Vector4 = sig
		if on.x <= 0.0 and on.z <= 0.0:
			return []
		return [K_FACADE, geo, on, Vector4(0.0, on.y, 0.0, on.w)]
	# 3. Leuchtmaterial als Override: dunkle Kopie bzw. verstecken
	if override != null:
		match _glow_kind(override):
			"dark":
				return [K_OVERRIDE, geo, override, _dead_material(override)]
			"hide":
				return [K_HIDE, geo, true, false] if shown else []
		return []
	if mesh == null:
		return []
	# 4. Leuchtende Flächen des Meshes
	var on_pairs: Array = []
	var off_pairs: Array = []
	var hides := 0
	var glows := 0
	var first_dead: Material = null
	for i in mesh.get_surface_count():
		var own: Material = (geo as MeshInstance3D).get_surface_override_material(i) if geo is MeshInstance3D else null
		var mat: Material = own if own != null else mesh.surface_get_material(i)
		var kind := _glow_kind(mat)
		if kind == "":
			continue
		glows += 1
		if kind == "hide":
			hides += 1
			continue
		var dead := _dead_material(mat)
		if first_dead == null:
			first_dead = dead
		on_pairs.append([i, own])
		off_pairs.append([i, dead])
	if glows == 0:
		return []
	if hides == glows or (geo is MultiMeshInstance3D and hides > 0):
		return [K_HIDE, geo, true, false] if shown else []
	if geo is MultiMeshInstance3D:
		return [K_OVERRIDE, geo, null, first_dead]
	return [K_SURFACE, geo, on_pairs, off_pairs]


static func _is_facade(mat: Material) -> bool:
	return mat is ShaderMaterial and (mat as ShaderMaterial).shader != null 		and (mat as ShaderMaterial).shader.resource_path == FACADE_SHADER_PATH


## Override, wie es OHNE Strichzeichnung/Röntgen dastünde: building_interiors merkt sich das Original dort als Meta
## "cut_material" (aufgeschnittenes Haus) bzw. "material" (Röntgen-Ansicht) und stellt es später zurück.
static func _override_of(geo: GeometryInstance3D) -> Material:
	if geo.has_meta("cut_material"):
		return geo.get_meta("cut_material") as Material
	if geo.has_meta("material") and geo.get_meta("material") is Material:
		return geo.get_meta("material") as Material
	return geo.material_override


static func _set_override(geo: GeometryInstance3D, mat: Variant) -> void:
	if geo.has_meta("cut_material"):
		geo.set_meta("cut_material", mat)
		return
	if geo.has_meta("material") and geo.get_meta("material") is Material:
		geo.set_meta("material", mat)
		return
	geo.material_override = mat as Material


## Leuchtet das Material selbst? Dieselben Regeln wie destruction._glow_kind (dort statisch, aber die Datei zieht Verkehr und
## Fahrzeugbau nach – darum hier gespiegelt).
static func _glow_kind(mat: Material) -> String:
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
			return "hide"
		if m.emission_enabled and m.emission.get_luminance() * m.emission_energy_multiplier > 0.15 \
				and (m.emission_energy_multiplier >= 1.0 or m.albedo_color.get_luminance() < 0.05):
			return "dark"
		if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and m.albedo_color.get_luminance() > 0.3 \
				and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			return "dark"
		return ""
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		var file := (mat as ShaderMaterial).shader.resource_path.get_file().get_basename()
		if GLOW_HIDE.has(file):
			return "hide"
		if GLOW_DARK.has(file):
			return "dark"
	return ""


## Ausgeschaltete Fassung (je Material einmal): Neon wird dunkles, leicht gefärbtes Glas, Bildschirme schwarz.
func _dead_material(mat: Material) -> Material:
	var key := mat.get_instance_id()
	if _dead_mats.has(key):
		return _dead_mats[key]
	var dead: Material
	if mat is BaseMaterial3D:
		var copy: BaseMaterial3D = mat.duplicate()
		var glow: Color = copy.emission if copy.emission_enabled else copy.albedo_color
		copy.emission_enabled = false
		copy.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		copy.albedo_color = Color(glow.r, glow.g, glow.b, copy.albedo_color.a).darkened(0.84)
		copy.roughness = 0.3
		dead = copy
	else:
		if _dead_screen == null:
			_dead_screen = StandardMaterial3D.new()
			_dead_screen.albedo_color = Color(0.022, 0.022, 0.028)
			_dead_screen.roughness = 0.22
			_dead_screen.metallic = 0.2
		dead = _dead_screen
	_dead_mats[key] = dead
	return dead


## Deklariert der Shader dieses Materials "instance uniform float powered" (Vertrag)? Einmal je Shader nachgesehen – im Code und
## in seinen #include-Dateien (get_shader_uniform_list kennt Instanz-Uniforms nicht).
func _declares_powered(mat: Material) -> bool:
	if not (mat is ShaderMaterial) or (mat as ShaderMaterial).shader == null:
		return false
	var shader := (mat as ShaderMaterial).shader
	var key := shader.get_instance_id()
	if _powered_shaders.has(key):
		return _powered_shaders[key]
	var found := _code_declares_powered(shader.code)
	if not found:
		var include := RegEx.create_from_string("#include\\s+\"([^\"]+)\"")
		for m in include.search_all(shader.code):
			var path := m.get_string(1)
			if ResourceLoader.exists(path):
				var inc: Variant = load(path)
				if inc is ShaderInclude and _code_declares_powered((inc as ShaderInclude).code):
					found = true
					break
	_powered_shaders[key] = found
	return found


static func _code_declares_powered(code: String) -> bool:
	return RegEx.create_from_string("instance\\s+uniform\\s+float\\s+powered\\b").search(code) != null


func _mesh_declares_powered(geo: GeometryInstance3D, mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		var own: Material = (geo as MeshInstance3D).get_surface_override_material(i) if geo is MeshInstance3D else null
		if _declares_powered(own if own != null else mesh.surface_get_material(i)):
			return true
	return false


# ==============================================================================
#  FUNKEN an zerstörten Kästen (Kameranähe)
# ==============================================================================

func _sputter() -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera == null:
		return
	var eye := camera.global_position
	# Nur die Einträge, die nicht laufen (_down, eine Handvoll) – nicht zweimal je Sekunde alle ~1.000 Kästen der Stadt (Review)
	for record: Record in _down.keys():
		if record.state != STATE_DESTROYED or record.gone or not is_instance_valid(record.node) or not record.node.visible:
			continue
		var at := record.node.global_position
		if Vector2(at.x - eye.x, at.z - eye.z).length() > SPARK_RANGE + 40.0:
			continue
		record.spark_left -= 0.5
		if record.spark_left > 0.0:
			continue
		record.spark_left = randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
		var front := record.facing * ((BOX_SIZE.z if record.kind == "box" else GRID_SIZE.z) * 0.5 + 0.03)
		if record.kind == "box":
			Fx.sparks(self, at + Vector3.UP * BOX_SIZE.y * 0.45 + front, Color(1.0, 0.85, 0.5), 6, 2.5)
		else:
			var spot := at + Vector3.UP * randf_range(0.7, 1.3) + front + record.facing.cross(Vector3.UP) * -0.35
			Fx.sparks(self, spot, Color(0.75, 0.88, 1.0), 10, 3.5)
			if randf() < 0.35:
				Fx.lightning(self, spot, spot + Vector3(randf_range(-0.3, 0.3), randf_range(-0.4, 0.2), randf_range(-0.3, 0.3)),
					Color(0.55, 0.75, 1.0), 0.12, 1, 0.03)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18) – Strom über Netz (VERTRAG mp3b 2/3.6/4)
# ==============================================================================
## HOST: _set_state meldet jeden Zustandswechsel als POWER (Index in _records – Aufbau-Reihenfolge, auf beiden Rechnern gleich;
## _records schrumpft nie). net_bus setzt FORMAT (ReplicationHost._setup_events), sonst null.
## MITSPIELER: net_puppet sperrt jeden lokalen Wechsel in _set_state; nur net_set_state (Ereignis POWER, MANIFEST "pwr") schaltet.
## QUIET (weit weg / MANIFEST): derselbe Endzustand, aber ohne Flackern (die eben eingereihten Aufträge mit flicker = false).
var net_bus = null
var net_puppet := false
var _net_apply := false          # net_set_state läuft: der net_puppet-Riegel in _set_state lässt durch


## MITSPIELER: Zustand des Eintrags index setzen (POWER). Lichter, Dioden, Laternen, power_changed/record_changed wie beim Host.
func net_set_state(index, state, quiet := false) -> void:
	var i := int(index)
	if i < 0 or i >= _records.size():
		return
	var record: Record = _records[i]
	var touched: Array = entries_of(record)
	_net_apply = true
	_set_state(record, clampi(int(state), STATE_ON, STATE_DESTROYED), null)
	_net_apply = false
	if bool(quiet):
		_net_unflicker(record, touched)


## Die Schaltaufträge dieses Eintrags (seine Häuser, beim Verteiler auch die Laternen-Zelle) ohne Flackern ausführen.
func _net_unflicker(record: Record, touched: Array) -> void:
	for job: Array in _jobs:
		var key: Variant = job[0]
		if key is Vector2i:
			if record.kind == "grid" and (key as Vector2i) == record.cell:
				job[2] = false
		elif touched.has(key):
			job[2] = false


## HOST (MANIFEST bei GO): flach [index, state] aller Einträge, die nicht AN sind.
func net_manifest() -> Dictionary:
	var rows: Array = []
	for i in _records.size():
		var record: Record = _records[i]
		if record.gone or record.state == STATE_ON:
			continue
		rows.append_array([i, record.state])
	return {"pwr": rows}


## MITSPIELER (MANIFEST): "pwr" QUIET anwenden – Bequemlichkeit für FORMAT (gleich net_set_state je Paar).
func net_apply_manifest(d) -> void:
	if not (d is Dictionary) or not (d as Dictionary).has("pwr"):
		return
	var rows: Array = (d as Dictionary)["pwr"]
	var i := 0
	while i + 1 < rows.size():
		net_set_state(int(rows[i]), int(rows[i + 1]), true)
		i += 2


## Prüfpunkt des Eintrags für QUIET/Rand (position_of meldet ZERO für zerstörte Kästen).
static func _net_at(record: Record) -> Vector3:
	if is_instance_valid(record.node):
		return record.node.global_position
	if record.entry != null and is_instance_valid(record.entry.body):
		return record.entry.body.global_position
	return Vector3.ZERO
