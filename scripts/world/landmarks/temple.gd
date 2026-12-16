extends RefCounted
## temple.gd – Wahrzeichen „TEMPEL DER NEUEN EPOCHE": Zentrale der Kirche der Neuen Epoche (Fraktionsfarbe Gold).
## Eine fünfstufige Zikkurat aus weißem Marmor und Gold auf einem 2x2-Superblock (lot = 53 m):
##   - Stufen mit geböschtem Sockel (Talud), darüber ein dunkler Bronzefries mit goldenen Lichtschlitzen, Gesims und
##     goldenem Lichtband an jeder Kante; Reihen kleiner Bodenlichter zeichnen die Terrassen von oben nach,
##     goldene Pyramidien sitzen auf den sichtbaren Ecken
##   - Säulengang mit goldenem Architrav auf der unteren Terrasse, dahinter glühen hohe Lichtnischen
##   - breite Prozessionstreppe auf der +X-Seite (echte Stufen als ein Mesh, Wangen mit goldenen Lichtbahnen),
##     Feuerschalen mit ewigen Flammen am Fuß und am Kopf der Treppe
##   - Torhaus mit zwei geböschten Pylonen und roten Bannern auf der +Z-Seite: der begehbare Kern (hq_body)
##   - runder Schrein mit goldener Kuppel und Heiligenschein auf der Spitze; aus dem Auge der Kuppel steigt der
##     goldene Lichtstrahl in den Himmel (Fernzeichen), darin dreht sich das Hologramm-Zeichen der Kirche
##   - Prozessionsplatz mit goldenen Bodeneinlagen, Obelisk im Sonnenkreis, Bannermasten, goldlaubigen Bäumen
## Die Pyramide steht nach -X/-Z versetzt: Treppe, Torhaus und Platz liegen auf den Seiten, die die Kamera sieht.
## Sie bleibt bewusst unter 22 m: aus der Spielkamera ist alles darüber meist vom Bildrand abgeschnitten – der
## Lichtstrahl darf das, die Kuppel nicht. Rund um die Pyramide bleiben über 8 m frei, vor der Tür des Torhauses
## 5 m plus Gehweg. Der Marmor glimmt ganz schwach nach, damit der Tempel auch im Schatten weiß-gold bleibt.
## Alle Sonderformen (Böschungen, Treppe, Wangen, Säulen, Schalen) sind eigene ArrayMeshes mit automatisch richtig
## gedrehten Dreiecken; viele gleiche Kleinteile (Säulen, Lichtschlitze, Bodenlichter, Pyramidien) sind zu je EINEM
## Mesh zusammengefasst. Animation nur über Shader (Flammen, Hologramm, Partikel) und den LightAnimator (Flackern).
## Marmor-Quaderwerk (Lager-/Stoßfugen, Terrassenplatten, Äderung) und der Bannerstoff (Falten, Saum, Sonnenscheibe,
## Wind) sind Shader (landmark_temple_marble, banner_cloth); die Windstärke der Banner ist statisch, sie liegen nicht
## im _wind_cache der MaterialLibrary.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const FLAME_SHADER := preload("res://shaders/landmark_temple_flame.gdshader")
const MARBLE_SHADER := preload("res://shaders/landmark_temple_marble.gdshader")
const BANNER_SHADER := preload("res://shaders/banner_cloth.gdshader")

const GOLD := Color(1.0, 0.85, 0.45)          # Fraktionsfarbe der Kirche
const GOLD_DEEP := Color(1.0, 0.72, 0.28)     # sattes Gold für Lichtbänder (bleibt im Glow golden statt gelbweiß)
const WARM_WHITE := Color(1.0, 0.88, 0.64)

## Halbe Kantenlänge und Höhe der fünf Stufen (von unten nach oben), Ausladung der Böschung je Stufe
const TIER_HALF := [13.5, 10.5, 8.0, 5.9, 4.1]
const TIER_HEIGHT := [4.0, 3.5, 3.0, 2.5, 2.0]
const TIER_SKIRT := [1.0, 0.0, 1.1, 1.0, 0.9]
## Versatz der Pyramidenmitte gegenüber der Platzmitte (nach hinten, weg von der Kamera)
const OFFSET := Vector3(-3.0, 0.0, -3.0)

## Treppe auf der +X-Seite: 26 Stufen bis auf die vierte Stufe (13 m), oben ein Podest bis zur Stufenkante
const STEPS := 26
const STEP_RISE := 0.5
const STEP_RUN := 0.4
const LANDING := 1.0
const STAIR_HALF_WIDTH := 3.5
const BALUSTRADE_WIDTH := 0.9
const PILLAR_HEIGHT := 2.6

## Torhaus (begehbarer Kern) vor der +Z-Seite
const GATE_SIZE := Vector3(14.0, 5.5, 10.0)
## Oberkante der Attika auf dem Torhaus über dessen Unterkante: Gesims 5,56 + Attika 1,2 (siehe _build_gatehouse).
const ATTIC_TOP := 6.76
## BEGEHBARES DACH (Plan H2, landmark_kit.make_enterable): die Attika auf dem Torhaus (9,8 x 6,2 m). Das Torhaus hat
## nur ein Geschoss – der Lift steht als KIOSK hinten links in der Halle (Wand -Z der Deckbox, Tür zum Tor). Oben:
## Radar vorn links, sein Standplatz direkt vor der Lifttür; rechts davon der LANDEPLATZ für Flugwagen (Nutzer:
## auch auf den Wahrzeichen). Dachposten: einer an der Vorderkante der Attika (hinter dem Landeplatz), einer auf dem
## Gesimsring an der Ostseite (dort stand er schon; der alte Platz an der Torseite lag mitten in der Attika).
## Koordinaten lokal zur Torhausmitte, Höhen über der Unterkante. Keine Sperrflächen: die Oberlichter sind flach.
const ROOF := {
	"deck": {"center": Vector2(0.0, 0.8), "half": Vector2(4.9, 3.1)},
	"y": ATTIC_TOP,
	"lift": [Vector3.FORWARD, -3.3],
	"blockers": [],
	"posts": [[Vector3(6.1, 5.56, -3.2), Vector3.RIGHT], [Vector3(1.6, ATTIC_TOP, 3.1), Vector3.BACK]],
	"landing": {"center": Vector2(1.4, 0.45), "half": Vector2(3.2, 2.45), "rest": 0.0},
	"light": Vector2(-1.2, 1.2),
}
## Radar vorn links auf der Attika, Schirm nach -Z: Standplatz (-3,5, 0,7) vor der Lifttür.
const RADAR_AT := Vector3(-3.5, ATTIC_TOP, 2.6)
const RADAR_YAW := PI

## Säule (2,6 m): Basis, leicht verjüngter Schaft, ausladendes Kapitell – Profil (Radius, Höhe)
const PILLAR_PROFILE := [Vector2(0.42, 0.0), Vector2(0.42, 0.18), Vector2(0.31, 0.28), Vector2(0.27, 0.4),
	Vector2(0.23, 2.15), Vector2(0.27, 2.26), Vector2(0.4, 2.38), Vector2(0.44, PILLAR_HEIGHT)]
