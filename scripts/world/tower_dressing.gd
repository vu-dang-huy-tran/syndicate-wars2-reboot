extends RefCounted
## tower_dressing.gd – Der FUTURISTISCHE DETAILPASS für Hochhäuser (ab MIN_HEIGHT 18 m).
##
## WARUM. Gemessen vor diesem Pass: 289 Häuser über 18 m trugen im Mittel 45 Meshes – Rohre, Balkone,
## Klimageräte, Dachkram. Alles davon ist KLEINER als eine Etage und geht aus 12–70 m Kameraabstand bei
## halber Renderauflösung im Fensterraster unter; übrig blieb eine Kiste mit Fassade. Was aus dieser Distanz
## trägt, sind drei Dinge: die SILHOUETTE (Krone, Masten, Auskragungen), die LICHTSIGNATUR (Bänder, Spines,
## Ringe) und WIEDERHOLUNG (Lamellen, Etagenleisten, Strebepfeiler). Genau die baut dieser Pass – und zwar in
## sieben STILEN, damit die Skyline nicht gestempelt aussieht: Krone, Spine, Lamellen, Ringe, Kanten, Decks,
## Festung. Jeder Turm bekommt seinen Stil, dessen Kernbausteine und ein bis zwei Extras; Bautyp und Viertel
## verschieben die Wahl (Datenfestung immer Festung, Klinik weiß und ohne Neon, Finanzviertel mehr Kronen).
##
## DREI HARTE REGELN, die überall in dieser Datei gelten:
##  1. KEIN ZUG aus dem Stadt-RNG. Alles Zufällige kommt aus einem PRIVATEN Würfel, der aus der Gebäudeposition
##     gesät ist (SEED_OFFSET 9311). Dasselbe Haus bekommt bei jedem Start dieselbe Krone, und die
##     Zufallsfolge der Stadt (und damit der NavMesh-Fingerabdruck) bleibt Zug für Zug dieselbe.
##  2. KEINE Light3D, KEINE Kollision. Die Bildrate hängt an der Zahl sichtbarer Lichter; hier leuchtet alles
##     über Emissionsmaterial (dünne Leisten 2–3, Flächen ≤ 1,6, Warnpunkte 6). Kollision würde ins NavMesh
##     gebacken und den Fingerabdruck der Stadt verändern – darum sind Poller und Säulen reine Optik.
##  3. DAS DACH BLEIBT BEGEHBAR. Bekommt ein Haus einen Dachzugang (rooftop.gd), steht auf der Deckfläche
##     nichts Neues: Kronen sitzen AUSSEN vor der Fassade, Masten auf einer Konsole an der Rückecke, Ringe
##     schweben über Kopfhöhe (Rooftop.HEAD_ROOM 2,0), und deck_blockers() findet nichts, was es sperren
##     müsste. Zur Kamera hin (+X/+Z) bleibt jede Krone niedrig (FASCIA_FRONT_TOP): Dort stehen die Posten
##     aus lookouts.gd 1,15 m hinter der Kante, und eine 2,4-m-Wand davor versteckte ihnen die Beine.
##     Die hohe Kronenwand steht deshalb immer HINTEN (-X/-Z) – Bühnenbild: Kulisse hinten, Spielfläche vorn.
##
## Wiederholte Teile (Bänder, Leisten, Lamellen, Poller, Masten) sind MultiMeshInstance3D – ein Draw Call je
## Reihe statt einem je Stück. Meshes kommen aus dem MeshFactory-Cache in FESTEN Maßen (0,5-m-Raster oder
## Konstanten), Materialien aus den MaterialLibrary-Caches; nichts davon wird nachträglich verändert.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LightAnimator = preload("res://scripts/effects/light_animator.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")   # nur für die props-Anmeldung
const Districts = preload("res://scripts/data/districts.gd")
const DistrictLighting = preload("res://scripts/world/district_lighting.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")

## Ab dieser Höhe des Hauptkörpers ist ein Haus ein Hochhaus und bekommt den Pass.
const MIN_HEIGHT := 18.0
## Eigener Würfel. Belegt sind sonst 4242, 5519, 7001, 7103, 7211, 7331, 7717, 7823, 7919, 8081, 8117,
## 8231, 8353, 8419, 9137 – 9311 ist neu und gehört dieser Datei.
const SEED_OFFSET := 9311

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
## Seiten, die zur Kamera zeigen (sie steht bei +X/+Z) – dieselbe Liste wie in lookouts.gd CAMERA_SIDES.
const CAMERA_SIDES := [Vector3.RIGHT, Vector3.BACK]

enum Style { KRONE, SPINE, LAMELLEN, RINGE, KANTEN, DECKS, FESTUNG }

## Kernbausteine je Stil. Die Reihenfolge ist Absicht: Was Fassadenfläche BELEGT (Aufzugsröhre, Lamellen,
## Auskragungen), kommt zuerst, damit die Nachzügler (Spines, Decks, Brückenstummel) über _free() ausweichen.
## Ringbänder ("bands") fragen _free() seit dem Turmfuß-Paket NICHT mehr (Config.tower_bands_on): Sie meiden nur die
## Lamellenseite und laufen sonst durch (siehe _bands). Der Brückenstummel steht im Kern von DECKS, Bänder sind dort
## nur Extra – er ist also immer VOR den Bändern gebaut, und _bands kennt seinen Kasten (site.cutouts).
const CORE := {
	Style.KRONE: ["fascia", "masts", "spines"],
	Style.SPINE: ["tube", "decks", "masts"],
	Style.LAMELLEN: ["fins", "bands", "buttress"],
	Style.RINGE: ["bands", "holo", "pad", "stacks"],
	Style.KANTEN: ["spines", "strips", "stacks", "dishes"],
	Style.DECKS: ["decks", "bridge", "fascia", "masts"],
	Style.FESTUNG: ["buttress", "stacks", "fascia", "bands"],
}
## Extras, aus denen jeder Turm ein bis zwei dazubekommt – so sehen zwei Kronen-Türme nie gleich aus.
const EXTRAS := {
	Style.KRONE: ["deck", "holo", "bands"],
	Style.SPINE: ["bands", "fascia", "holo"],
	Style.LAMELLEN: ["masts", "holo", "deck"],
	Style.RINGE: ["spines", "fascia", "dishes"],
	Style.KANTEN: ["deck", "masts", "fascia"],
	Style.DECKS: ["bands", "spines", "holo"],
	Style.FESTUNG: ["dishes", "masts", "strips"],
}

## --- Leuchtstärken nach dem Budget der Palette (AgX, Glow-Schwelle 1,6, 40 Farben) -----------------------
const LIT_STRIP := 2.6            # dünne Leisten (0,22 m): brauchen Helligkeit, nicht Breite
const LIT_LINE := 2.2             # Etagenleisten und Bandkanten, davon stehen viele übereinander
const LIT_SURFACE := 1.4          # Flächen (Kronenfeld, Kabine, Brückenstirn) – darüber entsättigt AgX zu Weiß
## Leuchtfelder im Vordach (Config.tower_canopy_on): die größte Leuchtfläche am Turmfuß, mitten im Bild. Genau 1,25 und
## nicht LIT_SURFACE: material_library.emissive rundet die Stärke auf 0,25 und liefert das ZUERST angelegte Material der
## Stufe. In der Stufe von 1,4 liegen auch der Türrahmen (1,5) und building_builder.LIT_SURFACE (1,6); in der von 1,25 nur
## 1,2 und 1,3 – mit Belichtung 1,15 bleibt jede Fassung dieser Stufe unter der Glow-Schwelle 1,6.
const LIT_CANOPY := 1.25
## Leiste OBEN auf der Vorderkante des Vordachs. Eigene Stärke statt LIT_LINE: 0,3 m darunter hängt die alte Unterleiste
## (LIT_STRIP 2,6), 2 m darüber die erste Bandkante – drei Leisten über der Glow-Schwelle verschmelzen zum Leuchtbalken.
const LIT_CANOPY_TOP := 1.75
## ARME VIERTEL (DistrictLighting.neon_factor, _district_step): Die Turmfuß-Leuchtteile folgen dem Viertel in Stufen –
## volle Stärke, gedimmt (Wohnen, Tempel, Regierung), schwach (Industrie); darunter (Slums) bleibt die Leiste aus.
const BAND_EDGE_STEPS := [2.2, 1.5, 1.0]        # Leuchtkante der Ringbänder, Stufe 0 = LIT_LINE
const CANOPY_TOP_STEPS := [1.75, 1.25, 1.0]     # Leiste auf der Vordachkante, Stufe 0 = LIT_CANOPY_TOP
const LIT_RING := 2.0             # Holo-Ringe: dünner Torus, aber viel Umfang
const LIT_BEACON := 6.0           # Warnpunkt von 16 cm, wie building_builder.LIT_BEACON
const LIT_RAIL := 0.9             # Geländer der Skydecks, wie Rooftop.EDGE_ENERGY
## Unter 0,2 m löst die halbe Renderauflösung eine Leiste auf (gemessen in building_builder): darum 0,22.
const STRIP := 0.22

## --- Krone (fascia) -----------------------------------------------------------------------------------------
const FASCIA_OUT := 0.3           # Mitte der Kronenwand vor der Fassadenebene
const FASCIA_THICK := 0.5         # sie beginnt 5 cm vor der Wand und endet 55 cm davor – nie IM Haus
const FASCIA_DROP := 0.8          # so weit reicht sie als Attika an der Fassade herunter
const FASCIA_FRONT_TOP := 0.6     # Kamera-Seiten: über der Gebäudeoberkante, d. h. 0,35 über der Dachplatte
const FASCIA_BACK_TOP := 2.4      # die hohe Rückwand – die Silhouette
const FASCIA_BACK_LOW := 1.5      # die zweite Rückwand, eine Stufe tiefer: asymmetrische Krone
const FASCIA_DECK_TOP := 0.5      # offenes Deck ohne Aufsatz: nur ein Gesims, unter Config.PARAPET_SOLID

## --- Fassade ------------------------------------------------------------------------------------------------
## Sturzhöhe über dem Etagenboden. Balkone (0–0,95) und Klimageräte (0,8–1,4) aus building_builder sitzen
## darunter, der nächste Etagenboden liegt 0,3 darüber – auf dieser Höhe kreuzt ein Band nichts.
const LINTEL := 2.7
const BAND_OUT := 0.4             # Ringband: so weit vor der Fassade
const BAND_TOP := 0.34            # Oberkante der Leuchtkante über der Bandmitte (0,15 + STRIP − 0,03)
const BAND_CUT_INSET := 0.05      # an einer Aussparung läuft das Band so weit IN den Anbau: Stirn im Körper, nicht auf seiner Wand
const BAND_PIECE_MIN := 0.5       # Reststücke neben einer Aussparung: kürzere fallen weg (wie advertising_builder.MEGA_PIECE_MIN)
## Bautypen, deren Bänder bleiben, wie sie vor dem Turmfuß-Paket waren (alte _free-Regel, alter Takt): Der Wohnsilo trägt
## je Etage ein 1,1 m tiefes Balkonband, dessen Platte 7 cm über jedem Ringband liegt – neue Bänder verschwänden darunter,
## übrig blieben Leuchtstummel an den Enden. Was er heute hat, behält er.
const BANDS_LEGACY_TYPES := ["wohnsilo"]
const FACADE_START := 3.8         # Spines, Lamellen, Pfeiler beginnen ÜBER Tür, Markise (3,2) und Vordach (3,71)
const FIN_STEP := 2.0             # Lamellenabstand: enger flimmert bei halber Auflösung (siehe datenfestung 3,2)
const DECK_WIDTHS := [6.0, 8.0, 10.0]     # feste Maße -> geteilte Meshes über die ganze Stadt
const DECK_DEPTHS := [2.5, 3.0, 3.5]

