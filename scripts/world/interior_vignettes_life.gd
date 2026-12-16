extends RefCounted
## interior_vignettes_life.gd – SZENEN ("Vignetten") für die sechs Nutzungen, in denen gelebt, gefeiert, gekauft
## und geheilt wird: flat, bar, club, shop, verkauf, klinik.
##
## WARUM ES DAS GIBT: Eine 2800-m²-Etage war EIN Raster aus demselben Möbel in derselben Ausrichtung ("so viele
## tische? lieblos ist das"). interior_zones.gd schneidet große Zellen deshalb in Zonen mit freien Gassen und
## ruft für jede Zone furnish(f, zone, key) auf – hier steht, was in einer Zone passiert. Jede Szene ist ein
## kleiner entworfener Ort (7 bis 16 m Kantenlänge, manchmal nur 4 m) mit EINEM Hauptdarsteller, zwei bis drei
## Nebenrollen und etwas Kleinkram, und sie unterscheidet sich von ihren Geschwistern in dem, was die Kamera
## aus 12 bis 70 m bei 50° Neigung, halber Auflösung und 40 Farben überhaupt liest:
##   FARBBLÖCKE am Boden (Tatami, Tanzkacheln, Fliesen, Gummimatten), SILHOUETTEN verschiedener Höhe (Traverse,
##   Kapselstapel, Torii, MRT-Röhre), LEUCHTAKZENTE (Neon, LED-Leisten, Bildschirme in zwei bis drei Farben,
##   Hologramme), NEGATIVRAUM (Tanzfläche, Gasse vor dem Tresen) und ASYMMETRIE (gespiegelte Grundrisse).
## Innerhalb einer Szene würfelt f.rng Ausrichtung, Stückzahlen, optionale Requisiten, Spiegelung und zwei bis
## drei Materialvarianten – zwei Zonen mit demselben Schlüssel sehen also verwandt, aber nicht gleich aus.
##
## VERTRAG (siehe interior_zones.gd): THEMES und furnish(), sonst nichts. Das Floor-Objekt f kommt UNGETYPT
## (niemand darf interior_kit.gd vorladen, zyklische preloads brechen). Benutzt wird nur seine Stellplatz-API:
## at_wall / island / raster / wall_run liefern Stellplätze, put() setzt ALLE Meshes eines Möbels auf EINEN
## Stellplatz (der Piece-Knoten wird umgerannt und zerschossen), add() legt begehbare Bodenflächen. Als Zelle
## bekommt die API immer die Zone oder ein Rechteck INNERHALB der Zone (_strip/_rest) – damit steht nichts in
## Aufzug, Türvorplatz oder Nachbarzone, und trotzdem lässt sich ein Grundriss KOMPONIEREN statt würfeln.
##
## REGELN, die hier überall gelten:
##   - gewürfelt wird nur aus f.rng; vor jedem Möbel fragt der Stellplatz-Helfer f.fit() nach dem Mesh-Budget
##   - feste Maße (Konstanten) oder auf 0,5 m gerastete Längen: MeshFactory teilt Meshes nach exakten Maßen
##   - kein Light3D: Alles, was leuchtet, ist Emission. Flächen ab etwa 0,5 m² nehmen _area() (1,5) oder
##     PANEL_GLOW (2,0); die 3,0 von palette["neon"] und ["led_*"] ist nur für Leisten und Lämpchen
##   - Leuchtleisten ab 1 m Länge sind mindestens 0,2 m breit, Leuchtringe haben 0,2 m Rohr: Dünneres zerlegt
##     die halbe Renderauflösung in wandernde Punkte. Leisten AUF einer Fläche liegen flach (die Oberseite sieht
##     die Kamera aus jeder Richtung), Leisten AN einer Wand stehen hochkant
##   - Hologramme, Lichtkegel und Projektionen sind Geister (siehe _put): Sie heben die Oberkante nicht
##   - feste Teile enden unter SOLID_TOP_MAX (2,9 m), nur Hologramme schweben höher
##   - höchstens EIN neues ShaderMaterial (Hologramm/Projektion) je furnish()-Aufruf, in der Zone wiederverwendet
##   - die Klinik bleibt kaltweiß/cyan: keine warme Neonfarbe, keine Palette "warm"
##   - Stellflächen ab 1 m² werden beim Aufrufer zu Kollisionsquadern: Möbel bleiben darum einzelne Stücke mit
##     Luft dazwischen; Tanzflächen, Tatami und Fliesen liegen als add()-Flächen begehbar am Boden
##
## Gemessen (Autoload-Test, jede Szene einzeln, Zonen 4x6 / 8x8 / 10x14 / 16x16, je 5 Seeds): siehe die
## Tabelle am Dateiende.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")

## Szenenkatalog je Nutzung. weight = Häufigkeit, min_side = kleinste Zonenkante, ab der die Szene wirkt
## (darunter baut sie trotzdem etwas Sinnvolles), max_share = größter Anteil an der Etagenfläche (eine Etage
## nur aus Waschsalons wäre wieder ein Raster), accent = Palettenschlüssel für Zonenkante und Bodenfleck.
## shop und verkauf teilen sich Szenen: Der Laden an der Ecke ist ein Ausschnitt des Kaufhauses.
## Der ERSTE Eintrag je Nutzung ist ihre Handschrift – der Zonenplaner setzt ihn auf jeder Etage mindestens
## einmal, und zwar in die größte passende Zone (Sofagrube, Tresen, Tanzfläche, Mode, Bettenbucht).
const THEMES := {
	"flat": [
		{"key": "flat_sofa_pit", "weight": 1.4, "min_side": 5.0, "max_share": 0.35, "accent": "neon"},
		{"key": "flat_kitchen", "weight": 1.2, "min_side": 4.0, "max_share": 0.3, "accent": "warm"},
		{"key": "flat_capsules", "weight": 1.1, "min_side": 5.0, "max_share": 0.4, "accent": "led_amber"},
		{"key": "flat_futon", "weight": 0.9, "min_side": 4.0, "max_share": 0.3, "accent": "warm"},
		{"key": "flat_hydro", "weight": 0.8, "min_side": 5.0, "max_share": 0.3, "accent": "led_green"},
		{"key": "flat_gamer", "weight": 1.0, "min_side": 4.0, "max_share": 0.25, "accent": "neon"},
		{"key": "flat_workshop", "weight": 0.8, "min_side": 4.0, "max_share": 0.25, "accent": "led_amber"},
		{"key": "flat_laundry", "weight": 0.6, "min_side": 4.0, "max_share": 0.2, "accent": "glass"},
		{"key": "flat_shrine", "weight": 0.5, "min_side": 5.0, "max_share": 0.15, "accent": "neon"},
		{"key": "flat_bath", "weight": 0.7, "min_side": 4.0, "max_share": 0.2, "accent": "glass"},
	],
	"bar": [
		{"key": "bar_counter", "weight": 1.6, "min_side": 5.0, "max_share": 0.4, "accent": "neon"},
		{"key": "bar_booths", "weight": 1.2, "min_side": 4.0, "max_share": 0.35, "accent": "warm"},
		{"key": "bar_pool", "weight": 0.9, "min_side": 5.0, "max_share": 0.3, "accent": "led_green"},
		{"key": "bar_stage", "weight": 1.0, "min_side": 6.0, "max_share": 0.3, "accent": "neon"},
		{"key": "bar_pachinko", "weight": 0.9, "min_side": 4.0, "max_share": 0.3, "accent": "led_amber"},
		{"key": "bar_sake", "weight": 0.7, "min_side": 4.0, "max_share": 0.25, "accent": "warm"},
		{"key": "bar_vip", "weight": 0.7, "min_side": 5.0, "max_share": 0.2, "accent": "neon"},
		{"key": "bar_izakaya", "weight": 0.9, "min_side": 5.0, "max_share": 0.3, "accent": "warm"},
	],
	"club": [
		{"key": "club_dancefloor", "weight": 1.5, "min_side": 6.0, "max_share": 0.4, "accent": "dance_c"},
		{"key": "club_stage", "weight": 1.3, "min_side": 6.0, "max_share": 0.3, "accent": "neon"},
		{"key": "club_dj", "weight": 1.1, "min_side": 5.0, "max_share": 0.25, "accent": "neon"},
		{"key": "club_cages", "weight": 0.9, "min_side": 5.0, "max_share": 0.25, "accent": "neon"},
		{"key": "club_vip", "weight": 0.9, "min_side": 5.0, "max_share": 0.25, "accent": "warm"},
		{"key": "club_chill", "weight": 0.8, "min_side": 4.0, "max_share": 0.25, "accent": "dance_c"},
		{"key": "club_bar", "weight": 1.0, "min_side": 5.0, "max_share": 0.25, "accent": "neon"},
		{"key": "club_holo", "weight": 1.0, "min_side": 5.0, "max_share": 0.3, "accent": "neon"},
	],
	"shop": [
		{"key": "shop_fashion", "weight": 1.2, "min_side": 4.0, "max_share": 0.4, "accent": "neon"},
		{"key": "shop_electronics", "weight": 1.2, "min_side": 4.0, "max_share": 0.4, "accent": "screen"},
		{"key": "shop_holo_pedestals", "weight": 1.0, "min_side": 4.0, "max_share": 0.3, "accent": "neon"},
		{"key": "shop_cosmetics", "weight": 0.8, "min_side": 4.0, "max_share": 0.3, "accent": "warm"},
		{"key": "shop_shoes", "weight": 0.8, "min_side": 4.0, "max_share": 0.3, "accent": "glass"},
		{"key": "shop_toys", "weight": 0.7, "min_side": 5.0, "max_share": 0.3, "accent": "led_green"},
		{"key": "shop_cyberware", "weight": 1.0, "min_side": 4.0, "max_share": 0.35, "accent": "led_amber"},
		{"key": "shop_vending", "weight": 0.8, "min_side": 4.0, "max_share": 0.3, "accent": "fridge"},
	],
	"verkauf": [
		{"key": "shop_fashion", "weight": 1.5, "min_side": 5.0, "max_share": 0.3, "accent": "neon"},
		{"key": "shop_electronics", "weight": 1.3, "min_side": 5.0, "max_share": 0.25, "accent": "screen"},
		{"key": "shop_holo_pedestals", "weight": 1.0, "min_side": 4.0, "max_share": 0.2, "accent": "neon"},
		{"key": "shop_cosmetics", "weight": 1.0, "min_side": 5.0, "max_share": 0.2, "accent": "warm"},
		{"key": "shop_foodcourt", "weight": 1.1, "min_side": 6.0, "max_share": 0.25, "accent": "led_amber"},
		{"key": "shop_checkout", "weight": 0.8, "min_side": 5.0, "max_share": 0.15, "accent": "glass"},
		{"key": "shop_escalator", "weight": 0.7, "min_side": 7.0, "max_share": 0.15, "accent": "glass"},
		{"key": "shop_shoes", "weight": 0.9, "min_side": 4.0, "max_share": 0.2, "accent": "glass"},
		{"key": "shop_toys", "weight": 0.8, "min_side": 5.0, "max_share": 0.2, "accent": "led_green"},
		{"key": "shop_cyberware", "weight": 0.9, "min_side": 4.0, "max_share": 0.2, "accent": "led_amber"},
		{"key": "shop_promo", "weight": 0.7, "min_side": 6.0, "max_share": 0.15, "accent": "neon"},
		{"key": "shop_vending", "weight": 0.6, "min_side": 4.0, "max_share": 0.15, "accent": "fridge"},
	],
	"klinik": [
		{"key": "klinik_ward", "weight": 1.5, "min_side": 5.0, "max_share": 0.4, "accent": "cold"},
		{"key": "klinik_icu", "weight": 1.0, "min_side": 5.0, "max_share": 0.3, "accent": "slit"},
		{"key": "klinik_station", "weight": 0.9, "min_side": 4.0, "max_share": 0.2, "accent": "cold"},
		{"key": "klinik_waiting", "weight": 1.0, "min_side": 5.0, "max_share": 0.25, "accent": "glass"},
		{"key": "klinik_or", "weight": 0.9, "min_side": 5.0, "max_share": 0.25, "accent": "slit"},
		{"key": "klinik_mri", "weight": 0.7, "min_side": 5.0, "max_share": 0.2, "accent": "slit"},
		{"key": "klinik_pharmacy", "weight": 0.8, "min_side": 4.0, "max_share": 0.25, "accent": "fridge"},
		{"key": "klinik_ripper", "weight": 0.9, "min_side": 4.0, "max_share": 0.25, "accent": "slit"},
		{"key": "klinik_rehab", "weight": 0.7, "min_side": 5.0, "max_share": 0.25, "accent": "glass"},
		{"key": "klinik_morgue", "weight": 0.5, "min_side": 4.0, "max_share": 0.15, "accent": "cold"},
	],
}

const SIDES_2D := [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]
const FLOOR_TOP := 0.03              # Oberkante des Fußbodens (dieselbe Zahl wie in interior_kit.gd)
## Bodenflächen der Szenen liegen 2 cm über dem Boden: über dem Zonenfleck des Zonierers, ohne Z-Flimmern.
const PATCH_LIFT := 0.02
## "Unendlicher" Rasterabstand: raster()/wall_run() setzen damit genau EINEN Platz – und zwar mittig, weil
## beide ihre Reihen zentrieren. So entsteht aus der Würfel-API ein Kompositionswerkzeug (Mitte der Zone,
## Mitte einer Wand), ohne je einen Stellplatz von Hand zu bauen.
const FAR := Vector2(100.0, 100.0)

## Polsterfarben der Wohnszenen (Petrol, Senf, Weinrot, Schiefer) und die kalten Farben der Klinik.
const SOFA_COLORS := [Color(0.16, 0.42, 0.46), Color(0.72, 0.5, 0.16), Color(0.5, 0.16, 0.22), Color(0.3, 0.3, 0.42)]
const COLD_COLORS := [Color(0.35, 0.85, 1.0), Color(0.3, 1.0, 0.85), Color(0.82, 0.92, 1.0)]
const TATAMI_A := Color(0.62, 0.6, 0.36)
const TATAMI_B := Color(0.54, 0.56, 0.32)
const LACQUER := Color(0.75, 0.12, 0.1)   # Torii-Rot, Laternen, Lackmöbel
const AMBER := Color(1.0, 0.55, 0.1)      # Farbe von palette["led_amber"] – für Flächen mit eigener Energie
const ICE := Color(0.75, 0.95, 1.0)       # Farbe von palette["fridge"]
const CANDLE := Color(1.0, 0.75, 0.45)    # Farbe von palette["warm"]
const AREA_GLOW := 1.5                    # siehe _area
const PANEL_GLOW := 2.0                   # senkrechte Leuchtfront ab etwa 0,8 m²
## Feste Teile enden hier: Die Etage ist 3 m hoch (Config.FLOOR_HEIGHT), der Kollisionsquader eines Stücks reicht
## bis zu seiner Oberkante und darf nicht in die Etage darüber ragen. Nur Hologramme (ghost) schweben höher.
const SOLID_TOP_MAX := 2.9

## Inhalte der Projektions-Shader (shaders/holo_content.gdshaderinc).
const CONTENT_PORTRAIT := 0
const CONTENT_PRODUCT := 1
const CONTENT_LOGO := 2
const CONTENT_TICKER := 3
const CONTENT_EYE := 4
const CONTENT_DANCER := 5
const CONTENT_HEART := 6


## Richtet EINE Zone mit der Szene key ein. Unbekannte Schlüssel bauen nichts (der Zonierer darf Schlüssel
## anderer Dateien durchreichen, ohne dass hier etwas bricht).
static func furnish(f, zone: Rect2, key: String) -> void:
	match key:
		"flat_kitchen": _flat_kitchen(f, zone)
		"flat_sofa_pit": _flat_sofa_pit(f, zone)
		"flat_capsules": _flat_capsules(f, zone)
		"flat_futon": _flat_futon(f, zone)
		"flat_hydro": _flat_hydro(f, zone)
		"flat_gamer": _flat_gamer(f, zone)
		"flat_workshop": _flat_workshop(f, zone)
		"flat_laundry": _flat_laundry(f, zone)
		"flat_shrine": _flat_shrine(f, zone)
		"flat_bath": _flat_bath(f, zone)
		"bar_counter": _bar_counter(f, zone)
		"bar_booths": _bar_booths(f, zone)
		"bar_pool": _bar_pool(f, zone)
		"bar_stage": _bar_stage(f, zone)
		"bar_pachinko": _bar_pachinko(f, zone)
		"bar_sake": _bar_sake(f, zone)
		"bar_vip": _bar_vip(f, zone)
		"bar_izakaya": _bar_izakaya(f, zone)
		"club_stage": _club_stage(f, zone)
		"club_dj": _club_dj(f, zone)
		"club_dancefloor": _club_dancefloor(f, zone)
		"club_cages": _club_cages(f, zone)
		"club_vip": _club_vip(f, zone)
		"club_chill": _club_chill(f, zone)
		"club_bar": _club_bar(f, zone)
		"club_holo": _club_holo(f, zone)
		"shop_fashion": _shop_fashion(f, zone)
		"shop_electronics": _shop_electronics(f, zone)
		"shop_holo_pedestals": _shop_holo_pedestals(f, zone)
		"shop_cosmetics": _shop_cosmetics(f, zone)
		"shop_foodcourt": _shop_foodcourt(f, zone)
		"shop_checkout": _shop_checkout(f, zone)
		"shop_escalator": _shop_escalator(f, zone)
		"shop_shoes": _shop_shoes(f, zone)
		"shop_toys": _shop_toys(f, zone)
		"shop_cyberware": _shop_cyberware(f, zone)
		"shop_promo": _shop_promo(f, zone)
		"shop_vending": _shop_vending(f, zone)
		"klinik_ward": _klinik_ward(f, zone)
		"klinik_icu": _klinik_icu(f, zone)
		"klinik_station": _klinik_station(f, zone)
		"klinik_waiting": _klinik_waiting(f, zone)
		"klinik_or": _klinik_or(f, zone)
		"klinik_mri": _klinik_mri(f, zone)
		"klinik_pharmacy": _klinik_pharmacy(f, zone)
		"klinik_ripper": _klinik_ripper(f, zone)
		"klinik_rehab": _klinik_rehab(f, zone)
		"klinik_morgue": _klinik_morgue(f, zone)


# ==============================================================================
#  WERKZEUG: Meshes setzen, Stellplätze komponieren, Zonen schneiden
# ==============================================================================

## EINZIGE Stelle, die Floor.put() ruft. Alles mit Hologramm- oder Projektionsmaterial (ShaderMaterial: Motiv,
## Lichtkegel, stehende und liegende Projektion) ist ein GEIST (ghost): Es hängt am Stück und fällt mit ihm, hebt
## aber seine Oberkante nicht. Bis zu dieser Oberkante baut combat/props.gd den Kollisionsquader und die
## Trefferhöhe – ohne ghost wurde aus einem 0,24 m flachen Projektorteller ein 3,2 m hohes Hindernis, und die
## Tresen-Projektion ragte mit 4,5 m als Kollision in die Etage darüber (gemessen: 7 bis 37 solche Stücke je
## 53-m-Halle, zwei davon nur durch ihr Hologramm "schwer"). Die Regel hängt am MATERIAL statt an jedem Aufruf,
## damit eine neue Szene sie nicht vergessen kann.
static func _put(f, mesh: Mesh, mat: Material, s: Dictionary, at: Vector3, lying := false) -> void:
	f.put(mesh, mat, s, at, lying, mat is ShaderMaterial)


static func _b(f, s: Dictionary, size: Vector3, mat: Material, at: Vector3) -> void:
	_put(f, MeshFactory.box(size), mat, s, at)


## Zylinder; lying = liegt entlang der Wand (lokal x) – quer dazu kann put() nicht drehen, dort nimmt man Kästen.
static func _c(f, s: Dictionary, radius: float, height: float, mat: Material, at: Vector3, lying := false) -> void:
	_put(f, MeshFactory.cylinder(radius, height), mat, s, at, lying)


static func _o(f, s: Dictionary, radius: float, mat: Material, at: Vector3) -> void:
	_put(f, MeshFactory.sphere(radius, radius * 2.0), mat, s, at)


## Ring, liegt flach; lying = steht senkrecht und rollt entlang lokal z (Räder).
static func _t(f, s: Dictionary, inner: float, outer: float, mat: Material, at: Vector3, lying := false) -> void:
	_put(f, MeshFactory.torus(inner, outer), mat, s, at, lying)


## LEUCHTFLÄCHE: alles ab etwa 0,5 m², das nach oben zur Kamera zeigt (Tresenplatte, Leuchtscheibe, Vitrinen-
## deckel). 1,5 liegt knapp unter der Glow-Schwelle (1,6): Die Fläche bleibt farbig, statt mit Hof zu Weiß
## auszubrennen – palette["neon"], ["led_amber"] und ["led_green"] haben 3,0 und sind für Leisten gedacht.
## Senkrechte Leuchtfronten (Automat, Kühlschranktür) sieht die Kamera verkürzt: Sie dürfen PANEL_GLOW haben.
static func _area(f, color: Color) -> Material:
	return f.materials.emissive(color, AREA_GLOW)


static func _emi(f, color: Color, energy: float) -> Material:
	return f.materials.emissive(color, energy)


static func _chr(f, color: Color, roughness := 0.8, metallic := 0.0) -> Material:
	return f.materials.interior(color, roughness, metallic)


static func _chance(f, p: float) -> bool:
	return f.rng.randf() < p


static func _pick(f, list: Array) -> Variant:
	return list[f.rng.randi() % list.size()]


## +1 oder -1: spiegelt einen Grundriss entlang der Wand (Kühlschrank links oder rechts, Bühne links oder rechts).
static func _flip(f) -> float:
	return 1.0 if f.rng.randf() < 0.5 else -1.0


## Stückzahl nach Fläche: je per_m2 Quadratmeter eines, zwischen lo und hi.
static func _count(zone: Rect2, per_m2: float, lo: int, hi: int) -> int:
	return clampi(int(zone.get_area() / per_m2), lo, hi)


## Zweite Neonfarbe neben der des Ortes (shift Plätze weiter in Config.NEON_COLORS) – Bildschirme und Schilder
## in zwei bis drei Farben, ohne dass eine Zone zufällig einfarbig wird. NICHT für die Klinik (siehe _cold).
static func _neon(f, shift: int) -> Color:
	var base: Color = f.palette["neon_color"]
	var best := 0
	var best_d := 99.0
	for i in Config.NEON_COLORS.size():
		var c: Color = Config.NEON_COLORS[i]
		var d := absf(c.r - base.r) + absf(c.g - base.g) + absf(c.b - base.b)
		if d < best_d:
			best_d = d
			best = i
	return Config.NEON_COLORS[(best + shift) % Config.NEON_COLORS.size()]


## Kalte Leuchtfarbe der Klinik (Cyan, Mint, Eisweiß).
static func _cold(i: int) -> Color:
	return COLD_COLORS[i % COLD_COLORS.size()]


static func _wall_len(zone: Rect2, n: Vector2) -> float:
	return zone.size.y if n.x != 0.0 else zone.size.x


static func _depth_of(zone: Rect2, n: Vector2) -> float:
	return zone.size.x if n.x != 0.0 else zone.size.y


## Tangente zur Wandrichtung n (entlang der Wand).
static func _tangent(n: Vector2) -> Vector2:
	return Vector2(absf(n.y), absf(n.x))


## RÜCKSEITE der Szene würfeln. long_wall = die Szene braucht die lange Wand (Tresen, Bettenreihe). Seiten, die
## auf einer ECHTEN Wand liegen (Floor.outer_sides), gehen vor: Eine Flaschenwand gehört an die Mauer, erst
## mitten in der Halle steht sie mit ihrer eigenen Rückwand frei – alle Wandmöbel hier bringen deshalb eine mit.
static func _pick_side(f, zone: Rect2, long_wall := true) -> Vector2:
	var real: Array = SIDES_2D
	if f.has_method("outer_sides"):
		real = f.outer_sides(zone)
	var preferred: Array = []
	var possible: Array = []
	for n: Vector2 in SIDES_2D:
		if long_wall and _wall_len(zone, n) < _depth_of(zone, n) - 0.01:
			continue
		possible.append(n)
		if real.has(n):
			preferred.append(n)
	var pool: Array = preferred if not preferred.is_empty() else possible
	return pool[f.rng.randi() % pool.size()]


## Streifen der Tiefe depth an der Seite n der Zone (höchstens die ganze Zone).
static func _strip(zone: Rect2, n: Vector2, depth: float) -> Rect2:
	var d := clampf(depth, 0.0, _depth_of(zone, n))
	if n.x > 0.0:
		return Rect2(zone.end.x - d, zone.position.y, d, zone.size.y)
	if n.x < 0.0:
		return Rect2(zone.position.x, zone.position.y, d, zone.size.y)
	if n.y > 0.0:
		return Rect2(zone.position.x, zone.end.y - d, zone.size.x, d)
	return Rect2(zone.position.x, zone.position.y, zone.size.x, d)


## Was von der Zone bleibt, wenn der Streifen an der Seite n weg ist.
static func _rest(zone: Rect2, n: Vector2, depth: float) -> Rect2:
	return _strip(zone, -n, maxf(_depth_of(zone, n) - depth, 0.0))


## GROSSE ZONEN IN TEILE SCHNEIDEN. Eine Szene ist für 7 bis 10 m entworfen; in einer 16-m-Zone stünde ihr
## Hauptdarsteller sonst allein auf 256 m² (gemessen: 49 Meshes, 0,2 je m²). Ab PART_SPLIT_FROM wird die lange
## Seite deshalb geteilt – ungleich (42 bis 58 %, auf 0,5 m gerastet), damit keine Spiegelachse entsteht – und
## die Szene baut ihren Kern in JEDEM Teil neu, mit neu gewürfelter Rückseite, Spiegelung und Variante. Was
## die Zone zusammenhält (Farbschema, das eine Hologramm-Material, Kleinkram an den Rändern), bleibt je Zone.
const PART_SPLIT_FROM := 12.0
const PART_MAX := 6

static func _parts(f, zone: Rect2) -> Array:
	var out: Array = []
	var queue: Array = [zone]
	while not queue.is_empty():
		var r: Rect2 = queue.pop_back()
		var long_side := maxf(r.size.x, r.size.y)
		if long_side < PART_SPLIT_FROM or out.size() + queue.size() + 2 > PART_MAX:
			out.append(r)
			continue
		var cut := snappedf(long_side * f.rng.randf_range(0.42, 0.58), 0.5)
		if r.size.x >= r.size.y:
			queue.append(Rect2(r.position.x, r.position.y, cut, r.size.y))
			queue.append(Rect2(r.position.x + cut, r.position.y, r.size.x - cut, r.size.y))
		else:
			queue.append(Rect2(r.position.x, r.position.y, r.size.x, cut))
			queue.append(Rect2(r.position.x, r.position.y + cut, r.size.x, r.size.y - cut))
	return out


## Mittiges Rechteck w x d in der Zone (höchstens die Zone selbst).
static func _middle(zone: Rect2, w: float, d: float) -> Rect2:
	var size := Vector2(minf(w, zone.size.x), minf(d, zone.size.y))
	return Rect2(zone.get_center() - size / 2.0, size)


## Stellplatz GENAU in der Mitte des Rechtecks (Rückseite zu facing); ist die Mitte gesperrt, irgendwo frei.
## cost = Meshes des Möbels, das hier stehen soll: ohne Budget gibt es keinen Platz (leeres Dictionary).
static func _center(f, rect: Rect2, w: float, d: float, facing: Vector2, cost: int) -> Dictionary:
	if f.fit(cost, 1) < 1:
		return {}
	var spots: Array = f.raster(rect, w, d, facing, FAR, 1)
	if not spots.is_empty():
		return spots[0]
	return f.island(rect, w, d, facing)


## Stellplatz mittig an der Wand n des Rechtecks; ist die Mitte gesperrt, irgendwo an dieser Wand.
static func _mid(f, rect: Rect2, w: float, d: float, n: Vector2, cost: int) -> Dictionary:
	if f.fit(cost, 1) < 1:
		return {}
	var spots: Array = f.wall_run(rect, w, d, n, 100.0, 1)
	if not spots.is_empty():
		return spots[0]
	return f.at_wall(rect, w, d, [n])


## Gewürfelter Wandplatz (sides leer = alle vier Seiten).
static func _wall(f, rect: Rect2, w: float, d: float, sides: Array, cost: int) -> Dictionary:
	if f.fit(cost, 1) < 1:
		return {}
	return f.at_wall(rect, w, d, sides)


## Gewürfelter freistehender Platz.
static func _isle(f, rect: Rect2, w: float, d: float, facing: Vector2, cost: int) -> Dictionary:
	if f.fit(cost, 1) < 1:
		return {}
	return f.island(rect, w, d, facing)


## Reihe an der Wand n: höchstens wanted Plätze, soweit das Budget für cost Meshes je Stück reicht.
static func _run(f, rect: Rect2, w: float, d: float, n: Vector2, gap: float, cost: int, wanted: int) -> Array:
	return f.wall_run(rect, w, d, n, gap, f.fit(cost, wanted))


## Raster freistehender Plätze (Rückseite zu facing).
static func _grid(f, rect: Rect2, w: float, d: float, facing: Vector2, gap: Vector2, cost: int, wanted: int) -> Array:
	return f.raster(rect, w, d, facing, gap, f.fit(cost, wanted))


## BEGEHBARE Bodenfläche (Tanzkachel, Tatami, Fliese): kein Möbel, keine Kollision, liegt nur dort, wo die
## Zone frei ist (nicht im Aufzug, nicht unter schon gestellten Möbeln). size ist immer eine Konstante.
static func _patch(f, zone: Rect2, center: Vector2, size: Vector2, mat: Material) -> bool:
	if f.fit(1, 1) < 1:
		return false
	if not f.is_free(zone, Rect2(center - size / 2.0, size)):
		return false
	f.add(MeshFactory.plane(size), mat, Vector3(center.x, FLOOR_TOP + PATCH_LIFT, center.y))
	return true


## Kachelfeld cols x rows aus tile-großen Flächen, mittig um center; zwei Materialien ergeben ein Schachbrett,
## drei eine wandernde Diagonale (nie ein Streifenmuster: Streifen liest die Kamera als Raster).
## pitch = Kachelabstand. Gibt das belegte Rechteck zurück (für _reserve).
static func _tiles(f, zone: Rect2, center: Vector2, cols: int, rows: int, tile: Vector2, pitch: Vector2, mats: Array) -> Rect2:
	var skew := 1 if mats.size() == 2 else 2   # zwei Farben = Schachbrett, drei = Diagonale
	for iz in rows:
		for ix in cols:
			var at := center + Vector2((ix - (cols - 1) / 2.0) * pitch.x, (iz - (rows - 1) / 2.0) * pitch.y)
			_patch(f, zone, at, tile, mats[(ix + skew * iz) % mats.size()])
	var size := Vector2(cols * pitch.x, rows * pitch.y)
	return Rect2(center - size / 2.0, size)


## NEGATIVRAUM festhalten: Der Stellplatz wird belegt, aber nie bestückt – es entsteht kein Piece, also auch
## keine Kollision, nur bleibt die Fläche für alles Spätere gesperrt (Tanzfläche, Gasse vor der Bühne).
## Das Hilfsrechteck ist 0,5 m größer als die Fläche, weil raster() 0,4 m Rand zu seiner Zelle hält; belegt
## wird genau area. Ist ein Teil davon schon gesperrt (Aufzug), bleibt die Fläche einfach unreserviert.
static func _reserve(f, area: Rect2) -> void:
	if area.size.x < 0.5 or area.size.y < 0.5:
		return
	f.raster(area.grow(0.5), area.size.x, area.size.y, Vector2(0.0, 1.0), FAR, 1)


# ==============================================================================
#  HOLOGRAMME (höchstens EIN ShaderMaterial je Zone – der Aufrufer legt es an und reicht es durch)
# ==============================================================================

const HOLO_CONE_TOP := 0.6
const HOLO_CONE_BOTTOM := 0.08
const HOLO_CONE_HEIGHT := 1.4
const HOLO_PLANE := Vector2(1.4, 1.0)      # liegende Projektion (Holo-Tisch, Koi-Teich, Lagekarte)
const HOLO_PLANE_L := Vector2(2.4, 1.6)
const FIGURE_QUAD := Vector2(1.3, 2.2)     # stehende Projektion (Sängerin, Tänzerin, Maskottchen-Schild)
const SCREEN_QUAD := Vector2(1.6, 1.2)     # Holo-Fernseher, Vitalwerte, Ticketanzeige


## Drehendes 3D-Hologramm (shaders/hologram.gdshader). EIN Material trägt Kegel UND Motiv: Der Kegel ist
## rotationssymmetrisch, seine Drehung sieht man nicht – deshalb braucht er kein eigenes Material mit spin 0.
## Helligkeit 0,9 bis 1,3: Die Teile überlagern sich additiv, heller wird das Motiv zum weißen Klecks.
static func _hologram(f, color: Color, intensity: float, spin: float) -> Material:
	return f.materials.hologram(color, intensity, spin, 0.0, f.rng.randf() * 10.0)


## Durchscheinende Projektion (shaders/holo_projection.gdshader) für eine Fläche der Größe size.
## billboard = true dreht sie zur Kamera (stehende Figuren), false lässt sie liegen, wie sie liegt (Holo-Tisch).
static func _projection(f, color_a: Color, color_b: Color, content: int, size: Vector2, intensity: float,
		billboard: bool) -> Material:
	var mat: ShaderMaterial = f.materials.projection(color_a, color_b, content, intensity, f.rng.randf() * 10.0, billboard)
	mat.set_shader_parameter("content_aspect", size.x / size.y)   # eigenes, frisches Material: darf gesetzt werden
	return mat


## Stehende Fläche für eine Projektion. MeshFactory kennt nur liegende Flächen (PlaneMesh in x/z), und eine
## liegende Fläche sähe die Kamera im Billboard-Modus von der Kante. Bewusst KEIN statischer Cache: Das
## Projektionsmaterial ist ohnehin je Zone neu (kein gemeinsamer Draw Call zu verlieren), und ein static var
## voller Meshes müsste beim Beenden jemand leeren, der diese Datei nicht kennt. Höchstens eines je Zone.
static func _quad(size: Vector2) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	return quad


## Projektorteller mit Leuchtring – 2 Meshes, r 0,45.
static func _projector_base(f, s: Dictionary, at: Vector3, ring: Material) -> void:
	_c(f, s, 0.45, 0.2, f.palette["dark"], at + Vector3(0.0, 0.1, 0.0))
	_c(f, s, 0.32, 0.04, ring, at + Vector3(0.0, 0.22, 0.0))


