extends RefCounted
## barracks.gd – Wahrzeichen MILIZ-KASERNE (Zentrale der Miliz) auf einem Einzelblock (20 x 20 m).
## Ummauerter Militärhof: 3 m hohe Betonmauer mit grüner Lichtleiste entlang der Grundstückskante, breite Tore mit
## Warnstreifen nach +X und +Z, drei Eck-Wachtürme (zwei davon mit Suchscheinwerfer in den Hof). Hinten (-X/-Z) steht
## der Kommandobunker: begehbarer Kern (hq_body) mit schrägen Strebepfeilern, abgeschrägtem Aufbau, Beobachtungskuppel,
## Antennenmast und dem Kommandoturm, der einen großen grünen Holo-Stern (Emblem der Miliz) in den
## Himmel projiziert – daran erkennt man die Kaserne schon von Weitem. Der Stern steht fest zur Kamera gedreht
## (die Kamera dreht sich nie), zweifarbig facettiert wie ein Militärstern; ein zweiter, drehender Holo-Stern und ein
## gegenläufiger Ring sorgen nur für das Flimmern. Im Hof: Fahrspuren von beiden Toren zur Bunkertür, Pfeile vor der
## Tür, Exerzierplatz-Linien, ein geparkter Radpanzer, Kisten und Panzersperren (Tschechenigel).
## Farbkonzept: Beton und Füll-Lichter neutral (kühles Weiß), Grün nur als Signal (Lichtleisten, Tür, Stern).
##
## Fast alle Zierteile werden je Material zu EINEM ArrayMesh zusammengefasst (Klasse Shape): Das hält die Zahl der
## MeshInstance3D klein und erlaubt trotzdem viele Details (Pfeiler, Mauerkronen, Schrägen). Nur Teile mit Kollision
## (Mauerstücke, Torpfeiler, Turmschäfte, Kisten, Panzer, Bunkerkern) sind eigene Körper aus dem LandmarkKit.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const PANEL_SHADER := preload("res://shaders/landmark_fortress_panels.gdshader")

const MILITIA := Color(0.45, 0.95, 0.3)
const WALL_HEIGHT := 3.0
const WALL_THICKNESS := 0.6
const WALL_INSET := 0.5          # Mittellinie der Mauer so weit innerhalb der Grundstückskante (Platz für Pfeiler)
const CORE := Vector3(11.0, 5.0, 11.0)
const GATE_EAST_WIDTH := 5.0     # lichte Weite des Tors nach +X
const GATE_SOUTH_WIDTH := 5.0    # lichte Weite des Tors nach +Z
const LANE_HALF := 1.65          # halbe Breite der markierten Fahrspuren (frei ist deutlich mehr)
const OUTER_POST_DISTANCE := 2.6   # Wachposten vor der Mauer: so weit außerhalb der Mauerlinie (auf dem Gehweg)
const OUTER_POST_ALONG := [1.8, 6.0]   # und so weit neben dem Rand der Toröffnung, an der Mauer entlang (je Seite)
const TOWER_HEIGHT := 4.7        # Schaft der Eck-Wachtürme
const TOWER_INSET := 0.75        # Turmmitte so weit innerhalb der Mauer-Mittellinie (Abstand zu den Torpfeilern)
const STAR_HEIGHT := 19.0        # Mitte des Holo-Sterns über dem Boden
const STAR_RADIUS := 2.6
const LABEL_HEIGHT := 23.2
const SEARCH_COLOR := Color(0.85, 0.9, 1.0)   # kühles Weiß wie die übrigen Suchscheinwerfer im Spiel
const FILL_COLOR := Color(0.85, 0.92, 1.0)    # neutrale Füll-Lichter: Beton bleibt Beton, Grün bleibt Signal
## Oberkante des abgeschrägten Aufbaus (Sims der zweiten Stufe) über der Bunker-Unterkante: Krempe 5,3 + zwei Stufen
## zu je 1,05 + 0,2 (siehe _build_bunker). Das ist der Fußboden des begehbaren Dachs.
const ROOF_TOP := 7.8
## BEGEHBARES DACH (Plan H2, landmark_kit.make_enterable): die 7 x 7 m große Plattform auf dem Aufbau. Der Bunker hat
## nur ein Geschoss – der Lift steht als KIOSK mitten in der Halle (Wand -X der Deckbox, Tür zur Bunkertür), oben
## kommt man zwischen Kommandoturm und Mast heraus. Sperrflächen: Kuppel (Achteck als Kreuz aus drei Rechtecken),
## Kommandoturm, Mast. Die Dachposten bleiben auf der Krempe (übliche Wahl). Kein Landeplatz (zu eng).
## Koordinaten lokal zur Bunkermitte; die Plattform liegt um (-0,5, -0,5) versetzt wie der Aufbau.
const ROOF := {
	"deck": {"center": Vector2(-0.5, -0.5), "half": Vector2(3.5, 3.5)},
	"y": ROOF_TOP,
	"lift": [Vector3.LEFT, -0.2],
	"blockers": [
		{"center": Vector2(1.1, 1.1), "half": Vector2(1.62, 0.67)},
		{"center": Vector2(1.1, 1.1), "half": Vector2(0.67, 1.62)},
		{"center": Vector2(1.1, 1.1), "half": Vector2(1.15, 1.15)},
		{"center": Vector2(-2.8, -2.8), "half": Vector2(1.15, 1.15)},
		{"center": Vector2(-2.7, 1.9), "half": Vector2(0.35, 0.35)},
	],
	"light": Vector2(-0.6, -1.4),
}
## Radar am alten Platz der Deko-Schüssel, Schirm nach -X: Standplatz (-0,6, -2,7) zwischen Turm und Radar.
const RADAR_AT := Vector3(1.3, ROOF_TOP, -2.7)
const RADAR_YAW := -PI / 2.0


