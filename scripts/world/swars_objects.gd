extends RefCounted
## swars_objects.gd – Objekte aus dem Original-Syndicate-Wars (1996) zum Einsetzen in eigene Karten und Missionen.
##
## Herkunft: die Gebäudeformen aller 37 Originalkarten (swars-reverse, tools/swars_mad_to_glb.py). Doppelte Formen
## sind zusammengelegt (auch gedrehte und leicht verschobene Kopien): 5785 glb -> 1444 Objekte. Je Objekt eine glb in
## assets/swars_objects/models/<id>.glb, ausgerichtet: Ursprung = Mitte der Grundfläche am Boden, +Y oben,
## Vorderseite +Z (Vector3.MODEL_FRONT; Billboards: Bildschirm nach +Z). Werkzeuge: tools/swars_objects_*.py.
##
## Der Ordner assets/swars_objects trägt eine .gdignore: Der Editor importiert die 1444 glb NICHT (das würde ihn
## minutenlang blockieren). Alles wird zur Laufzeit gelesen - glb über GLTFDocument, Bilder über
## Image.load_from_file. Deshalb gehen load("res://assets/swars_objects/...") und der Editor-Dateibaum NICHT;
## Vorschaubilder immer über thumbnail(id) holen.
##
## Aussehen (shaders/swars_object*.gdshader, ein gemeinsames Material je Originalklasse, keine Kopien je Objekt):
## Originalfarben bleiben, dazu gefaste Kanten, Relief, Schmutz, nasse Pfützen, Zimmer hinter den Fenstern (je Raum
## an/aus), Leuchtschrift, Neonband an Dachkanten, Werbung auf Billboards, Neon-Spiegelung. instantiate(id, false)
## liefert den Originallook (Pixelatlas wie 1996).
##
## Kollision: Quader aus catalog.json (Voxel -> Quader, höchstens 16 je Objekt) als StaticBody3D "Collision" auf
## Config.LAYER_BUILDINGS. Kein create_trimesh_shape (liest von der Grafikkarte zurück, 1-8 ms je Form).
## Das Spiel (city_edits.gd, physikalischer Bau) wählt je Objekt eine andere Körperart (instantiate(id, true, body)):
##   "boxes"  die Katalog-Quader wie oben (Editor, Häuser, Türme – grob, aber billig)
##   "mesh"   ein Dreiecksnetz aus dem Modell (Zäune ohne Dicke, Röhren, Billboards: die Quader wären Klötze)
##   "deck"   Lauffläche EXAKT als eigener Körper "Deck" (Brücken, Rampen, Treppen, Gleise) + Rest als "Collision"
##   "none"   kein Körper
## Die Dreiecke dafür kommen aus der glb, solange sie eingelesen wird (GLTFState/ImporterMesh, CPU-Daten) – nie
## über ArrayMesh.surface_get_arrays oder create_trimesh_shape (beide lesen von der Grafikkarte zurück).
## Laufflächen: bevorzugt die ORIGINAL-Laufflächen aus physics_hints.json (tools/swars_objects_physics.py: macht
## aus 0,42-m-Stufen eine begehbare Rampe), sonst die nach oben zeigenden Dreiecke des Modells.
##
## Kosten (gemessen, RTX 3090): warm_up() einmalig ~0,5 s (Texturen, drei Shader). instantiate() beim ersten Mal je
## id ~5-10 ms (glb lesen), danach ~0,3 ms (Kopie, Meshes und Materialien geteilt).
##
## Benutzung:
##   const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
##   SwarsObjects.warm_up()                                   # z. B. im Ladebildschirm
##   for e: Dictionary in SwarsObjects.search("mann hält kugel"): print(e["id"], " ", e["name_de"])
##   var node := SwarsObjects.instantiate("swo_0020")
##   add_child(node)
##   ...
##   SwarsObjects.release()                                   # beim Beenden (statische Caches leeren)
##
## Hinweis: Die Modelle sind Originaldaten von Bullfrog/EA aus der GOG-Kopie des Nutzers - nur für das eigene
## Projekt, nicht zum Weitergeben.

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")

const ROOT := "res://assets/swars_objects/"

## SPIELMASSSTAB (Nutzer 2026-10-28: „die größen stimmen nicht von den importierten objekten. die autos musste ich auch größer
## machen“): Die Original-Formen sind im SW-Maßstab (142 Einheiten = 1 m) zu klein für die Figuren und die vergrößerten Autos
## (vehicle_builder.CAR_SCALE, Streifenwagen 1,30). Jedes Objekt wird darum beim Laden GLEICHMÄSSIG in x, y und z mit diesem
## Faktor vergrößert – Modell (Knoten unter der Vorlage), Katalogmaße, Kollisionsquader, "elevation", Dreiecke und
## Original-Laufflächen. Damit gilt überall „Maßstab 1 = Spielgröße“: Editor, Physik, Navigation, Briefing, Holo und die
## begehbaren Kerne (swars_object_enterable.gd) wachsen ohne eigene Rechnung mit. Der Maßstab einer Aufstellung (Mission
## "scale") kommt obendrauf. Der Shader sieht weiter den Objektraum des Originals (Rauschen, Fenster, Kanten passen).
const GAME_SCALE := 1.3
## ... außer Stückware, die in Reihen Kante an Kante steht: Mauerläufe, Zäune, Gleise, Röhren, Brücken- und Straßenstücke. Vergrößert
## überlappten sich die Nachbarn (Story-Karten: 114 solcher Paare, v. a. swo_0681/swo_0157) und die gleichen Flächen flimmerten
## übereinander; ihre Höhe passt ohnehin (Maschendraht 3,6 m, Lattenzaun 1,0 m, Mauern 2,7–4,5 m).
const GAME_SCALE_KEEP := ["wall", "fence", "train track", "shuttle tube", "bridge", "road piece"]
const SHADER_OPAQUE := preload("res://shaders/swars_object.gdshader")
const SHADER_CUTOUT := preload("res://shaders/swars_object_cutout.gdshader")
const SHADER_GLASS := preload("res://shaders/swars_object_glass.gdshader")

