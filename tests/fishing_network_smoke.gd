extends SceneTree
## Pescaria pela rede: o cliente pesca, o anfitrião vê e paga o peixe. Dois processos:
##   ... --script res://tests/fishing_network_smoke.gd -- host 57955
##   ... --script res://tests/fishing_network_smoke.gd -- client 57955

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
	var fisher: Node3D
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			fisher = p
	director.call("grant_gear_all", ["fishing_rod"])
	var before: int = (director.get("stash") as Dictionary).get("raw_fish", 0)
	var look: Variant = (fisher.get("avatar") as Node).get("_created")
	var mode := func() -> String: return str(look._fishing.mode) if look._fishing != null else ""
	for want: Array in [["cast", "FishingCast"], ["bite", "FishingBite"], ["fight", "FishingStruggling"], ["land", "FishingTug"]]:
		check(await until(func() -> bool: return mode.call() == want[0] and look.anim.current_animation == want[1], 25.0), "o anfitrião vê %s (%s)" % want)
	check(look._fishing._root.visible, "e vê a vara na mão do cliente")
	check(await until(func() -> bool: return int((director.get("stash") as Dictionary).get("raw_fish", 0)) > before, 5.0), "o peixe do cliente entra no estoque")
	await frames(60)


func as_client(players: Node, director: Node) -> void:
	var me: Variant
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
	var spot: Variant = current_scene.find_child("HarborFishing", true, false)
	check(await until(func() -> bool: return director.call("has_gear", me.peer_id(), "fishing_rod"), 10.0), "o cliente recebe a vara")
	me.global_position = spot.global_position + Vector3(-0.9, 0.1, 0)
	me.velocity = Vector3.ZERO
	await frames(90)
	spot.start_fishing(me)
	await frames(120)
	spot._timer = 0.0
	await until(func() -> bool: return spot.state == "bite", 5.0)
	await frames(25)
	spot._start_fight()
	await frames(60)
	spot._pulled = 0.99
	Input.action_press("interact")
	check(await until(func() -> bool: return spot.state == "idle", 5.0), "o cliente termina a pesca")
	Input.action_release("interact")
	await frames(240)