## Sammelt Dreiecke (flach schattiert) für ein ArrayMesh. tri() dreht den Umlaufsinn selbst so, dass die Vorderseite
## (Godot: im Uhrzeigersinn) in Richtung outward zeigt – damit kann keine Fläche versehentlich nach innen zeigen.
class Shape:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		if n.dot(outward) < 0.0:
			var swap := b
			b = c
			c = swap
			n = -n
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		normals.append(n)
		normals.append(n)
		normals.append(n)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		tri(a, b, c, outward)
		tri(a, c, d, outward)

	## Quader um center; rot dreht ihn um seine Mitte.
	func box(center: Vector3, size: Vector3, rot := Basis.IDENTITY) -> void:
		var h := size / 2.0
		for axis in 3:
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			for side: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = side
				var du := Vector3.ZERO
				du[a1] = h[a1]
				var dv := Vector3.ZERO
				dv[a2] = h[a2]
				var c := n * h[axis]
				quad(center + rot * (c - du - dv), center + rot * (c + du - dv), center + rot * (c + du + dv),
					center + rot * (c - du + dv), rot * n)

	## Pyramidenstumpf auf rechteckigem Grundriss: base = Mitte der Unterkante, bottom/top = halbe Kantenlängen (x, z),
	## shift verschiebt die Oberkante (x, z) -> schräge Strebepfeiler mit senkrechter Rückseite.
	func frustum(base: Vector3, bottom: Vector2, top: Vector2, height: float, shift := Vector2.ZERO) -> void:
		var tc := base + Vector3(shift.x, height, shift.y)
		var b: Array[Vector3] = [base + Vector3(-bottom.x, 0.0, -bottom.y), base + Vector3(bottom.x, 0.0, -bottom.y),
			base + Vector3(bottom.x, 0.0, bottom.y), base + Vector3(-bottom.x, 0.0, bottom.y)]
		var t: Array[Vector3] = [tc + Vector3(-top.x, 0.0, -top.y), tc + Vector3(top.x, 0.0, -top.y),
			tc + Vector3(top.x, 0.0, top.y), tc + Vector3(-top.x, 0.0, top.y)]
		var hints: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
		for i in 4:
			var j := (i + 1) % 4
			quad(b[i], b[j], t[j], t[i], hints[i])
		quad(t[0], t[1], t[2], t[3], Vector3.UP)

	## Vieleck-Säule (auch Kegelstumpf) mit Deckeln; Achse = rot.y, base = Mitte der Unterseite.
	func prism(base: Vector3, radius_bottom: float, radius_top: float, height: float, sides: int, rot := Basis.IDENTITY,
			phase := 0.0) -> void:
		var top_center := base + rot * Vector3(0.0, height, 0.0)
		for i in sides:
			var a0 := phase + TAU * float(i) / float(sides)
			var a1 := phase + TAU * float(i + 1) / float(sides)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var p0 := base + rot * (d0 * radius_bottom)
			var p1 := base + rot * (d1 * radius_bottom)
			var q0 := top_center + rot * (d0 * radius_top)
			var q1 := top_center + rot * (d1 * radius_top)
			quad(p0, p1, q1, q0, rot * (d0 + d1))
			tri(top_center, q0, q1, rot * Vector3.UP)
			tri(base, p0, p1, rot * Vector3.DOWN)

	## Facettierter Stern in der XY-Ebene (Spitzen außen, Mitte nach vorn und hinten herausgezogen); rot dreht ihn.
	## facets: -1 = alle Facetten, 0 = nur die linken Hälften der Zacken, 1 = nur die rechten (zweifarbiger Militärstern
	## aus zwei Meshes).
	func star(center: Vector3, outer: float, inner: float, thickness: float, points: int, rot := Basis.IDENTITY,
			facets := -1) -> void:
		var rim: Array[Vector3] = []
		for i in points * 2:
			var angle := PI / 2.0 + PI * float(i) / float(points)
			var r := outer if i % 2 == 0 else inner
			rim.append(center + rot * Vector3(cos(angle) * r, sin(angle) * r, 0.0))
		for side: float in [-1.0, 1.0]:
			var apex := center + rot * Vector3(0.0, 0.0, thickness * side)
			for i in rim.size():
				if facets >= 0 and i % 2 != facets:
					continue
				tri(apex, rim[i], rim[(i + 1) % rim.size()], rot * Vector3(0.0, 0.0, side))

	func is_empty() -> bool:
		return vertices.is_empty()

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Alles, was die Bauabschnitte teilen: Materialien und die Sammel-Meshes. Koordinaten der Shapes sind lokal zur
## Platzmitte (Hof) bzw. zur Mitte der Bunker-Unterkante (Bunker).
class Site:
	var ctx
	var parent: Node3D
	var center: Vector3
	var half: float
	var wall_line: float       # Abstand der Mauer-Mittellinie von der Platzmitte
	var core_center: float     # x und z der Bunkermitte (lokal)
	var core_face: float       # x bzw. z der Bunkerfronten zum Hof (lokal)
	var gate_south_x: float    # Mitte des Tors nach +Z
	var gate_east_z: float     # Mitte des Tors nach +X

	var concrete: Material
	var concrete_wall: Material   # wie concrete, dazu der grüne Schein der Mauerleiste (2,2–3,0 m)
	var dark: Material
	var olive: Material
	var steel: Material
	var glow: Material
	var marking: Material
	var white: Material
	var hazard: Material
	var star_light: Material   # helle Facetten der Sterne (landet auf dem hellsten Grün der Palette)
	var star_dark: Material    # dunkle Facetten (sattes Miliz-Grün)

	# Hof (lokal zur Platzmitte)
	var s_dark := Shape.new()
	var s_olive := Shape.new()
	var s_steel := Shape.new()
	var s_glow := Shape.new()
	var s_marking := Shape.new()
	var s_white := Shape.new()
	var s_hazard := Shape.new()
	# Bunker (lokal zur Mitte der Bunker-Unterkante)
	var b_concrete := Shape.new()
	var b_dark := Shape.new()
	var b_olive := Shape.new()
	var b_glow := Shape.new()


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var site := Site.new()
	site.ctx = ctx
	site.parent = parent
	site.center = center
	site.half = lot / 2.0
	site.wall_line = site.half - WALL_INSET
	site.core_center = -site.half + 0.35 + CORE.x / 2.0
	site.core_face = site.core_center + CORE.x / 2.0
	# Tore so gelegt, dass ihre Pfeiler frei neben den Eck-Wachtürmen stehen (nicht in deren Kanzel stecken)
	site.gate_south_x = site.core_face + 2.5
	site.gate_east_z = site.core_center + 0.5
	# Schalungsbeton (shaders/landmark_fortress_panels.gdshader): 2,4 x 0,6 m Schalungsbänder, Feuchtflecken, helle
	# Abplatzer. concrete für Bunker, Strebepfeiler-Stubs, Wachtürme und den b_concrete-Batch; concrete_wall zusätzlich
	# mit dem grünen Schein der Mauerleiste für Mauerstücke und Torpfeiler. Private ShaderMaterials, kein make()-Cache.
	site.concrete = _panel_material(mats, Vector4(-100.0, -100.0, -100.0, -100.0), 0.0, center.y)
	site.concrete_wall = _panel_material(mats, Vector4(2.2, 3.0, -100.0, -100.0), 0.18, center.y)
	site.dark = mats.make(Color(0.2, 0.24, 0.2), 0.9, 0.0)
	site.olive = mats.make(Color(0.3, 0.4, 0.18), 0.7, 0.2)
	site.steel = mats.metal
	site.glow = _emissive(Color(0.25, 1.0, 0.35), 2.4)
	site.marking = _emissive(Color(0.6, 1.0, 0.5), 1.3)
	site.white = _emissive(Color(0.85, 1.0, 0.8), 5.0)
	site.hazard = _hazard_material()
	# Große Leuchtflächen müssen deutlich schwächer sein als die dünnen Leisten, sonst kippen sie nach Tonemapping und
	# Palette ins Blassgelbe statt ins Grüne
	site.star_light = _emissive(Color(0.45, 1.0, 0.4), 1.15)
	site.star_dark = _emissive(Color(0.1, 0.85, 0.3), 0.75)

	var core := _build_bunker(site)
	_build_walls(site)
	# Tor nach +X liegt vor der Bunkertür, Tor nach +Z führt über die Nord-Süd-Spur dorthin
	_build_gate(site, buildings, Vector3.RIGHT, Vector3(site.wall_line, 0.0, site.gate_east_z), GATE_EAST_WIDTH, "MILITIA", 1.0)
	_build_gate(site, buildings, Vector3.BACK, Vector3(site.gate_south_x, 0.0, site.wall_line), GATE_SOUTH_WIDTH, "RESTRICTED", 1.0)
	_build_towers(site)
	_build_yard(site)
	_commit(site, core)
	_mark_security(site, core)
	return {"hq_body": core, "label_height": LABEL_HEIGHT}


