extends RefCounted
## powerplant.gd – Wahrzeichen KRAFTWERK (Industriegebiet, 2x2-Superblock, lot = 53 m): ein Fusionskraftwerk.
## Erkennungszeichen aus der Ferne: zwei taillierte Kühltürme mit orange glühendem Rand und Dampffahnen, dazwischen
## der rot-weiß gebänderte Schornstein mit Blinkfeuern, davor die türkis pulsierende Reaktorkuppel mit Lichtsäule.
## Aufbau (Kamera steht bei +X/+Z, die hohen Teile stehen deshalb hinten bei -X/-Z):
##   hinten:  Kühlturm A (-X), Kühlturm B (-Z), Schornstein in der hinteren Ecke, Rauchgaskanal schräg zum Reaktor
##   Mitte:   Reaktortrommel mit Kuppel im Innenwinkel eines L aus Turbinenhalle (Tonnendach, entlang +X) und
##            Schaltanlagenflügel mit Sheddach (entlang +Z); dicke Rohre von den Kühltürmen über die Dächer
##   vorn:    Vorplatz mit Umspannfeld (Trafos, Isolatoren, Portal, Freileitungen zur Halle), Natriumdampflampen
##   Seiten:  Kugeltanks und Container (-X/+Z), Standtanks (+X/-Z), ringsum eine Warnstreifen-Mauer mit Lücken
## Kein Hauptquartier, nichts ist begehbar. Rotationskörper (Kühlturm, Schornstein, Isolator) entstehen in _lathe().
## Animation nur über Shader (Kuppelfugen), Partikel (Dampf) und den LightAnimator (Blinkfeuer, flackernde Warnlampe).
## Sichtbeton (Betonierbänder, Regenschlieren, feuchter Sockel, Glut-Spill) und Wellblech (Sicken, Blechstöße, Rost)
## kommen aus landmark_powerplant_concrete.gdshader, je Fläche ein privates ShaderMaterial aus _surface().

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const STRIPE_SHADER := preload("res://shaders/landmark_powerplant_stripes.gdshader")
const DOME_SHADER := preload("res://shaders/landmark_powerplant_dome.gdshader")
const CONCRETE_SHADER := preload("res://shaders/landmark_powerplant_concrete.gdshader")

const ORANGE := Color(1.0, 0.42, 0.06)     # Glut der Kühltürme
const SODIUM := Color(1.0, 0.7, 0.25)      # Natriumdampflampen
const FLOOD := Color(1.0, 0.86, 0.62)      # warmweiße Fluter an den Kühltürmen (lassen den Beton grau)
const REACTOR := Color(0.1, 1.0, 0.75)     # Reaktorleuchten (türkis-grün)
const WARNING := Color(1.0, 0.82, 0.12)    # gelbe Warnlampen
const BEACON := Color(1.0, 0.08, 0.06)     # rote Flugwarnfeuer
const ARC := Color(0.45, 0.8, 1.0)         # Hochspannung

# Kühlturm: Hyperboloid mit Taille, unten offen (Lufteinlass) über einem Wasserbecken
const TOWER_HEIGHT := 20.0
const TOWER_WAIST_Y := 14.0
const TOWER_WAIST_R := 5.0
const TOWER_BASE_R := 7.5
const TOWER_TOP_R := 6.0
const BASIN_RADIUS := 7.9
const BASIN_HEIGHT := 0.9
const SHELL_FROM := 3.0      # Unterkante des Mantels
const BAND_FROM := 15.4      # rot-weiße Warnbänder
const BAND_TO := 19.2
const STEAM_Y := 16.0        # Dampfdecke im Turm (verdeckt den Blick in den Schacht), 4 m unter dem Rand -> tiefer Schlund

const CHIMNEY_HEIGHT := 38.0
const DRUM_RADIUS := 6.0
const DRUM_HEIGHT := 8.5
const DOME_RADIUS := 5.7


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var p := _shared(ctx)
	# freie Dekoration (Rohre, Leitungen, Bodenmarkierung) hängt an einem Knoten in der Platzmitte
	var yard := LandmarkKit.group(parent, "PowerplantYard", center)

	_cooling_tower(parent, yard, center, Vector3(-17.0, 0.0, 2.0), p, 0)
	_cooling_tower(parent, yard, center, Vector3(2.0, 0.0, -17.0), p, 1)
	# Schornstein: 4,8 m links neben der Blickachse (Kamera schaut entlang der Diagonale), damit er in der Lücke
	# zwischen Lichtsäule und Kühlturm A frei steht und nicht hinter dem Reaktor verschwindet
	_chimney(ctx, parent, center + Vector3(-22.5, 0.0, -15.7), p)
	_reactor(parent, center + Vector3(2.0, 0.0, 2.0), p)
	_turbine_hall(buildings, parent, center, p)
	_control_wing(parent, center, p)
	# kühles Fülllicht über dem Innenwinkel des L: Tonnendach, Sheddach und die Torfront lägen sonst ganz im Schatten
	LandmarkKit.omni(yard, Color(0.55, 0.75, 1.0), 2.0, 22.0, Vector3(9.0, 11.0, 9.0))
	_transformer_yard(ctx, buildings, parent, yard, center, p)
	_tanks(parent, yard, center, p)
	_pipes(parent, yard, center, p)
	_lamps(parent, center, p)
	_perimeter(parent, center, lot / 2.0, p)
	# Der Name schwebt über der PLATZMITTE (dort steht nur die 16 m hohe Kuppel): knapp über den Turmkronen bleibt er
	# im Bild; über dem abseits stehenden Schornstein (38 m) läge er höher als die Kamera und wäre nie zu sehen.
	return {"hq_body": null, "label_height": TOWER_HEIGHT + 2.0}


# ==============================================================================
#  GETEILTE MESHES UND MATERIALIEN
# ==============================================================================

