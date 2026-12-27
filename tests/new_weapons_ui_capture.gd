extends SceneTree
## Mochila e forja com as armas novas, na janela do jogo:
##   godot --path . --script res://tests/new_weapons_ui_capture.gd -- <pasta> [classe]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var class_id: String = args[1] if args.size() > 1 else "guardian"
	var weapons := {"guardian": "sun_blade", "arcanist": "ring_staff", "ranger": "glacial_bow"}
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.hero_select.call("select_hero", class_id)
	hud.port_input.text = "57702"
	hud.start_host()
	await _frames(14)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var player := current_scene.get_node("Players/1") as Node3D
	var stash: Dictionary = director.get("stash")
	for res: String in ["gold", "iron", "crystal", "runic_geode", "rift_shard", "spider_silk", "essence"]:
		stash[res] = 500
	director.call("_grant_gm_account", 1)
	director.get("gear")[1] = [weapons[class_id]]
	director.rpc_id(1, "request_equip", "weapon", weapons[class_id])
	await create_timer(0.8).timeout
	var bag := current_scene.find_child("GameHud", true, false).get_node("Inventory") as Control
	bag.call("open_for", player, director)
	bag.call("_show_strip", "weapon")
	await create_timer(1.4).timeout
	await _shot(out, "mochila_%s" % class_id)
	bag.call("close_inventory")
	var smith := current_scene.find_child("Npc_blacksmith", true, false) as Node3D
	player.global_position = smith.global_position + Vector3(1.2, 0.05, 0)
	await _frames(4)
	var craft: Control = current_scene.find_child("CraftMenu", true, false)
	craft.call("open_for", player, "forge")
	await create_timer(0.8).timeout
	await _shot(out, "forja_%s" % class_id)
	print("FOTOS ", out)
	quit()


func _shot(folder: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame
