extends SceneTree
## Fôlego e nível de natação: gasto, descanso, exaustão, treino, save e barra na tela.
##   godot --headless --path . --script res://tests/swim_breath_smoke.gd
## Com janela e uma pasta depois de --, salva folego.png, folego_baixo.png e heroi.png.
const Swimming = preload("res://scripts/game/swimming.gd")
const POND := Vector3(-45, -0.7, 22)
const SEA := Vector3(20, -0.7, 460)
var failures := 0


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func swim(action: String, count: int) -> void:
	for i in count:
		Input.action_press(action)
		await physics_frame
	Input.action_release(action)


func shot(file: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await frames(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(file))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	check(Swimming.level_for(0) == 1 and Swimming.level_for(149) == 1 and Swimming.level_for(150) == 2 and Swimming.level_for(390) == 3, "level steps 150 m, +240 m")
	check(Swimming.level_for(9e9) == Swimming.MAX_LEVEL and Swimming.level_progress(9e9) == [0, 0], "level cap")
	check(Swimming.clean("x") == 0.0 and Swimming.clean(-5) == 0.0 and Swimming.clean(NAN) == 0.0 and Swimming.clean(12) == 12.0, "saved metres are cleaned")
	print("ALCANCE ", [1, 5, 10, 15, 20].map(func(l: int) -> String: return "nv %d = %d m" % [l, Swimming.reach(l)]))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var folder := OS.get_environment("TEMP").path_join("ecos-nado-%d" % OS.get_process_id())
	director.set("save_path", folder + ".save")
	director.set("character_save_dir", folder)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Nadador"
	hud.port_input.text = str(58100 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var player := get_first_node_in_group("players") as PlayerController
	var bar := current_scene.get_node("Interface/GameHud").find_child("Breath", true, false) as Control
	check(player != null and bar != null and not bar.visible, "bar hidden on land")
	check(is_equal_approx(player.breath, 30.0), "level 1 starts with 30 s")

	player.global_position = SEA
	player.velocity = Vector3.ZERO
	await frames(40)
	check(player.swimming, "swimming in the open sea")
	var from := player.breath
	await frames(60)
	check(absf(from - player.breath - Swimming.IDLE_DRAIN) < 0.05, "treading spends little (%.2f)" % (from - player.breath))
	from = player.breath
	var at := player.global_position
	await swim("move_left", 180)
	check(absf(from - player.breath - 3.0) < 0.1, "3 s swimming spends 3 s (%.2f)" % (from - player.breath))
	var gone := Vector2(at.x, at.z).distance_to(Vector2(player.global_position.x, player.global_position.z))
	await frames(40)
	var meters := float(director.call("swim_meters", 1))
	check(meters >= 10.0 and meters <= gone + 3.0, "server counted %.1f m of %.1f m" % [meters, gone])
	check(bar.visible, "bar shows in water")
	await shot("folego.png")

	from = player.breath
	Input.action_press("dodge")
	await swim("move_left", 2)
	Input.action_release("dodge")
	check(from - player.breath > 2.9, "dash costs breath (%.2f)" % (from - player.breath))
	await frames(60)

	# subir de nível
	director.progress[1]["swim"] = 145.0
	await swim("move_right", 200)
	await frames(5)
	check(int(director.call("swim_level", 1)) == 2 and player.swim_level == 2 and is_equal_approx(player.max_breath, 35.0), "level 2 gives 35 s")
	check(absf(player._swim_pace() - 0.90 * 1.01) < 0.001, "level 2 swims 1% faster")

	# montado: não gasta nem treina
	meters = float(director.call("swim_meters", 1)) + float(director.get("_swim_new").get(1, 0.0))
	player.mount = "dolphin_test"
	from = player.breath
	player._tick_breath(1.0, true)
	check(player.breath > from, "a swimming mount rests the hero")
	director.call("_tick_swim")
	player.mount = ""
	check(absf(float(director.call("swim_meters", 1)) - meters) < 0.2, "mounted metres do not train")
	player.form = "dolphin"
	from = player.breath
	player._tick_breath(1.0, true)
	player.form = ""
	check(player.breath == from, "dolphin form keeps the breath still")

	# sem fôlego
	player.breath = 6.0
	await frames(2)
	await shot("folego_baixo.png")
	player.breath = 0.02
	var health := player.health
	await swim("move_left", 150)
	check(player.breath == 0.0, "breath runs out")
	check(absf(health - player.health - player.max_health * 0.08) < 0.5, "drowning hurts 4%%/s (%.1f of %.0f)" % [health - player.health, player.max_health])
	check(Vector2(player.velocity.x, player.velocity.z).length() < 2.6, "exhausted hero crawls (%.2f m/s)" % Vector2(player.velocity.x, player.velocity.z).length())
	var charges := player.dodge_charges
	player._try_swim_dash(Vector3.LEFT)
	check(player.dodge_charges == charges, "no dash without breath")
	player.health = 1.0
	await frames(75)
	check(player.downed, "drowning downs the hero")
	player.revive()
	player.global_position = Vector3(0, 0.15, 3)
	player.velocity = Vector3.ZERO
	await frames(10)
	player.breath = 0.0
	await frames(400)
	check(is_equal_approx(player.breath, player.max_breath) and not bar.visible, "land restores the breath and hides the bar")

	# save
	director.progress[1]["swim"] = 777.0
	check(director.call("save_character", 1) == OK, "character saved")
	var saved: Dictionary = preload("res://scripts/game/character_save.gd").load_character("Nadador", folder)
	check(float(saved.get("progress", {}).get("swim", 0.0)) == 777.0, "swim metres saved")
	var merged: Dictionary = director.call("_merge_character_save", {"progress": {"xp": 50, "swim": 20.0}}, {"class": "guardian", "progress": {"xp": 10, "swim": 777.0}}, "guardian")
	check(float(merged["progress"]["swim"]) == 777.0 and int(merged["progress"]["xp"]) == 50, "merge keeps the best training")
	var window := current_scene.get_node_or_null("Interface/GameHud/Talents")
	if window != null:
		window.call("open_for", player, director)
		await frames(20)
		var label := window.find_child("Swim", true, false) as Label
		check(label != null and label.text.contains("Natação nível 4"), "hero window shows the level: " + (label.text.replace("\n", " | ") if label != null else "?"))
		await shot("heroi.png")
	else:
		check(false, "hero window found")
	root.get_node("NetworkManager").call("leave_game")
	print("SWIM BREATH ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
