extends RefCounted
## district_decay.gd – VERFALLSPROFIL JE STADTTEIL. Jeder Stadtteil sieht anders heruntergekommen aus: Slums rostig, vollgesprüht
## und vernagelt, Industrie rußschwarz und ölverschmiert, Tempelviertel bemoost, Finanz- und Regierungsviertel am
## gepflegtesten (aber nie sauber). Die Zahlen sind Faktoren, 1,0 = Mittelmaß, höchstens 2,0.
##
## Zwei Abnehmer:
##   * die SHADER (shaders/grime.gdshaderinc): publish() schreibt je Häuserblock ein Texel in zwei RGBA8-Texturen
##     (sw2_district_a / sw2_district_b) und setzt das Gitter (sw2_district_grid). Gebäude, Straßen, Gehwege und Dächer
##     lesen damit das Profil ihres Blocks – auch das, was der Editor einem Block zugemalt hat (Districts.of_block).
##   * die GEOMETRIE (world/street_wires.gd): "cables" und "laundry" bestimmen, wie viele Kabelstränge und Wäscheleinen
##     in diesem Stadtteil über die Straßen hängen.
##
## Kanäle (Byte = Wert / 2):  A: Verfall gesamt, Rost, Moos, Ruß   B: Graffiti, Müll, vernagelte Fenster, Risse/Öl
##                           C: Stil-Nummer (Byte = Nummer * 16), Fensterlicht, Zustand der Fahrbahnmarkierungen
## WOHLSTAND UND LICHT (ärmere Viertel leuchten weniger – Nutzerwunsch 2026-10-08):
##   "neon"    Faktor auf Neonreklame (Schilder, Streifen, Bildschirme, Lichter dazu): unter 1 fallen Schilder ganz weg
##             (Anteil 1 - neon, höchstens 85 %), die übrigen sind gedimmt und flackern teils (world/district_lighting.gd)
##   "lamps"   Anteil der Straßenlaternen, die BRENNEN (Rest ist ausgefallen: dunkler Kopf, kein Licht)
##   "flicker" Anteil der brennenden Laternen, die flackern
##   "windows" Faktor auf beleuchtete Fenster (Shader: Karte C, facade.gdshader)
##   "roads"   Zustand der Fahrbahn: Markierungen (Sichtbarkeit, Leuchten) – Shader, Karte C

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")

## Neutrales Profil (die Vorgabe-Textur assets/district_default.res enthält genau das)
const NEUTRAL := {"style": 0, "neon": 1.0, "lamps": 1.0, "flicker": 0.0, "windows": 1.0, "roads": 1.0, "decay": 1.0, "rust": 1.0, "moss": 1.0, "soot": 1.0, "graffiti": 1.0, "litter": 1.0, "boards": 1.0,
	"cracks": 1.0, "cables": 1.0, "laundry": 1.0}

