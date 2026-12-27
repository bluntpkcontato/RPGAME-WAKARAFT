extends SceneTree
## Zahra e o gênio no jogo. -- <pasta de capturas> [solo|host|client] [porta]
const Map = preload("res://scripts/world/desert_map.gd")
const Lamp = preload("res://scripts/world/desert_lamp.gd")
var failed := false
var args := OS.get_cmdline_user_args()
var role := args[1] if args.size()>1 else "solo"
var director: Variant
var hero: Variant
var city: Variant
var lamp: Variant

func _initialize() -> void:
	process_frame.connect(func() -> void:
		paused = false
		if DisplayServer.get_name()!="headless" and (root.mode!=Window.MODE_WINDOWED or root.position.x>-3000):
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1280,720)
			root.position = Vector2i(-4000,60))
	run.call_deferred()

func until(test: Callable, seconds := 8.0) -> bool:
	var limit := Time.get_ticks_msec()+int(seconds*1000.)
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

func close(label: String,from: Vector3,to: Vector3) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var before := root.get_camera_3d()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 45.
	cam.look_at_from_position(from,to)
	cam.current = true
	await create_timer(.25).timeout
	await photo(label)
	before.current = true
	cam.queue_free()

func go(at: Vector2,face := Vector2.INF) -> void:
	hero.global_position = Map.world(at,.14)
	hero.velocity = Vector3.ZERO
	if face!=Vector2.INF:
		hero.rotation.y = atan2(at.x-face.x,at.y-face.y)
	hero.reset_physics_interpolation()
	await create_timer(.35).timeout

func mine(peer := 0) -> Dictionary:
	return Lamp.state(director,peer if peer>0 else int(hero.peer_id()))

func near(kind: String,far := 16.) -> int:
	var n := 0
	for foe in director.get_enemies():
		if foe.kind==kind and foe.global_position.distance_to(hero.global_position)<far:
			n += 1
	return n

