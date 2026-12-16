extends RefCounted
## tech_gear.gd – CYBERPUNK-TECHNIKER (Nutzer 2026-10-13: „Der Techniker muss ein Cyberpunk-Techniker sein.“)
## Vorher trug der Techniker Warnweste mit Reflexstreifen, gelben Bauhelm und einen roten Werkzeugkasten – ein Bauarbeiter von
## heute, der in die dunkle Neonstadt nicht passt. Jetzt ein „LINE TECH“: Arbeitskleidung in gedecktem Petrol-Grau aus mattem
## Stoff, isolierte Stulpenhandschuhe, klobige Arbeitsstiefel, kantige Knie- und Schulterplatten, schmaler Werkzeuggürtel mit
## Taschen, Schraubenschlüssel und Kabeltrommel, Visier-Halbhelm mit Funkmodul und Kühlrippen, flacher Akku-Rucksack mit kurzer
## Antenne.
##
## WENIGER AUFFÄLLIG, OHNE KOFFER (Nutzer 2026-10-13: „Techniker weniger prominent und ohne Koffer gestalten.“): Die erste Fassung
## sollte man in der Menge FINDEN – ein Muster aus vielen Bernstein-Leuchtleisten (Scheitel, Gurte, Schulterkanten, Rumpf, Beine,
## Akku) knapp unter der Glow-Schwelle, Dioden und Antennenspitze darüber, dazu ein harter Koffer mit Leuchtfuge. Das machte aus
## einem Handwerker eine Neonfigur, die aus jeder Straße herausstach. Jetzt trägt nur noch die SILHOUETTE (Halbhelm, kompakter
## Rucksack, Werkzeuggürtel, helle Stulpenhandschuhe): Wer genau hinsieht, erkennt den Stromwerker, und die Zieltafel sagt ohnehin
## „Technician“. Leuchtend bleiben drei kleine Akzente, alle KLAR unter der Glow-Schwelle 1,6 (look-lighting-pipeline: nichts
## blüht zu einem Fleck auf): das Visierband (VISOR), EINE Statusdiode am Rucksack (LED, ruhig – Blinken zieht den Blick) und
## eine dünne Kante oben auf den Schulterplatten (EDGE). Das Werkzeug hängt am Gürtel, die Hände bleiben frei; das Holo-
## Diagnosebild wirft jetzt der linke Handschuh (gauntlet(), effects/tech_holo.gd).
##
## WARUM SO GEBAUT:
##   - FARBTON der Akzente (gemessen im Spielbild Zoom 36, Prüfer 2026-10-13): Das alte Bernstein Color(1,0.5,0.07) kam als
##     Korallenrot an – dünne Leisten decken einen Bildpunkt nur teilweise, und der dunkle Rest fällt in der 40-Farben-Palette auf
##     deren ROT-Eintrag. Mit mehr Grün (0,62, wie power_repair.OFF_COLOR) fällt er auf Ocker/Orange. Passanten tragen kein
##     Bernstein-Neon (humanoid_builder._not_amber) – die wenigen Bernstein-Punkte bleiben so ein leiser Hinweis.
##   - MATERIAL: Stoff matt und rau (Oberteil/Hose im humanoid_builder, Rauheit FABRIC_ROUGH), Hartteile (Helm, Platten, Akku)
##     dunkel und glatt mit etwas Metall – vorher hatte alles dasselbe glänzende Blaugrau und wirkte wie eine Schaufensterpuppe.
##     Platten FACETTIERT (_faceted: harte Kanten), nicht als Kugeln – die lasen sich als Roboter-Kugelgelenke. Das Blitz-Zeichen
##     auf dem Akku ist matter Aufdruck (PAINT), keine Leuchtfarbe: Das Figurenmaterial leuchtet selbst schon (self_glow), ein
##     kräftiges Bernstein als Albedo wäre wieder ein heller Fleck.
##   - KOSTEN: Alles, was an EINEM Drehpunkt hängt, ist EIN Mesh mit EINEM Material (shaders/tech_gear.gdshader: Farbe, Leuchten,
##     Glanz je Eckpunkt). Der Handschuh ERSETZT die Hand (glove_mesh: Hand + Stulpe in einem Mesh, normales Figurenmaterial). Damit
##     hat ein Techniker 29 Teile – eins weniger als mit der alten Warnweste (30). Ohne Detailstufen für die Ausrüstung:
##     generate_lods würde die schmalen Kanten aus der Ferne als Erstes wegvereinfachen.
##   - KLON (agent.wear_clone dupliziert die Rig-Wurzeln): Jedes Teil hängt an upper/head/Knie/Ellbogen, also IN den Wurzeln, und ist
##     ein bloßes MeshInstance3D mit geteiltem Mesh und Material – kein Skript, kein Zustand, nichts mit „Weapon_“ im Namen (das
##     löscht _clean_copy). Ein als Techniker geklonter Agent trägt darum auch den Handschuh, und gauntlet() findet ihn an seinem
##     geteilten Mesh – sein Holo kommt vom selben Handgelenk.
##   - Kein Zug aus dem Stadtwürfel (nur feste Maße), alle Meshes geteilt und gecacht; release() beim Szenenende (power_repair).

const Config = preload("res://scripts/config.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")

const SHADER_PATH := "res://shaders/tech_gear.gdshader"
const GLOW_MAX := 4.0      # Leuchtstärke bei glow 1,0 (wie emission_energy_multiplier)

