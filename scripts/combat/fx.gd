extends RefCounted
## fx.gd – Visuelle Kampfeffekte. Jede Funktion hängt einen selbstständigen Effekt an parent (Weltkoordinaten)
## und räumt ihn nach seiner Lebensdauer wieder weg.
##   Linien:     tracer, muzzle_flash, beam, lightning, ring, column
##   Licht:      flash (mit Budget, damit Dutzende Explosionen die Grafikkarte nicht ersticken)
##   Partikel:   sparks, smoke, gas_cloud, flame_emitter, burning, ground_fire, heal_particles
##   Körper:     sphere (Feuerkern, Druckwelle, Kuppel)
##   Explosion:  explosion (mehrstufig: Blitz, Feuerball, Druckwelle, Funkenschweife, Glut, Trümmer,
##               Rauchsäule, Brandfleck, Nachexplosionen, Brände, Kamerawackeln), nuke (Atompilz)
## Alle Materialien, Meshes und Partikel-Einstellungen werden einmal gebaut und geteilt (_res).

const Config = preload("res://scripts/config.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const ADDITIVE := preload("res://shaders/fx_additive.gdshader")
const SPHERE := preload("res://shaders/fx_sphere.gdshader")
const GAS_SHADER := preload("res://shaders/gas_cloud.gdshader")
const GAS_PUFF := preload("res://shaders/gas_puff.gdshader")
## Deckkraft eines EINZELNEN Staubballens beim Gebäudeeinsturz. Deutlich unter 1: Ein undurchsichtiger
## Ballen liest sich als Seifenblase mit harter Kante, erst viele halbdurchsichtige übereinander ergeben
## eine Staubwolke.
const PUFF_OPACITY := 0.72
## Leuchtkraft eines Staubballens. Staub leuchtet nicht – er verdeckt. Über dem Glow-Schwellwert des
## Bildes (Config.GLOW_THRESHOLD) würde er anfangen zu strahlen wie ein Neonschild.
const PUFF_GLOW := 1.15
const FIRE_SHADER := preload("res://shaders/fire_flame.gdshader")
const HeatHaze = preload("res://scripts/effects/heat_haze.gd")
const SMOKE_BALL := preload("res://shaders/smoke_ball.gdshader")
const SHOCK_LENS := preload("res://shaders/shock_lens.gdshader")
const BULLET_WAKE := preload("res://shaders/bullet_wake.gdshader")
const DustCloud = preload("res://scripts/effects/dust_cloud.gd")
const NukeCloud = preload("res://scripts/combat/nuke_cloud.gd")

const SHAPE_BEAM := 0.0
const SHAPE_DOT := 1.0
const MAX_FLASH_LIGHTS := 10      # so viele Explosions-Lichter gleichzeitig
const MAX_SCORCH_DECALS := 120    # so viele Brandflecken gleichzeitig (danach verschwindet der älteste)
## Rauchgranate (smoke_grenade): Zahl der Ballen, Aufbauzeit, Rollzeit eines Ballens, Farben
const SMOKE_PUFFS := 72
const SMOKE_BUILD := 5.0
const SMOKE_ROLL := 2.5
const SMOKE_GRENADE_COLOR := Color(0.6, 0.61, 0.63)
const SMOKE_GRENADE_SHADE := Color(0.16, 0.17, 0.19)
const PSYCHO_SMOKE_COLOR := Color(0.6, 0.4, 0.74)   # Psychogas: dieselbe Granate, nur lila
const PSYCHO_SMOKE_SHADE := Color(0.17, 0.09, 0.23)
const MAX_CRATERS := 40           # so viele Krater gleichzeitig (danach verschwindet der älteste samt Brocken)
const CRATER_VARIANTS := 2        # verschiedene Kratertexturen (dazu dreht jeder Krater zufällig)
const CRATER_TEX_SIZE := 192      # Texturkante; ein 4,4-m-Krater sind bei Zoom 36 rund 180 Bildpunkte
const CRATER_MAX_RADIUS := 3.2    # auch eine Kette aus Ladungen wird nicht größer
const CRATER_EMBER_ENERGY := 1.6  # Glut in den Rissen direkt nach der Explosion ...
const CRATER_EMBER_TIME := 9.0    # ... erlischt über so viele Sekunden
const MAX_FIRE_LIGHTS := 10       # so viele Brände mit eigenem Licht gleichzeitig
const EXPLOSION_BASE_RADIUS := 3.0  # die Partikel-Einstellungen sind für diesen Radius gebaut
const DUST_COLOR := Color(0.8, 0.77, 0.84)  # Betonstaub (hell, damit er nachts vor dunklem Boden sichtbar ist)
## WIE LANGE RAUCH STEHEN BLEIBT. Die Zahlen sind Sekunden Partikel-Lebensdauer.
## ACHTUNG, NICHT EINFACH `smoke_pm` LÄNGER LAUFEN LASSEN: dessen `gravity` zeigt mit +0,9 nach OBEN. Über
## zwanzig Sekunden beschleunigt das auf ~18 m/s, die Wolke stiege rund 180 m auf und wäre als Fahne am
## Himmel zu sehen statt als Schwaden über der Ruine. Langer Rauch läuft deshalb über `smoke_long_pm`:
## fast keine Schwerkraft, starke Dämpfung – er quillt auf, bremst sich aus und steht dann.
const SMOKE_LIFE_EXPLOSION := 22.0   # Rauchsäule einer normalen Explosion (vorher 5)
const SMOKE_LIFE_NUKE := 40.0        # Hut des Atompilzes (vorher 8) – mit speed_scale 0,5 doppelt so lange sichtbar
const SMOKE_LIFE_PUFF := 14.0        # Fx.smoke(), z. B. Autowracks (vorher 3)
const SMOKE_LIFE_DUST_RING := 9.0    # Staubring am Boden (vorher 3)
## Schlagschatten von Explosionen. Eigene, KLEINE Lichter (siehe shadow_flash): Der Blitz der Atombombe
## reicht 112 m weit – als Schattenwerfer müsste die halbe Stadt in eine Schattenkarte, und genau solche
## Hänger haben wir gerade erst ausgebaut. Der Wurf bleibt deshalb am Einschlag und bleibt gedeckelt.
const MAX_SHADOW_FLASHES := 2
const SHADOW_FLASH_RANGE := 42.0     # Reichweite des Schattenwerfers, unabhängig vom Blitz
## So viele Druckwellen-Linsen gleichzeitig. Jede tastet die Bildschirmkopie ab; zu viele übereinander
## würden sich gegenseitig verzerren und den Feuerball ausradieren (siehe Shader-Kopf).
const MAX_SHOCK_LENSES := 3
const MAX_WAKES := 4          # gleichzeitige Kugelspuren (jede liest die Bildschirmkopie)

# ==============================================================================
#  FEUERBUDGET
# ==============================================================================
## Ein Vollbrand ist bei size 1,0 ACHT Renderinstanzen: 4 Flammenflächen, 1 Hitzeflimmern (tastet die
## Bildschirmkopie ab), 3 Partikelsysteme mit zusammen 32 Partikeln – plus ein Licht, solange das Budget
## reicht. Ein Dachbrand (size 2,5) sind 10 Instanzen und 50 Partikel.
## GEMESSEN, nichts anderes geändert: 0 Brände 22,3 ms (44,9 FPS) | 30 Brände 22,9 (43,6) |
## 60 Brände 27,8 (36,0) | 120 Brände 42,2 (23,7). Der Preis JE BRAND wächst dabei (0,02 / 0,09 / 0,17 ms) –
## das ist die Signatur von Transparenz-Überzeichnung, nicht von teuren Shadern. Gespart wird deshalb an
## der ZAHL der Instanzen je Brand, nicht an ihrer Qualität:
##   Stufe 2 Vollbrand  = das Bild von heute            (8 Instanzen, 3 Partikelsysteme)
##   Stufe 1 Sparbrand  = Hauptflamme + halber Rauch    (2 Instanzen, 1 Partikelsystem)
##   Stufe 0 Glut       = ein additives Leuchtquad      (1 Instanz,   0 Partikelsysteme)
## Die Deckel sind so gewählt, dass ein VOLLES Haus etwa so viel kostet wie 30 Vollbrände heute
## (20x8 + 60x2 + 70x1 = 350 Instanzen gegen 30x8 = 240 bei 43,6 FPS) – dreistellig viele Brände in der
## Stadt, ohne dass es dort einbricht, wo der Spieler hinsieht.
const FIRE_FULL_MAX := 20     # Vollbrände: die 20 nächsten am Kamera-Pivot
const FIRE_LEAN_MAX := 60     # Sparbrände: die nächsten 60
const FIRE_TOTAL_MAX := 150   # logische Brände insgesamt – darüber geht der fernste aus
const FIRE_LEVEL_FULL := 2
const FIRE_LEVEL_LEAN := 1
const FIRE_LEVEL_EMBER := 0
## Takt der Umstufung (fire_director.gd). Das Lichter-Aussortieren nimmt 0,15 s, die Ruhezonen 0,3 s –
## ein Brand ist träger als ein Licht und langsamer als ein Fußgänger, dazwischen ist richtig.
const FIRE_TICK := 0.25
## Sperre gegen Pendeln, NUR beim Herunterstufen. amount_ratio senkt bloß die NEU erzeugten Partikel, die
## lebenden laufen ihre 4,5 s (Rauch) bzw. 7,5 s (Säule) zu Ende: Wer früher wieder hochstuft, hat nie
## gespart, sondern nur zweimal gebaut. 9 s liegt über beiden Lebensdauern. HINAUFstufen ist dagegen
## sofort erlaubt – wenn der Spieler hinsieht, muss der Brand auf der Stelle richtig aussehen.
const FIRE_HOLD_MS := 9000
## So viele Plätze hinter einem Deckel gilt die Sperre (siehe retune_fires). Vier, weil ein Schritt der
## Kamera bei 66 m Blockabstand höchstens eine Handvoll Brände in der Rangfolge vertauscht.
const FIRE_BAND := 4
## Sparbrand: halber Rauch über amount_ratio, NICHT über ein neues `amount`. Ein neues amount startet das
## Partikelsystem neu und der stehende Rauch verschwindet mit einem Sprung (Vorbild rain.gd/weather.gd).
const FIRE_LEAN_SMOKE := 0.5
## SICHTWEITEN JE TEIL (Vorbild level_of_detail.gd): Der Renderer erledigt die Entfernung billiger als
## jede Logik im Takt. Gemessen wird zur KAMERA, nicht zum Pivot – bei Zoom max steht sie 70 m vom Pivot,
## jeder Wert unter etwa 95 m schaltet dort also mitten im Bild ab. Darunter liegen deshalb nur Teile,
## die bei weitem Zoom ohnehin ein Pixel sind.
## Hitzeflimmern: die teuerste Fläche je Quadratmeter (sie tastet die Bildschirmkopie ab) und beim
## Dachbrand 5,5 x 8,75 m groß. 75 m heißt ausdrücklich: BEI ZOOM MAX IST ES WEG (die Kamera steht dort
## 70 m vom Pivot, der Wert liegt also mitten im Bild). Das ist gewollt – aus 70 m Höhe ist das Flimmern
## ein Schimmer von wenigen Pixeln, und es ist der einzige Teil, der das halbe Bild noch einmal abtastet.
const FIRE_RANGE_HAZE := 75.0
const FIRE_RANGE_EMBER := 75.0    # Glutfunken: 5-cm-Punkte, weiter weg unsichtbar
const FIRE_RANGE_FLAME := 120.0   # Flammenflächen (1 x 2 m je Quad bei size 1,0)
const FIRE_RANGE_SMOKE := 160.0   # Brandrauch über dem Feuer
const FIRE_RANGE_COLUMN := 260.0  # Rauchsäule: ausdrücklich dafür gebaut, über die halbe Stadt zu stehen
## Glutquad der Stufe 0. ABSICHTLICH NICHT 75 m wie das Hitzeflimmern: Stufe 0 bekommt ein Brand erst
## jenseits von 80 näheren Bränden, ein kurzer Deckel machte die Stufe also sinnlos – man sähe gar nichts.
## Bei 200 m und halber Renderauflösung ist das 1,7-m-Quad noch rund 7 Pixel groß, also ein orangefarbener
## Fleck als Orientierung, und eine einzelne additive Fläche kostet nichts.
const FIRE_RANGE_GLOW := 200.0
## Marge gegen Flackern an der Grenze. Das LOD nimmt 4,0; Feuerteile brauchen mehr, weil ein neu
## startendes Partikelsystem sichtbar leer anfängt, ein wieder eingeblendetes Mesh dagegen nicht.
const FIRE_RANGE_MARGIN := 6.0

## Wird bei Explosionen aufgerufen: shake_callback.call(stärke, position) – z. B. Kamerawackeln
static var shake_callback := Callable()
## Wird für gehaltenes Grollen aufgerufen: rumble_callback.call(pegel, sekunden, position) – z. B. während
## ein Gebäude fällt. Anders als shake_callback addiert sich das nicht auf.
static var rumble_callback := Callable()
static var _res := {}
static var _active_lights := 0
static var _shadow_lights := 0
static var _shock_lenses := 0
static var _wakes := 0
static var _scorches: Array[Decal] = []
static var _craters: Array[Decal] = []
static var _fire_lights := 0
static var _rocket_trails := 0    # laufende KALTE Raketenfahnen (zählt auch die nachhängenden)
static var _rocket_lights := 0    # Raketen mit eigenem Schublicht
## REGISTER ALLER LAUFENDEN BRÄNDE aus fire(). Je Brand ein Eintrag
## {"holder", "size", "level", "born_frame", "level_ms", "pos", "dist"}. Es steht hier statisch neben
## _fire_lights, weil jeder Brand im Spiel durch fire() läuft – Gebäude, Props, Drohnenwracks, Bodenfeuer.
## Ein Brand trägt sich selbst ein und über holder.tree_exiting wieder aus (Muster _scorches).
static var _fires: Array[Dictionary] = []
## Momentane Verteilung für die Statuszeile. retune_fires zählt sie je Takt neu durch (selbstheilend),
## fire() und _forget_fire halten sie dazwischen grob nach.
static var _fire_full := 0
static var _fire_lean := 0
## Laufzeit-Deckel. Die Konstanten oben sind Startwert UND Begründung; verstellt werden sie im Grafik-Panel
## (F10), damit man die Messung im laufenden Bild nachvollziehen kann.
static var full_max := FIRE_FULL_MAX
static var lean_max := FIRE_LEAN_MAX
static var total_max := FIRE_TOTAL_MAX
## Rauchsäulen an/aus (Grafik-Panel). Dasselbe Doppelmuster wie beim Hitzeflimmern: Dieses Flag gilt für
## KÜNFTIGE Brände, bestehende schaltet das Panel über die Gruppe "fire_column".
static var fire_columns := true
## Kameraposition, die fire_director.gd je Takt meldet (siehe _eye). INF = niemand meldet.
static var eye_position := Vector3.INF
## Läuft gerade prewarm()? Dann trägt sich ein Brand NICHT ins Register ein: Die Aufwärmbrände liegen
## 80 m unter der Stadt und leben 0,3 s – der Direktor gäbe ihnen beim ersten Takt einen Vollbrand-Platz
## und stufte einen Knoten um, der sich im selben Moment selbst freigibt.
static var _prewarming := false
## LEISTUNG (Stufe 1, 2026-10-26): SAMMELSCHLEIFE FÜR LEUCHTSPUREN. Bisher bekam jede Leuchtspur, jedes Mündungsfeuer, jeder
## Strahl und Blitz (_spawn_mesh) einen eigenen Tween mit Lambda, dazu einen neuen Knoten samt Material, der nach 0,06–0,3 s
## wieder freigegeben wurde – im Minigun-Gefecht ~100 Knoten je Sekunde und bis zu 130 gleichzeitige Tweens (gemessen
## 35 -> 130). Jetzt blendet EIN Knoten (FadeTicker an der Wurzel) alle aus: Eintrag [Knoten, Material, Alter, Dauer, Vorrat],
## dieselbe lineare Kurve wie der alte Tween (EASE_IN mit TRANS_LINEAR ist linear). Kurzlebige Schüsse und Mündungsfeuer
## (POOL_LIFE) gehen danach unsichtbar in den Vorrat (_idle, höchstens POOL_MAX) und werden für den nächsten Schuss am selben
## Elternknoten wiederverwendet: kein add_child/queue_free und kein neues Material je Schuss mehr. Wer eine Spur länger hält
## (Bahnlinie 90 s, Strahlen mit Unterabschnitten), bekommt wie bisher einen eigenen Knoten, der am Ende freigegeben wird.
const POOL_MAX := 96
const POOL_LIFE := 1.0
static var _fades: Array = []
static var _idle: Array[MeshInstance3D] = []
static var _ticker: Node = null


class FadeTicker extends Node:
	var step: Callable

	func _process(delta: float) -> void:
		if step.is_valid():
			step.call(delta)


# ==============================================================================
#  LINIEN
# ==============================================================================

## Leuchtspur von a nach b, blendet in life Sekunden aus.
static func tracer(parent: Node3D, a: Vector3, b: Vector3, color: Color, width: float, life: float, brightness := 4.0) -> MeshInstance3D:
	if a.distance_squared_to(b) < 0.0001:
		b = a + Vector3.UP * 0.01  # Schuss direkt an der Wand: keine leere Geometrie
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(mesh, a, b, width, color * brightness, _eye(parent, a))
	mesh.surface_end()
	return _spawn_mesh(parent, mesh, life, 0.0, life <= POOL_LIFE)


## MÜNDUNGSFEUER aller Projektilwaffen (combat._bullet: Uzi, Minigun, Gewehr – Agenten, Passanten,
## Streifenwagen). Bis 2026-09-25 gab es dort nur ein Punktlicht von 80 ms (flash) mit Energie 3: Aus der
## Vogelperspektive war das nicht zu sehen, der Schuss begann als Leuchtspur mitten in der Luft, und im
## Kampf fiel das Licht obendrein oft ganz weg, weil es sich das Budget MAX_FLASH_LIGHTS mit den
## Explosionen teilt. Jetzt ein kurzer Feuerstern, gebaut wie die Leuchtspur (EIN ImmediateMesh mit
## fx_additive, alles zur Kamera gedreht – aus jedem Kamerawinkel gleich gut zu sehen, kein Licht nötig):
##   Zunge:  Stichflamme entlang des Laufs, an der Mündung breit, vorn spitz (in der Waffenfarbe)
##   Zacken: zwei kurze Strahlen schräg nach vorn – je Schuss anders gespreizt und die ganze Form
##           zufällig skaliert, damit Dauerfeuer flackert statt als stehende Figur vor dem Lauf zu kleben
##   Kern:   runder, fast weißer Punkt direkt vor der Mündung, deckt den stumpfen Fuß der Zunge ab
## size = Länge der Zunge in Metern (weapon_stats "flash"). Helligkeiten nach der Faustregel der Bildkette:
## die Zunge bleibt unter ~3 (farbig), nur der kleine Kern darf zu Weiß ausbrennen.
const MUZZLE_FLASH_LIFE := 0.06        # zwei bis drei Bilder; länger stünde die Minigun (Takt 0,06 s) in Dauerflamme
const MUZZLE_CORE := Color(1.0, 0.9, 0.7)
const MUZZLE_CORE_GLOW := 1.6          # dot_shape hat Spitze 3 -> Kernmitte ~4,8
const MUZZLE_FLAME_GLOW := 1.1         # Strahlprofil hat Spitze 2,8 -> Zunge ~3
const MUZZLE_FLAME_WIDTH := 0.42       # Breite der Zunge an der Mündung, Anteil von size
const MUZZLE_SPIKE_LENGTH := 0.5
const MUZZLE_SPIKE_WIDTH := 0.16


static func muzzle_flash(parent: Node3D, muzzle: Vector3, dir: Vector3, color: Color, size: float) -> void:
	if dir.length_squared() < 0.000001:
		return
	dir = dir.normalized()
	var eye := _eye(parent, muzzle)
	var s := size * randf_range(0.8, 1.2)
	var flame := Color(color.r, color.g, color.b) * MUZZLE_FLAME_GLOW
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_taper(mesh, muzzle, muzzle + dir * s, s * MUZZLE_FLAME_WIDTH, flame, eye)
	# Quer zum Schuss IN der Bildebene: Aus der Kamera stehen die Zacken damit immer seitlich ab
	var side := dir.cross(eye - muzzle)
	if side.length_squared() > 0.000001:
		side = side.normalized()
		var spread := randf_range(0.45, 1.0)
		for side_sign: float in [-1.0, 1.0]:
			var spike := (dir + side * side_sign * spread).normalized()
			_taper(mesh, muzzle, muzzle + spike * s * MUZZLE_SPIKE_LENGTH, s * MUZZLE_SPIKE_WIDTH, flame * 0.8, eye)
	_dot(mesh, muzzle + dir * s * 0.1, s * 0.62, MUZZLE_CORE * MUZZLE_CORE_GLOW, eye)
	mesh.surface_end()
	_spawn_mesh(parent, mesh, MUZZLE_FLASH_LIFE, 0.0, true)


## PULSLASER-SCHUSS. Ein roter, durchsichtiger Kegel, der sich zu einem Strahl zusammenzieht.
##
## Kein echter 3D-Kegel: Aus dieser Kamera (50 Grad von oben) wäre ein Rotationskörper, der zum Ziel zeigt,
## nur ein Klecks – dasselbe Problem, an dem schon das Laservisier gescheitert ist. Es ist ein zur Kamera
## gedrehtes Band, an der Mündung schmal und am Einschlag weit offen.
##
## Drei Dinge machen die Bewegung aus:
##  1. ZUSAMMENZIEHEN STATT AUSBLENDEN. Gebündelt wird über die Skalierung quer zum Schuss. Ein ausblendender
##     Kegel neben einem einblendenden Strahl sähe aus wie zwei Effekte übereinander, nicht wie einer.
##     Die Kurve ist CUBIC/EASE_IN, und das ist der Kern der Animation: Der Kegel steht erst einmal WEIT
##     OFFEN und geht erst GEGEN ENDE schnell zusammen. Mit EASE_OUT (erst so gebaut) war er nach einem
##     Sechstel der Zeit schon ein Strahl und lag den Rest nur herum – die Bündelung sah man gar nicht.
##  2. GEKRÜMMTE AUFWEITUNG. Die halbe Breite folgt nicht einer Geraden, sondern pow(t, CONE_CURVE): vorn
##     bleibt der Kegel schlank am Strahl, hinten blüht er auf. Ein gerader Trapez sähe aus wie ein Dreieck,
##     nicht wie Energie. Dafür wird er in CONE_SEGMENTS Abschnitte unterteilt.
##  3. ZWEI LAGEN. Außen die weite, schwache Aufweitung, innen ein schmalerer, hellerer Kern. Beide ziehen
##     sich gemeinsam zusammen; die Tiefe entsteht dadurch, dass man durch die äußere hindurch die innere sieht.
##
## Die Helligkeit läuft von der Mündung (CONE_RIM, dort sitzt die Energie) zum Einschlag hin ab (CONE_GAIN).
## Alles wird ADDITIV gemischt, eine große helle Fläche wäre also sofort weiß – "durchsichtig" heißt hier
## schwach, nicht transparent. Genau deshalb darf die weite Außenlage nur einen Bruchteil der Kernhelligkeit
## haben, obwohl sie den Effekt ausmacht.
const CONE_SPREAD := 110.0   # Breite am Einschlag als Vielfaches der Strahlbreite (0,12 m -> 13,2 m)
const CONE_TIME := 0.22      # so lange braucht der Kegel, bis er der Strahl ist
const CONE_SEGMENTS := 10    # Unterteilung entlang des Schusses (die Aufweitung ist gekrümmt)
const CONE_CURVE := 3.0      # Exponent der Aufweitung: hält ihn vorn schlank, lässt ihn hinten aufblühen
const CONE_RIM := 3.6        # Helligkeit an der Mündung
const CONE_GAIN := 0.28      # ... und am weiten Ende: der Kegel läuft aus, statt hart abzuschneiden.
                             # Muss mit der Breite SINKEN: die Fläche wächst im Quadrat, und additiv
                             # gemischt wäre die weite Öffnung sonst eine weiße Wand
const CONE_CORE := 0.30      # Breite der inneren Lage als Anteil der äußeren
const CONE_CORE_GAIN := 2.6  # ... und um so viel heller ist sie


## cone_width: Breite, aus der der KEGEL gebaut wird (Standard = width). Ein aufgeladener Schuss (combat._fire_charged) hat einen
## viel dickeren Strahl – der Kegel würde mit ihm im Verhältnis 110:1 aufgehen (0,5 m -> 55 m) und das Bild fluten, darum
## behält er die Breite des gewöhnlichen Schusses; nur der Strahl selbst wird dicker.
static func laser_cone(parent: Node3D, a: Vector3, b: Vector3, color: Color, width: float, life: float, cone_width := -1.0) -> void:
	if a.distance_squared_to(b) < 0.0001:
		b = a + Vector3.UP * 0.01  # Schuss direkt an der Wand: keine leere Geometrie
	var along := b - a
	var laenge := along.length()
	var dir := along / laenge
	# Eigenes Koordinatensystem: +Z entlang des Schusses, +X quer dazu und zur Kamera gedreht. Der Kegel wird
	# darin gebaut, dann reicht ein Schrumpfen von scale.x, um ihn zu bündeln.
	var eye := _eye(parent, a)
	var quer := dir.cross(eye - (a + b) * 0.5)
	if quer.length_squared() < 0.000001:
		quer = dir.cross(Vector3.UP)          # Schuss genau auf die Kamera zu
	if quer.length_squared() < 0.000001:
		quer = Vector3.RIGHT
	quer = quer.normalized()
	# dir.cross(quer), NICHT quer.cross(dir): sonst ist die Basis linkshändig (quer x hoch = -dir), Godot
	# liest beim Setzen von scale eine negative Komponente heraus und das Zusammenziehen klappt um.
	var hoch := dir.cross(quer).normalized()

	var kegel := cone_width if cone_width > 0.0 else width
	var breit := kegel * CONE_SPREAD
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone_layer(mesh, laenge, kegel * 0.5, breit * 0.5, color, CONE_RIM, CONE_GAIN)
	_cone_layer(mesh, laenge, kegel * 0.5, breit * 0.5 * CONE_CORE, color,
		CONE_RIM * CONE_CORE_GAIN, CONE_GAIN * CONE_CORE_GAIN)
	mesh.surface_end()

	var instance := _mesh_instance(mesh, 0.3)
	instance.top_level = true
	parent.add_child(instance)
	instance.global_transform = Transform3D(Basis(quer, hoch, dir), a)
	var mat: ShaderMaterial = instance.material_override
	var eng := instance.create_tween().set_parallel(true)
	eng.tween_property(instance, "scale", Vector3(kegel / breit, 1.0, 1.0), CONE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	eng.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, CONE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	eng.chain().tween_callback(instance.queue_free)
	# Der Strahl selbst bleibt, was er war: dünn, hell, mit Punkten an Mündung und Einschlag. Er liegt von
	# Anfang an da, damit sich der Kegel sichtbar AUF ihn zusammenzieht.
	beam(parent, a, b, color, width, life)


## Eine Lage des Kegels, im lokalen System des Schusses (+Z nach vorn, Breite entlang X, y bleibt 0).
## Abschnittweise gebaut, weil die Aufweitung gekrümmt ist; UV.x läuft je Abschnitt quer von 0 nach 1,
## damit der Shader (fx_additive) seinen weichen Rand und den hellen Kern bekommt.
static func _cone_layer(mesh: ImmediateMesh, laenge: float, h0: float, h1: float, color: Color,
		hell0: float, hell1: float) -> void:
	var letzte_h := h0
	var letzte_z := 0.0
	var letzte_c := Color(color.r * hell0, color.g * hell0, color.b * hell0, SHAPE_BEAM)
	for i in range(1, CONE_SEGMENTS + 1):
		var t := float(i) / float(CONE_SEGMENTS)
		var z := laenge * t
		var h := lerpf(h0, h1, pow(t, CONE_CURVE))
		var hell := lerpf(hell0, hell1, t)
		var c := Color(color.r * hell, color.g * hell, color.b * hell, SHAPE_BEAM)
		var v0 := letzte_z / laenge
		_vertex(mesh, Vector3(-letzte_h, 0.0, letzte_z), Vector2(0, v0), letzte_c)
		_vertex(mesh, Vector3(-h, 0.0, z), Vector2(0, t), c)
		_vertex(mesh, Vector3(h, 0.0, z), Vector2(1, t), c)
		_vertex(mesh, Vector3(-letzte_h, 0.0, letzte_z), Vector2(0, v0), letzte_c)
		_vertex(mesh, Vector3(h, 0.0, z), Vector2(1, t), c)
		_vertex(mesh, Vector3(letzte_h, 0.0, letzte_z), Vector2(1, v0), letzte_c)
		letzte_h = h
		letzte_z = z
		letzte_c = c


## Energiestrahl: breiter Schein + schmaler, sehr heller Kern, flackernd.
static func beam(parent: Node3D, a: Vector3, b: Vector3, color: Color, width: float, life: float) -> MeshInstance3D:
	if a.distance_squared_to(b) < 0.0001:
		b = a + Vector3.UP * 0.01  # Schuss direkt an der Wand: keine leere Geometrie
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := _eye(parent, a)
	_ribbon(mesh, a, b, width * 2.5, color * 1.5, eye)
	_ribbon(mesh, a, b, width, color * 6.0 + Color(1, 1, 1) * 2.0, eye)
	_dot(mesh, b, width * 6.0, color * 5.0, eye)
	_dot(mesh, a, width * 4.0, color * 4.0, eye)
	mesh.surface_end()
	return _spawn_mesh(parent, mesh, life, 0.6)


## Zuckender Blitz aus mehreren gezackten Ästen.
## width ist die Breite des Hauptastes in Metern. Der Vorgabewert 0,07 passt für Treffer auf wenigen
## Metern; ein Gewitterblitz 40 m entfernt wäre damit dünner als ein Bildpunkt und schlicht unsichtbar
## (halbe Renderauflösung!) – der bekommt das Fünffache.
static func lightning(parent: Node3D, a: Vector3, b: Vector3, color: Color, life: float, branches := 3,
		width := 0.07) -> MeshInstance3D:
	if a.distance_squared_to(b) < 0.0001:
		b = a + Vector3.UP * 0.01  # Schuss direkt an der Wand: keine leere Geometrie
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := _eye(parent, a)
	var length := a.distance_to(b)
	var segments := maxi(4, int(length * 2.5))
	for branch in branches:
		var previous := a
		var jitter := 0.08 + 0.05 * length / 10.0 + branch * 0.06
		for k in range(1, segments + 1):
			var t := float(k) / segments
			var point := a.lerp(b, t)
			if k < segments:
				point += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * jitter * sin(t * PI) * 2.0
			var thickness := width if branch == 0 else width * 0.5
			_ribbon(mesh, previous, point, thickness, color * (6.0 if branch == 0 else 3.0), eye)
			previous = point
	_dot(mesh, b, 0.5, color * 5.0, eye)
	mesh.surface_end()
	return _spawn_mesh(parent, mesh, life, 1.0)


## GEWITTERBLITZ – eine lange, wirklich zackige Entladung.
## Warum nicht lightning(): Dessen Ausschlag ist für Treffer über wenige Meter gedacht und wächst kaum mit
## der Länge – auf 70 m bleiben daraus keine 0,9 m Abweichung, das Auge sieht eine STANGE. Ein Blitz wird
## zackig durch WENIGE gerade Abschnitte mit harten Knicken, nicht durch viel feines Rauschen.
## Zwei Lagen auf DEMSELBEN Pfad: außen ein breiter schwacher Hof, innen der schmale helle Kern (zwei
## getrennte Aufrufe würden zwei verschiedene Blitze zeichnen). Additiv gilt: größere Fläche, weniger
## Helligkeit – sonst ist der Hof eine weiße Wand.
##   kink:  seitlicher Ausschlag der Knickpunkte in Metern
##   forks: Äste, die an einem Knick abzweigen und in der Luft enden
static func bolt(parent: Node3D, from: Vector3, to: Vector3, color: Color, life: float,
		kink := 7.0, width := 0.5, forks := 3) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := _eye(parent, to)
	var path := _bolt_path(from, to, kink)
	for i in range(path.size() - 1):
		_ribbon(mesh, path[i], path[i + 1], width * 2.4, color * 0.65, eye)
		_ribbon(mesh, path[i], path[i + 1], width, color * 6.0, eye)
	for _f in forks:
		var node := 1 + randi() % maxi(path.size() - 2, 1)
		var rest: Vector3 = to - path[node]
		var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		var tip: Vector3 = path[node] + rest * randf_range(0.25, 0.55) + side * kink * randf_range(0.9, 2.0)
		var branch := _bolt_path(path[node], tip, kink * 0.5)
		for i in range(branch.size() - 1):
			_ribbon(mesh, branch[i], branch[i + 1], width * 0.45, color * 3.0, eye)
	_dot(mesh, to, 0.4, color * 4.0, eye)  # kleiner Fußpunkt; groß wirkt er wie eine Scheibe
	mesh.surface_end()
	return _spawn_mesh(parent, mesh, life, 1.0)


## Zickzack-Pfad: wenige Stützpunkte, jeder deutlich quer versetzt. Der Ausschlag läuft zum Ziel hin aus,
## damit der Einschlagpunkt genau getroffen wird.
static func _bolt_path(from: Vector3, to: Vector3, kink: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	var along := to - from
	var length := along.length()
	if length < 0.01:
		path.append(from)
		path.append(to)
		return path
	var axis := along / length
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT  # senkrechter Blitz: UP taugt nicht als Bezug
	side = side.normalized()
	var other := axis.cross(side).normalized()
	var steps := clampi(int(length / 6.0), 4, 14)
	path.append(from)
	for i in range(1, steps):
		var t := float(i) / float(steps)
		var taper := sin(t * PI) * (1.0 - t * 0.35)
		var offset := side * randf_range(-1.0, 1.0) + other * randf_range(-1.0, 1.0)
		path.append(from + along * t + offset * kink * taper)
	path.append(to)
	return path


## Flacher Ring am Boden, der sich von radius_from auf radius_to ausdehnt.
static func ring(parent: Node3D, center: Vector3, radius_from: float, radius_to: float, color: Color, life: float, width := 0.25) -> void:
	_ensure_resources()
	var holder := Node3D.new()
	holder.top_level = true
	parent.add_child(holder)
	holder.global_position = center + Vector3.UP * 0.1
	if _on_terrain(center):
		holder.quaternion = Quaternion(Vector3.UP, Terrain.normal_at(center.x, center.z))   # Bodenring am Hang
	var instance := _mesh_instance(_ring_mesh(width), 0.0)
	instance.material_override.set_shader_parameter("tint", Vector3(color.r, color.g, color.b) * 4.0)
	holder.add_child(instance)
	holder.scale = Vector3.ONE * maxf(radius_from, 0.01)
	var tween := holder.create_tween().set_parallel()
	tween.tween_property(holder, "scale", Vector3.ONE * maxf(radius_to, 0.01), life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: instance.material_override.set_shader_parameter("fade", v), 1.0, 0.0, life)
	tween.chain().tween_callback(holder.queue_free)


## Senkrechte Lichtsäule (Satellitenschlag, Teleport).
static func column(parent: Node3D, base: Vector3, height: float, color: Color, width: float, life: float) -> void:
	beam(parent, base + Vector3.UP * height, base, color, width, life)


# ==============================================================================
#  LICHT
# ==============================================================================

## Kurzer Lichtblitz. force = auch über dem Budget (z. B. Atombombe).
static func flash(parent: Node3D, pos: Vector3, color: Color, energy: float, light_range: float, life: float, force := false) -> void:
	if _active_lights >= MAX_FLASH_LIGHTS and not force:
		return
	_active_lights += 1
	var light := OmniLight3D.new()
	light.top_level = true
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.0
	parent.add_child(light)
	light.global_position = pos
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, life).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_active_lights -= 1
		light.queue_free())


## KRÜMMUNG einer Explosion (shaders/shock_lens.gdshader): eine zur Kamera gedrehte Scheibe, über die ein
## Verdichtungsring nach aussen läuft und das Bild dahinter radial wegschiebt – mit prismatischem Saum.
## core > 0 zieht zusätzlich den Kern kurz zusammen (Atombombe).
## DIE WERTE SIND BEWUSST ÜBERTRIEBEN. Eine erste, physikalisch zurückhaltende Fassung (strength 0,045 bzw.
## 0,085) war im laufenden Bild praktisch nicht zu sehen – aus der Vogelperspektive verschluckt die Stadt
## kleine Versätze. Der Spieler wollte es ausdrücklich übertrieben; gefunden wurde die Stärke, indem der
## Wert testweise auf das Drei- bis Vierfache gezogen wurde, bis der Ring im Standbild eindeutig sichtbar war.
## reach = Durchmesser der Scheibe in Metern: so weit soll die Welle sichtbar laufen.
static func shock_lens(parent: Node3D, pos: Vector3, reach: float, life: float, strength := 0.16, core := 0.0) -> void:
	if not HeatHaze.enabled or _shock_lenses >= MAX_SHOCK_LENSES:
		return   # dieselbe Abschaltung wie das Hitzeflimmern (Grafik-Panel)
	_ensure_resources()
	_shock_lenses += 1
	var quad := QuadMesh.new()
	quad.size = Vector2(reach, reach)
	var lens := MeshInstance3D.new()
	lens.mesh = quad
	lens.material_override = _res["shock_lens_mat"]
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	lens.extra_cull_margin = reach  # das Billboard dreht sich, die AABB des Quads reicht nicht
	lens.top_level = true
	parent.add_child(lens)
	lens.global_position = pos
	lens.set_instance_shader_parameter("strength", strength)
	lens.set_instance_shader_parameter("core", core)
	lens.set_instance_shader_parameter("progress", 0.0)
	var tween := lens.create_tween()
	tween.tween_method(func(v: float) -> void:
		lens.set_instance_shader_parameter("progress", v), 0.0, 1.0, life).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		_shock_lenses -= 1
		lens.queue_free())


