extends SceneTree
## Kampagnen-Audit. Szenen und Profile bleiben unberührt, Ergebnisse liegen im TEMP-Verzeichnis.
const Walker = preload("res://scripts/characters/walker.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Data = preload("res://scripts/mission/mission_data.gd")
const Session = preload("res://scripts/mission/session.gd")
const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const CityBuilder = preload("res://scripts/world/city_builder.gd")
const LightAnimator = preload("res://scripts/effects/light_animator.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const Levels = preload("res://scripts/world/levels.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
var folder := OS.get_environment("TEMP").path_join("sw_campaign_audit")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	Profiles.root = folder.path_join("profile_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var jobs := []
	for campaign in ["eurocorp", "church"]:
		var chain := Profiles.campaign_missions(campaign)
		var user := Profiles.create(campaign)
		var p := Profiles.load(user)
		if chain.size() != 20 or p.is_empty():
			push_error("Missing campaign or temporary profile: " + campaign)
			failures += 1
		for i in chain.size():
			var info: Dictionary = chain[i]
			var key := str(info.key)
			var flags := []
			if int(info.campaign_order) != i+1 or not Profiles.is_unlocked(p,campaign,i,chain):
				flags.append("locked/order")
			if i+1 < chain.size() and Profiles.is_unlocked(p,campaign,i+1,chain):
				flags.append("premature unlock")
			if not Profiles.record_result(p, {"key":key, "won":false}) or Profiles.has_won(p,key):
				flags.append("defeat")
			if not Profiles.record_result(p, {"key":key, "won":true}):
				flags.append("win")
			p = Profiles.load(user)
			var next := Profiles.next_mission(campaign,key,chain)
			if not Profiles.has_won(p,key) or next != (chain[i+1] if i+1 < chain.size() else {}):
				flags.append("reload/next")
			var data := Data.load_file(info.path)
			if data.is_empty():
				flags.append("load")
			var issues := Data.validate_entries(data)
			var result := {"key":key,"flow":flags,"issues":issues,"path":info.path}
			print("AUDIT DATA ", key, " ", flags, " ", issues.size())
			if not flags.is_empty() or issues.any(func(e): return e.level == "error"):
				failures += 1
			_save(result,"_data")
			jobs.append(result)
	for result in jobs:
		var subset := OS.get_environment("SW_AUDIT_ONLY")
		if subset != "" and not subset.split(",").has(result.key.left(4)):
			continue
		print("AUDIT BUILD ",result.key)
		await _probe(result)
		_save(result,"_nav")
		print("AUDIT MAP ",result.key," ",result.get("checks",[]).size())
	Session.reset()
	await process_frame
	print("AUDIT DONE ", jobs.size(), " data failures ", failures)
	quit(1 if failures else 0)

func _save(result: Dictionary, suffix: String) -> void:
	var file := FileAccess.open(folder.path_join(result.key.left(4) + suffix + ".json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"\t"))

func _probe(result: Dictionary) -> void:
	Session.reset()
	LifeSeed.reset()
	NetIds.reset()
	var data := Data.load_file(result.path)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var map := world.get_world_3d().navigation_map
	NavigationServer3D.map_set_use_async_iterations(map,false)
	LifeSeed.set_value(int(data.world.life_seed))
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.CITY_SEED
	var lights := LightAnimator.new()
	world.add_child(lights)
	var materials := MaterialLibrary.new(rng)
	var ctx := BuildContext.new(rng,materials,lights)
	var _humans := HumanoidBuilder.new(ctx)
	var city := CityBuilder.new(ctx)
	city.edits = data.city
	city.dynamic_objects = Data.dynamic_objects(data)
	city.keep_clear = Data.keep_clear_spots(data)
	FreeformRuntime.compute_play_field(data)
	city.physical_objects = true
	var nav = city.build(world)
	var rooms = city.interiors
	nav.bake()
	var refs := {}
	for rule in data.rules + data.objectives:
		for condition in rule.when:
			if condition.has("object"):
				refs[condition.object] = true
	var probes := []
	for group in ["squad","zones","items","units","objects"]:
		for row in (data.city.objects if group == "objects" else data[group]):
			if group == "objects" and not refs.has(row.id):
				continue
			var raw := Data._pos3(row.pos)
			var where: Dictionary = rooms.locate(raw + Vector3.UP*0.3)
			if not where.is_empty():
				rooms.prepare_level(where.entry,where.level)
			probes.append([group,row,raw,where])
	for i in 120:
		await physics_frame
		if i >= 4 and nav.is_ready():
			break
	result.ready = nav.is_ready()
	result.shops = []
	var survey := {}
	for entry in rooms.entries:
		var body = entry.body
		if not is_instance_valid(body):
			continue
		var point: Vector3 = body.global_position
		var spot_key := "%.1f/%.1f" % [point.x,point.z]
		survey[spot_key] = [rooms.floor_world_y(entry,0),entry.floor_count,entry.basement_count,entry.type_key]
		if entry.type_key == "armoury":
			var target: Vector3 = nav.closest_point(Vector3(point.x,rooms.floor_world_y(entry,0),point.z))
			var origin: Vector3 = nav.closest_point(Data._pos3(data.squad[0].pos))
			result.shops.append({"pos":str(point),"gap":_gap(map,origin,target),"snap":_flat(point,target),"inside":rooms.building_at(target)==entry})
	if OS.get_environment("SW_SURVEY") == "1":
		var survey_file := FileAccess.open(folder.path_join(result.key.left(4)+"_survey.json"),FileAccess.WRITE)
		survey_file.store_string(JSON.stringify(survey))
	result.checks = []
	var origin: Vector3 = nav.closest_point(Data._pos3(data.squad[0].pos))
	for test in probes:
		var group: String = test[0]
		var row: Dictionary = test[1]
		var pos: Vector3 = test[2]
		var where: Dictionary = test[3]
		var level := int(where.get("level",0))
		var log := {"group":group,"id":row.get("id",""),"want":row.get("level",0),"level":Levels.to_public(level),"pos":str(pos)}
		var dest := pos
		if level != 0:
			var door: Vector3 = rooms.lift_spot(where.entry,0)
			var landing: Vector3 = rooms.lift_spot(where.entry,level)
			var upper: Vector3 = rooms.snap_to_level(where.entry,level,pos,true)
			log.lift = door.is_finite() and landing.is_finite()
			log.snap_floor = _flat(pos,upper) if upper.is_finite() else 999
			if log.lift:
				dest = door
				var layer_map: RID = rooms._map_for(where.entry,level)
				if upper.is_finite() and NavigationServer3D.map_get_iteration_id(layer_map)>0:
					log.upper = _gap(layer_map,landing,upper)
		var target: Vector3 = nav.closest_point(dest)
		log.target = str(target)
		log.snap = _flat(target,dest)
		log.gap = _gap(map,origin,target)
		if log.gap > 0.6:
			log.reverse = _gap(map,target,origin)
			log.nearest_access = 999.0
			for r in [1.0,2.0,3.0,4.0,6.0,8.0,12.0,16.0,32.0]:
				for i in 12:
					var v := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/12.0)
					var test_pos: Vector3 = nav.closest_point(dest+v*r)
					if _gap(map,origin,test_pos) <= 0.6:
						log.nearest_access = minf(log.nearest_access,_flat(test_pos,dest))
				if log.nearest_access < 999.0:
					break
		result.checks.append(log)
	current_scene = null
	world.queue_free()
	await process_frame
	await physics_frame

func _flat(a: Vector3,b: Vector3) -> float:
	return snappedf(Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z)),.01)

func _gap(map: RID,a: Vector3,b: Vector3) -> float:
	var path := Walker.jam_path(map,a,b,Config.NAV_LAYERS_FREE | Config.NAV_LAYER_WALKWAY)
	return snappedf(path[-1].distance_to(b),.01) if not path.is_empty() else 999.0
