extends Node
## sound_effects.gd – Spielt kurze Soundeffekte aus Config.SOUND_EFFECTS per Name ab.
##   play(name):          Oberflächen-Sounds (z. B. Laufbefehl), erneutes Abspielen startet von vorn
##   play_at(name, pos):  Sounds in der Welt (z. B. Hupe), leiser je weiter weg von der Kamera;
##                        mehrere gleichzeitig möglich
##   play_random_at(names, pos): wie play_at, aber zufällig einer aus mehreren Varianten
##   play_file_at(path, pos):    Sound-Datei direkt (z. B. Waffen), wird beim ersten Mal geladen

const Config = preload("res://scripts/config.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")

const WORLD_VOICES := 20        # so viele Welt-Sounds können gleichzeitig klingen (Gefechte!)
const FULL_VOLUME_DISTANCE := 30.0
const SILENT_DISTANCE := 110.0

## Von hier aus wird die Entfernung gemessen (die Kamera). Ohne Listener: volle Lautstärke.
var listener: Node3D

var _streams := {}   # Name -> AudioStream
var _players := {}   # Name -> AudioStreamPlayer (Oberflächen-Sounds)
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _file_streams := {}  # Pfad -> AudioStream
var _prefetching := {}   # Pfad -> true: Hintergrund-Ladeauftrag läuft (prefetch), play_file_at holt ihn ab
var _police_ms := -100000  # letzte Polizei-Durchsage (Config.POLICE_VOICE_PAUSE)
var _scream_ms := -100000  # letzter Schrei (Config.SCREAM_MIN_GAP)


func _init() -> void:
	name = "SoundEffects"


func _ready() -> void:
	# Regler EFFECTS (Menü-Prüfung 2026-11-16): alle Spieler dieses Knotens – Oberflächen-Sounds und Weltstimmen – auf "SFX"
	child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer:
			(node as AudioStreamPlayer).bus = AudioBuses.bus(AudioBuses.SFX))
	for sound_name: String in Config.SOUND_EFFECTS:
		var path: String = Config.SOUND_EFFECTS[sound_name]
		var stream := AudioLoader.load_stream(path)
		if stream == null:
			push_warning("Soundeffekt nicht gefunden: %s" % path)
			continue
		_streams[sound_name] = stream
		var player := AudioStreamPlayer.new()
		player.name = sound_name
		player.stream = stream
		player.volume_db = Config.SFX_VOLUME_DB
		add_child(player)
		_players[sound_name] = player

	for i in WORLD_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "WorldVoice_%d" % i
		add_child(voice)
		_voices.append(voice)


func play(sound_name: String) -> void:
	var player: AudioStreamPlayer = _players.get(sound_name)
	if player != null:
		player.play()


## Sound an einer Weltposition: Lautstärke nimmt mit der Entfernung zur Kamera ab.
func play_at(sound_name: String, world_pos: Vector3, pitch_variation := 0.08) -> void:
	_play_stream_at(_streams.get(sound_name), world_pos, pitch_variation)


## pitch < 1 klingt tiefer und langsamer (z. B. Grollen beim Gebäudeeinsturz).
func play_file_at(path: String, world_pos: Vector3, pitch_variation := 0.06, volume_db := 0.0, pitch := 1.0) -> void:
	if not _file_streams.has(path):
		_file_streams[path] = _fetch(path)
	_play_stream_at(_file_streams[path], world_pos, pitch_variation, volume_db, pitch)


