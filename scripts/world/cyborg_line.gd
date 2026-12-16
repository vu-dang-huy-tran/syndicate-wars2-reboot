extends Node3D
## cyborg_line.gd – FERTIGUNGSSTRASSE DES CYBER LABS (Nutzer 2026-10-21: „cyber lab, muss vielmehr wie ein fabrik und labor sein.
## da müssen fließband und maschiene müssen arbeiten, wie bei einem auto werk nur für cyborgs“)
##
## WAS MAN SIEHT: An einer Wand einer Laborhalle steht eine Montagelinie wie in einem Autowerk. Auf WERKSTÜCKTRÄGERN (Skids) liegen
## Cyborg-Körper auf dem Rücken, das Band reicht sie im TAKT weiter – alle Träger fahren zugleich eine Teilung (TRANSFER: anfahren,
## fahren, bremsen), dann stehen sie, und an jeder Station wird gearbeitet (WORK):
##   load    Hubstation: ein leerer Träger kommt aus der Bodenluke herauf, ein Industrieroboter holt das Rumpfgerüst vom Zubringer,
##           legt es in die Wiege und heftet es fest (Funken)
##   arms    der Roboter setzt den rechten, dann den linken Arm an die Schulterpfannen und schweißt nach
##   legs    dasselbe mit den Beinen an den Hüftsteckern
##   press   Ständerpresse (C-Gestell): der Stempel fährt zweimal herab und drückt die Panzerplatten auf
##   head    der Roboter setzt den Kopf auf den Halsstecker, drei Schweißnähte
##   finish  Prüfstation: die Wiege kippt den fertigen Cyborg zum STEHEN auf, der Drehteller dreht ihn zur Halle, der Scanbogen
##           fährt ein Lichtband über ihn, Augen und Gelenke gehen an – dann fährt die Hubplatte mit ihm in den Boden
## Je nach Platz 6, 5 (ohne Presse) oder 4 Stationen (ohne Ladestation – der Träger kommt dann schon mit Rumpf herauf).
## Hinter jedem Roboter ein TEILEREGAL mit den Teilen seiner Station, daneben ein ZUBRINGER, der das nächste Teil aus der Wand
## heranschiebt; die Teile sind die Einbauteile der Präparattanks (specimen_tanks.gd _chest/_arms/_legs/_head) in echter Größe.
## Das LABOR bleibt: OP-Feld, Präparattanks samt Hängebahn, Behandlungsplätze stellt interior_kit wie bisher – die Straße nimmt
## sich nur zuerst eine Wand.
##
## WER WAS BESITZT:
##   interior_kit._lab_line (Bau der Etage)  sucht die Wand (_lab_line_spot), sperrt Streifen und Gehweg davor, legt je Station
##                                          zwei MÖBELSTÜCKE an (Wandseite: Roboter/Presse/Prüfpult samt Regal; Bandseite: Band-
##                                          stück, Hubstation, Scanbogen) und ruft setup(). Die Stücke meldet building_interiors
##                                          wie jedes Möbel bei props.gd an: schwer (Kollision, Loch im Etagennetz), zerschießbar.
##   dieser Knoten (Kind des Etagenknotens) baut Inhalt und Laufzeitteile und fährt die Straße. Gebaut wird beim Bau der Etage;
##                                          laufen tut er NUR, solange die Etage gezeigt wird (NOTIFICATION_VISIBILITY_CHANGED).
## STROM (power_grid.gd): Ohne Strom steht alles, wo es ist – Band, Roboter, Presse, Prüfstation; Funken und Blitz aus. Die Shader
## tragen „powered“, das Netz dimmt sie selbst. Abgefragt wird beim Start und auf power_changed (wie lab_conveyor).
## KAPUTT: Wird ein Stück der Straße zerschossen oder umgestoßen (props: destroyed/toppled), steht die Straße für immer.
## STUMM (Nutzer 2026-10-13 bei der Hängebahn: „brauche keine Servo-Geräusche“): keine Töne.
## KOSTEN, gezeigt: ein _process; im Stand der Roboter nichts (gleiche Stellung = kein Schreiben), Transfer = je Träger eine Lage
## und je Gurtstück ein Instanz-Parameter, Arbeit = je Roboter höchstens vier Gelenkwinkel. Kein Physik, kein Licht außer EINEM
## Schweißblitz (OmniLight3D ohne Schatten, wandert zum gerade schweißenden Roboter). Funken: GPUParticles3D je Roboter, nur an,
## solange geschweißt wird. Meshes/Materialien statisch gecacht (je Lauf einmal, je Tönung).
## KEIN Würfel: Startphase aus der Lage (Ortshash), alles andere fest. KEIN Vorladen von interior_kit/interior_detail/
## building_interiors/walker (Ringe) – props und Stromnetz holt _ready zur Laufzeit.

const Config = preload("res://scripts/config.gd")
const SpecimenTanks = preload("res://scripts/world/specimen_tanks.gd")
const Figure = preload("res://scripts/characters/humanoid_builder.gd")   # nur Maße der Agentenfigur
const BELT_SHADER := preload("res://shaders/conveyor_belt.gdshader")
const BODY_SHADER := preload("res://shaders/cyborg_body.gdshader")
const SPARK_SHADER := preload("res://shaders/weld_spark.gdshader")

## ------------------------------------------------------------------------------------------------------------------------------
##  MASSE (Linienraum: +X Laufrichtung, +Z zur Wand, y vom Etagenboden; Ursprung = Mitte der Bandachse)
## ------------------------------------------------------------------------------------------------------------------------------
const PITCH := 2.5               # Teilung: Abstand zweier Stationen (Körper 1,8 m + Luft)
const END_PAD := 0.4             # so weit läuft das Band über die erste und letzte Station hinaus
const BELT_Y := 0.42             # Oberkante des Gurts
const RAIL_Z := 0.5              # Mitte der Seitenwangen
const WALL_DEPTH := 2.3          # Bandachse -> Wandfläche (Roboter, Zubringer, Regal dazwischen)
const HALL_DEPTH := 0.8          # Bandachse -> Hallenseite (Wange, Warnband am Boden)
const DEPTH := WALL_DEPTH + HALL_DEPTH
const ROBOT_Z := 1.15            # Roboterfuß
const PIECE_GAP := 0.12          # Luft zwischen zwei Möbelstücken (is_free hält 10 cm Abstand – hier wird nicht gesucht, aber
                                 # die Kollisionsquader sollen sich nicht überlappen)
const WALL_NEAR := 0.62          # das Wandstück beginnt so weit von der Bandachse
const BELT_WALL := 0.5           # das Bandstück reicht so weit zur Wand
const STATIONS_MAX := 6
const STATIONS_MIN := 4
const TOP_ROBOT := 2.3
const TOP_PRESS := 2.86
const TOP_RACK := 1.95
const TOP_BELT := 0.5
const TOP_LIFT := 0.8
const TOP_ARCH := 2.64

## ROBOTER (Knickarm: Drehscheibe, Schwinge, Arm, Hand mit Greifer und Brenner). Gelenkwinkel phi werden von der Senkrechten aus
## zur Reichweite hin gezählt (Weltbild „aus der Lotrechten nach vorn“), Knoten drehen um ihr lokales Z mit -phi.
const PEDESTAL_H := 0.5
const TURRET_H := 0.34
const SHOULDER_H := PEDESTAL_H + TURRET_H
const ARM_UPPER := 0.85
const ARM_FORE := 0.78
const ARM_TOOL := 0.3
## ZUBRINGER (im Roboterraum): kurzes Querband aus der Wand neben dem Roboter, das Teil liegt bei STUB_Z auf STUB_TOP
const STUB_DX := 0.85
const STUB_Z0 := -0.3
const STUB_Z1 := WALL_DEPTH - ROBOT_Z - 0.02
const STUB_Z := 0.05
const STUB_TOP := 0.8
const STUB_RUN := 0.85           # so weit schiebt der Zubringer ein neues Teil heran
const STUB_SLIDE := 1.4
## REGAL hinter dem Roboter (Roboterraum)
const RACK_DX := -0.42
const RACK_Z := 0.92
const RACK_W := 0.95
const RACK_H := 1.85
const FINISH_RACKS := Vector2(0.35, 0.95)   # Lage der zwei Regale an der Prüfstation (Stationsraum x)

## KÖRPER liegend auf dem Träger: Figurraum (y Höhe, -Z vorn, Füße bei y = 0) -> Trägerraum. Rücken nach unten, Gesicht nach oben,
## Kopf in Laufrichtung. Die Spalten: Figur-X -> -Z, Figur-Y -> +X, Figur-Z -> -Y.
const LYING := Basis(Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, -1.0, 0.0))
const BODY_FEET_X := -0.925      # Figur-Ursprung (zwischen den Sohlen) liegend: so weit vor der Trägermitte ...
const BODY_BACK_Y := 0.72        # ... und so hoch (Rückenebene Figur z = 0; die Wiege trägt bei 0,58)
const STAND_DROP := 0.17         # beim Aufrichten sinkt der Drehpunkt, bis die Sohlen (Figur y 0,05) auf der Fußplatte stehen
## Teile im Figurraum
const ARM_AT := Vector3(SpecimenTanks.SHOULDER_X, Figure.SHOULDER_Y, 0.0)
const LEG_AT := Vector3(0.17, 0.97, 0.02)
const HEAD_AT := Vector3(0.0, Figure.HEAD_Y, 0.0)
const MIRROR := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))
## Baustufen (Bits) – die Reihenfolge an der Straße ist immer diese, darum genügt ein Mesh je erreichter Stufe
const CHEST := 1
const ARM_R := 2
const ARM_L := 4
const LEG_R := 8
const LEG_L := 16
const PLATES := 32
const HEAD := 64
const PARTS_OF := {"load": ["chest"], "arms": ["arm_r", "arm_l"], "legs": ["leg_r", "leg_l"], "head": ["head"]}
const STATION_BITS := {"load": CHEST, "arms": ARM_R | ARM_L, "legs": LEG_R | LEG_L, "press": PLATES, "head": HEAD, "finish": 0}
const RACK_OF := {"load": "chest", "arms": "arms", "legs": "legs", "head": "heads"}

