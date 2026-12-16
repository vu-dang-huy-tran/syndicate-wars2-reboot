extends RefCounted
## swars_object_physics.gd – WAS EIN ORIGINAL-OBJEKT PHYSIKALISCH IST (Bibliothek swars_objects.gd, 1.444 Formen).
##
## Eine Tabelle statt Handarbeit: Aus Kategorie, Name, Maßen, Materialien (catalog.json) und dem Laufflächen-
## Anteil des Originals (physics_hints.json) folgt für JEDE id deterministisch
##   physics  static | walkable (eigene Wege obendrauf und darunter) | deck (exakte Lauffläche ohne eigene Wege:
##            Gleise – im Original nicht begehbar) | loose (Starrkörper, wird herumgeschoben)
##   body     Körperart für SwarsObjects.instantiate: boxes | mesh | deck | loose
##   smash    wie es kaputtgeht: collapse | ruin | shatter | explode | topple | break (| none = unzerstörbar)
##   route    wer es zerstört: struct (destruction.gd, große Formen) | prop (props.gd, kleines Zeug, auch von
##            Autos umgefahren und vom Graviton verbogen) | loose (props.gd, lose Körper) | none
##   kind     Sorte in props.gd (nur prop/loose): swo_fence, swo_barrier, swo_post, swo_lamp, swo_box, swo_marker,
##            swo_crate, swo_crate_wood, swo_scrap
##   glass    fast nur Glas (geht beim Zerspringen ganz raus); screen: hat Bildschirmflächen (Billboards)
##   sub      welche Regel gegriffen hat (Kurzwort, z. B. "tank", "track", "mast", "small", "big_sign") – für
##            destruction.gd und die Anzeige im Editor
## Geprüfte Zählung (Python-Spiegel dieser Regeln, aktueller Katalog): physics static 1098, deck 160, walkable 152,
## loose 34; route struct 1241, prop 169, loose 34.
##
## resolve() legt die Vorgaben der Mission darüber (city.objects[i].physics / .indestructible, siehe
## mission_data.gd) und rechnet Maßstab, Lebenspunkte und Explosion. Die Texte (Labels) sind Englisch, weil der
## Editor sie zeigt (english-only-ui).
##
## Keine Zyklen: dieses Skript lädt nur swars_objects.gd (das nur config.gd und die Shader).

const SwarsObjects = preload("res://scripts/world/swars_objects.gd")

const PHYSICS_MODES := ["auto", "loose", "static", "walkable"]
const PHYSICS_LABELS := {"auto": "AUTO", "loose": "LOOSE", "static": "STATIC", "walkable": "WALKABLE"}
const SMASH_LABELS := {"collapse": "COLLAPSES", "ruin": "BURNS OUT", "shatter": "SHATTERS", "explode": "EXPLODES",
	"topple": "TOPPLES", "break": "BREAKS", "none": "INDESTRUCTIBLE"}

## Regelwerte (Meter). mf = größere Seite der Grundfläche, h = Höhe.
const AUTO_LOOSE_FOOT := 2.0      # "prop" bis zu dieser Grundfläche ...
const AUTO_LOOSE_HEIGHT := 2.3    # ... und Höhe ist ein loser Körper (Kiste)
const DEBRIS_LOOSE_FOOT := 2.6    # "debris" bis hierher: loser Schrott
const SMALL_FOOT := 2.6           # kleine "structure" (Poller, Pfosten) -> Prop, kippt um
const SMALL_HEIGHT := 3.0
const WALL_LOW_HEIGHT := 2.6      # niedrige, kurze Mauer -> Absperrung (Prop)
const WALL_LOW_FOOT := 6.5
const BIG_SIGN_AREA := 80.0       # Schild/Billboard mit x·z darüber UND höher als BIG_SIGN_HEIGHT = Bauwerk
const BIG_SIGN_HEIGHT := 8.0
const GLASSY := 0.35              # Anteil glass + screen: zerspringt statt einzustürzen
const GLASS_ONLY := 0.9           # Anteil glass: nur Glas (fällt beim Zerspringen ganz raus)
const WALK_SHARE := 0.3           # Original-Lauffläche / Grundfläche: ab hier ist eine "structure" begehbar
const PROP_FOOT_MAX := 20.0       # darüber ist ein "prop" eine Bodenmarkierung (Marker), kein Kasten
const LOOSE_MAX := 3.0            # größer (skaliert) wird nichts lose – Jolt und die Figuren danken
const ELEVATED := 1.0             # Unterkante so weit über dem Boden (ohne Träger) = hängt in der Luft, fällt
const SCALE_MIN := 0.05
const SCALE_MAX := 20.0
const WALK_NAMES := "ramp|stair|deck|platform|walkway|step"
const TANK_NAMES := "tank|drum|silo|barrel|canister"
## Lebenspunkte der losen Sorten (wie props.gd KINDS) und der Unzerstörbaren
const LOOSE_HEALTH := {"swo_crate": 30.0, "swo_crate_wood": 25.0, "swo_scrap": 30.0}
const INDESTRUCTIBLE_HEALTH := 1e9