const PROFILES := {
	# SLUMS: das Schlimmste der Stadt – Rost, Graffiti an jeder Wand, halbe Häuser vernagelt, Müll bis zu den Knöcheln,
	# Wäscheleinen und Kabelgewirr über jeder Gasse.
	"slums": {"style": 1, "neon": 0.30, "lamps": 0.55, "flicker": 0.35, "windows": 0.45, "roads": 0.30, "decay": 1.55, "rust": 1.3, "moss": 0.8, "soot": 0.9, "graffiti": 1.8, "litter": 1.7, "boards": 1.8,
		"cracks": 1.5, "cables": 1.6, "laundry": 2.0},
	# INDUSTRIE: Ruß bis hoch an die Wände, Rost, Ölflecken, aufgerissener Asphalt; kaum Graffiti, keine Wäsche.
	"industrie": {"style": 2, "neon": 0.50, "lamps": 0.75, "flicker": 0.25, "windows": 0.60, "roads": 0.70, "decay": 1.35, "rust": 1.6, "moss": 0.2, "soot": 1.8, "graffiti": 0.5, "litter": 0.9, "boards": 0.9,
		"cracks": 1.4, "cables": 1.9, "laundry": 0.15},
	# VERGNÜGUNGSVIERTEL: Reklame überall, darunter Sprühfarbe, Müll von der letzten Nacht, Kabel für die Neonröhren.
	"vergnuegen": {"style": 3, "neon": 1.30, "lamps": 0.92, "flicker": 0.12, "windows": 1.10, "roads": 1.00, "decay": 1.0, "rust": 0.5, "moss": 0.2, "soot": 0.6, "graffiti": 1.7, "litter": 1.0, "boards": 0.4,
		"cracks": 0.8, "cables": 1.5, "laundry": 0.4},
	# ARENA: Spielhallen, Imbisse und Wettbüros – Müll und Sprühfarbe, sonst mäßig.
	"sport": {"style": 4, "neon": 0.95, "lamps": 0.92, "flicker": 0.10, "windows": 0.95, "roads": 0.90, "decay": 0.95, "rust": 0.8, "moss": 0.3, "soot": 0.7, "graffiti": 1.3, "litter": 1.4, "boards": 0.5,
		"cracks": 0.9, "cables": 1.0, "laundry": 0.7},
	# DOWNTOWN: gebrauchte Innenstadt – Ruß am Sockel, Plakatreste, aber die Fassaden werden gehalten.
	"zentrum": {"style": 5, "neon": 1.00, "lamps": 0.95, "flicker": 0.08, "windows": 1.00, "roads": 1.00, "decay": 0.85, "rust": 0.7, "moss": 0.3, "soot": 0.9, "graffiti": 0.9, "litter": 1.0, "boards": 0.5,
		"cracks": 0.9, "cables": 1.2, "laundry": 0.5},
	# WOHNEN: einfache Mietshäuser mit Wäsche an den Leinen, Moos in den Hinterhöfen.
	"wohnen": {"style": 6, "neon": 0.75, "lamps": 0.88, "flicker": 0.15, "windows": 0.85, "roads": 0.80, "decay": 0.8, "rust": 0.6, "moss": 0.7, "soot": 0.7, "graffiti": 0.8, "litter": 0.8, "boards": 0.6,
		"cracks": 0.8, "cables": 0.9, "laundry": 1.5},
	# TEMPEL: alt, feucht, bemoost; kaum Graffiti, dafür Gebetsfahnen statt Wäsche (Leinen bleiben, Farben sind bunt).
	"tempel": {"style": 7, "neon": 0.75, "lamps": 0.85, "flicker": 0.15, "windows": 0.80, "roads": 0.70, "decay": 0.7, "rust": 0.3, "moss": 1.6, "soot": 0.4, "graffiti": 0.3, "litter": 0.5, "boards": 0.2,
		"cracks": 0.8, "cables": 0.5, "laundry": 1.1},
	# FINANZ: Konzernglas – am saubersten, aber Regen und Smog bleiben nicht draußen.
	"finanz": {"style": 8, "neon": 1.10, "lamps": 1.00, "flicker": 0.00, "windows": 1.20, "roads": 1.30, "decay": 0.5, "rust": 0.3, "moss": 0.0, "soot": 0.6, "graffiti": 0.2, "litter": 0.35, "boards": 0.1,
		"cracks": 0.4, "cables": 1.3, "laundry": 0.05},
	# REGIERUNG: sauber gehalten und bewacht. Ein Rest Grau bleibt.
	"regierung": {"style": 9, "neon": 0.70, "lamps": 1.00, "flicker": 0.00, "windows": 0.90, "roads": 1.20, "decay": 0.45, "rust": 0.3, "moss": 0.1, "soot": 0.45, "graffiti": 0.1, "litter": 0.25, "boards": 0.1,
		"cracks": 0.35, "cables": 0.6, "laundry": 0.0},
}

const NEUTRAL_TEXTURE := "res://assets/district_default.res"
const NEUTRAL_STYLE_TEXTURE := "res://assets/district_style_default.res"

