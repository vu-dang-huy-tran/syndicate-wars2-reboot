extends RefCounted
## figure_meshes.gd – Formen der Figuren (humanoid_builder.gd): glatte Lofts aus Querschnitten statt Kugeln und Röhren.
## Seit das Spiel in voller Auflösung rendert (Config.PIXEL_SCALE 1), sah man jede Kugel und jede achteckige Röhre.
##
## Ein Loft ist ein Stapel waagrechter Querschnitte [Höhe, halbe Breite, halbe Tiefe, Versatz nach vorn (-Z),
## Eckigkeit, Faltentiefe] (die letzten drei dürfen fehlen). Zwischen den Querschnitten wird mit Catmull-Rom
## verfeinert – weiche Profile ohne Knicke. Die Eckigkeit macht aus der Ellipse eine Superellipse (2 = Ellipse,
## 3 = abgerundetes Rechteck), die Faltentiefe wellt den Umfang (Faltenwurf an Mänteln und Roben). Die Normalen
## kommen aus der fertigen Fläche, damit Kuppeln, Schrägen und Falten richtig schattiert sind.
## Jedes Mesh hat genau EINE Fläche (verkohlte Figuren tauschen das Material per material_override; mit mehreren
## Flächen meldete Godot beim Entfernen Fehler). Alle Meshes werden zwischen den Figuren geteilt.
## Maße wie im humanoid_builder: 1,8 m große Figur, Blick nach -Z; der Builder skaliert mit s.

const SIDES := 20      # Ecken je Querschnitt
const SUBDIVIDE := 2   # eingeschobene Querschnitte je Abschnitt

## Kopf um seinen Mittelpunkt (Mann; Frauen skaliert der Builder). Kinn vorn unten, Hinterkopf ausladend,
## Gesicht leicht abgeflacht.
const HEAD_RINGS := [
	[-0.128, 0.016, 0.016, -0.05],
	[-0.118, 0.044, 0.044, -0.046, 2.2],
	[-0.095, 0.066, 0.072, -0.028, 2.3],
	[-0.06, 0.08, 0.092, -0.012, 2.35],
	[-0.02, 0.09, 0.103, 0.0, 2.3],
	[0.02, 0.097, 0.108, 0.004, 2.2],
	[0.06, 0.097, 0.108, 0.008, 2.1],
	[0.095, 0.085, 0.097, 0.011],
	[0.118, 0.055, 0.066, 0.012],
	[0.128, 0.004, 0.004, 0.012],
]

static var _cache := {}


## Ein einzelner Loft als Mesh (siehe Kopfkommentar). first/last: nur diese Querschnitte bauen, die Nachbarn
## außerhalb bestimmen trotzdem den Verlauf (Rumpfteile in verschiedenen Materialien stoßen glatt aneinander).
static func loft(key: String, rings: Array, arc_from := 0.0, arc_to := 360.0, cap_top := false, cap_bottom := false,
		origin := Vector3.ZERO, folds := 0.0, first := 0, last := -1) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	return build(key, [sheet(rings, arc_from, arc_to, cap_top, cap_bottom, origin, folds, first, last)])


## Eckpunkte, Normalen und Dreiecke jedes gebauten Meshes: [PackedVector3Array, PackedVector3Array, PackedInt32Array].
## Für den Staub des Molecular Dissolvers (effects/dissolve_fx.gd) – surface_get_arrays läse sie sonst langsam von der
## Grafikkarte zurück. Kostet nur Referenzen auf Arrays, die beim Bauen ohnehin entstehen.
static var arrays_of := {}


