extends RefCounted
## casino.gd – Wahrzeichen "PAGODE": Kasino-Hotel als fünfstöckige Pagode (einzelner Block, lot = 20 m, keine Zentrale).
## Aufbau von unten nach oben: Steinsockel, fünf schwarzrote Stockwerke, die nach oben schmaler werden, jedes mit
## einem weit ausladenden, geschwungenen Dach, dessen Ecken sich hochbiegen (eigenes ArrayMesh, KEIN Kistenstapel;
## karmesinrote Rippenziegel aus shaders/landmark_casino_tiles.gdshader), goldenen Gratbalken, rot-goldenem
## Lauflicht-Neon an jeder Traufe (shaders/landmark_casino_neon.gdshader), Windglocken an den Dachecken und
## Lampionketten unter den unteren Traufen. Obenauf ein goldener Ringmast (Sorin) mit Lichterketten und blinkender
## Spitze. Ausgelegt auf lot = 20 m (Traufe des untersten Dachs 16,6 m, mit Eckenschwung knapp 19 m breit), Gesamthöhe
## knapp 33 m – so bleibt das oberste Dach auch bei weitem Zoom im Bild.
## Zur Kamera hin (+X und +Z) steht je ein Ehrentor: Namenstafel "PAGODE" zwischen den Pfeilern, obenauf frei stehend
## das große rote Neon 賭場 (zur Kamera hochgekippt), darunter ein offenes Portal – Holo-Fransen am Querbalken, roter
## Teppich mit Goldkanten von der Tür über die Stufen bis zum Rand des Grundstücks, goldener Lichtteich davor – und
## zwei jadegrüne Holo-Drachen (Kopf mit offenem Maul, Hörner, Mähne, Klauen), die sich um ihre Säulen winden
## (hologram-Shader dreht sie, kein Skript).
## Die Kamera schaut 50° von oben: Unter den Traufen verschwinden die Wände fast ganz (1 m Überstand verdeckt rund
## 1,7 m Wand) – deshalb sitzen die leuchtenden Fensterbänder direkt über dem jeweils unteren Dach, Dachanstieg und
## Überstand sind auf die Stockwerkshöhe abgestimmt, und Schilder/Portale stehen VOR der untersten Traufe.
## Leuchtflächen sind bewusst gedämpft (Gold 0,55, Fenster 0,95, Traufen-Neon 1,4): Steht die Kamera dicht über den
## Dächern, brennt der Glow große helle Flächen sonst weiß aus.
## Gleichartige Kleinteile (Dächer, Traufbänder, Goldzier, Fenster, Säulen) werden je Material zu EINEM Mesh
## zusammengefasst, die Lampions sind zwei MultiMeshes: wenige Draw Calls, und die Sichtweiten-Begrenzung für
## Kleinkram (level_of_detail.gd) lässt das Wahrzeichen aus der Ferne vollständig.
## Fensterbänder und Eingangstür sind Shoji-Gitter (shaders/landmark_casino_shoji.gdshader: Papierfelder in
## verschiedenen Tönen, hinter denen Gästeschatten vorbeiziehen), die Teppiche laufen über shaders/carpet.gdshader
## (Flor, dunklere Laufspur in der Mitte, hellere nasse Kanten) – je ein eigenes ShaderMaterial, die Cache-
## Materialien der MaterialLibrary bleiben unverändert.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const NEON_SHADER := preload("res://shaders/landmark_casino_neon.gdshader")
const TILE_SHADER := preload("res://shaders/landmark_casino_tiles.gdshader")
const SHOJI_SHADER := preload("res://shaders/landmark_casino_shoji.gdshader")
const CARPET_SHADER := preload("res://shaders/carpet.gdshader")

const RED := Color(1.0, 0.1, 0.12)
const GOLD := Color(1.0, 0.72, 0.18)
const WARM := Color(1.0, 0.55, 0.2)
const JADE := Color(0.2, 1.0, 0.62)
const EMBER := Color(1.0, 0.32, 0.1)   # Bodenlicht: Orangerot (reines Rot kippt auf dem bläulichen Gehweg ins Magenta)
const CARPET := Color(0.95, 0.05, 0.08)
const SIGN_GOLD := Color(1.0, 0.85, 0.4)

const PLINTH_HALF := 7.4
const PLINTH_HEIGHT := 0.6
## Stockwerke von unten nach oben: halbe Breite, Höhe, Dachüberstand, Dachanstieg, Eckenschwung (hoch / nach außen)
const TIER_HALF: Array[float] = [6.2, 5.2, 4.4, 3.7, 3.0]
const TIER_HEIGHT: Array[float] = [6.0, 4.5, 4.3, 4.1, 3.9]
const TIER_OVERHANG: Array[float] = [2.1, 1.45, 1.35, 1.3, 1.25]
const ROOF_RISE: Array[float] = [1.0, 0.9, 0.85, 0.8, 3.0]
const ROOF_LIFT: Array[float] = [2.3, 1.9, 1.75, 1.6, 1.6]
const ROOF_REACH: Array[float] = [1.0, 0.8, 0.75, 0.7, 0.7]
const LANTERNS_PER_SIDE: Array[int] = [9, 7, 5]
const EAVE_DROP := 0.25
const SPIRE_HEIGHT := 6.6

## Dachfläche: Unterteilungen vom First zur Traufe und Stützstellen entlang einer Seite (zu den Ecken hin dichter,
## dort biegt sich das Dach hoch)
const ROOF_STEPS := 6
const ROOF_T: Array[float] = [-1.0, -0.966, -0.866, -0.707, -0.5, -0.259, 0.0, 0.259, 0.5, 0.707, 0.866, 0.966, 1.0]

## Körperdicke des Drachen entlang seiner Länge (u, Radius): dünner Schwanz, Leib, Hals, Kopf, Schnauze
const DRAGON_PROFILE: Array[Vector2] = [Vector2(0.0, 0.03), Vector2(0.12, 0.14), Vector2(0.35, 0.3), Vector2(0.78, 0.27),
	Vector2(0.86, 0.22), Vector2(0.92, 0.66), Vector2(0.975, 0.44), Vector2(1.0, 0.2)]


