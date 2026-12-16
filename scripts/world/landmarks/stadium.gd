extends RefCounted
## stadium.gd – Wahrzeichen KAMPFARENA (2x2-Superblock): ovale Todeskampf-Arena, die man aus der Ferne an drei Dingen
## erkennt – dem HELLEN, warmen Kampfboden im rot leuchtenden Sechseck-Käfig (das Wahrzeichen ist die FLÄCHE, nicht
## die Kante: Kampffeld hell, Gefahrenring mittelhell und kühl, Ränge dunkel – drei gestaffelte Flächen), dem
## Sechseck-Zeichen auf der Vorderfront, das dieselbe Form nach außen trägt, und den vier Flutlichtmasten, deren
## Kegel sich auf dem Boden überlappen. Der Rand der leeren Schüssel steigt nach hinten (-X/-Z) von 7,5 m auf 13 m.
##   Schüssel     – EIN um die Ellipse gezogenes Profil (eigene ArrayMeshes, je Material eines): senkrechter Sockelring
##                  mit Leuchtkante in Hazard-Amber, darüber ein Sims und die nach INNEN geneigte Oberwand (so sieht die
##                  hohe Kamera die Fassade) mit Neonband und leuchtenden Strebefinnen, kaltweiße Randkrone, Ober- und
##                  Unterrang (Sitzreihen-Shader: leere Schalen, Treppengänge, Notlicht – es sitzt niemand mehr da),
##                  dazwischen und an der Bande LED-Laufschrift. Kollision: Kranz aus gedrehten Quadern; der ganze
##                  Grundriss wird aus dem NavMesh gestanzt (die Arena ist massiv, man läuft außen herum).
##   Dach         – zwei weiße Kragdach-Flügel über der hohen Gegenseite, dazwischen die Anzeigetafel (Holo-Emblem,
##                  Kampfstand, Schriftzug) auf Pylonen, genau der Kamera zugewandt, darüber zwei Himmelsstrahler.
##   Flutlicht    – vier Masten (20–24 m, der höchste hinten) in den Platzecken: Lampenkopf aus drei Leuchtbalken, ein
##                  kaltweißer Strahler mit Nebelkegel auf den Kampfboden, dazu ein additiver Lichtkegel.
##   Eingänge     – Torbauten nach +X und +Z (Kameraseiten) mit erleuchteter Halle, Leuchtrahmen, Schild auf dem Dach
##                  und zwei Pylonen; Bäume in den Platzecken.
##   Innenraum    – Kampfboden-Shader (Beton und Sand, Spuren des letzten Kampfes), darauf der rot leuchtende
##                  Sechseck-Käfig mit hochgezogenem Tor zur Kamera, Deckungsklötze, Gerät auf dem Gefahrenring und
##                  zwei Kämpfer-Schleusen. Es steht niemand in der Arena: zwischen zwei Kämpfen, Flutlicht an.
## Der Platz rund um die Schüssel bleibt frei begehbar: Der äußere 4-m-Ring des Grundstücks ist unbebaut.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const SEATS_SHADER := preload("res://shaders/landmark_arena_seats.gdshader")
const FLOOR_SHADER := preload("res://shaders/landmark_arena_floor.gdshader")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const SHELL_SHADER := preload("res://shaders/landmark_arena_shell.gdshader")

const RADIUS_X := 22.0            # Halbachsen des Sockelrings (Außenkante am Boden)
const RADIUS_Z := 18.0
const COLUMNS := 96               # Unterteilung rund um die Ellipse
const RIM_NEAR := 7.5             # Randhöhe vorn (zur Kamera) ...
const RIM_FAR := 13.0             # ... und hinten
const DRUM_HEIGHT := 3.4          # senkrechter Sockelring
const WALL_INSET := 0.9           # Fuß der Oberwand (dazwischen ein Sims)
const RIM_INSET := 2.3            # die Oberwand neigt sich nach innen -> von der hohen Kamera aus gut zu sehen
const WALK_INSET := 3.7           # Oberkante des Oberrangs (hinter Randkrone und Umgang)
const TIER_INSET := 6.6           # Brüstung zwischen Ober- und Unterrang
const FLOOR_INSET := 9.4          # Bande / Rand des Innenraums
const FLOOR_Y := 0.3
const FLOOR_SINK := FLOOR_Y - 0.05  # Standfläche aller Aufbauten: 5 cm unter der Bodenplatte (nichts wird koplanar)
const CAGE_RADIUS := 7.8          # Eckradius des Sechseck-Käfigs; Ecken nach +-X, Flanken nach +-Z (Apothem 6,75 m)
## Größer als geplant: der helle Kampfboden im Käfig IST die Fernkennung des Wahrzeichens (vorher war die
## Signalfläche siebenmal kleiner als der alte Rasen), und die Aufbauten haben dadurch mehr Abstand zur Wand.
const CAGE_HEIGHT := 3.2          # Pfostenhöhe über dem Kampfboden -> Leuchtband der Oberkante bei y = 3,5
const ARC_INSET := 6.5            # auf diesem Einzug wird die Bogenlänge für die UVs gemessen (Mitte der Ränge)
const HAZARD_COLOR := Color(1.0, 0.3, 0.04)  # Hazard-Amber: Warnfarbe der Arena (Fassade, Sockelkante, Fahnen)
const CAGE_COLOR := Color(1.0, 0.12, 0.16)   # Blutrot: nur Käfig und Schleusen – als Flächenfarbe gehört Rot der Arena
const LIGHT_COLOR := Color(0.3, 0.85, 1.0)
const FLOOD_COLOR := Color(0.62, 0.88, 1.0)  # etwas kälter: so hat die 40-Farben-Palette Nachbarn zum Mischen
const SIGN_RADIUS := 3.8          # Sechseck-Zeichen auf der Vorderfront: halbe Breite ...
const SIGN_HEIGHT := 2.8          # ... halbe Höhe (die Kamera staucht Senkrechtes, darum flacher als breit) ...
const SIGN_WIDTH := 0.85          # ... und Breite der Umrissleiste (unter ~0,8 m frisst der Umriss-Pass sie auf)

const UV_STAND := 0               # UV = (Bogenlänge, Höhe) in Metern, UV2.x = Anteil entlang der Profilstrecke
const UV_RIBBON := 1              # UV für die Laufschrift aus holo_content (eine Zeichenzeile)
const UV_FLOOR := 2               # UV = lokale (x, z)-Position in Metern


## Sammelt Dreiecke für ein ArrayMesh. Der Umlaufsinn wird je Viereck so gewählt, dass die Vorderseite (Godot: im
## Uhrzeigersinn) zur gewünschten Normalen zeigt – so kann kein Teil versehentlich "innen nach außen" geraten.
class Geo:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()

	func vertex(pos: Vector3, normal: Vector3, uv := Vector2.ZERO, uv2 := Vector2.ZERO) -> int:
		vertices.append(pos)
		normals.append(normal)
		uvs.append(uv)
		uv2s.append(uv2)
		return vertices.size() - 1

	## Viereck a-b-c-d (umlaufend) aus vorhandenen Eckpunkten; facing = Richtung, in die die Vorderseite zeigen soll.
	func quad_indices(a: int, b: int, c: int, d: int, facing: Vector3) -> void:
		var geometric := (vertices[c] - vertices[a]).cross(vertices[d] - vertices[b])
		if geometric.dot(facing) < 0.0:
			indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
		else:
			indices.append_array(PackedInt32Array([a, c, b, a, d, c]))

	## Ebenes Viereck mit eigener Normalen (harte Kanten).
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
		var first := vertex(a, normal)
		vertex(b, normal)
		vertex(c, normal)
		vertex(d, normal)
		quad_indices(first, first + 1, first + 2, first + 3, normal)

	## Platte: ebenes Viereck corners (umlaufend), um +-half_thickness zu einem Körper ausgezogen.
	func plate(corners: Array[Vector3], half_thickness: Vector3) -> void:
		var middle := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
		var side := half_thickness.normalized()
		quad(corners[0] + half_thickness, corners[1] + half_thickness, corners[2] + half_thickness, corners[3] + half_thickness, side)
		quad(corners[0] - half_thickness, corners[1] - half_thickness, corners[2] - half_thickness, corners[3] - half_thickness, -side)
		for i in 4:
			var a := corners[i]
			var b := corners[(i + 1) % 4]
			var normal := (b - a).cross(half_thickness).normalized()
			if normal.dot((a + b) * 0.5 - middle) < 0.0:
				normal = -normal
			quad(a + half_thickness, b + half_thickness, b - half_thickness, a - half_thickness, normal)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Geometrie der Schüssel, nach Material getrennt: aus jedem Teil wird genau ein ArrayMesh (ein Draw Call).
class Parts:
	var shell := Geo.new()      # Beton: Sockelring, Sims, Oberwand, Umgang, Dachrippen, Fahnenmasten
								# (Fertigteil-Shader landmark_arena_shell.gdshader, Modus 1: Fugen, Sektorfelder,
								# Amber-Spill, Regenschlieren – Innenraumteile im selben Mesh bleiben glatt)
	var roof := Geo.new()       # Kragdach (helles Blaugrau) und Deckel der Aufbauten im Innenraum
	var stands := Geo.new()     # Ränge (Sitzreihen-Shader, leer)
	var pit := Geo.new()        # Kampfboden (Shader)
	var ribbon := Geo.new()     # LED-Laufschrift: Brüstung und Bande
	var lights := Geo.new()     # Cyan leuchtend: Randkrone, Finnen, Dachkante, Pflasterlichter, Kameralinsen
	var neon := Geo.new()       # Hazard-Amber leuchtend: Neonband, Sockelkante, Fahnen, Kennstreifen im Innenraum
	var warm := Geo.new()       # warm leuchtend: Arkadenfenster des Umgangs
	var rig := Geo.new()        # dunkles Anthrazit: Deckungsklötze und Container im Innenraum (lösen sich vom Boden)
	var rail := Geo.new()       # helle Hazard-Leisten: Bandenkante des Innenraums, Sechseck-Zeichen der Vorderfront
	var cage := Geo.new()       # blutrot leuchtend: Ober- und Bodenkante des Käfigs, Pfostenkappen, Torblattrahmen


