extends SceneTree
## Escudo do Guardião (bloqueio, aparada, graus), rolagem, fibra, ataque x coleta,
## respawn por região, cofre do poço e ritmo do nado.
##   godot --headless --path . --script res://tests/shield_and_world_smoke.gd
## Com janela e "-- <pasta>" também salva fotos do bloqueio e da rolagem.

const Catalog = preload("res://scripts/player/character_catalog.gd")
const Data = preload("res://scripts/game/game_data.gd")
const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var failures := 0
var player: Node3D
var director: Node
var shots := ""


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func snap(label: String) -> void:
	if shots.is_empty():
		return
	var game_cam := root.get_camera_3d()
	if not label.begins_with("tela"):
		var cam := Camera3D.new()
		cam.fov = 40.0
		cam.near = 1.2
		current_scene.add_child(cam)
		var yaw: float = player.get("visual_root").global_rotation.y
		var off := Vector3(0.9, 1.1, -3.2) if not label.begins_with("rolagem") else Vector3(3.6, 1.4, 0.0)
		if label.begins_with("fibra"):
			off = Vector3(2.5, 3.5, 2.5)
		var mid := player.global_position + Vector3(0, 0.9, 0)
		cam.look_at_from_position(mid + off.rotated(Vector3.UP, yaw), mid)
		cam.make_current()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(label + ".png"))
	game_cam.make_current()


func press(action: String, hold: int) -> void:
	Input.action_press(action)
	await frames(hold)
	Input.action_release(action)


