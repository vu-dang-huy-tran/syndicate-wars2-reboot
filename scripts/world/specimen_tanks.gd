extends RefCounted
## specimen_tanks.gd – PRÄPARATTANKS des CYBER LABS (Nutzer 2026-10-13: „Rebuild the cyber lab so that ROBOT BODY PARTS are
## visible in OTHER EXPERIMENT TUBES.“). Die OP-Röhre ist Milchglas und zeigt nur Schatten (surgery_tube.gd); diese Tanks sind
## KLARE Schaubehälter: In jedem schwebt EIN Roboterteil an Kabeln vom Deckel, dreht sich langsam in einer getönten Lösung
## mit aufsteigenden Bläschen und bewegt seine Gelenke (Arm greift, Bein beugt, Kopf spricht, Brust atmet).
## WELCHE TEILE (Nutzer 2026-10-13: „Die Verhältnisse stimmen nicht. Wie kann eine Hand so groß sein? Und es soll ein Arm
## dargestellt sein. Das sind ja die Teile, die in den Agenten eingesetzt werden sollen“): genau die vier Einbauteile des
## Labors (Shop.PARTS: Brust, Arme, Kopf, Beine) in ECHTER Größe neben einem 1,8-m-Agenten – Längen und Gelenke aus der
## Figur selbst (humanoid_builder: UPPER_ARM, FOREARM, THIGH, SHIN, Schulter- und Kopfhöhe), Dicken aus deren Radien. Keine
## Lesbarkeits-Vergrößerung mehr (vorher 1,4- bis 1,5-fach; die „große Hand“ maß Handfläche bis Fingerspitze 0,67 m). Stil wie die Originalbilder
## des Cryo-Tanks (scripts/data/cryo_parts.gd): dunkle, segmentierte Muskelstränge um Chromknochen, Gelenke leuchten.
##
## DOCK UND KAPSEL (Nutzer 2026-10-13: „Tubes are also sometimes driven up into the ceiling and lowered somewhere else. It should
## look like a FACTORY.“): Ein Tank besteht seitdem aus zwei Teilen. Das DOCK ist der feste Sockel – er ist das Möbelstück
## (Kollisionsquader, Loch im Etagennetz, Deckung, Hover-Gitter), die Navigation ändert sich also nie. Die KAPSEL ist alles darüber
## (Kragen, Glas, Lösung, Teil, Deckel mit Nabe, Streben) und fährt: Die Hängebahn (lab_conveyor.gd) greift sie an der Nabe, hebt
## sie aus dem Dock in den Deckenschlitz, trägt sie darin entlang und setzt sie in einem freien Dock ab. Ein leeres Dock meldet „LEER“:
## beide Dioden und ein Ring auf dem Sockel blinken bernstein (lab_signal.gdshader), die Klemmbacken stehen offen.
## Die Rohre gehen seitdem unten aus dem Sockel in die Wand (vorher vom Deckel – die fuhren mit und hätten an der Wand gerissen).
##
## AUFBAU je Tank (lokal wie jedes Möbelstück aus interior_kit.Floor.put: +X entlang der Wand, +Z zur Wand, y vom Boden):
##   Stück (Piece, props.gd-Knoten)
##     ShardSkin     unsichtbarer Quader im Glasmaterial – props._skin nimmt für die Splitter das GRÖSSTE Mesh direkt unter
##                   dem Stück; ohne ihn splitterte das Glas schwarz
##     SpecimenTank  (Tank = DOCK, unten):
##       Housing     Sockel mit Leuchtband und Lichtscheibe, Rohre in die Wand, Schild – EIN Mesh, Vertexfarben
##       Jaws        drei Klemmbacken um den unteren Kragen (offen = leer, zu = Kapsel verriegelt)
##       EmptyRing   blinkender Ring auf dem Sockel – nur am leeren Dock
##       Led0/Led1   Statusdioden (Palette der Etage; leer: blinken bernstein)
##       Puddle      Lache auf dem Boden – erst nach dem Treffer sichtbar
##       Capsule     (Capsule, unten) – fehlt am leeren Dock; unterwegs hängt sie weiter am Dock, aus dem sie kam:
##         ShardSkin unsichtbarer Glasquader, das einzige Mesh DIREKT unter der Kapsel (Splitter, wenn sie an der Bahn
##                   getroffen wird – dann ist sie selbst das Prop)
##         Body/Housing  Kragen, Deckel, Nabe, Lager, Streben – EIN Mesh, Vertexfarben
##         Body/Liquid   Glaszylinder mit Lösung (specimen_tank_liquid.gdshader), wirft keinen Schatten
##         Body/Part     Roboterteil samt Drehteller und herabhängender Kabel – EIN Mesh je Sorte, Bewegung im Shader
##                       (specimen_tank_part)
##         Body/Shards   gezackter Glasrest am Sockel und unter dem Deckel – erst nach dem Treffer sichtbar
## KOSTEN: 12 MeshInstance3D je besetztem Dock, davon 7 sichtbar (Sockel, Backen, zwei Dioden, Kapselgehäuse, Lösung, Teil –
## der Ring nur am leeren Dock, das dafür keine Kapsel hat). Meshes und Materialien entstehen EINMAL je Lauf (statische Caches, Material je Tönung bzw. beim Teil
## je Sorte und Tönung), Bewegung nur im Shader – kein _process, nichts, solange die Etage nicht gezeigt wird. Den Takt eines
## Teils trägt seit der Hängebahn die KAPSEL (Instanz-Parameter phase_cell), nicht mehr die Weltstelle: Er sprang sonst beim
## Transport alle 10 cm.
## DREHEN UND BEWEGEN (Nutzer 2026-10-13: „Die Teile sollen sich in der Röhre langsam drehen. Sie sollen sich auch etwas
## bewegen. Zum Beispiel soll der Arm sich anwinkeln und greifen“): Das Teil dreht ganz herum, die Kabel hängen dafür an einem
## Drehteller (_hang, Lager im Gehäuse). Die Gelenke bewegt der Vertex-Shader über ein GERIPPE im Mesh: Build schreibt je Punkt
## Glied (UV.x) und die Drehpunkte der Finger-/Zehenkette (CUSTOM0..2), die festen Gelenke (Schulter, Ellbogen, Handgelenk …)
## kommen als Uniforms ins Material (_part_material). Billigster robuster Weg: weiter EIN Mesh, EIN Zeichenaufruf, keine
## Knoten, kein Skeleton, keine CPU je Bild – Begründung und Bewegungsplan im Kopf von specimen_tank_part.gdshader.
## ZERSCHIESSEN läuft über den gewöhnlichen Möbelweg (props._smash_furniture: Splitter, Funken, stumm) – der kippt das Stück
## allerdings um. Ein Tank kippt nicht: Der Tank-Knoten merkt am eigenen Transform-Wechsel, dass sein Stück sich NEIGT
## (props kippt es per Tween), löst sich davon (top_level) und bleibt aufrecht stehen. Dann bricht das Glas: Lösung weg, Glasrest
## und Lache an, Licht aus, Dioden auf Alarm, das Teil fällt auf den Sockel, die Kabel reißen ab. Geschoben (schwere Möbel weichen
## einer laufenden Figur seitlich aus) wird er wie jedes Möbel – das ist nur eine Verschiebung, keine Neigung.
## Dieselbe Neigung entsteht, wenn eine Figur einen Tank über PUSH_MAX hinausschiebt (props kippt ihn dann um) – auch dann bricht
## das Glas; zerschossen wird er danach trotzdem noch (Splitter).
## Ein LEERES Dock bricht genauso (Dioden auf Alarm, Licht aus), nur ohne Glas und Lache. Ein zerbrochenes Dock nimmt die Bahn
## nicht mehr an. Eine Kapsel, die UNTERWEGS getroffen wird (lab_conveyor meldet sie dafür als eigenes Prop an), bricht in der
## Luft, kippt um und fällt auf den Boden (Capsule.shatter_falling).
## IN DIE DECKE (Nutzer 2026-10-13: „driven up INTO the ceiling“): Die Bahn hebt eine Kapsel seitdem 1,2 m hoch in einen
## Deckenschlitz. Gehäuse, Lösung und Teil schneiden alles über der Deckenebene weg (Instanz-Parameter ceiling_y in ihren Shadern,
## Capsule.clip_at – gesetzt von lab_conveyor, sobald es die Kapsel greift).
## STROM (power_grid.gd, Nutzer 2026-10-13: „no power there any more: everything DARK there“): Alle Shader des Tanks tragen den
## Instanz-Parameter powered (PowerGrid stellt ihn je Mesh auf 0/1): Lösung, Leuchtbänder, Gelenke und Signallichter glimmen ohne
## Strom nur noch. Dioden aus der Palette (led_green/led_amber) schaltet PowerGrid über deren Material.
## KEIN Vorladen von interior_kit.gd (interior_kit lädt diese Datei vor – ein Ring wäre ein Parse-Fehler).

const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Config = preload("res://scripts/config.gd")
const LIQUID_SHADER := preload("res://shaders/specimen_tank_liquid.gdshader")
const PART_SHADER := preload("res://shaders/specimen_tank_part.gdshader")
const HOUSING_SHADER := preload("res://shaders/specimen_tank_housing.gdshader")
const SIGNAL_SHADER := preload("res://shaders/lab_signal.gdshader")
const Figure = preload("res://scripts/characters/humanoid_builder.gd")   # nur Maße (Konstanten) der Agentenfigur

