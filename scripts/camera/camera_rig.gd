extends Node3D
## camera_rig.gd – Taktik-Kamera: Pivot dreht um Y, die Kamera hängt geneigt dahinter.
## WASD/Pfeiltasten verschieben den Pivot, Q/E drehen ihn stufenlos, Zoom schiebt die Kamera entlang ihrer Blickachse.
## Der Pivot liegt auf der Straße (y 0) – oder auf dem Fußboden der Etage, auf der die Auswahl gerade steht
## (pivot_height, von main.gd gesetzt): Wer im 3. OG steht, ist 9 m über dem Gehweg, und mit dem Pivot unten rutschte
## seine Etage an den oberen Bildrand, bei nahem Zoom schaute die Kamera durch den Fußboden.
##
## ALLE BEWEGUNGEN SIND GEDÄMPFT und laufen über dieselbe Form (siehe _zug): Tasten und Mausrad verschieben
## nur ein ZIEL, der Istwert läuft weich hinterher. Vorher setzte ein Rasterklick den Abstand sofort um 3 m
## um und WASD fuhr ab dem ersten Frame mit voller Geschwindigkeit – beides ruckelte sichtbar.
##
## HOCH HINAUS, ZURÜCK AUF DIE STRASSE: Steht die Auswahl oben, zieht der Pivot mit nach oben – sonst sähe man
## seine Leute nicht. Dann kommt man aber auch nicht mehr an die Straße heran: Bei Zoom 45 ist die halbe
## Bildhöhe nur rund 16 m, ein 24-m-Dach schiebt den Gehweg also unten aus dem Bild. Deshalb zweierlei:
## der Zoombereich WÄCHST mit der Pivothöhe (_zoom_max), und beim weiten Zoom SINKT der Pivot wieder auf die
## Straße zurück (_pivot_ziel). Ganz nah arbeitet man also auf seiner Etage, ganz weit hat man die gewohnte
## Straßenübersicht – dazwischen fährt es weich hinüber.
##
## GELÄNDE (terrain.gd): pivot_height ist die Höhe ÜBER DEM BODEN, nicht die Weltkoordinate. Der Pivot steht auf
## Terrain.ground_at unter sich (ground_y, jedes Bild gemessen) plus pivot_height; die Dämpfung der Etagenhöhe
## glättet damit auch Hang, Bordstein und Hausflächen. Ohr, Regen und Schwebestaub hängen am Pivot und steigen mit.
## Ohne Gelände ist ground_y immer 0 – alles wie vorher. Wer eine WELThöhe in pivot_height umrechnen will (Dach,
## Flughöhe), zieht ground_under(x, z) an derselben Stelle ab.
##
## SPINNEN-ZOOM (Nutzer 2026-10-04: „die Kamera muss weiter rauszoomen können, wenn die Spinne über den Dächern ist“):
## Bei 40° Neigung und 40° Sichtfeld zeigt der obere Bildrand 20° unter den Horizont – über dem Pivot sieht man nur bis
## 0,364 × Zoom hoch (Zoom 70: 25 m). Eine Spinne auf einem 45-m-Dach bliebe immer über dem Bildrand. spiders.gd setzt
## darum extra_zoom, solange eine wache Spinne in der Nähe hoch über der Straße steht; der Zoombereich wächst dann wie
## auf dem Dach (_zoom_max), und mit ihm wachsen Sichtweite (camera.far) und dünnt der Tiefennebel aus (_thin_fog) –
## sonst verschluckte der Dunst (0,008/m) aus 150 m zwei Drittel des Bilds. Geht die Spinne, schrumpft die Grenze
## langsam wieder (spiders.gd), und die Klemme unten in _process zieht den Zoom weich zurück.
##
## UNTER DIE STRASSE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Steht die Auswahl im Keller oder
## Tunnel, setzt main.gd pivot_abs_y auf dessen Fußboden (Weltkoordinate, B1 = Unterkante - 3,5 m). Der Pivot taucht
## dann ab – nah auf dem Kellerboden, beim weiten Zoom sinkt er wie beim Dach auf die Straße zurück (dieselbe Formel,
## nur absolut: ein Tunnel-Pivot wippt nicht mit dem Gelände darüber). Damit die Kamera selbst nie unter den Boden
## gerät, wächst die UNTERE Zoomgrenze mit der Tiefe (_zoom_min): Kamerahöhe über dem Pivot = Zoom × sin(Neigung) muss
## Tiefe + UNDERGROUND_CAMERA_CLEAR schaffen (B1 bleibt bei ZOOM_MIN 12, B2 rund 14,8). Die Neigung bleibt 40°.
## Ohne Untergrund (pivot_abs_y NAN, pivot_height >= 0) ist alles bitgleich wie vorher.
## ANKUNFT UNTEN (Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu erkennen“ – die Kamera blieb weit weg): Wechselt
## pivot_abs_y von NAN auf eine Höhe, zoomt das Ziel auf Config.UNDERGROUND_ZOOM heran (nie unter _zoom_min, nie hinaus, wenn
## man schon näher war); zurück auf NAN kommt der alte Zoom wieder – außer, man hat unten selbst am Rad gedreht (zoom_by).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Chat + Cheats (2026-11-22): ChatLine.typing – beim Tippen ruhen WASD/Pfeile und Q/E (Input.is_key_pressed sieht verbrauchte Tasten)
const ChatLine = preload("res://scripts/ui/chat_line.gd")

const FOLLOW_PAUSE := 1.5    # so lange nach dem letzten WASD-Druck folgt die Kamera nicht
## Freie Karte: So weit bleibt der Pivot innerhalb des Spielfelds. Bei Startzoom 36 reicht der Blick rund 36 m über den
## Pivot hinaus – 8 m bis zur Mauer, dahinter der dunkle Saum. Kleine Felder: höchstens ein Viertel der Kante.
const FIELD_INSET := 8.0

## ATOMPILZ-BLICK (Wunsch 2026-10-07: „der Atompilz fehlt“). Bei 40° Neigung und Zoom 36 sieht man über dem Pivot nur
## rund 14 m hoch; der Pilz ist 20 m hoch und stand mit Hut und Dom komplett über dem Bildrand – im Bild blieb
## ein orange glühender Stumpf. Nach dem Zünden zieht die Kamera deshalb weich auf: flachere Neigung (Silhouette
## statt Draufsicht), weiter raus, Pivot auf den Pilz. Nach NUKE_VIEW_HOLD Sekunden fährt sie zurück. Wer
## selbst schiebt, zoomt oder mit Leertaste springt, übernimmt sofort (nur die Neigung kehrt noch weich zurück).
const NUKE_VIEW := true
const NUKE_VIEW_RANGE := 90.0   # nur wenn der Einschlag so nah am Pivot liegt (eine Bombe am anderen Stadtende reißt die Kamera nicht weg)
const NUKE_VIEW_ZOOM := 125.0
const NUKE_VIEW_PITCH := 27.0
const NUKE_VIEW_IN := 1.3
const NUKE_VIEW_HOLD := 11.0
const NUKE_VIEW_OUT := 3.0
const NUKE_VIEW_LIFT := 17.0     # der Pivot steigt mit: der 47 m hohe Pilz soll in der Bildmitte stehen, nicht über dem Rand
const NUKE_VIEW_SHIFT := 15.0   # Pivot so weit HINTER den Einschlag: der Fuß rutscht im Bild nach unten, der Hut hat Platz

## SPIELFELD der freien Karte (x/z-Rechteck, main.gd setzt es aus FreeformRuntime.play_field). Leer = Rasterstadt:
## die gebaute Bodenfläche (Config.city_size() – eine Mission kann die Stadt verkleinern, city_size.gd).
var field := Rect2()

var camera: Camera3D
var distance := Config.ZOOM_DEFAULT
var pivot_height := 0.0      # Zielhöhe des Pivots ÜBER DEM BODEN: 0 auf der Straße, sonst Fußboden der Etage der Auswahl
## Boden unter dem Pivot (Welt-y): Terrain.ground_at an seiner Stelle, ohne Gelände 0. Die Minimap schneidet ihre
## Sichtfläche auf dieser Höhe (minimap._view_polygon).
var ground_y := 0.0
var extra_zoom := 0.0        # zusätzliche Zoomreichweite (m), gesetzt von spiders.gd (Spinne hoch über den Dächern)
## UNTERGRUND: absolute Welthöhe des Pivots (Fußboden von Keller oder Tunnel der Auswahl), gesetzt von main.gd. NAN = über
## der Straße wie immer (pivot_height gilt). Endlich: Zielhöhe = lerp(ground_y, pivot_abs_y, 1 - sinken), siehe _process.
var pivot_abs_y := NAN:
	set(value):
		var was_down := not is_nan(pivot_abs_y)
		pivot_abs_y = value
		if not is_nan(value) and not was_down:
			_ug_dive()
		elif is_nan(value) and was_down:
			_ug_surface()
var _ug_saved_zoom := NAN    # Zoomziel vor dem Abtauchen (NAN = keins gemerkt)
var _ug_manual := false      # unten selbst gezoomt: beim Auftauchen bleibt der Zoom, wie er ist
var _fog_scale := 1.0        # zuletzt angewandter Ausdünnungsfaktor des Tiefennebels (_thin_fog)
var _zoom_ziel := Config.ZOOM_DEFAULT
var _dreh_tempo := 0.0       # gedämpfte Drehgeschwindigkeit in Grad je Sekunde (Q/E)
var _schub := Vector3.ZERO   # gedämpfte Schiebegeschwindigkeit des Pivots (WASD)
var _fahrt_ziel := Vector3.INF  # Leertaste/Minimap: Punkt, zu dem der Pivot gerade fährt
var _shake := 0.0
## Gehaltenes Grollen (Gebäudeeinsturz). Getrennt von _shake, weil das zwei verschiedene Dinge sind:
## shake() ist ein Stoß, der sich aufaddiert und abklingt – legt man dort im Takt nach, klebt die Kamera
## binnen zwei Sekunden am Anschlag und man erkennt nichts mehr. rumble() hält stattdessen einen Pegel,
## solange das Ereignis läuft, und hört danach einfach auf.
var _rumble := 0.0
var _rumble_time := 0.0
var _pan_hold := 0.0   # > 0: der Spieler schaut sich gerade selbst um (WASD hat Vorrang vor follow)
## ZWISCHENSEQUENZ (mission/cutscene_player.gd): Solange das gesetzt ist, gehört die Kamera der Regie. _process
## liest dann weder Tasten noch dämpft es irgendetwas nach – die Regie setzt Pivot, Drehung, Neigung und Abstand
## jedes Bild selbst (set_view). Ohne diese Sperre zöge die Etagenhöhe den Pivot zurück, WASD schöbe mit, und der
## Zoom würde auf ZOOM_MAX geklemmt, obwohl eine Einstellung aus dem Editor weit darüber liegen darf.
var cinematic := false
var cine_yaw_offset := 0.0   # eigene Drehung (Q/E) während einer Zwischensequenz, auf die Regie-Drehung addiert
const CINE_ZOOM_MIN := 0.35   # so nah heran (Faktor auf den Regie-Abstand)
const CINE_ZOOM_MAX := 3.0    # so weit hinaus
var cine_zoom_scale := 1.0   # eigener Zoom (Mausrad) während einer Zwischensequenz, Faktor auf den Abstand der Regie
## Eigenbewegung der Regie-Kamera (cutscene_player._step_drift): leichtes Drehen und Zoom-Atmen, ebenfalls nur aufgerechnet
var cine_drift_yaw := 0.0
var cine_drift_zoom := 1.0
var cine_input_ms := 0       # letzte eigene Drehung/Zoom des Spielers in der Sequenz (Time.get_ticks_msec) – dann ruht die Eigenbewegung
## Neigung der Kamera in Grad. Im Spiel immer Config.CAMERA_PITCH_DEG – nur eine Zwischensequenz stellt sie um.
var pitch_deg := Config.CAMERA_PITCH_DEG
var _nuke_active := false
var _nuke_released := false    # der Spieler hat übernommen: Position und Zoom bleiben, nur die Neigung kehrt zurück
var _nuke_hold := 0.0          # Restzeit bis zur Rückfahrt
var _nuke_lift := 0.0          # Zuschlag zur Pivothöhe (siehe NUKE_VIEW_LIFT)
var _nuke_w := 0.0             # Anteil der Einstellung 0..1 (Ein- und Ausblenden)
var _nuke_from_pos := Vector3.ZERO
var _nuke_from_zoom := 0.0
var _nuke_pivot := Vector3.ZERO


