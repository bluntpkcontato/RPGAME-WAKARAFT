extends SceneTree
## Onde vai o processador numa luta no mato: tempo do quadro, partes do motor e custo por script.
##   godot --path . --script res://tests/fight_cpu_bench.gd -- [low|medium|high]
const Terrain := preload("res://scripts/world/world_terrain.gd")
const PACK := ["spider", "spider", "zoifly", "boar", "goblin", "goblin", "wolf", "slime"]
var _d: Node
var _p: CharacterBody3D
var _at := Vector3.ZERO

func _initialize() -> void:
	create_timer(170.0).timeout.connect(func() -> void: print("TEMPO"); quit(2))
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "druid", "race": "human"})
	hud.name_input.text = "Banco"
	hud.port_input.text = "57895"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	_p = players.get_child(0)
	_d = current_scene.get_node("GameDirector")
	_d.set("autosave", false)
	_d.set("character_save_enabled", false)
	_d.call("_enter_phase", "day")
	_p.set("max_health", 1e6)
	_p.set("health", 1e6)
	var rq := root.get_node("RenderQuality")
	rq.call("set_quality", args[0] if args.size() > 0 else "high", false)
	rq.call("set_vsync", false, false)
	await create_timer(10.0).timeout
	Engine.max_fps = 0
	_at = Terrain.snap(Vector3(60, 0, 20)) + Vector3.UP * 0.1
	_p.global_position = _at
	current_scene.get_node("CameraRig").call("set_target", _p, true)
	await create_timer(3.0).timeout
	await _measure("parado", 5.0, false)
	for i in PACK.size():
		var mob: Node3D = _d.call("_spawn_creature", PACK[i], Terrain.snap(_at + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / PACK.size()) * 5.0))
		mob.set("max_health", 1e6)
		mob.set("health", 1e6)
	await create_timer(1.5).timeout
	await _measure("luta", 8.0, true)
	_scripts("_process")
	_scripts("_physics_process")
	_bodies()
	# quanto da física é script e quanto é do motor: desliga os scripts e depois o motor
	for mob: Node in get_nodes_in_group("enemies"):
		mob.set_physics_process(false)
	await create_timer(0.5).timeout
	await _measure("sem física dos bichos", 3.0, false)
	for node: Node in root.find_children("*", "", true, false):
		if node.is_physics_processing():
			node.set_physics_process(false)
	await create_timer(0.5).timeout
	await _measure("sem física de script", 3.0, false)
	PhysicsServer3D.set_active(false)
	await create_timer(0.5).timeout
	await _measure("sem motor de física", 3.0, false)
	quit()


func _bodies() -> void:
	var kinds := {}
	for node: Node in root.find_children("*", "CollisionObject3D", true, false):
		var tag := node.get_class()
		if node is Area3D:
			tag += " monitora" if (node as Area3D).monitoring else " parada"
		kinds[tag] = int(kinds.get(tag, 0)) + 1
	print("corpos ", kinds, " ativos ", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), " pares ", Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))

func _measure(title: String, seconds: float, fight: bool) -> void:
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var sum := [0.0, 0.0, 0.0, 0.0]
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var start := last
	var next := 0.0
	var beat := 0
	while last - start < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		sum[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum[2] += RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
		sum[3] += RenderingServer.viewport_get_measured_render_time_gpu(view)
		if fight and (now - start) / 1e6 > next:
			next += 0.4
			beat += 1
			_p.set("mana", _p.get("max_mana"))
			var aim := Vector3.FORWARD.rotated(Vector3.UP, beat * 0.8)
			_p.rpc_id(1, "_server_attack", beat % 3, _p.global_position, aim, _p.global_position + aim * 3.0)
			if beat % 5 == 0:
				_d.get_node("Powers").call("request", 2, aim, _p.global_position + aim * 3.0)
	times.sort()
	var n := float(times.size())
	var total := 0.0
	for t in times:
		total += t
	print("%s: quadro %.2f ms (%.0f FPS) | 1%% pior %.1f | pior %.1f || processo %.2f física/passo %.2f desenho-CPU %.2f placa %.2f | chamadas %d nós %d" % [title, total / n, 1000.0 * n / total,
		times[int(n * 0.99)], times[-1], sum[0] / n, sum[1] / n, sum[2] / n, sum[3] / n,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])

## Chama cada script com um passo mínimo e cronometra (média de 10 voltas).
func _scripts(method: String) -> void:
	var cost := {}
	var count := {}
	for node: Node in root.find_children("*", "", true, false):
		if node.get_script() == null or not node.has_method(method) or not node.can_process():
			continue
		if not (node.is_processing() if method == "_process" else node.is_physics_processing()):
			continue
		var path := str((node.get_script() as Script).resource_path).get_file()
		var t := Time.get_ticks_usec()
		for i in 10:
			node.call(method, 0.0001)
		cost[path] = float(cost.get(path, 0.0)) + (Time.get_ticks_usec() - t) / 10000.0
		count[path] = int(count.get(path, 0)) + 1
	var order := cost.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return cost[a] > cost[b])
	print("-- ", method)
	for path: String in order.slice(0, 14):
		print("   %-32s %3d nós  %.3f ms" % [path, count[path], cost[path]])
