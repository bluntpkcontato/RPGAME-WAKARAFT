extends SceneTree
## Art-direction review for the "Cinza & Osso" UI: the in-game HUD and the
## backpack window in the real game, at several resolutions, plus a few live
## states (cooldowns, locked target, low health, ruins objective).
## Needs a window (not --headless):
##   godot --path . --script res://tests/ui_direction_capture.gd -- docs/ui/direction

const Data = preload("res://scripts/game/game_data.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(1024, 768)]

var _out := ""
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = ProjectSettings.globalize_path("res://docs/ui/direction") if args.is_empty() else args[0]
	if not _out.is_absolute_path():
		_out = ProjectSettings.globalize_path("res://").path_join(_out)
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("UI DIRECTION ", "PASS" if _failures == 0 else "FAIL", " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	root.size = SIZES[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var survival := director.get_node("Survival")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var game_hud := current_scene.get_node("Interface/GameHud") as Control
	var inventory := game_hud.get_node("Inventory") as Control
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-uidir-%d.save" % OS.get_process_id()))
	hud.name_input.text = "Runa"
	hud.port_input.text = "57461"
	hud.start_host()
	await _frames(20)
	var player := current_scene.get_node_or_null("Players/1") as PlayerController
	_expect(player != null, "The host spawns")
	if player == null:
		return
	_expect(game_hud.visible, "The HUD is on screen in a session")

	# Some kit to show: food, potions, crafted gear.
	var stash: Dictionary = director.get("stash")
	for key: String in ["fiber", "hide", "leather", "wood", "stone", "essence", "copper", "iron", "crystal", "honey", "mushroom"]:
		stash[key] = 40
	var needs: Dictionary = survival.call("status", 1)
	needs["health_potion"] = 2
	needs["bandage"] = 1
	var gear: Dictionary = director.get("gear")
	gear[1] = ["stone_axe", "sharp_axe", "stone_pick", "tempered_weapon", "leather_armor", "copper_pick"]
	for slot_item: Array in [["axe", "sharp_axe"], ["weapon", "tempered_weapon"], ["armor", "leather_armor"], ["pick", "stone_pick"]]:
		director.rpc_id(1, "request_equip", slot_item[0], slot_item[1])
	await _frames(6)

	# 1. Calm HUD.
	await _frames(30)
	await _shot("01_hud_1280x720")

	# 2. Combat state: cooldowns, a dodge charge spent, low health, a locked target.
	player.set("special_cooldown", float(player.get("special_cooldown_max")) * 0.6)
	player.set("dodge_charges", maxi(int(player.get("dodge_charges_max")) - 1, 0))
	player.set("dodge_cooldown", float(player.get("dodge_cooldown_max")) * 0.4)
	player.set("health", float(player.get("max_health")) * 0.28)
	_expect(not (game_hud.get("_slots")["jump"] as Control).visible, "Jump is bound but off the bar")
	_expect((game_hud.get("_belt") as Dictionary).size() == 2, "The belt has potion and first aid")
	var right := Vector3(1, 0, -1).normalized()
	var enemy: Node3D = director.call("_spawn_creature", "wolf", player.global_position + right * 5.0)
	if enemy == null:
		enemy = _nearest_enemy(player)
	if enemy != null:
		player.set("locked_target", enemy)
	await _frames(4)
	await _shot("02_hud_combate_1280x720")
	player.set("locked_target", null)
	player.set("health", float(player.get("max_health")))

	# 3. Backpack window: I opens and closes it, Tab no longer does.
	_key(KEY_TAB)
	await _frames(4)
	_expect(not inventory.visible, "Tab does not open the backpack")
	_key(KEY_I)
	await _frames(4)
	_expect(inventory.visible and bool(player.get("inventory_open")), "I opens the backpack")
	_key(KEY_I)
	await _frames(4)
	_expect(not inventory.visible and not bool(player.get("inventory_open")), "I closes the backpack")
	inventory.call("open_for", player, director)
	await _frames(6)
	_fits(inventory, "Backpack at 1280x720")
	await _shot("03_mochila_1280x720")
	# Hovering gear that is not worn shows what it would replace.
	var entries: Dictionary = inventory.get("_entries")
	_expect(entries.has("stone_axe"), "Crafted gear is listed apart from consumables")
	if entries.has("stone_axe"):
		inventory.call("_show_detail", entries["stone_axe"])
		await _frames(2)
		_expect((inventory.get("_detail_compare") as Label).visible, "The inspector compares with the worn axe")
		await _shot("03b_mochila_comparar")
	inventory.call("close_inventory")
	await _frames(3)

	# 4. Other resolutions: HUD and backpack.
	for size: Vector2i in SIZES.slice(1):
		root.size = size
		await _frames(8)
		await _shot("04_hud_%dx%d" % [size.x, size.y])
		inventory.call("open_for", player, director)
		await _frames(6)
		_fits(inventory, "Backpack at %dx%d" % [size.x, size.y])
		await _shot("05_mochila_%dx%d" % [size.x, size.y])
		inventory.call("close_inventory")
		await _frames(3)
	root.size = SIZES[0]
	await _frames(4)

	# 5. English pass of the backpack.
	root.get_node("GameLocale").call("set_language", "en")
	inventory.call("open_for", player, director)
	await _frames(6)
	await _shot("06_mochila_en")
	inventory.call("close_inventory")
	root.get_node("GameLocale").call("set_language", "pt")
	await _frames(3)

	# 6. Room menu (Esc) uses the same window component.
	game_hud.call("set_menu_open", true)
	await _frames(4)
	await _shot("07_menu_sala")
	game_hud.call("set_menu_open", false)
	await _frames(2)

	# 7. Workbench: list + detail.
	director.rpc_id(1, "request_campfire", player.global_position + Vector3(0, 0, -2.0))
	await _frames(6)
	var craft := game_hud.get_node("CraftMenu") as Control
	craft.call("open_for", player)
	await _frames(6)
	_expect(bool(craft.get("active")), "The workbench opens next to it")
	await _shot("08_bancada")
	craft.call("_show_station", "forge")
	await _frames(4)
	await _shot("08b_bancada_forja")
	craft.call("set_open", false)
	await _frames(3)

	# 8. Powers: give a few levels so rows open.
	director.call("grant_xp", 900)
	await _frames(4)
	var talents := game_hud.get_node_or_null("TalentWindow") as Control
	if talents == null:
		for node in game_hud.get_children():
			if node.is_in_group("talent_window"):
				talents = node
	if talents != null:
		talents.call("open_for", player, director)
		await _frames(6)
		await _shot("09_poderes")
		var tree_box := (talents.get_child(1) as Control).get_global_rect()
		_expect(root.get_visible_rect().encloses(tree_box), "Power tree fits (%s)" % tree_box)
		talents.call("close_window")
		await _frames(3)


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


func _nearest_enemy(player: Node3D) -> Node3D:
	var best: Node3D
	var best_d := INF
	for e: Node in get_nodes_in_group("enemies"):
		if e is Node3D and e.call("is_alive"):
			var d := (e as Node3D).global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = e
	return best


func _fits(control: Control, label: String) -> void:
	var window := root.get_visible_rect()
	var box := Rect2()
	for child in control.get_children():
		if child is CenterContainer:
			for inner in child.get_children():
				if inner is Control and (inner as Control).visible:
					box = (inner as Control).get_global_rect()
	_expect(box.size != Vector2.ZERO and window.encloses(box), "%s fits (%s in %s)" % [label, box, window])


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _expect(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1
