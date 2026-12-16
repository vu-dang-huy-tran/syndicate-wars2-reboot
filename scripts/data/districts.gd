extends RefCounted
## districts.gd – Stadtviertel und Wahrzeichen. Damit die große Stadt nicht überall gleich aussieht und man immer
## ungefähr weiß, wo man ist:
##   VIERTEL: jeder Block gehört zum Viertel mit dem nächsten Saatpunkt (in Block-Koordinaten). Ein Viertel legt fest,
##     welche Bautypen vorkommen, wie hoch gebaut wird, welche Neonfarben und Fassaden es prägen und wer dort herumläuft.
##   WAHRZEICHEN: markante Einzelbauten an festen Plätzen. size 2 = Superblock aus 2 x 2 Blöcken – die Straßen dazwischen
##     entfallen (eine große Gehweg-Platte, keine Kreuzung, kein Verkehr). „block“ ist bei Superblöcken die Ecke mit den
##     kleinsten Koordinaten. faction: Dort sitzt die Zentrale dieser Fraktion (faction_squads.gd).
## Gebaut werden die Wahrzeichen von scripts/world/landmarks/<key>.gd.

const Config = preload("res://scripts/config.gd")

const CYAN := Color(0.0, 0.85, 1.0)
const MAGENTA := Color(1.0, 0.1, 0.65)
const AMBER := Color(1.0, 0.55, 0.1)
const VIOLET := Color(0.55, 0.3, 1.0)
const GREEN := Color(0.2, 1.0, 0.45)
const ICE := Color(0.7, 0.9, 1.0)
const RED := Color(1.0, 0.15, 0.2)
const PINK := Color(1.0, 0.4, 0.8)
const GOLD := Color(1.0, 0.8, 0.3)
const BLUE := Color(0.2, 0.45, 1.0)
const SODIUM := Color(1.0, 0.7, 0.25)

## Fassaden aus material_library.gd: Index = Neonfarbe (Cyan, Magenta, Amber, Violett, Grün) * 2 + Stil
## (0 = Wohnhaus mit Einzelfenstern, 1 = Büro mit Fensterbändern)
const FACADES_ALL := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

## types: Gewichte der Bautypen [Blockrand, Türme, Zeilen, Hallen, Grünanlage, Wasserplatz, Parkplatz, SOLITÄR]
## SOLITÄR ist der achte: EIN großer Bautyp auf dem Block (Hochhaus, Wohnsilo, Kaufhaus, Klinik,
## Datenspeicher – siehe data/building_types.gd), gebaut aus zwei oder drei Häusern, jedes höchstens einen halben
## Block groß (block_builder.MAX_LOT_SHARE). Welcher davon, sagt "big_types"; Mehrfachnennung
## gewichtet, genau wie bei "facades". pavement: Pflasterton der Gehwege
## roles: Faktor auf die Häufigkeit einer Rolle unter den Passanten (crowd_spawner.gd), Rest unverändert
##
## STRASSENTYPEN. "small_types" zählt auf, welche kleinen Läden (data/building_types.gd, SMALL) eine Straße
## dieses Viertels prägen – Mehrfachnennung gewichtet, genau wie bei "facades" und "big_types".
## "small_share" ist der Anteil der Parzellen, die überhaupt einen bekommen (block_builder._small_plan).
## Bewusst weit auseinander: Im Vergnügungsviertel ist fast jedes dritte Haus ein Laden, im Regierungs-
## viertel keines. Ein Wert über ~0,35 macht aus der Zeile eine Ladenstraße ohne Wohnhäuser dazwischen.
## LATERNENFARBE je Viertel (street_builder.build_street_light). Vorher trug jede Laterne eine zufällige
## Neonfarbe des Viertels; das nahm dem Bild den Kontrast warm gegen kalt, von dem Cyberpunk lebt:
## Natrium-Orange in Slums und Industrie, kaltes Weiß in Finanz- und Regierungsviertel, dazwischen warm.
const LAMP_COLORS := {
	"zentrum": Color(1.0, 0.90, 0.74),
	"finanz": Color(0.78, 0.90, 1.0),
	"vergnuegen": Color(1.0, 0.72, 0.88),
	"regierung": Color(0.74, 0.84, 1.0),
	"industrie": SODIUM,
	"sport": Color(0.86, 0.96, 1.0),
	"slums": Color(1.0, 0.64, 0.22),
	"tempel": Color(1.0, 0.82, 0.45),
	"wohnen": Color(1.0, 0.86, 0.62),
}

