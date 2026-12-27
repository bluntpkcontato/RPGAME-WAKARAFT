extends SceneTree
## Validates the active front-end, not the legacy hidden creator.
var failures := 0

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/ui/multiplayer_hud.tscn")
	await scene_changed
	await process_frame
	var hud: Variant = current_scene
	check(hud.front.visible, "front visible")
	check(hud.get_node("Front/LobbyBackdrop").texture != null, "sanctuary imported")
	hud.account_user_input.text = ""
	hud.account_pass_input.text = ""
	await shot("actual_login")
	var kit = load("res://scripts/ui/ui_kit.gd")
	var sample: Dictionary = kit.window("Tema compartilhado")
	check(sample.root.get_theme_stylebox("panel") is StyleBoxTexture, "shared menu uses illustrated frame")
	sample.root.free()
	var options: Control = hud.get("_front_options")
	await click(hud.front.get_node("FrontOptionsButton"))
	await process_frame
	check(options.visible and options.get_index() == hud.front.get_child_count() - 1, "options modal on top")
	for key in ["DisplayMode", "GraphicsQuality", "FpsCap", "VsyncToggle", "ShowFpsToggle"]:
		check(options.find_child(key, true, false) != null, "setting " + key)
	await shot("actual_options")
	var settings: Control = options.find_child("DisplayMode", true, false)
	# Locate the actual settings component rather than assuming its layout hierarchy.
	while settings != null and not settings.has_method("_select_page"):
		settings = settings.get_parent() as Control
	check(settings != null, "settings component")
	if settings != null:
		for i in range(4):
			await click(settings.get("_nav")[i])
			check(settings.get("_pages")[i].visible, "settings tab %d" % i)
			check_bounds(settings.get("_pages")[i])
			await shot("layout_options_tab_%d" % i)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	await process_frame
	check(not options.visible, "Esc closes options")
	hud.call("_go_to", 2)
	await process_frame
	check(hud.character_lobby.visible, "lobby visible")
	check_bounds(hud.character_lobby.get_node("RosterPanel"))
	check_bounds(hud.character_lobby.get_node("PlayPanel"))
	await shot("actual_lobby")
	hud.call("_go_to", 3)
	await process_frame
	var creator: Control = hud.hero_select
	check(creator.visible and not hud.character_creator.visible, "active creator visible")
	check(not creator.get("_details_box").visible, "details collapsed")
	check_bounds(creator.find_child("Stage", true, false))
	check_bounds(creator.find_child("LookPanel", true, false))
	for hero: Dictionary in creator.call("heroes"):
		await click(creator.get("_cards")[hero["id"]])
		check(creator.call("selected_hero")["id"] == hero["id"], "class " + str(hero["id"]))
	creator.call("select_hero", "guardian")
	await process_frame
	await shot("actual_creator")
	var look: Control = creator.get("look_panel")
	for i in range(5):
		await click(look.get("_tab_buttons")[i])
		check(look.get("_tab") == i, "appearance tab %d" % i)
		check_bounds(look)
		await shot("layout_appearance_%d" % i)
	creator.call("turn_hero", 0.5)
	check(creator.get("_hero3d") != null, "3D hero exists")
	await click(creator.get("_back_button"))
	await process_frame
	check(hud.character_lobby.visible and not creator.visible, "back to lobby")
	# The game scales a 1280x720 canvas. Check physical window sizes, including 4:3.
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		for dimensions in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1366, 768)]:
			root.size = dimensions
			await create_timer(0.25).timeout
			check_bounds(hud.character_lobby.get_node("RosterPanel"))
			check_bounds(hud.character_lobby.get_node("PlayPanel"))
			await shot("layout_lobby_%dx%d" % [dimensions.x, dimensions.y])
	print("UX_REDESIGN ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func check_bounds(control: Control) -> void:
	var viewport_rect := control.get_viewport_rect().grow(1)
	check(viewport_rect.encloses(control.get_global_rect()), str(control.name) + " inside viewport")

func click(button: Button) -> void:
	await process_frame
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty():
		return
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(label + ".png"))
