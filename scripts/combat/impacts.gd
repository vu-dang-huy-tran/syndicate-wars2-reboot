extends Node3D
## impacts.gd – EINSCHLÄGE VON KUGELN (Uzi, Minigun, Gewehr; Agenten wie NPC – alle über combat._bullet -> _bullet_impact).
## Nutzer 2026-10-07: „bei uzi und maschine gun ist der effekt wenn die kugel auf etwas trifft echt hässlich“.
##
## WAS VORHER HÄSSLICH WAR (Vorher-Bilder im Scratchpad shots_impact/before):
##   * Jeder Treffer – Asphalt, Wand, Auto, Laterne, Glas, auch Fehlschüsse mitten in der Luft – war Fx.sparks in der Farbe der
##     LEUCHTSPUR: 3–5-cm-Würfel mit Leuchtkraft 8, also fünffach über der Glow-Schwelle. Vom Würfel blieb nur der Bloom: eine
##     0,6–0,9 m große gelbe Kugel mit weißem Kern und waagerechtem Lichtstreifen; unter Minigun-Feuer eine Feuerwolke, am Auto
##     doppelt (combat._apply_hit legte noch einmal Funken dazu, Laternen und Strukturen ebenso).
##   * Funken ohne Form: Kugel-Streuung (die Hälfte flog in die Wand), keine Ausrichtung, kein Abkühlen, kein Ausblenden.
##   * Einschusslöcher als 26–38-cm-„Seifenblasen“: schwarzer Kern (auf nassem Asphalt unsichtbar) mit hellem Rand, den das
##     Mondlicht lila färbte; dauerhaft, ein Teppich aus Ringen nach jeder Salve.
##   * Je Treffer ein neuer GPUParticles3D-Knoten (bis 34 gleichzeitig bei der Minigun am Auto).
##
## WIE ES JETZT AUSSIEHT (je Material, siehe PROFILES):
##   STEIN   (Beton, Asphalt, Putz)  kurzer warmer Blitz, 4–6 schnelle Funkenstriche, die vom Einschlag WEG spritzen (Kegel um die
##                                   Abprallrichtung), abkühlen und verlöschen; ein sandgrauer Staubpuff und ein paar Krümel, die
##                                   über den Boden springen; ein kleines dunkles Loch mit weichem Schmauchrand (10–15 cm).
##   METALL  (Autos, Laternen, Masten) heller, weißgelber Blitz, 7–10 lange Funken und drei Querschläger-Funken, die im Bogen auf den
##                                   Boden fallen und dort abprallen; kein Staub, kein Loch.
##   GLAS    (Scheiben, Säulen, Holo) kalter cyanfarbener Blitz, Glasstaub, Splitterchen, die taumelnd funkeln (Riss/Bruch: destruction)
##   WASSER                           keine Funken: Tropfen springen hoch, dazu der Wellenring (combat._splash)
##   ERDE    (Rasen, offener Boden)   brauner Puff und Erdklümpchen, kein Loch
##   HOLZ    (Bänke, Kisten, Bäume)   schwacher Blitz und heller Holzstaub; die Späne wirft props selbst
##
## LEISTUNG: Alles läuft über ZWEI dauerhafte GPUParticles3D (Leuchten additiv, Materie deckend), die nie von selbst emittieren
## – jedes Teilchen kommt per emit_particle() mit Ort, Tempo, Farbe und Daten (shaders/impact_particles.gdshader). Kein Knoten je
## Treffer, kein neues Material, zwei Draw-Calls für alle Einschläge der Stadt. Ist ein Pool voll, verwirft der Server die
## überzähligen Teilchen – das Bild wird dünner, nie teurer. Dazu:
##   * ZUSAMMENLEGEN: Ein Treffer, der näher als MERGE_DISTANCE an einem höchstens MERGE_MS alten liegt (Minigun auf eine Stelle),
##     bekommt nur halb so viele Funken und keinen neuen Staub – der Puff des Vorgängers steht ja noch.
##   * BUDGET JE BILD: mehr als FRAME_BUDGET Einschläge im selben Bild (viele Schützen) und alles jenseits von FAR_DISTANCE von der
##     Kamera bekommen nur Blitz und ein paar Funken.
##   * LICHT: höchstens LIGHTS kleine Lichter (1,8 m, 70 ms) aus einem festen Pool, die nur umgesetzt werden – kein OmniLight je Schuss.
##   * LÖCHER: ein fester Pool aus HOLE_POOL Decals, die umgesetzt werden; jedes Loch blendet nach HOLE_LIFE_MS aus, Löcher dichter
##     als HOLE_MERGE an einem der letzten zwölf entstehen gar nicht erst.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const ScopeState = preload("res://scripts/camera/scope_state.gd")   # ZIELFERNROHR (2026-11-25): nur gelesen (bullet_hole)
const PROCESS_SHADER := preload("res://shaders/impact_particles.gdshader")
const GLOW_SHADER := preload("res://shaders/impact_glow.gdshader")
const MATTER_SHADER := preload("res://shaders/impact_matter.gdshader")