const DISTRICTS := {
	"zentrum": {"pavement": Color(0.47, 0.46, 0.43), "name": "DOWNTOWN", "seed": Vector2i(0, 0), "types": [0.34, 0.20, 0.22, 0.0, 0.0, 0.05, 0.04, 0.15], "height": 1.0,
		"big_types": ["turm", "turm", "kaufhaus", "kaufhaus", "wohnsilo", "klinik"],
		"neon": [CYAN, MAGENTA, AMBER, VIOLET, GREEN], "facades": FACADES_ALL, "map_color": Color(0.45, 0.4, 0.7), "roles": {},
		# Einkaufslage: Arkaden und Nudelbars, dazwischen ein Pfandhaus. Kein Rotlicht, das sitzt östlich.
		"small_types": ["arkade", "arkade", "nudelbar", "nudelbar", "pfandhaus"], "small_share": 0.18},
	"finanz": {"pavement": Color(0.5, 0.55, 0.62), "name": "FINANCIAL DISTRICT", "seed": Vector2i(-4, -4), "types": [0.1, 0.5, 0.07, 0.0, 0.0, 0.08, 0.03, 0.22], "height": 1.45,
		"big_types": ["turm", "turm", "turm", "datenfestung", "datenfestung", "kaufhaus"],
		"neon": [CYAN, ICE, ICE, VIOLET], "facades": [1, 7, 1, 9], "map_color": Color(0.2, 0.75, 0.95),
		"roles": {Config.ROLE_RIVAL_AGENT: 3.0, Config.ROLE_PUNK: 0.2, Config.ROLE_DOCTOR: 1.5},
		# Zwischen den Türmen ist für Kleingewerbe kein Platz: nur hier und da eine Nudelbar für die
		# Nachtschicht. 0,03 heißt bei rund 30 Parzellen je Block etwa ein Stand pro Block.
		"small_types": ["nudelbar"], "small_share": 0.03},
	"vergnuegen": {"pavement": Color(0.4, 0.31, 0.42), "name": "PLEASURE DISTRICT", "seed": Vector2i(4, -4), "types": [0.26, 0.08, 0.48, 0.0, 0.0, 0.04, 0.04, 0.1], "height": 0.85,
		"big_types": ["kaufhaus", "kaufhaus", "turm", "wohnsilo"],
		"neon": [MAGENTA, PINK, RED, AMBER, VIOLET], "facades": [2, 3, 4, 6], "map_color": Color(1.0, 0.25, 0.7),
		"roles": {Config.ROLE_PUNK: 1.6, Config.ROLE_SOLDIER: 0.4},
		# Rotlichtviertel: fast jede Fassade trägt Reklame, einschlägige Texte, Tänzerinnen und Herzen auf den Tafeln
		"ads": 0.85, "screen_contents": [5, 5, 6, 0], "projection_contents": [5, 5, 5, 6],
		"sign_texts": ["GIRLS GIRLS GIRLS", "LOVE HOTEL", "PEEP SHOW", "EROTIC MASSAGE", "ESCORT 24H", "STRIP CLUB", "SEX SHOP",
			"HOSTESS BAR", "NIGHT CLUB EDEN", "XXX LIVE", "RED LIGHT", "TABLE DANCE", "PRIVATE ROOMS", "CYBER LOVE", "SYNTH DOLLS",
			"SIM-STIM EROTICA", "18+", "風俗", "ラブホテル", "ソープランド", "キャバクラ", "大人の店", "ピンクサロン"],
		"blade_texts": ["GIRLS", "XXX", "LOVE", "EROS", "SEXY", "LIVE", "18+", "ラブ", "風俗", "ホテル", "クラブ", "大人"],
		# Höchster Anteil der Stadt: Fast jede dritte Parzelle ist ein Laden, und drei von sieben davon
		# ein Stripclub. Mehr, und es bliebe keine Wohnbebauung, gegen die sich das absetzt.
		"small_types": ["stripclub", "stripclub", "stripclub", "nudelbar", "nudelbar", "arkade", "pfandhaus"],
		"small_share": 0.32},
	"regierung": {"pavement": Color(0.42, 0.47, 0.57), "name": "GOVERNMENT DISTRICT", "seed": Vector2i(5, 1), "types": [0.46, 0.22, 0.08, 0.0, 0.0, 0.05, 0.04, 0.15], "height": 1.1,
		"big_types": ["klinik", "klinik", "turm", "datenfestung", "wohnsilo"],
		"neon": [BLUE, ICE, CYAN], "facades": [1, 9, 0], "map_color": Color(0.3, 0.45, 1.0),
		"roles": {Config.ROLE_POLICE: 2.6, Config.ROLE_SOLDIER: 2.2, Config.ROLE_PUNK: 0.1},
		# Keine Straßentypen. Das Regierungsviertel ist das einzige Viertel ohne Kleingewerbe – gerade
		# diese Leere macht es aus der Luft erkennbar.
		"small_types": [], "small_share": 0.0},
	"industrie": {"pavement": Color(0.31, 0.28, 0.24), "name": "INDUSTRIAL ZONE", "seed": Vector2i(4, 5), "types": [0.09, 0.0, 0.17, 0.6, 0.0, 0.0, 0.12, 0.12], "height": 0.7,
		"big_types": ["datenfestung", "datenfestung", "wohnsilo"],
		"neon": [SODIUM, AMBER, AMBER, RED], "facades": [4, 5], "map_color": Color(1.0, 0.6, 0.15),
		"roles": {Config.ROLE_SOLDIER: 1.6, Config.ROLE_DOCTOR: 0.3},
		# Fast nur Hallen; die wenigen Zeilen am Rand bekommen ein Pfandhaus oder eine Kantine.
		"small_types": ["pfandhaus", "nudelbar"], "small_share": 0.08},
	"sport": {"pavement": Color(0.4, 0.48, 0.43), "name": "ARENA DISTRICT", "seed": Vector2i(0, 5), "types": [0.35, 0.09, 0.19, 0.0, 0.18, 0.07, 0.08, 0.1], "height": 0.8,
		"big_types": ["kaufhaus", "wohnsilo", "turm"],
		"neon": [GREEN, ICE, CYAN, AMBER], "facades": [8, 9, 0, 4], "map_color": Color(0.3, 0.95, 0.5), "roles": {},
		# Rund um die Arena: Spielhallen für die Wartezeit vor dem Kampf, dazu Garküchen.
		"small_types": ["arkade", "arkade", "nudelbar"], "small_share": 0.20},
	"slums": {"pavement": Color(0.27, 0.25, 0.27), "name": "SLUMS", "seed": Vector2i(-5, 4), "types": [0.18, 0.0, 0.58, 0.09, 0.0, 0.0, 0.09, 0.14], "height": 0.55,
		"big_types": ["wohnsilo", "wohnsilo", "wohnsilo", "klinik"],
		"neon": [VIOLET, MAGENTA, GREEN, RED], "facades": [6, 2, 8], "map_color": Color(0.6, 0.3, 0.8),
		"roles": {Config.ROLE_PUNK: 3.0, Config.ROLE_POLICE: 0.3, Config.ROLE_DOCTOR: 0.2, Config.ROLE_RIVAL_AGENT: 0.3},
		# Hier gibt es keine Klinik, sondern den Ripperdoc, und kein Kaufhaus, sondern das Pfandhaus.
		# Fast so dicht wie im Vergnügungsviertel, aber mit dem billigeren Sortiment.
		# ANTEIL BLEIBT 0,30: Ein Zeilenblock hat vier Zeilen zu je sechs bis sieben Parzellen, also rund
		# 26 Stück – 0,30 sind etwa acht Läden je Block, der zweithöchste Wert der Stadt. Dass die Slums
		# im Bild trotzdem leer wirken, liegt nicht an der ZAHL, sondern am Sortiment: Das Pfandhaus ist
		# mit lit 0,2 und ads 0,15 der dunkelste kleine Typ überhaupt und zog zwei von sechs Losen. Eines
		# davon wird zur Nudelbar – der Typ, den man aus der Ferne am warmen Licht überhaupt erkennt.
		"small_types": ["ripperdoc", "ripperdoc", "pfandhaus", "nudelbar", "nudelbar", "stripclub"],
		"small_share": 0.30},
	"tempel": {"pavement": Color(0.64, 0.57, 0.43), "name": "TEMPLE QUARTER", "seed": Vector2i(-5, 0), "types": [0.47, 0.04, 0.19, 0.0, 0.09, 0.11, 0.04, 0.09], "height": 0.8,
		"big_types": ["wohnsilo", "klinik", "kaufhaus"],
		"neon": [GOLD, GOLD, ICE, AMBER], "facades": [4, 0, 5], "map_color": Color(1.0, 0.85, 0.4),
		"roles": {Config.ROLE_ZEALOT: 3.5, Config.ROLE_PRIEST: 3.0, Config.ROLE_PUNK: 0.2},
		# Pilgerlage: Garküchen für die Wartenden, sonst nichts – Spielhalle und Pfandhaus wären hier
		# ein Bruch im Bild.
		"small_types": ["nudelbar"], "small_share": 0.10,
		# E4a (2026-11-23) SCHILDER DER KIRCHE (Nachtrag L2 der Kartenkritik: „CYBERSMART“ am Portal der Kathedrale von K11): eigene
		# Leuchtschrift für das Tempelviertel, englisch wie alle Spieltexte. GENAU 16 Einträge wie Config.SIGN_TEXTS: advertising_builder
		# zieht weiter EINEN Wurf je Schild (BuildContext.pick: randi() % Länge), bei gleicher Länge steht jedes Schild auf derselben
		# Stelle der Liste wie vorher (CYBERSMART -> SANCTUARY, NEURO-LINK -> PILGRIM HOSTEL, DREAMWARE -> SALVATION NOW …). Den Namen
		# TEMPLE OF THE NEW EPOCH trägt die Kirchenzentrale schon (faction_squads) – er steht darum nicht auf Stelle 0/3/4/7/11, die
		# auf K11 an Kathedrale und Pfarrhäusern zu sehen sind. Keine Wörter aus building_builder.SIGN_DANCER_WORDS.
		"sign_texts": ["SANCTUARY", "TEMPLE OF THE NEW EPOCH", "PRAYER HALL", "PILGRIM HOSTEL", "CONFESSION 24H", "HOLY WATER",
			"BLESSED CHROME", "SALVATION NOW", "INCENSE & CANDLES", "SACRED RELICS", "PILGRIM MEALS", "ABSOLUTION", "EPOCH CHAPEL",
			"NEW EPOCH", "DONATIONS WELCOME", "MEDITATION"]},
	"wohnen": {"pavement": Color(0.5, 0.47, 0.42), "name": "RESIDENTIAL DISTRICT", "seed": Vector2i(0, -5), "types": [0.45, 0.09, 0.11, 0.0, 0.13, 0.07, 0.07, 0.16], "height": 0.95,
		"big_types": ["wohnsilo", "wohnsilo", "klinik", "turm", "kaufhaus"],
		"neon": [GREEN, CYAN, AMBER], "facades": [0, 2, 4, 6, 8], "map_color": Color(0.35, 0.8, 0.75),
		"roles": {Config.ROLE_DOCTOR: 1.5, Config.ROLE_RIVAL_AGENT: 0.5},
		# Nahversorgung an der Ecke: eine Garküche, eine Spielhalle. Mehr hält ein Wohnviertel nicht aus.
		"small_types": ["nudelbar", "arkade"], "small_share": 0.14},
}

