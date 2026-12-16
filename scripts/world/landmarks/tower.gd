extends RefCounted
## tower.gd – Wahrzeichen SYNDIKAT-TURM: Zentrale des fremden Syndikats im Finanzviertel, das höchste Haus der Stadt.
## Aufbau (Kamera steht bei +X/+Z, deshalb sitzt der Turm hinten auf dem Sockel und alles Sehenswerte zeigt nach vorn):
##   Sockel    begehbarer Kern 16 x 6 x 16 m aus schwarzem Glas mit heller Lobby, Tür nach +X (Vordach, Schriftzug),
##             Pfeilerraster, Leuchtgesims; auf der Terrasse davor ein auskragender Landeplatz mit „H“ und Lauflicht,
##             eine Bildwand mit dem Auge des Syndikats, zwei Himmelsstrahler und zwei Fassadenstrahler
##   Turm      EIN gelofteter Körper mit abgeschrägten Ecken: vier Schäfte, dazwischen leuchtende Schultern, oben eine
##             ausladende Krone mit Haube. Kollision: je Schaft ein unsichtbarer Quader (LandmarkKit.solid_box)
##   Signatur  eisblaue Lichtfinnen laufen über alle sichtbaren Seiten bis zur Krone (an jedem Rücksprung als Fiale
##             über die Schulter hinaus), ein breites Lichtband auf der zur Kamera zeigenden Fase, ein grüner
##             Heiligenschein-Ring um den obersten Schaft, darüber das rotierende Holo-Logo (Ring + Kristall) um die
##             Antenne mit roten Blinkfeuern
## Die Fassade zeichnet shaders/landmark_tower_glass.gdshader in Weltkoordinaten um die Turmachse.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const GLASS_SHADER := preload("res://shaders/landmark_tower_glass.gdshader")

const FACTION := Color(0.3, 1.0, 0.65)
const ICE := Color(0.45, 0.9, 1.0)
const RED := Color(1.0, 0.1, 0.1)
const HALO_GREEN := Color(0.12, 1.0, 0.5)   # Syndikats-Grün, kräftiger gesättigt: bleibt trotz Glow grün statt weiß

