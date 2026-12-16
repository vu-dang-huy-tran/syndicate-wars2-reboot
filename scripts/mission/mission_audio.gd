extends Node
## mission_audio.gd – TON EINER MISSION: Regel-Aktionen SOUND und MUSIC, Sprachzeilen und Musik der Zwischensequenzen.
## Kind des mission_runner (runner.audio), wird mit ihm frei. Nur im Spiel – die Editor-Szene hat keine MusicPlayer.
##
## WARUM EIGENE SPIELER statt sfx.play_file_at: Der Welt-Pool von sound_effects.gd hat 20 Stimmen, die im Gefecht
## gestohlen werden, misst die Lautstärke linear vom Ohr und verwirft alles ab 110 m (eine Totale der Zwischensequenz
## darf 400 m weit weg stehen), und sein Zwischenspeicher wird nie geleert. Missionston muss aber verlässlich kommen:
##   play(path)            nicht positional (Durchsage, Alarm „überall“)
##   play_at(path, pos)    positional an einem Punkt (Zonenmitte) – eigener AudioStreamPlayer3D
##   play_on(node, path)   positional AM Knoten (ein fahrendes Tor): wandert mit, endet mit ihm
##   voice(path)           Sprachzeile (Zwischensequenz UND Funkspruch): nicht positional; solange sie läuft, weicht
##                         alles andere (duck, s. u.)
## DUCKING (Nutzerwunsch 2026-10-28: „während Zwischensequenzen und wenn jemand spricht alle anderen Sounds leiser, Musik
## auch“): Die Stimme läuft auf dem eigenen Bus „Voice“. Solange eine Zeile läuft oder eine Zwischensequenz offen ist,
## senkt ein Verstärker-Effekt auf Master ALLES um WORLD_DUCK_DB, der Voice-Bus hebt die Stimme um genau so viel wieder
## an – sie bleibt gleich laut, Geräusche und Musik werden leiser; die Musik weicht zusätzlich um VOICE_DUCK_DB.
## Nicht über die Master-Lautstärke: die gehört dem Überblendvorhang (transition_curtain).
##   set_music(path)       Spielmusik ersetzen ("" = zurück zur Playlist) – über MusicPlayer.push_track/pop_track
## Positional nach dem Rezept von vehicle_sound.gd: inverse (nicht quadratische) Dämpfung, Bezugsabstand ~12 m – das
## Ohr hängt am Kamera-Pivot (camera_rig), quadratisch gedämpft wäre ein Tor 40 m weiter schon stumm.
##
## Einmal-Geräusche laufen immer OHNE Schleife (AudioLoader.once): Eine schleifend importierte Datei hörte sonst nie
## auf, und die zurückgegebene Länge (für „warten bis fertig“) wäre gelogen.

