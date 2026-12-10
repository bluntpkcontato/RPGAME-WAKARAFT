extends SceneTree
## Captures the forest passage (camp fire -> north forest gate) by day and by
## night with the game camera, a player in the scene and the HUD active.
## Needs a window (not --headless):
##   godot --path . --script res://tests/art_capture.gd -- C:/tmp/shots

const MAIN_SCENE := "res://scenes/world/main.tscn"
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const PROFILE := {"race": "human", "class": "guardian", "hair": "short", "hair_color": "chestnut", "outfit": "pine"}
const STAND := Vector3(0.6, 0.05, -8.3)
const FOREST_SPOTS := {"forest_west": Vector3(-10.2, 0.05, -6.6), "forest_south": Vector3(-3.0, 0.05, 10.6)}

var _shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("art_capture")
	var ok := await _run()
	print("ART CAPTURE ", "DONE -> " + _shots if ok else "FAIL")
	quit(0 if ok else 1)


func _run() -> bool:
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	await _frames(5)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var creator: Control = hud.character_creator
	for field: String in PROFILE:
		var picker := creator.find_child(field.capitalize() + "Picker", true, false) as OptionButton
		var options: Dictionary = preload("res://scripts/player/character_catalog.gd").OPTIONS[field]
		picker.select(options.keys().find(PROFILE[field]))
		picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Aventureiro"
	await _frames(4)
	await _shot("lobby")
	# The creator is step 2 of the front-end; capture it with the face close-up.
	hud.call("_go_to", 2)
	creator.call("_set_tab", "face")
	await create_timer(1.0).timeout
	await _shot("lobby_face_closeup")
	hud.port_input.text = "57455"
	hud.start_host()
	var players_root := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players_root.get_child_count() == 0:
		if Time.get_ticks_msec() > deadline:
			push_error("player did not spawn")
			return false
		await create_timer(0.05).timeout
	var player: Node3D = players_root.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await _frames(10)

	# A small camp a group could raise on day one, placed freely: the stone
	# hearth, a tent, two palisades and a torch by the trail.
	director.get("stash")["wood"] = 60
	director.get("stash")["stone"] = 30
	player.global_position = Vector3(-2.85, 0.1, 0.6)
	await _frames(2)
	director.call("handle_site_request", "hearth", "build", 1)
	player.global_position = Vector3(-4.5, 0.1, -2.5)
	await _frames(2)
	# The workbench first: the tent and the chest need one nearby.
	for entry: Array in [["workbench", Vector3(-2.4, 0, -4.6), 0.0], ["tent", Vector3(-6.5, 0, -4.0), 340.0],
			["wall", Vector3(-6.6, 0, -0.6), 90.0], ["wall", Vector3(-6.6, 0, 1.8), 90.0], ["torch", Vector3(-1.0, 0, -2.5), 0.0]]:
		director.rpc_id(1, "request_place", entry[0], entry[1], entry[2])
	# The chest goes on the first free spot beside the tent.
	for spot: Vector3 in [Vector3(-5.0, 0, -1.6), Vector3(-4.4, 0, -2.4), Vector3(-8.6, 0, -2.6), Vector3(-4.0, 0, 3.0)]:
		if str(director.call("placement_problem", "chest", spot, 20.0, player.global_position)).is_empty():
			director.rpc_id(1, "request_place", "chest", spot, 20.0)
			break
	director.get("stash")["wood"] = 12
	director.get("stash")["stone"] = 7

	_place(player)
	director.call("_enter_phase", "day")
	director.set("phase_time", director.get("phase_length") * 0.45)
	await create_timer(3.0).timeout
	_place(player)
	await create_timer(0.6).timeout
	await _shot("passage_day")
	await _forest_shots(player, "day")

	# The camp the players raised, the minimal HUD, build mode (B) and the room menu (Esc).
	_place(player, Vector3(-3.6, 0.05, 2.6))
	await create_timer(1.0).timeout
	await _shot("camp_day")
	var build: Control = current_scene.find_child("BuildMode", true, false)
	player.get_node("VisualRoot").rotation.y = deg_to_rad(150.0)
	build.call("set_active", true)
	build.call("select", GameData.BUILD_ORDER.find("cabin"))
	await create_timer(0.5).timeout
	await _shot("build_mode")
	build.call("set_active", false)
	var game_hud: Control = current_scene.find_child("GameHud", true, false)
	if game_hud != null:
		game_hud.call("set_menu_open", true)
		await create_timer(0.3).timeout
		await _shot("room_menu")
		game_hud.call("set_menu_open", false)
	# The workbench menu (hold E next to it).
	director.get("stash")["essence"] = 4
	_place(player, Vector3(-2.4, 0.05, -3.2))
	await create_timer(0.4).timeout
	var craft: Control = current_scene.find_child("CraftMenu", true, false)
	craft.call("open_for", player)
	craft.call("craft", 0)
	await create_timer(0.5).timeout
	await _shot("craft_menu")
	director.get("stash")["hide"] = 5
	craft.call("craft", GameData.RECIPE_ORDER.find("planks"))
	await create_timer(0.4).timeout
	await _shot("craft_materials")
	craft.call("set_open", false)
	var bag: Control = game_hud.get_node("Inventory") if game_hud != null else null
	if bag != null:
		bag.call("open_for", player, director)
		await create_timer(0.3).timeout
		await _shot("backpack")
		bag.call("close_inventory")

	director.call("_enter_phase", "dusk")
	await create_timer(0.5).timeout
	director.call("_enter_phase", "night")
	director.set("phase_time", director.get("phase_length") * 0.42)
	await create_timer(3.5).timeout
	_place(player)
	# An incoming strike next to the player, to judge readability at night.
	Telegraph.spawn(director, "cone", STAND + Vector3(1.6, 0, -1.4), deg_to_rad(-135.0), {"range": 2.6, "angle": 70.0}, 2.0)
	for i in 9:
		await create_timer(0.1).timeout
	await _shot("passage_night")
	await _forest_shots(player, "night")

	hud.leave_button.pressed.emit()
	await _frames(3)
	return true


func _forest_shots(player: Node3D, phase: String) -> void:
	for spot: String in FOREST_SPOTS:
		_place(player, FOREST_SPOTS[spot])
		await create_timer(1.2).timeout
		_place(player, FOREST_SPOTS[spot])
		await create_timer(0.3).timeout
		await _shot(spot + "_" + phase)


func _place(player: Node3D, at := STAND) -> void:
	player.global_position = at
	player.get_node("VisualRoot").rotation.y = deg_to_rad(35.0)
	player.reset_physics_interpolation()


func _shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shots)
	image.save_png(_shots.path_join(shot_name + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame
