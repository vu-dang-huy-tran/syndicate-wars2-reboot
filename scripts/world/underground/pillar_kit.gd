extends RefCounted
## pillar_kit.gd – TRAGPFEILER IM KELLER (Nutzer 2026-10-20: „Bau noch im Keller vier Pfeiler ein, wenn man eines von denen
## beschädigt wie durch eine trigger explosive, normale explosive dann stürzt das Gebäude ein in die Richtung wo der Pfeiler
## gesprengt wurde.“). Rein statisch wie interior_kit und underground_kit: Platzsuche, Sperrflächen und das Bild eines Pfeilers in
## seinen drei Zuständen. Daten, Bau, Navigation und Schadensbuch führt building_interiors.gd (Entry.pillars), den Einsturz
## destruction.gd/building_collapse.gd (Vertrag scratchpad „Bauvertrag: Tragpfeiler im Keller und gerichteter Einsturz“).
##
## WO: nur in B1 (intern 28), je Hausseite höchstens einer. Die Seite ist die Fallrichtung: Ein gesprengter Pfeiler an der +Z-Seite
## lässt das Haus nach +Z kippen. UMBAU 2026-10-20 (Nutzer: „die grundpfeiler müssen so stehen dass klar ist wo sie hinfallen“):
## Vorher stand jeder Pfeiler auf halber Strecke zwischen Hausmitte und Wand – vier Säulen im Raum, von oben ein Quadrat ohne
## Richtung. Jetzt steht er AUF DER MITTELLINIE SEINER SEITE, WALL_DEPTH vor deren Innenwand (Mitte 1,75 m, Fläche 1,3 m vor der
## Wand): sichtbar „der Pfeiler dieser Wand“. Ist der Platz belegt (Aufzug samt Ausstieg, Tunnelmund, Kiosk-Ausgang, ein anderer
## Pfeiler), rutscht er in SLIDE_STEP-Schritten ENTLANG DIESER WAND (+, −, abwechselnd), nie zur Raummitte und nie so nah an eine
## Nachbarwand, dass er ihr zu gehören schiene (CORNER_MARGIN). Dazu eine FALLMARKIERUNG auf dem Boden (Pfeilwinkel gelb/schwarz
## vom Pfeiler bis zur Wand, nach außen zeigend – _marking); der Baukasten hält Pfeiler und Markierung frei (interior_kit
## keep_clear, bis zur Wand verlängert). Findet eine Seite keinen Platz, hat sie keinen Pfeiler. Feste Reihenfolge, der erste
## Platz gilt: kein Würfel, kein Zug aus dem Stadt-Zufall, dieselbe Stadt hat immer dieselben Pfeiler.
##
## WIE ER AUSSIEHT (Schnittsprache des Kellers, scratchpad e1_look.md: heller Beton, helle Kronen, Warnstreifen): Aus der
## Spielkamera (40 Grad von oben) liest man vor allem die OBERSEITE und die zwei Flächen zur Kamera (+X/+Z). Deshalb
##   - INTACT    heller Betonschaft auf Stahlplatte, breites Kapitell mit WARNSTREIFEN OBENAUF (das Erste, was man von oben
##               sieht: „hier trägt etwas“), zwei Warnbänder am Schaft, je Fläche eine bernsteinfarbene LED-Leiste,
##   - DAMAGED   dunklerer Schaft, auf einer der beiden KAMERAseiten ein ausgeplatzter Gürtel mit freiliegender Bewehrung an zwei
##               Ecken, Brocken am Fuß – und die LED-Leisten ROT: von oben das stärkste Signal („noch ein Treffer“),
##   - DESTROYED Schaft weg: gezackter Stumpf mit aufgebogenen Bewehrungsstäben, oben hängt ein Reststück unter der Decke, dazwischen
##               die Lücke; ein Schuttring, keine LED mehr. Kollision nur noch über den Stumpf.
## Keine Schrift (Weltregel: keine Namen, keine Beschriftungen). Materialien nur aus den Caches der MaterialLibrary, Meshes aus
## MeshFactory (beide nie verändert); Maße der Brocken auf 5 cm gerastet, damit der Mesh-Cache nicht mit jeder Sprengung wächst.
## Zufall (Brockenlage, Stabwinkel, ausgeplatzte Seite) NUR aus einem privaten Würfel mit dem Ortssamen
## hash(Vector3i(x·10, SEED_SALT, z·10)) – derselbe Pfeiler sieht nach jedem Neubau gleich aus.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
## Warnstreifen-Material und Natriumfarbe des Kellers (dieselben gecachten Objekte wie im Baukasten). interior_kit lädt diese
## Datei NICHT – die Sperrflächen bekommt der Baukasten als Parameter (build(..., keep_clear)), kein Kreis.
const InteriorKit = preload("res://scripts/world/interior_kit.gd")

