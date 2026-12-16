extends Node
## holo_sounds.gd – DIE EIGENEN TÖNE DES MENÜS (Nutzerwunsch 2026-10-05: „das Menü hat auch einen eigenen Sound“):
## res://audio/menu/*.wav aus dem Originalspiel. Ein kleiner Knoten mit einem Spieler je Ton, dazu statische Helfer,
## damit jedes Holo-Element (und jede Seite) einfach HoloSounds.play(HoloSounds.BUTTON) sagen kann.
##
## WER DEN KNOTEN STELLT: holo_stage.gd hängt einen ein (stage.sounds) – der zuletzt eingehängte ist „der aktuelle“
## (statisch _current). Gibt es keinen (eine Holo-Seite ohne Bühne, z. B. die Briefing-Vorschau im Editor), legt
## play() selbst einen unter die Wurzel; der räumt sich nach einigen Sekunden Stille wieder ab.
##
## DROSSELUNG: Viele Rahmen bauen sich gleichzeitig auf, viele Beschriftungen tippen gleichzeitig – ohne Deckel wäre das
## ein Maschinengewehr. Je Ton(gruppe) gilt ein Mindestabstand (THROTTLE_MS, Spezifikation: Zeichentöne höchstens einer
## je 60 ms). Gezählt über Time.get_ticks_msec(), nicht über _process-Deltas (die Godot deckelt).
##
## ACHTUNG DOPPELUNG: initiating_drone_connection.wav ist dieselbe Datei wie Config.SFX_DRONE_CONNECT_PATH, die der
## Verbindungsschirm (intro_screen.gd) nach ACCEPT MISSION ohnehin spielt. Folgt der Ladeschirm, NICHT zusätzlich
## DRONE abspielen – sonst spricht die Stimme zweimal übereinander.
##
## ÖFFENTLICH (statisch)
##   play(sound: String, volume_db := 0.0, pitch := 1.0) -> void   Ton nach Name (Konstanten unten), gedrosselt
##   play_new_mail() -> void                                        reihum new_mail_01..03 (kein Zufall)
##   set_background(on: bool) -> void                              Umgebungsschleife background.wav an/aus
##   stop_all() -> void
##   stream(sound: String) -> AudioStream                           geladen + zwischengespeichert (null = fehlt)
##   current() -> Node                                              der aktive Knoten oder null

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")

const DIR := "res://audio/menu/"

const BACKGROUND := "background"
const DRAW_LONG := "draw_long_1"       # ein großer Kasten beginnt sich aufzubauen
const DRAW_SHORT := "draw_short"       # Knopf / kleiner Kasten beginnt
const TYPING := "draw_typing"          # Schrift läuft ein (leise Ticks)
const HIGHLIGHT := "highlight_option"  # Überfahren / Fokuswechsel
const BUTTON := "button"               # Klick / Bestätigen
const CANCEL := "cancel"               # Zurück / Esc
const LETTER_ENTER := "letter_enter"   # Namenseingabe: Zeichen dazu
const LETTER_DELETE := "letter_delete" # Namenseingabe: Zeichen weg
const MAIL := "mail"                   # Briefing öffnet
const NEW_MAIL := ["new_mail_01", "new_mail_02", "new_mail_03"]
const MAP_HIGHLIGHT := "map_highlight" # Karte/Ziel im Briefing überfahren, Kampagnenmission gewählt
const MAP_LOCK := "map_lock"           # Ziel/Mission festgelegt
const CYRO_INIT := "cyro_init"         # CYBER LAB öffnen
const CYRO_IN := "cyro_in"             # Aufrüsten
const CYRO_OUT := "cyro_out"           # CYBER LAB verlassen
const WEAPON_SOLID := "weapon_solid"   # Kauf
const WEAPON_SELL := "weapon_sell"     # Fehler / zu wenig Guthaben
const WEAPON_WIRE := "weapon_wire"     # Draht-Gegenstände (Scanner, Persuadertron …)
const SCROLL := "scroll_bar"           # Liste rollt
const DRONE := "initiating_drone_connection"   # siehe ACHTUNG DOPPELUNG oben

## Grundpegel je Ton (dB). Die Dateien sind im Original schon gegeneinander abgemischt; nur die Schleife und die
## Tipp-Ticks treten zurück, weil sie lange bzw. sehr oft laufen.
const VOLUME := {
	"background": -7.0,
	"draw_typing": -4.0,
	"scroll_bar": -5.0,
	"highlight_option": -1.0,
}
## Mindestabstand je Gruppe in ms (Töne ohne Eintrag: 25 ms gegen Doppelauslösung im selben Bild)
const THROTTLE_MS := {
	"draw": 60,
	"draw_typing": 55,
	"highlight_option": 45,
	"scroll_bar": 80,
	"letter": 30,
}
const DEFAULT_THROTTLE_MS := 25
const POLYPHONY := 4
const IDLE_FREE_MS := 6000        # selbst angelegter Knoten: so lange Stille, dann räumt er sich ab

static var _current: Node = null   # zuletzt angelegt bzw. eingehängt
static var _live: Array[Node] = []  # alle eingehängten Knoten (zwei Bühnen gleichzeitig: die jüngere spielt)
static var _streams := {}         # Name -> AudioStream (oder null, wenn die Datei fehlt)
static var _mail_index := 0

var auto_created := false         # von play() selbst angelegt (keine Bühne) – räumt sich bei Stille ab
var _players := {}                # Name -> AudioStreamPlayer
var _last_ms := {}                # Gruppe -> Zeit des letzten Starts
var _background: AudioStreamPlayer
var _last_activity := 0