func _init() -> void:
	name = "CameraPivot"
	rotation_degrees.y = Config.CAMERA_YAW_DEG

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = Config.CAMERA_FOV
	camera.near = 0.5
	camera.far = 300.0
	camera.rotation.x = -deg_to_rad(Config.CAMERA_PITCH_DEG)
	add_child(camera)

	# Das Ohr sitzt am PIVOT, nicht an der Kamera: Die Kamera steht je nach Zoom 12–70 m schräg über der Szene,
	# ein Ohr dort würde alle 3D-Geräusche (Autos, Drohnen) nach ihrer Entfernung zur Kamera dämpfen – bei
	# Zoom 45 wäre die Straße unter dem Fadenkreuz schon 45 m „entfernt“ und damit stumm. Am Pivot hört man
	# genau das, was man auch ansieht.
	var listener := AudioListener3D.new()
	listener.name = "Ohr"
	add_child(listener)
	listener.make_current()
	_ohr = listener   # ZIELFERNROHR (2026-11-25): im Visier sitzt das Ohr am Auge (scope_step), danach wieder am Pivot

	_update_offset()


func _ready() -> void:
	camera.current = true
	# ZIELFERNROHR (2026-11-25): genau einen Steuerknoten SniperScope an die Szene (main) hängen – erst nach diesem Bild (_scope_spawn)
	_scope_spawn.call_deferred()


## Bildratenunabhängiges Nachziehen: der Anteil des Weges, der in DIESEM Frame geschafft wird.
## lerpf(a, b, speed * delta) wäre es NICHT – das hängt an der Bildrate und fühlt sich bei 144 FPS anders
## an als bei 60. Mit 1 - exp(-speed * delta) ist speed eine echte Rate: 9.0 heißt rund 0,26 s bis 90 %.
static func _zug(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * delta)


## Wie weit darf man höchstens weg? Auf der Straße wie bisher, oben mehr – sonst kommt man vom Dach nicht
## weit genug zurück, um den Gehweg unten wieder im Bild zu haben.
func _zoom_max() -> float:
	var nuke_boost := maxf(NUKE_VIEW_ZOOM - Config.ZOOM_MAX, 0.0) if _nuke_active else 0.0
	return Config.ZOOM_MAX + maxf(maxf(maxf(pivot_height, 0.0) * Config.ZOOM_HEIGHT_GAIN, extra_zoom), nuke_boost)


## Obere Zoomgrenze für Anzeigen (Minimap, Zoomleiste) – dieselbe Rechnung wie die Klemme hier.
func zoom_limit() -> float:
	return _zoom_max()


## Boden unter (x, z) für den Pivot: mit Gelände die begehbare Oberkante (Terrain.ground_at – auf einem Haus dessen
## ebene Fläche, also genau die Unterkante, auf die sich interiors.level_height bezieht), ohne Gelände 0.
static func ground_under(x: float, z: float) -> float:
	return Terrain.ground_at(x, z) if Terrain.active else 0.0


## Wie nah darf man höchstens heran? Über der Straße ZOOM_MIN. Unter der Straße (Keller, Tunnel) muss die Kamera selbst
## über dem Boden bleiben: Sie hängt Zoom × sin(Neigung) über dem Pivot, also Zoom >= (Tiefe + CLEAR) / sin(Neigung).
## Tiefe = was tiefer liegt: der Pivot gerade (er taucht gedämpft auf und ab) oder sein Ziel (pivot_abs_y, auch ein
## negatives pivot_height) – das Ziel zählt schon, bevor der Pivot unten ist, sonst stäche die Kamera beim Abtauchen
## kurz durch die Straße. Ohne Untergrund ist below <= 0 (höchstens ein paar Dezimeter Nachlauf am Hang) und es bleibt
## exakt ZOOM_MIN – die Klemme greift erst ab rund 4,7 m Tiefe (bei 40°).
func _zoom_min() -> float:
	var below := ground_y - position.y
	if not is_nan(pivot_abs_y):
		below = maxf(below, ground_y - pivot_abs_y)
	if pivot_height < 0.0:
		below = maxf(below, -pivot_height)
	if below <= 0.0:
		return Config.ZOOM_MIN
	return maxf(Config.ZOOM_MIN, (below + Config.UNDERGROUND_CAMERA_CLEAR) / maxf(sin(deg_to_rad(pitch_deg)), 0.1))


## Anteil 0..1, um den der Pivot beim weiten Zoom auf die Straße zurücksinkt. Der Übergang beginnt erst bei
## ZOOM_SINK_START des Zoombereichs, damit das Arbeiten in der Etage (der eigentliche Zweck von pivot_height)
## unberührt bleibt.
func _sinken() -> float:
	var unten := _zoom_min()
	var spanne := maxf(_zoom_max() - unten, 0.01)
	var anteil := clampf((distance - unten) / spanne, 0.0, 1.0)
	return clampf((anteil - Config.ZOOM_SINK_START) / maxf(1.0 - Config.ZOOM_SINK_START, 0.01), 0.0, 1.0)


## Auf welcher Höhe (über dem Boden) soll der Pivot gerade stehen? Nah an der Etage, weit weg auf der Straße.
## "== 0" statt früher "<= 0": Ein NEGATIVES pivot_height (Keller) sinkt mit derselben Formel zur Straße hinauf.
## Vorher konnte pivot_height nie negativ sein (level_height liefert für Straße und Erdgeschoss 0, vehicle_control
## klemmt auf >= 0) – über der Straße bleibt es also bitgleich.
func _pivot_ziel() -> float:
	if pivot_height == 0.0:
		return 0.0
	return pivot_height * (1.0 - _sinken())


## Zielhöhe des Pivots in WELTkoordinaten (ohne den Atompilz-Zuschlag): unter der Straße absolut über pivot_abs_y,
## sonst Boden + _pivot_ziel wie immer.
func _ziel_hoehe() -> float:
	if not is_nan(pivot_abs_y):
		return lerpf(ground_y, pivot_abs_y, 1.0 - _sinken())
	return ground_y + _pivot_ziel()


## Mausrad: verschiebt nur das Ziel, den Rest macht die Dämpfung in _process.
func zoom_by(amount: float) -> void:
	_nuke_released = true
	if not is_nan(pivot_abs_y):
		_ug_manual = true
	_zoom_ziel = clampf(_zoom_ziel + amount, _zoom_min(), _zoom_max())


## Abtauchen (siehe ANKUNFT UNTEN im Kopf): altes Ziel merken, auf UNDERGROUND_ZOOM heran. Die Dämpfung in _process fährt
## weich hin; _zoom_min zählt pivot_abs_y schon mit (der Setter hat es vorher gesetzt).
func _ug_dive() -> void:
	_ug_manual = false
	if cinematic:
		_ug_saved_zoom = NAN
		return
	_ug_saved_zoom = _zoom_ziel
	_zoom_ziel = clampf(minf(_zoom_ziel, Config.UNDERGROUND_ZOOM), _zoom_min(), _zoom_max())


## Auftauchen: den gemerkten Zoom zurück (nur hinaus, nie näher heran), wenn unten niemand selbst gezoomt hat.
func _ug_surface() -> void:
	if not is_nan(_ug_saved_zoom) and not _ug_manual and not cinematic:
		_zoom_ziel = clampf(maxf(_zoom_ziel, _ug_saved_zoom), _zoom_min(), _zoom_max())
	_ug_saved_zoom = NAN
	_ug_manual = false


## Zoom hart setzen (Aussteigen aus dem Auto) – Ziel UND Istwert, sonst zöge die Dämpfung es sofort zurück.
func set_zoom(value: float) -> void:
	if _sc_phase != ScopeState.OFF:
		scope_exit(true)   # ZIELFERNROHR (2026-11-25): erst sofort zurück nach Iso, dann wie immer
	_zoom_ziel = clampf(value, _zoom_min(), _zoom_max())
	distance = _zoom_ziel
	_update_offset()


func focus_on(world_pos: Vector3) -> void:
	_nuke_released = true
	_fahrt_ziel = Vector3(world_pos.x, 0.0, world_pos.z)  # die Höhe folgt _pivot_ziel in _process
	_pan_hold = 0.0


## Dem fahrenden Wagen weich folgen (vehicle_control.gd). WASD hat Vorrang: Wer sich umschaut, wird nicht
## sofort zurückgezogen – erst FOLLOW_PAUSE nach der letzten Taste zentriert die Kamera wieder.
func follow(world_pos: Vector3, delta: float) -> void:
	if _pan_hold > 0.0 or cinematic or _sc_phase != ScopeState.OFF:   # ZIELFERNROHR (2026-11-25): im Visier führt das Auge
		return
	_nuke_released = true
	_fahrt_ziel = Vector3.INF  # eine laufende Leertasten-Fahrt ist hinfällig, sobald der Wagen führt
	var target := Vector3(world_pos.x, position.y, world_pos.z)
	position = position.lerp(target, _zug(Config.CAMERA_FOLLOW_SMOOTH, delta))
	_clamp_to_city()


## Der Pivot bleibt innerhalb der Stadt (sonst schwenkt man ins Leere) – auf der freien Karte im Spielfeld.
func _clamp_to_city() -> void:
	if field.has_area():
		var ix := minf(FIELD_INSET, field.size.x * 0.25)
		var iz := minf(FIELD_INSET, field.size.y * 0.25)
		position.x = clampf(position.x, field.position.x + ix, field.end.x - ix)
		position.z = clampf(position.z, field.position.y + iz, field.end.y - iz)
		return
	var limit := Config.city_size() / 2.0 - Config.CAMERA_MARGIN   # kleinere Stadt einer Mission (city_size.gd): der Rand rückt mit
	position.x = clampf(position.x, -limit, limit)
	position.z = clampf(position.z, -limit, limit)


## Kamerawackeln (z. B. Explosionen), Stärke addiert sich und klingt ab.
func shake(strength: float) -> void:
	_shake = minf(_shake + strength, 2.0)


## Gehaltenes Grollen für die Dauer seconds: Die Kamera bebt auf diesem Pegel, statt abzuklingen.
## Wiederholte Aufrufe verlängern und erhöhen (der stärkste gewinnt) – ein einstürzendes Hochhaus meldet
## sich so im Takt, und mehrere gleichzeitig einstürzende Häuser summieren sich NICHT auf.
func rumble(level: float, seconds: float) -> void:
	_rumble = maxf(_rumble, minf(level, 1.2))
	_rumble_time = maxf(_rumble_time, seconds)


func _process(delta: float) -> void:
	ground_y = ground_under(position.x, position.z)
	_quake(delta)   # vor der Regie-Sperre: auch eine Zwischensequenz bebt (Regel-Aktion SHAKE, Explosion im Bild)
	# ZIELFERNROHR (2026-11-25): im Visier führt scope_step (sniper_scope, Priorität −20) – wie bei cinematic hier nur Boden und Beben.
	# Rief niemand scope_step in diesem Bild (Testszene ohne Steuerknoten), läuft der Zeitplan von hier weiter.
	if _sc_phase != ScopeState.OFF:
		if _sc_step_frame != Engine.get_process_frames():
			scope_step(delta)
		return
	if cinematic:
		# DREHEN IN DER ZWISCHENSEQUENZ (Nutzer 2026-10-21: „während Cutscenes darf ich die Kamera drehen“): Q/E wirkt wie
		# im Spiel, nur als Versatz auf die Drehung der Regie (cine_yaw_offset) – set_view rechnet ihn bei jeder
		# Einstellung wieder ein, Position und Zoom führt weiter die Regie.
		_turn_input(delta)
		if absf(_dreh_tempo) > 0.01:
			cine_input_ms = Time.get_ticks_msec()
			cine_yaw_offset += _dreh_tempo * delta
			rotation_degrees.y = wrapf(rotation_degrees.y + _dreh_tempo * delta, 0.0, 360.0)
		return   # die Regie der Zwischensequenz führt (set_view)
	_nuke_step(delta)
	# ZOOM. Die Grenze wandert mit der Pivothöhe, also muss das Ziel jeden Frame nachgeklemmt werden –
	# sonst hinge nach der Fahrt vom Dach nach unten ein Ziel weit jenseits des Erlaubten.
	_zoom_ziel = clampf(_zoom_ziel, _zoom_min(), _zoom_max())
	if not is_equal_approx(distance, _zoom_ziel):
		distance = lerpf(distance, _zoom_ziel, _zug(Config.CAMERA_ZOOM_SMOOTH, delta))
		if absf(distance - _zoom_ziel) < 0.01:
			distance = _zoom_ziel
		_update_offset()
		# Jenseits von ZOOM_MAX (Dach, Spinne) wächst die Sichtweite mit: der obere Bildrand trifft den Boden erst
		# 1,9 × Zoom hinter dem Pivot (Zoom 150: 290 m von der Kamera), bei far 300 fehlte dort die Stadt.
		camera.far = maxf(300.0, distance * 2.0 + 120.0)
		_thin_fog()

	# DREHUNG (Q/E gehalten, stufenlos). Wie beim Schieben läuft die Geschwindigkeit gedämpft hinter der
	# gewollten her, statt hart ein- und auszuschalten – sonst ruckte die ganze Stadt beim Antippen.
	_turn_input(delta)
	if absf(_dreh_tempo) > 0.01:
		rotation_degrees.y = wrapf(rotation_degrees.y + _dreh_tempo * delta, 0.0, 360.0)

	# ETAGENHÖHE (sinkt beim weiten Zoom auf die Straße zurück, siehe _pivot_ziel) – über dem Boden unter dem Pivot;
	# unter der Straße absolut (pivot_abs_y, _ziel_hoehe)
	var hoehe := _ziel_hoehe() + _nuke_lift
	if not is_equal_approx(position.y, hoehe):
		position.y = lerpf(position.y, hoehe, _zug(Config.CAMERA_FLOOR_SMOOTH, delta))
		if absf(position.y - hoehe) < 0.02:
			position.y = hoehe

	var input_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_dir.x += 1.0
	if ChatLine.typing: input_dir = Vector2.ZERO   # Chat + Cheats (2026-11-22): Buchstaben/Caret statt Schieben

	# SCHIEBEN. Die Geschwindigkeit läuft gedämpft hinter der gewollten her, statt hart ein- und
	# auszuschalten. Sie skaliert mit dem Zoom, aber nur bis ZOOM_MAX – oben ist der Zoombereich größer,
	# und ohne Deckel schösse der Pivot bei Zoom 100 doppelt so schnell über die Stadt wie gewohnt.
	var soll := Vector3.ZERO
	if input_dir != Vector2.ZERO:
		_pan_hold = FOLLOW_PAUSE
		_nuke_released = true
		_fahrt_ziel = Vector3.INF   # wer selbst schiebt, bricht die Leertasten-Fahrt ab
		var richtung := global_transform.basis.x * input_dir.x + global_transform.basis.z * input_dir.y
		richtung.y = 0.0
		soll = richtung.normalized() * Config.CAMERA_PAN_SPEED \
			* (minf(distance, Config.ZOOM_MAX) / Config.ZOOM_DEFAULT)
	else:
		_pan_hold = maxf(0.0, _pan_hold - delta)
	_schub = _schub.lerp(soll, _zug(Config.CAMERA_PAN_SMOOTH, delta))
	if _schub.length_squared() > 0.0001:
		position += _schub * delta
		_clamp_to_city()

	# FAHRT auf einen Punkt (Leertaste, Minimap-Klick): weich hin statt hart gesetzt.
	if _fahrt_ziel != Vector3.INF:
		var ziel := Vector3(_fahrt_ziel.x, position.y, _fahrt_ziel.z)
		position = position.lerp(ziel, _zug(Config.CAMERA_FOCUS_SMOOTH, delta))
		if Vector2(position.x - ziel.x, position.z - ziel.z).length() < 0.05:
			position.x = ziel.x
			position.z = ziel.z
			_fahrt_ziel = Vector3.INF
		_clamp_to_city()


## Atombombe ist bei spot eingeschlagen: Kamera auf den Pilz ziehen (siehe NUKE_VIEW). Von combat.gd angestoßen.
func nuke_view(spot: Vector3) -> void:
	if not NUKE_VIEW or cinematic or _sc_phase != ScopeState.OFF:   # ZIELFERNROHR (2026-11-25): im Visier führt der Spieler
		return
	if Vector2(spot.x - position.x, spot.z - position.z).length() > NUKE_VIEW_RANGE:
		return
	if not _nuke_active:
		_nuke_from_pos = position
		_nuke_from_zoom = _zoom_ziel
		_nuke_w = 0.0
	_nuke_active = true
	_nuke_released = false
	_nuke_hold = NUKE_VIEW_IN + NUKE_VIEW_HOLD
	var forward := -global_transform.basis.z   # die Kamera hängt hinter dem Pivot (+z) und schaut nach -z
	forward.y = 0.0
	_nuke_pivot = Vector3(spot.x, position.y, spot.z) + forward.normalized() * NUKE_VIEW_SHIFT


func _nuke_step(delta: float) -> void:
	if not _nuke_active:
		return
	_nuke_hold -= delta
	var rising := _nuke_hold > 0.0 and not _nuke_released
	_nuke_w = move_toward(_nuke_w, 1.0 if rising else 0.0, delta / (NUKE_VIEW_IN if rising else NUKE_VIEW_OUT))
	var w := smoothstep(0.0, 1.0, _nuke_w)
	pitch_deg = lerpf(Config.CAMERA_PITCH_DEG, NUKE_VIEW_PITCH, w)
	camera.rotation.x = -deg_to_rad(pitch_deg)
	if not _nuke_released:
		_zoom_ziel = lerpf(_nuke_from_zoom, maxf(_nuke_from_zoom, NUKE_VIEW_ZOOM), w)
		position.x = lerpf(_nuke_from_pos.x, _nuke_pivot.x, w)
		position.z = lerpf(_nuke_from_pos.z, _nuke_pivot.z, w)
		_clamp_to_city()
	_nuke_lift = NUKE_VIEW_LIFT * w
	_update_offset()
	if _nuke_w <= 0.0 and not rising:
		_nuke_active = false
		_nuke_lift = 0.0


## Wackeln und Grollen als Bildversatz der Kamera (h/v_offset). Der Versatz liegt neben Pivot, Drehung und Zoom –
## darum wirkt er auch, während die Regie per set_view führt. In der Sequenz wächst er mit dem Abstand: Eine Totale
## aus 300 m zeigte die 0,35 m des Spiels gar nicht, eine Explosion im Bild bliebe dort ohne Ruck.
func _quake(delta: float) -> void:
	if _rumble_time > 0.0:
		_rumble_time -= delta
		if _rumble_time <= 0.0:
			_rumble = 0.0
	var quake := maxf(_shake, _rumble)
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 2.2)
	if _sc_phase != ScopeState.OFF:
		_sc_quake = quake   # ZIELFERNROHR (2026-11-25): im Visier bebt nur der Winkel (scope_step, quake · SCOPE_QUAKE_DEG), kein Versatz
		return
	if quake > 0.0:
		var reach := clampf(distance / Config.ZOOM_DEFAULT, 0.5, 6.0) if cinematic else 1.0
		camera.h_offset = randf_range(-1.0, 1.0) * quake * 0.35 * reach
		camera.v_offset = randf_range(-1.0, 1.0) * quake * 0.35 * reach
	elif camera.h_offset != 0.0 or camera.v_offset != 0.0:
		# Beben vorbei: Versatz auf null. Sonst bliebe der letzte Ruck stehen – ein Grollen hört abrupt auf.
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## Tiefennebel jenseits von ZOOM_MAX ausdünnen: Die Dichte fällt mit ZOOM_MAX / Zoom, damit der Pivot im Bild so
## dunstig bleibt wie bei Zoom 70. Gerechnet wird gegen den zuletzt angewandten Faktor, nicht gegen einen festen
## Grundwert – so bleibt ein Wert vom Grafik-Regler (graphics_panel) erhalten.
func _thin_fog() -> void:
	var scale := clampf(Config.ZOOM_MAX / maxf(distance, 1.0), 0.3, 1.0)
	if is_equal_approx(scale, _fog_scale) or not is_inside_tree():
		return
	var world := get_world_3d()
	var env: Environment = world.environment if world != null else null
	if env == null:
		return
	env.fog_density = env.fog_density / _fog_scale * scale
	_fog_scale = scale


func _update_offset() -> void:
	var pitch := deg_to_rad(pitch_deg)
	camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * distance


# ==============================================================================
#  ZWISCHENSEQUENZ (mission/cutscene_player.gd)
# ==============================================================================

## Q/E gehalten -> gedämpftes Drehtempo (_dreh_tempo, Grad je Sekunde). Gemeinsam für Spiel und Zwischensequenz.
func _turn_input(delta: float) -> void:
	var dreh_soll := 0.0
	if Input.is_key_pressed(KEY_Q):
		dreh_soll -= Config.CAMERA_TURN_SPEED
	if Input.is_key_pressed(KEY_E):
		dreh_soll += Config.CAMERA_TURN_SPEED
	if ChatLine.typing: dreh_soll = 0.0   # Chat + Cheats (2026-11-22): Q/E sind beim Tippen Buchstaben
	_dreh_tempo = lerpf(_dreh_tempo, dreh_soll, _zug(Config.CAMERA_TURN_SMOOTH, delta))