## WACHPOSTEN VOR DEN MAUERN (Nutzerwunsch 2026-10-08: „mehr wachen vor den mauern postieren“). faction_squads.gd liest das Meta
## outer_posts am Bunkerkörper (hq_body), wenn es die Zentrale gründet – wie beim Radarplatz (LandmarkKit.mark_radar), kein Knoten,
## kein Würfel: [{pos (Welt), face (nach außen)}], Posten auf dem Gehweg beiderseits jedes Tors und ein Stück weiter an der Mauer
## entlang. Nur, was noch vor der Mauerstrecke liegt (die Eckenden der Grundstückskante sind Straße).
## Den SPERRBEREICH hinter dem Tor (das Schild „RESTRICTED“) gibt es hier bewusst NICHT als Spielcode: Das löst der Missionseditor
## (Nutzer 2026-10-08) – Zone hinter dem Tor, Regel „in zone“ mit ALARM/SPAWN/MESSAGE.
static func _mark_security(site: Site, core: StaticBody3D) -> void:
	var posts: Array = []
	var gates := [
		[Vector3.RIGHT, Vector3(site.wall_line, 0.0, site.gate_east_z), GATE_EAST_WIDTH],
		[Vector3.BACK, Vector3(site.gate_south_x, 0.0, site.wall_line), GATE_SOUTH_WIDTH],
	]
	for gate: Array in gates:
		var normal: Vector3 = gate[0]
		var at: Vector3 = gate[1]
		var tangent := normal.cross(Vector3.UP)
		for along: float in OUTER_POST_ALONG:
			for side: float in [-1.0, 1.0]:
				var local := at + normal * OUTER_POST_DISTANCE + tangent * side * (float(gate[2]) / 2.0 + along)
				if absf(local.x * tangent.x + local.z * tangent.z) > site.wall_line - 1.0:
					continue   # hinter dem Ende der Mauer (um die Ecke herum ist Straße)
				posts.append({"pos": site.center + local, "face": normal})
	core.set_meta("outer_posts", posts)


# ==============================================================================
#  KOMMANDOBUNKER
# ==============================================================================

## Position relativ zur Bunker-Unterkante -> lokal zum Kern-Körper (dessen Ursprung in der Mitte liegt).
static func _b(pos: Vector3) -> Vector3:
	return pos - Vector3(0.0, CORE.y / 2.0, 0.0)


