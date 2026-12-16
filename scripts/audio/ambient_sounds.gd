extends Node
## ambient_sounds.gd – GERÄUSCHE DER STADT AN ORTEN (Nutzer 2026-10-28: „die Stadt insgesamt ist mir nicht lebendig genug“).
##   ORTE     add_emitter(key, path, pos, db, near, far): eine Schleife (Feuerfass, Kofferradio, Bassbeat hinter einer Clubwand),
##            die man hört, wenn der Kamera-Pivot (Bodenpunkt unter der Kamera – die Kamera selbst hängt 40–70 m hoch) näher als far
##            ist; ab near volle Lautstärke db. Nur die VOICES lautesten klingen, jede auf eigenem AudioStreamPlayer; wer
##            weiterklingt, behält seinen Spieler (kein Neustart der Schleife). Lautstärke gleitet (FADE dB/s).
##   BARS     alle BAR_EVERY s die Bar- und Club-Fronten (LifePois "bar_front") um den Pivot als Orte mit Bassbeat.
##   SIRENEN  entfernt (Nutzer 28.10.: „siren_far.wav ganz weg“).
##   WERBUNG  alle AD_EVERY s ein Werbespot (audio/ambience/ads/*.wav: Jingle + Sprecher, Lautsprecherklang) aus dem Lautsprecher
##            an einer Kreuzung nahe dem Pivot (Nutzer 2026-10-28: „gibt auch Audio-Werbespots an manchen Ecken“); laut, solange
##            der Pivot nah ist, leiser beim Wegschwenken. Nie zweimal derselbe hintereinander.
## Zufall: eigener Würfel (Lebens-Saat, Salz SALT).

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")
const Config = preload("res://scripts/config.gd")
const LIFE_SEED_PATH := "res://scripts/world/life_seed.gd"
const LIFE_POIS_PATH := "res://scripts/world/life_pois.gd"

const SALT := 8137
const VOICES := 4
const TICK := 0.2
const FADE := 30.0
const SILENT_DB := -60.0
const CLUB := "res://audio/ambience/club_distant.wav"   # Aufnahme „distant dance club“ (freesound 586173, devern) – vom Nutzer
const CLUB_DB := -9.0
const CLUB_NEAR := 5.0
const CLUB_FAR := 30.0
const BAR_EVERY := 3.0
const BAR_RANGE := 60.0
const ADS_DIR := "res://audio/ambience/ads/"
const AD_EVERY := Vector2(30.0, 70.0)
const AD_DB := -5.0
const AD_NEAR := 10.0
const AD_FAR := 60.0
const AD_RANGE := 45.0
const FREEFORM_RUNTIME_PATH := "res://scripts/world/freeform/freeform_runtime.gd"

class Emitter:
	var key := ""
	var path := ""
	var pos := Vector3.ZERO
	var db := 0.0
	var near := 5.0
	var far := 30.0
	var player: AudioStreamPlayer = null

var _main: Node = null
var _emitters := {}                 # key -> Emitter
var _free: Array[AudioStreamPlayer] = []
var _streams := {}                  # path -> AudioStream (geschleift)
var _ad: AudioStreamPlayer = null
var _ads: Array[String] = []
var _ad_streams := {}               # Pfad -> AudioStream, in setup vorgeladen (Ruckler 2026-11-15)
var _ad_at := 0.0
var _ad_pos := Vector3.INF
var _ad_last := -1
var _rng := RandomNumberGenerator.new()
var _acc := 0.0
var _bar_acc := BAR_EVERY
var _clock := 0.0


func _init() -> void:
	name = "AmbientSounds"


func setup(main: Node) -> void:
	_main = main
	_rng.seed = _seed()
	# Regler EFFECTS (Menü-Prüfung 2026-11-16): Orte, Bars und Werbespots auf "SFX"
	child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer:
			(node as AudioStreamPlayer).bus = AudioBuses.bus(AudioBuses.SFX))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "Ambient_%d" % i
		p.volume_db = SILENT_DB
		add_child(p)
		_free.append(p)
	_ad = AudioStreamPlayer.new()
	_ad.name = "StreetAd"
	add_child(_ad)
	_ads = _list_ads()
	# RUCKLER 2026-11-15: Spots und Bassbeat schon hier laden – setup läuft hinter dem Ladeschirm. Vorher lud _update_ad die Datei
	# in dem Bild, in dem der Spot begann (gemessen 1,5 ms je Start, ~300 KB je Datei), und zwar jedes Mal neu: Mit dem nächsten
	# Spot gab der Spieler den vorigen Stream frei. Der Bassbeat (1 MB) kam beim ersten Club in Hörweite dazu (_grab).
	# Zusammen rund 3,6 MB, die jetzt für die Dauer der Mission im Speicher bleiben.
	for path: String in _ads:
		var spot := AudioLoader.load_stream(path)
		if spot != null:
			_ad_streams[path] = spot
	_stream_for(CLUB)
	print("Werbespots: %d" % _ads.size())
	_ad_at = _rng.randf_range(8.0, 20.0)