## Farben (sRGB wie albedo_color)
const AMBER := Color(1.0, 0.62, 0.12)         # Akzentfarbe = power_repair.OFF_COLOR (Ring beim Abschalten): Bernstein heißt „Strom“
const PAINT := Color(0.4, 0.29, 0.1)          # matter Ocker-Aufdruck (Blitz auf dem Akku) – Farbe, kein Leuchten
const GLASS := Color(0.045, 0.06, 0.065)      # erloschene Anzeige am Brustgerät
const GUNMETAL := Color(0.065, 0.07, 0.08)    # Hartteile: dunkel, glatt (Helm, Akku, Gehäuse)
const PLATE := Color(0.11, 0.115, 0.125)      # Platten, Fassungen
const RUBBER := Color(0.035, 0.035, 0.04)
const WEBBING := Color(0.05, 0.052, 0.058)
const CHROME := Color(0.42, 0.44, 0.47)       # Schnallen, Schraubenschlüssel – etwas stumpfer: kein Glanzpunkt in der Menge
const CABLE := Color(0.13, 0.1, 0.08)         # aufgewickeltes Kabel (dunkles Gummi, leicht warm)

## Kleidung (humanoid_builder): Oberteil und Ärmel in gedecktem Petrol-Grau (zweiter Stoffton gegen die Ganzkörper-Monotonie, aber
## nicht mehr der kräftige Petrolton, der neben den Leisten mit auffiel), Hose dunkelgrau, Handschuhe heller und matt (Isolier-
## Gummi – sie tragen die Silhouette mit), Stiefel matt.
const CLOTH := Color(0.075, 0.105, 0.11)
const PANTS := Color(0.07, 0.073, 0.08)
const GLOVE := Color(0.155, 0.16, 0.155)
const BOOT := Color(0.045, 0.045, 0.05)
const FABRIC_ROUGH := 0.93
const FOOT_SCALE := 1.13   # klobige Arbeitsstiefel

## Leuchtstufen als Anteil von GLOW_MAX – alle klar unter der Glow-Schwelle 1,6 (Kopf: weniger auffällig)
const EDGE := 0.14         # 0,56: dünne Kante oben auf den Schulterplatten
const LED := 0.2           # 0,8: die eine Statusdiode am Rucksack
const VISOR := 0.24        # 0,96: Visierband (Fläche, behält ihre Form)

## Der Handschuh, der das Holo wirft (gauntlet): Projektor so weit über dem Handgelenk auf der Stulpe (Hand-Koordinaten, m)
const PROJECTOR_UP := 0.065

static var _cache := {}
static var _material: ShaderMaterial = null


## Das eine Material aller Ausrüstungsteile (Farbe/Leuchten/Glanz je Eckpunkt).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH)
		_material.set_shader_parameter("lighten", Config.CHARACTER_LIGHTEN)
		_material.set_shader_parameter("self_glow", Config.CHARACTER_GLOW)
		_material.set_shader_parameter("glow_max", GLOW_MAX)
	return _material


## Szenenende (power_repair.release): geteilte Meshes und Material los – die nächste Stadt baut sie neu. (Die Handschuhe liegen
## wie alle Körperteile im Vorrat von figure_meshes und bleiben.)
static func release() -> void:
	_cache.clear()
	_material = null


# ==============================================================================
#  ANBAU AN DIE FIGUR (humanoid_builder.build, nur für LOOK_TECHNICIAN)
# ==============================================================================

## Rumpf: Ausrüstung am Oberkörper-Drehpunkt (Figuren-Koordinaten). torso: Rumpf-Querschnitte des Builders (Mann/Frau).
static func add_torso(upper: Node3D, torso: Array, female: bool, s: float, key_suffix := "") -> void:
	var key := "torso_%s%s" % [female, key_suffix]   # key_suffix: Körpervariante (andere Rumpf-Ringe)
	var mesh: ArrayMesh = _cache.get(key)
	if mesh == null:
		mesh = _mesh(key, _torso(torso, female))
	_attach(upper, mesh, s)


## Bein: Knieplatten, Stiefelschaft und Schnallen am Knie-Drehpunkt (lokal), side -1 links / 1 rechts – ohne Leuchtnaht (Kopf).
static func add_leg(knee: Node3D, side: float, female: bool, s: float, shin_r: Vector2) -> void:
	var key := "knee_%d_%s" % [int(side), female]
	var mesh: ArrayMesh = _cache.get(key)
	if mesh == null:
		mesh = _mesh(key, _knee(side, shin_r))
	_attach(knee, mesh, s)


## Kopf: um den Kopfmittelpunkt head_at (Figuren-Koordinaten), head_scale wie Kopf und Haare (Frauen kleiner).
static func add_head(head: Node3D, head_at: Vector3, head_scale: Vector3, s: float) -> void:
	var mesh: ArrayMesh = _cache.get("head")
	if mesh == null:
		mesh = _mesh("head", _head())
	_attach(head, mesh, s, head_at, head_scale)


