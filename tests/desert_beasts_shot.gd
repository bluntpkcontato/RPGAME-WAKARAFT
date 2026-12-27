extends SceneTree
## Fotos e poderes dos bichos de Azhar no jogo. -- <pasta> <porta> <bicho> [bicho...]
const Map = preload("res://scripts/world/desert_map.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
var args := OS.get_cmdline_user_args()
var hero: Variant
var cam: Camera3D

func _initialize() -> void:
	process_frame.connect(func() -> void:
		paused = false
		if root.mode!=Window.MODE_WINDOWED or root.position.x>-3000:
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1280,720)
			root.position = Vector2i(-4000,60))
	run.call_deferred()

func photo(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(label+".png"))

func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave",false)
	director.set("character_save_enabled",false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Fotos"
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count()==0:
		await process_frame
	hero = players.get_child(0)
	hero.max_health = 1e6
	hero.health = 1e6
	Storm.forced = 0.
	director.phase_time = director.phase_length*.42
	current_scene.get_node("Interface").visible = false
	var stage := Map.world(Vector2(0,-43),.14)
	hero.global_position = stage+Vector3(0,.1,7)
	for wild in director.get_enemies():      # o Devorador de verdade mora aqui
		wild.queue_free()
	await create_timer(3.).timeout
	cam = Camera3D.new()
	root.add_child(cam)
	cam.fov = 30.
	for kind: String in args.slice(2):
		for old in director.get_enemies():
			old.queue_free()
		await create_timer(.2).timeout
		var big := kind=="dune_devourer"
		var off := Vector3(5.5,6.,11.)*(1.75 if big else .62)
		var foe: Variant = director.call("_spawn_creature",kind,stage)
		cam.look_at_from_position(stage+off+Vector3.UP,stage+Vector3.UP*(2.6 if big else .9))
		cam.current = true
		hero.global_position = stage+Vector3(0,.1,8.5 if big else 5.)
		foe.set_physics_process(false)
		foe.rotation.y = PI*.86
		await create_timer(1.).timeout
		await photo(kind+"_parado")
		foe.set_physics_process(true)
		foe.set("_target_player",hero)
		foe.set("state","chase")
		hero.global_position = stage+Vector3(0,.1,13.)
		await create_timer(1.5 if big else .9).timeout
		cam.look_at_from_position(foe.global_position+off+Vector3.UP,foe.global_position+Vector3.UP*.9)
		await photo(kind+"_andando")
		var list: Array = Data.ENEMIES[kind].attacks
		var picks := {"sun_scarab":[0,2],"dune_scorpion":[1,2],"azhar_warden":[1,2],"sun_mummy":[1],"dune_devourer":[0,2,4],"glass_basilisk":[1,2],"bone_vulture":[0,2],"mirage_djinn":[0,2]}[kind] as Array
		for n: int in picks:
			var hit: Dictionary = list[n]
			foe.global_position = stage
			foe.velocity = Vector3.ZERO
			foe.set("state","chase")
			var gap := minf(float(hit.get("trigger",3.))*.8,8.) if hit.has("echo") or hit.has("dive") else 2.4
			if big:
				gap = maxf(gap,5.)
			hero.global_position = stage+Vector3(0,.1,gap)
			hero.velocity = Vector3.ZERO
			hero.rotation.y = 0.
			hero.set("_shield_up",false)
			foe.set("_target_player",hero)
			foe.rotation.y = PI
			cam.look_at_from_position(stage+off*1.25+Vector3(0,1,gap*.4),stage+Vector3(0,1.2,gap*.45))
			var before := float(hero.health)
			foe.call("_begin_attack",hit,hero.global_position-stage)
			await create_timer(float(hit.windup)*.86).timeout
			await photo("%s_g%d_arma"%[kind,n])
			await create_timer(float(hit.windup)*.14+float(hit.get("dive_time",hit.get("lunge_time",0.) if hit.has("lunge") else 0.))+.12).timeout
			await photo("%s_g%d_bate"%[kind,n])
			if hit.has("echo"):
				await create_timer(float(hit.echo.delay)-.02+(.30 if hit.echo.fx=="sunball" else .06)).timeout
				await photo("%s_g%d_eco"%[kind,n])
			print("GOLPE ",kind," ",n," tirou ",before-float(hero.health)," preso ",hero.get("_root_left"))
			await create_timer(.9).timeout
			hero.health = 1e6
			hero.downed = false
	quit(0)