## Eigene Leuchtmaterialien der Arena: je Farbe EIN Objekt, das sich alle gleichfarbigen Teile teilen.
## Eigene Leuchtmaterialien der Arena: je Farbe EIN Objekt, das sich alle gleichfarbigen Teile teilen.
## (Früher war das nötig, weil materials.emissive() ein gemeinsames Material aus dem make()-Cache veränderte;
## der Fehler ist behoben, die eigene Klasse bleibt, weil sie die Energien der Arena an einem Ort bündelt.)
class Glow:
	var hazard := _make(HAZARD_COLOR, 1.8)              # Warnfarbe: Neonband, Sockelkante, Käfig-Bodenlinie.
														# Gemessen bei 2.6: der Fassadenring AUSSEN war mit Luma 206
														# das hellste Ding im Bild und zog den Blick vom Käfig weg.
	var cage := _make(CAGE_COLOR, 1.8)                  # Blutrot: Ober- und Bodenkante des Käfigs, Torblatt, Schleusen.
														# Gemessen: ab 2.4 entsättigt AgX das Rot zu Orange (G/R 0.49
														# statt 0.12). Die Fernkennung kommt daher aus der BREITE der
														# Leisten, nicht aus der Energie – 1.8 blüht noch (Schwelle 1.6).
	var rail := _make(Color(1.0, 0.5, 0.06), 1.9)       # dünne Leisten: Bandenkante des Innenraums und das
														# Sechseck-Zeichen. Gelber als HAZARD_COLOR, weil ein 4-px-Strich
														# in Hazard-Amber nach Umriss-Pass und 40-Farben-Dither als
														# dunkles Rot (110,26,42) landet – er verschwindet dann.
	var light := _make(LIGHT_COLOR, 1.05)                # kaltes Cyan: Randkrone, Finnen, Dachkante, Kameralinsen.
														# Bei 2.2 clippte die vordere Randkrone zu (176,251,255) – der
														# helle Rand oben zog das Auge aus der Schüssel heraus.
	var flood := _make(FLOOD_COLOR, 1.25)                # Leuchtbalken der Flutlichter (je Kopf 3 Balken = große Fläche)
	var beacon := _make(Color(1.0, 0.1, 0.1), 8.0)      # rote Blinklichter
	var hall := _make(Color(1.0, 0.8, 0.55), 1.5)       # warm erleuchtete Eingangshallen, Arkadenfenster: 40 Fenster
														# von 3,2 x 1,75 m sind eine große Fläche, bei 1.8 lagen sie
														# mit Luma 206 über dem Kampfboden
	var planter := _make(HAZARD_COLOR, 1.3)             # Leuchtkante der Pflanzkübel (gedämpft, sie stehen mitten im Laufweg)

	static func _make(color: Color, energy: float) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.BLACK
		mat.roughness = 0.5
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
		return mat


static func build(ctx, buildings, parent: Node3D, center: Vector3, _lot: float) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var glow := Glow.new()
	var bowl := _build_bowl(ctx, mats, glow, parent, center)
	_build_scoreboard(ctx, mats, glow, buildings, bowl)

	# Flutlichtmasten in den vier Platzecken; der vordere ist der niedrigste, damit er den Kampfboden nicht verdeckt
	var cone := CylinderMesh.new()
	cone.top_radius = 1.0
	cone.bottom_radius = 0.06
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var cone_material := ShaderMaterial.new()
	cone_material.shader = BEAM_SHADER
	cone_material.set_shader_parameter("beam_color", FLOOD_COLOR)
	cone_material.set_shader_parameter("intensity", 0.22)
	var masts := [[Vector2(1.0, 1.0), 20.0], [Vector2(1.0, -1.0), 22.0], [Vector2(-1.0, 1.0), 22.0], [Vector2(-1.0, -1.0), 24.0]]
	for i in masts.size():
		var corner: Vector2 = masts[i][0]
		var height: float = masts[i][1]
		_build_mast(ctx, mats, glow, parent, bowl, center, corner, height, cone, cone_material, i * 0.5)

	# Torbauten und Pylonen teilen sich EIN Hüllen-Material im planaren Modus: Höhe über dem Platz = Welt-y minus
	# center.y, der Amber-Schein kommt vom Leuchtrahmen des Tores (Oberkante bottom + 4.0 = 4 m über dem Boden).
	var gate_shell := _shell_material(mats, Color(0.12, 0.13, 0.18), 0, 0.6, 0.4, 4.0, center.y)
	_build_gate(mats, glow, buildings, parent, center, Vector3.RIGHT, RADIUS_X, 0.5, "GATE A", gate_shell)
	_build_gate(mats, glow, buildings, parent, center, Vector3.BACK, RADIUS_Z, 1.4, "GATE B", gate_shell)

	# Kämpfer-Schleusen im Bandenring der Gegenseite: ihre Öffnung zeigt nach innen, der Kubus muss also VOM
	# Betrachter weg stehen – nur dann schaut die Kamera (aus +X/+Z) in das Mundloch und nicht auf eine schwarze
	# Rückwand. Beide sitzen daher rund um _far_angle(), symmetrisch links und rechts der Anzeigetafel.
	_build_sluice(ctx, mats, glow, buildings, bowl, 195.0, "TUNNEL A", true, 0.0)
	_build_sluice(ctx, mats, glow, buildings, bowl, 255.0, "TUNNEL B", false, 0.6)

	# Bäume in den Platzecken, wo das Oval zurückweicht (zerstörbar wie die Pflanzkübel der Stadt). Der äußere
	# 4-m-Ring des Grundstücks bleibt frei, zwischen Kübeln und Schüssel bleiben gut 4 m.
	for spot: Vector2 in [Vector2(10.8, 20.6), Vector2(15.8, 20.6), Vector2(-10.8, 20.6), Vector2(-15.8, 20.6),
			Vector2(20.6, 14.2), Vector2(20.6, -14.2), Vector2(-14.2, -20.6), Vector2(-20.6, -14.2)]:
		_build_planter(mats, glow, parent, center + Vector3(spot.x, 0.0, spot.y))

	return {"hq_body": null, "label_height": 27.5}


# ==============================================================================
#  FORM DER SCHÜSSEL
# ==============================================================================

## Punkt auf der Schüssel: Winkel t um die Ellipse, inset = Abstand nach innen von der Außenkante des Sockelrings
## (negativ = davor auf dem Platz), y = Höhe. Lokal zur Platzmitte.
static func _point(t: float, inset: float, y: float) -> Vector3:
	return Vector3((RADIUS_X - inset) * cos(t), y, (RADIUS_Z - inset) * sin(t))


## Winkel des Punktes, der von der Kamera aus ganz hinten liegt (Rand-Normale zeigt nach -X/-Z).
static func _far_angle() -> float:
	return PI + atan2(RADIUS_Z, RADIUS_X)


## 0 = vorn (niedriger Rand, freie Sicht auf den Kampfboden), 1 = hinten (hoher Rand mit Dach und Anzeigetafel).
static func _rise(t: float) -> float:
	return smoothstep(0.1, 0.9, 0.5 + 0.5 * cos(t - _far_angle()))


static func _rim_height(t: float) -> float:
	return lerpf(RIM_NEAR, RIM_FAR, _rise(t))


## Profil der Schüssel beim Winkel t als (Einzug, Höhe): außen unten beginnend über den Rand bis zur Bande.
static func _bowl_profile(t: float) -> PackedVector2Array:
	var k := _rise(t)
	var rim := lerpf(RIM_NEAR, RIM_FAR, k)
	return PackedVector2Array([
		Vector2(0.0, 0.0),                            # 0 Sockelring
		Vector2(0.0, DRUM_HEIGHT),                    # 1 Sims
		Vector2(WALL_INSET, DRUM_HEIGHT),             # 2 nach innen geneigte Oberwand
		Vector2(RIM_INSET, rim),                      # 3 Randkrone außen
		Vector2(RIM_INSET, rim + 0.6),                # 4 Randkrone oben
		Vector2(RIM_INSET + 0.5, rim + 0.6),          # 5 Randkrone innen
		Vector2(RIM_INSET + 0.5, rim),                # 6 Umgang
		Vector2(WALK_INSET, rim),                     # 7 Oberrang
		Vector2(TIER_INSET, lerpf(5.0, 7.0, k)),      # 8 Brüstung (LED-Band)
		Vector2(TIER_INSET, lerpf(3.5, 4.4, k)),      # 9 Unterrang
		Vector2(FLOOR_INSET, 1.1),                    # 10 Bande
		Vector2(FLOOR_INSET, FLOOR_Y),                # 11 Innenraum
		Vector2(RADIUS_Z, FLOOR_Y),                   # 12 (Mitte: die Ellipse fällt zu einer Strecke zusammen)
	])


## Punkt auf der geneigten Oberwand (s = 0 Wandfuß auf dem Sims, 1 = Rand) als (Einzug, Höhe).
static func _wall(t: float, s: float) -> Vector2:
	return Vector2(WALL_INSET, DRUM_HEIGHT).lerp(Vector2(RIM_INSET, _rim_height(t)), s)


## Ecke i (0..5) des Sechseck-Käfigs in lokalen Metern. Die Ecken liegen nach +-X, die Flanken nach +-Z – genau so
## faltet der Kampfboden-Shader sein Sechseck (hex_field), sonst stünden zwei versetzte Umrisse im Bild.
static func _cage_corner(i: int) -> Vector2:
	var a := TAU * float(i) / 6.0
	return Vector2(CAGE_RADIUS * cos(a), CAGE_RADIUS * sin(a))


## Punkt auf dem Gefahrenring um den Käfig: Azimut in Grad, f = Anteil des Innenraum-Radius (1.0 = Bande).
static func _apron(degrees: float, f: float) -> Vector2:
	var a := deg_to_rad(degrees)
	return Vector2((RADIUS_X - FLOOR_INSET) * f * cos(a), (RADIUS_Z - FLOOR_INSET) * f * sin(a))


## Stehender Klotz über at: Grundfläche size (size.x entlang yaw, size.y quer dazu), von from_y bis to_y.
static func _slab(geo: Geo, at: Vector2, size: Vector2, from_y: float, to_y: float, yaw: float) -> void:
	var dir := Vector3(cos(yaw), 0.0, sin(yaw)) * (size.x / 2.0)
	var side := Vector3(-sin(yaw), 0.0, cos(yaw)) * (size.y / 2.0)
	var mid := Vector3(at.x, (from_y + to_y) / 2.0, at.y)
	geo.plate([mid - dir - side, mid + dir - side, mid + dir + side, mid - dir + side] as Array[Vector3],
		Vector3.UP * (to_y - from_y) / 2.0)


## Deckungsklotz im Innenraum: dunkler Körper (parts.rig) mit heller Betonkante obenauf – nur so löst er sich vom
## Kampfboden. Die Kante ist bewusst nur ein 16-cm-Rahmen: eine VOLLE helle Deckfläche lag gemessen mit Luma 120 auf
## demselben Wert wie das Kampffeld (124) und verschmolz wieder damit. hazard = drei Warnsparren (40-cm-Teilung) auf
## der Flanke, die zur Kamera zeigt.
static func _cover(parts: Parts, at: Vector2, size: Vector2, height: float, yaw: float, hazard: bool) -> void:
	_slab(parts.rig, at, size, FLOOR_SINK, FLOOR_Y + height, yaw)
	var dir := Vector2(cos(yaw), sin(yaw))
	var side := Vector2(-dir.y, dir.x)
	var top := FLOOR_Y + height
	for s: float in [-1.0, 1.0]:
		var long_a := at + dir * (size.x / 2.0) + side * s * (size.y / 2.0)
		var long_b := at - dir * (size.x / 2.0) + side * s * (size.y / 2.0)
		_bar(parts.shell, long_a, long_b, top, 0.16, 0.07)
		var end_a := at + dir * s * (size.x / 2.0) + side * (size.y / 2.0)
		var end_b := at + dir * s * (size.x / 2.0) - side * (size.y / 2.0)
		_bar(parts.shell, end_a, end_b, top, 0.16, 0.07)
	if not hazard:
		return
	if side.dot(Vector2(0.7071, 0.7071)) < 0.0:   # die Kamera schaut aus +x/+z – Sparren müssen zu ihr zeigen
		side = -side
	for i in 3:
		_slab(parts.neon, at + side * (size.y / 2.0 + 0.05) + dir * (float(i) - 1.0) * 0.40,
			Vector2(0.16, 0.08), FLOOR_Y + height * 0.28, FLOOR_Y + height * 0.94, yaw)


## Liegender Balken von a nach b auf der Höhe y: width quer, thick hoch (Riegel, Leuchtleisten).
static func _bar(geo: Geo, a: Vector2, b: Vector2, y: float, width: float, thick: float) -> void:
	var side := Vector3(-(b.y - a.y), 0.0, b.x - a.x).normalized() * (width / 2.0)
	var from := Vector3(a.x, y, a.y)
	var to := Vector3(b.x, y, b.y)
	geo.plate([from - side, to - side, to + side, from + side] as Array[Vector3], Vector3.UP * (thick / 2.0))


## Senkrechte Scheibe über der Strecke a -> b, von from_y bis to_y, nach beiden Seiten half_thickness dick.
static func _panel(geo: Geo, a: Vector2, b: Vector2, from_y: float, to_y: float, half_thickness: float) -> void:
	var side := Vector3(-(b.y - a.y), 0.0, b.x - a.x).normalized() * half_thickness
	geo.plate([Vector3(a.x, from_y, a.y), Vector3(b.x, from_y, b.y), Vector3(b.x, to_y, b.y),
		Vector3(a.x, to_y, a.y)] as Array[Vector3], side)


## Sechskant-Fass: billiger als ein Zylinder und landet im selben ArrayMesh (kostet keinen Knoten).
static func _drum(geo: Geo, at: Vector2, radius: float, from_y: float, to_y: float) -> void:
	var rim: Array[Vector3] = []
	for i in 6:
		var a := TAU * float(i) / 6.0
		rim.append(Vector3(at.x + cos(a) * radius, to_y, at.y + sin(a) * radius))
	for i in 6:
		var p: Vector3 = rim[i]
		var q: Vector3 = rim[(i + 1) % 6]
		var outward := (p + q) * 0.5 - Vector3(at.x, to_y, at.y)
		geo.quad(Vector3(p.x, from_y, p.z), Vector3(q.x, from_y, q.z), q, p, outward.normalized())
	geo.quad(rim[0], rim[1], rim[2], rim[3], Vector3.UP)
	geo.quad(rim[3], rim[4], rim[5], rim[0], Vector3.UP)


## Liegt der Winkel t im Bereich eines der beiden Torbauten (+X und +Z)? half_width = halbe Breite in Metern.
static func _at_gate(t: float, half_width: float) -> bool:
	return (cos(t) > 0.0 and absf(sin(t)) * RADIUS_Z < half_width) or (sin(t) > 0.0 and absf(cos(t)) * RADIUS_X < half_width)


## Kragdach: 0 = keins, 1 = volle Tiefe. Zwei Flügel links und rechts der Anzeigetafel, zu den Enden hin auslaufend.
static func _roof_weight(t: float) -> float:
	var away := absf(angle_difference(t, _far_angle()))
	return smoothstep(0.5, 0.85, _rise(t)) * smoothstep(deg_to_rad(17.0), deg_to_rad(30.0), away)


## Profil des Kragdachs: sitzt auf Stützen über der Randkrone und steigt zum Innenraum hin an.
static func _roof_profile(t: float) -> PackedVector2Array:
	var weight := _roof_weight(t)
	var full := smoothstep(0.0, 0.35, weight)
	var y := _rim_height(t) + 0.6 + 1.0 * full
	var outer := RIM_INSET - 0.7 * full
	var inner := RIM_INSET + 5.2 * weight
	var lift := 0.36 * 5.2 * weight
	return PackedVector2Array([
		Vector2(outer, y),                                # 0 Außenkante
		Vector2(outer, y + 0.55 * full),                  # 1 Dachfläche
		Vector2(inner, y + 0.55 * full + lift),           # 2 Innenkante (Lichtband)
		Vector2(inner, y + 0.1 * full + lift),            # 3 Untersicht
		Vector2(outer, y),
	])


## Zieht die Profilstrecke segment -> segment + 1 über alle Spalten (columns[c] = Profil beim Winkel angles[c]).
## Rund um die Ellipse weich schattiert, zwischen den Profilstrecken harte Kanten. Das Profil läuft außen unten los,
## über den Rand und innen wieder hinunter – daraus ergibt sich, wohin die Außenseite zeigt.
static func _sweep(geo: Geo, angles: PackedFloat32Array, columns: Array[PackedVector2Array], segment: int, uv_mode := UV_STAND) -> void:
	var count := angles.size()
	var closed := is_equal_approx(angles[count - 1] - angles[0], TAU)
	var first := geo.vertices.size()
	var arc := 0.0
	for c in count:
		var t := angles[c]
		var p: Vector2 = columns[c][segment]
		var q: Vector2 = columns[c][segment + 1]
		var lower := _point(t, p.x, p.y)
		var upper := _point(t, q.x, q.y)
		var before := c - 1
		var after := c + 1
		if before < 0:
			before = count - 2 if closed else 0
		if after >= count:
			after = 1 if closed else count - 1
		var along := _mid(angles, columns, after, segment) - _mid(angles, columns, before, segment)
		var outward := Vector3(cos(t), 0.0, sin(t)) * (q.y - p.y) + Vector3.UP * (q.x - p.x)
		var normal := (upper - lower).cross(along)
		if normal.length_squared() < 0.000001:
			normal = outward
		normal = normal.normalized()
		if normal.dot(outward) < 0.0:
			normal = -normal
		if c > 0:
			arc += _point(t, ARC_INSET, 0.0).distance_to(_point(angles[c - 1], ARC_INSET, 0.0))
		match uv_mode:
			UV_RIBBON:
				# holo_content, Inhalt 3: 7 Zeilen je UV-Höhe, 16 Zeichen je UV-Breite -> genau eine Zeile, Zeichen 1,3 m breit
				geo.vertex(lower, normal, Vector2(arc / 20.8, 1.0 / 7.0 + 0.004))
				geo.vertex(upper, normal, Vector2(arc / 20.8, 2.0 / 7.0 - 0.004))
			UV_FLOOR:
				geo.vertex(lower, normal, Vector2(lower.x, lower.z))
				geo.vertex(upper, normal, Vector2(upper.x, upper.z))
			_:
				geo.vertex(lower, normal, Vector2(arc, lower.y), Vector2(0.0, 0.0))
				geo.vertex(upper, normal, Vector2(arc, upper.y), Vector2(1.0, 0.0))
	for c in count - 1:
		var a := first + c * 2
		geo.quad_indices(a, a + 2, a + 3, a + 1, geo.normals[a] + geo.normals[a + 2])


static func _mid(angles: PackedFloat32Array, columns: Array[PackedVector2Array], c: int, segment: int) -> Vector3:
	var p: Vector2 = columns[c][segment]
	var q: Vector2 = columns[c][segment + 1]
	return (_point(angles[c], p.x, p.y) + _point(angles[c], q.x, q.y)) * 0.5


