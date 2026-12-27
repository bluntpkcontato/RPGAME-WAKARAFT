extends SceneTree

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Ruins = preload("res://scripts/world/waystone_ruins.gd")

var _failures := 0
var _capture := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_capture = args[0]
	await _run()
	print("PROGRESSION ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var survival := director.get_node("Survival")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var game_hud := current_scene.get_node("Interface/GameHud")
	var inventory := game_hud.get_node("Inventory") as Control
	var save := OS.get_environment("TEMP").path_join("ecos-progression-%d.save" % OS.get_process_id())
	director.set("save_path", save)
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Lina"
	hud.port_input.text = "57432"
	hud.start_host()
	await _frames(10)
	var player := current_scene.get_node_or_null("Players/1") as PlayerController
	_expect(player != null and player.class_id == "ranger", "The real lobby starts a Ranger")
	if player == null:
		return
	var visuals := player.avatar.get_node("ModularHero")
	var clips: Dictionary = visuals.get("_resolved_clips")
	_expect(clips.get("dodge_roll") == "Trail_Roll" and clips.get("dodge_dash") == "Dodge_Forward", "Godot uses different Blender clips for rolls and shield dashes")

	var stash: Dictionary = director.get("stash")
	for key: String in ["fiber", "hide", "leather", "wood", "stone", "essence"]:
		stash[key] = 25
	stash["fruit"] = 25
	var camp := Vector3(17, 0, 35.6)
	_move(player, camp + Vector3(0, 0.08, 2.0))
	await _frames(5)
	director.rpc_id(1, "request_campfire", camp)
	await _frames(4)
	var menu := game_hud.get_node("CraftMenu")
	menu.call("open_for", player)
	var recipe := Data.RECIPE_ORDER.find("health_potion")
	_expect(menu.call("craft", recipe) and menu.call("craft", recipe), "The campfire brews repeatable healing potions")
	var back: Vector3 = player.global_position
	_at_smith(player)
	director.rpc_id(1, "request_craft", "leather_armor")
	await process_frame
	await process_frame
	player.global_position = back
	menu.call("set_open", false)
	var needs: Dictionary = survival.call("status", 1)
	_expect(needs["health_potion"] == 7 and stash["fruit"] == 21 and stash["essence"] == 23, "Crafting pays the shared stash and puts the potions in the personal bag")
	_expect(director.call("armor_tier", 1) == 1, "New leather equips as an upgrade")
	director.rpc_id(1, "request_equip_armor", 3)
	_expect(director.call("armor_tier", 1) == 1, "A player can only equip owned armor")
	_key(KEY_I)
	await _frames(4)
	_expect(inventory.visible and player.inventory_open, "I opens the actual backpack UI")
	var armor: Array = inventory.get("_armor_buttons")
	armor[0].pressed.emit()
	await _frames(3)
	_expect(director.call("armor_tier", 1) == 0 and player.max_health == 105.0, "Choosing clothes updates the visual slot and health")
	armor[1].pressed.emit()
	await _frames(3)
	_expect(player.max_health == 130.0, "Re-equipping leather recalculates the health bonus")
	_key(KEY_I)
	await _frames(4)
	_expect(not inventory.visible and not player.inventory_open, "Closing the bag restores character input")
	player.health = 62.0
	_key(KEY_H)
	await _frames(4)
	_expect(is_equal_approx(player.health, 104.0) and needs["health_potion"] == 6, "H consumes a single potion and heals 42")
	_move(player, Data.HEARTH_POS + Vector3(0, 0.08, 1.9))
	survival.rpc_id(1, "request_learn_technique")
	_expect(not needs["technique"], "The campfire waits until the ruins are restored")

	if not _capture.is_empty():
		director.set("phase_time", float(director.get("phase_length")) * 0.64)
		await create_timer(3.1).timeout
	var ruin := current_scene.get_node("Frontier/Waystone") as Ruins
	for path: String in ["West", "East", "Altar"]:
		var focus := ruin.get_node(path) as Node3D
		_move(player, focus.global_position + Vector3(0, 0.08, -1.25))
		focus.rpc_id(1, "request_use")
	_expect(ruin.stage == Ruins.Stage.FIGHTING, "Two runes and the altar awaken the Sentinel")
	var sentinel: Node3D = ruin.get("_guardian")
	if not is_instance_valid(sentinel):
		return
	_move(player, ruin.global_position + Vector3(1.8, 0.08, -2.2))
	if not _capture.is_empty():
		var camera := current_scene.get_node("CameraRig")
		camera.set("exploration_size", 9.0)
		camera.call("set_target", player, true)
		await create_timer(0.68).timeout
		player.call("_face", Vector3(1.0, 0, -0.2).normalized(), 0.0, true)
		await _evade()
		await _frames(9)
		await _save_image(_capture.get_basename() + "-rolagem.png")
		camera.set("exploration_size", 19.0)
		await _frames(55)
		_move(player, ruin.global_position + Vector3(1.8, 0.08, -2.2))
	await _fight(player, sentinel, ruin)
	_expect(ruin.stage == Ruins.Stage.REWARD and player.is_alive(), "The Ranger beats the Sentinel through normal attacks and timed rolls")
	if ruin.stage != Ruins.Stage.REWARD:
		return
	var altar := ruin.get_node("Altar") as Node3D
	_move(player, altar.global_position + Vector3(0, 0.08, -1.2))
	altar.rpc_id(1, "request_use")
	survival.rpc_id(1, "request_learn_technique")
	_expect(not needs["technique"], "The group reward still requires returning to the campfire to learn")
	_move(player, Data.HEARTH_POS + Vector3(0, 0.08, 1.9))
	_key(KEY_I)
	await _frames(3)
	var learn: Button = inventory.get("_learn")
	_expect(inventory.visible and not learn.disabled, "The backpack offers training by the campfire after restoring the ruins")
	learn.pressed.emit()
	await _frames(6)
	_expect(needs["technique"], "The normal backpack action learns the Ranger's technique")
	if not _capture.is_empty():
		current_scene.get_node("CameraRig").call("set_target", player, true)
		await create_timer(0.45).timeout
		await _save_image(_capture)
	_key(KEY_I)
	await _frames(3)
	_move(player, Vector3(84, 0.08, -8))
	var wolf: Node3D = director.call("_spawn_creature", "wolf", Vector3(94, 0, -8))
	await _frames(4)
	player.call("_face", Vector3.RIGHT, 0.0, true)
	player.technique_window = 0.0
	_key(KEY_T)
	await _frames(3)
	_expect(is_zero_approx(player.technique_cooldown), "Return Shot requires a roll")
	await _evade()
	await _frames(26)
	player.call("_face", (wolf.global_position - player.global_position).normalized(), 0.0, true)
	var wolf_hp: float = wolf.get("health")
	_key(KEY_T)
	await _frames(35)
	_expect(player.technique_cooldown > 0.0 and (not is_instance_valid(wolf) or float(wolf.get("health")) < wolf_hp), "The unlocked shot hits an enemy through the normal hotkey")
	_expect(director.call("save_world") == OK, "The normal save stores potion, armor and technique")
	root.get_node("NetworkManager").call("leave_game")
	await _frames(5)
	director.call("prepare_saved_world")
	hud.start_host()
	await _frames(12)
	var restored: Dictionary = survival.call("status", 1)
	_expect(restored["technique"] and restored["health_potion"] == 6 and director.call("armor_tier", 1) == 1, "Reload restores the backpack and class progression")
	root.get_node("NetworkManager").call("leave_game")
	for path: String in [save, save + ".bak", save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _fight(player: PlayerController, target: Node3D, ruin: Ruins) -> void:
	var rolled := false
	Input.action_press("attack")
	for i in 1800:
		await physics_frame
		if not is_instance_valid(target) or not target.call("is_alive") or not player.is_alive():
			break
		var aim := target.global_position - player.global_position
		aim.y = 0.0
		if aim.length() > 12.0:
			_move(player, ruin.global_position + Vector3(1.8, 0.08, -2.2))
		if player.get("_dodge_time") <= 0.0 and aim.length() > 0.05:
			player.call("_face", aim.normalized(), 0.0, true)
		if target.get("state") != "windup":
			rolled = false
			continue
		var attack: Dictionary = target.get("_attack")
		var left := float(attack["windup"]) - float(target.get("_state_time"))
		if not rolled and left <= 0.16 and player.dodge_cooldown <= 0.0:
			player.call("_face", -aim.normalized(), 0.0, true)
			Input.action_press("dodge")
			await physics_frame
			Input.action_release("dodge")
			rolled = true
	Input.action_release("attack")


func _evade() -> void:
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")


func _move(player: PlayerController, at: Vector3) -> void:
	player.global_position = at
	player.reset_physics_interpolation()


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()


func _save_image(path: String) -> void:
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(path) == OK, "Saved a gameplay capture")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _expect(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1


func _at_smith(player: Node3D) -> void:
	var smith := current_scene.find_child("Npc_blacksmith", true, false) as Node3D
	player.global_position = smith.global_position + Vector3(1.2, 0.05, 0)