const PODIUM := Vector3(16.0, 6.0, 16.0)
const DECK := 6.3               # Oberkante des Gesimses = Terrassenboden
const TOWER_INSET := 0.5        # Abstand des untersten Schafts von der Sockel-Rückseite
## Schäfte: [Unterkante, Oberkante, halbe Breite, Fase]; dazwischen liegen die schrägen Schultern
const SHAFTS := [[6.0, 18.0, 5.5, 1.5], [19.5, 30.0, 4.4, 1.4], [31.5, 39.0, 3.3, 1.3], [40.5, 44.5, 2.2, 1.2]]
## Krone über dem obersten Schaft: [Höhe, halbe Breite, Fase]
const CROWN := [[45.0, 2.55, 1.35], [45.7, 2.55, 1.35], [47.6, 0.45, 0.2]]
const FIN_OFFSET := 1.5         # Abstand der Lichtfinnen von der Fassadenmitte
const HALO_HEIGHT := 43.0
const HOLO_HEIGHT := 52.0
const SPIRE_TOP := 58.6
const VISIBLE_SIDES := [Vector3.RIGHT, Vector3.BACK]
const DOOR := Vector3.RIGHT      # Eingang des Kerns; davor bleibt der Platz bis zum Bordstein frei (Wachposten)
## BEGEHBARES DACH (Plan H2, landmark_kit.make_enterable): die Terrasse auf dem Sockel, L-förmig um den Turmschaft.
## Der Lift ist ein KIOSK am Schaft (eigener Liftrahmen "lift_box", Rückwand am Glas, Tür nach +X) im Südteil des
## Ostarms; das Radar steht auf dem Südarm (+Z) vor dem Schaft, Schirm nach +X. Der Hubschrauberplatz in der vorderen
## Ecke ist der LANDEPLATZ für Flugwagen (rest: Landefeuer bis 0,55 m über dem Deck). Sperrflächen: Turmschaft,
## Bildwand, die beiden Himmelsstrahler. Die flachen Gehäuse der Fassadenstrahler (0,35 m) sperren nichts – über die
## steigt man (Rooftop.STEP_OVER). Dachposten: am Ostarm nördlich des Lifts und an der Westkante des Südarms (an der
## Torseite stünde er hinter der Bildwand). Koordinaten lokal zur Sockelmitte, Höhen über der Unterkante.
const ROOF := {
	"deck": {"center": Vector2(0.0, 0.0), "half": Vector2(8.0, 8.0)},
	"y": DECK,
	"lift": [Vector3.LEFT, 0.0],
	"lift_box": {"center": Vector2(5.35, -5.2), "half": Vector2(2.1, 1.1)},
	"blockers": [
		{"center": Vector2(-2.0, -2.0), "half": Vector2(5.5, 5.5)},
		{"center": Vector2(-2.0, 7.55), "half": Vector2(3.75, 0.25)},
		{"center": Vector2(6.7, -6.7), "half": Vector2(0.55, 0.55)},
		{"center": Vector2(-6.7, 6.7), "half": Vector2(0.55, 0.55)},
	],
	"posts": [[Vector3(7.0, DECK, -0.9), Vector3.RIGHT], [Vector3(-6.6, DECK, 4.6), Vector3.LEFT]],
	"landing": {"center": Vector2(5.56, 4.5), "half": Vector2(2.14, 3.2), "rest": 0.55},
	"light": Vector2(5.0, 0.6),
}
## Radar auf dem Südarm vor dem Schaft, Schirm nach +X: Standplatz (2,5, 5,4) zwischen Radar und Landeplatz.
const RADAR_AT := Vector3(0.6, DECK, 5.4)
const RADAR_YAW := PI / 2.0


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	# Sockel so weit nach hinten (-X/-Z) wie der Platz erlaubt: vor der Tür bleiben gut 7 m bis zum Bordstein
	var shift: float = clampf((lot - PODIUM.x) / 2.0 - 0.5, 0.0, 1.5)
	var podium_center: Vector3 = center + Vector3(-shift, 0.0, -shift)
	var first: Array = SHAFTS[0]
	var back: float = PODIUM.x / 2.0 - TOWER_INSET - float(first[2])
	var axis: Vector3 = podium_center + Vector3(-back, 0.0, -back)

	var glass := ShaderMaterial.new()
	glass.shader = GLASS_SHADER
	glass.set_shader_parameter("axis", axis)

	var core := LandmarkKit.solid_box(parent, "SyndikatTurmCore", podium_center, PODIUM, glass)
	LandmarkKit.make_enterable(ctx, core, PODIUM, DOOR, FACTION, true, ROOF)
	LandmarkKit.mark_radar(core, RADAR_AT - Vector3(0.0, PODIUM.y / 2.0, 0.0), RADAR_YAW)

	var podium := LandmarkKit.group(parent, "SyndikatTurmSockel", podium_center)
	ctx.interiors.link(core, podium)
	_build_podium(ctx, buildings, podium)
	_build_helipad(ctx, podium)
	_build_screen(ctx, podium, -back)
	_build_terrace_lights(ctx, podium, -back)

	var shell := LandmarkKit.group(parent, "SyndikatTurmSchaft", axis)
	ctx.interiors.link(core, shell)
	_build_shell(ctx, shell, glass)
	_build_crown(ctx, shell)
	_build_colliders(ctx, parent, core, axis, glass)
	return {"hq_body": core, "label_height": SPIRE_TOP}


# ==============================================================================
#  SOCKEL
# ==============================================================================