## Stellfläche an der Wand (Breite entlang der Wand, Tiefe in den Raum) – wie das alte Labor-„tank“-Stück
const SPOT := Vector2(1.1, 1.1)
const BASE_HEIGHT := 0.3        # Oberkante des Sockels = Unterkante des Glases
const GLASS_RADIUS := 0.42      # Glas innen (Lösung); Kragen und Deckel stehen etwas darüber hinaus
const GLASS_HEIGHT := 1.7       # bis 2,0 m – darüber Deckel und Nabe
const FILL := 1.48              # Füllhöhe über der Glasunterkante: 22 cm Luftspalt mit Meniskus
## Mitte des schwebenden Teils über dem Boden (jedes Teil ist auf seine Höhenmitte zentriert, _part): das längste, das Bein
## (0,98 m), reicht aufrecht von 0,58 bis 1,56 m – 27 cm über dem Glasboden, 22 cm unter dem Spiegel (BASE_HEIGHT + FILL = 1,78)
const FLOAT_Y := 1.07
const CABLE_TOP := 1.97         # Unterkante des oberen Kragens – dort hängen die Kabel
## Oberkante für props.gd beim Anmelden (Kollision bis FURNITURE_COLLISION_TOP – JEDES Dock gleich, auch das leere: Die
## Kollision und das Netzloch hängen am Dock, nicht an der Kapsel) und für die Wandblende hinter Wandstücken
## (interior_kit._back_panels): knapp über der Nabe. Vorher 2,55 bis zu den Deckelrohren, die gibt es seit der Hängebahn nicht mehr.
## Die TREFFERHÖHE stellt lab_conveyor danach je Zustand um (CAPSULE_TOP besetzt, DOCK_TOP leer).
const TOP := 2.3
## HÄNGEBAHN (lab_conveyor.gd, Nutzer 2026-10-13: „It should look like a FACTORY“):
const DOCK_TOP := 0.45        # Oberkante eines LEEREN Docks (Sockel und Klemmbacken) – seine Trefferhöhe
const GRIP_Y := 2.22          # Oberkante der Nabe auf dem Deckel: dort setzt die Klaue der Laufkatze auf
const CAPSULE_TOP := 2.24     # Trefferhöhe einer Kapsel ab ihrem Fuß (im Dock und unterwegs)
const CAPSULE_R := 0.5        # Grundriss-Radius der Kapsel samt Streben – Abstandsregel der Bahn
## Streben hinten: knapp außerhalb des Kragens (Außenradius 0,475) – vorher 0,36, da hätten sie beim Heben durch den Kragen
## geschnitten. Sie gehören zur Kapsel und tragen den Deckel, wenn das Glas zerschossen ist.
const STRUT_Z := 0.40
const JAW_OPEN := 0.14        # so weit gehen die Klemmbacken des Docks auf (Anteil des Radius)
const JAW_R := 0.51           # Mitte der geschlossenen Backen (der Kragen endet bei 0,475)
## Die vier Einbauteile, gleiche Schlüssel wie Shop.PARTS (scripts/data/shop.gd). interior_kit._lab_tank_rows mischt sie je
## Etage mit dem Laborwürfel und vergibt sie der Reihe nach: Bis zu vier Tanks einer Etage zeigen vier verschiedene Teile.
const PARTS := ["chest", "arms", "head", "legs"]
## Gerippe je Sorte im Part-Shader (uniform rig_kind)
const RIG_KIND := {"arms": 1, "legs": 2, "head": 3, "chest": 4}
## DREHTELLER unter dem Deckel (_hang): Radius der Scheibe und Abstand der zwei Ösen, an denen die Kabel hängen. Das feste Lager
## darüber gehört zum Gehäuse (_housing_mesh, SWIVEL_BEARING).
const SWIVEL_R := 0.075
const SWIVEL_LUG := 0.058
const SWIVEL_BEARING := 0.095
## Sichtbarkeitskasten des Teils (Teilraum): die ganze Lösung samt Drehteller. Die Gelenke schwenken Hand und Knie bis ~0,3 m
## aus der Ruhelage – ein extra_cull_margin um die schlanke Ruhe-AABB hätte das Teil am Bildrand weggeschnitten.
const PART_AABB := AABB(Vector3(-0.45, BASE_HEIGHT - FLOAT_Y - 0.05, -0.45), Vector3(0.9, CABLE_TOP - BASE_HEIGHT + 0.1, 0.9))
## Maße der Agentenfigur, die in humanoid_builder.build nur als lokale Werte stehen (Mann ohne Mantel; Radien oben/unten).
## Längen und Gelenkhöhen kommen direkt aus Figure.
const UPPER_ARM_R := Vector2(0.05, 0.04)
const FOREARM_R := Vector2(0.039, 0.03)
const THIGH_R := Vector2(0.09, 0.062)
const SHIN_R := Vector2(0.062, 0.042)
const SHOULDER_X := 0.182       # Schultergelenk seitlich = Mitte der Armkugel in der Brustpfanne
## Handgelenk bis Mittelfingerspitze: eine echte Hand (~10 % der Körpergröße). Die Figur trägt einen 0,12-m-Fäustling – als
## ausgestelltes Einbauteil mit einzelnen Fingern wäre der zu klein und hieße „Kinderhand“.
const HAND := 0.18

## Vertexfarben des Teils (siehe specimen_tank_part.gdshader): r Chrom, g Leuchten (1 Gelenk, 0,5 Auge), b Gummi, a Bewegung
const C_GUN := Color(0.0, 0.0, 0.0, 1.0)
const C_CHROME := Color(1.0, 0.0, 0.0, 1.0)
const C_JOINT := Color(0.0, 1.0, 0.0, 1.0)
const C_EYE := Color(0.0, 0.5, 0.0, 1.0)
const C_RUBBER := Color(0.0, 0.0, 1.0, 1.0)
## Vertexfarben des Gehäuses (specimen_tank_housing.gdshader): rgb Grundfarbe, a Leuchtanteil
const H_DARK := Color(0.11, 0.12, 0.14, 0.0)
const H_MID := Color(0.24, 0.25, 0.28, 0.0)
const H_PIPE := Color(0.36, 0.24, 0.14, 0.0)
const H_GLOW := Color(0.2, 0.22, 0.24, 1.0)
## Lichtscheibe im Sockel: schwach (Sichtprüfung 2026-10-13: mit 0,45 war sie durch die Lösung die hellste Fläche des Tanks;
## mit 0,15 und heller Grundfarbe unter dem Deckenspot noch immer – der Blick ging auf den Boden statt aufs Teil. Jetzt dunkel,
## das Licht „aus dem Sockel“ trägt der Verlauf in der Lösung)
const H_LAMP := Color(0.09, 0.1, 0.11, 0.06)
const H_LABEL := Color(0.6, 0.6, 0.56, 0.18)
## Warnfarbe der Hängebahn (Greifband der Nabe, Innenseite der Backen, Unterflasche, Luken und Enden des Deckenschlitzes) –
## Industriegelb. Sichtprüfung 2026-10-13: 0,6/0,46/0,09 wurde unter dem türkisen Laborlicht OLIV (nach der Beleuchtung lag Grün
## über Rot). Jetzt satter, mit wenig Grün; dazu leuchtet Lack im Gehäuse-Shader ein wenig selbst (specimen_tank_housing: eine
## Vertexfarbe mit großem r − b gilt dort als Lack).
const H_HAZARD := Color(0.9, 0.5, 0.03, 0.0)
const LED_SIZE := Vector3(0.05, 0.05, 0.05)
const SIGNAL_AMBER := Color(1.0, 0.55, 0.1)

static var _part_cache := {}    # Sorte -> {"mesh": ArrayMesh, "half_x": float, "half_y": float, "size": Vector3}
static var _misc_cache := {}    # "dock", "capsule", "jaws", "ring", "liquid", "shards", "puddle" -> Mesh
static var _mat_cache := {}     # Schlüssel mit Tönung -> Material


## Einen Tank unter das Stück piece hängen (interior_kit._lab_specimen ruft das nach Floor.piece_node). part = eine der PARTS,
## tint = Farbe der Lösung und des Leuchtens, skin = Material der Glassplitter (Palette "glass"/"tank"), leds = zwei
## Dioden-Materialien, alarm = Diode nach dem Treffer, dark = Material für die erloschene zweite Diode.
## with_capsule = false: nur das DOCK, leer (Hängebahn, siehe oben) – die Kapsel bringt später die Laufkatze.
## Liefert die Zahl der angelegten MeshInstance3D (für das MESH_BUDGET der Etage).
static func build(piece: Node3D, part: String, tint: Color, skin: Material, leds: Array, alarm: Material, dark: Material,
		with_capsule := true) -> int:
	var key := _tint_key(tint)
	var skin_node := MeshFactory.instance(MeshFactory.box(Vector3(2.0 * GLASS_RADIUS, GLASS_HEIGHT, 2.0 * GLASS_RADIUS)), skin,
		Vector3(0.0, BASE_HEIGHT + GLASS_HEIGHT / 2.0, 0.0), false)
	skin_node.name = "ShardSkin"
	skin_node.visible = false
	piece.add_child(skin_node)

	var tank := Tank.new()
	tank.upright = piece.transform
	piece.add_child(tank)
	tank.housing = MeshFactory.instance(_dock_mesh(), _housing_material(tint, key, true), Vector3.ZERO, true)
	tank.housing.name = "Housing"
	tank.add_child(tank.housing)
	tank.jaws = MeshFactory.instance(_jaws_mesh(), _housing_material(tint, key, true), Vector3.ZERO, false)
	tank.jaws.name = "Jaws"
	tank.add_child(tank.jaws)
	tank.empty_ring = MeshFactory.instance(_ring_mesh(), signal_material(0, 1.4), Vector3(0.0, BASE_HEIGHT + 0.016, 0.0), false)
	tank.empty_ring.name = "EmptyRing"
	tank.add_child(tank.empty_ring)
	for i in 2:
		var led_mat := leds[i % leds.size()] as Material
		var led := MeshFactory.instance(MeshFactory.box(LED_SIZE), led_mat, Vector3(-0.2 if i == 0 else 0.2, 0.13, -0.47), false)
		led.name = "Led%d" % i
		tank.add_child(led)
		tank.leds.append(led)
		tank.led_mats.append(led_mat)
	tank.empty_mat = signal_material(0, 2.4)
	tank.puddle = MeshFactory.instance(_puddle_mesh(), _puddle_material(tint, key), Vector3(0.0, 0.05, 0.0), false)
	tank.puddle.name = "Puddle"
	tank.puddle.visible = false
	tank.add_child(tank.puddle)
	tank.dead_housing = _housing_material(tint, key, false)
	tank.alarm = alarm
	tank.dark = dark
	var count := 7   # ShardSkin, Housing, Jaws, EmptyRing, zwei Dioden, Lache
	if with_capsule:
		var kind := part if PARTS.has(part) else String(PARTS[0])
		var capsule := _capsule(kind, tint, key, skin, Vector2(piece.position.x, piece.position.z))
		tank.dock(capsule)
		count += 5   # ShardSkin, Gehäuse, Lösung, Teil, Glasrest
	else:
		tank.show_state()
	return count


