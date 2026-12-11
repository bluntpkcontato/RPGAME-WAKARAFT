extends SceneTree
## Manual check with a real window (not part of the headless suite): hosts the
## chosen class in the village and saves screenshots of the hero standing and
## running under the exploration camera, the shoulder camera and the shoulder
## camera tilted down (elevated art), to judge size and projection by eye.
##   godot --path . --resolution 1280x720 --script res://tests/hero_look_session.gd -- <class> <out_dir>

const Catalog = preload("res://scripts/player/character_catalog.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var class_id: String = args[0] if args.size() > 0 else "guardian"
	var out_dir: String = args[1] if args.size() > 1 else OS.get_user_data_dir()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-look-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find(class_id))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Olhar"
	hud.port_input.text = "57534"
	hud.start_host()
	for i in 20:
		await physics_frame
	var player: Node3D = current_scene.get_node("Players/1")
	player.global_position = Vector3(12, player.global_position.y + 0.5, 6)
	for i in 30:
		await physics_frame
	var rig: Node = root.get_camera_3d().get_parent()
	while rig != null and not rig.has_method("set_action_camera"):
		rig = rig.get_parent()
	for shot: Array in [["explore", false, 0.0], ["action", true, -0.18], ["action_down", true, -0.92]]:
		rig.call("set_action_camera", shot[1])
		if shot[1]:
			rig.set("_action_pitch", shot[2])
		await create_timer(1.2).timeout
		await _save(out_dir, "%s_%s_still" % [class_id, shot[0]])
		Input.action_press("move_right")
		await create_timer(0.8).timeout
		await _save(out_dir, "%s_%s_run_a" % [class_id, shot[0]])
		await create_timer(0.17).timeout
		await _save(out_dir, "%s_%s_run_b" % [class_id, shot[0]])
		Input.action_release("move_right")
		await create_timer(0.6).timeout
	quit(0)


func _save(out_dir: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var player: Node3D = current_scene.get_node("Players/1")
	for node: Node in player.find_children("*", "Node3D", true, false):
		if node.get("_pose_profile") != null:
			var sprite: Sprite3D = node.get("_sprite")
			var direction: int = sprite.frame % 8
			var cam := root.get_camera_3d()
			var on_screen := cam.unproject_position(sprite.global_transform.origin).distance_to(cam.unproject_position(sprite.global_transform * Vector3(0, float(node.get("_pose_profile")[direction]) * sprite.pixel_size, 0)))
			print("  %s pose %s dir %d drawn %.2f m, camera %.1f m away, %.0f px tall on screen" % [label, node.get("_pose_name"), direction, float(node.get("_pose_profile")[direction]) * sprite.pixel_size, cam.global_position.distance_to(player.global_position), on_screen])
	var path := out_dir.path_join(label + ".png")
	image.save_png(path)
	print("SHOT ", path)
