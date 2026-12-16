extends SceneTree
## jobs_test.gd – kurzer Lauf der Zufallsaufträge (mission/free_jobs.gd + ui/job_board.gd) im freien Spiel. Profil in user://hqtest
## (das echte bleibt unberührt). Baut jede Art einmal, füllt die Angebote, nimmt an, erfüllt zwei, bricht einen ab (Strafe) und prüft
## das Guthaben. JOBS_SHOTS=<ordner>: Bilder (nur im Fenster) – Auftragstafel und Marken in der Welt.

const Profiles = preload("res://scripts/mission/profiles.gd")
const PowerGrid = preload("res://scripts/world/power_grid.gd")

var _frames := 0
var _stage := 0
var _wait := 0
var _main
var _jobs
var _shots := ""
var _before := 0


func _initialize() -> void:
	Profiles.root = "user://hqtest"
	DirAccess.make_dir_recursive_absolute(Profiles.profile_dir())
	var id := Profiles.create("JOBTEST")
	Profiles.set_active(id)
	var profile := Profiles.active()
	profile["credits"] = 10000
	Profiles.save(profile)
	_shots = OS.get_environment("JOBS_SHOTS")
	Engine.set_meta("sw2_session", {"mode": "free", "faction": "eurocorp"})
	change_scene_to_file("res://node_3d.tscn")


func _say(text: String) -> void:
	print("JOBT ", text)


func _credits() -> int:
	return int(Profiles.active().get("credits", 0))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 30000:
		_say("TIMEOUT stage=%d" % _stage)
		quit()
		return true
	if _wait > 0:
		_wait -= 1
		return false
	_main = current_scene
	if _main == null or not bool(_main.get("_world_ready")) or _main.get("_intro") != null:
		return false
	_jobs = _main.get("free_jobs")
	if _jobs == null:
		_say("FAIL no free_jobs")
		quit()
		return true
	match _stage:
		0:
			if _jobs._jobs.size() >= 1:
				_say("first offer after %.1f s: %s accepted=%s" % [_jobs._clock, _jobs._jobs[0].text, str(_jobs._jobs[0].accepted)])
				_stage = 1
		1:
			while _jobs._jobs.size() < 3:
				var j = _jobs._new_job()
				if j == null:
					break
				_jobs._jobs.append(j)
			for j in _jobs._jobs:
				_say("offer %s '%s' pay=%d fail=%d time=%.0f dist=%.0f" % [j.kind, j.text, j.reward, j.penalty, j.limit, j.distance])
			_jobs.board.open()
			_stage = 2
			_wait = 30
		2:
			if _shots != "":
				_shot("job_board")
			for j in _jobs._jobs.duplicate():
				_say("accept %s: '%s'" % [j.kind, _jobs.accept(j)])
			_jobs.board.close()
			_before = _credits()
			_stage = 3
			_wait = 150
		3:
			if _shots != "":
				_shot("job_marks")
			# erste zwei erfüllen, den dritten abbrechen
			var agent = _main.squad.agents[0]
			var list: Array = _jobs._jobs.duplicate()
			for i in list.size():
				var j = list[i]
				if i == 2:
					_say("abandon %s" % j.kind)
					_jobs.abandon(j)
					continue
				match j.kind:
					"assassinate":
						j.target.take_hit(Vector3.RIGHT, 500.0)
					"kidnap":
						j.target.persuade(agent)
						j.target.global_position = j.drop + Vector3.UP * 0.3
					"steal":
						agent.add_cargo("secure_case", j.tag)
						agent.global_position = j.drop + Vector3.UP * 0.3
					"sabotage":
						_main.combat.destruction.props.damage(j.prop, 9999.0, j.prop.position, Vector3.RIGHT, true)
					"blackout":
						PowerGrid.switch_off(j.record, agent)
					"hack":
						_main.faction_squads.radar_of(j.faction).hack(agent)
					"demolish":
						_main.combat.destruction.call("destroy_building", j.house.body) if _main.combat.destruction.has_method("destroy_building") else null
					"cull":
						j.count = j.need
			_stage = 4
			_wait = 120
		4:
			_say("credits %d -> %d, jobs left %d" % [_before, _credits(), _jobs._jobs.size()])
			for j in _jobs._jobs:
				_say("still %s accepted=%s %s" % [j.kind, str(j.accepted), j.text])
			_say("DONE")
			quit()
	return false


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join("%s.png" % name))
	_say("shot %s" % name)