## Isolierter Stulpenhandschuh statt der bloßen Hand (übernommen aus dem verworfenen Netrunner-Entwurf): Fäustling von
## figure_meshes.hand plus weite Stulpe über den unteren Unterarm, EIN Mesh, das der Builder statt der Hand mit dem
## Handschuh-Material (GLOVE, matt) einsetzt – also kein Teil mehr als vorher. Gebaut über FigureMeshes.build: Detailstufen und
## Eckpunktdaten für den Staub des Molecular Dissolvers wie jedes Körperteil. Koordinaten der Hand (Handgelenk y = 0, hängt nach
## unten); forearm_r wie im Builder (oben am Ellbogen, unten am Handgelenk), female: Frauenhände sind auf 0,9 skaliert – die
## Stulpe rechnet das heraus.
static func glove_mesh(forearm_r: Vector2, female: bool) -> ArrayMesh:
	var key := "tech_glove_%s" % female
	if FigureMeshes._cache.has(key):
		return FigureMeshes._cache[key]
	var hs := 0.9 if female else 1.0
	var hand: Array = FigureMeshes.arrays_of[FigureMeshes.hand()]
	var palm := {"v": hand[0], "n": hand[1], "i": hand[2]}
	var rings := []
	# [Höhe über dem Handgelenk (m), Anteil zum Ellbogen (Unterarmradius), Aufschlag]; der letzte Ring biegt nach innen auf den Arm
	for row: Vector3 in [Vector3(-0.012, 0.0, 0.006), Vector3(0.025, 0.09, 0.009), Vector3(0.07, 0.26, 0.015),
			Vector3(0.105, 0.39, 0.019), Vector3(0.112, 0.41, 0.004)]:
		var r := lerpf(forearm_r.y, forearm_r.x, row.y)
		rings.append([row.x / hs, (r + row.z) / hs, (r * 1.1 + row.z) / hs, 0.0, 2.4])
	return FigureMeshes.build(key, [palm, FigureMeshes.sheet(rings)])


## Der LINKE Isolierhandschuh dieser Figur (das Teil am linken Unterarm, rig "elbows"[0]) – oder null, wenn sie keinen trägt
## (Fraktionsmann, ungetarnter Agent, Prüffigur ohne Rig). Seit es keinen Koffer mehr gibt (Kopf), wirft er das Holo-
## Diagnosebild (power_repair.holo_keep); wer keinen trägt, arbeitet ohne Holo. Erkannt am GETEILTEN Handschuh-Mesh statt an
## einem Meta: Ein Klon dupliziert nur Knoten (Meshes bleiben geteilt), das Rig der Kopie zeigt auf deren Unterarm – so trägt
## auch der als Techniker geklonte Agent den Projektor, und mit dem eigenen Körper zurück ist er von selbst weg. Ein paar Kinder
## eines Knotens je Bild und Arbeitendem.
static func gauntlet(person) -> MeshInstance3D:
	if person == null or not is_instance_valid(person):
		return null
	var rig: Variant = person.get("rig")
	if not (rig is Dictionary):
		return null
	var elbows: Variant = (rig as Dictionary).get("elbows")
	if not (elbows is Array) or (elbows as Array).is_empty():
		return null
	var left: Variant = (elbows as Array)[0]
	if not (left is Node3D) or not is_instance_valid(left):
		return null
	var male: Variant = FigureMeshes._cache.get("tech_glove_false")
	var female: Variant = FigureMeshes._cache.get("tech_glove_true")
	if male == null and female == null:
		return null   # noch nie ein Techniker gebaut
	for child in (left as Node3D).get_children():
		if child is MeshInstance3D:
			var mesh: Mesh = (child as MeshInstance3D).mesh
			if mesh != null and (mesh == male or mesh == female):
				return child as MeshInstance3D
	return null


## Weltpunkt des Projektors auf der Stulpe des Handschuhs g (gauntlet): über dem Handgelenk zum Ellbogen hin, mit der Figur
## skaliert (die Teil-Transformation trägt Körper- und Frauenmaßstab).
static func projector_point(g: MeshInstance3D) -> Vector3:
	return g.global_transform * Vector3(0.0, PROJECTOR_UP, 0.0)


# ==============================================================================
#  RUMPF
# ==============================================================================

static func _torso(torso: Array, female: bool) -> Array:
	var parts: Array = []
	var top_y := float(torso[torso.size() - 2][0])     # Schulteransatz
	var narrow := 0.03 if female else 0.0
	# Halsdichtung
	_put(parts, FigureMeshes.sheet([[1.455, 0.088, 0.076, 0.0], [1.5, 0.074, 0.067, 0.0], [1.545, 0.066, 0.062, 0.0]]),
		RUBBER, 0.0, 0.85)
	# Rucksackgurte über die Schultern (Brust bis Rücken): schlichtes Gurtband. Die Leuchtlinien darin und die Seitennähte am Overall
	# sind weg (Kopf: weniger auffällig) – aus der Draufsicht waren sie zwei Bernsteinbögen, das Erkennungsmuster der Neonfigur.
	var strap_ys := [1.06, 1.16, 1.26, 1.34, 1.4, top_y - 0.02]
	for arc: Vector2 in [Vector2(20.0, 38.0), Vector2(322.0, 340.0), Vector2(142.0, 160.0), Vector2(200.0, 218.0)]:
		_put(parts, _on_loft(torso, strap_ys, 0.012, arc.x, arc.y), WEBBING, 0.0, 0.9)
	var top := FigureMeshes._ring_at(torso, top_y - 0.02)
	var across := float(top[1]) * sin(deg_to_rad(29.0))
	for side: float in [-1.0, 1.0]:
		_put(parts, _dot(Vector3(side * across, top_y + 0.004, float(top[3])), Vector3(0.05, 0.034, float(top[2]) * 2.05)),
			WEBBING, 0.0, 0.9)
	_shoulder_plates(parts, narrow)
	_tool_belt(parts, torso)
	# Brustgerät links: dunkles Gehäuse mit erloschener Anzeige (nur aus der Nähe ein Detail, kein Leuchtfleck auf der Brust)
	var chest := FigureMeshes._ring_at(torso, 1.3)
	var front := -float(chest[2]) + float(chest[3])
	_put(parts, _xf(_rbox(Vector3(0.085, 0.06, 0.026), 6.0), Basis.IDENTITY, Vector3(-0.075, 1.3, front - 0.016)), GUNMETAL, 0.0,
		0.3, 0.55)
	_put(parts, _xf(_rbox(Vector3(0.06, 0.034, 0.006)), Basis.IDENTITY, Vector3(-0.075, 1.302, front - 0.031)), GLASS, 0.0, 0.2,
		0.3)
	_backpack(parts, torso)
	return parts