## --- Sockel -------------------------------------------------------------------------------------------------
const CANOPY_Y := 3.6             # Vordach: über Markise (2,85 + Neigung = 3,2) und Schaufenstersturz (2,7)
const CANOPY_DEPTH := 2.4
## LEUCHTVORDACH (Config.tower_canopy_on, _canopy_lit). Maße FEST: alle Türme teilen sich zwei Feld-Meshes (x- und z-Seite).
const CANOPY_BAY := 2.0           # ein Feld je 2 m – MUSS dem Raster der Plattenbreite entsprechen (_canopy: _banded(…, 2.0))
const CANOPY_FIELD_ALONG := 1.6   # Feld entlang der Fassade: 0,4 m Platte bleiben als dunkle Sprosse
const CANOPY_FIELD_DEEP := 1.2    # Feld quer zur Fassade
const CANOPY_FIELD_BACK := 0.7    # Wand bis Feld: frei von Fallrohr (0,22), Textschild (0,14), Neonstreifen (0,43), Lamellen (0,70)
const CANOPY_FIELD_THICK := 0.06  # Kasten statt Fläche: 4 cm stecken in der Platte …
const CANOPY_FIELD_RISE := 0.02   # … 2 cm stehen darüber (deckungsgleiche Flächen flimmern)
const CANOPY_FIELD_SALT := 9791.0 # Ortshash "dieses Feld ist defekt" in armen Vierteln (DistrictLighting.hash01), kein Würfel
const CANOPY_TOP_RISE := 0.12     # so weit steht die Leiste auf der Vorderkante über der Platte (Querschnitt STRIP x STRIP)
const CANOPY_POOL_RADIUS := 2.4   # Lichtlache: hellste Linie 1,44 m vor der Wand, läuft bis 3,84 m aus (Gehweg 5,5 m)
## Lache abdunkeln. NICHT über die Deckkraft regeln: Nur mit Config.LIGHT_POOL_ALPHA liefert material_library.light_pool
## das Material mit Regenspur (light_pool_streak). 0,35 wie Fassadenbildschirm und Lichtteppich: Sie liegt auf der Türlache,
## und die Spuren der Lachen addieren sich in der Pfütze auf die Lichtspuren der echten Lichter.
const CANOPY_POOL_DIM := 0.35
## Typen ohne Leuchtfelder: Die Datenfestung ist „die erste wirklich DUNKLE Masse der Stadt“ – Kante und Lache ja.
const CANOPY_DARK_TYPES := ["datenfestung"]
## Meta an Feldreihe, Oberleiste und Lache (Wert: Fassadennormale) bzw. am Hauskörper (Array der Seiten, die sie tragen)
const CANOPY_LIT_META := "canopy_lit"
const CANOPY_SIDES_META := "canopy_lit_sides"
## GASSE: Steht höchstens CANOPY_ALLEY vor der Fassade ein Nachbarhaus, das mindestens CANOPY_ALLEY_HEIGHT über den eigenen
## Fuß reicht und mindestens die halbe Front deckt, sieht die Kamera weder Vordach noch Gehweg dahinter – dort bleibt das
## alte Vordach. (Gassen 2,6 bis 5 m, Straße Fassade zu Fassade 20 m.)
const CANOPY_ALLEY := 6.0
const CANOPY_ALLEY_HEIGHT := 6.0
const BOLLARD_STEP := 1.6
const DOOR_CLEAR := 2.2           # so weit bleibt der Türweg links und rechts der Tür frei von Pollern


## Alles, was der Pass über die Baustelle wissen muss – statt einer Signatur mit fünfzehn Parametern.
class Site:
	var body: Node3D                  # Hauptkörper (StaticBody3D des Hauses), Ursprung in seiner Mitte
	var size: Vector3
	var at: Vector3                   # Weltposition der Unterkante: Saat des privaten Würfels
	var materials: MaterialLibrary
	var lights: LightAnimator
	var type_key := ""
	var spec: Dictionary = {}
	var sides: Array[Vector3] = []    # Straßenseiten, die zur Kamera zeigen (nur dort lohnt Fassadenarbeit)
	var street_level := true
	var doors: Array = []             # {"normal", "offset", "shop": Schaufenster mit Lachenstreifen, "neon": Türfarbe} je Front – Türwege bleiben frei
	var roof_body: Node3D             # oberstes Dach: der Aufsatz ("_Tier") oder der Hauptkörper
	var roof_size: Vector3
	var has_tier := false
	var open_deck := false            # das Hauptdach wird begehbar (Rooftop.wants_access)
	var roof_busy := false            # auf dem obersten Dach steht schon eine Werbetafel
	var flavour := 1.0                # Bauhöhenfaktor des Viertels (Finanzviertel 1,45)
	var rng := RandomNumberGenerator.new()
	var accent := Color.WHITE         # Leuchtfarbe dieses Turms
	var style := 0
	var nodes := 0                    # angelegte Mesh-Knoten (für die Messung)
	var claims := {}                  # Vector3 (Seite) -> Array[Vector2]: belegte Abschnitte entlang der Fassade
	var blockers := {}                # dasselbe nur für Röhre und Strebepfeiler: an ihnen führt keine Riesenwand vorbei
	var fin_sides: Array[Vector3] = []   # Seiten, die _fins mit Lamellen belegt hat – nur dort baut _bands kein Band
	var cutouts := {}                 # Vector3 (Seite) -> Array[Rect2] (x entlang der Fassade, y Höhe körperlokal): Anbauten, in denen ein Band enden muss
	var neon := 1.0                   # Neon-Faktor des Viertels (DistrictLighting.neon_factor) für die Turmfuß-Leuchtteile


# ==============================================================================
#  EINSTIEG
# ==============================================================================

## Den Pass über ein Haus laufen lassen. Liefert die Zahl der angelegten Knoten (0 = kein Hochhaus).
static func dress(site: Site) -> int:
	if site.size.y < MIN_HEIGHT or site.body == null or site.roof_body == null:
		return 0
	site.rng.seed = hash(Vector3i(roundi(site.at.x * 10.0), SEED_OFFSET, roundi(site.at.z * 10.0)))
	site.accent = _accent(site)
	site.style = _choose_style(site)
	site.body.set_meta("dressing_style", site.style)   # für Messungen: welcher Turm welchen Stil trägt
	# TURMFUSS: Bandkanten und Leuchtvordach folgen dem Viertel (arme Viertel leuchten weniger). Ortsabfrage, kein Würfel.
	if Config.tower_bands_on() or Config.tower_canopy_on():
		site.neon = DistrictLighting.neon_factor(site.at)
	var features := _plan(site)
	for feature: String in features:
		_build_feature(site, feature)
	# JEDE Dachkante zur Kamera leuchtet: Wer keine Krone bekommen hat, bekommt das schmale Gesims – aus
	# 50° Neigung ist die Dachkante das, was man von einem Hochhaus zuerst und immer sieht.
	if not "fascia" in features:
		_cornice(site, site.roof_body, site.roof_size)
	if site.has_tier:
		_cornice(site, site.body, site.size)   # auch die Kante des Rücksprungs unter dem Aufsatz
	if site.street_level and not site.sides.is_empty():
		_base(site)
	# Röhre und Strebepfeiler bleiben als Hindernis am Körper: Das Turmprogramm (advertising_builder._mega_screen)
	# hängt seine Riesenwand erst später auf und macht sie so schmal, dass sie danebenpasst. Alles andere
	# (Decks, Brücke, Bänder, Lamellen) räumt bzw. zerschneidet advertising_builder.clear_mega_front.
	if not site.blockers.is_empty():
		site.body.set_meta("facade_blockers", site.blockers)
	return site.nodes


## Leuchtfarbe des Turms. Typen mit eigener Handschrift behalten sie (die Klinik ist das einzige Haus ohne
## Neon, die Festung kennt nur Warnrot), alle anderen ziehen aus der Neon-Palette des Spiels.
static func _accent(site: Site) -> Color:
	match site.type_key:
		"klinik":
			return Color(0.78, 0.92, 1.0)
		"datenfestung":
			return Color(1.0, 0.22, 0.14)
		"wohnsilo":
			return Color(1.0, 0.62, 0.28)
	var palette: Array = Config.NEON_COLORS
	return palette[site.rng.randi() % palette.size()]


## Stil je Turm. Bautyp und Viertel verschieben die Wahl, würfeln tut immer der private RNG.
static func _choose_style(site: Site) -> int:
	var rng := site.rng
	match site.type_key:
		"datenfestung":
			return Style.FESTUNG
		"klinik":
			return Style.RINGE if rng.randf() < 0.5 else Style.KANTEN
		"wohnsilo":
			# Balkonbänder hat er schon – Stile ohne Ringbänder im Kern
			return [Style.KANTEN, Style.DECKS, Style.SPINE][rng.randi() % 3]
		"turm":
			return [Style.KRONE, Style.SPINE, Style.RINGE, Style.LAMELLEN, Style.DECKS, Style.KANTEN][rng.randi() % 6]
	# Gewöhnliches Hochhaus oder Sockelturm: alle sieben. Das Finanzviertel (Höhenfaktor 1,45) bevorzugt
	# Kronen, Spines und Decks – dort soll die Skyline am meisten nach Konzern aussehen.
	if site.flavour > 1.2 and rng.randf() < 0.4:
		return [Style.KRONE, Style.SPINE, Style.DECKS][rng.randi() % 3]
	return rng.randi() % Style.size()


## Kernbausteine des Stils plus ein bis drei Extras – zusammen vier bis sieben Bausteine je Turm.
## Gemessen mit 1–2 Extras: +15,8 Knoten je Turm bei einem Budget von ~45 – da war Luft für ein drittes.
static func _plan(site: Site) -> Array:
	var features: Array = (CORE[site.style] as Array).duplicate()
	var pool: Array = EXTRAS[site.style]
	var extra_count := site.rng.randi_range(1, 3)
	var start := site.rng.randi() % pool.size()
	for i in extra_count:
		var feature: String = pool[(start + i) % pool.size()]
		if not feature in features:
			features.append(feature)
	return features


static func _build_feature(site: Site, feature: String) -> void:
	match feature:
		"fascia": _fascia(site)
		"masts": _masts(site)
		"spines": _spines(site)
		"tube": _tube(site)
		"decks": _decks(site, 2)
		"deck": _decks(site, 1)
		"fins": _fins(site)
		"bands": _bands(site, 3 if site.size.y > 30.0 else 2)
		"buttress": _buttress(site, site.style == Style.FESTUNG and site.type_key != "datenfestung")
		"holo": _holo(site)
		"pad": _pad(site)
		"stacks": _stacks(site)
		"strips": _strips(site)
		"dishes": _dishes(site)
		"bridge": _bridge(site)