const INTACT := 0
const DAMAGED := 1
const DESTROYED := 2
const SIZE := 0.9                # Kantenlänge
const HEIGHT := 2.9              # sichtbar (= InteriorKit.CELLAR_CEILING)
const HEALTH := 100.0
const DAMAGED_BELOW := 0.6       # Restanteil
const WALL_DEPTH := 1.75         # Mitte so weit vor der Innenwand IHRER Seite (Fläche 1,3 m davor – Durchgang hinter dem Pfeiler)
const CORNER_MARGIN := 0.6       # zu jeder Nachbarwand mindestens WALL_DEPTH + das: immer klar näher an der eigenen Wand
const CORNER_MIN := 0.25         # auf der Mittellinie genügt WALL_DEPTH + das (schmale Seiten)
const MIN_OFFSET := 0.6          # Mitte mindestens so weit aus der Hausmitte zur eigenen Seite (sonst liest man die Seite nicht)
const SLIDE_STEP := 0.5          # Ausweichen entlang der Wand in diesen Schritten
## ZWEITE UND DRITTE REIHE (Integration 2026-10-20): Steht vor der Wand ein Tunnelmund, Kiosk-Ausgang oder der Aufzug samt Ausstieg
## über die ganze erlaubte Strecke, verlor die Seite ihren Pfeiler (freie Stadt: Häuser mit vier Pfeilern 46 -> 37; Turm B023 in
## ug_test ohne −X-Pfeiler, sein Tunnelmund liegt dort). Dann sucht dieselbe Seite um so viel (m) weiter innen – nur solange der
## Pfeiler in der äußeren Hälfte seiner Seite bleibt (Mitte höchstens halb so weit von der Wand wie die Hausmitte) und die
## Nachbarwände weiter CORNER_MARGIN mehr Abstand haben: Er bleibt klar „der Pfeiler dieser Wand“, die Fallmarkierung reicht bis zu
## ihr (depth im Platz).
const DEPTH_ROWS := [0.0, 1.0, 2.0]
const CLEAR := 1.0               # Sperrsaum für Wände, Möbel, Detailpass
const PAIR_GAP := 1.1            # Luft zwischen zwei Pfeilern (kürzester Abstand der Quadrate, auch über Eck)
const LIFT_GAP := 1.6            # Luft zum Schacht samt Ausstieg
const PORTAL_DEPTH := 2.6        # Sperrtiefe vor Öffnungen (≥ OPENING_APPROACH)
const SEED_SALT := 9967          # per grep frei

## Seiten in fester Reihenfolge – die Indexe der Pfeiler sind damit stabil (RIGHT, LEFT, BACK, FORWARD wie building_interiors).
const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
## Öffnung (Tunnelmund, Kiosk-Ausgang): so viel breiter als die lichte Breite ist die Sperrfläche davor (je Seite die Hälfte).
const PORTAL_WIDEN := 1.0
## AUSSTIEG des Aufzugs: Vor der Kabinentür steigt der Trupp aus (building_interiors.SPOT_LIFT_CLEARANCE 2,4) – auf der offenen
## Seite des Schachts reicht die Sperrfläche um so viel weiter als LIFT_GAP.
const LIFT_EXIT := 1.0

## Name des Knotens mit den sichtbaren Teilen (apply_state ersetzt ihn, Körper und Wurzel bleiben).
const PARTS := "Parts"
## Name des Knotens mit der Fallmarkierung (build, bleibt in jedem Zustand).
const MARKING := "Marking"

## --- Maße des Bildes (lokal, y = 0 auf Fußbodenhöhe der Ebene) ---------------------------------------------------------
const FLOOR_TOP := 0.03          # = InteriorKit.FLOOR_TOP: Oberkante des Estrichs
const PLATE := Vector3(1.1, 0.06, 1.1)
const CAPITAL := Vector3(1.3, 0.22, 1.3)
const CAPITAL_STRIPE := 1.22     # Kantenlänge des Warnstreifens auf dem Kapitell
const BAND_LOW := Vector2(0.15, 0.55)    # Warnbänder am Schaft (von, bis)
const BAND_HIGH := Vector2(1.9, 2.2)
const BAND_GROW := 0.06          # so viel breiter als der Schaft (je Seite die Hälfte)
const LED := Vector2(0.62, 1.84) # LED-Leisten zwischen den Bändern (von, bis)
const LED_WIDTH := 0.2           # ab 0,2 m flimmern sie bei halber Renderauflösung nicht (InteriorKit.CELLAR_GLOW)
const LED_GROW := 0.04           # so weit stehen sie vor dem Schaft (gesamt)
const LED_ENERGY := 2.6          # = InteriorKit.CELLAR_GLOW
const LED_RED := Color(1.0, 0.1, 0.05)
const LED_COOL := Color(0.55, 0.82, 1.0)   # intakt (vorher InteriorKit.CELLAR_SODIUM)
const NECK := Vector2(1.0, 1.6)  # ausgeplatzter Gürtel (DAMAGED)
const NECK_DEPTH := 0.28         # so tief fehlt der Beton auf der getroffenen Seite
const STUMP := 0.75              # Höhe des Stumpfs (DESTROYED), zugleich seine Kollisionshöhe
const REMNANT := 0.5             # Reststück unter dem Kapitell (DESTROYED)
const REBAR := 0.045
## FALLMARKIERUNG (_marking): flache Matte vom Pfeilerfuß bis an die Wand seiner Seite, darauf MARK_CHEVRONS gelbe Pfeilwinkel mit
## der Spitze zur Wand – „hier fällt er hin“. Ruhig: kaum Eigenleuchten (MARK_GLOW, weit unter der Glow-Schwelle), keine Kante,
## keine Linie – die Grube hat genug Leuchtkanten (Nutzer: „die outlines sind viel zu stark am leuchten“).
const MARK_FROM := 0.62          # Anfang ab Pfeilermitte (Stahlplatte 0,55)
const MARK_WALL := 0.03          # so weit vor der Wandfläche endet sie
const MARK_WIDTH := 0.84         # Breite quer
const MARK_CHEVRONS := 3
const MARK_TIP := 0.26           # Spitze eines Winkels so weit vor seinen Enden (längs)
const MARK_THICK := 0.12         # Strichstärke eines Winkels (längs gemessen)
const MARK_INSET := 0.06         # Rand der Matte um die Winkel
const MARK_Y := 0.014            # Matte über FLOOR_TOP (über den Bodenfeldern: ZONE_PAINT_Y + 0,004 = FLOOR_TOP + 0,012)
const MARK_LIFT := 0.003         # Winkel über der Matte
const MARK_BASE := Color(0.05, 0.05, 0.055)
## Kein Gelb-Schwarz mehr (Nutzer 2026-10-25: „auch die pfeiler“): dunkle Stahlwinkel auf dem hellen Estrich, Bänder/Kapitell dunkler Stahl
const MARK_YELLOW := Color(0.11, 0.11, 0.13)   # Name bleibt (Aufrufer), Farbe jetzt dunkler Stahl
const BAND_STEEL := Color(0.15, 0.15, 0.17)
const MARK_GLOW := 0.3
## Farben (heller Beton wie die Kronen der Kellerwände, beschädigt dunkler, frische Bruchkanten heller)
const CONCRETE := Color(0.58, 0.56, 0.52)
const CONCRETE_HURT := Color(0.40, 0.38, 0.35)
const CONCRETE_BREAK := Color(0.66, 0.63, 0.57)
const STEEL := Color(0.40, 0.42, 0.48)   # = interior_kit palette["metal"] (dasselbe Material aus dem Cache)
const RUST := Color(0.34, 0.20, 0.12)


