extends SceneTree
## Equipment slots, the axe line, creature drops, the potion bench with its
## strength and defense potions, building rotation and mouse control.
## Run with a window to save screenshots in docs/ui/gear/:
##   godot --path . --script tests/gear_capture.gd
## Headless it runs the same checks without pictures.

const Data = preload("res://scripts/game/game_data.gd")
const SHOTS := "res://docs/ui/gear"

var _failures := 0
var _shots := false


func _initialize() -> void:
	_shots = DisplayServer.get_name() != "headless"
	await _run()
	print("GEAR ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var survival := director.get_node("Survival")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var game_hud := current_scene.get_node("Interface/GameHud")
	var inventory := game_hud.get_node("Inventory") as Control
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-gear-%d.save" % OS.get_process_id()))
	hud.name_input.text = "Runa"
	hud.port_input.text = "57452"
	hud.start_host()
	await _frames(10)
	var player := current_scene.get_node_or_null("Players/1") as PlayerController
	_expect(player != null, "The host spawns")
	if player == null:
		return

	# --- Creature drops -----------------------------------------------------
	var stash: Dictionary = director.get("stash")
	for kind: String in ["wolf", "goblin", "goblin", "goblin", "spider", "spider", "spider", "spider", "spider"]:
		director.call("enemy_killed", _fake_enemy(kind, player.global_position + Vector3(4, 0, 0)))
	_expect(int(stash.get("meat", 0)) == 2, "A wolf leaves meat (%d)" % int(stash.get("meat", 0)))
	_expect(int(stash.get("goblin_ear", 0)) == 3, "Every goblin leaves an ear")
	_expect(int(stash.get("goblin_fang", 0)) >= 1, "Goblins often leave fangs (%d)" % int(stash.get("goblin_fang", 0)))
	_expect(stash.has("troll_goo"), "Spiders can carry troll goo (%d)" % int(stash.get("troll_goo", 0)))

	# --- Stations -----------------------------------------------------------
	for key: String in ["fiber", "hide", "leather", "wood", "stone", "essence", "copper", "iron", "crystal", "goblin_fang", "goblin_ear", "troll_goo", "meat"]:
		stash[key] = 28
	var base := Vector3(17, 0, 35.6)
	_move(player, base + Vector3(0, 0.08, 3.0))
	await _frames(5)
	director.rpc_id(1, "request_place", "workbench", base, 0.0)
	await _frames(3)
	director.rpc_id(1, "request_place", "forge", base + Vector3(3.2, 0, 0), 0.0)
	await _frames(3)
	director.rpc_id(1, "request_place", "alchemy", base + Vector3(-3.4, 0, 0), 0.0)
	await _frames(5)
	for kind: String in ["workbench", "forge", "alchemy"]:
		_expect(int(director.call("count_built", kind)) >= 1, "%s built" % kind)

	# --- Gear: axes, pick, weapon, armor -------------------------------------
	for key: String in ["fiber", "hide", "leather", "wood", "stone", "essence", "copper", "iron", "crystal"]:
		stash[key] = 60
	var menu := game_hud.get_node("CraftMenu")
	_move(player, base + Vector3(1.6, 0.08, 1.1))
	await _frames(4)
	menu.call("open_for", player)
	# The build swing nudges the hero: stand back in place before each craft.
	for item: String in ["stone_axe", "sharp_axe", "stone_pick", "tempered_weapon", "leather_armor",
			"copper_axe", "iron_axe", "diamond_axe", "copper_pick", "iron_pick", "iron_armor"]:
		_move(player, base + Vector3(1.6, 0.08, 1.1))
		await _frames(2)
		var why: String = menu.call("current_problem", item)
		_expect(menu.call("craft", Data.RECIPE_ORDER.find(item)), "Crafted %s %s" % [item, why])
		await _frames(2)
	await _frames(3)
	_expect(director.call("equipped_item", 1, "axe") == "diamond_axe", "The best axe goes on by itself")
	_expect(int(director.call("gear_stat", player, "wood_bonus", 0.0)) == 5, "Only the worn axe counts (+5, not the sum)")
	_expect(director.call("equipped_item", 1, "pick") == "iron_pick" and int(director.call("pick_visual_tier", 1)) == 2, "Iron pick worn")
	director.rpc_id(1, "request_equip", "axe", "stone_axe")
	await _frames(2)
	_expect(int(director.call("gear_stat", player, "wood_bonus", 0.0)) == 1, "Wearing the stone axe again gives +1")
	director.rpc_id(1, "request_equip", "axe", "not_owned_axe")
	director.rpc_id(1, "request_equip", "weapon", "iron_armor")
	await _frames(2)
	_expect(director.call("equipped_item", 1, "axe") == "stone_axe" and director.call("equipped_item", 1, "weapon") == "tempered_weapon", "Wrong or foreign items are refused")
	director.rpc_id(1, "request_equip", "pick", "")
	await _frames(2)
	_expect(int(director.call("equipped_tier", 1, "pick")) == 0, "The pick can be taken off")
	director.rpc_id(1, "request_equip", "pick", "iron_pick")
	director.rpc_id(1, "request_equip", "axe", "diamond_axe")
	await _frames(2)
	menu.call("set_open", false)

	# --- Potions ------------------------------------------------------------
	_move(player, base + Vector3(-3.4, 0.08, 1.2))
	await _frames(4)
	menu.call("open_for", player)
	await _frames(3)
	_expect(menu.get("station") == "alchemy", "The potion bench opens on the Potions tab")
	for item: String in ["strength_potion", "defense_potion", "health_potion"]:
		_move(player, base + Vector3(-3.4, 0.08, 1.2))
		await _frames(2)
		_expect(menu.call("craft", Data.RECIPE_ORDER.find(item)), "Brewed %s" % item)
		await _frames(2)
	await _frames(3)
	await _shot("02_potion_bench_menu")
	menu.call("set_open", false)
	var needs: Dictionary = survival.call("status", 1)
	_expect(int(needs.get("strength_potion", 0)) == 1 and int(needs.get("defense_potion", 0)) == 1, "Buff potions go to the bag")
	var damage_before := float(director.call("gear_stat", player, "damage_mult", 1.0))
	survival.rpc_id(1, "request_buff_potion", "strength")
	survival.rpc_id(1, "request_buff_potion", "defense")
	await _frames(4)
	_expect(is_equal_approx(float(director.call("gear_stat", player, "damage_mult", 1.0)), damage_before * Data.STRENGTH_DAMAGE), "Strength potion: +25% damage")
	await _wait_for(func() -> bool: return float(player.get("_damage_taken_mult")) < 0.95, 2.0)
	_expect(float(player.get("_damage_taken_mult")) <= Data.DEFENSE_TAKEN + 0.01, "Defense potion: -30% damage taken")

	# --- Meat as food ---------------------------------------------------------
	needs["hunger"] = 40.0
	needs["fruit"] = 0
	var meat := int(stash["meat"])
	survival.rpc_id(1, "request_eat")
	await _frames(2)
	_expect(int(stash["meat"]) == meat - 1 and float(needs["hunger"]) >= 79.0, "No fruit: G eats meat from the stash")

	# --- Equipment window -----------------------------------------------------
	_move(player, base + Vector3(0, 0.08, 4.5))
	await _frames(3)
	inventory.call("open_for", player, director)
	await _frames(4)
	var armor: Array = inventory.get("_armor_buttons")
	_expect(armor.size() == 4, "The armor strip has clothes plus three armors")
	var slots: Dictionary = inventory.get("_slots")
	(slots["axe"]["buttons"][2] as Button).pressed.emit()
	await _frames(4)
	_expect(director.call("equipped_item", 1, "axe") == "sharp_axe", "Clicking an axe in the strip wears it")
	_fits(inventory, "Equipment window")
	await _shot("01_equipment")
	(slots["axe"]["buttons"][5] as Button).pressed.emit()
	await _frames(3)
	root.get_node("GameLocale").call("set_language", "en")
	await _frames(3)
	await _shot("01b_equipment_en")
	root.get_node("GameLocale").call("set_language", "pt")
	inventory.call("close_inventory")
	await _frames(2)

	# --- Building rotation ------------------------------------------------------
	var build := game_hud.get_node("BuildMode")
	build.call("set_active", true)
	build.call("select", Data.BUILD_ORDER.find("alchemy"))
	var yaw := float(build.get("yaw"))
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.shift_pressed = true
	wheel.pressed = true
	build.call("_unhandled_input", wheel)
	_expect(is_equal_approx(float(build.get("yaw")), fposmod(yaw + 45.0, 360.0)), "Shift + wheel turns the piece")
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.pressed = true
	build.call("_unhandled_input", middle)
	_expect(is_equal_approx(float(build.get("yaw")), fposmod(yaw + 90.0, 360.0)), "Middle click turns the piece")
	_expect(build.get("selected") == Data.BUILD_ORDER.find("alchemy"), "Turning does not change the chosen piece")
	await _frames(4)
	await _shot("03_build_bar")
	build.call("set_active", false)

	# --- Mouse control ------------------------------------------------------------
	if not _shots:
		print("  --  Mouse checks need a window (headless has no cursor)")
		return
	_move(player, base + Vector3(0, 0.08, 6.5))
	await _frames(3)
	player.mouse_look = true
	var camera := root.get_viewport().get_camera_3d()
	var ahead := camera.unproject_position(player.global_position + Vector3(4, 0, 0))
	root.warp_mouse(ahead)
	Input.action_press("move_left")
	await _frames(25)
	Input.action_release("move_left")
	var facing: Vector3 = player.call("_facing")
	_expect(facing.x > 0.7, "Walking left while the mouse is right keeps the hero facing the mouse (%.2f)" % facing.x)
	var start := player.global_position
	var target := player.global_position + Vector3(0, 0, -5)
	root.warp_mouse(camera.unproject_position(target))
	await _frames(2)
	Input.parse_input_event(_alt(true))
	Input.flush_buffered_events()
	await _frames(40)
	Input.parse_input_event(_alt(false))
	Input.flush_buffered_events()
	var walked := player.global_position - start
	_expect(walked.z < -1.0, "Holding Alt walks toward the mouse (%.2f m)" % -walked.z)
	survival.call("drop_fruit", player.global_position + Vector3(0, 0, -2.4), 2)
	needs["fruit"] = 0
	root.warp_mouse(camera.unproject_position(player.global_position + Vector3(0, 0, -3.0)))
	await _frames(2)
	Input.parse_input_event(_alt(true))
	Input.flush_buffered_events()
	var picked := await _wait_for(func() -> bool: return int(needs["fruit"]) >= 2, 4.0)
	Input.parse_input_event(_alt(false))
	Input.flush_buffered_events()
	_expect(picked, "Alt-walking over dropped fruit picks it up")
	await _shot("04_alchemy_bench_world")


func _alt(down: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ALT
	event.keycode = KEY_ALT
	event.pressed = down
	return event


func _fake_enemy(kind: String, at: Vector3) -> Node3D:
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar kind := \"%s\"\nvar encounter := \"\"\n" % kind
	script.reload()
	var enemy := Node3D.new()
	enemy.set_script(script)
	current_scene.add_child(enemy)
	enemy.global_position = at
	enemy.queue_free.call_deferred()
	return enemy


func _fits(control: Control, label: String) -> void:
	var window := root.get_visible_rect()
	var box := _deep_rect(control)
	_expect(window.encloses(box), "%s fits in 1280x720 (%s)" % [label, box])


func _deep_rect(control: Control) -> Rect2:
	var rect := Rect2()
	for child in control.get_children():
		if child is PanelContainer or child is CenterContainer:
			for inner in child.get_children():
				if inner is Control and (inner as Control).visible:
					rect = (inner as Control).get_global_rect() if rect.size == Vector2.ZERO else rect.merge((inner as Control).get_global_rect())
	return rect


func _move(player: PlayerController, at: Vector3) -> void:
	player.global_position = at
	player.reset_physics_interpolation()


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOTS).path_join(shot_name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _wait_for(condition: Callable, seconds := 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _expect(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1
