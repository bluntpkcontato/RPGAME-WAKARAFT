extends SceneTree
## Herói andando no mato, na trilha e na praia, com a câmera do jogo e de perto.
## godot --path . --fixed-fps 60 --script res://tests/grass_steps_capture.gd -- <pasta de saída>
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var out := "user://grama"
var peaceful := false

func _initialize() -> void:
	create_timer(150.0).timeout.connect(func() -> void: quit(1))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": "guardian", "race": "human", "appearance": Appearance.defaults()})
	hud.name_input.text = "Haldor"
	hud.port_input.text = str(18200 + OS.get_process_id() % 900)
	hud.start_host()
	await frames(20)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	peaceful = true
	var spots: Array = current_scene.get_node("Frontier/Wilds").get("meadow_spots")
	var only := args[1].split(",") if args.size() > 1 else PackedStringArray()
	for shot: Array in [
		["mato", Vector3(14, 0, 34)], ["campo", Vector3(40, 0, 95)], ["flores", spots[0] - Vector3(5, 0, 0)],
		["trilha", Vector3(5, 0, 239)], ["praia", Vector3(-12, 0, 312)],
	]:
		if not only.is_empty() and not shot[0] in only:
			continue
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
		player.global_position = WorldTerrain.snap(shot[1], 0.1)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		rig.call("set_target", player, true)
		for enemy in director.call("get_enemies"):
			enemy.queue_free()
		await frames(40)
		rig.set("_user_zoom", 0.0)
		Input.action_press("move_right")
		await frames(100)
		await snap(shot[0] + "_jogo")
		rig.set("_user_zoom", 9.0)
		Input.action_release("move_right")
		Input.action_press("move_left")
		await frames(60)
		for i in 4:
			await frames(5)
			await snap("%s_perto_%d" % [shot[0], i])
		Input.action_release("move_left")
		await frames(40)
		await snap(shot[0] + "_parado")
	hud.leave_button.pressed.emit()
	await frames(3)
	quit()

func snap(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))

func frames(count: int) -> void:
	for i in count:
		# Sem monstros por perto: a cena é só o herói e o chão.
		var director := current_scene.get_node("GameDirector")
		if peaceful and i % 5 == 0:
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await process_frame
