extends RefCounted
## police_hq.gd – Wahrzeichen POLIZEIZENTRALE (Zentrale der Polizei, Einzelblock 20 m).
## Eine Festung in Polizeiblau: schwerer, gepanzerter Kernbau (begehbar, Tür auf +X) mit drei runden Ecktürmen samt
## Zinnenkranz und Schießscharten-Fenstern; auf dem Dach ein Kommandodeck, darauf der runde Hubschrauber-Landeplatz
## mit leuchtendem "H"; an der hinteren Ecke (-X/-Z, verdeckt nichts) der Bergfried mit verglaster Leitstand-Kanzel,
## Gittermast und rotem Warnlicht. Ein durchgehendes blaues Lichtband läuft um Dachkante, Deck,
## Landeplatz und Turmkronen; POLIZEI steht als blau-weiße Leuchtschrift auf +X und +Z, am vorderen Turm hängt ein
## 警察-Ausleger, darüber blitzt ein Blaulicht-Balken abwechselnd blau und rot. Von den beiden seitlichen Türmen
## suchen zwei schräge Scheinwerferstrahlen den Himmel ab (daran erkennt man die Wache schon von weitem).
## Auf der Dachterrasse steht ein zur Kamera geneigter Holo-Bildschirm mit dem "wachsamen Auge"; er gehört zur Gruppe
## "wanted_screens" und zeigt bei einer Fahndung die Fahndungsbilder (wanted_posters.gd).
## Der Vorplatz ist mit Betonleitwänden und Pollern gesichert; eine 5 m breite Gasse zwischen zwei Lichtpylonen
## führt frei zur Tür (dort stehen die Wachen).
##
## Viele Kleinteile (Panzerrippen, Zinnen, Mast, Fensterschlitze, Lichtbänder ...) werden je Material in EINEM
## ArrayMesh gesammelt (Klasse Batch) – das hält die Zahl der MeshInstance3D klein und spart Draw Calls.

const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const SteamVent = preload("res://scripts/effects/steam_vent.gd")
const PANEL_SHADER := preload("res://shaders/landmark_fortress_panels.gdshader")

const POLICE_BLUE := Color(0.3, 0.55, 1.0)
const ICE_WHITE := Color(0.72, 0.87, 1.0)
const ALARM_RED := Color(1.0, 0.1, 0.12)
const AMBER := Color(1.0, 0.6, 0.12)

const CORE := Vector3(12.5, 8.0, 12.5)          # begehbarer Kernbau
const CORE_OFFSET := Vector3(-1.25, 0.0, -1.25) # nach hinten gerückt -> vorne bleibt Platz für Vorplatz und Wachen
const WALL := 6.25                              # halbe Kantenlänge des Kerns
const TURRET_AT := 6.65                         # Turmachsen knapp außerhalb der Kern-Ecken
const TURRET_RADIUS := 1.7
const TURRET_HEIGHT := 10.0
const DECK := Vector3(8.0, 3.0, 8.0)            # Kommandodeck auf dem Dach
const DECK_AT := -2.25                          # Mitte des Decks (x und z, lokal zum Kern)
const KEEP_AT := -3.6                           # Achse des Bergfrieds (x und z)
const KEEP_RADIUS := 2.4
const KEEP_TOP := 14.5                          # Oberkante des Schafts, darüber die Kanzel
const PAD_TOP := 12.0                           # Oberkante Landeplatz (Mitte = Kernmitte)
const PAD_RADIUS := 3.2
const SCREEN := Vector2(4.2, 2.6)               # Fahndungs-Bildschirm auf der Dachterrasse, schaut genau zur Kamera
const SCREEN_AT := 3.5                          # x und z (lokal zum Kern): vordere Ecke der Terrasse
const SCREEN_Y := 10.1
const SCREEN_TILT := 0.45                       # nach hinten geneigt (rad): die Kamera schaut steil von oben
const SIGN_Y := 5.75                            # Mitte der POLIZEI-Schrift
const SIGN_WIDTH := 7.8                         # Schildplatte; vom vorderen Turm weggerückt, der sonst das Wortende verdeckt
const SIGN_SHIFT := -0.95
const MAST_TOP := 26.6
const TERRACE_Y := 8.05                         # Oberkante des Terrassenbelags (über dem Gehweg)
## BEGEHBARES DACH (Plan H2, landmark_kit.make_enterable): die L-förmige Terrasse um das Kommandodeck. Lift an der
## Türseite (+X) neben dem Turm hinten, Tür nach innen; das Radar steht auf dem Südarm (+Z) unter dem Rand des
## Landeplatzes, der Hack-Standplatz davor am Kommandodeck. Sperrflächen von Hand aus _build_roof/_build_walls:
## Kommandodeck, die Kronen der drei Ecktürme (2,25 m – sie kragen in Kopfhöhe aus), zwei Klimageräte und der
## schräg gestellte Fahndungsbildschirm als vier Quadrate entlang seiner Diagonale. Zwei Dachposten auf der
## Terrasse. KEIN Landeplatz für Flugwagen: Die Arme sind 4,25 m breit, und der Hubschrauberplatz kragt über beide.
const ROOF := {
	"deck": {"center": Vector2(0.0, 0.0), "half": Vector2(6.25, 6.25)},
	"y": TERRACE_Y,
	"lift": [Vector3.RIGHT, -3.1],
	"blockers": [
		{"center": Vector2(DECK_AT, DECK_AT), "half": Vector2(4.0, 4.0)},
		{"center": Vector2(TURRET_AT, TURRET_AT), "half": Vector2(2.25, 2.25)},
		{"center": Vector2(TURRET_AT, -TURRET_AT), "half": Vector2(2.25, 2.25)},
		{"center": Vector2(-TURRET_AT, TURRET_AT), "half": Vector2(2.25, 2.25)},
		{"center": Vector2(3.0, -5.3), "half": Vector2(0.85, 0.65)},
		{"center": Vector2(-3.6, 4.0), "half": Vector2(0.65, 0.85)},
		{"center": Vector2(2.3, 4.7), "half": Vector2(0.45, 0.45)},
		{"center": Vector2(3.1, 3.9), "half": Vector2(0.45, 0.45)},
		{"center": Vector2(3.9, 3.1), "half": Vector2(0.45, 0.45)},
		{"center": Vector2(4.7, 2.3), "half": Vector2(0.45, 0.45)},
	],
	"posts": [[Vector3(5.1, TERRACE_Y, -0.4), Vector3.RIGHT], [Vector3(-2.6, TERRACE_Y, 5.1), Vector3.BACK]],
	"light": Vector2(3.8, 1.0),
}
## Radar auf dem Südarm, Schirm nach -Z: Standplatz (0, 2,7) zwischen Radar und Kommandodeck.
const RADAR_AT := Vector3(0.0, TERRACE_Y, 4.6)
const RADAR_YAW := PI


## Sammelt Quader, Drehkörper und Profile in EINEM ArrayMesh (eine Oberfläche, ein Material, ein Draw Call).
## Jede Fläche bekommt einen Hinweis, wohin "außen" ist – die Dreiecke werden danach passend gedreht
## (Godot: Vorderseite im Uhrzeigersinn), falsch herum gewickelte (dunkle/unsichtbare) Flächen gibt es so nicht.
class Batch extends RefCounted:

	## Wird auf alles angewendet, was danach hinzukommt (nur Drehung + Verschiebung).
	var xform := Transform3D.IDENTITY

	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _indices := PackedInt32Array()


	func is_empty() -> bool:
		return _indices.is_empty()


	func tri(a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
		_face([a, b, c], hint, [])


	## smooth: vier eigene Normalen (für runde Flächen), sonst eine flache Normale.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, smooth: Array = []) -> void:
		_face([a, b, c, d], hint, smooth)


	func _face(points: Array, hint: Vector3, smooth: Array) -> void:
		var count := points.size()
		var placed: Array[Vector3] = []
		for p: Vector3 in points:
			placed.append(xform * p)
		# Newell-Normale: funktioniert auch, wenn zwei Ecken zusammenfallen (Kegelspitze)
		var normal := Vector3.ZERO
		for i in count:
			var p := placed[i]
			var q := placed[(i + 1) % count]
			normal += Vector3((p.y - q.y) * (p.z + q.z), (p.z - q.z) * (p.x + q.x), (p.x - q.x) * (p.y + q.y))
		if normal.length_squared() < 1e-12:
			return
		normal = normal.normalized()
		# Rechte-Hand-Normale zeigt nach außen -> Ecken laufen von außen gesehen gegen den Uhrzeigersinn -> umdrehen
		var reverse := normal.dot(xform.basis * hint) > 0.0
		if not reverse:
			normal = -normal
		var start := _vertices.size()
		for i in count:
			_vertices.append(placed[i])
			if smooth.size() == count:
				var own: Vector3 = smooth[i]
				_normals.append((xform.basis * own).normalized())
			else:
				_normals.append(normal)
		for i in range(1, count - 1):
			if reverse:
				_indices.append_array(PackedInt32Array([start, start + i + 1, start + i]))
			else:
				_indices.append_array(PackedInt32Array([start, start + i, start + i + 1]))


	## Quader; turn dreht ihn um seine Mitte.
	func box(center: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
		var half: Array[Vector3] = [turn.x * size.x / 2.0, turn.y * size.y / 2.0, turn.z * size.z / 2.0]
		for axis in 3:
			var n := half[axis]
			var u := half[(axis + 1) % 3]
			var v := half[(axis + 2) % 3]
			for side: float in [-1.0, 1.0]:
				var o := center + n * side
				quad(o - u - v, o + u - v, o + u + v, o - u + v, n * side)


	## Drehkörper um die senkrechte Achse durch center. rings = [[Höhe, Radius], ...] von UNTEN nach OBEN
	## (gleiche Höhe + anderer Radius = waagerechte Stufe). smooth = runde Normalen, inside = Innenseite (Schüssel).
	func loft(center: Vector3, rings: Array, sides: int, smooth := true, cap_top := false, cap_bottom := false,
			phase := 0.0, inside := false) -> void:
		var sign_out := -1.0 if inside else 1.0
		for i in rings.size() - 1:
			var y0: float = rings[i][0]
			var r0: float = rings[i][1]
			var y1: float = rings[i + 1][0]
			var r1: float = rings[i + 1][1]
			var rise := y1 - y0
			var grow := r1 - r0
			for s in sides:
				var a0 := phase + TAU * float(s) / float(sides)
				var a1 := phase + TAU * float(s + 1) / float(sides)
				var d0 := Vector3(cos(a0), 0.0, sin(a0))
				var d1 := Vector3(cos(a1), 0.0, sin(a1))
				var n0 := (d0 * rise - Vector3.UP * grow) * sign_out
				var n1 := (d1 * rise - Vector3.UP * grow) * sign_out
				var normals: Array = []
				if smooth:
					normals = [n0, n1, n1, n0]
				quad(center + d0 * r0 + Vector3.UP * y0, center + d1 * r0 + Vector3.UP * y0,
					center + d1 * r1 + Vector3.UP * y1, center + d0 * r1 + Vector3.UP * y1, n0 + n1, normals)
		if cap_top:
			var top: Array = rings[rings.size() - 1]
			_cap(center, top[0], top[1], sides, phase, Vector3.UP * sign_out)
		if cap_bottom:
			var bottom: Array = rings[0]
			_cap(center, bottom[0], bottom[1], sides, phase, Vector3.DOWN * sign_out)


	func _cap(center: Vector3, y: float, radius: float, sides: int, phase: float, hint: Vector3) -> void:
		var middle := center + Vector3.UP * y
		for s in sides:
			var a0 := phase + TAU * float(s) / float(sides)
			var a1 := phase + TAU * float(s + 1) / float(sides)
			tri(middle, middle + Vector3(cos(a0), 0.0, sin(a0)) * radius, middle + Vector3(cos(a1), 0.0, sin(a1)) * radius, hint)


	## Konvexes Profil (Vector2: x = nach außen, y = Höhe) entlang "along" zu einem Prisma ziehen; origin = Mitte.
	func extrude(origin: Vector3, out: Vector3, along: Vector3, profile: Array, length: float) -> void:
		var half := along * (length / 2.0)
		var points: Array[Vector3] = []
		var middle := Vector3.ZERO
		for p: Vector2 in profile:
			var point := origin + out * p.x + Vector3.UP * p.y
			points.append(point)
			middle += point / float(profile.size())
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			quad(a - half, b - half, b + half, a + half, (a + b) / 2.0 - middle)
			tri(middle + half, a + half, b + half, along)
			tri(middle - half, a - half, b - half, -along)


	## Flaches Teil auf einer Zylinderwand (Fensterschlitz, Rippe): Winkel in Grad, 0° = +X, 90° = +Z.
	func on_cylinder(axis: Vector3, radius: float, degrees: float, y: float, size: Vector3) -> void:
		var angle := deg_to_rad(degrees)
		box(axis + Vector3(cos(angle), 0.0, sin(angle)) * radius + Vector3.UP * y, size, Basis(Vector3.UP, -angle))


	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var mats = ctx.materials
	# Panzerplatten (shaders/landmark_fortress_panels.gdshader): Plattenraster in Weltprojektion mit blauem Schein der
	# Lichtbänder. armour = Kastenprojektion für Kern, Pfeiler und den armour-Batch; armour_round projiziert um die
	# Zylinderachse (Bergfried, Türme – sonst springt das Raster an den 45°-Linien); armour_deck = wie armour, aber
	# ohne Spill-Bänder: Das Kommandodeck beginnt bei 8 m, das obere Band (7,95–8,9 m) läge sonst unmotiviert an
	# seinem Fuß (dort ist keine Lichtleiste, nur das weiße Fensterband weiter oben). Alles private ShaderMaterials,
	# kein make()-Cache wird verändert. Die Vorplatz-Props (Pylonen, Poller) behalten das schlichte make()-Material:
	# props.gd zieht ihr material_override als Haut auf die Splitter.
	var armour: Material = _panel_material(mats, false, center.y)
	var armour_round: Material = _panel_material(mats, true, center.y)
	var armour_deck: Material = _panel_material(mats, false, center.y, false)
	var armour_plain: Material = mats.make(Color(0.17, 0.21, 0.3), 0.6, 0.3)   # dunkles Blaugrau: Vorplatz-Props
	var trim: Material = mats.make(Color(0.33, 0.39, 0.5), 0.5, 0.4)       # heller Stahl: Kronen, Rippen, Mast
	var dark: Material = mats.make(Color(0.05, 0.06, 0.08), 0.7, 0.1)      # Schildplatten, Tore, Landefläche
	var concrete: Material = mats.make(Color(0.42, 0.42, 0.45), 0.9, 0.0)
	var blue := _glow(POLICE_BLUE, 5.0)
	var white := _glow(ICE_WHITE, 3.0)
	var amber := _glow(AMBER, 3.5)

	# --- Kernbau (begehbar, Zentrale der Polizei) ---------------------------------------------------------------
	var base := center + CORE_OFFSET
	var core := LandmarkKit.solid_box(parent, "PoliceHQCore", base, CORE, armour)
	LandmarkKit.make_enterable(ctx, core, CORE, Vector3.RIGHT, POLICE_BLUE, true, ROOF)
	LandmarkKit.mark_radar(core, RADAR_AT - Vector3(0.0, CORE.y / 2.0, 0.0), RADAR_YAW)

	# Batches in "Boden-Koordinaten" des Kerns: x/z lokal zur Kernmitte, y = Höhe über dem Gehweg
	var ground := Transform3D(Basis.IDENTITY, Vector3(0.0, -CORE.y / 2.0, 0.0))
	var batches := {}
	for key: String in ["armour", "trim", "dark", "blue", "white", "amber"]:
		var batch := Batch.new()
		batch.xform = ground
		batches[key] = batch

	_build_walls(batches)
	_build_roof(batches)
	_build_keep_details(batches, ground)
	_build_helipad(batches, ground)

	# --- Aufbauten auf dem Kern: ohne NavMesh-Stanzung, blenden mit dem Kern aus --------------------------------
	var deck := LandmarkKit.solid_box(parent, "PoliceDeck", base + Vector3(DECK_AT, CORE.y, DECK_AT), DECK, armour_deck, false)
	ctx.interiors.link(core, deck)
	var keep := LandmarkKit.solid_cylinder(parent, "PoliceKeep", base + Vector3(KEEP_AT, CORE.y, KEEP_AT), KEEP_RADIUS,
		KEEP_TOP - CORE.y, armour_round, false)
	ctx.interiors.link(core, keep)

	# Portalpfeiler links und rechts der Tür (massiv, lassen die 2-m-Tür frei)
	for side: float in [-1.0, 1.0]:
		var pier := LandmarkKit.solid_box(parent, "PolicePortalPier", base + Vector3(WALL + 0.3, 0.0, side * 1.7),
			Vector3(0.6, 3.75, 0.7), armour)
		ctx.interiors.link(core, pier)

	var batch_materials := {"armour": armour, "trim": trim, "dark": dark, "blue": blue, "white": white, "amber": amber}
	for key: String in batches:
		var batch: Batch = batches[key]
		if not batch.is_empty():
			var shadow: bool = key in ["armour", "trim", "dark"]
			LandmarkKit.deco(core, batch.commit(), batch_materials[key], Vector3.ZERO, shadow).name = "Police_" + key

	# --- Leuchtschrift POLIZEI auf den beiden Seiten zur Kamera -------------------------------------------------
	for normal: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var anchor: Node3D = buildings.ads.facade_anchor(core, "PoliceSign", normal,
			normal * (WALL + 0.3) + Vector3(SIGN_SHIFT * normal.z, SIGN_Y - CORE.y / 2.0, SIGN_SHIFT * normal.x))
		var label: Label3D = buildings.ads.neon_label("POLICE", 128, 0.0146, 26, Color(0.6, 0.78, 1.0))
		anchor.add_child(label)
		LandmarkKit.omni(core, POLICE_BLUE, 3.0, 10.0, normal * (WALL + 2.6) + Vector3(0.0, 0.8, 0.0))

	# Fluter an der Brüstung: Lichtkegel auf die Gasse zur Tür und auf die Garagenzufahrt
	LandmarkKit.spot(core, ICE_WHITE, 7.0, 15.0, 38.0, Vector3(WALL + 0.75, 4.7, 0.0), Vector3(0.5, -1.0, 0.0), 1.6)
	LandmarkKit.spot(core, ICE_WHITE, 7.0, 15.0, 38.0, Vector3(0.0, 4.7, WALL + 0.75), Vector3(0.0, -1.0, 0.5), 1.6)

	_build_beacons(ctx, core)
	_wanted_screen(ctx, buildings, core)

	# --- Ecktürme (der vierte ist der Bergfried auf dem Dach) ---------------------------------------------------
	var turret_meshes := _turret_meshes()
	var ring_mesh := MeshFactory.cylinder(2.31, 0.32)
	var turrets := {}
	for corner: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0)]:
		var turret := LandmarkKit.solid_cylinder(parent, "PoliceTurret", base + Vector3(corner.x * TURRET_AT, 0.0, corner.y * TURRET_AT),
			TURRET_RADIUS, TURRET_HEIGHT, armour_round)
		ctx.interiors.link(core, turret)
		LandmarkKit.deco(turret, turret_meshes[0], trim, Vector3.ZERO)
		LandmarkKit.deco(turret, turret_meshes[1], blue, Vector3.ZERO, false)
		LandmarkKit.deco(turret, ring_mesh, blue, Vector3(0.0, 10.05 - TURRET_HEIGHT / 2.0, 0.0), false)
		turrets[corner] = turret

	# Suchscheinwerfer auf den seitlichen Türmen: zwei schräge Strahlen, im Bild ein weites V über der Wache
	_searchlight(turrets[Vector2(1.0, -1.0)], Vector3(0.42, 1.0, -0.42), trim, white)
	_searchlight(turrets[Vector2(-1.0, 1.0)], Vector3(-0.42, 1.0, 0.42), trim, white)
	_front_turret(ctx, buildings, turrets[Vector2(1.0, 1.0)], trim, dark, blue)

	_build_forecourt(ctx, parent, center, lot, base, concrete, armour_plain, blue)

	return {"hq_body": core, "label_height": MAST_TOP + 0.6}


## Eigenes Leuchtmaterial (einmal je Farbe angelegt und für alle Teile dieser Farbe wiederverwendet). Bewusst NICHT
## ctx.materials.emissive(): das färbt derzeit ein gemeinsam gecachtes Material um (make-Cache) – alle Leuchtteile
## hätten dann die zuletzt angeforderte Farbe.
static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Panzerplatten-Material (shaders/landmark_fortress_panels.gdshader): 2 x 1,5 m Platten in Weltprojektion, Plattenton
## ±22 %, 18-cm-Fugen 45 % dunkler mit weicher Fase, Regenschlieren, nasser Sockel und der blaue Schein des äußeren
## Lichtbands (7,65–7,95 m): Band 6,8–7,65 m auf der Kernwand darunter, Band 7,95–8,9 m auf der Brüstung darüber –
## alle Höhen relativ zum Gehweg (ground_y). Der Schein ist Emission 0.2 PLUS ein Zug des Albedos Richtung Blau
## (spill_tint): reine Emission ging auf der ohnehin blau angestrahlten Wand unter. spill = false schaltet beide
## Bänder ab (Kommandodeck). radial = true projiziert um die Zylinderachse (Türme, Bergfried). Eigenes ShaderMaterial,
## kein make()-Cache. mats bleibt absichtlich untypisiert: register_weather() gibt es erst, wenn material_library.gd
## die Wetter-Registry bekommt – bis dahin bleibt die Nässe beim festen Shader-Wert 0.6 (nichts bricht).
static func _panel_material(mats, radial: bool, ground_y: float, spill: bool = true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PANEL_SHADER
	mat.set_shader_parameter("base_color", Color(0.22, 0.27, 0.38))   # hell genug für zwei Palettenstufen Plattenton
	mat.set_shader_parameter("metallic", 0.3)
	mat.set_shader_parameter("base_roughness", 0.72)
	mat.set_shader_parameter("wet_roughness", 0.5)
	mat.set_shader_parameter("wetness", 0.6)
	mat.set_shader_parameter("joint_x", 2.0)
	mat.set_shader_parameter("joint_y", 1.5)
	mat.set_shader_parameter("joint_width", 0.18)   # 2-3 px bei 45 m in der halben Auflösung
	mat.set_shader_parameter("joint_bevel", 0.18)
	mat.set_shader_parameter("joint_tilt", 0.5)
	mat.set_shader_parameter("joint_dark", 0.45)
	mat.set_shader_parameter("tone_spread", 0.22)
	mat.set_shader_parameter("streak_strength", 0.25)
	mat.set_shader_parameter("spill_color", POLICE_BLUE)
	mat.set_shader_parameter("spill_bands", Vector4(6.8, 7.65, 7.95, 8.9) if spill else Vector4(-100.0, -100.0, -100.0, -100.0))
	mat.set_shader_parameter("spill_strength", 0.2)
	mat.set_shader_parameter("spill_edge", 0.25)
	mat.set_shader_parameter("spill_tint", 0.35)
	mat.set_shader_parameter("ground_y", ground_y)
	mat.set_shader_parameter("spall", false)
	mat.set_shader_parameter("radial", 1 if radial else 0)
	if mats.has_method("register_weather"):
		mats.register_weather(mat)
	return mat


# ==============================================================================
#  KERNBAU
# ==============================================================================

## Fassaden +X (Portal, Schießscharten) und +Z (Garagentore), Schildplatten der Leuchtschrift.
static func _build_walls(batches: Dictionary) -> void:
	var armour: Batch = batches["armour"]
	var trim: Batch = batches["trim"]
	var dark: Batch = batches["dark"]
	var blue: Batch = batches["blue"]
	var amber: Batch = batches["amber"]
	var white: Batch = batches["white"]

	# Schildplatte + leuchtender Rahmen hinter der Schrift, auf beiden sichtbaren Seiten
	dark.box(Vector3(WALL + 0.13, SIGN_Y, SIGN_SHIFT), Vector3(0.26, 2.5, SIGN_WIDTH))
	blue.box(Vector3(WALL + 0.08, SIGN_Y, SIGN_SHIFT), Vector3(0.16, 2.68, SIGN_WIDTH + 0.18))
	dark.box(Vector3(SIGN_SHIFT, SIGN_Y, WALL + 0.13), Vector3(SIGN_WIDTH, 2.5, 0.26))
	blue.box(Vector3(SIGN_SHIFT, SIGN_Y, WALL + 0.08), Vector3(SIGN_WIDTH + 0.18, 2.68, 0.16))

	# +X: Vordach über der Tür (Keil mit schräger Oberseite), Lichtkante, Lichtstreifen an den Portalpfeilern
	# (nur 1 m tief und hoch angesetzt, damit es aus der Kamerasicht die Tür nicht verdeckt)
	armour.extrude(Vector3(WALL, 0.0, 0.0), Vector3.RIGHT, Vector3.BACK,
		[Vector2(0.0, 3.75), Vector2(1.0, 3.75), Vector2(1.0, 4.0), Vector2(0.0, 4.45)], 4.4)
	blue.box(Vector3(WALL + 1.02, 3.87, 0.0), Vector3(0.06, 0.2, 4.4))
	white.box(Vector3(WALL + 0.55, 3.73, 0.0), Vector3(0.7, 0.06, 2.4))  # Leuchtdecke unter dem Vordach
	for side: float in [-1.0, 1.0]:
		blue.box(Vector3(WALL + 0.62, 1.9, side * 1.7), Vector3(0.06, 2.6, 0.16))
		# geböschter Mauerfuß (Festung) zwischen Portal und Turm
		armour.extrude(Vector3(WALL, 0.0, side * 3.6), Vector3.RIGHT, Vector3.BACK,
			[Vector2(0.0, 0.0), Vector2(0.75, 0.0), Vector2(0.75, 0.3), Vector2(0.0, 1.6)], 2.9)
		# Schießscharten-Fenster zwischen zwei Panzerrippen
		for z: float in [2.85, 3.6, 4.35]:
			blue.box(Vector3(WALL + 0.04, 3.0, side * z), Vector3(0.08, 1.5, 0.2))
		for y: float in [1.95, 4.05]:
			trim.box(Vector3(WALL + 0.07, y, side * 3.6), Vector3(0.14, 0.16, 2.7))

	# +Z: zwei Rolltore der Fahrzeughalle mit Rippen, Sturz, Pfeilern und gelbem Warnlicht
	for side: float in [-1.0, 1.0]:
		var x := side * 2.35
		dark.box(Vector3(x, 1.6, WALL + 0.05), Vector3(3.7, 3.2, 0.1))
		for i in 5:
			trim.box(Vector3(x, 0.45 + 0.62 * float(i), WALL + 0.12), Vector3(3.7, 0.1, 0.06))
		amber.box(Vector3(x, 3.5, WALL + 0.42), Vector3(3.3, 0.14, 0.06))
	armour.box(Vector3(0.0, 3.5, WALL + 0.2), Vector3(9.4, 0.6, 0.4))
	for x: float in [-4.45, 0.0, 4.45]:
		armour.box(Vector3(x, 1.6, WALL + 0.2), Vector3(0.5, 3.2, 0.4))


## Brüstung mit umlaufendem blauem Lichtband, Dachterrasse, Kommandodeck-Fenster, Dachaufbauten.
static func _build_roof(batches: Dictionary) -> void:
	var armour: Batch = batches["armour"]
	var trim: Batch = batches["trim"]
	var dark: Batch = batches["dark"]
	var blue: Batch = batches["blue"]
	var white: Batch = batches["white"]

	# Brüstung: kragt 15 cm aus und reicht 90 cm über das Dach; die Ecken verschwinden in den Türmen
	for side: float in [-1.0, 1.0]:
		armour.box(Vector3(side * (WALL - 0.05), 8.1, 0.0), Vector3(0.4, 1.6, 12.9))
		armour.box(Vector3(0.0, 8.1, side * (WALL - 0.05)), Vector3(12.1, 1.6, 0.4))
		# Lichtband oben auf der Brüstung – von der Kamera aus rundum zu sehen
		blue.box(Vector3(side * (WALL - 0.05), 9.0, 0.0), Vector3(0.3, 0.2, 12.9))
		blue.box(Vector3(0.0, 9.0, side * (WALL - 0.05)), Vector3(12.5, 0.2, 0.3))
	# ... und ein zweites an der Außenseite der beiden sichtbaren Fassaden
	blue.box(Vector3(WALL + 0.17, 7.8, 0.0), Vector3(0.08, 0.3, 9.9))
	blue.box(Vector3(0.0, 7.8, WALL + 0.17), Vector3(9.9, 0.3, 0.08))
	dark.box(Vector3(0.0, 8.02, 0.0), Vector3(12.0, 0.06, 12.0))  # Terrassenbelag

	# Kommandodeck: Fensterband des Lagezentrums auf +X und +Z, Pfosten, Lichtkante am Deckrand
	var edge := DECK_AT + DECK.x / 2.0
	white.box(Vector3(edge + 0.03, 9.75, DECK_AT), Vector3(0.06, 0.9, 6.8))
	white.box(Vector3(DECK_AT, 9.75, edge + 0.03), Vector3(6.8, 0.9, 0.06))
	for i in 7:
		var t := DECK_AT - 3.4 + 6.8 * float(i) / 6.0
		armour.box(Vector3(edge + 0.06, 9.75, t), Vector3(0.12, 0.9, 0.14))
		armour.box(Vector3(t, 9.75, edge + 0.06), Vector3(0.14, 0.9, 0.12))
	for y: float in [9.2, 10.3]:
		trim.box(Vector3(edge + 0.06, y, DECK_AT), Vector3(0.12, 0.14, 7.2))
		trim.box(Vector3(DECK_AT, y, edge + 0.06), Vector3(7.2, 0.14, 0.12))
	blue.box(Vector3(edge + 0.02, 10.92, DECK_AT), Vector3(0.08, 0.14, DECK.x))
	blue.box(Vector3(DECK_AT, 10.92, edge + 0.02), Vector3(DECK.x, 0.14, 0.08))

	# Gestell des Fahndungs-Bildschirms (siehe _wanted_screen): Rahmen und zwei Stützen, zur Kamera gedreht
	var turn := Basis(Vector3.UP, PI / 4.0)
	var lean := turn * Basis(Vector3.RIGHT, -SCREEN_TILT)
	var stand := Vector3(SCREEN_AT, 0.0, SCREEN_AT)
	trim.box(stand + Vector3(0.0, SCREEN_Y, 0.0), Vector3(SCREEN.x + 0.36, SCREEN.y + 0.36, 0.2), lean)
	dark.box(stand + Vector3(0.0, SCREEN_Y, 0.0) + lean.z * 0.06, Vector3(SCREEN.x, SCREEN.y, 0.12), lean)
	for side: float in [-1.0, 1.0]:
		trim.box(stand + turn * Vector3(side * 1.5, 8.9, -0.55), Vector3(0.22, 1.8, 0.22), turn)

	# Dachaufbauten auf der Terrasse und dem Deck: Klimageräte, Luke, Oberlichter, Fluter-Gehäuse. Das Klimagerät
	# am Ostarm steht seit dem begehbaren Dach (ROOF) hinten in der Ecke – an seinem alten Platz steht der Aufzug –,
	# die Oberlichter rücken einen Meter vom Aufzugshaus weg. Das dritte Oberlicht am Südarm (x 0,4) entfällt: Dort
	# steht der Sockel des Radars (RADAR_AT).
	trim.box(Vector3(3.0, 8.45, -5.3), Vector3(1.7, 0.8, 1.3))
	trim.box(Vector3(-3.6, 8.45, 4.0), Vector3(1.3, 0.8, 1.7))
	trim.box(Vector3(-5.2, 11.35, 0.4), Vector3(1.4, 0.7, 1.8))
	trim.box(Vector3(0.4, 11.35, -5.2), Vector3(1.8, 0.7, 1.4))
	for i in 3:
		white.box(Vector3(2.9, 8.08, -2.6 + 1.5 * float(i)), Vector3(1.1, 0.06, 0.5))
		if i < 2:
			white.box(Vector3(-2.6 + 1.5 * float(i), 8.08, 3.9), Vector3(0.5, 0.06, 1.1))
	trim.box(Vector3(WALL + 0.6, 8.7, 0.0), Vector3(0.7, 0.35, 0.9))
	trim.box(Vector3(0.0, 8.7, WALL + 0.6), Vector3(0.9, 0.35, 0.7))


## Bergfried: Sockelring, Schießscharten, verglaste Kanzel (Leitstand), Gittermast, Antennen.
static func _build_keep_details(batches: Dictionary, _ground: Transform3D) -> void:
	var trim: Batch = batches["trim"]
	var blue: Batch = batches["blue"]
	var white: Batch = batches["white"]
	var axis := Vector3(KEEP_AT, 0.0, KEEP_AT)

	trim.loft(axis, [[11.0, KEEP_RADIUS], [11.0, 2.58], [11.4, 2.58], [11.4, KEEP_RADIUS]], 32)
	for degrees: float in [8.0, 45.0, 82.0]:
		blue.on_cylinder(axis, KEEP_RADIUS, degrees, 13.2, Vector3(0.12, 1.4, 0.26))
	# Kanzel: weitet sich nach oben (schräge Scheiben), flaches Kegeldach
	trim.loft(axis, [[KEEP_TOP - 0.4, KEEP_RADIUS], [KEEP_TOP, 2.55], [16.3, 3.3], [16.6, 3.3], [16.6, 2.9], [16.95, 1.3]], 32, true, true)
	white.loft(axis, [[14.68, 2.665], [16.16, 3.282]], 32)
	blue.loft(axis, [[16.36, 3.34], [16.55, 3.34]], 32)
	blue.loft(axis, [[16.66, 2.78], [16.73, 2.46]], 32)  # Lichtring auf dem Kanzeldach (liegt knapp über der Dachschräge)
	var lean := atan2(0.75, 1.8)
	for i in 12:
		var angle := TAU * float(i) / 12.0
		trim.box(axis + Vector3(cos(angle), 0.0, sin(angle)) * 2.99 + Vector3.UP * 15.42, Vector3(0.12, 1.7, 0.14),
			Basis(Vector3.UP, -angle) * Basis(Vector3(0.0, 0.0, 1.0), -lean))

	# Gittermast: vier Holme, Querriegel, Kopfplatte, Spitze mit Antennen-Querstäben
	trim.loft(axis, [[16.9, 0.95], [17.3, 0.95]], 16, true, true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			trim.box(axis + Vector3(sx * 0.42, 20.15, sz * 0.42), Vector3(0.12, 5.7, 0.12))
	for y: float in [18.3, 19.6, 20.9, 22.2]:
		for side: float in [-1.0, 1.0]:
			trim.box(axis + Vector3(side * 0.42, y, 0.0), Vector3(0.08, 0.08, 0.84))
			trim.box(axis + Vector3(0.0, y, side * 0.42), Vector3(0.84, 0.08, 0.08))
	trim.box(axis + Vector3(0.0, 23.0, 0.0), Vector3(1.3, 0.14, 1.3))
	trim.loft(axis, [[23.0, 0.09], [MAST_TOP, 0.04]], 8, true, true)
	trim.box(axis + Vector3(0.0, 24.3, 0.0), Vector3(1.8, 0.06, 0.06), Basis(Vector3.UP, PI / 4.0))
	trim.box(axis + Vector3(0.0, 25.2, 0.0), Vector3(1.1, 0.06, 0.06), Basis(Vector3.UP, PI / 4.0))
	# Die Radarschüssel am Mast ist weg: Das echte Radar der Zentrale (hq_radar.gd) steht auf der Terrasse (RADAR_AT)
	# und lässt sich dort hacken oder sprengen – eine zweite, unerreichbare Schüssel wäre nur Verwechslung.


## Runder Landeplatz auf dem Kommandodeck: Pilzfuß, dunkle Fläche, gelber Kreis, weißes H (zur Kamera gedreht).
static func _build_helipad(batches: Dictionary, ground: Transform3D) -> void:
	var armour: Batch = batches["armour"]
	var dark: Batch = batches["dark"]
	var blue: Batch = batches["blue"]
	var white: Batch = batches["white"]
	var amber: Batch = batches["amber"]

	armour.loft(Vector3.ZERO, [[DECK.y + CORE.y, 1.5], [PAD_TOP - 0.28, PAD_RADIUS], [PAD_TOP, PAD_RADIUS]], 32, true, true)
	dark.loft(Vector3.ZERO, [[PAD_TOP, PAD_RADIUS - 0.14], [PAD_TOP + 0.03, PAD_RADIUS - 0.14]], 32, true, true)
	blue.loft(Vector3.ZERO, [[PAD_TOP - 0.24, PAD_RADIUS + 0.04], [PAD_TOP - 0.06, PAD_RADIUS + 0.04]], 32)
	amber.loft(Vector3.ZERO, [[PAD_TOP + 0.05, 2.62], [PAD_TOP + 0.05, 2.34]], 32)  # von außen nach innen = Oberseite
	# H: Holme laufen im Bild senkrecht (Kamera schaut entlang -X/-Z)
	white.xform = ground * Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		white.box(Vector3(side * 0.8, PAD_TOP + 0.05, 0.0), Vector3(0.36, 0.04, 2.4))
	white.box(Vector3(0.0, PAD_TOP + 0.05, 0.0), Vector3(1.24, 0.04, 0.36))
	white.xform = ground


## Fahndungs-Bildschirm auf der Dachterrasse: das wachsame Auge der Polizei als Holo-Bild vor dunkler Platte; bei
## einer Fahndung zeigt das Spiel dort (Gruppe "wanted_screens", siehe wanted_posters.gd) die Fahndungsbilder der Agenten.
static func _wanted_screen(ctx, buildings, core: Node3D) -> void:
	var facing := Vector3(1.0, 0.0, 1.0).normalized()
	var anchor: Node3D = buildings.ads.facade_anchor(core, "PoliceWantedScreen", facing,
		Vector3(SCREEN_AT, SCREEN_Y - CORE.y / 2.0, SCREEN_AT))
	anchor.rotation.x = -SCREEN_TILT
	var quad := QuadMesh.new()
	quad.size = SCREEN
	var material: ShaderMaterial = ctx.materials.projection(POLICE_BLUE, ICE_WHITE, buildings.ads.CONTENT_EYE, 2.4, 0.0, false)
	var screen := LandmarkKit.deco(anchor, quad, material, Vector3(0.0, 0.0, 0.14), false)
	screen.add_to_group("ad_screens")
	screen.add_to_group("wanted_screens")   # außer den Kreuzungen die einzige Fahndungstafel der Stadt


## Blinkende Lichter: vier Randlichter am Landeplatz (Lauflicht), rotes Warnlicht auf dem Mast; Licht über dem Platz.
static func _build_beacons(ctx, core: Node3D) -> void:
	var lift := -CORE.y / 2.0
	var lamp := MeshFactory.sphere(0.18, 0.36)
	var pad_glow := _glow(AMBER, 8.0)
	for i in 4:
		var angle := TAU * float(i) / 4.0
		var pad_light := LandmarkKit.deco(core, lamp, pad_glow,
			Vector3(cos(angle) * 2.98, PAD_TOP + 0.12 + lift, sin(angle) * 2.98), false)
		ctx.lights.add_blink(pad_light, null, 0.5 * float(i))
	LandmarkKit.omni(core, ICE_WHITE, 2.4, 9.0, Vector3(0.6, PAD_TOP + 2.6 + lift, 0.6))

	# Arbeitslicht am Mastfuß: hebt Gittermast und Kanzeldach aus der Nacht
	LandmarkKit.omni(core, ICE_WHITE, 2.2, 8.0, Vector3(KEEP_AT + 1.0, 19.0 + lift, KEEP_AT + 1.0))
	var mast_top := Vector3(KEEP_AT, MAST_TOP + 0.15 + lift, KEEP_AT)
	var red_glow := _glow(ALARM_RED, 8.0)
	LandmarkKit.deco(core, MeshFactory.sphere(0.14, 0.28), _glow(ALARM_RED, 2.0), Vector3(KEEP_AT, 23.25 + lift, KEEP_AT), false)
	var beacon := LandmarkKit.deco(core, MeshFactory.sphere(0.26, 0.52), red_glow, mast_top, false)
	var beacon_light := LandmarkKit.omni(core, ALARM_RED, 2.0, 7.0, mast_top)
	ctx.lights.add_blink(beacon, beacon_light, 0.6)


# ==============================================================================
#  TÜRME
# ==============================================================================

## Gemeinsame Meshes aller Ecktürme (lokal zur Turmmitte): [Panzerung in hellem Stahl, blaue Schießscharten].
static func _turret_meshes() -> Array:
	var lift := Transform3D(Basis.IDENTITY, Vector3(0.0, -TURRET_HEIGHT / 2.0, 0.0))
	var steel := Batch.new()
	steel.xform = lift
	# geböschter Fuß, zwei Reifen, auskragende Krone mit Zinnen, Sockel für Scheinwerfer/Blaulicht
	steel.loft(Vector3.ZERO, [[0.0, 2.05], [1.5, 1.76], [1.5, TURRET_RADIUS]], 32)
	for y: float in [3.9, 7.3]:
		steel.loft(Vector3.ZERO, [[y, TURRET_RADIUS], [y, 1.82], [y + 0.35, 1.82], [y + 0.35, TURRET_RADIUS]], 32)
	steel.loft(Vector3.ZERO, [[8.5, TURRET_RADIUS], [9.5, 2.25], [10.6, 2.25]], 32, true, true)
	for i in 8:
		steel.on_cylinder(Vector3.ZERO, 2.03, 22.5 + 45.0 * float(i), 10.95, Vector3(0.42, 0.7, 0.95))
	steel.loft(Vector3.ZERO, [[10.6, 0.6], [11.1, 0.6]], 16, true, true)

	var slits := Batch.new()
	slits.xform = lift
	for degrees: float in [10.0, 45.0, 80.0]:
		for y: float in [2.8, 5.7]:
			slits.on_cylinder(Vector3.ZERO, TURRET_RADIUS, degrees, y, Vector3(0.12, 1.4, 0.24))
	return [steel.commit(), slits.commit()]


## Suchscheinwerfer auf der Turmkrone: Trommel, Linse und ein schräger Lichtstrahl in den Himmel.
static func _searchlight(turret: Node3D, direction: Vector3, housing: Material, lens: Material) -> void:
	var head := LandmarkKit.group(turret, "Searchlight", Vector3(0.0, 11.55 - TURRET_HEIGHT / 2.0, 0.0))
	head.basis = Basis(Quaternion(Vector3.UP, direction.normalized()))
	LandmarkKit.deco(head, MeshFactory.cylinder(0.8, 1.0), housing, Vector3.ZERO)
	LandmarkKit.deco(head, MeshFactory.cylinder(0.66, 0.08), lens, Vector3(0.0, 0.5, 0.0), false)
	LandmarkKit.sky_beam(head, ICE_WHITE, Vector3(0.0, 0.55, 0.0), 30.0, 0.62, 3.4, 0.65)


## Vorderer Turm (der Kamera am nächsten): Blaulicht-Balken auf der Krone, senkrechter 警察-Ausleger zur Kamera.
static func _front_turret(ctx, buildings, turret: Node3D, steel: Material, plate: Material, blue: Material) -> void:
	var bar := LandmarkKit.group(turret, "PoliceLightBar", Vector3(0.0, 11.25 - TURRET_HEIGHT / 2.0, 0.0))
	bar.rotation.y = PI / 4.0  # Längsachse quer zur Blickrichtung
	LandmarkKit.deco(bar, MeshFactory.box(Vector3(2.4, 0.3, 0.8)), steel, Vector3.ZERO)
	var lens := MeshFactory.box(Vector3(1.0, 0.42, 0.66))
	var flash := MeshFactory.box(Vector3(1.08, 0.5, 0.74))
	var colors: Array[Color] = [POLICE_BLUE, ALARM_RED]
	for i in 2:
		var x := -0.6 + 1.2 * float(i)
		# schwach glimmende Haube (immer sichtbar), darüber der grelle Blitz – blau und rot im Wechsel
		LandmarkKit.deco(bar, lens, _glow(colors[i], 1.3), Vector3(x, 0.36, 0.0), false)
		var burst := LandmarkKit.deco(bar, flash, _glow(colors[i], 10.0), Vector3(x, 0.38, 0.0), false)
		var glow := LandmarkKit.omni(bar, colors[i], 2.2, 8.0, Vector3(x, 1.0, 0.0))
		ctx.lights.add_blink(burst, glow, float(i))

	var facing := Vector3(1.0, 0.0, 1.0).normalized()
	var blade: Node3D = buildings.ads.facade_anchor(turret, "PoliceBlade", facing,
		facing * (TURRET_RADIUS + 0.45) + Vector3(0.0, 5.2 - TURRET_HEIGHT / 2.0, 0.0))
	LandmarkKit.deco(blade, MeshFactory.box(Vector3(2.0, 4.4, 0.24)), plate, Vector3.ZERO)
	LandmarkKit.deco(blade, MeshFactory.box(Vector3(2.16, 4.56, 0.14)), blue, Vector3(0.0, 0.0, -0.02), false)
	var kanji: Label3D = buildings.ads.neon_label("警\n察", 128, 0.0125, 22, Color(0.6, 0.78, 1.0))
	kanji.position = Vector3(0.0, 0.0, 0.14)
	blade.add_child(kanji)


# ==============================================================================
#  VORPLATZ
# ==============================================================================

## Betonleitwände und Poller entlang der Grundstückskante (+X, +Z), Lichtpylonen an der Gasse zur Tür.
## Frei bleiben: die 5 m breite Gasse vor der Tür, die Garagenzufahrt (nur Poller) und die vordere Ecke.
static func _build_forecourt(ctx, parent: Node3D, center: Vector3, lot: float, base: Vector3, concrete: Material,
		armour: Material, blue: Material) -> void:
	var edge := lot / 2.0 - 0.7
	var yard := LandmarkKit.group(parent, "PoliceForecourt", center)
	var feet := Batch.new()
	var lights := Batch.new()
	var door_z := base.z - center.z
	var jersey := [Vector2(-0.36, 0.0), Vector2(0.36, 0.0), Vector2(0.18, 0.5), Vector2(-0.18, 0.5)]

	# Leitwände: [Mitte entlang der Kante, steht an der +X-Kante?]
	var walls := [[-8.3, true], [-5.5, true], [3.1, true], [5.9, true], [-8.3, false], [5.9, false]]
	for entry: Array in walls:
		var along: float = entry[0]
		var on_x: bool = entry[1]
		var pos: Vector3 = Vector3(edge, 0.0, along) if on_x else Vector3(along, 0.0, edge)
		var size: Vector3 = Vector3(0.34, 0.95, 2.6) if on_x else Vector3(2.6, 0.95, 0.34)
		var barrier := LandmarkKit.solid_box(parent, "PoliceBarrier", center + pos, size, concrete)
		LandmarkKit.tag_prop_centered(barrier, "barrier", size.y)
		var out: Vector3 = Vector3.RIGHT if on_x else Vector3.BACK
		var run: Vector3 = Vector3.BACK if on_x else Vector3.RIGHT
		feet.extrude(pos, out, run, jersey, 2.6)
		# Der Leuchtstreifen sitzt jetzt AM Riegel statt im Sammel-Mesh des Vorplatzes: sonst bliebe nach dem
		# Treffer ein blauer Strich in 0,8 m Höhe in der Luft stehen. Körpermitte 0,475 m, also lokal 0,325 m.
		# Der ausgestellte Betonsockel (jersey-Profil, 0,5 m hoch) bleibt bewusst im Sammel-Mesh – ein Profilzug
		# lässt sich nicht als Standardmesh nachbauen, und ein stehenbleibender Betonfuß liest sich als Rest
		# des weggeschossenen Riegels, nicht als Fehler.
		LandmarkKit.deco(barrier, MeshFactory.box(size + Vector3(0.05, -0.85, 0.05) - run * 0.5), blue,
			Vector3(0.0, 0.325, 0.0), false)

	# Lichtpylonen beidseits der Gasse zur Tür
	for side: float in [-1.0, 1.0]:
		var pos := Vector3(edge, 0.0, door_z + side * 2.85)
		var pylon := LandmarkKit.solid_box(parent, "PoliceGatePylon", center + pos, Vector3(0.55, 2.7, 0.55), armour)
		LandmarkKit.tag_prop_centered(pylon, "gate_post", 2.7)
		# Die drei Leuchtteile (zwei gekreuzte Bänder, Kopfplatte) hängen am Pylon statt im Vorplatz-Mesh –
		# sonst stünde nach dem Treffer ein blaues Kreuz ohne Pfosten da. Körpermitte 1,35 m: 1,5 -> 0,15, 2,76 -> 1,41.
		LandmarkKit.deco(pylon, MeshFactory.box(Vector3(0.61, 1.9, 0.16)), blue, Vector3(0.0, 0.15, 0.0), false)
		LandmarkKit.deco(pylon, MeshFactory.box(Vector3(0.16, 1.9, 0.61)), blue, Vector3(0.0, 0.15, 0.0), false)
		LandmarkKit.deco(pylon, MeshFactory.box(Vector3(0.4, 0.12, 0.4)), blue, Vector3(0.0, 1.41, 0.0), false)
		# Leitlinien im Boden von der Kante bis zum Portal
		var from_x := base.x - center.x + WALL + 1.2
		lights.box(Vector3((from_x + edge + 0.7) / 2.0, 0.02, door_z + side * 2.3), Vector3(edge + 0.7 - from_x, 0.04, 0.14))

	# Poller vor der Garagenzufahrt (Autos bleiben draußen, Fußgänger kommen durch)
	for i in 6:
		var pos := Vector3(-5.6 + 1.8 * float(i), 0.0, edge)
		var bollard := LandmarkKit.solid_cylinder(parent, "PoliceBollard", center + pos, 0.2, 0.95, armour)
		# Sorte "bollard_post", NICHT "bollard": "bollard" ist eine reine MultiMesh-Sorte des Straßen-Clutters,
		# deren Zerstörungszweig ungeprüft auf die MultiMesh-Instanz zugreift – ein Knoten dort wäre ein
		# Nullzugriff beim ersten Treffer.
		LandmarkKit.tag_prop_centered(bollard, "bollard_post", 0.95)
		# Leuchtband am Poller statt im Vorplatz-Mesh (Körpermitte 0,475 m, Band 0,72–0,86 -> lokal 0,315 m).
		# Statt des 12-eckigen Drehkörpers ein Zylinder aus dem Cache (16 Segmente bei r 0,225): auf 2,5 cm
		# Überstand über dem Poller sieht man den Unterschied nicht.
		LandmarkKit.deco(bollard, MeshFactory.cylinder(0.225, 0.14), blue, Vector3(0.0, 0.315, 0.0), false)

	LandmarkKit.deco(yard, feet.commit(), concrete, Vector3.ZERO)
	LandmarkKit.deco(yard, lights.commit(), blue, Vector3.ZERO, false)
	SteamVent.build(parent, center + Vector3(-6.4, 0.0, 8.1), ctx.materials)