## ------------------------------------------------------------------------------------------------------------------------------
##  TAKT (Sekunden). Ein Körper braucht N Takte durch die Straße – bei 6 Stationen gut 70 s.
## ------------------------------------------------------------------------------------------------------------------------------
const T_MOVE := 2.6
const T_WORK := 9.0
const CYCLE := T_MOVE + T_WORK
## Hubstation am Anfang: Platte leer hinab, Träger mit Platte herauf
const PLATE_DOWN := Vector2(0.0, 0.6)
const RISE := Vector2(0.7, 2.0)
const RISE_DEPTH := 1.0
## Prüfstation am Ende
const STAND := Vector2(0.2, 1.6)
const TURN := Vector2(1.6, 2.4)
const SCAN := Vector2(2.4, 4.4)
const WAKE := Vector2(3.8, 4.6)
const SINK := Vector2(5.2, 6.8)
const PLATE_BACK := Vector2(7.2, 8.6)
const SINK_DEPTH := 2.9
const SCAN_TOP := 2.42
const SCAN_LOW := 0.62
## Presse: [abwärts ab, Treffer, aufwärts ab, oben] – der erste Treffer setzt die Platten
const PRESS_STROKES := [Vector4(0.8, 1.45, 1.75, 2.8), Vector4(4.2, 4.85, 5.1, 6.2)]
const PRESS_HEAD_Y := 1.74
const PRESS_STROKE := 0.79
## Funken und Blitz
const SPARK_AMOUNT := 28
const SPARK_LIFE := 0.5
const FLASH_ENERGY := 1.7
const FLASH_RANGE := 3.2
const FLASH_COLOR := Color(1.0, 0.66, 0.34)
const CHECK_EVERY := 0.5
const SALT := 7907.0
const POWER_PATH := "res://scripts/world/power_grid.gd"
const WALKER_PATH := "res://scripts/characters/walker.gd"
const POWER_POLL := 2.0

## Vertexfarben (Gehäuse-Shader der Präparattanks, specimen_tank_housing: rgb Grundfarbe, a Leuchtanteil, r − b ≥ 0,5 = Lack)
const C_DARK := Color(0.1, 0.105, 0.12, 0.0)
const C_MID := Color(0.26, 0.27, 0.3, 0.0)
const C_STEEL := Color(0.42, 0.43, 0.46, 0.0)
const C_ORANGE := Color(0.86, 0.36, 0.04, 0.0)    # Industrieroboter: sofort „Autowerk“
const C_YELLOW := SpecimenTanks.H_HAZARD
const C_BLACK := Color(0.04, 0.04, 0.045, 0.0)
const C_RUBBER := Color(0.05, 0.05, 0.055, 0.0)
const C_PIPE := SpecimenTanks.H_PIPE
const C_STRIP := Color(0.2, 0.22, 0.24, 0.45)     # ruhige Leuchtleiste: Tönung · 1,0
const C_LED := Color(0.2, 0.22, 0.24, 1.0)        # Diode/Schlitz: Tönung · 2,2 (klein)

static var _cache := {}       # Meshes (Schlüssel -> Mesh)
static var _mats := {}        # Materialien (Schlüssel mit Tönung -> Material)
static var _raws := {}        # Rohteile (Mesh, rechts und gespiegelt) für Körper, Klaue, Zubringer und Regale


## Ein Roboter zur Laufzeit: Gelenkknoten, Programm (Schlüsselstellungen mit Ereignissen), Zustand
class Robot:
	var slot := 0
	var turret: Node3D
	var shoulder: Node3D
	var elbow: Node3D
	var wrist: Node3D
	var tip: Node3D
	var carry: MeshInstance3D
	var stub: MeshInstance3D
	var sparks: GPUParticles3D
	var times := PackedFloat32Array()
	var poses: Array[Vector4] = []
	var grips := PackedInt32Array()     # Teil, das an diesem Punkt gegriffen wird (-1: keins)
	var drops := PackedInt32Array()     # Baustufen-Bits, die hier am Körper ankommen (0: keine)
	var sparkle := PackedInt32Array()   # -1 unverändert, 0 Brenner aus, 1 an
	var part_mesh: Array[Mesh] = []
	var part_carry: Array[Transform3D] = []
	var part_stub: Array[Transform3D] = []
	var idx := 0
	var shown := Vector4(INF, 0.0, 0.0, 0.0)
	var welding := false
	var stub_part := 0
	var stub_since := -1.0


## Ein Werkstückträger mit seinem Körper
class Carrier:
	var node: Node3D
	var pivot: Node3D
	var body: MeshInstance3D
	var bits := 0
	var alive := 0.0


var _n := 0
var _kinds: Array = []
var _tint := Color(0.2, 1.0, 0.8)
var _slot_x := PackedFloat32Array()
var _carriers: Array = []
var _at := PackedInt32Array()        # Station -> Index in _carriers
var _robots: Array = []
var _belts: Array[GeometryInstance3D] = []
var _belt_x := PackedFloat32Array()
var _plate_in: Node3D
var _plate_out: Node3D
var _ram: Node3D
var _press_slot := -1
var _press_sparks: GPUParticles3D
var _scan: Node3D
var _flash: OmniLight3D
var _pieces: Array[Node3D] = []
var _props := {}
var _props_bound := false
var _seed := 0.0
var _u := 0.0
var _moved := false
var _belt_base := 0.0
var _press_hit := false
var _press_spark_until := -1.0
var _unpowered := false
var _broken := false
var _grid: Script = null
var _poll := 0.0
var _check := 0.0
var _floor: Node3D


# ==============================================================================================================================
#  PLANUNG (statisch – interior_kit fragt hiernach, bevor es Stücke anlegt)
# ==============================================================================================================================

## Länge des Streifens für so viele Stationen
static func length_for(stations: int) -> float:
	return float(stations) * PITCH + 2.0 * END_PAD


## Stationsfolge
static func kinds_for(stations: int) -> Array:
	if stations >= 6:
		return ["load", "arms", "legs", "press", "head", "finish"]
	if stations == 5:
		return ["load", "arms", "legs", "head", "finish"]
	return ["arms", "legs", "head", "finish"]


## Mitte der Station i (Linienraum x)
static func slot_x(i: int, stations: int) -> float:
	return -length_for(stations) / 2.0 + END_PAD + PITCH * (float(i) + 0.5)


## Stellflächen der Möbelstücke (Linienraum): je Station [Wandseite, Bandseite] – {"slot", "wall", "x", "z", "w" (entlang),
## "d" (quer)}. Erstes und letztes Bandstück reichen END_PAD über die Station hinaus (Endrolle).
static func piece_specs(stations: int) -> Array:
	var out: Array = []
	var width := PITCH - PIECE_GAP
	for i in stations:
		var x := slot_x(i, stations)
		out.append({"slot": i, "wall": true, "x": x, "z": (WALL_NEAR + WALL_DEPTH) / 2.0, "w": width,
			"d": WALL_DEPTH - WALL_NEAR})
		var bx := x
		var bw := width
		if i == 0:
			bx -= END_PAD / 2.0
			bw += END_PAD
		if i == stations - 1:
			bx += END_PAD / 2.0
			bw += END_PAD
		out.append({"slot": i, "wall": false, "x": bx, "z": (BELT_WALL - HALL_DEPTH) / 2.0, "w": bw,
			"d": BELT_WALL + HALL_DEPTH})
	return out


# ==============================================================================================================================
#  AUFBAU (einmal je Etagenbau, aus interior_kit)
# ==============================================================================================================================

