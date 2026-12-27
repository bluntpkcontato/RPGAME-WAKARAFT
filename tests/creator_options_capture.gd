extends SceneTree
## Tela real do criador, sem carregar o mundo: abas Rosto e Corpo com uma personagem feminina.
##   godot --path . --resolution 1280x720 --script res://tests/creator_options_capture.gd -- <pasta>
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var screen: Control = load("res://scripts/ui/hero_select.gd").new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(screen)
	await create_timer(1.0).timeout
	var panel: Control = screen.get("look_panel")
	for pick: Array in [["body_type", "feminino"], ["ears", "elfica"], ["nose", "arrebitado"], ["hair", "medio"], ["hair_color", "ruivo"]]:
		panel.call("_pick", pick[0], pick[1])
	for tab: int in [0, 2]:
		panel.call("_select_tab", tab)
		await create_timer(0.6).timeout
		if tab == 0:   # rola até nariz e orelhas
			(panel.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer).scroll_vertical = 2000
			await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("criador_aba%d.png" % tab))
	print("OK")
	quit(0)