# ==============================================================================
#  HELFER
# ==============================================================================

## Jeder Knoten des Passes trägt das Meta "dressing": So kann ein Test die Sperrflächen des Passes von denen
## des Stadtbaus trennen und nachweisen, dass kein Deck verstellt wurde.
static func _add(site: Site, parent: Node3D, node: Node3D) -> void:
	node.set_meta("dressing", true)
	parent.add_child(node)
	site.nodes += 1


## Eine Reihe gleicher Teile als EIN MultiMeshInstance3D. range_end > 0 setzt eine Sichtweite – für Kleinkram
## (Poller, Pollerkappen), den LevelOfDetail bei MultiMeshes nicht von selbst begrenzt.
static func _multi(site: Site, parent: Node3D, mesh: Mesh, material: Material, xforms: Array[Transform3D],
		shadow: bool, range_end: float) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = xforms.size()
	for i in xforms.size():
		multimesh.set_instance_transform(i, xforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		node.visibility_range_end = range_end
		node.visibility_range_end_margin = 4.0
	node.set_meta("dressing", true)
	parent.add_child(node)
	site.nodes += 1
	return node


static func _at(pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, pos)


## Das oberste Dach ist das begehbare Deck selbst (kein Aufsatz dazwischen) – dort steht nichts Neues.
static func _deck_roof(site: Site) -> bool:
	return site.open_deck and not site.has_tier


## Belegte Abschnitte einer Fassade (entlang der Tangente): Wer zuerst baut, trägt sich ein; wer danach kommt,
## fragt _free(). So steckt kein Skydeck in der Aufzugsröhre und kein Spine in den Lamellen.
static func _claim(site: Site, normal: Vector3, from: float, to: float) -> void:
	var list: Array = site.claims.get(normal, [])
	list.append(Vector2(minf(from, to), maxf(from, to)))
	site.claims[normal] = list


## Röhre und Strebepfeiler: über die ganze Höhe bis 1 m vor der Fassade, mehrteilig – die Riesenwand des
## Turmprogramms muss daneben passen (advertising_builder._free_half_width).
static func _block(site: Site, normal: Vector3, from: float, to: float) -> void:
	var list: Array = site.blockers.get(normal, [])
	list.append(Vector2(minf(from, to), maxf(from, to)))
	site.blockers[normal] = list


static func _free(site: Site, normal: Vector3, from: float, to: float) -> bool:
	var lo := minf(from, to)
	var hi := maxf(from, to)
	for span: Vector2 in site.claims.get(normal, []):
		if hi > span.x and lo < span.y:
			return false
	return true


## Anbau MIT HÖHE vermerken (box: x = entlang der Fassade, y = Höhe, beides körperlokal). Anders als _claim sperrt das
## keine Seite und ändert keine Belegung – nur _bands liest es und lässt das Band an diesem Kasten enden. Heute trägt sich
## allein der Brückenstummel ein: Seine Decke liegt 5 cm über dem Band der eigenen Etage, die Leuchtkante schaute 14 cm heraus.
static func _cutout(site: Site, normal: Vector3, box: Rect2) -> void:
	var list: Array = site.cutouts.get(normal, [])
	list.append(box)
	site.cutouts[normal] = list


## Stufe des Viertels für die Turmfuß-Leuchtteile aus dem Neon-Faktor (district_decay "neon"): 0 = volle Stärke (ab 0,9),
## 1 = gedimmt (ab 0,6: Wohnen, Tempel, Regierung), 2 = schwach (ab 0,5: Industrie), -1 = aus (Slums).
static func _district_step(factor: float) -> int:
	if factor >= 0.9:
		return 0
	if factor >= 0.6:
		return 1
	if factor >= 0.5:
		return 2
	return -1


## Bandhöhen (Bandmitte, körperlokal) von unten nach oben. dense = im Sichtband der Spielkamera dichter (_band_step),
## sonst der Takt von vor dem Turmfuß-Paket: jede every-te Etage ab der ersten über dem Sockel.
static func _band_rows(site: Site, every: int, dense: bool) -> Array[float]:
	var rows: Array[float] = []
	var bottom := -site.size.y / 2.0
	var floors := int(site.size.y / Config.FLOOR_HEIGHT)
	var f := 1 if site.street_level else 0
	while f < floors:
		var y := bottom + float(f) * Config.FLOOR_HEIGHT + LINTEL
		if y > site.size.y / 2.0 - 0.6:
			break
		rows.append(y)
		f += _band_step(f, every) if dense else every
	return rows


## Abstand zum nächsten Ringband in Etagen. every = Schritt des Turms (2, über 30 m Höhe 3). Im Sichtband der Spielkamera
## (Config.tower_bands_dense_below über dem Hausfuß; bei Zoom 36 endet das Bild auf Blickpunkt-Tiefe bei 13 m) gilt
## Schritt 2, solange auch das NÄCHSTE Band noch darunter läge – so stehen 5,7 und 11,7 m immer, darüber geht es im
## Schritt des Turms weiter (20,7 / 29,7 …). Kein drittes Band bei 8,7 m: Das läse sich als Zebra.
static func _band_step(f: int, every: int) -> int:
	var below := Config.tower_bands_dense_below()
	if every <= 2 or below <= 0.0:
		return every
	var next_height := float(f + 2) * Config.FLOOR_HEIGHT + LINTEL
	return 2 if next_height < below else every


## Spannen entlang der Fassade (x = von, y = bis), in denen das Band auf Höhe y (Bandmitte, körperlokal) ausgespart wird:
## jeder Kasten aus site.cutouts, den Band oder Leuchtkante (y − 0,15 … y + BAND_TOP) in der Höhe schneiden.
static func _band_cuts(site: Site, normal: Vector3, y: float) -> Array[Vector2]:
	var cuts: Array[Vector2] = []
	for box: Rect2 in site.cutouts.get(normal, []):
		if y + BAND_TOP > box.position.y and y - 0.15 < box.end.y:
			cuts.append(Vector2(box.position.x + BAND_CUT_INSET, box.end.x - BAND_CUT_INSET))
	return cuts


## Was von der Strecke lo … hi (entlang der Fassade) bleibt, wenn die Spannen cuts herausfallen. Reste unter
## BAND_PIECE_MIN entfallen – ein 20-cm-Stummel neben einem Anbau wäre nur ein Leuchtpunkt.
static func _band_sections(lo: float, hi: float, cuts: Array[Vector2]) -> Array[Vector2]:
	var parts: Array[Vector2] = [Vector2(lo, hi)]
	for cut: Vector2 in cuts:
		var next: Array[Vector2] = []
		for part: Vector2 in parts:
			if cut.y <= part.x or cut.x >= part.y:
				next.append(part)
				continue
			if cut.x - part.x >= BAND_PIECE_MIN:
				next.append(Vector2(part.x, cut.x))
			if part.y - cut.y >= BAND_PIECE_MIN:
				next.append(Vector2(cut.y, part.y))
		parts = next
	return parts


## Instanz eines Bandabschnitts: dasselbe Mesh (volle Länge full), entlang der Fassade auf den Abschnitt part gestaucht.
## at = Lage der Bandmitte ohne den Anteil entlang der Fassade. Stauchen statt eines Meshes je Länge: ein MultiMesh je
## Seite bleibt ein Draw Call (dieselbe Technik wie advertising_builder._split_instances und _ticker_ring).
static func _band_piece(at: Vector3, tangent: Vector3, part: Vector2, full: float) -> Transform3D:
	var stretch := (part.y - part.x) / full
	return Transform3D(Basis.from_scale(Vector3.ONE + (stretch - 1.0) * tangent.abs()),
		at + tangent * ((part.x + part.y) / 2.0))


## Kasten, den eine Instanzreihe als MultiMesh hätte – von der Engine selbst gerechnet (dieselbe Rechnung, mit der
## underground_plan._body_shapes den Kasten eines echten Band-Knotens liest), nicht nachgebaut. Für das Meta "plan_box".
## Ohne Fenster (headless) liefert die Engine einen leeren Kasten – dann setzt _bands kein Meta.
static func _row_box(mesh: Mesh, xforms: Array[Transform3D]) -> AABB:
	var probe := MultiMesh.new()
	probe.transform_format = MultiMesh.TRANSFORM_3D
	probe.mesh = mesh
	probe.instance_count = xforms.size()
	for i in xforms.size():
		probe.set_instance_transform(i, xforms[i])
	return probe.get_aabb()


## Türversatz an dieser Seite oder NAN, wenn dort keine Tür ist.
static func _door_offset(site: Site, normal: Vector3) -> float:
	for door: Dictionary in site.doors:
		if door["normal"] == normal:
			return float(door["offset"])
	return NAN


static func _near_door(site: Site, normal: Vector3, t: float, clearance: float) -> bool:
	var door := _door_offset(site, normal)
	return not is_nan(door) and absf(t - door) < clearance


## Liegt an dieser Front ein Schaufenster? Dann legt building_builder._add_shopfront dort schon einen Lachenstreifen über
## die ganze Breite – eine zweite Lache darüber mischte zwei Neonfarben zu einem blassen Fleck.
static func _shop_front(site: Site, normal: Vector3) -> bool:
	for door: Dictionary in site.doors:
		if door["normal"] == normal:
			return bool(door.get("shop", false))
	return false


## Farbe der Tür an dieser Front (building_builder: Feld "neon" in door_spots, die Farbe von Türrahmen und Türlache).
## Die Vordach-Lache liegt fast deckungsgleich auf der Türlache – in der Akzentfarbe des Turms mischten sich zwei
## Neonfarben zu Grau, das die Palette sandbraun macht. Ohne Eintrag: Akzentfarbe.
static func _door_neon(site: Site, normal: Vector3) -> Color:
	for door: Dictionary in site.doors:
		if door["normal"] == normal and door.has("neon") and door["neon"] is Color:
			return door["neon"]
	return site.accent


## Steht in diesem Abschnitt der Fassade etwas vom Boden bis übers Dach (Aufzugsröhre, Strebepfeiler – site.blockers)?
static func _blocker_at(site: Site, normal: Vector3, from: float, to: float) -> bool:
	for span: Vector2 in site.blockers.get(normal, []):
		if to > span.x and from < span.y:
			return true
	return false


## Breite auf ein Vielfaches von step abrunden – wie building_builder._banded: gerundete Maße teilen sich
## ein Mesh über viele Häuser, ausgerechnete wären je Haus ein eigenes.
static func _banded(span: float, step: float) -> float:
	return maxf(step, floorf(span / step) * step)


## Verlängerung eines Bands um die Ecke, je Ende (x = Ende in -Tangente, y = Ende in +Tangente). Bänder an
## den x-Seiten laufen immer um beide Ecken; die an den z-Seiten nur um Ecken, deren Nachbarseite selbst kein
## Band hat – dieselbe Regel wie bei der Brüstung in rooftop.gd, damit sich an der Ecke nichts doppelt.
static func _corner_extension(site: Site, normal: Vector3, out: float) -> Vector2:
	if absf(normal.x) > 0.0:
		return Vector2(out, out)
	var tangent := normal.cross(Vector3.UP)
	return Vector2(0.0 if (-tangent) in site.sides else out, 0.0 if tangent in site.sides else out)


# ==============================================================================
#  SILHOUETTE – Krone, Masten, Pfeiler, Auskragungen, Aufzugsröhre
# ==============================================================================

## KRONE: Attikawände auf allen vier Dachkanten, AUSSEN vor der Fassade. Hinten eine hohe und eine halbhohe
## (asymmetrische Stufe), vorn zwei niedrige mit Leuchtkante. Innen an der hohen Rückwand ein Leuchtfeld
## (Fläche ≤ 1,6), das die Krone von oben lesbar macht, ohne zu Weiß zu brennen.
## Offenes Deck ohne Aufsatz: alle vier Wände nur ein Gesims (FASCIA_DECK_TOP) – siehe Kopfkommentar, Regel 3.
static func _fascia(site: Site) -> void:
	var mats := site.materials
	var roof := site.roof_size
	var top := roof.y / 2.0
	var deck_roof := _deck_roof(site)
	var concrete: StandardMaterial3D
	if site.type_key == "datenfestung":
		concrete = mats.make(Color(0.2, 0.21, 0.25), 0.7, 0.4)   # die Festung bleibt dunkel, nur die Kante glüht
	else:
		concrete = mats.make(Rooftop.PARAPET_COLOR, 0.9, 0.0)  # derselbe helle Beton wie Brüstung und Aufzugshaus
	var tall_side: Vector3 = Vector3.LEFT if site.rng.randf() < 0.5 else Vector3.FORWARD
	var strip_mat := mats.emissive(site.accent, LIT_STRIP)
	var wall_base := top - FASCIA_DROP
	for n: Vector3 in SIDES:
		var half_ext := MeshFactory.facade_half_extent(roof, n)
		var half_side := MeshFactory.side_half_length(roof, n)
		var rise := FASCIA_FRONT_TOP
		if deck_roof:
			rise = FASCIA_DECK_TOP
		elif not (n in CAMERA_SIDES):
			rise = FASCIA_BACK_TOP if n == tall_side else FASCIA_BACK_LOW
		var height := FASCIA_DROP + rise
		# x-Wände laufen um beide Ecken bis an die Außenkante der z-Wände, z-Wände enden an deren Innenkante
		var length := half_side * 2.0 + (2.0 * (FASCIA_OUT + FASCIA_THICK / 2.0) if absf(n.x) > 0.0 else 2.0 * (FASCIA_OUT - FASCIA_THICK / 2.0))
		var wall := MeshFactory.box(MeshFactory.wall_box(length, height, FASCIA_THICK, n))
		_add(site, site.roof_body, MeshFactory.instance(wall, concrete,
			n * (half_ext + FASCIA_OUT) + Vector3(0.0, wall_base + height / 2.0, 0.0)))
		if n in CAMERA_SIDES:
			# Leuchtkante auf der Wandkrone, an der Außenkante – von schräg oben die hellste Linie des Dachs
			var strip := MeshFactory.box(MeshFactory.wall_box(length - 0.3, STRIP, STRIP, n))
			_add(site, site.roof_body, MeshFactory.instance(strip, strip_mat,
				n * (half_ext + FASCIA_OUT + FASCIA_THICK / 2.0 - STRIP / 2.0 - 0.02)
				+ Vector3(0.0, wall_base + height + STRIP / 2.0 - 0.03, 0.0), false))
		elif n == tall_side and not deck_roof:
			# Leuchtfeld INNEN an der hohen Rückwand: zur Kamera hin, über dem Dach, große Fläche -> 1,4
			var panel := MeshFactory.box(MeshFactory.wall_box(length - 1.2, 0.6, 0.1, n))
			_add(site, site.roof_body, MeshFactory.instance(panel, mats.emissive(site.accent, LIT_SURFACE),
				n * (half_ext + FASCIA_OUT - FASCIA_THICK / 2.0 - 0.05) + Vector3(0.0, wall_base + height - 0.55, 0.0), false))


## GESIMS: eine Leuchtkante entlang der Kamera-Seiten einer Dachplatte, außen an deren Rand (die Platte steht
## Rooftop.PLATE_OVERHANG 0,15 über die Fassade hinaus, die Leiste hängt daran). Oberkante bündig mit der
## Platte – auf einem begehbaren Deck damit unter der Brüstung (die steht INNEN) und unter STEP_OVER.
static func _cornice(site: Site, body: Node3D, size: Vector3) -> void:
	var top := size.y / 2.0
	var mat := site.materials.emissive(site.accent, LIT_LINE)
	for n: Vector3 in CAMERA_SIDES:
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		var out := Rooftop.PLATE_OVERHANG + STRIP / 2.0
		var length := half_side * 2.0 + 2.0 * (Rooftop.PLATE_OVERHANG + STRIP if absf(n.x) > 0.0 else Rooftop.PLATE_OVERHANG)
		_add(site, body, MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, STRIP, STRIP, n)), mat,
			n * (half_ext + out) + Vector3(0.0, top + Rooftop.DECK_HEIGHT - STRIP / 2.0, 0.0), false))


