extends Node
## vehicle_sound.gd – Schwebegeräusch der Autos. Jedes WACHE Auto bekommt einen 3D-Lautsprecher an seinen
## Knoten gehängt (der Ton wandert also mit und wird mit der Entfernung leiser); die Tonhöhe steigt mit dem
## Tempo, im Stand brummt es tiefer. Schlafende Autos (weit weg von Kamera und Agenten) sind stumm, ABGESTELLTE
## auch: Ihre Schwebefelder sind aus, ein Summen vom leeren Parkplatz ergäbe keinen Sinn.
## Flugwagen brummen tiefer (Turbinen statt Schwebefeld) und heulen mit dem SCHUB auf – beim Reiseflug wie beim
## senkrechten Steigen und Sinken, das sonst stumm bliebe (dort ist das waagerechte Tempo 0).
## Bewusst ein eigenes Modul statt eines Feldes in traffic.gd: Der Verkehr soll nichts über Audio wissen,
## und der Stream wird EINMAL geladen und von allen Wagen geteilt (die Datei ist ein halbes Megabyte groß).

const Config = preload("res://scripts/config.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")

const TICK := 0.25          # so oft werden Zuordnung und Tonhöhe aufgefrischt
const PITCH_IDLE := 0.82    # Tonhöhe im Stand
const PITCH_FAST := 1.18    # Tonhöhe bei Höchsttempo
const SKY_PITCH_IDLE := 0.70   # Flugwagen: Schweben auf der Stelle
const SKY_PITCH_FAST := 0.80   # ... bei vollem Schub (Reisetempo oder volle Steigrate)
const LOOP_PITCH_BOOST := 0.35 # Wende in der Luft: so viel höher als bei Höchsttempo auf der Straße

var _traffic
var _stream: AudioStream
var _players := {}          # Auto-Knoten -> AudioStreamPlayer3D
var _timer := 0.0
var _rng := RandomNumberGenerator.new()


func setup(traffic) -> void:
	name = "VehicleSound"
	_traffic = traffic
	_rng.seed = Config.CITY_SEED + 7211
	var loaded := AudioLoader.load_stream(Config.SFX_CAR_HOVER_PATH)
	if loaded == null:
		push_warning("Fahrgeräusch nicht gefunden: %s" % Config.SFX_CAR_HOVER_PATH)
		set_process(false)
		return
	_stream = AudioLoader.looped(loaded)


func _process(delta: float) -> void:
	if _stream == null or _traffic == null:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = TICK
	var alive := {}
	for car in _traffic.awake:
		var node: Node3D = car.node
		if not is_instance_valid(node):
			continue
		# Abgestellt: keinen Lautsprecher anlegen; ein vorhandener gilt als "nicht wach" und wird unten pausiert
		if car.parked:
			continue
		alive[node] = true
		var player: AudioStreamPlayer3D = _players.get(node)
		if player == null or not is_instance_valid(player):
			player = _make_player()
			node.add_child(player)
			player.play(_rng.randf() * maxf(1.0, _stream.get_length()))
			_players[node] = player
		# Der eigene Wagen bleibt still: Man sitzt drin, die Kamera klebt daran, und ein Dauerbrummen
		# direkt am Ohr nervt nach zehn Sekunden mehr, als es hilft.
		if car.get("driver") != null:
			player.stream_paused = true
			continue
		player.stream_paused = false
		if car.flyer:
			# Schub = waagerechtes Tempo oder Steigen/Sinken seit dem letzten Takt, je nachdem, was größer ist
			var y: float = node.global_position.y
			var last_y: float = float(player.get_meta("last_y", y))
			player.set_meta("last_y", y)
			var climb: float = absf(y - last_y) / TICK / Config.SKY_CLIMB
			var thrust: float = clampf(maxf(car.speed / Config.SKY_CRUISE_SPEED, climb), 0.0, 1.0)
			player.pitch_scale = lerpf(SKY_PITCH_IDLE, SKY_PITCH_FAST, thrust) * float(player.get_meta("tune", 1.0))
			continue
		# Wende in der Luft (Salto, traffic.gd): Das Kissen arbeitet als Schub – der Ton heult über das Fahrtempo
		# hinaus auf und fällt im Scheitel ab (dort ist er langsam). Bei 0,25 s Takt etwa zwölf Stufen je Wende.
		if car.looping:
			player.pitch_scale = lerpf(PITCH_IDLE, PITCH_FAST + LOOP_PITCH_BOOST, clampf(car.speed / 9.0, 0.0, 1.0)) \
				* float(player.get_meta("tune", 1.0))
			continue
		# Tonhöhe folgt dem Tempo: im Stand brummt der Schweber, bei voller Fahrt singt er
		var share: float = clampf(car.speed / maxf(car.max_speed, 0.1), 0.0, 1.0)
		player.pitch_scale = lerpf(PITCH_IDLE, PITCH_FAST, share) * float(player.get_meta("tune", 1.0))
	# Wagen, die eingeschlafen oder verschwunden sind: stumm schalten bzw. vergessen
	for node in _players.keys():
		if not is_instance_valid(node):
			_players.erase(node)
		elif not alive.has(node):
			var player: AudioStreamPlayer3D = _players[node]
			if is_instance_valid(player):
				player.stream_paused = true


func _make_player() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = "Hover"
	player.stream = _stream
	player.volume_db = Config.SFX_CAR_HOVER_DB
	player.max_distance = Config.SFX_CAR_HOVER_RANGE
	# Bezugsabstand 10 m und lineare (nicht quadratische) Dämpfung: Bei quadratischer Dämpfung und 4 m
	# Bezugsabstand war ein Auto in 16 m Entfernung schon 24 dB leiser – also praktisch stumm.
	player.unit_size = 10.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.5
	# jedes Auto klingt eine Spur anders, sonst wummern zwölf Wagen im Gleichklang
	player.set_meta("tune", _rng.randf_range(0.94, 1.06))
	return player


func _exit_tree() -> void:
	_players.clear()