## Feuerschale (1 m): Fuß, schlanker Schaft, weit ausladende Schale
const BOWL_PROFILE := [Vector2(0.55, 0.0), Vector2(0.5, 0.12), Vector2(0.22, 0.3), Vector2(0.2, 0.5),
	Vector2(0.5, 0.66), Vector2(0.95, 0.85), Vector2(1.05, 1.0)]


## Gemeinsame Materialien und Meshes eines Bauvorgangs (einmal anlegen, überall wiederverwenden).
class Style:
	var ctx
	var marble: Material
	var marble_shade: Material
	var bronze: Material
	var gold: Material
	var glow: Material
	var glow_wall: Material
	var banner: Material
	var foliage: Material
	var flame: ShaderMaterial
	var flame_quad: QuadMesh
	var bowl: ArrayMesh
	var finial: ArrayMesh
	var glows := {}   # eigene Leuchtmaterialien nach Farbe/Stärke
	var banners := {}   # Bannerstoff nach Tuchlänge (alle sechs Banner sind 6 m – ein Material)


## Sammelt Dreiecke; die Umlaufrichtung wird aus der gewünschten Außenrichtung bestimmt (Godot: Vorderseite im
## Uhrzeigersinn), damit keine Fläche versehentlich von innen nach außen zeigt. xform verschiebt/dreht alles, was
## danach hinzukommt – so lassen sich viele gleiche Teile zu einem Mesh zusammenfassen.
class MeshBuilder:
	var xform := Transform3D.IDENTITY
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		var flip := (b - a).cross(c - a).dot(na + nb + nc) > 0.0
		var points := [a, c, b] if flip else [a, b, c]
		var directions := [na, nc, nb] if flip else [na, nb, nc]
		for i in 3:
			var point: Vector3 = points[i]
			var direction: Vector3 = directions[i]
			vertices.append(xform * point)
			normals.append((xform.basis * direction).normalized())

	## Ebenes Viereck a-b-c-d (umlaufend) mit flacher Normale in Richtung outward.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		var n := (c - a).cross(d - b).normalized()
		if n.dot(outward) < 0.0:
			n = -n
		tri(a, b, c, n, n, n)
		tri(a, c, d, n, n, n)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func build(ctx, _buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var o := center + OFFSET   # Mitte der Pyramide auf Gehweghöhe
	var style := _make_style(ctx, o)

	# --- Stufenpyramide -------------------------------------------------------
	# Kleinteile aller Stufen wandern in vier Sammel-Meshes (Koordinaten relativ zur Pyramidenmitte am Boden)
	var finials := MeshBuilder.new()
	var slits := MeshBuilder.new()
	var niches := MeshBuilder.new()
	var floor_lights := MeshBuilder.new()
	var tiers: Array[StaticBody3D] = []
	var y := 0.0
	for i in TIER_HALF.size():
		var half: float = TIER_HALF[i]
		var height: float = TIER_HEIGHT[i]
		var body := LandmarkKit.solid_box(parent, "TempleTier%d" % (i + 1), o + Vector3(0.0, y, 0.0),
			Vector3(half * 2.0, height, half * 2.0), style.marble)
		_dress_tier(style, body, i, half, height)
		_mark_wall_top(body.get_child(0), o.y + y + height - 0.54)   # Schmutzfahnen unter dem Goldband
		_tier_ornaments(i, half, y, height, finials, slits, niches, floor_lights)
		tiers.append(body)
		y += height
	var ornaments := LandmarkKit.group(parent, "TempleOrnaments", o)
	LandmarkKit.deco(ornaments, finials.commit(), style.glow, Vector3.ZERO, false)
	LandmarkKit.deco(ornaments, slits.commit(), style.glow, Vector3.ZERO, false)
	LandmarkKit.deco(ornaments, niches.commit(), style.glow_wall, Vector3.ZERO, false)
	LandmarkKit.deco(ornaments, floor_lights.commit(), style.glow, Vector3.ZERO, false)
	_build_colonnade(style, tiers[0])
	var top := _build_shrine(style, parent, tiers[4], o + Vector3(0.0, y, 0.0))

	# --- Treppe, Torhaus, Platz ------------------------------------------------
	_build_stair(style, parent, o)
	var core := _build_gatehouse(style, parent, o)
	_build_plaza(style, parent, o, lot / 2.0 - OFFSET.x)

	# Strahler, die die beiden sichtbaren Flanken aus dem Platz heraus anleuchten (mit Lichtkegel im Nebel). Der auf
	# der Treppenseite steht jenseits der Treppe: sein Kegel streift sonst aus der Nähe die Wange und überstrahlt sie.
	for side: int in 2:
		var from := Vector3(28.0, 0.5, -17.0) if side == 0 else Vector3(-17.0, 0.5, 27.5)
		var target := Vector3(0.0, 17.0, 3.0) if side == 0 else Vector3(-6.0, 19.0, 0.0)
		var lamp := LandmarkKit.solid_box(parent, "TempleFloodlight", o + Vector3(from.x, 0.0, from.z), Vector3(0.9, 0.5, 0.9),
			ctx.materials.metal, false)
		LandmarkKit.deco(lamp, MeshFactory.box(Vector3(0.6, 0.08, 0.6)), style.glow, Vector3(0.0, 0.27, 0.0), false)
		LandmarkKit.spot(parent, WARM_WHITE, 6.0, 48.0, 34.0, o + from + Vector3(0.0, 0.2, 0.0), target - from, 1.5)

	return {"hq_body": core, "label_height": top - center.y + 1.0}


# ==============================================================================
#  STIL
# ==============================================================================

## o = Pyramidenmitte am Boden (Welt): Fußpunkt der Marmor-Lagen und Nullpunkt der Quader- und Plattenraster.
static func _make_style(ctx, o: Vector3) -> Style:
	var style := Style.new()
	style.ctx = ctx
	# Marmor als Shader (Quaderwerk, Terrassenplatten, Äderung): zwei private Materialien wie bisher, hell und
	# abgeschattet (Böschungen, Sockel, Pylonkerne) – gleiche Farben, Rauheiten und Nachglimmen wie zuvor
	style.marble = _marble_material(ctx, 1.0, 0.35, 0.06, o)
	style.marble_shade = _marble_material(ctx, 0.87, 0.5, 0.04, o)
	# Vergoldete Flächen (Kuppel, Kappen, Schalen): schattiert wie alles andere, glimmen aber nachts nach
	style.gold = _lit_material(Color(1.0, 0.68, 0.18), 0.35, Color(1.0, 0.65, 0.15), 0.55)
	style.bronze = ctx.materials.make(Color(0.16, 0.11, 0.08), 0.6, 0.3)
	style.glow = _glow(style, GOLD_DEEP, 2.4)
	style.glow_wall = _glow(style, Color(1.0, 0.76, 0.32), 1.1)
	style.banner = _banner_material(style, 6.0)
	# Goldene, ausgefranste Kronen aus dem Laub-Shader – Cache-Material der MaterialLibrary (nur benutzen, nie
	# verändern); Pivot -1.0 = Kronenunterkante wie BlockBuilder._planter, Glow 0.5 (der Shader hat eigenes Hell/Dunkel)
	style.foliage = ctx.materials.foliage(Color(0.95, 0.75, 0.22), 0.07, -1.0, 0.5)

	style.flame = ShaderMaterial.new()
	style.flame.shader = FLAME_SHADER
	style.flame_quad = QuadMesh.new()
	style.flame_quad.size = Vector2(1.0, 1.0)
	style.flame_quad.center_offset = Vector3(0.0, 0.5, 0.0)

	var bowl := MeshBuilder.new()
	_add_lathe(bowl, BOWL_PROFILE, 12)
	style.bowl = bowl.commit()
	style.finial = _frustum(0.45, 0.03, 0.95, false)
	return style


## Selbstleuchtendes Material wie MaterialLibrary.emissive (schwarz + Emission), aber als eigenes Objekt je
## Farbe/Stärke. MaterialLibrary.emissive holt sein Grundmaterial aus dem make()-Cache und liefert deshalb für alle
## Farben DASSELBE Objekt (die zuletzt angefragte Farbe gewinnt) – der Tempel lebt aber von fein abgestuften Gold-,
## Bernstein- und Rottönen. Gleiche Werte liefern hier dasselbe Material.
static func _glow(style: Style, color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color, energy]
	if style.glows.has(key):
		return style.glows[key]
	var mat := _lit_material(Color.BLACK, 0.5, color, energy)
	style.glows[key] = mat
	return mat


## Marmor (shaders/landmark_temple_marble.gdshader): Quaderwerk mit Lager- und Stoßfugen, Blockton, Äderung, Platten-
## raster auf den Terrassen. tint dunkelt das Grundweiß (marble_shade 0.87), glow ist das schwache Nachglimmen in
## WARM_WHITE wie bei _lit_material. origin = Pyramidenmitte am Boden. Die Nässe folgt weather.gd, sobald die
## MaterialLibrary eine Wetter-Registry (register_weather) hat; bis dahin bleibt sie bei der Vorgabe des Shaders.
static func _marble_material(ctx, tint: float, roughness: float, glow: float, origin: Vector3) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MARBLE_SHADER
	mat.set_shader_parameter("base_color", Color(0.9, 0.89, 0.86))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("roughness_base", roughness)
	mat.set_shader_parameter("glow_color", WARM_WHITE)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("origin", origin)
	var mats = ctx.materials
	if mats.has_method("register_weather"):
		mats.register_weather(mat)
	return mat


## Bannerstoff (shaders/banner_cloth.gdshader): rotes Tuch mit Falten, ausgefranstem Saum und eingebackener goldener
## Sonnenscheibe, schwingt im Vertex-Shader quer zur Wand. Ein Material je Tuchlänge (Stange bei +length/2, Saum bei
## -length/2, Scheibe 0,3 Längen unter der Stange); Windstärke statisch – nicht im _wind_cache der MaterialLibrary.
static func _banner_material(style: Style, length: float) -> ShaderMaterial:
	var key := "%.2f" % length
	if style.banners.has(key):
		return style.banners[key]
	var mat := ShaderMaterial.new()
	mat.shader = BANNER_SHADER
	mat.set_shader_parameter("cloth_color", Color(0.75, 0.08, 0.10))
	mat.set_shader_parameter("glow_color", Color(1.0, 0.1, 0.13))
	mat.set_shader_parameter("glow", 0.7)
	mat.set_shader_parameter("disc_color", GOLD_DEEP)
	mat.set_shader_parameter("disc_glow", 2.4)
	mat.set_shader_parameter("disc_radius", 0.62)
	mat.set_shader_parameter("top_y", length / 2.0)
	mat.set_shader_parameter("bottom_y", -length / 2.0)
	mat.set_shader_parameter("disc_y", length / 2.0 - 0.3 * length)
	mat.set_shader_parameter("wind_speed", Config.WIND_SPEED)
	mat.set_shader_parameter("wind_strength", Config.WIND_STRENGTH)
	style.banners[key] = mat
	return mat


## Welt-Oberkante der sichtbaren Marmorwand an den Shader melden: in den 0,8 m darunter laufen Schmutzfahnen.
static func _mark_wall_top(mesh: MeshInstance3D, top_y: float) -> void:
	mesh.set_instance_shader_parameter("top_y", top_y)


## Eigenes Material mit schwachem Nachglimmen (nicht aus dem Cache der MaterialLibrary – dort gibt es das nicht).
static func _lit_material(color: Color, roughness: float, glow_color: Color, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.emission_enabled = true
	mat.emission = glow_color
	mat.emission_energy_multiplier = glow
	if Config.TOON_SHADING:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


# ==============================================================================
#  STUFEN
# ==============================================================================

## Große Schmuckteile einer Stufe (lokal zum Stufenkörper): Gesims, goldenes Lichtband, Böschung, Bronzefries.
static func _dress_tier(style: Style, body: StaticBody3D, index: int, half: float, height: float) -> void:
	var bottom := -height / 2.0
	var top := height / 2.0
	# Gesims (liegt 6 cm über der Deckfläche, damit nichts flimmert) und goldenes Lichtband darunter. Beide laden
	# nur wenig aus: die steile Kamera sähe sonst den Fries darunter nicht mehr.
	LandmarkKit.deco(body, MeshFactory.box(Vector3(half * 2.0 + 0.4, 0.3, half * 2.0 + 0.4)), style.marble, Vector3(0.0, top - 0.09, 0.0))
	LandmarkKit.deco(body, MeshFactory.box(Vector3(half * 2.0 + 0.56, 0.3, half * 2.0 + 0.56)), style.glow, Vector3(0.0, top - 0.39, 0.0), false)
	var skirt_out: float = TIER_SKIRT[index]
	if skirt_out <= 0.0:
		return
	# Böschung (Talud), darüber der senkrechte Fries als dunkles Bronzeband (die Lichtschlitze kommen ins Sammel-Mesh)
	var skirt_height := _skirt_height(index)
	LandmarkKit.deco(body, _frustum(half + skirt_out, half + 0.01, skirt_height, false), style.marble_shade, Vector3(0.0, bottom, 0.0))
	if index < 4:
		var frieze_low := bottom + skirt_height + 0.1
		var frieze_high := top - 0.6
		LandmarkKit.deco(body, MeshFactory.box(Vector3(half * 2.0 + 0.08, frieze_high - frieze_low, half * 2.0 + 0.08)), style.bronze,
			Vector3(0.0, (frieze_low + frieze_high) / 2.0, 0.0))


static func _skirt_height(index: int) -> float:
	return float(TIER_HEIGHT[index]) * 0.4


## Kleinteile einer Stufe in die Sammel-Meshes: Eck-Pyramidien, Lichtschlitze im Fries bzw. hohe Lichtnischen der
## zweiten Stufe, Bodenlichter auf der Terrasse. base_y = Unterkante der Stufe über dem Boden.
static func _tier_ornaments(index: int, half: float, base_y: float, height: float, finials: MeshBuilder, slits: MeshBuilder,
		niches: MeshBuilder, floor_lights: MeshBuilder) -> void:
	var top_y := base_y + height
	# Pyramidien auf den drei Ecken, die die Kamera sieht
	for corner: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0)]:
		finials.xform = Transform3D(Basis.IDENTITY, Vector3(corner.x * (half - 0.05), top_y + 0.06, corner.y * (half - 0.05)))
		_add_frustum(finials, Vector2(0.45, 0.45), Vector2(0.03, 0.03), 0.95, false)

	var stair_gap := STAIR_HALF_WIDTH + BALUSTRADE_WIDTH + 0.5
	for side: int in 2:
		# Seite 0 = +Z (vor der untersten Stufe steht dort das Torhaus), Seite 1 = +X (dort liegt die Treppe)
		var facing := Basis.IDENTITY if side == 0 else Basis(Vector3.UP, PI / 2.0)
		var gap := stair_gap if side == 1 else (GATE_SIZE.x / 2.0 + 0.6 if index == 0 else 0.0)
		if index == 1:
			# zweite Stufe: hohe glühende Lichtnischen hinter dem Säulengang
			niches.xform = Transform3D(facing, facing * Vector3(0.0, base_y + 1.35, half + 0.03))
			_add_slits(niches, half - 0.9, 1.9, gap, 1.0, 2.0)
		elif index < 4:
			var low := base_y + _skirt_height(index) + 0.2
			var high := top_y - 0.7
			slits.xform = Transform3D(facing, facing * Vector3(0.0, (low + high) / 2.0, half + 0.07))
			_add_slits(slits, half - 0.8, 1.5, gap, 0.5, high - low)
		# Bodenlichter entlang der Terrassenkante (unten steht dort der Säulengang, ganz oben der Schrein)
		if index >= 1 and index <= 3:
			floor_lights.xform = Transform3D(facing * Basis(Vector3.RIGHT, -PI / 2.0), facing * Vector3(0.0, top_y + 0.075, half - 0.3))
			_add_slits(floor_lights, half - 1.0, 1.5, gap - 0.1, 0.34, 0.34)