## MASTENGRUPPE: drei Masten (4, 6, 8 m – ein Zylinder, per Skalierung) auf einer Konsole an der hinteren
## Dachecke, AUSSERHALB des Grundrisses: So bleibt das Deck frei und die Ecke, an der nie ein Posten steht,
## bekommt die Silhouette. Rote Warnpunkte auf den beiden hohen Masten blinken versetzt über den LightAnimator
## (dieselbe Gruppe wie building_builder._add_warning_lights: nur Sichtbarkeit, kein Licht).
static func _masts(site: Site) -> void:
	var mats := site.materials
	var roof := site.roof_size
	var top := roof.y / 2.0
	var metal := mats.make(Color(0.24, 0.26, 0.3), 0.5, 0.7)
	var corner := Vector3(-(roof.x / 2.0 + 0.35), top + 0.35, -(roof.z / 2.0 + 0.35))
	_add(site, site.roof_body, MeshFactory.instance(MeshFactory.box(Vector3(0.7, 0.7, 0.7)), metal, corner))
	var foot := corner + Vector3(0.0, 0.35, 0.0)
	var scales: Array[float] = [1.0, 1.5, 2.0]
	var xforms: Array[Transform3D] = []
	for i in 3:
		var s := scales[i]
		var shift := 0.2 - 0.2 * float(i)   # 0,2 / 0 / -0,2: der höchste steht ganz außen an der Ecke
		xforms.append(Transform3D(Basis.from_scale(Vector3(1.0, s, 1.0)), foot + Vector3(shift, 2.0 * s, shift)))
	_multi(site, site.roof_body, MeshFactory.cylinder(0.08, 4.0), metal, xforms, true, 0.0)
	var beacon_mat := mats.emissive(Color(1.0, 0.16, 0.12), LIT_BEACON)
	for i in [1, 2]:
		var s := scales[i]
		var shift := 0.2 - 0.2 * float(i)
		var beacon := MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), beacon_mat,
			foot + Vector3(shift, 4.0 * s + 0.15, shift), false)
		_add(site, site.roof_body, beacon)
		site.lights.add_blink(beacon, null, site.rng.randf() * 2.0)
	# Querarm am höchsten Mast, diagonal gestellt – aus der Vogelperspektive das Zeichen "Antenne"
	var arm := MeshFactory.instance(MeshFactory.box(Vector3(1.2, 0.08, 0.08)), metal, foot + Vector3(-0.2, 6.4, -0.2))
	arm.rotation.y = PI / 4.0
	_add(site, site.roof_body, arm)


## STREBEPFEILER an den Fassadenenden der Kamera-Seiten: 0,45 breit, 0,8 tief, zwei Meter über die Dachkante
## hinaus – vier Spitzen, die die Krone zeichnen. Oben eine Leuchtkappe, bei der Festung ein blinkender
## Warnpunkt. Ein MultiMesh je Seite (zwei Pfeiler), die Kappen ebenso.
static func _buttress(site: Site, beacons: bool) -> void:
	if site.sides.is_empty():
		return
	var mats := site.materials
	var size := site.size
	var top := size.y / 2.0
	var metal := mats.make(Color(0.22, 0.24, 0.29), 0.55, 0.5)
	var cap_mat := mats.emissive(site.accent, LIT_STRIP)
	var beacon_mat := mats.emissive(Color(1.0, 0.16, 0.12), LIT_BEACON)
	for n: Vector3 in site.sides:
		var tangent := n.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		if half_side < 2.0:
			continue
		var fin := MeshFactory.box(MeshFactory.wall_box(0.45, size.y + 2.0, 0.8, n))
		var cap := MeshFactory.box(MeshFactory.wall_box(0.45, 0.3, 0.8, n))
		var fins: Array[Transform3D] = []
		var caps: Array[Transform3D] = []
		for s: float in [-1.0, 1.0]:
			var t := s * (half_side - 0.3)
			var foot := n * (half_ext + 0.4) + tangent * t
			fins.append(_at(foot + Vector3(0.0, 1.0, 0.0)))
			_claim(site, n, t - 0.3, t + 0.3)
			_block(site, n, t - 0.3, t + 0.3)
			if beacons:
				var beacon := MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), beacon_mat,
					foot + Vector3(0.0, top + 2.16, 0.0), false)
				_add(site, site.body, beacon)
				site.lights.add_blink(beacon, null, site.rng.randf() * 2.0)
			else:
				caps.append(_at(foot + Vector3(0.0, top + 2.15, 0.0)))
		_multi(site, site.body, fin, metal, fins, true, 0.0)
		if not caps.is_empty():
			_multi(site, site.body, cap, cap_mat, caps, false, 0.0)