## Oberflächen (combat._bullet_impact bestimmt sie; STEIN am Boden wird hier zu ERDE, wenn dort Rasen oder Erde liegt)
const STONE := 0
const METAL := 1
const GLASS := 2
const WATER := 3
const DIRT := 4
const WOOD := 5

## Sorten der Teilchen (ganzzahliger Teil von CUSTOM.z, siehe impact_particles.gdshader)
const K_SPARK := 0
const K_FLASH := 1
const K_GLINT := 2
const K_DUST := 3
const K_CHIP := 4
const K_DROP := 5

## Pools. Gerechnet mit acht Miniguns, die gleichzeitig auf Metall feuern (je 16,7 Treffer/s, ~12 Leuchtteilchen à ~0,25 s): ~400.
const GLOW_POOL := 640
const MATTER_POOL := 480
## Lebensdauer des Knotens: Der Server legt Teilchen still, die 1,2 x so lange nichts Neues bekommen haben. Muss über der längsten
## Teilchenlebensdauer (0,9 s) liegen, sonst verschwänden fallende Krümel mitten im Flug.
const POOL_LIFETIME := 2.0
## Die Teilchen fliegen in Weltkoordinaten über die ganze Stadt: Die Sichtbarkeitsbox darf nie aussortieren.
const VISIBILITY := AABB(Vector3(-4096.0, -512.0, -4096.0), Vector3(8192.0, 2048.0, 8192.0))
const EMIT_FLAGS := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE \
	| GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM

const MERGE_DISTANCE := 0.45
const MERGE_MS := 90
const RECENT := 10            # so viele letzte Einschläge werden fürs Zusammenlegen gemerkt
const FRAME_BUDGET := 6
const FAR_DISTANCE := 80.0

const LIGHTS := 2
const LIGHT_RANGE := 1.8
const LIGHT_TIME := 0.07
## Wenig Glanz: Auf nassem Asphalt (Rauheit 0,03) machte ein Licht mit vollem Glanzanteil einen hellen Fleck in der Pfütze,
## der größer wirkte als der Einschlag selbst
const LIGHT_SPECULAR := 0.25

const HOLE_POOL := 160
const HOLE_LIFE_MS := 60000
const HOLE_FADE_MS := 3000
const HOLE_MERGE := 0.07
const HOLE_SIZE := Vector2(0.10, 0.15)
const HOLE_VARIANTS := 3
const HOLE_TEX := 48
## Kleine Decals blenden früher aus als Blut (Config.BLOOD_FADE 90 m): 12 cm sind auf 60 m kaum ein Bildpunkt
const HOLE_FADE_BEGIN := 60.0
const HOLE_FADE_LENGTH := 20.0
## Innenböden liegen auf Sichtebene 2 (wie marks.gd DECAL_LAYERS)
const DECAL_LAYERS := 1 | (1 << (Config.INTERIOR_VISUAL_LAYER - 1)) | (1 << (Config.UNDERGROUND_VISUAL_LAYER - 1))   # auch Keller (Untergrund-Ebene)