## DIE SPUR EINER SNIPERKUGEL, Matrix-Art (Wunsch 2026-10-04: „nach dem Sniper-Schuss soll die Flugbahn der Kugel die Luft bzw. das
## Bild verformen“): ein zur Kamera gedrehtes Band von a (Mündung) nach b (Einschlag), das das Bild dahinter verbiegt – eine Welle läuft
## der Kugel nach, an der Bahn laufen Ringwellen nach außen, dicht an der Achse zieht es das Bild zusammen (shaders/bullet_wake.gdshader).
## strength = Versatz in Bildschirmanteilen (bewusst kräftig, siehe shock_lens), half_width = halbe Breite des Bands in Metern, life =
## Sekunden bis die Luft wieder still ist. Dieselbe Abschaltung wie das Hitzeflimmern (Grafik-Panel) und ein Deckel für gleichzeitige Spuren.
static func bullet_wake(parent: Node3D, a: Vector3, b: Vector3, life := 1.2, strength := 0.022, half_width := 2.0) -> void:
	if not HeatHaze.enabled or _wakes >= MAX_WAKES:
		return
	var along := b - a
	if along.length() < 3.0:
		return   # Schuss direkt vor die Wand: keine Bahn, die sich verformen könnte
	var eye := _eye(parent, a)
	var across := along.cross(eye - (a + b) * 0.5)
	if across.length_squared() < 0.000001:
		return   # Blickrichtung genau entlang der Bahn
	_ensure_resources()
	_wakes += 1
	across = across.normalized()
	var half := across * half_width
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Array in [[a - half, Vector2(0, 0)], [b - half, Vector2(0, 1)], [b + half, Vector2(1, 1)],
			[a - half, Vector2(0, 0)], [b + half, Vector2(1, 1)], [a + half, Vector2(1, 0)]]:
		mesh.surface_set_normal(across)
		mesh.surface_set_uv(corner[1])
		mesh.surface_add_vertex(corner[0])
	mesh.surface_end()
	var wake := MeshInstance3D.new()
	wake.mesh = mesh
	wake.material_override = _res["bullet_wake_mat"]
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wake.extra_cull_margin = 64.0
	wake.top_level = true
	parent.add_child(wake)
	wake.global_transform = Transform3D.IDENTITY
	wake.set_instance_shader_parameter("strength", strength)
	wake.set_instance_shader_parameter("age", 0.0)
	var tween := wake.create_tween()
	tween.tween_method(func(v: float) -> void:
		if is_instance_valid(wake):
			wake.set_instance_shader_parameter("age", v), 0.0, 1.0, life)
	tween.tween_callback(func() -> void:
		_wakes -= 1
		wake.queue_free())


## HARTER SCHLAGSCHATTEN einer Explosion: ein zweites, kleines Licht am Einschlag, das NUR für die Schatten
## da ist. Getrennt vom Blitz, weil dessen Reichweite (Atombombe: 112 m) als Schattenwerfer die halbe Stadt
## in eine Würfel-Schattenkarte zwingen würde – sechs Seiten, jede mit der vollen Geometrie.
## `shadow_blur = 0` macht die Kante hart: keine weiche Halbschattenzone, sondern der Scherenschnitt, den
## ein greller Knall wirft. Gedeckelt über MAX_SHADOW_FLASHES, damit eine Kettenreaktion nicht zwanzig
## Schattenkarten gleichzeitig aufzieht.
static func shadow_flash(parent: Node3D, pos: Vector3, color: Color, energy: float, life: float) -> void:
	if _shadow_lights >= MAX_SHADOW_FLASHES:
		return
	_shadow_lights += 1
	var light := OmniLight3D.new()
	light.top_level = true
	light.light_color = color
	light.light_energy = energy
	light.omni_range = SHADOW_FLASH_RANGE
	light.shadow_enabled = true
	light.shadow_blur = 0.0        # harte Kante
	light.shadow_bias = 0.04       # gegen Streifen auf den Fassaden
	light.shadow_normal_bias = 0.6
	light.light_volumetric_fog_energy = 0.0  # den Nebel macht schon der große Blitz
	parent.add_child(light)
	light.global_position = pos
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, life).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_shadow_lights -= 1
		light.queue_free())


# ==============================================================================
#  PARTIKEL
# ==============================================================================

## Funken an einer Einschlagstelle.
static func sparks(parent: Node3D, pos: Vector3, color: Color, amount := 12, velocity := 5.0) -> void:
	_ensure_resources()
	var key := "spark_mesh_%s" % color.to_html()
	if not _res.has(key):
		_res[key] = _glow_box(0.05, color, 8.0)
	_one_shot(parent, pos, amount, 0.4, _res["spark_pm"], _res[key], velocity / 5.0, 0.95)


## Rauchwolke, die aufsteigt und sich ausbreitet.
static func smoke(parent: Node3D, pos: Vector3, _materials: MaterialLibrary, radius: float, color := Color(0.1, 0.09, 0.09), life := SMOKE_LIFE_PUFF) -> void:
	_ensure_resources()
	var puff := _one_shot(parent, pos, int(12 + radius * 3), life, _res["smoke_long_pm"], _smoke_quad(color),
		radius / EXPLOSION_BASE_RADIUS, 0.6)
	_widen(puff, radius)


