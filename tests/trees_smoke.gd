extends SceneTree
## The Guardian, Arcanist and Druid power trees: every branch's main effect on a
## real hosted character (one session per class).
##   godot --headless --path . --script res://tests/trees_smoke.gd

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Talents = preload("res://scripts/game/talents.gd")

var _failures := 0
var _port := 57440


func _initialize() -> void:
	await _run()
	print("TREES ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	# Every tree is complete: 3 branches x 5 rows, one node per slot, group powers.
	for class_id: String in ["guardian", "arcanist", "ranger", "druid"]:
		var tree: Dictionary = Talents.TREES.get(class_id, {})
		var slots := {}
		var groups := {}
		for id: String in tree.get("nodes", {}):
			var data: Dictionary = tree["nodes"][id]
			slots["%d-%d" % [data["branch"], data["row"]]] = true
			if data.get("group", false):
				groups[data["branch"]] = true
		_expect(tree.get("branches", []).size() == 3 and slots.size() == 15, "%s has 3 branches x 5 rows" % class_id)
		_expect(groups.size() == 3, "%s: every branch helps the group" % class_id)

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	await _guardian(director)
	await _arcanist(director)
	await _druid(director)


func _host(director: Node, class_id: String) -> Node3D:
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find(class_id))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Teste"
	_port += 1
	hud.port_input.text = str(_port)
	hud.start_host()
	await _frames(10)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null and player.get("class_id") == class_id, "Hosting as %s" % class_id)
	director.call("grant_xp", 99999)
	return player


func _leave() -> void:
	root.get_node("NetworkManager").call("leave_game")
	await _frames(6)


func _set_talents(director: Node, talents: Dictionary) -> void:
	director.get("progress")[1]["talents"] = talents
	await create_timer(0.6).timeout # players re-read powers twice a second


func _guardian(director: Node) -> void:
	var player := await _host(director, "guardian")
	if player == null:
		return
	# Learning through the real rules, up the Bulwark branch.
	for id: String in ["iron_skin", "rallying_cry", "bulwark", "challenge", "fortress"]:
		director.rpc_id(1, "request_learn", id)
	await _frames(2)
	_expect((director.call("talents_of", 1) as Dictionary).size() == 5, "Guardian learns up the Bulwark branch")
	_expect(not str(director.call("learn_problem", 1, "avenger")).is_empty(), "Bulwark closes the other subclasses")
	await _set_talents(director, {"iron_skin": 3, "rallying_cry": 2, "bulwark": 1, "challenge": 2, "fortress": 1})
	_expect(is_equal_approx(float(player.get("max_health")), 150.0 + 45.0), "Iron Skin: +45 health (%.0f)" % float(player.get("max_health")))
	_expect(is_equal_approx(float(player.get("_damage_taken_mult")), 0.7), "Bulwark + Fortress: 30% less damage taken")
	player.set("health", 100.0)
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	await _frames(3)
	_expect(float(player.get("health")) >= 120.0, "Mending Cry heals (%.0f)" % float(player.get("health")))
	_expect(float(player.get("_guard")) > 4.0 + 2.0, "Challenge lengthens the guard")
	# Master Builder branch: structures and towers.
	await _set_talents(director, {"steady_hands": 2, "sharpened_stakes": 2, "master_builder": 1, "engineer": 1, "citadel": 1})
	_expect(is_equal_approx(float(director.call("group_stat", "structure_armor_pct")), 0.55), "Structures take 55% less damage")
	_expect(is_equal_approx(float(director.call("group_stat", "tower_damage_pct")), 0.4), "Towers hit 40% harder")
	director.get("stash")["wood"] = 10
	var spot := Vector3.ZERO
	for offset: Vector3 in [Vector3(0, 0, -2.5), Vector3(2.5, 0, 0), Vector3(-2.5, 0, 0), Vector3(0, 0, 2.5), Vector3(3, 0, 3), Vector3(-3, 0, -3), Vector3(4, 0, -2)]:
		spot = player.global_position + offset
		spot.y = 0.0
		if str(director.call("placement_problem", "wall", spot, 0.0, player.global_position)).is_empty():
			break
	director.rpc_id(1, "request_place", "wall", spot, 0.0)
	await _frames(4)
	var wall_id := ""
	for id: String in director.get("structures"):
		if director.get("structures")[id]["kind"] == "wall":
			wall_id = id
	_expect(not wall_id.is_empty(), "A palisade to test")
	if not wall_id.is_empty():
		var hp: float = director.get("structures")[wall_id]["hp"]
		director.call("damage_structure", wall_id, 100.0)
		_expect(is_equal_approx(hp - float(director.get("structures")[wall_id]["hp"]), 45.0), "Reinforced palisade takes 45 of 100")
	# Avenger: Battle Shout rallies.
	await _set_talents(director, {"heavy_blow": 3, "fury": 2, "avenger": 1, "battle_shout": 1, "judgment": 1})
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	_expect(director.get("_rally").has(1), "Battle Shout rallies the crier")
	await _capture(director, player, "talents_guardian.png")
	await _leave()