## Alles, was mehrfach vorkommt, genau einmal anlegen (der Renderer fasst gleiche Teile zusammen).
static func _shared(ctx) -> Dictionary:
	var mats: MaterialLibrary = ctx.materials
	var p := {}
	# Sichtbeton und Wellblech (shaders/landmark_powerplant_concrete.gdshader): Betonierbänder, Regenschlieren,
	# feuchter Sockel; Sicken, Blechstöße, Rost. Je Eintrag ein eigenes ShaderMaterial statt des make()-Caches.
	var concrete_light := Color(0.47, 0.48, 0.52)
	var concrete_dark := Color(0.27, 0.28, 0.33)
	var roof_sheet := Color(0.36, 0.42, 0.46)
	p["concrete"] = _surface(mats, concrete_light, 0)  # Turbinenhalle, Schaltanlagenflügel (Weltkoordinaten)
	# Kühlturm-Mantel (beide Türme teilen shell_mesh und Material): Unterkante SHELL_FROM, 82 Meridian-Spalten
	# (2π·7,8 m / 0,6 m). Glut-Spill des Lufteinlasses als Schein mit Maximum an der Lippen-Oberkante (SHELL_FROM+0.6),
	# 2 m darüber aus – Natriumgelb statt Glutorange und nur 0.18: mit ORANGE 0.25 auf der ganzen Lippe wurde der
	# Sims ein weinroter Ring und der Fuß im Fluterlicht terrakottabraun (Sichtrunde 0). Darum hier auch flachere
	# Schlieren (0.20 statt 0.30), weniger Flecken (8 % statt 15 %) und nur Moos, kein Rost.
	p["concrete_tower"] = _surface(mats, concrete_light, 1, {"base_y": SHELL_FROM, "columns": 82,
		"spill_color": SODIUM, "spill_strength": 0.18, "spill_y": SHELL_FROM + 0.6,
		"streak_depth": 0.20, "stain_amount": 0.08, "stain_rust": 0.0})
	# Reaktortrommel: solid_cylinder ist zentriert, die Unterkante liegt lokal bei -DRUM_HEIGHT/2; 63 Spalten (2π·6 m / 0,6 m)
	p["concrete_drum"] = _surface(mats, concrete_light, 1, {"base_y": -DRUM_HEIGHT / 2.0, "columns": 63})
	p["concrete_dark"] = _surface(mats, concrete_dark, 0)  # Becken, Kamin-Sockel, Ringe, Pfeiler, Pfosten
	p["dark"] = mats.make(Color(0.07, 0.07, 0.09), 0.7, 0.2)
	p["steel"] = mats.make(Color(0.23, 0.26, 0.31), 0.45, 0.6)
	# Dächer: heller und kaum metallisch – Stahl schluckt nachts alles Licht, die Hallen wären nur schwarze Platten.
	# Tonnendach: Zylinder um z 90° gedreht (lokal +X = oben, lokal Y = Hallenlänge; die Skalierung 0.55 in lokal x
	# steckt in der MODEL_MATRIX). Sicken entlang lokal y, Firstlinie lokal (4, y, 0); das Reaktor-Leuchtband sitzt
	# bei Hallen-x 0.6 (= lokal y -0.6) und ist 16,5 m lang -> Türkis-Spill nur auf dieser Länge.
	# Die Sicken trägt das Tonnendach fast nur als Helligkeit (±8 %), die Normale kippt nur ±0.10, die Rauheit bleibt
	# bei 0.7→0.6 und die Ausblendung beginnt schon bei ~8 px je Sicke: das blaue Fülllicht trifft das Dach flach,
	# und eine kräftige Normalenwelle wurde in Sichtrunde 0 zu harten blauen Streifen in Blöcken statt zu Wellblech.
	# Die Sheddach-Zähne behalten die kräftige Welle (Vorgaben aus _surface).
	p["roof"] = _surface(mats, roof_sheet, 2, {"rib_axis": 1, "rib_pitch": 0.5, "ridge_point": Vector3(4.0, -0.6, 0.0),
		"spill_color": REACTOR, "spill_strength": 0.12, "spill_radius": 1.5, "spill_extent": 8.25,
		"rib_tilt": 0.10, "rib_shade": 0.08, "rib_fade": Vector2(0.12, 0.30), "rib_rough": Vector2(0.7, 0.6)})
	# Sheddach-Zähne: PrismMesh um y 90° gedreht, Sicken entlang lokal z (Zahnlänge), First bei lokal (-1.6875, 0.8);
	# kein Spill – neben den Zähnen gibt es kein Reaktorband, die Glasflächen leuchten selbst
	p["roof_shed"] = _surface(mats, roof_sheet, 2, {"rib_axis": 2, "rib_pitch": 0.4, "ridge_point": Vector3(-1.6875, 0.8, 0.0)})
	p["tank"] = mats.make(Color(0.7, 0.72, 0.78), 0.35, 0.4)
	p["trafo"] = mats.make(Color(0.38, 0.5, 0.47), 0.6, 0.3)
	p["ceramic"] = mats.make(Color(0.66, 0.27, 0.15), 0.35, 0.0)
	p["pipe_hot"] = mats.make(Color(0.6, 0.3, 0.14), 0.5, 0.5)
	p["pipe_cold"] = mats.make(Color(0.16, 0.42, 0.45), 0.5, 0.5)
	p["gravel"] = mats.make(Color(0.2, 0.2, 0.23), 1.0, 0.0)
	p["glow_orange"] = _glow(ORANGE, 4.5)
	p["glow_orange_soft"] = _glow(ORANGE, 1.6)
	p["glow_steam"] = _glow(Color(1.0, 0.5, 0.16), 0.9)
	p["glow_water"] = _glow(Color(0.1, 0.65, 0.75), 0.9)
	p["glow_reactor"] = _glow(REACTOR, 2.2)
	p["glow_reactor_soft"] = _glow(REACTOR, 1.2)
	p["glow_window"] = _glow(Color(0.75, 0.95, 1.0), 2.2)
	p["glow_warm"] = _glow(Color(1.0, 0.8, 0.5), 2.2)
	p["glow_sodium"] = _glow(SODIUM, 5.0)
	p["glow_warning"] = _glow(WARNING, 3.5)
	p["glow_marking"] = _glow(WARNING, 1.6)
	p["glow_arc"] = _glow(ARC, 4.0)
	p["beacon_idle"] = _glow(BEACON, 1.8)
	p["beacon_flash"] = _glow(BEACON, 9.0)

	# Warnanstriche (shaders/landmark_powerplant_stripes.gdshader)
	var yellow := Color(1.0, 0.78, 0.1)
	var black := Color(0.05, 0.05, 0.06)
	var red := Color(0.85, 0.1, 0.1)
	var white := Color(0.9, 0.9, 0.92)
	p["hazard"] = _stripes(yellow, black, 0, Vector3(1.0, 1.0, 1.0), 1.7, 0.0, 0.5, 0.0)
	var wall: ShaderMaterial = _stripes(yellow, black, 0, Vector3(1.0, 1.0, 1.0), 1.7, 0.0, 0.5, 0.0)
	wall.set_shader_parameter("base_color", Color(0.27, 0.28, 0.33))
	wall.set_shader_parameter("base_below", 0.05)
	p["hazard_wall"] = wall
	p["bands_tower"] = _stripes(red, white, 1, Vector3.UP, (BAND_TO - BAND_FROM) / 1.5, BAND_FROM, 0.3, 0.4)
	p["bands_chimney"] = _stripes(white, red, 1, Vector3.UP, 7.0, 3.0, 0.2, 0.3)
	p["inlet"] = _stripes(Color(0.12, 0.12, 0.14), ORANGE, 2, Vector3.UP, 20.0, 0.0, 0.0, 2.2)

	var dome := ShaderMaterial.new()
	dome.shader = DOME_SHADER
	dome.set_shader_parameter("glow_color", REACTOR)
	dome.set_shader_parameter("radius", DOME_RADIUS)
	dome.set_shader_parameter("seam_energy", 1.8)
	dome.set_shader_parameter("panel_energy", 0.22)
	p["dome"] = dome

	_shared_tower_meshes(p)

	# Schornstein: schlanker Kegelstumpf vom Sockel (3 m) bis zur Mündung
	p["stack_mesh"] = _lathe([PackedVector2Array([Vector2(1.9, 3.0), Vector2(1.25, CHIMNEY_HEIGHT)])], 20)

	# gerippter Isolator (1,3 m): Schirme im Wechsel mit dem schlanken Kern
	var ribs := PackedVector2Array([Vector2(0.14, 0.0)])
	for i in 5:
		var y: float = 0.08 + i * 0.23
		ribs.append_array(PackedVector2Array([Vector2(0.14, y), Vector2(0.34, y + 0.05), Vector2(0.34, y + 0.11), Vector2(0.14, y + 0.16)]))
	ribs.append_array(PackedVector2Array([Vector2(0.14, 1.3), Vector2(0.14, 1.3), Vector2(0.0, 1.3)]))
	p["insulator_mesh"] = _lathe([ribs], 10)

	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = DOME_RADIUS
	dome_mesh.height = DOME_RADIUS
	dome_mesh.is_hemisphere = true
	dome_mesh.radial_segments = 32
	dome_mesh.rings = 10
	p["dome_mesh"] = dome_mesh

	var tank_cap := SphereMesh.new()
	tank_cap.radius = 2.4
	tank_cap.height = 1.3
	tank_cap.is_hemisphere = true
	tank_cap.radial_segments = 24
	tank_cap.rings = 6
	p["tank_cap_mesh"] = tank_cap

	_shared_steam(mats, p)
	return p