## Baut die Straße: root = Etagenknoten, axis = Mitte der Bandachse (Etagenraum x/z), n = Richtung zur Wand, nodes = die Möbelstück-
## Knoten in der Reihenfolge von piece_specs (interior_kit hat sie genau auf ihre Stellfläche gesetzt, Drehung wie die Linie).
## Liefert {"meshes": Zahl der Zeichenknoten, "tops": PackedFloat32Array (Oberkante je Stück, für props und Wandblende)}.
func setup(root: Node3D, axis: Vector2, n: Vector2, stations: int, nodes: Array, tint: Color) -> Dictionary:
	name = "CyborgLine"
	position = Vector3(axis.x, 0.0, axis.y)
	rotation = Vector3(0.0, atan2(n.x, n.y), 0.0)
	root.add_child(self)
	_n = clampi(stations, STATIONS_MIN, STATIONS_MAX)
	_kinds = kinds_for(_n)
	_tint = tint
	_seed = fposmod(sin(axis.x * 12.9898 + axis.y * 78.233 + SALT) * 43758.5453, 1.0)
	_slot_x.resize(_n)
	for i in _n:
		_slot_x[i] = slot_x(i, _n)
	var started := Time.get_ticks_usec()
	var metal := SpecimenTanks.metal_material(tint)
	var body_mat := _body_material(tint)
	# Alle Baustufen dieser Straße JETZT bauen (statischer Cache, einmal je Lauf): gemessen kostete eine Stufe beim ersten Absetzen
	# eines Teils bis 14 ms – mitten im Bild, während die Etage gezeigt wird. Beim Etagenbau fällt das nicht auf.
	var chain := 0 if _kinds.has("load") else CHEST
	for kind: Variant in _kinds:
		for key: Variant in PARTS_OF.get(String(kind), []):
			chain |= int(_part_info(String(key))["bits"])
			_body_mesh(chain)
		if String(kind) == "press":
			chain |= PLATES
			_body_mesh(chain)
	var t_bodies := Time.get_ticks_usec() - started
	var specs := piece_specs(_n)
	var tops := PackedFloat32Array()
	tops.resize(specs.size())
	var meshes := 0
	for k in specs.size():
		var spec: Dictionary = specs[k]
		var piece: Node3D = nodes[k] if k < nodes.size() else null
		if piece == null:
			continue
		_pieces.append(piece)
		var i := int(spec["slot"])
		var kind: String = _kinds[i]
		var x_s := _slot_x[i]
		# Rahmen im Stück: Ursprung = Stationsmitte auf der Bandachse (Stationsraum, Achsen wie die Linie)
		var frame := Node3D.new()
		frame.name = "Station"
		frame.position = Vector3(x_s - float(spec["x"]), 0.0, -float(spec["z"]))
		piece.add_child(frame)
		if bool(spec["wall"]):
			if PARTS_OF.has(kind):
				meshes += _build_robot(frame, kind, i, metal, body_mat)
				tops[k] = TOP_ROBOT
			elif kind == "press":
				meshes += _build_press(frame, i, metal)
				tops[k] = TOP_PRESS
			else:
				meshes += _add(frame, _finish_wall_mesh(), metal, Vector3.ZERO, true)
				meshes += _add(frame, _rack_parts_mesh("finish"), body_mat, Vector3.ZERO, false)
				tops[k] = TOP_RACK
		else:
			var x_lo := -PITCH / 2.0 - (END_PAD if i == 0 else 0.0)
			var x_hi := PITCH / 2.0 + (END_PAD if i == _n - 1 else 0.0)
			var style := "belt"
			if i == 0:
				style = "lift"
			elif i == _n - 1:
				style = "arch"
			meshes += _add(frame, _belt_frame_mesh(style, x_lo, x_hi, i == 0, i == _n - 1), metal, Vector3.ZERO, true)
			tops[k] = TOP_BELT
			if style == "belt":
				var surface := _mesh_instance(_belt_surface_mesh(x_lo, x_hi), _belt_material(tint), Vector3.ZERO, false)
				surface.name = "Belt"
				frame.add_child(surface)
				_belts.append(surface)
				_belt_x.append(x_s)
				meshes += 1
			elif style == "lift":
				tops[k] = TOP_LIFT
			else:
				tops[k] = TOP_ARCH
	# Hubplatten, Träger, Scanbogen, Funken der Presse, Blitz – Kinder dieses Knotens (Linienraum)
	_plate_in = _mesh_instance(_lift_plate_mesh(), metal, Vector3(_slot_x[0], 0.0, 0.0), false)
	_plate_in.name = "LiftIn"
	add_child(_plate_in)
	_plate_out = _mesh_instance(_lift_plate_mesh(), metal, Vector3(_slot_x[_n - 1], 0.0, 0.0), false)
	_plate_out.name = "LiftOut"
	add_child(_plate_out)
	meshes += 2
	meshes += _build_carriers(metal, body_mat)
	_scan = Node3D.new()
	_scan.name = "Scan"
	_scan.position = Vector3(_slot_x[_n - 1] + BODY_FEET_X, SCAN_TOP, 0.0)
	_scan.visible = false
	add_child(_scan)
	meshes += _add(_scan, _scan_frame_mesh(), metal, Vector3.ZERO, false)
	meshes += _add(_scan, _scan_sheet_mesh(), _scan_material(tint), Vector3.ZERO, false)
	if _press_slot >= 0:
		_press_sparks = _make_sparks()
		_press_sparks.position = Vector3(_slot_x[_press_slot], PRESS_HEAD_Y - PRESS_STROKE - 0.04, -0.2)
		add_child(_press_sparks)
		meshes += 1
	_flash = OmniLight3D.new()
	_flash.name = "WeldFlash"
	_flash.light_color = FLASH_COLOR
	_flash.light_energy = 0.0
	_flash.omni_range = FLASH_RANGE
	_flash.shadow_enabled = false
	_flash.visible = false
	add_child(_flash)
	_u = _seed * T_MOVE * 0.8
	set_meta("stations", _n)
	set_meta("build_us", Time.get_ticks_usec() - started)
	set_meta("bodies_us", t_bodies)
	return {"meshes": meshes, "tops": tops}


func _ready() -> void:
	_floor = get_parent() as Node3D
	_bind_power()
	set_process(is_visible_in_tree() and Config.INTERIOR_MOTION and not _broken)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and _n > 0:
		var on := is_visible_in_tree() and Config.INTERIOR_MOTION and not _broken
		set_process(on)
		if not on:
			_still()


## Roboterstation: Fuß, Zubringer und Regal (ein Mesh), Regalteile (ein Mesh), die vier Glieder, Teil in der Klaue, Teil auf dem
## Zubringer, Funken. Programm aus den Teilen der Station (_program).
func _build_robot(frame: Node3D, kind: String, slot: int, metal: Material, body_mat: Material) -> int:
	var base := Node3D.new()
	base.name = "Robot"
	base.position = Vector3(0.0, 0.0, ROBOT_Z)
	frame.add_child(base)
	var count := _add(base, _robot_base_mesh(), metal, Vector3.ZERO, true)
	count += _add(base, _rack_parts_mesh(String(RACK_OF.get(kind, "arms"))), body_mat, Vector3.ZERO, false)
	var r := Robot.new()
	r.slot = slot
	r.turret = Node3D.new()
	r.turret.name = "Turret"
	r.turret.position = Vector3(0.0, PEDESTAL_H, 0.0)
	base.add_child(r.turret)
	count += _add(r.turret, _turret_mesh(), metal, Vector3.ZERO, true)
	r.shoulder = Node3D.new()
	r.shoulder.name = "Shoulder"
	r.shoulder.position = Vector3(0.0, TURRET_H, 0.0)
	r.turret.add_child(r.shoulder)
	count += _add(r.shoulder, _upper_arm_mesh(), metal, Vector3.ZERO, true)
	r.elbow = Node3D.new()
	r.elbow.name = "Elbow"
	r.elbow.position = Vector3(0.0, ARM_UPPER, 0.0)
	r.shoulder.add_child(r.elbow)
	count += _add(r.elbow, _fore_arm_mesh(), metal, Vector3.ZERO, true)
	r.wrist = Node3D.new()
	r.wrist.name = "Wrist"
	r.wrist.position = Vector3(0.0, ARM_FORE, 0.0)
	r.elbow.add_child(r.wrist)
	count += _add(r.wrist, _tool_mesh(), metal, Vector3.ZERO, false)
	r.tip = Node3D.new()
	r.tip.name = "Tip"
	r.tip.position = Vector3(0.0, ARM_TOOL, 0.0)
	r.wrist.add_child(r.tip)
	_program(r, kind, _slot_x[slot])
	r.carry = _mesh_instance(r.part_mesh[0], body_mat, Vector3.ZERO, false)
	r.carry.name = "Carry"
	r.carry.visible = false
	r.tip.add_child(r.carry)
	r.stub = _mesh_instance(r.part_mesh[0], body_mat, Vector3.ZERO, false)
	r.stub.name = "Feed"
	r.stub.transform = r.part_stub[0]
	base.add_child(r.stub)
	r.sparks = _make_sparks()
	add_child(r.sparks)
	count += 3
	_apply(r, r.poses[0])
	_robots.append(r)
	return count


## Pressenstation: Ständer mit Ausleger, Hydraulik, Plattenregal (ein Mesh) und der Stempel als eigener Knoten
func _build_press(frame: Node3D, slot: int, metal: Material) -> int:
	_press_slot = slot
	var count := _add(frame, _press_mesh(), metal, Vector3.ZERO, true)
	_ram = Node3D.new()
	_ram.name = "Ram"
	frame.add_child(_ram)
	count += _add(_ram, _ram_mesh(), metal, Vector3.ZERO, true)
	return count


## Träger: einer je Station. Zu Beginn liegen auf den Stationen 0..N-2 Körper, wie sie diese Station verlassen (die Straße ist schon
## in Betrieb, wenn man die Etage betritt), der Träger der Prüfstation ist schon im Boden.
func _build_carriers(metal: Material, body_mat: Material) -> int:
	var count := 0
	var bits := 0 if _kinds.has("load") else CHEST
	_at.resize(_n)
	for i in _n:
		var c := Carrier.new()
		c.node = Node3D.new()
		c.node.name = "Carrier"
		c.node.position = Vector3(_slot_x[i], 0.0, 0.0)
		add_child(c.node)
		count += _add(c.node, _skid_mesh(), metal, Vector3.ZERO, true)
		c.pivot = Node3D.new()
		c.pivot.name = "Cradle"
		c.pivot.transform = Transform3D(LYING, Vector3(BODY_FEET_X, BODY_BACK_Y, 0.0))
		c.node.add_child(c.pivot)
		c.body = _mesh_instance(null, body_mat, Vector3.ZERO, true)
		c.body.name = "Cyborg"
		c.pivot.add_child(c.body)
		count += 1
		bits |= int(STATION_BITS.get(String(_kinds[i]), 0))
		_set_bits(c, bits)
		if i == _n - 1:
			c.node.visible = false
			c.node.position.y = -SINK_DEPTH
		_carriers.append(c)
		_at[i] = i
	return count


# ==============================================================================================================================
#  LAUFZEIT
# ==============================================================================================================================

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_check -= dt
	if _check <= 0.0:
		_check = CHECK_EVERY
		_check_pieces()
		if _broken:
			_still()
			set_process(false)
			return
	if _poll > 0.0:
		_poll -= dt
		if _poll <= 0.0:
			_poll = POWER_POLL
			_on_power_changed()
	if _unpowered:
		return
	_u += dt
	if not _moved:
		if _u < T_MOVE:
			_transfer(_ease(_u / T_MOVE))
			return
		_transfer(1.0)
		_end_transfer()
	if _u >= CYCLE:
		_u -= CYCLE
		_moved = false
		for r: Robot in _robots:
			_weld(r, false)
		_transfer(_ease(_u / T_MOVE))
		return
	_work(_u - T_MOVE)


## Weich anfahren und bremsen (Takt einer Transferstraße)
static func _ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _window(w: float, span: Vector2) -> float:
	return _ease((w - span.x) / maxf(span.y - span.x, 0.001))


## TRANSFER: alle Träger der Stationen 0..N-2 eine Teilung weiter, der Gurt läuft mit
func _transfer(e: float) -> void:
	for i in _n - 1:
		var c: Carrier = _carriers[_at[i]]
		c.node.position.x = _slot_x[i] + PITCH * e
	var s := _belt_base + PITCH * e
	for k in _belts.size():
		_belts[k].set_instance_shader_parameter(&"belt_s", s - _belt_x[k])


## Ende des Transfers: Träger rücken eine Station weiter, der versunkene der Prüfstation kommt leer an den Anfang (unter dem Boden),
## Programme beginnen von vorn
func _end_transfer() -> void:
	_moved = true
	_belt_base = fposmod(_belt_base + PITCH, 10.0)
	var last := _at[_n - 1]
	for i in range(_n - 1, 0, -1):
		_at[i] = _at[i - 1]
	_at[0] = last
	for i in range(1, _n):
		var c: Carrier = _carriers[_at[i]]
		c.node.position = Vector3(_slot_x[i], 0.0, 0.0)
	_recycle(_carriers[_at[0]])
	for r: Robot in _robots:
		r.idx = 0
		_weld(r, false)
		r.carry.visible = false
		r.stub_part = 0
		r.stub_since = -1.0
		r.stub.mesh = r.part_mesh[0]
		r.stub.transform = r.part_stub[0]
		r.stub.visible = true
	_press_hit = false
	_press_spark_until = -1.0
	if _press_sparks != null:
		_press_sparks.emitting = false


## Leerer Träger für den Anfang: unter dem Boden, Wiege liegend, Körper je nach Straße leer oder mit Rumpf
func _recycle(c: Carrier) -> void:
	c.node.visible = false
	c.node.position = Vector3(_slot_x[0], -RISE_DEPTH, 0.0)
	c.pivot.transform = Transform3D(LYING, Vector3(BODY_FEET_X, BODY_BACK_Y, 0.0))
	c.alive = 0.0
	c.body.set_instance_shader_parameter(&"alive", 0.0)
	_set_bits(c, 0 if _kinds.has("load") else CHEST)


func _set_bits(c: Carrier, bits: int) -> void:
	c.bits = bits
	c.body.mesh = _body_mesh(bits) if bits != 0 else null
	c.body.visible = bits != 0


## ARBEIT: Roboter, Hubstation, Presse, Prüfstation, Blitz
func _work(w: float) -> void:
	for r: Robot in _robots:
		_robot(r, w)
	_lift_in(w)
	if _press_slot >= 0:
		_press(w)
	_finish(w)
	_flash_step(w)


func _robot(r: Robot, w: float) -> void:
	while r.idx < r.times.size() and r.times[r.idx] <= w:
		_fire(r, r.idx)
		r.idx += 1
	var pose: Vector4
	if r.idx <= 0:
		pose = r.poses[0]
	elif r.idx >= r.times.size():
		pose = r.poses[r.times.size() - 1]
	else:
		var t0 := r.times[r.idx - 1]
		var t1 := r.times[r.idx]
		var s := _ease((w - t0) / maxf(t1 - t0, 0.001))
		var a := r.poses[r.idx - 1]
		var b := r.poses[r.idx]
		pose = Vector4(lerp_angle(a.x, b.x, s), lerpf(a.y, b.y, s), lerpf(a.z, b.z, s), lerpf(a.w, b.w, s))
	if r.welding:
		# Brenner pendelt entlang der Naht
		pose.x += sin(w * 9.0) * 0.03
		pose.w += sin(w * 14.0) * 0.06
	_apply(r, pose)
	if r.welding:
		r.sparks.global_position = r.tip.global_position
	if r.stub_since >= 0.0 and w >= r.stub_since:
		var k := _ease((w - r.stub_since) / STUB_SLIDE)
		var rest: Transform3D = r.part_stub[r.stub_part]
		r.stub.transform = rest.translated(Vector3(0.0, 0.0, STUB_RUN * (1.0 - k)))
		if not r.stub.visible:
			r.stub.visible = true
		if k >= 1.0:
			r.stub_since = -1.0


## Ereignisse eines Schlüsselpunkts: greifen, absetzen, Brenner an/aus
func _fire(r: Robot, k: int) -> void:
	var grip := r.grips[k]
	if grip >= 0:
		r.carry.mesh = r.part_mesh[grip]
		r.carry.transform = r.part_carry[grip]
		r.carry.visible = true
		r.stub.visible = false
		# nächstes Teil (oder das erste des nächsten Takts) rollt aus der Wand heran
		r.stub_part = grip + 1 if grip + 1 < r.part_mesh.size() else 0
		r.stub.mesh = r.part_mesh[r.stub_part]
		r.stub.transform = r.part_stub[r.stub_part].translated(Vector3(0.0, 0.0, STUB_RUN))
		r.stub_since = r.times[k] + 0.5
	var bits := r.drops[k]
	if bits != 0:
		r.carry.visible = false
		var c: Carrier = _carriers[_at[r.slot]]
		_set_bits(c, c.bits | bits)
	var spark := r.sparkle[k]
	if spark >= 0:
		_weld(r, spark == 1)


func _weld(r: Robot, on: bool) -> void:
	r.welding = on
	if on:
		r.sparks.global_position = r.tip.global_position
	r.sparks.emitting = on


## Stellung setzen – nur, was sich geändert hat (im Halt kostet ein Roboter dadurch nichts)
static func _apply(r: Robot, p: Vector4) -> void:
	if p == r.shown:
		return
	r.shown = p
	r.turret.rotation.y = p.x
	r.shoulder.rotation.z = -p.y
	r.elbow.rotation.z = -(p.z - p.y)
	r.wrist.rotation.z = -(p.w - p.z)


## Hubstation am Anfang: Platte leer hinab, neuer Träger samt Platte herauf
func _lift_in(w: float) -> void:
	if w <= PLATE_DOWN.y + 0.1:
		_plate_in.position.y = -0.5 * _window(w, PLATE_DOWN)
		return
	if w > RISE.y + 0.1:
		return
	var c: Carrier = _carriers[_at[0]]
	if w < RISE.x:
		_plate_in.position.y = -RISE_DEPTH
		return
	var k := _window(w, RISE)
	var y := -RISE_DEPTH * (1.0 - k)
	if not c.node.visible:
		c.node.visible = true
	c.node.position.y = y
	_plate_in.position.y = y


## Presse: Stempel herab und wieder hoch; der erste Treffer setzt die Panzerplatten, Funken kurz an der Stempelkante
func _press(w: float) -> void:
	var down := 0.0
	for stroke: Vector4 in PRESS_STROKES:
		if w >= stroke.x and w < stroke.y:
			var t := (w - stroke.x) / (stroke.y - stroke.x)
			down = t * t
		elif w >= stroke.y and w < stroke.z:
			down = 1.0
		elif w >= stroke.z and w < stroke.w:
			down = 1.0 - _ease((w - stroke.z) / (stroke.w - stroke.z))
	_ram.position.y = -PRESS_STROKE * down
	var first: Vector4 = PRESS_STROKES[0]
	if not _press_hit and w >= first.y:
		_press_hit = true
		var c: Carrier = _carriers[_at[_press_slot]]
		_set_bits(c, c.bits | PLATES)
		_press_sparks.emitting = true
		_press_spark_until = w + 0.25
	if _press_spark_until >= 0.0 and w >= _press_spark_until:
		_press_spark_until = -1.0
		_press_sparks.emitting = false


## Prüfstation: aufrichten, zur Halle drehen, scannen, einschalten, versenken; danach kommt die Platte leer herauf
func _finish(w: float) -> void:
	var c: Carrier = _carriers[_at[_n - 1]]
	if w <= TURN.y + 0.1:
		var s1 := _window(w, STAND)
		var s2 := _window(w, TURN)
		var turn := Basis(Vector3.UP, -PI / 2.0 * s2) * Basis(Vector3.BACK, PI / 2.0 * s1) * LYING
		c.pivot.transform = Transform3D(turn, Vector3(BODY_FEET_X, BODY_BACK_Y - STAND_DROP * s1, 0.0))
	if w >= SCAN.x and w <= SCAN.y:
		var k := (w - SCAN.x) / (SCAN.y - SCAN.x)
		var tri := 1.0 - absf(2.0 * k - 1.0)
		_scan.position.y = lerpf(SCAN_TOP, SCAN_LOW, _ease(tri))
		if not _scan.visible:
			_scan.visible = true
	elif _scan.visible:
		_scan.visible = false
	if w >= WAKE.x and w <= WAKE.y + 0.1:
		var a := _window(w, WAKE)
		if a != c.alive:
			c.alive = a
			c.body.set_instance_shader_parameter(&"alive", a)
	if w >= SINK.x and w <= SINK.y + 0.1:
		var y := -SINK_DEPTH * _window(w, SINK)
		c.node.position.y = y
		_plate_out.position.y = y
		if w >= SINK.y and c.node.visible:
			c.node.visible = false
	elif w >= PLATE_BACK.x and w <= PLATE_BACK.y + 0.1:
		_plate_out.position.y = -0.5 * (1.0 - _window(w, PLATE_BACK))
	elif w > PLATE_BACK.y + 0.1 and _plate_out.position.y != 0.0:
		_plate_out.position.y = 0.0


## EIN Schweißblitz für die ganze Straße: beim ersten Roboter, der gerade schweißt (oder an der Presse), flackernd
func _flash_step(w: float) -> void:
	var at: Node3D = null
	for r: Robot in _robots:
		if r.welding:
			at = r.tip
			break
	if at == null and _press_spark_until >= 0.0:
		at = _press_sparks
	if at == null:
		if _flash.visible:
			_flash.visible = false
		return
	_flash.visible = true
	_flash.global_position = at.global_position + Vector3(0.0, 0.08, 0.0)
	var flicker := fposmod(sin(w * 91.7 + _seed * 13.0) * 43758.5453, 1.0)
	_flash.light_energy = FLASH_ENERGY * (0.35 + 0.65 * flicker)


## Alles anhalten, was von selbst weiterliefe (Funken, Blitz)
func _still() -> void:
	for r: Robot in _robots:
		if r.sparks != null and r.sparks.emitting:
			r.sparks.emitting = false
		r.welding = false
	if _press_sparks != null:
		_press_sparks.emitting = false
	if _flash != null:
		_flash.visible = false


## Stücke der Straße bei props.gd suchen (einmal) und dann nachsehen, ob eines zerstört oder umgestoßen ist
func _check_pieces() -> void:
	if not _props_bound:
		var walker_script: Variant = load(WALKER_PATH)
		if not (walker_script is Script):
			return
		var furniture: Variant = (walker_script as Script).get("furniture")
		if not (furniture is Object) or not is_instance_valid(furniture) or not (furniture as Object).has_method("props_for"):
			return
		var found: Variant = (furniture as Object).call("props_for", _pieces)
		if found is Dictionary:
			_props = found
		_props_bound = true
		return
	for prop: Variant in _props.values():
		if prop is Object and is_instance_valid(prop) and (bool((prop as Object).get("destroyed")) \
				or bool((prop as Object).get("toppled"))):
			_broken = true
			return


# ==============================================================================================================================
#  STROM (wie lab_conveyor.gd)
# ==============================================================================================================================

