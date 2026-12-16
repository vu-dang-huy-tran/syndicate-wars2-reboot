extends Node
## weather.gd – Wetter der Großstadt:
##   - Regen hört zwischendurch auf und setzt wieder ein (weicher Übergang, der Regen-Sound folgt)
##   - dichte Nebelbänke ziehen zeitweise über Teile der Stadt, blenden ein, driften und lösen sich auf.
##     Sie bestehen aus bewegten 3D-Schwaden mit Lücken (shaders/fog_bank.gdshader).
##   - bei Regen wird auch der allgemeine Dunst dichter
##   - BODENSCHWADEN: niedrige Nebelfetzen ziehen ständig um den Kamera-Pivot durch die Straßen
##     (Config.GROUND_MIST_*). Wer aus dem Umkreis hinaustreibt, wird gegen den Wind neu aufgesetzt.
##   - darunter liegt immer das Grundrauschen der Stadt

const Config = preload("res://scripts/config.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const FOG_BANK_SHADER := preload("res://shaders/fog_bank.gdshader")
const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const Rain = preload("res://scripts/effects/rain.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const RAIN_FADE := 12.0        # Sekunden für Einsetzen/Aufhören des Regens
const FOG_FADE := 20.0         # Sekunden für Auf-/Abbau einer Nebelbank
const FOG_BANK_SIZE := Vector3(60.0, 18.0, 60.0)
const FOG_NOISE_SIZE := 64    # Kantenlänge der 3D-Rauschtextur in Voxeln
const FOG_DRIFT_SPEED := 1.2   # m/s
const HAZE_RAIN_FACTOR := 1.8  # so viel dichter ist der allgemeine Dunst bei Regen
## Nässe der Straße. Sie hinkt dem Regen absichtlich hinterher: Nass wird es schnell, trocken sehr
## langsam – sonst schaltet die halbe Stadt beim Aufhören des Regens in einer Sekunde auf matt um.
## WET_FLOOR: So feucht bleibt die Stadt auch bei Trockenheit; eine staubtrockene Neonstadt bei Nacht
## sieht tot aus, und die Spiegelungen sind der halbe Look.
const WET_RISE := 18.0         # Sekunden von trocken bis voll nass
const WET_DRY := 75.0          # Sekunden zurück (Pfützen stehen noch, wenn es längst aufgehört hat)
const WET_FLOOR := 0.22
const FIELD_STEP := 16.0       # so grob rastet die Höhenkarte des Regens ein (jede Bewegung = ein Neuzeichnen)
const MIST_SIZE := Vector3(36.0, 5.0, 36.0)  # eine Schwade: flach und breit
const MIST_RANGE := 75.0       # so weit um den Pivot leben die Schwaden
const MIST_FADE := 0.25        # Dichte je Sekunde beim Auf- und Abbau
## GELÄNDE: Die Höhenkarte des Regens steigt mit dem Boden unter der Kamera mit, aber nur in Sprüngen von so viel
## (jede Bewegung zeichnet sie neu, siehe FIELD_STEP). Nebelbänke und Schwaden kleben an Terrain.height_at unter
## sich; ihr Shader bekommt den Boden als ground_y (dichter am Boden, oben dünner). Ohne Gelände alles wie vorher.
const FIELD_STEP_Y := 4.0
const BANK_LIFT := FOG_BANK_SIZE.y * 0.3   # Mitte einer Nebelbank über dem Boden
const MIST_LIFT := 1.2                     # Mitte einer Bodenschwade über dem Boden


class FogBank:
	var volume: FogVolume
	var material: ShaderMaterial
	var velocity := Vector3.ZERO
	var density := 0.0
	var target := 0.0
	var timer := 0.0  # Sekunden bis zum nächsten Zustandswechsel (aufziehen / auflösen)
	var ground := 0.0 # zuletzt an den Shader gegebener Boden (ground_y, nur mit Gelände)


## 0 = trocken, 1 = voller Regen
var rain_intensity := 1.0

var _rain_target := 1.0
## OHNE LUFT (Mond, Mission world.airless): kein Regen, kein Gewitter, keine Nebelbänke, kein Stadt- und Regenrauschen.
var airless := false:
	set(value):
		airless = value
		if value:
			_rain_target = 0.0
			rain_intensity = 0.0
			_apply_rain()
			for player: AudioStreamPlayer in [_city_player, _rain_player]:
				if player != null:
					player.stop()
			for bank in _banks:
				bank.target = 0.0
				bank.density = 0.0
				_apply_bank(bank)
var _rain_timer := 0.0
var _rain: GPUParticles3D
var _veil: GPUParticles3D     # Lichtregen (rain.gd build_veil, Config.RAIN_VEIL): Kind des Regens, null = aus
## TROCKENE KÄSTEN (Regennacht Teil 1): Häuser, deren Hülle gerade durchsichtig ist (aufgeschnitten oder als Gitter), melden wir
## dem Regen-Shader – dort regnet es nicht hinein (rain.gd set_dry_boxes). building_interiors wird nur GELESEN.
var _interiors = null
var _dry_on := false           # nur mit dem Licht-Material (Rain.lit_enabled)
var _dry_count := -1
var _dry_c := PackedVector4Array()
var _dry_h := PackedVector4Array()
var _veil_scale := 1.0        # zuletzt gesetzte Feldgröße des Lichtregens (Rain.set_veil_scale)
var _veil_xray := false       # Röntgen-Ansicht zuletzt an: dann ist der Lichtregen ausgeblendet
var _environment: Environment
var _base_haze := 0.0
## ZIELFERNROHR (2026-11-25), Vertrag §5.1/§8.4: Faktor auf die Dichte des Volumennebels. Nur im Visier ≠ 1 (scope_world.gd setzt
## 0,6 beim Umschalten und 1,0 zurück); auf Augenhöhe läge sonst nach 60 m eine violette Wand. Die Dichte schreibt _apply_rain
## aus _base_haze neu – das Setzen rechnet sie sofort nach (sonst erst beim nächsten Regenwechsel). 1,0 = bitgleich.
var scope_haze_scale := 1.0:
	set(value):
		scope_haze_scale = value
		if _environment != null:
			_environment.volumetric_fog_density = lerpf(_base_haze, _base_haze * HAZE_RAIN_FACTOR, rain_intensity) * scope_haze_scale
var _materials                 # material_library.gd – hält die Straßen-Shader (Nässe)
var _bubbles = null            # combat.bubbles (Zeitblasen des Chromotap) – nur gelesen: Blut darin wäscht in Zeitlupe aus
var _field: GPUParticlesCollisionHeightField3D  # Höhenkarte für den Aufprall der Tropfen
## Mondlicht: das einzige Licht der Stadt, das Schatten wirft. Der Blitz läuft darüber, damit er
## sofort bis auf die Straße durchschlägt. main.gd reicht es nach dem Bau nach.
var moon: DirectionalLight3D
var _flash := 0.0              # Restzeit des laufenden Blitzes
var _lightning_timer := 0.0
var _strike_pending := false   # Einschlag wird im Physikschritt ausgeführt (Strahlenabfrage)
var _flash_power := 1.0        # 1 = Einschlag, weniger = Wetterleuchten
## Grundwerte, auf die nach dem Blitz zurückgestellt wird. Sie werden beim Einsetzen GEMERKT und nicht
## aus config.gd genommen – sonst überschreibt jeder Blitz, was im Grafik-Panel eingestellt wurde.
var _moon_base := 0.0
var _moon_fog_base := 0.0
var _ambient_base := 0.0
var _thunder: AudioStream      # eine Aufnahme; die Entfernung macht Tonhöhe + Lautstärke
var _thunder_player: AudioStreamPlayer
var _wetness := 1.0
var _rain_player: AudioStreamPlayer
var _city_player: AudioStreamPlayer
var _banks: Array[FogBank] = []
var _mists: Array[FogBank] = []   # Bodenschwaden (dieselbe Klasse, anderes Leben)
var _mist_density := Config.GROUND_MIST_DENSITY
var _mist_wind := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Weather"


func setup(rain: GPUParticles3D, environment: Environment, materials = null,
		field: GPUParticlesCollisionHeightField3D = null) -> void:
	_rain = rain
	_veil = rain.get_node_or_null(Rain.VEIL_NAME) as GPUParticles3D if rain != null else null
	_dry_on = rain != null and Rain.lit_enabled()
	_environment = environment
	_materials = materials
	_field = field
	# Blut wäscht im Regen aus (Config.BLOOD_RAIN_WASH): marks.gd liest die Pfützenmaske der Straße – in Pfützen geht es schneller
	if materials != null and Config.BLOOD_RAIN_WASH:
		var street = materials.get("ground")
		if street is ShaderMaterial:
			Marks.set_puddle_mask((street as ShaderMaterial).get_shader_parameter("puddle_tex") as Texture2D)
	_base_haze = environment.volumetric_fog_density
	_rng.randomize()  # das Wetter soll bei jedem Start anders verlaufen

	_rain_target = 1.0
	rain_intensity = 1.0
	_lightning_timer = _rng.randf_range(Config.LIGHTNING_PAUSE.x, Config.LIGHTNING_PAUSE.y)
	_rain_timer = _rng.randf_range(Config.WEATHER_RAIN_DURATION.x, Config.WEATHER_RAIN_DURATION.y)

	# Donner: eine Aufnahme, nicht ortsgebunden (ein Gewitter hört man überall gleich, nur unterschiedlich
	# weit weg) – deshalb ein eigener Spieler und nicht der Weg über sound_effects, der ab 110 m verstummt.
	if Config.LIGHTNING:
		_thunder = AudioLoader.load_stream(Config.SFX_THUNDER)
		_thunder_player = AudioStreamPlayer.new()
		_thunder_player.name = "Thunder"
		add_child(_thunder_player)

	_city_player = _make_loop_player("CityAmbience", Config.AMBIENT_CITY, Config.AMBIENT_CITY_VOLUME_DB)
	_rain_player = _make_loop_player("RainAmbience", Config.AMBIENT_RAIN, Config.AMBIENT_RAIN_VOLUME_DB)

	var noise := _make_fog_noise()
	for i in Config.WEATHER_FOG_BANKS:
		var bank := FogBank.new()
		bank.material = ShaderMaterial.new()
		bank.material.shader = FOG_BANK_SHADER
		bank.material.set_shader_parameter("noise_tex", noise)
		bank.volume = FogVolume.new()
		bank.volume.name = "FogBank_%d" % i
		bank.volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		bank.volume.size = FOG_BANK_SIZE
		bank.volume.material = bank.material
		bank.volume.visible = false
		add_child(bank.volume)
		# Versetzt starten, damit nicht alle Bänke gleichzeitig aufziehen
		bank.timer = _rng.randf_range(5.0, Config.WEATHER_FOG_PAUSE.y)
		_banks.append(bank)
	# Bodenschwaden: ein gemeinsamer Wind, versetzt gestartet
	var wind_angle := _rng.randf_range(0.0, TAU)
	_mist_wind = Vector3(cos(wind_angle), 0.0, sin(wind_angle)) * Config.GROUND_MIST_SPEED
	for i in Config.GROUND_MIST_COUNT:
		var mist := FogBank.new()
		mist.material = ShaderMaterial.new()
		mist.material.shader = FOG_BANK_SHADER
		mist.material.set_shader_parameter("noise_tex", noise)
		mist.material.set_shader_parameter("noise_scale", 0.13)      # kleinere Schwaden (~8 m) als die Bänke
		mist.material.set_shader_parameter("coverage", 0.5)
		mist.material.set_shader_parameter("height_falloff", 0.55)   # dicht am Boden, oben schnell weg
		mist.material.set_shader_parameter("albedo", Color(0.72, 0.72, 0.86))
		mist.material.set_shader_parameter("emission", Color(0.04, 0.03, 0.07))
		mist.material.set_shader_parameter("wind", _mist_wind)
		mist.volume = FogVolume.new()
		mist.volume.name = "GroundMist_%d" % i
		mist.volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		mist.volume.size = MIST_SIZE
		mist.volume.material = mist.material
		mist.volume.visible = false
		mist.velocity = _mist_wind * _rng.randf_range(0.7, 1.15)
		add_child(mist.volume)
		_place_mist(mist, true)
		mist.density = _rng.randf_range(0.0, 1.0) * _mist_target()  # nicht alle gleichzeitig aufziehen
		_mists.append(mist)
	_apply_rain()


## Regen sofort (instant) oder mit Übergang ein-/ausschalten. Der Zufallswechsel läuft danach normal weiter.
func set_rain(on: bool, instant := false) -> void:
	_rain_target = 1.0 if on else 0.0
	var duration := Config.WEATHER_RAIN_DURATION if on else Config.WEATHER_DRY_DURATION
	_rain_timer = _rng.randf_range(duration.x, duration.y)
	if instant:
		rain_intensity = _rain_target
		_apply_rain()


## Eine Nebelbank an einer bestimmten Stelle aufziehen lassen (z. B. zum Testen).
func spawn_fog_bank(center: Vector3, instant := false) -> void:
	var bank := _banks[0]
	for candidate in _banks:
		if candidate.density < bank.density:
			bank = candidate
	_start_bank(bank, center)
	if instant:
		bank.density = bank.target
		_apply_bank(bank)


func _process(delta: float) -> void:
	if airless:
		return
	_rain_timer -= delta
	if _rain_timer <= 0.0:
		set_rain(_rain_target < 0.5)
	if not is_equal_approx(rain_intensity, _rain_target):
		rain_intensity = move_toward(rain_intensity, _rain_target, delta / RAIN_FADE)
		_apply_rain()
	_update_wetness(delta)
	if Marks.wash_enabled and rain_intensity > Marks.WASH_RAIN_MIN:
		# Blut im Freien läuft aus und wäscht weg – nur bei echtem Regen, nicht bei Restnässe (marks.gd, Config.BLOOD_RAIN_WASH)
		Marks.wash_step(delta, rain_intensity, _time_bubbles())
	_update_rain_field()
	_update_dry_boxes()
	_update_veil_field()
	_update_lightning(delta)

	for bank in _banks:
		bank.timer -= delta
		if bank.timer <= 0.0:
			if bank.target > 0.0:
				bank.target = 0.0  # auflösen, danach Pause
				bank.timer = _rng.randf_range(Config.WEATHER_FOG_PAUSE.x, Config.WEATHER_FOG_PAUSE.y) + FOG_FADE
			else:
				_start_bank(bank, _random_city_point())
		if bank.density > 0.0 or bank.target > 0.0:
			bank.density = move_toward(bank.density, bank.target, delta * Config.WEATHER_FOG_DENSITY.y / FOG_FADE)
			bank.volume.position += bank.velocity * delta
			_follow_ground(bank, BANK_LIFT)
			_apply_bank(bank)
	_update_mist(delta)


## Bodenschwaden: mit dem Wind treiben, am Rand des Umkreises verblassen und gegen den Wind neu aufsetzen.
func _update_mist(delta: float) -> void:
	if _mists.is_empty():
		return
	var pivot := _pivot()
	for mist in _mists:
		mist.volume.position += mist.velocity * delta
		_follow_ground(mist, MIST_LIFT)
		var away := mist.volume.position - pivot
		away.y = 0.0
		var leaving := away.length() > MIST_RANGE or away.dot(mist.velocity) > 0.0 and away.length() > MIST_RANGE * 0.8
		mist.target = 0.0 if leaving else _mist_target()
		mist.density = move_toward(mist.density, mist.target, delta * MIST_FADE)
		if leaving and mist.density <= 0.0005:
			_place_mist(mist, false)
		_apply_bank(mist)


## Schwade um den Pivot aufsetzen: beim Start irgendwo im Umkreis, später gegen den Wind am Rand.
func _place_mist(mist: FogBank, anywhere: bool) -> void:
	var pivot := _pivot()
	var side := Vector3(-_mist_wind.z, 0.0, _mist_wind.x).normalized()
	var pos: Vector3
	if anywhere:
		pos = pivot + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)) * MIST_RANGE * 0.7
	else:
		pos = pivot - _mist_wind.normalized() * MIST_RANGE * 0.85 + side * _rng.randf_range(-0.9, 0.9) * MIST_RANGE
	mist.volume.position = Vector3(pos.x, MIST_LIFT, pos.z)
	_follow_ground(mist, MIST_LIFT)
	mist.velocity = _mist_wind * _rng.randf_range(0.7, 1.15)


