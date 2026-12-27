extends SceneTree
## Fotos da Masmorra do Forte Caído no jogo real (janela, câmera do jogo).
## godot --path . --script res://tests/fort_cave_capture.gd -- <pasta absoluta> [nomes,separados,por,vírgula]

const Maps = preload("res://scripts/world/cave_maps.gd")
# nome, coluna, linha, zoom
const SHOTS := [["saida", 11, 36, 22.0], ["guarita", 11, 30, 22.0], ["celas", 11, 24, 22.0], ["celas_oeste", 5, 21, 22.0], ["celas_leste", 17, 25, 22.0],
	["arsenal", 11, 15, 22.0], ["portao", 11, 13, 22.0], ["salao", 11, 7, 22.0], ["salao_bau", 11, 3, 22.0], ["chefe", 11, 8, 18.0], ["tropa", 11, 30, 16.0], ["longe", 11, 20, 40.0]]


func _initialize() -> void:
	create_timer(140.0).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var pick: String = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", out.path_join("teste-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var caves: Node3D = director.get("caves")
	var shots: Array = SHOTS.duplicate()
	shots.append(["boca", -1, 0, 26.0])
	for shot: Array in shots:
		if not pick.is_empty() and not str(shot[0]) in pick.split(","):
			continue
		var at: Vector3 = Maps.to_world("forte", shot[1], shot[2]) if int(shot[1]) >= 0 else Maps.surface_exit("forte") + Vector3(1, 0, 1)
		caves.call("place", player, at + Vector3(0, 0.1, 0))
		player.set("health", 99999.0)
		rig.set("cave_size", shot[3])
		rig.set("_user_zoom", shot[3])
		rig.call("set_target", player, true)
		var boss: Node3D = null
		if shot[0] == "chefe":
			boss = director.call("_spawn_creature", "frost_commander", Maps.spot("forte", "B"), "", "gm", 12)
		if shot[0] == "tropa":
			var at_row := 0
			for kind: String in ["frost_guard", "frost_chaplain", "frost_guard"]:
				var foe: Node = director.call("_spawn_creature", kind, at + Vector3(-3.0 + at_row * 3.0, 0, -3.5), "", "gm", 12)
				foe.add_to_group("foto")
				at_row += 1
		for i in 50:
			await process_frame
			for enemy in director.call("get_enemies"):
				if enemy != boss and not enemy.is_in_group("foto"):
					enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(shot[0]) + ".png"))
		print("SHOT ", shot[0], " y=%.2f" % player.global_position.y, " fps=", Engine.get_frames_per_second(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()
