extends SceneTree
## Logiktest mit simulierten Weltereignissen. Kein Ersatz für KI-, Navigations- oder Spieltests.
## Originale Zielreihenfolge, Negation, Zähler, Zeitgeber, Regelaktivierung und Sieg/Niederlage.
const Data = preload("res://scripts/mission/mission_data.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")

class Scenario extends "res://scripts/mission/mission_runner.gd":
	var events := {}
	var active_units := {}
	var actions := []
	var outcome := ""

	func begin_test(m: Dictionary) -> void:
		data = m
		game_mode = "campaign"
		main = {"hud":{"notoriety_banner":self}}
		cutscenes = CutscenePlayer.new()
		add_child(cutscenes)
		for row in data.units:
			if row.spawn == "start":
				active_units[row.id] = true
		for row in data.objectives:
			goals.append({"def":row, "done":false})
		for row in data.rules:
			_rules.append({"def":row, "enabled":row.enabled, "epoch":0, "running":false, "was":false, "fired":false})
		_first_pass = true
		tick()

	func _update_alarm() -> void:
		pass

	func post_for(_agent, _message, _color) -> void:
		pass

	func _refresh_markers() -> void:
		pass

	func _end(victory: bool, message: String) -> void:
		ended = true
		won = victory
		outcome = message

	func _do(action: Dictionary, state: Dictionary = {}) -> void:
		actions.append(action)
		match action.do:
			"flag","rule","timer","counter","win","fail":
				super._do(action,state)
			"spawn":
				for uid in action.units:
					active_units[uid] = true
			"remove":
				for uid in action.units:
					active_units.erase(uid)
			"kill":
				for uid in action.units:
					events["dead/"+uid] = true

	func event_key(c: Dictionary) -> String:
		var s := str(c["if"])
		for field in ["unit","item","object","who","zone","orders","step","faction","what"]:
			if c.has(field):
				s += "/" + str(c[field])
		return s

	func _check(c: Dictionary) -> bool:
		if c["if"] in ["start","time","timer","flag","counter","objective"]:
			return super._check(c)
		var unit := str(c.get("unit",c.get("who","")))
		var available := unit in ["","any_agent","all_agents"] or active_units.has(unit)
		if c["if"] != "dead" and events.has("dead/"+unit):
			available = false
		return (available and events.has(event_key(c))) != bool(c.get("not",false))

	func tick(seconds := 0.0) -> void:
		clock += seconds
		_count_down(seconds)
		for i in 3:
			if not ended:
				_evaluate()
			_first_pass = false

	func provide(c: Dictionary) -> void:
		match c["if"]:
			"time": tick(maxf(0,float(c.seconds)-clock))
			"timer":
				if timers.has(c.timer):
					tick(float(timers[c.timer].left)+0.01)
			"flag","counter":
				for rule in data.rules:
					for act in rule["do"]:
						var kind: String = c["if"]
						if act.do == kind and act[kind] == c[kind]:
							for cond in rule.when:
								if not cond.get("not",false):
									provide(cond)
							tick()
							if _check(c):
								return
			_:
				events[event_key(c)] = true
				tick()

	func advance(branch := 0) -> void:
		var index := current_goal
		var goal: Dictionary = goals[index].def
		var conditions: Array = goal.when
		if goal.mode == "any":
			conditions = [conditions[branch]]
		for c in conditions:
			if not ended and current_goal == index:
				provide(c)

	func state_text() -> String:
		return ("WIN" if won else "LOSS") if ended else "GOAL %d" % (current_goal+1)

var failed := 0
var count := 0

func _initialize() -> void:
	for campaign in ["eurocorp","church"]:
		for item in Profiles.campaign_missions(campaign):
			var m := Data.load_file(item.path)
			var key := str(item.key).left(4)
			var variants := 1
			for g in m.objectives:
				if g.mode == "any":
					variants = maxi(variants,g.when.size())
			for branch in variants:
				var s := Scenario.new()
				s.begin_test(m)
				for i in s.goals.size():
					if s.ended or s.current_goal >= s.goals.size():
						break
					s.advance(branch)
				count += 1
				if not s.won or s.current_goal != s.goals.size():
					failed += 1
				print("PATH ",key," ",branch," ",s.state_text()," ",s.current_goal,"/",s.goals.size())
				s.free()
			if key in ["ec05","ec06","ec18","ch18","ch13","ch20","ec13","ec11","ch14","ec14","ec10","ch10"]:
				_edge(key,m)
	_assert_case(count >= 48, "all missions and branches")
	print("PATHS ",count," FAILED ",failed)
	quit(1 if failed else 0)

