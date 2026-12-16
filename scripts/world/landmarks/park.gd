extends RefCounted
## park.gd – Wahrzeichen ZENTRALPARK (2x2-Superblock, keine Zentrale): die eine große grüne Fläche der Stadt, ruhig,
## grün und warm gegen das kalte Neon ringsum. Von weitem erkennt man ihn am Muster: abgerundeter Rasen, heller
## Rundweg mit warmen Lichtpunkten, runder Teich mit türkisem Beckenlicht und Holo-Brunnen in der Mitte, zwei große
## rote Torii mit Neonkontur an den Eingängen (+X und +Z, also zur Kamera hin), rosa Kirschbaum-Alleen dahinter und
## ganz hinten (-X/-Z) ein Teepavillon mit geschwungenem blauem Zeltdach, orange nachgezeichneten Graten, leuchtender
## Dachlaterne und einem dünnen grünen Lichtfaden in den Himmel. Aus der Nähe: Koi und Seerosen im Teich (Shader
## landmark_park_water), Wasserkranz, Glühwürmchen, Steinlaternen, Bänke, Blütenblätter unter den Kirschen.
##
## Aufbau: Rasen, Wege, Dach, Teichrand und Blätter sind frei erzeugte Flächen (Shape -> ein ArrayMesh je Material);
## Steinlaternen, Bänke, Felsen, Balken und alle Leuchtteile werden aus Quadern zu EINEM Mesh je Material verschmolzen
## (Merger) – so bleibt der Park trotz vieler Einzelteile bei wenigen Draw Calls. Die Bäume sind genau wie in
## BlockBuilder._build_planter gebaut (StaticBody "Planter" in der Gruppe "trees": Kübel, Leuchtkante, Stamm, Krone),
## damit sie umgeschossen werden und abbrennen können; eine zweite Kronenkugel hängt an der ersten und fällt mit.
## Fest (Kollision, NavMesh) sind nur Bäume, Teich, Torii-Pfosten und Pavillon-Pfosten – alles andere bleibt begehbar.
## Rasen, Wege, Laub und Lack leuchten ganz schwach selbst: Der Park hat kaum Lichter (Budget 10), und ohne das
## verschluckt die dunkle Palette das Grün. Lichter: 6 Laternen + Pavillon + Holo (Omni), 2 Strahler unter den Torii.
## Rasen und Wege zeichnen eigene Shader in Weltkoordinaten: lawn_surface (Mähstreifen, Grasflecken, Trampelsäume an
## den Wegen, Pfützenlinsen; dasselbe Material liegt auf Rasen UND Hügeln, das Muster läuft nahtlos über die Kuppen)
## und park_path (Kiesplatten mit Fugen und Pfützen). Die Fabriken lawn_material/path_material nutzt auch
## block_builder für Grünanlagen und Dachgärten – derselbe Rasen in der ganzen Stadt.

const GrassSprites = preload("res://scripts/world/grass_sprites.gd")
const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
## Teich-Register (Water.add_pond): Hierher werfen Agenten Leichen, die versinken sollen (corpse_haul.gd)
const Water = preload("res://scripts/effects/water.gd")
const WATER_SHADER := preload("res://shaders/landmark_park_water.gdshader")
const LAWN_SHADER := preload("res://shaders/lawn_surface.gdshader")
const PATH_SHADER := preload("res://shaders/park_path.gdshader")

const WARM := Color(1.0, 0.66, 0.3)          # Laternenlicht
const EMBER := Color(1.0, 0.4, 0.12)         # Neonkontur an Torii und Dachtraufe
const POOL := Color(0.25, 0.95, 0.85)        # Beckenbeleuchtung
const LEAF_EDGE := Color(0.1, 1.0, 0.35)     # Leuchtkante der Baumkübel
const LACQUER := Color(0.74, 0.1, 0.06)      # roter Lack der Torii

## Leuchtstärken bewusst moderat: Deutlich heller brennt der Tonemapper warme Farben zu Weiß aus, und die Palette
## macht daraus ein kaltes Hellgrau – Laternen und Neonkonturen sollen aber orange bleiben.
const WARM_GLOW := 2.0
const EMBER_GLOW := 2.2

const ROOF_POINTS_PER_SIDE := 6
const LAWN_Y := 0.05
const PATH_Y := 0.11

## Baumformen: Stammradius, Stammhöhe, Kronenradius, Kronenhöhe
const TREE_SMALL := [0.13, 1.8, 1.05, 1.7]
const TREE_NORMAL := [0.15, 2.2, 1.3, 2.0]
const TREE_LARGE := [0.22, 3.2, 1.9, 3.0]
const TREE_SAKURA := [0.17, 2.3, 1.6, 2.1]