## AUFZUGSRÖHRE / VERSORGUNGSSPINE an einer Kamera-Seite: ein 1,4 m breiter Schacht vor der Fassade, 1,8 m
## über das Dach hinaus (Maschinenraum), davor eine gestrichelte Leuchtspur (MultiMesh), irgendwo eine
## leuchtende Kabine. Steht an dem Fassadenende, das der Tür am fernsten liegt: Der Türweg bleibt frei.
static func _tube(site: Site) -> void:
	if site.sides.is_empty():
		return
	var mats := site.materials
	var size := site.size
	var n: Vector3 = site.sides[site.rng.randi() % site.sides.size()]
	var tangent := n.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, n)
	var half_side := MeshFactory.side_half_length(size, n)
	if half_side < 2.4:
		return
	var sign := 1.0 if site.rng.randf() < 0.5 else -1.0
	var door := _door_offset(site, n)
	if not is_nan(door) and absf(door) > 0.01:
		sign = -signf(door)
	var t := sign * (half_side - 1.0)
	if not _free(site, n, t - 0.8, t + 0.8):
		return
	_claim(site, n, t - 0.8, t + 0.8)
	_block(site, n, t - 0.8, t + 0.8)
	var bottom := -size.y / 2.0
	var top := size.y / 2.0
	var metal := mats.make(Color(0.18, 0.2, 0.24), 0.5, 0.7)
	var shaft := MeshFactory.box(MeshFactory.wall_box(1.4, size.y + 1.8, 1.0, n))
	_add(site, site.body, MeshFactory.instance(shaft, metal, n * (half_ext + 0.5) + tangent * t + Vector3(0.0, 0.9, 0.0)))
	# Leuchtspur: 0,3 x 0,9 m Striche alle 1,5 m – dünn und deshalb hell (3,0)
	var dashes: Array[Transform3D] = []
	var y := bottom + 1.5
	while y < top - 0.6:
		dashes.append(_at(n * (half_ext + 1.05) + tangent * t + Vector3(0.0, y, 0.0)))
		y += 1.5
	_multi(site, site.body, MeshFactory.box(MeshFactory.wall_box(0.3, 0.9, 0.1, n)),
		mats.emissive(site.accent, 3.0), dashes, false, 0.0)
	# Kabine: ein leuchtender Kasten, der den Schacht um 10 cm überragt – Fläche, darum 1,2
	var floors := int(size.y / Config.FLOOR_HEIGHT)
	var cabin_floor := 1 + site.rng.randi() % maxi(1, floors - 1)
	_add(site, site.body, MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.6, 1.8, 1.2, n)),
		mats.emissive(Color(1.0, 0.92, 0.78), 1.2),
		n * (half_ext + 0.5) + tangent * t + Vector3(0.0, bottom + float(cabin_floor) * Config.FLOOR_HEIGHT + 1.4, 0.0), false))
	# Leuchtband um den Maschinenraum, kurz unter seinem Deckel
	_add(site, site.body, MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.6, STRIP, 1.2, n)),
		mats.emissive(site.accent, LIT_STRIP), n * (half_ext + 0.5) + tangent * t + Vector3(0.0, top + 1.45, 0.0), false))


## SKYDECKS: auskragende Platten (6/8/10 m breit, 2,5–3,5 m tief) in den oberen Etagen einer Kamera-Seite,
## unten an der Vorderkante eine Leuchtleiste, oben ein schwach leuchtendes Geländer. Aus der Vogelperspektive
## ist das die eine waagerechte Lichtlinie, die aus der Fassade heraustritt – die Silhouette bekommt Tiefe.
static func _decks(site: Site, count: int) -> void:
	if site.sides.is_empty():
		return
	var mats := site.materials
	var size := site.size
	var bottom := -size.y / 2.0
	var floors := int(size.y / Config.FLOOR_HEIGHT)
	if floors < 5:
		return
	var slab_mat := mats.make(Color(0.3, 0.32, 0.37), 0.85, 0.1)
	var strip_mat := mats.emissive(site.accent, LIT_STRIP)
	var rail_mat := mats.emissive(Rooftop.EDGE_COLOR, LIT_RAIL)
	for k in count:
		var n: Vector3 = site.sides[site.rng.randi() % site.sides.size()]
		var f := floors - 2 - site.rng.randi_range(0, maxi(0, floors / 3))
		var width: float = DECK_WIDTHS[site.rng.randi() % DECK_WIDTHS.size()]
		var depth: float = DECK_DEPTHS[site.rng.randi() % DECK_DEPTHS.size()]
		var slot := float(site.rng.randi_range(-1, 1))
		var tangent := n.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		if half_side * 2.0 < width + 1.0 or f < 2:
			continue
		var t := slot * (half_side - width / 2.0 - 0.5)
		if not _free(site, n, t - width / 2.0, t + width / 2.0):
			continue
		_claim(site, n, t - width / 2.0, t + width / 2.0)
		var y := bottom + float(f) * Config.FLOOR_HEIGHT
		var mid := tangent * t + Vector3(0.0, y, 0.0)
		var slab := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.35, depth, n)),
			slab_mat, mid + n * (half_ext + depth / 2.0))
		_add(site, site.body, slab)
		# Leiste und Geländer hängen an der Platte: Räumt advertising_builder.clear_mega_front die Platte vor einer
		# Riesenwand ganz weg, gehen sie mit (Meta "mega_source") – sonst schwebte die 10-m-Leiste in der Luft.
		var strip := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width - 0.4, STRIP, STRIP, n)),
			strip_mat, mid + n * (half_ext + depth - STRIP / 2.0) + Vector3(0.0, -0.175 - STRIP / 2.0 + 0.02, 0.0), false)
		strip.set_meta("mega_source", slab)
		_add(site, site.body, strip)
		var rail := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 1.0, 0.08, n)),
			rail_mat, mid + n * (half_ext + depth - 0.04) + Vector3(0.0, 0.175 + 0.5, 0.0), false)
		rail.set_meta("mega_source", slab)
		_add(site, site.body, rail)


## BRÜCKENSTUMMEL: ein 3 m auskragender Gang in halber Höhe, dessen Stirn leuchtet – die Brücke, die nie
## fertig wurde. Syndicate Wars hatte solche Stummel an jedem zweiten Turm.
static func _bridge(site: Site) -> void:
	if site.sides.is_empty():
		return
	var mats := site.materials
	var size := site.size
	var floors := int(size.y / Config.FLOOR_HEIGHT)
	if floors < 5:
		return
	var n: Vector3 = site.sides[site.rng.randi() % site.sides.size()]
	var f := clampi(floors / 2 + site.rng.randi_range(-1, 1), 2, floors - 2)
	var slot := float(site.rng.randi_range(-1, 1))
	var tangent := n.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, n)
	var half_side := MeshFactory.side_half_length(size, n)
	if half_side < 2.4:
		return
	var t := slot * (half_side - 2.0)
	if not _free(site, n, t - 1.4, t + 1.4):
		return
	_claim(site, n, t - 1.4, t + 1.4)
	var y := -size.y / 2.0 + float(f) * Config.FLOOR_HEIGHT + 1.5
	# Kasten des Gangs (2,6 breit, 2,8 hoch) für _bands: Das Band dieser Etage endet an seinen Flanken (siehe _cutout).
	_cutout(site, n, Rect2(t - 1.3, y - 1.4, 2.6, 2.8))
	var gangway := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.6, 2.8, 3.0, n)),
		mats.make(Color(0.2, 0.22, 0.26), 0.6, 0.5), n * (half_ext + 1.5) + tangent * t + Vector3(0.0, y, 0.0))
	_add(site, site.body, gangway)
	var face := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.2, 2.2, 0.1, n)),
		mats.emissive(site.accent, LIT_SURFACE), n * (half_ext + 3.03) + tangent * t + Vector3(0.0, y, 0.0), false)
	face.set_meta("mega_source", gangway)   # die leuchtende Stirn geht mit dem Gang (clear_mega_front)
	_add(site, site.body, face)


# ==============================================================================
#  WIEDERHOLUNG – Lamellen, Ringbänder, Etagenleisten, Spines
# ==============================================================================

## LAMELLEN: senkrechte Rippen über die ganze Höhe einer Kamera-Seite, alle 2 m, als EIN MultiMesh. Sie
## belegen die Seite ganz (_claim) – Decks und Röhren weichen aus – und merken sie als Lamellenseite (site.fin_sides):
## Nur dort baut _bands kein Band.
static func _fins(site: Site) -> void:
	if site.sides.is_empty():
		return
	var size := site.size
	var n: Vector3 = site.sides[site.rng.randi() % site.sides.size()]
	var tangent := n.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, n)
	var half_side := MeshFactory.side_half_length(size, n)
	var count := int((half_side * 2.0 - 1.6) / FIN_STEP)
	if count < 3:
		return
	_claim(site, n, -half_side, half_side)
	site.fin_sides.append(n)   # nur DIESE Seite lässt _bands aus (nicht jede, auf der irgendetwas eingetragen ist)
	var height := size.y - FACADE_START - 0.4
	var fin := MeshFactory.box(MeshFactory.wall_box(0.3, height, 0.7, n))
	var xforms: Array[Transform3D] = []
	for i in count:
		var t := (float(i) - float(count - 1) / 2.0) * FIN_STEP
		xforms.append(_at(n * (half_ext + 0.35) + tangent * t + Vector3(0.0, -size.y / 2.0 + FACADE_START + height / 2.0, 0.0)))
	_multi(site, site.body, fin, site.materials.make(Color(0.2, 0.22, 0.26), 0.5, 0.6), xforms, true, 0.0)


