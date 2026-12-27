extends SceneTree
## Custo do chão novo x antigo (mesma rodada) e da luta em Azhar. -- azhar | <pasta com ground/trail.gdshader antigos> <pasta de fotos>
const Map = preload("res://scripts/world/desert_map.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
func _initialize() -> void:
	process_frame.connect(func() -> void:
		paused = false
		root.position = Vector2i(-4000,60))
	run.call_deferred()

func measure(label: String,frames := 150) -> void:
	for i in 30:
		await process_frame
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var wall: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		wall.append((now-last)/1000.)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())+Performance.get_monitor(Performance.TIME_PROCESS)*1000.)
	for list: Array[float] in [gpu,cpu,wall]:
		list.sort()
	print("PERF %-26s gpu %.2f  quadro %.2f (p95 %.2f) ms  %d fps" % [label,gpu[frames/2],wall[frames/2],wall[int(frames*.95)],roundi(1000./wall[frames/2])])

func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	var rq := root.get_node_or_null("RenderQuality")
	if rq!=null:
		rq.call("set_display_mode","windowed",false)
		rq.call("set_quality","high",false)
		rq.call("set_vsync",false,false)
	Engine.max_fps = 0
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Medida"
	hud.port_input.text = "57997"
	hud.address_input.text = "127.0.0.1"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count()==0:
		await process_frame
	var hero: Variant = players.get_child(0)
	hero.max_health = 1e6
	hero.health = 1e6
	hero.immortal = true
	Storm.forced = 0.
	director.phase_time = director.phase_length*.42
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await create_timer(8.).timeout
	var fresh := {}
	for file: String in ["ground","trail"]:
		fresh[file] = (load("res://shaders/%s.gdshader"%file) as Shader).code
	for spot: Array in [] if args[0]=="azhar" else [["floresta",Vector3(12,0,30)],["estrada",Vector3(-98,0,12)]]:
		hero.global_position = spot[1]+Vector3.UP*(WorldTerrain.height_at(spot[1].x,spot[1].z)+.1)
		await create_timer(2.).timeout
		for turn in 2:
			for old: bool in [true,false]:
				for file: String in fresh:
					(load("res://shaders/%s.gdshader"%file) as Shader).code = FileAccess.get_file_as_string(args[0].path_join(file+".gdshader")) if old else fresh[file]
				await create_timer(.7).timeout
				await measure("%s chão %s"%[spot[0],"antigo" if old else "novo"],120)
	if args[0]!="azhar":
		hero.global_position = Map.world(Vector2(-59,24),.14)
		await create_timer(2.5).timeout
		await measure("azhar praça")
	hero.global_position = Map.world(Map.ZAHRA+Vector2(-14,2),.14)
	hero.rotation.y = -PI*.5
	await create_timer(5.).timeout
	await measure("zahra por dentro")
	hero.global_position = Map.world(Vector2(0,-40),.14)
	await create_timer(1.5).timeout
	await measure("azhar arena com chefe",60)
	for i in 6:
		director.call("_spawn_creature",["sun_scarab","dune_scorpion","azhar_warden","sun_mummy"][i%4],Map.world(Vector2(cos(i*1.05)*7,-40+sin(i*1.05)*7),.14))
	print("T ",Time.get_ticks_msec())
	for i in 4:
		await create_timer(1.).timeout
		print("T ",Time.get_ticks_msec()," fps ",Engine.get_frames_per_second()," física ",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.," processo ",Performance.get_monitor(Performance.TIME_PROCESS)*1000.," vivo ",hero.downed)
	await measure("azhar luta 6 + chefe",240)
	for foe in director.get_enemies():
		if foe.kind!="dune_devourer":
			foe.queue_free()
	for i in 6:
		director.call("_spawn_creature",["glass_basilisk","bone_vulture","mirage_djinn"][i%3],Map.world(Vector2(cos(i*1.05)*7,-40+sin(i*1.05)*7),.14))
	await create_timer(2.5).timeout
	await measure("azhar luta 6 novos + chefe",240)
	Storm.forced = 1.
	await create_timer(4.).timeout
	await measure("azhar luta + tempestade",200)
	quit(0)
