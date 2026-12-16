extends RefCounted
## street_wires.gd – KABEL UND WÄSCHELEINEN zwischen den Häusern. Die Stadt soll verdrahtet, vollgehängt und bewohnt wirken,
## nicht wie sauber nebeneinandergestellte Quader (Nutzerwunsch 2026-10-08: "kabel die hochäuser verbinden, kleidung die
## von einem haus zum anderen hängt").
##
## WIE: Aus den registrierten Häusern (BuildingInteriors.entries) werden achsparallele Grundrisse. Für jede Front (+x und
## +z, damit jedes Paar nur einmal vorkommt) gibt es je ~6 m Frontlänge eine Chance; trifft sie, wird das NÄCHSTE Haus
## gegenüber gesucht (Abstand, Überlappung, nichts dazwischen) und ein Strang gespannt:
##   KABELSTRANG  2–4 (zwischen Hochhäusern 3–6) schwarze Leitungen mit Durchhang, an Konsolen an der Wand befestigt.
##                Hoch über der Straße (ab 8,6 m – die Streife fliegt auf 6 m), zwischen Türmen meist im unteren Drittel
##                und dicker; immer unter der niedrigeren Traufe (Dachkante − 1,6 m), damit nichts in der Luft hängt.
##   WÄSCHELEINE  eine helle Leine mit Kleidung (Hemden, Hosen, Laken, Handtücher), 7,6–11,5 m hoch, vor allem über Gassen
##                und schmalen Straßen (3–15 m). Die Kleidung weht im Wind (wind_sway: hängt und schwingt nach unten).
## Häufigkeit und Art folgen dem STADTTEIL (district_decay.gd: "cables", "laundry"): Slums voller Wäsche, Industrie voller
## Kabel, Finanz- und Regierungsviertel fast nichts.
##
## KOSTEN: Kabel und Konsolen liegen in Kacheln zu je einem Mesh (street_wires_net.gd), die Kleidung ein MultiMesh je
## Farbe (~10 Draw Calls). Kein Licht, keine Kollision, kein Schatten. EIGENER WÜRFEL (Config.CITY_SEED ^ SEED_SALT):
## zieht nichts aus dem Stadt-RNG, die Stadt bleibt bitgleich.
## EINSTURZ: Die Laufzeit (street_wires_net.gd, Knoten "StreetWires") kappt alle Stränge eines eingestürzten Hauses;
## am Nachbarhaus fallen die Enden herab und bleiben hängen.
## BRÜCKEN (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2): build bekommt die Kästen der Brücken (avoid,
## Passages.bridge_boxes – der Stadtbau legt die Brücken VOR den Leitungen an). Ein Strang, der durch einen Kasten liefe
## (Durchhang und bei Wäsche die hängende Kleidung mitgerechnet), bleibt MIT "skip": true in der Liste: _make_geometry
## würfelt für ihn genau dieselben Züge (Leitungsfarben, Kleidung), baut aber nichts. Fiele er heraus, verschöbe sich
## Farbe, Durchhang und Kleidung jedes späteren Strangs (gemeinsamer Würfel, krit_darstellung.md Punkt 3). Ohne Brücken
## (avoid leer) entsteht bitgleich dasselbe wie vorher.

