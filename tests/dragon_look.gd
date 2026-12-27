extends SceneTree
## Fotos de lado do dragão em movimento (arrancada, corrida, curva, virando parado, ronda, pouso) para conferir peso e patas.
##   godot --path . --script res://tests/dragon_look.gd -- <pasta> [frost_dragon]

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(120).timeout.connect(func() -> void: quit(2))
	var out: String = OS.get_cmdline_user_args()[0]
	var kind: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "red_dragon"
	root.size = Vector2i(960, 600)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	root.get_node("NetworkManager").host_game(47799, "Haldor", {"class": "guardian"})
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var lair := WorldTerrain.snap(Vector3(-14, 0, 234))
	p.global_position = lair + Vector3(0, 0.2, 18)
	p.max_health = 1e6
	p.health = 1e6
	await create_timer(2.5).timeout
	var mob: Variant = null
	for e: Variant in get_nodes_in_group("enemies"):
		if e.kind == "red_dragon":
			mob = e
		elif e.global_position.distance_to(lair) < 40.0:
			e.queue_free()
	if kind != "red_dragon":
		mob.queue_free()
		await process_frame
		mob = d._spawn_creature(kind, lair)
	mob._fly_rest = 999.0
	mob._attack_cd = 999.0
	mob.global_position = WorldTerrain.snap(lair + Vector3(0, 0, -9))
	mob.rotation.y = PI
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	await create_timer(0.6).timeout
	var plan := [["corrida", Vector3(0, 0, 16), 2.2, 12], ["curva", Vector3(-13, 0, 4), 2.4, 12], ["perto", Vector3(-6, 0, 0), 2.4, 12], ["ronda", Vector3(-6, 0, 0), 2.4, 12], ["mordida", Vector3(-6, 0, 0), 1.6, 12]]
	for part: Array in plan:
		p.global_position = WorldTerrain.snap(lair + part[1]) + Vector3.UP * 0.1
		if part[0] == "ronda":
			mob._prowl = 3.0
		if part[0] == "mordida":
			mob._begin_attack(mob.data["attacks"][0], p.global_position - mob.global_position)
		var sheet := Image.create(4 * 480, 3 * 300, false, Image.FORMAT_RGB8)
		var side := Vector3(-1, 0, 0) if part[0] in ["corrida"] else Vector3(0, 0, 1)
		for i in int(part[3]):
			var until := Time.get_ticks_msec() + int(float(part[2]) * 1000.0 / float(part[3]))
			while Time.get_ticks_msec() < until:
				mob._attack_cd = 999.0
				p.health = 1e6
				var eye: Vector3 = mob.global_position + side * 10.5 + Vector3.UP * 2.6
				eye.y = maxf(eye.y, WorldTerrain.height_at(eye.x, eye.z) + 1.0)
				cam.global_position = eye
				cam.look_at(mob.global_position + Vector3.UP * 1.7)
				cam.make_current()
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(480, 300)
			sheet.blit_rect(img, Rect2i(0, 0, 480, 300), Vector2i(i % 4 * 480, i / 4 * 300))
		sheet.save_png(out + "/" + part[0] + ".png")
	quit()