## Die Regie übernimmt. Laufende Fahrten, Schub und Drehung werden verworfen – sie gehörten zum Spiel vor der Sequenz
## und liefen danach sonst einfach weiter. Wackeln und Grollen bleiben: Sie klingen auch in der Sequenz ab (_quake),
## und eine Regel „Explosion, Bildschirm wackeln, Sequenz zeigt das Loch“ soll in der ersten Einstellung noch beben.
func begin_cinematic() -> void:
	if _sc_phase != ScopeState.OFF:
		scope_exit(true)   # ZIELFERNROHR (2026-11-25): die Regie bekommt die Iso-Kamera, sofort
	cinematic = true
	cine_yaw_offset = 0.0
	cine_zoom_scale = 1.0
	cine_drift_yaw = 0.0
	cine_drift_zoom = 1.0
	cine_input_ms = 0
	_nuke_active = false   # die Regie führt; end_cinematic stellt die Spielneigung ohnehin zurück
	_fahrt_ziel = Vector3.INF
	_schub = Vector3.ZERO
	_dreh_tempo = 0.0
	_pan_hold = 0.0


## Eine Einstellung setzen: dieselbe Geometrie wie im Editor (editor_camera.gd, editor_markers.shot_geometry) –
## Pivot auf pivot, um yaw gedreht, Kamera um pitch geneigt im Abstand zoom dahinter. Die Sichtweite wächst mit:
## Eine Totale aus 300 m sähe mit den 300 m des Spiels nur Nebel.
func set_view(pivot: Vector3, zoom: float, yaw: float, pitch: float) -> void:
	if _sc_phase != ScopeState.OFF:
		scope_exit(true)   # ZIELFERNROHR (2026-11-25)
	position = pivot
	rotation_degrees.y = wrapf(yaw + cine_yaw_offset + cine_drift_yaw, 0.0, 360.0)   # + eigene Drehung des Spielers (Q/E) + Eigenbewegung
	pitch_deg = clampf(pitch, 1.0, 89.9)
	distance = maxf(zoom, 1.0) * cine_zoom_scale * cine_drift_zoom   # × eigener Zoom des Spielers (Mausrad, cine_zoom_by) × Zoom-Atmen
	camera.rotation.x = -deg_to_rad(pitch_deg)
	camera.far = clampf(distance * 2.0 + 260.0, 300.0, 2400.0)
	_update_offset()


## ZOOMEN IN DER ZWISCHENSEQUENZ (Nutzer 2026-10-27: „bei Cutscenes, wo die Kamera fixiert, darf ich trotzdem die Kamera
## schwenken mit Q oder E und zoomen“): Das Mausrad ändert einen Faktor auf den Abstand der Regie (wie cine_yaw_offset die
## Drehung) – set_view rechnet ihn in jede Einstellung ein, auch in eine Fahrt. Gleicher Schritt wie im Spiel, je Raste ~10 %.
func cine_zoom_by(amount: float) -> void:
	if not cinematic:
		return
	cine_input_ms = Time.get_ticks_msec()
	var old := cine_zoom_scale
	cine_zoom_scale = clampf(cine_zoom_scale * (1.0 + amount / (Config.ZOOM_STEP * 10.0)), CINE_ZOOM_MIN, CINE_ZOOM_MAX)
	distance = maxf(distance / old * cine_zoom_scale, 1.0)
	camera.far = clampf(distance * 2.0 + 260.0, 300.0, 2400.0)
	_update_offset()


## Die Regie gibt ab: Spielneigung, Spielsichtweite, Zoom auf zoom (in den erlaubten Bereich geklemmt) – ab dem
## nächsten Bild führen wieder Tasten und Dämpfung.
func end_cinematic(zoom: float) -> void:
	if _sc_phase != ScopeState.OFF:
		scope_exit(true)   # ZIELFERNROHR (2026-11-25)
	cinematic = false
	cine_drift_yaw = 0.0
	cine_drift_zoom = 1.0
	pitch_deg = Config.CAMERA_PITCH_DEG
	camera.rotation.x = -deg_to_rad(pitch_deg)
	camera.far = 300.0
	_fahrt_ziel = Vector3.INF
	_zoom_ziel = clampf(zoom, _zoom_min(), _zoom_max())
	distance = _zoom_ziel
	_update_offset()
	_clamp_to_city()


# ==============================================================================
#  ZIELFERNROHR (2026-11-25) – Ego-Sicht durchs Fernrohr der Long Range Rifle
#  Vertrag S/zielfernrohr/VERTRAG.md §3 (Kamera, Übergang, Gefühl) und §8.1 (Schnittstelle)
# ==============================================================================
## Nutzer 24.11.: „… die kamera sieht aus der ego perspektive des schützen ich sehe in das fernglass und kann bis 10 fach reinzoomen.
## wenn ich mit dem mouse rad bis zum ende rauszoome wechsel ich wieder in die iso sicht.“ – „das muss einfach nur mega gut aussehen“.
##
## WER FÜHRT: sniper_scope.gd (Steuerknoten unter main, Priorität −20, von _scope_spawn angelegt) ruft scope_enter, scope_exit,
## scope_look, scope_set_mag_index, scope_kick und je Bild scope_step. scope_step setzt Pose, Fokus, Zeitplan und ALLE Werte in
## ScopeState (scope_state.gd: nur Werte, nie Knoten – Exit 139). _process kehrt im Visier nach ground_y und _quake sofort zurück
## (wie bei cinematic); fehlt der Steuerknoten (Testszene), ruft es scope_step selbst.
## PIVOT = FOKUS (Befund 3): Nur die KAMERA sitzt am Auge (global_transform, h/v_offset 0). Der Pivot steht auf dem gedämpften Boden-
## punkt unter dem Fadenkreuz – Wachzone, Autos, Regen, Brandstufen, Straßentaten, Nachrücker und ground_y arbeiten so am Ziel, ohne
## Haken in ihren Dateien. distance, _zoom_ziel, pitch_deg und rotation.y bleiben unberührt: Alle zoomabhängigen Leser sehen den
## Iso-Zoom. Das Ohr sitzt, solange die Welt umgeschaltet ist, am Auge; im Flug gleitet es zwischen Iso-Pivot und Auge.
## BLICK: nur aus der Maus (Gieren/Nicken, Grad) plus Schwanken, Rückstoß und Beben – nie aus dem animierten Kopf (Idle-Drehen,
## Atmen, Treffer-Zucken führten sonst das Bild). Die Ziellinie ist die echte Kameraachse: Was man sieht, trifft man.
## SICHERUNG (_sc_iso): Lage, Drehung, Zoom, Zoomziel, Neigung, Kamera fov/near/far/cull_mask/Lage/Drehung, Ohr – am Ende von OUT
## absolut zurück, dann _update_offset(). Übergänge in ECHTZEIT (Time.get_ticks_usec): delta ist gedeckelt und taugt nicht als Uhr.
## Ohne Fernrohr (_sc_phase == ScopeState.OFF) ist alles bitgleich: Die Haken oben fragen nur diese eine Zahl.
## AUGPUNKT: Vertrag „Kopf + (0; 0,12; 0,09)“ ging von einer Figur aus, die nach +Z schaut. humanoid_builder baut sie mit Blick nach
## −Z („Ursprung = Füße, Blickrichtung -Z“) – darum −0,09: Auge VOR dem Gesicht, die Bildebene (near 0,2) endet ≤ 0,31 m vor der
## Körperachse, innerhalb AGENT_RADIUS 0,4 (kein Blick durch die Wand). Das Maß wächst mit der Körpergröße (body_height / 1,8).

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const SNIPER_SCOPE_PATH := "res://scripts/camera/sniper_scope.gd"

## Phase gewechselt (ScopeState.OFF/IN/ON/OUT). Die Werte selbst stehen in ScopeState.
signal scope_state_changed(phase: int)

