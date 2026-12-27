extends SceneTree
## Pegadas: heróis e monstros deixam a marca certa, só em chão que guarda marca.
## Com janela também fotografa. Pasta das fotos opcional depois de "--".
const Footprints = preload("res://scripts/world/footprints.gd")
var failures := 0
var player: CharacterBody3D
var rig: Node
var wake: Node

func _initialize() -> void:
	create_timer(100.0).timeout.connect(func() -> void: print("FOOTPRINTS TIMEOUT"); quit(1))
	await _run()
	print("FOOTPRINTS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("  ", "ok  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1

func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": "guardian", "race": "human", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	hud.name_input.text = "Pegada"
	hud.port_input.text = str(19200 + OS.get_process_id() % 700)
	hud.start_host()
	await wait(0.6)
	player = current_scene.get_node("Players/1")
	rig = current_scene.get_node("CameraRig")
	wake = rig.get_node("FoliageInteraction")
	# Superfícies
	var ground := func(x: float, z: float) -> Vector3: return WorldTerrain.snap(Vector3(x, 0, z))
	check(Footprints.surface_at(ground.call(-12, 314), self) == "sand", "Praia guarda pegada de areia")
	check(Footprints.surface_at(ground.call(14, 34), self) == "grass", "Mato guarda pegada")
	check(Footprints.surface_at(ground.call(10, 250), self) == "dirt", "Estrada do porto é terra batida")
	check(Footprints.surface_at(ground.call(-45, 60), self) == "", "Rio não guarda pegada")
	check(Footprints.surface_at(ground.call(40, 95) + Vector3(0, 0.6, 0), self) == "", "Em cima de ponte ou piso não há pegada")
	var plaza: Vector3 = preload("res://scripts/game/game_data.gd").VILLAGE_CENTER
	var paved := false
	for floor_mesh in get_nodes_in_group("paved_floor"):
		var bounds := (floor_mesh as MeshInstance3D).mesh.get_aabb()
		for i in 400:
			var at := bounds.position + bounds.size * Vector3(float(i % 20) / 20.0, 0, floorf(i / 20.0) / 20.0)
			paved = paved or bool((floor_mesh.get_meta("paved_at") as Callable).call(at))
	check(paved, "Calçamento da vila é reconhecido como pedra")
	# Herói correndo na areia: passos alternados, no ritmo do corpo
	go(Vector3(62, 0, 318))
	await wait(0.5)
	wake.call("reset")
	var from := player.global_position
	Input.action_press("move_left")
	await wait(2.0)
	Input.action_release("move_left")
	var walked := from.distance_to(player.global_position)
	var made := kinds()
	print("  andou %.1f m, %d pegadas" % [walked, made.get(0, 0)])
	check(walked > 4.0 and made.get(0, 0) >= 5 and made.get(0, 0) <= walked * 2.5, "Uma pegada por passo do herói")
	await photo("areia")
	# Monstros
	go(Vector3(14, 0, 34))
	wake.call("reset")
	for i in 9:
		player.set("health", player.get("max_health"))
		player.set("downed", false)
		await wait(0.5)
		if i == 7:
			await photo("monstros")
	print("  tipos de marca no mato: ", kinds())
	check(int(kinds().get(Footprints.PAW, 0)) > 0, "Monstros perseguindo marcam o chão")
	if DisplayServer.get_name() != "headless":
		await _cost()
	hud.leave_button.pressed.emit()
	await wait(0.2)

## Placa: capim ligado, desligado e pisada; tudo na mesma execução.
func _cost() -> void:
	go(Vector3(5, 0, 239))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var grass := current_scene.find_children("*rass*", "MultiMeshInstance3D", true, false)
	var fine: Dictionary = {}
	var old_mesh: ArrayMesh = null
	if ResourceLoader.exists("res://tests/old_meadow.gd"):
		old_mesh = load("res://tests/old_meadow.gd").build(Color("#304b26"), Color("#779447"), 0.42)
	for lap in 4:
		print("  gpu capim novo %.2f ms" % await gpu())
		if old_mesh != null:
			for piece in grass:
				fine[piece] = piece.multimesh.mesh
				piece.multimesh.mesh = old_mesh
			print("  gpu capim antigo %.2f ms" % await gpu())
			for piece in grass:
				piece.multimesh.mesh = fine[piece]
	wake.set_process(false)
	var spent := 0
	for i in 120:
		await process_frame
		player.global_position.x += 0.03
		var t := Time.get_ticks_usec()
		wake.call("_process", 1.0 / 60.0)
		spent += Time.get_ticks_usec() - t
	wake.set_process(true)
	print("  passos na cpu: %.3f ms por quadro" % (spent / 120000.0))

func gpu() -> float:
	await wait(0.6)
	var total := 0.0
	for i in 90:
		await process_frame
		total += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	return total / 90.0

func kinds() -> Dictionary:
	return (wake.get("prints").get("made") as Dictionary).duplicate()

func go(at: Vector3) -> void:
	player.global_position = WorldTerrain.snap(at, 0.1)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	rig.call("set_target", player, true)

func photo(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(label + ".png"))

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout
