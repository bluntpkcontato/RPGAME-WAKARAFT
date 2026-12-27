extends SceneTree
## Levels, shared experience and the Ranger power tree: point rules, rows by
## level, the subclass lock, combat effects, respec, the window and saving.
##   godot --headless --path . --script res://tests/talents_smoke.gd
## With a window and a folder after --, it also saves talents.png there.

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Talents = preload("res://scripts/game/talents.gd")
const WorldSave = preload("res://scripts/game/world_save.gd")
const GameData = preload("res://scripts/game/game_data.gd")

var _failures := 0


func _initialize() -> void:
	await _run()
	print("TALENTS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	# Pure rules first.
	_expect(Talents.level_for(0) == 1 and Talents.level_for(59) == 1 and Talents.level_for(60) == 2 and Talents.level_for(180) == 3, "60 xp per level step (60, 120, ...)")
	_expect(Talents.level_for(999999) == Talents.MAX_LEVEL, "Levels stop at %d" % Talents.MAX_LEVEL)
	_expect(Talents.points_left(0, {}) == 1, "Level 1 starts with one point")
	_expect(not Talents.learn_problem("ranger", 0, {}, "watchful").is_empty(), "Row 2 waits for level 3")
	_expect(Talents.clean("ranger", {"steady_aim": 9, "nope": 1, "smoke": 0}) == {"steady_aim": 3}, "Saved trees are cleaned")

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var game_hud := current_scene.get_node("Interface/GameHud")
	var save := OS.get_environment("TEMP").path_join("ecos-talents-%d.save" % OS.get_process_id())
	director.set("save_path", save)
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Lina"
	hud.port_input.text = "57438"
	hud.start_host()
	await _frames(10)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null and player.get("class_id") == "ranger", "A Ranger enters the game")
	if player == null:
		return
	_expect(director.call("level_of", 1) == 1, "New characters start at level 1")

	# The window opens with K and spends the first point.
	_key(KEY_P)
	await _frames(3)
	var window := game_hud.get_node("Talents") as Control
	_expect(window.visible and bool(player.get("inventory_open")), "P opens the power tree")
	_expect(window.call("learn", "steady_aim"), "Spending the level-1 point")
	await _frames(2)
	_expect(director.call("talents_of", 1) == {"steady_aim": 1}, "The host records the power")
	_expect(not window.call("learn", "steady_aim"), "No free point left")
	_expect(is_equal_approx(float(director.call("gear_stat", player, "damage_mult", 1.0)), 1.05), "Steady Aim adds 5% damage")

	# Shared experience: dawn and kills level everybody up.
	director.call("grant_xp", 59)
	director.call("_enter_phase", "dawn")
	await _frames(2)
	_expect(director.call("level_of", 1) == 2 and director.call("xp_of", 1) == 59 + Talents.DAWN_XP, "Dawn gives experience and a level")
	director.call("grant_xp", 400)
	_expect(director.call("level_of", 1) == 4, "Level 4 after 489 xp")
	_expect(window.call("learn", "watchful"), "Row 2 opens at level 3")
	_expect(not window.call("learn", "piercing"), "Row 3 (subclass) waits for level 5")
	_expect(not window.call("learn", "precision"), "A row needs a point in the row above")
	window.call("learn", "backstab")
	await _frames(2)
	director.call("grant_xp", 300)
	_expect(director.call("level_of", 1) >= 5, "Level 5")
	_expect(window.call("learn", "precision") and window.call("learn", "smoke"), "Assassin branch to the subclass row")
	await _frames(2)
	_expect(Talents.subclass_branch("ranger", director.call("talents_of", 1)) == 2, "Assassin is the subclass")
	_expect(not str(director.call("learn_problem", 1, "piercing")).is_empty(), "The other subclasses close")
	var folder := "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	if not folder.is_empty() and DisplayServer.get_name() != "headless":
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(folder.path_join("talents.png"))
		window.call("close_window")
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(folder.path_join("hud_level.png"))
		_key(KEY_P)
		await _frames(3)

	# Combat effects on a real wolf.
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var spawned := await _wait_for(func() -> bool: return not director.call("get_enemies").is_empty(), 3.0)
	_expect(spawned, "A wolf appears")
	if spawned:
		var wolf: Node3D = director.call("get_enemies")[0]
		wolf.set("_target_player", player)
		wolf.set("health", wolf.get("max_health"))
		var hp: float = wolf.get("health")
		director.call("_hit_enemy", wolf, 10.0, player, Vector3.ZERO)
		var dealt: float = hp - float(wolf.get("health"))
		_expect(dealt >= 10.0 * 1.02, "Lookout boosts the ranger's own hit (%.1f)" % dealt)
		director.call("note_evade", player, "dodge_roll")
		_expect(wolf.get("_target_player") != player, "Smoke: the wolf loses the ranger")
		hp = wolf.get("health")
		director.call("_hit_enemy", wolf, 10.0, player, Vector3.ZERO)
		dealt = hp - float(wolf.get("health"))
		_expect(dealt >= 10.0 * 1.6 * 1.15, "Ambush and backstab after the smoke (%.1f)" % dealt)
		var xp_before: int = director.call("xp_of", 1)
		var hide_before := int(director.get("stash").get("hide", 0))
		director.call("_hit_enemy", wolf, 9999.0, player, Vector3.ZERO)
		await _frames(2)
		_expect(int(director.call("xp_of", 1)) > xp_before, "Kills give experience")
		_expect(int(director.get("stash").get("hide", 0)) - hide_before == 5, "No skinning: 3 hide + 2 for the ranger kill")

	# Respec only at the campfire, for essence.
	player.global_position = Vector3(20, 0.1, 20)
	await _frames(2)
	_expect(not str(director.call("respec_problem", 1, player.global_position)).is_empty(), "Respec needs the campfire")
	player.global_position = GameData.HEARTH_POS + Vector3(0, 0.1, 1.5)
	director.get("stash")["essence"] = 10
	await _frames(2)
	_expect(str(director.call("respec_problem", 1, player.global_position)).is_empty(), "Respec at the campfire")
	var level_before: int = director.call("level_of", 1)
	director.rpc_id(1, "request_respec")
	await _frames(2)
	_expect((director.call("talents_of", 1) as Dictionary).is_empty() and int(director.get("stash")["essence"]) == 4, "Respec refunds the points for 6 essence")
	_expect(director.call("level_of", 1) == level_before, "Respec keeps the level")
	window.call("learn", "skinning")
	await _frames(2)
	window.call("close_window")
	await _frames(2)
	_expect(not window.visible and not bool(player.get("inventory_open")), "Closing frees the player")

	# Saved with the character.
	_expect(director.call("save_world") == OK, "Save")
	var snapshot := WorldSave.read(save)
	var stored: Dictionary = {}
	for record: Dictionary in snapshot.get("characters", {}).values():
		stored = record.get("progress", {})
	_expect(int(stored.get("xp", 0)) == int(director.call("xp_of", 1)) and stored.get("talents", {}) == {"skinning": 1}, "The save holds xp and powers")
	var xp_saved: int = director.call("xp_of", 1)
	root.get_node("NetworkManager").call("leave_game")
	await _frames(5)
	_expect(director.call("prepare_saved_world"), "Reopen")
	hud.start_host()
	await _frames(10)
	_expect(director.call("xp_of", 1) == xp_saved and director.call("talents_of", 1) == {"skinning": 1}, "The ranger comes back with level and powers")
	root.get_node("NetworkManager").call("leave_game")
	for path: String in [save, save + ".bak", save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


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


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_for(condition: Callable, seconds := 5.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if condition.call():
			return true
		await process_frame
	return condition.call()