## Gesims mit Leuchtlinie, Pfeilerraster auf den sichtbaren Seiten, Vordach und Schriftzug über der Tür.
static func _build_podium(ctx, buildings, podium: Node3D) -> void:
	var mats = ctx.materials
	var trim: Material = mats.make(Color(0.1, 0.11, 0.14), 0.45, 0.6)
	var rib: Material = mats.make(Color(0.2, 0.22, 0.27), 0.5, 0.3)
	var half: float = PODIUM.x / 2.0
	LandmarkKit.deco(podium, MeshFactory.box(Vector3(PODIUM.x + 0.6, 0.6, PODIUM.z + 0.6)), trim, Vector3(0.0, DECK - 0.3, 0.0))
	LandmarkKit.deco(podium, MeshFactory.box(Vector3(PODIUM.x + 0.3, 0.2, PODIUM.z + 0.3)), _glow(ICE, 3.0),
		Vector3(0.0, DECK - 0.75, 0.0), false)

	# Pfeiler alle 4 m (= zwei Büroachsen des Fassadenrasters), Lichtkante oben auf dem Gesims, Lichtschein der Lobby
	var edge_light: Material = _glow(ICE, 2.2)
	for normal: Vector3 in VISIBLE_SIDES:
		var tangent: Vector3 = normal.cross(Vector3.UP)
		LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(PODIUM.x + 0.5, 0.1, 0.14, normal)), edge_light,
			normal * (half + 0.2) + Vector3(0.0, DECK + 0.03, 0.0), false)
		# auf der Türseite sitzt das Licht seitlich, damit der grüne Schein des Eingangs bleibt
		var spill: float = -5.0 if normal == DOOR else 0.0
		LandmarkKit.omni(podium, Color(0.75, 0.95, 1.0), 1.5, 8.0, normal * (half + 2.2) + tangent * spill + Vector3(0.0, 2.0, 0.0))
		for along: float in [-6.0, -2.0, 2.0, 6.0]:
			LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(0.6, DECK - 0.6, 0.4, normal)), rib,
				normal * (half + 0.2) + tangent * along + Vector3(0.0, (DECK - 0.6) / 2.0, 0.0))

	# Vordach über dem Eingang, Leuchtkante in der Farbe des Syndikats
	var door: Vector3 = DOOR
	LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(5.2, 0.25, 2.6, door)), trim, door * (half + 1.3) + Vector3(0.0, 3.3, 0.0))
	var canopy_light: Material = _glow(FACTION, 3.0)
	LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(5.3, 0.3, 0.18, door)), canopy_light,
		door * (half + 2.62) + Vector3(0.0, 3.33, 0.0), false)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(0.18, 0.3, 2.3, door)), canopy_light,
			door * (half + 1.4) + door.cross(Vector3.UP) * side * 2.56 + Vector3(0.0, 3.33, 0.0), false)

	# Schriftzug auf dunkler Platte über dem Vordach
	LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(6.4, 1.3, 0.12, door)), mats.make(Color(0.03, 0.03, 0.04), 0.7, 0.2),
		door * (half + 0.46) + Vector3(0.0, 4.5, 0.0))
	var label: Label3D = buildings.ads.neon_label("SYNDICATE", 96, 0.0102, 12, FACTION)
	label.position = door * (half + 0.56) + Vector3(0.0, 4.5, 0.0)
	label.rotation.y = atan2(door.x, door.z)
	podium.add_child(label)


