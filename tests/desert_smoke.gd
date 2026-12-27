extends SceneTree
## -- <pasta de capturas> [host|client] [porta]. Em rede o anfitrião fica no Ermo.
const Map = preload("res://scripts/world/desert_map.gd")
const Data = preload("res://scripts/game/game_data.gd")
var failed := false
var args := OS.get_cmdline_user_args()
var role := args[1] if args.size()>1 else "solo"

func _initialize() -> void:
	run.call_deferred()

func until(test: Callable, seconds := 20.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec()<limit:
		if test.call():
			return true
		await physics_frame
	return false

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	failed = failed or not ok

func photo(label: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(label+".png"))

func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var profile: Dictionary = hud.character_creator.get_profile()
	profile["class"] = "guardian"
	hud.character_creator.set_profile(profile)
	hud._new_style = "dual" if role=="client" else "shield"
	hud.name_input.text = "Azhar"+role
	hud.port_input.text = args[2] if args.size()>2 else "57995"
	hud.address_input.text = "127.0.0.1"
	if role=="client":
		hud.start_join()
	else:
		hud.start_host()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count()==(1 if role=="solo" else 2),110):
		print("FAIL entrada")
		quit(1)
		return
	var hero: Variant
	for p in players.get_children():
		if role=="solo" or p.get_multiplayer_authority()!=1:
			hero = p
	if role!="host":
		hero.immortal = true
	else:      # a primeira ida é de navio (desert_ship.gd); aqui os dois já foram
		director.campaign.set_flag("azhar_reached")
	var land := current_scene.get_node("Frontier/DesertLands/SunGate")
	var back := land.get_node("../ReturnGate")
	if role=="host":
		check(await until(func() -> bool: return Map.holds(hero.global_position.x)), "servidor confirma entrada")
		var local: Variant = players.get_node("1")
		local.immortal = true
		local.global_position = WorldTerrain.snap(Map.LAND_GATE+Vector3(1.,0.,3.),.13)
		land.rpc_id(1,"request_use")
		check(Map.holds(local.global_position.x),"anfitrião atravessa também")
		check(await until(func() -> bool: return hero.global_position.z<0 and Map.holds(hero.global_position.x)), "servidor confirma arena")
		local.global_position = Map.world(Vector2(4,-36),.1)
		await create_timer(1.2).timeout
		var bosses := 0
		for mob in director.get_enemies():
			if mob.kind=="dune_devourer":
				bosses+=1
		check(bosses==1,"um único chefe para a dupla")
		check(await until(func() -> bool: return not Map.holds(hero.global_position.x)), "servidor confirma retorno")
		local.global_position = Map.GATE+Vector3(1.,.1,3.)
		back.rpc_id(1,"request_use")
		check(not Map.holds(local.global_position.x),"retorno do anfitrião")
		await create_timer(2).timeout
		quit(int(failed))
		return
	await create_timer(1).timeout
	land.rpc_id(1,"request_use")
	await create_timer(.4).timeout
	check(not Map.holds(hero.global_position.x),"bloqueia à distância")
	hero.global_position = WorldTerrain.snap(Map.LAND_GATE+Vector3(2,0,4),.12)
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()
	await create_timer(1).timeout
	print("GATE ",land.global_position," HERO ",hero.global_position," ",hero.interaction)
	await photo("terra")
	check(hero.get("_interact_target")==land,"portal no Ermo")
	if role=="solo":
		land.rpc_id(1,"request_use")
		await create_timer(.5).timeout
		check(not Map.holds(hero.global_position.x),"portal fechado antes do navio")
		director.campaign.set_flag("azhar_reached")
	land.rpc_id(1,"request_use")
	check(await until(func() -> bool: return Map.holds(hero.global_position.x),4),"viajou")
	await create_timer(1.6).timeout
	print("AZHAR ",hero.global_position," ",hero.interaction)
	check(absf(hero.global_position.y-3)<.3,"chão")
	await photo("chegada")
	var ui: Variant = current_scene.get_node("Interface/GameHud")
	ui._world_map.open_for(hero,director)
	await create_timer(.4).timeout
	await photo("mapa")
	ui._world_map.close_map()
	if role=="solo":
		Input.action_press("move_forward")
		await create_timer(1.79).timeout
		Input.action_release("move_forward")
		await create_timer(.35).timeout
		var layer := get_first_node_in_group("track_layer")
		if layer:
			print("TRACKS ",layer.get("made"))
		await photo("passos")
	var kinds := {}
	for dest: Vector2 in [Vector2(22,60),Vector2(-53,18),Vector2(49,32),Vector2(-9,-20),Vector2(-66,74),Vector2(36,84),Vector2(0,-37)]:
		hero.global_position = Map.world(dest,.14)
		hero.velocity = Vector3.ZERO
		hero.reset_physics_interpolation()
		await create_timer(.95).timeout
		if role=="solo":
			director.call("_process_wildlife")
		await create_timer(.5).timeout
		for enemy in director.get_enemies():
			if Map.holds(enemy.global_position.x):
				kinds[enemy.kind] = enemy
		await photo("jogo"+str(int(dest.x)))
		if dest.x==-9 and role=="solo":
			await create_timer(2.8).timeout
			await photo("assombro")
	print("ENEMIES ",kinds.keys())
	for kind in preload("res://scripts/enemies/desert_beasts.gd").KINDS:
		check(kinds.has(kind),kind)
	if role=="solo" and kinds.has("dune_devourer"):
		var boss: Variant = kinds["dune_devourer"]
		boss.take_damage(boss.max_health*.54,hero,Vector3.ZERO,true)
		check(boss.in_fury(),"fase de fúria")
		await create_timer(4.2).timeout
		check(boss._fury_done,"ondas de pedra")
		kinds["dune_devourer"].take_damage(99999.,hero,Vector3.ZERO,true)
		await create_timer(.6).timeout
		check(director.is_running() and not director.boss_defeated,"chefe regional não encerra a campanha")
	hero.global_position = Map.GATE+Vector3(2.,.12,2.)
	hero.velocity = Vector3.ZERO
	await create_timer(.65).timeout
	check(hero.get("_interact_target")==back,"portal de volta")
	back.rpc_id(1,"request_use")
	check(await until(func() -> bool: return hero.global_position.distance_to(land.global_position)<6,4),"voltou ao Ermo")
	if role=="client":
		await create_timer(1.).timeout
	quit(int(failed))