func _mist_target() -> float:
	return _mist_density * lerpf(0.55, 1.0, rain_intensity)


## Kamera-Pivot: der Regen hängt an camera_rig, dessen Position ist der Pivot.
func _pivot() -> Vector3:
	if _rain != null and _rain.get_parent() is Node3D:
		return (_rain.get_parent() as Node3D).global_position
	return Vector3.ZERO


## Dichte der Bodenschwaden (Grafik-Panel, F10); 0 = aus.
func set_mist_density(value: float) -> void:
	_mist_density = value


## Blitz: Für einen Augenblick wird die GANZE Stadt hell. Mondlicht, Umgebungslicht und das Streulicht
## des Mondes im Nebel laufen zusammen auf einer Kurve (siehe Config.LIGHTNING_*), sonst sähe man nur
## einen helleren Mond. Die Kurve ist absichtlich SOFORT voll da – ein Blitz baut sich nicht auf – und
## zuckt dann zwei-, dreimal aus.
func _update_lightning(delta: float) -> void:
	if moon == null or _environment == null or not Config.LIGHTNING:
		return
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		if _flash <= 0.0:
			moon.light_energy = _moon_base
			moon.light_volumetric_fog_energy = _moon_fog_base
			_environment.ambient_light_energy = _ambient_base
			return
		var t := 1.0 - _flash / Config.LIGHTNING_TIME  # 0 beim Einschlag, 1 am Ende
		var pulse := exp(-t * 7.0) * absf(cos(t * PI * 7.0)) * _flash_power
		moon.light_energy = _moon_base + pulse * Config.LIGHTNING_ENERGY
		moon.light_volumetric_fog_energy = _moon_fog_base + pulse * Config.LIGHTNING_FOG
		_environment.ambient_light_energy = _ambient_base + pulse * Config.LIGHTNING_AMBIENT
		return
	if rain_intensity < 0.5:
		return
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = _rng.randf_range(Config.LIGHTNING_PAUSE.x, Config.LIGHTNING_PAUSE.y)
		if _rng.randf() < Config.LIGHTNING_STRIKE_CHANCE:
			strike_now()
		else:
			# Wetterleuchten: schwächerer Schein über der Stadt und fernes Grollen, kein sichtbarer Blitz
			_begin_flash(Config.LIGHTNING_SHEET)
			_roll_thunder(_rng.randf_range(Config.THUNDER_DISTANT.x, Config.THUNDER_DISTANT.y))


## Blitzeinschlag sofort auslösen (Grafik-Panel, Tests). Der Einschlag selbst folgt im Physikschritt.
func strike_now() -> void:
	if moon == null or _environment == null:
		return
	_begin_flash(1.0)
	_strike_pending = true


## Blitz starten und die Grundwerte merken, auf die danach zurückgestellt wird.
func _begin_flash(power: float) -> void:
	if _flash <= 0.0:
		_moon_base = moon.light_energy
		_moon_fog_base = moon.light_volumetric_fog_energy
		_ambient_base = _environment.ambient_light_energy
	_flash_power = power
	_flash = Config.LIGHTNING_TIME


## Einschlag: Der Blitz sucht sich das Höchste an einer Stelle in Kameranähe – ein Dach, sonst die
## Straße. Die Strahlenabfrage darf nur im Physikschritt laufen, darum der Umweg über _strike_pending.
func _physics_process(_delta: float) -> void:
	if not _strike_pending:
		return
	_strike_pending = false
	_strike()


func _strike() -> void:
	if _rain == null:
		return
	# Als Elternknoten die KAMERA-Aufhängung nehmen, nicht main: fx richtet seine Bänder zur Kamera aus und
	# sucht sie über parent.get_viewport(). Von main aus führt das in den Root-Viewport, und der hat seit
	# dem Pixel-Look gar keine 3D-Kamera mehr (die steckt im SubViewport). fx nimmt dann seinen Notbehelf
	# "30 m über dem Anfangspunkt" – bei einem fast senkrechten Blitz zeigt das Band damit exakt von der
	# Kamera weg und wird unendlich dünn, also unsichtbar. Die Meshes stehen ohnehin in Weltkoordinaten
	# (top_level), der Elternknoten ändert an ihrer Lage nichts.
	var host := _rain.get_parent() as Node3D
	if host == null:
		return
	var camera_at := _rain.global_position
	# In Blickrichtung streuen, damit der Einschlag im Bild landet und nicht hinter der Kamera
	# ZUR Kamera hin streuen (Blickrichtung + 180 Grad): Dort landet der Einschlag in der unteren
	# Bildhälfte, und über ihm bleibt die ganze Bildhöhe für den Blitz.
	var back := host.global_transform.basis.z
	var heading := atan2(back.x, back.z) + deg_to_rad(_rng.randf_range(
		-Config.LIGHTNING_STRIKE_SPREAD, Config.LIGHTNING_STRIKE_SPREAD))
	var reach := _rng.randf_range(Config.LIGHTNING_STRIKE_RANGE.x, Config.LIGHTNING_STRIKE_RANGE.y)
	var spot := Vector3(camera_at.x + sin(heading) * reach, 0.0, camera_at.z + cos(heading) * reach)
	spot.y = Terrain.height_at(spot.x, spot.z)   # Gelände: Strahl und Rückfall ab dem Boden dort (sonst 0 wie vorher)
	var space := host.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 200.0, spot + Vector3.DOWN * 2.0)
	query.collision_mask = ~Config.LAYER_COAT   # alles wie bisher, nur nicht den weichen Agentenmantel (soft_coat.gd)
	var hit := space.intersect_ray(query)
	var impact: Vector3 = hit.get("position", spot)
	# Der Blitz beginnt über dem Einschlag, deutlich versetzt – senkrecht von oben sieht man ihn kaum
	var lean := Vector3(_rng.randf_range(-14.0, 14.0), Config.LIGHTNING_HEIGHT, _rng.randf_range(-14.0, 14.0))
	var start := impact + lean
	var tint := Color(0.72, 0.86, 1.0)
	# Fx.bolt statt Fx.lightning: Letzteres ist für Treffer über wenige Meter gebaut und bleibt auf 70 m
	# fast gerade – es sähe aus wie eine Stange. bolt() macht wenige harte Knicke und ein paar Äste.
	Fx.bolt(host, start, impact, tint, Config.LIGHTNING_BOLT_TIME, Config.LIGHTNING_KINK,
		Config.LIGHTNING_WIDTH, Config.LIGHTNING_FORKS)
	# Ring am Boden: nur ein kurzer Kringel am Fußpunkt. Groß und hell gezogen wird er zum Hauptdarsteller
	# und nimmt dem Blitz die Schau – er soll den Einschlag markieren, mehr nicht.
	Fx.ring(host, impact, 0.3, 2.0, tint * 0.30, 0.26, 0.16)
	Fx.flash(host, impact + Vector3.UP, Color(0.70, 0.85, 1.0),
		Config.LIGHTNING_LIGHT_ENERGY, Config.LIGHTNING_LIGHT_RANGE, 0.5, true)
	_roll_thunder(impact.distance_to(camera_at))


## Donner nach der Laufzeit des Schalls abspielen. Je weiter weg, desto später, leiser und dumpfer –
## genau diese Verzögerung macht aus einem Lichtblitz ein Gewitter.
func _roll_thunder(distance: float) -> void:
	if _thunder == null or _thunder_player == null:
		return
	var far := clampf(distance / Config.THUNDER_DISTANT.y, 0.0, 1.0)
	var volume := Config.THUNDER_DB + far * Config.THUNDER_FAR_DB
	var pitch := lerpf(Config.THUNDER_PITCH.x, Config.THUNDER_PITCH.y, far) * _rng.randf_range(0.95, 1.05)
	var delay := clampf(distance / Config.THUNDER_SPEED, 0.08, 6.0)
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if _thunder_player == null or not is_instance_valid(_thunder_player):
			return
		_thunder_player.stream = _thunder
		_thunder_player.volume_db = volume
		_thunder_player.pitch_scale = pitch
		_thunder_player.play())


## Höhenkarte des Regens der Kamera nachführen, aber nur in Sprüngen von FIELD_STEP: Sie zeichnet die
## Stadt bei JEDER Bewegung neu ab, an der Kamera hängend wäre das ein zusätzlicher Durchgang je Bild.
## Bei Trockenheit ist sie ganz aus – ohne Tropfen gibt es nichts abzuprallen.
func _update_rain_field() -> void:
	if _field == null or _rain == null:
		return
	var wanted := rain_intensity > 0.02
	if _field.visible != wanted:
		_field.visible = wanted
	if not wanted:
		return
	var at := _rain.global_position
	var target := Vector3(round(at.x / FIELD_STEP) * FIELD_STEP, _field.global_position.y,
		round(at.z / FIELD_STEP) * FIELD_STEP)
	if Terrain.active:
		# Gelände: die Höhenkarte deckt Rain.FIELD_HEIGHT ± halbe Höhe um den Boden unter der Kamera ab
		target.y = Rain.FIELD_HEIGHT + round(Terrain.height_at(target.x, target.z) / FIELD_STEP_Y) * FIELD_STEP_Y
	if absf(target.x - _field.global_position.x) > 0.01 or absf(target.z - _field.global_position.z) > 0.01 \
			or absf(target.y - _field.global_position.y) > 0.01:
		_field.global_position = target


## Feld des Lichtregens dem Zoom nachführen: Der Regen hängt an der Kamera-Aufhängung, deren distance ist der Zoom. Gesetzt wird
## nur, wenn sich die Feldgröße um mehr als 2 % ändert (zwei Zuweisungen, kein Neustart der Partikel).
## HÖHE AM BODEN FESTGEMACHT (Nacharbeit 12.11.): Der Lichtregen entsteht RAIN_VEIL_HEIGHT über dem BODEN unter dem Pivot,
## nicht über dem Pivot. Der steigt mit der Etage der Auswahl (camera_rig.pivot_height, 3 m je Etage), mit dem Flugwagen und
## beim Atompilz – vom 2. Obergeschoss an endeten die Tropfen (0,5 s Leben) über den Laternenkegeln der Straße. Im Keller
## liegt der Pivot unter dem Boden, dort hebt dieselbe Rechnung das Feld an. Eine Zuweisung, nur bei Änderung.
func _update_veil_field() -> void:
	if _veil == null or _rain == null:
		return
	var rig := _rain.get_parent() as Node3D
	if rig == null:
		return
	var ground = rig.get("ground_y")   # camera_rig: Boden unter dem Pivot (ohne Gelände 0)
	var lift: float = rig.global_position.y - (float(ground) if ground is float else 0.0)
	var veil_y := Config.RAIN_VEIL_HEIGHT - Rain.RAIN_TOP - lift
	if absf(veil_y - _veil.position.y) > 0.05:
		_veil.position.y = veil_y
	var zoom = rig.get("distance")
	if not (zoom is float):
		return
	var wanted := clampf(float(zoom) / Config.RAIN_VEIL_ZOOM_REF, 1.0, Config.RAIN_VEIL_ZOOM_MAX)
	if absf(wanted - _veil_scale) < 0.02:
		return
	_veil_scale = wanted
	Rain.set_veil_scale(_veil, wanted)