func _bind_power() -> void:
	if not ResourceLoader.exists(POWER_PATH):
		return
	var script := load(POWER_PATH) as Script
	if script == null or not _has_static(script, "has_power_at"):
		return
	_grid = script
	var linked := false
	if _has_static(script, "instance"):
		var grid: Variant = script.call("instance")
		if grid is Object and is_instance_valid(grid) and (grid as Object).has_signal("power_changed"):
			(grid as Object).connect("power_changed", _on_power_changed)
			linked = true
	if not linked:
		_poll = POWER_POLL
	_on_power_changed()


static func _has_static(script: Script, method: String) -> bool:
	for entry: Dictionary in script.get_script_method_list():
		if String(entry.get("name", "")) == method:
			return true
	return false


func _on_power_changed(_entries: Array = []) -> void:
	if _grid == null or _floor == null or not is_instance_valid(_floor) or not _floor.is_inside_tree():
		return
	var on := bool(_grid.call("has_power_at", _floor.global_position))
	_unpowered = not on
	if _unpowered:
		_still()


# ==============================================================================================================================
#  ROBOTERPROGRAMME (statisch berechnet: Zielpunkte -> Gelenkwinkel, einmal je Station beim Bau)
# ==============================================================================================================================

## Gelenkwinkel für die Werkzeugspitze am Punkt target (Roboterraum: Fuß im Ursprung), Werkzeugrichtung tool (pi = senkrecht nach
## unten). Ellbogen oben wie bei einem Industrieroboter. Vector4(Drehscheibe, Schwinge, Arm, Hand) – Schwinge/Arm/Hand absolut.
static func _solve(target: Vector3, tool: float) -> Vector4:
	var r := Vector2(target.x, target.z).length()
	var yaw := atan2(-target.z, target.x) if r > 0.001 else 0.0
	var wr := r - ARM_TOOL * sin(tool)
	var wh := target.y - ARM_TOOL * cos(tool) - SHOULDER_H
	var d := clampf(Vector2(wr, wh).length(), absf(ARM_UPPER - ARM_FORE) + 0.02, ARM_UPPER + ARM_FORE - 0.01)
	var theta := atan2(wr, wh)
	var c := clampf((ARM_UPPER * ARM_UPPER + d * d - ARM_FORE * ARM_FORE) / (2.0 * ARM_UPPER * d), -1.0, 1.0)
	var phi1 := theta - acos(c)
	var wrist := Vector2(sin(theta), cos(theta)) * d
	var elbow := Vector2(sin(phi1), cos(phi1)) * ARM_UPPER
	var phi2 := atan2(wrist.x - elbow.x, wrist.y - elbow.y)
	return Vector4(yaw, phi1, phi2, tool)


## Lage der Werkzeugspitze für eine Stellung (Roboterraum) – dieselbe Kette wie die Knoten in _build_robot
static func _tip_xf(p: Vector4) -> Transform3D:
	var xf := Transform3D(Basis(Vector3.UP, p.x), Vector3(0.0, PEDESTAL_H, 0.0))
	xf = xf * Transform3D(Basis(Vector3.BACK, -p.y), Vector3(0.0, TURRET_H, 0.0))
	xf = xf * Transform3D(Basis(Vector3.BACK, -(p.z - p.y)), Vector3(0.0, ARM_UPPER, 0.0))
	xf = xf * Transform3D(Basis(Vector3.BACK, -(p.w - p.z)), Vector3(0.0, ARM_FORE, 0.0))
	return xf * Transform3D(Basis.IDENTITY, Vector3(0.0, ARM_TOOL, 0.0))


## Lage des liegenden Figurraums auf dem Träger an Station x_s (Linienraum)
static func _lying_at(x_s: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x_s, 0.0, 0.0)) * Transform3D(LYING, Vector3(BODY_FEET_X, BODY_BACK_Y, 0.0))


static func _key(r: Robot, t: float, pose: Vector4, grip := -1, bits := 0, spark := -1) -> void:
	r.times.append(t)
	r.poses.append(pose)
	r.grips.append(grip)
	r.drops.append(bits)
	r.sparkle.append(spark)


## Programm einer Roboterstation: je Teil holen (über dem Zubringer, greifen, heben), hinüber, absetzen (das Teil ist danach am
## Körper), Nähte schweißen; zuletzt in die Ruhestellung. Die Klaue hält das Teil genau so, wie es am Körper sitzt (carry =
## Spitze beim Absetzen zurückgerechnet) – auf dem Zubringer liegt es darum so, wie die Klaue es dort greift.
static func _program(r: Robot, kind: String, x_s: float) -> void:
	var base := Vector3(x_s, 0.0, ROBOT_Z)
	var home := _solve(Vector3(0.05, 1.55, -0.5), 2.35)
	_key(r, 0.0, home)
	var t := 0.0
	var parts: Array = PARTS_OF.get(kind, [])
	var up := Vector3(0.0, 0.35, 0.0)
	for p in parts.size():
		var info := _part_info(String(parts[p]))
		var mesh: Mesh = info["mesh"]
		var placed: Transform3D = _lying_at(x_s) * (info["offset"] as Transform3D)
		var box: AABB = placed * mesh.get_aabb()
		var grip := Vector3(box.get_center().x, box.end.y + 0.02, box.get_center().z) - base
		var drop := _solve(grip, PI)
		var carry := _tip_xf(drop).affine_inverse() * Transform3D(Basis.IDENTITY, -base) * placed
		var pick_at := Vector3(STUB_DX, STUB_TOP + (box.end.y + 0.02 - box.position.y), STUB_Z)
		var pick := _solve(pick_at, PI)
		r.part_mesh.append(mesh)
		r.part_carry.append(carry)
		r.part_stub.append(_tip_xf(pick) * carry)
		_key(r, t + 0.8, _solve(pick_at + up, PI))
		_key(r, t + 1.15, pick, p)
		_key(r, t + 1.5, _solve(pick_at + up, PI))
		_key(r, t + 2.3, _solve(grip + up, PI))
		_key(r, t + 2.65, drop, -1, int(info["bits"]))
		t += 2.65
		var welds: Array = info["welds"]
		for j: Vector3 in welds:
			var at := _lying_at(x_s) * j - base
			_key(r, t + 0.25, _solve(at + Vector3(0.0, 0.14, 0.07), PI - 0.3), -1, 0, 1)
			_key(r, t + 0.95, _solve(at + Vector3(0.0, 0.14, -0.07), PI - 0.3), -1, 0, 0)
			t += 0.95
	_key(r, t + 0.8, home)


## Teil: Mesh (eigener Teilraum), Lage im Figurraum, Baustufe, Schweißpunkte (Figurraum)
static func _part_info(key: String) -> Dictionary:
	match key:
		"chest":
			return {"mesh": _part_mesh("chest"), "offset": Transform3D.IDENTITY, "bits": CHEST,
				"welds": [Vector3(0.0, 1.08, -0.1), Vector3(0.0, 1.4, -0.12)]}
		"arm_r":
			return {"mesh": _part_mesh("arm_r"), "offset": Transform3D(Basis.IDENTITY, ARM_AT), "bits": ARM_R,
				"welds": [ARM_AT]}
		"arm_l":
			return {"mesh": _part_mesh("arm_l"), "offset": Transform3D(Basis.IDENTITY, Vector3(-ARM_AT.x, ARM_AT.y, ARM_AT.z)),
				"bits": ARM_L, "welds": [Vector3(-ARM_AT.x, ARM_AT.y, ARM_AT.z)]}
		"leg_r":
			return {"mesh": _part_mesh("leg_r"), "offset": Transform3D(Basis.IDENTITY, LEG_AT), "bits": LEG_R,
				"welds": [LEG_AT]}
		"leg_l":
			return {"mesh": _part_mesh("leg_l"), "offset": Transform3D(Basis.IDENTITY, Vector3(-LEG_AT.x, LEG_AT.y, LEG_AT.z)),
				"bits": LEG_L, "welds": [Vector3(-LEG_AT.x, LEG_AT.y, LEG_AT.z)]}
	return {"mesh": _part_mesh("head"), "offset": Transform3D(Basis.IDENTITY, HEAD_AT), "bits": HEAD,
		"welds": [Vector3(0.0, Figure.NECK_Y, 0.03), Vector3(0.06, 1.6, -0.06), Vector3(-0.06, 1.6, -0.06)]}


# ==============================================================================================================================
#  KÖRPER UND TEILE (Einbauteile der Präparattanks, ohne Gerippe und Kabel)
# ==============================================================================================================================

## Rohteil aus specimen_tanks (arms/legs/head/chest) bzw. die Panzerplatten als Mesh – einmal je Lauf. Rechte Seite wie gebaut.
static func _raw(kind: String) -> ArrayMesh:
	if _raws.has(kind):
		return _raws[kind]
	var b := SpecimenTanks.Build.new()
	match kind:
		"arms":
			SpecimenTanks._arms(b)
		"legs":
			SpecimenTanks._legs(b)
		"head":
			SpecimenTanks._head(b)
		"chest":
			SpecimenTanks._chest(b)
		_:
			_plates(b)
	var mesh := b.mesh()
	_raws[kind] = mesh
	return mesh


## Linke Seite: an X gespiegelt – Punkte und Normalen in EINEM nativen Schritt je Feld, Dreiecke umgedreht durch Umkehren der
## ganzen Indexliste ([a,b,c,d,e,f] -> [f,e,d,c,b,a]: jedes Dreieck läuft danach andersherum, sonst zeigten sie nach innen).
## Gemessen beim ersten Bau: Zusammensetzen über GDScript-Schleifen je Punkt kostete 1,25 s für alle Stufen und Regale.
static func _raw_left(kind: String) -> ArrayMesh:
	var key := kind + "|left"
	if _raws.has(key):
		return _raws[key]
	var arrays := _raw(kind).surface_get_arrays(0)
	var flip := Transform3D(MIRROR, Vector3.ZERO)
	arrays[Mesh.ARRAY_VERTEX] = flip * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	arrays[Mesh.ARRAY_NORMAL] = flip * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	idx.reverse()
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_raws[key] = mesh
	return mesh


