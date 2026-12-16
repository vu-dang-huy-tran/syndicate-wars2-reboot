extends SceneTree
## Free Roam mit eigenem Testprofil. Direkt in den Laden setzen, dann den echten Kaufknopf prüfen.
const Profiles = preload("res://scripts/mission/profiles.gd")
const Session = preload("res://scripts/mission/session.gd")
const Stores = preload("res://scripts/world/armouries.gd")
const Access = preload("res://scripts/ui/armoury_access.gd")
const Shop = preload("res://scripts/data/shop.gd")

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error("ARMOURY TEST " + reason)
	quit(1)

func _run() -> void:
	create_timer(160.0).timeout.connect(_fail.bind("timeout"))
	Profiles.root = OS.get_environment("TEMP").path_join("sw_armoury_test_%d" % OS.get_process_id())
	Profiles.set_active(Profiles.create("CONTROL"))
	Profiles.active()["credits"] = 999999
	Engine.set_meta(Session.META, {"mode":"free", "faction":"eurocorp"})
	change_scene_to_file(Session.GAME_SCENE)
	await scene_changed
	var main = current_scene
	while not main._world_ready or main.input_locked:
		await process_frame
	var access
	for node in main.get_children():
		if node is Access:
			access = node
	var stores := []
	for e in main.interiors.entries:
		if Stores.is_store(e):
			stores.append(e)
			print("ARMOURY FOUND ", e.body.global_position)
	print("ARMOURY shops=", stores.size(), " buildings=", main.interiors.entries.size(), " access=", access)
	if stores.is_empty() or access == null:
		return _fail("missing store or prompt")
	var agent = main.squad.agents[0]
	if Stores.available(agent):
		return _fail("available outside")
	var nearest = stores[0]
	for e in stores:
		if agent.global_position.distance_to(e.body.global_position) < agent.global_position.distance_to(nearest.body.global_position):
			nearest = e
	print("ARMOURY spawn=",agent.global_position, " nearest=", nearest.body.global_position)
	main.interiors.enter_level(agent, nearest, 0, nearest.body.global_position)
	await create_timer(0.6).timeout
	if not access._prompt.visible:
		return _fail("hidden prompt %s %s %s" % [Stores.available(agent), main.squad.selected_agents(), main.interiors.building_of(agent)])
	access._prompt.pressed.emit()
	await create_timer(1.0).timeout
	var page = access._stage.get_child(access._stage.get_child_count()-1)
	for n in access._stage.find_children("*","",true,false):
		if n.has_method("_buy_selected"):
			page = n
	var count := 0
	var unlocked := false
	for item in Shop.catalogue():
		if Stores.problem(agent, item) != "" or agent.carries(item):
			continue
		var fits := Stores.fits(agent, item)
		page.select_item(item)
		if count == 0 and DisplayServer.get_name() != "headless":
			await create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://screenshots/city_armoury.png")
		var before := Stores.credits(agent)
		if page._buy.disabled:
			return _fail("button disabled for " + item)
		page._buy.pressed.emit()
		if not Profiles.owns(Profiles.active(), item) or Stores.credits(agent) != before - Shop.price(item) or agent.carries(item) != fits:
			return _fail("purchase %s %s %s" % [item, fits, Stores.problem(agent,item)])
		if Stores.buy(agent,item).get("ok") or Stores.credits(agent) != before - Shop.price(item):
			return _fail("duplicate")
		count += 1
		if not fits:
			unlocked = true
			break
	page._go_back()
	if main.input_locked or count == 0 or not unlocked:
		return _fail("close or inventory coverage")
	print("ARMOURY TEST OK purchases=", count, " full=", unlocked)
	quit()