## Gaswolke (Knockout-/Psycho-Gas): Der Kanister platzt mit Blitz und Druckring, dann quellen dicke, wabernde
## Rauchballen auf (gas_puff.gdshader) – oben hell, am Rand leuchtend, innen durchscheinend. Ein Nebelvolumen
## tönt die Umgebung, leuchtende Schwebeteilchen steigen auf. Nach life Sekunden löst sich alles fleckig auf.
## psychedelic: schillernde Farbwechsel (Psychogas).
static func gas_cloud(parent: Node3D, pos: Vector3, _materials: MaterialLibrary, radius: float, color: Color, life: float,
		psychedelic := false) -> void:
	_ensure_resources()
	flash(parent, pos + Vector3.UP * 0.5, color, 6.0, radius * 2.0, 0.6)
	ring(parent, pos, 0.3, radius * 1.2, color, 0.5, 0.12)
	sphere(parent, pos + Vector3.UP * 0.4, 0.2, radius * 0.45, color, 0.35, 3.0, 0.4)

	var cloud := Node3D.new()
	cloud.top_level = true
	parent.add_child(cloud)
	cloud.global_position = pos
	var fade_at := maxf(1.6, life - 2.5)

	# Rauchballen: große in der Mitte, kleinere außen, flach über dem Boden verteilt
	for i in int(8 + radius * 2.5):
		var angle := randf() * TAU
		var dist := sqrt(randf()) * radius * 0.85
		var size := randf_range(0.3, 0.5) * radius * (1.0 - 0.45 * dist / radius)
		var spot := Vector3(cos(angle) * dist, size * 0.45 + randf() * radius * 0.12, sin(angle) * dist)
		var drift := Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.8), randf_range(-0.6, 0.6)) * radius * 0.12
		_puff(cloud, color, color.darkened(0.85), 0.95 if psychedelic else 1.3, psychedelic,
			Vector3(0.0, 0.4, 0.0), spot, Vector3(size, size * 0.8, size), drift, i * 0.025, fade_at)

	# Farbiger Dunst im Nebelvolumen
	var fog_mat := ShaderMaterial.new()
	fog_mat.shader = GAS_SHADER
	fog_mat.set_shader_parameter("gas_color", color)
	fog_mat.set_shader_parameter("seed", randf() * 100.0)
	var volume := FogVolume.new()
	volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	volume.material = fog_mat
	volume.size = Vector3(radius * 2.6, radius * 0.9, radius * 2.6)
	volume.position = Vector3.UP * radius * 0.3
	cloud.add_child(volume)

	# Leuchtende Schwebeteilchen
	var motes := GPUParticles3D.new()
	motes.amount = int(16 + radius * 4)
	motes.lifetime = 2.5
	motes.process_material = _res["gas_pm"]
	motes.draw_pass_1 = _gas_quad(color)
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.visibility_aabb = AABB(Vector3(-10, -5, -10), Vector3(20, 15, 20))
	motes.position = Vector3.UP * 0.5
	motes.scale = Vector3.ONE * radius / 5.0
	cloud.add_child(motes)
	motes.emitting = true

	var tween := cloud.create_tween()
	tween.set_parallel()
	tween.tween_method(func(v: float) -> void: fog_mat.set_shader_parameter("density", v), 0.0, 0.9, 1.0)
	tween.tween_method(func(v: float) -> void: fog_mat.set_shader_parameter("density", v), 0.9, 0.0, 2.0).set_delay(fade_at)
	tween.tween_callback(func() -> void: motes.emitting = false).set_delay(fade_at)
	tween.tween_callback(cloud.queue_free).set_delay(fade_at + 3.0)


## RAUCHGRANATE (Betäubungsgas, Wunsch 2026-09-25: "warum ist das grün? das soll eine graue Wolke sein ... wie eine
## Rauchgranate"). Vorher: grüne, selbstleuchtende Gasballen, die alle binnen einer halben Sekunde mit Federn
## aufploppten und dann stillstanden, dazu Blitz, Ring, Leuchtkugel und grüne Leuchtteilchen.
## Jetzt, von einer Dose am Boden aus (die legt combat hin):
##   STRAHL:  die Dose zischt einen grauen Rauchstrahl schräg nach oben, fast bis zum Ende
##   WOLKE:   SMOKE_PUFFS graue Ballen quellen NACHEINANDER aus der Dose – die meisten in den ersten
##            SMOKE_BUILD Sekunden, der Rest wird nachgeliefert –, rollen über SMOKE_ROLL Sekunden nach außen,
##            wachsen ohne Überschwingen, treiben langsam und lösen sich am Ende fleckig auf
##   DUNST:   grauer Nebel (FogVolume) füllt die Wolke von innen, baut sich mit ihr auf
## Die Ballen sind EIN MultiMesh (DustCloud) mit dem Staubmaterial (weiche Ränder, kein Leuchtrand), die
## Helligkeit reicht, dass die Wolke nachts vor dunklem Asphalt steht, ohne zu leuchten.
## smoke/shade: Farbe des Rauchs (Betäubungsgas grau, Psychogas lila – PSYCHO_SMOKE_COLOR).
static func smoke_grenade(parent: Node3D, pos: Vector3, radius: float, life: float, source: Node3D = null,
		smoke := SMOKE_GRENADE_COLOR, shade := SMOKE_GRENADE_SHADE) -> Dictionary:
	_ensure_resources()
	var cloud := DustCloud.new()
	cloud.top_level = true
	cloud.grow_move = SMOKE_ROLL
	cloud.grow_scale = SMOKE_ROLL * 1.2
	cloud.overshoot = false
	cloud.drift_growth = 1.5
	cloud.source = source  # die Dose (Physikkörper): neuer Rauch quillt, wo sie gerade liegt
	parent.add_child(cloud)
	cloud.global_position = pos
	var mouth := Vector3.UP * 0.15
	var feed_end := maxf(SMOKE_BUILD + 1.0, life - 8.0)
	for i in SMOKE_PUFFS:
		# Die ersten zwei Drittel bauen die Wolke auf, der Rest wird bis feed_end nachgeliefert
		var early := i < SMOKE_PUFFS * 2 / 3
		var delay := randf() * SMOKE_BUILD if early else randf_range(SMOKE_BUILD, feed_end)
		var angle := randf() * TAU
		# Früh herausgedrückter Rauch wird vom nachquellenden weiter nach außen geschoben
		var dist := radius * (randf_range(0.35, 0.9) if early else sqrt(randf()) * 0.7)
		var size := radius * randf_range(0.5, 0.8) * (1.0 - 0.3 * dist / radius)
		var spot := Vector3(cos(angle) * dist, size * 0.35 + randf() * radius * 0.15, sin(angle) * dist)
		var drift := Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.3, 1.2) + Vector3.UP * randf_range(0.2, 0.9)
		var fade_at := life - randf_range(1.0, 4.0)
		cloud.add_puff(mouth, spot, Vector3(size, size * 0.75, size), drift, delay, fade_at, randf_range(0.8, 1.0))
	cloud.commit(_res["puff_mesh"], _dust_material(smoke, shade), radius * 2.5)

	# Der zischende Strahl aus der Dose
	var jet := GPUParticles3D.new()
	jet.amount = 40
	jet.lifetime = 1.3
	jet.process_material = _res["smoke_jet_pm"]
	jet.draw_pass_1 = _smoke_jet_quad(smoke.lerp(Color.WHITE, 0.15))
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 8, 12))
	jet.top_level = true
	parent.add_child(jet)
	jet.global_position = pos + mouth
	jet.emitting = true

	# Grauer Dunst in der Wolke: baut sich mit ihr auf und vergeht mit ihr
	var fog_mat := ShaderMaterial.new()
	fog_mat.shader = GAS_SHADER
	fog_mat.set_shader_parameter("gas_color", smoke)
	fog_mat.set_shader_parameter("seed", randf() * 100.0)
	var volume := FogVolume.new()
	volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	volume.material = fog_mat
	volume.size = Vector3(radius * 2.2, radius * 0.9, radius * 2.2)
	volume.top_level = true
	parent.add_child(volume)
	volume.global_position = pos + Vector3.UP * radius * 0.3

	var tween := jet.create_tween()
	tween.set_parallel()
	tween.tween_method(func(v: float) -> void: fog_mat.set_shader_parameter("density", v), 0.0, 0.6, SMOKE_BUILD)
	tween.tween_method(func(v: float) -> void: fog_mat.set_shader_parameter("density", v), 0.6, 0.0, 3.0) \
		.set_delay(maxf(life - 3.0, SMOKE_BUILD))
	tween.tween_callback(func() -> void: jet.emitting = false).set_delay(feed_end)
	tween.tween_callback(volume.queue_free).set_delay(life + 0.5)
	tween.tween_callback(jet.queue_free).set_delay(life + 1.0)
	return {"jet": jet, "cloud": cloud}


## Dauerhafter Flammenstrahl (Flamer). Rückgabe: Partikelknoten; Richtung über global_transform setzen
## (Strahl geht entlang -Z), emitting schaltet ihn an/aus.
static func flame_emitter(parent: Node3D, _materials: MaterialLibrary, reach: float) -> GPUParticles3D:
	_ensure_resources()
	var particles := GPUParticles3D.new()
	particles.amount = 90
	particles.lifetime = 0.5
	particles.emitting = false
	particles.local_coords = false
	particles.process_material = _res["flame_pm"]
	particles.draw_pass_1 = _res["flame_quad"]
	particles.speed_scale = reach / 8.0 if reach > 2.0 else 1.0
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 30, 40))
	particles.top_level = true
	parent.add_child(particles)
	return particles


## RAKETENFAHNE (launcher). Drei Lagen, die erst zusammen eine Fahne ergeben:
##  1. DÜSENFLAMME – KEINE Partikel, sondern zwei gekreuzte, additive Karten AM Knoten. Ein Partikel, das
##     an der Düse kleben soll, müsste die Geschwindigkeit der Rakete erben: Bei 28 m/s ist jedes
##     emittierte Partikel nach 0,18 s schon 5 m hinten. Eine mitfliegende Fläche steht dagegen immer da,
##     wo sie hingehört. Gleiche Hauslehre wie laser_cone – nur ist es dort EIN zur Kamera gedrehtes Band,
##     hier sind es ZWEI gekreuzte Karten ENTLANG der Flugachse. Grund: Ein Billboard behält zwar seine
##     Fläche, wird von Godot aber in KAMERA-Achsen skaliert – ein langer Schubstrahl ließe sich damit gar
##     nicht entlang der Rakete strecken, er bliebe ein runder Fleck.
##  2. HEISSER KERN – dichte kleine Ballen, die hinter der Düse noch orange glühen und in 0,6 s grau
##     werden. Er schließt die Lücke zwischen Flamme und Fahne; ohne ihn ist die Fahne vorn eine
##     Perlenkette (Rechnung bei Config.ROCKET_CORE_AMOUNT).
##  3. KALTE FAHNE – große, graue Ballen, die Sekunden lang stehen bleiben. Sie leuchtet NICHT.
## Beide Partikel-Lagen laufen in WELTKOORDINATEN (local_coords = false) – nur dann bleibt der Rauch
## stehen und die Rakete zieht ihn hinter sich her. _emitter() setzt local_coords = true und ist für diese
## Fahne deshalb NICHT zu gebrauchen: Man bekäme einen mitfliegenden Klumpen.
## Der Knoten ist top_level und hängt NICHT am Geschoss – der Aufrufer führt ihn je Frame nach. Genau das
## lässt die Fahne den queue_free() des Geschosses beim Einschlag überleben.
static func rocket_trail(parent: Node3D, color: Color) -> Node3D:
	_ensure_resources()
	var holder := Node3D.new()
	holder.name = "RocketTrail"
	holder.top_level = true
	parent.add_child(holder)
	# Düsenflamme: außen weit und schwächer, innen schmal und heißer
	_flare(holder, color, Config.ROCKET_FLARE_GLOW, 1.0)
	_flare(holder, Color(1.0, 0.92, 0.78), Config.ROCKET_FLARE_GLOW * Config.ROCKET_FLARE_CORE,
		Config.ROCKET_FLARE_CORE_SIZE)
	# Heißer Kern: immer. Er ist klein, billig, und ohne ihn hat die Flamme keinen Anschluss.
	_trail_layer(holder, Config.ROCKET_CORE_AMOUNT, Config.ROCKET_CORE_LIFE, _res["rocket_core_pm"])
	# Kalte Fahne: nur solange das Budget reicht (dieselbe Mechanik wie MAX_FIRE_LIGHTS). Der Zähler hängt
	# am HOLDER, denn eine Fahne qualmt nach dem Einschlag noch drei Sekunden weiter und belegt so lange
	# Platz – am Geschoss gezählt, wäre das Budget wirkungslos.
	if _rocket_trails < Config.ROCKET_TRAIL_BUDGET:
		_rocket_trails += 1
		holder.tree_exiting.connect(func() -> void: _rocket_trails -= 1)
		_trail_layer(holder, Config.ROCKET_PLUME_AMOUNT, Config.ROCKET_PLUME_LIFE, _res["rocket_plume_pm"])
	if _rocket_lights < Config.ROCKET_MAX_LIGHTS:
		_rocket_lights += 1
		var glow := OmniLight3D.new()
		glow.name = "Schub"
		glow.light_color = color
		glow.light_energy = Config.ROCKET_LIGHT_ENERGY
		glow.omni_range = Config.ROCKET_LIGHT_RANGE
		glow.shadow_enabled = false
		glow.position = Vector3(0.0, 0.0, Config.ROCKET_FLARE_OFFSET)
		holder.add_child(glow)
		# Am LICHT gezählt, nicht am Holder: rocket_trail_release() löscht das Licht beim Einschlag, der
		# Holder lebt aber noch drei Sekunden. Hinge der Zähler am Holder, hätte ein einziger Schütze bei
		# Feuertakt 1,8 s nach zwei Schüssen alle vier Plätze dauerhaft besetzt, ohne dass ein Licht brennt.
		glow.tree_exiting.connect(func() -> void: _rocket_lights -= 1)
	return holder


## Eine Partikel-Lage der Raketenfahne, in Weltkoordinaten.
static func _trail_layer(holder: Node3D, amount: int, life: float, pm: ParticleProcessMaterial) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = life
	particles.randomness = 0.25
	particles.local_coords = false   # WICHTIG: der Rauch bleibt stehen, wo er entstanden ist
	particles.process_material = pm
	particles.draw_pass_1 = _res["smoke_ball"]
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Der Sichtbarkeitskasten liegt im LOKALEN System des Knotens und fliegt mit der Rakete mit; die
	# Partikel stehen dagegen in der Welt. Nach ROCKET_PLUME_LIFE liegt das älteste 28 x 3,0 = 84 m HINTEN
	# (+Z). Mit dem Kasten aus flame_emitter (40 x 30 x 40 m) wäre die halbe Fahne weg, sobald die Rakete
	# davonzieht. Wer speed oder die Lebensdauer erhöht, muss den Kasten mit erhöhen: speed x life + Reserve.
	particles.visibility_aabb = AABB(Vector3(-16.0, -14.0, -10.0), Vector3(32.0, 30.0, 110.0))
	holder.add_child(particles)
	particles.emitting = true
	return particles


## Eine Lage der Düsenflamme: zwei additive Karten entlang der Flugachse, um 90 Grad gekreuzt. Die Karte
## liegt IN der Flugachse und wird NICHT zur Kamera gedreht. Damit die waagerechte Karte aus der
## 50-Grad-Kamera nicht wegfällt, ist cull_mode abgeschaltet – man sieht ihre Rückseite, und ohne das wäre
## sie unsichtbar. Geflackert wird über die GRÖSSE, nie über die Helligkeit: Eine additive Fläche, die
## heller wird, brennt sofort zu Weiß aus, und das Material ist über _res GETEILT – eine
## Helligkeitsanimation ließe alle anderen Raketen mitflackern.
static func _flare(holder: Node3D, color: Color, glow: float, size: float) -> void:
	var key := "rocket_flare_%s_%s" % [color.to_html(), snappedf(glow, 0.01)]
	if not _res.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_color = Color(color.r * glow, color.g * glow, color.b * glow)
		mat.albedo_texture = _res["soft_tex"]
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.center_offset = Vector3(0.0, 0.5, 0.0)  # Fuß am Ursprung, wie beim Flammenblatt
		quad.material = mat
		_res[key] = quad
	var breit := Config.ROCKET_FLARE_WIDTH * size
	var lang := Config.ROCKET_FLARE_LENGTH * size
	# Die SPALTEN der Basis bilden die Karte ab: eigenes +Y -> Welt +Z, die Flamme zeigt also nach hinten.
	# Erste Karte waagerecht (die Kamera sieht sie unter 50 Grad), zweite um 90 Grad um die Flugachse.
	_flare_card(holder, _res[key], Basis(Vector3.RIGHT * breit, Vector3.BACK * lang, Vector3.DOWN), breit, lang)
	_flare_card(holder, _res[key], Basis(Vector3.UP * breit, Vector3.BACK * lang, Vector3.RIGHT), breit, lang)


static func _flare_card(holder: Node3D, mesh: Mesh, basis: Basis, breit: float, lang: float) -> void:
	var card := MeshInstance3D.new()
	card.mesh = mesh
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	card.transform = Transform3D(basis, Vector3(0.0, 0.0, Config.ROCKET_FLARE_OFFSET))
	holder.add_child(card)
	var flicker := card.create_tween().set_loops()
	flicker.tween_property(card, "scale", Vector3(0.86, 0.72, 1.0), 0.06)
	flicker.tween_property(card, "scale", Vector3(1.08, 1.18, 1.0), 0.05)


## AUFSCHLAG. Die Rakete verschwindet, die Fahne NICHT. Der Schub hört sofort auf (Düsenflamme und Licht
## gehören zum Triebwerk), der Rauch hört auf zu ENTSTEHEN – was schon in der Welt steht, lebt seine
## Lebensdauer zu Ende. Ohne das löschte der Einschlag die ganze Fahne im selben Frame wie die Explosion,
## also genau im spektakulärsten Moment.
static func rocket_trail_release(holder) -> void:
	if holder == null or not is_instance_valid(holder) or holder.has_meta("released"):
		return
	holder.set_meta("released", true)
	var longest := 0.0
	for child in holder.get_children():
		if child is GPUParticles3D:
			(child as GPUParticles3D).emitting = false
			longest = maxf(longest, (child as GPUParticles3D).lifetime)
		else:
			child.queue_free()   # Düsenflamme und Schublicht: mit dem Triebwerk vorbei
	var tween: Tween = holder.create_tween()   # holder ist absichtlich untypisiert (null-Pruefung oben)
	tween.tween_interval(longest + 0.3)
	tween.tween_callback(holder.queue_free)


## ABSCHUSS. Die Rakete startet ohne Beschleunigung mit vollem Tempo – ohne Startwolke begänne die Fahne
## als abgeschnittene Linie mitten in der Luft. Drei Dinge verdecken die Naht und geben dem Schuss Wucht:
## ein Blitz an der Mündung, eine kurze Stichflamme und der RÜCKSTRAHL des Rohres, eine graue Wolke nach
## hinten, die beim Schützen stehen bleibt und seine Stellung verrät – beim Launcher genau richtig so.
static func rocket_launch(parent: Node3D, muzzle: Vector3, dir: Vector3, color: Color) -> void:
	_ensure_resources()
	flash(parent, muzzle + dir * 0.6, color, Config.ROCKET_LAUNCH_FLASH, 7.0, 0.14)
	sphere(parent, muzzle + dir * 0.5, 0.12, 0.7, Color(1.0, 0.75, 0.4), 0.18, 3.2, 0.5)
	sparks(parent, muzzle + dir * 0.4, Color(1.0, 0.8, 0.45), 10, 6.0)
	var back := _one_shot(parent, muzzle - dir * 0.5, Config.ROCKET_LAUNCH_PUFFS, 1.7,
		_res["rocket_launch_pm"], _res["smoke_ball"], 1.0, 0.9)
	# Der Rückstrahl geht nach HINTEN: eigenes -Z auf -dir drehen. Zeigt die Rakete fast senkrecht (Drohne
	# über dem Schützen), ist -dir zur Hochachse parallel und Basis.looking_at bricht ab – dann eine andere
	# Hochachse nehmen, statt die Drehung wegzulassen.
	var up := Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
	back.global_transform = Transform3D(Basis.looking_at(-dir, up), muzzle - dir * 0.5)


## Flammen am Körper einer brennenden Figur (wandern mit), Glut und etwas Rauch. Rückgabe: Knoten zum Löschen.
## UMBAU 2026-09-23: Drei Flammen von 0,55 m Breite und 1,54 m Höhe standen alle auf den Füßen der Figur –
## aus der Spielkamera war der Mensch dahinter komplett verschwunden, ein orange leuchtender Klumpen. Jetzt
## sind es fünf SCHMALE Flammen (0,3 m), über die Körperhöhe verteilt (climb), sodass die Silhouette der
## Figur zwischen ihnen sichtbar bleibt – das ist der ganze Schrecken an einem brennenden Menschen.
## Dazu eine echte schwarze Rauchfahne: Sie steigt über dem Kopf auf und zieht mit.
static func burning(target: Node3D, _materials: MaterialLibrary) -> Node3D:
	_ensure_resources()
	var holder := Node3D.new()
	holder.name = "Burning"
	holder.position = Vector3.UP * 0.1
	target.add_child(holder)
	_flames(holder, 0.32, 5, 2.6, 1.3)
	# RAUCH UND GLUT BLEIBEN IN DER WELT STEHEN. _emitter setzt local_coords = true, damit ein Effekt mit
	# seinem Träger mitfährt – für Flammen am Körper ist das richtig, für RAUCH ist es falsch: Er hing an der
	# Figur, drehte sich mit ihr und rutschte mit, wenn sie lief. Eine Rauchfahne bleibt aber dort, wo sie
	# entstanden ist; erst dadurch zieht ein brennender Mensch eine SPUR hinter sich her. Mit
	# local_coords = false setzt der Emitter neue Partikel an seiner jeweiligen Weltposition ab und lässt sie
	# dort liegen. Gleiches gilt für die Glut: Funken fliegen nicht mit dem Kopf mit.
	var embers := _emitter(holder, 10, 1.1, _res["ember_rise_pm"], _res["ember_mesh"], 0.35)
	embers.local_coords = false
	var smoke := _emitter(holder, 10, 3.4, _res["fire_smoke_pm"], _res["soot_ball"], 0.42)
	smoke.position = Vector3.UP * 1.75
	smoke.local_coords = false
	var column := _emitter(holder, 5, 6.0, _res["fire_column_pm"], _res["soot_ball"], 0.5)
	column.position = Vector3.UP * 2.2
	column.local_coords = false
	# EIGENES LICHT. Eine brennende Figur hatte keines – nachts stand sie als dunkle Silhouette hinter ihren
	# eigenen Flammen, und das Feuer beleuchtete weder sie noch den Boden um sie herum. Sie ist die einzige
	# Lichtquelle, die sich BEWEGT, und genau daran erkennt man sie über die halbe Straße. Sie zählt ins
	# selbe Budget wie die Brände (MAX_FIRE_LIGHTS), sonst kostet ein Flammenwerfer im Gedränge zehn Lichter.
	if _fire_lights < MAX_FIRE_LIGHTS:
		_fire_lights += 1
		holder.tree_exiting.connect(func() -> void: _fire_lights -= 1)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.48, 0.14)
		light.light_energy = 1.6
		light.omni_range = 4.5
		light.shadow_enabled = false
		light.position = Vector3.UP * 0.9
		holder.add_child(light)
		var flicker := light.create_tween().set_loops()
		flicker.tween_property(light, "light_energy", 0.95, randf_range(0.07, 0.14))
		flicker.tween_property(light, "light_energy", 1.6, randf_range(0.09, 0.18))
	return holder