## Mehrere Lofts (sheet()) zu einem Mesh mit einer Fläche. lods = false: ohne Detailstufen (face_marks – eine
## vereinfachte, dünne Haut vor dem Kopf fiele sonst stellenweise hinter die Haut). Trägt ein Teil Punktfarben ("c"),
## bekommt das Mesh eine Farbspur (Teile ohne werden weiß aufgefüllt) – face_marks schreibt dort Mann/Frau hinein.
static func build(key: String, sheets: Array, lods := true) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var any_color := false
	var indices := PackedInt32Array()
	for part: Dictionary in sheets:
		var offset := vertices.size()
		vertices.append_array(part["v"])
		normals.append_array(part["n"])
		if part.has("c"):
			colors.append_array(part["c"])
			any_color = true
		else:
			for k in (part["v"] as PackedVector3Array).size():
				colors.append(Color.WHITE)
		var part_indices: PackedInt32Array = part["i"]
		for index in part_indices:
			indices.append(index + offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if any_color:
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	# Detailstufen: Der Renderer nimmt je nach Bildgröße eine vereinfachte Fassung (jede Stufe etwa halb so viele
	# Dreiecke) – ferne Figuren kosten so kaum mehr als die alten Kugel-Figuren.
	var mesh: ArrayMesh
	if lods:
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(25.0, 60.0, [])
		mesh = importer.get_mesh()
	else:
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = mesh
	arrays_of[mesh] = [vertices, normals, indices]
	return mesh


## Fläche eines Lofts: {"v", "n", "i"}. arc_from/arc_to in Grad (0 = vorn, 90 = rechts); ein Teilbogen ergibt eine
## offene Fläche. folds: Wellen je Vollkreis (die Tiefe steht im Querschnitt). origin wird von allen Punkten abgezogen.
static func sheet(rings: Array, arc_from := 0.0, arc_to := 360.0, cap_top := false, cap_bottom := false,
		origin := Vector3.ZERO, folds := 0.0, first := 0, last := -1) -> Dictionary:
	if last < 0:
		last = rings.size() - 1
	var profile: Array[PackedFloat32Array] = []
	for i in range(first, last):
		for k in SUBDIVIDE + 1:
			profile.append(_interpolate(rings, i, float(k) / float(SUBDIVIDE + 1)))
	profile.append(_ring(rings[last]))
	var closed := absf(arc_to - arc_from) >= 359.9
	# Falten brauchen mindestens vier Ecken je Welle, sonst zerfasern sie zu Zacken
	var sides := maxi(SIDES, ceili(folds * 4.0 * absf(arc_to - arc_from) / 360.0))
	var columns := sides + 1
	var rows := profile.size()
	var v := PackedVector3Array()
	for ring in profile:
		for c in columns:
			v.append(_point(ring, deg_to_rad(lerpf(arc_from, arc_to, float(c) / sides)), folds) - origin)

	# Normalen aus den Nachbarpunkten, nach außen gedreht (weg von der Mittelachse des Querschnitts)
	var n := PackedVector3Array()
	n.resize(v.size())
	for r in rows:
		var ring := profile[r]
		var center := Vector3(0.0, ring[0], ring[3]) - origin
		var tip := maxf(ring[1], ring[2]) < 0.003
		var neighbour := profile[r - 1] if r > 0 else profile[mini(r + 1, rows - 1)]
		for c in columns:
			var i := r * columns + c
			if tip:
				n[i] = Vector3.UP if ring[0] > neighbour[0] else Vector3.DOWN
				continue
			var c_prev := c - 1 if c > 0 else (sides - 1 if closed else 0)
			var c_next := c + 1 if c < sides else (1 if closed else sides)
			var du := v[r * columns + c_next] - v[r * columns + c_prev]
			var dv := v[mini(r + 1, rows - 1) * columns + c] - v[maxi(r - 1, 0) * columns + c]
			var normal := du.cross(dv)
			var outward := v[i] - center
			if normal.length_squared() < 1e-14:
				normal = outward
			if normal.dot(outward) < 0.0:
				normal = -normal
			n[i] = normal.normalized()

	# Godot: Vorderseite im Uhrzeigersinn -> die Rechte-Hand-Normale des Dreiecks zeigt nach INNEN
	var idx := PackedInt32Array()
	for r in rows - 1:
		for c in sides:
			var a := r * columns + c
			var b := a + 1
			var d := a + columns
			var e := d + 1
			var facing := (v[e] - v[a]).cross(v[d] - v[b]).dot(n[a] + n[b] + n[d] + n[e])
			if facing > 0.0:
				idx.append_array(PackedInt32Array([a, d, b, b, d, e]))
			else:
				idx.append_array(PackedInt32Array([a, b, d, b, e, d]))
	if cap_bottom:
		_cap(v, n, idx, 0, sides, profile[0], profile[0][0] > profile[1][0], origin)
	if cap_top:
		_cap(v, n, idx, (rows - 1) * columns, sides, profile[rows - 1], profile[rows - 1][0] > profile[rows - 2][0], origin)
	return {"v": v, "n": n, "i": idx}


## Fläche verschieben/drehen/skalieren (mehrere Teile in EIN Mesh backen, spart Draw Calls).
static func transformed(part: Dictionary, xform: Transform3D) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var normal_basis := xform.basis.inverse().transposed()
	var src_v: PackedVector3Array = part["v"]
	var src_n: PackedVector3Array = part["n"]
	for i in src_v.size():
		v.append(xform * src_v[i])
		n.append((normal_basis * src_n[i]).normalized())
	var idx: PackedInt32Array = part["i"]
	if xform.basis.determinant() < 0.0:  # gespiegelt: Umlaufsinn umdrehen
		idx = idx.duplicate()
		for t in range(0, idx.size(), 3):
			var swap := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = swap
	return {"v": v, "n": n, "i": idx}


## Ellipsoid als Fläche (Nase, Ohren, Augen …) mit Durchmessern size um center.
static func blob(center: Vector3, size: Vector3) -> Dictionary:
	var rings := []
	for t: float in [-1.0, -0.8, -0.45, 0.0, 0.45, 0.8, 1.0]:
		var r := sqrt(maxf(1.0 - t * t, 0.0))
		rings.append([t * 0.5, maxf(r * 0.5, 0.002), maxf(r * 0.5, 0.002)])
	return transformed(sheet(rings), Transform3D(Basis.from_scale(size), center))


## Flacher Deckel über dem Querschnitt, der bei Index start beginnt (eigene Punkte: harte Kante, z. B. Schuhsohle).
static func _cap(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, start: int, sides: int,
		ring: PackedFloat32Array, up: bool, origin: Vector3) -> void:
	var normal := Vector3.UP if up else Vector3.DOWN
	var center := v.size()
	v.append(Vector3(0.0, ring[0], ring[3]) - origin)
	n.append(normal)
	var rim := v.size()
	for c in sides + 1:
		v.append(v[start + c])
		n.append(normal)
	for c in sides:
		if (v[rim + c] - v[center]).cross(v[rim + c + 1] - v[center]).dot(normal) > 0.0:
			idx.append_array(PackedInt32Array([center, rim + c + 1, rim + c]))
		else:
			idx.append_array(PackedInt32Array([center, rim + c, rim + c + 1]))


## Querschnitt vervollständigen: [Höhe, halbe Breite, halbe Tiefe, Versatz, Eckigkeit, Faltentiefe].
static func _ring(ring: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 2.0, 0.0])
	for k in ring.size():
		out[k] = ring[k]
	return out


## Catmull-Rom zwischen Querschnitt i und i+1 (Höhe linear, damit die Reihenfolge erhalten bleibt).
static func _interpolate(rings: Array, i: int, t: float) -> PackedFloat32Array:
	var p0 := _ring(rings[maxi(i - 1, 0)])
	var p1 := _ring(rings[i])
	var p2 := _ring(rings[i + 1])
	var p3 := _ring(rings[mini(i + 2, rings.size() - 1)])
	var out := PackedFloat32Array([lerpf(p1[0], p2[0], t), 0.0, 0.0, 0.0, 0.0, 0.0])
	var t2 := t * t
	var t3 := t2 * t
	for k in range(1, 6):
		out[k] = 0.5 * (2.0 * p1[k] + (p2[k] - p0[k]) * t + (2.0 * p0[k] - 5.0 * p1[k] + 4.0 * p2[k] - p3[k]) * t2
			+ (3.0 * p1[k] - p0[k] - 3.0 * p2[k] + p3[k]) * t3)
	out[1] = maxf(out[1], 0.0005)
	out[2] = maxf(out[2], 0.0005)
	out[4] = maxf(out[4], 1.2)
	return out