## Selbstleuchtendes Material, je Farbe genau einmal für das ganze Kraftwerk. Bewusst NICHT materials.emissive():
## Das holt sich sein Grundmaterial über make(), und make() liefert für gleiche Werte dasselbe Objekt – alle
## Leuchtfarben würden sich dann ein Material teilen und die zuletzt gesetzte Farbe annehmen.
static func _glow(color: Color, energy: float) -> StandardMaterial3D:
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


static func _stripes(color_a: Color, color_b: Color, mode: int, direction: Vector3, period: float, offset: float,
		glow_a: float, glow_b: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = STRIPE_SHADER
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("direction", direction)
	mat.set_shader_parameter("period", period)
	mat.set_shader_parameter("offset", offset)
	mat.set_shader_parameter("glow_a", glow_a)
	mat.set_shader_parameter("glow_b", glow_b)
	return mat


## Sichtbeton/Wellblech des Kraftwerks (shaders/landmark_powerplant_concrete.gdshader). Je Aufruf ein NEUES
## ShaderMaterial – die Einträge in p werden ersetzt, nie verändert (der make()-Cache bleibt unberührt). kind: 0 =
## Beton in Weltkoordinaten, 1 = Beton zylindrisch in lokalen Koordinaten, 2 = Wellblech. extra überschreibt einzelne
## Uniforms; jeder Name muss im Shader existieren, set_shader_parameter schluckt Unbekanntes stumm. Die Vorgaben
## sind Hallenbeton, Trommel und Sheddach-Zähne; Kühlturm und Tonnendach überschreiben sie in _shared().
## Die Nässe folgt dem Wetter, sobald die MaterialLibrary eine Registry hat (dynamischer Aufruf: sie ist optional).
static func _surface(mats: MaterialLibrary, base: Color, kind: int, extra := {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CONCRETE_SHADER
	var params := {
		"base_color": base, "kind": kind, "base_y": Config.SIDEWALK_HEIGHT, "band_pitch": 1.2,
		"columns": 64, "column_width": 0.6, "streak_depth": 0.30, "stain_amount": 0.15, "stain_rust": 1.0, "wetness": 0.6,
		"spill_color": ORANGE, "spill_strength": 0.0, "spill_y": -100.0, "spill_radius": 1.5, "spill_extent": 1000.0,
		"ridge_point": Vector3.ZERO, "rib_axis": 1, "rib_pitch": 0.5, "rib_tilt": 0.3, "rib_shade": 0.06,
		"rib_fade": Vector2(0.25, 0.5), "rib_rough": Vector2(0.6, 0.45), "seam_pitch": 2.5,
	}
	params.merge(extra, true)
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	if mats.has_method("register_weather"):
		mats.call("register_weather", mat)
	return mat


## Rotationskörper um die Y-Achse. strips: Profile aus Punkten (x = Radius, y = Höhe); jedes Profil wird für sich
## verbunden (mehrere getrennte Abschnitte in EINEM Mesh). Die Vorderseite liegt in Laufrichtung des Profils rechts:
## aufwärts = außen, einwärts = oben, abwärts = innen. Ein doppelt angegebener Punkt ergibt eine harte Kante.
static func _lathe(strips: Array, sides: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var columns: int = sides + 1
	for strip: PackedVector2Array in strips:
		var start: int = vertices.size()
		for r in strip.size():
			var point: Vector2 = strip[r]
			# Neigung aus den Nachbarpunkten: die Normale kippt mit der Krümmung des Profils
			var slope: Vector2 = strip[mini(r + 1, strip.size() - 1)] - strip[maxi(r - 1, 0)]
			var facing := Vector2(slope.y, -slope.x).normalized()
			for c in columns:
				var angle: float = TAU * c / sides
				var dir := Vector3(sin(angle), 0.0, -cos(angle))
				vertices.append(dir * point.x + Vector3(0.0, point.y, 0.0))
				normals.append((dir * facing.x + Vector3(0.0, facing.y, 0.0)).normalized())
		for row in strip.size() - 1:
			for c in sides:
				var a: int = start + row * columns + c
				var d: int = a + columns
				# Godot: Vorderseite im Uhrzeigersinn
				indices.append_array(PackedInt32Array([a, a + 1, d, a + 1, d + 1, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Radius des Kühlturms in der Höhe y: Hyperbel mit der Taille bei TOWER_WAIST_Y.
static func _tower_radius(y: float) -> float:
	var reach: float = TOWER_WAIST_Y if y < TOWER_WAIST_Y else TOWER_HEIGHT - TOWER_WAIST_Y
	var edge: float = TOWER_BASE_R if y < TOWER_WAIST_Y else TOWER_TOP_R
	var t: float = (y - TOWER_WAIST_Y) / reach
	return sqrt(TOWER_WAIST_R * TOWER_WAIST_R + t * t * (edge * edge - TOWER_WAIST_R * TOWER_WAIST_R))


static func _shared_tower_meshes(p: Dictionary) -> void:
	# Mantel: unten ein kräftiger Randwulst, dann die Hyperbel bis zu den Warnbändern ...
	var lip: float = _tower_radius(SHELL_FROM) + 0.3
	var inner: float = _tower_radius(SHELL_FROM + 0.6)
	var body := PackedVector2Array([Vector2(lip - 0.5, SHELL_FROM), Vector2(lip, SHELL_FROM), Vector2(lip, SHELL_FROM),
		Vector2(lip, SHELL_FROM + 0.6), Vector2(lip, SHELL_FROM + 0.6), Vector2(inner, SHELL_FROM + 0.6), Vector2(inner, SHELL_FROM + 0.6)])
	for y: float in [4.8, 6.0, 7.2, 8.4, 9.6, 10.8, 12.0, 13.0, 14.0, 14.7, BAND_FROM]:
		body.append(Vector2(_tower_radius(y), y))
	# ... und über den Bändern die Krone: Kragen nach außen, Oberseite nach innen
	var crown_low: float = _tower_radius(BAND_TO)
	var crown := PackedVector2Array([Vector2(crown_low, BAND_TO), Vector2(crown_low + 0.3, BAND_TO), Vector2(crown_low + 0.3, BAND_TO),
		Vector2(TOWER_TOP_R + 0.3, TOWER_HEIGHT), Vector2(TOWER_TOP_R + 0.3, TOWER_HEIGHT), Vector2(TOWER_TOP_R - 0.3, TOWER_HEIGHT)])
	p["shell_mesh"] = _lathe([body, crown], 32)

	var bands := PackedVector2Array()
	for i in 5:
		var y: float = lerpf(BAND_FROM, BAND_TO, i / 4.0)
		bands.append(Vector2(_tower_radius(y), y))
	p["band_mesh"] = _lathe([bands], 32)

	# Innenwand der Mündung (Profil läuft abwärts -> die Innenseite ist die Vorderseite)
	var throat := PackedVector2Array([Vector2(TOWER_TOP_R - 0.3, TOWER_HEIGHT)])
	for y: float in [18.9, 17.8, 16.9, STEAM_Y]:
		throat.append(Vector2(_tower_radius(y) - 0.3, y))
	p["throat_mesh"] = _lathe([throat], 32)

	var rim := TorusMesh.new()
	rim.inner_radius = TOWER_TOP_R - 0.32
	rim.outer_radius = TOWER_TOP_R + 0.38
	rim.rings = 32
	rim.ring_segments = 8
	p["rim_mesh"] = rim

	# Lufteinlass: Mantel ohne Deckel, der Shader malt Stützen vor die Glut
	var inlet := CylinderMesh.new()
	inlet.top_radius = 6.3
	inlet.bottom_radius = 6.3
	inlet.height = SHELL_FROM + 0.2 - BASIN_HEIGHT
	inlet.radial_segments = 32
	inlet.rings = 1
	inlet.cap_top = false
	inlet.cap_bottom = false
	p["inlet_mesh"] = inlet

	var shape := CylinderShape3D.new()
	shape.radius = 6.2
	shape.height = TOWER_HEIGHT
	p["tower_shape"] = shape


## Dampffahnen: große, langsame, weiche Ballen. Ein Material, ein Quad und je ein Prozess für Kühlturm und Schornstein.
static func _shared_steam(mats: MaterialLibrary, p: Dictionary) -> void:
	var puff := QuadMesh.new()
	puff.size = Vector2(6.0, 6.0)
	puff.material = mats.soft_particle(Color(0.92, 0.92, 0.96))
	p["puff_mesh"] = puff

	var growth := Curve.new()
	growth.max_value = 3.0
	growth.add_point(Vector2(0.0, 0.35))
	growth.add_point(Vector2(1.0, 2.2))
	var growth_tex := CurveTexture.new()
	growth_tex.curve = growth

	# Kühlturm: unten von der Glut orange angeleuchtet, oben kühl und dünn; der Wind trägt die Fahne von der Kamera weg
	var plume := ParticleProcessMaterial.new()
	plume.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	plume.emission_box_extents = Vector3(2.6, 0.2, 2.6)
	plume.direction = Vector3.UP
	plume.spread = 9.0
	plume.initial_velocity_min = 1.5
	plume.initial_velocity_max = 2.3
	plume.gravity = Vector3(-0.15, 0.05, -0.15)
	plume.angle_min = -180.0
	plume.angle_max = 180.0
	plume.scale_min = 0.8
	plume.scale_max = 1.2
	plume.scale_curve = growth_tex
	# dicht nur auf den ersten 8 bis 10 m über der Mündung, darüber rasch dünn: Die Fahne treibt von der Kamera weg
	# und läge sonst als grauer Schleier über der Straße HINTER dem Kraftwerk (Einheiten dort wären nicht zu lesen)
	plume.color_ramp = _ramp([0.0, 0.1, 0.3, 0.6, 1.0], [Color(1.0, 0.86, 0.74, 0.0), Color(0.98, 0.9, 0.86, 0.34),
		Color(0.86, 0.85, 0.92, 0.2), Color(0.72, 0.74, 0.86, 0.07), Color(0.6, 0.62, 0.78, 0.0)])
	p["plume_process"] = plume

	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.4, 0.2, 0.4)
	smoke.direction = Vector3.UP
	smoke.spread = 7.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 2.6
	smoke.gravity = Vector3(-0.35, 0.0, -0.35)
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.scale_min = 0.2
	smoke.scale_max = 0.3
	smoke.scale_curve = growth_tex
	smoke.color_ramp = _ramp([0.0, 0.15, 0.6, 1.0],
		[Color(0.9, 0.5, 0.4, 0.0), Color(0.62, 0.5, 0.52, 0.3), Color(0.45, 0.45, 0.55, 0.12), Color(0.4, 0.4, 0.5, 0.0)])
	p["smoke_process"] = smoke


static func _ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex


# ==============================================================================
#  KÜHLTÜRME, SCHORNSTEIN
# ==============================================================================

static func _cooling_tower(parent: Node3D, yard: Node3D, center: Vector3, offset: Vector3, p: Dictionary, index: int) -> void:
	# Das Wasserbecken ist der feste Körper (stanzt den ganzen Grundriss aus dem NavMesh); der Mantel darüber bekommt
	# eine eigene Kollisionsform, damit Schüsse nicht durch den Turm fliegen.
	var basin := LandmarkKit.solid_cylinder(parent, "CoolingTower%d" % index, center + offset, BASIN_RADIUS, BASIN_HEIGHT, p["concrete_dark"])
	_raise_obstacle(basin, TOWER_HEIGHT + 2.0)
	var collision := CollisionShape3D.new()
	collision.name = "ShellCollision"
	collision.shape = p["tower_shape"]
	collision.position = Vector3(0.0, TOWER_HEIGHT / 2.0 - BASIN_HEIGHT / 2.0, 0.0)
	basin.add_child(collision)

	# Kinder in Höhen über dem Gehweg
	var tower := LandmarkKit.group(basin, "Shell", Vector3(0.0, -BASIN_HEIGHT / 2.0, 0.0))
	LandmarkKit.deco(tower, MeshFactory.cylinder(7.5, 0.06), p["glow_water"], Vector3(0.0, BASIN_HEIGHT + 0.04, 0.0), false)
	LandmarkKit.deco(tower, p["inlet_mesh"], p["inlet"], Vector3(0.0, (BASIN_HEIGHT + SHELL_FROM + 0.2) / 2.0, 0.0), false)
	LandmarkKit.deco(tower, p["shell_mesh"], p["concrete_tower"], Vector3.ZERO)
	LandmarkKit.deco(tower, p["band_mesh"], p["bands_tower"], Vector3.ZERO)
	LandmarkKit.deco(tower, p["throat_mesh"], p["glow_orange_soft"], Vector3.ZERO, false)
	LandmarkKit.deco(tower, p["rim_mesh"], p["glow_orange"], Vector3(0.0, TOWER_HEIGHT, 0.0), false)
	LandmarkKit.deco(tower, MeshFactory.cylinder(_tower_radius(STEAM_Y) - 0.1, 0.1), p["glow_steam"], Vector3(0.0, STEAM_Y, 0.0), false)
	LandmarkKit.omni(tower, ORANGE, 3.0, 16.0, Vector3(0.0, TOWER_HEIGHT + 2.0, 0.0))
	_steam(tower, Vector3(0.0, STEAM_Y + 0.6, 0.0), p, false)

	# Fluter am Boden strahlt den Mantel von der Kameraseite an -> die Taille zeichnet sich auch nachts ab. Warmweiß
	# und mit weitem Kegel aus etwas Abstand: Natriumorange färbte den Beton terrakottabraun und brannte unten einen
	# hellen Fleck in den Mantel. Der Fluter steht noch im ausgestanzten Quadrat des Beckens (kein Hindernis im Weg).
	var flood := offset + Vector3(7.4, 0.0, 7.4)
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(1.0, 0.5, 1.0)), p["dark"], flood + Vector3(0.0, 0.25, 0.0))
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(0.7, 0.1, 0.7)), p["glow_sodium"], flood + Vector3(0.0, 0.54, 0.0), false)
	var aim := offset + Vector3(0.0, 13.0, 0.0) - (flood + Vector3(0.0, 0.7, 0.0))
	LandmarkKit.spot(yard, FLOOD, 5.5, 30.0, 46.0, flood + Vector3(0.0, 0.7, 0.0), aim, 1.5)


## Die Kit-Körper stanzen nur ihre eigene Höhe aus dem NavMesh; trägt ein Körper höhere Kollisionsformen,
## muss das Hindernis mitwachsen, sonst entstünde oben eine begehbare Insel.
static func _raise_obstacle(body: Node3D, height: float) -> void:
	for child in body.get_children():
		if child is NavigationObstacle3D:
			(child as NavigationObstacle3D).height = height


static func _steam(parent: Node3D, pos: Vector3, p: Dictionary, is_smoke: bool) -> void:
	var steam := GPUParticles3D.new()
	steam.name = "Smoke" if is_smoke else "Steam"
	steam.position = pos
	steam.amount = 10 if is_smoke else 36
	# kurze Lebensdauer: Die sichtbare Fahne endet bei etwa 30 m, unter der Kamera (34 m bei normalem Zoom)
	steam.lifetime = 3.5 if is_smoke else 8.0
	steam.preprocess = steam.lifetime
	steam.visibility_aabb = AABB(Vector3(-24.0, -3.0, -24.0), Vector3(36.0, 42.0, 36.0))
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.process_material = p["smoke_process"] if is_smoke else p["plume_process"]
	steam.draw_pass_1 = p["puff_mesh"]
	parent.add_child(steam)


static func _chimney(ctx, parent: Node3D, base: Vector3, p: Dictionary) -> void:
	var plinth := LandmarkKit.solid_cylinder(parent, "Chimney", base, 2.6, 3.0, p["concrete_dark"])
	var stack := LandmarkKit.group(plinth, "Stack", Vector3(0.0, -1.5, 0.0))
	LandmarkKit.deco(stack, p["stack_mesh"], p["bands_chimney"], Vector3.ZERO)
	LandmarkKit.deco(stack, MeshFactory.cylinder(1.5, 1.0), p["dark"], Vector3(0.0, CHIMNEY_HEIGHT + 0.3, 0.0))
	LandmarkKit.deco(stack, MeshFactory.cylinder(2.4, 0.25), p["steel"], Vector3(0.0, 20.5, 0.0))
	LandmarkKit.deco(stack, MeshFactory.cylinder(2.0, 0.25), p["steel"], Vector3(0.0, 31.0, 0.0))

	# Flugwarnfeuer: ein schwach glimmendes Gehäuse bleibt immer sichtbar, der Blitz darüber blinkt. Das obere sitzt
	# am kameraseitigen Rand der Mündung (in der Mitte stünde es im Rauch). Ohne echtes Licht: In 40 m Höhe und nur
	# 0,15 s lang beleuchtet es nichts – dieses Licht hellt stattdessen die Hallendächer auf (Fülllicht in build()).
	var spots: Array[Vector3] = [Vector3(1.1, CHIMNEY_HEIGHT + 0.2, 1.1), Vector3(2.0, 21.1, 0.0), Vector3(0.0, 21.1, 2.0)]
	for i in spots.size():
		LandmarkKit.deco(stack, MeshFactory.sphere(0.5, 1.0), p["beacon_idle"], spots[i], false)
		var flash := LandmarkKit.deco(stack, MeshFactory.sphere(0.75, 1.5), p["beacon_flash"], spots[i], false)
		ctx.lights.add_blink(flash, null, 0.0 if i == 0 else 1.0)
	_steam(stack, Vector3(0.0, CHIMNEY_HEIGHT + 1.2, 0.0), p, true)


# ==============================================================================
#  REAKTOR, TURBINENHALLE, SCHALTANLAGE
# ==============================================================================

static func _reactor(parent: Node3D, base: Vector3, p: Dictionary) -> void:
	var drum := LandmarkKit.solid_cylinder(parent, "ReactorDrum", base, DRUM_RADIUS, DRUM_HEIGHT, p["concrete_drum"])
	var root := LandmarkKit.group(drum, "Details", Vector3(0.0, -DRUM_HEIGHT / 2.0, 0.0))
	LandmarkKit.deco(root, MeshFactory.cylinder(DRUM_RADIUS + 0.35, 1.0), p["concrete_dark"], Vector3(0.0, 0.5, 0.0))

	# Strebepfeiler auf der Kameraseite, dazwischen türkis leuchtende Schlitze
	for i in 5:
		var angle: float = deg_to_rad(45.0 + (i - 2) * 36.0)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var pier := LandmarkKit.deco(root, MeshFactory.box(Vector3(1.3, DRUM_HEIGHT + 0.3, 0.8)), p["concrete_dark"],
			dir * (DRUM_RADIUS + 0.1) + Vector3(0.0, (DRUM_HEIGHT + 0.3) / 2.0, 0.0))
		pier.rotation.y = -angle
	for side: float in [-1.0, 1.0]:
		var angle: float = deg_to_rad(45.0 + side * 18.0)
		var slit := LandmarkKit.deco(root, MeshFactory.box(Vector3(0.3, 4.2, 0.5)), p["glow_reactor"],
			Vector3(cos(angle), 0.0, sin(angle)) * (DRUM_RADIUS - 0.08) + Vector3(0.0, 4.4, 0.0), false)
		slit.rotation.y = -angle

	# Gesims, Leuchtring, Kuppel mit pulsierenden Fugen, Scheitelstutzen mit Lichtsäule
	LandmarkKit.deco(root, MeshFactory.cylinder(DRUM_RADIUS + 0.55, 0.7), p["concrete_dark"], Vector3(0.0, DRUM_HEIGHT + 0.35, 0.0))
	LandmarkKit.deco(root, MeshFactory.cylinder(DRUM_RADIUS + 0.15, 0.35), p["glow_reactor_soft"], Vector3(0.0, DRUM_HEIGHT + 0.875, 0.0), false)
	var dome_y: float = DRUM_HEIGHT + 1.0
	LandmarkKit.deco(root, p["dome_mesh"], p["dome"], Vector3(0.0, dome_y, 0.0))
	LandmarkKit.deco(root, MeshFactory.cylinder(0.9, 0.8), p["steel"], Vector3(0.0, dome_y + DOME_RADIUS + 0.2, 0.0))
	# schlanke Lichtsäule: breit und hell wirkte sie wie ein massiver Kegel und verschmolz mit dem Schornstein dahinter
	LandmarkKit.sky_beam(root, REACTOR, Vector3(0.0, dome_y + DOME_RADIUS + 0.6, 0.0), 20.0, 0.5, 1.2, 0.55)
	LandmarkKit.omni(root, REACTOR, 2.6, 18.0, Vector3(4.6, dome_y + 2.5, 4.6))


static func _turbine_hall(buildings, parent: Node3D, center: Vector3, p: Dictionary) -> void:
	# x 2..21.5, z -6..2: die Front (+Z) schaut auf den Vorplatz, das -X-Ende steckt in der Reaktortrommel
	var size := Vector3(19.5, 5.0, 8.0)
	var hall := LandmarkKit.solid_box(parent, "TurbineHall", center + Vector3(11.75, 0.0, -2.0), size, p["concrete"])
	var top: float = size.y / 2.0

	# Tonnendach: liegender Zylinder, flach gedrückt (lokales X zeigt nach der Drehung nach oben)
	var vault := LandmarkKit.deco(hall, MeshFactory.cylinder(size.z / 2.0, size.x), p["roof"], Vector3(0.0, top, 0.0))
	vault.rotation.z = PI / 2.0
	vault.scale = Vector3(0.55, 1.0, 1.0)
	# (eine Rippe bei x = -7 steckte unsichtbar in der Reaktortrommel – eingespart für die Schildplatte an der Front)
	for x: float in [-2.2, 2.6, 7.4, 9.6]:
		var rib := LandmarkKit.deco(hall, MeshFactory.cylinder(size.z / 2.0 + 0.18, 0.5), p["concrete_dark"], Vector3(x, top, 0.0))
		rib.rotation.z = PI / 2.0
		rib.scale = Vector3(0.57, 1.0, 1.0)
	LandmarkKit.deco(hall, MeshFactory.box(Vector3(16.5, 0.24, 0.8)), p["glow_reactor"], Vector3(0.6, top + 2.17, 0.0), false)

	# Front: Rolltor mit Warnbalken, darüber ein Fensterband, daneben der Schriftzug
	var front: float = size.z / 2.0
	LandmarkKit.deco(hall, MeshFactory.box(Vector3(4.4, 3.4, 0.2)), p["dark"], Vector3(1.5, -top + 1.7, front + 0.05))
	LandmarkKit.deco(hall, MeshFactory.box(Vector3(5.0, 0.5, 0.35)), p["hazard"], Vector3(1.5, -top + 3.65, front + 0.1))
	LandmarkKit.deco(hall, MeshFactory.box(Vector3(12.6, 0.6, 0.12)), p["glow_warm"], Vector3(3.2, top - 0.55, front + 0.03), false)
	# große Zeichen (1,7 m) auf dunkler Schildplatte: Türkis direkt auf dem natriumgelb beleuchteten Beton war unlesbar
	LandmarkKit.deco(hall, MeshFactory.box(Vector3(5.6, 2.2, 0.12)), p["dark"], Vector3(6.9, -top + 2.3, front + 0.03))
	var title: Label3D = buildings.ads.neon_label("核融合", 64, 0.026, 10, REACTOR)
	title.position = Vector3(6.9, -top + 2.3, front + 0.12)
	hall.add_child(title)

	# Giebel (+X): glühender Abluftkranz der Turbine
	var fan_frame := LandmarkKit.deco(hall, MeshFactory.cylinder(2.3, 0.2), p["dark"], Vector3(size.x / 2.0 + 0.05, 0.4, 0.0))
	fan_frame.rotation.z = PI / 2.0
	var fan := LandmarkKit.deco(hall, MeshFactory.cylinder(1.9, 0.2), p["glow_orange_soft"], Vector3(size.x / 2.0 + 0.12, 0.4, 0.0), false)
	fan.rotation.z = PI / 2.0
	var hub := LandmarkKit.deco(hall, MeshFactory.cylinder(1.15, 0.5), p["steel"], Vector3(size.x / 2.0 + 0.2, 0.4, 0.0))
	hub.rotation.z = PI / 2.0


static func _control_wing(parent: Node3D, center: Vector3, p: Dictionary) -> void:
	# x -5..2, z 2..19: die Front (+X) schaut auf den Vorplatz; obenauf ein Sheddach wie bei alten Fabrikhallen
	var size := Vector3(7.0, 4.2, 17.0)
	var wing := LandmarkKit.solid_box(parent, "ControlWing", center + Vector3(-1.5, 0.0, 10.5), size, p["concrete"])
	var top: float = size.y / 2.0
	LandmarkKit.deco(wing, MeshFactory.box(Vector3(size.x + 0.4, 0.3, size.z + 0.4)), p["concrete_dark"], Vector3(0.0, top + 0.15, 0.0))

	# Sheddach: vier Sägezähne, die senkrechten Glasflächen leuchten zur Kamera (+Z). Das Prisma liegt quer
	# (lokales X zeigt nach der Drehung nach -Z, der First steht über der +Z-Kante). Vorn bleibt Platz für die Rohre.
	var shed := PrismMesh.new()
	shed.size = Vector3(3.375, 1.6, size.x)
	shed.left_to_right = 0.0
	for i in 4:
		var z: float = -3.3125 + i * shed.size.x
		var tooth := LandmarkKit.deco(wing, shed, p["roof_shed"], Vector3(0.0, top + 0.3 + shed.size.y / 2.0, z))
		tooth.rotation.y = PI / 2.0
		LandmarkKit.deco(wing, MeshFactory.box(Vector3(size.x - 0.8, 0.9, 0.1)), p["glow_window"],
			Vector3(0.0, top + 0.3 + 0.8, z + shed.size.x / 2.0 + 0.03), false)

	# Front zum Vorplatz: Fensterband; Stirnseite (+Z): Tür mit Leuchtbalken
	LandmarkKit.deco(wing, MeshFactory.box(Vector3(0.12, 0.7, 9.4)), p["glow_window"], Vector3(size.x / 2.0 + 0.03, 0.9, 3.3), false)
	LandmarkKit.deco(wing, MeshFactory.box(Vector3(1.8, 2.6, 0.15)), p["dark"], Vector3(0.0, -top + 1.3, size.z / 2.0 + 0.04))
	LandmarkKit.deco(wing, MeshFactory.box(Vector3(2.3, 0.18, 0.2)), p["glow_reactor"], Vector3(0.0, -top + 2.8, size.z / 2.0 + 0.08), false)


# ==============================================================================
#  UMSPANNFELD
# ==============================================================================

static func _transformer_yard(ctx, buildings, parent: Node3D, yard: Node3D, center: Vector3, p: Dictionary) -> void:
	# Schotterfeld x 10.5..21.5, z 11.5..19.5 mit leuchtender Sperrlinie, knapp um Portal und Trafos gezogen (größer
	# wirkte es von weitem wie ein leerer Landeplatz); begehbar bleibt es trotzdem (keine Insel im NavMesh)
	var mid := Vector3(16.0, 0.0, 15.5)
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(11.0, 0.06, 8.0)), p["gravel"], mid + Vector3(0.0, 0.03, 0.0), false)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(yard, MeshFactory.box(Vector3(11.3, 0.05, 0.3)), p["glow_marking"], mid + Vector3(0.0, 0.085, side * 4.0), false)
		LandmarkKit.deco(yard, MeshFactory.box(Vector3(0.3, 0.05, 7.7)), p["glow_marking"], mid + Vector3(side * 5.5, 0.085, 0.0), false)

	# drei Trafos in einer Reihe: Kessel, Kühlrippen-Block, Isolatoren; darüber die Sammelschiene
	var columns: Array[float] = [12.8, 16.0, 19.2]
	var trafo := Vector3(2.6, 2.4, 2.0)
	for x: float in columns:
		var body := LandmarkKit.solid_box(parent, "Transformer", center + Vector3(x, 0.0, 18.0), trafo, p["trafo"])
		# Kühlrippen und Isolatoren hängen am Kessel selbst – der Trafo ist damit ohne Nacharbeit ein Objekt.
		# Die Sammelschiene darüber gehört zum Hofknoten und bleibt stehen: sie hängt am Portal, nicht am Trafo.
		LandmarkKit.tag_prop_centered(body, "transformer", trafo.y)
		# Kühlrippen schmaler als der Trafo-Abstand (3,2 m), sonst überlappen sich die Nachbarn deckungsgleich
		LandmarkKit.deco(body, MeshFactory.box(Vector3(3.0, 1.6, 1.4)), p["steel"], Vector3(0.0, -0.25, 0.0))
		for dx: float in [-0.8, 0.0, 0.8]:
			LandmarkKit.deco(body, p["insulator_mesh"], p["ceramic"], Vector3(dx, trafo.y / 2.0, 0.3))
	var bus_y: float = trafo.y + 1.37
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(9.6, 0.16, 0.16)), p["glow_arc"], Vector3(16.0, bus_y, 18.3), false)

	# Portal: zwei Masten, Riegel, hängende Isolatoren, Warnlampen; Leitungen zur Sammelschiene und zur Halle
	var portal_z := 13.0
	for x: float in [11.0, 21.0]:
		var mast := LandmarkKit.solid_box(parent, "PortalMast", center + Vector3(x, 0.0, portal_z), Vector3(0.5, 7.0, 0.5), p["steel"], false)
		LandmarkKit.deco(mast, MeshFactory.sphere(0.5, 1.0), p["glow_warning"], Vector3(0.0, 3.9, 0.0), false)
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(10.6, 0.5, 0.6)), p["steel"], Vector3(16.0, 6.75, portal_z))
	for i in columns.size():
		var x: float = columns[i]
		LandmarkKit.deco(yard, p["insulator_mesh"], p["ceramic"], Vector3(x, 5.2, portal_z))
		_pipe(yard, Vector3(x, 5.2, portal_z), Vector3(x, bus_y, 18.3), 0.09, p["glow_arc"], false)
		# die Freileitungen laufen über dem Rolltor der Halle zusammen -> sie kreuzen den Schriftzug daneben nicht
		_pipe(yard, Vector3(x, 6.5, portal_z), Vector3(13.25 + (i - 1) * 0.8, 4.7, 2.0), 0.09, p["glow_arc"], false)

	# Warntafel auf dem Riegel (Zeichen 1,3 m hoch, aus mittlerer Entfernung lesbar)
	LandmarkKit.deco(yard, MeshFactory.box(Vector3(7.6, 1.7, 0.2)), p["dark"], Vector3(16.0, 7.85, portal_z))
	var danger: Label3D = buildings.ads.neon_label("危険 高電圧", 64, 0.02, 10, WARNING)
	danger.position = Vector3(16.0, 7.85, portal_z + 0.13)
	yard.add_child(danger)

	var warn := LandmarkKit.omni(yard, WARNING, 2.5, 13.0, Vector3(16.0, 5.0, 16.0))
	ctx.lights.add_flicker(warn)


