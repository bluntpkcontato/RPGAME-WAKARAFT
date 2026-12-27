extends SceneTree
## Bloqueio e aparada pela rede: anfitrião Arcanista, cliente Guardião. Dois processos:
##   ... --script res://tests/shield_network_smoke.gd -- host 24955
##   ... --script res://tests/shield_network_smoke.gd -- client 24955

func _initialize() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(test: Callable, seconds := 40.0) -> bool:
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
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var picker := hud.character_creator.find_child("ClassPicker", true, false) as OptionButton
	var classes: Array = preload("res://scripts/player/character_catalog.gd").OPTIONS["class"].keys()
	picker.select(classes.find("arcanist" if host else "guardian"))
	picker.item_selected.emit(picker.selected)
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	await frames(60)
	if host:
		await as_host(players, director)
	else:
		await as_client(players)
	quit()


func as_host(players: Node, director: Node) -> void:
	var guardian: Node3D
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			guardian = p
	var avatar: Node = guardian.get("avatar")
	check(await until(func() -> bool: return bool(avatar.get("guarding"))), "o anfitrião vê o escudo erguido do cliente")
	guardian.call("deal_damage_from_server", 20.0, guardian.global_position + Vector3(1, 0, 0))
	check(await until(func() -> bool: return not bool(avatar.get("guarding"))), "e vê ele baixar")
	var goblin: Node3D = director.call("_spawn_creature", "goblin", guardian.global_position + Vector3(1.4, 0.1, 0))
	goblin.set_physics_process(false)
	await frames(10)
	for i in 400:   # golpes fracos até um cair na janela (empurram o cliente: o goblin acompanha)
		goblin.global_position = guardian.global_position + Vector3(1.4, 0.1, 0)
		guardian.call("deal_damage_from_server", 0.01, goblin.global_position, 0.0, goblin)
		await physics_frame
		if goblin.get("state") == "recover":
			break
	print("  distância ao goblin: %.1f m" % guardian.global_position.distance_to(goblin.global_position))
	check(goblin.get("state") == "recover", "a aparada do cliente abre o inimigo no anfitrião")
	await frames(300)


func as_client(players: Node) -> void:
	var me: Node3D
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
	check(me.get("class_id") == "guardian", "cliente é Guardião")
	me.set("_invulnerable", 0.0)
	var before := float(me.get("health"))
	Input.action_press("guard")
	await until(func() -> bool: return float(me.get("health")) < before - 1.0, 15.0)
	var lost := before - float(me.get("health"))
	check(absf(lost - 12.0) < 0.3, "golpe de 20 com escudo inicial tira 12 (tirou %.2f)" % lost)
	Input.action_release("guard")
	await frames(50)
	# Os golpes de teste vêm sem parar: tira a proteção que cada um deixa.
	for i in 150:
		me.set("_invulnerable", 0.0)
		match i:
			0, 6: Input.action_press("guard")
			3, 10: Input.action_release("guard")
			9: check(float(me.get("_parry_left")) > 0.0, "o duplo clique abre a janela no cliente")
		await physics_frame
