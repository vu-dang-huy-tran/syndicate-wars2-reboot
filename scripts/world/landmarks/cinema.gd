extends RefCounted
## cinema.gd – Wahrzeichen HOLO-PALAST: glamouröser Filmpalast im Vergnügungsviertel (Magenta, Pink, Bernstein).
## Aufbau (Kamera steht bei +X/+Z, deshalb zeigt alles Sehenswerte nach +X, +Z und nach oben):
##   Saalbau      – breiter, mittelhoher Kasten hinten (-X/-Z) mit Sockel, goldener Attika und je einer riesigen
##                  Kinoleinwand (3:2, Werbevideos) an der +X- und der +Z-Fassade; darüber ein gestufter Giebel mit
##                  dem Namenszug, darunter leuchtende Filmplakate.
##   Krone        – gestufte Art-déco-Zikkurat auf dem Dach, zur hinteren Ecke hin ansteigend, mit Leuchtkanten,
##                  Fensterschlitzen und einer Turmspitze mit goldenem Stern (höchster Punkt).
##   Eckrotunde   – runder Turm an der Ecke zur Kamera: Eingang mit Glastüren, darüber das runde, zweistufige Vordach
##                  mit leuchtendem Buchstabenband, Glühbirnen-Reihe und einem Lauflicht (ctx.lights.add_blink,
##                  versetzt); obenauf liegt eine riesige Filmspule, deren leuchtende Löcher sich drehen (Shader).
##   KINO         – senkrechtes Ausleger-Schild vor der Rotunde, quer zur Diagonalen -> von beiden Straßen lesbar.
##   Vorplatz     – roter Teppich mit Absperrkordeln von der Tür zur Straßenecke, Blitzlichter auf den Pfosten,
##                  goldene Sterne im Pflaster ("Walk of Fame"); der Platz bleibt frei begehbar. Der Teppich läuft
##                  über shaders/carpet.gdshader (Flor, dunklere Laufspur entlang der Diagonalen, hellere Kanten).
##   Premiere     – zwei gekreuzte Suchscheinwerfer auf dem Dach (Pink und Weiß).
## Kleinteile (Glühbirnen, Leuchtkanten, Schlitze, Goldkappen, Rahmen, Kordeln) und die Aufbauten werden je Material
## zu EINEM Mesh zusammengefasst (Batch) – das spart hunderte MeshInstance3D und Draw Calls. Einzeln bleiben nur die
## Blink-Birnen, die Bildschirme und die großen runden Teile.
## Umriss-Filter (outline_dither.gdshader): Er zeichnet dunkle Linien an Normalen-Sprüngen. Winzige Leuchtkörper würden
## darin untergehen – deshalb bekommen Glühbirnen die Normale der Fläche, auf der sie sitzen (bulb(..., facing)).

const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const SCREEN_SHADER := preload("res://shaders/landmark_cinema_screen.gdshader")
const REEL_SHADER := preload("res://shaders/landmark_cinema_reel.gdshader")
const CARPET_SHADER := preload("res://shaders/carpet.gdshader")

const MAGENTA := Color(1.0, 0.1, 0.65)
const PINK := Color(1.0, 0.4, 0.8)
const AMBER := Color(1.0, 0.55, 0.1)
const GOLD := Color(1.0, 0.8, 0.3)
const WARM := Color(1.0, 0.85, 0.6)
const FLASH := Color(1.0, 0.97, 0.85)

# Alle Maße in "Grundstücks-Koordinaten": Ursprung = Platzmitte auf Gehweghöhe
const HALL_MIN := -10.0            # Saalbau reicht von HALL_MIN bis HALL_MAX (x und z)
const HALL_MAX := 4.0
const HALL_H := 10.0
const ROOF_Y := 10.35              # Oberkante Dach (über der Attika)
const DRUM := Vector3(4.0, 0.0, 4.0)   # Achse der Eckrotunde
const DRUM_R := 3.6
const DRUM_H := 12.0
const DIAG := Vector3(0.70710678, 0.0, 0.70710678)   # Richtung zur Kamera
const CANOPY_R := 5.4              # Vordach-Radius (reicht genau bis zur Grundstückskante)
const CANOPY_Y := 3.1              # Unterkante Vordach
const CANOPY_H := 0.9
const CANOPY_TOP_R := 4.9          # oben schmaler: geneigte Stirnseite
const SCREEN_W := 8.4
const SCREEN_H := 5.6
const SCREEN_Y := 7.0              # Mitte der Leinwand
const SCREEN_T := -5.2             # Mitte der Leinwand entlang der Fassade
const CHASE_BULBS := 24
const BRIGHT_VIDEOS := [2, 1]      # die beiden hellsten Werbevideos (ad_videos.gd) – dunkle Leinwände wirken tot