## ==============================================================================
##  PLATZ
## ==============================================================================

## Pfeilerplätze eines Hauses, lokal zur Hausmitte (der Innenraum ist ungedreht wie lift und openings):
## [{"side": Vector3 (Hausseite = Fallrichtung), "center": Vector2 (x/z), "depth": Mitte -> eigene Innenwand (m)}], höchstens einer je
## Seite, in der Reihenfolge SIDES.
##   size      Grundriss des Hauses (x/z zählen)
##   lift      Schacht {"center": Vector2, "half": Vector2} (Entry.lift), leer = keiner
##   openings  Öffnungen der Ebene B1 wie Entry.openings: {"normal": Vector3, "offset", "width", ...}
## Je Seite steht die Mitte WALL_DEPTH vor deren Innenwand (Kopf: WO), zuerst auf der Mittellinie, dann SLIDE_STEP-weise entlang der
## Wand (+, −, ...), höchstens so weit, dass CORNER_MARGIN zur Nachbarwand bleibt. Ein Platz gilt, wenn sein Quadrat Schacht +
## LIFT_GAP (offene Seite + LIFT_EXIT) und jede Öffnung (Breite + PORTAL_WIDEN, PORTAL_DEPTH tief) nicht schneidet und PAIR_GAP
## zu den schon gesetzten Pfeilern hält. Findet sich so keiner, dasselbe eine bzw. zwei Reihen weiter innen (DEPTH_ROWS). Zu flache
## Seite (Mitte keine MIN_OFFSET aus der Hausmitte): kein Pfeiler.
static func spots(size: Vector3, lift: Dictionary, openings: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var inner := Vector2(size.x / 2.0 - Config.WALL_THICKNESS, size.z / 2.0 - Config.WALL_THICKNESS)
	var half := SIZE / 2.0
	var blocked: Array[Rect2] = []
	var lift_zone := _lift_zone(lift, inner)
	if lift_zone.has_area():
		blocked.append(lift_zone)
	for item: Variant in openings:
		if item is Dictionary:
			var zone := _opening_zone(item as Dictionary, inner)
			if zone.has_area():
				blocked.append(zone)
	var placed: Array[Rect2] = []
	for side: Vector3 in SIDES:
		var tangent := side.cross(Vector3.UP)
		var across_x := absf(side.x) > 0.5
		var depth_half := inner.x if across_x else inner.y   # Hausmitte -> Innenwand dieser Seite
		var along_half := inner.y if across_x else inner.x   # Hausmitte -> Nachbarwände
		var found := false
		for row: float in DEPTH_ROWS:
			var depth := WALL_DEPTH + row
			var offset := depth_half - depth
			if offset < MIN_OFFSET or along_half < depth + CORNER_MIN or (row > 0.0 and depth > depth_half * 0.5 + 0.001):
				break
			var reach := along_half - depth - CORNER_MARGIN   # so weit darf er entlang der Wand rutschen
			for shift: float in _slides(reach):
				var at := side * offset + tangent * shift
				var center := Vector2(at.x, at.z)
				var square := Rect2(center - Vector2(half, half), Vector2(SIZE, SIZE))
				if _hits(blocked, square) or _crowded(placed, square):
					continue
				result.append({"side": side, "center": center, "depth": depth})
				placed.append(square)
				found = true
				break
			if found:
				break
	return result


## Seitlicher Versatz entlang der Wand in Suchreihenfolge: 0, +s, −s, +2s, −2s ... bis reach (Meter).
static func _slides(reach: float) -> Array[float]:
	var shifts: Array[float] = [0.0]
	var k := 1
	while float(k) * SLIDE_STEP <= reach + 0.001:
		shifts.append(float(k) * SLIDE_STEP)
		shifts.append(-float(k) * SLIDE_STEP)
		k += 1
	return shifts


## Steht square zu nah an einem schon gesetzten Pfeiler? Kürzester Abstand der beiden Quadrate (über Eck euklidisch) < PAIR_GAP.
static func _crowded(placed: Array[Rect2], square: Rect2) -> bool:
	for other in placed:
		var gap := Vector2(maxf(maxf(other.position.x - square.end.x, square.position.x - other.end.x), 0.0),
			maxf(maxf(other.position.y - square.end.y, square.position.y - other.end.y), 0.0))
		if gap.length() < PAIR_GAP:
			return true
	return false


## Sperrflächen der Pfeiler (lokal x/z): Quadrat SIZE um die Mitte, um grow gewachsen. Für den Baukasten (Wände, Möbel,
## Detailpass: grow = CLEAR), die Navigation (building_interiors: FURNITURE_NAV_MARGIN) und die Stehpunkte (0,6).
## pillars: Einträge mit "center" (Vector2) – Entry.pillars oder das Ergebnis von spots.
static func keep_rects(pillars: Array, grow := CLEAR) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var half := SIZE / 2.0
	for item: Variant in pillars:
		if not item is Dictionary:
			continue
		var c: Variant = (item as Dictionary).get("center")
		if not c is Vector2:
			continue
		var center: Vector2 = c
		rects.append(Rect2(center - Vector2(half, half), Vector2(SIZE, SIZE)).grow(grow))
	return rects


## Zustand zu einer Restgesundheit (nie zurück: der Aufrufer behält den schlechteren Zustand).
static func state_for(health: float) -> int:
	if health <= 0.001:
		return DESTROYED
	if health < HEALTH * DAMAGED_BELOW:
		return DAMAGED
	return INTACT


## Schacht samt Luft (LIFT_GAP) und Ausstieg: Die offene Seite ist die, die von der nächsten Innenwand wegzeigt.
static func _lift_zone(lift: Dictionary, inner: Vector2) -> Rect2:
	if not (lift.get("center") is Vector2 and lift.get("half") is Vector2):
		return Rect2()
	var c: Vector2 = lift["center"]
	var h: Vector2 = lift["half"]
	var zone := Rect2(c - h, h * 2.0).grow(LIFT_GAP)
	# Abstand jeder Schachtkante zu ihrer Innenwand: Die kleinste ist die Wand, an der der Schacht steht
	var gaps := [inner.x - (c.x + h.x), (c.x - h.x) + inner.x, inner.y - (c.y + h.y), (c.y - h.y) + inner.y]
	var wall := 0
	for i in range(1, 4):
		if float(gaps[i]) < float(gaps[wall]):
			wall = i
	match wall:
		0:   # Schacht an der +X-Wand, Tür nach -X
			zone = zone.grow_individual(LIFT_EXIT, 0.0, 0.0, 0.0)
		1:
			zone = zone.grow_individual(0.0, 0.0, LIFT_EXIT, 0.0)
		2:   # +Z-Wand, Tür nach -Z
			zone = zone.grow_individual(0.0, LIFT_EXIT, 0.0, 0.0)
		3:
			zone = zone.grow_individual(0.0, 0.0, 0.0, LIFT_EXIT)
	return zone


## Sperrfläche vor einer Öffnung: von der Innenfläche der Wand PORTAL_DEPTH in den Raum, Breite + PORTAL_WIDEN.
static func _opening_zone(opening: Dictionary, inner: Vector2) -> Rect2:
	var raw: Variant = opening.get("normal")
	if not raw is Vector3:
		return Rect2()
	var n: Vector3 = raw
	if n.length_squared() < 0.01:
		return Rect2()
	n = Vector3(signf(n.x), 0.0, 0.0) if absf(n.x) >= absf(n.z) else Vector3(0.0, 0.0, signf(n.z))
	var tangent := n.cross(Vector3.UP)
	var face := inner.x if absf(n.x) > 0.5 else inner.y
	var width := float(opening.get("width", Config.DOOR_WIDTH)) + PORTAL_WIDEN
	var mid := n * (face - PORTAL_DEPTH / 2.0) + tangent * float(opening.get("offset", 0.0))
	var extent := Vector3(PORTAL_DEPTH, 0.0, width) if absf(n.x) > 0.5 else Vector3(width, 0.0, PORTAL_DEPTH)
	return Rect2(Vector2(mid.x - extent.x / 2.0, mid.z - extent.z / 2.0), Vector2(extent.x, extent.z))


static func _hits(rects: Array[Rect2], r: Rect2) -> bool:
	for other in rects:
		if other.intersects(r):
			return true
	return false


## ==============================================================================
##  BAU UND ZUSTAND
## ==============================================================================

## Pfeiler bauen (building_interiors._ensure_floor, B1, vor _collect_geometry). Rückgabe {"look": Node3D, "body": StaticBody3D}:
##   look  Wurzel an der Pfeilermitte (lokal zum Etagenknoten, y = Fußboden) – darunter PARTS (das Bild des AKTUELLEN Zustands,
##         ein vorher beschädigter Pfeiler entsteht also gleich beschädigt) und der Körper,
##   body  StaticBody3D auf Config.LAYER_BUILDINGS, Maske 0: Kugeln schlagen ein wie in eine Wand und machen nichts (kein Prop,
##         keine Meta "kind"; Meta "pillar" = true nur zum Wiedererkennen), Haftbomben bleiben kleben (remote_bombs._surface_spot
##         nimmt LAYER_BUILDINGS als statische Fläche). Zwei Formen: "Full" (SIZE × room_height bis unter die Decke) und "Stump"
##         (SIZE × STUMP, aus, solange der Pfeiler steht).
## room_height: Fußboden bis Unterkante der Deckenplatte (B1: 3,3 m). world_pos: Mitte auf Fußbodenhöhe in Weltkoordinaten – nur
## für den Ortssamen. Schreibt "seed" und "height" in pillar (apply_state braucht beides); look/body trägt der Aufrufer ein.
## Neben PARTS und dem Körper hängt MARKING (die Fallmarkierung zur Wand seiner Seite, _marking): Sie bleibt in jedem Zustand
## liegen, apply_state rührt sie nicht an.
static func build(materials, pillar: Dictionary, room_height: float, world_pos: Vector3) -> Dictionary:
	var center: Vector2 = pillar.get("center", Vector2.ZERO)
	pillar["seed"] = hash(Vector3i(roundi(world_pos.x * 10.0), SEED_SALT, roundi(world_pos.z * 10.0)))
	pillar["height"] = room_height
	var root := Node3D.new()
	var side: Vector3 = pillar.get("side", Vector3.ZERO)
	root.name = "Pillar_%d_%d" % [roundi(side.x), roundi(side.z)]
	root.position = Vector3(center.x, 0.0, center.y)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.set_meta("pillar", true)
	var full := CollisionShape3D.new()
	full.name = "Full"
	var full_box := BoxShape3D.new()
	full_box.size = Vector3(SIZE, room_height, SIZE)
	full.shape = full_box
	full.position = Vector3(0.0, room_height / 2.0, 0.0)
	body.add_child(full)
	var stump := CollisionShape3D.new()
	stump.name = "Stump"
	var stump_box := BoxShape3D.new()
	stump_box.size = Vector3(SIZE, STUMP, SIZE)
	stump.shape = stump_box
	stump.position = Vector3(0.0, STUMP / 2.0, 0.0)
	body.add_child(stump)
	var state := int(pillar.get("state", INTACT))
	full.disabled = state == DESTROYED
	stump.disabled = state != DESTROYED
	root.add_child(body)
	root.add_child(_parts(materials, pillar, state))
	if side.length_squared() > 0.5:
		root.add_child(_marking(materials, side, float(pillar.get("depth", WALL_DEPTH))))
	return {"look": root, "body": body}


## Bild und Kollision auf pillar["state"] bringen (nach damage_pillar): alte Teile weg (aus dem Baum genommen und queue_free – sie
## verschwinden im selben Bild, ein Doppelbild gibt es nicht), neue Teile unter dieselbe Wurzel, Formen umschalten (deferred: der
## Aufruf kommt meist aus einer Explosion mitten im Physikschritt). Rückgabe: die NEUEN Geometrie-Teile – der Aufrufer trägt sie in
## storey.geometry ein und gibt ihnen Sichtebene, Sichtweite und Deckkraft (die alten muss er VORHER austragen: Knoten PARTS).
## Leere Liste, wenn der Pfeiler nicht gebaut ist.
static func apply_state(pillar: Dictionary, materials) -> Array[GeometryInstance3D]:
	var result: Array[GeometryInstance3D] = []
	var look: Variant = pillar.get("look")
	if not is_instance_valid(look) or not look is Node3D:
		return result
	var root: Node3D = look
	var state := int(pillar.get("state", INTACT))
	var old := root.get_node_or_null(PARTS)
	if old != null:
		root.remove_child(old)
		old.queue_free()
	var parts := _parts(materials, pillar, state)
	root.add_child(parts)
	var body: Variant = pillar.get("body")
	if is_instance_valid(body) and body is StaticBody3D:
		var full := (body as Node).get_node_or_null("Full")
		var stump := (body as Node).get_node_or_null("Stump")
		var inside := (body as Node).is_inside_tree()
		if full != null:
			if inside:
				full.set_deferred("disabled", state == DESTROYED)
			else:
				full.set("disabled", state == DESTROYED)
		if stump != null:
			if inside:
				stump.set_deferred("disabled", state != DESTROYED)
			else:
				stump.set("disabled", state != DESTROYED)
	_collect(parts, result)
	return result


static func _collect(node: Node, into: Array[GeometryInstance3D]) -> void:
	if node is GeometryInstance3D:
		into.append(node)
	for child in node.get_children():
		_collect(child, into)


## Die sichtbaren Teile eines Zustands unter einem neuen Knoten PARTS.
static func _parts(materials, pillar: Dictionary, state: int) -> Node3D:
	var parts := Node3D.new()
	parts.name = PARTS
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pillar.get("seed", 0))
	match state:
		DAMAGED:
			_build_damaged(parts, materials, rng)
		DESTROYED:
			_build_destroyed(parts, materials, rng)
		_:
			_build_intact(parts, materials)
	return parts


