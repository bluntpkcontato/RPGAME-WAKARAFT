extends SceneTree
## Fotos de lugares do mapa com câmera livre, sem interface nem jogador na frente.
##   godot --path . --script res://tests/place_capture.gd -- <pasta> nome,x,z,dx,altura,dz ...   (câmera em x+dx, z+dz, olhando para x,z)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	create_timer(100).timeout.connect(func() -> void: quit(2))
	DirAccess.make_dir_recursive_absolute(args[0])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").host_game(47592, "Foto", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.0).timeout
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	current_scene.add_child(cam)
	(current_scene.get_node("CameraRig") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	for spec: String in args.slice(1):
		var part := spec.split(",")
		var at := WorldTerrain.snap(Vector3(float(part[1]), 0, float(part[2])))
		var eye := at + Vector3(float(part[3]), float(part[4]), float(part[5]))
		player.global_position = WorldTerrain.snap(Vector3(at.x + 5.0, 0, at.z + 5.0)) + Vector3.UP * 0.1
		player.visible = false
		for i in 14:
			cam.look_at_from_position(eye, at + Vector3.UP * 0.9)
			cam.make_current()
			for layer in current_scene.get_node("Interface").get_children():
				layer.set("visible", false)
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join(part[0] + ".png"))
		print("SHOT ", part[0])
	quit()
