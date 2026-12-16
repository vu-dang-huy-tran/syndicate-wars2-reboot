extends Node
## light_culler.gd – Lichtverwaltung für die große Stadt. Jedes Licht der Stadt kostet die Render-CPU jeden Frame
## etwas, selbst wenn es weit weg ist – bei mehreren tausend Laternen, Neonröhren und Schildern macht das mehr aus
## als das ganze Zeichnen. Deshalb sind nur Lichter in Kameranähe eingeschaltet (visible); alle anderen sind aus.
## Die Lichter werden nach Zellen (halbe Blöcke) einsortiert; alle paar Zehntelsekunden wird je Zelle entschieden,
## ob sie ganz an, ganz aus oder gemischt ist. Kleine Lichter (Neon, Reichweite 4 m) gehen früher aus als
## Laternen. Kurz vor dem Ausschalten blendet Godot sie über distance_fade weich aus (level_of_detail.gd).
## Zusätzlich bleiben nur Lichter an, deren Lichtkugel den Sichtkegel der Kamera berührt (use_frustum) – hinter und
## neben dem Bildausschnitt braucht man sie nicht, sie kosten den Renderer aber trotzdem.
## Erfasst werden die festen Lichter der Stadt (collect nach dem Bau); Lichter an Autos, Figuren und Effekten
## bleiben unberührt.
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Jedes erfasste Licht verliert die
## Untergrund-Sichtebene aus seiner light_cull_mask (Config.SURFACE_LIGHT_MASK). Laternen hängen auf 3,8 m und reichen
## 11 m – ohne Maske beleuchteten sie Keller bis rund 7 m unter der Straße durch die Erde (Lichter werfen dort keinen
## Schatten). Angefasst werden nur Lichter mit der vollen Vorgabemaske (alle Oberflächen-Ebenen): Kellerlampen
## (interior_kit CELLAR_LIGHT_MASK = Untergrund + Ebene 1) oder Lichter mit Meta "underground" bleiben, wie sie sind –
## add_lights im Editor geht auch über gebaute Etagen. power_grid merkt sich Masken erst beim Ausfall, also nach
## collect – ein Wiederherstellen bringt die Maske mit.

## ZIELFERNROHR (2026-11-25), Vertrag §5.2 (Befund 6): LICHTER AM ZIEL. Im Fernrohr steht die Kamera am Auge des Schützen und blickt
## bis 240 m weit – die Iso-Regel „nur Lichter nahe der Kamera“ ließe das Ziel dunkel. Solange ScopeState.world gilt:
##   * Abstand einer Zelle und eines Lichts = min(Abstand zur Kamera, Abstand zu ScopeState.focus), waagerecht. Der Frustumtest
##     bleibt (Fernrohr-Kamera). Auch die Laternen für echte Schatten werden mit diesem Abstand gewählt.
##   * Deckel SCOPE_LIGHT_CAP eingeschaltete Lichter, die nächsten zum Fokus zuerst (native Sortierung, kein Lambda).
##   * Jedes Licht, das der Culler im Visier einschaltet, blendet erst ab ScopeState.fade_begin − SCOPE_FADE_LENGTH aus (Länge
##     SCOPE_FADE_LENGTH, Schatten ebenso) – sonst nähme Godots eigene Ausblendung ab der Kamera es trotzdem weg. Die Werte davor
##     stehen je Instanz-ID; beim Zurückschalten (Flanke world true -> false) kommen sie absolut zurück (= LevelOfDetail.fade_light),
##     dann rechnet update_now() wieder nach Iso.
##   * Zusätzlicher Lauf bei Drehung > SCOPE_TURN_DEG seit dem letzten Lauf oder Rastwechsel, höchstens jedes SCOPE_EVERY. Bild.
## Ohne Visier kostet das einen Vergleich je Bild und rechnet bitgleich wie vorher. scope_sync() ruft auch scope_world.gd (läuft in
## der Pause weiter): Ein sofortiger Austritt (Pause) stellt die Lichter im selben Bild zurück.
const ScopeState = preload("res://scripts/camera/scope_state.gd")
const Config = preload("res://scripts/config.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")