const LANDMARKS := [
	{"key": "stadium", "name": "COMBAT ARENA", "block": Vector2i(-1, 4), "size": 2},
	{"key": "park", "name": "CENTRAL PARK", "block": Vector2i(-1, -5), "size": 2},   # vorher (-1, -6): Stadt ist 11 x 11 Blöcke
	{"key": "powerplant", "name": "POWER PLANT", "block": Vector2i(4, 4), "size": 2},
	{"key": "temple", "name": "TEMPLE OF THE NEW EPOCH", "block": Vector2i(-5, -1), "size": 2, "faction": "church"},   # vorher (-6, -1)
	{"key": "cinema", "name": "HOLO PALACE", "block": Vector2i(3, -3), "size": 1},
	{"key": "holo_plaza", "name": "HOLO PLAZA", "block": Vector2i(4, -4), "size": 1},
	{"key": "casino", "name": "PAGODA", "block": Vector2i(5, -5), "size": 1},
	{"key": "tower", "name": "SYNDICATE TOWER", "block": Vector2i(-4, -4), "size": 1, "faction": "syndicate"},
	{"key": "police_hq", "name": "POLICE HQ", "block": Vector2i(5, 0), "size": 1, "faction": "police"},
	{"key": "barracks", "name": "MILITIA BARRACKS", "block": Vector2i(5, 2), "size": 1, "faction": "militia"},   # vorher (6, 2)
	{"key": "hideout", "name": "UNGUIDED HIDEOUT", "block": Vector2i(-5, 5), "size": 1, "faction": "unguided"},
]


## VIERTEL AUS DEM MISSIONSEDITOR: Vector2i(gx, gz) -> Viertel-Schlüssel. Die Mission malt Blöcke einem Viertel zu;
## city_builder.build setzt die Tabelle vor dem Stadtbau (leer im freien Spiel). Weil jede Stelle der Stadt über
## of_block/at_position fragt (Laternenfarbe, Minikarte, Banner, Passanten-Rollen), gilt die Zuordnung überall.
static var block_overrides: Dictionary = {}

## FREIE KARTEN (city.base == "freeform"): Viertel aus dem Raster der Karte (freeform/district_map.gd), gesetzt von
## CityModel.activate – Callable (pos: Vector3) -> String. Leer auf der Rasterstadt; Session.release_all leert es.
static var position_override := Callable()
## Freie Karte aktiv: Die Wahrzeichen der Rasterstadt gibt es dort nicht (keine Superblöcke, keine entfallenen
## Kreuzungen) – landmark_at / landmarks / in_superblock / removed_junctions antworten leer.
static var freeform := false

## KLEINERE STADT JE MISSION (Nutzer 2026-10-13: „Mach die Free-Roam-Map etwas kleiner. Es ruckelt auf meiner Kiste.“):
## LANDMARKS und die Saatpunkte sind für 11 x 11 Blöcke geschrieben. Verlangt eine Mission weniger (Config.layout_half),
## rücken sie nach innen (layout_for, seeds_for) – sonst fehlten Kaserne, Polizei, Tempel und Versteck, die am Rand stehen,
## und mit der Kaserne das Ziel des freien Spiels. Bei voller Größe kommen genau die Konstanten zurück: Die Stadt bleibt
## bitgleich. Zwischenspeicher je Rasterhälfte (reine Funktion der Größe, kein Würfel).
static var _layouts := {}       # Rasterhälfte -> Array der Wahrzeichen
static var _seeds := {}         # Rasterhälfte -> {Viertel: Saatpunkt}
static var _follow := {}        # Rasterhälfte -> [{Zelle: Versatz} Datei -> Stadt, {Zelle: Versatz} Stadt -> Datei] (follow_shift)
const _NO_SPOT := Vector2i(-9999, -9999)