## Die KAPSEL (alles über dem Sockel, siehe oben). at = Lage des Stücks in der Etage: Blickrichtung des Teils und Takt von Teil
## und Bläschen (phase_cell) – kein Würfel, der Würfel der Etage bleibt, wo er war. Hängt noch an keinem Dock (Tank.dock).
static func _capsule(kind: String, tint: Color, key: String, skin: Material, at: Vector2) -> Capsule:
	var c := Capsule.new()
	c.kind = kind
	# Splitterhaut: das einzige Mesh DIREKT unter der Kapsel (siehe Kopf) – größer als alles, was props._skin sonst fände
	c.skin = MeshFactory.instance(MeshFactory.box(Vector3(2.0 * CAPSULE_R, CAPSULE_TOP - BASE_HEIGHT, 2.0 * CAPSULE_R)), skin,
		Vector3(0.0, (BASE_HEIGHT + CAPSULE_TOP) / 2.0, 0.0), false)
	c.skin.name = "ShardSkin"
	c.skin.visible = false
	c.add_child(c.skin)
	c.body = Node3D.new()
	c.body.name = "Body"
	c.add_child(c.body)
	c.housing = MeshFactory.instance(_capsule_mesh(), _housing_material(tint, key, true), Vector3.ZERO, true)
	c.housing.name = "Housing"
	c.body.add_child(c.housing)
	# Takt je Kapsel statt je Weltstelle (siehe Kopf): nie 0 – 0 hieße im Shader „aus der Weltlage“
	var cell := Vector2(fposmod(at.x, 97.0) + 0.5, fposmod(at.y, 89.0) + 0.5)
	c.liquid = MeshFactory.instance(_liquid_mesh(), _liquid_material(tint, key), Vector3(0.0, BASE_HEIGHT + GLASS_HEIGHT / 2.0, 0.0), false)
	c.liquid.name = "Liquid"
	c.liquid.set_instance_shader_parameter(&"phase_cell", cell)
	c.body.add_child(c.liquid)
	var info := _part(kind)
	var yaw := (fposmod(sin(at.x * 12.9898 + at.y * 78.233) * 43758.5453, 1.0) - 0.5) * 1.2
	c.part = MeshFactory.instance(info["mesh"], _part_material(tint, key, true, kind), Vector3(0.0, FLOAT_Y, 0.0), true)
	c.part.name = "Part"
	c.part.rotation.y = yaw
	c.part.custom_aabb = PART_AABB   # Gelenke und Drehung im Vertex-Shader: Kasten = ganze Lösung (siehe PART_AABB)
	c.part.set_instance_shader_parameter(&"phase_cell", cell)
	c.body.add_child(c.part)
	# Nach dem Treffer: auf dem Sockel liegend, ENTLANG der Wand (um Z gekippt) – quer dazu läge es auf die Kamera zu und sähe
	# verkürzt wie stehend aus (Sichtprüfung 2026-10-13). Liegehöhe aus der Ausdehnung des Teils: halbe Breite (x) wird Höhe, die
	# halbe Länge (y) zählt mit dem Rest der Neigung; dazu der obere Rand des Glaskragens.
	var lie := -1.42
	var half_x: float = info["half_x"]
	var half_y: float = info["half_y"]
	c.part_rest = Vector3(0.0, BASE_HEIGHT + 0.07 + half_x * absf(sin(lie)) + half_y * absf(cos(lie)) * 0.5, 0.0)
	c.part_lie = Vector3(0.0, 0.12, lie)
	c.shards = MeshFactory.instance(_shards_mesh(), _glass_material(tint, key), Vector3.ZERO, false)
	c.shards.name = "Shards"
	c.shards.visible = false
	c.body.add_child(c.shards)
	c.dead_housing = _housing_material(tint, key, false)
	c.dead_part = _part_material(tint, key, false, kind)
	c.puddle_mat = _puddle_material(tint, key)
	c.puddle_mesh = _puddle_mesh()
	return c


## Teilsorte für einen Stellplatz ohne Würfel (Labor-Wandstück "tank" aus älteren Reihenfolgen): fest aus der Lage.
static func part_for(at: Vector2) -> String:
	var v := fposmod(sin(at.x * 7.13 + at.y * 3.71) * 9187.31, 1.0)
	return String(PARTS[mini(int(v * PARTS.size()), PARTS.size() - 1)])


static func _tint_key(tint: Color) -> String:
	return "%d|%d|%d" % [roundi(tint.r * 32.0), roundi(tint.g * 32.0), roundi(tint.b * 32.0)]


## Metall der Hängebahn (Schiene, Laufkatze – lab_conveyor.gd): dasselbe Vertexfarben-Material wie das Tankgehäuse, Leuchtanteil
## in der Tönung der Etage. Je Tönung einmal.
static func metal_material(tint: Color) -> ShaderMaterial:
	return _housing_material(tint, _tint_key(tint), true)


## SIGNALLICHT (shaders/lab_signal.gdshader): mode 0 = Leer-Blinken des Docks, 1 = Rundumleuchte der Laufkatze (Instanz-Parameter
## active). Bernstein; je Modus und Stärke einmal.
static func signal_material(mode: int, energy: float) -> ShaderMaterial:
	var cache_key := "signal|%d|%.2f" % [mode, energy]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var mat := ShaderMaterial.new()
	mat.shader = SIGNAL_SHADER
	mat.set_shader_parameter("color", SIGNAL_AMBER)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("mode", mode)
	_mat_cache[cache_key] = mat
	return mat


# ------------------------------------------------------------------------------
#  Das DOCK als Knoten: merkt das Umkippen seines Stücks und zerbricht stattdessen; nimmt Kapseln auf und gibt sie her
# ------------------------------------------------------------------------------