## Sammelt Dreiecke für EIN Mesh (ein Material): Quader, Wandflächen, Bögen, Scheiben, Glühbirnen, Sterne.
## Die Dreiecke werden automatisch so gedreht, dass die Vorderseite (Godot: Uhrzeigersinn) nach außen zeigt.
class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	## Dreieck, dessen Vorderseite in Richtung hint zeigt.
	func tri(p: Vector3, q: Vector3, s: Vector3, hint: Vector3) -> void:
		var front := (s - p).cross(q - p)   # Vorderseiten-Normale bei Reihenfolge p -> q -> s im Uhrzeigersinn
		if front.dot(hint) < 0.0:
			var swap := q
			q = s
			s = swap
			front = -front
		var n := front.normalized()
		vertices.append_array(PackedVector3Array([p, q, s]))
		normals.append_array(PackedVector3Array([n, n, n]))

	## Rechteck um c; die Vorderseite zeigt nach half_right x half_up.
	func quad(c: Vector3, half_right: Vector3, half_up: Vector3) -> void:
		var n := half_right.cross(half_up)
		tri(c - half_right - half_up, c - half_right + half_up, c + half_right + half_up, n)
		tri(c - half_right - half_up, c + half_right + half_up, c + half_right - half_up, n)

	## Senkrechte Fläche vor einer Wand mit waagerechter Normalen.
	func wall(c: Vector3, normal: Vector3, width: float, height: float) -> void:
		quad(c, Vector3.UP.cross(normal).normalized() * (width / 2.0), Vector3.UP * (height / 2.0))

	## Quader, um die senkrechte Achse gedreht (yaw).
	func box(c: Vector3, size: Vector3, yaw := 0.0) -> void:
		var turn := Basis(Vector3.UP, yaw)
		var hx := turn.x * (size.x / 2.0)
		var hy := Vector3.UP * (size.y / 2.0)
		var hz := turn.z * (size.z / 2.0)
		quad(c + hx, -hz, hy)
		quad(c - hx, hz, hy)
		quad(c + hz, hx, hy)
		quad(c - hz, -hx, hy)
		quad(c + hy, hx, -hz)
		quad(c - hy, hx, hz)

	## Nach außen zeigendes Band um die senkrechte Achse axis (Winkel in Grad, 0° = +X, 90° = +Z): unten Radius r0 in
	## Höhe y0, oben Radius r1 in Höhe y1 – gleiche Radien ergeben ein Zylinderband, verschiedene ein Kegelband.
	func arc(axis: Vector3, r0: float, y0: float, r1: float, y1: float, from_deg: float, to_deg: float, steps: int) -> void:
		for i in steps:
			var a0 := deg_to_rad(lerpf(from_deg, to_deg, float(i) / steps))
			var a1 := deg_to_rad(lerpf(from_deg, to_deg, float(i + 1) / steps))
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var hint := d0 + d1
			tri(axis + d0 * r0 + Vector3.UP * y0, axis + d0 * r1 + Vector3.UP * y1, axis + d1 * r1 + Vector3.UP * y1, hint)
			tri(axis + d0 * r0 + Vector3.UP * y0, axis + d1 * r1 + Vector3.UP * y1, axis + d1 * r0 + Vector3.UP * y0, hint)

	## Flache Scheibe, Vorderseite nach oben.
	func disc(c: Vector3, radius: float, steps: int) -> void:
		for i in steps:
			var a0 := TAU * float(i) / steps
			var a1 := TAU * float(i + 1) / steps
			tri(c, c + Vector3(cos(a0), 0.0, sin(a0)) * radius, c + Vector3(cos(a1), 0.0, sin(a1)) * radius, Vector3.UP)

	## Glühbirne: kleines Oktaeder. Alle Normalen zeigen wie die Fläche, auf der die Birne sitzt (facing) – so zieht
	## der Umriss-Filter keine dunkle Linie um jede Birne, und sie bleibt auch aus der Ferne ein heller Punkt.
	func bulb(c: Vector3, r: float, facing: Vector3) -> void:
		var first := normals.size()
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					tri(c + Vector3(sx * r, 0.0, 0.0), c + Vector3(0.0, sy * r, 0.0), c + Vector3(0.0, 0.0, sz * r), Vector3(sx, sy, sz))
		for i in range(first, normals.size()):
			normals[i] = facing

	## Reihe von Glühbirnen von a nach b (beide Enden besetzt).
	func bulb_row(a: Vector3, b: Vector3, spacing: float, r: float, facing: Vector3) -> void:
		var count := maxi(1, roundi(a.distance_to(b) / spacing))
		for i in count + 1:
			bulb(a.lerp(b, float(i) / count), r, facing)

	## Fünfzackiger Stern in der Ebene (right, up) um c. depth > 0: extrudiert und facettiert (Vorder- und Rückseite),
	## depth = 0: flach, nur die Vorderseite (right x up), z. B. als Einlage im Pflaster.
	func star(c: Vector3, right: Vector3, up: Vector3, outer: float, inner: float, depth := 0.0) -> void:
		var forward := right.cross(up).normalized()
		var half := forward * (depth / 2.0)
		var outline: Array[Vector3] = []
		for i in 10:
			var a := PI / 2.0 + float(i) * PI / 5.0
			var r := outer if i % 2 == 0 else inner
			outline.append(c + right * (cos(a) * r) + up * (sin(a) * r))
		for i in outline.size():
			var p := outline[i]
			var q := outline[(i + 1) % outline.size()]
			tri(c + half * 2.4, p + half, q + half, forward)
			if depth > 0.0:
				tri(c - half * 2.4, p - half, q - half, -forward)
				var out := (p + q) / 2.0 - c
				tri(p + half, q + half, q - half, out)
				tri(p + half, q - half, p - half, out)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Die Sammel-Meshes des Wahrzeichens (je Material eines) und die eigenen Leuchtmaterialien.
class Parts:
	var pink := Batch.new()      # Leuchtkanten, Leuchtringe
	var magenta := Batch.new()   # Rand des KINO-Schilds, Kanten der Krone
	var amber := Batch.new()     # Fensterschlitze, Bänder, Sterne im Pflaster
	var warm := Batch.new()      # Buchstabenband des Vordachs, Glastüren
	var bulbs := Batch.new()     # fest leuchtende Glühbirnen
	var gold := Batch.new()      # Kappen, Rahmen, Pfosten
	var trim := Batch.new()      # dunkle Rahmen, Sockel, Schildtafel, Buchstaben
	var walls := Batch.new()     # Aufbauten in Wandfarbe (Krone, Giebel)
	var red := Batch.new()       # Teppich und Kordeln
	var _glow := {}

	## Eigenes Leuchtmaterial, je Farbe/Stärke einmal angelegt. Bewusst NICHT ctx.materials.emissive(): Das holt sich
	## sein Grundmaterial aus dem make()-Cache, wodurch sich alle Leuchtmaterialien der Stadt EIN Objekt teilen und
	## die zuletzt angelegte Farbe für alle gilt – Magenta, Pink und Bernstein wären hier nicht zu unterscheiden.
	func glow(color: Color, energy: float) -> StandardMaterial3D:
		var key := "%s|%.2f" % [color.to_html(), energy]
		if not _glow.has(key):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color.BLACK
			mat.roughness = 0.5
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = energy
			_glow[key] = mat
		return _glow[key]