# --- Zeitplan in Sekunden Echtzeit (Vertrag §3.3) ---
const SCOPE_IN_TIME := 0.56          # Hinein: Tauchflug 0–0,42, Iris zu 0,34–0,42, Schwarz 0,42–0,46, Okular auf 0,46–0,56
const SCOPE_FLY_END := 0.42
const SCOPE_IRIS_FROM := 0.34
const SCOPE_SWITCH := 0.42           # Umschalten der Welt im Schwarz (world = true, serial + 1)
const SCOPE_BLACK_END := 0.46
const SCOPE_DOME_FROM := 0.10        # Himmelskuppel + Fern-Überblendung blenden im Flug ein (nur ferne Bildpunkte)
const SCOPE_DOME_TO := 0.34
const SCOPE_JUMP_DIST := 120.0       # Auge so weit (m) von der Iso-Kamera: Sprung statt Flug
const SCOPE_JUMP_SWITCH := 0.12      # Sprung: Iris zu 0–0,12, Schwarz bis 0,16, Okular mit Störrauschen 0,25 s
const SCOPE_JUMP_BLACK_END := 0.16
const SCOPE_JUMP_END := 0.41
const SCOPE_OUT_TIME := 0.42         # Hinaus: Okular zum Punkt 0–0,10, Schwarz 0,10–0,14, Rückflug 0,14–0,42
const SCOPE_OUT_SWITCH := 0.10
const SCOPE_OUT_BLACK_END := 0.14
const SCOPE_OUT_IRIS_END := 0.30
const SCOPE_OUT_DOME_END := 0.34
const SCOPE_OUT_PUNCH := 0.4         # „Zoom-out-Schlag“: FOV +40 % beim Zusammenziehen des Okulars
const SCOPE_ABORT_TIME := 0.3        # Abbruch im Flug: rückwärts in so vielen Sekunden
const SCOPE_MIN_BLACK_FRAMES := 2    # Schwarz hält mindestens so viele Bilder (Module schalten darin um), auch bei langem Bild
const SCOPE_HUD_FADE := 0.15         # Iso-HUD blendet in so vielen Sekunden aus bzw. ein (sniper_scope)
const SCOPE_HUD_IN_FROM := 0.27      # ... beim Hinaus ab hier
const SCOPE_OPEN_BACK := 0.9         # ease_out_back-Faktor des Okulars: rund 3 % Überschwingen
# --- Kamera ---
const SCOPE_FLY_FOV := 34.0          # FOV an der Schulter (Tauchflug 40 -> 34)
const SCOPE_SHOULDER := Vector3(0.42, 0.12, 1.25)   # Schulterpunkt: rechts, oben, ZURÜCK (Meter, vom Auge)
const SCOPE_SHOULDER_PROBE := 0.15   # Kugeltest Auge -> Schulter (Wand: kürzen)
const SCOPE_EYE_LOCAL := Vector3(0.0, 0.12, -0.09)  # Auge im Kopf-Gelenk (Figur schaut nach -Z, siehe oben), × body_height / 1,8
const SCOPE_EYE_LIFT := 0.10         # Kugeltest beginnt so weit über dem Kopf-Gelenk
const SCOPE_EYE_PROBE := 0.1         # Kugelradius Kopfmitte -> Auge
const SCOPE_EYE_FALLBACK := 0.93     # ohne Kopf-Gelenk: Augenhöhe als Anteil der Körpergröße
const SCOPE_EYE_SMOOTH := 12.0       # Glättung des Augpunkts (_zug)
const SCOPE_EYE_JUMP := 1.0          # weiter gesprungen (Teleport): sofort
const SCOPE_PROBE_BACK := 0.02       # bei Treffer so weit vor der Wand
const SCOPE_NEAR := 0.2
const SCOPE_PITCH_MIN := -70.0
const SCOPE_PITCH_MAX := 55.0
const SCOPE_LOOK_MIN := 3.0          # erster Blick: näher als das -> Blickrichtung des Agenten, waagerecht
const SCOPE_FOCUS_SMOOTH := 4.0      # Pivot = Fokus, gedämpft auf xz (auch bei Sprüngen)
const SCOPE_FOCUS_AHEAD := 80.0      # ohne Fadenkreuz-Treffer: so weit voraus am Boden
const SCOPE_ZOOM_RATE := 14.0        # Istvergrößerung folgt ln(Raste) mit dieser Rate (je Raste ~0,15 s)
# --- Gefühl (nur Kamera-Winkel in Grad, nie Meter; Vertrag §3.4) ---
const SCOPE_KICK := Vector3(0.9, 0.25, 0.7)          # Rückstoß-Spitze: Nicken hoch, Gieren ±, Rollen ±
const SCOPE_KICK_OMEGA := 16.0       # Feder (rad/s) ...
const SCOPE_KICK_ZETA := 0.45        # ... und Dämpfung: rund 20 % Überschwingen, ruhig nach 0,35 s
const SCOPE_KICK_STEP := 0.004       # Integrationsschritt der Feder (stabil bei jedem Bildtakt)
const SCOPE_CHAMBER_BACK := 0.45     # Kammerschlag zurück ...
const SCOPE_CHAMBER_BACK_KICK := Vector3(-0.3, 0.0, 0.5)
const SCOPE_CHAMBER_FWD := 0.72      # ... und vor (Sekunden nach dem Schuss)
const SCOPE_CHAMBER_FWD_KICK := Vector3(0.15, 0.0, -0.3)
const SCOPE_QUAKE_DEG := 0.3         # Beben je Einheit _shake/_rumble als Winkelzittern
const SCOPE_SWAY := 0.05             # Schwanken stehend (A), rein kosmetisch – die Streuung zeigt die Ellipse im Absehen
const SCOPE_SWAY_WALK := 2.0         # gehend × 2 ...
const SCOPE_WALK_SPEED := 0.3        # ... ab diesem Tempo (m/s, aim_speed)
const SCOPE_STEP_BOB := 0.12         # Schrittwippen senkrecht (Grad) ...
const SCOPE_STEP_HZ := 1.7           # ... und Takt
const SCOPE_BREATH_IN := 0.35        # Luft anhalten (Shift): A fällt in so vielen Sekunden ...
const SCOPE_BREATH_MIN := 0.2        # ... auf diesen Anteil
const SCOPE_BREATH_HOLD := 4.0       # höchstens so lange
const SCOPE_BREATH_PENALTY := 2.0    # danach so lange unruhiger ...
const SCOPE_BREATH_PENALTY_GAIN := 1.5
const SCOPE_TREMOR_HZ := 7.0         # ... mit Zittern
const SCOPE_TREMOR_DEG := 0.02
const SCOPE_BREATH_RECOVER := 2.5    # Atemvorrat von leer bis voll

## combat (setzt sniper_scope nach dem Aufbau): eine gegriffene sichtbare Figur zählt mit ihrem Präzisionspunkt als Fokus
var scope_combat = null
## Shift gehalten (setzt sniper_scope je Bild): Luft anhalten
var scope_breath_held := false

var _ohr: AudioListener3D = null
var _sc_phase := 0                       # ScopeState.OFF/IN/ON/OUT
var _sc_agent: Node3D = null             # der Schütze (nur Instanzfeld, nie statisch)
var _sc_t0_us := 0                       # Beginn des laufenden Zeitplans (IN/OUT), Echtzeit
var _sc_last_us := 0
var _sc_step_frame := -1                 # Bild des letzten scope_step (Rückfall in _process)
var _sc_world := false                   # Welt umgeschaltet (zwischen den beiden Schwarzbildern)
var _sc_jump := false                    # Hinein als Sprung (Auge > SCOPE_JUMP_DIST von der Iso-Kamera)
var _sc_jump_out := false
var _sc_abort := false                   # Abbruch im Flug: Hinein-Kurven rückwärts
var _sc_abort_from := 0.0
var _sc_black_frames := 0
var _sc_iso := {}                        # Sicherung der Iso-Werte (String-Schlüssel)
var _sc_iso_xf := Transform3D.IDENTITY   # Iso-Kamera (Welt) beim Eintritt: T_iso
var _sc_iso_pos := Vector3.ZERO          # Iso-Pivot beim Eintritt
var _sc_out_pivot := Vector3.ZERO
var _sc_shoulder_xf := Transform3D.IDENTITY
var _sc_out_iris0 := 1.0
var _sc_yaw := 0.0                       # Blick des Spielers (Grad; Gieren wie rotation.y, Nicken + = hoch)
var _sc_pitch := 0.0
var _sc_eye := Vector3.ZERO
var _sc_focus := Vector3.ZERO
var _sc_aim := Vector3.INF               # letzter Fadenkreuz-Punkt (ungedämpft) – die Maus landet am Ende dort
var _sc_range := 0.0
var _sc_lnmag := 0.0                     # ln(Istvergrößerung)
var _sc_quake := 0.0
var _sc_jit := Vector2.ZERO
var _sc_kick := Vector3.ZERO             # Rückstoß-Feder (Grad): x Nicken, y Gieren, z Rollen
var _sc_kick_v := Vector3.ZERO
var _sc_kick_us := -1                    # Zeit des letzten eigenen Schusses (Kammerschlag), -1 = keiner
var _sc_kick_stage := 0
var _sc_sway := Vector2.ZERO             # x Gieren, y Nicken (Grad)
var _sc_sway_t := 0.0
var _sc_step_t := 0.0
var _sc_walk := 0.0
var _sc_steady := 0.0
var _sc_breath := 1.0
var _sc_penalty := 0.0
var _sc_need_release := false
var _sc_shape: SphereShape3D = null
var _sc_query: PhysicsShapeQueryParameters3D = null
var _sc_ray: PhysicsRayQueryParameters3D = null


## Steuerknoten anlegen (aus _ready, ein Bild später): genau einer, nur an der Spielszene (main kennt _world_ready – Testszenen mit
## eigener Kamera bleiben ohne). Per load() hinter ResourceLoader.exists: Fehlt die Datei, gibt es eben kein Fernrohr.
func _scope_spawn() -> void:
	if not is_inside_tree():
		return
	var scene := get_tree().current_scene
	if scene == null or scene.get("_world_ready") == null or scene.get_node_or_null(^"SniperScope") != null:
		return
	if not ResourceLoader.exists(SNIPER_SCOPE_PATH):
		return
	var script: Variant = load(SNIPER_SCOPE_PATH)
	if not (script is GDScript) or not (script as GDScript).can_instantiate():
		return
	var node: Variant = (script as GDScript).new()
	if not (node is Node):
		return
	(node as Node).name = "SniperScope"
	(node as Node).set("rig", self)
	scene.add_child(node as Node)


## Szenenabbau mitten im Visier: der gemeinsame Zustand gehört der nächsten Szene nicht (sniper_scope stellt Maus und HUD zurück)
func _exit_tree() -> void:
	if _sc_phase != ScopeState.OFF:
		_sc_phase = ScopeState.OFF
		_sc_agent = null
		ScopeState.reset()


## Läuft gerade ein Visier (hinein, drin, hinaus)?
func scope_active() -> bool:
	return _sc_phase != ScopeState.OFF


## Augpunkt des Schützen (Welt, geglättet, vor Wänden zurückgezogen)
func scope_eye() -> Vector3:
	return _sc_eye


## Letzter Fadenkreuz-Punkt (ungedämpft; ohne Treffer weit voraus) – sniper_scope setzt die Maus am Ende von OUT dorthin
func scope_aim_point() -> Vector3:
	return _sc_aim


## Deckkraft der Iso-Anzeigen 0..1 im laufenden Zeitplan (sniper_scope blendet damit das HUD): hinein in SCOPE_HUD_FADE aus, im Visier
## 0, hinaus ab SCOPE_HUD_IN_FROM ein, beim Abbruch im Flug mit den Kurven rückwärts
func scope_hud_alpha() -> float:
	if _sc_phase == ScopeState.OFF:
		return 1.0
	if _sc_phase == ScopeState.ON:
		return 0.0
	var t := _scope_clock()
	if _sc_phase == ScopeState.IN:
		return 1.0 - clampf(t / SCOPE_HUD_FADE, 0.0, 1.0)
	if _sc_abort:
		var te := _sc_abort_from * (1.0 - clampf(t / SCOPE_ABORT_TIME, 0.0, 1.0))
		return 1.0 - clampf(te / SCOPE_HUD_FADE, 0.0, 1.0)
	return clampf((t - SCOPE_HUD_IN_FROM) / SCOPE_HUD_FADE, 0.0, 1.0)