## Sammelt Dreiecke für EIN Mesh mit EINEM Material. tri() legt den Umlaufsinn selbst fest (Godot: Vorderseite im
## Uhrzeigersinn), indem es die Dreiecksnormale mit der gewünschten Blickrichtung vergleicht.
class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func add(point: Vector3, normal: Vector3, uv := Vector2.ZERO) -> int:
		vertices.append(point)
		normals.append(normal)
		uvs.append(uv)
		return vertices.size() - 1

	func tri(a: int, b: int, c: int, facing: Vector3) -> void:
		var geometric := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if geometric.dot(facing) > 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

	## Viereck a-b-c-d (umlaufend)
	func quad(a: int, b: int, c: int, d: int, facing: Vector3) -> void:
		tri(a, b, c, facing)
		tri(a, c, d, facing)

	func box(center: Vector3, size: Vector3) -> void:
		var half := size / 2.0
		for axis in 3:
			for dir: float in [-1.0, 1.0]:
				var normal := Vector3.ZERO
				normal[axis] = dir
				var du := Vector3.ZERO
				du[(axis + 1) % 3] = half[(axis + 1) % 3]
				var dv := Vector3.ZERO
				dv[(axis + 2) % 3] = half[(axis + 2) % 3]
				var mid := center + normal * half[axis]
				quad(add(mid - du - dv, normal), add(mid + du - dv, normal), add(mid + du + dv, normal), add(mid - du + dv, normal), normal)

	## Vierkantbalken zwischen zwei beliebigen Punkten (schräge Streben, gekippte Rahmen); die Enden bleiben offen
	func beam(from: Vector3, to: Vector3, thickness: float) -> void:
		var axis := (to - from).normalized()
		var helper := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var u := axis.cross(helper).normalized()
		var v := axis.cross(u).normalized()
		var around: Array[Vector3] = [u, v, -u, -v]
		var half := thickness / 2.0
		for face in 4:
			var normal: Vector3 = around[face]
			var across: Vector3 = around[(face + 1) % 4]
			quad(add(from + (normal - across) * half, normal), add(from + (normal + across) * half, normal),
				add(to + (normal + across) * half, normal), add(to + (normal - across) * half, normal), normal)

	## Spitzer Kegel mit wenigen Seiten (Hörner, Klauen, Barteln)
	func cone(base: Vector3, tip: Vector3, radius: float, sides: int) -> void:
		var axis := (tip - base).normalized()
		var helper := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var u := axis.cross(helper).normalized()
		var v := axis.cross(u).normalized()
		for k in sides:
			var from_dir := u * cos(TAU * k / sides) + v * sin(TAU * k / sides)
			var to_dir := u * cos(TAU * (k + 1) / sides) + v * sin(TAU * (k + 1) / sides)
			var normal := (from_dir + to_dir).normalized()
			tri(add(base + from_dir * radius, from_dir), add(base + to_dir * radius, to_dir), add(tip, normal), normal)

	## Quadratischer Rahmen aus vier Balken (Fensterband, Gesims, Geländer) um die Hochachse
	func ring(center: Vector3, half_extent: float, height: float, thickness: float) -> void:
		var length := half_extent * 2.0 + thickness
		for dir: float in [-1.0, 1.0]:
			box(center + Vector3(dir * half_extent, 0.0, 0.0), Vector3(thickness, height, length))
			box(center + Vector3(0.0, 0.0, dir * half_extent), Vector3(length, height, thickness))

	## Drehkörper um die Hochachse; profile = Punkte (Radius, Höhe) von unten nach oben, kantig schattiert
	func lathe(origin: Vector3, profile: Array[Vector2], segments: int) -> void:
		for j in profile.size() - 1:
			var low: Vector2 = profile[j]
			var high: Vector2 = profile[j + 1]
			var slope := (high - low).normalized()
			var first := vertices.size()
			for k in segments + 1:
				var angle := TAU * float(k) / segments
				var dir := Vector3(cos(angle), 0.0, sin(angle))
				var normal := dir * slope.y + Vector3.UP * -slope.x
				add(origin + dir * low.x + Vector3.UP * low.y, normal)
				add(origin + dir * high.x + Vector3.UP * high.y, normal)
			for k in segments:
				var a := first + k * 2
				quad(a, a + 1, a + 3, a + 2, normals[a])

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Geschwungenes Walmdach über einem Rechteck: outer = halbe Maße an der Traufe (x, z), inner = halbe Maße oben am
## Anschluss, rise = Anstieg von der Traufe zum Anschluss (hohl geschwungen: oben steil, unten flach),
## lift = so hoch biegen sich die Ecken, reach = so weit ziehen sie nach außen.
## s: 0 = oben, 1 = Traufe; t: -1 .. 1 entlang der Seite; Höhe 0 = Traufe in Seitenmitte.
class RoofShape:
	var outer: Vector2
	var inner: Vector2
	var rise: float
	var lift: float
	var reach: float

	func _init(p_outer: Vector2, p_inner: Vector2, p_rise: float, p_lift: float, p_reach: float) -> void:
		outer = p_outer
		inner = p_inner
		rise = p_rise
		lift = p_lift
		reach = p_reach

	static func side_normal(side: int) -> Vector3:
		match side & 3:
			0: return Vector3.RIGHT
			1: return Vector3.BACK
			2: return Vector3.LEFT
		return Vector3.FORWARD

	func point(side: int, s: float, t: float) -> Vector3:
		var corner := absf(t)
		var push := reach * s * s * pow(corner, 4.0)
		var half_x := lerpf(inner.x, outer.x, s) + push
		var half_z := lerpf(inner.y, outer.y, s) + push
		var normal := side_normal(side)
		var even := (side & 1) == 0
		var across := half_x if even else half_z
		var along := half_z if even else half_x
		var up := 1.0 - s
		var y := rise * (0.8 * up * up + 0.2 * up) + lift * s * s * pow(corner, 3.0)
		return normal * across + normal.cross(Vector3.UP) * (t * along) + Vector3(0.0, y, 0.0)

	func normal_at(side: int, s: float, t: float) -> Vector3:
		const STEP := 0.02
		var ds := point(side, minf(s + STEP, 1.0), t) - point(side, maxf(s - STEP, 0.0), t)
		var dt := point(side, s, minf(t + STEP, 1.0)) - point(side, s, maxf(t - STEP, -1.0))
		var normal := ds.cross(dt).normalized()
		return normal if normal.y > 0.0 else -normal


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var wall_mat: Material = mats.make(Color(0.17, 0.02, 0.03), 0.6, 0.1)
	var wood_mat: Material = mats.make(Color(0.55, 0.06, 0.06), 0.5, 0.1)
	var stone_mat: Material = mats.make(Color(0.13, 0.12, 0.14), 0.85, 0.0)
	var tile_mat := ShaderMaterial.new()
	tile_mat.shader = TILE_SHADER
	var gold_mat := _gold_material()
	var neon_mat := ShaderMaterial.new()
	neon_mat.shader = NEON_SHADER
	neon_mat.set_shader_parameter("color_edge", RED)
	neon_mat.set_shader_parameter("color_top", GOLD)
	neon_mat.set_shader_parameter("intensity", 1.4)

	# Alles Schmückende hängt an diesem Knoten: Koordinaten ab hier relativ zur Platzmitte
	var root := LandmarkKit.group(parent, "PagodeDeko", center)
	var tiles := Surface.new()
	var wood := Surface.new()
	var gold := Surface.new()
	var glow := Surface.new()
	var neon := Surface.new()
	var carpet := Surface.new()      # roter Teppich und rote Leuchtränder der Namenstafeln
	var door_glow := Surface.new()   # golden leuchtende Eingangstüren
	var red_lanterns: Array[Transform3D] = []
	var gold_lanterns: Array[Transform3D] = []
	var big_lanterns: Array[Vector3] = []   # die vier Torlampions: eigene Objekte statt MultiMesh-Instanzen

	# Steinsockel mit goldener Lichtkante
	LandmarkKit.solid_box(parent, "PagodeSockel", center, Vector3(PLINTH_HALF * 2.0, PLINTH_HEIGHT, PLINTH_HALF * 2.0), stone_mat)
	gold.ring(Vector3(0.0, PLINTH_HEIGHT - 0.06, 0.0), PLINTH_HALF + 0.02, 0.12, 0.1)

	var y := PLINTH_HEIGHT
	var apex := 0.0
	var top_shape: RoofShape = null
	var top_eave := 0.0
	for i in TIER_HALF.size():
		var half: float = TIER_HALF[i]
		var height: float = TIER_HEIGHT[i]
		var is_top := i == TIER_HALF.size() - 1
		LandmarkKit.solid_box(parent, "PagodeStock%d" % (i + 1), center + Vector3(0.0, y, 0.0), Vector3(half * 2.0, height, half * 2.0), wall_mat)

		# Leuchtendes Fensterband direkt über dem unteren Dach (nur das sieht die Kamera), davor rote Säulen,
		# darunter ein goldenes Geländer
		var band_low: float = y + (0.9 if i == 0 else ROOF_RISE[i - 1] - 0.15)
		var band_height: float = 2.7 if i == 0 else 2.2
		glow.ring(Vector3(0.0, band_low + band_height / 2.0, 0.0), half + 0.02, band_height, 0.1)
		wood.ring(Vector3(0.0, band_low + band_height + 0.15, 0.0), half + 0.12, 0.3, 0.3)
		var pillar_low: float = y if i == 0 else band_low - 0.05
		var pillar_height := band_low + band_height + 0.05 - pillar_low
		# (im Erdgeschoss bleibt vor den beiden Eingängen eine Lücke – dort stehen die Türpfosten)
		_colonnade(wood, pillar_low + pillar_height / 2.0, half + 0.14, maxi(3, roundi(half * 2.0 / 1.45)), Vector3(0.3, pillar_height, 0.3),
			2.1 if i == 0 else 0.0)
		gold.ring(Vector3(0.0, band_low + 0.5, 0.0), half + 0.32, 0.1, 0.08)

		# Geschwungenes Dach mit Neon-Traufe und goldenen Graten
		var eave_y := y + height - EAVE_DROP
		var inner_half: float = 0.3 if is_top else TIER_HALF[i + 1] - 0.05
		var shape := RoofShape.new(Vector2.ONE * (half + TIER_OVERHANG[i]), Vector2.ONE * inner_half, ROOF_RISE[i], ROOF_LIFT[i], ROOF_REACH[i])
		var origin := Vector3(0.0, eave_y, 0.0)
		_add_roof(tiles, shape, origin)
		_add_eave(neon, shape, origin, 0.24, 0.08, 0.16, 0.34)
		_add_ridges(gold, shape, origin, 0.34, 0.3)

		# Goldene Windglocke unter jeder hochgebogenen Dachecke
		for side in 4:
			var tip_point := origin + shape.point(side, 1.0, 1.0) + Vector3(0.0, -0.75, 0.0)
			gold_lanterns.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), tip_point))

		# Lampionkette unter der Traufe der unteren Dächer, abwechselnd rot und gold
		if i < LANTERNS_PER_SIDE.size():
			var count: int = LANTERNS_PER_SIDE[i]
			for side in 4:
				for k in count:
					var t := lerpf(-0.86, 0.86, float(k) / (count - 1))
					var hook := origin + shape.point(side, 1.0, t) + RoofShape.side_normal(side) * 0.16 + Vector3(0.0, -0.95, 0.0)
					if (k + side) % 2 == 0:
						red_lanterns.append(Transform3D(Basis.IDENTITY, hook))
					else:
						gold_lanterns.append(Transform3D(Basis.IDENTITY, hook))
		if is_top:
			apex = eave_y + ROOF_RISE[i]
			top_shape = shape
			top_eave = eave_y
		y += height

	# Goldener Ringmast (Sorin): Schale, Mast mit sieben Ringen, Flammenknauf, Kugel
	var profile: Array[Vector2] = [Vector2(1.05, -0.35), Vector2(1.05, 0.0), Vector2(0.85, 0.35), Vector2(0.4, 0.7), Vector2(0.22, 0.9),
		Vector2(0.17, 1.3)]
	for r in 7:
		var ring_y := 1.3 + r * 0.52
		var ring_radius := lerpf(0.82, 0.42, r / 6.0)
		for ring_point: Vector2 in [Vector2(0.17, 0.0), Vector2(ring_radius, 0.04), Vector2(ring_radius, 0.24), Vector2(0.17, 0.28)]:
			profile.append(ring_point + Vector2(0.0, ring_y))
	for knob_point: Vector2 in [Vector2(0.17, 5.0), Vector2(0.5, 5.32), Vector2(0.3, 5.72), Vector2(0.13, 5.96), Vector2(0.34, 6.16),
			Vector2(0.34, 6.32), Vector2(0.0, SPIRE_HEIGHT)]:
		profile.append(knob_point)
	gold.lathe(Vector3(0.0, apex, 0.0), profile, 12)
	var spire_top := apex + SPIRE_HEIGHT

	# Lichterketten vom Mast zu den vier Ecken des obersten Dachs (leicht durchhängend)
	for side in 4:
		var from := Vector3(0.0, apex + 4.85, 0.0)
		var to := Vector3(0.0, top_eave, 0.0) + top_shape.point(side, 1.0, 1.0) + Vector3(0.0, 0.35, 0.0)
		for k in 6:
			var f := (k + 1.0) / 7.0
			var bulb := from.lerp(to, f) - Vector3(0.0, sin(f * PI) * 0.9, 0.0)
			gold_lanterns.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.6), bulb))

	# Blinkende Spitze (Flugwarnlicht): großer roter Lichtball um die goldene Kugel
	var tip := LandmarkKit.deco(root, MeshFactory.sphere(0.62, 1.24), mats.emissive(RED, 6.0), Vector3(0.0, spire_top - 0.5, 0.0), false)
	var tip_light := LandmarkKit.omni(root, RED, 3.0, 12.0, Vector3(0.0, spire_top, 0.0))
	ctx.lights.add_blink(tip, tip_light, 0.0)

	# Ehrentore zur Kamera hin, je zwei Holo-Drachen als Wächter links und rechts
	var dragon := _dragon_mesh()
	var holo_left: Material = mats.hologram(JADE, 2.0, 0.5, 0.0, ctx.rng.randf() * 10.0)
	var holo_right: Material = mats.hologram(JADE, 2.0, -0.5, 0.0, ctx.rng.randf() * 10.0)
	# Holo-Fransen unter dem unteren Querbalken: das Portal bleibt offen, flimmert aber golden
	var fringe := QuadMesh.new()
	fringe.size = Vector2(6.3, 1.2)
	var fringe_mat: Material = mats.hologram(GOLD, 0.8, 0.0, 0.0, ctx.rng.randf() * 10.0)
	var disc_mat: Material = mats.make(Color(0.45, 0.3, 0.1), 0.4, 0.6)
	var surfaces := {"wood": wood, "gold": gold, "glow": glow, "tiles": tiles, "neon": neon, "carpet": carpet, "door": door_glow}
	var gate_distance := minf(lot / 2.0 - 1.05, 8.95)
	for normal: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var along := normal.cross(Vector3.UP)
		var at := normal * gate_distance
		var tag := "X" if normal.x > 0.0 else "Z"
		_build_gate(ctx, buildings, parent, root, center, normal, at, lot, surfaces, wood_mat, stone_mat)
		var veil := LandmarkKit.deco(root, fringe, fringe_mat, at + Vector3(0.0, 3.95, 0.0), false)
		veil.rotation.y = atan2(normal.x, normal.z)
		# Goldener Lichtteich vor dem Tor, zwei große rote Lampions im Durchgang
		LandmarkKit.omni(root, GOLD, 3.2, 9.0, at + normal * 1.2 + Vector3(0.0, 2.2, 0.0))
		for dir: float in [-1.0, 1.0]:
			# Die vier großen Torlampions wandern NICHT in die MultiMesh-Sammlung, sondern werden unten als eigene
			# Objekte gebaut (siehe dort) – sie sind die einzigen Lampions auf Schusshöhe.
			big_lanterns.append(at + along * dir * 2.75 + Vector3(0.0, 3.85, 0.0))
			var pedestal := LandmarkKit.solid_cylinder(parent, "PagodeDrachensockel_%s%d" % [tag, 0 if dir < 0.0 else 1],
				center + at - normal * 0.6 + along * dir * 5.9, 0.8, 0.9, stone_mat)
			# Scheibe, Goldmast (4,8 m) und Holo-Drache hängen am Sockel und gehen mit ihm – sauber anmeldbar.
			# Trefferhöhe bis zur Mastspitze (0,45 + 2,4 + 2,4 = 5,25 m), sonst schießt man durch den Mast hindurch.
			LandmarkKit.tag_prop_centered(pedestal, "pedestal", 0.9, 5.25)
			LandmarkKit.deco(pedestal, MeshFactory.cylinder(0.86, 0.1), disc_mat, Vector3(0.0, 0.42, 0.0), false)
			LandmarkKit.deco(pedestal, MeshFactory.cylinder(0.07, 4.8), gold_mat, Vector3(0.0, 0.45 + 2.4, 0.0), false)
			LandmarkKit.deco(pedestal, dragon, holo_left if dir < 0.0 else holo_right, Vector3(0.0, 0.45, 0.0), false)

	# Zusammengefasste Meshes (je Material eines)
	LandmarkKit.deco(root, tiles.commit(), tile_mat, Vector3.ZERO)
	LandmarkKit.deco(root, wood.commit(), wood_mat, Vector3.ZERO)
	LandmarkKit.deco(root, gold.commit(), gold_mat, Vector3.ZERO, false)
	# Fensterbänder, Teppich und Tür: eigene Shader (siehe Kopf); die Teppichmitte ist die Platzmitte (root),
	# die Bahnen laufen entlang +X und +Z, 3 m breit -> Laufspur ±0,5 m, heller Rand ab 1,2 m
	LandmarkKit.deco(root, glow.commit(), _shoji_material(WARM, Vector2(0.6, 0.55), 1.0, 0.2, 0.2, 0.07), Vector3.ZERO, false)
	LandmarkKit.deco(root, carpet.commit(), _carpet_material(CARPET, Vector2.ZERO, Vector2(1.0, 0.0), Vector2(0.0, 1.0),
		0.5, 1.2, 0.9, 1.3, 1.0), Vector3.ZERO, false)
	LandmarkKit.deco(root, door_glow.commit(), _shoji_material(GOLD, Vector2(0.4, 0.4), 1.6, 0.0, 0.1, 0.06), Vector3.ZERO, false)
	LandmarkKit.deco(root, neon.commit(), neon_mat, Vector3.ZERO, false)
	var lantern := SphereMesh.new()
	lantern.radius = 0.3
	lantern.height = 0.78
	lantern.radial_segments = 8
	lantern.rings = 4
	_add_lanterns(root, "PagodeLampionsRot", lantern, mats.emissive(RED, 2.0), red_lanterns)
	_add_lanterns(root, "PagodeLampionsGold", lantern, mats.emissive(GOLD, 1.9), gold_lanterns)
	# Die VIER großen Torlampions (Maßstab 1,5 -> 0,45 m Radius, 1,17 m hoch) hängen auf 3,85 m mitten im
	# Durchgang – die einzigen Lampions, an denen ein Schuss überhaupt vorbeikommt. Sie sind deshalb eigene
	# Objekte. Die rund 140 kleinen bleiben im MultiMesh und bleiben unantastbar: sie hängen in 4–24 m Höhe an
	# Traufen, Windglocken und der Turmspitze, werden nie getroffen, und einzeln gebaut kosteten sie genau den
	# einen Draw Call, für den die Sammlung existiert. Der Träger-Node steht auf Maßstab 1 und trägt die
	# vergrößerte Kugel als Kind: so wächst ein späterer Flammeneffekt am Lampion nicht um den Faktor 1,5 mit.
	for spot: Vector3 in big_lanterns:
		var big := LandmarkKit.group(root, "PagodeTorlampion", spot)
		LandmarkKit.tag_prop_centered(big, "lantern", 1.17)
		var ball := LandmarkKit.deco(big, lantern, mats.emissive(RED, 2.0), Vector3.ZERO, false)
		ball.scale = Vector3.ONE * 1.5
		# Als MultiMesh-Instanz hatte der Lampion keine Sichtweite; als eigenes 0,9-m-Mesh würde LevelOfDetail
		# ihn bei 80 m abschalten, während die 140 Geschwister im MultiMesh weiterleuchten. "keep_visible" hält
		# das Bild genau so, wie es war (Kosten: vier Meshes, die immer gezeichnet werden).
		ball.set_meta("keep_visible", true)

	# SHOWGIRL-ALLEE (Nutzer 2026-10-14: Holo-Tänzerinnen im Vergnügungsviertel): je Torseite zwei Paare 3D-Holo-Tänzerinnen
	# (effects/holo_dancer.gd) links und rechts des roten Teppichs, zwischen Lichtteich (d 10,15) und Platzrand (lot/2 = 26,5).
	# Abstände: Teppich-Goldkante bei ±1,63, Drachensockel bei along ±5,9 / d 8,35, Tor bei d 8,95 – die Arme einer 2,4-m-Figur
	# reichen etwa 1 m. Je eine flache Projektorscheibe OHNE Collider (NavMesh-Buckel-Falle), Leuchtring unter der Glow-Schwelle,
	# kein Licht. KEIN Zug aus ctx.rng (Takt aus dem Ortshash; holo_left, holo_right und fringe sind oben gezogen).
	# Farbsatz 2 = Rot-Gold. Eigene Gruppe unter PagodeDeko (keine Ruine, destruction._char trifft sie nicht).
	if HoloDancer.available():
		var girls := LandmarkKit.group(root, "PagodeShowgirls", Vector3.ZERO)
		var disc_glow: Material = mats.emissive(GOLD, 1.2)
		for normal: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			var along := normal.cross(Vector3.UP)
			for d: float in [14.5, 21.0]:
				if d > lot / 2.0 - 1.5:
					continue   # kleineres Grundstück: Die Figur stünde am Platzrand
				for side: float in [-1.0, 1.0]:
					var foot := normal * d + along * (side * 3.1)
					LandmarkKit.deco(girls, MeshFactory.cylinder(0.55, 0.12), disc_mat, foot + Vector3(0.0, 0.06, 0.0), false)
					LandmarkKit.deco(girls, MeshFactory.cylinder(0.42, 0.04), disc_glow, foot + Vector3(0.0, 0.14, 0.0), false)
					var key: int = hash(Vector3(center.x + foot.x, 7.0, center.z + foot.z))
					var girl := HoloDancer.create(girls, 2.4, 2, float(posmod(key >> 5, 997)) / 997.0 * HoloDancer.LOOP, 0.9)
					if girl != null:
						girl.position = foot + Vector3(0.0, 0.16, 0.0)
						# zu den Gästen auf dem Platz, leicht zum Teppich gedreht
						girl.rotation.y = atan2(normal.x, normal.z) + side * 0.3

	# Warmes Rot und Gold auf Gehweg und Dächern: drei Lichter am Boden, zwei in halber Höhe zur Kamera hin
	# (mit gut 5 m Abstand zu den Dachecken – dichter dran brennen sie helle Flecken in die Ziegel)
	var edge := lot / 2.0 - 0.7
	LandmarkKit.omni(root, EMBER, 2.2, 10.0, Vector3(edge, 2.6, edge))
	LandmarkKit.omni(root, EMBER, 2.4, 10.0, Vector3(edge, 2.6, -edge + 1.5))
	LandmarkKit.omni(root, EMBER, 2.4, 10.0, Vector3(-edge + 1.5, 2.6, edge))
	LandmarkKit.omni(root, RED, 1.6, 18.0, Vector3(11.5, 13.5, 11.5))
	LandmarkKit.omni(root, GOLD, 1.5, 18.0, Vector3(9.0, 23.5, 9.0))

	return {"hq_body": null, "label_height": center.y + spire_top}