## Umfang der Schüssel in denselben Metern wie UV.x der Ränge (der Sitzreihen-Shader legt daraus den gesperrten,
## ausgebauten Abschnitt und den Abstand der Treppengänge fest).
static func _lap_length(angles: PackedFloat32Array) -> float:
	var arc := 0.0
	for c in range(1, angles.size()):
		arc += _point(angles[c], ARC_INSET, 0.0).distance_to(_point(angles[c - 1], ARC_INSET, 0.0))
	return arc


## Fertigteil-Hülle (shaders/landmark_arena_shell.gdshader) als eigenes ShaderMaterial – nie ein Cache-Material.
##   mode 1: Schüssel in lokalen Koordinaten (parts.shell, Ursprung Platzmitte); Bandhöhe, Finnen- und Torlage
##           rechnet der Shader aus denselben Konstanten wie _wall()/_at_gate() (Ellipsenparameter, nicht Polarwinkel).
##   mode 0: Torbauten/Pylonen (achsparallele Quader, Weltkoordinaten): band_y_flat = Höhe des Leuchtrahmens über
##           dem Platz, ground_y = Welt-y des Platzes (center.y).
## Nässe: wetness fest 0.6 (nächtlich-regnerisch); gibt es eine Wetter-Registry, wird das Material dort angemeldet.
static func _shell_material(mats: MaterialLibrary, base: Color, mode: int, roughness: float, metallic: float,
		band_y_flat := 0.0, ground_y := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHELL_SHADER
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("spill_color", HAZARD_COLOR)
	mat.set_shader_parameter("ellipse", Vector2(RADIUS_X, RADIUS_Z))
	mat.set_shader_parameter("rim_near", RIM_NEAR)
	mat.set_shader_parameter("rim_far", RIM_FAR)
	mat.set_shader_parameter("far_angle", _far_angle())
	mat.set_shader_parameter("drum_height", DRUM_HEIGHT)
	mat.set_shader_parameter("band_fraction", 0.78)   # Unterkante des Neonbands: _wall(t, 0.78) in _add_facade
	mat.set_shader_parameter("band_y_flat", band_y_flat)
	mat.set_shader_parameter("ground_y", ground_y)
	mat.set_shader_parameter("base_roughness", roughness)
	mat.set_shader_parameter("base_metallic", metallic)
	mat.set_shader_parameter("wetness", 0.6)
	if mats.has_method("register_weather"):
		mats.call("register_weather", mat)   # dynamisch: die Registry ist optional und nicht Teil dieser Klasse
	return mat


# ==============================================================================
#  BAUTEILE
# ==============================================================================

static func _build_bowl(ctx, mats: MaterialLibrary, glow: Glow, parent: Node3D, center: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ArenaBowl"
	body.position = center
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	parent.add_child(body)

	var angles := PackedFloat32Array()
	var columns: Array[PackedVector2Array] = []
	for c in COLUMNS + 1:
		var t := TAU * float(c) / COLUMNS
		angles.append(t)
		columns.append(_bowl_profile(t))

	var parts := Parts.new()
	for segment: int in [0, 1, 2, 6]:
		_sweep(parts.shell, angles, columns, segment)
	for segment: int in [3, 4, 5]:
		_sweep(parts.lights, angles, columns, segment)
	for segment: int in [7, 9]:
		_sweep(parts.stands, angles, columns, segment)
	for segment: int in [8, 10]:
		_sweep(parts.ribbon, angles, columns, segment, UV_RIBBON)
	_sweep(parts.pit, angles, columns, 11, UV_FLOOR)
	_add_facade(parts, angles)
	_add_rails(parts, angles)
	_add_flags(parts)
	_add_arena(glow, body, parts)
	_add_roof(parts)

	# Ränge: gemessen lagen sie bei Luma 26 – die Leere kam aus Dunkelheit statt aus Inhalt ("unfertige Geometrie").
	# Kühles Blaugrau, hellere Stufen und etwas Eigenleuchten machen Sitzreihen und Treppengänge wieder lesbar,
	# bleiben aber deutlich unter dem Kampfboden: der ist das Wahrzeichen.
	var seats := ShaderMaterial.new()
	seats.shader = SEATS_SHADER
	seats.set_shader_parameter("seat_color", Color(0.24, 0.25, 0.31))
	seats.set_shader_parameter("step_color", Color(0.34, 0.345, 0.355))
	seats.set_shader_parameter("self_glow", 0.8)
	seats.set_shader_parameter("lap_length", _lap_length(angles))
	seats.set_shader_parameter("block_length", _lap_length(angles) / 14.0)
	seats.set_shader_parameter("emergency_spacing", 3.4)  # dünn gesäte Notlichter – dichter lesen sie wie Zuschauer
	# Kampfboden: Sechseck und Farbe des Shaders decken sich mit dem gebauten Käfig – sonst liegen zwei Umrisse im Bild
	var arena_floor := ShaderMaterial.new()
	arena_floor.shader = FLOOR_SHADER
	arena_floor.set_shader_parameter("field_radius", Vector2(RADIUS_X - FLOOR_INSET, RADIUS_Z - FLOOR_INSET))
	arena_floor.set_shader_parameter("cage_radius", CAGE_RADIUS)
	arena_floor.set_shader_parameter("cage_width", 0.78)  # breit genug, um die halbe Auflösung bei Zoom 70 zu überleben
	arena_floor.set_shader_parameter("cage_color", CAGE_COLOR)
	# 1.7 trieb das BODEN-Band an Pfosten und Ecken auf 2.07 EMISSION – dort rendert es orange (255,138,61), während
	# die gebaute Käfigkante rot bleibt. 1.40 hält die Spitze bei 1.71, also gleichauf mit glow.cage.
	arena_floor.set_shader_parameter("cage_glow", 1.40)
	# Das Wahrzeichen ist die FLÄCHE, nicht die Kante: warmes Kampffeld (Luma-Ziel 110–130) gegen kühlen Gefahrenring
	# gegen dunkle Ränge (26). Das Grundleuchten hebt das Feld auf etwa 0.55 EMISSION – weit unter der Schwelle 1.6.
	arena_floor.set_shader_parameter("glow", 2.0)
	arena_floor.set_shader_parameter("floor_color", Color(0.620, 0.480, 0.335))  # glutiger Sand, vom Flutlicht gebadet
	arena_floor.set_shader_parameter("apron_color", Color(0.330, 0.320, 0.355))  # kühl gegen das warme Feld
	arena_floor.set_shader_parameter("blood_color", Color(0.260, 0.050, 0.050))  # heller, sonst keine Kante zum Boden
	arena_floor.set_shader_parameter("mark_glow", 0.80)  # gelb-schwarzer Gefahrenring als zweites Fernsignal
	arena_floor.set_shader_parameter("albedo_scale", 1.0)  # gemessen zu dunkel: die vier Flutlichter tragen den Boden nicht
	var ticker: ShaderMaterial = mats.holo(HAZARD_COLOR, CAGE_COLOR, 3, ctx.rng.randf() * 10.0)
	ticker.set_shader_parameter("brightness", 2.6)

	# Hülle: Fertigteil-Shader statt flachem Cache-Beton (Fugen, Sektorfelder, Amber-Spill unter dem Neonband,
	# Regenschlieren, nasser Sockel). Eigenes ShaderMaterial – der make()-Cache bleibt unberührt.
	LandmarkKit.deco(body, parts.shell.commit(), _shell_material(mats, Color(0.34, 0.37, 0.46), 1, 0.75, 0.2), Vector3.ZERO)
	# Kragdach um 40 % abgedunkelt: als weiße Fläche war es der hellste Teil der oberen Silhouette und zog den Blick
	# nach oben aus der Schüssel heraus – jetzt fällt das Auge ins Becken.
	LandmarkKit.deco(body, parts.roof.commit(), mats.make(Color(0.47, 0.5, 0.56), 0.45, 0.3), Vector3.ZERO)
	LandmarkKit.deco(body, parts.stands.commit(), seats, Vector3.ZERO)
	LandmarkKit.deco(body, parts.pit.commit(), arena_floor, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.ribbon.commit(), ticker, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.lights.commit(), glow.light, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.neon.commit(), glow.hazard, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.warm.commit(), glow.hall, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.rig.commit(), mats.make(Color(0.105, 0.10, 0.115), 0.85, 0.1), Vector3.ZERO)
	LandmarkKit.deco(body, parts.rail.commit(), glow.rail, Vector3.ZERO, false)
	LandmarkKit.deco(body, parts.cage.commit(), glow.cage, Vector3.ZERO, false)

	_add_bowl_collision(body)

	# Warme Glut über dem Kampfboden: sie trägt Kampffeld, Gefahrenring und die Aufbauten darin (die vier kalten
	# Flutlichter allein ließen den Innenraum auf Luma 32 absinken) und hebt die unteren Reihen leicht an.
	LandmarkKit.omni(body, Color(1.0, 0.72, 0.60), 4.2, 28.0, Vector3(0.0, 4.5, 0.0))
	return body


## Fassade: Neonband oben an der Oberwand, Leuchtkante auf dem Sockelring, Strebefinnen, Arkadenfenster, Lichtbänder
## im Pflaster.
static func _add_facade(parts: Parts, angles: PackedFloat32Array) -> void:
	var band: Array[PackedVector2Array] = []
	var kerb: Array[PackedVector2Array] = []
	for t: float in angles:
		var low := _wall(t, 0.78)
		var high := _wall(t, 0.93)
		band.append(PackedVector2Array([low, low - Vector2(0.22, 0.0), high - Vector2(0.22, 0.0), high]))
		kerb.append(PackedVector2Array([Vector2(-0.06, DRUM_HEIGHT - 0.45), Vector2(-0.06, DRUM_HEIGHT + 0.3),
			Vector2(0.22, DRUM_HEIGHT + 0.3), Vector2(0.22, DRUM_HEIGHT)]))
	for segment in 3:
		_sweep(parts.neon, angles, band, segment)
		_sweep(parts.neon, angles, kerb, segment)

	const FINS := 40
	for i in FINS:
		# Leuchtende Strebefinnen: stehen auf dem Sims und lehnen an der Oberwand (über den Toren ausgespart)
		var t := TAU * (float(i) + 0.5) / FINS
		if not _at_gate(t, 4.4):
			var low := _wall(t, 0.0)
			var high := _wall(t, 0.72)
			var corners: Array[Vector3] = [_point(t, low.x, low.y), _point(t, high.x, high.y),
				_point(t, high.x - 0.35, high.y), _point(t, 0.26, low.y)]
			parts.lights.plate(corners, Vector3(-sin(t), 0.0, cos(t)) * 0.15)
		# Arkaden im Sockelring, zwischen den Finnen: warm erleuchtete Fenster des Umgangs
		t = TAU * float(i) / FINS
		if _at_gate(t, 5.3):
			continue
		var half := deg_to_rad(2.9)
		parts.warm.quad(_point(t - half, -0.07, 0.7), _point(t + half, -0.07, 0.7), _point(t + half, -0.07, 2.45),
			_point(t - half, -0.07, 2.45), Vector3(cos(t), 0.0, sin(t)))
		# Lichtband im Pflaster vor jedem zweiten Fenster
		if i % 2 == 0:
			parts.lights.quad(_point(t - 0.004, -1.0, 0.03), _point(t + 0.004, -1.0, 0.03), _point(t + 0.004, -3.4, 0.03),
				_point(t - 0.004, -3.4, 0.03), Vector3.UP)


## Punkt auf der Vorderfront (dem Betrachter zugewandter Scheitel der Ellipse): s = Meter quer zur Front (tangential,
## + = nach links), y = Höhe, out = Abstand VOR der Sockelfläche. Über s/span folgt jedes Bauteil der Krümmung der
## Schüssel, statt sie an den Enden zu durchstoßen.
static func _front(s: float, y: float, out: float) -> Vector3:
	var t := _far_angle() - PI
	var span := sqrt(pow(RADIUS_X * sin(t), 2.0) + pow(RADIUS_Z * cos(t), 2.0))   # Bogenlänge je Radiant
	return _point(t + s / span, -out, y)


## Zwei Leuchtleisten, die den Innenraum lesbar machen:
##   Bandenkante – eine durchgehende 12-cm-Leiste auf der Oberkante der Bande. Gemessen lagen Gefahrenring (14–25)
##                 und Ränge (26) auf derselben Stufe und verschmolzen zu einer dunklen Masse; die Leiste gibt dem
##                 Innenraum die Kante, die aus der Ferne die zweite Form bildet (Ellipse außen, Sechseck innen).
##   Sechseck    – dasselbe Zeichen wie der Käfig, als reiner Umriss auf der Vorderfront des Sockelrings: innen und
##                 außen steht damit dasselbe Wahrzeichen, und die vorher pechschwarze Front bekommt einen Inhalt.
##                 Flache Seiten oben und unten, Ecken links und rechts – genau so liegt der Käfig im Bild. Das
##                 Zeichen ist bewusst gestaucht (SIGN_HEIGHT < SIGN_RADIUS) und sitzt tief: die Kamera drückt
##                 senkrechte Flächen auf 42 % zusammen, und darüber steht der Lampenkopf des vorderen Mastes
##                 (gemessen Bildbereich x 510–645, y 485–535) – dort wäre die obere Hälfte verdeckt.
static func _add_rails(parts: Parts, angles: PackedFloat32Array) -> void:
	var lip: Array[PackedVector2Array] = []
	for _t: float in angles:
		lip.append(PackedVector2Array([Vector2(FLOOR_INSET - 0.10, 1.10), Vector2(FLOOR_INSET - 0.10, 1.22),
			Vector2(FLOOR_INSET + 0.02, 1.22), Vector2(FLOOR_INSET + 0.02, 1.10)]))
	for segment in 3:
		_sweep(parts.rail, angles, lip, segment)

	const SIGN_Y := 3.0          # Mitte des Zeichens über dem Pflaster
	const STANDOFF := 0.80       # so weit steht es vor dem Sockelring (wie ein auf Konsolen montiertes Schild)
	var shrink := 1.0 - SIGN_WIDTH / (0.8660254 * SIGN_RADIUS)   # inneres Sechseck -> Leiste ringsum etwa gleich breit
	var t_front := _far_angle() - PI
	var out := Vector3(cos(t_front), 0.0, sin(t_front)) * 0.11
	for i in 6:
		var a := TAU * float(i) / 6.0
		var b := TAU * float(i + 1) / 6.0
		parts.rail.plate([_sign_point(a, SIGN_Y, 1.0, STANDOFF), _sign_point(b, SIGN_Y, 1.0, STANDOFF),
			_sign_point(b, SIGN_Y, shrink, STANDOFF), _sign_point(a, SIGN_Y, shrink, STANDOFF)] as Array[Vector3], out)


## Ecke des Sechseck-Zeichens: Winkel a (0 = rechte Ecke), Mitte auf der Höhe y, scale = Ring (1.0 außen).
static func _sign_point(a: float, y: float, scale: float, standoff: float) -> Vector3:
	return _front(SIGN_RADIUS * scale * cos(a), y + SIGN_HEIGHT * scale * sin(a) / 0.8660254, standoff)


## Fahnen auf der Randkrone (abwechselnd Hazard-Amber und Cyan) – nur wo weder Dach noch Anzeigetafel sitzen.
static func _add_flags(parts: Parts) -> void:
	for i in 32:
		var t := TAU * (float(i) + 0.25) / 32.0
		if _roof_weight(t) > 0.0 or absf(angle_difference(t, _far_angle())) < deg_to_rad(32.0):
			continue
		var along := Vector3(-sin(t), 0.0, cos(t))
		var outward := Vector3(cos(t), 0.0, sin(t))
		var foot := _point(t, RIM_INSET + 0.25, _rim_height(t) + 0.6)
		var pole: Array[Vector3] = [foot - along * 0.05, foot + along * 0.05, foot + along * 0.05 + Vector3.UP * 2.6,
			foot - along * 0.05 + Vector3.UP * 2.6]
		parts.shell.plate(pole, outward * 0.05)
		var flag: Array[Vector3] = [foot + Vector3.UP * 1.5, foot + along * 1.35 + Vector3.UP * 1.6,
			foot + along * 1.35 + Vector3.UP * 2.45, foot + Vector3.UP * 2.55]
		var cloth: Geo = parts.neon if i % 2 == 0 else parts.lights
		cloth.plate(flag, outward * 0.04)


## Innenraum der Kampfarena: der Sechseck-Käfig mit hochgezogenem Tor zur Kamera, Deckung auf der Kampffläche und
## abgestelltes Gerät auf dem Gefahrenring. KEINE Figuren – die Arena ist leer, es ist die Pause zwischen zwei Kämpfen.
## Alles steckt in den vorhandenen ArrayMeshes; nur die zwei Fassdeckel sind eigene Knoten. Über der Kampffläche steht
## bewusst nichts: bei 50° Kameraneigung verdeckt jedes Bauteil der Höhe h einen Streifen von 0,84 * h Boden dahinter,
## eine Brücke oder Ringschiene würde also genau den Sechseck-Umriss zerschneiden, der das Wahrzeichen ist.
static func _add_arena(glow: Glow, body: StaticBody3D, parts: Parts) -> void:
	# Kante 0 (Ecke 0 -> Ecke 1) liegt auf der Kameraseite; in ihrer Mitte sitzt das Tor
	var first := _cage_corner(0)
	var second := _cage_corner(1)
	var along := (second - first).normalized()
	var yaw_gate := atan2(along.y, along.x)
	var gate_right := (first + second) * 0.5 - along * 1.3   # Öffnung 2,6 m breit
	var gate_left := (first + second) * 0.5 + along * 1.3

	# Tragwerk: sechs Eckpfosten mit Fußplatte und blutroter Kappe. Die Kappe beginnt 3 cm über der Oberkante des
	# Leuchtbands (das reicht bis CAGE_HEIGHT + 0.14) – bündig wäre eine koplanare Fläche und würde flimmern.
	for i in 6:
		var c := _cage_corner(i)
		var yaw := atan2(c.y, c.x)
		_slab(parts.shell, c, Vector2(0.36, 0.36), FLOOR_SINK, FLOOR_Y + CAGE_HEIGHT, yaw)
		_slab(parts.shell, c, Vector2(0.72, 0.72), FLOOR_SINK, FLOOR_Y + 0.22, yaw)
		_slab(parts.cage, c, Vector2(0.66, 0.66), FLOOR_Y + CAGE_HEIGHT + 0.17, FLOOR_Y + CAGE_HEIGHT + 0.44, yaw)

	# Gitterfelder: die fünf geschlossenen Kanten und die zwei Flanken neben dem Tor. 92 % der Fläche sind Loch,
	# der Kampfboden bleibt also sichtbar; das Leuchtband auf der Oberkante ist die Fernkennung.
	var edges: Array[PackedVector2Array] = [PackedVector2Array([first, gate_right]), PackedVector2Array([gate_left, second])]
	for i in range(1, 6):
		edges.append(PackedVector2Array([_cage_corner(i), _cage_corner((i + 1) % 6)]))
	for edge in edges:
		var a := edge[0]
		var b := edge[1]
		var yaw := atan2(b.y - a.y, b.x - a.x)
		_bar(parts.cage, a, b, FLOOR_Y + CAGE_HEIGHT, 0.62, 0.30)          # Leuchtband der Oberkante (breit = Fernkennung)
		_panel(parts.shell, a, b, FLOOR_SINK, FLOOR_Y + 0.38, 0.05)        # Fußblende
		_panel(parts.cage, a, b, FLOOR_Y + 0.24, FLOOR_Y + 0.36, 0.09)     # rote Bodenlinie, 4 cm vor der Blende
		_bar(parts.shell, a, b, FLOOR_Y + 1.20, 0.10, 0.09)
		_bar(parts.shell, a, b, FLOOR_Y + 2.30, 0.10, 0.09)
		var count := maxi(2, int(a.distance_to(b) / 0.82))
		for j in count:
			_slab(parts.shell, a.lerp(b, (float(j) + 0.5) / float(count)), Vector2(0.07, 0.07),
				FLOOR_Y + 0.35, FLOOR_Y + CAGE_HEIGHT, yaw)

	# Tor zur Kamera: zwei Führungspfosten mit Windentrommel, dazwischen das hochgezogene Gitter-Torblatt.
	# Kein Sturz darüber – jede weitere waagerechte Leiste legt sich im Bild als Linie über den Kampfboden.
	for post: Vector2 in [gate_right, gate_left]:
		_slab(parts.shell, post, Vector2(0.26, 0.26), FLOOR_SINK, FLOOR_Y + 4.6, yaw_gate)
		_slab(parts.shell, post, Vector2(0.44, 0.26), FLOOR_Y + 4.6, FLOOR_Y + 4.9, yaw_gate)
	_bar(parts.cage, gate_right, gate_left, FLOOR_Y + 2.8, 0.16, 0.14)
	_bar(parts.cage, gate_right, gate_left, FLOOR_Y + 4.45, 0.16, 0.14)
	_bar(parts.shell, gate_right, gate_left, FLOOR_Y + 3.6, 0.07, 0.07)
	for j in 5:
		_slab(parts.shell, gate_right.lerp(gate_left, (float(j) + 0.5) / 5.0), Vector2(0.07, 0.07),
			FLOOR_Y + 2.8, FLOOR_Y + 4.45, yaw_gate)

	# Käfigkameras an jeder zweiten Ecke: der Kampf wird gefilmt und angestrahlt, ohne Geometrie über der Fläche
	for i: int in [1, 3, 5]:
		var c := _cage_corner(i)
		var inward := -c.normalized()
		var pod := c + inward * 0.45
		var yaw := atan2(c.y, c.x)
		_slab(parts.shell, pod, Vector2(0.42, 0.32), FLOOR_Y + CAGE_HEIGHT - 0.50, FLOOR_Y + CAGE_HEIGHT - 0.18, yaw)
		# Linse im kalten Cyan der Arena statt in Weiß: drei Quader rechtfertigen keine eigene Fläche und kein
		# eigenes Material, und ein weißer Punkt am Käfig kämpft mit dem Leuchtband um den Blick.
		_slab(parts.lights, pod + inward * 0.17, Vector2(0.08, 0.22),
			FLOOR_Y + CAGE_HEIGHT - 0.44, FLOOR_Y + CAGE_HEIGHT - 0.26, yaw)

	# Deckung in der Kampffläche: DREI Klötze, alle unter 1,4 m, damit die Spuren am Boden lesbar bleiben. Die Gasse
	# vom Tor zur Mitte bleibt frei – dort schaut die Kamera hinein. Gemessen lagen die alten vier im gleichen
	# Graulavendel wie der Bodenkern (Delta-Luma 10–15) und lasen als Möbel; jetzt dunkler Anthrazit-Körper mit
	# heller Betonoberkante, Winkel abseits der Bildkanten (45°/135°) und einer umgestürzt – das staffelt.
	_cover(parts, Vector2(-2.75, 1.95), Vector2(2.55, 1.15), 1.35, deg_to_rad(23.0), true)
	_cover(parts, Vector2(2.35, -2.30), Vector2(1.70, 1.45), 0.95, deg_to_rad(-38.0), false)
	_cover(parts, Vector2(-3.95, -1.60), Vector2(2.30, 1.05), 0.52, deg_to_rad(67.0), false)   # umgestürzt, liegt flach
	# Container: dunkler Körper, heller Deckel, Leuchtkante am Deckelrand. Ein weißer Deckel und selbst die kleine
	# helle Luke waren gemessen der hellste Fleck im Innenraum (157,155,184) und zogen den Blick vom Käfig weg.
	var box_at := Vector2(4.20, -0.70)
	var box_yaw := deg_to_rad(-8.0)
	var box_axis := Vector2(cos(box_yaw), sin(box_yaw)) * 1.35
	_slab(parts.rig, box_at, Vector2(3.00, 1.40), FLOOR_SINK, FLOOR_Y + 1.40, box_yaw)
	_slab(parts.shell, box_at, Vector2(3.06, 1.46), FLOOR_Y + 1.40, FLOOR_Y + 1.48, box_yaw)
	var box_side := Vector2(-box_axis.y, box_axis.x).normalized() * 0.73
	_bar(parts.neon, box_at + box_side - box_axis, box_at + box_side + box_axis, FLOOR_Y + 1.15, 0.10, 0.08)

	# Gefahrenring: zwei Waffenständer, drei Gitterkisten, sechs Fässer. Bewusst fast ohne Leuchtkanten – der Ring
	# soll dunkel bleiben, sonst nimmt er dem Käfig die Aufmerksamkeit.
	for degrees: float in [160.0, 218.0]:
		var at := _apron(degrees, 0.86)
		var tangent := Vector2(-at.y, at.x).normalized()
		var yaw := atan2(at.y, at.x) + PI / 2.0
		var a := at + tangent * 0.90
		var b := at - tangent * 0.90
		_slab(parts.shell, a, Vector2(0.12, 0.12), FLOOR_SINK, FLOOR_Y + 1.45, yaw)
		_slab(parts.shell, b, Vector2(0.12, 0.12), FLOOR_SINK, FLOOR_Y + 1.45, yaw)
		_bar(parts.shell, a, b, FLOOR_Y + 1.45, 0.14, 0.12)
		_bar(parts.shell, a, b, FLOOR_Y + 0.75, 0.10, 0.08)
		_bar(parts.neon, a, b, FLOOR_Y + 1.60, 0.08, 0.05)
		for j in 5:
			_slab(parts.shell, a.lerp(b, (float(j) + 0.5) / 5.0), Vector2(0.10, 0.06), FLOOR_Y + 0.06,
				FLOOR_Y + 1.35, yaw + deg_to_rad(6.0 + 7.0 * float(j % 3)))
	var crate := _apron(232.0, 0.88)
	_slab(parts.shell, crate, Vector2(1.30, 1.10), FLOOR_SINK, FLOOR_Y + 1.00, deg_to_rad(32.0))
	_slab(parts.shell, crate + Vector2(0.14, 0.14), Vector2(0.90, 0.80), FLOOR_Y + 1.00, FLOOR_Y + 1.60, deg_to_rad(12.0))
	_slab(parts.shell, _apron(302.0, 0.93), Vector2(1.20, 1.20), FLOOR_SINK, FLOOR_Y + 0.90, deg_to_rad(-14.0))
	var drums := 0
	for degrees: float in [140.0, 148.0, 174.0, 181.0, 274.0, 284.0]:
		var at := _apron(degrees, 0.87)
		_drum(parts.shell, at, 0.34, FLOOR_SINK, FLOOR_Y + 0.95)
		drums += 1
		if drums == 1 or drums == 4:
			LandmarkKit.deco(body, MeshFactory.cylinder(0.33, 0.08), glow.hazard,
				Vector3(at.x, FLOOR_Y + 0.99, at.y), false)


## Kragdach: zwei Flügel neben der Anzeigetafel, mit Stützen auf der Randkrone und Rippen auf der Dachfläche.
static func _add_roof(parts: Parts) -> void:
	const WING_STEPS := 28
	for wing: float in [-1.0, 1.0]:
		var wing_angles := PackedFloat32Array()
		var wing_columns: Array[PackedVector2Array] = []
		for c in WING_STEPS + 1:
			var t := _far_angle() + wing * deg_to_rad(lerpf(17.0, 91.0, float(c) / WING_STEPS))
			wing_angles.append(t)
			wing_columns.append(_roof_profile(t))
		for segment: int in [0, 1, 3]:
			_sweep(parts.roof, wing_angles, wing_columns, segment)
		_sweep(parts.lights, wing_angles, wing_columns, 2)
		for degrees: float in [26.0, 35.0, 44.0, 53.0, 62.0, 71.0, 80.0]:
			var t := _far_angle() + wing * deg_to_rad(degrees)
			var profile := _roof_profile(t)
			var rim := _rim_height(t)
			var tangent := Vector3(-sin(t), 0.0, cos(t)) * 0.14
			var rib: Array[Vector3] = [_point(t, profile[1].x, profile[1].y - 0.05), _point(t, profile[2].x, profile[2].y - 0.05),
				_point(t, profile[2].x, profile[2].y + 0.3), _point(t, profile[1].x, profile[1].y + 0.3)]
			parts.shell.plate(rib, tangent)
			var post: Array[Vector3] = [_point(t, RIM_INSET + 0.05, rim + 0.55), _point(t, RIM_INSET + 0.45, rim + 0.55),
				_point(t, RIM_INSET + 0.45, profile[0].y + 0.1), _point(t, RIM_INSET + 0.05, profile[0].y + 0.1)]
			parts.shell.plate(post, tangent)


## Kollision: Kranz aus gedrehten Quadern (Ränge) und eine Platte für den Innenraum. Der ganze Grundriss wird aus dem
## NavMesh gestanzt, sonst gälten Ränge und Kampfboden als begehbare Inseln.
static func _add_bowl_collision(body: StaticBody3D) -> void:
	const SEGMENTS := 20
	const INNER := FLOOR_INSET + 0.2
	const OUTER := 0.3
	var mid_inset := (INNER + OUTER) / 2.0
	for k in SEGMENTS:
		var t := TAU * (float(k) + 0.5) / SEGMENTS
		var height := _rim_height(t)
		var tangent := Vector3(-(RADIUS_X - mid_inset) * sin(t), 0.0, (RADIUS_Z - mid_inset) * cos(t)).normalized()
		var shape := BoxShape3D.new()
		var length := _point(TAU * float(k) / SEGMENTS, OUTER, 0.0).distance_to(_point(TAU * float(k + 1) / SEGMENTS, OUTER, 0.0))
		shape.size = Vector3(INNER - OUTER, height, length + 0.5)
		var collision := CollisionShape3D.new()
		collision.name = "Collision" if k == 0 else "Collision%d" % k
		collision.shape = shape
		collision.transform = Transform3D(Basis(Vector3.UP.cross(tangent), Vector3.UP, tangent), _point(t, mid_inset, height / 2.0))
		body.add_child(collision)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3((RADIUS_X - FLOOR_INSET) * 2.0, 0.6, (RADIUS_Z - FLOOR_INSET) * 2.0)
	var floor_collision := CollisionShape3D.new()
	floor_collision.name = "CollisionFloor"
	floor_collision.shape = floor_shape
	floor_collision.position = Vector3(0.0, FLOOR_Y - 0.3, 0.0)
	body.add_child(floor_collision)

	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	obstacle.avoidance_enabled = false
	obstacle.height = RIM_FAR + 2.0
	var outline := PackedVector3Array()
	for k in 28:
		outline.append(_point(TAU * float(k) / 28.0, -0.2, 0.0))
	obstacle.vertices = outline
	body.add_child(obstacle)


## Anzeigetafel auf zwei Pylonen am hintersten Punkt des Randes, genau zur Kamera gedreht (+X/+Z-Diagonale).
static func _build_scoreboard(ctx, mats: MaterialLibrary, glow: Glow, buildings, bowl: StaticBody3D) -> void:
	var board := LandmarkKit.group(bowl, "Scoreboard", _point(_far_angle(), RIM_INSET + 0.25, 0.0))
	board.rotation.y = PI / 4.0
	var dark: Material = mats.make(Color(0.07, 0.08, 0.11), 0.5, 0.5)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(board, MeshFactory.box(Vector3(1.0, 13.5, 1.0)), mats.metal, Vector3(side * 4.4, 18.0, -0.75))
	LandmarkKit.deco(board, MeshFactory.box(Vector3(13.9, 9.7, 0.5)), glow.hazard, Vector3(0.0, 20.9, -0.1), false)
	LandmarkKit.deco(board, MeshFactory.box(Vector3(13.1, 8.9, 0.9)), dark, Vector3(0.0, 20.9, 0.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(12.0, 8.0)
	# Holo-Emblem der Arena (kein Porträt – in der Arena ist niemand): anders als die Werbevideos nie dunkel
	var picture: ShaderMaterial = mats.holo(HAZARD_COLOR, CAGE_COLOR, 2, ctx.rng.randf() * 10.0)
	# Inhalt 2 ist reine Linienzeichnung (Ring, Dreieck, Kern) – es leuchten nur dünne Striche, die Tafel selbst
	# bleibt dunkel. Bei 3.4 landeten die Striche aber in einem Bereich, für den die 40-Farben-Palette kein helles
	# Neutral hat: das Dither wechselte pixelweise zwischen Rot, Grün und Blau (Konfetti). 1.9 bleibt in der Palette.
	picture.set_shader_parameter("brightness", 1.9)
	LandmarkKit.deco(board, quad, picture, Vector3(0.0, 20.9, 0.47), false)

	# Kampfnummer darunter, Schriftzug obenauf. Kein Timer mehr: die kleinen Glyphen waren bei Zoom 70 nur noch
	# Farbkonfetti. Doppelte Glyphenhöhe (2,0 m statt 1,2 m) und EIN palettennaher Ton – Hazard-Amber wie die Arena.
	LandmarkKit.deco(board, MeshFactory.box(Vector3(13.1, 2.6, 0.9)), dark, Vector3(0.0, 15.4, 0.0))
	var score: Label3D = buildings.ads.neon_label("FIGHT 7", 96, 0.021, 12, HAZARD_COLOR)
	score.position = Vector3(0.0, 15.4, 0.47)
	score.set_meta("keep_visible", true)
	board.add_child(score)
	LandmarkKit.deco(board, MeshFactory.box(Vector3(7.6, 1.5, 0.7)), dark, Vector3(0.0, 26.1, 0.0))
	var title: Label3D = buildings.ads.neon_label("COMBAT ARENA", 96, 0.0107, 12, CAGE_COLOR)
	title.position = Vector3(0.0, 26.1, 0.37)
	title.set_meta("keep_visible", true)  # level_of_detail.gd: Schriftzug des Wahrzeichens nicht mit der Entfernung ausblenden
	board.add_child(title)
	for side: float in [-1.0, 1.0]:
		var beacon := LandmarkKit.deco(board, MeshFactory.sphere(0.28, 0.56), glow.beacon,
			Vector3(side * 6.2, 25.7, 0.0), false)
		ctx.lights.add_blink(beacon, null, 0.5 + side * 0.5)
	LandmarkKit.omni(board, Color(0.75, 0.85, 1.0), 3.5, 18.0, Vector3(0.0, 18.5, 5.0))
	# Zwei rote Himmelsstrahler von den oberen Ecken der Tafel, V-förmig gespreizt – die zweite Signatur der Arena
	for side: float in [-1.0, 1.0]:
		var pivot := LandmarkKit.group(board, "SkyBeam", Vector3(side * 5.6, 25.4, -0.4))
		pivot.rotation.z = -side * deg_to_rad(16.0)
		LandmarkKit.sky_beam(pivot, CAGE_COLOR, Vector3.ZERO, 30.0, 0.35, 2.4, 0.6)


## Flutlichtmast: massiver Mast, oben ein zum Kampfboden geneigter Lampenkopf aus drei Leuchtbalken (leuchten rundum,
## damit man auch den vorderen Mast von hinten als Flutlicht erkennt), ein Strahler mit Nebelkegel.
static func _build_mast(ctx, mats: MaterialLibrary, glow: Glow, parent: Node3D, bowl: Node3D, center: Vector3, corner: Vector2, height: float,
		cone: Mesh, cone_material: Material, blink_offset: float) -> void:
	var foot := Vector3(corner.x * 20.5, 0.0, corner.y * 20.5)
	LandmarkKit.solid_box(parent, "FloodlightBase", center + foot, Vector3(1.5, 0.9, 1.5), mats.roof)
	var mast := LandmarkKit.solid_cylinder(parent, "FloodlightMast", center + foot, 0.42, height, mats.metal, false)
	# Beschießbares Objekt. Die vier Masten sind 20/22/22/24 m hoch, darum die Höhe ausdrücklich; der Lampenkopf
	# sitzt 0,2 m über dem Schaft und ragt mit seinen Balken 2,95 m weiter, also reicht der Trefferzylinder
	# height + 3,2 m – ein Schuss auf den leuchtenden Kopf soll den Mast treffen und nicht daneben gehen.
	# Die Fußplatte (1,5 x 0,9 x 1,5) bleibt bewusst ungemeldet: ein Stumpf am Boden sieht nach Abriss aus.
	LandmarkKit.tag_prop_centered(mast, "floodlight", height, height + 3.2)
	var bottom := -height / 2.0
	LandmarkKit.deco(mast, MeshFactory.cylinder(0.6, 0.3), glow.hazard, Vector3(0.0, bottom + 1.7, 0.0), false)
	LandmarkKit.deco(mast, MeshFactory.cylinder(0.95, 0.14), mats.metal, Vector3(0.0, height * 0.18, 0.0))

	# Lampenkopf (lokal -Z = Blickrichtung): dreht sich zum Kampfboden, neigt sich aber nur leicht – die Kamera schaut aus 50°
	# von oben, ein echter 40°-Kopf stünde für sie genau auf der Kante. Der Strahler selbst zielt richtig.
	var target := Vector3(corner.x * 4.5, FLOOR_Y, corner.y * 2.5)
	var top := foot + Vector3(0.0, height + 0.2, 0.0)
	var direction := (target - top).normalized()
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	var head := LandmarkKit.group(mast, "LampHead", Vector3(0.0, height / 2.0 + 0.2, 0.0))
	head.basis = Basis.looking_at((flat + Vector3.DOWN * 0.25).normalized(), Vector3.UP)
	LandmarkKit.deco(head, MeshFactory.box(Vector3(0.5, 0.5, 1.3)), mats.metal, Vector3(0.0, 0.0, -0.4))
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(head, MeshFactory.box(Vector3(0.2, 3.3, 0.2)), mats.metal, Vector3(side * 1.6, 1.0, -0.6))
	# Rückwand etwas kleiner als das Lampenfeld: von hinten (vorderer Mast) bleibt ein leuchtender Rand
	LandmarkKit.deco(head, MeshFactory.box(Vector3(4.6, 2.75, 0.12)), mats.roof, Vector3(0.0, 1.0, -0.8))
	# Balken auf 0,35 m verschlankt: bei 0,72 m waren die drei Balken je Kopf 10,8 m² Leuchtfläche, clippten zu reinem
	# Weiß (die einzige Stelle im Bild) und zerfielen im Dither zu Regenbogen-Konfetti. Jetzt dünne Leisten bei 2.4.
	for row in 3:
		LandmarkKit.deco(head, MeshFactory.box(Vector3(5.0, 0.35, 0.45)), glow.flood, Vector3(0.0, 1.0 + (row - 1) * 1.08, -1.1), false)
	var beacon := LandmarkKit.deco(head, MeshFactory.sphere(0.24, 0.48), glow.beacon, Vector3(0.0, 2.95, -0.8), false)
	ctx.lights.add_blink(beacon, null, blink_offset)

	# Strahler und additiver Lichtkegel (lokal zur Schüssel = Platzmitte)
	var lamp := top + flat * 1.6 + Vector3(0.0, 0.9, 0.0)
	var reach := lamp.distance_to(target)
	# Gemessen: bei Energie 3.0 / 17° / Reichweite reach+12 kam auf dem Kampfboden nichts an – der Kegel verlief im
	# Nichts, und vier Masten zeigten aus der Ferne in ein dunkles Loch. Weiter (24°), stärker (4.5) und mit mehr
	# Reichweite (die Dämpfung frisst am Ziel sonst die Hälfte) überlappen sich die vier Kegel auf der Fläche.
	# Die Lichtpfützen im Bodenshader (pool_at) liegen genau unter diesen Zielpunkten.
	var spot := LandmarkKit.spot(bowl, FLOOD_COLOR, 5.5, reach + 26.0, 24.0, lamp, direction, 3.0)
	var across := direction.cross(Vector3.UP).normalized()
	var radius := reach * tan(deg_to_rad(18.0))
	var beam := LandmarkKit.deco(bowl, cone, cone_material, lamp + direction * reach / 2.0, false)
	beam.basis = Basis(across * radius, direction * reach, across.cross(direction) * radius)
	# Strahler und Nebelkegel hängen an der SCHÜSSEL, nicht am Mast (sie zielen in Platzkoordinaten auf den
	# Kampfboden). Ohne diesen Zeiger bliebe nach dem Umknicken ein 30-m-Lichtkegel im Nichts stehen – darum
	# werden beide am Mast hinterlegt, damit der Zerstörungszweig sie abschalten kann.
	mast.set_meta("beam", [spot, beam])


## Torbau, der aus dem Sockelring vorspringt (protrude = so weit über den Scheitel des Ovals hinaus; an der langen
## Achse nur wenig, damit der 4-m-Ring am Grundstücksrand frei bleibt): erleuchtete Halle hinter Pfeilern,
## Leuchtrahmen, auf dem Dach ein Schild, links und rechts ein Pylon.
static func _build_gate(mats: MaterialLibrary, glow: Glow, buildings, parent: Node3D, center: Vector3, normal: Vector3, axis_radius: float,
		protrude: float, text: String, dark: Material) -> void:
	const WIDTH := 8.0
	const HEIGHT := 5.6
	var depth := 2.6 + protrude
	var inner := axis_radius - 2.6
	var size := MeshFactory.wall_box(WIDTH, HEIGHT, depth, normal)
	var gate := LandmarkKit.solid_box(parent, "ArenaGate", center + normal * (inner + depth / 2.0), size, dark)
	var tangent := normal.cross(Vector3.UP)
	var front := normal * (depth / 2.0)
	var bottom := -HEIGHT / 2.0
	LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(6.4, 3.8, 0.12, normal)), glow.hall,
		front + normal * 0.02 + Vector3(0.0, bottom + 1.9, 0.0), false)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(0.5, 3.8, 0.3, normal)), mats.roof,
			front + normal * 0.1 + tangent * side * 1.1 + Vector3(0.0, bottom + 1.9, 0.0))
		LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(0.22, 4.1, 0.22, normal)), glow.hazard,
			front + normal * 0.08 + tangent * side * 3.35 + Vector3(0.0, bottom + 2.05, 0.0), false)
	LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(6.92, 0.22, 0.22, normal)), glow.hazard,
		front + normal * 0.08 + Vector3(0.0, bottom + 4.0, 0.0), false)
	# Schild auf dem Dach (die Kamera sieht vor allem die Dächer): die Tafel war ein schwarzes Loch in einem hellen
	# Rahmen – jetzt dunkles Amber in der Fläche, der Rahmen bleibt als schmale Leiste stehen.
	var sign_pos := front - normal * 0.5 + Vector3(0.0, HEIGHT / 2.0 + 0.95, 0.0)
	LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(7.4, 1.9, 0.2, normal)), glow.hazard, sign_pos - normal * 0.12, false)
	LandmarkKit.deco(gate, MeshFactory.box(MeshFactory.wall_box(7.1, 1.6, 0.3, normal)), mats.make(Color(0.22, 0.10, 0.04), 0.6, 0.15), sign_pos)
	# Zwei Pylone flankieren das Tor und überragen den vorderen Schüsselrand: Lichtband nach vorn, leuchtende Kappe
	for side: float in [-1.0, 1.0]:
		var pylon_base := center + normal * (inner + depth - 0.45) + tangent * side * (WIDTH / 2.0 + 0.45)
		var pylon := LandmarkKit.solid_box(parent, "ArenaGatePylon", pylon_base, Vector3(0.9, 9.0, 0.9), dark)
		LandmarkKit.deco(pylon, MeshFactory.box(MeshFactory.wall_box(0.3, 7.6, 0.12, normal)), glow.light, normal * 0.47 + Vector3(0.0, 0.4, 0.0), false)
		LandmarkKit.deco(pylon, MeshFactory.box(Vector3(1.05, 0.3, 1.05)), glow.light, Vector3(0.0, 4.65, 0.0), false)
	var label: Label3D = buildings.ads.neon_label(text, 64, 0.02, 8, HAZARD_COLOR)  # eine Warnfarbe, kein Sport-Cyan
	label.position = sign_pos + normal * 0.17
	label.rotation.y = atan2(normal.x, normal.z)
	gate.add_child(label)
	LandmarkKit.omni(gate, HAZARD_COLOR, 3.0, 10.0, front + normal * 2.6 + Vector3(0.0, bottom + 3.0, 0.0))