func _arcanist(director: Node) -> void:
	var player := await _host(director, "arcanist")
	if player == null:
		return
	var speed: float = player.get("move_speed")
	var recharge: float = player.get("dodge_cooldown_max")
	await _set_talents(director, {"light_step": 2, "far_blink": 2, "wanderer": 1, "tailwind": 1, "space_fold": 1})
	_expect(int(player.get("dodge_charges_max")) == 3, "Wanderer: three blink charges")
	_expect(is_equal_approx(float(player.get("move_speed")), speed * 1.18), "Light Step + Tailwind: +18% speed")
	_expect(is_equal_approx(float(player.get("dodge_cooldown_max")), recharge * 0.8), "Far Blink: faster recharge")
	_expect(is_equal_approx(float(player.get("_dodge_distance_mult")), 1.3), "Far Blink: longer blink")
	director.call("note_evade", player, "dodge_blink")
	_expect(director.get("_ambush").has(1), "Space Fold: blink primes the next hit")
	await _set_talents(director, {"rift_echo": 2, "ward_rune": 2, "enchanter": 1, "warding_rune": 1, "runeblade": 1})
	_expect(is_equal_approx(float(director.call("group_stat", "essence_bonus")), 2.0), "Rift Echo: +2 essence per kill")
	await _set_talents(director, {"arcane_focus": 3, "deep_cold": 2, "elementalist": 1, "biting_frost": 2, "ice_storm": 1})
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var spawned := await _wait_for(func() -> bool: return not director.call("get_enemies").is_empty(), 3.0)
	if spawned:
		var wolf: Node3D = director.call("get_enemies")[0]
		wolf.global_position = player.global_position + Vector3(0, 0, -5.0)
		wolf.set("health", 9999.0)
		wolf.set("max_health", 9999.0)
		director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
		_expect(float(wolf.get("_slow")) > 3.0, "Deep Cold: the wider nova reaches and slows longer")
		var hp: float = wolf.get("health")
		director.call("_hit_enemy", wolf, 10.0, player, Vector3.ZERO)
		_expect(hp - float(wolf.get("health")) >= 13.0, "Biting Frost: slowed enemies take more")
	await _capture(director, player, "talents_arcanist.png")
	await _leave()