class Tank extends Node3D:
	var kind := ""   # Sorte der Kapsel, die zuletzt hier eingedockt wurde ("" = leer gebaut) – für Messskripte
	var housing: MeshInstance3D
	var jaws: MeshInstance3D
	var empty_ring: MeshInstance3D
	var puddle: MeshInstance3D
	var leds: Array[MeshInstance3D] = []
	var led_mats: Array[Material] = []   # Dioden im Betrieb (besetzt)
	var empty_mat: Material              # Dioden am leeren Dock (blinken bernstein)
	var dead_housing: Material
	var alarm: Material
	var dark: Material
	## Eingedockte Kapsel; null = leer – auch während die Laufkatze die Kapsel trägt (sie hängt dann noch als Kind hier,
	## gehört aber der Bahn, siehe lab_conveyor)
	var capsule: Capsule = null
	## Lage des Stücks in der Etage, solange es aufrecht steht (beim Schieben mitgeführt)
	var upright := Transform3D.IDENTITY
	var broken := false
	var _pending := false

	func _init() -> void:
		name = "SpecimenTank"
		# Transform-Meldungen auch dann, wenn sich nur das Stück (der Elternknoten) bewegt – kostet nur bei Bewegung
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what != NOTIFICATION_TRANSFORM_CHANGED or broken or _pending:
			return
		var piece := get_parent() as Node3D
		if piece == null:
			return
		# Aufrecht (geschoben oder gar nicht bewegt): Lage merken. Geneigt: props kippt das Stück um – der Tank bricht.
		if piece.transform.basis.y.normalized().dot(Vector3.UP) > 0.9995:
			upright = piece.transform
			return
		_pending = true
		shatter.call_deferred()

	## Kapsel einsetzen (Bau oder Ankunft an der Hängebahn): Kind des Docks, genau auf dem Sockel, Backen zu, Dioden normal.
	func dock(c: Capsule) -> void:
		if c == null:
			return
		var parent := c.get_parent()
		if parent == null:
			add_child(c)
		elif parent != self:
			c.reparent(self, false)
		c.transform = Transform3D.IDENTITY
		capsule = c
		kind = c.kind
		set_jaws(0.0)
		show_state()

	## Kapsel freigeben (die Laufkatze hat sie gegriffen): Sie bleibt Kind dieses Docks, bis sie woanders eindockt – so
	## muss beim Abbruch (Etage wechselt mitten im Transport) nichts umgehängt werden.
	func undock() -> Capsule:
		var c := capsule
		capsule = null
		show_state()
		return c

	## Klemmbacken: 0 = zu (Kapsel verriegelt), 1 = offen
	func set_jaws(open: float) -> void:
		var s := 1.0 + JAW_OPEN * clampf(open, 0.0, 1.0)
		jaws.scale = Vector3(s, 1.0, s)

	## Dioden, Leer-Ring und Backen nach dem Zustand: besetzt, LEER (bernstein blinkend, Backen offen) oder zerbrochen.
	func show_state() -> void:
		if broken:
			for i in leds.size():
				leds[i].material_override = alarm if i == 0 else dark
			empty_ring.visible = false
			return
		var empty := capsule == null
		for i in leds.size():
			leds[i].material_override = empty_mat if empty else led_mats[i]
		empty_ring.visible = empty
		if empty:
			set_jaws(1.0)

	## Glas bricht: aufrecht stehen bleiben (vom kippenden Stück lösen), Licht aus, Dioden auf Alarm; mit Kapsel: Lösung weg,
	## Glasrest und Lache an, das Teil fällt auf den Sockel. Stumm (Möbel machen keinen Ton mehr, Nutzer 2026-10-12).
	func shatter() -> void:
		if broken:
			return
		broken = true
		if not is_inside_tree():
			return
		var piece := get_parent() as Node3D
		var floor_node: Node3D = piece.get_parent() as Node3D if piece != null else null
		top_level = true
		if floor_node != null:
			global_transform = floor_node.global_transform * upright
		housing.material_override = dead_housing
		jaws.material_override = dead_housing
		show_state()
		if capsule == null:
			return
		capsule.shatter_here()
		puddle.visible = true
		var tween := create_tween()
		tween.tween_property(puddle, "scale", Vector3.ONE, 1.6).from(Vector3(0.3, 1.0, 0.3)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------------------
#  Die KAPSEL: Glas, Lösung, Teil, Deckel – das, was die Hängebahn trägt
# ------------------------------------------------------------------------------

class Capsule extends Node3D:
	var kind := ""   # Teilsorte (eine der PARTS)
	var skin: MeshInstance3D
	var body: Node3D
	var housing: MeshInstance3D
	var liquid: MeshInstance3D
	var part: MeshInstance3D
	var shards: MeshInstance3D
	var dead_housing: Material
	var dead_part: Material
	var puddle_mat: Material
	var puddle_mesh: Mesh   # innere Klassen sehen die statischen Funktionen des Skripts nicht – darum hier mitgegeben
	var part_rest := Vector3.ZERO
	var part_lie := Vector3.ZERO
	var broken := false

	func _init() -> void:
		name = "Capsule"

	## Deckenebene (Welt-y), über der Gehäuse, Lösung und Teil wegfallen – die Kapsel fährt an der Bahn in den Deckenschlitz
	## (lab_conveyor). Einmal je Griff gesetzt; im Dock kommt keine Kapsel an die Decke, ein Zurücksetzen braucht es nicht.
	func clip_at(world_y: float) -> void:
		for mesh: GeometryInstance3D in [housing, liquid, part]:
			if mesh != null and is_instance_valid(mesh):
				mesh.set_instance_shader_parameter(&"ceiling_y", world_y)

	## Glas bricht im Dock (das Dock wurde zerschossen oder umgestoßen): Lösung weg, Glasrest an, Licht aus, das Teil fällt
	## auf den Sockel, die Kabel reißen ab.
	func shatter_here() -> void:
		if broken:
			return
		broken = true
		_break_glass()
		if not is_inside_tree():
			return
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(part, "position", part_rest, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(part, "rotation", part_lie, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	## Glas bricht UNTERWEGS (an der Hängebahn getroffen, lab_conveyor): wie oben, dazu kippt die ganze Kapsel in Richtung tip
	## (Elternraum, waagerecht) und schlägt auf dem Boden auf (y 0 des Elternraums = Fußboden – die Kapsel hängt auch unterwegs
	## an ihrem Dock), die Lösung läuft dort aus. Bleibt als Trümmer liegen.
	func shatter_falling(tip: Vector3) -> void:
		if broken:
			return
		broken = true
		_break_glass()
		if not is_inside_tree():
			return
		var start := transform
		var flat := Vector3(tip.x, 0.0, tip.z)
		if flat.length_squared() < 0.0001:
			flat = -start.basis.z
			flat.y = 0.0
		flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
		var from_basis := start.basis.orthonormalized()
		# Drehachse UP x flat: Die Kapselachse (lokal +Y) kippt nach flat. Liegend ruht sie auf Deckel und Kragen (~0,48 m Radius).
		var to_basis := Basis(Vector3.UP.cross(flat).normalized(), 1.45) * from_basis
		var to_origin := Vector3(start.origin.x - flat.x * 0.3, 0.46, start.origin.z - flat.z * 0.3)
		var spill := to_origin + flat * 1.0
		var tween := create_tween()
		tween.tween_method(func(k: float) -> void:
			transform = Transform3D(from_basis.slerp(to_basis, k), start.origin.lerp(to_origin, k)), 0.0, 1.0, 0.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_spill.bind(spill))
		var inner := create_tween()
		inner.set_parallel(true)
		inner.tween_property(part, "position", part_rest, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		inner.tween_property(part, "rotation", part_lie, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	func _break_glass() -> void:
		liquid.visible = false
		shards.visible = true
		housing.material_override = dead_housing
		part.material_override = dead_part

	## Lache am Aufschlag (Elternraum, also am Dock, aus dem die Kapsel kam – sie bleibt mit der Etage)
	func _spill(at: Vector3) -> void:
		var parent := get_parent() as Node3D
		if parent == null or puddle_mat == null or puddle_mesh == null:
			return
		var pool := MeshFactory.instance(puddle_mesh, puddle_mat, Vector3(at.x, 0.05, at.z), false)
		pool.name = "Spill"
		pool.layers = housing.layers   # dieselbe Sichtebene wie die Etage (kein Mondlicht)
		parent.add_child(pool)
		pool.create_tween().tween_property(pool, "scale", Vector3.ONE, 1.6).from(Vector3(0.3, 1.0, 0.3)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------------------
#  Materialien (je Tönung einmal)
# ------------------------------------------------------------------------------

static func _liquid_material(tint: Color, key: String) -> ShaderMaterial:
	var cache_key := "liquid|" + key
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var mat := ShaderMaterial.new()
	mat.shader = LIQUID_SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("radius", GLASS_RADIUS)
	mat.set_shader_parameter("height", GLASS_HEIGHT)
	mat.set_shader_parameter("fill", FILL)
	mat.set_shader_parameter("motion", 1.0 if Config.INTERIOR_MOTION else 0.0)
	_mat_cache[cache_key] = mat
	return mat


## Teilmaterial je SORTE und Tönung: Die festen Gelenke der Sorte (Schulter/Ellbogen/Handgelenk, Hüfte/Knie/Knöchel,
## Hals/Kiefer, Verwindung/Atemmitte der Brust) stehen als Uniforms darin – die Fingerketten trägt das Mesh selbst (Build).
static func _part_material(tint: Color, key: String, alive: bool, kind: String) -> ShaderMaterial:
	var cache_key := "part|%s|%s|%d" % [kind, key, int(alive)]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var info := _part(kind)
	var rig: Dictionary = info["rig"]
	var mat := ShaderMaterial.new()
	mat.shader = PART_SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("alive", 1.0 if alive else 0.0)
	mat.set_shader_parameter("motion", 1.0 if Config.INTERIOR_MOTION else 0.0)
	mat.set_shader_parameter("rig_kind", int(RIG_KIND.get(kind, 0)))
	mat.set_shader_parameter("rig_root", rig.get("root", Vector3.ZERO))
	mat.set_shader_parameter("rig_a", rig.get("a", Vector3.ZERO))
	mat.set_shader_parameter("rig_b", rig.get("b", Vector3.ZERO))
	mat.set_shader_parameter("rig_span", info["span"])
	_mat_cache[cache_key] = mat
	return mat


static func _housing_material(tint: Color, key: String, alive: bool) -> ShaderMaterial:
	var cache_key := "housing|%s|%d" % [key, int(alive)]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var mat := ShaderMaterial.new()
	mat.shader = HOUSING_SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("power", 1.0 if alive else 0.08)
	_mat_cache[cache_key] = mat
	return mat


## Glasrest: hell getöntes, durchscheinendes Glas, beidseitig
static func _glass_material(tint: Color, key: String) -> StandardMaterial3D:
	var cache_key := "glass|" + key
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := tint.lerp(Color(0.8, 0.85, 0.85), 0.55)
	mat.albedo_color = Color(c.r * 0.7, c.g * 0.7, c.b * 0.7, 0.6)
	mat.roughness = 0.08
	mat.metallic = 0.3
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.3
	_mat_cache[cache_key] = mat
	return mat


## Lache: ausgelaufene Lösung, nass glänzend, leuchtet schwach nach (Sichtprüfung 2026-10-13: dunkel und dünn war sie kaum zu sehen)
static func _puddle_material(tint: Color, key: String) -> StandardMaterial3D:
	var cache_key := "puddle|" + key
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(tint.r * 0.25, tint.g * 0.25, tint.b * 0.25, 0.72)
	mat.roughness = 0.06
	mat.metallic = 0.25
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.28
	_mat_cache[cache_key] = mat
	return mat


# ------------------------------------------------------------------------------
#  Meshes (einmal je Lauf)
# ------------------------------------------------------------------------------

## Mesh-Sammler: Primitive mit Lage und Vertexfarbe zu EINEM Mesh verschmelzen. Ein Teil wird in den Maßen der Agentenfigur
## gebaut (Ursprung im Gelenk, wo es eingesetzt wird), danach rückt center_y es auf seine Höhenmitte; die Kabel kommen zuletzt.
## KEIN Maßstab mehr (Nutzer 2026-10-13: „Die Verhältnisse stimmen nicht“) – die Teile sind so groß wie am Agenten.
class Build:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var offset := Vector3.ZERO   # Verschiebung durch center_y (für den Kabelansatz)
	var box := AABB()            # Ausdehnung der Teilpunkte nach center_y (ohne Kabel), in Metern
	var half_x := 0.0            # größtes |x| der Teilpunkte – daraus die Liegehöhe nach dem Fall
	var half_y := 0.0            # halbe Höhe der Teilpunkte
	var attach := Vector3.ZERO   # Kabelansatz oben am Teil (Maße der Figur, vor center_y)
	var spread := 0.03           # halber Abstand der zwei Kabel
	## GERIPPE (nur Roboterteile, rigged = true; Bedeutung im Kopf von specimen_tank_part.gdshader): je Punkt das Glied (UV.x),
	## die Unterart (UV.y, 1 = Daumen) und bis zu drei Drehpunkte der Finger-/Zehenkette (CUSTOM0..2, w: Spreizung bzw.
	## Greifverzögerung). limb() setzt das für alle folgenden add(). Die festen Gelenke der Sorte stehen in pivots (Figurmaße,
	## vor center_y), span ist der Höhenbereich der Brust-Verwindung; _part rückt beides mit offset nach.
	var rigged := false
	var uvs := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	var level := 0.0
	var sub := 0.0
	var joint0 := Vector3.ZERO
	var joint1 := Vector3.ZERO
	var joint2 := Vector3.ZERO
	var fan := 0.0
	var delay := 0.0
	var pivots := {}
	var span := Vector2(0.0, 1.0)

	## Glied für alle folgenden Primitive: lv 0 Wurzel, 1 hinter Gelenk a, 2 hinter Gelenk b, 3..5 Finger-/Zehenglieder
	func limb(lv: int, kind := 0, j0 := Vector3.ZERO, j1 := Vector3.ZERO, j2 := Vector3.ZERO, spread_angle := 0.0,
			grasp_delay := 0.0) -> void:
		level = float(lv)
		sub = float(kind)
		joint0 = j0
		joint1 = j1
		joint2 = j2
		fan = spread_angle
		delay = grasp_delay

	## cable = Vector2(Unterkante, Oberkante): Punkt eines herabhängenden Kabels, a = 1 unten (Teil) bis 0 oben (Deckel)
	func add(mesh: PrimitiveMesh, xf: Transform3D, col: Color, cable := Vector2.ZERO) -> void:
		var arr := mesh.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var raw_ix: Variant = arr[Mesh.ARRAY_INDEX]
		var is_cable := cable != Vector2.ZERO
		var nb := xf.basis.inverse().transposed()
		var base := verts.size()
		for i in v.size():
			var p: Vector3 = xf * v[i]
			verts.append(p)
			norms.append((nb * n[i]).normalized())
			var c := col
			if is_cable:
				c.a = 1.0 - clampf((p.y - cable.x) / maxf(cable.y - cable.x, 0.001), 0.0, 1.0)
			cols.append(c)
			if rigged:
				uvs.append(Vector2(level, sub))
				c0.append(joint0.x)
				c0.append(joint0.y)
				c0.append(joint0.z)
				c0.append(fan)
				c1.append(joint1.x)
				c1.append(joint1.y)
				c1.append(joint1.z)
				c1.append(delay)
				c2.append(joint2.x)
				c2.append(joint2.y)
				c2.append(joint2.z)
				c2.append(0.0)
		if raw_ix is PackedInt32Array and not (raw_ix as PackedInt32Array).is_empty():
			for i: int in raw_ix:
				idx.append(base + i)
		else:
			for i in v.size():
				idx.append(base + i)

	## Alle bisherigen Punkte (das Teil, noch ohne Kabel) senkrecht auf ihre Mitte rücken – so schwebt jedes Teil mit seiner
	## Höhenmitte auf FLOAT_Y –, dabei Ausdehnung messen. Waagerecht bleibt die Gelenkachse auf der Tankachse (dort hängen
	## die Kabel, um sie dreht der Shader).
	func center_y() -> void:
		if verts.is_empty():
			return
		var lo := verts[0]
		var hi := verts[0]
		for p in verts:
			lo = lo.min(p)
			hi = hi.max(p)
		var mid := (lo.y + hi.y) * 0.5
		for i in verts.size():
			var p := verts[i]
			p.y -= mid
			verts[i] = p
		# Drehpunkte der Fingerketten rücken mit (y je vierter Wert ab Index 1)
		for i in range(1, c0.size(), 4):
			c0[i] -= mid
			c1[i] -= mid
			c2[i] -= mid
		offset = Vector3(0.0, -mid, 0.0)
		box = AABB(Vector3(lo.x, lo.y - mid, lo.z), hi - lo)
		half_x = maxf(absf(lo.x), absf(hi.x))
		half_y = (hi.y - lo.y) * 0.5

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		var flags := 0
		if rigged:
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_CUSTOM0] = c0
			arrays[Mesh.ARRAY_CUSTOM1] = c1
			arrays[Mesh.ARRAY_CUSTOM2] = c2
			flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		return out


static func _cyl(r_bottom: float, r_top: float, h: float, segments := 12) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r_bottom
	m.top_radius = r_top
	m.height = h
	m.radial_segments = segments
	m.rings = 0
	return m


static func _sph(r: float, segments := 12) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	m.radial_segments = segments
	m.rings = maxi(segments >> 1, 4)
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


## Ring in der XZ-Ebene: Innen- und Außenradius
static func _tor(inner: float, outer: float, rings := 24, segments := 6) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = rings
	m.ring_segments = segments
	return m


static func _at(p: Vector3, basis := Basis.IDENTITY) -> Transform3D:
	return Transform3D(basis, p)


## Lage mit der Y-Achse eines Primitivs entlang X (Ringe um eine waagerechte Achse, Scharnierkappen, Stecker)
static func _along_x(p: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI / 2.0), p)


## Lage eines Zylinders (Achse Y) von a nach b
static func _seg(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD) if absf(y.z) < 0.9 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), (a + b) / 2.0)


## Stab von a nach b, Radius r_a an a und r_b an b (r_b < 0: gleich dick)
static func _rod(b: Build, from: Vector3, to: Vector3, r_a: float, col: Color, r_b := -1.0, segments := 10) -> void:
	var length := from.distance_to(to)
	if length < 0.001:
		return
	b.add(_cyl(r_a, r_b if r_b > 0.0 else r_a, length, segments), _seg(from, to), col)


## Muskelstrang/Panzerwulst: Ellipsoid mit den Halbachsen half (Original: gewölbte, dunkle Stränge mit blauem Glanz)
static func _pod(b: Build, center: Vector3, half: Vector3, col: Color, segments := 12) -> void:
	b.add(_sph(1.0, segments), Transform3D(Basis.from_scale(half), center), col)


## Leuchtende Scharnierkappen links und rechts eines Gelenks (Ellbogen, Knie): Scheiben mit der Achse X
static func _hinge(b: Build, center: Vector3, half_gap: float, r: float) -> void:
	for side: float in [-1.0, 1.0]:
		b.add(_cyl(r, r, 0.01, 12), _along_x(center + Vector3(side * half_gap, 0.0, 0.0)), C_JOINT)


## Herabhängendes Kabel vom Deckel (top) zum Ansatzpunkt am Teil (bottom), leicht durchhängend
static func _cable(b: Build, top: Vector3, bottom: Vector3, r: float, sag: Vector3) -> void:
	var span := Vector2(bottom.y, top.y)
	var steps := 5
	var last := top
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := top.lerp(bottom, t) + sag * sin(t * PI)
		var length := last.distance_to(p)
		if length > 0.001:
			b.add(_cyl(r, r, length + 0.01, 6), _seg(last, p), C_RUBBER, span)
		last = p


## Zwei Kabel vom Deckel an den Ansatz (Lage im Tank, also nach center_y). Dünn (1,2 cm): an Teilen in echter Größe sahen
## die alten 3,2-cm-Schläuche wie Rohre aus.
## DREHTELLER (Nutzer 2026-10-13: „Die Teile sollen sich in der Röhre langsam drehen“): Seit das Teil ganz herumdreht, hängen
## beide Kabel an zwei Ösen eines Tellers unter dem Deckel, der sich MIT dem Teil dreht (der Shader dreht Teller, Kabel und Teil
## starr um die Tankachse) – fest am Deckel wickelten sich die Kabel nach einer Umdrehung um die Achse. Teller und Ösen tragen
## a = 0: kein Schweben, keine Gelenke, und nach dem Treffer verschwinden sie mit den Kabeln; das feste Lager (Gehäuse) bleibt.
static func _hang(b: Build, attach: Vector3, spread: float) -> void:
	b.limb(0)
	var top := CABLE_TOP - FLOAT_Y
	b.add(_cyl(SWIVEL_R, SWIVEL_R * 0.9, 0.016, 16), _at(Vector3(0.0, top - 0.008, 0.0)), Color(0.0, 0.0, 0.0, 0.0))
	b.add(_tor(SWIVEL_R * 0.55, SWIVEL_R * 0.7, 16, 4), _at(Vector3(0.0, top - 0.017, 0.0)), Color(1.0, 0.0, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		var lug := Vector3(side * SWIVEL_LUG, top - 0.022, 0.0)
		b.add(_box(Vector3(0.016, 0.02, 0.022)), _at(lug), Color(1.0, 0.0, 0.0, 0.0))
		var at := attach + Vector3(side * spread, 0.0, 0.0)
		_cable(b, lug + Vector3(0.0, -0.006, 0.0), at, 0.012, Vector3(side * 0.025, 0.0, -0.02))


static func _part(kind: String) -> Dictionary:
	if _part_cache.has(kind):
		return _part_cache[kind]
	var b := Build.new()
	b.rigged = true
	match kind:
		"legs":
			_legs(b)
		"head":
			_head(b)
		"chest":
			_chest(b)
		_:
			_arms(b)
	b.center_y()
	_hang(b, b.attach + b.offset, b.spread)
	# feste Gelenke in den Teilraum (nach center_y) – Uniforms des Materials
	var rig := {}
	for k: String in b.pivots:
		rig[k] = (b.pivots[k] as Vector3) + b.offset
	var info := {"mesh": b.mesh(), "half_x": b.half_x, "half_y": b.half_y, "size": b.box.size, "rig": rig,
		"span": b.span + Vector2(b.offset.y, b.offset.y)}
	_part_cache[kind] = info
	return info


## (a) ARM – der ganze rechte Arm, wie er eingesetzt wird (Ursprung = Schultergelenk, +X außen, -Z vorn): Schulterkugel mit
## Stecker zur Brustpfanne (innen) und leuchtendem Kragen, Deltawulst, Oberarm (Figure.UPPER_ARM) aus Bizeps- und
## Trizepsstrang um eine Hülse mit Chromreifen und Kolben, Ellbogen mit leuchtenden Scharnierkappen, Unterarm
## (Figure.FOREARM): Muskelstrang oben, unten liegen die zwei Chromknochen frei wie im Original, Handgelenk, Hand (HAND)
## mit der Handfläche nach vorn, vier Fingern zu drei Gliedern, leicht gekrümmt, Daumen außen. Kugel bis Fingerspitze 0,77 m.
## GERIPPE: Glied 0 Schulter und Oberarm (dreht um die Kugelmitte), 1 Unterarm ab Ellbogen (der Ellbogenhöcker hinten gehört
## dazu), 2 Hand ab Handgelenk, 3..5 Fingerglieder um Knöchel, Mittel- und Endgelenk, Daumen (Unterart 1) mit Wurzel und
## Endgelenk. Gelenkkugeln zählen zum Glied, dessen Drehpunkt sie umschließen – sie drehen dann auf der Stelle.
static func _arms(b: Build) -> void:
	var elbow := -Figure.UPPER_ARM
	var wrist := elbow - Figure.FOREARM
	b.pivots = {"root": Vector3(0.0, -0.01, 0.0), "a": Vector3(0.0, elbow, 0.0), "b": Vector3(0.0, wrist, 0.0)}
	var ball := UPPER_ARM_R.x * 0.975   # Schulterkugel der Figur: Durchmesser 1,95 r, 1 cm unter dem Drehpunkt
	b.add(_sph(ball, 14), _at(Vector3(0.0, -0.01, 0.0)), C_CHROME)
	_rod(b, Vector3(-0.034, -0.01, 0.0), Vector3(-0.068, -0.01, 0.0), 0.024, C_GUN)
	b.add(_tor(0.022, 0.036, 16, 5), _along_x(Vector3(-0.04, -0.01, 0.0)), C_JOINT)
	_pod(b, Vector3(0.02, -0.05, 0.0), Vector3(0.044, 0.062, 0.054), C_GUN)
	# Oberarm: Hülse (etwas dünner als der Figurarm), darüber die Stränge, Chromreifen als Segmentfugen
	_rod(b, Vector3(0.0, -0.04, 0.0), Vector3(0.0, elbow + 0.035, 0.0), UPPER_ARM_R.x * 0.72, C_GUN, UPPER_ARM_R.y * 0.75)
	_pod(b, Vector3(0.0, -0.15, -0.014), Vector3(0.04, 0.085, 0.034), C_GUN)
	_pod(b, Vector3(0.0, -0.13, 0.016), Vector3(0.042, 0.095, 0.034), C_GUN)
	b.add(_tor(0.031, 0.04, 16, 4), _at(Vector3(0.0, -0.075, 0.0)), C_CHROME)
	b.add(_tor(0.026, 0.035, 16, 4), _at(Vector3(0.0, elbow + 0.045, 0.0)), C_CHROME)
	_rod(b, Vector3(0.047, -0.06, 0.0), Vector3(0.045, -0.15, 0.0), 0.012, C_GUN)
	_rod(b, Vector3(0.045, -0.15, 0.0), Vector3(0.04, elbow + 0.04, 0.0), 0.0065, C_CHROME, -1.0, 6)
	# Ellbogen
	b.add(_sph(UPPER_ARM_R.y, 12), _at(Vector3(0.0, elbow, 0.0)), C_CHROME)
	_hinge(b, Vector3(0.0, elbow, 0.0), 0.04, 0.022)
	b.limb(1)
	_pod(b, Vector3(0.0, elbow - 0.005, 0.032), Vector3(0.024, 0.03, 0.016), C_CHROME)
	# Unterarm: zwei Knochen bis zum Handgelenk, Strang oben (Radius der Figur), schmaler darunter, Manschette am Gelenk
	_rod(b, Vector3(0.017, elbow - 0.03, 0.0), Vector3(0.016, wrist + 0.018, -0.004), 0.0105, C_CHROME, -1.0, 8)
	_rod(b, Vector3(-0.017, elbow - 0.03, 0.0), Vector3(-0.014, wrist + 0.018, 0.004), 0.0095, C_CHROME, -1.0, 8)
	_pod(b, Vector3(0.0, elbow - 0.085, 0.002), Vector3(FOREARM_R.x, 0.08, FOREARM_R.x * 0.92), C_GUN)
	_pod(b, Vector3(0.0, elbow - 0.175, 0.002), Vector3(FOREARM_R.y, 0.06, FOREARM_R.y * 0.9), C_GUN)
	b.add(_tor(0.022, 0.031, 16, 4), _at(Vector3(0.0, wrist + 0.03, 0.0)), C_CHROME)
	b.add(_sph(0.02, 10), _at(Vector3(0.0, wrist, 0.0)), C_JOINT)
	# Hand: Handfläche (Mittelhand) mit Chromplatte auf dem Rücken, Knöchelreihe, Finger (Zeigefinger außen neben dem Daumen)
	b.limb(2)
	var palm_top := wrist - 0.014
	var palm_h := HAND * 0.49
	b.add(_box(Vector3(0.082, palm_h, 0.024)), _at(Vector3(0.0, palm_top - palm_h * 0.5, 0.0)), C_GUN)
	b.add(_box(Vector3(0.07, palm_h * 0.8, 0.008)), _at(Vector3(0.0, palm_top - palm_h * 0.48, 0.015)), C_CHROME)
	var knuckle_y := palm_top - palm_h - 0.004
	var fingers: Array[Vector3] = [Vector3(0.03, 0.074, 0.07), Vector3(0.01, 0.081, 0.02), Vector3(-0.01, 0.077, -0.03),
		Vector3(-0.03, 0.061, -0.09)]   # x am Knöchel, Länge, Spreizung
	var share: Array[float] = [0.45, 0.3, 0.25]
	var radii: Array[float] = [0.0085, 0.0075, 0.0065]
	var curl: Array[float] = [0.15, 0.4, 0.65]   # entspannt: jedes Glied etwas mehr zur Handfläche (-Z)
	for fi in fingers.size():
		var f := fingers[fi]
		# Kette: Knöchel, Mittel-, Endgelenk, Spitze – erst die Punkte, dann die Glieder mit ihren Drehpunkten
		var chain: Array[Vector3] = [Vector3(f.x, knuckle_y, -0.002)]
		for k in 3:
			var d := Vector3(sin(f.z), -cos(f.z) * cos(curl[k]), -cos(f.z) * sin(curl[k])).normalized()
			chain.append(chain[k] + d * f.y * share[k])
		var lag := 0.025 * float(fi)   # Zeigefinger zuerst, kleiner Finger zuletzt: die Faust rollt
		b.limb(2)
		b.add(_sph(0.0095, 8), _at(chain[0]), C_CHROME)
		for k in 3:
			b.limb(3 + k, 0, chain[0], chain[1], chain[2], f.z, lag)
			_rod(b, chain[k], chain[k + 1], radii[k], C_CHROME, radii[k] * 0.9, 6)
			if k < 2:
				b.limb(4 + k, 0, chain[0], chain[1], chain[2], f.z, lag)
				b.add(_sph(radii[k] * 0.95, 6), _at(chain[k + 1]), C_GUN)
	var thumb := Vector3(0.04, palm_top - 0.03, -0.006)
	var mid := thumb + Vector3(0.4, -0.7, -0.6).normalized() * 0.042
	b.limb(2)
	b.add(_sph(0.011, 8), _at(thumb), C_CHROME)
	b.limb(3, 1, thumb, mid)
	_rod(b, thumb, mid, 0.0095, C_CHROME, 0.0088, 6)
	b.limb(4, 1, thumb, mid)
	b.add(_sph(0.0088, 6), _at(mid), C_GUN)
	_rod(b, mid, mid + Vector3(0.15, -0.8, -0.6).normalized() * 0.032, 0.0082, C_CHROME, 0.0072, 6)
	b.limb(0)
	b.attach = Vector3(0.0, 0.03, 0.0)
	b.spread = 0.022


## (b) BEIN – das ganze rechte Bein (Ursprung = Hüftgelenk, +X außen, -Z vorn): Hüftkugel mit Stecker ins Becken (innen) und
## leuchtendem Kragen, Gesäßwulst, Oberschenkel (Figure.THIGH) aus Quadrizeps- und Beugerstrang um eine Hülse, Chrom-
## Schienbeinplatte vorn auf dem Strang, Kolben außen, Knie mit Chromkappe und leuchtenden Scharnieren, Unterschenkel
## (Figure.SHIN) mit Wade, Chrom-Schienbein und Wadenbein, Knöchel, Fuß wie der Schuh der Figur (Ferse 8 cm hinter, Zehen
## 17 cm vor dem Knöchel): Fersenblock, Fußwurzel, Mittelfußplatte mit Chrom-Panzer, Zehenkappen in Chrom (geschlossen, siehe
## unten). Kugel bis Sohle 0,98 m.
## GERIPPE: Glied 0 Hüfte und Oberschenkel samt Kniescheibe, 1 Unterschenkel ab Knie, 2 Fuß ab Knöchel, 3 Zehenkappen um die
## Zehengelenk-Achse.
static func _legs(b: Build) -> void:
	var knee := -Figure.THIGH
	var ankle := knee - Figure.SHIN
	var sole := ankle - 0.06   # Figur: Sohle 6 cm unter dem Knöchel (Hüfte 0,92 über dem Boden)
	b.pivots = {"root": Vector3.ZERO, "a": Vector3(0.0, knee, 0.0), "b": Vector3(0.0, ankle, 0.0)}
	b.add(_sph(0.058, 14), _at(Vector3.ZERO), C_CHROME)
	_rod(b, Vector3(-0.045, 0.0, 0.0), Vector3(-0.085, 0.0, 0.0), 0.028, C_GUN)
	b.add(_tor(0.026, 0.042, 16, 5), _along_x(Vector3(-0.05, 0.0, 0.0)), C_JOINT)
	_pod(b, Vector3(0.012, -0.075, 0.022), Vector3(0.07, 0.075, 0.07), C_GUN)
	# Oberschenkel (Figur: Radius 0,09 oben, 0,062 am Knie)
	_rod(b, Vector3(0.0, -0.06, 0.0), Vector3(0.0, knee + 0.04, 0.0), THIGH_R.x * 0.78, C_GUN, THIGH_R.y * 0.8)
	_pod(b, Vector3(0.0, -0.19, -0.02), Vector3(0.078, 0.14, 0.064), C_GUN)
	_pod(b, Vector3(0.0, -0.21, 0.022), Vector3(0.072, 0.15, 0.06), C_GUN)
	b.add(_box(Vector3(0.056, 0.17, 0.012)), _at(Vector3(0.0, -0.2, -0.086)), C_CHROME)
	b.add(_tor(0.058, 0.072, 20, 4), _at(Vector3(0.0, -0.065, 0.0)), C_CHROME)
	b.add(_tor(0.044, 0.056, 20, 4), _at(Vector3(0.0, knee + 0.055, 0.0)), C_CHROME)
	_rod(b, Vector3(0.082, -0.07, 0.012), Vector3(0.079, -0.2, 0.012), 0.013, C_GUN)
	_rod(b, Vector3(0.079, -0.2, 0.012), Vector3(0.062, knee + 0.035, 0.012), 0.007, C_CHROME, -1.0, 6)
	# Knie
	b.add(_sph(THIGH_R.y * 0.9, 12), _at(Vector3(0.0, knee, 0.0)), C_CHROME)
	_hinge(b, Vector3(0.0, knee, 0.0), 0.056, 0.026)
	_pod(b, Vector3(0.0, knee + 0.005, -0.05), Vector3(0.04, 0.045, 0.022), C_CHROME)
	# Unterschenkel (Figur: Radius 0,062 am Knie, 0,042 am Knöchel)
	b.limb(1)
	_rod(b, Vector3(0.0, knee - 0.04, 0.005), Vector3(0.0, ankle + 0.03, 0.0), SHIN_R.x * 0.74, C_GUN, SHIN_R.y * 0.72)
	_pod(b, Vector3(0.0, knee - 0.15, 0.022), Vector3(SHIN_R.x * 0.87, 0.12, 0.048), C_GUN)
	_rod(b, Vector3(0.0, knee - 0.04, -0.04), Vector3(0.0, ankle + 0.035, -0.026), 0.013, C_CHROME)
	_rod(b, Vector3(0.034, knee - 0.05, 0.004), Vector3(0.026, ankle + 0.04, 0.0), 0.007, C_CHROME, -1.0, 6)
	b.add(_tor(0.029, 0.039, 16, 4), _at(Vector3(0.0, ankle + 0.09, 0.0)), C_CHROME)
	b.add(_sph(0.03, 10), _at(Vector3(0.0, ankle, 0.0)), C_JOINT)
	# Fuß: GESCHLOSSEN (Sichtprüfung 2026-10-13, Zoom 12: fünf freie Chromstäbe als Zehen sahen von oben wie ein Rechen bzw.
	# eine gespreizte HAND am Bein aus – gerade nach „wie kann eine Hand so groß sein“ das falsche Bild). Jetzt Mittelfußplatte
	# mit Chrom-Panzer, Zehengelenk-Achse und zwei Zehenkappen (großer Zeh innen = -X, vier Zehen als ein Block).
	b.limb(2)
	_rod(b, Vector3(0.0, ankle, 0.0), Vector3(0.0, sole + 0.05, -0.01), 0.02, C_GUN)
	b.add(_box(Vector3(0.062, 0.05, 0.07)), _at(Vector3(0.0, sole + 0.025, 0.04)), C_GUN)
	b.add(_box(Vector3(0.072, 0.042, 0.075)), _at(Vector3(0.0, sole + 0.029, -0.025)), C_GUN)
	var forefoot := Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0.0, sole + 0.024, -0.095))   # vorn tiefer
	b.add(_box(Vector3(0.074, 0.03, 0.075)), forefoot, C_GUN)
	b.add(_box(Vector3(0.064, 0.008, 0.07)), forefoot * _at(Vector3(0.0, 0.018, 0.002)), C_CHROME)
	var toe := Vector3(0.0, sole + 0.013, -0.133)
	b.add(_cyl(0.009, 0.009, 0.068, 8), _along_x(toe), C_GUN)
	b.limb(3, 0, toe)
	b.add(_box(Vector3(0.022, 0.018, 0.042)), _at(Vector3(-0.024, sole + 0.01, -0.153)), C_CHROME)
	b.add(_box(Vector3(0.046, 0.015, 0.034)), _at(Vector3(0.012, sole + 0.0085, -0.149)), C_CHROME)
	b.limb(0)
	b.attach = Vector3(0.0, 0.05, 0.0)
	b.spread = 0.03


## (c) KOPF – Roboterschädel in der Kopfform der Figur (Ursprung = Kopfmitte, Figure.HEAD_Y; Kinn bis Scheitel 0,256 m,
## 0,194 breit, 0,216 tief): Chrom-Hirnschale mit Nahtreif, Hinterkopfplatte, Brauenwulst, dunkle Augenhöhlen mit glühenden
## Augen (die Augen leuchten, sobald der Kopf eingebaut ist – cryo_parts.EYES_PART), Nasenloch, Wangenknochen, Oberkiefer mit
## Zahnreihe, Unterkiefer mit Zähnen und Kieferästen, glühende Kiefergelenke, Schläfenplatten mit Leuchtschlitz (wo die
## Figur Ohren hat), hinten unten der Halsstecker mit Leuchtring.
## GERIPPE: Glied 0 Schädel samt Oberkiefer (nickt und neigt sich am Halsstecker), 1 Unterkiefer mit Zahnreihe und Kieferästen
## um die Kiefergelenke, 2 Augäpfel (Mitte in CUSTOM0: der Shader lässt den Glanz darauf wandern und blinzeln).
static func _head(b: Build) -> void:
	b.pivots = {"root": Vector3(0.0, -0.12, 0.03), "a": Vector3(0.0, -0.04, -0.008)}
	b.add(_sph(0.1, 16), _at(Vector3(0.0, 0.033, 0.008), Basis.from_scale(Vector3(0.97, 0.95, 1.08))), C_CHROME)
	b.add(_tor(0.081, 0.095, 28, 5), _at(Vector3(0.0, 0.075, 0.008), Basis.from_scale(Vector3(1.0, 1.0, 1.115))), C_GUN)
	_pod(b, Vector3(0.0, -0.025, 0.048), Vector3(0.074, 0.068, 0.06), C_GUN)
	_pod(b, Vector3(0.0, 0.048, -0.082), Vector3(0.075, 0.016, 0.026), C_GUN)
	for x: float in [-0.033, 0.033]:
		b.add(_box(Vector3(0.04, 0.03, 0.02)), _at(Vector3(x, 0.018, -0.094)), C_RUBBER)
		var eye := Vector3(x, 0.018, -0.103)
		b.limb(2, 0, eye)
		b.add(_sph(0.012, 8), _at(eye), C_EYE)
		b.limb(0)
		_pod(b, Vector3(x * 1.7, -0.012, -0.066), Vector3(0.03, 0.022, 0.036), C_CHROME, 8)
	b.add(_box(Vector3(0.016, 0.022, 0.01)), _at(Vector3(0.0, -0.015, -0.097)), C_RUBBER)
	_pod(b, Vector3(0.0, -0.048, -0.062), Vector3(0.056, 0.03, 0.045), C_GUN)
	for i in 6:
		var x := -0.0275 + 0.011 * i
		b.add(_box(Vector3(0.0095, 0.014, 0.008)), _at(Vector3(x, -0.07, -0.101)), C_CHROME)
		b.limb(1)
		b.add(_box(Vector3(0.0095, 0.012, 0.008)), _at(Vector3(x, -0.093, -0.094)), C_CHROME)
		b.limb(0)
	b.limb(1)
	b.add(_box(Vector3(0.1, 0.022, 0.07)), _at(Vector3(0.0, -0.112, -0.058)), C_CHROME)
	b.limb(0)
	for side: float in [-1.0, 1.0]:
		b.limb(1)
		b.add(_box(Vector3(0.012, 0.075, 0.032)), _at(Vector3(side * 0.054, -0.075, -0.018)), C_CHROME)
		b.limb(0)
		b.add(_sph(0.012, 8), _at(Vector3(side * 0.062, -0.04, -0.008)), C_JOINT)
		b.add(_box(Vector3(0.014, 0.05, 0.05)), _at(Vector3(side * 0.098, 0.0, 0.012)), C_CHROME)
		b.add(_box(Vector3(0.004, 0.026, 0.008)), _at(Vector3(side * 0.106, 0.0, 0.012)), C_JOINT)
	_rod(b, Vector3(0.0, -0.058, 0.028), Vector3(0.0, -0.12, 0.03), 0.032, C_GUN)
	b.add(_cyl(0.035, 0.035, 0.008, 12), _at(Vector3(0.0, -0.1, 0.029)), C_JOINT)
	b.attach = Vector3(0.0, 0.12, 0.01)
	b.spread = 0.03


## (d) BRUST – Rumpfgerüst vom Becken bis zum Hals in der Rumpfform der Figur (Maße in Figurhöhe y, -Z vorn): Wirbelsäule
## hinten mit Dornfortsätzen und leuchtenden Bandscheiben, Halsstecker mit Leuchtring, Schulterjoch mit Schlüsselbeinen und
## den zwei Armpfannen (leuchtende Ringe bei ±SHOULDER_X – dort sitzt die Armkugel), Schulterblätter, sechs Rippenreifen
## (Breite wie der Figurrumpf, etwas darin), Brustbein, glühender KERN links vorn in einer Chromfassung (das Herz,
## cryo_parts.HEART_PART), Zwerchfellplatte, Bauchriemen über Kreuz und das Becken-Y mit den zwei Hüftsteckern wie im
## Original. 0,55 m hoch, 0,38 m breit.
## GERIPPE: Glied 0 Gerüst (Wirbelsäule, Joch, Pfannen, Zwerchfell, Becken – verwindet sich nur), 1 Rippenkorb mit Brustbein,
## Kernfassung, Kernkabeln und Bauchriemen (atmet: weitet sich um die Wirbelsäule nach vorn), 2 der Kern selbst (schlägt um
## seine Mitte, CUSTOM0). Die Verwindung wächst vom Zwerchfell (1,06) bis zu den Schultern.
static func _chest(b: Build) -> void:
	var sy := Figure.SHOULDER_Y
	b.pivots = {"root": Vector3(0.0, 0.0, 0.03), "a": Vector3(0.0, 0.0, 0.082)}
	b.span = Vector2(1.06, sy)
	for i in 11:
		var y := 1.01 + 0.048 * i
		b.add(_cyl(0.024, 0.024, 0.03, 10), _at(Vector3(0.0, y, 0.082)), C_GUN)
		b.add(_box(Vector3(0.016, 0.022, 0.034)), _at(Vector3(0.0, y - 0.004, 0.11), Basis(Vector3.RIGHT, -0.35)), C_CHROME)
		if i % 3 == 1:
			b.add(_cyl(0.019, 0.019, 0.008, 10), _at(Vector3(0.0, y + 0.024, 0.082)), C_JOINT)
	_rod(b, Vector3(0.0, 1.49, 0.045), Vector3(0.0, Figure.NECK_Y, 0.045), 0.03, C_GUN)
	b.add(_tor(0.026, 0.04, 16, 5), _at(Vector3(0.0, 1.505, 0.045)), C_JOINT)
	b.add(_box(Vector3(0.29, 0.032, 0.06)), _at(Vector3(0.0, sy, 0.02)), C_GUN)
	for side: float in [-1.0, 1.0]:
		_rod(b, Vector3(side * 0.02, sy + 0.022, -0.06), Vector3(side * 0.15, sy + 0.012, -0.02), 0.011, C_CHROME)
		_rod(b, Vector3(side * 0.14, sy, 0.0), Vector3(side * (SHOULDER_X - 0.004), sy, 0.0), 0.046, C_GUN)
		b.add(_tor(0.03, 0.044, 20, 5), _along_x(Vector3(side * (SHOULDER_X - 0.001), sy, 0.0)), C_JOINT)
		b.add(_box(Vector3(0.085, 0.11, 0.012)), _at(Vector3(side * 0.085, 1.37, 0.115), Basis(Vector3.UP, side * 0.3)), C_CHROME)
	# Rippen: Reifen, im Querschnitt so tief wie der Figurrumpf (Tiefe/Breite 0,64), als Bänder höher als dick
	var rib_y: Array[float] = [1.405, 1.345, 1.285, 1.225, 1.165, 1.105]
	var rib_r: Array[float] = [0.158, 0.168, 0.171, 0.166, 0.157, 0.146]
	b.limb(1)
	for i in rib_y.size():
		b.add(_tor(rib_r[i] - 0.01, rib_r[i] + 0.01, 28, 5), _at(Vector3(0.0, rib_y[i], 0.0), Basis.from_scale(Vector3(1.0, 1.5, 0.64))),
			C_CHROME if i % 2 == 0 else C_GUN)
	b.add(_box(Vector3(0.036, 0.27, 0.02)), _at(Vector3(0.0, 1.27, -0.112)), C_CHROME)
	# Kern vorn links auf den Rippen (in der Brust des Agenten links = -X): hinter den Rippen sähe man ihn nur durch die Fugen
	var core := Vector3(-0.058, 1.3, -0.1)
	b.limb(2, 0, core)
	b.add(_sph(0.032, 12), _at(core), C_JOINT)
	b.limb(1)
	b.add(_tor(0.032, 0.046, 20, 6), _at(core + Vector3(0.0, 0.0, -0.012), Basis(Vector3.RIGHT, PI / 2.0)), C_CHROME)
	for k in 3:
		_rod(b, core + Vector3(0.02 * float(k - 1), 0.02, 0.03), Vector3(0.0, 1.33 + 0.04 * k, 0.07), 0.007, C_RUBBER, -1.0, 6)
	b.limb(0)
	b.add(_cyl(0.14, 0.14, 0.016, 20), _at(Vector3(0.0, 1.06, 0.0), Basis.from_scale(Vector3(1.0, 1.0, 0.64))), C_GUN)
	for side: float in [-1.0, 1.0]:
		b.limb(1)
		_rod(b, Vector3(side * 0.1, 1.19, -0.085), Vector3(-side * 0.08, 1.09, -0.09), 0.008, C_RUBBER, -1.0, 6)
		b.limb(0)
		_rod(b, Vector3(0.0, 1.055, 0.07), Vector3(side * 0.085, 1.01, 0.02), 0.012, C_CHROME, -1.0, 8)
		b.add(_sph(0.015, 8), _at(Vector3(side * 0.085, 1.01, 0.02)), C_JOINT)
	b.attach = Vector3(0.0, sy + 0.02, 0.02)
	b.spread = 0.1


## DOCK (Sockel, fest – siehe Kopf): Sockel mit Leuchtband und Lichtscheibe, Boden im Glas, zwei Versorgungsrohre unten in die
## Wand (+Z) mit Flanschen, Schild vorn. Die Rohre kamen früher aus dem Deckel; seit die Kapsel an der Hängebahn fährt, bleibt der
## Anschluss am Dock.
static func _dock_mesh() -> Mesh:
	if _misc_cache.has("dock"):
		return _misc_cache["dock"]
	var b := Build.new()
	b.add(_cyl(0.5, 0.5, 0.27, 28), _at(Vector3(0.0, 0.135, 0.0)), H_DARK)
	# Boden im Glas dunkel: Hell (H_MID) stand er unter dem Deckenspot als hellste Fläche im Tank (Sichtprüfung 2026-10-13)
	b.add(_cyl(0.5, 0.46, 0.04, 28), _at(Vector3(0.0, 0.29, 0.0)), H_DARK)
	b.add(_tor(0.495, 0.515, 32, 4), _at(Vector3(0.0, 0.19, 0.0)), H_GLOW)
	b.add(_cyl(0.3, 0.3, 0.012, 24), _at(Vector3(0.0, 0.312, 0.0)), H_LAMP)
	for x: float in [-0.15, 0.15]:
		_rod(b, Vector3(x, 0.16, 0.4), Vector3(x, 0.16, 0.6), 0.035, H_PIPE, -1.0, 10)
		b.add(_cyl(0.05, 0.05, 0.03, 12), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, 0.16, 0.5)), H_MID)
	b.add(_box(Vector3(0.26, 0.075, 0.02)), _at(Vector3(0.0, 0.13, -0.505)), H_LABEL)
	b.add(_box(Vector3(0.2, 0.014, 0.022)), _at(Vector3(0.0, 0.122, -0.506)), H_DARK)
	var mesh := b.mesh()
	_misc_cache["dock"] = mesh
	return mesh


