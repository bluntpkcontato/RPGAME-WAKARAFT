extends SceneTree
## O jogo de verdade, com teclas: parado, correndo, pulando, atacando correndo. Uma folha por classe.
##   APPDATA=<pasta de teste> godot --path . --resolution 1280x720 --script res://tests/hero_moves_capture.gd -- <pasta> <classe> <porta>
const SHOTS := [["parado", 0.0], ["correndo", 0.7], ["correndo", 0.12], ["correndo", 0.12],
	["pulo", 0.12], ["pulo", 0.12], ["pulo", 0.12], ["pulo", 0.12], ["pulo", 0.12], ["pousou", 0.12], ["ataque", 0.12], ["ataque", 0.12]]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-moves-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": args[1], "race": "human"})
	hud.name_input.text = "Passo"
	hud.port_input.text = args[2]
	hud.start_host()
	for i in 90:
		await physics_frame
	var player: CharacterBody3D = current_scene.get_node("Players/1")
	player.global_position += Vector3(0, 0.5, 6)
	for i in 60:
		await physics_frame
	var hero: Node = player.avatar._created
	var sheet := Image.create(420 * 6, 420 * 2, false, Image.FORMAT_RGB8)
	for n in SHOTS.size():
		var shot: Array = SHOTS[n]
		if n == 1:
			Input.action_press("move_right")
		if shot[0] == "pulo" and SHOTS[n - 1][0] != "pulo":
			Input.action_press("jump")
		if shot[0] == "ataque" and SHOTS[n - 1][0] != "ataque":
			Input.action_press("attack")
		await create_timer(shot[1], true, true).timeout
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var at := root.get_camera_3d().unproject_position(player.global_position + Vector3.UP * 0.9)
		var crop := img.get_region(Rect2i(Vector2i(at) - Vector2i(105, 105), Vector2i(210, 210)))
		crop.resize(420, 420, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(0, 0, 420, 420), Vector2i(420 * (n % 6), 420 * int(n / 6)))
		print("%s vel %.1f y %.2f ar %s clipe %s porte-ar %.2f subida %.2f" % [shot[0], Vector2(player.velocity.x, player.velocity.z).length(),
			player.global_position.y, player.airborne, hero.anim.current_animation, hero._stance._air, hero._stance.rise])
	for a: String in ["move_right", "jump", "attack"]:
		Input.action_release(a)
	sheet.save_png(args[0].path_join("jogo_%s.png" % args[1]))
	print("OK")
	quit()
