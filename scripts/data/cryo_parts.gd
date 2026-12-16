extends RefCounted
## cryo_parts.gd – DIE ORIGINALBILDER DES CRYO-TANKS (Cyber Lab) als Daten. Nutzerwunsch 2026-10-05: „hier sind die
## körper und anbauteile als bmp“ – Hologramm-Körper und Cyborg-Teile aus Syndicate Wars (swars_images_cryovat.zip),
## mit Palettenindex 0 als Durchsicht nach res://assets/ui/cryo/*.png gewandelt. cyber_lab.gd stapelt sie je Agent zu
## dem Körper, den das Original im Cryo-Tank zeigt. Reine Daten + Laden, keine Oberfläche.
##
## Gemessen PIXELGENAU am Original (Stapel gegen die Bildschirmfotos des Spiels geprüft):
##   Grundkörper 139x295: bgman (EuroCorp, Vorsilbe "m"), bgmanz (Kirche, "z") – alle Lagen unten in Pixeln darin.
##   CHEST  <p><c>b.png    93x197   (20..22, 0) je Vorsilbe und Stufe (CHEST_OFFSETS)
##   LEGS   <p><t>l<l>.png 93x197   (23, 98) – m1l1 passte auf (23, 97), ein Pixel ist im Stapel unsichtbar
##   ARMS   <p><t>a<a>.png 139x148  (0, 49) – mit durchsichtigem Fenster, durch das die Ebenen darunter scheinen
##   HEAD   <p><b>bb.png   47x50    (46, 0), nur z1bb (45, 0) – im Original der Schädel/„brain“-Chip
##   t = RANG des Schultergürtels/Beckens, der in Arm- und Beinbild mitgezeichnet ist = max(Brust-Stufe, 1). Rang 1 hat
##   nur Arm/Bein-Stufe 1–2; Stufe 3 nimmt dort das Bild von Rang 2 (sonst fehlte das Teil ganz).
##   Reihenfolge: Grundkörper → CHEST → LEGS → ARMS → HEAD. Stufe 0 = Ebene fehlt (der Hologramm-Körper scheint durch).
##   Herz und Augen haben im Original KEINE Bilder – das Labor zeigt sie als Leuchten an HEART / EYES.
##
## VIER TEILE SEIT 2026-10-12 (Nutzer: „Teile: Brust, Arm, Kopf, Beine“): Der Kopf (HEAD) nimmt die Schädel-Bilder des
## früheren BRAIN; das Herz leuchtet, sobald die BRUST eingebaut ist (es ist in ihr aufgegangen), die Augen, sobald der
## KOPF eingebaut ist. Trefferflächen und Beschriftungen kennen nur noch chest, arms, head, legs; "brain" wird als
## alter Name für den Kopf noch angenommen (part_path/part_offset), damit nichts Altes ins Leere greift.
##
## Die Bilder haben einen DECKENDEN Hintergrund (das Labor hinter dem Körper, identisch mit dem Grundkörper an derselben
## Stelle). „Das Teil selbst“ sind deshalb die Pixel, die vom Grundkörper abweichen – so findet der Shader des Labors
## Umriss und Fläche eines Teils, ohne eigene Masken.
##
## Geladen wird über texture_loader.gd: importiert, sonst roh aus der PNG – frisch kopierte Dateien hat der Editor
## womöglich noch nicht importiert.

const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")

const DIR := "res://assets/ui/cryo/"
const SIZE := Vector2i(139, 295)
const MAX_LEVEL := 3
## Bildteile über dem Grundkörper, in Zeichenreihenfolge (verifiziert – andere Reihenfolgen verdecken Schultern/Becken)
const LAYERS := ["chest", "legs", "arms", "head"]
const BASE_FILES := {"m": "bgman", "z": "bgmanz"}
const CHEST_OFFSETS := {
	"m": [Vector2i(20, 0), Vector2i(21, 0), Vector2i(22, 0)],
	"z": [Vector2i(21, 0), Vector2i(22, 0), Vector2i(22, 0)],
}
const LEGS_OFFSET := Vector2i(23, 98)
const ARMS_OFFSET := Vector2i(0, 49)
const HEAD_OFFSET := Vector2i(46, 0)
const HEAD_OFFSET_Z1 := Vector2i(45, 0)
## Teil, an dem das Herz-Leuchten hängt, und Teil, an dem die Augen glimmen
const HEART_PART := "chest"
const EYES_PART := "head"
## Das Armbild trägt Schultergürtel und Oberkörper mit; hervorgehoben werden sollen aber nur die Arme. Halbe Breite um
## die Bildmitte (x 69,5), die die Hervorhebung des Armbilds ausspart.
const ARMS_CENTER_GAP := 30.0

