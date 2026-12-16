extends SceneTree
## hq_test.gd – kurzer Funktionslauf des EIGENEN HQ (player_hq.gd / player_hq_site.gd / hq_window.gd) im freien Spiel.
## Profil in einem EIGENEN Ordner (Profiles.root = user://hqtest/) – das echte Profil bleibt unberührt.
## Aufruf: python -I <scratchpad>/godot_run.py --timeout 600 -- [--headless] --path <projekt> --script res://tools/underground_tests/hq_test.gd
## HQ_SHOTS=<ordner> (nur im Fenster): Bilder vom Fenster, vom Dach und von der Patrouille.

const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerHq = preload("res://scripts/world/player_hq.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")

var _frames := 0
var _stage := 0
var _wait := 0
var _main
var _agent
var _house
var _shots := ""
var _snap := 0


func _initialize() -> void:
	Profiles.root = "user://hqtest"
	DirAccess.make_dir_recursive_absolute(Profiles.profile_dir())
	var id := Profiles.create("HQTEST")
	Profiles.set_active(id)
	var profile := Profiles.active()
	profile["credits"] = 200000
	Profiles.save(profile)
	print("HQT profile=", id, " credits=", Profiles.active().get("credits"))
	_shots = OS.get_environment("HQ_SHOTS")
	Engine.set_meta("sw2_session", {"mode": "free", "faction": "eurocorp"})
	change_scene_to_file("res://node_3d.tscn")


func _say(text: String) -> void:
	print("HQT ", text)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 20000:
		_say("TIMEOUT stage=%d" % _stage)
		quit()
		return true
	if _wait > 0:
		_wait -= 1
		return false
	_main = current_scene
	if _main == null or not bool(_main.get("_world_ready")):
		return false
	if _main.get("_intro") != null:
		return false
	match _stage:
		0:
			_agent = _main.squad.agents[0]
			_house = _pick_house()
			if _house == null:
				_say("FAIL no house")
				quit()
				return true
			_say("house %s floors=%d type=%s public=%s" % [CyberLabs.code_of(_house), _house.floor_count, str(_house.type_key), str(_house.public)])
			_stage = 1
		1:
			_put_inside()
			if PlayerHq.building_of(_agent) == _house:
				_say("agent inside after frame %d" % _frames)
				_main.player_hq.open_window(_agent)
				_stage = 2
		2:
			_put_inside()
			var owners := PlayerHq.owners_left(_house)
			if _frames % 200 == 0:
				var fl = _main.floor_life
				var done := 0
				for k: String in fl._done.keys():
					if int(k.split("_")[0]) == _house.body.get_instance_id():
						done += 1
				_say("dbg owners=%s queue=%d done=%d in=%s win=%s" % [str(owners), fl._queue.size(), done,
					str(PlayerHq.building_of(_agent) == _house), str(_main.player_hq.window.visible)])
			if int(owners.get("checking", 0)) == 0 and OS.get_environment("HQ_OWNERS") != "" and _stage == 2:
				# Eigentümer-Anzeige: einen töten, Fenster aufnehmen, dann die Rahmen in der Welt
				_say("owners %s rows=%d" % [str(owners), PlayerHq.owner_rows(_house).size()])
				for row: Dictionary in PlayerHq.owner_rows(_house):
					_say("  row %s %s %s" % [row["id"], row["where"], row["state"]])
				var first = PlayerHq.owner_rows(_house)[0]["person"]
				first.take_hit(Vector3.RIGHT, 200.0)
				_stage = 10
				_wait = 40
				return false
			if int(owners.get("checking", 0)) == 0:
				_say("owners %s" % str(owners))
				_say("problem before kill: %s" % PlayerHq.site_problem(_agent))
				var killed := 0
				for key: String in _main.floor_life._residents.keys():
					if int(key.split("_")[0]) != _house.body.get_instance_id():
						continue
					for person in _main.floor_life._residents[key]:
						if is_instance_valid(person) and not person.is_dead:
							person.take_hit(Vector3.RIGHT, 200.0)
							killed += 1
				_say("killed %d" % killed)
				_stage = 3
				_wait = 10
		3:
			_put_inside()
			_say("problem after kill: '%s'" % PlayerHq.site_problem(_agent))
			_say("establish: '%s'" % PlayerHq.establish(_agent))
			_say("record %s radar=%s" % [str(PlayerHq.record()), str(_main.player_hq._radar)])
			for name: String in PlayerHq.UPGRADES:
				_say("upgrade %s: '%s'" % [name, PlayerHq.upgrade(_agent, name)])
			_say("agent out: '%s'" % PlayerHq.buy_agent(_agent, PlayerHq.SIDE_OUT))
			_say("agent in: '%s'" % PlayerHq.buy_agent(_agent, PlayerHq.SIDE_IN))
			_say("replicable %s" % str(PlayerHq.replicable(_agent)))
			_say("replicate uzi: '%s'" % PlayerHq.replicate(_agent, "uzi"))
			_say("credits now %d" % CyberLabs.credits())
			_say("saved %s" % str(Profiles.hq_record(Profiles.active(), PlayerHq.map_key())))
			_stage = 4
			_wait = 240
		4:
			_put_inside()
			_say("guards %s hq_guard_count=%d supply='%s'" % [str(_main.player_hq.guard_counts()),
				int(_main.npc_combat.hq_guard_count), PlayerHq.supply_problem()])
			for g in _main.player_hq._guards:
				if g.person != null and is_instance_valid(g.person):
					_say("  %s at %s weapon=%s side=%s" % [g.kind, str(g.person.global_position.snapped(Vector3.ONE * 0.1)),
						g.person.weapon_name, str(_main.combat.is_squad_side(g.person))])
			_say("loadout %s spares=%d" % [str(_agent.loadout), _agent.spares.size()])
			if _shots != "":
				_shot("window")
				_main.player_hq.window.call("close")
			# Eindringling: ein Zivilist im Erdgeschoss
			var spot: Vector3 = _main.player_hq._inner_points()[0]
			var intruder = _main.crowd.spawn_unit("civilian", spot, "", 40.0)
			_main.interiors.watch_resident(intruder, _house, 0)
			_stage = 5
			_wait = 60
		5:
			_say("alarm reported=%d" % _main.player_hq._reported.size())
			_main.player_hq._radar.kill()
			_stage = 6
			_wait = 30
		6:
			_put_inside()
			_say("after radar kill: supply='%s' upgrade='%s' agent='%s'" % [PlayerHq.supply_problem(),
				PlayerHq.upgrade_problem(_agent, "access"), PlayerHq.agent_problem(_agent, PlayerHq.SIDE_OUT)])
			_say("repair: '%s' supply now='%s'" % [PlayerHq.repair_radar(_agent), PlayerHq.supply_problem()])
			_say("saved %s" % str(Profiles.hq_record(Profiles.active(), PlayerHq.map_key())))
			if _shots != "":
				_stage = 7
				_snap = 0
				_wait = 30
			else:
				_say("DONE")
				quit()
		7:
			_shots_world()
		10:
			_put_inside()
			_shot("owners_window")
			_main.player_hq.window.call("close")
			var cam = _main.camera_rig
			cam.set_process(false)
			var c: Vector3 = _house.body.global_position
			cam.position = Vector3(c.x, c.y - _house.size.y / 2.0 + 9.0, c.z)
			cam.distance = 34.0
			cam._update_offset()
			_stage = 11
			_wait = 90
		11:
			_say("marked=%s" % str(PlayerHq.marked_house() == _house))
			_shot("owner_marks")
			_say("DONE")
			quit()
	return false