## Eintritt (Vertrag §1.1, §3.3): Iso sichern, Auge und ersten Blick bestimmen (vom Auge auf look_at, näher als SCOPE_LOOK_MIN bzw.
## ungültig: Blickrichtung des Agenten waagerecht), Startstufe mag_index (Raste in ScopeState.MAGS), Zeitplan HINEIN starten.
## false: schon im Visier, Zwischensequenz, kein gültiger Agent.
func scope_enter(agent: Node3D, look_at: Vector3, mag_index: int) -> bool:
	if _sc_phase != ScopeState.OFF or agent == null or not is_instance_valid(agent) or cinematic or not is_inside_tree():
		return false
	var now := Time.get_ticks_usec()
	_sc_iso = {
		"position": position, "yaw": rotation_degrees.y, "distance": distance, "zoom": _zoom_ziel, "pitch": pitch_deg,
		"fov": camera.fov, "near": camera.near, "far": camera.far, "cull_mask": camera.cull_mask,
		"cam_pos": camera.position, "cam_rot": camera.rotation, "ohr": _ohr.position if _ohr != null else Vector3.ZERO,
	}
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	_sc_iso_xf = camera.global_transform
	_sc_iso_pos = position
	_sc_agent = agent
	_sc_eye = _scope_eye_point(agent)
	var to := look_at - _sc_eye
	if look_at.is_finite() and to.length() >= SCOPE_LOOK_MIN:
		to = to.normalized()
		_sc_yaw = rad_to_deg(atan2(-to.x, -to.z))
		_sc_pitch = rad_to_deg(asin(clampf(to.y, -1.0, 1.0)))
	else:
		var f := -agent.global_transform.basis.z
		_sc_yaw = rad_to_deg(atan2(-f.x, -f.z)) if Vector2(f.x, f.z).length_squared() > 0.0001 else rotation_degrees.y
		_sc_pitch = 0.0
	_sc_pitch = clampf(_sc_pitch, SCOPE_PITCH_MIN, SCOPE_PITCH_MAX)
	_sc_kick = Vector3.ZERO
	_sc_kick_v = Vector3.ZERO
	_sc_kick_us = -1
	_sc_kick_stage = 0
	_sc_sway = Vector2.ZERO
	_sc_sway_t = 0.0
	_sc_step_t = 0.0
	_sc_walk = 0.0
	_sc_steady = 0.0
	_sc_breath = 1.0
	_sc_penalty = 0.0
	_sc_need_release = false
	_sc_quake = 0.0
	_sc_jit = Vector2.ZERO
	_sc_world = false
	_sc_abort = false
	_sc_black_frames = 0
	_sc_lnmag = 0.0
	var look := _scope_basis().z * -1.0
	_sc_focus = _scope_focus_target(look)
	_sc_jump = _sc_eye.distance_to(_sc_iso_xf.origin) > SCOPE_JUMP_DIST
	ScopeState.mag_index = clampi(mag_index, 0, ScopeState.MAGS.size() - 1)
	# Fahrten und Schub der Iso-Kamera gehören zur Zeit davor (wie begin_cinematic)
	_schub = Vector3.ZERO
	_dreh_tempo = 0.0
	_pan_hold = 0.0
	camera.far = ScopeState.FAR   # ab Flugbeginn: Kuppel und Fern-Überblendung brauchen die Ferne schon im Flug
	_sc_t0_us = now
	_sc_last_us = now
	_sc_step_frame = -1
	_sc_phase = ScopeState.IN
	ScopeState.phase = ScopeState.IN
	ScopeState.t = 0.0
	ScopeState.world = false
	ScopeState.iris = 1.0
	ScopeState.dome = 0.0
	ScopeState.exit_kind = 1 if _sc_jump else 0   # Sprung: das Okular öffnet mit Störrauschen (Stil 1)
	ScopeState.agent_id = agent.get_instance_id()
	_scope_publish(look)
	scope_state_changed.emit(ScopeState.IN)
	return true


## Austritt (Vertrag §1.3, §3.3). instant: alles im selben Bild zurück (exit_kind 2). Sonst animiert: im Flug vor dem Umschalten
## rückwärts (SCOPE_ABORT_TIME), sonst Hinaus. kind 1 = Störung „SIGNAL LOST“, hold = so lange steht die Kamera vorher (Tod/Liegen 0,3 s).
func scope_exit(instant := false, kind := 0, hold := 0.0) -> void:
	if _sc_phase == ScopeState.OFF:
		return
	if instant:
		_scope_finish(2)
		return
	if _sc_phase == ScopeState.OUT:
		return
	var now := Time.get_ticks_usec()
	ScopeState.exit_kind = kind
	if _sc_phase == ScopeState.IN and not _sc_world:
		_sc_abort = true
		_sc_abort_from = maxf(float(now - _sc_t0_us) / 1000000.0, 0.0)
		_sc_t0_us = now
	else:
		_sc_abort = false
		_sc_out_iris0 = ScopeState.iris
		_sc_t0_us = now + int(maxf(hold, 0.0) * 1000000.0)
	_sc_black_frames = 0
	_sc_phase = ScopeState.OUT
	ScopeState.phase = ScopeState.OUT
	ScopeState.t = 0.0
	scope_state_changed.emit(ScopeState.OUT)


## Maus im Visier (Grad): Gieren frei 360°, Nicken in SCOPE_PITCH_MIN..MAX. Im Hinaus gesperrt.
func scope_look(d_yaw_deg: float, d_pitch_deg: float) -> void:
	if _sc_phase == ScopeState.OFF or _sc_phase == ScopeState.OUT:
		return
	_sc_yaw = wrapf(_sc_yaw + d_yaw_deg, -180.0, 180.0)
	_sc_pitch = clampf(_sc_pitch + d_pitch_deg, SCOPE_PITCH_MIN, SCOPE_PITCH_MAX)


## Raste setzen (0..8 = ScopeState.MAGS); i < 0 = Austritt (Mausrad unter 1×). Die Istvergrößerung folgt gedämpft (scope_step).
func scope_set_mag_index(i: int) -> void:
	if i < 0:
		scope_exit()
		return
	ScopeState.mag_index = clampi(i, 0, ScopeState.MAGS.size() - 1)


## Eigener Schuss (combat.scope_shot über sniper_scope): Rückstoß als Federstoß, Kammerschlag nach 0,45 und 0,72 s. Danach steht das
## Ziel wieder genau dort, wo es war (die Feder schwingt auf null, Gieren/Nicken des Spielers bleiben unberührt).
func scope_kick() -> void:
	if _sc_phase == ScopeState.OFF:
		return
	var yaw_sign := 1.0 if randf() < 0.5 else -1.0
	var roll_sign := 1.0 if randf() < 0.5 else -1.0
	_scope_impulse(Vector3(SCOPE_KICK.x, SCOPE_KICK.y * yaw_sign, SCOPE_KICK.z * roll_sign))
	_sc_kick_us = Time.get_ticks_usec()
	_sc_kick_stage = 0


## JE BILD (sniper_scope, Priorität −20; sonst _process): Auge, Atem, Schwanken, Rückstoß, Fadenkreuz-Strahl und Fokus, Zeitplan,
## Kamera und Pivot, Ohr – und ScopeState. delta wird nicht benutzt (Echtzeit, siehe Kopf).
func scope_step(_delta: float) -> void:
	if _sc_phase == ScopeState.OFF:
		return
	_sc_step_frame = Engine.get_process_frames()
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _sc_last_us) / 1000000.0, 0.0, 0.1)
	_sc_last_us = now
	var agent := _scope_agent()
	if agent == null and _sc_phase != ScopeState.OUT:
		scope_exit(true)   # Schütze freigegeben oder aus dem Baum: sofort zurück
		return
	if agent != null and _sc_phase != ScopeState.OUT:   # im Hinaus steht das Auge (kein Ritt auf dem Ragdoll)
		var raw := _scope_eye_point(agent)
		_sc_eye = raw if raw.distance_to(_sc_eye) > SCOPE_EYE_JUMP else _sc_eye.lerp(raw, _zug(SCOPE_EYE_SMOOTH, dt))
	_scope_step_breath(dt)
	_scope_step_sway(agent, dt)
	_scope_step_kick(dt, now)
	_sc_jit = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * (_sc_quake * SCOPE_QUAKE_DEG) if _sc_quake > 0.0 \
		else Vector2.ZERO
	var basis := _scope_basis()
	var look := basis.z * -1.0
	if _sc_phase != ScopeState.OUT:
		var target := _scope_focus_target(look)
		var k := _zug(SCOPE_FOCUS_SMOOTH, dt)
		_sc_focus = Vector3(lerpf(_sc_focus.x, target.x, k), target.y, lerpf(_sc_focus.z, target.z, k))
	var t := float(now - _sc_t0_us) / 1000000.0
	if _sc_phase == ScopeState.IN:
		_scope_run_in(t, basis)
	elif _sc_phase == ScopeState.ON:
		_scope_run_on(basis, dt)
	else:
		_scope_run_out(t, basis)
	if _sc_phase == ScopeState.OFF:
		return   # eben zu Ende (_scope_finish hat alles zurückgestellt)
	if _sc_world and _ohr != null:
		_ohr.global_position = _sc_eye
	_scope_publish(look)


## HINEIN: Tauchflug zur Schulter, Iris zu, Umschalten im Schwarz, Okular auf (Überschwingen), Vergrößerung 1× -> Startstufe
func _scope_run_in(t: float, basis: Basis) -> void:
	var sw := SCOPE_JUMP_SWITCH if _sc_jump else SCOPE_SWITCH
	var black_end := SCOPE_JUMP_BLACK_END if _sc_jump else SCOPE_BLACK_END
	var end := SCOPE_JUMP_END if _sc_jump else SCOPE_IN_TIME
	if not _sc_world and t >= sw:
		_scope_switch_in()
	if _sc_world and t > black_end and _sc_black_frames < SCOPE_MIN_BLACK_FRAMES:
		_sc_t0_us += int((t - black_end) * 1000000.0)   # Zeitplan anhalten, bis genug Bilder schwarz waren
		t = black_end
	ScopeState.t = clampf(t / end, 0.0, 1.0)
	ScopeState.iris = _scope_in_iris(t)
	ScopeState.dome = _scope_in_dome(t)
	if not _sc_world:
		_scope_place_flight(t)
		return
	var open := clampf((t - black_end) / (end - black_end), 0.0, 1.0)
	_sc_lnmag = log(float(ScopeState.MAGS[ScopeState.mag_index])) * _ease_out_cubic(open)   # ohne Rastton
	_scope_place_eye(basis)
	if t <= black_end:
		_sc_black_frames += 1
	if t >= end:
		_sc_phase = ScopeState.ON
		ScopeState.phase = ScopeState.ON
		ScopeState.t = 1.0
		ScopeState.iris = 1.0
		ScopeState.dome = 1.0
		ScopeState.exit_kind = 0
		scope_state_changed.emit(ScopeState.ON)


## IM VISIER: Vergrößerung gedämpft auf ln(m), Kamera am Auge
func _scope_run_on(basis: Basis, dt: float) -> void:
	var target := log(float(ScopeState.MAGS[ScopeState.mag_index]))
	_sc_lnmag = lerpf(_sc_lnmag, target, _zug(SCOPE_ZOOM_RATE, dt))
	if absf(_sc_lnmag - target) < 0.0005:
		_sc_lnmag = target
	ScopeState.t = 1.0
	ScopeState.iris = 1.0
	ScopeState.dome = 1.0
	_scope_place_eye(basis)


