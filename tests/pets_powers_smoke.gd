extends SceneTree
## Bichinhos: cada um monta, o Aeralon voa e o Aquorim nada.
##   godot --headless --path . --script res://tests/pets_powers_smoke.gd

var failures := 0
var calm := true      # tira os inimigos do caminho: eles derrubavam o herói no meio do teste


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func step() -> void:
	if calm:
		for enemy: Node in get_nodes_in_group("enemies"):
			enemy.free()
	await physics_frame


func frames(count: int) -> void:
	for i in count:
		await step()


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)


## Aperta de novo a cada quadro: sem janela o motor solta as teclas.
func hold(action: String, count: int, with := "") -> void:
	for i in count:
		Input.action_press(action)
		if not with.is_empty():
			Input.action_press(with)
		await step()


func _initialize() -> void:
	run.call_deferred()
	create_timer(240.0).timeout.connect(func() -> void:      # erro no meio não deixa o teste preso
		print("PETS POWERS SMOKE FAIL: tempo esgotado")
		quit(1))


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(8200 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var hero := get_first_node_in_group("players") as PlayerController
	var pets: Node = director.get("pets")
	var comp: Node = hero.get_node("Companion")

	# cada um dos outros: fica ao lado, monta e senta no lombo
	for id: String in pets.LIST:
		pets.grant(1, id)
	check(pets.owned(1).size() == 8, "oito bichos domados")
	for id: String in pets.LIST:
		hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
		pets.request_active(id)
		await frames(12)
		check(comp.follower != null and comp.follower.id == id, "%s fica ao lado" % id)
		await tap("mount")
		check(hero.mount == id and hero.avatar.position.y > -0.2, "%s monta (sela a %.2f m)" % [id, hero.avatar.position.y])
		await tap("mount")

	# Aeralon voa
	pets.request_active("aeralon")
	await frames(3)
	await tap("mount")
	await tap("jump")
	await frames(70)
	var up: float = hero.global_position.y - WorldTerrain.height_at(hero.global_position.x, hero.global_position.z)
	check(hero.flying and up > 2.4 and up < 4.0 and not hero.airborne, "Espaço decola (%.2f m do chão)" % up)
	check(comp.steed.mode == "air" and hero.out_of_reach(), "bate asas e fica fora de alcance")
	await hold("jump", 100)
	Input.action_release("jump")
	await frames(30)
	up = hero.global_position.y - WorldTerrain.height_at(hero.global_position.x, hero.global_position.z)
	check(up > 7.5 and up < 9.6, "segurar sobe até o teto (%.2f m)" % up)
	await tap("attack")
	check(hero.mount == "aeralon", "clique no ar não derruba")
	hero.global_position = Vector3(-45, 6, 22)
	await frames(80)
	check(hero.flying and hero.global_position.y > 1.0, "passa por cima do rio")
	hero.global_position = Vector3(151, 12, 100)
	await hold("move_right", 40)
	Input.action_release("move_right")
	check(hero.global_position.x <= 152.01, "não sai do mapa voando (x %.1f)" % hero.global_position.x)
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 5.0
	await frames(10)
	await hold("walk", 200)
	Input.action_release("walk")
	await frames(3)
	check(not hero.flying and hero.mount == "aeralon" and hero.is_on_floor(), "Ctrl pousa e continua montado")
	await tap("jump")
	await frames(40)
	await tap("mount")
	await frames(160)
	check(hero.mount.is_empty() and not hero.flying and hero.is_on_floor(), "G no ar pousa e desmonta")

	# Aquorim nada
	pets.request_active("aquorim")
	await frames(3)
	await tap("mount")
	hero.global_position = Vector3(-45, -0.7, 22)
	await frames(90)
	var surface := WorldTerrain.water_surface_at(hero.global_position)
	check(hero.swimming and hero.mount == "aquorim" and comp.steed.mode == "water", "entra na água montado")
	check(absf(surface - hero.global_position.y - pets.DRAFT) < 0.12, "boia na altura certa (%.2f m)" % (surface - hero.global_position.y))
	check(not hero.avatar.swimming, "o herói segue sentado, sem nadar")
	hero.global_position = Vector3(-45, -0.7, 385)      # mar aberto
	await frames(20)
	await hold("move_back", 50)
	var swim_speed := Vector2(hero.velocity.x, hero.velocity.z).length()
	Input.action_release("move_back")
	check(swim_speed > hero.move_speed * 1.1, "nada mais rápido que o herói (%.2f m/s)" % swim_speed)
	hero.global_position = Vector3(-45, -0.7, 22)
	await frames(30)
	await tap("mount")
	await frames(20)
	check(hero.mount.is_empty() and hero.swimming, "G desce dentro da água")
	check(comp.follower != null and comp.follower.mode == "water", "e ele nada ao lado")
	await tap("mount")
	check(hero.mount == "aquorim", "monta de novo sem sair da água")
	await tap("mount")
	root.get_node("NetworkManager").call("leave_game")
	print("PETS POWERS SMOKE ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)
