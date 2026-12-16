extends RefCounted
## building_builder.gd – Ein einzelnes Gebäude: Fassade, Dach, optional zurückgesetzter Turmaufbau,
## Antenne, Rohre, Balkone, Klimaanlagen, Eingang/Schaufenster mit Laternen, Feuerleiter.
## Ein Teil der Hochhäuser bekommt zusätzlich einen AUFZUG BIS AUFS DACH (rooftop.gd würfelt es
## deterministisch aus der Gebäudeposition aus). Gebaut wird hier dafür nichts – Brüstung und Aufzugshaus
## entstehen erst, wenn zum ersten Mal jemand hochfährt; der Wunsch geht nur an interiors.register() weiter.
## Die Straßenseite mit der begehbaren Tür entscheidet auch, wem das Haus gehört: Schaufenster = Laden
## (öffentlich), schlichte Tür = Wohnhaus (privat, siehe building_interiors.gd und bystanders.gd).
## Werbung und Schilder kommen vom AdvertisingBuilder. Welche Seiten zur Straße zeigen,
## entscheidet der BlockBuilder (Parameter fronts).
## HAT DAS HAUS EINEN BAUTYP (type_key, siehe data/building_types.gd), kommt am Ende des Abschnitts
## "BAUTYPEN" dazu, was es zu einem Kaufhaus, einer Klinik oder einem Stripclub macht: Lichtsignatur der
## Fassade, Vordach, Zeichen, Dachaufbau. Dieser Teil zieht KEINE Zufallszahl aus dem Stadt-RNG.
## JEDES HOCHHAUS (Hauptkörper ab TowerDressing.MIN_HEIGHT 18 m) bekommt danach den futuristischen
## DETAILPASS aus tower_dressing.gd: Krone, Masten, Ringbänder, Spines, Skydecks, Aufzugsröhre, Holo-Ringe,
## Sockel. Auch der zieht nichts aus dem Stadt-RNG – ein eigener Würfel aus der Position (Salz 9311).
## VERSIEGELTE EINGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4, Nutzer 2026-10-20: „ich kann auch gebäude
## eingänge entfernen, sodass manche gebäude nur durch tunnel zu erreichen kann“): Welche Fronten zu sind, sagt
## UndergroundPlan.sealed_for (Datei, sonst die Tresor-Automatik der Rasterstadt). Dort entsteht statt Tür bzw. Schaufenster
## die Stahlplatte aus SealedDoorKit (_add_sealed_door) – JEDER Wurf der Türbauer fällt trotzdem (_add_entrance/_add_shopfront
## mit dry), die Stadt bleibt bis auf die versiegelten Türen selbst bitgleich. Die Normalen gehen an interiors.register (sealed):
## Der Kern legt dort weder Türpolygon noch Türdurchgang auf die Weltkarte – vor dem Bake, wie es sein muss.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const AdvertisingBuilder = preload("res://scripts/world/advertising_builder.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
const InteriorFloors = preload("res://scripts/world/interior_floors.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const TowerDressing = preload("res://scripts/world/tower_dressing.gd")
const AdPosters = preload("res://scripts/data/ad_posters.gd")
const Districts = preload("res://scripts/data/districts.gd")
const DistrictLighting = preload("res://scripts/world/district_lighting.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): wie viele, sagt der Plan – Vorgabe der Mission,
## sonst ein eigener Würfel aus der Grundrissmitte. Siehe register() unten.
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")
## Schaufensterglas (Sprossen, Regalware, Lichtleiste) und Klimakästen (Lamellen, Lüfter, Statuspunkt) – siehe
## _shopfront_material() und _hvac_material(). Beides private ShaderMaterials dieses Builders, keine Cache-
## Materialien der MaterialLibrary, keine Instanz-Uniforms: alle Variation kommt im Shader aus der Weltposition.
const SHOPFRONT_SHADER := preload("res://shaders/shopfront_glass.gdshader")
const HVAC_SHADER := preload("res://shaders/hvac_box.gdshader")
## Optik der versiegelten Tür (RENDER: static func build(materials, width, height, accent) -> Node3D; Ursprung = Mitte der
## Türöffnung unten auf der Fassade, lokal +Z nach draußen, x entlang der Wand). Bewusst load() statt preload: Die Datei
## entsteht in derselben Etappe – fehlt sie, steht eine schlichte Platte da (_sealed_fallback), nie ein Parse-Fehler der Stadt.
const SEALED_KIT_PATH := "res://scripts/world/underground/sealed_door_kit.gd"
## Maße der versiegelten Öffnung: so breit und hoch wie der Leuchtrahmen einer Tür (_add_entrance 1,7 x 2,6)
const SEALED_WIDTH := 1.7
const SEALED_HEIGHT := 2.6

## Seiten, die zur Kamera zeigen (Kamera steht bei +X/+Z) -> nur dort lohnen sich Fassadendetails.
const VISIBLE_SIDES := [Vector3.RIGHT, Vector3.BACK]
## Ab dieser Kantenlänge (kürzere Seite) werden ALLE Fronten mit Tür begehbar, nicht nur die erste. Erst ab 20 m: Ein
## blockgroßes Kaufhaus mit 53 m Front und einem einzigen 2-m-Eingang wirkte wie eine Attrappe; kleine Häuser behielten
## eine Tür, weil jede zusätzliche ein Navigationspolygon mehr in der Erdgeschoss-Karte ist. Seit 2026-10-08 (Nutzer: „ich will
## auf jeder Seite einen Eingang haben“) 0: JEDE Front mit Tür ist ein Eingang, bei jedem Haus. Zu schmale Seiten lässt
## building_interiors.register weg (Tür samt Wandstücken passt nicht hinein).
const MULTI_DOOR_FROM := 0.0
## CYBER LAB (building_types.gd BIG "cyberlab", = CyberLabs.TYPE_KEY – die Regeldatei wird hier bewusst nicht vorgeladen,
## sie zieht walker.gd und das Profil nach): Schlüssel des Typs und der Typ, dessen Fassade und Plakat-Nachbarschaft er
## übernimmt (siehe _typed_facade und build).
const LAB_TYPE := "cyberlab"
const LAB_FACADE_FROM := "klinik"
## PFANDHAUS (building_types.gd SMALL "pfandhaus", = Pawnshops.TYPE_KEY – auch diese Regeldatei wird hier nicht vorgeladen):
## Seine Leuchtschrift bleibt auch von weitem sichtbar (keep_visible), die der Nudelbar nicht.
const PAWN_TYPE := "pfandhaus"

var ads: AdvertisingBuilder

var _ctx: BuildContext
var _ad_serial := 0   # laufende Nummer der Reklame (zwei Schilder an einem Haus würfeln für die Stadtteil-Dimmung verschieden)
## Schaufenster-Material je Glasfarbe (Schlüssel: Farbe auf 1/32 je Kanal gerundet wie material_library.emissive –
## genauso viele Materialien wie vorher die emissive()-Einträge, die Draw Calls bleiben gleich).
var _shopfront_cache := {}
## Das eine geteilte Material aller Klimakästen der Stadt, angelegt beim ersten Kasten (_hvac_material()).
var _hvac_mat: ShaderMaterial
## Neonfarbe der zuletzt gebauten (oder versiegelten) Tür – Akzent der Stahlplatte, aus dem Wurf, den die Tür ohnehin zieht
var _last_neon := Color(1.0, 0.55, 0.1)
## SealedDoorKit, einmal geladen (null = fehlt; _sealed_kit_tried merkt sich den Versuch)
static var _sealed_kit: Script = null
static var _sealed_kit_tried := false


func _init(ctx: BuildContext) -> void:
	_ctx = ctx
	ads = AdvertisingBuilder.new(ctx)


## Aussehensvariante eines Hauses: x Farbversatz (-1 kühl … +1 warm), y Helligkeit, z Versatz der
## Fensterspalten. Alle 1008 Häuser teilen sich zehn Fassadenmaterialien; ohne diesen Instanz-Parameter
## wiederholt sich das Fensterraster sichtbar. Deterministisch aus der Grundposition gewürfelt – niemals
## aus _ctx.rng, das würde die Zufallsfolge der ganzen Stadt verschieben.
static func facade_variation(at: Vector3) -> Vector4:
	return Vector4(_grain(at, 1.0) * 2.0 - 1.0, 0.86 + _grain(at, 2.0) * 0.30, _grain(at, 3.0), 0.0)


## Lichtsignatur der Fassade (shaders/facade.gdshader, Instanzparameter "signature"):
##   x lit    Anteil beleuchteter Fenster    y warm  Farbtemperatur der Zimmer
##   z band   Leuchtband statt Fensterraster w grime zusätzliche Verwitterung
## Ein Bautyp gibt sie vor – daran erkennt man ihn aus 100 m, lange bevor man die Form liest. Ein Haus OHNE
## Typ würfelt sie aus seiner Position: Sonst leuchtet jedes gewöhnliche Haus der Stadt exakt gleich.
## ACHTUNG: Das ist der 15. von 16 möglichen Instanzparametern des Shaders – es passt kein weiterer mehr dazu.
static func facade_signature(at: Vector3, spec: Dictionary) -> Vector4:
	if spec.is_empty():
		# Jedes zehnte gewöhnliche Haus bekommt das umlaufende Band: Läden und Büros gibt es überall, und
		# ein paar Bänder zwischen tausend Fensterrastern machen die Zeile unruhig genug.
		# NACHGEMESSEN: Mit lit 0.34-0.80 lag ein Drittel der gewöhnlichen Häuser unter 0,5, und der
		# Schmutz kam mit bis zu 0,7 ZUSÄTZLICH auf die 0,5 des Shaders – im Bild war die ganze Stadt
		# danach spürbar dunkler als vorher. Die Signatur soll Häuser unterscheidbar machen, nicht die
		# Grundhelligkeit senken: lit bleibt jetzt über 0,55, und der Schmutz bleibt ein Hauch.
		return Vector4(0.56 + _grain(at, 41.0) * 0.42, 0.2 + _grain(at, 42.0) * 0.7,
			1.0 if _grain(at, 43.0) < 0.1 else 0.0, _grain(at, 44.0) * 0.25)
	# Mit Typ: dessen Werte, leicht aus der Position verschoben. Ohne diesen Versatz leuchten zwei Kliniken
	# bis aufs Fenster gleich, und die Stadt sieht gestempelt aus.
	return Vector4(
		clampf(float(spec.get("lit", 0.6)) + (_grain(at, 45.0) - 0.5) * 0.12, 0.0, 1.0),
		clampf(float(spec.get("warm", 0.5)) + (_grain(at, 46.0) - 0.5) * 0.10, 0.0, 1.0),
		float(spec.get("band", 0)),
		clampf(float(spec.get("grime", 0.45)) * (0.7 + _grain(at, 47.0) * 0.6), 0.0, 1.0))


## Variante und Lichtsignatur auf das Fassaden-Mesh eines StaticBody3D schreiben (Kind 0, siehe
## MeshFactory.static_box). Die Vorgabe der Signatur entspricht der des Shaders.
static func vary_facade(body: StaticBody3D, look: Vector4, signature := Vector4(0.5, 0.5, 0.0, 0.0)) -> void:
	var mesh := body.get_child(0) as MeshInstance3D
	if mesh != null:
		mesh.set_instance_shader_parameter("variation", look)
		mesh.set_instance_shader_parameter("signature", signature)


static func _grain(at: Vector3, salt: float) -> float:
	var v := sin(at.x * 12.9898 + at.z * 78.233 + salt * 37.719) * 43758.5453
	return v - floor(v)


## Baut ein Gebäude als StaticBody3D unter parent (muss die Gehweg-Navigation sein).
##   base:         Mitte der Unterkante in Weltkoordinaten
##   size:         Breite (x), Höhe (y), Tiefe (z)
##   fronts:       Normalen der Seiten, die zu Straße/Gasse/Platz zeigen
##   street_level: false für Türme auf einem Sockel (kein Eingang/Schaufenster)
##   type_key:     Bautyp aus building_types.gd (leer = gewöhnliches Haus wie bisher). Er entscheidet,
##                 ob das Haus öffentlich ist und welche Nutzungen seine Etagen bekommen.
func build(parent: Node3D, building_name: String, base: Vector3, size: Vector3, fronts: Array,
		street_level := true, type_key := "") -> StaticBody3D:
	var rng := _ctx.rng
	var spec := BuildingTypes.spec(type_key)
	# Der Zug aus dem Stadt-RNG MUSS fallen, auch wenn ein Bautyp sein Ergebnis gleich wieder verwirft:
	# die ganze Stadt hängt an diesem einen RNG, ein ausgelassener Wurf verschöbe jedes Haus danach.
	var facade: ShaderMaterial = _ctx.pick_facade()
	var typed_facade := _typed_facade(type_key)
	if typed_facade != null:
		facade = typed_facade
	var body := MeshFactory.static_box(building_name, size, base + Vector3(0.0, size.y / 2.0, 0.0), facade, Config.LAYER_BUILDINGS)
	parent.add_child(body)
	_ctx.note_type(type_key, base)   # für Plakate "in der Nähe von …" (ad_posters.gd near_types) – schon für dieses Haus
	if type_key == LAB_TYPE:
		# Das Cyber Lab steht dort, wo die Stadt eine Klinik gewürfelt hatte (block_builder._build_solitaer). Für die Plakate
		# "in Labornähe" (ad_posters.gd near_types ["klinik", "ripperdoc"] – fremde Datei, kennt den neuen Typ nicht) zählt es
		# deshalb weiter als Klinik; kein Würfelzug.
		_ctx.note_type(LAB_FACADE_FROM, base)
	var look := facade_variation(base)
	var signature := facade_signature(base, spec)
	vary_facade(body, look, signature)

	# Hohe Gebäude bekommen manchmal einen schmaleren, zurückgesetzten Aufbau
	var total_height := size.y
	var roof_body: Node3D = body
	var roof_size := size
	# Freier Ring zwischen Aufbau und Dachkante – so viel Dach bliebe begehbar. Ohne Aufbau ist das ganze Dach frei.
	var deck_ring := INF
	var tier := Vector3.ZERO
	if size.y > 14.0 and rng.randf() < 0.45:
		# 0,5–0,75 je Achse machte aus einem 10-m-Turm oben einen 5-m-Stummel und verstärkte die
		# Schlankheit genau dort, wo sie am meisten auffällt. Die Stufe bleibt als Silhouette erhalten.
		tier = Vector3(size.x * rng.randf_range(0.68, 0.86), rng.randf_range(4.0, 10.0), size.z * rng.randf_range(0.68, 0.86))
		deck_ring = minf((size.x - tier.x) / 2.0, (size.z - tier.z) / 2.0)
	# Bekommt dieses Haus einen Aufzug bis aufs Dach? Dann bleibt sein Dach frei von Klimageräten – gemessen:
	# mit ihnen erreichte ein Agent nur 62 % der Punkte eines 6-m-Decks, ein 2 m breiter Kasten macht daraus
	# zwei Inseln. Der Ersatz steht auf dem begehbaren Dach selbst (rooftop.gd: Lüfterkästen in den Ecken).
	var open_deck := Rooftop.wants_access(base, size, deck_ring)
	var extra_doors: Array = []  # weitere begehbare Fronten großer Häuser (siehe MULTI_DOOR_FROM)
	if tier != Vector3.ZERO:
		var tier_facade: ShaderMaterial = _ctx.pick_facade()   # auch hier muss der Zug fallen, siehe oben
		if typed_facade != null:
			tier_facade = typed_facade
		var tier_body := MeshFactory.static_box(building_name + "_Tier", tier,
			Vector3(0.0, size.y / 2.0 + tier.y / 2.0, 0.0), tier_facade, Config.LAYER_BUILDINGS)
		body.add_child(tier_body)
		vary_facade(tier_body, look, signature)  # derselbe Aufbau gehört zum selben Haus
		_add_roof(body, size, false)
		_add_roof(tier_body, tier, true)
		if tier.y + size.y > 18.0:
			_add_antenna(tier_body, tier)
		total_height += tier.y
		roof_body = tier_body
		roof_size = tier
	else:
		# CYBER LAB (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“): keine gewürfelten Klimakästen und
		# kein Dachkram – sie stünden zufällig auf dem Deck, womöglich vor der Aufzugstür. Das Labor bekommt nach register()
		# eigene Dachaufbauten, die den Aufzug kennen (_add_lab_roof). Die Würfe der Klimakästen fallen trotzdem (keep_clear).
		_add_roof(body, size, true, open_deck or type_key == LAB_TYPE)
		if size.y > 11.0:
			_add_antenna(body, size, open_deck)

	_add_nav_carving(body, size, total_height)

	# Details nur auf Straßenseiten, die auch zur Kamera zeigen
	var detail_sides: Array[Vector3] = []
	for normal: Vector3 in fronts:
		if normal in VISIBLE_SIDES:
			detail_sides.append(normal)

	# Bekommt dieses Haus später durchgehende Balkonbänder (_add_balcony_bands), entfallen hier die einzeln
	# verteilten Balkone: Beide sitzen auf DENSELBEN Etagenhöhen, und die kleine Platte steckte komplett im
	# Band. Die Klimageräte bleiben – sie stehen dann auf dem Band, genau da, wo sie hingehören.
	var banded := type_key in BALCONY_BAND_TYPES
	for normal in detail_sides:
		_add_pipes(body, size, normal)
		if size.y > 7.0 and rng.randf() < 0.7:
			_add_balconies_and_ac(body, size, normal, street_level, banded)

	# Das Erdgeschoss wird begehbar gemacht, sobald feststeht, was auf dem Dach steht (siehe unten).
	var walkable := false
	var walkable_door := 0.0
	var walkable_public := false
	# Tür je Front (Schaufenster: Mitte) – der Detailpass hält Poller und Schilder vom Türweg fern. "shop": an dieser Front
	# liegt der Lachenstreifen eines Schaufensters, "neon": die Farbe von Tür bzw. Auslage (tower_dressing._canopy_lit legt
	# seine Lichtlache nur ohne Schaufenster und in der Türfarbe). Beides steht schon fest – kein neuer Wurf.
	var door_spots: Array = []
	# KELLER schon VOR den Türen: zieht nichts aus dem Stadt-RNG (eigener Hash-Würfel), und die Tresor-Automatik der
	# VERSIEGELTEN FRONTEN braucht die Zahl. Begehbar wird das Haus nach derselben Formel wie unten (walkable).
	var could_walk := street_level and not fronts.is_empty() and size.y >= Config.FLOOR_HEIGHT + 0.3 \
		and MeshFactory.side_half_length(size, fronts[0]) * 2.0 >= Config.DOOR_WIDTH + 1.4 \
		and MeshFactory.facade_half_extent(size, fronts[0]) * 2.0 >= 2.5
	var basements := UndergroundPlan.basement_levels(type_key, base, size, Districts.at_position(base)) if could_walk else 0
	var sealed: Array = []
	if street_level:
		var door_offset := 0.0
		# Schaufenster heißt Laden, schlichte Tür heißt Wohnhaus – daran hängt, ob man hier hinein darf
		var public := false
		for i in fronts.size():
			var normal: Vector3 = fronts[i]
			var offset := 0.0  # Schaufenster: Tür in der Mitte
			var shop := rng.randf() < 0.55
			# Der Bautyp entscheidet, ob es eine Auslage gibt: Eine Datenfestung hat keine, ein Kaufhaus
			# besteht daraus. Der Wurf oben bleibt trotzdem stehen, und beide Zweige ziehen GENAU DREI
			# Zahlen aus dem Stadt-RNG – die Zufallsfolge verschiebt sich also nicht.
			shop = bool(spec.get("shopfront", shop))
			if i == 0:
				# VERSIEGELTE FRONTEN: erst hier – die Tresor-Automatik nimmt nie einen öffentlichen Laden, und ob die Haupttür
				# einer ist, sagt erst der Wurf oben (wie public unten). Kein Zug aus dem Stadt-RNG; die Datei gilt immer.
				sealed = _sealed_fronts(UndergroundPlan.sealed_for(base, size, type_key, basements, could_walk,
					bool(spec.get("public", shop))), fronts)
			# VERSIEGELT: dieselben Würfe, aber weder Tür noch Schaufenster – die Stahlplatte sitzt, wo die Tür säße
			var closed := sealed.has(normal)
			if shop:
				_add_shopfront(body, size, normal, closed)
			else:
				# Cyber Lab: Haupttür MITTIG unter Vordach und Leuchtschrift (_add_type_features) – der Wurf fällt trotzdem
				offset = _add_entrance(body, size, normal, i == 0 and type_key == LAB_TYPE, closed)
			if closed:
				_add_sealed_door(body, size, normal, offset, _last_neon)
			door_spots.append({"normal": normal, "offset": offset, "shop": shop and not closed, "neon": _last_neon})
			if i > 0 and minf(size.x, size.z) >= MULTI_DOOR_FROM:
				extra_doors.append({"normal": normal, "offset": offset})
			if i == 0:
				door_offset = offset
				# Bei einem Bautyp entscheidet der Typ, ob man hinein darf – ein Kaufhaus ist immer
				# öffentlich, ein Datenspeicher nie. Der Würfel oben bleibt trotzdem stehen.
				public = bool(spec.get("public", shop))
		# Tür an der ersten Straßenseite – begehbar ist das Haus nur, wenn die Tür samt Wandstücken hineinpasst
		var half_side := MeshFactory.side_half_length(size, fronts[0])
		if size.y >= Config.FLOOR_HEIGHT + 0.3 and half_side * 2.0 >= Config.DOOR_WIDTH + 1.4 \
				and MeshFactory.facade_half_extent(size, fronts[0]) * 2.0 >= 2.5:
			walkable = true
			walkable_door = clampf(door_offset, -(half_side - Config.DOOR_WIDTH / 2.0 - Config.WALL_THICKNESS),
				half_side - Config.DOOR_WIDTH / 2.0 - Config.WALL_THICKNESS)
			walkable_public = public

	# Dach-Werbetafeln sieht man von oben immer
	var billboard := minf(roof_size.x, roof_size.z) >= 5.5 and roof_size.y > 5.0 and rng.randf() < 0.3
	if billboard and type_key == LAB_TYPE:
		# Das CYBER LAB trägt keine Holotafel des Stadtaufbaus: Sie nähme ihm Attika und Leuchtkante (roof_free), und die
		# CYBER-LAB-Schrift stünde vor der Tafel auf der Dachplatte (Integration 2026-10-13). Der Wurf oben fällt trotzdem; die
		# Züge der Tafel selbst entfallen nur im eigenen Würfel dieses Hauses bzw. Blocks (Salz je Block, freie Häuser je seed).
		# Die laufende Reklamenummer zählt weiter, als stünde die Tafel – die Stadtteil-Dimmung aller späteren Häuser bleibt.
		billboard = false
		_ad_serial += 1
	if billboard:
		_ad(roof_body, base, func() -> void: ads.rooftop_billboard(roof_body, roof_size))

	# Was dieses Haus zu einem Kaufhaus, einer Klinik oder einem Stripclub macht. Hier fällt KEIN Wurf aus
	# dem Stadt-RNG mehr – alles hängt am Typ und an _grain(Position).
	# Das Dach bleibt frei, wenn dort oben ein begehbares Deck entsteht oder schon eine Tafel steht.
	var roof_signed := false   # der Typ hat eine eigene Dachtafel gebaut (_add_roof_sign)
	if type_key != "":
		roof_signed = _add_type_features(body, size, base, type_key, spec, detail_sides, street_level,
			roof_body, roof_size, not open_deck and not billboard, door_spots[0] if not door_spots.is_empty() else {})

	# FUTURISTISCHER DETAILPASS für Hochhäuser (tower_dressing.gd): Krone, Masten, Bänder, Spines, Decks,
	# Röhre, Ringe, Sockel – drei bis fünf Bausteine je Turm in sieben Stilen. Zieht KEINE Zahl aus dem
	# Stadt-RNG (eigener Würfel aus der Position) und legt weder Licht noch Kollision an; ein offenes
	# Deck bleibt frei (siehe dort, Regel 3). Steht VOR register(): Nichts hier ändert Tür oder Navigation.
	if size.y >= TowerDressing.MIN_HEIGHT:
		var site := TowerDressing.Site.new()
		site.body = body
		site.size = size
		site.at = base
		site.materials = _ctx.materials
		site.lights = _ctx.lights
		site.type_key = type_key
		site.spec = spec
		site.sides = detail_sides
		site.street_level = street_level
		site.doors = door_spots
		site.roof_body = roof_body
		site.roof_size = roof_size
		site.has_tier = tier != Vector3.ZERO
		site.open_deck = open_deck
		site.roof_busy = billboard or roof_signed
		site.flavour = _ctx.height_scale()
		TowerDressing.dress(site)

	# Jetzt erst registrieren: Ob das Dach begehbar wird, hängt auch daran, ob dort oben eine Werbetafel steht.
	# Sie ist bis zu 9 m breit, hängt 1,2 m über der Platte und teilt das Deck damit in zwei Inseln – unter ihr
	# geht niemand hindurch, und über sie hinweg führt kein Weg. Solche Häuser behalten ihre Tafel und
	# bekommen kein Dach; welche es sind, würfelt derselbe Stadt-RNG wie bisher (die Reihenfolge ist unverändert).
	if walkable:
		# Dach: frei geplant (open_deck) ODER – seit 2026-09-27 für JEDES Haus, das es trägt – schlank über den
		# stehenden Aufbauten. Nie unter einer Werbe- oder Typtafel (teilt das Deck in Inseln) – AUSSER beim CYBER LAB
		# (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“): Seine Tafel ist die Leuchtschrift AUF der
		# Attika, also auf der Dachkante und nicht auf dem Deck, und beide bleiben beim schlanken Dach stehen
		# (Rooftop.KEEP_META, building_interiors._clear_lift_house).
		var roof_access := not billboard and (open_deck or (Rooftop.can_access(size, deck_ring) \
			and (not roof_signed or type_key == LAB_TYPE)))
		# KELLER: Die Zahl kommt aus UndergroundPlan (Vorgabe der Mission, sonst eigener Würfel mit Salz 9907 aus der
		# Grundrissmitte, Hang-Regel) – oben vor den Türen geholt (basements). Zieht NICHTS aus _ctx.rng – die Würfelfolge der
		# Stadt bleibt bitgleich, Keller kommen nur dazu. register() klemmt weiter (Wahrzeichen, Cyber Lab, kein Aufzug -> 0).
		# VERSIEGELT: die Normalen der zugemachten Fronten (explizit, nie Vector3.ZERO) – nur dann der zusätzliche Parameter.
		if sealed.is_empty():
			_ctx.interiors.register(body, size, fronts[0], walkable_door, walkable_public,
				roof_access, type_key, extra_doors, open_deck, {}, basements)
		else:
			_ctx.interiors.register(body, size, fronts[0], walkable_door, walkable_public,
				roof_access, type_key, extra_doors, open_deck, {}, basements, sealed)
	# CYBER LAB: Dachaufbauten erst JETZT – der Aufzug steht fest (register -> _choose_lift), und Rückkühler, Abluftkamine
	# und Mast halten Aufzugshaus, Ausstieg und Deckmitte frei (_add_lab_roof). Kein Würfelzug.
	if type_key == LAB_TYPE:
		var lab_entry: Object = null
		if walkable and _ctx.interiors.has_method("entry_of_collider"):
			lab_entry = _ctx.interiors.entry_of_collider(body)
		_add_lab_roof(body, size, base, lab_entry)

	if detail_sides.is_empty():
		_finish(body, base)
		return body

	var front: Vector3 = _ctx.pick(detail_sides)
	if size.y > 8.0 and rng.randf() < 0.3:
		_add_fire_escape(body, size, front)

	# Werbung und Schilder – im Rotlichtviertel hängt fast überall etwas (ad_boost hebt die Chancen Richtung 1)
	var boost: float = _ctx.ad_boost()
	for normal in detail_sides:
		if rng.randf() < lerpf(0.75, 1.0, boost):
			_ad(body, base, func() -> void: ads.text_sign(body, size, normal))
		if rng.randf() < lerpf(0.55, 1.0, boost):
			_ad(body, base, func() -> void: ads.blade_sign(body, size, normal))
	if rng.randf() < lerpf(0.55, 1.0, boost):
		var strip_side: Vector3 = _ctx.pick(detail_sides)
		_ad(body, base, func() -> void: ads.neon_strip(body, size, strip_side))
	if size.y > 9.0 and rng.randf() < lerpf(0.55, 0.95, boost):
		_ad(body, base, func() -> void: ads.facade_screen(body, size, front))
	if size.y > 12.0 and rng.randf() < lerpf(0.4, 0.8, boost):
		_ad(body, base, func() -> void: ads.ticker_band(body, size, detail_sides))
	_finish(body, base)
	# TÄNZERIN VOR DEM ROTLICHT-SCHILD (Pleasure District): erst NACH _finish – was clear_mega_front geräumt hat, ist dann kein
	# Kind mehr. Nur gewöhnliche Häuser (Strip Clubs haben Tafel und eigene Tänzerin). Kein Wurf, siehe _add_sign_dancer.
	if type_key == "" and street_level:
		_add_sign_dancer(body, size, base, door_spots)
	return body


## Reklame bauen WIE IMMER (alle Würfe des Stadt-RNG fallen unverändert) und sie danach je nach Stadtteil verwerfen oder
## dimmen: In ärmeren Viertel hängt weniger Neon, und was bleibt, leuchtet schwächer und flackert teils
## (district_lighting.gd, Profil "neon"). Die Entscheidung kommt aus einem Ortshash, nie aus dem Stadt-RNG.
func _ad(parent: Node3D, at: Vector3, build: Callable) -> void:
	var first := parent.get_child_count()
	build.call()
	_ad_serial += 1
	DistrictLighting.dim_new(parent, first, at, _ad_serial, _ctx.materials, _ctx.lights)


## Erst am Ende steht alles an der Fassade: Was durch eine Werbetafel steckt (Riesenwand, Fassaden-Bildschirm,
## Club-Tafel; Klimageräte, Balkone, Neonstreifen …), wird geräumt – am eigenen Haus und zwischen diesem Haus und den schon gebauten
## Nachbarn (Ausleger, die über die Hausgrenze ragen). Kein Würfelzug. Danach kennt das Raster das Haus.
func _finish(body: StaticBody3D, base: Vector3) -> void:
	_clear_shop_sign_clash(body)
	ads.clear_mega_front(body)
	var near: Array[Node3D] = _ctx.bodies_near(base)
	ads.clear_mega_neighbours(body, near)
	if Config.tower_canopy_on():
		TowerDressing.prune_alley_canopies(body, near)
	if Config.mega_pool_on():
		ads.trim_mega_pools(body, near)
	_ctx.note_body(body, base)


## Grundriss aus dem NavMesh ausstanzen -> weder Dach noch Innenraum sind begehbar.
func _add_nav_carving(body: Node3D, size: Vector3, total_height: float) -> void:
	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	obstacle.avoidance_enabled = false
	obstacle.height = total_height + 1.0  # bis über das (höchste) Dach, sonst bleiben Dachflächen stehen
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	obstacle.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)])
	obstacle.position = Vector3(0.0, -size.y / 2.0, 0.0)
	body.add_child(obstacle)