## HINAUS (bzw. Abbruch im Flug rückwärts): Okular zum Punkt + Zoom-out-Schlag, Schwarz (Welt zurück, Kamera an die Schulter), Rückflug
## zur Iso-Kamera, Blende öffnet als Kreis, Kuppel blendet aus. t < 0: Haltezeit (Tod/Liegen), die Kamera steht.
func _scope_run_out(t: float, basis: Basis) -> void:
	if _sc_abort:
		var u := clampf(t / SCOPE_ABORT_TIME, 0.0, 1.0)
		var te := _sc_abort_from * (1.0 - u)
		ScopeState.t = u
		ScopeState.iris = _scope_in_iris(te)
		ScopeState.dome = _scope_in_dome(te)
		_scope_place_flight(te)
		if u >= 1.0:
			_scope_finish(ScopeState.exit_kind)
		return
	t = maxf(t, 0.0)
	if _sc_world and t >= SCOPE_OUT_SWITCH:
		_scope_switch_out()
	if not _sc_world and t > SCOPE_OUT_BLACK_END and _sc_black_frames < SCOPE_MIN_BLACK_FRAMES:
		_sc_t0_us += int((t - SCOPE_OUT_BLACK_END) * 1000000.0)
		t = SCOPE_OUT_BLACK_END
	ScopeState.t = clampf(t / SCOPE_OUT_TIME, 0.0, 1.0)
	if _sc_world:
		var k := _ease_in_cubic(clampf(t / SCOPE_OUT_SWITCH, 0.0, 1.0))
		ScopeState.iris = _sc_out_iris0 * (1.0 - k)
		ScopeState.dome = 1.0
		_scope_place_eye(basis)
		camera.fov = minf(_scope_fov() * (1.0 + SCOPE_OUT_PUNCH * k), 120.0)
		return
	ScopeState.iris = _ease_out_cubic(clampf((t - SCOPE_OUT_BLACK_END) / (SCOPE_OUT_IRIS_END - SCOPE_OUT_BLACK_END), 0.0, 1.0))
	ScopeState.dome = 1.0 - smoothstep(SCOPE_OUT_BLACK_END, SCOPE_OUT_DOME_END, t)
	var e := _ease_out_cubic(clampf((t - SCOPE_OUT_BLACK_END) / (SCOPE_OUT_TIME - SCOPE_OUT_BLACK_END), 0.0, 1.0))
	position = _sc_out_pivot.lerp(_sc_iso_pos, e)
	var iso_fov := float(_sc_iso.get("fov", Config.CAMERA_FOV))
	if _sc_jump_out:
		camera.global_transform = _sc_iso_xf
		camera.fov = iso_fov
	else:
		var q0 := _sc_shoulder_xf.basis.get_rotation_quaternion()
		var q1 := _sc_iso_xf.basis.get_rotation_quaternion()
		camera.global_transform = Transform3D(Basis(q0.slerp(q1, e)), _sc_shoulder_xf.origin.lerp(_sc_iso_xf.origin, e))
		camera.fov = lerpf(SCOPE_FLY_FOV, iso_fov, e)
	if _ohr != null:
		_ohr.global_position = _sc_eye.lerp(_sc_iso_pos, e)   # das Ohr gleitet mit zurück an den Iso-Pivot
	if t <= SCOPE_OUT_BLACK_END:
		_sc_black_frames += 1
	if t >= SCOPE_OUT_TIME:
		_scope_finish(ScopeState.exit_kind)


## Umschalten im Schwarz der Iris: Welt auf Augenhöhe (die Module folgen der Flanke world), near 0,2
func _scope_switch_in() -> void:
	_sc_world = true
	_sc_black_frames = 0
	ScopeState.world = true
	ScopeState.serial = ScopeState.serial + 1
	camera.near = SCOPE_NEAR


## Zurückschalten im Schwarz des Hinaus: Welt zurück (Flanke), near zurück, Kamera an die Schulter (bzw. Sprung zur Iso-Kamera)
func _scope_switch_out() -> void:
	_sc_world = false
	_sc_black_frames = 0
	ScopeState.world = false
	camera.near = float(_sc_iso.get("near", 0.5))
	_sc_out_pivot = position
	_sc_jump_out = _sc_eye.distance_to(_sc_iso_xf.origin) > SCOPE_JUMP_DIST
	_sc_shoulder_xf = _scope_shoulder()


## Ende (normal oder sofort): Iso absolut zurück, ScopeState auf Iso (exit_kind bleibt bis zum nächsten Eintritt lesbar)
func _scope_finish(kind: int) -> void:
	_scope_restore_iso()
	_sc_world = false
	_sc_abort = false
	_sc_agent = null
	_sc_phase = ScopeState.OFF
	_sc_kick = Vector3.ZERO
	_sc_kick_v = Vector3.ZERO
	_sc_kick_us = -1
	_sc_quake = 0.0
	scope_breath_held = false
	ScopeState.phase = ScopeState.OFF
	ScopeState.t = 1.0
	ScopeState.world = false
	ScopeState.iris = 1.0
	ScopeState.dome = 0.0
	ScopeState.exit_kind = kind
	ScopeState.mag = 1.0
	ScopeState.fov = ScopeState.BASE_FOV
	ScopeState.steady = 0.0
	ScopeState.breath = 1.0
	ScopeState.agent_id = 0
	ScopeState.range_m = 0.0
	scope_state_changed.emit(ScopeState.OFF)


## Die gesicherten Iso-Werte absolut zurückschreiben (Vertrag §3.1), dann _update_offset()
func _scope_restore_iso() -> void:
	if _sc_iso.is_empty():
		return
	position = _sc_iso["position"]
	rotation_degrees.y = float(_sc_iso["yaw"])
	distance = float(_sc_iso["distance"])
	_zoom_ziel = float(_sc_iso["zoom"])
	pitch_deg = float(_sc_iso["pitch"])
	camera.fov = float(_sc_iso["fov"])
	camera.near = float(_sc_iso["near"])
	camera.far = float(_sc_iso["far"])
	camera.cull_mask = int(_sc_iso["cull_mask"])
	camera.position = _sc_iso["cam_pos"]
	camera.rotation = _sc_iso["cam_rot"]
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	if _ohr != null:
		_ohr.position = _sc_iso["ohr"]
	_update_offset()
	ground_y = ground_under(position.x, position.z)
	_sc_iso = {}


## Alle Werte für die Module (+10) und Haken: Phase, Welt, Vergrößerung, FOV, Auge, Blick, Fokus, Entfernung, Atem, Sichtweite
func _scope_publish(look: Vector3) -> void:
	ScopeState.phase = _sc_phase
	ScopeState.world = _sc_world
	ScopeState.mag = exp(_sc_lnmag)
	ScopeState.fov = _scope_fov()
	ScopeState.eye = _sc_eye
	ScopeState.look = look
	ScopeState.focus = _sc_focus
	ScopeState.range_m = _sc_range
	ScopeState.steady = _sc_steady
	ScopeState.breath = _sc_breath
	ScopeState.far = ScopeState.FAR
	ScopeState.fade_begin = ScopeState.FAR * ScopeState.FADE_BEGIN_K
	ScopeState.fade_end = ScopeState.FAR * ScopeState.FADE_END_K
	var agent := _scope_agent()
	if agent != null:
		ScopeState.agent_id = agent.get_instance_id()


## Kamera und Pivot im Tauchflug (bzw. beim Sprung an der Iso-Kamera): Ort ease-in-out kubisch, Drehung slerp mit
## smoothstep(0; 0,9), FOV 40 -> 34, Pivot gleitet mit derselben Kurve vom Iso-Pivot zum Fokus, das Ohr vom Iso-Pivot zum Auge
func _scope_place_flight(t: float) -> void:
	var iso_fov := float(_sc_iso.get("fov", Config.CAMERA_FOV))
	if _sc_jump:
		position = _sc_iso_pos
		camera.global_transform = _sc_iso_xf
		camera.fov = iso_fov
		if _ohr != null:
			_ohr.global_position = _sc_iso_pos
		return
	var u := clampf(t / SCOPE_FLY_END, 0.0, 1.0)
	var e := _ease_in_out_cubic(u)
	var shoulder := _scope_shoulder()
	position = _sc_iso_pos.lerp(_scope_focus_pivot(), e)
	var q0 := _sc_iso_xf.basis.get_rotation_quaternion()
	var q1 := shoulder.basis.get_rotation_quaternion()
	camera.global_transform = Transform3D(Basis(q0.slerp(q1, smoothstep(0.0, 0.9, u))), _sc_iso_xf.origin.lerp(shoulder.origin, e))
	camera.fov = lerpf(iso_fov, SCOPE_FLY_FOV, e)
	if _ohr != null:
		_ohr.global_position = _sc_iso_pos.lerp(_sc_eye, e)


## Kamera am Auge (Blick aus Maus + Schwanken + Rückstoß + Beben), Pivot auf dem Fokus
func _scope_place_eye(basis: Basis) -> void:
	position = _scope_focus_pivot()
	camera.global_transform = Transform3D(basis, _sc_eye)
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	camera.fov = _scope_fov()


## T_schulter: Auge + rechts·0,42 + oben·0,12 − vorn·1,25 (Kugeltest r 0,15 vom Auge: an der Wand kürzer), Blick auf den Fokus
func _scope_shoulder() -> Transform3D:
	var flat := _scope_dir(_sc_yaw, 0.0)
	var right := flat.cross(Vector3.UP)
	var want := _sc_eye + right * SCOPE_SHOULDER.x + Vector3.UP * SCOPE_SHOULDER.y - flat * SCOPE_SHOULDER.z
	var pos := _scope_probe(_sc_eye, want, SCOPE_SHOULDER_PROBE, _scope_agent())
	var to := _sc_focus - pos
	if to.length_squared() < 0.01:
		to = flat
	return Transform3D(_scope_looking(to), pos)


## Pivot-Lage zum Fokus: auf dem Boden darunter (ground_under), damit ground_y, Wachzone und Regen am Ziel arbeiten
func _scope_focus_pivot() -> Vector3:
	return Vector3(_sc_focus.x, ground_under(_sc_focus.x, _sc_focus.z), _sc_focus.z)


## Fadenkreuz-Strahl (EIN Raycast je Bild, Auge -> Blick, Länge FAR, feste Welt: Figuren lässt er durch – kein Leck durch den Nebel).
## Im Visier zählt eine gegriffene SICHTBARE Figur mit ihrem Präzisionspunkt (combat.aim_point(true), aus dem letzten Bild). Setzt
## Entfernung (0 ohne Treffer) und den letzten Zielpunkt; liefert das Fokusziel (ohne Treffer 80 m voraus am Boden), aufs Feld geklemmt.
func _scope_focus_target(look: Vector3) -> Vector3:
	var target := Vector3.INF
	if _sc_phase == ScopeState.ON:
		target = _scope_pinned_point()
	if not target.is_finite():
		var hit := _scope_ray_hit(_sc_eye, look, ScopeState.FAR)
		if not hit.is_empty():
			target = hit["position"]
	if target.is_finite():
		_sc_range = _sc_eye.distance_to(target)
		_sc_aim = target
		return _scope_clamp_xz(target)
	_sc_range = 0.0
	_sc_aim = _sc_eye + look * ScopeState.FAR
	var flat := Vector3(look.x, 0.0, look.z)
	if flat.length_squared() < 0.0001:
		flat = _scope_dir(_sc_yaw, 0.0)
	var ahead := _sc_eye + flat.normalized() * SCOPE_FOCUS_AHEAD
	ahead.y = ground_under(ahead.x, ahead.z)
	return _scope_clamp_xz(ahead)


## Präzisionspunkt der Figur, die der combat-Füller im Visier gegriffen hat (nur sichtbare, lebende), sonst INF
func _scope_pinned_point() -> Vector3:
	if scope_combat == null or not is_instance_valid(scope_combat):
		return Vector3.INF
	var la = scope_combat.get("local_aim")
	if la == null:
		return Vector3.INF
	var w = la.walker
	if w == null or not is_instance_valid(w) or not (w is Node3D) or not (w as Node3D).is_visible_in_tree() or bool(w.get("is_dead")):
		return Vector3.INF
	return scope_combat.aim_point(true)