## RINGBÄNDER auf Sturzhöhe (LINTEL): ein 0,4 m vorstehendes Band mit Leuchtkante obenauf, alle every Etagen – im
## Sichtband der Spielkamera dichter (_band_step). Vier bis acht waagerechte Lichtlinien übereinander liest man aus
## 100 m als Hochhaus, lange bevor man ein Fenster erkennt. Je Seite zwei MultiMeshes (Band, Kante).
##
## TURMFUSS-PAKET 2026-11-12 (Config.tower_bands_on). Bis dahin fragte diese Stelle _free() über die ganze Seite und ließ
## damit jede Seite aus, auf der IRGENDETWAS stand – gemeint war nur die Lamellenseite. Festung und Krone hatten nie
## Bänder, Spine und Decks nur auf leeren Seiten. Jetzt:
##  * DAS BAND WEICHT NUR DEN LAMELLEN (site.fin_sides). Röhre (1,0 m tief), Strebepfeiler (0,8), Kühlrippen (0,85) und
##    Skydecks sind tiefer als das Band (0,4): Es verschwindet darin und kommt dahinter wieder heraus. Spines (0,14)
##    kreuzt es davor. Am Brückenstummel endet es (site.cutouts).
##  * DICHTER TAKT im Sichtband: Türme über 30 m setzten ihre Bänder auf 5,7 / 14,7 / 23,7 m – im Bild blieb eines.
##    Jetzt 5,7 / 11,7 / 20,7 / 29,7 m (nur Häuser auf Straßenniveau; Türme bis 30 m hatten den Takt schon).
##  * ARME VIERTEL: Die Leuchtkante folgt dem Neon-Faktor des Viertels (BAND_EDGE_STEPS), in den Slums bleibt nur das
##    dunkle Band.
##  * DER PLANER SIEHT DIE ALTE WELT (Meta "plan_box", underground_plan._body_shapes): Lose Teile am Körper sperren
##    Luftbrücken und Kellerkiosks. Seiten, die früher kein Band hatten, melden einen leeren Kasten; Seiten mit neuem
##    Takt den Kasten der alten Reihe; unveränderte Seiten tragen kein Meta (sie SIND die alte Reihe, auch nachdem
##    clear_mega_front sie vor einer Riesenwand zerschnitten hat).
## Schalter aus oder BANDS_LEGACY_TYPES (Wohnsilo): Zeile für Zeile das alte Verhalten.
## Zieht NICHTS aus site.rng und trägt nichts in claims/blockers ein – wer danach baut, würfelt wie bisher.
static func _bands(site: Site, every: int) -> void:
	if site.sides.is_empty():
		return
	var legacy: bool = not Config.tower_bands_on() or site.type_key in BANDS_LEGACY_TYPES
	var mats := site.materials
	var size := site.size
	var band_mat := mats.make(Color(0.24, 0.26, 0.31), 0.6, 0.4)
	# Bandhöhen – für alle Seiten dieselben. old_rows = der Takt von vorher (für den Kasten des Planers).
	var old_rows := _band_rows(site, every, false)
	var rows := old_rows
	if not legacy and site.street_level:
		rows = _band_rows(site, every, true)
	var same_rows: bool = rows == old_rows
	# Leuchtkante: alt immer LIT_LINE; neu nach Viertel, in den Slums (step < 0) keine
	var step := 0 if legacy else _district_step(site.neon)
	var strip_mat: Material = null
	if legacy:
		strip_mat = mats.emissive(site.accent, LIT_LINE)
	elif step >= 0:
		strip_mat = mats.emissive(site.accent, float(BAND_EDGE_STEPS[step]))
	for n: Vector3 in site.sides:
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		# die Regel von vorher: Jede Belegung sperrte die ganze Seite. Der Planer soll genau diese Seiten sehen.
		var was_free := _free(site, n, -half_side, half_side)
		if legacy:
			if not was_free:
				continue
		elif n in site.fin_sides:
			continue   # Lamellenseite
		var tangent := n.cross(Vector3.UP)
		var ext := _corner_extension(site, n, BAND_OUT)
		var length := half_side * 2.0 + ext.x + ext.y
		var shift := (ext.y - ext.x) / 2.0
		var band := MeshFactory.box(MeshFactory.wall_box(length, 0.3, BAND_OUT, n))
		var strip := MeshFactory.box(MeshFactory.wall_box(length - 0.2, STRIP, STRIP, n))
		var bands: Array[Transform3D] = []
		var strips: Array[Transform3D] = []
		var cut_any := false
		for y: float in rows:
			var cuts: Array[Vector2] = []
			if not legacy:
				cuts = _band_cuts(site, n, y)
			if cuts.is_empty():
				# der Normalfall – Zeile für Zeile die Lage von vor dem Umbau
				bands.append(_at(n * (half_ext + BAND_OUT / 2.0) + tangent * shift + Vector3(0.0, y, 0.0)))
				strips.append(_at(n * (half_ext + BAND_OUT - STRIP / 2.0 - 0.02) + tangent * shift
					+ Vector3(0.0, y + 0.15 + STRIP / 2.0 - 0.03, 0.0)))
				continue
			# Aussparung (Brückenstummel): Abschnitte links und rechts als gestauchte Instanzen desselben Meshes. Die
			# Leuchtkante ist an den freien Bandenden 0,1 m kürzer (wie ihr Mesh), an der Aussparung läuft sie mit dem Band.
			cut_any = true
			var band_at := n * (half_ext + BAND_OUT / 2.0) + Vector3(0.0, y, 0.0)
			var strip_at := n * (half_ext + BAND_OUT - STRIP / 2.0 - 0.02) + Vector3(0.0, y + 0.15 + STRIP / 2.0 - 0.03, 0.0)
			for part: Vector2 in _band_sections(shift - length / 2.0, shift + length / 2.0, cuts):
				bands.append(_band_piece(band_at, tangent, part, length))
			for part: Vector2 in _band_sections(shift - length / 2.0 + 0.1, shift + length / 2.0 - 0.1, cuts):
				strips.append(_band_piece(strip_at, tangent, part, length - 0.2))
		if bands.is_empty():
			continue
		# Meta "ring_band": für Messläufe zählbar (welcher Turm trägt Bänder), sonst liest es niemand
		var band_node := _multi(site, site.body, band, band_mat, bands, true, 0.0)
		band_node.set_meta("ring_band", "band")
		var strip_node: MultiMeshInstance3D = null
		if not strips.is_empty():
			if strip_mat != null:
				strip_node = _multi(site, site.body, strip, strip_mat, strips, false, 0.0)
			elif was_free:
				# Slums, Seite mit Band von früher: Die Kante bleibt als dunkler Grat stehen (Bandmaterial) – der Planer
				# sah sie dort immer, ihre Oberkante liegt 19 cm über dem Band.
				strip_node = _multi(site, site.body, strip, band_mat, strips, false, 0.0)
		if strip_node != null:
			strip_node.set_meta("ring_band", "edge")
		if legacy or (was_free and same_rows and not cut_any):
			continue   # die Reihe von vorher – der Planer liest sie wie immer
		# PLANER (siehe Kopf): alter Kasten bzw. leerer Kasten für Seiten ohne Band von früher
		var band_box := AABB()
		var strip_box := AABB()
		if was_free:
			var old_bands: Array[Transform3D] = []
			var old_strips: Array[Transform3D] = []
			for y: float in old_rows:
				old_bands.append(_at(n * (half_ext + BAND_OUT / 2.0) + tangent * shift + Vector3(0.0, y, 0.0)))
				old_strips.append(_at(n * (half_ext + BAND_OUT - STRIP / 2.0 - 0.02) + tangent * shift
					+ Vector3(0.0, y + 0.15 + STRIP / 2.0 - 0.03, 0.0)))
			band_box = _row_box(band, old_bands)
			strip_box = _row_box(strip, old_strips)
			if not band_box.has_surface() or not strip_box.has_surface():
				continue   # ohne Fenster kennt die Engine keine Instanzkästen: dann liest der Planer wie vorher den Knoten
		band_node.set_meta("plan_box", band_box)
		if strip_node != null:
			strip_node.set_meta("plan_box", strip_box)


## ETAGENLEISTEN: eine Leuchtleiste je Etage auf Sturzhöhe, 60 % der Front breit und an EIN Ende gerückt –
## die asymmetrische Lichtsignatur, an der man den Turm wiedererkennt. Ein MultiMesh je Seite.
static func _strips(site: Site) -> void:
	if site.sides.is_empty():
		return
	var size := site.size
	var bottom := -size.y / 2.0
	var floors := int(size.y / Config.FLOOR_HEIGHT)
	var first := 1 if site.street_level else 0
	var strip_mat := site.materials.emissive(site.accent, LIT_LINE)
	for n: Vector3 in site.sides:
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		var length := _banded(half_side * 2.0 * 0.6, 1.0)
		if length < 3.0 or length > half_side * 2.0 - 2.0:
			continue
		var side := 1.0 if site.rng.randf() < 0.5 else -1.0
		# 0,9 m Abstand zum Fassadenende: dort stehen bei "Kanten" die Spines (0,3 breit bei half_side - 0,45)
		var t := side * (half_side - length / 2.0 - 0.9)
		var tangent := n.cross(Vector3.UP)
		var strip := MeshFactory.box(MeshFactory.wall_box(length, STRIP, 0.12, n))
		var xforms: Array[Transform3D] = []
		for f in range(first, floors):
			var y := bottom + float(f) * Config.FLOOR_HEIGHT + LINTEL
			if y > size.y / 2.0 - 0.5:
				break
			xforms.append(_at(n * (half_ext + 0.06) + tangent * t + Vector3(0.0, y, 0.0)))
		if xforms.is_empty():
			continue
		_multi(site, site.body, strip, strip_mat, xforms, false, 0.0)


## LICHTSPINES: senkrechte Leuchtleisten (0,3 m) an beiden Enden jeder Kamera-Seite, vom Vordach bis kurz
## unter die Krone. Die beleuchtete Gebäudekante ist das älteste Zeichen des Genres.
static func _spines(site: Site) -> void:
	if site.sides.is_empty():
		return
	var size := site.size
	var height := size.y - FACADE_START - 0.6
	if height < 6.0:
		return
	var mat := site.materials.emissive(site.accent, LIT_STRIP - 0.2)
	for n: Vector3 in site.sides:
		var tangent := n.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		if half_side < 2.0:
			continue
		var spine := MeshFactory.box(MeshFactory.wall_box(0.3, height, 0.14, n))
		for s: float in [-1.0, 1.0]:
			var t := s * (half_side - 0.45)
			if not _free(site, n, t - 0.15, t + 0.15):
				continue
			_claim(site, n, t - 0.15, t + 0.15)
			_add(site, site.body, MeshFactory.instance(spine, mat,
				n * (half_ext + 0.07) + tangent * t + Vector3(0.0, -size.y / 2.0 + FACADE_START + height / 2.0, 0.0), false))


# ==============================================================================
#  DACH – Holo-Ringe, Landeplatz, Kühlschlote, Schüsseln
# ==============================================================================

## HOLO-RINGE: zwei leuchtende Tori 5 und 6,4 m über dem obersten Dach, der obere leicht gekippt. Sie
## schweben über HEAD_ROOM (2,0) – für die Dachnavigation existieren sie nicht – und über allem, was der
## Stadtbau dort oben abstellt (Antennenmast 3,5, Banner 3,3). Nicht neben einer Werbetafel (bis 6 m hoch).
static func _holo(site: Site) -> void:
	if site.roof_busy:
		return
	var roof := site.roof_size
	var r := minf(snappedf(minf(roof.x, roof.z) * 0.32, 0.5), 6.0)
	if r < 2.0:
		return
	var top := roof.y / 2.0
	var mat := site.materials.emissive(site.accent, LIT_RING)
	_add(site, site.roof_body, MeshFactory.instance(MeshFactory.torus(r, r + 0.35, 28, 8), mat, Vector3(0.0, top + 5.0, 0.0), false))
	var r2 := maxf(1.5, snappedf(r * 0.6, 0.5))
	var upper := MeshFactory.instance(MeshFactory.torus(r2, r2 + 0.3, 24, 8), mat, Vector3(0.0, top + 6.4, 0.0), false)
	upper.rotation.x = deg_to_rad(12.0)
	_add(site, site.roof_body, upper)
	# SKY-TÄNZERIN (Pleasure District, Nutzer 2026-10-14): In etwa jeder zweiten Ringsäule schwebt eine 5-m-Tänzerin,
	# Hüfte im unteren Ring (5,0), Schultern im oberen (6,4). Füße 2,35 über der Dachkante, also über Deck (0,25) +
	# Rooftop.HEAD_ROOM (2,0) – für die Dachnavigation existiert sie nicht. Kein Zug aus site.rng, Wahl aus der Position
	# (Salz 9866). Meta "sky_dancer" am Hauptkörper: Das Turmprogramm (advertising_builder._holo_rings) stellt dann
	# keine zweite in seine Ringe.
	if Districts.at_position(site.at) == "vergnuegen" and not site.body.has_meta("sky_dancer") \
			and posmod(hash(Vector3i(roundi(site.at.x * 10.0), 9866, roundi(site.at.z * 10.0))), 2) == 0:
		var key: int = hash(Vector3i(roundi(site.at.x * 10.0), 9867, roundi(site.at.z * 10.0)))
		var girl := HoloDancer.create(site.roof_body, 5.0, posmod(key, HoloDancer.PALETTES.size()),
			float(posmod(key >> 5, 997)) / 997.0 * HoloDancer.LOOP, 0.8)
		if girl != null:
			girl.position = Vector3(0.0, top + 2.35, 0.0)
			girl.rotation.y = PI / 4.0   # zur Kamera (+X/+Z)
			girl.set_meta("dressing", true)
			site.nodes += 1
			site.body.set_meta("sky_dancer", true)