## Dachkante (deckt die Fenstertextur oben ab) + optional Klimakästen (shaders/hvac_box.gdshader: Lamellen,
## drehender Lüfter, Statuspunkt – ein geteiltes Material, siehe _hvac_material()). Die Maße der Platte stehen in
## rooftop.gd: Ihre Oberkante ist der Fußboden eines begehbaren Dachs, und Optik, Kollision und Navigation
## müssen sich auf dieselbe Zahl verlassen können.
## keep_clear: Das Dach wird begehbar – die Klimageräte entfallen, ihre Würfelwürfe aber NICHT: Die ganze
## Stadt hängt an einem RNG, ein ausgelassener Wurf verschöbe jedes Haus danach.
func _add_roof(body: Node3D, size: Vector3, with_units: bool, keep_clear := false) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var top := size.y / 2.0
	var plate := Vector3(size.x + 2.0 * Rooftop.PLATE_OVERHANG, Rooftop.PLATE_THICKNESS, size.z + 2.0 * Rooftop.PLATE_OVERHANG)
	body.add_child(MeshFactory.instance(MeshFactory.box(plate), mats.roof, Vector3(0.0, top + Rooftop.PLATE_RISE, 0.0)))
	if not with_units or minf(size.x, size.z) < 5.0:
		return  # kleine Gebäude (Kioske, schmale Reihenhäuser) ohne Dachaufbauten

	for i in rng.randi_range(1, 3):
		var unit := Vector3(rng.randf_range(0.8, 2.0), rng.randf_range(0.4, 1.4), rng.randf_range(0.8, 2.0))
		var unit_pos := Vector3(
			rng.randf_range(-size.x / 3.0, size.x / 3.0),
			top + Rooftop.DECK_HEIGHT + unit.y / 2.0,
			rng.randf_range(-size.z / 3.0, size.z / 3.0)
		)
		if keep_clear:
			continue
		body.add_child(MeshFactory.instance(MeshFactory.box(unit), _hvac_material(), unit_pos))
	if Config.ROOF_CLUTTER and not keep_clear:
		_add_roof_clutter(body, size, top)


## Dachaufbauten, die man bei 50 Grad Kameraneigung dauernd sieht: Wassertank auf dem Gestell,
## Lüfterhauben, Satellitenschüssel und auf hohen Häusern ein Banner, das im Wind schwingt.
## ACHTUNG: Hier darf _ctx.rng NICHT angefasst werden. Ein einziger zusätzlicher Wurf verschiebt die
## Zufallsfolge und damit JEDES danach gebaute Haus der Stadt. Alles kommt aus _grain(Position, Salz).
## Formen und Materialien stammen aus den geteilten Caches, gleiche Teile werden also zusammengefasst.
func _add_roof_clutter(body: Node3D, size: Vector3, top: float) -> void:
	var mats := _ctx.materials
	var at := body.global_position
	var deck := top + Rooftop.DECK_HEIGHT
	var reach := Vector2(size.x * 0.32, size.z * 0.32)

	# Wassertank auf einem Gestell
	if _grain(at, 11.0) < 0.45:
		var spot := Vector3(-reach.x * (0.4 + _grain(at, 12.0) * 0.6), 0.0, reach.y * (0.4 + _grain(at, 13.0) * 0.6))
		body.add_child(MeshFactory.instance(MeshFactory.box(Vector3(1.4, 0.7, 1.4)), mats.metal,
			spot + Vector3(0.0, deck + 0.35, 0.0)))
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.72, 1.5),
			mats.make(Color(0.26, 0.23, 0.21), 0.85, 0.1), spot + Vector3(0.0, deck + 1.45, 0.0)))

	# Lüfterhauben
	for i in 1 + int(_grain(at, 14.0) * 2.4):
		var vent := Vector3((_grain(at, 20.0 + float(i)) * 2.0 - 1.0) * reach.x, deck + 0.25,
			(_grain(at, 30.0 + float(i)) * 2.0 - 1.0) * reach.y)
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.26, 0.5), mats.metal, vent))

	# Satellitenschüssel auf kurzem Mast
	if _grain(at, 15.0) < 0.35:
		var mast := Vector3(reach.x * 0.7, 0.0, -reach.y * 0.7)
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.06, 0.9), mats.metal,
			mast + Vector3(0.0, deck + 0.45, 0.0)))
		var dish := MeshFactory.instance(MeshFactory.cylinder(0.5, 0.08),
			mats.make(Color(0.58, 0.58, 0.61), 0.6, 0.2), mast + Vector3(0.0, deck + 1.0, 0.0))
		dish.rotation = Vector3(deg_to_rad(-55.0), _grain(at, 16.0) * TAU, 0.0)
		body.add_child(dish)

	# Banner an einem Querarm, hängt und schwingt im Wind (nur auf hohen Häusern)
	if size.y > 18.0 and _grain(at, 17.0) < 0.32:
		var post := Vector3(-reach.x * 0.85, 0.0, -reach.y * 0.85)
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.05, 3.0), mats.metal,
			post + Vector3(0.0, deck + 1.5, 0.0)))
		var tint: Color = Config.NEON_COLORS[int(_grain(at, 18.0) * float(Config.NEON_COLORS.size())) % Config.NEON_COLORS.size()]
		# Pivot +0,8 ist die Oberkante des Tuchs: oben hängt es fest, unten schwingt es aus
		body.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.05, 1.6, 1.1)),
			mats.wind(tint.darkened(0.3), 0.8, 0.13, true), post + Vector3(0.0, deck + 2.2, 0.55), false))