## Punkt auf der (Super-)Ellipse des Querschnitts beim Winkel a (0 = vorn -Z, 90° = rechts +X).
static func _point(ring: PackedFloat32Array, a: float, folds: float) -> Vector3:
	var sx := sin(a)
	var cz := -cos(a)
	var e := 2.0 / ring[4]
	var x := signf(sx) * pow(absf(sx), e) * ring[1]
	var z := signf(cz) * pow(absf(cz), e) * ring[2]
	if folds > 0.0 and ring[5] != 0.0:
		var k := 1.0 + ring[5] * sin(a * folds)
		x *= k
		z *= k
	return Vector3(x, ring[0], z + ring[3])


# ==============================================================================
#  KÖRPERTEILE
# ==============================================================================

## Kopf um den Mittelpunkt (0, 0, 0) samt Nase und Ohren (ein Mesh, ein Draw Call).
static func head() -> ArrayMesh:
	if _cache.has("head"):
		return _cache["head"]
	return build("head", [sheet(HEAD_RINGS, 0.0, 360.0, false, true), blob(Vector3(0.0, -0.022, -0.104), Vector3(0.024, 0.042, 0.032)),
		blob(Vector3(0.097, -0.004, 0.012), Vector3(0.022, 0.052, 0.036)),
		blob(Vector3(-0.097, -0.004, 0.012), Vector3(0.022, 0.052, 0.036))])


## Gesicht um den Kopfmittelpunkt: zwei dünne Häute, die 2,5 mm vor der Kopfform liegen (Augenpartie mit Brauen;
## Nase und Mund). Was darauf zu sehen ist, malt shaders/face_marks.gdshader (MaterialLibrary.face_paint()) aus
## den Gesichtskoordinaten – Augen, Brauen, Höhlenschatten, Mund, mit der Entfernung auf Sprite-Lesbarkeit
## vergröbert. Früher saßen hier vier Kügelchen von 1–2 cm, die schon bei ZOOM_MIN unter einen Bildpunkt fielen.
## Ohne Detailstufen: 233 Punkte, 384 Dreiecke (die vier Kügelchen hatten 588 Punkte und 960 Dreiecke).
## eyes = false: nur Nase und Mund – unter der Leuchtbrille (visor "glasses", 2 mm vor dem Kopf) läge die
## Augenpartie sonst VOR dem Glas und dunkelte das Leuchtband an den Augen ab.
## female: Frauengesicht (schmalere, gewölbte Brauen statt des geraden Strichs, kürzerer, gerader Mund, leichtere
## Schatten). Der Shader liest es aus der Punktfarbe (COLOR.r = 1) – dasselbe Material für alle, höchstens vier
## geteilte Meshes.
static func face_marks(eyes := true, female := false) -> ArrayMesh:
	var key := ("face_marks" if eyes else "face_marks_mouth") + ("_f" if female else "")
	if _cache.has(key):
		return _cache[key]
	var tint := Color(1.0 if female else 0.0, 1.0, 1.0)
	var parts := [_face_skin(-0.04, 0.04, -0.09, -0.024, 8, 6, tint)]
	if eyes:
		parts.append(_face_skin(-0.08, 0.08, -0.024, 0.062, 16, 9, tint))
	return build(key, parts, false)


## Gitter über dem Kopf (HEAD_RINGS) im Bereich x0..x1, y0..y1, um LIFT nach außen gehoben. Die Punkte liegen auf der
## glatten Kopfform; die Kanten des Kopf-Meshes liegen innerhalb davon, die Haut also immer davor.
static func _face_skin(x0: float, x1: float, y0: float, y1: float, cols: int, rows: int, tint: Color) -> Dictionary:
	const LIFT := 0.0025
	const E := 0.001
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var colors := PackedColorArray()
	for r in rows + 1:
		var y := lerpf(y0, y1, float(r) / rows)
		for c in cols + 1:
			var x := lerpf(x0, x1, float(c) / cols)
			var normal := (_head_front(x + E, y) - _head_front(x - E, y)).cross(_head_front(x, y + E) - _head_front(x, y - E))
			normal = (normal if normal.z < 0.0 else -normal).normalized()
			v.append(_head_front(x, y) + normal * LIFT)
			n.append(normal)
			colors.append(tint)
	var idx := PackedInt32Array()
	for r in rows:
		for c in cols:
			var a := r * (cols + 1) + c
			var b := a + 1
			var d := a + cols + 1
			var e := d + 1
			# Vorderseite im Uhrzeigersinn (siehe sheet()): Rechte-Hand-Normale zeigt in den Kopf
			if (v[b] - v[a]).cross(v[d] - v[a]).dot(n[a]) < 0.0:
				idx.append_array(PackedInt32Array([a, b, d, b, e, d]))
			else:
				idx.append_array(PackedInt32Array([a, d, b, b, d, e]))
	return {"v": v, "n": n, "i": idx, "c": colors}


## Vorderster Punkt der glatten Kopfform (HEAD_RINGS, wie sheet() sie verfeinert) bei Breite x und Höhe y.
static func _head_front(x: float, y: float) -> Vector3:
	var i := 0
	while i < HEAD_RINGS.size() - 2 and y > HEAD_RINGS[i + 1][0]:
		i += 1
	var ring := _interpolate(HEAD_RINGS, i, clampf((y - HEAD_RINGS[i][0]) / (HEAD_RINGS[i + 1][0] - HEAD_RINGS[i][0]), 0.0, 1.0))
	var across := pow(minf(absf(x) / ring[1], 0.999), ring[4])
	return Vector3(x, y, -ring[2] * pow(1.0 - across, 1.0 / ring[4]) + ring[3])