static var _walk_re: RegEx = null
static var _tank_re: RegEx = null


# ==============================================================================
#  KLASSE
# ==============================================================================

## Automatische Klasse eines Katalog-Eintrags (SwarsObjects.entry(id)). Total und deterministisch: erste
## passende Regel gewinnt (Tabelle im Entwurf, Abschnitt 4). Ohne physics_hints.json ist walk_share 0, dann gelten
## für "structure" nur die Namensregeln.
static func classify(entry: Dictionary) -> Dictionary:
	if _walk_re == null:
		_walk_re = RegEx.create_from_string(WALK_NAMES)
		_tank_re = RegEx.create_from_string(TANK_NAMES)
	var cat := String(entry.get("category", ""))
	var name := String(entry.get("name_en", "")).to_lower()
	# Regeln auf den ORIGINALMASSEN (die Schwellen oben sind daran gemessen): Der Spielmaßstab (SwarsObjects.GAME_SCALE) macht aus
	# einer losen Kiste keine feste und aus einem Pfosten keinen Bau – er macht sie nur größer.
	var size := _size(entry) / maxf(float(entry.get("game_scale", 1.0)), 0.01)
	var mf := maxf(size.x, size.z)
	var h := size.y
	var mats: Dictionary = entry.get("materials", {}) if entry.get("materials") is Dictionary else {}
	var glass_share := float(mats.get("glass", 0.0))
	var glassy := glass_share + float(mats.get("screen", 0.0)) >= GLASSY
	var classes: Array = entry.get("classes", []) if entry.get("classes") is Array else []
	# [physics, body, smash, route, kind, sub]
	var r: Array
	match cat:
		"vehicle":
			r = ["static", "boxes", "explode", "struct", "", "vehicle"]
		"weapon mount":
			r = ["static", "mesh", "explode", "struct", "", "weapon"]
		"industrial":
			if _tank_re.search(name) != null:
				r = ["static", "boxes", "explode", "struct", "", "tank"]
			else:
				r = ["static", "boxes", "collapse", "struct", "", "plant"]
		"bridge", "road piece", "train station":
			r = ["walkable", "deck", "collapse", "struct", "", "bridge"]
		"train track":
			if name.contains("mast") and not name.contains("piece"):
				r = ["static", "boxes", "collapse", "struct", "", "mast"]
			else:
				# Gleise: exakte Lauffläche (man steht darauf, fällt nicht durch), aber keine eigenen Wege – im
				# Original waren sie nicht begehbar
				r = ["deck", "deck", "collapse", "struct", "", "track"]
		"structure":
			if SwarsObjects.walk_share(String(entry.get("id", ""))) >= WALK_SHARE or _walk_re.search(name) != null:
				r = ["walkable", "deck", "collapse", "struct", "", "walk"]
			elif mf <= SMALL_FOOT and h <= SMALL_HEIGHT:
				r = ["static", "boxes", "topple", "prop", "swo_post", "small"]
			else:
				r = ["static", "boxes", "collapse", "struct", "", "structure"]
		"shuttle tube":
			if name.contains("ring"):
				r = ["static", "boxes", "collapse", "struct", "", "ring"]
			else:
				r = ["static", "mesh", "shatter", "struct", "", "tube"]
		"billboard", "sign":
			if size.x * size.z > BIG_SIGN_AREA and h > BIG_SIGN_HEIGHT:
				r = ["static", "boxes", "collapse", "struct", "", "big_sign"]
			else:
				r = ["static", "mesh", "shatter", "struct", "", "sign"]
		"prop":
			if mf > PROP_FOOT_MAX:
				r = ["static", "boxes", "break", "prop", "swo_marker", "marker"]
			elif mf <= AUTO_LOOSE_FOOT and h <= AUTO_LOOSE_HEIGHT:
				var wood := float(mats.get("wood", 0.0)) >= 0.3
				r = ["loose", "loose", "break", "loose", "swo_crate_wood" if wood else "swo_crate", "crate"]
			else:
				r = ["static", "boxes", "break", "prop", "swo_box", "box"]
		"street furniture":
			r = ["static", "boxes", "topple", "prop", "swo_lamp", "furniture"]
		"fence":
			if glassy:
				r = ["static", "mesh", "shatter", "struct", "", "glass_fence"]
			else:
				r = ["static", "mesh", "topple", "prop", "swo_fence", "fence"]
		"wall":
			if glassy:
				r = ["static", "boxes", "shatter", "struct", "", "glass_wall"]
			elif h <= WALL_LOW_HEIGHT and mf <= WALL_LOW_FOOT:
				r = ["static", "boxes", "topple", "prop", "swo_barrier", "low_wall"]
			else:
				r = ["static", "boxes", "collapse", "struct", "", "wall"]
		"debris":
			if mf <= DEBRIS_LOOSE_FOOT and h <= AUTO_LOOSE_HEIGHT:
				r = ["loose", "loose", "break", "loose", "swo_scrap", "scrap"]
			else:
				r = ["static", "boxes", "collapse", "struct", "", "debris"]
		"rotor":
			r = ["static", "mesh", "collapse", "struct", "", "rotor"]
		"dome":
			if glassy:
				r = ["static", "boxes", "shatter", "struct", "", "glass_dome"]
			else:
				r = ["static", "boxes", "collapse", "struct", "", "dome"]
		"ruin", "monument":
			r = ["static", "boxes", "ruin", "struct", "", "ruin"]
		"gate":
			r = ["static", "mesh", "collapse", "struct", "", "gate"]
		_:
			# building, tower, statue, sculpture, … – alles Übrige stürzt ein
			r = ["static", "boxes", "collapse", "struct", "", "building"]
	return {"physics": r[0], "body": r[1], "smash": r[2], "route": r[3], "kind": r[4],
		"glass": glass_share >= GLASS_ONLY, "screen": classes.has("screen"), "sub": r[5]}


