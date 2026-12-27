extends SceneTree
## Foto do texto da passiva na escolha do herói, sem carregar o mundo.
##   godot --path . --script res://tests/passives_text_sheet.gd -- <pasta>


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(50).timeout.connect(func() -> void: quit(2))
	var screen: Control = load("res://scripts/ui/hero_select.gd").new()
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.get("_details_box").show()
	for id: String in ["guardian", "arcanist", "ranger", "druid"]:
		screen.call("select_class", id)
		await create_timer(0.6).timeout
		var scroll: ScrollContainer = null
		var up: Node = screen.get("_perk")
		while up != null and scroll == null:
			scroll = up as ScrollContainer
			up = up.get_parent()
		if scroll != null:
			scroll.ensure_control_visible(screen.get("_perk"))
		await create_timer(0.2).timeout
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("escolha_" + id + ".png"))
		print("foto ", id)
	quit()