## Schulterplatte(n) der rechten (side = 1) bzw. linken Seite (-1), nach außen geneigt, als EIN Mesh um den
## Befestigungspunkt. layered: eine zweite, kleinere Platte tiefer und weiter außen (gestaffelte Panzerung).
static func pauldron_set(size: Vector3, side: float, layered: bool, tilt := 0.42) -> ArrayMesh:
	var key := "pauldron_%.3f_%.3f_%.3f_%d_%s_%.2f" % [size.x, size.y, size.z, int(side), layered, tilt]
	if _cache.has(key):
		return _cache[key]
	var plate := _plate_sheet()
	var parts := [transformed(plate, Transform3D(Basis(Vector3.BACK, -side * tilt) * Basis.from_scale(size), Vector3.ZERO))]
	if layered:
		var lower := Basis(Vector3.BACK, -side * (tilt + 0.36)) * Basis.from_scale(size * Vector3(0.85, 0.85, 0.92))
		parts.append(transformed(plate, Transform3D(lower, Vector3(side * size.x * 0.22, -size.x * 0.28, 0.0))))
	return build(key, parts)


## Glied am Drehpunkt (y = 0), reicht length nach unten. Die Enden laufen rund über das Gelenk hinaus, damit beim
## Beugen keine Röhrenkante zu sehen ist. kind formt die Muskeln: thigh, shin (Wade hinten), upper_arm, forearm.
static func limb(kind: String, top: float, bottom: float, length: float) -> ArrayMesh:
	var key := "limb_%s_%.3f_%.3f_%.3f" % [kind, top, bottom, length]
	if _cache.has(key):
		return _cache[key]
	var l := length
	var rings: Array
	match kind:
		"thigh":
			rings = [[0.035, top * 0.75, top * 0.8], [0.0, top, top * 1.05], [-0.3 * l, top * 1.02, top * 1.07, -0.004],
				[-0.7 * l, lerpf(top, bottom, 0.72), lerpf(top, bottom, 0.72) * 1.04], [-l, bottom, bottom * 1.02],
				[-l - 0.03, bottom * 0.72, bottom * 0.72]]
		"shin":
			rings = [[0.025, top * 0.8, top * 0.82], [0.0, top, top * 1.04], [-0.22 * l, top * 1.06, top * 1.22, 0.012],
				[-0.5 * l, lerpf(top, bottom, 0.45), lerpf(top, bottom, 0.45) * 1.1, 0.006], [-0.85 * l, bottom * 1.02, bottom * 1.05],
				[-l, bottom * 0.98, bottom], [-l - 0.02, bottom * 0.7, bottom * 0.7]]
		"upper_arm":
			rings = [[0.03, top * 0.75, top * 0.8], [0.0, top, top * 1.02], [-0.35 * l, top * 1.04, top * 1.1],
				[-0.8 * l, lerpf(top, bottom, 0.8), lerpf(top, bottom, 0.8) * 1.04], [-l, bottom, bottom],
				[-l - 0.025, bottom * 0.75, bottom * 0.75]]
		_:  # forearm: am Ellbogen kräftig, zum Handgelenk flach
			rings = [[0.025, top * 0.8, top * 0.85], [0.0, top * 0.98, top * 1.04], [-0.25 * l, top * 1.0, top * 1.12],
				[-0.7 * l, lerpf(top, bottom, 0.7) * 0.96, lerpf(top, bottom, 0.7) * 1.06], [-l, bottom * 0.9, bottom * 1.06],
				[-l - 0.02, bottom * 0.65, bottom * 0.75]]
	return loft(key, rings, 0.0, 360.0, true, true)


## Hand (Fäustling mit Daumen): Handgelenk bei y = 0, hängt nach unten, Handfläche zum Körper (±X), Daumen vorn.
static func hand() -> ArrayMesh:
	if _cache.has("hand"):
		return _cache["hand"]
	var palm := sheet([[0.004, 0.02, 0.024], [0.0, 0.023, 0.028], [-0.03, 0.022, 0.037, -0.004], [-0.06, 0.021, 0.043, -0.006],
		[-0.086, 0.019, 0.04, -0.006], [-0.106, 0.014, 0.03, -0.004], [-0.118, 0.002, 0.003, -0.003]], 0.0, 360.0, false, true)
	var thumb := sheet([[-0.012, 0.012, 0.012, -0.03], [-0.035, 0.013, 0.014, -0.044], [-0.058, 0.01, 0.011, -0.052],
		[-0.07, 0.002, 0.002, -0.054]])
	return build("hand", [palm, thumb])


## Schuh, Sohle bei y = 0, Knöchel darüber. kind: flat (Straßenschuh), boot (klobig), heel (spitz, schmal).
static func shoe(kind: String) -> ArrayMesh:
	var key := "shoe_" + kind
	if _cache.has(key):
		return _cache[key]
	var w := 1.0
	var l := 1.0
	var h := 1.0
	var sq := 2.6
	match kind:
		"boot":
			w = 1.12
			l = 1.06
			h = 1.1
			sq = 3.0
		"heel":
			w = 0.82
			l = 0.9
			h = 0.85
			sq = 2.0
	var rings := [[0.0, 0.05 * w, 0.125 * l, -0.045 * l, sq], [0.022 * h, 0.053 * w, 0.128 * l, -0.046 * l, sq],
		[0.05 * h, 0.048 * w, 0.108 * l, -0.034 * l, sq], [0.078 * h, 0.042 * w, 0.068 * l, -0.01 * l],
		[0.105 * h, 0.04 * w, 0.046 * l, 0.0]]
	return loft(key, rings, 0.0, 360.0, false, true)


## Stumpf einer abgetrennten Gliedmaße (gore.gd): flacher Fleischwulst um den Ursprung, Durchmesser 2,2 r,
## Höhe 0,9 r – sitzt auf der Schnittfläche des Glieds und verdeckt dessen offenes Ende.
static func stump(radius: float) -> ArrayMesh:
	var key := "stump_%.3f" % radius
	if _cache.has(key):
		return _cache[key]
	return build(key, [blob(Vector3.ZERO, Vector3(radius * 2.2, radius * 0.9, radius * 2.2))])


