extends SceneTree
## Filma cada mob no mundo real: anda, corre fazendo curva, prepara e dá os golpes.
##   godot --path . --script res://tests/mob_motion_capture.gd -- <pasta> [mob ...]
## Uma folha por mob: linhas = andar, correr em curva, golpe normal, golpe "cue".

const MobModelVisual = preload("res://scripts/enemies/mob_model_visual.gd")
const COLS := 8
const CELL := Vector2i(300, 220)

var _cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var kinds: Array = args.slice(1) if args.size() > 1 else ["tiger", "boar", "wolf", "scorpion_fox"]
	root.size = Vector2i(1200, 880)
	create_timer(100.0).timeout.connect(func() -> void: quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 47600 + randi() % 300, "Filme", {"class": "guardian"})
	await create_timer(1.0).timeout
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.fov = 30.0
	current_scene.add_child(_cam)
	for kind: String in kinds:
		await _film(director, kind, out)
	quit(0)


func _film(director: Node, kind: String, out: String) -> void:
	var at := WorldTerrain.snap(Vector3(0, 0, 16), 0.05)
	var enemy: Node3D = director.call("_spawn_creature", kind, at)
	if enemy == null:
		print("SEM ", kind)
		return
	enemy.set_physics_process(false)
	await create_timer(0.6).timeout
	var visual: Node3D = enemy.get("_sprite_visual")
	var tall := float(visual.call("bar_height")) if visual != null else 1.8
	var walk := float(MobModelVisual.WALK_MPS.get(kind, 1.5))
	var run := float(MobModelVisual.RUN_MPS.get(kind, 3.5))
	var sheet := Image.create(CELL.x * COLS, CELL.y * 4, false, Image.FORMAT_RGB8)
	enemy.rotation.y = -PI / 2.0
	await _row(sheet, 0, enemy, tall, walk, 0.0, 1.4)
	await _row(sheet, 1, enemy, tall, run, 1.6, 1.2)
	for style: Array in [["", 2], ["grave" if kind in ["skeleton_mage"] else "sweep", 3]]:
		enemy.rotation.y = -PI / 2.0
		enemy.global_position = at
		await create_timer(0.5).timeout
		if visual != null:
			visual.call("begin_windup", 0.6, 0.7, style[0])
		enemy.set("state", "windup")
		await _row(sheet, style[1], enemy, tall, 0.0, 0.0, 1.3, true)
		enemy.set("state", "chase")
	sheet.save_png(out.path_join("filme_%s.png" % kind))
	print("FILME ", kind)
	enemy.queue_free()
	await process_frame


func _row(sheet: Image, row: int, enemy: Node3D, tall: float, speed: float, turn: float, seconds: float, hit := false) -> void:
	var t := -0.5 if not hit else 0.0
	var shot := 0
	var last := Time.get_ticks_usec()
	while shot < COLS:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := minf((now - last) / 1e6, 0.1)
		last = now
		t += dt
		enemy.rotation.y += turn * dt
		if speed > 0.0:
			enemy.global_position = WorldTerrain.snap(enemy.global_position - enemy.global_basis.z * speed * dt, 0.05)
		if hit and t >= 0.6 and str(enemy.get("state")) == "windup":
			enemy.set("state", "strike")
		var look := enemy.global_position + Vector3.UP * tall * 0.42
		_cam.global_position = look + Vector3(0.25, 0.62, 1.0).normalized() * (tall * 2.6 + 3.4)
		_cam.look_at(look)
		_cam.make_current()
		if t >= seconds * shot / COLS:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * shot, CELL.y * row))
			shot += 1