## Raster der FREIEN KARTEN (freeform/district_map.gd: 90 x 90 Zellen zu 11 m ueber +-495 m). Auf ihnen malt der Editor
## Stadtteile zellenweise – die Shader-Karte bekommt dort dieselbe Aufloesung statt eines Texels je 66-m-Block.
const FREEFORM_CELL := 11.0
const FREEFORM_SIZE := 90
const FREEFORM_HALF := 495.0

## Kurzbeschreibung des Verfalls je Stadtteil (Editor: Tooltip der Stadtteil-Liste, englisch wie die ganze Oberflaeche)
const NOTES := {
	"slums": "worst: rust, graffiti everywhere, boarded windows, litter, laundry lines, tangled cables",
	"industrie": "soot up the walls, rust, oil stains, cracked asphalt, heavy cables",
	"vergnuegen": "glossy wet lacquer, graffiti and posters under the neon, cables for the signs",
	"sport": "litter and graffiti around the arcades",
	"zentrum": "used downtown: soot at the base, posters, some graffiti",
	"wohnen": "plain flats: laundry lines, moss in the back yards",
	"tempel": "old and damp: moss and algae, few cables",
	"finanz": "cleanest, but never spotless",
	"regierung": "kept clean and guarded",
}

## Gehalten, solange die Stadt steht (publish); jenseits der Karte klemmen die Texturen auf den Randtexel
static var _tex_a: ImageTexture
static var _tex_b: ImageTexture
static var _tex_c: ImageTexture


static func profile(district: String) -> Dictionary:
	return PROFILES.get(district, NEUTRAL)


## Profil an einer Weltposition (Stadtteil des Blocks, auch mit Editor-Überschreibung)
static func profile_at(pos: Vector3) -> Dictionary:
	return profile(Districts.at_position(pos))


## LICHTFARBEN je Stil (Kiosks, Brücken – Config.UNDERGROUND_DISTRICT_COLORS, Nutzer 2026-11-30). ZWILLING von gr_street_tone in
## shaders/grime.gdshaderinc (Straßenschein am Turmfuß): wer hier eine Farbe ändert, ändert sie dort auch.
const LIGHT_TONES := {
	1: [Color(1.00, 0.48, 0.08), Color(0.80, 0.20, 0.08)],   # Slums: Natriumdampf-Amber / Glutrot
	2: [Color(0.92, 0.78, 0.10), Color(1.00, 0.40, 0.05)],   # Industrie: Schwefelgelb / Orange
	3: [Color(0.95, 0.08, 0.45), Color(0.10, 0.55, 0.95)],   # Vergnügen: Magenta / Cyan
	4: [Color(0.14, 0.90, 0.38), Color(0.12, 0.70, 0.90)],   # Arena: Flutlichtgrün / Türkis
	5: [Color(0.05, 0.70, 0.95), Color(1.00, 0.50, 0.12)],   # Zentrum: Cyan / Amber
	6: [Color(1.00, 0.64, 0.26), Color(0.95, 0.38, 0.28)],   # Wohnen: warmes Lampenlicht / Koralle
	7: [Color(1.00, 0.74, 0.20), Color(0.95, 0.45, 0.10)],   # Tempel: Gold / Safran
	8: [Color(0.08, 0.72, 0.95), Color(0.30, 0.42, 1.00)],   # Finanz: kaltes Cyan / Kobalt
	9: [Color(0.42, 0.60, 1.00), Color(0.22, 0.70, 0.92)],   # Regierung: kühles Blauweiß / Eisblau
}


## Die zwei Lichtfarben des Viertels an pos, je Ort gewürfelt welche zuerst (ohne Zug aus einem Stadt-RNG). Leer = alte Farben
## behalten (Schalter aus, Viertel ohne Stil).
static func light_tones(pos: Vector3) -> Array:
	if not Config.UNDERGROUND_DISTRICT_COLORS:
		return []
	var tones: Array = LIGHT_TONES.get(int(profile_at(pos).get("style", 0)), [])
	if tones.is_empty():
		return []
	if hash(Vector2i(roundi(pos.x), roundi(pos.z))) % 2 == 1:
		return [tones[1], tones[0]]
	return [tones[0], tones[1]]


