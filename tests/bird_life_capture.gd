extends SceneTree
## Fotos dos pássaros no jogo real, em janela.
## godot --path . --script res://tests/bird_life_capture.gd -- <pasta absoluta> [vila porto mata]

var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var only := args.slice(1)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Haldor"
	hud.port_input.text = str(57484 + (absi(hash(str(only))) % 90))
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	var life: Node3D = current_scene.find_child("BirdLife", true, false)
	var mata: Vector3 = Vector3.ZERO
	for c: Object in life.colonies:
		if c.kind == "jay" and (mata == Vector3.ZERO or c.center.length() < mata.length()):
			mata = c.center
	for place: Array in [["vila", Vector3(-197, 0, 11.5)], ["porto", Vector3(18, 0, 304)], ["mata", mata + Vector3(4, 0, 6)]]:
		if not only.is_empty() and not place[0] in only:
			continue
		for hour: Array in [["manha", "day", 0.12], ["noite", "night", 0.5]]:
			director.set("phase", hour[1])
			director.set("phase_time", float(director.get("phase_length")) * float(hour[2]))
			player.global_position = WorldTerrain.snap(place[1], 0.1)
			player.reset_physics_interpolation()
			player.set("health", 99999.0)
			rig.set("_user_zoom", 22.0)
			rig.call("set_target", player, true)
			await create_timer(1.0).timeout
			for c: Object in life.colonies:
				c.awake = false      # recomeça já na rotina desta hora
			await create_timer(2.5).timeout
			for foe in director.call("get_enemies"):
				foe.queue_free()
			await _shoot("%s_%s" % [place[0], hour[0]])
			if hour[0] == "manha":
				rig.set("_user_zoom", 38.0)
				await create_timer(1.0).timeout
				await _shoot("%s_longe" % place[0])
		# Custo: liga e desliga os pássaros na mesma cena, alternando.
		var ms := [0.0, 0.0]
		for turn in 6:
			life.visible = turn % 2 == 0
			life.set_process(life.visible)
			for i in 6:
				await process_frame
			var began := Time.get_ticks_usec()
			for i in 40:
				await process_frame
			ms[turn % 2] += (Time.get_ticks_usec() - began) / 40000.0 / 3.0
		life.visible = true
		life.set_process(true)
		print("CUSTO ", place[0], " com=%.1f ms sem=%.1f ms" % ms)
		# De perto: câmera própria ao lado de quem está pousado e de quem voa.
		director.set("phase", "day")
		director.set("phase_time", float(director.get("phase_length")) * 0.12)
		await process_frame
		await process_frame
		for c: Object in life.colonies:
			c.awake = false
		await create_timer(1.5).timeout
		var near: Object = null
		for c: Object in life.colonies:
			if c.awake and (near == null or c.center.distance_to(player.global_position) < near.center.distance_to(player.global_position)):
				near = c
		var cam := Camera3D.new()
		cam.fov = 35.0
		current_scene.add_child(cam)
		cam.make_current()
		for pose: int in [0, 1, 2]:
			for n in 2:
				var pick: Object = null
				if pose == 2:
					near.outing = 0.0
					await create_timer(2.2).timeout
				var wanted: Array = near.birds.filter(func(b: Object) -> bool: return b.state == pose or (pose == 2 and b.state == 3))
				if wanted.is_empty():
					print("sem pássaro na pose ", pose)
					continue
				pick = wanted[n % wanted.size()]
				for i in 6:
					var side := Basis(Vector3.UP, float(pick.yaw) + (0.9 if n == 0 else 2.3)) * Vector3(0, 0, -1)
					cam.global_position = pick.pos + side * (2.4 if pose != 2 else 4.0) + Vector3(0, 1.1, 0)
					cam.look_at(pick.pos + Vector3(0, 0.25 if pose != 2 else 0.0, 0))
					await process_frame
				await _shoot("%s_perto_%s_%d" % [place[0], ["poleiro", "chao", "voo"][pose], n])
		cam.queue_free()
		rig.get_viewport().get_camera_3d()
		for node: Camera3D in rig.find_children("*", "Camera3D", true, false):
			node.make_current()
	quit()


func _shoot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))
	print("SHOT ", shot, " fps=", Engine.get_frames_per_second())
