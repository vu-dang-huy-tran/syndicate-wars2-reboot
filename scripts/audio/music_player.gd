extends AudioStreamPlayer
## music_player.gd – Hintergrundmusik: spielt die Tracks aus Config.MUSIC_TRACKS nacheinander
## in Endlosschleife. M = Pause/Weiter, N = nächster Track.
##
## MISSIONSMUSIK (mission/mission_audio.gd – Regel-Aktion MUSIC, Musik einer Zwischensequenz): push_track blendet die
## Playlist aus und einen eigenen Spieler (Kindknoten) mit dem Missionsstück ein, pop_track blendet zurück. Die Playlist
## wird dabei nur ANGEHALTEN (stream_paused), nicht ersetzt – sie läuft danach an derselben Stelle weiter. Ein
## zweites push_track ersetzt das laufende Stück per Überblendung (kein Stapel: wer zurück zu einem früheren Stück
## will, merkt es sich selbst – mission_audio.music_state). Solange ein Missionsstück läuft, springt weder N noch das
## Ende eines Playlist-Tracks in der Playlist weiter, und M hält an, was gerade zu hören ist.
## duck() senkt alle Musik gemeinsam ab (Sprachzeilen der Zwischensequenz), unabhängig von den Überblendungen.

const Config = preload("res://scripts/config.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")

const SILENT_DB := -80.0
const RETURN_FADE := 1.5   # Rückblende zur Playlist, wenn ein nicht schleifendes Missionsstück zu Ende ist

## Ein Missionsstück: eigener Spieler, eigene Grundlautstärke (dB relativ zu MUSIC_VOLUME_DB) und Blendfaktor 0..1.
class Track:
	var player: AudioStreamPlayer
	var base_db := 0.0
	var gain := 0.0
	var tween: Tween

var _playlist: Array[AudioStream] = []
var _index := -1
var _override: Track = null          # läuft gerade ein Missionsstück? (null = Playlist)
var _fading: Array[Track] = []       # abgelöste Stücke, die noch ausblenden
var _gain := 1.0                     # Blendfaktor der Playlist selbst (0 = ausgeblendet und angehalten)
var _gain_tween: Tween
var _playlist_paused := false        # hatte der Spieler die Playlist mit M angehalten, bevor das Missionsstück kam?
var _duck_db := 0.0
var _duck_tween: Tween


func _init() -> void:
	name = "MusicPlayer"
	volume_db = Config.MUSIC_VOLUME_DB
	# Regler MUSIC (Menü-Prüfung 2026-11-16): Playlist und Missionsstücke (push_track) laufen auf dem Bus "Music"
	bus = AudioBuses.bus(AudioBuses.MUSIC)


func _ready() -> void:
	for path: String in Config.MUSIC_TRACKS:
		var track := AudioLoader.load_stream(path)
		if track == null:
			push_warning("Musik nicht gefunden: %s" % path)
			continue
		_playlist.append(track)
	if _playlist.is_empty():
		return
	if Config.MUSIC_SHUFFLE:
		_playlist.shuffle()
	finished.connect(_on_finished)
	_advance()


## Taste N. Während ein Missionsstück läuft, bleibt die Playlist, wo sie ist – sonst spränge sie hinter dem
## Missionsstück unhörbar weiter, und nach dem Zurückblenden liefe ein anderer Track.
func next_track() -> void:
	if _override != null:
		return
	_advance()


func _advance() -> void:
	if _playlist.is_empty():
		return
	_index = (_index + 1) % _playlist.size()
	stream = _playlist[_index]
	play()


## Track zu Ende. Ist die Playlist gerade (beim Ausblenden) hinter einem Missionsstück, nicht weiterschalten –
## pop_track startet sie wieder.
func _on_finished() -> void:
	if _override != null:
		return
	_advance()


## Taste M: hält an, was gerade zu hören ist – das Missionsstück, sonst die Playlist.
func toggle_pause() -> void:
	if _override != null and is_instance_valid(_override.player):
		_override.player.stream_paused = not _override.player.stream_paused
		return
	stream_paused = not stream_paused


## Läuft gerade ein Missionsstück (push_track) statt der Playlist?
func has_override() -> bool:
	return _override != null


## Missionsstück statt der Playlist: blendet in fade Sekunden über. stream wird nicht verändert (bei importierten
## Dateien ist er die geteilte Ressource) – schleifen bzw. nicht schleifen lässt eine Kopie. volume_db relativ zur
## normalen Musiklautstärke (0 = so laut wie die Playlist). Ein nicht schleifendes Stück blendet nach seinem Ende
## von selbst zur Playlist zurück.
func push_track(track_stream: AudioStream, fade := 1.5, loop := true, volume_db := 0.0) -> void:
	if track_stream == null or not is_inside_tree():
		return
	var playable := AudioLoader.looped_copy(track_stream) if loop else AudioLoader.once(track_stream)
	if _override == null:
		# Playlist ausblenden und danach anhalten (nicht stoppen): pop_track setzt sie an derselben Stelle fort
		_playlist_paused = stream_paused
		_fade_playlist(0.0, fade)
	else:
		_retire(_override, fade)
	var track := Track.new()
	track.base_db = volume_db
	track.player = AudioStreamPlayer.new()
	track.player.name = "MissionMusic"
	track.player.bus = bus
	track.player.stream = playable
	add_child(track.player)
	_override = track
	if not loop:
		track.player.finished.connect(_on_track_finished.bind(track))
	_set_track_gain(0.0, track)
	track.player.play()
	_fade_track(track, 1.0, fade)


