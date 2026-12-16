extends RefCounted
## hideout.gd – Wahrzeichen „UNGUIDED-VERSTECK" (Slums): Zentrale der Straßengang Unguided (Lila/Pink).
## Eine besetzte, halb verfallene Lagerhalle – das Gegenteil der sauberen Konzernbauten:
##   - begehbarer Kern aus rostigem Wellblech (14 x 6 x 12 m) hinten links im Grundstück, Tür nach +X (lila Rahmen)
##   - Sheddach (Sägezahn) mit leuchtenden Fensterbändern; ein Zahn ist vorn eingestürzt: nackte Sparren,
##     heruntergerutschte Bleche, aus dem Loch leuchtet es lila
##   - Schrott-Funkturm auf dem Flachdach-Streifen (leicht schief): Neonröhren an den Beinen, ein grobes „U" mit
##     Querstrich als Gang-Zeichen, Antennen, lila Leuchtfeuer – die Silhouette, an der man den Ort erkennt
##   - der Flachdach-Streifen ist das begehbare Dach der Zentrale (ROOF): Lift an der Westwand, Radar zwischen Lift
##     und Wassertank, ein schmaler Laufsteg an der Kante zum Sheddach
##   - Lichterketten mit bunt zusammengewürfelten Birnen vom Turm zu den Pfählen rund um den Hof
##   - Graffiti (Schriftzüge + Farbstriche), vernagelte Fenster, Flickenbleche an den sichtbaren Wänden (+X, +Z)
##   - Hof: vier brennende Ölfässer (flackerndes Licht, zwei flankieren die Tür), Barrikaden aus Betonklötzen, Kisten,
##     Reifen und Blech, ein ausgebranntes Taxi-Wrack, ein Planen-Unterstand, zwei gestapelte Seecontainer mit dem
##     Gang-Zeichen. Vor der Tür bleiben 6 m frei, die Lücken zwischen den Barrikaden sind mindestens 2,5 m breit.
## Damit trotz der vielen Kleinteile wenige Draw Calls entstehen, werden Latten, Bleche, Streben und Birnen zu
## wenigen Sammel-Meshes zusammengefasst (Klasse Soup: Quader/Streben/Keile mit Farbe je Ecke, EIN Material je Mesh).
## Leuchtendes nutzt eigene Materialien: deckende Leuchtfarbe (Fenster, Sprühstriche) und additive Röhren/Birnen
## (shaders/bulb_string.gdshader: jede Birne zwinkert für sich, ihr Seed steckt in COLOR.a). Kern und Container tragen
## Wellblech aus shaders/corrugated_metal.gdshader (Sicken, Blechstöße, Rost, Schmutzsockel) statt flacher make()-Farbe.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const FLAME_SHADER := preload("res://shaders/fire_flame.gdshader")
const BULB_SHADER := preload("res://shaders/bulb_string.gdshader")
const SHEET_SHADER := preload("res://shaders/corrugated_metal.gdshader")

# Fraktions- und Sprühfarben
const PURPLE := Color(0.85, 0.3, 1.0)
const PINK := Color(1.0, 0.2, 0.65)
const ACID := Color(0.45, 1.0, 0.2)
const FIRE := Color(1.0, 0.5, 0.15)
# Schrott-Palette
const RUST := Color(0.22, 0.14, 0.1)
const RUST_LIGHT := Color(0.5, 0.26, 0.13)
const RUST_DARK := Color(0.12, 0.085, 0.075)
const CONTAINER_RUST := Color(0.42, 0.25, 0.15)   # entsättigter Rost der Container: unter Feuerlicht kein Tarnfleck auf Teal
const SHEET_TEAL := Color(0.16, 0.36, 0.36)
const SHEET_GREY := Color(0.36, 0.36, 0.4)
const WOOD := Color(0.42, 0.28, 0.15)
const CONCRETE := Color(0.42, 0.42, 0.46)
const SOOT := Color(0.03, 0.03, 0.035)
const TARP_BLUE := Color(0.08, 0.22, 0.5)
const TARP_GREEN := Color(0.12, 0.34, 0.2)
const CAR_PAINT := Color(0.78, 0.56, 0.1)
const SHEET_COLORS: Array[Color] = [RUST_LIGHT, RUST_DARK, SHEET_TEAL, SHEET_GREY, RUST]
const BULB_COLORS: Array[Color] = [Color(1.0, 0.75, 0.3), Color(1.0, 0.15, 0.1), Color(0.3, 1.0, 0.3), Color(0.2, 0.8, 1.0),
	Color(1.0, 0.25, 0.7), Color(0.7, 0.3, 1.0), Color(1.0, 0.75, 0.3)]
const WINDOW_COLORS: Array[Color] = [Color(0.62, 0.5, 0.2), Color(0.35, 0.58, 0.28), Color(0.5, 0.25, 0.62), Color(0.62, 0.5, 0.2)]

# Kern (lokale Koordinaten des Kerns: x -7..7, y -3..3, z -6..6)
const CORE_SIZE := Vector3(14.0, 6.0, 12.0)
const ROOF_Y := 3.0          # Oberkante des Kerns (lokal)
const SHED_X0 := -3.5        # ab hier Sheddach; davor (x -7..-3.5) Flachdach mit Turm und Tank
const TOOTH_RUN := 3.5
const TOOTH_RISE := 2.2
const SHED_Z0 := -6.0
const SHED_Z1 := 6.2         # kleiner Dachüberstand über der +Z-Wand
const COLLAPSE_Z := -0.6     # der mittlere Zahn ist von hier bis zur +Z-Wand eingestürzt
const TOWER_POS := Vector3(-5.25, 3.0, 3.4)
const TOWER_HEIGHT := 10.5
const BEACON_Y := 13.6
## Wassertank auf Stelzen am Südende des Flachdachs (lokal). Seit dem begehbaren Dach 0,9 m weiter an der Kante,
## damit zwischen Tank und Funkturm Lift und Radar Platz haben.
const TANK_POS := Vector3(-5.25, ROOF_Y, -4.4)
## BEGEHBARES DACH (Plan H2, landmark_kit.make_enterable): der Flachdach-Streifen x -7..-3 (0,5 m über die Traufe des
## ersten Sheddach-Zahns, dort ist die Schräge noch flach), Fußboden auf der Kernoberkante. Von Süd nach Nord:
## Wassertank, Radar (Schirm zum Sheddach), Lift an der Westwand (Tür nach +X), Funkturm. Gegangen wird auf dem
## Streifen vor Lift und Radar. Ein Dachposten nördlich des Turms auf dem Streifen, einer auf dem Sheddach.
## Kein Landeplatz (3,5 m Streifen). Koordinaten lokal zur Kernmitte, y über der Unterkante.
const ROOF := {
	"deck": {"center": Vector2(-5.0, 0.0), "half": Vector2(2.0, 6.0)},
	"y": 6.0,                                   # Kernoberkante = CORE_SIZE.y / 2 + ROOF_Y
	"lift": [Vector3.LEFT, -0.7],                # Schacht z -0,4..1,8: das Turmbein bei z 2,15 bleibt draußen
	"blockers": [
		{"center": Vector2(-5.25, -4.4), "half": Vector2(1.3, 1.3)},     # Wassertank (TANK_POS)
		{"center": Vector2(-5.25, 3.4), "half": Vector2(1.35, 1.35)},     # Funkturm (TOWER_POS)
	],
	"posts": [[Vector3(5.85, 6.25, -2.0), Vector3.RIGHT], [Vector3(-5.0, 6.0, 5.1), Vector3.BACK]],
	"light": Vector2(-4.2, -0.5),
}
## Radar zwischen Lift und Tank, Schirm nach +X: Standplatz (-3,8, -1,8) auf dem Laufsteg.
const RADAR_AT := Vector3(-5.7, ROOF_Y, -1.8)
const RADAR_YAW := PI / 2.0