static func build(ctx, buildings, parent: Node3D, center: Vector3, _lot: float) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var wall: Material = mats.make(Color(0.38, 0.15, 0.28), 0.75, 0.05)       # Putz in dunklem Rosé
	var wall_light: Material = mats.make(Color(0.62, 0.42, 0.5), 0.6, 0.1)    # hellere Rotunde und Turmspitze
	var dark: Material = mats.make(Color(0.07, 0.05, 0.08), 0.45, 0.4)
	var parts := Parts.new()
	# Blink-Birne (Lauflicht, Blitzlichter): EIN Mesh und EIN Material für alle, Normalen nach oben (siehe Batch.bulb)
	var blink := Batch.new()
	blink.bulb(Vector3.ZERO, 0.22, Vector3.UP)
	var blink_mesh := blink.commit()
	var blink_mat := parts.glow(FLASH, 6.0)

	# --- Saalbau -------------------------------------------------------------------------------------------------
	var hall_side := HALL_MAX - HALL_MIN
	var hall_mid := (HALL_MIN + HALL_MAX) / 2.0
	var hall := LandmarkKit.solid_box(parent, "HoloPalastHall", center + Vector3(hall_mid, 0.0, hall_mid),
		Vector3(hall_side, HALL_H, hall_side), wall)
	# Deko-Knoten, dessen Ursprung die Platzmitte ist -> alle Positionen darunter in Grundstücks-Koordinaten
	var deco := LandmarkKit.group(hall, "Deco", Vector3(-hall_mid, -HALL_H / 2.0, -hall_mid))
	parts.trim.box(Vector3(hall_mid, 0.45, hall_mid), Vector3(hall_side + 0.3, 0.9, hall_side + 0.3))
	LandmarkKit.deco(deco, MeshFactory.box(Vector3(hall_side + 0.5, 0.45, hall_side + 0.5)), mats.make(Color(0.85, 0.6, 0.22), 0.4, 0.3),
		Vector3(hall_mid, HALL_H + 0.05, hall_mid))
	LandmarkKit.deco(deco, MeshFactory.box(Vector3(hall_side - 0.1, 0.1, hall_side - 0.1)), mats.roof, Vector3(hall_mid, ROOF_Y - 0.05, hall_mid))

	_build_facades(ctx, buildings, deco, parts)
	var top := _build_crown(deco, wall_light, parts)
	_build_searchlights(mats, deco, parts)

	# --- Eckrotunde mit Vordach, Eingang, Filmspule und KINO-Schild ------------------------------------------------
	var drum := LandmarkKit.solid_cylinder(parent, "HoloPalastDrum", center + DRUM, DRUM_R, DRUM_H, wall_light)
	var drum_deco := LandmarkKit.group(drum, "Deco", Vector3(-DRUM.x, -DRUM_H / 2.0, -DRUM.z))
	_build_drum_details(parts)
	_build_marquee(ctx, drum_deco, dark, parts, blink_mesh, blink_mat)
	_build_entrance(parts)
	_build_reel(mats, drum_deco, dark, parts)
	_build_blade_sign(buildings, drum_deco, parts)
	_build_forecourt(ctx, drum_deco, parts, blink_mesh, blink_mat)
	_build_showgirls(parent, center)

	# --- Sammel-Meshes einhängen -----------------------------------------------------------------------------------
	LandmarkKit.deco(deco, parts.pink.commit(), parts.glow(PINK, 1.8), Vector3.ZERO, false)
	LandmarkKit.deco(deco, parts.magenta.commit(), parts.glow(MAGENTA, 2.0), Vector3.ZERO, false)
	LandmarkKit.deco(deco, parts.amber.commit(), parts.glow(AMBER, 2.0), Vector3.ZERO, false)
	LandmarkKit.deco(deco, parts.warm.commit(), parts.glow(WARM, 2.2), Vector3.ZERO, false)
	LandmarkKit.deco(deco, parts.bulbs.commit(), parts.glow(Color(1.0, 0.8, 0.45), 3.0), Vector3.ZERO, false)
	LandmarkKit.deco(deco, parts.gold.commit(), mats.make(Color(0.9, 0.65, 0.22), 0.35, 0.3), Vector3.ZERO)
	LandmarkKit.deco(deco, parts.trim.commit(), dark, Vector3.ZERO)
	LandmarkKit.deco(deco, parts.walls.commit(), wall, Vector3.ZERO)
	# Teppich (2,4 m breit, diagonal, siehe _build_forecourt) mit Laufspur und hellem Rand; die Kordeln in derselben
	# Sammlung liegen über lane_top und bleiben gleichmäßig. Teppichmitte in Deco-Koordinaten (Ursprung = Platzmitte).
	var carpet_mat := _carpet_material(Color(0.7, 0.04, 0.1), Vector2(DRUM.x + DIAG.x * 5.4, DRUM.z + DIAG.z * 5.4),
		Vector2(DIAG.x, DIAG.z), Vector2(DIAG.x, DIAG.z), 0.4, 0.85, 0.4, 0.6, 0.5)
	LandmarkKit.deco(deco, parts.red.commit(), carpet_mat, Vector3.ZERO, false)

	# --- Lichter (6 feste + 2 Blitzlichter am Teppich = 8 von 10; keine Strahler: schmale Nebelkegel sieht man nicht,
	#     die Suchscheinwerfer haben dafür ihre Lichtstrahl-Meshes) ---
	LandmarkKit.omni(deco, WARM, 3.0, 10.0, DRUM + DIAG * 5.2 + Vector3(0.0, 2.6, 0.0))              # unter dem Vordach
	LandmarkKit.omni(deco, PINK.lerp(Color.WHITE, 0.4), 3.0, 12.0, Vector3(HALL_MAX + 3.5, 5.0, SCREEN_T))   # Leinwand +X
	LandmarkKit.omni(deco, PINK.lerp(Color.WHITE, 0.4), 3.0, 12.0, Vector3(SCREEN_T, 5.0, HALL_MAX + 3.5))   # Leinwand +Z
	LandmarkKit.omni(deco, MAGENTA, 1.4, 9.0, DRUM + DIAG * 6.0 + Vector3(0.0, 10.0, 0.0))            # KINO-Schild
	LandmarkKit.omni(deco, PINK, 2.0, 13.0, Vector3(-3.5, ROOF_Y + 6.5, -3.5))                        # Krone
	LandmarkKit.omni(deco, AMBER, 2.0, 9.0, DRUM + Vector3(-1.0, DRUM_H + 4.5, -1.0))                 # Filmspule
	return {"hq_body": null, "label_height": top + 1.5}


