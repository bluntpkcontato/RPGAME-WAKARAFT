extends SceneTree
## Fotos do Arcanista de fogo no jogo (precisa de janela):
##   godot --path . --script res://tests/fire_mage_capture.gd -- <pasta>

const GameData = preload("res://scripts/game/game_data.gd")
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(_out)
	var only: String = args[1] if args.size() > 1 else ""      # um poder só, com medida de FPS
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud._go_to(3)
	hud.hero_select.select_class("arcanist")
	await create_timer(0.4).timeout
	hud.hero_select.select_element("fire")
	await create_timer(0.4).timeout
	await _shot("0_criador")
	hud._new_style = "fire"
	hud.name_input.text = "Brasa"
	hud.port_input.text = "57837"
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 90000
	director.power_bar[1] = ["meteor", "breath", "mantle", "flamering", "firewall"]
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	player.global_position = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	await create_timer(2.0).timeout
	var wolves: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while wolves.size() < 3:
		await process_frame
		wolves = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	var aim := Vector3.RIGHT
	for i in 3:
		wolves[i].set_physics_process(false)
		wolves[i].set("max_health", 90000.0)
		wolves[i].set("health", 90000.0)
		wolves[i].global_position = WorldTerrain.snap(player.global_position + aim * 4.0 + Vector3(i * 0.6, 0, (i - 1) * 1.6))
	await create_timer(0.3).timeout
	var spot: Vector3 = wolves[1].global_position
	for step in 3:
		player.call("_rpc_action", "cast", step)
		director.call("resolve_attack", player, step, player.global_position, aim, spot + Vector3(0, 0.8, 0))
		await create_timer(0.16 if step < 2 else 0.3).timeout
	await _shot("1_ataque")
	await create_timer(0.9).timeout
	var powers: Array = GameData.class_powers("arcanist", "fire")
	var when := {"meteor": [0.42, 0.72, 1.5], "breath": [0.45, 0.9], "mantle": [0.9, 2.2], "flamering": [0.5, 0.68], "firewall": [0.6, 1.8]}
	for i in powers.size():
		var power: Dictionary = powers[i]
		if not only.is_empty() and only != power["id"]:
			continue
		var before := await _fps()
		player.set("mana", 999.0)
		player.call("_rpc_action", "power", i)
		director.get_node("Powers").call("_cast", power, player, 1, aim, spot, Vector3.ZERO)
		var passed := 0.0
		for t: float in when[power["id"]]:
			await create_timer(t - passed).timeout
			await _shot("%d_%s_%s" % [i + 2, power["id"], str(t)])
			passed = t
		if not only.is_empty():
			print("FPS antes %.0f, durante %s %.0f" % [before, only, await _fps()])
			quit()
			return
		await create_timer(maxf(float(power.get("duration", 1.5)) - passed, 0.0) + 1.0).timeout
	for w: Node3D in wolves:
		for i in 3:
			director.call("_mark_enemy", w, player)
	await create_timer(0.2).timeout
	await _shot("7_brasas")
	player.global_position = WorldTerrain.snap(wolves[1].global_position + Vector3(-1.5, 0, 0)) + Vector3.UP * 0.1
	await create_timer(0.5).timeout
	player.set("mana", 999.0)
	director.call("resolve_special", player, player.global_position, aim)
	await create_timer(0.16).timeout
	await _shot("8_combustao")
	await create_timer(1.0).timeout
	for i in 3:
		director.call("_mark_enemy", wolves[1], player)
	director.call("_hit_enemy", wolves[1], 999999.0, player, Vector3.ZERO)
	await create_timer(0.24).timeout
	await _shot("9_explosao")
	player.global_position = GameData.HEARTH_POS + Vector3(2.2, 0.2, 0)
	await create_timer(0.6).timeout
	director.stash["essence"] = 20
	var win: Node = get_first_node_in_group("talent_window")
	win.call("open_for", player, director)
	win.call("show_page", 2)
	await create_timer(0.4).timeout
	await _shot("10_troca")
	print("FOTOS OK")
	quit()


func _fps() -> float:
	var start := Time.get_ticks_usec()
	for i in 20:
		await process_frame
	return 20000000.0 / (Time.get_ticks_usec() - start)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))