## Sammel-Mesh aus vielen farbigen Quadern/Streben/Keilen (flach schattiert, Farbe je Ecke). xform wird auf alles
## angewendet, was danach hinzukommt – so lassen sich gedrehte Baugruppen (Autowrack, Turmschild) in lokalen Maßen bauen.
class Soup:
	var xform := Transform3D.IDENTITY
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## Viereck; Ecken gegen den Uhrzeigersinn von vorn gesehen (unten links, unten rechts, oben rechts, oben links).
	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color, both_sides := false) -> void:
		_quad(xform * p0, xform * p1, xform * p2, xform * p3, color)
		if both_sides:
			_quad(xform * p1, xform * p0, xform * p3, xform * p2, color)

	func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color) -> void:
		var normal := (p1 - p0).cross(p3 - p0).normalized()
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([p0, p1, p2, p3]))
		for i in 4:
			normals.append(normal)
			colors.append(color)
		# Godot: Vorderseite im Uhrzeigersinn
		indices.append_array(PackedInt32Array([start, start + 2, start + 1, start, start + 3, start + 2]))

	## Dreieck; Ecken gegen den Uhrzeigersinn von vorn gesehen.
	func tri(p0: Vector3, p1: Vector3, p2: Vector3, color: Color) -> void:
		var a := xform * p0
		var b := xform * p1
		var c := xform * p2
		var normal := (b - a).cross(c - a).normalized()
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([a, b, c]))
		for i in 3:
			normals.append(normal)
			colors.append(color)
		indices.append_array(PackedInt32Array([start, start + 2, start + 1]))

	## Quader um center, optional gedreht.
	func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
		var half := size / 2.0
		for axis in 3:
			var a: Vector3 = basis[axis] * half[axis]
			var b: Vector3 = basis[(axis + 1) % 3] * half[(axis + 1) % 3]
			var c: Vector3 = basis[(axis + 2) % 3] * half[(axis + 2) % 3]
			quad(center + a - b - c, center + a + b - c, center + a + b + c, center + a - b + c, color)
			quad(center - a - c - b, center - a + c - b, center - a + c + b, center - a - c + b, color)

	## Vierkant-Strebe von from nach to.
	func strut(from: Vector3, to: Vector3, thickness: float, color: Color) -> void:
		var axis := to - from
		var length := axis.length()
		if length < 0.001:
			return
		var y := axis / length
		var ref := Vector3.RIGHT if absf(y.y) > 0.9 else Vector3.UP
		var x := y.cross(ref).normalized()
		var z := x.cross(y)
		box((from + to) / 2.0, Vector3(thickness, length, thickness), color, Basis(x, y, z))

	## Pultdach-Keil (ein Zahn des Sheddachs): Grundfläche x0..x1 / z0..z1 auf Höhe y, senkrechte Fensterwand bei x1,
	## die Schräge fällt nach x0 ab. Ohne Boden (liegt auf dem Dach).
	func wedge(x0: float, x1: float, z0: float, z1: float, y: float, rise: float, slope_color: Color, wall_color: Color) -> void:
		var a0 := Vector3(x0, y, z0)
		var a1 := Vector3(x0, y, z1)
		var b0 := Vector3(x1, y, z0)
		var b1 := Vector3(x1, y, z1)
		var c0 := Vector3(x1, y + rise, z0)
		var c1 := Vector3(x1, y + rise, z1)
		quad(b1, b0, c0, c1, wall_color)      # Fensterwand (+X)
		quad(a0, a1, c1, c0, slope_color)     # Schräge
		tri(a1, b1, c1, wall_color)           # Giebel +Z
		tri(b0, a0, c0, wall_color)           # Giebel -Z

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var half := lot / 2.0
	var mats := _materials()

	# --- Kern: begehbare Halle hinten links (-X/-Z), Tür nach +X ---
	var core_base := center + Vector3(-half + CORE_SIZE.x / 2.0, 0.0, -half + CORE_SIZE.z / 2.0)
	# Blech der Halle: Rost als Fläche (Schwelle 0,62 – 0,57 war unter Feuerlicht zu dominant), Eigenleuchten 0,35,
	# damit die Schattenseite Sicken, Stöße und Sockel überhaupt zeigt; body_height für den Rost unter der Dachkante
	var core := LandmarkKit.solid_box(parent, "HideoutCore", core_base, CORE_SIZE,
		_sheet_material(ctx, RUST, center.y, {"dirt_height": 0.8, "rib_period": 0.4, "rust_threshold": 0.62,
			"patch_color": SHEET_TEAL, "self_glow": 0.35, "body_height": CORE_SIZE.y}))
	LandmarkKit.make_enterable(ctx, core, CORE_SIZE, Vector3.RIGHT, PURPLE, true, ROOF)
	LandmarkKit.mark_radar(core, RADAR_AT, RADAR_YAW)

	# Alles, was am Kern hängt, wird mit ihm durchsichtig (Kinder des Kerns): drei Sammel-Meshes
	var scrap := Soup.new()   # beleuchtetes Blech, Holz, Stahl
	var paint := Soup.new()   # leuchtende Farbe und Fenster (deckend, unbeleuchtet)
	var glow := Soup.new()    # Neonröhren (additiv, ohne Umrisslinie)
	_build_roof(ctx, core, scrap, paint)
	_build_walls(ctx, buildings, core, scrap, paint, glow)
	var tower := _build_tower(ctx, core, mats)
	LandmarkKit.deco(core, scrap.mesh(), mats["scrap"], Vector3.ZERO).name = "HideoutScrap"
	LandmarkKit.deco(core, paint.mesh(), mats["paint"], Vector3.ZERO, false).name = "HideoutPaint"
	LandmarkKit.deco(core, glow.mesh(), mats["glow"], Vector3.ZERO, false).name = "HideoutNeon"

	# --- Hof: Feuer, Barrikaden, Wrack, Unterstand, Lichterketten (Koordinaten relativ zur Grundstücksmitte) ---
	var yard := LandmarkKit.group(parent, "HideoutYard", center)
	var yard_scrap := Soup.new()
	var yard_paint := Soup.new()
	var bulbs := Soup.new()
	var poles := _build_yard(ctx, buildings, parent, yard, center, half, yard_scrap, yard_paint)
	# Lichterketten: vom Turm strahlenförmig zu den Pfählen, dann reihum am Hofrand und zurück zur Halle
	var tower_hook: Vector3 = core.position + tower.transform * Vector3(0.0, 9.0, 0.0) - center
	var eave_corner := Vector3(-half + CORE_SIZE.x + 0.1, 8.25, -half + CORE_SIZE.z + 0.1)
	var back_corner := Vector3(-half + CORE_SIZE.x + 0.1, 8.2, -half + 0.3)
	var rng: RandomNumberGenerator = ctx.rng
	_string_lights(rng, bulbs, yard_scrap, tower_hook, poles[0], 2.2)
	_string_lights(rng, bulbs, yard_scrap, tower_hook, eave_corner, 1.4)
	_string_lights(rng, bulbs, yard_scrap, tower_hook, poles[2], 1.2)
	_string_lights(rng, bulbs, yard_scrap, poles[2], poles[1], 0.9)
	_string_lights(rng, bulbs, yard_scrap, poles[1], poles[0], 1.0)
	_string_lights(rng, bulbs, yard_scrap, poles[0], poles[3], 0.8)
	_string_lights(rng, bulbs, yard_scrap, poles[3], eave_corner, 0.6)
	_string_lights(rng, bulbs, yard_scrap, poles[3], poles[4], 1.1)
	_string_lights(rng, bulbs, yard_scrap, poles[4], back_corner, 0.7)
	# ... und über das Sheddach: die Birnen zeichnen den Sägezahn am Giebel und die Firste nach
	var core_offset: Vector3 = core.position - center
	for k in 3:
		var eave := core_offset + Vector3(SHED_X0 + k * TOOTH_RUN + 0.15, ROOF_Y + 0.5, SHED_Z1 + 0.12)
		var ridge := core_offset + Vector3(SHED_X0 + (k + 1) * TOOTH_RUN, ROOF_Y + TOOTH_RISE + 0.5, SHED_Z1 + 0.12)
		_string_lights(rng, bulbs, yard_scrap, eave, ridge, 0.0)
		_string_lights(rng, bulbs, yard_scrap, ridge, ridge + Vector3(0.0, 0.0, SHED_Z0 - SHED_Z1), 0.15)
	LandmarkKit.deco(yard, yard_scrap.mesh(), mats["scrap"], Vector3.ZERO).name = "HideoutYardScrap"
	LandmarkKit.deco(yard, yard_paint.mesh(), mats["paint"], Vector3.ZERO, false).name = "HideoutYardPaint"
	LandmarkKit.deco(yard, bulbs.mesh(), mats["glow"], Vector3.ZERO, false).name = "HideoutBulbs"

	return {"hq_body": core, "label_height": CORE_SIZE.y + BEACON_Y + 2.0}


## Eigene Materialien für die Sammel-Meshes (Farbe kommt aus den Ecken): beleuchteter Schrott, deckende Leuchtfarbe,
## additive Neonröhren. Additives zeichnet der Renderer nach dem Umriss-Shader – dünne Röhren und kleine Birnen
## würden sonst ganz zur schwarzen Linie.
static func _materials() -> Dictionary:
	var scrap := StandardMaterial3D.new()
	scrap.vertex_color_use_as_albedo = true
	scrap.vertex_color_is_srgb = true
	scrap.roughness = 0.85
	scrap.metallic = 0.15
	if Config.TOON_SHADING:
		scrap.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		scrap.specular_mode = BaseMaterial3D.SPECULAR_TOON
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.albedo_color = Color(1.8, 1.8, 1.8)  # > 1 -> Glow
	# Additive Röhren und Birnen: shaders/bulb_string.gdshader – unshaded, blend_add, ohne Tiefenschreiben wie das
	# StandardMaterial zuvor (Helligkeit 1,3 lebt dort linearisiert als brightness 1,82 weiter). EIN Material für
	# HideoutNeon, HideoutTowerNeon und HideoutBulbs; Birnen erkennt der Shader an COLOR.a < 0,75 (_string_lights).
	var glow := ShaderMaterial.new()
	glow.shader = BULB_SHADER
	return {"scrap": scrap, "paint": paint, "glow": glow}