## Klasse einer AUFSTELLUNG: classify + Vorgaben der Mission (obj = city.objects[i]: physics, indestructible,
## scale) + Maße, Farbe, Lebenspunkte, Explosion, "hängt in der Luft". placement = {bottom, ground, on} (Welt-y
## der Unterkante, Boden darunter, Träger-id oder ""); leer = am Boden.
## Zusätzlich zu den Feldern von classify: size (skaliert), colour, health, explode (Radius, Schaden; ZERO wenn
## nicht explosiv), elevated, warning (Englisch, leer wenn die Vorgabe galt), auto (Klasse ohne Vorgabe, Englisch)
## sowie scale, mode (angewandte Vorgabe) und indestructible.
static func resolve(entry: Dictionary, obj: Dictionary, placement := {}) -> Dictionary:
	var auto := classify(entry)
	var spec := auto.duplicate()
	var scale := clampf(float(obj.get("scale", 1.0)), SCALE_MIN, SCALE_MAX)
	var size := _size(entry) * scale
	var mode := String(obj.get("physics", "auto"))
	if not PHYSICS_MODES.has(mode):
		mode = "auto"
	var warning := ""
	# gemessen ohne den Spielmaßstab (SwarsObjects.GAME_SCALE): Was im Original lose war, bleibt lose; hochskaliert per Mission nicht
	var plain := size / maxf(float(entry.get("game_scale", 1.0)), 0.01)
	var fits_loose := maxf(plain.x, plain.z) <= LOOSE_MAX and plain.y <= LOOSE_MAX
	match mode:
		"static":
			if spec["physics"] == "walkable" or spec["physics"] == "deck":
				# Katalog-Quader als fester Block (gebacken, Inselschutz obendrauf)
				_assign(spec, "static", "boxes", "collapse", "struct", "")
			elif spec["physics"] == "loose":
				_assign(spec, "static", "boxes", "break", "prop", "swo_box")
		"loose":
			if fits_loose:
				var kind := String(spec["kind"])
				if not LOOSE_HEALTH.has(kind):
					kind = "swo_crate"
				_assign(spec, "loose", "loose", "break", "loose", kind)
			else:
				warning = "TOO BIG TO BE LOOSE - AUTO USED"
		"walkable":
			# explosiv bleibt explosiv (Tankbrücke), alles andere stürzt ein
			_assign(spec, "walkable", "deck", "explode" if spec["smash"] == "explode" else "collapse", "struct", "")
	if spec["physics"] == "loose" and not fits_loose:
		# hochskalierte Kiste: als Prop fest aufstellen (ein 4-m-Starrkörper schiebt Figuren und Autos herum)
		_assign(spec, "static", "boxes", "break", "prop", "swo_box")
		if warning == "":
			warning = "SCALED TOO BIG TO BE LOOSE - STATIC USED"
	var indestructible := bool(obj.get("indestructible", false))
	if indestructible:
		spec["smash"] = "none"
		if spec["route"] != "loose":
			spec["route"] = "none"   # weder destruction.gd noch props.gd melden es an
	var smash := String(spec["smash"])
	var health: float
	if spec["route"] == "loose":
		health = INDESTRUCTIBLE_HEALTH if indestructible else float(LOOSE_HEALTH.get(String(spec["kind"]), 30.0))
	else:
		health = health_for(smash, size)
	var bottom := float(placement.get("bottom", 0.0))
	var ground := float(placement.get("ground", 0.0))
	var colour := Color(0.5, 0.5, 0.5)
	var c: Variant = entry.get("colour")
	if c is Array and (c as Array).size() >= 3:
		colour = Color(float(c[0]) / 255.0, float(c[1]) / 255.0, float(c[2]) / 255.0)
	spec["size"] = size
	spec["colour"] = colour
	spec["health"] = health
	spec["explode"] = explode_for(size) if smash == "explode" else Vector2.ZERO
	spec["elevated"] = String(placement.get("on", "")) == "" and bottom - ground > ELEVATED
	spec["warning"] = warning
	spec["auto"] = "%s, %s" % [physics_label(auto), smash_label(auto)]
	spec["scale"] = scale
	spec["mode"] = mode
	spec["indestructible"] = indestructible
	return spec