## Trefferbild je Oberfläche.
##   flash    [Größe m, Lebensdauer s, Farbe, Verstärkung] – Größe 0 = kein Blitz
##   sparks   Anzahl min/max, speed m/s, life s, tint (färbt die Abkühl-Rampe des Shaders), gain, reflect = Anteil der
##            Abprallrichtung gegenüber der Flächennormale, cone = Streuung (0 = Strahl, 1 = Halbkugel)
##   ricochet Querschläger-Funken: langsamer, langlebig, fallen im Bogen und springen am Boden ab
##   dust     Anzahl, Farbe (linear), Deckkraft, Größe min/max (Enddurchmesser), life, speed (entlang der Normale), up (Auftrieb)
##   chips    Anzahl, Farbe, Größe min/max, speed
##   glints   Anzahl, Farbe, Größe, speed, life
##   drops    Anzahl, Farbe, Deckkraft
##   light    [Energie, Farbe] – Energie 0 = kein Licht
const PROFILES := {
	# Werte nach dem ersten Testbild nachgezogen: Funken waren zu kurz und zu blass (kaum zu sehen), die Staubpuffs zu rund und
	# deckend (graue Wattekugeln), die hellen Krümel lagen wie rosa Konfetti auf dem Asphalt.
	STONE: {
		"flash": [0.2, 0.05, Color(1.0, 0.8, 0.55), 1.0],
		"sparks": Vector2i(4, 6), "speed": Vector2(4.5, 10.0), "life": Vector2(0.1, 0.22), "tint": Color(1.0, 0.9, 0.78),
		"gain": 1.0, "reflect": 0.55, "cone": 0.75, "ricochet": 0,
		"dust": 3, "dust_color": Color(0.36, 0.345, 0.33), "dust_alpha": 0.34, "dust_size": Vector2(0.26, 0.48),
		"dust_life": Vector2(0.4, 0.65), "dust_speed": Vector2(0.8, 2.0), "dust_up": 0.25,
		"chips": 2, "chip_color": Color(0.17, 0.165, 0.16), "chip_size": Vector2(0.022, 0.036), "chip_speed": Vector2(1.5, 3.2),
		"glints": 0, "drops": 0, "light": [0.8, Color(1.0, 0.7, 0.4)],
	},
	METAL: {
		"flash": [0.28, 0.06, Color(1.0, 0.9, 0.75), 1.1],
		"sparks": Vector2i(7, 10), "speed": Vector2(5.5, 12.0), "life": Vector2(0.16, 0.38), "tint": Color(1.0, 1.0, 1.0),
		"gain": 1.15, "reflect": 0.65, "cone": 0.7, "ricochet": 3,
		"dust": 0, "chips": 0, "glints": 0, "drops": 0, "light": [1.4, Color(1.0, 0.78, 0.5)],
	},
	# Glas: Die Schaufenster und LED-Fassaden leuchten selbst – ein schwacher Blitz und 2-cm-Splitter gingen dort im Testbild unter.
	# Darum größere, hellere Splitter und ein Hauch Glasstaub (auf dunklem Glas sichtbar, auf hellem stört er nicht).
	GLASS: {
		"flash": [0.3, 0.05, Color(0.65, 0.88, 1.0), 1.3],
		"sparks": Vector2i(0, 0), "ricochet": 0,
		"dust": 2, "dust_color": Color(0.62, 0.72, 0.78), "dust_alpha": 0.3, "dust_size": Vector2(0.18, 0.3),
		"dust_life": Vector2(0.25, 0.4), "dust_speed": Vector2(0.6, 1.4), "dust_up": 0.1,
		"chips": 0,
		"glints": 6, "glint_color": Color(0.7, 0.92, 1.0), "glint_size": Vector2(0.025, 0.045), "glint_speed": Vector2(1.2, 3.2),
		"glint_life": Vector2(0.45, 0.8), "glint_gain": 1.3, "drops": 0, "light": [0.6, Color(0.6, 0.85, 1.0)],
	},
	WATER: {
		"flash": [0.0, 0.0, Color.BLACK, 0.0],
		"sparks": Vector2i(0, 0), "ricochet": 0,
		"dust": 1, "dust_color": Color(0.6, 0.7, 0.8), "dust_alpha": 0.25, "dust_size": Vector2(0.3, 0.42),
		"dust_life": Vector2(0.3, 0.4), "dust_speed": Vector2(0.4, 0.8), "dust_up": 0.6,
		"chips": 0, "glints": 0, "drops": 7, "drop_color": Color(0.55, 0.66, 0.78), "drop_alpha": 0.75,
		"light": [0.0, Color.BLACK],
	},
	DIRT: {
		"flash": [0.0, 0.0, Color.BLACK, 0.0],
		"sparks": Vector2i(0, 0), "ricochet": 0,
		"dust": 3, "dust_color": Color(0.3, 0.22, 0.14), "dust_alpha": 0.5, "dust_size": Vector2(0.3, 0.55),
		"dust_life": Vector2(0.5, 0.8), "dust_speed": Vector2(0.6, 1.6), "dust_up": 0.8,
		"chips": 4, "chip_color": Color(0.12, 0.085, 0.055), "chip_size": Vector2(0.025, 0.045), "chip_speed": Vector2(2.0, 4.0),
		"glints": 0, "drops": 0, "light": [0.0, Color.BLACK],
	},
	WOOD: {
		"flash": [0.14, 0.04, Color(1.0, 0.75, 0.5), 0.6],
		"sparks": Vector2i(0, 0), "ricochet": 0,
		"dust": 2, "dust_color": Color(0.36, 0.27, 0.17), "dust_alpha": 0.38, "dust_size": Vector2(0.25, 0.42),
		"dust_life": Vector2(0.4, 0.6), "dust_speed": Vector2(0.5, 1.2), "dust_up": 0.2,
		"chips": 2, "chip_color": Color(0.42, 0.3, 0.17), "chip_size": Vector2(0.02, 0.035), "chip_speed": Vector2(1.5, 3.5),
		"glints": 0, "drops": 0, "light": [0.0, Color.BLACK],
	},
}