static func _build_bunker(site: Site) -> StaticBody3D:
	var ctx = site.ctx
	var base := site.center + Vector3(site.core_center, 0.0, site.core_center)
	var core := LandmarkKit.solid_box(site.parent, "BarracksCore", base, CORE, site.concrete)
	LandmarkKit.make_enterable(ctx, core, CORE, Vector3.RIGHT, MILITIA, true, ROOF)
	LandmarkKit.mark_radar(core, _b(RADAR_AT), RADAR_YAW)

	var hx := CORE.x / 2.0
	var top := CORE.y
	# Dachkrempe (kragt aus); das Lichtband sitzt AUSSEN auf der Krempe – unter dem Überstand sähe es die Kamera nie
	site.b_dark.box(Vector3(0.0, top, 0.0), Vector3(CORE.x + 0.5, 0.6, CORE.z + 0.5))
	site.b_glow.box(Vector3(0.0, top - 0.02, 0.0), Vector3(CORE.x + 0.64, 0.2, CORE.z + 0.64))

	# Schräge Strebepfeiler an den beiden Hofseiten; die inneren der +X-Seite rahmen die Tür
	for offset: float in [-4.9, -2.35, 2.35, 4.9]:
		site.b_concrete.frustum(Vector3(hx + 0.4, 0.0, offset), Vector2(0.4, 0.5), Vector2(0.07, 0.4), 4.4, Vector2(-0.33, 0.0))
	for offset: float in [-4.9, -1.65, 1.65, 4.9]:
		site.b_concrete.frustum(Vector3(offset, 0.0, hx + 0.4), Vector2(0.5, 0.4), Vector2(0.4, 0.07), 4.4, Vector2(0.0, -0.33))
	# Die beiden Pfeiler neben der Tür haben einen festen Kern (steckt unsichtbar im Pfeilerfuß), damit Wachen und
	# Agenten nicht durch sie hindurchlaufen; er blendet mit dem Bunker aus
	for offset: float in [-2.35, 2.35]:
		var stub := LandmarkKit.solid_box(site.parent, "BarracksButtress", base + Vector3(hx + 0.29, 0.0, offset),
			Vector3(0.56, 1.3, 0.9), site.concrete)
		ctx.interiors.link(core, stub)
	# Schießscharten (leuchten grün) zwischen den Pfeilern
	for offset: float in [-3.62, 3.62]:
		site.b_dark.box(Vector3(hx + 0.04, 3.3, offset), Vector3(0.1, 0.62, 1.7))
		site.b_glow.box(Vector3(hx + 0.08, 3.3, offset), Vector3(0.1, 0.3, 1.3))
	for offset: float in [-3.275, 3.275]:
		site.b_dark.box(Vector3(offset, 3.3, hx + 0.04), Vector3(2.0, 0.62, 0.1))
		site.b_glow.box(Vector3(offset, 3.3, hx + 0.08), Vector3(1.6, 0.3, 0.1))
	# Türportal: kräftiger Leuchtrahmen (der Rahmen aus dem Baukasten ist nur 14 cm breit und zerfällt im Pixelraster).
	# Kein Vordach – aus 50° Kameraneigung würde es die Tür verdecken.
	for side: float in [-1.0, 1.0]:
		site.b_glow.box(Vector3(hx + 0.13, 1.5, side * 1.42), Vector3(0.14, 3.0, 0.34))
		site.b_dark.box(Vector3(hx + 0.1, 1.63, side * 1.76), Vector3(0.2, 3.26, 0.3))
	site.b_glow.box(Vector3(hx + 0.13, 3.12, 0.0), Vector3(0.14, 0.34, 3.18))
	site.b_dark.box(Vector3(hx + 0.1, 3.5, 0.0), Vector3(0.2, 0.4, 3.82))
	# Schriftzug über der Krempe, mittig über der Tür (zur Kamera gedreht, überdeckt dort nichts)
	LandmarkKit.neon_text(core, "COMMAND", MILITIA, _b(Vector3(hx + 0.6, 6.45, 0.0)), 0.017, 64)

	# Emblem der Miliz an der Südwand: zweifarbig facettierter Stern
	for facets in 2:
		var emblem := Shape.new()
		emblem.star(Vector3.ZERO, 1.5, 0.62, 0.22, 5, Basis.IDENTITY, facets)
		LandmarkKit.deco(core, emblem.commit(), site.star_light if facets == 0 else site.star_dark, _b(Vector3(0.0, 2.55, hx + 0.03)), false)

	# Zinnen auf der Dachkrempe an den beiden Hofseiten
	for i in 7:
		var along_edge := -5.0 + float(i) * (10.0 / 6.0)
		site.b_dark.box(Vector3(hx + 0.02, top + 0.52, along_edge), Vector3(0.45, 0.45, 0.85))
		site.b_dark.box(Vector3(along_edge, top + 0.52, hx + 0.02), Vector3(0.85, 0.45, 0.45))

	# Abgeschrägter Aufbau in zwei Stufen, nach hinten versetzt (vorn bleibt eine Terrasse); jede Stufe endet in
	# einem dunklen Sims mit Lichtlinie
	var roof_y := top + 0.3
	var tier_half := 4.75
	for _step in 2:
		var tier_top := tier_half - 0.5
		site.b_concrete.frustum(Vector3(-0.5, roof_y, -0.5), Vector2(tier_half, tier_half), Vector2(tier_top, tier_top), 1.05)
		roof_y += 1.05
		var rim := tier_top * 2.0 + 0.3
		site.b_dark.box(Vector3(-0.5, roof_y + 0.1, -0.5), Vector3(rim, 0.2, rim))
		# Lichtlinie so kräftig wie die Mauerleisten (ragt 20 cm vor: von oben sichtbar), Oberkante unter dem Sims
		site.b_glow.box(Vector3(-0.5, roof_y + 0.09, -0.5), Vector3(rim + 0.4, 0.14, rim + 0.4))
		roof_y += 0.2
		tier_half = tier_top - 0.4

	# Beobachtungskuppel (achteckig) vorn auf dem Aufbau
	var cupola := Vector3(1.1, roof_y, 1.1)
	site.b_concrete.prism(cupola, 1.5, 1.35, 1.3, 8, Basis.IDENTITY, PI / 8.0)
	site.b_glow.prism(cupola + Vector3(0.0, 0.62, 0.0), 1.5, 1.46, 0.32, 8, Basis.IDENTITY, PI / 8.0)
	site.b_dark.prism(cupola + Vector3(0.0, 1.3, 0.0), 1.75, 1.55, 0.28, 8, Basis.IDENTITY, PI / 8.0)

	# Kommandoturm hinten in der Ecke: verjüngter Schaft, Kanzel mit Fensterband, oben der Holo-Projektor
	var tower := Vector3(-2.8, roof_y, -2.8)
	var shaft := 4.0
	site.b_concrete.frustum(tower, Vector2(1.15, 1.15), Vector2(0.8, 0.8), shaft)
	var cabin := tower + Vector3(0.0, shaft, 0.0)
	site.b_dark.frustum(cabin + Vector3(0.0, -0.6, 0.0), Vector2(0.8, 0.8), Vector2(1.45, 1.45), 0.6)
	site.b_dark.box(cabin + Vector3(0.0, 0.15, 0.0), Vector3(2.9, 0.3, 2.9))
	site.b_olive.box(cabin + Vector3(0.0, 1.05, 0.0), Vector3(2.4, 1.5, 2.4))
	site.b_glow.box(cabin + Vector3(0.0, 1.2, 0.0), Vector3(2.46, 0.45, 2.46))
	site.b_dark.box(cabin + Vector3(0.0, 1.92, 0.0), Vector3(2.9, 0.25, 2.9))
	site.b_dark.prism(cabin + Vector3(0.0, 2.05, 0.0), 0.95, 0.6, 0.4, 8, Basis.IDENTITY, PI / 8.0)
	site.b_glow.prism(cabin + Vector3(0.0, 2.45, 0.0), 0.52, 0.52, 0.06, 8, Basis.IDENTITY, PI / 8.0)
	var emitter_y := cabin.y + 2.5
	_build_holo_star(site, core, Vector3(tower.x, emitter_y, tower.z))

	# Licht vor der Südwand (Emblem, Panzer) und über der Terrasse (hebt Schrägen, Kuppel und Turmschaft aus dem Dunkel)
	LandmarkKit.omni(core, Color(0.7, 1.0, 0.6), 1.8, 9.0, _b(Vector3(0.0, 3.8, hx + 2.6)))
	LandmarkKit.omni(core, Color(0.7, 1.0, 0.6), 2.2, 11.0, _b(Vector3(3.6, roof_y + 1.2, 3.6)))

	# Antennenmast (links im Bild) mit Querträgern und rotem Blinklicht
	var mast := Vector3(-2.7, roof_y, 1.9)
	var mast_height := 8.5
	LandmarkKit.deco(core, MeshFactory.cylinder(0.09, mast_height), site.steel, _b(mast + Vector3(0.0, mast_height / 2.0, 0.0)))
	var across := Basis(Vector3.UP, PI / 4.0)  # quer zur Blickrichtung der Kamera
	site.b_dark.prism(mast, 0.35, 0.2, 0.5, 6)
	site.b_dark.box(mast + Vector3(0.0, 5.2, 0.0), Vector3(1.8, 0.09, 0.09), across)
	site.b_dark.box(mast + Vector3(0.0, 6.6, 0.0), Vector3(1.2, 0.09, 0.09), across)
	site.b_dark.box(mast + Vector3(0.0, 7.7, 0.0), Vector3(0.7, 0.09, 0.09), across)
	var tip_pos := _b(mast + Vector3(0.0, mast_height + 0.15, 0.0))
	var tip := LandmarkKit.deco(core, MeshFactory.sphere(0.2, 0.4), _emissive(Color(1.0, 0.15, 0.1), 6.0), tip_pos, false)
	var tip_light := LandmarkKit.omni(core, Color(1.0, 0.2, 0.1), 2.0, 7.0, tip_pos)
	ctx.lights.add_blink(tip, tip_light, 0.0)

	# Die Radarschüssel ist das echte Radar der Zentrale geworden (hq_radar.gd, RADAR_AT): faction_squads baut es zur
	# Laufzeit an derselben Stelle – hackbar auf dem Dach, nur mit Sprengstoff zu zerstören.
	return core


## Holo-Projektor auf dem Kommandoturm: Lichtkegel, darüber zwei gekreuzte Sterne (von jeder Seite als Stern
## zu erkennen) und ein gegenläufiger Ring.
static func _build_holo_star(site: Site, core: StaticBody3D, emitter: Vector3) -> void:
	var mats: MaterialLibrary = site.ctx.materials
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.3
	cone.top_radius = 2.3
	cone.height = STAR_HEIGHT - 2.0 - emitter.y
	cone.radial_segments = 24
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	LandmarkKit.deco(core, cone, mats.hologram(MILITIA, 0.45, 0.0, 0.0, 0.0), _b(Vector3(emitter.x, emitter.y + cone.height / 2.0, emitter.z)), false)

	var star_shape := Shape.new()
	star_shape.star(Vector3.ZERO, 2.2, 0.92, 0.6, 5)
	var star_mesh := star_shape.commit()
	var star_material: ShaderMaterial = mats.hologram(MILITIA, 3.2, 0.5, 0.0, 0.0)
	var star_pos := _b(Vector3(emitter.x, STAR_HEIGHT, emitter.z))
	for turn: float in [0.0, PI / 2.0]:
		var star := LandmarkKit.deco(core, star_mesh, star_material, star_pos, false)
		star.rotation.y = turn
	var ring := TorusMesh.new()
	ring.inner_radius = 2.62
	ring.outer_radius = 2.85
	ring.rings = 32
	ring.ring_segments = 8
	LandmarkKit.deco(core, ring, mats.hologram(MILITIA, 2.0, -0.35, PI / 2.0, 3.0), star_pos, false)
	LandmarkKit.omni(core, MILITIA, 3.0, 14.0, _b(Vector3(emitter.x + 1.5, emitter.y + 1.5, emitter.z + 1.5)))


