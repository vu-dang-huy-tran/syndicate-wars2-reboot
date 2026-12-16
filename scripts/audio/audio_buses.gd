extends RefCounted
## audio_buses.gd – LAUTSTÄRKE AUS DEN EINSTELLUNGEN (Menü-Prüfung 2026-11-16: „Kein Ton in den Einstellungen“ – bis dahin
## waren alle Pegel Konstanten in config.gd). Vier Regler 0–100 % im Reiter AUDIO der Seite SETTINGS: MASTER, MUSIC, EFFECTS,
## VOICE. Gespeichert wie die Grafik (graphics_settings.gd, Gruppe AUDIO, eigene Schlüssel in derselben Datei).
##
## BUSSE ZUR LAUFZEIT: Das Projekt hat kein Bus-Layout (project.godot bleibt unberührt). ensure() legt "Music", "SFX" und
## "Voice" an (alle → Master); mission_audio legte "Voice" schon fürs Ducken an – derselbe Name, es entsteht kein zweiter.
## Die Abspieler holen sich ihren Bus an EINER Stelle je Skript über bus(): music_player (Playlist + Missionsstücke) →
## Music; sound_effects, ambient_sounds, holo_sounds, mission_audio (Einmal-Geräusche) → SFX; mission_audio.voice
## (Zwischensequenz, Funkspruch) → Voice. Der erste Aufruf wendet die gespeicherten Werte an – im Menü (HoloSounds) wie im
## Spiel (MusicPlayer), ohne dass main_menu oder main dafür etwas tun müssen.
##
## WER WAS BESITZT (zwei Stellen rechneten schon auf Master):
##   * Master-LAUTSTÄRKE gehört dem Überblendvorhang (transition_curtain merkt sich _bus_base_db und stellt sie zurück) –
##     MASTER läuft deshalb über einen eigenen Verstärker "UserVolume" auf Master (nur solange < 100 %, bei 0 % stumm).
##   * Master-Effekt "MissionDuck" + Voice-Lautstärke gehören dem Ducken (mission_audio): Die Voice-Lautstärke ist hier
##     Reglerwert + Ausgleich, den mission_audio über set_offset() meldet (statt sie selbst absolut zu setzen).
##   Music/SFX-Lautstärke gehört allein diesem Skript.
## Regel 100 % = bisheriger Klang: 0 dB, kein Effekt, nicht stumm. (Nicht im strengen Sinn bitgleich: Die Spieler werden jetzt
## auf eigenen Bussen summiert und dann an Master geschickt – das ändert nur die Reihenfolge der Additionen.)
##
## KURVE: Regler in Prozent, Pegel = linear_to_db((Prozent/100)^CURVE) – 50 % ≈ −12 dB. Linear (−6 dB bei 50 %) täte sich
## über den halben Weg kaum etwas, wie bei den meisten Lautstärkereglern.
##
## NICHT ERFASST (eigene Spieler in fremden Skripten, laufen auf Master – dort wirkt nur MASTER): Fahrzeuge, Drohnen,
## Spinnen, Wetter (Regen, Donner), Landungsschiff, Werbetafeln, Waffenansage/Ziehen im Inventar (weapon_picker), Scan-Ton
## (target_info), Verbindungsschirm, Briefing-Stimme, Startsequenz, Zwischensequenz-Marken. Wer dort bus = AudioBuses.bus(…)
## setzt, hängt sie an den passenden Regler.
##
## ÖFFENTLICH (statisch)
##   MASTER, MUSIC, SFX, VOICE, KEYS {Bus -> Einstellungsschlüssel}
##   bus(name) -> String         Bus anlegen (falls nötig), gespeicherte Pegel anwenden, Namen zurückgeben
##   ensure() / apply()           alle Busse anlegen / alle Pegel aus den Einstellungen neu setzen (nach Regler, RESET)
##   level(name) -> float         Reglerwert 0..1 / user_db(name) -> float  Pegel in dB (ohne Ausgleich)
##   set_offset(name, db)         zusätzlicher Pegel eines anderen Besitzers (Voice: Ausgleich des Duckens)

const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")

const MASTER := "Master"
const MUSIC := "Music"
const SFX := "SFX"
const VOICE := "Voice"
const BUSES: Array[String] = [MUSIC, SFX, VOICE]
const KEYS := {"Master": "volume_master", "Music": "volume_music", "SFX": "volume_effects", "Voice": "volume_voice"}
const MASTER_FX := "UserVolume"
const CURVE := 2.0
const FLOOR_DB := -80.0

static var _applied := false
static var _offsets := {}          # Bus -> dB, die ein anderer Besitzer dazurechnet (Voice: mission_audio)


static func bus(name: String) -> String:
	ensure()
	return name


static func ensure() -> void:
	var made := false
	for name: String in BUSES:
		if AudioServer.get_bus_index(name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, name)
			AudioServer.set_bus_send(idx, MASTER)
			made = true
	if made or not _applied:
		_applied = true
		apply()


static func apply() -> void:
	for name: String in BUSES:
		_apply_bus(name)
	_apply_master()


static func level(name: String) -> float:
	var value: Variant = GraphicsSettings.get_value(str(KEYS.get(name, "")))
	if not (value is int or value is float):
		return 1.0
	return clampf(float(value) / 100.0, 0.0, 1.0)


static func user_db(name: String) -> float:
	var amount := level(name)
	if amount >= 0.9999:
		return 0.0
	if amount <= 0.0:
		return FLOOR_DB
	return maxf(linear_to_db(pow(amount, CURVE)), FLOOR_DB)


static func set_offset(name: String, db: float) -> void:
	_offsets[name] = db
	_apply_bus(name)


static func _apply_bus(name: String) -> void:
	var idx := AudioServer.get_bus_index(name)
	if idx < 0:
		return
	var silent := level(name) <= 0.0
	AudioServer.set_bus_volume_db(idx, (0.0 if silent else user_db(name)) + float(_offsets.get(name, 0.0)))
	if AudioServer.is_bus_mute(idx) != silent:
		AudioServer.set_bus_mute(idx, silent)


## MASTER über den eigenen Verstärker (siehe Kopf: die Master-Lautstärke gehört dem Vorhang). Bei 100 % wird er entfernt.
static func _apply_master() -> void:
	var amount := level(MASTER)
	var silent := amount <= 0.0
	if AudioServer.is_bus_mute(0) != silent:
		AudioServer.set_bus_mute(0, silent)
	var index := _master_fx_index()
	if amount >= 0.9999 or silent:
		if index >= 0:
			AudioServer.remove_bus_effect(0, index)
		return
	var fx: AudioEffectAmplify = null
	if index >= 0:
		fx = AudioServer.get_bus_effect(0, index) as AudioEffectAmplify
	else:
		fx = AudioEffectAmplify.new()
		fx.resource_name = MASTER_FX
		AudioServer.add_bus_effect(0, fx, 0)
	fx.volume_db = user_db(MASTER)


static func _master_fx_index() -> int:
	for i in AudioServer.get_bus_effect_count(0):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectAmplify and fx.resource_name == MASTER_FX:
			return i
	return -1