## Landeplatz: runde Plattform, die über die zur Kamera zeigende Sockelecke auskragt (Konsole darunter), Leuchtrand,
## Markierungsring, „H“ (zur Kamera gedreht) und vier nacheinander blitzende Randfeuer.
static func _build_helipad(ctx, podium: Node3D) -> void:
	var mats = ctx.materials
	var radius := 3.0
	var pad := Node3D.new()
	pad.name = "Landeplatz"
	pad.position = Vector3(PODIUM.x / 2.0 - 1.6, DECK, PODIUM.z / 2.0 - 1.6)
	pad.rotation.y = PI / 4.0  # lokales +Z zeigt zur Kamera
	podium.add_child(pad)

	var corbel := CylinderMesh.new()
	corbel.top_radius = radius - 0.3
	corbel.bottom_radius = 0.5
	corbel.height = 2.2
	corbel.radial_segments = 16
	corbel.rings = 1
	var dark: Material = mats.make(Color(0.07, 0.08, 0.1), 0.5, 0.6)
	LandmarkKit.deco(pad, corbel, dark, Vector3(0.0, -1.1 - 0.05, 0.0))
	LandmarkKit.deco(pad, MeshFactory.cylinder(radius + 0.14, 0.14), _glow(HALO_GREEN, 3.0), Vector3(0.0, 0.1, 0.0), false)
	LandmarkKit.deco(pad, MeshFactory.cylinder(radius, 0.3), mats.make(Color(0.13, 0.14, 0.17), 0.85, 0.1), Vector3(0.0, 0.15, 0.0))

	var marking: Material = _glow(Color(0.85, 0.95, 1.0), 1.8)
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.75
	ring.outer_radius = radius - 0.5
	ring.rings = 32
	ring.ring_segments = 6
	LandmarkKit.deco(pad, ring, marking, Vector3(0.0, 0.26, 0.0), false)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(pad, MeshFactory.box(Vector3(0.36, 0.06, 2.1)), marking, Vector3(side * 0.7, 0.32, 0.0), false)
	LandmarkKit.deco(pad, MeshFactory.box(Vector3(1.04, 0.06, 0.36)), marking, Vector3(0.0, 0.32, 0.0), false)

	# Randfeuer: Lauflicht im Kreis (add_blink: alle 2 s ein kurzer Blitz, je Feuer eine halbe Sekunde später)
	var fire: Material = _glow(FACTION, 8.0)
	for i: int in 4:
		var angle: float = PI / 4.0 + float(i) * PI / 2.0
		var lamp := LandmarkKit.deco(pad, MeshFactory.cylinder(0.2, 0.25), fire,
			Vector3(sin(angle) * (radius - 0.2), 0.42, cos(angle) * (radius - 0.2)), false)
		ctx.lights.add_blink(lamp, null, float(i) * 0.5)
	LandmarkKit.omni(pad, ICE, 1.6, 7.0, Vector3(0.0, 2.2, 0.0))


## Bildwand auf der Terrassenkante (+Z): das wachsame Auge des Syndikats.
static func _build_screen(ctx, podium: Node3D, tower_offset: float) -> void:
	var mats = ctx.materials
	var size := Vector2(7.0, 3.9)
	var legs := 0.9
	var wall := LandmarkKit.group(podium, "Bildwand", Vector3(tower_offset, DECK + legs + size.y / 2.0 + 0.25, PODIUM.z / 2.0 - 0.45))
	var frame: Material = mats.make(Color(0.07, 0.08, 0.1), 0.5, 0.6)
	LandmarkKit.deco(wall, MeshFactory.box(Vector3(size.x + 0.5, size.y + 0.5, 0.35)), frame, Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		LandmarkKit.deco(wall, MeshFactory.box(Vector3(0.35, legs, 0.35)), frame, Vector3(side * size.x * 0.32, -(size.y + 0.5 + legs) / 2.0, 0.0))
	var quad := QuadMesh.new()
	quad.size = size
	var eye: ShaderMaterial = mats.holo(FACTION, Color(0.1, 0.25, 0.9), 4, ctx.rng.randf() * 10.0)  # 4 = Auge
	eye.set_shader_parameter("brightness", 2.8)
	LandmarkKit.deco(wall, quad, eye, Vector3(0.0, 0.0, 0.19), false)
	LandmarkKit.omni(wall, FACTION, 2.0, 9.0, Vector3(0.0, -1.0, 2.5))


## Zwei Himmelsstrahler an den Terrassenenden (rahmen den Turm links und rechts im Bild) und zwei Strahler, die die
## sichtbaren Turmseiten von unten anleuchten (Lichtkegel im Nebel).
static func _build_terrace_lights(ctx, podium: Node3D, tower_offset: float) -> void:
	var mats = ctx.materials
	var half: float = PODIUM.x / 2.0
	var housing: Material = mats.make(Color(0.07, 0.08, 0.1), 0.5, 0.6)
	var lens: Material = _glow(ICE, 3.5)
	for normal: Vector3 in VISIBLE_SIDES:
		# Himmelsstrahler am hinteren Ende der Terrasse
		var far_end: Vector3 = normal * (half - 1.3) - (Vector3.RIGHT + Vector3.BACK - normal) * (half - 1.3)
		far_end.y = DECK
		LandmarkKit.deco(podium, MeshFactory.cylinder(0.55, 0.7), housing, far_end + Vector3(0.0, 0.35, 0.0))
		LandmarkKit.deco(podium, MeshFactory.cylinder(0.42, 0.06), lens, far_end + Vector3(0.0, 0.72, 0.0), false)
		LandmarkKit.sky_beam(podium, ICE, far_end + Vector3(0.0, 0.7, 0.0), 46.0, 0.35, 2.6, 0.55)
		# Fassadenstrahler vor der Schaftmitte
		var first: Array = SHAFTS[0]
		var foot: Vector3 = (Vector3.RIGHT + Vector3.BACK - normal) * tower_offset + normal * (tower_offset + float(first[2]) + 2.0)
		foot.y = DECK
		LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(2.4, 0.35, 0.6, normal)), housing, foot + Vector3(0.0, 0.17, 0.0))
		LandmarkKit.deco(podium, MeshFactory.box(MeshFactory.wall_box(2.1, 0.06, 0.36, normal)), lens, foot + Vector3(0.0, 0.36, 0.0), false)
		LandmarkKit.spot(podium, ICE, 5.0, 34.0, 24.0, foot + Vector3(0.0, 0.5, 0.0), Vector3.UP - normal * 0.2, 1.6)