## Frei erzeugte Flächen (Rasen, Wege, Dach, Teichrand): flach schattierte Dreiecke, ein Mesh pro Material.
## Die Vorderseite jedes Dreiecks zeigt von "inside" weg – so stimmt der Umlaufsinn ohne Nachdenken
## (Godot: Vorderseite im Uhrzeigersinn, die Rechte-Hand-Normale zeigt dann nach hinten).
class Shape:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var inside := Vector3(0.0, -1000.0, 0.0)

	func triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 0.0000001:
			return
		normal = normal.normalized()
		var outward := (a + b + c) / 3.0 - inside
		if normal.dot(outward) > 0.0:
			vertices.append_array(PackedVector3Array([a, c, b]))
		else:
			vertices.append_array(PackedVector3Array([a, b, c]))
			normal = -normal
		normals.append_array(PackedVector3Array([normal, normal, normal]))

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		triangle(a, b, c)
		triangle(a, c, d)

	## Hüllfläche zwischen geschlossenen Ringen mit gleich vielen Punkten.
	func loft(rings: Array) -> void:
		for r: int in rings.size() - 1:
			var lower: PackedVector3Array = rings[r]
			var upper: PackedVector3Array = rings[r + 1]
			var count := lower.size()
			for i: int in count:
				var j := (i + 1) % count
				quad(lower[i], lower[j], upper[j], upper[i])

	## Rotationskörper um die Y-Achse aus einem Profil (x = Radius, y = Höhe). core = Mitte des Querschnitts
	## (Radius, Höhe): Die Flächen zeigen von dort weg – so stimmen auch Innenwand und Oberseite eines Rings.
	func lathe(profile: PackedVector2Array, segments: int, core: Vector2) -> void:
		for s: int in segments:
			var a0 := TAU * float(s) / segments
			var a1 := TAU * float(s + 1) / segments
			var mid := (a0 + a1) / 2.0
			inside = Vector3(cos(mid) * core.x, core.y, sin(mid) * core.x)
			for p: int in profile.size() - 1:
				quad(_polar(profile[p], a0), _polar(profile[p], a1), _polar(profile[p + 1], a1), _polar(profile[p + 1], a0))

	static func _polar(point: Vector2, angle: float) -> Vector3:
		return Vector3(cos(angle) * point.x, point.y, sin(angle) * point.x)

	## Flaches Band entlang einer Linie (Weg) auf Höhe y.
	func ribbon(points: PackedVector2Array, width: float, y: float) -> void:
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		for i: int in points.size():
			var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var side := Vector2(-dir.y, dir.x) * width / 2.0
			left.append(Vector3(points[i].x + side.x, y, points[i].y + side.y))
			right.append(Vector3(points[i].x - side.x, y, points[i].y - side.y))
		for i: int in points.size() - 1:
			quad(left[i], right[i], right[i + 1], left[i + 1])

	## Flacher Kreisring (Platz um den Teich, Rundweg).
	func annulus(inner: float, outer: float, y: float, segments: int) -> void:
		for s: int in segments:
			var a0 := TAU * float(s) / segments
			var a1 := TAU * float(s + 1) / segments
			quad(_polar(Vector2(inner, y), a0), _polar(Vector2(outer, y), a0), _polar(Vector2(outer, y), a1), _polar(Vector2(inner, y), a1))

	## Quadrat mit runden Ecken (Rasen), als Fächer um die Mitte.
	func rounded_square(half: float, radius: float, y: float) -> void:
		var outline := PackedVector3Array()
		for corner: int in 4:
			var start := corner * PI / 2.0
			var mid := start + PI / 4.0
			var pivot := Vector2(signf(cos(mid)), signf(sin(mid))) * (half - radius)
			for step: int in 9:
				var angle := start + PI / 2.0 * float(step) / 8.0
				outline.append(Vector3(pivot.x + cos(angle) * radius, y, pivot.y + sin(angle) * radius))
		for i: int in outline.size():
			triangle(Vector3(0.0, y, 0.0), outline[i], outline[(i + 1) % outline.size()])

	## Flache Scheibe mit Kerbe (Seerosenblatt).
	func pad(pos: Vector2, radius: float, y: float, turn: float) -> void:
		for s: int in 7:
			var a0 := turn + TAU * float(s) / 8.0
			var a1 := turn + TAU * float(s + 1) / 8.0
			triangle(Vector3(pos.x, y, pos.y), Vector3(pos.x + cos(a0) * radius, y, pos.y + sin(a0) * radius),
				Vector3(pos.x + cos(a1) * radius, y, pos.y + sin(a1) * radius))

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Verschmilzt viele Grundkörper (Quader, Zylinder, Kugeln) zu EINEM Mesh – ein Draw Call pro Material statt
## einem pro Latte. Die Quell-Meshes werden nur gelesen, nicht verändert.
class Merger:
	var _tool := SurfaceTool.new()

	func _init() -> void:
		_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add(mesh: Mesh, xform: Transform3D) -> void:
		_tool.append_from(mesh, 0, xform)

	## Quader: yaw = Drehung um die Senkrechte, roll = Neigung um die eigene Z-Achse (geschwungene Balken).
	func box(size: Vector3, pos: Vector3, yaw := 0.0, roll := 0.0) -> void:
		add(MeshFactory.box(size), Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll), pos))

	## Dünner Stab von a nach b (Gratlinien auf dem Dach).
	func beam(a: Vector3, b: Vector3, thickness: float) -> void:
		var dir := b - a
		var up := Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.RIGHT
		add(MeshFactory.box(Vector3(thickness, thickness, 1.0)),
			Transform3D(Basis.looking_at(dir, up).scaled_local(Vector3(1.0, 1.0, dir.length())), (a + b) / 2.0))

	func commit() -> ArrayMesh:
		return _tool.commit()

	## Zweite Oberfläche an ein bereits fertiges Mesh anhängen. EIN Mesh mit ZWEI Oberflächen ist der Weg, ein
	## Möbelstück aus zwei Materialien in ein MultiMesh zu bekommen (Steinlaterne: Stein + Lichtkammer, Bank:
	## Holz + türkiser Streifen) – ein MultiMesh trägt nur ein Mesh, aber jedes Mesh mehrere Oberflächen.
	func commit_into(mesh: ArrayMesh) -> ArrayMesh:
		return _tool.commit(mesh)


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var k := lot / 53.0   # der Entwurf ist für 53 m gezeichnet; andere Platzgrößen skalieren die Lage, nicht die Teile
	var park := LandmarkKit.group(parent, "Zentralpark", center)

	# Sammel-Meshes: alles aus Stein, aus dunklem Holz, alles warm und alles türkis Leuchtende (lokal zur Parkmitte)
	var stone := Merger.new()
	var wood := Merger.new()
	var glow := Merger.new()
	var cool := Merger.new()
	var ember := _emissive(EMBER, EMBER_GLOW)   # Neonkontur der Torii und der Pavillondächer
	var lacquer := _lacquer_material()          # roter Lack: Torii und Pavillonpfosten
	# Die vier Materialien der Sammel-Meshes einmal anlegen: die Möblierung liegt seit der Zerstörbarkeit in
	# eigenen MultiMeshes (siehe _build_furniture) und braucht dieselben vier – _emissive() legt sonst je Aufruf
	# ein zweites, gleich aussehendes Material an, und der Renderer fasst dann nichts mehr zusammen.
	var stone_mat := mats.make(Color(0.36, 0.37, 0.42), 0.85, 0.0)
	var wood_mat := mats.make(Color(0.13, 0.085, 0.06), 0.7, 0.0)
	var warm_mat := _emissive(WARM, WARM_GLOW)
	var cool_mat := _emissive(POOL, 2.4)

	_build_ground(park, mats, k, glow, center)
	_build_pond(ctx, buildings, parent, park, center, mats, stone, cool)
	_build_gates(buildings, parent, center, mats, k, lacquer, ember)
	_build_pavilion(parent, park, center, mats, k, wood, glow, lacquer, ember)
	_build_furniture(park, k, stone_mat, wood_mat, warm_mat, cool_mat)
	_build_trees(ctx, parent, park, center, mats, k)
	_build_life(park, mats, k)

	LandmarkKit.deco(park, stone.commit(), stone_mat, Vector3.ZERO)
	LandmarkKit.deco(park, wood.commit(), wood_mat, Vector3.ZERO)
	LandmarkKit.deco(park, glow.commit(), warm_mat, Vector3.ZERO, false)
	LandmarkKit.deco(park, cool.commit(), cool_mat, Vector3.ZERO, false)

	# Schmaler grüner Lichtfaden aus der Dachspitze des Pavillons: zeigt den Park auch hinter Hochhäusern an und
	# verdeckt nichts, weil der Pavillon ganz hinten steht
	LandmarkKit.sky_beam(parent, Color(0.4, 1.0, 0.6), center + Vector3(-18.5 * k, 11.0, -18.5 * k), 34.0, 0.3, 2.2, 0.35)
	return {"hq_body": null, "label_height": 13.0}


# ==============================================================================
#  BODEN: Rasen, Hügel, Wege, Lichtpunkte
# ==============================================================================