## Steht: Platte, Schaft, zwei Warnbänder, LED-Leisten (zwei durchgehende Leisten über Kreuz = vier Flächen in zwei Meshes),
## Kapitell mit Warnstreifen obenauf. 8 Meshes.
static func _build_intact(parts: Node3D, materials) -> void:
	var concrete := _concrete(materials, CONCRETE)
	_plate_and_capital(parts, materials, concrete)
	var top := HEIGHT - CAPITAL.y
	var bottom := FLOOR_TOP + PLATE.y
	_box(parts, Vector3(SIZE, top - bottom, SIZE), concrete, Vector3(0.0, (top + bottom) / 2.0, 0.0), true)
	_bands(parts, materials)
	# kühles Weißblau statt Natrium-Bernstein: auf dem dunklen Schaft las sich Bernstein als Gelb-Schwarz (Nutzer 2026-10-25)
	var amber: Material = materials.emissive(LED_COOL, LED_ENERGY)
	var tall := LED.y - LED.x
	var mid := (LED.x + LED.y) / 2.0
	_box(parts, Vector3(SIZE + LED_GROW, tall, LED_WIDTH), amber, Vector3(0.0, mid, 0.0))   # Flächen ±X
	_box(parts, Vector3(LED_WIDTH, tall, SIZE + LED_GROW), amber, Vector3(0.0, mid, 0.0))   # Flächen ±Z