## Knochenende, das aus dem Stumpf ragt: schmaler Zapfen mit Fuß im Ursprung, 1,4 r hoch.
static func bone(radius: float) -> ArrayMesh:
	var key := "bone_%.3f" % radius
	if _cache.has(key):
		return _cache[key]
	return build(key, [blob(Vector3(0, radius * 0.35, 0), Vector3(radius * 0.7, radius * 1.4, radius * 0.7))])


## Schulterplatte als Einheitsschale (Breite/Tiefe/Höhe 1, Mitte im Ursprung, Rand unten): flache Kuppel mit
## senkrechtem Rand, der Builder skaliert sie flach, neigt sie nach außen und staffelt zwei Platten übereinander.
static func pauldron() -> ArrayMesh:
	if _cache.has("pauldron"):
		return _cache["pauldron"]
	return build("pauldron", [_plate_sheet()])


static func _plate_sheet() -> Dictionary:
	return sheet([[-0.5, 0.5, 0.5, 0.0, 2.3], [-0.22, 0.5, 0.5, 0.0, 2.3], [0.08, 0.45, 0.46, 0.0, 2.2],
		[0.32, 0.31, 0.32], [0.46, 0.13, 0.14], [0.5, 0.003, 0.003]], 0.0, 360.0, false, true)


## Kapuze um den Kopfmittelpunkt: vorn offen fürs Gesicht, oben geschlossen und nach hinten spitz zulaufend,
## unten weit auf Hals und Nacken (Mann; Frauen skaliert der Builder).
static func hood() -> ArrayMesh:
	if _cache.has("hood"):
		return _cache["hood"]
	var rings := [[-0.17, 0.135, 0.125, 0.035], [-0.11, 0.122, 0.122, 0.022], [-0.04, 0.126, 0.132, 0.014],
		[0.03, 0.128, 0.136, 0.016], [0.075, 0.122, 0.132, 0.022], [0.115, 0.101, 0.112, 0.033],
		[0.155, 0.062, 0.074, 0.05], [0.185, 0.012, 0.016, 0.075]]
	var band := sheet(rings, 46.0, 314.0, false, false, Vector3.ZERO, 0.0, 0, 4)
	var top := sheet(rings, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 4, 7)
	return build("hood", [band, top])


## Kragen/Überwurf der Kapuze: legt sich vom Hals über die Schultern (am Oberkörper, Figuren-Koordinaten).
static func cowl() -> ArrayMesh:
	return loft("cowl", [[1.6, 0.078, 0.072, 0.02], [1.54, 0.12, 0.105, 0.02], [1.48, 0.19, 0.14, 0.015],
		[1.42, 0.225, 0.155, 0.01], [1.37, 0.228, 0.158, 0.01]], 0.0, 360.0)


## Helm um den Kopfmittelpunkt: Schale über Schädel und Ohren, vorn fürs Gesicht ausgeschnitten, hinten mit
## ausgestelltem Nackenschutz.
static func helmet() -> ArrayMesh:
	if _cache.has("helmet"):
		return _cache["helmet"]
	var rings := [[-0.11, 0.128, 0.15, 0.04, 2.4], [-0.075, 0.121, 0.132, 0.02, 2.3], [-0.03, 0.123, 0.13, 0.012, 2.3],
		[0.0, 0.124, 0.132, 0.01, 2.2], [0.05, 0.12, 0.128, 0.01], [0.09, 0.103, 0.11, 0.012], [0.125, 0.067, 0.072, 0.013],
		[0.146, 0.004, 0.004, 0.013]]
	var band := sheet(rings, 60.0, 300.0, false, false, Vector3.ZERO, 0.0, 0, 4)
	var top := sheet(rings, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 4, 7)
	return build("helmet", [band, top])


## Kamm auf dem Helm: schmale Rippe von der Stirn über den Scheitel nach hinten (um den Kopfmittelpunkt).
static func helmet_crest() -> ArrayMesh:
	return loft("helmet_crest", [[0.1, 0.012, 0.11, 0.012], [0.14, 0.013, 0.1, 0.013], [0.157, 0.008, 0.075, 0.014],
		[0.16, 0.002, 0.05, 0.014]], 0.0, 360.0, false, true)


## Visier vor dem Gesicht (um den Kopfmittelpunkt): volle Scheibe (Polizei); glasses = Cyber-Brille ohne Helm,
## liegt enger am Gesicht.
static func visor(kind: String) -> ArrayMesh:
	match kind:
		"glasses":
			return loft("visor_glasses", [[0.0, 0.099, 0.108, 0.002], [0.03, 0.1, 0.11, 0.004]], -70.0, 70.0)
	return loft("visor_full", [[-0.085, 0.098, 0.112, 0.004], [-0.03, 0.114, 0.126, 0.006], [0.048, 0.119, 0.129, 0.009]],
		-54.0, 54.0)


## Feldmütze (Miliz) um den Kopfmittelpunkt: steife Krone mit flachem, leicht eckigem Deckel, vorn ein kurzer,
## etwas nach unten geneigter Schirm. Sitzt über der Haarkappe, die Haare schauen an den Seiten und hinten heraus.
static func field_cap() -> ArrayMesh:
	if _cache.has("field_cap"):
		return _cache["field_cap"]
	var crown := sheet([[0.028, 0.111, 0.121, 0.012, 2.3], [0.07, 0.114, 0.124, 0.013, 2.6], [0.118, 0.112, 0.121, 0.014, 3.0],
		[0.138, 0.108, 0.116, 0.014, 3.2]], 0.0, 360.0, true, true)
	var brim := transformed(blob(Vector3.ZERO, Vector3(0.19, 0.012, 0.11)),
		Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0.0, 0.03, -0.118)))
	return build("field_cap", [crown, brim])


