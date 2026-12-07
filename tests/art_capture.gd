extends SceneTree
## Captures the forest passage (camp fire -> north forest gate) by day and by
## night with the game camera, a player in the scene and the HUD active.
## Needs a window (not --headless):
##   godot --path . --script res://tests/art_capture.gd -- C:/tmp/shots

const MAIN_SCENE := "res://scenes/world/main.tscn"
const Telegraph = preload("res://scripts/combat/telegraph.gd")
const PROFILE := {"race": "human", "class": "guardian", "hair": "short", "hair_color": "chestnut", "outfit": "pine"}
const STAND := Vector3(0.6, 0.05, -8.3)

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
	hud.port_input.text = "57455"
	hud.host_button.pressed.emit()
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

	# Light the camp like a group would on day one: hearth and gate torch.
	director.get("stash")["wood"] = 30
	director.get("stash")["stone"] = 20
	for id: String in ["hearth", "torch_gate"]:
		var site: Node3D = director.get_node("CampStructures/Build_" + id)
		player.global_position = site.global_position + Vector3(0, 0.1, 1.2)
		await _frames(2)
		director.call("handle_site_request", id, "build", 1)
	director.get("stash")["wood"] = 12
	director.get("stash")["stone"] = 7

	_place(player)
	director.call("_enter_phase", "day")
	director.set("phase_time", director.get("phase_length") * 0.45)
	await create_timer(3.0).timeout
	_place(player)
	await create_timer(0.6).timeout
	await _shot("passage_day")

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

	hud.leave_button.pressed.emit()
	await _frames(3)
	return true


func _place(player: Node3D) -> void:
	player.global_position = STAND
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