## Beschädigt: dunkler Schaft in drei Stücken, der mittlere Gürtel (NECK) auf einer KAMERAseite (+X oder +Z, Würfel aus dem
## Ortssamen) NECK_DEPTH tief ausgeplatzt, dort zwei Bewehrungsstäbe an den freigelegten Ecken (einer leicht ausgebogen), drei
## Brocken am Fuß dieser Seite. Bänder und Kapitell wie gehabt, die LED-Leisten ROT – auf der getroffenen Seite nur noch die
## Stummel über und unter dem Loch. 18 Meshes.
static func _build_damaged(parts: Node3D, materials, rng: RandomNumberGenerator) -> void:
	var hurt := _concrete(materials, CONCRETE_HURT)
	_plate_and_capital(parts, materials, hurt)
	var face := Vector3.RIGHT if rng.randf() < 0.5 else Vector3.BACK
	var across := Vector3.BACK if face == Vector3.RIGHT else Vector3.RIGHT
	var top := HEIGHT - CAPITAL.y
	var bottom := FLOOR_TOP + PLATE.y
	_box(parts, Vector3(SIZE, NECK.x - bottom, SIZE), hurt, Vector3(0.0, (NECK.x + bottom) / 2.0, 0.0), true)
	_box(parts, Vector3(SIZE, top - NECK.y, SIZE), hurt, Vector3(0.0, (top + NECK.y) / 2.0, 0.0), true)
	# Gürtel: auf der getroffenen Seite um NECK_DEPTH zurückgesetzt
	var thin := SIZE - NECK_DEPTH
	var neck_size := Vector3(thin, NECK.y - NECK.x, SIZE) if face == Vector3.RIGHT else Vector3(SIZE, NECK.y - NECK.x, thin)
	_box(parts, neck_size, _concrete(materials, CONCRETE_BREAK), -face * (NECK_DEPTH / 2.0) + Vector3(0.0, (NECK.x + NECK.y) / 2.0, 0.0), true)
	var rust: Material = materials.interior(RUST, 0.55, 0.7)
	var corner := SIZE / 2.0 - 0.07
	for k: float in [-1.0, 1.0]:
		var base := face * corner + across * (k * corner) + Vector3(0.0, NECK.x - 0.08, 0.0)
		var lean := face * (0.12 if k > 0.0 else 0.0)
		_bar(parts, rust, base, (Vector3.UP + lean).normalized(), NECK.y - NECK.x + 0.16)
	_bands(parts, materials)
	var red: Material = materials.emissive(LED_RED, LED_ENERGY)
	var tall := LED.y - LED.x
	var mid := (LED.x + LED.y) / 2.0
	var flat := SIZE / 2.0 + LED_GROW / 4.0
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var strip := Vector3(LED_GROW / 2.0, 0.0, LED_WIDTH) if absf(side.x) > 0.5 else Vector3(LED_WIDTH, 0.0, LED_GROW / 2.0)
		if side == face:
			# zerrissene Leiste: Stummel unter und über dem Loch
			_box(parts, strip + Vector3(0.0, NECK.x - LED.x, 0.0), red, side * flat + Vector3(0.0, (LED.x + NECK.x) / 2.0, 0.0))
			_box(parts, strip + Vector3(0.0, LED.y - NECK.y, 0.0), red, side * flat + Vector3(0.0, (NECK.y + LED.y) / 2.0, 0.0))
		else:
			_box(parts, strip + Vector3(0.0, tall, 0.0), red, side * flat + Vector3(0.0, mid, 0.0))
	var chunk_mat := _concrete(materials, CONCRETE_BREAK)
	for i in 3:
		var at := face * rng.randf_range(0.62, 0.9) + across * rng.randf_range(-0.4, 0.4)
		_chunk(parts, chunk_mat, rng, at, 0.15, 0.3)