const SCOPE_LIGHT_CAP := 160      # Deckel im Visier (Leistungs-Leiter Vertrag §9, Stufe 2: 100)
const SCOPE_FADE_LENGTH := 20.0   # m, Ausblendlänge im Visier; Beginn = ScopeState.fade_begin - das
const SCOPE_TURN_DEG := 6.0       # Zusatzlauf ab so viel Drehung seit dem letzten Lauf
const SCOPE_EVERY := 2            # ... höchstens jedes 2. Bild

const CELL := Config.BLOCK_SPACING / 2.0   # Zellenkante (halber Block)
const TICK := 0.15
const FRUSTUM_MARGIN := 10.0 # so weit darf eine Lichtkugel außerhalb des Sichtkegels liegen (Schwenk bis zum nächsten Tick)
const CELL_TOP := 40.0       # Lichter hängen zwischen Boden und dieser Höhe
const SHADOW_BIAS := 0.02        # gegen Schattenstreifen auf den großen glatten Quadern
const SHADOW_NORMAL_BIAS := 1.4

class Cell:
	var center := Vector2.ZERO
	var lights: Array[Light3D] = []
	var reach: PackedFloat32Array = []  # Sichtabstand je Licht
	var reach_min := INF
	var reach_max := 0.0
	var range_max := 0.0                # größte Licht-Reichweite (omni_range/spot_range) in der Zelle
	var ranges: PackedFloat32Array = []
	var state := -1                     # -1 unbekannt, 0 alle aus, 1 alle an, 2 gemischt

var camera: Camera3D
var use_frustum := true
var _planes: Array[Plane] = []
var _inside := 1.0        # Vorzeichen: Abstand eines Punkts IM Sichtkegel zu den Ebenen
var _cells := {}          # Vector2i -> Cell
## Echte Schatten: So viele der nächsten Laternen (SpotLight3D) werfen gleichzeitig einen. Vom
## Grafik-Panel über set_shadow_count() umstellbar, damit man die Kosten im Bild ablesen kann.
var _shadow_count := Config.SHADOW_LIGHT_COUNT
var _shadow_on: Array[Light3D] = []   # Lichter, die gerade Schatten werfen
var _shadow_near: Array = []          # Arbeitsliste je Takt: [Abstand, Licht]
var _tick := 0.0
var _count := 0
var _on := 0
## Erfasste Lichter (Instanz-ID -> true): add_lights darf denselben Teilbaum mehrfach durchgehen (Editor nach jedem
## Straßen-Neubau), ohne ein Licht doppelt einzusortieren. Nur geführt, sobald add_lights einmal lief.
var _known := {}
var _track := false
var _fresh: Array[Light3D] = []   # von add_lights eben erfasst (bekommen das sanfte Ausblenden)
## ZIELFERNROHR (2026-11-25): Visier-Zustand des letzten Laufs und was dabei angefasst wurde (siehe Kopf)
var _scope_on := false
var _scope_touched := {}          # Instanz-ID -> Vector4(fade_begin, fade_length, fade_shadow, fade_enabled 0/1) von vorher
var _scope_look := Vector3.ZERO   # Blickrichtung beim letzten Lauf
var _scope_mag := -1              # Raste beim letzten Lauf
var _scope_frame := 0             # Bild des letzten Laufs
var _scope_lights: Array[Light3D] = []        # Arbeitsliste je Lauf: Kandidaten nach Abstand und Kegel
var _scope_dist := PackedFloat32Array()       # ... ihr Abstand zum Fokus
var _scope_sorted := PackedFloat32Array()     # ... sortiert (Schwelle für den Deckel)


func _init() -> void:
	name = "LightCuller"


## Alle festen Lichter unter root einsammeln (nach dem Stadtbau, vor Figuren und Verkehr aufrufen).
func collect(root: Node) -> void:
	_walk(root)
	for cell: Cell in _cells.values():
		for light in cell.lights:
			LevelOfDetail.fade_light(light)


