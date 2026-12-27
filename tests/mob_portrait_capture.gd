extends SceneTree
## Fotos grandes dos mobs no jogo (contorno, pintura) e da morte deles, com luz de meio-dia.
##   godot --path . --script res://tests/mob_portrait_capture.gd -- <pasta> <mob> [mob ...]
const CELL := Vector2i(800, 600)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = CELL
	create_timer(90.0).timeout.connect(func() -> void: quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 47400 + randi() % 150, "Foto", {"class": "guardian"})
	await create_timer(1.0).timeout
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.fov = 30.0
	current_scene.add_child(cam)
	for kind: String in args.slice(1):
		var enemy: Node3D = director.call("_spawn_creature", kind, WorldTerrain.snap(Vector3(3, 0, 13), 0.05))
		enemy.set_physics_process(false)
		enemy.rotation.y = PI * 0.82
		await create_timer(1.6).timeout
		var visual: Variant = enemy.get("_sprite_visual")
		var tall := float(visual.call("bar_height")) if visual != null else 4.6 * float(enemy.get("data").get("scale", 1.0))
		var look := enemy.global_position + Vector3.UP * tall * 0.45
		cam.global_position = look + Vector3(0.1, 0.5, 1.0).normalized() * (tall * 2.2 + 2.2)
		cam.look_at(look)
		cam.make_current()
		var sheet := Image.create(CELL.x * 3, CELL.y, false, Image.FORMAT_RGB8)
		await create_timer(0.4).timeout
		await _shot(sheet, 0)
		enemy.set_physics_process(true)
		enemy.call("take_damage", 1e7)
		await create_timer(0.5).timeout
		await _shot(sheet, 1)
		await create_timer(1.0).timeout
		await _shot(sheet, 2)
		sheet.save_png(args[0].path_join("foto_%s.png" % kind))
		print("FOTO ", kind)
	quit(0)


func _shot(sheet: Image, at: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * at, 0))