## Lebenspunkte nach Zerstörbild und (skalierter) Größe. V = x·y·z; Zäune ohne Dicke rechnen mit z >= 0,2.
static func health_for(smash: String, size: Vector3) -> float:
	var v := size.x * size.y * size.z
	match smash:
		"collapse":
			return clampf(120.0 + 0.35 * v, 240.0, 1800.0)
		"ruin":
			return clampf(120.0 + 0.35 * v, 240.0, 1800.0) * 1.5
		"topple", "break":
			return clampf(40.0 + 6.0 * size.x * size.y * maxf(size.z, 0.2), 40.0, 400.0)
		"shatter":
			return clampf(60.0 + 3.0 * v, 60.0, 600.0)
		"explode":
			return clampf(100.0 + v, 120.0, 400.0)
		"none":
			return INDESTRUCTIBLE_HEALTH
	return clampf(120.0 + 0.35 * v, 240.0, 1800.0)


## Explosion eines explosiven Objekts: (Radius m, Schaden). Zum Vergleich eine Rakete: 4,5 / 110.
static func explode_for(size: Vector3) -> Vector2:
	var v := size.x * size.y * size.z
	return Vector2(clampf(0.6 * maxf(size.x, size.z), 3.5, 7.0), clampf(60.0 + 0.5 * v, 70.0, 130.0))


