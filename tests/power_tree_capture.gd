extends SceneTree
## Fotos (com janela) da tela do herói: árvore de poderes, detalhe e barra.
##   godot --path . --resolution 1600x900 --script res://tests/power_tree_capture.gd -- <pasta> <classe> [porta]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var hero := args[1]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").call("host_game", int(args[2]) if args.size() > 2 else 47493, "Arvore", {"class": hero, "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(3.0).timeout
	var player := current_scene.get_node("Players/1") as Node3D
	var window: Node = get_first_node_in_group("talent_window")
	var Talents := preload("res://scripts/game/talents.gd")
	var firsts: Array[String] = []
	for id: String in Talents.TREES[hero]["nodes"]:
		if int(Talents.TREES[hero]["nodes"][id]["branch"]) == 0:
			firsts.append(id)
	var xp := 0
	for level in range(1, 5):
		xp += Talents.xp_to_next(level)
	d.get("progress")[1]["xp"] = xp
	d.get("progress")[1]["attrs"] = {"con": 4, "str": 3}
	d.get("progress")[1]["talents"] = {firsts[0]: 2, firsts[1]: 1}
	window.call("open_for", player, d)
	for page in [1, 2, 3]:
		window.call("show_page", page)
		await _shot(out, "%s_nv5_aba%d" % [hero, page])
	# Nível alto, com subclasse escolhida e um poder sob o mouse.
	for level in range(5, 13):
		xp += Talents.xp_to_next(level)
	d.get("progress")[1]["xp"] = xp
	d.get("progress")[1]["talents"] = {firsts[0]: 3, firsts[1]: 2, firsts[2]: 1, firsts[3]: 1}
	window.call("show_page", 1)
	window.get("_tree").emit_signal("looked", "talent", firsts[3])
	await _shot(out, "%s_nv13" % hero)
	quit()


func _shot(out: String, name: String) -> void:
	await create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
