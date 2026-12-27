extends SceneTree
## Fotos do bichinho: pequeno ao lado, fumaça, montado parado e correndo, e o selvagem.
## godot --path . --fixed-fps 60 --script res://tests/pets_capture.gd -- <pasta de saída> [classe]
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var out := "user://pets"


func _initialize() -> void:
	create_timer(100.0).timeout.connect(func() -> void: quit(1))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": args[1] if args.size() > 1 else "guardian", "race": "human", "appearance": Appearance.defaults()})
	hud.name_input.text = "Haldor"
	hud.port_input.text = str(18200 + OS.get_process_id() % 900)
	hud.start_host()
	await frames(20)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	director.pets.grant(1, "umbralisk")
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	player.global_position = WorldTerrain.snap(Vector3(-10, 0, 70), 0.1)
	player.reset_physics_interpolation()
	rig.call("set_target", player, true)
	await frames(50)
	await hold("move_left", 50)
	await frames(50)
	await snap("1_pet_jogo")
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	rig.set("_user_zoom", 9.0)
	await frames(30)
	await snap("2_pet_perto")
	player._try_mount()
	for i in 6:
		await frames(4 if i == 0 else 8)
		await snap("3_fumaca_%d" % i)
	await frames(60)
	for i in 4:
		player.visual_root.rotation.y = PI * 0.5 * i
		await frames(12)
		await snap("4_parado_%d" % i)
	for way: String in ["move_left", "move_right", "move_back", "move_forward"]:
		await hold(way, 45)
		await snap("5_%s_a" % way)
		await hold(way, 6)
		await snap("5_%s_b" % way)
	rig.set("_user_zoom", 0.0)
	await hold("move_left", 50)
	await snap("6_galope_jogo")
	player.dismount()
	await frames(10)
	director.pets._sync_wild.rpc({"id": "umbralisk", "pos": WorldTerrain.snap(player.global_position + Vector3(4, 0, -1)), "yaw": 0.6})
	await frames(40)
	await snap("7_selvagem_jogo")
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
