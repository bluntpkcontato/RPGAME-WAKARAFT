extends SceneTree
## Fixed cameras, independent of real mouse movement. Day / dusk, action / iso.
## godot --path . --script res://tests/vegetation_capture.gd

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57468"
	hud.start_host()
	await frames(10)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var out := "res://docs/art/vegetation/final"
	DirAccess.make_dir_recursive_absolute(out)
	for shot: Array in [
		["01_camp", Vector3(-1, 0.1, 6), false],
		["02_grove", Vector3(12, 0.1, 30), false],
		["03_ruins", Vector3(22, 0.1, 100), false],
		["04_forest_action", Vector3(12, 0.1, 30), true],
	]:
		player.global_position = shot[1]
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		rig.set("_action_yaw", 0.78)
		rig.set("_action_pitch", -0.34)
		rig.call("set_action_camera", shot[2])
		rig.call("set_target", player, true)
		for enemy in director.call("get_enemies"):
			enemy.queue_free()
		await frames(80)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(shot[0] + ".png"))
		print("Captured ", shot[0], " | draw calls: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	hud.leave_button.pressed.emit()
	await frames(3)
	quit()

func frames(count: int) -> void:
	for i in count:
		await process_frame
