extends RefCounted
## views.gd – SICHTEN DER SIMULATION (Multiplayer Stufe 0, 2026-11-17). Bis Stufe 0 war die eine Kamera Teil der Simulation
## (activity_manager: wach im Bildausschnitt, Wagen um den Pivot, Nachrücker, Stadtleben, Drohnen, Spinnen …). Jetzt gibt es
## die LOKALE Sicht (camera_rig, Kanten schreibt activity_manager in local_edges) plus eine Liste von ZUSATZSICHTEN
## (Stufe 0: Testtreiber; Stufe 2: die Kameras der Mitspieler).
## Regel für die Leser (VERTRAG 3, SICHT): Der lokale Zweig bleibt Zeichen für Zeichen, wie er ist; dahinter
## `if Views.extra_count() > 0:` ein Zusatzterm. Alle extra_*-Fragen kehren ohne Zusatzsicht SOFORT zurück (false / INF) –
## keine Schleife, keine Allokation. Ohne Zusatzsicht rechnet also alles exakt wie vorher.
## Rein statisch; keine Knoten in statischen Feldern (das Rig nur als WeakRef, Exit-139-Falle).

const Config = preload("res://scripts/config.gd")

## Kanten des lokalen Bildausschnitts – activity_manager schreibt sie GLEICHZEITIG mit _view_edges (setzen UND leeren)
static var local_edges := PackedFloat32Array()
static var _rig: WeakRef = null
static var _extras: Array = []       # View-Objekte (RefCounted)


## camera_rig der lokalen Sicht (activity_manager.setup)
static func set_local_rig(rig: Node) -> void:
	_rig = weakref(rig) if rig != null else null


## Pivot der lokalen Kamera, LIVE (INF ohne Rig)
static func local_pivot() -> Vector3:
	var rig := _local_rig()
	return rig.position if rig != null else Vector3.INF


## Zoom (Kameraabstand) der lokalen Kamera, LIVE (0 ohne Rig)
static func local_zoom() -> float:
	var rig := _local_rig()
	if rig == null:
		return 0.0
	var d: Variant = rig.get("distance")
	return float(d) if d != null else 0.0


static func _local_rig() -> Node3D:
	if _rig == null:
		return null
	var rig: Variant = _rig.get_ref()
	if rig == null or not is_instance_valid(rig):
		return null
	return rig as Node3D


## Zusatzsichten setzen (ersetzt die Liste; Einträge: View-Objekte)
static func set_extra_views(list: Array) -> void:
	_extras.clear()
	for v in list:
		if v != null:
			_extras.append(v)


static func clear_extra() -> void:
	_extras.clear()


static func extra_count() -> int:
	return _extras.size()


## NUR LESEN
static func extras() -> Array:
	return _extras


## Kleinster Abstand zu einer Zusatzsicht (Formel wie activity_manager.view_distance); INF ohne Zusatzsicht
static func extra_view_distance(pos: Vector3) -> float:
	if _extras.is_empty():
		return INF
	var best := INF
	for v in _extras:
		best = minf(best, v.distance(pos))
	return best


## Liegt pos in einer Zusatzsicht (erweitert um margin)?
static func in_extra_view(pos: Vector3, margin := 0.0) -> bool:
	if _extras.is_empty():
		return false
	for v in _extras:
		if v.distance(pos) <= margin:
			return true
	return false


## In IRGENDEINER Sicht: lokaler Ausschnitt (dieselbe Formel wie activity_manager.in_view) oder eine Zusatzsicht
static func in_any_view(pos: Vector3, margin := 0.0) -> bool:
	var e := local_edges
	if e.size() >= 12:
		var d := maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
			maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))
		if d <= margin:
			return true
	if _extras.is_empty():
		return false
	return in_extra_view(pos, margin)


## Kleinster Rand zu einem Zusatz-Pivot: |pos − pivot| (waagerecht) − (base + per_zoom · Zoom) − extra, Zoom bei clamp_zoom
## auf Config.ZOOM_MAX gedeckelt (activity.camera_radius) bzw. ungedeckelt (police_drones, lookouts, player_hq_site, spiders).
## < 0 = innerhalb. INF ohne Zusatzsicht.
static func extra_pivot_margin(pos: Vector3, base: float, per_zoom: float, extra := 0.0, clamp_zoom := true) -> float:
	if _extras.is_empty():
		return INF
	var best := INF
	for v in _extras:
		var p: Vector3 = v.pivot
		var z: float = v.zoom
		if clamp_zoom:
			z = minf(z, Config.ZOOM_MAX)
		best = minf(best, Vector2(pos.x - p.x, pos.z - p.z).length() - (base + per_zoom * z) - extra)
	return best


## Liegt pos höchstens r (waagerecht) von einem Zusatz-Pivot?
static func near_extra_pivot(pos: Vector3, r: float) -> bool:
	if _extras.is_empty():
		return false
	var r2 := r * r
	for v in _extras:
		var p: Vector3 = v.pivot
		if Vector2(pos.x - p.x, pos.z - p.z).length_squared() <= r2:
			return true
	return false


## Waagerechter Abstand zum nächsten Zusatz-Pivot; INF ohne Zusatzsicht
static func extra_pivot_dist(pos: Vector3) -> float:
	if _extras.is_empty():
		return INF
	var best := INF
	for v in _extras:
		var p: Vector3 = v.pivot
		best = minf(best, Vector2(pos.x - p.x, pos.z - p.z).length())
	return best


## Nächster Zusatz-Pivot (waagerecht gemessen); INF ohne Zusatzsicht
static func nearest_extra_pivot(pos: Vector3) -> Vector3:
	if _extras.is_empty():
		return Vector3.INF
	var best := INF
	var out := Vector3.INF
	for v in _extras:
		var p: Vector3 = v.pivot
		var d := Vector2(pos.x - p.x, pos.z - p.z).length_squared()
		if d < best:
			best = d
			out = p
	return out