static func _build_ground(park: Node3D, mats: MaterialLibrary, k: float, glow: Merger, center: Vector3) -> void:
	var lawn := Shape.new()
	lawn.rounded_square(26.0 * k, 7.0 * k, LAWN_Y)
	# Rasen-Shader (lawn_surface.gdshader): Weltprojektion um die Parkmitte, Rand-SDF wie das Fächer-Mesh (26 k, Ecken
	# 7 k), Wegenetz 1 für die braunen Trampelsäume entlang aller Wege. Ein privates Material, nicht aus dem Cache.
	var lawn_mat := lawn_material(mats, 0.8, 1, Vector2(center.x, center.z), 26.0 * k, 7.0 * k, k)
	LandmarkKit.deco(park, lawn.commit(), lawn_mat, Vector3.ZERO, false)
	# GRASBÜSCHEL (grass_sprites.gd) auf dem Rasen – nicht auf Wegen, Teichplatz, Hügeln und dem Pavillondeck
	GrassSprites.scatter(park, Vector2.ZERO, Vector2(26.0 * k, 26.0 * k), LAWN_Y,
		func(x: float, z: float) -> bool: return _grass_here(Vector2(x, z), k), Vector2(center.x, center.z))
	# Lauftempo (ground_surface.gd): wo Grasbüschel wachsen, ist Rasen – Wege, Teichplatz und Deck bleiben Belag
	# (geladen statt preload: surface_paint.gd lädt park.gd vor – ein preload hier wäre ein Kreis)
	var ground_surface: Script = load("res://scripts/world/ground_surface.gd")
	ground_surface.mark_rect(Vector2(center.x, center.z), Vector2(26.0 * k, 26.0 * k), ground_surface.GRASS,
		func(x: float, z: float) -> bool: return _grass_here(Vector2(x - center.x, z - center.z), k))

	# Sanfte Hügel unter den Hainen (flache Ellipsoide, halb im Boden) – der Rasen ist keine Tischplatte.
	# DASSELBE Material wie der Rasen: Flecken und Streifen laufen über die Kuppen weiter (Weltprojektion), Flanken
	# und Kuppen schattiert der Shader aus Normale und Höhe über dem Kugelursprung – kein Materialbruch am Fuß.
	var mound_material := lawn_mat
	for side: float in [-1.0, 1.0]:
		var long_mound := LandmarkKit.deco(park, MeshFactory.sphere(3.0, 0.9), mound_material,
			Vector3(-9.7 * side * k, LAWN_Y, 9.7 * side * k), false)
		long_mound.rotation.y = -PI / 4.0
		long_mound.scale = Vector3(1.7, 1.0, 0.8)
	for corner: Vector2 in [Vector2(20.8, 20.8), Vector2(20.8, -20.8), Vector2(-20.8, 20.8)]:
		LandmarkKit.deco(park, MeshFactory.sphere(4.2, 1.0), mound_material, Vector3(corner.x * k, LAWN_Y, corner.y * k), false)

	# Wege: Platz um den Teich, Rundweg, zwei gerade Achsen von den Torii, Diagonale zum Pavillon und zwei
	# geschwungene Ausgänge nach hinten. Überlappungen liegen auf gleicher Höhe im selben Mesh (gleiche Farbe).
	var paths := Shape.new()
	paths.annulus(6.3, 10.5 * k, PATH_Y, 48)
	paths.annulus(17.3 * k, 19.7 * k, PATH_Y, 64)
	paths.ribbon(PackedVector2Array([Vector2(10.2, 0.0) * k, Vector2(26.4, 0.0) * k]), 3.8, PATH_Y)
	paths.ribbon(PackedVector2Array([Vector2(0.0, 10.2) * k, Vector2(0.0, 26.4) * k]), 3.8, PATH_Y)
	paths.ribbon(PackedVector2Array([Vector2(-7.2, -7.2) * k, Vector2(-15.0, -15.0) * k]), 3.2, PATH_Y)
	paths.ribbon(_bezier(Vector2(-10.2, 0.0) * k, Vector2(-16.0, 0.0) * k, Vector2(-19.0, 4.0) * k, Vector2(-26.4, 4.0) * k), 2.8, PATH_Y)
	paths.ribbon(_bezier(Vector2(0.0, -10.2) * k, Vector2(0.0, -16.0) * k, Vector2(4.0, -19.0) * k, Vector2(4.0, -26.4) * k), 2.8, PATH_Y)
	LandmarkKit.deco(park, paths.commit(), path_material(mats), Vector3.ZERO, false)

	# Warme Lichtpunkte im Boden: beidseits des Rundwegs und der beiden Achsen – das Muster liest man von weitem
	var marker := Vector3(0.36, 0.04, 0.36)
	for i: int in 48:
		var angle := TAU * float(i) / 48.0
		for radius: float in [17.0, 20.0]:
			var pos := Vector2(cos(angle), sin(angle)) * radius * k
			var on_axis := (pos.x > 0.0 and absf(pos.y) < 2.6) or (pos.y > 0.0 and absf(pos.x) < 2.6)
			if not on_axis:
				glow.box(marker, Vector3(pos.x, PATH_Y + 0.01, pos.y))
	var along := 11.6
	while along < 26.0:
		if along < 16.6 or along > 20.4:
			for side: float in [-1.0, 1.0]:
				glow.box(marker, Vector3(along * k, PATH_Y + 0.01, side * 2.15))
				glow.box(marker, Vector3(side * 2.15, PATH_Y + 0.01, along * k))
		along += 2.0


## Wächst an q (lokal zur Parkmitte) ein Grasbüschel? Dieselbe Lage der Wege wie im Rasen-Shader (lawn_surface,
## path_layout 1) samt Trampelsaum, dazu Rasenrand, Teichplatz, die fünf Hügel und das Pavillondeck.
static func _grass_here(q: Vector2, k: float) -> bool:
	var e := q.abs() - Vector2(19.0 * k, 19.0 * k)
	var d_edge := Vector2(maxf(e.x, 0.0), maxf(e.y, 0.0)).length() + minf(maxf(e.x, e.y), 0.0) - 7.0 * k
	if d_edge > -0.6:
		return false
	var r := q.length()
	if r < 10.5 * k + 1.0 or absf(r - 18.5 * k) < 1.2 * k + 1.0:
		return false
	var pad := 1.0   # Trampelsaum neben dem Weg
	if absf(q.y) < 1.9 + pad and q.x > 10.0 * k and q.x < 26.6 * k:
		return false
	if absf(q.x) < 1.9 + pad and q.y > 10.0 * k and q.y < 26.6 * k:
		return false
	for seg: Array in [[Vector2(-7.2, -7.2), Vector2(-15.0, -15.0), 1.6], [Vector2(-10.2, 0.0), Vector2(-17.0, 1.2), 1.4],
			[Vector2(-17.0, 1.2), Vector2(-26.4, 4.0), 1.4], [Vector2(0.0, -10.2), Vector2(1.2, -17.0), 1.4],
			[Vector2(1.2, -17.0), Vector2(4.0, -26.4), 1.4]]:
		var a: Vector2 = seg[0] * k
		var b: Vector2 = seg[1] * k
		var closest := Geometry2D.get_closest_point_to_segment(q, a, b)
		if q.distance_to(closest) < float(seg[2]) + pad:
			return false
	# Hügel: zwei lange (gedreht, 3 m Kugel x 1,7 / 0,8) und drei runde in den Ecken
	for side: float in [-1.0, 1.0]:
		var d := (q - Vector2(-9.7 * side * k, 9.7 * side * k)).rotated(-PI / 4.0)
		if (d.x / 5.4) * (d.x / 5.4) + (d.y / 2.7) * (d.y / 2.7) < 1.0:
			return false
	for corner: Vector2 in [Vector2(20.8, 20.8), Vector2(20.8, -20.8), Vector2(-20.8, 20.8)]:
		if q.distance_to(corner * k) < 4.5:
			return false
	var deck := (q - Vector2(-18.5 * k, -18.5 * k)).abs()
	return deck.x > 4.2 or deck.y > 4.2


static func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in 15:
		points.append(p0.bezier_interpolate(p1, p2, p3, float(i) / 14.0))
	return points


