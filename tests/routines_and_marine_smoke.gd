extends SceneTree
## Verificacao integrada das rotinas de Vida Marinha (Peixe-Espada, Golfinhos,
## Tubaroes, Baleias e Cardumes), Elfos (Viajante e Caravaneiro), Carroca e NPCs.
## Uso: godot --headless --path . --script res://tests/routines_and_marine_smoke.gd

const CoastalLife = preload("res://scripts/world/coastal_life.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")
const TravelingElf = preload("res://scripts/world/traveling_elf.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  PASS ", label)
	else:
		_failed += 1
		push_error("  FAIL " + label)
		print("  FAIL ", label)


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("TIMEOUT em routines_and_marine_smoke.gd")
		quit(2)
	)
	WorldTerrain.ensure_grid()

	var m_ok := _test_marine_life()
	_check(m_ok, "Suite de vida marinha concluiu sem erro de script")
	var w_ok := await _test_world_routines()
	_check(w_ok, "Suite de elfos/carroca/NPCs concluiu sem erro de script")

	print("ROUTINES_AND_MARINE: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


class FakeSwimmer extends Node3D:
	var swimming := true


func _test_marine_life() -> bool:
	print("--- 1. Vida Marinha ---")
	var host := Node3D.new()
	root.add_child(host)
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.look_at_from_position(Vector3(60.0, 36.0, 420.0), Vector3(60.0, 0.0, 392.0), Vector3.UP)
	cam.make_current()

	var life := CoastalLife.new()
	life.name = "CoastalLife"
	host.add_child(life)

	# Simula um banhista colado na praia oeste da Ilha dos Naufragos para tentar atrair golfinhos/tubaroes.
	var fake_swimmer := FakeSwimmer.new()
	fake_swimmer.add_to_group("players")
	fake_swimmer.position = Vector3(58.0, -0.3, 394.0)
	host.add_child(fake_swimmer)

	var views := [
		Vector3(60.0, 34.0, 415.0),     # Ilha dos Naufragos e canal oeste
		Vector3(120.0, 34.0, 405.0),    # Leste da ilha e Mirante
		Vector3(-12.0, 34.0, 390.0),    # Mar em frente ao Porto
		Vector3(-120.0, 34.0, 385.0),   # Costa oeste
	]

	var sf_island_hits := 0
	var sf_shallow_hits := 0
	var sf_leaps := 0
	var dp_island_hits := 0
	var dp_shallow_hits := 0
	var sh_island_hits := 0
	var sh_shallow_hits := 0
	var reef_dry_hits := 0

	var dt := 0.05
	for v_idx in views.size():
		var v: Vector3 = views[v_idx]
		cam.position = v
		cam.look_at(Vector3(v.x, 0.0, v.z - 22.0), Vector3.UP)
		for _step in 360:   # 18 s por vista (72 s no total)
			life._process(dt)
			for sf: Dictionary in life._swordfish:
				var p: Vector3 = sf["pos"]
				if Vector2(p.x, p.z).distance_to(FarPlaces.ISLAND) < 25.0:
					sf_island_hits += 1
				if not CoastalLife._is_clear_sea(p.x, p.z, 1.4, 0.0):
					sf_shallow_hits += 1
				if bool(sf["leaping"]):
					sf_leaps += 1
			for d: Dictionary in life._dolphins:
				if not bool(d.get("awake", false)):
					continue
				var p := (d["root"] as Node3D).position
				if Vector2(p.x, p.z).distance_to(FarPlaces.ISLAND) < 25.0:
					dp_island_hits += 1
				if WorldTerrain.height_at(p.x, p.z) > -1.0:
					dp_shallow_hits += 1
			for sh: Dictionary in life._sharks:
				if not bool(sh.get("awake", false)):
					continue
				var p: Vector3 = sh["pos"]
				if Vector2(p.x, p.z).distance_to(FarPlaces.ISLAND) < 25.0:
					sh_island_hits += 1
				if WorldTerrain.height_at(p.x, p.z) > -1.2:
					sh_shallow_hits += 1

	# Confere todos os cardumes costeiros ao redor de suas orbitas inteiras
	for sc: Dictionary in life._reef_schools:
		var home: Vector3 = sc["home"]
		var r: float = sc["radius"]
		for k in 36:
			var a := TAU * float(k) / 36.0
			var x := home.x + cos(a) * r
			var z := home.z + sin(a) * r * 0.72
			if WorldTerrain.height_at(x, z) > -0.22:
				reef_dry_hits += 1

	_check(sf_island_hits == 0, "Peixes-espada nunca entram na Ilha dos Naufragos (hits=%d)" % sf_island_hits)
	_check(sf_shallow_hits == 0, "Peixes-espada permanecem 100%% em mar fundo livre (hits=%d)" % sf_shallow_hits)
	_check(sf_leaps > 0, "Peixes-espada continuam saltando em mar aberto (amostras=%d)" % sf_leaps)
	_check(dp_island_hits == 0 and dp_shallow_hits == 0, "Golfinhos nunca entram na ilha nem em raso (ilha=%d raso=%d)" % [dp_island_hits, dp_shallow_hits])
	_check(sh_island_hits == 0 and sh_shallow_hits == 0, "Tubaroes nunca entram na ilha nem em raso (ilha=%d raso=%d)" % [sh_island_hits, sh_shallow_hits])
	_check(reef_dry_hits == 0, "Cardumes costeiros permanecem 100%% na agua (dry=%d)" % reef_dry_hits)

	host.queue_free()
	return true


func _test_world_routines() -> bool:
	print("--- 2. Elfos, Carroca e NPCs ---")
	# Verifica todos os nos da rede de trilhas do Elfo Viajante
	var bad_nodes := 0
	for id: String in TravelingElf.TRAIL_NODES:
		var p: Vector3 = TravelingElf.TRAIL_NODES[id]
		if WorldTerrain.is_deep_water(p, 0.35) or p.z > WorldTerrain.coast_z(p.x) - 10.0:
			bad_nodes += 1
			print("  BAD TRAIL NODE: ", id, " ", p)
	_check(bad_nodes == 0, "Todos os nos da rede de trilhas do Elfo estao em terra seca (ruins=%d)" % bad_nodes)

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.autosave = false
	director.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47529, "RoutineQA", {"class": "guardian"})
	await physics_frame
	await physics_frame

	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = Vector3(40.0, WorldTerrain.height_at(40.0, 40.0), 40.0)

	var elf: Variant = current_scene.get_node("TravelingElf")
	var caravan_elf: Variant = current_scene.get_node("CaravanElf")
	var wagon: Variant = current_scene.get_node("OrchardWagon")

	# 2a) Elfo Viajante planeja rota conectada atravessando pontes e anda sem cair na agua
	elf._wait_timer = 0.0
	elf._waypoints.clear()
	elf._plan_random_destination()
	_check(not elf._waypoints.is_empty(), "Elfo Viajante planeja rota pela rede de trilhas (%d pontos)" % elf._waypoints.size())
	var elf_start: Vector3 = elf.global_position
	var elf_water_hits := 0
	for _i in 120:
		elf._physics_process(1.0 / 60.0)
		if WorldTerrain.is_deep_water(elf.global_position, 0.35):
			elf_water_hits += 1
	var elf_moved := Vector2(elf.global_position.x - elf_start.x, elf.global_position.z - elf_start.z).length()
	_check(elf_moved > 2.0 and elf_water_hits == 0, "Elfo Viajante caminhou %.2f m sem entrar em agua profunda" % elf_moved)

	# 2b) Elarion (CaravanElf) cede passagem na ponte quando a carroca esta passando e volta direto ao acampamento a noite
	wagon.set_physics_process(false)
	var bridge_dist := 40.0
	wagon._pose(bridge_dist, 0.0)
	caravan_elf.global_position = Vector3(-52.0, caravan_elf._ground_y(-52.0, 4.0), 4.0)
	caravan_elf._waypoints.clear()
	caravan_elf._waypoints.append(Vector3(-38.0, caravan_elf._ground_y(-38.0, 4.0), 4.0))
	caravan_elf._wait_timer = 0.0
	caravan_elf._physics_process(1.0 / 60.0)
	_check(not bool(caravan_elf._moving), "Elarion aguarda na cabeceira da ponte enquanto a carroca atravessa")

	director.phase = "night"
	caravan_elf.global_position = Vector3(-24.0, caravan_elf._ground_y(-24.0, 7.4), 7.4)
	caravan_elf._returning = false
	caravan_elf._wait_timer = 8.0
	caravan_elf._physics_process(1.0 / 60.0)
	_check(bool(caravan_elf._returning) and float(caravan_elf._wait_timer) == 0.0 and caravan_elf._waypoints.size() >= 3, "Elarion inicia retorno direto ao acampamento ao anoitecer sem pausa no caminho")

	# 2c) Carroca: corpo solido excluido do sensor, nao trava com obstaculo atras, relaxa animacao quando parada, lanterna acende a noite
	director.phase = "day"
	wagon._distance = 0.0
	wagon._pause = 0.0
	wagon._speed = 0.0
	wagon._pose(0.0, 0.0)
	_check(wagon.is_in_group("caravan_wagon") and wagon._body != null, "Carroca tem grupo caravan_wagon e corpo fisico")
	_check(wagon._clear(0.0), "Carroca nao bloqueia a si mesma no sensor _clear")
	wagon.set_night(1.0)
	_check(wagon._lantern.light_energy > 1.5, "Lanterna da carroca acende a noite (%.2f)" % wagon._lantern.light_energy)

	for _i in 90:
		wagon._physics_process(1.0 / 60.0)
	var active_blend: float = wagon._motion_blend
	wagon._pause = 3.0
	for _i in 60:
		wagon._physics_process(1.0 / 60.0)
	_check(active_blend > 0.5 and wagon._motion_blend < 0.05, "Animacao do cavalo relaxa suavemente ao parar (antes=%.2f depois=%.2f)" % [active_blend, wagon._motion_blend])

	# Coloca o jogador atras da carroca e garante que ela continua avancando
	wagon._pause = 0.0
	wagon._retry = 0.0
	player.global_position = wagon.to_global(Vector3(-3.8, 0.0, 0.0))
	await physics_frame
	var d_before: float = wagon._distance
	for _i in 60:
		wagon._physics_process(1.0 / 60.0)
	_check(wagon._distance > d_before + 0.5, "Carroca nao trava quando alguem esta atras dela (avancou %.2f m)" % (wagon._distance - d_before))
	return true
