extends SceneTree

const Catalog = preload("res://scripts/player/character_catalog.gd")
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
	if creator.get_profile() != expected or not _avatar_matches(preview, expected):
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
		hud.host_button.pressed.emit()
	else:
		hud.join_button.pressed.emit()

	var players_root := current_scene.get_node("Players")
	if not await _wait_for(func() -> bool: return _get_player(players_root, role) != null):
		return _fail("%s did not spawn. Lobby status: %s" % [role, hud.status_label.text])
	print("READY ", role)

	if not await _wait_for(func() -> bool: return players_root.get_child_count() == ROLES.size()):
		return _fail("%s did not see all four players." % role)

	for expected_role: String in ROLES:
		var player: Variant = _get_player(players_root, expected_role)
		if player == null or player.character_profile != PROFILES[expected_role]:
			return _fail("%s received a different character selection for %s." % [role, expected_role])
		if not _avatar_matches(player.avatar, PROFILES[expected_role]):
			return _fail("%s received a different avatar for %s." % [role, expected_role])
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
	for player: Variant in players_root.get_children():
		if player.display_name == display_name:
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