## Schulterplatten (aus dem verworfenen Mechaniker-Entwurf, aber klein und flach – dessen große Panzer gehören bildsprachlich
## Polizei und Miliz): je Seite zwei gestaffelte, facettierte Platten, oben eine DÜNNE Bernstein-Kante (EDGE, 1,5 cm – vorher
## 3 cm und fast an der Glow-Schwelle; schmaler deckt sie einen Bildpunkt nur teilweise und liest sich aus der Spielkamera als
## warmer Schimmer statt als Leuchtbalken). Die Schulterlampe (heißer Punkt) ist weg.
static func _shoulder_plates(parts: Array, narrow: float) -> void:
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * (0.204 - narrow), 1.508, 0.0)
		var tilt := Basis(Vector3.BACK, -side * 0.42)
		var upper_size := Vector3(0.125, 0.024, 0.155)
		_put(parts, _xf(_facet_plate(upper_size), tilt, at), PLATE, 0.0, 0.3, 0.5)
		_put(parts, _xf(_facet_plate(Vector3(0.09, 0.018, 0.13)), Basis(Vector3.BACK, -side * 0.85),
			at + Vector3(side * 0.052, -0.04, 0.0)), GUNMETAL, 0.0, 0.3, 0.55)
		_put(parts, _xf(_rbox(Vector3(0.015, 0.006, 0.1), 6.0), tilt, at + tilt * Vector3(side * 0.038, upper_size.y * 0.5 + 0.002, 0.0)),
			AMBER, EDGE)


## Schmaler Werkzeuggürtel (aus dem Mechaniker-Entwurf, ohne dessen Panzerweste): Gurt mit stumpfer Schnalle, zwei kantige Taschen
## vorn, eine hinten, Schraubenschlüssel links hinten; rechts hinten die KABELTROMMEL (aus dem Netrunner-Entwurf), ohne Leuchtring
## und ohne Leuchtkerbe. Das Werkzeug hängt hier – seit es keinen Koffer mehr gibt, trägt der Techniker nichts in der Hand.
static func _tool_belt(parts: Array, torso: Array) -> void:
	_belt(parts, torso, 1.0, 0.055, WEBBING)
	var hip := FigureMeshes._ring_at(torso, 1.0)
	_put(parts, _xf(_rbox(Vector3(0.05, 0.04, 0.014), 6.0), Basis.IDENTITY, Vector3(0.0, 1.0, -float(hip[2]) - 0.02 + float(hip[3]))),
		GUNMETAL, 0.0, 0.3, 0.55)
	_put(parts, _xf(_rbox(Vector3(0.03, 0.022, 0.006), 6.0), Basis.IDENTITY,
		Vector3(0.0, 1.0, -float(hip[2]) - 0.029 + float(hip[3]))), CHROME, 0.0, 0.45, 0.7)
	for deg: float in [-52.0, 52.0, 180.0]:
		_pouch(parts, torso, 0.99, deg, Vector3(0.07, 0.085, 0.042), 0.02, GUNMETAL if deg > 90.0 else WEBBING)
	# Schraubenschlüssel am Gürtel links hinten
	var w := deg_to_rad(-128.0)
	var wrench := Vector3(sin(w) * (float(hip[1]) + 0.028), 0.93, -cos(w) * (float(hip[2]) + 0.028) + float(hip[3]))
	_put(parts, _tube([wrench + Vector3(0.0, 0.075, 0.0), wrench + Vector3(0.0, -0.11, 0.008)], 0.01, 6), CHROME, 0.0, 0.3, 0.8)
	_put(parts, _xf(_rbox(Vector3(0.05, 0.046, 0.015), 6.0), Basis(Vector3.UP, -w), wrench + Vector3(0.0, -0.13, 0.01)), CHROME, 0.0,
		0.3, 0.8)
	# Kabeltrommel rechts hinten (150°: neben dem schwingenden Arm wäre sie im Weg)
	var deg := deg_to_rad(150.0)
	var out := Vector3(sin(deg), 0.0, -cos(deg))
	var ring := FigureMeshes._ring_at(torso, 0.95)
	var spool := Vector3(sin(deg) * float(ring[1]), 0.95, -cos(deg) * float(ring[2]) + float(ring[3])) + out * 0.05
	var axis := _along(out)
	_put(parts, _xf(_cyl(0.072, 0.012, 14), axis, spool - out * 0.022), GUNMETAL, 0.0, 0.3, 0.55)
	_put(parts, _xf(_cyl(0.056, 0.034, 14), axis, spool), CABLE, 0.0, 0.75)
	_put(parts, _xf(_cyl(0.072, 0.012, 14), axis, spool + out * 0.022), GUNMETAL, 0.0, 0.3, 0.55)
	# Kabel von der Trommel hoch zum Akku (Anschluss unten rechts)
	var pack := _pack_center(torso)
	_put(parts, _tube([spool + Vector3(-0.02, 0.04, 0.0), spool + Vector3(-0.05, 0.1, 0.02), pack + Vector3(0.075, -0.17, -0.01),
		pack + Vector3(0.075, -0.125, 0.0)], 0.008, 6), RUBBER, 0.0, 0.6)


## Mitte des Akku-Rucksacks (Figuren-Koordinaten): flach am Rücken, knapp hinter dem Rumpf
static func _pack_center(torso: Array) -> Vector3:
	var back := FigureMeshes._ring_at(torso, 1.28)
	return Vector3(0.0, 1.27, float(back[2]) + float(back[3]) + 0.052)


