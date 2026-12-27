extends SceneTree
## Plays real actions (hit a creature, work a tree and a rock, run, cast) and saves the frames.
##   godot --path . --script res://tests/vfx_capture.gd --fixed-fps 60 -- <out> <class>

var _out := ""
var _player: Node3D
var _failures := 0
var _seen := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var hero_class := args[1] if args.size() > 1 else "guardian"
	await _run(hero_class)
	print("VFX ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _run(hero_class: String) -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": hero_class, "race": "human"})
	hud.name_input.text = "Teste"
	hud.port_input.text = "57761"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	_player = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.call("_enter_phase", "day")
	await create_timer(6.0).timeout
	var home := _player.global_position
	node_added.connect(func(node: Node) -> void:
		if node.name.begins_with("steel_") or node.name.begins_with("ice_") or node.name.begins_with("arrow_"):
			_seen[node] = true)

	var trees: Array = []
	var rocks: Array = []
	for node: Node in current_scene.find_children("*", "Node3D", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path.ends_with("resource_node.gd"):
			if node.resource == "wood":
				trees.append(node)
			elif node.resource == "stone":
				rocks.append(node)
	var nearest := func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(home) < b.global_position.distance_to(home)
	trees.sort_custom(nearest)
	rocks.sort_custom(nearest)

	for pass_name: String in ["depois"]:
		_seen.clear()
		# Combat: a creature in front, the hero attacking it.
		_stand(home, Vector3.RIGHT)
		var mob: Node3D = director.call("_spawn_creature", "goblin", home + Vector3(1.5, 0, 0))
		mob.set_physics_process(false)
		await create_timer(0.6).timeout
		# Ranged heroes aim with the mouse: point it at the creature.
		Input.warp_mouse(root.get_camera_3d().unproject_position(mob.global_position + Vector3(0, 0.6, 0)))
		await _record(pass_name + "/combate", 90, "attack", 18)
		if is_instance_valid(mob):
			mob.call("take_damage", 9999.0, _player)
		await _record(pass_name + "/morte", 40)
		# Gathering: the same swing on a tree and on a rock.
		for entry: Array in [["madeira", trees], ["pedra", rocks]]:
			var list: Array = entry[1]
			if list.is_empty():
				continue
			var node: Node3D = list[0 if pass_name == "antes" else mini(1, list.size() - 1)]
			var side := Vector3(node.interaction_radius() * 0.6, 0, 0)
			_stand(node.global_position - side, Vector3.RIGHT)
			await create_timer(1.0).timeout
			await _record(pass_name + "/" + str(entry[0]), 100, "attack", 20)
		# Movement: run and roll.
		_stand(home, Vector3.RIGHT)
		await create_timer(1.0).timeout
		Input.action_press("move_right")
		await _record(pass_name + "/corrida", 70)
		Input.action_release("move_right")
		# The class special.
		_stand(home, Vector3.RIGHT)
		await create_timer(1.0).timeout
		await _record(pass_name + "/especial", 80, "special", 80)
		if pass_name == "depois":
			_check(not _seen.is_empty(), "drawn effects spawned (%d)" % _seen.size())
		await create_timer(2.0).timeout
	_check(get_nodes_in_group("pixel_fx").is_empty(), "every effect freed itself")


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	_failures += 0 if ok else 1


func _stand(at: Vector3, facing: Vector3) -> void:
	_player.global_position = at
	(_player.get_node("VisualRoot") as Node3D).look_at((_player.get_node("VisualRoot") as Node3D).global_position + facing)
	_player.reset_physics_interpolation()


## Saves every third frame around the hero, pressing `action` now and then.
func _record(folder: String, frames: int, action := "", every := 0) -> void:
	var path := _out.path_join(folder)
	DirAccess.make_dir_recursive_absolute(path)
	for i in frames:
		if not action.is_empty() and every > 0 and i % every == 5:
			Input.action_press(action)
		elif not action.is_empty() and Input.is_action_pressed(action):
			Input.action_release(action)
		await RenderingServer.frame_post_draw
		if i % 3 == 0:
			var centre := root.get_camera_3d().unproject_position(_player.global_position + Vector3(0, 0.9, 0))
			var rect := Rect2i(int(centre.x) - 200, int(centre.y) - 170, 400, 300)
			var image := root.get_texture().get_image()
			rect = rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
			image.get_region(rect).save_png(path.path_join("%04d.png" % (i / 3)))
	if not action.is_empty():
		Input.action_release(action)
