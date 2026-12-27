extends SceneTree
## Bichinhos pela rede: o cliente doma e monta; o anfitrião vê pet, montaria e cavaleiro. Dois processos:
##   ... --script res://tests/pets_network_smoke.gd -- host 57955
##   ... --script res://tests/pets_network_smoke.gd -- client 57955

var sweeping := false      # anfitrião: os lobos do mapa derrubavam o cliente no meio do teste


func _initialize() -> void:
	run.call_deferred()
	physics_frame.connect(func() -> void:
		if sweeping:
			for enemy: Node in get_nodes_in_group("enemies"):
				enemy.queue_free())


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
	director.set("character_save_enabled", false)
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
		await as_client(players, director)
	quit()


func as_host(players: Node, director: Node) -> void:
	var other: Node3D
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			other = p
	var pets: Node = director.get("pets")
	var peer: int = other.get_multiplayer_authority()
	pets._look = 1.0e9
	pets._sync_wild.rpc({})
	sweeping = true
	director.stash["meat"] = 4
	director.set("_dirty", true)
	await until(func() -> bool: return other.global_position.z > 60.0 and other.global_position.z < 80.0, 10.0)
	pets._sync_wild.rpc({"id": "umbralisk", "pos": WorldTerrain.snap(other.global_position + Vector3(1.4, 0, 0)), "yaw": 0.0})
	var comp: Node = other.get_node("Companion")
	check(await until(func() -> bool: return pets.active(peer) == "umbralisk", 15.0), "o anfitrião registra o bicho do cliente")
	check(pets.owned(1).is_empty(), "e só dele")
	check(await until(func() -> bool: return comp.follower != null, 5.0), "o anfitrião vê o pet do cliente")
	check(await until(func() -> bool: return other.mount == "umbralisk" and comp.steed != null, 15.0), "o anfitrião vê o cliente montado")
	await frames(10)
	check(other.avatar.riding and other.avatar.position.y > 0.1, "sentado no lombo")
	check(await until(func() -> bool: return other.mount.is_empty() and comp.steed == null, 15.0), "e vê quando ele desce")
	check(int(director.stash["meat"]) == 0, "a isca saiu da mochila do grupo")

	# voo: o anfitrião vê no ar, e o lobo de baixo não alcança
	pets.grant(peer, "aeralon")
	check(await until(func() -> bool: return other.flying and other.out_of_reach(), 20.0), "o anfitrião vê o cliente voando")
	await frames(30)
	check(comp.steed != null and comp.steed.mode == "air", "com o bicho no modo de voo (%s)" % (comp.steed.mode if comp.steed != null else "sem montaria"))
	var life: float = other.health
	sweeping = false
	director._spawn_creature("wolf", WorldTerrain.snap(other.global_position + Vector3(4, 0, 0)))
	await physics_frame
	check(get_nodes_in_group("enemies").any(func(e: Node3D) -> bool: return e.global_position.distance_to(other.global_position) < 12.0), "lobo embaixo")
	await frames(300)
	check(other.flying and other.health >= life, "lobo embaixo não fere quem voa (%.0f de %.0f)" % [other.health, life])
	sweeping = true
	check(await until(func() -> bool: return not other.flying and other.mount.is_empty(), 20.0), "e vê o pouso")

	# nado montado
	pets.grant(peer, "aquorim")
	check(await until(func() -> bool: return other.mount == "aquorim" and other.swimming, 20.0), "o anfitrião vê o cliente na tartaruga dentro da água")
	await frames(20)
	check(comp.steed != null and comp.steed.mode == "water", "com o bicho no modo de nado")
	await frames(90)


func as_client(players: Node, director: Node) -> void:
	var me: Variant
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
	var pets: Node = director.get("pets")
	me.global_position = WorldTerrain.snap(Vector3(-10, 0, 70)) + Vector3.UP * 0.1
	check(await until(func() -> bool: return pets._creature != null, 15.0), "o cliente vê o selvagem")
	check(await until(func() -> bool: return int(director.stash.get("meat", 0)) >= 4 and pets._creature != null, 10.0), "a carne do grupo chega ao cliente")
	await frames(20)
	print("     ", pets._creature.interaction_info(me), " vida ", me.health, " caído ", me.downed, " alvo ", me.get("_interact_target"))
	var limit := Time.get_ticks_msec() + 9000
	while pets.active(me.peer_id()).is_empty() and Time.get_ticks_msec() < limit:
		Input.action_press("interact")
		await physics_frame
	Input.action_release("interact")
	check(pets.active(me.peer_id()) == "umbralisk", "o cliente doma")
	await frames(60)
	Input.action_press("mount")
	await frames(2)
	Input.action_release("mount")
	check(me.mount == "umbralisk", "o cliente monta (%s)" % pets.mount_problem(me))
	await frames(120)
	me.dismount()
	check(await until(func() -> bool: return pets.active(me.peer_id()) == "aeralon", 20.0), "o cliente ganha o Aeralon")
	await frames(30)
	Input.action_press("mount")
	await frames(2)
	Input.action_release("mount")
	await frames(20)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	check(await until(func() -> bool: return me.flying and me.out_of_reach(), 8.0), "o cliente decola (%s)" % me.mount)
	await frames(480)
	Input.action_press("mount")
	await frames(2)
	Input.action_release("mount")
	check(await until(func() -> bool: return pets.active(me.peer_id()) == "aquorim", 25.0), "o cliente ganha a Aquorim")
	await frames(30)
	Input.action_press("mount")
	await frames(2)
	Input.action_release("mount")
	await frames(10)
	me.global_position = Vector3(-45, -0.7, 22)
	check(await until(func() -> bool: return me.swimming and me.mount == "aquorim", 8.0), "e nada montado")
	await frames(200)