## Säulengang auf der unteren Terrasse (+X und +Z) mit goldener Lichtkante auf dem Architrav; alle Säulen ein Mesh.
static func _build_colonnade(style: Style, terrace: StaticBody3D) -> void:
	var half: float = float(TIER_HALF[0]) - 0.7
	var floor_y: float = float(TIER_HEIGHT[0]) / 2.0 + 0.06
	var stair_gap := STAIR_HALF_WIDTH + BALUSTRADE_WIDTH + 0.7
	var pillars := MeshBuilder.new()
	var count := 10
	for i in count + 1:
		var t := -half + 2.0 * half * float(i) / float(count)
		pillars.xform = Transform3D(Basis.IDENTITY, Vector3(t, floor_y, half))
		_add_lathe(pillars, PILLAR_PROFILE, 10)
		if i < count and absf(t) > stair_gap:
			pillars.xform = Transform3D(Basis.IDENTITY, Vector3(half, floor_y, t))
			_add_lathe(pillars, PILLAR_PROFILE, 10)
	LandmarkKit.deco(terrace, pillars.commit(), style.marble, Vector3.ZERO)

	# Architrav mit goldener Lichtkante: +Z durchgehend, +X von der Treppe unterbrochen
	var beam_y := floor_y + PILLAR_HEIGHT + 0.2
	LandmarkKit.deco(terrace, MeshFactory.box(Vector3(half * 2.0 + 0.9, 0.4, 0.9)), style.marble, Vector3(0.0, beam_y, half))
	LandmarkKit.deco(terrace, MeshFactory.box(Vector3(half * 2.0 + 1.0, 0.14, 1.0)), style.glow, Vector3(0.0, beam_y + 0.08, half), false)
	var piece := half - stair_gap + 0.45
	for side: float in [-1.0, 1.0]:
		var mid := side * (stair_gap + piece / 2.0)
		LandmarkKit.deco(terrace, MeshFactory.box(Vector3(0.9, 0.4, piece)), style.marble, Vector3(half, beam_y, mid))
		LandmarkKit.deco(terrace, MeshFactory.box(Vector3(1.0, 0.14, piece)), style.glow, Vector3(half, beam_y + 0.08, mid), false)