func _pick_house():
	var best = null
	var best_d := INF
	var at: Vector3 = _agent.global_position
	var want := OS.get_environment("HQ_TYPE")   # z. B. "pfandhaus", "public": Läden einnehmen (Nutzer: „jedes Gebäude“)
	for e in _main.interiors.entries:
		if not is_instance_valid(e.body) or PlayerHq.building_problem(e) != "":
			continue
		if want == "public" and not e.public:
			continue
		if want != "" and want != "public" and str(e.type_key) != want:
			continue
		if want == "" and (e.floor_count < 3 or e.floor_count > 6):
			continue
		var d := Vector2(e.body.global_position.x - at.x, e.body.global_position.z - at.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best


func _put_inside() -> void:
	var c: Vector3 = _house.body.global_position
	var inside := Vector3(c.x, c.y - _house.size.y / 2.0 + 0.2, c.z)
	if PlayerHq.building_of(_agent) != _house and _agent.global_position.distance_to(inside) > 1.0:
		_agent.global_position = inside
		_agent.velocity = Vector3.ZERO


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join("hq_%s.png" % name))
	_say("shot %s" % name)


## Bilder: Dach von schräg oben, dann die Straßenseite mit der Patrouille
func _shots_world() -> void:
	var cam = _main.camera_rig
	var center: Vector3 = _house.body.global_position
	var top: float = center.y + _house.size.y / 2.0
	cam.set_process(false)
	_snap += 1
	if _snap == 1:
		cam.position = Vector3(center.x, top, center.z)
		cam.distance = 30.0
		cam._update_offset()
	elif _snap == 90:
		_shot("roof")
		cam.position = Vector3(center.x, 0.0, center.z)
		cam.distance = 40.0
		cam._update_offset()
	elif _snap == 180:
		_shot("street")
		_say("DONE")
		quit()
