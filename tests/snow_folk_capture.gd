extends SceneTree
## Moradores da neve no jogo real: confere nome, chão, vão livre e fotografa cada um.
## godot --path . --script res://tests/snow_folk_capture.gd -- <pasta absoluta>

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", out.path_join("teste-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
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
	hud.visible = false
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var bad := 0
	var folk := current_scene.find_child("SnowFolk", true, false)
	for id: String in preload("res://scripts/game/snow_people.gd").PEOPLE:
		var npc := folk.get_node("Npc_" + id) as Node3D
		var at := npc.global_position
		var side := Vector3(2.3, 0, 0.5)
		player.global_position = WorldTerrain.snap(at + side, 0.3)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		rig.set("_user_zoom", 9.0)
		rig.call("set_target", player, true)
		for i in 24:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.34
		cap.height = 1.4
		q.shape = cap
		q.collision_mask = 1
		q.transform = Transform3D(Basis(), at + Vector3.UP * 1.05)
		q.exclude = [(npc.get_node("ResidentBody") as CollisionObject3D).get_rid()]
		var hits := npc.get_world_3d().direct_space_state.intersect_shape(q, 4)
		var clear := hits.is_empty() and npc.get_node("Model").find_children("*", "AnimationPlayer", true, false).size() == 1
		bad += 0 if clear else 1
		print("%s %s y=%.2f chao=%.2f encostado=%s" % ["PASS" if clear else "FAIL", id, at.y, WorldTerrain.height_at(at.x, at.z), hits.map(func(h: Dictionary) -> String: return str(h["collider"].get_path()))])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("w_%s.png" % id))
	# as coisas do povoado, de longe
	for prop: String in ["Igloo", "Kayak", "FishingHole", "DryingRack"]:
		var thing := folk.find_child(prop, true, false) as Node3D
		player.global_position = WorldTerrain.snap(thing.global_position + Vector3(3.4, 0, 3.4), 0.3)
		player.reset_physics_interpolation()
		rig.set("_user_zoom", 14.0)
		rig.call("set_target", player, true)
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("w_%s.png" % prop))
	print("FPS ", Engine.get_frames_per_second())
	print("SNOW_FOLK ", "PASS" if bad == 0 else "FAIL %d" % bad)
	quit(bad)