## Brennende Stelle am Boden, z. B. nach einem Bombardement oder neben einer großen Explosion.
static func ground_fire(parent: Node3D, pos: Vector3, _materials: MaterialLibrary, life: float) -> void:
	fire(parent, pos, randf_range(0.8, 1.2), life, true)


## Dauerfeuer (Gebäudebrand, Wrack, Schutthaufen, Bodenfeuer): züngelnde Flammen (fire_flame.gdshader),
## aufsteigende Glut, Rauchballen und – solange das Budget reicht – ein flackerndes Licht. size skaliert alles.
## Brennt life Sekunden (INF = bis extinguish), dann erlischt es.
## local: am Elternknoten befestigt (fährt z. B. mit einem Auto mit), sonst fest in der Welt.
## level: 2 Vollbrand (genau das Bild von heute), 1 Sparbrand, 0 Glut – siehe FEUERBUDGET ganz oben.
## Wer nichts angibt, bekommt den Vollbrand; der Feuer-Direktor stuft ihn danach nach Abstand zur Kamera
## um. Der Parameter steht AM ENDE, damit alle bestehenden Aufrufer unverändert gültig bleiben.
static func fire(parent: Node3D, pos: Vector3, size: float, life: float, with_light: bool, local := false,
		level := FIRE_LEVEL_FULL) -> Node3D:
	_ensure_resources()
	var holder := Node3D.new()
	holder.name = "Fire"
	parent.add_child(holder)
	if local:
		holder.position = pos
	else:
		holder.top_level = true
		holder.global_position = pos
	# BAUPLAN AM HOLDER. set_fire_level muss jeden Teil wiederfinden und die fehlenden nachbauen können,
	# ohne den Baum zu durchsuchen – und ohne zu raten, wie groß der Brand war und ob er ein Licht wollte.
	holder.set_meta("fire_size", size)
	holder.set_meta("fire_wants_light", with_light)
	level = clampi(level, FIRE_LEVEL_EMBER, FIRE_LEVEL_FULL)
	# DECKEL SCHON BEIM ENTSTEHEN, nicht erst beim nächsten Takt des Feuer-Direktors (0,25 s). Gemessen:
	# 200 ignite() in EINEM Bild (Kettenbrand einer Explosion im Werkhof) legten 38 Brände an – und alle
	# 38 waren bis zum nächsten Takt Vollbrand, obwohl der Deckel 20 ist. Ein Viertelsekunden-Ausreißer
	# über dem Budget ist genau der Ruckler, den das Budget verhindern soll. Der Direktor hebt die Stufe
	# für die Brände nahe der Kamera danach wieder an.
	if not _prewarming:
		if level == FIRE_LEVEL_FULL and _fire_full >= full_max:
			level = FIRE_LEVEL_LEAN
		if level == FIRE_LEVEL_LEAN and _fire_lean >= lean_max:
			level = FIRE_LEVEL_EMBER
	holder.set_meta("fire_level", level)
	_build_fire_parts(holder, level)
	if not _prewarming:
		_fires.append({"holder": holder, "size": size, "level": level,
			"born_frame": Engine.get_process_frames(), "level_ms": Time.get_ticks_msec(),
			"pos": holder.global_position, "dist": 0.0})
		if level == FIRE_LEVEL_FULL:
			_fire_full += 1
		elif level == FIRE_LEVEL_LEAN:
			_fire_lean += 1
		holder.tree_exiting.connect(func() -> void: _forget_fire(holder))
	if life < INF:
		var tween := holder.create_tween()
		tween.tween_interval(life)
		tween.tween_callback(func() -> void: extinguish(holder))
	return holder


## Baut die Teile eines Brandes für eine Stufe. Stufe 2 ist Zeile für Zeile das, was fire() vor dem Umbau
## gebaut hat – gleiche Reihenfolge, gleiche Zahlen: In Kameranähe soll das Bild identisch bleiben, gespart
## wird erst in den Stufen darunter.
static func _build_fire_parts(holder: Node3D, level: int) -> void:
	_ensure_resources()
	var size: float = float(holder.get_meta("fire_size", 1.0))
	if level <= FIRE_LEVEL_EMBER:
		_fire_glow(holder, size)
		return
	# Sparbrand: NUR die Hauptflamme. _flames baut die größte immer als i == 0 in die Mitte.
	var count := clampi(2 + int(size * 2.0), 3, 6) if level >= FIRE_LEVEL_FULL else 1
	var flames := _flames(holder, size, count, 2.0)
	for flame: MeshInstance3D in flames:
		_fire_range(flame, FIRE_RANGE_FLAME)
	holder.set_meta("fire_flames", flames)
	if level >= FIRE_LEVEL_FULL:
		_fire_haze(holder, size)
		_fire_embers(holder, size)
	_fire_smoke(holder, size, 1.0 if level >= FIRE_LEVEL_FULL else FIRE_LEAN_SMOKE)
	if level >= FIRE_LEVEL_FULL:
		_fire_column(holder, size)
		_fire_light(holder, size)


## Hitzeflimmern über den Flammen. attach() liefert null, wenn es im Grafik-Panel aus ist – die Meta wird
## trotzdem gesetzt, sonst versucht jedes Hochstufen es erneut.
static func _fire_haze(holder: Node3D, size: float) -> void:
	var haze := HeatHaze.attach(holder, Vector3.UP * 1.2 * size, 2.2 * size, 3.5 * size)
	if haze != null:
		_fire_range(haze, FIRE_RANGE_HAZE)
	holder.set_meta("fire_haze", haze)


## Aufsteigende Glutfunken.
static func _fire_embers(holder: Node3D, size: float) -> void:
	var embers := _emitter(holder, int(6 + size * 5), 1.6, _res["ember_rise_pm"], _res["ember_mesh"], size)
	_fire_range(embers, FIRE_RANGE_EMBER)
	holder.set_meta("fire_embers", embers)


## Brandrauch. ratio < 1 ist der Sparbrand (halb so viele neue Ballen, siehe FIRE_LEAN_SMOKE).
static func _fire_smoke(holder: Node3D, size: float, ratio: float) -> void:
	var smoke := _emitter(holder, int(8 + size * 5), 4.5, _res["fire_smoke_pm"], _res["soot_ball"], size)
	smoke.position = Vector3.UP * 1.6 * size
	smoke.local_coords = false    # bleibt stehen, wo er entstand (siehe burning)
	smoke.amount_ratio = ratio
	_fire_range(smoke, FIRE_RANGE_SMOKE)
	holder.set_meta("fire_smoke", smoke)


## RAUCHSÄULE: wenige, große, langsame Ballen weit über dem Feuer (siehe fire_column_pm). Sie kostet
## fünf bis zehn Partikel und macht aus dem Feuer einen Brand, den man über die halbe Straße sieht.
## Sie ist zugleich der größte Transparenz-Posten je Brand – deshalb der Schalter im Grafik-Panel.
static func _fire_column(holder: Node3D, size: float) -> void:
	if not fire_columns:
		holder.set_meta("fire_column", null)
		return
	var column := _emitter(holder, int(5 + size * 3), 7.5, _res["fire_column_pm"], _res["soot_ball"], size * 1.15)
	column.position = Vector3.UP * 3.2 * size
	column.local_coords = false
	column.add_to_group("fire_column")   # Grafik-Panel schaltet BESTEHENDE Säulen über die Gruppe
	_fire_range(column, FIRE_RANGE_COLUMN)
	holder.set_meta("fire_column", column)


## Flackerndes Feuerlicht, solange das Budget reicht (MAX_FIRE_LIGHTS, geteilt mit den brennenden Figuren).
static func _fire_light(holder: Node3D, size: float) -> void:
	if not bool(holder.get_meta("fire_wants_light", false)) or _fire_lights >= MAX_FIRE_LIGHTS:
		holder.set_meta("fire_light", null)
		return
	_fire_lights += 1
	var energy := clampf(1.3 * size, 0.8, 3.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = energy
	light.omni_range = 3.0 * size + 2.0
	light.shadow_enabled = false
	light.position = Vector3.UP * 0.8 * size
	holder.add_child(light)
	# AM LICHT GEZÄHLT, NICHT AM HOLDER – dieselbe Überlegung wie beim Schublicht der Rakete: Beim
	# Herunterstufen wird das Licht freigegeben, der Brand brennt aber weiter. Hinge der Zähler am Holder,
	# käme der Platz nie zurück, und nach ein paar Minuten hätte kein einziger Brand mehr Licht, obwohl
	# nur zehn Plätze existieren und keiner davon brennt.
	light.tree_exiting.connect(func() -> void: _fire_lights -= 1)
	var flicker := light.create_tween().set_loops()
	flicker.tween_property(light, "light_energy", energy * 0.6, randf_range(0.08, 0.16))
	flicker.tween_property(light, "light_energy", energy, randf_range(0.1, 0.2))
	holder.set_meta("fire_light", light)


## STUFE 0 – GLUT. Ein einziges additives Leuchtquad in Feuerfarbe: kein Licht, keine Partikel, KEIN TWEEN.
## Vorbild ist die Lichtlache (mesh_factory.light_pool) – "kein Licht, ein Quad, kostet keine Render-CPU".
## Bewusst ohne Flackern: 70 Glutbrände wären 70 Endlos-Tweens, die jedes Bild ein Lambda aufrufen, und
## genau diese Pro-Bild-Arbeit ist der Posten, den die Stufen einsparen sollen. Auf 200 m sieht das ohnehin
## niemand.
static func _fire_glow(holder: Node3D, size: float) -> void:
	var glow := MeshInstance3D.new()
	glow.name = "Glut"
	glow.mesh = _res["fire_glow_quad"]
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	glow.position = Vector3.UP * 0.6 * size   # Mitte der Flammen, nicht ihr Fuß
	glow.scale = Vector3.ONE * (1.7 * size)   # etwa die Fläche, die Flammen und Glut zusammen einnehmen
	_fire_range(glow, FIRE_RANGE_GLOW)
	holder.add_child(glow)
	holder.set_meta("fire_glow", glow)


## Sichtweite eines Feuerteils (Vorbild level_of_detail.gd _limit_mesh). Nur GeometryInstance3D kennt
## visibility_range_end: HeatHaze.attach kann null liefern, und ein OmniLight3D hat keine – dessen
## Reichweite regelt ohnehin schon das Lichtbudget.
static func _fire_range(part: Node, reach: float) -> void:
	if part is GeometryInstance3D:
		var geo := part as GeometryInstance3D
		geo.visibility_range_end = reach
		geo.visibility_range_end_margin = FIRE_RANGE_MARGIN


# ------------------------------------------------------------------------------
#  Umstufen
# ------------------------------------------------------------------------------

## Einen laufenden Brand auf eine andere Stufe setzen (2 Vollbrand, 1 Sparbrand, 0 Glut).
## Im Normalfall ruft das der Feuer-Direktor über retune_fires; einzeln ist es für Sonderfälle da.
static func set_fire_level(holder: Node3D, level: int) -> void:
	if holder == null or not is_instance_valid(holder) or not holder.has_meta("fire_size"):
		return
	var want := clampi(level, FIRE_LEVEL_EMBER, FIRE_LEVEL_FULL)
	for entry: Dictionary in _fires:
		if entry["holder"] == holder:
			_set_level(entry, want)
			return
	_switch_parts(holder, want)   # nicht im Register (Aufwärmbrand): umbauen, ohne Buchführung


## Einziger Schreiber von entry["level"]. Die Stufe steht doppelt – im Eintrag für die Verteilung und als
## Meta am Holder für das Umbauen – und wird deshalb auch nur hier und in _switch_parts fortgeschrieben.
static func _set_level(entry: Dictionary, level: int) -> void:
	if int(entry["level"]) == level:
		return
	var holder = entry["holder"]   # absichtlich untypisiert (Gültigkeitsprüfung in der nächsten Zeile)
	if not is_instance_valid(holder):
		return
	entry["level"] = level
	entry["level_ms"] = Time.get_ticks_msec()
	_switch_parts(holder, level)


## Teile umbauen. Beide Richtungen fassen NUR an, was sich wirklich ändert (Muster light_culler._set_all):
## Ein vollständiger Neuaufbau ließe die Hauptflamme jedes Mal wieder von Stärke 0 aufflackern, und das
## sieht man an der Grenze zwischen zwei Stufen als Zucken.
static func _switch_parts(holder: Node3D, level: int) -> void:
	var old: int = int(holder.get_meta("fire_level", FIRE_LEVEL_FULL))
	if old == level:
		return
	holder.set_meta("fire_level", level)
	# Ein Brand, der gerade ausgeht, wird NICHT mehr umgebaut: extinguish() lässt seine Partikel auslaufen
	# und blendet die Flammen ab – ein Nachbau mitten in dieser Blende bliebe für immer stehen.
	if holder.has_meta("extinguished"):
		return
	if old == FIRE_LEVEL_EMBER or level == FIRE_LEVEL_EMBER:
		# Die Glut hat mit den anderen Stufen kein einziges Teil gemeinsam: alles weg, alles neu.
		_free_fire_parts(holder)
		_build_fire_parts(holder, level)
	elif level == FIRE_LEVEL_LEAN:
		_lean_fire(holder)
	else:
		_full_fire(holder)


## 2 -> 1: Nebenflammen, Hitzeflimmern, Glut, Rauchsäule und Licht WIRKLICH FREIGEBEN. Nur visible = false
## würde Instanz und Partikelsystem im Renderer stehen lassen – und der Lichtplatz käme nie zurück.
static func _lean_fire(holder: Node3D) -> void:
	var flames: Array = holder.get_meta("fire_flames", [])
	for i in range(flames.size() - 1, 0, -1):   # Index 0 ist die Hauptflamme, sie bleibt stehen
		var flame = flames[i]
		if is_instance_valid(flame):
			flame.queue_free()
		flames.remove_at(i)   # dasselbe Array wie in der Meta (Arrays sind Verweise), kein set_meta nötig
	_drop_part(holder, "fire_haze")
	_drop_part(holder, "fire_embers")
	_drop_part(holder, "fire_column")
	_drop_part(holder, "fire_light")
	var smoke = _part(holder, "fire_smoke")
	if smoke != null and is_instance_valid(smoke):
		smoke.amount_ratio = FIRE_LEAN_SMOKE


## Ein gebauter Teil eines Brandes oder null. NICHT get_meta(key, null) benutzen: Godot kann einen
## Standardwert null nicht von "kein Standardwert" unterscheiden und meldet stattdessen einen Fehler
## ("The object does not have any 'meta' values with the key ..."). Gemessen: 339 Fehlerzeilen in einem
## Messlauf, alle aus den Stufenwechseln.
static func _part(holder: Node3D, key: String) -> Variant:
	return holder.get_meta(key) if holder.has_meta(key) else null


## 1 -> 2: die fehlenden Teile nachbauen. Die Hauptflamme lodert bereits, sie wird NICHT angefasst.
static func _full_fire(holder: Node3D) -> void:
	var size: float = float(holder.get_meta("fire_size", 1.0))
	var flames: Array = holder.get_meta("fire_flames", [])
	var count := clampi(2 + int(size * 2.0), 3, 6)
	if flames.size() < count:
		# NUR die fehlenden NEBENflammen (first = flames.size()). Ein zweiter Aufruf mit first = 0 baute
		# eine zweite Hauptflamme an dieselbe Stelle UND legte einen zweiten Aufloder-Tween darauf – zwei
		# Tweens, die dasselbe Quad bespielen, schreiben sich gegenseitig die Stärke um.
		for flame: MeshInstance3D in _flames(holder, size, count, 2.0, 0.0, flames.size()):
			_fire_range(flame, FIRE_RANGE_FLAME)
			flames.append(flame)
		holder.set_meta("fire_flames", flames)   # falls die Meta fehlte: sonst wäre die Liste verloren
	if _part(holder, "fire_haze") == null:
		_fire_haze(holder, size)
	if _part(holder, "fire_embers") == null:
		_fire_embers(holder, size)
	if _part(holder, "fire_column") == null:
		_fire_column(holder, size)
	if _part(holder, "fire_light") == null:
		_fire_light(holder, size)
	var smoke = _part(holder, "fire_smoke")
	if smoke != null and is_instance_valid(smoke):
		smoke.amount_ratio = 1.0


## Alle gebauten Teile eines Brandes freigeben (Stufenwechsel von oder zur Glut).
static func _free_fire_parts(holder: Node3D) -> void:
	var flames: Array = holder.get_meta("fire_flames", [])
	for flame in flames:
		if is_instance_valid(flame):
			flame.queue_free()
	flames.clear()   # clear statt "= []": das Feld ist typisiert, eine neue Liste liefe ins Leere
	for key: String in ["fire_haze", "fire_embers", "fire_smoke", "fire_column", "fire_light", "fire_glow"]:
		_drop_part(holder, key)


static func _drop_part(holder: Node3D, key: String) -> void:
	var part = _part(holder, key)   # untypisiert: ein freigegebener Knoten wäre kein gültiger Node3D
	if part != null and is_instance_valid(part):
		part.queue_free()
	holder.set_meta(key, null)


## Ein Brand verlässt den Baum: aus dem Register nehmen (Muster _scorches / _fire_lights).
static func _forget_fire(holder: Node3D) -> void:
	for i in range(_fires.size() - 1, -1, -1):
		var entry: Dictionary = _fires[i]
		if entry["holder"] == holder:
			var level: int = int(entry["level"])
			if level == FIRE_LEVEL_FULL:
				_fire_full -= 1
			elif level == FIRE_LEVEL_LEAN:
				_fire_lean -= 1
			_fires.remove_at(i)
			return


## DIE VERDRÄNGUNG. Einmal je FIRE_TICK vom Feuer-Direktor gerufen, eye ist der Kamera-Pivot.
## Die nächsten full_max Brände sind Vollbrände, die nächsten lean_max Sparbrände, der Rest Glut; über
## total_max geht der fernste ganz aus. Angefasst wird nur, wessen Stufe sich wirklich ändert.
static func retune_fires(eye: Vector3) -> void:
	if _fires.is_empty():
		return
	var now := Time.get_ticks_msec()
	var keep: Array[Dictionary] = []   # alles, was noch im Baum hängt
	var live: Array[Dictionary] = []   # davon das, was noch um Plätze mitspielt
	for entry: Dictionary in _fires:
		var holder = entry["holder"]   # untypisiert, siehe _drop_part
		if not is_instance_valid(holder) or not holder.is_inside_tree():
			continue
		keep.append(entry)
		# Wer schon ausgeht, belegt keinen Platz mehr und wird nicht mehr umgestuft. Ohne diese Zeile
		# zählte er bis zum Ende seiner 7,5 s Rauch gegen total_max und risse bei jedem Takt einen
		# weiteren Brand mit in den Überlauf.
		if holder.has_meta("extinguished"):
			continue
		var pos: Vector3 = holder.global_position   # Brände auf Autos und Wracks fahren mit
		entry["pos"] = pos
		entry["dist"] = eye.distance_to(pos)
		live.append(entry)
	if keep.size() != _fires.size():
		_fires = keep
	# Der nächste zuerst; bei genau gleichem Abstand hat der ÄLTERE den besseren Platz verdient.
	live.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = a["dist"]
		var db: float = b["dist"]
		if da == db:
			return int(a["born_frame"]) < int(b["born_frame"])
		return da < db)
	# ÜBERLAUF: Der fernste geht aus. Löschen statt Herunterstufen, weil auch ein Glutbrand noch ein
	# Eintrag, ein Knoten und ein Lebensdauer-Tween ist – bei 150 Bränden ist das die Grenze, hinter der
	# die Stadt nur noch verwaltet. Kurze Blende (1,2 s): Das passiert am fernen Bildrand.
	while live.size() > total_max:
		var far: Dictionary = live.pop_back()
		var holder = far["holder"]
		if is_instance_valid(holder):
			extinguish(holder, 1.2)
	var rank := 0
	for entry: Dictionary in live:
		var want := FIRE_LEVEL_EMBER
		if rank < full_max:
			want = FIRE_LEVEL_FULL
		elif rank < full_max + lean_max:
			want = FIRE_LEVEL_LEAN
		# GRENZBAND: die FIRE_BAND Plätze direkt hinter einem Deckel. NUR dort kann ein Brand durch eine
		# kleine Kamerabewegung hin- und herrutschen, und nur dort lohnt die Sperre. Wer weit dahinter
		# liegt, wird sofort heruntergestuft. Gemessen ohne diese Unterscheidung: Nach einer Kettenzündung
		# hingen 41 statt 20 Vollbrände NEUN Sekunden im Bild (134 Brände, 26,3 FPS) – und das sind genau
		# die Sekunden nach der Explosion, in denen der Spieler hinsieht.
		var band := (rank >= full_max and rank < full_max + FIRE_BAND) 			or (rank >= full_max + lean_max and rank < full_max + lean_max + FIRE_BAND)
		rank += 1
		var level: int = int(entry["level"])
		if want == level:
			continue
		# HERUNTERstufen im Grenzband erst nach der Sperre (FIRE_HOLD_MS), HINAUFstufen sofort: siehe dort.
		if want < level and band and now - int(entry["level_ms"]) < FIRE_HOLD_MS:
			continue
		_set_level(entry, want)
	# LICHTER NACHREICHEN, von nah nach fern. Das ist kein Luxus, sondern die Gegenbuchung zum
	# Herunterstufen: Ein Brand gibt sein Licht über light.tree_exiting frei, und das greift erst am ENDE
	# des Bildes. Der Brand, der im selben Takt hochgestuft wird, sieht den Platz also noch als belegt und
	# bliebe für immer dunkel, obwohl zehn Plätze frei herumliegen. Nebeneffekt, und zwar ein erwünschter:
	# Die zehn Feuerlichter wandern jetzt mit der Kamera zu den nächsten Bränden.
	if _fire_lights < MAX_FIRE_LIGHTS:
		for entry: Dictionary in live:
			if int(entry["level"]) != FIRE_LEVEL_FULL:
				break   # live ist nach Abstand sortiert – dahinter kommt nichts Näheres mehr
			var holder = entry["holder"]
			if not is_instance_valid(holder) or not bool(holder.get_meta("fire_wants_light", false)):
				continue
			if _part(holder, "fire_light") != null:
				continue
			_fire_light(holder, float(holder.get_meta("fire_size", 1.0)))
			if _fire_lights >= MAX_FIRE_LIGHTS:
				break
	_fire_full = 0
	_fire_lean = 0
	for entry: Dictionary in _fires:
		var level: int = int(entry["level"])
		if level == FIRE_LEVEL_FULL:
			_fire_full += 1
		elif level == FIRE_LEVEL_LEAN:
			_fire_lean += 1


