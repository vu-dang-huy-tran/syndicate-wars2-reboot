extends SceneTree
## Stichproben an geladenen Missionswelten. Überspringt Menü und Intro, keine Profilbuchungen.
const Profiles = preload("res://scripts/mission/profiles.gd")
const Data = preload("res://scripts/mission/mission_data.gd")

class World extends "res://main.gd":
	func _ready() -> void:
		Session.reset()
		LifeSeed.reset()
		_set_local_player(1)

	func load_test(path: String) -> void:
		_load_mission(path,true)
		await _build_world()
		while not mission_runner.prepared:
			await get_tree().physics_frame

var failures := 0

func expect(ok: bool, label: String) -> void:
	if not ok:
		push_error("REGRESSION " + label)
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(300.0).timeout.connect(quit.bind(1))
	Profiles.root = OS.get_environment("TEMP").path_join("sw_scenario_%s" % OS.get_process_id())
	var files := {}
	for item in Data.list_missions():
		files[item.key.left(4)] = item.path
	var subset := OS.get_environment("SW_LIVE_ONLY")
	if subset == "":
		subset = "ec02,ec12,ec18,ec06,ec05,ec14,ec11,ch14,ch13,ch17,ch20,ec19,ch19"
	for key in subset.split(","):
		print("LIVE LOAD ",key)
		var game := World.new()
		root.add_child(game)
		current_scene = game
		await game.load_test(files[key])
		var r = game.mission_runner
		print("LIVE READY ",key," ",r.goals.size()," ",r.units.size())
		if key == "ec06" and OS.get_environment("SW_ROUTE") == "1":
			var courier = r.units["9E1D"]
			var origin = courier.person.global_position
			r.started = true
			r.orders.begin()
			for i in 2:
				r.goals[i].done = true
			r.current_goal = 2
			r._evaluate()
			for frame in 4800:
				if r.current_goal > 2 or r.ended:
					break
				if frame % 600 == 0:
					print("LIVE TRACK ",r.clock," ",courier.person.global_position," step1=",r.orders.step_done(courier.id,"A",1))
				await physics_frame
			expect(r.current_goal == 3 and r.flags.has("confirmed") and not r.flags.has("manual"),"EC06 route")
			print("LIVE ROUTE ",key," initial=",origin," final=",courier.person.global_position," in_zone=",r._who_in_zone(courier.id,"21F4")," goal=",r.current_goal+1," flags=",r.flags," clock=",r.clock)
			current_scene = null
			game.queue_free()
			await process_frame
			await physics_frame
			continue
		match key:
			"ec02","ec12":
				r._evaluate()
				var kind := "reach" if key == "ec02" else "extract"
				var marks = r._markers.filter(func(m): return m.kind == kind)
				expect(marks.size() == 3, key+" initial markers")
				if marks.size() == 3:
					var at = r.objects.foot_of(marks[0].object) if key == "ec02" else Data.v3(r.zones[marks[0].zone_id].pos)
					game.squad.agents[0].global_position = at + Vector3.UP*0.1
					r._evaluate()
					r._evaluate()
					expect(r._markers.filter(func(m): return m.kind == kind).size() == 2, key+" remaining markers")
					expect(r.objective_lines()[0].text.begins_with("1/3"), key+" progress")
					var ids = r._guide_rules.duplicate()
					r.started = true
					r._net_apply_obj({"guides":[], "progress":[0,3]})
					expect(r._markers.is_empty(),key+" clear remote markers")
					r._net_apply_obj({"guides":ids, "progress":[1,3]})
					expect(r._markers.size() == 2 and r.objective_lines()[0].text.begins_with("1/3"),key+" restore remote markers")
					r.started = false
					print("LIVE GUIDES ",key," ",ids," ",r.objective_lines()[0].text)
			"ec18","ec06":
				var uid := "6B2F" if key == "ec18" else "9E1D"
				if key == "ec18":
					for a in game.squad.agents:
						a.set_loadout(["uzi"])
					r._supply_campaign_gear()
					expect(game.squad.agents.any(func(a): return a.carries("persuadertron_2")), "EC18 loan")
				r._kill_unit(uid)
				if key == "ec06":
					for i in 2:
						r.goals[i].done = true
					r.current_goal = 2
				r._evaluate()
				if key == "ec06":
					r._evaluate()
					expect(r.flags.has("manual") and not r.ended, "EC06 manual")
					expect(r._markers.size() == 1 and r._markers[0].kind == "extract","EC06 manual marker")
					game.squad.agents[0].global_position = Data.v3(r.zones["21F4"].pos)
					r._evaluate()
					r._evaluate()
					expect(r.current_goal == 3, "EC06 retry after courier loss")
				else:
					expect(r.ended and not r.won, "EC18 early loss")
				print("LIVE LOSS ",key," dead=",r._check({"if":"dead","unit":uid})," ended=",r.ended," goal=",r.current_goal+1," active_orders=",r.orders != null and r.orders._can_order(r.units[uid]))
			"ec05":
				r.items["218D"].taken = true
				r._evaluate()
				expect(r._markers.filter(func(m): return m.has("escort")).size() == 3, "EC05 three escorts")
				r.units["3B07"].person.global_position = Data.v3(r.zones["219E"].pos)
				r._evaluate()
				r._evaluate()
				expect(r.objective_lines()[1].text.begins_with("1/2"), "EC05 HUD")
				r.units["3B08"].person.global_position = Data.v3(r.zones["219E"].pos)
				r._evaluate()
				r._evaluate()
				expect(r.current_goal == 2 and r.counters.get("rescued") == 2,"EC05 direct rescue")
				expect(r._markers.filter(func(m): return m.kind == "reach").size() == 2,"EC05 both consoles")
				game.squad.agents[0].global_position = r.objects.foot_of("2198") + Vector3.UP*0.1
				r._evaluate()
				r._evaluate()
				expect(r.flags.has("seal_a") and r._markers.size() == 1 and r._markers[0].object == "2199","EC05 remaining console")
				r.flags["seal_b"] = true
				r._evaluate()
				expect(r.goals[r.current_goal].def.when[0]["if"] == "delivered","EC05 optional")
				print("LIVE SEQUENCE ",key," goal=",r.current_goal+1," ",r.goals[r.current_goal].def.text)
			"ec11","ec14","ch14":
				for def in r.data.objectives:
					for cond in def.when:
						if cond["if"] != "touched":
							continue
						var id = cond.object
						var e = r.objects._index[id]
						var at = r.objects.foot_of(id) + Vector3.UP*0.1
						var before = r.objects.is_near(id,at,2.0)
						# Skript-DESTROY ist ein erzwungenes Ausblenden, auch bei geschützten Objekten.
						# Für Kollateralschäden zählt die tatsächliche Registrierung in der Stadt.
						expect(before and e.indestructible and e.swo.get("smash") == "none" and e.prop == null and e.struct == null, key + " " + id)
						print("LIVE TOUCH ",key," ",id," protected=",e.indestructible," type=",e.swo.get("smash")," before=",before," gone=",r.objects.is_destroyed(id)," after=",r.objects.is_near(id,at,2.0))
			"ch13","ch17":
				var starts := []
				for a in game.squad.agents:
					starts.append(a.global_position)
					a.move_to(game.navigation.closest_point(a.global_position+Vector3(0,0,9)))
				for frame in 150:
					await physics_frame
				var movement := []
				for i in starts.size():
					movement.append(snappedf(starts[i].distance_to(game.squad.agents[i].global_position),0.1))
				print("LIVE MOVE ",key," ",movement)
				expect(movement.all(func(d): return d>1.0),key+" mobile")
				if key=="ch13":
					var u = r.units["7EC0"]
					r._release(u)
					r._evaluate()
					expect(r.current_goal == 1 and r.flags.has("early_evac"), "CH13 early rescue")
					expect(r._markers.filter(func(m): return m.has("escort")).size() == 6 and r._markers.size() == 7, "CH13 one ring and six evacuees")
					print("LIVE ORDER ",key," active=",r.orders._can_order(u)," goal=",r.current_goal+1," ended=",r.ended)
			"ch20":
				var u = r.units["0A17"]
				expect(game.squad.agents[2].carries("persuadertron"),"CH20 kit")
				print("LIVE LISTEN ",key," behavior=",u.behavior," gear=",game.squad.agents[2].carries("persuadertron")," auto=",u.persuaded," distance=",u.person.global_position.distance_to(Data.v3(r.zones["2047"].pos)))
				for a in game.squad.agents:
					a.set_loadout(["minigun"])
				var before := int(game.weapon_drops.drops.size())
				r._supply_campaign_gear()
				var drop = game.weapon_drops.drops.back() if game.weapon_drops.drops.size() > before else null
				expect(game.weapon_drops.drops.size()==before+1 and drop.fixed and drop.weapon_id=="persuadertron","CH20 full inventory")
			"ec19","ch19":
				var faction := "church" if key == "ec19" else "militia"
				for frame in 640:
					if game.faction_squads._placed:
						break
					await physics_frame
				expect(game.faction_squads.hq_state(faction).exists, key+" hq")
				print("LIVE HQ ",key," placed=",game.faction_squads._placed," ",game.faction_squads.hq_state(faction))
		current_scene = null
		game.queue_free()
		await process_frame
		await physics_frame
	print("LIVE DONE failures=",failures)
	quit(1 if failures else 0)
