extends SceneTree
## Danças, emojis e troca de teclas, no jogo de verdade e com eventos de teclado.
##   APPDATA=<pasta à parte> godot --path . --position -4000,100 --resolution 1280x720 --script res://tests/emotes_and_keys_smoke.gd -- pasta_fotos|- [dancas|teclas]

const PairTranslation = preload("res://scripts/core/pair_translation.gd")
var _failed := 0
var _out := ""


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 and args[0] != "-" else ""
	var part := args[1] if args.size() > 1 else ""
	root.unfocusable = true
	AudioServer.set_bus_mute(0, true)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.position = Vector2i(-4000, 100)
	var kb := root.get_node("KeyBinds")
	kb.call("reset")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Aelion"
	hud.port_input.text = "47496" if part != "teclas" else "47497"
	hud.start_host()
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await _until(func() -> bool: return bool(director.call("is_running")) and get_nodes_in_group("players").size() == 1, 90.0)
	var player: Variant = get_first_node_in_group("players")
	var game_hud: Variant = current_scene.find_child("GameHud", true, false)
	await _until(func() -> bool: return player.is_on_floor() and game_hud._player == player, 20.0)
	await create_timer(1.5).timeout
	director.call("clear_enemies") if director.has_method("clear_enemies") else null
	var menu: Variant = game_hud._emotes
	var body: Variant = player.avatar._created

	if part != "teclas":
		await _dances(player, game_hud, menu, body)
	if part != "dancas":
		await _keys(kb, game_hud, menu)
	print("EMOTES_KEYS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _dances(player: Variant, game_hud: Variant, menu: Variant, body: Variant) -> void:
	await _tap(KEY_O)
	_check(menu.active and menu.visible, "O abre danças e emojis")
	var frame: Control = menu.get_child(0)
	await _frames(3)
	_check(root.get_visible_rect().encloses(frame.get_global_rect()) and frame.size.y > 100.0, "o menu cabe inteiro na tela: %s" % frame.get_global_rect())
	_check(menu._clips.size() >= 6, "as danças estão no menu (%d)" % menu._clips.size())
	await _shot("01_menu")
	await _tap(KEY_ESCAPE)
	_check(not menu.active and not game_hud.is_menu_open(), "Esc fecha só o menu de danças")
	await create_timer(0.2).timeout
	_check(not player.building, "fechado, volta a lutar")
	await _tap(KEY_O)
	var before: Array = player.power_cooldowns.duplicate()
	await _tap(KEY_1)
	await create_timer(0.6).timeout
	_check(player.dance == "Dance_Passinho" and body.anim.current_animation == "Dance_Passinho", "1 começa o Passinho")
	_check(player.power_cooldowns == before and player._cast_lock <= 0.0, "o 1 que escolheu a dança não solta poder")
	_check(body._gear.all(func(g: Node3D) -> bool: return not g.visible), "armas guardadas")
	for i in menu._clips.size():
		var clip: String = menu._clips[i]
		if player.dance != clip:
			player.start_dance(clip)
		for k in 3:
			await create_timer(0.55).timeout
			await _shot("02_%s_%d" % [clip, k], true)
		_check(player.dance == clip, clip + " continua tocando")
	await create_timer(4.5).timeout
	_check(body.anim.current_animation == player.dance and body.anim.is_playing(), "a dança repete sozinha")
	Input.action_press("move_right")
	await create_timer(0.3).timeout
	Input.action_release("move_right")
	_check(player.dance == "", "andar para a dança")
	await create_timer(0.4).timeout
	_check(body._gear.any(func(g: Node3D) -> bool: return g.visible), "armas de volta")
	player.start_dance("Dance_Robo")
	await create_timer(0.3).timeout
	await _tap(KEY_J)
	await create_timer(0.1).timeout
	_check(player.dance == "", "atacar para a dança")

	# --- emojis
	await create_timer(1.0).timeout
	for id: String in ["riso", "fogo"]:
		player.send_emoji(id)
		await create_timer(0.8).timeout
		_check(player.has_node("Emoji"), "emoji %s sobre a cabeça" % id)
		await _shot("03_emoji_" + id, true)
	player.send_emoji("nao_existe")
	await create_timer(4.0).timeout
	_check(not player.has_node("Emoji"), "o emoji some sozinho")


func _keys(kb: Node, game_hud: Variant, menu: Variant) -> void:
	_check(kb.call("label", "potion") == "R", "poção começa no R")
	game_hud.set_menu_open(true)
	game_hud._select_menu_tab(1)
	var settings: Variant = game_hud._settings_panel
	settings._select_page(3)
	await _frames(6)
	await _shot("04_teclas")
	var panel: Variant = settings.find_child("KeyBindsPanel", true, false)
	(panel.find_child("KeyList", true, false) as ScrollContainer).ensure_control_visible(panel._buttons["aid"][0])
	panel._buttons["potion"][0].pressed.emit()
	await _frames(2)
	await _shot("05_esperando")
	await _tap(KEY_G)
	_check(panel._note.is_visible_in_tree() and root.get_visible_rect().encloses(panel._note.get_global_rect()) and panel._note.text.contains("Montar"), "o aviso da troca fica à vista")
	_check(kb.binds["potion"][0] == KEY_G and kb.binds["mount"][0] == KEY_R, "poção no G; montar fica com o R")
	await _shot("06_trocou")
	panel._buttons["power_1"][0].pressed.emit()
	await _click(MOUSE_BUTTON_XBUTTON1)
	_check(kb.binds["power_1"][0] == -MOUSE_BUTTON_XBUTTON1, "poder 1 no botão lateral do mouse")
	panel._buttons["power_2"][0].pressed.emit()
	await _tap(KEY_ESCAPE)
	_check(kb.binds["power_2"][0] == KEY_2 and game_hud.is_menu_open(), "Esc cancela sem fechar o menu")
	panel._buttons["power_2"][0].pressed.emit()
	await _tap(KEY_ENTER)
	_check(kb.binds["power_2"][0] == KEY_2, "Enter é fixa")
	await _tap(KEY_ESCAPE)
	panel._buttons["talents"][0].pressed.emit()
	await _tap(KEY_F6)
	game_hud.set_menu_open(false)
	await _frames(4)
	_check(game_hud._belt["potion"].key == "G" and game_hud._slots["power1"].key == "M4", "a barra mostra as teclas novas")
	_check(PairTranslation._shown("Abra Poderes (P). Beber · R") == "Abra Poderes (F6). Beber · G", "os textos citam as teclas novas: " + PairTranslation._shown("Abra Poderes (P). Beber · R"))
	_check(PairTranslation._shown("Capítulo I · A Terra") == "Capítulo I · A Terra", "número romano não é tecla")
	await _shot("07_barra")
	_press(KEY_G, true)
	await physics_frame
	await physics_frame
	_check(Input.is_action_pressed("potion") and not Input.is_action_pressed("mount"), "o G agora é a poção")
	_press(KEY_G, false)
	var saved: Dictionary = kb.binds.duplicate(true)
	kb.binds = kb.defaults.duplicate(true)
	kb.call("_load")
	_check(kb.binds == saved, "a escolha fica salva")
	kb.call("reset")
	_check(kb.binds == kb.defaults and PairTranslation._shown("(P)") == "(P)", "voltar ao padrão")
	await _tap(KEY_L)
	await _frames(4)
	_check(game_hud._journal.active, "L ainda abre o diário")
	await _tap(KEY_L)
	await create_timer(0.3).timeout
	await _tap(KEY_U)
	_check(game_hud._chat.typing, "U ainda abre a conversa")
	await _tap(KEY_O)
	_check(not menu.active, "O dentro da conversa é só uma letra")


func _press(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _tap(key: Key) -> void:
	_press(key, true)
	await _frames(3)
	_press(key, false)
	await _frames(3)


func _click(button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = Vector2(640, 300)
		Input.parse_input_event(e)
		await _frames(2)


func _shot(name: String, close := false) -> void:
	if _out.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if close:
		var player: Node3D = get_first_node_in_group("players")
		var at := root.get_camera_3d().unproject_position(player.global_position + Vector3.UP * 1.4)
		var scale := float(image.get_width()) / root.get_visible_rect().size.x
		var side := int(330 * scale)
		image = image.get_region(Rect2i(Vector2i(at * scale) - Vector2i(side / 2, side / 2), Vector2i(side, side)))
	image.save_png(_out.path_join(name + ".png"))


func _until(test: Callable, seconds: float) -> void:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit and not test.call():
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for _i in count:
		await process_frame