## Neon-Faktor an einer Weltstelle (1 = unverändert)
static func neon_at(pos: Vector3) -> float:
	return float(profile_at(pos)["neon"])


static func note(district: String) -> String:
	return String(NOTES.get(district, ""))


## Karte bauen und als Shader-Globals veröffentlichen. Aufruf am Ende jedes Stadtbaus (city_builder.build), wenn die
## Stadtteile feststehen (Editor-Überschreibungen, freie Karte). half_blocks = Config.half_blocks().
static func publish(half_blocks: int) -> void:
	var margin := 2
	# Rasterstadt: ein Texel je 66-m-Block. Freie Karte: ein Texel je 11-m-Zelle der Viertelkarte (district_map.gd).
	var freeform := Districts.freeform
	var n := FREEFORM_SIZE if freeform else (half_blocks + margin) * 2 + 1   # Texel je Kante
	var cell := FREEFORM_CELL if freeform else Config.BLOCK_SPACING
	var origin := -FREEFORM_HALF if freeform else -(float(half_blocks + margin) + 0.5) * cell   # linke Kante (Weltmeter, x und z gleich)
	var img_a := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var img_b := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var img_c := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)   # R = Stil-Nummer * 16 (siehe grime.gdshaderinc)
	for j in n:
		for i in n:
			var key: String
			if freeform:
				key = Districts.at_position(Vector3(origin + (float(i) + 0.5) * cell, 0.0, origin + (float(j) + 0.5) * cell))
			else:
				key = Districts.of_block(i - (half_blocks + margin), j - (half_blocks + margin))
			var p: Dictionary = profile(key)
			img_a.set_pixel(i, j, Color(_byte(p["decay"]), _byte(p["rust"]), _byte(p["moss"]), _byte(p["soot"])))
			img_b.set_pixel(i, j, Color(_byte(p["graffiti"]), _byte(p["litter"]), _byte(p["boards"]), _byte(p["cracks"])))
			img_c.set_pixel(i, j, Color(float(int(p.get("style", 0)) * 16) / 255.0, _byte(p["windows"]), _byte(p["roads"]), 0.0))
	var tex_a := ImageTexture.create_from_image(img_a)
	var tex_b := ImageTexture.create_from_image(img_b)
	var tex_c := ImageTexture.create_from_image(img_c)
	# erst die Globals auf die neuen Texturen umstellen, dann die alten freigeben (sonst zeigt der Global kurz auf eine tote RID)
	RenderingServer.global_shader_parameter_set("sw2_district_a", tex_a)
	RenderingServer.global_shader_parameter_set("sw2_district_b", tex_b)
	RenderingServer.global_shader_parameter_set("sw2_district_c", tex_c)
	var extent := float(n) * cell
	RenderingServer.global_shader_parameter_set("sw2_district_grid", Vector4(origin, origin, extent, extent))
	_tex_a = tex_a
	_tex_b = tex_b
	_tex_c = tex_c


## Wert 0..2 -> Byte-Anteil 0..1 (128 = 1,0)
static func _byte(value: float) -> float:
	return clampf(value / 2.0, 0.0, 1.0)


## Karte freigeben (Szenenwechsel): die Texturen halten sonst GPU-Speicher über das Ende des Spiels hinaus
static func release() -> void:
	if _tex_a == null and _tex_b == null and _tex_c == null:
		return
	# Globals zuerst auf die neutrale Vorgabe zurueck, damit nie eine freigegebene Textur referenziert wird
	var neutral: Texture2D = load(NEUTRAL_TEXTURE)
	RenderingServer.global_shader_parameter_set("sw2_district_a", neutral)
	RenderingServer.global_shader_parameter_set("sw2_district_b", neutral)
	RenderingServer.global_shader_parameter_set("sw2_district_c", load(NEUTRAL_STYLE_TEXTURE) as Texture2D)
	RenderingServer.global_shader_parameter_set("sw2_district_grid", Vector4(0.0, 0.0, 1.0, 1.0))
	_tex_a = null
	_tex_b = null
	_tex_c = null