## Grundstücks-Koordinaten an der Diagonalen spiegeln: Alles wird für die +X-Fassade entworfen (x = nach außen,
## z = entlang der Fassade) und für die +Z-Fassade gespiegelt.
static func _m(v: Vector3, mirrored: bool) -> Vector3:
	return Vector3(v.z, v.y, v.x) if mirrored else v


## Leinwände, Giebel, Plakate und Leuchtkanten an den beiden sichtbaren Fassaden.
static func _build_facades(ctx, buildings, deco: Node3D, parts: Parts) -> void:
	var mats: MaterialLibrary = ctx.materials
	var rng: RandomNumberGenerator = ctx.rng
	var screen_quad := QuadMesh.new()
	screen_quad.size = Vector2(SCREEN_W, SCREEN_H)
	var poster_quad := QuadMesh.new()
	poster_quad.size = Vector2(1.5, 2.3)
	var posters: Array[Material] = [
		mats.holo(MAGENTA, AMBER, 0, rng.randf() * 10.0),
		mats.holo(AMBER, PINK, 4, rng.randf() * 10.0),
		mats.holo(Color(0.55, 0.3, 1.0), MAGENTA, 1, rng.randf() * 10.0)]

	for mirrored: bool in [false, true]:
		var normal := _m(Vector3.RIGHT, mirrored)
		var turn := 0.0 if mirrored else PI / 2.0   # QuadMesh/Label3D zeigen nach +Z
		var out := HALL_MAX

		# Leinwand 3:2 im dunklen Rahmen, Glühbirnen rundum
		parts.trim.box(_m(Vector3(out + 0.12, SCREEN_Y, SCREEN_T), mirrored), _m(Vector3(0.24, SCREEN_H + 0.4, SCREEN_W + 0.4), mirrored))
		var video: Material = _screen_material(mats, BRIGHT_VIDEOS[1 if mirrored else 0], rng)
		var screen := LandmarkKit.deco(deco, screen_quad, video, _m(Vector3(out + 0.26, SCREEN_Y, SCREEN_T), mirrored), false)
		screen.rotation.y = turn
		screen.add_to_group("ad_screens")   # alle Werbe-Bildschirme (Messläufe); Fahndungsbilder nur über Kreuzungen
		var half_w := SCREEN_W / 2.0 + 0.34
		var half_h := SCREEN_H / 2.0 + 0.34
		for s: float in [-1.0, 1.0]:
			parts.bulbs.bulb_row(_m(Vector3(out + 0.3, SCREEN_Y + s * half_h, SCREEN_T - half_w), mirrored),
				_m(Vector3(out + 0.3, SCREEN_Y + s * half_h, SCREEN_T + half_w), mirrored), 0.55, 0.12, normal)
			parts.bulbs.bulb_row(_m(Vector3(out + 0.3, SCREEN_Y - half_h + 0.55, SCREEN_T + s * half_w), mirrored),
				_m(Vector3(out + 0.3, SCREEN_Y + half_h - 0.55, SCREEN_T + s * half_w), mirrored), 0.55, 0.12, normal)

		# Gestufter Giebel über der Leinwand (ragt über die Attika), Leuchtkanten, Namenszug
		var steps: Array[Vector3] = [Vector3(7.0, 1.5, ROOF_Y - 0.05), Vector3(3.6, 1.1, ROOF_Y + 1.45)]   # Breite, Höhe, Unterkante
		for step in steps:
			parts.walls.box(_m(Vector3(out - 0.1, step.z + step.y / 2.0, SCREEN_T), mirrored), _m(Vector3(0.7, step.y, step.x), mirrored))
			parts.gold.box(_m(Vector3(out - 0.1, step.z + step.y + 0.08, SCREEN_T), mirrored), _m(Vector3(0.9, 0.16, step.x + 0.2), mirrored))
			parts.pink.wall(_m(Vector3(out + 0.29, step.z + step.y - 0.2, SCREEN_T), mirrored), normal, step.x, 0.14)
		var title: Label3D = buildings.ads.neon_label("HOLO PALACE", 64, 0.0135, 8, PINK)
		title.position = _m(Vector3(out + 0.3, ROOF_Y + 0.6, SCREEN_T), mirrored)
		title.rotation.y = turn
		deco.add_child(title)

		# Leuchtkante auf der Attika (bis zur Rotunde), senkrechte Leuchtkante an der äußeren Hausecke,
		# Bernstein-Band über den Plakaten
		parts.pink.wall(_m(Vector3(out + 0.27, HALL_H + 0.05, (HALL_MIN - 0.25 + 0.4) / 2.0), mirrored), normal, 0.4 - (HALL_MIN - 0.25), 0.16)
		parts.magenta.box(_m(Vector3(out + 0.02, (HALL_H + 0.9) / 2.0, HALL_MIN + 0.02), mirrored), Vector3(0.2, HALL_H - 0.9, 0.2))
		parts.amber.wall(_m(Vector3(out + 0.05, 3.7, (HALL_MIN - 1.5) / 2.0), mirrored), normal, -1.5 - HALL_MIN, 0.14)

		# Filmplakate im Leuchtkasten
		for i in posters.size():
			var t := -8.3 + float(i) * 2.3
			parts.gold.wall(_m(Vector3(out + 0.04, 2.0, t), mirrored), normal, 1.74, 2.54)
			var poster := LandmarkKit.deco(deco, poster_quad, posters[i], _m(Vector3(out + 0.07, 2.0, t), mirrored), false)
			poster.rotation.y = turn


