extends SceneTree

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Ruins = preload("res://scripts/world/waystone_ruins.gd")
const Data = preload("res://scripts/game/game_data.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"
const ROLES := ["host", "client1", "client2", "client3"]
const PROFILES := {
	"host": {"race": "dwarf", "class": "arcanist", "hair": "tied", "hair_color": "copper", "beard": "long", "skin": "brown", "outfit": "plum", "eyes": "wise", "eye_color": "amber", "ears": "human", "nose": "broad", "mouth": "stern"},
	"client1": {"race": "human", "class": "guardian", "hair": "bald", "hair_color": "black", "beard": "none", "skin": "fair", "outfit": "ember", "eyes": "standard", "eye_color": "blue", "ears": "auto", "nose": "straight", "mouth": "neutral"},
	"client2": {"race": "elf", "class": "ranger", "hair": "long", "hair_color": "silver", "beard": "none", "skin": "tan", "outfit": "slate", "eyes": "bright", "eye_color": "green", "ears": "long", "nose": "pointed", "mouth": "smile"},
	"client3": {"race": "orc", "class": "druid", "hair": "short", "hair_color": "chestnut", "beard": "trimmed", "skin": "deep", "outfit": "pine", "eyes": "fierce", "eye_color": "crimson", "ears": "pointed", "nose": "broad", "mouth": "fangs"},
}


func _initialize() -> void:
	var passed := await _run()
	quit(0 if passed else 1)


func _run() -> bool:
	var args := OS.get_cmdline_user_args()
	# Extra flags after the port (e.g. --guardian-pilot) are allowed.
	if args.size() < 2 or not ROLES.has(args[0]):
		return _fail("Expected a role (host, client1, client2, client3) and port.")
	var role := args[0]
	if change_scene_to_file(MAIN_SCENE) != OK:
		return _fail("Could not load the game scene.")
	await scene_changed

	if Catalog.normalize({"race": [], "class": "unknown", "outfit": "ember", "extra": true}) != Catalog.normalize({"outfit": "ember"}):
		return _fail("Unsupported character options must fall back to the catalog defaults.")

	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	if hud == null:
		return _fail("Could not find the multiplayer lobby.")
	var creator: Control = hud.character_creator
	var preview := creator.get_node("%CharacterAvatar") as Node3D
	var expected: Dictionary = PROFILES[role]
	for field: String in expected:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		var options: Dictionary = Catalog.OPTIONS[field]
		picker.select(options.keys().find(expected[field]))
		picker.item_selected.emit(picker.selected)
	var expected_norm := Catalog.normalize(expected)
	if creator.get_profile() != expected_norm or not _avatar_matches(preview, expected_norm):
		return _fail("Preview did not update after selecting character options.")

	var starting_yaw := preview.rotation.y
	var rotate_right := creator.get_node("%RotateRight") as Button
	rotate_right.pressed.emit()
	if is_equal_approx(preview.rotation.y, starting_yaw):
		return _fail("The preview rotation control did not rotate the avatar.")

	hud.name_input.text = role
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if role == "host":
		hud.start_host()
	else:
		hud.start_join()

	var players_root := current_scene.get_node("Players")
	if not await _wait_for(func() -> bool: return _get_player(players_root, role) != null):
		return _fail("%s did not spawn. Lobby status: %s" % [role, hud.status_label.text])
	print("READY ", role)

	if not await _wait_for(func() -> bool: return players_root.get_child_count() == ROLES.size()):
		return _fail("%s did not see all four players." % role)

	for expected_role: String in ROLES:
		var player: Variant = _get_player(players_root, expected_role)
		var expected_peer := Catalog.normalize(PROFILES[expected_role])
		if player == null or player.character_profile != expected_peer:
			return _fail("%s received a different character selection for %s." % [role, expected_role])
		if not _avatar_matches(player.avatar, expected_peer):
			return _fail("%s received a different avatar for %s." % [role, expected_role])
	if args.has("--waystone"):
		var progression_director := current_scene.get_node("GameDirector")
		var passed := await _check_waystone(role, players_root, progression_director)
		if passed and args.has("--progression"):
			passed = await _check_progression(role, players_root, progression_director)
		if role == "host":
			await _wait_for(func() -> bool: return players_root.get_child_count() == 1)
		else:
			await create_timer(0.45 + 0.3 * ROLES.find(role)).timeout
		hud.leave_button.pressed.emit()
		await process_frame
		return passed
	var host_player: Variant = _get_player(players_root, "host")
	var host_leg := host_player.avatar.get_node("Body/LeftLeg") as Node3D
	if role == "host":
		Input.action_press("move_right")
	var saw_running := await _wait_for(func() -> bool:
		return host_player.velocity.length() > 3.0 and absf(host_leg.rotation.x) > 0.13
	)
	if role == "host":
		await create_timer(1.1).timeout
		Input.action_release("move_right")
	if not saw_running:
		return _fail("%s did not animate the host's movement." % role)

	# Free building: client3 places a palisade; every peer must see it.
	var director: Node = current_scene.get_node("GameDirector")
	if role == "host":
		director.get("stash")["wood"] = 30
		director.get("stash")["stone"] = 20
		director.get("stash")["hide"] = 4
		director.get("stash")["fiber"] = 3
		director.set("_dirty", true)
	elif role == "client3":
		if not await _wait_for(func() -> bool: return int(director.get("stash").get("wood", 0)) >= 3):
			return _fail("client3 never received the stash.")
		var me: Node3D = _get_player(players_root, role)
		var spot := Vector3.ZERO
		var found := false
		for offset: Vector3 in [Vector3(0, 0, -2.5), Vector3(2.5, 0, 0), Vector3(-2.5, 0, 0), Vector3(0, 0, 2.5), Vector3(2, 0, -2), Vector3(-2, 0, 2)]:
			spot = me.global_position + offset
			spot.y = 0.0
			if str(director.call("placement_problem", "wall", spot, 45.0, me.global_position)).is_empty():
				found = true
				break
		if not found:
			return _fail("client3 found no free spot for a palisade.")
		director.rpc_id(1, "request_place", "wall", spot, 45.0)
	var placed := await _wait_for(func() -> bool:
		return int(director.call("count_built", "wall")) >= 1 and get_nodes_in_group("camp_structures").size() >= 2
	)
	if not placed:
		return _fail("%s did not see the palisade client3 placed." % role)
	print("PASS ", role, " sees the palisade placed by client3")
	# The remote client builds outside the former arena, crafts, and mines real ore.
	var crafter: Node3D = _get_player(players_root, "client3")
	var crafter_peer := int(str(crafter.name))
	var bench := Vector3(17.0, 0, 35.6)
	if role == "client3":
		crafter.global_position = bench + Vector3(0, 0.05, 2.0)
		await create_timer(0.6).timeout
		director.rpc_id(1, "request_place", "workbench", bench, 0.0)
	if not await _wait_for(func() -> bool: return director.call("count_built", "workbench") == 1):
		return _fail("%s did not see the remote workbench." % role)
	if role == "client3":
		director.rpc_id(1, "request_craft", "stone_pick")
		# Hide becomes leather at the workbench first (processed material).
		director.rpc_id(1, "request_craft", "tanned_leather")
		director.rpc_id(1, "request_craft", "tanned_leather")
		director.rpc_id(1, "request_craft", "leather_armor")
	if not await _wait_for(func() -> bool:
		return director.call("has_gear", crafter_peer, "stone_pick") and crafter.get_node("VisualRoot/CharacterAvatar/Body/Torso/LeatherArmor").visible
	):
		return _fail("%s did not see the equipment client3 crafted." % role)
	print("PASS ", role, " sees the workbench and leather armor client3 crafted")
	var copper := current_scene.get_node("Frontier/Copper_00") as Node3D
	if role == "client3":
		crafter.global_position = copper.global_position + Vector3(0, 0.05, 1.4)
		await create_timer(0.6).timeout
		for i in int(copper.get("max_hits")):
			copper.rpc_id(1, "request_harvest")
	if not await _wait_for(func() -> bool: return int(director.get("stash")["copper"]) > 0 and copper.get("depleted")):
		return _fail("%s did not see the depleted vein and shared copper." % role)
	print("PASS ", role, " sees the depleted vein and shared copper")
	var survival := director.get_node("Survival")
	var berry := current_scene.get_node("Frontier/OrchardFruit0") as Node3D
	if role == "client3":
		crafter.global_position = berry.global_position + Vector3(0, 0.06, 1.65)
		await create_timer(0.5).timeout
		berry.rpc_id(1, "request_harvest")
	if not await _wait_for(func() -> bool: return berry.get("depleted") and survival.call("retained_drops").size() == 1):
		return _fail("%s did not see the fruit drop in the orchard." % role)
	if role == "client3":
		await create_timer(0.42).timeout
		crafter.global_position = berry.global_position + Vector3(0, 0.06, -0.4)
	if not await _wait_for(func() -> bool: return survival.call("status", crafter_peer)["fruit"] == 4 and survival.call("retained_drops").is_empty()):
		return _fail("%s did not see the fruit reach client3's personal inventory." % role)
	print("PASS ", role, " sees fruit collected in the wider world")
	if role == "client3":
		await create_timer(0.42).timeout
		Input.action_press("jump")
	var jumped := await _wait_for(func() -> bool: return crafter.global_position.y > 0.85)
	if role == "client3":
		Input.action_release("jump")
	if not jumped:
		return _fail("%s did not see client3's jump." % role)
	print("PASS ", role, " sees the remote jump")
	print("PASS ", role, " sees all four characters and the host's movement")
	if role == "host":
		if not await _wait_for(func() -> bool: return players_root.get_child_count() == 1):
			return _fail("Host did not remove the players that left.")
	else:
		# Leave one by one so the host can replicate each removal before the next.
		await create_timer(0.5 + 0.65 * ROLES.find(role)).timeout
	hud.leave_button.pressed.emit()
	await process_frame
	return true


func _check_waystone(role: String, players_root: Node, director: Node) -> bool:
	var ruin := current_scene.get_node("Frontier/Waystone") as Ruins
	var west := ruin.get_node("West") as Node3D
	var east := ruin.get_node("East") as Node3D
	var altar := ruin.get_node("Altar") as Node3D
	var player := _get_player(players_root, role) as Node3D
	var position := ruin.global_position + Vector3(-1.35, 0.06, -2.7)
	match role:
		"client1": position = west.global_position + Vector3(1.25, 0.06, 0)
		"client2": position = east.global_position + Vector3(-1.25, 0.06, 0)
		"client3": position = altar.global_position + Vector3(0, 0.06, -1.2)
	player.global_position = position
	player.reset_physics_interpolation()
	if not await _wait_for(func() -> bool:
		for member: Node3D in players_root.get_children():
			if member.global_position.distance_to(ruin.global_position) > 12.0:
				return false
		return true
	):
		return _fail("%s did not see the four players arrive at the sanctuary." % role)
	await create_timer(0.5).timeout
	if role == "client1":
		west.rpc_id(1, "request_use")
	elif role == "client2":
		east.rpc_id(1, "request_use")
	if not await _wait_for(func() -> bool: return ruin.seals == 3):
		return _fail("%s did not see both runes lit by remote players (seals: %d)." % [role, ruin.seals])
	if role == "client3":
		altar.rpc_id(1, "request_use")
	if not await _wait_for(func() -> bool:
		var guardian := _waystone_guardian()
		return ruin.stage == Ruins.Stage.FIGHTING and guardian != null and is_equal_approx(guardian.get("max_health"), 728.5)
	):
		return _fail("%s did not see a Sentinel scaled to four participants." % role)
	if role == "host":
		await create_timer(2.0).timeout
		_waystone_guardian().call("take_damage", 900.0, player)
	if not await _wait_for(func() -> bool: return ruin.stage >= Ruins.Stage.REWARD):
		return _fail("%s did not see the offering unlock." % role)
	if role == "client3":
		altar.rpc_id(1, "request_use")
		altar.rpc_id(1, "request_use")
	if not await _wait_for(func() -> bool:
		return ruin.has_checkpoint() and int(director.get("stash")["crystal"]) == 6
	):
		return _fail("%s did not see the single shared offering and restored checkpoint." % role)
	print("PASS ", role, " sees the co-op ruin, scaled Sentinel and shared offering")
	return true


func _waystone_guardian() -> Node:
	for enemy: Node in get_nodes_in_group("enemies"):
		if enemy.get("kind") == "waystone_sentinel":
			return enemy
	return null


func _check_progression(role: String, players_root: Node, director: Node) -> bool:
	var survival := director.get_node("Survival")
	var local := _get_player(players_root, role) as PlayerController
	var druid := _get_player(players_root, "client3") as PlayerController
	if role == "host":
		var stash: Dictionary = director.get("stash")
		for resource: String in ["fiber", "hide", "leather", "wood", "stone"]:
			stash[resource] = 12
		director.set("_dirty", true)
	if role == "client3":
		var bench := Vector3(17.0, 0, 35.6)
		local.global_position = bench + Vector3(0, 0.06, 2.0)
		await create_timer(0.65).timeout
		director.rpc_id(1, "request_place", "workbench", bench, 0.0)
		if not await _wait_for(func() -> bool: return director.call("count_built", "workbench") == 1):
			return _fail("The remote Druid could not place the workbench.")
		director.rpc_id(1, "request_craft", "health_potion")
		director.rpc_id(1, "request_craft", "leather_armor")
	if not await _wait_for(func() -> bool:
		return survival.call("status", druid.peer_id())["health_potion"] == 1 and director.call("armor_tier", druid.peer_id()) == 1
	):
		return _fail("%s did not receive the Druid's crafted supplies and armor." % role)
	if role == "client3":
		director.rpc_id(1, "request_equip_armor", 0)
	if not await _wait_for(func() -> bool:
		return director.call("armor_tier", druid.peer_id()) == 0 and director.call("has_gear", druid.peer_id(), "leather_armor")
	):
		return _fail("%s did not receive the armor selection independently of ownership." % role)
	if role != "client3" and survival.call("status", local.peer_id())["health_potion"] != 0:
		return _fail("Another player received the Druid's potion.")
	var camp_offset: Vector3 = [
		Vector3(-1.2, 0.06, 1.4), Vector3(0, 0.06, 1.3),
		Vector3(1.4, 0.06, 2.1), Vector3(-1.05, 0.06, 2.35),
	][ROLES.find(role)]
	local.global_position = Data.HEARTH_POS + camp_offset
	local.reset_physics_interpolation()
	await create_timer(0.65).timeout
	survival.rpc_id(1, "request_learn_technique")
	if not await _wait_for(func() -> bool:
		for expected_role: String in ROLES:
			var member := _get_player(players_root, expected_role) as PlayerController
			if member == null or not survival.call("status", member.peer_id())["technique"]:
				return false
		return true
	):
		return _fail("%s did not see all four characters learn their techniques." % role)
	if role in ["host", "client2"]:
		local.call("_face", Vector3.LEFT if role == "host" else Vector3.RIGHT, 0.0, true)
		Input.action_press("dodge")
		await create_timer(0.06).timeout
		Input.action_release("dodge")
	var ranger := _get_player(players_root, "client2") as PlayerController
	var visual := ranger.avatar.get_node("ModularHero")
	if not await _wait_for(func() -> bool:
		var tree := visual.get("tree") as AnimationTree
		return tree.get_meta("last_action", "") == "dodge_roll"
	):
		return _fail("%s did not see the Ranger's new roll on the network." % role)
	if role in ["host", "client2"]:
		await create_timer(0.45).timeout
	Input.action_press("technique")
	await create_timer(0.06).timeout
	Input.action_release("technique")
	if not await _wait_for(func() -> bool: return local.technique_cooldown > 0.0):
		return _fail("%s did not receive approval for the %s technique." % [role, local.class_id])
	print("PASS ", role, " sees personal potions and armor, camp training and uses ", local.class_id, " technique")
	return true


func _avatar_matches(avatar: Node3D, expected: Dictionary) -> bool:
	var body := avatar.get_node("Body") as Node3D
	var guardian := avatar.get_node("Body/GuardianGear") as Node3D
	var arcanist := avatar.get_node("Body/ArcanistGear") as Node3D
	var shield := avatar.get_node("Body/Torso/LeftArm/Shield") as Node3D
	var staff := avatar.get_node("Body/Torso/RightArm/Staff") as Node3D
	return (
		avatar.get("profile") == expected
		and (body.scale.y < 1.0) == (expected["race"] == "dwarf")
		and guardian.visible == (expected["class"] == "guardian")
		and shield.visible == guardian.visible
		and arcanist.visible == (expected["class"] == "arcanist")
		and staff.visible == arcanist.visible
		and (avatar.get_node("Body/RangerGear") as Node3D).visible == (expected["class"] == "ranger")
		and (avatar.get_node("Body/DruidGear") as Node3D).visible == (expected["class"] == "druid")
	)


func _get_player(players_root: Node, display_name: String) -> Node:
	for player: Node in players_root.get_children():
		if player is PlayerController and player.display_name == display_name:
			return player
	return null


func _wait_for(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await create_timer(0.04).timeout
	return true


func _fail(message: String) -> bool:
	push_error(message)
	return false