# ==============================================================================
#  BAUTEILE
# ==============================================================================

## Ehrentor vor der untersten Traufe: zwei runde Pfeiler, zwei Querbalken, dazwischen (etwas vorgezogen) die
## Namenstafel "PAGODE", obenauf ein kleines geschwungenes Dach und darüber frei stehend das große Neon 賭場.
## Dahinter Treppe zum Sockel, roter Teppich von der Tür bis zum Grundstücksrand und die leuchtende Eingangstür.
static func _build_gate(ctx, buildings, parent: Node3D, root: Node3D, center: Vector3, normal: Vector3, at: Vector3, lot: float,
		surfaces: Dictionary, wood_mat: Material, stone_mat: Material) -> void:
	var wood: Surface = surfaces["wood"]
	var gold: Surface = surfaces["gold"]
	var glow: Surface = surfaces["glow"]
	var carpet: Surface = surfaces["carpet"]
	var along := normal.cross(Vector3.UP)
	var tag := "X" if normal.x > 0.0 else "Z"
	for dir: float in [-1.0, 1.0]:
		var foot := at + along * dir * 3.9
		LandmarkKit.solid_cylinder(parent, "PagodeTorpfeiler_%s%d" % [tag, 0 if dir < 0.0 else 1], center + foot, 0.36, 7.9, wood_mat)
		gold.box(foot + Vector3(0.0, 0.3, 0.0), Vector3(0.95, 0.6, 0.95))
		gold.box(foot + Vector3(0.0, 4.35, 0.0), Vector3(0.9, 0.22, 0.9))
	wood.box(at + Vector3(0.0, 4.7, 0.0), MeshFactory.wall_box(8.8, 0.5, 0.55, normal))
	wood.box(at + Vector3(0.0, 7.85, 0.0), MeshFactory.wall_box(9.4, 0.5, 0.62, normal))
	# Leuchtschwelle zwischen den Pfeilern
	glow.box(at + Vector3(0.0, 0.03, 0.0), MeshFactory.wall_box(6.9, 0.06, 0.22, normal))

	# Namenstafel: schwarze Platte, goldener Rahmen, innen ein roter Leuchtrand, große Leuchtschrift zur Straße.
	# Die Tafel steht 0,3 m VOR der Torachse und das Tordach ist schmal: So verdeckt die Dachtraufe aus der
	# 50°-Kamera nichts von der Schrift.
	var board_mid := at + normal * 0.3 + Vector3(0.0, 6.25, 0.0)
	LandmarkKit.deco(root, MeshFactory.box(MeshFactory.wall_box(7.3, 2.5, 0.3, normal)), ctx.materials.make(Color(0.03, 0.02, 0.03), 0.5, 0.2), board_mid)
	for dir: float in [-1.0, 1.0]:
		gold.box(board_mid + Vector3(0.0, dir * 1.25, 0.0), MeshFactory.wall_box(7.6, 0.16, 0.42, normal))
		gold.box(board_mid + along * dir * 3.72, MeshFactory.wall_box(0.16, 2.5, 0.42, normal))
		carpet.box(board_mid + normal * 0.15 + Vector3(0.0, dir * 1.1, 0.0), MeshFactory.wall_box(7.2, 0.1, 0.06, normal))
		carpet.box(board_mid + normal * 0.15 + along * dir * 3.55, MeshFactory.wall_box(0.1, 2.3, 0.06, normal))
	var label: Label3D = buildings.ads.neon_label("PAGODA", 96, 0.0183, 16, SIGN_GOLD)
	label.position = board_mid + normal * 0.2 - Vector3(0.0, 0.05, 0.0)
	label.rotation.y = atan2(normal.x, normal.z)
	root.add_child(label)

	# Tordach (schmal und leicht zum Haus gerückt, siehe oben)
	var deep := 0.55
	var wide := 5.3
	var outer := Vector2(deep, wide) if absf(normal.x) > 0.0 else Vector2(wide, deep)
	var inner := Vector2(0.06, wide - 1.3) if absf(normal.x) > 0.0 else Vector2(wide - 1.3, 0.06)
	var shape := RoofShape.new(outer, inner, 0.95, 0.85, 0.25)
	var origin := at - normal * 0.2 + Vector3(0.0, 8.2, 0.0)
	_add_roof(surfaces["tiles"], shape, origin)
	_add_eave(surfaces["neon"], shape, origin, 0.2, 0.05, 0.12, 0.18)
	_add_ridges(gold, shape, origin, 0.24, 0.2, 0.25)
	var ridge := origin + Vector3(0.0, shape.rise + 0.08, 0.0)
	gold.box(ridge, MeshFactory.wall_box((wide - 1.3) * 2.0 + 0.5, 0.3, 0.3, normal))

	# Dach-Neon 賭場 ("Spielhaus"): frei stehend über dem Tor, 25° nach hinten gekippt – schaut der Kamera entgegen.
	# Ein dünner goldener Rahmen mit Streben zum First trägt es.
	var tilt := deg_to_rad(25.0)
	var sign_mid := at - normal * 0.1 + Vector3(0.0, 8.2 + 0.95 + 1.9, 0.0)
	var lean := Vector3.UP * cos(tilt) - normal * sin(tilt)
	var back := (normal * cos(tilt) + Vector3.UP * sin(tilt)) * -0.12
	var kanji: Label3D = buildings.ads.neon_label("賭場", 128, 0.026, 16, RED)
	kanji.position = sign_mid
	kanji.rotation.y = atan2(normal.x, normal.z)
	kanji.rotation.x = -tilt
	root.add_child(kanji)
	var low_mid := sign_mid + back - lean * 1.6
	var high_mid := sign_mid + back + lean * 1.6
	gold.beam(low_mid - along * 3.3, low_mid + along * 3.3, 0.15)
	gold.beam(high_mid - along * 3.3, high_mid + along * 3.3, 0.15)
	for dir: float in [-1.0, 1.0]:
		gold.beam(low_mid + along * dir * 3.3, high_mid + along * dir * 3.3, 0.15)
		gold.beam(ridge + along * dir * 2.6, low_mid + along * dir * 2.6, 0.12)
		gold.beam(ridge + along * dir * 2.6, high_mid + along * dir * 2.6, 0.12)

	# Treppe zum Sockel (unterste Stufe mit Kollision, damit niemand durch die Stufen läuft)
	var step := LandmarkKit.solid_box(parent, "PagodeTreppe_%s" % tag, center + normal * (PLINTH_HALF + 0.6), MeshFactory.wall_box(5.4, 0.3, 1.2, normal), stone_mat)
	LandmarkKit.deco(step, MeshFactory.box(MeshFactory.wall_box(5.4, 0.3, 0.6, normal)), stone_mat, normal * -0.3 + Vector3(0.0, 0.3, 0.0))

	# Roter Teppich: von der Tür über Sockel und Stufen bis zum Rand des Grundstücks, goldene Kanten.
	# Abschnitte (x = Anfang, y = Ende, z = Höhe der Trittfläche), dazwischen die Setzstufen.
	var door_out: float = TIER_HALF[0] + 0.1
	var runs: Array[Vector3] = [Vector3(door_out, PLINTH_HALF + 0.6, PLINTH_HEIGHT), Vector3(PLINTH_HALF + 0.6, PLINTH_HALF + 1.2, 0.3),
		Vector3(PLINTH_HALF + 1.2, lot / 2.0, 0.0)]
	for run: Vector3 in runs:
		var mid := normal * ((run.x + run.y) / 2.0) + Vector3(0.0, run.z + 0.02, 0.0)
		carpet.box(mid, MeshFactory.wall_box(3.0, 0.04, run.y - run.x, normal))
		if run.z > 0.0:
			carpet.box(normal * (run.y + 0.02) + Vector3(0.0, run.z - 0.15, 0.0), MeshFactory.wall_box(3.0, 0.3, 0.04, normal))
		for dir: float in [-1.0, 1.0]:
			gold.box(mid + along * dir * 1.56 + Vector3(0.0, 0.01, 0.0), MeshFactory.wall_box(0.14, 0.06, run.y - run.x, normal))
			if run.z > 0.0:
				gold.box(normal * (run.y + 0.03) + along * dir * 1.56 + Vector3(0.0, run.z - 0.15, 0.0), MeshFactory.wall_box(0.14, 0.3, 0.06, normal))

	# Eingangstür: eigene, kräftig golden leuchtende Fläche mit dunklem Sprossengitter, Sturz und Pfosten
	var door_surface: Surface = surfaces["door"]
	var door := normal * door_out + Vector3(0.0, PLINTH_HEIGHT + 1.75, 0.0)
	door_surface.box(door, MeshFactory.wall_box(3.4, 3.5, 0.16, normal))
	wood.box(door + normal * 0.1, MeshFactory.wall_box(0.16, 3.5, 0.08, normal))
	for bar_y: float in [-0.6, 0.75]:
		wood.box(door + normal * 0.1 + Vector3(0.0, bar_y, 0.0), MeshFactory.wall_box(3.4, 0.1, 0.08, normal))
	gold.box(door + Vector3(0.0, 1.85, 0.0), MeshFactory.wall_box(4.0, 0.22, 0.3, normal))
	for dir: float in [-1.0, 1.0]:
		wood.box(door + along * dir * 1.85, MeshFactory.wall_box(0.34, 3.7, 0.34, normal))


## Dachfläche (shaders/landmark_casino_tiles.gdshader): je Seite ein eigenes Gitter (an den Graten entsteht so eine Kante), Normalen aus der Flächenform
static func _add_roof(surf: Surface, shape: RoofShape, origin: Vector3) -> void:
	var columns := ROOF_T.size()
	for side in 4:
		var first := surf.vertices.size()
		var along := RoofShape.side_normal(side).cross(Vector3.UP)
		for row in ROOF_STEPS + 1:
			var s := float(row) / ROOF_STEPS
			for t: float in ROOF_T:
				# UV.x in Metern entlang der Seite: daran hängen die Ziegelrippen im Shader
				var point := shape.point(side, s, t)
				surf.add(origin + point, shape.normal_at(side, s, t), Vector2(point.dot(along), s))
		for row in ROOF_STEPS:
			for column in columns - 1:
				var a := first + row * columns + column
				surf.quad(a, a + 1, a + columns + 1, a + columns, surf.normals[a])


## Leuchtband entlang der Traufe (folgt dem Eckenschwung): Ober- und Innenseite (UV.y = 1, gold), Außen- und
## Unterseite (UV.y = 0, rot). UV.x läuft in Metern um das Dach – daran hängt das Lauflicht im Shader.
static func _add_eave(surf: Surface, shape: RoofShape, origin: Vector3, inward: float, outward: float, above: float, below: float) -> void:
	var distance := 0.0
	var previous := origin + shape.point(0, 1.0, -1.0)
	for side in 4:
		var first := surf.vertices.size()
		var side_out := RoofShape.side_normal(side)
		for t: float in ROOF_T:
			var point := origin + shape.point(side, 1.0, t)
			distance += point.distance_to(previous)
			previous = point
			# an den Ecken auf Gehrung: Richtung der Diagonalen (Länge Wurzel 2)
			var out := side_out
			if t >= 1.0:
				out += RoofShape.side_normal(side + 1)
			elif t <= -1.0:
				out += RoofShape.side_normal(side + 3)
			var top_in := point - out * inward + Vector3(0.0, above, 0.0)
			var top_out := point + out * outward + Vector3(0.0, above, 0.0)
			var low_out := point + out * outward - Vector3(0.0, below, 0.0)
			var low_in := point - out * inward - Vector3(0.0, below, 0.0)
			surf.add(top_in, Vector3.UP, Vector2(distance, 1.0))
			surf.add(top_out, Vector3.UP, Vector2(distance, 1.0))
			surf.add(top_out, out.normalized(), Vector2(distance, 0.0))
			surf.add(low_out, out.normalized(), Vector2(distance, 0.0))
			surf.add(low_out, Vector3.DOWN, Vector2(distance, 0.0))
			surf.add(low_in, Vector3.DOWN, Vector2(distance, 0.0))
			surf.add(low_in, -out.normalized(), Vector2(distance, 1.0))
			surf.add(top_in, -out.normalized(), Vector2(distance, 1.0))
		for column in ROOF_T.size() - 1:
			var a := first + column * 8
			for face in 4:
				var b := a + face * 2
				surf.quad(b, b + 1, b + 9, b + 8, surf.normals[b])


## Goldene Gratbalken auf den vier Dachkanten, laufen zur Ecke hin schmaler aus und enden in einer hochgebogenen Spitze
static func _add_ridges(surf: Surface, shape: RoofShape, origin: Vector3, width: float, height: float, tip_length := 0.5) -> void:
	const STEPS := 8
	for side in 4:
		var points: Array[Vector3] = []
		for j in STEPS + 1:
			points.append(origin + shape.point(side, float(j) / STEPS, 1.0))
		var last := points[STEPS]
		points.append(last + (last - points[STEPS - 1]).normalized() * tip_length + Vector3(0.0, 0.22, 0.0))
		var run := points[STEPS] - points[0]
		var lateral := Vector3(run.x, 0.0, run.z).normalized().cross(Vector3.UP)
		var first := surf.vertices.size()
		for j in points.size():
			var tangent := (points[mini(j + 1, points.size() - 1)] - points[maxi(j - 1, 0)]).normalized()
			var up := lateral.cross(tangent).normalized()
			if up.y < 0.0:
				up = -up
			var taper := lerpf(1.0, 0.5, float(j) / STEPS) if j <= STEPS else 0.2
			var left := points[j] - lateral * width * taper / 2.0
			var right := points[j] + lateral * width * taper / 2.0
			var low := Vector3(0.0, -0.06, 0.0)
			var high := up * height * taper
			surf.add(left + high, up)
			surf.add(right + high, up)
			surf.add(right + high, lateral)
			surf.add(right + low, lateral)
			surf.add(left + low, -lateral)
			surf.add(left + high, -lateral)
			surf.add(right + low, -up)
			surf.add(left + low, -up)
		for j in points.size() - 1:
			var a := first + j * 8
			for face in 4:
				var b := a + face * 2
				surf.quad(b, b + 1, b + 9, b + 8, surf.normals[b])