## Leinwand-Material: Parameter des Werbevideos aus der MaterialLibrary, gezeigt mit dem hellen Leinwand-Shader
## (entstanden, als video_screen.gdshader die Helligkeit noch in EMISSION schrieb, was bei "unshaded" wirkungslos
## ist – seit 2026-09-26 steht sie dort im ALBEDO; die Leinwand behält ihren eigenen, helleren Shader).
## Fehlt die Atlas-Textur, läuft eine Holo-Animation.
static func _screen_material(mats: MaterialLibrary, index: int, rng: RandomNumberGenerator) -> Material:
	var source: ShaderMaterial = mats.video(index, rng.randf() * 60.0)
	if source == null:
		return mats.holo(MAGENTA, AMBER, 0, rng.randf() * 10.0)
	var bright := ShaderMaterial.new()
	bright.shader = SCREEN_SHADER
	for parameter: String in ["atlas", "frame_count", "columns", "rows", "fps", "time_offset"]:
		bright.set_shader_parameter(parameter, source.get_shader_parameter(parameter))
	return bright


## Roter Teppich (shaders/carpet.gdshader): Flor, dunklere Laufspur (±lane_half) und hellerer Rand (ab edge_start).
## lane_center = Teppichmitte in MESH-Koordinaten (der Shader addiert MODEL_MATRIX[3]), lane_dir_a/b = Laufrichtungen
## in der xz-Ebene (hier beide die Diagonale), lane_top = nur Flächen bis zu dieser Höhe über dem Ursprung bekommen
## Spur und Rand (die Kordeln auf 0,86 m bleiben gleichmäßig). Eigenes ShaderMaterial, kein Cache-Material.
static func _carpet_material(color: Color, lane_center: Vector2, lane_dir_a: Vector2, lane_dir_b: Vector2, lane_half: float,
		edge_start: float, glow_center: float, glow_edge: float, lane_top: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CARPET_SHADER
	mat.set_shader_parameter("carpet_color", color)
	mat.set_shader_parameter("lane_center", lane_center)
	mat.set_shader_parameter("lane_dir_a", lane_dir_a)
	mat.set_shader_parameter("lane_dir_b", lane_dir_b)
	mat.set_shader_parameter("lane_half", lane_half)
	mat.set_shader_parameter("edge_start", edge_start)
	mat.set_shader_parameter("glow_center", glow_center)
	mat.set_shader_parameter("glow_edge", glow_edge)
	mat.set_shader_parameter("lane_top", lane_top)
	return mat


## Gestufte Krone auf dem Dach: drei Stufen, zur hinteren Ecke ansteigend, darauf Turmspitze mit Stern.
## Liefert die Höhe des höchsten Punkts.
static func _build_crown(deco: Node3D, wall_light: Material, parts: Parts) -> float:
	var back := HALL_MIN + 0.3
	var y := ROOF_Y
	var tiers: Array[Vector3] = [Vector3(9.0, 1.8, 7.0), Vector3(6.4, 1.8, 5.0), Vector3(4.0, 2.0, 3.0)]   # Kante, Höhe, Schlitze
	var mid := 0.0
	for tier in tiers:
		var side := tier.x
		mid = back + side / 2.0
		parts.walls.box(Vector3(mid, y + tier.y / 2.0, mid), Vector3(side, tier.y, side))
		parts.gold.box(Vector3(mid, y + tier.y + 0.1, mid), Vector3(side + 0.4, 0.2, side + 0.4))
		# leuchtende Kante an der Ecke zur Kamera betont die Treppenform
		parts.magenta.box(Vector3(back + side + 0.02, y + tier.y / 2.0, back + side + 0.02), Vector3(0.22, tier.y, 0.22))
		for mirrored: bool in [false, true]:
			var normal := _m(Vector3.RIGHT, mirrored)
			var face := back + side + 0.04
			parts.magenta.wall(_m(Vector3(face, y + tier.y - 0.14, mid), mirrored), normal, side, 0.16)
			var slits := int(tier.z)
			for i in slits:
				var t := mid + (float(i) - float(slits - 1) / 2.0) * 1.15
				parts.amber.wall(_m(Vector3(face, y + tier.y * 0.45, t), mirrored), normal, 0.4, tier.y * 0.55)
		y += tier.y + 0.2

	# Turmspitze: zwei runde Stufen mit Leuchtringen, kurzer Mast, goldener Stern zur Kamera. Flach gehalten: Bei Zoom
	# max muss die Spitze noch ins Bild passen, wenn die Kamera auf den Platz zentriert ist (höchstens ~21 m so weit hinten)
	var axis := Vector3(mid, 0.0, mid)
	LandmarkKit.deco(deco, MeshFactory.cylinder(1.2, 1.2), wall_light, axis + Vector3(0.0, y + 0.6, 0.0))
	parts.pink.arc(axis, 1.24, y + 0.85, 1.24, y + 1.05, 0.0, 360.0, 24)
	parts.pink.arc(axis, 1.24, y + 0.45, 1.24, y + 0.65, 0.0, 360.0, 24)
	LandmarkKit.deco(deco, MeshFactory.cylinder(0.65, 0.9), wall_light, axis + Vector3(0.0, y + 1.65, 0.0))
	parts.amber.arc(axis, 0.69, y + 1.75, 0.69, y + 1.95, 0.0, 360.0, 16)
	LandmarkKit.deco(deco, MeshFactory.cylinder(0.1, 1.4), wall_light, axis + Vector3(0.0, y + 2.8, 0.0))
	var star := Batch.new()
	star.star(Vector3.ZERO, Vector3.UP.cross(DIAG), Vector3.UP, 1.3, 0.56, 0.3)
	LandmarkKit.deco(deco, star.commit(), parts.glow(GOLD, 3.0), axis + Vector3(0.0, y + 3.45, 0.0), false)
	return y + 3.45 + 1.3


## Leuchtringe und Fensterschlitze der Rotunde.
static func _build_drum_details(parts: Parts) -> void:
	for i in 3:
		var y := ROOF_Y + 0.25 + float(i) * 0.45
		parts.pink.arc(DRUM, DRUM_R + 0.05, y, DRUM_R + 0.05, y + 0.16, 0.0, 360.0, 48)
	for i in 12:
		var angle := deg_to_rad(-80.0 + float(i) * 23.0)
		var normal := Vector3(cos(angle), 0.0, sin(angle))
		parts.amber.wall(DRUM + normal * (DRUM_R + 0.04) + Vector3(0.0, 7.3, 0.0), normal, 0.42, 4.6)


## Rundes, zweistufiges Vordach. Die Stirnseite ist nach hinten geneigt (Kegelstumpf, oben schmaler): So zeigt sie zur
## hoch stehenden Kamera und das leuchtende Buchstabenband bleibt lesbar, statt zur dünnen Linie zu schrumpfen.
static func _build_marquee(ctx, drum_deco: Node3D, dark: Material, parts: Parts, blink_mesh: Mesh, blink_mat: Material) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var top := CANOPY_Y + CANOPY_H
	var cone := CylinderMesh.new()
	cone.bottom_radius = CANOPY_R
	cone.top_radius = CANOPY_TOP_R
	cone.height = CANOPY_H
	cone.radial_segments = 48
	cone.rings = 1
	LandmarkKit.deco(drum_deco, cone, dark, DRUM + Vector3(0.0, CANOPY_Y + CANOPY_H / 2.0, 0.0))
	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(CANOPY_R - 0.15, 0.06), parts.glow(WARM, 2.0), DRUM + Vector3(0.0, CANOPY_Y - 0.03, 0.0), false)
	# Leuchtringe: flache Scheiben, von der nächsten Stufe bis auf einen Ring verdeckt
	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(4.5, 0.1), parts.glow(MAGENTA, 2.0), DRUM + Vector3(0.0, top + 0.05, 0.0), false)
	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(4.3, 0.55), dark, DRUM + Vector3(0.0, top + 0.275, 0.0))
	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(3.85, 0.08), parts.glow(AMBER, 2.0), DRUM + Vector3(0.0, top + 0.59, 0.0), false)

	# Stirnseite wie bei alten Kinos: warmweiß leuchtendes Band mit schwarzen Steckbuchstaben (Wörter aus Blöcken)
	var slope := Vector2(CANOPY_TOP_R - CANOPY_R, CANOPY_H)   # (radial, senkrecht) von der Unter- zur Oberkante
	var lift := Vector2(slope.y, -slope.x).normalized()        # Flächennormale (radial, senkrecht)
	var r_low := CANOPY_R + slope.x * 0.1 + lift.x * 0.03
	var r_high := CANOPY_R + slope.x * 0.9 + lift.x * 0.03
	parts.warm.arc(DRUM, r_low, CANOPY_Y + slope.y * 0.1 + lift.y * 0.03, r_high, CANOPY_Y + slope.y * 0.9 + lift.y * 0.03, -90.0, 180.0, 48)
	var r_mid := CANOPY_R + slope.x * 0.5 + lift.x * 0.06
	var y_mid := CANOPY_Y + slope.y * 0.5 + lift.y * 0.06
	var along := deg_to_rad(-84.0) * r_mid   # Bogenlänge
	var letters_left := 0
	while along < deg_to_rad(174.0) * r_mid:
		if letters_left <= 0:
			letters_left = rng.randi_range(3, 7)
			along += 0.8
		var width := rng.randf_range(0.16, 0.26)
		var angle := (along + width / 2.0) / r_mid
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var up_slope := (dir * slope.x + Vector3.UP * slope.y).normalized()
		parts.trim.quad(DRUM + dir * r_mid + Vector3(0.0, y_mid, 0.0), Vector3.UP.cross(dir) * (width / 2.0), up_slope * 0.22)
		along += width + 0.14
		letters_left -= 1

	# Feste Glühbirnen rund um die Oberkante; an derselben Stelle das Lauflicht: 24 helle Birnen, je 8 im Takt versetzt
	# -> drei Lichtpunkte laufen um das Vordach (LightAnimator: 2 s Periode, 0,15 s an)
	var rim := CANOPY_TOP_R - 0.2
	var static_count := 66
	for i in static_count + 1:
		var angle := deg_to_rad(lerpf(-86.0, 176.0, float(i) / static_count))
		parts.bulbs.bulb(DRUM + Vector3(cos(angle), 0.0, sin(angle)) * rim + Vector3(0.0, top + 0.04, 0.0), 0.1, Vector3.UP)
	for i in CHASE_BULBS:
		var angle := deg_to_rad(lerpf(-86.0, 176.0, float(i) / (CHASE_BULBS - 1)))
		var bulb := LandmarkKit.deco(drum_deco, blink_mesh, blink_mat, DRUM + Vector3(cos(angle), 0.0, sin(angle)) * rim + Vector3(0.0, top + 0.1, 0.0), false)
		ctx.lights.add_blink(bulb, null, float(i % 8) * 0.25)