const Config = preload("res://scripts/config.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const MusicPlayer = preload("res://scripts/audio/music_player.gd")
## Busse und Lautstärke-Regler (Menü-Prüfung 2026-11-16): Stimme auf "Voice", Einmal-Geräusche auf "SFX"; den Ausgleich des
## Duckens auf "Voice" setzt audio_buses (set_offset) zusammen mit dem Regler VOICE, nicht mehr dieses Skript absolut
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")

const MAX_SOUNDS := 16         # so viele Einmal-Geräusche gleichzeitig (punktuell + überall); darüber weicht das älteste
const VOICE_DUCK_DB := -10.0   # so weit weicht die Musik ZUSÄTZLICH unter einer Sprachzeile/Zwischensequenz
const WORLD_DUCK_DB := -9.0    # so weit weichen alle übrigen Geräusche (und die Musik) – die Stimme wird ausgeglichen
const VOICE_BUS := "Voice"
const DUCK_IN := 0.3
const DUCK_OUT := 0.8
## Positional (Rezept vehicle_sound/spiders): Bezugsabstand, Hörweite, Stereo-Breite
const POS_UNIT_SIZE := 12.0
const POS_MAX_DISTANCE := 140.0
const POS_PANNING := 0.55

var main
var _music: MusicPlayer
var _cache := {}       # angefragter Pfad -> AudioStream (Einmal-Fassung)
var _pending := {}     # angefragter Pfad -> aufgelöster Pfad: Hintergrund-Ladeauftrag läuft (prefetch)
var _missing := {}     # angefragter Pfad -> true: nicht gefunden (nur einmal warnen, nicht jedes Mal die Platte fragen)
var _sounds: Array = []   # laufende Einmal-Spieler (2D und 3D) – ungetypt: am Knoten hängende werden mit ihm frei
var _voice: AudioStreamPlayer
var _ducked := false
var _scene := false      # Zwischensequenz offen (cutscene_player.set_scene_duck)
var _duck_fx: AudioEffectAmplify
var _duck_tween: Tween
var _music_path := ""
var _music_db := 0.0
var _music_loop := true
var _gone := false


func _init() -> void:
	name = "MissionAudio"


func setup(p_main) -> void:
	main = p_main
	var music = main.get("music") if main != null else null
	if music is MusicPlayer:
		_music = music
	_voice = AudioStreamPlayer.new()
	_voice.name = "Voice"
	_voice.volume_db = Config.SFX_VOLUME_DB
	_voice.bus = _ensure_voice_bus()
	_voice.finished.connect(_on_voice_finished)
	add_child(_voice)


## Streams vorab laden (MissionData.audio_paths beim Missionsstart). Importierte Dateien im Hintergrund wie
## sound_effects.prefetch (das erste Laden kostete dort 10–50 ms mitten im Bild), Rohdateien sofort – die liest
## AudioLoader in 0,4–13 ms (gemessen), besser beim Start als mitten in der Szene.
func prefetch(paths: Array) -> void:
	for entry in paths:
		var path := str(entry)
		if path == "" or _cache.has(path) or _pending.has(path) or _missing.has(path):
			continue
		var real := AudioLoader.resolve_path(path)
		if real == "":
			_warn_missing(path)
			continue
		if AudioLoader.can_load_imported(real) and ResourceLoader.load_threaded_request(real) == OK:
			_pending[path] = real
			continue
		_stream(path)


## Nicht positional einmal abspielen. Rückgabe: Länge in Sekunden (0 = Datei fehlt) – für „warten bis fertig“.
func play(path: String, volume_db := 0.0) -> float:
	var stream := _stream(path)
	if stream == null:
		return 0.0
	var player := AudioStreamPlayer.new()
	player.name = "Sound"
	player.stream = stream
	player.volume_db = Config.SFX_VOLUME_DB + volume_db
	_start(player, self)
	return stream.get_length()


## Positional an einem festen Punkt (Zonenmitte, Stelle eines zerstörten Objekts).
func play_at(path: String, pos: Vector3, volume_db := 0.0) -> float:
	var stream := _stream(path)
	if stream == null:
		return 0.0
	var player := _make_3d(stream, volume_db)
	player.position = pos   # MissionAudio ist kein Node3D – die eigene Lage ist damit die Weltlage
	_start(player, self)
	return stream.get_length()


## Positional AM Knoten (fahrendes Tor, Objekt): Der Spieler wird sein Kind, wandert mit und endet, wenn der Knoten
## frei wird. Fehlt der Knoten: nichts (Rückgabe 0) – wer dann trotzdem etwas hören will, nimmt play_at an der
## letzten bekannten Stelle (ein Objekt, das gerade zerstört wird, ist dafür der typische Fall).
func play_on(node: Node3D, path: String, volume_db := 0.0) -> float:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return 0.0
	var stream := _stream(path)
	if stream == null:
		return 0.0
	_start(_make_3d(stream, volume_db), node)
	return stream.get_length()


## Sprachzeile (Zwischensequenz): eine Stimme – eine neue Zeile löst die laufende ab. Die Musik weicht, bis die
## Zeile zu Ende ist (finished) oder stop_voice kommt.
func voice(path: String, volume_db := 0.0) -> float:
	var stream := _stream(path)
	if stream == null or _voice == null:
		return 0.0
	_voice.stop()
	_voice.stream = stream
	_voice.volume_db = Config.SFX_VOLUME_DB + volume_db
	_voice.play()
	_update_duck()
	return stream.get_length()


func stop_voice() -> void:
	if _voice != null:
		_voice.stop()
	_update_duck()


## Zwischensequenz beginnt/endet (cutscene_player): auch ohne Sprachzeile ist die Welt solange leiser.
func set_scene_duck(on: bool) -> void:
	_scene = on
	_update_duck()


func _on_voice_finished() -> void:
	_update_duck()


## Ducking an/aus, je nachdem ob eine Zeile läuft oder eine Sequenz offen ist.
func _update_duck() -> void:
	var want := _scene or (_voice != null and _voice.playing)
	if want == _ducked:
		return
	_ducked = want
	if is_instance_valid(_music) and _music.is_inside_tree():
		_music.duck(VOICE_DUCK_DB if want else 0.0, DUCK_IN if want else DUCK_OUT)
	_tween_world(WORLD_DUCK_DB if want else 0.0, DUCK_IN if want else DUCK_OUT)


## Welt leiser (Verstärker auf Master), Stimme gleich laut (Voice-Bus gegengleich).
func _tween_world(target_db: float, time: float) -> void:
	var fx := _duck_effect()
	var vbus := AudioServer.get_bus_index(VOICE_BUS)
	if fx == null or vbus < 0:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	# Ausgleich auf "Voice" über audio_buses: Pegel = Regler VOICE + Ausgleich (Menü-Prüfung 2026-11-16; vorher absolut gesetzt)
	if time <= 0.0 or not is_inside_tree():
		fx.volume_db = target_db
		AudioBuses.set_offset(VOICE_BUS, -target_db)
		return
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(db: float) -> void:
		fx.volume_db = db
		AudioBuses.set_offset(VOICE_BUS, -db), fx.volume_db, target_db, time)