func add_emitter(key: String, path: String, pos: Vector3, db: float, near: float, far: float) -> void:
	var e: Emitter = _emitters.get(key)
	if e == null:
		e = Emitter.new()
		e.key = key
		_emitters[key] = e
	e.path = path
	e.pos = pos
	e.db = db
	e.near = near
	e.far = far
	# Ruckler 2026-11-15: Wer seinen Ort schon beim Stadtbau anmeldet (vor dem ersten _process, also hinter dem Ladeschirm –
	# Straßenszenen: Feuerfass 1,2 MB, Kofferradio), bekommt die Schleife sofort geladen. Später angemeldete lädt _grab wie
	# bisher in dem Bild, in dem der Ort zum ersten Mal zu hören ist.
	if _clock == 0.0:
		_stream_for(path)


func remove_emitter(key: String) -> void:
	var e: Emitter = _emitters.get(key)
	if e == null:
		return
	_release(e)
	_emitters.erase(key)


func _process(delta: float) -> void:
	if _main == null:
		return
	_clock += delta
	var pivot := _pivot()
	_update_ad(pivot)
	_bar_acc += delta
	if _bar_acc >= BAR_EVERY and pivot.is_finite():
		_bar_acc = 0.0
		_scan_bars(pivot)
	_acc += delta
	if _acc < TICK:
		_fade(delta)
		return
	_acc = 0.0
	if not pivot.is_finite():
		return
	# Lauteste zuerst: wer klingt, behält seinen Spieler
	var ranked: Array = []
	for e: Emitter in _emitters.values():
		var loud := _loudness(e, pivot)
		if loud > 0.0:
			ranked.append([loud, e])
		elif e.player != null:
			_release(e)
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for i in ranked.size():
		var e: Emitter = ranked[i][1]
		if i >= VOICES:
			if e.player != null:
				_release(e)
			continue
		if e.player == null:
			_grab(e)
		if e.player != null:
			e.player.set_meta("target_db", e.db + linear_to_db(maxf(float(ranked[i][0]), 0.001)))
	_fade(delta)


func _loudness(e: Emitter, pivot: Vector3) -> float:
	var d := Vector2(e.pos.x - pivot.x, e.pos.z - pivot.z).length()
	if d >= e.far:
		return 0.0
	return clampf(1.0 - (d - e.near) / maxf(e.far - e.near, 0.1), 0.0, 1.0)


func _grab(e: Emitter) -> void:
	if _free.is_empty():
		return
	var stream := _stream_for(e.path)
	if stream == null:
		return
	var p: AudioStreamPlayer = _free.pop_back()
	p.stream = stream
	p.volume_db = SILENT_DB
	p.set_meta("target_db", SILENT_DB)
	p.play(_rng.randf() * maxf(stream.get_length() - 0.1, 0.0))
	e.player = p


## Schleife zu einem Pfad: einmal geladen und geschleift (AudioLoader.looped), danach aus _streams. null = Datei fehlt.
func _stream_for(path: String) -> AudioStream:
	var stream: AudioStream = _streams.get(path)
	if stream == null:
		var raw := AudioLoader.load_stream(path)
		if raw == null:
			return null
		stream = AudioLoader.looped(raw)
		_streams[path] = stream
	return stream


func _release(e: Emitter) -> void:
	if e.player == null:
		return
	e.player.set_meta("target_db", SILENT_DB)
	e.player.set_meta("releasing", true)
	e.player = null


## Lautstärken gleiten; ausgeblendete Spieler kommen zurück in den Vorrat.
func _fade(delta: float) -> void:
	for c: Node in get_children():
		var p := c as AudioStreamPlayer
		if p == null or not p.playing:
			continue
		var goal := float(p.get_meta("target_db", SILENT_DB))
		p.volume_db = move_toward(p.volume_db, goal, FADE * delta)
		if p.has_meta("releasing") and p.volume_db <= SILENT_DB + 0.5:
			p.stop()
			p.remove_meta("releasing")
			if not _free.has(p):
				_free.append(p)