## Zurück zur Playlist (fade Sekunden Überblendung). Ohne laufendes Missionsstück: nichts.
func pop_track(fade := 1.5) -> void:
	if _override == null:
		return
	_retire(_override, fade)
	_override = null
	if not is_inside_tree():
		return
	stream_paused = _playlist_paused
	# Ein Track, der beim Ausblenden zu Ende lief, hat nicht weitergeschaltet (_on_finished) – jetzt nachholen
	if not playing and not _playlist_paused:
		_advance()
	_fade_playlist(1.0, fade)


## Alle Musik gemeinsam um db absenken (0 = zurück), in time Sekunden. Für Sprachzeilen: Die Musik weicht, statt
## dass die Stimme gegen sie anschreien muss.
func duck(db: float, time := 0.3) -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	if time <= 0.0 or not is_inside_tree():
		_set_duck(db)
		return
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_duck, _duck_db, db, time)


func _set_duck(db: float) -> void:
	_duck_db = db
	_apply_playlist()
	if _override != null:
		_apply_track(_override)
	for track: Track in _fading:
		_apply_track(track)


## Nicht schleifendes Missionsstück zu Ende: zurück zur Playlist (nur, wenn es noch das aktuelle ist).
func _on_track_finished(track: Track) -> void:
	if track == _override:
		pop_track(RETURN_FADE)


## Abgelöstes Missionsstück ausblenden, danach Spieler stoppen und freigeben.
func _retire(track: Track, fade: float) -> void:
	if not is_instance_valid(track.player):
		return
	# Sein finished (nicht schleifend) prüft _on_track_finished selbst gegen _override – kein Abklemmen nötig
	_fading.append(track)
	_fade_track(track, 0.0, fade)


func _fade_track(track: Track, target: float, fade: float) -> void:
	if track.tween != null and track.tween.is_valid():
		track.tween.kill()
	if fade <= 0.0 or not is_inside_tree():
		_set_track_gain(target, track)
		if target <= 0.0:
			_free_track(track)
		return
	track.tween = create_tween()
	track.tween.tween_method(_set_track_gain.bind(track), track.gain, target, fade)
	if target <= 0.0:
		track.tween.tween_callback(_free_track.bind(track))


## Argumentreihenfolge für tween_method + bind: erst der getweente Wert, dann das gebundene Stück.
func _set_track_gain(value: float, track: Track = null) -> void:
	if track == null:
		return
	track.gain = value
	_apply_track(track)


func _free_track(track: Track) -> void:
	_fading.erase(track)
	if is_instance_valid(track.player):
		track.player.stop()
		track.player.stream = null
		track.player.queue_free()
	track.player = null


func _apply_track(track: Track) -> void:
	if is_instance_valid(track.player):
		track.player.volume_db = _db(Config.MUSIC_VOLUME_DB + track.base_db + _duck_db, track.gain)


## Playlist auf Blendfaktor target; bei 0 am Ende anhalten (spart das Dekodieren, hält die Stelle fest).
func _fade_playlist(target: float, fade: float) -> void:
	if _gain_tween != null and _gain_tween.is_valid():
		_gain_tween.kill()
	if fade <= 0.0 or not is_inside_tree():
		_set_playlist_gain(target)
		if target <= 0.0:
			stream_paused = true
		return
	_gain_tween = create_tween()
	_gain_tween.tween_method(_set_playlist_gain, _gain, target, fade)
	if target <= 0.0:
		_gain_tween.tween_callback(func() -> void: stream_paused = true)


## Baum-Pause (ESC-Menü) aufgehoben: AudioStreamPlayer setzt dabei stream_paused bedingungslos auf false – die
## ausgeblendete Playlist liefe sonst unhörbar unter dem Missionsstück weiter (andere Stelle bzw. anderer Track nach
## pop_track). Das Skript-_notification läuft nach dem C++-Handler, die Pause bleibt also stehen. Mitten in der
## Ausblendung (_gain > 0) hält der Rückruf des Tweens sie selbst an.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and _override != null and _gain <= 0.001:
		stream_paused = true


func _set_playlist_gain(value: float) -> void:
	_gain = value
	_apply_playlist()


func _apply_playlist() -> void:
	volume_db = _db(Config.MUSIC_VOLUME_DB + _duck_db, _gain)


## Lautstärke in dB aus Grundpegel und linearem Blendfaktor (lineare Amplitude blendet gleichmäßig über – in dB
## gerechnet klänge die Blende erst lange gleich laut und bräche dann ab).
static func _db(base_db: float, gain: float) -> float:
	if gain <= 0.001:
		return SILENT_DB
	return maxf(base_db + linear_to_db(gain), SILENT_DB)


## Wiedergabe beim Beenden stoppen, sonst meldet Godot den laufenden Stream als Leck.
func _exit_tree() -> void:
	stop()
	stream = null
	_playlist.clear()
	if _override != null:
		_free_track(_override)
		_override = null
	for track: Track in _fading.duplicate():
		_free_track(track)
	_fading.clear()