## Rasenmaterial (shaders/lawn_surface.gdshader) – für den Zentralpark, jede Grünanlage (block_builder._build_green)
## und jeden Dachgarten (block_builder._hof_dachgarten). Legt IMMER ein neues, privates ShaderMaterial an (kein Cache;
## die Materialien aus materials.make bleiben unberührt) – der Aufrufer darf es teilen, etwa Rasen und Hügel des Parks.
##   glow          Eigenleuchten × Albedo (Park 0.8, Grünanlage 0.55, Dachgarten 0.45; Fläche bleibt unter 0.6 Emission)
##   layout        0 = nur Rasen, 1 = Wegenetz des Parks (Trampelsäume), 2 = Wegekreuz (der Shader zeichnet den Weg mit)
##   center_xz     Weltmitte der Fläche; from_instance = true nimmt stattdessen den Mesh-Ursprung (Box-Rasen: Ursprung =
##                 Mitte), dann kann ein Material über viele Blöcke geteilt werden
##   half_extent   halbe Kante, corner_radius Eckrundung (Rand-SDF), k = Park-Maßstab lot/53 (Lage der Wege)
##   patch_scale / stripe_pitch / stripe_contrast  Grasflecken-Zelle, Mähbahn-Breite und -Aufhellung
## Wetter: hängt sich weich an MaterialLibrary.register_weather (Paket roof-plates). Gibt es die Registry (noch) nicht,
## bleibt wetness auf der Shader-Vorgabe 0.6 – die Straße folgt dann dem Wetter, der Rasen nicht; nichts bricht.
## mats bleibt bewusst untypisiert: Ein typisierter MaterialLibrary-Parameter ließe den Analyzer über register_weather
## stolpern, solange die Methode dort fehlt. Die Fabrik zieht keinen Wurf aus dem Stadt-RNG.
static func lawn_material(mats, glow: float, layout: int, center_xz: Vector2, half_extent: float, corner_radius: float,
		k: float, patch_scale := 3.8, stripe_pitch := 1.8, cross_half := 1.1, stripe_contrast := 0.15,
		from_instance := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LAWN_SHADER
	mat.set_shader_parameter("self_glow", glow)
	mat.set_shader_parameter("path_layout", layout)
	mat.set_shader_parameter("center_from_instance", from_instance)
	mat.set_shader_parameter("center_xz", center_xz)
	mat.set_shader_parameter("half_extent", half_extent)
	mat.set_shader_parameter("corner_radius", corner_radius)
	mat.set_shader_parameter("park_scale", k)
	mat.set_shader_parameter("patch_scale", patch_scale)
	mat.set_shader_parameter("stripe_pitch", stripe_pitch)
	mat.set_shader_parameter("stripe_contrast", stripe_contrast)
	mat.set_shader_parameter("cross_half", cross_half)
	_register_weather(mats, mat)
	return mat


## Wegmaterial des Parks (shaders/park_path.gdshader): Kiesplatten 0,9 m mit Fugen, Pfützen und schwachem
## Eigenleuchten, alles aus der Weltposition – die überlappenden Wegteile bleiben so pixelgleich. Privat, kein Cache.
static func path_material(mats) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PATH_SHADER
	_register_weather(mats, mat)
	return mat


## Wetter-Registry (MaterialLibrary.register_weather, Paket roof-plates) nur hinter has_method ansprechen: Fehlt sie,
## bleibt die Nässe des Materials statisch auf der Shader-Vorgabe, und nichts bricht.
static func _register_weather(mats, mat: ShaderMaterial) -> void:
	if mats != null and mats.has_method("register_weather"):
		mats.register_weather(mat)


# ==============================================================================
#  TEICH mit Holo-Brunnen
# ==============================================================================

static func _build_pond(ctx, buildings, parent: Node3D, park: Node3D, center: Vector3, mats: MaterialLibrary, stone: Merger,
		cool: Merger) -> void:
	var rim_material := mats.make(Color(0.56, 0.56, 0.63), 0.85, 0.0)
	# fester Kern (Kollision + NavMesh), unsichtbar unter Rand und Wasser
	LandmarkKit.solid_cylinder(parent, "ParkPond", center, 6.2, 0.36, rim_material)

	# Steinrand als Ring: außen leicht geböscht, oben breit, innen senkrecht bis unter die Wasserfläche
	var rim := Shape.new()
	rim.lathe(PackedVector2Array([Vector2(6.6, 0.0), Vector2(6.5, 0.55), Vector2(6.35, 0.7), Vector2(5.7, 0.7), Vector2(5.7, 0.2)]),
		48, Vector2(6.1, 0.2))
	LandmarkKit.deco(park, rim.commit(), rim_material, Vector3.ZERO)

	# türkises Lichtband innen am Rand, knapp über dem Wasser
	for s: int in 48:
		var around := TAU * (float(s) + 0.5) / 48.0
		cool.box(Vector3(0.78, 0.2, 0.05), Vector3(cos(around) * 5.66, 0.53, sin(around) * 5.66), PI / 2.0 - around)

	var water := ShaderMaterial.new()
	water.shader = WATER_SHADER
	water.set_shader_parameter("glint_color", POOL)
	LandmarkKit.deco(park, MeshFactory.cylinder(5.75, 0.04), water, Vector3(0.0, 0.38, 0.0), false)
	# Für geworfene Leichen (corpse_haul.gd, Nutzerwunsch 2026-10-12: „Zum Beispiel kann ich die Leichen ins Wasser
	# schmeißen.“): Der Teich ist keine Begehfläche (fester Kern 0,36 m, Rand 0,7 m) und steht darum nicht in Water.areas –
	# eingetragen als Teich mit seinem Spiegel. Radius knapp innerhalb des Randes (5,7), die Felsinsel (oben 1,25, unten 1,9)
	# bleibt trocken: Wer dort landet, liegt auf dem Stein.
	Water.add_pond(center, 5.6, center.y + 0.38, 1.4)

	# Felsinsel (achteckiger Kegelstumpf) trägt den Holo-Projektor; ein paar Findlinge im Wasser
	var island := CylinderMesh.new()
	island.top_radius = 1.25
	island.bottom_radius = 1.9
	island.height = 0.7
	island.radial_segments = 8
	island.rings = 1
	stone.add(island, Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.0, 0.55, 0.0)))
	var rock := SphereMesh.new()
	rock.radius = 0.5
	rock.height = 1.0
	rock.radial_segments = 8
	rock.rings = 4
	for entry: Array in [[3.9, 200.0, Vector3(1.6, 0.9, 1.2)], [4.6, 219.0, Vector3(0.9, 0.6, 0.8)], [4.3, 330.0, Vector3(1.4, 0.8, 1.0)],
			[3.5, 85.0, Vector3(1.1, 0.6, 0.9)], [4.7, 100.0, Vector3(0.7, 0.5, 0.6)]]:
		var distance: float = entry[0]
		var angle := deg_to_rad(entry[1])
		var rock_size: Vector3 = entry[2]
		var rock_basis := Basis(Vector3.UP, angle * 1.7).scaled(rock_size)
		stone.add(rock, Transform3D(rock_basis, Vector3(cos(angle) * distance, 0.42, sin(angle) * distance)))

	# Seerosen: gekerbte Blätter (ein Mesh) mit rosa Blüten (ein Mesh), außerhalb des Wasserkranzes
	var rng: RandomNumberGenerator = ctx.rng
	var pads := Shape.new()
	var lotus := Merger.new()
	for i: int in 11:
		var angle := rng.randf() * TAU
		var spot := Vector2(cos(angle), sin(angle)) * rng.randf_range(3.2, 5.0)
		pads.pad(spot, rng.randf_range(0.32, 0.55), 0.415, rng.randf() * TAU)
		if i % 2 == 0:
			lotus.box(Vector3(0.2, 0.16, 0.2), Vector3(spot.x, 0.5, spot.y), PI / 4.0)
	LandmarkKit.deco(park, pads.commit(), _soft_glow_material(Color(0.1, 0.55, 0.22), 0.7, 0.4), Vector3.ZERO, false)
	LandmarkKit.deco(park, lotus.commit(), _emissive(Color(1.0, 0.45, 0.75), 1.6), Vector3.ZERO, false)

	# Der Projektor würfelt seine Farbe aus der Palette des Viertels. Für den Park gilt kurz eine eigene Palette:
	# Sein Brunnen ist immer türkis – ein Wahrzeichen soll überall in der Stadt gleich aussehen.
	var district: Dictionary = ctx.district
	ctx.district = {"neon": [POOL, Color(0.35, 0.8, 1.0)]}
	buildings.ads.holo_projector(parent, center + Vector3(0.0, 0.9, 0.0), 7.0, 2.6, true)
	ctx.district = district

	# Dunst über dem Wasser fängt Holo- und Beckenlicht ein
	var haze_material := FogMaterial.new()
	haze_material.density = 0.1
	haze_material.albedo = Color(0.7, 0.9, 0.95)
	haze_material.height_falloff = 0.5
	var haze := FogVolume.new()
	haze.name = "PondHaze"
	haze.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	haze.size = Vector3(15.0, 3.5, 15.0)
	haze.position = Vector3(0.0, 1.6, 0.0)
	haze.material = haze_material
	park.add_child(haze)