# ==============================================================================
#  TURM
# ==============================================================================

## Turmkörper als ein Loft, Lichtfinnen auf den sichtbaren Seiten, Lichtband auf der Fase zur Kamera.
static func _build_shell(ctx, shell: Node3D, glass: Material) -> void:
	var mats = ctx.materials
	var rings: Array = []
	for shaft: Array in SHAFTS:
		rings.append([shaft[0], shaft[2], shaft[3]])
		rings.append([shaft[1], shaft[2], shaft[3]])
	rings.append_array(CROWN)
	LandmarkKit.deco(shell, _loft(rings), glass, Vector3.ZERO)

	var fin_light: Material = _glow(ICE, 2.4)
	var spine_light: Material = _glow(ICE.lerp(Color.WHITE, 0.2), 2.4)
	for i: int in SHAFTS.size():
		var shaft: Array = SHAFTS[i]
		var half: float = shaft[2]
		var chamfer: float = shaft[3]
		var last: bool = i == SHAFTS.size() - 1
		# unten in der Schulter versenkt, oben als Fiale über den Rücksprung hinaus -> die Linien wirken durchgehend
		var bottom: float = float(shaft[0]) - (1.5 if i > 0 else 0.0)
		var top: float = float(shaft[1]) + (0.0 if last else 1.2)
		var height: float = top - bottom
		var mid := Vector3(0.0, (top + bottom) / 2.0, 0.0)
		for normal: Vector3 in VISIBLE_SIDES:
			var tangent: Vector3 = normal.cross(Vector3.UP)
			for side: float in [-1.0, 1.0]:
				LandmarkKit.deco(shell, MeshFactory.box(MeshFactory.wall_box(0.32, height, 0.55, normal)), fin_light,
					normal * (half + 0.2) + tangent * side * FIN_OFFSET + mid, false)
		var spine_width: float = minf(0.8, chamfer * 0.6)
		var spine := LandmarkKit.deco(shell, MeshFactory.box(Vector3(spine_width, float(shaft[1]) - float(shaft[0]), 0.4)), spine_light,
			Vector3(1.0, 0.0, 1.0) * (half - chamfer / 2.0 + 0.1) + Vector3(0.0, (float(shaft[0]) + float(shaft[1])) / 2.0, 0.0), false)
		spine.rotation.y = PI / 4.0
		if not last:
			# das Lichtband folgt der schrägen Schulter bis zum nächsten Schaft -> eine durchgehende Linie bis zur Krone
			var next: Array = SHAFTS[i + 1]
			var inward: float = (half - chamfer / 2.0) - (float(next[2]) - float(next[3]) / 2.0)
			var rise: float = float(next[0]) - float(shaft[1])
			var run: float = inward * sqrt(2.0)
			var bridge := LandmarkKit.deco(shell, MeshFactory.box(Vector3(spine_width, Vector2(run, rise).length() + 0.3, 0.4)), spine_light,
				Vector3(1.0, 0.0, 1.0) * (half - chamfer / 2.0 - inward / 2.0 + 0.1) + Vector3(0.0, float(shaft[1]) + rise / 2.0, 0.0), false)
			bridge.rotation = Vector3(-atan2(run, rise), PI / 4.0, 0.0)