## PANZERPLATTEN der Presse (Figurraum): Brustplatten, Bauchplatte, Schulterstücke, Oberschenkel- und Schienbeinplatten
static func _plates(b: SpecimenTanks.Build) -> void:
	for side: float in [-1.0, 1.0]:
		b.add(SpecimenTanks._box(Vector3(0.12, 0.13, 0.024)), Transform3D(Basis(Vector3.UP, side * 0.25),
			Vector3(side * 0.066, 1.33, -0.142)), SpecimenTanks.C_CHROME)
		SpecimenTanks._pod(b, Vector3(side * 0.2, 1.5, 0.0), Vector3(0.075, 0.045, 0.085), SpecimenTanks.C_GUN)
		b.add(SpecimenTanks._box(Vector3(0.1, 0.22, 0.022)), Transform3D(Basis.IDENTITY, Vector3(side * LEG_AT.x, 0.72, -0.088)),
			SpecimenTanks.C_CHROME)
		b.add(SpecimenTanks._box(Vector3(0.075, 0.24, 0.02)), Transform3D(Basis.IDENTITY, Vector3(side * LEG_AT.x, 0.3, -0.07)),
			SpecimenTanks.C_GUN)
	b.add(SpecimenTanks._box(Vector3(0.15, 0.12, 0.02)), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.16, -0.13)),
		SpecimenTanks.C_GUN)


## Teile zu EINEM Mesh zusammensetzen (SurfaceTool.append_from: nativ, nur Verschiebungen) – items = [[Mesh, Vector3], ...]
static func _compose(items: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item: Array in items:
		st.append_from(item[0] as Mesh, 0, Transform3D(Basis.IDENTITY, item[1] as Vector3))
	return st.commit()


## Einzelteil im eigenen Teilraum (Arm: Schulter, Bein: Hüfte, Kopf: Kopfmitte, Rumpf: Figurraum); links = gespiegelt
static func _part_mesh(key: String) -> Mesh:
	match key:
		"arm_r":
			return _raw("arms")
		"arm_l":
			return _raw_left("arms")
		"leg_r":
			return _raw("legs")
		"leg_l":
			return _raw_left("legs")
		"head":
			return _raw("head")
	return _raw("chest")


## Körper einer Baustufe (Figurraum, Füße bei y = 0)
static func _body_mesh(bits: int) -> Mesh:
	var cache_key := "body|%d" % bits
	if _cache.has(cache_key):
		return _cache[cache_key]
	var items: Array = []
	if bits & CHEST:
		items.append([_raw("chest"), Vector3.ZERO])
	if bits & ARM_R:
		items.append([_raw("arms"), ARM_AT])
	if bits & ARM_L:
		items.append([_raw_left("arms"), Vector3(-ARM_AT.x, ARM_AT.y, ARM_AT.z)])
	if bits & LEG_R:
		items.append([_raw("legs"), LEG_AT])
	if bits & LEG_L:
		items.append([_raw_left("legs"), Vector3(-LEG_AT.x, LEG_AT.y, LEG_AT.z)])
	if bits & PLATES:
		items.append([_raw("plates"), Vector3.ZERO])
	if bits & HEAD:
		items.append([_raw("head"), HEAD_AT])
	var mesh := _compose(items)
	_cache[cache_key] = mesh
	return mesh


## Teile im Regal (Roboterraum bzw. Stationsraum der Prüfstation): Arme und Beine hängen am Haken, Köpfe stehen auf Böden,
## Rumpfgerüste hängen am Hals
static func _rack_parts_mesh(kind: String) -> Mesh:
	var cache_key := "rackparts|" + kind
	if _cache.has(cache_key):
		return _cache[cache_key]
	var items: Array = []
	var hook := RACK_H - 0.08
	var z := RACK_Z - 0.06
	match kind:
		"arms":
			for dx: float in [-0.3, 0.0, 0.3]:
				items.append([_raw("arms"), Vector3(RACK_DX + dx, hook, z)])
		"legs":
			for dx: float in [-0.22, 0.22]:
				items.append([_raw("legs"), Vector3(RACK_DX + dx, hook, z)])
		"heads":
			for y: float in [0.95, 1.45]:
				for dx: float in [-0.22, 0.22]:
					items.append([_raw("head"), Vector3(RACK_DX + dx, y + 0.14, z)])
		"chest":
			for dx: float in [-0.23, 0.23]:
				items.append([_raw("chest"), Vector3(RACK_DX + dx, hook - Figure.NECK_Y, z)])
		_:
			# Prüfstation (Stationsraum): ein Regal mit Köpfen auf zwei Böden, eines mit zwei Armen am Haken
			var wall_z := WALL_DEPTH - 0.26
			for y: float in [0.95, 1.45]:
				for dx: float in [-0.12, 0.12]:
					items.append([_raw("head"), Vector3(FINISH_RACKS.x + dx, y + 0.14, wall_z)])
			for dx: float in [-0.13, 0.13]:
				items.append([_raw("arms"), Vector3(FINISH_RACKS.y + dx, hook, wall_z)])
	var mesh := _compose(items)
	_cache[cache_key] = mesh
	return mesh


# ==============================================================================================================================
#  STATISCHE MESHES DER STRASSE (Vertexfarben, EIN Material: SpecimenTanks.metal_material)
# ==============================================================================================================================

static func _bx(b: SpecimenTanks.Build, size: Vector3, at: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	b.add(SpecimenTanks._box(size), Transform3D(basis, at), col)


## Zylinder: axis 0 = entlang X, 1 = senkrecht, 2 = entlang Z
static func _cy(b: SpecimenTanks.Build, r: float, h: float, at: Vector3, col: Color, axis := 1, segments := 12) -> void:
	var basis := Basis.IDENTITY
	if axis == 0:
		basis = Basis(Vector3.BACK, PI / 2.0)
	elif axis == 2:
		basis = Basis(Vector3.RIGHT, PI / 2.0)
	b.add(SpecimenTanks._cyl(r, r, h, segments), Transform3D(basis, at), col)


## Warnstreifen: abwechselnd gelbe und schwarze Felder entlang X von x0 bis x1
static func _hazard_x(b: SpecimenTanks.Build, x0: float, x1: float, y: float, z: float, size: Vector2, cell: float) -> void:
	var count := maxi(1, int((x1 - x0) / cell))
	var step := (x1 - x0) / float(count)
	for i in count:
		_bx(b, Vector3(step - 0.004, size.x, size.y), Vector3(x0 + step * (float(i) + 0.5), y, z),
			C_YELLOW if i % 2 == 0 else C_BLACK)


static func _hazard_z(b: SpecimenTanks.Build, z0: float, z1: float, y: float, x: float, size: Vector2, cell: float) -> void:
	var count := maxi(1, int((z1 - z0) / cell))
	var step := (z1 - z0) / float(count)
	for i in count:
		_bx(b, Vector3(size.y, size.x, step - 0.004), Vector3(x, y, z0 + step * (float(i) + 0.5)),
			C_YELLOW if i % 2 == 0 else C_BLACK)


## Bandstück (Stationsraum) von x_lo bis x_hi. style: "belt" (Gurtbett), "lift" (Hubstation: nur Wangen, Führungspfosten,
## Bodenluke), "arch" (Hubstation mit Scanbogen). first/last: Endrolle und Stirnblech.
static func _belt_frame_mesh(style: String, x_lo: float, x_hi: float, first: bool, last: bool) -> Mesh:
	var cache_key := "frame|%s|%.2f|%.2f|%d|%d" % [style, x_lo, x_hi, int(first), int(last)]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var b := SpecimenTanks.Build.new()
	var length := x_hi - x_lo
	var xc := (x_lo + x_hi) / 2.0
	# Wangen, Leuchtleiste auf der Hallenseite, Warnstreifen außen an der Hallenwange
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(length, 0.14, 0.07), Vector3(xc, 0.41, side * RAIL_Z), C_MID)
		for x: float in [x_lo + 0.1, x_hi - 0.1]:
			_bx(b, Vector3(0.06, 0.34, 0.06), Vector3(x, 0.17, side * RAIL_Z), C_DARK)
	_bx(b, Vector3(length, 0.012, 0.024), Vector3(xc, 0.486, -RAIL_Z), C_STRIP)
	_hazard_x(b, x_lo + 0.02, x_hi - 0.02, 0.41, -RAIL_Z - 0.038, Vector2(0.1, 0.006), 0.13)
	# Warnband auf dem Hallenboden entlang der Straße
	_hazard_x(b, x_lo, x_hi, 0.036, -HALL_DEPTH + 0.07, Vector2(0.006, 0.1), 0.25)
	if style == "belt":
		_bx(b, Vector3(length, 0.05, 0.86), Vector3(xc, 0.37, 0.0), C_DARK)
	else:
		# Hubstation: Führungspfosten, Bodenluke mit Warnrahmen (die Platte fährt hindurch)
		for x: float in [-1.02, 1.02]:
			for side: float in [-1.0, 1.0]:
				_bx(b, Vector3(0.07, 0.78, 0.07), Vector3(x, 0.39, side * (RAIL_Z + 0.07)), C_STEEL)
				_bx(b, Vector3(0.08, 0.04, 0.08), Vector3(x, 0.8, side * (RAIL_Z + 0.07)), C_YELLOW)
		_bx(b, Vector3(2.1, 0.006, 0.84), Vector3(0.0, 0.034, 0.0), C_BLACK)
		_hazard_x(b, -1.1, 1.1, 0.036, 0.47, Vector2(0.008, 0.08), 0.18)
		_hazard_x(b, -1.1, 1.1, 0.036, -0.47, Vector2(0.008, 0.08), 0.18)
		_hazard_z(b, -0.43, 0.43, 0.036, -1.1, Vector2(0.008, 0.08), 0.18)
		_hazard_z(b, -0.43, 0.43, 0.036, 1.1, Vector2(0.008, 0.08), 0.18)
	if style == "arch":
		# SCANBOGEN über dem Aufrichtplatz: zwei Pfosten mit Leuchtschienen innen, Joch oben
		var ax := BODY_FEET_X
		for side: float in [-1.0, 1.0]:
			_bx(b, Vector3(0.12, 2.5, 0.12), Vector3(ax, 1.25, side * 0.64), C_STEEL)
			_bx(b, Vector3(0.022, 1.95, 0.02), Vector3(ax, 1.4, side * 0.574), Color(C_STRIP.r, C_STRIP.g, C_STRIP.b, 0.7))
			_hazard_z(b, side * 0.58 - 0.06, side * 0.58 + 0.06, 0.2, ax, Vector2(0.4, 0.13), 0.13)
		_bx(b, Vector3(0.16, 0.16, 1.44), Vector3(ax, 2.56, 0.0), C_STEEL)
		_bx(b, Vector3(0.12, 0.02, 1.1), Vector3(ax, 2.475, 0.0), C_LED)
	if first or last:
		var end_x := x_lo + 0.05 if first else x_hi - 0.05
		if style == "belt":
			_cy(b, 0.055, 0.86, Vector3(end_x, 0.375, 0.0), C_STEEL, 2)
		_bx(b, Vector3(0.05, 0.16, 1.07), Vector3(end_x + (-0.03 if first else 0.03), 0.4, 0.0), C_MID)
		_hazard_z(b, -0.5, 0.5, 0.4, end_x + (-0.058 if first else 0.058), Vector2(0.12, 0.006), 0.14)
	var mesh := b.mesh()
	_cache[cache_key] = mesh
	return mesh


## Gurtfläche (eigener Shader, läuft im Takt) – Oberkante BELT_Y
static func _belt_surface_mesh(x_lo: float, x_hi: float) -> Mesh:
	var cache_key := "surface|%.2f|%.2f" % [x_lo, x_hi]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(x_hi - x_lo, 0.03, 0.84), Vector3((x_lo + x_hi) / 2.0, BELT_Y - 0.015, 0.0), C_BLACK)
	var mesh := b.mesh()
	_cache[cache_key] = mesh
	return mesh