## (Bis 2026-10-13 standen hier Schutzhelm und Warnweste-Reflexstreifen des Technikers. Seit dem Cyberpunk-Umbau – Nutzer: „Der
## Techniker muss ein Cyberpunk-Techniker sein.“ – baut tech_gear.gd dessen Ausrüstung; die beiden Helfer darunter nutzt es weiter.)


## Querschnitt einer Ringliste in der Höhe y (Catmull-Rom wie der Loft selbst; außerhalb: der erste bzw. letzte Ring).
static func _ring_at(rings: Array, y: float) -> PackedFloat32Array:
	if y <= float(rings[0][0]):
		return _ring(rings[0])
	for i in rings.size() - 1:
		var y0 := float(rings[i][0])
		var y1 := float(rings[i + 1][0])
		if y <= y1:
			return _interpolate(rings, i, clampf((y - y0) / maxf(y1 - y0, 0.0001), 0.0, 1.0))
	return _ring(rings[rings.size() - 1])


## Querschnitt um by geweitet (halbe Breite und Tiefe) – als Array für sheet().
static func _lifted(ring: PackedFloat32Array, by: float) -> Array:
	return [ring[0], ring[1] + by, ring[2] + by, ring[3], ring[4], ring[5]]


## Gürtel/Band: kurzes Rohr mit Superellipsen-Querschnitt um die Mittelachse.
static func band(half_x: float, half_z: float, height: float) -> ArrayMesh:
	var key := "band_%.3f_%.3f_%.3f" % [half_x, half_z, height]
	return loft(key, [[-height * 0.5, half_x * 0.97, half_z * 0.97, 0.0, 2.3], [-height * 0.3, half_x, half_z, 0.0, 2.3],
		[height * 0.3, half_x, half_z, 0.0, 2.3], [height * 0.5, half_x * 0.97, half_z * 0.97, 0.0, 2.3]], 0.0, 360.0,
		true, true)


# ==============================================================================
#  HAARE (um den Kopfmittelpunkt, Mann; Frauen skaliert der Builder)
# ==============================================================================

## Haarkappe: hinten und seitlich bis zum Ohr, vorn frei bis zum Haaransatz über der Stirn.
static func hair_cap(sheen := 1.0) -> ArrayMesh:
	var key := "hair_cap_%.2f" % sheen
	if _cache.has(key):
		return _cache[key]
	var rings := [[-0.035, 0.092, 0.1, 0.024], [0.0, 0.104, 0.114, 0.012], [0.055, 0.108 * sheen, 0.118 * sheen, 0.012],
		[0.095, 0.097 * sheen, 0.109 * sheen, 0.014], [0.124, 0.064, 0.074, 0.015], [0.137, 0.004, 0.004, 0.015]]
	var band := sheet(rings, 62.0, 298.0, false, false, Vector3.ZERO, 0.0, 0, 2)
	var top := sheet(rings, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 2, 5)
	return build(key, [band, top])


## Bob: seitlich und hinten bis zum Kinn, unten leicht ausgestellt, vorn Pony bis über die Augenbrauen.
static func hair_bob() -> ArrayMesh:
	if _cache.has("hair_bob"):
		return _cache["hair_bob"]
	var rings := [[-0.1, 0.118, 0.12, 0.02], [-0.06, 0.112, 0.118, 0.016], [0.0, 0.113, 0.122, 0.012],
		[0.04, 0.115, 0.125, 0.01], [0.095, 0.103, 0.114, 0.012], [0.126, 0.066, 0.076, 0.014], [0.14, 0.004, 0.004, 0.014]]
	var band := sheet(rings, 50.0, 310.0, false, false, Vector3.ZERO, 0.0, 0, 3)
	var top := sheet(rings, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 3, 6)
	return build("hair_bob", [band, top])


## Ringe und Bogen der HÄNGENDEN Haarteile (Kopfmittelpunkt-Koordinaten, [y, halbe Breite, halbe Tiefe, Versatz z, …], Bogen
## von/bis in Grad, 0 = vorn): Daraus entsteht das starre Netz (unten) UND der weiche Haarstoff (soft_coat.gd, SoftBody3D) –
## beide sehen im Ruhezustand gleich aus.
const HAIR_LONG_RINGS := [[0.06, 0.106, 0.116, 0.014], [-0.03, 0.104, 0.112, 0.02], [-0.12, 0.1, 0.09, 0.05],
	[-0.24, 0.11, 0.075, 0.08], [-0.34, 0.1, 0.06, 0.095], [-0.38, 0.07, 0.04, 0.1]]
const HAIR_LONG_ARC := Vector2(118.0, 242.0)
const HAIR_MANE_RINGS := [[0.04, 0.12, 0.13, 0.012], [-0.06, 0.126, 0.126, 0.02, 2.0, 0.02], [-0.15, 0.142, 0.102, 0.045, 2.0, 0.05],
	[-0.26, 0.152, 0.088, 0.07, 2.0, 0.08], [-0.35, 0.142, 0.072, 0.085, 2.0, 0.11]]
const HAIR_MANE_ARC := Vector2(68.0, 292.0)
const HAIR_PONYTAIL_RINGS := [[0.04, 0.025, 0.025, 0.105], [0.0, 0.036, 0.036, 0.13], [-0.1, 0.034, 0.03, 0.14],
	[-0.2, 0.026, 0.022, 0.14], [-0.27, 0.012, 0.01, 0.135], [-0.29, 0.002, 0.002, 0.13]]


## Lange Haare: fallen hinten vom Hinterkopf bis zwischen die Schulterblätter.
static func hair_long() -> ArrayMesh:
	return loft("hair_long", HAIR_LONG_RINGS, HAIR_LONG_ARC.x, HAIR_LONG_ARC.y)