## Zerstört: Stumpf (Block + drei gezackte Stücke) mit acht schräg aufgebogenen Stäben, oben das Reststück (Kapitell mit
## Warnstreifen, REMNANT Schaft, zwei Zacken, vier herabhängende Stäbe), dazwischen nichts – die Lücke liest man von oben als
## „hier fehlt der Pfeiler“. Sechs Brocken im Ring. Keine LED. 28 Meshes; das Haus fällt ohnehin nach PILLAR_CREAK_TIME.
static func _build_destroyed(parts: Node3D, materials, rng: RandomNumberGenerator) -> void:
	var hurt := _concrete(materials, CONCRETE_HURT)
	var broken := _concrete(materials, CONCRETE_BREAK)
	var rust: Material = materials.interior(RUST, 0.55, 0.7)
	var steel: Material = materials.interior(STEEL, 0.4, 0.6)
	_box(parts, PLATE, steel, Vector3(0.0, FLOOR_TOP + PLATE.y / 2.0, 0.0))
	var bottom := FLOOR_TOP + PLATE.y
	var block := 0.45
	_box(parts, Vector3(SIZE, block - bottom, SIZE), hurt, Vector3(0.0, (block + bottom) / 2.0, 0.0), true)
	# gezackte Krone: drei Stücke verschiedener Höhe an drei Ecken, leicht verkantet
	var jags := [Vector3(-0.2, STUMP, -0.2), Vector3(0.22, block + 0.18, -0.2), Vector3(-0.18, block + 0.24, 0.22)]
	for jag: Vector3 in jags:
		var h := jag.y - block
		var piece := _box(parts, Vector3(0.45, h, 0.45), broken, Vector3(jag.x, block + h / 2.0, jag.z), true)
		piece.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.12, 0.12))
	# acht Stäbe: vier Ecken, vier Kantenmitten – nach außen aufgebogen
	var edge := SIZE / 2.0 - 0.07
	var posts := [Vector2(edge, edge), Vector2(-edge, edge), Vector2(edge, -edge), Vector2(-edge, -edge),
		Vector2(edge, 0.0), Vector2(-edge, 0.0), Vector2(0.0, edge), Vector2(0.0, -edge)]
	for p: Vector2 in posts:
		var out := Vector3(p.x, 0.0, p.y).normalized()
		var tilt := deg_to_rad(rng.randf_range(20.0, 55.0))
		var length := snappedf(rng.randf_range(0.55, 0.8), 0.05)
		_bar(parts, rust, Vector3(p.x, block - 0.05, p.y), (Vector3.UP * cos(tilt) + out * sin(tilt)).normalized(), length)
	# Reststück unter der Decke: Kapitell (mit Warnstreifen) und REMNANT Schaft, unten gezackt, Stäbe hängen heraus
	var cap_y := HEIGHT - CAPITAL.y / 2.0
	_box(parts, CAPITAL, hurt, Vector3(0.0, cap_y, 0.0), true)
	_stripe(parts, materials)
	var remnant_low := HEIGHT - CAPITAL.y - REMNANT
	_box(parts, Vector3(SIZE, REMNANT, SIZE), hurt, Vector3(0.0, remnant_low + REMNANT / 2.0, 0.0), true)
	for k: float in [-1.0, 1.0]:
		var drop := rng.randf_range(0.14, 0.24)
		var piece := _box(parts, Vector3(0.4, drop, 0.42), broken, Vector3(k * 0.2, remnant_low - drop / 2.0, -k * 0.18), true)
		piece.rotation = Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
	for i in 4:
		var p: Vector2 = posts[i]
		var out := Vector3(p.x, 0.0, p.y).normalized()
		var tilt := deg_to_rad(rng.randf_range(10.0, 30.0))
		_bar(parts, rust, Vector3(p.x, remnant_low + 0.06, p.y), (Vector3.DOWN * cos(tilt) + out * sin(tilt)).normalized(),
			snappedf(rng.randf_range(0.35, 0.55), 0.05))
	# Schuttring
	for i in 6:
		var angle := TAU * float(i) / 6.0 + rng.randf_range(-0.35, 0.35)
		var radius := rng.randf_range(0.7, 1.1)
		_chunk(parts, broken if i % 2 == 0 else hurt, rng, Vector3(cos(angle) * radius, 0.0, sin(angle) * radius), 0.2, 0.45)


