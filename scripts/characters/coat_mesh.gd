extends RefCounted
## coat_mesh.gd – Netz des weichen Mantels bzw. Capes (soft_coat.gd, SoftBody3D unter Jolt): EIN Stück Stoff von der
## SCHULTER bis zum Saum (Nutzer 2026-10-07: „softbody muss auch bis zu schulter sein, sonst sieht das echt seltsam aus“).
##
## Agentenmantel und Polizei: OBEN (Schulter bis Taille) rundum geschlossen, UNTEN der Rock mit Schlitz vorn – oben schmal,
## zum Saum weiter, durch ihn schwingen die Beine. Zelot-Cape: von oben bis unten vorn offen. Der RÜCKEN IST IMMER
## DURCHGEHEND („hinten ist es zu offen“): Die starren Halbröhren hatten vorn UND hinten einen Schlitz und kippten
## gegeneinander.
##
## Was Godots Jolt-Soft-Body (modules/jolt_physics/objects/jolt_soft_body_3d.cpp) vom Netz verlangt (gemessen im Prototyp
## 2026-10-07, Godot 4.7.2):
##  - Oberfläche 0 MIT Index-Puffer. Eckpunkte werden über die exakte Float-Position verschweißt (zwei Netz-Eckpunkte an
##    derselben Stelle = EIN Physik-Punkt); jede Dreieckskante wird zu einer Abstands-Bedingung (Zug UND Druck).
##  - KEINE Biegefedern. Ohne Zusatzkanten knittert die Röhre zu einem Lappen. Biegesteifigkeit kommt hier über
##    "Überspring"-Kanten: UNSICHTBARE Dreiecke auf einem zweiten Satz Eckpunkte an denselben Stellen (Vertex-Alpha 0,
##    Material = Alpha-Scissor, siehe soft_coat.make_material). Sie liegen flach in der Stoffebene, damit die von der
##    Engine jedes Bild neu berechneten Normalen (Mittel der Flächennormalen, ungewichtet) stimmen.
##  - Das Netz muss BITGLEICH an den Zielort gesetzt werden (make_mesh: ein Transform auf das ganze Feld), sonst verschweißen
##    die Schatten-Eckpunkte nicht. Aus demselben Grund wird die Naht vorn bei geschlossenen Reihen per Kopie geschlossen
##    (sin(2π) ≠ sin(0) im letzten Bit).
##
## Das Netz entsteht in Figuren-Koordinaten OHNE Maßstab und wird je Figur nur noch transformiert (Maßstab, Lage): So lässt
## sich der Rohbau zwischen allen Figuren gleicher Bauart teilen (soft_coat.gd merkt ihn sich), der Neuaufbau kostet nur
## einen Transform und das Anlegen des Meshes.
##
## Winkel: 0 Grad = vorn (-Z), 90 Grad = rechts (+X), 180 Grad = hinten (+Z). Reihe 0 = Schulter, letzte Reihe = Saum.
## Gitter: (cols + 1) Spalten × Reihen; bei geöffneten Reihen sind die erste und letzte Spalte die Kanten des Frontschlitzes,
## bei geschlossenen Reihen liegen sie aufeinander.
## Farben: Texturkoordinate v = 0,25 in den ersten `split` Reihen (Rumpfteil), 0,75 darunter (soft_coat.make_material:
## Textur mit zwei Texeln, NEAREST).

const V_TORSO := 0.25
const V_SKIRT := 0.75