## Mähne (Unguided): volle, strähnige Haare, seitlich und hinten bis über die Schultern, vorn ein Pony bis über die
## Brauen (um den Kopfmittelpunkt). Die Strähnen sind Falten, die nach unten tiefer werden.
## Zwei Teile: die Haube auf dem Schädel (bleibt immer starr) und die Strähnen darunter (hair_mane_sheet; werden weich,
## solange der Haarstoff läuft, siehe soft_coat.gd).
static func hair_mane_cap() -> ArrayMesh:
	if _cache.has("hair_mane_cap"):
		return _cache["hair_mane_cap"]
	var cap := [[-0.1, 0.122, 0.124, 0.02], [-0.06, 0.117, 0.121, 0.016], [0.0, 0.117, 0.126, 0.012], [0.042, 0.119, 0.129, 0.01],
		[0.095, 0.107, 0.118, 0.012], [0.128, 0.069, 0.079, 0.014], [0.144, 0.004, 0.004, 0.014]]
	var band := sheet(cap, 52.0, 308.0, false, false, Vector3.ZERO, 0.0, 0, 3)
	var top := sheet(cap, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 3, 6)
	return build("hair_mane_cap", [band, top])


static func hair_mane_sheet() -> ArrayMesh:
	return loft("hair_mane_sheet", HAIR_MANE_RINGS, HAIR_MANE_ARC.x, HAIR_MANE_ARC.y, false, false, Vector3.ZERO, 28.0)


# ==============================================================================
#  ECHTE KÖPFE (Config.REAL_HEADS)
# ==============================================================================
## Nutzer 2026-10-26: „okay nimm den kopf für männer aus dem intro, und den kopf für frauen von der tänzerin“ (der Loft-Kopf oben
## mit gemaltem Gesicht sah ihm „wie bei Lego“ aus). Zwei glb-Dateien aus tools/heads/build_heads.py (Blender), zur Laufzeit über
## GLTFDocument gelesen (Ordner mit .gdignore wie die Holo-Tänzerin): je Datei "head" (Kopf + Hals + Augäpfel, Punktfarbe für
## head_skin.gdshader), Haarschalen und die Leuchtbrille "glasses". Mann aus dem Bürger des Intros (Blender Studio Human Base
## Meshes, CC0, nur die Form), Frau aus der Holo-Tänzerin (MPFB, CC0). Maße wie alle Teile hier: Kopfmitte im Ursprung, Blick -Z,
## 1,8-m-Figur – die Frauen-Netze haben schon ihre Größe (der Builder skaliert sie NICHT mit head_scale).
## Detailstufen wie build(); Eckpunkte/Normalen/Dreiecke in arrays_of (Staub des Dissolvers, Insassen-Zusammenfassung).
const REAL_HEAD_FILES := ["res://assets/models/heads/head_male.glb", "res://assets/models/heads/head_female.glb"]
## Netzname -> Schlüssel in _cache (+ "_m"/"_f"). Die Präfixe "head", "hair_cap", "hair_bob", "hair_mane_cap" zählen in
## surgery_tube.BODY_KEYS zum nackten Körper wie die alten Teile; die Brille ist ein Visier (Kleidung).
const REAL_KEYS := {"head": "head_real", "hair_short": "hair_cap_real_short", "hair_slick": "hair_cap_real_slick",
	"hair_cap": "hair_cap_real", "hair_bob": "hair_bob_real", "hair_mane": "hair_mane_cap_real", "glasses": "visor_glasses_real"}
static var _real_state := 0   # 0 = noch nicht gelesen, 1 = da, -1 = fehlt (dann alter Kopf)
## ECHTE KÖRPER (Config.REAL_BODIES, tools/heads/build_bodies.py): starre Teile je Gelenk, jedes in den Koordinaten seines Drehpunkts
## (Rumpf: Figur; Oberschenkel: Hüfte; Unterschenkel: Knie; Oberarm: Schulter samt 5°-Neigung; Unterarm mit Hand: Ellbogen;
## farm_bare = ohne Hand für die Techniker-Handschuhe, nur Mann). Präfixe "torso_"/"limb_" = nackter Körper für surgery_tube.
const REAL_BODY_FILES := ["res://assets/models/bodies/body_male.glb", "res://assets/models/bodies/body_female.glb"]
const REAL_BODY_KEYS := {"torso": "torso_real", "thigh_l": "limb_real_thigh_l", "thigh_r": "limb_real_thigh_r",
	"shin_l": "limb_real_shin_l", "shin_r": "limb_real_shin_r", "uarm_l": "limb_real_uarm_l", "uarm_r": "limb_real_uarm_r",
	"farm_l": "limb_real_farm_l", "farm_r": "limb_real_farm_r", "farm_bare_l": "limb_real_farm_bare_l",
	"farm_bare_r": "limb_real_farm_bare_r", "farm_grip_l": "limb_real_farm_grip_l", "farm_grip_r": "limb_real_farm_grip_r"}
static var _body_state := 0


static func real_bodies_ready() -> bool:
	if _body_state == 0:
		var ok := OS.get_environment("SW2_NO_REAL_FIGURES") == "" and _load_glb_set(REAL_BODY_FILES, REAL_BODY_KEYS)
		_body_state = 1 if ok and _cache.has("torso_real_m") and _cache.has("torso_real_f") else -1
	return _body_state == 1


## Körperteil (part = Netzname, siehe REAL_BODY_KEYS) für Mann oder Frau in der Körpervariante variant (0 = Grundkörper,
## 1 schlank, 2 kräftig, 3 muskulös bzw. normal, 4 älter – siehe build_bodies.py); fehlt die Variante, der Grundkörper.
static func real_body_part(female: bool, part: String, variant := 0) -> ArrayMesh:
	if not real_bodies_ready():
		return null
	var sex := "f" if female else "m"
	var base: String = REAL_BODY_KEYS.get(part, part)
	if variant > 0:
		var mesh: ArrayMesh = _cache.get("%s_v%d_%s" % [base, variant, sex])
		if mesh != null:
			return mesh
	return _cache.get("%s_%s" % [base, sex])