## Bus „Voice“ (→ Master) anlegen, falls es ihn nicht gibt (das Projekt hat kein Bus-Layout). Seit der Menü-Prüfung
## 2026-11-16 legt audio_buses ihn zusammen mit "Music" und "SFX" an und setzt dabei den Regler VOICE.
static func _ensure_voice_bus() -> String:
	return AudioBuses.bus(VOICE_BUS)


## Der Duck-Verstärker auf Master (einmal angelegt, an Stelle 0 – vor einer Aufnahme-Abgriff-Kette am Ende).
func _duck_effect() -> AudioEffectAmplify:
	if _duck_fx != null:
		return _duck_fx
	for i in AudioServer.get_bus_effect_count(0):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectAmplify and fx.resource_name == "MissionDuck":
			_duck_fx = fx
			return fx
	_duck_fx = AudioEffectAmplify.new()
	_duck_fx.resource_name = "MissionDuck"
	_duck_fx.volume_db = 0.0
	AudioServer.add_bus_effect(0, _duck_fx, 0)
	return _duck_fx


## Spielmusik ersetzen. path "" = zurück zur normalen Musik. volume_db relativ zur Spielmusik. Dasselbe Stück noch
## einmal (Sequenzmusik = laufende Missionsmusik) läuft einfach weiter, statt neu anzufangen.
func set_music(path: String, fade := 1.5, loop := true, volume_db := 0.0) -> void:
	path = path.strip_edges()
	if path == "":
		_music_path = ""
		_music_db = 0.0
		_music_loop = true
		if _music != null:
			_music.pop_track(fade)
		return
	if path == current_music() and is_equal_approx(volume_db, _music_db):
		return
	var stream := _stream(path)
	if stream == null:
		return   # Datei fehlt (gewarnt): lieber die laufende Musik behalten als Stille
	_music_path = path
	_music_db = volume_db
	_music_loop = loop
	if _music != null:
		_music.push_track(stream, fade, loop, volume_db)


## Pfad der laufenden Missionsmusik, "" = die normale Spielmusik läuft. Ein nicht schleifendes Stück, das zu Ende
## ist, zählt nicht mehr (MusicPlayer ist dann von selbst zur Playlist zurück).
func current_music() -> String:
	if _music != null and not _music.has_override():
		_music_path = ""
	return _music_path


## Was gerade läuft – zum Wiederherstellen nach einer Zwischensequenz (restore_music).
func music_state() -> Dictionary:
	var path := current_music()
	return {"file": path, "volume": _music_db if path != "" else 0.0, "loop": _music_loop if path != "" else true}