## Viertel eines Blocks: das mit dem nächsten Saatpunkt – oder das, was die Mission dem Block zugemalt hat.
static func of_block(gx: int, gz: int) -> String:
	if freeform and position_override.is_valid():
		var drawn: Variant = position_override.call(Vector3(gx * Config.BLOCK_SPACING, 0.0, gz * Config.BLOCK_SPACING))
		if drawn is String and DISTRICTS.has(drawn):
			return drawn
	if not block_overrides.is_empty():
		var painted: Variant = block_overrides.get(Vector2i(gx, gz))
		if painted is String and DISTRICTS.has(painted):
			return painted
	var best := "zentrum"
	var best_distance := INF
	var seeds := seeds_for(Config.layout_half())
	for key: String in DISTRICTS:
		var seed_block: Vector2i = seeds[key]
		var d := Vector2(gx - seed_block.x, gz - seed_block.y).length_squared()
		if d < best_distance:
			best_distance = d
			best = key
	return best


static func at_position(pos: Vector3) -> String:
	if position_override.is_valid():
		var drawn: Variant = position_override.call(pos)
		if drawn is String and DISTRICTS.has(drawn):
			return drawn
	return of_block(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))


static func info(key: String) -> Dictionary:
	return DISTRICTS.get(key, DISTRICTS["zentrum"])


