extends Node
## water.gd – Begehbares Wasser: flache Wasserflächen (Wasserplätze, Becken am Startplatz, Teiche), durch die Figuren
## einfach hindurchlaufen. Die Flächen selbst legen die Builder an (add_surface / ctx.water); dieses Skript lässt sie
## leben: Wer durch Wasser läuft, schlägt Wellenringe (ein Ring je Schritt-Takt, im Stehen ab und zu ein kleiner),
## Treffer ins Wasser spritzen (splash), und bei Regen bekommt der Shader die Regenstärke für Tropfenringe.
## Alle Flächen teilen sich EIN Material (shaders/water_surface.gdshader, Wellen in Weltkoordinaten) mit den
## 24 jüngsten Ringen; solange Ringe leben, wird ihr Alter jeden Frame an den Shader übergeben.
## Wohin mit einer Leiche (corpse_haul.gd)? surface_at kennt zusätzlich Höhe und Teiche (add_pond, z. B. der Parkteich).

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WATER_SHADER := preload("res://shaders/water_surface.gdshader")
## Gemalte Wasserstellen der Mission (Missionseditor) – dasselbe Flachwasser, nur als Raster statt als Rechteck
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
## Boden-Oberkante (surface_at: Wasser zählt nur dicht über dem Boden, nicht auf dem Dach über einem Becken)
const Terrain = preload("res://scripts/world/terrain.gd")

const MAX_RIPPLES := 24
const RIPPLE_LIFE := 2.6           # Sekunden, danach ist der Ring verklungen
const STEP_INTERVAL := 0.42        # laufend: so oft ein neuer Ring
const IDLE_INTERVAL := 2.8         # stehend: selten ein ganz kleiner Ring
const WATER_LEVEL := 0.035         # Wasserspiegel über der Gehweg-Platte
## surface_at: so hoch darf ein Punkt höchstens über dem Boden (Becken, gemalt) bzw. über dem Wasserspiegel (Teich) liegen,
## um noch „im Wasser“ zu sein – dieselbe Grenze wie combat._in_water. Darüber: Dach, Balkon, Obergeschoss über dem Becken.
const SURFACE_BAND := 0.6

## Das gemeinsame Wasser-Material (statisch: die Builder brauchen es schon beim Stadtbau)
static var _material: ShaderMaterial
## Wasserflächen als Rechtecke in der Ebene (x, z), von den Buildern eingetragen
static var areas: Array[Rect2] = []
## Wasserspiegel (Weltkoordinate y) je Eintrag in areas – gleiche Reihenfolge (add_surface trägt beides ein)
static var area_levels := PackedFloat32Array()
## TEICHE (add_pond): runde Wasserflächen, die keine Begehflächen sind – fester Kern darunter, Rand drumherum (Parkteich).
## Je Teich (Mitte x, Mitte z, Radius, Wasserspiegel y); pond_islands: Radius der Insel in der Mitte (dort kein Wasser).
## Nur für surface_at (Leichen versenken, corpse_haul.gd) – is_water/splash kennen sie nicht: Durch einen Teich läuft
## niemand, und sein eigener Shader (landmark_park_water) hat keine Wellenringe.
static var ponds: Array[Vector4] = []
static var pond_islands := PackedFloat32Array()
## Der laufende Water-Knoten (für Spritzer von außen: Water.current.splash(...)); null, solange es keinen gibt
static var current: Node = null

var _squad
## Multiplayer Stufe 0 (2026-11-17): Trupp-Register (scripts/net/squads.gd) für die Agenten ALLER Trupps – zur Laufzeit geladen,
## nicht per preload: water.gd liegt selbst in dessen Preload-Kette (agent → surgery_tube → walker → ground_surface →
## surface_paint → water), ein preload hier schlösse einen Kreis.
var _squads_reg = null
var _crowd
var _weather
var _ripples: Array[Dictionary] = []   # {"pos": Vector2, "born": float (s), "strength": float}
var _last_step := {}                   # Figur-ID -> Zeitpunkt des letzten Rings
var _dirty := false


func _init() -> void:
	name = "Water"


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = WATER_SHADER
		var empty := PackedVector4Array()
		empty.resize(MAX_RIPPLES)
		_material.set_shader_parameter("ripples", empty)
	return _material


## Rechteckige Wasserfläche anlegen: center = Mitte auf Höhe der Platte, size = Ausdehnung (x, z). Ohne Kollision –
## Figuren laufen hindurch, das NavMesh darunter bleibt, wie es ist. Liefert die Mesh-Instanz.
static func add_surface(parent: Node3D, center: Vector3, size: Vector2) -> MeshInstance3D:
	var mesh := MeshFactory.box(Vector3(size.x, 0.02, size.y))
	var surface := MeshFactory.instance(mesh, material(), center + Vector3(0.0, WATER_LEVEL, 0.0), false)
	surface.name = "Water"
	surface.set_meta("keep_visible", true)
	parent.add_child(surface)
	areas.append(Rect2(center.x - size.x / 2.0, center.z - size.y / 2.0, size.x, size.y))
	area_levels.append(center.y + WATER_LEVEL)
	return surface


## TEICH eintragen (Nutzerwunsch 2026-10-12: „Zum Beispiel kann ich die Leichen ins Wasser schmeißen.“): kreisrunde
## Wasserfläche um center (nur x/z zählen) mit radius, Wasserspiegel surface_y (Weltkoordinate), optional einer trockenen
## Insel in der Mitte (island_radius). Baut nichts – das Wasser zeichnet der Builder selbst (park.gd: eigener Teich-Shader).
## Derselbe Teich zweimal (Stadt neu gebaut, ohne release dazwischen) zählt einmal.
static func add_pond(center: Vector3, radius: float, surface_y: float, island_radius := 0.0) -> void:
	var entry := Vector4(center.x, center.z, radius, surface_y)
	if ponds.has(entry):
		return
	ponds.append(entry)
	pond_islands.append(maxf(island_radius, 0.0))