## Dano sofrido por um golpe de 20.
func hit(source: Node3D = null) -> float:
	player.set("health", 150.0)
	player.set("_invulnerable", 0.0)
	player.call("deal_damage_from_server", 20.0, player.global_position + Vector3(0, 0, 1.5), 0.0, source)
	return 150.0 - float(player.get("health"))


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		shots = args[0]
		DirAccess.make_dir_recursive_absolute(shots)
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-shield-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Escudo"
	hud.port_input.text = str(24100 + OS.get_process_id() % 200)
	hud.start_host()
	await frames(20)
	player = current_scene.get_node("Players/1")
	check(player.get("class_id") == "guardian", "herói é Guardião")
	await auto_block()
	await defense()
	await roll()
	await gathering()
	await respawn()
	await chest()
	await swim()
	if not shots.is_empty():
		var key := InputEventAction.new()
		key.action = "inventory"
		key.pressed = true
		Input.parse_input_event(key)
		await frames(20)
		await snap("tela_mochila")
	print("SHIELD_AND_WORLD ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures else 0)


## Defesa automática: golpes de um inimigo real, sem tocar no botão do escudo.
func auto_block() -> void:
	player.global_position = WorldTerrain.snap(Vector3(-6, 0, 6), 0.1)
	await frames(30)
	seed(20261222)
	var goblin: Node3D = director.call("_spawn_creature", "goblin", WorldTerrain.snap(player.global_position + Vector3(1.4, 0, 0), 0.05))
	goblin.set_physics_process(false)
	await frames(2)
	var gear: Dictionary = director.get("gear")
	var before: Array = (gear.get(1, []) as Array).duplicate()
	for tier in [0, 5]:
		if tier > 0:
			gear[1] = before + [Data.slot_items("shield")[tier - 1]]
		var chance := float(director.call("auto_block_chance", 1))
		check(is_equal_approx(chance, Data.AUTO_BLOCK[tier]), "grau %d: chance de %.0f%%" % [tier, chance * 100.0])
		var saved := 0
		var partial := 0
		for i in 600:
			var lost := hit(goblin)
			if lost == 0.0:
				saved += 1
			elif not is_equal_approx(lost, 20.0):
				partial += 1
			if i % 20 == 0:
				await frames(1)
		print("  grau %d: defendeu %d de 600" % [tier, saved])
		check(absf(saved / 600.0 - chance) < 0.06 and partial == 0, "defende na proporção certa, e o resto entra inteiro")
	director.get("gear_upgrades")[1] = {"dragon_shield": 5}
	check(is_equal_approx(float(director.call("auto_block_chance", 1)), 0.35), "escudo +5 soma 5 pontos na chance")
	var trap_hits := 0
	for i in 60:
		trap_hits += int(hit() == 20.0)
	check(trap_hits == 60, "armadilha nunca é defendida sozinha")
	# Defender não interrompe o ataque nem deixa o goblin aberto como a aparada.
	check(goblin.get("state") != "recover", "a defesa automática não abre o inimigo")
	if not shots.is_empty():
		await frames(90)
		for i in 200:
			if hit(goblin) == 0.0:
				break
		await frames(4)
		await snap("defesa_automatica")
		await snap("tela_defesa_automatica")
	player.set("style", "dual")
	check(float(director.call("auto_block_chance", 1)) == 0.0 or not player.call("has_shield"), "duas espadas não têm defesa automática")
	player.set("style", "")
	director.get("gear_upgrades").erase(1)
	gear[1] = before
	goblin.queue_free()
	player.set("health", 150.0)
	await frames(90)


func defense() -> void:
	player.global_position = WorldTerrain.snap(Vector3(-6, 0, 6), 0.1)
	await frames(30)
	check(is_equal_approx(hit(), 20.0), "sem bloquear o golpe entra inteiro")
	await frames(20)
	var start := player.global_position
	Input.action_press("guard")
	await frames(3)
	check(bool(player.get("blocking")), "segurar ergue o escudo já no primeiro clique")
	check(float(player.get("_dodge_time")) <= 0.0 and player.global_position.distance_to(start) < 0.1, "o botão direito não rola mais")
	await frames(20)
	await snap("bloqueio")
	await snap("tela_bloqueio")
	if not shots.is_empty():
		Input.action_press("move_right")
		await frames(14)
		await snap("bloqueio_andando")
		Input.action_release("move_right")
		await frames(10)
	check(bool(player.get("blocking")), "o bloqueio dura enquanto o botão está apertado")
	var gear: Dictionary = director.get("gear")
	var last := 0.0
	for tier in 6:
		if tier > 0:
			gear[1] = (gear.get(1, []) as Array) + [Data.slot_items("shield")[tier - 1]]
		var stopped := 1.0 - hit() / 20.0
		print("  grau %d: bloqueia %.0f%%" % [tier, stopped * 100.0])
		check(is_equal_approx(stopped, Data.SHIELD_BLOCK[tier]) and stopped > last, "grau %d segura mais que o anterior" % tier)
		last = stopped
	director.get("gear_upgrades")[1] = {"dragon_shield": 5}
	check(absf(1.0 - hit() / 20.0 - 0.81) < 0.001, "escudo +5 soma 5 pontos")
	player.set("_guard", 2.0)
	check(absf(hit() - 20.0 * 0.19 * 0.5) < 0.01, "a guarda do Brado/Bastião soma com o bloqueio")
	player.set("_guard", 0.0)
	# Atacar com o botão apertado baixa a guarda.
	Input.action_press("attack")
	await frames(3)
	check(not bool(player.get("blocking")), "atacar baixa a guarda")
	Input.action_release("attack")
	await frames(45)
	check(bool(player.get("blocking")), "e ela volta sozinha")
	Input.action_press("dodge")
	await frames(2)
	Input.action_release("dodge")
	check(float(player.get("_dodge_time")) > 0.0 and not bool(player.get("blocking")), "Shift rola mesmo bloqueando")
	Input.action_release("guard")
	await frames(60)
	check(not bool(player.get("blocking")), "soltar baixa o escudo")
	# Dois cliques lentos não aparam.
	await press("guard", 2)
	await frames(25)
	await press("guard", 2)
	check(float(player.get("_parry_left")) <= 0.0, "cliques lentos não aparam")
	await frames(40)
	# Aparada de um golpe real.
	var goblin: Node3D = director.call("_spawn_creature", "goblin", WorldTerrain.snap(player.global_position + Vector3(1.4, 0, 0), 0.05))
	await frames(2)
	await press("guard", 2)
	await frames(3)
	await press("guard", 2)
	check(float(player.get("_parry_left")) > 0.0, "dois cliques rápidos abrem a janela de aparar")
	check(float(player.get("_dodge_time")) <= 0.0 and float(player.get("attack_cooldown")) <= 0.0, "o duplo clique não rola nem ataca")
	check(hit(goblin) == 0.0, "dentro da janela nada passa")
	check(goblin.get("state") == "recover" and float(goblin.get("_state_time")) < -0.4, "o goblin fica aberto")
	await snap("aparada")
	await frames(50)
	check(goblin.get("state") == "recover", "ainda aberto 0,8 s depois")
	check(hit() == 20.0, "fora da janela o golpe entra")
	await frames(60)
	check(goblin.get("state") != "recover", "e volta a lutar depois")
	goblin.queue_free()
	# Janela medida em quadros físicos.
	player.set("parry_cooldown", 0.0)
	player.call("_try_parry")
	var open := 0
	while float(player.get("_parry_left")) > 0.0:
		open += 1
		await physics_frame
	print("  janela: %d quadros (%.2f s)" % [open, open / 60.0])
	check(absi(open - 15) <= 2, "a janela dura 0,25 s")
	player.call("_try_parry")
	check(float(player.get("_parry_left")) <= 0.0, "errar a aparada tem recarga")
	# Sem escudo (outra classe) nada acontece.
	player.set("class_id", "ranger")
	Input.action_press("guard")
	await frames(3)
	check(not bool(player.get("blocking")) and hit() == 20.0, "sem escudo não há bloqueio")
	Input.action_release("guard")
	await frames(2)
	await press("guard", 2)
	check(float(player.get("_parry_left")) <= 0.0, "nem aparada")
	player.set("class_id", "guardian")
	director.get("gear")[1] = []
	await frames(20)


func roll() -> void:
	player.set("dodge_charges", 2)
	Input.action_press("move_right")
	await frames(30)
	Input.action_press("dodge")
	await frames(1)
	Input.action_release("dodge")
	var visual: Node3D = player.get("avatar").get("_created")
	var last := player.global_position
	var speeds: Array[float] = []
	var clips := {}
	for i in 36:
		await physics_frame
		var here := player.global_position
		speeds.append(Vector2(here.x - last.x, here.z - last.z).length() * 60.0)
		last = here
		if float(player.get("_dodge_time")) > 0.0 and visual != null:
			clips[(visual.get("anim") as AnimationPlayer).current_animation] = true
		if i in [4, 9, 14, 19, 24, 29]:
			await snap("rolagem_%02d" % i)
	Input.action_release("move_right")
	print("  velocidade por quadro: ", speeds.map(func(v: float) -> String: return "%.1f" % v))
	if visual != null:
		check(clips.has("BowRoll"), "a rolagem usa o rolamento de corpo %s" % [clips.keys()])
		check((visual.get("anim") as AnimationPlayer).current_animation.contains("Guard"), "e sai direto para a corrida do Guardião")
	check(speeds.min() > 3.0, "sem parada no meio nem na saída (mínimo %.1f m/s)" % speeds.min())
	await frames(30)


func gathering() -> void:
	var patch: Node3D
	for node: Node in get_nodes_in_group("resource_nodes"):
		if node.get("resource") == "fiber":
			patch = node
			break
	player.global_position = patch.global_position + Vector3(0.5, 0.2, 0)
	await frames(20)
	var stash: Dictionary = director.get("stash")
	var before := int(stash.get("fiber", 0))
	var wilds := get_first_node_in_group("wilds")
	var counts: Array[int] = []
	for node: Node3D in get_nodes_in_group("resource_nodes"):
		if node.get("resource") == "fiber":
			wilds.call("hide_reeds", node.global_position, 1.8, true)
			counts.append(((wilds.get("_hidden_reeds") as Dictionary).get(node.global_position, []) as Array).size())
			wilds.call("hide_reeds", node.global_position, 1.8, false)
	print("  juncos decorativos junto de cada moita: ", counts)
	await snap("fibra_antes")
	patch.rpc_id(1, "request_harvest")
	await frames(3)
	await snap("fibra_depois")
	print("  juncos decorativos escondidos junto: ", (wilds.get("_hidden_reeds") as Dictionary).values().map(func(a: Array) -> int: return a.size()))
	check(int(stash.get("fiber", 0)) - before >= 4, "a colheita rende %d fibras" % (int(stash.get("fiber", 0)) - before))
	check(bool(patch.get("depleted")) and not (patch.get_node("Visual") as Node3D).visible, "a moita some ao ser colhida")
	check((patch.call("interaction_info", player) as Dictionary).is_empty(), "e não oferece mais coleta")
	patch.call("regrow")
	check((patch.get_node("Visual") as Node3D).visible and (wilds.get("_hidden_reeds") as Dictionary).is_empty(), "e volta ao amanhecer")
	# Espada contra árvore e pedra: quebra, mas não rende.
	for kind: String in ["wood", "stone"]:
		var target: Node3D
		for node: Node in get_nodes_in_group("resource_nodes"):
			if node.get("resource") == kind and int(node.get("max_hits")) > 1 and not node.get("fallen"):
				target = node
				break
		player.global_position = target.global_position + Vector3(1.3, 0.2, 0)
		await frames(5)
		var had := int(stash.get(kind, 0))
		var hits := int(target.get("hits_left"))
		for i in 12:
			director.call("_damage_destructibles_in_arc", player, target.global_position + Vector3(1.0, 0, 0), Vector3.LEFT, 2.0, 60.0)
		check(int(stash.get(kind, 0)) == had, "golpes em %s não coletam nada" % kind)
		check(bool(target.get("depleted")) and int(target.get("hits_left")) == hits, "%s quebra sem contar como colheita" % kind)
		target.call("regrow")
		target.rpc_id(1, "request_harvest")
		await frames(2)
		check(int(stash.get(kind, 0)) > had, "interagir com %s ainda coleta" % kind)
		target.call("regrow")
	var key := str((wilds.get("_harvestables") as Dictionary).keys()[0])
	var entry: Dictionary = wilds.get("_harvestables")[key]
	var total := int(stash.get(entry["resource"], 0))
	for i in int(entry["max_hits"]):
		wilds.call("attack_from_server", key)
	check(bool(entry["depleted"]) and int(stash.get(entry["resource"], 0)) == total, "idem na mata (%s)" % entry["resource"])


func respawn() -> void:
	director.set("expedition", true)
	director.set_physics_process(false)
	director.set("phase", "day")
	var index := -1
	for i in Data.WILD_ENCOUNTERS.size():
		if not Data.WILD_ENCOUNTERS[i]["at_night"] and not Data.ENEMIES.get(Data.WILD_ENCOUNTERS[i]["kind"], {}).get("boss", false):
			index = i
			break
	var center := WorldTerrain.snap(Data.WILD_ENCOUNTERS[index]["pos"], 0.1)
	var far := center + Vector3(0, 0, 400)
	player.set_physics_process(false)
	player.global_position = center
	var spawned: Dictionary = director.get("_wild_spawned")
	spawned.erase(index)
	director.call("_process_wildlife")
	check(spawned.has(index) and bool(director.call("_wild_alive", index)), "o bando nasce na primeira visita")
	for node: Node in spawned[index]["nodes"]:
		node.free()
	var step := func(seconds: float) -> void:
		for i in int(seconds):
			director.set("_world_time", float(director.get("_world_time")) + 1.0)
			director.call("_process_wildlife")
	step.call(int(Data.WILD_RESPAWN_TIME) - 5)
	check(not bool(director.call("_wild_alive", index)), "antes dos 120 s: ninguém volta")
	check((director.get("resting") as Array).has(index), "e o ponto consta como vazio para a seta das missões")
	step.call(8)
	check(bool(director.call("_wild_alive", index)), "120 s depois ele volta, mesmo com o jogador parado no lugar")
	var gap := INF
	for node: Node3D in spawned[index]["nodes"]:
		gap = minf(gap, node.global_position.distance_to(player.global_position))
		check(not WorldTerrain.is_deep_water(node.global_position), "e nasce em terra")
	check(gap >= Data.RESPAWN_CLEARANCE - 2.5 and gap < Data.WILD_ACTIVATION_RADIUS, "sem nascer na cara (%.1f m)" % gap)
	check(not (director.get("resting") as Array).has(index), "o ponto deixa de constar como vazio")
	for node: Node in spawned[index]["nodes"]:
		node.free()
	player.global_position = far
	step.call(int(Data.WILD_RESPAWN_TIME) + 5)
	player.global_position = center
	step.call(1)
	check(bool(director.call("_wild_alive", index)), "com a região vazia ele também volta")
	await _yeti(step)
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.queue_free()
	player.set_physics_process(true)
	director.set_physics_process(true)


## O Yeti: 4 min, de dia ou de noite, com gente no covil. Só espera se alguém estiver em cima do lugar.
func _yeti(step: Callable) -> void:
	var spawned: Dictionary = director.get("_wild_spawned")
	var index := -1
	for i in Data.WILD_ENCOUNTERS.size():
		if Data.WILD_ENCOUNTERS[i]["kind"] == "frost_yeti":
			index = i
	var lair := WorldTerrain.snap(Data.WILD_ENCOUNTERS[index]["pos"], 0.1)
	player.global_position = lair + Vector3(0, 0, 25)
	step.call(1)
	check(spawned.has(index) and bool(director.call("_wild_alive", index)), "o Yeti está no covil")
	for node: Node in spawned[index]["nodes"]:
		node.free()
	director.set("phase", "night")
	step.call(230)
	check(not bool(director.call("_wild_alive", index)), "antes dos 4 min o covil fica vazio")
	step.call(12)
	check(bool(director.call("_wild_alive", index)), "4 min depois ele volta, à noite e com o jogador a 25 m")
	for node: Node in spawned[index]["nodes"]:
		node.free()
	player.global_position = lair
	step.call(260)
	check(not bool(director.call("_wild_alive", index)), "com alguém em cima do lugar ele espera")
	player.global_position = lair + Vector3(0, 0, 20)
	step.call(1)
	check(bool(director.call("_wild_alive", index)), "abriu espaço: ele aparece na hora")
	director.set("phase", "day")


func chest() -> void:
	var spot: Node3D
	for node: Node in get_nodes_in_group("interactable"):
		if node.get("clue_step") == 2:
			spot = node
	check(spot != null, "cofre do poço existe em %s" % [spot.global_position if spot != null else null])
	var quests: Node = director.get("quests")
	quests.set("mystery", 0)
	var out := spot.global_position - (spot.get_parent() as Node3D).global_position
	out.y = 0.0
	player.global_position = WorldTerrain.snap(spot.global_position + out.normalized() * 0.9, 0.1)
	await frames(20)
	check(str((player.get("interaction") as Dictionary).get("text", "")).begins_with("Examinar cofre"), "o jogo oferece examinar o cofre")
	await press("interact", 40)
	check((quests.get("discovered") as Dictionary).has("echo"), "segurar E põe a busca no diário")
	quests.set("mystery", 2)
	director.set("phase", "day")
	check(not bool((spot.call("interaction_info", player) as Dictionary)["ok"]), "de dia a fechadura avisa que espera a noite")
	director.set("phase", "night")
	await frames(5)
	await press("interact", 40)
	check(int(quests.get("mystery")) == 3, "à noite o cofre abre")


func swim() -> void:
	player.global_position = Vector3(-45, -0.7, 22)
	player.set("velocity", Vector3.ZERO)
	await frames(70)
	var visual: Node3D = player.get("avatar").get("_created")
	var anim: AnimationPlayer = visual.get("anim")
	check(anim.current_animation == "TreadWater" and is_equal_approx(anim.speed_scale, 1.0), "boiando parado: ritmo 1,0 como antes")
	Input.action_press("move_forward")
	await frames(40)
	await process_frame
	var speed := float(visual.get("ground_speed"))
	var old := clampf(speed / 2.75, 0.75, 2.2)
	print("  nado: %.2f m/s, ritmo %.3f (antes %.3f)" % [speed, anim.speed_scale, old])
	check(anim.current_animation == "Swim" and absf(anim.speed_scale / old - 1.2) < 0.02, "nadando: braçada acompanha a velocidade")
	check(absf(speed - float(player.get("move_speed")) * 0.82) < 0.15, "a velocidade física segue 82% da corrida")
	Input.action_release("move_forward")
