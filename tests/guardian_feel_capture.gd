extends SceneTree
## Fotos dos golpes e poderes do Guardião encostando nos inimigos (precisa de janela):
##   godot --path . --script res://tests/guardian_feel_capture.gd -- <pasta>
## Usa o caminho real do jogo: _try_attack e _cast com deslocamento.

const GameData = preload("res://scripts/game/game_data.gd")
var _out := ""


func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud._go_to(3)
	hud.hero_select.select_class("guardian")
	await create_timer(0.3).timeout
	hud.name_input.text = "Golpe"
	hud.port_input.text = "57377"
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 90000
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	var home := WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	player.global_position = home
	await create_timer(1.6).timeout
	var aim := Vector3(1, 0, -0.35).normalized()
	var foes: Array = []
	for kind in ["wolf", "goblin", "tiger"]:
		var foe: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(home + aim * 2.0))
		foe.set_physics_process(false)
		foe.set("max_health", 90000.0)
		foe.set("health", 90000.0)
		foes.append(foe)
	await create_timer(0.7).timeout
	var place := func(dist: float) -> void:
		for i in 3:
			var foe: Node3D = foes[i]
			foe.global_position = WorldTerrain.snap(home + aim.rotated(Vector3.UP, (i - 1) * 0.75) * (dist + (0.5 if i == 2 else 0.0)))
			foe.rotation.y = atan2(aim.x, aim.z)
	place.call(1.7)
	player.set("locked_target", foes[1])
	for step in 3:
		player.set("attack_cooldown", 0.0)
		player.set("_combo_step", step)
		player.set("_combo_timer", 1.0)
		player.call("_try_attack")
		var contact := float(GameData.CLASSES["guardian"]["basic"]["steps"][step]["contact"])
		await create_timer(contact + 0.03).timeout
		await _shot("golpe%d_a" % (step + 1))
		await create_timer(0.05).timeout
		await _shot("golpe%d_b" % (step + 1))
		await create_timer(0.03).timeout
		await _shot("golpe%d_c" % (step + 1))
		await create_timer(0.9).timeout
		player.global_position = home
	var powers: Array = GameData.class_powers("guardian", "shield")
	var node: Node = director.get_node("Powers")
	for i in powers.size():
		var power: Dictionary = powers[i]
		player.global_position = home
		place.call(4.2 if power["id"] in ["leap", "charge", "judgment"] else 2.2)
		player.call("_face", aim, 0.0, true)
		await create_timer(0.3).timeout
		var spot: Vector3 = foes[1].global_position
		var travel: Vector3 = node.call("_travel", power, home, aim, spot)
		player.set("mana", 999.0)
		player.call("_rpc_action", "power", i)
		if power.has("move"):
			var move: Dictionary = power["move"]
			player.set("_power_move", travel)
			player.set("_power_move_wait", float(move["at"]))
			player.set("_power_move_time", float(move["time"]))
			player.set("_power_move_left", float(move["time"]))
		node.call("_cast", power, player, 1, aim, spot, travel)
		var land := float(power["delay"]) + (0.18 if power["id"] == "charge" else 0.0)
		await create_timer(land + 0.04).timeout
		await _shot("poder%d_%s_a" % [i, power["id"]])
		await create_timer(0.1).timeout
		await _shot("poder%d_%s_b" % [i, power["id"]])
		await create_timer(1.6).timeout
	print("FOTOS OK")
	quit()


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))