## Pflanzkübel mit Baum – gleicher Aufbau wie in block_builder.gd (Gruppe "trees": zerstörbar, brennbar).
static func _build_planter(mats: MaterialLibrary, glow: Glow, parent: Node3D, base: Vector3) -> void:
	var planter := MeshFactory.static_box("Planter", Vector3(2.4, 0.7, 2.4), base + Vector3(0.0, 0.35, 0.0), mats.roof, Config.LAYER_BUILDINGS)
	parent.add_child(planter)
	planter.add_to_group("trees")
	planter.add_child(MeshFactory.instance(MeshFactory.box(Vector3(2.45, 0.06, 2.45)), glow.planter, Vector3(0.0, 0.33, 0.0), false))
	planter.add_child(MeshFactory.instance(MeshFactory.cylinder(0.15, 2.2), mats.make(Color(0.22, 0.16, 0.12), 0.9, 0.0), Vector3(0.0, 1.4, 0.0)))
	# Laubkrone statt glatter Kugel: exakt der Aufruf aus block_builder._planter, damit die acht Arena-Bäume dasselbe
	# Cache-Material wie alle Stadtbäume nutzen (ausgefranste Silhouette, Büschelschattierung, Wind).
	planter.add_child(MeshFactory.instance(MeshFactory.sphere(1.3, 2.0), mats.foliage(Color(0.11, 0.36, 0.26), 0.09, -1.0), Vector3(0.0, 2.9, 0.0)))