## Eigenes Leuchtmaterial für die wenigen runden Leuchtteile (Glut, Tankring, Leuchtfeuer, Funzel) – je Farbe einmal
## angelegt und von allen gleichen Teilen geteilt.
static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Wellblech (shaders/corrugated_metal.gdshader) für Kern und Container: je Aufruf ein EIGENES ShaderMaterial (drei
## Stück; der make()-Cache bleibt unberührt). ground_y = Welt-y der Unterkante des Körpers – center liegt auf
## Gehweghöhe, nicht auf 0 –, daran hängen Schmutzsockel (dirt_height) und die waagerechten Blechstöße.
## params = weitere Uniforms des Shaders je Körper (Name -> Wert): dirt_height, rib_period, rust_threshold (ab diesem
## Rauschwert Rost, kleiner = mehr), rust_scale/rust_opacity/rust_color (Fleckgröße, Deckkraft, Ton), patch_share/
## patch_color (Ersatzbleche), self_glow, body_height (Rost unter der Dachkante). Rostton-Vorgabe RUST_LIGHT.
## Nässe: solange die Materialbibliothek keine Wetter-Registry hat, bleibt der Uniform-Vorgabewert (0,6, regnerische
## Nacht); mit register_weather zieht weather.gd wetness/rain_ripples nach.
static func _sheet_material(ctx, color: Color, ground_y: float, params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHEET_SHADER
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("rust_color", RUST_LIGHT)
	mat.set_shader_parameter("ground_y", ground_y)
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	if ctx.materials.has_method("register_weather"):
		ctx.materials.register_weather(mat)
	return mat


# ==============================================================================
#  DACH
# ==============================================================================

## Sheddach mit Fensterbändern, eingestürzter Zahn, Flachdach-Streifen mit Wassertank und Ofenrohr.
static func _build_roof(ctx, core: StaticBody3D, scrap: Soup, paint: Soup) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var slope_colors: Array[Color] = [RUST_LIGHT, SHEET_GREY, Color(0.3, 0.17, 0.1)]
	var angle := atan2(TOOTH_RISE, TOOTH_RUN)
	var slope_basis := Basis(Vector3.BACK, angle)
	var slope_normal := Vector3(-sin(angle), cos(angle), 0.0)
	for k in 3:
		var x0 := SHED_X0 + k * TOOTH_RUN
		var x1 := x0 + TOOTH_RUN + (0.15 if k == 2 else 0.0)
		var z1 := COLLAPSE_Z if k == 1 else SHED_Z1
		scrap.wedge(x0, x1, SHED_Z0, z1, ROOF_Y, TOOTH_RISE, slope_colors[k], RUST_DARK)
		# Wellblech: Rippen die Schräge hinauf (abwechselnd etwas heller/dunkler als die Dachhaut)
		var rib_z := SHED_Z0 + 0.35
		var rib_index := 0
		while rib_z < z1 - 0.2:
			var rib_color := slope_colors[k].lightened(0.12) if rib_index % 2 == 0 else slope_colors[k].darkened(0.3)
			scrap.box(Vector3(x0 + 0.5 * TOOTH_RUN, ROOF_Y + 0.5 * TOOTH_RISE, rib_z) + slope_normal * 0.015,
				Vector3(Vector2(TOOTH_RUN, TOOTH_RISE).length() - 0.1, 0.05, 0.24), rib_color, slope_basis)
			rib_z += 0.72
			rib_index += 1
		# Flickenbleche auf der Schräge, eines rutscht über die Traufe
		for i in 3:
			var s := rng.randf_range(0.2, 0.75) if i > 0 else 0.12
			var patch := Vector3(rng.randf_range(1.2, 2.0), 0.1 + 0.015 * i, rng.randf_range(1.6, 3.2))
			var patch_z := rng.randf_range(SHED_Z0 + 1.8, z1 - 1.8)
			scrap.box(Vector3(x0 + s * TOOTH_RUN, ROOF_Y + s * TOOTH_RISE, patch_z) + slope_normal * 0.04, patch,
				SHEET_COLORS[rng.randi() % SHEET_COLORS.size()], slope_basis * Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)))
		# Fensterband in der senkrechten Wand: dunkler Rahmen, Scheiben leuchten, fehlen oder sind vernagelt
		var band_z := (SHED_Z0 + z1) / 2.0
		scrap.box(Vector3(x1 + 0.03, ROOF_Y + 1.15, band_z), Vector3(0.06, 1.5, z1 - SHED_Z0 - 0.7), SOOT)
		var pane_z := SHED_Z0 + 0.6
		while pane_z + 1.5 < z1 - 0.3:
			var roll := rng.randf()
			if roll < 0.68:
				paint.box(Vector3(x1 + 0.07, ROOF_Y + 1.15, pane_z + 0.75), Vector3(0.04, 1.2, 1.5), WINDOW_COLORS[rng.randi() % WINDOW_COLORS.size()])
				scrap.box(Vector3(x1 + 0.1, ROOF_Y + 1.15, pane_z + 0.75), Vector3(0.05, 1.2, 0.1), SOOT)
				scrap.box(Vector3(x1 + 0.1, ROOF_Y + 1.25, pane_z + 0.75), Vector3(0.05, 0.1, 1.5), SOOT)
			elif roll < 0.85:
				scrap.box(Vector3(x1 + 0.09, ROOF_Y + 1.15, pane_z + 0.75), Vector3(0.06, 0.3, 1.9), WOOD, Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)))
			pane_z += 1.9
	# Sprühkreuz auf dem vordersten Dach, von oben gut zu sehen
	for turn: float in [0.7, -0.7]:
		paint.box(Vector3(SHED_X0 + 2.5 * TOOTH_RUN, ROOF_Y + 0.5 * TOOTH_RISE, -2.6) + slope_normal * 0.12, Vector3(2.8, 0.04, 0.3), PINK.darkened(0.2),
			slope_basis * Basis(Vector3.UP, turn))

	# --- eingestürzter Zahn (k = 1, z von COLLAPSE_Z bis zur +Z-Wand): Sparren, First, Pfosten, lose Bleche ---
	var cx0 := SHED_X0 + TOOTH_RUN
	var cx1 := cx0 + TOOTH_RUN
	var ridge := ROOF_Y + TOOTH_RISE
	for z: float in [0.5, 1.9, 3.3, 4.7, 6.05]:
		if is_equal_approx(z, 3.3):
			# gebrochener Sparren: unteres Stück liegt noch, das obere hängt am First
			scrap.strut(Vector3(cx0, ROOF_Y + 0.08, z), Vector3(cx0 + 1.5, ROOF_Y + 0.9, z), 0.16, WOOD)
			scrap.strut(Vector3(cx1, ridge, z), Vector3(cx1 - 0.9, ROOF_Y + 0.5, z + 0.3), 0.16, WOOD)
		else:
			scrap.strut(Vector3(cx0, ROOF_Y + 0.08, z), Vector3(cx1, ridge, z), 0.16, WOOD)
	scrap.strut(Vector3(cx1, ridge, COLLAPSE_Z), Vector3(cx1, ridge, SHED_Z1), 0.2, RUST_DARK)
	scrap.strut(Vector3(cx0 + 1.75, ROOF_Y + 1.18, COLLAPSE_Z), Vector3(cx0 + 1.75, ROOF_Y + 1.18, 4.9), 0.12, RUST_DARK)
	for z: float in [0.5, 3.3, 6.05]:
		scrap.strut(Vector3(cx1, ROOF_Y, z), Vector3(cx1, ridge, z), 0.18, RUST_DARK)
	# Rest der Dachhaut oben am First, ein Blech ist ins Loch gefallen, eines hängt über die +Z-Wand
	scrap.box(Vector3(cx0 + 0.78 * TOOTH_RUN, ROOF_Y + 0.78 * TOOTH_RISE, 4.6) + slope_normal * 0.1, Vector3(1.7, 0.06, 2.9), RUST_LIGHT, slope_basis)
	scrap.box(Vector3(cx0 + 1.5, ROOF_Y + 0.5, 2.0), Vector3(2.5, 0.06, 1.9), SHEET_GREY, Basis.from_euler(Vector3(0.25, 0.4, -0.3)))
	scrap.box(Vector3(cx0 + 1.1, ROOF_Y - 0.5, 6.27), Vector3(1.7, 1.5, 0.06), SHEET_TEAL, Basis.from_euler(Vector3(-0.08, 0.0, 0.12)))
	# Schein aus dem Inneren
	paint.box(Vector3(cx0 + 1.75, ROOF_Y + 0.03, (COLLAPSE_Z + 6.0) / 2.0), Vector3(3.4, 0.04, 6.0 - COLLAPSE_Z - 0.2), Color(0.3, 0.08, 0.4))
	paint.box(Vector3(cx0 + 2.2, ROOF_Y + 0.06, 3.6), Vector3(1.6, 0.04, 2.2), Color(0.45, 0.14, 0.62))
	for junk: Vector3 in [Vector3(0.7, 0.0, 0.6), Vector3(2.7, 0.0, 1.2), Vector3(1.0, 0.0, 4.6), Vector3(2.9, 0.0, 5.2)]:
		scrap.box(Vector3(cx0, ROOF_Y + 0.3, 0.0) + junk, Vector3(rng.randf_range(0.7, 1.2), 0.6, rng.randf_range(0.7, 1.3)), SOOT,
			Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)))
	LandmarkKit.omni(core, PURPLE, 3.0, 9.0, Vector3(cx0 + 1.75, ROOF_Y + 1.3, 2.8))

	# --- Flachdach-Streifen: Brüstungsreste, Wassertank auf Stelzen ---
	scrap.box(Vector3(-6.0, ROOF_Y + 0.3, 5.87), Vector3(2.0, 0.6, 0.25), RUST_DARK)
	scrap.box(Vector3(-3.95, ROOF_Y + 0.2, 5.87), Vector3(0.9, 0.4, 0.25), RUST_DARK)
	scrap.box(Vector3(-6.87, ROOF_Y + 0.3, 0.0), Vector3(0.25, 0.6, 11.9), RUST_DARK)
	var tank := TANK_POS
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			scrap.strut(tank + Vector3(sx * 0.95, 0.0, sz * 0.95), tank + Vector3(sx * 0.8, 1.1, sz * 0.8), 0.16, RUST_DARK)
		scrap.strut(tank + Vector3(sx * 0.95, 0.05, -0.95), tank + Vector3(sx * 0.8, 1.05, 0.8), 0.1, RUST_DARK)
	var tank_mat: Material = ctx.materials.make(Color(0.17, 0.24, 0.24), 0.7, 0.4)
	LandmarkKit.deco(core, MeshFactory.cylinder(1.3, 2.0), tank_mat, tank + Vector3(0.0, 2.1, 0.0))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.08
	cone.bottom_radius = 1.45
	cone.height = 0.7
	cone.radial_segments = 16
	cone.rings = 1
	LandmarkKit.deco(core, cone, ctx.materials.make(RUST_LIGHT, 0.85, 0.3), tank + Vector3(0.0, 3.45, 0.0))
	LandmarkKit.deco(core, MeshFactory.cylinder(1.34, 0.22), _emissive(PINK, 2.5), tank + Vector3(0.0, 1.8, 0.0), false)

	# --- Ofenrohr mit Rauch auf dem hintersten Zahn ---
	var pipe := Vector3(-1.7, ROOF_Y + 2.3, -3.2)
	LandmarkKit.deco(core, MeshFactory.cylinder(0.2, 3.2), ctx.materials.metal, pipe)
	LandmarkKit.deco(core, MeshFactory.cylinder(0.34, 0.12), ctx.materials.metal, pipe + Vector3(0.0, 1.75, 0.0))
	_smoke(ctx, core, pipe + Vector3(0.0, 1.9, 0.0))


# ==============================================================================
#  WÄNDE
# ==============================================================================

## Quader flach an einer der beiden sichtbaren Wände. u = Position entlang der Wand (z an der +X-Wand, x an der
## +Z-Wand), y = Höhe (lokal), out = Abstand der Außenfläche von der Wand, roll = Drehung um die Wandnormale.
static func _wall_box(soup: Soup, normal: Vector3, u: float, y: float, width: float, height: float, out: float, color: Color, roll := 0.0) -> void:
	if normal.x > 0.0:
		soup.box(Vector3(CORE_SIZE.x / 2.0 + out / 2.0, y, u), Vector3(out, height, width), color, Basis(Vector3.RIGHT, roll))
	else:
		soup.box(Vector3(u, y, CORE_SIZE.z / 2.0 + out / 2.0), Vector3(width, height, out), color, Basis(Vector3.BACK, roll))


## Vernageltes Fenster: dunkle Öffnung, durch die Ritzen dringt Licht, schräge Bretter davor.
static func _boarded_window(rng: RandomNumberGenerator, scrap: Soup, paint: Soup, normal: Vector3, u: float, y: float, width: float,
		height: float, lit: bool) -> void:
	_wall_box(scrap, normal, u, y, width + 0.2, height + 0.2, 0.05, SOOT)
	if lit:
		_wall_box(paint, normal, u, y, width - 0.1, height - 0.1, 0.08, WINDOW_COLORS[rng.randi() % WINDOW_COLORS.size()])
	for i in 3:
		var offset := (float(i) - 1.0) * height * 0.32
		_wall_box(scrap, normal, u + rng.randf_range(-0.1, 0.1), y + offset, width + 0.5, 0.2, 0.13, WOOD, rng.randf_range(-0.22, 0.22))


## Flickenbleche, Stützen, vernagelte Fenster, Graffiti an den Wänden +X (Türseite) und +Z (Hofseite).
static func _build_walls(ctx, buildings, core: StaticBody3D, scrap: Soup, paint: Soup, glow: Soup) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var half_x := CORE_SIZE.x / 2.0
	var half_z := CORE_SIZE.z / 2.0
	# Stützen unter jedem Zahn und an den Ecken, dunkler Schmutzsockel
	for x: float in [-half_x + 0.15, SHED_X0, SHED_X0 + TOOTH_RUN, SHED_X0 + 2.0 * TOOTH_RUN, half_x - 0.15]:
		_wall_box(scrap, Vector3.BACK, x, 0.0, 0.3, CORE_SIZE.y, 0.14, RUST_DARK)
	for z: float in [-half_z + 0.15, -2.6, 2.6, half_z - 0.15]:
		_wall_box(scrap, Vector3.RIGHT, z, 0.0, 0.3, CORE_SIZE.y, 0.14, RUST_DARK)
	_wall_box(scrap, Vector3.BACK, 0.0, -2.6, CORE_SIZE.x, 0.8, 0.03, RUST_DARK)
	# Flickenbleche (jede Lage etwas dicker als die vorige -> kein Flimmern, wo sie sich überlappen)
	for i in 7:
		var width := rng.randf_range(1.6, 3.2)
		var height := rng.randf_range(1.2, 2.4)
		_wall_box(scrap, Vector3.BACK, rng.randf_range(-half_x + 1.8, half_x - 1.8), rng.randf_range(-1.6, 1.7), width, height, 0.04 + 0.012 * i,
			SHEET_COLORS[rng.randi() % SHEET_COLORS.size()], rng.randf_range(-0.05, 0.05))
	for i in 6:
		var width := rng.randf_range(1.4, 2.6)
		var height := rng.randf_range(1.2, 2.2)
		var z := rng.randf_range(2.0, half_z - 1.5) * (1.0 if i % 2 == 0 else -1.0)  # nicht über der Tür
		_wall_box(scrap, Vector3.RIGHT, z, rng.randf_range(-1.6, 1.8), width, height, 0.04 + 0.012 * i,
			SHEET_COLORS[rng.randi() % SHEET_COLORS.size()], rng.randf_range(-0.05, 0.05))

	# Fenster: hoch sitzende Hallenfenster zur Hofseite, ein großes neben der Tür
	var lit_flags: Array[bool] = [true, false, true, true]
	var window_x: Array[float] = [-5.6, -2.3, 1.5, 5.2]
	for i in 4:
		_boarded_window(rng, scrap, paint, Vector3.BACK, window_x[i], 2.15, 1.5, 0.9, lit_flags[i])
	_boarded_window(rng, scrap, paint, Vector3.RIGHT, 4.9, 1.9, 1.4, 1.0, true)

	# Graffiti: Schriftzüge (höchstens vier Label3D) ...
	_graffiti(buildings, core, "UNGUIDED", Color(0.62, 0.16, 0.8), Vector3(1.75, 0.45, half_z + 0.2), 0.0, 0.05, 8.6, 128)
	_graffiti(buildings, core, "NO GODS", Color(0.12, 0.8, 0.2), Vector3(half_x + 0.2, 1.35, 0.7), PI / 2.0, -0.04, 5.3, 96)
	_graffiti(buildings, core, "無法", Color(0.85, 0.12, 0.5), Vector3(half_x + 0.2, -1.0, 4.1), PI / 2.0, 0.07, 3.6, 96)
	# ... und Farbstriche: Unterstreichungen, Tropfnasen, Krone, Pfeil zur Ecke mit der Tür
	_wall_box(paint, Vector3.BACK, 1.9, -0.85, 8.4, 0.2, 0.17, PINK, -0.035)
	_wall_box(paint, Vector3.BACK, 3.0, -1.2, 5.0, 0.13, 0.17, PINK, -0.02)
	for x: float in [-1.9, -0.3, 1.1, 3.9, 4.6]:
		var drip := rng.randf_range(0.4, 1.3)
		_wall_box(paint, Vector3.BACK, x, -0.95 - drip / 2.0, 0.1, drip, 0.17, PINK)
	for i in 3:
		_wall_box(paint, Vector3.BACK, -5.9 + i * 0.55, 0.75, 0.14, 0.9, 0.17, ACID, 0.45 - i * 0.45)
	_wall_box(paint, Vector3.BACK, 5.3, -2.0, 2.0, 0.16, 0.17, ACID)
	_wall_box(paint, Vector3.BACK, 6.0, -1.78, 0.7, 0.16, 0.17, ACID, -0.7)
	_wall_box(paint, Vector3.BACK, 6.0, -2.22, 0.7, 0.16, 0.17, ACID, 0.7)
	_wall_box(paint, Vector3.RIGHT, 0.7, 0.45, 5.4, 0.16, 0.17, ACID, 0.03)
	for z: float in [3.2, 4.4, 5.1]:
		var drip := rng.randf_range(0.3, 0.9)
		_wall_box(paint, Vector3.RIGHT, z, -2.0 - drip / 2.0, 0.1, drip, 0.17, PINK)
	for turn: float in [0.8, -0.8]:
		_wall_box(paint, Vector3.RIGHT, 2.3, -1.9, 1.1, 0.14, 0.17, PURPLE, turn)

	# Torbogen aus Neonröhren um die Tür (außerhalb des Türrahmens aus dem Baukasten)
	var arch_x := half_x + 0.12
	for side: float in [-1.0, 1.0]:
		glow.strut(Vector3(arch_x, -CORE_SIZE.y / 2.0, side * 1.6), Vector3(arch_x, 0.12, side * 1.6), 0.12, PURPLE)
	glow.strut(Vector3(arch_x, 0.12, -1.66), Vector3(arch_x, 0.12, 1.66), 0.12, PURPLE)

	# Flutlicht über der Tür: taucht Tor, Schriftzug und Vorplatz in Natriumgelb
	scrap.strut(Vector3(half_x, 2.6, -5.3), Vector3(half_x + 0.7, 2.8, -5.3), 0.1, RUST_DARK)
	scrap.box(Vector3(half_x + 0.75, 2.75, -5.3), Vector3(0.4, 0.3, 0.5), SHEET_GREY)
	paint.box(Vector3(half_x + 0.75, 2.58, -5.3), Vector3(0.3, 0.05, 0.4), Color(1.0, 0.8, 0.45))
	LandmarkKit.spot(core, Color(1.0, 0.72, 0.38), 6.0, 13.0, 42.0, Vector3(half_x + 0.75, 2.5, -5.3), Vector3(0.2, -1.0, 0.75), 1.0)