## Für die Statuszeile des Grafik-Panels: wie viele Brände laufen und wie sie verteilt sind.
static func fire_stats() -> Dictionary:
	var total := _fires.size()
	return {"total": total, "full": _fire_full, "lean": _fire_lean,
		"ember": maxi(total - _fire_full - _fire_lean, 0)}


## count Flammenflächen unter holder, die größte in der Mitte; sie lodern in 0,5 s auf.
## climb > 0 verteilt die Flammen über die Höhe statt nur über die Grundfläche – das braucht eine brennende
## FIGUR: Ihre Flammen sollen an Beinen, Rumpf und Schultern sitzen, nicht alle am Boden stehen und sie
## als ein einziger Feuerball verschlucken.
## first > 0 überspringt die ersten Flammen: Damit baut das Hochstufen eines Sparbrandes NUR die fehlenden
## Nebenflammen nach, ohne eine zweite Hauptflamme (i == 0) auf die erste zu setzen.
## Rückgabe: die neu gebauten Flächen – der Aufrufer legt sie als Meta ab, damit er sie wiederfindet.
static func _flames(holder: Node3D, size: float, count: int, height: float, climb := 0.0,
		first := 0) -> Array[MeshInstance3D]:
	var flames: Array[MeshInstance3D] = []
	for i in range(first, count):
		var flame := MeshInstance3D.new()
		flame.mesh = _res["flame_sheet"]
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var main := i == 0
		var width := size * (1.0 if main else randf_range(0.45, 0.8))
		var tall := size * height * (1.0 if main else randf_range(0.5, 0.8))
		flame.scale = Vector3(width, tall, width)
		flame.extra_cull_margin = tall
		var angle := randf() * TAU
		var offset := 0.0 if main else randf_range(0.25, 0.6) * size
		flame.position = Vector3(cos(angle) * offset, 0.0 if main else randf() * climb, sin(angle) * offset)
		flame.set_meta("flame", true)
		holder.add_child(flame)
		flame.set_instance_shader_parameter("seed", randf() * 100.0)
		flame.set_instance_shader_parameter("strength", 0.0)
		flames.append(flame)
	if flames.is_empty():
		return flames   # nichts nachzubauen: sonst liefe ein Tween über eine leere Liste
	var tween := holder.create_tween()
	tween.tween_method(func(v: float) -> void: _set_flame_strength(flames, v), 0.0, 1.0, 0.5) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return flames


static func _set_flame_strength(flames: Array[MeshInstance3D], strength: float) -> void:
	for flame in flames:
		if is_instance_valid(flame):
			flame.set_instance_shader_parameter("strength", strength)


## Rauchfahne ohne Feuer (qualmendes Auto, verkohlte Figur). local: am Elternknoten befestigt.
static func smoke_plume(parent: Node3D, pos: Vector3, size: float, color := Color(0.08, 0.07, 0.07), local := true) -> GPUParticles3D:
	_ensure_resources()
	var key := "plume_pm_%s" % color.to_html()
	if not _res.has(key):
		var pm: ParticleProcessMaterial = _res["plume_pm"].duplicate()
		pm.color = color
		_res[key] = pm
	var smoke := _emitter(parent, 10, 4.0, _res[key], _res["smoke_ball"], size)
	if local:
		smoke.position = pos
	else:
		smoke.top_level = true
		smoke.global_position = pos
	return smoke


## Feuer oder Rauch ausgehen lassen (Partikel laufen aus, Licht erlischt) und danach entfernen.
static func extinguish(node: Node3D, fade := 2.0) -> void:
	if not is_instance_valid(node) or node.has_meta("extinguished"):
		return
	node.set_meta("extinguished", true)
	var longest := 0.0
	var parts: Array[Node] = [node]
	parts.append_array(node.get_children())
	for part in parts:
		if part is GPUParticles3D:
			part.emitting = false
			longest = maxf(longest, part.lifetime)
		elif part is Light3D:
			part.visible = false
	var flames: Array[MeshInstance3D] = []
	for part in parts:
		if part is MeshInstance3D and part.has_meta("flame"):
			flames.append(part)
	var tween := node.create_tween()
	if not flames.is_empty():
		tween.tween_method(func(v: float) -> void: _set_flame_strength(flames, v), 1.0, 0.0, minf(fade, 1.2))
	tween.tween_interval(maxf(fade, longest))
	tween.tween_callback(node.queue_free)


## Explosion an einer Gebäudewand: Betonstaub quillt heraus, Brocken fliegen von der Fassade weg.
static func wall_impact(parent: Node3D, pos: Vector3, normal: Vector3, size: float) -> void:
	_ensure_resources()
	_one_shot(parent, pos + normal * 0.5, int(10 + size * 5), 2.8, _res["smoke_pm"], _smoke_quad(DUST_COLOR), size * 0.6, 0.85).local_coords = true
	var chunks := _one_shot(parent, pos + normal * 0.3, int(8 + size * 5), 1.8, _res["debris_pm"], _res["debris_mesh"], size * 0.5, 1.0)
	var up := (normal + Vector3.UP * 0.5).normalized()
	chunks.global_transform.basis = Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * maxf(size * 0.5, 0.05))


## Einsturz eines Gebäudes: Staubwalzen rollen vom Fuß nach außen, eine Staubwolke steigt auf, Brocken
## prasseln an der Fassade herab (ihr Ursprung sinkt mit der Dachkante). Keine Explosion.
static func collapse_dust(parent: Node3D, base: Vector3, footprint: Vector2, height: float, duration: float) -> void:
	_ensure_resources()
	var s := maxf(footprint.x, footprint.y) / 3.0
	# Staub in vier Wellen, damit es nach einstürzendem Hochhaus aussieht und nicht nach Nebelmaschine:
	#   1. Bodenwalze  – quillt rundum aus dem Fuß und ROLLT in die Straßen (der Großteil)
	#   2. Aufsteigend – Staub, der aus der sinkenden Masse nach oben gedrückt wird
	#   3. Säule       – nach dem Aufprall steigt eine Wolke über dem Grundriss hoch (das Pilzbild)
	#   4. Nachwelle   – eine zweite, spätere Bodenwelle, die noch weiter hinausrollt
	# Die Menge hängt an Config.COLLAPSE_DUST; jeder Ballen ist eine durchsichtige Fläche, viele große
	# übereinander kosten Füllrate – deshalb die harte Obergrenze COLLAPSE_DUST_MAX.
	# EINE Wolke, EIN MultiMesh, EIN Material, EINE Schleife – siehe scripts/effects/dust_cloud.gd, dort
	# steht auch die Messung, die diesen Umbau ausgelöst hat.
	var cloud := DustCloud.new()
	cloud.top_level = true
	parent.add_child(cloud)
	cloud.global_position = base
	var half := footprint / 2.0
	var puff_scale := clampf(maxf(footprint.x, footprint.y) / 8.0, 0.8, 1.7)
	var amount: float = Config.COLLAPSE_DUST
	var reach: float = Config.COLLAPSE_DUST_REACH
	var fade_at: float = duration + Config.COLLAPSE_DUST_TIME
	var dust := Color(0.52, 0.5, 0.55)
	var dust_shade := Color(0.1, 0.09, 0.11)
	var budget: int = Config.COLLAPSE_DUST_MAX
	var sides := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]

	# 1. Bodenwalze: das ist der Staub, den man in Filmen die Straße hinunterrollen sieht
	var roll: int = mini(int(clampf((footprint.x + footprint.y) * 2.6 * amount, 36.0, 150.0)), budget)
	budget -= roll
	for i in roll:
		var delay := randf() * duration * 0.8
		var size := randf_range(0.9, 2.4) * puff_scale
		var normal: Vector3 = sides.pick_random()
		var tangent := normal.cross(Vector3.UP)
		var out := absf(normal.x) * half.x + absf(normal.z) * half.y
		var width := absf(tangent.x) * half.x + absf(tangent.z) * half.y
		var from: Vector3 = normal * out + tangent * randf_range(-width, width) + Vector3.UP * randf_range(0.3, 2.0)
		var spot: Vector3 = from + normal * randf_range(2.0, 8.0) * puff_scale \
			+ tangent * randf_range(-3.0, 3.0) + Vector3.UP * size * 0.35
		var drift: Vector3 = normal * randf_range(4.0, 11.0) * reach + tangent * randf_range(-2.0, 2.0) \
			+ Vector3.UP * randf_range(0.4, 2.0)
		cloud.add_puff(from, spot, Vector3(size, size * 0.8, size), drift, delay, fade_at + randf() * 3.0, PUFF_OPACITY)

	# 2. Aufsteigender Staub aus der sinkenden Masse
	var rising: int = mini(int(clampf(22.0 * amount, 16.0, 70.0)), maxi(budget, 0))
	budget -= rising
	for i in rising:
		var delay := randf() * duration * 0.9
		var size := randf_range(0.9, 2.2) * puff_scale
		var sink := 1.0 - pow(delay / maxf(duration, 0.01), 2.0)
		var from := Vector3(randf_range(-half.x, half.x), height * sink * randf_range(0.3, 0.9), randf_range(-half.y, half.y))
		var spot := from + Vector3.UP * randf_range(2.0, 5.0)
		var drift := Vector3(randf_range(-2.0, 2.0), randf_range(3.0, 7.0), randf_range(-2.0, 2.0))
		cloud.add_puff(from, spot, Vector3(size, size * 0.8, size), drift, delay, fade_at + randf() * 3.0, PUFF_OPACITY)

	# 3. Die Säule über dem Grundriss – sie steigt erst NACH dem Aufprall und gibt dem Einsturz seine Höhe
	var column: int = mini(int(clampf(16.0 * amount, 12.0, 55.0)), maxi(budget, 0))
	budget -= column
	for i in column:
		var delay := duration * randf_range(0.75, 1.0)
		var size := randf_range(1.2, 2.8) * puff_scale
		var from := Vector3(randf_range(-half.x, half.x) * 0.6, randf_range(1.0, 4.0), randf_range(-half.y, half.y) * 0.6)
		var spot := from + Vector3.UP * randf_range(5.0, 11.0)
		var drift := Vector3(randf_range(-3.0, 3.0), randf_range(6.0, 13.0), randf_range(-3.0, 3.0))
		cloud.add_puff(from, spot, Vector3(size, size, size), drift, delay, fade_at + 2.0 + randf() * 3.0, PUFF_OPACITY)

	# 4. Nachwelle: rollt später und flacher, dafür am weitesten – sie holt Figuren ein, die schon wegrennen
	var wave: int = mini(int(clampf(18.0 * amount, 12.0, 60.0)), maxi(budget, 0))
	for i in wave:
		var delay := duration * randf_range(0.9, 1.3)
		var size := randf_range(1.0, 2.6) * puff_scale
		var normal: Vector3 = sides.pick_random()
		var tangent := normal.cross(Vector3.UP)
		var out := absf(normal.x) * half.x + absf(normal.z) * half.y
		var width := absf(tangent.x) * half.x + absf(tangent.z) * half.y
		var from: Vector3 = normal * (out + 1.0) + tangent * randf_range(-width, width) + Vector3.UP * randf_range(0.2, 1.2)
		var spot: Vector3 = from + normal * randf_range(4.0, 10.0) * puff_scale + Vector3.UP * size * 0.3
		var drift: Vector3 = normal * randf_range(8.0, 18.0) * reach + Vector3.UP * randf_range(0.2, 1.4)
		cloud.add_puff(from, spot, Vector3(size, size * 0.7, size), drift, delay, fade_at + 3.0 + randf() * 3.0, PUFF_OPACITY)

	# Jetzt erst wird daraus ein MultiMesh. reach = wie weit die Bodenwalze rollt (feste Hülle, siehe dort).
	cloud.commit(_res["puff_mesh"], _dust_material(dust, dust_shade), maxf(footprint.x, footprint.y) * 0.5
		+ 20.0 * reach)

	var rain := _emitter(parent, 48, 1.6, _res["fall_debris_pm"], _res["debris_mesh"], s * 0.5)
	rain.local_coords = false  # Brocken sollen nicht mit der sinkenden Dachkante mitwandern
	rain.top_level = true
	rain.global_position = base + Vector3.UP * height
	# Der Tween hängt am ELTERNKNOTEN, nicht an der Wolke: Die Wolke räumt sich selbst weg, sobald ihr
	# letzter Ballen verschwunden ist (dust_cloud._process) – ein Tween an ihr stürbe mit ihr, und der
	# Trümmerregen bliebe für immer stehen. Das abschließende cloud.queue_free() entfällt aus demselben Grund.
	var tween := parent.create_tween()
	tween.tween_property(rain, "global_position:y", base.y + 1.0, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void: rain.emitting = false)
	tween.tween_interval(2.0)
	tween.tween_callback(rain.queue_free)
	if shake_callback.is_valid():
		shake_callback.call(clampf(0.4 + height * 0.03, 0.5, 1.6), base)


## Aufsteigende Heilpartikel um eine Figur.
static func heal_particles(target: Node3D, color: Color) -> void:
	_ensure_resources()
	var key := "heal_mesh_%s" % color.to_html()
	if not _res.has(key):
		_res[key] = _glow_box(0.07, color, 6.0)
	var particles := GPUParticles3D.new()
	particles.amount = 30
	particles.lifetime = 1.0
	particles.one_shot = true
	particles.explosiveness = 0.8
	particles.process_material = _res["heal_pm"]
	particles.draw_pass_1 = _res[key]
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position = Vector3.UP * 0.1
	target.add_child(particles)
	particles.emitting = true
	var tween := particles.create_tween()
	tween.tween_interval(1.6)
	tween.tween_callback(particles.queue_free)


# ==============================================================================
#  KÖRPER
# ==============================================================================

## Leuchtende Kugel, die von radius_from auf radius_to wächst und ausblendet.
static func sphere(parent: Node3D, center: Vector3, radius_from: float, radius_to: float, color: Color, life: float,
		intensity := 3.0, core := 0.35, hold := 0.0) -> MeshInstance3D:
	_ensure_resources()
	var mat := ShaderMaterial.new()
	mat.shader = SPHERE
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("core", core)
	var instance := MeshInstance3D.new()
	instance.mesh = _res["sphere_mesh"]
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.top_level = true
	parent.add_child(instance)
	instance.global_position = center
	instance.scale = Vector3.ONE * maxf(radius_from, 0.01)
	var tween := instance.create_tween()
	tween.tween_property(instance, "scale", Vector3.ONE * maxf(radius_to, 0.01), life * 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		tween.tween_interval(hold)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, life * 0.65)
	tween.tween_callback(instance.queue_free)
	return instance


# ==============================================================================
#  EXPLOSIONEN
# ==============================================================================

## Mehrstufige Explosion. quality: 1 = volles Programm, 0 = leichte Variante (für Dutzende gleichzeitig).
static func explosion(parent: Node3D, pos: Vector3, radius: float, materials: MaterialLibrary, color := Color(1.0, 0.5, 0.12), quality := 1) -> void:
	_ensure_resources()
	var s := radius / EXPLOSION_BASE_RADIUS
	var full := quality >= 1

	# 1) Blitz: gleißender Kern und Licht
	sphere(parent, pos + Vector3.UP * radius * 0.25, radius * 0.12, radius * 0.6, Color(1.0, 0.9, 0.7), 0.22, 7.0, 1.0)
	flash(parent, pos + Vector3.UP * (1.5 + radius * 0.3), Color(1.0, 0.6, 0.25), 20.0 + radius * 5.0, radius * 5.0, 0.9)
	if full:
		shadow_flash(parent, pos + Vector3.UP * (1.2 + radius * 0.25), Color(1.0, 0.72, 0.45), 26.0 + radius * 4.0, 1.1)

	# 2) Feuerball: viele Flammenwolken, die aufsteigen und von Weißgelb über Orange zu Dunkelrot verglühen
	_one_shot(parent, pos + Vector3.UP * radius * 0.2, 30 if full else 16, 1.1, _res["fireball_pm"], _res["fire_quad"], s, 0.95)
	sphere(parent, pos + Vector3.UP * radius * 0.35, radius * 0.25, radius * 0.95, color, 0.8, 2.6, 0.7)

	# 3) Druckwelle: durchsichtige Schale + Bodenring + die Krümmung des Bildes dahinter
	if full:
		shock_lens(parent, pos + Vector3.UP * radius * 0.35, radius * 8.0, 0.9, 0.16, 0.06)
	sphere(parent, pos + Vector3.UP * 0.3, radius * 0.3, radius * 1.8, Color(1.0, 0.75, 0.5), 0.4, 1.8, 0.0)
	ring(parent, pos, radius * 0.2, radius * 2.3, color, 0.55, 0.07)

	# 4) Funkenschweife
	_one_shot(parent, pos + Vector3.UP * 0.4, 40 if full else 18, 0.8, _res["streak_pm"], _res["streak_mesh"], s, 1.0)

	if full:
		# 5) Glut und Trümmer
		_one_shot(parent, pos + Vector3.UP * 0.5, 30, 2.2, _res["ember_pm"], _res["ember_mesh"], s, 0.9)
		_one_shot(parent, pos + Vector3.UP * 0.3, 14, 1.8, _res["debris_pm"], _res["debris_mesh"], s, 1.0)
		# 6) Rauchsäule – bleibt lange stehen (siehe SMOKE_LIFE_EXPLOSION)
		var column_smoke := _one_shot(parent, pos + Vector3.UP * radius * 0.4, 38, SMOKE_LIFE_EXPLOSION,
			_res["smoke_long_pm"], _smoke_quad(Color(0.08, 0.07, 0.07)), s, 0.55)
		column_smoke.speed_scale = 0.7
		_widen(column_smoke, radius * 2.0)
		# 7) Brandfleck
		scorch(parent, pos, radius * 1.1)
		# 8) Nachexplosionen und Brände bei großen Detonationen
		if radius >= 4.0 and parent.is_inside_tree():
			for k in 3:
				var offset := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * radius * randf_range(0.3, 0.7)
				var at := _beside(pos, offset)   # am Hang auf dem Boden neben pos, nicht auf dessen Höhe
				var timer := parent.get_tree().create_timer(randf_range(0.1, 0.45))
				timer.timeout.connect(func() -> void:
					if is_instance_valid(parent):
						explosion(parent, at, radius * 0.4, materials, color, 0))
			ground_fire(parent, _beside(pos, Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * radius * 0.4), materials, randf_range(4.0, 8.0))

	if shake_callback.is_valid():
		shake_callback.call(clampf(radius * 0.08, 0.05, 1.2), pos)