# ==============================================================================
#  TANKS, ROHRE, LAMPEN, MAUER
# ==============================================================================

static func _tanks(parent: Node3D, yard: Node3D, center: Vector3, p: Dictionary) -> void:
	# Kugeltanks links (-X/+Z) auf kurzen Sockeln, mit Leuchtring am Äquator
	for x: float in [-19.0, -12.5]:
		var foot := LandmarkKit.solid_cylinder(parent, "SphereTank", center + Vector3(x, 0.0, 17.5), 1.5, 1.8, p["concrete_dark"])
		# Der Körper ist nur der 1,8-m-Sockel, die Kugel sitzt als Kind darauf: Trefferhöhe 6,0 m reicht bis zum
		# Scheitel (3,3 + 2,6) samt Bake. Mit 1,8 m schösse man durch die Kugel hindurch, die man eigentlich sieht.
		LandmarkKit.tag_prop_centered(foot, "tank", 1.8, 6.0)
		LandmarkKit.deco(foot, MeshFactory.sphere(2.6, 5.2), p["tank"], Vector3(0.0, 3.3, 0.0))
		LandmarkKit.deco(foot, MeshFactory.cylinder(2.8, 0.3), p["glow_sodium"], Vector3(0.0, 3.3, 0.0), false)
		LandmarkKit.deco(foot, MeshFactory.sphere(0.5, 1.0), p["beacon_idle"], Vector3(0.0, 6.0, 0.0), false)
	_pipe(yard, Vector3(-19.0, 3.4, 17.5), Vector3(-4.8, 3.4, 17.5), 0.45, p["pipe_cold"])

	# Standtanks rechts (+X/-Z) mit Klöpperboden und Glutband
	for z: float in [-19.5, -13.0]:
		var tank := LandmarkKit.solid_cylinder(parent, "StandTank", center + Vector3(18.0, 0.0, z), 2.4, 7.0, p["tank"])
		LandmarkKit.tag_prop_centered(tank, "tank", 7.0)  # Klöpperboden und Glutband hängen am Tank, gehen also mit
		LandmarkKit.deco(tank, p["tank_cap_mesh"], p["tank"], Vector3(0.0, 3.5, 0.0))
		LandmarkKit.deco(tank, MeshFactory.cylinder(2.48, 0.4), p["glow_orange"], Vector3(0.0, 2.0, 0.0), false)
	_pipe(yard, Vector3(18.0, 4.0, -10.8), Vector3(18.0, 4.0, -5.8), 0.5, p["pipe_hot"])

	# zwei Frachtcontainer in der linken vorderen Ecke, der obere leicht verdreht abgestellt (Rostrot und Petrol
	# sind dieselben Lacke wie an den Rohren)
	var crate := Vector3(6.0, 2.6, 2.4)
	var lower := LandmarkKit.solid_box(parent, "Container", center + Vector3(-21.3, 0.0, 23.0), crate, p["pipe_hot"])
	# Der obere Container ist ein Kind des unteren und fällt mit ihm – deshalb ist der Stapel EIN Objekt, und die
	# Trefferhöhe geht über beide (2 x 2,6 m). Hier schwebt also nichts, anders als beim Hofstapel im Werkhof.
	LandmarkKit.tag_prop_centered(lower, "container", crate.y, crate.y * 2.0)
	var upper := LandmarkKit.deco(lower, MeshFactory.box(crate), p["pipe_cold"], Vector3(0.4, crate.y, -0.1))
	upper.rotation.y = deg_to_rad(9.0)
	# ein Licht für die sonst dunkle Tank-Ecke (die Lampenköpfe dort leuchten nur selbst)
	LandmarkKit.omni(yard, SODIUM, 3.0, 15.0, Vector3(-15.5, 5.5, 22.0))


static func _pipes(parent: Node3D, yard: Node3D, center: Vector3, p: Dictionary) -> void:
	# Kühlturm A -> Reaktor (entlang X, über das Dach der Schaltanlage), Kühlturm B -> Reaktor (entlang Z):
	# je ein heißer Vorlauf mit Glutmanschetten und ein kalter Rücklauf
	var y := 6.2
	_pipe(yard, Vector3(-11.5, y, 0.8), Vector3(-3.6, y, 0.8), 0.7, p["pipe_hot"])
	_pipe(yard, Vector3(-11.5, y, 3.2), Vector3(-3.6, y, 3.2), 0.7, p["pipe_cold"])
	_pipe(yard, Vector3(0.8, y, -11.5), Vector3(0.8, y, -3.6), 0.7, p["pipe_cold"])
	_pipe(yard, Vector3(3.2, y, -11.5), Vector3(3.2, y, -3.6), 0.7, p["pipe_hot"])
	for along: float in [-9.4, -6.4]:
		_pipe(yard, Vector3(along - 0.2, y, 0.8), Vector3(along + 0.2, y, 0.8), 0.86, p["glow_orange"], false)
		_pipe(yard, Vector3(3.2, y, along - 0.2), Vector3(3.2, y, along + 0.2), 0.86, p["glow_orange"], false)

	# Rauchgaskanal schräg vom Reaktor zum Schornstein, auf zwei Stützen
	var duct_from := Vector3(-2.0, 6.5, -2.0)
	var duct_to := Vector3(-21.6, 6.5, -15.1)
	_pipe(yard, duct_from, duct_to, 0.9, p["steel"])
	for along: float in [0.36, 0.68]:
		var foot: Vector3 = duct_from.lerp(duct_to, along)
		LandmarkKit.solid_box(parent, "DuctPost", center + Vector3(foot.x, 0.0, foot.z), Vector3(0.7, 5.8, 0.7), p["concrete_dark"], false)