## Originalklasse (glTF-Material swmap_<klasse>) -> [Shader, swo_class]
const CLASSES := {
	"body": ["opaque", 0], "terrain": ["opaque", 0], "shiny": ["opaque", 1], "unlit": ["opaque", 2],
	"blink": ["opaque", 3], "screen": ["opaque", 4], "cutout": ["cutout", 0], "unlit_cutout": ["cutout", 2],
	"glass": ["glass", 0],
}

## Wörter, die bei der Suche nichts bedeuten
const STOP_WORDS := ["mit", "und", "der", "die", "das", "den", "dem", "des", "ein", "eine", "einer", "einem",
	"einen", "im", "in", "am", "an", "auf", "von", "vom", "zu", "zum", "zur", "the", "a", "with", "and", "of",
	"on", "at", "to", "for"]
## Endungen für die grobe Stammform (Deutsch und Englisch), längste zuerst
const SUFFIXES := ["ungen", "ung", "ern", "ing", "en", "er", "es", "em", "ed", "e", "n", "s"]
## Gewicht je Suchfeld: Name, Stichwörter, Beschreibung, Rest (Kategorie, id, Typ)
const FIELD_WEIGHT := [4.0, 3.0, 1.5, 1.0]

## LAUFFLÄCHE AUS DEM MODELL (ohne Original-Laufflächen): Dreiecke, deren Normale höchstens 10° steiler als die
## Laufgrenze steht. Die 10° Luft, weil Recast selbst noch einmal mit WALK_MAX_SLOPE_DEG filtert – hier wird nur
## entschieden, was exakt als "Deck" kollidiert (auch etwas zu steile Rampen tragen eine Figur, begehbar sind sie
## dann trotzdem nicht). cos(35°) = 0,819.
const DECK_MIN_NY := cos(deg_to_rad(Config.DECK_MAX_SLOPE_DEG))   # 35° wie das Deck-Backen (vorher Hanggrenze + 10°, gleicher Wert)
## "Collision" eines Decks = alle Dreiecke OHNE das Band um die Lauffläche: sonst stünde unter der glatten
## Original-Rampe noch jede 0,42-m-Stufe als Hindernis im Weg. Gezählt über ein 0,5-m-Raster (Objektraum) der
## Lauffläche mit [tiefste, höchste] Höhe je Zelle.
const DECK_GRID := 0.5
const DECK_BAND_BELOW := 0.6    # nach oben zeigende Flächen so weit unter der Lauffläche fallen weg (Stufen)
const DECK_BAND_ABOVE := 0.15   # und so weit darüber (Belag, Markierungen)
const RISER_ABOVE := 0.3        # senkrechte Flächen (Setzstufen, Bordkanten), die höchstens so weit hinaufreichen
## ... und höchstens so hoch sind: Liegen in einer Zelle zwei Laufebenen übereinander (Deck über Deck), reicht das
## Band vom unteren bis zum oberen Boden – die Wand dazwischen ist keine Setzstufe und muss stehen bleiben.
const RISER_SPAN_MAX := 1.0
## Umlaufsinn für Dreiecke ohne Normalen, wenn das Volumen nichts sagt (offene Formen): Godot-Vorderseite ist
## im Uhrzeigersinn, (b - a) x (c - a) zeigt dann nach INNEN.
const WINDING := -1.0

static var _catalog: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _index: Array = []            # je Eintrag 4 Strings " stamm stamm ... " (Felder wie FIELD_WEIGHT)
static var _scenes: Dictionary = {}      # id -> Node3D (eingelesen, nicht im Baum)
static var _shapes: Dictionary = {}      # id -> Array von [BoxShape3D, Vector3 Mitte]
static var _thumbs: Dictionary = {}      # id -> Texture2D
static var _upgraded: Dictionary = {}    # Klasse -> ShaderMaterial (aufgewertet)
static var _original: Dictionary = {}    # Klasse -> StandardMaterial3D (Originallook)
static var _tex_cache: Dictionary = {}
static var _night := 1.0
static var _non_word: RegEx = null
## Physik (nur das Spiel braucht sie; alles je id einmal gerechnet)
static var _faces: Dictionary = {}       # id -> PackedVector3Array (Objektraum, 3 Ecken je Dreieck)
static var _face_ny: Dictionary = {}     # id -> PackedFloat32Array (y der Flächennormale je Dreieck)
static var _decks: Dictionary = {}       # id -> PackedVector3Array (Lauffläche)
static var _solids: Dictionary = {}      # id -> PackedVector3Array (alles außer dem Band um die Lauffläche)
static var _walks: Dictionary = {}       # id -> PackedVector3Array (Original-Lauffläche aus physics_hints.json)
static var _trimeshes: Dictionary = {}   # "id|art" -> ConcavePolygonShape3D (oder null, wenn leer)
static var _loose_shapes: Dictionary = {}  # "id|maßstab" -> BoxShape3D
static var _hints: Dictionary = {}       # id -> {walk_share, placed_height, placed_n, walk?}
static var _hints_loaded := false


# ---------------------------------------------------------------------------------------------------------------
# Katalog
# ---------------------------------------------------------------------------------------------------------------

## Alle Objekte (einmal aus catalog.json gelesen). Jeder Eintrag: id, name_en, name_de, category, description_en,
## description_de, tags (Array[String]), size [x, y, z] in Metern, triangles, thumb (res://-Pfad, nur für
## thumbnail()), maps, placements, type (SW-Gebäudetyp), materials (Anteile), classes, colour, collision,
## elevation (Meter: so hoch hing die Form im Original über ihrem Aufstellpunkt - Hochstraßen, Röhren, Billboards;
## instantiate() stellt sie immer auf y = 0, der Editor kann sie um diesen Wert anheben).
static func catalog() -> Array[Dictionary]:
	if _catalog.is_empty():
		_load_catalog()
	return _catalog


## Eintrag zu einer id (leer, wenn unbekannt).
static func entry(id: String) -> Dictionary:
	if _catalog.is_empty():
		_load_catalog()
	return _by_id.get(id, {})


## Faktor, mit dem dieses Objekt gegenüber dem Original vergrößert ist (GAME_SCALE oder 1 für Stückware).
static func game_scale(id: String) -> float:
	return float(entry(id).get("game_scale", 1.0))


## Größe in Metern (Breite x, Höhe y, Tiefe z) – im Spielmaßstab (GAME_SCALE).
static func size_of(id: String) -> Vector3:
	var e := entry(id)
	if e.is_empty():
		return Vector3.ZERO
	var s: Array = e.get("size", [0.0, 0.0, 0.0])
	return Vector3(float(s[0]), float(s[1]), float(s[2]))


## Suche: alle Wörter müssen vorkommen (Name, Stichwörter, Beschreibung, Kategorie, id), Groß-/Kleinschreibung und
## Umlaute egal (ä = ae = a, ß = ss), grobe Stammformen ("kugel" findet "Kugeln", "hält"/"haelt" findet "halten"),
## Wortanfänge ("kug") und Teile zusammengesetzter Wörter ("kuppel" in "Glaskuppel"). Beste Treffer zuerst
## (Treffer im Namen zählen am meisten); leere Suche = alles in Katalogreihenfolge.
static func search(query: String, limit := 200) -> Array[Dictionary]:
	var all := catalog()
	var result: Array[Dictionary] = []
	var words := _query_words(query)
	if words.is_empty():
		for i in mini(limit, all.size()):
			result.append(all[i])
		return result
	if _index.size() != all.size():
		_build_index()
	var scored: Array = []
	for i in all.size():
		var fields: Array = _index[i]
		var total := 0.0
		var ok := true
		for w: String in words:
			var best := 0.0
			for f in 4:
				var sc := _match_field(w, String(fields[f])) * float(FIELD_WEIGHT[f])
				if sc > best:
					best = sc
			if best <= 0.0:
				ok = false
				break
			total += best
		if ok:
			scored.append([total, i])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if float(a[0]) != float(b[0]):
			return float(a[0]) > float(b[0])
		return int(a[1]) < int(b[1]))
	for k in mini(limit, scored.size()):
		result.append(all[int(scored[k][1])])
	return result


## Vorschaubild (256 x 256, Nachher-Look, dunkler Hintergrund). Zur Laufzeit gelesen, weil der Ordner nicht
## importiert wird; zwischengespeichert. null, wenn es fehlt.
static func thumbnail(id: String) -> Texture2D:
	if _thumbs.has(id):
		return _thumbs[id]
	var path := _file("thumbs/%s.png" % id)
	var tex: Texture2D = null
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_thumbs[id] = tex
	return tex


# ---------------------------------------------------------------------------------------------------------------
# Einsetzen
# ---------------------------------------------------------------------------------------------------------------

## Katalog, Texturen und Materialien laden und die Shader übersetzen lassen. Godot übersetzt einen Shader erst,
## wenn ein Mesh mit dem Material entsteht (gemessen: erstes Objekt 0,8 s) - darum liest warm_up je Originalklasse
## das kleinste Objekt, das sie benutzt, einmal ein. Einmalig ~1 s, z. B. im Ladebildschirm oder beim Öffnen des
## Editors; ohne diesen Aufruf fällt die Zeit beim ersten instantiate() an.
static func warm_up() -> void:
	var smallest: Dictionary = {}   # Klasse -> [Dreiecke, id]
	for e: Dictionary in catalog():
		var tris := int(e.get("triangles", 0))
		for c: Variant in e.get("classes", []):
			var cls := String(c)
			if not smallest.has(cls) or tris < int((smallest[cls] as Array)[0]):
				smallest[cls] = [tris, String(e["id"])]
	for cls: String in CLASSES:
		_material(cls, true)
		_material(cls, false)
	for pair: Array in smallest.values():
		var id := String(pair[1])
		for upgraded: bool in [true, false]:
			var n := instantiate(id, upgraded)
			if n != null:
				n.free()


## Neues Objekt: Node3D (Name = id, Meta "swars_object" = id) mit den Meshes (Materialien gemeinsam für alle
## Objekte) und einem StaticBody3D "Collision" aus Quadern. upgraded = false: Originallook (Pixelatlas wie 1996).
## null, wenn die id unbekannt ist.
## body (Körperart, siehe Kopf): "boxes" (Vorgabe, Editor – genau wie bisher) | "mesh" | "deck" | "none".
## deck_layer: Layer des Körpers "Deck" (Spiel: LAYER_BUILDINGS, bei eigenen Wegen dazu LAYER_WALKABLE).
## Die Körper sind direkte Kinder der Wurzel und tragen ebenfalls Meta "swars_object" (destruction.gd sucht sie so).
static func instantiate(id: String, upgraded := true, body := "boxes", deck_layer := Config.LAYER_BUILDINGS) -> Node3D:
	var src := _scene(id)
	if src == null:
		return null
	var root := _copy(src) as Node3D
	root.name = id
	root.set_meta("swars_object", id)
	if not upgraded:
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var classes: PackedStringArray = mi.get_meta("swo_classes") if mi.has_meta("swo_classes") else PackedStringArray()
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, _material(classes[s] if s < classes.size() else "body", false))
	match body:
		"none":
			pass
		"mesh":
			var shape := _trimesh(id, "mesh")
			if shape != null:
				root.add_child(_trimesh_body("Collision", id, shape, Config.LAYER_BUILDINGS))
			else:
				_add_box_body(root, id)
		"deck":
			var solid := _trimesh(id, "solid")
			var deck := _trimesh(id, "deck")
			if solid != null:
				root.add_child(_trimesh_body("Collision", id, solid, Config.LAYER_BUILDINGS))
			if deck != null:
				root.add_child(_trimesh_body("Deck", id, deck, deck_layer))
			if solid == null and deck == null:
				_add_box_body(root, id)
		_:
			_add_box_body(root, id)
	return root


## LOSES Objekt (Kiste, Schrott): RigidBody3D auf LAYER_LOOSE, SCHLAFEND erzeugt (kostet nichts, bis ihn etwas
## anstößt). Gleiche Konvention wie der lose Müll aus dem MultiMesh (props.gd): Körperursprung = Quadermitte, das
## Modell hängt als Kind "Model" um die halbe Höhe tiefer. Der Maßstab sitzt NIE am Körper (Jolt skaliert Formen
## an Starrkörpern nicht verlässlich), sondern an Form und Modell. Die Kopie über _copy, nie duplicate().
static func instantiate_loose(id: String, scale: float) -> RigidBody3D:
	var src := _scene(id)
	if src == null:
		return null
	var s := clampf(scale, 0.05, 20.0)
	var size := size_of(id) * s
	var body := RigidBody3D.new()
	body.name = id
	body.set_meta("swars_object", id)
	body.collision_layer = Config.LAYER_LOOSE
	body.collision_mask = (Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_RAILING | Config.LAYER_AGENTS
		| Config.LAYER_LOOSE)
	body.mass = clampf(size.x * size.y * size.z * 120.0, 4.0, 180.0)
	body.can_sleep = true
	body.sleeping = true
	var cs := CollisionShape3D.new()
	cs.shape = _loose_shape(id, s, size)
	body.add_child(cs)
	var model := _copy(src) as Node3D
	model.name = "Model"
	model.scale = Vector3.ONE * s
	model.position = Vector3(0.0, -size.y / 2.0, 0.0)
	body.add_child(model)
	return body