## LANDEPLATZ: flache Scheibe mit Leuchtring und vier Randlichtern, alles unter Rooftop.STEP_OVER (0,6).
## Nicht auf einem begehbaren Deck (dort legt rooftop.gd seinen eigenen Belag) und nicht bei der Klinik
## (sie hat ihren Hubschrauberkreis aus building_builder).
static func _pad(site: Site) -> void:
	if _deck_roof(site) or site.roof_busy or site.type_key == "klinik":
		return
	var roof := site.roof_size
	var r := minf(snappedf(minf(roof.x, roof.z) * 0.3, 0.5), 5.0)
	if r < 2.0:
		return
	var mats := site.materials
	var deck := roof.y / 2.0 + Rooftop.DECK_HEIGHT
	_add(site, site.roof_body, MeshFactory.instance(MeshFactory.cylinder(r, 0.06),
		mats.make(Color(0.1, 0.11, 0.13), 0.9, 0.0), Vector3(0.0, deck + 0.03, 0.0)))
	_add(site, site.roof_body, MeshFactory.instance(MeshFactory.torus(r - 0.3, r, 24, 6),
		mats.emissive(site.accent.lerp(Color.WHITE, 0.5), 1.2), Vector3(0.0, deck + 0.08, 0.0), false))
	var lights: Array[Transform3D] = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			lights.append(_at(Vector3(sx * r * 0.8, deck + 0.16, sz * r * 0.8)))
	_multi(site, site.roof_body, MeshFactory.sphere(0.16, 0.32), mats.emissive(Color(1.0, 0.9, 0.6), 3.0),
		lights, false, Config.DETAIL_RANGE_SMALL)


## KÜHLSCHLOTE: drei Zylinder (3,2 / 4 / 5 m) mit glühendem Kragen in der hinteren Dachecke – außerhalb der
## Zone, in der der Stadtbau Klimageräte und Tanks abstellt (±size/3), und weit weg von den Kamera-Kanten,
## an denen die Posten stehen. Nur auf Dächern, die niemand betritt.
static func _stacks(site: Site) -> void:
	if _deck_roof(site) or site.roof_busy:
		return
	var roof := site.roof_size
	if minf(roof.x, roof.z) < 8.0:
		return
	var mats := site.materials
	var deck := roof.y / 2.0 + Rooftop.DECK_HEIGHT
	var corner := Vector2(-(roof.x / 2.0 - 1.0), -(roof.z / 2.0 - 1.0))
	var spots: Array[Vector2] = [corner, corner + Vector2(1.5, 0.0), corner + Vector2(0.0, 1.5)]
	var scales: Array[float] = [1.0, 1.25, 0.8]
	var stacks: Array[Transform3D] = []
	var collars: Array[Transform3D] = []
	for i in 3:
		var s := scales[i]
		stacks.append(Transform3D(Basis.from_scale(Vector3(1.0, s, 1.0)), Vector3(spots[i].x, deck + 2.0 * s, spots[i].y)))
		collars.append(_at(Vector3(spots[i].x, deck + 4.0 * s - 0.25, spots[i].y)))
	_multi(site, site.roof_body, MeshFactory.cylinder(0.55, 4.0), mats.make(Color(0.15, 0.15, 0.17), 0.8, 0.3), stacks, true, 0.0)
	_multi(site, site.roof_body, MeshFactory.torus(0.5, 0.68, 20, 6), mats.emissive(Color(1.0, 0.35, 0.12), LIT_RING), collars, false, 0.0)


## SCHÜSSELN: zwei Antennenschüsseln auf kurzen Masten am hinteren Dachrand, zur Kamera gekippt.
static func _dishes(site: Site) -> void:
	if _deck_roof(site) or site.roof_busy:
		return
	var roof := site.roof_size
	if minf(roof.x, roof.z) < 6.0:
		return
	var mats := site.materials
	var deck := roof.y / 2.0 + Rooftop.DECK_HEIGHT
	var rx := roof.x / 2.0 - 1.0
	var rz := roof.z / 2.0 - 1.0
	var spots: Array[Vector2] = [Vector2(-rx, 0.3 * rz), Vector2(-0.5 * rx, -rz)]
	var masts: Array[Transform3D] = []
	var dishes: Array[Transform3D] = []
	for spot in spots:
		masts.append(_at(Vector3(spot.x, deck + 0.8, spot.y)))
		dishes.append(Transform3D(Basis.from_euler(Vector3(deg_to_rad(-55.0), deg_to_rad(135.0), 0.0)),
			Vector3(spot.x, deck + 1.7, spot.y)))
	_multi(site, site.roof_body, MeshFactory.cylinder(0.06, 1.6), mats.metal, masts, true, Config.DETAIL_RANGE_MEDIUM)
	_multi(site, site.roof_body, MeshFactory.cylinder(0.6, 0.08), mats.make(Color(0.58, 0.58, 0.61), 0.6, 0.2),
		dishes, true, Config.DETAIL_RANGE_MEDIUM)


# ==============================================================================
#  SOCKEL – Vordach, Poller, Holo-Schild (nur Häuser auf Straßenniveau)
# ==============================================================================

## Vordach mit Leuchtkante, eine Pollerreihe (Türwege bleiben frei) und ein Holo-Schild an der Ecke.
## Alles ohne Kollision: Kollision würde ins NavMesh gebacken (siehe Kopf). Kaufhaus und Klinik haben ihr
## Vordach schon aus building_builder. Mit Config.tower_canopy_on() trägt das Vordach Leuchtfelder, eine Leiste auf der
## Kante und eine Lichtlache (_canopy_lit).
static func _base(site: Site) -> void:
	if not (site.type_key in ["kaufhaus", "klinik"]):
		_canopy(site)
	if site.rng.randf() < 0.65:
		_bollards(site)
	if site.rng.randf() < 0.5:
		_holo_post(site)


## Die Platte ist EINE flache BoxMesh-Platte und muss es bleiben: combat/marks.gd erkennt daran das Vordach, unter dem
## der Regen kein Blut auswäscht (schmale Kante ab 1,0 m, höchstens 0,45 m dick).
static func _canopy(site: Site) -> void:
	var mats := site.materials
	var size := site.size
	var bottom := -size.y / 2.0
	var slab_mat := mats.make(Color(0.2, 0.21, 0.24), 0.8, 0.2)
	var strip_mat := mats.emissive(site.accent, LIT_STRIP)
	var lit_on := Config.tower_canopy_on()
	var lit: Array[Vector3] = []   # Seiten mit Leuchtvordach – prune_alley_canopies räumt Gassenseiten später wieder ab
	for n: Vector3 in site.sides:
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var width := _banded(MeshFactory.side_half_length(size, n) * 2.0 - 0.6, 2.0)
		if width < 4.0:
			continue
		var mid := Vector3(0.0, bottom + CANOPY_Y, 0.0)
		_add(site, site.body, MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, STRIP, CANOPY_DEPTH, n)),
			slab_mat, mid + n * (half_ext + CANOPY_DEPTH / 2.0)))
		# Leuchtleiste UNTER der Vorderkante: von der Straße gesehen die Lichtlinie über den Köpfen
		_add(site, site.body, MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width - 0.2, STRIP, 0.12, n)),
			strip_mat, mid + n * (half_ext + CANOPY_DEPTH - 0.07) - Vector3(0.0, STRIP - 0.02, 0.0), false))
		if lit_on:
			_canopy_lit(site, n, width, half_ext, mid)
			lit.append(n)
	if not lit.is_empty():
		site.body.set_meta(CANOPY_SIDES_META, lit)


## LEUCHTVORDACH (Config.tower_canopy_on) an EINER Seite. Aus der Spielkamera (40° von oben) ist die Oberseite der Platte
## die größte Fläche am Turmfuß, und sie war dunkel. Drei Teile, alle Kinder des Hauskörpers (Schnittansicht, Stromausfall
## und Einsturz nehmen sie mit), alle mit Meta CANOPY_LIT_META = Seite (prune_alley_canopies):
##  1. LEUCHTFELDER in der Oberseite: je 2-m-Joch ein Feld 1,6 x 1,2 m in der Akzentfarbe, EIN MultiMesh. Die 0,4 m Platte
##     zwischen den Feldern sind die Sprossen – Glasdach, kein Lichtbalken. Fläche, darum LIT_CANOPY 1,25. Kein Feld, wo
##     Röhre oder Strebepfeiler durch die Platte stoßen (site.blockers); keine Aussparung und kein eigenes Feld an der Tür
##     (sie liegt unter der Platte). Typen in CANOPY_DARK_TYPES bleiben ohne Felder. In armen Vierteln fallen Felder aus
##     (Ortshash gegen den Neon-Faktor: defekte Felder passen zum Viertel).
##  2. LEUCHTLEISTE oben auf der Vorderkante (LIT_CANOPY_TOP, nach Viertel gestuft): die Kante, die man von oben sieht –
##     die alte Leiste hängt darunter und zeigt nach vorn nur 0,22 m.
##  3. LICHTLACHE auf dem Gehweg, nur an Fronten OHNE Schaufenster (dort liegt schon dessen Streifen) und in der TÜRFARBE
##     dieser Front. Vorgabe-Deckkraft: Damit ist es das Material mit Spur (light_pool_streak) – bei Nässe zieht die Lache
##     von selbst eine Spur zur Kamera, und Stromausfall wie Einsturz löschen sie wie jede andere Lache (GLOW_HIDE).
##     In armen Vierteln erst ab Faktor 0,5 und entsprechend dunkler.
## DER PLANER SIEHT NICHTS DAVON (underground_plan._body_shapes): Die Lache trägt "glow_only", Felder und Leiste einen
## leeren "plan_box" – Kellerkiosks und Luftbrücken stehen, wo sie ohne Leuchtvordach standen.
## KEIN Zug aus site.rng (und damit keiner vor den Würfen in _base), KEIN Light3D: Raster, Farbe und Lage stehen fest.
static func _canopy_lit(site: Site, n: Vector3, width: float, half_ext: float, mid: Vector3) -> void:
	var mats := site.materials
	var tangent := n.cross(Vector3.UP)
	var slab_top := mid.y + STRIP / 2.0
	var factor := site.neon
	if not (site.type_key in CANOPY_DARK_TYPES):
		var cells: Array[Transform3D] = []
		var bays := roundi(width / CANOPY_BAY)
		for i in bays:
			var t := -width / 2.0 + (float(i) + 0.5) * CANOPY_BAY
			# 0,1 m Luft je Seite: Ein Strebepfeiler, der das Feld nur am Rand streift, kostet es nicht
			if _blocker_at(site, n, t - CANOPY_FIELD_ALONG / 2.0 + 0.1, t + CANOPY_FIELD_ALONG / 2.0 - 0.1):
				continue
			if factor < 1.0 and DistrictLighting.hash01(site.at + n * half_ext + tangent * t, CANOPY_FIELD_SALT) > factor:
				continue   # armes Viertel: dieses Feld ist defekt und bleibt dunkle Platte
			cells.append(_at(tangent * t))
		if not cells.is_empty():
			var row := _multi(site, site.body,
				MeshFactory.box(MeshFactory.wall_box(CANOPY_FIELD_ALONG, CANOPY_FIELD_THICK, CANOPY_FIELD_DEEP, n)),
				mats.emissive(site.accent, LIT_CANOPY), cells, false, 0.0)
			# Der KNOTEN sitzt auf der Platte, die Instanzen sind nur entlang der Fassade versetzt: building_collapse hängt
			# jedes Kind nach seiner KNOTENhöhe in ein Paket – bei y = 0 führe die Feldreihe mit dem mittleren Paket des Turms.
			row.position = n * (half_ext + CANOPY_FIELD_BACK + CANOPY_FIELD_DEEP / 2.0) \
				+ Vector3(0.0, slab_top + CANOPY_FIELD_RISE - CANOPY_FIELD_THICK / 2.0, 0.0)
			row.set_meta(CANOPY_LIT_META, n)
			row.set_meta("plan_box", AABB())
	# Leiste: 2 cm hinter der Vorderkante (keine deckungsgleichen Stirnflächen), bis auf CANOPY_TOP_RISE in der Platte versenkt
	var step := _district_step(factor)
	if step >= 0:
		var top_strip := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width - 0.2, STRIP, STRIP, n)),
			mats.emissive(site.accent, float(CANOPY_TOP_STEPS[step])),
			n * (half_ext + CANOPY_DEPTH - STRIP / 2.0 - 0.02) + Vector3(0.0, slab_top + CANOPY_TOP_RISE - STRIP / 2.0, 0.0), false)
		top_strip.set_meta(CANOPY_LIT_META, n)
		top_strip.set_meta("plan_box", AABB())
		_add(site, site.body, top_strip)
	if Config.LIGHT_POOLS and factor >= 0.5 and not _shop_front(site, n):
		var tint := _door_neon(site, n).darkened(CANOPY_POOL_DIM)
		if factor < 1.0:
			tint = tint.darkened(1.0 - factor)
		var pool := MeshFactory.light_pool(mats.light_pool(tint), n * half_ext, n, -site.size.y / 2.0,
			CANOPY_POOL_RADIUS, width + 1.0)
		pool.set_meta(CANOPY_LIT_META, n)
		pool.set_meta("glow_only", true)   # reine Lichtfläche: für Kiosk- und Brückenplan gibt es sie nicht
		_add(site, site.body, pool)