## Runder Schrein mit goldener Kuppel, Heiligenschein, Lichtstrahl und Hologramm-Zeichen. base = Mitte der Oberkante
## der obersten Stufe (Weltkoordinaten). Liefert die Welt-Höhe des höchsten Punkts (für den Namenszug).
static func _build_shrine(style: Style, parent: Node3D, podium: StaticBody3D, base: Vector3) -> float:
	var ctx = style.ctx
	var shrine := LandmarkKit.group(podium, "Shrine", Vector3(0.0, float(TIER_HEIGHT[4]) / 2.0 + 0.06, 0.0))
	LandmarkKit.deco(shrine, MeshFactory.cylinder(3.5, 0.4), style.marble, Vector3(0.0, 0.2, 0.0))
	var pillars := MeshBuilder.new()
	for i in 8:
		var angle := TAU * (float(i) + 0.5) / 8.0
		pillars.xform = Transform3D(Basis.IDENTITY, Vector3(cos(angle) * 2.9, 0.4, sin(angle) * 2.9))
		_add_lathe(pillars, PILLAR_PROFILE, 10)
	LandmarkKit.deco(shrine, pillars.commit(), style.marble, Vector3.ZERO)
	# glühender Kern zwischen den Säulen: das „ewige Licht"
	var roof_y := 0.4 + PILLAR_HEIGHT
	LandmarkKit.deco(shrine, MeshFactory.cylinder(1.0, PILLAR_HEIGHT), _glow(style, GOLD, 2.4), Vector3(0.0, 0.4 + PILLAR_HEIGHT / 2.0, 0.0), false)
	LandmarkKit.deco(shrine, MeshFactory.cylinder(3.3, 0.5), style.marble, Vector3(0.0, roof_y + 0.25, 0.0))
	LandmarkKit.deco(shrine, MeshFactory.cylinder(3.4, 0.18), style.glow, Vector3(0.0, roof_y + 0.14, 0.0), false)

	var dome := SphereMesh.new()
	dome.radius = 2.9
	dome.height = 2.9
	dome.is_hemisphere = true
	dome.radial_segments = 20
	dome.rings = 7
	LandmarkKit.deco(shrine, dome, style.gold, Vector3(0.0, roof_y + 0.5, 0.0))
	LandmarkKit.deco(shrine, MeshFactory.cylinder(0.8, 0.3), _glow(style, GOLD, 6.0), Vector3(0.0, roof_y + 3.3, 0.0), false)
	LandmarkKit.omni(shrine, GOLD, 2.2, 12.0, Vector3(0.0, 1.8, 0.0))

	# Heiligenschein: goldener Ring, der frei um die Kuppel schwebt
	var halo := TorusMesh.new()
	halo.inner_radius = 3.9
	halo.outer_radius = 4.3
	halo.rings = 32
	halo.ring_segments = 6
	LandmarkKit.deco(shrine, halo, _glow(style, GOLD_DEEP, 3.0), Vector3(0.0, roof_y + 2.0, 0.0), false)

	# Lichtstrahl in den Himmel: heller schlanker Kern + weiter, weicher Mantel; dazu ein Strahler senkrecht nach
	# oben, der den Nebel über dem Tempel golden färbt
	var eye := base + Vector3(0.0, roof_y + 3.5, 0.0)
	LandmarkKit.sky_beam(parent, GOLD, eye, 52.0, 0.45, 1.2, 1.5)
	LandmarkKit.sky_beam(parent, GOLD_DEEP, eye, 46.0, 1.2, 5.0, 0.45)
	LandmarkKit.spot(parent, GOLD, 12.0, 45.0, 10.0, eye + Vector3(0.0, 0.3, 0.0), Vector3.UP, 3.0)

	# Zeichen der Kirche als Hologramm: senkrechter Ring mit Kristall, dreht sich langsam im Strahl – hoch genug
	# über der Kuppel, dass der helle Fuß des Strahls es nicht überstrahlt
	var ring := TorusMesh.new()
	ring.inner_radius = 2.6
	ring.outer_radius = 3.2
	ring.rings = 24
	ring.ring_segments = 6
	var crystal := SphereMesh.new()
	crystal.radius = 1.3
	crystal.height = 4.2
	crystal.radial_segments = 4
	crystal.rings = 2
	var symbol_at := eye + Vector3(0.0, 11.0, 0.0)
	LandmarkKit.deco(parent, ring, ctx.materials.hologram(GOLD_DEEP, 1.3, 0.5, PI / 2.0, 0.0), symbol_at, false)
	LandmarkKit.deco(parent, crystal, ctx.materials.hologram(GOLD, 1.0, 0.5, 0.0, 0.0), symbol_at, false)

	# goldene Funken, die im Strahl aufsteigen
	_sparks(style, parent, eye, 0.9, 14.0, 40, 5.0)
	return symbol_at.y + 3.2