## Rohr (Zylinder) zwischen zwei Punkten in den Koordinaten von parent.
static func _pipe(parent: Node3D, from: Vector3, to: Vector3, radius: float, material: Material, casts_shadow := true) -> void:
	var dir := to - from
	var length: float = dir.length()
	dir /= length
	var pipe := LandmarkKit.deco(parent, MeshFactory.cylinder(radius, snappedf(length, 0.01)), material, (from + to) / 2.0, casts_shadow)
	var ref := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var x_axis := ref.cross(dir).normalized()
	pipe.basis = Basis(x_axis, dir, x_axis.cross(dir).normalized())


static func _lamps(parent: Node3D, center: Vector3, p: Dictionary) -> void:
	# Natriumdampflampen am Rand des Vorplatzes und bei den Tanks; die beiden am Vorplatz werfen echte Lichtkegel
	var lamps: Array[Vector3] = [Vector3(23.6, 0.0, 6.5), Vector3(6.5, 0.0, 23.6), Vector3(-8.5, 0.0, 23.6), Vector3(23.6, 0.0, -8.5)]
	var inward: Array[Vector3] = [Vector3.LEFT, Vector3.FORWARD, Vector3.FORWARD, Vector3.LEFT]
	for i in lamps.size():
		var mast := LandmarkKit.solid_box(parent, "SodiumLamp", center + lamps[i], Vector3(0.3, 8.0, 0.3), p["steel"], false)
		# 8 m statt der 4,4 m der Parkplatzleuchte – darum die Höhe ausdrücklich. Lampenkopf und (bei zwei von vier)
		# der Strahler hängen am Mast: nur so ist ein umgeknickter Mast auch wirklich dunkel.
		LandmarkKit.tag_prop_centered(mast, "mast_lamp", 8.0)
		var arm: Vector3 = inward[i]
		var head := MeshFactory.wall_box(0.6, 0.22, 2.2, arm)
		LandmarkKit.deco(mast, MeshFactory.box(head), p["glow_sodium"], arm * 0.95 + Vector3(0.0, 4.0, 0.0), false)
		if i < 2:
			LandmarkKit.spot(mast, SODIUM, 8.0, 17.0, 55.0, arm * 1.6 + Vector3(0.0, 3.8, 0.0), Vector3(arm.x * 0.35, -1.0, arm.z * 0.35), 2.0)


