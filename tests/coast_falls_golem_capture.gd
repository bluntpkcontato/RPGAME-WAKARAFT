extends SceneTree
## Fotos no jogo real: praia, cachoeira e a Sentinela (golem das runas) lutando.
## godot --path . --script res://tests/coast_falls_golem_capture.gd -- <pasta>
## Rode em janela (em headless a captura trava).

var _out := "res://docs/art/biomes/after"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = "res://docs/art/biomes/" + args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var temp := OS.get_environment("TEMP")
	if not temp.is_empty():
		director.set("save_path", temp.path_join("biome-capture-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57471"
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
	var only_golem := args.size() > 1 and args[1] == "golem"
	for shot: Array in ([] if only_golem else [
		["01_praia_oeste", Vector3(-120, 0, 296), 18.0],
		["02_praia_porto_oeste", Vector3(-42, 0, 300), 18.0],
		["03_praia_leste", Vector3(90, 0, 300), 18.0],
		["04_dunas_longe", Vector3(-170, 0, 300), 40.0],
		["04b_beira_do_mar", Vector3(-150, 0, WorldTerrain.coast_z(-150) - 6.0), 26.0],
		["05_cachoeira", Vector3(-30, 0, -176), 22.0],
		["06_cachoeira_poco", Vector3(-58, 0, -168), 22.0],
	]):
		await _place(player, rig, director, shot[1], shot[2])
		await frames(70)
		await _shoot(shot[0])
	# Golem das runas lutando: o herói parado, a Sentinela vem e golpeia.
	var arena := Vector3(-70, 0, 150)
	await _place(player, rig, director, arena, 10.0)
	player.set("max_health", 99999.0)
	player.set("health", 99999.0)
	var golem: Node3D = director.call("spawn_waystone_guardian", WorldTerrain.snap(arena + Vector3(-1.5, 0, -4.5)))
	print("GOLEM level=", golem.get("level"), " hp=", golem.get("max_health"))
	await frames(30)
	# Câmera no golem, perto, para ver o modelo e os golpes.
	rig.set("_user_zoom", 8.0)
	rig.call("set_target", golem, true)
	for i in 10:
		await create_timer(0.32).timeout
		_keep_alone(director, golem, player)
		await _shoot("07_golem_%d" % i)
	if is_instance_valid(golem) and not only_golem:
		golem.call("take_damage", float(golem.get("max_health")) * 0.6, player)
		for i in 6:
			await create_timer(0.3).timeout
			_keep_alone(director, golem, player)
			await _shoot("08_golem_furia_%d" % i)
		golem.call("take_damage", float(golem.get("max_health")) * 2.0, player)
		for i in 6:
			await create_timer(0.3).timeout
			await _shoot("09_golem_morte_%d" % i)
	hud.leave_button.pressed.emit()
	await frames(3)
	quit()


func _keep_alone(director: Node, golem: Node3D, player: Node) -> void:
	player.set("health", 99999.0)
	for enemy in director.call("get_enemies"):
		if enemy != golem:
			enemy.queue_free()


func _place(player: CharacterBody3D, rig: Node, director: Node, at: Vector3, zoom: float) -> void:
	player.global_position = WorldTerrain.snap(at, 0.1)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	rig.set("_user_zoom", zoom)
	rig.call("set_target", player, true)
	for enemy in director.call("get_enemies"):
		enemy.queue_free()
	await frames(2)


func _shoot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("SHOT ", shot_name, " fps=", Engine.get_frames_per_second(), " draws=",
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


func frames(count: int) -> void:
	for i in count:
		await process_frame