# ==============================================================================
#  TREPPE
# ==============================================================================

## x-Abstand des Treppenfußes von der Pyramidenmitte.
static func _stair_foot() -> float:
	return float(TIER_HALF[3]) + LANDING + STEPS * STEP_RUN


## Prozessionstreppe auf der +X-Seite: echte Stufen (ein Mesh), massive Wangen mit goldener Lichtbahn, Feuerschalen
## am Fuß und am Kopf. Unter den frei stehenden unteren Stufen liegen verdeckte Kollisionsquader.
static func _build_stair(style: Style, parent: Node3D, o: Vector3) -> void:
	var ctx = style.ctx
	var total_run := STEPS * STEP_RUN
	var total_rise := STEPS * STEP_RISE
	var foot_x := _stair_foot()
	# 8 cm angehoben: das Podest liegt dann knapp über dem Gesims der vierten Stufe (kein Flimmern)
	var stair := LandmarkKit.group(parent, "TempleStair", o + Vector3(foot_x, 0.08, 0.0))
	# wear = 1: der Marmor-Shader zeichnet auf den 0,5-m-Stufen keine Lagerfugen, sondern Blockton je Stufe und die Laufspur
	LandmarkKit.deco(stair, _stair_mesh(), style.marble, Vector3.ZERO).set_instance_shader_parameter("wear", 1.0)

	# Wangen: fünfeckiges Profil, oben parallel zur Treppe, am Kopf ein waagrechter Block für die Feuerschale
	var slope := STEP_RISE / STEP_RUN
	var rail := 1.2
	var front := 0.6
	var low := rail - front * slope
	var high := total_rise + rail
	var back := -total_run - LANDING - 0.2
	var balustrade := MeshBuilder.new()
	_add_prism(balustrade, [Vector2(front, -0.08), Vector2(front, low), Vector2(-total_run, high), Vector2(back, high),
		Vector2(back, -0.08)], 0.0, BALUSTRADE_WIDTH)
	var balustrade_mesh := balustrade.commit()
	var strip := MeshBuilder.new()
	_add_prism(strip, [Vector2(front, low), Vector2(-total_run, high), Vector2(-total_run, high + 0.14), Vector2(front, low + 0.14)], 0.0, 0.4)
	var strip_mesh := strip.commit()
	for side: float in [-1.0, 1.0]:
		var z := STAIR_HALF_WIDTH if side > 0.0 else -STAIR_HALF_WIDTH - BALUSTRADE_WIDTH
		LandmarkKit.deco(stair, balustrade_mesh, style.marble, Vector3(0.0, 0.0, z))
		LandmarkKit.deco(stair, strip_mesh, style.glow, Vector3(0.0, 0.0, z + (BALUSTRADE_WIDTH - 0.4) / 2.0), false)
		# Feuerschale auf dem Kopf der Wange (ohne Licht – die großen Schalen am Fuß leuchten)
		_brazier(style, stair, Vector3(-total_run - 0.6, high, z + BALUSTRADE_WIDTH / 2.0), 0.6, 0.0)

	# Verdeckte Kollision unter dem frei stehenden Teil der Treppe (drei Blöcke unterhalb der Stufenlinie)
	var edge: float = TIER_HALF[0]
	var blocks := [[edge, 15.0], [15.0, 16.2], [16.2, 16.9]]
	for block: Array in blocks:
		var x0: float = block[0]
		var x1: float = block[1]
		var block_height := (foot_x - x1) * slope - 0.1
		var body := LandmarkKit.solid_box(parent, "TempleStairBlock", o + Vector3((x0 + x1) / 2.0, 0.0, 0.0),
			Vector3(x1 - x0, block_height, (STAIR_HALF_WIDTH + BALUSTRADE_WIDTH) * 2.0 - 0.4), style.marble_shade)
		_no_shadow(body)

	# Große Feuerschalen auf Sockeln vor den Wangen
	for side: float in [-1.0, 1.0]:
		var at := o + Vector3(foot_x + 1.8, 0.0, side * (STAIR_HALF_WIDTH + BALUSTRADE_WIDTH / 2.0))
		var pedestal := LandmarkKit.solid_cylinder(parent, "TempleBrazier", at, 0.8, 1.2, style.marble, false)
		# Schale, flackerndes Licht und Funken hängen am Sockel – der Sockel ist damit als Objekt anmeldbar,
		# ohne dass beim Zerstören eine Silhouette stehenbleibt. Brennt schon, also löschen statt entzünden.
		LandmarkKit.tag_prop_centered(pedestal, "brazier", 1.2)
		var light := _brazier(style, pedestal, Vector3(0.0, 0.6, 0.0), 1.0, 3.0)
		ctx.lights.add_flicker(light)
		_sparks(style, parent, at + Vector3(0.0, 2.4, 0.0), 0.5, 5.0, 14, 2.6)


## Verdeckte Kollisionskörper (stecken ganz in einer Sonderform) sollen keinen eigenen Schatten rechnen.
static func _no_shadow(body: StaticBody3D) -> void:
	var hidden: MeshInstance3D = body.get_child(0)
	hidden.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Feuerschale mit Glut und ewiger Flamme; base = Unterkante der Schale (lokal zu parent). light_energy = 0: ohne