## Säulenreihe rings um ein Stockwerk (Ecksäulen inklusive). door_gap > 0: Auf den beiden Eingangsseiten (+X, +Z)
## bleibt in der Mitte eine Lücke dieser halben Breite frei – sonst stünden Säulen mitten vor der Tür.
static func _colonnade(surf: Surface, y_mid: float, half_extent: float, per_side: int, size: Vector3, door_gap := 0.0) -> void:
	for side in 4:
		var normal := RoofShape.side_normal(side)
		var along := normal.cross(Vector3.UP)
		for k in per_side:
			var t := -1.0 + 2.0 * float(k) / per_side
			if side < 2 and absf(t * half_extent) < door_gap:
				continue
			surf.box(normal * half_extent + along * (t * half_extent) + Vector3(0.0, y_mid, 0.0), size)


static func _add_lanterns(root: Node3D, node_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


## Gold, das auch im Dunkeln als Gold zu erkennen ist: beleuchtbar (Toon wie der Rest) plus sanftes Eigenleuchten
## (nur 0,55: Grate, Ringe und Mast sind große Flächen, mehr brennt aus der Nähe cremeweiß aus)
static func _gold_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.62, 0.16)
	mat.roughness = 0.35
	mat.metallic = 0.3
	mat.emission_enabled = true
	mat.emission = GOLD
	mat.emission_energy_multiplier = 0.55
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


