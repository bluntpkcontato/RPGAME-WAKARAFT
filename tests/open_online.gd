extends SceneTree
## Abre em fatias contra um servidor de verdade: cria conta e personagem com o mundo ainda subindo,
## aperta Entrar duas vezes e confere que entra uma vez só.
##   -- --online <porta>      (servidor à parte: --headless -- --servidor --porta=<porta>)
func _initialize() -> void: run.call_deferred()
func until(test: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call(): return true
		await process_frame
	return false
func check(ok: bool, text: String) -> void: print("PASS " if ok else "FAIL ", text)
func run() -> void:
	var WB: GDScript = load("res://scripts/core/world_build.gd")
	var net := root.get_node("NetworkManager")
	var starts := [0]
	net.connect("session_started", func(_h: bool) -> void: starts[0] += 1)
	change_scene_to_file("res://scenes/boot.tscn")
	while current_scene == null or current_scene.name != "Main": await process_frame
	var world := current_scene
	var hud: Variant = world.get_node("Interface/MultiplayerHud")
	hud.server_input.text = "127.0.0.1:" + OS.get_cmdline_user_args()[1]
	var user := "fatia%d" % (OS.get_process_id() % 100000)
	var t := Time.get_ticks_msec()
	var n := [0, 0, 0]
	process_frame.connect(func() -> void:
		var now := Time.get_ticks_msec()
		n[0] += 1; n[1] = maxi(n[1], now - n[2] if n[2] > 0 else 0); n[2] = now
		if n[0] % 100 == 0 and now - t < 24000: print("Q ", n[0], " aos ", now - t, " maior ", n[1], " ", net.server_address, ":", net.server_port, " ", WB.progress))
	await hud._sign_in("register", user, "segredo123", "Oi, %s!")
	check(WB.sliced and hud._step == 2, "conta criada com o mundo ainda subindo (%d ms, passo %d, %s)" % [Time.get_ticks_msec() - t, hud._step, hud._account_status_label.text])
	if "curto" in OS.get_cmdline_user_args(): quit(); return
	hud.name_input.text = "Fatia"
	hud._create_online("F" + user.trim_prefix("fatia").replace("0", "a").replace("1", "b").replace("2", "c").replace("3", "d").replace("4", "e").replace("5", "f").replace("6", "g").replace("7", "h").replace("8", "i").replace("9", "j"), "guardian")
	await until(func() -> bool: return WB.rush, 15.0)
	check(WB.rush and hud.status_label.get_parent().visible, "esperando o mundo: " + hud.status_label.text)
	hud.enter_single_world()
	var esc := InputEventAction.new(); esc.action = "ui_cancel"; esc.pressed = true
	Input.parse_input_event(esc)
	check(await until(func() -> bool: return not WB.sliced, 90.0), "mundo pronto")
	check(await until(func() -> bool: return get_nodes_in_group("players").size() == 1, 30.0), "entrou no servidor")
	await create_timer(3.0).timeout
	check(starts[0] == 1 and net.call("is_session_active") and not hud.front.visible, "uma entrada só (%d)" % starts[0])
	check(not world.get_viewport().disable_3d and world.get_node("GameDirector").process_mode != Node.PROCESS_MODE_DISABLED, "mundo ligado")
	var env: Environment = world.get_node("WorldEnvironment").environment
	print("AMBIENTE ssao %s ssil %s" % [env.ssao_enabled, env.ssil_enabled])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://abrir_online.png")
	quit()