## Trockene Kästen nachführen: die Häuser, in denen gerade jemand von uns steht (building_interiors._occupied, Etage offen) und
## die als Gitter gezeigten (_wire: Haus unter der Maus, Sichtblocker). Beides sind kleine Dictionaries (eine Handvoll Einträge),
## gesetzt wird nur bei Änderung. Fehlt building_interiors oder eines der Felder, bleibt es bei 0 Kästen (Regen wie vorher).
func _update_dry_boxes() -> void:
	if not _dry_on or rain_intensity <= 0.01:
		return
	if _interiors == null or not is_instance_valid(_interiors):
		var host := get_parent()
		_interiors = host.get("interiors") if host != null else null
		if _interiors == null:
			return
	# RÖNTGEN-ANSICHT: Dort sind ALLE Häuser durchsichtig, das Höhenfeld hielte den Regen nirgends mehr auf und sechs Kästen
	# reichen nicht – der Lichtregen bleibt so lange aus (nur beim Wechsel gesetzt, der Regen selbst bleibt wie immer).
	var xray = _interiors.get("_xray")
	var xray_on: bool = xray is bool and xray
	if xray_on != _veil_xray:
		_veil_xray = xray_on
		if _veil != null:
			_veil.visible = not xray_on
	var c := PackedVector4Array()
	var h := PackedVector4Array()
	c.resize(Rain.DRY_MAX)
	h.resize(Rain.DRY_MAX)
	var seen: Array = []
	var occupied = _interiors.get("_occupied")
	if occupied is Dictionary:
		for entry in (occupied as Dictionary).keys():
			_add_dry_box(entry, seen, c, h)
	var wire = _interiors.get("_wire")
	var by_body = _interiors.get("_by_body")
	if wire is Dictionary and by_body is Dictionary:
		for body in (wire as Dictionary).keys():
			if is_instance_valid(body):
				_add_dry_box((by_body as Dictionary).get(body), seen, c, h)
	if seen.size() == _dry_count and c == _dry_c and h == _dry_h:
		return
	_dry_count = seen.size()
	_dry_c = c
	_dry_h = h
	Rain.set_dry_boxes(_rain, _dry_count, c, h)