## Hubplatte (Linienraum, mit der Lage der Station): Oberkante auf Gurthöhe, Warnstreifen an den Stirnseiten
static func _lift_plate_mesh() -> Mesh:
	if _cache.has("plate"):
		return _cache["plate"]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(2.12, 0.04, 0.84), Vector3(0.0, BELT_Y - 0.02, 0.0), C_DARK)
	_hazard_z(b, -0.42, 0.42, BELT_Y - 0.02, -1.05, Vector2(0.042, 0.05), 0.14)
	_hazard_z(b, -0.42, 0.42, BELT_Y - 0.02, 1.05, Vector2(0.042, 0.05), 0.14)
	var mesh := b.mesh()
	_cache["plate"] = mesh
	return mesh


## Werkstückträger (Trägerraum: x entlang, Unterkante auf BELT_Y): Kufen, Querträger, zwei gelbe Wiegen, Fußplatte und Drehlager
## am Fußende, Statusleiste
static func _skid_mesh() -> Mesh:
	if _cache.has("skid"):
		return _cache["skid"]
	var b := SpecimenTanks.Build.new()
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(2.0, 0.05, 0.07), Vector3(0.0, BELT_Y + 0.025, side * 0.3), C_DARK)
		_bx(b, Vector3(0.06, 0.12, 0.06), Vector3(BODY_FEET_X + 0.02, 0.6, side * 0.24), C_DARK)
	for x: float in [-0.85, -0.25, 0.35, 0.9]:
		_bx(b, Vector3(0.07, 0.04, 0.68), Vector3(x, BELT_Y + 0.07, 0.0), C_MID)
	for x: float in [-0.42, 0.52]:
		_bx(b, Vector3(0.26, 0.07, 0.42), Vector3(x, 0.545, 0.0), C_YELLOW)
	_bx(b, Vector3(0.3, 0.03, 0.36), Vector3(BODY_FEET_X + 0.13, 0.535, 0.0), C_STEEL)
	_bx(b, Vector3(0.42, 0.016, 0.012), Vector3(0.25, BELT_Y + 0.06, -0.345), C_STRIP)
	var mesh := b.mesh()
	_cache["skid"] = mesh
	return mesh


## Roboterfuß mit Bodenplatte und Warnring, ZUBRINGER (Querband aus der Wand, Wandluke) und TEILEREGAL – Roboterraum
static func _robot_base_mesh() -> Mesh:
	if _cache.has("robot_base"):
		return _cache["robot_base"]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(0.72, 0.04, 0.72), Vector3(0.0, 0.02, 0.0), C_DARK)
	b.add(SpecimenTanks._tor(0.4, 0.46, 28, 4), Transform3D(Basis.from_scale(Vector3(1.0, 0.25, 1.0)), Vector3(0.0, 0.036, 0.0)),
		C_YELLOW)
	b.add(SpecimenTanks._cyl(0.26, 0.22, 0.44, 16), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.26, 0.0)), C_MID)
	_cy(b, 0.25, 0.04, Vector3(0.0, 0.48, 0.0), C_DARK, 1, 16)
	# Zubringer
	var run := STUB_Z1 - STUB_Z0
	var zc := (STUB_Z0 + STUB_Z1) / 2.0
	_bx(b, Vector3(0.48, 0.05, run), Vector3(STUB_DX, STUB_TOP - 0.035, zc), C_MID)
	var z := STUB_Z0 + 0.08
	while z < STUB_Z1 - 0.05:
		_cy(b, 0.018, 0.44, Vector3(STUB_DX, STUB_TOP - 0.008, z), C_DARK, 0, 8)
		z += 0.14
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(0.03, 0.06, run), Vector3(STUB_DX + side * 0.25, STUB_TOP + 0.005, zc), C_YELLOW)
		for zz: float in [STUB_Z0 + 0.06, STUB_Z1 - 0.06]:
			_bx(b, Vector3(0.05, STUB_TOP - 0.06, 0.05), Vector3(STUB_DX + side * 0.21, (STUB_TOP - 0.06) / 2.0, zz), C_DARK)
	# Wandluke, aus der die Teile kommen
	_bx(b, Vector3(0.64, 0.5, 0.05), Vector3(STUB_DX, STUB_TOP + 0.16, STUB_Z1 - 0.02), C_DARK)
	_bx(b, Vector3(0.5, 0.3, 0.02), Vector3(STUB_DX, STUB_TOP + 0.12, STUB_Z1 - 0.05), C_BLACK)
	_hazard_x(b, STUB_DX - 0.32, STUB_DX + 0.32, STUB_TOP + 0.43, STUB_Z1 - 0.05, Vector2(0.06, 0.012), 0.08)
	_bx(b, Vector3(0.44, 0.014, 0.014), Vector3(STUB_DX, STUB_TOP + 0.29, STUB_Z1 - 0.065), C_STRIP)
	_bx(b, Vector3(0.04, 0.04, 0.02), Vector3(STUB_DX + 0.2, STUB_TOP + 0.03, STUB_Z0 - 0.01), C_LED)
	# Teileregal hinter dem Roboter
	_rack_frame(b, Vector3(RACK_DX, 0.0, RACK_Z), RACK_W, RACK_H, true)
	var mesh := b.mesh()
	_cache["robot_base"] = mesh
	return mesh


## Regalgestell: vier Pfosten, Joch mit Hakenleiste, Bodenbrett, Mittelbrett (für Köpfe)
static func _rack_frame(b: SpecimenTanks.Build, at: Vector3, width: float, height: float, shelf: bool) -> void:
	var hx := width / 2.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_bx(b, Vector3(0.05, height, 0.05), at + Vector3(sx * hx, height / 2.0, sz * 0.18), C_MID)
	# oben nur zwei Holme und die Hakenleiste – ein volles Deckbrett lag aus der 40-Grad-Kamera als dunkler Deckel über den Teilen
	for sz: float in [-1.0, 1.0]:
		_bx(b, Vector3(width + 0.05, 0.05, 0.05), at + Vector3(0.0, height, sz * 0.18), C_MID)
	_bx(b, Vector3(width - 0.05, 0.03, 0.03), at + Vector3(0.0, height - 0.07, -0.06), C_STEEL)
	_bx(b, Vector3(width, 0.04, 0.38), at + Vector3(0.0, 0.3, 0.0), C_DARK)
	if shelf:
		_bx(b, Vector3(width, 0.03, 0.38), at + Vector3(0.0, 0.95, 0.0), C_DARK)
		_bx(b, Vector3(width, 0.03, 0.38), at + Vector3(0.0, 1.45, 0.0), C_DARK)
	_bx(b, Vector3(width - 0.1, 0.012, 0.012), at + Vector3(0.0, height - 0.035, -0.21), C_STRIP)


## Drehscheibe mit Schultergehäuse (Drehscheibenraum)
static func _turret_mesh() -> Mesh:
	if _cache.has("turret"):
		return _cache["turret"]
	var b := SpecimenTanks.Build.new()
	_cy(b, 0.27, 0.1, Vector3(0.0, 0.05, 0.0), C_ORANGE, 1, 18)
	_bx(b, Vector3(0.36, 0.26, 0.4), Vector3(0.0, 0.21, 0.0), C_ORANGE)
	_cy(b, 0.12, 0.46, Vector3(0.0, TURRET_H, 0.0), C_DARK, 2, 14)
	_cy(b, 0.08, 0.2, Vector3(-0.16, 0.22, 0.13), C_DARK)
	_bx(b, Vector3(0.04, 0.04, 0.04), Vector3(0.13, 0.35, -0.18), C_LED)
	var mesh := b.mesh()
	_cache["turret"] = mesh
	return mesh


## Schwinge (Schulterraum, Glied entlang +Y)
static func _upper_arm_mesh() -> Mesh:
	if _cache.has("upper"):
		return _cache["upper"]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(0.17, ARM_UPPER - 0.12, 0.2), Vector3(0.0, ARM_UPPER / 2.0, 0.0), C_ORANGE)
	_bx(b, Vector3(0.02, 0.5, 0.16), Vector3(0.095, ARM_UPPER / 2.0, 0.0), C_DARK)
	_cy(b, 0.095, 0.32, Vector3(0.0, ARM_UPPER, 0.0), C_DARK, 2, 14)
	SpecimenTanks._rod(b, Vector3(-0.1, 0.1, 0.12), Vector3(-0.1, ARM_UPPER - 0.1, 0.12), 0.018, C_RUBBER, -1.0, 6)
	var mesh := b.mesh()
	_cache["upper"] = mesh
	return mesh