## Eingang unter dem Vordach: leuchtende Glastüren quer zur Diagonalen, dunkler Rahmen, goldene Griffe.
static func _build_entrance(parts: Parts) -> void:
	var yaw := PI / 4.0
	var right := Vector3.UP.cross(DIAG)
	var at := DRUM + DIAG * 3.41
	parts.warm.box(at + Vector3(0.0, 1.35, 0.0), Vector3(3.4, 2.7, 0.5), yaw)
	parts.trim.box(at + Vector3(0.0, 1.5, 0.0) - DIAG * 0.02, Vector3(3.9, 3.0, 0.4), yaw)
	for x: float in [-1.14, -0.57, 0.0, 0.57, 1.14]:
		parts.trim.box(at + right * x + DIAG * 0.25 + Vector3(0.0, 1.35, 0.0), Vector3(0.1, 2.7, 0.08), yaw)
	for x: float in [-0.85, -0.28, 0.28, 0.85]:
		parts.gold.box(at + right * x + DIAG * 0.3 + Vector3(0.0, 1.15, 0.0), Vector3(0.06, 0.7, 0.06), yaw)


## Riesige Filmspule als Deckel der Rotunde: zwei Scheiben, dazwischen die Filmrolle; die sechs leuchtenden Löcher
## der oberen Scheibe drehen sich (shaders/landmark_cinema_reel.gdshader).
static func _build_reel(mats: MaterialLibrary, drum_deco: Node3D, dark: Material, parts: Parts) -> void:
	var metal: Material = mats.make(Color(0.55, 0.5, 0.6), 0.35, 0.5)
	var flange := MeshFactory.cylinder(4.1, 0.28)
	LandmarkKit.deco(drum_deco, flange, metal, DRUM + Vector3(0.0, DRUM_H + 0.14, 0.0))
	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(3.3, 1.0), dark, DRUM + Vector3(0.0, DRUM_H + 0.78, 0.0))
	LandmarkKit.deco(drum_deco, flange, metal, DRUM + Vector3(0.0, DRUM_H + 1.42, 0.0))
	var top := DRUM_H + 1.56
	parts.amber.arc(DRUM, 4.13, DRUM_H + 0.04, 4.13, DRUM_H + 0.24, 0.0, 360.0, 48)
	parts.amber.arc(DRUM, 4.13, top - 0.24, 4.13, top - 0.04, 0.0, 360.0, 48)

	var holes := Batch.new()
	for i in 6:
		var angle := TAU * float(i) / 6.0
		holes.disc(Vector3(cos(angle), 0.0, sin(angle)) * 2.45, 0.85, 16)
	var spin := ShaderMaterial.new()
	spin.shader = REEL_SHADER
	spin.set_shader_parameter("color", MAGENTA)
	spin.set_shader_parameter("energy", 2.0)
	var holes_instance := LandmarkKit.deco(drum_deco, holes.commit(), spin, DRUM + Vector3(0.0, top + 0.03, 0.0), false)
	holes_instance.extra_cull_margin = 1.0   # die Scheiben kreisen im Vertex-Shader leicht über die Ruhe-Box hinaus

	LandmarkKit.deco(drum_deco, MeshFactory.cylinder(0.9, 0.5), metal, DRUM + Vector3(0.0, top + 0.25, 0.0))
	parts.amber.disc(DRUM + Vector3(0.0, top + 0.53, 0.0), 0.55, 16)