# ==============================================================================
#  TORII an den Eingängen +X und +Z
# ==============================================================================

## Anstieg der geschwungenen Querbalken zu den Enden hin.
static func _beam_rise(x: float) -> float:
	return 0.75 * pow(absf(x) / 5.6, 2.4)


static func _beam_slope(x: float) -> float:
	return signf(x) * 0.75 * 2.4 / 5.6 * pow(absf(x) / 5.6, 1.4)


## Geschwungener Balken aus kurzen, geneigten Quadern entlang der Kurve _beam_rise.
static func _curved_beam(merger: Merger, half_length: float, y: float, thickness: float, depth: float, z := 0.0) -> void:
	const SEGMENTS := 12
	var step := 2.0 * half_length / SEGMENTS
	for i: int in SEGMENTS:
		var x := -half_length + (i + 0.5) * step
		var roll := atan(_beam_slope(x))
		merger.box(Vector3(step / cos(roll) + 0.04, thickness, depth), Vector3(x, y + _beam_rise(x), z), 0.0, roll)


static func _build_gates(buildings, parent: Node3D, center: Vector3, mats: MaterialLibrary, k: float, lacquer: Material,
		ember: Material) -> void:
	const POST_OFFSET := 3.5
	const POST_HEIGHT := 6.1

	# Die Aufbauten einmal bauen (lokal: Tor entlang X, Schauseite +Z) und an beiden Toren dieselben Meshes zeigen
	var red := Merger.new()
	var dark := Merger.new()
	var neon := Merger.new()
	red.box(Vector3(9.2, 0.5, 0.42), Vector3(0.0, 4.9, 0.0))                 # Nuki (Querriegel)
	red.box(Vector3(2.0, 0.95, 0.3), Vector3(0.0, 5.6, 0.0))                 # Gakuzuka (Tafel in der Mitte)
	_curved_beam(red, 5.1, 6.3, 0.46, 0.52)                                  # Shimaki
	_curved_beam(red, 5.6, 6.7, 0.36, 0.9)                                   # Kasagi (breite Deckbohle)
	for side: float in [-1.0, 1.0]:
		red.box(Vector3(1.0, 0.2, 1.0), Vector3(side * POST_OFFSET, 6.02 + _beam_rise(POST_OFFSET), 0.0))  # Daiwa (Pfostenkopf)
		red.box(Vector3(0.26, 0.34, 0.6), Vector3(side * (POST_OFFSET + 0.62), 4.9, 0.0))                  # Kusabi (Keile)
		red.box(Vector3(0.26, 0.34, 0.6), Vector3(side * (POST_OFFSET - 0.62), 4.9, 0.0))
		dark.add(MeshFactory.cylinder(0.47, 0.9), Transform3D(Basis.IDENTITY, Vector3(side * POST_OFFSET, 0.45, 0.0)))  # Nemaki
		# Papierlaternen unter dem Riegel
		neon.box(Vector3(0.5, 0.8, 0.5), Vector3(side * 2.0, 3.95, 0.0))
		dark.box(Vector3(0.58, 0.1, 0.58), Vector3(side * 2.0, 4.4, 0.0))
		dark.box(Vector3(0.58, 0.1, 0.58), Vector3(side * 2.0, 3.5, 0.0))
		dark.box(Vector3(0.06, 0.26, 0.06), Vector3(side * 2.0, 4.55, 0.0))
	# Neonkontur auf beiden Schauseiten des Shimaki und unter dem Riegel
	for face: float in [-1.0, 1.0]:
		_curved_beam(neon, 5.6, 6.9, 0.07, 0.12, face * 0.4)   # oben auf den Kanten der Deckbohle: von der Kamera aus zwei geschwungene Linien
		_curved_beam(neon, 5.1, 6.3, 0.08, 0.05, face * 0.29)
		neon.box(Vector3(6.2, 0.07, 0.05), Vector3(0.0, 4.72, face * 0.235))
	var red_mesh := red.commit()
	var dark_mesh := dark.commit()
	var neon_mesh := neon.commit()
	var dark_material := mats.make(Color(0.07, 0.07, 0.09), 0.6, 0.1)

	for axis: int in 2:
		var outward := Vector3.RIGHT if axis == 0 else Vector3.BACK
		var tangent := Vector3.BACK if axis == 0 else Vector3.RIGHT
		var origin := center + outward * 23.6 * k
		for side: float in [-1.0, 1.0]:
			LandmarkKit.solid_cylinder(parent, "ParkGatePost", origin + tangent * side * POST_OFFSET, 0.38, POST_HEIGHT, lacquer)
		var gate := LandmarkKit.group(parent, "ParkGate", origin)
		gate.rotation.y = PI / 2.0 if axis == 0 else 0.0
		LandmarkKit.deco(gate, red_mesh, lacquer, Vector3.ZERO)
		LandmarkKit.deco(gate, dark_mesh, dark_material, Vector3.ZERO)
		LandmarkKit.deco(gate, neon_mesh, ember, Vector3.ZERO, false)
		var label: Label3D = buildings.ads.neon_label("公園", 64, 0.0125, 8, WARM)
		label.position = Vector3(0.0, 5.6, 0.17)
		gate.add_child(label)
		# warmer Lichtkegel unter dem Riegel auf den Weg
		LandmarkKit.spot(gate, WARM, 5.0, 9.0, 52.0, Vector3(0.0, 4.6, 0.0), Vector3.DOWN, 1.5)