# ==============================================================================
#  MAUER, TORE, TÜRME
# ==============================================================================

static func _build_walls(site: Site) -> void:
	var w := site.wall_line
	var edge := site.half - 0.2           # Außenkante der durchlaufenden Mauern in x-Richtung
	var inner := w - WALL_THICKNESS / 2.0  # Innenseite der Mauer
	var gate_east := site.core_center
	var gate_south := site.gate_south_x
	# Nord- und Westmauer schließen an den Bunker an (seine Rückseiten bilden dort die Grundstücksgrenze)
	_wall_run(site, Vector3(site.core_face, 0.0, -w), Vector3(edge, 0.0, -w), Vector3.BACK)
	_wall_run(site, Vector3(-w, 0.0, site.core_face), Vector3(-w, 0.0, inner), Vector3.RIGHT)
	# Südmauer (+Z) mit Tor
	_wall_run(site, Vector3(-edge, 0.0, w), Vector3(gate_south - GATE_SOUTH_WIDTH / 2.0 - 1.0, 0.0, w), Vector3.BACK)
	_wall_run(site, Vector3(gate_south + GATE_SOUTH_WIDTH / 2.0 + 1.0, 0.0, w), Vector3(edge, 0.0, w), Vector3.BACK)
	# Ostmauer (+X) mit Tor
	_wall_run(site, Vector3(w, 0.0, -inner), Vector3(w, 0.0, gate_east - GATE_EAST_WIDTH / 2.0 - 1.0), Vector3.RIGHT)
	_wall_run(site, Vector3(w, 0.0, gate_east + GATE_EAST_WIDTH / 2.0 + 1.0), Vector3(w, 0.0, inner), Vector3.RIGHT)