## Ein Haus (building_interiors.Entry: body = Kastenmitte, size = Kantenlängen) als trockenen Kasten eintragen. Etwas größer als
## das Haus: Tropfen in der Wandstärke und dicht über dem Dach sollen mit weg sein.
func _add_dry_box(entry, seen: Array, c: PackedVector4Array, h: PackedVector4Array) -> void:
	if entry == null or seen.has(entry) or seen.size() >= Rain.DRY_MAX:
		return
	var body = entry.get("body")   # ohne Typ: ein schon freigegebener Körper (Einsturz) darf hier nicht als Zuweisungsfehler enden
	if not is_instance_valid(body) or not (body is Node3D) or not (body as Node3D).is_inside_tree():
		return
	var size: Vector3 = entry.get("size")
	var xform := (body as Node3D).global_transform
	var axis := Vector2(xform.basis.x.x, xform.basis.x.z)
	if axis.length_squared() < 0.0001:
		return
	axis = axis.normalized()
	var i := seen.size()
	seen.append(entry)
	c[i] = Vector4(xform.origin.x, xform.origin.y, xform.origin.z, axis.x)
	h[i] = Vector4(size.x * 0.5 + 0.3, size.y * 0.5 + 0.6, size.z * 0.5 + 0.3, axis.y)


## Zeitblasen des Chromotap (combat.bubbles), solange welche stehen – sonst null. Nur gelesen: marks._wash_pass fragt je
## besuchtem Fleck warp_at, Blut in einer Blase wäscht in deren Zeitlupe aus. Fehlt combat oder das Feld, bleibt es bei null.
func _time_bubbles():
	if _bubbles == null or not is_instance_valid(_bubbles):
		var host := get_parent()
		var combat = host.get("combat") if host != null else null
		_bubbles = combat.get("bubbles") if combat != null and is_instance_valid(combat) else null
		if _bubbles == null or not is_instance_valid(_bubbles):
			return null
	return _bubbles if _bubbles.has_bubbles() else null


## Nässe der Straße nachführen (zwei Shader-Parameter, kein Knoten – kostet nichts).
func _update_wetness(delta: float) -> void:
	if _materials == null:
		return
	var target := WET_FLOOR + (1.0 - WET_FLOOR) * rain_intensity
	var seconds := WET_RISE if target > _wetness else WET_DRY
	var next := move_toward(_wetness, target, delta / seconds)
	if is_equal_approx(next, _wetness):
		return
	_wetness = next
	_materials.set_street_wetness(_wetness, rain_intensity)