## Licht. Liefert das Licht (oder null).
static func _brazier(style: Style, parent: Node3D, base: Vector3, size: float, light_energy: float) -> OmniLight3D:
	var ctx = style.ctx
	var bowl := LandmarkKit.deco(parent, style.bowl, style.gold, base)
	bowl.scale = Vector3.ONE * size
	# Glut 2.2 statt 5.0: bleibt über der Glow-Schwelle (Punktbloom), brennt aber nach AgX orange statt weiß aus
	var coals := LandmarkKit.deco(parent, MeshFactory.sphere(0.95, 0.5), _glow(style, GOLD_DEEP, 2.2), base + Vector3(0.0, 0.98 * size, 0.0), false)
	coals.scale = Vector3.ONE * size
	var flame := LandmarkKit.deco(parent, style.flame_quad, style.flame, base + Vector3(0.0, 1.0 * size, 0.0), false)
	flame.scale = Vector3(1.9 * size, 3.2 * size, 1.0)
	flame.extra_cull_margin = 2.0
	flame.set_instance_shader_parameter("seed", ctx.rng.randf() * 10.0)
	if light_energy <= 0.0:
		return null
	return LandmarkKit.omni(parent, Color(1.0, 0.7, 0.3), light_energy, 5.0 + light_energy * 2.5, base + Vector3(0.0, 2.2 * size, 0.0))


# ==============================================================================
#  TORHAUS (begehbarer Kern)
# ==============================================================================

## z-Abstand der Torfront von der Pyramidenmitte. Das Torhaus beginnt am Fuß der Böschung der untersten Stufe,
## damit bei aufgeschnittenem Torhaus keine Böschung in den Innenraum ragt.
static func _gate_front() -> float:
	return float(TIER_HALF[0]) + float(TIER_SKIRT[0]) + GATE_SIZE.z


static func _build_gatehouse(style: Style, parent: Node3D, o: Vector3) -> StaticBody3D:
	var ctx = style.ctx
	var size := GATE_SIZE
	var front := _gate_front()
	var core := LandmarkKit.solid_box(parent, "TempleGatehouse", o + Vector3(0.0, 0.0, front - size.z / 2.0), size, style.marble)
	_mark_wall_top(core.get_child(0), o.y + size.y - 0.54)
	LandmarkKit.make_enterable(ctx, core, size, Vector3.BACK, GOLD, true, ROOF)
	LandmarkKit.mark_radar(core, RADAR_AT - Vector3(0.0, size.y / 2.0, 0.0), RADAR_YAW)
	var top := size.y / 2.0
	LandmarkKit.deco(core, MeshFactory.box(Vector3(size.x + 0.4, 0.3, size.z + 0.4)), style.marble, Vector3(0.0, top - 0.09, 0.0))
	LandmarkKit.deco(core, MeshFactory.box(Vector3(size.x + 0.56, 0.3, size.z + 0.56)), style.glow, Vector3(0.0, top - 0.39, 0.0), false)
	# Attika mit goldenen Oberlichtern und Sonnenscheibe über dem Tor; die Fassade darunter bleibt frei für das Schild
	# der Zentrale, die Dachmitte niedrig für den Namenszug der Fraktion
	var attic := MeshBuilder.new()
	_add_frustum(attic, Vector2(5.4, 3.6), Vector2(4.9, 3.1), 1.2, true)
	LandmarkKit.deco(core, attic.commit(), style.marble, Vector3(0.0, top + 0.06, 0.8))
	# Oberlichter z -0,2..1,8 (mittig auf der Attika): Der Radarsockel vorn links (RADAR_AT, ab z 1,85) steht daneben
	var skylights := MeshBuilder.new()
	skylights.xform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, top + 1.28, 0.8))
	_add_slits(skylights, 3.8, 1.5, 0.0, 0.8, 2.0)
	LandmarkKit.deco(core, skylights.commit(), style.glow_wall, Vector3.ZERO, false)
	var disc := LandmarkKit.deco(core, MeshFactory.cylinder(0.5, 0.2), _glow(style, GOLD, 4.5), Vector3(0.0, top + 0.7, 4.3), false)
	disc.rotation.x = PI / 2.0
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(core, style.finial, style.glow, Vector3(side * (size.x / 2.0 - 0.05), top + 0.06, size.z / 2.0 - 0.05), false)
	# Lichtnischen beiderseits des Tors: dunkle Laibung, goldenes Licht (bleiben unter dem Schild der Zentrale)
	var reveals := MeshBuilder.new()
	_add_slits(reveals, 6.3, 2.0, 2.4, 1.0, 3.1)
	LandmarkKit.deco(core, reveals.commit(), style.bronze, Vector3(0.0, -top + 1.75, size.z / 2.0 + 0.02), false)
	var niche_lights := MeshBuilder.new()
	_add_slits(niche_lights, 6.3, 2.0, 2.4, 0.6, 2.7)
	LandmarkKit.deco(core, niche_lights.commit(), style.glow_wall, Vector3(0.0, -top + 1.75, size.z / 2.0 + 0.04), false)

	# Zwei geböschte Pylone flankieren das Tor; an ihren Stirnseiten hängen die Banner der Kirche
	var pylon_mesh := _frustum(1.7, 1.2, 9.5, true)
	var cap_mesh := _frustum(1.2, 0.03, 1.5, false)
	for side: float in [-1.0, 1.0]:
		var at := o + Vector3(side * (size.x / 2.0 + 1.9), 0.0, front - 1.7)
		var pylon := LandmarkKit.solid_box(parent, "TemplePylon", at, Vector3(2.3, 9.4, 2.3), style.marble_shade)
		_no_shadow(pylon)
		_mark_wall_top(LandmarkKit.deco(pylon, pylon_mesh, style.marble, Vector3(0.0, -4.7, 0.0)), o.y + 8.45)
		LandmarkKit.deco(pylon, MeshFactory.box(Vector3(2.64, 0.3, 2.64)), style.glow, Vector3(0.0, 3.9, 0.0), false)
		LandmarkKit.deco(pylon, cap_mesh, style.gold, Vector3(0.0, 4.8, 0.0))
		_banner(style, pylon, Vector3(0.0, 3.3, 1.8), Vector3.BACK, 1.9, 6.0)
		ctx.interiors.link(core, pylon)

	# Feuerschalen beiderseits des Tors (außerhalb der Wachposten)
	for side: float in [-1.0, 1.0]:
		var at := o + Vector3(side * 4.6, 0.0, front + 1.1)
		var pedestal := LandmarkKit.solid_cylinder(parent, "TempleBrazier", at, 0.65, 0.9, style.marble, false)
		LandmarkKit.tag_prop_centered(pedestal, "brazier", 0.9)  # kleinere Torschale, Höhe darum ausdrücklich
		var light := _brazier(style, pedestal, Vector3(0.0, 0.45, 0.0), 0.8, 1.5)
		ctx.lights.add_flicker(light)
	return core


## Hängendes Banner (rotes Tuch mit Falten, ausgefranstem Saum und eingebackener goldener Sonnenscheibe, dazu die
## goldene Querstange); pos = Oberkante Mitte, lokal zu parent. Das Tuch schwingt im Vertex-Shader quer zur Wand.
static func _banner(style: Style, parent: Node3D, pos: Vector3, normal: Vector3, width: float, length: float) -> void:
	LandmarkKit.deco(parent, MeshFactory.box(MeshFactory.wall_box(width, length, 0.06, normal)), _banner_material(style, length),
		pos + Vector3(0.0, -length / 2.0, 0.0), false)
	LandmarkKit.deco(parent, MeshFactory.box(MeshFactory.wall_box(width + 0.5, 0.16, 0.16, normal)), style.gold, pos)