## Gesprühter Schriftzug flach an der Wand: width = Breite in Metern, yaw dreht zur Wand, roll kippt ihn leicht.
static func _graffiti(buildings, core: Node3D, text: String, color: Color, pos: Vector3, yaw: float, roll: float, width: float,
		font_size: int) -> void:
	var em := 0.0
	for i in text.length():
		em += 1.0 if text.unicode_at(i) >= 0x2E80 else 0.6
	var label: Label3D = buildings.ads.neon_label(text, font_size, width / (em * font_size), 14, color)
	label.position = pos
	label.rotation = Vector3(0.0, yaw, roll)
	core.add_child(label)


# ==============================================================================
#  TURM
# ==============================================================================

## Schrott-Funkturm auf dem Flachdach: Gittermast, zwei Plattformen, Gang-Zeichen aus Neonröhren, Antennen,
## Leuchtfeuer und ein Suchscheinwerfer in den Hof. Liefert den Turm-Knoten (für die Aufhängung der Lichterketten).
static func _build_tower(ctx, core: StaticBody3D, mats: Dictionary) -> Node3D:
	var tower := LandmarkKit.group(core, "HideoutTower", TOWER_POS)
	tower.rotation = Vector3(-0.03, 0.0, 0.045)  # steht schief
	var steel := Soup.new()
	var tubes := Soup.new()
	var levels: Array[float] = [0.0, 2.6, 5.0, 7.2, 9.0, TOWER_HEIGHT]
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]
	for corner in corners:
		steel.strut(_tower_point(corner, 0.0), _tower_point(corner, TOWER_HEIGHT), 0.26, Color(0.34, 0.2, 0.13))
	for i in range(1, levels.size()):
		for j in 4:
			var a: Vector2 = corners[j]
			var b: Vector2 = corners[(j + 1) % 4]
			steel.strut(_tower_point(a, levels[i]), _tower_point(b, levels[i]), 0.14, RUST_LIGHT)
			if (i + j) % 2 == 0:
				steel.strut(_tower_point(a, levels[i - 1]), _tower_point(b, levels[i]), 0.11, SHEET_GREY)
			else:
				steel.strut(_tower_point(b, levels[i - 1]), _tower_point(a, levels[i]), 0.11, SHEET_GREY)
	# Plattformen aus Bohlen und Blech, Geländerreste
	var deck := _tower_width(5.0) + 0.45
	steel.box(Vector3(0.0, 5.06, 0.0), Vector3(deck * 2.0, 0.12, deck * 2.0), WOOD)
	for side: float in [-1.0, 1.0]:
		steel.strut(Vector3(deck, 5.1, side * deck), Vector3(deck, 6.0, side * deck), 0.08, RUST_DARK)
	steel.strut(Vector3(deck, 6.0, -deck), Vector3(deck, 6.0, deck), 0.08, RUST_DARK)
	steel.box(Vector3(0.0, TOWER_HEIGHT + 0.06, 0.0), Vector3(1.5, 0.12, 1.5), SHEET_GREY)
	# Mast, Yagi-Antenne, Peitschenantenne
	steel.strut(Vector3(0.0, TOWER_HEIGHT, 0.0), Vector3(0.0, BEACON_Y - 0.2, 0.0), 0.14, RUST_DARK)
	steel.strut(Vector3(-0.3, 12.1, -0.1), Vector3(1.9, 12.4, 0.7), 0.08, SHEET_GREY)
	for t: float in [0.2, 0.45, 0.7, 0.95]:
		var at := Vector3(-0.3, 12.1, -0.1).lerp(Vector3(1.9, 12.4, 0.7), t)
		steel.strut(at + Vector3(0.25, 0.0, -0.7), at - Vector3(0.25, 0.0, -0.7), 0.06, SHEET_GREY)
	steel.strut(Vector3(0.4, TOWER_HEIGHT, -0.4), Vector3(0.9, 14.6, -0.8), 0.06, SHEET_GREY)

	# Gang-Zeichen: Blechtafel zur Kamera (Diagonale +X/+Z), darauf ein „U" aus Röhren mit giftgrünem Querstrich
	var sign_xform := Transform3D(Basis(Vector3.UP, PI / 4.0) * Basis(Vector3.BACK, 0.06), Vector3(1.1, 7.5, 1.1))
	steel.strut(Vector3(0.5, 8.4, 0.5), Vector3(1.0, 8.5, 1.0), 0.1, RUST_DARK)
	steel.strut(Vector3(0.6, 6.3, 0.6), Vector3(1.0, 6.3, 1.0), 0.1, RUST_DARK)
	steel.xform = sign_xform
	steel.box(Vector3(0.0, 0.0, 0.0), Vector3(3.8, 3.4, 0.08), Color(0.07, 0.055, 0.08))
	steel.box(Vector3(-1.5, 1.35, 0.03), Vector3(1.2, 1.0, 0.08), SHEET_TEAL, Basis(Vector3.BACK, 0.1))
	steel.box(Vector3(1.55, -1.45, 0.03), Vector3(1.0, 0.8, 0.08), RUST_LIGHT, Basis(Vector3.BACK, -0.15))
	steel.xform = Transform3D.IDENTITY
	tubes.xform = sign_xform
	var u_shape: Array[Vector2] = [Vector2(-0.75, 1.0), Vector2(-0.75, -0.35), Vector2(-0.35, -0.9), Vector2(0.35, -0.9),
		Vector2(0.75, -0.35), Vector2(0.75, 1.0)]
	for i in range(1, u_shape.size()):
		tubes.strut(Vector3(u_shape[i - 1].x, u_shape[i - 1].y, 0.13) * 1.25, Vector3(u_shape[i].x, u_shape[i].y, 0.13) * 1.25, 0.28, PINK)
	tubes.strut(Vector3(-1.7, -1.35, 0.22), Vector3(1.7, 1.35, 0.22), 0.22, ACID)
	tubes.xform = Transform3D.IDENTITY
	# Neonröhren an den Beinen zur Kamera hin und im Zickzack über die oberen Felder
	var out := Vector3(0.14, 0.0, 0.14)
	tubes.strut(_tower_point(corners[0], 0.3) + out, _tower_point(corners[0], 5.0) + out, 0.13, PURPLE)
	tubes.strut(_tower_point(corners[0], 9.0) + out, _tower_point(corners[0], TOWER_HEIGHT) + out, 0.13, PURPLE)
	tubes.strut(_tower_point(corners[1], 2.6) + Vector3(0.14, 0.0, -0.14), _tower_point(corners[1], 9.0) + Vector3(0.14, 0.0, -0.14), 0.13, PURPLE)
	tubes.strut(_tower_point(corners[3], 0.3) + Vector3(-0.14, 0.0, 0.14), _tower_point(corners[3], 7.2) + Vector3(-0.14, 0.0, 0.14), 0.13, PURPLE)
	tubes.strut(Vector3(0.0, TOWER_HEIGHT + 0.3, 0.0) + out, Vector3(0.0, BEACON_Y - 0.5, 0.0) + out, 0.12, PINK)

	# Baulampe an einem Ausleger über dem Dach (das Licht dazu folgt unten)
	var work_lamp := Vector3(3.3, 4.7, -2.9)
	steel.strut(Vector3(0.8, 5.0, -0.6), work_lamp + Vector3(0.0, 0.25, 0.0), 0.1, RUST_DARK)
	steel.strut(Vector3(0.5, 7.2, -0.2), work_lamp + Vector3(0.0, 0.25, 0.0), 0.05, SOOT)
	steel.box(work_lamp + Vector3(0.0, 0.12, 0.0), Vector3(0.5, 0.2, 0.5), SHEET_GREY)
	tubes.box(work_lamp - Vector3(0.0, 0.05, 0.0), Vector3(0.3, 0.12, 0.3), Color(0.8, 0.55, 0.3))

	# Leuchtfeuer-Schein: additiver Doppelkegel um die Lampe
	var top := Vector3(0.0, BEACON_Y + 0.85, 0.0)
	var bottom := Vector3(0.0, BEACON_Y - 0.85, 0.0)
	for i in 4:
		var e0 := Vector3(cos(i * PI / 2.0), 0.0, sin(i * PI / 2.0)) * 0.55 + Vector3(0.0, BEACON_Y, 0.0)
		var e1 := Vector3(cos((i + 1) * PI / 2.0), 0.0, sin((i + 1) * PI / 2.0)) * 0.55 + Vector3(0.0, BEACON_Y, 0.0)
		tubes.tri(e1, e0, top, PURPLE)
		tubes.tri(e0, e1, bottom, PURPLE)

	LandmarkKit.deco(tower, steel.mesh(), mats["scrap"], Vector3.ZERO).name = "HideoutTowerSteel"
	LandmarkKit.deco(tower, tubes.mesh(), mats["glow"], Vector3.ZERO, false).name = "HideoutTowerNeon"

	# Die Schüssel am Turm ist weg: Das echte Radar der Zentrale (hq_radar.gd) steht auf dem Flachdach (RADAR_AT).
	# Leuchtfeuer: glimmt dauernd, blitzt alle zwei Sekunden groß auf
	LandmarkKit.deco(tower, MeshFactory.sphere(0.34, 0.68), _emissive(PURPLE, 8.0), Vector3(0.0, BEACON_Y, 0.0), false)
	var flash := LandmarkKit.deco(tower, MeshFactory.sphere(0.7, 1.4), _emissive(PURPLE.lerp(Color.WHITE, 0.4), 10.0),
		Vector3(0.0, BEACON_Y, 0.0), false)
	var flash_light := LandmarkKit.omni(tower, PURPLE, 5.0, 14.0, Vector3(0.0, BEACON_Y, 0.0))
	ctx.lights.add_blink(flash, flash_light, 0.0)
	# Baulampe: taucht das Sheddach in warmes Licht, damit man Rost und Sägezahn auch nachts erkennt
	LandmarkKit.omni(tower, Color(1.0, 0.68, 0.38), 5.5, 16.0, work_lamp - Vector3(0.0, 0.3, 0.0))
	# Suchscheinwerfer von der oberen Plattform in den Hof
	var lamp_pos := Vector3(0.4, TOWER_HEIGHT - 0.4, 0.6)
	var aim := Vector3(2.2, -16.0, 8.4).normalized()
	LandmarkKit.spot(tower, Color(0.8, 0.6, 1.0), 12.0, 28.0, 17.0, lamp_pos, aim, 5.0)
	return tower