func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Zahra"+role
	hud.port_input.text = args[2] if args.size()>2 else "57993"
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
	for p in players.get_children():
		if role=="solo" or p.get_multiplayer_authority()!=1:
			hero = p
	preload("res://scripts/world/desert_storm.gd").forced = 0.
	city = get_first_node_in_group("mirage_city")
	lamp = get_first_node_in_group("mirage_lamp")
	var walls: StaticBody3D = city.get_node("Walls")
	if role=="host":
		var peer: int = hero.get_multiplayer_authority()
		players.get_node("1").immortal = true
		hero.immortal = true
		check(await until(func() -> bool: return walls.collision_layer==1,40),"servidor levanta a parede para o convidado")
		check(await until(func() -> bool: return mine(peer).get("lamp",false),40),"servidor guarda a lâmpada do convidado")
		check(await until(func() -> bool: return mine(peer).get("done",false),60),"servidor encerra o pacto do convidado")
		check(not mine(1).get("lamp",false) and not mine(1).get("done",false),"anfitrião segue sem nada")
		var saved: Dictionary = Lamp.clean(JSON.parse_string(JSON.stringify(mine(peer))))
		check(saved.done and "livre" in saved.wishes,"pacto sobrevive ao arquivo")
		check(await until(func() -> bool: return walls.collision_layer==0,20),"parede some sem ninguém por perto")
		await until(func() -> bool: return players.get_child_count()==1,60)      # quem fecha a sala é o último a sair
		quit(int(failed))
		return
	hero.immortal = true
	director.phase_time = director.phase_length*.42
	var listed := false
	for place: Variant in Map.PLACES:
		listed = listed or "Zahra" in str(place)
	check(not listed,"fora da lista do mapa")
	await go(Map.ZAHRA+Vector2(-62,4),Map.ZAHRA)
	await create_timer(1.5).timeout
	check(city.form==0. and not city.get_node("Town").visible and walls.collision_layer==0,"de longe não existe")
	await photo("1_longe")
	if role=="solo":
		var ui: Variant = current_scene.get_node("Interface/GameHud")
		ui._world_map.open_for(hero,director)
		await create_timer(.4).timeout
		await photo("2_mapa")
		ui._world_map.close_map()
	await go(Map.ZAHRA+Vector2(-26,1),Map.ZAHRA)
	await create_timer(1.3).timeout
	await photo("3_formando")
	check(await until(func() -> bool: return city.form==1.),"revela-se de perto")
	check(walls.collision_layer==1,"parede de pé")
	await create_timer(.5).timeout
	await photo("4_formada")
	var folk := 0
	for one in city.get_children():
		if one is CharacterBody3D or one.has_method("interaction_info"):
			folk += int(one.visible)
	check(folk>=6,"moradores presentes (%d)"%folk)
	await go(Map.ZAHRA+Vector2(-9,1),Map.ZAHRA+Vector2(0,-12))
	await create_timer(.8).timeout
	await photo("5_praca")
	# --- a lâmpada
	var stall := Map.ZAHRA+Vector2(10,-3.6)
	await go(stall,Map.ZAHRA+Vector2(10,-7))
	await create_timer(1.2).timeout
	await photo("6_lampadas")
	await close("6b_qadir",Map.world(Map.ZAHRA+Vector2(4.5,-4.5),2.2),Map.world(Map.ZAHRA+Vector2(10,-7),1.))
	print("ALVO ",hero.interaction)
	var calm := Lamp.still(mine(),int(hero.peer_id()))
	lamp.lamps[(calm+1)%7].rpc_id(1,"request_use")
	check(await until(func() -> bool: return int(mine().get("tries",0))==1,4),"lâmpada errada vira areia")
	await create_timer(.5).timeout
	calm = Lamp.still(mine(),int(hero.peer_id()))
	lamp.lamps[calm].rpc_id(1,"request_use")
	check(await until(func() -> bool: return mine().get("lamp",false),4),"lâmpada quieta é dele")
	lamp.rub.rpc_id(1,"request_use")
	await create_timer(.5).timeout
	check(int(mine().get("rub",0))==0,"dentro da miragem não acorda")
	# --- fora da cidade
	await go(Map.ZAHRA+Vector2(-20,-45),Map.ZAHRA+Vector2(-20,-60))
	check(await until(func() -> bool: return city.form==0.),"some quando ele vai embora")
	if role=="solo":
		check(walls.collision_layer==0,"parede some junto")
	for i in 3:
		await create_timer(.5).timeout
		if i==0:
			check(hero.get("_interact_target")==lamp.rub,"oferece esfregar")
		lamp.rub.rpc_id(1,"request_use")
	check(await until(func() -> bool: return lamp._genies.size()==1,4),"Zuhr aparece")
	await create_timer(3.6).timeout
	await photo("7_genio")
	if DisplayServer.get_name()!="headless":
		var zuhr: Node3D = lamp._genies.values()[0]
		var way: Vector3 = (hero.global_position-zuhr.global_position).normalized()
		await close("7b_genio",zuhr.global_position+way*6.+Vector3(1.6,3.6,0),zuhr.global_position+Vector3.UP*2.3)
	var opened := 0
	for one in lamp.wishes:
		opened += int(one.open)
	check(opened==4,"quatro desejos no ar")
	var order := [3] if role=="client" else [0,1,2]
	for n: int in order:
		var gold := int(director.stash.get("gold",0))
		var xp := int(director.xp_of(int(hero.peer_id())))
		hero.health = hero.max_health if n!=2 else hero.max_health*.3
		lamp.wishes[n].rpc_id(1,"request_use")
		check(await until(func() -> bool: return Lamp.WISHES[n] in mine().get("wishes",[]),4),"desejo "+Lamp.WISHES[n])
		await create_timer(1.6).timeout
		await photo("8_"+Lamp.WISHES[n])
		if role=="solo":
			match n:
				0: check(int(director.stash.get("gold",0))>=gold+150 and near("sun_scarab")>=3,"ouro e os donos dele")
				1: check(int(director.xp_of(int(hero.peer_id())))!=xp and near("mirage_djinn")>=1,"saber e o djinn")
				2: check(hero.health>=hero.max_health*.99,"vida cheia")
	check(await until(func() -> bool: return mine().get("done",false),4),"pacto acabou")
	check(await until(func() -> bool: return lamp._genies.is_empty() or not is_instance_valid(lamp._genies.values()[0]),14),"Zuhr vai embora")
	lamp.rub.rpc_id(1,"request_use")
	await create_timer(1.).timeout
	check(int(mine().get("rub",0))==0,"não repete")
	quit(int(failed))
