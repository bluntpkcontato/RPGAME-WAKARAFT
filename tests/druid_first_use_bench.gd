extends SceneTree
## Engasgo do primeiro uso no mundo de verdade: formas e efeitos do Druida, e a chegada de cada bicho.
## Mostra o pior quadro logo depois de cada um (precisa de janela).
##   godot --path . --script res://tests/druid_first_use_bench.gd
const Terrain := preload("res://scripts/world/world_terrain.gd")
const SpiritFx := preload("res://scripts/combat/spirit_fx.gd")
const ExtraFx := preload("res://scripts/combat/extra_fx.gd")
const Beast := preload("res://scripts/player/druid_form_visual.gd")
const MOBS := ["boar", "zoifly", "spider", "slime", "wolf", "goblin", "hood_raider", "mecawolf"]
var _idle := 0.0
var _sum := 0.0
var _over := 0

func _initialize() -> void:
	create_timer(170.0).timeout.connect(func() -> void: print("TEMPO"); quit(2))
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "druid", "race": "human"})
	hud.name_input.text = "Banco"
	hud.port_input.text = "57894"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player := players.get_child(0) as CharacterBody3D
	var d: Node = current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	d.call("_enter_phase", "day")
	player.set("max_health", 1e6)
	player.set("health", 1e6)
	await create_timer(10.0).timeout      # o ensaio do carregamento termina aqui dentro
	player.global_position = Terrain.snap(Vector3(60, 0, 20)) + Vector3.UP * 0.1
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(2.0).timeout
	Engine.max_fps = 60
	_idle = await _worst(2.0)
	print("PARADO pior quadro %.0f ms" % _idle)
	var at := player.global_position
	var aim := Vector3.FORWARD
	for form: String in ["tiger", "bear", "eagle", "dolphin"]:
		var beast := Beast.new()
		beast.position = at + Vector3(2, 0, 0)
		current_scene.add_child(beast)
		beast.setup(form, player)
		await _step("forma " + form)
		beast.queue_free()
	var data := {"player": player.get_path(), "at": at, "aim": aim, "to": at + aim * 5.0, "from": at, "seconds": 0.6, "radius": 3.0,
		"reach": 5.0, "arc": 80.0, "width": 1.2, "flip": false, "bear": false, "index": 0, "last": true, "form": "tiger", "id": 9901,
		"marks": PackedVector3Array([at + aim * 3.0]), "el": ""}
	for what: String in ["druid_gather", "druid_shift", "druid_mend", "druid_breath", "druid_rend", "druid_rush", "druid_frenzy", "druid_quake",
			"druid_roots", "druid_roar", "druid_hunt", "druid_bark", "druid_storm", "druid_gale", "druid_talons", "druid_spring", "druid_land"]:
		SpiritFx.play(d, what, data)
		await _step(what)
	for what: String in ["x_thorns", "x_swarm", "x_strangle", "x_moon", "x_stampede", "x_thorns"]:
		ExtraFx.play(d, what, data)
		await _step(what)
	for kind: String in MOBS:
		d.call("_spawn_creature", kind, Terrain.snap(at + Vector3(4, 0, -3)))
		await _step("bicho " + kind)
	print("TOTAL de atraso acima do parado: %.0f ms; quadros piores que 50 ms: %d" % [_sum, _over])
	quit()

func _step(title: String) -> void:
	var worst := await _worst(0.5)
	_sum += maxf(worst - _idle, 0.0)
	_over += int(worst > 50.0)
	print("%-20s %.0f ms" % [title, worst])

func _worst(seconds: float) -> float:
	var last := Time.get_ticks_usec()
	var stop := last + int(seconds * 1e6)
	var worst := 0
	while last < stop:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	return worst / 1000.0