func _assert_case(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error("REGRESSION " + label)


func _edge(key: String,m: Dictionary) -> void:
	var s := Scenario.new()
	s.begin_test(m)
	match key:
		"ec05":
			# Direkt zum Transport, ohne die beiden Schleusenzonen durchquert zu haben.
			s.advance()
			for r in m.rules:
				if r.name in ["RESCUED 1","RESCUED 2"]:
					s.provide(r.when[0])
			_assert_case(s.current_goal == 2 and s.counters.get("outside") == 2,"EC05 rescue unlock")
			s.advance()
			_assert_case(s.current_goal == 4 and not s.actions.any(func(a): return a.do == "move_object"),"EC05 core still accessible")
			s.advance()
			_assert_case(s.won and not s.events.has("all_dead") and s.actions.filter(func(a): return a.do == "move_object").size() == 2,"EC05 optional")
		"ec06":
			for loss in ["dead", "timeout"]:
				if loss == "dead":
					s.events["dead/9E1D"] = true
				s.advance()
				s.advance()
				if loss == "timeout":
					s.tick(51)
				_assert_case(s.flags.has("manual") and s.current_goal == 2,"EC06 backup " + loss)
				s.events["in_zone/any_agent/"+str(m.objectives[1].when[0].zone)] = true
				s.tick()
				_assert_case(s.current_goal == 3 and not s.ended,"EC06 evidence")
				s.advance()
				_assert_case(s.won and s.actions.filter(func(a): return a.do == "spawn").size() == 1, "EC06 response")
				if loss == "dead":
					s.free()
					s = Scenario.new()
					s.begin_test(m)
		"ec18","ch18":
			s.events["dead/"+str(m.objectives[0].when[0].who)] = true
			s.tick()
			_assert_case(s.ended and not s.won,key+" prisoner lost")
		"ch13":
			s.events["persuaded/7EC0"] = true
			s.tick()
			_assert_case(s.current_goal==1 and s.flags.has("early_evac"),"CH13 evacuation")
			for r in m.rules:
				if r.name.begins_with("SAFE "):
					s.provide(r.when[0])
			_assert_case(s.won and s.actions.filter(func(a): return a.do == "move").size()==6,"CH13 rescued")
		"ch20":
			s.provide(m.objectives[-1].when[1])
			s.provide(m.objectives[-1].when[0])
			_assert_case(not s.flags.has("choice_locked"),"CH20 premature choice")
			s.advance()
			s.advance()
			_assert_case(s.won and s.flags.has("choice_locked") and s.flags.has("chose_destroy") != s.flags.has("chose_transmit"),"CH20 exclusive")
		"ec13":
			for c in m.objectives[-1].when:
				s.events[s.event_key(c)] = true
			s.tick()
			_assert_case(s.won and s.flags.has("chose_hospital") != s.flags.has("chose_relays"), "EC13 exclusive")
		"ec11","ch14","ec14":
			for g in m.objectives:
				for c in g.when:
					if c["if"] == "touched":
						var obj: Array = m.city.objects.filter(func(o): return o.id == c.object)
						_assert_case(obj.size() == 1 and obj[0].indestructible,key+" mandatory console")
			if key == "ec11":
				s.advance()
			s.tick(900.0)
			s.tick(900.0)
			_assert_case(s.ended == (key != "ec14") and not s.won, key+" deadline")
		"ec10":
			s.events["cover_blown/any_agent"] = true
			s.tick()
			_assert_case(s.ended and not s.won,"EC10 detected before objective")
		"ch10":
			s.events["bomb_armed/B0B1"] = true
			s.events["orders_step/B0B1/A/2"] = true
			s.tick()
			s.tick(31.0)
			_assert_case(s.ended and not s.won,"CH10 deadline")
	print("EDGE ",key," ",s.state_text()," flags=",s.flags.keys()," counters=",s.counters)
	s.free()