const Config = preload("res://scripts/config.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const StreetWiresNet = preload("res://scripts/world/street_wires_net.gd")

const SEED_SALT := 9901
const GRID := 48.0                    # Kantenlänge der Suchzellen in m

const SLOT := 6.0                     # eine Chance je 6 m Hausfront
const CABLE_CHANCE := 0.15
const LAUNDRY_CHANCE := 0.13
const TALL_BONUS := 2.2               # Hochhäuser (>= TALL) bekommen mehr Kabel
const TALL := 24.0                    # Höhe, ab der ein Paar als Hochhauspaar gilt
const CABLE_GAP := Vector2(6.0, 44.0)
## Wäscheleinen bis Fassade-zu-Fassade über die Straße + 2 m (22 m seit der 9-m-Fahrbahn, vorher 15)
const LAUNDRY_GAP := Vector2(3.2, (2.0 * ((Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + Config.SIDEWALK_SETBACK)) + 2.0)
const MIN_HOUSE_HEIGHT := 11.0        # niedrigere Häuser tragen nichts
const CABLE_LOW := 8.6                # tiefster Kabelpunkt über dem Boden (Streife fliegt auf 6 m)
const LAUNDRY_LOW := 7.6
const EDGE := 0.8                     # so weit vor der Hausecke darf ein Anker nicht sitzen
## BRÜCKEN meiden (siehe Kopf): Luft um jeden Kasten, so tief hängt Kleidung höchstens unter der Leine (Laken 1,5 m × 1,2),
## so viele Stücke je Strang werden gegen die Kästen geprüft
const AVOID_MARGIN := 0.5
const CLOTH_DROP := 1.8
const AVOID_STEPS := 8

## Kleidung: [Breite, Höhe] in Metern
const CLOTH_SHAPES := [
	[0.55, 0.70],   # Hemd
	[0.38, 1.05],   # Hose
	[1.30, 1.50],   # Laken
	[0.60, 0.90],   # Handtuch
	[0.50, 1.30],   # Kleid / Mantel
	[0.20, 0.32],   # Socke
]
## Stoffarben: die ersten sieben gedeckt (verwaschen), die letzten drei Neon (Cyberpunk-Akzente)
const CLOTH_COLORS := [
	Color(0.62, 0.58, 0.50), Color(0.78, 0.75, 0.68), Color(0.30, 0.38, 0.52), Color(0.58, 0.22, 0.20),
	Color(0.26, 0.46, 0.36), Color(0.24, 0.26, 0.32), Color(0.84, 0.64, 0.20),
	Color(0.92, 0.20, 0.52), Color(0.15, 0.78, 0.88), Color(0.52, 0.30, 0.66),
]
## Leitungsfarben (Mantel): überwiegend schwarz, dazwischen verblasste Farben
const WIRE_COLORS := [
	Color(0.10, 0.10, 0.12), Color(0.10, 0.10, 0.12), Color(0.10, 0.10, 0.12), Color(0.16, 0.16, 0.18),
	Color(0.38, 0.10, 0.10), Color(0.10, 0.18, 0.40), Color(0.40, 0.34, 0.08),
]


class House:
	var body: Node3D
	var rect: Rect2
	var base := 0.0
	var top := 0.0
	var profile: Dictionary


## avoid: Kästen (AABB, Welt), durch die kein Strang laufen darf – die Brücken (Passages.bridge_boxes). Leer = wie bisher.
static func build(root: Node3D, interiors, materials, avoid: Array = []) -> void:
	if interiors == null or Config.STREET_WIRES_DENSITY <= 0.0:
		return
	var houses := _collect(interiors)
	if houses.size() < 2:
		return
	var grid := _grid(houses)
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.CITY_SEED ^ SEED_SALT
	var density: float = Config.STREET_WIRES_DENSITY

	var spans: Array[Dictionary] = []
	for h: House in houses:
		if h.top - h.base < MIN_HOUSE_HEIGHT:
			continue
		for ax in 2:
			var lo_a := h.rect.position.y if ax == 0 else h.rect.position.x
			var hi_a := h.rect.end.y if ax == 0 else h.rect.end.x
			var face := h.rect.end.x if ax == 0 else h.rect.end.y
			var slots := int((hi_a - lo_a) / SLOT)
			if slots < 1:
				continue
			var slot_w := (hi_a - lo_a) / float(slots)
			var p_cable: float = CABLE_CHANCE * float(h.profile["cables"]) * density
			var p_laundry: float = LAUNDRY_CHANCE * float(h.profile["laundry"]) * density
			if h.top - h.base >= TALL:
				p_cable *= TALL_BONUS
			for s in slots:
				var roll := rng.randf()
				var along := lo_a + (float(s) + rng.randf_range(0.15, 0.85)) * slot_w
				if roll >= p_cable + p_laundry:
					continue
				var laundry := roll >= p_cable
				var gap_range := LAUNDRY_GAP if laundry else CABLE_GAP
				var g := _partner(grid, ax, face, along, gap_range.y, h)
				if g == null:
					continue
				var g_near := g.rect.position.x if ax == 0 else g.rect.position.y
				var gap := g_near - face
				if gap < gap_range.x:
					continue
				var span := _span(rng, h, g, ax, face, g_near, along, laundry)
				if span.is_empty() or _blocked(grid, span):
					continue
				# Brücke im Weg: bleibt in der Liste (Würfelfolge, siehe Kopf), wird aber nicht gebaut
				if not avoid.is_empty() and _crosses(avoid, span):
					span["skip"] = true
				spans.append(span)

	if spans.is_empty():
		return
	var built := 0
	for span: Dictionary in spans:
		if not span.has("skip"):
			built += 1
	if built == 0:
		return   # alles gesperrt: Danach würfelt niemand mehr aus diesem Würfel, nichts verschiebt sich
	_make_geometry(root, materials, spans, rng)


## Läuft der Strang (samt Durchhang, bei Wäsche samt hängender Kleidung) durch einen der Kästen?
static func _crosses(avoid: Array, span: Dictionary) -> bool:
	var a: Vector3 = span["a"]
	var b: Vector3 = span["b"]
	var sag: float = span["sag"]
	var drops: Array[float] = [0.0]
	if bool(span["laundry"]):
		drops.append(CLOTH_DROP)
	for raw: Variant in avoid:
		if not (raw is AABB):
			continue
		var box: AABB = (raw as AABB).grow(AVOID_MARGIN)
		for drop: float in drops:
			var last := a - Vector3(0.0, drop, 0.0)
			for i in range(1, AVOID_STEPS + 1):
				var t := float(i) / float(AVOID_STEPS)
				var p := a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t) + drop, 0.0)
				if box.intersects_segment(last, p):
					return true
				last = p
	return false