func _druid(director: Node) -> void:
	var player := await _host(director, "druid")
	if player == null:
		return
	await _set_talents(director, {"sap": 3, "herbalism": 2, "healer": 1, "blessing": 1, "rebirth": 1})
	_expect(is_equal_approx(float(director.call("group_stat", "potion_heal_pct")), 0.4), "Herbalism: potions heal 40% more")
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	var groves: Array = director.get("_groves")
	_expect(not groves.is_empty() and is_equal_approx(float(groves[-1]["hps"]), 9.0 * 1.45) and groves[-1]["guard"], "Sap and Blessing shape the grove")
	await create_timer(0.7).timeout
	_expect(float(player.get("_guard")) > 0.0, "Blessing guards allies in the grove")
	director.get("_groves").clear()
	await _set_talents(director, {"thick_hide": 3, "claws": 2, "shifter": 1, "roar": 1, "ancient_beast": 1})
	_expect(is_equal_approx(float(player.get("max_health")), 110.0 + 36.0), "Thick Hide: +36 health")
	player.set("special_cooldown", 0.0)
	director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
	await create_timer(0.4).timeout
	_expect(float(player.get("_bear")) > 8.0, "Bear Form (Ancient Beast) lasts 10 s")
	_expect((player.get("avatar") as Node3D).scale.x > 1.1, "The bear is visibly bigger")
	player.set("health", 100.0)
	player.rpc_id(1, "_receive_hit", 10.0, player.global_position + Vector3.FORWARD)
	await _frames(2)
	_expect(is_equal_approx(float(player.get("health")), 94.0), "The bear takes 40%% less damage (%.1f)" % float(player.get("health")))
	await _set_talents(director, {"thorns": 3, "hungry_roots": 2, "summoner": 1, "pack": 1, "forest_heart": 1})
	director.get("_groves").clear()
	director.call("_queue_spawn", "wolf", 0.0, 0)
	var spawned := await _wait_for(func() -> bool: return not director.call("get_enemies").is_empty(), 3.0)
	if spawned:
		var wolf: Node3D = director.call("get_enemies")[0]
		wolf.set("health", 9999.0)
		wolf.set("max_health", 9999.0)
		wolf.global_position = player.global_position + Vector3(1.0, 0, 0)
		director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
		await create_timer(0.7).timeout
		_expect(float(wolf.get("_rooted")) > 0.0 and float(wolf.get("health")) < 9999.0, "Hungry Roots root and hurt in the grove")
		var spirits: Node = director.get("spirits")
		_expect(spirits.call("spirit_kind", 1) == "bear", "Spirit Bear answers the grove")
		# The spirit hunts: move the wolf away from the grove and watch it bite.
		director.get("_groves").clear()
		wolf.global_position = player.global_position + Vector3(-5.0, 0, 0)
		wolf.set("_rooted", 10.0)
		var hp: float = wolf.get("health")
		var bitten := await _wait_for(func() -> bool: return float(wolf.get("health")) < hp, 4.0)
		_expect(bitten, "The spirit runs to the prey and strikes")
		_expect((spirits.get("_visuals") as Dictionary).has(1), "Every peer draws the spirit")
		await _capture_scene("spirit_bear.png")
		# Without the capstone the grove calls a wolf.
		spirits.call("clear")
		await _set_talents(director, {"thorns": 3, "hungry_roots": 2, "summoner": 1, "pack": 1})
		player.set("special_cooldown", 0.0)
		director.call("resolve_special", player, player.global_position, Vector3.FORWARD)
		_expect(spirits.call("spirit_kind", 1) == "wolf", "Spirit Wolf answers the grove")
		await create_timer(0.5).timeout
		await _capture_scene("spirit_wolf.png")
		spirits.set("_spirits", {1: {"kind": "wolf", "pos": Vector3.ZERO, "yaw": 0.0, "until": 0.0, "cd": 0.0, "player": player, "bite": 0.0}})
		await _frames(3)
		_expect(not spirits.call("has_spirit", 1), "The spirit fades when its time ends")
	await _capture(director, player, "talents_druid.png")
	await _leave()


## With a window and a folder after --, saves the class's power window there.
func _capture(director: Node, player: Node3D, file: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	for enemy: Node in director.call("get_enemies"):
		enemy.queue_free()
	get_nodes_in_group("talent_window")[0].call("open_for", player, director)
	await create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0].path_join(file))
	get_nodes_in_group("talent_window")[0].call("close_window")


## With a window and a folder after --, saves the game view (camera on the player).
func _capture_scene(file: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0].path_join(file))


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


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