func _init() -> void:
	name = "HoloSounds"
	process_mode = Node.PROCESS_MODE_ALWAYS   # das Menü kann über einem pausierten Baum liegen
	# Regler EFFECTS (Menü-Prüfung 2026-11-16): jeder Spieler dieses Knotens (Töne, Hintergrundschleife) auf "SFX" – der erste
	# Aufruf wendet zugleich die gespeicherten Lautstärken an, schon im Menü
	child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer:
			(node as AudioStreamPlayer).bus = AudioBuses.bus(AudioBuses.SFX))


func _enter_tree() -> void:
	_current = self
	_live.append(self)
	_last_activity = Time.get_ticks_msec()


func _exit_tree() -> void:
	_live.erase(self)
	if _current == self:
		_current = null
	# Abspielende Spieler beim Verlassen anhalten und loslassen – sonst meldet Godot beim Beenden Wiedergabe-Lecks
	for player: AudioStreamPlayer in _players.values():
		player.stop()
		player.stream = null
	if _background != null:
		_background.stop()
		_background.stream = null


func _process(_delta: float) -> void:
	if not auto_created:
		set_process(false)
		return
	if _background != null and _background.playing:
		_last_activity = Time.get_ticks_msec()
		return
	for player: AudioStreamPlayer in _players.values():
		if player.playing:
			_last_activity = Time.get_ticks_msec()
			return
	if Time.get_ticks_msec() - _last_activity > IDLE_FREE_MS:
		queue_free()


# ==============================================================================
#  STATISCHE HELFER
# ==============================================================================

static func current() -> Node:
	if _current != null and is_instance_valid(_current) and _current.is_inside_tree():
		return _current
	for i in range(_live.size() - 1, -1, -1):
		var node: Node = _live[i]
		if is_instance_valid(node) and node.is_inside_tree():
			_current = node
			return node
	return null


static func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	var node := _ensure()
	if node != null:
		node.play_sound(sound, volume_db, pitch)


static func play_new_mail() -> void:
	var sound: String = NEW_MAIL[_mail_index % NEW_MAIL.size()]
	_mail_index += 1
	play(sound)


static func set_background(on: bool) -> void:
	var node := current() if not on else _ensure()
	if node != null:
		node.background(on)


static func stop_all() -> void:
	var node := current()
	if node != null:
		node.stop_sounds()


static func stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var loaded := AudioLoader.load_stream(DIR + sound + ".wav")
	if loaded == null:
		push_warning("HoloSounds: %s%s.wav fehlt – das Menü bleibt an dieser Stelle still" % [DIR, sound])
	_streams[sound] = loaded
	return loaded


## Der aktive Knoten – oder ein frisch angelegter unter der Wurzel. Hinzufügen per call_deferred: play() kann mitten
## aus dem Aufbau eines Knotens kommen, dann ist die Wurzel „beschäftigt“. Der erste Ton bleibt deshalb nicht stumm:
## Der Spieler startet über autoplay, sobald er im Baum ist.
static func _ensure() -> Node:
	var node := current()
	if node != null:
		return node
	if _current != null and is_instance_valid(_current) and not _current.is_queued_for_deletion():
		return _current   # schon angelegt, hängt gleich ein
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var script: GDScript = load("res://scripts/ui/holo/holo_sounds.gd")
	var fresh: Node = script.new()
	fresh.auto_created = true
	_current = fresh
	tree.root.add_child.call_deferred(fresh)
	return fresh


# ==============================================================================
#  KNOTEN
# ==============================================================================

func play_sound(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if sound == "":
		return
	var group := _group(sound)
	var now := Time.get_ticks_msec()
	var gap: int = THROTTLE_MS.get(group, DEFAULT_THROTTLE_MS)
	if _last_ms.has(group) and now - int(_last_ms[group]) < gap:
		return
	_last_ms[group] = now
	_last_activity = now
	var player := _player(sound)
	if player == null:
		return
	player.volume_db = float(VOLUME.get(sound, 0.0)) + volume_db
	player.pitch_scale = pitch
	if player.is_inside_tree():
		player.play()
	else:
		player.autoplay = true   # Knoten hängt erst noch ein (siehe _ensure)


func background(on: bool) -> void:
	if not on:
		if _background != null:
			_background.stop()
		return
	if _background == null:
		if stream(BACKGROUND) == null:
			return
		_background = AudioStreamPlayer.new()
		_background.name = "Background"
		_background.volume_db = float(VOLUME.get(BACKGROUND, 0.0))
		add_child(_background)
	if _background.stream == null:
		# Kopie mit Schleife: die importierte Datei ist eine geteilte Ressource (AudioLoader.looped_copy). Neu gesetzt
		# auch nach einem Aus- und Wiedereinhängen (_exit_tree lässt die Ströme los).
		_background.stream = AudioLoader.looped_copy(stream(BACKGROUND))
	if _background.is_inside_tree():
		if not _background.playing:
			_background.play()
	else:
		_background.autoplay = true


func stop_sounds() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()


func _player(sound: String) -> AudioStreamPlayer:
	var source := stream(sound)
	if source == null:
		return null
	var player: AudioStreamPlayer = _players.get(sound)
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = sound
		player.max_polyphony = POLYPHONY
		add_child(player)
		_players[sound] = player
	if player.stream == null:
		player.stream = AudioLoader.once(source)   # ein Ton, der als Schleife importiert wäre, hörte nie auf
	return player


static func _group(sound: String) -> String:
	if sound == DRAW_LONG or sound == DRAW_SHORT:
		return "draw"
	if sound == LETTER_ENTER or sound == LETTER_DELETE:
		return "letter"
	return sound