## Schwebendes Motiv aus Grundkörpern AUF der Drehachse (der Shader dreht jedes Mesh um seine eigene Mitte:
## Was neben der Achse hinge, kreiste nicht mit, sondern drehte sich auf der Stelle). y = Unterkante.
##   0 Planet mit Ring (2)  1 Ringtrichter (3)  2 Körperfigur (3)  3 Kristall (2)  4 Würfelpaar (2)
## Ringe haben 0,2 m Rohr: Die 0,08 m der ersten Fassung flimmerten wie jede dünne Leuchtlinie.
## TÄNZERINNEN-REGEL (_dancers_here): Im Pleasure District und in jedem Club wird statt des Motivs eine 3D-Holo-Tänzerin
## gezeigt (Nutzer 2026-10-14: „die Holo-Sachen sehen aus wie nix, da müssen Tänzerinnen hin“). surface = Höhe der Fläche,
## auf der sie steht (Tisch, Sockel; −1 = schwebt am Motiv, −2 = entfällt, z. B. weil an der Stelle schon Tänzerinnen
## stehen), dancer_at = eigener Fußpunkt (Tresenplatte neben dem Flaschenturm). Nie unter 1,3 m – kleiner flimmern Arme
## und Finger unter einem Bildpunkt.
static func _holo_shape(f, s: Dictionary, at: Vector3, holo: Material, shape: int, surface := -1.0, style := -1,
		dancer_at := Vector3.INF) -> void:
	if _dancers_here(f):
		if surface > -1.5:
			var feet := at
			if dancer_at != Vector3.INF:
				feet = dancer_at
			elif surface >= 0.0:
				feet = Vector3(at.x, surface, at.z)
			_place_dancer(f, s, feet, 1.35 if feet.y < 2.0 else 1.3, float(shape),
				style if style >= 0 else (-1 if surface >= 0.0 or dancer_at != Vector3.INF else HoloDancer.STAND))
		f.meshes += SHAPE_MESHES[clampi(shape, 0, 4)]   # Budget wie mit Motiv: die Einrichtung danach bleibt dieselbe
		return
	match shape:
		0:
			_o(f, s, 0.38, holo, at + Vector3(0.0, 0.45, 0.0))
			_t(f, s, 0.45, 0.65, holo, at + Vector3(0.0, 0.45, 0.0))
		1:
			_t(f, s, 0.1, 0.3, holo, at + Vector3(0.0, 0.1, 0.0))
			_t(f, s, 0.26, 0.46, holo, at + Vector3(0.0, 0.45, 0.0))
			_t(f, s, 0.42, 0.62, holo, at + Vector3(0.0, 0.8, 0.0))
		2:
			_put(f, MeshFactory.tapered_cylinder(0.2, 0.1, 0.8), holo, s, at + Vector3(0.0, 0.4, 0.0))
			_put(f, MeshFactory.tapered_cylinder(0.27, 0.16, 0.6), holo, s, at + Vector3(0.0, 1.1, 0.0))
			_o(f, s, 0.15, holo, at + Vector3(0.0, 1.58, 0.0))
		3:
			_put(f, MeshFactory.sphere(0.3, 0.9), holo, s, at + Vector3(0.0, 0.5, 0.0))
			_o(f, s, 0.12, holo, at + Vector3(0.0, 1.15, 0.0))
		_:
			_b(f, s, Vector3(0.55, 0.55, 0.55), holo, at + Vector3(0.0, 0.4, 0.0))
			_b(f, s, Vector3(0.28, 0.28, 0.28), holo, at + Vector3(0.0, 0.95, 0.0))


## Holo-Projektor komplett: Teller, Ring, Lichtkegel, Motiv darüber – 5 bis 6 Meshes, Stellfläche 1,0 x 1,0.
static func _projector(f, s: Dictionary, at: Vector3, holo: Material, ring: Material, shape: int) -> void:
	_projector_base(f, s, at, ring)
	if _dancers_here(f):
		# Auf dem Teller tanzt sie lebensgroß; Lichtkegel und Motiv entfallen (Budget zählt sie trotzdem)
		_place_dancer(f, s, at + Vector3(0.0, 0.24, 0.0), 1.7, 3.0 + float(shape))
		f.meshes += 1 + SHAPE_MESHES[clampi(shape, 0, 4)]
		return
	_put(f, MeshFactory.tapered_cylinder(HOLO_CONE_TOP, HOLO_CONE_BOTTOM, HOLO_CONE_HEIGHT), holo, s, at + Vector3(0.0, 0.94, 0.0))
	_holo_shape(f, s, at + Vector3(0.0, 1.5, 0.0), holo, shape)


## Stehende Projektion auf einem Projektorteller (Sängerin, Tänzerin) – 3 Meshes. quad und mat je Zone einmal.
static func _holo_figure(f, s: Dictionary, at: Vector3, quad: Mesh, mat: Material, ring: Material) -> void:
	_projector_base(f, s, at, ring)
	if _dancers_here(f):
		_place_dancer(f, s, at + Vector3(0.0, 0.24, 0.0), DANCER_HEIGHT, 1.0)
		f.meshes += 1
		return
	_put(f, quad, mat, s, at + Vector3(0.0, 0.35 + FIGURE_QUAD.y / 2.0, 0.0))


const DANCER_HEIGHT := 1.78   # Lebensgröße auf hohen Absätzen


## 3D-HOLO-TÄNZERIN (effects/holo_dancer.gd) im Stellplatz, Füße bei at. Nutzer 2026-10-14: „auch in den Strip-Clubs sind
## die Holobilder noch echt hässlich, das soll 3D-Holo und sexy sein“ – vorher eine zur Kamera gedrehte Projektionsfläche
## (CONTENT_DANCER). Die bleibt der Rückfall ohne Modell (quad_y = Mitte der Fläche). Farbsatz und Takt kommen aus dem
## Standort – kein Wurf, die Einrichtung der Etage bleibt dieselbe. Sie schaut vom Stellplatz weg in den Raum.
static func _holo_dancer(f, s: Dictionary, at: Vector3, quad: Mesh, mat: Material, quad_y: float) -> void:
	var piece: Node3D = f.piece_node(s)
	var key: int = hash(s["pos"])
	# Stand, Bodentanz oder Sitztanz – aus dem Standort, ohne Wurf
	var style: int = [HoloDancer.STAND, HoloDancer.STAND, HoloDancer.FLOOR, HoloDancer.SIT][(key >> 11) % 4]
	var dancer := HoloDancer.create(piece, DANCER_HEIGHT, key % HoloDancer.PALETTES.size(),
		float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP, 1.0, style)
	if dancer == null:
		_put(f, quad, mat, s, Vector3(at.x, quad_y, at.z), false)
		return
	dancer.position = at
	HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)   # zur Kamera, je Figur etwas anders
	f.meshes += 1   # statt der Fläche: das Mesh-Budget der Etage zählt wie vorher (sonst verschiebt sich die Einrichtung)


## Gilt hier die Tänzerinnen-Regel? Pleasure District (außer Klinik, Labor, Serverraum) und jeder Club – und nur, wenn
## das Modell da ist. Liest nur Etagen-Daten, kein Wurf.
static func _dancers_here(f) -> bool:
	var use := String(f.use_key)
	if use in ["klinik", "lab", "server"]:
		return false
	if use != "club" and String(f.district) != "vergnuegen":
		return false
	return HoloDancer.available()


## Tänzerin in den Stellplatz s, Füße bei at, Blick in den Raum. style −1 = Stand, Boden oder Sitz aus dem Standort.
static func _place_dancer(f, s: Dictionary, at: Vector3, height: float, salt: float, style := -1) -> Node3D:
	var pos: Vector2 = s["pos"]
	var key: int = hash(Vector3(pos.x, pos.y, salt + at.y))
	if style < 0:
		style = [HoloDancer.STAND, HoloDancer.STAND, HoloDancer.FLOOR, HoloDancer.SIT][(key >> 11) % 4]
	var dancer := HoloDancer.create(f.piece_node(s), height, key % HoloDancer.PALETTES.size(),
		float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP, 1.0, style)
	if dancer != null:
		dancer.position = at
		HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)   # zur Kamera, je Figur etwas anders
	return dancer


## Meshes je Motiv von _holo_shape (für das Etagen-Budget, wenn eine Tänzerin das Motiv ersetzt)
const SHAPE_MESHES := [2, 3, 3, 2, 2]


## Tänzerin OHNE Stellplatz (Tanzfläche = freier Raum): hängt direkt an der Etage, Füße auf den Kacheln, Blick zur Kamera
## (+X/+Z). Farbsatz, Look und Takt aus dem Ort und dem Etagen-Seed (rng.seed nur lesen – das zieht nichts).
static func _floor_dancer(f, p: Vector2, salt: float) -> void:
	var key: int = hash(Vector3(p.x, p.y, salt + float(f.rng.seed % 9973)))
	var dancer := HoloDancer.create(f.root, DANCER_HEIGHT, key % HoloDancer.PALETTES.size(),
		float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP, 1.0, HoloDancer.STAND)
	if dancer != null:
		dancer.position = Vector3(p.x, FLOOR_TOP + PATCH_LIFT + 0.01, p.y)
		HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)


# ==============================================================================
#  GETEILTE MÖBEL (jedes setzt in EINEN bestehenden Stellplatz; at = Fußpunkt im Stellplatz)
# ==============================================================================

const STOOL_LEG := 0.05
const SOFA_SEAT := Vector3(2.4, 0.42, 0.9)
const SOFA_BACK := Vector3(2.4, 0.45, 0.22)
const SOFA_ARM := Vector3(0.22, 0.6, 0.9)
const SOFA_S_SEAT := Vector3(1.6, 0.42, 0.8)
const SOFA_S_BACK := Vector3(1.6, 0.45, 0.2)
const SOFA_S_ARM := Vector3(0.2, 0.6, 0.8)
const CUSHION := Vector3(0.45, 0.14, 0.45)
const CHAIR_SEAT := Vector3(0.45, 0.5, 0.45)
const CHAIR_BACK := Vector3(0.42, 0.5, 0.08)
const SIGN_PLATE := Vector3(2.0, 1.4, 0.06)
const SIGN_BAR_V := Vector3(0.2, 1.0, 0.05)
const SIGN_BAR_H := Vector3(0.9, 0.2, 0.05)
const SIGN_BAR_S := Vector3(0.4, 0.2, 0.05)
const SIGN_LINE := Vector3(1.8, 0.2, 0.05)
const VENDING := Vector3(0.9, 1.9, 0.7)
const VENDING_FACE := Vector3(0.7, 1.2, 0.04)
const VENDING_TRAY := Vector3(0.6, 0.2, 0.06)
const SHELF_BACK := Vector3(2.0, 2.0, 0.08)
const SHELF_BOARD := Vector3(1.9, 0.05, 0.45)
const SHELF_GOODS := Vector3(1.7, 0.28, 0.3)
const SHELF_STRIP := Vector3(1.8, 0.2, 0.06)
const SPEAKER := Vector3(0.6, 1.2, 0.6)
const SPEAKER_TALL := Vector3(0.7, 2.2, 0.7)
const MEMBRANE := Vector3(0.5, 0.5, 0.05)
const WALL_SCREEN := Vector3(1.8, 1.0, 0.06)
const MONITOR := Vector3(0.5, 0.35, 0.04)
const LED := Vector3(0.1, 0.1, 0.04)


## Barhocker: Bein und Sitz – 2 Meshes.
static func _stool(f, s: Dictionary, at: Vector3, mat: Material) -> void:
	_c(f, s, STOOL_LEG, 0.65, f.palette["metal"], at + Vector3(0.0, 0.325, 0.0))
	_c(f, s, 0.2, 0.08, mat, at + Vector3(0.0, 0.69, 0.0))


## Stuhl: Sitzblock und Lehne (back = Seite der Lehne entlang z) – 2 Meshes.
static func _chair(f, s: Dictionary, at: Vector3, back: float, mat: Material) -> void:
	_b(f, s, CHAIR_SEAT, mat, at + Vector3(0.0, 0.25, 0.0))
	_b(f, s, CHAIR_BACK, mat, at + Vector3(0.0, 0.7, back * 0.19))


## Dreisitzer mit Armlehnen und zwei Kissen in der Kontrastfarbe – 6 Meshes, 2,84 m breit, 0,9 tief.
## back = Seite der Lehne (+1 = Rücken zur Rückseite des Stellplatzes).
static func _sofa(f, s: Dictionary, at: Vector3, back: float, mat: Material, accent: Material) -> void:
	_b(f, s, SOFA_SEAT, mat, at + Vector3(0.0, 0.21, 0.0))
	_b(f, s, SOFA_BACK, mat, at + Vector3(0.0, 0.64, back * 0.34))
	for x: float in [-1.31, 1.31]:
		_b(f, s, SOFA_ARM, mat, at + Vector3(x, 0.3, 0.0))
	for x: float in [-0.6, 0.6]:
		_b(f, s, CUSHION, accent, at + Vector3(x, 0.49, -back * 0.1))


## Zweisitzer – 4 Meshes, 2,0 m breit, 0,8 tief.
static func _sofa_small(f, s: Dictionary, at: Vector3, back: float, mat: Material) -> void:
	_b(f, s, SOFA_S_SEAT, mat, at + Vector3(0.0, 0.21, 0.0))
	_b(f, s, SOFA_S_BACK, mat, at + Vector3(0.0, 0.64, back * 0.3))
	for x: float in [-0.9, 0.9]:
		_b(f, s, SOFA_S_ARM, mat, at + Vector3(x, 0.3, 0.0))


## Topfpflanze – 2 Meshes.
static func _plant(f, s: Dictionary, at: Vector3) -> void:
	_c(f, s, 0.22, 0.4, f.palette["dark"], at + Vector3(0.0, 0.2, 0.0))
	_o(f, s, 0.38, f.palette["plant"], at + Vector3(0.0, 0.78, 0.0))


## Hohe Pflanze (Palme, Bambus): Topf, Stamm, Krone – 3 Meshes, 2 m hoch: eine Silhouette zwischen niedrigen Möbeln.
static func _palm(f, s: Dictionary, at: Vector3) -> void:
	_c(f, s, 0.25, 0.45, f.palette["dark"], at + Vector3(0.0, 0.225, 0.0))
	_c(f, s, 0.05, 1.3, f.palette["wood"], at + Vector3(0.0, 1.1, 0.0))
	_put(f, MeshFactory.sphere(0.44, 0.7), f.palette["plant"], s, at + Vector3(0.0, 1.9, 0.0))


## Pflanze als eigenes Stück an einer Wand der Zone; tall = Palme.
static func _plant_spot(f, zone: Rect2, tall: bool) -> void:
	var s: Dictionary = _wall(f, zone, 0.9, 0.9, [], 3)
	if s.is_empty():
		return
	if tall:
		_palm(f, s, Vector3.ZERO)
	else:
		_plant(f, s, Vector3.ZERO)


## Laterne auf dünnem Ständer (Papierlampe, Lichtsäule) – 2 Meshes.
static func _lantern(f, s: Dictionary, at: Vector3, glow: Material, height: float) -> void:
	_c(f, s, 0.03, height, f.palette["metal"], at + Vector3(0.0, height / 2.0, 0.0))
	_o(f, s, 0.24, glow, at + Vector3(0.0, height + 0.2, 0.0))


## Runder Tisch: Bein und Platte – 2 Meshes. height 0,45 (Couchtisch), 0,75 (Esstisch), 1,05 (Stehtisch).
static func _round_table(f, s: Dictionary, at: Vector3, top: Material, height: float) -> void:
	_c(f, s, 0.07, height, f.palette["metal"], at + Vector3(0.0, height / 2.0, 0.0))
	_c(f, s, 0.42, 0.05, top, at + Vector3(0.0, height + 0.025, 0.0))


## NEONSCHILD mit Schriftzeichen aus Leuchtbalken auf dunkler Platte, Unterstrich in der zweiten Farbe –
## 5 bis 7 Meshes, 2,0 x 1,4. Drei Zeichen, damit zwei Schilder nebeneinander nicht dasselbe sagen. Die Balken
## sind 0,2 m stark mit 0,2 m Luft dazwischen: Die 0,14 m der ersten Fassung zerlegte die halbe Auflösung in
## Punkte; damit das Zeichen bei dickeren Balken kein Fleck wird, ist die ganze Platte gewachsen (vorher
## 1,6 x 1,0). at = Mitte der Platte, das Schild schaut zu -z.
static func _neon_sign(f, s: Dictionary, at: Vector3, glow: Material, line: Material, variant: int) -> void:
	_b(f, s, SIGN_PLATE, f.palette["dark"], at)
	var z := -0.05
	match variant % 3:
		0:  # "日": zwei Senkrechte, drei Waagerechte
			for x: float in [-0.4, 0.4]:
				_b(f, s, SIGN_BAR_V, glow, at + Vector3(x, 0.15, z))
			for y: float in [-0.25, 0.15, 0.55]:
				_b(f, s, SIGN_BAR_H, glow, at + Vector3(0.0, y, z))
		1:  # "木": Stamm, Querbalken, zwei kurze Äste
			_b(f, s, SIGN_BAR_V, glow, at + Vector3(0.0, 0.15, z))
			_b(f, s, SIGN_BAR_H, glow, at + Vector3(0.0, 0.37, z))
			for x: float in [-0.5, 0.5]:
				_b(f, s, SIGN_BAR_S, glow, at + Vector3(x, -0.08, z))
		2:  # "三 |": drei Striche und ein Pfahl
			for y: float in [-0.25, 0.15, 0.55]:
				_b(f, s, SIGN_BAR_H, glow, at + Vector3(-0.35, y, z))
			_b(f, s, SIGN_BAR_V, glow, at + Vector3(0.6, 0.15, z))
	_b(f, s, SIGN_LINE, line, at + Vector3(0.0, -0.57, z))


## Neonschild als eigenes Stück auf einem Pfosten an der Wand (Stellfläche 2,1 x 0,3) – bis 8 Meshes.
static func _sign_spot(f, zone: Rect2, sides: Array, glow: Material, line: Material) -> void:
	var s: Dictionary = _wall(f, zone, 2.1, 0.3, sides, 8)
	if s.is_empty():
		return
	_c(f, s, 0.05, 1.5, f.palette["metal"], Vector3(0.0, 0.75, 0.05))
	_neon_sign(f, s, Vector3(0.0, 2.0, 0.05), glow, line, f.rng.randi() % 3)


## Automat: Korpus, Leuchtfront, Ausgabefach – 3 Meshes auf 1,0 x 0,8.
static func _vending(f, s: Dictionary, at: Vector3, face: Material) -> void:
	_b(f, s, VENDING, f.palette["dark"], at + Vector3(0.0, 0.95, 0.05))
	_b(f, s, VENDING_FACE, face, at + Vector3(0.0, 1.2, -0.32))
	_b(f, s, VENDING_TRAY, f.palette["metal"], at + Vector3(0.0, 0.35, -0.32))


## LEUCHTREGAL: Rückwand, levels Böden mit Warenreihe und 0,2 m hoher Lichtblende unter der Vorderkante – 1 + 3 * levels
## Meshes auf 2,1 x 0,6. Die Rückwand macht das Regal auch frei im Raum (Zonenkante zur Gasse) zu einem Möbel.
static func _shelf_lit(f, s: Dictionary, at: Vector3, goods: Array, strip: Material, levels: int, first: int) -> void:
	_b(f, s, SHELF_BACK, f.palette["dark"], at + Vector3(0.0, 1.0, 0.24))
	for i in levels:
		var y := 0.4 + i * 0.6
		_b(f, s, SHELF_BOARD, f.palette["pale"], at + Vector3(0.0, y, 0.0))
		_b(f, s, SHELF_GOODS, goods[(first + i) % goods.size()], at + Vector3(0.0, y + 0.165, 0.03))
		_b(f, s, SHELF_STRIP, strip, at + Vector3(0.0, y - 0.1, -0.25))


## Lautsprecher mit Membran (tall = Turm) – 2 Meshes.
static func _speaker(f, s: Dictionary, at: Vector3, tall: bool) -> void:
	var size := SPEAKER_TALL if tall else SPEAKER
	_b(f, s, size, f.palette["dark"], at + Vector3(0.0, size.y / 2.0, 0.0))
	_b(f, s, MEMBRANE, f.palette["metal"], at + Vector3(0.0, size.y - 0.45, -size.z / 2.0 - 0.02))


## Schaufensterpuppe: Körper in Stofffarbe, Kopf – 2 Meshes.
static func _mannequin(f, s: Dictionary, at: Vector3, cloth: Material) -> void:
	_c(f, s, 0.17, 1.1, cloth, at + Vector3(0.0, 0.75, 0.0))
	_o(f, s, 0.13, f.palette["pale"], at + Vector3(0.0, 1.45, 0.0))


## Kleinkram an den Wänden der Zone, bis count Stück: Pflanzen (jede dritte hoch), dazwischen Kistenstapel
## oder Hocker – damit auch der Rand einer Szene nicht leer und nicht symmetrisch ist.
static func _greenery(f, zone: Rect2, count: int) -> void:
	for i in count:
		_plant_spot(f, zone, i % 3 == 2)


## Gemischte Kopie einer Liste (Fisher-Yates aus f.rng): Reihenfolge, in der Seiten oder Varianten drankommen.
static func _shuffled(f, list: Array) -> Array:
	var out := list.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = f.rng.randi() % (i + 1)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


# ==============================================================================
#  FLAT – offene Loftetagen eines Wohnsilos: jede Zone ein anderes Stück Alltag
# ==============================================================================

const FRIDGE := Vector3(0.7, 1.9, 0.65)
const STOVE := Vector3(0.6, 0.03, 0.5)
const SINK := Vector3(0.5, 0.05, 0.4)
const HOOD := Vector3(0.6, 0.3, 0.45)
const ISLAND := Vector3(2.4, 0.9, 0.9)
const ISLAND_TOP := Vector3(2.5, 0.05, 1.0)
const POT_BEAM := Vector3(2.3, 0.08, 0.12)
const POT_LAMP := Vector3(2.0, 0.05, 0.2)
const TABLE := Vector3(1.6, 0.75, 0.9)
const RUG_L := Vector2(4.0, 4.0)
const RUG_S := Vector2(2.5, 2.5)
const TILE_2M := Vector2(1.9, 1.9)      # Bodenfeld im 2-m-Raster (Tatami, Fliesen, Gummimatte)
const PITCH_2M := Vector2(2.0, 2.0)


