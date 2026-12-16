extends SceneTree
## Einzelbild des Hauptmenüs, getrennt vom Spielerprofil.
const Menu = preload("res://scripts/ui/main_menu.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var temp := OS.get_environment("TEMP")
	if temp.is_empty():
		temp = OS.get_user_data_dir()
	Profiles.root = temp.path_join("sw_projector_preview_%d" % OS.get_process_id())
	Profiles.set_active(Profiles.create("CONTROL"))
	Profiles.remember_match("vspc", {"map":"drop_yard", "title":"Drop Yard", "rule":"onslaught"})
	var menu := Menu.new()
	root.add_child(menu)
	root.size = Vector2i(1440,810)
	await create_timer(5.5).timeout
	await RenderingServer.frame_post_draw
	print("MENU ",menu._kind," ", root.get_visible_rect())
	var img := root.get_texture().get_image()
	print("SAVE ", img.save_png("res://screenshots/projector_final.png"))
	var profile := Profiles.active()
	profile["display"] = "WWWWWWWWWWWWWWWW"
	profile["credits"] = 999999999
	Profiles.remember_match("mp", {"map":"probe", "title":"An exceptionally long custom map title for the layout check", "shape":"2 VS 2", "top_level":"impossible"})
	menu._show_top()
	await create_timer(2.0).timeout
	for node_name: String in ["UserBox", "LastMatch", "Operations", "MainTools"]:
		var item := menu._page.find_child(node_name,true,false) as Control
		print(node_name, " ", item.get_global_rect())
		if not root.get_visible_rect().encloses(item.get_global_rect()):
			push_error("Menü außerhalb des Bildes: " + node_name)
			quit(1)
			return
	quit()