## IONENIMPULS (Ion Mine): eine elektrische Entladung statt eines Feuerballs. Der alte Impuls war ein
## dünner Ring, eine Fresnel-Blase und fünf 7-cm-Blitze, die in der Luft endeten – nach 0,7 s vorbei.
##   Kern:     weißblaue Kugel, 0,3 s, dazu ein blauer Lichtpuls mit zweimaligem Nachflackern
##   Kuppel:   wächst auf den Wirkungsradius, nur der Rand leuchtet und flirrt (rim_power, turbulence)
##   Boden:    schnelle helle Welle, langsame breite Welle, weiches Nachglühen, Bildkrümmung
##   Bögen:    Entladungen kriechen in vier Wellen über den Boden (0 / 0,12 / 0,3 / 0,5 s) und knistern
##             nach, dazu Bögen hinauf in die Kuppel; blaue Funken
## Kein Rauch, kein Brandfleck: Ein EMP brennt nicht. Die Bögen zu den Getroffenen zeichnet combat.gd.
## Leuchtenergien: dünne Linien dürfen hell sein, das große Nachglühen bleibt unter 2 (Look-Regel).
static func ion_pulse(parent: Node3D, pos: Vector3, radius: float, color: Color) -> void:
	_ensure_resources()
	var hot := color.lerp(Color(0.85, 0.95, 1.0), 0.6)  # weißblauer Kern der Entladung
	# 1) Kern und Licht
	sphere(parent, pos + Vector3.UP * 0.5, 0.2, radius * 0.3, hot, 0.3, 4.0, 1.0)
	flash(parent, pos + Vector3.UP * 1.5, color, 24.0, radius * 4.5, 0.6, true)
	# 2) Energiekuppel: dünner, flirrender Rand, innen fast durchsichtig
	var dome := sphere(parent, pos, 0.5, radius, color, 0.9, 2.4, 0.08, 0.1)
	var dome_mat: ShaderMaterial = dome.material_override
	dome_mat.set_shader_parameter("rim_power", 4.0)
	dome_mat.set_shader_parameter("turbulence", 0.7)
	# 3) Bodenwellen, Nachglühen, Krümmung
	ring(parent, pos, 0.3, radius * 1.05, color, 0.28, 0.05)
	ring(parent, pos, 0.5, radius * 1.5, color, 0.85, 0.18)
	ring(parent, pos, radius * 0.05, radius * 0.5, color * 0.15, 1.2, 0.95)
	shock_lens(parent, pos + Vector3.UP, radius * 6.0, 0.6, 0.14)
	# 4) Funken und Bögen
	sparks(parent, pos + Vector3.UP * 0.4, hot, 36, 16.0)
	_ion_arcs(parent, pos, radius, hot, 10, 0.3, 1.0)
	for k in 4:
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.35, 1.0), randf_range(-1.0, 1.0)).normalized()
		lightning(parent, pos + Vector3.UP * 0.35, pos + dir * radius * 0.9, color, 0.3, 2, 0.1)
	# 5) Nachknistern: weitere Bogenwellen, jede kürzer und kleiner; die ersten beiden flackern das Licht an
	if parent.is_inside_tree():
		for wave: Array in [[0.12, 7, 0.25, 0.9, true], [0.3, 5, 0.2, 0.75, true], [0.5, 3, 0.15, 0.6, false]]:
			var timer := parent.get_tree().create_timer(wave[0])
			timer.timeout.connect(func() -> void:
				if not is_instance_valid(parent):
					return
				_ion_arcs(parent, pos, radius, hot, wave[1], wave[2], wave[3])
				if wave[4]:
					flash(parent, pos + Vector3.UP * 1.2, color, 10.0, radius * 3.0, 0.12, true))
	# 6) Kamera: kurzer Stoß und ein Summen
	if shake_callback.is_valid():
		shake_callback.call(0.45, pos)
	if rumble_callback.is_valid():
		rumble_callback.call(0.15, 0.8, pos)


## Bogenentladungen vom Kern über den Boden nach außen (bolt: wenige harte Knicke, heller Kern mit Hof).
## reach: Anteil des Radius, bis zu dem die Bögen höchstens reichen.
static func _ion_arcs(parent: Node3D, pos: Vector3, radius: float, color: Color, count: int, life: float, reach: float) -> void:
	var start := pos + Vector3.UP * 0.35
	for k in count:
		var a := TAU * (float(k) + randf() * 0.8) / float(count)
		var end := _beside(pos, Vector3(cos(a), 0.0, sin(a)) * radius * reach * randf_range(0.55, 1.0)) + Vector3.UP * 0.15
		bolt(parent, start, end, color, life, 0.45, 0.12, 1)


## Atombombe: Lichtblitz, riesiger Feuerball, Atompilz (Säule + Hut), mehrere Druckwellen, Nachexplosionen.
static func nuke(parent: Node3D, pos: Vector3, radius: float, materials: MaterialLibrary) -> void:
	_ensure_resources()
	var s := radius / EXPLOSION_BASE_RADIUS
	flash(parent, pos + Vector3.UP * 12.0, Color(1.0, 0.9, 0.75), 90.0, radius * 7.0, 3.0, true)
	# Der harte Schatten kommt vom Boden her, nicht aus 12 m Höhe: so werfen Figuren und Laternen lange
	# Schlagschatten durch die Strasse statt kurzer Flecken unter sich.
	# LÄNGER ALS DER BLITZ. Der grosse Blitz (90 Energie, 112 m) flutet die Strasse drei Sekunden lang weiss –
	# währenddessen ist von Schatten nichts zu sehen. Der Schattenwerfer hält deshalb länger durch: Erst
	# weisst es aus, dann schälen sich die harten Schlagschatten heraus, dann gehen auch die.
	shadow_flash(parent, pos + Vector3.UP * 3.0, Color(1.0, 0.94, 0.82), 120.0, 4.2)
	sphere(parent, pos + Vector3.UP * 4.0, 1.0, radius * 1.0, Color(1.0, 1.0, 0.9), 1.0, 14.0, 1.0)
	sphere(parent, pos + Vector3.UP * 6.0, 2.0, radius * 0.85, Color(1.0, 0.55, 0.15), 3.5, 4.0, 0.8, 1.0)
	_one_shot(parent, pos + Vector3.UP * 2.0, 70, 2.4, _res["fireball_pm"], _res["fire_quad"], s * 0.9, 0.9)

	# Atompilz als echte Form (nuke_cloud.gd): Säule mit Fuß, Hut als Wirbelring. Vorher zwei Partikelsysteme
	# (stem_pm/cap_pm), aus denen nie ein Pilz wurde. Dazu ein langes, schwaches Glutlicht unter dem Hut, das
	# die Dächer ringsum orange anstrahlt, solange der Pilz glüht.
	NukeCloud.spawn(parent, pos, radius)
	flash(parent, pos + Vector3.UP * radius * 1.4, Color(1.0, 0.5, 0.18), 7.0, radius * 6.0, 11.0, true)
	# Der Rauchschleier um den Hut kommt erst, wenn der Hut oben ist (sonst schwebt Rauch vor dem Pilz)
	if parent.is_inside_tree():
		var pall_timer := parent.get_tree().create_timer(NukeCloud.GROW_TIME * 0.7)
		pall_timer.timeout.connect(func() -> void:
			if not is_instance_valid(parent):
				return
			var smoke_cap := _one_shot(parent, pos + Vector3.UP * radius * 2.1, 85, SMOKE_LIFE_NUKE,
				_res["smoke_long_pm"], _smoke_quad(Color(0.12, 0.1, 0.1)), s * 1.5, 0.3)
			smoke_cap.speed_scale = 0.5
			_widen(smoke_cap, radius * 5.0))

	# Die Krümmung der Atombombe: erst zieht es den Kern zusammen, dann rast der Ring nach aussen
	# Beide Ringe laufen bis zum Rand der Druckwelle (shockwave.gd: 4,5 × Radius in 2,2 s) – die Front, die dort Personen, Wagen
	# und Müll wegschleudert, ist also im Bild sichtbar.
	shock_lens(parent, pos + Vector3.UP * 6.0, radius * 9.0, 2.4, 0.30, 0.22)
	# Druckwellen am Boden, Staubring, Trümmer
	ring(parent, pos, 1.0, radius * 4.5, Color(1.0, 0.85, 0.6), 2.2, 0.04)
	ring(parent, pos, 1.0, radius * 1.6, Color(1.0, 0.5, 0.2), 0.8, 0.09)
	_widen(_one_shot(parent, pos + Vector3.UP * 0.5, 50, SMOKE_LIFE_DUST_RING, _res["dust_ring_pm"],
		_smoke_quad(Color(0.16, 0.13, 0.12)), s * 0.8, 1.0), radius * 3.0)
	_one_shot(parent, pos + Vector3.UP, 80, 1.2, _res["streak_pm"], _res["streak_mesh"], s * 0.7, 1.0)
	_one_shot(parent, pos + Vector3.UP, 60, 2.8, _res["ember_pm"], _res["ember_mesh"], s * 0.6, 0.9)
	_one_shot(parent, pos + Vector3.UP, 40, 2.5, _res["debris_pm"], _res["debris_mesh"], s * 0.6, 1.0)
	scorch(parent, pos, radius * 1.3)

	if parent.is_inside_tree():
		for k in 8:
			var offset := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * radius * randf_range(0.3, 0.9)
			var at := _beside(pos, offset)
			var timer := parent.get_tree().create_timer(randf_range(0.2, 1.6))
			timer.timeout.connect(func() -> void:
				if is_instance_valid(parent):
					explosion(parent, at, randf_range(2.5, 4.5), materials, Color(1.0, 0.5, 0.12), 0))
		for k in 6:
			var fire_pos := _beside(pos, Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * radius * 0.7)
			ground_fire(parent, fire_pos, materials, randf_range(8.0, 14.0))
	if shake_callback.is_valid():
		shake_callback.call(2.0, pos)


## Dunkler Brandfleck am Boden (Decal). Bleibt liegen; bei zu vielen verschwindet der älteste.
static func scorch(parent: Node3D, pos: Vector3, radius: float) -> void:
	_ensure_resources()
	var decal := Decal.new()
	decal.texture_albedo = _res["scorch_tex"]
	decal.size = Vector3(radius * 2.2, 4.0, radius * 2.2)
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.top_level = true
	parent.add_child(decal)
	decal.global_position = pos + Vector3.UP * 0.5
	_lay_on_ground(decal, pos, randf() * TAU)   # am Hang in dessen Neigung (sonst: nur gedreht)
	_scorches.append(decal)
	decal.tree_exiting.connect(func() -> void: _scorches.erase(decal))
	while _scorches.size() > MAX_SCORCH_DECALS:
		var oldest: Decal = _scorches.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## KRATER (Wunsch 2026-09-25: "warum gibt es an der Stelle keinen Krater?"). Vorher blieb nur der flache
## Brandfleck (scorch). Jetzt ein Decal mit eigener Albedo-, Normal- und Glut-Textur (einmal erzeugt, siehe
## _crater_textures): verkohlte Mulde, hellerer aufgeworfener Rand, dunkle Auswurfstrahlen, Glut in den Rissen,
## die über CRATER_EMBER_TIME erlischt – dazu Brocken am Rand (EIN MultiMesh je Krater, keine Kollision).
## radius = Radius bis zum Rand in Metern; das Decal reicht mit den Auswurfstrahlen doppelt so weit.
## Ein neuer Krater auf einem alten ersetzt ihn und wird etwas größer (Kette aus mehreren Ladungen).
static func crater(parent: Node3D, pos: Vector3, radius: float) -> void:
	_ensure_crater()
	for old in _craters.duplicate():
		if not is_instance_valid(old):
			continue
		var old_r: float = old.get_meta("crater_radius", 0.0)
		if Vector2(old.global_position.x - pos.x, old.global_position.z - pos.z).length() < maxf(radius, old_r) * 0.7:
			radius = minf(maxf(radius, old_r) * 1.12, CRATER_MAX_RADIUS)
			_craters.erase(old)
			old.queue_free()
	var variant := randi() % CRATER_VARIANTS
	var decal := Decal.new()
	decal.texture_albedo = _res["crater_albedo_%d" % variant]
	decal.texture_normal = _res["crater_normal_%d" % variant]
	decal.texture_emission = _res["crater_ember_%d" % variant]
	decal.emission_energy = CRATER_EMBER_ENERGY
	decal.size = Vector3(radius * 4.0, 1.6, radius * 4.0)
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.sorting_offset = 1.0  # über dem Brandfleck derselben Explosion
	decal.cull_mask = 1 | (1 << (Config.INTERIOR_VISUAL_LAYER - 1)) | (1 << (Config.UNDERGROUND_VISUAL_LAYER - 1))  # auch auf Etagen- und Kellerböden (wie Marks)
	decal.top_level = true
	decal.set_meta("crater_radius", radius)
	parent.add_child(decal)
	decal.global_position = pos + Vector3.UP * 0.5
	# Am Hang in dessen Neigung: 1,6 m Decal-Dicke reichen bei 20 % Gefälle nur für 4 m – ein großer Krater (bis
	# radius * 2 = 8 m) verlöre sonst bergauf und bergab seinen Rand. Wall und Brocken hängen am Decal und kippen mit.
	_lay_on_ground(decal, pos, randf() * TAU)
	var tween := decal.create_tween()
	tween.tween_property(decal, "emission_energy", 0.0, CRATER_EMBER_TIME).set_ease(Tween.EASE_IN)
	# AUFGEWORFENER RAND ALS GEOMETRIE: Das Decal allein war im Nachtbild unsichtbar (dunkle Mulde auf dunklem
	# Asphalt unter dem schwarzen Brandfleck). Ein echter Wall fängt Licht und bekommt die Umrisslinie des
	# Post-Process – so liest sich der Krater auch von oben. Geteilte Varianten, je Krater nur skaliert.
	var wall := MeshInstance3D.new()
	wall.mesh = _res["crater_rim_%d" % (randi() % CRATER_VARIANTS)]
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.position = Vector3(0.0, -0.5, 0.0)  # das Decal hängt 0,5 m über dem Boden
	wall.rotation.y = randf() * TAU
	wall.scale = Vector3(radius, clampf(radius * 0.14, 0.12, 0.4), radius)
	decal.add_child(wall)
	# Brocken: große auf dem Wall, kleinere verstreut davor und ein paar in der Mulde
	var count := clampi(int(radius * 11.0), 10, 32)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _res["rubble_mesh"]
	mm.instance_count = count
	var chunk := clampf(radius / 2.0, 0.5, 1.3)
	for i in count:
		var a := randf() * TAU
		var band := randf()
		var d := radius * (randf_range(0.2, 0.7) if band < 0.15 else (randf_range(0.85, 1.25) if band < 0.6 else randf_range(1.25, 2.2)))
		var big := 1.6 if band >= 0.15 and band < 0.6 else 1.0
		var size := Vector3(randf_range(0.12, 0.4), randf_range(0.06, 0.2), randf_range(0.1, 0.35)) * chunk * big
		var basis := Basis.from_euler(Vector3(randf_range(-0.6, 0.6), randf() * TAU, randf_range(-0.6, 0.6))).scaled(size)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * d, size.y * 0.3 - 0.5, sin(a) * d)))
	var rubble := MultiMeshInstance3D.new()
	rubble.multimesh = mm
	rubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.add_child(rubble)  # hängt am Decal: fällt es aus dem Budget, gehen die Brocken mit
	_craters.append(decal)
	decal.tree_exiting.connect(func() -> void: _craters.erase(decal))
	while _craters.size() > MAX_CRATERS:
		var oldest: Decal = _craters.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## Kratertexturen und Brocken-Mesh, einmal je Programmlauf (prewarm, damit die erste Explosion nicht hakt).
static func _ensure_crater() -> void:
	if _res.has("rubble_mesh"):
		return
	for v in CRATER_VARIANTS:
		var textures := _crater_textures(CRATER_TEX_SIZE, 1000 + v * 77)
		_res["crater_albedo_%d" % v] = textures[0]
		_res["crater_normal_%d" % v] = textures[1]
		_res["crater_ember_%d" % v] = textures[2]
	# Bruch von Asphalt und Beton: heller als der Belag, sonst verschwindet er im Nachtbild
	var rubble_mat := StandardMaterial3D.new()
	rubble_mat.albedo_color = Color(0.44, 0.42, 0.39)
	rubble_mat.roughness = 1.0
	for v in CRATER_VARIANTS:
		_res["crater_rim_%d" % v] = _crater_rim_mesh(2000 + v * 31, rubble_mat)
	var box := BoxMesh.new()
	box.material = rubble_mat
	_res["rubble_mesh"] = box


## Aufgeworfener Kraterrand für Radius 1 und Höhe 1 (der Krater skaliert ihn): ein unregelmäßiger Ring aus
## flach schattierten Facetten – Innenhang, Kamm, Außenhang –, der Kamm mal höher, mal fast eingebrochen.
## Godot zeichnet Dreiecke im UHRZEIGERSINN als Vorderseite; _rim_tri ordnet jedes Dreieck danach und gibt
## ihm die Flächennormale in Richtung des Hangs.
static func _crater_rim_mesh(seed_value: int, mat: Material) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.8
	const SEGMENTS := 40
	var inner: Array[Vector3] = []
	var crest: Array[Vector3] = []
	var outer: Array[Vector3] = []
	for i in SEGMENTS:
		var a := TAU * float(i) / SEGMENTS
		var dir := Vector3(cos(a), 0.0, sin(a))
		var n1 := noise.get_noise_2d(cos(a) * 2.5, sin(a) * 2.5)
		var n2 := noise.get_noise_2d(cos(a) * 7.0 + 30.0, sin(a) * 7.0)
		inner.append(dir * (0.76 + 0.06 * n2) + Vector3.DOWN * 0.08)
		crest.append(dir * (1.0 + 0.07 * n1) + Vector3.UP * clampf(0.75 + 0.45 * n1 + 0.35 * n2, 0.15, 1.2))
		outer.append(dir * (1.3 + 0.12 * n2) + Vector3.DOWN * 0.08)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var j := (i + 1) % SEGMENTS
		var radial := (crest[i] + crest[j]) * 0.5
		radial.y = 0.0
		radial = radial.normalized()
		var in_hint := -radial + Vector3.UP
		var out_hint := radial + Vector3.UP
		_rim_tri(st, inner[i], crest[i], crest[j], in_hint)
		_rim_tri(st, inner[i], crest[j], inner[j], in_hint)
		_rim_tri(st, crest[i], outer[i], outer[j], out_hint)
		_rim_tri(st, crest[i], outer[j], crest[j], out_hint)
	st.set_material(mat)
	return st.commit()


static func _rim_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	if (b - a).cross(c - a).dot(hint) > 0.0:
		var swap_tmp := b
		b = c
		c = swap_tmp
	var normal := -(b - a).cross(c - a).normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.add_vertex(p)


## Albedo, Normalen und Glut eines Kraters. Höhenprofil über dem normierten Radius r (0 Mitte, 1 Rand der
## Textur): Mulde bis zum Rand bei ~0,45 (Rand unregelmäßig über ein Winkelrauschen), Wulst knapp dahinter,
## außen Auswurfstrahlen. Die Normalen kommen aus dem Höhengefälle (Decal-Konvention: Bild-x = lokales X,
## Bild-y = lokales Z, beides im Tangentenraum).
static func _crater_textures(n: int, seed_value: int) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.09
	var angular := FastNoiseLite.new()
	angular.seed = seed_value + 1
	angular.frequency = 0.9
	var cracks := FastNoiseLite.new()
	cracks.seed = seed_value + 2
	cracks.frequency = 0.05
	var half := n * 0.5
	var height := PackedFloat32Array()
	height.resize(n * n)
	var albedo := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var ember := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var wobble := angular.get_noise_2d(cos(ang) * 4.0, sin(ang) * 4.0)
			var rim := 0.45 * (1.0 + 0.12 * wobble)
			var grit := noise.get_noise_2d(x, y)
			var h := 0.0
			if r < rim:
				var q := r / rim
				h = -1.0 + q * q + grit * 0.12
			h += 0.35 * exp(-pow((r - rim * 1.12) / 0.07, 2.0))
			if r >= rim:
				h += grit * 0.05
			height[y * n + x] = h
			# Farbe und Deckkraft
			var rays := clampf(angular.get_noise_2d(cos(ang) * 9.0, sin(ang) * 9.0) * 1.6 + 0.2, 0.0, 1.0)
			var col: Color
			var alpha: float
			if r < rim:
				var soot := 0.025 + 0.03 * (r / rim) + maxf(grit, 0.0) * 0.1
				col = Color(soot * 1.1, soot, soot * 0.9)
				alpha = 1.0
			elif r < rim * 1.3:
				var g := 0.38 + grit * 0.08
				col = Color(g, g * 0.97, g * 0.93)
				alpha = 1.0
			else:
				# Auswurf: heller Staub und Splitt in Strahlen, dazwischen dunkle Rußzungen – auf dunklem Asphalt
				# liest sich nur das Helle, der Ruß allein verschwand im Brandfleck
				var out := clampf((r - rim * 1.3) / (1.0 - rim * 1.3), 0.0, 1.0)
				var dusty := rays > 0.45
				var g2 := (0.34 + grit * 0.06) if dusty else 0.05
				col = Color(g2, g2 * 0.96, g2 * 0.9)
				alpha = clampf((0.85 if dusty else 0.5) * pow(1.0 - out, 1.4) * (0.75 + grit * 0.5), 0.0, 1.0)
			albedo.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
			# Glut: schmale Risse in der Mulde, zur Mitte hin heller
			var crack := absf(cracks.get_noise_2d(x, y))
			var hot := 0.0
			if r < rim * 0.95 and crack < 0.05:
				hot = (1.0 - crack / 0.05) * (1.0 - r / rim) * 1.4
			hot += maxf(0.0, 0.35 - r / rim) * 1.2  # glühender Kern
			ember.set_pixel(x, y, Color(clampf(hot, 0.0, 1.0), clampf(hot * 0.32, 0.0, 1.0), clampf(hot * 0.05, 0.0, 1.0), 1.0))
	var normal := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var strength := 6.0
	for y in n:
		for x in n:
			var hx := height[y * n + mini(x + 1, n - 1)] - height[y * n + maxi(x - 1, 0)]
			var hy := height[mini(y + 1, n - 1) * n + x] - height[maxi(y - 1, 0) * n + x]
			var nrm := Vector3(-hx * strength, -hy * strength, 1.0).normalized()
			normal.set_pixel(x, y, Color(nrm.x * 0.5 + 0.5, nrm.y * 0.5 + 0.5, nrm.z * 0.5 + 0.5, 1.0))
	return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal),
		ImageTexture.create_from_image(ember)]