## Statische Referenzen vor dem Beenden freigeben.
static func release() -> void:
	_material = null
	current = null
	areas.clear()
	area_levels = PackedFloat32Array()
	ponds.clear()
	pond_islands = PackedFloat32Array()


func setup(squad, crowd, weather) -> void:
	_squad = squad
	_squads_reg = load("res://scripts/net/squads.gd")   # Multiplayer Stufe 0 (2026-11-17), siehe _squads_reg
	_crowd = crowd
	_weather = weather
	current = self


func _exit_tree() -> void:
	release()


## Liegt pos über einer Wasserfläche?
static func is_water(pos: Vector3) -> bool:
	if SurfacePaint.is_water(pos.x, pos.z):
		return true
	var p := Vector2(pos.x, pos.z)
	for area in areas:
		if area.has_point(p):
			return true
	return false


## WASSERSPIEGEL an pos (Weltkoordinaten) – NAN, wenn dort kein Wasser ist (Abfrage: is_nan). Für Dinge, die IM Wasser
## landen sollen: Geworfene oder abgelegte Leichen versinken (corpse_haul.gd, Nutzerwunsch 2026-10-12 „die Leichen ins Wasser
## schmeißen“). Anders als is_water mit Höhe und mit den Teichen:
##   Teich (ponds): im Ring zwischen Insel und Radius, pos höchstens SURFACE_BAND über dem Wasserspiegel – gemessen am Spiegel,
##     denn darunter liegt ein fester Kern (Parkteich: 0,36 m), den Terrain.ground_at nicht kennt.
##   Gemalt (SurfacePaint) und Becken (areas): pos höchstens SURFACE_BAND über Terrain.ground_at – is_water kennt keine Höhe
##     und sagte sonst auch auf einem Dach über dem Becken „Wasser“. Spiegel: gemalt Boden + WATER_LIFT, Becken wie gebaut.
## Nicht geprüft (statisch, kein Zugriff auf building_interiors): Ein begehbares Erdgeschoss auf gemaltem Wasser ist laut
## SurfacePaint auch Wasser – der Aufrufer schließt Häuser selbst aus (interiors.building_at(pos) == null).
static func surface_at(pos: Vector3) -> float:
	for i in ponds.size():
		var pond: Vector4 = ponds[i]
		if pos.y - pond.w > SURFACE_BAND:
			continue
		var distance := Vector2(pos.x - pond.x, pos.z - pond.y).length()
		if distance <= pond.z and distance >= (pond_islands[i] if i < pond_islands.size() else 0.0):
			return pond.w
	var water_paint := SurfacePaint.is_water(pos.x, pos.z)
	if not water_paint and areas.is_empty():
		return NAN
	var ground := Terrain.ground_at(pos.x, pos.z)
	if pos.y - ground > SURFACE_BAND:
		return NAN
	if water_paint:
		return ground + SurfacePaint.WATER_LIFT
	var p := Vector2(pos.x, pos.z)
	for i in areas.size():
		if areas[i].has_point(p):
			return area_levels[i] if i < area_levels.size() else ground + WATER_LEVEL
	return NAN


## Wellenring von außen auslösen (z. B. Einschlag).
func splash(pos: Vector3, strength := 1.0) -> void:
	if not is_water(pos):
		return
	_ripples.append({"pos": Vector2(pos.x, pos.z), "born": Time.get_ticks_msec() / 1000.0, "strength": strength})
	if _ripples.size() > MAX_RIPPLES:
		_ripples.pop_front()
	_dirty = true


func _physics_process(_delta: float) -> void:
	if _squad == null or (areas.is_empty() and not SurfacePaint.has_water):
		return
	var now := Time.get_ticks_msec() / 1000.0
	for walker in (_squads_reg.all_agents() if _squads_reg != null else _squad.agents):   # Multiplayer Stufe 0: alle Trupps
		_step(walker, now)
	for walker in _crowd.awake:
		_step(walker, now)


func _step(walker, now: float) -> void:
	# Insassen eines Autos stehen auf der Wagenposition – sie sollen keine Wellenringe treten
	if walker.is_dead or walker.is_down or walker.in_vehicle != null or not is_water(walker.global_position):
		return
	var moving: bool = walker.velocity.length() > 0.4
	var id: int = walker.get_instance_id()
	var interval := STEP_INTERVAL / maxf(walker.speed_factor, 0.6) if moving else IDLE_INTERVAL
	if now - float(_last_step.get(id, -10.0)) < interval:
		return
	_last_step[id] = now
	splash(walker.global_position, 1.0 if moving else 0.18)


func _process(_delta: float) -> void:
	if _material == null:
		return
	if _weather != null:
		_material.set_shader_parameter("rain", _weather.rain_intensity)
	if _ripples.is_empty() and not _dirty:
		return
	var now := Time.get_ticks_msec() / 1000.0
	while not _ripples.is_empty() and now - float(_ripples[0]["born"]) > RIPPLE_LIFE:
		_ripples.pop_front()
	var data := PackedVector4Array()
	data.resize(MAX_RIPPLES)
	for i in _ripples.size():
		var r: Dictionary = _ripples[i]
		var pos: Vector2 = r["pos"]
		data[i] = Vector4(pos.x, pos.y, now - float(r["born"]), float(r["strength"]))
	_material.set_shader_parameter("ripples", data)
	_dirty = false
	if _last_step.size() > 400:
		_last_step.clear()
