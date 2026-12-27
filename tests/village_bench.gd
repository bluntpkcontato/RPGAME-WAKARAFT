extends SceneTree
## Bancada rápida: só o castelo ou só a vila, com o sol e o ambiente do jogo (sem o resto do mundo).
##   godot --disable-vsync --path . --script res://tests/village_bench.gd -- castelo|vila <pasta> [foto ...]
##   jogo:nome:x:z:dist[:pitch]   ar:nome:x:y:z:tx:ty:tz[:fov]   some:Casca|Frente   volta
const Village = preload("res://scripts/world/village.gd")
const Data = preload("res://scripts/game/game_data.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(80).timeout.connect(func(): quit(2))
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var t0 := Time.get_ticks_msec()
	var main := (load("res://scenes/world/main.tscn") as PackedScene).instantiate()
	var stage := Node3D.new()
	root.add_child(stage)
	for id: String in ["WorldEnvironment", "Sun", "Ground"]:
		var n := main.get_node(id)
		main.remove_child(n)
		n.owner = null
		stage.add_child(n)
	main.free()
	WorldTerrain.build_ground(stage.get_node("Ground"))
	print("CHAO ", Time.get_ticks_msec() - t0)
	var center: Vector3 = Data.VILLAGE_CENTER
	var thing: Node3D
	if args[0] == "castelo":
		thing = Village.Castle.new()
		thing.position = center + Village.CASTLE_AT
	else:
		thing = Village.new()
		thing.position = center
	stage.add_child(thing)
	print("OBRA ", Time.get_ticks_msec() - t0)
	var cam := Camera3D.new()
	cam.far = 600.0
	stage.add_child(cam)
	cam.make_current()
	(stage.get_node("Sun") as DirectionalLight3D).directional_shadow_max_distance = 110.0
	for spec: String in args.slice(2):
		var p := spec.split(":")
		if p[0] == "some" or p[0] == "volta":
			for id: String in ["Casca", "Frente"]:
				for n: Node3D in thing.find_children(id, "Node3D", true, false):
					n.visible = p[0] == "volta" or not id in p[1]
			continue
		if p[0] == "ar":
			cam.global_position = center + Vector3(float(p[2]), float(p[3]), float(p[4]))
			cam.look_at(center + Vector3(float(p[5]), float(p[6]), float(p[7])))
			cam.fov = float(p[8]) if p.size() > 8 else 40.0
		else:
			var aim := WorldTerrain.snap(center + Vector3(float(p[2]), 0, float(p[3]))) + Vector3.UP
			var pitch := deg_to_rad(float(p[5]) if p.size() > 5 else 45.0)
			cam.fov = 30.0
			cam.global_position = aim + (Vector3(1, 0, 1).normalized() * cos(pitch) + Vector3.UP * sin(pitch)) * float(p[4])
			cam.look_at(aim)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(p[1] + ".png"))
		print("FOTO ", p[1], " ", Time.get_ticks_msec() - t0, " chamadas ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tri ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