func restore_music(state: Dictionary, fade := 1.0) -> void:
	set_music(str(state.get("file", "")), fade, bool(state.get("loop", true)), float(state.get("volume", 0.0)))


## Missionsende: alle Geräusche und die Stimme aus, die Musik weicht nicht mehr. Die Missionsmusik selbst läuft unter
## dem Endschirm weiter (ein Siegesstück direkt vor WIN soll zu hören sein) – music = true nimmt auch sie weg.
func stop_all(music := false) -> void:
	for player in _sounds:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
			player.queue_free()
	_sounds.clear()
	stop_voice()
	if music:
		set_music("", 1.0)


func _exit_tree() -> void:
	_gone = true
	# Nie abgeholte Ladeaufträge abholen, damit beim Beenden nichts im Lader hängen bleibt (wie sound_effects)
	for path: String in _pending:
		ResourceLoader.load_threaded_get(str(_pending[path]))
	_pending.clear()
	for player in _sounds:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_sounds.clear()
	if _voice != null:
		_voice.stop()
		_voice.stream = null
	# Läuft die Szene weiter (nur der Runner geht), darf das Missionsstück nicht ewig weiterspielen. Beim Szenenwechsel
	# gehen erst wir, dann die MusicPlayer (späteres Geschwister weiter vorn) – ohne Blende kostet das nichts.
	if is_instance_valid(_music) and _music.is_inside_tree():
		_music.duck(0.0, 0.0)
		_music.pop_track(0.0)
	# Welt nie leise zurücklassen (der Tween stirbt mit uns)
	_scene = false
	_ducked = false
	_tween_world(0.0, 0.0)
	_cache.clear()


# ------------------------------------------------------------------------------

func _make_3d(stream: AudioStream, volume_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "Sound3D"
	player.stream = stream
	player.volume_db = Config.SFX_VOLUME_DB + volume_db
	player.max_distance = POS_MAX_DISTANCE
	# Bezugsabstand 12 m und inverse Dämpfung: Die Kamera schaut aus 40–70 m, das Ohr sitzt am Pivot – quadratisch
	# gedämpft wäre ein Geräusch am Bildrand kaum zu hören (vehicle_sound.gd, spiders.gd)
	player.unit_size = POS_UNIT_SIZE
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = POS_PANNING
	return player


## Spieler einhängen, abspielen, nach dem Ende freigeben. Über MAX_SOUNDS weicht das älteste Geräusch.
## player ungetypt: AudioStreamPlayer oder AudioStreamPlayer3D (gemeinsam haben sie nur Node – ohne play/finished).
func _start(player, parent: Node) -> void:
	_prune()
	while _sounds.size() >= MAX_SOUNDS:
		var oldest = _sounds.pop_front()
		if is_instance_valid(oldest):
			oldest.stop()
			oldest.queue_free()
	player.bus = AudioBuses.bus(AudioBuses.SFX)   # Regler EFFECTS (Menü-Prüfung 2026-11-16): play, play_at, play_on
	parent.add_child(player)
	_sounds.append(player)
	player.finished.connect(player.queue_free)
	player.play()


## Freigegebene Spieler vergessen (fertig gespielt, oder mit ihrem Knoten untergegangen).
func _prune() -> void:
	var alive: Array = []
	for player in _sounds:
		if is_instance_valid(player) and not player.is_queued_for_deletion():
			alive.append(player)
	_sounds = alive


## Stream holen: Zwischenspeicher, sonst abgeholter Vorab-Auftrag, sonst jetzt laden. null = Datei fehlt.
func _stream(path: String) -> AudioStream:
	path = path.strip_edges()
	if path == "" or _gone:
		return null
	if _cache.has(path):
		return _cache[path]
	if _missing.has(path):
		return null
	var stream: AudioStream = null
	if _pending.has(path):
		stream = ResourceLoader.load_threaded_get(str(_pending[path])) as AudioStream
		_pending.erase(path)
	if stream == null:
		stream = AudioLoader.load_stream(path)
	if stream == null:
		_warn_missing(path)
		return null
	stream = AudioLoader.once(stream)
	_cache[path] = stream
	return stream


func _warn_missing(path: String) -> void:
	if _missing.has(path):
		return
	_missing[path] = true
	push_warning("Missionsaudio nicht gefunden: %s" % path)