## Dateien VORAB im Hintergrund laden. Gemessen (Integrationstest 2026-09-28): Das erste play_file_at einer Datei
## lud sie mitten im Bild – 10 bis 11 ms je Datei. Der erste Brückeneinsturz kostete so ein 53-ms-Bild (Grollen) und
## 1,1 s später noch einmal 10 ms (Aufschlag), die erste zerspringende Werbetafel 21 ms (Glasbruch + Knall). Wer
## beim Aufbau weiß, was er später abspielt (destruction._prewarm), fordert es hier an; play_file_at holt das
## fertige Ergebnis dann ohne Wartezeit ab. Nur importierte Dateien – Rohdateien lädt play_file_at wie bisher.
func prefetch(paths: Array) -> void:
	for path: String in paths:
		if path.is_empty() or _file_streams.has(path) or _prefetching.has(path):
			continue
		if not AudioLoader._import_data_available(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_prefetching[path] = true


func _fetch(path: String) -> AudioStream:
	if _prefetching.has(path):
		_prefetching.erase(path)
		# Fertig geladen: sofort. Läuft der Auftrag noch (Einsturz in den ersten Sekunden), wartet dies nur den Rest ab.
		var stream := ResourceLoader.load_threaded_get(path) as AudioStream
		if stream != null:
			return stream
	return AudioLoader.load_stream(path)


func _play_stream_at(stream: AudioStream, world_pos: Vector3, pitch_variation: float, volume_db := 0.0, pitch := 1.0) -> void:
	if stream == null:
		return
	var loudness := 1.0
	if listener != null:
		var distance := listener.global_position.distance_to(world_pos)
		loudness = clampf(1.0 - (distance - FULL_VOLUME_DISTANCE) / (SILENT_DISTANCE - FULL_VOLUME_DISTANCE), 0.0, 1.0)
	if loudness <= 0.01:
		return

	# Freie Stimme nehmen, sonst die älteste überschreiben
	var voice := _voices[_next_voice]
	for candidate in _voices:
		if not candidate.playing:
			voice = candidate
			break
	_next_voice = (_next_voice + 1) % _voices.size()

	voice.stream = stream
	voice.volume_db = Config.SFX_VOLUME_DB + volume_db + linear_to_db(loudness)
	voice.pitch_scale = pitch * randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	voice.play()


## Ist an dieser Stelle überhaupt etwas zu hören (Abstand zum Hörer unter SILENT_DISTANCE)? Für Bremsen, die nur HÖRBARE Töne zählen
## sollen – wie die Durchsage unten: Was außer Hörweite liegt, darf keinem Ton vor der eigenen Nase die Pause wegnehmen.
func audible(world_pos: Vector3) -> bool:
	return listener == null or listener.global_position.distance_to(world_pos) <= SILENT_DISTANCE


## Polizei-Durchsage „Hold it, police!“. Sie kommt aus fünf Systemen (police_patrol, npc_combat,
## faction_squads, police_drones, police_response) und hätte ohne gemeinsame Bremse kein Ende: In einer
## belebten Straße reden Kontrolle, Streifenwagen und Einsatz gleichzeitig. Darum höchstens eine Durchsage
## alle Config.POLICE_VOICE_PAUSE Sekunden in der ganzen Stadt. Eine Durchsage außer Hörweite verbraucht
## die Pause NICHT – sonst blockierte eine Streife am anderen Stadtrand die vor der eigenen Nase.
func play_police_at(world_pos: Vector3) -> void:
	if listener != null and listener.global_position.distance_to(world_pos) > SILENT_DISTANCE:
		return
	var now := Time.get_ticks_msec()
	if now - _police_ms < int(Config.POLICE_VOICE_PAUSE * 1000.0):
		return
	_police_ms = now
	play_random_at(Config.SFX_POLICE, world_pos, 0.04)


## SCHREI einer brennenden Figur. Wie die Polizei-Durchsage mit einer gemeinsamen Bremse: Ein
## Flammenwerferstoß in eine Menge erwischt zwanzig Leute auf einmal, und ohne Bremse stünden zwanzig
## Schreie gleichzeitig in den zwanzig Weltstimmen – danach wäre vom Gefecht nichts mehr zu hören.
## Ein Schrei außer Hörweite verbraucht die Bremse NICHT (sonst blockiert ein Brand am Stadtrand den
## vor der eigenen Nase). Die Tonhöhe streut kräftig, damit aus zwei Aufnahmen viele Stimmen werden.
func play_scream_at(world_pos: Vector3, female: bool) -> void:
	if listener != null and listener.global_position.distance_to(world_pos) > SILENT_DISTANCE:
		return
	var now := Time.get_ticks_msec()
	if now - _scream_ms < int(Config.SCREAM_MIN_GAP * 1000.0):
		return
	_scream_ms = now
	# Dieselbe Lautstärke wie die gewöhnlichen Schreie (main._add_scream), sonst übertönt ein einziger
	# Brennender das ganze Gefecht.
	play_file_at(Config.SFX_SCREAM_BURN_FEMALE if female else Config.SFX_SCREAM_BURN_MALE,
		world_pos, 0.12, Config.SFX_SCREAM_DB)


func play_random_at(sound_names: Array, world_pos: Vector3, pitch_variation := 0.08) -> void:
	if not sound_names.is_empty():
		play_at(sound_names.pick_random(), world_pos, pitch_variation)


func _exit_tree() -> void:
	# Nie abgeholte Vorab-Ladeaufträge abholen, damit beim Beenden nichts im Lader hängen bleibt.
	for path: String in _prefetching.keys():
		ResourceLoader.load_threaded_get(path)
	_prefetching.clear()
	for player: AudioStreamPlayer in _players.values():
		player.stop()
		player.stream = null
	for voice in _voices:
		voice.stop()
		voice.stream = null
