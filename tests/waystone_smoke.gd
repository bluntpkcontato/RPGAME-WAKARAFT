extends SceneTree

const Ruins = preload("res://scripts/world/waystone_ruins.gd")
const Data = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _capture := ""


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_capture = OS.get_cmdline_user_args()[0]
	await _run()
	print("WAYSTONE ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var ruin := current_scene.get_node("Frontier/Waystone") as Ruins
	var save := "user://waystone-smoke-%d.save" % OS.get_process_id()
	var temp := OS.get_environment("TEMP")
	if not temp.is_empty():
		save = temp.path_join(save.get_file())
	director.set("save_path", save)
	hud.name_input.text = "Viajante"
	hud.port_input.text = "57431"
	hud.start_host()
	await _frames(7)
	var player := current_scene.get_node_or_null("Players/1") as PlayerController
	_expect(player != null, "The normal lobby enters the game")
	if player == null:
		return
	var west := ruin.get_node("West") as Node3D
	var east := ruin.get_node("East") as Node3D
	var altar := ruin.get_node("Altar") as Node3D
	west.rpc_id(1, "request_use")
	_expect(ruin.seals == 0, "A remote-position request cannot light a seal")
	_move(player, altar.global_position + Vector3(0, 0.08, -1.2))
	altar.rpc_id(1, "request_use")
	_expect(ruin.stage == Ruins.Stage.SEALED, "The altar requires both seals")
	_expect(not str(director.call("placement_problem", "wall", ruin.global_position, 0.0, player.global_position)).is_empty(), "Construction cannot block the courtyard")
	_move(player, west.global_position + Vector3(0.75, 0.08, -1.2))
	await _frames(5)
	Input.action_press("interact")
	await _frames(57)
	Input.action_release("interact")
	_expect(ruin.seals == 1, "Holding the normal interact action lights a runestone")
	_move(player, east.global_position + Vector3(-1.2, 0.08, 0.8))
	east.rpc_id(1, "request_use")
	_expect(ruin.stage == Ruins.Stage.READY and ruin.seals == 3, "The two runestones unlock the altar")
	if not _capture.is_empty():
		await _render(player, director, ruin, Vector3(-0.7, 0.08, 0.9), _capture)
	_move(player, altar.global_position + Vector3(0, 0.08, -1.2))
	altar.rpc_id(1, "request_use")
	altar.rpc_id(1, "request_use")
	var sentinels := get_nodes_in_group("enemies").filter(func(enemy: Node) -> bool: return enemy.get("kind") == "waystone_sentinel")
	_expect(sentinels.size() == 1 and ruin.stage == Ruins.Stage.FIGHTING, "Repeat altar requests spawn exactly one Sentinel")
	if sentinels.size() != 1:
		return
	var sentinel := sentinels[0] as Node3D
	_expect(is_equal_approx(sentinel.get("max_health"), Data.ENEMIES["waystone_sentinel"]["health"]), "Solo health scales for one participant")
	_expect(ruin.snapshot()["stage"] == Ruins.Stage.READY, "Saving during combat preserves the two seals and allows a rematch")
	if not _capture.is_empty():
		await _render(player, director, ruin, Vector3(2.5, 0.08, 1.95), _capture.get_basename() + "-sentinela.png", 0.62)
	director.call("_enter_phase", "dawn")
	await _frames(4)
	_expect(is_instance_valid(sentinel) and ruin.stage == Ruins.Stage.FIGHTING, "Dawn leaves the sanctuary boss active")
	var hp: float = sentinel.get("max_health")
	sentinel.call("take_damage", hp * 0.61, player)
	sentinel.set("_attack_index", 2)
	_expect(sentinel.call("_next_attack")["radius"] > 5.0, "The weakened Sentinel gains a larger, telegraphed rupture")
	sentinel.call("take_damage", hp, player)
	_expect(ruin.stage == Ruins.Stage.REWARD and not director.get("boss_defeated"), "The Sentinel unlocks its own reward independently of the Troll")
	var stash: Dictionary = director.get("stash")
	var cap: int = director.call("stash_cap")
	var essence := int(stash["essence"])
	stash["crystal"] = cap
	_move(player, altar.global_position + Vector3(0, 0.08, -1.2))
	altar.rpc_id(1, "request_use")
	_expect(ruin.stage == Ruins.Stage.REWARD and int(stash["essence"]) == essence, "A full stash holds the entire offering at the altar")
	stash["crystal"] = 0
	altar.rpc_id(1, "request_use")
	altar.rpc_id(1, "request_use")
	_expect(ruin.stage == Ruins.Stage.RESTORED and stash["crystal"] == 6 and stash["essence"] == essence + 10, "The group receives the complete offering only once")
	_expect(ruin.checkpoint().is_equal_approx(director.call("respawn_point", ruin.global_position)), "Deaths near the ruins use the new checkpoint")
	_expect(Data.HEARTH_POS.is_equal_approx(director.call("respawn_point", Vector3.ZERO)), "Distant deaths keep the normal shelter rules")
	_expect(director.call("save_world") == OK, "The restored ruin serializes to the normal save")
	root.get_node("NetworkManager").call("leave_game")
	await _frames(5)
	_expect(director.call("prepare_saved_world"), "The normal save can be opened again")
	hud.start_host()
	await _frames(9)
	_expect(ruin.stage == Ruins.Stage.RESTORED and director.get("stash")["crystal"] == 6, "The reopened world retains the offering and checkpoint")
	root.get_node("NetworkManager").call("leave_game")
	for path: String in [save, save + ".bak", save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _render(player: PlayerController, director: Node, ruin: Ruins, offset: Vector3, path: String, wait := 4.35) -> void:
	_move(player, ruin.global_position + offset)
	if director.get("phase") != "night":
		director.call("_enter_phase", "night")
		director.set("phase_time", float(director.get("phase_length")) * 0.46)
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(path) == OK, "Gameplay capture saved")


func _move(player: PlayerController, position: Vector3) -> void:
	player.global_position = position
	player.reset_physics_interpolation()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1