# ==============================================================================
#  TEXTE (Editor, Englisch)
# ==============================================================================

## Was es physikalisch ist: WALKABLE | TRACK | LOOSE | STATIC
static func physics_label(spec: Dictionary) -> String:
	match String(spec.get("physics", "static")):
		"walkable":
			return "WALKABLE"
		"deck":
			return "TRACK"
		"loose":
			return "LOOSE"
	return "STATIC"


## Wie es kaputtgeht (SMASH_LABELS); hängt es in der Luft, fällt es danach herunter.
static func smash_label(spec: Dictionary) -> String:
	var smash := String(spec.get("smash", "collapse"))
	var text := String(SMASH_LABELS.get(smash, "COLLAPSES"))
	if bool(spec.get("elevated", false)) and smash in ["collapse", "shatter", "explode"]:
		return "FALLS DOWN" if smash == "collapse" else text + ", FALLS DOWN"
	return text


## Was Figuren damit tun können.
static func paths_label(spec: Dictionary) -> String:
	match String(spec.get("physics", "static")):
		"walkable":
			return "WALK ON TOP AND UNDERNEATH"
		"deck":
			return "SOLID TOP, NO PATHS ON IT"
		"loose":
			return "PUSHED AROUND"
	if bool(spec.get("elevated", false)):
		return "WALK UNDERNEATH"
	return "WALK AROUND"


## Kurzmarken für die Bibliotheksliste im Editor: WALK, TRACK, LOOSE, BREAKS (kleines Zeug: kippt/zerbricht),
## GLASS (zerspringt), EXPLODES, RUIN (brennt aus und bleibt stehen).
static func badges(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var entry := SwarsObjects.entry(id)
	if entry.is_empty():
		return out
	var spec := classify(entry)
	match String(spec["physics"]):
		"walkable":
			out.append("WALK")
		"deck":
			out.append("TRACK")
		"loose":
			out.append("LOOSE")
	if spec["route"] == "prop" or spec["route"] == "loose":
		out.append("BREAKS")
	if spec["smash"] == "shatter" or bool(spec["glass"]):
		out.append("GLASS")
	if spec["smash"] == "explode":
		out.append("EXPLODES")
	if spec["smash"] == "ruin":
		out.append("RUIN")
	return out


## Wie viele Objekte der Mission eigene Wege bekommen (physics walkable, auch unzerstörbare). Mehr als
## Config.NAV_OBJECT_SLOTS (28) teilen sich ein Bit, das nie abgeschaltet wird – der Editor soll davor warnen.
static func walkable_count(objects: Array) -> int:
	var n := 0
	for o: Variant in objects:
		if not (o is Dictionary):
			continue
		var obj: Dictionary = o
		var entry := SwarsObjects.entry(String(obj.get("asset", "")))
		if entry.is_empty():
			continue
		if String(resolve(entry, obj)["physics"]) == "walkable":
			n += 1
	return n


# ==============================================================================
#  INTERN
# ==============================================================================

static func _size(entry: Dictionary) -> Vector3:
	var s: Variant = entry.get("size")
	if s is Array and (s as Array).size() >= 3:
		return Vector3(float(s[0]), float(s[1]), float(s[2]))
	return Vector3.ZERO


static func _assign(spec: Dictionary, physics: String, body: String, smash: String, route: String,
		kind: String) -> void:
	spec["physics"] = physics
	spec["body"] = body
	spec["smash"] = smash
	spec["route"] = route
	spec["kind"] = kind