static func _tower_width(y: float) -> float:
	return lerpf(1.25, 0.38, y / TOWER_HEIGHT)


static func _tower_point(corner: Vector2, y: float) -> Vector3:
	var w := _tower_width(y)
	return Vector3(corner.x * w, y, corner.y * w)


# ==============================================================================
#  HOF
# ==============================================================================

## Baut den Hof und liefert die Spitzen der fünf Lichterketten-Pfähle (relativ zur Grundstücksmitte):
## [Ecke +X/+Z, Mitte +Z, Ecke -X/+Z, Mitte +X, Ecke +X/-Z].
static func _build_yard(ctx, buildings, parent: Node3D, yard: Node3D, center: Vector3, half: float, scrap: Soup, paint: Soup) -> Array[Vector3]:
	var rng: RandomNumberGenerator = ctx.rng
	var concrete: Material = ctx.materials.make(CONCRETE, 0.9, 0.0)
	var tyre_mat: Material = ctx.materials.make(Color(0.05, 0.05, 0.06), 0.9, 0.0)
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.22
	tyre.outer_radius = 0.5
	tyre.rings = 12
	tyre.ring_segments = 6
	var door_z := -half + CORE_SIZE.z / 2.0
	var wall_x := -half + CORE_SIZE.x

	# --- brennende Ölfässer: zwei flankieren die Tür, zwei wärmen den Hof ---
	var fire := _fire_resources()
	var barrel_spots: Array[Vector3] = [Vector3(wall_x + 1.0, 0.0, door_z + 2.7), Vector3(wall_x + 1.0, 0.0, door_z - 2.5),
		Vector3(1.2, 0.0, 5.4), Vector3(-4.2, 0.0, 5.5)]
	for i in barrel_spots.size():
		_fire_barrel(ctx, parent, center + barrel_spots[i], fire, float(i) * 1.7, i >= 2)

	# --- Barrikade A am +Z-Rand: Betonklötze, Kisten, angelehnte Bleche, Pfähle nach außen ---
	var a_pos := Vector3(-2.6, 0.0, half - 1.0)
	LandmarkKit.solid_box(parent, "HideoutBarricadeA", center + a_pos, Vector3(4.6, 1.1, 1.2), concrete)
	scrap.xform = Transform3D(Basis.IDENTITY, a_pos)
	scrap.box(Vector3(-1.4, 1.5, 0.05), Vector3(0.9, 0.8, 0.9), WOOD, Basis(Vector3.UP, 0.2))
	scrap.box(Vector3(0.2, 1.4, -0.05), Vector3(1.2, 0.6, 1.0), Color(0.26, 0.23, 0.12), Basis(Vector3.UP, -0.15))
	scrap.box(Vector3(1.65, 1.45, 0.1), Vector3(0.7, 0.7, 0.7), SHEET_TEAL, Basis(Vector3.UP, 0.5))
	scrap.box(Vector3(-0.6, 0.95, 0.85), Vector3(3.3, 2.0, 0.06), Color(0.1, 0.08, 0.09), Basis(Vector3.RIGHT, -0.3))
	scrap.box(Vector3(1.2, 0.7, 0.8), Vector3(1.5, 1.4, 0.06), SHEET_GREY, Basis(Vector3.UP, 0.08) * Basis(Vector3.RIGHT, -0.25))
	for x: float in [-2.0, -0.2, 1.9]:
		scrap.strut(Vector3(x, 0.2, 0.4), Vector3(x + 0.25, 2.1, 1.25), 0.12, WOOD)
	_tyre_stack(rng, yard, tyre, tyre_mat, a_pos + Vector3(2.75, 0.0, 0.1), 3)
	var keep_out: Label3D = buildings.ads.neon_label("KEEP OUT", 64, 0.0098, 8, Color(1.0, 0.25, 0.1))
	keep_out.position = a_pos + Vector3(-0.6, 1.05, 0.92)
	keep_out.rotation = Vector3(-0.3, 0.0, 0.04)
	yard.add_child(keep_out)

	# --- Barrikade D am +X-Rand ---
	var d_pos := Vector3(half - 1.0, 0.0, 4.7)
	LandmarkKit.solid_box(parent, "HideoutBarricadeD", center + d_pos, Vector3(1.3, 1.2, 5.0), concrete)
	scrap.xform = Transform3D(Basis.IDENTITY, d_pos)
	scrap.box(Vector3(0.0, 1.65, -1.5), Vector3(1.0, 0.9, 1.1), WOOD, Basis(Vector3.UP, -0.2))
	scrap.box(Vector3(0.05, 1.5, 0.3), Vector3(0.8, 0.6, 1.3), SHEET_TEAL, Basis(Vector3.UP, 0.1))
	scrap.box(Vector3(0.85, 0.85, -0.6), Vector3(0.06, 1.8, 2.0), RUST_LIGHT, Basis(Vector3.BACK, 0.28))
	scrap.box(Vector3(0.85, 0.7, 1.5), Vector3(0.06, 1.5, 1.6), RUST_DARK, Basis(Vector3.BACK, 0.22))
	for z: float in [-2.1, 0.4, 2.2]:
		scrap.strut(Vector3(0.4, 0.2, z), Vector3(1.3, 2.0, z + 0.2), 0.12, WOOD)
	for turn: float in [0.75, -0.75]:
		paint.xform = Transform3D(Basis.IDENTITY, d_pos)
		paint.box(Vector3(0.92, 0.95, -0.6), Vector3(0.05, 1.3, 0.16), PINK, Basis(Vector3.BACK, 0.28) * Basis(Vector3.RIGHT, turn))
	_tyre_stack(rng, yard, tyre, tyre_mat, d_pos + Vector3(-0.1, 1.2, 1.9), 2)

	# --- Ecke -X/+Z: Kistenstapel mit Reifen davor ---
	var c_pos := Vector3(-half + 1.0, 0.0, half - 1.4)
	LandmarkKit.solid_box(parent, "HideoutBarricadeC", center + c_pos, Vector3(1.6, 1.5, 2.4), ctx.materials.make(WOOD, 0.9, 0.0))
	scrap.xform = Transform3D(Basis.IDENTITY, c_pos)
	scrap.box(Vector3(0.1, 1.95, -0.4), Vector3(1.1, 0.9, 1.2), Color(0.26, 0.23, 0.12), Basis(Vector3.UP, 0.3))
	scrap.box(Vector3(-0.1, 1.8, 0.75), Vector3(0.8, 0.6, 0.8), SHEET_GREY, Basis(Vector3.UP, -0.2))
	scrap.box(Vector3(0.86, 0.75, 0.0), Vector3(0.06, 1.5, 0.2), RUST_DARK)
	_tyre_stack(rng, yard, tyre, tyre_mat, c_pos + Vector3(1.45, 0.0, 0.5), 4)
	_tyre_stack(rng, yard, tyre, tyre_mat, c_pos + Vector3(1.4, 0.0, -0.65), 2)

	# --- Zwei gestapelte Seecontainer schließen den Vorplatz nach -Z ab; der obere liegt verdreht und ragt über ---
	var box_size := Vector3(5.8, 2.6, 2.5)
	var red := Color(0.47, 0.17, 0.1)
	var teal := Color(0.13, 0.33, 0.35)
	var lower_pos := Vector3(wall_x + 0.1 + box_size.x / 2.0, 0.0, -half + 0.05 + box_size.z / 2.0)
	# Blech der Container: die Sicken müssen den Container ausmachen, nicht die Patina (Bildprüfung Runde 1: Rost und
	# Ersatzbleche lasen sich als Tarnfleck) – Rost nur als Akzent an Sockel und Dachkante (Schwelle 0,72, kleine
	# entsättigte Flecken zu 70 % Deckung), wenige Ersatzbleche
	var container_sheet := {"rib_period": 0.45, "rust_threshold": 0.72, "rust_scale": 0.45, "rust_opacity": 0.7,
		"rust_color": CONTAINER_RUST, "patch_share": 0.06, "tone_spread": 0.1, "body_height": box_size.y}
	LandmarkKit.solid_box(parent, "HideoutContainerA", center + lower_pos, box_size,
		_sheet_material(ctx, red, center.y, container_sheet.merged({"dirt_height": 0.8, "patch_color": SHEET_TEAL})))
	scrap.xform = Transform3D(Basis.IDENTITY, lower_pos)
	_container_details(scrap, box_size, red)
	paint.xform = scrap.xform
	var u_shape: Array[Vector2] = [Vector2(-0.6, 0.8), Vector2(-0.6, -0.3), Vector2(-0.28, -0.72), Vector2(0.28, -0.72), Vector2(0.6, -0.3), Vector2(0.6, 0.8)]
	for i in range(1, u_shape.size()):
		paint.strut(Vector3(u_shape[i - 1].x - 0.9, u_shape[i - 1].y + 1.3, box_size.z / 2.0 + 0.1),
			Vector3(u_shape[i].x - 0.9, u_shape[i].y + 1.3, box_size.z / 2.0 + 0.1), 0.17, PINK)
	paint.strut(Vector3(-2.0, 0.45, box_size.z / 2.0 + 0.12), Vector3(0.2, 2.15, box_size.z / 2.0 + 0.12), 0.14, ACID)
	var upper_yaw := -0.22
	var upper_pos := lower_pos + Vector3(-0.3, box_size.y, 0.65)
	# Der obere steht auf dem unteren: seine Unterkante liegt box_size.y über dem Platz, der Schmutzstreifen bleibt schmal
	var upper := LandmarkKit.solid_box(parent, "HideoutContainerB", center + upper_pos, box_size,
		_sheet_material(ctx, teal, center.y + box_size.y, container_sheet.merged({"dirt_height": 0.35, "patch_color": SHEET_GREY.darkened(0.35)})))
	upper.rotation.y = upper_yaw
	scrap.xform = Transform3D(Basis(Vector3.UP, upper_yaw), upper_pos)
	_container_details(scrap, box_size, teal)
	paint.xform = scrap.xform
	for i in 5:  # Strichliste
		if i < 4:
			paint.box(Vector3(0.6 + i * 0.4, 1.35, box_size.z / 2.0 + 0.1), Vector3(0.13, 1.2, 0.04), ACID, Basis(Vector3.BACK, 0.06 * (i - 1.5)))
		else:
			paint.strut(Vector3(0.3, 0.95, box_size.z / 2.0 + 0.12), Vector3(2.1, 1.8, box_size.z / 2.0 + 0.12), 0.13, ACID)
	paint.xform = Transform3D.IDENTITY

	# --- Autowrack: ausgebranntes Taxi, Haube offen, Tür hängt heraus, im Inneren glimmt es noch ---
	var car_pos := Vector3(4.9, 0.0, half - 1.7)
	var car_yaw := 0.3
	var wreck := LandmarkKit.solid_box(parent, "HideoutWreck", center + car_pos, Vector3(4.1, 0.75, 1.8), ctx.materials.make(CAR_PAINT, 0.7, 0.3))
	wreck.rotation.y = car_yaw
	scrap.xform = Transform3D(Basis(Vector3.UP, car_yaw), car_pos)
	scrap.box(Vector3(-0.3, 0.92, 0.0), Vector3(2.3, 0.34, 1.7), CAR_PAINT)
	scrap.box(Vector3(-0.35, 1.25, 0.0), Vector3(1.5, 0.32, 1.5), CAR_PAINT.darkened(0.25))
	scrap.box(Vector3(-0.35, 1.23, 0.0), Vector3(1.2, 0.2, 1.54), SOOT)
	scrap.box(Vector3(-0.35, 1.23, 0.0), Vector3(1.54, 0.2, 1.2), SOOT)
	scrap.box(Vector3(1.4, 0.77, 0.0), Vector3(1.0, 0.04, 1.5), SOOT)
	scrap.box(Vector3(1.2, 1.14, 0.0), Vector3(1.0, 0.05, 1.6), CAR_PAINT.darkened(0.4), Basis(Vector3.BACK, 0.8))
	scrap.box(Vector3(0.26, 0.55, 1.27), Vector3(0.95, 0.6, 0.05), CAR_PAINT, Basis(Vector3.UP, 0.9))
	scrap.strut(Vector3(2.15, 0.1, -0.9), Vector3(2.4, 0.22, 0.8), 0.14, SHEET_GREY)
	paint.xform = scrap.xform
	paint.box(Vector3(-0.35, 1.2, 0.0), Vector3(0.9, 0.1, 1.58), Color(0.9, 0.35, 0.08))
	paint.xform = Transform3D.IDENTITY
	var loose := LandmarkKit.deco(yard, tyre, tyre_mat, car_pos + Vector3(-1.9, 0.45, 1.5))
	loose.rotation = Vector3(1.15, 0.4, 0.0)  # lehnt am Wrack
	_tyre_stack(rng, yard, tyre, tyre_mat, car_pos + Vector3(2.3, 0.0, -1.5), 1)

	# --- Planen-Unterstand an der +Z-Wand (links), Kistenstapel als Stütze, Matratze, grüne Funzel ---
	var wall_z := -half + CORE_SIZE.z
	scrap.xform = Transform3D.IDENTITY
	var s_pos := Vector3(-half + 1.0, 0.0, wall_z + 2.6)
	LandmarkKit.solid_box(parent, "HideoutCrates", center + s_pos, Vector3(1.4, 1.2, 1.5), ctx.materials.make(Color(0.26, 0.23, 0.12), 0.9, 0.0))
	scrap.box(s_pos + Vector3(0.1, 1.55, 0.1), Vector3(0.9, 0.7, 0.9), WOOD, Basis(Vector3.UP, 0.4))
	_tarp(scrap, Vector3(-half + 0.15, 2.8, wall_z + 0.05), Vector3(-half + 3.0, 2.7, wall_z + 0.05), Vector3(-half + 3.2, 2.1, wall_z + 3.3),
		Vector3(-half + 0.3, 2.0, wall_z + 3.4), TARP_BLUE, 0.35)
	_tarp(scrap, Vector3(-half + 2.2, 2.95, wall_z + 0.05), Vector3(-half + 4.3, 2.85, wall_z + 0.05), Vector3(-half + 4.5, 2.3, wall_z + 2.5),
		Vector3(-half + 2.4, 2.25, wall_z + 2.7), TARP_GREEN, 0.25)
	for pole_base: Vector3 in [Vector3(-half + 3.2, 0.0, wall_z + 3.3), Vector3(-half + 0.3, 0.0, wall_z + 3.4), Vector3(-half + 4.5, 0.0, wall_z + 2.5)]:
		scrap.strut(pole_base, pole_base + Vector3(0.0, 2.35, 0.0), 0.1, WOOD)
	scrap.box(Vector3(-half + 2.9, 0.12, wall_z + 1.0), Vector3(2.0, 0.24, 1.0), Color(0.5, 0.47, 0.44), Basis(Vector3.UP, 0.12))
	var lamp := Vector3(-half + 2.0, 1.9, wall_z + 1.7)
	LandmarkKit.deco(yard, MeshFactory.sphere(0.16, 0.32), _emissive(ACID, 6.0), lamp, false)

	# --- Pfähle für die Lichterketten: stecken in Barrikaden oder in einbetonierten Fässern ---
	var pole_feet: Array[Vector3] = [Vector3(half - 1.4, 0.0, half - 1.1), a_pos + Vector3(0.9, 1.1, -0.2), c_pos + Vector3(-0.3, 1.5, 0.9),
		d_pos + Vector3(0.0, 1.2, -2.2), upper_pos + Vector3(1.9, box_size.y, -0.35)]
	var tops: Array[Vector3] = []
	for i in pole_feet.size():
		var foot: Vector3 = pole_feet[i]
		if foot.y < 0.01:
			LandmarkKit.solid_cylinder(parent, "HideoutPoleDrum", center + foot, 0.42, 0.9, ctx.materials.make(SHEET_TEAL, 0.8, 0.3))
		var top := Vector3(foot.x + rng.randf_range(-0.25, 0.25), maxf(rng.randf_range(4.8, 5.6), foot.y + 2.6), foot.z + rng.randf_range(-0.25, 0.25))
		scrap.strut(foot, top, 0.13, WOOD)
		tops.append(top)
	return tops