## Gibt die statischen Ressourcen frei (beim Beenden).
static func release() -> void:
	_res.clear()
	NukeCloud.release()
	shake_callback = Callable()
	# Auch das Grollen: Beide Rückrufe sind Lambdas aus combat.gd. Ein statischer Callable, der nach dem Abbau des
	# Szenenbaums noch ein Lambda hält, ließ Godot beim Herunterfahren abstürzen (Segmentation fault, Exit 139 bei
	# jedem Beenden, gemessen mit --quit-after 2; ohne die Rückrufe Exit 0).
	rumble_callback = Callable()
	_active_lights = 0
	_shadow_lights = 0   # wurden bisher nicht zurückgesetzt – dieselbe Lücke, hier gleich mitgeschlossen
	_shock_lenses = 0
	_wakes = 0
	_scorches.clear()
	_fades.clear()
	_idle.clear()
	if is_instance_valid(_ticker):
		_ticker.queue_free()   # sonst liefe im nächsten Auftrag ein zweiter Ticker mit (doppelt schnelles Ausblenden)
	_ticker = null
	_fire_lights = 0
	_rocket_trails = 0
	_rocket_lights = 0
	# FEUERBUDGET. Das Register hält KNOTEN: Bliebe es stehen, überlebte ein Verweis auf den abgebauten
	# Szenenbaum das Herunterfahren – genau der Absturz, den der Kommentar über rumble_callback beschreibt.
	_fires.clear()
	_fire_full = 0
	_fire_lean = 0
	eye_position = Vector3.INF
	full_max = FIRE_FULL_MAX
	lean_max = FIRE_LEAN_MAX
	total_max = FIRE_TOTAL_MAX
	fire_columns = true


## Alle Effekte einmal unsichtbar unter der Stadt abspielen, damit Godot die Shader schon beim Start
## übersetzt – sonst ruckelt die erste Explosion eines Gefechts.
static func prewarm(parent: Node3D, materials: MaterialLibrary) -> void:
	_ensure_resources()
	# Die Aufwärmbrände gehören NICHT ins Feuerregister: Sie liegen 80 m unter der Stadt und leben 0,3 s.
	# Der Direktor gäbe ihnen beim ersten Takt einen Vollbrand-Platz und stufte einen Knoten um, der sich
	# im selben Moment selbst freigibt.
	_ensure_crater()  # Kratertexturen jetzt erzeugen, nicht bei der ersten Explosion
	_prewarming = true
	var pos := Vector3(0.0, -80.0, 0.0)
	for key: String in _res.keys():
		if _res[key] is ParticleProcessMaterial:
			for draw: String in ["fire_quad", "streak_mesh", "ember_mesh", "debris_mesh", "flame_quad", "smoke_ball"]:
				_one_shot(parent, pos, 2, 0.2, _res[key], _res[draw], 1.0, 1.0)
			_one_shot(parent, pos, 2, 0.2, _res[key], _smoke_quad(Color(0.08, 0.07, 0.07)), 1.0, 1.0)
	sphere(parent, pos, 1.0, 2.0, Color.WHITE, 0.3)
	ring(parent, pos, 1.0, 2.0, Color.WHITE, 0.3)
	beam(parent, pos, pos + Vector3.UP, Color.WHITE, 0.1, 0.3)
	scorch(parent, pos, 1.0)
	sparks(parent, pos, Color(1.0, 0.7, 0.3), 2)
	gas_cloud(parent, pos, materials, 1.0, Color.WHITE, 0.2)
	# Raketenfahne: eigener Aufruf nötig. Die Schleife oben läuft über _res und erwischt die neuen
	# Partikel-Materialien automatisch, NICHT aber das additive Kartenmaterial der Düsenflamme – das
	# entsteht erst beim ersten _flare() unter einem eigenen Schlüssel. Ohne diese Zeilen ruckelt die
	# erste Rakete jedes Gefechts.
	var rocket := rocket_trail(parent, Color(1.0, 0.45, 0.15))
	rocket.global_position = pos
	var warm := rocket.create_tween()
	warm.tween_interval(0.2)   # kurz wirklich emittieren, sonst wird kein Shader übersetzt
	warm.tween_callback(func() -> void: rocket_trail_release(rocket))
	rocket_launch(parent, pos, Vector3.RIGHT, Color(1.0, 0.45, 0.15))
	fire(parent, pos, 1.0, 0.3, true)
	# Stufe 0 EXTRA: Ihr Leuchtquad hat ein eigenes Material (fire_glow_quad), das beim Vollbrand nie
	# entsteht. Ohne diese Zeile ruckelt der erste ferne Brand jedes Gefechts – derselbe Fall wie bei der
	# Düsenflamme der Rakete ein paar Zeilen weiter oben.
	fire(parent, pos, 1.0, 0.3, false, false, FIRE_LEVEL_EMBER)
	var probe := Node3D.new()
	parent.add_child(probe)
	probe.global_position = pos
	burning(probe, materials)
	extinguish(probe, 0.3)
	extinguish(smoke_plume(parent, pos, 1.0, DUST_COLOR, false), 0.3)
	wall_impact(parent, pos, Vector3.RIGHT, 1.0)
	collapse_dust(parent, pos, Vector2(3.0, 3.0), 3.0, 0.3)
	_prewarming = false


# ==============================================================================
#  GETEILTE RESSOURCEN
# ==============================================================================

static func _ensure_resources() -> void:
	if not _res.is_empty():
		return
	var soft := ProceduralTextures.soft_circle()
	_res["soft_tex"] = soft
	var puff_falloff := Gradient.new()
	puff_falloff.offsets = PackedFloat32Array([0.0, 0.5, 0.8, 1.0])
	puff_falloff.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var puff_tex := GradientTexture2D.new()
	puff_tex.gradient = puff_falloff
	puff_tex.fill = GradientTexture2D.FILL_RADIAL
	puff_tex.fill_from = Vector2(0.5, 0.5)
	puff_tex.fill_to = Vector2(1.0, 0.5)
	_res["puff_tex"] = puff_tex

	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 1.0
	sphere_mesh.height = 2.0
	sphere_mesh.radial_segments = 24
	sphere_mesh.rings = 12
	_res["sphere_mesh"] = sphere_mesh
	var puff_mesh := SphereMesh.new()
	puff_mesh.radial_segments = 18
	puff_mesh.rings = 10
	_res["puff_mesh"] = puff_mesh

	# --- Feuer (additiv) ---
	_res["fire_quad"] = _billboard_quad(1.0, _additive_particle_material(soft, Color(2.6, 1.9, 1.3)))
	_res["fireball_pm"] = _pm({
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.5, "direction": Vector3.UP, "spread": 180.0,
		"vel": Vector2(2.0, 5.5), "gravity": Vector3(0, 2.5, 0), "damping": Vector2(3.0, 5.0), "scale": Vector2(1.2, 2.4),
		"scale_curve": [Vector2(0, 0.35), Vector2(0.3, 1.0), Vector2(1, 1.6)], "angle": true,
		"ramp": [[0.0, Color(1.0, 1.0, 0.85, 1.0)], [0.15, Color(1.0, 0.8, 0.3, 1.0)], [0.45, Color(1.0, 0.35, 0.05, 0.9)],
			[0.75, Color(0.45, 0.08, 0.02, 0.6)], [1.0, Color(0.05, 0.02, 0.02, 0.0)]]})
	# Flammen: Flächen mit gezeichneten Flammenzungen (fire_flame.gdshader), Fuß am Ursprung
	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = FIRE_SHADER
	var flame_sheet := QuadMesh.new()
	flame_sheet.center_offset = Vector3(0.0, 0.5, 0.0)
	flame_sheet.material = flame_mat
	_res["flame_sheet"] = flame_sheet
	# GLUT DER STUFE 0 (siehe _fire_glow): ein additives Billboard von 1 x 1 m, die Größe macht der Knoten.
	# billboard_keep_scale ist Pflicht – ohne das verwirft Godot die Knoten-Skalierung, sobald das Billboard
	# sich dreht, und jeder ferne Brand wäre gleich groß. Die Helligkeit liegt über Config.GLOW_THRESHOLD
	# (1,6), sonst wäre es ein stumpfer oranger Fleck statt einer Glut, die das Bild anleuchtet.
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow_mat.billboard_keep_scale = true
	glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glow_mat.albedo_color = Color(1.9, 0.72, 0.2)
	glow_mat.albedo_texture = soft
	_res["fire_glow_quad"] = _billboard_quad(1.0, glow_mat)
	# Flammenwerfer und Raketenschweif: weiche, additiv leuchtende Flammenwolken
	_res["flame_quad"] = _billboard_quad(0.6, _additive_particle_material(soft, Color(4.0, 2.2, 0.8)))
	# Rauchballen (smoke_ball.gdshader): Farbe und Deckkraft aus dem Farbverlauf
	var smoke_mat := ShaderMaterial.new()
	smoke_mat.shader = SMOKE_BALL
	var smoke_ball := SphereMesh.new()
	smoke_ball.radius = 0.5
	smoke_ball.height = 1.0
	smoke_ball.radial_segments = 12
	smoke_ball.rings = 6
	smoke_ball.material = smoke_mat
	_res["smoke_ball"] = smoke_ball
	# RUSSBALLEN für Brandrauch: derselbe Shader, aber ohne die Aufhellung nach oben. Sie war der Grund,
	# warum schwarzer Rauch beige aussah: Der Ballen kam mit Faktor 1,25 heraus, landete damit im HELLEN
	# Bereich – und dort schiebt der Teal/Orange-LUT (Config.COLOR_LUT) alles ins Warme. Gemessen war der
	# Rauch über dem Feuer (136, 86, 66), also Sandbraun. Flach und dunkel bleibt er neutral.
	var soot_mat := ShaderMaterial.new()
	soot_mat.shader = SMOKE_BALL
	soot_mat.set_shader_parameter("ambient", 0.32)
	soot_mat.set_shader_parameter("lit_top", 0.16)
	var soot_ball := SphereMesh.new()
	soot_ball.radius = 0.5
	soot_ball.height = 1.0
	soot_ball.radial_segments = 12
	soot_ball.rings = 6
	soot_ball.material = soot_mat
	_res["soot_ball"] = soot_ball
	# SCHWARZER RAUCH. Vorher lief der Verlauf über ein mittleres Grau (0,26/0,23/0,24) – und genau dort hat
	# die 40-Farben-Palette keinen neutralen Ton: Aus dem Grau wurde ein helles Beige, der Brandrauch sah aus
	# wie Sandwolken. Jetzt geht er von der angeleuchteten Glut direkt auf FAST SCHWARZ (0,07) und bleibt
	# dort; sichtbar ist er dann nicht durch seine Farbe, sondern weil er den Hintergrund verdeckt.
	# Er steigt langsamer (vel 0,9–1,7 statt 1,2–2,2) und wird größer (4,2 statt 2,8) – ein Brandrauch quillt,
	# er schießt nicht.
	_res["fire_smoke_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.3, "direction": Vector3.UP,
		"spread": 14.0, "vel": Vector2(0.9, 1.7), "gravity": Vector3(0.35, 0.55, 0.18), "damping": Vector2(0.1, 0.3),
		"scale": Vector2(0.5, 0.9), "scale_curve": [Vector2(0, 0.45), Vector2(0.35, 1.7), Vector2(1, 4.2)],
		"ramp": [[0.0, Color(1.0, 0.45, 0.1, 0.0)], [0.05, Color(0.45, 0.17, 0.05, 0.9)],
			[0.18, Color(0.030, 0.030, 0.038, 0.97)], [0.65, Color(0.026, 0.026, 0.034, 0.9)],
			[1.0, Color(0.024, 0.024, 0.032, 0.0)]]})
	# RAUCHSÄULE über dem eigentlichen Rauch: wenige, sehr große, sehr langsame Ballen, die weit nach oben
	# ziehen. Sie machen aus einem Feuer einen BRAND, den man über die halbe Straße sieht.
	_res["fire_column_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.5,
		"direction": Vector3.UP, "spread": 9.0, "vel": Vector2(1.4, 2.4), "gravity": Vector3(0.7, 0.9, 0.4),
		"damping": Vector2(0.05, 0.2), "scale": Vector2(1.0, 1.8),
		"scale_curve": [Vector2(0, 0.6), Vector2(1, 3.4)],
		"ramp": [[0.0, Color(0.04, 0.04, 0.05, 0.0)], [0.15, Color(0.026, 0.026, 0.034, 0.85)],
			[0.7, Color(0.022, 0.022, 0.030, 0.65)], [1.0, Color(0.020, 0.020, 0.028, 0.0)]]})
	_res["plume_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.3, "direction": Vector3.UP,
		"spread": 12.0, "vel": Vector2(1.0, 2.0), "gravity": Vector3(0.3, 0.6, 0.15), "damping": Vector2(0.1, 0.3),
		"scale": Vector2(0.5, 0.9), "scale_curve": [Vector2(0, 0.5), Vector2(1, 2.6)],
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(1, 1, 1, 0.8)], [0.6, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0.0)]]})
	_res["flame_pm"] = _pm({
		"direction": Vector3(0, 0, -1), "spread": 12.0, "vel": Vector2(12.8, 17.6), "gravity": Vector3(0, 2.5, 0),
		"damping": Vector2(2.0, 4.0), "scale": Vector2(0.3, 0.6), "scale_curve": [Vector2(0, 0.3), Vector2(1, 2.5)],
		"ramp": [[0.0, Color(1.0, 0.95, 0.6, 1.0)], [0.3, Color(1.0, 0.55, 0.1, 1.0)], [0.7, Color(0.8, 0.15, 0.05, 0.7)],
			[1.0, Color(0.1, 0.05, 0.05, 0.0)]]})

	# --- Funken, Glut, Trümmer ---
	_res["spark_pm"] = _pm({"direction": Vector3.UP, "spread": 180.0, "vel": Vector2(2.0, 5.0), "gravity": Vector3(0, -12, 0),
		"scale": Vector2(0.5, 1.2)})
	var streak := BoxMesh.new()
	streak.size = Vector3(0.035, 0.5, 0.035)
	streak.material = _unshaded(Color(6.0, 4.2, 2.0))
	_res["streak_mesh"] = streak
	_res["streak_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.3, "direction": Vector3.UP,
		"spread": 100.0, "vel": Vector2(10.0, 24.0), "gravity": Vector3(0, -14, 0), "damping": Vector2(1.0, 3.0),
		"scale": Vector2(0.6, 1.5), "align": true, "ramp": [[0.0, Color(1, 1, 0.8, 1)], [0.5, Color(1, 0.6, 0.2, 1)], [1.0, Color(1, 0.2, 0.05, 0)]]})
	# --- Raketenfahne (launcher) ---
	# +Z ist HINTEN: Der Fahnenknoten übernimmt die Lage der Rakete, und deren -Z zeigt nach vorn
	# (node.look_at in combat._rocket). Ein rotation.y = PI wie beim alten Flammenschweif entfällt damit.
	# Beide Lagen laufen in WELTKOORDINATEN, die Größe steht also im MATERIAL und niemals in der
	# Skalierung des Knotens.
	_res["rocket_core_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.07,
		"direction": Vector3(0, 0, 1), "spread": 16.0, "vel": Vector2(1.8, 3.4), "gravity": Vector3(0, 0.5, 0),
		"damping": Vector2(7.0, 12.0), "scale": Vector2(0.42, 0.60),
		"scale_curve": [Vector2(0, 0.95), Vector2(0.25, 1.7), Vector2(1, 2.6)],
		"ramp": [[0.0, Color(1.15, 0.55, 0.18, 0.6)], [0.14, Color(0.95, 0.42, 0.14, 0.95)],
			[0.4, Color(0.34, 0.31, 0.32, 0.85)], [1.0, Color(0.26, 0.25, 0.27, 0.0)]]})
	# Das hohe damping (7–12) ist der Kern des Ganzen: Der Qualm steht nach 0,26 s still und ist dabei nur
	# 0,34 m geflogen – die Rakete zieht ihn also buchstäblich aus sich heraus. Das alte flame_pm schoss ihn
	# mit 12,8–17,6 m/s nach HINTEN weg, deshalb zerriss die Spur zu einem 21 m langen Leuchtband.
	_res["rocket_plume_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.16,
		"direction": Vector3(0, 0, 1), "spread": 26.0, "vel": Vector2(1.2, 2.6), "gravity": Vector3(0, 0.55, 0),
		"damping": Vector2(2.5, 4.5), "scale": Vector2(0.55, 0.90),
		"scale_curve": [Vector2(0, 0.8), Vector2(0.11, 2.2), Vector2(1, 3.4)],
		"ramp": [[0.0, Color(0.55, 0.5, 0.5, 0.0)], [0.07, Color(0.5, 0.47, 0.48, 0.78)],
			[0.45, Color(0.4, 0.38, 0.4, 0.62)], [1.0, Color(0.3, 0.29, 0.32, 0.0)]]})
	# Der Knick bei 0,11 in der Wachstumskurve ist Absicht: Die Ballen müssen SCHNELL auf 1,6 m aufgehen,
	# damit sie sich beim Abstand von 1,5 m nach einer Drittelsekunde berühren. Erst dann liest sich die
	# Reihe als Fahne statt als Perlenkette.
	_res["rocket_launch_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.25,
		"direction": Vector3(0, 0, -1), "spread": 34.0, "vel": Vector2(5.0, 10.0), "gravity": Vector3(0, 0.5, 0),
		"damping": Vector2(6.0, 11.0), "scale": Vector2(0.55, 0.95),
		"scale_curve": [Vector2(0, 0.6), Vector2(1, 2.6)],
		"ramp": [[0.0, Color(1.0, 0.7, 0.3, 0.0)], [0.08, Color(0.85, 0.5, 0.2, 0.9)],
			[0.3, Color(0.42, 0.4, 0.42, 0.8)], [1.0, Color(0.3, 0.29, 0.32, 0.0)]]})
	# GLUT. 0,07 m bei Leuchtstärke 5,0 lag weit über der Bloom-Schwelle 1,6: Aus jedem Funken wurde eine
	# handtellergroße orange Scheibe mit Hof, und ein Feuer war von Funken zugepflastert. 4,5 cm bei 2,8
	# glüht noch, blüht aber nur noch zu einem Punkt auf.
	var ember := BoxMesh.new()
	ember.size = Vector3.ONE * 0.045
	# 1,5 liegt KNAPP UNTER der Bloom-Schwelle 1,6 (Config.GLOW_HDR_THRESHOLD): Die Glut leuchtet, blüht
	# aber nicht mehr auf. Bei 2,8 war aus jedem 4-cm-Funken aus Zoom 6 noch eine 28-cm-Scheibe geworden.
	ember.material = _unshaded(Color(1.5, 0.56, 0.12))
	_res["ember_mesh"] = ember
	_res["ember_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.6, "direction": Vector3.UP,
		"spread": 180.0, "vel": Vector2(3.0, 9.0), "gravity": Vector3(0, -4, 0), "damping": Vector2(0.5, 1.5),
		"scale": Vector2(0.5, 1.4), "ramp": [[0.0, Color(1, 1, 0.7, 1)], [0.6, Color(1, 0.4, 0.1, 1)], [1.0, Color(0.5, 0.05, 0.0, 0)]]})
	_res["ember_rise_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX, "box": Vector3(0.8, 0.1, 0.8),
		"direction": Vector3.UP, "spread": 25.0, "vel": Vector2(1.5, 3.5), "gravity": Vector3(0, 0.5, 0), "scale": Vector2(0.4, 1.0),
		"ramp": [[0.0, Color(1, 0.8, 0.3, 1)], [1.0, Color(1, 0.2, 0.0, 0)]]})
	var debris := BoxMesh.new()
	debris.size = Vector3(0.22, 0.12, 0.18)
	var debris_mat := StandardMaterial3D.new()
	debris_mat.albedo_color = Color(0.08, 0.07, 0.07)
	debris_mat.roughness = 0.9
	debris.material = debris_mat
	_res["debris_mesh"] = debris
	_res["debris_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.4, "direction": Vector3.UP,
		"spread": 55.0, "vel": Vector2(7.0, 15.0), "gravity": Vector3(0, -22, 0), "scale": Vector2(0.5, 1.6), "spin": true})

	# --- Rauch, Staub, Gas ---
	_res["smoke_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.9, "direction": Vector3.UP,
		"spread": 30.0, "vel": Vector2(1.2, 3.2), "gravity": Vector3(0, 0.9, 0), "damping": Vector2(0.4, 1.0),
		"scale": Vector2(1.6, 2.8), "scale_curve": [Vector2(0, 0.4), Vector2(1, 2.6)], "angle": true,
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.12, Color(1, 1, 1, 0.85)], [0.6, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0.0)]]})
	_res["gas_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 3.5, "direction": Vector3.UP,
		"spread": 180.0, "flatness": 0.6, "vel": Vector2(0.2, 0.9), "gravity": Vector3(0, 0.6, 0), "damping": Vector2(0.1, 0.3),
		"scale": Vector2(0.12, 0.3), "ramp": _fade_stops(1.0)})
	_res["heal_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_RING, "ring": Vector2(0.6, 0.5), "direction": Vector3.UP,
		"spread": 5.0, "vel": Vector2(1.5, 2.5), "gravity": Vector3.ZERO})
	# LANGER RAUCH: quillt auf, bremst sich aus, steht dann und verfliegt erst spät. Fast keine Schwerkraft
	# und starke Dämpfung – sonst steigt er über seine lange Lebensdauer in den Himmel (siehe SMOKE_LIFE_*).
	# Der Verlauf hält die Deckkraft bis 70 % der Lebenszeit und blendet erst danach aus.
	# GRÖSSE UND DECKKRAFT SIND HIER DER GANZE TRICK. Erster Versuch: wenige, grosse, kräftige Ballen mit
	# langer Lebensdauer – nach fünfzehn Sekunden hingen einzelne graue KUGELN mit harter Kante über der
	# Ruine wie Ballons. Dasselbe steht schon bei PUFF_OPACITY über den Staub: ein Ballen für sich liest
	# sich als Seifenblase, eine Wolke entsteht erst aus vielen halbdurchsichtigen übereinander.
	# Also: kleinere Ballen, mehr davon (siehe die Stückzahlen an den Aufrufstellen), früh gedeckelte
	# Grösse und ein langer, weicher Ausklang – die letzten 40 % der Lebenszeit sind nur noch Schleier.
	var lens_mat := ShaderMaterial.new()
	lens_mat.shader = SHOCK_LENS
	lens_mat.render_priority = HeatHaze.RENDER_PRIORITY  # vor den Partikeln, sonst radiert sie den Rauch aus
	_res["shock_lens_mat"] = lens_mat
	var wake_mat := ShaderMaterial.new()
	wake_mat.shader = BULLET_WAKE
	wake_mat.render_priority = HeatHaze.RENDER_PRIORITY  # vor den Partikeln, wie die Explosionskrümmung
	_res["bullet_wake_mat"] = wake_mat
	# Rauchgranate: zischender Strahl aus der Dose – kleine Ballen schräg nach oben, die schnell aufquellen.
	# keep_scale ist Pflicht, sonst verwirft der Billboard-Modus die Partikelgröße (alle 1 m, siehe Krater-Notiz)
	_res["smoke_jet_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.05,
		"direction": Vector3(0.3, 1.0, 0.0), "spread": 30.0, "vel": Vector2(2.5, 4.5), "gravity": Vector3(0, 0.4, 0),
		"damping": Vector2(2.0, 3.0), "scale": Vector2(0.25, 0.45), "angle": true,
		"scale_curve": [Vector2(0, 0.4), Vector2(0.5, 1.6), Vector2(1, 2.6)],
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(1, 1, 1, 0.8)], [0.6, Color(1, 1, 1, 0.45)], [1.0, Color(1, 1, 1, 0.0)]]})
	_res["smoke_long_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 1.4,
		"direction": Vector3.UP, "spread": 42.0, "vel": Vector2(0.9, 2.2), "gravity": Vector3(0.05, 0.10, 0.03),
		"damping": Vector2(1.4, 2.4), "scale": Vector2(1.1, 2.0), "angle": true,
		"scale_curve": [Vector2(0, 0.3), Vector2(0.3, 1.3), Vector2(1, 1.7)],
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.05, Color(1, 1, 1, 0.62)], [0.3, Color(1, 1, 1, 0.42)],
			[0.6, Color(1, 1, 1, 0.24)], [0.85, Color(1, 1, 1, 0.10)], [1.0, Color(1, 1, 1, 0.0)]]})
	_res["dust_ring_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_RING, "ring": Vector2(1.5, 1.0),
		"direction": Vector3(1, 0, 0), "spread": 180.0, "flatness": 0.9, "vel": Vector2(6.0, 12.0), "gravity": Vector3(0, 0.3, 0),
		"damping": Vector2(2.0, 3.0), "scale": Vector2(2.0, 3.5), "scale_curve": [Vector2(0, 0.5), Vector2(1, 2.0)], "angle": true,
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(1, 1, 1, 0.7)], [1.0, Color(1, 1, 1, 0.0)]]})

	# --- Brände und Einstürze ---
	_res["collapse_cloud_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX, "box": Vector3(1.0, 0.4, 1.0),
		"direction": Vector3.UP, "spread": 60.0, "vel": Vector2(1.5, 4.5), "gravity": Vector3(0, 0.4, 0), "damping": Vector2(0.8, 1.5),
		"scale": Vector2(2.5, 4.5), "scale_curve": [Vector2(0, 0.5), Vector2(1, 2.2)], "angle": true,
		"ramp": [[0.0, Color(1, 1, 1, 0.0)], [0.08, Color(1, 1, 1, 1.0)], [0.6, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0.0)]]})
	_res["fall_debris_pm"] = _pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX, "box": Vector3(1.0, 0.2, 1.0),
		"direction": Vector3.DOWN, "spread": 40.0, "vel": Vector2(1.0, 4.0), "gravity": Vector3(0, -18, 0),
		"scale": Vector2(0.8, 2.5), "spin": true})

	# (Der Atompilz ist seit 2026-10-07 ein Drehkörper, siehe nuke_cloud.gd – keine Partikel-Einstellungen mehr)

	# --- Brandfleck ---
	var burn := Gradient.new()
	burn.offsets = PackedFloat32Array([0.0, 0.45, 0.8, 1.0])
	burn.colors = PackedColorArray([Color(0.02, 0.015, 0.01, 0.95), Color(0.04, 0.03, 0.02, 0.85), Color(0.08, 0.05, 0.03, 0.4), Color(0, 0, 0, 0)])
	var burn_tex := GradientTexture2D.new()
	burn_tex.gradient = burn
	burn_tex.fill = GradientTexture2D.FILL_RADIAL
	burn_tex.fill_from = Vector2(0.5, 0.5)
	burn_tex.fill_to = Vector2(1.0, 0.5)
	burn_tex.width = 128
	burn_tex.height = 128
	_res["scorch_tex"] = burn_tex