## Eigenes Leuchtmaterial, einmal je Farbe erzeugt und an alle Teile weitergereicht. Bewusst NICHT materials.emissive:
## Dort landen zurzeit alle Farben auf demselben zwischengespeicherten schwarzen Grundmaterial (make(BLACK) kommt aus
## dem Cache) – die zuletzt in der Stadt angelegte Neonfarbe würde auch Laternen, Torii und Beckenlicht umfärben.
static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Material mit einem Hauch Eigenleuchten in der eigenen Farbe: Der Park liegt weit weg von jeder Neonreklame und
## soll trotzdem als grüne Fläche mit hellen Wegen lesbar bleiben (Palette und Dithering verschlucken sonst alles
## Dunkle). Eigenes Material, einmal pro Aufruf erzeugt und geteilt – die aus materials.make sind tabu.
static func _soft_glow_material(color: Color, roughness: float, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


## Roter Lack mit einem Hauch Eigenleuchten, damit die Tore auch im Dunkeln rot bleiben (eigenes Material,
## einmal pro Park – die Materialien aus materials.make sind geteilt und dürfen nicht verändert werden).
static func _lacquer_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = LACQUER
	mat.roughness = 0.45
	mat.metallic = 0.1
	mat.emission_enabled = true
	mat.emission = LACQUER
	mat.emission_energy_multiplier = 0.35
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


# ==============================================================================
#  TEEPAVILLON hinten (-X/-Z)
# ==============================================================================

## Ring eines geschwungenen Zeltdachs: Quadrat mit halber Kante half auf Höhe y; die Ecken sind um lift angehoben
## und leicht nach außen gezogen (der typische Schwung der Traufe).
static func _roof_ring(origin: Vector3, half: float, y: float, lift: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for side: int in 4:
		for step: int in ROOF_POINTS_PER_SIDE:
			var along := lerpf(-half, half, float(step) / ROOF_POINTS_PER_SIDE)
			var corner := pow(absf(along) / half, 3.0)
			var flare := 1.0 + corner * lift * 0.12
			var point := Vector3.ZERO
			match side:
				0: point = Vector3(half, 0.0, along)
				1: point = Vector3(-along, 0.0, half)
				2: point = Vector3(-half, 0.0, -along)
				3: point = Vector3(along, 0.0, -half)
			point *= flare
			point.y = y + lift * corner
			ring.append(origin + point)
	return ring


static func _build_pavilion(parent: Node3D, park: Node3D, center: Vector3, mats: MaterialLibrary, k: float,
		wood: Merger, glow: Merger, lacquer: Material, ember: Material) -> void:
	const POST := 3.2
	const POST_HEIGHT := 4.2
	var at := Vector3(-18.5 * k, 0.0, -18.5 * k)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			LandmarkKit.solid_cylinder(parent, "ParkPavilionPost", center + at + Vector3(sx * POST, 0.0, sz * POST), 0.24, POST_HEIGHT, lacquer)

	# Helles Holzdeck (fängt das warme Licht), Rähm unter der Traufe, Rahmen der Dachlaterne, Dachspitze
	LandmarkKit.deco(park, MeshFactory.box(Vector3(7.6, 0.14, 7.6)), mats.make(Color(0.62, 0.56, 0.5), 0.7, 0.0), at + Vector3(0.0, 0.07, 0.0), false)
	for side: float in [-1.0, 1.0]:
		wood.box(Vector3(7.0, 0.36, 0.3), at + Vector3(0.0, POST_HEIGHT - 0.2, side * POST))
		wood.box(Vector3(0.3, 0.36, 7.0), at + Vector3(side * POST, POST_HEIGHT - 0.2, 0.0))
		for other: float in [-1.0, 1.0]:
			wood.box(Vector3(0.22, 1.5, 0.22), at + Vector3(side * 1.3, 7.35, other * 1.3))
			# Papierlaternen unter den vier Dachecken
			glow.box(Vector3(0.5, 0.75, 0.5), at + Vector3(side * 4.2, 3.7, other * 4.2))
	wood.box(Vector3(0.12, 1.3, 0.12), at + Vector3(0.0, 10.2, 0.0))
	glow.box(Vector3(0.36, 0.36, 0.36), at + Vector3(0.0, 10.9, 0.0))
	# leuchtende Dachlaterne (Shoji-Würfel) zwischen Haupt- und Oberdach – groß genug, dass das Oberdach sie aus
	# der steilen Kamerasicht nicht verdeckt
	glow.box(Vector3(2.5, 1.5, 2.5), at + Vector3(0.0, 7.35, 0.0))

	# Dächer: Hauptdach mit hochgezogenen Ecken, darüber ein kleines spitzes Oberdach
	var main_rings := [_roof_ring(at, 4.5, 3.95, 0.9), _roof_ring(at, 4.5, 4.2, 0.9), _roof_ring(at, 3.8, 4.45, 0.5), _roof_ring(at, 3.0, 4.9, 0.25),
		_roof_ring(at, 2.2, 5.5, 0.08), _roof_ring(at, 1.6, 6.15, 0.0), _roof_ring(at, 1.3, 6.7, 0.0)]
	var top_rings := [_roof_ring(at, 1.85, 8.0, 0.35), _roof_ring(at, 1.85, 8.15, 0.35), _roof_ring(at, 1.3, 8.4, 0.15), _roof_ring(at, 0.7, 8.9, 0.0),
		_roof_ring(at, 0.1, 9.7, 0.0)]
	var roof := Shape.new()
	roof.inside = at + Vector3(0.0, 2.0, 0.0)
	roof.loft(main_rings)
	roof.inside = at + Vector3(0.0, 7.0, 0.0)
	roof.loft(top_rings)
	LandmarkKit.deco(park, roof.commit(), _soft_glow_material(Color(0.42, 0.4, 0.56), 0.55, 0.12), Vector3.ZERO)

	# Neon: breite Linie entlang beider Traufen und entlang der vier Grate – zeichnet den Dachschwung nach
	var ridges := Merger.new()
	for eave: PackedVector3Array in [_roof_ring(at, 4.6, 4.08, 0.9), _roof_ring(at, 1.94, 8.08, 0.35)]:
		for i: int in eave.size():
			ridges.beam(eave[i], eave[(i + 1) % eave.size()], 0.24)
	for rings: Array in [main_rings, top_rings]:
		for r: int in range(1, rings.size() - 1):
			var lower: PackedVector3Array = rings[r]
			var upper: PackedVector3Array = rings[r + 1]
			for corner: int in 4:
				var index := corner * ROOF_POINTS_PER_SIDE   # jede Dachseite beginnt an einer Ecke
				ridges.beam(lower[index] + Vector3(0.0, 0.06, 0.0), upper[index] + Vector3(0.0, 0.06, 0.0), 0.14)
	LandmarkKit.deco(park, ridges.commit(), ember, Vector3.ZERO, false)

	LandmarkKit.omni(park, Color(1.0, 0.8, 0.55), 3.5, 10.0, at + Vector3(0.0, 2.8, 0.0))


# ==============================================================================
#  MÖBLIERUNG: Steinlaternen (teils mit Licht) und Bänke
# ==============================================================================

## Steinlaternen und Bänke sind BESCHIESSBARE Objekte und liegen deshalb nicht mehr in den vier Sammel-Meshes des
## Parks, sondern in zwei MultiMeshInstance3D (Gruppe "props_clutter", ein Prop je Instanz). Warum MultiMesh und
## nicht 19 Einzelknoten: Der Park ist bewusst auf ein Mesh je Material gebaut; 19 Möbel einzeln wären 19 Knoten
## mit je zwei bis sechs Teilen. So bleibt es bei zwei Knoten.
## Ein MultiMesh trägt EIN Mesh – aber ein Mesh darf mehrere Oberflächen mit je eigenem Material haben, und genau
## das brauchen beide Möbel (Laterne: Stein + warme Lichtkammer, Bank: Holz + türkiser Streifen). Also kein
## material_override am Knoten, sondern surface_set_material am Mesh: das Bild bleibt unverändert, es kostet zwei
## Draw Calls je Sorte statt einem.
## KEINE KOLLISION: Die Parkmöbel hatten nie welche, und jede neue Kollisionsform unter der Gehweg-Navigation
## würde ins NavMesh gebacken (city_navigation.gd:274-276) und die Laufwege im Zentralpark umlegen. Getroffen
## werden sie trotzdem, denn props.gd trifft über sein eigenes 8-m-Raster und nicht über Kollisionsformen –
## genau wie die 690 Straßenpoller, die auch keine haben.
## FUSSPUNKT: Die Instanzursprünge sitzen in der MITTE des Möbels, weil props.setup den Fußpunkt als Ursprung
## minus halbe Höhe rechnet. Laterne: Bauteile von 0 bis 2,59 m, Mitte 1,295 m. Bank: 0 bis 1,07 m, Mitte 0,535 m.
static func _build_furniture(park: Node3D, k: float, stone_mat: Material, wood_mat: Material, warm_mat: Material,
		cool_mat: Material) -> void:
	# vierseitiges Pyramidendach der Steinlaternen (ein Mesh, in jede Laterne hineinkopiert)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.06
	cap.bottom_radius = 0.66
	cap.height = 0.45
	cap.radial_segments = 4
	cap.rings = 1
	var cap_basis := Basis(Vector3.UP, PI / 4.0)

	# EINE Laterne und EINE Bank als Mesh bauen (lokal um ihre Mitte), danach nur noch ihre Standorte einsammeln.
	# Die Maße und Höhen sind unverändert, nur um die Mitte verschoben: Laterne minus 1,295 m, Bank minus 0,535 m.
	var lamp_stone := Merger.new()
	var lamp_glow := Merger.new()
	lamp_stone.box(Vector3(0.84, 0.2, 0.84), Vector3(0.0, -1.195, 0.0))
	lamp_stone.box(Vector3(0.3, 0.9, 0.3), Vector3(0.0, -0.645, 0.0))
	lamp_stone.box(Vector3(0.88, 0.12, 0.88), Vector3(0.0, -0.135, 0.0))
	lamp_glow.box(Vector3(0.62, 0.7, 0.62), Vector3(0.0, 0.275, 0.0))   # hohe Lichtkammer: bleibt unter dem Dach sichtbar
	lamp_stone.add(cap, Transform3D(cap_basis, Vector3(0.0, 0.85, 0.0)))
	lamp_stone.box(Vector3(0.16, 0.22, 0.16), Vector3(0.0, 1.185, 0.0))
	var lamp_mesh := lamp_stone.commit()
	lamp_glow.commit_into(lamp_mesh)
	lamp_mesh.surface_set_material(0, stone_mat)
	lamp_mesh.surface_set_material(1, warm_mat)

	var bench_wood := Merger.new()
	var bench_cool := Merger.new()
	bench_wood.box(Vector3(2.1, 0.1, 0.56), Vector3(0.0, -0.035, 0.0))
	bench_wood.box(Vector3(2.1, 0.42, 0.08), Vector3(0.0, 0.325, -0.26))
	for end: float in [-1.0, 1.0]:
		bench_wood.box(Vector3(0.1, 0.46, 0.5), Vector3(end * 0.85, -0.305, 0.0))
	bench_cool.box(Vector3(1.9, 0.05, 0.06), Vector3(0.0, -0.115, 0.24))
	var bench_mesh := bench_wood.commit()
	bench_cool.commit_into(bench_mesh)
	bench_mesh.surface_set_material(0, wood_mat)
	bench_mesh.surface_set_material(1, cool_mat)

	# [Winkel in Grad, Abstand von der Mitte, mit Licht?] – spiegelbildlich zur Blickdiagonale (+X/+Z)
	var lanterns := [[22.0, 11.4, true], [68.0, 11.4, true], [112.0, 11.4, false], [158.0, 11.4, true], [202.0, 11.4, false],
		[248.0, 11.4, false], [292.0, 11.4, true], [338.0, 11.4, false], [135.0, 20.7, true], [315.0, 20.7, true], [45.0, 20.7, false]]
	var lamp_spots: Array[Transform3D] = []
	for entry: Array in lanterns:
		var angle := deg_to_rad(entry[0])
		var distance: float = entry[1]
		var lit: bool = entry[2]
		var at := Vector3(cos(angle), 0.0, sin(angle)) * distance * k
		lamp_spots.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 1.295, 0.0)))
		if lit:
			# Das Licht hängt am Parkknoten, nicht an der Laterne: ein MultiMesh-Prop hat keinen eigenen Knoten,
			# über den props es ausschalten könnte. Sechs der elf Laternen lassen deshalb ihren Lichtpunkt stehen.
			LandmarkKit.omni(park, WARM, 2.4, 11.0, at + Vector3(0.0, 1.5, 0.0))
	_furniture_field(park, "ParkLaternen", "park_lamp", lamp_mesh, lamp_spots)

	# Bänke am äußeren Rand des Teichplatzes, Blick zum Wasser; türkiser Lichtstreifen unter der Sitzfläche
	var bench_spots: Array[Transform3D] = []
	for degrees: float in [35.0, 55.0, 125.0, 145.0, 305.0, 325.0, 212.0, 238.0]:
		var angle := deg_to_rad(degrees)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var at := outward * 9.9 * k
		var yaw := atan2(-outward.x, -outward.z)   # lokales +Z zeigt zum Teich, die Lehne steht außen
		bench_spots.append(Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, 0.535, 0.0)))
	_furniture_field(park, "ParkBaenke", "park_bench", bench_mesh, bench_spots)


