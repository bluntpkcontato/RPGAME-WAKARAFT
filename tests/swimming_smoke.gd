extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func move_frames(action: String, count: int) -> void:
	for i in count:
		Input.action_press(action)
		await physics_frame
	await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud := current_scene.find_child("MultiplayerHud", true, false)
	var port := hud.find_child("PortInput", true, false) as LineEdit
	if port != null:
		port.text = str(7800 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(15)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var player := get_first_node_in_group("players") as PlayerController
	check(player != null, "player spawned")
	if player == null:
		quit(1)
		return
	player.global_position = Vector3(-45, -0.7, 22)
	player.velocity = Vector3.ZERO
	await frames(70)
	check(player.swimming and not player.airborne, "river enters replicated swimming state")
	check(absf(player.global_position.y - (0.046 - 0.85)) < 0.12, "buoyancy holds player at surface")
	var visual := player.avatar.get("_created") as Node3D
	check(visual != null, "swimming uses rigged hero")
	if visual != null:
		var anim: AnimationPlayer = visual.get("anim")
		check(anim.has_animation("Swim") and anim.has_animation("TreadWater"), "swimming clips loaded")
		check(anim.current_animation == "TreadWater", "idle water treading plays")
		for clip in ["StandUp", "JumpAttack", "Battlecry", "Jumping", "MixamoJump", "SwordOutwardSlash", "Gesture_head_nod_yes"]:
			check(anim.has_animation(clip), "imported clip " + clip)
		if anim.has_animation("Swim"):
			check(anim.get_animation("Swim").get_track_count() > 20, "retargeted bone tracks retained")
	await move_frames("move_right", 25)
	await process_frame
	if visual != null:
		check((visual.get("anim") as AnimationPlayer).current_animation == "Swim",
			"moving in water plays swim (clip=%s, velocity=%s, swimming=%s)" % [
			(visual.get("anim") as AnimationPlayer).current_animation, player.velocity, player.swimming])
	Input.action_release("move_right")
	var charges := player.dodge_charges
	var from := player.global_position
	Input.action_press("dodge")
	await move_frames("move_left", 2)
	Input.action_release("dodge")
	check(player.dodge_charges == charges - 1, "swim dash spends one dodge charge")
	check(Vector2(player.velocity.x, player.velocity.z).length() > player.move_speed * 1.4, "swim dash bursts past running speed")
	await move_frames("move_left", 38)
	check(Vector2(player.velocity.x, player.velocity.z).length() < player.move_speed and from.distance_to(player.global_position) > 2.5, "swim dash eases back to swimming (%s, %.2f m)" % [player.velocity, from.distance_to(player.global_position)])
	Input.action_release("move_left")
	if not DisplayServer.get_name() == "headless":
		var camera := current_scene.get_node_or_null("CameraRig")
		if camera != null:
			camera.call("set_target", player, true)
		await frames(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/art/swimming_reflection.png")
	player.global_position = Vector3(-45, 0.16, 4)
	player.velocity = Vector3.ZERO
	await frames(30)
	check(not player.swimming and player.is_on_floor(), "bridge stays walkable above water")
	player.global_position = Vector3(105, -0.7, 52)
	player.velocity = Vector3.ZERO
	await frames(50)
	check(player.swimming, "pond no longer blocked by invisible wall")
	await move_frames("move_right", 330)
	Input.action_release("move_right")
	await frames(25)
	check(not player.swimming and player.is_on_floor(), "swim across shoreline and walk out")
	player.global_position = Vector3(0, 0.15, 3)
	player.velocity = Vector3.ZERO
	await frames(20)
	check(not player.swimming and player.floor_snap_length > 0.0, "dry land restores walking")
	root.get_node("NetworkManager").call("leave_game")
	print("SWIMMING SMOKE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