## Partikel-Einstellungen aus einem kompakten Wörterbuch bauen.
static func _pm(o: Dictionary) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	if o.has("shape"):
		pm.emission_shape = o["shape"]
	if o.has("radius"):
		pm.emission_sphere_radius = o["radius"]
	if o.has("box"):
		pm.emission_box_extents = o["box"]
	if o.has("ring"):
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = o["ring"].x
		pm.emission_ring_inner_radius = o["ring"].x * 0.6
		pm.emission_ring_height = o["ring"].y
	pm.direction = o.get("direction", Vector3.UP)
	pm.spread = o.get("spread", 45.0)
	pm.flatness = o.get("flatness", 0.0)
	var vel: Vector2 = o.get("vel", Vector2(1, 2))
	pm.initial_velocity_min = vel.x
	pm.initial_velocity_max = vel.y
	pm.gravity = o.get("gravity", Vector3(0, -9.8, 0))
	if o.has("damping"):
		pm.damping_min = o["damping"].x
		pm.damping_max = o["damping"].y
	var scale: Vector2 = o.get("scale", Vector2.ONE)
	pm.scale_min = scale.x
	pm.scale_max = scale.y
	if o.has("scale_curve"):
		var curve := Curve.new()
		curve.max_value = 4.0
		for point: Vector2 in o["scale_curve"]:
			curve.add_point(point)
		var curve_tex := CurveTexture.new()
		curve_tex.curve = curve
		pm.scale_curve = curve_tex
	if o.get("angle", false):
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -60.0
		pm.angular_velocity_max = 60.0
	if o.get("spin", false):
		pm.angular_velocity_min = -720.0
		pm.angular_velocity_max = 720.0
		pm.particle_flag_rotate_y = true
	if o.get("align", false):
		pm.particle_flag_align_y = true
	if o.has("ramp"):
		var gradient := Gradient.new()
		var offsets := PackedFloat32Array()
		var colors := PackedColorArray()
		for stop: Array in o["ramp"]:
			offsets.append(stop[0])
			colors.append(stop[1])
		gradient.offsets = offsets
		gradient.colors = colors
		var ramp_tex := GradientTexture1D.new()
		ramp_tex.gradient = gradient
		pm.color_ramp = ramp_tex
	return pm


static func _fade_stops(peak_alpha: float) -> Array:
	return [[0.0, Color(1, 1, 1, 0.0)], [0.15, Color(1, 1, 1, peak_alpha)], [1.0, Color(1, 1, 1, 0.0)]]


static func _additive_particle_material(texture: Texture2D, boost: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = boost
	mat.albedo_texture = texture
	return mat


## Strahl der Rauchgranate je Farbe (grau, lila). keep_scale ist Pflicht, sonst verwirft der Billboard-Modus die
## Partikelgröße (alle Quads 1 m).
static func _smoke_jet_quad(color: Color) -> QuadMesh:
	var key := "smoke_jet_quad_%s" % color.to_html()
	if not _res.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = color
		mat.albedo_texture = _res["puff_tex"]
		_res[key] = _billboard_quad(1.0, mat)
	return _res[key]


static func _smoke_quad(color: Color) -> QuadMesh:
	var key := "smoke_quad_%s" % color.to_html()
	if not _res.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = color
		mat.albedo_texture = _res["puff_tex"]
		_res[key] = _billboard_quad(1.0, mat)
	return _res[key]


## Leuchtende, halbdurchsichtige Gasschwade (additiv, damit sie im Dunkeln farbig glüht).
static func _gas_quad(color: Color) -> QuadMesh:
	var key := "gas_quad_%s" % color.to_html()
	if not _res.has(key):
		var mat := _additive_particle_material(_res["soft_tex"], Color(color.r, color.g, color.b) * 1.4)
		_res[key] = _billboard_quad(1.0, mat)
	return _res[key]


## Ein wabernder Rauchballen (gas_puff.gdshader) unter cloud: quillt nach delay von from nach spot auf Größe full auf,
## treibt dann langsam um drift weiter und löst sich ab fade_at (Sekunden ab jetzt) fleckig auf.
## GETEILTES Staubmaterial: eines für alle Wolken, nicht eines je Ballen. from_instance = 1 lässt den
## Shader Wurf, Deckkraft und Auflösung je Instanz aus INSTANCE_CUSTOM lesen (siehe gas_puff.gdshader).
static func _dust_material(color: Color, shade: Color) -> ShaderMaterial:
	var key := "dustmat|%s|%s" % [color.to_html(), shade.to_html()]
	if _res.has(key):
		return _res[key]
	var mat := ShaderMaterial.new()
	mat.shader = GAS_PUFF
	mat.set_shader_parameter("gas_color", color)
	mat.set_shader_parameter("shade_color", shade)
	mat.set_shader_parameter("psychedelic", 0.0)
	mat.set_shader_parameter("glow", PUFF_GLOW)
	mat.set_shader_parameter("soft", 1.0)
	mat.set_shader_parameter("from_instance", 1.0)
	_res[key] = mat
	return mat


static func _puff(cloud: Node3D, color: Color, shade: Color, glow: float, psychedelic: bool, from: Vector3, spot: Vector3,
		full: Vector3, drift: Vector3, delay: float, fade_at: float, max_opacity := 1.0, soft := 0.0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GAS_PUFF
	mat.set_shader_parameter("gas_color", color)
	mat.set_shader_parameter("shade_color", shade)
	mat.set_shader_parameter("seed", randf() * 60.0)
	mat.set_shader_parameter("psychedelic", 1.0 if psychedelic else 0.0)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("soft", soft)
	var puff := MeshInstance3D.new()
	puff.mesh = _res["puff_mesh"]
	puff.material_override = mat
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	puff.position = from
	puff.scale = Vector3.ONE * 0.05
	cloud.add_child(puff)
	var tween := puff.create_tween()
	tween.set_parallel()
	# Aufquellen ...
	tween.tween_property(puff, "position", spot, 1.2).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(puff, "scale", full, 1.4).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("opacity", v), 0.0, max_opacity, 0.5).set_delay(delay)
	# ... langsam weiter treiben und wachsen ...
	var linger := maxf(0.5, fade_at - delay + 1.0)
	tween.tween_property(puff, "position", spot + drift, linger).from(spot).set_delay(delay + 1.2)
	tween.tween_property(puff, "scale", full * 1.3, linger).from(full).set_delay(delay + 1.4)
	# ... und fleckig auflösen
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("dissolve", v), 0.0, 1.05, 2.2) \
		.set_delay(maxf(fade_at, delay + 1.5) + randf() * 0.5)


## Dauerhaft laufende Partikel unter parent. Lokale Koordinaten, damit die Skalierung auch die Partikelgröße
## ändert (bei Welt-Koordinaten setzt Godot die Größe jedes Partikels auf den Wert aus dem Material zurück).
static func _emitter(parent: Node3D, amount: int, lifetime: float, pm: ParticleProcessMaterial, draw: Mesh, size: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.randomness = 0.3
	particles.process_material = pm
	particles.draw_pass_1 = draw
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-20, -15, -20), Vector3(40, 45, 40))
	particles.scale = Vector3.ONE * maxf(size, 0.05)
	particles.local_coords = true
	parent.add_child(particles)
	particles.emitting = true
	return particles


static func _billboard_quad(size: float, mat: Material) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	return quad


static func _unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	return mat


## Einmalige Partikelwolke an pos, skaliert (lokale Koordinaten -> Größe und Geschwindigkeit wachsen mit).
static func _one_shot(parent: Node3D, pos: Vector3, amount: int, lifetime: float, pm: ParticleProcessMaterial, draw: Mesh,
		scale: float, explosiveness: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = maxi(1, amount)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = explosiveness
	particles.randomness = 0.3
	particles.process_material = pm
	particles.draw_pass_1 = draw
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-25, -10, -25), Vector3(50, 40, 50))
	particles.top_level = true
	parent.add_child(particles)
	particles.global_position = pos
	particles.scale = Vector3.ONE * maxf(scale, 0.05)
	particles.emitting = true
	var tween := particles.create_tween()
	tween.tween_interval(lifetime * 1.2 + 0.5)
	tween.tween_callback(particles.queue_free)
	return particles


## Sichtbarkeitsbox eines Partikelknotens aufziehen. _one_shot setzt eine feste Box von 50 x 40 x 50 m;
## lange lebender Rauch quillt darüber hinaus und würde sonst verschwinden, sobald sein Mittelpunkt aus dem
## Bild wandert (die Box entscheidet über das Aussortieren, nicht die einzelnen Partikel).
static func _widen(particles: GPUParticles3D, reach: float) -> GPUParticles3D:
	var r := maxf(reach, 25.0)
	particles.visibility_aabb = AABB(Vector3(-r, -r * 0.5, -r), Vector3(r * 2.0, r * 2.0, r * 2.0))
	return particles


static func _ring_mesh(width: float) -> ImmediateMesh:
	var key := "ring_%s" % snappedf(width, 0.01)
	if _res.has(key):
		return _res[key]
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 48
	var c := Color(1, 1, 1, SHAPE_BEAM)
	for s in SEGMENTS:
		var p0 := Vector3(cos(TAU * s / SEGMENTS), 0.0, sin(TAU * s / SEGMENTS))
		var p1 := Vector3(cos(TAU * (s + 1) / SEGMENTS), 0.0, sin(TAU * (s + 1) / SEGMENTS))
		_vertex(mesh, p0 * (1.0 - width), Vector2(0, 0), c)
		_vertex(mesh, p0 * (1.0 + width), Vector2(1, 0), c)
		_vertex(mesh, p1 * (1.0 + width), Vector2(1, 1), c)
		_vertex(mesh, p0 * (1.0 - width), Vector2(0, 0), c)
		_vertex(mesh, p1 * (1.0 + width), Vector2(1, 1), c)
		_vertex(mesh, p1 * (1.0 - width), Vector2(0, 1), c)
	mesh.surface_end()
	_res[key] = mesh
	return mesh


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

## Kameraposition für die zur Kamera gedrehten Bänder (tracer, beam, lightning, _dot).
## eye_position meldet fire_director.gd je Takt. Das ist keine Bequemlichkeit, sondern eine REPARATUR:
## parent.get_viewport().get_camera_3d() ging seit immer ins Leere, weil die Kamera im SubViewport hängt
## (pixel_viewport.gd), combat und destruction aber unter main – deren Viewport führt gar keine Camera3D.
## Jeder Effekt bekam deshalb den Ausweichwert "Ziel + 30 m nach oben" und war zu einem gedachten Auge
## SENKRECHT ÜBER dem Einschlag gedreht statt zur Kamera, die 50 Grad schräg dahinter steht.
static func _eye(parent: Node3D, fallback: Vector3) -> Vector3:
	if eye_position.is_finite():
		return eye_position
	var camera := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	return camera.global_position if camera != null else fallback + Vector3.UP * 30.0


static func _vertex(mesh: ImmediateMesh, pos: Vector3, uv: Vector2, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_set_uv(uv)
	mesh.surface_add_vertex(pos)


## Zur Kamera gedrehtes Band von a nach b (COLOR.a = 0 -> Strahlprofil im Shader).
static func _ribbon(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float, color: Color, eye: Vector3) -> void:
	var along := b - a
	if along.length_squared() < 0.000001:
		return
	var across := along.cross(eye - (a + b) * 0.5).normalized() * width * 0.5
	var c := Color(color.r, color.g, color.b, SHAPE_BEAM)
	_vertex(mesh, a - across, Vector2(0, 0), c)
	_vertex(mesh, b - across, Vector2(0, 1), c)
	_vertex(mesh, b + across, Vector2(1, 1), c)
	_vertex(mesh, a - across, Vector2(0, 0), c)
	_vertex(mesh, b + across, Vector2(1, 1), c)
	_vertex(mesh, a + across, Vector2(1, 0), c)


## Wie _ribbon, aber spitz zulaufend: an a so breit wie width, an b ein Punkt (Stichflamme, Zacken).
static func _taper(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float, color: Color, eye: Vector3) -> void:
	var along := b - a
	if along.length_squared() < 0.000001:
		return
	var across := along.cross(eye - (a + b) * 0.5).normalized() * width * 0.5
	var c := Color(color.r, color.g, color.b, SHAPE_BEAM)
	_vertex(mesh, a - across, Vector2(0, 0), c)
	_vertex(mesh, b, Vector2(0.5, 1), c)
	_vertex(mesh, a + across, Vector2(1, 0), c)


## Runder, zur Kamera gedrehter Leuchtpunkt.
static func _dot(mesh: ImmediateMesh, pos: Vector3, size: float, color: Color, eye: Vector3) -> void:
	var forward := (eye - pos).normalized()
	var right := forward.cross(Vector3.UP).normalized() * size * 0.5
	var up := right.cross(forward).normalized() * size * 0.5
	var c := Color(color.r, color.g, color.b, SHAPE_DOT)
	_vertex(mesh, pos - right - up, Vector2(0, 0), c)
	_vertex(mesh, pos + right - up, Vector2(1, 0), c)
	_vertex(mesh, pos + right + up, Vector2(1, 1), c)
	_vertex(mesh, pos - right - up, Vector2(0, 0), c)
	_vertex(mesh, pos + right + up, Vector2(1, 1), c)
	_vertex(mesh, pos - right + up, Vector2(0, 1), c)


static func _mesh_instance(mesh: Mesh, flicker: float) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = ADDITIVE
	mat.set_shader_parameter("flicker", flicker)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.extra_cull_margin = 64.0
	return instance


static func _spawn_mesh(parent: Node3D, mesh: Mesh, life: float, flicker: float, pooled := false) -> MeshInstance3D:
	var instance: MeshInstance3D = null
	if pooled:
		for k in range(_idle.size() - 1, -1, -1):
			var candidate: MeshInstance3D = _idle[k]
			if not is_instance_valid(candidate):
				_idle.remove_at(k)
				continue
			if candidate.get_parent() == parent:
				instance = candidate
				_idle.remove_at(k)
				break
	var mat: ShaderMaterial
	if instance != null:
		instance.mesh = mesh
		mat = instance.material_override
		mat.set_shader_parameter("flicker", flicker)
		instance.visible = true
	else:
		instance = _mesh_instance(mesh, flicker)
		instance.top_level = true
		parent.add_child(instance)
		instance.global_transform = Transform3D.IDENTITY
		mat = instance.material_override
	mat.set_shader_parameter("fade", 1.0)
	_fades.append([instance, mat, 0.0, maxf(life, 0.0001), pooled])
	if not is_instance_valid(_ticker) and parent.is_inside_tree():
		var ticker := FadeTicker.new()
		ticker.name = "FxFades"
		ticker.step = _tick_fades
		_ticker = ticker
		parent.get_tree().root.add_child.call_deferred(ticker)
	return instance


## Sammelschleife (FadeTicker, einmal je Bild): Deckkraft aller laufenden Spuren senken, abgelaufene parken oder freigeben
static func _tick_fades(delta: float) -> void:
	var i := 0
	while i < _fades.size():
		var item: Array = _fades[i]
		var instance: Variant = item[0]
		if not is_instance_valid(instance):
			_fades[i] = _fades.back()
			_fades.pop_back()
			continue
		var age: float = float(item[2]) + delta
		item[2] = age
		var mat: ShaderMaterial = item[1]
		var t := age / float(item[3])
		if t < 1.0:
			mat.set_shader_parameter("fade", 1.0 - t)
			i += 1
			continue
		mat.set_shader_parameter("fade", 0.0)
		_fades[i] = _fades.back()
		_fades.pop_back()
		var node := instance as MeshInstance3D
		if bool(item[4]) and _idle.size() < POOL_MAX and node.is_inside_tree():
			node.visible = false
			node.mesh = null
			_idle.append(node)
		else:
			node.queue_free()


static func _glow_box(size: float, color: Color, energy: float) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	box.material = _unshaded(color * energy)
	return box


# ==============================================================================
#  GELÄNDE
# ==============================================================================

## Liegt pos auf dem Gelände (höchstens 1 m neben Terrain.ground_at – nicht auf einem Dach, einer Etage oder in der
## Luft)? Dann folgen Bodeneffekte dem Hang. Ohne Gelände immer false: alles wie vorher.
static func _on_terrain(pos: Vector3) -> bool:
	return Terrain.active and absf(pos.y - Terrain.ground_at(pos.x, pos.z)) < 1.0


## Bodenpunkt neben pos: pos + offset (waagerecht), am Hang um den Höhenunterschied des Geländes versetzt – eine
## Nachexplosion oder ein Bodenfeuer drei Meter bergauf säße sonst im Hügel, bergab in der Luft.
static func _beside(pos: Vector3, offset: Vector3) -> Vector3:
	var p := pos + offset
	if _on_terrain(pos):
		p.y += Terrain.height_at(p.x, p.z) - Terrain.height_at(pos.x, pos.z)
	return p


## Boden-Decal (top_level) um yaw drehen; am Hang zusätzlich auf dessen Normale kippen (Projektionsachse = Normale).
## Sonst genau das alte rotation.y = yaw.
static func _lay_on_ground(node: Node3D, pos: Vector3, yaw: float) -> void:
	if _on_terrain(pos):
		node.basis = Basis(Quaternion(Vector3.UP, Terrain.normal_at(pos.x, pos.z))) * Basis(Vector3.UP, yaw)
	else:
		node.rotation.y = yaw
