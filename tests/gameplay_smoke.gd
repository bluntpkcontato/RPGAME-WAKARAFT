extends SceneTree
## Single-player gameplay smoke test: host, harvest, build, force the night,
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
	hud.host_button.pressed.emit()
	var players_root := current_scene.get_node("Players")
	if not await _wait_for(func() -> bool: return players_root.get_child_count() == 1):
		_check(false, "host player spawned")
		return false
	var player: Node3D = players_root.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await _frames(10)
	_check(director.get("running") and director.get("phase") == "day", "director starts on day 1")
	_check(player.get("class_id") == "guardian" and player.get("race_id") == "orc", "player profile reaches the controller")
	_check(director.call("evaluate_objectives").size() == 5, "day 1 has five objectives")

	# Harvest the nearest tree.
	var tree: Node3D = null
	var best := INF
	for node: Node in current_scene.get_tree().get_nodes_in_group("resource_nodes"):
		if node.get("resource") == "wood":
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

	# Build the north wall and the hearth with a filled stash.
	director.get("stash")["wood"] = 40
	director.get("stash")["stone"] = 20
	director.get("stash")["essence"] = 5
	var site: Node3D = director.get_node("CampStructures/Build_wall_north")
	player.global_position = site.global_position + Vector3(0, 0.1, 0.9)
	player.reset_physics_interpolation()
	await _frames(4)
	_check(not player.get("interaction").is_empty() and player.get("interaction")["kind"] == "build", "blueprint offers a build prompt")
	await _shot("03_blueprint")
	Input.action_press("interact")
	await create_timer(2.8).timeout
	Input.action_release("interact")
	await _frames(6)
	_check(director.get("structures")["wall_north"]["built"], "holding interact builds the north palisade")
	for id: String in ["hearth", "wall_east", "torch_gate", "torch_south", "tower"]:
		var other: Node3D = director.get_node("CampStructures/Build_" + id)
		player.global_position = other.global_position + Vector3(0, 0.1, 1.2)
		await _frames(2)
		director.call("handle_site_request", id, "build", 1)
	await _frames(4)
	_check(director.get("structures")["tower"]["built"], "tower can be built from the stash")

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
	_check(player.get("_invulnerable") > 0.0, "dodge grants invulnerability")
	await create_timer(0.6).timeout
	Input.action_press("special")
	await _frames(2)
	Input.action_release("special")
	_check(player.get("special_cooldown") > 0.0, "special ability goes on cooldown")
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
