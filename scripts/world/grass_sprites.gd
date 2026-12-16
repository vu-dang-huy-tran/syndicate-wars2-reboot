extends RefCounted
## grass_sprites.gd – GRASBÜSCHEL auf allen Grünflächen (Nutzerwunsch 2026-09-27: „Grassprites an allen Grünflächen“):
## Zentralpark (park.gd), Grünanlagen und Dachgärten (block_builder.gd) und die im Missionseditor gemalten
## Grasflächen (surface_paint.gd). Jedes Büschel ist ein Quad mit dem Halm-Shader (shaders/grass_tuft.gdshader:
## Y-Billboard, Wind, Eigenleuchten), gestreut als MultiMesh je Kachel von höchstens TILE Metern, damit die
## Sichtweite (VISIBLE_RANGE) kachelweise greift – aus der Vogelperspektive sieht man nur die nahen.
##
## Gestreut wird auf einem verwackelten Gitter (SPACING), nicht rein zufällig: gleichmäßige Dichte ohne Klumpen und
## Löcher. keep(x, z) entscheidet je Stelle, ob dort Gras wächst (Wege, Teich, Hügel, Rand, andere Sorte) –
## die Wege der Rasenflächen zeichnet sonst nur der Rasen-Shader, und darauf stünde Gras. Der Würfel ist EIGEN (aus
## der Weltlage der Fläche) – kein Zug aus dem Stadt-RNG, die Stadt bleibt bitgleich.
##
## Kosten: ein Draw Call je sichtbarer Kachel, 4 Ecken je Büschel; keine Kollision, kein Schatten.

const TUFT_SHADER := preload("res://shaders/grass_tuft.gdshader")
const Config = preload("res://scripts/config.gd")

const SPACING := 1.0           # Gitterweite in Metern; davon bleibt je nach Horst-Rauschen 30–100 % stehen
const CLUMP_SCALE := 5.5       # Größe der dichten Horste und lichten Stellen (Meter)
const JITTER := 0.45           # Verwackeln je Achse (Anteil der Gitterweite)
const TILE := 32.0             # Kantenlänge einer MultiMesh-Kachel
const VISIBLE_RANGE := 110.0   # ab hier sind die Büschel aus (die Spielkamera steht 12–70 m über dem Boden)
const TUFT_SIZE := Vector2(0.9, 0.85)    # Breite x Höhe eines Büschels (Quad), je Büschel 0,75–1,25-fach

static var _mesh: QuadMesh
static var _material: ShaderMaterial


static func release() -> void:
	_mesh = null
	_material = null


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = TUFT_SHADER
	return _material


static func _quad() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = TUFT_SIZE
		_mesh.center_offset = Vector3(0.0, TUFT_SIZE.y / 2.0, 0.0)   # Fuß des Büschels im Ursprung
	return _mesh


## Büschel auf einem Rechteck streuen. Alles in den Koordinaten von parent: center/half = Mitte und halbe Kanten
## (x, z), y = Höhe der Oberfläche; height(x, z) -> float ersetzt y, wenn gültig (Gelände, gemalte Flächen).
## keep(x, z) -> bool: wächst hier Gras? world_seed: Weltlage der Fläche für den eigenen Würfel.
## Liefert die Zahl der Büschel.
static func scatter(parent: Node3D, center: Vector2, half: Vector2, y: float, keep: Callable, world_seed: Vector2,
		height := Callable()) -> int:
	var total := 0
	var tiles_x := maxi(1, ceili(half.x * 2.0 / TILE))
	var tiles_z := maxi(1, ceili(half.y * 2.0 / TILE))
	var tile_size := Vector2(half.x * 2.0 / tiles_x, half.y * 2.0 / tiles_z)
	for tz in tiles_z:
		for tx in tiles_x:
			var lo := center - half + Vector2(tile_size.x * tx, tile_size.y * tz)
			total += _tile(parent, Rect2(lo, tile_size), y, keep, world_seed, height)
	return total


## Weiches Wertrauschen 0..1 (bilinear mit Smoothstep) für die Horste
static func _clump(x: float, z: float) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1.0, iz)
	var c := _hash2(ix, iz + 1.0)
	var d := _hash2(ix + 1.0, iz + 1.0)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


static func _hash2(x: float, z: float) -> float:
	var v := sin(x * 127.1 + z * 311.7) * 43758.5453
	return v - floorf(v)


static func _tile(parent: Node3D, rect: Rect2, y: float, keep: Callable, world_seed: Vector2, height: Callable) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi((world_seed.x + rect.position.x) * 10.0), 6113, roundi((world_seed.y + rect.position.y) * 10.0)))
	var mid := rect.get_center()
	var xforms: Array[Transform3D] = []
	var gx := rect.position.x + SPACING * 0.5
	while gx < rect.end.x:
		var gz := rect.position.y + SPACING * 0.5
		while gz < rect.end.y:
			var x := gx + rng.randf_range(-JITTER, JITTER) * SPACING
			var z := gz + rng.randf_range(-JITTER, JITTER) * SPACING
			var s := rng.randf_range(0.75, 1.25)
			var roll := rng.randf()
			gz += SPACING
			# HORSTE: ein weiches Rauschen (CLUMP_SCALE) entscheidet, wie viele Büschel hier stehen – dichte Inseln,
			# lichte Stellen dazwischen, statt eines gestempelten Rasters
			var wx := world_seed.x + x
			var wz := world_seed.y + z
			if roll > 0.3 + 0.75 * _clump(wx / CLUMP_SCALE, wz / CLUMP_SCALE):
				continue
			if not rect.has_point(Vector2(x, z)) or not bool(keep.call(x, z)):
				continue
			s *= 0.85 + 0.3 * _clump(wz / CLUMP_SCALE + 3.1, wx / CLUMP_SCALE + 7.7)
			var h := float(height.call(x, z)) if height.is_valid() else y
			xforms.append(Transform3D(Basis().scaled(Vector3(s, s * rng.randf_range(0.85, 1.15), s)),
				Vector3(x - mid.x, h, z - mid.y)))
		gx += SPACING
	if xforms.is_empty():
		return 0
	# Von hinten nach vorn für den Standard-Blickwinkel: Die Büschel schreiben keine Tiefe (grass_tuft.gdshader),
	# innerhalb der Kachel gilt die Reihenfolge der Instanzen
	var yaw := deg_to_rad(Config.CAMERA_YAW_DEG)
	var forward := Vector2(-sin(yaw), -cos(yaw))
	xforms.sort_custom(func(a: Transform3D, b: Transform3D) -> bool:
		return forward.dot(Vector2(a.origin.x, a.origin.z)) > forward.dot(Vector2(b.origin.x, b.origin.z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _quad()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = "GrassTufts"
	node.multimesh = mm
	node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(mid.x, 0.0, mid.y)
	node.visibility_range_end = VISIBLE_RANGE
	node.visibility_range_end_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.set_meta("grass_tufts", true)
	parent.add_child(node)
	return xforms.size()