## Heiligenschein-Ring, Antenne mit Blinkfeuern, rotierendes Holo-Logo.
static func _build_crown(ctx, shell: Node3D) -> void:
	var mats = ctx.materials
	var trim: Material = mats.make(Color(0.1, 0.11, 0.14), 0.45, 0.6)

	var halo := TorusMesh.new()
	halo.inner_radius = 3.75
	halo.outer_radius = 4.35
	halo.rings = 40
	halo.ring_segments = 8
	LandmarkKit.deco(shell, halo, _glow(HALO_GREEN, 2.4), Vector3(0.0, HALO_HEIGHT, 0.0), false)
	LandmarkKit.deco(shell, MeshFactory.box(Vector3(8.0, 0.22, 0.3)), trim, Vector3(0.0, HALO_HEIGHT, 0.0))
	LandmarkKit.deco(shell, MeshFactory.box(Vector3(0.3, 0.22, 8.0)), trim, Vector3(0.0, HALO_HEIGHT, 0.0))
	LandmarkKit.omni(shell, FACTION, 3.0, 16.0, Vector3(3.5, HALO_HEIGHT + 1.0, 3.5))

	# Antenne: kräftiger Mast, darüber eine dünne Nadel
	var cap_top: float = (CROWN[CROWN.size() - 1] as Array)[0]
	var mast_top := 54.8
	LandmarkKit.deco(shell, MeshFactory.cylinder(0.26, mast_top - cap_top + 0.4), trim, Vector3(0.0, (mast_top + cap_top - 0.4) / 2.0, 0.0))
	LandmarkKit.deco(shell, MeshFactory.cylinder(0.09, SPIRE_TOP - mast_top), trim, Vector3(0.0, (SPIRE_TOP + mast_top) / 2.0, 0.0))
	var red: Material = _glow(RED, 8.0)
	var top_beacon := LandmarkKit.deco(shell, MeshFactory.sphere(0.5, 1.0), red, Vector3(0.0, SPIRE_TOP, 0.0), false)
	var top_light := LandmarkKit.omni(shell, RED, 3.0, 12.0, Vector3(0.0, SPIRE_TOP, 0.0))
	ctx.lights.add_blink(top_beacon, top_light, 0.0)
	var mid_beacon := LandmarkKit.deco(shell, MeshFactory.sphere(0.5, 1.0), red, Vector3(0.0, mast_top, 0.0), false)
	ctx.lights.add_blink(mid_beacon, null, 1.0)
	for beacon: MeshInstance3D in [top_beacon, mid_beacon]:
		beacon.visibility_range_end = 400.0  # Blinkfeuer sieht man über die ganze Stadt

	# Holo-Logo: senkrechter Ring + Kristall drehen gegenläufig um den Mast (wie AdvertisingBuilder.holo_projector)
	var offset: float = ctx.rng.randf() * 10.0
	var logo_ring := TorusMesh.new()
	logo_ring.inner_radius = 2.55
	logo_ring.outer_radius = 3.2
	logo_ring.rings = 32
	logo_ring.ring_segments = 8
	LandmarkKit.deco(shell, logo_ring, mats.hologram(FACTION, 2.0, 0.45, PI / 2.0, offset), Vector3(0.0, HOLO_HEIGHT, 0.0), false)
	var crystal := SphereMesh.new()
	crystal.radius = 1.35
	crystal.height = 3.6
	crystal.radial_segments = 6
	crystal.rings = 3
	LandmarkKit.deco(shell, crystal, mats.hologram(FACTION.lerp(Color.WHITE, 0.35), 2.4, -0.8, 0.0, offset), Vector3(0.0, HOLO_HEIGHT, 0.0), false)