## Tag (0) bis Nacht (1): Zimmer hinter den Fenstern leuchten, Leuchtschrift wird stärker. Gilt für alle Objekte.
static func set_night(amount: float) -> void:
	_night = clampf(amount, 0.0, 1.0)
	for m: Material in _upgraded.values():
		(m as ShaderMaterial).set_shader_parameter("night", _night)


## Gemeinsame aufgewertete Materialien (Klasse -> ShaderMaterial), um Regler für alle Objekte zu setzen:
## emission_gain, bump_strength, grime_strength, bevel_strength, lit_windows, lit_dark_windows,
## reflection_strength, roof_neon, self_light (Grundhelligkeit für sehr dunkle Nachtszenen).
static func materials() -> Dictionary:
	for cls: String in CLASSES:
		_material(cls, true)
	return _upgraded


## Einen Regler auf allen aufgewerteten Materialien setzen (siehe materials()).
static func set_shader_value(param: String, value: Variant) -> void:
	for m: Material in materials().values():
		(m as ShaderMaterial).set_shader_parameter(param, value)


# ---------------------------------------------------------------------------------------------------------------
# Physik: Dreiecke, Laufflächen, Hinweise (für city_edits.gd, swars_object_physics.gd, swars_object_decks.gd)
# ---------------------------------------------------------------------------------------------------------------

## Alle Dreiecke des Modells im Objektraum (Maßstab 1, Ursprung Mitte der Grundfläche am Boden), 3 Ecken je
## Dreieck. Beim Einlesen der glb aus den CPU-Daten gezogen (kein Rücklesen von der Grafikkarte). NICHT verändern
## (gemeinsamer Zwischenspeicher) – für eigene Änderungen duplicate().
static func faces(id: String) -> PackedVector3Array:
	if not _faces.has(id):
		_scene(id)
	return _faces.get(id, PackedVector3Array())


## y-Anteil der Flächennormale je Dreieck (1 = liegt flach und zeigt nach oben, -1 = Unterseite). Aus den
## Eckennormalen, damit unabhängig vom Umlaufsinn; ohne Normalen aus dem Umlaufsinn (siehe WINDING).
static func face_ny(id: String) -> PackedFloat32Array:
	if not _face_ny.has(id):
		_scene(id)
	return _face_ny.get(id, PackedFloat32Array())


## Lauffläche (Objektraum): die Original-Laufflächen aus physics_hints.json, sonst alle Dreiecke mit
## face_ny >= DECK_MIN_NY. Ist das leer, gibt es aber Unterseiten (Platten, die nur nach unten modelliert sind),
## werden diese umgedreht genommen.
static func deck_faces(id: String) -> PackedVector3Array:
	if _decks.has(id):
		return _decks[id]
	var out := PackedVector3Array()
	var walk := _walk(id)
	if not walk.is_empty():
		out = walk
	else:
		# frisches Feld, nie das zwischengespeicherte leere _walks[id] befüllen (Packed-Felder gehen per Referenz)
		var f := faces(id)
		var ny := face_ny(id)
		var down := PackedVector3Array()
		for t in ny.size():
			if ny[t] >= DECK_MIN_NY:
				out.append(f[3 * t])
				out.append(f[3 * t + 1])
				out.append(f[3 * t + 2])
			elif ny[t] <= -0.5:
				down.append(f[3 * t])
				down.append(f[3 * t + 2])
				down.append(f[3 * t + 1])
		if out.is_empty():
			out = down
	_decks[id] = out
	return out


## Alles außer dem Band um die Lauffläche (siehe DECK_GRID): Unterseiten, Pfeiler, Geländer bleiben, Stufen und
## Belag unter/auf der Lauffläche fallen weg. Ohne Lauffläche = faces(id).
static func solid_faces(id: String) -> PackedVector3Array:
	if _solids.has(id):
		return _solids[id]
	var deck := deck_faces(id)
	var f := faces(id)
	if deck.is_empty():
		_solids[id] = f
		return f
	var ny := face_ny(id)
	var grid := {}
	raster_heights(deck, DECK_GRID, grid)
	var out := PackedVector3Array()
	for t in ny.size():
		var a := f[3 * t]
		var b := f[3 * t + 1]
		var c := f[3 * t + 2]
		var cen := (a + b + c) / 3.0
		var key := Vector2i(floori(cen.x / DECK_GRID), floori(cen.z / DECK_GRID))
		if grid.has(key):
			var band: Vector2 = grid[key]
			var n := ny[t]
			if n >= 0.5 and cen.y >= band.x - DECK_BAND_BELOW and cen.y <= band.y + DECK_BAND_ABOVE:
				continue
			var top := maxf(a.y, maxf(b.y, c.y))
			var foot := minf(a.y, minf(b.y, c.y))
			if absf(n) < 0.5 and top <= band.y + RISER_ABOVE and foot >= band.x - DECK_BAND_BELOW \
					and top - foot <= RISER_SPAN_MAX:
				continue
		out.append(a)
		out.append(b)
		out.append(c)
	_solids[id] = out
	return out


## Die Dreiecke, mit denen die Körperart body kollidiert (Objektraum): "boxes" die Katalog-Quader (12 Dreiecke je
## Quader), "mesh" das Modell, "deck" solid + Lauffläche, "loose" der eine Quader des losen Körpers (Mitte auf
## halber Höhe), sonst leer. Für die Aussparungen in der Stadt-Navigation (swars_object_decks.carve_rects).
static func collision_faces(id: String, body: String) -> PackedVector3Array:
	match body:
		"boxes":
			var boxes: Variant = entry(id).get("collision", [])
			return box_triangles(boxes if boxes is Array else [])
		"mesh":
			return faces(id)
		"deck":
			var out := solid_faces(id).duplicate()
			out.append_array(deck_faces(id))
			return out
		"loose":
			var s := size_of(id)
			return box_triangles([[0.0, s.y / 2.0, 0.0, s.x, s.y, s.z]])
	return PackedVector3Array()