## KLEMMBACKEN des Docks: drei Backen auf dem Sockel rund um den unteren Kragen, je mit einer Lippe, die über den Kragen greift
## (Innenseite gelb). Zu (Maßstab 1) liegt die Lippe über dem Kragen; offen (Tank.set_jaws, Maßstab 1 + JAW_OPEN) ist sie frei.
static func _jaws_mesh() -> Mesh:
	if _misc_cache.has("jaws"):
		return _misc_cache["jaws"]
	var b := Build.new()
	for k in 3:
		var a := PI / 2.0 + TAU * float(k) / 3.0 + PI / 3.0   # zwei vorn seitlich, eine hinten
		var out := Vector3(cos(a), 0.0, sin(a))
		var turn := Basis(Vector3.UP, PI / 2.0 - a)   # lokal +Z zeigt nach außen
		b.add(_box(Vector3(0.09, 0.11, 0.06)), _at(out * JAW_R + Vector3(0.0, BASE_HEIGHT + 0.065, 0.0), turn), H_MID)
		b.add(_box(Vector3(0.09, 0.025, 0.05)), _at(out * (JAW_R - 0.035) + Vector3(0.0, BASE_HEIGHT + 0.105, 0.0), turn), H_HAZARD)
	var mesh := b.mesh()
	_misc_cache["jaws"] = mesh
	return mesh