## Antenne mit rot blinkendem Warnlicht.
## centered: Das Dach wird begehbar – der Mast rückt zur Deckmitte, weit weg vom Aufzugshaus an der Brüstung
## (sonst stünde er mitunter mitten darin). Die Würfelwürfe bleiben dieselben, nur ihr Ergebnis wird gestaucht:
## Ein ausgelassener Wurf verschöbe jedes Haus, das danach gebaut wird.
func _add_antenna(body: Node3D, size: Vector3, centered := false) -> void:
	var rng := _ctx.rng
	var red := Color(1.0, 0.1, 0.1)
	var pull := 0.4 if centered else 1.0
	var mast_pos := Vector3(
		rng.randf_range(-size.x / 3.0, size.x / 3.0) * pull, size.y / 2.0 + 1.75,
		rng.randf_range(-size.z / 3.0, size.z / 3.0) * pull)
	body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.05, 3.0), _ctx.materials.metal, mast_pos))

	var beacon_pos := mast_pos + Vector3(0.0, 1.6, 0.0)
	var beacon := MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), _ctx.materials.emissive(red, 8.0), beacon_pos, false)
	body.add_child(beacon)
	var beacon_light := MeshFactory.omni_light(red, 2.0, 5.0, beacon_pos)
	body.add_child(beacon_light)
	_ctx.lights.add_blink(beacon, beacon_light, rng.randf() * 2.0)


## Senkrechte Rohre an einer Fassade.
func _add_pipes(body: Node3D, size: Vector3, normal: Vector3) -> void:
	var rng := _ctx.rng
	var tangent := normal.cross(Vector3.UP)
	var half_side := MeshFactory.side_half_length(size, normal)
	for i in rng.randi_range(0, 2):
		var pipe_pos := normal * (MeshFactory.facade_half_extent(size, normal) + 0.12) \
			+ tangent * rng.randf_range(-half_side + 0.3, half_side - 0.3)
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.1, size.y), _ctx.materials.metal, pipe_pos))


## Balkone (Platte + Geländer) und Klimaanlagen, stockwerksweise zufällig verteilt.
## banded: Dieses Haus bekommt durchgehende Balkonbänder (Wohnsilo) – der Einzelbalkon entfällt, weil er
## auf derselben Etagenhöhe im Band steckte. Sein WÜRFELWURF fällt trotzdem weiter, nur sein Ergebnis wird
## verworfen: Die ganze Stadt hängt an einem RNG, ein ausgelassener Wurf verschöbe jedes Haus danach.
## Das `continue` steht deshalb INNERHALB des Balkonzweigs – der elif-Wurf darf hier so wenig fallen wie
## bisher, wenn ein Balkon gebaut wurde.
func _add_balconies_and_ac(body: Node3D, size: Vector3, normal: Vector3, street_level: bool,
		banded := false) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	var bottom := -size.y / 2.0
	# Über dem Erdgeschoss (Schaufenster) erst ab dem 2. Stock
	var first_floor := 1 if street_level else 0
	for f in range(first_floor + 1, int(size.y / Config.FLOOR_HEIGHT)):
		var y := bottom + f * Config.FLOOR_HEIGHT
		var t := rng.randf_range(-half_side + 1.2, half_side - 1.2)
		if rng.randf() < 0.35:
			if banded:
				continue   # Band statt Einzelbalkon – der Wurf ist gefallen, nur sein Ergebnis entfällt
			# Balkon
			var slab_pos := normal * (half_ext + 0.45) + tangent * t + Vector3(0.0, y, 0.0)
			var slab := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.9, 0.12, 0.9, normal)), mats.roof, slab_pos)
			body.add_child(slab)
			# Die Geländer hängen an der Platte: Räumt advertising_builder.clear_mega_front sie vor einer Werbetafel
			# ganz weg, gehen sie mit (Meta "mega_source") – sonst blieben Geländerreste in der Luft.
			var rail_pos := normal * (half_ext + 0.88) + tangent * t + Vector3(0.0, y + 0.5, 0.0)
			var rail := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.9, 0.9, 0.05, normal)), mats.metal, rail_pos)
			rail.set_meta("mega_source", slab)
			body.add_child(rail)
			for side: float in [-0.925, 0.925]:
				var side_rail := normal * (half_ext + 0.45) + tangent * (t + side) + Vector3(0.0, y + 0.5, 0.0)
				var side_part := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.05, 0.9, 0.9, normal)), mats.metal, side_rail)
				side_part.set_meta("mega_source", slab)
				body.add_child(side_part)
		elif rng.randf() < 0.45:
			# Klimaanlage mit Lüftungsgitter
			var ac_pos := normal * (half_ext + 0.28) + tangent * t + Vector3(0.0, y + 1.1, 0.0)
			var ac := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.8, 0.55, 0.55, normal)), mats.metal, ac_pos)
			body.add_child(ac)
			var grill_pos := normal * (half_ext + 0.57) + tangent * t + Vector3(0.0, y + 1.1, 0.0)
			var grill := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.6, 0.35, 0.04, normal)), mats.roof, grill_pos)
			grill.set_meta("mega_source", ac)   # Gitter geht mit dem Kasten (clear_mega_front) …
			body.add_child(grill)
			ac.set_meta("mega_source", grill)   # … und der Kasten mit dem Gitter: kein Kasten-Rest ohne Gitter


## Schaufensterzone über fast die ganze Breite: Schaufensterglas mit Sprossen, Sockelband, Lichtleiste und
## parallaktischer Regalware (shaders/shopfront_glass.gdshader, siehe _shopfront_material()), Sturz, Leuchtkante,
## manchmal eine Reihe roter Papierlaternen. Die Scheibe wirft keinen Schatten und bleibt deshalb beim Strich-/
## Röntgen-Tausch der Innenräume außen vor; ausgeblendet wird sie über GeometryInstance3D.transparency.
## dry (VERSIEGELTE Front): alle drei Würfe fallen (Neon, Laternen, Licht), gebaut wird nichts.
func _add_shopfront(body: Node3D, size: Vector3, normal: Vector3, dry := false) -> void:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var width := MeshFactory.side_half_length(size, normal) * 2.0 - 0.8
	var bottom := -size.y / 2.0
	var neon := _ctx.pick_neon()
	_last_neon = neon
	if dry:
		_ctx.rng.randf()   # Laternen
		_ctx.rng.randf()   # Licht
		return
	var glass_color := neon.lerp(Color(1.0, 0.9, 0.75), 0.55)

	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 2.2, 0.08, normal)),
		_shopfront_material(glass_color), normal * (half_ext + 0.04) + Vector3(0.0, bottom + 1.3, 0.0), false))
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width + 0.3, 0.3, 0.25, normal)),
		mats.roof, normal * (half_ext + 0.12) + Vector3(0.0, bottom + 2.55, 0.0)))
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.05, 0.05, normal)),
		mats.emissive(neon, 3.0), normal * (half_ext + 0.25) + Vector3(0.0, bottom + 2.38, 0.0), false))
	if Config.LIGHT_POOLS:
		# Schaufensterlicht fällt als Streifen auf den Gehweg
		body.add_child(MeshFactory.light_pool(mats.light_pool(glass_color), normal * half_ext, normal, bottom, 2.2, width + 1.0))

	if _ctx.rng.randf() < 0.4:
		_add_lanterns(body, normal * (half_ext + 0.45) + Vector3(0.0, bottom + 2.1, 0.0), tangent, width)

	if _ctx.rng.randf() < 0.4:
		body.add_child(MeshFactory.omni_light(glass_color, 1.2, 5.0, normal * (half_ext + 1.2) + Vector3(0.0, bottom + 2.0, 0.0)))


## Schaufensterglas (shaders/shopfront_glass.gdshader): EIN ShaderMaterial je Glasfarbe, die Farbe wie in
## material_library.emissive auf 1/32 je Kanal gerundet – so viele Materialien wie vorher die emissive()-Einträge
## (pick_neon liefert je Viertel 3–5 Töne, stadtweit etwa ein Dutzend). Private Materialien des Builders: nie ein
## Cache-Material der Bibliothek anfassen. KEIN Zug aus dem Stadt-RNG – Sprossenlage, Ware, Flackern und Rinnsale
## holt sich der Shader aus der Weltposition der Scheibe.
## NÄSSE: Gibt es MaterialLibrary.register_weather (Paket roof-plates), bekommt jedes neue Material die
## Regen-Uniforms wetness/rain_ripples von weather.gd nachgezogen; ohne die Registry bleibt wetness auf 0 und die
## Rinnsale im Shader schlafen (kein Rückschritt). Der Aufruf geht über call(), damit die Datei auch ohne die
## Methode parst. NIEMALS an mats.facades anhängen: pick_facade() würfelt daraus per Index aus dem Stadt-RNG.
func _shopfront_material(glass_color: Color) -> ShaderMaterial:
	var key := "%d|%d|%d" % [roundi(glass_color.r * 32.0), roundi(glass_color.g * 32.0), roundi(glass_color.b * 32.0)]
	var mat: ShaderMaterial = _shopfront_cache.get(key)
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = SHOPFRONT_SHADER
		mat.set_shader_parameter("glass_color", glass_color)
		var mats := _ctx.materials
		if mats.has_method("register_weather"):
			mats.call("register_weather", mat)
		_shopfront_cache[key] = mat
	return mat


## Klimakästen (shaders/hvac_box.gdshader): EIN geteiltes ShaderMaterial für alle Kästen der Stadt, angelegt beim
## ersten Kasten. Keine Uniforms je Kasten – Lüftertempo, Blinkmuster und Körnung kommen im Shader aus
## MODEL_MATRIX[3]. mats.metal bleibt unberührt: Masten, Geländer, Rohre und Tanks teilen es sich weiter.
func _hvac_material() -> ShaderMaterial:
	if _hvac_mat == null:
		_hvac_mat = ShaderMaterial.new()
		_hvac_mat.shader = HVAC_SHADER
	return _hvac_mat


## Rote Papierlaternen (Chōchin) in einer Reihe unter dem Sturz.
func _add_lanterns(body: Node3D, center: Vector3, tangent: Vector3, width: float) -> void:
	var mats := _ctx.materials
	var lantern_mat := mats.emissive(Color(1.0, 0.22, 0.12), 2.5)
	var cap_mat := mats.make(Color(0.06, 0.05, 0.05), 0.8, 0.0)
	var count := clampi(int(width / 1.4), 2, 6)
	for i in count:
		var t := (float(i) + 0.5) / count * width - width / 2.0
		var pos := center + tangent * t
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.2, 0.5), lantern_mat, pos, false))
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.14, 0.06), cap_mat, pos + Vector3(0.0, 0.28, 0.0)))
		body.add_child(MeshFactory.instance(MeshFactory.cylinder(0.14, 0.06), cap_mat, pos - Vector3(0.0, 0.28, 0.0)))


## Eingang im Erdgeschoss: Tür, leuchtender Rahmen, schräge Markise mit Licht.
## Liefert die Position der Tür entlang der Fassade. centered: Tür in der Fassadenmitte (Haupttür des Cyber Labs unter
## Vordach und Leuchtschrift) – der Wurf für die Lage fällt trotzdem, sein Ergebnis wird verworfen (Zufallsfolge).
## dry (VERSIEGELTE Front): alle drei Würfe fallen (Lage, Neon, Licht), gebaut wird nichts – die Lage gilt für die Platte.
func _add_entrance(body: Node3D, size: Vector3, normal: Vector3, centered := false, dry := false) -> float:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	var bottom := -size.y / 2.0
	var t := _ctx.rng.randf_range(-maxf(0.0, half_side - 1.8), maxf(0.0, half_side - 1.8))
	if centered:
		t = 0.0
	var neon := _ctx.pick_neon()
	_last_neon = neon
	if dry:
		_ctx.rng.randf()   # Licht
		return t

	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.7, 2.6, 0.06, normal)), mats.emissive(neon, 1.5),
		normal * (half_ext + 0.03) + tangent * t + Vector3(0.0, bottom + 1.3, 0.0), false))
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.4, 2.4, 0.1, normal)), mats.roof,
		normal * (half_ext + 0.06) + tangent * t + Vector3(0.0, bottom + 1.2, 0.0)))

	# Markise: Außenkante 15° nach unten geneigt. Drehung um die Wandachse (tangent = normal × UP);
	# ein negativer Winkel senkt die Kante auf der Normalen-Seite – für alle vier Hausseiten gleich.
	var awning := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.6, 0.08, 1.3, normal)), mats.make(neon.darkened(0.5), 0.8, 0.0),
		normal * (half_ext + 0.6) + tangent * t + Vector3(0.0, bottom + 2.85, 0.0))
	awning.rotation = tangent * deg_to_rad(-15.0)
	body.add_child(awning)
	if Config.LIGHT_POOLS:
		body.add_child(MeshFactory.light_pool(mats.light_pool(neon), normal * half_ext + tangent * t, normal, bottom, 2.0))

	if _ctx.rng.randf() < 0.4:
		body.add_child(MeshFactory.omni_light(neon, 1.5, 4.5, normal * (half_ext + 0.6) + tangent * t + Vector3(0.0, bottom + 2.4, 0.0)))
	return t


## VERSIEGELTE FRONTEN dieses Hauses aus der Antwort von UndergroundPlan.sealed_for: [Vector3.ZERO] = alle Fronten, sonst die
## Fronten, deren Normale darin steht. Ergebnis: Normalen GENAU wie in fronts (has() vergleicht exakt).
static func _sealed_fronts(raw: Array, fronts: Array) -> Array:
	var out: Array = []
	if raw.is_empty():
		return out
	var all := raw.has(Vector3.ZERO)
	for normal: Vector3 in fronts:
		if out.has(normal):
			continue
		if all:
			out.append(normal)
			continue
		for n: Variant in raw:
			if n is Vector3 and (n as Vector3).is_equal_approx(normal):
				out.append(normal)
				break
	return out


## Stahlplatte statt Tür an einer versiegelten Front (Kopf): SealedDoorKit (RENDER), sonst _sealed_fallback. offset = Lage der
## Tür entlang der Fassade (Schaufenster: Mitte). Kein Licht, kein Würfelzug, kein Türschild (das baut der Kern ohnehin nicht).
func _add_sealed_door(body: Node3D, size: Vector3, normal: Vector3, offset: float, accent: Color) -> void:
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	var t := clampf(offset, -maxf(0.0, half_side - SEALED_WIDTH / 2.0), maxf(0.0, half_side - SEALED_WIDTH / 2.0))
	var plate: Node3D = null
	var kit := _sealed_kit_script()
	if kit != null:
		var made: Variant = kit.call("build", _ctx.materials, SEALED_WIDTH, SEALED_HEIGHT, accent)
		if made is Node3D:
			plate = made
	if plate == null:
		plate = _sealed_fallback(accent)
	# eindeutiger Name je Front (zwei Kinder gleichen Namens bekämen sonst einen unlesbaren "@…"-Namen)
	plate.name = "SealedDoor" + ("PX" if normal.x > 0.5 else "NX" if normal.x < -0.5 else "PZ" if normal.z > 0.5 else "NZ")
	plate.set_meta("sealed_front", normal)   # Fassadennormale (das Kit legt "sealed_door" = {width, height} selbst an)
	plate.position = normal * half_ext + tangent * t + Vector3(0.0, -size.y / 2.0, 0.0)
	plate.rotation.y = atan2(normal.x, normal.z)   # lokales +Z zeigt nach draußen – wie die Türplakette des Kerns
	body.add_child(plate)


## SealedDoorKit laden, einmal je Lauf (fehlt die Datei oder ihre build-Funktion: null)
static func _sealed_kit_script() -> Script:
	if _sealed_kit_tried:
		return _sealed_kit
	_sealed_kit_tried = true
	if not ResourceLoader.exists(SEALED_KIT_PATH):
		return null
	var script := load(SEALED_KIT_PATH) as Script
	if script == null:
		return null
	for method: Dictionary in script.get_script_method_list():
		if str(method.get("name", "")) == "build":
			_sealed_kit = script
			break
	return _sealed_kit


## Schlichte Platte, falls SealedDoorKit fehlt: dunkler Stahl über der Öffnung, ein Warnstreifen in der Akzentfarbe. Lokal wie
## das Kit (Ursprung unten Mitte, +Z nach draußen). Geteilte Materialien und Meshes aus den Caches.
func _sealed_fallback(accent: Color) -> Node3D:
	var mats := _ctx.materials
	var root := Node3D.new()
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(SEALED_WIDTH, SEALED_HEIGHT, 0.14)),
		mats.make(Color(0.13, 0.13, 0.14), 0.55, 0.7), Vector3(0.0, SEALED_HEIGHT / 2.0, 0.07)))
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(SEALED_WIDTH - 0.2, 0.08, 0.04)),
		mats.emissive(accent, 1.2), Vector3(0.0, SEALED_HEIGHT - 0.3, 0.16), false))
	return root


## Feuerleiter: Plattform + Geländer pro Stockwerk, Leitern dazwischen.
func _add_fire_escape(body: Node3D, size: Vector3, normal: Vector3) -> void:
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	var bottom := -size.y / 2.0
	var t := _ctx.rng.randf_range(-maxf(0.0, half_side - 1.5), maxf(0.0, half_side - 1.5))
	var mat := _ctx.materials.make(Color(0.12, 0.1, 0.1), 0.6, 0.6)
	for f in range(2, int(size.y / Config.FLOOR_HEIGHT)):
		var base := tangent * t + Vector3(0.0, bottom + f * Config.FLOOR_HEIGHT, 0.0)
		# Geländer und Leiter hängen am Podest ihrer Etage (Meta "mega_source"): Räumt clear_mega_front das Podest
		# vor einer Werbetafel ganz weg, gehen sie mit.
		var landing := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.2, 0.06, 0.9, normal)), mat, base + normal * (half_ext + 0.45))
		body.add_child(landing)
		var guard := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.2, 0.9, 0.04, normal)), mat, base + normal * (half_ext + 0.9) + Vector3(0.0, 0.45, 0.0))
		guard.set_meta("mega_source", landing)
		body.add_child(guard)
		# Leiter zum nächsten Stockwerk (abwechselnd links/rechts)
		var side := 0.8 if f % 2 == 0 else -0.8
		for rail: float in [-0.2, 0.2]:
			var ladder := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.05, 3.0, 0.05, normal)), mat,
				base + normal * (half_ext + 0.75) + tangent * (side + rail) + Vector3(0.0, 1.5, 0.0))
			ladder.rotation = normal * deg_to_rad(12.0)
			ladder.set_meta("mega_source", landing)
			body.add_child(ladder)


