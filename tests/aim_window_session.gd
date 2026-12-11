extends SceneTree
## Hands-on aim check with a real window (not part of the headless suite):
## hosts a Ranger at the foot of the Spirit Butte with a still wolf up on its
## ledge and a second one down by the hero, then logs once a second the mouse,
## the aim point and both wolves' health while a person (or a desktop driver)
## moves the mouse and shoots.
##   godot --path . --script res://tests/aim_window_session.gd -- [seconds]

const Catalog = preload("res://scripts/player/character_catalog.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")


func _initialize() -> void:
	var seconds := 150.0
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_float():
		seconds = float(args[0])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-aim-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	picker.select(Catalog.OPTIONS["class"].keys().find("ranger"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = "Mira"
	hud.port_input.text = "57533"
	hud.start_host()
	for i in 15:
		await physics_frame
	var player: Node3D = current_scene.get_node("Players/1")
	var butte := Vector2(-74.0, -40.0)
	var form: Dictionary = WorldTerrain.CLIMB_FORMATIONS[3]
	# Find a side of the butte with a clear line from the hero to the ledge
	# (the boulders around its foot are solid and give cover elsewhere).
	var foot := Vector3.ZERO
	var ledge := Vector3.ZERO
	for step in 48:
		var angle := float(step) * TAU / 48.0
		var out := Vector2.from_angle(angle)
		foot = WorldTerrain.snap(Vector3(butte.x + out.x * (float(form["shelf_base"]) + 7.0), 0, butte.y + out.y * (float(form["shelf_base"]) + 7.0)), 0.1)
		var r := lerpf(float(form["summit_base"]), float(form["shelf_top"]), 0.5)
		ledge = WorldTerrain.snap(Vector3(butte.x + out.x * r, 0, butte.y + out.y * r), 0.08)
		if bool(director.call("clear_point", foot + Vector3(0, 1.1, 0), ledge + Vector3(0, 0.93, 0))):
			print("SESSION clear side at %d deg" % int(rad_to_deg(angle)))
			break
	player.global_position = foot
	var high: Node3D = director.call("_spawn_creature", "wolf", ledge)
	high.name = "LedgeWolf"
	high.set_physics_process(false)
	var near: Node3D = director.call("_spawn_creature", "wolf", WorldTerrain.snap(foot + Vector3(6, 0, 2), 0.08))
	near.name = "GroundWolf"
	near.set_physics_process(false)
	print("SESSION ready: hero %s, ledge wolf %s (%.1f m up), ground wolf %s" % [foot, ledge, ledge.y - foot.y, near.global_position])
	var cam := root.get_camera_3d()
	var left := seconds
	while left > 0.0:
		await create_timer(1.0).timeout
		left -= 1.0
		if not is_instance_valid(player):
			break
		var mouse := root.get_mouse_position()
		var aim: Vector3 = player.call("aim_point")
		var on_screen := cam.unproject_position(aim) if cam != null and not cam.is_position_behind(aim) else Vector2(-1, -1)
		print("T%03d mouse=%s mode=%d aim=%s aim_on_screen=%s ledge_hp=%s ground_hp=%s ledge_on_screen=%s ground_on_screen=%s" % [
			int(seconds - left), Vector2i(mouse), Input.mouse_mode, Vector3i(aim), Vector2i(on_screen),
			(high.get("health") if is_instance_valid(high) else "dead"), (near.get("health") if is_instance_valid(near) else "dead"),
			Vector2i(cam.unproject_position(ledge + Vector3(0, 0.9, 0))) if is_instance_valid(high) else Vector2i(-1, -1),
			Vector2i(cam.unproject_position(near.global_position + Vector3(0, 0.9, 0))) if is_instance_valid(near) else Vector2i(-1, -1)])
	quit(0)