## LEER-RING auf dem Sockel (blinkt bernstein, nur am leeren Dock): innerhalb der Backen, über der Lichtscheibe
static func _ring_mesh() -> Mesh:
	if _misc_cache.has("ring"):
		return _misc_cache["ring"]
	var mesh := _tor(0.33, 0.37, 32, 4)
	_misc_cache["ring"] = mesh
	return mesh


## KAPSEL-Gehäuse (fährt an der Hängebahn): Glaskragen unten und oben, Deckel mit Leuchtring, Nabe mit gelbem Greifband (dort
## setzt die Klaue der Laufkatze auf, GRIP_Y), Lager des Drehtellers, zwei kurze Kupplungsstutzen auf dem Deckel, zwei Streben
## hinten (sie tragen den Deckel, wenn das Glas weg ist) mit Laschen an den Kragen.
static func _capsule_mesh() -> Mesh:
	if _misc_cache.has("capsule"):
		return _misc_cache["capsule"]
	var b := Build.new()
	b.add(_tor(0.405, 0.475, 32, 6), _at(Vector3(0.0, 0.33, 0.0)), H_MID)
	b.add(_tor(0.405, 0.475, 32, 6), _at(Vector3(0.0, 1.985, 0.0)), H_MID)
	b.add(_cyl(0.48, 0.48, 0.13, 28), _at(Vector3(0.0, 2.065, 0.0)), H_DARK)
	b.add(_tor(0.475, 0.497, 32, 4), _at(Vector3(0.0, 2.05, 0.0)), Color(H_GLOW.r, H_GLOW.g, H_GLOW.b, 0.8))
	b.add(_cyl(0.17, 0.15, 0.09, 16), _at(Vector3(0.0, 2.175, 0.0)), H_MID)
	b.add(_tor(0.148, 0.174, 20, 4), _at(Vector3(0.0, GRIP_Y - 0.02, 0.0)), H_HAZARD)
	# Lager des DREHTELLERS unter dem Deckel (Nutzer 2026-10-13, Teile drehen ganz herum): fest und rund, darunter dreht sich
	# der Teller mit den Kabeln im Part-Mesh (_hang); nach dem Treffer bleibt nur das Lager
	b.add(_cyl(SWIVEL_BEARING, SWIVEL_BEARING, 0.028, 20), _at(Vector3(0.0, CABLE_TOP + 0.016, 0.0)), H_MID)
	b.add(_tor(SWIVEL_BEARING - 0.012, SWIVEL_BEARING + 0.004, 24, 4), _at(Vector3(0.0, CABLE_TOP + 0.004, 0.0)),
		Color(H_GLOW.r, H_GLOW.g, H_GLOW.b, 0.5))
	for x: float in [-0.27, 0.27]:
		_rod(b, Vector3(x, 2.13, 0.14), Vector3(x, 2.2, 0.14), 0.03, H_PIPE, -1.0, 10)
		b.add(_cyl(0.042, 0.042, 0.03, 12), _at(Vector3(x, 2.21, 0.14)), H_MID)
	for x: float in [-0.3, 0.3]:
		b.add(_box(Vector3(0.045, 1.67, 0.045)), _at(Vector3(x, 1.165, STRUT_Z)), H_DARK)
		for y: float in [0.33, 1.985]:
			b.add(_box(Vector3(0.05, 0.035, 0.07)), _at(Vector3(x * 0.92, y, STRUT_Z - 0.035)), H_MID)
	var mesh := b.mesh()
	_misc_cache["capsule"] = mesh
	return mesh