# ==============================================================================
#  BAUTYPEN – was ein Haus von außen zu einem Kaufhaus, einer Klinik, einem Club macht
# ==============================================================================
#  REGEL FÜR DIESEN GANZEN ABSCHNITT: Hier fällt KEIN Wurf aus _ctx.rng. Die ganze Stadt hängt an einem
#  RNG; ein zusätzlicher Zug verschöbe jedes danach gebaute Haus. Alles Zufällige kommt aus
#  _grain(Position, Salz) – dieselbe Stelle bekommt bei jedem Start dasselbe Haus.
#  ZWEITE REGEL: keine echten Light3D. Die Bildrate hängt an der Zahl sichtbarer Lichter, darum leuchten
#  Kreuze, Schleusen und Warnlichter hier über Emissionsmaterial.

## Rasterweite der durchgehenden Bänder (Vordach, Balkonband). Ihre Länge wird darauf abgerundet – warum,
## steht bei _banded(). Zwei Weiten, weil ein Vordach über 2 m springen darf, ein Balkonband nicht.
const SEG := 2.0
const BAND_SEG := 4.0            # Balkonband: gröber, ein Wohnsilo hat sechs Geschosse davon übereinander
## Typen mit durchgehenden Balkonbändern. Für sie entfällt der Einzelbalkon aus _add_balconies_and_ac –
## beide liegen auf denselben Etagenhöhen und steckten sonst ineinander (siehe dort).
const BALCONY_BAND_TYPES := ["wohnsilo"]
const CANOPY_Y := 3.3            # Oberkante Erdgeschoss (FLOOR_HEIGHT 3,0 + Sturz)
## Leuchtstärken nach dem Budget der Palette: große Flächen 0,8–2,0, dünne Leisten 2–4. Darüber entsättigt
## der AgX-Tonemapper jede Farbe zu Weiß, und die Glow-Schwelle liegt ohnehin schon bei 1,6.
const LIT_SURFACE := 1.6
const LIT_STRIP := 2.6
const LIT_BEACON := 6.0          # Warnlicht: ein Punkt von 16 cm darf hell sein, Fläche hat er keine
## Cyber Lab (_add_lab_sign, _add_lab_parapet): Attika 0,7 m über dem Dach, 0,3 m stark, Leuchtkante 6 cm hoch; die Schrift
## steht auf 10-cm-Füßen darauf, Bildpunktgröße 0,022 = 1,4 m Schriftgrad (gut 1 m Großbuchstabe, 9,7 m breit).
const LAB_ATTIC_HEIGHT := 0.7
const LAB_ATTIC_THICKNESS := 0.3
const LAB_ATTIC_CAP := 0.06
const LAB_SIGN_FOOT := 0.1
const LAB_SIGN_PIXEL := 0.022
## DACHAUFBAUTEN des Cyber Labs (_add_lab_roof, Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“). Maße
## FEST (MeshFactory cacht nach Maß), Vektoren als (entlang der Aufzugswand, Höhe, Tiefe zur Wand).
const LAB_CHILLER := Vector3(2.8, 1.1, 1.3)   # Rückkühler: zwei Klimakasten-Module à 1,4 m auf einem Rahmen
const LAB_CHILLER_FRAME := 0.12
const LAB_CHILLER_GAP := 0.3
const LAB_CHILLER_TWO_FROM := 11.0           # ab dieser halben Deckbreite zwei Geräte
const LAB_STACK_BASE := Vector3(2.4, 0.35, 1.0)
const LAB_STACK_HEIGHTS: Array[float] = [2.6, 3.4, 2.2]
const LAB_STACK_RADIUS := 0.26
const LAB_STACK_PITCH := 0.8
const LAB_STEEL := Color(0.46, 0.48, 0.53)   # heller Stahl: ein dunkles Rohr vor dem dunklen Dach sähe man nachts nicht
const LAB_MAST_HEIGHT := 4.6
const LAB_TRAY := Vector2(0.3, 0.1)           # Kabeltrasse: Breite, Höhe – flach, man steigt darüber (unter Rooftop.STEP_OVER)
const LAB_TRAY_COLOR := Color(0.24, 0.25, 0.29)
const LAB_VENT := Vector2(0.22, 0.75)         # Abluftpilz: Radius, Höhe – über STEP_OVER, die Navigation geht herum
## FREIFLÄCHEN: vor der Aufzugstür so tief und um die Schachtmitte so breit (halb), der Gang zur Deckmitte (halbe Breite) und
## die Deckmitte als Anteil der halben Kanten (mindestens LAB_MIDDLE_MIN) – Weg der Agenten und Landeplatz der Flugwagen.
const LAB_LIFT_APRON := 4.5
const LAB_LIFT_SIDE := 3.0
## Hinter der Leuchtschrift bleibt ein Streifen dieser Tiefe (und ihrer Breite + 0,6 m je Seite) frei von hohen Aufbauten;
## die halbe Tafelbreite steht als Meta am Schild (LAB_SIGN_HALF_META, gesetzt in _add_lab_sign).
const LAB_SIGN_SHADOW := 2.5
const LAB_SIGN_HALF_META := "lab_sign_half"
const LAB_WALK_HALF := 1.8
const LAB_MIDDLE := 0.42
const LAB_MIDDLE_MIN := 4.5
## LADENSCHRIFT kleiner Typen mit "sign" (Pfandhaus, Nudelbar – Nutzer 2026-10-13, _add_shop_sign): Bildpunkt höchstens 0,012
## (0,77 m Schriftgrad, bei ZOOM_DEFAULT gut 30 Pixel hoch); schmalere Fronten verkleinern die Schrift, statt sie über die
## Kante laufen zu lassen. Die Tafel steht 5 cm über der Traufe, 10 cm vor der Fassade, auf zwei Haltern, die 0,45 m an der
## Wand hinabreichen – so liegt sie weder auf einem Dachdeck noch in der Markise des Eingangs (Oberkante 3,06 m).
const SHOP_SIGN_PIXEL := 0.012
const SHOP_SIGN_GAP := 0.05
const SHOP_SIGN_OUT := 0.1
const SHOP_SIGN_BRACKET := 0.45
## Meta am Gebäudekörper: [{"normal", "wall" (Fassadenflucht), "rect": Rect2(entlang, Höhe – lokal, samt Rahmen)}] je Ladenschrift. _finish
## räumt damit gewürfelte Textschilder derselben Front, die in die Schrift ragen (_clear_shop_sign_clash).
const SHOP_SIGN_META := "shop_signs"


## Fassadenmaterial des Bautyps (material_library.facade_for). null = der Typ braucht keines, dann bleibt
## es bei der Fassade des Viertels, die der Aufrufer ohnehin schon gezogen hat. Die Prüfung auf die Methode
## steht hier, weil material_library sie erst bekommt – ohne sie baut die Stadt trotzdem.
func _typed_facade(type_key: String) -> ShaderMaterial:
	if type_key == "" or not _ctx.materials.has_method("facade_for"):
		return null
	# Das Cyber Lab trägt die kalte Klinik-Fassade (material_library.TYPE_FACADES kennt den neuen Typ nicht – fremde Datei).
	# Seine Farbe kommt aus Leuchtband, Vordach, Attika und Schrift; dasselbe Material heißt kein zusätzlicher Draw Call.
	return _ctx.materials.facade_for(LAB_FACADE_FROM if type_key == LAB_TYPE else type_key)


## Neonfarbe aus der Palette, aber OHNE Stadt-RNG: dieselbe Stelle bekommt immer dieselbe Farbe.
static func _grain_neon(at: Vector3, salt: float) -> Color:
	var palette: Array = Config.NEON_COLORS
	var tint: Color = palette[int(_grain(at, salt) * float(palette.size())) % palette.size()]
	return tint


## Die typgerechten Zutaten am fertigen Rohbau.
##   sides:     Straßenseiten, die auch zur Kamera zeigen (nur dort lohnt der Aufwand)
##   roof_free: Auf dem Dach ist noch Platz – dort entsteht weder ein begehbares Deck, noch steht dort
##              schon eine Werbetafel des Stadtaufbaus.
##   main_door: Haupttür {"normal", "offset"} (erste Front, auch wenn sie nicht zur Kamera zeigt) – leer ohne Tür.
## Liefert true, wenn eine Dachtafel gebaut wurde: Der Detailpass (tower_dressing.gd) stellt dann keine
## Holo-Ringe und Schlote mehr daneben – die Tafel ist bis 6 m hoch und stünde mitten im Ring.
func _add_type_features(body: StaticBody3D, size: Vector3, at: Vector3, type_key: String, spec: Dictionary,
		sides: Array[Vector3], street_level: bool, roof_body: Node3D, roof_size: Vector3, roof_free: bool,
		main_door: Dictionary = {}) -> bool:
	var ground := street_level and not sides.is_empty()
	var roof_signed := false
	match type_key:
		"kaufhaus":
			if ground:
				_add_canopy(body, size, sides, 1.6, _grain_neon(at, 51.0), 0)
			# Die Werbedichte des Typs entscheidet, wie oft eine Tafel auf dem Dach steht: Kaufhaus 0,95,
			# Turm 0,6. Gewürfelt wird aus der Position, nicht aus dem Stadt-RNG.
			if roof_free and _grain(at, 52.0) < float(spec.get("ads", 0.5)):
				roof_signed = _add_roof_sign(roof_body, roof_size, at, 52.5)
		"klinik":
			if ground:
				# Vordach nur über der Notaufnahme, nicht um das ganze Haus: drei Segmente, rote Kante.
				_add_canopy(body, size, [sides[0]], 1.9, Color(1.0, 0.24, 0.22), 3)
				_add_cross(body, size, sides)
			_add_helipad(roof_body, roof_size)
		"datenfestung":
			_add_cooling_fins(body, size, sides)
			# Die Warnlichter gehören auf das oberste Dach – bei einem Aufsatz also auf den Aufsatz.
			_add_warning_lights(roof_body, roof_size, at)
		"wohnsilo":
			_add_balcony_bands(body, size, sides, street_level)
			_add_dishes(body, size, sides, at)
		"turm":
			# Dachreklame häufiger: Über die Hälfte der Türme bekommt zusätzlich eine eigene Tafel (ads 0,6).
			# Die des Stadtaufbaus (ads.rooftop_billboard) bleibt davon unberührt, ihr Wurf fällt wie immer.
			if roof_free and _grain(at, 53.0) < float(spec.get("ads", 0.5)):
				roof_signed = _add_roof_sign(roof_body, roof_size, at, 54.0)
		"stripclub":
			if ground:
				_add_light_lock(body, size, sides[0], at)
				_add_holo_front(body, size, sides[0], at)
				_add_holo_dancer(body, size, sides[0], at)
			elif street_level and roof_free and roof_body == body and not Rooftop.can_access(size, INF):
				# Front zeigt von der Kamera weg: weder Lichtschleuse noch Tafel noch Gehweg-Tänzerin – dann tanzt sie auf
				# dem Dach, das nie begehbar wird (can_access schon mit vollem Ring false). Ohne Aufsatz (roof_body == body).
				_add_roof_dancer(body, size, at)
		"ripperdoc":
			# Kaltes Operationslicht hinter Gitter – das grellste kleine Fenster der Stadt. Seit 2026-10-12 abends wieder nur
			# die kleine Hinterhofklinik: Die CYBER-LAB-Schrift trägt das große Labor ("cyberlab" unten).
			if ground:
				_add_barred_window(body, size, sides[0], Color(0.35, 1.0, 0.78), LIT_SURFACE)
				_add_sign_bar(body, size, sides[0], Color(0.3, 1.0, 0.7))
		"cyberlab":
			# CYBER LAB (Nutzer 2026-10-12: „Das Labor ist ein GROSSES Gebäude, nur ZWEI Etagen hoch“): Vordach über der
			# mittigen Haupttür, eine Attika mit Leuchtkante um das Dach und darauf, über der Haupttür, die große Leuchtschrift.
			# Alles im kalten Grün-Cyan (BuildingTypes.LAB_TINT) – daran findet man das Labor aus der Entfernung.
			# DAS DACH IST BEGEHBAR (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“): Attika und Schrift
			# sind die Dachkante des Hauses (Meta Rooftop.KEEP_META). Das schlanke Dach schrumpft sie nicht weg
			# (building_interiors._clear_lift_house), obwohl der Aufzug großer Häuser genau neben der Haupttür und damit unter
			# der Schrift steht, und es stellt keine zweite Brüstung in die Attika (Rooftop.OWN_PARAPET_META). Die Rückgabe true
			# bleibt (Typtafel: kein Detailpass daneben); build() lässt das Dach für das Labor trotzdem zu, und _add_lab_roof
			# stellt nach register() die Dachaufbauten auf.
			var tint: Color = BuildingTypes.LAB_TINT
			var main_front: Vector3 = main_door.get("normal", Vector3.ZERO)
			if roof_free:
				_add_lab_parapet(roof_body, roof_size, tint)
			if street_level and main_front != Vector3.ZERO:
				_add_canopy(body, size, [main_front], 1.9, tint, 3)
				_add_lab_sign(body, size, main_front, float(main_door.get("offset", 0.0)), tint, roof_free)
				# Zeigt die Haupttür von der Kamera weg (-X/-Z), sähe man die Schrift nur von hinten: dann ein zweites Mal
				# mittig über der ersten Straßenseite, die zur Kamera zeigt
				if not (main_front in VISIBLE_SIDES) and not sides.is_empty():
					_add_lab_sign(body, size, sides[0], 0.0, tint, roof_free)
			roof_signed = true
		"arkade":
			if ground:
				_add_arcade_front(body, size, sides, at)
		"nudelbar":
			if ground:
				_add_noodle_front(body, size, sides[0])
		"armoury":
			if ground:
				_add_barred_window(body, size, sides[0], Color(0.15, 0.96, 1.0), 2.0)
		"pfandhaus":
			# Dieselbe Geometrie wie beim Ripperdoc, nur fast dunkel: zwei ganz verschiedene Häuser. Dazu seit 2026-10-13 das
			# Zunftzeichen der Pfandleiher – drei goldene Kugeln am Ausleger (_add_pawn_balls).
			if ground:
				_add_barred_window(body, size, sides[0], Color(1.0, 0.72, 0.3), 1.0)
				_add_pawn_balls(body, size, sides[0])
	# LEUCHTSCHRIFT der Läden mit "sign" (Nutzer 2026-10-13: „Pfandhaus“ und „Nudelrestaurant“ – man muss sie FINDEN): über der
	# Haupttür, auch wenn die Front von der Kamera weg zeigt; dann zusätzlich über der ersten Straßenseite zur Kamera (wie
	# beim Cyber Lab). Kein Würfelzug, kein Licht, nicht über _ad (die Stadtteil-Dimmung dürfte sie sonst abschalten).
	# Hat der Laden KEINE Straßenseite zur Kamera (Integration 2026-10-13: das Pfandhaus des freien Spiels auf Block 1,0 zeigt
	# nur nach -X, zum Startplatz), trägt die Tafel die Schrift auch auf der RÜCKSEITE – die sieht die Kamera über dem Dach.
	var shop_text := String(spec.get("sign", ""))
	var shop_front: Vector3 = main_door.get("normal", Vector3.ZERO)
	if shop_text != "" and street_level and shop_front != Vector3.ZERO:
		var shop_tint: Color = spec.get("sign_tint", BuildingTypes.PAWN_TINT)
		var findable := type_key in [PAWN_TYPE, "armoury"]
		var away := not (shop_front in VISIBLE_SIDES)
		_add_shop_sign(body, size, shop_front, float(main_door.get("offset", 0.0)), shop_text, shop_tint, findable,
			away and sides.is_empty())
		if away and not sides.is_empty():
			_add_shop_sign(body, size, sides[0], 0.0, shop_text, shop_tint, findable)
	return roof_signed


## Breite auf ein Vielfaches von step abrunden. MeshFactory cacht Meshes nach MASSEN: Eine ausgerechnete
## Bandbreite wäre je Haus ein eigenes Mesh und damit ein eigener Draw Call; gerundet teilen sich alle
## Häuser der Stadt ein knappes Dutzend Größen. Und EIN durchgehender Quader statt zwanzig Segmenten spart
## den Löwenanteil der Knoten – an einer 53-m-Front sind das 24 statt 312 Stück je Wohnsilo.
static func _banded(span: float, step: float) -> float:
	return maxf(step, floorf(span / step) * step)


## Vordach über dem Erdgeschoss: ein durchgehender Quader mit einer Leuchtkante vorn.
## max_seg > 0 begrenzt seine Länge – ein Vordach über dem Eingang statt eines umlaufenden.
func _add_canopy(body: Node3D, size: Vector3, sides: Array, depth: float, lip: Color, max_seg: int) -> void:
	var mats := _ctx.materials
	var bottom := -size.y / 2.0
	var edge_mat := mats.emissive(lip, LIT_STRIP)
	for normal: Vector3 in sides:
		var span := MeshFactory.side_half_length(size, normal) * 2.0 - 0.4
		if span < SEG:
			continue
		var width := _banded(span, SEG)
		if max_seg > 0:
			width = minf(width, float(max_seg) * SEG)
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var mid := Vector3(0.0, bottom + CANOPY_Y, 0.0)
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.22, depth, normal)),
			mats.roof, mid + normal * (half_ext + depth / 2.0)))
		# 0,22 statt 0,16 hoch: Unter 0,2 m löst die halbe Renderauflösung eine Leuchtleiste auf (dieselbe
		# Zahl wie in _add_sign_bar). Sie wächst nach UNTEN – die Position rückt um die halbe Differenz
		# (0,03) mit, damit die Oberkante wie bisher 2 cm in der Vordachplatte steckt und keine Fuge klafft.
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.22, 0.08, normal)),
			edge_mat, mid + normal * (half_ext + depth - 0.06) - Vector3(0.0, 0.20, 0.0), false))


