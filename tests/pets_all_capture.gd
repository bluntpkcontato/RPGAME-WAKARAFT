extends SceneTree
## Fotos de cada bichinho no jogo: ao lado, montado (4 lados) e correndo; mais a coleção na mochila.
## godot --path . --fixed-fps 60 --script res://tests/pets_all_capture.gd -- <pasta de saída> [ids separados por vírgula, "todos" ou "mochila"] [classe]
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var out := "user://pets"


func _initialize() -> void:
	create_timer(500.0).timeout.connect(func() -> void: quit(1))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(960, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": args[2] if args.size() > 2 else "guardian", "race": "human", "appearance": Appearance.defaults()})
	hud.name_input.text = "Haldor"
	hud.port_input.text = str(18200 + OS.get_process_id() % 900)
	hud.start_host()
	await frames(20)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	player.global_position = WorldTerrain.snap(Vector3(-10, 0, 70), 0.1)
	player.reset_physics_interpolation()
	rig.call("set_target", player, true)
	await frames(30)
	var pets: Node = director.pets
	var ids: Array = pets.LIST.keys() if args.size() < 2 or args[1] in ["todos", "mochila"] else Array(args[1].split(","))
	for id: String in ids:
		if args.size() < 2 or args[1] != "mochila" or id not in ["lumira", "voltzir"]:
			pets.grant(1, id)
	for layer in current_scene.get_node("Interface").get_children():
		if layer != hud:
			layer.set("visible", false)
	hud.visible = false
	rig.set("_user_zoom", 9.0)
	if args.size() > 1 and args[1] == "mochila":
		ids = []
	for id: String in ids:
		pets.request_active(id)
		player.global_position = WorldTerrain.snap(Vector3(-10, 0, 70), 0.1)
		player.reset_physics_interpolation()
		rig.call("set_target", player, true)
		await frames(6)
		await hold("move_left", 24)
		await frames(40)
		await snap(id + "_0")
		player._try_mount()
		if player.mount != id:
			print("NAO MONTOU ", id, " ", pets.mount_problem(player))
		await frames(70)
		for i in 4:
			player.visual_root.rotation.y = PI * 0.5 * i + 0.4
			await frames(10)
			await snap("%s_%d" % [id, i + 1])
		await hold("move_right", 34)
		await snap(id + "_5")
		await hold("move_right", 5)
		await snap(id + "_6")
		await hold("move_back", 36)
		await snap(id + "_7")
		player.dismount()
		await frames(4)
	if "aeralon" in ids:      # voando sobre a mata e pairando
		pets.request_active("aeralon")
		await frames(4)
		player._try_mount()
		await hold("jump", 100)
		await snap("voo_0")
		await hold("move_right", 60)
		await snap("voo_1")
		await hold("move_right", 90)
		await snap("voo_2")
		await hold("move_back", 60)
		await snap("voo_3")
		player.dismount()
	if "aquorim" in ids:
		pets.request_active("aquorim")
		player.global_position = Vector3(-45, -0.7, 60)
		player.reset_physics_interpolation()
		rig.call("set_target", player, true)
		await frames(60)
		await snap("nado_0")
		player._try_mount()
		await frames(70)
		await snap("nado_1")
		for i in 2:
			await hold("move_left", 14)
			await hold("move_back", 14)
		await snap("nado_2")
		await hold("move_back", 20)
		await snap("nado_3")
		player.dismount()
	var game_hud: Variant = current_scene.get_node("Interface").get_children().filter(func(n: Node) -> bool: return n.get("_inventory") != null)[0]
	game_hud.visible = true
	hud.visible = false
	game_hud._inventory.call("open_for", player, director)
	await frames(30)
	var spot: Vector2 = (game_hud._inventory._pet_buttons["aeralon"] as Button).get_global_rect().get_center()
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = spot
		root.push_input(click)
		await frames(3)
	await frames(20)
	print("CLIQUE ", "PASS" if pets.active(1) == "aeralon" else "FAIL " + pets.active(1))
	await snap("mochila")
	quit()


func frames(n: int) -> void:
	for i in n:
		for enemy: Node in get_nodes_in_group("enemies"):
			enemy.free()
		await physics_frame


func hold(action: String, n: int) -> void:
	for i in n:
		Input.action_press(action)
		await frames(1)
	Input.action_release(action)


func snap(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
