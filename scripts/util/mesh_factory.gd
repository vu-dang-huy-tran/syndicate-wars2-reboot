extends RefCounted
## mesh_factory.gd – Kleine Helfer zum Erzeugen von Meshes, Mesh-Instanzen, Lichtern und Kollisionskörpern.
## Gleiche Formen teilen sich EIN Mesh-Objekt (Cache nach Maßen): Dann fasst der Renderer gleiche Teile mit gleichem
## Material (Balkone, Klimageräte, Laternen, Lampions ...) automatisch zu einem Draw Call zusammen, und der Stadtbau
## legt nicht zehntausende identische Meshes an. Die gelieferten Meshes deshalb NICHT nachträglich verändern.

static var _cache := {}


## Statische Referenzen vor dem Beenden freigeben (sonst meldet Godot beim Herunterfahren Lecks).
static func release() -> void:
	_cache.clear()


static func box(size: Vector3) -> BoxMesh:
	var key := "b|%.3f|%.3f|%.3f" % [size.x, size.y, size.z]
	var mesh: BoxMesh = _cache.get(key)
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		_cache[key] = mesh
	return mesh


static func cylinder(radius: float, height: float) -> CylinderMesh:
	var key := "c|%.3f|%.3f" % [radius, height]
	var mesh: CylinderMesh = _cache.get(key)
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		# dünne Stangen und Masten brauchen keine 64 Segmente
		mesh.radial_segments = 8 if radius < 0.12 else (16 if radius < 0.6 else 32)
		mesh.rings = 1
		_cache[key] = mesh
	return mesh


## Ring (Auswahlringe, Schwebekränze). Liegt flach in der XZ-Ebene.
static func torus(inner_radius: float, outer_radius: float, rings := 20, segments := 8) -> TorusMesh:
	var key := "o|%.3f|%.3f|%d|%d" % [inner_radius, outer_radius, rings, segments]
	var mesh: TorusMesh = _cache.get(key)
	if mesh == null:
		mesh = TorusMesh.new()
		mesh.inner_radius = inner_radius
		mesh.outer_radius = outer_radius
		mesh.rings = rings
		mesh.ring_segments = segments
		_cache[key] = mesh
	return mesh


## Liegende Fläche in der XZ-Ebene (Bodenflecken, Markierungen).
static func plane(size: Vector2) -> PlaneMesh:
	var key := "p|%.3f|%.3f" % [size.x, size.y]
	var mesh: PlaneMesh = _cache.get(key)
	if mesh == null:
		mesh = PlaneMesh.new()
		mesh.size = size
		_cache[key] = mesh
	return mesh


## Konischer Zylinder (Laternenmasten, Rohre): oben und unten verschieden dick.
static func tapered_cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var key := "t|%.3f|%.3f|%.3f" % [top_radius, bottom_radius, height]
	var mesh: CylinderMesh = _cache.get(key)
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.top_radius = top_radius
		mesh.bottom_radius = bottom_radius
		mesh.height = height
		mesh.radial_segments = 8 if maxf(top_radius, bottom_radius) < 0.12 else 16
		mesh.rings = 1
		_cache[key] = mesh
	return mesh