## Wahrzeichen, dessen Platz (Block oder Superblock) den Block (gx, gz) enthält – sonst leeres Dictionary.
static func landmark_at(gx: int, gz: int) -> Dictionary:
	if freeform:
		return {}
	for landmark: Dictionary in layout_for(Config.layout_half()):
		var block: Vector2i = landmark["block"]
		var size: int = landmark["size"]
		if gx >= block.x and gx < block.x + size and gz >= block.y and gz < block.y + size:
			return landmark
	return {}


## Mittelpunkt des Wahrzeichen-Platzes (Weltkoordinaten, y = 0).
static func landmark_center(landmark: Dictionary) -> Vector3:
	var block: Vector2i = landmark["block"]
	var shift := (int(landmark["size"]) - 1) * 0.5
	return Vector3((block.x + shift) * Config.BLOCK_SPACING, 0.0, (block.y + shift) * Config.BLOCK_SPACING)


## Kantenlänge der Gehweg-Platte: ein Block = SIDEWALK_SIZE, Superblock = zwei Blöcke samt der Straße dazwischen.
static func landmark_slab(landmark: Dictionary) -> float:
	return Config.SIDEWALK_SIZE + (int(landmark["size"]) - 1) * Config.BLOCK_SPACING


## Kreuzungen, die in Superblöcken verschwinden: Position (Weltkoordinaten) der Kreuzung in der Mitte jedes 2x2-Platzes.
static func removed_junctions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if freeform:
		return result
	for landmark: Dictionary in layout_for(Config.layout_half()):
		if int(landmark["size"]) == 2:
			result.append(landmark_center(landmark))
	return result


## Liegt pos auf dem Platz eines Superblocks (dort gibt es keine Straßen)?
static func in_superblock(pos: Vector3) -> bool:
	if freeform:
		return false
	for landmark: Dictionary in layout_for(Config.layout_half()):
		if int(landmark["size"]) < 2:
			continue
		var center := landmark_center(landmark)
		var half := landmark_slab(landmark) / 2.0
		if absf(pos.x - center.x) < half and absf(pos.z - center.z) < half:
			return true
	return false


## Die Wahrzeichen der laufenden Karte: LANDMARKS auf der Rasterstadt, leer auf freien Karten. Wer über alle
## Wahrzeichen läuft (Minikarte, Gelände-Einebnung), fragt besser hier als direkt die Konstante.
static func landmarks() -> Array:
	return [] if freeform else layout_for(Config.layout_half())


## Saatpunkte der Viertel für eine Stadt mit half Blöcken bis zum Rand: im selben Verhältnis wie die Stadt nach innen
## gerückt (9 x 9: Regierung (5, 1) -> (4, 1)), damit jedes Viertel seinen Anteil behält. Volle Größe = DISTRICTS.
static func seeds_for(half: int) -> Dictionary:
	if _seeds.has(half):
		return _seeds[half]
	var full := Config.full_half()
	var out := {}
	for key: String in DISTRICTS:
		var at: Vector2i = DISTRICTS[key]["seed"]
		if half < full:
			at = Vector2i(roundi(float(at.x) * half / full), roundi(float(at.y) * half / full))
		out[key] = at
	_seeds[half] = out
	return out