## Ein gerades Mauerstück zwischen zwei Punkten der Mittellinie (lokal). face = Seite, die zur Kamera zeigt
## (RIGHT für Mauern entlang z, BACK für Mauern entlang x) – dort sitzen die Pfeiler.
static func _wall_run(site: Site, from: Vector3, to: Vector3, face: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.3:
		return
	var mid := (from + to) / 2.0
	LandmarkKit.solid_box(site.parent, "BarracksWall", site.center + mid, MeshFactory.wall_box(length, WALL_HEIGHT, WALL_THICKNESS, face), site.concrete_wall)
	# dunkler Sockel, auskragende Mauerkrone, grüne Lichtleiste
	site.s_dark.box(mid + Vector3(0.0, 0.3, 0.0), MeshFactory.wall_box(length, 0.6, WALL_THICKNESS + 0.12, face))
	site.s_dark.box(mid + Vector3(0.0, WALL_HEIGHT + 0.11, 0.0), MeshFactory.wall_box(length, 0.22, WALL_THICKNESS + 0.3, face))
	site.s_glow.box(mid + Vector3(0.0, WALL_HEIGHT + 0.29, 0.0), MeshFactory.wall_box(length - 0.1, 0.14, 0.26, face))
	if length < 2.5:
		return
	var count := maxi(1, roundi(length / 3.2))
	for i in count:
		var at := from.lerp(to, (float(i) + 0.5) / float(count)) + face * (WALL_THICKNESS / 2.0 + 0.1)
		site.s_dark.box(at + Vector3(0.0, WALL_HEIGHT / 2.0, 0.0), MeshFactory.wall_box(0.7, WALL_HEIGHT, 0.2, face))


## Tor: zwei massive Pfeiler mit Warnstreifen, Sturz mit Warnband und Lichtleiste, Schild, Warnbalken am Boden,
## hochgeklappte Schranke. gate = Tormitte auf der Mauer-Mittellinie (lokal), boom_side = Seite des Schrankenpfostens.
static func _build_gate(site: Site, buildings, normal: Vector3, gate: Vector3, opening: float, text: String, boom_side: float) -> void:
	var tangent := normal.cross(Vector3.UP)
	for side: float in [-1.0, 1.0]:
		var foot := gate + tangent * side * (opening / 2.0 + 0.5)
		LandmarkKit.solid_box(site.parent, "BarracksGatePylon", site.center + foot, Vector3(1.0, 4.0, 1.0), site.concrete_wall)
		site.s_hazard.box(foot + Vector3(0.0, 0.95, 0.0), Vector3(1.08, 1.1, 1.08))
		site.s_dark.frustum(foot + Vector3(0.0, 4.7, 0.0), Vector2(0.5, 0.5), Vector2(0.28, 0.28), 0.4)
		site.s_glow.box(foot + Vector3(0.0, 5.27, 0.0), Vector3(0.34, 0.34, 0.34))
	# Sturz über der Durchfahrt (nur Zierde: darunter bleibt alles begehbar)
	site.s_dark.box(gate + Vector3(0.0, 4.35, 0.0), MeshFactory.wall_box(opening + 2.0, 0.7, 1.1, normal))
	site.s_hazard.box(gate + Vector3(0.0, 4.2, 0.0), MeshFactory.wall_box(opening, 0.32, 1.16, normal))
	site.s_glow.box(gate + Vector3(0.0, 4.6, 0.0), MeshFactory.wall_box(opening + 2.0, 0.1, 1.16, normal))
	site.s_hazard.box(gate + Vector3(0.0, 0.015, 0.0), MeshFactory.wall_box(opening, 0.03, 1.0, normal))
	# Schild auf dem Sturz
	site.s_olive.box(gate + Vector3(0.0, 5.25, 0.0), MeshFactory.wall_box(3.7, 1.0, 0.25, normal))
	site.s_glow.box(gate + Vector3(0.0, 5.25, 0.0), MeshFactory.wall_box(3.86, 1.16, 0.12, normal))
	var label: Label3D = buildings.ads.neon_label(text, 64, minf(0.012, 3.3 / (float(text.length()) * 0.6 * 64.0)), 8, MILITIA)
	label.position = site.center + gate + Vector3(0.0, 5.25, 0.0) + normal * 0.14
	label.rotation.y = atan2(normal.x, normal.z)
	site.parent.add_child(label)
	# Schranke: Pfosten neben einem Pfeiler, Balken steil hochgeklappt
	var post := gate + tangent * boom_side * (opening / 2.0 - 0.25)
	site.s_olive.box(post + Vector3(0.0, 0.6, 0.0), Vector3(0.34, 1.2, 0.34))
	var dir := (-tangent * boom_side * cos(deg_to_rad(74.0)) + Vector3.UP * sin(deg_to_rad(74.0))).normalized()
	var arm_rot := Basis(dir, normal.cross(dir), normal)
	site.s_hazard.box(post + Vector3(0.0, 1.1, 0.0) + dir * 1.7, Vector3(4.4, 0.18, 0.18), arm_rot)
	LandmarkKit.omni(site.parent, MILITIA, 2.5, 9.0, site.center + gate + Vector3(0.0, 3.6, 0.0) - normal * 0.8)


static func _build_towers(site: Site) -> void:
	var at := site.wall_line - WALL_THICKNESS / 2.0 - 0.6
	# vorn (zur Kamera): Turm mit grüner Lampe; links und rechts: Türme mit Suchscheinwerfer in den Hof
	_tower(site, Vector3(at, 0.0, at), true)
	_tower(site, Vector3(at, 0.0, -at), false)
	_tower(site, Vector3(-at, 0.0, at), false)
	LandmarkKit.omni(site.parent, MILITIA, 2.5, 9.0, site.center + Vector3(at - 0.8, TOWER_HEIGHT + 3.2, at - 0.8))
	_searchlight(site, Vector3(at, TOWER_HEIGHT + 2.95, -at), Vector3(site.core_face + 2.2, 0.0, site.core_center + 1.6))
	_searchlight(site, Vector3(-at, TOWER_HEIGHT + 2.95, at), Vector3(-2.6, 0.0, site.core_face + 3.6))


## Eck-Wachturm: massiver Schaft mit schräg auslaufendem Fuß, auskragende Kanzel mit Fensterband, Zeltdach.
static func _tower(site: Site, foot: Vector3, with_lamp: bool) -> void:
	LandmarkKit.solid_box(site.parent, "BarracksWatchTower", site.center + foot, Vector3(1.2, TOWER_HEIGHT, 1.2), site.concrete)
	site.s_dark.frustum(foot, Vector2(0.95, 0.95), Vector2(0.62, 0.62), 2.2)
	var y := TOWER_HEIGHT
	site.s_dark.frustum(foot + Vector3(0.0, y - 0.5, 0.0), Vector2(0.62, 0.62), Vector2(1.25, 1.25), 0.5)
	site.s_dark.box(foot + Vector3(0.0, y + 0.1, 0.0), Vector3(2.5, 0.2, 2.5))
	site.s_olive.box(foot + Vector3(0.0, y + 0.85, 0.0), Vector3(2.1, 1.3, 2.1))
	site.s_glow.box(foot + Vector3(0.0, y + 1.0, 0.0), Vector3(2.16, 0.4, 2.16))
	site.s_olive.frustum(foot + Vector3(0.0, y + 1.5, 0.0), Vector2(1.4, 1.4), Vector2(0.22, 0.22), 0.95)
	if with_lamp:
		site.s_steel.box(foot + Vector3(0.0, y + 2.6, 0.0), Vector3(0.12, 0.4, 0.12))
		site.s_glow.box(foot + Vector3(0.0, y + 2.95, 0.0), Vector3(0.36, 0.36, 0.36))
	else:
		site.s_steel.box(foot + Vector3(0.0, y + 2.6, 0.0), Vector3(0.16, 0.5, 0.16))


## Suchscheinwerfer: Gehäuse + Linse, sichtbarer Lichtkegel (light_beam-Shader) und ein SpotLight mit Nebelkegel.
static func _searchlight(site: Site, origin: Vector3, target: Vector3) -> void:
	var dir := (target - origin).normalized()
	var length := origin.distance_to(target)
	var color := Color(0.8, 1.0, 0.75)
	var head := LandmarkKit.group(site.parent, "BarracksSearchlight", site.center + origin)
	head.basis = Basis.looking_at(dir, Vector3.UP)  # lokales -Z zeigt zum Ziel
	var housing := LandmarkKit.deco(head, MeshFactory.cylinder(0.38, 0.7), site.steel, Vector3.ZERO)
	housing.rotation.x = PI / 2.0
	var lens := LandmarkKit.deco(head, MeshFactory.cylinder(0.32, 0.06), site.white, Vector3(0.0, 0.0, -0.36), false)
	lens.rotation.x = PI / 2.0
	# sky_beam läuft entlang +Y seines Elternknotens -> Knoten, dessen +Y zum Ziel zeigt
	var beam_x := Vector3.UP.cross(dir).normalized()
	var beam_node := LandmarkKit.group(site.parent, "BarracksSearchBeam", site.center + origin + dir * 0.4)
	beam_node.basis = Basis(beam_x, dir, beam_x.cross(dir))
	LandmarkKit.sky_beam(beam_node, color, Vector3.ZERO, length - 0.6, 0.28, 2.3, 0.4)
	LandmarkKit.spot(site.parent, color, 7.0, length + 5.0, 24.0, site.center + origin + dir * 0.5, dir, 2.0)


# ==============================================================================
#  HOF
# ==============================================================================

static func _build_yard(site: Site) -> void:
	var inner := site.wall_line - WALL_THICKNESS / 2.0
	var face := site.core_face
	var lane_z := site.core_center
	var lane_x := site.gate_south_x
	var m := site.s_marking
	# Fahrspur Ost-West (Tor +X -> Bunkertür) und Nord-Süd (Tor +Z -> Türvorplatz): Randlinien + gestrichelte Mitte
	_line(m, Vector3(face + 0.15, 0.0, lane_z - LANE_HALF), Vector3(inner - 0.2, 0.0, lane_z - LANE_HALF))
	_line(m, Vector3(lane_x + LANE_HALF, 0.0, lane_z + LANE_HALF), Vector3(inner - 0.2, 0.0, lane_z + LANE_HALF))
	_line(m, Vector3(face + 0.15, 0.0, lane_z + LANE_HALF), Vector3(lane_x - LANE_HALF, 0.0, lane_z + LANE_HALF))
	_line(m, Vector3(lane_x - LANE_HALF, 0.0, lane_z + LANE_HALF), Vector3(lane_x - LANE_HALF, 0.0, inner - 0.2))
	_line(m, Vector3(lane_x + LANE_HALF, 0.0, lane_z + LANE_HALF), Vector3(lane_x + LANE_HALF, 0.0, inner - 0.2))
	var x := lane_x + LANE_HALF + 0.4
	while x < inner - 1.4:
		_line(m, Vector3(x, 0.0, lane_z), Vector3(x + 1.0, 0.0, lane_z))
		x += 2.0
	var z := lane_z + LANE_HALF + 0.6
	while z < inner - 1.4:
		_line(m, Vector3(lane_x, 0.0, z), Vector3(lane_x, 0.0, z + 1.0))
		z += 2.0
	# Exerzierplatz südlich des Bunkers: Rahmen + Antrete-Linien
	var px0 := -inner + 0.5
	var px1 := face - 0.7
	var pz0 := face + 0.9
	var pz1 := inner - 0.5
	_line(m, Vector3(px0, 0.0, pz0), Vector3(px1, 0.0, pz0))
	_line(m, Vector3(px0, 0.0, pz1), Vector3(px1, 0.0, pz1))
	_line(m, Vector3(px0, 0.0, pz0), Vector3(px0, 0.0, pz1))
	_line(m, Vector3(px1, 0.0, pz0), Vector3(px1, 0.0, pz1))
	for rank in 3:
		var rz := pz1 - 0.9 - float(rank) * 0.9
		_line(m, Vector3(px1 - 3.4, 0.0, rz), Vector3(px1 - 0.5, 0.0, rz))

	_build_apc(site, Vector3(-4.6, 0.0, face + 3.9))

	# Kisten: Stapel in der Nische zwischen Bunker und Westmauer (zwischen den Strebepfeilern), zwei an der Ostmauer
	var crate := Vector3(1.3, 1.3, 1.3)
	var spots: Array[Vector3] = [Vector3(-7.4, 0.0, face + 0.75), Vector3(-inner + 0.75, 0.0, face + 2.1),
		Vector3(inner - 0.85, 0.0, 2.6), Vector3(inner - 0.9, 0.0, 4.1)]
	# Die Kisten sind beschießbare Objekte (Sorte "crate_big" – NICHT "crate", das ist die reine MultiMesh-Sorte
	# des Straßen-Clutters). Damit beim Zerstören nichts stehenbleibt, hängen Deckelblech und Bandage nicht mehr
	# im Hof-Batch, sondern als Kinder am Kistenkörper: das kostet zwei Meshes je Kiste (acht im ganzen Hof) und
	# ist der einzige Weg, der nicht zwei schwebende Platten hinterlässt. Körpermitte liegt auf 0,65 m, darum
	# 0,95 -> 0,30 und 1,30 -> 0,65 als lokale Höhe. Material und Schattenwurf wie im Batch (_commit).
	var bodies: Array[StaticBody3D] = []
	for spot: Vector3 in spots:
		var body := LandmarkKit.solid_box(site.parent, "BarracksCrate", site.center + spot, crate, site.olive)
		LandmarkKit.tag_prop_centered(body, "crate_big", crate.y)
		LandmarkKit.deco(body, MeshFactory.box(Vector3(1.34, 0.1, 1.34)), site.marking, Vector3(0.0, 0.3, 0.0), false)
		LandmarkKit.deco(body, MeshFactory.box(Vector3(1.38, 0.1, 1.38)), site.dark, Vector3(0.0, 0.65, 0.0))
		bodies.append(body)
	# Die zwei Aufsatzkisten hängen ebenfalls am Körper darunter statt im Batch, sonst schweben sie nach dem
	# Treffer in 1,35 m Höhe. Die erste sitzt genau auf Kiste 0, die zweite überbrückt Kiste 2 und 3 – sie geht
	# an Kiste 3 (gleiche X-Achse, 0,7 m Versatz gegen 0,8 m zur anderen), auf der sie zum größeren Teil aufliegt.
	var stacked := Basis(Vector3.UP, 0.35)
	for pair: Array in [[bodies[0], Vector3(0.0, 1.35, 0.0)], [bodies[3], Vector3(0.0, 1.35, -0.7)]]:
		var carrier: StaticBody3D = pair[0]
		var local: Vector3 = pair[1] - Vector3(0.0, crate.y / 2.0, 0.0)
		var top := LandmarkKit.deco(carrier, MeshFactory.box(Vector3(1.05, 1.0, 1.05)), site.olive,
			local + Vector3(0.0, 0.5, 0.0))
		top.basis = stacked
		var band := LandmarkKit.deco(carrier, MeshFactory.box(Vector3(1.12, 0.08, 1.12)), site.dark,
			local + Vector3(0.0, 1.02, 0.0))
		band.basis = stacked

	# Treibstofftanks an der Nordmauer (seitlich neben dem freien Türvorplatz), mit Kuppeldeckel, Warnband, Lichtring
	var tank_z := -inner + 0.15 + 0.85
	for tank_x: float in [face + 1.9, face + 3.95]:
		var tank := LandmarkKit.solid_cylinder(site.parent, "BarracksFuelTank", site.center + Vector3(tank_x, 0.0, tank_z), 0.85, 2.3, site.olive)
		# Brennbares Objekt: Kuppeldeckel war schon ein Kind, Warnband und Lichtring kommen aus dem Hof-Batch dazu –
		# sonst blieben nach dem Treffer zwei Ringe in Knie- und Brusthöhe in der Luft stehen. Statt der 16-eckigen
		# Batch-Prismen zwei Zylinder aus dem Mesh-Cache (32 Segmente bei r 0,88): auf 0,03 m Überstand nicht zu sehen.
		# Körpermitte liegt auf 1,15 m, darum Band 0,575 -> -0,575 und Ring 1,55 -> 0,40 als lokale Höhe.
		LandmarkKit.tag_prop_centered(tank, "fuel_tank", 2.3)
		LandmarkKit.deco(tank, MeshFactory.sphere(0.85, 0.9), site.olive, Vector3(0.0, 1.15, 0.0))
		LandmarkKit.deco(tank, MeshFactory.cylinder(0.88, 0.45), site.hazard, Vector3(0.0, -0.575, 0.0))
		LandmarkKit.deco(tank, MeshFactory.cylinder(0.88, 0.1), site.glow, Vector3(0.0, 0.4, 0.0), false)
	site.s_steel.box(Vector3(face + 2.925, 1.7, tank_z), Vector3(0.5, 0.16, 0.16))
	site.s_steel.box(Vector3(face + 5.0, 1.2, tank_z), Vector3(0.5, 0.16, 0.16))
	site.s_steel.box(Vector3(face + 5.25, 0.6, tank_z), Vector3(0.16, 1.2, 0.16))

	# Panzersperren (Tschechenigel) neben den Fahrspuren
	_hedgehog(site, Vector3(inner - 1.1, 0.0, 0.7), 0.3)
	_hedgehog(site, Vector3(lane_x - LANE_HALF - 2.4, 0.0, inner - 1.2), 1.1)
	_hedgehog(site, Vector3(lane_x + LANE_HALF + 1.0, 0.0, 6.6), 2.0)


## Bodenmarkierung: flacher Leuchtstreifen zwischen zwei Punkten (achsparallel).
static func _line(shape: Shape, from: Vector3, to: Vector3) -> void:
	var mid := (from + to) / 2.0 + Vector3(0.0, 0.015, 0.0)
	var span := (to - from).abs()
	shape.box(mid, Vector3(maxf(span.x, 0.14), 0.03, maxf(span.z, 0.14)))


## Tschechenigel: drei rechtwinklig gekreuzte Stahlträger auf einem kleinen Betonfuß (der Fuß ist der feste Körper:
## Fußgänger laufen herum, Schüsse gehen darüber hinweg).
static func _hedgehog(site: Site, foot: Vector3, yaw: float) -> void:
	var base := LandmarkKit.solid_box(site.parent, "BarracksTankTrap", site.center + foot, Vector3(1.0, 0.2, 1.0), site.dark)
	# NICHT in die Geometrie des NavMesh-Backens (Nutzer 2026-10-08: „Wegfindung bei den Militärgelände geht nicht“): Der Fuß ist
	# nur 0,2 m hoch – unter agent_max_climb (0,25) –, seine Oberseite zählte darum als begehbar und zog die Eckhöhen der Polygone
	# rundherum hoch. Gemessen: Das Netz lag im Hof auf einem 20 x 25 m großen Band bis 0,3 m höher als sonst (bis 0,75 m über dem
	# Boden), die Wegpunkte dort lagen senkrecht 0,65 m über den Füßen (path_desired_distance 0,6 im Raum) – Agenten standen mitten
	# im Hof still, mit gültigem Pfad. Ausgeschlossen bleibt nur die Geometrie; das Stanz-Hindernis (carve) hält die Stelle frei.
	base.add_to_group(CityNavigation.NAV_EXCLUDE_GROUP)
	# Raumdiagonale nach oben drehen -> alle drei Träger stehen gleich schräg
	var rot := Basis(Vector3.UP, yaw) * Basis(Quaternion(Vector3(1.0, 1.0, 1.0).normalized(), Vector3.UP))
	var center := foot + Vector3(0.0, 0.78, 0.0)
	site.s_steel.box(center, Vector3(2.0, 0.17, 0.17), rot)
	site.s_steel.box(center, Vector3(0.17, 2.0, 0.17), rot)
	site.s_steel.box(center, Vector3(0.17, 0.17, 2.0), rot)


## Geparkter Radpanzer (Bug nach +X): fester Rumpf, schräger Aufbau, Turm mit Kanone, Räder, Scheinwerfer.
static func _build_apc(site: Site, foot: Vector3) -> void:
	# Rumpf steht als fester Körper auf dem Boden (Seitenschürzen bis unten) -> stanzt sauber das NavMesh
	var hull := Vector3(5.4, 1.45, 2.4)
	LandmarkKit.solid_box(site.parent, "BarracksAPC", site.center + foot, hull, site.olive)
	var deck := foot + Vector3(0.0, hull.y, 0.0)
	site.s_olive.frustum(deck, Vector2(2.7, 1.2), Vector2(1.75, 0.85), 0.7, Vector2(-0.4, 0.0))
	# dunkle Unterkante (Fahrwerk im Schatten)
	site.s_dark.box(foot + Vector3(0.0, 0.2, 0.0), Vector3(5.46, 0.4, 2.46))
	var turret := deck + Vector3(0.1, 0.7, 0.0)
	site.s_olive.prism(turret, 0.8, 0.6, 0.5, 8, Basis.IDENTITY, PI / 8.0)
	site.s_steel.box(turret + Vector3(1.45, 0.28, 0.0), Vector3(2.0, 0.13, 0.13), Basis(Vector3.BACK, deg_to_rad(6.0)))
	site.s_glow.box(turret + Vector3(-0.2, 0.55, 0.0), Vector3(0.5, 0.1, 0.5))
	var sideways := Basis(Vector3.RIGHT, PI / 2.0)  # Achse der Räder entlang z
	for wheel_x: float in [-1.95, -0.65, 0.65, 1.95]:
		for side: float in [-1.0, 1.0]:
			site.s_steel.prism(foot + Vector3(wheel_x, 0.55, side * 0.98), 0.55, 0.55, 0.36, 10, sideways if side > 0.0 else sideways.inverse())
	for side: float in [-1.0, 1.0]:
		site.s_white.box(foot + Vector3(hull.x / 2.0 + 0.02, 1.1, side * 0.8), Vector3(0.08, 0.2, 0.34))
	# grüner Kennstreifen an der sichtbaren Flanke
	site.s_glow.box(foot + Vector3(-0.6, 1.2, hull.z / 2.0 + 0.02), Vector3(2.2, 0.1, 0.06))


# ==============================================================================
#  HELFER
# ==============================================================================

## Eigenes Leuchtmaterial (einmal je Farbe angelegt und für alle Teile dieser Farbe wiederverwendet). Bewusst nicht
## materials.emissive(): Das liefert für jede Farbe dasselbe zwischengespeicherte schwarze Grundmaterial zurück, die
## zuletzt angefragte Farbe würde also alle Leuchtteile der Kaserne umfärben.
static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


## Schalungsbeton (shaders/landmark_fortress_panels.gdshader): 2,4 x 0,6 m Schalungsbänder in Weltprojektion, Plattenton
## ±15 %, 15-cm-Fugen 40 % dunkler mit weicher Fase, dunkle Feuchtzungen unter den Bandkanten, nasser Sockel und
## helle Abplatzer (spall). bands = zwei Höhenbänder relativ zum Gehweg (ground_y), in denen der grüne Schein der
## Lichtleiste liegt (-100 = aus); spill_tint 0: der Schein bleibt reine Emission, so passt er zur Mauerleiste. Eigenes
## ShaderMaterial, kein make()-Cache. mats bleibt absichtlich untypisiert: register_weather() gibt es erst, wenn
## material_library.gd die Wetter-Registry bekommt – bis dahin bleibt die Nässe beim festen Shader-Wert 0.6.
static func _panel_material(mats, bands: Vector4, spill_strength: float, ground_y: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PANEL_SHADER
	mat.set_shader_parameter("base_color", Color(0.47, 0.51, 0.42))
	mat.set_shader_parameter("metallic", 0.0)
	mat.set_shader_parameter("base_roughness", 0.92)
	mat.set_shader_parameter("wet_roughness", 0.7)
	mat.set_shader_parameter("wetness", 0.6)
	mat.set_shader_parameter("joint_x", 2.4)
	mat.set_shader_parameter("joint_y", 0.6)
	mat.set_shader_parameter("joint_width", 0.15)   # ~2 px bei 50 m in der halben Auflösung
	mat.set_shader_parameter("joint_bevel", 0.10)
	mat.set_shader_parameter("joint_tilt", 0.45)
	mat.set_shader_parameter("joint_dark", 0.4)
	mat.set_shader_parameter("tone_spread", 0.15)
	mat.set_shader_parameter("streak_strength", 0.28)
	mat.set_shader_parameter("spill_color", MILITIA)
	mat.set_shader_parameter("spill_bands", bands)
	mat.set_shader_parameter("spill_strength", spill_strength)
	mat.set_shader_parameter("spill_edge", 0.25)
	mat.set_shader_parameter("spill_tint", 0.0)
	mat.set_shader_parameter("ground_y", ground_y)
	mat.set_shader_parameter("spall", true)
	mat.set_shader_parameter("radial", 0)
	if mats.has_method("register_weather"):
		mats.register_weather(mat)
	return mat


## Warnstreifen gelb/schwarz als kleine Textur, in Weltkoordinaten aufgelegt (kein UV nötig, gleichmäßig auf allen Teilen).
static func _hazard_material() -> StandardMaterial3D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for py in 32:
		for px in 32:
			image.set_pixel(px, py, Color(1.0, 0.74, 0.05) if (px + py) % 16 < 8 else Color(0.03, 0.03, 0.04))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.roughness = 0.7
	mat.emission_enabled = true
	mat.emission = Color.BLACK
	mat.emission_texture = texture
	mat.emission_energy_multiplier = 0.55
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.55
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


## Sammel-Meshes in die Szene hängen: Hof-Teile unter einen Knoten in der Platzmitte, Bunker-Teile unter den Kern
## (dann werden sie mit ausgeblendet, wenn ein Agent den Bunker betritt).
static func _commit(site: Site, core: StaticBody3D) -> void:
	var yard := LandmarkKit.group(site.parent, "BarracksYard", site.center)
	var yard_parts: Array = [[site.s_dark, site.dark, true], [site.s_olive, site.olive, true], [site.s_steel, site.steel, true],
		[site.s_hazard, site.hazard, true], [site.s_glow, site.glow, false], [site.s_marking, site.marking, false],
		[site.s_white, site.white, false]]
	for part: Array in yard_parts:
		var shape: Shape = part[0]
		if not shape.is_empty():
			LandmarkKit.deco(yard, shape.commit(), part[1], Vector3.ZERO, part[2])
	var bunker_parts: Array = [[site.b_concrete, site.concrete, true], [site.b_dark, site.dark, true],
		[site.b_olive, site.olive, true], [site.b_glow, site.glow, false]]
	for part: Array in bunker_parts:
		var shape: Shape = part[0]
		if not shape.is_empty():
			LandmarkKit.deco(core, shape.commit(), part[1], _b(Vector3.ZERO), part[2])