## AKKU-RUCKSACK (Kraftzelle), KOMPAKT (Kopf: weniger auffällig): flaches, kantiges Gehäuse (0,23 × 0,26 × 0,08 m statt
## 0,27 × 0,33 × 0,12 – vorher ragte es aus der Draufsicht als Kasten über die Schultern), drei dunkle Zellrippen, ein matt
## aufgedruckter BLITZ (das Zeichen der Stromwerker – nur aus der Nähe), EINE ruhige Statusdiode oben rechts, eine kurze, dünne
## Antenne ohne Leuchtspitze. Keine Leuchtzellen, keine Cyan-Anzeige, keine Leuchtkante mehr.
static func _backpack(parts: Array, torso: Array) -> void:
	var pack := _pack_center(torso)
	_put(parts, _xf(_faceted([[-0.13, 0.1, 0.033, 0.0, 4.0], [-0.118, 0.115, 0.04, 0.0, 4.0], [0.115, 0.115, 0.04, 0.0, 4.0],
		[0.13, 0.098, 0.031, 0.0, 4.0]], 8, 22.5), Basis.IDENTITY, pack), GUNMETAL, 0.0, 0.32, 0.5)
	_put(parts, _xf(_rbox(Vector3(0.21, 0.022, 0.085), 6.0), Basis.IDENTITY, pack + Vector3(0.0, -0.112, 0.0)), PLATE, 0.0, 0.35,
		0.45)
	var face := 0.042
	for k in 3:
		_put(parts, _xf(_rbox(Vector3(0.05, 0.026, 0.01)), Basis.IDENTITY, pack + Vector3(-0.045, -0.06 + 0.04 * k, face - 0.001)),
			RUBBER, 0.0, 0.55)
	var bolt: Array = []
	for pt: Vector2 in [Vector2(0.07, 0.03), Vector2(0.048, -0.012), Vector2(0.066, -0.012), Vector2(0.044, -0.06)]:
		bolt.append(pack + Vector3(pt.x, pt.y, face + 0.002))
	_put(parts, _tube(bolt, 0.0055, 5), PAINT, 0.0, 0.8)
	_put(parts, _dot(pack + Vector3(0.07, 0.085, face + 0.002), Vector3(0.012, 0.012, 0.008)), AMBER, LED)
	var foot := pack + Vector3(0.075, 0.125, 0.018)
	_put(parts, _xf(_cyl(0.011, 0.02, 8), Basis.IDENTITY, foot + Vector3(0.0, 0.008, 0.0)), PLATE, 0.0, 0.3, 0.6)
	_put(parts, _tube([foot, foot + Vector3(0.002, 0.1, 0.005), foot + Vector3(0.005, 0.18, 0.01)], 0.004, 5), RUBBER, 0.0, 0.4, 0.3)


# ==============================================================================
#  KOPF, BEINE
# ==============================================================================

## Visier-Halbhelm: Schale über Schädel, Ohren und Nacken, vorn offen (Kinn und Mund bleiben sichtbar – unterscheidet ihn von den
## Polizeihelmen mit Vollvisier und macht ihn menschlich); gedämpftes Bernstein-Visier (VISOR, keine Scheitelleiste mehr – aus der
## Draufsicht war sie die hellste Linie der Figur), kantiges Funkmodul rechts, hinten Kühlrippenblock und Kabelauslass (damit er
## als Arbeitshelm liest und nicht als glatte Motorrad-Kuppel).
static func _head() -> Array:
	var parts: Array = []
	var rings := [[-0.05, 0.118, 0.13, 0.02, 2.4], [-0.012, 0.12, 0.131, 0.014, 2.3], [0.03, 0.121, 0.132, 0.012, 2.3],
		[0.062, 0.117, 0.128, 0.012], [0.1, 0.1, 0.111, 0.013], [0.13, 0.066, 0.074, 0.013], [0.149, 0.004, 0.004, 0.013]]
	_put(parts, FigureMeshes.sheet(rings, 62.0, 298.0, false, false, Vector3.ZERO, 0.0, 0, 3), GUNMETAL, 0.0, 0.32, 0.5)
	_put(parts, FigureMeshes.sheet(rings, 0.0, 360.0, false, false, Vector3.ZERO, 0.0, 3, 6), GUNMETAL, 0.0, 0.32, 0.5)
	# Visier: schmales Band vor den Augen, zieht unter die Helmseiten
	_put(parts, FigureMeshes.sheet([[0.008, 0.106, 0.122, 0.003], [0.026, 0.108, 0.125, 0.004], [0.044, 0.108, 0.125, 0.005]],
		-64.0, 64.0), AMBER, VISOR)
	# Funkmodul rechts: kantiger Block; links ein kurzer Antennenstummel
	_put(parts, _xf(_faceted([[-0.036, 0.017, 0.042, 0.0, 4.0], [0.036, 0.017, 0.042, 0.0, 4.0]], 8, 22.5), Basis.IDENTITY,
		Vector3(0.134, 0.004, 0.016)), PLATE, 0.0, 0.3, 0.5)
	_put(parts, _tube([Vector3(-0.122, 0.02, 0.03), Vector3(-0.13, 0.09, 0.05)], 0.006, 6), RUBBER, 0.0, 0.4, 0.3)
	# Hinten: Kühlrippenblock und Kabelauslass in den Kragen
	_put(parts, _xf(_rbox(Vector3(0.075, 0.048, 0.022), 6.0), Basis.IDENTITY, Vector3(0.0, 0.036, 0.15)), PLATE, 0.0, 0.3, 0.5)
	for k in 3:
		_put(parts, _xf(_rbox(Vector3(0.068, 0.006, 0.012), 6.0), Basis.IDENTITY, Vector3(0.0, 0.021 + 0.015 * k, 0.163)), GUNMETAL,
			0.0, 0.3, 0.6)
	_put(parts, _tube([Vector3(0.035, -0.015, 0.138), Vector3(0.04, -0.055, 0.13), Vector3(0.045, -0.1, 0.105)], 0.008, 6), RUBBER,
		0.0, 0.6)
	return parts