## Shoji-Fensterband bzw. -Tür (shaders/landmark_casino_shoji.gdshader): Sprossengitter (grid = Feldraster, mullion =
## Sprossenbreite) mit unterschiedlich hellen Papierfeldern (1 ± tone_spread), hinter denen in shadow_share der Felder
## langsam Gästeschatten vorbeiziehen. Je Aufruf ein eigenes ShaderMaterial – kein Cache-Material der MaterialLibrary
## wird verändert. Das Gitter liegt in Weltkoordinaten relativ zum Instanzursprung (root = Platzmitte).
static func _shoji_material(color: Color, grid: Vector2, glow: float, shadow_share: float, tone_spread: float,
		mullion: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHOJI_SHADER
	mat.set_shader_parameter("paper_color", color)
	mat.set_shader_parameter("grid", grid)
	mat.set_shader_parameter("mullion", mullion)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("tone_spread", tone_spread)
	mat.set_shader_parameter("shadow_share", shadow_share)
	return mat


## Roter Teppich (shaders/carpet.gdshader): Flor, dunklere Laufspur (±lane_half) und hellerer Rand (ab edge_start).
## lane_center = Teppichmitte in MESH-Koordinaten (der Shader addiert MODEL_MATRIX[3]), lane_dir_a/b = Laufrichtungen
## der Bahnen in der xz-Ebene, lane_top = nur Flächen bis zu dieser Höhe über dem Ursprung bekommen Spur und Rand
## (Setzstufen und die senkrechten Tafel-Leuchtränder bleiben gleichmäßig hell). Eigenes ShaderMaterial je Aufruf.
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


## Holo-Drache: Schlauch entlang einer Spirale um die Säule (Schwanz unten, Kopf oben nach außen gereckt), mit
## gezacktem Rückenkamm (am Hals als hohe Mähne), großem, etwas flachem Kopf mit aufgeklapptem Unterkiefer,
## zwei nach hinten geschwungenen Hörnern, Mähnenzacken, Barteln und zwei Paar Klauenbeinen – aus der Ferne soll
## er als Drache und nicht als Wurm zu lesen sein. Der hologram-Shader dreht ihn um die Hochachse.
static func _dragon_mesh() -> ArrayMesh:
	const RINGS := 44
	const SIDES := 8
	var surf := Surface.new()
	var centers: Array[Vector3] = []
	var radii: Array[float] = []
	for j in RINGS + 1:
		var u := float(j) / RINGS
		var head := clampf((u - 0.84) / 0.16, 0.0, 1.0)
		var angle := u * TAU * 1.8
		var orbit := lerpf(1.1, 0.75, u) + head * head * 0.3
		var height := 0.1 + 5.0 * (minf(u, 0.84) + maxf(u - 0.84, 0.0) * 0.3)
		centers.append(Vector3(cos(angle) * orbit, height, sin(angle) * orbit))
		radii.append(_profile(DRAGON_PROFILE, u))
	var sides: Array[Vector3] = []
	var ups: Array[Vector3] = []
	var tangents: Array[Vector3] = []
	for j in RINGS + 1:
		var tangent := (centers[mini(j + 1, RINGS)] - centers[maxi(j - 1, 0)]).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		tangents.append(tangent)
		sides.append(side)
		ups.append(side.cross(tangent).normalized())
		# der Kopf ist flacher als breit
		var flat := lerpf(1.0, 0.78, clampf((float(j) / RINGS - 0.86) / 0.06, 0.0, 1.0))
		for k in SIDES + 1:
			var phi := TAU * float(k) / SIDES
			var dir := sides[j] * cos(phi) + ups[j] * sin(phi) * flat
			surf.add(centers[j] + dir * radii[j], dir.normalized())
	for j in RINGS:
		for k in SIDES:
			var a := j * (SIDES + 1) + k
			surf.quad(a, a + 1, a + SIDES + 2, a + SIDES + 1, surf.normals[a])
	# Schnauze schließen
	var snout := surf.add(centers[RINGS] + tangents[RINGS] * 0.12, tangents[RINGS])
	for k in SIDES:
		surf.tri(snout, RINGS * (SIDES + 1) + k, RINGS * (SIDES + 1) + k + 1, tangents[RINGS])

	# Unterkiefer: kurzer zweiter Schlauch vom Schädel zur Schnauze, nach unten aufgeklappt (offenes Maul)
	const JAW_RINGS := 4
	const JAW_SIDES := 6
	var skull := roundi(RINGS * 0.92)
	var jaw_first := surf.vertices.size()
	var jaw_tip := centers[RINGS] + tangents[RINGS] * 0.1
	for j in JAW_RINGS + 1:
		var f := float(j) / JAW_RINGS
		var mid := centers[skull].lerp(jaw_tip, f) - ups[skull] * (0.25 + 0.7 * f)
		var jaw_radius := lerpf(0.42, 0.1, f)
		for k in JAW_SIDES + 1:
			var phi := TAU * float(k) / JAW_SIDES
			var dir := sides[skull] * cos(phi) + ups[skull] * sin(phi) * 0.6
			surf.add(mid + dir * jaw_radius, dir.normalized())
	for j in JAW_RINGS:
		for k in JAW_SIDES:
			var a := jaw_first + j * (JAW_SIDES + 1) + k
			surf.quad(a, a + 1, a + JAW_SIDES + 2, a + JAW_SIDES + 1, surf.normals[a])

	# Rückenkamm: Zickzack aus hohen und niedrigen Zacken, an Hals und Hinterkopf als hohe Mähne
	var crest := surf.vertices.size()
	for j in RINGS + 1:
		var u := float(j) / RINGS
		var tall := 0.6 if u > 0.8 else 0.34
		var spike := (tall if j % 2 == 0 else 0.08) * clampf(u * 5.0, 0.0, 1.0) * clampf((1.0 - u) * 12.0, 0.0, 1.0)
		surf.add(centers[j] + ups[j] * radii[j] * 0.8, sides[j])
		surf.add(centers[j] + ups[j] * (radii[j] + spike), sides[j])
	for j in RINGS:
		var a := crest + j * 2
		surf.quad(a, a + 1, a + 3, a + 2, surf.normals[a])

	for dir: float in [-1.0, 1.0]:
		# Hörner: dreiseitige Kegel, gut 1 m lang, nach hinten oben geschwungen
		var horn := centers[skull] + ups[skull] * radii[skull] * 0.55 + sides[skull] * dir * radii[skull] * 0.45
		surf.cone(horn, horn - tangents[skull] * 0.85 + ups[skull] * 0.65 + sides[skull] * dir * 0.2, 0.15, 3)
		# Mähnenzacken seitlich am Hinterkopf
		for j: int in [skull - 3, skull - 2, skull - 1]:
			var cheek := centers[j] + sides[j] * dir * radii[j] * 0.8
			surf.cone(cheek, cheek + sides[j] * dir * 0.5 - tangents[j] * 0.55 + ups[j] * 0.1, 0.12, 3)
		# Barteln an der Schnauze
		var lip := centers[RINGS - 1] + sides[RINGS - 1] * dir * radii[RINGS - 1] * 0.8
		surf.cone(lip, lip + sides[RINGS - 1] * dir * 0.7 + tangents[RINGS - 1] * 0.45 - ups[RINGS - 1] * 0.4, 0.07, 3)
		# Zwei Paar Beine mit je drei Klauen (das innere Bein greift zur Säule)
		for u: float in [0.35, 0.65]:
			var j := roundi(RINGS * u)
			var hip := centers[j] + sides[j] * dir * radii[j] * 0.7 - ups[j] * radii[j] * 0.3
			var foot := hip + (sides[j] * dir * 0.8 - ups[j] * 0.45 + tangents[j] * 0.35).normalized() * 0.7
			surf.cone(hip, foot, 0.17, 3)
			for claw: float in [-1.0, 0.0, 1.0]:
				var reach := (tangents[j] * (0.6 + 0.2 * (1.0 - absf(claw))) + sides[j] * 0.5 * claw - ups[j] * 0.45).normalized()
				surf.cone(foot - reach * 0.12, foot + reach * 0.32, 0.08, 3)
	return surf.commit()


## Stückweise linear zwischen Stützpunkten (x aufsteigend)
static func _profile(points: Array[Vector2], x: float) -> float:
	for i in points.size() - 1:
		if x <= points[i + 1].x:
			return lerpf(points[i].y, points[i + 1].y, inverse_lerp(points[i].x, points[i + 1].x, x))
	return points[points.size() - 1].y