## Seecontainer-Details (lokal: y = 0 am Boden, Mitte im Ursprung): Dachblech, Rahmenholme, Türflügel am +X-Ende –
## einer steht offen. Die Sicken liefert corrugated_metal.gdshader auf allen Flächen; die früheren Rippen-Quader an
## der +Z-Seite entfielen (zwei Muster übereinander ergäben eine Schwebung). Kein Würfelzug in dieser Funktion.
static func _container_details(soup: Soup, size: Vector3, color: Color) -> void:
	var hz := size.z / 2.0
	var hx := size.x / 2.0
	soup.box(Vector3(-0.8, size.y + 0.03, 0.1), Vector3(2.6, 0.06, size.z - 0.5), color.darkened(0.3), Basis(Vector3.UP, 0.05))
	for y: float in [0.1, size.y - 0.1]:
		soup.box(Vector3(0.0, y, hz + 0.05), Vector3(size.x + 0.06, 0.2, 0.1), color.darkened(0.45))
	for side: float in [-1.0, 1.0]:
		soup.box(Vector3(side * hx, size.y / 2.0, hz + 0.05), Vector3(0.16, size.y, 0.12), color.darkened(0.45))
	soup.box(Vector3(hx + 0.03, size.y / 2.0, -hz / 2.0), Vector3(0.06, size.y - 0.3, hz - 0.1), color.lightened(0.08))
	soup.box(Vector3(hx + 0.02, size.y / 2.0, hz / 2.0), Vector3(0.04, size.y - 0.3, hz - 0.1), SOOT)
	var open_angle := 0.93
	soup.box(Vector3(hx + 0.03, size.y / 2.0, hz) + Vector3(sin(open_angle), 0.0, cos(open_angle)) * (hz / 2.0), Vector3(0.06, size.y - 0.3, hz - 0.1),
		color.lightened(0.08), Basis(Vector3.UP, open_angle))