## Senkrechtes KINO-Schild vor der Rotunde, quer zur Diagonalen (steht auf dem Vordach, ragt über die Filmspule).
static func _build_blade_sign(buildings, drum_deco: Node3D, parts: Parts) -> void:
	var yaw := PI / 4.0   # lokales +Z der Tafel zeigt zur Kamera
	var right := Vector3.UP.cross(DIAG)
	var foot := CANOPY_Y + CANOPY_H + 0.55
	var height := 9.6
	var base := DRUM + DIAG * 4.05 + Vector3(0.0, foot, 0.0)
	# Tafel mit Leuchtrand, darüber eine Stufe (Art déco) und eine goldene Kugel; Steg zur Rotunde
	parts.trim.box(base + Vector3(0.0, height / 2.0, 0.0), Vector3(2.5, height, 0.5), yaw)
	parts.magenta.box(base + Vector3(0.0, height / 2.0, 0.0), Vector3(2.8, height + 0.3, 0.3), yaw)
	parts.trim.box(base + Vector3(0.0, height + 0.4, 0.0), Vector3(1.7, 0.8, 0.5), yaw)
	parts.magenta.box(base + Vector3(0.0, height + 0.4, 0.0), Vector3(2.0, 0.95, 0.3), yaw)
	parts.gold.box(base + Vector3(0.0, height + 0.85, 0.0), Vector3(0.9, 0.12, 0.6), yaw)
	LandmarkKit.deco(drum_deco, MeshFactory.sphere(0.45, 0.9), parts.glow(GOLD, 2.0), base + Vector3(0.0, height + 1.3, 0.0), false)
	parts.trim.box(base - DIAG * 0.4 + Vector3(0.0, (DRUM_H - foot - 0.4) / 2.0, 0.0), Vector3(0.3, DRUM_H - foot - 0.4, 0.5), yaw)

	var label: Label3D = buildings.ads.neon_label("F\nI\nL\nM", 96, 0.023, 14, GOLD)
	label.line_spacing = -22.0
	label.position = base + DIAG * 0.27 + Vector3(0.0, height / 2.0, 0.0)
	label.rotation.y = yaw
	label.scale.x = 0.82
	label.set_meta("keep_visible", true)   # das Erkennungszeichen bleibt auch aus der Ferne lesbar (level_of_detail.gd)
	drum_deco.add_child(label)

	# Glühbirnen links und rechts der Buchstaben
	for s: float in [-1.0, 1.0]:
		var column := base + DIAG * 0.3 + right * (s * 1.08)
		parts.bulbs.bulb_row(column + Vector3(0.0, 0.3, 0.0), column + Vector3(0.0, height - 0.3, 0.0), 0.5, 0.1, DIAG)


## Roter Teppich mit Absperrkordeln von der Tür zur Straßenecke; auf den Pfosten Blitzlichter (Premieren-Gewitter,
## zufällig versetzt, zwei davon mit echtem Licht); goldene Sterne im Pflaster vor den Leinwänden.
static func _build_forecourt(ctx, drum_deco: Node3D, parts: Parts, blink_mesh: Mesh, blink_mat: Material) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var yaw := PI / 4.0
	var right := Vector3.UP.cross(DIAG)
	parts.red.box(DRUM + DIAG * 5.4 + Vector3(0.0, 0.02, 0.0), Vector3(2.4, 0.04, 3.8), yaw)
	for s: float in [-1.0, 1.0]:
		for d: float in [4.0, 5.5, 7.0]:
			var foot := DRUM + DIAG * d + right * (s * 1.5)
			parts.gold.box(foot + Vector3(0.0, 0.5, 0.0), Vector3(0.1, 1.0, 0.1), yaw)
			parts.gold.box(foot + Vector3(0.0, 0.03, 0.0), Vector3(0.34, 0.06, 0.34), yaw)
			var flash := LandmarkKit.deco(drum_deco, blink_mesh, blink_mat, foot + Vector3(0.0, 1.15, 0.0), false)
			var flash_light: OmniLight3D = null
			if d == 5.5:
				flash_light = LandmarkKit.omni(drum_deco, FLASH, 4.0, 7.0, foot + Vector3(0.0, 1.5, 0.0))
			ctx.lights.add_blink(flash, flash_light, rng.randf() * 2.0)
		parts.red.box(DRUM + DIAG * 5.5 + right * (s * 1.5) + Vector3(0.0, 0.86, 0.0), Vector3(0.07, 0.07, 3.0), yaw)
	for mirrored: bool in [false, true]:
		for i in 4:
			# Spitze zeigt im Bild nach oben (von der Kamera weg); right x up = nach oben
			parts.amber.star(_m(Vector3(HALL_MAX + 3.2, 0.03, -8.4 + float(i) * 2.4), mirrored), right, -DIAG, 0.8, 0.34)


