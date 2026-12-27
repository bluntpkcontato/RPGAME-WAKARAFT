extends SceneTree
## Records the same scripted routine with the old movement and with the new
## motion layer, checks the 8 directions and that the body is not affected.
##   godot --path . --script res://tests/motion_capture.gd --fixed-fps 60 -- <out> <hero class>

const SpriteMotion = preload("res://scripts/player/sprite_motion.gd")
## [name, frames, direction index or -1, attack at start]
const ROUTINE := [["idle", 90, -1], ["walk", 60, 6], ["walk_back", 60, 2], ["run_down", 40, 0],
	["run_up", 40, 4], ["stop", 45, -1], ["attack", 40, -1], ["hit", 30, -1]]

var _out := ""
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var hero_class := args[1] if args.size() > 1 else "guardian"
	await _run(hero_class)
	print("MOTION ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	_failures += 0 if ok else 1


func _run(hero_class: String) -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": hero_class, "race": "human"})
	hud.name_input.text = "Teste"
	hud.port_input.text = "57752"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.call("_enter_phase", "day")
	await create_timer(6.0).timeout
	var home := player.global_position
	var visual: Node3D = player.find_child("SpriteHero", true, false)
	# The script drives the body itself, so the controller stays out of the way.
	player.set_physics_process(false)
	player.set_process(false)
	var avatar: Node = visual.get_parent()

	for pass_name: String in ["antes", "depois"]:
		SpriteMotion.enabled = pass_name == "depois"
		var folder := _out.path_join(pass_name)
		DirAccess.make_dir_recursive_absolute(folder)
		player.global_position = home
		player.reset_physics_interpolation()
		var frame := 0
		for part: Array in ROUTINE:
			var direction: int = part[2]
			var velocity := Vector3.ZERO
			if direction >= 0:
				var cam := root.get_camera_3d()
				var right := Vector3(cam.global_basis.x.x, 0, cam.global_basis.x.z).normalized()
				var toward := Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized()
				var angle := direction * TAU / 8.0
				var facing := toward * cos(angle) - right * sin(angle)
				(avatar.get_parent() as Node3D).look_at((avatar.get_parent() as Node3D).global_position + facing)
				velocity = facing * (5.5 if str(part[0]).begins_with("run") else 2.4)
			if part[0] == "attack":
				avatar.call("play_action", "attack", 0, 0.55)
			if part[0] == "hit":
				avatar.call("play_action", "hit")
			for i in int(part[1]):
				player.global_position += velocity / 60.0
				avatar.set("ground_speed", velocity.length())
				avatar.set("_motion_ratio", velocity.length() / 5.5)
				visual.set("ratio", velocity.length() / 5.5)
				await RenderingServer.frame_post_draw
				if frame % 3 == 0:
					var centre := root.get_camera_3d().unproject_position(player.global_position + Vector3(0, 0.9, 0))
					var image := root.get_texture().get_image()
					var rect := Rect2i(int(centre.x) - 80, int(centre.y) - 80, 160, 150)
					image.get_region(rect).save_png(folder.path_join("%04d.png" % (frame / 3)))
				frame += 1

	# Turning covers all 8 columns, and the drawing never moves the body.
	var sprite: Sprite3D = visual.get("_sprite")
	var columns := {}
	var before := player.global_position
	for i in 8:
		(avatar.get_parent() as Node3D).rotation.y = i * TAU / 8.0
		for f in 24:
			await process_frame
		columns[sprite.frame % 8] = true
	_check(columns.size() == 8, "8 direction columns (%d)" % columns.size())
	_check(player.global_position.distance_to(before) < 0.001, "body position untouched")
	_check(sprite.global_position.distance_to(player.global_position) < 1.0, "drawing stays on the body")
