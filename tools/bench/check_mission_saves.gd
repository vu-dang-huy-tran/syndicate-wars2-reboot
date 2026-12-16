extends SceneTree
## godot --headless --path . --script res://tools/bench/check_mission_saves.gd
## Nur eigene Testdateien im temporären Verzeichnis. Ein blockierter Schreibpfad ist beabsichtigt.
const Data = preload("res://scripts/mission/mission_data.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Voice = preload("res://scripts/ui/match_voice.gd")

var failed := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed += 1


func _initialize() -> void:
	var folder := OS.get_environment("TEMP")
	if folder.is_empty():
		folder = OS.get_user_data_dir()
	folder = folder.path_join("sw_save_check_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	var path := folder.path_join("test.json")
	var data := Data.new_mission()
	data["title"] = "First"
	_check(Data.save_file(data, path) == OK, "Erstes Speichern")
	_check(Data.list_info(path).get("title") == "First", "Erste Kartenliste")
	data["title"] = "Second"
	_check(Data.save_file(data, path) == OK, "Ersetzen")
	_check(Data.list_info(path).get("title") == "Second", "Aktualisierte Kartenliste")
	_check(Data.load_file(path + ".bak").get("title") == "First", "Vorheriger Stand")
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "Schreibpfad blockieren")
	data["title"] = "Third"
	_check(Data.save_file(data, path) != OK, "Schreibfehler melden")
	_check(Data.load_file(path).get("title") == "Second", "Original erhalten")
	var profile := Profiles.new_profile("probe", "Probe")
	var before := profile.duplicate(true)
	var outcome := {"key": "last", "won": true, "payout": 150}
	Profiles.root = folder
	var file := Profiles.file_path("probe")
	_check(DirAccess.make_dir_absolute(Profiles.profile_dir()) == OK, "Profilordner")
	_check(DirAccess.make_dir_absolute(file + Profiles.TMP) == OK, "Profil blockieren")
	_check(not Profiles.record_result(profile, outcome), "Buchung ablehnen")
	_check(profile == before, "Profil unverändert")
	DirAccess.remove_absolute(file + Profiles.TMP)
	_check(Profiles.record_result(profile, outcome), "Buchung speichern")
	_check(Profiles.load_profile("probe").get("credits") == int(before["credits"]) + 150, "Einmalige Auszahlung")
	var chain := [{"key": "first"}, {"key": "last"}]
	_check(not Profiles.campaign_progress(profile, "test", chain)["complete"], "Kampagne mit Lücke")
	var voice := Voice.new()
	voice._my_team = 3
	var over := {"ffa": true, "winner_team": 0, "places": {"3": 3}, "sides": 3}
	_check(voice._end_key(over) == "defeat", "Letzter Platz bei geteiltem ersten Platz")
	over["places"]["3"] = 1
	_check(voice._end_key(over) == "draw", "Geteilter erster Platz")
	voice.free()
	for item: String in [file, Profiles.profile_dir(), path + ".tmp", path + ".bak", path, folder]:
		DirAccess.remove_absolute(item)
	print("SAVE_CHECK failures=", failed)
	quit(1 if failed else 0)