## Wahrzeichen für eine Stadt mit half Blöcken bis zum Rand (volle Größe = LANDMARKS selbst). Regeln, fest und ohne Würfel:
## – Wer schon hineinpasst, bleibt. Wer am Rand stand, rückt genau so weit nach innen, wie die Stadt schrumpft; wer vorher
##   mindestens einen Block Abstand zum Rand hatte, behält ihn, solange die Stadt das hergibt.
## – Überlappt der Platz einen schon vergebenen, nimmt es den nächsten freien (kleinster Abstand zum Wunschplatz, dann näher
##   an der Mitte). Der Startblock (0, 0) bleibt frei – dort steht der Trupp.
## – Reihenfolge: zuerst die Kaserne (Ziel des freien Spiels), dann die übrigen Zentralen, dann der Rest wie in LANDMARKS.
## – Höchstens die Hälfte der Blöcke wird Wahrzeichen: Auf 5 x 5 entfallen Park, Kraftwerk, Kino, Plaza und Pagode, sonst
##   bliebe kaum ein Block mit Häusern (Passanten, Türen, Läden) übrig.
## Verschobene tragen "from" (ihr Block der vollen Stadt): city_builder würfelt sie damit wie vorher, und Missionsinhalt
## auf ihrem alten Platz wandert mit (follow_landmark). Reihenfolge der Liste wie LANDMARKS.
static func layout_for(half: int) -> Array:
	var full := Config.full_half()
	if half >= full:
		return LANDMARKS
	if _layouts.has(half):
		return _layouts[half]
	var order: Array[int] = []
	for i in LANDMARKS.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return _rank(a) < _rank(b))
	var side := 2 * half + 1
	var budget := floori(side * side / 2.0)
	var taken := {Vector2i.ZERO: true}
	var used := 0
	var placed := {}
	for i in order:
		var landmark: Dictionary = LANDMARKS[i]
		var size: int = landmark["size"]
		if used + size * size > budget:
			continue
		var spot := _free_spot(landmark, half, full, taken)
		if spot == _NO_SPOT:
			continue
		for dx in size:
			for dz in size:
				taken[spot + Vector2i(dx, dz)] = true
		used += size * size
		var copy := landmark.duplicate()
		if spot != landmark["block"]:
			copy["block"] = spot
			copy["from"] = landmark["block"]
		placed[i] = copy
	var result: Array = []
	for i in LANDMARKS.size():
		if placed.has(i):
			result.append(placed[i])
	_layouts[half] = result
	return result


## Platzreihenfolge: Kaserne, andere Zentralen, Rest – innerhalb der Gruppe wie in LANDMARKS
static func _rank(i: int) -> int:
	var faction := String((LANDMARKS[i] as Dictionary).get("faction", ""))
	var group := 0 if faction == "militia" else (1 if faction != "" else 2)
	return group * 100 + i


## Ecke (kleinste Koordinaten) für ein Wahrzeichen in der kleineren Stadt, _NO_SPOT wenn nichts frei ist (siehe layout_for)
static func _free_spot(landmark: Dictionary, half: int, full: int, taken: Dictionary) -> Vector2i:
	var block: Vector2i = landmark["block"]
	var size: int = landmark["size"]
	for margin: int in [1, 0]:
		# Randabstand je Seite wie in der vollen Stadt, höchstens margin; erst wenn das nirgends geht, ganz an den Rand
		var lo_x := -half + mini(block.x + full, margin)
		var hi_x := half - mini(full - (block.x + size - 1), margin) - size + 1
		var lo_z := -half + mini(block.y + full, margin)
		var hi_z := half - mini(full - (block.y + size - 1), margin) - size + 1
		if lo_x > hi_x or lo_z > hi_z:
			continue
		var want := Vector2i(clampi(block.x, lo_x, hi_x), clampi(block.y, lo_z, hi_z))
		var best := _NO_SPOT
		var best_d := 0
		var best_m := 0
		for x in range(lo_x, hi_x + 1):
			for z in range(lo_z, hi_z + 1):
				var free := true
				for dx in size:
					for dz in size:
						if taken.has(Vector2i(x + dx, z + dz)):
							free = false
				if not free:
					continue
				var d := (x - want.x) * (x - want.x) + (z - want.y) * (z - want.y)
				var m := absi(x) + absi(z)
				if best == _NO_SPOT or d < best_d or (d == best_d and m < best_m):
					best = Vector2i(x, z)
					best_d = d
					best_m = m
		if best != _NO_SPOT:
			return best
	return _NO_SPOT