## Durchhängende Plane zwischen vier Ecken (a, b an der Wand; c, d außen), beidseitig sichtbar.
static func _tarp(soup: Soup, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, sag: float) -> void:
	var grid: Array[Vector3] = []
	for j in 3:
		for i in 3:
			var s := i / 2.0
			var t := j / 2.0
			var p := a.lerp(b, s).lerp(d.lerp(c, s), t)
			p.y -= sag * (4.0 * s * (1.0 - s)) * (4.0 * t * (1.0 - t)) + sag * 0.35 * (4.0 * t * (1.0 - t))
			grid.append(p)
	for j in 2:
		for i in 2:
			var shade := color.darkened(0.18) if (i + j) % 2 == 1 else color
			soup.quad(grid[(j + 1) * 3 + i], grid[(j + 1) * 3 + i + 1], grid[j * 3 + i + 1], grid[j * 3 + i], shade, true)


## Stapel alter Reifen (liegend, leicht versetzt).
static func _tyre_stack(rng: RandomNumberGenerator, yard: Node3D, tyre: Mesh, material: Material, pos: Vector3, count: int) -> void:
	for i in count:
		LandmarkKit.deco(yard, tyre, material, pos + Vector3(rng.randf_range(-0.07, 0.07), 0.14 + i * 0.28, rng.randf_range(-0.07, 0.07)))


## Gemeinsame Ressourcen aller Feuer: Flammenfläche (fire_flame.gdshader) und Funken-Partikel.
static func _fire_resources() -> Dictionary:
	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = FLAME_SHADER
	var sheet := QuadMesh.new()
	sheet.center_offset = Vector3(0.0, 0.5, 0.0)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3.UP
	pm.spread = 22.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0.35, 0.6, 0.15)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.6, 0.4, 1), Color(1, 0.3, 0.2, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.albedo_color = Color(4.0, 1.8, 0.4)
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.09
	spark.material = spark_mat
	return {"flame_mat": flame_mat, "sheet": sheet, "sparks_pm": pm, "spark": spark, "embers": _emissive(FIRE, 5.0)}


## Brennendes Ölfass: dunkle Tonne (mit Kollision), Glut, züngelnde Flamme, flackerndes Licht, optional Funken.
static func _fire_barrel(ctx, parent: Node3D, pos: Vector3, fire: Dictionary, flame_seed: float, with_sparks: bool) -> void:
	var barrel := LandmarkKit.solid_cylinder(parent, "HideoutFireBarrel", pos, 0.42, 1.0, ctx.materials.make(Color(0.1, 0.075, 0.07), 0.8, 0.4))
	# Der sauberste Fall des ganzen Wahrzeichenbestands: Glut, Flamme, flackerndes Licht und Funken hängen alle
	# als Kinder am Fass und gehen restlos mit. Das Fass BRENNT schon – der Zerstörungszweig soll die Flamme
	# löschen und Glut streuen, nicht ein zweites Feuer anzünden (die vier Fässer zählen bereits ins Lichtbudget).
	LandmarkKit.tag_prop_centered(barrel, "barrel", 1.0)
	LandmarkKit.deco(barrel, MeshFactory.cylinder(0.44, 0.08), ctx.materials.make(RUST_LIGHT, 0.8, 0.4), Vector3(0.0, 0.15, 0.0))
	LandmarkKit.deco(barrel, MeshFactory.cylinder(0.36, 0.06), fire["embers"], Vector3(0.0, 0.49, 0.0), false)
	var flame := LandmarkKit.deco(barrel, fire["sheet"], fire["flame_mat"], Vector3(0.0, 0.45, 0.0), false)
	flame.scale = Vector3(1.1, 1.6, 1.0)
	flame.set_instance_shader_parameter("seed", flame_seed)
	flame.set_instance_shader_parameter("strength", 1.0)
	var light := LandmarkKit.omni(barrel, FIRE, 3.5, 10.0, Vector3(0.0, 1.4, 0.0))
	ctx.lights.add_flicker(light)
	if with_sparks:
		var sparks := GPUParticles3D.new()
		sparks.name = "Sparks"
		sparks.position = Vector3(0.0, 0.7, 0.0)
		sparks.amount = 10
		sparks.lifetime = 2.4
		sparks.preprocess = 2.4
		sparks.visibility_aabb = AABB(Vector3(-3.0, 0.0, -3.0), Vector3(6.0, 8.0, 6.0))
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.process_material = fire["sparks_pm"]
		sparks.draw_pass_1 = fire["spark"]
		barrel.add_child(sparks)


## Rauchfahne über dem Ofenrohr (weiche Partikel wie beim Gulli-Dampf, nur dunkler und lila angehaucht).
static func _smoke(ctx, core: Node3D, pos: Vector3) -> void:
	var smoke := GPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.position = pos
	smoke.amount = 20
	smoke.lifetime = 4.5
	smoke.preprocess = 4.5
	smoke.visibility_aabb = AABB(Vector3(-6.0, 0.0, -6.0), Vector3(12.0, 14.0, 12.0))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.15
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3(0.45, 0.25, 0.2)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(1.0, 3.6))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = curve
	pm.scale_curve = scale_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	smoke.process_material = pm
	var puff := QuadMesh.new()
	puff.size = Vector2(1.4, 1.4)
	puff.material = ctx.materials.soft_particle(Color(0.4, 0.34, 0.48))
	smoke.draw_pass_1 = puff
	core.add_child(smoke)


# ==============================================================================
#  LICHTERKETTEN
# ==============================================================================

## Durchhängende Kette von from nach to: dünnes Kabel (ins beleuchtete Sammel-Mesh), alle ~1,15 m eine Birne in
## zufälliger Farbe, manche sind durchgebrannt. Den Seed fürs Zwinkern (bulb_string.gdshader) bekommt jede Birne in
## COLOR.a (0,05..0,65 -> Birne; alles mit a = 1 ist Röhre): deterministisch aus der Position, KEIN Würfelzug – der
## randf/randi-Takt bleibt exakt derselbe, die Stadt bleibt dieselbe.
static func _string_lights(rng: RandomNumberGenerator, bulbs: Soup, wires: Soup, from: Vector3, to: Vector3, sag: float) -> void:
	var count := maxi(2, int(from.distance_to(to) / 1.15))
	var last := from
	for i in range(1, count + 1):
		var t := float(i) / count
		var p := from.lerp(to, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
		wires.strut(last, p, 0.04, SOOT)
		last = p
		if i < count and rng.randf() > 0.12:
			var c: Color = BULB_COLORS[rng.randi() % BULB_COLORS.size()]
			var blink_seed := fposmod(sin(p.x * 12.9898 + p.y * 78.233 + p.z * 37.719) * 43758.5453, 1.0)
			bulbs.box(p - Vector3(0.0, 0.17, 0.0), Vector3.ONE * 0.26, Color(c.r, c.g, c.b, 0.05 + 0.6 * blink_seed))