## GASSENSEITEN RÄUMEN (Config.tower_canopy_on). Turmblöcke geben alle vier Seiten als Front: site.sides enthält damit
## auch Kameraseiten, die in die 3-m-Gasse zum Flügel zeigen. Beim Bau des Kerns steht der Flügel noch nicht – darum läuft
## das hier am ENDE jedes Hausbaus (building_builder._finish), gegen die schon gebauten Nachbarn (near aus
## _ctx.bodies_near, enthält body selbst noch nicht) und in BEIDE Richtungen. Entfernt werden nur die drei Leuchtteile
## (Meta CANOPY_LIT_META) der betroffenen Seite; Platte und Unterleiste bleiben wie eh und je. Kein Würfelzug.
static func prune_alley_canopies(body: Node3D, near: Array[Node3D]) -> void:
	for other: Node3D in near:
		if other == body or not is_instance_valid(other):
			continue
		_prune_canopy(body, other)
		_prune_canopy(other, body)


static func _prune_canopy(house: Node3D, blocker: Node3D) -> void:
	if not house.has_meta(CANOPY_SIDES_META):
		return
	var sides: Array = house.get_meta(CANOPY_SIDES_META)
	if sides.is_empty():
		return
	var own := _hull_size(house)
	var other := _hull_size(blocker)
	if own == Vector3.ZERO or other == Vector3.ZERO:
		return
	# Baukörper des Nachbarn im Koordinatensystem dieses Hauses. Häuser stehen achsparallel; wäre eines gedreht, liefert
	# Transform3D * AABB die umschließende Hülle – dann wird eher eine Seite zu viel geräumt als eine zu wenig.
	var box: AABB = (_world_of(house).affine_inverse() * _world_of(blocker)) * AABB(-other / 2.0, other)
	var foot := -own.y / 2.0
	# 5 cm Luft: Ein Flügel von genau zwei Etagen (6,0 m) soll nicht an einer Rundung scheitern
	if box.end.y < foot + CANOPY_ALLEY_HEIGHT - 0.05 or box.position.y > foot + CANOPY_Y:
		return   # zu niedrig (über die Bude schaut die Kamera hinweg) oder beginnt erst über dem Vordach
	var kept: Array[Vector3] = []
	for n: Vector3 in sides:
		var across: int = 0 if absf(n.x) > 0.0 else 2   # Achse der Normalen (x oder z) …
		var along: int = 2 - across                      # … und die entlang der Fassade
		var half_ext := MeshFactory.facade_half_extent(own, n)
		var half_side := MeshFactory.side_half_length(own, n)
		# nächste und fernste Kante des Nachbarn in Richtung der Normalen, gemessen ab der Fassadenflucht
		var gap_near: float = (box.position[across] if n[across] > 0.0 else -box.end[across]) - half_ext
		var gap_far: float = (box.end[across] if n[across] > 0.0 else -box.position[across]) - half_ext
		# so viel der Front deckt er (ein Nachbar über Eck oder neben dem Haus deckt nichts)
		var covered: float = minf(box.end[along], half_side) - maxf(box.position[along], -half_side)
		if gap_far <= 0.05 or gap_near >= CANOPY_ALLEY or covered < half_side:
			kept.append(n)
			continue
		for child: Node in house.get_children():
			if child.has_meta(CANOPY_LIT_META) and child.get_meta(CANOPY_LIT_META) == n:
				house.remove_child(child)
				child.queue_free()   # NIE free() mitten im Stadtbau (siehe advertising_builder.facade_screen)
	house.set_meta(CANOPY_SIDES_META, kept)


## Maße des Baukörpers (Meta "hull", MeshFactory.static_box) – ZERO, wenn der Knoten kein Haus ist.
static func _hull_size(body: Node3D) -> Vector3:
	for child: Node in body.get_children():
		if child is MeshInstance3D and child.has_meta("hull") and (child as MeshInstance3D).mesh is BoxMesh:
			return ((child as MeshInstance3D).mesh as BoxMesh).size
	return Vector3.ZERO


## Welttransform über die Elternkette – ohne global_transform, der Körper muss dafür nicht im Baum hängen.
static func _world_of(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


static func _bollards(site: Site) -> void:
	var mats := site.materials
	var size := site.size
	var bottom := -size.y / 2.0
	var posts: Array[Transform3D] = []
	for n: Vector3 in site.sides:
		var tangent := n.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, n)
		var half_side := MeshFactory.side_half_length(size, n)
		var reach := half_side - 0.9
		if reach < BOLLARD_STEP:
			continue
		var count := int(reach * 2.0 / BOLLARD_STEP) + 1
		for i in count:
			var t := -reach + float(i) * BOLLARD_STEP
			if t > reach + 0.01 or _near_door(site, n, t, DOOR_CLEAR):
				continue
			var foot := n * (half_ext + 1.0) + tangent * t
			posts.append(_at(foot + Vector3(0.0, bottom + 0.4, 0.0)))
	if posts.is_empty():
		return
	# ZERSTÖRBAR: Schaft und Leuchtkappe steckten bisher in ZWEI MultiMeshes – ein Objekt in zwei Feldern, und
	# props kennt ein Feld je Objekt. Ein Prop hätte den Schaft weggenommen und die Kappe in 0,86 m Höhe
	# schweben lassen. Beide liegen jetzt als ZWEI OBERFLÄCHEN in EINEM Mesh (Godot instanziert jede Oberfläche
	# für sich): gleich viele Draw Calls wie vorher, aber ein Knoten weniger und ein ganzer Poller je Instanz.
	# Preis: Das Mesh ist nicht mehr aus dem Cache, sondern je Turm eines – die Leuchtkappe trägt die Akzentfarbe
	# des Turms, ein geteiltes Mesh könnte nur EINE Farbe führen. Rund 100 Türme x ~100 Dreiecke ist nichts.
	# KEINE Kollision (Hausregel 2 oben): props trifft über sein eigenes Raster, nicht über Kollisionsformen.
	var bollard := _bollard_mesh(mats.make(Color(0.18, 0.19, 0.22), 0.6, 0.5), mats.emissive(site.accent, LIT_STRIP))
	var field := _multi(site, site.body, bollard, null, posts, true, Config.DETAIL_RANGE_SMALL)
	var no_collision := []
	no_collision.resize(posts.size())   # je Instanz ein Platz, immer null – die Liste wird je Instanz gelesen
	LandmarkKit.tag_prop_clutter(field, "bollard", no_collision)


## Poller aus Schaft (r 0,11 x 0,8) und Leuchtkappe (r 0,13 x 0,12, 0,46 m über der Schaftmitte) als EIN Mesh
## mit zwei Oberflächen. Der Ursprung liegt in der Schaftmitte – genau dort, wo die Instanz vorher saß, damit
## sich an der Lage der Poller nichts ändert.
static func _bollard_mesh(post_material: Material, cap_material: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(MeshFactory.cylinder(0.11, 0.8), 0, Transform3D.IDENTITY)
	var mesh := surface.commit()
	surface.clear()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(MeshFactory.cylinder(0.13, 0.12), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.0)))
	surface.commit(mesh)
	mesh.surface_set_material(0, post_material)
	mesh.surface_set_material(1, cap_material)
	return mesh


## Kleines Holo-Schild auf einem Pfosten an der Fassadenecke, diagonal zur Kamera gedreht.
static func _holo_post(site: Site) -> void:
	var mats := site.materials
	var size := site.size
	var bottom := -size.y / 2.0
	var n: Vector3 = site.sides[site.rng.randi() % site.sides.size()]
	var s := 1.0 if site.rng.randf() < 0.5 else -1.0
	var half_side := MeshFactory.side_half_length(size, n)
	if half_side < 3.0:
		return
	var t := s * (half_side - 0.7)
	if _near_door(site, n, t, 2.0):
		return
	var tangent := n.cross(Vector3.UP)
	var foot := n * (MeshFactory.facade_half_extent(size, n) + 1.4) + tangent * t
	# Mast und Schild hängen an einem Träger auf dem Fußpunkt und sind damit EIN beschießbares Objekt (Sorte
	# "holo" wie der Holo-Projektor der Werbung – gleiche Sprache: Glassplitter und Flackern). Ohne den Träger
	# wären es zwei Meshes am Hauskörper, die man einzeln nicht ansprechen kann. Trefferhöhe 3,65 m: Mast 3,4 m,
	# darüber ragt das Schild bis 3,65 m. KEINE Kollision (Hausregel 2 oben).
	var post := Node3D.new()
	post.name = "HoloPost"
	post.position = foot + Vector3(0.0, bottom, 0.0)
	_add(site, site.body, post)
	LandmarkKit.tag_prop_standing(post, "holo", 3.65)
	post.add_child(MeshFactory.instance(MeshFactory.cylinder(0.07, 3.4), mats.metal, Vector3(0.0, 1.7, 0.0)))
	var panel := MeshFactory.instance(MeshFactory.box(Vector3(0.9, 1.3, 0.1)), mats.emissive(site.accent, LIT_SURFACE),
		Vector3(0.0, 3.0, 0.0), false)
	panel.rotation.y = PI / 4.0
	post.add_child(panel)
