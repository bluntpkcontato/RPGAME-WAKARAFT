extends SceneTree

const Catalog = preload("res://scripts/player/character_catalog.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"
const ROLES := ["host", "client1", "client2", "client3"]
const PROFILES := {
	"host": {"race": "dwarf", "class": "arcanist", "hair": "tied", "hair_color": "copper", "beard": "long", "skin": "brown", "outfit": "plum"},
	"client1": {"race": "human", "class": "guardian", "hair": "bald", "hair_color": "black", "beard": "none", "skin": "fair", "outfit": "ember"},
	"client2": {"race": "elf", "class": "ranger", "hair": "long", "hair_color": "silver", "beard": "none", "skin": "tan", "outfit": "slate"},
	"client3": {"race": "orc", "class": "druid", "hair": "short", "hair_color": "chestnut", "beard": "trimmed", "skin": "deep", "outfit": "pine"},
}


func _initialize() -> void:
	var passed := await _run()
	quit(0 if passed else 1)


func _run() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not ROLES.has(args[0]):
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
