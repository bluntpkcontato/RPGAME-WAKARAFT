extends SceneTree
## Dança e emoji pela rede: o cliente dança e o anfitrião vê; depois para. Dois processos ao mesmo tempo:
##   godot --headless --path . --script res://tests/emotes_network_smoke.gd -- host 57984
##   godot --headless --path . --script res://tests/emotes_network_smoke.gd -- client 57984


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 20.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2, 80.0):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	var guest: Variant = null
	var owner_hero: Variant = null
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() == 1:
			owner_hero = p
		else:
			guest = p
	if host:
		await until(func() -> bool: return owner_hero.can_dance() and owner_hero.is_on_floor())
		owner_hero.start_dance("Dance_Giro")
	else:
		await until(func() -> bool: return guest.is_on_floor() and guest.can_dance())
		await create_timer(1.5).timeout
		guest.start_dance("Dance_Robo")
	check(await until(func() -> bool: return guest.dance == "Dance_Robo" and guest.avatar._created.dance == "Dance_Robo", 40.0), args[0] + ": o convidado dança o Robô")
	check(await until(func() -> bool: return owner_hero.dance == "Dance_Giro" and owner_hero.avatar._created.dance == "Dance_Giro"), args[0] + ": o anfitrião dança o Giro")
	if not host:
		await create_timer(2.0).timeout
		guest.send_emoji("riso")
		guest.start_dance("Dance_Robo")
	check(await until(func() -> bool: return guest.dance == ""), args[0] + ": o convidado para de dançar")
	await create_timer(1.5).timeout
	print("FIM ", args[0])
	quit()
