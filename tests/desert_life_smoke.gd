extends SceneTree
## Rotina, tempestade, navio e portal de Azhar. -- <pasta das fotos>
const Map = preload("res://scripts/world/desert_map.gd")
const Life = preload("res://scripts/world/desert_life.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
var failed := false
var out := ""
var hero: Variant
var director: Variant
var part := ""      # "rua" ou "areia": as duas metades rodam ao mesmo tempo

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	part = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size()>1 else ""
	process_frame.connect(_aside)
	run.call_deferred()

## A janela fica fora da tela e sem pausa: ninguém esbarra no teste.
func _aside() -> void:
	paused = false
	if DisplayServer.get_name()!="headless" and (root.mode!=Window.MODE_WINDOWED or root.position.x>-3000):
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1440,810)
		root.position = Vector2i(-4000,60)

func until(test: Callable,seconds := 20.) -> bool:
	var limit := Time.get_ticks_msec()+int(seconds*1000.)
	while Time.get_ticks_msec()<limit:
		if test.call():
			return true
		await physics_frame
	return false

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	failed = failed or not ok

func photo(label: String) -> void:
	if DisplayServer.get_name()=="headless" or out.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label+".png"))

func put(at: Vector3) -> void:
	hero.global_position = at
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()

## Hora de 0 a 24, pelo relógio do próprio jogo.
func clock(h: float) -> void:
	var c := h/24.
	if c<.27:
		c += 1.
	var spans := [["day",.27,.70],["dusk",.70,.80],["night",.80,1.18],["dawn",1.18,1.27]]
	for s: Array in spans:
		if c>=float(s[1]) and c<float(s[2]):
			if director.phase!=s[0]:
				director.phase = s[0]
				director.phase_length = {"day":400.,"dusk":14.,"night":80.,"dawn":8.}[s[0]]
			director.phase_time = director.phase_length*(c-float(s[1]))/(float(s[2])-float(s[1]))

func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Azharvida"
	hud.port_input.text = {"areia":"57872","foto":"57873"}.get(part,"57871")
	hud.address_input.text = "127.0.0.1"
	hud.start_host()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count()==1,110):
		print("FAIL entrada")
		quit(1)
		return
	hero = players.get_child(0)
	Storm.forced = 0.
	var gate := current_scene.get_node("Frontier/DesertLands/SunGate")
	var ship := get_first_node_in_group("desert_ship")
	var folk := current_scene.get_node("Frontier/DesertFolk")
	hero.immortal = true
	if part=="foto":
		await close_ups()
		Storm.forced = -1.
		quit(0)
		return
	if part!="areia":
		await street(gate,ship,folk)
	else:
		check(await until(func() -> bool: return folk.get_node("Nav").ready_to_walk,20),"caminhos prontos")
	if part!="rua":
		await sand(folk)
	Storm.forced = -1.
	quit(int(failed))

func street(gate: Node3D,ship: Node3D,folk: Node) -> void:
	# --- portal e navio
	put(WorldTerrain.snap(Map.LAND_GATE+Vector3(2,0,4),.12))
	await create_timer(.8).timeout
	await photo("portao_dormindo")
	gate.rpc_id(1,"request_use")
	await create_timer(.4).timeout
	check(not Map.holds(hero.global_position.x),"portão travado antes do navio")
	put(ship.global_position+Vector3(.6,.1,0))
	await create_timer(.6).timeout
	check((ship.interaction_info(hero) as Dictionary).is_empty(),"navio não chama antes do anel")
	ship.rpc_id(1,"request_use")
	await create_timer(1.6).timeout
	check(not Map.holds(hero.global_position.x),"navio não sai antes do anel")
	director.campaign.set_flag("desert_road_open")
	await create_timer(1.).timeout
	check(hero.get("_interact_target")==ship,"navio chama depois do anel")
	await photo("navio")
	ship.rpc_id(1,"request_use")
	check(await until(func() -> bool: return Map.holds(hero.global_position.x),5),"navio leva a Azhar")
	check(director.campaign.has_flag("azhar_reached"),"viagem guardada na campanha")
	put(WorldTerrain.snap(Map.LAND_GATE+Vector3(2,0,4),.12))
	await create_timer(.8).timeout
	gate.rpc_id(1,"request_use")
	check(await until(func() -> bool: return Map.holds(hero.global_position.x),4),"portão aberto depois do navio")
	await create_timer(5.).timeout
	# --- rotina
	var nav := folk.get_node("Nav")
	check(await until(func() -> bool: return nav.ready_to_walk,20),"caminhos prontos")
	for who: String in Life.DAYS:
		for s: Array in Life.DAYS[who].slots:
			for spot: Vector2 in s[2]:
				if spot.distance_to(Vector2(nav._cell(spot)))>1.3:
					check(false,"%s: lugar dentro de parede %s" % [who,spot])
				if nav.route(Life.DAYS[who].home,spot).is_empty():
					check(false,"%s: sem caminho até %s" % [who,spot])
	hero.immortal = true
	put(Map.world(Vector2(-59.5,20.4),.14))
	for h: Array in [["manha",8.2],["tarde",14.4],["noite",19.9]]:
		clock(h[1])
		for one in folk.get_children():
			if one.get("who"):
				one._placed = false
		await create_timer(1.8).timeout
		var seen := []
		for one in folk.get_children():
			if one.get("who"):
				seen.append("%s=%s" % [one.who,one.activity])
		print(h[0]," ",", ".join(seen))
		await photo(h[0])
	var seated := 0
	for one in folk.get_children():
		if one.get("who") and one.activity.begins_with("sit"):
			seated += 1
	check(seated>=5,"roda da fogueira cheia (%d)" % seated)
	# --- andar de verdade, sem pular
	clock(11.3)
	for one in folk.get_children():
		if one.get("who"):
			one._placed = false
	await create_timer(1.).timeout
	clock(14.)
	var amina := folk.get_node("Amina")
	var from: Vector2 = amina.flat()
	await create_timer(4.).timeout
	check(amina.flat().distance_to(from)>2.,"Amina anda até o trabalho")
	await photo("andando")