## Ein Möbelfeld als MultiMesh anlegen und bei props anmelden. Die Kollisionsliste hat je Instanz einen Platz und
## ist überall null: die Parkmöbel haben keine Kollision (siehe _build_furniture). In voller Länge mitgegeben,
## damit props sie je Instanz lesen kann, ohne über das Ende hinauszugreifen.
static func _furniture_field(park: Node3D, node_name: String, kind: String, mesh: ArrayMesh,
		spots: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = spots.size()
	for i in spots.size():
		multimesh.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	park.add_child(node)
	var collisions := []
	collisions.resize(spots.size())
	LandmarkKit.tag_prop_clutter(node, kind, collisions)


# ==============================================================================
#  BÄUME – gebaut wie BlockBuilder._build_planter (zerstörbar über die Gruppe "trees")
# ==============================================================================

static func _build_trees(ctx, parent: Node3D, park: Node3D, center: Vector3, mats: MaterialLibrary, k: float) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	# Laub mit einem Hauch Eigenleuchten (siehe _soft_glow_material): drei Grüntöne und Kirschblüte, je EIN Material
	# Laub-Shader (shaders/foliage.gdshader) statt glatter Kugeln: Büschel, ausgefranste Silhouette, Wind.
	# Das Eigenleuchten 0,3 bleibt – sonst säuft der Park nachts ab (siehe _soft_glow_material).
	var greens: Array[Material] = [mats.foliage(Color(0.1, 0.5, 0.36), 0.07, -1.2, 0.3),
		mats.foliage(Color(0.12, 0.55, 0.26), 0.07, -1.2, 0.3),
		mats.foliage(Color(0.22, 0.52, 0.2), 0.07, -1.2, 0.3)]
	var blossom: Material = mats.foliage(Color(0.95, 0.45, 0.68), 0.07, -1.2, 0.3)
	# Die gefallenen Blütenblätter am Boden sind flache Plättchen: Aus ihnen darf der Laub-Shader nichts
	# ausschneiden und nichts verformen – sie behalten das glatte Material.
	var petal_mat: Material = _soft_glow_material(Color(0.95, 0.45, 0.68), 0.8, 0.3)
	# Erde in den Kübeln: ein gemeinsames Mesh. Sie deckt die leuchtende Deckplatte bis auf einen Rahmen ab –
	# sonst wären 27 Kübel 27 grelle Quadrate und der Park ein Schachbrett.
	var soil := Merger.new()
	var edge := _emissive(LEAF_EDGE, 1.6)

	# Kirschbaum-Alleen hinter beiden Torii (je zwei Paare links und rechts der Achse)
	var petals := Shape.new()
	for distance: float in [14.6, 21.0]:
		for side: float in [-1.0, 1.0]:
			for spot: Vector3 in [Vector3(distance * k, 0.0, side * 4.7), Vector3(side * 4.7, 0.0, distance * k)]:
				_tree(parent, mats, soil, edge, center, spot, TREE_SAKURA, blossom, rng)
				# herabgefallene Blütenblätter rings um den Kübel, auf Rasen und Weg
				for i: int in 16:
					var angle := rng.randf() * TAU
					var reach := rng.randf_range(1.8, 3.6)
					petals.pad(Vector2(spot.x + cos(angle) * reach, spot.z + sin(angle) * reach), rng.randf_range(0.1, 0.19), PATH_Y + 0.03, angle)
	LandmarkKit.deco(park, petals.commit(), petal_mat, Vector3.ZERO, false)

	# Haine: [x, z, Form] – links und rechts des Teichs, in drei Ecken, große Bäume neben dem Pavillon
	var groves := [
		[-7.0, 12.1, TREE_NORMAL], [-9.5, 9.5, TREE_LARGE], [-12.1, 7.0, TREE_NORMAL],
		[12.1, -7.0, TREE_NORMAL], [9.5, -9.5, TREE_LARGE], [7.0, -12.1, TREE_NORMAL],
		[-14.3, -3.0, TREE_NORMAL], [-3.0, -14.3, TREE_NORMAL],
		[-24.0, -10.5, TREE_LARGE], [-10.5, -24.0, TREE_LARGE],
		[21.0, 21.0, TREE_SMALL], [16.0, 23.3, TREE_SMALL], [23.3, 16.0, TREE_NORMAL],
		[21.5, -21.5, TREE_LARGE], [16.5, -23.5, TREE_NORMAL], [23.5, -16.5, TREE_SMALL],
		[-21.5, 21.5, TREE_LARGE], [-23.5, 16.5, TREE_NORMAL], [-16.5, 23.5, TREE_SMALL]]
	for entry: Array in groves:
		var jitter := Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))
		var spec: Array = entry[2]
		var x: float = entry[0]
		var z: float = entry[1]
		_tree(parent, mats, soil, edge, center, Vector3(x * k, 0.0, z * k) + jitter, spec, greens[rng.randi() % greens.size()], rng)
	LandmarkKit.deco(park, soil.commit(), mats.make(Color(0.06, 0.1, 0.07), 0.95, 0.0), Vector3.ZERO, false)


