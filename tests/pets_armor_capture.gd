extends SceneTree
## Cada set de roupa montado: de frente, de costas e correndo.
## godot --path . --fixed-fps 60 --script res://tests/pets_armor_capture.gd -- <pasta de saída> [classe] [set,set]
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
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	rig.set("_user_zoom", 9.0)
	var visual: Node = player.avatar.get("_created")
	var sets := {}
	for file: String in visual.OUTFITS:
		sets[file.get_file().get_basename().get_slice("__", 1)] = true
	for look: String in sets:
		if args.size() > 2 and not look in args[2].split(","):
			continue
		var app: Dictionary = visual.get("appearance").duplicate()
		for part: String in ["helm", "top", "bottom", "gloves", "feet"]:
			app[part] = look
		visual.call("apply_appearance", app)
		if player.mount.is_empty():
			player._try_mount()
			await frames(70)
		player.visual_root.rotation.y = PI * 0.25
		await frames(12)
		await snap("%s_d" % look)
		player.visual_root.rotation.y = PI * 1.25
		await frames(12)
		await snap("%s_e" % look)
		player.visual_root.rotation.y = PI * 0.75
		await frames(12)
		await snap("%s_a" % look)
		player.visual_root.rotation.y = PI * 1.75
		await frames(12)
		await snap("%s_b" % look)
		var way := "move_left" if player.global_position.x > -10.0 else "move_right"
		await hold(way, 40)
		await snap("%s_c" % look)
		await frames(12)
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