## Knie (lokal am Knie-Drehpunkt, Unterschenkel hängt nach unten, vorn = -Z): zwei gestaffelte facettierte Knieplatten, klobiger
## Stiefelschaft bis zur Wadenmitte (aus dem Mechaniker-Entwurf), Schnallen außen. Keine Leuchtnaht am Schienbein und keine Kerbe
## am Schaftrand mehr (Kopf: weniger auffällig) – an den Beinen leuchtet nichts.
static func _knee(side: float, shin_r: Vector2) -> Array:
	var parts: Array = []
	var to_front := Basis(Vector3.RIGHT, -PI * 0.5)   # Plattenoberseite (+Y) zeigt nach vorn (-Z)
	_put(parts, _xf(_facet_plate(Vector3(0.1, 0.022, 0.11)), to_front, Vector3(0.0, -0.012, -(shin_r.x * 0.9 + 0.012))),
		PLATE, 0.0, 0.3, 0.5)
	_put(parts, _xf(_facet_plate(Vector3(0.08, 0.016, 0.065)), Basis(Vector3.RIGHT, -PI * 0.5 + 0.3),
		Vector3(0.0, -0.085, -(shin_r.x * 0.95 + 0.006))), GUNMETAL, 0.0, 0.3, 0.55)
	# Stiefelschaft (sitzt über dem Stiefel, Fußgröße FOOT_SCALE)
	var r := shin_r.y
	var mid := lerpf(shin_r.x, r, 0.6)
	var boot := [[-0.43, r + 0.03, r * 1.15 + 0.034, -0.004, 2.6], [-0.36, r + 0.032, r * 1.15 + 0.034, 0.0, 2.6],
		[-0.25, mid + 0.024, mid * 1.2 + 0.026, 0.004, 2.6]]
	_put(parts, FigureMeshes.sheet(boot, 0.0, 360.0, true, false), BOOT, 0.0, 0.85)
	var o := 1.0 if side > 0.0 else -1.0
	for y: float in [-0.3, -0.38]:
		_put(parts, _xf(_rbox(Vector3(0.012, 0.018, 0.04)), Basis.IDENTITY, Vector3(o * (r + 0.034), y, 0.0)), CHROME, 0.0, 0.4, 0.7)
	return parts


# ==============================================================================
#  GEMEINSAME TEILE
# ==============================================================================

## Kleines Ellipsoid (Dioden, Schulterstege) mit Durchmessern size um center – leichte Fassung (FigureMeshes.blob hat ~400
## Eckpunkte, hier 50).
static func _dot(center: Vector3, size: Vector3) -> Dictionary:
	var rings := []
	for k: float in [-1.0, -0.7, 0.0, 0.7, 1.0]:
		var r := sqrt(maxf(1.0 - k * k, 0.0))
		rings.append([k * 0.5, maxf(r * 0.5, 0.004), maxf(r * 0.5, 0.004)])
	return _xf(_lite(rings, 0.0, 360.0, 9), Basis.from_scale(size), center)


## Basis, deren Y-Achse nach dir zeigt (Zylinder, Lampen, Trommel ausrichten; rechtshändig)
static func _along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)


## Gürtel als Band um den Rumpf in Höhe y
static func _belt(parts: Array, torso: Array, y: float, height: float, color: Color) -> void:
	_put(parts, _on_loft(torso, [y - height * 0.5, y + height * 0.5], 0.013, 0.0, 360.0), color, 0.0, 0.85)


## Kantige Tasche am Gürtel beim Winkel deg (0 = vorn, 90 = rechts), außen auf der Rumpfform
static func _pouch(parts: Array, torso: Array, y: float, deg: float, size: Vector3, out: float, color: Color) -> void:
	var ring := FigureMeshes._ring_at(torso, y)
	var a := deg_to_rad(deg)
	var pos := Vector3(sin(a) * (float(ring[1]) + out), y - size.y * 0.25, -cos(a) * (float(ring[2]) + out) + float(ring[3]))
	_put(parts, _xf(_rbox(size, 6.0, 0.22), Basis(Vector3.UP, -a), pos), color, 0.0, 0.85)
	# Deckel als zweite, etwas breitere Lage oben (aus der Draufsicht eine harte Kante)
	_put(parts, _xf(_rbox(Vector3(size.x + 0.008, 0.022, size.z + 0.006), 6.0), Basis(Vector3.UP, -a),
		pos + Vector3(0.0, size.y * 0.5 - 0.008, 0.0)), color, 0.0, 0.8)


# ==============================================================================
#  GEOMETRIE
# ==============================================================================

## Eine Fläche einfärben (Eckpunktfarbe, siehe tech_gear.gdshader) und anhängen. glow: Anteil von GLOW_MAX (0 = Stoff/Panzer),
## blink: Diode im Doppeltakt.
static func _put(parts: Array, part: Dictionary, color: Color, glow := 0.0, rough := 0.7, metal := 0.0, blink := false) -> void:
	var count := (part["v"] as PackedVector3Array).size()
	var g := clampf(glow, 0.0, 1.0)
	var a := (0.5 - g * 0.5) if (blink and g > 0.0) else (1.0 - g * 0.5)
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(Color(clampf(color.r, 0.0, 1.0), clampf(color.g, 0.0, 1.0), clampf(color.b, 0.0, 1.0), a))
	var uv := PackedVector2Array()
	uv.resize(count)
	uv.fill(Vector2(rough, metal))
	part["c"] = colors
	part["uv"] = uv
	parts.append(part)