# ==============================================================================
#  PROZESSIONSPLATZ
# ==============================================================================

## Bodeneinlagen (dünne Leuchtlinien), Obelisk im Sonnenkreis, Bannermasten, Bäume. edge = Abstand der
## Grundstücksgrenze (+X/+Z) von der Pyramidenmitte.
static func _build_plaza(style: Style, parent: Node3D, o: Vector3, edge: float) -> void:
	var inlay: Material = _glow(style, GOLD_DEEP, 2.4)
	var line_y := 0.02
	var foot_x := _stair_foot()
	var gate_front := _gate_front()

	# Rahmen des heiligen Bezirks entlang der beiden sichtbaren Grundstückskanten
	var border := edge - 0.6
	var span := border + 16.0
	LandmarkKit.deco(parent, MeshFactory.box(Vector3(0.3, 0.05, span)), inlay, o + Vector3(border, line_y, border - span / 2.0), false)
	LandmarkKit.deco(parent, MeshFactory.box(Vector3(span, 0.05, 0.3)), inlay, o + Vector3(border - span / 2.0, line_y, border), false)
	# Prozessionswege: zur Treppe und zum Tor
	var to_stair := border - foot_x - 0.4
	var to_gate := border - gate_front - 0.4
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(parent, MeshFactory.box(Vector3(to_stair, 0.05, 0.3)), inlay, o + Vector3(foot_x + 0.4 + to_stair / 2.0, line_y, side * 2.2), false)
		LandmarkKit.deco(parent, MeshFactory.box(Vector3(0.3, 0.05, to_gate)), inlay, o + Vector3(side * 2.2, line_y, gate_front + 0.4 + to_gate / 2.0), false)

	# Obelisk im Sonnenkreis auf dem Eckplatz (+X/+Z)
	var sun := o + Vector3(22.0, 0.0, 22.0)
	LandmarkKit.solid_box(parent, "TempleObeliskBase", sun, Vector3(2.6, 0.8, 2.6), style.marble_shade, false)
	var shaft := LandmarkKit.solid_box(parent, "TempleObelisk", sun + Vector3(0.0, 0.8, 0.0), Vector3(1.0, 8.9, 1.0), style.marble_shade, false)
	_no_shadow(shaft)
	_mark_wall_top(LandmarkKit.deco(shaft, _frustum(0.85, 0.52, 9.0, true), style.marble, Vector3(0.0, -4.45, 0.0)), sun.y + 9.8)
	LandmarkKit.deco(shaft, _frustum(0.52, 0.02, 1.4, false), style.glow, Vector3(0.0, 4.55, 0.0), false)
	LandmarkKit.omni(parent, GOLD, 2.5, 10.0, sun + Vector3(1.6, 2.2, 1.6))
	for radius: float in [3.0, 5.4]:
		var ring := TorusMesh.new()
		ring.inner_radius = radius - 0.14
		ring.outer_radius = radius + 0.14
		ring.rings = 40
		ring.ring_segments = 4
		LandmarkKit.deco(parent, ring, inlay, sun + Vector3(0.0, -0.09, 0.0), false)
	# acht Strahlen der Sonne als ein Mesh
	var rays := MeshBuilder.new()
	for i in 8:
		rays.xform = Transform3D(Basis(Vector3.UP, TAU * float(i) / 8.0), Vector3.ZERO)
		rays.quad(Vector3(3.3, 0.0, -0.13), Vector3(5.1, 0.0, -0.13), Vector3(5.1, 0.0, 0.13), Vector3(3.3, 0.0, 0.13), Vector3.UP)
	LandmarkKit.deco(parent, rays.commit(), inlay, sun + Vector3(0.0, line_y + 0.03, 0.0), false)

	# Bannermasten beiderseits der beiden Prozessionswege
	for side: float in [-1.0, 1.0]:
		_banner_mast(style, parent, o + Vector3(foot_x + 6.0, 0.0, side * 6.5), Vector3.RIGHT)
		_banner_mast(style, parent, o + Vector3(side * 6.5, 0.0, gate_front + 3.4), Vector3.BACK)

	# Goldlaubige Bäume am Rand des Platzes
	for spot: Vector2 in [Vector2(edge - 2.2, -12.0), Vector2(edge - 2.2, 9.5), Vector2(13.5, edge - 2.2), Vector2(-11.0, edge - 2.2)]:
		_tree(style, parent, o + Vector3(spot.x, 0.0, spot.y))


static func _banner_mast(style: Style, parent: Node3D, at: Vector3, normal: Vector3) -> void:
	var mast := LandmarkKit.solid_cylinder(parent, "TempleBannerMast", at, 0.11, 10.0, style.ctx.materials.metal, false)
	# Finial und Banner hängen am Mast und gehen mit ihm – sauber anmeldbar. Das Tuch (1,8 x 6,0 m) ist das
	# einzige Stoffziel des Wahrzeichenbestands; ein brennendes Banner an einem 10-m-Mast liest man aus der Kamera.
	LandmarkKit.tag_prop_centered(mast, "banner_mast", 10.0)
	LandmarkKit.deco(mast, style.finial, style.glow, Vector3(0.0, 5.0, 0.0), false)
	_banner(style, mast, Vector3(0.0, 4.4, 0.0) + normal * 0.2, normal, 1.8, 6.0)


## Baum im Marmorkübel – gleicher Aufbau wie BlockBuilder._build_planter (StaticBody "Planter" in der Gruppe "trees":
## zerstörbar und brennbar), nur mit goldenem Laub.
static func _tree(style: Style, parent: Node3D, base: Vector3) -> void:
	var mats = style.ctx.materials
	var planter := MeshFactory.static_box("Planter", Vector3(2.4, 0.7, 2.4), base + Vector3(0.0, 0.35, 0.0), style.marble_shade, Config.LAYER_BUILDINGS)
	parent.add_child(planter)
	planter.add_to_group("trees")
	planter.add_child(MeshFactory.instance(MeshFactory.box(Vector3(2.45, 0.06, 2.45)), style.glow, Vector3(0.0, 0.33, 0.0), false))
	planter.add_child(MeshFactory.instance(MeshFactory.cylinder(0.15, 2.2), mats.make(Color(0.3, 0.24, 0.2), 0.9, 0.0), Vector3(0.0, 1.4, 0.0)))
	planter.add_child(MeshFactory.instance(MeshFactory.sphere(1.3, 2.0), style.foliage, Vector3(0.0, 2.9, 0.0)))


# ==============================================================================
#  EFFEKTE
# ==============================================================================

