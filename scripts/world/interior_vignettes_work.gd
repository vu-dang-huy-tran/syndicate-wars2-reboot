extends RefCounted
## interior_vignettes_work.gd – THEMENKATALOG der Arbeitswelten (Büro, Labor, Serverhalle, Lager).
##
## Warum es diese Datei gibt: Eine 2800-m²-Büroetage war EIN Raster aus demselben Viererblock, ein Labor EIN
## Raster aus derselben Arbeitsbank ("so viele tische? ... lieblos ... mehr varianz"). Die Kamera schaut aus
## 12-70 m unter 50° herab, mit halber Renderauflösung und 40 Farben: Von dort liest man FARBFLÄCHEN auf dem
## Boden, SILHOUETTEN verschiedener Höhe, LEUCHTAKZENTE, LEERRAUM und ASYMMETRIE – und man sieht sofort, wenn
## ein Objekt in einer Ausrichtung über die ganze Halle kopiert wurde. Deshalb teilt interior_zones.gd eine
## große Zelle in Zonen, und jede Zone bekommt von hier EIN Thema: eine kleine entworfene Szene mit eigener
## Silhouette, eigener Farbe und eigenem Grundriss. Schreibtische kommen in vielen Formen vor (Pinwheel um
## eine Pflanzinsel, Stehpulte im Ring, Händlerplätze im Keil ...), aber nur in einigen Themen.
##
## VERTRAG (siehe interior_zones.gd): THEMES je Nutzung und furnish(f, zone, key). f ist die Floor-Instanz aus
## interior_kit.gd, hier UNTYPISIERT – diese Datei darf interior_kit.gd nicht laden (zyklische preloads).
##
## Wie eine Szene entsteht: Lay (unten) legt ein Koordinatenkreuz in die Zone (u entlang, v zur "Rückseite" der
## Szene, gewürfelte Ausrichtung und Spiegelung) und holt jeden Stellplatz über f.raster() – die Sperrflächen
## (Aufzug, Türvorplatz, fremde Möbel) prüft also weiter die Etage, nie diese Datei. Streumöbel (Pflanzen,
## Tonnen, Karren) kommen über f.at_wall()/f.island() mit der Zone als Zelle. Bodenflächen (Teppiche,
## Warnfelder, Leuchtbahnen) sind Hüllenteile (f.add) – als put()-Stück wären sie ab 1 m² ein Kollisionsquader.
##
## HOLOGRAMME: materials.hologram/projection/holo erzeugen bei JEDEM Aufruf ein neues ShaderMaterial. Jedes
## Thema benutzt deshalb höchstens EINE Holo-Sorte, und die liegt je Etage nur einmal vor (siehe _holo): Zwei
## Zonen mit demselben Thema teilen sich das Material, der Renderer fasst ihre Holo-Meshes zusammen.
##
## OBERKANTE: Alle Holo-Meshes gehen als "ghost" an f.put (siehe _holo_put) – sie hängen am Stück und fallen
## mit ihm, heben aber seine Oberkante nicht. combat/props.gd baut Kollisionsquader und Trefferzylinder bis
## "top"; ein Holo-Anruf in 4 m Höhe stünde sonst als unsichtbare Wand in der Etage darüber, und ein
## Lichtkegel finge Kugeln ab. Aus demselben Grund bleibt alles FESTE unter 2,9 m: Die Etage ist 3 m hoch
## (Config.FLOOR_HEIGHT) – ein 3,6-m-Hochregal oder ein Doppelstock aus Containern ragte dem Stockwerk
## darüber durch den Fußboden.

const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")

## Themen je Nutzung. weight = Häufigkeit, min_side = kleinste Zonenseite, ab der die Szene noch als Szene
## lesbar ist, max_share = höchstens dieser Anteil der Etagenfläche (Blickfänge wie der Monolith bleiben
## selten, Arbeitsflächen dürfen sich wiederholen), accent = Farbe für Bodenfleck und Kante der Zone.
const THEMES := {
	"office": [
		{"key": "office_pods", "weight": 1.4, "min_side": 5.0, "max_share": 0.3, "accent": "plant"},
		{"key": "office_hotdesk", "weight": 1.2, "min_side": 4.0, "max_share": 0.25, "accent": "warm"},
		{"key": "office_holoring", "weight": 1.0, "min_side": 5.5, "max_share": 0.2, "accent": "neon"},
		{"key": "office_glassbox", "weight": 1.1, "min_side": 5.0, "max_share": 0.2, "accent": "glass"},
		{"key": "office_exec", "weight": 0.7, "min_side": 6.0, "max_share": 0.12, "accent": "rug"},
		{"key": "office_lounge", "weight": 1.1, "min_side": 5.0, "max_share": 0.2, "accent": "fabric"},
		{"key": "office_cafe", "weight": 0.9, "min_side": 6.0, "max_share": 0.18, "accent": "warm"},
		{"key": "office_print", "weight": 0.7, "min_side": 4.0, "max_share": 0.1, "accent": "led_amber"},
		{"key": "office_booths", "weight": 0.9, "min_side": 4.0, "max_share": 0.15, "accent": "led_green"},
		{"key": "office_trading", "weight": 0.9, "min_side": 6.5, "max_share": 0.25, "accent": "led_green"},
		{"key": "office_archive", "weight": 0.7, "min_side": 4.5, "max_share": 0.12, "accent": "goods_b"},
		{"key": "office_nap", "weight": 0.6, "min_side": 5.5, "max_share": 0.1, "accent": "velvet"},
		{"key": "office_vr", "weight": 0.7, "min_side": 5.5, "max_share": 0.12, "accent": "neon"},
	],
	"lab": [
		{"key": "lab_wet", "weight": 1.3, "min_side": 4.5, "max_share": 0.3, "accent": "pale"},
		{"key": "lab_tanks", "weight": 1.2, "min_side": 4.5, "max_share": 0.25, "accent": "tank"},
		{"key": "lab_cleanroom", "weight": 0.9, "min_side": 5.5, "max_share": 0.15, "accent": "cold"},
		{"key": "lab_fume", "weight": 1.0, "min_side": 4.5, "max_share": 0.2, "accent": "goods_c"},
		{"key": "lab_centrifuge", "weight": 0.9, "min_side": 6.0, "max_share": 0.15, "accent": "slit"},
		{"key": "lab_cryo", "weight": 0.9, "min_side": 5.0, "max_share": 0.18, "accent": "fridge"},
		{"key": "lab_robot", "weight": 0.9, "min_side": 6.0, "max_share": 0.15, "accent": "led_amber"},
		{"key": "lab_molecule", "weight": 0.8, "min_side": 6.0, "max_share": 0.12, "accent": "neon"},
		{"key": "lab_grow", "weight": 1.0, "min_side": 4.5, "max_share": 0.2, "accent": "plant"},
		{"key": "lab_dissect", "weight": 0.7, "min_side": 6.0, "max_share": 0.12, "accent": "white"},
	],
	"server": [
		{"key": "srv_aisle", "weight": 1.5, "min_side": 5.0, "max_share": 0.4, "accent": "slit"},
		{"key": "srv_monolith", "weight": 0.7, "min_side": 7.0, "max_share": 0.12, "accent": "neon"},
		{"key": "srv_cables", "weight": 0.9, "min_side": 6.0, "max_share": 0.2, "accent": "velvet"},
		{"key": "srv_ops", "weight": 0.8, "min_side": 6.0, "max_share": 0.15, "accent": "cold"},
		{"key": "srv_cooling", "weight": 0.9, "min_side": 5.0, "max_share": 0.2, "accent": "goods_b"},
		{"key": "srv_tape", "weight": 0.8, "min_side": 5.0, "max_share": 0.18, "accent": "cold"},
		{"key": "srv_ups", "weight": 0.9, "min_side": 5.0, "max_share": 0.2, "accent": "led_amber"},
		{"key": "srv_quantum", "weight": 0.6, "min_side": 6.5, "max_share": 0.1, "accent": "velvet"},
		{"key": "srv_crypto", "weight": 0.7, "min_side": 4.5, "max_share": 0.15, "accent": "fabric"},
	],
	"storage": [
		{"key": "sto_highbay", "weight": 1.4, "min_side": 5.0, "max_share": 0.35, "accent": "led_amber"},
		{"key": "sto_pallets", "weight": 1.3, "min_side": 5.0, "max_share": 0.3, "accent": "goods_c"},
		{"key": "sto_cages", "weight": 0.9, "min_side": 5.0, "max_share": 0.2, "accent": "metal"},
		{"key": "sto_conveyor", "weight": 1.0, "min_side": 6.0, "max_share": 0.2, "accent": "slit"},
		{"key": "sto_containers", "weight": 1.0, "min_side": 7.0, "max_share": 0.25, "accent": "goods_a"},
		{"key": "sto_hazmat", "weight": 0.7, "min_side": 5.0, "max_share": 0.12, "accent": "goods_c"},
		{"key": "sto_drones", "weight": 0.8, "min_side": 5.5, "max_share": 0.15, "accent": "slit"},
		{"key": "sto_market", "weight": 0.6, "min_side": 5.0, "max_share": 0.1, "accent": "fabric"},
	],
	## KELLERLAGER (siehe KELLER am Dateiende): kein eigener Nutzungsschlüssel – interior_kit fragt mit "cellar" nach, wenn eine
	## Kellerebene die Nutzung "storage" hat. Handschrift ist der Heizraum; dazu Lagerthemen, die unter der Erde passen.
	"cellar": [
		{"key": "cel_plant", "weight": 1.4, "min_side": 4.5, "max_share": 0.3, "accent": "led_amber"},
		{"key": "cel_generator", "weight": 1.1, "min_side": 4.0, "max_share": 0.25, "accent": "goods_c"},
		{"key": "cel_tanks", "weight": 1.1, "min_side": 3.5, "max_share": 0.3, "accent": "slit"},
		{"key": "sto_pallets", "weight": 1.0, "min_side": 5.0, "max_share": 0.3, "accent": "goods_c"},
		{"key": "sto_cages", "weight": 0.8, "min_side": 5.0, "max_share": 0.2, "accent": "metal"},
		{"key": "sto_highbay", "weight": 0.7, "min_side": 5.0, "max_share": 0.25, "accent": "led_amber"},
		{"key": "sto_hazmat", "weight": 0.6, "min_side": 5.0, "max_share": 0.12, "accent": "goods_c"},
	],
}

## KOMPAKTE THEMEN: Blickfänge, die nicht mit der Zone wachsen (eine Glasbox bleibt eine Glasbox). Ist die Zone
## in einer Richtung um mehr als Gang + Füllstreifen größer als dieser Wert, behält das Thema nur ein Stück
## dieser Länge an einem gewürfelten Ende, und der Rest wird – hinter einem freien Gang – mit einem wachsenden
## Thema derselben Nutzung gefüllt. Sonst stünde der Monolith allein auf 250 m².
const COMPACT := {
	"office_glassbox": 8.5, "office_exec": 9.5, "office_lounge": 9.5, "office_print": 8.0, "office_nap": 9.0,
	"office_holoring": 9.0, "office_vr": 11.0, "office_archive": 10.5, "office_booths": 9.5, "office_trading": 12.5,
	"lab_cleanroom": 9.0, "lab_robot": 9.0, "lab_molecule": 9.0, "lab_dissect": 9.5, "lab_centrifuge": 9.5, "lab_cryo": 11.0,
	"srv_monolith": 11.0, "srv_quantum": 8.5, "srv_tape": 9.5, "srv_cooling": 11.0, "srv_ops": 12.0,
	"sto_conveyor": 11.0, "sto_hazmat": 9.0, "sto_market": 12.0,
	"cel_plant": 11.0, "cel_generator": 11.5,
}
## Füllthemen je Nutzung: [Schlüssel, kleinste Streifenbreite]. Nur Themen, die mit der Fläche WACHSEN (der
## Streifen wird nicht noch einmal geteilt). Das Kernthema darf seine eine Holo-Sorte anlegen, der Füllstreifen
## legt NIE eine zweite an (höchstens ein neues ShaderMaterial je Aufruf): Als Füllung zeigt ein Thema sein
## Hologramm nur, wenn die Etage die Sorte schon hat (siehe _holo_shared).
const FILLERS := {
	"office": [["office_hotdesk", 3.4], ["office_pods", 5.4]],
	"lab": [["lab_wet", 3.4], ["lab_grow", 3.4], ["lab_fume", 4.4]],
	"srv": [["srv_aisle", 4.4], ["srv_ups", 3.4], ["srv_crypto", 4.0]],
	"sto": [["sto_pallets", 3.0], ["sto_highbay", 4.0]],
	"cel": [["cel_tanks", 3.4], ["sto_pallets", 3.0]],
}
const SPLIT_AISLE := 1.2
const FILLER_MIN := 3.4

## HINDERNISSE IN DER ZONE: Jede Szene setzt ihre Stücke an FESTE Stellen ihres Koordinatenkreuzes. Steht dort
## der Aufzug, ein Holo-Feature des Planers oder der Türvorplatz, fiele das Hauptstück ersatzlos aus – gemessen
## auf 15 x 20 und 20 x 26 m: Pods ohne einen einzigen Tisch (7 Meshes auf 103 m², der Aufzug stand auf der
## Pflanzinsel), ein Nasslabor ohne Bank, ein Drohnenport ohne Platz. Deshalb legt furnish() die Szene in das
## größte Rechteck der Zone, das frei von solchen Sperrflächen ist (_clear_area). Kleinere Sperrflächen
## (Brüstungen und Tröge am Zonenrand, unter OBSTACLE_MIN) umgeht wie bisher jeder Stellplatz selbst.
const OBSTACLE_MIN := 1.0          # kleinste Kante einer Sperrfläche, der die ganze Szene ausweicht
## Dem Aufzug (3,8 m mit Luft) weicht die Szene IMMER aus. Einer kleineren Sperrfläche (Holo-Feature bis
## 2,6 x 3,0 m, Leitstand) nur, wenn ihr danach noch OBSTACLE_KEEP der Fläche bleibt: Steht die Holo-Säule
## mitten in einer 5,5-m-Zone, bliebe sonst ein 2-m-Streifen – dann lieber das Reinraumzelt um die Säule herum.
const OBSTACLE_BIG := 3.5
const OBSTACLE_KEEP := 0.65
const OBSTACLE_AIR := 0.3          # Luft um das Hindernis
const OBSTACLE_GRAZE := 0.5        # ragt es weniger tief in die Zone, bleibt die Szene, wo sie ist
const REST_MIN := 1.6              # schmalere Reststreifen bleiben leer (Leerraum ist auch Gestaltung)
## NACHFÜLLEN: Bleibt eine Zone nach ihrer Szene unter REFILL_DENSITY Meshes je m² (ein Hindernis mitten in
## der Szene, dem kein Ausweichen half – die Stellplätze einer Szene sind fest), streut _scatter Möbel der
## Nutzung über f.island() in die Lücken. Gemessen vor dem Nachfüllen: ein Drohnenport mit null Plätzen neben
## einer Holo-Säule, ein Nasslabor mit drei Meshes. Gibt der Planer der Zone kein Budget mehr, bleibt sie leer.
const REFILL_DENSITY := 0.3

## Bodenflächen liegen ÜBER dem Zonenfleck des Zoners (der liegt knapp über FLOOR_TOP 0,03), sonst flimmern
## zwei Ebenen in derselben Höhe. DECAL_TOP ist die zweite Lage (Innenfeld auf einem Rahmen).
const DECAL_Y := 0.07
const DECAL_TOP := 0.085

## Zusatzfarben, die die Palette der Etage nicht hat. Wenige, kräftige Töne: Mit 40 Farben im Endbild lohnt
## nur, was sich vom Boden und vom Nachbarthema klar absetzt.
const TEAL := Color(0.1, 0.46, 0.5)
const ORANGE := Color(0.88, 0.42, 0.1)
const YELLOW := Color(0.88, 0.72, 0.12)
const VIOLET := Color(0.36, 0.2, 0.62)
const MOSS := Color(0.24, 0.36, 0.22)
const NAVY := Color(0.12, 0.17, 0.32)
const RUST := Color(0.5, 0.26, 0.16)
const INK := Color(0.07, 0.07, 0.1)
const GOLD := Color(0.8, 0.6, 0.22)
const GLOW_PINK := Color(1.0, 0.12, 0.7)
const GLOW_CYAN := Color(0.0, 0.85, 1.0)
const GLOW_GREEN := Color(0.2, 1.0, 0.45)
const GLOW_AMBER := Color(1.0, 0.55, 0.1)
const GLOW_RED := Color(1.0, 0.14, 0.1)
const GLOW_VIOLET := Color(0.6, 0.32, 1.0)
const GLOW_ICE := Color(0.55, 0.82, 1.0)

## Gemeinsame Maße. Alles FEST: MeshFactory legt je Maß ein Mesh an, gleiche Teile landen in einem Draw Call.
const SEAT := Vector3(0.45, 0.5, 0.45)
const SEAT_BACK := Vector3(0.42, 0.5, 0.08)
const SEAT_BACK_X := Vector3(0.08, 0.5, 0.42)
const MONITOR := Vector3(0.5, 0.35, 0.04)
const MONITOR_X := Vector3(0.04, 0.35, 0.5)
const KEYBOARD := Vector3(0.4, 0.03, 0.15)
const DESK := Vector3(1.6, 0.75, 0.8)
const SOFA := Vector3(2.0, 0.45, 0.8)
const SOFA_BACK := Vector3(2.0, 0.4, 0.2)
const CUSHION := Vector3(0.45, 0.14, 0.45)
const LOW_TABLE := Vector3(1.0, 0.35, 0.6)
const SCREEN_L := Vector3(1.8, 1.0, 0.06)
const TILE := Vector3(0.9, 0.55, 0.05)           # Kachel einer Monitorwand
const CRATE_L := Vector3(1.0, 0.8, 0.8)
const CRATE_M := Vector3(0.9, 0.6, 0.7)
const CRATE_S := Vector3(0.6, 0.45, 0.6)
const PALLET := Vector3(1.2, 0.15, 0.8)
const PARCEL := Vector3(0.4, 0.3, 0.4)
const LED := Vector3(0.2, 0.2, 0.04)             # Statuslicht: 20 cm, darunter löst die halbe Auflösung nichts auf
const CABINET := Vector3(0.9, 1.9, 0.6)


# ==============================================================================
#  EINSTIEG
# ==============================================================================

## Richtet EINE Zone mit dem Thema key ein. Unbekannte Schlüssel (Stub-Themen, Tippfehler des Aufrufers)
## bekommen die Pflanzgruppe – eine leere Zone wäre ein Loch im Grundriss.
static func furnish(f, zone: Rect2, key: String) -> void:
	var before: int = f.meshes
	var rests: Array[Rect2] = []
	var core := _clear_area(f, zone, rests)
	# Hat das Hindernis der Szene so viel genommen, dass sie nicht mehr passt (der Planer hat das Thema für
	# die GANZE Zone gewählt), übernimmt ein wachsendes Thema derselben Nutzung – oder Streumöbel.
	if core != zone and minf(core.size.x, core.size.y) < _min_side(key) - 1.0:
		_fill(f, core, key, true)
		for rest in rests:
			_fill(f, rest, key)
		_refill(f, zone, key, before)
		return
	var limit: float = COMPACT.get(key, 0.0)
	if limit > 0.0:
		for axis in 2:
			var size: float = core.size[axis]
			if size < limit + SPLIT_AISLE + FILLER_MIN:
				continue
			var core_first: bool = f.rng.randf() < 0.5
			rests.append(_cut(core, axis, limit + SPLIT_AISLE if core_first else 0.0, size - limit - SPLIT_AISLE))
			core = _cut(core, axis, 0.0 if core_first else size - limit, limit)
	# Erst der Blickfang, dann die Füllstreifen: Der Zoner gibt jeder Zone nur ihren Anteil am Etagenbudget –
	# wird es knapp, soll ein Stück Füllung fehlen und nicht der Monolith.
	_scene(f, core, key)
	for rest in rests:
		_fill(f, rest, key)
	_refill(f, zone, key, before)


## Siehe REFILL_DENSITY. before = f.meshes vor der Szene.
static func _refill(f, zone: Rect2, key: String, before: int) -> void:
	var placed: int = int(f.meshes) - before
	var want := int(zone.get_area() * REFILL_DENSITY)
	if placed >= want:
		return
	_scatter(f, zone, key.get_slice("_", 0), clampi((want - placed) / 3, 1, 8))


## Größtes Rechteck der Zone ohne große Sperrfläche (siehe OBSTACLE_MIN). Gierig, Hindernis für Hindernis: Von
## den vier Teilen links, rechts, vor und hinter dem Hindernis bleibt der beste (Fläche; Streifen unter 4 m
## zählen nur zu einem Drittel, in ihnen hat kaum eine Szene Platz). Was hinter und neben dem Hindernis frei
## bleibt, kommt nach rests und wird wie ein Reststreifen gefüllt (Füllthema oder Streumöbel). In einer Zone
## stehen selten mehr als zwei solche Hindernisse; die Schleife über alle Sperrflächen der Etage kostet bei
## 300 Einträgen unter 0,05 ms.
static func _clear_area(f, zone: Rect2, rests: Array[Rect2]) -> Rect2:
	var area := zone
	var blocked: Array = f.blocked
	for item: Rect2 in blocked:
		if minf(item.size.x, item.size.y) < OBSTACLE_MIN or not item.intersects(area):
			continue
		var hole := item.grow(OBSTACLE_AIR).intersection(area)
		if minf(hole.size.x, hole.size.y) < OBSTACLE_GRAZE:
			continue
		var best := Rect2()
		var best_score := 0.0
		var best_k := -1
		for k in 4:
			var part := area
			match k:
				0: part.size.x = hole.position.x - area.position.x
				1: part = Rect2(hole.end.x, area.position.y, area.end.x - hole.end.x, area.size.y)
				2: part.size.y = hole.position.y - area.position.y
				3: part = Rect2(area.position.x, hole.end.y, area.size.x, area.end.y - hole.end.y)
			if part.size.x < 0.1 or part.size.y < 0.1:
				continue
			var score := part.get_area() * (1.0 if minf(part.size.x, part.size.y) >= 4.0 else 0.33)
			if score > best_score:
				best = part
				best_score = score
				best_k = k
		if best_k < 0:
			continue    # die Sperrfläche deckt alles – nichts zu retten, die Stellplätze prüfen ohnehin selbst
		if minf(item.size.x, item.size.y) < OBSTACLE_BIG and best.get_area() < OBSTACLE_KEEP * area.get_area():
			continue
		# Reste: die Fläche HINTER dem Hindernis in voller Breite und die beiden Streifen NEBEN ihm (um einen
		# Gang von der Szene abgerückt).
		var parts: Array[Rect2] = []
		match best_k:
			0:
				parts.append(Rect2(hole.end.x, area.position.y, area.end.x - hole.end.x, area.size.y))
				parts.append(Rect2(hole.position.x + SPLIT_AISLE, area.position.y, hole.size.x - SPLIT_AISLE, hole.position.y - area.position.y))
				parts.append(Rect2(hole.position.x + SPLIT_AISLE, hole.end.y, hole.size.x - SPLIT_AISLE, area.end.y - hole.end.y))
			1:
				parts.append(Rect2(area.position.x, area.position.y, hole.position.x - area.position.x, area.size.y))
				parts.append(Rect2(hole.position.x, area.position.y, hole.size.x - SPLIT_AISLE, hole.position.y - area.position.y))
				parts.append(Rect2(hole.position.x, hole.end.y, hole.size.x - SPLIT_AISLE, area.end.y - hole.end.y))
			2:
				parts.append(Rect2(area.position.x, hole.end.y, area.size.x, area.end.y - hole.end.y))
				parts.append(Rect2(area.position.x, hole.position.y + SPLIT_AISLE, hole.position.x - area.position.x, hole.size.y - SPLIT_AISLE))
				parts.append(Rect2(hole.end.x, hole.position.y + SPLIT_AISLE, area.end.x - hole.end.x, hole.size.y - SPLIT_AISLE))
			3:
				parts.append(Rect2(area.position.x, area.position.y, area.size.x, hole.position.y - area.position.y))
				parts.append(Rect2(area.position.x, hole.position.y, hole.position.x - area.position.x, hole.size.y - SPLIT_AISLE))
				parts.append(Rect2(hole.end.x, hole.position.y, area.end.x - hole.end.x, hole.size.y - SPLIT_AISLE))
		for rest in parts:
			if rest.size.x >= REST_MIN and rest.size.y >= REST_MIN:
				rests.append(rest)
		area = best
	return area


## min_side des Themas aus THEMES (0, wenn unbekannt).
static func _min_side(key: String) -> float:
	for use_key: String in THEMES:
		for entry: Dictionary in THEMES[use_key]:
			if entry["key"] == key:
				return float(entry["min_side"])
	return 0.0


## Stück eines Rechtecks entlang einer Achse (0 = x, 1 = z): ab from, length lang.
static func _cut(rect: Rect2, axis: int, from: float, length: float) -> Rect2:
	if axis == 0:
		return Rect2(rect.position.x + from, rect.position.y, length, rect.size.y)
	return Rect2(rect.position.x, rect.position.y + from, rect.size.x, length)


## Reststreifen neben einem kompakten Thema oder neben einem Hindernis: ein gewürfeltes Füllthema derselben
## Nutzung, das in die Streifenbreite passt (nie das Kernthema selbst – außer allow_same: Dann ist rest die
## geschrumpfte Zone selbst, und ein wachsendes Kernthema darf sie weiter füllen), sonst Streumöbel der Nutzung.
static func _fill(f, rest: Rect2, core_key: String, allow_same := false) -> void:
	var use := core_key.get_slice("_", 0)
	var options: Array = []
	for entry: Array in FILLERS.get(use, []):
		if (allow_same or entry[0] != core_key) and float(entry[1]) <= minf(rest.size.x, rest.size.y):
			options.append(entry[0])
	if options.is_empty():
		_scatter(f, rest, use, clampi(int(rest.get_area() / 5.0), 2, 8))
	else:
		_scene(f, rest, _pick(f, options), true)


## filler = die Szene füllt den Reststreifen neben einem kompakten Thema (siehe _holo_shared).
static func _scene(f, zone: Rect2, key: String, filler := false) -> void:
	match key:
		"office_pods": _office_pods(f, zone, filler)
		"office_hotdesk": _office_hotdesk(f, zone)
		"office_holoring": _office_holoring(f, zone)
		"office_glassbox": _office_glassbox(f, zone)
		"office_exec": _office_exec(f, zone)
		"office_lounge": _office_lounge(f, zone)
		"office_cafe": _office_cafe(f, zone)
		"office_print": _office_print(f, zone)
		"office_booths": _office_booths(f, zone)
		"office_trading": _office_trading(f, zone)
		"office_archive": _office_archive(f, zone)
		"office_nap": _office_nap(f, zone)
		"office_vr": _office_vr(f, zone)
		"lab_wet": _lab_wet(f, zone, filler)
		"lab_tanks": _lab_tanks(f, zone)
		"lab_cleanroom": _lab_cleanroom(f, zone)
		"lab_fume": _lab_fume(f, zone)
		"lab_centrifuge": _lab_centrifuge(f, zone)
		"lab_cryo": _lab_cryo(f, zone)
		"lab_robot": _lab_robot(f, zone)
		"lab_molecule": _lab_molecule(f, zone)
		"lab_grow": _lab_grow(f, zone)
		"lab_dissect": _lab_dissect(f, zone)
		"srv_aisle": _srv_aisle(f, zone, filler)
		"srv_monolith": _srv_monolith(f, zone)
		"srv_cables": _srv_cables(f, zone)
		"srv_ops": _srv_ops(f, zone)
		"srv_cooling": _srv_cooling(f, zone)
		"srv_tape": _srv_tape(f, zone)
		"srv_ups": _srv_ups(f, zone, filler)
		"srv_quantum": _srv_quantum(f, zone)
		"srv_crypto": _srv_crypto(f, zone, filler)
		"sto_highbay": _sto_highbay(f, zone, filler)
		"sto_pallets": _sto_pallets(f, zone)
		"sto_cages": _sto_cages(f, zone)
		"sto_conveyor": _sto_conveyor(f, zone)
		"sto_containers": _sto_containers(f, zone)
		"sto_hazmat": _sto_hazmat(f, zone)
		"sto_drones": _sto_drones(f, zone)
		"sto_market": _sto_market(f, zone)
		"cel_plant": _cel_plant(f, zone)
		"cel_generator": _cel_generator(f, zone)
		"cel_tanks": _cel_tanks(f, zone, filler)
		_: _greenery(f, zone, 3)


# ==============================================================================
#  SZENENRAHMEN
# ==============================================================================

