extends SceneTree

const GameData = preload("res://scripts/game/game_data.gd")
## Single-player gameplay smoke test: host, harvest, light a campfire, force the night,
## fight and check the warnings, hits and HUD. Pass a folder after "--" to save
## screenshots (needs a window, not --headless):
##   godot --path . --script res://tests/gameplay_smoke.gd -- C:/tmp/shots

const MAIN_SCENE := "res://scenes/world/main.tscn"

var _shots := ""
var _failures: PackedStringArray = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shots = args[0]
	var ok := await _run()
	for failure in _failures:
		push_error(failure)
	print("GAMEPLAY ", "PASS" if ok and _failures.is_empty() else "FAIL")
	quit(0 if ok and _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  ok  ", message)
	else:
		print("  FAIL ", message)
		_failures.append(message)


func _run() -> bool:
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	await _frames(5)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var creator: Control = hud.character_creator
	for field: String in {"race": "orc", "class": "guardian", "hair_color": "copper"}:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		var options: Dictionary = preload("res://scripts/player/character_catalog.gd").OPTIONS[field]
		picker.select(options.keys().find({"race": "orc", "class": "guardian", "hair_color": "copper"}[field]))
		picker.item_selected.emit(picker.selected)
	await _frames(3)
	await _shot("01_lobby")

	hud.name_input.text = "Teste"
	hud.port_input.text = "57411"
	var director: Node = current_scene.get_node("GameDirector")
	director.set("expedition", false)
	hud.start_host()
	var players_root := current_scene.get_node("Players")
	if not await _wait_for(func() -> bool: return players_root.get_child_count() == 1):
		_check(false, "host player spawned")
		return false
	var player: Node3D = players_root.get_child(0)
	await _frames(10)
	_check(director.get("running") and director.get("phase") == "day", "director starts on day 1")
	_check(player.get("class_id") == "guardian" and player.get("race_id") == "orc", "player profile reaches the controller")
	_check(director.call("evaluate_objectives").size() == (GameData.DAYS[0]["objectives"] as Array).size(), "day 1 has its objectives")

	# Harvest the nearest tree.
	var tree: Node3D = null
	var best := INF
	for node: Node in current_scene.get_tree().get_nodes_in_group("resource_nodes"):
		if node.get("resource") == "wood" and not node.get("fallen"):
			var d := (node as Node3D).global_position.distance_to(player.global_position)
			if d < best:
				best = d
				tree = node
	_check(tree != null, "harvestable trees exist")
	var wood_before: int = director.get("stash")["wood"]
	player.global_position = tree.global_position + Vector3(0.9, 0.1, 0.0)
	player.reset_physics_interpolation()
	await _frames(4)
	Input.action_press("interact")
	await create_timer(2.6).timeout
	await _shot("02_chopping")
	Input.action_release("interact")
	await _frames(4)
	var wood_after: int = director.get("stash")["wood"]
	_check(wood_after > wood_before, "holding interact next to a tree adds wood (%d -> %d, orc bonus)" % [wood_before, wood_after])

	# The clearing starts bare: only the campfire, no holograms on the map.
	_check(current_scene.get_node_or_null("StarterClearing/Camp/Shelter") == null, "camp starts without a prebuilt tent")
	var sites: Array = current_scene.get_tree().get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return str(n.name).begins_with("Fire_"))
	_check(sites.size() == 1 , "only the clearing hearth before the players light a fire")

	# B lights a campfire; the stash keeps its fixed cap.
	director.get("stash")["wood"] = 60
	player.global_position = Vector3(-6.5, 0.1, 9.0)
	player.reset_physics_interpolation()
	await _frames(4)
	var attacks_before: float = player.get("attack_cooldown")
	var fire_problem: String = player.call("light_campfire")
	await _frames(8)
	_check(fire_problem.is_empty() and director.get("structures").has("campfire_1") and int(director.get("stash")["wood"]) == 55, "B lights a campfire from the stash (%s)" % fire_problem)
	_check(player.get("attack_cooldown") == attacks_before, "lighting a fire does not swing the weapon")
	var cap := int(director.call("stash_cap"))
	director.get("stash")["wood"] = cap - 1
	director.call("add_resource", "wood", 5, player.global_position)
	_check(int(director.get("stash")["wood"]) == cap, "stash stops at the cap (%d)" % cap)
	# Gear at the village smith.
	director.get("stash").merge({"wood": 60, "stone": 30, "essence": 10, "leather": 8, "fiber": 8, "hide": 8}, true)
	var menu: Control = current_scene.find_child("CraftMenu", true, false)
	_at_smith(player)
	await _frames(4)
	menu.call("open_for", player)
	_check(menu.call("craft", GameData.RECIPE_ORDER.find("stone_axe")), "stone axe crafted at the smith")
	await _frames(4)
	_check(int(director.call("gear_stat", player, "wood_bonus", 0.0)) == 1, "stone axe adds +1 wood per swing")
	var planks_before := int(director.get("stash").get("plank", 0))
	_check(menu.call("craft", GameData.RECIPE_ORDER.find("planks")), "planks are processed at the smith")
	await _frames(6)
	_check(int(director.get("stash").get("plank", 0)) == planks_before + 2, "wood becomes 2 planks in the stash")
	menu.call("set_open", false)
	await _frames(2)
	_check(not player.get("building"), "closing the craft menu frees the player")
	# Day screenshot by the camp.
	player.global_position = Vector3(-1.5, 0.1, 1.0)
	player.reset_physics_interpolation()
	await create_timer(1.0).timeout
	await _shot("04_camp_day")

	# Force the night and let the wave arrive.
	director.call("_enter_phase", "dusk")
	await create_timer(1.0).timeout
	director.call("_enter_phase", "night")
	director.set("phase_time", director.get("phase_length") * 0.7)
	await create_timer(1.5).timeout
	var enemies: Array = director.call("get_enemies")
	_check(enemies.size() >= 3, "night wave spawned %d creatures" % enemies.size())
	await create_timer(3.0).timeout
	await _shot("05_night_wave")

	# Pull one creature to the player and fight it.
	var target: Node3D = null
	for enemy: Node3D in director.call("get_enemies"):
		target = enemy
		break
	if target != null:
		target.global_position = player.global_position + Vector3(0, 0, -3.0)
		var hp_before: float = target.get("health")
		# Face it and attack a few times.
		for i in 6:
			var to_enemy: Vector3 = target.global_position - player.global_position if is_instance_valid(target) else Vector3.FORWARD
			player.get_node("VisualRoot").rotation.y = atan2(-to_enemy.x, -to_enemy.z)
			player.global_position = (target.global_position if is_instance_valid(target) else player.global_position) + Vector3(0, 0, 1.3)
			Input.action_press("attack")
			await create_timer(0.45).timeout
			Input.action_release("attack")
			if i == 2:
				await _shot("06_combat")
		var hp_after: float = target.get("health") if is_instance_valid(target) else 0.0
		_check(hp_after < hp_before, "melee combo damages a creature (%.0f -> %.0f)" % [hp_before, hp_after])

	# Telegraph appears when creatures attack.
	var saw_telegraph := await _wait_for(func() -> bool:
		for child in director.get_children():
			if child.get_script() == preload("res://scripts/combat/telegraph.gd"):
				return true
		return false
	, 8.0)
	_check(saw_telegraph, "creatures show a ground warning before striking")
	await _shot("07_telegraph")

	# Dodge gives invulnerability frames.
	player.set("downed", false)
	player.set("health", player.get("max_health"))
	await create_timer(1.2).timeout
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")
	# Buffered like the special: consumed on the next physics tick.
	var dodged := await _wait_for(func() -> bool: return player.get("_invulnerable") > 0.0, 0.5)
	_check(dodged, "dodge grants invulnerability")
	# Two charges that come back one at a time.
	var full_charges: int = player.get("dodge_charges_max")
	var recharge: float = player.get("dodge_cooldown_max")
	await _wait_for(func() -> bool: return int(player.get("dodge_charges")) == full_charges, recharge * full_charges + 1.0)
	var spent := 0
	for i in full_charges:
		await _wait_for(func() -> bool: return float(player.get("_dodge_time")) <= 0.0, 1.0)
		if player.call("_try_dodge", Vector3.FORWARD):
			spent += 1
	await _wait_for(func() -> bool: return float(player.get("_dodge_time")) <= 0.0, 1.0)
	_check(spent == full_charges and full_charges == 2, "dodge has %d charges back to back" % spent)
	_check(not player.call("_try_dodge", Vector3.FORWARD) and float(player.get("dodge_cooldown")) > 0.0, "no dodge left until a charge returns")
	var one_back := await _wait_for(func() -> bool: return int(player.get("dodge_charges")) == 1, recharge + 0.5)
	_check(one_back and int(player.get("dodge_charges")) == 1 and float(player.get("dodge_cooldown")) == 0.0, "charges return one at a time")
	var both_back := await _wait_for(func() -> bool: return int(player.get("dodge_charges")) == full_charges, recharge + 0.5)
	_check(both_back, "both charges back after two recharges")
	await create_timer(0.6).timeout
	player.set("downed", false)
	player.set("health", player.get("max_health"))
	Input.action_press("special")
	await _frames(2)
	Input.action_release("special")
	# The press is buffered and consumed on a physics tick; headless frames can outrun it.
	var special_used := await _wait_for(func() -> bool: return player.get("special_cooldown") > 0.0, 0.5)
	_check(special_used, "special ability goes on cooldown")
	var pos: Vector3 = player.global_position
	_check(absf(pos.x) < 15.5 and absf(pos.z) < 15.5 and pos.y > -1.0, "player stays inside the arena (%s)" % pos)
	await create_timer(0.3).timeout
	await _shot("08_special")

	# Dawn clears the wave.
	director.call("_enter_phase", "dawn")
	await create_timer(0.5).timeout
	_check(director.call("get_enemies").is_empty(), "dawn burns the remaining creatures")
	await create_timer(3.0).timeout
	await _shot("09_dawn")

	hud.leave_button.pressed.emit()
	await _frames(3)
	return true


func _shot(shot_name: String) -> void:
	if _shots.is_empty():
		return
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shots)
	image.save_png(_shots.path_join(shot_name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_for(condition: Callable, seconds := 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await create_timer(0.05).timeout
	return true


func _at_smith(player: Node3D) -> void:
	var smith := current_scene.find_child("Npc_blacksmith", true, false) as Node3D
	player.global_position = smith.global_position + Vector3(1.2, 0.05, 0)