func _start_bank(bank: FogBank, center: Vector3) -> void:
	bank.volume.position = Vector3(center.x, FOG_BANK_SIZE.y * 0.3, center.z)
	_follow_ground(bank, BANK_LIFT)
	var angle := _rng.randf_range(0.0, TAU)
	bank.velocity = Vector3(cos(angle), 0.0, sin(angle)) * FOG_DRIFT_SPEED * _rng.randf_range(0.5, 1.0)
	bank.material.set_shader_parameter("wind", bank.velocity)  # Schwaden ziehen mit der Bank
	bank.target = _rng.randf_range(Config.WEATHER_FOG_DENSITY.x, Config.WEATHER_FOG_DENSITY.y)
	bank.timer = _rng.randf_range(Config.WEATHER_FOG_HOLD.x, Config.WEATHER_FOG_HOLD.y) + FOG_FADE


func _apply_bank(bank: FogBank) -> void:
	bank.material.set_shader_parameter("density", bank.density)
	bank.volume.visible = bank.density > 0.0005


func _apply_rain() -> void:
	if _rain != null:
		_rain.amount_ratio = rain_intensity
		_rain.visible = rain_intensity > 0.01
		if _veil != null:
			_veil.amount_ratio = rain_intensity   # unsichtbar wird er mit dem Regen (Kindknoten)
	if _rain_player != null:
		_rain_player.volume_db = Config.AMBIENT_RAIN_VOLUME_DB + linear_to_db(maxf(rain_intensity, 0.001))
	if _environment != null:
		# ZIELFERNROHR (2026-11-25): × scope_haze_scale (1 ohne Visier = bitgleich), siehe dort
		_environment.volumetric_fog_density = lerpf(_base_haze, _base_haze * HAZE_RAIN_FACTOR, rain_intensity) * scope_haze_scale
	if _materials != null:
		# Bei Regen weht es stärker – ein Shader-Parameter je Windmaterial, kein bewegter Knoten
		_materials.set_wind(Config.WIND_STRENGTH * lerpf(1.0, Config.WIND_RAIN_FACTOR, rain_intensity))


## Sichtbarkeit des Regens (Grafik-Panel, F10): Faktor auf die Deckkraft der Tropfen, 1 = Vorgabe aus
## rain.gd. Das Tropfenmaterial gehört allein dem Regen (kein Cache-Material), darf also verändert werden.
## Seit Regennacht Teil 1 kennt rain.gd beide Materialarten (ungeschattet / nimmt Licht an) und den Lichtregen.
func set_rain_visibility(factor: float) -> void:
	Rain.set_visibility(_rain, factor)


## Grunddichte des allgemeinen Dunsts setzen (Grafik-Panel, F10). _apply_rain rechnet jedes Bild von
## hier aus hoch – ein direkt gesetztes volumetric_fog_density wäre im nächsten Bild wieder weg.
func set_base_haze(value: float) -> void:
	_base_haze = value
	_apply_rain()


## Nahtloses 3D-Rauschen (fraktales Simplex) für die Schwaden aller Nebelbänke.
static func _make_fog_noise() -> NoiseTexture3D:
	var fast_noise := FastNoiseLite.new()
	fast_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fast_noise.frequency = 0.05
	fast_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	fast_noise.fractal_octaves = 3
	var texture := NoiseTexture3D.new()
	texture.width = FOG_NOISE_SIZE
	texture.height = FOG_NOISE_SIZE
	texture.depth = FOG_NOISE_SIZE
	texture.seamless = true
	texture.normalize = true
	texture.noise = fast_noise
	return texture


func _random_city_point() -> Vector3:
	var half := Config.city_size() / 2.0 - 15.0
	return Vector3(_rng.randf_range(-half, half), 0.0, _rng.randf_range(-half, half))


func _make_loop_player(player_name: String, path: String, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.volume_db = volume_db
	add_child(player)
	var stream := AudioLoader.load_stream(path)
	if stream == null:
		push_warning("Umgebungsgeräusch nicht gefunden: %s" % path)
		return player
	player.stream = AudioLoader.looped(stream)
	player.play()
	return player


func _exit_tree() -> void:
	for player in [_city_player, _rain_player]:
		if player != null:
			player.stop()
			player.stream = null


## GELÄNDE: Nebelbank oder Schwade auf lift über dem Boden unter ihrer Mitte halten und dem Shader den Boden geben
## (ground_y: dort ist sie am dichtesten). Nur mit Gelände – ohne bleibt die feste Höhe von oben, und der Shader
## rechnet mit seinem Vorgabewert 0. Der Shader-Parameter wird nur bei merklicher Änderung neu gesetzt.
func _follow_ground(bank: FogBank, lift: float) -> void:
	if not Terrain.active:
		return
	var at := bank.volume.position
	var ground := Terrain.height_at(at.x, at.z)
	bank.volume.position.y = ground + lift
	if absf(ground - bank.ground) > 0.05:
		bank.ground = ground
		bank.material.set_shader_parameter("ground_y", ground)
