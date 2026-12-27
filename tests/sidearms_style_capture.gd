extends SceneTree
## Fotos do Patrulheiro de armas duplas no jogo (precisa de janela):
##   godot --path . --script res://tests/sidearms_style_capture.gd -- <pasta> [arma] [poderes | id de um poder]
## Com o terceiro valor pula os tiros comuns e a mochila, para a foto caber em um minuto.

const GameData = preload("res://scripts/game/game_data.gd")
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var weapon: String = args[1] if args.size() > 1 else "gilded_pistol"
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.hero_select.select_class("ranger")
	hud._on_hero_changed("ranger")
	hud.name_input.text = "Garrucha"
	hud.port_input.text = "5784%d" % (weapon.length() % 10)
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 200000
	director.call("learn_style", 1, "guns")
	director.gear[1] = ["thorn_bow", "gilded_pistol", "flare_pistol", "briar_handbow", "bronze_handbow"]
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	player.global_position = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	director.rpc_id(1, "request_equip", "weapon", weapon)
	await create_timer(1.5).timeout
	await _shot("0_parado")
	var foes: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while foes.size() < 3:
		await process_frame
		foes = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	var aim := Vector3.RIGHT
	var home := player.global_position
	for w: Node3D in foes:
		w.set_physics_process(false)
		w.set("max_health", 90000.0)
		w.set("health", 90000.0)
	_place(foes, home, aim, 4.5, 1.8)
	player.set("locked_target", foes[1])
	player.set("_lock_held", true)
	var only_powers := args.size() > 2
	Engine.time_scale = 0.3
	for i in 1 if only_powers else 3:
		player.call("_try_attack")
		await create_timer(0.1 if weapon.ends_with("pistol") else 0.07).timeout
		await _shot("1_tiro_%d" % i)
		await create_timer(0.35).timeout
	Engine.time_scale = 1.0
	if only_powers:
		await _powers(director, player, foes, home, aim, args[2])
		quit()
		return
	Input.action_press("move_forward")
	await create_timer(0.35).timeout
	player.call("_try_attack")
	await create_timer(0.11).timeout
	await _shot("2_tiro_andando")
	Input.action_release("move_forward")
	await create_timer(0.3).timeout
	player.call("_press_reload")
	await create_timer(0.35).timeout
	await _shot("3_recarga_a")
	await _until(func() -> bool: return player.reload_left < 0.5)
	await _shot("3_recarga_b")
	player.set("_reload_asked", 0.0)
	player.call("_press_reload")
	await create_timer(0.08).timeout
	await _shot("3_recarga_c")
	await create_timer(0.3).timeout
	player.call("_try_attack")
	await create_timer(0.11).timeout
	await _shot("4_tiro_carregado")
	await _powers(director, player, foes, home, aim)
	Engine.time_scale = 1.0
	player.global_position = home
	_place(foes, home, aim, 4.0, 1.8)
	for w: Node3D in foes:
		for k in 3:
			director.call("_mark_enemy", w, player)
	player.call("_try_special")
	await create_timer(0.28).timeout
	await _shot("10_marcados")
	await create_timer(1.0).timeout
	for w: Node in foes:
		w.queue_free()
	Input.action_press("move_right")
	await create_timer(0.7).timeout
	await _shot("11_correndo")
	Input.action_release("move_right")
	await create_timer(0.3).timeout
	for n: Node in root.find_children("*", "Control", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("inventory_panel.gd"):
			n.call("open_for", player, director)
			await create_timer(0.4).timeout
			n.call("_show_strip", "weapon")
			await create_timer(0.5).timeout
			await _shot("12_mochila")
			break
	print("FOTOS OK fps=", Engine.get_frames_per_second())
	quit()


func _powers(director: Node, player: Node3D, foes: Array, home: Vector3, aim: Vector3, only := "poderes") -> void:
	Engine.time_scale = 0.4
	var powers: Array = GameData.class_powers("ranger", "guns")
	var when := {"doubletap": [0.24, 0.38], "ricochet": [0.26, 0.42], "crossfire": [0.2, 0.36], "breakshot": [0.26, 0.38], "deathspin": [0.35, 0.8]}
	for i in powers.size():
		var power: Dictionary = powers[i]
		if only != "poderes" and only != power["id"]:
			continue
		player.global_position = home
		if power["id"] in ["crossfire", "deathspin"]:
			for k in 3:
				foes[k].global_position = WorldTerrain.snap(home + aim.rotated(Vector3.UP, [1.4, -1.5, 3.0][k]) * 3.4 + aim * 1.0)
		else:
			_place(foes, home, aim, 2.8 if power["id"] == "breakshot" else 4.5, 1.6)
		player.set("max_mana", 999.0)
		player.set("mana", 999.0)
		player.call("_face", aim, 0.0, true)
		await create_timer(0.4).timeout
		director.get_node("Powers").rpc_id(1, "request", i, aim, foes[1].global_position)
		var passed := 0.0
		for t: float in when[power["id"]]:
			await create_timer(t - passed).timeout
			await _shot("%d_%s_%s" % [i + 5, power["id"], str(t)])
			passed = t
		await create_timer(1.0).timeout


func _until(pred: Callable) -> void:
	var limit := Time.get_ticks_msec() + 3000
	while not pred.call() and Time.get_ticks_msec() < limit:
		await process_frame


func _place(foes: Array, home: Vector3, aim: Vector3, ahead: float, side: float) -> void:
	for i in 3:
		foes[i].global_position = WorldTerrain.snap(home + aim * ahead + Vector3(0, 0, (i - 1) * side))


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(label + ".jpg"), 0.92)