## Achsparallele Grundrisse der Häuser (Landmarks mit eigener Dach-Spec und gedrehte Häuser bleiben draußen)
static func _collect(interiors) -> Array[House]:
	var out: Array[House] = []
	for entry in interiors.entries:
		if not is_instance_valid(entry.body) or not entry.roof_spec.is_empty():
			continue
		var b: Node3D = entry.body
		var size: Vector3 = entry.size
		var yaw := fposmod(b.rotation.y, PI)
		if minf(yaw, PI - yaw) < 0.05:
			pass
		elif absf(yaw - PI * 0.5) < 0.05:
			size = Vector3(size.z, size.y, size.x)
		else:
			continue
		var c := b.global_position
		var h := House.new()
		h.body = b
		h.rect = Rect2(c.x - size.x * 0.5, c.z - size.z * 0.5, size.x, size.z)
		# Der Hauskörper sitzt mit seiner MITTE auf c (building_builder: base + size.y / 2), nicht mit der Unterkante
		h.base = c.y - size.y * 0.5
		h.top = c.y + size.y * 0.5
		h.profile = DistrictDecay.profile_at(c)
		out.append(h)
	return out


static func _grid(houses: Array[House]) -> Dictionary:
	var grid := {}
	for h: House in houses:
		for cx in range(floori(h.rect.position.x / GRID), floori(h.rect.end.x / GRID) + 1):
			for cz in range(floori(h.rect.position.y / GRID), floori(h.rect.end.y / GRID) + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(h)
	return grid


## Das nächste Haus vor der Fassade (ax 0: Front +x bei x = face, ax 1: Front +z bei z = face) an der Stelle along.
static func _partner(grid: Dictionary, ax: int, face: float, along: float, gap_max: float, me: House) -> House:
	var best: House = null
	var best_gap := INF
	var ca := floori(along / GRID)
	for ci in range(floori(face / GRID), floori((face + gap_max) / GRID) + 1):
		var key := Vector2i(ci, ca) if ax == 0 else Vector2i(ca, ci)
		for g: House in grid.get(key, []):
			if g == me:
				continue
			var g_near := g.rect.position.x if ax == 0 else g.rect.position.y
			var g_lo := g.rect.position.y if ax == 0 else g.rect.position.x
			var g_hi := g.rect.end.y if ax == 0 else g.rect.end.x
			var gap := g_near - face
			if gap < 0.3 or gap > gap_max or along < g_lo + EDGE or along > g_hi - EDGE:
				continue
			if gap < best_gap:
				best_gap = gap
				best = g
	return best


## Ein Strang zwischen den Fassaden von h und g. Leeres Dictionary = passt nicht (zu niedrig).
static func _span(rng: RandomNumberGenerator, h: House, g: House, ax: int, face_a: float, face_b: float, along: float,
		laundry: bool) -> Dictionary:
	var low := LAUNDRY_LOW if laundry else CABLE_LOW
	var lo := maxf(h.base, g.base) + low
	var hi := minf(h.top, g.top) - 1.6
	if hi < lo + 0.4:
		return {}
	var tall := (minf(h.top, g.top) - maxf(h.base, g.base)) >= TALL and not laundry
	var ya: float
	if laundry:
		ya = rng.randf_range(lo, minf(hi, lo + 3.9))
	elif tall:
		ya = lerpf(lo + 3.0, hi, pow(rng.randf(), 1.8))   # meist im unteren Drittel, selten weit oben
	else:
		ya = rng.randf_range(lo, minf(hi, lo + 9.0))
	ya = clampf(ya, lo, hi)
	var yb := clampf(ya + rng.randf_range(-1.1, 1.1) * (3.0 if tall else 1.0), lo, hi)
	var g_lo := g.rect.position.y if ax == 0 else g.rect.position.x
	var g_hi := g.rect.end.y if ax == 0 else g.rect.end.x
	var along_b := clampf(along + rng.randf_range(-3.0, 3.0), g_lo + EDGE, g_hi - EDGE)
	var a: Vector3
	var b: Vector3
	if ax == 0:
		a = Vector3(face_a, ya, along)
		b = Vector3(face_b, yb, along_b)
	else:
		a = Vector3(along, ya, face_a)
		b = Vector3(along_b, yb, face_b)
	var length := Vector2(a.x - b.x, a.z - b.z).length()
	var sag_factor := rng.randf_range(0.02, 0.04) if laundry else rng.randf_range(0.03, 0.075)
	return {"a": a, "b": b, "ax": ax, "laundry": laundry, "tall": tall, "sag": minf(length * sag_factor, 2.6),
		"count": (rng.randi_range(3, 6) if tall else rng.randi_range(2, 4)),
		"temple": float(h.profile["moss"]) > 1.3,
		# für das Kappen beim Einsturz (street_wires_net.cut_house): welche Häuser tragen, wo ist ihr Boden
		"house_a": h.body.get_instance_id(), "house_b": g.body.get_instance_id(), "ground_a": h.base, "ground_b": g.base}


## Läuft die Linie a-b durch ein Haus? (drei Stichproben)
static func _blocked(grid: Dictionary, span: Dictionary) -> bool:
	var a: Vector3 = span["a"]
	var b: Vector3 = span["b"]
	for t in [0.25, 0.5, 0.75]:
		var p := a.lerp(b, t)
		for g: House in grid.get(Vector2i(floori(p.x / GRID), floori(p.z / GRID)), []):
			if g.rect.grow(0.4).has_point(Vector2(p.x, p.z)) and p.y > g.base and p.y < g.top + 0.5:
				return true
	return false


static func _make_geometry(root: Node3D, materials, spans: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	var net := StreetWiresNet.new()
	net.name = "StreetWires"
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Leichtes Eigenleuchten: dunkle dünne Linien verschwinden sonst im Palettenschwarz (siehe Figuren/character())
	mat.emission_enabled = true
	mat.emission = Color(0.10, 0.11, 0.14)
	net.material = mat
	var cloth := {}   # Farbindex -> Array[Transform3D]
	var cable_count := 0
	var laundry_count := 0
	var cloth_count := 0
	var cable_spots := PackedVector3Array()    # Mitten der Straenge: nur zum Anschauen (Testkamera, Werkzeuge)
	var laundry_spots := PackedVector3Array()
	var built := 0   # gebaute Stränge (ohne die gesperrten, siehe "skip" im Kopf)
	for span: Dictionary in spans:
		# GESPERRT (Brücke im Weg): dieselben Züge wie jeder andere Strang, aber nichts davon landet in der Stadt
		var skip := span.has("skip")
		var a: Vector3 = span["a"]
		var b: Vector3 = span["b"]
		var sag: float = span["sag"]
		var ax: int = span["ax"]
		# Normale der Wand, an der der Strang an A sitzt (+x bzw. +z); an B die Gegenrichtung
		span["out"] = Vector3.RIGHT if ax == 0 else Vector3.BACK
		var middle: Vector3 = (a + b) * 0.5 - Vector3(0.0, sag, 0.0)
		# Leitungen als Daten (Versatz, Dicke, Farbe, Durchhang): die Laufzeit baut daraus den Strang und beim Reißen die Enden
		var wires := []
		if span["laundry"]:
			if not skip:
				laundry_spots.append(middle)
				laundry_count += 1
			wires.append({"offset": Vector3.ZERO, "radius": 0.022, "color": Color(0.66, 0.62, 0.52), "sag": 1.0})
			span["console"] = {"size": Vector3(0.14, 0.14, 0.14), "inset": 0.08, "color": Color(0.3, 0.3, 0.32)}
			span["cloth"] = []
			# gesperrt: Kleidung in ein Wegwerf-Verzeichnis – die Würfe fallen, die MultiMeshes bleiben unberührt
			var made := _hang_cloth(rng, {} if skip else cloth, span, a, b, sag, bool(span["temple"]))
			if not skip:
				cloth_count += made
		else:
			if not skip:
				cable_spots.append(middle)
			var bundle: int = span["count"]
			var thick := 0.075 if span["tall"] else 0.05
			var side := Vector3.BACK if ax == 0 else Vector3.RIGHT   # quer zum Strang
			for i in bundle:
				var lift := float(i) * 0.17 - 0.08 * float(bundle)
				var shift := side * rng.randf_range(-0.12, 0.12)
				var wire_color: Color = WIRE_COLORS[rng.randi() % WIRE_COLORS.size()]
				var sag_scale := rng.randf_range(0.85, 1.15)
				var radius := thick * rng.randf_range(0.8, 1.15)
				wires.append({"offset": Vector3(0.0, lift, 0.0) + shift, "radius": radius, "color": wire_color, "sag": sag_scale})
				if not skip:
					cable_count += 1
			# Konsolen an beiden Wänden (Isolatorbalken)
			span["console"] = {"size": Vector3(0.28, 0.12 * float(bundle) + 0.3, 0.34), "inset": 0.12,
				"color": Color(0.20, 0.20, 0.23)}
		span["wires"] = wires
		if skip:
			continue
		built += 1
		net.add_span(span)
	net.set_meta("cable_spots", cable_spots)
	net.set_meta("laundry_spots", laundry_spots)
	root.add_child(net)

	# Kleidung: ein MultiMesh je Farbe, Material = Wind (hängt am Oberrand, schwingt nach unten)
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 0.03)
	for color_index in cloth:
		var list: Array = cloth[color_index]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "Laundry_%d" % color_index
		inst.multimesh = mm
		inst.material_override = materials.wind(CLOTH_COLORS[color_index], 0.5, 0.35, true, 0.95)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		inst.set_meta("keep_visible", true)
		net.add_child(inst)
		net.laundry[color_index] = mm
		net.laundry_still[color_index] = materials.wind(CLOTH_COLORS[color_index], 0.5, 0.0, true, 0.95)   # am Boden: kein Wind
	net.finish()
	print("StreetWires: %d Kabelstraenge (%d Leitungen), %d Waeschleinen mit %d Kleidungsstuecken" % [
		built - laundry_count, cable_count, laundry_count, cloth_count]
		+ ("" if built == spans.size() else " (%d wegen Brücken weggelassen)" % (spans.size() - built)))


## Kleidung an der Leine verteilen; jedes Stück wird in span["cloth"] als [Farbindex, Instanz] vermerkt (zum
## Verschwinden, wenn die Leine reißt). Rückgabe: Zahl der Stücke.
static func _hang_cloth(rng: RandomNumberGenerator, into: Dictionary, span: Dictionary, a: Vector3, b: Vector3, sag: float,
		vivid: bool) -> int:
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := flat.length()
	if length < 0.5:
		return 0
	var dir := flat / length
	var count := clampi(roundi(length / 1.1 * rng.randf_range(0.45, 0.8)), 2, 10)
	var made := 0
	for i in count:
		var t := (float(i) + rng.randf_range(0.25, 0.75)) / float(count) * 0.74 + 0.13   # nie näher als 13 % an der Wand
		var rope := a.lerp(b, t)
		rope.y -= sag * 4.0 * t * (1.0 - t)
		var shape: Array = CLOTH_SHAPES[rng.randi() % CLOTH_SHAPES.size()]
		var w: float = float(shape[0]) * rng.randf_range(0.85, 1.2)
		var h: float = float(shape[1]) * rng.randf_range(0.85, 1.2)
		var color_index: int
		if vivid or rng.randf() < 0.17:
			color_index = 6 + rng.randi() % 4   # Gelb oder Neon
		else:
			color_index = rng.randi() % 7
		# Basis: x entlang der Leine, y nach oben, z quer (rechtshändig: x × y = (-dz, 0, dx))
		var basis := Basis(Vector3(dir.x, 0.0, dir.z) * w, Vector3.UP * h, Vector3(-dir.z, 0.0, dir.x))
		var origin := rope + Vector3(0.0, -h * 0.5 + 0.03, 0.0)   # Oberkante knapp über der Leine
		if not into.has(color_index):
			into[color_index] = []
		span["cloth"].append([color_index, into[color_index].size(), t, w, h])
		into[color_index].append(Transform3D(basis, origin))
		made += 1
	return made