func _update_ad(pivot: Vector3) -> void:
	if _ads.is_empty() or not pivot.is_finite():
		return
	if _ad.playing:
		var d := Vector2(_ad_pos.x - pivot.x, _ad_pos.z - pivot.z).length()
		var loud := clampf(1.0 - (d - AD_NEAR) / (AD_FAR - AD_NEAR), 0.0, 1.0)
		_ad.volume_db = move_toward(_ad.volume_db, AD_DB + linear_to_db(maxf(loud, 0.001)), FADE * get_process_delta_time())
		return
	if _clock < _ad_at:
		return
	_ad_at = _clock + _rng.randf_range(AD_EVERY.x, AD_EVERY.y)
	var corner := _corner_near(pivot)
	if not corner.is_finite():
		return
	var pick := _rng.randi_range(0, _ads.size() - 1)
	if pick == _ad_last and _ads.size() > 1:
		pick = (pick + 1) % _ads.size()
	_ad_last = pick
	var stream: AudioStream = _ad_streams.get(_ads[pick])
	if stream == null:
		stream = AudioLoader.load_stream(_ads[pick])   # nicht vorgeladen (setup fand die Datei nicht): wie bisher beim Start
	if stream == null:
		return
	_ad_pos = corner
	_ad.stream = stream
	var d0 := Vector2(corner.x - pivot.x, corner.z - pivot.z).length()
	_ad.volume_db = AD_DB + linear_to_db(maxf(clampf(1.0 - (d0 - AD_NEAR) / (AD_FAR - AD_NEAR), 0.0, 1.0), 0.001))
	_ad.play()
	print("Werbespot %s an Kreuzung (%.0f, %.0f)" % [_ads[pick].get_file(), corner.x, corner.z])


## Kreuzung nahe dem Pivot: freie Karte = Kreuzungen der gezeichneten Straßen, sonst die nächste Rasterkreuzung.
func _corner_near(pivot: Vector3) -> Vector3:
	if ResourceLoader.exists(FREEFORM_RUNTIME_PATH):
		var rt: Variant = load(FREEFORM_RUNTIME_PATH)
		var geo: Variant = (rt as Script).call("road_geometry") if rt is Script else null
		if geo is Object and geo != null:
			var junctions: Variant = (geo as Object).get("junctions")
			var found: Array = []
			if junctions is Dictionary:
				for j: Variant in (junctions as Dictionary).values():
					var pos: Variant = (j as Dictionary).get("pos") if j is Dictionary else null
					if pos is Vector2 and (pos as Vector2).distance_to(Vector2(pivot.x, pivot.z)) < AD_RANGE:
						found.append(pos)
			if found.is_empty():
				return Vector3.INF
			var p: Vector2 = found[_rng.randi_range(0, found.size() - 1)]
			return Vector3(p.x, pivot.y, p.y)
	var s := Config.BLOCK_SPACING
	return Vector3((floorf(pivot.x / s) + 0.5) * s, pivot.y, (floorf(pivot.z / s) + 0.5) * s)


func _list_ads() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(ADS_DIR)
	if dir == null:
		return out
	for f: String in dir.get_files():
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.get_extension().to_lower() in ["wav", "ogg", "mp3"] and not out.has(ADS_DIR + name):
			out.append(ADS_DIR + name)
	out.sort()
	return out


func _scan_bars(pivot: Vector3) -> void:
	if not ResourceLoader.exists(LIFE_POIS_PATH):
		return
	var pois_script: Variant = load(LIFE_POIS_PATH)
	if not (pois_script is Script):
		return
	var found: Variant = (pois_script as Script).call("query", "bar_front", pivot, BAR_RANGE, 6)
	if not (found is Array):
		return
	for poi: Variant in found:
		if not (poi is Dictionary):
			continue
		var pos: Variant = (poi as Dictionary).get("pos")
		if not (pos is Vector3) or not (pos as Vector3).is_finite():
			continue
		var at := pos as Vector3
		add_emitter("bar:%d:%d" % [roundi(at.x), roundi(at.z)], CLUB, at, CLUB_DB, CLUB_NEAR, CLUB_FAR)


func _pivot() -> Vector3:
	var rig: Variant = _main.get("camera_rig")
	if rig is Node3D and is_instance_valid(rig):
		return (rig as Node3D).global_position
	return Vector3.INF


static func _seed() -> int:
	if ResourceLoader.exists(LIFE_SEED_PATH):
		var script: Variant = load(LIFE_SEED_PATH)
		if script is Script:
			for info: Dictionary in (script as Script).get_script_method_list():
				if str(info.get("name", "")) == "mix":
					return int((script as Script).call("mix", ["ambient_sounds", SALT]))
	return hash([Config.CITY_SEED, SALT])