## rings: [[y, halbe Breite, halbe Tiefe, Versatz z], ...] von der Schulter nach unten, in Figuren-Koordinaten (ohne Maßstab).
## rows_y: Höhe jeder Reihe (absteigend). gaps: halbe Schlitzöffnung vorn je Reihe in Grad (0 = geschlossene Reihe).
## split: Zahl der Reihen mit der Rumpffarbe (v = 0,25).
## opts: skip_edges (Überspring-Kanten, Standard an), row_uv (v = Reihe/(Reihen-1), 0 Ansatz bis 1 Spitze – für Haare; sonst die
## zwei Farbflächen v = 0,25 / 0,75).
## Rückgabe: {verts, norms, uvs, colors, idx (Netz in Figuren-Koordinaten, sichtbare Punkte zuerst, dann die Schatten-
##   Punkte), rest (Ruhelage der sichtbaren Punkte), weight (je Punkt: Anteil der RECHTEN Schoßhälfte 0..1), cols, rows,
##   visible_count}
static func build(rings: Array, rows_y: PackedFloat32Array, gaps: PackedFloat32Array, split: int, cols: int,
		opts := {}) -> Dictionary:
	var skip_edges: bool = opts.get("skip_edges", true)
	var row_uv: bool = opts.get("row_uv", false)
	var rows := rows_y.size()
	var count := (cols + 1) * rows
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var weight := PackedFloat32Array()
	verts.resize(count)
	norms.resize(count)
	uvs.resize(count)
	colors.resize(count)
	weight.resize(count)

	for r in rows:
		var prof := _profile(rings, rows_y[r])   # [y, halbe Breite, halbe Tiefe, Versatz z]
		var gap := gaps[r]
		var closed := gap < 0.0001
		for c in cols + 1:
			var ang := deg_to_rad(lerpf(gap, 360.0 - gap, float(c) / float(cols)))
			var sn := sin(ang)
			var cs := cos(ang)
			var i := r * (cols + 1) + c
			verts[i] = Vector3(prof[1] * sn, prof[0], -prof[2] * cs + prof[3])
			norms[i] = Vector3(sn / prof[1], 0.0, -cs / prof[2]).normalized()
			if closed and c == cols:
				# Naht vorn: bitgleich auf die erste Spalte legen (sonst verschweißt Jolt die beiden nicht)
				verts[i] = verts[r * (cols + 1)]
				norms[i] = norms[r * (cols + 1)]
			var v := float(r) / float(maxi(rows - 1, 1)) if row_uv else (V_TORSO if r < split else V_SKIRT)
			uvs[i] = Vector2(float(c) / float(cols), v)
			colors[i] = Color(1, 1, 1, 1)
			# linke/rechte Schoßhälfte weich überblenden (sin = seitliche Lage); hinten (sin 0) je zur Hälfte
			weight[i] = smoothstep(-0.55, 0.55, sn)

	var idx := PackedInt32Array()
	# sichtbare Dreiecke: Diagonale wechselt schachbrettartig (der Scherwiderstand hat keine Vorzugsrichtung)
	for r in rows - 1:
		for c in cols:
			var a := r * (cols + 1) + c
			var b := a + 1
			var d := a + (cols + 1)
			var e := d + 1
			if (c + r) % 2 == 0:
				_tri(idx, verts, a, b, e)
				_tri(idx, verts, a, e, d)
			else:
				_tri(idx, verts, a, b, d)
				_tri(idx, verts, b, e, d)

	# Unsichtbare Überspring-Dreiecke auf einem zweiten Satz Eckpunkte (gleiche Positionen -> gleiche Physik-Punkte)
	if skip_edges:
		verts.append_array(verts.slice(0, count))
		norms.append_array(norms.slice(0, count))
		uvs.append_array(uvs.slice(0, count))
		for i in count:
			colors.append(Color(1, 1, 1, 0))
		# senkrecht: (c,r)-(c,r+2) mit dem Nachbarn der Zwischenreihe -> hält die Spalte gerade
		for r in rows - 2:
			for c in cols + 1:
				var cn := c + 1 if c < cols else c - 1
				_tri(idx, verts, count + r * (cols + 1) + c, count + (r + 2) * (cols + 1) + c,
					count + (r + 1) * (cols + 1) + cn)
		# waagerecht: (c,r)-(c+2,r) -> hält den Querschnitt rund, verhindert das Zusammenklappen der Röhre
		for r in rows:
			for c in cols - 1:
				var rn := r + 1 if r < rows - 1 else r - 1
				_tri(idx, verts, count + r * (cols + 1) + c, count + r * (cols + 1) + c + 2,
					count + rn * (cols + 1) + c + 1)

	return {"verts": verts, "norms": norms, "uvs": uvs, "colors": colors, "idx": idx, "rest": verts.slice(0, count),
		"weight": weight, "cols": cols, "rows": rows, "visible_count": count}


## Ein Mesh aus dem Rohbau, mit xform (Maßstab und Lage der Figur) auf das GANZE Punktfeld angewandt – gleiche Eingabe,
## bitgleiche Ausgabe, die Schatten-Punkte bleiben auf den sichtbaren. Die Normalen bleiben unverändert (die Engine schreibt
## sie vor dem ersten Zeichnen neu).
static func make_mesh(info: Dictionary, xform: Transform3D) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = xform * (info["verts"] as PackedVector3Array)
	arrays[Mesh.ARRAY_NORMAL] = info["norms"]
	arrays[Mesh.ARRAY_TEX_UV] = info["uvs"]
	arrays[Mesh.ARRAY_COLOR] = info["colors"]
	arrays[Mesh.ARRAY_INDEX] = info["idx"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Netz-Indizes der obersten n Reihen ab Reihe first (zum Anheften).
static func row_indices(cols: int, first: int, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in range(first, first + n):
		for c in cols + 1:
			out.append(r * (cols + 1) + c)
	return out


## Dreieck so anhängen, dass die Godot-Vorderseite (im Uhrzeigersinn) nach außen zeigt; außen = weg von der Körperachse.
static func _tri(idx: PackedInt32Array, verts: PackedVector3Array, a: int, b: int, c: int) -> void:
	var n := (verts[c] - verts[a]).cross(verts[b] - verts[a])
	var centre := (verts[a] + verts[b] + verts[c]) / 3.0
	var outward := Vector3(centre.x, 0.0, centre.z)
	if n.dot(outward) >= 0.0:
		idx.append(a)
		idx.append(b)
		idx.append(c)
	else:
		idx.append(a)
		idx.append(c)
		idx.append(b)


## Profil (y, halbe Breite, halbe Tiefe, Versatz z) bei Höhe y, linear zwischen den Ringen (absteigend sortiert).
static func _profile(rings: Array, y: float) -> Array:
	for i in rings.size() - 1:
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		if y <= ra[0] + 0.00001 and y >= rb[0] - 0.00001:
			var t: float = 0.0 if absf(ra[0] - rb[0]) < 0.00001 else (ra[0] - y) / (ra[0] - rb[0])
			return [y, lerpf(ra[1], rb[1], t), lerpf(ra[2], rb[2], t), lerpf(ra[3], rb[3], t)]
	var edge: Array = rings[0] if y > rings[0][0] else rings[rings.size() - 1]
	return [y, edge[1], edge[2], edge[3]]