## Koordinatenkreuz einer Szene: u läuft entlang, v zeigt zur RÜCKSEITE der Szene (dort stehen Monitorwand,
## Automatenzeile, Abzüge), -v ist die offene Vorderseite. Ausrichtung und Spiegelung werden gewürfelt – so
## sieht dasselbe Thema in zwei Zonen nicht kopiert aus. Liegt eine Zonenseite an einer echten Wand, zeigt
## die Rückseite dorthin: Eine Monitorwand mit dem Rücken zum Gang stünde sonst frei im Raum.
class Lay:
	var f                  # Floor aus interior_kit.gd (untypisiert, siehe Dateikopf)
	var zone: Rect2
	var c: Vector2         # Mitte der Zone
	var n: Vector2         # +v in x/z
	var t: Vector2         # +u in x/z – dieselbe Richtung wie lokal +x eines Stücks mit Rückseite n (siehe Floor.put)
	var hu := 0.0          # halbe Ausdehnung entlang u
	var hv := 0.0          # halbe Ausdehnung entlang v
	var flip := 1.0        # -1 = Szene entlang u gespiegelt
	## An Gassenseiten rückt die Szene AISLE_INSET ein: Dort stehen Brüstungen und Pflanztröge des Planers
	## unmittelbar an der Zonenkante, und die Etage prüft jede Stellfläche mit 10 cm Luft ringsum (is_free) –
	## ein Regal 10 cm vor der Kante scheiterte daran. Gemessen: ein Hochregal-Thema auf 10 x 6 m ohne ein
	## einziges Regal, nur zwei Transportroboter. An echten Wänden bleibt die Szene bündig.
	const AISLE_INSET := 0.12


	## mode 0 = Ausrichtung frei, 1 = u entlang der LANGEN Zonenseite (breite Szenen: Bank, Regalzeile),
	## 2 = u entlang der KURZEN Seite (tiefe Szenen).
	static func make(floor_api, area: Rect2, mode := 0) -> Lay:
		var lay := Lay.new()
		lay.f = floor_api
		lay.zone = area
		lay.c = area.get_center()
		var wide_x := area.size.x > area.size.y + 0.5
		var wide_z := area.size.y > area.size.x + 0.5
		var fitting: Array = []
		for side: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
			var n_on_x := side.x != 0.0
			if mode == 1 and ((wide_x and n_on_x) or (wide_z and not n_on_x)):
				continue
			if mode == 2 and ((wide_x and not n_on_x) or (wide_z and n_on_x)):
				continue
			fitting.append(side)
		var walls: Array = floor_api.outer_sides(area)
		if walls.size() < 4:
			var backed: Array = []
			for side: Vector2 in fitting:
				if walls.has(side):
					backed.append(side)
			if not backed.is_empty():
				fitting = backed
		lay.n = fitting[floor_api.rng.randi() % fitting.size()]
		lay.t = Vector2(lay.n.y, -lay.n.x)
		var inset := area
		for side: Vector2 in _aisle_sides(floor_api, area):
			if side.x > 0.0 or side.y > 0.0:
				inset.size -= side * AISLE_INSET
			else:
				inset.position -= side * AISLE_INSET
				inset.size += side * AISLE_INSET
		lay.c = inset.get_center()
		lay.hu = (inset.size.x if lay.t.x != 0.0 else inset.size.y) / 2.0
		lay.hv = (inset.size.x if lay.n.x != 0.0 else inset.size.y) / 2.0
		lay.flip = 1.0 if floor_api.rng.randf() < 0.5 else -1.0
		return lay


	## Zonenseiten, die NICHT an einer Außen- oder Trennwand der Etage liegen (also an einer Gasse oder an
	## einer Nachbarzone). Anders als Floor.outer_sides, das für eine Zone ohne Wandkontakt alle vier Seiten
	## als Wand meldet (ein Stück "an die Wand" muss irgendwohin), braucht das Einrücken die ehrliche Antwort.
	static func _aisle_sides(floor_api, area: Rect2) -> Array[Vector2]:
		var host := Rect2()
		var cells: Array = floor_api.cells
		for cell: Rect2 in cells:
			if cell.grow(0.02).encloses(area):
				host = cell
				break
		var result: Array[Vector2] = []
		for side: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
			var axis := 0 if side.x != 0.0 else 1
			var edge := area.end[axis] if side[axis] > 0.0 else area.position[axis]
			if host.has_area():
				var host_edge := host.end[axis] if side[axis] > 0.0 else host.position[axis]
				if absf(edge - host_edge) < 0.02:
					continue
			result.append(side)
		return result


	func world(u: float, v: float) -> Vector2:
		return c + t * (u * flip) + n * v


	## Richtung, in die die Rückseite eines Stücks zeigt: 0 = +v, 1 = +u, 2 = -v, 3 = -u (mit der Szene gespiegelt).
	func dir_of(dir: int) -> Vector2:
		match dir & 3:
			0: return n
			1: return t * flip
			2: return -n
		return -t * flip


	## Stellplatz an einer FESTEN Stelle der Szene: Mitte (u, v), width quer zur Rückseitenrichtung, depth in
	## ihr. Geholt wird er über f.raster() mit einem Feld, in das genau ein Rasterpunkt passt – die Etage prüft
	## und belegt also wie immer selbst (Aufzug, Türvorplatz, fremde Möbel). Leer, wenn die Fläche aus der
	## Zone ragt, belegt ist oder cost Meshes nicht mehr ins Etagenbudget passen.
	func spot(u: float, v: float, width: float, depth: float, dir := 0, cost := 1) -> Dictionary:
		if int(f.fit(cost, 1)) == 0:
			return {}
		var q := dir_of(dir)
		var center := world(u, v)
		var span := Vector2(depth, width) if q.x != 0.0 else Vector2(width, depth)
		var rect := Rect2(center - span / 2.0, span)
		if not zone.grow(0.02).encloses(rect):
			return {}
		var got: Array = f.raster(rect.grow(0.45), width, depth, q, Vector2.ZERO, 1)
		if got.is_empty():
			return {}
		return got[0]


	## Bodenfläche (Teppich, Warnfeld, Leuchtbahn) als Hüllenteil: su entlang u, sv entlang v, auf 0,5 m
	## gerastet. Alle Bodenflächen teilen sich EIN Einheitsmesh und werden über node.scale auf Maß gebracht –
	## gleiche Farbe heißt dann ein Draw Call, egal wie viele Größen. Nur auf freiem Boden: ein Teppich unter
	## dem Aufzug wäre ein Fehler. Deshalb legt jede Szene ihre Bodenflächen ZUERST und stellt danach die Möbel
	## darauf.
	func decal(u: float, v: float, su: float, sv: float, mat: Material, y := DECAL_Y) -> bool:
		var size := Vector2(snappedf(su, 0.5), snappedf(sv, 0.5))
		if size.x < 0.5 or size.y < 0.5 or int(f.fit(1, 1)) == 0:
			return false
		if t.x == 0.0:
			size = Vector2(size.y, size.x)
		var center := world(u, v)
		var rect := Rect2(center - size / 2.0, size)
		if not zone.grow(0.02).encloses(rect) or not f.is_free(zone, rect):
			return false
		var node: MeshInstance3D = f.add(MeshFactory.plane(Vector2.ONE), mat, Vector3(center.x, y, center.y))
		node.scale = Vector3(size.x, 1.0, size.y)
		return true


	## Leuchtband im Boden mit LAUFRICHTUNG (Laufschrift): 0,5 m breit, length entlang u. Anders als decal()
	## wird die Fläche gedreht statt mit vertauschten Maßen gebaut – die Schrift liefe sonst quer über das Band.
	## Drehen ist hier erlaubt: f.add() liefert ein Hüllenteil, kein Möbelstück.
	func band(u: float, v: float, length: float, mat: Material) -> void:
		var size := Vector2(length, 0.5) if t.x != 0.0 else Vector2(0.5, length)
		var center := world(u, v)
		var rect := Rect2(center - size / 2.0, size)
		if length < 0.5 or int(f.fit(1, 1)) == 0 or not zone.grow(0.02).encloses(rect) or not f.is_free(zone, rect):
			return
		var node: MeshInstance3D = f.add(MeshFactory.plane(Vector2.ONE), mat, Vector3(center.x, DECAL_Y, center.y))
		node.rotation.y = atan2(n.x, n.y)
		node.scale = Vector3(length, 1.0, 0.5)


# ==============================================================================
#  HELFER
# ==============================================================================