## Inhalt von physics_hints.json (tools/swars_objects_physics.py): id -> {walk_share, placed_height, placed_n,
## walk?}. Einmal gelesen (~0,3 MB, nur wenn jemand fragt); fehlt die Datei, ist es leer und alles geht trotzdem.
static func hints() -> Dictionary:
	if not _hints_loaded:
		_hints_loaded = true
		_hints = {}
		var path := _file("physics_hints.json")
		if FileAccess.file_exists(path):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary and (data as Dictionary).get("objects") is Dictionary:
				_hints = (data as Dictionary)["objects"]
			else:
				push_warning("swars_objects: physics_hints.json nicht lesbar - tools/swars_objects_physics.py ausführen")
	return _hints


static func hint(id: String) -> Dictionary:
	var h: Variant = hints().get(id)
	return h if h is Dictionary else {}


## So hoch hing die Unterkante im Original über dem Gelände (Median der Aufstellungen, m). Ohne Hinweis die
## Katalog-"elevation" (Abstand zum SW-Gebäudepunkt).
static func placed_height(id: String) -> float:
	var h := hint(id)
	if int(h.get("placed_n", 0)) > 0:
		return float(h.get("placed_height", 0.0)) * game_scale(id)
	return float(entry(id).get("elevation", 0.0))   # beim Laden schon im Spielmaßstab


## Anteil der Grundfläche, den das Original als begehbar markiert hatte (0 ohne Hinweis).
static func walk_share(id: String) -> float:
	return float(hint(id).get("walk_share", 0.0))


## Woher die Lauffläche kommt: "original" (SW-Laufflächen) oder "mesh" (nach oben zeigende Dreiecke).
static func deck_source(id: String) -> String:
	return "original" if _walk(id).size() >= 3 else "mesh"