## Glaszylinder (Lösung): Radius und Höhe wie die Uniforms des Shaders
static func _liquid_mesh() -> Mesh:
	if _misc_cache.has("liquid"):
		return _misc_cache["liquid"]
	var mesh := _cyl(GLASS_RADIUS, GLASS_RADIUS, GLASS_HEIGHT, 32)
	_misc_cache["liquid"] = mesh
	return mesh


## Glasrest nach dem Treffer: gezackter Kranz auf dem Sockel und ein kürzerer unter dem oberen Kragen (feste Zacken, kein Würfel)
static func _shards_mesh() -> Mesh:
	if _misc_cache.has("shards"):
		return _misc_cache["shards"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var n_seg := 28
	for ring in 2:
		var y0 := BASE_HEIGHT + 0.03 if ring == 0 else CABLE_TOP
		var dir := 1.0 if ring == 0 else -1.0
		for i in n_seg:
			var a0 := TAU * float(i) / float(n_seg)
			var a1 := TAU * float(i + 1) / float(n_seg)
			var hv := fposmod(sin(float(i) * 12.9898 + float(ring) * 4.1) * 43758.5453, 1.0)
			var tall := (0.04 + 0.3 * hv * hv) if ring == 0 else (0.02 + 0.16 * hv * hv)
			var p0 := Vector3(cos(a0), 0.0, sin(a0)) * GLASS_RADIUS + Vector3(0.0, y0, 0.0)
			var p1 := Vector3(cos(a1), 0.0, sin(a1)) * GLASS_RADIUS + Vector3(0.0, y0, 0.0)
			var tip := Vector3(cos((a0 + a1) * 0.5 + 0.05 * (hv - 0.5)), 0.0, sin((a0 + a1) * 0.5)) * GLASS_RADIUS \
				+ Vector3(0.0, y0 + dir * tall, 0.0)
			var nrm := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
			verts.append_array([p0, p1, tip])
			norms.append_array([nrm, nrm, nrm])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_misc_cache["shards"] = mesh
	return mesh


## Lache: unregelmäßige Scheibe (feste Ausbuchtungen), Fächer um die Mitte, Normale nach oben
static func _puddle_mesh() -> Mesh:
	if _misc_cache.has("puddle"):
		return _misc_cache["puddle"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var n_seg := 32
	var rim: Array[Vector3] = []
	for i in n_seg:
		var a := TAU * float(i) / float(n_seg)
		var r := 0.82 + 0.1 * sin(a * 3.0 + 0.7) + 0.06 * sin(a * 7.0 + 2.1)
		rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for i in n_seg:
		# Reihenfolge Mitte, i, i+1: von oben gesehen im Uhrzeigersinn (Godots Vorderseite; der Winkel läuft von +X nach +Z)
		verts.append_array([Vector3.ZERO, rim[i], rim[(i + 1) % n_seg]])
		norms.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_misc_cache["puddle"] = mesh
	return mesh