## Kämpfer-Schleuse im Bandenring: Tunnelportal mit Gittertor, Warnlicht und warmer Tunnelglut. Der Kubus steckt mit
## der Rückseite absichtlich im Unterrang – nur so wirkt die Öffnung in den Rang geschnitten (über der Bande bleibt
## bei Einzug 9,4 nur gut 1 m lichte Höhe, ein freistehendes Portal müsste also ohnehin eintauchen). Die Bauteile
## liegen in lokalen Koordinaten: +X zeigt zur Arenamitte, y = 0 ist der Kampfboden.
static func _build_sluice(ctx, mats: MaterialLibrary, glow: Glow, buildings, bowl: Node3D, degrees: float,
		text: String, closed: bool, blink_offset: float) -> void:
	var at := _apron(degrees, 1.0)
	var sluice := LandmarkKit.group(bowl, "Sluice", Vector3(at.x, FLOOR_Y, at.y))
	var inward := Vector3(-at.x, 0.0, -at.y).normalized()
	sluice.rotation.y = atan2(-inward.z, inward.x)
	var concrete: Material = mats.make(Color(0.27, 0.3, 0.4), 0.75, 0.2)   # Beton der Schüssel, aus dem Cache
	var dark: Material = mats.make(Color(0.07, 0.08, 0.11), 0.5, 0.5)      # dunkles Material der Anzeigetafel
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(1.80, 2.80, 3.20)), concrete, Vector3(0.0, 1.40, 0.0))
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.60, 2.40, 2.30)), dark, Vector3(0.56, 1.20, 0.0))
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.08, 0.30, 2.10)), glow.hall, Vector3(0.50, 2.20, 0.0), false)
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.50, 0.06, 2.10)), glow.hall, Vector3(0.65, 0.03, 0.0), false)
	if closed:
		for z: float in [-0.90, -0.30, 0.30, 0.90]:
			LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.06, 2.40, 0.07)), mats.metal, Vector3(0.82, 1.20, z))
		LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.07, 0.07, 2.00)), mats.metal, Vector3(0.82, 1.80, 0.0))
	else:
		# hochgezogen und aufgerollt: der Kämpfer ist schon durch
		LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.09, 0.55, 2.00)), mats.metal, Vector3(0.82, 2.02, 0.0))
		for z: float in [-1.02, 1.02]:
			LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.08, 2.50, 0.08)), mats.metal, Vector3(0.84, 1.25, z))
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.60, 0.20, 0.80)), mats.metal, Vector3(0.60, 2.92, 0.0))
	var lamp := LandmarkKit.deco(sluice, MeshFactory.sphere(0.20, 0.40), glow.beacon, Vector3(0.80, 2.94, 0.0), false)
	ctx.lights.add_blink(lamp, null, blink_offset)
	LandmarkKit.deco(sluice, MeshFactory.box(Vector3(0.12, 0.16, 2.60)), glow.cage, Vector3(0.91, 2.88, 0.0), false)
	var label: Label3D = buildings.ads.neon_label(text, 40, 0.0075, 6, CAGE_COLOR)
	label.position = Vector3(0.93, 2.54, 0.0)
	label.rotation.y = PI / 2.0   # Schrift blickt nach +X, also zur Arenamitte
	sluice.add_child(label)
	LandmarkKit.omni(sluice, Color(1.0, 0.20, 0.14), 1.8, 7.0, Vector3(1.10, 2.10, 0.0))
