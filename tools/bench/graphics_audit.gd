extends SceneTree
## Godot mit Grafikgerät und temporärem Profil. Hinter -- menu, hud, maps, free oder ein Missionskürzel wie ec05 angeben.
const Menu = preload("res://scripts/ui/main_menu.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Data = preload("res://scripts/mission/mission_data.gd")
const Session = preload("res://scripts/mission/session.gd")
const Scenario = preload("res://tools/bench/campaign_triggers.gd").Scenario
const Briefing = preload("res://scripts/mission/briefing_data.gd")
const TacticalMap = preload("res://scripts/ui/briefing_map.gd")
const MissionHud = preload("res://scripts/mission/mission_hud.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const Side = preload("res://scripts/ui/side_column.gd")
const Bar = preload("res://scripts/ui/agent_bar.gd")
const DIR := "res://screenshots/graphics_review/"
var key: String
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Grafikgerät erforderlich")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	key = args[0] if not args.is_empty() else "menu"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	Profiles.root = OS.get_environment("TEMP").path_join("sw_graphics_%s" % OS.get_process_id())
	Profiles.set_active(Profiles.create("CONTROL"))
	AudioServer.set_bus_mute(0, true)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	create_timer(240.0).timeout.connect(quit.bind(2))
	if key == "menu":
		await _menu()
	elif key == "maps":
		await _maps()
	elif key == "hud":
		await _layout()
	elif key == "free":
		await _world("")
	else:
		var found := false
		for row in Data.list_missions():
			if row.key.left(4) == key:
				found = true
				await _world(row.path)
				break
		if not found:
			push_error("Unknown mission " + key)
			failures += 1
	print("GRAPHICS END ",key," failures=",failures)
	quit(1 if failures else 0)

func _maps() -> void:
	var display := TacticalMap.new()
	root.add_child(display)
	display.hover_sound = false
	var hits := 0
	var errors := 0
	for campaign in ["eurocorp","church"]:
		for row in Profiles.campaign_missions(campaign):
			var data := Briefing.summary(Data.load_file(row.path))
			for small in [true,false]:
				display.setup(data.map,small)
				display.clickable = not small
				display.size = Vector2(576,116) if small else Vector2(450,447)
				await process_frame
				await RenderingServer.frame_post_draw
				var boxes: Array[Rect2] = []
				for id: int in display._badges:
					var at: Vector2 = display._badges[id]
					var box := Rect2(at - Vector2(8,8),Vector2(16,16))
					var ok := Rect2(Vector2.ZERO,display._field_full).encloses(box)
					for other in boxes:
						ok = ok and not box.intersects(other)
					boxes.append(box)
					if not small:
						display._hover_at(at)
						ok = ok and display._hover == id
					if not ok:
						print("BADGE ERROR ",row.key," ",small," ",id," ",at)
						errors += 1
					hits += 1
	print("BADGES ",hits," errors=",errors)
	display.queue_free()
	if errors > 0 or hits == 0:
		failures += 1


## Originale Zeichnung der Zieltafel, Kartenmaße aus Minimap.setup. Keine Welt nötig.
func _layout() -> void:
	var samples := 0
	var panel := MissionHud.new()
	root.add_child(panel)
	panel.process_mode = Node.PROCESS_MODE_DISABLED
	var map := Control.new()
	var col := Side.new()
	var height := Minimap.MAP_SIDE + Minimap.PLATE_PAD * 2.0
	panel.add_child(map)
	panel.add_child(col)
	map.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	map.offset_left = Minimap.MARGIN
	map.offset_right = Minimap.MARGIN + height
	map.offset_top = -(height + Minimap.LABEL_H + Minimap.MARGIN)
	map.offset_bottom = -Minimap.MARGIN
	col.attach_to_map(map)
	panel.main = {"hud":{"minimap":map, "side_column":col}}
	panel._objectives = Control.new()
	panel.add_child(panel._objectives)
	panel._objectives.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel._objectives.draw.connect(panel._draw_objectives)
	for campaign in ["eurocorp","church"]:
		for row in Profiles.campaign_missions(campaign):
			var sim := Scenario.new()
			sim.begin_test(Data.load_file(row.path))
			panel.runner = sim
			sim.penalties = Scenario.MissionPenalties.new()
			sim.add_child(sim.penalties)
			for step in sim.goals.size():
				sim.current_goal = step
				for i in sim.goals.size():
					sim.goals[i].done = i < step
				sim._goal_progress = sim._current_progress()
				for amount in [0, 1000]:
					panel._penalty_total = amount
					panel._objectives.queue_redraw()
					await process_frame
					await RenderingServer.frame_post_draw
					var ok := col.position.y >= Bar.BAR_HEIGHT and col.get_rect().end.y <= map.position.y and map.get_rect().end.y <= panel._obj_rect.position.y
					ok = ok and panel._obj_rect.has_area() and panel._obj_rect.end.y <= panel._objectives.size.y
					for i in Side.MODES.size():
						var btn := col._button_rect(i)
						ok = ok and Rect2(Vector2.ZERO, col.size).encloses(btn) and col._button_at(btn.get_center()) == i and not btn.intersects(col._gauge_rect())
					print("LAYOUT ",str(row.key).left(4)," step=",step+1," penalty=",amount," panel=",panel._obj_rect.size.y," top=",col.position.y, " ok=",ok)
					samples += 1
					if not ok:
						push_error("HUD overlap " + str(row.key))
						failures += 1
			panel.runner = null
			sim.free()
	if samples == 0:
		failures += 1
	print("LAYOUTS ",samples," failures=",failures)
	panel.queue_free()
	await process_frame

func _shot(label: String, seconds := 0.6) -> void:
	await create_timer(seconds).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var name := "%s_%s_%dx%d" % [key,label,frame.get_width(),frame.get_height()]
	var result := frame.save_png(DIR + name + ".png")
	if result != OK:
		failures += 1
	print("GRAPHICS SAVE ", name, " ", result, " viewport=",root.get_visible_rect())

func _menu() -> void:
	Profiles.remember_match("vspc", {"map":"drop_yard", "title":"Drop Yard", "rule":"onslaught"})
	var menu := Menu.new()
	root.add_child(menu)
	await _shot("main",5.5)
	for res in [Vector2i(1024,768),Vector2i(1920,810),Vector2i(1920,1080)]:
		root.size = res
		await _shot("main")
	Profiles.active()["display"] = "WWWWWWWWWWWWWWWW"
	Profiles.active()["credits"] = 999999999
	Profiles.remember_match("mp", {"map":"probe","title":"An exceptionally long custom map title for the layout check","shape":"2 VS 2","top_level":"impossible"})
	menu._show_top()
	root.size = Vector2i(1280,720)
	await _shot("long",2.5)
	Profiles.active()["display"] = "CONTROL"
	for page in ["settings","campaigns","campaign","briefing","profiles","multiplayer"]:
		menu._navigate(page, {"campaign":"eurocorp", "path":menu._chains.eurocorp[0].path,"can_back":true})
		await _shot(page,6.8)
		print("GRAPHICS PAGE ",menu._kind)

func _world(path: String) -> void:
	Engine.set_meta(Session.META, {"mode":"mission", "path":path} if path != "" else {"mode":"free","faction":"eurocorp"})
	change_scene_to_file(Session.GAME_SCENE)
	await scene_changed
	var game = current_scene
	await _shot("load",3.0)
	while not game._world_ready or game._intro != null or (path != "" and (game.mission_runner == null or not game.mission_runner.started)):
		await process_frame
	var rig = game.camera_rig
	var runner = game.mission_runner
	print("GRAPHICS RENDER ", not game._render_held)
	if game._render_held:
		failures += 1
	await _shot("intro",1.3)
	if rig.cinematic and runner != null:
		runner.cutscenes.net_skip()
	await _shot("start",2.0)
	while rig.cinematic:
		await process_frame
	rig.focus_on(game.squad.agents[0].global_position)
	rig.set_zoom(12.0)
	await _shot("near",1.3)
	rig.set_zoom(100.0)
	await _shot("far",1.3)
	if runner != null and not runner.zones.is_empty():
		rig.focus_on(Data.v3(runner.zones.values()[0].pos))
		rig.set_zoom(38.0)
		await _shot("zone",1.8)
	if key == "ec05":
		game.hud.toggle_graphics_panel()
		await _shot("graphics")
		var window: Control = game.hud.graphics_panel
		if not window.is_visible_in_tree() or not root.get_visible_rect().encloses(window.get_global_rect()):
			push_error("Graphics panel outside viewport")
			failures += 1
		game.hud.toggle_graphics_panel()
	if key in ["free","ec12"]:
		rig.focus_on(game.squad.agents[0].global_position)
		rig.set_zoom(30.0)
		game.vision.set_mode(1)
		await _shot("xray",2.0)
		game.vision.set_mode(2)
		await _shot("cones",1.3)
		game.vision.set_mode(0)
		root.size = Vector2i(1920,1080)
		await _shot("full",1.5)
		game.mission_hud._open_pause()
		await _shot("pause",2.0)
		paused = false
	current_scene = null
	game.queue_free()
	await process_frame