## FALLMARKIERUNG (Kopf: WO, Konstanten MARK_*): dunkle Matte vom Pfeilerfuß bis MARK_WALL vor die Wand seiner Seite, darauf
## MARK_CHEVRONS gelbe Pfeilwinkel mit der Spitze zur Wand. Die Länge folgt aus WALL_DEPTH (spots setzt jeden Pfeiler genau so
## weit vor seine Wand) – darum braucht build keine Hausmaße. Zwei Meshes: Matte (MeshFactory.plane) und alle Winkel in EINEM
## ArrayMesh (_chevron_mesh, einmal gebaut, für alle Pfeiler gleich, nie verändert); gedreht wird der Knoten. Kein Schatten.
static func _marking(materials, side: Vector3, depth := WALL_DEPTH) -> Node3D:
	var node := Node3D.new()
	node.name = MARKING
	node.basis = Basis(Vector3.UP, atan2(-side.z, side.x))   # lokal +X = side (nach außen, zur Wand)
	var far := depth - MARK_WALL   # Pfeiler einer inneren Reihe (DEPTH_ROWS): die Matte reicht trotzdem bis an die Wand
	var mat_base: Material = materials.interior(MARK_BASE, 0.9, 0.0)
	var mat_mark: Material = materials.interior(MARK_YELLOW, 0.6, 0.0, MARK_GLOW)
	var base := MeshFactory.instance(MeshFactory.plane(Vector2(far - MARK_FROM, MARK_WIDTH)), mat_base,
		Vector3((MARK_FROM + far) / 2.0, FLOOR_TOP + MARK_Y, 0.0), false)
	base.name = "MarkBase"
	node.add_child(base)
	# die Winkel (ein Mesh für WALL_DEPTH, nie verändert) rücken mit an die Wand
	var chevrons := MeshFactory.instance(_chevron_mesh(), mat_mark, Vector3(depth - WALL_DEPTH, FLOOR_TOP + MARK_Y + MARK_LIFT, 0.0),
		false)
	chevrons.name = "MarkChevrons"
	node.add_child(chevrons)
	return node