## Dachreklame ohne Stadt-RNG: eine große Leuchttafel auf zwei Stützen, zur Kamera gedreht.
## Bewusst Emissionsmaterial statt der animierten Holotafel (ads.rooftop_billboard): Die zöge aus dem
## Stadt-RNG, und jeder weitere Bildschirm kostet Füllrate. Auf 100 m ist der Unterschied eine Farbe.
## Liefert true, wenn die Tafel tatsächlich steht (zu schmale Dächer bekommen keine).
func _add_roof_sign(roof_body: Node3D, roof_size: Vector3, at: Vector3, salt: float) -> bool:
	var normal := Vector3.RIGHT if _grain(at, salt) < 0.5 else Vector3.BACK
	var span := MeshFactory.side_half_length(roof_size, normal) * 2.0
	if span < 5.4 or roof_size.y < 5.0:
		return false
	# Drei feste Tafelbreiten für die ganze Stadt. Eine berechnete Breite wäre je Haus ein eigenes Mesh.
	var width := 9.0 if span > 11.0 else (7.0 if span > 8.0 else 5.0)
	var mats := _ctx.materials
	var tint := _grain_neon(at, salt + 1.0)
	var anchor := ads.facade_anchor(roof_body, "TypeRoofSign", normal,
		normal * MeshFactory.facade_half_extent(roof_size, normal) * 0.35
		+ Vector3(0.0, roof_size.y / 2.0 + 2.85, 0.0))
	for x: float in [-width * 0.35, width * 0.35]:
		anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.18, 3.0, 0.18)), mats.metal, Vector3(x, -1.4, -0.2)))
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(width + 0.3, 3.1, 0.22)), mats.roof, Vector3(0.0, 0.0, -0.13)))
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(width, 2.8, 0.1)),
		mats.emissive(tint, LIT_SURFACE), Vector3.ZERO, false))
	# Krone der Tafel: 0,22 statt 0,16 Kantenmaß, sonst löst die halbe Renderauflösung sie auf. Auf ein
	# Dach schaut die Kamera von schräg oben, darum zählt hier auch die TIEFE der Leiste, nicht nur die Höhe.
	# Sie wächst nach oben, die Position rückt um die halbe Differenz (0,03) mit: Die Unterkante bleibt bei
	# 1,47 und damit wie bisher in der Rückwand der Tafel.
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(width + 0.3, 0.22, 0.22)),
		mats.emissive(tint.lerp(Color.WHITE, 0.4), LIT_STRIP), Vector3(0.0, 1.58, 0.0), false))
	# SHOWGIRL AUF DER TAFEL (Pleasure District, Nutzer 2026-10-14): steht auf der Leuchtkrone (Oberkante 1,69), seitlich
	# versetzt, Blick wie die Tafel zur Kamera (Anker +Z = normal). Bewusst OBEN auf der Tafel und nicht davor: Vor der hellen
	# Leuchtfläche würde die additive Figur auswaschen. Ein Dach mit Typtafel ist nie begehbar (roof_signed). Nur _grain,
	# kein Licht; Kind der Tafel, blendet also mit Schnittansicht und Mouse-over aus.
	if HoloDancer.available() and Districts.at_position(at) == "vergnuegen" and _grain(at, 86.0) < 0.7:
		var girl := HoloDancer.create(anchor, 3.0, int(_grain(at, 87.0) * 4.0), _grain(at, 88.0) * HoloDancer.LOOP, 0.8)
		if girl != null:
			girl.position = Vector3((1.0 if _grain(at, 86.5) < 0.5 else -1.0) * width * 0.3, 1.69, -0.05)
	return true


## Leuchtkreuz der Klinik: grüne Balken mit rotem Kern. Grün und Rot zusammen gibt es sonst nirgends in
## dieser Stadt – daran erkennt man die Klinik auch dann, wenn ihre Winkelform gerade verdeckt ist.
func _add_cross(body: Node3D, size: Vector3, sides: Array) -> void:
	var mats := _ctx.materials
	var green := mats.emissive(Color(0.3, 1.0, 0.55), LIT_STRIP)
	var red := mats.emissive(Color(1.0, 0.2, 0.18), LIT_STRIP)
	var y := -size.y / 2.0 + minf(size.y - 1.6, 5.6)
	for normal: Vector3 in sides:
		var tangent := normal.cross(Vector3.UP)
		var t := MeshFactory.side_half_length(size, normal) - 1.6
		if t < 0.0:
			continue
		var mid := normal * (MeshFactory.facade_half_extent(size, normal) + 0.09) + tangent * t + Vector3(0.0, y, 0.0)
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.55, 2.4, 0.12, normal)), green, mid, false))
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.4, 0.55, 0.12, normal)), green, mid, false))
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.6, 0.6, 0.16, normal)), red, mid + normal * 0.03, false))


## Hubschrauberkreis auf dem Dach: flache Scheibe mit Ring, kein Licht. Beides bleibt unter
## Rooftop.STEP_OVER (0,6 m), damit die Dachnavigation es nicht als Hindernis liest – man kann darauf stehen.
func _add_helipad(roof_body: Node3D, roof_size: Vector3) -> void:
	if minf(roof_size.x, roof_size.z) < 9.0:
		return
	var mats := _ctx.materials
	var deck := roof_size.y / 2.0 + Rooftop.DECK_HEIGHT
	roof_body.add_child(MeshFactory.instance(MeshFactory.cylinder(3.2, 0.06),
		mats.make(Color(0.1, 0.11, 0.13), 0.9, 0.0), Vector3(0.0, deck + 0.04, 0.0)))
	roof_body.add_child(MeshFactory.instance(MeshFactory.torus(3.0, 3.35, 20, 6),
		mats.emissive(Color(0.85, 1.0, 0.92), 1.2), Vector3(0.0, deck + 0.1, 0.0), false))


## Kühlrippen an den Flanken der Datenfestung: schmale Quader in FESTER Größe, dicht gereiht. Sie sind das
## einzige Relief an einem Haus ohne Fenster – ohne sie ist die Festung aus 100 m ein schwarzer Klotz.
func _add_cooling_fins(body: Node3D, size: Vector3, sides: Array) -> void:
	const FIN_STEP := 3.2        # enger wäre bei halber Renderauflösung nur noch Flimmern
	const FIN_HEIGHT := 3.0
	const FIN_ROWS_MAX := 3      # mehr Reihen kosten nur Knoten; ab der dritten sieht man die vierte nicht
	var mats := _ctx.materials
	var fin_mat := mats.make(Color(0.17, 0.18, 0.21), 0.55, 0.5)
	var rows := mini(int((size.y - 4.0) / FIN_HEIGHT), FIN_ROWS_MAX)
	if rows < 1:
		return
	var bottom := -size.y / 2.0
	for normal: Vector3 in sides:
		var tangent := normal.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var count := int((MeshFactory.side_half_length(size, normal) * 2.0 - 1.2) / FIN_STEP)
		var fin := MeshFactory.box(MeshFactory.wall_box(0.3, FIN_HEIGHT - 0.25, 0.85, normal))
		for i in count:
			var t := (float(i) - float(count - 1) / 2.0) * FIN_STEP
			for r in rows:
				body.add_child(MeshFactory.instance(fin, fin_mat,
					normal * (half_ext + 0.43) + tangent * t + Vector3(0.0, bottom + 3.4 + float(r) * FIN_HEIGHT, 0.0)))


## Warnlichter auf den vier Dachecken – als Mesh, NICHT als Light3D. Das Blinken schaltet der LightAnimator
## nur sichtbar/unsichtbar (light_animator.add_blink), das kostet nichts als eine Sichtbarkeitsänderung.
## SIE MÜSSEN AUFS DACH: Der Fassadenquader ist um seine Mitte zentriert und reicht ±size/2 je Achse – eine
## Kugel bei size.y/2 - 0.6 steckte VOLLSTÄNDIG in der Wand und war nie zu sehen. Darum roof_body/roof_size;
## bei einem Haus mit zurückgesetztem Aufsatz ist das dessen Dach, sonst das Hauptdach.
## Sie sitzen auf der Dachplatte und bleiben mit 0,32 m unter Rooftop.STEP_OVER (0,6 m): Wird das Dach je
## begehbar, ist die Kugel eine Schwelle und kein Hindernis.
func _add_warning_lights(roof_body: Node3D, roof_size: Vector3, at: Vector3) -> void:
	var mesh := MeshFactory.sphere(0.16, 0.32)
	var mat := _ctx.materials.emissive(Color(1.0, 0.16, 0.12), LIT_BEACON)
	var deck := roof_size.y / 2.0 + Rooftop.DECK_HEIGHT
	var index := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var beacon := MeshFactory.instance(mesh, mat,
				Vector3(sx * (roof_size.x / 2.0 - 0.5), deck + 0.16, sz * (roof_size.z / 2.0 - 0.5)), false)
			roof_body.add_child(beacon)
			_ctx.lights.add_blink(beacon, null, _grain(at, 55.0 + float(index)) * 2.0)
			index += 1


## Durchgehende Balkonbänder je Geschoss: der Wohnsilo von weitem. Vier waagerechte Linien übereinander
## liest man aus 100 m als Wohnhaus; einzeln verteilte Balkone (_add_balconies_and_ac) sind dort nur Rauschen.
func _add_balcony_bands(body: Node3D, size: Vector3, sides: Array, street_level: bool) -> void:
	var mats := _ctx.materials
	var rail_mat := mats.make(Color(0.2, 0.21, 0.24), 0.8, 0.2)
	var bottom := -size.y / 2.0
	var first := 2 if street_level else 1   # über dem Erdgeschoss beginnt das erste Band
	for normal: Vector3 in sides:
		var span := MeshFactory.side_half_length(size, normal) * 2.0 - 0.6
		if span < BAND_SEG:
			continue
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var width := _banded(span, BAND_SEG)
		var slab := MeshFactory.box(MeshFactory.wall_box(width, 0.16, 1.1, normal))
		var rail := MeshFactory.box(MeshFactory.wall_box(width, 0.85, 0.06, normal))
		for f in range(first, int(size.y / Config.FLOOR_HEIGHT)):
			var y := bottom + float(f) * Config.FLOOR_HEIGHT
			body.add_child(MeshFactory.instance(slab, mats.roof,
				normal * (half_ext + 0.55) + Vector3(0.0, y, 0.0)))
			body.add_child(MeshFactory.instance(rail, rail_mat,
				normal * (half_ext + 1.07) + Vector3(0.0, y + 0.45, 0.0)))


## Satellitenschüsseln an der Fassade – das, was aus einem Riegel ein bewohntes Haus macht. Gedreht wird um
## die Wandachse: tangent * -90° kippt die Zylinderachse genau nach außen, auf jeder Hausseite gleich.
func _add_dishes(body: Node3D, size: Vector3, sides: Array, at: Vector3) -> void:
	var mats := _ctx.materials
	var dish := MeshFactory.cylinder(0.45, 0.08)
	var dish_mat := mats.make(Color(0.58, 0.58, 0.61), 0.6, 0.2)
	var floors := int(size.y / Config.FLOOR_HEIGHT)
	if floors < 3:
		return
	for normal: Vector3 in sides:
		var tangent := normal.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var half_side := MeshFactory.side_half_length(size, normal)
		for i in 3:
			var salt := 60.0 + float(i) * 2.0 + (1.0 if absf(normal.x) > 0.0 else 0.0)
			var level := 2 + int(_grain(at, salt) * float(floors - 2))
			var t := (_grain(at, salt + 0.5) * 2.0 - 1.0) * maxf(half_side - 0.8, 0.0)
			var pos := normal * (half_ext + 0.32) + tangent * t \
				+ Vector3(0.0, -size.y / 2.0 + float(level) * Config.FLOOR_HEIGHT + 1.5, 0.0)
			var node := MeshFactory.instance(dish, dish_mat, pos, false)
			node.rotation = tangent * deg_to_rad(-90.0)
			body.add_child(node)


## Zurückgesetzter Eingang mit Lichtschleuse: eine schwarze Nische in der Wand, darum ein Leuchtrahmen.
## Der Rahmen beleuchtet niemanden – er zeigt nur, wo es hineingeht. Genau das ist der Punkt: Der Club
## selbst bleibt dunkel (lit 0,08), und die einzige helle Stelle ist die Tür.
func _add_light_lock(body: Node3D, size: Vector3, normal: Vector3, at: Vector3) -> void:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	if MeshFactory.side_half_length(size, normal) * 2.0 < 3.4 or size.y < 3.4:
		return
	var frame := mats.emissive(_grain_neon(at, 56.0), 3.2)
	# Die Rückplatte liegt TIEF IN DER WAND und ist dick genug, die Tür zu hinterfangen: Läge ihre
	# Vorderfläche wie vorher bei half_ext + 0.06, träfe sie exakt die Vorderfläche des Türrahmens aus
	# _add_entrance (wall_box(1.7, 2.6, 0.06) bei half_ext + 0.03) – zwei deckungsgleiche Flächen, und die
	# Tiefenstufe flimmert bei jeder Kamerabewegung. Jetzt endet sie bei half_ext + 0.02, dahinter.
	var mid := normal * (half_ext - 0.08) + Vector3(0.0, -size.y / 2.0 + 1.55, 0.0)
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.6, 2.9, 0.20, normal)), mats.roof, mid))
	# Der Leuchtrahmen bleibt, wo er war (Vorderkante half_ext + 0.19): +0,16 statt +0,10, weil die Platte
	# 0,10 nach hinten gerückt ist. 0,22 statt 0,14 Kantenmaß – unter 0,2 m löst die halbe Renderauflösung
	# eine Leiste auf. Die INNENkanten bleiben stehen, die Leisten wachsen nur nach außen (Versatz 0,04).
	for side: float in [-1.0, 1.0]:
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.22, 2.9, 0.22, normal)), frame,
			mid + normal * 0.16 + tangent * (side * 1.39), false))
	for dy: float in [-1.49, 1.49]:
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(3.0, 0.22, 0.22, normal)), frame,
			mid + normal * 0.16 + Vector3(0.0, dy, 0.0), false))


## Die Holofläche über dem Club: das größte Zeichen, das ein kleines Haus tragen kann. Sie benutzt den
## Holo-Shader der Werbung mit dem Tänzer-Motiv. Das Material ist je Fläche NEU (material_library.holo
## cacht nicht), darum bleibt es bei genau einer pro Haus.
func _add_holo_front(body: Node3D, size: Vector3, normal: Vector3, at: Vector3) -> void:
	var height := 4.2 if size.y >= 8.0 else 2.8
	var width := 3.0
	if size.y < 3.2 + height or MeshFactory.side_half_length(size, normal) * 2.0 < width + 0.6:
		return
	var mats := _ctx.materials
	var material := mats.holo(_grain_neon(at, 57.0), _grain_neon(at, 58.0),
		AdvertisingBuilder.CONTENT_DANCER, _grain(at, 59.0) * 10.0)
	material.set_shader_parameter("content_aspect", width / height)
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	# Unterkante 3,2 m über dem Gehweg: knapp über der Lichtschleuse, der Rest wächst nach oben.
	# +0,25 statt +0,18: Fallrohre (r 0,1 bei +0,12) reichen bis +0,22 und lagen sonst VOR dem Bild – das Räumen
	# hätte sie über die ganze Hauswand gelöscht.
	var anchor := ads.facade_anchor(body, "ClubHolo", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) + 0.25)
		+ Vector3(0.0, -size.y / 2.0 + 3.2 + height / 2.0, 0.0))
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(width + 0.3, height + 0.3, 0.16)),
		mats.metal, Vector3(0.0, 0.0, -0.1)))
	# Ein Plakatbild statt der Holo-Tänzerin, wenn eines da ist (im Rotlichtviertel meist dessen Geisha) –
	# die Holo-Grafik war einer der "Dummy"-Platzhalter. Bildwahl ohne Zug aus dem Stadt-RNG.
	var image := ads.image_for(quad.size, body.global_position + anchor.position, 113)
	var screen := MeshFactory.instance(quad, material if image < 0 else mats.poster(image), Vector3.ZERO, false)
	screen.add_to_group("ad_screens")   # alle Werbe-Bildschirme (Messläufe); Fahndungsbilder nur über Kreuzungen
	if image >= 0:
		screen.set_instance_shader_parameter("screen_aspect", width / height)
		screen.set_instance_shader_parameter("phase", _grain(at, 59.0) * 10.0)
		screen.add_to_group("ad_posters")
	anchor.add_child(screen)
	# Vor der Tafel wird geräumt wie vor den Riesenwänden (Neonröhre, Schild und Balken lagen quer über dem Bild).
	# Unten ohne Rand: darunter sitzen Markise und Lichtschleuse des Eingangs.
	var bottom := -size.y / 2.0 + 3.2
	AdvertisingBuilder.add_frame(body, {
		"normal": normal,
		"wall": MeshFactory.facade_half_extent(size, normal),
		"plane": MeshFactory.facade_half_extent(size, normal) + 0.25,
		"rect": Rect2(-width / 2.0 - 0.15, bottom + 0.05, width + 0.3, height + 0.1),
		"image_top": bottom + height,
	})