## Arm (Ellbogenraum) mit Motorblock hinter dem Ellbogen
static func _fore_arm_mesh() -> Mesh:
	if _cache.has("fore"):
		return _cache["fore"]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(0.13, ARM_FORE - 0.1, 0.15), Vector3(0.0, ARM_FORE / 2.0 + 0.02, 0.0), C_ORANGE)
	_bx(b, Vector3(0.17, 0.18, 0.19), Vector3(0.0, -0.07, 0.0), C_DARK)
	_cy(b, 0.065, 0.2, Vector3(0.0, ARM_FORE, 0.0), C_DARK, 2, 12)
	_bx(b, Vector3(0.012, 0.3, 0.012), Vector3(0.07, ARM_FORE * 0.55, -0.06), C_STRIP)
	var mesh := b.mesh()
	_cache["fore"] = mesh
	return mesh


## Hand: Flansch, Werkzeugkörper, zwei Greiferbacken, Schweißbrenner daneben (Handraum, Spitze bei ARM_TOOL)
static func _tool_mesh() -> Mesh:
	if _cache.has("tool"):
		return _cache["tool"]
	var b := SpecimenTanks.Build.new()
	_cy(b, 0.06, 0.05, Vector3(0.0, 0.03, 0.0), C_DARK)
	_bx(b, Vector3(0.12, 0.12, 0.12), Vector3(0.0, 0.12, 0.0), C_STEEL)
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(0.025, 0.13, 0.05), Vector3(side * 0.045, ARM_TOOL - 0.065, 0.0), C_DARK)
	SpecimenTanks._rod(b, Vector3(0.075, 0.12, 0.0), Vector3(0.035, ARM_TOOL, 0.0), 0.013, C_STEEL, 0.008, 8)
	_bx(b, Vector3(0.03, 0.03, 0.02), Vector3(0.0, 0.13, -0.065), C_LED)
	var mesh := b.mesh()
	_cache["tool"] = mesh
	return mesh


## Ständerpresse (Stationsraum): Ständer an der Wandseite, Ausleger über das Band, Zylindergehäuse, Hydraulikaggregat, Leitung,
## Plattenregal an der Wand
static func _press_mesh() -> Mesh:
	if _cache.has("press"):
		return _cache["press"]
	var b := SpecimenTanks.Build.new()
	_bx(b, Vector3(1.2, 0.05, 1.0), Vector3(0.0, 0.025, 1.05), C_DARK)
	_bx(b, Vector3(0.46, 2.45, 0.5), Vector3(0.0, 1.25, 1.05), C_STEEL)
	_hazard_x(b, -0.23, 0.23, 1.0, 0.795, Vector2(1.6, 0.008), 0.115)
	_bx(b, Vector3(0.5, 0.4, 1.5), Vector3(0.0, 2.5, 0.45), C_STEEL)
	_cy(b, 0.17, 0.16, Vector3(0.0, 2.78, 0.0), C_DARK, 1, 16)
	_cy(b, 0.12, 0.42, Vector3(0.0, 2.1, 0.0), C_DARK, 1, 14)   # Zylinderhülse unter dem Ausleger (die Stange taucht hinein)
	_bx(b, Vector3(0.52, 0.016, 0.016), Vector3(0.0, 2.29, -0.29), C_LED)
	_bx(b, Vector3(0.8, 0.85, 0.5), Vector3(-0.72, 0.425, 1.95), C_DARK)
	_bx(b, Vector3(0.22, 0.12, 0.02), Vector3(-0.72, 0.65, 1.69), C_STRIP)
	SpecimenTanks._rod(b, Vector3(-0.45, 0.75, 1.85), Vector3(-0.2, 2.3, 1.15), 0.03, C_PIPE, -1.0, 8)
	SpecimenTanks._rod(b, Vector3(-0.55, 0.75, 1.85), Vector3(-0.22, 2.25, 0.95), 0.025, C_PIPE, -1.0, 8)
	# Plattenregal an der Wand neben dem Ständer: Panzerplatten zum Aufpressen
	_rack_frame(b, Vector3(0.72, 0.0, RACK_Z + ROBOT_Z - 0.05), 0.75, RACK_H, false)
	for i in 3:
		_bx(b, Vector3(0.24, 0.36, 0.03), Vector3(0.52 + 0.2 * float(i), 1.38, RACK_Z + ROBOT_Z - 0.12), C_MID if i != 1 else C_STEEL)
	var mesh := b.mesh()
	_cache["press"] = mesh
	return mesh


## Stempel der Presse (Stationsraum, Ruhelage oben): Kolbenstange, Stempelplatte mit Warnkanten und Leuchtkante vorn
static func _ram_mesh() -> Mesh:
	if _cache.has("ram"):
		return _cache["ram"]
	var b := SpecimenTanks.Build.new()
	# Stange 1 m lang: oben steckt sie in Hülse und Ausleger, ganz unten (Hub PRESS_STROKE) noch in der Hülse
	_cy(b, 0.075, 1.0, Vector3(0.0, PRESS_HEAD_Y + 0.5, 0.0), C_STEEL, 1, 14)
	_bx(b, Vector3(0.95, 0.12, 0.62), Vector3(0.0, PRESS_HEAD_Y, 0.0), C_DARK)
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(0.95, 0.04, 0.02), Vector3(0.0, PRESS_HEAD_Y, side * 0.315), C_YELLOW)
	_bx(b, Vector3(0.88, 0.014, 0.014), Vector3(0.0, PRESS_HEAD_Y - 0.065, -0.3), C_LED)
	var mesh := b.mesh()
	_cache["ram"] = mesh
	return mesh


## Wandseite der Prüfstation (Stationsraum): Prüfpult mit Schirm am Aufrichtplatz, zwei Teileregale an der Wand
static func _finish_wall_mesh() -> Mesh:
	if _cache.has("finish_wall"):
		return _cache["finish_wall"]
	var b := SpecimenTanks.Build.new()
	var px := BODY_FEET_X - 0.05
	_bx(b, Vector3(0.62, 1.0, 0.45), Vector3(px, 0.5, 0.98), C_DARK)
	_bx(b, Vector3(0.54, 0.34, 0.03), Vector3(px, 1.2, 0.86), C_DARK, Basis(Vector3.RIGHT, -0.35))
	_bx(b, Vector3(0.48, 0.28, 0.01), Vector3(px, 1.2, 0.845), Color(C_STRIP.r, C_STRIP.g, C_STRIP.b, 0.55),
		Basis(Vector3.RIGHT, -0.35))
	_bx(b, Vector3(0.5, 0.02, 0.02), Vector3(px, 1.01, 0.75), C_LED)
	_rack_frame(b, Vector3(FINISH_RACKS.x, 0.0, WALL_DEPTH - 0.22), 0.55, RACK_H, true)    # Köpfe auf Böden
	_rack_frame(b, Vector3(FINISH_RACKS.y, 0.0, WALL_DEPTH - 0.22), 0.55, RACK_H, false)   # Arme am Haken
	var mesh := b.mesh()
	_cache["finish_wall"] = mesh
	return mesh


## Scanbogen: Leuchtrahmen (Linienraum am Aufrichtplatz) – fährt mit dem Lichtband
static func _scan_frame_mesh() -> Mesh:
	if _cache.has("scan_frame"):
		return _cache["scan_frame"]
	var b := SpecimenTanks.Build.new()
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(0.62, 0.018, 0.018), Vector3(0.0, 0.0, side * 0.55), C_LED)
		_bx(b, Vector3(0.018, 0.018, 1.1), Vector3(side * 0.31, 0.0, 0.0), C_LED)
	var mesh := b.mesh()
	_cache["scan_frame"] = mesh
	return mesh


static func _scan_sheet_mesh() -> Mesh:
	if _cache.has("scan_sheet"):
		return _cache["scan_sheet"]
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.6, 1.08)
	_cache["scan_sheet"] = plane
	return plane


# ==============================================================================================================================
#  MATERIALIEN UND KNOTEN
# ==============================================================================================================================

static func _tint_key(tint: Color) -> String:
	return "%d|%d|%d" % [roundi(tint.r * 32.0), roundi(tint.g * 32.0), roundi(tint.b * 32.0)]


static func _body_material(tint: Color) -> ShaderMaterial:
	var key := "body|" + _tint_key(tint)
	if _mats.has(key):
		return _mats[key]
	var mat := ShaderMaterial.new()
	mat.shader = BODY_SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mats[key] = mat
	return mat


static func _belt_material(tint: Color) -> ShaderMaterial:
	var key := "belt|" + _tint_key(tint)
	if _mats.has(key):
		return _mats[key]
	var mat := ShaderMaterial.new()
	mat.shader = BELT_SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mats[key] = mat
	return mat


## Lichtband des Scanbogens: additiv, unbeleuchtet, schwach (große Fläche: weit unter der Glow-Schwelle)
static func _scan_material(tint: Color) -> StandardMaterial3D:
	var key := "scan|" + _tint_key(tint)
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5, 0.35)
	_mats[key] = mat
	return mat


## Funken eines Schweißpunkts: Weltkoordinaten (sie bleiben liegen, wenn der Brenner weiterzieht), nur an, solange geschweißt wird
static func _make_sparks() -> GPUParticles3D:
	if not _mats.has("spark_process"):
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 75.0
		pm.initial_velocity_min = 1.6
		pm.initial_velocity_max = 3.8
		pm.gravity = Vector3(0.0, -9.8, 0.0)
		pm.damping_min = 0.3
		pm.damping_max = 1.0
		pm.particle_flag_align_y = true
		_mats["spark_process"] = pm
		var draw := ShaderMaterial.new()
		draw.shader = SPARK_SHADER
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		quad.material = draw
		_mats["spark_quad"] = quad
	var particles := GPUParticles3D.new()
	particles.name = "Sparks"
	particles.amount = SPARK_AMOUNT
	particles.lifetime = SPARK_LIFE
	particles.randomness = 0.4
	particles.local_coords = false
	particles.emitting = false
	particles.process_material = _mats["spark_process"]
	particles.draw_pass_1 = _mats["spark_quad"]
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-2.0, -1.5, -2.0), Vector3(4.0, 3.5, 4.0))
	return particles


static func _mesh_instance(mesh: Mesh, mat: Material, at: Vector3, shadow: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _add(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, shadow: bool) -> int:
	parent.add_child(_mesh_instance(mesh, mat, at, shadow))
	return 1