static var _chevrons: ArrayMesh


## Die Pfeilwinkel als ein flaches Mesh (lokal: +X = zur Wand, y = 0, Normale oben): je Winkel zwei Parallelogramme, die sich an
## der Spitze treffen. Winkel gleichmäßig zwischen MARK_FROM + MARK_INSET und dem Ende − MARK_INSET verteilt.
static func _chevron_mesh() -> ArrayMesh:
	if _chevrons != null:
		return _chevrons
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var from := MARK_FROM + MARK_INSET
	var to := WALL_DEPTH - MARK_WALL - MARK_INSET
	var extent := MARK_TIP + MARK_THICK
	var pitch := (to - from - extent) / maxf(float(MARK_CHEVRONS - 1), 1.0)
	var hw := MARK_WIDTH / 2.0 - MARK_INSET
	for i in MARK_CHEVRONS:
		var x0 := from + float(i) * pitch
		for k: float in [-1.0, 1.0]:
			var a := Vector3(x0 + MARK_TIP, 0.0, 0.0)
			var b := Vector3(x0 + MARK_TIP + MARK_THICK, 0.0, 0.0)
			var c := Vector3(x0 + MARK_THICK, 0.0, k * hw)
			var d := Vector3(x0, 0.0, k * hw)
			_tri_up(st, a, b, c)
			_tri_up(st, a, c, d)
	_chevrons = st.commit()
	return _chevrons


## Dreieck mit Vorderseite nach oben (Godot: im Uhrzeigersinn von vorn gesehen) – die Reihenfolge wird hier geprüft.
static func _tri_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (c - a).cross(b - a).y < 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Stahlplatte am Fuß, Kapitell und sein Warnstreifen obenauf (INTACT und DAMAGED).
static func _plate_and_capital(parts: Node3D, materials, concrete: Material) -> void:
	_box(parts, PLATE, materials.interior(STEEL, 0.4, 0.6), Vector3(0.0, FLOOR_TOP + PLATE.y / 2.0, 0.0))
	_box(parts, CAPITAL, concrete, Vector3(0.0, HEIGHT - CAPITAL.y / 2.0, 0.0), true)
	_stripe(parts, materials)


## Warnstreifen auf der Oberseite des Kapitells – das, was die Spielkamera vom Pfeiler zuerst sieht.
static func _stripe(parts: Node3D, materials) -> void:
	var stripe := MeshFactory.instance(MeshFactory.plane(Vector2(CAPITAL_STRIPE, CAPITAL_STRIPE)),
		materials.interior(BAND_STEEL, 0.5, 0.5), Vector3(0.0, HEIGHT + 0.004, 0.0), false)
	stripe.name = "TopStripe"
	parts.add_child(stripe)


## Die zwei Warnbänder um den Schaft (je ein Quader, etwas dicker als der Schaft).
static func _bands(parts: Node3D, materials) -> void:
	var hazard: Material = materials.interior(BAND_STEEL, 0.5, 0.5)
	for band: Vector2 in [BAND_LOW, BAND_HIGH]:
		_box(parts, Vector3(SIZE + BAND_GROW, band.y - band.x, SIZE + BAND_GROW), hazard, Vector3(0.0, (band.x + band.y) / 2.0, 0.0))


## Beton aus dem Cache (dieselbe Oberfläche wie die Kellerwände, mit deren leichtem Eigenleuchten für senkrechte Flächen).
static func _concrete(materials, color: Color) -> Material:
	return materials.surface(color, 0.9, 0.0, ProceduralTextures.SURFACE_CONCRETE, Config.INTERIOR_TEXTURE_SCALE,
		Config.INTERIOR_WALL_GLOW)


static func _box(parts: Node3D, size: Vector3, mat: Material, pos: Vector3, shadow := false) -> MeshInstance3D:
	var mesh := MeshFactory.instance(MeshFactory.box(size), mat, pos, shadow)
	parts.add_child(mesh)
	return mesh


## Bewehrungsstab von base in Richtung dir (normiert), length lang.
static func _bar(parts: Node3D, mat: Material, base: Vector3, dir: Vector3, length: float) -> MeshInstance3D:
	var bar := MeshFactory.instance(MeshFactory.box(Vector3(REBAR, length, REBAR)), mat, base + dir * (length / 2.0), false)
	var axis := Vector3.UP.cross(dir)
	if axis.length_squared() > 0.000001:
		bar.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	elif dir.y < 0.0:
		bar.basis = Basis(Vector3.RIGHT, PI)
	parts.add_child(bar)
	return bar


## Ein Brocken am Boden um at (y wird gesetzt): Kanten zwischen low und high, auf 5 cm gerastet, verkantet.
static func _chunk(parts: Node3D, mat: Material, rng: RandomNumberGenerator, at: Vector3, low: float, high: float) -> void:
	var size := Vector3(snappedf(rng.randf_range(low, high), 0.05), snappedf(rng.randf_range(low * 0.6, high * 0.7), 0.05),
		snappedf(rng.randf_range(low, high), 0.05))
	size = size.max(Vector3(0.1, 0.1, 0.1))
	var chunk := _box(parts, size, mat, Vector3(at.x, FLOOR_TOP + size.y * 0.4, at.z))
	chunk.rotation = Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))