## HOLO-TÄNZERIN VOR DEM CLUB: Seit 2026-10-14 eine 3D-Tänzerin (effects/holo_dancer.gd; Nutzer: „auch in den Strip-Clubs
## sind die Holobilder noch echt hässlich, das soll 3D-Holo und sexy sein“). Vorher stand hier eine freigestellte
## Werbefigur als Bildfläche (ad_posters.HOLO_FIGURES, shaders/holo_figure.gdshader) – die bleibt der Rückfall, wenn das
## Modell fehlt. Sie hat KEINE Kollision und kein NavMesh-Loch: Das Netz wird aus statischen Kollidern gebacken, eine
## Figur ohne Körper stört weder Passanten noch Verkehr.
## Abstand zur Fassade: FIGURE_STANDOFF, innerhalb des 3,5-m-Gehwegs (Config.SIDEWALK_SETBACK). Sie schaut zur Straße
## und pendelt im Tanz um ±40° (holo_dancer.TURN); die ausgestreckten Arme reichen ~1,2 m – das passt vor die Wand.
## Ob eine Figur steht, entscheidet _grain(Position) – kein Wurf aus dem Stadt-RNG.
func _add_holo_dancer(body: Node3D, size: Vector3, normal: Vector3, at: Vector3) -> void:
	const FIGURE_STANDOFF := 2.2      # vor der Fassade (Gehweg ist 3,5 m tief)
	const FIGURE_HEIGHT := 4.6
	const FIGURE_FOOT := 0.35         # Unterkante über dem Gehweg
	const DANCER_WIDTH := 2.4         # Platzbedarf der 3D-Tänzerin quer zur Wand (Arme ausgestreckt)
	if not Config.HOLO_DANCERS_ON_SIDEWALK:
		return   # Nutzer: „bitte nicht auf dem Gehweg“ (bis 14.10. stand die Bild-Figur hier ohnehin unter dem Boden)
	var district := Districts.at_position(at)
	var figures: Array[int] = AdPosters.figures_for_district(district)
	# Pleasure District: vor fast jedem Club eine Tänzerin (Nutzer 2026-10-14), sonst wie bisher. Nur die Schwelle für
	# _grain(at, 61) ändert sich – kein Wurf, die Salze 62–65 bleiben.
	var roll := _grain(at, 61.0)
	var chance: float = Config.HOLO_FIGURE_CHANCE_PLEASURE if district == "vergnuegen" else Config.HOLO_FIGURE_CHANCE
	if figures.is_empty() or roll >= chance:
		return
	var pick: int = figures[mini(int(_grain(at, 62.0) * figures.size()), figures.size() - 1)]
	var aspect := AdPosters.figure_aspect(pick)
	var width := DANCER_WIDTH if HoloDancer.available() else FIGURE_HEIGHT * aspect
	var tangent := normal.cross(Vector3.UP)
	# Seitlich versetzt, damit sie nicht vor der Tür steht (die Tür sitzt in der Mitte der Front).
	var half_side := MeshFactory.side_half_length(size, normal)
	var shift := clampf(half_side - width / 2.0 - 0.4, 0.0, half_side)
	if _grain(at, 63.0) < 0.5:
		shift = -shift
	# at ist schon der FUSSPUNKT des Hauses (build(): Körper bei base + size.y/2). Bis 2026-10-14 stand hier
	# "at.y - size.y / 2.0" – die Figuren steckten 3–4,5 m unter dem Gehweg und waren nie zu sehen.
	var base := at + normal * (MeshFactory.facade_half_extent(size, normal) + FIGURE_STANDOFF) + tangent * shift
	var node := Node3D.new()
	node.name = "HoloFigur"
	node.position = base
	node.add_to_group("holo_figures")   # für Messläufe zählbar
	body.get_parent().add_child(node)
	var mats := _ctx.materials
	var entry: Dictionary = AdPosters.HOLO_FIGURES[pick % AdPosters.HOLO_FIGURES.size()]
	var tint: Color = entry.get("tint", Color(1.0, 0.25, 0.55))
	# Projektorfuß: kleine Scheibe mit Leuchtrand – sonst schwebt die Figur ohne Grund über dem Gehweg.
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.55, 0.12), mats.metal, Vector3(0.0, 0.06, 0.0)))
	# Leuchtrand nur 1,3: Mit 4,0 blühte unter der Tänzerin ein greller Fleck auf (Nutzer: „die Blendflecken stören“)
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.42, 0.05), mats.emissive(tint, 1.3), Vector3(0.0, 0.14, 0.0), false))
	var dancer_parent := Node3D.new()
	dancer_parent.position = Vector3(0.0, 0.17, 0.0)
	dancer_parent.rotation.y = atan2(normal.x, normal.z)   # Modell schaut nach +Z → zur Straße
	node.add_child(dancer_parent)
	var dancer := HoloDancer.create(dancer_parent, FIGURE_HEIGHT, int(_grain(at, 64.0) * 4.0), _grain(at, 65.0) * HoloDancer.LOOP)
	if dancer == null:
		node.remove_child(dancer_parent)   # nie free() mitten im Stadtbau (Gedächtnis big-city-performance)
		dancer_parent.queue_free()
		var material: Material = mats.holo_figure(pick)
		if material == null:
			return   # Bilddatei fehlt – dann steht dort eben keine Figur
		var quad := QuadMesh.new()
		quad.size = Vector2(FIGURE_HEIGHT * aspect, FIGURE_HEIGHT)
		var figure := MeshFactory.instance(quad, material, Vector3(0.0, FIGURE_FOOT + FIGURE_HEIGHT / 2.0, 0.0), false)
		figure.name = "Figur"
		node.add_child(figure)
	# Licht am Fuß: Der Gehweg vor dem Club bekommt den Farbstich der Figur (wie die Holo-Projektoren). Nur für die
	# bisherigen 45 %: Jede weitere Figur im Viertel leuchtet nur selbst (OmniLight-Budget der großen Stadt, kein neuer
	# Blendfleck).
	if roll < Config.HOLO_FIGURE_CHANCE:
		node.add_child(MeshFactory.omni_light(tint, 1.4, 6.0, Vector3(0.0, 0.8, 0.0)))


## TÄNZERIN VOR DEM ROTLICHT-SCHILD (Pleasure District, Nutzer 2026-10-14): Ein gewöhnliches Haus, dessen Leuchtschild nach
## Strip, Peep Show, Table Dance … klingt (Meta "sign_text", advertising_builder.text_sign), bekommt auf dem Gehweg davor eine
## 3D-Holo-Tänzerin auf einer Projektorscheibe – seitlich, weg von der Tür, und nur an der Straße (Fassade an der Blockkante),
## nicht in der Gasse zwischen zwei Zeilen. Höchstens eine je Haus. Läuft NACH _finish: Geräumte Schilder sind dann keine
## Kinder mehr. Kein Wurf: Text, Höhe und Seite des Schilds hat text_sign ohnehin gezogen, der Rest kommt aus _grain(at, 91–95).
## Hängt am Elternknoten wie die Club-Tänzerin (_add_holo_dancer): keine Kollision, kein NavMesh-Loch, kein Licht. Scheiben
## in denselben Maßen wie dort (geteilte Meshes). Häuser der freien Stadt liegen nicht auf dem 66-m-Raster und fallen meist
## durch den Blockkanten-Filter.
const SIGN_DANCER_WORDS := ["GIRLS", "STRIP", "PEEP", "TABLE DANCE", "HOSTESS", "NIGHT CLUB", "XXX", "キャバクラ", "ピンクサロン"]
const SIGN_DANCER_CHANCE := 0.35
const SIGN_DANCER_HEIGHT := 3.4
## Hochhäuser ab TowerDressing.MIN_HEIGHT tragen auf jeder Straßenseite zur Kamera das 2,4 m tiefe Vordach des Detailpasses
## (tower_dressing._canopy: Platte ab 3,49 m, Leuchtleiste an der Vorderkante 2,33 m vor der Wand ab 3,29 m). Die Tänzerin
## steht 2,2 m vor der Wand genau darunter – mit 3,4 m (Kopf bei 3,57) steckte sie in Platte und Leiste. Dort 2,9 m:
## Scheitel bei 3,07, gut 0,2 m Luft unter der Leiste.
const SIGN_DANCER_UNDER_CANOPY := 2.9
const SIGN_DANCER_STANDOFF := 2.2   # vor der Fassade, wie die Club-Tänzerin (Gehweg 3,5 m)
const STREET_EDGE := 26.0           # Fassade so weit von der Blockmitte = Blockkante (Bauplatz 53 m) = Straße


func _add_sign_dancer(body: StaticBody3D, size: Vector3, at: Vector3, door_spots: Array) -> void:
	if not Config.HOLO_DANCERS_ON_SIDEWALK:
		return   # Nutzer: „bitte nicht auf dem Gehweg“
	if _grain(at, 91.0) >= SIGN_DANCER_CHANCE or Districts.at_position(at) != "vergnuegen" or not HoloDancer.available():
		return
	var block := Vector3(roundf(at.x / Config.BLOCK_SPACING), 0.0, roundf(at.z / Config.BLOCK_SPACING)) * Config.BLOCK_SPACING
	for child in body.get_children():
		if not child.has_meta("sign_text") or not child is Node3D or child.is_queued_for_deletion():
			continue
		if not _red_light_text(String(child.get_meta("sign_text"))):
			continue
		if child.find_children("*", "Label3D", true, false).is_empty():
			continue   # die Schrift stand vor einer Tafel und ist geräumt – übrig ist nur die Trägerplatte
		# Anker +Z = Fassadennormale (facade_anchor); Schilder hängen nur an Seiten zur Kamera
		var normal: Vector3 = (child as Node3D).transform.basis.z.normalized().round()
		if not (normal in VISIBLE_SIDES):
			continue
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var half_side := MeshFactory.side_half_length(size, normal)
		if half_side < 2.4 or (at + normal * half_ext - block).dot(normal) < STREET_EDGE:
			continue
		# Seite weg von der Tür dieser Front (Offset entlang normal × UP wie in _add_entrance); Tür mittig: aus dem Ort
		var door := 0.0
		for spot: Dictionary in door_spots:
			if (spot["normal"] as Vector3).is_equal_approx(normal):
				door = float(spot["offset"])
		var shift := half_side - 1.6
		if door > 0.0 or (is_zero_approx(door) and _grain(at, 92.0) < 0.5):
			shift = -shift
		var node := Node3D.new()
		node.name = "HoloSchildFigur"
		node.position = at + normal * (half_ext + SIGN_DANCER_STANDOFF) + normal.cross(Vector3.UP) * shift
		body.get_parent().add_child(node)
		node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.55, 0.12), _ctx.materials.metal, Vector3(0.0, 0.06, 0.0)))
		# Leuchtrand nur 1,3 wie bei der Club-Tänzerin (Blendflecken)
		node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.42, 0.05), _ctx.materials.emissive(_grain_neon(at, 93.0), 1.3),
			Vector3(0.0, 0.14, 0.0), false))
		var height := SIGN_DANCER_UNDER_CANOPY if size.y >= TowerDressing.MIN_HEIGHT else SIGN_DANCER_HEIGHT
		var dancer := HoloDancer.create(node, height, int(_grain(at, 94.0) * 4.0), _grain(at, 95.0) * HoloDancer.LOOP, 0.9)
		if dancer == null:
			node.get_parent().remove_child(node)
			node.queue_free()   # nie free() mitten im Stadtbau
			return
		dancer.position = Vector3(0.0, 0.17, 0.0)
		dancer.rotation.y = atan2(normal.x, normal.z)   # Modell schaut nach +Z → zur Straße
		return   # höchstens eine je Haus


## Klingt der Schildtext nach Rotlicht (SIGN_DANCER_WORDS)? Schleife statt Lambda in der if-Bedingung: kein Callable je Schild.
static func _red_light_text(text: String) -> bool:
	for word: String in SIGN_DANCER_WORDS:
		if text.contains(word):
			return true
	return false


## DACHTÄNZERIN (Pleasure District) für Strip Clubs, deren Front von der Kamera weg zeigt: Dort gibt es sonst weder
## Lichtschleuse noch Tafel noch Gehweg-Tänzerin. Projektorscheibe in der freiesten Dachecke (_free_roof_corner, die Ecke zur
## Kamera zuerst), nur auf Dächern, die nie begehbar werden (prüft der Aufrufer). Kind des KÖRPERS, nicht des Elternknotens
## wie die Gehweg-Tänzerin: Schnittansicht und Mouse-over blenden sie mit dem Haus aus, beim Einsturz verschwindet sie mit
## (destruction GLOW_HIDE) – am Elternknoten schwebte sie über dem aufgeschnittenen Haus bzw. über der Ruine. Deck-Navigation
## und schlankes Dach (Rooftop.deck_blockers, _shrink_in) gibt es auf diesen Dächern nie. Nur _grain (Salze 96–99), kein Licht.
const ROOF_DANCER_CHANCE := 0.85
const ROOF_DANCER_HEIGHT := 3.6
const ROOF_DANCER_INSET := 1.1    # Fußpunkt so weit von beiden Dachkanten (die Arme reichen ~0,95 m)
const ROOF_DANCER_CLEAR := 0.9    # so viel Luft zu Dachaufbauten genügt, die Ecke zur Kamera gewinnt
const ROOF_DANCER_MIN := 0.5      # weniger: lieber keine Figur als eine, die im Klimakasten steckt


func _add_roof_dancer(body: Node3D, size: Vector3, at: Vector3) -> void:
	if _grain(at, 96.0) >= ROOF_DANCER_CHANCE or Districts.at_position(at) != "vergnuegen" or not HoloDancer.available():
		return
	var corner := _free_roof_corner(body, size)
	if not corner.is_finite():
		return
	var node := Node3D.new()
	node.name = "HoloDachFigur"
	node.position = corner + Vector3(0.0, size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
	body.add_child(node)
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.55, 0.12), _ctx.materials.metal, Vector3(0.0, 0.06, 0.0)))
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.42, 0.05), _ctx.materials.emissive(_grain_neon(at, 97.0), 1.3),
		Vector3(0.0, 0.14, 0.0), false))
	var dancer := HoloDancer.create(node, ROOF_DANCER_HEIGHT, int(_grain(at, 98.0) * 4.0), _grain(at, 99.0) * HoloDancer.LOOP, 0.85)
	if dancer == null:
		body.remove_child(node)
		node.queue_free()
		return
	dancer.position = Vector3(0.0, 0.17, 0.0)
	dancer.rotation.y = PI / 4.0   # zur Kamera (+X/+Z)


## Freieste Dachecke (lokal zum Körper, y = 0), ROOF_DANCER_INSET von beiden Kanten – gemessen gegen alles, was schon über das
## Deck ragt (Klimakästen, Wassertank, Lüfter, Schüssel, Antenne; Werbung und Schilder kommen erst danach und hängen an der
## Fassade). Die erste Ecke mit ROOF_DANCER_CLEAR Luft gewinnt, in der Reihenfolge zur Kamera (+X/+Z) zuerst; sonst die
## freieste, unter ROOF_DANCER_MIN keine (Vector3.INF). Liest nur die Kinder, kein Wurf.
func _free_roof_corner(body: Node3D, size: Vector3) -> Vector3:
	var deck := size.y / 2.0 + Rooftop.DECK_HEIGHT
	var boxes: Array[AABB] = []
	for child in body.get_children():
		if child is GeometryInstance3D:
			var box: AABB = (child as Node3D).transform * (child as GeometryInstance3D).get_aabb()
			if box.end.y > deck + 0.05:   # die Dachplatte endet genau auf dem Deck
				boxes.append(box)
	var best := Vector3.INF
	var best_clear := ROOF_DANCER_MIN
	for c: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0)]:
		var p := Vector3(c.x * (size.x / 2.0 - ROOF_DANCER_INSET), 0.0, c.y * (size.z / 2.0 - ROOF_DANCER_INSET))
		var clear := INF
		for box: AABB in boxes:
			var dx := maxf(maxf(box.position.x - p.x, p.x - box.end.x), 0.0)
			var dz := maxf(maxf(box.position.z - p.z, p.z - box.end.z), 0.0)
			clear = minf(clear, sqrt(dx * dx + dz * dz))
		if clear >= ROOF_DANCER_CLEAR:
			return p
		if clear >= best_clear:
			best_clear = clear
			best = p
	return best


## Vergittertes Schaufenster: eine Leuchtscheibe mit fünf Stäben davor. Beim Ripperdoc ist sie grell und
## kalt (Operationslicht), beim Pfandhaus fast dunkel – dieselbe Geometrie, zwei verschiedene Häuser.
func _add_barred_window(body: Node3D, size: Vector3, normal: Vector3, glow: Color, energy: float) -> void:
	const PANE := Vector2(2.0, 1.3)
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	if half_side * 2.0 < PANE.x + 1.6 or size.y < 3.2:
		return
	# An die Seite gerückt: In der Mitte steht die Tür (_add_entrance).
	var mid := normal * (half_ext + 0.04) - tangent * (half_side - PANE.x / 2.0 - 0.5) \
		+ Vector3(0.0, -size.y / 2.0 + 1.75, 0.0)
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(PANE.x + 0.24, PANE.y + 0.24, 0.1, normal)),
		mats.roof, mid))
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(PANE.x, PANE.y, 0.06, normal)),
		mats.emissive(glow, energy), mid + normal * 0.06, false))
	var bar := MeshFactory.box(MeshFactory.wall_box(0.07, PANE.y + 0.2, 0.07, normal))
	for i in 5:
		body.add_child(MeshFactory.instance(bar, mats.metal, mid + normal * 0.13 + tangent * ((float(i) - 2.0) * 0.44)))


## Schmale Leuchtleiste über der Tür – das billigste Zeichen der Stadt und das einzige, das sich ein
## Ripperdoc leistet. Dünne Leisten brauchen HELLIGKEIT statt Breite; unter 0,2 m löst die halbe
## Renderauflösung sie ohnehin auf, darum 0,22 m hoch.
func _add_sign_bar(body: Node3D, size: Vector3, normal: Vector3, tint: Color) -> void:
	var span := MeshFactory.side_half_length(size, normal) * 2.0
	if size.y < 3.6 or span < 2.8:
		return
	var width := 3.0 if span > 4.6 else 2.0   # zwei feste Breiten, Begründung siehe SEG
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.22, 0.1, normal)),
		_ctx.materials.emissive(tint, 3.4),
		normal * (MeshFactory.facade_half_extent(size, normal) + 0.07) + Vector3(0.0, -size.y / 2.0 + 3.05, 0.0), false))