var _glow: GPUParticles3D
var _matter: GPUParticles3D
var _recent_pos: Array[Vector3] = []
var _recent_ms: Array[int] = []
var _recent_next := 0
var _frame := -1
var _frame_hits := 0
var _lights: Array[OmniLight3D] = []
var _light_left: Array[float] = []
var _light_peak: Array[float] = []
var _hole_tex: Array[Texture2D] = []
var _holes: Array[Decal] = []
var _hole_born: Array[int] = []
var _hole_queue: Array[int] = []   # sichtbare Löcher, älteste vorn
var _hole_free: Array[int] = []    # ausgeblendete Plätze im Pool


func _init() -> void:
	name = "Impacts"


## Shader beim Start übersetzen (sonst ruckelt der erste Schuss): je Sorte ein Teilchen 80 m unter der Stadt, und die
## Lochtexturen jetzt bauen statt beim ersten Treffer.
func prewarm() -> void:
	_ensure()
	var pos := Vector3(0.0, -80.0, 0.0)
	for kind in [K_SPARK, K_FLASH, K_GLINT]:
		_emit(_glow, kind, pos, Vector3.UP, 0.02, -200.0, 0.2, Color.WHITE, 1.0)
	for kind in [K_DUST, K_CHIP, K_DROP]:
		_emit(_matter, kind, pos, Vector3.UP, 0.02, -200.0, 0.2, Color.WHITE, 1.0)