## Wie viel breiter/tiefer der Rumpf einer Körpervariante ist als der Grundkörper (Mittel über 1,0–1,35 m, gemessen am Netz):
## Mäntel, Westen, Gürtel und Röcke (aus den Rumpf-Ringen gebaut) wachsen damit mit. Einmal je Variante gerechnet.
static var _ring_scale := {}


static func real_body_ring_scale(female: bool, variant: int) -> Vector2:
	if variant <= 0 or not real_bodies_ready():
		return Vector2.ONE
	var key := "%s%d" % [female, variant]
	if _ring_scale.has(key):
		return _ring_scale[key]
	var base := _torso_extent(real_body_part(female, "torso"))
	var mine := _torso_extent(real_body_part(female, "torso", variant))
	var k := Vector2.ONE
	if base.x > 0.0 and base.y > 0.0:
		k = Vector2(clampf(mine.x / base.x, 0.8, 1.4), clampf(mine.y / base.y, 0.8, 1.5))
	_ring_scale[key] = k
	return k


## Mittlere halbe Breite und halbe Tiefe des Rumpfnetzes in 1,0–1,35 m (Arme sind eigene Teile, hier nicht dabei).
static func _torso_extent(mesh: ArrayMesh) -> Vector2:
	if mesh == null or not arrays_of.has(mesh):
		return Vector2.ZERO
	var verts: PackedVector3Array = arrays_of[mesh][0]
	var sum := Vector2.ZERO
	var n := 0
	for band in 8:
		var y := 1.0 + 0.05 * float(band)
		var hw := 0.0
		var z0 := 1.0
		var z1 := -1.0
		for v in verts:
			if absf(v.y - y) < 0.015:
				hw = maxf(hw, absf(v.x))
				z0 = minf(z0, v.z)
				z1 = maxf(z1, v.z)
		if hw > 0.0 and z1 > z0:
			sum += Vector2(hw, (z1 - z0) * 0.5)
			n += 1
	return sum / float(n) if n > 0 else Vector2.ZERO


static func real_heads_ready() -> bool:
	if _real_state == 0:
		# SW2_NO_REAL_FIGURES=1: Vergleichsläufe mit den alten Loft-Köpfen und -Körpern (wie SW2_NO_HOLO_DANCER)
		_real_state = 1 if OS.get_environment("SW2_NO_REAL_FIGURES") == "" and _load_real_heads() else -1
	return _real_state == 1


## Teil des echten Kopfes (part = Netzname, siehe REAL_KEYS) für Mann oder Frau; null, wenn es das Netz nicht gibt.
static func real_part(female: bool, part: String) -> ArrayMesh:
	if not real_heads_ready():
		return null
	return _cache.get("%s_%s" % [REAL_KEYS.get(part, part), "f" if female else "m"])


static func _load_real_heads() -> bool:
	return _load_glb_set(REAL_HEAD_FILES, REAL_KEYS) and _cache.has("head_real_m") and _cache.has("head_real_f")


## Netze aus [Mann-glb, Frau-glb] lesen: Netzname -> _cache[keys[name] + "_m"/"_f"], mit Detailstufen und arrays_of.
static func _load_glb_set(files: Array, keys: Dictionary) -> bool:
	for i in files.size():
		var path: String = files[i]
		if not FileAccess.file_exists(path):
			push_warning("Echte Figuren: %s fehlt – es bleibt beim alten Loft-Teil" % path)
			return false
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			push_warning("Echte Köpfe: %s nicht lesbar" % path)
			return false
		var meshes := state.get_meshes()
		for node: GLTFNode in state.get_nodes():
			if node.mesh < 0 or node.mesh >= meshes.size():
				continue
			var im: ImporterMesh = (meshes[node.mesh] as GLTFMesh).mesh
			if im == null or im.get_surface_count() == 0:
				continue
			var mesh_name := String(node.original_name)
			if mesh_name == "":
				mesh_name = String(node.resource_name)
			# Körpervarianten heißen "v<n>_<teil>" (build_bodies.py) -> Schlüssel "<teil-schlüssel>_v<n>_m/f"
			var variant := ""
			if mesh_name.length() > 3 and mesh_name[0] == "v" and mesh_name[2] == "_" and mesh_name[1].is_valid_int():
				variant = "v%s_" % mesh_name[1]
				mesh_name = mesh_name.substr(3)
			if not keys.has(mesh_name):
				continue
			var src := im.get_surface_arrays(0)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = src[Mesh.ARRAY_VERTEX]
			arrays[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
			if src[Mesh.ARRAY_COLOR] != null:
				arrays[Mesh.ARRAY_COLOR] = src[Mesh.ARRAY_COLOR]
			arrays[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
			var importer := ImporterMesh.new()
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
			importer.generate_lods(25.0, 60.0, [])
			var mesh := importer.get_mesh()
			var key := "%s_%s%s" % [keys[mesh_name], variant, "f" if i == 1 else "m"]
			_cache[key] = mesh
			arrays_of[mesh] = [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], arrays[Mesh.ARRAY_INDEX]]
	return true


## Nieten-Stacheln auf den Schultern einer Lederjacke: je Seite drei kleine Kegel, nach außen geneigt
## (Figuren-Koordinaten, am Oberkörper; Männerschultern, der Builder staucht für Frauen).
static func shoulder_spikes() -> ArrayMesh:
	if _cache.has("shoulder_spikes"):
		return _cache["shoulder_spikes"]
	var cone := sheet([[0.0, 0.012, 0.012], [0.018, 0.008, 0.008], [0.038, 0.001, 0.001]], 0.0, 360.0, false, true)
	var parts := []
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var at := Vector3(side * 0.19, 1.478, (float(k) - 1.0) * 0.045)
			parts.append(transformed(cone, Transform3D(Basis(Vector3.BACK, -side * 0.7), at)))
	return build("shoulder_spikes", parts)


## Pferdeschwanz: vom Hinterkopf nach unten hängender, sich verjüngender Zopf.
static func ponytail() -> ArrayMesh:
	return loft("ponytail", HAIR_PONYTAIL_RINGS, 0.0, 360.0)
