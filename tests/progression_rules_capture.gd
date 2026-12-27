extends SceneTree
## Fotos (com janela) dos atributos, da loja do elfo e do ferreiro com receita presa.
##   godot --path . --script res://tests/progression_rules_capture.gd -- <pasta>


func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").call("host_game", 47492, "RulesQA", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(3.0).timeout
	var player := current_scene.get_node("Players/1") as Node3D
	d.get("progress")[1]["xp"] = 4000
	d.get("progress")[1]["attrs"] = {"str": 7, "con": 4}
	d.get("stash")["gold"] = 900
	d.get("stash")["wood"] = 30
	d.get("stash")["hide"] = 9
	d.call("set", "_dirty", true)
	var talents := current_scene.find_child("GameHud", true, false).get("_talents") as Node
	talents.call("open_for", player, d) if talents.has_method("open_for") else talents.call("toggle", player, d)
	talents.call("show_page", 0)
	await _shot(out, "atributos")
	talents.call("close") if talents.has_method("close") else talents.set("visible", false)
	var smith: Node = current_scene.find_child("SmithMenu", true, false)
	smith.call("open_for", player)
	smith.call("show_set", "dragao_espiritual")
	await _shot(out, "ferreiro")
	smith.call("toggle_track")
	smith.call("close")
	await _shot(out, "aviso")
	var elf := Node3D.new()
	elf.add_to_group("traveling_elf")
	current_scene.add_child(elf)
	elf.global_position = player.global_position
	var shop: Node = current_scene.find_child("ElfShopMenu", true, false)
	shop.call("open_for", player, elf)
	shop.call("_set_cat", "weapons")
	await _shot(out, "loja")
	shop.call("_set_mode", "sell")
	await _shot(out, "vender")
	quit()


func _shot(out: String, name: String) -> void:
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