func _scope_ray_hit(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	if _sc_ray == null:
		_sc_ray = PhysicsRayQueryParameters3D.new()
		_sc_ray.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_GROUND
	_sc_ray.from = from
	_sc_ray.to = from + dir * length
	return get_world_3d().direct_space_state.intersect_ray(_sc_ray)


## Augpunkt: Kopf-Gelenk (agent.rig["head"], humanoid_builder „Head“) × SCOPE_EYE_LOCAL; Kugeltest r 0,1 von Kopfmitte + 0,10 zum Auge
## (eigener Körper ausgenommen, feste Welt), bei Treffer 0,02 m davor. Ohne Kopf: Füße + Körpergröße × 0,93.
func _scope_eye_point(agent: Node3D) -> Vector3:
	var height := 1.8
	var bh: Variant = agent.get("body_height")
	if bh != null:
		height = float(bh)
	var head: Node3D = null
	var parts: Variant = agent.get("rig")
	if parts is Dictionary:
		var h: Variant = (parts as Dictionary).get("head")
		if is_instance_valid(h) and h is Node3D:
			head = h
	if head == null:
		return agent.global_position + Vector3.UP * height * SCOPE_EYE_FALLBACK
	var eye := head.global_transform * (SCOPE_EYE_LOCAL * (height / 1.8))
	return _scope_probe(head.global_position + Vector3.UP * SCOPE_EYE_LIFT, eye, SCOPE_EYE_PROBE, agent)


## Kugel (radius) von from nach to schieben (feste Welt, skip ausgenommen): frei -> to, sonst bis SCOPE_PROBE_BACK vor den Treffer
func _scope_probe(from: Vector3, to: Vector3, radius: float, skip: Node3D) -> Vector3:
	var motion := to - from
	var length := motion.length()
	if length < 0.001 or not is_inside_tree():
		return to
	if _sc_shape == null:
		_sc_shape = SphereShape3D.new()
		_sc_query = PhysicsShapeQueryParameters3D.new()
		_sc_query.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_GROUND
	_sc_shape.radius = radius
	_sc_query.shape = _sc_shape
	_sc_query.transform = Transform3D(Basis.IDENTITY, from)
	_sc_query.motion = motion
	var skip_rids: Array[RID] = []
	if skip != null and skip is CollisionObject3D:
		skip_rids.append((skip as CollisionObject3D).get_rid())
	_sc_query.exclude = skip_rids
	var frac := get_world_3d().direct_space_state.cast_motion(_sc_query)
	if frac.size() >= 1 and frac[0] < 1.0:
		return from + motion / length * maxf(frac[0] * length - SCOPE_PROBE_BACK, 0.0)
	return to


## Der Schütze, solange er gültig und im Baum ist – sonst null
func _scope_agent() -> Node3D:
	if _sc_agent != null and is_instance_valid(_sc_agent) and _sc_agent.is_inside_tree():
		return _sc_agent
	return null


## Kamerabasis: Gieren/Nicken des Spielers + Schwanken + Rückstoß (mit Rollen) + Beben
func _scope_basis() -> Basis:
	var p := _sc_pitch + _sc_kick.x + _sc_sway.y + _sc_jit.y
	var y := _sc_yaw + _sc_kick.y + _sc_sway.x + _sc_jit.x
	return Basis.from_euler(Vector3(deg_to_rad(p), deg_to_rad(y), deg_to_rad(_sc_kick.z)))


## Senkrechtes FOV der Istvergrößerung: 2·atan(tan(20°)/m)
func _scope_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(ScopeState.BASE_FOV * 0.5)) / exp(_sc_lnmag)))


func _scope_clock() -> float:
	return float(Time.get_ticks_usec() - _sc_t0_us) / 1000000.0


## Iris im Hinein: offen, schließt (ease-in) bis zum Umschalten, Schwarz, öffnet mit Überschwingen
func _scope_in_iris(t: float) -> float:
	var from := 0.0 if _sc_jump else SCOPE_IRIS_FROM
	var sw := SCOPE_JUMP_SWITCH if _sc_jump else SCOPE_SWITCH
	var black_end := SCOPE_JUMP_BLACK_END if _sc_jump else SCOPE_BLACK_END
	var end := SCOPE_JUMP_END if _sc_jump else SCOPE_IN_TIME
	if t < from:
		return 1.0
	if t < sw:
		return 1.0 - _ease_in_cubic((t - from) / (sw - from))
	if t <= black_end:
		return 0.0
	if t < end:
		return _ease_out_back((t - black_end) / (end - black_end))
	return 1.0


func _scope_in_dome(t: float) -> float:
	if _sc_jump:
		return smoothstep(0.0, SCOPE_JUMP_SWITCH, t)
	return smoothstep(SCOPE_DOME_FROM, SCOPE_DOME_TO, t)


## Luft anhalten (Shift, nur im Visier): Vorrat für SCOPE_BREATH_HOLD, danach Strafe mit Zittern; neu anhalten erst nach Loslassen
func _scope_step_breath(dt: float) -> void:
	var want := scope_breath_held and _sc_phase == ScopeState.ON
	if not scope_breath_held:
		_sc_need_release = false
	if _sc_penalty > 0.0:
		_sc_penalty = maxf(_sc_penalty - dt, 0.0)
		want = false
	if _sc_need_release:
		want = false
	if want and _sc_breath > 0.0:
		_sc_breath = maxf(_sc_breath - dt / SCOPE_BREATH_HOLD, 0.0)
		_sc_steady = minf(_sc_steady + dt / SCOPE_BREATH_IN, 1.0)
		if _sc_breath <= 0.0:
			_sc_penalty = SCOPE_BREATH_PENALTY
			_sc_need_release = true
		return
	_sc_steady = maxf(_sc_steady - dt / SCOPE_BREATH_IN, 0.0)
	if _sc_penalty <= 0.0:
		_sc_breath = minf(_sc_breath + dt / SCOPE_BREATH_RECOVER, 1.0)


## Schwanken (Vertrag §3.4): zwei Sinus je Achse, gehend × 2 plus Schrittwippen, Luft angehalten bis 20 %, Strafe × 1,5 plus Zittern
func _scope_step_sway(agent: Node3D, dt: float) -> void:
	_sc_sway_t += dt
	var speed := 0.0
	if agent != null and agent.has_method("aim_speed"):
		speed = float(agent.call("aim_speed"))
	_sc_walk = move_toward(_sc_walk, 1.0 if speed > SCOPE_WALK_SPEED else 0.0, dt / 0.25)
	var pw := 0.0
	if _sc_penalty > 0.0:
		pw = smoothstep(0.0, 0.3, minf(_sc_penalty, SCOPE_BREATH_PENALTY - _sc_penalty))   # weich hinein und hinaus
	var amp := SCOPE_SWAY * lerpf(1.0, SCOPE_SWAY_WALK, _sc_walk) \
		* lerpf(1.0, SCOPE_BREATH_MIN, smoothstep(0.0, 1.0, _sc_steady)) * lerpf(1.0, SCOPE_BREATH_PENALTY_GAIN, pw)
	var t := _sc_sway_t
	var yaw := amp * (sin(TAU * 0.21 * t) + 0.35 * sin(TAU * 0.57 * t + 1.3))
	var pitch := 0.75 * amp * (sin(TAU * 0.29 * t + 0.7) + 0.3 * sin(TAU * 0.83 * t))
	if _sc_walk > 0.0:
		_sc_step_t += dt
		pitch += _sc_walk * SCOPE_STEP_BOB * sin(TAU * SCOPE_STEP_HZ * _sc_step_t)
	if pw > 0.0:
		yaw += pw * SCOPE_TREMOR_DEG * sin(TAU * SCOPE_TREMOR_HZ * t)
		pitch += pw * SCOPE_TREMOR_DEG * sin(TAU * SCOPE_TREMOR_HZ * t + 1.9)
	_sc_sway = Vector2(yaw, pitch)


## Rückstoß-Feder (ω 16, ζ 0,45) in kleinen Schritten, Kammerschläge zur rechten Zeit
func _scope_step_kick(dt: float, now: int) -> void:
	if _sc_kick_us >= 0:
		var since := float(now - _sc_kick_us) / 1000000.0
		if _sc_kick_stage == 0 and since >= SCOPE_CHAMBER_BACK:
			_sc_kick_stage = 1
			_scope_impulse(SCOPE_CHAMBER_BACK_KICK)
		elif _sc_kick_stage == 1 and since >= SCOPE_CHAMBER_FWD:
			_sc_kick_stage = 2
			_sc_kick_us = -1
			_scope_impulse(SCOPE_CHAMBER_FWD_KICK)
	if _sc_kick == Vector3.ZERO and _sc_kick_v == Vector3.ZERO:
		return
	var steps := maxi(ceili(dt / SCOPE_KICK_STEP), 1)
	var h := dt / float(steps)
	var w := SCOPE_KICK_OMEGA
	for _i in steps:
		_sc_kick_v += (_sc_kick_v * (-2.0 * SCOPE_KICK_ZETA * w) - _sc_kick * (w * w)) * h
		_sc_kick += _sc_kick_v * h
	if _sc_kick.length() < 0.0005 and _sc_kick_v.length() < 0.005:
		_sc_kick = Vector3.ZERO
		_sc_kick_v = Vector3.ZERO


## Stoß mit der Spitzenauslenkung peak (Grad): Anfangstempo so, dass die Feder genau peak erreicht
func _scope_impulse(peak: Vector3) -> void:
	_sc_kick_v += peak / _scope_kick_peak()


## Spitzenauslenkung der gedämpften Feder je Einheit Anfangstempo (rund 0,036 s bei ω 16, ζ 0,45)
static func _scope_kick_peak() -> float:
	var w := SCOPE_KICK_OMEGA
	var z := SCOPE_KICK_ZETA
	var wd := w * sqrt(1.0 - z * z)
	var tp := atan2(wd, z * w) / wd
	return exp(-z * w * tp) * sin(wd * tp) / wd


## Punkt aufs Spielfeld klemmen (dieselbe Rechnung wie _clamp_to_city, ohne den Pivot anzufassen)
func _scope_clamp_xz(p: Vector3) -> Vector3:
	if field.has_area():
		var ix := minf(FIELD_INSET, field.size.x * 0.25)
		var iz := minf(FIELD_INSET, field.size.y * 0.25)
		return Vector3(clampf(p.x, field.position.x + ix, field.end.x - ix), p.y, clampf(p.z, field.position.y + iz, field.end.y - iz))
	var limit := Config.city_size() / 2.0 - Config.CAMERA_MARGIN
	return Vector3(clampf(p.x, -limit, limit), p.y, clampf(p.z, -limit, limit))


## Blickrichtung aus Gieren/Nicken (Grad), wie Basis.from_euler: Gieren 0 = -Z
static func _scope_dir(yaw_deg: float, pitch_deg: float) -> Vector3:
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	return Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))


static func _scope_looking(dir: Vector3) -> Basis:
	var d := dir.normalized()
	return Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.999 else Vector3.BACK)


static func _ease_in_cubic(u: float) -> float:
	return u * u * u


static func _ease_out_cubic(u: float) -> float:
	var v := 1.0 - u
	return 1.0 - v * v * v


static func _ease_in_out_cubic(u: float) -> float:
	if u < 0.5:
		return 4.0 * u * u * u
	var v := -2.0 * u + 2.0
	return 1.0 - v * v * v * 0.5


## ease_out_back mit SCOPE_OPEN_BACK: 0 -> 1 mit rund 3 % Überschwingen
static func _ease_out_back(u: float) -> float:
	var c1 := SCOPE_OPEN_BACK
	var c3 := c1 + 1.0
	var v := clampf(u, 0.0, 1.0) - 1.0
	return 1.0 + c3 * v * v * v + c1 * v * v