## MISSIONSINHALT WANDERT MIT SEINEM WAHRZEICHEN: p (Welt x/z) lag in der vollen Stadt auf dem Platz eines Wahrzeichens
## (samt halber Straße rundum), das bei half woanders steht -> um dieselbe Strecke versetzt. So stehen die Wachen des
## freien Spiels auch in der kleineren Stadt (7 x 7) am Kasernentor und die Sperrzonen dahinter. back = umgekehrt, vom neuen Platz auf den
## alten (die Datei hält Koordinaten der vollen Stadt, siehe city_size.gd). Was in der vollen Stadt auf einem gewöhnlichen
## Block stand, den jetzt ein umgezogenes Wahrzeichen belegt, tauscht mit ihm den Platz (siehe _follow_maps). Alles andere
## bleibt, wo es ist.
static func follow_landmark(p: Vector2, half: int, back := false) -> Vector2:
	return p + Vector2(follow_shift(float(p.x), float(p.y), half, back)) * Config.BLOCK_SPACING


## Dasselbe als Versatz in BLÖCKEN (Vector2i.ZERO = bleibt). x/z als float (64 Bit): city_size.gd rechnet damit die Orte der
## Missionsdatei um, ohne dass aus 111,85 über Vector2 (32 Bit) ein 111,849998 in der gespeicherten Datei wird.
## Zelle = Block samt halber Straße rundum: Zelle gx reicht von (gx - 0,5) · 66 bis (gx + 0,5) · 66.
static func follow_shift(x: float, z: float, half: int, back := false) -> Vector2i:
	if half >= Config.full_half():
		return Vector2i.ZERO
	var spacing := Config.BLOCK_SPACING
	var cell := Vector2i(floori(x / spacing + 0.5), floori(z / spacing + 0.5))
	var maps: Array = _follow_maps(half)
	var shifts: Dictionary = maps[1] if back else maps[0]
	return shifts.get(cell, Vector2i.ZERO)


## Versatz je Zelle für follow_shift: [Datei -> Stadt, Stadt -> Datei]. WARUM EIN TAUSCH: Rückte nur der Inhalt des alten
## Platzes mit, landeten zwei Orte der Datei in derselben Zelle der kleineren Stadt (der alte Platz des Wahrzeichens und der
## gewöhnliche Block, auf dem es jetzt steht) – beim Speichern wanderte dann auch der zweite auf den alten Platz, und jedes
## Öffnen und Speichern im Editor (auch die Sicherung alle zwei Minuten) verschob still Missionsinhalt der vollen Stadt.
## Darum eine Umordnung der Zellen: alter Platz -> neuer Platz; ein überbauter gewöhnlicher Block -> die Zelle, die frei
## wurde (Ende seiner Kette: Wahrzeichen A zieht auf den alten Platz von B, B weiter …); alles andere bleibt. Hin und
## zurück ergibt so immer genau die Datei.
static func _follow_maps(half: int) -> Array:
	if _follow.has(half):
		return _follow[half]
	var there := {}   # Zelle eines alten Platzes -> Zelle des neuen
	for landmark: Dictionary in layout_for(half):
		if not landmark.has("from"):
			continue
		var from: Vector2i = landmark["from"]
		var move: Vector2i = landmark["block"] - from
		var size: int = landmark["size"]
		for dx in size:
			for dz in size:
				there[from + Vector2i(dx, dz)] = from + Vector2i(dx, dz) + move
	var came_from := {}   # Zelle eines neuen Platzes -> Zelle des alten
	for old_cell: Vector2i in there:
		came_from[there[old_cell]] = old_cell
	var forward := {}
	var backward := {}
	for old_cell: Vector2i in there:
		var new_cell: Vector2i = there[old_cell]
		forward[old_cell] = new_cell - old_cell
		backward[new_cell] = old_cell - new_cell
	for new_cell: Vector2i in came_from:
		if there.has(new_cell):
			continue   # war selbst ein alter Platz: oben schon versetzt
		# gewöhnlicher Block, jetzt überbaut: die Kette der Umzüge zurück bis zu einem Platz, der frei geworden ist
		var freed: Vector2i = came_from[new_cell]
		while came_from.has(freed):
			freed = came_from[freed]
		forward[new_cell] = freed - new_cell
		backward[freed] = new_cell - freed
	var maps := [forward, backward]
	_follow[half] = maps
	return maps