static func _perimeter(parent: Node3D, center: Vector3, half: float, p: Dictionary) -> void:
	# Mauer mit Warnanstrich; Lücken (4,5 bis 5 m) dort, wo dahinter ein freier Weg liegt. Die X-Seiten laufen bis in
	# die Ecken, die Z-Seiten enden davor (keine überlappenden Deckflächen).
	var edge: float = half - 0.3
	var line: float = half - 0.55
	var front: Array[Vector2] = [Vector2(-edge, -16.0), Vector2(-11.5, -2.5), Vector2(2.5, 11.5), Vector2(16.0, edge)]
	var back: Array[Vector2] = [Vector2(-edge, -12.0), Vector2(-7.5, 11.5), Vector2(16.0, edge)]
	for side: float in [1.0, -1.0]:
		var spans: Array[Vector2] = front
		if side < 0.0:
			spans = back
		for span: Vector2 in spans:
			var length: float = span.y - span.x
			var mid: float = (span.x + span.y) / 2.0
			LandmarkKit.solid_box(parent, "PerimeterWall", center + Vector3(side * line, 0.0, mid), Vector3(0.5, 1.5, length), p["hazard_wall"])
			var from: float = maxf(span.x, -edge + 0.5)
			var to: float = minf(span.y, edge - 0.5)
			LandmarkKit.solid_box(parent, "PerimeterWall", center + Vector3((from + to) / 2.0, 0.0, side * line), Vector3(to - from, 1.5, 0.5), p["hazard_wall"])

	# Torpfosten mit gelben Warnlampen an den beiden Haupteinfahrten (Mitte der +X- und der +Z-Seite)
	for offset: float in [-2.9, 2.9]:
		for along_x: bool in [true, false]:
			var at := Vector3(line, 0.0, offset) if along_x else Vector3(offset, 0.0, line)
			var post := LandmarkKit.solid_box(parent, "GatePost", center + at, Vector3(0.8, 2.6, 0.8), p["concrete_dark"], false)
			LandmarkKit.tag_prop_centered(post, "gate_post", 2.6)  # Warnkugel ist ein Kind und geht mit
			LandmarkKit.deco(post, MeshFactory.sphere(0.5, 1.0), p["glow_warning"], Vector3(0.0, 1.7, 0.0), false)
