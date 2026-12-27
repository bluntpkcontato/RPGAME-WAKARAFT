extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(90).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47521, "CaravanQA", {"class":"guardian"})
	await physics_frame
	await physics_frame
	var w: Variant = current_scene.get_node("OrchardWagon")
	w.set_physics_process(false)
	var blocks := 0
	var crossings := 0
	var error := 0.0
	var wheel: Node3D = w._wheels[0]
	w._pause = 0
	d.phase = "day"
	for i in 300:
		w._physics_process(1.0/60)
	var roll_error := absf(wheel.rotation.z + w._distance / (0.92 * w.SCALE))
	print("Motion ", w._distance, " roll error ", roll_error)
	var ok: bool = w._distance > 4.0 and roll_error < 0.01
	var last := ""
	for i in ceili(w._road.get_baked_length() * 4):
		var dist := i * 0.25
		w._pose(dist, 0.25)
		if not w._clear(dist):
			var hit: Variant = w.get_world_3d().direct_space_state.intersect_shape(w._query, 1)
			var obstacle := str(hit[0].collider.get_path()) if not hit.is_empty() else "slope"
			if obstacle != last and blocks < 250:
				print("OBSTACLE ", dist, " ", w.global_position, " ", obstacle)
			last = obstacle
			blocks += 1
		if absf(w.global_position.x + 45) < 2.0:
			crossings += 1
			error = maxf(error, absf(w.global_position.y - 0.078))
			error = maxf(error, absf(w.global_position.z - 4.0))
	var angle := wheel.rotation.z
	w._pause = 2
	w._physics_process(0.1)
	ok = ok and is_equal_approx(angle, wheel.rotation.z) and blocks == 0 and crossings >= 28 and error < 0.02
	print("ROAD blocks=", blocks, " deck samples=", crossings, " error=", error, " pass=", ok)
	quit(0 if ok else 1)
