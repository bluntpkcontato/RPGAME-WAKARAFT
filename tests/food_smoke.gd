extends SceneTree
## Fishing and food: craft a rod, land a fish, cook it on the camp spit, eat
## the best food, and forage mushrooms and honey. Optional pictures:
##   godot --path . --script tests/food_smoke.gd -- [picture_dir]

const GameData = preload("res://scripts/game/game_data.gd")

var _failed := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57465"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	var survival := director.get_node("Survival")
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set("capture_mouse_topdown", false)
	var stash: Dictionary = director.get("stash")

	# Rod: crafted at a workbench like other gear (here granted directly).
	_check(GameData.RECIPES.has("fishing_rod") and GameData.RECIPES["fishing_rod"]["cost"].has("fiber"), "the fishing rod is a recipe")
	var spot := current_scene.get_node_or_null("Frontier/Fishing_02") as Node3D
	_check(spot != null and current_scene.get_tree().get_nodes_in_group("fishing_spots").size() >= 9, "fishing spots line the river and pond")
	if spot != null:
		_teleport(player, spot.global_position + Vector3(0, 0.05, 0))
		rig.call("set_target", player, true)
		await _frames(6)
		var info: Dictionary = spot.call("interaction_info", player)
		_check(info.get("ok", true) == false, "no rod, no fishing")
		(director.get("gear") as Dictionary)[1] = ["fishing_rod"]
		info = spot.call("interaction_info", player)
		_check(info.get("kind", "") == "fish" and info.get("ok", false) == true, "with a rod the bank offers a cast")
		spot.call("start_fishing", player)
		_check(spot.get("state") == "wait", "the line is cast")
		await _frames(30)
		await _picture("fishing")
		spot.set("_timer", 0.0)
		await _frames(3)
		_check(spot.get("state") == "bite", "a fish bites")
		await _picture("fish_bite")
		var fish_before := int(stash.get("raw_fish", 0))
		spot.rpc_id(1, "request_catch")
		spot.call("_end", "", Color.WHITE)
		await _frames(3)
		_check(int(stash.get("raw_fish", 0)) > fish_before, "a well-timed strike lands a fish (%d)" % int(stash.get("raw_fish", 0)))
		spot.rpc_id(1, "request_catch")
		await _frames(2)
		_check(int(stash.get("raw_fish", 0)) <= fish_before + 2, "no instant second catch")

	# Cooking at the camp spit.
	var spit := current_scene.get_node_or_null("Frontier/CampSpit") as Node3D
	_check(spit != null, "a cooking spit stands by the camp fire")
	if spit != null:
		_teleport(player, spit.global_position + Vector3(0, 0.05, 1.4))
		await _frames(6)
		_check(bool(director.call("near_craft_station", player.global_position, "cooking")), "the spit is a cooking station")
		stash["raw_fish"] = 2
		stash["wood"] = 6
		director.rpc_id(1, "request_craft", "grilled_fish")
		await _frames(3)
		_check(int(stash.get("grilled_fish", 0)) == 1 and int(stash["raw_fish"]) == 1, "raw fish becomes grilled fish")
		await _picture("spit")

	# Eating picks the best fit.
	var me: Dictionary = (survival.get("_characters") as Dictionary)[1]
	me["hunger"] = 40.0
	me["fruit"] = 0
	player.set("health", float(player.get("max_health")) - 30.0)
	_check(str(survival.call("best_food", 1, 30.0)) == "grilled_fish", "a hungry, hurt hero eats the grilled fish first")
	survival.rpc_id(1, "request_eat")
	await _frames(3)
	_check(is_equal_approx(float(me["hunger"]), 88.0) and int(stash["grilled_fish"]) == 0, "grilled fish fills 48 hunger")

	# Foraging.
	for pair: Array in [["Mushrooms_00", "mushroom"], ["Beehive_00", "honey"]]:
		var node := current_scene.get_node_or_null("Frontier/" + str(pair[0])) as Node3D
		_check(node != null, "%s grows in the wild" % pair[1])
		if node == null:
			continue
		_teleport(player, node.global_position + Vector3(0.9, 0.05, 0.9))
		rig.call("set_target", player, true)
		await _frames(8)
		await _picture(str(pair[1]))
		var before := int(stash.get(pair[1], 0))
		node.rpc_id(1, "request_harvest")
		await _frames(3)
		_check(int(stash.get(pair[1], 0)) > before, "%s can be gathered" % pair[1])
	# Gathered food shows in the backpack (Tab) and is eaten from there.
	var game_hud: Control = current_scene.find_child("GameHud", true, false)
	var bag: Control = game_hud.get_node_or_null("Inventory") if game_hud != null else null
	_check(bag != null, "the backpack panel exists")
	if bag != null:
		stash["honey"] = 3
		stash["mushroom"] = 0
		me["hunger"] = 50.0
		bag.call("open_for", player, director)
		await _frames(3)
		var slots: Array = (bag.get("_grid") as GridContainer).get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
		var honey_slot: Button = null
		for slot: Button in slots:
			if slot.tooltip_text.to_lower().contains("mel"):
				honey_slot = slot
		_check(honey_slot != null, "honey is listed in the backpack")
		_check(not slots.any(func(s: Button) -> bool: return s.tooltip_text.to_lower().contains("cogumelo")), "food with zero count is not listed")
		if honey_slot != null:
			honey_slot.pressed.emit()
			await _frames(2)
			_check(str(bag.get("_detail_name").text).to_lower().contains("mel") and str(bag.get("_detail_desc").text).contains("Vida +18"), "the honey detail shows hunger and health it restores")
			player.set("health", float(player.get("max_health")) - 30.0)
			var hp_before := float(player.get("health"))
			(bag.get("_detail_action") as Button).pressed.emit()
			await _frames(4)
			_check(int(stash["honey"]) == 2 and is_equal_approx(float(me["hunger"]), 72.0), "eating honey from the backpack spends one and fills 22 hunger")
			_check(float(player.get("health")) > hp_before, "honey heals the hero")
		bag.call("close_inventory")
	# A full stash says what did not fit instead of silently dropping it.
	stash["honey"] = int(director.call("stash_cap"))
	var honey_full := int(stash["honey"])
	director.call("add_resource", "honey", 1, player.global_position)
	_check(int(stash["honey"]) == honey_full, "a full stash keeps its cap")
	# First aid: venom, antidote, bandage.
	_teleport(player, Vector3(0, 0.05, 6))
	await _frames(4)
	var max_hp := float(player.get("max_health"))
	player.set("health", max_hp)
	player.call("deal_damage_from_server", 10.0, player.global_position + Vector3(2, 0, 0), 8.0)
	await _frames(4)
	_check(float(director.call("buff_left", 1, "poison")) > 7.0, "a venomous bite poisons")
	var hp_poisoned := float(player.get("health"))
	director.call("_tick_buffs", 2.0)
	await _frames(4)
	_check(float(player.get("health")) < hp_poisoned - 2.0, "venom ticks hurt (%d -> %d)" % [hp_poisoned, float(player.get("health"))])
	_check(GameData.RECIPES.has("antidote") and GameData.RECIPES["antidote"]["cost"].has("mushroom"), "the antidote is brewed from mushrooms and honey")
	me["antidote"] = 1
	me["bandage"] = 1
	_check(str(survival.call("aid_choice", 1, true)) == "antidote", "Z picks the antidote while poisoned")
	await _picture("poisoned")
	survival.rpc_id(1, "request_aid", "")
	await _frames(4)
	_check(float(director.call("buff_left", 1, "poison")) <= 0.0 and float(director.call("buff_left", 1, "antidote")) > 80.0, "the antidote cures and wards")
	player.call("deal_damage_from_server", 5.0, player.global_position + Vector3(2, 0, 0), 8.0)
	await _frames(4)
	_check(float(director.call("buff_left", 1, "poison")) <= 0.0, "the ward blocks new venom")
	player.set("health", max_hp - 40.0)
	survival.rpc_id(1, "request_aid", "")
	await _frames(4)
	_check(int(me["bandage"]) == 0 and float(director.call("buff_left", 1, "bandage")) > 0.0, "Z wraps a bandage when hurt")
	for i in 7:
		director.call("_tick_buffs", 1.0)
	await _frames(4)
	_check(float(player.get("health")) >= max_hp - 40.0 + GameData.BANDAGE_HEAL - 6.5, "the bandage heals over time (%d)" % float(player.get("health")))
	print("FOOD %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _teleport(player: CharacterBody3D, at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.call("reset_physics_interpolation")


func _picture(label: String) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(label + ".png"))


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame
