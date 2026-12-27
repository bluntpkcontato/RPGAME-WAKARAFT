extends SceneTree
## Fotos do Guardião de duas espadas no jogo (precisa de janela):
##   godot --path . --script res://tests/dual_blades_capture.gd -- <pasta>

const GameData = preload("res://scripts/game/game_data.gd")
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.hero_select.select_class("guardian")
	hud._on_hero_changed("guardian")
	hud.name_input.text = "Laminas"
	hud.port_input.text = "57839"
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 200000
	director.call("learn_style", 1, "dual")
	director.gear[1] = ["tempered_weapon", "ember_blade", "frost_blade"]
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	player.global_position = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	director.rpc_id(1, "request_equip", "weapon", "ember_blade")
	director.rpc_id(1, "request_equip", "shield", "frost_blade")
	await create_timer(2.0).timeout
	await _shot("0_parado")
	var wolves: Array = []
	for i in 3:
		director.call("_queue_spawn", "wolf", 0.0, 0)
	while wolves.size() < 3:
		await process_frame
		wolves = director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	var aim := Vector3.RIGHT
	var home := player.global_position
	for w: Node3D in wolves:
		w.set_physics_process(false)
		w.set("max_health", 90000.0)
		w.set("health", 90000.0)
	_place(wolves, home, aim, 1.9, 1.1)
	for step in 3:
		player.call("_face", aim, 0.0, true)
		player.call("_rpc_action", "attack", step)
		await create_timer(0.11 if step < 2 else 0.18).timeout
		director.call("resolve_attack", player, step, player.global_position, aim)
		await create_timer(0.05).timeout
		await _shot("1_ataque_%d" % step)
		await create_timer(0.14).timeout
	director.call("add_rhythm", player, 5)
	await create_timer(0.5).timeout
	await _shot("2_ritmo_cheio")
	var powers: Array = GameData.class_powers("guardian", "dual")
	var when := {"crosscut": [0.24, 0.3], "bladestep": [0.16, 0.26], "cyclone": [0.4, 0.95], "bladethrow": [0.4, 0.55, 0.85], "bladedance": [0.32, 0.55, 0.8]}
	for i in powers.size():
		var power: Dictionary = powers[i]
		player.global_position = home
		_place(wolves, home, aim, 2.2 if power["id"] in ["crosscut", "cyclone"] else 4.6 if power["id"] == "bladethrow" else 3.4, 0.4 if power["id"] == "bladestep" else 1.8)
		for w: Node3D in wolves:
			for k in 3:
				director.call("_mark_enemy", w, player)
		player.set("mana", 999.0)
		player.set("max_mana", 999.0)
		player.call("_face", aim, 0.0, true)
		await create_timer(0.5).timeout
		director.get_node("Powers").rpc_id(1, "request", i, aim, wolves[1].global_position)
		var passed := 0.0
		for t: float in when[power["id"]]:
			await create_timer(t - passed).timeout
			await _shot("%d_%s_%s" % [i + 3, power["id"], str(t)])
			passed = t
		await create_timer(1.6).timeout
	player.global_position = home
	_place(wolves, home, aim, 1.9, 1.4)
	player.call("_face", aim, 0.0, true)
	await create_timer(0.4).timeout
	director.call("resolve_special", player, home, aim)
	player.call("_rpc_action", "special", 0)
	await create_timer(0.12).timeout
	await _shot("8_rompante")
	await create_timer(1.0).timeout
	player.parry_cooldown = 0.0
	player.call("_try_parry")
	player.call("_face", aim, 0.0, true)
	await create_timer(0.16).timeout
	await _shot("9_guarda")
	player.call("deal_damage_from_server", 10.0, wolves[1].global_position, 0.0, wolves[1])
	await create_timer(0.14).timeout
	await _shot("9_contra_corte")
	await create_timer(1.0).timeout
	Input.action_press("move_right")
	await create_timer(0.7).timeout
	await _shot("10_correndo")
	Input.action_release("move_right")
	await create_timer(0.4).timeout
	var bag: Node = current_scene.find_child("InventoryPanel", true, false)
	if bag == null:
		for n: Node in root.find_children("*", "Control", true, false):
			if n.get_script() != null and str(n.get_script().resource_path).ends_with("inventory_panel.gd"):
				bag = n
	if bag != null:
		bag.call("open_for", player, director)

		await create_timer(0.4).timeout
		bag.call("_show_strip", "shield")
		await create_timer(0.6).timeout
		await _shot("11_mochila")
	print("FOTOS OK")
	quit()


func _place(wolves: Array, home: Vector3, aim: Vector3, ahead: float, side: float) -> void:
	for i in 3:
		wolves[i].global_position = WorldTerrain.snap(home + aim * (ahead + (0.9 * i if side < 1.0 else 0.0)) + Vector3(0, 0, (i - 1) * side))


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))
