extends SceneTree
## Fotos da passiva na tela de jogo (precisa de janela): medalhão pronto e o momento em que gasta.
##   godot --path . --script res://tests/passives_capture.gd -- <pasta> guardian|arcanist|ranger|druid <porta>

var out := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(230).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var hero := args[1]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(int(args[2]), "Viajante", {"class": hero})
	await create_timer(1.5).timeout
	var p: Variant = current_scene.get_node("Players/1")
	p.global_position = Vector3(0, WorldTerrain.height_at(0, 9) + 0.1, 9)
	var most: int = d.passives.most(hero)
	d.passives._last[p.get_instance_id()] = d.passives._time      # senão os pontos se apagam
	p.rpc("_rpc_passive", 0 if hero == "ranger" else most / 2 + 1, false)
	await create_timer(1.5).timeout
	await _shot("meio_" + hero)
	p.rpc("_rpc_passive", 0 if hero == "ranger" else most, false)
	await create_timer(1.0).timeout
	await _shot("pronto_" + hero)
	if hero == "ranger":
		d.passives._last.clear()
	match hero:
		"guardian":
			d.passives.landed(p, 2, 3)
		"arcanist":
			d.passives.cast(p)
		"ranger":
			d.passives.step(p)
		"druid":
			d.passives.harvest(p)
	for i in 2:
		await process_frame
	await _shot("gasta_" + hero)
	quit()


func _shot(name: String) -> void:
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("foto ", name)