## EIN EINSCHLAG. point = Treffpunkt, normal = Flächennormale (zeigt aus der Fläche), dir = Flugrichtung der Kugel, surface =
## STONE/METAL/GLASS/WATER/DIRT/WOOD. hole = Einschussloch setzen (nur feste Flächen: Wände, Boden – nie auf etwas, das sich
## bewegt oder zerfällt; das entscheidet combat).
func bullet(point: Vector3, normal: Vector3, dir: Vector3, surface: int, hole := false) -> void:
	_ensure()
	var d := dir.normalized() if dir.length_squared() > 0.000001 else Vector3.DOWN
	var n := normal.normalized() if normal.length_squared() > 0.0001 else -d
	if n.dot(d) > 0.05:
		n = -n   # Normale zeigt vom Schützen weg (Schuss von innen an eine Fläche): umdrehen, sonst spritzt alles in die Wand
	# Rasen und offene Erde sind „Stein“ aus Sicht der Physik – dort wirbelt Erde auf, und ein Loch gibt es nicht
	if surface == STONE and n.y > 0.7:
		var ground_kind := GroundSurface.kind_at(point.x, point.z)
		if ground_kind == GroundSurface.GRASS or ground_kind == GroundSurface.DIRT:
			surface = DIRT
			hole = false
	var p: Dictionary = PROFILES.get(surface, PROFILES[STONE])
	# Budget und Zusammenlegen
	var now := Time.get_ticks_msec()
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_frame_hits = 0
	_frame_hits += 1
	var full := _frame_hits <= FRAME_BUDGET
	if full and Fx.eye_position.is_finite() and Fx.eye_position.distance_squared_to(point) > FAR_DISTANCE * FAR_DISTANCE:
		full = false
	var merged := false
	for i in _recent_pos.size():
		if now - _recent_ms[i] < MERGE_MS and _recent_pos[i].distance_squared_to(point) < MERGE_DISTANCE * MERGE_DISTANCE:
			merged = true
			break
	_remember(point, now)
	var ground := point.y if (surface == WATER or n.y > 0.7) else _ground_under(point, n)
	var bounce := d.bounce(n)   # Abprallrichtung

	# BLITZ: eine flache Scheibe vor der Fläche, zwei bis drei Bilder lang
	var flash: Array = p["flash"]
	if float(flash[0]) > 0.0:
		_emit(_glow, K_FLASH, point + n * 0.05, Vector3.ZERO, float(flash[0]) * randf_range(0.85, 1.15), ground,
			float(flash[1]), flash[2], float(flash[3]))

	# FUNKEN: Kegel um eine Mischung aus Abprallrichtung und Normale. Sie starten schon ein Stück vom Einschlag entfernt, damit
	# sich ihre Köpfe im ersten Bild nicht zu einem hellen Klumpen addieren.
	var range_n: Vector2i = p["sparks"]
	var count := randi_range(range_n.x, range_n.y)
	if merged or not full:
		count = ceili(count * 0.5)
	if count > 0:
		var speed: Vector2 = p["speed"]
		var life: Vector2 = p["life"]
		for i in count:
			var v := _spray(n, bounce, float(p["reflect"]), float(p["cone"])) * randf_range(speed.x, speed.y)
			# so, als wären sie schon 4–12 ms geflogen: Ihre Köpfe liegen im ersten Bild auseinander
			var start := point + n * 0.025 + v * randf_range(0.004, 0.012)
			_emit(_glow, K_SPARK, start, v, randf_range(0.014, 0.02), ground, randf_range(life.x, life.y), p["tint"],
				float(p["gain"]))
	if full and not merged:
		for i in int(p["ricochet"]):
			var v := _spray(n, bounce, 0.4, 0.9) * randf_range(2.5, 5.0) + Vector3.UP * randf_range(0.5, 1.5)
			_emit(_glow, K_SPARK, point + n * 0.04 + v * 0.01, v, 0.016, ground, randf_range(0.5, 0.75), p["tint"],
				float(p["gain"]) * 0.9)

	# STAUB und KRÜMEL: nur beim ersten Treffer einer Stelle und in Kameranähe
	if full and not merged:
		var dust_count := int(p["dust"])
		if dust_count > 0:
			var size: Vector2 = p["dust_size"]
			var life: Vector2 = p["dust_life"]
			var speed: Vector2 = p["dust_speed"]
			for i in dust_count:
				var v := n * randf_range(speed.x, speed.y) + _rand_unit() * 0.35 + Vector3.UP * float(p["dust_up"])
				_emit(_matter, K_DUST, point + n * 0.06, v, randf_range(size.x, size.y), ground, randf_range(life.x, life.y),
					p["dust_color"], float(p["dust_alpha"]))
		var chip_count := int(p["chips"])
		if chip_count > 0:
			var size: Vector2 = p["chip_size"]
			var speed: Vector2 = p["chip_speed"]
			for i in chip_count:
				var v := _spray(n, bounce, 0.25, 0.9) * randf_range(speed.x, speed.y) + Vector3.UP * 1.0
				_emit(_matter, K_CHIP, point + n * 0.03, v, randf_range(size.x, size.y), ground, randf_range(0.5, 0.85),
					p["chip_color"], 1.0)

	# GLITZER (Glas)
	var glint_count := int(p["glints"])
	if merged or not full:
		glint_count = int(glint_count * 0.5)
	if glint_count > 0:
		var size: Vector2 = p["glint_size"]
		var speed: Vector2 = p["glint_speed"]
		var life: Vector2 = p["glint_life"]
		for i in glint_count:
			var v := _spray(n, bounce, 0.3, 0.8) * randf_range(speed.x, speed.y)
			_emit(_glow, K_GLINT, point + n * 0.03, v, randf_range(size.x, size.y), ground, randf_range(life.x, life.y),
				p["glint_color"], float(p.get("glint_gain", 1.0)))

	# TROPFEN (Wasser): steil nach oben, fallen zurück und verschwinden in der Fläche
	if full:
		for i in int(p["drops"]):
			var v := Vector3(randf_range(-0.7, 0.7), randf_range(2.0, 3.6), randf_range(-0.7, 0.7)) - d * 0.6
			_emit(_matter, K_DROP, point + Vector3.UP * 0.03, v, randf_range(0.022, 0.04), ground, 0.7, p["drop_color"],
				float(p["drop_alpha"]))

	# LICHT: kurzes Aufhellen der getroffenen Fläche aus dem festen Pool
	var light: Array = p["light"]
	if float(light[0]) > 0.0 and full and not merged:
		_flash_light(point + n * 0.25, light[1], float(light[0]))

	if hole and surface == STONE:
		bullet_hole(point, n)


## FUNKEN EINES DAUERSTRAHLS (2026-10-19, plasma_lances.gd: Glutfleck der Plasmalanze): nur ein paar Funkenstriche aus demselben
## Pool – kein Blitz, kein Staub, kein Licht, kein Loch, kein Zusammenlegen (der Strahl steht ja auf einer Stelle). tint färbt die
## Abkühl-Rampe wie PROFILES "tint"; normal zeigt aus der Fläche (bei einer Figur: zum Schützen zurück).
func sparks(point: Vector3, normal: Vector3, count: int, tint: Color, gain := 1.0, speed := Vector2(3.5, 8.0),
		life := Vector2(0.1, 0.22)) -> void:
	if count <= 0:
		return
	_ensure()
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var ground := point.y if n.y > 0.7 else _ground_under(point, n)
	for i in count:
		var v := _spray(n, n, 0.0, 0.8) * randf_range(speed.x, speed.y)
		_emit(_glow, K_SPARK, point + n * 0.03 + v * randf_range(0.004, 0.012), v, randf_range(0.014, 0.02), ground,
			randf_range(life.x, life.y), tint, gain)


## Einschussloch: kleiner dunkler Kern mit weichem Schmauchrand, aus dem festen Pool. Zu dicht an einem der letzten Löcher: nichts.
func bullet_hole(point: Vector3, normal: Vector3) -> void:
	_ensure()
	var first := maxi(0, _hole_queue.size() - 12)
	for k in range(first, _hole_queue.size()):
		if _holes[_hole_queue[k]].global_position.distance_squared_to(point) < HOLE_MERGE * HOLE_MERGE:
			return
	var slot := -1
	if not _hole_free.is_empty():
		slot = _hole_free.pop_back()
	elif _holes.size() < HOLE_POOL:
		slot = _holes.size()
		_holes.append(_new_hole())
		_hole_born.append(0)
	else:
		slot = _hole_queue.pop_front()   # Pool voll: das älteste Loch wandert hierher
	var decal := _holes[slot]
	# ZIELFERNROHR (2026-11-25), Vertrag §5.5: Im Visier sieht man das Loch am Ziel (70 m + Höhe) – Ausblendung erst ab 200 m.
	# Bei JEDER Wiederverwendung gesetzt, sonst behielte ein Platz den Visierwert; ohne Visier wie immer HOLE_FADE_BEGIN.
	decal.distance_fade_begin = 200.0 if ScopeState.world else HOLE_FADE_BEGIN
	var y := normal.normalized()
	var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	var z := x.cross(y).normalized()
	var basis := Basis(x, y, z) * Basis(Vector3.UP, randf() * TAU)
	var s := randf_range(HOLE_SIZE.x, HOLE_SIZE.y)
	decal.size = Vector3(s, 0.16, s)
	decal.texture_albedo = _hole_tex[randi() % _hole_tex.size()]
	decal.modulate = Color(1.0, 1.0, 1.0, randf_range(0.85, 1.0))
	decal.global_transform = Transform3D(basis, point + y * 0.02)
	decal.visible = true
	_hole_born[slot] = Time.get_ticks_msec()
	_hole_queue.append(slot)


func _process(delta: float) -> void:
	# Lichter abklingen lassen (quadratisch: ein Blitz, kein Glimmen)
	for i in _lights.size():
		if _light_left[i] <= 0.0:
			continue
		_light_left[i] -= delta
		if _light_left[i] <= 0.0:
			_lights[i].visible = false
		else:
			var k := _light_left[i] / LIGHT_TIME
			_lights[i].light_energy = _light_peak[i] * k * k
	# Alte Löcher ausblenden. Die Warteschlange ist nach Alter sortiert: Es wird nur der abgelaufene Anfang angefasst.
	if _hole_queue.is_empty():
		return
	var now := Time.get_ticks_msec()
	var done := 0
	for slot in _hole_queue:
		var age := now - _hole_born[slot]
		if age < HOLE_LIFE_MS:
			break
		var fade := float(age - HOLE_LIFE_MS) / float(HOLE_FADE_MS)
		if fade >= 1.0:
			_holes[slot].visible = false
			done += 1
		else:
			var c := _holes[slot].modulate
			_holes[slot].modulate = Color(c.r, c.g, c.b, minf(c.a, 1.0 - fade))
	for i in done:
		_hole_free.append(_hole_queue.pop_front())


# ==============================================================================
#  INTERN
# ==============================================================================

func _ensure() -> void:
	if _glow != null:
		return
	var process := ShaderMaterial.new()
	process.shader = PROCESS_SHADER
	_glow = _pool(GLOW_POOL, GLOW_SHADER, process, "ImpactGlow")
	_matter = _pool(MATTER_POOL, MATTER_SHADER, process, "ImpactMatter")
	# Durchscheinendes wird nach dem Mittelpunkt der Sichtbarkeitsbox sortiert – die liegt hier weit weg im Ursprung, der Staub
	# käme also VOR allem anderen Durchscheinenden dran und Regen/Rauch deckten ihn zu. Der Versatz holt ihn nach vorn.
	_matter.sorting_offset = 1500.0
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.top_level = true
		light.omni_range = LIGHT_RANGE
		light.shadow_enabled = false
		light.light_specular = LIGHT_SPECULAR
		light.light_volumetric_fog_energy = 0.0   # kein Nebelball um jeden Treffer
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_left.append(0.0)
		_light_peak.append(0.0)
	for v in HOLE_VARIANTS:
		_hole_tex.append(_hole_texture(4711 + v * 97))


func _pool(amount: int, draw_shader: Shader, process: ShaderMaterial, label: String) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = label
	particles.amount = amount
	particles.lifetime = POOL_LIFETIME
	particles.one_shot = false
	particles.explosiveness = 0.0
	particles.fixed_fps = 0          # jedes Bild: Funken leben nur 3–10 Bilder
	particles.interpolate = false
	particles.local_coords = false
	particles.emitting = false       # NIE von selbst – nur emit_particle
	particles.process_material = process
	var draw := ShaderMaterial.new()
	draw.shader = draw_shader
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = draw
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	particles.visibility_aabb = VISIBILITY
	particles.top_level = true
	add_child(particles)
	particles.global_transform = Transform3D.IDENTITY   # Welt = lokal: emit_particle-Orte gelten unverändert
	return particles


## Ein Teilchen in den Pool. Die Lage-Spalten tragen Daten (siehe impact_particles.gdshader): x = Tempo, y = (Größe, Boden, Zufall).
func _emit(pool: GPUParticles3D, kind: int, pos: Vector3, vel: Vector3, size: float, ground: float, life: float, color: Color,
		gain: float) -> void:
	var data := Transform3D(Basis(vel, Vector3(size, ground, randf()), Vector3.BACK), pos)
	pool.emit_particle(data, vel, Color(color.r, color.g, color.b, gain), Color(0.0, 0.0, float(kind) + randf() * 0.9, life),
		EMIT_FLAGS)


## Zufällige Richtung aus der Fläche heraus: Kegel um eine Mischung aus Abprall (bounce) und Normale. Was trotzdem in die Fläche
## zeigen würde, wird an ihr gespiegelt.
static func _spray(normal: Vector3, bounce: Vector3, reflect: float, cone: float) -> Vector3:
	var base := (bounce * reflect + normal * (1.0 - reflect)).normalized()
	var v := (base + _rand_unit() * cone).normalized()
	var into := v.dot(normal)
	if into < 0.08:
		v = (v - normal * (into - 0.08) * 2.0).normalized()
	return v


static func _rand_unit() -> Vector3:
	var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	while v.length_squared() > 1.0 or v.length_squared() < 0.0001:
		v = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return v.normalized()


## Bodenhöhe unter einem Einschlag an einer Wand oder einem Auto: dort springen Funken und Krümel ab. Ein Strahl je Treffer –
## gemessen an _trace (mehrere Strahlen und Figurentests je Schuss) nichts.
func _ground_under(point: Vector3, normal: Vector3) -> float:
	if not is_inside_tree():
		return point.y - 6.0
	var from := point + normal * 0.12
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return point.y - 6.0   # nichts darunter: fällt aus dem Bild, kein Abprallen
	return (hit["position"] as Vector3).y


func _remember(point: Vector3, now: int) -> void:
	if _recent_pos.size() < RECENT:
		_recent_pos.append(point)
		_recent_ms.append(now)
		return
	_recent_pos[_recent_next] = point
	_recent_ms[_recent_next] = now
	_recent_next = (_recent_next + 1) % RECENT


func _flash_light(pos: Vector3, color: Color, energy: float) -> void:
	if _lights.is_empty():
		return
	var pick := 0
	for i in _lights.size():
		if _light_left[i] < _light_left[pick]:
			pick = i
	var light := _lights[pick]
	light.global_position = pos
	light.light_color = color
	light.light_energy = energy
	light.visible = true
	_light_left[pick] = LIGHT_TIME
	_light_peak[pick] = energy


func _new_hole() -> Decal:
	var decal := Decal.new()
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.normal_fade = 0.5
	decal.cull_mask = DECAL_LAYERS
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = HOLE_FADE_BEGIN
	decal.distance_fade_length = HOLE_FADE_LENGTH
	decal.top_level = true
	decal.visible = false
	add_child(decal)
	return decal


## Lochtextur: ausgefranster schwarzer Kern (~ein Drittel), darum ein weicher, fleckiger Schmauch- und Abplatzrand, der nach außen
## ausläuft, und vier kurze dunkle Risse. KEIN heller Rand mehr – der war es, den das Mondlicht zum lila Seifenblasenring machte.
static func _hole_texture(seed_value: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var p3 := rng.randf() * TAU
	var cracks: Array[float] = []
	for i in 4:
		cracks.append(rng.randf() * TAU)
	var img := Image.create(HOLE_TEX, HOLE_TEX, false, Image.FORMAT_RGBA8)
	for py in HOLE_TEX:
		for px in HOLE_TEX:
			var v := Vector2(px + 0.5, py + 0.5) / HOLE_TEX - Vector2(0.5, 0.5)
			var r := v.length() * 2.0
			var angle := atan2(v.y, v.x)
			var core := 0.17 * (1.0 + 0.22 * sin(angle * 3.0 + p1) + 0.12 * sin(angle * 7.0 + p2))
			var color := Color(0.0, 0.0, 0.0, 0.0)
			if r < core:
				color = Color(0.008, 0.007, 0.006, 1.0)
			elif r < 1.0:
				var t := (r - core) / (1.0 - core)
				var fleck := 0.75 + 0.25 * sin(angle * 11.0 + p3) * sin(r * 23.0)
				color = Color(0.035, 0.03, 0.026, pow(1.0 - t, 2.2) * 0.62 * fleck)
			for crack in cracks:
				var diff := absf(wrapf(angle - crack, -PI, PI))
				if r < 0.55 and diff * r < 0.035:
					color = Color(0.02, 0.018, 0.016, maxf(color.a, 0.85 * (1.0 - r / 0.55)))
			img.set_pixel(px, py, color)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