static func _tree(parent: Node3D, mats: MaterialLibrary, soil: Merger, edge: Material, center: Vector3, offset: Vector3, spec: Array,
		leaf: Material, rng: RandomNumberGenerator) -> void:
	var base := center + offset
	soil.box(Vector3(2.08, 0.05, 2.08), offset + Vector3(0.0, 0.725, 0.0))
	var trunk_radius: float = spec[0]
	var trunk_height: float = spec[1]
	var crown_radius: float = spec[2]
	var crown_height: float = spec[3]
	var planter := MeshFactory.static_box("Planter", Vector3(2.4, 0.7, 2.4), base + Vector3(0.0, 0.35, 0.0), mats.roof, Config.LAYER_BUILDINGS)
	parent.add_child(planter)
	planter.add_to_group("trees")
	planter.add_child(MeshFactory.instance(MeshFactory.box(Vector3(2.45, 0.06, 2.45)), edge, Vector3(0.0, 0.33, 0.0), false))
	planter.add_child(MeshFactory.instance(MeshFactory.cylinder(trunk_radius, trunk_height), mats.make(Color(0.22, 0.16, 0.12), 0.9, 0.0),
		Vector3(0.0, 0.3 + trunk_height / 2.0, 0.0)))
	var crown := MeshFactory.instance(MeshFactory.sphere(crown_radius, crown_height), leaf, Vector3(0.0, 0.3 + trunk_height + 0.2 * crown_height, 0.0))
	planter.add_child(crown)
	# Große Bäume und Kirschen bekommen eine zweite, kleinere Kronenkugel. Sie hängt AN der ersten Krone: Props sucht
	# die erste Kugel unter dem Kübel und kippt/verkohlt sie – die zweite fällt als ihr Kind einfach mit.
	if crown_radius > 1.5:
		var angle := rng.randf() * TAU
		var lobe := Vector3(cos(angle) * crown_radius * 0.55, crown_height * 0.22, sin(angle) * crown_radius * 0.55)
		crown.add_child(MeshFactory.instance(MeshFactory.sphere(crown_radius * 0.65, crown_height * 0.62), leaf, lobe))


# ==============================================================================
#  LEBEN: Glühwürmchen über dem Rasen, Wasserkranz um den Brunnen
# ==============================================================================

static func _build_life(park: Node3D, mats: MaterialLibrary, k: float) -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade

	# Glühwürmchen: wenige helle Punkte, die langsam über dem Rasen treiben
	var flies := GPUParticles3D.new()
	flies.name = "Fireflies"
	flies.position = Vector3(0.0, 1.6, 0.0)
	flies.amount = 70
	flies.lifetime = 7.0
	flies.preprocess = 7.0
	flies.randomness = 1.0
	flies.visibility_aabb = AABB(Vector3(-28.0, -2.0, -28.0) * k, Vector3(56.0, 8.0, 56.0) * k)
	flies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(23.0 * k, 1.1, 23.0 * k)
	drift.direction = Vector3.UP
	drift.spread = 180.0
	drift.initial_velocity_min = 0.15
	drift.initial_velocity_max = 0.55
	drift.gravity = Vector3.ZERO
	drift.color_ramp = fade_texture
	flies.process_material = drift
	var fly_quad := QuadMesh.new()
	fly_quad.size = Vector2(0.22, 0.22)
	fly_quad.material = mats.soft_particle(Color(2.2, 2.8, 0.9))
	flies.draw_pass_1 = fly_quad
	park.add_child(flies)

	# Wasserkranz: feine Strahlen rings um die Felsinsel, steigen auf und fallen zurück
	var fountain := GPUParticles3D.new()
	fountain.name = "Fountain"
	fountain.position = Vector3(0.0, 0.45, 0.0)
	fountain.amount = 90
	fountain.lifetime = 1.15
	fountain.preprocess = 1.2
	fountain.visibility_aabb = AABB(Vector3(-4.0, -0.5, -4.0), Vector3(8.0, 4.0, 8.0))
	fountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var jets := ParticleProcessMaterial.new()
	jets.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	jets.emission_ring_axis = Vector3.UP
	jets.emission_ring_height = 0.05
	jets.emission_ring_radius = 2.3
	jets.emission_ring_inner_radius = 2.2
	jets.direction = Vector3.UP
	jets.spread = 7.0
	jets.initial_velocity_min = 5.2
	jets.initial_velocity_max = 5.8
	jets.gravity = Vector3(0.0, -9.8, 0.0)
	jets.color_ramp = fade_texture
	fountain.process_material = jets
	var drop := QuadMesh.new()
	drop.size = Vector2(0.2, 0.2)
	drop.material = mats.soft_particle(Color(1.2, 2.0, 2.2))
	fountain.draw_pass_1 = drop
	park.add_child(fountain)