## Lichter nachtragen, die NACH collect entstanden sind (Missionseditor auf Freiform-Karten: Laternen neuer Straßen,
## neu gebaute Häuser). Schon erfasste werden übersprungen; die Zellen der neuen Lichter entscheiden beim nächsten
## Takt neu (sonst blieben sie im Zustand „alle aus“ stehen und die neuen Lichter brennten weiter).
func add_lights(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if not _track:
		# Beim ersten Nachtragen einmal alle bisherigen merken (collect führt keine Liste – im Spiel unnötig)
		_track = true
		for cell: Cell in _cells.values():
			for light in cell.lights:
				if is_instance_valid(light):
					_known[light.get_instance_id()] = true
	_fresh.clear()
	_walk(root)
	for light in _fresh:
		LevelOfDetail.fade_light(light)
	_fresh.clear()


## Zellen im Rechteck (x/z) beim nächsten Takt neu entscheiden: abgerissene Lichter fliegen raus, Reichweiten werden
## neu gerechnet, der zwischengespeicherte Zustand (alle an / alle aus) verfällt.
func invalidate(rect: Rect2) -> void:
	var from := Vector2i(floori(rect.position.x / CELL), floori(rect.position.y / CELL))
	var to := Vector2i(floori(rect.end.x / CELL), floori(rect.end.y / CELL))
	for key: Vector2i in _cells.keys():
		if key.x < from.x or key.x > to.x or key.y < from.y or key.y > to.y:
			continue
		var cell: Cell = _cells[key]
		cell.state = -1
		cell.reach_min = INF
		cell.reach_max = 0.0
		cell.range_max = 0.0
		for i in range(cell.lights.size() - 1, -1, -1):
			var light := cell.lights[i]
			# Live-Editor: abgerissene Laternen sind bis zum Bildende noch gültig (remove_child + queue_free) –
			# invalidate läuft genau in diesem Bild, also auch sie gleich austragen
			if not is_instance_valid(light) or light.is_queued_for_deletion():
				cell.lights.remove_at(i)
				cell.reach.remove_at(i)
				cell.ranges.remove_at(i)
				_count -= 1
				continue
			cell.reach_min = minf(cell.reach_min, cell.reach[i])
			cell.reach_max = maxf(cell.reach_max, cell.reach[i])
			cell.range_max = maxf(cell.range_max, cell.ranges[i])
		if cell.lights.is_empty():
			_cells.erase(key)
	if camera != null:
		_tick = 0.0   # gleich beim nächsten Bild, nicht erst nach TICK


func _walk(node: Node) -> void:
	if (node is OmniLight3D or node is SpotLight3D) and node.visible and not node.has_meta("blink") \
			and not (_track and _known.has(node.get_instance_id())):
		var light: Light3D = node
		if not light.has_meta("underground") and (light.light_cull_mask & Config.SURFACE_LIGHT_MASK) == Config.SURFACE_LIGHT_MASK:
			light.light_cull_mask &= ~(1 << (Config.UNDERGROUND_VISUAL_LAYER - 1))
		if _track:
			_known[light.get_instance_id()] = true
			_fresh.append(light)
		var pos := light.global_position
		var key := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
		var cell: Cell = _cells.get(key)
		if cell == null:
			cell = Cell.new()
			cell.center = Vector2((key.x + 0.5) * CELL, (key.y + 0.5) * CELL)
			_cells[key] = cell
		var reach := LevelOfDetail.light_visible_distance(light)
		var light_range: float = light.omni_range if light is OmniLight3D else (light as SpotLight3D).spot_range
		cell.lights.append(light)
		cell.reach.append(reach)
		cell.ranges.append(light_range)
		cell.range_max = maxf(cell.range_max, light_range)
		cell.reach_min = minf(cell.reach_min, reach)
		cell.reach_max = maxf(cell.reach_max, reach)
		cell.state = -1   # neues Licht: die Zelle entscheidet beim nächsten Takt neu
		_count += 1
	for child in node.get_children():
		_walk(child)


## Anzahl erfasster Lichter und wie viele davon gerade an sind (für Tests).
## ZIELFERNROHR (2026-11-25): dazu Visier-Stand und Zahl der angefassten Lichter (nach dem Austritt 0).
func stats() -> Dictionary:
	return {"lights": _count, "on": _on, "shadows": _shadow_on.size(), "scope": _scope_on, "scope_touched": _scope_touched.size(),
		"scope_candidates": _scope_lights.size()}


## Obergrenze der schattenwerfenden Laternen setzen (Grafik-Panel). 0 schaltet alle wieder ab.
func set_shadow_count(value: int) -> void:
	_shadow_count = maxi(value, 0)
	if camera != null:
		update_now()


func _process(delta: float) -> void:
	if camera == null:
		return
	# ZIELFERNROHR (2026-11-25): Flanken und Zusatzläufe nur mit Visier – sonst bleibt es bei diesem einen Vergleich
	if _scope_on or ScopeState.world:
		if scope_sync() or _scope_extra():
			_tick = TICK
			return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	update_now()


## ZIELFERNROHR (2026-11-25): Flanke von ScopeState.world verarbeiten. Liefert true, wenn eine Flanke kam (dann lief update_now).
## Mehrfach im selben Bild harmlos (light_culler selbst, danach scope_world.gd).
func scope_sync() -> bool:
	if camera == null or not is_instance_valid(camera):
		return false
	var now_on := ScopeState.world and ScopeState.phase != ScopeState.OFF
	if now_on == _scope_on:
		return false
	if now_on:
		_scope_on = true
		update_now()
	else:
		_scope_restore()
	return true


## ZIELFERNROHR (2026-11-25): Zusatzlauf im Visier bei Drehung > SCOPE_TURN_DEG oder Rastwechsel, höchstens jedes SCOPE_EVERY. Bild.
func _scope_extra() -> bool:
	if not _scope_on or Engine.get_process_frames() - _scope_frame < SCOPE_EVERY:
		return false
	var look := -camera.global_transform.basis.z
	if ScopeState.mag_index == _scope_mag and look.dot(_scope_look) >= cos(deg_to_rad(SCOPE_TURN_DEG)):
		return false
	update_now()
	return true


## ZIELFERNROHR (2026-11-25): Ausblendung aller angefassten Lichter absolut zurück, dann wieder nach Iso rechnen.
func _scope_restore() -> void:
	_scope_on = false
	for id: int in _scope_touched.keys():
		var light := instance_from_id(id) as Light3D
		if light == null:
			continue   # inzwischen freigegeben (abgerissen)
		var was: Vector4 = _scope_touched[id]
		light.distance_fade_enabled = was.w > 0.5
		light.distance_fade_begin = was.x
		light.distance_fade_length = was.y
		light.distance_fade_shadow = was.z
	_scope_touched.clear()
	_scope_lights.clear()
	_scope_dist.clear()
	update_now()


## ZIELFERNROHR (2026-11-25): Lauf im Visier (siehe Kopf). Gleiche Zellen, gleiche Frustumprobe wie update_now; Abstand zum Fokus
## zählt mit, eingeschaltet wird höchstens SCOPE_LIGHT_CAP, die nächsten zum Fokus zuerst.
func _update_scope() -> void:
	var cam := Vector2(camera.global_position.x, camera.global_position.z)
	var foc := Vector2(ScopeState.focus.x, ScopeState.focus.z)
	var half_diagonal := CELL * 0.71
	_planes = camera.get_frustum() if use_frustum else []
	if not _planes.is_empty():
		var probe := camera.global_position - camera.global_transform.basis.z * 20.0
		_inside = -1.0 if _planes[2].distance_to(probe) < 0.0 else 1.0
	var cell_radius := sqrt(half_diagonal * half_diagonal + CELL_TOP * CELL_TOP * 0.25)
	_on = 0
	_shadow_near.clear()
	_scope_lights.clear()
	_scope_dist.clear()
	for cell: Cell in _cells.values():
		var d := minf(cam.distance_to(cell.center), foc.distance_to(cell.center))
		if d - half_diagonal > cell.reach_max \
				or not _in_view(Vector3(cell.center.x, CELL_TOP * 0.5, cell.center.y), cell_radius + cell.range_max):
			_set_all(cell, false)
			continue
		cell.state = 2   # einzeln entschieden: der nächste Iso-Lauf fasst die Zelle sicher wieder an
		for i in range(cell.lights.size() - 1, -1, -1):
			var light := cell.lights[i]
			if not is_instance_valid(light):
				cell.lights.remove_at(i)
				cell.reach.remove_at(i)
				cell.ranges.remove_at(i)
				continue
			if not light.is_inside_tree():
				continue
			var pos := light.global_position
			var at := Vector2(pos.x, pos.z)
			var to_focus := foc.distance_to(at)
			if minf(cam.distance_to(at), to_focus) < cell.reach[i] and _in_view(pos, cell.ranges[i]):
				_scope_lights.append(light)
				_scope_dist.append(to_focus)
			elif light.visible:
				light.visible = false
	# Deckel: Schwelle = Abstand des SCOPE_LIGHT_CAP-nächsten Kandidaten zum Fokus (native Sortierung). Alles darunter ist an;
	# vom genau gleichen Abstand nur so viele, wie bis zum Deckel fehlen.
	var limit := INF
	var ties := 0
	if _scope_lights.size() > SCOPE_LIGHT_CAP:
		_scope_sorted = _scope_dist.duplicate()
		_scope_sorted.sort()
		limit = _scope_sorted[SCOPE_LIGHT_CAP - 1]
		ties = SCOPE_LIGHT_CAP - _scope_sorted.bsearch(limit, true)
	var fade_begin := maxf(ScopeState.fade_begin - SCOPE_FADE_LENGTH, 0.0)
	var shadow_reach := Config.SHADOW_LIGHT_RANGE if _shadow_count > 0 else -1.0
	for j in _scope_lights.size():
		var light := _scope_lights[j]
		var near := _scope_dist[j] < limit
		if not near and _scope_dist[j] == limit and ties > 0:
			ties -= 1
			near = true
		if not near:
			if light.visible:
				light.visible = false
			continue
		_on += 1
		var id := light.get_instance_id()
		if not _scope_touched.has(id):
			_scope_touched[id] = Vector4(light.distance_fade_begin, light.distance_fade_length, light.distance_fade_shadow,
				1.0 if light.distance_fade_enabled else 0.0)
			light.distance_fade_enabled = true
			light.distance_fade_begin = fade_begin
			light.distance_fade_length = SCOPE_FADE_LENGTH
			light.distance_fade_shadow = fade_begin   # Laternenschatten am Ziel nicht schon ab der Kamera abschneiden
		if not light.visible:
			light.visible = true
		# Kandidaten für echte Schatten: derselbe Abstand (Kamera oder Fokus), nur Laternenkegel
		if shadow_reach > 0.0 and light is SpotLight3D:
			var pos := light.global_position
			var d := minf(cam.distance_to(Vector2(pos.x, pos.z)), _scope_dist[j])
			if d < shadow_reach:
				_shadow_near.append([d, light])
	_apply_shadows()
	_scope_look = -camera.global_transform.basis.z
	_scope_mag = ScopeState.mag_index
	_scope_frame = Engine.get_process_frames()


## Sichtbarkeit aller Zellen an die aktuelle Kameraposition anpassen.
func update_now() -> void:
	if _scope_on:   # ZIELFERNROHR (2026-11-25): im Visier eigene Rechnung (Fokus, Deckel, Ausblendung), siehe Kopf
		_update_scope()
		return
	var cam := Vector2(camera.global_position.x, camera.global_position.z)
	var half_diagonal := CELL * 0.71
	_planes = camera.get_frustum() if use_frustum else []
	if not _planes.is_empty():
		# Vorzeichen der Ebenen an einem Punkt bestimmen, der sicher im Sichtkegel liegt
		var probe := camera.global_position - camera.global_transform.basis.z * 20.0
		_inside = -1.0 if _planes[2].distance_to(probe) < 0.0 else 1.0
	var cell_radius := sqrt(half_diagonal * half_diagonal + CELL_TOP * CELL_TOP * 0.25)
	_on = 0
	var shadow_reach := Config.SHADOW_LIGHT_RANGE if _shadow_count > 0 else -1.0
	_shadow_near.clear()
	for cell: Cell in _cells.values():
		var d := cam.distance_to(cell.center)
		if d - half_diagonal > cell.reach_max:
			_set_all(cell, false)
		elif not _in_view(Vector3(cell.center.x, CELL_TOP * 0.5, cell.center.y), cell_radius + cell.range_max):
			_set_all(cell, false)
		elif d + half_diagonal < cell.reach_min and _planes.is_empty():
			_set_all(cell, true)
			_on += cell.lights.size()
		else:
			_set_mixed(cell, cam)
		# Kandidaten für echte Schatten gleich mitnehmen: nur eingeschaltete Laternen dicht an der Kamera
		if shadow_reach > 0.0 and cell.state != 0 and d < shadow_reach + CELL:
			_collect_shadow_candidates(cell, cam, shadow_reach)
	_apply_shadows()


## Laternen in Reichweite für echte Schatten sammeln. Nur SpotLight3D: Ein Omni bräuchte sechs
## Schattenseiten, ein nach unten gerichteter Laternenkegel genau eine.
func _collect_shadow_candidates(cell: Cell, cam: Vector2, reach: float) -> void:
	for light in cell.lights:
		if not (light is SpotLight3D) or not is_instance_valid(light) or not light.visible or not light.is_inside_tree():
			continue
		var pos := light.global_position
		var d := cam.distance_to(Vector2(pos.x, pos.z))
		if d < reach:
			_shadow_near.append([d, light])


## Die _shadow_count nächsten Kandidaten bekommen Schatten, alle anderen verlieren ihn wieder.
## Es wird nur die Differenz geschaltet – shadow_enabled umzulegen lässt Godot einen Platz in der
## Schattenkarte belegen bzw. freigeben, das soll nicht jeden Takt für dieselben Lichter passieren.
func _apply_shadows() -> void:
	_shadow_near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted: Array[Light3D] = []
	for i in mini(_shadow_count, _shadow_near.size()):
		wanted.append(_shadow_near[i][1])
	for light in _shadow_on:
		if is_instance_valid(light) and not wanted.has(light):
			light.shadow_enabled = false
	for light in wanted:
		if not light.shadow_enabled:
			light.shadow_bias = SHADOW_BIAS
			light.shadow_normal_bias = SHADOW_NORMAL_BIAS
			light.shadow_enabled = true
	_shadow_on = wanted


## Berührt die Kugel (center, radius + Spielraum) den Sichtkegel? Ohne use_frustum immer ja.
func _in_view(center: Vector3, radius: float) -> bool:
	for plane in _planes:
		if plane.distance_to(center) * _inside < -(radius + FRUSTUM_MARGIN):
			return false
	return true


func _set_all(cell: Cell, on: bool) -> void:
	var wanted := 1 if on else 0
	if cell.state == wanted:
		return
	cell.state = wanted
	for i in range(cell.lights.size() - 1, -1, -1):
		var light := cell.lights[i]
		if not is_instance_valid(light):
			cell.lights.remove_at(i)
			cell.reach.remove_at(i)
			cell.ranges.remove_at(i)
			continue
		light.visible = on


func _set_mixed(cell: Cell, cam: Vector2) -> void:
	cell.state = 2
	for i in range(cell.lights.size() - 1, -1, -1):
		var light := cell.lights[i]
		if not is_instance_valid(light):
			cell.lights.remove_at(i)
			cell.reach.remove_at(i)
			cell.ranges.remove_at(i)
			continue
		# Außerhalb des Baums (Editor hat den Teil gerade abgerissen): keine Weltlage – der nächste Takt räumt es
		if not light.is_inside_tree():
			continue
		var pos := light.global_position
		var on := cam.distance_to(Vector2(pos.x, pos.z)) < cell.reach[i] and _in_view(pos, cell.ranges[i])
		if light.visible != on:
			light.visible = on
		if on:
			_on += 1
