extends RefCounted
## view.gd – EINE SICHT (Multiplayer Stufe 0, 2026-11-17): Bodenausschnitt einer Kamera, wie ihn activity_manager für die
## lokale Kamera rechnet (_view_edges). Zusatzsichten (Mitspieler, Testtreiber) stehen in Views.extras(); die Simulation hält
## die Stadt in IRGENDEINER Sicht wach. Reine Daten, kein Knoten.

const View = preload("res://scripts/net/view.gd")
const Config = preload("res://scripts/config.gd")

## Multiplayer Stufe 2 (2026-11-18): Ecken eines VIEW-Pakets weiter als so viel (m, waagerecht) vom Pivot gelten als kaputt
## (activity begrenzt selbst auf VIEW_MAX 86 m) – dann das Quadrat wie ohne Ecken.
const POLY_MAX := 120.0

var player := 1
var pivot := Vector3.ZERO           # Drehpunkt der Kamera (camera_rig.position)
var zoom := 0.0                     # Kameraabstand (camera_rig.distance), UNGEDECKELT – Leser deckeln selbst
var yaw := 0.0
var poly := PackedVector2Array()    # Ecken des Bodenausschnitts (x, z)
var edges := PackedFloat32Array()   # 12 Werte wie activity_manager._view_edges: je Kante nx, nz, c (Abstand = nx·x + nz·z − c)


## Vorzeichenrichtiger Abstand (m, waagerecht) zum Ausschnitt: < 0 innen, > 0 außen; INF ohne Ausschnitt.
## Dieselbe Formel wie activity_manager.view_distance.
func distance(pos: Vector3) -> float:
	var e := edges
	if e.size() < 12:
		return INF
	return maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
		maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))


## Achsparalleler Ausschnitt (Seitenlänge 2·half) um pivot – für Testtreiber und als einfache Sicht.
static func square(p_player: int, p_pivot: Vector3, half: float, p_zoom: float) -> View:
	var v: View = View.new()
	v.player = p_player
	v.pivot = p_pivot
	v.zoom = p_zoom
	var x0 := p_pivot.x - half
	var x1 := p_pivot.x + half
	var z0 := p_pivot.z - half
	var z1 := p_pivot.z + half
	v.poly = PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
	# Außennormalen: +x, +z, −x, −z (Abstand > 0 = außerhalb dieser Kante)
	v.edges = PackedFloat32Array([1.0, 0.0, x1, 0.0, 1.0, z1, -1.0, 0.0, -x0, 0.0, -1.0, -z0])
	return v


## Multiplayer Stufe 2 (2026-11-18): Sicht aus dem VIEW-Paket eines Mitspielers. poly = seine vier Bodenecken
## (activity_manager.view_poly); Kanten genau wie activity_manager._rebuild_view (Umlaufsinn aus der Fläche, Außennormalen,
## zusammengefallene Ecke: Normale vom Pivot weg). Ohne brauchbare Ecken (nicht 4, nicht endlich, zu weit, Fläche < 1 m²):
## Quadrat mit halber Seite 40 + 0,8 · min(Zoom, ZOOM_MAX) um den Pivot.
static func from_poly(p_player: int, p_pivot: Vector3, p_zoom: float, p_yaw: float, p_poly: PackedVector2Array) -> View:
	var pivot := Vector2(p_pivot.x, p_pivot.z)
	var ok := p_poly.size() == 4
	if ok:
		for c in p_poly:
			if not c.is_finite() or c.distance_to(pivot) > POLY_MAX:
				ok = false
				break
	var area := 0.0
	if ok:
		for i in 4:
			var a := p_poly[i]
			var b := p_poly[(i + 1) % 4]
			area += a.x * b.y - b.x * a.y
		ok = absf(area) >= 1.0
	if not ok:
		var sq: View = square(p_player, p_pivot, 40.0 + 0.8 * minf(maxf(p_zoom, 0.0), Config.ZOOM_MAX), p_zoom)
		sq.yaw = p_yaw
		return sq
	var sgn := 1.0 if area > 0.0 else -1.0
	var edges := PackedFloat32Array()
	for i in 4:
		var a := p_poly[i]
		var b := p_poly[(i + 1) % 4]
		var n := Vector2(b.y - a.y, -(b.x - a.x)) * sgn
		if n.length_squared() < 0.000001:
			n = (a - pivot).normalized()   # zusammengefallene Ecke: nach außen vom Pivot weg
		else:
			n = n.normalized()
		edges.append(n.x)
		edges.append(n.y)
		edges.append(n.dot(a))
	var v: View = View.new()
	v.player = p_player
	v.pivot = p_pivot
	v.zoom = p_zoom
	v.yaw = p_yaw
	v.poly = p_poly.duplicate()
	v.edges = edges
	return v
