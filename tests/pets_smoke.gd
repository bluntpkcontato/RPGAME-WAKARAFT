extends SceneTree
const GameData = preload("res://scripts/game/game_data.gd")
## Bichinhos: domar o selvagem, pet atrás do herói, montar, galopar, descer ao lutar, salvar.
##   godot --headless --path . --script res://tests/pets_smoke.gd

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
		print("PETS SMOKE FAIL: tempo esgotado")
		quit(1))


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(7800 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var hero := get_first_node_in_group("players") as PlayerController
	var pets: Node = director.get("pets")
	pets._look = 1.0e9      # nenhum sorteado aparece no meio do teste
	pets._sync_wild.rpc({})
	var space := hero.get_world_3d().direct_space_state

	# os pontos do selvagem são chão seco, livre e dentro do mundo
	for place: String in pets.PLACES:
		var at := WorldTerrain.snap(pets.PLACES[place][0])
		var ball := SphereShape3D.new()
		ball.radius = 1.1
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = ball
		query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.7)
		query.collision_mask = 1
		var dry := is_nan(WorldTerrain.water_surface_at(at)) or WorldTerrain.water_surface_at(at) < at.y
		var hits := space.intersect_shape(query, 3)
		check(dry and hits.is_empty(), "%s livre (%s, seco %s, bate em %s)" % [place, at, dry, hits.map(func(h: Dictionary) -> String: return str(h["collider"].name))])

		var pack := ""
		for den: Dictionary in GameData.WILD_ENCOUNTERS:
			if Vector2(den["pos"].x - at.x, den["pos"].z - at.z).length() < 14.0:
				pack = str(den["kind"])
		check(pack.is_empty(), "%s longe de bandos %s" % [place, pack])
	for id: String in pets.LIST:
		var data: Dictionary = pets.LIST[id]
		check(data["places"].all(func(key: String) -> bool: return pets.PLACES.has(key)) and ResourceLoader.exists("res://assets/ui/pets/%s.png" % id), "%s tem lugares e retrato" % id)
		check(pets.HOURS.has(data["hour"]) and not data["treat"].is_empty() and data["treat"].keys().all(func(res: String) -> bool: return GameData.RESOURCES.has(res)), "%s tem hora e isca" % id)

	# cada parte do dia tem os seus
	var phase_was := [director.phase, director.phase_time]
	for turn: Array in [["day", 0.1, "morning"], ["day", 0.9, "afternoon"], ["dusk", 0.5, "night"], ["night", 0.5, "night"], ["dawn", 0.5, "morning"]]:
		director.phase = turn[0]
		director.phase_time = director.phase_length * turn[1]
		var picked := {}
		for i in 40:
			picked[pets.pick_wild()] = true
		check(pets.hour() == turn[2] and picked.size() >= 2 and picked.keys().all(func(id: String) -> bool: return pets.LIST[id]["hour"] == turn[2]), "%s %.1f: %s %s" % [turn[0], turn[1], pets.hour(), picked.keys()])
	director.phase = "day"
	director.phase_time = 1.0
	pets.appear("terragorn", "deep_south")
	director.phase_time = director.phase_length * 0.8
	pets._look = 0.0
	await frames(3)
	check(str(pets.wild.get("id", "")) != "terragorn", "passou a hora dele, ele some")
	pets._look = 1.0e9
	pets._sync_wild.rpc({})
	director.phase = phase_was[0]
	director.phase_time = phase_was[1]

	await tap("mount")
	check(hero.mount.is_empty(), "sem bicho não monta")

	# correr perto assusta
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
	await frames(30)
	pets._sync_wild.rpc({"id": "umbralisk", "pos": WorldTerrain.snap(hero.global_position + Vector3(6.4, 0, -6.4)), "yaw": 0.0})
	await hold("move_right", 80)
	Input.action_release("move_right")
	await frames(3)
	check(pets._creature != null and pets._creature._flee_left > 0.0, "correr perto espanta o selvagem")
	await frames(130)
	check(pets.wild.is_empty() and pets._creature == null, "ele some depois de fugir")
	check(pets.owned(1).is_empty(), "e ninguém fica com ele")

	# andando devagar dá para domar
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
	await frames(20)
	pets._sync_wild.rpc({"id": "umbralisk", "pos": WorldTerrain.snap(hero.global_position + Vector3(4.2, 0, -4.2)), "yaw": 0.0})
	await hold("move_right", 210, "walk")
	Input.action_release("move_right")
	Input.action_release("walk")
	check(pets._creature != null and pets._creature.distance_to(hero.global_position) < 2.6, "andar com Ctrl não espanta")
	director.stash["meat"] = 1
	var info: Dictionary = pets._creature.interaction_info(hero)
	check(not info["ok"] and "1/4" in str(info["text"]), "sem isca o aviso diz o que falta: %s" % info["text"])
	pets.tame(1)
	check(pets.owned(1).is_empty(), "e o anfitrião recusa")
	director.stash["meat"] = 6
	print("     ", pets._creature.interaction_info(hero)["text"])
	await hold("interact", 200)
	Input.action_release("interact")
	await frames(5)
	check(int(director.stash["meat"]) == 2, "a isca é gasta (%s)" % director.stash["meat"])
	check("umbralisk" in pets.clues(1), "e a pista fica anotada")
	check(pets.active(1) == "umbralisk", "segurar E doma")
	check(pets.wild.is_empty(), "o selvagem sai do mapa")
	await frames(20)
	var comp: Node = hero.get_node("Companion")
	check(comp.follower != null, "o pet aparece")

	# segue
	await hold("move_left", 120)
	Input.action_release("move_left")
	await frames(90)
	var gap: float = comp.follower.global_position.distance_to(hero.global_position)
	check(gap > 0.8 and gap < 3.2, "o pet acompanha (%.2f m)" % gap)
	check(comp.follower.ground_speed < 0.3, "e para quando o herói para")

	# monta
	await tap("mount")
	check(hero.mount == "umbralisk" and comp.steed != null and comp.follower == null, "G monta: o pet vira montaria")
	await frames(20)
	check(hero.avatar.position.y > 0.1, "o herói sobe no lombo (%.2f m)" % hero.avatar.position.y)
	await hold("move_right", 90)
	var fast := Vector2(hero.velocity.x, hero.velocity.z).length()
	check(absf(fast - hero.move_speed * 1.55) < 0.4, "montado corre mais (%.2f m/s, a pé %.2f)" % [fast, hero.move_speed])
	var charges := hero.dodge_charges
	await tap("dodge")
	await frames(20)
	var burst := Vector2(hero.velocity.x, hero.velocity.z).length()
	check(burst > fast * 1.2 and hero.dodge_charges == charges - 1, "Shift galopa (%.2f m/s)" % burst)
	Input.action_release("move_right")
	await frames(60)

	# descer
	await tap("mount")
	check(hero.mount.is_empty() and comp.steed == null and hero.avatar.position.length() < 0.01, "G desce")
	await tap("mount")
	check(not hero.mount.is_empty(), "monta de novo")
	await tap("attack")
	check(hero.mount.is_empty(), "atacar faz descer")
	await frames(60)
	await tap("mount")
	hero.deal_damage_from_server(1.0, hero.global_position + Vector3(1, 0, 0))
	await frames(4)
	check(hero.mount.is_empty(), "apanhar faz descer")
	await tap("mount")
	check(hero.mount.is_empty(), "e não monta logo em seguida")
	await frames(190)
	await tap("mount")
	hero.global_position = Vector3(-45, -0.7, 22)
	await frames(70)
	check(hero.swimming and hero.mount.is_empty(), "na água funda desce e nada")
	check(comp.follower == null, "o pet não anda na água")
	check(((hero.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).radius < 0.5, "o corpo volta ao tamanho")

	for id: String in pets.LIST:
		pets.grant(1, id)
	check(pets.owned(1).size() == 8, "oito bichos domados")
	pets.request_active("nada")
	pets.request_active("umbralisk")
	check(pets.active(1) == "umbralisk", "a mochila troca o bicho ativo")

	# com inimigo por perto não
	calm = false
	hero.global_position = WorldTerrain.snap(Vector3(0, 0, 20)) + Vector3.UP * 0.1
	director._spawn_creature("wolf", WorldTerrain.snap(hero.global_position + Vector3(5, 0, 0)))
	await physics_frame
	check(director.danger_near(hero.global_position) and str(pets.mount_problem(hero)).begins_with("Inimigos"), "com inimigo por perto não monta")
	calm = true
	await frames(5)

	# fica salvo com o personagem
	director._record_character(1)
	var key: String = director._player_keys[1]
	var saved: Dictionary = director._characters[key]["progress"]
	check((saved.get("pets") as Array).size() == 8 and saved.get("pet") == "umbralisk" and "umbralisk" in saved.get("pet_clues", []), "vai no registro do personagem")
	check(pets.clean(["umbralisk", "nada", 3, "umbralisk"]) == ["umbralisk"], "registro estranho é limpo")
	root.get_node("NetworkManager").call("leave_game")
	print("PETS SMOKE ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(0 if failures == 0 else 1)