func sand(folk: Node) -> void:
	clock(13.)
	put(Map.world(Vector2(-59.5,20.4),.14))
	await create_timer(2.).timeout
	Storm.forced = 1.
	put(Map.world(Vector2(-59.5,20.4),.14))
	await create_timer(2.2).timeout
	await photo("correndo")
	var late := {}
	check(await until(func() -> bool:
		late.clear()
		var left := 0
		for one in folk.get_children():
			if one.get("who") and one.visible and one.who!="Layla":
				left += 1
				late[one.who] = [one.flat(),one._to,one._busy,one.activity]
		return left==0,40),"todos entram na tempestade")
	print("FORA ",late)
	hero.immortal = false
	var life: float = hero.health
	await create_timer(6.5).timeout
	check(hero.health>=life,"mercado protege")
	put(Map.world(Vector2(-20,60),.14))
	hero.health = hero.max_health
	await create_timer(6.8).timeout
	var ray := PhysicsRayQueryParameters3D.create(hero.global_position+Vector3.UP*1.3,hero.global_position+Vector3.UP*1.3-Storm.WIND.normalized()*6.,1)
	var wall: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(ray)
	print("PAREDE ",wall.get("position"),wall.get("collider"))
	print("VENTO abrigo=",Storm.sheltered(hero.global_position,hero.get_world_3d().direct_space_state)," vida=",hero.health," max=",hero.max_health," imortal=",hero.immortal," caido=",hero.downed," pos=",hero.global_position)
	await photo("tempestade")
	var lost: float = hero.max_health-hero.health
	check(lost>0. and lost<hero.max_health*.05,"arranhão pequeno (%.1f de %.0f)" % [lost,hero.max_health])
	hero.health = 1.5
	await create_timer(6.5).timeout
	check(hero.is_alive() and hero.health>=1.,"areia nunca derruba")
	hero.health = hero.max_health
	hero.immortal = true
	put(Map.world(Vector2(9,71),.14))
	await create_timer(3.).timeout
	await photo("camelos_deitados")
	Storm.forced = 0.
	put(Map.world(Vector2(-59.5,20.4),.14))
	check(await until(func() -> bool: return folk.get_node("Dalia").visible,8),"voltam à rua")
	# --- relógio
	var peaks := 0
	for day in range(1,30):
		for t in 400:
			if Storm.at_time(day,"day",t,400.)>.99:
				peaks += 1
				break
	check(peaks==29,"uma tempestade por dia")

func shot(label: String,at: Vector3,off: Vector3,fov := 30.) -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(at+off,at)
	cam.current = true
	await create_timer(.7).timeout
	await photo(label)
	cam.queue_free()

func close_ups() -> void:
	current_scene.get_node("Interface").visible = false
	clock(9.6)
	for spot: Array in [["mata",Vector3(-140,0,8)],["campina",Vector3(42,0,104)]]:
		put(WorldTerrain.snap(spot[1],.1))
		await create_timer(2.5).timeout
		await shot(spot[0],hero.global_position,Vector3(0,9.5,7.5))
		await shot(spot[0]+"_perto",hero.global_position+Vector3(1.5,0,1),Vector3(0,3.6,3.2))
	put(Map.world(Vector2(-59,20),.14))
	await create_timer(3.).timeout
	var mid := Map.world(Vector2(-59,16),1.)
	await shot("fonte",mid,Vector3(0,5.6,8.2))
	await shot("praca",mid,Vector3(0,14,13))
	await shot("agua",mid+Vector3.UP*.3,Vector3(1.6,2.3,4.2))
	for b: Array in [["tempero",-63,10],["fruta",-55,10],["pano",-67,18],["louca",-55,22]]:
		await shot(b[0],Map.world(Vector2(b[1],b[2]+.6),1.2),Vector3(.8,2.5,4.4))
	put(Map.world(Map.POOL+Vector2(0,13),.14))
	await create_timer(1.5).timeout
	await shot("oasis",Map.world(Map.POOL+Vector2(0,8.5),.3),Vector3(0,6,7))
	Storm.forced = 1.
	put(Map.world(Vector2(-20,60),.14))
	await create_timer(4.).timeout
	await photo("tempestade")