## Katalog-Quader [cx, cy, cz, sx, sy, sz] als Dreiecke (12 je Quader, Mindestmaß 0,05 wie die Kollision).
static func box_triangles(boxes: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for b: Variant in boxes:
		if not (b is Array) or (b as Array).size() < 6:
			continue
		var a: Array = b
		var c := Vector3(float(a[0]), float(a[1]), float(a[2]))
		var h := Vector3(maxf(float(a[3]), 0.05), maxf(float(a[4]), 0.05), maxf(float(a[5]), 0.05)) / 2.0
		var p: Array[Vector3] = []
		for i in 8:
			p.append(c + Vector3(h.x if (i & 1) != 0 else -h.x, h.y if (i & 2) != 0 else -h.y, h.z if (i & 4) != 0 else -h.z))
		# je Seite zwei Dreiecke (Ecken-Index: Bit 0 = +x, Bit 1 = +y, Bit 2 = +z)
		for quad: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
			out.append(p[quad[0]])
			out.append(p[quad[1]])
			out.append(p[quad[2]])
			out.append(p[quad[0]])
			out.append(p[quad[2]])
			out.append(p[quad[3]])
	return out


## Höhe des Dreiecks über dem Punkt (x, z), NAN, wenn der Punkt (waagerecht) nicht darin liegt.
static func tri_height(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> float:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-9:
		return NAN
	var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
	var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
	var l3 := 1.0 - l1 - l2
	if l1 < -1e-4 or l2 < -1e-4 or l3 < -1e-4:
		return NAN
	return l1 * a.y + l2 * b.y + l3 * c.y


## Dreiecke in ein waagerechtes Raster (Kantenlänge cell) eintragen: into[Vector2i] = Vector2(tiefste, höchste
## Höhe). Gezählt werden die Zellmitten im Dreieck, dazu immer die Zellen der Ecken und der Mitte (kleine oder
## schmale Dreiecke träfen sonst keine Zellmitte).
static func raster_heights(tris: PackedVector3Array, cell: float, into: Dictionary) -> void:
	for t in tris.size() / 3:
		var a := tris[3 * t]
		var b := tris[3 * t + 1]
		var c := tris[3 * t + 2]
		for p: Vector3 in [a, b, c, (a + b + c) / 3.0]:
			_put_height(into, Vector2i(floori(p.x / cell), floori(p.z / cell)), p.y)
		var i0 := floori(minf(a.x, minf(b.x, c.x)) / cell)
		var i1 := floori(maxf(a.x, maxf(b.x, c.x)) / cell)
		var j0 := floori(minf(a.z, minf(b.z, c.z)) / cell)
		var j1 := floori(maxf(a.z, maxf(b.z, c.z)) / cell)
		for i in range(i0, i1 + 1):
			for j in range(j0, j1 + 1):
				var h := tri_height(a, b, c, (float(i) + 0.5) * cell, (float(j) + 0.5) * cell)
				if not is_nan(h):
					_put_height(into, Vector2i(i, j), h)


static func _put_height(into: Dictionary, key: Vector2i, h: float) -> void:
	if into.has(key):
		var v: Vector2 = into[key]
		into[key] = Vector2(minf(v.x, h), maxf(v.y, h))
	else:
		into[key] = Vector2(h, h)


## Zwischenspeicher leeren (eingelesene Szenen, Kollisionsformen, Vorschaubilder, Dreiecke). Materialien und
## Texturen bleiben, bis release() sie freigibt.
static func clear_cache() -> void:
	for n: Node3D in _scenes.values():
		if is_instance_valid(n):
			n.free()
	_scenes.clear()
	_shapes.clear()
	_thumbs.clear()
	_faces.clear()
	_face_ny.clear()
	_decks.clear()
	_solids.clear()
	_walks.clear()
	_trimeshes.clear()
	_loose_shapes.clear()


## Alles freigeben, auch Materialien, Texturen und Katalog - beim Beenden aufrufen (z. B. aus _exit_tree der
## Hauptszene), sonst meldet Godot beim Beenden noch belegte Ressourcen aus den statischen Variablen.
static func release() -> void:
	clear_cache()
	_upgraded.clear()
	_original.clear()
	_tex_cache.clear()
	_catalog.clear()
	_by_id.clear()
	_index.clear()
	_hints = {}
	_hints_loaded = false


# ---------------------------------------------------------------------------------------------------------------
# Intern
# ---------------------------------------------------------------------------------------------------------------

## Pfad einer Datei im Objektordner: res:// (Lauf aus dem Projekt), sonst neben der exe (exportiertes Spiel: den
## Ordner assets/swars_objects neben die exe legen - er wird wegen .gdignore nicht ins pck gepackt).
static func _file(rel: String) -> String:
	var p := ROOT + rel
	if FileAccess.file_exists(p):
		return p
	var g := ProjectSettings.globalize_path(p)
	if FileAccess.file_exists(g):
		return g
	return OS.get_executable_path().get_base_dir().path_join("assets/swars_objects").path_join(rel)


static func _load_catalog() -> void:
	_catalog.clear()
	_by_id.clear()
	_index.clear()
	var path := _file("catalog.json")
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var data: Variant = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary:
		push_warning("swars_objects: %scatalog.json fehlt - tools/swars_objects_catalog.py ausführen" % ROOT)
		return
	var objects: Array = (data as Dictionary).get("objects", [])
	for o: Variant in objects:
		var e := o as Dictionary
		_apply_game_scale(e)
		var tags: Array[String] = []
		for t: Variant in e.get("tags", []):
			tags.append(String(t))
		e["tags"] = tags
		e["thumb"] = ROOT + "thumbs/%s.png" % String(e["id"])
		_catalog.append(e)
		_by_id[String(e["id"])] = e


## Katalogeintrag in den Spielmaßstab bringen (GAME_SCALE, siehe oben): size, collision (Mitte und Maße), elevation. Der Faktor
## steht danach als "game_scale" im Eintrag; "screen_rect" bleibt, er gilt im Objektraum des Modells (Shader).
static func _apply_game_scale(e: Dictionary) -> void:
	var k := 1.0 if GAME_SCALE_KEEP.has(String(e.get("category", ""))) else GAME_SCALE
	e["game_scale"] = k
	if is_equal_approx(k, 1.0):
		return
	var s: Variant = e.get("size")
	if s is Array:
		var scaled: Array = []
		for v: Variant in s:
			scaled.append(float(v) * k)
		e["size"] = scaled
	var boxes: Variant = e.get("collision")
	if boxes is Array:
		var out: Array = []
		for b: Variant in boxes:
			if b is Array:
				var nb: Array = []
				for v: Variant in b:
					nb.append(float(v) * k)
				out.append(nb)
		e["collision"] = out
	if e.has("elevation"):
		e["elevation"] = float(e["elevation"]) * k


## Suchindex: je Eintrag die Stammformen der vier Felder als ein String mit Leerzeichen davor und dahinter.
## tools/swars_objects_catalog.py rechnet ihn vor ("search", gleiche Regeln wie _fold/_stem); fehlt er, wird er
## hier gebaut (~250 ms).
static func _build_index() -> void:
	_index.clear()
	for e: Dictionary in _catalog:
		var pre: Variant = e.get("search")
		if pre is Array and (pre as Array).size() == 4:
			_index.append(pre)
			continue
		var names := "%s %s" % [e.get("name_en", ""), e.get("name_de", "")]
		var tags: Array[String] = e.get("tags", [] as Array[String])
		var descr := "%s %s" % [e.get("description_en", ""), e.get("description_de", "")]
		var rest := "%s %s %s" % [e.get("category", ""), e.get("id", ""), e.get("type", "")]
		_index.append([_stem_text(names), _stem_text(" ".join(tags)), _stem_text(descr), _stem_text(rest)])


## Kleinschreibung, Umlaute gefaltet (ä/ae -> a, ö/oe -> o, ü/ue -> u, ß -> ss), nur Buchstaben und Ziffern.
static func _fold(text: String) -> String:
	var t := text.to_lower()
	for pair: Array in [["ä", "a"], ["ö", "o"], ["ü", "u"], ["ß", "ss"], ["ae", "a"], ["oe", "o"], ["ue", "u"],
			["é", "e"], ["è", "e"], ["á", "a"], ["à", "a"], ["ó", "o"], ["í", "i"]]:
		t = t.replace(String(pair[0]), String(pair[1]))
	if _non_word == null:
		_non_word = RegEx.create_from_string("[^a-z0-9]+")
	return _non_word.sub(t, " ", true)


static func _stem(word: String) -> String:
	for suf: String in SUFFIXES:
		if word.length() - suf.length() >= 3 and word.ends_with(suf):
			return word.substr(0, word.length() - suf.length())
	return word


## " stamm stamm ... " (führendes und abschließendes Leerzeichen für die Wortgrenzen-Suche)
static func _stem_text(text: String) -> String:
	var out := PackedStringArray()
	for w in _fold(text).split(" ", false):
		out.append(_stem(w))
	return " " + " ".join(out) + " "


static func _query_words(query: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in _fold(query).split(" ", false):
		if w in STOP_WORDS:
			continue
		out.append(_stem(w))
	return out


## 1 = ganzes Wort, 0,8 = Wortanfang ("kug" -> "kugel"), 0,5 = Teil eines zusammengesetzten Worts ("kuppel" in
## "glaskuppel", ab 4 Buchstaben), 0 = nicht gefunden.
static func _match_field(word: String, field: String) -> float:
	if field.contains(" " + word + " "):
		return 1.0
	if field.contains(" " + word):
		return 0.8
	if word.length() >= 4 and field.contains(word):
		return 0.5
	return 0.0


static func _scene(id: String) -> Node3D:
	if _scenes.has(id):
		return _scenes[id]
	if entry(id).is_empty():
		push_warning("swars_objects: unbekannte id '%s'" % id)
		return null
	var path := _file("models/%s.glb" % id)
	if not FileAccess.file_exists(path):
		push_warning("swars_objects: %s fehlt - tools/swars_objects_scan.py ausführen" % path)
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_warning("swars_objects: %s nicht lesbar (%s)" % [path, error_string(err)])
		return null
	# Detailstufen (mesh_lod.gd): GLTFDocument rechnet keine – anders als der Godot-Import. Einmal je Vorlage.
	MeshLod.importer_lods(state)
	var scene := doc.generate_scene(state) as Node3D
	if scene == null:
		return null
	# Dreiecke für Kollision und Laufflächen JETZT ziehen, solange die CPU-Daten des GLTFState leben (danach nur
	# noch über die Grafikkarte zu haben). < 0,2 ms je Form.
	_extract_faces(id, state)
	# SPIELMASSSTAB (GAME_SCALE): die Knoten UNTER der Vorlage vergrößern – die Wurzel jeder Kopie trägt später den Maßstab der
	# Aufstellung (city_edits: node.scale = Mission), der darf diesen hier nicht überschreiben. _copy übernimmt die Transformation.
	var k := game_scale(id)
	if not is_equal_approx(k, 1.0):
		var grow := Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO)
		for child: Node in scene.get_children():
			if child is Node3D:
				(child as Node3D).transform = grow * (child as Node3D).transform
	# Materialien der glb (swmap_<klasse>) gegen die gemeinsamen Shader tauschen - direkt am Mesh, damit jede Kopie
	# ohne eigene Overrides dieselben Materialien teilt. Die Klassen merkt sich jede MeshInstance3D für den
	# Originallook.
	var screen_rect: Array = []
	var sr: Variant = entry(id).get("screen_rect")
	if sr is Array:
		screen_rect = sr
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		var classes := PackedStringArray()
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			var cls := "body"
			if m != null and m.resource_name.begins_with("swmap_"):
				cls = m.resource_name.substr(6)
			classes.append(cls)
			mesh.surface_set_material(s, _material(cls, true))
		mi.set_meta("swo_classes", classes)
		if classes.has("screen") and screen_rect.size() == 4:
			# Billboards: Lage des Bildschirms für die Werbung im Shader (Instanz-Parameter, kein eigenes Material) –
			# als Meta an der Vorlage, _copy setzt ihn an jeder Kopie
			mi.set_meta("swo_screen_rect", Vector4(float(screen_rect[0]), float(screen_rect[1]),
					float(screen_rect[2]), float(screen_rect[3])))
	_scenes[id] = scene
	return scene


## Kopie der Vorlage OHNE Node.duplicate(): duplicate() fragt je MeshInstance3D get_property_list() ab, und das
## ruft RenderingServer.instance_geometry_get_shader_parameter_list – der gleicht SYNCHRON alle noch nicht
## gezeichneten Instanzen der Welt ab. Direkt nach dem Stadtbau (zehntausende frische Instanzen, noch kein Bild
## gezeichnet) hing das Minuten und fraß bis 28 GB RAM (gemessen 2026-09-27: Editor und Spielstart mit einem
## Original-Objekt in der Mission; vor dem Stadtbau dieselbe Kopie in Millisekunden). Die glb-Szenen bestehen nur
## aus Node3D und MeshInstance3D – beide werden hier von Hand nachgebaut (Mesh und Materialien geteilt).
static func _copy(src: Node) -> Node:
	var copy: Node3D
	if src is MeshInstance3D:
		var from := src as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.mesh = from.mesh
		mi.cast_shadow = from.cast_shadow
		if from.has_meta("swo_screen_rect"):
			mi.set_instance_shader_parameter("swo_screen_rect", from.get_meta("swo_screen_rect"))
		copy = mi
	elif src is Node3D:
		copy = Node3D.new()
	else:
		return null
	copy.name = src.name
	copy.transform = (src as Node3D).transform
	copy.visible = (src as Node3D).visible
	for key: StringName in src.get_meta_list():
		copy.set_meta(key, src.get_meta(key))
	for child: Node in src.get_children():
		var c := _copy(child)
		if c != null:
			copy.add_child(c)
	return copy


## Dreiecke und Normalen-y aller Meshes der glb (Knotentransformationen entlang der Elternkette), in den
## Objektraum der Kopie (generate_scene legt die glTF-Wurzeln unter eine Wurzel ohne Transformation).
static func _extract_faces(id: String, state: GLTFState) -> void:
	var nodes := state.get_nodes()
	var meshes := state.get_meshes()
	var out := PackedVector3Array()
	var ny := PackedFloat32Array()
	var missing := false
	var grow := Transform3D(Basis.from_scale(Vector3.ONE * game_scale(id)), Vector3.ZERO)   # Spielmaßstab wie das Modell
	for gi in nodes.size():
		var gn: GLTFNode = nodes[gi]
		if gn == null or gn.mesh < 0 or gn.mesh >= meshes.size():
			continue
		var xf := gn.xform
		var parent := gn.parent
		var depth := 0
		while parent >= 0 and parent < nodes.size() and depth < 64:
			var pn: GLTFNode = nodes[parent]
			xf = pn.xform * xf
			parent = pn.parent
			depth += 1
		xf = grow * xf
		var gm: GLTFMesh = meshes[gn.mesh]
		var im: ImporterMesh = gm.mesh as ImporterMesh if gm != null else null
		if im == null:
			continue
		for s in im.get_surface_count():
			if im.get_surface_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := im.get_surface_arrays(s)
			if arrays.size() < Mesh.ARRAY_MAX or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals := PackedVector3Array()
			if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				normals = arrays[Mesh.ARRAY_NORMAL]
			var with_normals := normals.size() == verts.size()
			var idx := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
				idx = arrays[Mesh.ARRAY_INDEX]
			var indexed := not idx.is_empty()
			var count := idx.size() if indexed else verts.size()
			for k in range(0, count - 2, 3):
				var i0 := idx[k] if indexed else k
				var i1 := idx[k + 1] if indexed else k + 1
				var i2 := idx[k + 2] if indexed else k + 2
				out.append(xf * verts[i0])
				out.append(xf * verts[i1])
				out.append(xf * verts[i2])
				var sum := Vector3.ZERO
				if with_normals:
					sum = xf.basis * (normals[i0] + normals[i1] + normals[i2])
				if sum.length_squared() > 1e-12:
					ny.append(sum.normalized().y)
				else:
					ny.append(NAN)
					missing = true
	if missing:
		# Ohne Normalen: Umlaufsinn aus dem Vorzeichen des Volumens (geschlossene Form), bei offenen Formen WINDING
		var volume := 0.0
		var box := AABB(out[0], Vector3.ZERO) if not out.is_empty() else AABB()
		for i in out.size():
			box = box.expand(out[i])
		for t in ny.size():
			volume += out[3 * t].dot(out[3 * t + 1].cross(out[3 * t + 2])) / 6.0
		var wind := WINDING if absf(volume) <= 0.01 * box.size.x * box.size.y * box.size.z else signf(volume)
		for t in ny.size():
			if not is_nan(ny[t]):
				continue
			var n := (out[3 * t + 1] - out[3 * t]).cross(out[3 * t + 2] - out[3 * t])
			ny[t] = n.normalized().y * wind if n.length_squared() > 1e-12 else 0.0
	_faces[id] = out
	_face_ny[id] = ny


## Original-Lauffläche aus physics_hints.json ("walk": x, y, z je Ecke, 3 Ecken je Dreieck), leer ohne Hinweis.
static func _walk(id: String) -> PackedVector3Array:
	if _walks.has(id):
		return _walks[id]
	var out := PackedVector3Array()
	var w: Variant = hint(id).get("walk")
	if w is Array:
		var a: Array = w
		var n := (a.size() / 9) * 9
		var k := game_scale(id)   # Original-Laufflächen im Objektraum des Originals -> Spielmaßstab
		for i in range(0, n, 3):
			out.append(Vector3(float(a[i]), float(a[i + 1]), float(a[i + 2])) * k)
	_walks[id] = out
	return out


## Dreiecksform je id und Art ("mesh" = Modell, "solid", "deck"), gemeinsam für alle Aufstellungen (der Maßstab
## sitzt an der Wurzel). Beidseitig: 65 Zäune haben keine Dicke, und Original-Laufflächen haben keinen
## verlässlichen Umlaufsinn. null, wenn es keine Dreiecke gibt.
static func _trimesh(id: String, kind: String) -> ConcavePolygonShape3D:
	var key := id + "|" + kind
	if _trimeshes.has(key):
		return _trimeshes[key]
	var tris: PackedVector3Array
	match kind:
		"solid":
			tris = solid_faces(id)
		"deck":
			tris = deck_faces(id)
		_:
			tris = faces(id)
	var shape: ConcavePolygonShape3D = null
	if tris.size() >= 3:
		shape = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(tris)
	_trimeshes[key] = shape
	return shape


static func _trimesh_body(body_name: String, id: String, shape: ConcavePolygonShape3D, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("swars_object", id)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body


## StaticBody3D "Collision" aus den Katalog-Quadern (der alte, einzige Weg – der Editor nimmt ihn weiter).
static func _add_box_body(root: Node3D, id: String) -> void:
	var shapes := _collision(id)
	if shapes.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.set_meta("swars_object", id)
	for pair: Array in shapes:
		var cs := CollisionShape3D.new()
		cs.shape = pair[0] as BoxShape3D
		cs.position = pair[1] as Vector3
		body.add_child(cs)
	root.add_child(body)


## Quader des losen Körpers je id und Maßstab (Mindestmaß 0,1 m, sonst rutscht er durch dünne Böden)
static func _loose_shape(id: String, s: float, size: Vector3) -> BoxShape3D:
	var key := "%s|%.3f" % [id, s]
	if _loose_shapes.has(key):
		return _loose_shapes[key]
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(size.x, 0.1), maxf(size.y, 0.1), maxf(size.z, 0.1))
	_loose_shapes[key] = box
	return box


static func _collision(id: String) -> Array:
	if _shapes.has(id):
		return _shapes[id]
	var out: Array = []
	for b: Variant in entry(id).get("collision", []):
		var a := b as Array
		if a.size() < 6:
			continue
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(float(a[3]), 0.05), maxf(float(a[4]), 0.05), maxf(float(a[5]), 0.05))
		out.append([box, Vector3(float(a[0]), float(a[1]), float(a[2]))])
	_shapes[id] = out
	return out


static func _texture(rel: String, mipmaps: bool) -> Texture2D:
	var path := _file(rel)
	var img: Image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if img == null or img.is_empty():
		push_warning("swars_objects: Textur %s fehlt - tools/swars_objects_atlas.py ausführen" % rel)
		return null
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _shared_textures() -> Dictionary:
	if _tex_cache.is_empty():
		_tex_cache["atlas"] = _texture("atlas/swmap_atlas.png", true)
		_tex_cache["atlas2x"] = _texture("atlas/swo_atlas_2x.png", true)
		_tex_cache["ids"] = _texture("atlas/material_ids.png", false)
		_tex_cache["windows"] = _texture("atlas/swo_windows.png", false)
		_tex_cache["winsize"] = _texture("atlas/swo_winsize.png", false)
	return _tex_cache


static func _material(cls: String, upgraded: bool) -> Material:
	var cache := _upgraded if upgraded else _original
	if cache.has(cls):
		return cache[cls]
	if not CLASSES.has(cls):
		return _material("body", upgraded)
	var spec: Array = CLASSES[cls]
	var shared := _shared_textures()
	var mat: Material
	if upgraded:
		var sm := ShaderMaterial.new()
		match String(spec[0]):
			"cutout":
				sm.shader = SHADER_CUTOUT
			"glass":
				sm.shader = SHADER_GLASS
			_:
				sm.shader = SHADER_OPAQUE
		if String(spec[0]) != "glass":
			sm.set_shader_parameter("swo_class", int(spec[1]))
		sm.set_shader_parameter("swo_atlas", shared["atlas2x"])
		sm.set_shader_parameter("swo_ids", shared["ids"])
		sm.set_shader_parameter("swo_windows", shared["windows"])
		sm.set_shader_parameter("swo_winsize", shared["winsize"])
		sm.set_shader_parameter("night", _night)
		sm.resource_name = "swo_" + cls
		mat = sm
	else:
		# Originallook: Atlas mit Nearest, Klassen wie im Konverter (Licht, glänzend, selbstleuchtend, Loch, Glas)
		var st := StandardMaterial3D.new()
		st.albedo_texture = shared["atlas"]
		st.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		st.roughness = 0.8
		match cls:
			"shiny":
				st.metallic = 0.3
				st.roughness = 0.3
			"unlit", "blink", "screen":
				st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			"cutout":
				st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				st.alpha_scissor_threshold = 0.5
			"unlit_cutout":
				st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				st.alpha_scissor_threshold = 0.5
			"glass":
				st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				st.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
				st.roughness = 0.2
		st.resource_name = "swo_orig_" + cls
		mat = st
	cache[cls] = mat
	return mat