## Teile zu EINEM Mesh (eine Fläche, ohne Detailstufen – siehe Kopf).
static func _mesh(key: String, parts: Array) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for part: Dictionary in parts:
		var offset := v.size()
		v.append_array(part["v"])
		n.append_array(part["n"])
		c.append_array(part["c"])
		uv.append_array(part["uv"])
		for i: int in (part["i"] as PackedInt32Array):
			idx.append(i + offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = mesh
	return mesh


## Mesh an einen Drehpunkt hängen (wie humanoid_builder._part): at in Figuren-Koordinaten bzw. lokal am Gelenk.
static func _attach(parent: Node3D, mesh: Mesh, s: float, at := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material()
	var origin: Vector3 = parent.get_meta("figure_origin", Vector3.ZERO)
	part.position = (at - origin) * s
	part.scale = size * s
	parent.add_child(part)
	return part


static func _xf(part: Dictionary, basis: Basis, at: Vector3) -> Dictionary:
	return FigureMeshes.transformed(part, Transform3D(basis, at))


## Schmales Band auf einer Loft-Form (Rumpfringe): Querschnitte bei ys, um lift geweitet, Bogen arc_from..arc_to (Grad).
## Leichte Fassung (_lite): die Querschnitte kommen schon dicht aus _ring_at, ein 3-cm-Streifen braucht keine 20 Ecken.
static func _on_loft(rings: Array, ys: Array, lift: float, arc_from: float, arc_to: float) -> Dictionary:
	var out := []
	for y: float in ys:
		out.append(FigureMeshes._lifted(FigureMeshes._ring_at(rings, y), lift))
	return _lite(out, arc_from, arc_to, _sides_for(arc_from, arc_to))


## Ecken für einen Bogen: etwa alle 7,5 Grad eine, mindestens 2
static func _sides_for(arc_from: float, arc_to: float) -> int:
	return maxi(2, ceili(absf(arc_to - arc_from) / 7.5))


## Leichte Loft-Fläche ohne Catmull-Rom-Verfeinerung (die Querschnitte werden genommen, wie sie sind): rings wie FigureMeshes.sheet
## ([y, halbe Breite, halbe Tiefe, Versatz, Eckigkeit]), sides Ecken über den Bogen; caps: Deckel unten/oben (nur geschlossene Ringe).
## Für Leisten, Gurte und kleine Kästen – FigureMeshes.sheet baut immer 20 Ecken und dreifach verfeinert (gemessen: eine Ausrüstung
## hatte damit 12 700 Eckpunkte, ohne sichtbaren Unterschied aus der Spielkamera). Weiche Normalen.
static func _lite(rings: Array, arc_from: float, arc_to: float, sides: int, caps := false) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var cols := sides + 1
	var closed := absf(arc_to - arc_from) >= 359.9
	var profile: Array[PackedFloat32Array] = []
	for ring: Variant in rings:
		profile.append(ring if ring is PackedFloat32Array else FigureMeshes._ring(ring))
	for ring in profile:
		for c in cols:
			v.append(FigureMeshes._point(ring, deg_to_rad(lerpf(arc_from, arc_to, float(c) / sides)), 0.0))
	var rows := profile.size()
	n.resize(v.size())
	for r in rows:
		var center := Vector3(0.0, profile[r][0], profile[r][3])
		for c in cols:
			var i := r * cols + c
			var c_prev := c - 1 if c > 0 else (sides - 1 if closed else 0)
			var c_next := c + 1 if c < sides else (1 if closed else sides)
			var du := v[r * cols + c_next] - v[r * cols + c_prev]
			var dv := v[mini(r + 1, rows - 1) * cols + c] - v[maxi(r - 1, 0) * cols + c]
			var normal := du.cross(dv)
			var outward := v[i] - center
			if normal.length_squared() < 1e-14:
				normal = outward
			if normal.dot(outward) < 0.0:
				normal = -normal
			n[i] = normal.normalized()
	for r in rows - 1:
		for c in sides:
			var a := r * cols + c
			_tri(v, n, idx, a, a + 1, a + cols)
			_tri(v, n, idx, a + 1, a + cols + 1, a + cols)
	if caps and closed:
		for end: int in [0, rows - 1]:
			var up := profile[end][0] > profile[1 if end == 0 else rows - 2][0]
			var normal := Vector3.UP if up else Vector3.DOWN
			var center := v.size()
			v.append(Vector3(0.0, profile[end][0], profile[end][3]))
			n.append(normal)
			var rim := v.size()
			for c in cols:
				v.append(v[end * cols + c])
				n.append(normal)
			for c in sides:
				_tri(v, n, idx, center, rim + c, rim + c + 1)
	return {"v": v, "n": n, "i": idx}


## FACETTIERTER Körper mit harten Kanten: jede Seitenfläche bekommt eigene Eckpunkte mit ihrer Flächennormale (Platten, Akku,
## Funkmodul – „kantig, technisch“; _lite rundet die Kanten weich). rings wie _lite (geschlossen, Querschnitte entlang Y), sides
## Ecken, first_deg Winkel der ersten Ecke (22,5 bei 8 Ecken: gerade Vorder- und Seitenkanten), Deckel oben und unten.
static func _faceted(rings: Array, sides: int, first_deg: float) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var profile: Array[PackedFloat32Array] = []
	for ring: Array in rings:
		profile.append(FigureMeshes._ring(ring))
	var corners: Array = []
	for ring in profile:
		var row: Array[Vector3] = []
		for c in sides:
			row.append(FigureMeshes._point(ring, deg_to_rad(first_deg + 360.0 * float(c) / float(sides)), 0.0))
		corners.append(row)
	for r in profile.size() - 1:
		var low: Array[Vector3] = corners[r]
		var high: Array[Vector3] = corners[r + 1]
		var axis := Vector3(0.0, (profile[r][0] + profile[r + 1][0]) * 0.5, (profile[r][3] + profile[r + 1][3]) * 0.5)
		for c in sides:
			var a := low[c]
			var b := low[(c + 1) % sides]
			var d := high[(c + 1) % sides]
			var e := high[c]
			var normal := (b - a).cross(e - a)
			if normal.length_squared() < 1e-14:
				normal = (d - e).cross(e - a)
			var mid := (a + b + d + e) * 0.25
			if normal.dot(mid - axis) < 0.0:
				normal = -normal
			normal = normal.normalized()
			var base := v.size()
			for p: Vector3 in [a, b, d, e]:
				v.append(p)
				n.append(normal)
			_tri(v, n, idx, base, base + 1, base + 2)
			_tri(v, n, idx, base, base + 2, base + 3)
	for end: int in [0, profile.size() - 1]:
		var up := end != 0
		var normal := Vector3.UP if up else Vector3.DOWN
		var center := v.size()
		v.append(Vector3(0.0, profile[end][0], profile[end][3]))
		n.append(normal)
		var rim := v.size()
		var row: Array[Vector3] = corners[end]
		for p: Vector3 in row:
			v.append(p)
			n.append(normal)
		for c in sides:
			_tri(v, n, idx, center, rim + c, rim + (c + 1) % sides)
	return {"v": v, "n": n, "i": idx}


## Flache, facettierte Platte (Schulter, Knie): size.x breit, size.y dick (Oberseite +Y), size.z tief; oben umlaufend abgeschrägt.
static func _facet_plate(size: Vector3) -> Dictionary:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var bevel := minf(hx, hz) * 0.3
	return _faceted([[-hy, hx, hz, 0.0, 4.0], [hy * 0.15, hx, hz, 0.0, 4.0], [hy, hx - bevel, hz - bevel, 0.0, 4.0]], 8, 22.5)


## Abgerundeter Kasten um den Ursprung (Superellipsen-Querschnitte entlang Y, Fase oben und unten), sq: Eckigkeit.
static func _rbox(size: Vector3, sq := 4.0, bevel := 0.16) -> Dictionary:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := minf(minf(hx, hz), hy) * bevel * 2.0
	b = minf(b, hy * 0.45)
	var rings := [[-hy, hx - b, hz - b, 0.0, sq], [-hy + b, hx, hz, 0.0, sq], [hy - b, hx, hz, 0.0, sq], [hy, hx - b, hz - b, 0.0, sq]]
	return _lite(rings, 0.0, 360.0, 16, true)


## Zylinder um den Ursprung entlang Y (Höhe length), sides Ecken – eigene Fassung mit wenigen Ecken für Kleinteile.
static func _cyl(radius: float, length: float, sides := 12) -> Dictionary:
	return _tube([Vector3(0.0, -length * 0.5, 0.0), Vector3(0.0, length * 0.5, 0.0)], radius, sides, true)


## Rohr entlang points (Kabel, Antennen, Leuchtrohre): Kreise mit radius und sides Ecken, Rahmen mitgeführt (verdreht sich nicht).
## caps: Enden verschlossen.
static func _tube(points: Array, radius: float, sides := 6, caps := true) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var count := points.size()
	var cols := sides + 1
	var side := Vector3.ZERO
	var tangents: Array[Vector3] = []
	for k in count:
		var p: Vector3 = points[k]
		var a: Vector3 = points[maxi(k - 1, 0)]
		var b: Vector3 = points[mini(k + 1, count - 1)]
		var t := (b - a).normalized()
		tangents.append(t)
		if k == 0:
			var ref := Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			side = t.cross(ref).normalized()
		else:
			side = (side - t * side.dot(t)).normalized()
		var up := side.cross(t)
		for j in cols:
			var ang := TAU * float(j) / sides
			var dir := side * cos(ang) + up * sin(ang)
			v.append(p + dir * radius)
			n.append(dir)
	for k in count - 1:
		for j in sides:
			var a0 := k * cols + j
			_tri(v, n, idx, a0, a0 + 1, a0 + cols)
			_tri(v, n, idx, a0 + 1, a0 + cols + 1, a0 + cols)
	if caps:
		for end: int in [0, count - 1]:
			var normal: Vector3 = -tangents[0] if end == 0 else tangents[count - 1]
			var center := v.size()
			v.append(points[end])
			n.append(normal)
			var rim := v.size()
			for j in cols:
				v.append(v[end * cols + j])
				n.append(normal)
			for j in sides:
				_tri(v, n, idx, center, rim + j, rim + j + 1)
	return {"v": v, "n": n, "i": idx}


## Dreieck mit der Vorderseite nach außen (Godot: Vorderseite im Uhrzeigersinn, die Rechte-Hand-Normale zeigt nach INNEN).
static func _tri(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, a: int, b: int, c: int) -> void:
	var face := (v[b] - v[a]).cross(v[c] - v[a])
	if face.dot(n[a] + n[b] + n[c]) > 0.0:
		idx.append_array(PackedInt32Array([a, c, b]))
	else:
		idx.append_array(PackedInt32Array([a, b, c]))