## Leuchtstellen ohne Bild und Anker der Beschriftungen, in Pixeln des Grundkörpers (gemessen am vollen Stapel
## m3/3/3/3; der Hologramm-Kopf von bgman liegt fast deckungsgleich mit dem Schädel)
const HEART := Vector2(79.0, 74.0)       # links in der Brust des Agenten = vom Betrachter aus rechts
const EYES := [Vector2(64.5, 28.0), Vector2(76.0, 28.0)]
## Führungslinien enden hier: Kopf rechts oben am Schädel (seine Beschriftung steht rechts), Brust links, Arme rechts,
## Beine links – je Seite zwei, damit die Beschriftungen nicht übereinanderstehen
const ANCHORS := {
	"head": Vector2(77.0, 13.0), "chest": Vector2(52.0, 88.0), "arms": Vector2(126.0, 166.0),
	"legs": Vector2(52.0, 232.0),
}
## Trefferflächen für Maus/Klick, erste passende gewinnt. Herz (72..87, 67..82) liegt in der Brust, die Augen (59..82,
## 23..33) im Schädel – beide gehören seit 2026-10-12 zu ihrem Teil und brauchen keine eigene Fläche mehr.
const HIT := [
	["head", Rect2(56.0, 4.0, 30.0, 40.0)],
	["arms", Rect2(2.0, 52.0, 36.0, 128.0)],
	["arms", Rect2(101.0, 52.0, 36.0, 128.0)],
	["legs", Rect2(34.0, 125.0, 72.0, 168.0)],
	["chest", Rect2(38.0, 44.0, 63.0, 81.0)],
]


## Bildsatz der Spielerseite: die Kirche hat ihren eigenen Körper (bgmanz, z-Teile), alle anderen den EuroCorp-Satz
static func prefix(faction_key: String) -> String:
	return "z" if PlayerFaction.sanitize(faction_key) == PlayerFaction.CHURCH else "m"


static func _p(p: String) -> String:
	return p if BASE_FILES.has(p) else "m"


## Stufe eines Teils aus {Teil: Stufe}, auf 0..3 begrenzt. Ein noch nicht umgestelltes Dictionary (sechs Teile) zählt
## für den Kopf brain/eyes, für die Brust heart mit (wie Shop.migrate_mods).
static func level_of(part: String, levels: Dictionary) -> int:
	var n := _level_value(levels.get(part, 0))
	match part:
		"head":
			n = maxi(n, maxi(_level_value(levels.get("brain", 0)), _level_value(levels.get("eyes", 0))))
		"chest":
			n = maxi(n, _level_value(levels.get("heart", 0)))
	return n


static func _level_value(value: Variant) -> int:
	if value is int or value is float:
		return clampi(int(value), 0, MAX_LEVEL)
	return 0


## Rang des Schultergürtels/Beckens in Arm- und Beinbild: folgt der Brust, mindestens 1
static func tier(chest_level: int) -> int:
	return clampi(chest_level, 1, MAX_LEVEL)


static func base_path(p: String) -> String:
	return DIR + str(BASE_FILES[_p(p)]) + ".png"


## Datei eines Teils auf einer Stufe ("" = Stufe 0 bzw. kein Bildteil). chest_level bestimmt den Rang von Armen/Beinen.
static func part_path(p: String, part: String, level: int, chest_level: int) -> String:
	p = _p(p)
	level = clampi(level, 0, MAX_LEVEL)
	if level <= 0:
		return ""
	match part:
		"chest":
			return DIR + "%s%db.png" % [p, level]
		"head", "brain":
			return DIR + "%s%dbb.png" % [p, level]
		"legs", "arms":
			var t := tier(chest_level)
			if t == 1 and level >= 3:
				t = 2   # Rang 1 kennt nur Stufe 1–2
			return DIR + "%s%d%s%d.png" % [p, t, "l" if part == "legs" else "a", level]
	return ""


## Lage eines Teils im Grundkörper (Pixel, linke obere Ecke)
static func part_offset(p: String, part: String, level: int) -> Vector2i:
	p = _p(p)
	match part:
		"chest":
			var offsets: Array = CHEST_OFFSETS[p]
			return offsets[clampi(level, 1, MAX_LEVEL) - 1]
		"legs":
			return LEGS_OFFSET
		"arms":
			return ARMS_OFFSET
		"head", "brain":
			return HEAD_OFFSET_Z1 if p == "z" and level == 1 else HEAD_OFFSET
	return Vector2i.ZERO


## Datei einer Ebene bei diesen Stufen ({Teil: Stufe}); "" = Ebene fehlt
static func layer_path(p: String, part: String, levels: Dictionary) -> String:
	return part_path(p, part, level_of(part, levels), level_of("chest", levels))


static func layer_offset(p: String, part: String, levels: Dictionary) -> Vector2i:
	return part_offset(p, part, level_of(part, levels))


## Der ganze Stapel von unten nach oben: [{layer, path, offset}] – Grundkörper zuerst ("base"), fehlende Teile fehlen
static func stack(p: String, levels: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"layer": "base", "path": base_path(p), "offset": Vector2i.ZERO}]
	for part: String in LAYERS:
		var path := layer_path(p, part, levels)
		if path != "":
			out.append({"layer": part, "path": path, "offset": layer_offset(p, part, levels)})
	return out


## Textur einer Datei (zwischengespeichert in texture_loader.gd); null bei "" oder wenn sie fehlt
static func texture(path: String) -> Texture2D:
	if path == "":
		return null
	return TextureLoader.load_texture(path)