## KÜCHE: Küchenzeile mit eigener Rückwand und LED-Leiste unter den Hängeschränken, davor eine KOCHINSEL mit
## Hockern und Topfgalgen (die einzige hohe Silhouette), seitlich ein Esstisch. Gespiegelt wird über flip
## (Kühlschrank links oder rechts), die Fronten kommen in Weiß, Holz oder Petrol-Lack; über der Insel
## schwebt in jeder zweiten Küche ein liegendes Rezept-Hologramm. Zeile 12 + Insel 13/14 + Esstisch 10.
static func _flat_kitchen(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var holo: Material = null
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var flip := _flip(f)
		var front: Material = _pick(f, [m["pale"], m["wood"], _chr(f, Color(0.16, 0.3, 0.34), 0.5, 0.2)])
		var strip: Material = m["warm"] if _chance(f, 0.6) else m["neon"]
		var length := snappedf(clampf(_wall_len(part, n) - 1.0, 2.5, 5.0), 0.5)
		var line: Dictionary = _mid(f, part, length, 0.8, n, 12)
		if not line.is_empty():
			var half := length / 2.0
			_b(f, line, Vector3(length, 2.0, 0.08), m["dark"], Vector3(0.0, 1.0, 0.36))
			_b(f, line, FRIDGE, m["metal"], Vector3(flip * (half - 0.35), 0.95, 0.0))
			_b(f, line, Vector3(length - 0.7, 0.9, 0.6), front, Vector3(-flip * 0.35, 0.45, 0.02))
			_b(f, line, Vector3(length - 0.7, 0.04, 0.64), m["metal"], Vector3(-flip * 0.35, 0.92, 0.02))
			_b(f, line, Vector3(length - 0.7, 0.5, 0.35), front, Vector3(-flip * 0.35, 1.75, 0.15))
			_b(f, line, Vector3(length - 0.7, 0.2, 0.06), strip, Vector3(-flip * 0.35, 1.4, -0.05))
			var stove_x := -flip * (half - 0.6)
			_b(f, line, STOVE, m["dark"], Vector3(stove_x, 0.955, 0.0))
			for x: float in [-0.14, 0.14]:
				_c(f, line, 0.1, 0.02, m["led_amber"], Vector3(stove_x + x, 0.98, 0.0))
			_b(f, line, HOOD, m["metal"], Vector3(stove_x, 1.35, 0.1))
			_b(f, line, SINK, m["white"], Vector3(-flip * 0.2, 0.96, 0.0))
		var room := _rest(part, n, 1.9)
		var with_holo := _chance(f, 0.5)
		var island: Dictionary = _mid(f, room, 2.6, 2.0, n, 14)
		if not island.is_empty():
			_b(f, island, ISLAND, front, Vector3(0.0, 0.45, 0.5))
			_b(f, island, ISLAND_TOP, m["white"], Vector3(0.0, 0.925, 0.5))
			for x: float in [-0.8, 0.0, 0.8]:
				_stool(f, island, Vector3(x, 0.0, -0.45), m["fabric"])
			for x: float in [-1.1, 1.1]:
				_c(f, island, 0.03, 1.2, m["metal"], Vector3(x, 1.55, 0.5))
			_b(f, island, POT_BEAM, m["metal"], Vector3(0.0, 2.15, 0.5))
			_b(f, island, POT_LAMP, strip, Vector3(0.0, 2.08, 0.5))
			_c(f, island, 0.18, 0.1, m["goods_c"], Vector3(flip * 0.6, 1.0, 0.5))
			if with_holo:
				if holo == null:
					holo = _projection(f, m["neon_color"], _neon(f, 2), CONTENT_TICKER, HOLO_PLANE, 1.5, false)
				_put(f, MeshFactory.plane(HOLO_PLANE), holo, island, Vector3(-flip * 0.4, 1.5, 0.5))
		if part.get_area() >= 40.0:
			var dining: Dictionary = _isle(f, room, 2.6, 2.4, Vector2.ZERO, 10)
			if not dining.is_empty():
				_b(f, dining, TABLE, m["wood"], Vector3(0.0, 0.375, 0.0))
				for x: float in [-0.45, 0.45]:
					_chair(f, dining, Vector3(x, 0.0, 0.8), 1.0, m["dark"])
					_chair(f, dining, Vector3(x, 0.0, -0.8), -1.0, m["dark"])
				_c(f, dining, 0.15, 0.08, m["goods_a"], Vector3(0.0, 0.79, 0.0))
	for i in _count(zone, 40.0, 0, 3):
		var cart: Dictionary = _wall(f, zone, 0.9, 0.6, [], 3)
		if cart.is_empty():
			break
		_b(f, cart, Vector3(0.8, 0.8, 0.45), m["metal"], Vector3(0.0, 0.4, 0.0))
		_b(f, cart, Vector3(0.6, 0.25, 0.15), m["goods_b"] if i % 2 == 0 else m["goods_a"], Vector3(0.0, 0.925, 0.0))
	_greenery(f, zone, _count(zone, 30.0, 1, 4))


## SOFAGRUBE: ein Teppich als Farbblock, in der Mitte ein niedriger Tisch mit HOLO-FERNSEHER (zur Kamera
## gedrehte Projektion) oder einem drehenden Hologramm, darum zwei bis vier Sofas mit dem Rücken nach außen –
## welche Seiten besetzt sind, wird gewürfelt, eine bleibt als Zugang offen. Polster in vier Farben.
static func _flat_sofa_pit(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloth: Material = _chr(f, _pick(f, SOFA_COLORS), 0.9)
	var accent: Material = _pick(f, [m["goods_c"], m["linen"], m["fabric"]])
	var use_tv := _chance(f, 0.55)
	var holo: Material = null
	var tv_quad: Mesh = null
	for part: Rect2 in _parts(f, zone):
		var big := minf(part.size.x, part.size.y) >= 6.5
		_patch(f, part, part.get_center(), RUG_L if big else RUG_S, _pick(f, [m["rug"], m["velvet"], m["mint"]]))
		var ring: Material = _area(f, m["neon_color"])   # 0,64 m² Scheibe nach oben: Fläche, keine Leiste
		var table: Dictionary = _center(f, part, 1.4, 1.4, Vector2(0.0, 1.0), 6)
		if not table.is_empty():
			_c(f, table, 0.6, 0.35, m["dark"], Vector3(0.0, 0.175, 0.0))
			_c(f, table, 0.45, 0.03, ring, Vector3(0.0, 0.365, 0.0))
			if use_tv:
				if holo == null:
					var content: int = _pick(f, [CONTENT_PORTRAIT, CONTENT_EYE, CONTENT_DANCER])
					holo = _projection(f, m["neon_color"], _neon(f, 1), content, SCREEN_QUAD, 1.6, true)
					tv_quad = _quad(SCREEN_QUAD)
				if _dancers_here(f):
					_place_dancer(f, table, Vector3(0.0, 0.38, 0.0), 1.35, 7.0, HoloDancer.STAND)
					f.meshes += 1
				else:
					_put(f, tv_quad, holo, table, Vector3(0.0, 1.35, 0.0))
			else:
				if holo == null:
					holo = _hologram(f, m["neon_color"], 1.1, 0.7)
				_put(f, MeshFactory.tapered_cylinder(0.45, 0.06, 0.8), holo, table, Vector3(0.0, 0.78, 0.0))
				_holo_shape(f, table, Vector3(0.0, 1.0, 0.0), holo, f.rng.randi() % 5, 0.38)
		var pit := _middle(part, 7.0, 7.0)
		var wanted: int = 2 + f.rng.randi() % 3
		var placed := 0
		for side: Vector2 in _shuffled(f, SIDES_2D):
			if placed >= wanted or _wall_len(pit, side) < 3.4 or _depth_of(pit, side) < 4.4:
				continue
			var sofa: Dictionary = _mid(f, pit, 3.0, 1.0, side, 6)
			if sofa.is_empty():
				continue
			if placed == 1 and _chance(f, 0.4):
				for x: float in [-0.75, 0.75]:     # statt des zweiten Sofas zwei Sessel
					_b(f, sofa, Vector3(0.9, 0.42, 0.85), accent, Vector3(x, 0.21, 0.0))
					_b(f, sofa, Vector3(0.9, 0.45, 0.2), accent, Vector3(x, 0.64, 0.33))
			else:
				_sofa(f, sofa, Vector3.ZERO, 1.0, cloth, accent)
			placed += 1
	var hifi: Dictionary = _wall(f, zone, 2.0, 0.5, [], 5)
	if not hifi.is_empty():
		_b(f, hifi, Vector3(1.8, 0.6, 0.45), m["wood"], Vector3(0.0, 0.3, 0.0))
		for x: float in [-0.65, 0.65]:
			_b(f, hifi, Vector3(0.3, 0.5, 0.3), m["dark"], Vector3(x, 0.85, 0.0))
		_b(f, hifi, Vector3(0.8, 0.2, 0.08), m["led_amber"], Vector3(0.0, 0.7, -0.15))
	for i in _count(zone, 30.0, 0, 3):
		var bag: Dictionary = _isle(f, zone, 0.9, 0.9, Vector2.ZERO, 1)
		if bag.is_empty():
			break
		_put(f, MeshFactory.sphere(0.42, 0.55), accent if i % 2 == 0 else cloth, bag, Vector3(0.0, 0.27, 0.0))
	var lamp: Dictionary = _wall(f, zone, 0.6, 0.6, [], 2)
	if not lamp.is_empty():
		_lantern(f, lamp, Vector3.ZERO, m["warm"], 1.5)
	_greenery(f, zone, _count(zone, 35.0, 1, 3))


const CAPSULE := Vector3(1.25, 2.2, 2.2)
const CAPSULE_HATCH := Vector3(0.85, 0.75, 0.05)
const CAPSULE_VENT := Vector3(0.5, 0.12, 0.8)
const CAPSULE_LIGHT := Vector3(1.1, 0.08, 0.2)
const CAPSULE_LADDER := Vector3(0.12, 2.0, 0.06)
const LOCKER := Vector3(0.45, 1.9, 0.5)


## SCHLAFKAPSELN: Stapel aus je zwei Kapseln übereinander, in einer oder zwei Reihen mit Gasse. Man liest sie an
## den leuchtenden Luken (belegt = warm, frei = Neonfarbe, zu = dunkel – je Kapsel gewürfelt) und am Lichtband
## auf dem Dach. In der Gasse Spinde, Schuhbank, Check-in-Säule und ab und zu ein Belegungs-Hologramm.
static func _flat_capsules(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var hatches: Array = [_emi(f, Color(1.0, 0.75, 0.45), 1.5), _emi(f, m["neon_color"], 1.5), m["dark"], _emi(f, _neon(f, 2), 1.5)]
		var shell: Material = _pick(f, [m["pale"], m["metal"], m["white"]])
		var rows: Array = [n]
		if _depth_of(part, n) >= 8.5:
			rows.append(-n)
		var per_row := _count(part, 12.0, 2, 10)
		for side: Vector2 in rows:
			var stacks: Array = _run(f, part, 1.3, 2.3, side, 0.1, 6, per_row)
			for s: Dictionary in stacks:
				_b(f, s, CAPSULE, shell, Vector3(0.0, 1.1, 0.05))
				_b(f, s, CAPSULE_VENT, m["dark"], Vector3(0.2, 2.26, 0.3))
				_b(f, s, CAPSULE_LIGHT, _pick(f, hatches), Vector3(0.0, 2.24, -0.9))
				for y: float in [0.6, 1.7]:
					_b(f, s, CAPSULE_HATCH, _pick(f, hatches), Vector3(-0.1, y, -1.07))
				_b(f, s, CAPSULE_LADDER, m["metal"], Vector3(0.5, 1.0, -1.1))
		var room := _rest(part, n, 2.4)
		if rows.size() > 1:
			room = _rest(room, -n, 2.4)
		var t := _tangent(n) * _flip(f)
		var lockers: Array = _run(f, room, 0.5, 0.55, t, 0.0, 2, _count(part, 10.0, 2, 8))
		for i in lockers.size():
			var s: Dictionary = lockers[i]
			_b(f, s, LOCKER, m["metal"] if i % 3 != 1 else m["goods_b"], Vector3(0.0, 0.95, 0.0))
			_b(f, s, LED, m["led_green"] if i % 2 == 0 else m["led_amber"], Vector3(0.12, 1.4, -0.26))
		var bench: Dictionary = _isle(f, room, 2.0, 0.6, Vector2.ZERO, 4)
		if not bench.is_empty():
			_b(f, bench, Vector3(1.8, 0.45, 0.5), m["wood"], Vector3(0.0, 0.225, 0.0))
			for x: float in [-0.5, 0.1, 0.6]:
				_b(f, bench, Vector3(0.25, 0.12, 0.3), m["goods_a"] if x < 0.0 else m["dark"], Vector3(x, 0.51, 0.0))
		var terminal: Dictionary = _wall(f, room, 0.6, 0.5, [], 3)
		if not terminal.is_empty():
			_b(f, terminal, Vector3(0.4, 1.4, 0.3), m["dark"], Vector3(0.0, 0.7, 0.05))
			_b(f, terminal, Vector3(0.3, 0.4, 0.04), m["screen"], Vector3(0.0, 1.1, -0.12))
			_b(f, terminal, LED, m["led_green"], Vector3(0.0, 0.8, -0.12))
	if _chance(f, 0.5):
		var spot: Dictionary = _isle(f, zone, 1.0, 1.0, Vector2.ZERO, 6)
		if not spot.is_empty():
			_projector(f, spot, Vector3.ZERO, _hologram(f, Config.NEON_COLORS[2], 1.1, 0.5), m["led_amber"], 4 if _chance(f, 0.5) else 1)
	var vend: Dictionary = _wall(f, zone, 1.0, 0.8, [], 3)
	if not vend.is_empty():
		_vending(f, vend, Vector3.ZERO, _emi(f, ICE, PANEL_GLOW))


const FUTON := Vector3(1.0, 0.12, 2.0)
const FUTON_BLANKET := Vector3(1.0, 0.1, 1.2)
const FUTON_PILLOW := Vector3(0.5, 0.1, 0.3)
const PAPER_LAMP := Vector3(0.26, 0.36, 0.26)
const ZABUTON := Vector3(0.5, 0.1, 0.5)
const SHOJI := Vector3(1.8, 1.7, 0.05)
const SHOJI_RAIL := Vector3(1.9, 0.08, 0.1)
const SHOJI_STILE := Vector3(0.06, 1.7, 0.07)


## FUTON-ECKE: ein TATAMI-FELD als Farbblock (zwei Strohtöne im Wechsel, begehbar), darauf Futons mit
## Papierlampe, ein runder Teetisch mit Sitzkissen, an der Rückseite von hinten beleuchtete Shoji-Wände,
## Bonsai und Papierlaternen. Alles ist niedrig – die Shoji und Laternen sind die einzigen Senkrechten.
## In größeren Zonen manchmal ein holografischer Koi-Teich (liegende Projektion im Steinrahmen).
static func _flat_futon(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var cols := clampi(int((part.size.x - 1.0) / 2.0), 1, 4)
		var rows := clampi(int((part.size.y - 1.0) / 2.0), 1, 4)
		var field := _tiles(f, part, part.get_center(), cols, rows, TILE_2M, PITCH_2M, [_chr(f, TATAMI_A, 0.95), _chr(f, TATAMI_B, 0.95)])
		var paper: Material = _emi(f, Color(1.0, 0.86, 0.62), 0.9)
		var blanket: Material = _pick(f, [m["fabric"], _chr(f, Color(0.2, 0.3, 0.5), 0.9), m["mint"]])
		var walls: Array = _run(f, part, 1.9, 0.3, n, 0.0, 4, _count(part, 16.0, 1, 5))
		for s: Dictionary in walls:
			_b(f, s, SHOJI, paper, Vector3(0.0, 0.9, 0.0))
			_b(f, s, SHOJI_RAIL, m["wood"], Vector3(0.0, 1.78, 0.0))
			_b(f, s, SHOJI_RAIL, m["wood"], Vector3(0.0, 0.04, 0.0))
			_b(f, s, SHOJI_STILE, m["wood"], Vector3(0.0, 0.9, -0.02))
		if minf(field.size.x, field.size.y) < 5.0:
			field = part    # kleines Feld: Futon und Teetisch duerfen ueber den Tatami-Rand hinaus
		var tea: Dictionary = _isle(f, field, 1.8, 1.8, Vector2.ZERO, 8)
		if not tea.is_empty():
			_c(f, tea, 0.3, 0.3, m["dark"], Vector3(0.0, 0.15, 0.0))
			_c(f, tea, 0.55, 0.06, _chr(f, LACQUER, 0.4, 0.1) if _chance(f, 0.4) else m["wood"], Vector3(0.0, 0.33, 0.0))
			for p: Vector2 in [Vector2(0.65, 0.0), Vector2(-0.65, 0.0), Vector2(0.0, 0.65), Vector2(0.0, -0.65)]:
				_b(f, tea, ZABUTON, m["fabric"] if p.x != 0.0 else m["goods_c"], Vector3(p.x, 0.05, p.y))
			_c(f, tea, 0.1, 0.14, m["metal"], Vector3(0.15, 0.43, 0.1))
		var futons: Array = _grid(f, field, 1.7, 2.2, n, Vector2(0.5, 0.8), 6, _count(part, 22.0, 1, 5))
		for s: Dictionary in futons:
			_b(f, s, FUTON, m["linen"], Vector3(-0.3, 0.06, 0.0))
			_b(f, s, FUTON_BLANKET, blanket, Vector3(-0.3, 0.17, -0.38))
			_b(f, s, FUTON_PILLOW, m["white"], Vector3(-0.3, 0.17, 0.78))
			_b(f, s, Vector3(0.3, 0.05, 0.3), m["wood"], Vector3(0.55, 0.025, 0.8))
			_b(f, s, PAPER_LAMP, m["warm"], Vector3(0.55, 0.23, 0.8))
	if zone.get_area() >= 40.0 and _chance(f, 0.5):
		var pond: Dictionary = _isle(f, zone, 2.8, 2.0, Vector2.ZERO, 5)
		if not pond.is_empty():
			_b(f, pond, Vector3(2.7, 0.14, 1.9), m["dark"], Vector3(0.0, 0.07, 0.0))
			var koi := _projection(f, Config.NEON_COLORS[0], Config.NEON_COLORS[2], CONTENT_LOGO if _chance(f, 0.5) else CONTENT_EYE, HOLO_PLANE_L, 1.6, false)
			_put(f, MeshFactory.plane(HOLO_PLANE_L), koi, pond, Vector3(0.0, 0.3, 0.0))
			_o(f, pond, 0.22, m["metal"], Vector3(1.1, 0.2, 0.7))
			_o(f, pond, 0.16, m["metal"], Vector3(-1.15, 0.18, -0.7))
	for i in _count(zone, 25.0, 1, 4):
		var s: Dictionary = _wall(f, zone, 0.7, 0.6, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			_lantern(f, s, Vector3.ZERO, m["warm"], 1.2 if i % 4 == 0 else 1.6)
		else:
			_b(f, s, Vector3(0.5, 0.5, 0.4), m["wood"], Vector3(0.0, 0.25, 0.0))
			_c(f, s, 0.04, 0.3, m["wood"], Vector3(0.0, 0.65, 0.0))
			_put(f, MeshFactory.sphere(0.3, 0.35), m["plant"], s, Vector3(0.05, 0.9, 0.0))


const GROW_FRAME := Vector3(0.06, 1.8, 0.8)
const GROW_TRAY := Vector3(2.4, 0.12, 0.7)
const GROW_LEAVES := Vector3(2.2, 0.3, 0.55)
const GROW_LIGHT := Vector3(2.3, 0.06, 0.2)
const GROW_BED := Vector3(2.4, 0.45, 0.9)


## HYDROKULTUR-GARTEN: Pflanzregale im Raster mit PFLANZLICHT-LEISTEN (Magenta, Violett oder Grün – eine Farbe
## je Zone: daran erkennt man den Garten von weitem), jedes dritte Regal ist stattdessen ein niedriges Hochbeet
## (Höhenwechsel in der Reihe). An der Rückseite Wassertank mit Rohr, Nährstofffässer und Anzuchttisch; ab und
## zu ein grünes Scan-Hologramm.
static func _flat_hydro(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var grow: Material = _emi(f, _pick(f, [Config.NEON_COLORS[1], Config.NEON_COLORS[3], Config.NEON_COLORS[4]]), 2.5)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var facing: Vector2 = _pick(f, SIDES_2D)
		var skip: int = f.rng.randi() % 3
		var strip := _strip(part, n, 1.7)
		var tank: Dictionary = _mid(f, strip, 1.5, 1.5, n, 4)
		if not tank.is_empty():
			_c(f, tank, 0.65, 0.15, m["dark"], Vector3(0.0, 0.075, 0.0))
			_c(f, tank, 0.6, 1.2, _emi(f, Color(0.4, 0.9, 0.8), 0.9), Vector3(0.0, 0.75, 0.0))
			_c(f, tank, 0.65, 0.1, m["dark"], Vector3(0.0, 1.4, 0.0))
			_c(f, tank, 0.06, 1.4, m["pipe"], Vector3(0.0, 0.3, -0.68), true)
		var drums: Array = _run(f, strip, 0.7, 0.7, n, 0.1, 2, _count(part, 25.0, 1, 4))
		for i in drums.size():
			_c(f, drums[i], 0.26, 0.85, m["goods_b"] if i % 2 == 0 else m["goods_c"], Vector3(0.0, 0.425, 0.0))
			_b(f, drums[i], LED, m["led_green"], Vector3(0.0, 0.9, 0.0))
		var beds := _rest(part, n, 1.9)
		var racks: Array = _grid(f, beds, 2.6, 1.0, facing, Vector2(0.7, 1.5), 8, _count(part, 11.0, 1, 12))
		for i in racks.size():
			var s: Dictionary = racks[i]
			if (i + skip) % 3 == 2:
				_b(f, s, GROW_BED, m["wood"], Vector3(0.0, 0.225, 0.0))
				for x: float in [-0.8, 0.0, 0.8]:
					_o(f, s, 0.34, m["plant"], Vector3(x, 0.6, 0.0))
				_b(f, s, LED, grow, Vector3(1.1, 0.5, -0.46))
				continue
			for x: float in [-1.24, 1.24]:
				_b(f, s, GROW_FRAME, m["metal"], Vector3(x, 0.9, 0.0))
			for y: float in [0.5, 1.2]:
				_b(f, s, GROW_TRAY, m["dark"], Vector3(0.0, y, 0.0))
				_b(f, s, GROW_LEAVES, m["plant"], Vector3(0.0, y + 0.2, 0.0))
			_b(f, s, GROW_LIGHT, grow, Vector3(0.0, 1.05, 0.0))
			_b(f, s, GROW_LIGHT, grow, Vector3(0.0, 1.83, 0.0))
	var nursery: Dictionary = _wall(f, zone, 2.2, 0.8, [], 6)
	if not nursery.is_empty():
		_b(f, nursery, Vector3(2.0, 0.8, 0.7), m["metal"], Vector3(0.0, 0.4, 0.0))
		_b(f, nursery, Vector3(1.8, 0.08, 0.5), m["dark"], Vector3(0.0, 0.84, 0.0))
		_b(f, nursery, Vector3(1.6, 0.12, 0.4), m["plant"], Vector3(0.0, 0.94, 0.0))
		for x: float in [-0.95, 0.95]:
			_c(f, nursery, 0.03, 0.7, m["metal"], Vector3(x, 1.15, 0.25))
		_b(f, nursery, Vector3(1.9, 0.06, 0.2), grow, Vector3(0.0, 1.5, 0.25))
	if _chance(f, 0.5):
		var scan: Dictionary = _wall(f, zone, 1.0, 1.0, [], 6)
		if not scan.is_empty():
			_projector(f, scan, Vector3.ZERO, _hologram(f, Config.NEON_COLORS[4], 1.0, 0.5), m["led_green"], 0 if _chance(f, 0.5) else 3)
	for i in _count(zone, 40.0, 0, 3):
		var sacks: Dictionary = _wall(f, zone, 0.8, 0.7, [], 2)
		if sacks.is_empty():
			break
		_b(f, sacks, Vector3(0.7, 0.3, 0.5), m["crate"], Vector3(0.0, 0.15, 0.0))
		_b(f, sacks, Vector3(0.6, 0.25, 0.45), m["linen"], Vector3(0.05, 0.425, 0.0))


const GAME_DESK := Vector3(2.4, 0.75, 0.8)
const GAME_SCREEN := Vector3(0.7, 0.42, 0.05)
const ARCADE := Vector3(0.7, 1.8, 0.8)
const ARCADE_SCREEN := Vector3(0.55, 0.45, 0.04)
const ARCADE_MARQUEE := Vector3(0.6, 0.2, 0.05)
const ARCADE_DECK := Vector3(0.7, 0.1, 0.35)
const LED_FLOOR_X := Vector2(3.0, 0.2)
const LED_FLOOR_Z := Vector2(0.2, 3.0)


## GAMER-HÖHLE: Rig mit drei Bildschirmen in zwei Farben, Rennsitz und LED-Leiste am Boden; ein Hologramm-
## Projektor, eine Reihe Arcade-Automaten in Knallfarben, Großbildschirm mit Sitzsäcken, Minikühlschrank.
## Am Boden ein dunkler Teppich mit zwei Leuchtstreifen über Eck (0,2 m breit – dünner flimmert es).
static func _flat_gamer(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var flip := _flip(f)
	var second: Material = _emi(f, _neon(f, 1), 2.0)
	var third: Material = _emi(f, _neon(f, 3), 2.0)
	for part: Rect2 in _parts(f, zone):
		var c := part.get_center()
		if _patch(f, part, c, RUG_S, m["velvet"]):
			_patch(f, part, c + Vector2(0.0, flip * 1.45), LED_FLOOR_X, m["neon"])
			_patch(f, part, c + Vector2(flip * 1.45, 0.0), LED_FLOOR_Z, second)
		var rig: Dictionary = _mid(f, part, 2.6, 2.4, _pick_side(f, part, false), 14)
		if not rig.is_empty():
			_b(f, rig, GAME_DESK, m["dark"], Vector3(0.0, 0.375, 0.75))
			var screens: Array = [m["screen"], second, m["screen"]]
			for i in 3:
				_b(f, rig, GAME_SCREEN, screens[i], Vector3(-0.78 + i * 0.78, 1.05, 1.0))
			_b(f, rig, Vector3(0.25, 0.5, 0.5), m["dark"], Vector3(flip * 1.05, 1.0, 0.75))
			_b(f, rig, Vector3(0.05, 0.4, 0.45), third, Vector3(flip * 0.91, 1.0, 0.75))
			_b(f, rig, Vector3(0.5, 0.03, 0.18), _emi(f, m["neon_color"], 1.5), Vector3(0.0, 0.77, 0.55))
			_b(f, rig, Vector3(0.6, 0.25, 1.2), m["dark"], Vector3(0.0, 0.125, -0.45))
			_b(f, rig, Vector3(0.5, 0.12, 0.5), m["goods_a"], Vector3(0.0, 0.31, -0.6))
			_b(f, rig, Vector3(0.5, 0.75, 0.12), m["goods_a"], Vector3(0.0, 0.75, -0.9))
			_b(f, rig, Vector3(0.1, 0.5, 0.1), m["metal"], Vector3(0.0, 0.5, 0.0))
			_b(f, rig, Vector3(0.36, 0.3, 0.06), m["dark"], Vector3(0.0, 0.85, -0.05))
			_b(f, rig, Vector3(2.4, 0.04, 0.2), m["neon"], Vector3(0.0, 0.05, 0.25))
	var holo_spot: Dictionary = _isle(f, zone, 1.0, 1.0, Vector2.ZERO, 6)
	if not holo_spot.is_empty():
		_projector(f, holo_spot, Vector3.ZERO, _hologram(f, _neon(f, 1), 1.2, 0.9), second, 4 if _chance(f, 0.5) else 1)
	var body_colors: Array = [m["goods_a"], m["goods_b"], m["goods_c"], m["velvet"]]
	var cabinets: Array = _run(f, zone, 0.8, 0.9, _pick(f, SIDES_2D), 0.1, 4, _count(zone, 14.0, 0, 6))
	for i in cabinets.size():
		var s: Dictionary = cabinets[i]
		_b(f, s, ARCADE, body_colors[i % body_colors.size()], Vector3(0.0, 0.9, 0.05))
		_b(f, s, ARCADE_SCREEN, m["screen"] if i % 2 == 0 else third, Vector3(0.0, 1.3, -0.36))
		_b(f, s, ARCADE_MARQUEE, second, Vector3(0.0, 1.7, -0.37))
		_b(f, s, ARCADE_DECK, m["dark"], Vector3(0.0, 0.95, -0.27))
	var tv: Dictionary = _wall(f, zone, 2.2, 0.5, [], 3)
	if not tv.is_empty():
		_b(f, tv, Vector3(2.0, 0.4, 0.4), m["dark"], Vector3(0.0, 0.2, 0.0))
		_b(f, tv, WALL_SCREEN, _emi(f, m["neon_color"].lerp(Color.WHITE, 0.4), 1.5), Vector3(0.0, 0.95, 0.1))
		_b(f, tv, Vector3(1.2, 0.2, 0.08), second, Vector3(0.0, 0.5, -0.12))
	for i in _count(zone, 20.0, 1, 4):
		var bag: Dictionary = _isle(f, zone, 0.9, 0.9, Vector2.ZERO, 1)
		if bag.is_empty():
			break
		_put(f, MeshFactory.sphere(0.42, 0.55), body_colors[(i + 1) % body_colors.size()], bag, Vector3(0.0, 0.27, 0.0))
	var cooler: Dictionary = _wall(f, zone, 0.7, 0.7, [], 2)
	if not cooler.is_empty():
		_b(f, cooler, Vector3(0.6, 0.9, 0.6), m["dark"], Vector3(0.0, 0.45, 0.0))
		_b(f, cooler, Vector3(0.5, 0.7, 0.04), m["fridge"], Vector3(0.0, 0.47, -0.31))
	if zone.get_area() >= 50.0:
		var shelf: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
		if not shelf.is_empty():
			_shelf_lit(f, shelf, Vector3.ZERO, body_colors, second, 3, f.rng.randi() % 3)


const BENCH_TOP := Vector3(3.0, 0.08, 0.8)
const BENCH_LEG := Vector3(0.08, 0.85, 0.7)
const PEGBOARD := Vector3(3.0, 1.2, 0.06)
const WHEEL_IN := 0.24
const WHEEL_OUT := 0.34


## WERKSTATT: Werkbank mit Lochwand, Werkzeug und Amber-Arbeitslicht, davor ein RAD auf der Gummimatte
## (Fahrrad oder Motorrad – stehende Reifen aus Ringen, die Silhouette liest man sofort), Reifenstapel,
## Ölfässer, Teileregal, 3D-Drucker mit grün leuchtendem Druckbett; manchmal ein Bauplan-Hologramm.
static func _flat_workshop(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var flip := _flip(f)
	var motor := _chance(f, 0.5)
	var paint: Material = _pick(f, [m["goods_a"], m["goods_b"], m["goods_c"], _chr(f, Color(0.25, 0.75, 0.35), 0.5, 0.3)])
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var bench: Dictionary = _mid(f, part, 3.2, 1.0, n, 14)
		if not bench.is_empty():
			_b(f, bench, BENCH_TOP, m["wood"], Vector3(0.0, 0.89, 0.05))
			for x: float in [-1.4, 1.4]:
				_b(f, bench, BENCH_LEG, m["metal"], Vector3(x, 0.425, 0.05))
			_b(f, bench, Vector3(2.7, 0.05, 0.6), m["metal"], Vector3(0.0, 0.3, 0.05))
			_b(f, bench, PEGBOARD, m["pale"], Vector3(0.0, 1.53, 0.45))
			_b(f, bench, Vector3(0.5, 0.15, 0.04), m["goods_a"], Vector3(-0.9, 1.7, 0.4))
			_b(f, bench, Vector3(0.15, 0.5, 0.04), m["metal"], Vector3(-0.2, 1.6, 0.4))
			_b(f, bench, Vector3(0.4, 0.4, 0.04), m["goods_b"], Vector3(0.6, 1.6, 0.4))
			_b(f, bench, Vector3(1.6, 0.06, 0.2), m["led_amber"], Vector3(0.0, 2.05, 0.34))
			_b(f, bench, Vector3(0.25, 0.2, 0.3), m["metal"], Vector3(flip * 1.2, 1.03, -0.1))
			_b(f, bench, Vector3(0.5, 0.3, 0.25), m["goods_a"], Vector3(-flip * 0.9, 1.08, 0.1))
			_o(f, bench, 0.15, m["dark"], Vector3(flip * 0.3, 1.08, 0.0))
			_b(f, bench, LED, m["led_green"], Vector3(flip * 0.3, 1.1, -0.15))
		var room := _rest(part, n, 1.6)
		for i in _count(part, 40.0, 1, 3):
			var bike: Dictionary = _isle(f, room, 1.0, 2.3, Vector2.ZERO, 8)
			if bike.is_empty():
				break
			_put(f, MeshFactory.plane(Vector2(0.9, 2.2)), m["dark"], bike, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))
			var outer := 0.38 if motor else WHEEL_OUT
			for z: float in [-0.68, 0.68]:
				_t(f, bike, WHEEL_IN, outer, m["dark"], Vector3(0.0, outer, z), true)
			if motor:
				_b(f, bike, Vector3(0.3, 0.4, 1.1), paint, Vector3(0.0, 0.62, 0.0))
				_b(f, bike, Vector3(0.28, 0.3, 0.4), m["metal"], Vector3(0.0, 0.35, 0.05))
				_b(f, bike, Vector3(0.2, 0.12, 0.05), m["led_amber"], Vector3(0.0, 0.8, -0.58))
			else:
				_b(f, bike, Vector3(0.06, 0.45, 1.0), paint, Vector3(0.0, 0.62, 0.0))
				_b(f, bike, Vector3(0.16, 0.06, 0.32), m["dark"], Vector3(0.0, 0.95, 0.35))
			_b(f, bike, Vector3(0.55, 0.05, 0.05), m["metal"], Vector3(0.0, 1.0, -0.62))
			_b(f, bike, Vector3(0.35, 0.3, 0.3), m["metal"], Vector3(0.0, 0.15, 0.0))
			motor = not motor
	var printer: Dictionary = _wall(f, zone, 0.9, 0.9, [], 6)
	if not printer.is_empty():
		_b(f, printer, Vector3(0.8, 0.6, 0.8), m["dark"], Vector3(0.0, 0.3, 0.0))
		_b(f, printer, Vector3(0.55, 0.03, 0.55), m["led_green"], Vector3(0.0, 0.62, 0.0))
		for x: float in [-0.35, 0.35]:
			_b(f, printer, Vector3(0.05, 0.7, 0.05), m["metal"], Vector3(x, 0.95, 0.0))
		_b(f, printer, Vector3(0.8, 0.06, 0.06), m["metal"], Vector3(0.0, 1.3, 0.0))
		_o(f, printer, 0.12, paint, Vector3(0.05, 0.75, 0.0))
	if _chance(f, 0.45):
		var plan: Dictionary = _isle(f, zone, 1.0, 1.0, Vector2.ZERO, 6)
		if not plan.is_empty():
			_projector(f, plan, Vector3.ZERO, _hologram(f, Config.NEON_COLORS[2], 1.1, 0.4), m["led_amber"], 4 if _chance(f, 0.5) else 2)
	for i in _count(zone, 14.0, 1, 6):
		var s: Dictionary = _wall(f, zone, 0.8, 0.8, [], 3)
		if s.is_empty():
			break
		match i % 3:
			0:
				for k in 3:
					_t(f, s, 0.16, 0.34, m["dark"], Vector3(0.0, 0.09 + k * 0.18, 0.0))
			1:
				_c(f, s, 0.28, 0.85, paint, Vector3(-0.05, 0.425, 0.0))
				_c(f, s, 0.2, 0.04, m["dark"], Vector3(-0.05, 0.87, 0.0))
			2:
				_b(f, s, Vector3(0.5, 0.7, 0.4), m["goods_c"], Vector3(0.0, 0.35, 0.1))
				_c(f, s, 0.1, 1.2, m["goods_a"], Vector3(-0.15, 0.6, -0.2))
				_c(f, s, 0.1, 1.2, m["goods_b"], Vector3(0.15, 0.6, -0.2))
	if zone.get_area() >= 45.0:
		var shelf: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
		if not shelf.is_empty():
			_shelf_lit(f, shelf, Vector3.ZERO, [m["crate"], m["metal"], m["goods_b"]], m["led_amber"], 3, f.rng.randi() % 3)


const WASHER := Vector3(0.7, 0.9, 0.7)
const WASHER_DOOR := Vector3(0.42, 0.42, 0.04)
const WASHER_PANEL := Vector3(0.5, 0.2, 0.03)


## WASCHSALON: ein Fliesenfeld in zwei Tönen, eine Maschinenreihe mit LEUCHTENDEN BULLAUGEN (läuft = cyan oder
## Neonfarbe, steht = dunkel; jede zweite trägt einen Trockner huckepack, so springt die Oberkante der Reihe),
## Legetisch mit Wäschestapeln, Wäscheständer mit bunten Tüchern, Bügelbrett, Waschmittelautomat, Neonschild.
static func _flat_laundry(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloths: Array = [m["goods_a"], m["goods_b"], m["goods_c"], m["linen"], m["fabric"]]
	var offset: int = f.rng.randi() % 2
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var cols := clampi(int((part.size.x - 2.0) / 2.0), 1, 3)
		var rows := clampi(int((part.size.y - 2.0) / 2.0), 1, 3)
		_tiles(f, part, part.get_center(), cols, rows, TILE_2M, PITCH_2M, [m["pale"], _chr(f, Color(0.36, 0.5, 0.62), 0.5)])
		var doors: Array = [m["glass"], m["dark"], _emi(f, m["neon_color"], 1.5), m["glass"]]
		var washers: Array = _run(f, part, 0.75, 0.8, n, 0.05, 6, _count(part, 7.0, 3, 10))
		for i in washers.size():
			var s: Dictionary = washers[i]
			_b(f, s, WASHER, m["white"], Vector3(0.0, 0.45, 0.0))
			_b(f, s, WASHER_DOOR, _pick(f, doors), Vector3(0.0, 0.48, -0.36))
			_b(f, s, WASHER_PANEL, m["led_green"] if i % 3 != 0 else m["led_amber"], Vector3(0.0, 0.79, -0.36))
			if (i + offset) % 2 == 0:
				_b(f, s, WASHER, m["pale"], Vector3(0.0, 1.35, 0.0))
				_b(f, s, WASHER_DOOR, _pick(f, doors), Vector3(0.0, 1.38, -0.36))
		var folding: Dictionary = _isle(f, part, 2.2, 1.2, Vector2.ZERO, 6)
		if not folding.is_empty():
			_b(f, folding, Vector3(2.0, 0.85, 1.0), m["pale"], Vector3(0.0, 0.425, 0.0))
			for i in 3:
				_b(f, folding, Vector3(0.4, 0.16, 0.5), cloths[(i + offset) % cloths.size()], Vector3(-0.6 + i * 0.6, 0.93, 0.1))
			_c(f, folding, 0.22, 0.4, m["white"], Vector3(0.7, 1.05, -0.2))
	for i in _count(zone, 30.0, 1, 3):
		var rack: Dictionary = _isle(f, zone, 1.6, 0.9, Vector2.ZERO, 5)
		if rack.is_empty():
			break
		for x: float in [-0.7, 0.7]:
			_b(f, rack, Vector3(0.04, 1.3, 0.7), m["metal"], Vector3(x, 0.65, 0.0))
		for k in 3:
			_b(f, rack, Vector3(1.3, 0.6, 0.04), cloths[(i + k * 2) % cloths.size()], Vector3(0.0, 0.95, -0.25 + k * 0.25))
	var board: Dictionary = _wall(f, zone, 1.4, 0.6, [], 4)
	if not board.is_empty():
		_b(f, board, Vector3(1.2, 0.05, 0.35), m["pale"], Vector3(0.0, 0.87, 0.0))
		_b(f, board, Vector3(0.05, 0.85, 0.3), m["metal"], Vector3(0.0, 0.425, 0.0))
		_b(f, board, Vector3(0.22, 0.12, 0.12), m["metal"], Vector3(0.3, 0.96, 0.0))
		_b(f, board, LED, m["led_amber"], Vector3(0.3, 1.04, 0.0))
	var vend: Dictionary = _wall(f, zone, 1.0, 0.8, [], 3)
	if not vend.is_empty():
		_vending(f, vend, Vector3.ZERO, _emi(f, _neon(f, 2), 1.8))
	_sign_spot(f, zone, [], m["neon"], m["glass"])
	for i in _count(zone, 25.0, 1, 4):
		var basket: Dictionary = _wall(f, zone, 0.6, 0.6, [], 2)
		if basket.is_empty():
			break
		_c(f, basket, 0.25, 0.5, m["pale"], Vector3(0.0, 0.25, 0.0))
		_o(f, basket, 0.2, cloths[i % cloths.size()], Vector3(0.0, 0.55, 0.0))


## SCHREIN: Stufenpodest mit Schreinhäuschen unter rotem Dach, Kerzen, davor ein TORII (die höchste Silhouette
## der Wohnetage) und dahinter ein NEON-KANJI. Vor dem Altar Sitzkissen im lockeren Raster, Steinlaternen,
## Fuchsstatuen, Ema-Tafelwand – und ein Räuchergefäß, über dem statt Rauch Hologramm-Ringe aufsteigen.
static func _flat_shrine(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var n := _pick_side(f, first)
	var red: Material = _chr(f, LACQUER, 0.5, 0.1)
	var glow: Material = _pick(f, [m["warm"], _emi(f, Color(1.0, 0.3, 0.2), 2.0)])
	var altar: Dictionary = _mid(f, first, 3.0, 1.8, n, 22)
	if not altar.is_empty():
		_b(f, altar, Vector3(2.8, 0.25, 1.6), m["dark"], Vector3(0.0, 0.125, 0.0))
		_b(f, altar, Vector3(2.0, 0.25, 1.0), m["pale"], Vector3(0.0, 0.375, 0.25))
		_b(f, altar, Vector3(1.0, 0.7, 0.6), m["wood"], Vector3(0.0, 0.85, 0.4))
		_b(f, altar, Vector3(0.5, 0.4, 0.03), glow, Vector3(0.0, 0.8, 0.09))
		_b(f, altar, Vector3(1.4, 0.12, 0.9), red, Vector3(0.0, 1.26, 0.4))
		_b(f, altar, Vector3(1.5, 0.1, 0.15), m["dark"], Vector3(0.0, 1.37, 0.4))
		for x: float in [-0.85, -0.6, 0.6, 0.85]:
			_b(f, altar, Vector3(0.1, 0.22, 0.1), m["warm"], Vector3(x, 0.61, -0.1))
		for x: float in [-1.3, 1.3]:
			_c(f, altar, 0.1, 2.4, red, Vector3(x, 1.2, -0.6))
		_b(f, altar, Vector3(3.0, 0.18, 0.22), red, Vector3(0.0, 2.45, -0.6))
		_b(f, altar, Vector3(2.5, 0.12, 0.14), red, Vector3(0.0, 2.05, -0.6))
		_neon_sign(f, altar, Vector3(0.0, 2.1, 0.82), m["neon"], glow, f.rng.randi() % 3)
	var room := _rest(first, n, 2.6)
	var burner: Dictionary = _mid(f, room, 1.0, 1.0, n, 6)
	if not burner.is_empty():
		_c(f, burner, 0.4, 0.5, m["pipe"], Vector3(0.0, 0.25, 0.0))
		_c(f, burner, 0.3, 0.03, m["led_amber"], Vector3(0.0, 0.52, 0.0))
		_holo_shape(f, burner, Vector3(0.0, 0.75, 0.0), _hologram(f, m["neon_color"], 1.2, 0.8), 1, 0.54)
	var mats: Array = [m["fabric"], m["goods_c"], red]
	var cushions: Array = _grid(f, _rest(room, n, 1.4), 0.7, 0.7, n, Vector2(0.5, 0.7), 1, _count(first, 7.0, 2, 12))
	for i in cushions.size():
		_b(f, cushions[i], ZABUTON, mats[i % mats.size()], Vector3(0.0, 0.05, 0.0))
	# Weitere Teile einer großen Zone sind der SCHREINGARTEN: geharkter Kies als helles Feld, darin Steinlaternen
	# im lockeren Raster und ein Bonsai-Podest – kein zweiter Altar, ein Schrein hat nur einen.
	for i in range(1, parts.size()):
		var garden: Rect2 = parts[i]
		var cols := clampi(int((garden.size.x - 1.0) / 2.0), 1, 3)
		var rows := clampi(int((garden.size.y - 1.0) / 2.0), 1, 3)
		var gravel := _tiles(f, garden, garden.get_center(), cols, rows, TILE_2M, PITCH_2M, [m["pale"], m["linen"]])
		var stones: Array = _grid(f, gravel, 0.6, 0.6, n, Vector2(2.2, 2.2), 3, 6)
		for s: Dictionary in stones:
			_b(f, s, Vector3(0.25, 0.8, 0.25), m["dark"], Vector3(0.0, 0.4, 0.0))
			_b(f, s, Vector3(0.36, 0.34, 0.36), glow, Vector3(0.0, 0.97, 0.0))
			_b(f, s, Vector3(0.55, 0.08, 0.55), m["dark"], Vector3(0.0, 1.18, 0.0))
		var bonsai: Dictionary = _isle(f, garden, 1.2, 1.2, Vector2.ZERO, 4)
		if not bonsai.is_empty():
			_b(f, bonsai, Vector3(1.0, 0.4, 1.0), m["wood"], Vector3(0.0, 0.2, 0.0))
			_c(f, bonsai, 0.06, 0.5, m["wood"], Vector3(0.0, 0.65, 0.0))
			_put(f, MeshFactory.sphere(0.44, 0.5), m["plant"], bonsai, Vector3(0.1, 1.0, 0.0))
			_o(f, bonsai, 0.2, m["plant"], Vector3(-0.25, 0.75, 0.1))
	for i in _count(zone, 16.0, 2, 10):
		var s: Dictionary = _wall(f, zone, 0.6, 0.6, [], 3)
		if s.is_empty():
			break
		if i % 3 == 2:
			_b(f, s, Vector3(0.4, 0.5, 0.4), m["pale"], Vector3(0.0, 0.25, 0.0))
			_o(f, s, 0.22, m["white"], Vector3(0.0, 0.7, 0.0))
			_o(f, s, 0.14, m["white"], Vector3(0.0, 1.0, -0.06))
		else:
			_b(f, s, Vector3(0.25, 0.8, 0.25), m["dark"], Vector3(0.0, 0.4, 0.0))
			_b(f, s, Vector3(0.36, 0.34, 0.36), glow, Vector3(0.0, 0.97, 0.0))
			_b(f, s, Vector3(0.55, 0.08, 0.55), m["dark"], Vector3(0.0, 1.18, 0.0))
	var ema: Dictionary = _wall(f, zone, 1.8, 0.4, [], 5)
	if not ema.is_empty():
		for x: float in [-0.8, 0.8]:
			_c(f, ema, 0.04, 1.7, m["wood"], Vector3(x, 0.85, 0.0))
		_b(f, ema, Vector3(1.6, 0.8, 0.05), m["wood"], Vector3(0.0, 1.25, 0.0))
		_b(f, ema, Vector3(1.4, 0.2, 0.04), m["goods_c"], Vector3(0.0, 1.42, -0.05))
		_b(f, ema, Vector3(1.4, 0.2, 0.04), m["linen"], Vector3(0.0, 1.08, -0.05))


const TUB_STEP := Vector3(0.8, 0.25, 0.4)
const SHOWER_R := 0.5


## BADEHAUS: Fliesenfeld in Weißblau und Petrol, in der Mitte ein BECKEN mit leuchtendem Wasser und Neonrand
## (rund oder als eckiges Holz-Onsen), an der Rückseite Duschkapseln aus Leuchtglas, Waschtisch mit
## Spiegellichtern, Handtuchregal, Liegen, in großen Zonen eine Saunakabine mit warm glimmendem Fenster.
static func _flat_bath(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var cols := clampi(int((part.size.x - 1.0) / 2.0), 1, 4)
		var rows := clampi(int((part.size.y - 1.0) / 2.0), 1, 4)
		_tiles(f, part, part.get_center(), cols, rows, TILE_2M, PITCH_2M,
			[_chr(f, Color(0.7, 0.8, 0.84), 0.4), _chr(f, Color(0.3, 0.5, 0.55), 0.4), _chr(f, Color(0.7, 0.8, 0.84), 0.4)])
		var water: Material = _emi(f, Color(0.4, 0.85, 1.0).lerp(m["neon_color"], 0.25), 1.2)
		var rim: Material = _emi(f, m["neon_color"], 2.5)
		var tub: Dictionary = _center(f, part, 2.4, 2.4, n, 6)
		if not tub.is_empty():
			if _chance(f, 0.55):
				_c(f, tub, 1.05, 0.6, m["pale"], Vector3(0.0, 0.3, 0.0))
				_c(f, tub, 0.9, 0.04, water, Vector3(0.0, 0.6, 0.0))
				_t(f, tub, 0.85, 1.05, rim, Vector3(0.0, 0.62, 0.0))
			else:
				_b(f, tub, Vector3(2.3, 0.55, 1.7), m["wood"], Vector3(0.0, 0.275, 0.2))
				_b(f, tub, Vector3(2.0, 0.04, 1.4), water, Vector3(0.0, 0.56, 0.2))
				_b(f, tub, Vector3(2.3, 0.06, 0.2), rim, Vector3(0.0, 0.58, -0.55))
			_b(f, tub, TUB_STEP, m["wood"], Vector3(0.0, 0.125, -0.98))
			_c(f, tub, 0.04, 0.5, m["metal"], Vector3(0.85, 0.85, 0.7))
		var glass: Material = _emi(f, Color(0.6, 0.9, 1.0), 0.8)
		var pods: Array = _run(f, part, 1.2, 1.2, n, 0.3, 4, _count(part, 20.0, 1, 5))
		for s: Dictionary in pods:
			_c(f, s, 0.55, 0.1, m["dark"], Vector3(0.0, 0.05, 0.0))
			_c(f, s, SHOWER_R, 1.9, glass, Vector3(0.0, 1.05, 0.0))
			_c(f, s, 0.56, 0.08, m["metal"], Vector3(0.0, 2.04, 0.0))
			_c(f, s, 0.2, 0.03, m["neon"], Vector3(0.0, 2.1, 0.0))
	var vanity: Dictionary = _wall(f, zone, 2.0, 0.7, [], 6)
	if not vanity.is_empty():
		_b(f, vanity, Vector3(1.8, 0.85, 0.5), m["pale"], Vector3(0.0, 0.425, 0.05))
		for x: float in [-0.45, 0.45]:
			_b(f, vanity, Vector3(0.4, 0.06, 0.3), m["white"], Vector3(x, 0.88, 0.0))
		_b(f, vanity, Vector3(1.6, 1.1, 0.04), m["metal"], Vector3(0.0, 1.4, 0.3))
		for x: float in [-0.9, 0.9]:
			_b(f, vanity, Vector3(0.2, 1.0, 0.06), m["warm"], Vector3(x, 1.4, 0.28))
	if zone.get_area() >= 60.0:
		var sauna: Dictionary = _wall(f, zone, 2.4, 2.2, [], 4)
		if not sauna.is_empty():
			_b(f, sauna, Vector3(2.2, 2.1, 2.0), m["wood"], Vector3(0.0, 1.05, 0.05))
			_b(f, sauna, Vector3(1.4, 0.9, 0.04), _emi(f, Color(1.0, 0.75, 0.45), 1.2), Vector3(0.0, 1.2, -0.97))
			_b(f, sauna, Vector3(0.6, 0.12, 0.6), m["dark"], Vector3(0.5, 2.16, 0.3))
	var towels: Array = [m["white"], m["mint"], m["goods_c"]]
	for i in _count(zone, 25.0, 1, 4):
		if i % 2 == 0:
			var shelf: Dictionary = _wall(f, zone, 1.0, 0.5, [], 4)
			if shelf.is_empty():
				break
			_b(f, shelf, Vector3(0.9, 1.6, 0.35), m["wood"], Vector3(0.0, 0.8, 0.05))
			for k in 3:
				_b(f, shelf, Vector3(0.7, 0.2, 0.3), towels[(i + k) % towels.size()], Vector3(0.0, 0.45 + k * 0.5, -0.08))
		else:
			var lounger: Dictionary = _isle(f, zone, 0.9, 2.1, Vector2.ZERO, 2)
			if lounger.is_empty():
				break
			_b(f, lounger, Vector3(0.7, 0.3, 1.9), m["linen"], Vector3(0.0, 0.15, 0.0))
			_b(f, lounger, Vector3(0.6, 0.12, 0.4), towels[i % towels.size()], Vector3(0.0, 0.36, 0.7))
	_greenery(f, zone, _count(zone, 30.0, 1, 3))


# ==============================================================================
#  NACHTLEBEN: geteilte Stücke von Bar und Club
# ==============================================================================

## Rechteck in ein Gitter aus ungefähr size großen Feldern schneiden (reine Geometrie, belegt nichts). Jedes
## Feld bekommt danach seine eigene kleine Komposition (Teppich, Tisch in der Mitte, Sitze an den Rändern) –
## so stehen Sitzgruppen ENTWORFEN statt gewürfelt, und ein ausgelassenes Feld ist der Negativraum.
static func _cells(rect: Rect2, size: float) -> Array:
	var out: Array = []
	var nx := maxi(int(rect.size.x / size), 1)
	var nz := maxi(int(rect.size.y / size), 1)
	var step := Vector2(rect.size.x / nx, rect.size.y / nz)
	for iz in nz:
		for ix in nx:
			out.append(Rect2(rect.position + Vector2(ix * step.x, iz * step.y), step))
	return out


## Vier Stellplätze w x w an den ECKEN einer Fläche (Lichtsäulen um die Tanzfläche), 0,3 m außerhalb. Der
## Trick ist derselbe wie bei _center: raster() mit einem Abstand, bei dem genau 2 x 2 Plätze herauskommen.
## bounds = Zone; ragt der Rahmen hinaus, gibt es weniger oder keine Ecken.
static func _corners(f, area: Rect2, bounds: Rect2, w: float, cost: int) -> Array:
	var frame := area.grow(w + 0.7).intersection(bounds)
	return f.raster(frame, w, w, Vector2(0.0, 1.0), area.size + Vector2(0.5, 0.5), f.fit(cost, 4))


## Lichtsäule: Sockel, Leuchtrohr, Kappe – 3 Meshes auf 0,5 x 0,5; 2,5 m hoch. Das Rohr hat 2,3 m² Mantel und
## bleibt deshalb bei der Energie großer Flächen (der Aufrufer gibt 1,0 bis 1,5).
static func _light_column(f, s: Dictionary, glow: Material) -> void:
	_c(f, s, 0.24, 0.1, f.palette["dark"], Vector3(0.0, 0.05, 0.0))
	_c(f, s, 0.15, 2.3, glow, Vector3(0.0, 1.25, 0.0))
	_c(f, s, 0.2, 0.08, f.palette["dark"], Vector3(0.0, 2.44, 0.0))


## Stehtisch mit leuchtender Platte und bis zu drei Hockern (je 1 Mesh) – 2 + stools Meshes auf 1,3 x 1,3.
static func _standing_table(f, s: Dictionary, top: Material, seat: Material, stools: int) -> void:
	_round_table(f, s, Vector3.ZERO, top, 1.05)
	var places: Array = [Vector2(-0.45, 0.0), Vector2(0.45, 0.0), Vector2(0.0, 0.45)]
	for i in mini(stools, 3):
		var p: Vector2 = places[i]
		_c(f, s, 0.16, 0.7, seat, Vector3(p.x, 0.35, p.y))


## Stehtische an gewürfelten freien Plätzen der Zone, bis count.
static func _standing_tables(f, zone: Rect2, count: int, top: Material, seat: Material) -> void:
	for i in count:
		var s: Dictionary = _isle(f, zone, 1.3, 1.3, Vector2.ZERO, 5)
		if s.is_empty():
			return
		_standing_table(f, s, top, seat, 1 + (i % 3))


## Sofa mit Leuchttisch davor als EIN Stück an einer Wand der Fläche (Clubs: weitere Teile großer Zonen) –
## 9 Meshes auf 3,0 x 2,0.
static func _club_lounge(f, area: Rect2, cloth: Material, glow: Material) -> void:
	var s: Dictionary = _wall(f, area, 3.0, 2.0, [], 9)
	if s.is_empty():
		return
	_sofa(f, s, Vector3(0.0, 0.0, 0.5), 1.0, cloth, f.palette["goods_c"])
	_b(f, s, Vector3(1.4, 0.35, 0.6), f.palette["dark"], Vector3(0.0, 0.175, -0.6))
	_b(f, s, Vector3(1.3, 0.03, 0.5), glow, Vector3(0.0, 0.365, -0.6))
	_c(f, s, 0.05, 0.25, f.palette["goods_c"], Vector3(0.3, 0.5, -0.6))


## Rote Papierlaterne auf Pfosten (Chochin) – 3 Meshes auf 0,6 x 0,6.
static func _chochin(f, s: Dictionary, glow: Material, height: float) -> void:
	_c(f, s, 0.04, height, f.palette["wood"], Vector3(0.0, height / 2.0, 0.0))
	_c(f, s, 0.22, 0.42, glow, Vector3(0.0, height + 0.21, 0.0))
	_c(f, s, 0.12, 0.05, f.palette["dark"], Vector3(0.0, height + 0.445, 0.0))


# ==============================================================================
#  BAR
# ==============================================================================

const BOTTLES := Vector3(0.6, 0.3, 0.15)
const BEER_TOWER := Vector3(0.3, 0.35, 0.15)


## TRESEN: langer Tresen mit Hockerreihe und einer FLASCHENWAND aus drei leuchtenden Regalböden, darüber in
## zwei von drei Bars eine schwebende Flaschen-Projektion. Vor dem Tresen bleibt eine Gasse frei, dahinter
## Stehtische. Tresenfront in Holz, Schwarz oder Metall; die Trittleiste leuchtet in der zweiten Farbe.
## Meshes: 9 + 2 je Meter Flaschen + 2 je Hocker (L = 5: 29).
static func _bar_counter(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var shelf_glow: Material = _emi(f, m["neon_color"], 2.0)
	var top_glow: Material = _area(f, m["neon_color"])   # bis 5 m² Tresenplatte: mit den 3,0 von "neon" ein weißer Balken
	var goods: Array = [m["goods_a"], m["goods_c"], m["goods_b"]]
	var holo: Material = null
	var quad: Mesh = null
	var with_holo := _chance(f, 0.65)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var front: Material = _pick(f, [m["wood"], m["dark"], m["metal"]])
		var length := snappedf(clampf(_wall_len(part, n) - 1.5, 2.5, 8.0), 0.5)
		var stools := clampi(int(length / 1.0), 2, 7)
		var bar: Dictionary = _mid(f, part, length, 2.8, n, 10 + 2 * int(length) + 2 * stools)
		if not bar.is_empty():
			_b(f, bar, Vector3(length, 2.2, 0.3), m["dark"], Vector3(0.0, 1.1, 1.25))
			for y: float in [0.9, 1.4, 1.9]:
				_b(f, bar, Vector3(length - 0.2, 0.06, 0.3), shelf_glow, Vector3(0.0, y, 0.98))
			var blocks := int(length)
			for i in blocks:
				var x := -length / 2.0 + 0.5 + i * (length - 1.0) / maxf(float(blocks - 1), 1.0)
				_b(f, bar, BOTTLES, goods[i % 3], Vector3(x, 1.08, 0.95))
				_b(f, bar, BOTTLES, goods[(i + 1) % 3], Vector3(x, 1.58, 0.95))
			_b(f, bar, Vector3(length, 0.9, 0.5), m["pale"], Vector3(0.0, 0.45, 0.55))
			_b(f, bar, Vector3(length, 1.05, 0.6), front, Vector3(0.0, 0.525, -0.35))
			_b(f, bar, Vector3(length, 0.04, 0.64), top_glow, Vector3(0.0, 1.07, -0.35))
			_b(f, bar, Vector3(length - 0.2, 0.2, 0.04), second, Vector3(0.0, 0.14, -0.67))
			var tower_x := _flip(f) * length / 4.0   # derselbe Wurf an derselben Stelle, nur in eine Variable gezogen
			_b(f, bar, BEER_TOWER, m["metal"], Vector3(tower_x, 1.26, -0.35))
			for i in stools:
				_stool(f, bar, Vector3(-length / 2.0 + 0.5 + i * (length - 1.0) / maxf(float(stools - 1), 1.0), 0.0, -1.05), m["fabric"])
			if with_holo:
				if holo == null:
					holo = _projection(f, m["neon_color"], _neon(f, 2), CONTENT_PRODUCT, FIGURE_QUAD, 1.6, true)
					quad = _quad(FIGURE_QUAD)
				if _dancers_here(f):
					# TABLE DANCE auf der Tresenplatte (Oberkante 1,09) gegenüber der Zapfsäule, kniend: Kopf bei etwa 2,4 m
					_place_dancer(f, bar, Vector3(-tower_x, 1.09, -0.35), DANCER_HEIGHT, 9.0, HoloDancer.FLOOR)
					f.meshes += 1
				else:
					_put(f, quad, holo, bar, Vector3(0.0, 3.4, 1.25))
		var room := _rest(part, n, 4.0)
		var tables: Array = _grid(f, room, 1.3, 1.3, n, Vector2(1.7, 1.5), 5, _count(part, 16.0, 1, 6))
		for i in tables.size():
			_standing_table(f, tables[i], m["glass"], m["fabric"], 1 + (i % 3))
	_sign_spot(f, zone, [], m["neon"], second)
	_greenery(f, zone, _count(zone, 40.0, 1, 4))


const BOOTH_BENCH := Vector3(2.0, 0.5, 0.5)
const BOOTH_BACK := Vector3(2.0, 0.75, 0.12)
const BOOTH_SIDE := Vector3(0.5, 0.5, 1.0)
const BOOTH_TABLE := Vector3(1.0, 0.72, 0.6)
const PLANTER_LONG := Vector3(3.0, 0.6, 0.5)


## SITZNISCHEN: Nischenreihen an einer oder zwei Seiten, Polster im Wechsel aus zwei Farben, auf jedem Tisch
## eine kleine Leuchte; in der Mitte ein langer Pflanztrog mit Neonleiste als Raumteiler und runde Zweiertische.
## Das ist die RUHIGE Zone der Bar: niedrig, warm, keine Bildschirme.
static func _bar_booths(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloths: Array = _shuffled(f, [m["fabric"], m["velvet"], _chr(f, Color(0.16, 0.42, 0.46), 0.9)])
	var lamp: Material = _pick(f, [m["warm"], m["neon"]])
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var sides: Array = [n]
		if _depth_of(part, n) >= 6.5:
			sides.append(-n)
		for side: Vector2 in sides:
			var booths: Array = _run(f, part, 2.2, 1.7, side, 0.25, 8, _count(part, 9.0, 1, 7))
			for i in booths.size():
				var s: Dictionary = booths[i]
				var cloth: Material = cloths[i % 2]
				_b(f, s, BOOTH_BENCH, cloth, Vector3(0.0, 0.25, 0.58))
				_b(f, s, BOOTH_BACK, cloth, Vector3(0.0, 0.875, 0.78))
				for x: float in [-0.75, 0.75]:
					_b(f, s, BOOTH_SIDE, cloth, Vector3(x, 0.25, -0.1))
				_b(f, s, BOOTH_TABLE, m["wood"], Vector3(0.0, 0.36, -0.15))
				_c(f, s, 0.09, 0.2, lamp, Vector3(0.0, 0.82, -0.15))
		var mid := _rest(part, n, 2.6)
		if sides.size() > 1:
			mid = _rest(mid, -n, 2.6)
		var trough: Dictionary = _center(f, mid, 3.2, 0.7, n, 6)
		if not trough.is_empty():
			_b(f, trough, PLANTER_LONG, m["dark"], Vector3(0.0, 0.3, 0.0))
			_b(f, trough, Vector3(3.0, 0.2, 0.06), m["neon"], Vector3(0.0, 0.3, -0.28))
			for x: float in [-1.0, 0.0, 1.0]:
				_o(f, trough, 0.34, m["plant"], Vector3(x, 0.85, 0.0))
		for i in _count(part, 25.0, 1, 4):
			var duo: Dictionary = _isle(f, mid, 1.6, 1.2, Vector2.ZERO, 5)
			if duo.is_empty():
				break
			_round_table(f, duo, Vector3.ZERO, m["wood"], 0.75)
			for x: float in [-0.6, 0.6]:
				_c(f, duo, 0.18, 0.45, cloths[2], Vector3(x, 0.225, 0.0))
			_c(f, duo, 0.06, 0.12, lamp, Vector3(0.0, 0.86, 0.0))
	_sign_spot(f, zone, [], m["neon"], m["warm"])


const POOL := Vector3(2.4, 0.8, 1.3)
const POOL_CLOTH := Vector2(2.2, 1.1)
const POOL_LAMP := Vector3(1.6, 0.12, 0.3)
const POOL_LAMP_GLOW := Vector3(1.5, 0.04, 0.25)


## BILLARD: Tische im weiten Raster (um jeden Tisch muss man herumgehen können), jeder unter einer LAMPENLEISTE
## auf zwei Stangen – Tuch in Grün, Blau oder Rot, eine Farbe je Zone. Dazu Queue-Ständer, Punkteanzeige,
## Dartautomat und Stehtische an den Rändern.
static func _bar_pool(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloth: Material = _pick(f, [m["plant"], m["goods_b"], m["goods_a"]])
	var lamp: Material = _pick(f, [m["warm"], m["led_green"]])
	var second: Material = _emi(f, _neon(f, 1), 2.0)
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var tables: Array = _grid(f, part, 3.0, 2.0, facing, Vector2(1.9, 1.9), 7, _count(part, 24.0, 1, 4))
		for s: Dictionary in tables:
			_b(f, s, POOL, m["wood"], Vector3(0.0, 0.4, 0.0))
			_put(f, MeshFactory.plane(POOL_CLOTH), cloth, s, Vector3(0.0, 0.81, 0.0))
			for x: float in [-1.12, 1.12]:
				_c(f, s, 0.03, 1.1, m["metal"], Vector3(x, 1.35, 0.0))
			_b(f, s, POOL_LAMP, m["dark"], Vector3(0.0, 1.95, 0.0))
			_b(f, s, POOL_LAMP_GLOW, lamp, Vector3(0.0, 1.87, 0.0))
			_b(f, s, Vector3(1.3, 0.04, 0.04), m["pale"], Vector3(0.3, 0.84, 0.3))
	var cues: Dictionary = _wall(f, zone, 1.0, 0.4, [], 3)
	if not cues.is_empty():
		_b(f, cues, Vector3(0.9, 1.6, 0.12), m["wood"], Vector3(0.0, 0.8, 0.1))
		_b(f, cues, Vector3(0.6, 1.3, 0.04), m["pale"], Vector3(0.0, 0.85, 0.0))
		_b(f, cues, Vector3(0.7, 0.2, 0.08), lamp, Vector3(0.0, 1.7, 0.05))
	var board: Dictionary = _wall(f, zone, 2.0, 0.3, [], 3)
	if not board.is_empty():
		for x: float in [-0.8, 0.8]:
			_c(f, board, 0.04, 1.4, m["metal"], Vector3(x, 0.7, 0.0))
		_b(f, board, WALL_SCREEN, second, Vector3(0.0, 1.9, 0.0))
	var darts: Dictionary = _wall(f, zone, 0.8, 0.5, [], 3)
	if not darts.is_empty():
		_b(f, darts, Vector3(0.7, 2.0, 0.4), m["dark"], Vector3(0.0, 1.0, 0.0))
		_b(f, darts, Vector3(0.5, 0.5, 0.04), m["goods_a"], Vector3(0.0, 1.5, -0.22))
		_b(f, darts, Vector3(0.5, 0.2, 0.04), second, Vector3(0.0, 1.0, -0.22))
	_standing_tables(f, zone, _count(zone, 30.0, 1, 5), m["glass"], m["fabric"])
	_greenery(f, zone, _count(zone, 50.0, 0, 3))


const STAGE_DECK := Vector3(4.0, 0.45, 2.4)
const STAGE_RIM := Vector3(4.0, 0.06, 0.2)     # Leuchtkante liegt flach AUF dem Podest
const STAGE_BACK := Vector3(4.0, 2.4, 0.1)
const LED_BAR := Vector3(0.2, 2.0, 0.05)
const WEDGE := Vector3(0.5, 0.25, 0.4)


## KLEINKUNSTBÜHNE: Podest mit Vorhangwand, LED-Balken in zwei Farben, Boxen, Monitorkeilen – und darauf eine
## HOLO-SÄNGERIN (stehende Projektion auf einem Projektorteller). Davor bleibt ein Streifen frei, dahinter
## runde Tische mit Kerzen; weitere Teile einer großen Zone bekommen ein Mischpult und mehr Tische.
static func _bar_stage(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var n := _pick_side(f, first)
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var content: int = _pick(f, [CONTENT_PORTRAIT, CONTENT_DANCER, CONTENT_PORTRAIT])
	var stage: Dictionary = _mid(f, first, 4.2, 2.6, n, 17)
	if not stage.is_empty():
		_b(f, stage, STAGE_DECK, m["dark"], Vector3(0.0, 0.225, 0.0))
		_b(f, stage, STAGE_RIM, m["neon"], Vector3(0.0, 0.48, -1.1))
		_b(f, stage, STAGE_BACK, m["velvet"], Vector3(0.0, 1.65, 1.15))
		for i in 3:
			_b(f, stage, LED_BAR, m["neon"] if i % 2 == 0 else second, Vector3(-1.4 + i * 1.4, 1.6, 1.07))
		for x: float in [-1.65, 1.65]:
			_speaker(f, stage, Vector3(x, 0.45, 0.4), false)
			_b(f, stage, WEDGE, m["dark"], Vector3(x * 0.5, 0.575, -0.8))
		_c(f, stage, 0.03, 1.4, m["metal"], Vector3(0.7, 1.15, -0.4))
		var singer := _projection(f, m["neon_color"], _neon(f, 2), content, FIGURE_QUAD, 1.7, true)
		_holo_figure(f, stage, Vector3(-0.3, 0.45, -0.1), _quad(FIGURE_QUAD), singer, second)
	var room := _rest(first, n, 2.6)
	_reserve(f, _strip(room, n, 1.6).grow(-0.3))
	var candle: Material = m["warm"]
	for i in parts.size():
		var area: Rect2 = room if i == 0 else parts[i]
		var tables: Array = _grid(f, area, 1.7, 1.7, n, Vector2(1.0, 1.0), 6, _count(area, 9.0, 1, 9))
		for k in tables.size():
			var s: Dictionary = tables[k]
			_round_table(f, s, Vector3.ZERO, m["wood"], 0.75)
			_c(f, s, 0.06, 0.12, candle, Vector3(0.0, 0.86, 0.0))
			var seats: Array = [Vector2(-0.6, 0.0), Vector2(0.6, 0.0), Vector2(0.0, -0.6)]
			for j in 2 + (k % 2):
				var p: Vector2 = seats[j]
				_c(f, s, 0.18, 0.45, m["fabric"] if (k + j) % 2 == 0 else m["velvet"], Vector3(p.x, 0.225, p.y))
		if i > 0:
			var desk: Dictionary = _wall(f, area, 2.0, 1.0, [], 6)
			if not desk.is_empty():
				_b(f, desk, Vector3(1.8, 0.9, 0.8), m["dark"], Vector3(0.0, 0.45, 0.0))
				_b(f, desk, Vector3(1.6, 0.06, 0.5), m["metal"], Vector3(0.0, 0.93, -0.05))
				for x: float in [-0.5, 0.5]:
					_b(f, desk, MONITOR, m["screen"] if x < 0.0 else second, Vector3(x, 1.15, 0.3))
				_b(f, desk, Vector3(1.4, 0.05, 0.2), m["led_green"], Vector3(0.0, 0.97, -0.2))
	_greenery(f, zone, _count(zone, 45.0, 0, 3))


const PACHI_CORE := Vector3(3.0, 1.9, 0.5)
const PACHI_FACE := Vector3(0.6, 0.9, 0.04)
const PACHI_ROOF := Vector3(3.0, 0.2, 0.56)
const PACHI_BENCH := Vector3(2.8, 0.45, 0.3)
const SLOT := Vector3(0.6, 1.8, 0.6)
const SLOT_SCREEN := Vector3(0.45, 0.6, 0.04)
const SLOT_TOP := Vector3(0.6, 0.15, 0.2)


## PACHINKO-HALLE: doppelseitige Automateninseln im Raster – acht Leuchtfronten in drei Farben je Insel und ein
## farbiges LEUCHTDACH, das man von oben als Balken liest; eine Sitzbank an jeder Seite. An einer Wand eine Reihe
## einarmiger Banditen, dazu Prämientresen mit Leuchtregal und ein Jackpot-Hologramm, das sich dreht.
static func _bar_pachinko(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var faces: Array = [_emi(f, m["neon_color"], 2.0), _emi(f, _neon(f, 2), 2.0), _emi(f, _neon(f, 4), 2.0)]
	var roofs: Array = [_emi(f, m["neon_color"], 1.4), _emi(f, _neon(f, 2), 1.4)]
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var islands: Array = _grid(f, part, 3.0, 1.5, facing, Vector2(1.0, 1.7), 12, _count(part, 14.0, 1, 6))
		for i in islands.size():
			var s: Dictionary = islands[i]
			_b(f, s, PACHI_CORE, m["dark"], Vector3(0.0, 0.95, 0.0))
			_b(f, s, PACHI_ROOF, roofs[i % 2], Vector3(0.0, 2.0, 0.0))
			for k in 4:
				var x := -1.125 + k * 0.75
				for side: float in [-1.0, 1.0]:
					_b(f, s, PACHI_FACE, faces[(k + i + int(side)) % 3], Vector3(x, 1.2, side * 0.27))
			for side: float in [-1.0, 1.0]:
				_b(f, s, PACHI_BENCH, m["fabric"], Vector3(0.0, 0.225, side * 0.58))
	var slots: Array = _run(f, zone, 0.7, 0.7, _pick_side(f, zone), 0.1, 3, _count(zone, 10.0, 2, 10))
	for i in slots.size():
		_b(f, slots[i], SLOT, m["dark"], Vector3(0.0, 0.9, 0.05))
		_b(f, slots[i], SLOT_SCREEN, faces[i % 3], Vector3(0.0, 1.25, -0.27))
		_b(f, slots[i], SLOT_TOP, m["led_amber"], Vector3(0.0, 1.875, 0.05))
	var jackpot: Dictionary = _isle(f, zone, 1.0, 1.0, Vector2.ZERO, 6)
	if not jackpot.is_empty():
		_projector(f, jackpot, Vector3.ZERO, _hologram(f, Config.NEON_COLORS[2], 1.2, 1.2), m["led_amber"], 4 if _chance(f, 0.6) else 1)
	var prizes: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
	if not prizes.is_empty():
		_shelf_lit(f, prizes, Vector3.ZERO, [m["goods_a"], m["goods_c"], m["goods_b"]], faces[1], 3, f.rng.randi() % 3)
	var change: Dictionary = _wall(f, zone, 1.0, 0.8, [], 3)
	if not change.is_empty():
		_vending(f, change, Vector3.ZERO, _emi(f, AMBER, PANEL_GLOW))


const BARREL_R := 0.38
const LOW_TABLE := Vector3(1.2, 0.35, 0.8)
const NOREN := Vector3(0.5, 0.9, 0.04)


## SAKE-ECKE: eine gestufte FASSPYRAMIDE (vier, drei, zwei Fässer mit farbigen Bändern) als Schauwand, davor
## niedrige Tische mit Sitzkissen und Tischlaterne, rote Papierlaternen auf Pfosten, ein Noren-Gestell mit
## Stoffbahnen in Indigo, Weiß und Lackrot. Warm und rot – die einzige Barzone ohne Neonfarbe.
static func _bar_sake(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var red_glow: Material = _emi(f, Color(1.0, 0.25, 0.15), 2.0)
	var bands: Array = [_chr(f, LACQUER, 0.5), m["goods_b"], m["goods_c"]]
	var indigo: Material = _chr(f, Color(0.16, 0.2, 0.45), 0.9)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var pyramid: Dictionary = _mid(f, part, 3.4, 1.0, n, 19)
		if not pyramid.is_empty():
			_b(f, pyramid, Vector3(3.4, 0.1, 0.9), m["wood"], Vector3(0.0, 0.05, 0.0))
			for row in 3:
				var count := 4 - row
				for i in count:
					var at := Vector3((i - (count - 1) / 2.0) * 0.8, 0.1 + 0.375 + row * 0.75, 0.0)
					_c(f, pyramid, BARREL_R, 0.75, m["linen"], at)
					_c(f, pyramid, 0.39, 0.15, bands[(i + row) % 3], at)
		var room := _rest(part, n, 1.8)
		var tables: Array = _grid(f, room, 2.2, 2.0, n, Vector2(0.9, 0.9), 7, _count(part, 12.0, 1, 6))
		for i in tables.size():
			var s: Dictionary = tables[i]
			_b(f, s, LOW_TABLE, m["wood"] if i % 2 == 0 else bands[0], Vector3(0.0, 0.175, 0.0))
			for p: Vector2 in [Vector2(-0.35, 0.7), Vector2(0.35, 0.7), Vector2(-0.35, -0.7), Vector2(0.35, -0.7)]:
				_b(f, s, ZABUTON, m["fabric"] if p.y > 0.0 else indigo, Vector3(p.x, 0.05, p.y))
			_b(f, s, PAPER_LAMP, m["warm"], Vector3(0.35, 0.53, 0.0))
			_c(f, s, 0.07, 0.16, m["white"], Vector3(-0.2, 0.43, 0.0))
	for i in _count(zone, 14.0, 2, 8):
		var s: Dictionary = _wall(f, zone, 0.6, 0.6, [], 3)
		if s.is_empty():
			break
		_chochin(f, s, red_glow if i % 3 != 2 else m["warm"], 1.5 if i % 2 == 0 else 1.9)
	var noren: Dictionary = _isle(f, zone, 2.2, 0.4, Vector2.ZERO, 7)
	if not noren.is_empty():
		for x: float in [-1.0, 1.0]:
			_c(f, noren, 0.04, 2.0, m["wood"], Vector3(x, 1.0, 0.0))
		_b(f, noren, Vector3(2.1, 0.08, 0.08), m["wood"], Vector3(0.0, 2.0, 0.0))
		var cloths: Array = [indigo, m["white"], bands[0]]
		for i in 3:
			_b(f, noren, NOREN, cloths[i], Vector3(-0.6 + i * 0.6, 1.5, 0.0))
	_greenery(f, zone, _count(zone, 40.0, 1, 3))


const BEAD := Vector3(0.2, 0.95, 0.06)
const BEAD_RAIL := Vector3(1.5, 0.08, 0.1)


## VIP-NISCHE: eine Sofa-U-Form hinter einem PERLENVORHANG aus 0,2 m breiten Leuchtbändern in zwei Farben – der Vorhang
## steht in zwei Hälften mit einer Lücke als Eingang (eine durchgehende Bahn wäre für die Figuren eine Wand).
## In der Mitte ein Leuchttisch mit Sektkühler und einem drehenden Hologramm. Rundherum Sesselpaare, Palmen,
## ein Leuchtregal mit den teuren Flaschen.
static func _bar_vip(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloth: Material = _pick(f, [m["velvet"], m["fabric"], _chr(f, Color(0.12, 0.12, 0.16), 0.6, 0.3)])
	var bead_a: Material = m["neon"]
	var bead_b: Material = _emi(f, _neon(f, 2), 3.0)
	var holo: Material = _hologram(f, m["neon_color"], 1.2, 0.7)
	var shape: int = f.rng.randi() % 4
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var t := _tangent(n)
		var alcove := _strip(part, n, 4.6)
		var spare := _wall_len(alcove, n) - 5.6
		if spare > 0.0:
			alcove = _rest(_rest(alcove, t, spare / 2.0), -t, spare / 2.0)
		var back: Dictionary = _mid(f, alcove, 3.0, 1.0, n, 6)
		if not back.is_empty():
			_sofa(f, back, Vector3.ZERO, 1.0, cloth, m["goods_c"])
		for side: Vector2 in [t, -t]:
			var wing: Dictionary = _mid(f, alcove, 2.1, 0.9, side, 4)
			if not wing.is_empty():
				_sofa_small(f, wing, Vector3.ZERO, 1.0, cloth)
		var table: Dictionary = _center(f, alcove, 1.3, 1.3, n, 8)
		if not table.is_empty():
			_c(f, table, 0.6, 0.4, m["dark"], Vector3(0.0, 0.2, 0.0))
			_c(f, table, 0.55, 0.04, _emi(f, m["neon_color"], 1.5), Vector3(0.0, 0.42, 0.0))
			_c(f, table, 0.12, 0.25, m["metal"], Vector3(0.3, 0.565, 0.2))
			_c(f, table, 0.04, 0.3, m["goods_c"], Vector3(0.3, 0.75, 0.2))
			_holo_shape(f, table, Vector3(0.0, 0.9, 0.0), holo, shape, 0.44)
		var curtains: Array = _run(f, alcove, 1.5, 0.3, -n, 1.3, 11, 2)
		for s: Dictionary in curtains:
			for x: float in [-0.72, 0.72]:
				_c(f, s, 0.04, 2.1, m["metal"], Vector3(x, 1.05, 0.0))
			_b(f, s, BEAD_RAIL, m["metal"], Vector3(0.0, 2.12, 0.0))
			for i in 4:
				var x := -0.54 + i * 0.36
				_b(f, s, BEAD, bead_a if i % 2 == 0 else bead_b, Vector3(x, 1.58, 0.0))
				_b(f, s, BEAD, bead_b if i % 2 == 0 else bead_a, Vector3(x, 0.6, 0.0))
		var room := _rest(part, n, 4.9)
		for i in _count(room, 14.0, 0, 4):
			var duo: Dictionary = _isle(f, room, 2.4, 1.2, Vector2.ZERO, 7)
			if duo.is_empty():
				break
			for x: float in [-0.75, 0.75]:
				_b(f, duo, Vector3(0.8, 0.42, 0.8), cloth, Vector3(x, 0.21, 0.1))
				_b(f, duo, Vector3(0.8, 0.45, 0.2), cloth, Vector3(x, 0.64, 0.4))
			_c(f, duo, 0.22, 0.5, m["dark"], Vector3(0.0, 0.25, 0.0))
			_c(f, duo, 0.1, 0.22, m["warm"], Vector3(0.0, 0.61, 0.0))
	var cellar: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
	if not cellar.is_empty():
		_shelf_lit(f, cellar, Vector3.ZERO, [m["goods_c"], m["goods_a"], m["goods_c"]], bead_b, 3, 0)
	for i in _count(zone, 30.0, 1, 4):
		_plant_spot(f, zone, true)


const NOREN_WIDE := Vector3(0.6, 0.5, 0.04)


## IZAKAYA-KÜCHE: offene Grillzeile mit glühendem Rost und Dunstpuffs unter einer Haube auf Stangen, davor ein
## Holztresen mit Hockern unter einer Reihe kurzer Noren, an der Rückwand Speisetafeln – in vier von zehn ein
## Holo-Laufband darüber. Im Raum Fässer als Stehtische, Bierkistenstapel und die große rote Laterne.
static func _bar_izakaya(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var red_glow: Material = _emi(f, Color(1.0, 0.25, 0.15), 1.8)
	var counter_glow: Material = _area(f, CANDLE)   # bis 3 m² Tresenplatte
	var ember: Material = _emi(f, Color(1.0, 0.45, 0.1), 1.8)
	var indigo: Material = _chr(f, Color(0.16, 0.2, 0.45), 0.9)
	var holo: Material = null
	var quad: Mesh = null
	var with_holo := _chance(f, 0.4)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var flip := _flip(f)
		var length := snappedf(clampf(_wall_len(part, n) - 1.5, 2.5, 6.0), 0.5)
		var kitchen: Dictionary = _mid(f, part, length, 2.6, n, 16 + 2 * int(length / 0.75))
		if not kitchen.is_empty():
			_b(f, kitchen, Vector3(length, 2.0, 0.1), m["wood"], Vector3(0.0, 1.0, 1.24))
			for i in 3:
				_b(f, kitchen, Vector3(0.5, 0.3, 0.04), m["warm"] if i != 1 else m["white"], Vector3(-0.7 + i * 0.7, 1.6, 1.17))
			_b(f, kitchen, Vector3(length - 0.5, 0.9, 0.6), m["metal"], Vector3(0.0, 0.45, 0.8))
			_b(f, kitchen, Vector3(length - 1.5, 0.04, 0.3), ember, Vector3(flip * 0.3, 0.92, 0.8))
			for x: float in [-(length / 2.0 - 0.4), length / 2.0 - 0.4]:
				_c(f, kitchen, 0.03, 1.2, m["metal"], Vector3(x, 1.5, 0.8))
			_b(f, kitchen, Vector3(length - 0.5, 0.35, 0.8), m["metal"], Vector3(0.0, 2.25, 0.8))
			_o(f, kitchen, 0.2, m["white"], Vector3(flip * 0.5, 1.35, 0.8))
			_o(f, kitchen, 0.14, m["white"], Vector3(flip * 0.2, 1.7, 0.85))
			_b(f, kitchen, Vector3(length, 1.0, 0.5), m["wood"], Vector3(0.0, 0.5, -0.3))
			_b(f, kitchen, Vector3(length, 0.04, 0.54), counter_glow, Vector3(0.0, 1.02, -0.3))
			_b(f, kitchen, Vector3(length, 0.06, 0.06), m["wood"], Vector3(0.0, 2.1, -0.3))
			var flags := int(length / 0.75)
			for i in flags:
				var x := (i - (flags - 1) / 2.0) * 0.75
				_b(f, kitchen, NOREN_WIDE, indigo if i % 2 == 0 else m["white"], Vector3(x, 1.82, -0.3))
				_c(f, kitchen, 0.17, 0.6, m["fabric"], Vector3(x, 0.3, -0.95))
			if with_holo:
				if holo == null:
					holo = _projection(f, Config.NEON_COLORS[2], m["neon_color"], CONTENT_TICKER, SCREEN_QUAD, 1.6, true)
					quad = _quad(SCREEN_QUAD)
				_put(f, quad, holo, kitchen, Vector3(0.0, 3.2, 1.2))
		var room := _rest(part, n, 3.4)
		for i in _count(part, 14.0, 1, 5):
			var barrel: Dictionary = _isle(f, room, 1.3, 1.3, Vector2.ZERO, 4)
			if barrel.is_empty():
				break
			_c(f, barrel, 0.4, 1.0, m["wood"], Vector3(0.0, 0.5, 0.0))
			_c(f, barrel, 0.5, 0.05, m["dark"], Vector3(0.0, 1.025, 0.0))
			_c(f, barrel, 0.16, 0.7, m["fabric"], Vector3(-0.5 if i % 2 == 0 else 0.5, 0.35, 0.3))
			_c(f, barrel, 0.06, 0.14, m["warm"], Vector3(0.0, 1.12, 0.0))
	var big: Dictionary = _isle(f, zone, 0.9, 0.9, Vector2.ZERO, 3)
	if not big.is_empty():
		_c(f, big, 0.05, 1.9, m["wood"], Vector3(0.0, 0.95, 0.0))
		_put(f, MeshFactory.sphere(0.42, 0.9), red_glow, big, Vector3(0.0, 2.2, 0.0))
		_c(f, big, 0.2, 0.06, m["dark"], Vector3(0.0, 2.68, 0.0))
	for i in _count(zone, 16.0, 1, 6):
		var s: Dictionary = _wall(f, zone, 0.7, 0.6, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			for k in 3:
				_b(f, s, Vector3(0.5, 0.3, 0.4), m["goods_c"] if k != 1 else m["goods_a"], Vector3(0.0, 0.15 + k * 0.3, 0.0))
		else:
			_chochin(f, s, red_glow, 1.6)
	var vend: Dictionary = _wall(f, zone, 1.0, 0.8, [], 3)
	if not vend.is_empty():
		_vending(f, vend, Vector3.ZERO, _emi(f, ICE, PANEL_GLOW))


# ==============================================================================
#  CLUB – dunkler Boden, nur Bühne, Kacheln und Hologramme leuchten
# ==============================================================================

const CLUB_DECK := Vector3(4.8, 0.5, 3.0)
const CLUB_RIM := Vector3(4.8, 0.06, 0.2)
const CLUB_BACK := Vector3(4.8, 2.4, 0.1)
const TRUSS_BEAM := Vector3(4.8, 0.12, 0.12)
const SPOT := Vector3(0.25, 0.25, 0.3)
const LENS := Vector3(0.2, 0.2, 0.04)


## HAUPTBÜHNE: Podest mit Stangen auf Leuchttellern, LED-Balken an der Rückwand und einer TRAVERSE auf vier
## Stützen mit drei Scheinwerfern in drei Farben – mit 2,9 m (SOLID_TOP_MAX) das Höchste im Club. Darüber dreht sich
## in jeder zweiten Zone ein Hologramm. Links und rechts Boxentürme, davor bleibt die Fläche frei, dahinter
## Stehtische und Lichtsäulen.
static func _club_stage(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var n := _pick_side(f, first)
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var third: Material = _emi(f, _neon(f, 4), 2.5)
	var plate: Material = _emi(f, m["neon_color"], 1.0)
	var small := _wall_len(first, n) < 6.0
	var stage: Dictionary = _mid(f, first, 5.0, 3.2, n, 28) if not small else {}
	if not stage.is_empty():
		_b(f, stage, CLUB_DECK, m["dark"], Vector3(0.0, 0.25, 0.0))
		_b(f, stage, CLUB_RIM, m["neon"], Vector3(0.0, 0.53, -1.4))
		_b(f, stage, CLUB_BACK, m["dark"], Vector3(0.0, 1.7, 1.45))
		for i in 4:
			_b(f, stage, LED_BAR, m["neon"] if i % 2 == 0 else second, Vector3(-1.8 + i * 1.2, 1.7, 1.37))
		var poles: int = 2 + f.rng.randi() % 2
		for i in poles:
			var x := (i - (poles - 1) / 2.0) * 1.5
			_c(f, stage, 0.4, 0.06, plate, Vector3(x, 0.53, -0.5))
			_c(f, stage, 0.04, 2.3, m["metal"], Vector3(x, 1.65, -0.5))
			# POLE DANCE: vor jeder Stange eine Tänzerin auf dem Leuchtteller (Ergänzung, kein put, kein Wurf)
			if _dancers_here(f):
				_place_dancer(f, stage, Vector3(x, 0.56, -0.62), DANCER_HEIGHT, 20.0 + float(i), HoloDancer.STAND)
		for x: float in [-2.3, 2.3]:
			for z: float in [-1.4, 1.4]:
				_c(f, stage, 0.06, 2.3, m["metal"], Vector3(x, 1.65, z))
		for z: float in [-1.4, 1.4]:
			_b(f, stage, TRUSS_BEAM, m["metal"], Vector3(0.0, 2.84, z))
		var lenses: Array = [m["neon"], second, third]
		for i in 3:
			_b(f, stage, SPOT, m["dark"], Vector3(-1.2 + i * 1.2, 2.66, -1.4))
			_b(f, stage, LENS, lenses[i], Vector3(-1.2 + i * 1.2, 2.52, -1.4))
		if _chance(f, 0.5):
			# Über der Traverse entfällt das Motiv, wenn vor den Stangen schon Tänzerinnen stehen (surface −2)
			_holo_shape(f, stage, Vector3(0.0, 3.05, 0.0), _hologram(f, m["neon_color"], 1.2, 0.8), 1 if _chance(f, 0.5) else 4, -2.0)
	elif small:
		stage = _mid(f, first, 3.0, 1.8, n, 8)
		if not stage.is_empty():
			_b(f, stage, Vector3(2.8, 0.4, 1.6), m["dark"], Vector3(0.0, 0.2, 0.0))
			_b(f, stage, Vector3(2.8, 0.06, 0.2), m["neon"], Vector3(0.0, 0.43, -0.7))
			_b(f, stage, Vector3(2.8, 2.2, 0.1), m["dark"], Vector3(0.0, 1.5, 0.8))
			for i in 3:
				_b(f, stage, LED_BAR, m["neon"] if i % 2 == 0 else second, Vector3(-1.0 + i * 1.0, 1.4, 0.72))
			_c(f, stage, 0.4, 0.06, plate, Vector3(0.0, 0.43, -0.1))
			_c(f, stage, 0.04, 2.4, m["metal"], Vector3(0.0, 1.6, -0.1))
	var towers: Array = _run(f, first, 0.8, 0.8, n, 5.4, 2, 2)
	for s: Dictionary in towers:
		_speaker(f, s, Vector3.ZERO, true)
	var room := _rest(first, n, 3.2)
	_reserve(f, _strip(room, n, 2.2).grow(-0.4))
	var glows: Array = [_emi(f, m["neon_color"], 1.2), _emi(f, _neon(f, 2), 1.2)]
	for i in parts.size():
		var area: Rect2 = room if i == 0 else parts[i]
		for k in _count(area, 30.0, 1, 3) if i > 0 else _count(area, 20.0, 0, 1):
			_club_lounge(f, area, m["velvet"], plate)
		_standing_tables(f, area, _count(area, 14.0, 1, 5), m["glass"], m["velvet"])
		for k in _count(area, 25.0, 1, 3):
			var col: Dictionary = _wall(f, area, 0.5, 0.5, [], 3)
			if col.is_empty():
				break
			_light_column(f, col, glows[(i + k) % 2])


const DJ_RISER := Vector3(3.8, 0.6, 2.2)
const DJ_FRONT := Vector3(3.8, 0.55, 0.05)
const DJ_DESK := Vector3(2.4, 0.5, 0.8)
const DJ_BACK := Vector3(3.8, 2.2, 0.1)
const DJ_TILE := Vector3(1.1, 0.9, 0.04)


## DJ-ALTAR: Podest mit Leuchtfront, Pult mit zwei Tellern, dahinter eine LED-Wand aus sechs Kacheln in drei
## Farben und zwei Boxentürme – und ÜBER dem Pult der HOLO-VISUALIZER (Ringtrichter oder Planet, dreht sich).
## Vor dem Altar bleibt die Fläche frei; Subwoofer und Lichtsäulen flankieren sie.
static func _club_dj(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var n := _pick_side(f, first)
	var tiles: Array = [_emi(f, m["neon_color"], 1.2), _emi(f, _neon(f, 2), 1.2), _emi(f, _neon(f, 4), 1.0)]
	var holo: Material = _hologram(f, _neon(f, 2), 1.3, 1.0)
	var altar: Dictionary = _mid(f, first, 4.0, 2.4, n, 22)
	if altar.is_empty():
		altar = _mid(f, first, 4.0, 2.4, -n, 22)
	if not altar.is_empty():
		_b(f, altar, DJ_RISER, m["dark"], Vector3(0.0, 0.3, 0.0))
		_b(f, altar, DJ_FRONT, tiles[2], Vector3(0.0, 0.3, -1.13))
		_b(f, altar, DJ_DESK, m["dark"], Vector3(0.0, 0.85, -0.3))
		for x: float in [-0.7, 0.7]:
			_c(f, altar, 0.22, 0.05, m["metal"], Vector3(x, 1.125, -0.3))
		_b(f, altar, Vector3(0.5, 0.08, 0.35), m["metal"], Vector3(0.0, 1.14, -0.3))
		_b(f, altar, MONITOR, m["screen"], Vector3(0.0, 1.3, 0.0))
		_b(f, altar, DJ_BACK, m["dark"], Vector3(0.0, 1.7, 1.05))
		for i in 6:
			_b(f, altar, DJ_TILE, tiles[(i + i / 3) % 3], Vector3(-1.2 + (i % 3) * 1.2, 1.2 + (i / 3) * 1.0, 0.98))
		for x: float in [-1.5, 1.5]:
			_speaker(f, altar, Vector3(x, 0.6, 0.4), true)
		_holo_shape(f, altar, Vector3(0.0, 2.1, -0.3), holo, 1 if _chance(f, 0.6) else 0, 1.18, HoloDancer.STAND)   # Go-go auf dem DJ-Pult
	var room := _rest(first, n, 2.4)
	_reserve(f, _strip(room, n, 2.4).grow(-0.4))
	for i in parts.size():
		var area: Rect2 = room if i == 0 else parts[i]
		for k in _count(area, 16.0, 1, 4):
			var s: Dictionary = _wall(f, area, 1.0, 0.9, [], 3)
			if s.is_empty():
				break
			if k % 2 == 0:
				_b(f, s, Vector3(0.9, 0.9, 0.8), m["dark"], Vector3(0.0, 0.45, 0.0))
				_b(f, s, Vector3(0.6, 0.6, 0.05), m["metal"], Vector3(0.0, 0.45, -0.42))
				_b(f, s, Vector3(0.9, 0.06, 0.2), tiles[k % 3], Vector3(0.0, 0.93, -0.3))
			else:
				_light_column(f, s, tiles[(i + k) % 3])
		_standing_tables(f, area, _count(area, 22.0, 0, 3), m["glass"], m["velvet"])
		if i > 0:
			var pod: Dictionary = _center(f, area, 1.2, 1.2, n, 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, tiles[1], 1)
			for k in _count(area, 30.0, 1, 3):
				_club_lounge(f, area, m["velvet"], tiles[0])
		else:
			for k in _count(area, 20.0, 0, 1):
				_club_lounge(f, area, m["velvet"], tiles[0])


const DANCE_TILE := Vector2(1.4, 1.4)
const DANCE_PITCH := Vector2(1.5, 1.5)


## TANZFLÄCHE: Leuchtkacheln in DREI Farben (Energie 1,0 / 0,9 / 0,75 – alles unter der Glow-Schwelle, sonst
## wird aus 36 m² Kachel ein weißer Fleck), begehbar und für Möbel gesperrt. An den vier Ecken Lichtsäulen,
## über zweien davon (der Diagonale) kreisen in jeder zweiten Zone Hologramm-Ringe – alle vier Ecken waren in
## einer 16-m-Zone 32 Hologramm-Meshes und wieder eine Symmetrie. Am Rand Stehtische und Subwoofer – die Mitte bleibt
## leer, das ist der Negativraum des Clubs.
static func _club_dancefloor(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var tiles: Array = [_emi(f, m["neon_color"], 1.0), _emi(f, _neon(f, 2), 0.9), _emi(f, _neon(f, 4), 0.75)]
	var glow: Material = _emi(f, m["neon_color"], 1.4)
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, _neon(f, 2), 1.2, 1.1)
	for part: Rect2 in _parts(f, zone):
		var cols := clampi(int((part.size.x - 2.8) / 1.5), 1, 6)
		var rows := clampi(int((part.size.y - 2.8) / 1.5), 1, 6)
		var field := _tiles(f, part, part.get_center(), cols, rows, DANCE_TILE, DANCE_PITCH, _shuffled(f, tiles))
		_reserve(f, field)
		# GO-GO: In der Mitte des Kachelfelds tanzt eine Tänzerin, ab 3 x 3 Kacheln zwei. Das Feld ist reserviert (frei von
		# Möbeln); sie hängt ohne Stellplatz an der Etage – kein Wurf, kein put, das Budget bleibt.
		if _dancers_here(f):
			# zwei auf Kachelmitten: bei gerader Spaltenzahl ±eine halbe Teilung, sonst ±eine ganze
			var dx := DANCE_PITCH.x * (0.5 if cols % 2 == 0 else 1.0)
			var offsets: Array = [Vector2.ZERO] if cols * rows < 9 or cols < 2 else [Vector2(-dx, 0.0), Vector2(dx, 0.0)]
			for o: Vector2 in offsets:
				_floor_dancer(f, field.get_center() + o, 19.0)
		var corners: Array = _corners(f, field, part, 0.5, 6)
		for i in corners.size():
			var s: Dictionary = corners[i]
			_light_column(f, s, glow)
			if holo != null and (i == 0 or i == 3):
				_t(f, s, 0.2, 0.4, holo, Vector3(0.0, 2.75, 0.0))
				_t(f, s, 0.3, 0.5, holo, Vector3(0.0, 3.05, 0.0))
		for i in _count(part, 20.0, 1, 4):
			var sub: Dictionary = _wall(f, part, 1.0, 0.9, [], 3)
			if sub.is_empty():
				break
			_b(f, sub, Vector3(0.9, 0.9, 0.8), m["dark"], Vector3(0.0, 0.45, 0.0))
			_b(f, sub, Vector3(0.6, 0.6, 0.05), m["metal"], Vector3(0.0, 0.45, -0.42))
			_b(f, sub, Vector3(0.9, 0.06, 0.2), m["neon"], Vector3(0.0, 0.93, -0.3))
	_standing_tables(f, zone, _count(zone, 25.0, 1, 6), m["glass"], m["velvet"])


const CAGE_R := 0.8


## KÄFIGPODESTE: runde und eckige Podeste im weiten Raster, jedes mit Leuchtboden, Stange und einem Käfig aus
## Stäben mit Deckenring – Silhouetten wie Laternen. Rund und eckig wechseln sich ab; in vier von zehn Zonen
## steht im ersten Käfig keine Stange, sondern eine HOLO-TÄNZERIN.
static func _club_cages(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var floors: Array = [_emi(f, m["neon_color"], 1.0), _emi(f, _neon(f, 2), 1.0)]
	var holo: Material = null
	var quad: Mesh = null
	if _chance(f, 0.4):
		holo = _projection(f, m["neon_color"], _neon(f, 2), CONTENT_DANCER, FIGURE_QUAD, 1.7, true)
		quad = _quad(FIGURE_QUAD)
	var index := 0
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var pods: Array = _grid(f, part, 2.0, 2.0, facing, Vector2(2.2, 2.2), 12, _count(part, 16.0, 1, 5))
		for s: Dictionary in pods:
			var round_cage := index % 2 == 0
			if round_cage:
				_c(f, s, 0.95, 0.5, m["dark"], Vector3(0.0, 0.25, 0.0))
				_c(f, s, 0.78, 0.04, floors[index % 2], Vector3(0.0, 0.52, 0.0))
				_t(f, s, 0.78, 0.98, m["neon"], Vector3(0.0, 0.5, 0.0))
				for k in 6:
					var a := k * TAU / 6.0
					_c(f, s, 0.04, 2.0, m["metal"], Vector3(cos(a) * CAGE_R, 1.5, sin(a) * CAGE_R))
				_t(f, s, 0.74, 0.86, m["metal"], Vector3(0.0, 2.5, 0.0))
			else:
				_b(f, s, Vector3(1.8, 0.5, 1.8), m["dark"], Vector3(0.0, 0.25, 0.0))
				_put(f, MeshFactory.plane(Vector2(1.5, 1.5)), floors[index % 2], s, Vector3(0.0, 0.51, 0.0))
				for x: float in [-0.82, 0.82]:
					for z: float in [-0.82, 0.82]:
						_b(f, s, Vector3(0.08, 2.0, 0.08), m["metal"], Vector3(x, 1.5, z))
					_b(f, s, Vector3(0.08, 0.08, 1.72), m["metal"], Vector3(x, 2.5, 0.0))
				_b(f, s, Vector3(1.72, 0.08, 0.2), m["neon"], Vector3(0.0, 2.5, -0.78))
			if holo != null and index == 0:
				_holo_dancer(f, s, Vector3(0.0, 0.53, 0.0), quad, holo, 0.55 + FIGURE_QUAD.y / 2.0)
			else:
				_c(f, s, 0.04, 2.0, m["metal"], Vector3(0.0, 1.5, 0.0))
			index += 1
		_standing_tables(f, part, _count(part, 25.0, 1, 3), m["glass"], m["velvet"])
	for i in _count(zone, 30.0, 1, 5):
		var col: Dictionary = _wall(f, zone, 0.5, 0.5, [], 3)
		if col.is_empty():
			break
		_light_column(f, col, _emi(f, _neon(f, 2 * (i % 2)), 1.2))


const VIP_DECK := Vector3(4.8, 0.3, 3.2)
const VIP_RIM := Vector3(4.8, 0.06, 0.2)
const VIP_SOFA := Vector3(3.6, 0.42, 0.9)
const VIP_SOFA_BACK := Vector3(3.6, 0.5, 0.22)
const VIP_WING := Vector3(0.9, 0.42, 1.6)


## VIP-PODEST: erhöhtes Deck mit goldwarmer Leuchtkante, U aus Sofas, Leuchttisch mit Flaschen, Absperrkordel
## an Messingpfosten und Stufe – EIN Stück (das Deck ist ohnehin massiv). Über dem Tisch in jeder zweiten Zone
## ein Hologramm. Daneben Sektpyramide, Flaschenkühlschrank und Palmen.
static func _club_vip(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloth: Material = _pick(f, [m["velvet"], m["fabric"], _chr(f, Color(0.1, 0.1, 0.14), 0.5, 0.3)])
	var gold: Material = _pick(f, [m["warm"], m["neon"]])
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, m["neon_color"], 1.2, 0.6)
	var shape: int = f.rng.randi() % 4
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var flip := _flip(f)
		var deck: Dictionary = _mid(f, part, 5.0, 3.4, n, 22)
		if not deck.is_empty():
			_b(f, deck, VIP_DECK, m["dark"], Vector3(0.0, 0.15, 0.0))
			_b(f, deck, VIP_RIM, gold, Vector3(0.0, 0.33, -1.5))
			_b(f, deck, VIP_SOFA, cloth, Vector3(0.0, 0.51, 1.05))
			_b(f, deck, VIP_SOFA_BACK, cloth, Vector3(0.0, 0.95, 1.42))
			for x: float in [-1.9, 1.9]:
				_b(f, deck, VIP_WING, cloth, Vector3(x, 0.51, -0.2))
			_b(f, deck, Vector3(1.4, 0.35, 0.7), m["dark"], Vector3(0.0, 0.475, -0.1))
			_b(f, deck, Vector3(1.3, 0.03, 0.6), _emi(f, m["neon_color"], 1.2), Vector3(0.0, 0.665, -0.1))
			_c(f, deck, 0.12, 0.25, m["metal"], Vector3(flip * 0.4, 0.8, -0.1))
			_c(f, deck, 0.04, 0.3, m["goods_c"], Vector3(-flip * 0.3, 0.83, 0.0))
			for x: float in [-2.3, -0.7, 2.3]:
				_c(f, deck, 0.05, 0.9, m["goods_c"], Vector3(flip * x, 0.75, -1.45))
			_b(f, deck, Vector3(1.6, 0.06, 0.06), m["fabric"], Vector3(flip * -1.5, 1.1, -1.45))
			_b(f, deck, Vector3(1.4, 0.15, 0.3), m["dark"], Vector3(flip * 0.8, 0.075, -1.55))
			if holo != null:
				_holo_shape(f, deck, Vector3(0.0, 1.3, -0.1), holo, shape, 0.68)
		var room := _rest(part, n, 3.4)
		for k in _count(room, 20.0, 0, 2):
			_club_lounge(f, room, cloth, _emi(f, m["neon_color"], 1.2))
		var tower: Dictionary = _isle(f, room, 1.3, 1.3, Vector2.ZERO, 5)
		if not tower.is_empty():
			_round_table(f, tower, Vector3.ZERO, m["dark"], 0.75)
			var glass: Material = _emi(f, Color(1.0, 0.85, 0.55), 1.0)
			_c(f, tower, 0.34, 0.12, glass, Vector3(0.0, 0.86, 0.0))
			_c(f, tower, 0.24, 0.12, glass, Vector3(0.0, 0.98, 0.0))
			_c(f, tower, 0.13, 0.12, glass, Vector3(0.0, 1.1, 0.0))
	var fridge: Dictionary = _wall(f, zone, 1.5, 0.8, [], 2)
	if not fridge.is_empty():
		_b(f, fridge, Vector3(1.4, 2.0, 0.7), m["metal"], Vector3(0.0, 1.0, 0.05))
		_b(f, fridge, Vector3(1.2, 1.4, 0.05), _emi(f, ICE, PANEL_GLOW), Vector3(0.0, 1.05, -0.32))
	for i in _count(zone, 25.0, 1, 5):
		_plant_spot(f, zone, i % 2 == 0)
	_standing_tables(f, zone, _count(zone, 40.0, 0, 3), m["glass"], cloth)


const CHILL_RUG := Vector2(3.0, 3.0)


## CHILL-OUT: Teppichfelder in drei gedeckten Farben, auf jedem eine Wasserpfeife (oder einmal ein Hologramm-
## Projektor) und Bodenkissen an drei der vier Seiten – jedes fünfte Feld bleibt leer. Alles liegt unter 0,6 m;
## die Senkrechten sind Lavalampen-Säulen, ein Aquarium und Palmen am Rand.
static func _club_chill(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var rugs: Array = [m["velvet"], m["rug"], _chr(f, Color(0.14, 0.3, 0.36), 0.95)]
	var pillows: Array = [m["fabric"], m["goods_c"], m["velvet"], m["mint"]]
	var pipe_glow: Material = _emi(f, _neon(f, 2), 1.5)
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, m["neon_color"], 1.0, 0.4)
	var cells: Array = _cells(zone, 3.6)
	var skip: int = f.rng.randi() % 5
	for i in cells.size():
		var cell: Rect2 = cells[i]
		if cells.size() > 2 and (i + skip) % 5 == 4:
			continue
		_patch(f, zone, cell.get_center(), CHILL_RUG, rugs[i % 3])
		var mid: Dictionary = _center(f, cell, 0.95, 0.95, Vector2(0.0, 1.0), 6)
		if not mid.is_empty():
			if holo != null and i == 0:
				_projector(f, mid, Vector3.ZERO, holo, pipe_glow, 0 if _chance(f, 0.5) else 3)
			else:
				_c(f, mid, 0.3, 0.3, m["dark"], Vector3(0.0, 0.15, 0.0))
				_c(f, mid, 0.12, 0.5, pipe_glow, Vector3(0.0, 0.55, 0.0))
				_o(f, mid, 0.1, m["metal"], Vector3(0.0, 0.88, 0.0))
		var open: int = f.rng.randi() % 4
		for k in 4:
			if k == open:
				continue
			var seat: Dictionary = _mid(f, cell.grow(-0.3), 0.85, 0.85, SIDES_2D[k], 2)
			if seat.is_empty():
				continue
			if (i + k) % 3 == 0:
				_put(f, MeshFactory.sphere(0.4, 0.5), pillows[(i + k) % 4], seat, Vector3(0.0, 0.25, 0.0))
			else:
				_b(f, seat, Vector3(0.75, 0.2, 0.75), pillows[(i + k) % 4], Vector3(0.0, 0.1, 0.0))
				_b(f, seat, Vector3(0.7, 0.3, 0.2), pillows[(i + k + 1) % 4], Vector3(0.0, 0.35, 0.27))
	var tank: Dictionary = _wall(f, zone, 2.2, 0.7, [], 3)
	if not tank.is_empty():
		_b(f, tank, Vector3(2.0, 0.6, 0.5), m["dark"], Vector3(0.0, 0.3, 0.0))
		_b(f, tank, Vector3(2.0, 1.0, 0.5), _emi(f, Color(0.3, 0.8, 1.0), 1.0), Vector3(0.0, 1.1, 0.0))
		_b(f, tank, Vector3(2.0, 0.1, 0.5), m["dark"], Vector3(0.0, 1.65, 0.0))
	for i in _count(zone, 20.0, 1, 6):
		var s: Dictionary = _wall(f, zone, 0.9, 0.9, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			_light_column(f, s, _emi(f, _neon(f, 2 * (i % 4)), 1.0))
		else:
			_palm(f, s, Vector3.ZERO)


const ISLE_BAR_LONG := Vector3(4.0, 1.05, 0.5)
const ISLE_BAR_SIDE := Vector3(0.5, 1.05, 1.7)
const ISLE_TOP_LONG := Vector3(4.0, 0.04, 0.54)
const ISLE_TOP_SIDE := Vector3(0.54, 0.04, 1.7)
const ISLE_TOWER := Vector3(1.6, 2.2, 0.8)
## Leuchtboden des Flaschenturms: steht ringsum 0,05 m und an den Längsseiten 0,15 m über den Turm hinaus. Man
## sieht also nur ein 0,2 m hohes Leuchtband und die Standfläche der Flaschen – die erste Fassung (0,06 m hoch,
## oberster Boden AUF dem Turm, Energie 3,0) war von oben eine 1,5 m² große weiße Platte.
const ISLE_SHELF := Vector3(1.7, 0.2, 1.1)


## BARINSEL: ein Tresenring, in dessen Mitte ein Flaschenturm mit drei leuchtenden Böden steht, Hocker an beiden
## Längsseiten, über dem Turm ein drehendes Hologramm (Kristall oder Würfel). In schmalen Zonen wird daraus ein
## gerader Tresen mit demselben Turm dahinter. Rundherum Stehtische.
static func _club_bar(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var second: Material = _emi(f, _neon(f, 2), 2.0)
	var first: Material = _emi(f, m["neon_color"], 2.0)
	var top_a: Material = _area(f, m["neon_color"])
	var top_b: Material = _area(f, _neon(f, 2))
	var holo: Material = _hologram(f, _neon(f, 2), 1.2, 0.7)
	var goods: Array = [m["goods_a"], m["goods_c"], m["goods_b"]]
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		if _wall_len(part, facing) < 5.4 or _depth_of(part, facing) < 4.8:
			facing = Vector2(facing.y, facing.x)
		var front: Material = _pick(f, [m["dark"], m["metal"], m["velvet"]])
		var ring: Dictionary = {}
		if _wall_len(part, facing) >= 5.4 and _depth_of(part, facing) >= 4.8:
			ring = _center(f, part, 4.4, 3.8, facing, 26)
		if not ring.is_empty():
			for z: float in [-1.1, 1.1]:
				_b(f, ring, ISLE_BAR_LONG, front, Vector3(0.0, 0.525, z))
				_b(f, ring, ISLE_TOP_LONG, top_a, Vector3(0.0, 1.07, z))
				for i in 4:
					_c(f, ring, 0.17, 0.7, m["velvet"], Vector3(-1.5 + i * 1.0, 0.35, z * 1.5))
			for x: float in [-1.75, 1.75]:
				_b(f, ring, ISLE_BAR_SIDE, front, Vector3(x, 0.525, 0.0))
				_b(f, ring, ISLE_TOP_SIDE, top_b, Vector3(x, 1.07, 0.0))
			_b(f, ring, ISLE_TOWER, m["dark"], Vector3(0.0, 1.1, 0.0))
			for i in 3:
				_b(f, ring, ISLE_SHELF, second if i == 1 else first, Vector3(0.0, 0.7 + i * 0.6, 0.0))
			for i in 2:
				_b(f, ring, BOTTLES, goods[i], Vector3(-0.4 + i * 0.8, 0.95, -0.47))
				_b(f, ring, BOTTLES, goods[i + 1], Vector3(-0.4 + i * 0.8, 1.55, 0.47))
			_holo_shape(f, ring, Vector3(0.0, 2.5, 0.0), holo, 3 if _chance(f, 0.5) else 4, -1.0, HoloDancer.STAND,
				Vector3(1.75, 1.09, 0.0))   # auf der Seitenplatte des Tresenrings
		else:
			var n := _pick_side(f, part)
			var bar: Dictionary = _mid(f, part, 3.0, 2.2, n, 14)
			if not bar.is_empty():
				_b(f, bar, Vector3(3.0, 1.05, 0.5), front, Vector3(0.0, 0.525, -0.3))
				_b(f, bar, Vector3(3.0, 0.04, 0.54), top_a, Vector3(0.0, 1.07, -0.3))
				_b(f, bar, ISLE_TOWER, m["dark"], Vector3(0.0, 1.1, 0.6))
				for i in 3:
					_b(f, bar, ISLE_SHELF, second if i == 1 else first, Vector3(0.0, 0.7 + i * 0.6, 0.55))
				for i in 3:
					_c(f, bar, 0.17, 0.7, m["velvet"], Vector3(-1.0 + i * 1.0, 0.35, -0.85))
				_holo_shape(f, bar, Vector3(0.0, 2.5, 0.6), holo, 3, -1.0, HoloDancer.STAND, Vector3(0.9, 1.09, -0.3))   # auf dem Tresen
		_standing_tables(f, part, _count(part, 18.0, 1, 4), m["glass"], m["velvet"])
	for i in _count(zone, 40.0, 1, 4):
		var col: Dictionary = _wall(f, zone, 0.5, 0.5, [], 3)
		if col.is_empty():
			break
		_light_column(f, col, _emi(f, m["neon_color"], 1.2))


## HOLO-TÄNZERINNEN: Podeste mit Projektortellern im lockeren Raster, auf jedem eine 3D-Holo-Tänzerin (_holo_dancer;
## ohne Modell die alte, zur Kamera gedrehte Projektion), um jedes Podest ein Leuchtring am Boden. Ein Leitpult mit
## Bildschirmen in zwei Farben steuert die Show; Absperrpfosten und Stehtische am Rand.
static func _club_holo(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var dancer := _projection(f, m["neon_color"], _neon(f, 2), CONTENT_DANCER, FIGURE_QUAD, 1.8, true)
	var quad := _quad(FIGURE_QUAD)
	var desk: Dictionary = _wall(f, zone, 2.4, 1.0, [], 7)
	if not desk.is_empty():
		_b(f, desk, Vector3(2.2, 0.9, 0.8), m["dark"], Vector3(0.0, 0.45, 0.05))
		_b(f, desk, Vector3(2.0, 0.06, 0.5), m["metal"], Vector3(0.0, 0.93, -0.05))
		for i in 3:
			_b(f, desk, MONITOR, m["screen"] if i % 2 == 0 else second, Vector3(-0.7 + i * 0.7, 1.15, 0.3))
		_b(f, desk, Vector3(1.8, 0.05, 0.2), m["led_green"], Vector3(0.0, 0.97, -0.2))
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var pods: Array = _grid(f, part, 2.4, 2.4, facing, Vector2(1.6, 1.6), 6, _count(part, 14.0, 1, 6))
		for i in pods.size():
			var s: Dictionary = pods[i]
			_c(f, s, 0.75, 0.3, m["dark"], Vector3(0.0, 0.15, 0.0))
			_t(f, s, 0.95, 1.15, m["neon"] if i % 2 == 0 else second, Vector3(0.0, 0.06, 0.0))
			_projector_base(f, s, Vector3(0.0, 0.3, 0.0), second if i % 2 == 0 else m["neon"])
			_holo_dancer(f, s, Vector3(0.0, 0.54, 0.0), quad, dancer, 0.65 + FIGURE_QUAD.y / 2.0)
	for k in _count(zone, 35.0, 1, 4):
		_club_lounge(f, zone, m["velvet"], _emi(f, m["neon_color"], 1.2))
	_standing_tables(f, zone, _count(zone, 22.0, 1, 6), m["glass"], m["velvet"])
	for i in _count(zone, 35.0, 1, 4):
		var col: Dictionary = _wall(f, zone, 0.5, 0.5, [], 3)
		if col.is_empty():
			break
		_light_column(f, col, _emi(f, _neon(f, 2 * (i % 2)), 1.2))


# ==============================================================================
#  SHOP / VERKAUF – Abteilungen eines Kaufhauses; der Eckladen nimmt sich einen Ausschnitt davon
# ==============================================================================

const RACK_CLOTHES := Vector3(0.7, 0.8, 0.45)
const TOY_GREEN := Color(0.25, 0.75, 0.35)   # Knallgrün als FARBE – die LED-Materialien der Palette sind für Flächen zu hell
const FITTING := Vector3(2.2, 2.2, 1.0)
const FITTING_CURTAIN := Vector3(0.9, 2.0, 0.06)
const PROMO_QUAD := Vector2(3.0, 2.0)


## Bank um einen Pflanzkübel (Ruheinsel der Verkaufsebene) – 8 Meshes auf 3,0 x 3,0.
static func _rest_island(f, s: Dictionary, seat: Material) -> void:
	var m: Dictionary = f.palette
	_b(f, s, Vector3(1.4, 0.6, 1.4), m["dark"], Vector3(0.0, 0.3, 0.0))
	_c(f, s, 0.06, 1.2, m["wood"], Vector3(0.0, 1.2, 0.0))
	_put(f, MeshFactory.sphere(0.6, 0.8), m["plant"], s, Vector3(0.0, 2.0, 0.0))
	_o(f, s, 0.35, m["plant"], Vector3(0.3, 1.5, 0.2))
	for z: float in [-1.15, 1.15]:
		_b(f, s, Vector3(1.6, 0.45, 0.45), seat, Vector3(0.0, 0.225, z))
	for x: float in [-1.15, 1.15]:
		_b(f, s, Vector3(0.45, 0.45, 1.6), seat, Vector3(x, 0.225, 0.0))


## MODE: Kleiderständer im Raster – jeder trägt zwei Farbblöcke, die Farben wandern durch sechs Stofftöne –,
## in der Mitte ein rundes PODEST mit Leuchtring und drei Schaufensterpuppen (oder, in jeder zweiten Zone,
## einem Holo-Model als stehende Projektion). An der Rückseite Umkleiden mit Vorhängen, dazu Leuchtspiegel
## und ein Tisch mit Accessoires.
static func _shop_fashion(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var cloths: Array = _shuffled(f, [m["fabric"], m["goods_b"], m["goods_c"], m["velvet"], m["linen"], m["mint"]])
	var holo: Material = null
	var quad: Mesh = null
	var with_holo := _chance(f, 0.5)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var booths: Dictionary = _mid(f, part, 2.4, 1.2, n, 4)
		if not booths.is_empty():
			_b(f, booths, FITTING, m["pale"], Vector3(0.0, 1.1, 0.05))
			for x: float in [-0.5, 0.5]:
				_b(f, booths, FITTING_CURTAIN, cloths[0] if x < 0.0 else cloths[3], Vector3(x, 1.0, -0.48))
			_b(f, booths, Vector3(2.2, 0.2, 0.08), m["neon"], Vector3(0.0, 2.1, -0.49))
		var podium: Dictionary = _center(f, part, 2.0, 2.0, n, 9)
		if not podium.is_empty():
			_c(f, podium, 0.9, 0.2, m["pale"], Vector3(0.0, 0.1, 0.0))
			_t(f, podium, 0.76, 0.96, m["neon"], Vector3(0.0, 0.2, 0.0))
			if with_holo:
				if holo == null:
					holo = _projection(f, m["neon_color"], _neon(f, 2), _pick(f, [CONTENT_DANCER, CONTENT_PORTRAIT]), FIGURE_QUAD, 1.7, true)
					quad = _quad(FIGURE_QUAD)
				_c(f, podium, 0.32, 0.04, m["screen"], Vector3(0.0, 0.22, 0.0))
				if _dancers_here(f):
					_place_dancer(f, podium, Vector3(0.0, 0.24, 0.0), DANCER_HEIGHT, 11.0, HoloDancer.STAND)
					f.meshes += 1
				else:
					_put(f, quad, holo, podium, Vector3(0.0, 0.3 + FIGURE_QUAD.y / 2.0, 0.0))
			else:
				for k in 3:
					var a := k * TAU / 3.0 + 0.5
					_mannequin(f, podium, Vector3(cos(a) * 0.45, 0.2, sin(a) * 0.45), cloths[k])
		var facing: Vector2 = _pick(f, SIDES_2D)
		var racks: Array = _grid(f, part, 1.8, 0.9, facing, Vector2(1.2, 1.5), 5, _count(part, 9.0, 2, 10))
		for i in racks.size():
			var s: Dictionary = racks[i]
			for x: float in [-0.8, 0.8]:
				_c(f, s, 0.03, 1.5, m["metal"], Vector3(x, 0.75, 0.0))
			_c(f, s, 0.03, 1.6, m["metal"], Vector3(0.0, 1.5, 0.0), true)
			_b(f, s, RACK_CLOTHES, cloths[i % 6], Vector3(-0.38, 1.05, 0.0))
			_b(f, s, RACK_CLOTHES, cloths[(i + 2) % 6], Vector3(0.38, 1.05, 0.0))
	for i in _count(zone, 25.0, 1, 5):
		if i % 2 == 0:
			var mirror: Dictionary = _wall(f, zone, 1.0, 0.3, [], 3)
			if mirror.is_empty():
				break
			_b(f, mirror, Vector3(0.8, 1.8, 0.05), _emi(f, Color(0.6, 0.9, 1.0), 0.8), Vector3(0.0, 0.95, 0.0))
			_b(f, mirror, Vector3(0.9, 0.08, 0.1), m["metal"], Vector3(0.0, 1.9, 0.0))
			_b(f, mirror, Vector3(0.9, 0.08, 0.2), m["metal"], Vector3(0.0, 0.04, 0.0))
		else:
			var table: Dictionary = _isle(f, zone, 1.8, 1.1, Vector2.ZERO, 5)
			if table.is_empty():
				break
			_b(f, table, Vector3(1.6, 0.8, 0.9), m["wood"], Vector3(0.0, 0.4, 0.0))
			for k in 3:
				_b(f, table, Vector3(0.4, 0.12, 0.5), cloths[(i + k) % 6], Vector3(-0.5 + k * 0.5, 0.86, 0.0))
			_o(f, table, 0.12, m["pale"], Vector3(0.6, 0.95, -0.3))
	_sign_spot(f, zone, [], m["neon"], m["screen"])


const DEMO_TABLE := Vector3(2.2, 0.85, 1.0)
const TABLET := Vector3(0.45, 0.04, 0.3)
const PHONE_STAND := Vector3(0.35, 0.3, 0.04)
const TV_PANEL := Vector3(1.3, 0.8, 0.05)


## ELEKTRONIK: weiße Vorführtische im Raster, darauf LEUCHTENDE GERÄTE in drei Farben und eine Lichtfuge am
## Sockel; an der Rückseite eine FERNSEHWAND aus zwei Reihen Bildschirmen, deren Farben durchwechseln. Eine
## Drohne auf dem Podest, ein Servicepult – und in sechs von zehn Zonen ein Produkt-Hologramm.
static func _shop_electronics(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var glows: Array = [_emi(f, m["neon_color"], 1.5), _emi(f, _neon(f, 2), 1.5), _emi(f, _neon(f, 4), 1.5)]
	var holo: Material = null
	if _chance(f, 0.6):
		holo = _hologram(f, m["neon_color"], 1.1, 0.8)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var length := snappedf(clampf(_wall_len(part, n) - 1.5, 3.0, 6.0), 1.5)
		var wall: Dictionary = _mid(f, part, length, 0.5, n, 12)
		if not wall.is_empty():
			_b(f, wall, Vector3(length, 2.3, 0.12), m["dark"], Vector3(0.0, 1.15, 0.15))
			var screens := int(length / 1.5)
			for i in screens:
				var x := (i - (screens - 1) / 2.0) * 1.5
				_b(f, wall, TV_PANEL, glows[i % 3], Vector3(x, 0.75, 0.06))
				_b(f, wall, TV_PANEL, glows[(i + 1) % 3], Vector3(x, 1.7, 0.06))
			_b(f, wall, Vector3(length, 0.08, 0.2), m["neon"], Vector3(0.0, 0.04, -0.1))
		var room := _rest(part, n, 1.6)
		var facing: Vector2 = _pick(f, SIDES_2D)
		var tables: Array = _grid(f, room, 2.4, 1.2, facing, Vector2(1.4, 1.7), 7, _count(part, 11.0, 1, 8))
		for i in tables.size():
			var s: Dictionary = tables[i]
			_b(f, s, DEMO_TABLE, m["white"], Vector3(0.0, 0.425, 0.0))
			_b(f, s, Vector3(2.0, 0.2, 0.06), glows[i % 3], Vector3(0.0, 0.12, -0.53))
			for k in 3:
				_b(f, s, TABLET, glows[(i + k) % 3], Vector3(-0.7 + k * 0.7, 0.87, -0.2))
			for x: float in [-0.5, 0.5]:
				_b(f, s, PHONE_STAND, glows[(i + 1) % 3] if x < 0.0 else m["screen"], Vector3(x, 1.0, 0.3))
		if holo != null:
			var pod: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, glows[1], _pick(f, [0, 3, 4]))
	var drone: Dictionary = _isle(f, zone, 1.2, 1.2, Vector2.ZERO, 7)
	if not drone.is_empty():
		_c(f, drone, 0.45, 0.9, m["white"], Vector3(0.0, 0.45, 0.0))
		_c(f, drone, 0.4, 0.04, glows[0], Vector3(0.0, 0.92, 0.0))
		_o(f, drone, 0.16, m["dark"], Vector3(0.0, 1.35, 0.0))
		for p: Vector2 in [Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
			_t(f, drone, 0.1, 0.16, m["metal"], Vector3(p.x, 1.42, p.y))
	var service: Dictionary = _wall(f, zone, 2.4, 1.0, [], 6)
	if not service.is_empty():
		_b(f, service, Vector3(2.2, 1.0, 0.7), m["pale"], Vector3(0.0, 0.5, 0.1))
		_b(f, service, Vector3(2.2, 0.04, 0.72), glows[1], Vector3(0.0, 1.02, 0.1))
		for x: float in [-0.6, 0.6]:
			_b(f, service, MONITOR, m["screen"], Vector3(x, 1.25, 0.2))
		_b(f, service, Vector3(1.6, 0.4, 0.04), glows[2], Vector3(0.0, 2.0, 0.42))
		_c(f, service, 0.03, 1.0, m["metal"], Vector3(0.0, 1.5, 0.42))


const HOLO_PODS_SPIN := 10    # Hologramm-Sockel je Zone, drehende Motive (je 2 bis 3 Meshes)
const HOLO_PODS_FLAT := 12    # ... mit Produkt-Projektion (je 1 Mesh)


## HOLO-GALERIE: Sockel im lockeren Raster, über zwei von dreien schwebt ein Produkt – je Zone entweder DREHENDE
## 3D-HOLOGRAMME (jeder Sockel ein anderes Motiv) oder zur Kamera gedrehte Produkt-Projektionen –, auf dem dritten
## liegt Ware zum Anfassen. Hohe und niedrige Sockel wechseln; dazwischen Infostelen, Bänke und viel freier
## Boden: Hier leuchtet nur die Ware. Die Hologramme sind je Zone GEDECKELT (HOLO_PODS_*, gleichmäßig auf die
## Teile verteilt): Ungedeckelt waren es 93 Hologramm-Meshes in einer 16-m-Zone und 154 auf einer Ladenhalle,
## gegenüber 20 bis 80 überall sonst – das Auge hat dann keinen Ruhepunkt mehr. Der Lichtkegel entfällt hier,
## die Leuchtscheibe auf dem Sockel ist die Lichtquelle.
static func _shop_holo_pedestals(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var spin := _chance(f, 0.55)
	var holo: Material = null
	var quad: Mesh = null
	if spin:
		holo = _hologram(f, m["neon_color"], 1.2, 0.7)
	else:
		holo = _projection(f, m["neon_color"], _neon(f, 2), _pick(f, [CONTENT_PRODUCT, CONTENT_PRODUCT, CONTENT_LOGO]), SCREEN_QUAD, 1.7, true)
		quad = _quad(SCREEN_QUAD)
	var ring: Material = m["neon"]
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var cap_a: Material = _area(f, m["neon_color"])
	var cap_b: Material = _area(f, _neon(f, 2))
	var body: Material = _pick(f, [m["white"], m["dark"], m["metal"]])
	var goods: Array = [m["goods_a"], m["goods_c"], m["goods_b"]]
	var index: int = f.rng.randi() % 5
	var parts: Array = _parts(f, zone)
	var per_part := maxi((HOLO_PODS_SPIN if spin else HOLO_PODS_FLAT) / parts.size(), 2)
	for part: Rect2 in parts:
		var facing: Vector2 = _pick(f, SIDES_2D)
		var holo_left := per_part
		var pods: Array = _grid(f, part, 1.4, 1.4, facing, Vector2(1.3, 1.3), 6, _count(part, 8.0, 1, 9))
		for s: Dictionary in pods:
			var tall := index % 2 == 0
			var h := 1.0 if tall else 0.5
			var first_color := index % 3 != 0
			_c(f, s, 0.5, h, body, Vector3(0.0, h / 2.0, 0.0))
			_c(f, s, 0.4, 0.04, cap_a if first_color else cap_b, Vector3(0.0, h + 0.02, 0.0))
			_t(f, s, 0.5, 0.7, ring if first_color else second, Vector3(0.0, 0.05, 0.0))
			if holo_left > 0 and index % 3 != 1:
				holo_left -= 1
				if spin:
					_holo_shape(f, s, Vector3(0.0, h + 0.35, 0.0), holo, index % 5, h + 0.04)
				elif _dancers_here(f):
					_place_dancer(f, s, Vector3(0.0, h + 0.04, 0.0), 1.35, 13.0)
					f.meshes += 1
				else:
					_put(f, quad, holo, s, Vector3(0.0, h + 0.2 + SCREEN_QUAD.y / 2.0, 0.0))
			else:
				var ware: Material = goods[index % 3]
				match index % 3:
					0:
						_b(f, s, Vector3(0.45, 0.3, 0.45), ware, Vector3(0.0, h + 0.19, 0.0))
						_o(f, s, 0.14, m["metal"], Vector3(0.0, h + 0.48, 0.0))
					1:
						_c(f, s, 0.16, 0.5, ware, Vector3(0.0, h + 0.29, 0.0))
						_c(f, s, 0.07, 0.14, m["metal"], Vector3(0.0, h + 0.61, 0.0))
					2:
						_t(f, s, 0.1, 0.26, m["metal"], Vector3(0.0, h + 0.12, 0.0))
						_o(f, s, 0.24, ware, Vector3(0.0, h + 0.4, 0.0))
			index += 1
	for i in _count(zone, 22.0, 1, 6):
		var s: Dictionary = _wall(f, zone, 1.9, 0.7, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			_b(f, s, Vector3(1.7, 0.45, 0.5), m["fabric"], Vector3(0.0, 0.225, 0.0))
			_b(f, s, Vector3(1.7, 0.4, 0.1), m["fabric"], Vector3(0.0, 0.65, 0.2))
		else:
			_b(f, s, Vector3(0.5, 1.7, 0.2), m["dark"], Vector3(0.0, 0.85, 0.1))
			_b(f, s, Vector3(0.4, 0.9, 0.04), m["screen"], Vector3(0.0, 1.15, -0.02))
			_b(f, s, Vector3(0.5, 0.08, 0.3), second, Vector3(0.0, 0.04, 0.05))
	_greenery(f, zone, _count(zone, 40.0, 0, 3))


const COSMETIC_COUNTER := Vector3(2.0, 0.95, 0.6)
const COSMETIC_TOP := Vector3(2.0, 0.04, 0.62)
const COSMETIC_MIRROR := Vector3(0.6, 0.7, 0.04)
const COSMETIC_BAR := Vector3(0.8, 0.2, 0.06)


## KOSMETIK: weiße Theken mit leuchtender Glasplatte im Raster, auf jeder ein Spiegel unter einer Lichtleiste
## und Döschen in Rot, Gold und Violett; in der Mitte ein DUFTTURM aus drei Leuchtscheiben, über dem in sechs
## von zehn Zonen ein Holo-Gesicht schwebt. An den Rändern Leuchtregale in Pastell und Schminkplätze.
static func _shop_cosmetics(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var blush: Material = _emi(f, Color(1.0, 0.6, 0.75), 1.2)
	var pastel: Array = [_chr(f, Color(0.9, 0.6, 0.7), 0.6), m["goods_c"], m["velvet"], _chr(f, Color(0.6, 0.8, 0.85), 0.6)]
	var holo: Material = null
	var quad: Mesh = null
	var with_holo := _chance(f, 0.6)
	for part: Rect2 in _parts(f, zone):
		var tower: Dictionary = _center(f, part, 1.2, 1.2, Vector2(0.0, 1.0), 8)
		if not tower.is_empty():
			_c(f, tower, 0.58, 1.0, m["white"], Vector3(0.0, 0.5, 0.0))
			_c(f, tower, 0.52, 0.06, blush, Vector3(0.0, 1.03, 0.0))
			_c(f, tower, 0.42, 0.3, m["white"], Vector3(0.0, 1.21, 0.0))
			_c(f, tower, 0.36, 0.06, m["warm"], Vector3(0.0, 1.39, 0.0))
			_c(f, tower, 0.1, 0.35, pastel[2], Vector3(0.0, 1.6, 0.0))
			_o(f, tower, 0.1, m["goods_c"], Vector3(0.0, 1.85, 0.0))
			if with_holo:
				if holo == null:
					holo = _projection(f, Color(1.0, 0.5, 0.75), m["neon_color"], CONTENT_PORTRAIT, SCREEN_QUAD, 1.6, true)
					quad = _quad(SCREEN_QUAD)
				if _dancers_here(f):
					_place_dancer(f, tower, Vector3(0.0, 1.95, 0.0), 1.3, 15.0, HoloDancer.FLOOR)   # kniend auf der Duftsäule
					f.meshes += 1
				else:
					_put(f, quad, holo, tower, Vector3(0.0, 2.9, 0.0))
		var facing: Vector2 = _pick(f, SIDES_2D)
		var counters: Array = _grid(f, part, 2.2, 1.4, facing, Vector2(1.2, 1.6), 8, _count(part, 10.0, 1, 8))
		for i in counters.size():
			var s: Dictionary = counters[i]
			_b(f, s, COSMETIC_COUNTER, m["white"], Vector3(0.0, 0.475, 0.3))
			_b(f, s, COSMETIC_TOP, blush if i % 2 == 0 else m["warm"], Vector3(0.0, 0.97, 0.3))
			for k in 3:
				_b(f, s, Vector3(0.35, 0.2, 0.25), pastel[(i + k) % 4], Vector3(-0.6 + k * 0.45, 1.09, 0.35))
			_b(f, s, COSMETIC_MIRROR, m["metal"], Vector3(0.65, 1.35, 0.4))
			_b(f, s, COSMETIC_BAR, m["warm"], Vector3(0.65, 1.82, 0.38))
			_c(f, s, 0.17, 0.55, pastel[i % 4], Vector3(0.0, 0.275, -0.4))
	for i in _count(zone, 25.0, 1, 4):
		var shelf: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
		if shelf.is_empty():
			break
		_shelf_lit(f, shelf, Vector3.ZERO, pastel, blush if i % 2 == 0 else m["warm"], 3, i)
	_greenery(f, zone, _count(zone, 40.0, 0, 3))


const FOOD_TABLE := Vector3(0.9, 0.75, 0.9)
const MENU_BOARD := Vector3(0.9, 0.5, 0.04)


## FOOD-COURT: Imbissstand mit farbigem VORDACH (von oben ein Farbblock: Rot, Gelb oder Mint), Leuchttafeln,
## Grillplatte und Dunst; davor Vierertische mit Hockern, deren Farbe tischweise wechselt. Tablettstation,
## Getränkeautomat und manchmal ein Schüssel-Hologramm über einem Projektor zwischen den Tischen.
static func _shop_foodcourt(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var awnings: Array = _shuffled(f, [m["goods_a"], m["goods_c"], m["mint"], m["goods_b"]])
	var boards: Array = [m["warm"], _emi(f, _neon(f, 2), 2.0)]
	var ember: Material = _emi(f, Color(1.0, 0.45, 0.1), 1.8)
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, Config.NEON_COLORS[2], 1.1, 0.5)
	var stall := 0
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var length := snappedf(clampf(_wall_len(part, n) - 1.5, 3.0, 5.0), 0.5)
		var s: Dictionary = _mid(f, part, length, 2.4, n, 16)
		if not s.is_empty():
			var awning: Material = awnings[stall % 4]
			_b(f, s, Vector3(length, 2.4, 0.12), m["dark"], Vector3(0.0, 1.2, 1.12))
			for i in 3:
				_b(f, s, MENU_BOARD, boards[i % 2], Vector3(-1.0 + i * 1.0, 1.9, 1.04))
			_b(f, s, Vector3(length - 0.4, 0.9, 0.6), m["metal"], Vector3(0.0, 0.45, 0.7))
			_b(f, s, Vector3(1.0, 0.04, 0.4), ember, Vector3(-0.5, 0.92, 0.7))
			_o(f, s, 0.2, m["white"], Vector3(-0.5, 1.4, 0.7))
			_o(f, s, 0.14, m["white"], Vector3(-0.3, 1.75, 0.75))
			_b(f, s, Vector3(length, 1.05, 0.5), awning, Vector3(0.0, 0.525, -0.5))
			_b(f, s, Vector3(length, 0.04, 0.54), m["white"], Vector3(0.0, 1.07, -0.5))
			for x: float in [-(length / 2.0 - 0.1), length / 2.0 - 0.1]:
				_c(f, s, 0.04, 1.3, m["metal"], Vector3(x, 1.75, -0.7))
			_b(f, s, Vector3(length, 0.12, 1.0), awning, Vector3(0.0, 2.45, -0.6))
			_b(f, s, Vector3(length, 0.2, 0.06), boards[stall % 2], Vector3(0.0, 2.28, -1.12))
			for x: float in [-0.6, 0.6]:
				_b(f, s, Vector3(0.4, 0.04, 0.3), m["pale"], Vector3(x, 1.11, -0.5))
			stall += 1
		var room := _rest(part, n, 3.2)
		var tables: Array = _grid(f, room, 2.0, 2.0, n, Vector2(0.8, 0.8), 7, _count(part, 9.0, 1, 9))
		for i in tables.size():
			var t: Dictionary = tables[i]
			_b(f, t, FOOD_TABLE, m["pale"], Vector3(0.0, 0.375, 0.0))
			for p: Vector2 in [Vector2(0.7, 0.0), Vector2(-0.7, 0.0), Vector2(0.0, 0.7), Vector2(0.0, -0.7)]:
				_c(f, t, 0.17, 0.45, awnings[i % 4], Vector3(p.x, 0.225, p.y))
			_b(f, t, Vector3(0.4, 0.04, 0.3), m["dark"], Vector3(0.1, 0.77, 0.0))
			_c(f, t, 0.06, 0.14, m["goods_a"] if i % 2 == 0 else m["white"], Vector3(-0.2, 0.82, 0.15))
		if holo != null:
			var pod: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, m["led_amber"], 0)
	var trays: Dictionary = _wall(f, zone, 1.6, 0.7, [], 5)
	if not trays.is_empty():
		_b(f, trays, Vector3(1.4, 1.3, 0.6), m["metal"], Vector3(0.0, 0.65, 0.0))
		for k in 3:
			_b(f, trays, Vector3(1.2, 0.05, 0.5), m["pale"], Vector3(0.0, 0.4 + k * 0.35, -0.06))
		_b(f, trays, Vector3(1.4, 0.06, 0.2), m["led_green"], Vector3(0.0, 1.33, -0.2))
	var vend: Dictionary = _wall(f, zone, 1.0, 0.8, [], 3)
	if not vend.is_empty():
		_vending(f, vend, Vector3.ZERO, _emi(f, ICE, PANEL_GLOW))
	_greenery(f, zone, _count(zone, 35.0, 1, 4))


const TILL := Vector3(2.4, 1.0, 0.7)
const TILL_TOP := Vector3(2.4, 0.04, 0.72)
const TILL_BELT := Vector3(1.2, 0.04, 0.4)
const LANE_SIGN := Vector3(0.4, 0.4, 0.06)
const TROLLEY := Vector3(0.5, 0.9, 0.8)


## KASSENZONE: Kassen in parallelen Gassen, jede mit Warenband, Bildschirm und einem NUMMERNSCHILD auf hoher
## Stange (grün = offen, amber = zu – gewürfelt): eine Reihe kleiner Lichter über Kopfhöhe. Dazu Selbstzahler-
## Säulen, Einkaufswagen-Bucht und Körbe. Keine Hologramme: Hier wird gezahlt, nicht geworben.
static func _shop_checkout(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var lanes: Array = _grid(f, part, 2.6, 1.7, facing, Vector2(2.4, 1.1), 10, _count(part, 10.0, 1, 8))
		for i in lanes.size():
			var s: Dictionary = lanes[i]
			_b(f, s, TILL, m["pale"], Vector3(0.0, 0.5, 0.2))
			_b(f, s, TILL_TOP, m["glass"], Vector3(0.0, 1.02, 0.2))
			_b(f, s, TILL_BELT, m["dark"], Vector3(-0.5, 1.06, 0.2))
			_b(f, s, MONITOR, m["screen"], Vector3(0.7, 1.22, 0.2))
			_chair(f, s, Vector3(0.7, 0.0, -0.5), -1.0, m["dark"])
			_c(f, s, 0.03, 1.4, m["metal"], Vector3(1.1, 1.7, 0.2))
			_b(f, s, LANE_SIGN, m["led_green"] if _chance(f, 0.7) else m["led_amber"], Vector3(1.1, 2.5, 0.2))
			_b(f, s, Vector3(0.3, 0.5, 0.5), m["goods_a"] if i % 2 == 0 else m["goods_c"], Vector3(-1.0, 1.29, 0.2))
	var kiosks: Array = _run(f, zone, 0.8, 0.7, _pick_side(f, zone), 0.4, 3, _count(zone, 16.0, 1, 6))
	for s: Dictionary in kiosks:
		_b(f, s, Vector3(0.6, 1.4, 0.5), m["white"], Vector3(0.0, 0.7, 0.05))
		_b(f, s, Vector3(0.45, 0.4, 0.04), m["screen"], Vector3(0.0, 1.1, -0.22))
		_b(f, s, Vector3(0.5, 0.2, 0.06), m["slit"], Vector3(0.0, 0.8, -0.23))
	for i in _count(zone, 30.0, 1, 3):
		var bay: Dictionary = _wall(f, zone, 2.0, 1.0, [], 7)
		if bay.is_empty():
			break
		for k in 3:
			_b(f, bay, TROLLEY, m["metal"], Vector3(-0.6 + k * 0.6, 0.55, 0.0))
			_b(f, bay, Vector3(0.5, 0.06, 0.06), m["goods_a"] if i % 2 == 0 else m["goods_b"], Vector3(-0.6 + k * 0.6, 1.05, -0.4))
		_b(f, bay, Vector3(1.9, 0.04, 0.2), m["led_green"], Vector3(0.0, 0.05, -0.4))
	for i in _count(zone, 40.0, 1, 3):
		var baskets: Dictionary = _wall(f, zone, 0.6, 0.6, [], 3)
		if baskets.is_empty():
			break
		for k in 3:
			_b(f, baskets, Vector3(0.45, 0.2, 0.35), m["goods_a"] if k % 2 == 0 else m["goods_b"], Vector3(0.0, 0.1 + k * 0.2, 0.0))


const ESC_GLASS := Vector3(1.4, 0.6, 0.05)
const ESC_RAIL := Vector3(1.4, 0.08, 0.2)
const ESC_LANDING := Vector3(1.2, 0.06, 2.3)


## ROLLTREPPENKERN: zwei gegenläufige Treppen nebeneinander, als Stufenblöcke bis 2 m Höhe gebaut (put() kann
## nichts schräg stellen – vier Stufen lesen sich aus 50° Neigung genauso), mit Glasbalustrade und leuchtendem
## Handlauf außen: ein X aus zwei Lichtlinien. EIN Stück, die Maschine ist ohnehin massiv. Daneben eine
## Infotheke mit liegender Holo-Übersicht; weitere Teile der Zone werden Ruheinseln mit Bank und Baum.
static func _shop_escalator(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var facing: Vector2 = Vector2(0.0, 1.0) if first.size.x >= first.size.y else Vector2(1.0, 0.0)
	var rail: Material = _emi(f, m["neon_color"], 2.5)
	var glass: Material = _emi(f, Color(0.6, 0.9, 1.0), 0.8)
	var core: Dictionary = {}
	if _wall_len(first, facing) >= 8.0:
		core = _center(f, first, 7.2, 2.6, facing, 30)
	if not core.is_empty():
		for lane in 2:
			var dir := 1.0 if lane == 0 else -1.0
			var z := -0.6 if lane == 0 else 0.6
			var outer := -1.1 if lane == 0 else 1.1
			for k in 4:
				var x := dir * (-2.1 + k * 1.4)
				var top := 0.5 * (k + 1)
				_b(f, core, Vector3(1.4, top, 1.0), m["dark"], Vector3(x, top / 2.0, z))
				_b(f, core, ESC_GLASS, glass, Vector3(x, top + 0.3, outer))
				_b(f, core, ESC_RAIL, rail, Vector3(x, top + 0.64, outer))
		for x: float in [-3.0, 3.0]:
			_b(f, core, ESC_LANDING, m["metal"], Vector3(x, 0.03, 0.0))
		_b(f, core, Vector3(5.6, 0.3, 0.12), m["metal"], Vector3(0.0, 0.15, 0.0))
	var info: Dictionary = _isle(f, first, 1.8, 1.8, Vector2.ZERO, 5)
	if not info.is_empty():
		_c(f, info, 0.8, 1.0, m["white"], Vector3(0.0, 0.5, 0.0))
		_c(f, info, 0.82, 0.05, _area(f, m["neon_color"]), Vector3(0.0, 1.02, 0.0))
		_b(f, info, MONITOR, m["screen"], Vector3(0.3, 1.25, 0.0))
		var plan := _projection(f, m["neon_color"], _neon(f, 2), _pick(f, [CONTENT_LOGO, CONTENT_TICKER]), HOLO_PLANE, 1.6, false)
		_put(f, MeshFactory.plane(HOLO_PLANE), plan, info, Vector3(0.0, 1.9, 0.0))
	var seats: Array = [m["fabric"], m["mint"], m["goods_b"]]
	for i in parts.size():
		var area: Rect2 = parts[i]
		var wanted := _count(area, 25.0, 1, 4) if i > 0 else 2
		for k in wanted:
			var isle: Dictionary = _isle(f, area, 3.0, 3.0, Vector2.ZERO, 8)
			if isle.is_empty():
				break
			_rest_island(f, isle, seats[(i + k) % 3])
		for k in _count(area, 35.0, 1, 3):
			var cart: Dictionary = _isle(f, area, 2.4, 1.5, Vector2.ZERO, 9)
			if cart.is_empty():
				break
			var awning: Material = seats[(i + k + 1) % 3]
			_b(f, cart, Vector3(2.0, 0.9, 1.0), m["pale"], Vector3(0.0, 0.45, 0.0))
			for x: float in [-0.95, 0.95]:
				_c(f, cart, 0.03, 1.2, m["metal"], Vector3(x, 1.5, 0.0))
			_b(f, cart, Vector3(2.3, 0.1, 1.4), awning, Vector3(0.0, 2.15, 0.0))
			_b(f, cart, Vector3(2.0, 0.2, 0.06), rail, Vector3(0.0, 2.0, -0.72))
			for g in 3:
				_b(f, cart, Vector3(0.5, 0.25, 0.6), [m["goods_a"], m["goods_c"], m["goods_b"]][g], Vector3(-0.65 + g * 0.65, 1.03, 0.0))
	for i in _count(zone, 30.0, 1, 5):
		var pylon: Dictionary = _wall(f, zone, 0.8, 0.8, [], 3)
		if pylon.is_empty():
			break
		_c(f, pylon, 0.22, 1.8, m["dark"], Vector3(0.0, 0.9, 0.0))
		for z: float in [-0.24, 0.24]:
			_b(f, pylon, Vector3(0.5, 0.9, 0.04), m["screen"] if i % 2 == 0 else rail, Vector3(0.0, 1.3, z))
	_greenery(f, zone, _count(zone, 40.0, 1, 3))


const SHOE_WALL := Vector3(2.0, 2.2, 0.08)
const SHOE_SHELF := Vector3(1.9, 0.04, 0.3)
const SHOE := Vector3(0.32, 0.14, 0.26)


## SCHUHWAND: eine von hinten LEUCHTENDE Wand (schwach, 0,8 – sie ist groß) mit drei dunklen Böden, auf denen
## Schuhpaare als kleine Farbtupfer stehen; davor Anprobierbänke auf Teppich mit Fußspiegel und Kartonstapel.
## Ein Heldensockel mit einem einzelnen Sneaker, über dem sich manchmal ein Hologramm dreht.
static func _shop_shoes(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var back_glow: Material = _emi(f, Color(0.85, 0.93, 1.0).lerp(m["neon_color"], 0.2), 0.8)
	var colors: Array = [m["goods_a"], m["white"], m["goods_c"], m["dark"], m["goods_b"], m["led_green"]]
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, m["neon_color"], 1.2, 1.0)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var walls: Array = _run(f, part, 2.1, 0.5, n, 0.0, 10, _count(part, 12.0, 1, 5))
		for i in walls.size():
			var s: Dictionary = walls[i]
			_b(f, s, SHOE_WALL, back_glow, Vector3(0.0, 1.1, 0.2))
			for k in 3:
				var y := 0.5 + k * 0.6
				_b(f, s, SHOE_SHELF, m["dark"], Vector3(0.0, y, 0.0))
				for x: float in [-0.5, 0.5]:
					_b(f, s, SHOE, colors[(i + k + int(x + 1.0)) % 6], Vector3(x, y + 0.09, 0.0))
		var room := _rest(part, n, 1.4)
		var benches: Array = _grid(f, room, 2.0, 1.6, n, Vector2(1.4, 1.4), 6, _count(part, 14.0, 1, 5))
		for i in benches.size():
			var s: Dictionary = benches[i]
			_put(f, MeshFactory.plane(Vector2(1.9, 1.5)), m["rug"] if i % 2 == 0 else m["velvet"], s, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))
			_b(f, s, Vector3(1.7, 0.45, 0.5), m["linen"], Vector3(0.0, 0.225, 0.3))
			_b(f, s, Vector3(0.5, 0.4, 0.05), m["metal"], Vector3(-0.5, 0.2, -0.55))
			for k in 2:
				_b(f, s, Vector3(0.4, 0.15, 0.3), colors[(i + k) % 6], Vector3(0.55, 0.075 + k * 0.15, -0.4))
		var hero: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 7)
		if not hero.is_empty():
			_b(f, hero, Vector3(0.6, 1.0, 0.6), m["white"], Vector3(0.0, 0.5, 0.0))
			_b(f, hero, Vector3(0.62, 0.04, 0.62), m["neon"], Vector3(0.0, 1.02, 0.0))
			_b(f, hero, Vector3(0.4, 0.16, 0.2), colors[f.rng.randi() % 6], Vector3(0.0, 1.12, 0.0))
			if holo != null:
				_holo_shape(f, hero, Vector3(0.0, 1.5, 0.0), holo, 4, 1.2, HoloDancer.STAND)
	_sign_spot(f, zone, [], m["neon"], m["glass"])
	_greenery(f, zone, _count(zone, 40.0, 0, 3))


## SPIELZEUG: in der Mitte ein RIESEN-MASKOTTCHEN als Hologramm aus Kugeln (Bär mit Ohren und Armen, 3 m hoch –
## Kugeln dürfen neben der Drehachse sitzen, ihre Drehung sieht man nicht), rundherum Bällebad, Klötzchenturm,
## Roboterparade, Kapselautomaten und Leuchtregale in Knallfarben. Die bunteste Zone des Hauses.
static func _shop_toys(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var toys: Array = [m["goods_a"], m["goods_c"], m["goods_b"], _chr(f, TOY_GREEN, 0.7), m["fabric"]]
	var holo: Material = _hologram(f, _pick(f, [Config.NEON_COLORS[4], Config.NEON_COLORS[0], Config.NEON_COLORS[1]]), 0.9, 0.4)
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var mascot: Dictionary = _center(f, first, 2.4, 2.4, Vector2(0.0, 1.0), 10)
	if not mascot.is_empty():
		_c(f, mascot, 1.1, 0.3, m["goods_c"], Vector3(0.0, 0.15, 0.0))
		_t(f, mascot, 0.9, 1.1, m["neon"], Vector3(0.0, 0.3, 0.0))
		_o(f, mascot, 0.7, holo, Vector3(0.0, 1.3, 0.0))
		_o(f, mascot, 0.5, holo, Vector3(0.0, 2.35, 0.0))
		for x: float in [-0.4, 0.4]:
			_o(f, mascot, 0.2, holo, Vector3(x, 2.85, 0.0))
			_o(f, mascot, 0.24, holo, Vector3(x * 1.9, 1.55, 0.0))
	for i in parts.size():
		var part: Rect2 = parts[i]
		var pit: Dictionary = _isle(f, part, 2.6, 2.6, Vector2.ZERO, 11)
		if not pit.is_empty():
			for z: float in [-1.15, 1.15]:
				_b(f, pit, Vector3(2.6, 0.5, 0.3), toys[(i + 2) % 5], Vector3(0.0, 0.25, z))
			for x: float in [-1.15, 1.15]:
				_b(f, pit, Vector3(0.3, 0.5, 2.0), toys[(i + 3) % 5], Vector3(x, 0.25, 0.0))
			_put(f, MeshFactory.plane(Vector2(2.0, 2.0)), toys[i % 5], pit, Vector3(0.0, 0.3, 0.0))
			for k in 5:
				_o(f, pit, 0.16, toys[(k + 1) % 5], Vector3(-0.7 + k * 0.35, 0.4, -0.5 + (k * 3 % 4) * 0.35))
		var blocks: Dictionary = _isle(f, part, 1.9, 1.3, Vector2.ZERO, 6)
		if not blocks.is_empty():
			for k in 3:
				_b(f, blocks, Vector3(0.6, 0.6, 0.6), toys[k], Vector3(-0.6 + k * 0.6, 0.3, 0.0))
			for k in 2:
				_b(f, blocks, Vector3(0.6, 0.6, 0.6), toys[k + 3], Vector3(-0.3 + k * 0.6, 0.9, 0.0))
			_b(f, blocks, Vector3(0.6, 0.6, 0.6), toys[1], Vector3(0.0, 1.5, 0.0))
		var robots: Array = _run(f, part, 0.8, 0.8, _pick_side(f, part), 0.2, 4, _count(part, 16.0, 1, 5))
		for k in robots.size():
			var s: Dictionary = robots[k]
			_b(f, s, Vector3(0.5, 0.7, 0.4), toys[(i + k) % 5], Vector3(0.0, 0.55, 0.0))
			_b(f, s, Vector3(0.36, 0.3, 0.3), m["metal"], Vector3(0.0, 1.05, 0.0))
			_b(f, s, Vector3(0.24, 0.08, 0.04), m["screen"], Vector3(0.0, 1.08, -0.16))
			_b(f, s, Vector3(0.6, 0.2, 0.5), m["dark"], Vector3(0.0, 0.1, 0.0))
	var gacha: Array = _run(f, zone, 0.7, 0.7, _pick(f, SIDES_2D), 0.1, 3, _count(zone, 14.0, 2, 8))
	for k in gacha.size():
		var s: Dictionary = gacha[k]
		_b(f, s, Vector3(0.6, 0.9, 0.6), toys[k % 5], Vector3(0.0, 0.45, 0.0))
		_o(f, s, 0.28, _emi(f, Color(0.7, 0.9, 1.0), 0.9), Vector3(0.0, 1.15, 0.0))
		_c(f, s, 0.2, 0.06, m["dark"], Vector3(0.0, 1.45, 0.0))
	for i in _count(zone, 30.0, 1, 4):
		var shelf: Dictionary = _wall(f, zone, 2.1, 0.6, [], 10)
		if shelf.is_empty():
			break
		_shelf_lit(f, shelf, Vector3.ZERO, toys, m["led_green"] if i % 2 == 0 else m["neon"], 3, i)


const VITRINE_BASE := Vector3(1.0, 0.9, 1.0)
const VITRINE_CAP := Vector3(0.9, 0.04, 0.9)
const VITRINE_POST := Vector3(0.04, 0.9, 0.04)
const VITRINE_ROOF := Vector3(0.95, 0.04, 0.95)
const GUN := Vector3(0.8, 0.14, 0.08)


## CYBERWARE & WAFFEN: Vitrinen im Raster – Sockel mit Leuchtplatte in Amber oder Cyan, offenes Gestell, darin
## abwechselnd ein Kunstarm, eine Waffe oder ein Implantat, das selbst leuchtet. An der Rückseite eine
## WAFFENWAND mit zwei Lichtleisten, an den Rändern Sicherheitssäulen mit rotem Licht und ein Beratungspult.
## In sieben von zehn Zonen dreht sich ein Körper-Hologramm ("so sähen Sie damit aus").
static func _shop_cyberware(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var caps: Array = [_area(f, AMBER), _area(f, Config.NEON_COLORS[0])]   # 0,8 m² Vitrinendeckel: Fläche, nicht Leiste
	var red: Material = _emi(f, Color(1.0, 0.15, 0.1), 3.0)
	var holo: Material = null
	if _chance(f, 0.7):
		holo = _hologram(f, _pick(f, [Config.NEON_COLORS[2], Config.NEON_COLORS[0]]), 1.2, 0.5)
	var index: int = f.rng.randi() % 3
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var length := snappedf(clampf(_wall_len(part, n) - 2.0, 2.0, 5.0), 1.0)
		var guns: Dictionary = _mid(f, part, length, 0.5, n, 14)
		if not guns.is_empty():
			_b(f, guns, Vector3(length, 2.2, 0.1), m["dark"], Vector3(0.0, 1.1, 0.18))
			for y: float in [0.7, 1.5]:
				_b(f, guns, Vector3(length - 0.2, 0.2, 0.06), m["led_amber"], Vector3(0.0, y, 0.1))
			for i in int(length):
				var x := (i - (int(length) - 1) / 2.0) * 1.0
				_b(f, guns, GUN, m["metal"] if i % 2 == 0 else m["pale"], Vector3(x, 1.0, 0.08))
				_b(f, guns, GUN, m["pale"] if i % 2 == 0 else m["metal"], Vector3(x, 1.8, 0.08))
		var room := _rest(part, n, 1.3)
		var facing: Vector2 = _pick(f, SIDES_2D)
		var cases: Array = _grid(f, room, 1.4, 1.4, facing, Vector2(1.5, 1.5), 10, _count(part, 14.0, 1, 5))
		for s: Dictionary in cases:
			_b(f, s, VITRINE_BASE, m["dark"], Vector3(0.0, 0.45, 0.0))
			_b(f, s, VITRINE_CAP, caps[index % 2], Vector3(0.0, 0.92, 0.0))
			for x: float in [-0.45, 0.45]:
				_b(f, s, VITRINE_POST, m["metal"], Vector3(x, 1.39, x))
				_b(f, s, VITRINE_POST, m["metal"], Vector3(x, 1.39, -x))
			_b(f, s, VITRINE_ROOF, m["dark"], Vector3(0.0, 1.86, 0.0))
			match index % 3:
				0:
					_c(f, s, 0.07, 0.4, m["metal"], Vector3(0.0, 1.15, 0.1))
					_b(f, s, Vector3(0.12, 0.12, 0.45), m["pale"], Vector3(0.0, 1.38, -0.05))
					_o(f, s, 0.08, caps[(index + 1) % 2], Vector3(0.0, 1.38, -0.3))
				1:
					_b(f, s, Vector3(0.7, 0.12, 0.12), m["metal"], Vector3(0.0, 1.3, 0.0))
					_b(f, s, Vector3(0.12, 0.25, 0.1), m["dark"], Vector3(-0.2, 1.12, 0.0))
					_b(f, s, LED, red, Vector3(0.3, 1.38, 0.0))
				2:
					_c(f, s, 0.06, 0.3, m["metal"], Vector3(0.0, 1.1, 0.0))
					_o(f, s, 0.16, caps[(index + 1) % 2], Vector3(0.0, 1.4, 0.0))
			index += 1
		if holo != null:
			var body: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 6)
			if not body.is_empty():
				_projector(f, body, Vector3.ZERO, holo, caps[0], 2)
	var desk: Dictionary = _wall(f, zone, 2.4, 1.0, [], 5)
	if not desk.is_empty():
		_b(f, desk, Vector3(2.2, 1.0, 0.7), m["dark"], Vector3(0.0, 0.5, 0.1))
		_b(f, desk, Vector3(2.2, 0.04, 0.72), caps[0], Vector3(0.0, 1.02, 0.1))
		for x: float in [-0.6, 0.6]:
			_b(f, desk, MONITOR, m["screen"] if x < 0.0 else caps[1], Vector3(x, 1.25, 0.2))
	for i in _count(zone, 20.0, 2, 6):
		var guard: Dictionary = _wall(f, zone, 0.5, 0.5, [], 2)
		if guard.is_empty():
			break
		_b(f, guard, Vector3(0.3, 1.8, 0.3), m["dark"], Vector3(0.0, 0.9, 0.0))
		_b(f, guard, Vector3(0.2, 0.1, 0.2), red, Vector3(0.0, 1.85, 0.0))


const PROMO_DECK := Vector3(4.0, 0.3, 2.4)
const BANNER := Vector3(0.6, 2.4, 0.04)


## AKTIONSBÜHNE: flaches weißes Podest mit Leuchtkante unter einem Traversenbogen (2,9 m) mit drei Farbstrahlern, darauf
## das Produkt (ein Schwebe-Roller auf zwei Leuchtscheiben) und dahinter ein RIESIGES HOLO-LOGO als Projektion.
## Seitlich Markenbanner an hohen Stangen, davor Hockerreihen, Probiertresen und Ballontrauben in drei Farben.
static func _shop_promo(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var parts: Array = _parts(f, zone)
	var first: Rect2 = parts[0]
	var n := _pick_side(f, first)
	var second: Material = _emi(f, _neon(f, 2), 2.5)
	var brand: Material = _pick(f, [m["goods_a"], m["goods_b"], m["goods_c"], m["velvet"]])
	var counter_top: Material = _area(f, _neon(f, 2))
	var stage: Dictionary = _mid(f, first, 4.2, 2.6, n, 23)
	if not stage.is_empty():
		_b(f, stage, PROMO_DECK, m["white"], Vector3(0.0, 0.15, 0.0))
		_b(f, stage, STAGE_RIM, m["neon"], Vector3(0.0, 0.33, -1.1))
		for x: float in [-1.95, 1.95]:
			_c(f, stage, 0.06, 2.5, m["metal"], Vector3(x, 1.55, -0.9))
			_b(f, stage, BANNER, brand, Vector3(x * 0.9, 1.5, 1.1))
		_b(f, stage, Vector3(4.0, 0.12, 0.12), m["metal"], Vector3(0.0, 2.84, -0.9))
		var lenses: Array = [m["neon"], second, m["warm"]]
		for i in 3:
			_b(f, stage, SPOT, m["dark"], Vector3(-1.2 + i * 1.2, 2.66, -0.9))
			_b(f, stage, LENS, lenses[i], Vector3(-1.2 + i * 1.2, 2.52, -0.9))
		_b(f, stage, Vector3(1.4, 0.3, 0.5), brand, Vector3(0.0, 0.85, 0.0))
		_b(f, stage, Vector3(0.5, 0.4, 0.06), m["metal"], Vector3(0.0, 1.2, -0.2))
		for x: float in [-0.5, 0.5]:
			_c(f, stage, 0.22, 0.06, second, Vector3(x, 0.6, 0.0))
		var logo := _projection(f, m["neon_color"], _neon(f, 2), CONTENT_LOGO, PROMO_QUAD, 1.6, true)
		_put(f, _quad(PROMO_QUAD), logo, stage, Vector3(0.0, 2.2, 0.9))
		for x: float in [-1.6, 1.6]:
			_speaker(f, stage, Vector3(x, 0.3, 0.3), false)
	var room := _rest(first, n, 2.6)
	_reserve(f, _strip(room, n, 1.2).grow(-0.3))
	var seats: Array = [brand, m["pale"]]
	for i in parts.size():
		var area: Rect2 = room if i == 0 else parts[i]
		# Hocker reihenweise als EIN Stück (vier auf einer Bodenschiene): Einzeln wären es bis zu achtzig
		# Möbelstücke je Zone, und jedes meldet der Aufrufer als eigenes zerstörbares Objekt an.
		var rows: Array = _grid(f, area, 2.6, 0.6, n, Vector2(0.7, 0.9), 5, _count(area, 9.0, 1, 8))
		for k in rows.size():
			_b(f, rows[k], Vector3(2.4, 0.05, 0.3), m["metal"], Vector3(0.0, 0.025, 0.0))
			for j in 4:
				_c(f, rows[k], 0.2, 0.45, seats[(k + j) % 2], Vector3(-0.9 + j * 0.6, 0.275, 0.0))
		for k in _count(area, 30.0, 1, 3):
			var counter: Dictionary = _wall(f, area, 1.4, 0.9, [], 5)
			if counter.is_empty():
				break
			_b(f, counter, Vector3(1.2, 1.0, 0.6), m["white"], Vector3(0.0, 0.5, 0.1))
			_b(f, counter, Vector3(1.2, 0.5, 0.04), brand, Vector3(0.0, 0.5, -0.22))
			_b(f, counter, Vector3(1.2, 0.04, 0.62), counter_top, Vector3(0.0, 1.02, 0.1))
			for x: float in [-0.3, 0.3]:
				_b(f, counter, Vector3(0.25, 0.2, 0.25), brand, Vector3(x, 1.14, 0.1))
	var balloons: Array = [m["goods_a"], m["goods_c"], m["goods_b"], m["white"]]
	for i in _count(zone, 16.0, 2, 8):
		var s: Dictionary = _wall(f, zone, 0.8, 0.8, [], 5)
		if s.is_empty():
			break
		_b(f, s, Vector3(0.3, 0.2, 0.3), m["dark"], Vector3(0.0, 0.1, 0.0))
		_c(f, s, 0.02, 1.8, m["pale"], Vector3(0.0, 1.1, 0.0))
		_o(f, s, 0.24, balloons[i % 4], Vector3(0.0, 2.2, 0.0))
		_o(f, s, 0.22, balloons[(i + 1) % 4], Vector3(0.14, 1.9, 0.1))
		_o(f, s, 0.2, balloons[(i + 2) % 4], Vector3(-0.14, 1.85, -0.08))


const VEND_CORE := Vector3(3.0, 1.9, 1.4)
const VEND_FACE := Vector3(0.8, 1.2, 0.04)
const VEND_ROOF := Vector3(3.0, 0.12, 0.3)


## AUTOMATENGASSE: Inseln aus sechs Automaten Rücken an Rücken, die Fronten leuchten in drei Farben plus
## Kühlweiß, auf dem Dach ein Lichtbalken; dazwischen enge Gassen wie in einer Tokioter Seitenstraße. Dazu
## Kapselautomaten, Greifer-Automat mit Plüsch, Wertstoff-Trio und Bank. In jeder zweiten Zone wirbt ein
## Holo-Gesicht über der ersten Insel.
static func _shop_vending(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var faces: Array = [_emi(f, m["neon_color"], 1.8), _emi(f, ICE, PANEL_GLOW), _emi(f, _neon(f, 2), 1.8), _emi(f, _neon(f, 3), 1.8)]
	var holo: Material = null
	var quad: Mesh = null
	if _chance(f, 0.5):
		holo = _projection(f, m["neon_color"], _neon(f, 2), _pick(f, [CONTENT_PORTRAIT, CONTENT_EYE, CONTENT_PRODUCT]), SCREEN_QUAD, 1.6, true)
		quad = _quad(SCREEN_QUAD)
	var index := 0
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var islands: Array = _grid(f, part, 3.2, 1.7, facing, Vector2(1.3, 1.8), 11, _count(part, 14.0, 1, 6))
		for s: Dictionary in islands:
			_b(f, s, VEND_CORE, m["dark"], Vector3(0.0, 0.95, 0.0))
			_b(f, s, VEND_ROOF, faces[(index * 2) % 4], Vector3(0.0, 1.96, 0.0))
			for k in 3:
				var x := -1.0 + k * 1.0
				_b(f, s, VEND_FACE, faces[(index + k) % 4], Vector3(x, 1.2, -0.72))
				_b(f, s, VEND_FACE, faces[(index + k + 2) % 4], Vector3(x, 1.2, 0.72))
			for side: float in [-1.0, 1.0]:
				_b(f, s, Vector3(2.8, 0.2, 0.06), m["metal"], Vector3(0.0, 0.35, side * 0.73))
			if holo != null and index == 0:
				if _dancers_here(f):
					_place_dancer(f, s, Vector3(0.0, 2.06, 0.0), 1.3, 17.0, HoloDancer.FLOOR)   # kniend auf dem Automatendach
					f.meshes += 1
				else:
					_put(f, quad, holo, s, Vector3(0.0, 2.9, 0.0))
			index += 1
	var toys: Array = [m["goods_a"], m["goods_c"], m["goods_b"]]
	var gacha: Array = _run(f, zone, 0.7, 0.7, _pick(f, SIDES_2D), 0.1, 3, _count(zone, 12.0, 2, 8))
	for k in gacha.size():
		var s: Dictionary = gacha[k]
		_b(f, s, Vector3(0.6, 0.9, 0.6), toys[k % 3], Vector3(0.0, 0.45, 0.0))
		_o(f, s, 0.28, _emi(f, Color(0.7, 0.9, 1.0), 0.9), Vector3(0.0, 1.15, 0.0))
		_c(f, s, 0.2, 0.06, m["dark"], Vector3(0.0, 1.45, 0.0))
	var claw: Dictionary = _isle(f, zone, 1.2, 1.2, Vector2.ZERO, 9)
	if not claw.is_empty():
		_b(f, claw, Vector3(1.0, 0.9, 1.0), toys[0], Vector3(0.0, 0.45, 0.0))
		for x: float in [-0.46, 0.46]:
			for z: float in [-0.46, 0.46]:
				_b(f, claw, VITRINE_POST, m["metal"], Vector3(x, 1.35, z))
		_b(f, claw, Vector3(1.0, 0.25, 1.0), faces[2], Vector3(0.0, 1.92, 0.0))
		_o(f, claw, 0.18, toys[1], Vector3(-0.2, 1.05, 0.1))
		_o(f, claw, 0.16, toys[2], Vector3(0.2, 1.03, -0.15))
		_c(f, claw, 0.03, 0.4, m["metal"], Vector3(0.1, 1.6, 0.0))
	for i in _count(zone, 25.0, 1, 4):
		var s: Dictionary = _wall(f, zone, 1.9, 0.6, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			for k in 3:
				_b(f, s, Vector3(0.5, 0.9, 0.5), [_chr(f, TOY_GREEN, 0.7), m["goods_b"], m["goods_c"]][k], Vector3(-0.6 + k * 0.6, 0.45, 0.0))
		else:
			_b(f, s, Vector3(1.7, 0.45, 0.5), m["fabric"], Vector3(0.0, 0.225, 0.0))
			_b(f, s, Vector3(1.7, 0.4, 0.1), m["fabric"], Vector3(0.0, 0.65, 0.2))


# ==============================================================================
#  KLINIK – der einzige Ort der Stadt ohne Neon: kaltweiß, cyan, mint. Kein "warm", kein Amber, kein Holz.
# ==============================================================================

const SURGICAL := Color(0.2, 0.5, 0.55)    # OP-Tuch, Reha-Matte
const STERILE := Color(0.62, 0.74, 0.8)    # helle Fliese, Sitzschale
const WARD_BED := Vector3(1.0, 0.5, 2.0)
const WARD_BLANKET := Vector3(0.95, 0.12, 1.3)
const WARD_PILLOW := Vector3(0.7, 0.14, 0.35)
const WARD_HEAD := Vector3(2.2, 1.5, 0.06)
const WARD_CURTAIN := Vector3(0.05, 1.8, 2.0)
const CART := Vector3(0.6, 0.9, 0.5)


## Gerätewagen mit Bildschirm (Visite, Notfall) – 3 Meshes auf 0,7 x 0,6.
static func _med_cart(f, s: Dictionary, screen: Material) -> void:
	_b(f, s, CART, f.palette["white"], Vector3(0.0, 0.45, 0.0))
	_b(f, s, Vector3(0.45, 0.3, 0.04), screen, Vector3(0.0, 1.1, 0.0))
	_b(f, s, Vector3(0.5, 0.2, 0.06), f.palette["slit"], Vector3(0.0, 0.5, -0.27))


## Medikamentenschrank mit Leuchttür – 2 Meshes auf 0,9 x 0,6.
static func _med_cabinet(f, s: Dictionary) -> void:
	_b(f, s, Vector3(0.8, 2.0, 0.5), f.palette["white"], Vector3(0.0, 1.0, 0.0))
	_b(f, s, Vector3(0.6, 1.4, 0.04), _emi(f, ICE, PANEL_GLOW), Vector3(0.0, 1.1, -0.26))


## BETTENBUCHT: Krankenbetten in Reihe an einer oder zwei Seiten, jedes mit Kopfwand und Lichtleiste,
## Monitor am Arm, Infusionsständer und einem Vorhang zum Nachbarn – Decken in Mint oder Klinikblau, eine
## Farbe je Reihe. Im Mittelgang Visitenwagen, Rollstuhl und Wäschewagen. Bewusst OHNE Hologramm: Die
## Normalstation ist der ruhige Gegenpol zur Intensivstation nebenan.
static func _klinik_ward(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var blankets: Array = [m["mint"], _chr(f, Color(0.3, 0.5, 0.72), 0.9)]
	var screens: Array = [m["screen"], m["slit"], m["led_green"]]
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var sides: Array = [n]
		if _depth_of(part, n) >= 7.5:
			sides.append(-n)
		for k in sides.size():
			var side: Vector2 = sides[k]
			var flip := _flip(f)
			var beds: Array = _run(f, part, 2.2, 2.4, side, 0.3, 11, _count(part, 8.0, 1, 7))
			for i in beds.size():
				var s: Dictionary = beds[i]
				_b(f, s, WARD_HEAD, m["pale"], Vector3(0.0, 0.75, 1.15))
				_b(f, s, Vector3(2.0, 0.2, 0.08), m["cold"], Vector3(0.0, 1.3, 1.1))
				_b(f, s, WARD_BED, m["white"], Vector3(-0.3 * flip, 0.25, 0.1))
				_b(f, s, WARD_BLANKET, blankets[k % 2], Vector3(-0.3 * flip, 0.56, -0.25))
				_b(f, s, WARD_PILLOW, m["white"], Vector3(-0.3 * flip, 0.57, 0.8))
				_c(f, s, 0.03, 1.3, m["metal"], Vector3(0.5 * flip, 0.65, 0.95))
				_b(f, s, Vector3(0.4, 0.3, 0.04), screens[i % 3], Vector3(0.5 * flip, 1.4, 0.95))
				_c(f, s, 0.03, 1.7, m["metal"], Vector3(0.85 * flip, 0.85, 0.3))
				_c(f, s, 0.09, 0.26, m["cold"], Vector3(0.85 * flip, 1.6, 0.3))
				_b(f, s, WARD_CURTAIN, m["mint"] if i % 2 == 0 else m["white"], Vector3(-1.05 * flip, 0.9, 0.1))
		for i in _count(part, 18.0, 1, 5):
			var s: Dictionary = _isle(f, part, 0.7, 0.6, Vector2.ZERO, 3)
			if s.is_empty():
				break
			match i % 3:
				0:
					_med_cart(f, s, screens[i % 3])
				1:
					_b(f, s, Vector3(0.5, 0.45, 0.5), m["metal"], Vector3(0.0, 0.3, 0.0))
					_b(f, s, Vector3(0.5, 0.5, 0.06), m["mint"], Vector3(0.0, 0.75, 0.22))
					_b(f, s, Vector3(0.6, 0.06, 0.06), m["metal"], Vector3(0.0, 0.95, 0.25))
				2:
					_b(f, s, Vector3(0.6, 0.8, 0.5), m["pale"], Vector3(0.0, 0.4, 0.0))
					_b(f, s, Vector3(0.5, 0.2, 0.4), m["white"], Vector3(0.0, 0.9, 0.0))
	for i in _count(zone, 40.0, 1, 3):
		var cab: Dictionary = _wall(f, zone, 0.9, 0.6, [], 2)
		if cab.is_empty():
			break
		_med_cabinet(f, cab)


const ICU_FLOOR := Vector2(2.8, 3.0)
const ICU_BED := Vector3(1.0, 0.55, 2.1)


## INTENSIVSTATION: Pods im Raster auf dunklen Bodenfeldern – Bett unter einem Lichtbügel, links ein Geräteturm
## mit zwei Bildschirmen, rechts das Beatmungsgerät, und über jedem Bett die VITALWERTE als Hologramm (ein
## pulsierendes Herz, zur Kamera gedreht, ein Material für alle Pods). Am Rand das Überwachungspult mit drei Bildschirmen.
static func _klinik_icu(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var floor_mat: Material = _chr(f, Color(0.16, 0.3, 0.36), 0.5)
	var vitals := _projection(f, _cold(0), _cold(1), CONTENT_HEART, SCREEN_QUAD, 1.7, true)
	var quad := _quad(SCREEN_QUAD)
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var pods: Array = _grid(f, part, 3.0, 3.2, facing, Vector2(0.8, 0.7), 13, _count(part, 13.0, 1, 6))
		for i in pods.size():
			var s: Dictionary = pods[i]
			var flip := 1.0 if i % 2 == 0 else -1.0
			_put(f, MeshFactory.plane(ICU_FLOOR), floor_mat, s, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))
			_b(f, s, ICU_BED, m["white"], Vector3(0.0, 0.275, 0.2))
			_b(f, s, WARD_BLANKET, m["mint"], Vector3(0.0, 0.61, -0.1))
			for x: float in [-0.75, 0.75]:
				_c(f, s, 0.04, 2.0, m["metal"], Vector3(x, 1.0, 1.3))
			_b(f, s, Vector3(1.6, 0.1, 0.2), m["slit"], Vector3(0.0, 2.0, 1.3))
			_b(f, s, Vector3(0.5, 1.6, 0.5), m["metal"], Vector3(-1.1 * flip, 0.8, 0.9))
			_b(f, s, Vector3(0.4, 0.3, 0.04), m["screen"], Vector3(-1.1 * flip, 1.3, 0.63))
			_b(f, s, Vector3(0.4, 0.3, 0.04), m["led_green"], Vector3(-1.1 * flip, 0.9, 0.63))
			_b(f, s, Vector3(0.45, 1.1, 0.45), m["pale"], Vector3(1.1 * flip, 0.55, 0.9))
			_c(f, s, 0.05, 0.7, m["mint"], Vector3(0.7 * flip, 0.9, 0.9), true)
			_put(f, quad, vitals, s, Vector3(0.0, 2.9, 0.4))
		# Das Pult kommt NACH den Pods: Mittig zuerst gesetzt, sperrte es in einer 8-m-Zone alle vier Pod-Plätze.
		var desk: Dictionary = _wall(f, part, 2.6, 1.2, [], 7)
		if not desk.is_empty():
			_b(f, desk, Vector3(2.4, 1.0, 0.7), m["white"], Vector3(0.0, 0.5, 0.15))
			_b(f, desk, Vector3(2.4, 0.04, 0.72), m["cold"], Vector3(0.0, 1.02, 0.15))
			for i in 3:
				_b(f, desk, MONITOR, m["slit"] if i == 1 else m["screen"], Vector3(-0.7 + i * 0.7, 1.25, 0.3))
			_chair(f, desk, Vector3(0.0, 0.0, -0.35), -1.0, m["mint"])
	for i in _count(zone, 30.0, 1, 4):
		var cart: Dictionary = _wall(f, zone, 0.7, 0.6, [], 3)
		if cart.is_empty():
			break
		_med_cart(f, cart, m["slit"])


const STATION_FRONT := Vector3(3.8, 1.05, 0.6)
const STATION_SIDE := Vector3(0.6, 1.05, 2.0)


## STATIONSZIMMER: eine U-förmige Theke mit kaltweißer Leuchtkante, drei Bildschirmen und zwei Stühlen, in der
## Mitte eine Säule mit dem Leuchtwürfel "Station" und dem Klinikkreuz darauf (2,9 m – der Orientierungspunkt
## der Etage). Darüber in sechs von zehn Zonen die Patiententafel als liegendes Hologramm. An den Wänden
## Medikamentenschränke, Rohrpost, Visitenwagen.
static func _klinik_station(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var holo: Material = null
	if _chance(f, 0.6):
		holo = _projection(f, _cold(0), _cold(2), CONTENT_TICKER, HOLO_PLANE_L, 1.5, false)
	var cross: Material = _emi(f, _cold(1), 2.0)
	for part: Rect2 in _parts(f, zone):
		var facing: Vector2 = _pick(f, SIDES_2D)
		var desk: Dictionary = _center(f, part, 4.0, 3.0, facing, 20)
		if desk.is_empty():
			desk = _center(f, part, 4.0, 3.0, Vector2(facing.y, facing.x), 20)
		if not desk.is_empty():
			_b(f, desk, STATION_FRONT, m["white"], Vector3(0.0, 0.525, -1.1))
			_b(f, desk, Vector3(3.8, 0.04, 0.64), m["cold"], Vector3(0.0, 1.07, -1.1))
			for x: float in [-1.6, 1.6]:
				_b(f, desk, STATION_SIDE, m["white"], Vector3(x, 0.525, 0.2))
				_b(f, desk, Vector3(0.64, 0.04, 2.0), m["cold"], Vector3(x, 1.07, 0.2))
			for i in 3:
				_b(f, desk, MONITOR, m["screen"] if i != 1 else m["slit"], Vector3(-1.0 + i * 1.0, 1.3, -1.0))
			for x: float in [-0.6, 0.6]:
				_chair(f, desk, Vector3(x, 0.0, -0.3), 1.0, m["mint"])
			_c(f, desk, 0.08, 2.5, m["metal"], Vector3(0.0, 1.25, 0.8))
			_b(f, desk, Vector3(1.0, 0.4, 1.0), m["cold"], Vector3(0.0, 2.5, 0.8))
			_b(f, desk, Vector3(0.7, 0.08, 0.22), cross, Vector3(0.0, 2.75, 0.8))
			_b(f, desk, Vector3(0.22, 0.08, 0.7), cross, Vector3(0.0, 2.75, 0.8))
			if holo != null:
				_put(f, MeshFactory.plane(HOLO_PLANE_L), holo, desk, Vector3(0.0, 1.9, -0.6))
		var cabinets: Array = _run(f, part, 0.9, 0.6, _pick_side(f, part), 0.1, 2, _count(part, 12.0, 1, 6))
		for s: Dictionary in cabinets:
			_med_cabinet(f, s)
		for i in _count(part, 16.0, 1, 5):
			var s: Dictionary = _wall(f, part, 0.8, 0.6, [], 4)
			if s.is_empty():
				break
			if i % 2 == 0:
				_med_cart(f, s, m["screen"])
			else:
				_c(f, s, 0.12, 2.0, _emi(f, _cold(0), 0.9), Vector3(0.0, 1.0, 0.1))
				_b(f, s, Vector3(0.5, 0.6, 0.4), m["white"], Vector3(0.0, 0.9, 0.05))
				_b(f, s, LED, m["led_green"], Vector3(0.0, 1.0, -0.16))
	_greenery(f, zone, _count(zone, 50.0, 0, 2))


const SEAT_BEAM := Vector3(3.6, 0.1, 0.4)
const SEAT_SHELL := Vector3(0.7, 0.1, 0.5)
const SEAT_BACKS := Vector3(3.6, 0.45, 0.08)


## WARTEBEREICH: Sitzreihen aus Schalensitzen (Mint, Blau und Weiß wandern durch die Reihe), alle auf die
## TICKETANZEIGE ausgerichtet – eine Holo-Laufschrift über einer schmalen Konsole. Dazu Anmeldeterminals,
## Wasserspender, Pflanzen. Die Reihen stehen dicht, vor der Anzeige bleibt Platz.
static func _klinik_waiting(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var shells: Array = [m["mint"], _chr(f, Color(0.3, 0.5, 0.72), 0.7), m["white"]]
	var ticker := _projection(f, _cold(0), _cold(2), CONTENT_TICKER, SCREEN_QUAD, 1.7, true)
	var quad := _quad(SCREEN_QUAD)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var board: Dictionary = _mid(f, part, 2.4, 0.5, n, 5)
		if not board.is_empty():
			_b(f, board, Vector3(2.2, 1.0, 0.3), m["white"], Vector3(0.0, 0.5, 0.05))
			_b(f, board, Vector3(2.2, 0.06, 0.2), m["slit"], Vector3(0.0, 1.03, 0.0))
			for x: float in [-0.9, 0.9]:
				_c(f, board, 0.04, 1.0, m["metal"], Vector3(x, 1.5, 0.05))
			_put(f, quad, ticker, board, Vector3(0.0, 2.6, 0.05))
		var room := _rest(part, n, 2.2)
		var rows: Array = _grid(f, room, 3.8, 1.2, n, Vector2(1.0, 1.0), 8, _count(part, 8.0, 1, 8))
		for i in rows.size():
			var s: Dictionary = rows[i]
			for x: float in [-1.5, 1.5]:
				_b(f, s, Vector3(0.08, 0.4, 0.4), m["metal"], Vector3(x, 0.2, 0.0))
			_b(f, s, SEAT_BEAM, m["metal"], Vector3(0.0, 0.42, 0.0))
			for k in 4:
				_b(f, s, SEAT_SHELL, shells[(i + k) % 3], Vector3(-1.35 + k * 0.9, 0.52, -0.05))
			_b(f, s, SEAT_BACKS, shells[i % 3], Vector3(0.0, 0.8, 0.22))
	var kiosks: Array = _run(f, zone, 0.7, 0.6, _pick(f, SIDES_2D), 0.5, 3, _count(zone, 16.0, 1, 6))
	for s: Dictionary in kiosks:
		_b(f, s, Vector3(0.5, 1.3, 0.4), m["white"], Vector3(0.0, 0.65, 0.05))
		_b(f, s, Vector3(0.4, 0.4, 0.04), m["screen"], Vector3(0.0, 1.0, -0.17))
		_b(f, s, Vector3(0.5, 0.2, 0.06), m["slit"], Vector3(0.0, 0.7, -0.18))
	for i in _count(zone, 40.0, 1, 3):
		var cooler: Dictionary = _wall(f, zone, 0.6, 0.6, [], 2)
		if cooler.is_empty():
			break
		_b(f, cooler, Vector3(0.35, 1.0, 0.35), m["white"], Vector3(0.0, 0.5, 0.0))
		_c(f, cooler, 0.15, 0.4, _emi(f, _cold(0), 0.8), Vector3(0.0, 1.2, 0.0))
	_greenery(f, zone, _count(zone, 25.0, 1, 5))


const OR_TOP := Vector3(0.7, 0.12, 2.0)
const OR_DRAPE := Vector3(0.65, 0.15, 1.2)


## OP-SAAL: ein Feld aus OP-grünen Fliesen als Farbblock, in der Mitte der Tisch unter einer LAMPE AM ARM (Säule,
## Ausleger, zwei kaltweiße Lampenteller), daneben das Narkosegerät – und ein drehendes ANATOMIE-HOLOGRAMM, vor
## dem der Eingriff geplant wird. An den Wänden Waschrinne, Instrumententische, Röntgenschirme, Materialschränke.
## Jeder Teil einer großen Zone ist ein eigener Saal; das Hologramm-Material teilen sie sich.
static func _klinik_or(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var green: Material = _chr(f, SURGICAL, 0.5)
	var tile_b: Material = _chr(f, SURGICAL.lerp(Color.WHITE, 0.25), 0.5)
	var holo: Material = _hologram(f, _cold(0), 1.2, 0.45)
	for part: Rect2 in _parts(f, zone):
		var cols := clampi(int((part.size.x - 2.0) / 2.0), 1, 3)
		var rows := clampi(int((part.size.y - 2.0) / 2.0), 1, 3)
		var field := _tiles(f, part, part.get_center(), cols, rows, TILE_2M, PITCH_2M, [green, tile_b])
		var facing: Vector2 = _pick(f, SIDES_2D)
		var flip := _flip(f)
		var table: Dictionary = _center(f, part, 2.4, 2.6, facing, 11)
		if not table.is_empty():
			_b(f, table, Vector3(0.4, 0.7, 0.6), m["metal"], Vector3(0.0, 0.35, 0.0))
			_b(f, table, OR_TOP, m["white"], Vector3(0.0, 0.76, 0.0))
			_b(f, table, OR_DRAPE, green, Vector3(0.0, 0.9, -0.2))
			_o(f, table, 0.12, m["pale"], Vector3(0.0, 0.92, 0.75))
			_c(f, table, 0.06, 2.5, m["metal"], Vector3(flip * 0.95, 1.25, 1.0))
			_b(f, table, Vector3(1.0, 0.08, 0.08), m["metal"], Vector3(flip * 0.47, 2.46, 1.0))
			_b(f, table, Vector3(0.08, 0.08, 1.0), m["metal"], Vector3(0.0, 2.46, 0.5))
			_c(f, table, 0.4, 0.1, m["cold"], Vector3(0.0, 2.3, 0.1))
			_c(f, table, 0.22, 0.08, m["cold"], Vector3(-flip * 0.5, 2.1, -0.5))
			_b(f, table, Vector3(0.5, 0.06, 0.06), m["metal"], Vector3(-flip * 0.25, 2.3, -0.3))
			_b(f, table, Vector3(0.6, 1.3, 0.6), m["pale"], Vector3(-flip * 0.85, 0.65, 0.9))
			_b(f, table, Vector3(0.45, 0.3, 0.04), m["led_green"], Vector3(-flip * 0.85, 1.1, 0.58))
		var pod: Dictionary = _isle(f, field if field.size.x >= 5.0 and field.size.y >= 5.0 else part, 1.0, 1.0, Vector2.ZERO, 6)
		if not pod.is_empty():
			_projector(f, pod, Vector3.ZERO, holo, m["slit"], 2)
		var sink: Dictionary = _wall(f, part, 1.8, 0.6, [], 5)
		if not sink.is_empty():
			_b(f, sink, Vector3(1.6, 0.9, 0.5), m["metal"], Vector3(0.0, 0.45, 0.0))
			_b(f, sink, Vector3(1.4, 0.05, 0.35), m["white"], Vector3(0.0, 0.93, 0.0))
			for x: float in [-0.4, 0.4]:
				_c(f, sink, 0.03, 0.35, m["metal"], Vector3(x, 1.1, 0.15))
			_b(f, sink, Vector3(1.6, 0.2, 0.08), m["slit"], Vector3(0.0, 1.6, 0.2))
		for i in _count(part, 12.0, 2, 6):
			var s: Dictionary = _wall(f, part, 1.1, 0.6, [], 4)
			if s.is_empty():
				break
			match i % 3:
				0:
					_b(f, s, Vector3(0.6, 0.9, 0.4), m["metal"], Vector3(0.0, 0.45, 0.0))
					_b(f, s, Vector3(0.5, 0.04, 0.3), m["white"], Vector3(0.0, 0.92, 0.0))
					_b(f, s, Vector3(0.3, 0.04, 0.08), m["metal"], Vector3(0.0, 0.96, 0.0))
				1:
					for x: float in [-0.45, 0.45]:
						_c(f, s, 0.03, 1.2, m["metal"], Vector3(x, 0.6, 0.0))
					_b(f, s, Vector3(1.0, 0.7, 0.05), m["cold"], Vector3(0.0, 1.55, 0.0))
				2:
					_med_cabinet(f, s)


const MRI_IN := 0.55
const MRI_OUT := 1.15


## MRT: eine RÖHRE aus zwei stehenden Ringen mit leuchtender Bohrung, davor die Patientenliege auf ihrem Sockel –
## die einzige runde Großform der Klinik, 2,3 m hoch. Am Boden zwei cyanfarbene Sperrlinien, an der Rückseite der
## Steuerraum hinter einer Glasbrüstung mit drei Bildschirmen, dazu Heliumtank. In sechs von zehn Zonen dreht
## sich am Pult ein Schädel-Hologramm (Kugel im Ring).
static func _klinik_mri(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var holo: Material = null
	if _chance(f, 0.6):
		holo = _hologram(f, _cold(0), 1.1, 0.5)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var control: Dictionary = _mid(f, part, 3.2, 1.6, n, 8)
		if not control.is_empty():
			_b(f, control, Vector3(3.0, 1.1, 0.06), _emi(f, _cold(0), 0.8), Vector3(0.0, 0.55, -0.75))
			_b(f, control, Vector3(2.4, 0.75, 0.7), m["white"], Vector3(0.0, 0.375, 0.2))
			for i in 3:
				_b(f, control, MONITOR, m["screen"] if i != 1 else m["slit"], Vector3(-0.7 + i * 0.7, 0.95, 0.35))
			_chair(f, control, Vector3(0.4, 0.0, -0.35), -1.0, m["mint"])
		var room := _rest(part, n, 1.9)
		var c := room.get_center()
		var facing := n if _wall_len(room, n) >= 5.4 else Vector2(n.y, n.x)
		var line := LED_FLOOR_X if facing.y != 0.0 else LED_FLOOR_Z
		for side: float in [-1.0, 1.0]:
			_patch(f, room, c + (Vector2(0.0, side * 1.7) if facing.y != 0.0 else Vector2(side * 1.7, 0.0)), line, m["slit"])
		var scanner: Dictionary = _center(f, room, 4.4, 2.6, facing, 9)
		if not scanner.is_empty():
			for x: float in [0.85, 1.3]:
				_t(f, scanner, MRI_IN, MRI_OUT, m["white"], Vector3(x, MRI_OUT, 0.0), true)
			_t(f, scanner, 0.4, 0.6, m["slit"], Vector3(0.6, MRI_OUT, 0.0), true)
			_b(f, scanner, Vector3(1.0, 0.3, 1.6), m["pale"], Vector3(1.1, 0.15, 0.0))
			_b(f, scanner, Vector3(0.8, 0.7, 0.5), m["metal"], Vector3(-1.2, 0.35, 0.0))
			_b(f, scanner, Vector3(2.6, 0.15, 0.6), m["white"], Vector3(-0.6, 0.78, 0.0))
			_b(f, scanner, Vector3(1.6, 0.1, 0.5), m["mint"], Vector3(-0.9, 0.9, 0.0))
			_b(f, scanner, LED, m["led_green"], Vector3(0.55, 2.2, -0.6))
		if holo != null:
			var pod: Dictionary = _wall(f, part, 1.0, 1.0, [], 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, m["slit"], 0)
		for i in _count(part, 12.0, 1, 5):
			var s: Dictionary = _wall(f, part, 1.0, 0.6, [], 4)
			if s.is_empty():
				break
			match i % 3:
				0:
					for x: float in [-0.25, 0.25]:
						_b(f, s, Vector3(0.45, 1.9, 0.5), m["pale"], Vector3(x, 0.95, 0.0))
					_b(f, s, Vector3(0.9, 0.2, 0.06), m["slit"], Vector3(0.0, 1.8, -0.27))
				1:
					_med_cart(f, s, m["screen"])
				2:
					_c(f, s, 0.12, 2.2, _emi(f, _cold(0), 1.0), Vector3(0.0, 1.2, 0.0))
					_c(f, s, 0.2, 0.1, m["dark"], Vector3(0.0, 0.05, 0.0))
		var gurney: Dictionary = _isle(f, part, 0.9, 2.2, Vector2.ZERO, 3)
		if not gurney.is_empty():
			_b(f, gurney, Vector3(0.7, 0.1, 2.0), m["metal"], Vector3(0.0, 0.8, 0.0))
			_b(f, gurney, Vector3(0.5, 0.75, 1.6), m["pale"], Vector3(0.0, 0.375, 0.0))
			_b(f, gurney, Vector3(0.65, 0.1, 1.2), m["mint"], Vector3(0.0, 0.9, -0.3))
		for i in _count(part, 25.0, 1, 3):
			var tank: Dictionary = _wall(f, part, 0.9, 0.9, [], 3)
			if tank.is_empty():
				break
			_c(f, tank, 0.4, 1.8, m["white"], Vector3(0.0, 0.9, 0.0))
			_c(f, tank, 0.3, 0.15, m["metal"], Vector3(0.0, 1.875, 0.0))
			_b(f, tank, LED, m["slit"], Vector3(0.0, 1.2, -0.41))


## APOTHEKE: Regalzeilen mit kaltweißen Lichtleisten und Schachteln in Weiß, Mint und Blau im engen Raster, in
## der Mitte ein ROBOTERARM auf einer Schiene (Greifer leuchtet cyan), an der Rückseite die Ausgabe mit dem
## grünen Apothekenkreuz auf hoher Stange und ein Leuchtkühlschrank. Manchmal ein Molekül-Hologramm aus Kugeln.
static func _klinik_pharmacy(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var boxes: Array = [m["white"], m["mint"], _chr(f, Color(0.3, 0.5, 0.72), 0.7)]
	var cross: Material = _emi(f, Color(0.2, 1.0, 0.45), 2.0)
	var holo: Material = null
	if _chance(f, 0.5):
		holo = _hologram(f, _cold(1), 1.0, 0.5)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var length := snappedf(clampf(_wall_len(part, n) - 2.0, 2.0, 4.0), 1.0)
		var counter: Dictionary = _mid(f, part, length, 1.0, n, 12)
		if not counter.is_empty():
			_b(f, counter, Vector3(length, 1.0, 0.6), m["white"], Vector3(0.0, 0.5, -0.15))
			_b(f, counter, Vector3(length, 0.04, 0.64), m["cold"], Vector3(0.0, 1.02, -0.15))
			for x: float in [-0.5, 0.5]:
				_b(f, counter, MONITOR, m["screen"], Vector3(x, 1.25, -0.1))
			_c(f, counter, 0.04, 2.6, m["metal"], Vector3(length / 2.0 - 0.2, 1.3, 0.35))
			_b(f, counter, Vector3(0.9, 0.3, 0.08), cross, Vector3(length / 2.0 - 0.45, 2.45, 0.35))
			_b(f, counter, Vector3(0.3, 0.9, 0.08), cross, Vector3(length / 2.0 - 0.45, 2.45, 0.35))
			if holo != null:
				var at := Vector3(-length / 2.0 + 0.5, 1.5, -0.15)
				_o(f, counter, 0.22, holo, at)
				_o(f, counter, 0.14, holo, at + Vector3(0.3, 0.25, 0.0))
				_o(f, counter, 0.14, holo, at + Vector3(-0.28, 0.2, 0.1))
				_o(f, counter, 0.12, holo, at + Vector3(0.05, -0.32, 0.0))
		var room := _rest(part, n, 2.0)
		var robot: Dictionary = _center(f, room, 3.4, 1.0, n, 7)
		if not robot.is_empty():
			var x := _flip(f) * 0.9
			_b(f, robot, Vector3(3.2, 0.15, 0.4), m["metal"], Vector3(0.0, 0.075, 0.0))
			_b(f, robot, Vector3(0.5, 0.4, 0.5), m["white"], Vector3(x, 0.35, 0.0))
			_b(f, robot, Vector3(0.12, 1.1, 0.12), m["white"], Vector3(x, 1.1, 0.0))
			_b(f, robot, Vector3(0.8, 0.12, 0.12), m["white"], Vector3(x * 0.55, 1.65, 0.0))
			_b(f, robot, Vector3(0.2, 0.2, 0.2), m["slit"], Vector3(x * 0.1, 1.5, 0.0))
			_b(f, robot, Vector3(3.2, 0.06, 0.2), m["slit"], Vector3(0.0, 0.18, -0.1))
		var facing: Vector2 = _pick(f, [n, Vector2(n.y, n.x)])
		var shelves: Array = _grid(f, room, 2.1, 0.7, facing, Vector2(0.3, 1.4), 7, _count(part, 7.0, 1, 10))
		for i in shelves.size():
			_shelf_lit(f, shelves[i], Vector3.ZERO, boxes, m["cold"] if i % 3 != 0 else m["slit"], 2, i)
	var fridge: Dictionary = _wall(f, zone, 1.5, 0.8, [], 2)
	if not fridge.is_empty():
		_b(f, fridge, Vector3(1.4, 2.0, 0.7), m["metal"], Vector3(0.0, 1.0, 0.05))
		_b(f, fridge, Vector3(1.2, 1.4, 0.05), _emi(f, ICE, PANEL_GLOW), Vector3(0.0, 1.05, -0.32))


const RIPPER_BASE := Vector3(0.7, 0.4, 1.2)
const RIPPER_SEAT := Vector3(0.6, 0.15, 1.0)
const RIPPER_BACK := Vector3(0.6, 0.9, 0.15)
const RIPPER_ARMREST := Vector3(0.12, 0.1, 0.8)


## CYBERWARE-ANPASSUNG (Ripperdoc): Behandlungsstühle im Raster, jeder mit Armlehnen samt Cyan-Leiste, einem
## WERKZEUGARM auf hoher Säule (Laserkopf leuchtet) und einem Beistelltisch, auf dem das Ersatzteil liegt. An der
## Rückseite ein Gestell voller Kunstglieder unter einer Lichtleiste, Nährtanks, und ein Diagnose-Hologramm des
## Körpers. Kalt wie der Rest der Klinik, aber dunkler: Polster in Schwarzpetrol statt Mint.
static func _klinik_ripper(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var pad: Material = _pick(f, [_chr(f, Color(0.1, 0.2, 0.24), 0.6), m["dark"], m["mint"]])
	var holo: Material = _hologram(f, _cold(0), 1.2, 0.5)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var rack: Dictionary = _mid(f, part, 2.6, 0.5, n, 9)
		if not rack.is_empty():
			_b(f, rack, Vector3(2.4, 2.1, 0.1), m["dark"], Vector3(0.0, 1.05, 0.18))
			_b(f, rack, Vector3(2.4, 0.2, 0.08), m["slit"], Vector3(0.0, 1.98, 0.09))
			for i in 5:
				var limb := 0.9 if i % 2 == 0 else 0.7
				_c(f, rack, 0.07 if i % 2 == 0 else 0.05, limb, m["metal"] if i % 3 != 0 else m["pale"], Vector3(-0.9 + i * 0.45, 1.85 - limb / 2.0, 0.05))
			_b(f, rack, Vector3(2.2, 0.3, 0.3), m["metal"], Vector3(0.0, 0.15, 0.05))
		var room := _rest(part, n, 1.2)
		var facing: Vector2 = _pick(f, SIDES_2D)
		var chairs: Array = _grid(f, room, 2.6, 2.6, facing, Vector2(1.3, 1.3), 14, _count(part, 14.0, 1, 5))
		for i in chairs.size():
			var s: Dictionary = chairs[i]
			var flip := 1.0 if i % 2 == 0 else -1.0
			_b(f, s, RIPPER_BASE, m["dark"], Vector3(0.0, 0.2, 0.0))
			_b(f, s, RIPPER_SEAT, pad, Vector3(0.0, 0.475, -0.1))
			_b(f, s, RIPPER_BACK, pad, Vector3(0.0, 0.95, 0.5))
			for x: float in [-0.42, 0.42]:
				_b(f, s, RIPPER_ARMREST, m["metal"], Vector3(x, 0.65, -0.05))
			_b(f, s, Vector3(0.2, 0.06, 0.7), m["slit"], Vector3(0.42 * flip, 0.73, -0.05))
			_c(f, s, 0.05, 2.0, m["metal"], Vector3(1.0 * flip, 1.0, 0.6))
			_b(f, s, Vector3(0.9, 0.06, 0.06), m["metal"], Vector3(0.55 * flip, 2.0, 0.6))
			_b(f, s, Vector3(0.2, 0.3, 0.2), m["pale"], Vector3(0.15 * flip, 1.85, 0.6))
			_b(f, s, LED, m["slit"], Vector3(0.15 * flip, 1.66, 0.6))
			_b(f, s, Vector3(0.5, 0.85, 0.4), m["metal"], Vector3(-0.95 * flip, 0.425, -0.3))
			_c(f, s, 0.06, 0.45, m["pale"], Vector3(-0.95 * flip, 0.92, -0.3), true)
			_o(f, s, 0.08, m["slit"], Vector3(-0.95 * flip + 0.2, 0.93, -0.3))
		var pod: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 6)
		if not pod.is_empty():
			_projector(f, pod, Vector3.ZERO, holo, m["slit"], 2)
	var glass: Material = _emi(f, _cold(1), 0.9)
	for i in _count(zone, 20.0, 1, 5):
		var s: Dictionary = _wall(f, zone, 1.0, 1.0, [], 3)
		if s.is_empty():
			break
		if i % 2 == 0:
			_c(f, s, 0.48, 0.2, m["dark"], Vector3(0.0, 0.1, 0.0))
			_c(f, s, 0.42, 1.5, glass, Vector3(0.0, 0.95, 0.0))
			_c(f, s, 0.48, 0.15, m["dark"], Vector3(0.0, 1.775, 0.0))
		else:
			_b(f, s, Vector3(0.9, 1.4, 0.6), m["metal"], Vector3(0.0, 0.7, 0.1))
			_b(f, s, Vector3(0.8, 0.2, 0.06), m["slit"], Vector3(0.0, 1.0, -0.22))
			_b(f, s, Vector3(0.8, 0.2, 0.06), m["slit"], Vector3(0.0, 0.5, -0.22))


const TREADMILL := Vector3(0.8, 0.2, 1.8)


## REHA: ein Mattenfeld in OP-Grün und Hellblau als Farbblock, an der Rückseite Laufbänder mit Konsole, frei im
## Raum ein Gehbarren, Gymnastikbälle in drei Farben, Sprossenwand, Hantelregal und Massageliegen. In sechs von
## zehn Zonen zeigt ein Hologramm die Ganganalyse. Die heiterste Zone der Klinik – trotzdem ohne warme Farbe.
static func _klinik_rehab(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var mats: Array = [_chr(f, SURGICAL, 0.9), _chr(f, STERILE, 0.9)]
	var balls: Array = [m["mint"], _chr(f, Color(0.3, 0.5, 0.72), 0.7), m["white"]]
	var holo: Material = null
	if _chance(f, 0.6):
		holo = _hologram(f, _cold(1), 1.1, 0.6)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var cols := clampi(int((part.size.x - 2.0) / 2.0), 1, 3)
		var rows := clampi(int((part.size.y - 2.0) / 2.0), 1, 3)
		_tiles(f, part, part.get_center(), cols, rows, TILE_2M, PITCH_2M, mats)
		var mills: Array = _run(f, part, 1.0, 2.0, n, 0.4, 7, _count(part, 16.0, 1, 5))
		for s: Dictionary in mills:
			_b(f, s, TREADMILL, m["dark"], Vector3(0.0, 0.1, 0.0))
			_b(f, s, Vector3(0.6, 0.02, 1.4), m["metal"], Vector3(0.0, 0.21, -0.1))
			for x: float in [-0.36, 0.36]:
				_c(f, s, 0.03, 1.1, m["metal"], Vector3(x, 0.75, 0.75))
				_b(f, s, Vector3(0.05, 0.05, 0.9), m["metal"], Vector3(x, 1.0, 0.3))
			_b(f, s, Vector3(0.7, 0.3, 0.08), m["screen"], Vector3(0.0, 1.35, 0.75))
		var bars: Dictionary = _isle(f, part, 1.3, 3.2, Vector2.ZERO, 8)
		if not bars.is_empty():
			_put(f, MeshFactory.plane(Vector2(1.2, 3.1)), mats[0], bars, Vector3(0.0, FLOOR_TOP + 0.03, 0.0))
			for x: float in [-0.4, 0.4]:
				for z: float in [-1.4, 1.4]:
					_c(f, bars, 0.03, 0.95, m["metal"], Vector3(x, 0.475, z))
				_b(f, bars, Vector3(0.06, 0.06, 3.0), m["white"], Vector3(x, 0.95, 0.0))
		for i in _count(part, 12.0, 2, 6):
			var ball: Dictionary = _isle(f, part, 0.8, 0.8, Vector2.ZERO, 1)
			if ball.is_empty():
				break
			_o(f, ball, 0.32, balls[i % 3], Vector3(0.0, 0.32, 0.0))
		if holo != null:
			var pod: Dictionary = _isle(f, part, 1.0, 1.0, Vector2.ZERO, 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, m["slit"], 2)
	for i in _count(zone, 16.0, 1, 6):
		var s: Dictionary = _wall(f, zone, 1.5, 0.6, [], 5)
		if s.is_empty():
			break
		match i % 3:
			0:
				for x: float in [-0.5, 0.5]:
					_b(f, s, Vector3(0.08, 2.2, 0.12), m["pale"], Vector3(x, 1.1, 0.1))
				for k in 3:
					_b(f, s, Vector3(1.0, 0.06, 0.06), m["white"], Vector3(0.0, 0.6 + k * 0.6, 0.1))
			1:
				_b(f, s, Vector3(1.4, 0.9, 0.5), m["metal"], Vector3(0.0, 0.45, 0.0))
				for k in 4:
					_c(f, s, 0.16, 0.08, m["dark"], Vector3(-0.5 + k * 0.33, 0.95, 0.0))
			2:
				_b(f, s, Vector3(1.4, 0.7, 0.5), m["white"], Vector3(0.0, 0.35, 0.0))
				_b(f, s, Vector3(1.3, 0.08, 0.45), m["mint"], Vector3(0.0, 0.74, 0.0))
				_b(f, s, Vector3(0.4, 0.12, 0.3), m["white"], Vector3(-0.4, 0.84, 0.0))
	_greenery(f, zone, _count(zone, 35.0, 1, 4))


const MORGUE_BODY := Vector3(2.0, 2.2, 0.9)
const MORGUE_DOOR := Vector3(0.9, 0.62, 0.04)
const AUTOPSY := Vector3(0.8, 0.85, 2.0)


## PATHOLOGIE: eine WAND AUS KÜHLFÄCHERN (sechs Klappen je Modul, kaltweiße Leiste darüber, hier und da eine
## ausgezogene Bahre), davor Sektionstische aus Stahl mit abgedecktem Körper unter einer Arbeitsleuchte,
## Rollbahren mit schwarzem Sack, Waschrinne, Probenkühlschrank. In vier von zehn Zonen dreht sich langsam ein
## kaltweißes Körper-Hologramm. Die leerste Zone der Klinik: viel Boden, wenig Farbe.
static func _klinik_morgue(f, zone: Rect2) -> void:
	var m: Dictionary = f.palette
	var holo: Material = null
	if _chance(f, 0.4):
		holo = _hologram(f, _cold(2), 1.0, 0.25)
	for part: Rect2 in _parts(f, zone):
		var n := _pick_side(f, part)
		var open: int = f.rng.randi() % 3
		var modules: Array = _run(f, part, 2.1, 1.9, n, 0.0, 10, _count(part, 12.0, 1, 6))
		for i in modules.size():
			var s: Dictionary = modules[i]
			_b(f, s, MORGUE_BODY, m["metal"], Vector3(0.0, 1.1, 0.5))
			_b(f, s, Vector3(1.9, 0.2, 0.06), m["cold"], Vector3(0.0, 2.1, 0.0))
			for k in 6:
				_b(f, s, MORGUE_DOOR, m["pale"], Vector3(-0.48 + (k % 2) * 0.96, 0.4 + (k / 2) * 0.68, 0.04))
			if i % 3 == open:
				_b(f, s, Vector3(0.8, 0.08, 0.9), m["metal"], Vector3(-0.48, 1.08, -0.45))
				_b(f, s, Vector3(0.7, 0.2, 0.8), m["white"], Vector3(-0.48, 1.22, -0.45))
		var room := _rest(part, n, 2.2)
		var tables: Array = _grid(f, room, 1.6, 2.6, n, Vector2(1.8, 1.4), 6, _count(part, 22.0, 1, 4))
		for i in tables.size():
			var s: Dictionary = tables[i]
			_b(f, s, AUTOPSY, m["metal"], Vector3(-0.2, 0.425, 0.0))
			_b(f, s, Vector3(0.7, 0.2, 1.7), m["white"], Vector3(-0.2, 0.95, 0.0))
			_c(f, s, 0.04, 2.0, m["metal"], Vector3(0.6, 1.0, 0.9))
			_b(f, s, Vector3(0.8, 0.06, 0.06), m["metal"], Vector3(0.2, 2.0, 0.9))
			_b(f, s, Vector3(0.5, 0.06, 0.5), m["cold"], Vector3(-0.2, 1.95, 0.6))
			_b(f, s, LED, m["slit"], Vector3(-0.2, 0.9, -0.95))
		for i in _count(part, 25.0, 1, 3):
			var gurney: Dictionary = _isle(f, room, 0.9, 2.2, Vector2.ZERO, 3)
			if gurney.is_empty():
				break
			_b(f, gurney, Vector3(0.7, 0.1, 2.0), m["metal"], Vector3(0.0, 0.8, 0.0))
			_b(f, gurney, Vector3(0.5, 0.75, 1.6), m["pale"], Vector3(0.0, 0.375, 0.0))
			_b(f, gurney, Vector3(0.6, 0.22, 1.7), m["dark"], Vector3(0.0, 0.96, 0.0))
		if holo != null:
			var pod: Dictionary = _isle(f, room, 1.0, 1.0, Vector2.ZERO, 6)
			if not pod.is_empty():
				_projector(f, pod, Vector3.ZERO, holo, m["cold"], 2)
	var sink: Dictionary = _wall(f, zone, 1.8, 0.6, [], 5)
	if not sink.is_empty():
		_b(f, sink, Vector3(1.6, 0.9, 0.5), m["metal"], Vector3(0.0, 0.45, 0.0))
		_b(f, sink, Vector3(1.4, 0.05, 0.35), m["white"], Vector3(0.0, 0.93, 0.0))
		for x: float in [-0.4, 0.4]:
			_c(f, sink, 0.03, 0.35, m["metal"], Vector3(x, 1.1, 0.15))
		_b(f, sink, Vector3(1.6, 0.2, 0.08), m["slit"], Vector3(0.0, 1.6, 0.2))
	var fridge: Dictionary = _wall(f, zone, 1.5, 0.8, [], 2)
	if not fridge.is_empty():
		_b(f, fridge, Vector3(1.4, 2.0, 0.7), m["metal"], Vector3(0.0, 1.0, 0.05))
		_b(f, fridge, Vector3(1.2, 1.4, 0.05), _emi(f, ICE, PANEL_GLOW), Vector3(0.0, 1.05, -0.32))
	for i in _count(zone, 30.0, 1, 4):
		var bin: Dictionary = _wall(f, zone, 0.6, 0.6, [], 2)
		if bin.is_empty():
			break
		_c(f, bin, 0.25, 0.7, _chr(f, Color(0.3, 0.5, 0.72), 0.7), Vector3(0.0, 0.35, 0.0))
		_c(f, bin, 0.26, 0.06, m["dark"], Vector3(0.0, 0.73, 0.0))


# ==============================================================================
#  MESSUNG
# ==============================================================================

## Autoload-Test in einer Projektkopie (wartet auf die Stadt, nimmt deren MaterialLibrary, baut jede Szene
## EINZELN in einer eigenen Floor: Zonen 4x6, 8x8, 10x14 und 16x16 m, je 5 Seeds). Spalten: Meshes im Mittel
## je Zonengröße | Stücke (Pieces) bei 8x8 | verschiedene Stück-Signaturen bei 16x16 (Mesh-Klasse + Maß +
## Material je Stück) | Hologramm-Materialien, Maximum über alle Läufe | Hologramm-MESHES, Maximum bei 16x16 |
## Bauzeit 16x16 im Mittel in µs.
## Keine Szene wirft auf 4x6 einen Fehler, jede setzt in 8x8 mindestens 26 Meshes, keine legt mehr als EIN
## ShaderMaterial an, keine ein Light3D. Dichte im Mittel: 8x8 0,78 Meshes je m², 16x16 0,64 – eine 53-m-Halle
## mit rund 2100 m² Zonenfläche bleibt damit im anteiligen Budget des Zonenplaners. Zusatzprüfung der ersten
## Runde (10x14 mit gesperrtem Aufzug in der Mitte und Türvorplatz am Rand, 4 Seeds): kein Stück und keine
## Bodenfläche in einer Sperrfläche oder außerhalb der Zone, gleicher Seed = gleiche Zone, bei vollem Budget
## wird nichts gebaut.
##
## RUNDE 2 – ein Prüfer hatte gemessen: Hologramme hoben die Oberkante von 7 bis 37 Stücken je 53-m-Halle (bis
## 5,1 m, also als Kollisionsquader in die Etage darüber), 349 Leuchtleisten und 189 Leuchtringe unter 0,2 m,
## Tresenplatten und Flaschenturm-Böden mit Energie 3,0, bis 154 Hologramm-Meshes auf einer Ladenhalle. Danach
## dasselbe Audit über alle 48 Szenen (4 Größen, 5 Seeds) und über 72 Etagen aus InteriorKit.build (53x53 und
## 20x26, Etage 0 offen und Etage 1 mit Wänden, 3 Seeds je Nutzung), dazu das Leucht-Audit des Prüfers über
## 30 Hallen: 0 Stücke, deren Oberkante über ihrem höchsten festen Mesh liegt; kein festes Mesh über 2,9 m
## (vorher Traversen bis 3,82 m); 0 Leuchtleisten ab 0,5 m Länge und 0 Leuchtringe unter 0,2 m; 0 Leuchtflächen
## ab 0,5 m² über Energie 2,0. Hologramm-Meshes je 53-m-Halle: flat 28–50, bar 20–34, club 47–66, shop 52–70,
## verkauf 41–61, klinik 51–76. Bauzeit der Hallen 22,8 bis 30,4 ms, der erste (kalte) Bau 34,8 ms.
##
##   flat_sofa_pit         23  32  65 107 |  9 | 10 | 1 | 15 | 1755
##   flat_kitchen          26  40  84 153 |  6 | 11 | 1 |  3 | 2318
##   flat_capsules         27  53  95 197 | 13 | 27 | 1 |  4 | 3093
##   flat_futon            18  39  99 158 |  7 |  9 | 1 |  1 | 2354
##   flat_hydro            15  45  95 151 |  9 |  7 | 1 |  3 | 2251
##   flat_gamer            29  55  80 112 | 12 | 13 | 1 |  4 | 1620
##   flat_workshop         30  49  78 119 |  8 |  8 | 1 |  4 | 1724
##   flat_laundry          39  62 108 163 | 13 | 23 | 0 |  0 | 2595
##   flat_shrine           36  51  84 144 | 16 |  9 | 1 |  3 | 2813
##   flat_bath             19  45  84 133 | 10 |  9 | 0 |  0 | 2017
##   bar_counter           35  50 113 205 |  5 |  9 | 1 |  4 | 2765
##   bar_booths            19  58 103 171 | 10 |  5 | 0 |  0 | 2528
##   bar_pool              19  32  60  92 |  8 |  9 | 0 |  0 | 1341
##   bar_stage             16  34  76 148 |  5 |  6 | 1 |  1 | 2066
##   bar_pachinko          34  84 142 209 | 13 | 10 | 1 |  4 | 2763
##   bar_sake              33  67 125 185 | 11 | 10 | 0 |  0 | 2392
##   bar_vip               45  64 115 219 | 10 |  7 | 1 | 12 | 3048
##   bar_izakaya           35  64 121 207 | 11 |  6 | 1 |  4 | 2950
##   club_dancefloor       19  32  87 143 |  7 |  5 | 1 | 16 | 2228
##   club_stage            29  48  88 156 |  7 |  8 | 1 |  2 | 2521
##   club_dj               20  35  77 146 |  5 | 10 | 1 | 15 | 2591
##   club_cages            17  55  97 188 |  8 |  6 | 1 |  1 | 2604
##   club_vip              16  40  95 157 |  7 |  9 | 1 | 12 | 2420
##   club_chill            15  43  66 133 | 17 | 13 | 1 |  0 | 2346
##   club_bar              17  41  88 158 |  5 |  6 | 1 |  8 | 2309
##   club_holo             14  37  71 116 |  7 |  8 | 1 | 15 | 2780
##   shop_fashion          19  41  94 160 |  8 | 11 | 1 |  4 | 2313
##   shop_electronics      25  51  84 164 |  7 |  8 | 1 | 12 | 2304
##   shop_holo_pedestals   11  43  89 143 | 10 | 15 | 1 | 20 | 2008
##   shop_cosmetics        19  60 140 202 |  8 | 11 | 1 |  4 | 2902
##   shop_shoes            26  53 103 184 |  9 | 12 | 1 |  8 | 2638
##   shop_toys             26  59 132 183 | 11 | 19 | 1 |  6 | 2814
##   shop_cyberware        31  65 135 247 |  9 |  9 | 1 | 16 | 3297
##   shop_vending          18  49 113 159 | 10 |  8 | 1 |  1 | 2224
##   shop_foodcourt        26  43  87 164 |  6 | 11 | 1 |  3 | 2476
##   shop_checkout         21  47 107 156 |  9 |  7 | 0 |  0 | 2035
##   shop_escalator        15  45  84 125 |  5 | 11 | 1 |  1 | 2550
##   shop_promo            32  67 133 212 | 10 |  7 | 1 |  1 | 2943
##   klinik_ward           25  70 101 209 | 10 | 10 | 0 |  0 | 3031
##   klinik_icu            17  48  83 146 |  4 |  3 | 1 | 12 | 2035
##   klinik_station        20  41  86 155 | 11 |  5 | 1 |  4 | 2537
##   klinik_waiting        12  39 101 120 | 10 |  7 | 1 |  4 | 1909
##   klinik_or             31  46  89 171 |  8 |  6 | 1 | 16 | 2522
##   klinik_mri            21  42  93 171 | 10 |  7 | 1 | 12 | 3123
##   klinik_pharmacy       16  50  84 167 |  7 |  6 | 1 | 16 | 2228
##   klinik_ripper         17  49  95 188 |  7 |  5 | 1 | 16 | 2686
##   klinik_rehab          27  71 141 222 | 15 | 10 | 1 | 16 | 3507
##   klinik_morgue         22  47 100 160 | 10 |  7 | 1 | 16 | 2901