## LEUCHTSCHRIFT "CYBER LAB" auf der Traufe über der Haupttür (Nutzer 2026-10-12: „Zusatzteile kann man NUR in einem
## Gebäude namens CYBER LAB kaufen und einbauen“, dann „Das Labor ist ein GROSSES Gebäude“). Der Spieler muss das Labor
## FINDEN: Die Schrift steht als Aufsatzschild AUF der Dachkante, nicht an der Fassade – dort hängen die gewürfelten
## Ladenschilder, Ausleger und Neonstreifen des Stadtaufbaus (advertising_builder, 3,2–4,5 m), und eine zweite Schrift
## dazwischen wäre Zufall. Gebaut wie die Ladenschilder (dunkle Trägerplatte, leuchtender Rahmen, neon_label), nur ohne
## Würfel: feste Schrift, kein Licht (Regeln dieses Abschnitts) und nicht über _ad (die Stadtteil-Dimmung dürfte das Schild
## sonst abschalten). Schrift LAB_SIGN_PIXEL: gut 1 m Großbuchstabe, bei ZOOM_DEFAULT rund doppelt so groß wie ein
## Ladenschild; eine zu schmale Front verkleinert sie, statt sie über die Kante laufen zu lassen. Schrift und Rahmen tragen
## "keep_visible" (level_of_detail.gd): Das Labor soll man auch von weitem sehen, es gibt nur eine Handvoll davon.
##   offset:  Lage der Haupttür entlang der Fassade (die Schrift steht mittig darüber, geklemmt auf die Wand)
##   on_attic: Die Attika steht (_add_lab_parapet) – die Platte sitzt auf ihrer Leuchtkante, sonst auf der Dachplatte.
func _add_lab_sign(body: Node3D, size: Vector3, normal: Vector3, offset: float, tint: Color, on_attic: bool) -> void:
	const TEXT := "CYBER LAB"
	const FONT_SIZE := 64
	var span := MeshFactory.side_half_length(size, normal) * 2.0
	if span < 4.0 or size.y < 3.0:
		return
	var pixel_size := LAB_SIGN_PIXEL
	# text_width_em schätzt 0,6 em je Zeichen; die fette Schrift läuft in Großbuchstaben breiter – Reserve 15 %
	var text_width := AdvertisingBuilder.text_width_em(TEXT) * 1.15 * FONT_SIZE * pixel_size
	var room := span - 1.6
	if text_width > room:
		pixel_size *= room / text_width
		text_width = room
	var plate := Vector3(text_width + 0.6, FONT_SIZE * pixel_size * 1.3, 0.12)
	var tangent := normal.cross(Vector3.UP)
	var reach := maxf(span / 2.0 - plate.x / 2.0 - 0.2, 0.0)
	var t := clampf(offset, -reach, reach)
	# Unterkante: 0,1 m Fuß über der Leuchtkante der Attika bzw. über der Dachplatte
	var foot := size.y / 2.0 + Rooftop.DECK_HEIGHT + (LAB_ATTIC_HEIGHT + LAB_ATTIC_CAP if on_attic else 0.0)
	var y := foot + LAB_SIGN_FOOT + plate.y / 2.0
	# Auf der Wandflucht der Attika (LAB_ATTIC_THICKNESS breit, innen an der Fassade)
	var sign_node := ads.facade_anchor(body, "LabSign", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) - LAB_ATTIC_THICKNESS / 2.0) + tangent * t + Vector3(0.0, y, 0.0))
	sign_node.set_meta("text_sign", true)   # für clear_mega_front ein Textschild wie jedes andere
	sign_node.set_meta(Rooftop.KEEP_META, true)   # Dachkante: bleibt beim begehbaren Dach stehen, sperrt kein Deck
	sign_node.set_meta(LAB_SIGN_HALF_META, plate.x / 2.0)   # dahinter stellt _add_lab_roof nichts Hohes
	sign_node.add_child(MeshFactory.instance(MeshFactory.box(plate), _ctx.materials.roof, Vector3.ZERO))
	var frame := MeshFactory.instance(MeshFactory.box(plate + Vector3(0.16, 0.16, -0.04)),
		_ctx.materials.emissive(tint, LIT_STRIP), Vector3(0.0, 0.0, -0.03), false)
	frame.set_meta("keep_visible", true)
	sign_node.add_child(frame)
	# Zwei Füße zwischen Platte und Unterlage – sonst schwebt die Tafel 10 cm über der Kante
	for x: float in [-plate.x * 0.35, plate.x * 0.35]:
		sign_node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.2, LAB_SIGN_FOOT + 0.04, 0.12)), _ctx.materials.metal,
			Vector3(x, -plate.y / 2.0 - LAB_SIGN_FOOT / 2.0, 0.0)))
	var label := ads.neon_label(TEXT, FONT_SIZE, pixel_size, 12, tint)
	label.position = Vector3(0.0, 0.0, 0.07)
	label.set_meta("keep_visible", true)
	sign_node.add_child(label)


## ATTIKA des Cyber Labs: eine niedrige Mauer auf der Dachkante, oben eine durchgehende Leuchtkante im Grün-Cyan. Ein
## zweigeschossiger Bau ist aus der Spielkamera eine große dunkle Dachfläche; der leuchtende Umriss macht ihn zum Labor,
## lange bevor man die Schrift liest (Lichtsignatur, siehe building_types.gd). Die Mauer steht INNEN an der Fassade
## (LAB_ATTIC_THICKNESS), die Leuchtkante ist 0,22 m breit – schmaler löst die halbe Renderauflösung sie auf, und von
## oben zählt ihre Breite, nicht ihre Höhe. Die Wände entlang X laufen über die volle Länge, die entlang Z dazwischen: An
## den Ecken liegen so keine zwei Deckflächen übereinander (Z-Fighting). Keine eigene Kollision: Seit 2026-10-13 ist das
## Dach begehbar (Nutzer: „Vom Lab kommt man auch auf Dach mit dem Aufzug“) – die Attika ist dann seine Brüstung. Das Deck
## (rooftop.gd) baut nur noch den unsichtbaren Sockel an der Kante (Meta Rooftop.OWN_PARAPET_META am Körper), und Mauer
## wie Leuchtkante tragen Rooftop.KEEP_META: Das schlanke Dach schrumpft sie nicht weg, die Navigation zählt sie nicht.
func _add_lab_parapet(roof_body: Node3D, roof_size: Vector3, tint: Color) -> void:
	var mats := _ctx.materials
	var deck := roof_size.y / 2.0 + Rooftop.DECK_HEIGHT
	var glow := mats.emissive(tint, LIT_STRIP)
	roof_body.set_meta(Rooftop.OWN_PARAPET_META, true)
	for normal: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var half_ext := MeshFactory.facade_half_extent(roof_size, normal)
		var length := MeshFactory.side_half_length(roof_size, normal) * 2.0
		if absf(normal.z) > 0.0:
			length -= 2.0 * LAB_ATTIC_THICKNESS   # zwischen die Wände entlang X
		if length <= 0.0:
			continue
		var mid := normal * (half_ext - LAB_ATTIC_THICKNESS / 2.0)
		var wall := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, LAB_ATTIC_HEIGHT, LAB_ATTIC_THICKNESS, normal)),
			mats.roof, mid + Vector3(0.0, deck + LAB_ATTIC_HEIGHT / 2.0, 0.0))
		wall.set_meta(Rooftop.KEEP_META, true)
		roof_body.add_child(wall)
		var edge := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, LAB_ATTIC_CAP, 0.22, normal)),
			glow, mid + Vector3(0.0, deck + LAB_ATTIC_HEIGHT + LAB_ATTIC_CAP / 2.0, 0.0), false)
		edge.set_meta(Rooftop.KEEP_META, true)
		roof_body.add_child(edge)


## DACH DES CYBER LABS (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“). Ein Labor hat oben Technik,
## kein Wassertank-Gerümpel: Statt der gewürfelten Klimakästen (_add_roof keep_clear – ihre Würfe fallen trotzdem) stehen
## hier, alle in einem Träger "LabRoof" auf dem Deck:
##   - RÜCKKÜHLER an der Wand gegenüber dem Aufzug, auf der Seite weg vom Aufzug: je Gerät zwei Module mit dem Klimakasten-
##     Shader (jedes mit eigenem drehendem Lüfter) auf einem Stahlrahmen, auf großen Decks zwei Geräte;
##   - ABLUFTKAMINE der Abzüge in der hinteren Ecke der Aufzugsseite: drei Rohre auf einem Sockel, je ein Leuchtring im
##     Grün-Cyan des Labors – hohe Teile liest man aus der Spielkamera, die Farbe sagt „Labor“;
##   - ein ANTENNENMAST in der Ecke der Aufzugswand gegenüber dem Aufzug: Schüssel, Querträger, rotes Blinklicht wie die
##     Warnlichter der Stadt (nur Sichtbarkeit, kein Light3D);
##   - flache KABELTRASSEN vom Kühler zu den Kaminen und zum Mast (LAB_TRAY 0,1 m hoch – man steigt darüber);
##   - zwei ABLUFTPILZE an der Seitenwand der Aufzugsseite.
## FREI bleiben das Aufzugshaus samt Ausstieg (LAB_LIFT_APRON), der Gang von dort zur Deckmitte und die Deckmitte selbst
## (LAB_MIDDLE: Weg der Agenten und Landeplatz der Flugwagen – sky_cars prüft die Mitte zuerst). Ein Teil, das diese Flächen
## berührte (um Rooftop.NAV_INSET gewachsen) oder nicht aufs Deck passt, entfällt (_lab_free). Was höher als
## Rooftop.STEP_OVER ist, sperrt die Dachnavigation von selbst (Rooftop.deck_blockers liest den Körper), die Trassen nicht.
## Keine Kollision und kein Licht (Regeln dieses Abschnitts), kein Zug aus dem Stadt-RNG: Ecken und Seiten hängen am
## Aufzug, die Varianten an _grain(Position).
##   at:    Grundposition des Hauses (für _grain)
##   entry: Gebäudeeintrag (building_interiors.Entry) oder null, wenn das Haus nicht begehbar ist – dann gilt die +Z-Seite
##          als Aufzugswand und nur die Deckmitte bleibt frei.
func _add_lab_roof(body: StaticBody3D, size: Vector3, at: Vector3, entry: Object) -> void:
	var normal := Vector3.BACK
	var offset := 0.0
	var has_lift := false
	if entry != null:
		var lift: Dictionary = entry.get("lift")
		if not lift.is_empty():
			normal = entry.get("lift_normal")
			offset = float(entry.get("lift_offset"))
			has_lift = true
	var tangent := normal.cross(Vector3.UP)
	var a := MeshFactory.side_half_length(size, normal) - LAB_ATTIC_THICKNESS     # halbe Deckbreite entlang der Aufzugswand (u)
	var b := MeshFactory.facade_half_extent(size, normal) - LAB_ATTIC_THICKNESS   # halbe Decktiefe (v; +b = Aufzugswand)
	if a < 3.0 or b < 3.0:
		return
	var side := 1.0 if offset >= 0.0 else -1.0   # Seite des Aufzugs entlang der Wand; Kühler und Mast nehmen die andere
	# Freiflächen in Wandkoordinaten (Rect2 über u, v)
	var keep: Array[Rect2] = []
	var mid := Vector2(maxf(LAB_MIDDLE_MIN, a * LAB_MIDDLE), maxf(LAB_MIDDLE_MIN, b * LAB_MIDDLE))
	keep.append(Rect2(-mid, mid * 2.0))
	var exit_area := Rect2()
	if has_lift:
		var door := MeshFactory.facade_half_extent(size, normal) - Config.WALL_THICKNESS - InteriorFloors.LIFT_DEPTH
		exit_area = Rect2(offset - LAB_LIFT_SIDE, door - LAB_LIFT_APRON, LAB_LIFT_SIDE * 2.0, b - door + LAB_LIFT_APRON)
		keep.append(exit_area)
		keep.append(Rect2(offset - LAB_WALK_HALF, -mid.y, LAB_WALK_HALF * 2.0, b + mid.y))
	# Hinter der Leuchtschrift (_add_lab_sign, Meta LAB_SIGN_HALF_META) steht nichts Hohes: Sie soll frei vor dem Himmel
	# stehen, und ein Kamin dahinter läse sich als Teil der Schrift
	for child in body.get_children():
		if not (child is Node3D) or not child.has_meta(LAB_SIGN_HALF_META):
			continue
		var anchor := child as Node3D
		var half := float(anchor.get_meta(LAB_SIGN_HALF_META)) + 0.6
		var su := anchor.position.dot(tangent)
		var sv := anchor.position.dot(normal)
		var facing := Vector3(sin(anchor.rotation.y), 0.0, cos(anchor.rotation.y))
		# Streifen von der Schrift nach innen: an der Aufzugswand bzw. ihrer Gegenwand entlang u, an den Seitenwänden entlang v
		var inward_v := sv - LAB_SIGN_SHADOW if sv > 0.0 else sv
		var inward_u := su - LAB_SIGN_SHADOW if su > 0.0 else su
		if absf(facing.dot(normal)) > 0.5:
			keep.append(Rect2(su - half, inward_v, half * 2.0, LAB_SIGN_SHADOW))
		else:
			keep.append(Rect2(inward_u, sv - half, LAB_SIGN_SHADOW, half * 2.0))
	var mats := _ctx.materials
	var root := Node3D.new()
	root.name = "LabRoof"
	root.position = Vector3(0.0, size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
	body.add_child(root)
	var steel := mats.make(LAB_STEEL, 0.5, 0.45)
	var dark := mats.make(Color(0.07, 0.08, 0.09), 0.7, 0.4)
	var tint: Color = BuildingTypes.LAB_TINT

	# --- Rückkühler an der Rückwand, auf der Seite weg vom Aufzug ---
	var units := 2 if a >= LAB_CHILLER_TWO_FROM else 1
	var row := float(units) * LAB_CHILLER.x + float(units - 1) * LAB_CHILLER_GAP
	var v_row := -b + 0.15 + LAB_CHILLER.z / 2.0
	# erst ein Drittel zur Seite, sonst (Schrift an der Rückwand) bis in die Ecke
	var u_row := 0.0
	var chillers := false
	for reach: float in [minf(maxf(a * 0.35, row / 2.0 + 0.5), a - row / 2.0 - 0.6), a - row / 2.0 - 0.6]:
		u_row = -side * reach
		chillers = _lab_free(keep, a, b, u_row, v_row, row / 2.0, LAB_CHILLER.z / 2.0)
		if chillers:
			break
	if chillers:
		var module := MeshFactory.box(MeshFactory.wall_box(LAB_CHILLER.x / 2.0, LAB_CHILLER.y, LAB_CHILLER.z, normal))
		var frame := MeshFactory.box(MeshFactory.wall_box(LAB_CHILLER.x + 0.1, LAB_CHILLER_FRAME, LAB_CHILLER.z + 0.1, normal))
		for i in units:
			var u := u_row - row / 2.0 + LAB_CHILLER.x / 2.0 + float(i) * (LAB_CHILLER.x + LAB_CHILLER_GAP)
			root.add_child(MeshFactory.instance(frame, mats.metal, _lab_at(tangent, normal, u, v_row, LAB_CHILLER_FRAME / 2.0)))
			for k: float in [-0.25, 0.25]:
				root.add_child(MeshFactory.instance(module, _hvac_material(),
					_lab_at(tangent, normal, u + k * LAB_CHILLER.x, v_row, LAB_CHILLER_FRAME + LAB_CHILLER.y / 2.0)))

	# --- Abluftkamine in der hinteren Ecke der Aufzugsseite ---
	var u_stack := side * (a - LAB_STACK_BASE.x / 2.0 - 0.3)
	var v_stack := -b + 0.15 + LAB_STACK_BASE.z / 2.0
	var stacks := _lab_free(keep, a, b, u_stack, v_stack, LAB_STACK_BASE.x / 2.0, LAB_STACK_BASE.z / 2.0)
	if stacks:
		root.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LAB_STACK_BASE.x, LAB_STACK_BASE.y,
			LAB_STACK_BASE.z, normal)), mats.metal, _lab_at(tangent, normal, u_stack, v_stack, LAB_STACK_BASE.y / 2.0)))
		var ring := mats.emissive(tint, LIT_STRIP)
		var turn := int(_grain(at, 81.0) * 3.0)   # welches Rohr das höchste ist
		for i in LAB_STACK_HEIGHTS.size():
			var h: float = LAB_STACK_HEIGHTS[(i + turn) % LAB_STACK_HEIGHTS.size()]
			var u := u_stack + float(i - 1) * LAB_STACK_PITCH
			var y0 := LAB_STACK_BASE.y
			root.add_child(MeshFactory.instance(MeshFactory.cylinder(LAB_STACK_RADIUS, h), steel,
				_lab_at(tangent, normal, u, v_stack, y0 + h / 2.0)))
			# Leuchtring knapp unter der Mündung (0,22 m hoch: schmaler löst die halbe Renderauflösung ihn auf). keep_visible wie
			# die Schrift (level_of_detail.gd): Als Teil unter 1 m verschwände er ab 80 m, und gerade aus der Ferne sagt er „Labor“
			var glow := MeshFactory.instance(MeshFactory.cylinder(LAB_STACK_RADIUS + 0.03, 0.22), ring,
				_lab_at(tangent, normal, u, v_stack, y0 + h - 0.5), false)
			glow.set_meta("keep_visible", true)
			root.add_child(glow)
			# Ausblashaube: dunkle Scheibe auf 2 cm Abstand über der Mündung
			root.add_child(MeshFactory.instance(MeshFactory.cylinder(LAB_STACK_RADIUS + 0.08, 0.08), dark,
				_lab_at(tangent, normal, u, v_stack, y0 + h + 0.06)))

	# --- Antennenmast in der Ecke der Aufzugswand gegenüber dem Aufzug ---
	var u_mast := -side * (a - 0.9)
	var v_mast := b - 0.9
	var mast := _lab_free(keep, a, b, u_mast, v_mast, 0.45, 0.45)
	if mast:
		root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.6, 0.3, 0.6)), mats.metal,
			_lab_at(tangent, normal, u_mast, v_mast, 0.15)))
		root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.07, LAB_MAST_HEIGHT), mats.metal,
			_lab_at(tangent, normal, u_mast, v_mast, 0.3 + LAB_MAST_HEIGHT / 2.0)))
		root.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(1.0, 0.07, 0.07, normal)), mats.metal,
			_lab_at(tangent, normal, u_mast, v_mast, 0.3 + LAB_MAST_HEIGHT * 0.78)))
		# Schüssel auf halber Höhe an einem kurzen Arm zur Deckmitte, Blickrichtung aus der Position
		var dish_y := 0.3 + LAB_MAST_HEIGHT * 0.5
		root.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.06, 0.06, 0.45, normal)), mats.metal,
			_lab_at(tangent, normal, u_mast, v_mast - 0.22, dish_y)))
		var dish := MeshFactory.instance(MeshFactory.cylinder(0.45, 0.08), mats.make(Color(0.58, 0.58, 0.61), 0.6, 0.2),
			_lab_at(tangent, normal, u_mast, v_mast - 0.5, dish_y))
		dish.rotation = Vector3(deg_to_rad(-55.0), _grain(at, 82.0) * TAU, 0.0)
		root.add_child(dish)
		var beacon := MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), mats.emissive(Color(1.0, 0.16, 0.12), LIT_BEACON),
			_lab_at(tangent, normal, u_mast, v_mast, 0.3 + LAB_MAST_HEIGHT + 0.12), false)
		beacon.set_meta("keep_visible", true)   # wie die Leuchtringe: auch aus der Ferne
		root.add_child(beacon)
		_ctx.lights.add_blink(beacon, null, _grain(at, 83.0) * 2.0)

	# --- Kabeltrassen (flach): Kühler -> Kamine an der Rückwand, Kühler -> Ecke -> Mast an der Seitenwand ---
	if chillers:
		var tray_mat := mats.make(LAB_TRAY_COLOR, 0.7, 0.4)
		var v_tray := -b + 0.15 + LAB_TRAY.x / 2.0
		var u_near := u_row + side * row / 2.0      # Kühlerende zur Aufzugsseite
		var u_far := u_row - side * row / 2.0       # Kühlerende zur Mastseite
		if stacks:
			_lab_tray(root, tray_mat, tangent, normal, exit_area, u_near, u_stack - side * LAB_STACK_BASE.x / 2.0, v_tray, v_tray)
		if mast:
			# entlang der Rückwand bis in die Ecke, dann an der Seitenwand neben dem Mastfuß vorbei bis auf seine Höhe
			var u_side := -side * (a - 0.15 - LAB_TRAY.x / 2.0)
			_lab_tray(root, tray_mat, tangent, normal, exit_area, u_far, u_side - side * LAB_TRAY.x / 2.0, v_tray, v_tray)
			_lab_tray(root, tray_mat, tangent, normal, exit_area, u_side, u_side, v_tray + LAB_TRAY.x / 2.0, v_mast)

	# --- Abluftpilze an der Seitenwand der Aufzugsseite (variiert: einer oder zwei) ---
	var vent_body := MeshFactory.cylinder(LAB_VENT.x, LAB_VENT.y)
	var vent_cap := MeshFactory.cylinder(LAB_VENT.x + 0.14, 0.1)
	var vents: Array[float] = [-b * 0.15, b * 0.25]
	if _grain(at, 84.0) < 0.35:
		vents.resize(1)
	for v: float in vents:
		var u := side * (a - 0.15 - LAB_VENT.x - 0.14)
		if not _lab_free(keep, a, b, u, v, LAB_VENT.x + 0.14, LAB_VENT.x + 0.14):
			continue
		root.add_child(MeshFactory.instance(vent_body, mats.metal, _lab_at(tangent, normal, u, v, LAB_VENT.y / 2.0)))
		root.add_child(MeshFactory.instance(vent_cap, dark, _lab_at(tangent, normal, u, v, LAB_VENT.y + 0.05)))


