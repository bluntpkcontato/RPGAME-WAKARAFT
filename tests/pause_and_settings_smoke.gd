extends SceneTree
## Teste integrado do Pause RPG, Tela Cheia (F11 / modos) e aba Configurações.
##   godot --path . --resolution 1280x720 --script res://tests/pause_and_settings_smoke.gd -- [pasta_fotos]

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Aelion"
	hud.port_input.text = "47495"
	hud.start_host()
	await _frames(14)

	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var game_hud := current_scene.find_child("GameHud", true, false)
	var rq := root.get_node("RenderQuality")
	var sm := root.get_node("SoundManager")

	# 1) Abre Pause RPG em modo solo -> deve pausar a árvore
	game_hud.call("set_menu_open", true)
	await _frames(6)
	_check(bool(game_hud.call("is_menu_open")), "Menu de Pause abriu")
	_check(paused, "Jogo solo foi pausado de verdade (tree.paused == true)")
	await _shot(out, "01_pause_jogo")

	# 2) Troca para a aba Configurações
	game_hud.call("_select_menu_tab", 1)
	await _frames(6)
	var settings_panel: Control = game_hud.get("_settings_panel")
	_check(settings_panel != null and settings_panel.visible, "Aba Configurações visível")
	await _shot(out, "02_pause_configuracoes")

	# 3) Testa Tela Cheia, Qualidade, FPS Cap, Mostrar FPS e Áudio
	rq.call("set_display_mode", "fullscreen", false)
	await _frames(3)
	_check(str(rq.get("display_mode")) == "fullscreen", "Modo Tela Cheia ativado")
	rq.call("set_display_mode", "windowed", false)
	await _frames(3)
	_check(str(rq.get("display_mode")) == "windowed", "Voltou para modo Janela")

	rq.call("set_quality", "medium", false)
	rq.call("set_fps_cap", 60, false)
	rq.call("set_show_fps", true, false)
	sm.call("set_bus_volume", "Music", 0.5, false)
	await _frames(4)
	_check(str(rq.get("quality")) == "medium", "Qualidade gráfica aplicada (medium)")
	_check(Engine.max_fps == 60, "Limite de FPS aplicado (60)")
	_check(bool(rq.get("show_fps")), "Contador de FPS ativado")
	_check(absf(float(sm.call("get_bus_volume", "Music")) - 0.5) < 0.01, "Volume de música ajustado (50%)")

	# Restaura padrão visual
	rq.call("set_quality", "high", false)
	rq.call("set_fps_cap", 0, false)
	rq.call("set_show_fps", false, false)

	# 4) Fecha Pause -> deve despausar o jogo
	game_hud.call("set_menu_open", false)
	await _frames(4)
	_check(not bool(game_hud.call("is_menu_open")) and not paused, "Fechar Pause despausa o jogo")

	print("PAUSE_SETTINGS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
	print("  SHOT ", name)


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for _i in count:
		await process_frame