## Sichtbarer Lichtkegel (light_beam.gdshader): wie tapered_cylinder, aber OHNE Deckel – ein additiver
## Deckel wäre am Boden eine helle Scheibe und am Scheinwerfer ein heller Punkt, beides ohne Tiefe gezeichnet.
static func beam_cone(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var key := "bc|%.3f|%.3f|%.3f" % [top_radius, bottom_radius, height]
	var mesh: CylinderMesh = _cache.get(key)
	if mesh == null:
		mesh = CylinderMesh.new()
		mesh.top_radius = top_radius
		mesh.bottom_radius = bottom_radius
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 1
		mesh.cap_top = false
		mesh.cap_bottom = false
		_cache[key] = mesh
	return mesh


static func sphere(radius: float, height: float) -> SphereMesh:
	var key := "s|%.3f|%.3f" % [radius, height]
	var mesh: SphereMesh = _cache.get(key)
	if mesh == null:
		mesh = SphereMesh.new()
		mesh.radius = radius
		mesh.height = height
		if radius < 0.5:
			mesh.radial_segments = 16
			mesh.rings = 8
		_cache[key] = mesh
	return mesh


## MeshInstance3D mit Material-Override. Leuchtende Teile werfen meist keinen Schatten.
static func instance(mesh: Mesh, mat: Material, pos: Vector3, casts_shadow := true) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	mesh_instance.position = pos
	if not casts_shadow:
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_instance


## Lichtlache (Config.LIGHT_POOLS): flaches Quad auf dem Boden vor einer Leuchtquelle. at = Position der Quelle
## (nur x/z zählen), normal = Fassadenrichtung, floor_y = Bodenhöhe im selben Koordinatenraum, radius = halbe
## Ausdehnung; along > 0 macht daraus einen Streifen dieser Länge entlang der Fassade (Ladenfronten).
static func light_pool(mat: Material, at: Vector3, normal: Vector3, floor_y: float, radius: float, along := 0.0) -> MeshInstance3D:
	var size := Vector2(along, radius * 2.0) if along > 0.0 else Vector2(radius * 2.0, radius * 2.0)
	var pos := Vector3(at.x, floor_y + 0.035, at.z) + normal * radius * 0.6
	var pool := instance(plane(size), mat, pos, false)
	pool.name = "LightPool"
	if mat != null and mat.has_meta("wet_streak") and Vector2(normal.x, normal.z).length_squared() > 0.25:
		# LICHTLACHE MIT SPUR (shaders/light_pool_streak.gdshader, material_library.light_pool): Der Shader liest die
		# Fassadennormale aus der lokalen +Z-Achse und zeichnet nur Knoten mit scale.y = 2 (die Fläche ist flach, das
		# Bild ändert sich dadurch nicht; Lachen ohne Fassade wie der Landeplatz bleiben rund). Das Quad und die runde
		# Textur sind symmetrisch – trocken sieht die gedrehte Lache aus wie vorher. Wer rotation oder scale später von
		# Hand setzt, verstellt die Spur.
		pool.rotation.y = atan2(normal.x, normal.z)
		pool.scale.y = 2.0
		pool.extra_cull_margin = 12.0   # die Spur reicht bis gut 10 m aus dem Quad heraus zur Kamera hin
	elif along > 0.0 and absf(normal.x) > 0.5:
		pool.rotation.y = PI / 2.0  # Streifen entlang der Fassade, nicht quer dazu
	pool.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pool.add_to_group("light_pools")  # Grafik-Panel: alle auf einmal schalten
	return pool


static func omni_light(color: Color, energy: float, light_range: float, pos: Vector3) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.position = pos
	return light


## StaticBody3D mit Box-Mesh (Optik) und Box-Kollision (Raycasts, Physik, NavMesh).
static func static_box(box_name: String, size: Vector3, pos: Vector3, mat: Material, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0

	var hull := instance(box(size), mat, Vector3.ZERO)
	hull.set_meta("hull", true)   # der Baukörper selbst – advertising_builder räumt vor Werbetafeln nie daran herum
	body.add_child(hull)

	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	body.add_child(collision)
	return body


## Box-Größe für ein Objekt an einer Fassade: (Breite entlang der Wand, Höhe, Tiefe nach außen).
static func wall_box(width: float, height: float, depth: float, normal: Vector3) -> Vector3:
	return Vector3(depth, height, width) if absf(normal.x) > 0.0 else Vector3(width, height, depth)


## Halbe Gebäudetiefe in Richtung der Fassaden-Normalen.
static func facade_half_extent(size: Vector3, normal: Vector3) -> float:
	return size.x / 2.0 if absf(normal.x) > 0.0 else size.z / 2.0


## Halbe Breite der Fassade quer zur Normalen.
static func side_half_length(size: Vector3, normal: Vector3) -> float:
	return size.z / 2.0 if absf(normal.x) > 0.0 else size.x / 2.0