## Quader setzen. Die Meshes kommen aus MeshFactory (ein Mesh je Maß), aber über einen Zwischenspeicher der
## Etage nach Vector3: MeshFactory baut für jede Anfrage einen Textschlüssel aus drei Kommazahlen – bei 1500
## Quadern je Etage sind das gut 2 ms, ein Dictionary-Zugriff mit dem Vektor kostet ein Viertel davon.
static func _box(f, size: Vector3, mat: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(_box_mesh(f, size), mat, spot, at)


static func _box_mesh(f, size: Vector3) -> Mesh:
	var m: Dictionary = f.palette
	if not m.has("vw_boxes"):
		m["vw_boxes"] = {}
	var boxes: Dictionary = m["vw_boxes"]
	var mesh: Mesh = boxes.get(size)
	if mesh == null:
		mesh = MeshFactory.box(size)
		boxes[size] = mesh
	return mesh


static func _cyl(f, radius: float, height: float, mat: Material, spot: Dictionary, at: Vector3, lying := false) -> void:
	f.put(MeshFactory.cylinder(radius, height), mat, spot, at, lying)


static func _ball(f, radius: float, height: float, mat: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(MeshFactory.sphere(radius, height), mat, spot, at)


## Liegender Ring (Leuchtkranz am Boden, Holo-Ring, Handrad von oben).
static func _ring(f, inner: float, outer: float, mat: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(MeshFactory.torus(inner, outer), mat, spot, at)


## HOLOGRAMM-TEILE: dieselben Helfer noch einmal, aber mit ghost = true (letzter Parameter von Floor.put) – das
## Teil gehört zum Stück und fällt mit ihm, hebt aber dessen Oberkante "top" nicht. JEDES Mesh mit einem Material
## aus _holo() läuft über diese fünf; ein Hologramm über _box/_ball/_ring wäre ein Kollisionsquader bis in die
## Etage darüber (gemessen vor der Umstellung: bis zu 13 Stücke je Halle mit Oberkante bis 4,4 m).
static func _holo_put(f, mesh: Mesh, holo: Material, spot: Dictionary, at: Vector3, lying := false) -> void:
	f.put(mesh, holo, spot, at, lying, true)


static func _holo_box(f, size: Vector3, holo: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(_box_mesh(f, size), holo, spot, at, false, true)


static func _holo_cyl(f, radius: float, height: float, holo: Material, spot: Dictionary, at: Vector3, lying := false) -> void:
	f.put(MeshFactory.cylinder(radius, height), holo, spot, at, lying, true)


static func _holo_ball(f, radius: float, height: float, holo: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(MeshFactory.sphere(radius, height), holo, spot, at, false, true)


static func _holo_ring(f, inner: float, outer: float, holo: Material, spot: Dictionary, at: Vector3) -> void:
	f.put(MeshFactory.torus(inner, outer), holo, spot, at, false, true)


## Matter Anstrich in einer Zusatzfarbe (MaterialLibrary teilt gleiche Farben, also kein neues Material je Zone).
static func _paint(f, color: Color) -> Material:
	return f.materials.interior(color, 0.8, 0.0)


static func _glow(f, color: Color, energy: float) -> Material:
	return f.materials.emissive(color, energy)


static func _pick(f, options: Array) -> Variant:
	return options[f.rng.randi() % options.size()]


static func _chance(f, p: float) -> bool:
	return f.rng.randf() < p


## Größtes Maß aus options, das in avail passt (0 = keines). Längen kommen aus festen Listen statt aus der
## Zonengröße: Eine 7,3-m-Bank wäre ein eigenes Mesh je Zone.
static func _fit_len(avail: float, options: Array) -> float:
	var best := 0.0
	for option: float in options:
		if option <= avail and option > best:
			best = option
	return best


## Zeilenstück ab Zeilenanfang u: das längste Maß aus lengths, das in room passt (höchstens max_len). Scheitert
## der Stellplatz (Aufzug, Holo-Feature, Brüstung, Türvorplatz), kommt das nächstkürzere Maß an denselben
## Anfang – erst wenn keines passt, ist die Antwort leer, und der Aufrufer rückt ein Stück vor. Vorher fiel ein
## 6-m-Stück ersatzlos aus und die Zeile sprang um seine ganze Länge weiter: Eine Holo-Säule mitten in einer
## 6,5 x 10-m-Zone ließ so beide Rackzeilen des Kaltgangs ausfallen (11 Meshes auf 65 m²).
## cost = Meshes je Stück: base + je Meter per_m. Liefert {"spot", "length"} oder leer.
static func _row_piece(lay: Lay, u: float, v: float, room: float, max_len: float, lengths: Array, depth: float, dir: int, per_m: float, base: int) -> Dictionary:
	var length := _fit_len(minf(room, max_len), lengths)
	while length > 0.0:
		var spot := lay.spot(u + length / 2.0, v, length, depth, dir, base + int(length * per_m))
		if not spot.is_empty():
			return {"spot": spot, "length": length}
		length = _fit_len(length - 0.01, lengths)
	return {}


## Holo-Material der Sorte kind – je Etage EINMAL (liegt unter "vw_<kind>" in der Palette der Etage, die
## Palette lebt und stirbt mit der Etage). Jede Szene ruft das höchstens mit EINER Sorte auf: So entsteht je
## furnish() höchstens ein neues ShaderMaterial, und gleiche Themen teilen sich eines.
static func _holo(f, kind: String) -> Material:
	var m: Dictionary = f.palette
	var key := "vw_" + kind
	if m.has(key):
		return m[key]
	var neon: Color = m["neon_color"]
	var offset: float = f.rng.randf() * 10.0
	var mat: ShaderMaterial
	match kind:
		"solid":     # Körper in der Farbe der Etage, dreht sich langsam
			mat = f.materials.hologram(neon.lerp(Color.WHITE, 0.2), 1.8, 0.5, 0.0, offset)
		"pink":
			mat = f.materials.hologram(GLOW_PINK, 1.8, -0.4, 0.0, offset)
		"cyan":
			mat = f.materials.hologram(GLOW_CYAN, 1.8, 0.6, 0.0, offset)
		"violet":
			mat = f.materials.hologram(GLOW_VIOLET, 2.0, -0.5, 0.0, offset)
		"gyro":      # gekippt: ein Torus wird zum senkrechten, kreiselnden Ring
			mat = f.materials.hologram(neon, 1.7, 0.7, PI / 2.0, offset)
		"map":       # liegende Projektion (Lagekarte): rotierendes Dreieck im Ring, von oben voll lesbar
			mat = f.materials.projection(neon, GLOW_PINK, 2, 2.0, offset, false, 0.0)
		"scan":      # liegende Projektion über dem Seziertisch: das wandernde Auge
			mat = f.materials.projection(GLOW_GREEN, GLOW_ICE, 4, 2.0, offset, false, 0.0)
		"avatar":    # stehende Projektion, dreht sich immer zur Kamera
			mat = f.materials.projection(neon, GLOW_PINK, 5, 2.2, offset, true, 0.0)
		"call":
			mat = f.materials.projection(neon, GLOW_VIOLET, 0, 2.0, offset, true, 0.0)
		"warn":      # Dreieck im Ring in Bernstein/Rot = schwebendes Warnzeichen
			mat = f.materials.projection(GLOW_AMBER, GLOW_RED, 2, 2.4, offset, true, 0.0)
		"eye":
			mat = f.materials.projection(GLOW_PINK, GLOW_VIOLET, 4, 2.2, offset, true, 0.0)
		"ticker":    # Laufschrift als Bodenband (holo_billboard leuchtet selbst, nichts Durchscheinendes)
			mat = f.materials.holo(neon, GLOW_PINK, 3, offset)
			mat.set_shader_parameter("content_aspect", 8.0)
		_:           # "panel": Logo-Animation auf Tischplatten
			mat = f.materials.holo(neon, GLOW_PINK, 2, offset)
			mat.set_shader_parameter("content_aspect", 2.0)
	m[key] = mat
	return mat


## Holo-Sorte für die WACHSENDEN Themen (Pods, Nasslabor, Kaltgang, Hochregal ...), die auch als Füllstreifen
## neben einem kompakten Thema stehen: Als eigenes Thema legen sie ihre Sorte an wie jedes andere; als Füllung
## (filler) bekommen sie sie nur, wenn die Etage sie schon hat – sonst null, und die Szene lässt ihr Hologramm
## weg. So entsteht je furnish() weiter höchstens EIN neues ShaderMaterial (das des Kernthemas).
## Warum diese Themen überhaupt eines tragen: Sie sind die häufigsten, und auf 300-500-m²-Etagen passen die
## Blickfänge (Monolith, Quantenkern) oft in keine Zone – gemessen hatten 8 von 10 Serveretagen 20 x 26 m kein
## einziges Hologramm aus den Vignetten ("hologramme auch im innenraum, cyberpunk überall").
static func _holo_shared(f, kind: String, filler: bool) -> Material:
	if filler and not f.palette.has("vw_" + kind):
		return null
	return _holo(f, kind)


## Stehende Projektionsfläche für "avatar", "call", "warn", "eye" – MeshFactory kennt kein Quad, und ein
## statischer Cache in dieser Datei bliebe beim Beenden als Leck zurück. Also wie die Holo-Materialien: eines
## je Etage, in der Palette.
static func _holo_quad(f) -> Mesh:
	var m: Dictionary = f.palette
	if not m.has("vw_quad"):
		var quad := QuadMesh.new()
		quad.size = Vector2(1.2, 1.8)
		m["vw_quad"] = quad
	return m["vw_quad"]


## Stuhl: Sitz und Lehne. (bx, bz) = Seite der Lehne im Stück (genau eine Komponente ist ±1).
static func _chair(f, spot: Dictionary, at: Vector3, bx: float, bz: float, mat: Material) -> void:
	_box(f, SEAT, mat, spot, at + Vector3(0.0, 0.25, 0.0))
	if bz != 0.0:
		_box(f, SEAT_BACK, mat, spot, at + Vector3(0.0, 0.7, bz * 0.19))
	else:
		_box(f, SEAT_BACK_X, mat, spot, at + Vector3(bx * 0.19, 0.7, 0.0))


## Hocker: EIN Zylinder. Von oben ist er ein Farbpunkt – mehr Meshes wären verschenktes Budget.
static func _stool(f, spot: Dictionary, at: Vector3, mat: Material) -> void:
	_cyl(f, 0.18, 0.62, mat, spot, at + Vector3(0.0, 0.31, 0.0))


## Topfpflanze (2 Meshes), big = Kübel mit großer Krone.
static func _plant_pot(f, spot: Dictionary, at: Vector3, big := false) -> void:
	var m: Dictionary = f.palette
	if big:
		_cyl(f, 0.3, 0.5, m["dark"], spot, at + Vector3(0.0, 0.25, 0.0))
		_ball(f, 0.55, 1.0, m["plant"], spot, at + Vector3(0.0, 1.0, 0.0))
	else:
		_cyl(f, 0.2, 0.4, m["dark"], spot, at + Vector3(0.0, 0.2, 0.0))
		_ball(f, 0.38, 0.7, m["plant"], spot, at + Vector3(0.0, 0.75, 0.0))


## Pflanzen an den Zonenrand streuen – die unregelmäßigen grünen Punkte brechen jede Reihe auf.
static func _greenery(f, zone: Rect2, count: int) -> void:
	for i in int(f.fit(2, count)):
		var big: bool = _chance(f, 0.35)
		var side := 1.2 if big else 0.9
		var spot: Dictionary = f.at_wall(zone, side, side) if i % 2 == 0 else f.island(zone, side, side)
		if spot.is_empty():
			return
		_plant_pot(f, spot, Vector3.ZERO, big)


## Streumöbel für Restflächen, passend zur Nutzung (use = Vorsilbe des Themenschlüssels): Drei Kübelpflanzen
## in einem Serverraum oder Lager sähen aus wie vergessen. Büro bekommt Pflanzen, das Labor Laborwagen und
## Tonnen, die Serverhalle Kabeltrommeln und einen Klimaschrank, das Lager beladene Paletten. Alles über
## f.island()/f.at_wall() – die Etage sucht den freien Platz, hier steht nichts an fester Stelle.
static func _scatter(f, area: Rect2, use: String, count: int) -> void:
	var m: Dictionary = f.palette
	match use:
		"lab":
			for i in int(f.fit(4, count)):
				var spot: Dictionary = f.island(area, 1.0, 0.7) if i % 2 == 0 else f.at_wall(area, 1.0, 0.7)
				if spot.is_empty():
					return
				_lab_cart(f, spot)
		"srv":
			var fibres: Array = [m["slit"], m["led_amber"], m["led_green"]]
			for i in int(f.fit(3, count)):
				if i == 1:
					var crac: Dictionary = f.at_wall(area, 1.3, 1.0)
					if not crac.is_empty():
						_crac(f, crac)
						continue
				var drum: Dictionary = f.island(area, 1.2, 0.8)
				if drum.is_empty():
					return
				_cable_drum(f, drum, fibres[i % fibres.size()])
		"sto", "cel":
			var colors: Array = [m["crate"], m["goods_a"], m["goods_b"], m["goods_c"]]
			for i in int(f.fit(4, count)):
				var pallet: Dictionary = f.island(area, 1.3, 1.0) if i % 2 == 0 else f.at_wall(area, 1.3, 1.0)
				if pallet.is_empty():
					return
				_pallet_load(f, pallet, colors)
		_:
			_greenery(f, area, count)


## Laborwagen (4 Meshes): Stahlgestell, weiße Platte, ein leuchtendes Gefäß, eine Schachtel.
static func _lab_cart(f, spot: Dictionary) -> void:
	var m: Dictionary = f.palette
	_box(f, Vector3(0.9, 0.85, 0.55), m["metal"], spot, Vector3(0.0, 0.425, 0.0))
	_box(f, Vector3(0.8, 0.04, 0.45), m["white"], spot, Vector3(0.0, 0.87, 0.0))
	_cyl(f, 0.1, 0.3, _pick(f, [m["tank"], m["led_amber"]]), spot, Vector3(-0.2, 1.04, 0.0))
	_box(f, Vector3(0.3, 0.2, 0.25), m["goods_c"], spot, Vector3(0.2, 0.99, 0.0))


## Kabeltrommel (3 Meshes): Holzscheiben, leuchtende Faserwicklung, Bodenplatte.
static func _cable_drum(f, spot: Dictionary, fibre: Material) -> void:
	var m: Dictionary = f.palette
	_cyl(f, 0.5, 0.6, m["wood"], spot, Vector3(0.0, 0.5, 0.0), true)
	_cyl(f, 0.36, 0.5, fibre, spot, Vector3(0.0, 0.5, 0.0), true)
	_box(f, Vector3(0.7, 0.1, 0.7), m["dark"], spot, Vector3(0.0, 0.05, 0.0))


## Klimaschrank (3 Meshes), Front zu -z.
static func _crac(f, spot: Dictionary) -> void:
	var m: Dictionary = f.palette
	_box(f, Vector3(1.2, 2.2, 0.9), m["metal"], spot, Vector3(0.0, 1.1, 0.0))
	_box(f, Vector3(1.0, 1.6, 0.04), m["dark"], spot, Vector3(0.0, 1.0, -0.47))
	_box(f, Vector3(0.8, 0.04, 0.2), m["led_green"], spot, Vector3(0.0, 2.22, -0.2))


## Sofa entlang x (3 Meshes): Sitz, Lehne auf der Seite back (±1 entlang z), ein Kissen als Farbtupfer.
static func _sofa(f, spot: Dictionary, at: Vector3, back: float, mat: Material, cushion: Material) -> void:
	_box(f, SOFA, mat, spot, at + Vector3(0.0, 0.225, 0.0))
	_box(f, SOFA_BACK, mat, spot, at + Vector3(0.0, 0.65, back * 0.3))
	_box(f, CUSHION, cushion, spot, at + Vector3(-0.6, 0.52, -back * 0.05))


## Projektorsockel (2 Meshes): dunkler Teller und leuchtende Linse – darüber schwebt das Hologramm der Szene.
static func _holo_pad(f, spot: Dictionary, at: Vector3, lens: Material) -> void:
	_cyl(f, 0.45, 0.2, f.palette["dark"], spot, at + Vector3(0.0, 0.1, 0.0))
	_cyl(f, 0.3, 0.04, lens, spot, at + Vector3(0.0, 0.22, 0.0))


## Statussäule (1 + Farben Meshes): schlanker Pfeiler, oben gestapelte Leuchtblöcke – eine Ampel für den Raum.
static func _totem(f, spot: Dictionary, at: Vector3, colors: Array) -> void:
	_box(f, Vector3(0.3, 1.2, 0.3), f.palette["dark"], spot, at + Vector3(0.0, 0.6, 0.0))
	for i in colors.size():
		_box(f, Vector3(0.3, 0.3, 0.3), colors[i], spot, at + Vector3(0.0, 1.35 + i * 0.32, 0.0))


## Halbhohe Glaswand mit Leuchtkante als eigenes Stück (2 Meshes). along_u = Wand läuft entlang u. Die Länge
## kommt gerastet herein (0,25 m). Unter der Schnittkante der Wände (1,1 m), damit man in die Box hineinsieht.
static func _glass_wall(f, lay: Lay, u: float, v: float, length: float, along_u: bool, edge: Material) -> void:
	var spot := lay.spot(u, v, length, 0.2, 0 if along_u else 1, 2)
	if spot.is_empty():
		return
	_box(f, Vector3(length, 1.0, 0.08), f.palette["glass"], spot, Vector3(0.0, 0.5, 0.0))
	_box(f, Vector3(length, 0.06, 0.2), edge, spot, Vector3(0.0, 1.03, 0.0))


## Kistenstapel (2-3 Meshes) in wechselnden Farben, leicht versetzt – nie zwei gleiche nebeneinander.
static func _crate_stack(f, spot: Dictionary, at: Vector3, colors: Array) -> void:
	var first: int = f.rng.randi() % colors.size()
	_box(f, CRATE_L, colors[first], spot, at + Vector3(0.0, 0.4, 0.0))
	_box(f, CRATE_M, colors[(first + 1) % colors.size()], spot, at + Vector3(0.05, 1.1, -0.03))
	if _chance(f, 0.5):
		_box(f, CRATE_S, colors[(first + 2) % colors.size()], spot, at + Vector3(-0.1, 1.625, 0.05))


## Schaltschrank mit Bildschirm und Statuslicht (3 Meshes), Front zu -z.
static func _cabinet(f, spot: Dictionary, at: Vector3, body: Material, screen: Material, led: Material) -> void:
	_box(f, CABINET, body, spot, at + Vector3(0.0, 0.95, 0.0))
	_box(f, Vector3(0.6, 0.4, 0.04), screen, spot, at + Vector3(0.0, 1.4, -0.31))
	_box(f, LED, led, spot, at + Vector3(0.25, 1.75, -0.31))


## Monitorwand (1 + 2 je Meter Meshes), Front zu -z: dunkler Träger, zwei Reihen Kacheln in gewürfelten
## Farben. Große Leuchtflächen bleiben bei 1,4 unter der Glow-Schwelle – sechs Quadratmeter bei 2,5 wären
## ein weißes Loch im Bild.
static func _monitor_wall(f, spot: Dictionary, width: float, tiles: Array) -> void:
	_box(f, Vector3(width, 2.4, 0.3), f.palette["dark"], spot, Vector3(0.0, 1.2, 0.0))
	var count := int(width)
	for i in count:
		for row in 2:
			_box(f, TILE, _pick(f, tiles), spot, Vector3((i - (count - 1) * 0.5) * 1.0, 1.25 + row * 0.65, -0.17))


# ==============================================================================
#  BÜRO
# ==============================================================================

## Arbeitsplatz als EIGENES Stück (1,6 x 1,5 m, 5-6 Meshes): Tisch zur Rückseite, Stuhl davor. Einzeln statt im
## Block, damit jeder Platz einzeln umfällt – und damit die Themen ihn drehen und versetzen können.
static func _desk_place(f, lay: Lay, u: float, v: float, dir: int, top: Material, screen: Material) -> bool:
	var spot := lay.spot(u, v, 1.6, 1.5, dir, 6)
	if spot.is_empty():
		return false
	var m: Dictionary = f.palette
	_box(f, DESK, top, spot, Vector3(0.0, 0.375, 0.35))
	_box(f, MONITOR, screen, spot, Vector3(-0.2 if _chance(f, 0.5) else 0.25, 0.95, 0.58))
	_box(f, KEYBOARD, m["dark"], spot, Vector3(0.0, 0.77, 0.2))
	_chair(f, spot, Vector3(0.0, 0.0, -0.45), 0.0, -1.0, m["dark"])
	match f.rng.randi() % 3:
		0: _cyl(f, 0.1, 0.3, m["warm"], spot, Vector3(0.6, 0.9, 0.5))            # Tischlampe
		1: _box(f, Vector3(0.22, 0.05, 0.3), m["white"], spot, Vector3(-0.6, 0.775, 0.3))
	return true


## PINWHEEL UM EINE PFLANZINSEL: vier Plätze drehen sich wie Windmühlenflügel um einen Kübel mit Leuchtkranz.
## Von oben ein grünes Zentrum mit vier versetzten Platten – nichts daran läuft in einer Reihe. Große Zonen
## bekommen mehrere Inseln mit wechselndem Drehsinn, und einer Insel fehlt ein Flügel (der Zugang). Über der
## ersten Insel schwebt ein Holo-Ring (das häufigste Bürothema trägt so auf jeder Etage ein Hologramm).
static func _office_pods(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo_shared(f, "solid", filler)
	var top: Material = _pick(f, [m["pale"], m["wood"], m["white"]])
	var second: Material = _glow(f, GLOW_PINK.lerp(Color.WHITE, 0.35), 2.0)
	var rug: Material = _paint(f, _pick(f, [MOSS, TEAL, NAVY]))
	# Teilung 6,2 m: Eine Insel misst mit ihren vier Plätzen 5,3 m, dazwischen bleiben 0,9 m Gang. Bei 6,6 m
	# bekam eine 12,5-m-Zone nur EINE Insel (30 Meshes auf 157 m², die leerste Bürozone der Messung).
	var nu := maxi(1, int((lay.hu * 2.0 + 0.4) / 6.2))
	var nv := maxi(1, int((lay.hv * 2.0 + 0.4) / 6.2))
	var index := 0
	for iu in nu:
		for iv in nv:
			var pu := (iu - (nu - 1) * 0.5) * 6.2
			var pv := (iv - (nv - 1) * 0.5) * 6.2
			lay.decal(pu, pv, 3.5, 3.5, rug)
			# Steht auf der Inselmitte ein Hindernis (Holo-Feature des Planers), fehlt nur der Kübel – die vier
			# Plätze haben eigene Stellplätze und kommen trotzdem. Vorher fiel das ganze Windrad aus.
			var island := lay.spot(pu, pv, 1.9, 1.9, 0, 8)
			if not island.is_empty():
				if index == 0 and holo != null:   # Team-Status: ein Holo-Ring mit Kern schwebt über der ersten Insel
					_holo_ring(f, 0.95, 1.05, holo, island, Vector3(0.0, 1.9, 0.0))
					_holo_ball(f, 0.2, 0.4, holo, island, Vector3(0.0, 1.9, 0.0))
				if index % 2 == 0:
					_cyl(f, 0.7, 0.5, m["dark"], island, Vector3(0.0, 0.25, 0.0))
				else:
					_box(f, Vector3(1.3, 0.5, 1.3), m["wood"], island, Vector3(0.0, 0.25, 0.0))
				_ring(f, 0.72, 0.92, m["neon"], island, Vector3(0.0, 0.08, 0.0))
				_ball(f, 0.38, 0.7, m["plant"], island, Vector3(-0.2, 0.85, 0.15))
				_ball(f, 0.3, 0.55, m["plant"], island, Vector3(0.3, 0.75, -0.1))
				_ball(f, 0.22, 0.4, m["plant"], island, Vector3(-0.05, 0.68, -0.35))
			var sense := 1.0 if (index + (1 if lay.flip > 0.0 else 0)) % 2 == 0 else -1.0
			var missing: int = f.rng.randi() % 4 if index % 2 == 1 or nu * nv == 1 else -1
			for k in 4:
				if k == missing:
					continue
				var q := Vector2(0.0, 1.0) if k == 0 else (Vector2(1.0, 0.0) if k == 1 else (Vector2(0.0, -1.0) if k == 2 else Vector2(-1.0, 0.0)))
				var side := Vector2(q.y, -q.x) * 0.45 * sense
				_desk_place(f, lay, pu - q.x * 1.9 + side.x, pv - q.y * 1.9 + side.y, k, top, m["screen"] if k % 2 == 0 else second)
			index += 1
	var board: Dictionary = f.island(zone, 1.8, 0.6)
	if not board.is_empty() and int(f.fit(3, 1)) > 0:
		_box(f, Vector3(1.6, 1.0, 0.04), m["white"], board, Vector3(0.0, 1.3, 0.0))
		_box(f, Vector3(1.7, 0.08, 0.5), m["metal"], board, Vector3(0.0, 0.04, 0.0))
		_box(f, Vector3(0.08, 1.7, 0.08), m["metal"], board, Vector3(0.0, 0.85, 0.06))
	_greenery(f, zone, 1 + nu * nv)


## HOT-DESK-BANK: lange Hochtische mit leuchtender Stromschiene, Hocker auf beiden Seiten, Laptops nur an
## manchen Plätzen. Lange und kurze Bänke wechseln in der Zeile, die Nachbarzeile beginnt mit der anderen Länge
## und mit einem Turm Tagesspinde – die Lücken springen, keine zwei Bänke enden auf einer Linie.
static func _office_hotdesk(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var top: Material = _pick(f, [m["white"], m["wood"]])
	var rail: Material = _pick(f, [m["warm"], m["neon"]])
	var stool: Material = _paint(f, _pick(f, [ORANGE, TEAL, YELLOW]))
	var lengths: Array = [3.0, 4.5, 6.0, 8.0]
	var rows := clampi(int((lay.hv * 2.0 + 0.8) / 3.4), 1, 5)
	for row in rows:
		var v := (row - (rows - 1) * 0.5) * 3.4
		var room := lay.hu * 2.0 - 0.6
		var u := -lay.hu + 0.3
		if row % 2 == 1 and room >= 5.0:
			var lockers := lay.spot(u + 0.3, v, 1.5, 0.6, 3, 4)
			if not lockers.is_empty():
				for i in 3:
					_box(f, Vector3(0.48, 1.9 - i * 0.3, 0.55), m["metal"] if i % 2 == 0 else stool, lockers, Vector3(-0.5 + i * 0.5, (1.9 - i * 0.3) / 2.0, 0.0))
				_box(f, LED, m["led_green"], lockers, Vector3(0.0, 1.2, -0.3))
			u += 1.2
			room -= 1.2
		var segment := row % 2
		var tries := 0
		while room >= 3.0 and tries < 12:
			tries += 1
			var piece := _row_piece(lay, u, v, room, 8.0 if segment % 2 == 0 else 4.5, lengths, 2.6, 0, 3.0, 8)
			if piece.is_empty():
				u += 1.0
				room -= 1.0
				continue
			var length: float = piece["length"]
			_hot_bench(f, piece["spot"], length, top, rail, stool)
			u += length + 1.6
			room -= length + 1.6
			segment += 1
	var totem: Dictionary = f.at_wall(zone, 0.5, 0.5)
	if not totem.is_empty() and int(f.fit(3, 1)) > 0:
		_totem(f, totem, Vector3.ZERO, [m["screen"], m["led_amber"]])
	_greenery(f, zone, 2)


## Eine Hot-Desk-Bank in ihren Stellplatz setzen (4 + rund 2,5 je Meter Meshes).
static func _hot_bench(f, bench: Dictionary, length: float, top: Material, rail: Material, stool: Material) -> void:
	if bench.is_empty():
		return
	var m: Dictionary = f.palette
	_box(f, Vector3(length, 0.08, 1.2), top, bench, Vector3(0.0, 1.0, 0.0))
	for x: float in [-length / 2.0 + 0.4, length / 2.0 - 0.4]:
		_box(f, Vector3(0.12, 0.96, 1.0), m["dark"], bench, Vector3(x, 0.48, 0.0))
	_box(f, Vector3(length - 0.6, 0.08, 0.2), rail, bench, Vector3(0.0, 1.08, 0.0))
	var seats := int(length)
	for i in seats:
		var x := (i - (seats - 1) * 0.5) * 1.0
		for side: float in [-1.0, 1.0]:
			if _chance(f, 0.8):
				_stool(f, bench, Vector3(x, 0.0, side * 1.0), stool)
				if _chance(f, 0.6):
					_box(f, Vector3(0.36, 0.24, 0.03), m["screen"], bench, Vector3(x, 1.16, side * 0.22))


## STEHPULT-RING UM EINEN HOLOTISCH: rund statt eckig. In der Mitte der Projektor mit schwebenden Ringen und
## Kern, außen Stehpulte mit Blick zur Mitte; die Eckpulte werden gewürfelt, der Ring ist nie vollständig.
static func _office_holoring(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo(f, "solid")
	var stage: Material = _paint(f, NAVY)
	var count := maxi(1, int((lay.hu * 2.0 + 1.0) / 7.0))   # ein Ring misst 5,8 m, ab 13 m stehen zwei
	for i in count:
		var cu := (i - (count - 1) * 0.5) * 7.0
		var cv := 0.0 if count == 1 else (0.8 if i % 2 == 0 else -0.8)
		lay.decal(cu, cv, 5.0, 5.0, stage)
		var table := lay.spot(cu, cv, 2.4, 2.4, 0, 8)
		if table.is_empty():
			continue
		_cyl(f, 1.0, 0.75, m["dark"], table, Vector3(0.0, 0.375, 0.0))
		_cyl(f, 0.85, 0.04, m["tank"], table, Vector3(0.0, 0.77, 0.0))
		_ring(f, 0.98, 1.18, m["neon"], table, Vector3(0.0, 0.08, 0.0))
		_holo_put(f, MeshFactory.tapered_cylinder(0.7, 0.12, 0.9), holo, table, Vector3(0.0, 1.25, 0.0))
		_holo_ring(f, 0.72, 0.82, holo, table, Vector3(0.0, 1.75, 0.0))
		_holo_ring(f, 0.5, 0.58, holo, table, Vector3(0.0, 2.25, 0.0))
		_holo_ball(f, 0.32, 0.64, holo, table, Vector3(0.0, 2.0, 0.0))
		for k in 8:
			if k >= 4 and _chance(f, 0.45):
				continue
			var du := 0.0
			var dv := 0.0
			var dir := k
			if k < 4:
				du = -2.45 if k == 1 else (2.45 if k == 3 else 0.0)
				dv = -2.45 if k == 0 else (2.45 if k == 2 else 0.0)
			else:
				du = 2.3 if k % 2 == 0 else -2.3
				dv = 2.3 if k < 6 else -2.3
				dir = 2 if k < 6 else 0
			var pult := lay.spot(cu + du, cv + dv, 1.4, 0.9, dir, 4)
			if pult.is_empty():
				continue
			_box(f, Vector3(1.2, 0.06, 0.7), m["white"], pult, Vector3(0.0, 1.1, 0.05))
			_box(f, Vector3(0.16, 1.07, 0.16), m["metal"], pult, Vector3(0.0, 0.535, 0.05))
			_box(f, MONITOR, m["screen"] if k % 3 != 0 else m["led_amber"], pult, Vector3(0.0, 1.31, 0.3))
			if _chance(f, 0.4):
				_stool(f, pult, Vector3(0.4, 0.0, -0.25), m["fabric"])
	_greenery(f, zone, 2)


## GLÄSERNE BESPRECHUNGSBOX: halbhohe Glaswände mit Leuchtkante (bewusst offen an einer Ecke – eine
## geschlossene Box wäre eine Falle für die Navigation), Teppich, Konferenztisch mit Holo-Anzeige in der
## Platte, Stühle ringsum, Wandschirm. Draußen eine Buchungssäule.
static func _office_glassbox(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var bu := clampf(snappedf(lay.hu * 2.0 - 1.6, 0.5), 3.0, 7.0)
	var bv := clampf(snappedf(lay.hv * 2.0 - 1.6, 0.5), 3.5, 5.0)
	var edge: Material = m["neon"]
	lay.decal(0.0, 0.0, bu - 0.5, bv - 0.5, _paint(f, _pick(f, [TEAL, NAVY, VIOLET])))
	_glass_wall(f, lay, 0.0, bv / 2.0, bu, true, edge)
	_glass_wall(f, lay, -bu / 2.0, 0.0, bv - 0.5, false, edge)
	var stub := snappedf(bv * 0.4, 0.25)
	_glass_wall(f, lay, bu / 2.0, bv / 2.0 - 0.25 - stub / 2.0, stub, false, edge)
	var front := snappedf(bu * 0.45, 0.25)
	_glass_wall(f, lay, -bu / 2.0 + 0.25 + front / 2.0, -bv / 2.0, front, true, edge)
	var length := _fit_len(bu - 2.4, [1.5, 2.5, 3.5, 4.5])
	if length > 0.0:
		var seats := int(length / 0.8)
		var table := lay.spot(0.0, -0.2, length + 1.4, 2.2, 0, 4 + seats * 4)
		if not table.is_empty():
			var top: Material = _pick(f, [m["wood"], m["white"], m["dark"]])
			_box(f, Vector3(length, 0.75, 1.1), top, table, Vector3(0.0, 0.375, 0.0))
			_holo_put(f, MeshFactory.plane(Vector2(length - 0.5, 0.5)), _holo(f, "panel"), table, Vector3(0.0, 0.76, 0.0))
			for i in seats:
				var x := (i - (seats - 1) * 0.5) * 0.8
				_chair(f, table, Vector3(x, 0.0, 0.85), 0.0, 1.0, m["dark"])
				_chair(f, table, Vector3(x, 0.0, -0.85), 0.0, -1.0, m["dark"])
			_chair(f, table, Vector3(length / 2.0 + 0.4, 0.0, 0.0), 1.0, 0.0, m["fabric"])
			_chair(f, table, Vector3(-length / 2.0 - 0.4, 0.0, 0.0), -1.0, 0.0, m["dark"])
	else:   # kleine Box: Stehtisch mit Holo-Platte statt Konferenztisch
		var high := lay.spot(0.0, -0.3, 1.8, 1.8, 0, 6)
		if not high.is_empty():
			_cyl(f, 0.5, 1.05, m["dark"], high, Vector3(0.0, 0.525, 0.0))
			_holo_put(f, MeshFactory.plane(Vector2(0.5, 0.5)), _holo(f, "panel"), high, Vector3(0.0, 1.06, 0.0))
			for at: Vector3 in [Vector3(0.7, 0.0, 0.0), Vector3(-0.7, 0.0, 0.1), Vector3(0.0, 0.0, -0.7)]:
				_stool(f, high, at, m["fabric"])
	var screen := lay.spot(0.0, bv / 2.0 - 0.4, 2.0, 0.3, 0, 2)
	if not screen.is_empty():
		_box(f, SCREEN_L, m["screen"], screen, Vector3(0.0, 1.5, 0.05))
		_box(f, Vector3(0.2, 1.0, 0.1), m["dark"], screen, Vector3(0.0, 0.5, 0.05))
	var booking := lay.spot(bu / 2.0 + 0.4, -bv / 2.0 + 0.3, 0.5, 0.5, 0, 3)
	if not booking.is_empty():
		_totem(f, booking, Vector3.ZERO, [m["led_green"] if _chance(f, 0.5) else _glow(f, GLOW_RED, 3.0)])
	_greenery(f, zone, 2)


## CHEFETAGE: großer Holzschreibtisch mit Hochlehner vor einem Sideboard mit Leuchtbild, davor zwei
## Besucherstühle; schräg gegenüber eine Sitzgruppe auf einem Teppich, Barwagen, Stehlampe, Aquariumwand und
## eine Holo-Skulptur auf einem Sockel. Viel Leerraum – Status zeigt sich hier durch Platzverschwendung.
static func _office_exec(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var leather: Material = _paint(f, _pick(f, [INK, RUST, NAVY]))
	var desk_u := -maxf(lay.hu - 2.2, 0.0) * 0.6
	var lounge_u := maxf(lay.hu - 2.6, 0.0)
	var lounge_v := -maxf(lay.hv - 2.2, 0.0)
	lay.decal(lounge_u, lounge_v + 0.2, 4.0, 3.0, m["rug"])
	var board := lay.spot(desk_u, lay.hv - 0.3, 2.2, 0.5, 0, 4)
	if not board.is_empty():
		_box(f, Vector3(2.0, 0.8, 0.45), m["wood"], board, Vector3(0.0, 0.4, 0.0))
		_box(f, Vector3(1.6, 0.9, 0.05), _glow(f, _pick(f, [GLOW_AMBER, GLOW_VIOLET, GLOW_CYAN]), 1.5), board, Vector3(0.0, 1.6, 0.15))
		_ball(f, 0.15, 0.3, _paint(f, GOLD), board, Vector3(-0.6, 0.95, 0.0))
		_box(f, Vector3(0.3, 0.4, 0.2), m["dark"], board, Vector3(0.6, 1.0, 0.0))
	var desk := lay.spot(desk_u, lay.hv - 2.3, 2.8, 3.0, 0, 14)
	if not desk.is_empty():
		_box(f, Vector3(2.4, 0.08, 1.0), m["wood"], desk, Vector3(0.0, 0.75, 0.0))
		for x: float in [-0.9, 0.9]:
			_box(f, Vector3(0.5, 0.7, 0.9), m["dark"], desk, Vector3(x, 0.35, 0.0))
		_box(f, Vector3(0.65, 0.5, 0.6), leather, desk, Vector3(0.0, 0.25, 0.95))
		_box(f, Vector3(0.65, 0.9, 0.12), leather, desk, Vector3(0.0, 0.85, 1.3))
		for x: float in [-0.35, 0.35]:
			_box(f, MONITOR, m["screen"], desk, Vector3(x, 0.98, 0.1))
		_cyl(f, 0.05, 0.4, m["metal"], desk, Vector3(1.0, 0.99, -0.2))
		_cyl(f, 0.16, 0.14, m["warm"], desk, Vector3(1.0, 1.2, -0.2))
		for x: float in [-0.55, 0.55]:
			_chair(f, desk, Vector3(x, 0.0, -1.1), 0.0, -1.0, leather)
	var sofa := lay.spot(lounge_u, lounge_v - 0.75, 2.2, 1.0, 2, 3)
	if not sofa.is_empty():
		_sofa(f, sofa, Vector3.ZERO, 1.0, leather, m["fabric"])
	var table := lay.spot(lounge_u, lounge_v + 0.35, 1.2, 0.8, 0, 2)
	if not table.is_empty():
		_box(f, Vector3(1.0, 0.3, 0.6), m["dark"], table, Vector3(0.0, 0.15, 0.0))
		_box(f, Vector3(1.1, 0.04, 0.7), m["glass"], table, Vector3(0.0, 0.33, 0.0))
	var chair := lay.spot(lounge_u + 1.7, lounge_v + 0.3, 1.0, 1.0, 1, 3)
	if not chair.is_empty():
		_box(f, Vector3(0.9, 0.45, 0.9), leather, chair, Vector3(0.0, 0.225, 0.0))
		_box(f, Vector3(0.9, 0.4, 0.22), leather, chair, Vector3(0.0, 0.65, 0.34))
		_box(f, CUSHION, m["fabric"], chair, Vector3(0.0, 0.52, -0.05))
	var lamp := lay.spot(lounge_u - 1.5, lounge_v - 0.8, 0.5, 0.5, 0, 2)
	if not lamp.is_empty():
		_cyl(f, 0.05, 1.7, m["metal"], lamp, Vector3(0.0, 0.85, 0.0))
		_cyl(f, 0.22, 0.3, m["warm"], lamp, Vector3(0.0, 1.8, 0.0))
	var plinth := lay.spot(-lounge_u, lounge_v, 1.2, 1.2, 0, 5)
	if not plinth.is_empty():
		var holo := _holo(f, "solid")
		_cyl(f, 0.4, 0.9, m["dark"], plinth, Vector3(0.0, 0.45, 0.0))
		_cyl(f, 0.3, 0.04, m["tank"], plinth, Vector3(0.0, 0.92, 0.0))
		_holo_ball(f, 0.3, 0.75, holo, plinth, Vector3(0.0, 1.6, 0.0))
		_holo_box(f, Vector3(0.5, 0.18, 0.3), holo, plinth, Vector3(0.0, 1.15, 0.0))
		_holo_ring(f, 0.42, 0.5, holo, plinth, Vector3(0.0, 2.1, 0.0))
	var tank := lay.spot(lay.hu - 0.4, lay.hv * 0.35, 2.6, 0.8, 1, 4)
	if not tank.is_empty():
		_box(f, Vector3(2.4, 0.7, 0.6), m["dark"], tank, Vector3(0.0, 0.35, 0.0))
		_box(f, Vector3(2.4, 0.9, 0.6), _glow(f, GLOW_CYAN.lerp(Color.WHITE, 0.2), 1.25), tank, Vector3(0.0, 1.15, 0.0))
		_box(f, Vector3(2.44, 0.08, 0.64), m["dark"], tank, Vector3(0.0, 1.64, 0.0))
	var cart: Dictionary = f.at_wall(zone, 1.0, 0.6)
	if not cart.is_empty() and int(f.fit(5, 1)) > 0:
		_box(f, Vector3(0.8, 0.8, 0.4), m["metal"], cart, Vector3(0.0, 0.4, 0.0))
		_box(f, Vector3(0.84, 0.04, 0.44), _paint(f, GOLD), cart, Vector3(0.0, 0.82, 0.0))
		for i in 3:
			_cyl(f, 0.06, 0.3, [m["led_amber"], m["goods_a"], m["led_green"]][i], cart, Vector3(-0.22 + i * 0.22, 0.99, 0.0))
	_greenery(f, zone, 2)


## LOUNGE: Sofainsel in gewürfelten Bezugsfarben um einen unterleuchteten Tisch, hinten eine Automatenzeile mit
## verschiedenfarbigen Leuchtfronten und Arcade-Automaten, ein Neonschild auf Ständern, Sitzsäcke als bunte
## Punkte und eine Holo-Feuerstelle. Alles Farbe, kein einziger Schreibtisch.
static func _office_lounge(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var covers: Array = [m["fabric"], _paint(f, TEAL), m["linen"], m["velvet"], _paint(f, ORANGE)]
	var first: int = f.rng.randi() % covers.size()
	var faces: Array = [m["screen"], m["warm"], _glow(f, GLOW_PINK, 2.0), _glow(f, GLOW_GREEN, 2.0)]
	var bodies: Array = [m["dark"], m["goods_a"], m["goods_b"], _paint(f, VIOLET)]
	var cu := -maxf(lay.hu - 3.0, 0.0) * 0.5
	var cv := -maxf(lay.hv - 2.6, 0.0) * 0.5
	lay.decal(cu, cv, 5.0, 4.0, m["rug"] if _chance(f, 0.5) else _paint(f, NAVY))
	# Automatenzeile an der Rückseite: jede Maschine ein eigenes Stück, eine Lücke für den Blick
	var machines := mini(int((lay.hu * 2.0 - 0.4) / 1.15), 7)
	var gap: int = f.rng.randi() % maxi(machines, 1)
	for i in machines:
		if i == gap and machines > 3:
			continue
		var u := (i - (machines - 1) * 0.5) * 1.15
		var machine := lay.spot(u, lay.hv - 0.45, 1.0, 0.85, 0, 4)
		if machine.is_empty():
			continue
		if i % 3 == 2:   # Arcade: schmaler, mit Pult und Leuchtschrift
			_box(f, Vector3(0.7, 1.7, 0.75), bodies[(i + 3) % bodies.size()], machine, Vector3(0.0, 0.85, 0.0))
			_box(f, Vector3(0.5, 0.4, 0.04), faces[(i + 1) % faces.size()], machine, Vector3(0.0, 1.3, -0.39))
			_box(f, Vector3(0.7, 0.1, 0.2), m["dark"], machine, Vector3(0.0, 1.0, -0.32))
			_box(f, Vector3(0.7, 0.2, 0.2), m["neon"], machine, Vector3(0.0, 1.8, -0.2))
		else:
			_box(f, Vector3(0.9, 1.9, 0.7), bodies[i % bodies.size()], machine, Vector3(0.0, 0.95, 0.0))
			_box(f, Vector3(0.7, 1.2, 0.04), faces[i % faces.size()], machine, Vector3(0.0, 1.1, -0.37))
	var sofa_a := lay.spot(cu, cv + 1.3, 2.2, 1.0, 0, 3)
	if not sofa_a.is_empty():
		_sofa(f, sofa_a, Vector3.ZERO, 1.0, covers[first], covers[(first + 1) % covers.size()])
	var sofa_b := lay.spot(cu, cv - 1.3, 2.2, 1.0, 2, 3)
	if not sofa_b.is_empty():
		_sofa(f, sofa_b, Vector3.ZERO, 1.0, covers[(first + 2) % covers.size()], covers[first])
	var sofa_c := lay.spot(cu - 1.9, cv, 2.2, 1.0, 3, 3)
	if not sofa_c.is_empty() and _chance(f, 0.7):
		_sofa(f, sofa_c, Vector3.ZERO, 1.0, covers[(first + 1) % covers.size()], covers[(first + 3) % covers.size()])
	var table := lay.spot(cu, cv, 1.2, 0.8, 0, 2)
	if not table.is_empty():
		_box(f, LOW_TABLE, m["dark"], table, Vector3(0.0, 0.225, 0.0))
		_box(f, Vector3(0.8, 0.05, 0.4), m["neon"], table, Vector3(0.0, 0.03, 0.0))
	var fire := lay.spot(cu + 2.4, cv, 1.4, 1.4, 0, 5)
	if not fire.is_empty():
		var holo := _holo(f, "pink")
		_cyl(f, 0.6, 0.35, m["dark"], fire, Vector3(0.0, 0.175, 0.0))
		_cyl(f, 0.45, 0.04, _glow(f, GLOW_PINK, 2.0), fire, Vector3(0.0, 0.37, 0.0))
		_holo_put(f, MeshFactory.tapered_cylinder(0.05, 0.4, 1.0), holo, fire, Vector3(0.0, 0.9, 0.0))
		_holo_put(f, MeshFactory.tapered_cylinder(0.03, 0.25, 0.7), holo, fire, Vector3(0.15, 0.75, 0.1))
		_holo_ball(f, 0.18, 0.36, holo, fire, Vector3(-0.1, 1.55, 0.0))
	var hockey := lay.spot(-cu + 0.6, -cv + 0.4, 2.4, 1.4, 0 if _chance(f, 0.5) else 1, 4)
	if not hockey.is_empty():
		_box(f, Vector3(2.2, 0.8, 1.2), m["dark"], hockey, Vector3(0.0, 0.4, 0.0))
		_box(f, Vector3(2.0, 0.04, 1.0), _glow(f, GLOW_CYAN, 1.25), hockey, Vector3(0.0, 0.82, 0.0))
		_box(f, Vector3(0.2, 0.06, 1.0), _glow(f, GLOW_PINK, 2.5), hockey, Vector3(0.0, 0.85, 0.0))
		_cyl(f, 0.1, 0.06, m["white"], hockey, Vector3(0.5, 0.87, 0.2))
	var sign_spot := lay.spot(-lay.hu + 0.25, cv, 1.8, 0.4, 3, 3)
	if not sign_spot.is_empty():
		for x: float in [-0.75, 0.75]:
			_box(f, Vector3(0.1, 1.7, 0.1), m["metal"], sign_spot, Vector3(x, 0.85, 0.0))
		_box(f, Vector3(1.6, 0.4, 0.2), m["neon"], sign_spot, Vector3(0.0, 1.9, 0.0))
	for i in int(f.fit(1, 2 + int(zone.get_area() / 50.0))):
		var bag: Dictionary = f.island(zone, 0.9, 0.9)
		if bag.is_empty():
			break
		_ball(f, 0.42, 0.6, covers[(first + i) % covers.size()], bag, Vector3(0.0, 0.3, 0.0))
	_greenery(f, zone, 2)


## KANTINE: Tresen mit Leuchtfront und Kühlwand dahinter, davor RUNDE Tische im versetzten Muster mit Lücken
## (Leerraum), Hocker in zwei Farben, Mülltrenner als drei Farbwürfel, im Boden eine Laufschrift als Wartelinie.
static func _office_cafe(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var tops: Array = [m["white"], m["wood"], _paint(f, TEAL)]
	var stools: Array = [_paint(f, ORANGE), m["dark"], _paint(f, YELLOW)]
	var length := _fit_len(lay.hu * 2.0 - 1.0, [2.0, 3.0, 4.0, 6.0])
	var side := -1.0 if _chance(f, 0.5) else 1.0
	var counter_u := side * (lay.hu - 0.5 - length / 2.0) * 0.6
	if length > 0.0:
		lay.band(counter_u, lay.hv - 3.0, length, _holo(f, "ticker"))
		var fridges := int(length / 1.1)
		for i in fridges:
			var cold := lay.spot(counter_u + (i - (fridges - 1) * 0.5) * 1.1, lay.hv - 0.4, 0.95, 0.75, 0, 3)
			if cold.is_empty():
				continue
			_box(f, Vector3(0.9, 2.0, 0.7), m["metal"], cold, Vector3(0.0, 1.0, 0.0))
			_box(f, Vector3(0.7, 1.4, 0.04), m["fridge"] if i % 2 == 0 else m["warm"], cold, Vector3(0.0, 1.05, -0.37))
		var counter := lay.spot(counter_u, lay.hv - 1.9, length, 0.9, 0, 7)
		if not counter.is_empty():
			_box(f, Vector3(length, 1.0, 0.7), _pick(f, [m["wood"], m["dark"]]), counter, Vector3(0.0, 0.5, 0.05))
			_box(f, Vector3(length, 0.04, 0.8), m["white"], counter, Vector3(0.0, 1.02, 0.05))
			_box(f, Vector3(length - 0.2, 0.2, 0.04), m["warm"], counter, Vector3(0.0, 0.5, -0.32))
			_box(f, Vector3(0.5, 0.5, 0.45), m["metal"], counter, Vector3(length / 2.0 - 0.5, 1.29, 0.1))
			_box(f, LED, m["led_amber"], counter, Vector3(length / 2.0 - 0.5, 1.35, -0.14))
			_box(f, Vector3(0.8, 0.35, 0.5), m["glass"], counter, Vector3(-length / 2.0 + 0.6, 1.22, 0.05))
	# Runde Tische: versetzte Reihen, jeder fünfte Platz bleibt leer
	var rows := int((lay.hv * 2.0 - 3.6) / 2.5)
	var cols := int((lay.hu * 2.0 - 0.4) / 2.5)
	for row in rows:
		for col in cols:
			if rows * cols > 3 and _chance(f, 0.3):
				continue
			var u := (col - (cols - 1) * 0.5) * 2.5 + (0.5 if row % 2 == 1 else -0.5)
			var v := -lay.hv + 1.2 + row * 2.5
			var table := lay.spot(u, v, 1.9, 1.9, 0, 6)
			if table.is_empty():
				continue
			_cyl(f, 0.5, 0.05, tops[(row + col) % tops.size()], table, Vector3(0.0, 0.76, 0.0))
			_cyl(f, 0.08, 0.74, m["metal"], table, Vector3(0.0, 0.37, 0.0))
			var seats: int = 2 + f.rng.randi() % 3
			for i in seats:
				var at: Vector3 = [Vector3(0.72, 0.0, 0.0), Vector3(-0.72, 0.0, 0.0), Vector3(0.0, 0.0, 0.72), Vector3(0.0, 0.0, -0.72)][(i + row) % 4]
				_stool(f, table, at, stools[(col + i) % stools.size()])
	var bins: Dictionary = f.at_wall(zone, 1.5, 0.5)
	if not bins.is_empty() and int(f.fit(3, 1)) > 0:
		for i in 3:
			_box(f, Vector3(0.45, 0.8, 0.45), [m["goods_a"], m["goods_b"], m["goods_c"]][i], bins, Vector3(-0.5 + i * 0.5, 0.4, 0.0))
	_greenery(f, zone, 2)


## DRUCK- UND POSTSTELLE: Kopierer mit Leuchtdisplay an der Rückseite, Postfächer als Treppe aus drei
## Höhen, Packtisch mit Paketen und Packpapierrolle, Papierpaletten, eine Rohrpoststation mit leuchtender
## Röhre. Die Silhouette ist kleinteilig und stufig – das Gegenteil der Bank nebenan.
static func _office_print(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var parcels: Array = [m["crate"], m["goods_a"], m["goods_b"], m["white"]]
	var copiers := clampi(int((lay.hu * 2.0 - 2.4) / 1.6), 1, 3)
	for i in copiers:
		var copier := lay.spot(-lay.hu + 0.9 + i * 1.6, lay.hv - 0.45, 1.4, 0.8, 0, 5)
		if copier.is_empty():
			continue
		_box(f, Vector3(1.2, 1.0, 0.7), m["pale"], copier, Vector3(0.0, 0.5, 0.0))
		_box(f, Vector3(1.0, 0.12, 0.6), m["dark"], copier, Vector3(-0.05, 1.06, 0.0))
		_box(f, Vector3(0.3, 0.2, 0.04), m["screen"], copier, Vector3(0.4, 1.2, -0.3))
		_box(f, Vector3(0.3, 0.06, 0.5), m["white"], copier, Vector3(0.5, 1.15, -0.05))
		_box(f, Vector3(1.0, 0.06, 0.2), m["led_amber"] if i % 2 == 0 else m["led_green"], copier, Vector3(0.0, 1.15, 0.25))
	var boxes := lay.spot(lay.hu - 1.1, lay.hv - 0.3, 2.0, 0.5, 0, 6)
	if not boxes.is_empty():
		for i in 3:
			var height := 1.2 + i * 0.4
			_box(f, Vector3(0.62, height, 0.4), m["dark"], boxes, Vector3(-0.66 + i * 0.66, height / 2.0, 0.0))
			_box(f, Vector3(0.5, 0.2, 0.3), parcels[(i + 1) % parcels.size()], boxes, Vector3(-0.66 + i * 0.66, height + 0.1, 0.0))
	var table := lay.spot(0.0, -0.3, 2.6, 1.4, 0, 8)
	if not table.is_empty():
		_box(f, Vector3(2.4, 0.9, 1.2), m["wood"], table, Vector3(0.0, 0.45, 0.0))
		for i in 3:
			_box(f, PARCEL, parcels[(i + f.rng.randi() % 2) % parcels.size()], table, Vector3(-0.8 + i * 0.6, 1.05, 0.2 - i * 0.2))
		_cyl(f, 0.14, 1.0, m["crate"], table, Vector3(0.5, 1.04, -0.35), true)
		_box(f, Vector3(0.4, 0.1, 0.4), m["metal"], table, Vector3(0.9, 0.95, 0.3))
		_box(f, LED, m["led_amber"], table, Vector3(0.9, 1.05, 0.12))
	for i in int(f.fit(3, 1 + int(zone.get_area() / 40.0))):
		var pallet: Dictionary = f.island(zone, 1.3, 0.9)
		if pallet.is_empty():
			break
		_box(f, PALLET, m["wood"], pallet, Vector3(0.0, 0.075, 0.0))
		_box(f, Vector3(0.5, 0.5 + 0.25 * (i % 2), 0.7), m["white"], pallet, Vector3(-0.3, 0.4 + 0.125 * (i % 2), 0.0))
		_box(f, Vector3(0.5, 0.5, 0.7), m["white"] if i % 2 == 0 else m["crate"], pallet, Vector3(0.3, 0.4, 0.0))
	var carts := clampi(int((lay.hv * 2.0 - 2.6) / 1.0), 0, 5)
	var cart_colors: Array = [_paint(f, ORANGE), _paint(f, TEAL), m["goods_c"]]
	for i in carts:
		var cart := lay.spot(-lay.hu + 0.5, lay.hv - 1.9 - i * 1.0, 0.8, 0.9, 3, 3)
		if cart.is_empty() or _chance(f, 0.2):
			continue
		_box(f, Vector3(0.7, 0.7, 0.8), cart_colors[i % cart_colors.size()], cart, Vector3(0.0, 0.45, 0.0))
		_box(f, Vector3(0.6, 0.12, 0.7), parcels[(i + 3) % parcels.size()], cart, Vector3(0.0, 0.86, 0.0))
		_box(f, Vector3(0.7, 0.06, 0.08), m["metal"], cart, Vector3(0.0, 1.0, -0.42))
	var tube: Dictionary = f.at_wall(zone, 0.8, 0.6)
	if not tube.is_empty() and int(f.fit(4, 1)) > 0:
		_box(f, Vector3(0.7, 0.9, 0.5), m["metal"], tube, Vector3(0.0, 0.45, 0.0))
		_cyl(f, 0.14, 2.0, _glow(f, GLOW_CYAN, 2.0), tube, Vector3(0.0, 1.9, 0.0))
		_cyl(f, 0.16, 0.3, m["dark"], tube, Vector3(0.0, 1.6, 0.0))
		_box(f, LED, m["led_green"], tube, Vector3(0.2, 0.75, -0.26))
	var bin: Dictionary = f.at_wall(zone, 0.7, 0.7)
	if not bin.is_empty() and int(f.fit(2, 1)) > 0:
		_box(f, Vector3(0.55, 0.9, 0.55), m["dark"], bin, Vector3(0.0, 0.45, 0.0))
		_box(f, Vector3(0.4, 0.06, 0.2), _glow(f, GLOW_RED, 3.0), bin, Vector3(0.0, 0.93, 0.0))


## TELEFONZELLEN: eine Zeile farbiger Akustikkabinen (oben offen, damit man hineinsieht) mit Belegt-Licht in
## Rot oder Grün, über manchen ein Holo-Anruf. Gegenüber je nach Wurf eine Stehbar oder Zweier-Nischen mit
## Filzwänden, dazwischen ein Läufer und ein Pflanztrog – die Mitte bleibt frei.
static func _office_booths(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var shells: Array = [_paint(f, TEAL), _paint(f, ORANGE), _paint(f, VIOLET), m["dark"]]
	var red: Material = _glow(f, GLOW_RED, 3.0)
	var call_mat := _holo(f, "call")
	var count := mini(int((lay.hu * 2.0 - 0.2) / 1.5), 8)
	var skip: int = f.rng.randi() % maxi(count, 1)
	lay.decal(0.0, 0.0, lay.hu * 2.0 - 1.0, 1.5, m["mint"] if _chance(f, 0.5) else _paint(f, NAVY))
	for i in count:
		if i == skip and count > 3:
			continue
		var booth := lay.spot((i - (count - 1) * 0.5) * 1.5, lay.hv - 0.7, 1.3, 1.3, 0, 8)
		if booth.is_empty():
			continue
		var shell: Material = shells[(i + int(lay.flip + 1.0)) % shells.size()]
		var busy: bool = _chance(f, 0.5)
		_box(f, Vector3(1.3, 2.1, 0.08), shell, booth, Vector3(0.0, 1.05, 0.6))
		for x: float in [-0.61, 0.61]:
			_box(f, Vector3(0.08, 2.1, 1.2), shell, booth, Vector3(x, 1.05, 0.0))
		_box(f, Vector3(1.3, 0.2, 0.2), red if busy else m["led_green"], booth, Vector3(0.0, 2.0, -0.55))
		_box(f, Vector3(1.0, 0.06, 0.35), m["white"], booth, Vector3(0.0, 1.0, 0.35))
		_stool(f, booth, Vector3(0.0, 0.0, -0.1), m["dark"])
		if busy:
			_box(f, Vector3(0.36, 0.24, 0.03), m["screen"], booth, Vector3(0.0, 1.16, 0.4))
			if _chance(f, 0.5):
				_holo_put(f, _holo_quad(f), call_mat, booth, Vector3(0.0, 3.1, 0.0))
	if _chance(f, 0.5):
		var length := _fit_len(lay.hu * 2.0 - 1.0, [2.0, 3.0, 4.5, 6.0])
		var bar := lay.spot(0.0, -lay.hv + 0.65, length, 1.3, 2, 3 + int(length)) if length > 0.0 else {}
		if not bar.is_empty():
			_box(f, Vector3(length, 1.05, 0.45), m["wood"], bar, Vector3(0.0, 0.525, 0.4))
			_box(f, Vector3(length - 0.4, 0.06, 0.2), m["warm"], bar, Vector3(0.0, 1.1, 0.5))
			for i in int(length):
				if _chance(f, 0.75):
					_stool(f, bar, Vector3((i - (int(length) - 1) * 0.5) * 1.0, 0.0, -0.3), shells[i % shells.size()])
	else:
		var nooks := int((lay.hu * 2.0 - 0.4) / 2.6)
		for i in nooks:
			var nook := lay.spot((i - (nooks - 1) * 0.5) * 2.6, -lay.hv + 0.8, 2.4, 1.5, 2, 6)
			if nook.is_empty():
				continue
			_box(f, Vector3(0.1, 1.4, 1.4), shells[i % shells.size()], nook, Vector3(-1.1, 0.7, 0.0))
			for x: float in [-0.55, 0.65]:
				_box(f, Vector3(0.7, 0.45, 0.7), m["linen"], nook, Vector3(x, 0.225, 0.2))
				_box(f, Vector3(0.7, 0.4, 0.18), m["linen"], nook, Vector3(x, 0.65, 0.55))
			_cyl(f, 0.2, 0.5, m["dark"], nook, Vector3(0.05, 0.25, -0.35))
	var trough := lay.spot(lay.hu * 0.4, 0.0, 2.0, 0.6, 0, 4)
	if not trough.is_empty():
		_box(f, Vector3(1.9, 0.5, 0.5), m["dark"], trough, Vector3(0.0, 0.25, 0.0))
		for i in 3:
			_ball(f, 0.3, 0.55, m["plant"], trough, Vector3(-0.6 + i * 0.6, 0.72, 0.0))


## HANDELSPARKETT: Monitorwand aus Kurskacheln in Grün/Bernstein/Rot, davor im Boden ein Laufschriftband,
## dann Händlerplätze im KEIL (jede Reihe weicht zur Seite zurück) mit drei verschiedenfarbigen Schirmen.
## Plätze fehlen nach Wurf; eine Kurssäule steht am Rand. Schreibtische ja – aber keine zwei in einer Flucht.
static func _office_trading(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var green: Material = _glow(f, GLOW_GREEN, 1.5)
	var amber: Material = _glow(f, GLOW_AMBER, 1.5)
	var red: Material = _glow(f, GLOW_RED, 1.5)
	var width := _fit_len(lay.hu * 2.0 - 0.6, [3.0, 4.0, 6.0, 8.0])
	if width > 0.0:
		lay.band(0.0, lay.hv - 1.2, width, _holo(f, "ticker"))
		var wall := lay.spot(0.0, lay.hv - 0.3, width, 0.5, 0, 1 + int(width) * 2)
		if not wall.is_empty():
			_monitor_wall(f, wall, width, [green, green, amber, red, m["cold"]])
	var rows := clampi(int((lay.hv * 2.0 - 2.4) / 2.4), 1, 3)
	for row in rows:
		var seats := mini(int((lay.hu * 2.0 - 0.4 - row * 0.9) / 1.9), 6)
		for i in seats:
			if _chance(f, 0.22):
				continue
			var u := (i - (seats - 1) * 0.5) * 1.9
			var v := lay.hv - 2.9 - row * 2.4 - absf(u) * 0.3
			var place := lay.spot(u, v, 1.7, 1.7, 0, 7)
			if place.is_empty():
				continue
			_box(f, DESK, m["dark"], place, Vector3(0.0, 0.375, 0.4))
			_box(f, MONITOR, green if (i + row) % 2 == 0 else red, place, Vector3(0.0, 1.0, 0.65))
			_box(f, MONITOR_X, amber, place, Vector3(-0.62, 0.95, 0.45))
			_box(f, MONITOR_X, m["screen"], place, Vector3(0.62, 0.95, 0.45))
			_box(f, Vector3(0.5, 0.04, 0.2), m["slit"], place, Vector3(0.0, 0.77, 0.25))
			_chair(f, place, Vector3(0.0, 0.0, -0.45), 0.0, -1.0, m["fabric"] if i % 3 == 0 else m["dark"])
	var pillar: Dictionary = f.at_wall(zone, 0.5, 0.5)
	if not pillar.is_empty() and int(f.fit(5, 1)) > 0:
		_totem(f, pillar, Vector3.ZERO, [green, amber, red, green])


## ARCHIV: Rollregale dicht an dicht, oben bunte Archivschachteln (von oben ein Streifenmuster), EINE offene
## Gasse an gewürfelter Stelle, Schienen im Boden. Davor ein Lesetisch mit grüner Lampe und ein Lesegerät.
static func _office_archive(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var rows_mat: Array = [m["goods_b"], m["crate"], m["goods_a"], m["white"], m["goods_c"]]
	var length := _fit_len(lay.hv * 2.0 - 3.2, [1.5, 2.5, 3.5, 5.0])
	if length <= 0.0:
		length = _fit_len(lay.hv * 2.0 - 0.6, [1.5, 2.5])
	var v := lay.hv - 0.3 - length / 2.0
	var count := mini(int((lay.hu * 2.0 - 2.0) / 1.0), 12)
	var aisle: int = 1 + f.rng.randi() % maxi(count - 1, 1)
	var start := -lay.hu + 0.75
	for k: float in [-0.35, 0.35]:
		lay.decal(0.0, v + k * length, lay.hu * 2.0 - 1.0, 0.5, m["metal"])
	for i in count:
		var u := start + i * 1.0 + (1.4 if i >= aisle else 0.0)
		var shelf := lay.spot(u, v, length, 0.85, 1, 4)
		if shelf.is_empty():
			continue
		_box(f, Vector3(length, 1.8, 0.8), m["pale"] if i % 3 != 0 else m["metal"], shelf, Vector3(0.0, 0.9, 0.0))
		_box(f, Vector3(length - 0.2, 0.3, 0.6), rows_mat[(i * 2 + int(lay.flip + 1.0)) % rows_mat.size()], shelf, Vector3(0.0, 1.95, 0.0))
		# Handrad und Statuslicht an der Stirnseite zur offenen Vorderseite: lokal +x eines Stücks mit
		# Rückseite +u zeigt nach -v, in der gespiegelten Szene nach +v
		_cyl(f, 0.18, 0.06, m["dark"], shelf, Vector3(lay.flip * (length / 2.0 + 0.04), 1.0, 0.0), true)
		_box(f, Vector3(0.04, 0.2, 0.2), m["led_green"] if i != aisle else m["led_amber"], shelf, Vector3(lay.flip * (length / 2.0 + 0.03), 1.5, 0.2))
	var table := lay.spot(-lay.hu * 0.35, -lay.hv + 1.2, 2.0, 1.9, 2, 7)
	if not table.is_empty():
		_box(f, Vector3(1.8, 0.75, 0.9), m["wood"], table, Vector3(0.0, 0.375, 0.3))
		_cyl(f, 0.04, 0.35, m["metal"], table, Vector3(0.6, 0.93, 0.5))
		_box(f, Vector3(0.4, 0.1, 0.16), m["led_green"], table, Vector3(0.6, 1.12, 0.5))
		_box(f, Vector3(0.5, 0.1, 0.35), m["white"], table, Vector3(-0.3, 0.8, 0.3))
		_chair(f, table, Vector3(-0.3, 0.0, -0.5), 0.0, -1.0, m["dark"])
	var reader := lay.spot(lay.hu * 0.45, -lay.hv + 0.5, 1.4, 0.9, 2, 3)
	if not reader.is_empty():
		_box(f, Vector3(1.2, 1.1, 0.6), m["metal"], reader, Vector3(0.0, 0.55, 0.1))
		_box(f, Vector3(0.9, 0.5, 0.05), m["led_amber"], reader, Vector3(0.0, 1.4, 0.3))
		_box(f, Vector3(1.0, 0.06, 0.2), m["slit"], reader, Vector3(0.0, 1.13, -0.05))
	for i in int(f.fit(3, 2)):
		var stack: Dictionary = f.island(zone, 0.8, 0.8)
		if stack.is_empty():
			break
		for k in 2 + i:
			_box(f, Vector3(0.6, 0.35, 0.45), rows_mat[(i + k) % rows_mat.size()], stack, Vector3(0.03 * k, 0.175 + k * 0.35, -0.02 * k))


## SCHLAFKAPSELN: vier Kapseln wie Blütenblätter um eine Säule mit Holo-Mond, violett gedimmter Boden, daneben
## ein Steingarten aus hellem Kies mit dunklen Steinen und Spinde für die Schuhe. Rund, ruhig, fast dunkel.
static func _office_nap(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo(f, "violet")
	var canopy: Material = _glow(f, GLOW_VIOLET.lerp(Color.WHITE, 0.25), 1.25)
	var floor_mat: Material = _paint(f, VIOLET.darkened(0.45))
	var count := maxi(1, int((lay.hu * 2.0 + 0.5) / 7.0))
	for i in count:
		var cu := (i - (count - 1) * 0.5) * 7.0 - (1.0 if count == 1 and lay.hu > 4.0 else 0.0)
		var cv := 0.0 if count == 1 else (0.6 if i % 2 == 0 else -0.6)
		lay.decal(cu, cv, 6.0, 6.0, floor_mat)
		var column := lay.spot(cu, cv, 1.0, 1.0, 0, 5)
		if not column.is_empty():
			_cyl(f, 0.3, 1.4, m["dark"], column, Vector3(0.0, 0.7, 0.0))
			_ring(f, 0.28, 0.48, _glow(f, GLOW_VIOLET, 2.5), column, Vector3(0.0, 1.2, 0.0))
			_holo_ball(f, 0.35, 0.7, holo, column, Vector3(0.0, 2.2, 0.0))
			_holo_ring(f, 0.5, 0.56, holo, column, Vector3(0.0, 2.2, 0.0))
		for k in 4:
			if count > 1 and k == (i * 2 + 1) % 4:
				continue
			var du := 2.0 if k == 0 else (-2.0 if k == 2 else 0.0)
			var dv := 2.0 if k == 1 else (-2.0 if k == 3 else 0.0)
			var pod := lay.spot(cu + du, cv + dv, 2.4, 1.2, 0 if k % 2 == 0 else 1, 5)
			if pod.is_empty():
				continue
			var head := -lay.flip if k == 0 or k == 3 else lay.flip   # Kuppel zur Säule hin (lokal x hängt an der Spiegelung)
			_box(f, Vector3(2.3, 0.5, 1.1), m["white"], pod, Vector3(0.0, 0.25, 0.0))
			_cyl(f, 0.5, 1.4, canopy, pod, Vector3(head * 0.4, 0.5, 0.0), true)
			_box(f, Vector3(0.12, 0.7, 1.1), m["dark"], pod, Vector3(-head * 1.09, 0.6, 0.0))
			_box(f, LED, m["led_green"] if _chance(f, 0.6) else m["led_amber"], pod, Vector3(-head * 1.0, 1.0, 0.0))
	var garden_u := lay.hu - 1.6
	if lay.decal(garden_u, -lay.hv + 1.6, 2.5, 2.5, m["linen"], DECAL_TOP):
		for i in 3:
			var rock := lay.spot(garden_u - 0.6 + i * 0.6, -lay.hv + 1.2 + (i % 2) * 0.8, 0.6, 0.6, 0, 1)
			if not rock.is_empty():
				_ball(f, 0.28, 0.34 + 0.08 * i, m["dark"], rock, Vector3(0.0, 0.15, 0.0))
	var lockers: Dictionary = f.at_wall(zone, 1.6, 0.5)
	if not lockers.is_empty() and int(f.fit(4, 1)) > 0:
		for i in 3:
			_box(f, Vector3(0.5, 1.1, 0.45), m["pale"] if i % 2 == 0 else m["velvet"], lockers, Vector3(-0.52 + i * 0.52, 0.55, 0.0))
		_box(f, Vector3(1.5, 0.06, 0.2), _glow(f, GLOW_VIOLET, 2.5), lockers, Vector3(0.0, 1.13, 0.0))
	_greenery(f, zone, 1)


## VR-ARENA: runde Laufplattformen mit Leuchtkranz und Haltering, über jeder ein Holo-Avatar (dreht sich zur
## Kamera), im Zickzack statt in Reihe; ein Regiepult mit drei verschiedenfarbigen Schirmen, ein Rechnerturm,
## dunkler Bühnenboden.
static func _office_vr(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var avatar := _holo(f, "avatar")
	var pink_ring: Material = _glow(f, GLOW_PINK, 2.5)
	lay.decal(0.0, -0.6, lay.hu * 2.0 - 1.0, lay.hv * 2.0 - 2.0, _paint(f, INK))
	var count := mini(int((lay.hu * 2.0 - 0.2) / 2.7), 6)
	var rows := 2 if lay.hv * 2.0 >= 8.5 else 1
	for row in rows:
		for i in count:
			if count * rows > 2 and _chance(f, 0.2):
				continue
			var u := (i - (count - 1) * 0.5) * 2.7
			var v := -lay.hv + 1.4 + row * 2.9 + (0.7 if i % 2 == 0 else 0.0)
			var rig := lay.spot(u, v, 2.4, 2.4, 0, 5)
			if rig.is_empty():
				continue
			_cyl(f, 1.1, 0.15, m["dark"], rig, Vector3(0.0, 0.075, 0.0))
			_ring(f, 0.88, 1.08, m["neon"] if (i + row) % 2 == 0 else pink_ring, rig, Vector3(0.0, 0.17, 0.0))
			_ring(f, 0.8, 0.88, m["metal"], rig, Vector3(0.0, 1.0, 0.0))
			_box(f, Vector3(0.12, 1.0, 0.12), m["metal"], rig, Vector3(0.0, 0.5, 0.85))
			# Der Avatar ist eine Tänzerin (Inhalt 5): seit 2026-10-14 als 3D-Holo-Tänzerin auf der Plattform statt der
			# flachen Fläche (Nutzer: „die Holo-Sachen sehen aus wie nix“). BEWUSST STADTWEIT, nicht nur im Pleasure
			# District: Das Motiv ist überall eine Tänzerin, und flache Tänzerinnen-Tafeln wollte der Nutzer nirgends mehr.
			# Budget zählt die Fläche weiter.
			var key: int = hash(Vector3(rig["pos"].x, rig["pos"].y, 21.0))
			var dancer := HoloDancer.create(f.piece_node(rig), 1.72, key % HoloDancer.PALETTES.size(),
				float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP)
			if dancer != null:
				dancer.position = Vector3(0.0, 0.15, -0.15)
				HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)
				f.meshes += 1
			else:
				_holo_put(f, _holo_quad(f), avatar, rig, Vector3(0.0, 1.2, 0.0))
	var desk := lay.spot(-lay.hu * 0.3, lay.hv - 0.9, 2.4, 1.7, 0, 8)
	if not desk.is_empty():
		_box(f, Vector3(2.2, 0.75, 0.8), m["metal"], desk, Vector3(0.0, 0.375, 0.4))
		for i in 3:
			_box(f, MONITOR, [m["screen"], _glow(f, GLOW_PINK, 2.0), m["led_green"]][i], desk, Vector3(-0.7 + i * 0.7, 0.98, 0.65))
		_box(f, Vector3(1.2, 0.04, 0.25), m["slit"], desk, Vector3(0.0, 0.77, 0.25))
		_chair(f, desk, Vector3(0.0, 0.0, -0.45), 0.0, -1.0, m["dark"])
	var tower := lay.spot(lay.hu * 0.45, lay.hv - 0.5, 1.6, 0.9, 0, 5)
	if not tower.is_empty():
		_box(f, Vector3(1.4, 1.8, 0.8), m["dark"], tower, Vector3(0.0, 0.9, 0.0))
		for y: float in [0.6, 1.1]:
			_box(f, Vector3(1.2, 0.2, 0.02), m["slit"], tower, Vector3(0.0, y, -0.41))
		_box(f, Vector3(1.2, 0.06, 0.2), m["neon"], tower, Vector3(0.0, 1.83, -0.2))
	for i in int(f.fit(1, 3)):
		var bag: Dictionary = f.at_wall(zone, 0.9, 0.9)
		if bag.is_empty():
			break
		_ball(f, 0.42, 0.6, [m["fabric"], _paint(f, TEAL), m["velvet"]][i], bag, Vector3(0.0, 0.3, 0.0))


# ==============================================================================
#  LABOR
# ==============================================================================

## Inselbank des Nasslabors als ein Stück (L x 2,4 m, 9 + 2 je Meter Meshes): heller Korpus, dunkle Epoxidplatte,
## Reagenzienaufsatz mit leuchtenden Flaschen, Spüle, zwei Kolben, Heizplatte, Hocker im Wechsel auf beiden Seiten.
## holo = über dem Aufsatz schwebt ein Analyse-Hologramm (Kern, Bindungsring, zwei Atome). false = kein Platz.
static func _wet_bench(f, lay: Lay, u: float, v: float, length: float, variant: int, liquids: Array, stool: Material, holo: Material = null) -> bool:
	var bench := lay.spot(u, v, length, 2.4, 0, 8 + int(length) + (4 if holo != null else 0))
	if bench.is_empty():
		return false
	_wet_bench_at(f, bench, length, variant, liquids, stool, holo)
	return true


## Die Bank in einen schon geholten Stellplatz bauen (siehe _wet_bench).
static func _wet_bench_at(f, bench: Dictionary, length: float, variant: int, liquids: Array, stool: Material, holo: Material) -> void:
	var m: Dictionary = f.palette
	if holo != null:
		_holo_ball(f, 0.2, 0.4, holo, bench, Vector3(0.0, 2.2, 0.0))
		_holo_ring(f, 0.5, 0.58, holo, bench, Vector3(0.0, 2.2, 0.0))
		for x: float in [-0.54, 0.54]:
			_holo_ball(f, 0.12, 0.24, holo, bench, Vector3(x, 2.2, 0.0))
	_box(f, Vector3(length, 0.9, 1.2), m["pale"], bench, Vector3(0.0, 0.45, 0.0))
	_box(f, Vector3(length, 0.05, 1.3), m["dark"], bench, Vector3(0.0, 0.925, 0.0))
	_box(f, Vector3(length - 0.6, 0.45, 0.25), m["white"], bench, Vector3(0.0, 1.175, 0.0))
	var bottles := int(length / 1.5) + 1
	for i in bottles:
		_cyl(f, 0.1, 0.3, liquids[(i + variant) % liquids.size()], bench, Vector3((i - (bottles - 1) * 0.5) * 1.2, 1.55, 0.0))
	_box(f, Vector3(0.5, 0.06, 0.4), m["white"], bench, Vector3(-length / 2.0 + 0.5, 0.96, 0.38))
	_ball(f, 0.14, 0.28, liquids[(variant + 1) % liquids.size()], bench, Vector3(length / 2.0 - 0.6, 1.09, -0.38))
	_box(f, Vector3(0.35, 0.3, 0.35), m["dark"], bench, Vector3(length / 2.0 - 0.5, 1.1, 0.38))
	_box(f, Vector3(0.25, 0.04, 0.25), m["led_amber"], bench, Vector3(length / 2.0 - 0.5, 1.27, 0.38))
	for i in int(length / 2.0):
		var x := (i - (int(length / 2.0) - 1) * 0.5) * 2.0
		_stool(f, bench, Vector3(x, 0.0, 0.95 if (i + variant) % 2 == 0 else -0.95), stool)


## NASSLABOR: Inselbänke mit dunkler Epoxidplatte, in der Mitte ein Reagenzienaufsatz mit leuchtenden Flaschen
## in vier Farben, Spüle, Kolben, Heizplatte. Jede Zeile besteht aus langen und kurzen Bänken im Wechsel, die
## Nachbarzeile beginnt mit der anderen Länge – die Quergänge springen also von Zeile zu Zeile. Hinten
## Wandregale verschiedener Höhe, vorn eine gelbe Notdusche. Über EINER Bank schwebt ein Analyse-Hologramm.
static func _lab_wet(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var holo := _holo_shared(f, "solid", filler)
	var liquids: Array = [m["tank"], _glow(f, GLOW_PINK, 2.0), m["led_amber"], _glow(f, GLOW_ICE, 2.0)]
	var stool: Material = _paint(f, _pick(f, [TEAL, ORANGE]))
	var lengths: Array = [2.0, 3.0, 4.5, 6.0]
	# Flache Zone (unter 4,8 m, etwa der Rest neben dem Aufzug): eine Bankzeile in der Mitte, keine Wandregale –
	# sonst lag die Bank hinter der Zonenkante und die Zone blieb bis auf die Regale leer
	var shallow := lay.hv * 2.0 < 4.8
	var rows := 1 if shallow else clampi(int((lay.hv * 2.0 - 0.4) / 3.4), 1, 5)
	lay.decal(lay.hu - 0.75, -lay.hv + 0.75, 1.0, 1.0, _paint(f, YELLOW))
	for row in rows:
		var room := lay.hu * 2.0 - 0.6
		var u := -lay.hu + 0.3
		var v := 0.0 if shallow else lay.hv - 2.3 - row * 3.4
		var segment := row % 2
		var tries := 0
		while room >= 2.0 and tries < 12:
			tries += 1
			if room < lay.hu * 2.0 - 0.6 and _chance(f, 0.12):
				break
			var piece := _row_piece(lay, u, v, room, 6.0 if segment % 2 == 0 else 3.0, lengths, 2.4, 0, 1.0, 8 + (4 if holo != null else 0))
			if piece.is_empty():
				u += 1.0
				room -= 1.0
				continue
			var length: float = piece["length"]
			_wet_bench_at(f, piece["spot"], length, row + segment, liquids, stool, holo)
			holo = null    # nur die erste Bank, die ihren Platz bekommt
			u += length + 1.4
			room -= length + 1.4
			segment += 1
	var units := 0 if shallow else int((lay.hu * 2.0 - 0.4) / 1.8)
	for i in units:
		if _chance(f, 0.3):
			continue
		var unit := lay.spot((i - (units - 1) * 0.5) * 1.8, lay.hv - 0.3, 1.6, 0.5, 0, 4)
		if unit.is_empty():
			continue
		_box(f, Vector3(1.6, 1.9 if i % 2 == 0 else 1.3, 0.45), m["pale"], unit, Vector3(0.0, 0.95 if i % 2 == 0 else 0.65, 0.0))
		_box(f, Vector3(1.4, 0.25, 0.35), [m["goods_b"], m["goods_c"], m["goods_a"]][i % 3], unit, Vector3(0.0, 2.03 if i % 2 == 0 else 1.43, 0.0))
		_box(f, Vector3(1.4, 0.3, 0.04), liquids[i % liquids.size()], unit, Vector3(0.0, 1.0, -0.24))
	var shower := lay.spot(lay.hu - 0.75, -lay.hv + 0.75, 0.9, 0.9, 0, 2)
	if not shower.is_empty():
		_cyl(f, 0.06, 2.2, _paint(f, YELLOW), shower, Vector3(0.0, 1.1, 0.3))
		_cyl(f, 0.25, 0.08, _paint(f, YELLOW), shower, Vector3(0.0, 2.2, 0.0))
	for i in int(f.fit(2, 2)):
		var bin: Dictionary = f.at_wall(zone, 0.7, 0.7)
		if bin.is_empty():
			break
		_cyl(f, 0.25, 0.7, m["goods_a"] if i == 0 else m["goods_c"], bin, Vector3(0.0, 0.35, 0.0))
		_cyl(f, 0.27, 0.06, m["dark"], bin, Vector3(0.0, 0.73, 0.0))


## TANKFARM: Präparatetanks im Dreiecksverband statt in der Reihe, drei Bauformen (Säule, hohe Säule, flaches
## Becken mit leuchtendem Spiegel) in drei Leuchtfarben, Lücken nach Wurf, unter jeder Reihe eine schimmernde
## Gitterbahn (Bahnen statt einer Fläche: 200 m² Leuchtboden wären ein Farbteppich, kein Akzent). Vorn ein Leitstand mit Blick auf die Tanks und ein Scanner mit Holo-Helix.
static func _lab_tanks(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var glows: Array = [m["tank"], m["tank"], m["tank"], _glow(f, GLOW_PINK, 2.0), _glow(f, GLOW_AMBER, 2.0)]
	var front := 2.2 if lay.hv >= 3.5 else 0.0
	var cols := int((lay.hu * 2.0 - 0.2) / 2.1)
	var rows := int((lay.hv * 2.0 - front - 0.2) / 2.0)
	# Kleine Zone (weniger als drei Tanks im Verband): enger stellen und nur schlanke Säulen – sonst standen auf
	# 30 m² zwei Tanks, und einer davon fiel dem Hindernis zum Opfer
	var dense := cols * rows <= 2
	var pitch_u := 1.8 if dense else 2.1
	var pitch_v := 1.7 if dense else 2.0
	if dense:
		cols = int((lay.hu * 2.0 - 0.2) / pitch_u)
		rows = int((lay.hv * 2.0 - front - 0.2) / pitch_v)
	for row in rows:
		lay.decal(0.0, lay.hv - pitch_v / 2.0 - row * pitch_v, lay.hu * 2.0 - 0.5, 1.0, m["grid"])
		for col in cols - (row % 2):
			if cols * rows > 4 and _chance(f, 0.22):
				continue
			var u := (col - (cols - (row % 2) - 1) * 0.5) * pitch_u
			var v := lay.hv - pitch_v / 2.0 - row * pitch_v
			var glow: Material = _pick(f, glows)
			var form: int = 1 + f.rng.randi() % 4 if dense else f.rng.randi() % 5
			var tank := lay.spot(u, v, 1.8 if form == 0 else 1.4, 1.8 if form == 0 else 1.4, 0, 3)
			if tank.is_empty():
				continue
			if form == 0:     # Becken
				_cyl(f, 0.8, 1.0, m["metal"], tank, Vector3(0.0, 0.5, 0.0))
				_cyl(f, 0.7, 0.04, glow, tank, Vector3(0.0, 1.02, 0.0))
				_ball(f, 0.22, 0.3, m["dark"], tank, Vector3(0.15, 1.05, -0.1))
			else:
				var height := 2.4 if form == 1 else 1.6
				_cyl(f, 0.6, 0.3, m["metal"], tank, Vector3(0.0, 0.15, 0.0))
				_cyl(f, 0.45, height, glow, tank, Vector3(0.0, 0.3 + height / 2.0, 0.0))
				_cyl(f, 0.36, 0.2, m["metal"], tank, Vector3(0.0, 0.4 + height, 0.0))
	if front > 0.0:
		var desk := lay.spot(-lay.hu * 0.4, -lay.hv + 0.95, 2.4, 1.7, 0, 8)
		if not desk.is_empty():
			_box(f, Vector3(2.2, 0.75, 0.8), m["metal"], desk, Vector3(0.0, 0.375, 0.4))
			_box(f, Vector3(2.0, 0.3, 0.25), m["dark"], desk, Vector3(0.0, 0.9, 0.65))
			for i in 3:
				_box(f, MONITOR, [m["screen"], m["led_green"], _glow(f, GLOW_PINK, 2.0)][i], desk, Vector3(-0.7 + i * 0.7, 1.23, 0.65))
			_box(f, Vector3(1.4, 0.04, 0.2), m["slit"], desk, Vector3(0.0, 0.77, 0.2))
			_chair(f, desk, Vector3(0.0, 0.0, -0.45), 0.0, -1.0, m["dark"])
		var pad := lay.spot(lay.hu * 0.45, -lay.hv + 1.0, 1.6, 1.6, 0, 10)
		if not pad.is_empty():
			var holo := _holo(f, "solid")
			_holo_pad(f, pad, Vector3.ZERO, m["tank"])
			for i in 6:     # Doppelhelix: zwei gegenläufige Kugelreihen
				var angle := i * 1.1
				_holo_ball(f, 0.12, 0.24, holo, pad, Vector3(cos(angle) * 0.35, 0.8 + i * 0.3, sin(angle) * 0.35))
				_holo_ball(f, 0.12, 0.24, holo, pad, Vector3(-cos(angle) * 0.35, 0.8 + i * 0.3, -sin(angle) * 0.35))
			_holo_ring(f, 0.5, 0.58, holo, pad, Vector3(0.0, 0.6, 0.0))
			_holo_ring(f, 0.5, 0.58, holo, pad, Vector3(0.0, 2.6, 0.0))


## Wand eines Reinraumzelts als eigenes Stück: halbhoher Vorhang, darüber in 2,4 m ein leuchtender Rahmenholm;
## posts = mit Eckpfosten (nur Vorder- und Rückwand tragen sie, sonst stünden in jeder Ecke zwei).
static func _tent_wall(f, lay: Lay, u: float, v: float, length: float, along_u: bool, posts: bool) -> void:
	var spot := lay.spot(u, v, length, 0.2, 0 if along_u else 1, 4)
	if spot.is_empty():
		return
	var m: Dictionary = f.palette
	_box(f, Vector3(length, 1.0, 0.06), m["glass"], spot, Vector3(0.0, 0.5, 0.0))
	_box(f, Vector3(length, 0.12, 0.2), m["cold"], spot, Vector3(0.0, 2.4, 0.0))
	if posts:
		for x: float in [-length / 2.0 + 0.08, length / 2.0 - 0.08]:
			_box(f, Vector3(0.14, 2.34, 0.14), m["metal"], spot, Vector3(x, 1.17, 0.0))


## REINRAUMZELT: leuchtender Rahmen in 2,4 m Höhe über halbhohen Folienwänden, innen weißer Boden und ein
## optischer Tisch mit Laserstrecke; der Eingang liegt vorn in der Mitte, davor eine blaue Klebematte, eine
## Umkleidebank und weiße Anzugspinde. Die Farbe des Themas ist Weiß – der hellste Fleck der Etage.
static func _lab_cleanroom(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var tu := clampf(snappedf(lay.hu * 2.0 - 1.2, 0.5), 3.5, 7.0)
	var tv := clampf(snappedf(lay.hv * 2.0 - 3.2, 0.5), 3.0, 5.0)
	var cv := minf(0.8, lay.hv - tv / 2.0 - 0.15)
	lay.decal(0.0, cv, tu - 0.5, tv - 0.5, m["white"])
	lay.decal(0.0, cv - tv / 2.0 - 0.8, 1.5, 1.0, m["goods_b"])
	_tent_wall(f, lay, 0.0, cv + tv / 2.0, tu, true, true)
	_tent_wall(f, lay, -tu / 2.0, cv, tv - 0.5, false, false)
	_tent_wall(f, lay, tu / 2.0, cv, tv - 0.5, false, false)
	var stub := snappedf(tu * 0.3, 0.25)
	for side: float in [-1.0, 1.0]:
		_tent_wall(f, lay, side * (tu / 2.0 - stub / 2.0), cv - tv / 2.0, stub, true, true)
	var table := lay.spot(-0.2 if tu >= 5.5 else 0.0, cv + 0.2, 2.6, 1.6, 0, 9)
	if not table.is_empty():
		var beam: Material = _glow(f, GLOW_RED if _chance(f, 0.5) else GLOW_GREEN, 2.5)
		_box(f, Vector3(2.4, 0.8, 1.2), m["dark"], table, Vector3(0.0, 0.4, 0.0))
		_box(f, Vector3(2.3, 0.04, 1.1), m["metal"], table, Vector3(0.0, 0.82, 0.0))
		_box(f, Vector3(1.8, 0.04, 0.2), beam, table, Vector3(-0.1, 0.86, -0.2))
		for x: float in [-0.9, -0.2, 0.6]:
			_box(f, Vector3(0.2, 0.25, 0.3), m["dark"], table, Vector3(x, 0.965, -0.2))
		_box(f, Vector3(0.35, 0.5, 0.45), m["white"], table, Vector3(0.8, 1.09, 0.3))
		_box(f, Vector3(0.2, 0.04, 0.2), m["cold"], table, Vector3(0.8, 1.36, 0.3))
		_box(f, Vector3(0.4, 0.3, 0.3), m["goods_c"], table, Vector3(-0.7, 0.99, 0.35))
	if tu >= 5.5:
		var stocker := lay.spot(tu / 2.0 - 0.6, cv, 1.0, 0.7, 1, 3)
		if not stocker.is_empty():
			_cabinet(f, stocker, Vector3.ZERO, m["white"], m["cold"], m["led_green"])
	var bench := lay.spot(-tu / 2.0 + 1.0, cv - tv / 2.0 - 1.2, 1.8, 0.5, 2, 1)
	if not bench.is_empty():
		_box(f, Vector3(1.7, 0.45, 0.45), m["pale"], bench, Vector3(0.0, 0.225, 0.0))
	var lockers := int(minf(tu / 2.0 - 1.0, 3.0) / 0.65)
	for i in lockers:
		var locker := lay.spot(tu / 2.0 - 0.4 - i * 0.65, -lay.hv + 0.35, 0.5, 0.55, 2, 2)
		if locker.is_empty():
			continue
		_box(f, Vector3(0.48, 1.9, 0.5), m["white"], locker, Vector3(0.0, 0.95, 0.0))
		_ball(f, 0.2, 0.36, m["goods_b"] if i % 2 == 0 else m["cold"], locker, Vector3(0.0, 2.05, 0.0))
	var totem := lay.spot(-tu / 2.0 - 0.45, cv - tv / 2.0 + 0.3, 0.5, 0.5, 0, 3)
	if not totem.is_empty():
		_totem(f, totem, Vector3.ZERO, [m["led_green"], m["cold"]])


## ABZUGSWAND: eine Zeile Abzüge mit verschiedenfarbig erleuchteten Scheiben unter einem durchlaufenden
## Abluftrohr, eine Lücke mit Gasflaschen, an der Seite gelbe und blaue Gefahrstoffschränke, vorn Fässer in
## einer Auffangwanne und Laborwagen. Hoch hinten, flach vorn – die Silhouette ist ein Pultdach.
static func _lab_fume(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var sashes: Array = [m["glass"], _glow(f, GLOW_AMBER, 1.25), _glow(f, GLOW_GREEN, 1.25), m["glass"]]
	var count := mini(int((lay.hu * 2.0 - 0.2) / 1.8), 12)
	var gas_at: int = f.rng.randi() % maxi(count, 1)
	for i in count:
		var u := (i - (count - 1) * 0.5) * 1.8
		if i == gas_at and count > 2:
			var gas := lay.spot(u, lay.hv - 0.3, 1.2, 0.5, 0, 4)
			if not gas.is_empty():
				for k in 3:
					_cyl(f, 0.12, 1.4, [m["goods_a"], m["goods_b"], m["goods_c"]][k], gas, Vector3(-0.35 + k * 0.35, 0.7, 0.0))
				_box(f, Vector3(1.1, 0.1, 0.4), m["metal"], gas, Vector3(0.0, 1.0, 0.0))
			continue
		var hood := lay.spot(u, lay.hv - 0.5, 1.6, 0.9, 0, 5)
		if hood.is_empty():
			continue
		_box(f, Vector3(1.5, 2.2, 0.8), m["pale"], hood, Vector3(0.0, 1.1, 0.05))
		_box(f, Vector3(1.3, 0.9, 0.04), sashes[i % sashes.size()], hood, Vector3(0.0, 1.2, -0.37))
		_box(f, Vector3(1.3, 0.06, 0.2), m["cold"], hood, Vector3(0.0, 2.23, -0.25))
		_cyl(f, 0.25, 1.8, m["metal"], hood, Vector3(0.0, 2.5, 0.15), true)
		_ball(f, 0.12, 0.24, _pick(f, [m["tank"], _glow(f, GLOW_PINK, 2.0)]), hood, Vector3(0.3, 0.95, -0.2))
	var bench_len := _fit_len(lay.hu * 2.0 - 4.5, [2.0, 3.0, 4.5, 6.0])
	var benches := clampi(int((lay.hv * 2.0 - 3.4) / 3.4), 0, 3) if bench_len > 0.0 else 0
	for i in benches:
		_wet_bench(f, lay, -0.3 + (0.9 if i % 2 == 1 else -0.6), lay.hv - 3.4 - i * 3.4, bench_len if i % 2 == 0 else maxf(bench_len - 1.5, 2.0), i + 1,
			[m["tank"], m["led_amber"], _glow(f, GLOW_PINK, 2.0)], m["dark"])
	var lockers := clampi(int((lay.hv * 2.0 - 2.4) / 1.15), 0, 4)
	for i in lockers:
		var locker := lay.spot(-lay.hu + 0.3, lay.hv - 1.8 - i * 1.15, 1.0, 0.55, 3, 2)
		if locker.is_empty():
			continue
		_box(f, Vector3(1.0, 1.9 if i % 2 == 0 else 1.2, 0.5), _paint(f, YELLOW) if i % 3 != 2 else m["goods_b"], locker, Vector3(0.0, 0.95 if i % 2 == 0 else 0.6, 0.0))
		_box(f, Vector3(0.3, 0.3, 0.04), m["led_amber"], locker, Vector3(0.0, 0.9, -0.27))
	var bund := lay.spot(lay.hu - 1.1, -lay.hv + 1.1, 1.8, 1.8, 0, 6)
	if not bund.is_empty():
		_box(f, Vector3(1.7, 0.15, 1.7), m["dark"], bund, Vector3(0.0, 0.075, 0.0))
		for k in 3 + int(_chance(f, 0.5)):
			var at: Vector3 = [Vector3(-0.4, 0.0, 0.4), Vector3(0.4, 0.0, 0.35), Vector3(-0.35, 0.0, -0.4), Vector3(0.4, 0.0, -0.4)][k]
			_cyl(f, 0.28, 0.85, [m["goods_a"], _paint(f, YELLOW), m["goods_b"], m["metal"]][k], bund, at + Vector3(0.0, 0.575, 0.0))
		_cyl(f, 0.22, 0.04, m["led_green"], bund, Vector3(-0.4, 1.02, 0.4))
	for i in int(f.fit(4, 1 + int(zone.get_area() / 45.0))):
		var cart: Dictionary = f.island(zone, 1.0, 0.7)
		if cart.is_empty():
			break
		_lab_cart(f, cart)
	var wash: Dictionary = f.at_wall(zone, 0.9, 0.6)
	if not wash.is_empty() and int(f.fit(3, 1)) > 0:
		_box(f, Vector3(0.8, 0.85, 0.5), m["metal"], wash, Vector3(0.0, 0.425, 0.0))
		_box(f, Vector3(0.6, 0.12, 0.4), m["white"], wash, Vector3(0.0, 0.91, 0.0))
		_box(f, Vector3(0.6, 0.3, 0.04), m["led_green"], wash, Vector3(0.0, 1.6, 0.2))


## ZENTRIFUGENINSEL: eine mannshohe Bodenzentrifuge mit Leuchtkranz und kreiselndem Holo-Rotor, ringsum
## Arbeitsbänke mit Tischgeräten (nicht alle vier – der Ring bleibt offen), in den Ecken Dewar, Tonne, Hocker.
static func _lab_centrifuge(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var holo := _holo(f, "gyro")
	var lids: Array = [m["slit"], m["led_amber"], m["tank"]]
	var count := maxi(1, int((lay.hu * 2.0 + 1.0) / 8.5))
	for i in count:
		var cu := (i - (count - 1) * 0.5) * 8.5
		var cv := 0.0 if count == 1 else (0.5 if i % 2 == 0 else -0.5)
		var core := lay.spot(cu, cv, 2.6, 2.6, 0, 8)
		if core.is_empty():
			continue
		_cyl(f, 1.1, 0.9, m["pale"], core, Vector3(0.0, 0.45, 0.0))
		_cyl(f, 0.9, 0.08, m["dark"], core, Vector3(0.0, 0.94, 0.0))
		_ring(f, 0.9, 1.1, m["slit"], core, Vector3(0.0, 0.95, 0.0))
		_box(f, Vector3(0.3, 1.3, 0.3), m["metal"], core, Vector3(1.05, 0.65, -1.05))
		_box(f, Vector3(0.3, 0.04, 0.3), m["screen"], core, Vector3(1.05, 1.32, -1.05))
		_holo_ring(f, 0.6, 0.72, holo, core, Vector3(0.0, 2.1, 0.0))
		_holo_ball(f, 0.3, 0.6, holo, core, Vector3(0.0, 2.1, 0.0))
		var open: int = f.rng.randi() % 4
		for k in 4:
			if k == open:
				continue
			var du := -3.0 if k == 1 else (3.0 if k == 3 else 0.0)
			var dv := -3.0 if k == 0 else (3.0 if k == 2 else 0.0)
			var bench := lay.spot(cu + du, cv + dv, 2.4, 0.9, k, 7)
			if bench.is_empty():
				continue
			_box(f, Vector3(2.4, 0.9, 0.8), m["pale"], bench, Vector3(0.0, 0.45, 0.0))
			for x: float in [-0.7, 0.1]:
				_cyl(f, 0.25, 0.3, m["metal"], bench, Vector3(x, 1.05, 0.1))
				_cyl(f, 0.2, 0.04, lids[(k + int(x > 0.0)) % lids.size()], bench, Vector3(x, 1.22, 0.1))
			_box(f, MONITOR, m["screen"], bench, Vector3(0.85, 1.08, 0.25))
			_box(f, Vector3(0.4, 0.25, 0.3), m["goods_b"], bench, Vector3(0.85, 1.025, -0.15))
		for k in 4:
			var corner := lay.spot(cu + (2.7 if k % 2 == 0 else -2.7), cv + (2.7 if k < 2 else -2.7), 0.8, 0.8, 0, 3)
			if corner.is_empty() or _chance(f, 0.3):
				continue
			match (k + i) % 3:
				0:
					_cyl(f, 0.35, 1.0, m["pale"], corner, Vector3(0.0, 0.5, 0.0))
					_cyl(f, 0.18, 0.06, m["fridge"], corner, Vector3(0.0, 1.03, 0.0))
				1:
					_cyl(f, 0.28, 0.8, m["goods_a"], corner, Vector3(0.0, 0.4, 0.0))
					_cyl(f, 0.3, 0.06, m["dark"], corner, Vector3(0.0, 0.83, 0.0))
				2:
					_stool(f, corner, Vector3.ZERO, m["dark"])


## KRYOLAGER: eine Wand weißer Tiefkühlschränke mit eisblauen Statusplatten (einer im roten Alarm), ein liegender
## Stickstofftank, ein Feld aus Dewargefäßen auf frostig schimmerndem Boden, vorn Kryokapseln mit leuchtender
## Glashaube und eine Holo-Schneeflocke. Alles weiß und eisblau – das Gegenstück zur warmen Tankfarm.
static func _lab_cryo(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var ice: Material = _glow(f, GLOW_ICE, 2.0)
	var alarm_red: Material = _glow(f, GLOW_RED, 2.5)
	var field_u := -maxf(lay.hu - 2.8, 0.0) * 0.6
	var field_su := snappedf(minf(lay.hu * 2.0 - 1.0, 5.0), 0.5)
	var field_sv := snappedf(minf(lay.hv * 2.0 - 3.5, 4.0), 0.5)
	lay.decal(field_u, 0.2, field_su, field_sv, _glow(f, GLOW_ICE, 0.75))
	var freezers := mini(int((lay.hu * 2.0 - 0.4) / 1.15), 8)
	var alarm: int = f.rng.randi() % maxi(freezers, 1)
	for i in freezers:
		var freezer := lay.spot((i - (freezers - 1) * 0.5) * 1.15, lay.hv - 0.45, 0.95, 0.85, 0, 3)
		if freezer.is_empty():
			continue
		_box(f, Vector3(0.9, 2.0 if i % 3 != 1 else 1.5, 0.8), m["white"], freezer, Vector3(0.0, 1.0 if i % 3 != 1 else 0.75, 0.0))
		_box(f, Vector3(0.5, 0.04, 0.3), alarm_red if i == alarm else ice, freezer, Vector3(0.0, 2.02 if i % 3 != 1 else 1.52, -0.1))
		_box(f, Vector3(0.2, 1.2, 0.04), m["fridge"], freezer, Vector3(0.25, 0.9, -0.42))
	var bulk := lay.spot(lay.hu - 1.0, -0.2, 3.4, 1.8, 1, 5)
	if not bulk.is_empty():
		_cyl(f, 0.8, 3.0, m["white"], bulk, Vector3(0.0, 1.1, 0.0), true)
		_cyl(f, 0.82, 0.4, m["goods_b"], bulk, Vector3(0.6, 1.1, 0.0), true)
		for x: float in [-1.0, 1.0]:
			_box(f, Vector3(0.3, 0.5, 1.4), m["dark"], bulk, Vector3(x, 0.25, 0.0))
		_box(f, LED, ice, bulk, Vector3(-1.2, 1.2, -0.8))
	var cols := int(field_su / 1.1)
	var rows := int(field_sv / 1.0)
	for row in rows:
		for col in cols - (row % 2):
			if _chance(f, 0.3):
				continue
			var dewar := lay.spot(field_u + (col - (cols - (row % 2) - 1) * 0.5) * 1.1, 0.2 + (row - (rows - 1) * 0.5) * 1.0, 0.85, 0.85, 0, 3)
			if dewar.is_empty():
				continue
			_cyl(f, 0.35, 1.0 if (row + col) % 3 != 0 else 0.7, m["pale"], dewar, Vector3(0.0, 0.5 if (row + col) % 3 != 0 else 0.35, 0.0))
			_cyl(f, 0.18, 0.06, ice, dewar, Vector3(0.0, 1.03 if (row + col) % 3 != 0 else 0.73, 0.0))
	var pods := clampi(int((lay.hu * 2.0 - 2.4) / 2.7), 0, 3)
	for i in pods:
		var pod := lay.spot(-lay.hu + 1.4 + i * 2.7, -lay.hv + 0.75, 2.4, 1.2, 2, 4)
		if pod.is_empty():
			continue
		_box(f, Vector3(2.2, 0.4, 1.0), m["dark"], pod, Vector3(0.0, 0.2, 0.0))
		_cyl(f, 0.45, 1.9, m["fridge"], pod, Vector3(0.0, 0.5, 0.0), true)
		_box(f, Vector3(0.15, 0.8, 1.0), m["metal"], pod, Vector3(1.08, 0.6, 0.0))
		_box(f, LED, m["led_green"] if _chance(f, 0.7) else m["led_amber"], pod, Vector3(1.08, 1.05, 0.0))
	var pad := lay.spot(lay.hu - 0.9, -lay.hv + 0.9, 1.4, 1.4, 0, 6)
	if not pad.is_empty():
		var holo := _holo(f, "solid")
		_holo_pad(f, pad, Vector3.ZERO, ice)
		_holo_ring(f, 0.45, 0.55, holo, pad, Vector3(0.0, 1.5, 0.0))
		_holo_ball(f, 0.2, 0.4, holo, pad, Vector3(0.0, 1.5, 0.0))
		_holo_box(f, Vector3(1.0, 0.08, 0.08), holo, pad, Vector3(0.0, 1.5, 0.0))
		_holo_box(f, Vector3(0.08, 1.0, 0.08), holo, pad, Vector3(0.0, 1.5, 0.0))


## ROBOTERZELLE: ein orangefarbener Knickarm mit glimmenden Gelenken und Schweißfunken über einem Werkstück,
## in einem gelb gerahmten Warnfeld hinter halbhohem Glas mit Bernsteinkante (eine Ecke offen); draußen
## Zuführband mit Teilen, Schaltschrank mit Rundumleuchte, Kleinteilekästen in drei Farben.
static func _lab_robot(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var orange: Material = _paint(f, ORANGE)
	var cu := clampf(snappedf(lay.hu * 2.0 - 3.0, 0.5), 3.5, 6.0)
	var cv := clampf(snappedf(lay.hv * 2.0 - 2.5, 0.5), 3.5, 5.0)
	var mid_u := -minf(0.7, lay.hu - cu / 2.0 - 0.3)
	var mid_v := minf(0.5, lay.hv - cv / 2.0 - 0.3)
	if lay.decal(mid_u, mid_v, cu, cv, _paint(f, YELLOW)):
		lay.decal(mid_u, mid_v, cu - 1.0, cv - 1.0, m["dark"], DECAL_TOP)
	var edge: Material = m["led_amber"]
	_glass_wall(f, lay, mid_u, mid_v + cv / 2.0, cu, true, edge)
	_glass_wall(f, lay, mid_u - cu / 2.0, mid_v, cv - 0.5, false, edge)
	_glass_wall(f, lay, mid_u + cu / 2.0, mid_v + cv / 2.0 - 0.25 - snappedf(cv * 0.4, 0.25) / 2.0, snappedf(cv * 0.4, 0.25), false, edge)
	var robot := lay.spot(mid_u, mid_v, 2.4, 2.4, 0, 11)
	if not robot.is_empty():
		_cyl(f, 0.5, 0.4, orange, robot, Vector3(-0.4, 0.2, 0.0))
		_cyl(f, 0.25, 1.3, orange, robot, Vector3(-0.4, 1.05, 0.0))
		_box(f, Vector3(0.5, 0.5, 0.5), m["dark"], robot, Vector3(-0.4, 1.85, 0.0))
		_box(f, Vector3(1.4, 0.3, 0.3), orange, robot, Vector3(0.3, 1.9, 0.0))
		_box(f, Vector3(0.25, 0.9, 0.25), orange, robot, Vector3(0.85, 1.4, 0.0))
		_box(f, Vector3(0.4, 0.15, 0.4), m["dark"], robot, Vector3(0.85, 0.88, 0.0))
		_ball(f, 0.14, 0.28, m["led_amber"], robot, Vector3(-0.4, 1.85, -0.3))
		_ball(f, 0.12, 0.24, _glow(f, GLOW_ICE, 3.0), robot, Vector3(0.85, 0.74, 0.0))
		_box(f, Vector3(0.7, 0.6, 0.9), m["metal"], robot, Vector3(0.8, 0.3, 0.0))
		_box(f, Vector3(0.5, 0.1, 0.6), m["goods_b"], robot, Vector3(0.8, 0.65, 0.0))
	var belt := lay.spot(mid_u + cu / 2.0 + 0.9, mid_v - 0.6, 3.0, 0.9, 1, 6)
	if not belt.is_empty():
		_box(f, Vector3(3.0, 0.6, 0.5), m["metal"], belt, Vector3(0.0, 0.3, 0.0))
		_box(f, Vector3(3.0, 0.08, 0.6), m["dark"], belt, Vector3(0.0, 0.64, 0.0))
		for i in 3:
			_box(f, Vector3(0.4, 0.2, 0.4), [m["goods_b"], m["goods_c"], m["goods_b"]][i], belt, Vector3(-1.0 + i * 0.95, 0.78, 0.0))
		_box(f, Vector3(2.8, 0.06, 0.2), m["led_amber"], belt, Vector3(0.0, 0.5, -0.36))
	var cabinet := lay.spot(mid_u - cu / 2.0 + 0.6, mid_v - cv / 2.0 - 0.6, 1.0, 0.7, 2, 5)
	if not cabinet.is_empty():
		_cabinet(f, cabinet, Vector3.ZERO, m["pale"], m["led_amber"], m["led_green"])
		_cyl(f, 0.06, 0.4, m["metal"], cabinet, Vector3(-0.3, 2.1, 0.0))
		_cyl(f, 0.14, 0.2, _glow(f, GLOW_AMBER, 3.0), cabinet, Vector3(-0.3, 2.4, 0.0))
	var bins := lay.spot(mid_u + 0.8, mid_v - cv / 2.0 - 0.5, 1.8, 0.6, 2, 5)
	if not bins.is_empty():
		_box(f, Vector3(1.7, 0.9, 0.5), m["metal"], bins, Vector3(0.0, 0.45, 0.0))
		for i in 3:
			_box(f, Vector3(0.5, 0.25, 0.45), [m["goods_a"], m["goods_c"], m["goods_b"]][i], bins, Vector3(-0.56 + i * 0.56, 1.025, 0.0))
	_greenery(f, zone, 1)


## HOLO-MOLEKÜL: ein rundes Podest mit Leuchtkranz, darüber ein großes schwebendes Molekül (Ring aus sechs
## Atomen, Kreuz oder Helix – gewürfelt), im Halbkreis davor Stehpulte mit liegenden Leuchtschirmen, hinten
## eine Datenwand. Der Blickfang des Labors: selten, aber aus jeder Zoomstufe zu sehen.
static func _lab_molecule(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo(f, "solid")
	var cv := minf(0.6, maxf(lay.hv - 3.0, 0.0))
	var dais := lay.spot(0.0, cv, 3.4, 3.4, 0, 14)
	if not dais.is_empty():
		_cyl(f, 1.6, 0.2, m["dark"], dais, Vector3(0.0, 0.1, 0.0))
		_ring(f, 1.3, 1.5, m["neon"], dais, Vector3(0.0, 0.22, 0.0))
		_cyl(f, 0.5, 0.04, m["tank"], dais, Vector3(0.0, 0.22, 0.0))
		_holo_ball(f, 0.45, 0.9, holo, dais, Vector3(0.0, 2.1, 0.0))
		match f.rng.randi() % 3:
			0:    # Ring aus sechs Atomen, der Torus ist die Bindung
				_holo_ring(f, 0.95, 1.05, holo, dais, Vector3(0.0, 2.1, 0.0))
				for i in 6:
					_holo_ball(f, 0.22, 0.44, holo, dais, Vector3(cos(i * PI / 3.0), 2.1, sin(i * PI / 3.0)))
			1:    # Kreuz: Bindungen entlang x und senkrecht
				for x: float in [-1.0, 1.0]:
					_holo_ball(f, 0.25, 0.5, holo, dais, Vector3(x, 2.1, 0.0))
					_holo_cyl(f, 0.06, 0.5, holo, dais, Vector3(x * 0.6, 2.1, 0.0), true)
				_holo_ball(f, 0.25, 0.5, holo, dais, Vector3(0.0, 3.1, 0.0))
				_holo_cyl(f, 0.06, 0.5, holo, dais, Vector3(0.0, 2.65, 0.0))
				_holo_ball(f, 0.2, 0.4, holo, dais, Vector3(0.0, 2.1, 0.9))
				_holo_ball(f, 0.2, 0.4, holo, dais, Vector3(0.0, 2.1, -0.9))
			2:    # Helix um eine Achse
				_holo_cyl(f, 0.06, 2.4, holo, dais, Vector3(0.0, 2.1, 0.0))
				for i in 7:
					_holo_ball(f, 0.18, 0.36, holo, dais, Vector3(cos(i * 0.9) * 0.8, 1.0 + i * 0.35, sin(i * 0.9) * 0.8))
	for k in 5:
		if k != 2 and _chance(f, 0.25):
			continue
		var angle := -PI / 2.0 + (k - 2) * 0.63
		var lectern := lay.spot(cos(angle) * 2.9, cv + sin(angle) * 2.9, 0.9, 0.9, 0 if absf(cos(angle)) < 0.8 else (3 if cos(angle) > 0.0 else 1), 3)
		if lectern.is_empty():
			continue
		_box(f, Vector3(0.5, 1.0, 0.4), m["dark"], lectern, Vector3(0.0, 0.5, 0.15))
		_box(f, Vector3(0.7, 0.05, 0.5), m["screen"] if k % 2 == 0 else m["tank"], lectern, Vector3(0.0, 1.03, 0.15))
		_stool(f, lectern, Vector3(0.0, 0.0, -0.25), m["pale"])
	var width := _fit_len(lay.hu * 2.0 - 1.0, [3.0, 4.0, 6.0])
	if width > 0.0 and lay.hv - cv >= 2.6:
		var wall := lay.spot(0.0, lay.hv - 0.3, width, 0.5, 0, 1 + int(width) * 2)
		if not wall.is_empty():
			_monitor_wall(f, wall, width, [_glow(f, GLOW_GREEN, 1.5), m["cold"], _glow(f, GLOW_PINK, 1.5), m["dance_c"]])
	_greenery(f, zone, 2)


## ZUCHTREGALE: Etagenregale voller Grün unter magentafarbenen Wuchslichtleisten (oben liegt ein Leuchtstreifen
## über dem Grün, von oben also Pink auf Grün), versetzt und verschieden lang, unter jedem ein rosa Lichtschein;
## daneben ein Nährstoffbecken mit grün leuchtendem Spiegel, Rohre und Fässer.
static func _lab_grow(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var pink: Material = _glow(f, GLOW_PINK, 2.5)
	var lengths: Array = [2.0, 3.0, 4.0, 6.0]
	var rows := clampi(int((lay.hv * 2.0 + 1.3) / 2.7), 1, 5)
	var vat_u := lay.hu - 1.2
	var spill: Material = _glow(f, GLOW_PINK, 0.75)
	for row in rows:
		var v := (row - (rows - 1) * 0.5) * 2.7
		var room := lay.hu * 2.0 - 0.4 - (2.6 if lay.hu >= 3.5 else 0.0)
		var u := -lay.hu + 0.2
		var segment := 0
		while room >= 2.0 and segment < 4:
			var length := _fit_len(room, lengths) if (row + segment) % 2 == 0 else _fit_len(minf(room, 3.0), lengths)
			if room < lay.hu * 2.0 - 3.0 and _chance(f, 0.15):
				u += length + 0.4
				room -= length + 0.4
				segment += 1
				continue
			lay.decal(u + length / 2.0, v, length, 1.5, spill)
			var rack := lay.spot(u + length / 2.0, v, length, 0.9, 0, 10)
			u += length + 0.4
			room -= length + 0.4
			segment += 1
			if rack.is_empty():
				continue
			for x: float in [-length / 2.0 + 0.04, length / 2.0 - 0.04]:
				_box(f, Vector3(0.08, 2.2, 0.8), m["metal"], rack, Vector3(x, 1.1, 0.0))
			for level in 3:
				var y := 0.4 + level * 0.7
				_box(f, Vector3(length, 0.05, 0.8), m["dark"], rack, Vector3(0.0, y, 0.0))
				_box(f, Vector3(length - 0.4, 0.25, 0.55), m["plant"], rack, Vector3(0.0, y + 0.15, 0.0))
				if level == 2:
					_box(f, Vector3(length - 0.2, 0.05, 0.2), pink, rack, Vector3(0.0, y - 0.06, 0.0))
			_box(f, Vector3(length - 0.2, 0.05, 0.25), pink, rack, Vector3(0.0, 2.2, 0.0))
	if lay.hu >= 3.5:
		var vat := lay.spot(vat_u, lay.hv * 0.4, 1.9, 1.9, 0, 5)
		if not vat.is_empty():
			_cyl(f, 0.85, 1.2, m["metal"], vat, Vector3(0.0, 0.6, 0.0))
			_cyl(f, 0.75, 0.04, _glow(f, GLOW_GREEN, 1.5), vat, Vector3(0.0, 1.22, 0.0))
			_cyl(f, 0.08, 1.7, m["pipe"], vat, Vector3(0.0, 1.5, 0.6), true)
			_cyl(f, 0.08, 1.0, m["pipe"], vat, Vector3(-0.8, 1.0, 0.6))
		for i in 3:
			var drum := lay.spot(vat_u + (0.45 if i % 2 == 0 else -0.35), -lay.hv * 0.3 - i * 0.85, 0.7, 0.7, 0, 2)
			if drum.is_empty():
				continue
			_cyl(f, 0.28, 0.85, m["plant"] if i != 1 else _paint(f, YELLOW), drum, Vector3(0.0, 0.425, 0.0))
			_cyl(f, 0.2, 0.04, m["led_green"], drum, Vector3(0.0, 0.87, 0.0))


## SEZIERTHEATER: ein Stahltisch mit Präparat unter einem leuchtenden Lampenring, darüber ein liegendes
## Holo-Scanbild; an drei Seiten zweistufige Zuschauerränge mit Leuchtkante (ein Amphitheater aus Stufen),
## vorn Instrumentenwagen, Monitorsäulen und rote Abfalltonnen auf hellem Fliesenboden.
static func _lab_dissect(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var cv := minf(0.4, maxf(lay.hv - 3.6, 0.0))
	lay.decal(0.0, cv, 4.0, 3.5, m["white"])
	var table := lay.spot(0.0, cv, 2.4, 1.4, 0, 9)
	if not table.is_empty():
		_box(f, Vector3(0.5, 0.8, 0.5), m["metal"], table, Vector3(0.0, 0.4, 0.0))
		_box(f, Vector3(2.0, 0.08, 0.8), m["metal"], table, Vector3(0.0, 0.84, 0.0))
		_box(f, Vector3(1.5, 0.2, 0.5), m["mint"], table, Vector3(-0.1, 0.98, 0.0))
		_ball(f, 0.14, 0.28, _glow(f, GLOW_RED, 2.5), table, Vector3(0.1, 1.1, 0.0))
		_box(f, Vector3(0.1, 2.4, 0.1), m["metal"], table, Vector3(0.0, 1.2, 0.62))
		_box(f, Vector3(0.1, 0.1, 0.7), m["metal"], table, Vector3(0.0, 2.4, 0.3))
		_ring(f, 0.25, 0.45, m["cold"], table, Vector3(0.0, 2.3, 0.0))
		_holo_put(f, MeshFactory.plane(Vector2(1.5, 1.0)), _holo(f, "scan"), table, Vector3(0.0, 1.6, 0.0))
	# Ränge: k = 0 hinten, 1 und 2 seitlich; die innere Stufe ist niedrig, die äußere hoch
	for tier in 2:
		var reach := 2.3 + tier * 0.9
		for k in 3:
			var length := 3.0 + tier * 1.5 if k == 0 else 2.0 + tier * 1.0
			var step := lay.spot(0.0, cv + reach, length, 0.75, 0, 2) if k == 0 else lay.spot((reach + 0.6) * (1.0 if k == 1 else -1.0), cv, length, 0.75, 1 if k == 1 else 3, 2)
			if step.is_empty():
				continue
			_box(f, Vector3(length, 0.4 + tier * 0.4, 0.75), m["pale"] if tier == 0 else m["metal"], step, Vector3(0.0, 0.2 + tier * 0.2, 0.0))
			_box(f, Vector3(length, 0.05, 0.2), m["neon"], step, Vector3(0.0, 0.43 + tier * 0.4, -0.27))
	for side: float in [-1.0, 1.0]:
		var trolley := lay.spot(side * 1.0, cv - 1.35, 0.9, 0.6, 2, 3)
		if not trolley.is_empty():
			_box(f, Vector3(0.8, 0.85, 0.5), m["metal"], trolley, Vector3(0.0, 0.425, 0.0))
			_box(f, Vector3(0.7, 0.04, 0.4), m["white"], trolley, Vector3(0.0, 0.87, 0.0))
			_box(f, Vector3(0.4, 0.05, 0.2), m["goods_a"] if side > 0.0 else m["slit"], trolley, Vector3(0.0, 0.92, 0.0))
		var column := lay.spot(side * 2.4, cv - 2.4, 0.5, 0.5, 0, 3)
		if not column.is_empty():
			_totem(f, column, Vector3.ZERO, [m["screen"], _glow(f, GLOW_GREEN, 2.0)] if side > 0.0 else [m["led_amber"], m["screen"]])
	for i in int(f.fit(2, 2)):
		var bin: Dictionary = f.at_wall(zone, 0.7, 0.7)
		if bin.is_empty():
			break
		_cyl(f, 0.25, 0.7, m["goods_a"], bin, Vector3(0.0, 0.35, 0.0))
		_cyl(f, 0.27, 0.06, m["white"], bin, Vector3(0.0, 0.73, 0.0))


# ==============================================================================
#  SERVERHALLE
# ==============================================================================

## Rackzeile als ein Stück (7 Meshes): dunkler Korpus, oben ein schmaler Leuchtstreifen (von oben sieht man vor
## allem den Deckel – ein Deckel in voller Tiefe wäre über dem Lichtbudget), vorn zwei 20-cm-Schlitze in der
## Farbe front, hinten einer in der Farbe rear, Endkappen. Front zu -z.
static func _rack_line(f, spot: Dictionary, length: float, front: Material, rear: Material) -> void:
	var m: Dictionary = f.palette
	_box(f, Vector3(length, 2.0, 0.9), m["dark"], spot, Vector3(0.0, 1.0, 0.0))
	_box(f, Vector3(length - 0.2, 0.06, 0.2), front, spot, Vector3(0.0, 2.02, -0.3))
	for k in 2:
		_box(f, Vector3(length - 0.2, 0.2, 0.02), front, spot, Vector3(0.0, 0.7 + k * 0.7, -0.46))
	_box(f, Vector3(length - 0.2, 0.2, 0.02), rear, spot, Vector3(0.0, 1.05, 0.46))
	for x: float in [-length / 2.0 + 0.05, length / 2.0 - 0.05]:
		_box(f, Vector3(0.1, 2.0, 0.92), m["metal"], spot, Vector3(x, 1.0, 0.0))


## KALTGANG-EINHAUSUNG: je zwei Rackzeilen Front an Front, dazwischen ein blau schimmernder Kaltgang mit
## Glastüren an beiden Enden, außen der Warmgang mit Bernsteinschlitzen. Die Einhausungen sind verschieden lang
## und von Paar zu Paar versetzt, ein Klimaschrank steht am Rand – Rechenzentrum, aber kein Raster. Über der
## ersten Einhausung jedes Paars schwebt ein Holo-Statusring mitten über dem Kaltgang.
static func _srv_aisle(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var holo := _holo_shared(f, "solid", filler)
	var amber: Material = _glow(f, GLOW_AMBER, 2.5)
	var ice: Material = _glow(f, GLOW_ICE, 0.75)
	var lengths: Array = [2.0, 3.0, 4.5, 6.0]
	var pairs := clampi(int((lay.hv * 2.0 + 1.4) / 4.6), 1, 4)
	for pair in pairs:
		var v := (pair - (pairs - 1) * 0.5) * 4.6
		var room := lay.hu * 2.0 - 1.4
		var u := -lay.hu + 0.7
		var segment := pair % 2
		var marked := holo == null
		var tries := 0
		while room >= 2.0 and tries < 12:
			tries += 1
			var piece := _row_piece(lay, u, v + 1.1, room, 6.0 if segment % 2 == 0 else 3.0, lengths, 1.0, 0, 0.0, 9)
			if piece.is_empty():
				u += 1.0
				room -= 1.0
				continue
			var length: float = piece["length"]
			var mid := u + length / 2.0
			u += length + 1.8
			room -= length + 1.8
			segment += 1
			lay.decal(mid, v, length, 1.0, ice)
			var upper: Dictionary = piece["spot"]
			_rack_line(f, upper, length, m["slit"], amber)
			if not marked:    # lokal -z zeigt von der oberen Zeile in den Kaltgang
				marked = true
				_holo_ring(f, 0.5, 0.58, holo, upper, Vector3(0.0, 2.6, -1.1))
				_holo_ball(f, 0.2, 0.4, holo, upper, Vector3(0.0, 2.6, -1.1))
			var lower := lay.spot(mid, v - 1.1, length, 1.0, 2, 7)
			if not lower.is_empty():
				_rack_line(f, lower, length, m["slit"], amber)
			for end: float in [-1.0, 1.0]:
				var door := lay.spot(mid + end * (length / 2.0 + 0.3), v, 1.0, 0.2, 1, 2)
				if not door.is_empty():
					_box(f, Vector3(1.0, 2.0, 0.06), m["glass"], door, Vector3(0.0, 1.0, 0.0))
					_box(f, Vector3(1.0, 0.06, 0.2), m["neon"], door, Vector3(0.0, 2.03, 0.0))
	for i in int(f.fit(3, 1 + int(zone.get_area() / 70.0))):
		var crac: Dictionary = f.at_wall(zone, 1.3, 1.0)
		if crac.is_empty():
			break
		_crac(f, crac)


## MONOLITH: ein schwarzer Großrechner, mit Sockel 2,8 m hoch (mehr lässt die 3-m-Etage nicht zu, er ist
## trotzdem das Höchste der Halle), mit Leuchtschlitzen auf allen vier Seiten und glühendem Deckel, umkreist
## von drei Holo-Statusringen; Leuchtbahnen im Boden führen zu Satellitenschränken, Poller an den Ecken des
## Sockels, vorn ein Bedienpult. Der Blickfang der Halle – alles andere duckt sich.
static func _srv_monolith(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo(f, "solid")
	var black: Material = f.materials.interior(INK, 0.3, 0.6)
	var reach := minf(snappedf(minf(lay.hu, lay.hv) - 1.2, 0.5), 5.0)
	for k in 4:
		var length := reach - 2.0
		if length >= 1.0:
			lay.decal((reach + 2.0) / 2.0 * (1.0 if k == 0 else (-1.0 if k == 2 else 0.0)), (reach + 2.0) / 2.0 * (1.0 if k == 1 else (-1.0 if k == 3 else 0.0)),
				length if k % 2 == 0 else 0.5, 0.5 if k % 2 == 0 else length, m["dance_c"])
	var core := lay.spot(0.0, 0.0, 3.8, 3.8, 0, 12)
	if not core.is_empty():
		_box(f, Vector3(2.6, 0.3, 2.6), m["dark"], core, Vector3(0.0, 0.15, 0.0))
		_box(f, Vector3(1.6, 2.5, 1.6), black, core, Vector3(0.0, 1.55, 0.0))
		for side: float in [-1.0, 1.0]:
			_box(f, Vector3(0.2, 2.0, 0.02), m["slit"], core, Vector3(0.3 * side, 1.55, 0.81 * side))
			_box(f, Vector3(0.02, 2.0, 0.2), m["slit"], core, Vector3(0.81 * side, 1.55, -0.3 * side))
		_box(f, Vector3(1.0, 0.06, 1.0), m["tank"], core, Vector3(0.0, 2.83, 0.0))
		_holo_ring(f, 1.5, 1.62, holo, core, Vector3(0.0, 0.9, 0.0))
		_holo_ring(f, 1.7, 1.8, holo, core, Vector3(0.0, 1.7, 0.0))
		_holo_ring(f, 1.35, 1.45, holo, core, Vector3(0.0, 2.5, 0.0))
	for k in 4:
		var post := lay.spot(1.6 if k % 2 == 0 else -1.6, 2.2 if k < 2 else -2.2, 0.3, 0.3, 0, 2)
		if not post.is_empty():
			_cyl(f, 0.1, 0.9, m["metal"], post, Vector3(0.0, 0.45, 0.0))
			_cyl(f, 0.12, 0.08, m["neon"], post, Vector3(0.0, 0.94, 0.0))
	for k in 4:
		# ab reach 2,5 (Zone 7,4 m): Der Satellit steht dann 0,35 m vor dem Sockel – in einer 7,7-m-Zone
		# stand der Monolith sonst allein mit vier Pollern (21 Meshes auf 77 m²)
		if reach < 2.5 or (k > 0 and _chance(f, 0.25)):
			continue
		var du := reach + 0.2 if k == 0 else (-reach - 0.2 if k == 2 else 0.0)
		var dv := reach + 0.2 if k == 1 else (-reach - 0.2 if k == 3 else 0.0)
		var satellite := lay.spot(du, dv, 1.2, 0.9, [1, 0, 3, 2][k], 4)   # Rücken nach außen, Front zum Monolithen
		if satellite.is_empty():
			continue
		_box(f, Vector3(1.1, 1.6 if k % 2 == 0 else 1.2, 0.8), m["dark"], satellite, Vector3(0.0, 0.8 if k % 2 == 0 else 0.6, 0.0))
		_box(f, Vector3(0.9, 0.2, 0.02), m["slit"], satellite, Vector3(0.0, 0.8, -0.41))
		_box(f, Vector3(0.9, 0.04, 0.2), m["led_amber"] if k == 1 else m["slit"], satellite, Vector3(0.0, 1.62 if k % 2 == 0 else 1.22, 0.0))
	var lectern := lay.spot(-0.6, -2.7, 1.0, 0.8, 0, 3)
	if not lectern.is_empty():
		_box(f, Vector3(0.8, 1.0, 0.4), m["metal"], lectern, Vector3(0.0, 0.5, 0.1))
		_box(f, Vector3(0.9, 0.05, 0.5), m["screen"], lectern, Vector3(0.0, 1.03, 0.1))
		_box(f, LED, m["led_green"], lectern, Vector3(0.3, 0.7, -0.11))


## KABELKATHEDRALE: zwei Reihen hoher Stützen tragen Kabeltrassen dicht unter der Decke (Oberkante 2,9 m – die
## Etage ist 3 m hoch), von denen Glasfaserbündel in Violett, Cyan, Grün und Pink herabhängen; jede zweite
## Stütze spannt einen Querbogen über das Mittelschiff, in dessen Boden ein Kabelgraben glimmt. Außen
## Patchfelder und Kabeltrommeln.
static func _srv_cables(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var fibres: Array = [_glow(f, GLOW_VIOLET, 2.5), m["slit"], _glow(f, GLOW_GREEN, 2.5), _glow(f, GLOW_PINK, 2.5)]
	var nave := minf(2.0, lay.hv - 1.2)
	var count := int((lay.hu * 2.0 - 0.6) / 3.0)
	lay.decal(0.0, 0.0, maxf(count * 3.0 - 0.5, 1.0), 0.5, _glow(f, GLOW_VIOLET, 1.0))
	for row in 2:
		var v := nave if row == 0 else -nave
		for i in count:
			var column := lay.spot((i - (count - 1) * 0.5) * 3.0, v, 0.7, 0.7, 0 if row == 0 else 2, 8)
			if column.is_empty():
				continue
			_box(f, Vector3(0.3, 2.6, 0.3), m["metal"], column, Vector3(0.0, 1.3, 0.0))
			_box(f, Vector3(0.6, 0.2, 0.6), m["dark"], column, Vector3(0.0, 0.1, 0.0))
			_box(f, Vector3(3.0, 0.12, 0.6), m["dark"], column, Vector3(0.0, 2.66, 0.0))
			_cyl(f, 0.1, 3.0, fibres[(i + row) % fibres.size()], column, Vector3(0.0, 2.8, -0.15), true)
			_cyl(f, 0.1, 3.0, fibres[(i + row + 2) % fibres.size()], column, Vector3(0.0, 2.8, 0.15), true)
			for k in 1 + int(_chance(f, 0.6)):
				_cyl(f, 0.1, 2.2, fibres[(i + k + row * 2) % fibres.size()], column, Vector3(0.22 * (1.0 if k == 0 else -1.0), 1.6, -0.22))
			if i % 2 == row and nave >= 1.5:   # Querbogen zum Mittelschiff hin (lokal -z zeigt dorthin)
				_box(f, Vector3(0.5, 0.12, snappedf(nave * 2.0, 0.5)), m["dark"], column, Vector3(0.0, 2.78, -nave))
	var panels := int((lay.hu * 2.0 - 0.6) / 3.0)
	for i in panels:
		if _chance(f, 0.35) or lay.hv - nave < 1.5:
			continue
		var top: bool = _chance(f, 0.5)
		var panel := lay.spot((i - (panels - 1) * 0.5) * 3.0 + 1.5, (nave + 0.9) if top else (-nave - 0.9), 2.0, 0.4, 0 if top else 2, 5)
		if panel.is_empty():
			continue
		_box(f, Vector3(2.0, 1.0, 0.1), m["dark"], panel, Vector3(0.0, 1.3, 0.1))
		_box(f, Vector3(0.1, 0.8, 0.3), m["metal"], panel, Vector3(0.0, 0.4, 0.05))
		for y: float in [1.0, 1.3, 1.6]:
			_box(f, Vector3(1.8, 0.2, 0.02), fibres[int(y * 10.0) % fibres.size()], panel, Vector3(0.0, y, 0.04))
	for i in int(f.fit(3, 1 + int(zone.get_area() / 60.0))):
		var drum: Dictionary = f.island(zone, 1.2, 0.8)
		if drum.is_empty():
			break
		_cable_drum(f, drum, fibres[i % fibres.size()])


## LEITSTAND: eine Monitorwand aus kalten, grünen und bernsteinfarbenen Kacheln, davor ein runder Kartentisch
## mit liegender Holo-Lagekarte, dann Pulte im Bogen (die äußeren stehen zurück) mit je zwei verschieden-
## farbigen Schirmen. Dunkelblauer Boden mit Leuchtrand – die "Grube" ist gemalt, nicht gebaut. Ist die Zone
## für den Kartentisch zu flach, schwebt die Lagekarte vor der Monitorwand über den Pulten.
static func _srv_ops(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var green: Material = _glow(f, GLOW_GREEN, 1.5)
	var amber: Material = _glow(f, GLOW_AMBER, 1.5)
	var width := _fit_len(lay.hu * 2.0 - 0.6, [3.0, 4.0, 6.0, 8.0])
	var deep := lay.hv * 2.0 >= 7.5
	var pit_v := lay.hv - 1.0 - (lay.hv * 2.0 - 1.5) / 2.0
	if lay.decal(0.0, pit_v, lay.hu * 2.0 - 1.0, lay.hv * 2.0 - 1.5, m["dance_c"]):
		lay.decal(0.0, pit_v, lay.hu * 2.0 - 1.5, lay.hv * 2.0 - 2.0, _paint(f, NAVY), DECAL_TOP)
	if width > 0.0:
		var wall := lay.spot(0.0, lay.hv - 0.3, width, 0.5, 0, 2 + int(width) * 2)
		if not wall.is_empty():
			_monitor_wall(f, wall, width, [m["cold"], m["cold"], green, amber, m["dance_b"]])
			if not deep:
				_holo_put(f, MeshFactory.plane(Vector2(2.0, 2.0)), _holo(f, "map"), wall, Vector3(0.0, 2.7, -1.4))
	if deep:
		var table := lay.spot(0.0, lay.hv - 2.1, 2.2, 2.2, 0, 4)
		if not table.is_empty():
			_cyl(f, 0.9, 0.7, m["dark"], table, Vector3(0.0, 0.35, 0.0))
			_cyl(f, 0.75, 0.04, m["tank"], table, Vector3(0.0, 0.72, 0.0))
			_ring(f, 0.88, 1.08, m["neon"], table, Vector3(0.0, 0.08, 0.0))
			_holo_put(f, MeshFactory.plane(Vector2(2.0, 2.0)), _holo(f, "map"), table, Vector3(0.0, 1.35, 0.0))
	var first_v := lay.hv - (4.5 if deep else 2.2)
	var rows := clampi(int((first_v + lay.hv + 0.4) / 2.4), 1, 3)
	for row in rows:
		var seats := mini(int((lay.hu * 2.0 - 0.4) / 2.5), 3 + row)
		for i in seats:
			var u := (i - (seats - 1) * 0.5) * 2.5
			var console := lay.spot(u, first_v - row * 2.4 - absf(u) * 0.22, 2.3, 1.8, 0, 8)
			if console.is_empty():
				continue
			_box(f, Vector3(2.2, 0.75, 0.9), m["metal"] if row == 0 else m["dark"], console, Vector3(0.0, 0.375, 0.4))
			_box(f, Vector3(2.0, 0.25, 0.3), m["dark"], console, Vector3(0.0, 0.875, 0.7))
			_box(f, Vector3(1.8, 0.04, 0.2), amber if (i + row) % 2 == 0 else green, console, Vector3(0.0, 1.02, 0.7))
			_box(f, MONITOR, m["screen"], console, Vector3(-0.5, 0.95, 0.45))
			_box(f, MONITOR, amber if i % 2 == 0 else green, console, Vector3(0.5, 0.95, 0.45))
			_chair(f, console, Vector3(0.0, 0.0, -0.5), 0.0, -1.0, m["dark"])
	var totem: Dictionary = f.at_wall(zone, 0.5, 0.5)
	if not totem.is_empty() and int(f.fit(4, 1)) > 0:
		_totem(f, totem, Vector3.ZERO, [_glow(f, GLOW_RED, 2.5), m["led_amber"], m["led_green"]])
	_greenery(f, zone, 1)


## KÄLTEZENTRALE: helle Kältemaschinen mit Lüfterkränzen auf dem Dach, hohe Pufferspeicher mit blauem Band
## (um den höchsten kreisen zwei Holo-Füllstandsringe), lange Rohrtrassen in Blau und Kupfer mit roten
## Handrädern, Pumpen auf Sockeln, darunter ein kühl schimmernder Nassboden. Rund, hell, technisch – nichts
## davon hat Schlitze.
static func _srv_cooling(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var blue: Material = m["goods_b"]
	var chillers := clampi(int((lay.hu * 2.0 - 2.4) / 3.0), 1, 4)
	var length := _fit_len(lay.hu * 2.0 - 0.8, [3.0, 4.5, 6.0, 8.0])
	lay.decal(0.0, -lay.hv + 1.3, length + 0.5, 2.0, m["grid"])
	for i in chillers:
		var chiller := lay.spot(-lay.hu + 1.5 + i * 3.0, lay.hv - 0.95, 2.6, 1.6, 0, 7)
		if chiller.is_empty():
			continue
		_box(f, Vector3(2.4, 1.8 if i % 2 == 0 else 1.4, 1.4), m["pale"] if i % 2 == 0 else m["metal"], chiller, Vector3(0.0, 0.9 if i % 2 == 0 else 0.7, 0.0))
		for x: float in [-0.6, 0.6]:
			_cyl(f, 0.5, 0.08, m["dark"], chiller, Vector3(x, 1.84 if i % 2 == 0 else 1.44, 0.0))
			_ring(f, 0.3, 0.5, m["slit"], chiller, Vector3(x, 1.9 if i % 2 == 0 else 1.5, 0.0))
		_box(f, Vector3(0.6, 0.4, 0.04), m["screen"], chiller, Vector3(0.7, 1.0, -0.72))
		_cyl(f, 0.15, 0.6, blue, chiller, Vector3(-1.0, 0.5, -0.75), true)
	var tanks := 2 + int(lay.hv >= 4.0)
	for i in tanks:
		var tank := lay.spot(lay.hu - 0.9, lay.hv - 3.0 - i * 1.75, 1.6, 1.6, 0, 3 + (2 if i == 0 else 0))
		if tank.is_empty():
			continue
		var height := 2.6 - i * 0.6
		_cyl(f, 0.7, height, m["white"], tank, Vector3(0.0, height / 2.0, 0.0))
		_cyl(f, 0.72, 0.3, blue, tank, Vector3(0.0, height * 0.6, 0.0))
		_cyl(f, 0.2, 0.15, m["metal"], tank, Vector3(0.0, height + 0.075, 0.0))
		if i == 0:
			var holo := _holo(f, "solid")
			_holo_ring(f, 0.85, 0.92, holo, tank, Vector3(0.0, 0.8, 0.0))
			_holo_ring(f, 0.85, 0.92, holo, tank, Vector3(0.0, 2.2, 0.0))
	if length > 0.0:
		var pipes := lay.spot(0.0, -lay.hv + 0.7, length, 1.1, 2, 10)
		if not pipes.is_empty():
			_cyl(f, 0.15, length, blue, pipes, Vector3(0.0, 0.7, 0.3), true)
			_cyl(f, 0.15, length, m["pipe"], pipes, Vector3(0.0, 0.7, -0.05), true)
			_cyl(f, 0.1, length, m["metal"], pipes, Vector3(0.0, 1.0, 0.15), true)
			for i in int(length / 1.5):
				var x := (i - (int(length / 1.5) - 1) * 0.5) * 1.5
				_box(f, Vector3(0.12, 0.55, 0.8), m["dark"], pipes, Vector3(x, 0.275, 0.12))
			for x: float in [-length * 0.3, length * 0.2]:
				_cyl(f, 0.04, 0.4, m["metal"], pipes, Vector3(x, 1.05, -0.05))
				_ring(f, 0.12, 0.2, m["goods_a"], pipes, Vector3(x, 1.27, -0.05))
	for i in clampi(int((lay.hu * 2.0 - 3.0) / 2.4), 0, 3):
		var pump := lay.spot(-lay.hu + 1.2 + i * 2.4, -lay.hv + 2.0, 1.8, 1.0, 2, 4)
		if pump.is_empty():
			continue
		_box(f, Vector3(1.6, 0.2, 0.9), m["dark"], pump, Vector3(0.0, 0.1, 0.0))
		_cyl(f, 0.3, 0.8, blue if i % 2 == 0 else _paint(f, ORANGE), pump, Vector3(-0.3, 0.5, 0.0), true)
		_cyl(f, 0.35, 0.3, m["metal"], pump, Vector3(0.45, 0.45, 0.0))
		_box(f, LED, m["led_green"] if _chance(f, 0.7) else m["led_amber"], pump, Vector3(-0.3, 0.85, -0.2))


## BANDROBOTER-BIBLIOTHEK: zwei Schrankzeilen mit kalt leuchtenden Glasfronten und eine dritte quer davor bilden
## ein U, darin fährt auf einer Bodenschiene ein orangefarbener Greifroboter. Vorn eine Ladestation mit
## Bildschirm, über der eine Holo-Bandspule kreist, Wagen voller gelber Kassetten, eine Statussäule.
static func _srv_tape(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var orange: Material = _paint(f, ORANGE)
	var length := _fit_len(lay.hu * 2.0 - 2.2, [2.0, 3.0, 4.5, 6.0])
	var gap := 1.2
	if length <= 0.0:
		return
	var u0 := -0.1    # das U (Querzeile links, Ladestation rechts) sitzt damit mittig in der Zone
	var v0 := minf(0.7, lay.hv - gap - 1.2)
	lay.decal(u0, v0, length, 0.5, m["metal"])
	for side: float in [-1.0, 1.0]:
		var row := lay.spot(u0, v0 + side * (gap / 2.0 + 0.55), length, 0.9, 0 if side > 0.0 else 2, 4)
		if row.is_empty():
			continue
		_box(f, Vector3(length, 2.1, 0.8), m["dark"], row, Vector3(0.0, 1.05, 0.05))
		_box(f, Vector3(length - 0.2, 1.5, 0.05), m["cold"], row, Vector3(0.0, 1.1, -0.38))
		_box(f, Vector3(length - 0.2, 0.06, 0.2), m["led_green"], row, Vector3(0.0, 2.13, -0.15))
		_box(f, Vector3(0.1, 2.1, 0.85), m["metal"], row, Vector3(length / 2.0 - 0.05, 1.05, 0.05))
	var cap := lay.spot(u0 - length / 2.0 - 0.6, v0, gap + 2.0, 0.9, 3, 3)
	if not cap.is_empty():
		_box(f, Vector3(gap + 2.0, 2.1, 0.8), m["dark"], cap, Vector3(0.0, 1.05, 0.0))
		_box(f, Vector3(gap, 1.5, 0.05), m["cold"], cap, Vector3(0.0, 1.1, -0.43))
		_box(f, Vector3(gap + 1.8, 0.06, 0.2), m["led_green"], cap, Vector3(0.0, 2.13, -0.15))
	var robot := lay.spot(u0 + (f.rng.randi() % 3 - 1) * length * 0.25, v0, 0.8, 0.8, 0, 4)
	if not robot.is_empty():
		_box(f, Vector3(0.2, 2.2, 0.2), m["metal"], robot, Vector3(0.0, 1.1, 0.0))
		_box(f, Vector3(0.6, 0.5, 0.6), orange, robot, Vector3(0.0, 1.2, 0.0))
		_box(f, Vector3(0.15, 0.1, 0.75), m["dark"], robot, Vector3(0.0, 1.2, 0.0))
		_cyl(f, 0.1, 0.12, m["led_amber"], robot, Vector3(0.0, 2.26, 0.0))
	var port := lay.spot(u0 + length / 2.0 + 0.8, v0, 1.4, 1.0, 1, 8)
	if not port.is_empty():
		var holo := _holo(f, "solid")     # Bandspule: zwei Ringe ineinander um eine Nabe
		_holo_ring(f, 0.5, 0.58, holo, port, Vector3(0.0, 2.2, 0.0))
		_holo_ring(f, 0.28, 0.48, holo, port, Vector3(0.0, 2.2, 0.0))
		_holo_ball(f, 0.12, 0.24, holo, port, Vector3(0.0, 2.2, 0.0))
		_box(f, Vector3(1.2, 1.1, 0.8), m["metal"], port, Vector3(0.0, 0.55, 0.05))
		_box(f, Vector3(0.9, 0.5, 0.05), m["screen"], port, Vector3(0.0, 1.4, 0.3))
		_box(f, Vector3(0.8, 0.06, 0.2), m["slit"], port, Vector3(0.0, 1.13, -0.2))
		_box(f, Vector3(0.4, 0.2, 0.3), _paint(f, YELLOW), port, Vector3(-0.3, 1.2, 0.0))
	for i in int(f.fit(4, 2 + int(zone.get_area() / 60.0))):
		var cart: Dictionary = f.island(zone, 1.0, 0.7)
		if cart.is_empty():
			break
		_box(f, Vector3(0.9, 0.8, 0.55), m["metal"], cart, Vector3(0.0, 0.4, 0.0))
		for k in 2 + i % 2:
			_box(f, Vector3(0.25, 0.2, 0.4), _paint(f, YELLOW) if (i + k) % 3 != 0 else m["goods_b"], cart, Vector3(-0.28 + k * 0.28, 0.9, 0.0))
	var totem: Dictionary = f.at_wall(zone, 0.5, 0.5)
	if not totem.is_empty() and int(f.fit(3, 1)) > 0:
		_totem(f, totem, Vector3.ZERO, [m["cold"], m["led_green"]])


## USV-HALLE: Batteriestränge Rücken an Rücken, aber aus Blöcken von ein bis drei Schränken Breite, dazwischen
## hohe helle Wechselrichter – die Zeile hat eine Skyline statt einer Kante. Auf jedem Schrank liegt eine
## Statusplatte (grün, bernstein, einer rot: von oben ein Ladebalken). Dahinter ein Transformator mit
## Kühlrippen und Isolatoren im gelb gerahmten Hochspannungsfeld, darüber ein schwebendes Holo-Warnzeichen,
## eine Kupferschiene über Kopf, Schwungräder.
static func _srv_ups(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var warn := _holo_shared(f, "warn", filler)
	var red: Material = _glow(f, GLOW_RED, 2.5)
	var field_u := lay.hu - 1.6
	if lay.decal(field_u, lay.hv - 1.5, 3.0, 2.5, _paint(f, YELLOW)):
		lay.decal(field_u, lay.hv - 1.5, 2.5, 2.0, m["dark"], DECAL_TOP)
	var trafo := lay.spot(field_u, lay.hv - 1.5, 2.2, 1.8, 0, 10)
	if not trafo.is_empty():
		if warn != null:
			_holo_put(f, _holo_quad(f), warn, trafo, Vector3(0.0, 3.3, 0.0))
		_box(f, Vector3(1.6, 1.6, 1.2), m["mint"], trafo, Vector3(0.0, 0.8, 0.0))
		for z: float in [-0.72, 0.72]:
			_box(f, Vector3(1.4, 1.2, 0.2), m["metal"], trafo, Vector3(0.0, 0.7, z))
		for i in 3:
			_cyl(f, 0.1, 0.5, m["white"], trafo, Vector3(-0.5 + i * 0.5, 1.85, 0.0))
			_ball(f, 0.1, 0.2, m["led_amber"], trafo, Vector3(-0.5 + i * 0.5, 2.15, 0.0))
	var strings := clampi(int((lay.hv * 2.0 - 0.4) / 4.0), 1, 3)
	var failed: int = f.rng.randi() % 12
	var index := 0
	for s in strings:
		var v := -lay.hv + 1.3 + s * 4.0
		var limit_u := lay.hu - 0.3 if v + 1.2 < lay.hv - 2.9 else lay.hu - 3.5
		for row in 2:
			var u := -lay.hu + 0.3 + (0.0 if row == 0 else 0.7)
			while u + 1.0 <= limit_u:
				var cells: int = 1 + f.rng.randi() % 3
				if u + cells > limit_u:
					cells = 1
				var width := float(cells)
				var block := lay.spot(u + width / 2.0, v + (0.5 if row == 0 else -0.5), width, 0.85, 2 if row == 0 else 0, 1 + cells)
				u += width + 0.15
				index += 1
				if block.is_empty():
					continue
				if index % 4 == 3:     # Wechselrichter: hell und hoch, Leuchtleiste auf dem Deckel
					_box(f, Vector3(width - 0.05, 2.1, 0.8), m["pale"], block, Vector3(0.0, 1.05, 0.0))
					_box(f, Vector3(width - 0.3, 0.06, 0.2), m["slit"], block, Vector3(0.0, 2.13, -0.2))
					continue
				var low := index % 3 == 0
				_box(f, Vector3(width - 0.05, 1.2 if low else 1.6, 0.8), m["dark"], block, Vector3(0.0, 0.6 if low else 0.8, 0.0))
				for c in cells:
					var state: Material = red if index == failed and c == 0 else (m["led_amber"] if (index * 7 + c * 3) % 5 == 0 else m["led_green"])
					_box(f, Vector3(0.6, 0.04, 0.3), state, block, Vector3((c - (cells - 1) * 0.5) * 1.0, 1.22 if low else 1.62, -0.15))
	var bar_len := _fit_len(lay.hu * 2.0 - 4.2, [2.0, 3.0, 4.5, 6.0])
	if bar_len > 0.0:
		var bar := lay.spot(-lay.hu + 0.5 + bar_len / 2.0, -lay.hv + 1.3 + (strings - 1) * 4.0 + 1.35, bar_len, 0.4, 0, 4)
		if not bar.is_empty():
			_cyl(f, 0.1, bar_len, m["pipe"], bar, Vector3(0.0, 2.5, 0.0), true)
			for x: float in [-bar_len / 2.0 + 0.2, bar_len / 2.0 - 0.2]:
				_box(f, Vector3(0.12, 2.5, 0.12), m["metal"], bar, Vector3(x, 1.25, 0.0))
			_box(f, Vector3(0.8, 0.3, 0.06), m["led_amber"], bar, Vector3(0.0, 2.1, 0.0))
	for i in int(f.fit(4, 1 + int(zone.get_area() / 80.0))):
		var wheel: Dictionary = f.at_wall(zone, 1.4, 1.2) if i == 0 else f.island(zone, 1.4, 1.2)
		if wheel.is_empty():
			break
		_box(f, Vector3(1.2, 0.4, 1.0), m["dark"], wheel, Vector3(0.0, 0.2, 0.0))
		_cyl(f, 0.55, 0.5, m["metal"], wheel, Vector3(0.0, 0.95, 0.0), true)
		_cyl(f, 0.2, 0.54, m["led_amber"], wheel, Vector3(0.0, 0.95, 0.0), true)
		_box(f, LED, m["led_green"], wheel, Vector3(0.45, 0.45, -0.51))


## QUANTENKERN: ein goldener Kryostat-Kronleuchter aus immer kleineren Scheiben über einem runden Podest mit
## violettem Leuchtkranz, darüber ein Holo-Würfel in zwei Ringen; ringsum Kompressorschränke mit Schlauch,
## Heliumflaschen und zwei Pulte mit violetten Schirmen, der Boden glimmt violett. Rund, golden, fremd.
static func _srv_quantum(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var holo := _holo(f, "violet")
	var gold: Material = f.materials.interior(GOLD, 0.3, 0.8)
	var violet: Material = _glow(f, GLOW_VIOLET, 2.5)
	lay.decal(0.0, 0.0, minf(lay.hu * 2.0 - 1.0, 6.0), minf(lay.hv * 2.0 - 1.0, 6.0), _glow(f, GLOW_VIOLET, 0.5))
	var core := lay.spot(0.0, 0.0, 3.0, 3.0, 0, 13)
	if not core.is_empty():
		_cyl(f, 1.3, 0.3, m["dark"], core, Vector3(0.0, 0.15, 0.0))
		_ring(f, 1.1, 1.3, violet, core, Vector3(0.0, 0.32, 0.0))
		_cyl(f, 0.06, 2.0, gold, core, Vector3(0.0, 1.6, 0.0))
		for i in 5:
			_cyl(f, 0.65 - i * 0.11, 0.06, gold, core, Vector3(0.0, 2.5 - i * 0.42, 0.0))
		_ball(f, 0.14, 0.28, violet, core, Vector3(0.0, 0.55, 0.0))
		_holo_box(f, Vector3(0.5, 0.5, 0.5), holo, core, Vector3(0.0, 3.2, 0.0))
		_holo_ring(f, 0.6, 0.68, holo, core, Vector3(0.0, 3.2, 0.0))
		_holo_ring(f, 0.85, 0.92, holo, core, Vector3(0.0, 2.9, 0.0))
	for k in 4:
		if _chance(f, 0.2):
			continue
		var unit := lay.spot(2.5 if k % 2 == 0 else -2.5, 2.5 if k < 2 else -2.5, 1.2, 1.0, 0 if k < 2 else 2, 4)
		if unit.is_empty():
			continue
		_box(f, Vector3(1.1, 1.5 if k % 2 == 0 else 1.1, 0.9), m["pale"], unit, Vector3(0.0, 0.75 if k % 2 == 0 else 0.55, 0.0))
		_box(f, Vector3(0.7, 0.04, 0.2), violet, unit, Vector3(0.0, 1.52 if k % 2 == 0 else 1.12, 0.0))
		_cyl(f, 0.08, 1.0, gold, unit, Vector3(0.0, 0.5, -0.4), true)
		_box(f, LED, m["slit"], unit, Vector3(0.35, 0.9, -0.46))
	for side: float in [-1.0, 1.0]:
		var desk := lay.spot(side * 1.1, -2.45, 1.2, 1.4, 0, 5)
		if desk.is_empty():
			continue
		_box(f, Vector3(1.0, 1.0, 0.5), m["dark"], desk, Vector3(0.0, 0.5, 0.35))
		_box(f, Vector3(1.0, 0.05, 0.55), violet if side > 0.0 else m["screen"], desk, Vector3(0.0, 1.03, 0.35))
		_stool(f, desk, Vector3(0.0, 0.0, -0.35), m["pale"])
	var helium: Dictionary = f.at_wall(zone, 1.2, 0.5)
	if not helium.is_empty() and int(f.fit(4, 1)) > 0:
		for i in 3:
			_cyl(f, 0.12, 1.4, gold if i != 1 else m["metal"], helium, Vector3(-0.35 + i * 0.35, 0.7, 0.0))
		_box(f, Vector3(1.1, 0.1, 0.4), m["metal"], helium, Vector3(0.0, 1.0, 0.0))


## KRYPTO-FARM: eine illegale Schürfanlage. Drahtregale voller Rechner mit Leuchtleisten in vier Farben, kreuz und
## quer gestellt, dazwischen Standlüfter, ein Kabelstrang am Boden, ein Abluftschlauch – und jemand wohnt hier:
## Tür auf Kisten als Schreibtisch (darüber kreiselt eine Holo-Münze: der Kurs), Campingstuhl, Matratze, ein
## Neonschild lehnt an der Wand.
static func _srv_crypto(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var coin := _holo_shared(f, "gyro", filler)
	var rgb: Array = [_glow(f, GLOW_PINK, 2.5), m["slit"], _glow(f, GLOW_GREEN, 2.5), _glow(f, GLOW_VIOLET, 2.5)]
	var cols := int((lay.hu * 2.0 - 0.4) / 3.0)
	var rows := int((lay.hv * 2.0 - 2.6) / 2.5)
	for row in rows:
		for col in cols:
			if cols * rows > 3 and _chance(f, 0.3):
				continue
			var turned: bool = _chance(f, 0.3)
			var u := (col - (cols - 1) * 0.5) * 3.0 + (0.35 if row % 2 == 0 else -0.35)
			var v := lay.hv - 1.0 - row * 2.5
			var rack := lay.spot(u, v, 2.0 if not turned else 1.6, 0.75, 0 if not turned else 1, 8)
			if rack.is_empty():
				continue
			var length := 2.0 if not turned else 1.6
			for x: float in [-length / 2.0 + 0.03, length / 2.0 - 0.03]:
				_box(f, Vector3(0.06, 1.9, 0.6), m["metal"], rack, Vector3(x, 0.95, 0.0))
			for level in 2:
				var y := 0.5 + level * 0.9
				_box(f, Vector3(length, 0.04, 0.6), m["metal"], rack, Vector3(0.0, y, 0.0))
				_box(f, Vector3(length - 0.3, 0.25, 0.45), m["dark"], rack, Vector3(0.0, y + 0.15, 0.0))
				_box(f, Vector3(length - 0.4, 0.05, 0.2), rgb[(row + col + level) % rgb.size()], rack, Vector3(0.0, y + 0.3, -0.05))
	var desk := lay.spot(-lay.hu + 1.2, -lay.hv + 0.95, 2.0, 1.7, 2, 11)
	if not desk.is_empty():
		if coin != null:     # "gyro" kippt den Torus auf die Kante: eine kreiselnde Münze
			_holo_ring(f, 0.3, 0.5, coin, desk, Vector3(0.0, 1.9, 0.4))
			_holo_ball(f, 0.12, 0.24, coin, desk, Vector3(0.0, 1.9, 0.4))
		_box(f, Vector3(1.9, 0.06, 0.8), m["wood"], desk, Vector3(0.0, 0.73, 0.4))
		for x: float in [-0.6, 0.6]:
			_box(f, Vector3(0.5, 0.7, 0.5), m["crate"], desk, Vector3(x, 0.35, 0.4))
		_box(f, Vector3(0.36, 0.24, 0.03), m["screen"], desk, Vector3(-0.2, 0.88, 0.5))
		_box(f, MONITOR, rgb[0], desk, Vector3(0.45, 0.95, 0.6))
		_cyl(f, 0.07, 0.12, m["white"], desk, Vector3(-0.7, 0.82, 0.2))
		_cyl(f, 0.05, 0.14, m["led_green"], desk, Vector3(0.8, 0.83, 0.2))
		_chair(f, desk, Vector3(0.0, 0.0, -0.4), 0.0, -1.0, m["fabric"])
	var bed := lay.spot(lay.hu - 1.2, -lay.hv + 0.65, 2.0, 1.0, 2, 3)
	if not bed.is_empty():
		_box(f, Vector3(1.9, 0.2, 0.9), m["linen"], bed, Vector3(0.0, 0.1, 0.0))
		_box(f, Vector3(1.2, 0.1, 0.9), m["fabric"], bed, Vector3(0.3, 0.25, 0.0))
		_box(f, Vector3(0.5, 0.12, 0.4), m["white"], bed, Vector3(-0.65, 0.26, 0.0))
	for i in int(f.fit(2, 2 + int(zone.get_area() / 50.0))):
		var fan: Dictionary = f.island(zone, 1.0, 0.5)
		if fan.is_empty():
			break
		_box(f, Vector3(0.9, 0.9, 0.3), m["dark"], fan, Vector3(0.0, 0.45, 0.0))
		_cyl(f, 0.35, 0.32, rgb[(i + 1) % rgb.size()], fan, Vector3(0.0, 0.45, 0.0), true)
	var cables: Dictionary = f.island(zone, 3.0, 0.6)
	if not cables.is_empty() and int(f.fit(3, 1)) > 0:
		_cyl(f, 0.1, 3.0, m["led_amber"], cables, Vector3(0.0, 0.1, -0.15), true)
		_cyl(f, 0.1, 2.5, m["dark"], cables, Vector3(0.2, 0.1, 0.05), true)
		_cyl(f, 0.1, 2.0, rgb[0], cables, Vector3(-0.3, 0.1, 0.22), true)
	var duct: Dictionary = f.at_wall(zone, 3.0, 0.9)
	if not duct.is_empty() and int(f.fit(2, 1)) > 0:
		_cyl(f, 0.4, 3.0, m["pale"], duct, Vector3(0.0, 0.45, 0.0), true)
		_box(f, Vector3(0.5, 0.9, 0.9), m["metal"], duct, Vector3(1.2, 0.45, 0.0))
	var sign_spot: Dictionary = f.at_wall(zone, 1.4, 0.3)
	if not sign_spot.is_empty() and int(f.fit(1, 1)) > 0:
		_box(f, Vector3(1.2, 0.4, 0.2), rgb[0], sign_spot, Vector3(0.0, 0.35, 0.0))


# ==============================================================================
#  LAGER
# ==============================================================================

## Beladene Palette (3-4 Meshes) in vier Arten: Kistenstapel, weiß gewickelter Block mit Leuchtetikett, Fässer,
## Säcke. Vier Arten, weil ein Palettenfeld aus lauter gleichen Stapeln wieder ein Raster wäre.
static func _pallet_load(f, spot: Dictionary, colors: Array) -> void:
	var m: Dictionary = f.palette
	_box(f, PALLET, m["wood"], spot, Vector3(0.0, 0.075, 0.0))
	match f.rng.randi() % 4:
		0:
			_crate_stack(f, spot, Vector3(0.0, 0.15, 0.0), colors)
		1:
			_box(f, Vector3(1.1, 1.0 + 0.4 * float(f.rng.randi() % 2), 0.75), m["white"], spot, Vector3(0.0, 0.85, 0.0))
			_box(f, LED, m["led_amber"], spot, Vector3(0.3, 0.9, -0.39))
		2:
			for x: float in [-0.3, 0.3]:
				_cyl(f, 0.28, 0.85, colors[(f.rng.randi() % colors.size())], spot, Vector3(x, 0.575, 0.0))
		3:
			for i in 3:
				_ball(f, 0.4, 0.4, m["linen"], spot, Vector3(-0.25 + i * 0.25, 0.32 + (0.3 if i == 1 else 0.0), 0.05 * i))


## HOCHREGAL: Regale bis dicht unter die Decke (Oberkante 2,86 m – die Etage ist 3 m hoch), Rücken an Rücken,
## in Zeilen verschiedener Länge mit einer Quergasse an gewürfelter Stelle; die oberste Lage ist von oben ein
## Mosaik aus Kistenfarben, jede Zeile trägt vorn eine Leuchtleiste. In den Gassen fahren flache orangefarbene
## Transportroboter, über EINER Kiste schwebt die Holo-Greifmarke der Kommissionierung (Ring und Kegel).
static func _sto_highbay(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var holo := _holo_shared(f, "cyan", filler)
	var crates: Array = [m["crate"], m["goods_b"], m["crate"], m["goods_a"], m["white"], m["goods_c"]]
	var lengths: Array = [2.0, 4.0, 6.0, 8.0]
	# Zeilen als [v, Rückseitenrichtung]: je eine Einzelzeile an Rück- und Vorderkante, dazwischen Doppelzeilen
	# Rücken an Rücken mit 2,4 m Gasse – so bleibt kein Reststreifen leer
	var rows: Array = [[lay.hv - 0.7, 0]]
	if lay.hv * 2.0 >= 5.4:
		rows.append([-lay.hv + 0.7, 2])
	var inner := lay.hv * 2.0 - 7.4
	var doubles := int((inner + 2.4) / 4.95) if inner >= 2.55 else 0
	for p in doubles:
		var pair_v := (p - (doubles - 1) * 0.5) * 4.95
		rows.append([pair_v + 0.675, 2])
		rows.append([pair_v - 0.675, 0])
	for entry: Array in rows:
		var row_v: float = entry[0]
		var room := lay.hu * 2.0 - 0.4
		var u := -lay.hu + 0.2
		var cross: int = f.rng.randi() % 3
		var segment := 0
		var tries := 0
		while room >= 2.0 and tries < 12:
			tries += 1
			if segment == cross and room >= 5.6:
				u += 1.6
				room -= 1.6
				cross = -1
			var piece := _row_piece(lay, u, row_v, room, 8.0 if segment % 2 == 0 else 6.0, lengths, 1.2, int(entry[1]), 0.5, 8)
			if piece.is_empty():
				u += 1.0
				room -= 1.0
				continue
			var length: float = piece["length"]
			var rack: Dictionary = piece["spot"]
			u += length + 0.3
			room -= length + 0.3
			segment += 1
			if holo != null:
				_holo_ring(f, 0.5, 0.58, holo, rack, Vector3(-length / 2.0 + 1.0, 3.8, 0.0))
				_holo_put(f, MeshFactory.tapered_cylinder(0.35, 0.03, 0.7), holo, rack, Vector3(-length / 2.0 + 1.0, 3.3, 0.0))
				holo = null    # eine Marke je Zone
			for x: float in [-length / 2.0 + 0.05, length / 2.0 - 0.05]:
				_box(f, Vector3(0.1, 2.8, 1.1), m["metal"], rack, Vector3(x, 1.4, 0.0))
			# Die unteren Lagen sind je EIN Ladungsband (man sieht sie nur schräg von der Seite), die oberste
			# Lage besteht aus einzelnen Kisten mit Lücken – das ist die Fläche, die die Kamera sieht
			for level in 2:
				_box(f, Vector3(length - 0.3, 0.8, 0.9), _pick(f, crates), rack, Vector3(0.0, 0.5 + level * 1.0, 0.0))
			_box(f, Vector3(length, 0.06, 1.0), m["dark"], rack, Vector3(0.0, 2.0, 0.0))
			for i in int(length / 2.0):
				if _chance(f, 0.25):
					continue
				_box(f, CRATE_L if i % 2 == 0 else CRATE_M, _pick(f, crates), rack, Vector3(-length / 2.0 + 1.0 + i * 2.0, 2.43 if i % 2 == 0 else 2.33, 0.0))
			_box(f, Vector3(length - 0.4, 0.06, 0.2), m["led_amber"] if segment % 2 == 1 else m["led_green"], rack, Vector3(0.0, 2.83, -0.4))
	for i in int(f.fit(4, 1 + int(zone.get_area() / 60.0))):
		var bot: Dictionary = f.island(zone, 1.2, 0.9)
		if bot.is_empty():
			break
		_box(f, Vector3(1.0, 0.3, 0.7), _paint(f, ORANGE), bot, Vector3(0.0, 0.15, 0.0))
		_box(f, Vector3(1.0, 0.06, 0.2), m["slit"], bot, Vector3(0.0, 0.33, -0.2))
		_box(f, Vector3(0.6, 0.35, 0.45), _pick(f, crates), bot, Vector3(0.0, 0.5, 0.1))
		_box(f, LED, m["led_green"], bot, Vector3(0.4, 0.4, 0.3))


## PALETTENFELD: zwei gelb gerahmte Stellfelder mit Paletten in vier Beladungen und leeren Plätzen, dazwischen
## eine Fahrgasse mit einem gelben Gabelstapler (Rundumleuchte, manchmal mit angehobener Last), ein Hubwagen,
## eine Wickelmaschine.
static func _sto_pallets(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var colors: Array = [m["crate"], m["goods_a"], m["goods_b"], m["goods_c"], m["metal"]]
	var yellow: Material = _paint(f, YELLOW)
	var lane := lay.hv >= 3.4
	var block_rows := int((lay.hv - 1.5) / 1.5) if lane else int((lay.hv * 2.0 - 0.6) / 1.5)
	var cols := int((lay.hu * 2.0 - 0.8) / 1.8)
	var blocks: Array = [1.4 + block_rows * 0.75, -1.4 - block_rows * 0.75] if lane else [0.0]
	for block_v: float in blocks:
		if lay.decal(0.0, block_v, cols * 1.8 + 0.5, block_rows * 1.5 + 0.5, yellow):
			lay.decal(0.0, block_v, cols * 1.8 - 0.5, block_rows * 1.5 - 0.5, m["dark"], DECAL_TOP)
		for row in block_rows:
			for col in cols:
				if cols * block_rows > 4 and _chance(f, 0.35):
					continue
				var pallet := lay.spot((col - (cols - 1) * 0.5) * 1.8, block_v + (row - (block_rows - 1) * 0.5) * 1.5, 1.3, 1.0, 0 if block_v >= 0.0 else 2, 4)
				if not pallet.is_empty():
					_pallet_load(f, pallet, colors)
	if lane:
		var fork := lay.spot((f.rng.randf() - 0.5) * maxf(lay.hu * 2.0 - 4.5, 0.0), 0.0, 1.4, 3.4, 1 if _chance(f, 0.5) else 3, 12)
		if not fork.is_empty():
			_box(f, Vector3(1.0, 1.0, 1.6), yellow, fork, Vector3(0.0, 0.5, -0.3))
			_box(f, Vector3(0.9, 0.6, 0.4), m["dark"], fork, Vector3(0.0, 0.3, -1.3))
			_box(f, Vector3(0.5, 0.4, 0.5), m["dark"], fork, Vector3(0.0, 1.2, -0.4))
			for x: float in [-0.45, 0.45]:
				_box(f, Vector3(0.08, 1.1, 0.08), m["metal"], fork, Vector3(x, 1.55, -0.9))
				_box(f, Vector3(0.1, 2.2, 0.1), m["metal"], fork, Vector3(x * 0.8, 1.1, 0.6))
			var lifted: bool = _chance(f, 0.4)
			for x: float in [-0.27, 0.27]:
				_box(f, Vector3(0.12, 0.05, 1.1), m["metal"], fork, Vector3(x, 1.2 if lifted else 0.1, 1.15))
			if lifted:
				_box(f, Vector3(0.8, 0.12, 1.0), m["wood"], fork, Vector3(0.0, 1.29, 1.15))
				_box(f, Vector3(0.7, 0.6, 0.9), _pick(f, colors), fork, Vector3(0.0, 1.65, 1.15))
			_box(f, Vector3(1.0, 0.06, 1.2), m["metal"], fork, Vector3(0.0, 2.13, -0.4))
			_cyl(f, 0.1, 0.14, _glow(f, GLOW_AMBER, 3.0), fork, Vector3(0.0, 2.23, -0.4))
	var jack: Dictionary = f.island(zone, 0.7, 1.9)
	if not jack.is_empty() and int(f.fit(2, 1)) > 0:
		_box(f, Vector3(0.5, 0.3, 1.1), _paint(f, ORANGE), jack, Vector3(0.0, 0.15, -0.2))
		_box(f, Vector3(0.08, 0.9, 0.08), m["metal"], jack, Vector3(0.0, 0.6, 0.3))
	var wrap: Dictionary = f.at_wall(zone, 1.8, 1.8)
	if not wrap.is_empty() and int(f.fit(4, 1)) > 0:
		_cyl(f, 0.8, 0.12, m["metal"], wrap, Vector3(0.0, 0.06, -0.05))
		_box(f, Vector3(0.3, 2.0, 0.3), m["dark"], wrap, Vector3(0.0, 1.0, 0.7))
		_cyl(f, 0.12, 0.5, m["white"], wrap, Vector3(0.0, 1.0, 0.45))
		_box(f, LED, m["led_green"], wrap, Vector3(0.0, 1.8, 0.54))


## GITTERBOXEN: halbhohe Drahtkäfige im Winkel (eine Zeile hinten, eine an der Seite), in jedem etwas anderes –
## Kisten, Fässer, ein Serverschrank, eine Statue, Waffenkisten mit grünem Schimmer –, auf jedem ein
## Nummernschild als Leuchtplatte, vorn ein Schloss in Rot oder Grün. In der Mitte ein Prüftisch.
static func _sto_cages(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var red: Material = _glow(f, GLOW_RED, 3.0)
	var green: Material = _glow(f, GLOW_GREEN, 1.5)
	var colors: Array = [m["crate"], m["goods_a"], m["goods_b"], m["goods_c"]]
	var places: Array = []     # [u, v, dir]
	var across := int((lay.hu * 2.0 - 0.1) / 2.4)
	for i in across:
		places.append([(i - (across - 1) * 0.5) * 2.4, lay.hv - 1.15, 0])
	for j in range(1, int((lay.hv * 2.0 - 0.1) / 2.4)):
		places.append([lay.hu - 1.15, lay.hv - 1.15 - j * 2.4, 1])
	lay.decal(-0.6, -lay.hv * 0.35, 3.0, 2.0, m["dark"])
	for index in places.size():
		var place: Array = places[index]
		if _chance(f, 0.12):
			continue
		var cage := lay.spot(place[0], place[1], 2.2, 2.2, int(place[2]), 11)
		if cage.is_empty():
			continue
		_box(f, Vector3(2.1, 1.2, 0.05), m["metal"], cage, Vector3(0.0, 0.6, 1.02))
		for x: float in [-1.02, 1.02]:
			_box(f, Vector3(0.05, 1.2, 2.0), m["metal"], cage, Vector3(x, 0.6, 0.0))
		_box(f, Vector3(1.0, 1.2, 0.05), m["metal"], cage, Vector3(-0.52, 0.6, -1.02))
		_box(f, Vector3(0.8, 0.04, 0.2), m["led_amber"], cage, Vector3(0.0, 1.22, 0.95))
		_box(f, LED, red if _chance(f, 0.6) else m["led_green"], cage, Vector3(0.1, 0.9, -1.05))
		match (index + f.rng.randi() % 2) % 5:
			0:
				_crate_stack(f, cage, Vector3(-0.3, 0.0, 0.3), colors)
				_box(f, CRATE_M, colors[index % colors.size()], cage, Vector3(0.45, 0.3, -0.2))
			1:
				for k in 3:
					_cyl(f, 0.28, 0.85, colors[(index + k) % colors.size()], cage, Vector3(-0.5 + k * 0.5, 0.425, 0.35 - 0.3 * (k % 2)))
			2:
				_box(f, Vector3(0.7, 1.8, 0.8), m["dark"], cage, Vector3(0.2, 0.9, 0.3))
				_box(f, Vector3(0.5, 0.2, 0.02), m["slit"], cage, Vector3(0.2, 1.2, -0.11))
				_box(f, Vector3(0.5, 0.06, 0.2), m["slit"], cage, Vector3(0.2, 1.83, 0.1))
			3:
				_cyl(f, 0.35, 0.6, m["pale"], cage, Vector3(0.0, 0.3, 0.2))
				_cyl(f, 0.18, 0.9, m["white"], cage, Vector3(0.0, 1.05, 0.2))
				_ball(f, 0.2, 0.4, m["white"], cage, Vector3(0.0, 1.65, 0.2))
			4:
				for k in 2:
					_box(f, Vector3(1.2, 0.3, 0.5), m["dark"], cage, Vector3(0.0, 0.15 + k * 0.3, 0.3))
				_box(f, Vector3(1.0, 0.04, 0.3), green, cage, Vector3(0.0, 0.62, 0.3))
	var table := lay.spot(-0.6, -lay.hv * 0.35, 2.2, 1.2, 2, 7)
	if not table.is_empty():
		_box(f, Vector3(2.0, 0.9, 1.0), m["metal"], table, Vector3(0.0, 0.45, 0.0))
		_box(f, Vector3(0.08, 1.0, 0.08), m["dark"], table, Vector3(-0.8, 1.4, 0.4))
		_box(f, Vector3(0.9, 0.06, 0.3), m["cold"], table, Vector3(-0.4, 1.9, 0.4))
		_box(f, MONITOR, m["led_amber"], table, Vector3(0.6, 1.08, 0.3))
		_box(f, PARCEL, colors[1], table, Vector3(-0.3, 1.05, -0.1))
		_box(f, PARCEL, colors[0], table, Vector3(0.15, 1.05, -0.2))
	var truck: Dictionary = f.island(zone, 0.7, 0.8)
	if not truck.is_empty() and int(f.fit(3, 1)) > 0:
		_box(f, Vector3(0.5, 1.2, 0.08), m["goods_a"], truck, Vector3(0.0, 0.6, 0.3))
		_box(f, Vector3(0.5, 0.05, 0.4), m["metal"], truck, Vector3(0.0, 0.05, 0.1))
		_box(f, CRATE_S, m["crate"], truck, Vector3(0.0, 0.3, 0.0))


## Förderbandstück als ein Stück (3 + Pakete Meshes, L x 1,0 m): Gestell, Gurt, eine Leuchtleiste an der Kante
## (20 cm breit, sonst flimmert sie), Pakete in gewürfelten Farben. scanner = Torbogen mit rotem Lichtvorhang.
static func _belt(f, spot: Dictionary, length: float, strip: Material, colors: Array, scanner: bool) -> void:
	var m: Dictionary = f.palette
	_box(f, Vector3(length, 0.6, 0.9), m["metal"], spot, Vector3(0.0, 0.3, 0.0))
	_box(f, Vector3(length, 0.08, 0.6), m["dark"], spot, Vector3(0.0, 0.64, 0.0))
	_box(f, Vector3(length - 0.2, 0.06, 0.2), strip, spot, Vector3(0.0, 0.63, -0.37))
	for i in int(length / 1.2):
		if _chance(f, 0.75):
			_box(f, PARCEL, _pick(f, colors), spot, Vector3(-length / 2.0 + 0.7 + i * 1.2, 0.83, (f.rng.randi() % 3 - 1) * 0.08))
	if scanner:
		for z: float in [-0.42, 0.42]:
			_box(f, Vector3(0.12, 1.7, 0.12), m["dark"], spot, Vector3(length / 4.0, 0.85, z))
		_box(f, Vector3(0.3, 0.15, 0.96), m["dark"], spot, Vector3(length / 4.0, 1.75, 0.0))
		_box(f, Vector3(0.2, 0.85, 0.6), _glow(f, GLOW_RED, 1.5), spot, Vector3(length / 4.0, 1.2, 0.0))


## SORTIERANLAGE: ein Förderband im U (zwei Läufe verschiedener Länge, ein Querstück) mit bunten Paketen und
## Leuchtkanten, ein Scannertor mit rotem Lichtvorhang, darunter Zielbehälter mit farbigen Leuchtschildern,
## ein Steuerschrank mit Rundumleuchte, Gitterwagen.
static func _sto_conveyor(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var colors: Array = [m["crate"], m["crate"], m["goods_a"], m["goods_b"], m["white"]]
	var lengths: Array = [2.0, 3.0, 4.0, 6.0]
	var a := minf(lay.hv - 1.9, 3.0) if lay.hv >= 3.4 else 0.0
	var end_u := lay.hu - 1.5
	var top_len := _fit_len(lay.hu * 2.0 - 2.0, lengths)
	if top_len <= 0.0:
		return
	var top := lay.spot(end_u - top_len / 2.0, a, top_len, 1.0, 0, 12)
	if not top.is_empty():
		_belt(f, top, top_len, m["led_amber"], colors, true)
	if a > 0.0:
		var low_len := maxf(_fit_len(top_len - 1.0, lengths), 2.0)
		var low := lay.spot(end_u - low_len / 2.0, -a, low_len, 1.0, 2, 8)
		if not low.is_empty():
			_belt(f, low, low_len, m["slit"], colors, false)
		var link_len := _fit_len(a * 2.0 - 1.3, lengths)
		if link_len > 0.0:
			var link := lay.spot(lay.hu - 0.8, 0.0, link_len, 1.0, 1, 8)
			if not link.is_empty():
				_belt(f, link, link_len, m["led_amber"], colors, false)
		var labels: Array = [m["led_green"], _glow(f, GLOW_PINK, 2.5), m["slit"], m["led_amber"]]
		for i in int(low_len / 1.5):
			var bin := lay.spot(end_u - low_len + 0.75 + i * 1.5, -a - 1.25, 1.1, 1.1, 2, 3)
			if bin.is_empty():
				continue
			_box(f, Vector3(1.0, 0.8, 1.0), m["crate"] if i % 2 == 0 else m["metal"], bin, Vector3(0.0, 0.4, 0.0))
			_box(f, Vector3(0.8, 0.2, 0.8), colors[(i + 2) % colors.size()], bin, Vector3(0.0, 0.85, 0.0))
			_box(f, Vector3(0.8, 0.04, 0.2), labels[i % labels.size()], bin, Vector3(0.0, 0.97, -0.3))
	if a >= 2.0:
		lay.decal(end_u - 3.0, 0.0, 3.0, a * 2.0 - 2.0, _paint(f, NAVY))
		var heap := lay.spot(end_u - 3.0, 0.0, 2.2, 1.8, 0, 8)
		if not heap.is_empty():
			for i in 7:
				var at: Vector3 = [Vector3(-0.6, 0.0, 0.3), Vector3(0.0, 0.0, 0.4), Vector3(0.6, 0.0, 0.2), Vector3(-0.3, 0.0, -0.3), Vector3(0.4, 0.0, -0.4), Vector3(-0.2, 0.4, 0.2), Vector3(0.3, 0.4, 0.0)][i]
				_box(f, CRATE_S if i % 3 == 0 else PARCEL, _pick(f, colors), heap, at + Vector3(0.0, 0.225 if i % 3 == 0 else 0.15, 0.0))
	var cabinet := lay.spot(end_u - top_len - 0.8, a, 1.0, 0.7, 3, 5)
	if not cabinet.is_empty():
		_cabinet(f, cabinet, Vector3.ZERO, m["pale"], m["screen"], m["led_green"])
		_cyl(f, 0.06, 0.4, m["metal"], cabinet, Vector3(0.0, 2.1, 0.0))
		_cyl(f, 0.14, 0.2, _glow(f, GLOW_AMBER, 3.0), cabinet, Vector3(0.0, 2.4, 0.0))
	for i in int(f.fit(4, 1 + int(zone.get_area() / 50.0))):
		var trolley: Dictionary = f.island(zone, 0.9, 0.7)
		if trolley.is_empty():
			break
		_box(f, Vector3(0.8, 0.1, 0.6), m["metal"], trolley, Vector3(0.0, 0.2, 0.0))
		_box(f, Vector3(0.8, 1.2, 0.05), m["metal"], trolley, Vector3(0.0, 0.85, 0.28))
		_box(f, PARCEL, _pick(f, colors), trolley, Vector3(-0.15, 0.4, 0.0))
		_box(f, PARCEL, _pick(f, colors), trolley, Vector3(0.1, 0.7, -0.05))


## CONTAINERHOF: Seecontainer in kräftigen Farben, 3 und 6 m lang, manche mit einer andersfarbigen, versetzten
## Dachlast (ein zweiter Container darüber passte nicht unter die 3-m-Decke – er stünde dem Stockwerk darüber
## im Fußboden), auf jedem Dach eine Leuchtkennung; einer ist oben offen – darin warmes Licht, Kisten und ein
## Serverschrank (jemand betreibt hier etwas). Um einen kurzen Container kreist ein Holo-Zollscanner.
static func _sto_containers(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var paints: Array = [m["goods_a"], m["goods_b"], m["goods_c"], _paint(f, ORANGE), _paint(f, TEAL), _paint(f, RUST)]
	var rows := clampi(int((lay.hv * 2.0 + 1.2) / 3.9), 1, 4)
	var open_row: int = f.rng.randi() % rows
	var scanned := false
	var opened := false
	var index: int = f.rng.randi() % paints.size()
	for row in rows:
		var v := (row - (rows - 1) * 0.5) * 3.9
		var room := lay.hu * 2.0 - 0.4
		var u := -lay.hu + 0.2 + (0.8 if row % 2 == 1 else 0.0)
		room -= 0.8 if row % 2 == 1 else 0.0
		while room >= 3.2:
			var length := 6.0 if room >= 6.2 and _chance(f, 0.6) else 3.0
			if _chance(f, 0.15):
				u += 2.0
				room -= 2.0
				continue
			var box := lay.spot(u + length / 2.0 + 0.1, v, length + 0.2, 2.6, 0 if row % 2 == 0 else 2, 9)
			if box.is_empty() and length == 6.0:   # kein Platz für den langen: der kurze an dieselbe Stelle
				length = 3.0
				box = lay.spot(u + length / 2.0 + 0.1, v, length + 0.2, 2.6, 0 if row % 2 == 0 else 2, 9)
			if box.is_empty():
				u += 1.0
				room -= 1.0
				continue
			u += length + 0.7
			room -= length + 0.7
			index += 1
			if row == open_row and not opened and length == 6.0:
				opened = true
				for z: float in [-1.16, 1.16]:
					_box(f, Vector3(6.0, 2.4, 0.08), paints[index % paints.size()], box, Vector3(0.0, 1.2, z))
				_box(f, Vector3(0.08, 2.4, 2.24), paints[index % paints.size()], box, Vector3(-2.96, 1.2, 0.0))
				f.put(MeshFactory.plane(Vector2(5.5, 2.0)), _glow(f, Color(1.0, 0.75, 0.45), 1.25) if _chance(f, 0.5) else m["dance_c"], box, Vector3(0.0, 0.12, 0.0))
				_box(f, CRATE_L, m["crate"], box, Vector3(-2.2, 0.5, 0.5))
				_box(f, CRATE_M, m["goods_c"], box, Vector3(-1.1, 0.4, -0.6))
				_box(f, Vector3(0.7, 1.8, 0.8), m["dark"], box, Vector3(0.6, 0.9, 0.6))
				_box(f, Vector3(0.5, 0.06, 0.2), m["slit"], box, Vector3(0.6, 1.83, 0.4))
				_box(f, Vector3(1.6, 0.4, 0.8), m["linen"], box, Vector3(1.8, 0.2, -0.6))
				continue
			_box(f, Vector3(length, 2.4, 2.4), paints[index % paints.size()], box, Vector3(0.0, 1.2, 0.0))
			_box(f, Vector3(0.08, 2.2, 2.2), m["metal"], box, Vector3(length / 2.0 + 0.04, 1.2, 0.0))
			var loaded: bool = length == 6.0 and _chance(f, 0.55)
			if loaded:
				var offset := -1.5 if _chance(f, 0.5) else 1.5
				_box(f, Vector3(2.5, 0.4, 2.0), paints[(index + 2) % paints.size()], box, Vector3(offset, 2.6, 0.0))
				_box(f, Vector3(1.5, 0.04, 0.5), m["neon"], box, Vector3(offset, 2.82, 0.0))
				_box(f, Vector3(1.5, 0.04, 0.5), m["slit"], box, Vector3(-offset, 2.42, 0.0))
			else:
				_box(f, Vector3(1.5, 0.04, 0.5), m["neon"] if index % 2 == 0 else m["slit"], box, Vector3(-length / 4.0, 2.42, 0.0))
			if length == 3.0 and not scanned and _chance(f, 0.6):
				scanned = true
				var holo := _holo(f, "cyan")
				_holo_ring(f, 2.0, 2.12, holo, box, Vector3(0.0, 0.8, 0.0))
				_holo_ring(f, 2.0, 2.12, holo, box, Vector3(0.0, 1.9, 0.0))
	for i in int(f.fit(2, 2 + int(zone.get_area() / 50.0))):
		var prop: Dictionary = f.island(zone, 0.7, 0.7)
		if prop.is_empty():
			break
		if i % 2 == 0:
			_cyl(f, 0.28, 0.85, m["goods_a"] if i % 4 == 0 else m["metal"], prop, Vector3(0.0, 0.425, 0.0))
		else:
			_cyl(f, 0.2, 0.06, _paint(f, ORANGE), prop, Vector3(0.0, 0.03, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.04, 0.16, 0.6), _paint(f, ORANGE), prop, Vector3(0.0, 0.36, 0.0))
	var flood: Dictionary = f.at_wall(zone, 0.6, 0.6)
	if not flood.is_empty() and int(f.fit(3, 1)) > 0:
		_cyl(f, 0.06, 2.6, m["metal"], flood, Vector3(0.0, 1.3, 0.0))
		_box(f, Vector3(0.5, 0.3, 0.2), m["dark"], flood, Vector3(0.0, 2.7, 0.0))
		_box(f, Vector3(0.4, 0.2, 0.04), m["cold"], flood, Vector3(0.0, 2.7, -0.12))


## GEFAHRSTOFFECKE: ein gelb gerahmtes Warnfeld, in der Mitte ein Projektor mit schwebendem Holo-Warnzeichen,
## an den Ecken Warnbaken mit Bernsteinkopf (leuchtend, kein Licht), Fässer in Auffangwannen, weiße IBC-Tanks
## im Gitterrahmen, eine grün glimmende Lache, eine Notdusche und ein gelber Anzugschrank.
static func _sto_hazmat(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var yellow: Material = _paint(f, YELLOW)
	var su := minf(snappedf(lay.hu * 2.0 - 1.0, 0.5), 7.0)
	var sv := minf(snappedf(lay.hv * 2.0 - 2.4, 0.5), 6.0)
	var cv := -0.6
	if lay.decal(0.0, cv, su, sv, yellow):
		lay.decal(0.0, cv, su - 1.0, sv - 1.0, m["dark"], DECAL_TOP)
	lay.decal(su / 2.0 - 1.6, cv - sv / 2.0 + 1.4, 1.5, 1.0, _glow(f, GLOW_GREEN, 1.0), DECAL_TOP + 0.015)
	var pad := lay.spot(0.0, cv, 1.0, 1.0, 0, 3)
	if not pad.is_empty():
		_holo_pad(f, pad, Vector3.ZERO, m["led_amber"])
		_holo_put(f, _holo_quad(f), _holo(f, "warn"), pad, Vector3(0.0, 1.9, 0.0))
	for k in 4:
		var beacon := lay.spot((su / 2.0 - 0.25) * (1.0 if k % 2 == 0 else -1.0), cv + (sv / 2.0 - 0.25) * (1.0 if k < 2 else -1.0), 0.4, 0.4, 0, 2)
		if beacon.is_empty():
			continue
		_cyl(f, 0.06, 1.8, yellow, beacon, Vector3(0.0, 0.9, 0.0))
		_cyl(f, 0.15, 0.25, _glow(f, GLOW_AMBER, 3.0), beacon, Vector3(0.0, 1.9, 0.0))
	for k in 3:
		var bu: float = [su / 2.0 - 1.6, -su / 2.0 + 1.6, -su / 2.0 + 1.7][k]
		var bv: float = [cv - sv / 2.0 + 1.5, cv + sv / 2.0 - 1.5, cv - sv / 2.0 + 1.6][k]
		var bund := lay.spot(bu, bv, 1.8, 1.8, 0, 6)
		if bund.is_empty() or (k == 2 and _chance(f, 0.4)):
			continue
		_box(f, Vector3(1.7, 0.15, 1.7), m["dark"], bund, Vector3(0.0, 0.075, 0.0))
		for i in 3 + int(_chance(f, 0.5)):
			var at: Vector3 = [Vector3(-0.4, 0.0, 0.4), Vector3(0.4, 0.0, 0.35), Vector3(-0.35, 0.0, -0.4), Vector3(0.4, 0.0, -0.4)][i]
			_cyl(f, 0.28, 0.85, [m["goods_a"], yellow, m["goods_b"], m["plant"]][(i + k) % 4], bund, at + Vector3(0.0, 0.575, 0.0))
		_cyl(f, 0.22, 0.04, m["led_green"], bund, Vector3(-0.4, 1.02, 0.4))
	var totes := clampi(int((lay.hu * 2.0 - 3.0) / 1.4), 0, 4)
	for i in totes:
		var tote := lay.spot(-lay.hu + 0.8 + i * 1.4, lay.hv - 0.7, 1.2, 1.2, 0, 5)
		if tote.is_empty():
			continue
		_box(f, Vector3(1.1, 0.15, 1.1), m["metal"], tote, Vector3(0.0, 0.075, 0.0))
		_box(f, Vector3(1.0, 1.0, 1.0), m["white"], tote, Vector3(0.0, 0.65, 0.0))
		_box(f, Vector3(1.1, 0.06, 1.1), m["metal"], tote, Vector3(0.0, 1.18, 0.0))
		if i % 3 == 1:
			_box(f, Vector3(1.0, 1.0, 1.0), m["white"], tote, Vector3(0.0, 1.71, 0.0))
		_cyl(f, 0.14, 0.08, [m["goods_a"], m["goods_b"], yellow][i % 3], tote, Vector3(0.0, 2.25 if i % 3 == 1 else 1.25, 0.0))
	var shower := lay.spot(lay.hu - 0.7, lay.hv - 0.7, 1.2, 1.2, 0, 4)
	if not shower.is_empty():
		_box(f, Vector3(1.1, 0.1, 1.1), m["mint"], shower, Vector3(0.0, 0.05, 0.0))
		for x: float in [-0.5, 0.5]:
			_box(f, Vector3(0.1, 2.2, 0.1), yellow, shower, Vector3(x, 1.1, 0.45))
		_box(f, Vector3(1.1, 0.1, 0.2), m["cold"], shower, Vector3(0.0, 2.25, 0.45))
	var locker: Dictionary = f.at_wall(zone, 1.2, 0.6)
	if not locker.is_empty() and int(f.fit(3, 1)) > 0:
		_box(f, Vector3(1.1, 1.9, 0.5), yellow, locker, Vector3(0.0, 0.95, 0.0))
		_box(f, Vector3(0.3, 0.3, 0.04), m["led_amber"], locker, Vector3(0.0, 1.4, -0.27))
		_ball(f, 0.2, 0.36, m["white"], locker, Vector3(0.3, 2.05, 0.0))


## DROHNENPORT: runde Ladeplätze mit Leuchtkranz im versetzten Muster, auf manchen eine Drohne mit vier
## Rotoren, über den freien schwebt ein Holo-Anflugzeichen (Ring und Kegel), dazwischen Ladesäulen, hinten
## ein Paketregal und ein Leitpult. Das kalte Cyan setzt sich vom bernsteinfarbenen Lager ab.
static func _sto_drones(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var holo := _holo(f, "cyan")
	var cyan: Material = _glow(f, GLOW_CYAN, 2.5)
	var red: Material = _glow(f, GLOW_RED, 3.0)
	var colors: Array = [m["crate"], m["goods_a"], m["goods_b"], m["white"]]
	var back := 1.2 if lay.hv >= 3.5 else 0.0
	var cols := int((lay.hu * 2.0 - 0.2) / 3.0)
	var rows := int((lay.hv * 2.0 - back - 0.2) / 2.6)
	lay.decal(0.0, -back / 2.0, lay.hu * 2.0 - 0.5, rows * 2.6, _paint(f, INK))
	var ports := 0     # der erste Platz fällt nie dem Würfel zum Opfer: ein Drohnenport ohne Platz ist keiner
	for row in rows:
		for col in cols - (row % 2):
			var u := (col - (cols - (row % 2) - 1) * 0.5) * 3.0
			var v := -lay.hv + 1.3 + row * 2.6
			if cols * rows > 2 and ports > 0 and _chance(f, 0.28):
				continue
			var port := lay.spot(u, v, 2.2, 2.2, 0, 8)
			if port.is_empty():
				continue
			ports += 1
			_cyl(f, 1.0, 0.12, m["dark"], port, Vector3(0.0, 0.06, 0.0))
			_ring(f, 0.75, 0.95, cyan if (row + col) % 3 != 0 else m["led_amber"], port, Vector3(0.0, 0.14, 0.0))
			if _chance(f, 0.55):
				var y := 0.3 if _chance(f, 0.7) else 1.7
				_box(f, Vector3(0.6, 0.2, 0.6), m["white"] if (row + col) % 2 == 0 else m["dark"], port, Vector3(0.0, y, 0.0))
				for k in 4:
					_cyl(f, 0.22, 0.04, m["metal"], port, Vector3(0.42 if k % 2 == 0 else -0.42, y + 0.12, 0.42 if k < 2 else -0.42))
				_box(f, LED, red, port, Vector3(0.0, y + 0.05, -0.31))
				if y > 1.0:
					_box(f, PARCEL, _pick(f, colors), port, Vector3(0.0, y - 0.3, 0.0))
			else:
				_holo_ring(f, 0.5, 0.58, holo, port, Vector3(0.0, 2.3, 0.0))
				_holo_put(f, MeshFactory.tapered_cylinder(0.35, 0.03, 0.7), holo, port, Vector3(0.0, 1.7, 0.0))
			if col < cols - (row % 2) - 1 and _chance(f, 0.5):
				var pylon := lay.spot(u + 1.5, v, 0.5, 0.5, 0, 3)
				if not pylon.is_empty():
					_box(f, Vector3(0.4, 1.4, 0.4), m["dark"], pylon, Vector3(0.0, 0.7, 0.0))
					_box(f, Vector3(0.2, 1.0, 0.04), m["led_green"] if _chance(f, 0.6) else m["led_amber"], pylon, Vector3(0.0, 0.8, -0.22))
					_box(f, Vector3(0.3, 0.04, 0.3), cyan, pylon, Vector3(0.0, 1.42, 0.0))
	if back > 0.0:
		var length := _fit_len(lay.hu * 2.0 - 3.4, [2.0, 3.0, 4.0, 6.0])
		var shelf := lay.spot(-lay.hu + 0.3 + length / 2.0, lay.hv - 0.45, length, 0.7, 0, 3 + int(length) * 2) if length > 0.0 else {}
		if not shelf.is_empty():
			for x: float in [-length / 2.0 + 0.04, length / 2.0 - 0.04]:
				_box(f, Vector3(0.08, 1.9, 0.6), m["metal"], shelf, Vector3(x, 0.95, 0.0))
			for level in 2:
				_box(f, Vector3(length, 0.05, 0.6), m["metal"], shelf, Vector3(0.0, 0.8 + level * 0.9, 0.0))
				for i in int(length):
					if _chance(f, 0.7):
						_box(f, PARCEL, _pick(f, colors), shelf, Vector3(-length / 2.0 + 0.5 + i * 1.0, 0.98 + level * 0.9, 0.0))
		var kiosk := lay.spot(lay.hu - 1.3, lay.hv - 0.55, 2.0, 0.9, 0, 5)
		if not kiosk.is_empty():
			_box(f, Vector3(1.8, 1.0, 0.5), m["metal"], kiosk, Vector3(0.0, 0.5, 0.15))
			_box(f, Vector3(1.6, 0.05, 0.5), cyan, kiosk, Vector3(0.0, 1.03, 0.15))
			_box(f, MONITOR, m["led_amber"], kiosk, Vector3(0.5, 1.25, 0.3))
			_stool(f, kiosk, Vector3(-0.3, 0.0, -0.25), m["dark"])


## SCHWARZMARKT: ein Stand unter einem halben Planendach (nur über dem Rückregal, damit man die Ware sieht) mit
## Neonschild, Waffenkoffer mit grünem Schaumstoff, leuchtenden Ampullen und Chips; darüber das Holo-Auge des
## Händlers. Davor Bodenhändler auf Teppichen, Fasstonnen mit Glut, Kisten als Hocker, eine Lichterkette.
static func _sto_market(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone)
	var pink: Material = _glow(f, GLOW_PINK, 2.5)
	var tarps: Array = [_paint(f, TEAL), m["fabric"], _paint(f, ORANGE), m["velvet"]]
	var vials: Array = [pink, m["slit"], m["led_green"]]
	var stalls := clampi(int((lay.hu * 2.0 - 0.2) / 3.8), 1, 3)
	var eye_at: int = f.rng.randi() % stalls
	for k in 2:
		lay.decal((k * 2 - 1) * lay.hu * 0.4, -lay.hv + 1.4 + k * 0.5, 2.0, 1.5, m["rug"] if k == 0 else _paint(f, VIOLET))
	for i in stalls:
		var stall := lay.spot((i - (stalls - 1) * 0.5) * 3.8, lay.hv - 1.35 - (0.5 if i % 2 == 1 else 0.0), 3.4, 2.6, 0, 15)
		if stall.is_empty():
			continue
		_box(f, Vector3(3.0, 0.9, 0.7), m["crate"] if i % 2 == 0 else m["wood"], stall, Vector3(0.0, 0.45, -0.7))
		_box(f, Vector3(3.0, 1.8, 0.4), m["dark"], stall, Vector3(0.0, 0.9, 1.0))
		_box(f, Vector3(2.8, 0.2, 0.04), pink if i % 2 == 0 else m["slit"], stall, Vector3(0.0, 1.4, 0.78))
		_box(f, Vector3(2.8, 0.2, 0.04), m["led_green"], stall, Vector3(0.0, 0.9, 0.78))
		_box(f, Vector3(3.2, 0.06, 1.3), tarps[(i + int(lay.flip + 1.0)) % tarps.size()], stall, Vector3(0.0, 2.3, 0.6))
		for x: float in [-1.5, 1.5]:
			_box(f, Vector3(0.1, 2.3, 0.1), m["metal"], stall, Vector3(x, 1.15, 0.0))
		_box(f, Vector3(1.6, 0.35, 0.2), pink if i % 2 == 1 else m["led_green"], stall, Vector3(0.4, 2.1, -0.1))
		_box(f, Vector3(3.0, 0.06, 0.2), m["warm"], stall, Vector3(0.0, 2.3, -0.15))
		_box(f, Vector3(0.9, 0.2, 0.5), m["dark"], stall, Vector3(-0.9, 1.0, -0.7))
		_box(f, Vector3(0.8, 0.04, 0.4), _glow(f, GLOW_GREEN, 1.5), stall, Vector3(-0.9, 1.12, -0.7))
		for k in 3:
			_cyl(f, 0.1, 0.3, vials[(i + k) % vials.size()], stall, Vector3(0.1 + k * 0.3, 1.05, -0.7))
		_box(f, Vector3(0.5, 0.1, 0.4), m["goods_c"], stall, Vector3(1.15, 0.95, -0.7))
		_stool(f, stall, Vector3(0.6, 0.0, 0.2), m["dark"])
		if i == eye_at:
			_holo_put(f, _holo_quad(f), _holo(f, "eye"), stall, Vector3(-0.6, 3.5, 0.0))
	for j in clampi(int((lay.hv * 2.0 - 4.5) / 3.8), 0, 2):
		var side_stall := lay.spot(lay.hu - 1.0, lay.hv - 5.0 - j * 3.8, 3.0, 1.8, 1, 8)
		if side_stall.is_empty():
			continue
		_box(f, Vector3(2.8, 0.8, 0.7), m["crate"], side_stall, Vector3(0.0, 0.4, -0.4))
		_box(f, Vector3(2.8, 0.06, 1.0), tarps[(j + 1) % tarps.size()], side_stall, Vector3(0.0, 2.2, 0.35))
		for x: float in [-1.3, 1.3]:
			_box(f, Vector3(0.1, 2.2, 0.1), m["metal"], side_stall, Vector3(x, 1.1, 0.75))
		_box(f, Vector3(1.2, 0.3, 0.2), m["led_green"] if j == 0 else pink, side_stall, Vector3(-0.5, 2.0, -0.2))
		for k in 3:
			_box(f, Vector3(0.5, 0.2, 0.4), [m["goods_a"], vials[k], m["goods_c"]][k], side_stall, Vector3(-0.8 + k * 0.8, 0.9, -0.4))
	for k in 2:
		for i in 3:
			var ware := lay.spot((k * 2 - 1) * lay.hu * 0.4 - 0.6 + i * 0.6, -lay.hv + 1.4 + k * 0.5 + (0.3 if i == 1 else -0.2), 0.5, 0.5, 0, 2)
			if ware.is_empty() or _chance(f, 0.25):
				continue
			if (i + k) % 2 == 0:
				_box(f, Vector3(0.4, 0.25, 0.4), [m["goods_a"], m["goods_b"], m["goods_c"]][i], ware, Vector3(0.0, 0.125, 0.0))
				_box(f, Vector3(0.3, 0.04, 0.3), vials[(i + k) % vials.size()], ware, Vector3(0.0, 0.27, 0.0))
			else:
				_cyl(f, 0.12, 0.35, vials[i % vials.size()], ware, Vector3(0.0, 0.175, 0.0))
	for i in int(f.fit(2, 1 + int(zone.get_area() / 60.0))):
		var fire: Dictionary = f.island(zone, 0.8, 0.8)
		if fire.is_empty():
			break
		_cyl(f, 0.3, 0.85, _paint(f, RUST), fire, Vector3(0.0, 0.425, 0.0))
		_cyl(f, 0.25, 0.04, _glow(f, GLOW_AMBER, 2.5), fire, Vector3(0.0, 0.87, 0.0))
	for i in int(f.fit(2, 3 + int(zone.get_area() / 40.0))):
		var seat: Dictionary = f.island(zone, 0.8, 0.8) if i % 2 == 0 else f.at_wall(zone, 0.8, 0.8)
		if seat.is_empty():
			break
		_box(f, CRATE_S, m["crate"] if i % 3 != 0 else m["goods_b"], seat, Vector3(0.0, 0.225, 0.0))
		if i % 3 == 1:
			_box(f, Vector3(0.2, 0.25, 0.2), m["warm"], seat, Vector3(0.1, 0.575, 0.0))


# ==============================================================================
#  KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 1, 2026-10-19)
# ==============================================================================
## Drei Szenen nur für KELLERLAGER: interior_kit schickt die Nutzung "storage" einer Kellerebene mit dem Schlüssel "cellar" an
## den Zonenplaner (THEMES["cellar"] oben) und stellt Heizraum bzw. Generatorhalle selbst in den Technikraum kleiner Keller
## (interior_kit._furnish_cellar). Lesbar von oben über GLÜHENDE Brennerfenster mit Lichtlache (Natriumorange),
## Warnstreifen unter und vor den Maschinen, türkise Pegelleisten, dicke Rohre. Alles Feste bleibt unter 2,9 m (Kopf dieser
## Datei; ein Keller hat dieselbe Decke), Abgasrohre enden bei 2,85. Kein Hologramm, also kein neues ShaderMaterial.
## Lichtlachen gehen als Hüllenteil über f.add (NICHT MeshFactory.light_pool): Die Gruppe "light_pools" blendet die
## Untergrundansicht über der Grube aus – diese hier liegen IN der Grube und müssen bleiben.
const SODIUM := Color(1.0, 0.5, 0.12)        # = interior_kit.CELLAR_SODIUM
const TEAL_GLOW := Color(0.1, 0.95, 0.82)    # = interior_kit.CELLAR_TEAL
const BOILER := Color(0.22, 0.32, 0.3)       # Kesselmantel: oxidgrüner Anstrich
const RED_PAINT := Color(0.58, 0.1, 0.08)
const GAUGES := [0.6, 1.0, 1.4]              # Länge der Pegelleiste auf einem Tank (feste Maße: ein Mesh je Länge)


## Lichtlache auf dem Boden (Hüllenteil, siehe oben): at in x/z, size = Ausdehnung, additiv und weich auslaufend.
static func _cellar_glow(f, at: Vector2, size: Vector2, color: Color, alpha: float) -> void:
	if int(f.fit(1, 1)) == 0:
		return
	var pool: MeshInstance3D = f.add(MeshFactory.plane(size), f.materials.light_pool(color, alpha), Vector3(at.x, DECAL_Y + 0.02, at.y))
	pool.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pool.name = "CellarGlow"


## Steht an der Rückseite der Szene schon etwas (die Rohrböcke der Kellerknochen, interior_kit._cellar_bones: 0,5 m tief an
## den Außenwänden)? Dann rückt die Maschinenreihe um 0,6 m vor – sonst fiele jeder Kessel und jede Maschine an den Rohren
## aus (gemessen: Technikraum im Hinterraum eines 12 x 15-m-Kellers ohne einen einzigen Kessel). 0 = Rückseite frei.
static func _back_shift(f, lay: Lay, width: float) -> float:
	var center := lay.world(0.0, lay.hv - 0.3)
	var span := Vector2(width, 0.5) if lay.t.x != 0.0 else Vector2(0.5, width)
	return 0.0 if f.is_free(lay.zone, Rect2(center - span / 2.0, span)) else 0.6


## HEIZRAUM: eine Reihe Kessel an der Rückseite – oxidgrüner Mantel mit Spannbändern, Haube, Abgasstutzen bis 2,85 m, ein
## GLÜHENDES Brennerfenster mit Glutlache davor und ein Kurvenschirm –, dahinter an der Wand die Sammelleitung auf Böcken,
## davor ein Warnstreifen und Pumpen auf gelben Sockeln mit grüner Betriebsleuchte, an einer Seitenwand ein roter
## Ausdehnungsbehälter. Wächst mit der Zone: bis vier Kessel, bis vier Pumpen.
static func _cel_plant(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var shell: Material = _paint(f, BOILER)
	var yellow: Material = _paint(f, YELLOW)
	var red: Material = _paint(f, RED_PAINT)
	var fire: Material = _glow(f, SODIUM, 3.0)
	var status: Material = _glow(f, GLOW_GREEN, 2.6)
	var count := clampi(int((lay.hu * 2.0 - 0.4) / 2.2), 1, 4)
	var row := minf(snappedf(count * 2.2, 0.5), snappedf(lay.hu * 2.0 - 0.5, 0.5))
	var shift := _back_shift(f, lay, row)
	var bv := lay.hv - 1.35 - shift
	# Boden zuerst (decal prüft die freie Fläche): Warnstreifen vor der Kesselreihe
	lay.decal(0.0, bv - 1.25, row, 0.5, m["hazard"])
	var header_len := _fit_len(lay.hu * 2.0 - 0.6, [2.0, 3.0, 4.0, 6.0, 8.0])
	if header_len > 0.0 and shift == 0.0:
		var header := lay.spot(0.0, lay.hv - 0.18, header_len, 0.32, 0, 5)
		if not header.is_empty():
			_cyl(f, 0.13, header_len, m["pipe"], header, Vector3(0.0, 1.85, 0.0), true)
			_cyl(f, 0.09, header_len, shell, header, Vector3(0.0, 1.45, 0.02), true)
			for x: float in [-header_len / 2.0 + 0.15, header_len / 2.0 - 0.15]:
				_box(f, Vector3(0.1, 1.95, 0.24), m["metal"], header, Vector3(x, 0.975, 0.02))
	for i in count:
		var u := (i - (count - 1) * 0.5) * 2.2
		var boiler := lay.spot(u, bv, 1.8, 1.8, 0, 11)
		if boiler.is_empty():
			continue
		_cyl(f, 0.74, 0.12, m["dark"], boiler, Vector3(0.0, 0.06, 0.0))
		_cyl(f, 0.66, 2.1, shell, boiler, Vector3(0.0, 1.17, 0.0))
		for y: float in [0.7, 1.7]:
			_cyl(f, 0.69, 0.07, m["metal"], boiler, Vector3(0.0, y, 0.0))
		_cyl(f, 0.5, 0.12, m["metal"], boiler, Vector3(0.0, 2.28, 0.0))
		_cyl(f, 0.15, 0.5, m["pipe"], boiler, Vector3(0.22, 2.59, 0.22))
		_box(f, Vector3(0.44, 0.28, 0.06), fire, boiler, Vector3(0.0, 0.48, -0.66))
		_box(f, Vector3(0.36, 0.26, 0.05), m["screen_wave"], boiler, Vector3(0.36, 1.3, -0.6))
		var pos: Vector2 = boiler["pos"]
		var q: Vector2 = boiler["n"]
		_cellar_glow(f, pos - q * 1.2, Vector2(1.6, 1.6), SODIUM, 0.45)
	var pv := bv - 2.1
	if pv - 0.45 >= -lay.hv:
		var pumps := clampi(int((lay.hu * 2.0 - 0.4) / 1.6), 1, 4)
		for i in pumps:
			if i > 0 and _chance(f, 0.25):
				continue
			var pump := lay.spot((i - (pumps - 1) * 0.5) * 1.6, pv, 1.3, 0.9, 0, 6)
			if pump.is_empty():
				continue
			_box(f, Vector3(1.2, 0.14, 0.8), yellow, pump, Vector3(0.0, 0.07, 0.0))
			_cyl(f, 0.2, 0.6, m["metal"], pump, Vector3(-0.22, 0.38, 0.0), true)
			_cyl(f, 0.26, 0.28, _paint(f, RUST), pump, Vector3(0.3, 0.38, 0.0))
			_cyl(f, 0.07, 0.9, m["pipe"], pump, Vector3(0.3, 0.97, 0.15))
			_box(f, LED, status, pump, Vector3(-0.42, 0.3, -0.41))
	var tank: Dictionary = f.at_wall(zone, 0.8, 0.8)
	if not tank.is_empty() and int(f.fit(3, 1)) > 0:
		_cyl(f, 0.3, 0.12, m["dark"], tank, Vector3(0.0, 0.06, 0.0))
		_cyl(f, 0.3, 1.0, red, tank, Vector3(0.0, 0.62, 0.0))
		_ball(f, 0.3, 0.3, red, tank, Vector3(0.0, 1.12, 0.0))


## GENERATORHALLE: ein bis drei Notstromaggregate auf Warnstreifen-Feldern – gelber Motorblock, schwarzer Kühler mit Gitter,
## Natrium-Betriebsleiste obenauf, Schaltkasten mit Kurvenschirm, Schalldämpfer, Abgasrohr bis 2,82 m, Rundumleuchte –,
## seitlich ein rostroter Dieseltank auf Sätteln mit rotem Gefahrenschild und eine Fassgruppe.
static func _cel_generator(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var body: Material = _paint(f, YELLOW)
	var ink: Material = _paint(f, INK)
	var run: Material = _glow(f, SODIUM, 2.8)
	var beacon: Material = _glow(f, GLOW_AMBER, 3.0)
	var count := clampi(int((lay.hu * 2.0 - 0.2) / 3.6), 1, 3)
	var gv := lay.hv - 1.3 - _back_shift(f, lay, minf(count * 3.6, lay.hu * 2.0 - 0.2))
	for i in count:
		var u := (i - (count - 1) * 0.5) * 3.6
		lay.decal(u, gv, 3.5, 2.5, m["hazard"])   # Warnfeld VOR dem Stellplatz (decal prüft freie Fläche)
		var gen := lay.spot(u, gv, 3.2, 1.7, 0, 13)
		if gen.is_empty():
			continue
		_box(f, Vector3(3.0, 0.15, 1.5), ink, gen, Vector3(0.0, 0.075, 0.0))
		_box(f, Vector3(2.2, 1.25, 1.2), body, gen, Vector3(-0.25, 0.775, 0.0))
		_box(f, Vector3(0.4, 1.3, 1.3), ink, gen, Vector3(1.1, 0.8, 0.0))
		_box(f, Vector3(0.04, 0.9, 1.0), m["metal"], gen, Vector3(1.32, 0.8, 0.0))
		_box(f, Vector3(2.0, 0.04, 0.22), run, gen, Vector3(-0.25, 1.42, -0.2))
		_box(f, Vector3(0.5, 0.55, 0.1), ink, gen, Vector3(-1.1, 1.0, -0.66))
		_box(f, Vector3(0.4, 0.3, 0.04), m["screen_wave"], gen, Vector3(-1.1, 1.05, -0.72))
		_cyl(f, 0.2, 0.9, m["pipe"], gen, Vector3(0.1, 1.62, 0.35), true)
		_cyl(f, 0.12, 1.3, m["metal"], gen, Vector3(0.6, 2.17, 0.35))
		_cyl(f, 0.09, 0.14, beacon, gen, Vector3(-0.8, 1.47, 0.3))
	var fuel: Dictionary = f.at_wall(zone, 2.6, 1.3)
	if not fuel.is_empty() and int(f.fit(6, 1)) > 0:
		for x: float in [-0.8, 0.8]:
			_box(f, Vector3(0.2, 0.5, 1.0), ink, fuel, Vector3(x, 0.25, 0.0))
		_cyl(f, 0.55, 2.4, _paint(f, RUST), fuel, Vector3(0.0, 0.85, 0.0), true)
		_box(f, Vector3(0.5, 0.3, 0.04), _glow(f, GLOW_RED, 2.2), fuel, Vector3(0.0, 0.85, -0.57))
		_cyl(f, 0.08, 0.25, m["metal"], fuel, Vector3(0.6, 1.5, 0.0))
	var drums: Dictionary = f.at_wall(zone, 1.4, 0.7)
	if not drums.is_empty() and int(f.fit(3, 1)) > 0:
		for x: float in [-0.35, 0.35]:
			_cyl(f, 0.3, 0.9, _pick(f, [m["goods_a"], body, m["goods_b"]]), drums, Vector3(x, 0.45, 0.0))
		_box(f, LED, beacon, drums, Vector3(-0.35, 0.75, -0.31))


## TANKLAGER: liegende Tanks auf Sätteln in Reihen (Weiß isoliert, Petrol, Rost im Wechsel), auf jedem eine TÜRKISE
## Pegelleiste verschiedener Länge (von oben die Lesart des Themas) und ein Mannloch, vorn Auslass und Betriebsdiode; in einer
## Wandecke ein hoher Tank mit Pegelglas und Leiter. Wächst mit der Zone (Füllthema der Kellerszenen).
static func _cel_tanks(f, zone: Rect2, filler := false) -> void:
	var m: Dictionary = f.palette
	var lay := Lay.make(f, zone, 1)
	var gauge: Material = _glow(f, TEAL_GLOW, 2.4)
	var colors: Array = [m["pale"], _paint(f, TEAL), _paint(f, RUST), m["pale"]]
	var cols := maxi(int((lay.hu * 2.0 + 0.4) / 3.2), 1)
	var rows := maxi(int((lay.hv * 2.0 + 1.0) / 2.6), 1)
	var shift := _back_shift(f, lay, minf(cols * 3.2, lay.hu * 2.0 - 0.2))
	for r in rows:
		var v := lay.hv - 0.8 - shift - r * 2.6
		if v - 0.75 < -lay.hv:
			break
		for c in cols:
			var u := (c - (cols - 1) * 0.5) * 3.2
			var tank := lay.spot(u, v, 2.8, 1.5, 0, 9)
			if tank.is_empty():
				continue
			for x: float in [-0.85, 0.85]:
				_box(f, Vector3(0.22, 0.55, 1.2), m["dark"], tank, Vector3(x, 0.275, 0.0))
			_cyl(f, 0.62, 2.5, colors[(r + c) % colors.size()], tank, Vector3(0.0, 1.05, 0.0), true)
			for x: float in [-1.25, 1.25]:
				_cyl(f, 0.64, 0.06, m["metal"], tank, Vector3(x, 1.05, 0.0), true)
			_cyl(f, 0.18, 0.2, m["metal"], tank, Vector3(0.6, 1.72, 0.0))
			_box(f, Vector3(float(GAUGES[(r * 3 + c) % GAUGES.size()]), 0.04, 0.22), gauge, tank, Vector3(-0.35, 1.69, 0.0))
			_cyl(f, 0.07, 0.8, m["pipe"], tank, Vector3(-1.05, 0.4, -0.5))
			_box(f, LED, m["led_green"], tank, Vector3(1.0, 0.6, -0.64))
	if filler:
		return
	var tall: Dictionary = f.at_wall(zone, 1.5, 1.5)
	if not tall.is_empty() and int(f.fit(6, 1)) > 0:
		_cyl(f, 0.68, 2.55, m["pale"], tall, Vector3(0.0, 1.275, 0.0))
		for y: float in [0.9, 1.9]:
			_cyl(f, 0.7, 0.07, m["metal"], tall, Vector3(0.0, y, 0.0))
		_box(f, Vector3(0.22, 1.6, 0.04), gauge, tall, Vector3(0.0, 1.3, -0.7))
		for x: float in [-0.2, 0.2]:
			_box(f, Vector3(0.04, 2.5, 0.04), m["metal"], tall, Vector3(x, 1.25, -0.74))