## Punkt in Wandkoordinaten der Aufzugswand (u entlang, v zur Wand, y über dem Deck) – lokal zum Träger "LabRoof".
static func _lab_at(tangent: Vector3, normal: Vector3, u: float, v: float, y: float) -> Vector3:
	return tangent * u + normal * v + Vector3(0.0, y, 0.0)


## Steht ein Dachaufbau des Labors (Mitte u/v, halbe Maße hu/hv) frei? Er muss mit 5 cm Luft innerhalb der Attika bleiben
## und darf – um Rooftop.NAV_INSET gewachsen, so weit weicht ihm die Dachnavigation aus – keine Freifläche berühren.
static func _lab_free(keep: Array[Rect2], a: float, b: float, u: float, v: float, hu: float, hv: float) -> bool:
	if absf(u) + hu > a - 0.05 or absf(v) + hv > b - 0.05:
		return false
	var grow := Rooftop.NAV_INSET
	var area := Rect2(u - hu - grow, v - hv - grow, (hu + grow) * 2.0, (hv + grow) * 2.0)
	for free: Rect2 in keep:
		if free.intersects(area):
			return false
	return true


## Ein gerades Stück Kabeltrasse von (u0, v0) nach (u1, v1) – entweder entlang u (v0 == v1) oder entlang v (u0 == u1). Flach
## (LAB_TRAY), also keine Sperrfläche; es entfällt trotzdem, wenn es in den Ausstieg vor dem Aufzug liefe (exit_area, leer
## ohne Aufzug) oder kürzer als 0,5 m wäre. Darauf ein dunkles Kabelbündel, damit die Trasse von oben als Trasse liest
## und nicht als Fuge.
func _lab_tray(root: Node3D, mat: Material, tangent: Vector3, normal: Vector3, exit_area: Rect2,
		u0: float, u1: float, v0: float, v1: float) -> void:
	var along_u := absf(v1 - v0) < 0.001
	var length := absf(u1 - u0) if along_u else absf(v1 - v0)
	if length < 0.5:
		return
	var cu := (u0 + u1) / 2.0
	var cv := (v0 + v1) / 2.0
	var hu := length / 2.0 if along_u else LAB_TRAY.x / 2.0
	var hv := LAB_TRAY.x / 2.0 if along_u else length / 2.0
	if exit_area.has_area() and exit_area.intersects(Rect2(cu - hu, cv - hv, hu * 2.0, hv * 2.0)):
		return
	var dims := Vector3(length, LAB_TRAY.y, LAB_TRAY.x) if along_u else Vector3(LAB_TRAY.x, LAB_TRAY.y, length)
	var cable := Vector3(length, 0.05, LAB_TRAY.x - 0.12) if along_u else Vector3(LAB_TRAY.x - 0.12, 0.05, length)
	# dims sind (entlang u, Höhe, entlang v) – auf die Achsen des Körpers drehen wie wall_box mit der Aufzugswand
	root.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(dims.x, dims.y, dims.z, normal)), mat,
		_lab_at(tangent, normal, cu, cv, LAB_TRAY.y / 2.0)))
	root.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(cable.x, cable.y, cable.z, normal)),
		_ctx.materials.make(Color(0.05, 0.05, 0.06), 0.8, 0.2), _lab_at(tangent, normal, cu, cv, LAB_TRAY.y + 0.015), false))


## Die Nudelbar: warmes Licht hinter dem Tresen und eine Reihe Lampions. Kein eigenes Vordach – die Markise
## baut bereits _add_entrance, und zwei Markisen übereinander wären nur Z-Fighting.
## Ein Haus von 3 m Höhe hat darunter kaum Platz: Alles hier bleibt unter 2,7 m.
func _add_noodle_front(body: Node3D, size: Vector3, normal: Vector3) -> void:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var span := MeshFactory.side_half_length(size, normal) * 2.0
	if span < 2.6:
		return
	var width := 3.0 if span > 4.6 else 2.0
	# TRESENBAND, nicht Fensterfläche: Auf Türhöhe (Mitte 1,45 m) schnitt das Band mitten durch das Türblatt
	# aus _add_entrance. Jetzt liegt es auf Tresenhöhe, und seine Vorderkante (half_ext + 0.04) bleibt HINTER
	# Türrahmen (bis +0,06) und Türblatt (bis +0,11): Wo die Tür steht, verdeckt sie das Band, statt es zu
	# durchstoßen – und keine zwei Flächen liegen deckungsgleich.
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, 0.55, 0.06, normal)),
		mats.emissive(Color(1.0, 0.72, 0.38), LIT_SURFACE),
		normal * (half_ext + 0.01) + Vector3(0.0, -size.y / 2.0 + 0.75, 0.0), false))
	_add_lanterns(body, normal * (half_ext + 0.5) + Vector3(0.0, -size.y / 2.0 + 2.3, 0.0), tangent, width)


## LADENSCHRIFT eines kleinen Typs (Nutzer 2026-10-13: „führe kleine Gebäude wie ein Nudelrestaurant und ein PFANDHAUS ein“ –
## im Pfandhaus verkauft man Waffen, also muss man es finden): "PAWNSHOP" bzw. "NOODLE BAR" auf einer Tafel ÜBER DER TRAUFE,
## mittig über der Haupttür (auf die Wand geklemmt). Gebaut wie die Schrift des Cyber Labs (_add_lab_sign: dunkle Trägerplatte,
## leuchtender Rahmen, neon_label, kein Würfel, kein Licht), aber VOR der Fassade statt auf der Dachkante: Kleine Läden haben
## manchmal ein begehbares Dach, und auf der Dachkante stünde die Tafel in dessen Brüstung. Darunter liegen Markise und
## Lampions des Eingangs, gewürfelte Ladenschilder weichen in _finish (_clear_shop_sign_clash).
##   offset:   Lage der Haupttür entlang der Fassade
##   findable: auch von weitem sichtbar (keep_visible – nur das Pfandhaus; Nudelbars gibt es viele)
##   back:     die Schrift auch auf der Rückseite (dunkle Platte hinter dem Leuchtrahmen, Schrift gedreht) – für eine Front, die
##             von der Kamera weg zeigt, ohne zweite Tafel; von hinten sah man sonst nur ein leuchtendes Rechteck
func _add_shop_sign(body: Node3D, size: Vector3, normal: Vector3, offset: float, text: String, tint: Color, findable: bool,
		back := false) -> void:
	const FONT_SIZE := 64
	var span := MeshFactory.side_half_length(size, normal) * 2.0
	if span < 2.4 or size.y < 3.0:
		return
	var pixel_size := SHOP_SIGN_PIXEL
	# text_width_em schätzt 0,6 em je Zeichen; die fette Schrift läuft in Großbuchstaben breiter – Reserve 15 % (wie beim Labor)
	var text_width := AdvertisingBuilder.text_width_em(text) * 1.15 * FONT_SIZE * pixel_size
	var room := span - 0.9
	if text_width > room:
		pixel_size *= room / text_width
		text_width = room
	var plate := Vector3(text_width + 0.4, FONT_SIZE * pixel_size * 1.35, 0.1)
	var tangent := normal.cross(Vector3.UP)
	var reach := maxf(span / 2.0 - plate.x / 2.0 - 0.25, 0.0)
	var t := clampf(offset, -reach, reach)
	var y := size.y / 2.0 + SHOP_SIGN_GAP + plate.y / 2.0
	var sign_node := ads.facade_anchor(body, "ShopSign", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) + SHOP_SIGN_OUT) + tangent * t + Vector3(0.0, y, 0.0))
	sign_node.add_child(MeshFactory.instance(MeshFactory.box(plate), _ctx.materials.roof, Vector3.ZERO))
	var frame := MeshFactory.instance(MeshFactory.box(plate + Vector3(0.14, 0.14, -0.04)),
		_ctx.materials.emissive(tint, LIT_STRIP), Vector3(0.0, 0.0, -0.03), false)
	sign_node.add_child(frame)
	# Zwei Halter von der Unterkante der Tafel an der Wand hinab – sonst schwebte sie über der Traufe
	var bracket := MeshFactory.box(Vector3(0.12, SHOP_SIGN_BRACKET + SHOP_SIGN_GAP, 0.08))
	for x: float in [-plate.x * 0.35, plate.x * 0.35]:
		sign_node.add_child(MeshFactory.instance(bracket, _ctx.materials.metal,
			Vector3(x, -plate.y / 2.0 - (SHOP_SIGN_BRACKET + SHOP_SIGN_GAP) / 2.0, -SHOP_SIGN_OUT / 2.0)))
	var label := ads.neon_label(text, FONT_SIZE, pixel_size, 12, tint)
	label.position = Vector3(0.0, 0.0, 0.06)
	sign_node.add_child(label)
	if findable:
		frame.set_meta("keep_visible", true)
		label.set_meta("keep_visible", true)
	if back:
		# Der Leuchtrahmen reicht hinten bis -0,06: eine dunkle Platte (so groß wie die vordere) dahinter, die Schrift davor
		sign_node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(plate.x, plate.y, 0.02)), _ctx.materials.roof,
			Vector3(0.0, 0.0, -0.075)))
		var rear := ads.neon_label(text, FONT_SIZE, pixel_size, 12, tint)
		rear.position = Vector3(0.0, 0.0, -0.095)
		rear.rotation.y = PI
		sign_node.add_child(rear)
		if findable:
			rear.set_meta("keep_visible", true)
	# Fläche der Schrift (samt Rahmen und Haltern) für _clear_shop_sign_clash – lokal: entlang der Fassade, Höhe
	var spots: Array = body.get_meta(SHOP_SIGN_META) if body.has_meta(SHOP_SIGN_META) else []
	var half := plate.x / 2.0 + 0.07
	var bottom := y - plate.y / 2.0 - SHOP_SIGN_BRACKET - SHOP_SIGN_GAP
	spots.append({"normal": normal, "wall": MeshFactory.facade_half_extent(size, normal),
		"rect": Rect2(t - half, bottom, 2.0 * half, y + plate.y / 2.0 + 0.07 - bottom)})
	body.set_meta(SHOP_SIGN_META, spots)


## DREI GOLDENE KUGELN, das alte Zunftzeichen der Pfandleiher (Nutzer 2026-10-13: „nenn es Pfandhaus“): ein kurzer Ausleger an der
## Ecke gegenüber dem Gitterfenster (_add_barred_window sitzt links, die Kugeln rechts), knapp unter der Traufe, darunter zwei Kugeln
## nebeneinander und eine darunter. Altgold, schwach leuchtend – das Pfandhaus bleibt der dunkle Laden der Straße. Unter dem
## Ausleger hängt nichts in die Markise: Die Tür steht höchstens 1,8 m vor der Ecke, die Markise reicht 1,3 m zur Seite.
func _add_pawn_balls(body: Node3D, size: Vector3, normal: Vector3) -> void:
	const BALL := 0.14
	const ARM := 0.7
	var half_side := MeshFactory.side_half_length(size, normal)
	if half_side * 2.0 < 3.0 or size.y < 3.4:
		return
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var along := tangent * (half_side - 0.3)
	var arm_y := -size.y / 2.0 + minf(3.35, size.y - 0.25)
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.06, 0.06, ARM, normal)), mats.metal,
		along + normal * (half_ext + ARM / 2.0) + Vector3(0.0, arm_y, 0.0)))
	var gold := mats.emissive(BuildingTypes.PAWN_TINT, 1.1)
	var ball := MeshFactory.sphere(BALL, BALL * 2.0)
	var hang := along + normal * (half_ext + ARM - 0.12) + Vector3(0.0, arm_y, 0.0)
	var spots: Array[Vector3] = [tangent * (-BALL * 1.05) + Vector3(0.0, -0.2, 0.0), tangent * (BALL * 1.05) + Vector3(0.0, -0.2, 0.0),
		Vector3(0.0, -0.2 - BALL * 1.8, 0.0)]
	body.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.03, 0.06, 0.03)), mats.metal, hang + Vector3(0.0, -0.05, 0.0)))
	for spot: Vector3 in spots:
		body.add_child(MeshFactory.instance(ball, gold, hang + spot, false))


## Gewürfelte TEXTSCHILDER (advertising_builder.text_sign, Meta "text_sign"), die an derselben Front in die Ladenschrift ragen,
## weichen ihr (bei einem eingeschossigen Laden steht das gewürfelte Schild genau auf der Traufe). Geräumt wird erst hier, nach
## allen Würfen dieses Hauses – die Zufallsfolge des Stadtaufbaus bleibt, nur das Ergebnis verschwindet (wie facade_screen).
## Nur Häuser mit Ladenschrift (Meta SHOP_SIGN_META); queue_free, NIE free() (siehe advertising_builder.facade_screen).
func _clear_shop_sign_clash(body: StaticBody3D) -> void:
	if not body.has_meta(SHOP_SIGN_META):
		return
	for spot: Dictionary in body.get_meta(SHOP_SIGN_META):
		var normal: Vector3 = spot["normal"]
		var tangent := normal.cross(Vector3.UP)
		var rect: Rect2 = spot["rect"]
		for child in body.get_children():
			if not (child is Node3D) or not child.has_meta("text_sign") or not is_instance_valid(child):
				continue
			var anchor := child as Node3D
			var box := AABB()
			var found := false
			for part in anchor.get_children():
				if part is MeshInstance3D:
					var span := anchor.transform * (part as MeshInstance3D).transform * (part as MeshInstance3D).get_aabb()
					box = span if not found else box.merge(span)
					found = true
			if not found:
				continue
			# Lage auf DIESER Front: ganz vor ihrer Flucht (ein Schild an der Nachbarwand liegt im Grundriss dieser Achse)
			var wall := float(spot["wall"])
			var out := _axis_span(box, normal)
			if out.x < wall - 0.05:
				continue
			var along := _axis_span(box, tangent)
			var sign_rect := Rect2(along.x, box.position.y, along.y - along.x, box.size.y)
			if sign_rect.intersects(rect.grow(0.05)):
				body.remove_child(anchor)
				anchor.queue_free()


## Ausdehnung einer AABB entlang einer Achsrichtung (±X/±Z): Vector2(kleinster, größter Wert von p · axis)
static func _axis_span(box: AABB, axis: Vector3) -> Vector2:
	var a := box.position.dot(axis)
	var b := box.end.dot(axis)
	return Vector2(minf(a, b), maxf(a, b))


## Offene Front der Spielhalle: viele kleine Leuchtfelder in verschiedenen Farben statt einer Scheibe.
## Aus der Entfernung ist das ein unruhiger bunter Streifen – genau der Eindruck, den eine Spielhalle macht.
## Die Felder stehen weit genug vor der Wand, um nicht mit dem Schaufenster (_add_shopfront) zu streiten.
func _add_arcade_front(body: Node3D, size: Vector3, sides: Array, at: Vector3) -> void:
	const CAB := 0.95            # Breite eines Feldes: ein Automat
	var mats := _ctx.materials
	var bottom := -size.y / 2.0
	for normal: Vector3 in sides:
		var tangent := normal.cross(Vector3.UP)
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var count := int((MeshFactory.side_half_length(size, normal) * 2.0 - 1.0) / CAB)
		var dark := MeshFactory.box(MeshFactory.wall_box(CAB - 0.12, 1.9, 0.12, normal))
		var panel := MeshFactory.box(MeshFactory.wall_box(CAB - 0.22, 1.5, 0.07, normal))
		for i in count:
			var mid := tangent * ((float(i) - float(count - 1) / 2.0) * CAB) \
				+ normal * (half_ext + 0.16) + Vector3(0.0, bottom + 1.5, 0.0)
			body.add_child(MeshFactory.instance(dark, mats.roof, mid))
			body.add_child(MeshFactory.instance(panel,
				mats.emissive(_grain_neon(at, 70.0 + float(i)), LIT_SURFACE), mid + normal * 0.07, false))