## Kollision der Schäfte: je ein Quader, der ganz im sichtbaren Loft steckt (deshalb unsichtbar). Sie stanzen ihr
## eigenes Dach aus dem NavMesh (sonst blieben in 18 bis 45 m Höhe begehbare Inseln) und blenden mit dem Kern aus.
static func _build_colliders(ctx, parent: Node3D, core: StaticBody3D, axis: Vector3, material: Material) -> void:
	for i: int in SHAFTS.size():
		var shaft: Array = SHAFTS[i]
		var bottom: float = PODIUM.y if i == 0 else float((SHAFTS[i - 1] as Array)[1])
		var top: float = float(shaft[1]) + (1.2 if i == SHAFTS.size() - 1 else 0.0)
		var side: float = (float(shaft[2]) - float(shaft[3]) / 2.0) * 2.0
		var body := LandmarkKit.solid_box(parent, "SyndikatTurmSchaft%d" % (i + 1), axis + Vector3(0.0, bottom, 0.0),
			Vector3(side, top - bottom, side), material)
		for child: Node in body.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
		ctx.interiors.link(core, body)


# ==============================================================================
#  MATERIAL UND MESH
# ==============================================================================

## Selbstleuchtendes Material nur für den Turm (je Aufruf ein neues -> einmal holen und für alle gleichen Teile
## wiederverwenden, nie in Schleifen aufrufen). So bleiben Eisblau, Syndikats-Grün und das Rot der Blinkfeuer
## unabhängig vom gemeinsamen Emissions-Cache der Stadt.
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


## Flach schattierter Loft aus Ringen [Höhe, halbe Breite, Fase] mit achteckigem Grundriss (Quadrat mit abgeschrägten
## Ecken), oben geschlossen. Jede Fläche hat eigene Eckpunkte und ihre eigene Normale -> harte Kanten, saubere Umrisse.
static func _loft(rings: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for r: int in rings.size() - 1:
		var lower := _ring_points(rings[r])
		var upper := _ring_points(rings[r + 1])
		for i: int in 8:
			var j: int = (i + 1) % 8
			_add_quad(vertices, normals, indices, lower[i], lower[j], upper[j], upper[i])
	# Deckel als Fächer (Ring läuft von oben gesehen im Uhrzeigersinn = Vorderseite nach oben)
	var top := _ring_points(rings[rings.size() - 1])
	var middle := vertices.size()
	vertices.append(Vector3(0.0, top[0].y, 0.0))
	normals.append(Vector3.UP)
	for point: Vector3 in top:
		vertices.append(point)
		normals.append(Vector3.UP)
	for i: int in 8:
		indices.append_array(PackedInt32Array([middle, middle + 1 + i, middle + 1 + (i + 1) % 8]))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Eckpunkte eines Rings, von oben gesehen im Uhrzeigersinn, beginnend an der +X-Seite.
static func _ring_points(ring: Array) -> PackedVector3Array:
	var y: float = ring[0]
	var h: float = ring[1]
	var f: float = h - float(ring[2])
	return PackedVector3Array([Vector3(h, y, -f), Vector3(h, y, f), Vector3(f, y, h), Vector3(-f, y, h),
		Vector3(-h, y, f), Vector3(-h, y, -f), Vector3(-f, y, -h), Vector3(f, y, -h)])


## Viereck a-b (unten) / d-e (oben) mit Normale nach außen; Godot: Vorderseite im Uhrzeigersinn.
static func _add_quad(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array,
		a: Vector3, b: Vector3, e: Vector3, d: Vector3) -> void:
	var normal: Vector3 = (a - b).cross(d - b)
	if normal.length_squared() < 0.000001:
		normal = (d - b).cross(e - b)
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized()
	var start := vertices.size()
	for point: Vector3 in [a, b, e, d]:
		vertices.append(point)
		normals.append(normal)
	indices.append_array(PackedInt32Array([start + 1, start + 2, start + 3, start + 1, start + 3, start]))
