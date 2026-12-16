extends RefCounted
## code_screen.gd – PROGRAMMCODE AUF DEN BILDSCHIRMEN DES CYBER LABS (Nutzer 2026-10-13: „Man sieht Bildschirme im Labor mit
## Programm Code. Was scrollt“). Die Schirme zeigen einen Editor: Zeilennummern, eingerückte Funktionen mit farbigen
## Schlüsselwörtern, Kommentare, Zeichenketten, eine Zeile, die gerade getippt wird, blinkender Cursor, Haltepunkte, ab und zu
## ein Übersetzungskasten mit Fortschrittsbalken – und das Ganze läuft langsam nach oben. Alles steht in
## shaders/lab_code_screen.gdshader (Aufbau, Leuchtbudget, Filterung siehe dort).
##
## EIN gemeinsames ShaderMaterial für alle Laborschirme der Stadt. Was jeden Schirm zu einem anderen macht (Farbschema grün /
## cyan / bernstein, Tempo, Text, Übersetzungsfenster), steckt in EINEM Instanz-Parameter screen_seed, den apply() beim Bau aus
## der Lage rechnet – aus dem Seed der Etage (nur gelesen) und der Stelle des Schirms. Kein rng-Wurf: Die Einrichtung jeder Etage
## bleibt Zeile für Zeile dieselbe. Der Würfel hängt am Bau, nicht an der Weltposition: Schiebt eine Figur die Konsole ein Stück,
## springt der Text nicht um.
## Kosten: keine je Bild auf der CPU (kein _process, gescrollt wird im Shader über TIME), ein Instanz-Parameter je Schirm beim
## Bau. Welche Seite des Quaders das Bild trägt, entscheidet der Shader (dünnste Achse, negative Seite); flip dreht einen Schirm,
## dessen Vorderseite zur +Z-Seite seines Stücks zeigen soll, um 180°. Seit der Look-Prüfung (2026-10-13) zeigt auch die
## Rückseite den Code (Standardkamera sah sonst fast nur Rückseiten, siehe DOPPELSEITIG im Shader) – flip legt dann nur noch
## fest, welche Fläche als Vorderseite zählt.
## Schalter: Config.INTERIOR_SCREENS (wie alle Innenraum-Bildschirme). Aus = die Schirme behalten ihr altes Material.
## STROM (power_grid.gd, Nutzer 2026-10-13): Der Shader deklariert "instance uniform float powered" (Vertrag des Stromnetzes) –
## ohne Strom im Haus setzt das Netz ihn je Schirm auf 0 (Schrift aus) und danach wieder auf 1. Hier ist dafür nichts zu tun:
## Die Vorgabe im Shader ist 1, und ein Schirm, der im Dunkeln entsteht, dunkelt building_interiors._power_floor beim Zeigen ab.
## KEIN Vorladen von interior_kit.gd (interior_kit lädt diese Datei vor – ein Ring wäre ein Parse-Fehler).

const Config = preload("res://scripts/config.gd")
const SHADER := preload("res://shaders/lab_code_screen.gdshader")
const SEED_PARAM := &"screen_seed"
const POWERED_PARAM := &"powered"   # Strom im Haus (power_grid.gd setzt es, siehe Kopf)
## Größte Primzahl unter 2^16: Der Würfel bleibt im Shader eine exakt darstellbare Gleitkommazahl (1..65521).
const SEED_RANGE := 65521

## SCHWACH gehalten (2026-10-13, Stromnetz-Prüfung): Eine statische Variable mit dem Material selbst hielt es über das Ende hinaus
## fest – beim Beenden meldete Godot das Material und seinen Shader als Leck. Solange ein Schirm es trägt, lebt es; danach baut
## material() ein neues.
static var _material_ref: WeakRef = null


## Das gemeinsame Material (einmal je Lauf angelegt, solange Schirme es tragen).
static func material() -> ShaderMaterial:
	var held: Variant = _material_ref.get_ref() if _material_ref != null else null
	if held is ShaderMaterial:
		return held
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_material_ref = weakref(mat)
	return mat


## Schirm auf Programmcode umstellen. floor_seed = Seed des Etagenwürfels (wird nur gelesen), spot_at = Lage des Stellplatzes in
## der Etage; die Lage des Schirms im Stück kommt dazu, damit zwei Schirme eines Tresens verschiedenen Code zeigen.
static func apply(screen: MeshInstance3D, floor_seed: int, spot_at: Vector2, flip := false) -> void:
	if screen == null or not Config.INTERIOR_SCREENS:
		return
	var at := screen.position
	var key := hash([floor_seed, spot_at.x, spot_at.y, at.x, at.y, at.z])
	screen.material_override = material()
	screen.set_instance_shader_parameter(SEED_PARAM, float(1 + posmod(key, SEED_RANGE)))
	screen.set_instance_shader_parameter(POWERED_PARAM, 1.0)   # ausdrücklich an: das Netz stellt beim Wiedereinschalten genau das her
	if flip:
		screen.rotation.y += PI