## Aufsteigende goldene Funken (GPU-Partikel in Weltkoordinaten, unskaliert).
static func _sparks(style: Style, parent: Node3D, pos: Vector3, radius: float, height: float, amount: int, lifetime: float) -> void:
	var sparks := GPUParticles3D.new()
	sparks.name = "TempleSparks"
	sparks.position = pos
	sparks.amount = amount
	sparks.lifetime = lifetime
	sparks.preprocess = lifetime
	sparks.visibility_aabb = AABB(Vector3(-radius - 2.0, -1.0, -radius - 2.0), Vector3(radius * 2.0 + 4.0, height + 3.0, radius * 2.0 + 4.0))
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = height / lifetime * 0.7
	pm.initial_velocity_max = height / lifetime * 1.1
	pm.gravity = Vector3(0.15, 0.1, -0.1)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 0.8, 0.5, 0.8), Color(1, 0.6, 0.3, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	sparks.process_material = pm

	var dot := QuadMesh.new()
	dot.size = Vector2(0.32, 0.32)
	dot.material = style.ctx.materials.soft_particle(Color(3.0, 2.3, 1.0))
	sparks.draw_pass_1 = dot
	parent.add_child(sparks)


# ==============================================================================
#  MESHES
# ==============================================================================

## Quadratischer Pyramidenstumpf als eigenes Mesh; Unterkante bei y = 0. Ohne Deckel als Böschungsring nutzbar.
static func _frustum(bottom_half: float, top_half: float, height: float, cap: bool) -> ArrayMesh:
	var builder := MeshBuilder.new()
	_add_frustum(builder, Vector2(bottom_half, bottom_half), Vector2(top_half, top_half), height, cap)
	return builder.commit()


## Rechteckiger Pyramidenstumpf mit flachen Normalen: halbe Kantenlängen (x, z) unten und oben.
static func _add_frustum(builder: MeshBuilder, bottom: Vector2, top: Vector2, height: float, cap: bool) -> void:
	var corners := [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]
	for k in 4:
		var c0: Vector2 = corners[k]
		var c1: Vector2 = corners[(k + 1) % 4]
		builder.quad(Vector3(c0.x * bottom.x, 0.0, c0.y * bottom.y), Vector3(c1.x * bottom.x, 0.0, c1.y * bottom.y),
			Vector3(c1.x * top.x, height, c1.y * top.y), Vector3(c0.x * top.x, height, c0.y * top.y), Vector3(c0.x + c1.x, 0.4, c0.y + c1.y))
	if cap:
		builder.quad(Vector3(top.x, height, top.y), Vector3(-top.x, height, top.y),
			Vector3(-top.x, height, -top.y), Vector3(top.x, height, -top.y), Vector3.UP)


## Konvexes Profil (x, y) entlang z von z0 bis z1 ausgezogen, flache Normalen.
static func _add_prism(builder: MeshBuilder, profile: Array, z0: float, z1: float) -> void:
	var centroid := Vector2.ZERO
	for p: Vector2 in profile:
		centroid += p / float(profile.size())
	for i in profile.size():
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[(i + 1) % profile.size()]
		# Außenrichtung = Senkrechte zur Kante, vom Schwerpunkt weg
		var edge := q - p
		var perpendicular := Vector2(edge.y, -edge.x)
		if perpendicular.dot((p + q) / 2.0 - centroid) < 0.0:
			perpendicular = -perpendicular
		builder.quad(Vector3(p.x, p.y, z0), Vector3(q.x, q.y, z0), Vector3(q.x, q.y, z1), Vector3(p.x, p.y, z1),
			Vector3(perpendicular.x, perpendicular.y, 0.0))
	for i in range(1, profile.size() - 1):
		var a: Vector2 = profile[0]
		var b: Vector2 = profile[i]
		var c: Vector2 = profile[i + 1]
		builder.tri(Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(c.x, c.y, z1), Vector3.BACK, Vector3.BACK, Vector3.BACK)
		builder.tri(Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(c.x, c.y, z0), Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD)


## Treppenlauf: Fuß bei x = 0, steigt nach -X an; je Stufe eine Setz- und eine Trittfläche (flache Normalen),
## oben ein Podest der Tiefe LANDING.
static func _stair_mesh() -> ArrayMesh:
	var builder := MeshBuilder.new()
	var w := STAIR_HALF_WIDTH
	for i in STEPS:
		var x0 := -STEP_RUN * float(i)
		var x1 := -STEP_RUN * float(i + 1) - (LANDING if i == STEPS - 1 else 0.0)
		var y0 := STEP_RISE * float(i) - (0.1 if i == 0 else 0.0)
		var y1 := STEP_RISE * float(i + 1)
		builder.quad(Vector3(x0, y0, -w), Vector3(x0, y0, w), Vector3(x0, y1, w), Vector3(x0, y1, -w), Vector3.RIGHT)
		builder.quad(Vector3(x0, y1, -w), Vector3(x0, y1, w), Vector3(x1, y1, w), Vector3(x1, y1, -w), Vector3.UP)
	return builder.commit()


## Rotationskörper aus einem Profil (Radius, Höhe) von unten nach oben, weiche Normalen.
static func _add_lathe(builder: MeshBuilder, profile: Array, segments: int) -> void:
	var slopes: Array[Vector2] = []
	for i in profile.size():
		var before: Vector2 = profile[maxi(i - 1, 0)]
		var after: Vector2 = profile[mini(i + 1, profile.size() - 1)]
		var tangent := (after - before).normalized()
		slopes.append(Vector2(tangent.y, -tangent.x))   # (radial, senkrecht)
	for i in profile.size() - 1:
		var low: Vector2 = profile[i]
		var high: Vector2 = profile[i + 1]
		for s in segments:
			var a0 := TAU * float(s) / float(segments)
			var a1 := TAU * float(s + 1) / float(segments)
			var p00 := _lathe_point(low, a0)
			var p01 := _lathe_point(low, a1)
			var p10 := _lathe_point(high, a0)
			var p11 := _lathe_point(high, a1)
			var n00 := _lathe_normal(slopes[i], a0)
			var n01 := _lathe_normal(slopes[i], a1)
			var n10 := _lathe_normal(slopes[i + 1], a0)
			var n11 := _lathe_normal(slopes[i + 1], a1)
			builder.tri(p00, p01, p11, n00, n01, n11)
			builder.tri(p00, p11, p10, n00, n11, n10)


static func _lathe_point(p: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * p.x, p.y, sin(angle) * p.x)


static func _lathe_normal(slope: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * slope.x, slope.y, sin(angle) * slope.x).normalized()


## Reihe kleiner Lichtflächen (Vierecke in der lokalen XY-Ebene, zeigen nach +Z): von -half bis +half im Abstand
## spacing, |x| < gap bleibt frei (Treppe, Torhaus).
static func _add_slits(builder: MeshBuilder, half: float, spacing: float, gap: float, width: float, height: float) -> void:
	var count := int(floor(half * 2.0 / spacing))
	var start := -float(count) * spacing / 2.0
	for i in count + 1:
		var x := start + float(i) * spacing
		if absf(x) < gap:
			continue
		builder.quad(Vector3(x - width / 2.0, -height / 2.0, 0.0), Vector3(x + width / 2.0, -height / 2.0, 0.0),
			Vector3(x + width / 2.0, height / 2.0, 0.0), Vector3(x - width / 2.0, height / 2.0, 0.0), Vector3.BACK)