## SHOWGIRLS (Nutzer 2026-10-14: Holo-Tänzerinnen im Vergnügungsviertel): 3D-Holo-Tänzerinnen aus effects/holo_dancer.gd.
##   * Vordach: zwei Showgirls links und rechts des FILM-Schilds (belegt etwa 26°–64°) auf der OBEREN Vordachstufe (dunkler
##     Ring zwischen Bernsteinscheibe r 3,85 und Stufenrand r 4,3, Oberkante 4,55 m); der Glühbirnenkranz (r 4,7) liegt
##     davor und darunter und wirkt als Rampenlicht. Bewusst NICHT auf der unteren Kante bei r 4,6: Dort liefen Füße und
##     Schienbeine durch die festen Birnen (alle 4°) und die Lauflicht-Birnen bei 5° und 85°. Rücken und Haar bleiben
##     ~0,3 m vor der Rotundenwand (r 3,6); Blick radial nach außen, damit die seitlich offenen Arme nicht in die Wand
##     tauchen (siehe unten).
##   * Walk of Fame: je ein Starlet auf dem mittleren Stern vor beiden Leinwand-Fassaden (siehe _build_forecourt).
## Eigene Gruppe am Platz, NICHT unter drum_deco: Die Rotunde ist eine Ruine, destruction._char würde sonst das Material
## überschreiben. Kein Licht (8 von 10 sind belegt), keine Kollision, KEIN Zug aus ctx.rng (Farbe und Takt aus dem Ortshash;
## Buchstaben und Blitzlicht-Versätze sind vorher gezogen).
static func _build_showgirls(parent: Node3D, center: Vector3) -> void:
	if not HoloDancer.available():
		return
	var girls := LandmarkKit.group(parent, "HoloPalastShowgirls", center)
	var deck := CANOPY_Y + CANOPY_H + 0.55   # Oberkante der oberen Stufe (_build_marquee: Zylinder r 4,3, 0,55 hoch)
	for deg: float in [5.0, 85.0]:
		var radial := Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg)))
		var foot := DRUM + radial * 4.05 + Vector3(0.0, deck + 0.02, 0.0)
		var key: int = hash(Vector3(center.x + foot.x, 11.0, center.z + foot.z))
		var girl := HoloDancer.create(girls, 2.4, posmod(key, HoloDancer.PALETTES.size()),
			float(posmod(key >> 5, 997)) / 997.0 * HoloDancer.LOOP, 0.85)
		if girl != null:
			girl.position = foot
			# Blick genau radial nach außen, NICHT halb zur Kamera: Der Tanz pendelt ±40° (HoloDancer.TURN), und im Umkehrpunkt
			# steht der linke Arm seitlich offen (~0,85 m). Mit 20° Kameradrehung zeigte er bei der 85°-Figur dann zur Rotunde
			# (Fingerspitzen bei r ~3,5, also in der Wand r 3,6); radial bleiben beide Hände bei r >= ~3,8.
			girl.rotation.y = atan2(radial.x, radial.z)

	# Walk of Fame: mittlerer Stern (vor dem mittleren Plakat), 3,2 m vor der Fassade – aus 50° Neigung liegt ihr Bild vor
	# dem Pflaster, nicht vor der Leinwand (Unterkante 4,2 m). Bewusst nur zwei Starlets: Budget der Wahrzeichen.
	for mirrored: bool in [false, true]:
		var star := _m(Vector3(HALL_MAX + 3.2, 0.05, -6.0), mirrored)
		var key: int = hash(Vector3(center.x + star.x, 13.0, center.z + star.z))
		var girl := HoloDancer.create(girls, 2.0, posmod(key, HoloDancer.PALETTES.size()),
			float(posmod(key >> 5, 997)) / 997.0 * HoloDancer.LOOP, 0.85)
		if girl != null:
			girl.position = star
			girl.rotation.y = 0.0 if mirrored else PI / 2.0   # aus der Fassade heraus


## Zwei Premieren-Suchscheinwerfer an den äußeren Enden des Dachs, gegeneinander geneigt -> die Strahlen kreuzen sich
## über dem Haus vor der Turmspitze.
static func _build_searchlights(mats: MaterialLibrary, deco: Node3D, parts: Parts) -> void:
	var housing := MeshFactory.cylinder(0.65, 1.2)
	var lens := MeshFactory.cylinder(0.55, 0.06)
	for mirrored: bool in [false, true]:
		var pos := _m(Vector3(2.0, ROOF_Y, -8.3), mirrored)
		var color := Color(0.95, 0.95, 1.0) if mirrored else PINK
		# zur Bildmitte hin und leicht von der Kamera weg geneigt
		var sideways := _m(Vector3(-DIAG.x, 0.0, DIAG.z), mirrored)
		var lean := (sideways * cos(deg_to_rad(15.0)) - DIAG * sin(deg_to_rad(15.0))).normalized()
		parts.trim.box(pos + Vector3(0.0, 0.25, 0.0), Vector3(1.5, 0.5, 1.5))
		var pivot := LandmarkKit.group(deco, "Searchlight", pos + Vector3(0.0, 1.0, 0.0))
		pivot.basis = Basis(Vector3.UP.cross(lean).normalized(), deg_to_rad(30.0))
		LandmarkKit.deco(pivot, housing, mats.metal, Vector3.ZERO)
		LandmarkKit.deco(pivot, lens, parts.glow(color, 5.0), Vector3(0.0, 0.62, 0.0), false)
		LandmarkKit.sky_beam(pivot, color, Vector3(0.0, 0.65, 0.0), 34.0, 0.5, 3.0, 1.2)
